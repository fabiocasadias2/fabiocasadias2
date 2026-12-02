"""Cabelos em HAIR CARDS (Agente 3B): 16 cortes (ids de AppearanceIds) gerados sobre o couro cabeludo REAL do LOD0.

Cada corte = casca base (escura, colada ao couro, com textura de fios; dá volume e esconde a pele sob os cards)
+ cards (faixas de quads com textura alpha de mechas, ao longo de um "fio guia" que sai da raiz, segue um campo de
direção do penteado, gravidade/cachos e não atravessa a cabeça). Espaço: local do osso Head (posição - junta Head).

Atributos exportados por vértice:
  UV        = textura de mechas (u na coluna da variação, v 0 = raiz -> 1 = ponta)
  UV2.x     = limiar de entradas: o card some quando recede > limiar (shader, veterano); UV2.y = 1 na casca
  COLOR     = (AO, 0, variação da mecha, 0)
  TANGENT   = direção do fio (brilho anisotrópico Kajiya-Kay)
Saída: _cache/hair_<estilo>_lod<k>.bin/.json -> build_godot_meshes.gd -> assets/models/player/hair/*.res
"""
import json
import os
import numpy as np
from scipy.spatial import cKDTree

from common import CACHE
from hipoly import ss

COLS = 16          # colunas no atlas de mechas: 0–7 lisas, 8–11 onduladas/cacheadas, 12–13 crespas, 14 dread, 15 trança
STYLES = ["careca", "raspado", "militar", "moicano", "topete", "black_power", "dreads", "trancas_nago",
          "rabo_cavalo", "coque_samurai", "cacheado_curto", "liso_longo", "franja", "undercut", "descolorido",
          "ondulado_medio"]
HEAD_J = np.array([0.0, 1.3665, 0.02])
SKC = np.array([0.0, 1.47, 0.005])     # centro aproximado do crânio (direções/azimute)


# ------------------------------------------------------------------------------------------------ couro cabeludo

def load_scalp():
    d = np.load(os.path.join(CACHE, "player_lod0_dbg.npz"))
    V, F, sc = d["v"], d["f"], d["scalp"]
    head = d["head"]
    keep = (head[F].min(1) > 0.5) & (V[F][:, :, 1].min(1) > 1.33)
    return V, F[keep], sc


def sample_surface(V, F, n, rng, weight=None):
    A = 0.5 * np.linalg.norm(np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]), axis=1)
    w = A if weight is None else A * weight
    p = w / w.sum()
    fi = rng.choice(len(F), n, p=p)
    r1, r2 = rng.random(n), rng.random(n)
    s = np.sqrt(r1)
    b = np.c_[1 - s, s * (1 - r2), s * r2]
    P = (V[F[fi]] * b[:, :, None]).sum(1)
    return P, fi, b


def face_normals(V, F):
    n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]])
    return n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-12)


def azimuth(P):
    return np.arctan2(P[:, 0], -(P[:, 2] - SKC[2]))


def hairline_y(a, recede=0.0):
    """Altura da linha do cabelo por azimute (0 = frente). Igual ao campo do couro cabeludo do corpo."""
    aa = np.abs(a)
    hl = np.where(aa < 0.5, 1.508 - 0.006 * (aa / 0.5) ** 2,
                  np.where(aa < 1.15, 1.502 + (1.47 - 1.502) * ss(0.5, 1.15, aa),
                           np.where(aa < 1.75, 1.47 + (1.405 - 1.47) * ss(1.2, 1.7, aa),
                                    1.405 + (1.372 - 1.405) * ss(1.9, 2.6, aa))))
    return hl + recede * recede_need(a)


def recede_need(a):
    """Quanto (m) a linha sobe com entradas máximas: muito nas têmporas, menos no meio da testa, nada atrás."""
    aa = np.abs(a)
    return (0.016 + 0.024 * np.exp(-((aa - 0.6) / 0.3) ** 2)) * (1 - ss(1.1, 1.5, aa))


class Scalp:
    def __init__(self):
        V, F, sc = load_scalp()
        self.V, self.F = V, F
        rng = np.random.default_rng(0)
        P, fi, _ = sample_surface(V, F, 60000, rng)
        self.P = P
        self.N = face_normals(V, F)[fi]
        self.tree = cKDTree(P)

    def nearest(self, Q):
        d, i = self.tree.query(Q)
        return self.P[i], self.N[i]

    def push_out(self, Q, off):
        q, n = self.nearest(Q)
        h = ((Q - q) * n).sum(1)
        bad = h < off
        Q = Q.copy()
        Q[bad] += n[bad] * (off - h[bad])[:, None]
        return Q

    def outward(self, Q):
        _, n = self.nearest(Q)
        return n


# ------------------------------------------------------------------------------------------------ estilos

def tangentize(d, n):
    d = d - n * (d * n).sum(1, keepdims=True)
    return d / (np.linalg.norm(d, axis=1, keepdims=True) + 1e-12)


def dir_back(P, n):
    """Penteado para trás/baixo (natural)."""
    a = azimuth(P)
    d = np.c_[np.sin(a) * 0.3, -0.35 + 0.0 * a, np.ones(len(P))]
    return tangentize(d, n)


def dir_down(P, n):
    return tangentize(np.tile([0.0, -1.0, 0.0], (len(P), 1)) + 0.0001, n)


def dir_from_crown(P, n, crown=np.array([0.0, 1.55, 0.04])):
    d = P - crown
    d[:, 1] = np.minimum(d[:, 1], 0) - 0.02
    return tangentize(d, n)


def dir_forward(P, n):
    d = np.c_[P[:, 0] * 0.3, -0.25 * np.ones(len(P)), -np.ones(len(P))]
    return tangentize(d, n)


def dir_to_point(P, n, target):
    return tangentize(target - P, n)


# parâmetros: zone(P,a) -> peso de densidade (0 = sem cabelo), length, width, layers etc.
def style_params(style):
    S = dict(shell=0.0025, shell_tex=0, cards=[])
    top = lambda P, a: ss(1.50, 1.53, P[:, 1]) * (np.abs(P[:, 0]) < 0.06)  # noqa: E731
    if style == "militar":
        S.update(shell=0.002)
        S["cards"] = [dict(n=900, length=(0.010, 0.016), width=0.010, cols=(0, 8), dirf=dir_back, lift=0.1,
                           gravity=0.0, zone=lambda P, a: 0.4 + 0.6 * ss(1.47, 1.52, P[:, 1]), off=0.0025, segs=2)]
    elif style == "moicano":
        S.update(shell=0.0035, zone=lambda P, a: (np.abs(P[:, 0]) < 0.026).astype(float))
        S["cards"] = [dict(n=260, length=(0.045, 0.075), width=0.016, cols=(0, 8), dirf=lambda P, n: tangentize(
            np.c_[np.zeros(len(P)), np.ones(len(P)) * 0.4, np.ones(len(P)) * 0.6], n), lift=1.6, gravity=-0.3,
            zone=lambda P, a: (np.abs(P[:, 0]) < 0.022).astype(float), off=0.003, stiff=True)]
    elif style == "topete":
        S.update(shell=0.005)
        S["cards"] = [
            dict(n=300, length=(0.016, 0.026), width=0.013, cols=(0, 8), dirf=dir_back, lift=0.25, gravity=0.1,
                 zone=lambda P, a: 1 - 0.8 * top(P, a), off=0.004),
            dict(n=320, length=(0.06, 0.09), width=0.018, cols=(0, 8), dirf=lambda P, n: tangentize(
                np.c_[P[:, 0] * 0.2, np.ones(len(P)) * 0.7, np.ones(len(P)) * 0.45], n), lift=1.1, gravity=0.9,
                 zone=lambda P, a: ss(1.495, 1.52, P[:, 1]) * (np.abs(P[:, 0]) < 0.055) * (P[:, 2] < 0.05), off=0.006,
                 stiff=True),
        ]
    elif style == "black_power":
        S.update(shell=0.055, shell_tex=12, shell_round=True)
        S["cards"] = [dict(n=1000, length=(0.025, 0.04), width=0.02, cols=(12, 14), segs=3, dirf=lambda P, n: tangentize(
            np.c_[np.zeros(len(P)), np.ones(len(P)), np.zeros(len(P))] + 0.3 * (P - SKC), n), lift=2.5, gravity=0.0,
            zone=lambda P, a: np.ones(len(P)), off=0.05, curl=0.6)]
    elif style == "dreads":
        S.update(shell=0.008, shell_tex=14)
        S["cards"] = [dict(n=90, length=(0.13, 0.20), width=0.016, cols=(14, 15), dirf=dir_from_crown, lift=0.5,
                           gravity=1.4, zone=lambda P, a: ss(1.45, 1.50, P[:, 1]) + (np.abs(a) > 1.4), off=0.008,
                           cross=True)]
    elif style == "trancas_nago":
        S.update(shell=0.0025, shell_tex=15)
        band = lambda P, a: (np.abs(((P[:, 0] + 0.00675) / 0.0135) % 1.0 - 0.5) < 0.12).astype(float)  # noqa: E731
        S["cards"] = [dict(n=420, length=(0.035, 0.05), width=0.0085, cols=(15, 16), dirf=lambda P, n: tangentize(
            np.c_[np.zeros(len(P)), -0.25 * np.ones(len(P)), np.ones(len(P))], n), lift=0.0, gravity=0.0,
            zone=band, off=0.0035, follow=True, segs=3)]
    elif style == "rabo_cavalo":
        S.update(shell=0.004)
        tgt = np.array([0.0, 1.47, 0.12])
        S["cards"] = [
            dict(n=420, length=(0.07, 0.13), width=0.016, cols=(0, 8), dirf=lambda P, n: dir_to_point(P, n, tgt),
                 lift=0.05, gravity=0.0, zone=lambda P, a: np.ones(len(P)), off=0.003, follow=True, stop_at=tgt),
            dict(n=60, length=(0.16, 0.22), width=0.022, cols=(0, 8), root=tgt, rootspread=0.012,
                 dirf=None, lift=0.0, gravity=1.6, off=0.0, ponytail=True),
        ]
    elif style == "coque_samurai":
        S.update(shell=0.004, zone=lambda P, a: ss(1.495, 1.515, P[:, 1]))
        tgt = np.array([0.0, 1.545, 0.075])
        S["cards"] = [
            dict(n=300, length=(0.05, 0.1), width=0.016, cols=(0, 8), dirf=lambda P, n: dir_to_point(P, n, tgt),
                 lift=0.05, gravity=0.0, zone=lambda P, a: ss(1.495, 1.515, P[:, 1]), off=0.003, follow=True,
                 stop_at=tgt),
            dict(n=45, length=(0.035, 0.05), width=0.03, cols=(8, 12), root=tgt, rootspread=0.008, dirf=None,
                 lift=0.0, gravity=0.0, off=0.0, bun=True),
        ]
    elif style == "descolorido":
        # curto torcido/espetado, pontas descoloridas (shader `tips`)
        S.update(shell=0.008, shell_tex=8, shell_round=True)
        S["cards"] = [dict(n=850, length=(0.024, 0.04), width=0.012, cols=(8, 12), dirf=dir_back, lift=1.0,
                           gravity=0.1, zone=lambda P, a: 0.4 + 0.6 * ss(1.47, 1.52, P[:, 1]), off=0.006, curl=0.4,
                           segs=3)]
    elif style == "cacheado_curto":
        S.update(shell=0.011, shell_tex=8, shell_round=True)
        S["cards"] = [dict(n=1000, length=(0.018, 0.03), width=0.013, cols=(8, 12), dirf=dir_back, lift=0.6,
                           gravity=0.2, zone=lambda P, a: 0.5 + 0.5 * ss(1.47, 1.52, P[:, 1]), off=0.008, curl=0.7,
                           segs=3)]
    elif style == "liso_longo":
        S.update(shell=0.006)
        S["cards"] = [dict(n=480, length=(0.17, 0.24), width=0.024, cols=(0, 8), dirf=lambda P, n: tangentize(
            np.c_[np.sign(P[:, 0]) * 0.8 + P[:, 0] * 5, -0.8 * np.ones(len(P)), np.ones(len(P)) * 0.4], n),
            lift=0.0, gravity=2.2, zone=lambda P, a: np.ones(len(P)), off=0.004, layered=3, follow=True)]
    elif style == "franja":
        S.update(shell=0.006)
        S["cards"] = [dict(n=520, length=(0.07, 0.10), width=0.018, cols=(0, 8), dirf=lambda P, n: dir_from_crown(
            P, n, np.array([0.0, 1.565, 0.05])), lift=0.2, gravity=0.8, zone=lambda P, a: np.ones(len(P)),
            off=0.005, min_y_front=1.486, layered=2)]
    elif style == "undercut":
        S.update(shell=0.004, zone=lambda P, a: ss(1.49, 1.51, P[:, 1]))
        S["cards"] = [dict(n=380, length=(0.06, 0.09), width=0.017, cols=(0, 8), dirf=lambda P, n: tangentize(
            np.c_[np.ones(len(P)) * 0.55, 0.1 * np.ones(len(P)), np.ones(len(P))], n), lift=0.6, gravity=0.5,
            zone=lambda P, a: ss(1.49, 1.51, P[:, 1]), off=0.005)]
    elif style == "ondulado_medio":
        S.update(shell=0.008, shell_tex=8)
        S["cards"] = [dict(n=520, length=(0.09, 0.13), width=0.022, cols=(8, 12), dirf=dir_from_crown, lift=0.05,
                           gravity=1.6, zone=lambda P, a: np.ones(len(P)), off=0.005, curl=0.3, layered=2,
                           follow=True)]
    return S


# ------------------------------------------------------------------------------------------------ geometria

class Mesh:
    def __init__(self):
        self.v, self.n, self.t, self.uv, self.uv2, self.c, self.f = [], [], [], [], [], [], []

    def add(self, v, n, t, uv, uv2, c):
        i = len(self.v)
        self.v.append(v); self.n.append(n); self.t.append(t); self.uv.append(uv); self.uv2.append(uv2); self.c.append(c)
        return i

    def arrays(self):
        return (np.array(self.v), np.array(self.n), np.array(self.t), np.array(self.uv), np.array(self.uv2),
                np.array(self.c), np.array(self.f, np.int64).reshape(-1, 3))


def build_shell(M, scalp, S, zone_w, lod, rng):
    """Casca: o couro cabeludo (onde há cabelo) deslocado `shell` ao longo da normal, borda afinando."""
    V, F = scalp.V, scalp.F
    a = azimuth(V)
    hl = hairline_y(a)
    above = ss(hl - 0.004, hl + 0.004, V[:, 1])
    z = S.get("zone")
    zw = z(V, a) if z is not None else np.ones(len(V))
    w = above * zw
    keepf = w[F].max(1) > 0.05
    Fk = F[keepf]
    used = np.unique(Fk)
    rm = -np.ones(len(V), int); rm[used] = np.arange(len(used))
    Vn = np.zeros((len(V), 3))
    fn = face_normals(V, F)
    for k in range(3):
        np.add.at(Vn, F[:, k], fn)
    Vn /= np.linalg.norm(Vn, axis=1, keepdims=True) + 1e-12
    shell = S["shell"] if S.get("shell_round") else min(S["shell"], 0.0028)
    th = shell * np.clip(w, 0, 1) ** 1.2
    if S.get("shell_round"):
        # volume (afro/cacheado): empurra para um elipsoide arredondado
        th = th * (0.75 + 0.25 * ss(1.40, 1.52, V[:, 1]))
    P = V + Vn * (th + 0.0008)[:, None]
    margin = V[:, 1] - hl
    thr = np.clip(margin / np.maximum(recede_need(a), 1e-3), 0, 9)
    base = len(M.v)
    col0 = S.get("shell_tex", 0)
    for i in used:
        # UV da casca: coordenadas esféricas (repete a textura de fios); v ao longo do penteado (de cima p/ baixo)
        el = np.arcsin(np.clip((P[i, 1] - SKC[1]) / 0.11, -1, 1))
        u = (col0 + 0.5) / COLS + 0.0
        M.add(P[i], Vn[i], np.array([0.0, -1.0, 0.0, 1.0]), np.array([u, 0.5 - el * 0.3]),
              np.array([thr[i] if margin[i] < 0.03 else 9.0, 1.0]), np.array([0.6 + 0.4 * w[i], 0, 0.5, 0]))
    for t in Fk:
        M.f.extend([base + rm[t[0]], base + rm[t[1]], base + rm[t[2]]])
    return P, Vn


def strand(scalp, root, n0, d0, length, segs, lift, gravity, curl, rng, stiff=False, stop_at=None, off=0.003,
           follow=False):
    pts = [root + n0 * off]
    d = d0 * (1 - min(lift, 1.0) * 0.5) + n0 * lift * 0.5
    d /= np.linalg.norm(d)
    seg = length / segs
    ph = rng.random() * 6.28
    for k in range(segs):
        p = pts[-1] + d * seg
        if curl > 0:
            q = np.cross(d, n0); q /= np.linalg.norm(q) + 1e-9
            p += q * np.sin(ph + k * 1.9) * curl * seg * 0.8
        p = scalp.push_out(p[None], off * (0.6 if follow else 1.0))[0] if p[1] > 1.33 else p
        if stop_at is not None and np.linalg.norm(p - stop_at) < 0.012:
            pts.append(p)
            break
        pts.append(p)
        nd = p - pts[-2]
        nd /= np.linalg.norm(nd) + 1e-9
        g = np.array([0.0, -1.0, 0.0]) * gravity * (0.25 if stiff else 0.45) * (k + 1) / segs
        if follow:
            _, nn = scalp.nearest(p[None])
            nd = nd - nn[0] * (nd @ nn[0]) * 0.9
        d = nd + g
        d /= np.linalg.norm(d) + 1e-9
    return np.array(pts)


def add_card(M, pts, normals_out, width, col, ao0, thr, rng, taper=0.35, cross=False):
    n = len(pts)
    if n < 2:
        return
    var = rng.random()
    u0 = (col + 0.04) / COLS
    u1 = (col + 0.96) / COLS
    planes = [0.0, np.pi / 2] if cross else [0.0]
    for pl in planes:
        idx = []
        for k in range(n):
            t = pts[min(k + 1, n - 1)] - pts[max(k - 1, 0)]
            t /= np.linalg.norm(t) + 1e-9
            no = normals_out[k]
            b = np.cross(t, no)
            b /= np.linalg.norm(b) + 1e-9
            if pl:
                b = no - t * (no @ t)
                b /= np.linalg.norm(b) + 1e-9
            w = width * (1 - (1 - taper) * (k / (n - 1)) ** 1.5) * 0.5
            v = k / (n - 1)
            ao = ao0 + (1 - ao0) * min(1.0, v * 1.6)
            nn = no
            tg = np.r_[t, 1.0]
            i0 = M.add(pts[k] - b * w, nn, tg, np.array([u0, v]), np.array([thr, 0.0]), np.array([ao, 0, var, 0]))
            i1 = M.add(pts[k] + b * w, nn, tg, np.array([u1, v]), np.array([thr, 0.0]), np.array([ao, 0, var, 0]))
            idx.append((i0, i1))
        for k in range(n - 1):
            a0, a1 = idx[k]; b0, b1 = idx[k + 1]
            M.f.extend([a0, b0, a1, a1, b0, b1])


LOD_SCALE = [0.8, 0.22, 0.0]
LOD_SEGS = [5, 3, 2]


def build_style(style, lod, scalp):
    rng = np.random.default_rng(hash(style) % 2 ** 32)
    S = style_params(style)
    M = Mesh()
    if style in ("careca", "raspado"):
        return M
    build_shell(M, scalp, S, None, lod, rng)
    if LOD_SCALE[lod] <= 0:
        return M
    for C in S["cards"]:
        n = max(6, int(C["n"] * LOD_SCALE[lod]))
        segs = (C.get("segs", LOD_SEGS[0]) if lod == 0 else LOD_SEGS[lod]) + (2 if C["length"][1] > 0.1 and lod == 0 else 0)
        width = C["width"] * (1.0 if lod == 0 else 1.6)
        if C.get("root") is not None:
            # rabo de cavalo / coque: raízes num ponto
            for i in range(n):
                r = C["root"] + rng.normal(size=3) * C["rootspread"]
                if C.get("bun"):
                    dd = rng.normal(size=3); dd /= np.linalg.norm(dd)
                    pts = np.array([r + dd * 0.005 * k + np.cross(dd, [0, 1, 0]) * 0.008 * np.sin(k) for k in range(4)])
                    outs = np.tile(dd, (len(pts), 1))
                    add_card(M, pts, outs, width, rng.integers(*C["cols"]), 0.6, 9.0, rng)
                    continue
                d0 = np.array([0.0, -0.3, 1.0]) + rng.normal(size=3) * 0.15
                d0 /= np.linalg.norm(d0)
                L = rng.uniform(*C["length"])
                pts = [r]
                d = d0
                for k in range(segs + 2):
                    p = pts[-1] + d * L / (segs + 2)
                    pts.append(p)
                    d = d + np.array([0, -1.0, 0]) * C["gravity"] * 0.35
                    d /= np.linalg.norm(d)
                pts = np.array(pts)
                outs = np.tile(np.array([0.0, 0.0, 1.0]), (len(pts), 1))
                add_card(M, pts, outs, width, rng.integers(*C["cols"]), 0.55, 9.0, rng, taper=0.25)
            continue
        a_all = azimuth(scalp.V)
        hl = hairline_y(a_all)
        zw_v = C["zone"](scalp.V, a_all) * ss(hl + 0.001, hl + 0.008, scalp.V[:, 1])
        fw = np.clip(zw_v[scalp.F].mean(1), 0, 1)
        if fw.sum() < 1e-6:
            continue
        layers = C.get("layered", 1)
        for layer in range(layers):
            P, fi, b = sample_surface(scalp.V, scalp.F, n // layers, rng, weight=fw + 1e-9)
            N0 = face_normals(scalp.V, scalp.F)[fi]
            a = azimuth(P)
            if C.get("min_y_front"):
                ok = ~((np.abs(a) < 0.9) & (P[:, 1] < C["min_y_front"]))
                P, N0, a = P[ok], N0[ok], a[ok]
            D = C["dirf"](P, N0) if C["dirf"] is not None else N0
            margin = P[:, 1] - hairline_y(a)
            thr = np.where(margin < 0.045, np.clip(margin / np.maximum(recede_need(a), 1e-3), 0, 9), 9.0)
            for i in range(len(P)):
                if margin[i] < 0.003:
                    continue
                L = rng.uniform(*C["length"]) * (1 - 0.25 * layer)
                d0 = D[i] + rng.normal(size=3) * 0.12
                d0 /= np.linalg.norm(d0)
                off = C["off"] + layer * 0.004
                pts = strand(scalp, P[i], N0[i], d0, L, segs, C["lift"], C["gravity"], C.get("curl", 0.0), rng,
                             stiff=C.get("stiff", False), stop_at=C.get("stop_at"), off=off, follow=C.get("follow", False))
                outs = np.array([scalp.outward(pts[k][None])[0] if pts[k][1] > 1.36 else N0[i] for k in range(len(pts))])
                # normal "macia": média entre a do couro e a direção radial (cabelo parece volume, não papel)
                rad = pts - SKC
                rad /= np.linalg.norm(rad, axis=1, keepdims=True)
                outs = outs * 0.5 + rad * 0.5
                outs /= np.linalg.norm(outs, axis=1, keepdims=True)
                col = rng.integers(*C["cols"])
                add_card(M, pts, outs, width * rng.uniform(0.8, 1.2), col, 0.35 + 0.15 * layer, thr[i], rng,
                         cross=C.get("cross", False))
    return M


def export(style, lod, M):
    v, n, t, uv, uv2, c, f = M.arrays()
    if len(v) == 0:
        return 0
    v = v - HEAD_J
    arrays = {"vertex": v, "normal": n, "tangent": t, "uv": uv, "uv2": uv2, "color": c}
    blob, layout, off = [], [], 0
    for k, a in arrays.items():
        a = np.ascontiguousarray(a, np.float32)
        layout.append({"name": k, "offset": off, "count": int(a.size), "cols": int(a.shape[1])})
        blob.append(a.tobytes()); off += a.size * 4
    fi = np.ascontiguousarray(f[:, ::-1], np.int32)
    layout.append({"name": "index", "offset": off, "count": int(fi.size), "cols": 3, "int": True})
    blob.append(fi.tobytes())
    base = os.path.join(CACHE, f"hair_{style}_lod{lod}")
    with open(base + ".bin", "wb") as fh:
        fh.write(b"".join(blob))
    with open(base + ".json", "w") as fh:
        json.dump({"layout": layout, "style": style, "lod": lod, "triangles": int(len(f)), "vertex_count": int(len(v))}, fh)
    return len(f)


def build_all():
    scalp = Scalp()
    out = {}
    for st in STYLES:
        for lod in range(3):
            M = build_style(st, lod, scalp)
            out[(st, lod)] = export(st, lod, M)
        print(st, [out[(st, l)] for l in range(3)], flush=True)
    with open(os.path.join(CACHE, "hair_index.json"), "w") as fh:
        json.dump({"styles": STYLES}, fh)


if __name__ == "__main__":
    build_all()
