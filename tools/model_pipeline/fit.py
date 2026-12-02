"""Ajuste da topologia jovem (meshy_a) sobre a superfície do adulto (meshy_b).

Ideia: cada osso tem um mapeamento de PROPORÇÃO (jovem em repouso -> adulto em repouso, comprimentos de osso
do adulto, direções do jovem) e um de POSE (adulto em repouso -> adulto posado como no arquivo, braços ao lado do
corpo). Os dois são misturados com os pesos de skinning (LBS), os vértices são projetados na superfície real do
adulto, e a pose é desfeita invertendo a matriz LBS de cada vértice. A perna direita do adulto (sobre a bola) é
descartada e substituída pelo espelho da esquerda; o resto também é simetrizado."""
import numpy as np
import trimesh
from scipy.spatial import cKDTree
import rig
from rig import NAMES, PARENT, SEG, IDX
from bald import SKULL_YOUNG, SKULL_ADULT_POSED, to_ellipsoid

# Centros das orelhas (referência do mapeamento da cabeça) e marcos verticais/profundidade relativos a ele.
EAR_Y = np.array([0.0, 1.44, 0.017])
EAR_A = np.array([-0.02, 1.645, 0.122])
# y: queixo, boca, nariz, olhos, topo do crânio  (jovem -> adulto), relativo à orelha
HY_Y = np.array([-0.22, -0.095, -0.05, -0.025, 0.015, 0.17, 0.30])
HY_A = np.array([-0.21, -0.075, -0.04, 0.0, 0.03, 0.125, 0.22])
# z (frente negativa): ponta do nariz, sobrancelha, orelha, nuca
HZ_Y = np.array([-0.30, -0.137, -0.10, 0.0, 0.128, 0.30])
HZ_A = np.array([-0.30, -0.138, -0.085, 0.0, 0.100, 0.24])
HX = 0.66   # largura

# Razões de "grossura" perpendicular ao osso (adulto / jovem): (eixo X-ish, eixo Z-ish)
GIRTH = {"Hips": (1.04, 1.05), "Spine": (1.10, 1.06), "Chest": (1.17, 1.08), "Neck": (0.85, 0.85),
         "Shoulder": (1.0, 1.0), "UpperArm": (0.78, 0.78), "Forearm": (0.8, 0.8), "Hand": (0.85, 0.85),
         "Thigh": (1.0, 1.0), "Shin": (0.85, 0.85), "Foot": (0.9, 0.9)}


def girth(name):
    for k, g in GIRTH.items():
        if name.startswith(k):
            return g
    return (1.0, 1.0)


def head_map(X):
    """Jovem (absoluto) -> adulto POSADO (absoluto), só para a região da cabeça."""
    d = X - EAR_Y
    y = np.interp(d[:, 1], HY_Y, HY_A)
    z = np.interp(d[:, 2], HZ_Y, HZ_A)
    x = d[:, 0] * HX
    return EAR_A + np.c_[x, y, z]


def head_unmap(Y):
    d = Y - EAR_A
    y = np.interp(d[:, 1], HY_A, HY_Y)
    z = np.interp(d[:, 2], HZ_A, HZ_Y)
    x = d[:, 0] / HX
    return EAR_Y + np.c_[x, y, z]


def rot_between(a, b):
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b)
    v = np.cross(a, b); c = a @ b
    if np.linalg.norm(v) < 1e-9:
        return np.eye(3)
    vx = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + vx + vx @ vx * (1 / (1 + c))


def adult_rest_joints():
    """Marcos do adulto em REPOUSO: direções do jovem (pose A), comprimentos do adulto.
    Perna direita = espelho da esquerda; braços simétricos."""
    Y, P = rig.YOUNG_J, rig.ADULT_POSED_J
    R = {}
    R["hips"] = np.array([0.0, P["hips"][1], Y["hips"][2]])
    order = [("hips", "spine"), ("spine", "chest"), ("chest", "neck"), ("neck", "head"), ("head", "head_top"),
             ("chest", "clav_L"), ("clav_L", "shoulder_L"), ("shoulder_L", "elbow_L"), ("elbow_L", "wrist_L"),
             ("wrist_L", "hand_tip_L"), ("hips", "hip_L"), ("hip_L", "knee_L"), ("knee_L", "ankle_L"),
             ("ankle_L", "toe_L")]
    for a, b in order:
        dy = Y[b] - Y[a]
        lp = np.linalg.norm(P[b] - P[a])
        R[b] = R[a] + dy / np.linalg.norm(dy) * lp
    # cabeça: x centrado
    for k in ("neck", "head", "head_top", "spine", "chest"):
        R[k][0] = 0.0
    # pés no chão: desloca tudo para o tornozelo ficar à altura do adulto
    shift = P["ankle_L"][1] - R["ankle_L"][1]
    for k in R:
        R[k] = R[k] + np.array([0, shift, 0])
    for k in list(R):
        if k.endswith("_L"):
            v = R[k].copy(); v[0] = -v[0]
            R[k[:-2] + "_R"] = v
    return R


def bone_maps(R):
    """Para cada osso: função proporção (jovem->adulto repouso) e matriz de pose 4x4 (adulto repouso->posado)."""
    Y, P = rig.YOUNG_J, rig.ADULT_POSED_J
    prop = []
    pose = np.zeros((len(NAMES), 4, 4))
    for i, n in enumerate(NAMES):
        a, b = SEG[n]
        ua = Y[b] - Y[a]; la = np.linalg.norm(ua); ua = ua / la
        lr = np.linalg.norm(R[b] - R[a])
        g1, g2 = girth(n)
        v1 = np.array([1.0, 0, 0]) - ua * ua[0]
        if np.linalg.norm(v1) < 0.3:
            v1 = np.array([0, 0, 1.0]) - ua * ua[2]
        v1 /= np.linalg.norm(v1)
        v2 = np.cross(ua, v1)
        U = np.c_[ua, v1, v2]
        S = U @ np.diag([lr / la, g1, g2]) @ U.T
        if n == "Head":
            ear_rest = R["head"] + (EAR_A - P["head"])
            prop.append(lambda X, e=ear_rest: head_map(X) - EAR_A + e)
        else:
            prop.append(lambda X, S=S, ya=Y[a], ra=R[a]: ra + (X - ya) @ S.T)
        # pose: gira a direção de repouso para a direção posada, em torno da junta
        if n in ("Head", "Neck"):
            Rm = np.eye(3)
        else:
            Rm = rot_between(R[b] - R[a], P[b] - P[a])
        M = np.eye(4); M[:3, :3] = Rm; M[:3, 3] = P[a] - Rm @ R[a]
        pose[i] = M
    return prop, pose


def sample_adult(adult_mesh, n=600000):
    """Amostra a superfície do adulto (sem a bola) com normais."""
    pts, fi = trimesh.sample.sample_surface_even(adult_mesh, n, seed=7)
    nrm = adult_mesh.face_normals[fi]
    ball_c = np.array([0.235, 0.105, -0.13]); ball_r = 0.118
    keep = np.linalg.norm(pts - ball_c, axis=1) > ball_r
    return pts[keep], nrm[keep]


def project(X, N, pts, nrm, tree, max_d):
    d, ii = tree.query(X, k=16)
    out = X.copy()
    ok = np.zeros(len(X), bool)
    for k in range(16):
        cand = ii[:, k]
        good = (~ok) & ((nrm[cand] * N).sum(1) > 0.25) & (d[:, k] < max_d)
        # projeta no plano tangente da amostra (mais preciso que o ponto amostrado)
        p = pts[cand[good]]; nn = nrm[cand[good]]
        x = X[good]
        out[good] = x - ((x - p) * nn).sum(1)[:, None] * nn
        ok |= good
    return out, ok


def mirror_field(V, F, field, sign_x=True):
    """Valor do campo no ponto espelhado (x -> -x), interpolado na malha."""
    m = trimesh.Trimesh(V, F, process=False)
    Q = V * np.array([-1, 1, 1])
    cp, dist, tri = trimesh.proximity.closest_point(m, Q)
    bc = trimesh.triangles.points_to_barycentric(m.triangles[tri], cp)
    vals = (field[F[tri]] * bc[:, :, None]).sum(1)
    if sign_x:
        vals[:, 0] *= -1
    return vals


def fit_adult(V, F, N, idx, w, hair_w, adult_mesh, log=print):
    """V: jovem em repouso (careca). Retorna posições do adulto em repouso (mesma topologia)."""
    R = adult_rest_joints()
    prop, pose = bone_maps(R)
    nb = len(NAMES)
    # proporções misturadas por LBS (em posições) e depois pose (em matrizes)
    Xr = np.zeros_like(V)
    for k in range(4):
        for b in range(nb):
            m = idx[:, k] == b
            if m.any():
                Xr[m] += w[m, k, None] * prop[b](V[m])
    M = rig.blend_matrices(idx, w, pose)
    Xp = rig.apply(M, Xr)
    Np = np.einsum("nij,nj->ni", M[:, :3, :3], N)
    Np /= np.linalg.norm(Np, axis=1, keepdims=True) + 1e-9
    pts, nrm = sample_adult(adult_mesh)
    tree = cKDTree(pts)
    head_infl = np.zeros(len(V))
    for k in range(4):
        head_infl += np.where(idx[:, k] == IDX["Head"], w[:, k], 0)
    maxd = np.where(head_infl > 0.5, 0.035, 0.06)
    A = rig.adjacency(len(V), F)
    deg = np.asarray(A.sum(1)).ravel()
    q = (V - SKULL_YOUNG["center"]) / SKULL_YOUNG["radii"]
    q /= np.linalg.norm(q, axis=1, keepdims=True) + 1e-9
    scalp_adult = SKULL_ADULT_POSED["center"] + q * SKULL_ADULT_POSED["radii"]
    head = np.clip((head_infl - 0.2) / 0.5, 0, 1)
    # rosto do jovem é estilizado (sulcos): alisa bastante a cabeça antes de "embrulhar" no rosto do adulto
    Y = Xp.copy()
    for _ in range(40):
        avg = (A @ Y) / deg[:, None]
        Y = Y + 0.6 * head[:, None] * (avg - Y)
    Y = Y * (1 - hair_w[:, None]) + scalp_adult * hair_w[:, None]
    # shrinkwrap iterativo: projeta na superfície do adulto e relaxa (cabeça relaxa mais)
    for it in range(8):
        Nc = trimesh.Trimesh(Y, F, process=False).vertex_normals
        P2, ok = project(Y, Nc, pts, nrm, tree, maxd * (1.5 if it < 3 else 1.0))
        Y = np.where(ok[:, None], P2, Y)
        Y = Y * (1 - hair_w[:, None]) + scalp_adult * hair_w[:, None]
        if it < 7:
            avg = (A @ Y) / deg[:, None]
            lam = (0.15 + 0.35 * head)[:, None]
            Y = Y + lam * (avg - Y)
    log(f"  projetados {ok.mean() * 100:.1f}% dos vértices")
    D = Y - Xp
    D = rig.laplacian_smooth(D, A, iters=1, lam=0.5)
    Y = Xp + D
    # desfaz a pose
    Minv = np.linalg.inv(M)
    Yr = rig.apply(Minv, Y)
    # perna direita = espelho da esquerda; resto simetrizado
    delta = Yr - V
    dm = mirror_field(V, F, delta)
    right_leg = np.zeros(len(V))
    for k in range(4):
        for n in ("ThighR", "ShinR", "FootR"):
            right_leg += np.where(idx[:, k] == IDX[n], w[:, k], 0)
    right_leg = np.clip(right_leg * 1.5, 0, 1)
    # na região da perna direita usa o espelho; no resto, média dos dois lados
    sym = 0.5 * (delta + dm)
    left_leg = mirror_field(V, F, right_leg[:, None], sign_x=False)[:, 0]
    final = np.where(right_leg[:, None] > 0, dm * right_leg[:, None] + sym * (1 - right_leg[:, None]), sym)
    final = np.where(left_leg[:, None] > 0, delta * left_leg[:, None] + final * (1 - left_leg[:, None]), final)
    return V + final, R, {"posed": Xp, "projected": Y}
