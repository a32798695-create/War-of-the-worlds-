"""Small software rasteriser (numba): moves pictures between UV layouts and draws
quick previews of dressed people without a renderer slot."""
import numba as nb
import numpy as np


@nb.njit(cache=True, fastmath=True)
def raster_ids(xy, z, inv_w, tris, width, height, id_buf, z_buf, bary, offset):
    """Fill id_buf (triangle index + offset), z_buf (smaller is nearer) and bary."""
    for t in range(tris.shape[0]):
        i0, i1, i2 = tris[t, 0], tris[t, 1], tris[t, 2]
        if inv_w[i0] <= 0 or inv_w[i1] <= 0 or inv_w[i2] <= 0:
            continue
        x0, y0, x1, y1, x2, y2 = xy[i0, 0], xy[i0, 1], xy[i1, 0], xy[i1, 1], xy[i2, 0], xy[i2, 1]
        area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(area) < 1e-12:
            continue
        minx = max(int(np.floor(min(x0, x1, x2) - 0.5)), 0)
        maxx = min(int(np.ceil(max(x0, x1, x2) - 0.5)), width - 1)
        miny = max(int(np.floor(min(y0, y1, y2) - 0.5)), 0)
        maxy = min(int(np.ceil(max(y0, y1, y2) - 0.5)), height - 1)
        inv = 1.0 / area
        for py in range(miny, maxy + 1):
            cy = py + 0.5
            for px in range(minx, maxx + 1):
                cx = px + 0.5
                b0 = ((x1 - cx) * (y2 - cy) - (x2 - cx) * (y1 - cy)) * inv
                b1 = ((x2 - cx) * (y0 - cy) - (x0 - cx) * (y2 - cy)) * inv
                b2 = 1.0 - b0 - b1
                if b0 < -1e-7 or b1 < -1e-7 or b2 < -1e-7:
                    continue
                w0, w1, w2 = b0 * inv_w[i0], b1 * inv_w[i1], b2 * inv_w[i2]
                iw = w0 + w1 + w2
                depth = (w0 * z[i0] + w1 * z[i1] + w2 * z[i2]) / iw
                if depth < z_buf[py, px]:
                    z_buf[py, px] = depth
                    id_buf[py, px] = t + offset
                    bary[py, px, 0] = w0 / iw
                    bary[py, px, 1] = w1 / iw
                    bary[py, px, 2] = w2 / iw


def sample(texture, uv, wrap=True):
    """Bilinear lookup. texture HxWxC float, uv with v pointing up."""
    h, w = texture.shape[:2]
    x, y = uv[..., 0] * w - 0.5, (1.0 - uv[..., 1]) * h - 0.5
    x0, y0 = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
    fx, fy = (x - x0)[..., None], (y - y0)[..., None]
    if wrap:
        xa, xb, ya, yb = x0 % w, (x0 + 1) % w, y0 % h, (y0 + 1) % h
    else:
        xa, xb = np.clip(x0, 0, w - 1), np.clip(x0 + 1, 0, w - 1)
        ya, yb = np.clip(y0, 0, h - 1), np.clip(y0 + 1, 0, h - 1)
    top = texture[ya, xa] * (1 - fx) + texture[ya, xb] * fx
    bottom = texture[yb, xa] * (1 - fx) + texture[yb, xb] * fx
    return top * (1 - fy) + bottom * fy


def uv_raster(uv, tris, size):
    """Triangle id (-1 empty) and barycentrics for every texel of a map. size is a side or (width, height)."""
    w, h = (size, size) if np.isscalar(size) else size
    ids = np.full((h, w), -1, np.int64)
    depth = np.full((h, w), np.inf)
    bary = np.zeros((h, w, 3))
    xy = np.stack([uv[:, 0] * w, (1.0 - uv[:, 1]) * h], 1)
    raster_ids(xy, np.zeros(len(uv)), np.ones(len(uv)), tris, w, h, ids, depth, bary, 0)
    return ids, bary


def dilate(image, mask, steps):
    """Grow texels outward into empty space so that smaller mip levels do not bleed."""
    image, mask = image.copy(), mask.copy()
    for _ in range(steps):
        if mask.all():
            break
        total = np.zeros_like(image)
        count = np.zeros(mask.shape, image.dtype)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
            m = np.roll(mask, (dy, dx), (0, 1))
            total += np.roll(image, (dy, dx), (0, 1)) * m[..., None]
            count += m
        fill = (~mask) & (count > 0)
        image[fill] = total[fill] / count[fill][:, None]
        mask |= fill
    return image


class Surface:
    """One textured mesh for the preview. tris index verts, tri_uvs index uvs."""

    def __init__(self, verts, tris, uvs=None, tri_uvs=None, texture=None, color=(0.7, 0.7, 0.7), cutoff=0.0, double=False, gloss=0.15, skin=0.0):
        self.verts, self.tris = np.asarray(verts, float), np.asarray(tris, np.int64)
        self.uvs, self.tri_uvs = uvs, tri_uvs
        self.texture, self.color, self.cutoff, self.double = texture, np.asarray(color, float), cutoff, double
        self.gloss, self.skin = gloss, skin


def render(surfaces, eye, target, fov=35.0, size=(480, 720), background=(0.36, 0.38, 0.4), supersample=2, sun=(0.45, 0.7, 0.65)):
    """Render to an uint8 picture. size is (width, height)."""
    from .source import vertex_normals
    w, h = size[0] * supersample, size[1] * supersample
    eye, target = np.asarray(eye, float), np.asarray(target, float)
    fwd = (target - eye) / np.linalg.norm(target - eye)
    right = np.cross(fwd, (0, 1, 0))
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    focal = 0.5 * h / np.tan(np.radians(fov) * 0.5)
    sun = np.asarray(sun, float) / np.linalg.norm(sun)
    depth = np.full((h, w), np.inf)
    color = np.ones((h, w, 3)) * np.linspace(1.08, 0.86, h)[:, None, None] * np.asarray(background)
    for s in sorted(surfaces, key=lambda item: item.cutoff > 0):
        rel = s.verts - eye
        zc = rel @ fwd
        xy = np.stack([w * 0.5 + focal * (rel @ right) / np.maximum(zc, 1e-6), h * 0.5 - focal * (rel @ up) / np.maximum(zc, 1e-6)], 1)
        inv_w = np.where(zc > 1e-3, 1.0 / np.maximum(zc, 1e-3), -1.0)
        normals = vertex_normals(s.verts, s.tris)
        behind = np.zeros((h, w))
        for _ in range(6 if s.cutoff > 0 else 1):
            lid, lz, bary = np.full((h, w), -1, np.int64), depth.copy(), np.zeros((h, w, 3))
            if s.cutoff > 0:
                _raster_peel(xy, zc, inv_w, s.tris, w, h, lid, lz, bary, behind)
            else:
                raster_ids(xy, zc, inv_w, s.tris, w, h, lid, lz, bary, 0)
            ys, xs = np.where(lid >= 0)
            if len(ys) == 0:
                break
            t, b = lid[ys, xs], bary[ys, xs]
            behind[ys, xs] = lz[ys, xs] + 1e-4
            if s.texture is not None and s.uvs is not None:
                tex = sample(s.texture, (s.uvs[s.tri_uvs[t]] * b[..., None]).sum(1))
            else:
                tex = np.ones((len(t), 4))
            alpha = tex[:, 3] if tex.shape[1] == 4 else np.ones(len(t))
            ok = alpha >= s.cutoff
            ys, xs, t, b, tex = ys[ok], xs[ok], t[ok], b[ok], tex[ok]
            n = (normals[s.tris[t]] * b[..., None]).sum(1)
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            p = (s.verts[s.tris[t]] * b[..., None]).sum(1)
            view = eye - p
            view /= np.linalg.norm(view, axis=1, keepdims=True)
            if s.double:
                n[(n * view).sum(1) < 0] *= -1
            albedo = tex[:, :3] * s.color
            ndl = n @ sun
            lit, wrap = np.clip(ndl, 0, 1), np.clip((ndl + 0.35) / 1.35, 0, 1)
            half = sun + view
            half /= np.linalg.norm(half, axis=1, keepdims=True)
            spec = np.clip((n * half).sum(1), 0, 1) ** 28 * s.gloss
            sky = 0.5 + 0.5 * n[:, 1]
            ambient = np.stack([0.30 + 0.16 * sky, 0.31 + 0.20 * sky, 0.32 + 0.27 * sky], 1)
            sunlight = np.array([1.35, 1.25, 1.1])
            diffuse = lit[:, None] * sunlight * (1 - s.skin) + s.skin * (wrap[:, None] * sunlight * np.array([1.0, 0.86, 0.8]) + 0.06 * np.array([1, 0.3, 0.2]))
            color[ys, xs] = albedo * (diffuse + ambient) + spec[:, None] * sunlight
            depth[ys, xs] = np.minimum(depth[ys, xs], (p - eye) @ fwd)
            if s.cutoff <= 0:
                break
    image = color.reshape(size[1], supersample, size[0], supersample, 3).mean((1, 3))
    image = np.clip(1.0 - np.exp(-image * 1.25), 0, 1) ** (1 / 2.2)
    return (image * 255 + 0.5).astype(np.uint8)


@nb.njit(cache=True, fastmath=True)
def _raster_peel(xy, z, inv_w, tris, width, height, id_buf, z_buf, bary, behind):
    for t in range(tris.shape[0]):
        i0, i1, i2 = tris[t, 0], tris[t, 1], tris[t, 2]
        if inv_w[i0] <= 0 or inv_w[i1] <= 0 or inv_w[i2] <= 0:
            continue
        x0, y0, x1, y1, x2, y2 = xy[i0, 0], xy[i0, 1], xy[i1, 0], xy[i1, 1], xy[i2, 0], xy[i2, 1]
        area = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(area) < 1e-12:
            continue
        minx = max(int(np.floor(min(x0, x1, x2) - 0.5)), 0)
        maxx = min(int(np.ceil(max(x0, x1, x2) - 0.5)), width - 1)
        miny = max(int(np.floor(min(y0, y1, y2) - 0.5)), 0)
        maxy = min(int(np.ceil(max(y0, y1, y2) - 0.5)), height - 1)
        inv = 1.0 / area
        for py in range(miny, maxy + 1):
            cy = py + 0.5
            for px in range(minx, maxx + 1):
                cx = px + 0.5
                b0 = ((x1 - cx) * (y2 - cy) - (x2 - cx) * (y1 - cy)) * inv
                b1 = ((x2 - cx) * (y0 - cy) - (x0 - cx) * (y2 - cy)) * inv
                b2 = 1.0 - b0 - b1
                if b0 < -1e-7 or b1 < -1e-7 or b2 < -1e-7:
                    continue
                w0, w1, w2 = b0 * inv_w[i0], b1 * inv_w[i1], b2 * inv_w[i2]
                iw = w0 + w1 + w2
                depth = (w0 * z[i0] + w1 * z[i1] + w2 * z[i2]) / iw
                if depth < z_buf[py, px] and depth > behind[py, px]:
                    z_buf[py, px] = depth
                    id_buf[py, px] = t
                    bary[py, px, 0] = w0 / iw
                    bary[py, px, 1] = w1 / iw
                    bary[py, px, 2] = w2 / iw


def srgb_to_linear(image):
    return np.where(image <= 0.04045, image / 12.92, ((image + 0.055) / 1.055) ** 2.4)


def linear_to_srgb(image):
    image = np.clip(image, 0, 1)
    return np.where(image <= 0.0031308, image * 12.92, 1.055 * image ** (1 / 2.4) - 0.055)


def load_picture(path, linear=True):
    """Float32 HxWx4 of a garment, hair or eye picture. Colour in linear light unless linear is False.
    Skins do not come through here, see skin.py."""
    from PIL import Image
    name = path.rsplit("/", 1)[-1]
    if name.startswith("skin_") or any(w in name for w in ("bare", "genital", "crotch", "aureol")):
        raise PermissionError("skins are read by skin.py only")
    data = np.asarray(Image.open(path).convert("RGBA"), np.float32) / 255.0
    if linear:
        data = np.concatenate([srgb_to_linear(data[..., :3]), data[..., 3:]], -1).astype(np.float32)
    return data
