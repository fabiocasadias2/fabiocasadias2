"""Malhas low-poly do jogador (LOD0/1/2) a partir do high-poly (hipoly.py), com UV (xatlas) compartilhado.

LOD0: decimação por quádricas ponderada (rosto/olhos/orelhas/mãos com mais densidade, silhueta preservada).
UV: xatlas com a cabeça (e mais ainda o rosto) ampliada antes da parametrização -> mais texels no rosto.
LOD1/LOD2: decimação do LOD0 preservando as costuras de UV (mesma textura para os 3 LODs).
"""
import os
import time
import numpy as np
import trimesh

from common import CACHE
from hipoly import ss, log as _log
import hipoly

LOD_TRIS = [12500, 3600, 1000]


def log(*a):
    _log(*a)


def importance(V):
    x, y, z = V[:, 0], V[:, 1], V[:, 2]
    ax = np.abs(x)
    w = np.ones(len(V))
    head = ss(1.34, 1.37, y)
    w += 1.5 * head
    face = head * ss(-0.03, -0.06, z) * (1 - ss(0.06, 0.075, ax)) * (1 - ss(1.49, 1.51, y))
    w += 7.0 * face
    eyes = np.exp(-(((ax - 0.0315) / 0.02) ** 2 + ((y - 1.4555) / 0.012) ** 2)) * ss(-0.06, -0.08, z)
    w += 14.0 * eyes
    lips = np.exp(-((x / 0.025) ** 2 + ((y - 1.39) / 0.01) ** 2)) * ss(-0.08, -0.095, z)
    w += 6.0 * lips
    ears = (ax > 0.085) * ss(1.40, 1.41, y) * (1 - ss(1.49, 1.50, y)) * head
    w += 3.0 * ears
    hands = ss(0.30, 0.34, ax) * (1 - ss(0.86, 0.90, y))
    w += 2.5 * hands
    feet = 1 - ss(0.10, 0.14, y)
    w += 0.6 * feet
    return w


def decimate_weighted(V, F, target, weight_fn=importance, boundary=False):
    import pymeshlab
    ms = pymeshlab.MeshSet()
    ms.add_mesh(pymeshlab.Mesh(V, F, v_scalar_array=weight_fn(V)))
    ms.meshing_decimation_quadric_edge_collapse(targetfacenum=target, qualityweight=True, preservetopology=True,
                                                preservenormal=True, optimalplacement=True,
                                                qualitythr=0.3, preserveboundary=boundary, autoclean=True)
    m = ms.current_mesh()
    return m.vertex_matrix().astype(float), m.face_matrix().astype(np.int64)


def clean(V, F):
    import pymeshlab
    ms = pymeshlab.MeshSet()
    ms.add_mesh(pymeshlab.Mesh(V, F))
    for _ in range(3):
        ms.meshing_remove_duplicate_faces()
        ms.meshing_remove_null_faces()
        ms.meshing_repair_non_manifold_edges(method=0)
        ms.meshing_repair_non_manifold_vertices()
        ms.meshing_remove_unreferenced_vertices()
        ms.meshing_close_holes(maxholesize=30)
    ms.meshing_re_orient_faces_coherently()
    m = ms.current_mesh()
    return m.vertex_matrix().astype(float), m.face_matrix().astype(np.int64)


def heal(V, F, rounds=6):
    """Remove faces em volta de arestas abertas/não-manifold e fecha os buracos resultantes."""
    import pymeshlab
    for _ in range(rounds):
        e = np.sort(np.r_[F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]], axis=1)
        u, inv, c = np.unique(e, axis=0, return_inverse=True, return_counts=True)
        bad_e = u[c != 2]
        if len(bad_e) == 0:
            break
        bad = np.zeros(len(V), bool)
        bad[bad_e.ravel()] = True
        ring = bad[F].any(1)
        bad2 = np.zeros(len(V), bool)
        bad2[F[ring].ravel()] = True
        F = F[~bad2[F].any(1)]
        ms = pymeshlab.MeshSet()
        ms.add_mesh(pymeshlab.Mesh(V, F))
        ms.meshing_remove_unreferenced_vertices()
        ms.meshing_repair_non_manifold_edges(method=0)
        ms.meshing_repair_non_manifold_vertices()
        ms.meshing_close_holes(maxholesize=60, newfaceselected=False)
        ms.meshing_re_orient_faces_coherently()
        m = ms.current_mesh()
        V, F = m.vertex_matrix().astype(float), m.face_matrix().astype(np.int64)
    return V, F


def build_lod0():
    p = os.path.join(CACHE, "lod0_geom.npz")
    if os.path.exists(p):
        d = np.load(p)
        return d["v"], d["f"]
    p250 = os.path.join(CACHE, "hipoly_250k.npz")
    if os.path.exists(p250):
        d = np.load(p250)
        v1, f1 = d["v"], d["f"]
    else:
        V, F = hipoly.build()
        log("decimando high-poly -> 200k (fast_simplification; o quádrico do pymeshlab quebra no high-poly)")
        from common import decimate
        v1, f1 = decimate(V, F, 200000)
        v1, f1 = clean(v1, f1)
        np.savez(p250, v=v1, f=f1)
    log("LOD0: decimação ponderada")
    v0, f0 = decimate_weighted(v1, f1, LOD_TRIS[0])
    v0, f0 = clean(v0, f0)
    m = trimesh.Trimesh(v0, f0, process=True)
    trimesh.repair.fill_holes(m)
    trimesh.repair.fix_winding(m)
    log(f"LOD0: {len(m.vertices)} v, {len(m.faces)} tri, fechado={m.is_watertight}")
    np.savez(p, v=m.vertices, f=m.faces)
    return np.asarray(m.vertices), np.asarray(m.faces)


def uv_atlas(V, F, res=1024):
    """xatlas com a cabeça ampliada (mais texels no rosto). Devolve (vmap, F_split, UV)."""
    import xatlas
    x, y, z = V[:, 0], V[:, 1], V[:, 2]
    head = ss(1.335, 1.37, y)
    face = head * ss(-0.02, -0.05, z) * (1 - ss(1.50, 1.52, y))
    s = 0.9 * head + 0.5 * face
    hands = ss(0.31, 0.34, np.abs(x)) * (1 - ss(0.86, 0.9, y))
    c = np.array([0.0, 1.45, 0.0])
    hc = np.c_[np.sign(x) * 0.40, np.full(len(x), 0.74), np.zeros(len(x))]
    # amplia (só para a parametrização) a cabeça em torno do seu centro e as mãos em torno da palma
    Vs = V + (V - c) * s[:, None] + (V - hc) * (0.3 * hands)[:, None]
    atlas = xatlas.Atlas()
    atlas.add_mesh(Vs.astype(np.float32), F.astype(np.uint32))
    co = xatlas.ChartOptions()
    co.max_iterations = 4
    co.normal_deviation_weight = 2.0
    co.normal_seam_weight = 4.0
    co.max_cost = 2.0
    po = xatlas.PackOptions()
    po.resolution = res
    po.padding = 10 if res >= 2048 else 6
    po.bilinear = True
    po.bruteForce = False
    atlas.generate(co, po)
    vmap, Fs, uv = atlas[0]
    return vmap.astype(np.int64), Fs.astype(np.int64), uv.astype(np.float64)


if __name__ == "__main__":
    v, f = build_lod0()
    vm, fs, uv = uv_atlas(v, f)
    print(len(vm), len(fs), uv.min(0), uv.max(0))
