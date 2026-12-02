"""Cabeça semi-realista (careca) esculpida em SDF a partir da cabeça do meshy_a sem cabelo (hipoly.build_head_mesh).

O meshy_a tem rosto de desenho (perfil achatado, crânio alto, olhos amendoados sem pálpebra). Aqui, sobre a SDF
da cabeça careca:
  1. crânio: topo 1,5 cm mais baixo (olhos na metade da cabeça), têmporas mais estreitas, nuca arredondada;
  2. suavização (tira facetas) mais forte no crânio do que no rosto;
  3. rosto: perfil com profundidade (testa/arco das sobrancelhas à frente dos olhos, nariz projetado, lábios com
     volume, queixo recuado em relação ao lábio), órbitas, globos oculares, pálpebras com espessura, sulco da
     pálpebra, asas do nariz e narinas, filtro, fenda da boca com cantos, maçãs do rosto sutis, mandíbula.
Saída: (v, f) da cabeça inteira (marching cubes), costurada ao corpo em hipoly.build().
"""
import os
import numpy as np

from common import CACHE
from hipoly import (log, ss, mesh_sdf, smin, smax, HEAD_BOX, SDF_H)

E = dict(ex=0.0318, ey=1.4560, re=0.0122, w=0.0150, up=0.0064, lo=0.0047)
TOP_DROP = 0.020          # quanto o topo do crânio desce
SIDE_SQUEEZE = 0.27       # compressão das laterais do crânio


def _sph(q, c, r):
    return np.sqrt(((q - c) ** 2).sum(-1)) - r


def _ell(q, c, r):
    k0 = np.sqrt((((q - c) / r) ** 2).sum(-1))
    k1 = np.sqrt((((q - c) / (r * r)) ** 2).sum(-1))
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


def _capsule(q, a, b, r):
    ab = b - a
    t = np.clip(((q - a) * ab).sum(-1) / (ab @ ab), 0, 1)
    c = a + t[..., None] * ab
    return np.sqrt(((q - c) ** 2).sum(-1)) - r


def base_sdf():
    p = os.path.join(CACHE, "head_sdf0.npy")
    if os.path.exists(p):
        return np.load(p).astype(np.float32), np.array(HEAD_BOX[0], float)
    import trimesh  # noqa
    d = np.load(os.path.join(CACHE, "head_mc.npz"))
    F = np.load(os.path.join(CACHE, "base168.npz"))["f"]
    log("SDF base da cabeça careca")
    S, lo = mesh_sdf(d["x"], F, HEAD_BOX[0], HEAD_BOX[1], SDF_H)
    np.save(p, S.astype(np.float16))
    return S, lo


def reshape_skull(S, lo, h):
    """Warp de domínio: amostra S em p' (o crânio aparece mais baixo e com têmporas mais estreitas)."""
    from scipy import ndimage
    j0 = int((1.36 - lo[1]) / h)
    sub = S[:, j0:, :]
    nx, ny, nz = sub.shape
    gx = lo[0] + np.arange(nx) * h
    gy = lo[1] + (j0 + np.arange(ny)) * h
    gz = lo[2] + np.arange(nz) * h
    X, Y, Z = np.meshgrid(gx, gy, gz, indexing="ij")
    # topo: estica a amostragem acima da testa -> superfície desce TOP_DROP no topo
    top = 1.581
    k = TOP_DROP / (top - TOP_DROP - 1.47)
    Ys = np.where(Y > 1.47, 1.47 + (Y - 1.47) * (1 + k * ss(1.47, 1.53, Y)), Y)
    # largura: o meshy_a tem crânio de 20 cm de largura (desenho); comprime as laterais (|x| > 4,5 cm)
    # para ~15,5 cm, mantendo olhos/nariz/boca no lugar
    prof = 0.55 * ss(1.35, 1.395, Y) + 0.45 * ss(1.41, 1.47, Y) - 0.35 * ss(1.52, 1.58, Y)
    c = 1.0 - SIDE_SQUEEZE * prof
    Xs = X * (1 + (1 / c - 1) * ss(0.03, 0.085, np.abs(X)))
    # nuca/occipital: crânio menos comprido
    Zs = np.where(Z > 0.0, Z / (1 - 0.06 * ss(1.40, 1.48, Y)), Z)
    coords = np.stack([(Xs - lo[0]) / h, (Ys - lo[1]) / h - j0, (Zs - lo[2]) / h])
    S[:, j0:, :] = ndimage.map_coordinates(sub, coords, order=1, mode="nearest").astype(np.float32)
    return S


def landmarks(S, lo, h):
    """z da superfície frontal (primeiro cruzamento de zero vindo de -Z) em alguns (x, y)."""
    def zf(x, y):
        i = int(round((x - lo[0]) / h)); j = int(round((y - lo[1]) / h))
        col = S[i, j, :]
        k = int(np.argmax(col < 0))
        a, b = col[k - 1], col[k]
        return lo[2] + (k - 1 + a / (a - b)) * h
    return dict(brow=zf(0.0, 1.488), glab=zf(0.0, 1.47), nose=zf(0.0, 1.415), mouth=zf(0.0, 1.392),
                chin=zf(0.0, 1.362), eye=zf(E["ex"], E["ey"]), cheek=zf(0.045, 1.425), browx=zf(0.03, 1.478))


def face_ops(f, q, L):
    X, Y, Z = q[..., 0], q[..., 1], q[..., 2]
    ax = np.abs(X)
    # --- perfil: empurra o terço médio para frente (nariz/maxila), recua o queixo e a região dos olhos
    # (campos aditivos suaves na distância: f -= deslocamento)
    nose_bridge = np.exp(-((X / 0.011) ** 2) - ((Y - 1.437) / 0.022) ** 2) * 0.0045
    maxilla = np.exp(-((X / 0.03) ** 2) - ((Y - 1.396) / 0.016) ** 2) * 0.0035
    chin_back = np.exp(-((X / 0.03) ** 2) - ((Y - 1.362) / 0.012) ** 2) * 0.0035
    f = f - nose_bridge - maxilla + chin_back
    # queixo: pequena bola central (queixo definido), mandíbula
    f = smin(f, _ell(q, np.array([0.0, 1.364, L["chin"] + 0.0105 + 0.0035]), np.array([0.016, 0.010, 0.010])), 0.006)
    # arco das sobrancelhas e glabela
    for s in (1.0, -1.0):
        f = smin(f, _capsule(q, np.array([0.013 * s, 1.4745, L["glab"] + 0.0072]),
                             np.array([0.040 * s, 1.4775, L["browx"] + 0.0125]), 0.0042), 0.010)
    # --- olhos
    for s in (1.0, -1.0):
        ex, ey = E["ex"] * s, E["ey"]
        cornea_z = L["brow"] + 0.0105
        ec = np.array([ex, ey, cornea_z + E["re"]])
        socket = _ell(q, np.array([ex + 0.001 * s, ey + 0.0005, cornea_z - 0.001]), np.array([0.0165, 0.0095, 0.0095]))
        f = smax(f, -socket, 0.005)
        d = np.sqrt(((q - ec) ** 2).sum(-1))
        u = (X - ex) * s
        v = Y - ey - 0.05 * u
        w = E["w"]
        t = np.clip(1 - (u / w) ** 2, 0, 1)
        up = E["up"] * t ** 0.6 * (1 - 0.15 * (u / w))
        lo_ = -E["lo"] * t ** 0.8 * (1 + 0.2 * (u / w))
        opening = np.minimum(np.minimum(up - v, v - lo_), w - np.abs(u))
        # globo liso integrado à pele (o olho em si é pintado na textura); pálpebras = bordas com espessura
        re = E["re"]
        f = smin(f, d - (re + 0.0003), 0.0035)
        inside_w = w * 1.02 - np.abs(u)
        upper = np.maximum(np.maximum(d - (re + 0.0011), up - v), -inside_w)
        f = smin(f, upper, 0.0018)
        tube_u = np.sqrt((v - up) ** 2 + (d - (re + 0.0004)) ** 2) - 0.0010
        f = smin(f, np.maximum(tube_u, -inside_w), 0.0012)
        tube_l = np.sqrt((v - lo_) ** 2 + (d - (re + 0.0002)) ** 2) - 0.0007
        f = smin(f, np.maximum(tube_l, -inside_w), 0.0012)
        lower = np.maximum(np.maximum(d - (re + 0.0006), v - lo_), -inside_w)
        f = smin(f, lower, 0.0018)
        # sulco da pálpebra superior
        crease = np.sqrt((d - (E["re"] + 0.0045)) ** 2 + np.maximum(0, np.abs(v - (up + 0.0055)) - 0.0005) ** 2)
        crease = np.maximum(crease, np.abs(u) - w * 0.95)
        f = smax(f, -(crease - 0.0006), 0.0012)
    # --- nariz: dorso fino, ponta, asas, narinas, columela
    tip_z = L["nose"]
    f = smin(f, _sph(q, np.array([0.0, 1.4158, tip_z + 0.0072]), 0.0074), 0.004)
    for s in (1.0, -1.0):
        f = smin(f, _ell(q, np.array([0.0125 * s, 1.4105, tip_z + 0.0135]), np.array([0.0058, 0.0055, 0.0065])), 0.0035)
        # sulco da asa
        ala = _ell(q, np.array([0.0185 * s, 1.411, tip_z + 0.016]), np.array([0.0025, 0.007, 0.004]))
        f = smax(f, -ala, 0.002)
        nost = _ell(q, np.array([0.0062 * s, 1.4055, tip_z + 0.0095]), np.array([0.0034, 0.0018, 0.0045]))
        f = smax(f, -nost, 0.0012)
    # --- boca
    mz = L["mouth"]
    my = 1.3915
    up_lip = _ell(q, np.array([0.0, my + 0.0040, mz + 0.0050]), np.array([0.0200, 0.0042, 0.0060]))
    up_lip = np.maximum(up_lip, -(Y - my))
    lo_lip = _ell(q, np.array([0.0, my - 0.0042, mz + 0.0055]), np.array([0.0175, 0.0046, 0.0060]))
    f = smin(f, up_lip, 0.0045)
    f = smin(f, lo_lip, 0.0045)
    # tubérculo do lábio superior
    f = smin(f, _ell(q, np.array([0.0, my + 0.0022, mz + 0.002]), np.array([0.005, 0.0025, 0.004])), 0.002)
    slit_y = my + 0.0006 - 0.0016 * (X / 0.021) ** 2
    slit = np.maximum(np.abs(Y - slit_y) - 0.0004, ax - 0.0215)
    slit = np.maximum(slit, Z - (mz + 0.009))
    f = smax(f, -slit, 0.0006)
    # filtro
    f = smax(f, -_ell(q, np.array([0.0, my + 0.011, mz - 0.0005]), np.array([0.0032, 0.0055, 0.0016])), 0.0015)
    # sulco mentolabial
    f = smax(f, -_ell(q, np.array([0.0, my - 0.0145, L["chin"] + 0.0022]), np.array([0.0135, 0.0028, 0.0022])), 0.003)
    return f


def sculpt(preview=False):
    from scipy import ndimage
    from skimage import measure
    h = SDF_H
    p1 = os.path.join(CACHE, "head_sdf1.npy")   # crânio remodelado + suavizado (apague se mudar reshape_skull)
    if os.path.exists(p1):
        S, lo = np.load(p1).astype(np.float32), np.array(HEAD_BOX[0], float)
    else:
        S, lo = base_sdf()
        S = reshape_skull(S, lo, h)
        g = [(lo[k] + np.arange(S.shape[k]) * h).astype(np.float32) for k in range(3)]
        X_, Y_, Z_ = g[0][:, None, None], g[1][None, :, None], g[2][None, None, :]
        face = (1 - ss(-0.045, -0.02, Z_)) * (1 - ss(1.50, 1.52, Y_)) * (1 - ss(0.06, 0.075, np.abs(X_)))
        w = np.clip(1 - face, 0, 1) * ss(1.355, 1.375, Y_)
        S = ndimage.gaussian_filter(S, 1.4) * (1 - w) + ndimage.gaussian_filter(S, 4.0) * w
        del X_, Y_, Z_, face, w
        np.save(p1, S.astype(np.float16))
    L = landmarks(S, lo, h)
    log("  marcos:", {k: round(float(v), 4) for k, v in L.items()})
    i0 = np.maximum(((np.array([-0.08, 1.345, -0.14]) - lo) / h).astype(int), 0)
    i1 = ((np.array([0.08, 1.51, -0.03]) - lo) / h).astype(int)
    gg = [(lo[k] + np.arange(i0[k], i1[k]) * h).astype(np.float32) for k in range(3)]
    q = np.stack(np.meshgrid(*gg, indexing="ij"), -1)
    sl = (slice(i0[0], i1[0]), slice(i0[1], i1[1]), slice(i0[2], i1[2]))
    S[sl] = face_ops(S[sl].copy(), q, L)
    del q
    log("marching cubes")
    if preview:   # só o bloco do rosto em resolução cheia
        sub = S[sl]
        v, f, _, _ = measure.marching_cubes(sub, 0.0, spacing=(h, h, h))
        v = v + lo + i0 * h
    else:
        v, f, _, _ = measure.marching_cubes(S, 0.0, spacing=(h, h, h))
        v = v + lo
    # marching_cubes do skimage gera faces com a normal para dentro em SDF negativa-dentro -> inverte
    pass
    return v, f.astype(np.int64), L


if __name__ == "__main__":
    import sys
    v, f, L = sculpt(preview="--preview" in sys.argv)
    np.savez(os.path.join(CACHE, "face_preview.npz" if "--preview" in sys.argv else "head_sculpt.npz"), v=v, f=f)
    log("ok", len(v), len(f))
