"""Regiões do uniforme numa malha SEM textura (Agente 3F): pele, cabelo, camisa, calção, meião, chuteira e solado.

Ideia: as bainhas (manga, barra da camisa, calção, meião, boca da chuteira, gola) e a linha do cabelo são anéis de
VINCOS na malha (o tecido dobra / sobe em relação à pele). Para cada membro calculamos o perfil de "densidade de
vinco" ao longo do eixo (perna: altura; braço: distância ao ombro), achamos o pico na janela anatômica esperada e
refinamos a fronteira com um CORTE MÍNIMO (max-flow) numa faixa estreita em volta do plano: o corte passa pelo vinco
mais forte, então a borda segue a costura modelada e não uma reta.

Rótulos (inteiros): ver ROTULOS. Tudo é ajustável pelo jogador_N.json ("regioes": {...}).
"""
import numpy as np
import scipy.sparse as sp
from scipy.sparse.csgraph import maximum_flow, breadth_first_order
import trimesh

import esqueleto as E

PELE, CABELO, CAMISA, CALCAO, MEIAO, CHUTEIRA, SOLADO = range(7)
ROTULOS = ["pele", "cabelo", "camisa", "calcao", "meiao", "chuteira", "solado"]

# segmentos para pertencimento (membro de cada vértice)
_MEMBRO = {"tronco": [0, 1, 2], "cabeca": [3, 4], "bracoL": [5, 6, 7, 8], "bracoR": [9, 10, 11, 12],
           "pernaL": [13, 14, 15], "pernaR": [16, 17, 18]}


def _dist_seg(p, a, b):
    ab = b - a
    t = np.clip(((p - a) @ ab) / max(ab @ ab, 1e-12), 0, 1)
    q = a + np.outer(t, ab)
    return np.linalg.norm(p - q, axis=1), t


def membros(v, rig):
    """Membro de cada vértice pelo segmento de osso mais próximo (braço, perna, tronco, cabeça)."""
    J, T = rig["joints"], rig["tips"]
    D = np.full((len(v), 19), np.inf)
    for i in range(19):
        if i == E.IDX["Hips"]:
            d1, _ = _dist_seg(v, J[i], T[i])
            d2, _ = _dist_seg(v, J[E.IDX["ThighL"]], J[E.IDX["ThighR"]])
            D[:, i] = np.minimum(d1, d2)
        else:
            D[:, i], _ = _dist_seg(v, J[i], T[i])
    # o ombro (clavícula) e o braço: o tronco ganha empates perto do peito
    near = np.argmin(D, axis=1)
    out = np.empty(len(v), dtype=object)
    lab = np.zeros(len(v), dtype=np.int8)   # 0 tronco 1 cabeça 2 braçoL 3 braçoR 4 pernaL 5 pernaR
    for k, (nm, ids) in enumerate(_MEMBRO.items()):
        lab[np.isin(near, ids)] = k
    # clavícula conta como tronco
    lab[np.isin(near, [5, 9])] = 0
    return lab, near


def _arestas(m):
    e = m.face_adjacency_edges
    ang = m.face_adjacency_angles
    conv = m.face_adjacency_convex
    ln = np.linalg.norm(m.vertices[e[:, 0]] - m.vertices[e[:, 1]], axis=1)
    return e, ang, conv, ln


def perfil_vinco(m, sel_v, coord, lo, hi, step=0.005):
    """Densidade de vinco (Σ ângulo·comprimento das arestas / perímetro) em fatias de `coord` entre lo e hi."""
    e, ang, conv, ln = m._3f_arestas
    ok = sel_v[e[:, 0]] & sel_v[e[:, 1]]
    c = 0.5 * (coord[e[:, 0]] + coord[e[:, 1]])
    w = ang * ln
    bins = np.arange(lo, hi + step, step)
    h = np.histogram(c[ok], bins=bins, weights=w[ok])[0]
    # perímetro aproximado: soma dos comprimentos de aresta na fatia / ~3 (malha regular)
    p = np.histogram(c[ok], bins=bins, weights=ln[ok])[0] / 3.0
    dens = h / np.maximum(p, 1e-6)
    return 0.5 * (bins[1:] + bins[:-1]), dens


def perfil_raio(v, sel, coord, centro_fn, lo, hi, step=0.005):
    """Raio mediano da seção (distância ao eixo do membro) em fatias de `coord`."""
    xs = np.arange(lo, hi, step) + step / 2
    rs = np.full(len(xs), np.nan)
    p = v[sel]
    c = coord[sel]
    rr = centro_fn(p)
    for i, x in enumerate(xs):
        s = np.abs(c - x) < step * 1.5
        if s.sum() >= 8:
            rs[i] = np.median(rr[s])
    # preenche buracos
    ok = ~np.isnan(rs)
    if ok.any():
        rs = np.interp(xs, xs[ok], rs[ok])
    return xs, rs


def degrau(xs, rs, lo, hi, sinal=+1, d=0.01):
    """Posição do maior degrau de raio em [lo, hi]: sinal +1 = raio maior acima (bainha de peça por cima)."""
    best, bx = -1e9, None
    for i, x in enumerate(xs):
        if x - d < lo or x + d > hi:
            continue
        a = np.interp(x + d, xs, rs)
        b = np.interp(x - d, xs, rs)
        g = sinal * (a - b)
        if g > best:
            best, bx = g, float(x)
    return bx


def _pico(xs, ds, lo, hi, prefer="max", frac=0.6):
    s = (xs >= lo) & (xs <= hi)
    if not s.any():
        return None
    xx, dd = xs[s], ds[s]
    # suaviza 3 fatias
    dd = np.convolve(dd, [0.25, 0.5, 0.25], mode="same")
    if prefer == "max":
        return float(xx[np.argmax(dd)])
    thr = dd.max() * frac
    idx = np.nonzero(dd >= thr)[0]
    return float(xx[idx[-1]] if prefer == "alto" else xx[idx[0]])


def corte_minimo(m, seedA, seedB, regiao):
    """Corte mínimo entre as sementes A e B dentro de `regiao` (bool por vértice). Devolve bool (lado A) para os
    vértices da região. Capacidade da aresta = comprimento × exp(−(ângulo/18°)²): o corte prefere vincos."""
    e, ang, conv, ln = m._3f_arestas
    ok = regiao[e[:, 0]] & regiao[e[:, 1]]
    ee, aa, ll = e[ok], ang[ok], ln[ok]
    ids = np.nonzero(regiao)[0]
    loc = -np.ones(len(m.vertices), dtype=np.int64)
    loc[ids] = np.arange(len(ids))
    n = len(ids)
    S, T = n, n + 1
    cap = ll * (0.02 + np.exp(-(aa / np.radians(18.0)) ** 2))
    capi = np.maximum(1, (cap * 1e5).astype(np.int64))
    big = int(capi.sum() + 1)
    a = loc[ee[:, 0]]
    b = loc[ee[:, 1]]
    sa = loc[np.nonzero(seedA & regiao)[0]]
    sb = loc[np.nonzero(seedB & regiao)[0]]
    rows = np.concatenate([a, b, np.full(len(sa), S), sb])
    cols = np.concatenate([b, a, sa, np.full(len(sb), T)])
    data = np.concatenate([capi, capi, np.full(len(sa), big), np.full(len(sb), big)])
    big = min(big, 2 ** 30)
    data = np.minimum(data, 2 ** 30).astype(np.int32)
    G = sp.csr_matrix((data, (rows, cols)), shape=(n + 2, n + 2))
    G.sum_duplicates()
    res = maximum_flow(G, S, T)
    F = res.flow.tocsr()
    R = (G - F)
    R.data[R.data < 0] = 0
    R.eliminate_zeros()
    R = R.tocsr()
    R.data = (R.data > 0).astype(np.int32)
    R.eliminate_zeros()
    order = breadth_first_order(R, S, directed=True, return_predecessors=False)
    ladoA = np.zeros(n + 2, dtype=bool)
    ladoA[order] = True
    out = np.zeros(len(m.vertices), dtype=bool)
    out[ids] = ladoA[:n]
    return out


def borda_casca(v, sel, coord, rad, ang, degrau_c, direcao, k=1.0, nsec=24):
    """Borda de uma peça que fica POR CIMA de outra (manga sobre o braço, calção sobre a coxa, camisa sobre o
    calção): a peça forma uma "casca" mais larga que o que está por baixo. Por setor angular, mede o raio do que
    está por baixo logo depois do degrau e acha a ponta da casca (o ponto mais extremo dela). `direcao` = +1 quando a
    peça fica do lado de `coord` maior. Devolve um bool por vértice (True = peça)."""
    a = ang
    sec = ((a + np.pi) / (2 * np.pi) * nsec).astype(int) % nsec
    c = coord
    r = rad
    bnd = np.full(nsec, np.nan)
    for i in range(nsec):
        si = sel & (sec == i)
        inner = si & (direcao * (c - degrau_c) < -0.012 * k) & (direcao * (c - degrau_c) > -0.05 * k)
        if inner.sum() < 5:
            continue
        r_in = np.median(r[inner])
        shell = si & (direcao * (c - degrau_c) > -0.045 * k) & (direcao * (c - degrau_c) < 0.02 * k) & \
            (r > r_in + 0.006 * k)
        if shell.sum() < 3:
            continue
        vals = direcao * (c[shell] - degrau_c)
        bnd[i] = degrau_c + direcao * np.percentile(vals, 3)
    ok = ~np.isnan(bnd)
    if not ok.any():
        bnd[:] = degrau_c
    else:
        # mediana circular de 3 setores (remove picos) + preenchimento
        idx = np.arange(nsec)
        bnd = np.interp(idx, idx[ok], bnd[ok], period=nsec)
        bnd = np.array([np.median(bnd[[(i - 1) % nsec, i, (i + 1) % nsec]]) for i in range(nsec)])
    # interpolação contínua no ângulo
    t = (a + np.pi) / (2 * np.pi) * nsec - 0.5
    i0 = np.floor(t).astype(int) % nsec
    i1 = (i0 + 1) % nsec
    w = t - np.floor(t)
    b = bnd[i0] * (1 - w) + bnd[i1] * w
    return direcao * (c - b) >= 0, bnd


def borda_degrau(sel, coord, rad, ang, lo, hi, direcao, nsec=36, step=0.003, d=0.006):
    """Borda de uma peça que fica POR CIMA de outra (manga sobre o braço, calção sobre a coxa, camisa sobre o
    calção): em cada setor angular, o raio EXTERNO (silhueta) cai de repente na ponta da peça. Acha esse degrau
    por setor em [lo, hi] (direcao = +1: a peça fica do lado de `coord` maior), descarta setores sem degrau claro
    (ex.: entre as pernas) interpolando pelos vizinhos e suaviza. Devolve (bool por vértice = peça, bordas)."""
    sec = ((ang + np.pi) / (2 * np.pi) * nsec).astype(int) % nsec
    bins = np.arange(lo, hi + step, step)
    nb = len(bins) - 1
    cen = 0.5 * (bins[1:] + bins[:-1])
    bnd = np.full(nsec, np.nan)
    strength = np.zeros(nsec)
    inwin = sel & (coord >= lo) & (coord < hi)
    for i in range(nsec):
        s = inwin & (sec == i)
        if s.sum() < 10:
            continue
        bi = np.clip(((coord[s] - lo) / step).astype(int), 0, nb - 1)
        rm = np.full(nb, -np.inf)
        np.maximum.at(rm, bi, rad[s])
        ok = np.isfinite(rm)
        if ok.sum() < 4:
            continue
        rm = np.interp(cen, cen[ok], rm[ok])
        rm = np.convolve(np.pad(rm, 1, mode="edge"), [0.25, 0.5, 0.25], mode="valid")
        g = direcao * (np.interp(cen + d, cen, rm) - np.interp(cen - d, cen, rm))
        g[(cen - d < lo) | (cen + d > hi)] = -1
        j = int(np.argmax(g))
        bnd[i] = cen[j] - direcao * d * 0.5
        strength[i] = g[j]
    good = strength > 0.35 * np.median(strength[strength > 0]) if (strength > 0).any() else strength > 0
    bnd[~good] = np.nan
    ok = ~np.isnan(bnd)
    if not ok.any():
        bnd[:] = 0.5 * (lo + hi)
    else:
        idx = np.arange(nsec)
        bnd = np.interp(idx, idx[ok], bnd[ok], period=nsec)
        bnd = np.array([np.median(bnd[[(i + o) % nsec for o in (-2, -1, 0, 1, 2)]]) for i in range(nsec)])
    t = (ang + np.pi) / (2 * np.pi) * nsec - 0.5
    i0 = np.floor(t).astype(int) % nsec
    w = t - np.floor(t)
    b = bnd[i0] * (1 - w) + bnd[(i0 + 1) % nsec] * w
    return direcao * (coord - b) >= 0, bnd


def _sem_espinhos(f, lab, n, voltas=3):
    """Tira "espinhos" das bordas entre peças: o vértice cujo rótulo difere de ≥ 2/3 dos vizinhos (anel 1) recebe o
    rótulo da maioria. Só mexe em bordas (bainha do calção, topo do meião, gola), não move as bordas em si."""
    import scipy.sparse as sp
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    e = np.concatenate([e, e[:, ::-1]])
    A = sp.coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(n, n)).tocsr()
    A.data[:] = 1.0
    deg = np.asarray(A.sum(1)).ravel()
    nl = int(lab.max()) + 1
    for _ in range(voltas):
        cnt = np.stack([A @ (lab == k).astype(np.float64) for k in range(nl)], 1)
        maj = cnt.argmax(1)
        mine = cnt[np.arange(n), lab]
        flip = (maj != lab) & (mine <= deg / 3.0) & (cnt[np.arange(n), maj] >= deg * 2.0 / 3.0)
        if not flip.any():
            break
        lab = lab.copy()
        lab[flip] = maj[flip]
    return lab


def segmentar(v, f, rig, ajustes=None, log=print):
    """Rótulo por vértice (ROTULOS) da malha de alta. `ajustes` = jogador_N.json["regioes"] (alturas em metros)."""
    aj = dict(ajustes or {})
    m = trimesh.Trimesh(v, f, process=False)
    m._3f_arestas = _arestas(m)
    H = rig["H"]
    J = rig["joints"]
    I = E.IDX
    memb, near = membros(v, rig)
    lab = np.full(len(v), CAMISA, dtype=np.int8)
    info = {}
    band = 0.022 * H / 1.8
    # ------------------------------------------------------------------ pernas
    for side, s, k in ((-1, "L", 4), (1, "R", 5)):
        leg = memb == k
        y = v[:, 1]
        xs, ds = perfil_vinco(m, leg, y, 0.0, 0.62 * H)
        boot = aj.get("chuteira_y") or _pico(xs, ds, 0.040 * H, 0.078 * H, "max")
        sock = aj.get("meiao_y") or _pico(xs, ds, 0.215 * H, 0.315 * H, "alto", 0.55)
        legx = leg | ((memb == 0) & (y < 0.56 * H) & (side * v[:, 0] > 0))
        ctr = 0.5 * (J[I["Thigh" + s]] + J[I["Shin" + s]])
        xs2, rs2 = perfil_raio(v, legx, y, lambda p: np.hypot(p[:, 0] - ctr[0], p[:, 2] - ctr[2]),
                               0.28 * H, 0.42 * H)
        shorts = aj.get("calcao_y") or degrau(xs2, rs2, 0.310 * H, 0.395 * H, +1)
        info["perna" + s] = {"chuteira_y": round(boot, 3), "meiao_y": round(sock, 3), "calcao_y": round(shorts, 3),
                             "_ctr": ctr}
    # ordem limpa: recalcula por camadas (o mais baixo vence)
    lab = _pernas_em_camadas(m, v, memb, info, band, H)
    # ------------------------------------------------------------------ tronco: barra da camisa
    y = v[:, 1]
    torso = (memb == 0) | (memb == 4) | (memb == 5)
    tor_only = memb == 0
    # a barra da camisa é uma "aba": a superfície da camisa desce e dobra para dentro sobre o calção — o pico de
    # vinco mais forte da janela; depois, setor a setor, o degrau da silhueta logo em volta dele
    xs, ds = perfil_vinco(m, torso, y, 0.42 * H, 0.60 * H)
    hem = aj.get("camisa_y") or _pico(xs, ds, 0.465 * H, 0.565 * H, "max")
    info["camisa_y"] = round(hem, 3)
    k = H / 1.8
    zc = J[I["Hips"]][2]
    piece, bb = borda_degrau(torso, y, np.hypot(v[:, 0] * 0.6, v[:, 2] - zc), np.arctan2(v[:, 2] - zc, v[:, 0]),
                             hem - 0.03 * k, hem + 0.03 * k, +1)
    info["camisa_y"] = round(float(np.median(bb)), 3)
    low_zone = torso & (y < hem + 0.03 * k) & ~piece & np.isin(lab, [CAMISA, CALCAO])
    lab[torso & (y < hem - 0.06 * k) & (lab == CAMISA)] = CALCAO
    lab[low_zone] = CALCAO
    lab[torso & piece & (lab == CALCAO)] = CAMISA
    # ------------------------------------------------------------------ braços: manga
    for side, s, k in ((-1, "L", 2), (1, "R", 3)):
        arm = (memb == k)
        a0 = J[I["UpperArm" + s]]
        ax = J[I["Hand" + s]] - a0
        Lw = np.linalg.norm(ax)
        ax /= Lw
        u = (v - a0) @ ax
        armx = arm | ((memb == 0) & (u > -0.02))
        el = float((J[I["Forearm" + s]] - a0) @ ax)
        def rad(p, a0=a0, ax=ax):
            q = p - a0
            return np.linalg.norm(q - np.outer(q @ ax, ax), axis=1)
        xs, rs = perfil_raio(v, arm & (rad(v) < 0.075 * H / 1.8), u, rad, 0.0, el + 0.05)
        sl = aj.get("manga_u") or degrau(xs, rs, 0.50 * el, 1.0 * el, -1)
        info["manga" + s] = round(sl, 3)
        q = v - a0
        perp = q - np.outer(u, ax)
        e1 = np.cross(ax, [0.0, 1.0, 0.0])
        e1 /= np.linalg.norm(e1)
        e2 = np.cross(ax, e1)
        sleeve, bb = borda_degrau(armx, u, np.linalg.norm(perp, axis=1), np.arctan2(perp @ e2, perp @ e1),
                                  sl - 0.045 * H / 1.8, sl + 0.03 * H / 1.8, -1, nsec=24)
        info["manga" + s] = round(float(np.median(bb)), 3)
        lab[arm & ~sleeve] = PELE
        lab[armx & sleeve & (lab == PELE)] = CAMISA
    # ------------------------------------------------------------------ gola e cabeça
    head = memb == 1
    nk = J[I["Neck"]]
    hd = J[I["Head"]]
    yneck = rig["neck_min_y"]
    # gola: entre a base do pescoço (camisa) e o pescoço estreito (pele)
    reg = (y > nk[1] - 0.09 * H / 1.8) & (y < yneck + 0.01) & (np.abs(v[:, 0]) < 0.16 * H / 1.8) & ~np.isin(memb, [2, 3])
    seedA = reg & (y < nk[1] - 0.06 * H / 1.8)
    seedB = (y > yneck - 0.005) & (y < yneck + 0.03) & (np.abs(v[:, 0]) < 0.09 * H / 1.8)
    r2 = reg | seedB
    shirt_side = corte_minimo(m, seedA, seedB, r2)
    lab[(y >= yneck - 0.005)] = PELE
    lab[r2 & ~shirt_side] = PELE
    lab[r2 & shirt_side & (lab == PELE)] = CAMISA
    # cabelo: topo do crânio (semente) × rosto/orelhas/nuca (pele)
    top = H
    hz = hd[2]
    hreg = (y > hd[1] - 0.01)
    seedH = hreg & (y > top - 0.045 * H / 1.8)
    face_front = hreg & (v[:, 2] < hz - 0.045) & (y < hd[1] + 0.10 * H / 1.8)
    ears = hreg & (np.abs(v[:, 0]) > 0.072 * H / 1.8) & (y < hd[1] + 0.075 * H / 1.8)
    nape = hreg & (y < hd[1] + 0.025 * H / 1.8)
    seedS = face_front | ears | nape
    if aj.get("cabelo") is not False:
        hair = corte_minimo(m, seedH, seedS & ~seedH, hreg)
        lab[hreg & hair] = CABELO
        # lados/baixo do topete (casca do cabelo): o raio para DENTRO da superfície atravessa o volume do cabelo e
        # sai logo por uma face de cabelo; na testa/têmpora ele cruza a cabeça inteira
        vn = m.vertex_normals
        for _ in range(2):
            cand = np.nonzero(hreg & (lab == PELE) & (y > hd[1] + 0.07 * H / 1.8))[0]
            if not len(cand):
                break
            o = v[cand] - vn[cand] * 2e-4
            loc, ri, ti = m.ray.intersects_location(o, -vn[cand], multiple_hits=False)
            dist = np.linalg.norm(loc - o[ri], axis=1)
            ok = (dist < 0.03 * H / 1.8) & (lab[m.faces[ti, 0]] == CABELO)
            if not ok.any():
                break
            lab[cand[ri[ok]]] = CABELO
    info["pescoco_y"] = round(float(yneck), 3)
    # solado: faces voltadas para baixo perto do chão
    nrm = m.vertex_normals
    lab[(lab == CHUTEIRA) & (y < 0.018 * H / 1.8) & (nrm[:, 1] < -0.35)] = SOLADO
    lab[(y < 0.006 * H / 1.8) & np.isin(memb, [4, 5])] = SOLADO
    lab = _sem_espinhos(f, lab, len(v))
    for s_ in ("L", "R"):
        info["perna" + s_].pop("_ctr", None)
    cont = {ROTULOS[i]: int((lab == i).sum()) for i in range(len(ROTULOS))}
    info["vertices_por_regiao"] = cont
    log("  regiões: " + ", ".join("%s %d" % (k, c) for k, c in cont.items()))
    return lab, info


def _pernas_em_camadas(m, v, memb, info, band, H):
    """Pernas: chuteira < meião < pele (joelho) < calção, cada corte refinado pelo vinco."""
    y = v[:, 1]
    lab = np.full(len(v), CAMISA, dtype=np.int8)
    for side, s, k in ((-1, "L", 4), (1, "R", 5)):
        legx = (memb == k) | ((memb == 0) & (y < 0.56 * H) & (side * v[:, 0] > 0))
        d = info["perna" + s]
        cuts = [(d["meiao_y"], PELE), (d["chuteira_y"], MEIAO)]
        lab[legx & (y < d["calcao_y"])] = PELE
        # de cima para baixo: cada corte define o que fica ABAIXO
        for (yb, _above), below in zip(cuts, [MEIAO, CHUTEIRA]):
            reg = legx & (np.abs(y - yb) < band * 1.6)
            seedA = legx & (y < yb - band) & (y > yb - 3 * band)
            seedB = legx & (y > yb + band) & (y < yb + 3 * band)
            r2 = reg | seedA | seedB
            low = corte_minimo(m, seedA, seedB, r2)
            lab[legx & (y < yb - band)] = below
            lab[r2 & low] = below
        # topo do meião refinado por setor: o meião (dobra elástica) fica POR FORA da canela → degrau no raio
        k_ = H / 1.8
        jan = legx & (np.abs(y - d["meiao_y"]) < 0.05 * k_) & np.isin(lab, (PELE, MEIAO))
        if jan.sum() > 50:
            cm = v[jan].mean(0)
            ddx, ddz = v[:, 0] - cm[0], v[:, 2] - cm[2]
            ang_ = np.arctan2(ddz, ddx)
            # a borda do corte mínimo por setor (atrás do joelho ela desce) vira a referência: o degrau é
            # procurado só a ±1,8 cm dela, sem pegar a patela nem a dobra do joelho
            ns_ = 24
            sec_ = ((ang_ + np.pi) / (2 * np.pi) * ns_).astype(int) % ns_
            b0 = np.full(ns_, np.nan)
            for i_ in range(ns_):
                q_ = jan & (sec_ == i_) & (lab == MEIAO)
                if q_.sum() > 5:
                    b0[i_] = np.percentile(y[q_], 97)
            ok_ = ~np.isnan(b0)
            b0 = np.interp(np.arange(ns_), np.nonzero(ok_)[0], b0[ok_], period=ns_) if ok_.any() \
                else np.full(ns_, d["meiao_y"])
            t_ = (ang_ + np.pi) / (2 * np.pi) * ns_ - 0.5
            i0_ = np.floor(t_).astype(int) % ns_
            w_ = t_ - np.floor(t_)
            ref = b0[i0_] * (1 - w_) + b0[(i0_ + 1) % ns_] * w_
            sock, sb = borda_degrau(jan, y - ref, np.hypot(ddx, ddz), ang_, -0.018 * k_, 0.018 * k_, -1, d=0.004)
            lab[jan & sock] = MEIAO
            lab[jan & ~sock] = PELE
            d["meiao_y"] = round(float(np.median(b0) + np.median(sb)), 3)
        lab[legx & (y >= d["calcao_y"] + 0.03 * H / 1.8)] = CALCAO
        ctr = d["_ctr"]
        dx, dz = v[:, 0] - ctr[0], v[:, 2] - ctr[2]
        piece, bb = borda_degrau(legx, y, np.hypot(dx, dz), np.arctan2(dz, dx), d["calcao_y"] - 0.035 * H / 1.8,
                                 d["calcao_y"] + 0.04 * H / 1.8, +1)
        d["calcao_y"] = round(float(np.median(bb)), 3)
        # a coxa continua por dentro do calção: o que fica logo acima da bainha mas "rente" à coxa é pele
        rr = np.hypot(dx, dz)
        below = legx & (y < d["calcao_y"] - 0.012) & (y > d["calcao_y"] - 0.05)
        sec = ((np.arctan2(dz, dx) + np.pi) / (2 * np.pi) * 24).astype(int) % 24
        r_in = np.full(24, np.inf)
        for i_ in range(24):
            q = below & (sec == i_)
            if q.sum() > 5:
                r_in[i_] = np.percentile(rr[q], 90)
        inside = legx & piece & (y < d["calcao_y"] + 0.06) & (rr < r_in[sec] + 0.004)
        piece = piece & ~inside
        zone = legx & (y > d["calcao_y"] - 0.05 * H / 1.8) & (y < d["calcao_y"] + 0.03 * H / 1.8)
        lab[zone & piece] = CALCAO
        lab[zone & ~piece & (y > d["meiao_y"] + band)] = PELE
    return lab
