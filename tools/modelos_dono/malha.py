"""Carregar, normalizar e decimar a malha do dono (Agente 3F)."""
import numpy as np
import trimesh
import pymeshlab


def carregar(path):
    """GLB/glTF/OBJ/FBX(?) → (vértices, faces) com as transformações da cena aplicadas, tudo numa malha só."""
    sc = trimesh.load(path, force="scene", process=False)
    parts = []
    for name in sc.graph.nodes_geometry:
        T, gname = sc.graph[name]
        g = sc.geometry[gname]
        if not isinstance(g, trimesh.Trimesh) or len(g.faces) == 0:
            continue
        gg = g.copy()
        gg.apply_transform(T)
        parts.append(gg)
    m = trimesh.util.concatenate(parts) if len(parts) > 1 else parts[0]
    info = {"vertices": int(len(m.vertices)), "triangulos": int(len(m.faces)),
            "tem_cor": bool(m.visual.kind == "vertex"), "tem_uv": bool(getattr(m.visual, "uv", None) is not None)}
    # textura de cor (Meshy exportado "com textura"): UV por vértice + imagem baseColor de um material só
    uv = getattr(m.visual, "uv", None)
    mat = getattr(m.visual, "material", None)
    img = None
    if mat is not None:
        img = getattr(mat, "baseColorTexture", None) or getattr(mat, "image", None)
    if uv is not None and img is not None and len(uv) == len(m.vertices):
        info["uv"] = np.asarray(uv, dtype=np.float64)
        info["textura"] = np.asarray(img.convert("RGB"))
        info["tem_textura"] = True
    return np.asarray(m.vertices, dtype=np.float64), np.asarray(m.faces, dtype=np.int64), info


def normalizar(v, altura=1.80, rotacao_y=None):
    """Y para cima (glTF), frente −Z, pés em y = 0, quadril em x = z = 0, altura total = `altura`.
    A frente é descoberta pelos pés (a ponta da chuteira avança mais que o calcanhar).
    Devolve (v_novo, info)."""
    v = v.copy()
    v[:, 1] -= v[:, 1].min()
    H0 = v[:, 1].max()
    c = (v.min(0) + v.max(0)) / 2
    v[:, 0] -= c[0]
    v[:, 2] -= c[2]
    info = {"altura_original": float(H0)}
    if rotacao_y is None:
        low = v[v[:, 1] < 0.045 * H0]
        shin = v[(v[:, 1] > 0.16 * H0) & (v[:, 1] < 0.22 * H0)]
        d = np.zeros(2)
        for side in (-1, 1):
            f = low[side * low[:, 0] > 0]
            s = shin[side * shin[:, 0] > 0]
            if len(f) == 0 or len(s) == 0:
                continue
            o = f[:, [0, 2]] - s[:, [0, 2]].mean(0)
            # extremos: o ponto mais afastado define a ponta do pé
            far = o[np.argsort(-np.linalg.norm(o, axis=1))[: max(10, len(o) // 50)]].mean(0)
            d += far
        ang = np.degrees(np.arctan2(d[0], -d[1]))   # 0 = já olha para −Z
        rot = float(round(ang / 90.0) * 90.0)
        if rot == -180.0:
            rot = 180.0
    else:
        rot = float(rotacao_y)
    info["frente_no_arquivo"] = {0: "−Z", 180: "+Z", 90: "+X", -90: "−X"}.get(int(rot), "?")
    info["rotacao_y"] = float(rot)
    if rot != 0:
        a = np.radians(rot)
        R = np.array([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]])
        v = v @ R.T
    s = altura / H0
    v *= s
    info["escala"] = float(s)
    # centro: x pelas pernas (simetria), z pela seção do quadril
    H = v[:, 1].max()
    legs = v[(v[:, 1] > 0.25 * H) & (v[:, 1] < 0.35 * H)]
    xl = legs[legs[:, 0] < 0][:, 0].mean()
    xr = legs[legs[:, 0] > 0][:, 0].mean()
    v[:, 0] -= 0.5 * (xl + xr)
    hip = v[(v[:, 1] > 0.53 * H) & (v[:, 1] < 0.56 * H) & (np.abs(v[:, 0]) < 0.12 * H)]
    v[:, 2] -= 0.5 * (hip[:, 2].min() + hip[:, 2].max())
    return v, info


def decimar(v, f, alvo, peso=None, preservar_normal=True):
    """Quádrico (pymeshlab) com peso por vértice (qualidade alta = preserva: rosto, mãos, pés)."""
    ms = pymeshlab.MeshSet()
    if peso is not None:
        m = pymeshlab.Mesh(vertex_matrix=v, face_matrix=f.astype(np.int32), v_scalar_array=peso.astype(np.float64))
    else:
        m = pymeshlab.Mesh(vertex_matrix=v, face_matrix=f.astype(np.int32))
    ms.add_mesh(m)
    ms.meshing_remove_duplicate_vertices()
    ms.meshing_decimation_quadric_edge_collapse(targetfacenum=int(alvo), qualitythr=0.5, preservenormal=preservar_normal,
                                                preservetopology=True, optimalplacement=True, planarquadric=True,
                                                planarweight=0.002, qualityweight=peso is not None, autoclean=True)
    ms.meshing_remove_unreferenced_vertices()
    out = ms.current_mesh()
    return out.vertex_matrix().copy(), out.face_matrix().astype(np.int64).copy()


def decimar_com_uv(v, f, wuv, alvo):
    """Decimação que respeita as costuras de UV (coordenadas por canto de triângulo, `wuv` = F×3×2).
    O filtro do MeshLab exige uma textura associada: passa por um OBJ temporário com material."""
    import tempfile
    import os
    from PIL import Image
    with tempfile.TemporaryDirectory() as td:
        Image.new("RGB", (4, 4)).save(os.path.join(td, "t.png"))
        with open(os.path.join(td, "m.mtl"), "w") as fh:
            fh.write("newmtl m\nmap_Kd t.png\n")
        wu = wuv.reshape(-1, 2)
        lines = ["mtllib m.mtl"]
        lines += ["v %.7f %.7f %.7f" % tuple(p) for p in v]
        lines += ["vt %.7f %.7f" % (u[0], 1.0 - u[1]) for u in wu]
        lines.append("usemtl m")
        for i, tri in enumerate(f):
            lines.append("f %d/%d %d/%d %d/%d" % (tri[0] + 1, 3 * i + 1, tri[1] + 1, 3 * i + 2, tri[2] + 1, 3 * i + 3))
        with open(os.path.join(td, "m.obj"), "w") as fh:
            fh.write("\n".join(lines) + "\n")
        ms = pymeshlab.MeshSet()
        ms.load_new_mesh(os.path.join(td, "m.obj"))
        ms.meshing_decimation_quadric_edge_collapse_with_texture(targetfacenum=int(alvo), qualitythr=0.5,
                                                                 extratcoordw=1.0, preservenormal=True,
                                                                 optimalplacement=True, planarquadric=True)
        ms.meshing_remove_unreferenced_vertices()
        out = ms.current_mesh()
        w = out.wedge_tex_coord_matrix().reshape(-1, 3, 2).copy()
        w[..., 1] = 1.0 - w[..., 1]
        return out.vertex_matrix().copy(), out.face_matrix().astype(np.int64).copy(), w


def normais_suaves(v, f):
    """Normais por vértice ponderadas por ângulo (suaves)."""
    m = trimesh.Trimesh(v, f, process=False)
    return np.asarray(m.vertex_normals, dtype=np.float64)


def curvar_dedos(v, rig, graus=38.0, log=print):
    """Mão "de boneco" (dedos esticados da pose T) → mão relaxada: dobra os dedos em arco na direção da palma a
    partir da linha dos nós (≈ 42 % do comprimento da mão). Só a pose de repouso muda; a forma dos dedos fica."""
    v = v.copy()
    k = rig["H"] / 1.8
    import esqueleto as E
    for side in (-1, 1):
        a = rig["arms"][side]
        ax = a["axis"] / np.linalg.norm(a["axis"])
        W = rig["joints"][E.IDX["HandR" if side > 0 else "HandL"]]
        tip = a["tip"]
        L = float((tip - W) @ ax)
        if L < 0.08 * k:
            continue
        n = np.array([0.0, -1.0, 0.0])            # palma para baixo na pose T
        n = n - ax * (n @ ax)
        n /= np.linalg.norm(n)
        t = (v - W) @ ax
        radial = np.linalg.norm((v - W) - np.outer(t, ax), axis=1)
        tk = 0.42 * L
        sel = (t > tk) & (radial < 0.07 * k)
        if not sel.any():
            continue
        u = np.cross(ax, n)
        K = W + ax * tk
        s_ = np.clip((t[sel] - tk) / (L - tk), 0, 1)
        th = np.radians(graus) * s_ ** 1.2
        p = v[sel] - K
        c, sn = np.cos(th)[:, None], np.sin(th)[:, None]
        # Rodrigues em volta de u
        v[sel] = K + p * c + np.cross(u, p) * sn + np.outer(p @ u, u) * (1 - c)
        log("  mão %s: dedos curvados %.0f° (%d vértices)" % ("D" if side > 0 else "E", graus, int(sel.sum())))
    return v
