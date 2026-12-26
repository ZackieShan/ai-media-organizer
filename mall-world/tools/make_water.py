"""Sea-surface maps for the wave and the sea: an ocean spectrum (Phillips, after Tessendorf) turned into a height field
by inverse FFT, so they tile exactly and look like water rather than like noise.

    python3 tools/make_water.py        -> assets/water_n.png   normal of the surface (rgb), tileable
                                          assets/water_f.png   r = height, g = foam (where the surface folds), b = a second, finer height
"""
import os
import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets")
N = 1024


def ocean(n, size, wind, speed, seed, damp=0.001, align=2.0):
    """Height field of a patch `size` metres across under a wind of `speed` m/s; returns height and the fold map."""
    rng = np.random.default_rng(seed)
    k1 = np.fft.fftfreq(n, d=size / n) * 2 * np.pi
    kx, ky = np.meshgrid(k1, k1)
    k = np.hypot(kx, ky)
    k[0, 0] = 1e-6
    L = speed * speed / 9.81
    w = np.array(wind, np.float64) / np.linalg.norm(wind)
    cosf = (kx * w[0] + ky * w[1]) / k
    ph = np.exp(-1.0 / (k * L) ** 2) / k ** 4 * np.abs(cosf) ** align * np.exp(-(k * L * damp) ** 2)
    ph[0, 0] = 0
    h0 = (rng.normal(size=(n, n)) + 1j * rng.normal(size=(n, n))) * np.sqrt(ph / 2)
    # a real field: take the real part of the transform
    h = np.real(np.fft.ifft2(h0))
    h /= h.std()
    hk = np.fft.fft2(h)
    # horizontal displacement (choppiness) and its Jacobian: below zero the surface folds over itself, and that is foam
    dx = np.real(np.fft.ifft2(-1j * kx / k * hk)); dy = np.real(np.fft.ifft2(-1j * ky / k * hk))
    dxx = np.real(np.fft.ifft2(kx * kx / k * hk)); dyy = np.real(np.fft.ifft2(ky * ky / k * hk)); dxy = np.real(np.fft.ifft2(kx * ky / k * hk))
    lam = 1.1 / max(np.abs(dxx).std(), 1e-9)
    jac = (1 - lam * dxx) * (1 - lam * dyy) - (lam * dxy) ** 2
    gx = np.real(np.fft.ifft2(1j * kx * hk)); gy = np.real(np.fft.ifft2(1j * ky * hk))
    return h, jac, gx, gy


def unit(a, lo=1, hi=99):
    p0, p1 = np.percentile(a, lo), np.percentile(a, hi)
    return np.clip((a - p0) / (p1 - p0), 0, 1)


h, jac, gx, gy = ocean(N, 64.0, (1.0, 0.25), 9.0, 3)
h2, jac2, gx2, gy2 = ocean(N, 16.0, (0.8, 0.6), 4.0, 11, align=1.0)
s = 0.55 / gx.std()
nx, ny = -(gx * s + gx2 * 0.25 / gx2.std()), -(gy * s + gy2 * 0.25 / gy2.std())
nz = np.ones_like(nx)
ln = np.sqrt(nx * nx + ny * ny + nz * nz)
nrm = np.dstack([nx / ln, ny / ln, nz / ln]) * 0.5 + 0.5
Image.fromarray((nrm * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "water_n.png"))
def folds(j, cover):
    t = np.percentile(j, cover * 100)
    return np.clip((t - j) / (t - np.percentile(j, 0.5)), 0, 1) ** 0.7


foam = np.maximum(folds(jac, 0.14), folds(jac2, 0.06) * 0.6)
f = np.dstack([unit(h), np.clip(foam, 0, 1), unit(h2)])
Image.fromarray((f * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, "water_f.png"))
print("wrote water_n.png, water_f.png; foam cover %.3f" % (foam > 0.3).mean())
