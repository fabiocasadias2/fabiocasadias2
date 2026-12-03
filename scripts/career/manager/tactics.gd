class_name TacticsData
extends RefCounted
## TacticsData (Etapa 9A) — tática do time do técnico, JSON puro e COMPATÍVEL com `TeamAI.apply_tactics(t)` do motor 3D
## (mesmas chaves; `positions` como [[x, z] × 11] no frame de quem ataca +X, campo próprio x ∈ [−51, −1]).
## Fonte única: a tática ativa fica em `GameData.world.teams[clube].tactics` (o simulador e o MatchConfig leem de lá);
## a carreira guarda só os PRESETS salvos (`career.tactic_presets`).
##
##   {formation, positions:[], pressure, defensive_line, width, tempo, style, mentality, offside_trap,
##    instructions:{pid:{...}}, roles:{pid: papel}, captain, penalty_taker, free_kick_taker, corner_taker}
## Níveis aceitos como texto ("alta"/"media"/"baixa", "posse"/"equilibrado"/"contra_ataque",
## "defender_resultado"…"buscar_vitoria") ou número (0..1; estilo e mentalidade −1..1) — igual ao TeamAI.
##
## Efeito na simulação (`sim_modifiers`, usado por MatchSimulator quando o contexto traz `tactics`):
##   mentalidade m∈[−1,1]: ataque +3,2·m, defesa −2,6·m (jogo mais aberto/fechado)
##   pressão p∈[0,1]: meio e defesa +(p−0,5)·4, mais cartões e mais desgaste físico
##   linha defensiva l: ataque +(l−0,5)·2, defesa −(l−0,5)·1,5; contra-ataque adversário pune linha alta
##   estilo s∈[−1,1]: posse (s<0) +posse de bola e meio-campo; contra-ataque (s>0) explora a linha alta do rival
##   largura/ritmo: pequenos ajustes de ataque; familiaridade tática (0–100) ±2 em tudo; encaixe dos jogadores
##   nos papéis da formação (Ratings.overall_at) substitui o overall de quem joga fora de posição.

const FORMATIONS: Array[String] = ["4-4-2", "4-3-3", "4-2-3-1", "3-5-2", "5-3-2", "4-1-2-1-2"]
const LEVELS: Dictionary = {"baixa": 0.2, "baixo": 0.2, "media": 0.5, "medio": 0.5, "normal": 0.5, "alta": 0.85, "alto": 0.85,
	"estreita": 0.2, "larga": 0.85, "lento": 0.2, "rapido": 0.85}
const STYLES: Dictionary = {"posse": -1.0, "posse_de_bola": -1.0, "equilibrado": 0.0, "contra_ataque": 1.0, "direto": 0.6}
const MENTALITIES: Dictionary = {"defender_resultado": -1.0, "defensiva": -0.5, "equilibrada": 0.0, "ofensiva": 0.5,
	"buscar_vitoria": 1.0}
## Papéis (funções) por setor → instruções individuais equivalentes do TeamAI.
const ROLES: Dictionary = {
	"goleiro_libero": {"name": "Goleiro líbero", "group": "GK", "instr": {"get_forward": true}},
	"goleiro_classico": {"name": "Goleiro clássico", "group": "GK", "instr": {"stay_back": true}},
	"zagueiro_construtor": {"name": "Zagueiro construtor", "group": "DEF", "instr": {}},
	"zagueiro_xerife": {"name": "Zagueiro xerife", "group": "DEF", "instr": {"stay_back": true, "press_more": true}},
	"lateral_apoiador": {"name": "Lateral apoiador", "group": "DEF", "instr": {"get_forward": true, "cross_more": true}},
	"lateral_defensivo": {"name": "Lateral defensivo", "group": "DEF", "instr": {"stay_back": true}},
	"volante_marcador": {"name": "Volante marcador", "group": "MID", "instr": {"stay_back": true, "press_more": true}},
	"armador": {"name": "Armador", "group": "MID", "instr": {"hold_position": true}},
	"meia_box_to_box": {"name": "Meia box-to-box", "group": "MID", "instr": {"get_forward": true, "roam": true}},
	"meia_criativo": {"name": "Meia criativo", "group": "MID", "instr": {"roam": true, "dribble_more": true}},
	"ponta_aberto": {"name": "Ponta aberto", "group": "ATT", "instr": {"stay_wide": true, "cross_more": true}},
	"ponta_invertido": {"name": "Ponta invertido", "group": "ATT", "instr": {"cut_inside": true, "shoot_more": true}},
	"centroavante_referencia": {"name": "Centroavante de referência", "group": "ATT", "instr": {"hold_position": true}},
	"falso_9": {"name": "Falso 9", "group": "ATT", "instr": {"roam": true}},
	"artilheiro": {"name": "Artilheiro", "group": "ATT", "instr": {"shoot_more": true, "get_forward": true}},
}
## Presets de mentalidade da partida ("segurar resultado" / "buscar vitória").
const QUICK: Dictionary = {
	"segurar_resultado": {"mentality": "defender_resultado", "pressure": "baixa", "defensive_line": "baixa", "tempo": "lento"},
	"equilibrar": {"mentality": "equilibrada", "pressure": "media", "defensive_line": "media", "tempo": "normal"},
	"buscar_vitoria": {"mentality": "buscar_vitoria", "pressure": "alta", "defensive_line": "alta", "tempo": "rapido"},
}


static func default_tactics(formation: String = "4-3-3") -> Dictionary:
	return {"formation": formation if formation in FORMATIONS else "4-3-3", "positions": [], "pressure": "media",
		"defensive_line": "media", "width": "normal", "tempo": "normal", "style": "equilibrado", "mentality": "equilibrada",
		"offside_trap": false, "instructions": {}, "roles": {}, "captain": "", "penalty_taker": "", "free_kick_taker": "",
		"corner_taker": ""}


## Tática coerente com o estilo de um técnico da IA (SquadGenerator.MANAGER_STYLES) e a diferença de força.
static func for_ai_manager(mgr: Dictionary, rating_diff: float = 0.0) -> Dictionary:
	var t: Dictionary = default_tactics(str(mgr.get("formation", "4-4-2")))
	match str(mgr.get("style", "equilibrado")):
		"ofensivo":
			t["mentality"] = "ofensiva"
			t["defensive_line"] = "alta"
		"defensivo":
			t["mentality"] = "defensiva"
			t["defensive_line"] = "baixa"
		"posse_de_bola":
			t["style"] = "posse"
			t["tempo"] = "lento"
		"contra_ataque":
			t["style"] = "contra_ataque"
			t["defensive_line"] = "baixa"
		"pressao_alta":
			t["pressure"] = "alta"
			t["defensive_line"] = "alta"
	# time bem mais fraco se fecha; bem mais forte sobe as linhas
	if rating_diff < -6.0 and str(t["mentality"]) == "equilibrada":
		t["mentality"] = "defensiva"
	elif rating_diff > 6.0 and str(t["mentality"]) == "equilibrada":
		t["mentality"] = "ofensiva"
	return t


## Normaliza/valida uma tática vinda da UI: completa chaves, formação conhecida, posições 11×[x,z] dentro do campo próprio.
static func sanitize(t: Dictionary) -> Dictionary:
	var out: Dictionary = default_tactics()
	for k: Variant in t:
		out[k] = t[k]
	if not str(out["formation"]) in FORMATIONS:
		out["formation"] = "4-3-3"
	var pos: Array = []
	if out["positions"] is Array and (out["positions"] as Array).size() == 11:
		for v: Variant in out["positions"]:
			var xz: Vector2 = _to_v2(v)
			pos.append([snappedf(clampf(xz.x, -51.0, -1.0), 0.1), snappedf(clampf(xz.y, -32.0, 32.0), 0.1)])
	out["positions"] = pos
	if not (out["instructions"] is Dictionary):
		out["instructions"] = {}
	if not (out["roles"] is Dictionary):
		out["roles"] = {}
	return out


static func _to_v2(v: Variant) -> Vector2:
	if v is Vector2:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	if v is Dictionary:
		return Vector2(float((v as Dictionary).get("x", 0.0)), float((v as Dictionary).get("z", (v as Dictionary).get("y", 0.0))))
	return Vector2.ZERO


static func level(v: Variant, table: Dictionary, default: float) -> float:
	if v is float or v is int:
		return float(v)
	return float(table.get(str(v).to_lower(), default))


## Posições-base dos 11 slots ([[x,z]...]) — as customizadas ou as da formação.
static func slot_positions(t: Dictionary) -> Array:
	if t.get("positions", []) is Array and (t.get("positions", []) as Array).size() == 11:
		return t["positions"]
	var out: Array = []
	for s: Dictionary in Consts.formation_slots(str(t.get("formation", "4-3-3"))):
		var p: Vector2 = s["pos"]
		out.append([p.x, p.y])
	return out


static func slot_roles(t: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for s: Dictionary in Consts.formation_slots(str(t.get("formation", "4-3-3"))):
		out.append(str(s["role"]))
	return out


## Dicionário pronto para TeamAI.apply_tactics / MatchConfig.home_tactics: une as instruções individuais com as dos
## papéis (a instrução explícita vence) e garante os cobradores/capitão.
static func to_match(t: Dictionary) -> Dictionary:
	var out: Dictionary = sanitize(t)
	var instr: Dictionary = {}
	for pid: Variant in out["roles"]:
		var r: Dictionary = ROLES.get(str(out["roles"][pid]), {})
		if not r.is_empty():
			instr[str(pid)] = (r["instr"] as Dictionary).duplicate()
	for pid2: Variant in out["instructions"]:
		var d: Variant = out["instructions"][pid2]
		if d is Dictionary:
			if not instr.has(str(pid2)):
				instr[str(pid2)] = {}
			(instr[str(pid2)] as Dictionary).merge(d, true)
	out["instructions"] = instr
	for k: String in ["captain", "penalty_taker", "free_kick_taker", "corner_taker"]:
		if str(out.get(k, "")) == "":
			out.erase(k)
	return out


## Aplica um preset rápido de mentalidade (segurar_resultado/equilibrar/buscar_vitoria) sobre a tática.
static func apply_quick(t: Dictionary, quick: String) -> Dictionary:
	var out: Dictionary = t.duplicate(true)
	for k: Variant in QUICK.get(quick, {}):
		out[k] = QUICK[quick][k]
	return out


## Modificadores numéricos para o MatchSimulator a partir da tática do time e da do adversário.
## Retorna {attack, defense, midfield, possession, cards, fatigue}.
static func sim_modifiers(t: Dictionary, opp: Dictionary, familiarity: float = 60.0, bonus: float = 0.0) -> Dictionary:
	var m: float = clampf(level(t.get("mentality", 0.0), MENTALITIES, 0.0), -1.0, 1.0)
	var p: float = clampf(level(t.get("pressure", 0.5), LEVELS, 0.5), 0.0, 1.0)
	var l: float = clampf(level(t.get("defensive_line", 0.5), LEVELS, 0.5), 0.0, 1.0)
	var wd: float = clampf(level(t.get("width", 0.5), LEVELS, 0.5), 0.0, 1.0)
	var tp: float = clampf(level(t.get("tempo", 0.5), LEVELS, 0.5), 0.0, 1.0)
	var s: float = clampf(level(t.get("style", 0.0), STYLES, 0.0), -1.0, 1.0)
	var opp_l: float = 0.5
	var opp_p: float = 0.5
	if not opp.is_empty():
		opp_l = clampf(level(opp.get("defensive_line", 0.5), LEVELS, 0.5), 0.0, 1.0)
		opp_p = clampf(level(opp.get("pressure", 0.5), LEVELS, 0.5), 0.0, 1.0)
	var fam: float = (clampf(familiarity, 0.0, 100.0) - 50.0) * 0.04
	var att: float = 3.2 * m + (l - 0.5) * 2.0 + (wd - 0.5) * 1.0 + (tp - 0.5) * 1.0 + fam + bonus
	var dfn: float = -2.6 * m + (p - 0.5) * 3.0 - (l - 0.5) * 1.5 + fam + bonus
	var mid: float = (p - 0.5) * 4.0 + maxf(-s, 0.0) * 1.5 + fam + bonus
	# contra-ataque explora linha alta; posse sofre contra pressão alta do adversário
	if s > 0.0:
		att += s * maxf(opp_l - 0.5, 0.0) * 8.0
	elif s < 0.0:
		mid -= -s * maxf(opp_p - 0.5, 0.0) * 3.0
	return {"attack": att, "defense": dfn, "midfield": mid, "possession": -s * 6.0 + (p - 0.5) * 4.0,
		"cards": 1.0 + (p - 0.5) * 0.5 + maxf(-m, 0.0) * 0.1, "fatigue": 1.0 + (p - 0.5) * 0.5 + (tp - 0.5) * 0.3}
