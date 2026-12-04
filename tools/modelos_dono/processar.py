#!/usr/bin/env python3
"""Processa os modelos do dono que chegam SEM esqueleto (ex.: exportados do Meshy AI) — Agente 3F.

Para cada arquivo .glb/.gltf/.obj em assets/jogadores_dono/ que NÃO tenha esqueleto (skin):
  1. descobre qual jogador ele é (jogador_N.* pelo nome, campo "arquivo" de um jogador_N.json, ou o próximo número
     livre, guardado em processados/manifesto.json para a ordem não mudar);
  2. normaliza: Y para cima, frente −Z (descoberta pelos pés), pés em y = 0, quadril em x = z = 0, ~1,80 m;
  3. auto-rig: os 19 ossos do contrato por seções transversais e proporções (esqueleto.py);
  4. regiões do uniforme por vincos/degraus da malha (regioes.py): pele, cabelo, camisa, calção, meião, chuteira;
  5. LOD0 (~26 mil tri) por decimação quádrica com peso maior no rosto, mãos e pés; UV (xatlas);
     bake da original de alta → normal map, AO (na cor), cor por região, máscara do uniforme, rugosidade;
  6. LOD1 (~7 mil) e LOD2 (~2 mil) decimados respeitando as costuras de UV (mesmas texturas);
  7. pesos por difusão de calor (pesos.py), até 4 influências, transferidos para os LODs;
  8. grava processados/jogador_N.glb (esqueleto do contrato em pose T/A do arquivo, 3 malhas: jogador_N,
     jogador_N_LOD1, jogador_N_LOD2; material "Uniforme"), as texturas jogador_N_*.png e jogador_N_info.json.
O arquivo original NUNCA é alterado. O jogo (ModelosDono/OwnerModelAdapter) lê processados/jogador_N.glb como um
modelo com esqueleto qualquer: encaixa na pose A do contrato, troca as cores do uniforme pela máscara etc.

Uso:  python3 tools/modelos_dono/processar.py [--dir assets/jogadores_dono] [--forcar] [--so N] [--lista]
Só reprocessa o que mudou (hash do arquivo + do jogador_N.json + versão deste script).
"""
import argparse
import hashlib
import json
import os
import sys
import time

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)

VERSAO = 1
EXT = (".glb", ".gltf", ".obj")
ALVOS = (30000, 7000, 2000)   # LOD0 no máximo 30 mil (decisão do dono)


def log(*a):
    print(*a, flush=True)


def _tem_esqueleto(path):
    """GLB/glTF com 'skins' = já tem esqueleto (o importador do jogo cuida dele)."""
    ext = os.path.splitext(path)[1].lower()
    try:
        if ext == ".glb":
            with open(path, "rb") as fh:
                head = fh.read(20)
                n = int.from_bytes(head[12:16], "little")
                js = json.loads(fh.read(n).decode("utf-8", "replace"))
        elif ext == ".gltf":
            with open(path, encoding="utf-8") as fh:
                js = json.load(fh)
        else:
            return False
        return bool(js.get("skins"))
    except Exception:
        return False


def _sha(path):
    h = hashlib.sha1()
    if os.path.exists(path):
        with open(path, "rb") as fh:
            for blk in iter(lambda: fh.read(1 << 20), b""):
                h.update(blk)
    return h.hexdigest()


def _sha_codigo():
    """Hash do próprio processador (mudou o código → reprocessa)."""
    h = hashlib.sha1()
    for f in sorted(os.listdir(AQUI)):
        if f.endswith(".py"):
            with open(os.path.join(AQUI, f), "rb") as fh:
                h.update(fh.read())
    return h.hexdigest()[:12]


def _ler_json(path):
    try:
        with open(path, encoding="utf-8") as fh:
            j = json.load(fh)
        return j if isinstance(j, dict) else {}
    except Exception:
        return {}


def descobrir(pasta):
    """Lista [(N, caminho_fonte)] dos modelos sem esqueleto e o manifesto atualizado."""
    proc = os.path.join(pasta, "processados")
    man_path = os.path.join(proc, "manifesto.json")
    man = _ler_json(man_path)
    man.setdefault("arquivos", {})          # nome do arquivo → N
    fontes = sorted(f for f in os.listdir(pasta) if f.lower().endswith(EXT) and not f.startswith("."))
    ocupado = {}
    # 1) jogador_N.* com esqueleto ocupam o número (o importador usa direto)
    for f in fontes:
        base = os.path.splitext(f)[0]
        if base.startswith("jogador_") and base[8:].isdigit():
            ocupado.setdefault(int(base[8:]), f)
    # 2) "arquivo" nos jogador_N.json
    por_json = {}
    for n in range(1, 6):
        j = _ler_json(os.path.join(pasta, "jogador_%d.json" % n))
        if j.get("arquivo"):
            por_json[str(j["arquivo"])] = n
    out = []
    for f in fontes:
        p = os.path.join(pasta, f)
        if _tem_esqueleto(p):
            continue
        base = os.path.splitext(f)[0]
        if base.startswith("jogador_") and base[8:].isdigit():
            n = int(base[8:])
        elif f in por_json:
            n = por_json[f]
        elif f in man["arquivos"]:
            n = int(man["arquivos"][f])
        else:
            livres = [k for k in range(1, 6) if k not in ocupado and k not in man["arquivos"].values()
                      and k not in por_json.values()]
            if not livres:
                log("AVISO: %s ignorado — já há 5 modelos" % f)
                continue
            n = livres[0]
        man["arquivos"][f] = n
        ocupado[n] = f
        out.append((n, p))
    return out, man, man_path


def processar(n, fonte, pasta, js, forcar=False):
    import trimesh
    import malha
    import esqueleto as E
    import regioes as RG
    import pesos as PW
    import bake as BK
    import glb as G
    from PIL import Image

    t0 = time.time()
    proc = os.path.join(pasta, "processados")
    os.makedirs(proc, exist_ok=True)
    nome = "jogador_%d" % n
    log("== %s ← %s" % (nome, os.path.basename(fonte)))
    v, f, info_in = malha.carregar(fonte)
    log("  original: %d vértices, %d triângulos%s%s" % (info_in["vertices"], info_in["triangulos"],
        ", cor por vértice" if info_in["tem_cor"] else "", ", UV" if info_in["tem_uv"] else ""))
    if info_in["triangulos"] < 5000:
        raise ValueError("só %d triângulos — não parece o corpo inteiro de um jogador (esperado: malha do Meshy/"
                         "escaneada com dezenas de milhares de triângulos)" % info_in["triangulos"])
    altura = float(js.get("altura_m", 1.80))
    v, ninfo = malha.normalizar(v, altura, js.get("rotacao_y"))
    log("  normalizado: frente no arquivo %s, escala ×%.4f (altura original %.3f)" % (
        ninfo["frente_no_arquivo"], ninfo["escala"], ninfo["altura_original"]))
    hi = trimesh.Trimesh(v, f, process=False)
    import rosto as RO
    rig = E.detect(v)
    ajj = js.get("juntas", {})          # ajuste fino manual das juntas detectadas (metros)
    for k_, val in ajj.items():
        if k_ in E.IDX and isinstance(val, list) and len(val) == 3:
            rig["joints"][E.IDX[k_]] += np.array(val, dtype=float)
    # (recalcula pontas que dependem das juntas)
    for i in range(19):
        ch = [c for c in range(19) if E.PARENTS[c] == i]
        if ch and i not in (E.IDX["Head"],):
            rig["tips"][i] = rig["joints"][ch[0]]
    if float(js.get("curvar_dedos", 38.0)) > 0:
        v = malha.curvar_dedos(v, rig, float(js.get("curvar_dedos", 38.0)), log=log)
        hi = trimesh.Trimesh(v, f, process=False)
    t1 = time.time()
    lab, rinfo = RG.segmentar(v, f, rig, js.get("regioes"), log)
    fade = BK.degrade_cabelo(v, lab, rig)
    # textura do arquivo (Meshy exportado com cor): usada no rosto/pele/cabelo; sem ela, rosto procedural +
    # globos oculares de verdade nas órbitas
    hi_uv, hi_tex = info_in.get("uv"), info_in.get("textura")
    face = None
    g_v = g_f = None
    if hi_tex is None and js.get("rosto", True) is not False:
        face = RO.detectar(v, f, lab, rig, log=log)
        if face is not None and js.get("globos_oculares", True) is not False:
            g_v, g_f, _ = RO.globos(face, subdiv=3)
            nv = len(v)
            v = np.concatenate([v, g_v])
            f = np.concatenate([f, g_f + nv])
            lab = np.concatenate([lab, np.full(len(g_v), RO.OLHO, dtype=lab.dtype)])
            fade = np.concatenate([fade, np.zeros(len(g_v))])
            hi = trimesh.Trimesh(v, f, process=False)
            log("  globos oculares: 2 × %d tri" % (len(g_f) // 2))
    log("  regiões em %.1f s: %s" % (time.time() - t1, json.dumps({k: rinfo[k] for k in rinfo
                                                                     if k != "vertices_por_regiao"})))
    # --- LOD0: decimação ponderada (rosto, mãos e pés mais densos)
    J = rig["joints"]
    q = np.ones(len(v))
    q[v[:, 1] > rig["neck_min_y"]] = 6.0
    for s in "LR":
        ax = rig["arms"][1 if s == "R" else -1]["axis"]
        q[((v - J[E.IDX["Hand" + s]]) @ ax) > -0.02] = 4.0
    q[v[:, 1] < 0.075 * rig["H"]] = 2.5
    # articulações (ombro, cotovelo, quadril, joelho): mais anéis de aresta para dobrar sem amassar
    for b in ("UpperArmL", "UpperArmR", "ForearmL", "ForearmR", "ThighL", "ThighR", "ShinL", "ShinR"):
        perto = np.linalg.norm(v - J[E.IDX[b]], axis=1) < 0.07
        q[perto] = np.maximum(q[perto], 2.0)
    # bordas entre peças (gola, bainhas, topo do meião, linha do cabelo): mais densas para a borda não serrilhar
    from scipy.spatial import cKDTree
    e_ = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    bnd = np.unique(e_[lab[e_[:, 0]] != lab[e_[:, 1]]].ravel())
    if len(bnd):
        db_, _ = cKDTree(v[bnd]).query(v, distance_upper_bound=0.008)
        q[np.isfinite(db_)] = np.maximum(q[np.isfinite(db_)], 4.0)
    alvo0 = min(int(js.get("triangulos_lod0", ALVOS[0])), ALVOS[0])   # teto de 30 mil (celular)
    t1 = time.time()
    corpo = lab != RO.OLHO
    if g_v is not None:
        # decima só o corpo; os globos entram inteiros (versão mais leve) e ficam 100 % no osso Head
        nb = int(corpo.sum())
        v0, f0 = malha.decimar(v[:nb], f[:len(f) - len(g_f)], alvo0 - 640, q[:nb])
        gv2, gf2, _ = RO.globos(face, subdiv=2)
        f0 = np.concatenate([f0, gf2 + len(v0)])
        v0 = np.concatenate([v0, gv2])
        olho0 = np.zeros(len(v0), dtype=bool)
        olho0[-len(gv2):] = True
    else:
        v0, f0 = malha.decimar(v, f, alvo0, q)
        olho0 = np.zeros(len(v0), dtype=bool)
    log("  LOD0: %d tri, %d vértices (%.1f s)" % (len(f0), len(v0), time.time() - t1))
    n0 = malha.normais_suaves(v0, f0)
    # --- pesos (difusão de calor) no LOD0 soldado
    t1 = time.time()
    W0 = PW.calor(v0, f0, rig, log=log)
    if olho0.any():
        W0[olho0] = 0.0
        W0[olho0, E.IDX["Head"]] = 1.0
    log("  pesos em %.1f s" % (time.time() - t1))
    # --- UV + tangentes
    R = int(js.get("textura_max", 2048))
    R = 2048 if R > 2048 else max(512, R)
    # cabeça com ~2,2× a escala no atlas (rosto/olhos/cabelo com ~5× mais texels)
    hk = float(js.get("escala_uv_cabeca", 2.2))
    ty_ = np.clip((v0[:, 1] - (rig["neck_min_y"] - 0.01)) / 0.05, 0, 1)
    esc = 1.0 + (hk - 1.0) * ty_ * ty_ * (3 - 2 * ty_)
    vmap, fsplit, uv = BK.uv_atlas(v0, f0, R, escala=esc, centro=J[E.IDX["Head"]])
    p0s, n0s = v0[vmap], n0[vmap]
    tan0 = BK.tangentes(p0s, n0s, uv, fsplit)
    log("  UV: %d vértices com costuras" % len(vmap))
    # --- AO na original + bake
    t1 = time.time()
    hi_ao = BK.ao_vertices(hi)
    log("  AO da original em %.1f s" % (time.time() - t1))
    t1 = time.time()
    tex = BK.bake({"p": p0s, "n": n0s, "uv": uv, "tan": tan0, "f": fsplit, "hi_ao": hi_ao, "hi_fade": fade,
                   "rosto": face, "cor_cabelo": tuple(js.get("cor_cabelo", BK.CORES[RG.CABELO])),
                   "iris": js.get("cor_olhos"), "barba": float(js.get("barba", 0.06)), "hi_uv": hi_uv, "hi_tex": hi_tex},
                  hi, lab, rig, R=R, R_mask=R, R_rough=max(128, R // 2), log=log)
    log("  bake em %.1f s" % (time.time() - t1))

    def png(img, path, mode):
        a = np.clip(img * 255.0 + 0.5, 0, 255).astype(np.uint8)
        Image.fromarray(a, mode).save(path, optimize=True)
    # a cor e a máscara ficam em sRGB 8 bits; o normal map em linear
    png(tex["albedo"], os.path.join(proc, nome + "_albedo.png"), "RGB")
    png(tex["normal"], os.path.join(proc, nome + "_normal.png"), "RGB")
    png(tex["orm"], os.path.join(proc, nome + "_orm.png"), "RGB")
    png(tex["mascara"], os.path.join(proc, nome + "_mascara.png"), "RGBA")
    # --- LOD1 / LOD2 (mesmas UV/texturas)
    wuv0 = uv[fsplit]                         # F×3×2
    lods = [(p0s, n0s, tan0, uv, fsplit, PW.compactar(W0[vmap]))]
    for alvo in ALVOS[1:]:
        vl, fl, wl = malha.decimar_com_uv(v0, f0, wuv0, alvo)
        nl = malha.normais_suaves(vl, fl)
        # separa vértices por (posição, uv)
        key = np.concatenate([fl.reshape(-1, 1).astype(np.float64), np.round(wl.reshape(-1, 2) * 65536)], 1)
        uniq, inv = np.unique(key, axis=0, return_inverse=True)
        inv = inv.reshape(-1)
        vid = uniq[:, 0].astype(np.int64)
        uvl = uniq[:, 1:] / 65536.0
        fs = inv.reshape(-1, 3)
        pl, nls = vl[vid], nl[vid]
        tl = BK.tangentes(pl, nls, uvl, fs)
        Wl = PW.transferir(vl, v0, f0, W0)[vid]
        lods.append((pl, nls, tl, uvl, fs, PW.compactar(Wl)))
        log("  LOD%d: %d tri, %d vértices" % (len(lods) - 1, len(fs), len(pl)))
    # --- GLB
    g = G.Gltf()
    ta = g.textura(nome + "_albedo.png")
    tn = g.textura(nome + "_normal.png")
    tm = g.textura(nome + "_orm.png")
    mat = g.material("Uniforme", albedo=ta, normal=tn, mr=tm)
    arm, skin = g.esqueleto(E.BONES, E.PARENTS, J)
    roots = [arm]
    for li, (pp, nn, tt, uu, ff, (ji, jw)) in enumerate(lods):
        nm = nome if li == 0 else "%s_LOD%d" % (nome, li)
        mesh = g.malha(nm, pp, nn, tt, uu, ji, jw, ff, mat)
        roots.append(g.no_malha(nm, mesh, skin))
    info = {
        "versao_processador": VERSAO, "fonte": os.path.basename(fonte),
        "original": {k_: v_ for k_, v_ in info_in.items() if k_ not in ("uv", "textura")},
        "rosto": ({"olhos": [round(float(x), 4) for x in face["olho"]], "boca_y": round(face["boca_y"], 4),
                   "nariz": [round(float(x), 4) for x in face["nariz"]]} if face is not None else None),
        "normalizacao": ninfo, "altura_m": altura,
        "juntas": {b: [round(float(x), 4) for x in J[i]] for i, b in enumerate(E.BONES)},
        "regioes": rinfo, "triangulos_lod": [int(len(l[4])) for l in lods],
        "vertices_lod": [int(len(l[0])) for l in lods], "textura": R, "cobertura_uv": round(tex["cobertura"], 3),
        "segundos": round(time.time() - t0, 1),
    }
    g.salvar(os.path.join(proc, nome + ".glb"), roots, extras={"processado_por": "tools/modelos_dono (3F)",
                                                                   "fonte": os.path.basename(fonte)})
    with open(os.path.join(proc, nome + "_info.json"), "w", encoding="utf-8") as fh:
        json.dump(info, fh, ensure_ascii=False, indent=1)
    log("  OK em %.1f s → %s" % (time.time() - t0, os.path.join(proc, nome + ".glb")))
    return info


def _skip_import(path):
    """Marca o arquivo ORIGINAL como "não importar" no Godot (o jogo usa o processado; o original fica fora do
    build e não pesa na importação)."""
    imp = path + ".import"
    txt = "[remap]\n\nimporter=\"skip\"\n"
    try:
        if os.path.exists(imp) and open(imp, encoding="utf-8").read().find('importer="skip"') >= 0:
            return False
        with open(imp, "w", encoding="utf-8") as fh:
            fh.write(txt)
        return True
    except OSError:
        return False


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--dir", default=os.path.join(AQUI, "..", "..", "assets", "jogadores_dono"))
    ap.add_argument("--forcar", action="store_true", help="reprocessa mesmo sem mudanças")
    ap.add_argument("--so", type=int, default=0, help="só o jogador N")
    ap.add_argument("--lista", action="store_true", help="só mostra o que seria processado")
    a = ap.parse_args()
    pasta = os.path.normpath(a.dir)
    if not os.path.isdir(pasta):
        log("PROCESSAR: pasta %s não existe" % pasta)
        return 0
    itens, man, man_path = descobrir(pasta)
    feitos = 0
    erros = 0
    man.setdefault("hashes", {})
    for n, fonte in itens:
        if a.so and n != a.so:
            continue
        js = _ler_json(os.path.join(pasta, "jogador_%d.json" % n))
        js_proc = {k: v for k, v in js.items() if k not in ("nome", "apelido", "name", "nickname")}
        h = "%s|%s|%d|%s" % (_sha(fonte), hashlib.sha1(json.dumps(js_proc, sort_keys=True).encode()).hexdigest(),
                             VERSAO, _sha_codigo())
        saida = os.path.join(pasta, "processados", "jogador_%d.glb" % n)
        if a.lista:
            log("jogador_%d ← %s (%s)" % (n, os.path.basename(fonte),
                "em dia" if man["hashes"].get(str(n)) == h and os.path.exists(saida) else "precisa processar"))
            continue
        if js.get("auto_rig") is False:
            log("jogador_%d: \"auto_rig\": false no JSON — ignorado" % n)
            continue
        if not a.forcar and man["hashes"].get(str(n)) == h and os.path.exists(saida):
            log("jogador_%d em dia (%s)" % (n, os.path.basename(fonte)))
            continue
        try:
            processar(n, fonte, pasta, js)
            man["hashes"][str(n)] = h
            if _skip_import(fonte):
                log("  %s marcado para o Godot NÃO importar (o jogo usa o processado)" % os.path.basename(fonte))
            feitos += 1
        except Exception as e:      # um modelo ruim não pode travar os outros
            import traceback
            traceback.print_exc()
            log("ERRO: jogador_%d (%s): %s" % (n, os.path.basename(fonte), e))
            erros += 1
    if itens and not a.lista:
        os.makedirs(os.path.dirname(man_path), exist_ok=True)
        with open(man_path, "w", encoding="utf-8") as fh:
            json.dump(man, fh, ensure_ascii=False, indent=1, sort_keys=True)
    log("PROCESSAR: %d processado(s), %d em dia, %d erro(s)" % (feitos, len(itens) - feitos - erros, erros))
    return 1 if erros else 0


if __name__ == "__main__":
    sys.exit(main())
