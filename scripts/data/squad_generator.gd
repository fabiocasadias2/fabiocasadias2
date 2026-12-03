class_name SquadGenerator
extends RefCounted
## Geração determinística de jogadores, elencos, base, seleções, técnicos e olheiros.
## Mesmo (time, ano, seed do mundo) => mesmo elenco. Tudo em Dictionary serializável (PlayerData do contrato).
##
##   var squad := SquadGenerator.generate_squad(GameData.get_team("BRA_RNC"), 2026)
##   var youth := SquadGenerator.generate_youth(team, 2026, 14)
##   var p := SquadGenerator.generate_player(rng, {"position": "CA", "overall": 70, "age": 19, "nationality": "BRA"})

## Composição-base do elenco (25). Depois sorteamos +/- jogadores para ficar entre 23 e 28.
const SQUAD_TEMPLATE: Array = [["GOL", 3], ["LD", 2], ["ZAG", 4], ["LE", 2], ["VOL", 2], ["MC", 3], ["MEI", 2], ["PD", 2], ["PE", 2], ["CA", 3]]
const EXTRA_POSITIONS: Array[String] = ["ZAG", "MC", "CA", "VOL", "MD", "ME", "SA", "ALD", "ALE", "PD", "PE", "MEI"]
## Quantos titulares típicos por posição (para a curva de qualidade).
const STARTERS: Dictionary = {"GOL": 1, "LD": 1, "ZAG": 2, "LE": 1, "VOL": 1, "MC": 2, "MEI": 1, "PD": 1, "PE": 1, "CA": 1,
	"MD": 0, "ME": 0, "SA": 0, "ALD": 0, "ALE": 0}
const CLASSIC_NUMBERS: Dictionary = {"GOL": [1, 12, 23], "LD": [2, 22], "ZAG": [3, 4, 14, 15], "LE": [6, 16], "VOL": [5, 15],
	"MC": [8, 18, 20], "MEI": [10, 20], "PD": [7, 17], "PE": [11, 19], "CA": [9, 19, 21], "MD": [7, 17], "ME": [11, 19],
	"SA": [10, 21], "ALD": [2, 22], "ALE": [6, 16]}
const ALT_CANDIDATES: Dictionary = {"LD": ["LE", "ALD", "ZAG"], "LE": ["LD", "ALE", "ZAG"], "ALD": ["LD", "MD"], "ALE": ["LE", "ME"],
	"ZAG": ["VOL", "LD", "LE"], "VOL": ["MC", "ZAG"], "MC": ["VOL", "MEI", "MD", "ME"], "MEI": ["MC", "SA", "PD", "PE"],
	"MD": ["PD", "ME", "ALD", "MC"], "ME": ["PE", "MD", "ALE", "MC"], "PD": ["PE", "MD", "SA"], "PE": ["PD", "ME", "SA"],
	"SA": ["CA", "MEI", "PD", "PE"], "CA": ["SA"], "GOL": []}
const HEIGHT_BASE: Dictionary = {"GOL": 189, "ZAG": 186, "CA": 183, "VOL": 181, "MC": 178, "LD": 176, "LE": 176, "ALD": 175,
	"ALE": 175, "MEI": 175, "MD": 175, "ME": 175, "SA": 176, "PD": 174, "PE": 174}

## Perfis: deslocamento de cada atributo em relação ao overall alvo (ausentes = -12).
const PROFILES: Dictionary = {
	"CA": {"finalizacao": 6, "posicionamento": 5, "cabeceio": 2, "forca_chute": 4, "controle_bola": 1, "reacao": 3, "compostura": 2,
		"velocidade": 0, "aceleracao": 1, "forca": 2, "drible": -2, "passe_curto": -6, "visao": -9, "chute_longe": -1, "penalti": 0,
		"curva": -6, "cobranca_falta": -12, "marcacao": -38, "desarme": -40, "carrinho": -42, "interceptacao": -34,
		"agressividade": -12, "folego": -6, "agilidade": -2, "equilibrio": -4, "impulsao": 1, "cruzamento": -14, "passe_longo": -16},
	"SA": {"finalizacao": 3, "posicionamento": 4, "controle_bola": 4, "drible": 2, "passe_curto": 0, "visao": -1, "reacao": 2,
		"aceleracao": 2, "chute_longe": 0, "agilidade": 2, "compostura": 1, "velocidade": 0, "forca_chute": 0, "curva": -2,
		"cobranca_falta": -6, "cabeceio": -8, "forca": -6, "marcacao": -36, "desarme": -38, "carrinho": -42, "interceptacao": -30,
		"passe_longo": -10, "cruzamento": -8, "folego": -4, "equilibrio": 0, "impulsao": -6, "agressividade": -12, "penalti": -2},
	"PD": {"velocidade": 5, "aceleracao": 5, "drible": 4, "controle_bola": 3, "finalizacao": -2, "cruzamento": -2, "agilidade": 4,
		"passe_curto": -3, "posicionamento": -2, "reacao": 0, "chute_longe": -4, "curva": -2, "equilibrio": 1, "folego": -2,
		"visao": -6, "forca": -12, "cabeceio": -18, "marcacao": -34, "desarme": -36, "carrinho": -40, "interceptacao": -30,
		"passe_longo": -12, "forca_chute": -4, "compostura": -4, "impulsao": -8, "agressividade": -14, "cobranca_falta": -8, "penalti": -6},
	"MD": {"cruzamento": 3, "drible": 2, "controle_bola": 2, "passe_curto": 2, "velocidade": 2, "aceleracao": 2, "visao": -1,
		"folego": 2, "reacao": 0, "posicionamento": -3, "agilidade": 1, "finalizacao": -8, "passe_longo": -4, "chute_longe": -6,
		"curva": -2, "marcacao": -20, "desarme": -20, "interceptacao": -16, "carrinho": -26, "cabeceio": -16, "forca": -10,
		"compostura": -4, "impulsao": -8, "equilibrio": 0, "agressividade": -10, "cobranca_falta": -8, "penalti": -10, "forca_chute": -6},
	"MEI": {"passe_curto": 4, "visao": 5, "controle_bola": 5, "drible": 3, "posicionamento": -1, "chute_longe": 0, "finalizacao": -3,
		"agilidade": 1, "reacao": 1, "compostura": 1, "curva": 1, "cobranca_falta": -2, "passe_longo": -2, "velocidade": -4,
		"aceleracao": -2, "folego": -6, "forca": -12, "cabeceio": -18, "marcacao": -30, "desarme": -30, "interceptacao": -24,
		"carrinho": -36, "cruzamento": -6, "equilibrio": -2, "impulsao": -12, "agressividade": -14, "penalti": -4, "forca_chute": -4},
	"MC": {"passe_curto": 4, "passe_longo": 2, "visao": 2, "controle_bola": 2, "drible": -2, "reacao": 1, "folego": 2,
		"interceptacao": -4, "chute_longe": -2, "compostura": 1, "desarme": -6, "posicionamento": -6, "marcacao": -8, "carrinho": -14,
		"finalizacao": -12, "velocidade": -6, "aceleracao": -5, "agilidade": -4, "forca": -6, "cabeceio": -14, "cruzamento": -8,
		"curva": -6, "cobranca_falta": -10, "equilibrio": -4, "impulsao": -10, "agressividade": -6, "penalti": -10, "forca_chute": -6},
	"VOL": {"interceptacao": 4, "desarme": 3, "marcacao": 2, "passe_curto": 2, "passe_longo": 0, "folego": 3, "forca": 2,
		"controle_bola": -2, "reacao": 1, "visao": -4, "agressividade": 2, "compostura": 0, "carrinho": -2, "cabeceio": -6,
		"velocidade": -8, "aceleracao": -8, "agilidade": -8, "drible": -10, "finalizacao": -24, "posicionamento": -20,
		"chute_longe": -10, "curva": -14, "cobranca_falta": -16, "cruzamento": -14, "impulsao": -6, "equilibrio": -4, "penalti": -16,
		"forca_chute": -8},
	"ZAG": {"marcacao": 4, "desarme": 4, "carrinho": 2, "interceptacao": 2, "cabeceio": 4, "forca": 4, "reacao": 0, "velocidade": -6,
		"compostura": -2, "passe_curto": -8, "impulsao": 2, "agressividade": 2, "aceleracao": -8, "agilidade": -12, "drible": -26,
		"controle_bola": -18, "finalizacao": -36, "posicionamento": -34, "visao": -18, "passe_longo": -12, "chute_longe": -26,
		"curva": -30, "cobranca_falta": -32, "cruzamento": -24, "folego": -6, "equilibrio": -6, "penalti": -28, "forca_chute": -14},
	"LD": {"velocidade": 3, "aceleracao": 2, "folego": 4, "cruzamento": 1, "marcacao": 0, "desarme": 2, "interceptacao": 0,
		"passe_curto": -2, "controle_bola": -3, "drible": -6, "reacao": -1, "carrinho": -2, "agilidade": -2, "forca": -6,
		"cabeceio": -10, "visao": -10, "passe_longo": -8, "finalizacao": -26, "posicionamento": -20, "chute_longe": -18, "curva": -14,
		"cobranca_falta": -20, "compostura": -6, "equilibrio": -2, "impulsao": -6, "agressividade": -4, "penalti": -20, "forca_chute": -12},
	"ALD": {"velocidade": 3, "aceleracao": 3, "folego": 5, "cruzamento": 3, "drible": 0, "controle_bola": 0, "passe_curto": 0,
		"marcacao": -6, "desarme": -4, "interceptacao": -4, "reacao": 0, "agilidade": 0, "forca": -8, "cabeceio": -12, "visao": -6,
		"passe_longo": -6, "finalizacao": -18, "posicionamento": -12, "chute_longe": -14, "curva": -10, "cobranca_falta": -16,
		"carrinho": -10, "compostura": -6, "equilibrio": -2, "impulsao": -8, "agressividade": -8, "penalti": -16, "forca_chute": -10},
}
const PROFILE_ALIAS: Dictionary = {"LE": "LD", "ALE": "ALD", "ME": "MD", "PE": "PD"}

## Arquétipos por posição: [nome, peso, deslocamentos].
const ARCHETYPES: Dictionary = {
	"CA": [["pivo", 3, {"forca": 8, "cabeceio": 8, "impulsao": 5, "velocidade": -8, "aceleracao": -8, "drible": -4}],
		["velocista", 3, {"velocidade": 8, "aceleracao": 8, "agilidade": 4, "forca": -6, "cabeceio": -6}],
		["matador", 3, {"finalizacao": 3, "posicionamento": 3, "compostura": 4}], ["completo", 3, {}]],
	"SA": [["falso_nove", 2, {"visao": 6, "passe_curto": 5, "finalizacao": -3}], ["completo", 3, {}]],
	"PD": [["driblador", 3, {"drible": 5, "agilidade": 5, "controle_bola": 3, "forca": -4}],
		["velocista", 3, {"velocidade": 6, "aceleracao": 6, "drible": -2}],
		["finalizador", 2, {"finalizacao": 6, "chute_longe": 5, "cruzamento": -5}],
		["garcom", 2, {"cruzamento": 7, "passe_curto": 4, "finalizacao": -5}]],
	"MD": [["ala_ofensivo", 2, {"cruzamento": 5, "velocidade": 3}], ["construtor", 2, {"passe_curto": 4, "visao": 4, "velocidade": -3}]],
	"MEI": [["classico", 3, {"visao": 5, "passe_curto": 3, "velocidade": -5}],
		["chutador", 2, {"chute_longe": 8, "curva": 6, "cobranca_falta": 8}], ["driblador", 2, {"drible": 6, "agilidade": 4}]],
	"MC": [["box_to_box", 3, {"folego": 8, "desarme": 6, "interceptacao": 4, "visao": -4}],
		["armador", 3, {"visao": 6, "passe_longo": 6, "desarme": -4}],
		["chegada", 2, {"finalizacao": 8, "chute_longe": 6, "posicionamento": 6}]],
	"VOL": [["destruidor", 3, {"desarme": 5, "agressividade": 8, "forca": 5, "passe_longo": -6}],
		["construtor", 3, {"passe_curto": 5, "passe_longo": 6, "visao": 5, "desarme": -3}]],
	"ZAG": [["rapido", 2, {"velocidade": 10, "aceleracao": 8, "forca": -4}],
		["aereo", 3, {"cabeceio": 6, "impulsao": 6, "forca": 4, "velocidade": -6}],
		["construtor", 2, {"passe_curto": 10, "passe_longo": 10, "compostura": 6, "controle_bola": 6}], ["classico", 3, {}]],
	"LD": [["ofensivo", 3, {"cruzamento": 6, "drible": 6, "marcacao": -6}], ["defensivo", 2, {"marcacao": 5, "desarme": 4, "cruzamento": -6}]],
	"ALD": [["ofensivo", 3, {"cruzamento": 6, "drible": 5, "marcacao": -5}], ["completo", 2, {}]],
	"GOL": [["reflexo", 3, {"gol_reflexo": 4, "gol_mergulho": 3, "gol_posicionamento": -3}],
		["libero", 2, {"gol_reposicao": 10, "passe_curto": 18, "velocidade": 12}], ["seguro", 3, {"gol_manejo": 4, "gol_posicionamento": 3}]],
}
const MANAGER_STYLES: Array[String] = ["ofensivo", "equilibrado", "defensivo", "posse_de_bola", "contra_ataque", "pressao_alta"]
const STYLE_NAMES: Dictionary = {"ofensivo": "Ofensivo", "equilibrado": "Equilibrado", "defensivo": "Defensivo",
	"posse_de_bola": "Posse de bola", "contra_ataque": "Contra-ataque", "pressao_alta": "Pressão alta"}


# =========================================================================================== utilitários

static func _wpick(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var keys: Array = weights.keys()
	var ws: Array = weights.values()
	var v: Variant = RngUtil.weighted_pick(rng, keys, ws)
	return str(v) if v != null else ""


static func _pool_for(rng: RandomNumberGenerator, country: Dictionary) -> Dictionary:
	var pools: Array = country.get("name_pools", [])
	var pid: String = str(country.get("name_pool", "pt_br"))
	if pools.size() > 1:
		var ids: Array = []
		var ws: Array = []
		for e: Dictionary in pools:
			ids.append(e["pool"])
			ws.append(e["weight"])
		pid = str(RngUtil.weighted_pick(rng, ids, ws))
	var pool: Dictionary = GameData.name_pool(pid)
	if pool.is_empty():
		pool = GameData.name_pool("pt_br")
	return pool


## Nome {first_name, last_name, display_name} a partir do pool.
static func make_name(rng: RandomNumberGenerator, pool: Dictionary) -> Dictionary:
	var firsts: Array = pool.get("first", ["João"])
	var lasts: Array = pool.get("last", ["Silva"])
	var first: String = str(RngUtil.pick(rng, firsts))
	var last: String = str(RngUtil.pick(rng, lasts))
	var full_last: String = last
	if rng.randf() < float(pool.get("double_last_chance", 0.0)):
		var l2: String = str(RngUtil.pick(rng, lasts))
		if l2 != last:
			full_last = last + " " + l2
	var display: String = last
	if str(pool.get("display", "last")) == "brasileiro":
		var r: float = rng.randf()
		var nc: float = float(pool.get("nickname_chance", 0.2))
		var nicks: Array = pool.get("nicknames", [])
		if r < nc and not nicks.is_empty():
			display = str(RngUtil.pick(rng, nicks))
		elif r < nc + 0.38:
			display = first
		elif r < nc + 0.62:
			display = first + " " + last
		else:
			display = last
	return {"first_name": first, "last_name": full_last, "display_name": display}


static func _country(id: String) -> Dictionary:
	var c: Dictionary = GameData.get_country(id)
	if c.is_empty():
		c = {"id": id, "name_pool": "pt_br", "name_pools": []}
	return c


# =========================================================================================== aparência

static func make_appearance(rng: RandomNumberGenerator, pool: Dictionary, country: Dictionary, age: int, pos: String,
		height_cm: int, weight_kg: int, team_color: String = "") -> Dictionary:
	var skin_w: Array = country.get("skin_tone_weights", pool.get("skin_tone_weights", [1, 1, 1, 1, 1, 1, 1, 1, 1, 1]))
	# pools de outra origem (ex.: francês de origem africana) usam o tom do pool, não o do país
	if str(pool.get("id", "")) != str(country.get("name_pool", "")) and pool.has("skin_tone_weights"):
		skin_w = pool["skin_tone_weights"]
	var tones: Array = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
	var skin: int = int(RngUtil.weighted_pick(rng, tones, skin_w))
	var tex_w: Dictionary = (country.get("hair_texture_weights", pool.get("hair_texture_weights", {"liso": 1})) as Dictionary).duplicate()
	if skin >= 7:
		tex_w["crespo"] = float(tex_w.get("crespo", 1)) * 3.0 + 10.0
		tex_w["cacheado"] = float(tex_w.get("cacheado", 1)) * 1.5
		tex_w["liso"] = float(tex_w.get("liso", 1)) * 0.15
	elif skin <= 2:
		tex_w["crespo"] = float(tex_w.get("crespo", 0)) * 0.3
	var texture: String = _wpick(rng, tex_w)
	var style: String = _wpick(rng, AppearanceIds.HAIR_STYLE_WEIGHTS.get(texture, AppearanceIds.HAIR_STYLE_WEIGHTS["liso"]))
	var hair_w: Dictionary = country.get("hair_color_weights", pool.get("hair_color_weights", {"preto": 1}))
	if str(pool.get("id", "")) != str(country.get("name_pool", "")):
		hair_w = pool.get("hair_color_weights", hair_w)
	var hair_id: String = _wpick(rng, hair_w)
	if age >= 33 and rng.randf() < 0.14:
		hair_id = "grisalho"
	if rng.randf() < 0.025:
		hair_id = ["tingido_loiro", "tingido_azul", "tingido_vermelho"][rng.randi_range(0, 2)]
	var eye_id: String = _wpick(rng, pool.get("eye_color_weights", {"castanho": 1}))
	var beard: String = "nenhuma"
	var pid: String = str(pool.get("id", ""))
	if age >= 20:
		var bw: Dictionary = {"nenhuma": 34, "rala": 12, "cavanhaque": 7, "bigode": 3, "barba_curta": 22, "barba_cheia": 12,
			"barba_lenhador": 3, "costeletas": 2, "contorno": 5}
		if pid == "ja" or pid == "ko":
			bw = {"nenhuma": 78, "rala": 12, "cavanhaque": 4, "barba_curta": 4, "contorno": 2}
		beard = _wpick(rng, bw)
	elif age >= 17 and rng.randf() < 0.2:
		beard = "rala"
	var bmi: float = float(weight_kg) / pow(float(height_cm) / 100.0, 2.0)
	var build: String = "magro" if bmi < 22.2 else ("forte" if bmi > 24.6 else "atletico")
	var boots: Dictionary = AppearanceIds.BOOTS[rng.randi_range(0, AppearanceIds.BOOTS.size() - 1)]
	var boots_color: String = str(boots["color"])
	if team_color != "" and rng.randf() < 0.15:
		boots_color = team_color
	var acc: Array = []
	if pos == "GOL":
		acc.append("luvas_goleiro")
	if rng.randf() < 0.12:
		acc.append("munhequeira")
	if rng.randf() < 0.14:
		acc.append("tatuagem_braco")
	if rng.randf() < 0.05:
		acc.append("caneleira_alta")
	return {
		"skin_tone": skin, "hair_style": style, "hair_texture": texture,
		"hair_color": AppearanceIds.hair_color_hex(hair_id), "hair_color_id": hair_id,
		"face": str(AppearanceIds.FACES[rng.randi_range(0, AppearanceIds.FACES.size() - 1)]["id"]),
		"eye_color": AppearanceIds.eye_color_hex(eye_id), "eye_color_id": eye_id,
		"brows": str(AppearanceIds.BROWS[rng.randi_range(0, AppearanceIds.BROWS.size() - 1)]["id"]),
		"beard": beard,
		"nose": str(AppearanceIds.NOSES[rng.randi_range(0, AppearanceIds.NOSES.size() - 1)]["id"]),
		"boots": str(boots["id"]), "boots_color": boots_color, "body_build": build, "height_cm": height_cm,
		"accessories": acc,
	}


# =========================================================================================== atributos

static func make_attributes(rng: RandomNumberGenerator, pos: String, target: int, height_cm: int) -> Dictionary:
	var attrs: Dictionary = {}
	var t: float = float(target)
	if pos == "GOL":
		for a: String in Consts.ATTRIBUTES:
			attrs[a] = clampi(roundi(t - 38.0 + rng.randfn(0.0, 7.0)), 12, 70)
		attrs["gol_reflexo"] = roundi(t + 2.0 + rng.randfn(0.0, 3.0))
		attrs["gol_mergulho"] = roundi(t + 1.0 + rng.randfn(0.0, 3.0))
		attrs["gol_manejo"] = roundi(t + rng.randfn(0.0, 3.0))
		attrs["gol_posicionamento"] = roundi(t + 1.0 + rng.randfn(0.0, 3.0))
		attrs["gol_reposicao"] = roundi(t - 6.0 + rng.randfn(0.0, 5.0))
		attrs["reacao"] = roundi(t - 2.0 + rng.randfn(0.0, 3.0))
		attrs["impulsao"] = roundi(t - 8.0 + rng.randfn(0.0, 5.0))
		attrs["forca"] = roundi(t - 14.0 + rng.randfn(0.0, 6.0))
		attrs["compostura"] = roundi(t - 10.0 + rng.randfn(0.0, 6.0))
		attrs["passe_curto"] = roundi(t - 28.0 + rng.randfn(0.0, 6.0))
		attrs["passe_longo"] = roundi(t - 26.0 + rng.randfn(0.0, 6.0))
		attrs["equilibrio"] = roundi(t - 22.0 + rng.randfn(0.0, 6.0))
	else:
		var prof: Dictionary = PROFILES[PROFILE_ALIAS.get(pos, pos)]
		for a: String in Consts.ATTRIBUTES:
			if a.begins_with("gol_"):
				attrs[a] = rng.randi_range(6, 16)
				continue
			attrs[a] = roundi(t + float(prof.get(a, -12)) + rng.randfn(0.0, 4.0))
	# arquétipo
	var arch_list: Array = ARCHETYPES.get(PROFILE_ALIAS.get(pos, pos), [])
	var arch_name: String = ""
	if not arch_list.is_empty():
		var ws: Array = []
		for e: Array in arch_list:
			ws.append(e[1])
		var chosen: Array = RngUtil.weighted_pick(rng, arch_list, ws)
		arch_name = str(chosen[0])
		var mods: Dictionary = chosen[2]
		for k: String in mods:
			attrs[k] = int(attrs[k]) + int(mods[k])
	# especialistas em bola parada
	if pos != "GOL":
		if rng.randf() < 0.08:
			attrs["cobranca_falta"] = int(attrs["cobranca_falta"]) + 14
			attrs["curva"] = int(attrs["curva"]) + 10
		if rng.randf() < 0.08:
			attrs["penalti"] = int(attrs["penalti"]) + 12
			attrs["compostura"] = int(attrs["compostura"]) + 4
	# coerência com a altura
	var dh: float = float(height_cm - 180)
	if pos != "GOL":
		attrs["cabeceio"] = roundi(float(attrs["cabeceio"]) + dh * 0.35)
		attrs["impulsao"] = roundi(float(attrs["impulsao"]) + dh * 0.2)
	attrs["agilidade"] = roundi(float(attrs["agilidade"]) - dh * 0.3)
	attrs["equilibrio"] = roundi(float(attrs["equilibrio"]) - dh * 0.25)
	attrs["forca"] = roundi(float(attrs["forca"]) + dh * 0.3)
	for a: String in Consts.ATTRIBUTES:
		attrs[a] = clampi(int(attrs[a]), 10, 99)
	# normaliza para bater o overall alvo (ajusta só os atributos que pesam)
	var w: Dictionary = Ratings.weights_for(pos)
	for i: int in 4:
		var cur: int = Ratings.overall(attrs, pos)
		var delta: int = target - cur
		if delta == 0:
			break
		for k: String in w:
			attrs[k] = clampi(int(attrs[k]) + delta, 10, 99)
	attrs["_arch"] = arch_name
	return attrs


# =========================================================================================== jogador

## Gera um jogador. spec: {id, position, overall, age, nationality, team_id, year, number, potential, talent,
##   league_prestige, wage_factor, team_prestige, team_color, contract_years}
static func generate_player(rng: RandomNumberGenerator, spec: Dictionary) -> Dictionary:
	var pos: String = str(spec.get("position", "MC"))
	var year: int = int(spec.get("year", 2026))
	var age: int = int(spec.get("age", 24))
	var ovr: int = clampi(int(spec.get("overall", 60)), 25, 95)
	var nat: String = str(spec.get("nationality", "BRA"))
	var country: Dictionary = _country(nat)
	var pool: Dictionary = _pool_for(rng, country)
	var nm: Dictionary = make_name(rng, pool)
	var hb: float = float(HEIGHT_BASE.get(pos, 178)) + float(pool.get("height_bias_cm", 0))
	var height: int = clampi(roundi(rng.randfn(hb, 5.5)), 160, 203)
	if age <= 16:
		height -= rng.randi_range(2, 7)
	var bmi: float = rng.randfn(23.0, 1.2)
	var weight: int = clampi(roundi(bmi * pow(float(height) / 100.0, 2.0)), 55, 100)
	var attrs: Dictionary = make_attributes(rng, pos, ovr, height)
	var arch: String = str(attrs.get("_arch", ""))
	attrs.erase("_arch")
	var real_ovr: int = Ratings.overall(attrs, pos)
	# pé, perna ruim, dribles
	var left_p: float = {"LE": 0.7, "ALE": 0.7, "ME": 0.6, "PE": 0.35, "PD": 0.3, "MD": 0.15}.get(pos, 0.2)
	var foot: String = "E" if rng.randf() < left_p else "D"
	var wf: int = int(RngUtil.weighted_pick(rng, [1, 2, 3, 4, 5], [5, 20, 45, 22, 8]))
	var sm: int = 1 if pos == "GOL" else 2
	if pos != "GOL":
		var dr: int = int(attrs["drible"])
		sm += (1 if dr >= 68 else 0) + (1 if dr >= 78 else 0) + (1 if dr >= 87 else 0)
		if Ratings.position_group(pos) == "DEF":
			sm = mini(sm, 3)
	sm = clampi(sm, 1, 5)
	# posições alternativas
	var alts: Array = []
	for alt: String in ALT_CANDIDATES.get(pos, []):
		if alts.size() >= 2:
			break
		if Ratings.overall(attrs, alt) >= real_ovr - 3 and rng.randf() < 0.75:
			alts.append(alt)
	var pot: int = int(spec.get("potential", -1))
	if pot < 0:
		pot = Ratings.potential_for(rng, age, real_ovr, float(spec.get("talent", -1.0)))
	var lp: int = int(spec.get("league_prestige", 3))
	var wfac: float = float(spec.get("wage_factor", 0.6))
	var tp: int = int(spec.get("team_prestige", 3))
	var p: Dictionary = {
		"id": str(spec.get("id", "P" + RngUtil.short_id(str(rng.randi())))),
		"first_name": nm["first_name"], "last_name": nm["last_name"], "display_name": nm["display_name"],
		"nationality": nat, "birth_year": year - age, "age": age,
		"position": pos, "alt_positions": alts, "preferred_foot": foot, "weak_foot": wf, "skill_moves": sm,
		"height_cm": height, "weight_kg": weight, "attributes": attrs, "traits": [],
		"overall": real_ovr, "potential": maxi(pot, real_ovr),
		"value": Ratings.market_value(real_ovr, age, maxi(pot, real_ovr), lp, pos),
		"wage": Ratings.wage(real_ovr, age, wfac, tp),
		"contract_until": year + int(spec.get("contract_years", rng.randi_range(1, 4) if age < 31 else rng.randi_range(1, 2))),
		"morale": clampi(roundi(rng.randfn(72.0, 9.0)), 40, 95), "form": clampi(roundi(rng.randfn(65.0, 10.0)), 35, 90),
		"fitness": 100, "appearance": {}, "team_id": str(spec.get("team_id", "")), "number": int(spec.get("number", 0)),
		"archetype": arch, "xp": 0, "stats": {}, "injury_weeks": 0, "suspended": 0, "_league_prestige": lp,
	}
	p["appearance"] = make_appearance(rng, pool, country, age, pos, height, weight, str(spec.get("team_color", "")))
	assign_traits(rng, p)
	p["personality"] = make_personality(p)
	return p


## Personalidade (1–20): ambição, liderança, lealdade, profissionalismo, temperamento (alto = explosivo).
## Determinística pelo id + nome do jogador (NÃO consome o rng da geração, então elencos/mundos continuam idênticos)
## — a mesma função serve para a migração de saves antigos (Personality.ensure_world).
static func make_personality(p: Dictionary) -> Dictionary:
	var rng: RandomNumberGenerator = RngUtil.make("pers|%s|%s|%s" % [str(p.get("id", "")), str(p.get("first_name", "")),
		str(p.get("last_name", ""))])
	var age: int = int(p.get("age", 24))
	var lead_bias: float = clampf(float(age - 22) * 0.35, -2.0, 3.0)
	var out: Dictionary = {
		"ambition": clampi(roundi(rng.randfn(11.0, 4.0)), 1, 20),
		"leadership": clampi(roundi(rng.randfn(9.5 + lead_bias, 4.0)), 1, 20),
		"loyalty": clampi(roundi(rng.randfn(11.0, 4.0)), 1, 20),
		"professionalism": clampi(roundi(rng.randfn(12.0, 3.8)), 1, 20),
		"temperament": clampi(roundi(rng.randfn(9.0, 4.0)), 1, 20),
	}
	if "lider" in p.get("traits", []):
		out["leadership"] = maxi(int(out["leadership"]), 15)
	return out


static var _trait_cache: Dictionary = {}


## Dá 0–3 características compatíveis com os atributos (mais para os craques).
static func assign_traits(rng: RandomNumberGenerator, p: Dictionary) -> void:
	var pos: String = str(p["position"])
	if not _trait_cache.has(pos):
		var lst: Array = []
		for d: Dictionary in Traits.for_position(pos):
			var req: Dictionary = d.get("requirements", {})
			if (req.get("stats", {}) as Dictionary).is_empty() and not req.has("max_age"):
				lst.append(d)
		_trait_cache[pos] = lst
	var cap: int = Traits.max_traits(p)
	var target: int = mini(cap, 1 + rng.randi_range(0, 2)) if int(p["overall"]) >= 64 else rng.randi_range(0, 1)
	if target <= 0:
		return
	var attrs: Dictionary = p["attributes"]
	var order: Array = RngUtil.shuffled(rng, _trait_cache[pos])
	var given: int = 0
	for d2: Variant in order:
		if given >= target:
			break
		var req2: Dictionary = (d2 as Dictionary).get("requirements", {})
		var ra: Dictionary = req2.get("attributes", {})
		var ok: bool = true
		for a: String in ra:
			if int(attrs.get(a, 0)) < int(ra[a]):
				ok = false
				break
		if not ok:
			continue
		if int(p["overall"]) < int(req2.get("overall", 0)) or int(p["age"]) < int(req2.get("age", 0)):
			continue
		if req2.has("skill_moves") and int(p.get("skill_moves", 1)) < int(req2["skill_moves"]):
			continue
		if req2.has("alt_positions") and (p.get("alt_positions", []) as Array).size() < int(req2["alt_positions"]):
			continue
		# características "genéricas" (sem atributo exigido) são mais raras
		var chance: float = 0.6 if not ra.is_empty() else 0.12
		if rng.randf() < chance:
			(p["traits"] as Array).append(str((d2 as Dictionary)["id"]))
			given += 1


# =========================================================================================== elenco

static func _league_of(team: Dictionary) -> Dictionary:
	return GameData.get_league(str(team.get("league_id", "")))


## Nacionalidade de um jogador do time (estrangeiros conforme a liga).
static func pick_nationality(rng: RandomNumberGenerator, team: Dictionary, league: Dictionary) -> String:
	var home: String = str(team.get("country_id", "BRA"))
	var share: float = float(league.get("foreign_share", 0.05))
	if team.get("league_id", "") == "":
		share = 0.03
	if rng.randf() < share:
		var fp: Dictionary = league.get("foreign_pool", {})
		if not fp.is_empty():
			var n: String = _wpick(rng, fp)
			if n != "" and n != home:
				return n
	return home


## Gera o elenco profissional (23–28) de um time. Determinístico por (team_id, ano, seed).
static func generate_squad(team: Dictionary, year: int, world_seed: String = "") -> Array[Dictionary]:
	var tid: String = str(team.get("id", "X"))
	var rng: RandomNumberGenerator = RngUtil.make("%s:%d:%s" % [tid, year, world_seed])
	var league: Dictionary = _league_of(team)
	var r_team: float = float(team.get("rating", 65))
	var prestige: int = int(team.get("prestige", 3))
	var lp: int = int(league.get("prestige", 2))
	var wfac: float = float(league.get("wage_factor", 0.3))
	var color: String = str((team.get("colors", {}) as Dictionary).get("primary", ""))
	# composição
	var plan: Array[String] = []
	for e: Array in SQUAD_TEMPLATE:
		for i: int in int(e[1]):
			plan.append(str(e[0]))
	var size: int = int(RngUtil.weighted_pick(rng, [23, 24, 25, 26, 27, 28], [8, 16, 26, 24, 16, 10]))
	while plan.size() < size:
		plan.append(EXTRA_POSITIONS[rng.randi_range(0, EXTRA_POSITIONS.size() - 1)])
	while plan.size() > size:
		var removable: Array[int] = []
		for i: int in plan.size():
			if plan[i] in ["CA", "MC", "ZAG", "MEI", "PD", "PE"]:
				removable.append(i)
		plan.remove_at(removable[rng.randi_range(0, removable.size() - 1)])
	# papéis
	var seen: Dictionary = {}
	var specs: Array[Dictionary] = []
	for pos: String in plan:
		var k: int = int(seen.get(pos, 0))
		seen[pos] = k + 1
		var starters: int = int(STARTERS.get(pos, 0))
		var role: String = "T" if k < starters else ("R" if k < starters + 1 else "S")
		if pos in ["MD", "ME", "SA", "ALD", "ALE"]:
			role = "R" if rng.randf() < 0.6 else "S"
		specs.append({"position": pos, "role": role})
	# um ou dois jovens da base no elenco
	var youth_slots: int = 1 + (1 if rng.randf() < 0.6 else 0)
	for i: int in youth_slots:
		var idx: int = rng.randi_range(0, specs.size() - 1)
		if specs[idx]["role"] == "S" or (specs[idx]["role"] == "R" and rng.randf() < 0.4):
			specs[idx]["role"] = "Y"
	# craques
	var stars: int = 1 + (1 if prestige >= 4 else 0) + (1 if prestige >= 5 and rng.randf() < 0.5 else 0)
	var titular_idx: Array[int] = []
	for i: int in specs.size():
		if specs[i]["role"] == "T":
			titular_idx.append(i)
	for i: int in stars:
		if titular_idx.is_empty():
			break
		var j: int = titular_idx[rng.randi_range(0, titular_idx.size() - 1)]
		specs[j]["star"] = true
	var out: Array[Dictionary] = []
	var idx_n: int = 0
	for s: Dictionary in specs:
		var role: String = s["role"]
		var age: int
		var ovr: float
		match role:
			"T":
				age = RngUtil.normal_int(rng, 27.0, 3.2, 20, 35)
				ovr = rng.randfn(r_team - 0.5, 2.2)
			"R":
				age = RngUtil.normal_int(rng, 26.0, 4.0, 19, 35)
				ovr = rng.randfn(r_team - 4.5, 2.5)
			"Y":
				age = rng.randi_range(17, 20)
				ovr = rng.randfn(r_team - 13.0, 3.0)
			_:
				age = RngUtil.normal_int(rng, 24.0, 5.0, 18, 36)
				ovr = rng.randfn(r_team - 8.5, 3.0)
		if s["position"] == "GOL" and role == "T":
			age = mini(age + 2, 36)
		if s.get("star", false):
			ovr += rng.randf_range(3.0, 6.5)
			age = clampi(age, 21, 31)
		# veteranos e muito jovens perdem um pouco
		if age >= 33:
			ovr -= float(age - 32) * 0.8
		elif age <= 20 and role != "Y":
			ovr -= float(21 - age) * 1.5
		var talent: float = rng.randf()
		if role == "Y":
			talent = clampf(talent + float(team.get("youth_rating", 60) - 60) / 60.0, 0.0, 1.0)
		var nat: String = pick_nationality(rng, team, league)
		var pid: String = "%s-%d-%02d" % [tid, year, idx_n]
		idx_n += 1
		var p: Dictionary = generate_player(rng, {
			"id": pid, "position": s["position"], "overall": roundi(ovr), "age": age, "nationality": nat, "team_id": tid,
			"year": year, "talent": talent, "league_prestige": lp, "wage_factor": wfac, "team_prestige": prestige,
			"team_color": color,
		})
		out.append(p)
	assign_numbers(out)
	return out


## Números de camisa únicos (1–99), clássicos para os melhores de cada posição.
static func assign_numbers(squad: Array) -> void:
	var used: Dictionary = {}
	for p: Dictionary in squad:
		if int(p.get("number", 0)) > 0 and not used.has(int(p["number"])):
			used[int(p["number"])] = true
		else:
			p["number"] = 0
	var sorted: Array = squad.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["overall"]) > int(b["overall"]))
	for p: Dictionary in sorted:
		if int(p["number"]) > 0:
			continue
		for n: int in CLASSIC_NUMBERS.get(str(p["position"]), []):
			if not used.has(n):
				p["number"] = n
				used[n] = true
				break
	var seed_n: int = 0
	for p: Dictionary in sorted:
		seed_n += int(p["overall"])
	var cand: int = 13 + seed_n % 7
	for p: Dictionary in sorted:
		if int(p["number"]) > 0:
			continue
		while used.has(cand) or cand > 99:
			cand = 13 if cand > 99 else cand + 1
		p["number"] = cand
		used[cand] = true


## Jogadores da base (15–19 anos). Overall baixo, potencial ligado ao youth_rating do clube.
static func generate_youth(team: Dictionary, year: int, count: int = 14, world_seed: String = "", tag: String = "J") -> Array[Dictionary]:
	var tid: String = str(team.get("id", "X"))
	var rng: RandomNumberGenerator = RngUtil.make("%s:%d:%s:youth:%s" % [tid, year, world_seed, tag])
	var league: Dictionary = _league_of(team)
	var yr: float = float(team.get("youth_rating", 60))
	var positions: Array[String] = ["GOL", "LD", "ZAG", "ZAG", "LE", "VOL", "MC", "MC", "MEI", "PD", "PE", "CA", "CA", "MD", "ME", "SA"]
	var out: Array[Dictionary] = []
	for i: int in count:
		var age: int = rng.randi_range(15, 19)
		var base: float = 36.0 + yr * 0.18 + float(age - 15) * 3.2
		var ovr: int = roundi(rng.randfn(base, 4.0))
		var talent: float = clampf(rng.randf() * 0.8 + (yr - 50.0) / 100.0, 0.0, 1.0)
		var pos: String = positions[i % positions.size()] if i < positions.size() else positions[rng.randi_range(0, positions.size() - 1)]
		var p: Dictionary = generate_player(rng, {
			"id": "%s-%d-%s%02d" % [tid, year, tag, i], "position": pos, "overall": ovr, "age": age,
			"nationality": pick_nationality(rng, team, {"foreign_share": 0.03, "foreign_pool": league.get("foreign_pool", {})}),
			"team_id": tid, "year": year, "talent": talent, "league_prestige": int(league.get("prestige", 2)),
			"wage_factor": float(league.get("wage_factor", 0.3)) * 0.3, "team_prestige": int(team.get("prestige", 2)),
			"contract_years": 3,
		})
		p["youth"] = true
		p["number"] = 0
		out.append(p)
	return out


## Jogadores "de clubes não modelados" para completar seleções com poucos atletas no mundo gerado.
static func generate_national_fillers(country_id: String, year: int, count: int, avg_overall: float, world_seed: String = "",
		positions: Array = []) -> Array[Dictionary]:
	var rng: RandomNumberGenerator = RngUtil.make("NAT:%s:%d:%s" % [country_id, year, world_seed])
	var out: Array[Dictionary] = []
	var default_pos: Array[String] = ["GOL", "ZAG", "LD", "LE", "VOL", "MC", "MEI", "PD", "PE", "CA", "ZAG", "MC", "GOL", "CA",
		"LD", "LE", "VOL", "MEI", "PD", "PE", "ZAG", "MC", "GOL", "CA", "SA", "MD"]
	for i: int in count:
		var pos: String = str(positions[i]) if i < positions.size() else default_pos[i % default_pos.size()]
		var p: Dictionary = generate_player(rng, {
			"id": "NAT-%s-%d-%02d" % [country_id, year, i], "position": pos, "overall": roundi(rng.randfn(avg_overall, 3.0)),
			"age": RngUtil.normal_int(rng, 27.0, 3.5, 19, 35), "nationality": country_id, "team_id": "", "year": year,
			"league_prestige": 2, "wage_factor": 0.5, "team_prestige": 3,
		})
		p["club_name"] = "Clube do exterior"
		out.append(p)
	return out


## Convocação: escolhe `size` jogadores por cotas de posição (3 GOL, ~8 DEF, ~8 MID, ~6 ATT) pelo "valor de seleção"
## (overall + forma). `forced` = ids que entram se estiverem entre os candidatos (ex.: jogador do usuário em alta).
static func call_up(candidates: Array, size: int = 23, forced: Array = []) -> Array[String]:
	var quotas: Dictionary = {"GK": 3, "DEF": 8, "MID": 7, "ATT": 5}
	if size >= 26:
		quotas = {"GK": 3, "DEF": 9, "MID": 8, "ATT": 6}
	var scored: Array = []
	for p: Dictionary in candidates:
		if int(p.get("injury_weeks", 0)) > 1:
			continue
		var score: float = float(p.get("overall", 50)) + (float(p.get("form", 60)) - 60.0) * 0.05
		scored.append([score, p])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var picked: Array[String] = []
	var count: Dictionary = {"GK": 0, "DEF": 0, "MID": 0, "ATT": 0}
	for p: Variant in candidates:
		var d: Dictionary = p
		if str(d.get("id", "")) in forced and picked.size() < size:
			picked.append(str(d["id"]))
			var g: String = Ratings.position_group(str(d.get("position", "MC")))
			count[g] = int(count[g]) + 1
	for e: Array in scored:
		var d: Dictionary = e[1]
		var g: String = Ratings.position_group(str(d.get("position", "MC")))
		if picked.size() >= size:
			break
		if str(d["id"]) in picked:
			continue
		if int(count[g]) < int(quotas[g]):
			picked.append(str(d["id"]))
			count[g] = int(count[g]) + 1
	for e: Array in scored:
		if picked.size() >= size:
			break
		var d: Dictionary = e[1]
		if not str(d["id"]) in picked and Ratings.position_group(str(d.get("position", ""))) != "GK":
			picked.append(str(d["id"]))
	return picked


# =========================================================================================== técnicos e olheiros

static func generate_manager(rng: RandomNumberGenerator, id: String, country_id: String, prestige: int) -> Dictionary:
	var country: Dictionary = _country(country_id)
	var pool: Dictionary = _pool_for(rng, country)
	var nm: Dictionary = make_name(rng, pool)
	var forms: Array = Consts.formation_names()
	var style: String = MANAGER_STYLES[rng.randi_range(0, MANAGER_STYLES.size() - 1)]
	var formation: String = str(forms[rng.randi_range(0, forms.size() - 1)])
	if rng.randf() < 0.45:
		formation = "4-3-3" if rng.randf() < 0.5 else "4-2-3-1"
	var age: int = RngUtil.normal_int(rng, 51.0, 7.0, 36, 72)
	return {
		"id": id, "first_name": nm["first_name"], "last_name": nm["last_name"],
		"name": "%s %s" % [nm["first_name"], nm["last_name"].split(" ")[0]],
		"nationality": country_id, "age": age, "birth_year": 0,
		"reputation": clampi(roundi(rng.randfn(30.0 + float(prestige) * 12.0, 8.0)), 5, 99),
		"style": style, "style_name": STYLE_NAMES[style], "formation": formation,
		"appearance": make_appearance(rng, pool, country, age, "MC", RngUtil.normal_int(rng, 178.0, 6.0, 162, 198), 82, ""),
	}


static func generate_scout(rng: RandomNumberGenerator, id: String, country_id: String) -> Dictionary:
	var country: Dictionary = _country(country_id)
	var nm: Dictionary = make_name(rng, _pool_for(rng, country))
	return {
		"id": id, "name": "%s %s" % [nm["first_name"], nm["last_name"].split(" ")[0]], "nationality": country_id,
		"age": RngUtil.normal_int(rng, 48.0, 9.0, 28, 72),
		"judging_ability": rng.randi_range(6, 20), "judging_potential": rng.randi_range(6, 20),
		"region": str(country.get("confederation", "")),
	}
