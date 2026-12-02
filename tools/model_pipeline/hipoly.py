"""High-poly "limpo" do jogador a partir do meshy_a (o ÚNICO modelo base — decisão do dono).

O meshy_a é um menino estilizado com facetas grandes de "low poly art" esculpidas em 515 mil triângulos, cabelo
em blocos e rosto de desenho (sobrancelhas em barra, olhos amendoados de 7 cm, sem pálpebras). Para o jogador
semi-realista:
  1. normaliza (frente -Z, pés em Y=0, 1,68 m com o cabelo original);
  2. CORPO: tira as facetas sem perder os detalhes finos — gaiola decimada (4 mil tri) subdividida por Loop
     (forma orgânica lisa) + detalhe = distância normal do original à gaiola de 8 mil tri (punhos, gola,
     escudo, listras do calção, faixas do meião, cadarço, travas);
  3. CABEÇA: suavização regional (facetas da mandíbula, barras das sobrancelhas, amêndoas dos olhos), cabeça
     10 % menor com pivô no pescoço e rosto mais estreito (proporção realista), careca por preenchimento
     biarmônico (C1 com testa/têmporas/nuca, puxado de leve para um elipsoide de crânio), orelhas preservadas;
  4. ROSTO esculpido por operações implícitas ao longo da normal: globos oculares, pálpebras, sulco da pálpebra,
     asas e narinas, lábios, filtro, queixo, arco das sobrancelhas suave.
Saída: _cache/hipoly.npz (v, f, campos auxiliares) — usado pelo bake e pela malha low-poly.
"""
import os
import time
import numpy as np
import scipy.sparse as sp
import trimesh

from common import CACHE, REF

T0 = time.time()
HEIGHT_WITH_HAIR = 1.68
HEAD_SCALE = 0.90          # cabeça menor (o meshy_a tem cabeça de desenho)
FACE_NARROW = 0.92         # rosto mais estreito abaixo dos olhos
NECK_PIVOT = np.array([0.0, 1.335, 0.02])


def log(*a):
    print(f"[hipoly {time.time() - T0:6.1f}s]", *a, flush=True)


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def adjacency_P(n, F):
    e = np.r_[F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]
    e = np.r_[e, e[:, ::-1]]
    A = sp.coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(n, n)).tocsr()
    A.data[:] = 1
    deg = np.asarray(A.sum(1)).ravel()
    return sp.diags(1 / np.maximum(deg, 1)) @ A


def vnormals(V, F):
    return np.asarray(trimesh.Trimesh(V, F, process=False).vertex_normals)


# ------------------------------------------------------------------------------------------------ 1. base

def load_base():
    p = os.path.join(CACHE, "base168.npz")
    if os.path.exists(p):
        d = np.load(p)
        return d["v"], d["f"]
    m = trimesh.load(os.path.join(REF, "meshy_a_37906a.glb"), force="mesh", process=False)
    V = np.asarray(m.vertices, float).copy()
    F = np.asarray(m.faces, np.int64)
    V[:, 0] *= -1  # o .glb olha para +Z; o jogo usa frente = -Z (giro de 180° em Y)
    V[:, 2] *= -1
    lo, hi = V.min(0), V.max(0)
    V = (V - np.array([(lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2])) * (HEIGHT_WITH_HAIR / (hi[1] - lo[1]))
    np.savez(p, v=V, f=F)
    return V, F


# ------------------------------------------------------------------------------------------------ 2. corpo

def _cage(V, F, target):
    import pymeshlab
    ms = pymeshlab.MeshSet()
    ms.add_mesh(pymeshlab.Mesh(V, F))
    ms.meshing_decimation_quadric_edge_collapse(targetfacenum=target, preservetopology=True, preservenormal=True,
                                                qualitythr=0.4, optimalplacement=True, planarquadric=True)
    vc, fc = ms.current_mesh().vertex_matrix(), ms.current_mesh().face_matrix()
    ms.meshing_surface_subdivision_loop(iterations=3, threshold=pymeshlab.PercentageValue(0))
    return vc, fc, ms.current_mesh().vertex_matrix(), ms.current_mesh().face_matrix()


def smooth_body(V, F):
    p = os.path.join(CACHE, "body_smooth.npz")
    if os.path.exists(p):
        return np.load(p)["v"]
    log("gaiolas 4k/8k + Loop")
    _, _, sv, sf = _cage(V, F, 4000)
    vc8, fc8, _, _ = _cage(V, F, 8000)
    C = trimesh.Trimesh(vc8, fc8, process=False)
    log("detalhe relativo à gaiola de 8k")
    cpc, _, tc = trimesh.proximity.closest_point(C, V)
    dn = ((V - cpc) * C.face_normals[tc]).sum(1)
    L = trimesh.Trimesh(sv, sf, process=False)
    log("projeção na superfície lisa")
    cp, _, tri = trimesh.proximity.closest_point(L, V)
    NL = np.asarray(L.vertex_normals)[L.faces[tri]].mean(1)
    NL /= np.linalg.norm(NL, axis=1, keepdims=True)
    P = adjacency_P(len(V), F)
    m = np.abs(dn)
    for _ in range(4):
        m = 0.5 * m + 0.5 * (P @ m)
    k = np.clip((m - 0.0008) / 0.0008, 0, 1)
    for _ in range(2):
        k = 0.5 * k + 0.5 * (P @ k)
    d = 0.5 * dn + 0.5 * (P @ dn)
    Vb = cp + NL * (d * k)[:, None]
    np.savez(p, v=Vb)
    return Vb


# ------------------------------------------------------------------------------------------------ 3. cabeça

def head_masks(V0):
    """Regiões em coordenadas do ORIGINAL normalizado (antes da deformação)."""
    x, y, z = V0[:, 0], V0[:, 1], V0[:, 2]
    ax = np.abs(x)
    head = ss(1.33, 1.365, y)
    ear = (np.sqrt(((ax - 0.108) / 0.030) ** 2 + ((y - 1.452) / 0.046) ** 2 + ((z - 0.0145) / 0.030) ** 2) < 1.0) & (ax > 0.09)
    a = np.abs(np.arctan2(x, -(z - 0.015)))
    hl = np.where(a < 0.45, 1.505, np.where(a < 0.9, 1.505 + (1.43 - 1.505) * ss(0.45, 0.9, a),
                  np.where(a < 1.9, 1.43 + (1.40 - 1.43) * ss(1.1, 1.5, a), 1.40 + (1.392 - 1.40) * ss(1.9, 2.5, a))))
    hair = (y > hl) & ~ear & (y > 1.37)
    # olhos + sobrancelhas (amêndoas de 7 cm e barras): suavização forte
    eyes = np.exp(-(((ax - 0.050) / 0.036) ** 2 + ((y - 1.475) / 0.034) ** 2)) * ss(-0.06, -0.09, z)
    eyes = np.clip(eyes * 1.7, 0, 1)
    return head, ear.astype(float), hair, eyes


def regional_taubin(X, P, strength, iters, lam=0.5, mu=-0.53):
    s = strength[:, None]
    for _ in range(iters):
        X = X + lam * s * (P @ X - X)
        X = X + mu * s * (P @ X - X)
    return X


def warp_head(V):
    """Deformação para frente: cabeça HEAD_SCALE com pivô no pescoço, rosto FACE_NARROW em X."""
    x, y, z = V[:, 0], V[:, 1], V[:, 2]
    s = 1 - (1 - HEAD_SCALE) * ss(1.335, 1.42, y)
    kx = 1 - (1 - FACE_NARROW) * ss(1.33, 1.38, y) * (1 - ss(1.47, 1.53, y))
    p0 = NECK_PIVOT
    out = np.empty_like(V)
    out[:, 0] = x * kx * s
    out[:, 1] = p0[1] + (y - p0[1]) * s
    out[:, 2] = p0[2] + (z - p0[2]) * s
    return out


SKULL = {"center": np.array([0.0, 1.475, 0.010]), "radii": np.array([0.086, 0.105, 0.104]), "n": 2.5}


def to_ellipsoid(P, sk=SKULL):
    """Projeção radial num superelipsoide (|x|^n + |y|^n + |z|^n = 1): crânio de lados mais retos."""
    n = sk.get("n", 2.0)
    q = (P - sk["center"]) / sk["radii"]
    f = (np.abs(q) ** n).sum(1) ** (1.0 / n)
    return sk["center"] + q / (f[:, None] + 1e-12) * sk["radii"]


def boundary_distance(V, F, region, limit=0.08):
    """Distância (pelas arestas) de cada vértice da região até o vértice mais próximo fora dela."""
    from scipy.sparse.csgraph import dijkstra
    e = np.r_[F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]
    w = np.linalg.norm(V[e[:, 0]] - V[e[:, 1]], axis=1)
    n = len(V)
    G = sp.coo_matrix((np.r_[w, w], (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), shape=(n + 1, n + 1)).tocsr()
    # nó virtual n ligado (custo 0) a todos os vértices fora da região que tocam a região
    touch = np.zeros(n, bool)
    m = region[e[:, 0]] != region[e[:, 1]]
    touch[e[m].ravel()] = True
    src = np.flatnonzero(touch & ~region)
    G = G.tolil()
    for s_ in src:
        G[n, s_] = 1e-9
    d = dijkstra(G.tocsr(), directed=True, indices=n, limit=limit)
    d = np.where(np.isfinite(d), d, limit)[:n]
    d[~region] = 0
    return d


def bald_fill(V, F, hair, pull=1e6, ramp=(0.004, 0.035)):
    """Preenche a região do cabelo: biarmônica (contínua C1 com a pele em volta) perto da borda e
    elipsoide do crânio no interior (peso de atração cresce com a distância à borda)."""
    import igl
    import scipy.sparse.linalg as sla
    L = igl.cotmatrix(V, F)
    M = igl.massmatrix(V, F, igl.MASSMATRIX_TYPE_VORONOI)
    Mi = sp.diags(1.0 / np.maximum(M.diagonal(), 1e-12))
    Q = (L.T @ Mi @ L).tocsr()
    free = np.flatnonzero(hair)
    fixed = np.flatnonzero(~hair)
    dist = boundary_distance(V, F, hair)
    wpull = pull * ss(ramp[0], ramp[1], dist[free])
    Qff = Q[free][:, free]
    Qfb = Q[free][:, fixed]
    Mf = sp.diags(M.diagonal()[free] * wpull)
    X = V.copy()
    solve = sla.factorized((Qff + Mf).tocsc())
    for it in range(3):
        T = to_ellipsoid(X[free])
        rhs = -(Qfb @ V[fixed]) + Mf @ T
        X[free] = np.column_stack([solve(rhs[:, k]) for k in range(3)])
    return X


# ------------------------------------------------------------------------------------------------ 4. rosto

def remesh_region(V, F, cond, target):
    """Remalha isotrópica só nas faces que satisfazem `cond` (expressão do pymeshlab em x0,y0,z0...)."""
    import pymeshlab
    ms = pymeshlab.MeshSet()
    ms.add_mesh(pymeshlab.Mesh(V, F))
    ms.compute_selection_by_condition_per_face(condselect=cond)
    ms.meshing_isotropic_explicit_remeshing(iterations=4, targetlen=pymeshlab.PureValue(target), selectedonly=True,
                                            featuredeg=60, checksurfdist=False, splitflag=True, collapseflag=True,
                                            swapflag=True, smoothflag=True, reprojectflag=True)
    m = ms.current_mesh()
    return m.vertex_matrix().astype(float), m.face_matrix().astype(np.int64)


def surface_z(V, F, xy):
    """z da superfície vista de frente (primeiro acerto de um raio vindo de -Z) em cada (x, y)."""
    m = trimesh.Trimesh(V, F, process=False)
    org = np.c_[xy, np.full(len(xy), -1.0)]
    loc, ri, _ = m.ray.intersects_location(org, np.tile([0, 0, 1.0], (len(xy), 1)), multiple_hits=False)
    z = np.full(len(xy), np.nan)
    z[ri] = loc[:, 2]
    return z


def _sph(q, c, r):
    return np.linalg.norm(q - c, axis=-1) - r


def _ell(q, c, r):
    """SDF aproximada de elipsoide (distância escalada)."""
    k0 = np.linalg.norm((q - c) / r, axis=-1)
    k1 = np.linalg.norm((q - c) / (r * r), axis=-1)
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


# ------------------------------------------------------------------------------------------------ SDF da cabeça

def _occupancy_axis(it, lo, h, shape, axis):
    a, b = [k for k in (0, 1, 2) if k != axis]
    ga = lo[a] + np.arange(shape[a]) * h + 1.234e-6
    gb = lo[b] + np.arange(shape[b]) * h + 2.345e-6
    A, B = np.meshgrid(ga, gb, indexing="ij")
    org = np.zeros((A.size, 3))
    org[:, a] = A.ravel(); org[:, b] = B.ravel(); org[:, axis] = -5.0
    d = np.zeros(3); d[axis] = 1.0
    loc, ri, _ = it.intersects_location(org, np.tile(d, (len(org), 1)), multiple_hits=True)
    occ = np.zeros(shape, bool)
    if len(ri) == 0:
        return occ
    order = np.lexsort((loc[:, axis], ri))
    ri = ri[order]; lv = loc[order, axis]
    starts = np.r_[0, np.flatnonzero(np.diff(ri)) + 1]
    ends = np.r_[starts[1:], len(ri)]
    for s_, e_ in zip(starts, ends):
        c = lv[s_:e_]
        c = c[np.r_[True, np.diff(c) > 1e-6]]
        if len(c) % 2:
            continue
        i, k = np.unravel_index(ri[s_], (shape[a], shape[b]))
        for p, q in zip(c[0::2], c[1::2]):
            j0 = max(int(np.ceil((p - lo[axis]) / h)), 0)
            j1 = min(int(np.floor((q - lo[axis]) / h)), shape[axis] - 1)
            if j1 < j0:
                continue
            sl = [0, 0, 0]; sl[a] = i; sl[b] = k; sl[axis] = slice(j0, j1 + 1)
            occ[tuple(sl)] = True
    return occ


def mesh_sdf(V, F, lo, hi, h, spacing=0.00035, band=2.5):
    """SDF em grade (float32): sinal por paridade de raios nos 3 eixos (maioria), distância exata
    (amostras densas da superfície + KD-tree) numa faixa estreita, EDT fora dela."""
    from scipy import ndimage
    from scipy.spatial import cKDTree
    from trimesh.ray.ray_pyembree import RayMeshIntersector
    lo = np.asarray(lo, float)
    shape = tuple(np.ceil((np.asarray(hi) - lo) / h).astype(int) + 1)
    full = trimesh.Trimesh(V, F, process=False)
    it = RayMeshIntersector(full)
    occ = sum(_occupancy_axis(it, lo, h, shape, ax).astype(np.int8) for ax in (0, 1, 2)) >= 2
    din = ndimage.distance_transform_edt(occ) * h
    dout = ndimage.distance_transform_edt(~occ) * h
    sdf = np.where(occ, -din + h / 2, dout - h / 2).astype(np.float32)
    del din, dout
    bm = np.abs(sdf) < band * h
    P = lo + np.argwhere(bm) * h
    keep = np.all((V[F].max(1) > lo - 0.01) & (V[F].min(1) < np.asarray(hi) + 0.01), axis=1)
    sub = trimesh.Trimesh(V, F[keep], process=False)
    pts, _ = trimesh.sample.sample_surface(sub, int(sub.area / spacing ** 2), seed=1)
    dd, _ = cKDTree(pts).query(P, workers=4)
    sdf[bm] = np.where(occ[bm], -dd, dd)
    return sdf, lo


def _sph(q, c, r):
    return np.sqrt(((q - c) ** 2).sum(-1)) - r


def _ell(q, c, r):
    k0 = np.sqrt((((q - c) / r) ** 2).sum(-1))
    k1 = np.sqrt((((q - c) / (r * r)) ** 2).sum(-1))
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-9)


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


EYE = dict(ex=0.0315, ey=1.4555, ed=0.0205, ew=0.0142, eu=0.0060, el=0.0046, re=0.0118)


def face_ops(f, q, L, P=EYE):
    """Escultura do rosto em SDF (q: pontos (...,3), f: campo atual). Olhos (órbita, globo, pálpebras,
    sulco), arco das sobrancelhas, maçãs do rosto, nariz (ponta, asas, narinas), lábios, fenda, filtro, queixo."""
    bz = L["brow_z"]
    for sgn in (1.0, -1.0):
        ex, ey = P['ex'] * sgn, P['ey']
        ec = np.array([ex, ey, bz + P['ed']], np.float32)
        re = 0.0118
        socket = _ell(q, ec + np.array([0.0015 * sgn, 0.0005, -0.004]), np.array([0.0165, 0.0125, 0.0135]))
        f = smax(f, -socket, 0.006)
        d = np.sqrt(((q - ec) ** 2).sum(-1))
        shell = np.abs(d - (re + 0.0016)) - 0.0016
        u = (q[..., 0] - ex) * sgn
        v = q[..., 1] - ey - 0.06 * u
        w = P['ew']
        t = np.clip(1 - (u / w) ** 2, 0, 1)
        up = P['eu'] * t ** 0.65 * (1 - 0.2 * (u / w))
        lo_ = -P['el'] * t ** 0.85 * (1 + 0.15 * (u / w))
        opening = np.minimum(np.minimum(up - v, v - lo_), w - np.abs(u))
        lid = np.maximum(shell, opening)
        lid = np.maximum(lid, socket - 0.004)
        f = smin(f, lid, 0.003)
        crease = np.sqrt((d - (re + 0.0042)) ** 2 + np.maximum(0, np.abs(v - (up + 0.0052)) - 0.0004) ** 2)
        crease = np.maximum(crease, np.abs(u) - w * 1.0)
        f = smax(f, -(crease - 0.0007), 0.001)
        f = np.minimum(f, d - re)
    # arco das sobrancelhas
    for sgn in (1.0, -1.0):
        f = smin(f, _ell(q, np.array([0.029 * sgn, 1.4755, L["browx_z"] + 0.0095]), np.array([0.024, 0.009, 0.010])), 0.009)
        f = smin(f, _ell(q, np.array([0.044 * sgn, 1.427, L['cheek_z'] + 0.0118]), np.array([0.026, 0.020, 0.016])), 0.015)
    # nariz
    tip = np.array([0.0, 1.4135, -0.106 + 0.0085])
    f = smin(f, _sph(q, tip, 0.0085), 0.004)
    for sgn in (1.0, -1.0):
        f = smin(f, _ell(q, np.array([0.0122 * sgn, 1.4108, -0.0955]), np.array([0.0052, 0.0050, 0.0058])), 0.004)
        f = smax(f, -_ell(q, np.array([0.0062 * sgn, 1.4060, -0.0990]), np.array([0.0032, 0.0017, 0.0045])), 0.0012)
    mz = L["mouth_z"]
    f = smin(f, _ell(q, np.array([0.0, 1.3948, mz + 0.0052]), np.array([0.020, 0.0042, 0.0060])), 0.005)
    f = smin(f, _ell(q, np.array([0.0, 1.3860, mz + 0.0058]), np.array([0.0175, 0.0050, 0.0065])), 0.005)
    x = q[..., 0]
    slit = np.maximum(np.abs(q[..., 1] - 1.3903 + 0.0012 * (x / 0.02) ** 2) - 0.0004, np.abs(x) - 0.0212)
    slit = np.maximum(slit, q[..., 2] - (mz + 0.0065))
    f = smax(f, -slit, 0.0006)
    f = smax(f, -_ell(q, np.array([0.0, 1.4018, mz - 0.0008]), np.array([0.0035, 0.0055, 0.0018])), 0.0015)
    f = smax(f, -_ell(q, np.array([0.0, 1.3768, L["chin_z"] + 0.0002]), np.array([0.013, 0.0026, 0.002])), 0.003)
    return f


# ------------------------------------------------------------------------------------------------ montagem

def build_head_mesh(V0, F, Vb):
    head, ear, hair, eyes = head_masks(V0)
    X = Vb * (1 - head[:, None]) + V0 * head[:, None]
    P = adjacency_P(len(V0), F)
    y0 = V0[:, 1]
    X = regional_taubin(X, P, ss(1.29, 1.34, y0) * (1 - 0.5 * ear), 100)
    X = regional_taubin(X, P, eyes * head, 300, lam=0.5, mu=0.0)
    X = warp_head(X)
    log("careca (preenchimento biarmônico)")
    X = bald_fill(X, F, hair)
    return X


HEAD_BOX = ([-0.125, 1.29, -0.13], [0.125, 1.60, 0.135])
SDF_H = 0.0006
NECK_CUT = 1.345


def sculpt_head(X, F):
    from scipy import ndimage
    from skimage import measure
    log("SDF da cabeça")
    S, lo = mesh_sdf(X, F, HEAD_BOX[0], HEAD_BOX[1], SDF_H)
    h = SDF_H
    g = [(lo[k] + np.arange(S.shape[k]) * h).astype(np.float32) for k in range(3)]
    X_, Y_, Z_ = g[0][:, None, None], g[1][None, :, None], g[2][None, None, :]
    # couro cabeludo, nuca, orelhas: suavização forte (tira as facetas do original); rosto: leve
    face = (1 - ss(-0.045, -0.02, Z_)) * (1 - ss(1.50, 1.52, Y_)) * (1 - ss(0.06, 0.075, np.abs(X_)))
    w = np.clip(1 - face, 0, 1) * ss(1.355, 1.375, Y_)
    S = ndimage.gaussian_filter(S, 1.2) * (1 - w) + ndimage.gaussian_filter(S, 4.0) * w
    del X_, Y_, Z_, face, w
    z = surface_z(X, F, np.array([[0.0, 1.49], [0.0, 1.39], [0.0, 1.37], [0.031, 1.478], [0.044, 1.427]]))
    L = dict(brow_z=z[0], mouth_z=z[1], chin_z=z[2], browx_z=z[3], cheek_z=z[4])
    log("  marcos:", {k: round(float(v), 4) for k, v in L.items()})
    i0 = np.maximum(((np.array([-0.075, 1.36, -0.135]) - lo) / h).astype(int), 0)
    i1 = ((np.array([0.075, 1.505, -0.03]) - lo) / h).astype(int)
    g = [(lo[k] + np.arange(i0[k], i1[k]) * h).astype(np.float32) for k in range(3)]
    q = np.stack(np.meshgrid(*g, indexing="ij"), -1)
    sl = (slice(i0[0], i1[0]), slice(i0[1], i1[1]), slice(i0[2], i1[2]))
    S[sl] = face_ops(S[sl].copy(), q, L)
    del q
    log("marching cubes")
    v, f, _, _ = measure.marching_cubes(S, 0.0, spacing=(h, h, h))
    v = v + lo
    return v, f.astype(np.int64), L


def _cut(V, F, keep_above, y):
    m = trimesh.Trimesh(V, F, process=False)
    n = np.array([0, 1.0 if keep_above else -1.0, 0])
    c = trimesh.intersections.slice_mesh_plane(m, n, [0, y, 0], cap=False)
    # funde só os vértices criados NO plano (não pode fundir superfícies coincidentes do original: bota/meião)
    V2 = np.asarray(c.vertices).copy()
    F2 = np.asarray(c.faces).copy()
    on = np.flatnonzero(np.abs(V2[:, 1] - y) < 1e-7)
    key = np.round(V2[on] / 1e-7).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    rep = np.arange(len(V2))
    rep[on] = on[first[inv.ravel()]]
    F2 = rep[F2]
    F2 = F2[(F2[:, 0] != F2[:, 1]) & (F2[:, 1] != F2[:, 2]) & (F2[:, 0] != F2[:, 2])]
    c = trimesh.Trimesh(V2, F2, process=False)
    c.remove_unreferenced_vertices()
    # fica só o maior componente
    parts = c.split(only_watertight=False)
    c = max(parts, key=lambda p: len(p.faces))
    return np.asarray(c.vertices), np.asarray(c.faces)


def _loop_on_plane(V, F, y):
    import igl
    loops = igl.boundary_loop_all(F) if hasattr(igl, "boundary_loop_all") else [igl.boundary_loop(F)]
    best = None
    for lp in loops:
        lp = np.asarray(lp)
        if np.abs(V[lp, 1] - y).max() < 1e-4 and (best is None or len(lp) > len(best)):
            best = lp
    return best


def stitch(Va, Fa, Vb_, Fb, y):
    """Une a parte de baixo (Va) e a de cima (Vb_) cortadas no plano y: costura em zíper das bordas."""
    la = _loop_on_plane(Va, Fa, y)
    lb = _loop_on_plane(Vb_, Fb, y)
    c = Va[la].mean(0)

    def order(V, lp):
        ang = np.arctan2(V[lp, 2] - c[2], V[lp, 0] - c[0])
        if np.sum(np.diff(np.unwrap(ang))) < 0:
            lp = lp[::-1]
            ang = ang[::-1]
        k = int(np.argmin(np.abs(np.angle(np.exp(1j * ang)))))
        lp = np.roll(lp, -k)
        P = V[lp]
        seg = np.linalg.norm(np.diff(np.r_[P, P[:1]], axis=0), axis=1)
        s = np.r_[0, np.cumsum(seg)[:-1]] / seg.sum()
        return lp, s
    la, sa = order(Va, la)
    lb, sb = order(Vb_, lb)
    off = len(Va)
    V = np.r_[Va, Vb_]
    tris = []
    i = j = 0
    na, nb = len(la), len(lb)
    while i < na or j < nb:
        a0, a1 = la[i % na], la[(i + 1) % na]
        b0, b1 = lb[j % nb] + off, lb[(j + 1) % nb] + off
        nsa = sa[i + 1] if i + 1 < na else 1.0
        nsb = sb[j + 1] if j + 1 < nb else 1.0
        if j >= nb or (i < na and nsa <= nsb):
            tris.append([a0, a1, b0]); i += 1
        else:
            tris.append([a0, b1, b0]); j += 1
    T = np.array(tris)
    Fall = np.r_[Fa, Fb + off]
    # orientação: a costura deve concordar com as faces vizinhas (aresta a0-a1 aparece invertida)
    m = trimesh.Trimesh(V, np.r_[Fall, T], process=False)
    if not m.is_winding_consistent:
        T = T[:, ::-1]
    return V, np.r_[Fall, T]


def build():
    p = os.path.join(CACHE, "hipoly.npz")
    if os.path.exists(p):
        d = np.load(p)
        return d["v"], d["f"]
    V0, F = load_base()
    Vb = smooth_body(V0, F)
    X = np.load(os.path.join(CACHE, "head_mc.npz"))["x"]   # corpo + cabeça careca (topologia do original)
    ps = os.path.join(CACHE, "head_sculpt.npz")
    if os.path.exists(ps):
        d = np.load(ps)
        hv, hf = d["v"], d["f"]
    else:
        import face
        hv, hf, _ = face.sculpt()
        np.savez(ps, v=hv, f=hf)
    log("costura no pescoço")
    Va, Fa = _cut(X, F, False, NECK_CUT)
    Vh, Fh = _cut(hv, hf, True, NECK_CUT)
    V, Fo = stitch(Va, Fa, Vh, Fh, NECK_CUT)
    import pymeshlab
    ms = pymeshlab.MeshSet()
    ms.add_mesh(pymeshlab.Mesh(V, Fo))
    ms.meshing_remove_duplicate_faces()
    ms.meshing_remove_null_faces()
    ms.meshing_repair_non_manifold_edges()
    ms.meshing_remove_unreferenced_vertices()
    log("remalha a faixa da costura")
    ms.compute_selection_by_condition_per_face(condselect=f"(y0>{NECK_CUT - 0.02}) && (y0<{NECK_CUT + 0.02})")
    ms.meshing_isotropic_explicit_remeshing(iterations=5, targetlen=pymeshlab.PureValue(0.0012), selectedonly=True,
                                            featuredeg=70, checksurfdist=False)
    ms.meshing_repair_non_manifold_edges()
    ms.meshing_repair_non_manifold_vertices()
    ms.meshing_close_holes(maxholesize=200)
    ms.meshing_re_orient_faces_coherently()
    mm = ms.current_mesh()
    m = trimesh.Trimesh(mm.vertex_matrix(), mm.face_matrix(), process=False)
    trimesh.repair.fix_winding(m)
    log(f"high-poly: {len(m.vertices)} vértices, {len(m.faces)} triângulos, fechado={m.is_watertight}, "
        f"orientação={m.is_winding_consistent}")
    np.savez(p, v=m.vertices, f=m.faces)
    return np.asarray(m.vertices), np.asarray(m.faces)


if __name__ == "__main__":
    build()
