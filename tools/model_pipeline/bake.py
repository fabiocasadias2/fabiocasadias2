"""Bake high-poly -> low-poly no atlas UV: normal map tangent-space (convenção do Godot: verde = +Y "para cima" na
imagem, com o MESMO frame tangente exportado para a malha), AO, cavidade e máscaras do rosto (olhos, lábios).

Uso (chamado por build_player.py):
    T = texel_samples(V, F, UV, N, TG, res)      # posições/frames por texel (rasterização em UV, numba)
    hit = project_to_high(T, hi_mesh)            # raio ao longo da normal (embree)
    nrm = encode_normals(T, hit)                 # RGB
    ao, cav = occlusion(T, hit, hi_mesh)         # hemisfério
    fill(img, mask)                              # dilatação (padding das ilhas)
"""
import numpy as np
from numba import njit
import trimesh

from hipoly import log


@njit(cache=True)
def _raster_uv(UV, F, res, tri_id, bary):
    for fi in range(F.shape[0]):
        a, b, c = F[fi, 0], F[fi, 1], F[fi, 2]
        ax, ay = UV[a, 0] * res, UV[a, 1] * res
        bx, by = UV[b, 0] * res, UV[b, 1] * res
        cx, cy = UV[c, 0] * res, UV[c, 1] * res
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-14:
            continue
        x0 = max(int(min(ax, bx, cx)) - 1, 0); x1 = min(int(max(ax, bx, cx)) + 1, res - 1)
        y0 = max(int(min(ay, by, cy)) - 1, 0); y1 = min(int(max(ay, by, cy)) + 1, res - 1)
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                px = x + 0.5; py = y + 0.5
                w0 = ((by - cy) * (px - cx) + (cx - bx) * (py - cy)) / den
                w1 = ((cy - ay) * (px - cx) + (ax - cx) * (py - cy)) / den
                w2 = 1.0 - w0 - w1
                # conservador: aceita texels cujo centro está até ~0,7 texel fora (bordas das ilhas)
                m = min(w0, w1, w2)
                if m < 0.0:
                    # distância aproximada em texels até a aresta
                    if m * abs(den) / max(abs(bx - ax) + abs(by - ay), abs(cx - bx) + abs(cy - by), abs(ax - cx) + abs(ay - cy)) < -0.7:
                        continue
                    if tri_id[y, x] >= 0:
                        continue
                    w0 = max(w0, 0.0); w1 = max(w1, 0.0); w2 = max(w2, 0.0)
                    s = w0 + w1 + w2
                    w0 /= s; w1 /= s; w2 /= s
                tri_id[y, x] = fi
                bary[y, x, 0] = w0; bary[y, x, 1] = w1; bary[y, x, 2] = w2


def texel_samples(V, F, UV, N, TG, res):
    """Para cada texel coberto: posição, normal, tangente (xyz, w) interpoladas da malha low-poly."""
    tri_id = -np.ones((res, res), np.int64)
    bary = np.zeros((res, res, 3))
    _raster_uv(UV.astype(np.float64), F.astype(np.int64), res, tri_id, bary)
    ys, xs = np.nonzero(tri_id >= 0)
    t = tri_id[ys, xs]
    b = bary[ys, xs]
    tri = F[t]
    P = (V[tri] * b[:, :, None]).sum(1)
    Nn = (N[tri] * b[:, :, None]).sum(1)
    Nn /= np.linalg.norm(Nn, axis=1, keepdims=True) + 1e-12
    Tt = (TG[tri, :3] * b[:, :, None]).sum(1)
    Tt -= Nn * (Tt * Nn).sum(1, keepdims=True)
    Tt /= np.linalg.norm(Tt, axis=1, keepdims=True) + 1e-12
    w = np.sign(TG[tri[:, 0], 3])
    B = np.cross(Nn, Tt) * w[:, None]
    return dict(res=res, ys=ys, xs=xs, P=P, N=Nn, T=Tt, B=B, tri=t)


def compute_tangents(V, F, UV, N):
    """Tangentes por vértice (estilo MikkTSpace simplificado): T = dP/du ortogonalizada; w = sinal para que
    B = cross(N, T) * w aponte para -v (para CIMA na imagem; normal map OpenGL/Godot)."""
    p0, p1, p2 = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    t0, t1, t2 = UV[F[:, 0]], UV[F[:, 1]], UV[F[:, 2]]
    e1, e2 = p1 - p0, p2 - p0
    d1, d2 = t1 - t0, t2 - t0
    r = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    r = np.where(np.abs(r) < 1e-14, 1e-14, r)
    sdir = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) / r[:, None]     # dP/du
    tdir = (e2 * d1[:, 0:1] - e1 * d2[:, 0:1]) / r[:, None]     # dP/dv
    n = len(V)
    Ts = np.zeros((n, 3)); Bs = np.zeros((n, 3))
    for k in range(3):
        np.add.at(Ts, F[:, k], sdir)
        np.add.at(Bs, F[:, k], tdir)
    T = Ts - N * (Ts * N).sum(1, keepdims=True)
    bad = np.linalg.norm(T, axis=1) < 1e-12
    T[bad] = np.cross(N[bad], [0.0, 1.0, 0.0001])
    T /= np.linalg.norm(T, axis=1, keepdims=True) + 1e-12
    # B desejado = -dP/dv (v cresce para baixo na imagem)
    w = np.where((np.cross(N, T) * (-Bs)).sum(1) < 0, -1.0, 1.0)
    return np.c_[T, w]


def high_normals(Vh, Fh):
    m = trimesh.Trimesh(Vh, Fh, process=False)
    return m, np.asarray(m.vertex_normals), np.asarray(m.face_normals)


def project_to_high(S, hm, front=0.012, back=0.012):
    """Raio da casca (P + N*front) para -N; primeiro acerto com distância <= front+back. Se errar, tenta de dentro."""
    from trimesh.ray.ray_pyembree import RayMeshIntersector
    it = RayMeshIntersector(hm)
    P, N = S["P"], S["N"]
    n = len(P)
    hit_tri = -np.ones(n, np.int64)
    hit_pos = P.copy()
    for org_off, dsign in ((front, -1.0), (-0.004, 1.0)):
        todo = np.flatnonzero(hit_tri < 0)
        if len(todo) == 0:
            break
        org = P[todo] + N[todo] * org_off
        dirs = N[todo] * dsign
        tri, ri, loc = it.intersects_id(org, dirs, multiple_hits=False, return_locations=True)
        d = np.linalg.norm(loc - org[ri], axis=1)
        ok = d <= (front + back if dsign < 0 else 0.02)
        hit_tri[todo[ri[ok]]] = tri[ok]
        hit_pos[todo[ri[ok]]] = loc[ok]
    log(f"  bake: {np.mean(hit_tri >= 0) * 100:.1f}% dos texels acertaram o high-poly")
    return hit_tri, hit_pos


def interp_high_normal(hm, VN, hit_tri, hit_pos, Nlow):
    out = Nlow.copy()
    ok = hit_tri >= 0
    tri = hm.faces[hit_tri[ok]]
    bc = trimesh.triangles.points_to_barycentric(hm.vertices[tri], hit_pos[ok])
    bc = np.clip(bc, 0, 1); bc /= bc.sum(1, keepdims=True) + 1e-12
    n = (VN[tri] * bc[:, :, None]).sum(1)
    n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-12
    # orientação inconsistente no high-poly (costuras): usa o lado que concorda com a low-poly
    flip = (n * Nlow[ok]).sum(1) < 0
    n[flip] *= -1
    # limita desvios absurdos (raios que atravessaram para outra superfície)
    bad = (n * Nlow[ok]).sum(1) < 0.15
    n[bad] = Nlow[ok][bad]
    out[ok] = n
    return out


def encode_normals(S, Nh):
    t = (Nh * S["T"]).sum(1)
    b = (Nh * S["B"]).sum(1)
    nz = (Nh * S["N"]).sum(1)
    v = np.c_[t, b, nz]
    v /= np.linalg.norm(v, axis=1, keepdims=True) + 1e-12
    return v * 0.5 + 0.5


def occlusion(S, Nsurf, hm, rays=24, far=0.22, near=0.012, seed=3):
    """AO (alcance `far`) e cavidade (alcance `near`) por texel, raios cosseno-ponderados no hemisfério."""
    from trimesh.ray.ray_pyembree import RayMeshIntersector
    it = RayMeshIntersector(hm)
    P = S["P_hit"]
    n = len(P)
    rng = np.random.default_rng(seed)
    occ_far = np.zeros(n); occ_near = np.zeros(n)
    T, B = S["T"], S["B"]
    N = Nsurf
    Tn = T - N * (T * N).sum(1, keepdims=True)
    Tn /= np.linalg.norm(Tn, axis=1, keepdims=True) + 1e-12
    Bn = np.cross(N, Tn)
    org = P + N * 0.0015
    chunk = 400000
    for k in range(rays):
        u1, u2 = (k + rng.random()) / rays, rng.random()
        r = np.sqrt(u1); phi = 2 * np.pi * (u2 + 0.618 * k)
        lx, ly, lz = r * np.cos(phi), r * np.sin(phi), np.sqrt(max(1 - u1, 0))
        # rotação aleatória por texel (evita bandas)
        rot = rng.random(n) * 2 * np.pi
        cx, sx = np.cos(rot), np.sin(rot)
        ax_ = lx * cx - ly * sx; ay_ = lx * sx + ly * cx
        D = Tn * ax_[:, None] + Bn * ay_[:, None] + N * lz
        for s in range(0, n, chunk):
            o = org[s:s + chunk]; d = D[s:s + chunk]
            tri, ri, loc = it.intersects_id(o, d, multiple_hits=False, return_locations=True)
            dist = np.linalg.norm(loc - o[ri], axis=1)
            occ_far[s + ri[dist < far]] += 1.0 - dist[dist < far] / far * 0.6
            occ_near[s + ri[dist < near]] += 1.0
    ao = 1.0 - occ_far / rays
    cav = 1.0 - occ_near / rays
    return ao, cav


def to_image(S, values, fill_value=0.0, channels=None):
    res = S["res"]
    v = np.asarray(values, np.float64)
    if v.ndim == 1:
        v = v[:, None]
    img = np.full((res, res, v.shape[1]), fill_value, np.float64)
    img[S["ys"], S["xs"]] = v
    return img


def dilate(img, mask, iters=None):
    """Preenche os texels vazios com o valor do texel válido mais próximo (padding das ilhas -> mipmaps limpos)."""
    from scipy import ndimage
    _, (iy, ix) = ndimage.distance_transform_edt(~mask, return_indices=True)
    return img[iy, ix]


def blur_masked(img, mask, sigma=1.0):
    """Desfoque só dentro das ilhas (não mistura com o fundo)."""
    from scipy import ndimage
    m = mask.astype(np.float64)
    num = ndimage.gaussian_filter(img * m[..., None] if img.ndim == 3 else img * m, sigma=(sigma, sigma, 0) if img.ndim == 3 else sigma)
    den = ndimage.gaussian_filter(m, sigma)
    out = num / (den[..., None] if img.ndim == 3 else den + 1e-9) if img.ndim == 3 else num / (den + 1e-9)
    if img.ndim == 3:
        out = num / (den[..., None] + 1e-9)
    return np.where(mask[..., None] if img.ndim == 3 else mask, out, img)
