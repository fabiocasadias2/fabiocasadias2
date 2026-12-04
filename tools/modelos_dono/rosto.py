"""Rosto procedural (Agente 3F): para malhas SEM textura (Meshy sem cor), o rosto é só forma — órbitas lisas, sem
globo ocular, sem cor de lábio/sobrancelha. Este módulo:

1. `detectar`: acha nariz, olhos (centro das órbitas), boca (linha entre os lábios) e a profundidade do rosto num
   mapa de profundidade tirado de frente (raios contra a malha original);
2. `globos`: cria GLOBOS OCULARES de verdade (esferas de 12 mm encaixadas nas órbitas, saindo ~2 mm da pele), que
   entram na malha com peso 100 % no osso Head;
3. `pintar`: pinta no albedo (e na rugosidade) olhos (esclera, íris com fibras, pupila, anel do limbo, sombra da
   pálpebra, reflexo, cílios e linha das pálpebras), sobrancelhas com fios, lábios com cor e a linha da boca, e a
   variação da pele (bochecha/nariz/orelha rosados, sombra de barba leve), além do cabelo com fios e reflexos.

Tudo em metros no espaço normalizado (frente −Z, +X = direita do personagem); `k` = altura/1,80.
"""
import numpy as np
from scipy import ndimage
import trimesh

import regioes as RG

OLHO = 7


# ------------------------------------------------------------------------------------------ ruído

def _hash(ix, iy, iz, seed):
    n = (ix * 73856093) ^ (iy * 19349663) ^ (iz * 83492791) ^ (seed * 2654435761)
    n = n & 0x7FFFFFFF
    n = (n ^ (n >> 13)) * 1274126177
    n = n & 0x7FFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def ruido(P, escala, seed=0):
    """Ruído de valor 3D (0..1), interpolação suave; `escala` = tamanho da célula em metros."""
    q = np.asarray(P, dtype=np.float64) / escala
    i = np.floor(q).astype(np.int64)
    t = q - i
    t = t * t * (3 - 2 * t)
    out = np.zeros(len(q))
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (t[:, 0] if dx else 1 - t[:, 0]) * (t[:, 1] if dy else 1 - t[:, 1]) * (t[:, 2] if dz else 1 - t[:, 2])
                out += w * _hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)
    return out


def fbm(P, escala, oitavas=3, seed=0):
    s, a, tot = 0.0, 1.0, 0.0
    for o in range(oitavas):
        s = s + a * ruido(P, escala / (2 ** o), seed + o * 31)
        tot += a
        a *= 0.5
    return s / tot


def _sstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def _mix(c, cor, w):
    w = np.clip(w, 0, 1)[:, None]
    return c * (1 - w) + np.asarray(cor, dtype=np.float64) * w


# ------------------------------------------------------------------------------------------ detecção

def detectar(v, f, lab, rig, log=print):
    """Mapa de profundidade do rosto (de frente) → nariz, olhos, boca. Devolve dict ou None se não achar."""
    k = rig["H"] / 1.8
    hd = rig["joints"][4]
    m = trimesh.Trimesh(v, f, process=False)
    st = 0.0007 * k
    xs = np.arange(-0.075 * k, 0.075 * k + 1e-9, st)
    ys = np.arange(hd[1] - 0.07 * k, hd[1] + 0.17 * k, st)
    X, Y = np.meshgrid(xs, ys)
    o = np.stack([X.ravel(), Y.ravel(), np.full(X.size, v[:, 2].min() - 0.5)], 1)
    d = np.tile([0.0, 0.0, 1.0], (len(o), 1))
    loc, ri, ti = m.ray.intersects_location(o, d, multiple_hits=False)
    Z = np.full(X.size, np.nan)
    Z[ri] = loc[:, 2]
    L = np.full(X.size, -1)
    L[ri] = lab[f[ti, 0]]
    Z = Z.reshape(X.shape)
    L = L.reshape(X.shape)
    pele = (L == RG.PELE) & np.isfinite(Z)
    if pele.sum() < 500:
        return None
    # preenche buracos/fora da pele com o vizinho para o filtro não "puxar" a borda
    idx = ndimage.distance_transform_edt(~pele, return_distances=False, return_indices=True)
    Zf = Z[idx[0], idx[1]]
    # nariz: ponto mais à frente no meio do rosto
    mid = (np.abs(X) < 0.015 * k) & pele & (Y > hd[1] + 0.0 * k) & (Y < hd[1] + 0.12 * k)
    if not mid.any():
        return None
    j = np.argmin(np.where(mid, Zf, np.inf))
    nariz = np.array([X.flat[j], Y.flat[j], Zf.flat[j]])
    # olhos: maior "afundamento" (profundidade − média larga), simétrico
    rec = Zf - ndimage.gaussian_filter(Zf, 7e-3 * k / st)
    rec = ndimage.gaussian_filter(rec, 2.5e-3 * k / st)
    recs = rec + rec[:, ::-1]
    # largura da cabeça na altura dos olhos → faixa plausível do centro do olho (~21 % da largura a partir do meio)
    lin = pele[np.argmin(np.abs(ys - (nariz[1] + 0.04 * k)))]
    larg = (xs[lin].max() - xs[lin].min()) if lin.any() else 0.15 * k
    jan = pele & (X > 0.17 * larg) & (X < 0.26 * larg) & (Y > nariz[1] + 0.02 * k) & (Y < nariz[1] + 0.06 * k)
    j = np.argmax(np.where(jan, recs, -np.inf))
    ex, ey = abs(X.flat[j]), Y.flat[j]
    ez = 0.5 * (Zf.flat[j] + Zf[np.unravel_index(j, X.shape)[0], X.shape[1] - 1 - np.unravel_index(j, X.shape)[1]])
    # boca: vinco horizontal abaixo do nariz (z maior que acima e abaixo)
    dy = int(round(0.0022 * k / st))
    conc = Zf - 0.5 * (np.roll(Zf, dy, 0) + np.roll(Zf, -dy, 0))
    conc = ndimage.gaussian_filter(conc, [0.6, 1.5e-3 * k / st])
    colb = (np.abs(X) < 0.008 * k) & (Y > nariz[1] - 0.07 * k) & (Y < nariz[1] - 0.018 * k) & pele
    perfil = np.where(colb, conc, -np.inf).max(1)
    iy = int(np.argmax(perfil))
    ym = Y[iy, 0]
    # linha da boca coluna a coluna (segue a geometria) e cantos
    lin_x, lin_y, forca = [], [], []
    r = int(round(0.004 * k / st))
    for ix in range(X.shape[1]):
        x = X[0, ix]
        if abs(x) > 0.032 * k:
            continue
        a, b = max(0, iy - r), min(X.shape[0], iy + r + 1)
        c = conc[a:b, ix]
        jj = int(np.argmax(c))
        lin_x.append(x)
        lin_y.append(Y[a + jj, 0])
        forca.append(c[jj])
    lin_x, lin_y, forca = np.array(lin_x), np.array(lin_y), np.array(forca)
    ref = np.median(forca[np.abs(lin_x) < 0.006 * k])
    boa = forca > 0.3 * ref
    w = 0.022 * k
    if boa.any():
        cand = np.abs(lin_x[boa])
        w = float(np.clip(np.percentile(cand, 95), 0.018 * k, 0.028 * k))
    lin_y = ndimage.median_filter(lin_y, 7)
    dentro = np.abs(lin_x) <= w
    face = {"k": k, "nariz": nariz, "olho": np.array([ex, ey, ez]), "boca_y": float(ym),
            "boca_x": lin_x[dentro], "boca_linha": lin_y[dentro], "boca_w": w,
            "head": np.array(hd), "z_rosto": float(np.nanmedian(Zf[pele]))}
    log("  rosto: nariz (%.3f, %.3f), olhos x ±%.3f y %.3f, boca y %.3f (meia largura %.3f)" % (
        nariz[1], nariz[2], ex, ey, ym, w))
    return face


# ------------------------------------------------------------------------------------------ globos oculares

def globos(face, subdiv=3, protr=0.0012):
    """Duas esferas (raio 12 mm × k) nas órbitas, a frente `protr` × k à frente da pele. → (v, f, centros)."""
    k = face["k"]
    R = 0.012 * k
    s = trimesh.creation.icosphere(subdivisions=subdiv, radius=R)
    vs, fs, cs = [], [], []
    for sd in (-1, 1):
        c = np.array([sd * face["olho"][0], face["olho"][1], face["olho"][2] - protr * k + R])
        vs.append(s.vertices + c)
        fs.append(s.faces + sum(len(x) for x in vs[:-1]))
        cs.append(c)
    return np.concatenate(vs), np.concatenate(fs), np.array(cs)


# ------------------------------------------------------------------------------------------ pintura

IRIS_PADRAO = (0.33, 0.24, 0.15)


def _amendoa(ex, ey, k):
    """Contorno das pálpebras (metros, ex = para fora do rosto): devolve (y de cima, y de baixo, meia largura)."""
    a = 0.0135 * k
    u = np.clip(ex / a, -1, 1)
    # pico da pálpebra superior um pouco para dentro, inferior um pouco para fora
    up = 0.0047 * k * np.clip(1 - ((u + 0.12) / 1.12) ** 2, 0, 1) ** 0.75
    lo = -0.0040 * k * np.clip(1 - ((u - 0.15) / 1.15) ** 2, 0, 1) ** 0.85
    return up, lo, a


def pintar(P, lab, col, rough, face, cor_cabelo, iris=None, barba=0.06):
    """Modifica `col` (N×3, cor base por texel) e `rough` (N) pelo rosto/olhos/lábios/sobrancelha."""
    k = face["k"]
    iris = np.asarray(iris if iris is not None else IRIS_PADRAO, dtype=np.float64)
    cab = np.asarray(cor_cabelo, dtype=np.float64)
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    hd = face["head"]
    pele = lab == RG.PELE
    olho = lab == OLHO
    frente = z < hd[2] - 0.01 * k
    # ---- variação da pele: manchas suaves, bochechas/nariz/orelhas rosados, barba rala
    cab_reg = pele & (y > hd[1] - 0.1 * k)
    n1 = fbm(P[cab_reg], 0.012 * k, 3, 5)
    col[cab_reg] *= (0.95 + 0.09 * n1)[:, None]
    rosado = np.array([0.80, 0.45, 0.42])
    for sd in (-1, 1):
        dch = np.hypot(x - sd * 0.040 * k, (y - (face["nariz"][1] - 0.006 * k)) * 1.3)
        w = 0.20 * np.exp(-(dch / (0.017 * k)) ** 2) * (pele & frente)
        col[:] = _mix(col, rosado, w)
    dn = np.hypot(x, (y - face["nariz"][1]) * 1.4)
    col[:] = _mix(col, rosado, 0.14 * np.exp(-(dn / (0.010 * k)) ** 2) * (pele & frente))
    orelha = pele & (np.abs(x) > 0.066 * k) & (y > hd[1] - 0.01 * k) & (y < hd[1] + 0.09 * k)
    col[:] = _mix(col, rosado, 0.18 * orelha)
    if barba > 0:
        # sombra de barba feita: queixo, buço e mandíbula
        ym = face["boca_y"]
        # pesos suaves (sem linha): some para cima (bochecha), para baixo (pescoço) e nos lábios
        wy = (1 - _sstep(face["nariz"][1] - 0.022 * k, face["nariz"][1] - 0.004 * k, y)) * \
            _sstep(ym - 0.050 * k, ym - 0.030 * k, y)
        wl_ = 1 - (1 - _sstep(0.7, 1.0, np.abs(x) / (face["boca_w"] * 1.1))) * np.exp(-((y - ym) / (0.006 * k)) ** 2)
        bochecha = np.clip(1 - np.abs(x) / (0.065 * k), 0, 1)
        w = barba * (pele & frente) * wy * wl_ * _sstep(0.0, 0.3, bochecha) * (0.6 + 0.4 * ruido(P, 0.0008 * k, 9))
        col[:] = _mix(col, np.array([0.30, 0.26, 0.24]), w)
    # ---- lábios
    ym, w = face["boca_y"], face["boca_w"]
    lx = np.interp(x, face["boca_x"], face["boca_linha"], left=ym, right=ym)
    u = np.clip(np.abs(x) / w, 0, 1)
    h_up = 0.0068 * k * (1 - u ** 2) ** 0.55 - 0.0009 * k * np.exp(-(x / (0.003 * k)) ** 2)
    h_lo = 0.0090 * k * (1 - u ** 2) ** 0.6
    dyl = y - lx
    lab_reg = pele & frente & (np.abs(x) < w * 1.05)
    dentro = np.where(dyl >= 0, dyl / np.maximum(h_up, 1e-4), -dyl / np.maximum(h_lo, 1e-4))
    wl = (1 - _sstep(0.75, 1.15, dentro)) * (1 - _sstep(0.85, 1.05, u)) * lab_reg
    cor_labio = np.array([0.64, 0.34, 0.32])
    col[:] = _mix(col, cor_labio, 0.78 * wl)
    # lábio inferior um pouco mais claro no meio (volume)
    col[:] = _mix(col, np.array([0.76, 0.48, 0.45]), 0.25 * wl * (dyl < 0) * np.exp(-((dyl + 0.004 * k) / (0.0025 * k)) ** 2))
    linha = np.exp(-(dyl / (0.0006 * k)) ** 2) * (1 - _sstep(0.85, 1.0, u)) * lab_reg
    col[:] = _mix(col, np.array([0.22, 0.10, 0.09]), 0.85 * linha)
    rough[wl > 0.5] = np.minimum(rough[wl > 0.5], 0.42)
    # ---- olhos (globo e pele da órbita), cílios, pálpebras e sobrancelhas
    cx, cy = face["olho"][0], face["olho"][1]
    for sd in (-1, 1):
        ex = (x - sd * cx) * sd          # + = para fora (têmpora)
        ey = y - cy
        perto = (np.abs(ex) < 0.03 * k) & (np.abs(ey) < 0.035 * k) & frente & (pele | olho)
        if not perto.any():
            continue
        up, lo, a = _amendoa(ex, ey, k)
        dentro_x = np.abs(ex) < a
        aberto = perto & dentro_x & (ey < up) & (ey > lo)
        # distância (vertical) às pálpebras para sombras e cílios
        d_up = up - ey
        d_lo = ey - lo
        # esclera
        sc = np.array([0.88, 0.85, 0.82])
        canto = _sstep(0.55, 1.0, np.abs(ex) / a)
        cor_olho = np.tile(sc, (len(x), 1))
        cor_olho = _mix(cor_olho, np.array([0.86, 0.66, 0.62]), 0.45 * canto)   # cantos rosados/úmidos
        # íris (raio 5,7 mm), pupila 2 mm, limbo escuro, fibras radiais
        ix_, iy_ = ex - 0.0002 * k * sd, ey + 0.0002 * k
        ri = np.hypot(ix_, iy_)
        ang = np.arctan2(iy_, ix_)
        R_i, R_p = 0.0057 * k, 0.0021 * k
        fib = ruido(np.stack([ang * 6.0, ri / (0.0012 * k), np.zeros_like(ri)], 1), 1.0, 3)
        fib2 = ruido(np.stack([ang * 18.0, ri / (0.0005 * k), np.ones_like(ri)], 1), 1.0, 4)
        ci = iris[None, :] * (0.72 + 0.42 * fib[:, None] + 0.18 * fib2[:, None])
        ci = _mix(ci, iris * 1.45 + 0.05, 0.35 * np.exp(-((ri - R_p * 1.4) / (0.0009 * k)) ** 2))  # colarete claro
        ci = _mix(ci, iris * 0.35, _sstep(R_i * 0.78, R_i, ri))                                     # limbo
        ci = _mix(ci, np.array([0.03, 0.03, 0.035]), 1 - _sstep(R_p * 0.85, R_p * 1.1, ri))         # pupila
        wi = 1 - _sstep(R_i * 0.97, R_i * 1.06, ri)
        cor_olho = _mix(cor_olho, ci, wi)
        # sombra da pálpebra de cima e dos cílios sobre o olho
        sombra = np.exp(-np.maximum(d_up, 0) / (0.0012 * k))
        cor_olho = cor_olho * (1 - 0.55 * sombra[:, None])
        cor_olho = cor_olho * (1 - 0.25 * np.exp(-np.maximum(d_lo, 0) / (0.0007 * k)))[:, None]
        # reflexo (janela de luz em cima/à esquerda de quem olha)
        hl = np.hypot(ix_ + 0.0016 * k * sd, iy_ - 0.0017 * k)
        cor_olho = _mix(cor_olho, np.array([1.0, 1.0, 1.0]), 0.9 * (1 - _sstep(0.0005 * k, 0.0008 * k, hl)))
        col[aberto] = cor_olho[aberto]
        rough[aberto] = 0.12
        # fora da abertura: pálpebra (pele), mais escura na dobra; no globo vira pele
        palp = perto & ~aberto
        lid = palp & (np.abs(ex) < a * 1.2) & (ey > lo - 0.006 * k) & (ey < up + 0.010 * k)
        pele_c = np.array([0.80, 0.60, 0.48])
        col[palp & olho] = pele_c * 0.97
        rough[palp & olho] = 0.55
        dobra = np.exp(-((ey - (up + 0.0042 * k)) / (0.0012 * k)) ** 2) * (np.abs(ex) < a * 1.05)
        col[:] = _mix(col, col * 0.78, dobra * lid)
        # cílios de cima: faixa escura logo acima da pálpebra, mais grossa para fora, com "fios"
        espessura = 0.0006 * k + 0.0009 * k * _sstep(-0.3, 1.0, ex / a)
        cil = (d_up < 0) & (-d_up < espessura) & (np.abs(ex) < a * 1.02)
        fios = 0.75 + 0.25 * ruido(np.stack([ex / (0.0004 * k), ey / (0.002 * k), np.zeros_like(ex)], 1), 1.0, 7)
        col[:] = _mix(col, np.array([0.05, 0.04, 0.035]), 0.95 * fios * cil * perto)
        # pálpebra de baixo: linha fina, mais clara
        cil2 = (d_lo < 0) & (-d_lo < 0.0005 * k) & (np.abs(ex) < a * 0.95)
        col[:] = _mix(col, np.array([0.35, 0.24, 0.22]), 0.6 * cil2 * perto)
        # sombra da órbita (fundo do olho, junto do nariz)
        orb = perto & pele & ~aberto
        col[orb] *= (1 - 0.07 * np.exp(-(np.hypot(ex / 1.3, ey) / (0.012 * k)) ** 2))[orb, None]
        # sobrancelha: arco acima do olho, fios inclinados para fora
        u2 = (ex + 0.002 * k) / (0.0175 * k)
        yb = cy + 0.0118 * k + 0.0030 * k * np.clip(1 - u2 ** 2, 0, 1) - 0.0018 * k * np.clip(u2, 0, 1)
        esp = (0.0042 * k * (1 - 0.5 * _sstep(-0.4, 1.0, u2)))
        db = (y - yb) / np.maximum(esp, 1e-4)
        band = (1 - _sstep(0.75, 1.15, np.abs(db))) * (1 - _sstep(0.9, 1.08, np.abs(u2))) * (pele & frente)
        band = band * (np.abs(ex) < 0.025 * k)
        # fios: ruído alongado na direção do fio (sobe na ponta de dentro, deita para fora)
        th = 0.9 - 0.75 * np.clip(u2 * 0.5 + 0.5, 0, 1)
        along = ex * np.cos(th) + (y - yb) * np.sin(th)
        across = -ex * np.sin(th) + (y - yb) * np.cos(th)
        fio = ruido(np.stack([along / (0.0025 * k), across / (0.00025 * k), np.full_like(ex, sd)], 1), 1.0, 11)
        dens = np.clip(0.55 + 0.8 * fio, 0, 1) * (0.8 + 0.2 * (1 - _sstep(-1, 1, u2)))
        col[:] = _mix(col, cab * 0.75, 0.92 * band * dens)
    return col, rough


def cabelo(P, lab, col, rough, k, cor_cabelo):
    """Cabelo com fios (variação de tom alongada) e reflexo (rugosidade menor, mais nas pontas de cima)."""
    h = lab == RG.CABELO
    if not h.any():
        return col, rough
    Q = P[h]
    # fios: ruído esticado em y/z (o penteado corre de frente para trás e para cima)
    S = np.stack([Q[:, 0] / (0.0006 * k), Q[:, 1] / (0.004 * k), Q[:, 2] / (0.006 * k)], 1)
    fio = ruido(S, 1.0, 21) * 0.6 + ruido(S * 2.3, 1.0, 22) * 0.4
    tom = fbm(Q, 0.02 * k, 2, 23)
    c = np.asarray(cor_cabelo)[None, :] * (0.70 + 0.55 * fio[:, None]) * (0.85 + 0.3 * tom[:, None])
    # mechas mais claras por cima (luz do sol)
    topo = _sstep(0.4, 1.0, (Q[:, 1] - Q[:, 1].min()) / max(np.ptp(Q[:, 1]), 1e-6))
    c = c * (1 + 0.18 * topo * fio)[:, None]
    col[h] = c
    rough[h] = 0.72 + 0.16 * (1 - fio)
    return col, rough


def raspado(P, lab, col, fade, k, cor_cabelo):
    """Pele do degradê (cabelo raspado): pontinhos de fio curto em vez de cor chapada."""
    s = (lab == RG.PELE) & (fade > 0.02)
    if not s.any():
        return col
    pont = ruido(P[s], 0.00045 * k, 31)
    f = fade[s]
    w = np.clip(f * (0.65 + 0.7 * pont), 0, 0.97)
    col[s] = col[s] * (1 - w[:, None]) + np.asarray(cor_cabelo)[None, :] * 0.9 * w[:, None]
    return col
