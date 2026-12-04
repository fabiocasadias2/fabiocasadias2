"""Auto-rig: posiciona os 19 ossos do contrato numa malha humanoide SEM esqueleto (Agente 3F).

A malha já deve estar normalizada (Y para cima, frente -Z, +X = direita do personagem, pés em y = 0, centro do
quadril em x = z = 0). Funciona em pose T ou A: os braços são achados a partir da ponta da mão (vértice mais
afastado do eixo do corpo na metade de cima) e analisados por seções transversais ao longo do eixo do braço.

Saída: dicionário com as juntas (19 × xyz, na ordem do contrato PlayerAvatar.BONES), pontas (cabeça, mãos, pés)
e marcos anatômicos usados depois pelas regiões do uniforme.
"""
import numpy as np

BONES = ["Hips", "Spine", "Chest", "Neck", "Head",
         "ShoulderL", "UpperArmL", "ForearmL", "HandL", "ShoulderR", "UpperArmR", "ForearmR", "HandR",
         "ThighL", "ShinL", "FootL", "ThighR", "ShinR", "FootR"]
PARENTS = [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 0, 16, 17]
# repouso do contrato (PlayerAvatar.joints(1.0), pose A, 1,80 m): o adaptador do jogo gira cada segmento até a
# direção destes; com a coluna e as clavículas já nessa direção, a postura do modelo não muda no encaixe.
CONTRATO = {"Hips": (0.0, 1.0, 0.0), "Spine": (0.0, 1.1, 0.005), "Chest": (0.0, 1.27, 0.01), "Neck": (0.0, 1.5, 0.03),
            "Head": (0.0, 1.605, 0.02), "ShoulderR": (0.035, 1.455, -0.005), "UpperArmR": (0.2, 1.425, 0.02)}
IDX = {b: i for i, b in enumerate(BONES)}


def _slab(v, y0, y1, xsel=None):
    s = (v[:, 1] >= y0) & (v[:, 1] < y1)
    if xsel is not None:
        s &= xsel
    return v[s]


def _section_stats(pts):
    if len(pts) < 8:
        return None
    c = pts.mean(0)
    r = np.sqrt(((pts - c) ** 2).sum(1)).mean()
    return c, r


def _leg_profile(v, side, H):
    """Centro e raio da seção da perna `side` (+1 direita, -1 esquerda) a cada 1 cm de altura."""
    out = []
    for y in np.arange(0.0, 0.62 * H, 0.01):
        pts = _slab(v, y, y + 0.01, side * v[:, 0] > 0.0)
        # descarta mãos/braços (pose A): só perto do eixo da perna
        if len(pts) and y > 0.3 * H:
            pts = pts[np.abs(pts[:, 0]) < 0.14 * H]
        st = _section_stats(pts)
        out.append((y, st))
    return out


def _arm(v, side, H, chest_y, torso_half):
    """Braço: ponta da mão, eixo e seções ao longo do eixo (pose T ou A)."""
    upper = v[(v[:, 1] > 0.42 * H) & (side * v[:, 0] > 0.0)]
    tip = upper[np.argmax(side * upper[:, 0])]
    sh0 = np.array([side * torso_half * 0.9, chest_y + 0.11 * H, 0.0])
    sh0[2] = np.median(v[(np.abs(v[:, 1] - sh0[1]) < 0.02) & (np.abs(v[:, 0]) < torso_half * 0.5)][:, 2])
    axis = tip - sh0
    L = np.linalg.norm(axis)
    axis /= L
    rel = upper - sh0
    u = rel @ axis
    perp = rel - np.outer(u, axis)
    dist = np.linalg.norm(perp, axis=1)
    secs = []
    step = 0.01
    for uu in np.arange(0.0, L + step, step):
        sel = (u >= uu) & (u < uu + step) & (dist < 0.075 * H)
        st = _section_stats(upper[sel])
        secs.append((uu, st))
    return tip, sh0, axis, L, secs


def detect(v, faces=None):
    """v: vértices normalizados (N×3). Devolve dict com joints (19×3) e marcos."""
    H = float(v[:, 1].max())
    k = H / 1.80
    # --- tronco: meia-largura na cintura/peito (sem braços: |x| pequeno)
    def halfwidth(y):
        pts = _slab(v, y - 0.01, y + 0.01)
        pts = pts[np.abs(pts[:, 0]) < 0.25 * H]
        return np.abs(pts[:, 0]).max() if len(pts) else 0.1 * H
    chest_y = 0.70 * H
    torso_half = max(halfwidth(0.62 * H), halfwidth(0.66 * H))
    # --- pescoço: seção mais estreita (largura x) entre 0,82H e 0,91H
    best = None
    for y in np.arange(0.82 * H, 0.915 * H, 0.004):
        pts = _slab(v, y - 0.004, y + 0.004)
        pts = pts[np.abs(pts[:, 0]) < 0.12 * H]
        if len(pts) < 10:
            continue
        w = pts[:, 0].max() - pts[:, 0].min()
        if best is None or w < best[0]:
            best = (w, y, 0.5 * (pts[:, 2].min() + pts[:, 2].max()))
    neck_min_y, neck_z = best[1], best[2]
    head_y = neck_min_y + 0.030 * k
    neck_y = neck_min_y - 0.070 * k
    top = H
    # --- pernas
    legs = {}
    for side in (-1, 1):
        prof = _leg_profile(v, side, H)
        # tornozelo: seção mais fina entre 0,05H e 0,15H
        cand = [(st[1], y, st[0]) for y, st in prof if st is not None and 0.05 * H <= y <= 0.15 * H]
        r_ank, y_narrow, c_narrow = min(cand)
        foot = v[(v[:, 1] < 0.06 * H) & (side * v[:, 0] > 0.0)]
        toe = foot[np.argmin(foot[:, 2])]
        heel = foot[np.argmax(foot[:, 2])]
        thigh_y = 0.519 * H
        # centro da coxa: seção em 0,40H (antes de as coxas se tocarem) senão 0,30H
        cx = None
        for yy in (0.40 * H, 0.33 * H, 0.30 * H):
            pts = _slab(v, yy - 0.01, yy + 0.01, side * v[:, 0] > 0.0)
            pts = pts[np.abs(pts[:, 0]) < 0.14 * H]
            if len(pts) > 20 and pts[:, 0].min() * side > 0.003:
                cx = pts.mean(0)
                break
        if cx is None:
            pts = _slab(v, 0.30 * H - 0.01, 0.30 * H + 0.01, side * v[:, 0] > 0.0)
            cx = pts.mean(0)
        ankle = np.array([c_narrow[0], 0.049 * H, c_narrow[2]])
        knee_y = ankle[1] + 0.485 * (thigh_y - ankle[1])
        pts = _slab(v, knee_y - 0.012, knee_y + 0.012, side * v[:, 0] > 0.0)
        pts = pts[np.abs(pts[:, 0]) < 0.14 * H]
        kc = pts.mean(0)
        knee = np.array([kc[0], knee_y, kc[2]])
        thigh = np.array([cx[0] * 1.02, thigh_y, kc[2] + 0.004])
        ball = np.array([ankle[0] + 0.25 * (toe[0] - ankle[0]), 0.025 * H, toe[2] + 0.06 * k])
        legs[side] = dict(thigh=thigh, knee=knee, ankle=ankle, toe=toe, heel=heel, ball=ball, r_ankle=r_ank)
    # --- tronco (coluna) pelos centróides das seções, puxado 30 % para as costas
    def spine_point(y, pull=0.25):
        pts = _slab(v, y - 0.01, y + 0.01)
        pts = pts[np.abs(pts[:, 0]) < torso_half * 0.85]
        zmin, zmax = pts[:, 2].min(), pts[:, 2].max()
        mid = 0.5 * (zmin + zmax)
        return np.array([0.0, y, mid + pull * (zmax - mid)])
    hips_y = (legs[-1]["thigh"][1] + legs[1]["thigh"][1]) / 2 + 0.065 * k
    hips = spine_point(hips_y, 0.10)
    spine = spine_point(hips_y + 0.20 * (neck_y - hips_y))
    chest = spine_point(hips_y + 0.54 * (neck_y - hips_y))
    # coluna na MESMA inclinação do contrato a partir do quadril (y vem do modelo; z segue o contrato): o
    # encaixe na pose do jogo não gira o tronco/pescoço/cabeça (postura do modelo preservada)
    def cz(name):
        return hips[2] + (CONTRATO[name][2] - CONTRATO["Hips"][2]) * k
    spine[2] = cz("Spine")
    chest[2] = cz("Chest")
    neck = np.array([0.0, neck_y, cz("Neck")])
    head = np.array([0.0, head_y, cz("Head")])
    # se a nuca ficar fora do pescoço (modelo muito inclinado), puxa para dentro
    for jt in (neck, head):
        pts = _slab(v, jt[1] - 0.01, jt[1] + 0.01)
        pts = pts[np.abs(pts[:, 0]) < 0.06 * H]
        if len(pts) > 10:
            zmin, zmax = pts[:, 2].min(), pts[:, 2].max()
            jt[2] = np.clip(jt[2], zmin + 0.25 * (zmax - zmin), zmax - 0.2 * (zmax - zmin))
    # --- braços
    arms = {}
    for side in (-1, 1):
        tip, sh0, axis, L, secs = _arm(v, side, H, chest_y, torso_half)
        # punho: seção mais fina a 0,13–0,26 m (×k) da ponta
        cand = [(st[1], uu, st[0]) for uu, st in secs
                if st is not None and 0.13 * k <= L - uu <= 0.26 * k]
        r_w, u_w, c_w = min(cand)
        wrist = c_w
        # axila: onde o tubo do braço encontra o tronco (raio da seção estoura perto do ombro)
        # ombro (glenoumeral): ~4 cm para dentro da superfície do deltoide, na altura do eixo do braço
        st_sh = None
        for uu, st in secs:
            if st is not None and uu >= 0.06 * k:
                st_sh = st
                break
        c_arm = st_sh[0] if st_sh is not None else sh0
        arm_y = c_arm[1]
        pts = _slab(v, arm_y - 0.10 * k, arm_y - 0.07 * k)
        pts = pts[np.abs(pts[:, 0]) < 0.16 * H]
        pit_half = np.abs(pts[:, 0]).max() if len(pts) else torso_half
        upper = np.array([side * (pit_half - 0.015 * k), 0.0, 0.0])
        # projeta no eixo do braço a partir do centro do tubo
        t = (upper[0] - c_arm[0]) / (axis[0] if abs(axis[0]) > 1e-3 else 1e-3)
        upper = c_arm + axis * t
        upper[2] = c_arm[2]
        elbow_u = None
        uw = np.dot(wrist - upper, axis)
        target = 0.535 * uw
        pe = upper + axis * target
        # centro da seção no cotovelo
        best_e = None
        for uu, st in secs:
            if st is None:
                continue
            d = np.linalg.norm(st[0] - pe)
            if best_e is None or d < best_e[0]:
                best_e = (d, st[0])
        elbow = best_e[1] if best_e is not None else pe
        # clavícula: começa perto do esterno e chega ao ombro na direção da clavícula do contrato
        cd = np.array(CONTRATO["UpperArmR"]) - np.array(CONTRATO["ShoulderR"])
        cd[0] *= side
        span = abs(upper[0]) - 0.035 * k
        clav = upper - cd * (span / abs(cd[0]))
        arms[side] = dict(tip=tip, wrist=wrist, elbow=elbow, upper=upper, clav=clav, axis=axis, r_wrist=r_w)
    J = np.zeros((19, 3))
    J[IDX["Hips"]] = hips
    J[IDX["Spine"]] = spine
    J[IDX["Chest"]] = chest
    J[IDX["Neck"]] = neck
    J[IDX["Head"]] = head
    for side, s in ((-1, "L"), (1, "R")):
        a = arms[side]
        l = legs[side]
        J[IDX["Shoulder" + s]] = a["clav"]
        J[IDX["UpperArm" + s]] = a["upper"]
        J[IDX["Forearm" + s]] = a["elbow"]
        J[IDX["Hand" + s]] = a["wrist"]
        J[IDX["Thigh" + s]] = l["thigh"]
        J[IDX["Shin" + s]] = l["knee"]
        J[IDX["Foot" + s]] = l["ankle"]
    # simetria: o modelo é praticamente simétrico; juntas espelhadas pela média evitam animação torta
    for a, b in (("ShoulderL", "ShoulderR"), ("UpperArmL", "UpperArmR"), ("ForearmL", "ForearmR"),
                 ("HandL", "HandR"), ("ThighL", "ThighR"), ("ShinL", "ShinR"), ("FootL", "FootR")):
        pa, pb = J[IDX[a]], J[IDX[b]]
        m = np.array([0.5 * (abs(pa[0]) + abs(pb[0])), 0.5 * (pa[1] + pb[1]), 0.5 * (pa[2] + pb[2])])
        J[IDX[a]] = m * np.array([-1, 1, 1])
        J[IDX[b]] = m
    # ponta de cada osso (para pesos e regiões)
    tips = np.zeros((19, 3))
    for i in range(19):
        ch = [c for c in range(19) if PARENTS[c] == i]
        if ch:
            tips[i] = J[ch[0]]
    tips[IDX["Chest"]] = J[IDX["Neck"]]
    tips[IDX["Head"]] = np.array([0.0, top - 0.02 * k, J[IDX["Head"]][2]])
    for side, s in ((-1, "L"), (1, "R")):
        tips[IDX["Hand" + s]] = arms[side]["tip"] - arms[side]["axis"] * 0.02 * k
        tips[IDX["Foot" + s]] = legs[side]["ball"]
    return dict(H=H, joints=J, tips=tips, legs=legs, arms=arms, neck_min_y=neck_min_y, torso_half=torso_half,
                chest_y=chest_y)


# segmentos usados nos pesos: (osso, a, b) — Hips também cobre a linha entre as articulações do quadril
def bone_segments(rig):
    J, T = rig["joints"], rig["tips"]
    segs = []
    for i in range(19):
        segs.append((i, J[i], T[i]))
    segs.append((IDX["Hips"], J[IDX["ThighL"]], J[IDX["ThighR"]]))
    return segs
