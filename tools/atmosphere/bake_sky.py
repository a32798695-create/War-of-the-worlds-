"""Bake the clear-sky scattering tables used by the sky shader and by the CPU.

Physically based single scattering plus an isotropic multiple-scattering term
(after Hillaire 2020), with Rayleigh, Mie and ozone. Runs once, offline.

Writes
  textures/sky/sky_rayleigh.exr   48 slices of azimuth(32) x elevation(64), rgb
  textures/sky/sky_mie.exr        same layout, single Mie scattering, no phase
  resources/weather/sky_table.tres  light colours by sun elevation, for scripts

Units: radiance for a sun whose irradiance at the top of the atmosphere is 1.
"""
import os
import sys

import numpy as np
from numba import njit, prange

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from exr import write_exr  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))

GROUND = 6360.0
TOP = 6460.0
VIEW_ALTITUDE = 0.25
RAYLEIGH = np.array([5.802e-3, 13.558e-3, 33.1e-3])  # per km
MIE_SCATTER = 3.996e-3
MIE_EXTINCT = 4.44e-3
OZONE = np.array([0.650e-3, 1.881e-3, 0.085e-3])
ALBEDO = np.array([0.10, 0.11, 0.07])  # fields and forest

AZIMUTHS = 32
ELEVATIONS = 64
SUNS = 48
SUN_X_MIN = -0.42  # elevation = sign(x) * x * x * 90 degrees


@njit(cache=True)
def densities(h):
    h = max(h, 0.0)
    return np.exp(-h / 8.0), np.exp(-h / 1.2), max(0.0, 1.0 - abs(h - 25.0) / 15.0)


@njit(cache=True)
def ray_sphere(r, mu, radius):
    """Distance along a ray from radius r with zenith cosine mu to a sphere."""
    disc = r * r * (mu * mu - 1.0) + radius * radius
    if disc < 0.0:
        return -1.0
    root = np.sqrt(disc)
    near = -r * mu - root
    if near > 0.0 and radius < r:
        return near
    return -r * mu + root if radius >= r else -1.0


@njit(cache=True)
def transmittance(r, mu, steps=60):
    """To the top of the atmosphere; darkens softly as the sun disc sets."""
    distance = ray_sphere(r, mu, TOP)
    o_r = o_m = o_o = 0.0
    for i in range(steps):
        a = (i / steps) ** 2
        b = ((i + 1) / steps) ** 2
        t = (a + b) * 0.5 * distance
        dt = (b - a) * distance
        h = np.sqrt(r * r + t * t + 2.0 * r * mu * t) - GROUND
        dr, dm, do = densities(h)
        o_r += dr * dt
        o_m += dm * dt
        o_o += do * dt
    out = np.exp(-(RAYLEIGH * o_r + MIE_EXTINCT * o_m + OZONE * o_o))
    # Fraction of the sun's disc above the geometric horizon.
    horizon = -np.sqrt(max(0.0, 1.0 - (GROUND / r) ** 2))
    visible = (np.arcsin(mu) - np.arcsin(horizon)) / 0.0094 + 0.5
    visible = min(max(visible, 0.0), 1.0)
    return out * visible * visible * (3.0 - 2.0 * visible)


@njit(parallel=True, cache=True)
def transmittance_table(rows, cols):
    table = np.zeros((rows, cols, 3))
    for i in prange(rows):
        r = GROUND + (i / (rows - 1)) ** 2 * (TOP - GROUND)
        for j in range(cols):
            x = j / (cols - 1) * 2.0 - 1.0
            mu = np.sign(x) * x * x
            table[i, j] = transmittance(r, mu)
    return table


@njit(cache=True)
def lookup(table, r, mu):
    rows, cols = table.shape[0], table.shape[1]
    y = np.sqrt(min(max((r - GROUND) / (TOP - GROUND), 0.0), 1.0)) * (rows - 1)
    x = (np.sign(mu) * np.sqrt(abs(mu)) * 0.5 + 0.5) * (cols - 1)
    iy = min(int(y), rows - 2)
    ix = min(max(int(x), 0), cols - 2)
    fy, fx = y - iy, x - ix
    return ((table[iy, ix] * (1 - fx) + table[iy, ix + 1] * fx) * (1 - fy)
            + (table[iy + 1, ix] * (1 - fx) + table[iy + 1, ix + 1] * fx) * fy)


@njit(cache=True)
def march(trans, multi, r0, mu_v, mu_s, nu, steps, ground_bounce):
    """Returns (rayleigh + multiple scattering, mie without phase, luminance
    transfer for the multiple-scattering factor)."""
    ground_hit = ray_sphere(r0, mu_v, GROUND) if mu_v < 0.0 else -1.0
    distance = ground_hit if ground_hit > 0.0 else ray_sphere(r0, mu_v, TOP)
    phase_r = 3.0 / (16.0 * np.pi) * (1.0 + nu * nu)
    through = np.ones(3)
    ray = np.zeros(3)
    mie = np.zeros(3)
    transfer = np.zeros(3)
    use_multi = multi.shape[0] > 1
    for i in range(steps):
        a = (i / steps) ** 2
        b = ((i + 1) / steps) ** 2
        t = (a + b) * 0.5 * distance
        dt = (b - a) * distance
        r = np.sqrt(r0 * r0 + t * t + 2.0 * r0 * mu_v * t)
        dr, dm, do = densities(r - GROUND)
        sun_mu = (r0 * mu_s + t * nu) / r
        sun = lookup(trans, r, sun_mu)
        extinct = RAYLEIGH * dr + MIE_EXTINCT * dm + OZONE * do
        scatter_r = RAYLEIGH * dr
        scatter_m = MIE_SCATTER * dm
        step = np.exp(-extinct * dt)
        weight = through * (1.0 - step) / np.maximum(extinct, 1e-9)
        ray += weight * scatter_r * sun * phase_r
        mie += weight * scatter_m * sun
        transfer += weight * (scatter_r + scatter_m)
        if use_multi:
            ray += weight * (scatter_r + scatter_m) * lookup_multi(multi, r, sun_mu)
        through *= step
    if ground_hit > 0.0 and ground_bounce:
        r = GROUND
        sun_mu = (r0 * mu_s + ground_hit * nu) / r
        ray += through * lookup(trans, r + 0.01, sun_mu) * max(sun_mu, 0.0) * ALBEDO / np.pi
    return ray, mie, transfer


@njit(cache=True)
def lookup_multi(multi, r, mu):
    rows, cols = multi.shape[0], multi.shape[1]
    y = min(max((r - GROUND) / (TOP - GROUND), 0.0), 1.0) * (rows - 1)
    x = (mu * 0.5 + 0.5) * (cols - 1)
    iy = min(int(y), rows - 2)
    ix = min(max(int(x), 0), cols - 2)
    fy, fx = y - iy, x - ix
    return ((multi[iy, ix] * (1 - fx) + multi[iy, ix + 1] * fx) * (1 - fy)
            + (multi[iy + 1, ix] * (1 - fx) + multi[iy + 1, ix + 1] * fx) * fy)


@njit(parallel=True, cache=True)
def multi_table(trans, rows, cols):
    """Isotropic radiance added by all scattering orders above the first."""
    none = np.zeros((1, 1, 3))
    table = np.zeros((rows, cols, 3))
    n = 12
    iso = 1.0 / (4.0 * np.pi)
    for i in prange(rows):
        r = GROUND + 0.01 + i / (rows - 1) * (TOP - GROUND - 0.02)
        for j in range(cols):
            mu_s = j / (cols - 1) * 2.0 - 1.0
            sin_s = np.sqrt(max(0.0, 1.0 - mu_s * mu_s))
            second = np.zeros(3)
            factor = np.zeros(3)
            for a in range(n):
                mu = -1.0 + (a + 0.5) * 2.0 / n
                sin_v = np.sqrt(1.0 - mu * mu)
                for b in range(n):
                    phi = (b + 0.5) * 2.0 * np.pi / n
                    nu = mu * mu_s + sin_v * sin_s * np.cos(phi)
                    ray, mie, transfer = march(trans, none, r, mu, mu_s, nu, 24, True)
                    second += (ray + mie * iso) / (n * n)
                    factor += transfer / (n * n)
            table[i, j] = second / (1.0 - np.minimum(factor, 0.95))
    return table


@njit(parallel=True, cache=True)
def sky_tables(trans, multi, suns):
    ray_out = np.zeros((len(suns), ELEVATIONS, AZIMUTHS, 3))
    mie_out = np.zeros((len(suns), ELEVATIONS, AZIMUTHS, 3))
    r0 = GROUND + VIEW_ALTITUDE
    for s in prange(len(suns)):
        mu_s, sin_s = np.sin(suns[s]), np.cos(suns[s])
        for e in range(ELEVATIONS):
            t = e / (ELEVATIONS - 1)
            elevation = t * t * np.pi * 0.5
            mu, sin_v = np.sin(elevation), np.cos(elevation)
            for a in range(AZIMUTHS):
                phi = a / (AZIMUTHS - 1) * np.pi
                nu = mu * mu_s + sin_v * sin_s * np.cos(phi)
                ray, mie, _ = march(trans, multi, r0, mu, mu_s, nu, 72, True)
                ray_out[s, e, a] = ray
                mie_out[s, e, a] = mie
    return ray_out, mie_out


def henyey(nu, g):
    return (1.0 - g * g) / (4.0 * np.pi * (1.0 + g * g - 2.0 * g * nu) ** 1.5)


def sun_elevations(count):
    x = np.linspace(SUN_X_MIN, 1.0, count)
    return np.radians(np.sign(x) * x * x * 90.0)


def main():
    trans = transmittance_table(128, 512)
    multi = multi_table(trans, 24, 64)
    suns = sun_elevations(SUNS)
    ray, mie = sky_tables(trans, multi, suns)

    def atlas(volume):  # slices side by side for Godot's 3D texture importer
        return np.concatenate(list(volume), axis=1)

    out = os.path.join(ROOT, "textures/sky")
    write_exr(os.path.join(out, "sky_rayleigh.exr"), atlas(ray))
    write_exr(os.path.join(out, "sky_mie.exr"), atlas(mie))

    # Light colours for scripts, same sun spacing as the texture.
    elevation = (np.arange(ELEVATIONS) / (ELEVATIONS - 1)) ** 2 * np.pi * 0.5
    azimuth = np.arange(AZIMUTHS) / (AZIMUTHS - 1) * np.pi
    rows = []
    for s in range(SUNS):
        mu_s, sin_s = np.sin(suns[s]), np.cos(suns[s])
        nu = np.sin(elevation)[:, None] * mu_s + np.cos(elevation)[:, None] * sin_s * np.cos(azimuth)[None, :]
        sky = ray[s] + mie[s] * henyey(nu, 0.76)[..., None]
        # Irradiance on flat ground.
        weight = np.sin(elevation) * np.cos(elevation) * np.gradient(elevation)
        ring = np.trapezoid(sky, azimuth, axis=1) * 2.0
        irradiance = (ring * weight[:, None]).sum(axis=0)
        low = (elevation > np.radians(0.6)) & (elevation < np.radians(7.0))
        horizon = sky[low].mean(axis=0)
        row = [transmittance(GROUND + h, mu_s) for h in (0.25, 2.0, 8.5)]
        row += [irradiance, horizon[:4].mean(axis=0), horizon[-6:].mean(axis=0), horizon.mean(axis=0), sky[-6:].mean(axis=(0, 1))]
        rows.append(np.concatenate(row))
    table = np.array(rows, dtype=np.float32)
    values = ", ".join("%.6g" % v for v in table.reshape(-1))
    with open(os.path.join(ROOT, "resources/weather/sky_table.tres"), "w") as f:
        f.write('[gd_resource type="Resource" script_class="SkyTable" load_steps=2 format=3]\n\n')
        f.write('[ext_resource type="Script" path="res://scripts/systems/weather/sky_table.gd" id="1"]\n\n')
        f.write('[resource]\nscript = ExtResource("1")\n')
        f.write("rows = %d\ncolumns = %d\nsun_x_min = %g\n" % (table.shape[0], table.shape[1], SUN_X_MIN))
        f.write("values = PackedFloat32Array(%s)\n" % values)
    for deg in (60, 30, 10, 3, 0, -4, -10):
        s = int(np.argmin(abs(np.degrees(suns) - deg)))
        print("%6.1f deg  sun %s  E_sky %s  horizon %s  zenith %s" % (
            np.degrees(suns[s]), table[s, :3].round(3), table[s, 9:12].round(3), table[s, 18:21].round(4), table[s, 21:24].round(4)))


main()
