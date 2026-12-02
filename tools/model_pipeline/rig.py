"""Esqueleto (nomes do contrato), marcos medidos nas renderizações e pesos de skinning automáticos."""
import numpy as np

# Ordem dos ossos = índice no Skeleton3D do Godot. Pai -1 = raiz.
BONES = [
    ("Hips", -1), ("Spine", 0), ("Chest", 1), ("Neck", 2), ("Head", 3),
    ("ShoulderL", 2), ("UpperArmL", 5), ("ForearmL", 6), ("HandL", 7),
    ("ShoulderR", 2), ("UpperArmR", 9), ("ForearmR", 10), ("HandR", 11),
    ("ThighL", 0), ("ShinL", 13), ("FootL", 14),
    ("ThighR", 0), ("ShinR", 16), ("FootR", 17),
]
NAMES = [b[0] for b in BONES]
PARENT = [b[1] for b in BONES]
IDX = {n: i for i, n in enumerate(NAMES)}

# Raio aproximado de cada segmento (para a distância "à superfície" na atribuição de pesos).
RADIUS = {"Hips": 0.12, "Spine": 0.12, "Chest": 0.13, "Neck": 0.05, "Head": 0.10,
          "Shoulder": 0.05, "UpperArm": 0.045, "Forearm": 0.035, "Hand": 0.03,
          "Thigh": 0.075, "Shin": 0.05, "Foot": 0.045}


def radius(name):
    for k, r in RADIUS.items():
        if name.startswith(k):
            return r
    return 0.05


def _sym(d):
    """Completa marcos *_R a partir dos *_L (espelho em X). Lado esquerdo do personagem = -X."""
    out = dict(d)
    for k, v in d.items():
        if k.endswith("_L") and k[:-2] + "_R" not in d:
            out[k[:-2] + "_R"] = np.array([-v[0], v[1], v[2]])
    return {k: np.asarray(v, float) for k, v in out.items()}


# Marcos (metros) medidos nas vistas frente/lado das malhas normalizadas (frente = -Z, direita = +X).
# Jovem (meshy_a, 1,68 m, pose A):
YOUNG_J = _sym({
    "hips": (0, 0.86, 0.035), "spine": (0, 0.98, 0.035), "chest": (0, 1.13, 0.035), "neck": (0, 1.30, 0.03),
    "head": (0, 1.37, 0.02), "head_top": (0, 1.585, 0.01),
    "clav_L": (-0.03, 1.27, 0.035), "shoulder_L": (-0.185, 1.225, 0.05), "elbow_L": (-0.30, 0.985, 0.05),
    "wrist_L": (-0.385, 0.80, -0.0), "hand_tip_L": (-0.43, 0.665, -0.03),
    "hip_L": (-0.095, 0.79, 0.035), "knee_L": (-0.157, 0.48, 0.045), "ankle_L": (-0.18, 0.105, 0.065),
    "toe_L": (-0.20, 0.03, -0.11),
})
# Adulto (meshy_b, 1,80 m, POSADO: pé direito sobre a bola, braços ao lado do corpo). Só a perna
# esquerda (apoio) é usada para as pernas; a direita é espelhada depois.
ADULT_POSED_J = _sym({
    "hips": (0, 0.98, 0.11), "spine": (0, 1.10, 0.11), "chest": (0, 1.28, 0.11), "neck": (0, 1.50, 0.12),
    "head": (-0.01, 1.565, 0.12), "head_top": (-0.015, 1.77, 0.11),
    "clav_L": (-0.03, 1.46, 0.12), "shoulder_L": (-0.20, 1.43, 0.14), "elbow_L": (-0.225, 1.17, 0.17),
    "wrist_L": (-0.235, 0.935, 0.09), "hand_tip_L": (-0.23, 0.80, 0.08),
    "hip_L": (-0.09, 0.92, 0.10), "knee_L": (-0.105, 0.52, 0.13), "ankle_L": (-0.11, 0.10, 0.185),
    "toe_L": (-0.115, 0.03, 0.0),
})

# Segmentos de cada osso: (marco da cabeça, marco da ponta)
SEG = {
    "Hips": ("hips", "spine"), "Spine": ("spine", "chest"), "Chest": ("chest", "neck"), "Neck": ("neck", "head"),
    "Head": ("head", "head_top"),
    "ShoulderL": ("clav_L", "shoulder_L"), "UpperArmL": ("shoulder_L", "elbow_L"), "ForearmL": ("elbow_L", "wrist_L"),
    "HandL": ("wrist_L", "hand_tip_L"),
    "ShoulderR": ("clav_R", "shoulder_R"), "UpperArmR": ("shoulder_R", "elbow_R"), "ForearmR": ("elbow_R", "wrist_R"),
    "HandR": ("wrist_R", "hand_tip_R"),
    "ThighL": ("hip_L", "knee_L"), "ShinL": ("knee_L", "ankle_L"), "FootL": ("ankle_L", "toe_L"),
    "ThighR": ("hip_R", "knee_R"), "ShinR": ("knee_R", "ankle_R"), "FootR": ("ankle_R", "toe_R"),
}


def joint_positions(J):
    """Posição da origem de cada osso (cabeça do segmento) -> array (nb, 3)."""
    return np.array([J[SEG[n][0]] for n in NAMES])


def seg_dist(P, a, b):
    ab = b - a
    t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
    c = a + t[:, None] * ab
    return np.linalg.norm(P - c, axis=1), t


def adjacency(nv, f):
    import scipy.sparse as sp
    e = np.r_[f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]
    e = np.r_[e, e[:, ::-1]]
    A = sp.coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(nv, nv)).tocsr()
    A.data[:] = 1.0
    return A


def laplacian_smooth(values, A, iters=5, lam=0.5, fixed=None):
    deg = np.asarray(A.sum(1)).ravel()
    deg[deg == 0] = 1
    v = values.copy()
    for _ in range(iters):
        avg = (A @ v) / (deg[:, None] if v.ndim == 2 else deg)
        nv = v + lam * (avg - v)
        if fixed is not None:
            nv[fixed] = v[fixed]
        v = nv
    return v


def compute_weights(V, F, J):
    """Pesos por proximidade de segmento de osso, restritos a ossos vizinhos na hierarquia,
    suavizados no grafo da malha. Retorna (idx (n,4) int, w (n,4) float)."""
    nb = len(NAMES)
    n = len(V)
    D = np.zeros((n, nb)); T = np.zeros((n, nb))
    for i, name in enumerate(NAMES):
        a, b = J[SEG[name][0]], J[SEG[name][1]]
        d, t = seg_dist(V, a, b)
        D[:, i] = np.maximum(d - radius(name), 0.0) + 0.25 * d
        T[:, i] = t
    # Regras de separação para evitar "vazamento": lado esquerdo x<0 não recebe ossos da direita etc.
    side = np.sign(V[:, 0])
    for i, name in enumerate(NAMES):
        if name.endswith("L"):
            D[V[:, 0] > 0.03, i] += 1.0
        elif name.endswith("R"):
            D[V[:, 0] < -0.03, i] += 1.0
    # pernas não pegam vértices acima da cintura / braços não pegam vértices das pernas
    for i, name in enumerate(NAMES):
        if name.startswith(("Thigh", "Shin", "Foot")):
            D[V[:, 1] > J["hips"][1] + 0.02, i] += 1.0
        if name.startswith(("UpperArm", "Forearm", "Hand")):
            D[np.abs(V[:, 0]) < np.abs(J["shoulder_L"][0]) - 0.02, i] += 0.3
    primary = D.argmin(1)
    W = np.zeros((n, nb))
    eps = 0.006
    raw = 1.0 / (D + eps) ** 4
    # só o osso primário, seu pai e seus filhos podem influenciar
    children = {i: [j for j in range(nb) if PARENT[j] == i] for i in range(nb)}
    for i in range(nb):
        m = primary == i
        if not m.any():
            continue
        allowed = [i] + ([PARENT[i]] if PARENT[i] >= 0 else []) + children[i]
        W[np.ix_(m, allowed)] = raw[np.ix_(m, allowed)]
    W /= W.sum(1, keepdims=True)
    A = adjacency(n, F)
    W = laplacian_smooth(W, A, iters=6, lam=0.5)
    # máx. 4 influências
    idx = np.argsort(-W, axis=1)[:, :4]
    w = np.take_along_axis(W, idx, 1)
    w[w < 0.02] = 0
    w /= w.sum(1, keepdims=True)
    return idx.astype(np.int32), w, primary


def blend_matrices(idx, w, mats):
    """mats: (nb,4,4). Retorna (n,4,4) LBS."""
    M = np.zeros((len(idx), 4, 4))
    for k in range(4):
        M += w[:, k, None, None] * mats[idx[:, k]]
    return M


def apply(M, P):
    return np.einsum("nij,nj->ni", M[:, :3, :3], P) + M[:, :3, 3]
