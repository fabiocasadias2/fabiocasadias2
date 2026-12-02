"""Remove o cabelo esculpido da malha jovem: o couro cabeludo vira um elipsoide liso ("careca"),
para que os cortes de cabelo sejam malhas separadas presas ao osso Head."""
import numpy as np
from rig import adjacency

# Elipsoides do crânio (sem cabelo) medidos nas vistas de perfil/frente.
SKULL_YOUNG = {"center": np.array([0.0, 1.462, 0.022]), "radii": np.array([0.110, 0.150, 0.128])}
SKULL_ADULT_POSED = {"center": np.array([-0.018, 1.672, 0.122]), "radii": np.array([0.079, 0.100, 0.104])}


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def hair_weight(V, skull=SKULL_YOUNG):
    """0..1: quanto o vértice pertence à região de cabelo do modelo jovem."""
    c = skull["center"]
    x, y, z = V[:, 0] - c[0], V[:, 1], V[:, 2] - c[2]
    # linha do cabelo: alta na testa, mais baixa nas laterais e na nuca
    front = smoothstep(-0.02, -0.075, z)       # 1 na frente
    back = smoothstep(0.0, 0.06, z)            # 1 atrás
    line = 1.50 * front + 1.395 * back + 1.47 * (1 - front - back).clip(0)
    w = smoothstep(line - 0.008, line + 0.012, y)
    # orelhas ficam de fora
    ear = (np.abs(x) > 0.098) & (y > 1.385) & (y < 1.49) & (z > -0.03) & (z < 0.075)
    w[ear] = 0
    w[(V[:, 1] < 1.37)] = 0
    w[np.abs(x) > 0.19] = 0
    return w


def to_ellipsoid(P, skull):
    c, r = skull["center"], skull["radii"]
    q = (P - c) / r
    n = np.linalg.norm(q, axis=1, keepdims=True) + 1e-9
    return c + q / n * r


def make_bald(V, F, iters=40):
    V = V.copy()
    w = hair_weight(V)
    m = w > 0
    A = adjacency(len(V), F)
    deg = np.asarray(A.sum(1)).ravel()
    target = to_ellipsoid(V, SKULL_YOUNG)
    V[m] = V[m] * (1 - w[m, None]) + target[m] * w[m, None]
    # alisa (Laplaciano) e reprojeta no elipsoide só na região do cabelo, para desfazer dobras
    for k in range(iters):
        avg = (A @ V) / deg[:, None]
        Vn = V.copy()
        Vn[m] = V[m] + 0.6 * (avg[m] - V[m])
        proj = to_ellipsoid(Vn, SKULL_YOUNG)
        full = w > 0.999
        Vn[full] = proj[full]
        part = m & ~full
        Vn[part] = Vn[part] * (1 - w[part, None]) + proj[part] * w[part, None]
        V = Vn
    return V, w
