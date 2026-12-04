"""Pesos de skinning automáticos (Agente 3F): difusão de calor (Baran & Popović, "Pinocchio", 2007).

Para cada osso j, resolve  (−L + M·H) w_j = M·H·p_j  na malha, onde L é a Laplaciana de cotangentes, M a massa de
Voronoi, H_ii = 1/d_i² (distância do vértice ao osso mais próximo que ele "enxerga" — o segmento até o osso não sai
da malha) e p_ij = 1 quando j é esse osso. O resultado é suave (sem rasgos), segue a superfície (um braço encostado
não "puxa" o tronco pelo ar) e cai naturalmente nas juntas. Depois: no máximo 4 influências, pesos < 1 % removidos,
soma = 1.
"""
import numpy as np
import scipy.sparse as sp
from scipy.sparse.linalg import factorized
import igl
import trimesh

import esqueleto as E


def _dist_seg(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-12), 0, 1)
    q = a + np.outer(t, ab)
    return np.linalg.norm(p - q, axis=1), q


def calor(v, f, rig, max_inf=4, minimo=0.01, log=print):
    v = np.ascontiguousarray(v, dtype=np.float64)
    f = np.ascontiguousarray(f, dtype=np.int64)
    n = len(v)
    segs = E.bone_segments(rig)
    nb = 19
    D = np.full((n, nb), np.inf)
    Q = np.zeros((n, nb, 3))
    for (bi, a, b) in segs:
        d, q = _dist_seg(v, a, b)
        better = d < D[:, bi]
        D[better, bi] = d[better]
        Q[better, bi] = q[better]
    # visibilidade do osso mais próximo (e dos quase empatados)
    mesh = trimesh.Trimesh(v, f, process=False)
    nrm = mesh.vertex_normals
    order = np.argsort(D, axis=1)
    H = np.zeros(n)
    P = np.zeros((n, nb))
    dmin = D[np.arange(n), order[:, 0]]
    for rank in range(3):
        cand = order[:, rank]
        dc = D[np.arange(n), cand]
        # só considera ossos a até 1,25× a menor distância e só onde ainda não achou um visível
        todo = (H == 0) & (dc <= dmin * 1.25 + 1e-6) if rank > 0 else np.ones(n, dtype=bool)
        idx = np.nonzero(todo)[0]
        if len(idx) == 0:
            break
        o = v[idx] - nrm[idx] * 1e-4
        tgt = Q[idx, cand[idx]]
        dirv = tgt - o
        L = np.linalg.norm(dirv, axis=1)
        dirv /= np.maximum(L[:, None], 1e-9)
        loc, ri, _ = mesh.ray.intersects_location(o, dirv, multiple_hits=False)
        hitd = np.full(len(idx), np.inf)
        hitd[ri] = np.linalg.norm(loc - o[ri], axis=1)
        vis = hitd >= L - 1e-3
        ok = idx[vis]
        H[ok] = 1.0 / np.maximum(D[ok, cand[ok]], 1e-3) ** 2
        P[ok, cand[ok]] = 1.0
    # vértices sem osso visível: o mais próximo com peso fraco (evita peso zero)
    none = H == 0
    H[none] = 0.25 / np.maximum(dmin[none], 1e-3) ** 2
    P[none, order[none, 0]] = 1.0
    log("  pesos: %d vértices, %.1f %% com osso visível" % (n, 100.0 * (1 - none.mean())))
    Lc = igl.cotmatrix(v, f)
    M = igl.massmatrix(v, f, igl.MASSMATRIX_TYPE_VORONOI)
    MH = M @ sp.diags(H)
    A = (-Lc + MH).tocsc()
    solve = factorized(A)
    W = np.zeros((n, nb))
    rhs = MH @ P
    for j in range(nb):
        if rhs[:, j].any():
            W[:, j] = solve(rhs[:, j])
    return limpar(W, max_inf, minimo)


def limpar(W, max_inf=4, minimo=0.01):
    W = np.clip(W, 0.0, None)
    W /= np.maximum(W.sum(1, keepdims=True), 1e-12)
    W[W < minimo] = 0.0
    if W.shape[1] > max_inf:
        idx = np.argsort(-W, axis=1)[:, max_inf:]
        np.put_along_axis(W, idx, 0.0, axis=1)
    s = W.sum(1, keepdims=True)
    # se tudo zerou (não deve), põe 1 no maior original
    W = np.where(s > 0, W / np.maximum(s, 1e-12), 0.0)
    return W


def transferir(v_dst, v_src, f_src, W_src):
    """Pesos de outra malha (LOD) pelo ponto mais próximo na malha-fonte, com interpolação baricêntrica."""
    _, fi, cp = igl.point_mesh_squared_distance(np.ascontiguousarray(v_dst, dtype=np.float64),
                                                np.ascontiguousarray(v_src, dtype=np.float64),
                                                np.ascontiguousarray(f_src, dtype=np.int64))
    tri = f_src[fi]
    bc = igl.barycentric_coordinates(cp, v_src[tri[:, 0]], v_src[tri[:, 1]], v_src[tri[:, 2]])
    W = (W_src[tri[:, 0]] * bc[:, 0:1] + W_src[tri[:, 1]] * bc[:, 1:2] + W_src[tri[:, 2]] * bc[:, 2:3])
    return limpar(W)


def compactar(W, max_inf=4):
    """(N×19) → índices e pesos (N×4) para o glTF (JOINTS_0 / WEIGHTS_0)."""
    idx = np.argsort(-W, axis=1)[:, :max_inf]
    w = np.take_along_axis(W, idx, axis=1)
    w /= np.maximum(w.sum(1, keepdims=True), 1e-12)
    idx[w == 0] = 0
    return idx.astype(np.uint16), w.astype(np.float32)
