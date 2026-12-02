#!/usr/bin/env python3
"""Pipeline offline do jogador (RUMO AO ESTRELATO) — Agente 3B, semi-realista, TUDO a partir do meshy_a.

Entrada : referencias/modelos/meshy_a_37906a.glb (decisão do dono: o único modelo base; ≈ 15 anos)
Saída   : _cache/player_lod{0,1,2}.bin/.json (malhas) + assets/models/player/body_{nrm,mask}.png (texturas 2048²)
          -> conversor Godot (build_godot_meshes.gd) grava assets/models/player/body_lod*.res

Uso:  python3 tools/model_pipeline/build_player.py && \\
      /opt/godot47 --headless --path . -s res://tools/model_pipeline/build_godot_meshes.gd

Etapas:
  hipoly.build()     high-poly limpo (corpo sem facetas com os detalhes; cabeça careca semi-realista: face.py)
  LOD0               decimação por quádricas ponderada (rosto/olhos/boca/orelhas/mãos mais densos) ~16k tri
  UV                 xatlas 2048² com a cabeça (e mais ainda o rosto) ampliada -> mais texels no rosto
  LOD1/LOD2          decimação do LOD0 preservando as costuras de UV (mesmas texturas nos 3 LODs)
  rig                19 ossos do contrato, pesos por proximidade de segmento + suavização (rig.py)
  bake               normal map (tangent-space, verde +Y), AO, cavidade, olhos (esclera/íris/pupila), lábios
  blend shapes       idade (age_adult = 18 anos, mature = 22–30, aged = veterano), físico (bulk, slim),
                     rosto (12 formas do catálogo combinam jaw_wide, face_long, ... ) e nariz/orelhas
"""
import json
import os
import sys
import time
import numpy as np
import trimesh

sys.path.insert(0, os.path.dirname(__file__))
from common import CACHE, ROOT  # noqa: E402
from hipoly import ss  # noqa: E402
import hipoly  # noqa: E402
import lowpoly  # noqa: E402
import rig  # noqa: E402
import bake  # noqa: E402
import face  # noqa: E402

LOD_TRIS = [16000, 5000, 1500]
TEX = 2048
EYE_Y = face.E["ey"]
HEAD_ADULT = 0.93            # cabeça aos 18 relativa aos 15 (mesmo modelo): proporção cabeça/corpo
OUT_TEX = os.path.join(ROOT, "assets", "models", "player")
T0 = time.time()


def log(*a):
    print(f"[{time.time() - T0:6.1f}s]", *a, flush=True)


# ------------------------------------------------------------------------------------------------ rig / marcos

def joints():
    J = dict(rig.YOUNG_J)
    # cabeça 10 % menor com pivô no pescoço (hipoly.warp_head) e topo do crânio rebaixado (face.py)
    J["head"] = np.array([0.0, 1.3665, 0.02])
    J["head_top"] = np.array([0.0, 1.556, 0.01])
    return J


def vnormals(V, F):
    return np.asarray(trimesh.Trimesh(V, F, process=False).vertex_normals)


def fit_skull(V):
    """Elipsoide (alinhado) ajustado ao couro cabeludo (para os cabelos)."""
    x, y, z = V.T
    m = ((y > 1.49) | ((y > 1.40) & (z > 0.03))) & (np.abs(x) < 0.09)
    P = V[m]
    x, y, z = P.T
    A = np.c_[x * x, y * y, z * z, x, y, z]
    s, *_ = np.linalg.lstsq(A, np.ones(len(P)), rcond=None)
    a, b, c, d, e, f = s
    cx, cy, cz = -d / (2 * a), -e / (2 * b), -f / (2 * c)
    k = 1 + a * cx * cx + b * cy * cy + c * cz * cz
    return np.array([0.0, cy, cz]), np.sqrt(k / np.array([a, b, c]))


# ------------------------------------------------------------------------------------------------ campos

def collar_line(V):
    """Altura da gola: decote em V na frente (fundo 1,262), 1,330 nas laterais, 1,348 atrás (cobre o trapézio)."""
    x, z = V[:, 0], V[:, 2]
    back = ss(-0.02, 0.04, z)
    vdepth = 0.068 * np.clip(1 - np.abs(x) / 0.058, 0, 1) ** 1.15 * (1 - back)
    return 1.330 + 0.018 * back - vdepth


def region_fields(V, prim, J):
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
    collar = np.clip(0.5 + (collar_line(V) - V[:, 1]) / 0.004, 0, 1)
    waist = np.clip(0.5 + (V[:, 1] - 0.832) / 0.004, 0, 1)
    return arm_t, leg_t, collar, waist


def scalp_field(V):
    """1 onde nasce cabelo (couro cabeludo), 0 no rosto/orelhas/pescoço. Linha do cabelo por azimute."""
    x, y, z = V.T
    c = np.array([0.0, 1.455, 0.012])
    a = np.arctan2(x, -(z - c[2]))          # 0 = frente
    aa = np.abs(a)
    hl = np.where(aa < 0.5, 1.508 - 0.006 * (aa / 0.5) ** 2,
                  np.where(aa < 1.15, 1.502 + (1.47 - 1.502) * ss(0.5, 1.15, aa),
                           np.where(aa < 1.75, 1.47 + (1.405 - 1.47) * ss(1.2, 1.7, aa),
                                    1.405 + (1.372 - 1.405) * ss(1.9, 2.6, aa))))
    ear = np.exp(-(((np.abs(x) - 0.075) / 0.02) ** 2 + ((y - 1.445) / 0.035) ** 2 + ((z - 0.012) / 0.025) ** 2))
    s = ss(hl - 0.002, hl + 0.006, y) * (1 - np.clip(ear * 1.6, 0, 1))
    return np.clip(s, 0, 1)


# ------------------------------------------------------------------------------------------------ deformações

def _gauss(V, c, r):
    return np.exp(-(((V - c) / r) ** 2).sum(1))


def age_adult_field(V, J):
    """15 -> 18 anos (mesmo modelo): cabeça relativamente menor, pescoço mais longo, ombros/peito mais largos,
    rosto mais longo e menos infantil, mãos/pés um pouco maiores. Devolve (deslocamento, juntas deformadas)."""
    def warp(P):
        P = P.copy()
        x, y, z = P[:, 0], P[:, 1], P[:, 2]
        out = P.copy()
        # pescoço mais longo: tudo acima de 1,30 sobe 1,2 cm (gradual 1,29–1,34)
        out[:, 1] += 0.014 * ss(1.29, 1.34, y)
        # cabeça 5 % menor em torno da base do crânio
        hc = np.array([0.0, 1.37, 0.02])
        hk = ss(1.33, 1.37, y)
        out = out + ((hc - P) * (1 - HEAD_ADULT)) * hk[:, None]
        # rosto: terço inferior mais longo e mandíbula mais marcada (menos "bebê")
        low = ss(1.43, 1.38, y) * hk * ss(0.02, -0.04, z)
        out[:, 1] -= 0.004 * low
        # ombros e tórax mais largos (braços inteiros deslocados para fora)
        arm = ss(0.15, 0.20, np.abs(x)) * ss(0.70, 0.75, y)   # braço/mão (x além do ombro)
        tor = ss(0.95, 1.22, y) * (1 - hk) * (1 - arm)
        out[:, 0] += x * 0.09 * tor
        out[:, 0] += np.sign(x) * 0.02 * arm * ss(0.9, 1.1, y)
        # peito mais profundo
        out[:, 2] -= 0.008 * ss(1.0, 1.15, y) * (1 - ss(1.25, 1.32, y)) * ss(0.0, -0.05, z - 0.035) * (1 - arm)
        # pernas 2,5 % mais longas (abaixo do quadril), resto sobe junto
        out[:, 1] += 0.025 * np.minimum(y, 0.82)
        return out
    W = warp(V)
    JW = {k: warp(v[None])[0] for k, v in J.items()}
    return W - V, JW


def bulk_field(V, N, prim):
    reg = np.zeros(len(V))
    for name, k in (("Chest", 1.0), ("Spine", 0.7), ("Hips", 0.45), ("Neck", 0.8), ("Shoulder", 1.1),
                    ("UpperArm", 1.0), ("Forearm", 0.75), ("Hand", 0.12), ("Thigh", 0.9), ("Shin", 0.65),
                    ("Foot", 0.0), ("Head", 0.0)):
        for b in rig.NAMES:
            if b.startswith(name):
                reg[prim == rig.IDX[b]] = k
    return reg


def face_shapes(V, N, is_head):
    """Blend shapes do rosto; coordenadas do rosto: x, y relativo à linha dos olhos, z (frente = -)."""
    h = is_head
    x, y, z = V[:, 0], V[:, 1] - EYE_Y, V[:, 2]
    fr = ss(-0.03, -0.07, z)
    S = {}

    def zero():
        return np.zeros_like(V)
    jaw = ss(-0.04, -0.085, y) * h * ss(0.10, 0.03, z)
    d = zero(); d[:, 0] = x * 0.16 * jaw * ss(0.015, 0.05, np.abs(x)); S["jaw_wide"] = d
    d = zero(); d[:, 1] = -0.012 * ss(-0.02, -0.09, y) * h * ss(0.04, -0.03, z); S["face_long"] = d
    mid = ss(0.03, -0.01, y) * ss(-0.10, -0.05, y) * h
    d = zero(); d[:, 0] = -x * 0.11 * mid; S["face_narrow"] = d
    chin = ss(-0.07, -0.10, y) * h * fr
    d = zero(); d[:, 0] = -x * 0.28 * chin; d[:, 1] = -0.004 * chin; d[:, 2] = -0.003 * chin; S["chin_point"] = d
    cheek = np.exp(-(((np.abs(x) - 0.042) / 0.02) ** 2 + ((y + 0.04) / 0.022) ** 2)) * h * ss(0.0, -0.04, z)
    S["cheeks_full"] = N * (0.006 * cheek)[:, None]
    cb = np.exp(-(((np.abs(x) - 0.05) / 0.014) ** 2 + ((y + 0.02) / 0.011) ** 2)) * h
    S["cheekbones"] = N * (0.0045 * cb)[:, None]
    brow = np.exp(-((x / 0.045) ** 2 + ((y - 0.021) / 0.009) ** 2)) * h * fr
    d = zero(); d[:, 2] = -0.0045 * brow; d[:, 1] = -0.0015 * brow; S["brow_ridge"] = d
    nose_c = np.array([0.0, -0.035, -0.105])
    q = np.c_[x, y, z]
    nd = np.linalg.norm((q - nose_c) / np.array([0.02, 0.032, 0.025]), axis=1)
    nose = ss(1.0, 0.45, nd) * h * ss(-0.08, -0.095, z + 0.0)
    nose = ss(1.0, 0.45, nd) * h
    d = (q - nose_c) * 0.22 * nose[:, None]; S["nose_big"] = d
    d = zero(); d[:, 0] = x * 0.45 * nose * ss(-0.025, -0.045, y); S["nose_wide"] = d
    bridge = nose * ss(-0.035, -0.012, y) * ss(0.0, -0.01, y + 0.0)
    d = zero(); d[:, 2] = -0.0045 * bridge; d[:, 1] = -0.0015 * nose * ss(-0.04, -0.05, y); S["nose_hook"] = d
    tip = nose * ss(-0.03, -0.045, y)
    d = zero(); d[:, 1] = 0.0035 * tip; d[:, 2] = -0.0015 * tip; S["nose_up"] = d
    d = zero(); d[:, 2] = 0.005 * nose * fr; d[:, 0] = x * 0.22 * nose; S["nose_flat"] = d
    ear = ss(0.062, 0.074, np.abs(x)) * ss(0.045, 0.0, np.abs(z - 0.012)) * ss(0.055, 0.02, np.abs(y + 0.01)) * h
    ec = np.c_[np.sign(x) * 0.07, np.full(len(x), EYE_Y - 0.01), np.full(len(x), 0.012)]
    d = (V - ec) * 0.25 * ear[:, None]; d[:, 0] += np.sign(x) * 0.003 * ear; S["ears_big"] = d
    # MATURIDADE (22–30): rosto mais anguloso — menos gordura nas bochechas, maçã e mandíbula marcadas,
    # nariz um pouco maior, arco das sobrancelhas
    d = (-0.6 * S["cheeks_full"] + 0.7 * S["cheekbones"] + 0.5 * S["jaw_wide"] + 0.35 * S["nose_big"]
         + 0.5 * S["brow_ridge"] - 0.25 * S["chin_point"])
    S["mature"] = d
    # VETERANO (35+): bochechas/papada caídas, lábios mais finos, pálpebra mais pesada
    jowl = np.exp(-(((np.abs(x) - 0.04) / 0.018) ** 2 + ((y + 0.085) / 0.02) ** 2)) * h
    sag = np.exp(-(((np.abs(x) - 0.038) / 0.02) ** 2 + ((y + 0.05) / 0.025) ** 2)) * h
    lid = np.exp(-(((np.abs(x) - 0.032) / 0.012) ** 2 + ((y - 0.009) / 0.004) ** 2)) * h * fr
    d = zero(); d[:, 1] = -0.004 * sag - 0.003 * jowl - 0.0012 * lid; d += N * (0.003 * jowl)[:, None]
    S["aged"] = d
    return S


# ------------------------------------------------------------------------------------------------ LODs

def split_by_wedge(Vw, Fw, wuv):
    """Wedge UV (nf*3, 2) -> vértices divididos nas costuras. Devolve (vmap, Fs, UV)."""
    key = np.c_[Fw.reshape(-1), np.round(wuv * 2 ** 20).astype(np.int64)]
    u, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    vmap = u[:, 0].astype(np.int64)
    UV = wuv[first]
    return vmap, inv.reshape(-1, 3).astype(np.int64), UV


def decimate_tex(Vw, Fw, vmap, Fs, UV, target):
    """Decimação do LOD0 preservando as costuras de UV (via OBJ com textura, que o pymeshlab exige)."""
    import pymeshlab
    import tempfile
    tmp = tempfile.mkdtemp()
    obj = os.path.join(tmp, "m.obj")
    from PIL import Image
    Image.new("RGB", (4, 4)).save(os.path.join(tmp, "t.png"))
    with open(os.path.join(tmp, "m.mtl"), "w") as fh:
        fh.write("newmtl m\nmap_Kd t.png\n")
    with open(obj, "w") as fh:
        fh.write("mtllib m.mtl\nusemtl m\n")
        fh.write("".join(f"v {a:.7f} {b:.7f} {c:.7f}\n" for a, b, c in Vw))
        fh.write("".join(f"vt {a:.7f} {1 - b:.7f}\n" for a, b in UV))
        fh.write("".join(f"f {a + 1}/{d + 1} {b + 1}/{e + 1} {c + 1}/{g + 1}\n"
                         for (a, b, c), (d, e, g) in zip(Fw, Fs)))
    ms = pymeshlab.MeshSet()
    ms.load_new_mesh(obj)
    ms.meshing_decimation_quadric_edge_collapse_with_texture(targetfacenum=target, qualitythr=0.4,
                                                              preserveboundary=True, optimalplacement=True,
                                                              preservenormal=True, planarquadric=True)
    m = ms.current_mesh()
    V2, F2 = m.vertex_matrix().astype(float), m.face_matrix().astype(np.int64)
    w2 = m.wedge_tex_coord_matrix().copy()
    w2[:, 1] = 1 - w2[:, 1]
    used = np.unique(F2)
    rm = -np.ones(len(V2), np.int64); rm[used] = np.arange(len(used))
    V2 = V2[used]; F2 = rm[F2]
    vm, Fs2, UV2 = split_by_wedge(V2, F2, w2)
    return V2, F2, vm, Fs2, UV2


def bary_transfer(Vsrc, Fsrc, Q, fields):
    m = trimesh.Trimesh(Vsrc, Fsrc, process=False)
    cp, dist, tri = trimesh.proximity.closest_point(m, Q)
    bc = trimesh.triangles.points_to_barycentric(m.triangles[tri], cp)
    bc = np.clip(bc, 0, 1)
    bc /= bc.sum(1, keepdims=True)
    out = []
    for fl in fields:
        a = fl[Fsrc[tri]]
        out.append((a * bc).sum(1) if a.ndim == 2 else (a * bc[:, :, None]).sum(1))
    return out


# ------------------------------------------------------------------------------------------------ máscaras do rosto

def eye_code(P):
    """Código do olho por ponto (posição no high-poly): 0 pele, 0,3 esclera, 0,45–0,85 íris (fibras), 1 pupila.
    E 'lash' (0..1) = linha dos cílios/escurecimento na borda da pálpebra."""
    E = face.E
    code = np.zeros(len(P)); lash = np.zeros(len(P))
    x, y, z = P.T
    frontish = z < -0.06
    for s in (1.0, -1.0):
        ex, ey = E["ex"] * s, E["ey"]
        u = (x - ex) * s
        v = y - ey - 0.05 * u
        w = E["w"]
        t = np.clip(1 - (u / w) ** 2, 0, 1)
        up = E["up"] * t ** 0.6 * (1 - 0.15 * (u / w))
        lo = -E["lo"] * t ** 0.8 * (1 + 0.2 * (u / w))
        # abertura um pouco menor que a geométrica (a pálpebra cobre a borda do globo)
        up_v = up - 0.0016
        lo_v = lo + 0.0004
        opening = np.minimum(np.minimum(up_v - v, v - lo_v), w * 0.93 - np.abs(u))
        inside = (opening > 0) & frontish & (np.abs(u) < w)
        ic = np.array([ex, ey - 0.0003])
        r = np.sqrt((x - ic[0]) ** 2 + (y - ic[1]) ** 2)
        ang = np.arctan2(y - ic[1], x - ic[0])
        R_IRIS, R_PUP = 0.0061, 0.0023
        fib = 0.5 + 0.25 * np.sin(ang * 37 + 3 * np.sin(ang * 5)) + 0.25 * np.sin(ang * 71 + r * 900)
        iris_v = 0.47 + 0.30 * fib * ss(R_PUP, R_IRIS * 0.9, r) * (1 - ss(R_IRIS * 0.8, R_IRIS, r))
        c = np.where(r < R_PUP, 1.0, np.where(r < R_IRIS, iris_v, 0.3))
        code = np.where(inside, c, code)
        # cílios: faixa logo acima da borda superior (mais grossa no canto externo) e fina na inferior
        dup = np.abs(v - up_v - 0.0003)
        lash_u = (dup < 0.0009 + 0.0004 * ss(0.0, w, u)) & (np.abs(u) < w * 0.98) & frontish
        dlo = np.abs(v - lo_v)
        lash_l = (dlo < 0.0005) & (np.abs(u) < w * 0.85) & frontish
        lash = np.maximum(lash, np.maximum(lash_u * 1.0, lash_l * 0.45))
    return code, lash


def lip_mask(P):
    x, y, z = P.T
    my = 1.3915
    ax = np.abs(x)
    # lábio superior com arco do cupido; inferior mais cheio
    bow = 0.0011 * np.exp(-((ax - 0.0055) / 0.004) ** 2) - 0.0008 * np.exp(-(x / 0.0025) ** 2)
    top = my + 0.0068 + bow - 0.0045 * (ax / 0.021) ** 2
    bot = my - 0.0088 + 0.0050 * (ax / 0.019) ** 2
    m = ss(top + 0.0006, top - 0.0006, y) * ss(bot - 0.0006, bot + 0.0006, y) * ss(0.0225, 0.019, ax)
    return m * (z < -0.085)


# ------------------------------------------------------------------------------------------------ main

def build():
    log("high-poly")
    Vh, Fh = hipoly.build()
    J = joints()
    log("LOD0")
    lowpoly.LOD_TRIS[0] = LOD_TRIS[0]
    V0, F0 = lowpoly.build_lod0()
    log(f"  LOD0 soldado: {len(V0)} v, {len(F0)} tri")
    log("UV (xatlas 2048)")
    puv = os.path.join(CACHE, "lod0_uv.npz")
    if os.path.exists(puv):
        d = np.load(puv); vmap0, Fs0, UV0 = d["vmap"], d["fs"], d["uv"]
    else:
        vmap0, Fs0, UV0 = lowpoly.uv_atlas(V0, F0, res=TEX)
        np.savez(puv, vmap=vmap0, fs=Fs0, uv=UV0)
    log(f"  {len(vmap0)} vértices após costuras de UV")
    lods = [(V0, F0, vmap0, Fs0, UV0)]
    for l in (1, 2):
        log(f"LOD{l}: {LOD_TRIS[l]}")
        V2, F2, vm, Fs2, UV2 = decimate_tex(V0, F0, vmap0, Fs0, UV0, LOD_TRIS[l])
        lods.append((V2, F2, vm, Fs2, UV2))
        log(f"  {len(V2)} v, {len(F2)} tri, {len(vm)} após costuras")
    # deformações (sobre o LOD0 soldado; transferidas aos outros LODs)
    N0 = vnormals(V0, F0)
    idx0, w0, prim0 = rig.compute_weights(V0, F0, J)
    is_head0 = (prim0 == rig.IDX["Head"]) | ((prim0 == rig.IDX["Neck"]) & (V0[:, 1] > 1.36))
    is_head0 = is_head0.astype(float)
    d_age, JA = age_adult_field(V0, J)
    reg = rig.laplacian_smooth(bulk_field(V0, N0, prim0), rig.adjacency(len(V0), F0), iters=4)
    shapes0 = {"age_adult": d_age, "bulk": N0 * (0.012 * reg)[:, None], "slim": N0 * (-0.009 * reg)[:, None]}
    shapes0.update(face_shapes(V0, N0, is_head0))
    sk_c, sk_r = fit_skull(Vh)
    log(f"  crânio c={sk_c.round(4)} r={sk_r.round(4)}")
    JY = J
    skull_a_c = sk_c + age_adult_field(sk_c[None], J)[0][0]
    meta_common = {
        "bones": rig.NAMES, "parents": rig.PARENT,
        "joints_young": [JY[rig.SEG[n][0]].tolist() for n in rig.NAMES],
        "joints_adult": [JA[rig.SEG[n][0]].tolist() for n in rig.NAMES],
        "head_top_young": JY["head_top"].tolist(), "head_top_adult": JA["head_top"].tolist(),
        "skull_young": {"center": sk_c.tolist(), "radii": sk_r.tolist()},
        "skull_adult": {"center": skull_a_c.tolist(), "radii": (sk_r * HEAD_ADULT).tolist()},
        "height_young": float(Vh[:, 1].max()), "height_adult": float((V0 + d_age)[:, 1].max()),
        "eye_y": EYE_Y, "texture_size": TEX, "head_scale_adult": HEAD_ADULT,
        "head_scale_pivot_dy": float(1.37 - J["head"][1]),
    }
    for l, (Vw, Fw, vmap, Fs, UV) in enumerate(lods):
        if l == 0:
            sh = shapes0
        else:
            keys = list(shapes0.keys())
            tr = bary_transfer(V0, F0, Vw, [shapes0[k] for k in keys])
            sh = dict(zip(keys, tr))
        export_lod(l, Vw, Fw, vmap, Fs, UV, J, sh, meta_common)
    log("bake")
    bake_textures(Vh, Fh, *lods[0])
    log("pronto")


def base_adjust(V):
    """Ajuste final de proporção do rosto (depois do bake; o normal map é tangent-space): terço inferior 5 mm mais
    curto, rosto 4 % mais largo nas maçãs, crânio 3 % menor (o meshy_a tem cabeça de desenho)."""
    V = V.copy()
    x, y, z = V.T
    head = ss(1.345, 1.375, y)
    fr = ss(-0.01, -0.05, z)
    V[:, 1] += 0.005 * ss(1.44, 1.37, y) * fr * ss(1.335, 1.36, y)
    mid = np.exp(-((y - 1.43) / 0.035) ** 2) * head
    V[:, 0] *= 1 + 0.04 * mid
    top = ss(1.47, 1.53, y)
    c = np.array([0.0, 1.47, 0.005])
    V = V + (c - V) * (0.03 * top)[:, None] * np.array([1.0, 1.0, 1.0])
    return V


def export_lod(lod, Vw, Fw, vmap, Fs, UV, J, shapes, meta_common):
    Vw = base_adjust(Vw)
    Nw = vnormals(Vw, Fw)
    idx, w, prim = rig.compute_weights(Vw, Fw, J)
    arm_t, leg_t, collar, waist = region_fields(Vw, prim, J)
    is_head = ((prim == rig.IDX["Head"]) | ((prim == rig.IDX["Neck"]) & (Vw[:, 1] > 1.36))).astype(float)
    scalp = scalp_field(Vw)
    front = ss(0.0, -0.05, Vw[:, 2]) * is_head
    # campos por vértice soldado -> vértices divididos
    V = Vw[vmap]; F = Fs
    N = Nw[vmap]
    TG = bake.compute_tangents(V, F, UV, N)
    uv2 = np.c_[Vw[:, 0], Vw[:, 1] - EYE_Y][vmap]
    custom1 = Vw[vmap]
    color = np.c_[collar, waist, np.ones(len(Vw)), is_head][vmap]
    custom0 = np.c_[arm_t, leg_t, scalp, front][vmap]
    arrays = {"vertex": V, "normal": N, "tangent": TG, "uv": UV, "uv2": uv2, "custom1": custom1, "color": color,
              "custom0": custom0, "bones": idx[vmap].astype(np.float32), "weights": w[vmap]}
    meta = dict(meta_common)
    meta.update({"lod": lod, "vertex_count": int(len(V)), "triangles": int(len(F)), "shapes": list(shapes.keys())})
    blob, layout, off = [], [], 0
    for k, a in arrays.items():
        a = np.ascontiguousarray(a, np.float32)
        layout.append({"name": k, "offset": off, "count": int(a.size), "cols": int(a.shape[1])})
        blob.append(a.tobytes()); off += a.size * 4
    fi = np.ascontiguousarray(F[:, ::-1], np.int32)   # Godot: ordem horária = frente
    layout.append({"name": "index", "offset": off, "count": int(fi.size), "cols": 3, "int": True})
    blob.append(fi.tobytes()); off += fi.size * 4
    for k, dv in shapes.items():
        Vd = Vw + dv
        Nd = vnormals(Vd, Fw)
        for suffix, a in (("pos", Vd[vmap]), ("nrm", Nd[vmap])):
            a = np.ascontiguousarray(a, np.float32)
            layout.append({"name": f"shape:{k}:{suffix}", "offset": off, "count": int(a.size), "cols": 3})
            blob.append(a.tobytes()); off += a.size * 4
    meta["layout"] = layout
    base = os.path.join(CACHE, f"player_lod{lod}")
    with open(base + ".bin", "wb") as fh:
        fh.write(b"".join(blob))
    with open(base + ".json", "w") as fh:
        json.dump(meta, fh)
    np.savez(base + "_dbg.npz", v=V, f=F, uv=UV, n=N, tg=TG, idx=idx[vmap], w=w[vmap], arm=arm_t[vmap],
             leg=leg_t[vmap], collar=collar[vmap], waist=waist[vmap], scalp=scalp[vmap], head=is_head[vmap])
    log(f"  LOD{lod}: {len(V)} vértices, {len(F)} triângulos, {len(shapes)} blend shapes")


def bake_textures(Vh, Fh, Vw, Fw, vmap, Fs, UV):
    from PIL import Image
    res = TEX
    V = Vw[vmap]
    N = vnormals(Vw, Fw)[vmap]
    TG = bake.compute_tangents(V, Fs, UV, N)
    log("  texels")
    S = bake.texel_samples(V, Fs, UV, N, TG, res)
    log(f"  {len(S['P'])} texels")
    hm, VNh, _ = bake.high_normals(Vh, Fh)
    hit_tri, hit_pos = bake.project_to_high(S, hm)
    Nh = bake.interp_high_normal(hm, VNh, hit_tri, hit_pos, S["N"])
    S["P_hit"] = hit_pos
    # costura do pescoço no high-poly (marching cubes x corpo): usa a normal da low-poly na faixa
    yb = hit_pos[:, 1]
    band = np.clip(1 - np.abs(yb - hipoly.NECK_CUT) / 0.006, 0, 1)[:, None]
    Nh = Nh * (1 - band) + S["N"] * band
    Nh /= np.linalg.norm(Nh, axis=1, keepdims=True)
    nrm = bake.encode_normals(S, Nh)
    log("  AO/cavidade")
    ao, cav = bake.occlusion(S, Nh, hm, rays=20)
    code, lash = eye_code(hit_pos)
    lips = lip_mask(hit_pos)
    mask_valid = np.zeros((res, res), bool)
    mask_valid[S["ys"], S["xs"]] = True
    nimg = bake.to_image(S, nrm, 0.5)
    nimg = bake.blur_masked(nimg, mask_valid, 0.6)
    nimg = bake.dilate(nimg, mask_valid)
    ao_l = np.clip(ao, 0, 1) * (1 - 0.65 * lash)
    mimg = bake.to_image(S, np.c_[ao_l, cav, lips, code], 1.0)
    mimg[..., :3] = bake.blur_masked(mimg[..., :3], mask_valid, 0.8)
    mimg = bake.dilate(mimg, mask_valid)
    os.makedirs(OUT_TEX, exist_ok=True)
    Image.fromarray((np.clip(nimg, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT_TEX, "body_nrm.png"))
    Image.fromarray((np.clip(mimg, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(OUT_TEX, "body_mask.png"))
    np.savez(os.path.join(CACHE, "bake_dbg.npz"), valid=mask_valid)
    log("  texturas gravadas")


if __name__ == "__main__":
    build()
