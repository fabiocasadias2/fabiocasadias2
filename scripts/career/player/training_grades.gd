class_name TrainingGrades
extends RefCounted
## Treinos com nota (Carreira de Jogador, Agente 8): definição dos minijogos, conversão do desempenho (0..1) em nota
## S/A/B/C/D e nota 0–10, XP (Progression.training_xp), ganho de atributo e confiança do técnico.
## O minijogo 3D (TrainingDrill, scenes/career/player/training_drill.tscn) mede o desempenho real; "Simular treino"
## usa `simulated_score` (atributos do jogador + sorte).
##   TrainingGrades.drills_for("CA")                 -> [{id, name, icon, description, attempts}]
##   TrainingGrades.grade(0.82)                      -> "A"
##   TrainingGrades.apply(player, "finalizacao", 0.82, rng) -> {grade, score10, xp, attr, trust}

## id -> {name, icon, description, attempts, focus [attrs], gk (só goleiro) / outfield (só linha)}
const DRILLS: Dictionary = {
	"finalizacao": {"name": "Finalização", "icon": "ball", "attempts": 6, "gk": false, "outfield": true,
		"description": "Chutes de dentro da área contra o goleiro. Mire nos cantos.",
		"focus": ["finalizacao", "forca_chute", "posicionamento", "chute_longe", "compostura"]},
	"falta": {"name": "Cobrança de falta", "icon": "flag", "attempts": 5, "gk": false, "outfield": true,
		"description": "Faltas na entrada da área com barreira. Use a curva.",
		"focus": ["cobranca_falta", "curva", "forca_chute"]},
	"penalti": {"name": "Pênalti", "icon": "star", "attempts": 5, "gk": false, "outfield": true,
		"description": "Cobranças da marca do pênalti. Frieza e precisão.",
		"focus": ["penalti", "compostura", "finalizacao"]},
	"passe": {"name": "Passe", "icon": "swap", "attempts": 6, "gk": false, "outfield": false,
		"description": "Acerte os alvos a diferentes distâncias (força e direção).",
		"focus": ["passe_curto", "passe_longo", "visao", "cruzamento"]},
	"drible": {"name": "Drible e condução", "icon": "person", "attempts": 1, "gk": false, "outfield": true,
		"description": "Circuito de cones com a bola no pé. Rápido e sem derrubar cones.",
		"focus": ["drible", "controle_bola", "agilidade", "equilibrio"]},
	"cabeceio": {"name": "Cabeceio", "icon": "up", "attempts": 5, "gk": false, "outfield": true,
		"description": "Cruzamentos na área: acerte o tempo do salto e mire o gol.",
		"focus": ["cabeceio", "impulsao", "posicionamento"]},
	"fisico": {"name": "Físico", "icon": "stopwatch", "attempts": 1, "gk": false, "outfield": false,
		"description": "Tiros de velocidade entre as estacas. Administre o fôlego.",
		"focus": ["velocidade", "aceleracao", "folego", "forca"]},
	"reflexos": {"name": "Reflexos (goleiro)", "icon": "bolt", "attempts": 6, "gk": true, "outfield": false,
		"description": "Chutes à queima-roupa: reaja para o lado certo.",
		"focus": ["gol_reflexo", "gol_mergulho", "reacao"]},
	"defesa_gol": {"name": "Defesa (goleiro)", "icon": "shield", "attempts": 6, "gk": true, "outfield": false,
		"description": "Chutes de média distância: posicione-se e encaixe.",
		"focus": ["gol_posicionamento", "gol_manejo", "gol_mergulho"]},
}
const ORDER: Array[String] = ["finalizacao", "falta", "penalti", "passe", "drible", "cabeceio", "fisico", "reflexos", "defesa_gol"]
const GRADES: Array[String] = ["S", "A", "B", "C", "D"]
const GRADE_COLORS: Dictionary = {"S": "#ffc93c", "A": "#36d07a", "B": "#5d9bff", "C": "#ff9d3c", "D": "#e8173f"}
const TRUST_BY_GRADE: Dictionary = {"S": 3.0, "A": 2.0, "B": 1.0, "C": 0.0, "D": -2.0}


static func get_def(id: String) -> Dictionary:
	return DRILLS.get(id, {})


static func drills_for(pos: String) -> Array[Dictionary]:
	var gk: bool = pos == "GOL"
	var out: Array[Dictionary] = []
	for id: String in ORDER:
		var d: Dictionary = DRILLS[id]
		if bool(d["gk"]) and not gk:
			continue
		if bool(d["outfield"]) and gk:
			continue
		var e: Dictionary = d.duplicate(true)
		e["id"] = id
		out.append(e)
	return out


static func grade(score01: float) -> String:
	var s: float = clampf(score01, 0.0, 1.0)
	if s >= 0.9:
		return "S"
	if s >= 0.74:
		return "A"
	if s >= 0.55:
		return "B"
	if s >= 0.35:
		return "C"
	return "D"


## Média dos atributos-foco do treino (0..99).
static func skill_of(player: Dictionary, drill: String) -> float:
	var attrs: Dictionary = player.get("attributes", {})
	var f: Array = DRILLS.get(drill, DRILLS["finalizacao"])["focus"]
	var s: float = 0.0
	for a: Variant in f:
		s += float(attrs.get(str(a), 40))
	return s / maxf(float(f.size()), 1.0)


## Desempenho de um treino simulado (0..1): atributos + forma + sorte.
static func simulated_score(player: Dictionary, drill: String, rng: RandomNumberGenerator) -> float:
	var sk: float = skill_of(player, drill)
	var base: float = clampf((sk - 35.0) / 55.0, 0.05, 0.95)
	base += (float(player.get("form", 60)) - 60.0) * 0.003
	return clampf(base + rng.randf_range(-0.18, 0.18), 0.0, 1.0)


## Aplica o resultado de um treino ao jogador: XP, chance de +1 num atributo-foco (S sempre, A 50%, B 20%) e
## retorna {grade, score10, xp, attr ("" se nenhum), trust}.
static func apply(player: Dictionary, drill: String, score01: float, rng: RandomNumberGenerator) -> Dictionary:
	var g: String = grade(score01)
	var score10: float = snappedf(clampf(score01, 0.0, 1.0) * 10.0, 0.1)
	var xp: int = Progression.training_xp(score10, player, drill)
	if g == "S":
		xp = roundi(float(xp) * 1.2)
	Progression.add_xp(player, xp)
	var gained: String = ""
	var p_gain: float = {"S": 1.0, "A": 0.5, "B": 0.2}.get(g, 0.0)
	if rng.randf() < p_gain:
		var focus: Array = DRILLS.get(drill, DRILLS["finalizacao"])["focus"]
		var order: Array = RngUtil.shuffled(rng, focus)
		var attrs: Dictionary = player.get("attributes", {})
		for a: Variant in order:
			var k: String = str(a)
			var v: int = int(attrs.get(k, 40))
			if v >= Progression.attribute_cap(player, k):
				continue
			var trial: Dictionary = attrs.duplicate()
			trial[k] = v + 1
			if Ratings.overall(trial, str(player.get("position", "MC"))) > int(player.get("potential", 99)):
				continue
			attrs[k] = v + 1
			gained = k
			Progression.refresh_derived(player)
			break
	var ct: Dictionary = player.get("career_totals", {})
	ct["trainings"] = int(ct.get("trainings", 0)) + 1
	player["career_totals"] = ct
	return {"drill": drill, "grade": g, "score10": score10, "score": snappedf(score01, 0.01), "xp": xp, "attr": gained,
		"trust": float(TRUST_BY_GRADE[g])}
