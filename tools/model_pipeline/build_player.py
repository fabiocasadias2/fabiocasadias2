#!/usr/bin/env python3
"""Pipeline offline do corpo do jogador (RUMO AO ESTRELATO).

Entrada : referencias/modelos/meshy_a_37906a.glb (jovem, 15 anos) e meshy_b_a36ac5.glb (18 anos).
Saída   : tools/model_pipeline/_cache/player_lod{0,1,2}.bin/.json  (dados crus)
          -> depois rode o conversor Godot (build_godot_meshes.gd) que grava assets/models/player/body_lod*.res

Uso:  python3 tools/model_pipeline/build_player.py && \
      /opt/godot47 --headless --path . -s res://tools/model_pipeline/build_godot_meshes.gd

Etapas: normaliza/alinha (frente -Z, pés em Y=0, 1,68 m e 1,80 m) -> decima para malha de trabalho -> pesos
de skinning (19 ossos do contrato) -> ajusta a topologia jovem sobre o adulto (proporções + pose + projeção +
desfaz a pose; perna direita espelhada) -> cabeça do adulto careca costurada no pescoço (forma jovem derivada) ->
LODs com decimação ponderada (rosto/mãos com mais detalhe) -> transfere forma adulta, campos de região, UV,
coordenadas do rosto e AO -> blend shapes (idade, massa, magro, 13 de rosto/nariz/orelhas)."""
import json
import os
import sys
import time
import numpy as np
import trimesh

sys.path.insert(0, os.path.dirname(__file__))
from common import CACHE, work_mesh, decimate, render, sheet  # noqa: E402
import rig  # noqa: E402
import fit  # noqa: E402
import head  # noqa: E402
from bald import smoothstep, SKULL_ADULT_POSED  # noqa: E402

LOD_TRIS = [5200, 1800, 560]
T0 = time.time()


def log(*a):
    print(f"[{time.time() - T0:6.1f}s]", *a, flush=True)


def bary_transfer(Vsrc, Fsrc, Q, fields):
    m = trimesh.Trimesh(Vsrc, Fsrc, process=False)
    cp, dist, tri = trimesh.proximity.closest_point(m, Q)
    bc = trimesh.triangles.points_to_barycentric(m.triangles[tri], cp)
    bc = np.clip(bc, 0, 1)
    bc /= bc.sum(1, keepdims=True)
    out = []
    for fl in fields:
        a = fl[Fsrc[tri]]
        if a.ndim == 2:
            out.append((a * bc).sum(1))
        else:
            out.append((a * bc[:, :, None]).sum(1))
    return out, dist


def fix_folds(V, F, iters=12):
    """Relaxa vértices de triângulos dobrados (normal oposta à dos vizinhos) — restos de decimação."""
    V = V.copy()
    A = rig.adjacency(len(V), F)
    deg = np.asarray(A.sum(1)).ravel()
    for _ in range(iters):
        m = trimesh.Trimesh(V, F, process=False)
        fn = m.face_normals
        vn = m.vertex_normals
        bad_f = (fn * vn[F].mean(1)).sum(1) < 0.2
        if not bad_f.any():
            break
        bad = np.zeros(len(V), bool)
        bad[F[bad_f].ravel()] = True
        avg = (A @ V) / deg[:, None]
        V[bad] = V[bad] + 0.7 * (avg[bad] - V[bad])
    return V


def vnormals(V, F):
    return np.asarray(trimesh.Trimesh(V, F, process=False).vertex_normals)


def fit_ellipsoid_axis(P):
    """Elipsoide alinhado aos eixos por mínimos quadrados: a x² + b y² + c z² + d x + e y + f z = 1."""
    x, y, z = P.T
    A = np.c_[x * x, y * y, z * z, x, y, z]
    s, *_ = np.linalg.lstsq(A, np.ones(len(P)), rcond=None)
    a, b, c, d, e, f = s
    cx, cy, cz = -d / (2 * a), -e / (2 * b), -f / (2 * c)
    k = 1 + a * cx * cx + b * cy * cy + c * cz * cz
    return np.array([cx, cy, cz]), np.sqrt(k / np.array([a, b, c]))


def ambient_occlusion(V, F, N, rays=64, dist=0.10):
    m = trimesh.Trimesh(V, F, process=False)
    rng = np.random.default_rng(1)
    d = rng.normal(size=(rays, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True)
    occ = np.zeros(len(V))
    try:
        it = trimesh.ray.ray_triangle.RayMeshIntersector(m)
    except Exception:
        return np.ones(len(V))
    for k in range(rays):
        dirs = np.where((d[k] @ N.T)[:, None] < 0, -d[k], d[k])
        org = V + N * 0.004
        loc, ri, ti = it.intersects_location(org, dirs, multiple_hits=False)
        if len(ri):
            hd = np.linalg.norm(loc - org[ri], axis=1)
            hit = ri[hd < dist]
            occ[hit] += 1
    ao = 1 - occ / rays
    ao = rig.laplacian_smooth(ao, rig.adjacency(len(V), F), iters=3, lam=0.5)
    return np.clip(ao * 1.2, 0.35, 1)


# ------------------------------------------------------------------------------------------------- campos

def region_fields(V, prim, J):
    """CUSTOM0 = (arm_t, leg_t, scalp, front) é preenchido aqui só com arm_t/leg_t; COLOR.r = gola, COLOR.g = cintura."""
    n = len(V)
    arm_t = np.full(n, -0.5)
    leg_t = np.full(n, -0.5)
    for side in "LR":
        a, b = J["shoulder_" + side], J["wrist_" + side]
        ab = b - a
        t = ((V - a) @ ab) / (ab @ ab)
        m = np.isin(prim, [rig.IDX["UpperArm" + side], rig.IDX["Forearm" + side], rig.IDX["Hand" + side]])
        arm_t[m] = t[m]
        a, b = J["hip_" + side], J["ankle_" + side]
        ab = b - a
        t = ((V - a) @ ab) / (ab @ ab)
        m = np.isin(prim, [rig.IDX["Thigh" + side], rig.IDX["Shin" + side]])
        leg_t[m] = t[m]
        m = prim == rig.IDX["Foot" + side]
        leg_t[m] = np.maximum(t[m], 1.02)
    # gola: decote em V na frente; 1 = pode ter roupa
    front = smoothstep(0.0, -0.04, V[:, 2] - J["neck"][2])
    vdepth = 0.055 * np.clip(1 - np.abs(V[:, 0]) / 0.055, 0, 1) * front
    collar_y = 1.296 - vdepth
    collar = np.clip(0.5 + (collar_y - V[:, 1]) / 0.03, 0, 1)
    waist = np.clip(0.5 + (V[:, 1] - 0.858) / 0.03, 0, 1)
    return arm_t, leg_t, collar, waist


def build():
    log("carregando malhas de trabalho")
    ym = work_mesh("young")
    am = work_mesh("adult")
    v, f = decimate(ym.vertices, ym.faces, 40000)
    N = vnormals(v, f)
    idx, w, prim = rig.compute_weights(v, f, rig.YOUNG_J)
    log("ajustando o adulto sobre a topologia jovem")
    ad, R, _ = fit.fit_adult(v, f, N, idx, w, np.zeros(len(v)), am, log=log)
    log("cabeça do adulto + costura no pescoço")
    Vy, Va, F, is_head, hairw = head.assemble(v, f, ad, am, R, log=log)
    # coordenadas do rosto (relativas à orelha do adulto, escala do adulto): só a cabeça
    face = np.zeros((len(Vy), 3))
    hm = is_head
    face[hm] = head.youth_to_adult(Vy[hm]) - fit.EAR_A
    face[~hm] = np.c_[np.zeros((~hm).sum()), np.full((~hm).sum(), -0.3), np.zeros((~hm).sum())]
    # crânios (para os cabelos): ajusta elipsoides ao couro cabeludo
    # crânio do adulto em repouso = elipsoide da "careca" + translação da cabeça; jovem = youthify dele
    P = rig.ADULT_POSED_J
    ca = SKULL_ADULT_POSED["center"] + (R["head"] - P["head"])
    ra = SKULL_ADULT_POSED["radii"].copy()
    cpos = SKULL_ADULT_POSED["center"]
    cy = head.youthify(cpos[None])[0]
    ry = np.array([(head.youthify((cpos + np.eye(3)[k] * ra[k])[None])[0] - head.youthify((cpos - np.eye(3)[k] * ra[k])[None])[0])[k] / 2 for k in range(3)])
    log(f"  crânio jovem c={cy.round(3)} r={ry.round(3)} | adulto c={ca.round(3)} r={ra.round(3)}")
    np.savez(os.path.join(CACHE, "dense.npz"), vy=Vy, va=Va, f=F, head=is_head, hair=hairw, face=face)
    # marcos do jovem final (cabeça trocada): topo da cabeça
    JY = dict(rig.YOUNG_J)
    JY["head_top"] = np.array([0.0, Vy[:, 1].max() - 0.005, JY["head"][2]])
    JA = dict(R)
    JA["head_top"] = np.array([0.0, Va[:, 1].max() - 0.005, JA["head"][2]])
    meta_common = {
        "bones": rig.NAMES, "parents": rig.PARENT,
        "joints_young": [JY[rig.SEG[n][0]].tolist() for n in rig.NAMES],
        "joints_adult": [JA[rig.SEG[n][0]].tolist() for n in rig.NAMES],
        "head_top_young": JY["head_top"].tolist(), "head_top_adult": JA["head_top"].tolist(),
        "skull_young": {"center": cy.tolist(), "radii": ry.tolist()},
        "skull_adult": {"center": ca.tolist(), "radii": ra.tolist()},
        "height_young": float(Vy[:, 1].max()), "height_adult": float(Va[:, 1].max()),
        "ear_adult": fit.EAR_A.tolist(),
    }
    quality = np.ones(len(Vy))
    quality[is_head] = 6.0
    face_front = smoothstep(-0.03, -0.07, face[:, 2]) * is_head
    quality += face_front * 6.0
    hand = np.isin(rig.compute_weights(Vy, F, JY)[2], [rig.IDX[n] for n in ("HandL", "HandR")])
    quality[hand] = 2.5
    for lod, target in enumerate(LOD_TRIS):
        log(f"LOD{lod}: decimando para {target}")
        Vl, Fl = head.decimate_ml(Vy, F, target, quality=quality)
        # remove vértices soltos
        used = np.unique(Fl)
        rm = -np.ones(len(Vl), int); rm[used] = np.arange(len(used))
        Vl = Vl[used]; Fl = rm[Fl]
        (Val, hl, hwl, fl), _ = bary_transfer(Vy, F, Vl, [Va, is_head.astype(float), hairw, face])
        Vl = fix_folds(Vl, Fl)
        Val = fix_folds(Val, Fl)
        export_lod(lod, Vl, Fl, Val, hl, hwl, fl, JY, JA, meta_common)
    log("pronto")


def face_shapes(Vy, face, is_head, Ny):
    """Blend shapes de rosto (deltas definidos no espaço do rosto do adulto, ~escala real)."""
    h = (is_head > 0.5).astype(float)
    x, y, z = face[:, 0] - 0.0025, face[:, 1], face[:, 2]
    fr = smoothstep(-0.02, -0.06, z)      # frente do rosto
    S = {}
    def zero():
        return np.zeros_like(Vy)
    low = smoothstep(0.0, -0.06, y) * h
    d = zero(); d[:, 0] = x * 0.16 * low * smoothstep(0.08, 0.04, np.abs(z)) ; S["jaw_wide"] = d
    d = zero(); d[:, 1] = -0.014 * smoothstep(0.0, -0.08, y) * h * smoothstep(0.03, -0.02, z); S["face_long"] = d
    mid = smoothstep(0.06, 0.02, y) * smoothstep(-0.09, -0.04, y) * h
    d = zero(); d[:, 0] = -x * 0.12 * mid; S["face_narrow"] = d
    chin = smoothstep(-0.035, -0.07, y) * h * fr
    d = zero(); d[:, 0] = -x * 0.30 * chin; d[:, 1] = -0.004 * chin; d[:, 2] = -0.004 * chin; S["chin_point"] = d
    cheek = np.exp(-(((np.abs(x) - 0.04) / 0.022) ** 2 + ((y + 0.015) / 0.025) ** 2)) * h
    d = Ny * (0.007 * cheek)[:, None]; S["cheeks_full"] = d
    cb = np.exp(-(((np.abs(x) - 0.048) / 0.015) ** 2 + ((y - 0.012) / 0.012) ** 2)) * h
    d = Ny * (0.005 * cb)[:, None]; S["cheekbones"] = d
    brow = np.exp(-((x / 0.05) ** 2 + ((y - 0.045) / 0.012) ** 2)) * h * fr
    d = zero(); d[:, 2] = -0.005 * brow; d[:, 1] = -0.002 * brow; S["brow_ridge"] = d
    nose_c = np.array([0.0025, 0.005, -0.12])
    nd = np.linalg.norm((face - nose_c) / np.array([0.022, 0.035, 0.03]), axis=1)
    nose = smoothstep(1.0, 0.4, nd) * h
    d = zero(); d[:] = (face - nose_c) * 0.25 * nose[:, None]; S["nose_big"] = d
    d = zero(); d[:, 0] = (x) * 0.45 * nose * smoothstep(0.03, -0.01, y); S["nose_wide"] = d
    bridge = nose * smoothstep(-0.005, 0.02, y) * smoothstep(0.045, 0.025, y)
    d = zero(); d[:, 2] = -0.005 * bridge; d[:, 1] = -0.002 * nose * smoothstep(0.0, -0.01, y); S["nose_hook"] = d
    tip = nose * smoothstep(0.015, -0.005, y)
    d = zero(); d[:, 1] = 0.004 * tip; d[:, 2] = -0.002 * tip; S["nose_up"] = d
    d = zero(); d[:, 2] = (z - nose_c[2] + 0.0) * 0.0; d[:, 2] = 0.006 * nose * fr; d[:, 0] = x * 0.25 * nose; S["nose_flat"] = d
    ear = smoothstep(0.055, 0.07, np.abs(x)) * smoothstep(0.045, 0.0, np.abs(z)) * smoothstep(0.06, 0.02, np.abs(y + 0.005)) * h
    ec = np.c_[np.sign(x) * 0.07, np.full(len(x), -0.005), np.zeros(len(x))]
    d = (face - ec) * 0.3 * ear[:, None]; d[:, 0] += np.sign(x) * 0.004 * ear; S["ears_big"] = d
    return S


def export_lod(lod, Vy, F, Va, is_head, hairw, face, JY, JA, meta_common):
    n = len(Vy)
    Ny = vnormals(Vy, F)
    Na = vnormals(Va, F)
    idx, w, prim = rig.compute_weights(Vy, F, JY)
    arm_t, leg_t, collar, waist = region_fields(Vy, prim, JY)
    front = smoothstep(0.05, -0.03, face[:, 2]) * (is_head > 0.5)
    ao = ambient_occlusion(Vy, F, Ny) if lod < 2 else np.ones(n)
    # corrige AO do adulto/jovem: usa o mesmo
    scalp = rig.laplacian_smooth(np.clip(hairw, 0, 1), rig.adjacency(n, F), iters=3, lam=0.5)
    # UV = posição de repouso do jovem (padrões da camisa); UV2 = rosto (m, relativo à orelha do adulto)
    uv = np.c_[Vy[:, 0], Vy[:, 1]]
    uv2 = np.c_[face[:, 0], face[:, 1]]
    color = np.c_[collar, waist, ao, (is_head > 0.5).astype(float)]
    custom0 = np.c_[arm_t, leg_t, scalp, front]
    # blend shapes
    shapes = {}
    shapes["age_adult"] = (Va - Vy, Na - Ny)
    # massa muscular (22–30 / "forte") e magro, ao longo da normal, por região
    reg = np.zeros(n)
    for name, k in (("Chest", 1.0), ("Spine", 0.8), ("Hips", 0.5), ("Neck", 0.7), ("Shoulder", 1.0),
                    ("UpperArm", 1.0), ("Forearm", 0.7), ("Hand", 0.15), ("Thigh", 0.9), ("Shin", 0.6),
                    ("Foot", 0.0), ("Head", 0.05)):
        for b in rig.NAMES:
            if b.startswith(name):
                reg[prim == rig.IDX[b]] = k
    reg = rig.laplacian_smooth(reg, rig.adjacency(n, F), iters=4)
    Nm = (Ny + Na); Nm /= np.linalg.norm(Nm, axis=1, keepdims=True) + 1e-9
    for nm, amt in (("bulk", 0.013), ("slim", -0.010)):
        d = Nm * (amt * reg)[:, None]
        shapes[nm] = (d, vnormals(Vy + d, F) - Ny)
    for nm, d in face_shapes(Vy, face, is_head, Ny).items():
        shapes[nm] = (d, vnormals(Vy + d, F) - Ny)
    meta = dict(meta_common)
    meta.update({"lod": lod, "vertex_count": int(n), "triangles": int(len(F)), "shapes": list(shapes.keys())})
    arrays = {
        "vertex": Vy, "normal": Ny, "uv": uv, "uv2": uv2, "color": color, "custom0": custom0,
        "bones": idx.astype(np.float32), "weights": w,
    }
    blob = []
    layout = []
    off = 0
    for k, a in arrays.items():
        a = np.ascontiguousarray(a, np.float32)
        layout.append({"name": k, "offset": off, "count": int(a.size), "cols": int(a.shape[1])})
        blob.append(a.tobytes()); off += a.size * 4
    fi = np.ascontiguousarray(F[:, ::-1], np.int32)   # Godot usa ordem horária para frente
    layout.append({"name": "index", "offset": off, "count": int(fi.size), "cols": 3, "int": True})
    blob.append(fi.tobytes()); off += fi.size * 4
    for k, (dv, dn) in shapes.items():
        for suffix, a in (("pos", Vy + dv), ("nrm", Ny + dn)):
            if suffix == "nrm":
                a = a / (np.linalg.norm(a, axis=1, keepdims=True) + 1e-9)
            a = np.ascontiguousarray(a, np.float32)
            layout.append({"name": f"shape:{k}:{suffix}", "offset": off, "count": int(a.size), "cols": 3})
            blob.append(a.tobytes()); off += a.size * 4
    meta["layout"] = layout
    base = os.path.join(CACHE, f"player_lod{lod}")
    with open(base + ".bin", "wb") as fh:
        fh.write(b"".join(blob))
    with open(base + ".json", "w") as fh:
        json.dump(meta, fh)
    log(f"  LOD{lod}: {n} vértices, {len(F)} triângulos, {len(shapes)} blend shapes")
    # imagens de conferência
    if lod == 0:
        cols = np.c_[0.6 + 0.4 * collar * waist, 0.6 + 0.4 * (arm_t > 0.3), 0.6 + 0.4 * (leg_t > 0.48)] * ao[:, None]
        sheet([render(Vy, F, "front", size=600, colors=cols), render(Va, F, "front", size=600, colors=cols),
               render(Va, F, "side", size=600)], os.path.join(CACHE, "lod0_check.png"))


if __name__ == "__main__":
    build()
