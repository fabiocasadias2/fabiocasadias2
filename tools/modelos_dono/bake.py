"""UV (xatlas), tangentes e bake das texturas do LOD0 a partir da malha original de alta (Agente 3F).

Para cada texel do LOD0: posição/normal/tangente interpoladas → raio ao longo da normal até a malha original
(embree) → normal da original (vira normal map tangent-space no frame EXATO do LOD0), oclusão de ambiente da
original, região (pele, cabelo, camisa…) → cor base, máscara do uniforme e rugosidade.
"""
import numpy as np
import numba
import trimesh
import xatlas
import igl
from scipy.spatial import cKDTree
from scipy import ndimage

import regioes as RG
import rosto as RO

# cor base (sRGB 0..1) por região. O uniforme é claro (o jogo MULTIPLICA pela cor do time).
CORES = {
    RG.PELE: (0.80, 0.60, 0.48),
    RG.CABELO: (0.20, 0.14, 0.09),
    RG.CAMISA: (0.93, 0.93, 0.93),
    RG.CALCAO: (0.93, 0.93, 0.93),
    RG.MEIAO: (0.93, 0.93, 0.93),
    RG.CHUTEIRA: (0.92, 0.92, 0.92),
    RG.SOLADO: (0.78, 0.78, 0.76),
    RO.OLHO: (0.88, 0.85, 0.82),
}
RUGOSIDADE = {RG.PELE: 0.58, RG.CABELO: 0.62, RG.CAMISA: 0.80, RG.CALCAO: 0.78, RG.MEIAO: 0.86,
              RG.CHUTEIRA: 0.38, RG.SOLADO: 0.70, RO.OLHO: 0.12}
# intensidade da oclusão assada no albedo por região (a pele recebe menos para não "sujar" o rosto)
AO_FORCA = {RG.PELE: 0.55, RG.CABELO: 0.8, RG.CAMISA: 0.75, RG.CALCAO: 0.75, RG.MEIAO: 0.7,
            RG.CHUTEIRA: 0.6, RG.SOLADO: 0.6, RO.OLHO: 0.6}


def uv_atlas(v, f, resolucao=2048, padding=6, escala=None, centro=None):
    """`escala` (opcional, por vértice, em volta de `centro`): aumenta a área de UV de uma parte (ex.: cabeça ×2,2 →
    ~5× texels no rosto). Só muda o tamanho das cartas no atlas, não a malha."""
    atlas = xatlas.Atlas()
    vv = v if escala is None else centro + (v - centro) * escala[:, None]
    atlas.add_mesh(vv.astype(np.float32), f.astype(np.uint32))
    co = xatlas.ChartOptions()
    co.max_iterations = 2
    po = xatlas.PackOptions()
    po.resolution = resolucao
    po.padding = padding
    po.bilinear = True
    po.bruteForce = False
    atlas.generate(co, po)
    vmap, idx, uv = atlas[0]
    return vmap.astype(np.int64), idx.astype(np.int64), uv.astype(np.float64)


def tangentes(p, n, uv, f):
    """Tangentes por vértice (Lengyel) ortogonalizadas contra a normal; w = sinal do bitangente (glTF:
    B = cross(N, T) * w)."""
    t1 = np.zeros_like(p)
    t2 = np.zeros_like(p)
    v0, v1, v2 = p[f[:, 0]], p[f[:, 1]], p[f[:, 2]]
    w0, w1, w2 = uv[f[:, 0]], uv[f[:, 1]], uv[f[:, 2]]
    e1, e2 = v1 - v0, v2 - v0
    d1, d2 = w1 - w0, w2 - w0
    r = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    r = np.where(np.abs(r) < 1e-12, 1e-12, r)
    sdir = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / r[:, None]
    tdir = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / r[:, None]
    for k in range(3):
        np.add.at(t1, f[:, k], sdir)
        np.add.at(t2, f[:, k], tdir)
    t = t1 - n * (n * t1).sum(1, keepdims=True)
    ln = np.linalg.norm(t, axis=1, keepdims=True)
    bad = ln[:, 0] < 1e-9
    alt = np.cross(n, np.array([0.0, 1.0, 0.0]))
    alt[np.linalg.norm(alt, axis=1) < 1e-6] = np.array([1.0, 0, 0])
    t[bad] = alt[bad]
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    w = np.where((np.cross(n, t) * t2).sum(1) < 0.0, -1.0, 1.0)
    return np.concatenate([t, w[:, None]], axis=1)


@numba.njit(cache=True)
def _raster(uv, f, R, fid):
    """Rasteriza os triângulos no espaço UV: fid[y, x] = face, e coordenadas baricêntricas."""
    bary = np.zeros((R, R, 3), dtype=np.float32)
    for i in range(f.shape[0]):
        a = uv[f[i, 0]] * R
        b = uv[f[i, 1]] * R
        c = uv[f[i, 2]] * R
        x0 = max(int(np.floor(min(a[0], b[0], c[0]))) - 1, 0)
        x1 = min(int(np.ceil(max(a[0], b[0], c[0]))) + 1, R - 1)
        y0 = max(int(np.floor(min(a[1], b[1], c[1]))) - 1, 0)
        y1 = min(int(np.ceil(max(a[1], b[1], c[1]))) + 1, R - 1)
        den = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(den) < 1e-14:
            continue
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                px = x + 0.5
                py = y + 0.5
                l0 = ((b[1] - c[1]) * (px - c[0]) + (c[0] - b[0]) * (py - c[1])) / den
                l1 = ((c[1] - a[1]) * (px - c[0]) + (a[0] - c[0]) * (py - c[1])) / den
                l2 = 1.0 - l0 - l1
                eps = -1e-4
                if l0 >= eps and l1 >= eps and l2 >= eps:
                    fid[y, x] = i
                    bary[y, x, 0] = l0
                    bary[y, x, 1] = l1
                    bary[y, x, 2] = l2
    return bary


def ao_vertices(m, n_raios=32, alcance=0.25, seed=7):
    """Oclusão de ambiente por vértice da malha original (raios no hemisfério, cosseno)."""
    rng = np.random.RandomState(seed)
    v = m.vertices
    nrm = m.vertex_normals
    occ = np.zeros(len(v))
    # direções em hemisfério (cosseno) num frame local
    u1 = rng.rand(n_raios)
    u2 = rng.rand(n_raios)
    r = np.sqrt(u1)
    th = 2 * np.pi * u2
    local = np.stack([r * np.cos(th), r * np.sin(th), np.sqrt(1 - u1)], 1)
    up = np.where(np.abs(nrm[:, 1:2]) < 0.9, np.array([[0, 1.0, 0]]), np.array([[1.0, 0, 0]]))
    tx = np.cross(up, nrm)
    tx /= np.linalg.norm(tx, axis=1, keepdims=True)
    ty = np.cross(nrm, tx)
    chunk = 20000
    for s in range(0, len(v), chunk):
        e = min(len(v), s + chunk)
        o = v[s:e] + nrm[s:e] * 5e-4
        hits = np.zeros(e - s)
        for k in range(n_raios):
            d = tx[s:e] * local[k, 0] + ty[s:e] * local[k, 1] + nrm[s:e] * local[k, 2]
            loc, ri, _ = m.ray.intersects_location(o, d, multiple_hits=False)
            dist = np.linalg.norm(loc - o[ri], axis=1)
            near = ri[dist < alcance]
            hits[near] += 1
        occ[s:e] = hits / n_raios
    return 1.0 - occ


def _dilata(img, valid, it=None):
    """Preenche TODO o espaço fora das ilhas de UV com o texel válido mais próximo: nos mipmaps (de longe) a
    borda das ilhas não puxa cor de fundo (evita riscos claros nas costuras)."""
    _, (iy, ix) = ndimage.distance_transform_edt(~valid, return_indices=True)
    return img[iy, ix]


def bake(lod0, hi, hi_lab, rig, R=2048, R_mask=1024, R_rough=512, log=print):
    """lod0: dict(p, n, uv, tan, f) já com vértices separados nas costuras. hi: trimesh da original."""
    p, n, uv, tan, f = lod0["p"], lod0["n"], lod0["uv"], lod0["tan"], lod0["f"]
    fid = -np.ones((R, R), dtype=np.int64)
    bary = _raster(uv.astype(np.float64), f.astype(np.int64), R, fid)
    valid = fid >= 0
    ys, xs = np.nonzero(valid)
    fi = fid[ys, xs]
    bc = bary[ys, xs].astype(np.float64)
    tri = f[fi]

    def interp(a):
        return a[tri[:, 0]] * bc[:, 0:1] + a[tri[:, 1]] * bc[:, 1:2] + a[tri[:, 2]] * bc[:, 2:3]
    P = interp(p)
    N = interp(n)
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    T = interp(tan[:, :3])
    T = T - N * (N * T).sum(1, keepdims=True)
    T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-9)
    w = np.sign(interp(tan[:, 3:4]))
    w[w == 0] = 1
    B = np.cross(N, T) * w
    log("  bake: %d texels (%.0f %% do atlas %d²)" % (len(P), 100.0 * len(P) / R / R, R))
    # raios para a original: de fora (+n) para dentro e de dentro para fora; o acerto mais perto vence
    hiN = hi.vertex_normals
    off = 0.02
    best_t = np.full(len(P), np.inf)
    best_f = -np.ones(len(P), dtype=np.int64)
    best_p = np.zeros_like(P)
    for sgn in (1.0, -1.0):
        o = P + N * off * sgn
        d = -N * sgn
        loc, ri, ti = hi.ray.intersects_location(o, d, multiple_hits=False)
        t = np.abs(np.linalg.norm(loc - o[ri], axis=1) - off)
        better = t < best_t[ri]
        idx = ri[better]
        best_t[idx] = t[better]
        best_f[idx] = ti[better]
        best_p[idx] = loc[better]
    miss = (best_f < 0) | (best_t > 0.015)
    if miss.any():
        _, fi2, cp = igl.point_mesh_squared_distance(P[miss], hi.vertices, hi.faces)
        best_f[miss] = fi2
        best_p[miss] = cp
    log("  bake: %.1f %% dos texels pelo ponto mais próximo" % (100.0 * miss.mean()))
    htri = hi.faces[best_f]
    hb = igl.barycentric_coordinates(best_p, hi.vertices[htri[:, 0]], hi.vertices[htri[:, 1]],
                                     hi.vertices[htri[:, 2]])
    hb = np.clip(hb, 0, 1)
    hb /= np.maximum(hb.sum(1, keepdims=True), 1e-9)

    def hinterp(a):
        return a[htri[:, 0]] * hb[:, 0:1] + a[htri[:, 1]] * hb[:, 1:2] + a[htri[:, 2]] * hb[:, 2:3]
    HN = hinterp(hiN)
    HN /= np.maximum(np.linalg.norm(HN, axis=1, keepdims=True), 1e-9)
    # rótulo (peça do uniforme): pelo PONTO MAIS PRÓXIMO da original, não pelo raio — nas bordas em degrau (topo
    # do meião, gola, bainhas) o raio pela normal do LOD0 atravessa a borda e pega a pele de baixo
    # só faces "de fora": a pele do pescoço por baixo da gola (e o corpo por baixo da roupa) não tem luz nenhuma
    # (AO ~0) e não pode dar o rótulo de um texel da superfície
    fext = lod0["hi_ao"][hi.faces].mean(1) > 0.06
    fx = hi.faces[fext]
    _, fcp_, ccp = igl.point_mesh_squared_distance(P, hi.vertices, fx)
    fcp = np.nonzero(fext)[0][fcp_]
    ctri = hi.faces[fcp]
    cb = igl.barycentric_coordinates(ccp, hi.vertices[ctri[:, 0]], hi.vertices[ctri[:, 1]], hi.vertices[ctri[:, 2]])
    lab = hi_lab[ctri[np.arange(len(ctri)), np.argmax(cb, axis=1)]]
    ao = hinterp(lod0["hi_ao"][:, None])[:, 0]
    # normal map tangent-space (OpenGL/Godot: +Y = bitangente)
    tn = np.stack([(HN * T).sum(1), (HN * B).sum(1), (HN * N).sum(1)], 1)
    tn[:, 2] = np.maximum(tn[:, 2], 0.05)
    tn /= np.linalg.norm(tn, axis=1, keepdims=True)
    nimg = np.zeros((R, R, 3), dtype=np.float32)
    nimg[..., 2] = 1.0
    nimg[ys, xs] = tn
    nimg = _dilata(nimg, valid)
    nimg = (nimg * 0.5 + 0.5)
    # cor base
    col = np.zeros((len(P), 3))
    aof = np.zeros(len(P))
    for k, c in CORES.items():
        s = lab == k
        col[s] = c
        aof[s] = AO_FORCA[k]
    rough = np.array([RUGOSIDADE[int(k)] for k in lab], dtype=np.float64)
    kk = rig["H"] / 1.8
    tex = lod0.get("hi_tex")
    if tex is not None:
        # modelo COM textura (ex.: Meshy exportado com cor): rosto, pele e cabelo vêm da textura do arquivo;
        # o uniforme vira tons de cinza claros (detalhes impressos ficam, a cor do time multiplica)
        huv = lod0["hi_uv"]
        tuv = huv[ctri[:, 0]] * cb[:, 0:1] + huv[ctri[:, 1]] * cb[:, 1:2] + huv[ctri[:, 2]] * cb[:, 2:3]
        th, tw = tex.shape[:2]
        tx = np.clip((tuv[:, 0] % 1.0) * (tw - 1), 0, tw - 1).astype(np.int64)
        ty = np.clip((1.0 - tuv[:, 1] % 1.0) * (th - 1), 0, th - 1).astype(np.int64)
        tc = tex[ty, tx, :3].astype(np.float64) / 255.0
        nat = np.isin(lab, (RG.PELE, RG.CABELO, RO.OLHO))
        col[nat] = tc[nat]
        for kreg in (RG.CAMISA, RG.CALCAO, RG.MEIAO, RG.CHUTEIRA):
            s = lab == kreg
            if s.any():
                lum = tc[s] @ np.array([0.299, 0.587, 0.114])
                col[s] = np.clip(lum / max(np.median(lum), 1e-3) * 0.9, 0.2, 1.0)[:, None]
    else:
        face = lod0.get("rosto")
        cc = lod0.get("cor_cabelo", CORES[RG.CABELO])
        fade = lod0.get("hi_fade")
        if fade is not None:
            fz = hinterp(fade[:, None])[:, 0]
            col = RO.raspado(ccp, lab, col, fz, kk, cc)
        col, rough = RO.cabelo(ccp, lab, col, rough, kk, cc)
        if face is not None:
            col, rough = RO.pintar(ccp, lab, col, rough, face, cc, lod0.get("iris"), lod0.get("barba", 0.06))
    shade = 1.0 - aof * (1.0 - np.clip(ao, 0, 1)) ** 1.2
    col = col * shade[:, None]
    aimg = np.zeros((R, R, 3), dtype=np.float32)
    aimg[ys, xs] = col
    aimg = _dilata(aimg, valid)
    # máscara RGBA: R camisa, G calção, B meião, A chuteira
    mk = np.zeros((len(P), 4))
    mk[lab == RG.CAMISA, 0] = 1
    mk[lab == RG.CALCAO, 1] = 1
    mk[lab == RG.MEIAO, 2] = 1
    mk[lab == RG.CHUTEIRA, 3] = 1
    mimg = np.zeros((R, R, 4), dtype=np.float32)
    mimg[ys, xs] = mk
    mimg = _dilata(mimg, valid)
    rimg = np.zeros((R, R, 3), dtype=np.float32)
    rimg[ys, xs, 1] = rough
    rimg = _dilata(rimg, valid)
    out = {
        "albedo": _down(aimg, R, R),
        "normal": _down(nimg, R, R),
        "mascara": _down(mimg, R, R_mask),
        "orm": _down(rimg, R, R_rough),
        "cobertura": float(valid.mean()),
    }
    out["orm"][..., 0] = 1.0     # R = oclusão (não usada) = 1; G = rugosidade; B = metal = 0
    out["orm"][..., 2] = 0.0
    return out


def _down(img, R, R2):
    if R2 == R:
        return img
    k = R // R2
    return img.reshape(R2, k, R2, k, img.shape[2]).mean(axis=(1, 3))


def degrade_cabelo(hi_v, lab, rig, alcance=0.05):
    """Peso 0..1 do cabelo RASPADO (degradê) nas laterais e na nuca: a pele da cabeça atrás do rosto, acima da
    linha da nuca, escurece em direção à cor do cabelo (mais forte junto do cabelo comprido). Orelhas de fora."""
    hd = rig["joints"][4]
    k = rig["H"] / 1.8
    hair = lab == RG.CABELO
    fade = np.zeros(len(hi_v))
    if hair.sum() < 10:
        return fade
    x, y, z = hi_v[:, 0], hi_v[:, 1], hi_v[:, 2]
    # orelha: o que se afasta do crânio na altura da orelha
    rxz = np.hypot(x, (z - hd[2]) * 0.8)
    ear = (y > hd[1] - 0.01 * k) & (y < hd[1] + 0.085 * k) & (np.abs(x) > 0.066 * k) & (rxz > 0.080 * k) & \
        (z > hd[2] - 0.035 * k) & (z < hd[2] + 0.05 * k)
    cand = (lab == RG.PELE) & (y > hd[1] - 0.005 * k) & (z > hd[2] - 0.065 * k) & ~ear
    tree = cKDTree(hi_v[hair])
    d, _ = tree.query(hi_v[cand])
    yy, zz = y[cand], z[cand]
    # mais forte junto do cabelo comprido e some devagar (sem linha dura): para baixo até a nuca/orelha e para a
    # frente até a têmpora (atrás do canto do olho)
    base = 0.28 + 0.66 * np.clip(1.0 - d / alcance, 0, 1) ** 1.4
    base *= np.clip((yy - (hd[1] - 0.005 * k)) / (0.03 * k), 0, 1) ** 0.8
    t = np.clip((zz - (hd[2] - 0.065 * k)) / (0.035 * k), 0, 1)
    base *= t * t * (3 - 2 * t)
    # orelha: transição suave em volta dela
    if ear.any():
        de, _ = cKDTree(hi_v[ear]).query(hi_v[cand])
        base *= np.clip(de / (0.008 * k), 0, 1)
    fade[cand] = np.clip(base, 0, 0.94)
    return fade
