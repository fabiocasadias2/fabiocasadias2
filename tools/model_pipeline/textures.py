"""Texturas procedurais pequenas e repetíveis (sem terceiros): normal de detalhe da pele (poros) e do tecido
(malha de camisa esportiva), e o atlas de mechas dos cabelos (alpha + raiz). Saída em assets/models/player/."""
import os
import numpy as np
from PIL import Image

from common import ROOT

OUT = os.path.join(ROOT, "assets", "models", "player")


def periodic_noise(n, freq_lo, freq_hi, seed):
    rng = np.random.default_rng(seed)
    k = np.fft.fftfreq(n) * n
    kx, ky = np.meshgrid(k, k)
    kr = np.sqrt(kx ** 2 + ky ** 2)
    amp = ((kr >= freq_lo) & (kr <= freq_hi)) / np.maximum(kr, 1)
    ph = rng.normal(size=(n, n)) + 1j * rng.normal(size=(n, n))
    h = np.real(np.fft.ifft2(amp * ph))
    return (h - h.mean()) / (h.std() + 1e-9)


def height_to_normal(h, strength):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 0.5 * strength
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 0.5 * strength
    n = np.dstack([-gx, gy, np.ones_like(h)])   # verde = +Y (para cima na imagem)
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return (n * 0.5 + 0.5)


def save_rgb(a, name):
    Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, name))


def skin_detail(n=256):
    rng = np.random.default_rng(7)
    h = 0.35 * periodic_noise(n, 10, 40, 1)
    yy, xx = np.mgrid[0:n, 0:n]
    pits = np.zeros((n, n))
    for _ in range(900):
        cx, cy = rng.random(2) * n
        r = rng.uniform(0.8, 1.8)
        dx = (xx - cx + n / 2) % n - n / 2
        dy = (yy - cy + n / 2) % n - n / 2
        pits -= np.exp(-(dx * dx + dy * dy) / (r * r))
    h += 0.9 * pits
    # microsulcos cruzados
    h += 0.25 * periodic_noise(n, 40, 90, 2)
    save_rgb(height_to_normal(h, 0.6), "detail_skin_n.png")


def cloth_detail(n=256):
    yy, xx = np.mgrid[0:n, 0:n] / n
    cols = 32
    u = xx * cols
    v = yy * cols * 1.4
    # malha (jersey): colunas de "V"
    fu = np.abs((u % 1.0) - 0.5) * 2
    vv = (v + fu * 0.5) % 1.0
    h = np.sin(np.pi * vv) * (1 - 0.6 * fu ** 2)
    h += 0.15 * periodic_noise(n, 30, 120, 3)
    save_rgb(height_to_normal(h, 1.4), "detail_cloth_n.png")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    skin_detail()
    cloth_detail()
    print("ok")
