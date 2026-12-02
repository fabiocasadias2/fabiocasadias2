"""UV do jogador: cartas por parte do corpo (cabeça frente/trás, tronco frente/trás, braços, mãos, pernas, pés
em metades), planificadas por LSCM (conformes, poucas costuras, costuras nas laterais/atrás) e empacotadas pelo
xatlas num atlas 1024². A cabeça (e o rosto ainda mais) recebe mais texels."""
import numpy as np
import scipy.sparse as sp
from scipy.sparse.csgraph import connected_components
import trimesh

import rig

# densidade relativa de texels (escala linear)
DENSITY = {"head_front": 2.3, "head_back": 1.45, "hand": 1.35, "foot": 1.05, "torso": 1.0, "arm": 1.0, "leg": 0.95}

GROUP = {"Head": "head", "Neck": "head", "Hips": "torso", "Spine": "torso", "Chest": "torso", "ShoulderL": "torso",
         "ShoulderR": "torso", "UpperArmL": "armL", "ForearmL": "armL", "UpperArmR": "armR", "ForearmR": "armR",
         "HandL": "handL", "HandR": "handR", "ThighL": "legL", "ShinL": "legL", "ThighR": "legR", "ShinR": "legR",
         "FootL": "footL", "FootR": "footR"}


def face_labels(V, F, J):
    _, _, prim = rig.compute_weights(V, F, J)
    names = [GROUP[rig.NAMES[i]] for i in prim]
    vg = np.array(names)
    # rótulo da face = maioria dos vértices (empate: o 1º)
    fl = []
    for t in F:
        a, b, c = vg[t]
        fl.append(a if a == b or a == c else (b if b == c else a))
    fl = np.array(fl)
    C = V[F].mean(1)
    out = np.empty(len(F), dtype=object)
    for i, g in enumerate(fl):
        c = C[i]
        if g == "head":
            out[i] = "head_back" if c[2] > 0.035 or (c[1] < 1.40 and c[2] > 0.0) else "head_front"
        elif g == "torso":
            out[i] = "torso_b" if c[2] > J["chest"][2] else "torso_f"
        elif g in ("armL", "armR", "legL", "legR"):
            s = g[-1]
            a, b = (J["shoulder_" + s], J["wrist_" + s]) if g.startswith("arm") else (J["hip_" + s], J["ankle_" + s])
            ab = (b - a) / np.linalg.norm(b - a)
            d = (c - a) - ((c - a) @ ab) * ab
            out[i] = g + ("_f" if d[2] < 0 else "_b")
        elif g in ("handL", "handR"):
            s = g[-1]
            a = J["wrist_" + s]
            out[i] = g + ("_in" if np.sign(c[0]) * (c[0] - a[0]) < 0 else "_out")
        else:  # pés
            s = g[-1]
            a = J["ankle_" + s]
            out[i] = g + ("_in" if np.sign(c[0]) * (c[0] - a[0]) < 0 else "_out")
    return out


def density_of(label):
    for k, v in DENSITY.items():
        if label.startswith(k):
            return v
    for k in ("torso", "arm", "leg", "hand", "foot"):
        if label.startswith(k):
            return DENSITY[k]
    return 1.0


def charts(V, F, labels):
    """Componentes conexas de faces com o mesmo rótulo."""
    n = len(F)
    e = np.r_[np.c_[F[:, 0], F[:, 1]], np.c_[F[:, 1], F[:, 2]], np.c_[F[:, 2], F[:, 0]]]
    fid = np.r_[np.arange(n), np.arange(n), np.arange(n)]
    key = np.sort(e, axis=1)
    order = np.lexsort((key[:, 1], key[:, 0]))
    ks = key[order]; fs = fid[order]
    same = np.all(ks[1:] == ks[:-1], axis=1)
    a, b = fs[:-1][same], fs[1:][same]
    keep = labels[a] == labels[b]
    A = sp.coo_matrix((np.ones(keep.sum()), (a[keep], b[keep])), shape=(n, n))
    _, comp = connected_components(A, directed=False)
    return comp


def lscm(v, f, pin):
    """LSCM (mínimos quadrados conformes) com 2 vértices fixos. v (n,3), f (m,3)."""
    import scipy.sparse.linalg as sla
    n = len(v)
    p0, p1, p2 = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    e1 = p1 - p0
    e2 = p2 - p0
    nrm = np.cross(e1, e2)
    A2 = np.linalg.norm(nrm, axis=1) + 1e-20
    ex = e1 / (np.linalg.norm(e1, axis=1, keepdims=True) + 1e-20)
    ey = np.cross(nrm / A2[:, None], ex)
    # coordenadas locais 2D
    x = np.c_[np.zeros(len(f)), (e1 * ex).sum(1), (e2 * ex).sum(1)]
    y = np.c_[np.zeros(len(f)), (e1 * ey).sum(1), (e2 * ey).sum(1)]
    # gradiente linear: dfdx = sum_j (y_{j+1}-y_{j+2}) f_j / A2 ; dfdy = sum_j (x_{j+2}-x_{j+1}) f_j / A2
    gx = np.c_[y[:, 1] - y[:, 2], y[:, 2] - y[:, 0], y[:, 0] - y[:, 1]] / A2[:, None]
    gy = np.c_[x[:, 2] - x[:, 1], x[:, 0] - x[:, 2], x[:, 1] - x[:, 0]] / A2[:, None]
    w = np.sqrt(A2 / 2)
    m = len(f)
    rows, cols, vals = [], [], []
    # du/dx - dv/dy = 0 ; du/dy + dv/dx = 0
    for k in range(3):
        rows += [np.arange(m), np.arange(m), m + np.arange(m), m + np.arange(m)]
        cols += [f[:, k], n + f[:, k], f[:, k], n + f[:, k]]
        vals += [w * gx[:, k], -w * gy[:, k], w * gy[:, k], w * gx[:, k]]
    M = sp.coo_matrix((np.concatenate(vals), (np.concatenate(rows), np.concatenate(cols))), shape=(2 * m, 2 * n)).tocsc()
    fixed = np.array([pin[0], pin[1], n + pin[0], n + pin[1]])
    fv = np.array([0.0, 1.0, 0.0, 0.0]) * np.linalg.norm(v[pin[1]] - v[pin[0]])
    free = np.setdiff1d(np.arange(2 * n), fixed)
    Mf = M[:, free]
    rhs = -M[:, fixed] @ fv
    sol = sla.spsolve((Mf.T @ Mf).tocsc(), Mf.T @ rhs)
    out = np.zeros(2 * n)
    out[fixed] = fv
    out[free] = sol
    return np.c_[out[:n], out[n:]]


def lscm_chart(V, F):
    import igl
    used = np.unique(F)
    remap = -np.ones(len(V), int); remap[used] = np.arange(len(used))
    v = V[used]; f = remap[F]
    try:
        bl = np.asarray(igl.boundary_loop(f))
    except Exception:
        bl = np.array([], int)
    if len(bl) < 3:
        return None, used
    P = v[bl]
    i = int(np.argmax(np.linalg.norm(P - P[0], axis=1)))
    j = int(np.argmax(np.linalg.norm(P - P[i], axis=1)))
    try:
        uv = lscm(v, f, (bl[i], bl[j]))
    except Exception:
        return None, used
    if not np.all(np.isfinite(uv)):
        return None, used
    t = uv[f]
    ar = ((t[:, 1, 0] - t[:, 0, 0]) * (t[:, 2, 1] - t[:, 0, 1]) - (t[:, 2, 0] - t[:, 0, 0]) * (t[:, 1, 1] - t[:, 0, 1]))
    if ar.sum() < 0:
        uv[:, 0] *= -1
    return uv, used


def clean_labels(F, labels, comp_fn, min_faces=40, iters=6):
    """Filtro de maioria nos rótulos + funde cartas pequenas na vizinha."""
    n = len(F)
    e = np.r_[np.c_[F[:, 0], F[:, 1]], np.c_[F[:, 1], F[:, 2]], np.c_[F[:, 2], F[:, 0]]]
    fid = np.r_[np.arange(n), np.arange(n), np.arange(n)]
    key = np.sort(e, axis=1)
    order = np.lexsort((key[:, 1], key[:, 0]))
    ks = key[order]; fs = fid[order]
    same = np.all(ks[1:] == ks[:-1], axis=1)
    a, b = fs[:-1][same], fs[1:][same]
    nb = [[] for _ in range(n)]
    for i, j in zip(a, b):
        nb[i].append(j); nb[j].append(i)
    lab = labels.copy()
    for _ in range(iters):
        new = lab.copy()
        for i in range(n):
            ls = [lab[j] for j in nb[i]]
            for l in set(ls):
                if ls.count(l) >= 2 and l != lab[i]:
                    new[i] = l
        lab = new
    for _ in range(4):
        comp = comp_fn(lab)
        u, c = np.unique(comp, return_counts=True)
        small = set(u[c < min_faces])
        if not small:
            break
        for i in range(n):
            if comp[i] in small:
                for j in nb[i]:
                    if comp[j] not in small:
                        lab[i] = lab[j]
                        break
    return lab


def build_atlas(V, F, J, res=1024, padding=8):
    """Devolve (vmap, Fs, UV, labels_por_face): vértices divididos nas costuras."""
    import xatlas
    labels = face_labels(V, F, J)
    labels = clean_labels(F, labels, lambda l: charts(V, F, l))
    comp = charts(V, F, labels)
    split_v, split_uv, Fs = [], [], np.zeros_like(F)
    base = 0
    for c in np.unique(comp):
        fidx = np.flatnonzero(comp == c)
        uv, used = lscm_chart(V, F[fidx])
        sub = F[fidx]
        remap = -np.ones(len(V), int); remap[used] = np.arange(len(used))
        if uv is None:  # carta fechada/degenerada: projeção planar simples
            P = V[used]
            uv = P[:, [0, 1]] - P[:, [0, 1]].min(0)
        a3 = trimesh.Trimesh(V, sub, process=False).area
        t = uv[remap[sub]]
        a2 = np.abs((t[:, 1, 0] - t[:, 0, 0]) * (t[:, 2, 1] - t[:, 0, 1]) - (t[:, 2, 0] - t[:, 0, 0]) * (t[:, 1, 1] - t[:, 0, 1])).sum() / 2
        k = density_of(labels[fidx[0]]) * np.sqrt(a3 / max(a2, 1e-12))
        uv = (uv - uv.min(0)) * k
        split_v.append(used); split_uv.append(uv)
        Fs[fidx] = remap[sub] + base
        base += len(used)
    vmap = np.concatenate(split_v)
    UV = np.concatenate(split_uv)
    atlas = xatlas.Atlas()
    atlas.add_mesh(V[vmap].astype(np.float32), Fs.astype(np.uint32), uvs=UV.astype(np.float32))
    co = xatlas.ChartOptions()
    co.use_input_mesh_uvs = True
    po = xatlas.PackOptions()
    po.resolution = res
    po.padding = padding
    po.bilinear = True
    po.rotate_charts = True
    atlas.generate(co, po)
    vm2, F2, uv2 = atlas[0]
    return vmap[vm2.astype(np.int64)], F2.astype(np.int64), uv2.astype(np.float64), labels
