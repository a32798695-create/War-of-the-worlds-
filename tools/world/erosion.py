"""Landscape evolution: drainage-following river incision and droplet erosion."""
import heapq

import numpy as np
from numba import njit, prange

DR = np.array([-1, -1, -1, 0, 0, 1, 1, 1])
DC = np.array([-1, 0, 1, -1, 1, -1, 0, 1])
DL = np.array([1.41421356, 1.0, 1.41421356, 1.0, 1.0, 1.41421356, 1.0, 1.41421356])


@njit(cache=True)
def drain(h, fixed, order, recv, filled):
    """Priority flood from the fixed cells and the border. Fills `order` (outlet
    first) and `recv` (downstream neighbour). Every cell drains somewhere."""
    rows, cols = h.shape
    seen = np.zeros((rows, cols), np.bool_)
    heap = [(np.float64(0.0), np.int64(0))]
    heap.pop()
    for r in range(rows):
        for c in range(cols):
            if fixed[r, c] or r == 0 or c == 0 or r == rows - 1 or c == cols - 1:
                seen[r, c] = True
                filled[r, c] = h[r, c]
                recv[r * cols + c] = r * cols + c
                heapq.heappush(heap, (np.float64(h[r, c]), np.int64(r * cols + c)))
    n = 0
    while len(heap) > 0:
        z, i = heapq.heappop(heap)
        order[n] = i
        n += 1
        r, c = i // cols, i % cols
        for k in range(8):
            rr, cc = r + DR[k], c + DC[k]
            if rr < 0 or cc < 0 or rr >= rows or cc >= cols or seen[rr, cc]:
                continue
            seen[rr, cc] = True
            f = max(h[rr, cc], z + 0.0005 * DL[k])
            filled[rr, cc] = f
            recv[rr * cols + cc] = i
            heapq.heappush(heap, (np.float64(f), np.int64(rr * cols + cc)))
    return n


@njit(cache=True, parallel=True)
def steepest(filled, recv):
    """Prefer the steepest downhill neighbour over the flood parent."""
    rows, cols = filled.shape
    for r in prange(1, rows - 1):
        for c in range(1, cols - 1):
            i = r * cols + c
            if recv[i] == i:
                continue
            best = 0.0
            at = -1
            for k in range(8):
                s = (filled[r, c] - filled[r + DR[k], c + DC[k]]) / DL[k]
                if s > best:
                    best = s
                    at = (r + DR[k]) * cols + c + DC[k]
            if at >= 0:
                recv[i] = at


@njit(cache=True)
def incise(h, filled, order, recv, area, K, m, dx, dt):
    rows, cols = h.shape
    area[:] = dx * dx
    n = order.size
    hf = filled.ravel()
    kf = K.ravel()
    out = h.ravel()
    for j in range(n - 1, -1, -1):
        i = order[j]
        if recv[i] != i:
            area[recv[i]] += area[i]
    for j in range(n):
        i = order[j]
        q = recv[i]
        if q == i:
            continue
        dr = abs(i // cols - q // cols)
        dc = abs(i % cols - q % cols)
        l = dx * (1.41421356 if dr + dc == 2 else 1.0)
        f = kf[i] * dt * area[i] ** m / l
        v = (hf[i] + f * hf[q]) / (1.0 + f)
        hf[i] = v
        if v < out[i]:
            out[i] = v


@njit(cache=True, parallel=True)
def creep(h, D, fixed):
    """One explicit step of hillslope diffusion; D is 0..0.24 per cell."""
    rows, cols = h.shape
    out = h.copy()
    for r in prange(1, rows - 1):
        for c in range(1, cols - 1):
            if not fixed[r, c]:
                out[r, c] = h[r, c] + D[r, c] * (h[r - 1, c] + h[r + 1, c] + h[r, c - 1] + h[r, c + 1] - 4 * h[r, c])
    return out


def evolve(h, fixed, K, D, dx, dt, steps, m=0.45, log=None):
    """Stream-power incision with creep. Returns the surface and drainage area."""
    h = h.astype(np.float64).copy()
    n = h.size
    order = np.zeros(n, np.int64)
    recv = np.zeros(n, np.int64)
    filled = np.zeros_like(h)
    area = np.zeros(n, np.float64)
    for s in range(steps):
        drain(h, fixed, order, recv, filled)
        steepest(filled, recv)
        # Steepest descent can break the flood order; sort by filled height instead.
        o = np.argsort(filled, axis=None, kind="stable")
        incise(h, filled, o, recv, area, K, m, dx, dt)
        h = creep(h, D, fixed)
        if log and (s % 10 == 9 or s == steps - 1):
            log(f"  incision step {s + 1}/{steps}")
    return h, area.reshape(h.shape)


@njit(cache=True)
def _droplets(h, hard, rs, r0, c0, r1, c1, count, steps, inertia, capacity, min_slope, erode, deposit, evaporate, gravity, radius):
    rows, cols = h.shape
    np.random.seed(rs)
    # Brush weights
    size = 2 * radius + 1
    w = np.zeros((size, size))
    tot = 0.0
    for i in range(size):
        for j in range(size):
            d = np.sqrt((i - radius) ** 2 + (j - radius) ** 2)
            w[i, j] = max(0.0, radius - d)
            tot += w[i, j]
    w /= tot
    for _ in range(count):
        px = c0 + np.random.random() * (c1 - c0)
        py = r0 + np.random.random() * (r1 - r0)
        dx = dy = 0.0
        speed = 1.0
        water = 1.0
        sed = 0.0
        for s in range(steps):
            c, r = int(px), int(py)
            if r < radius + 1 or c < radius + 1 or r >= rows - radius - 2 or c >= cols - radius - 2:
                break
            u, v = px - c, py - r
            a, b, d, e = h[r, c], h[r, c + 1], h[r + 1, c], h[r + 1, c + 1]
            gx = (b - a) * (1 - v) + (e - d) * v
            gy = (d - a) * (1 - u) + (e - b) * u
            z = a * (1 - u) * (1 - v) + b * u * (1 - v) + d * (1 - u) * v + e * u * v
            dx = dx * inertia - gx * (1 - inertia)
            dy = dy * inertia - gy * (1 - inertia)
            l = np.sqrt(dx * dx + dy * dy)
            if l < 1e-9:
                break
            dx /= l
            dy /= l
            px += dx
            py += dy
            c2, r2 = int(px), int(py)
            if r2 < radius + 1 or c2 < radius + 1 or r2 >= rows - radius - 2 or c2 >= cols - radius - 2:
                break
            u2, v2 = px - c2, py - r2
            z2 = (h[r2, c2] * (1 - u2) + h[r2, c2 + 1] * u2) * (1 - v2) + (h[r2 + 1, c2] * (1 - u2) + h[r2 + 1, c2 + 1] * u2) * v2
            dz = z2 - z
            cap = max(-dz, min_slope) * speed * water * capacity
            if sed > cap or dz > 0:
                amount = min(dz, sed) if dz > 0 else (sed - cap) * deposit
                sed -= amount
                h[r, c] += amount * (1 - u) * (1 - v)
                h[r, c + 1] += amount * u * (1 - v)
                h[r + 1, c] += amount * (1 - u) * v
                h[r + 1, c + 1] += amount * u * v
            else:
                amount = min((cap - sed) * erode * hard[r, c], -dz)
                for i in range(size):
                    for j in range(size):
                        h[r + i - radius, c + j - radius] -= amount * w[i, j]
                sed += amount
            speed = np.sqrt(max(0.0, speed * speed - dz * gravity))
            water *= 1.0 - evaporate


@njit(cache=True, parallel=True)
def _droplet_tiles(h, hard, density, seed, tile, phase_r, phase_c, per_tile, steps, inertia, capacity, min_slope,
                   erode, deposit, evaporate, gravity, radius):
    rows, cols = h.shape
    tr, tc = rows // tile, cols // tile
    for k in prange(tr * tc):
        a, b = k // tc, k % tc
        if a % 2 != phase_r or b % 2 != phase_c:
            continue
        n = int(per_tile * density[a, b])
        if n > 0:
            _droplets(h, hard, seed + k, a * tile, b * tile, (a + 1) * tile, (b + 1) * tile, n, steps, inertia,
                      capacity, min_slope, erode, deposit, evaporate, gravity, radius)


def droplets(h, hard, total_per_cell, steps=60, seed=1, tile=256, passes=4, inertia=0.06, capacity=4.0, min_slope=0.01,
             erode=0.3, deposit=0.3, evaporate=0.02, gravity=4.0, radius=3, density=None):
    """Droplet erosion, deterministic and parallel: tiles are worked in a
    checkerboard so droplets of one phase never touch each other's cells."""
    h = h.astype(np.float64).copy()
    rows, cols = h.shape
    if density is None:
        density = np.ones((rows // tile, cols // tile))
    per = total_per_cell * tile * tile / passes
    for p in range(passes):
        for a in range(2):
            for b in range(2):
                _droplet_tiles(h, hard.astype(np.float64), density, seed + p * 1000003 + a * 7919 + b * 104729, tile, a, b,
                               per, steps, inertia, capacity, min_slope, erode, deposit, evaporate, gravity, radius)
    return h
