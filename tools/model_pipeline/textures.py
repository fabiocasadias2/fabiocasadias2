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


def hair_cards(W=1024, H=512, cols=16):
    """Atlas de mechas: 16 colunas (0–7 lisas, 8–11 onduladas/cacheadas, 12–13 crespas, 14 dread, 15 trança).
    RGB = brilho do fio (cinza; a cor vem do shader), A = cobertura. v = 0 raiz (topo) -> 1 ponta (base)."""
    cw = W // cols
    A = np.zeros((H, W)); L = np.zeros((H, W))
    rng = np.random.default_rng(11)
    y = np.arange(H)
    t = y / (H - 1)
    for c in range(cols):
        x0 = c * cw
        if c < 12:
            nstr = 70 if c < 8 else 60
            for s in range(nstr):
                cx = cw / 2 + rng.normal() * cw * 0.2
                amp = (0.6 if c < 8 else 3.5 + (c - 8) * 1.5) * rng.uniform(0.6, 1.4)
                fr = (rng.uniform(2, 5) if c < 8 else rng.uniform(5, 9)) * 2 * np.pi / H
                xs = cx + amp * np.sin(y * fr + rng.random() * 6.28) + (t ** 2) * rng.normal() * cw * 0.12
                start = rng.uniform(0, 0.15)
                end = rng.uniform(0.7, 1.0)
                alpha = ss_np(start, start + 0.05, t) * (1 - ss_np(end - 0.25, end, t))
                br = rng.uniform(0.6, 1.0)
                splat(A, L, x0, cw, xs, alpha * rng.uniform(0.7, 1.0), br, width=rng.uniform(0.6, 1.1))
        elif c < 14:
            # crespo: muitos laços pequenos
            for s in range(520):
                cx = cw / 2 + rng.normal() * cw * 0.22
                cy = rng.uniform(0.02, 0.95) * H
                r = rng.uniform(2.0, 5.0)
                ang = np.linspace(0, 2 * np.pi * rng.uniform(1.0, 2.0), 40)
                xs = cx + r * np.cos(ang); ys = cy + r * np.sin(ang) * 1.2
                for xx, yy in zip(xs, ys):
                    xi, yi = int(xx), int(yy)
                    if 0 <= xi < cw and 0 <= yi < H:
                        A[yi, x0 + xi] = min(1.0, A[yi, x0 + xi] + 0.5)
                        L[yi, x0 + xi] = max(L[yi, x0 + xi], rng.uniform(0.5, 1.0))
        elif c == 14:
            # dread: corda grossa torcida
            xx = np.arange(cw)
            for yi in range(H):
                half = cw * 0.38 * (1 - 0.3 * (yi / H) ** 2)
                d = np.abs(xx - cw / 2) / half
                a = np.clip(1.3 - d, 0, 1)
                tw = 0.6 + 0.4 * np.sin((yi * 0.35) + (xx - cw / 2) * 0.25)
                A[yi, x0:x0 + cw] = np.maximum(A[yi, x0:x0 + cw], a)
                L[yi, x0:x0 + cw] = np.maximum(L[yi, x0:x0 + cw], tw * (1 - 0.5 * d.clip(0, 1)))
        else:
            # trança: gomos alternados
            xx = np.arange(cw)
            for yi in range(H):
                ph = (yi / 18.0) % 1.0
                side = 1 if int(yi / 18.0) % 2 else -1
                d = np.abs(xx - cw / 2) / (cw * 0.42)
                a = np.clip(1.2 - d, 0, 1)
                shade = 0.55 + 0.45 * np.sin(np.pi * ph) * (0.7 + 0.3 * np.tanh(side * (xx - cw / 2) / 6))
                A[yi, x0:x0 + cw] = np.maximum(A[yi, x0:x0 + cw], a)
                L[yi, x0:x0 + cw] = np.maximum(L[yi, x0:x0 + cw], shade)
    A = np.clip(A, 0, 1)
    L = np.where(A > 0.01, np.clip(L, 0, 1), 0.5)
    img = np.dstack([L, L, L, A])
    Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT, "hair_cards.png"))


def ss_np(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def splat(A, L, x0, cw, xs, alpha, br, width=0.8):
    H = len(xs)
    for dx in (-2, -1, 0, 1, 2):
        xi = np.floor(xs).astype(int) + dx
        w = np.exp(-((xi + 0.5 - xs) / width) ** 2) * alpha
        ok = (xi >= 0) & (xi < cw)
        rows = np.arange(H)[ok]
        cols_ = x0 + xi[ok]
        A[rows, cols_] = np.clip(A[rows, cols_] + w[ok] * 0.9, 0, 1)
        L[rows, cols_] = np.maximum(L[rows, cols_], br * (w[ok] > 0.2))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    skin_detail()
    cloth_detail()
    hair_cards()
    print("ok")
