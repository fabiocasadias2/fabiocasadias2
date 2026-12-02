"""Cabeça: vem do modelo adulto (meshy_b, rosto realista), sem o cabelo esculpido, e é costurada no pescoço do
corpo jovem. A forma "jovem" da cabeça é o rosto do adulto com as proporções do modelo jovem (crânio maior,
rosto mais baixo e largo) via `fit.head_unmap`."""
import numpy as np
import trimesh
from rig import adjacency
from bald import SKULL_ADULT_POSED, smoothstep, to_ellipsoid
import fit

CUT_ADULT_Y = 1.545     # corte do pescoço na cabeça do adulto (posado)
CUT_YOUNG_Y = 1.300     # corte do pescoço no corpo jovem


def hair_weight_adult(V):
    c = SKULL_ADULT_POSED["center"]
    x, y, z = V[:, 0] - c[0], V[:, 1], V[:, 2] - c[2]
    front = smoothstep(-0.03, -0.07, z)
    back = smoothstep(0.028, 0.045, z)
    mid = np.clip(1 - front - back, 0, 1)
    line = 1.712 * front + 1.598 * back + 1.69 * mid
    w = smoothstep(line - 0.006, line + 0.010 + 0.03 * back, y)
    # cabelo que "sobra" para fora do crânio acima da linha dos olhos (franja, mechas atrás da orelha)
    r = SKULL_ADULT_POSED["radii"]
    q = np.linalg.norm((V - c) / r, axis=1)
    outside = smoothstep(0.995, 1.025, q) * smoothstep(1.595, 1.62, y)
    face = (z < -0.055) & (y < 1.69)
    outside[face] = 0
    w = np.maximum(w, outside)
    ear = (np.abs(x) > 0.060) & (y > 1.598) & (y < 1.69) & (z > -0.035) & (z < 0.03)
    w[ear] = 0
    return w


def make_bald_adult(V, F, iters=400):
    V = V.copy()
    w = hair_weight_adult(V)
    m = w > 0
    A = adjacency(len(V), F)
    deg = np.asarray(A.sum(1)).ravel()
    sk = SKULL_ADULT_POSED
    tgt = to_ellipsoid(V, sk)
    # só puxa para dentro/para fora até o elipsoide
    V[m] = V[m] * (1 - w[m, None]) + tgt[m] * w[m, None]
    # região relaxada: cabelo + um anel de vizinhos (desfaz dobras na transição)
    grow = (w > 0.01).astype(float)
    for _ in range(3):
        grow = np.maximum(grow, (A @ grow) / deg > 0)
    m2 = grow > 0
    for it in range(iters):
        avg = (A @ V) / deg[:, None]
        Vn = V.copy()
        lam = 0.6 if it < iters - 40 else 0.3
        Vn[m2] = V[m2] + lam * (avg[m2] - V[m2])
        proj = to_ellipsoid(Vn, sk)
        Vn[m] = Vn[m] * (1 - w[m, None]) + proj[m] * w[m, None]
        # anel externo (w=0) só relaxa de leve, preso à forma original
        ring = m2 & ~m
        Vn[ring] = V[ring] * 0.5 + Vn[ring] * 0.5
        V = Vn
    return V, w


def youthify(Vh):
    """Cabeça adulta (posada) -> cabeça jovem: maior (proporção do modelo jovem), crânio relativamente maior,
    mandíbula/queixo menores e nariz menos projetado."""
    d = Vh - fit.EAR_A
    s = 1.24
    y = d[:, 1]
    eye = 0.03
    ys = np.where(y > eye, eye + (y - eye) * 1.10, eye + (y - eye) * 0.90)
    xs = d[:, 0] * np.where(y < -0.02, 0.97, 1.0)
    zs = d[:, 2]
    nose = (zs < -0.09)
    zs = np.where(nose, -0.09 + (zs + 0.09) * 0.75, zs)
    out = fit.EAR_Y + s * np.c_[xs, ys, zs]
    return out


HEAD_TILT = -0.10


def tilt_head(V):
    P = __import__("rig").ADULT_POSED_J
    c, s = np.cos(HEAD_TILT), np.sin(HEAD_TILT)
    Rx = np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
    return (V - P["head"]) @ Rx.T + P["head"]


def youth_to_adult(Vy):
    """Inverso de `youthify` (cabeça jovem -> cabeça adulta posada)."""
    s = 1.24
    d = (Vy - fit.EAR_Y) / s
    eye = 0.03
    y = np.where(d[:, 1] > eye, eye + (d[:, 1] - eye) / 1.10, eye + (d[:, 1] - eye) / 0.90)
    x = np.where(y < -0.02, d[:, 0] / 0.97, d[:, 0])
    z = np.where(d[:, 2] < -0.09, -0.09 + (d[:, 2] + 0.09) / 0.75, d[:, 2])
    return fit.EAR_A + np.c_[x, y, z]


def taubin(V, F, ref, iters=8, lam=0.5, mu=-0.53):
    """Suavização de Taubin (remove ruído sem encolher). Mais forte nas laterais/nuca que no rosto;
    a borda do pescoço fica fixa para a costura."""
    A = adjacency(len(V), F)
    deg = np.asarray(A.sum(1)).ravel()
    c = SKULL_ADULT_POSED["center"]
    z = ref[:, 2] - c[2]
    face = smoothstep(-0.03, -0.07, z) * smoothstep(1.57, 1.6, ref[:, 1])
    k = (1.0 - 0.65 * face)[:, None]
    loops = boundary_loops(F)
    fixed = np.zeros(len(V), bool)
    for l in loops:
        fixed[l] = True
    V = V.copy()
    for _ in range(iters):
        for f in (lam, mu):
            avg = (A @ V) / deg[:, None]
            Vn = V + f * k * (avg - V)
            Vn[fixed] = V[fixed]
            V = Vn
    return V


def boundary_loops(F):
    e = np.r_[F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]
    key = {}
    for a, b in e:
        k = (min(a, b), max(a, b))
        key[k] = key.get(k, 0) + 1
    # arestas de borda com orientação original
    nxt = {}
    for a, b in e:
        if key[(min(a, b), max(a, b))] == 1:
            nxt[a] = b
    loops = []
    seen = set()
    for s in list(nxt):
        if s in seen:
            continue
        loop = [s]; seen.add(s)
        c = nxt[s]
        while c != s and c in nxt and c not in seen:
            loop.append(c); seen.add(c); c = nxt[c]
        loops.append(loop)
    return loops


def keep_component(V, F, pick):
    m = trimesh.Trimesh(V, F, process=False)
    comps = trimesh.graph.connected_components(m.face_adjacency, min_len=1)
    best = max(comps, key=lambda c: pick(F[c]))
    return F[np.sort(best)]


def bridge(Va, la, Vb, lb, center):
    """Triangula uma faixa entre dois laços (índices globais), ordenando pelo ângulo em torno do eixo Y."""
    def prep(V, l):
        l = np.array(l)
        ang = np.arctan2(V[l, 2] - center[2], V[l, 0] - center[0])
        # garante sentido crescente do ângulo
        d = np.unwrap(ang)
        if d[-1] < d[0]:
            l = l[::-1]; ang = ang[::-1]
        s = np.argmin(np.mod(ang, 2 * np.pi))
        l = np.roll(l, -s)
        a = np.mod(np.arctan2(V[l, 2] - center[2], V[l, 0] - center[0]), 2 * np.pi)
        a = np.maximum.accumulate(np.unwrap(a) - np.unwrap(a)[0] + a[0])
        return list(l), list(a)
    A, aa = prep(Va, la)
    B, ab = prep(Vb, lb)
    A.append(A[0]); aa.append(aa[0] + 2 * np.pi)
    B.append(B[0]); ab.append(ab[0] + 2 * np.pi)
    i = j = 0
    tris = []
    while i < len(A) - 1 or j < len(B) - 1:
        if j >= len(B) - 1 or (i < len(A) - 1 and aa[i + 1] <= ab[j + 1]):
            tris.append([A[i], A[i + 1], B[j]]); i += 1
        else:
            tris.append([A[i], B[j + 1], B[j]]); j += 1
    return np.array(tris)


def assemble(young_V, young_F, adult_rest_V, adult_mesh, R_rest, log=print):
    """Corpo jovem (sem cabeça) + cabeça do adulto (careca). Retorna (Vy, Va, F, is_head)."""
    import common
    # corpo: faces abaixo do corte
    fm = young_V[young_F][:, :, 1].max(1) < CUT_YOUNG_Y
    Fb = young_F[fm]
    Fb = keep_component(young_V, Fb, lambda f: len(f))
    used = np.unique(Fb)
    remap = -np.ones(len(young_V), int); remap[used] = np.arange(len(used))
    Vy_b = young_V[used]; Va_b = adult_rest_V[used]; Fb = remap[Fb]
    # cabeça do adulto: faces acima do corte, componente da cabeça
    av, af = adult_mesh.vertices, adult_mesh.faces
    hm = av[af][:, :, 1].min(1) > CUT_ADULT_Y
    Fh = af[hm]
    Fh = keep_component(av, Fh, lambda f: len(f))
    used = np.unique(Fh)
    remap = -np.ones(len(av), int); remap[used] = np.arange(len(used))
    Vh = av[used]; Fh = remap[Fh]
    Vh, hw = make_bald_adult(Vh, Fh)
    Vh = taubin(Vh, Fh, Vh, iters=25)
    # reduz a cabeça (preservando a borda do pescoço)
    Vh_full = Vh.copy()
    Vh, Fh = decimate_ml(Vh, Fh, 16000, preserve_boundary=True)
    hw = hw_transfer(Vh_full, hw, Vh)
    log(f"  cabeça adulta: {len(Fh)} triângulos")
    # adulto em repouso: cabeça sem rotação, só translação até a junta do adulto em repouso
    P = __import__("rig").ADULT_POSED_J
    # coordenadas do rosto ANTES da correção de inclinação (a pintura usa os marcos medidos)
    face_h = Vh - fit.EAR_A
    # o adulto do arquivo está com o queixo levantado: inclina a cabeça ~6° para baixo em torno da junta
    Vh = tilt_head(Vh)
    Vh_rest = Vh + (R_rest["head"] - P["head"])
    Vh_young = youthify(Vh)
    # costura
    nb = len(Vy_b)
    Vy = np.r_[Vy_b, Vh_young]
    Va = np.r_[Va_b, Vh_rest]
    F = np.r_[Fb, Fh + nb]
    lb = max(boundary_loops(Fb), key=lambda l: np.mean(Vy_b[l, 1]))
    lh = max(boundary_loops(Fh), key=lambda l: -np.mean(Vh[l, 1]))
    lh = [i + nb for i in lh]
    c = Vy[lb].mean(0)
    strip = bridge(Vy, lb, Vy, lh, c)
    F = np.r_[F, strip]
    m = trimesh.Trimesh(Vy, F, process=False)
    trimesh.repair.fix_winding(m)
    trimesh.repair.fix_normals(m)
    F = np.asarray(m.faces)
    log(f"  malha densa: {len(F)} tri, estanque={m.is_watertight}, laços corpo={len(lb)} cabeça={len(lh)}")
    is_head = np.r_[np.zeros(nb, bool), np.ones(len(Vh), bool)]
    hair = np.r_[np.zeros(nb), hw]
    face = np.zeros((len(Vy), 3))
    face[:nb] = np.array([0.0, -0.3, 0.0])
    face[nb:] = face_h
    return Vy, Va, F, is_head, hair, face


def hw_transfer(Vsrc, wsrc, Vdst):
    from scipy.spatial import cKDTree
    t = cKDTree(Vsrc)
    _, i = t.query(Vdst)
    return wsrc[i]


def decimate_ml(V, F, target, preserve_boundary=False, quality=None):
    import pymeshlab
    ms = pymeshlab.MeshSet()
    if quality is not None:
        mm = pymeshlab.Mesh(vertex_matrix=V, face_matrix=F, v_scalar_array=np.asarray(quality, float))
    else:
        mm = pymeshlab.Mesh(vertex_matrix=V, face_matrix=F)
    ms.add_mesh(mm)
    ms.meshing_decimation_quadric_edge_collapse(targetfacenum=int(target), preserveboundary=preserve_boundary,
                                                boundaryweight=3.0, preservenormal=True, preservetopology=True,
                                                optimalplacement=True, qualityweight=quality is not None,
                                                qualitythr=0.4, autoclean=True)
    out = ms.current_mesh()
    return np.asarray(out.vertex_matrix(), float), np.asarray(out.face_matrix(), np.int64)
