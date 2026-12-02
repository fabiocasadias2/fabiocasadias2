class_name Traits
extends RefCounted
## Características (data/traits.json) e seus efeitos para o motor da partida e simulação.
## Cada característica: {id, name, description, modifiers:{efeito: multiplicador}, positions:[siglas] ([] = todas),
##   starter: bool (pode ser escolhida na criação), unlockable: bool, requirements:{...}}
## requirements: attributes:{attr:min}, overall:min, age:min, max_age:max, potential:min, skill_moves:min,
##   alt_positions:min (nº de posições alternativas), stats:{apps|goals|assists|clean_sheets|trainings|titles: min}.
## Estatísticas de carreira lidas de player.career_totals (mantido pela Carreira) somadas a player.stats (por ano).

## Efeitos conhecidos pelo motor (multiplicadores; 1.0 = neutro; < 1 em stamina_drain/foul_risk/injury_risk = melhor).
const EFFECTS: Array[String] = [
	"shot_accuracy", "shot_power", "long_shot_accuracy", "box_finishing", "rebound_reaction",
	"dribble_speed", "dribble_control", "skill_move_success", "first_touch", "agility_turn",
	"pass_accuracy", "through_pass_accuracy", "long_pass_accuracy", "cross_accuracy",
	"sprint_speed", "acceleration", "stamina_drain", "sprint_recovery", "balance_contact", "shoulder_charge",
	"header_power", "header_accuracy", "jump_height",
	"free_kick_curve", "free_kick_accuracy", "penalty_composure", "penalty_accuracy",
	"tackle_success", "slide_tackle_success", "interception_range", "foul_risk", "injury_risk",
	"gk_reach", "gk_reflex", "gk_dive_speed", "gk_handling", "gk_rush", "gk_penalty_save",
	"team_morale", "pressure_resistance", "position_penalty", "xp_gain",
]

## Máximo de características ativas por jogador (pela qualidade).
static func max_traits(player: Dictionary) -> int:
	var o: int = int(player.get("overall", 50))
	return clampi(1 + (o - 60) / 8, 1, 5)


static func get_def(trait_id: String) -> Dictionary:
	return GameData.get_trait(trait_id)


static func all() -> Array[Dictionary]:
	return GameData.get_traits()


## Multiplicador combinado do efeito `key` para o jogador (produto das características). Padrão 1.0.
static func modifier(player: Dictionary, key: String) -> float:
	var m: float = 1.0
	for t: Variant in player.get("traits", []):
		var d: Dictionary = GameData.get_trait(str(t))
		if d.is_empty():
			continue
		var mods: Dictionary = d.get("modifiers", {})
		if mods.has(key):
			m *= float(mods[key])
	return m


## Todos os efeitos do jogador {efeito: multiplicador} (só os diferentes de 1.0).
static func effects_for(player: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for t: Variant in player.get("traits", []):
		var d: Dictionary = GameData.get_trait(str(t))
		var mods: Dictionary = d.get("modifiers", {})
		for k: String in mods:
			out[k] = float(out.get(k, 1.0)) * float(mods[k])
	return out


static func has_trait(player: Dictionary, trait_id: String) -> bool:
	return trait_id in player.get("traits", [])


## Características permitidas na posição (e opcionalmente só as iniciais).
static func for_position(pos: String, starters_only: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d: Dictionary in GameData.get_traits():
		if starters_only and not bool(d.get("starter", false)):
			continue
		var ps: Array = d.get("positions", [])
		if ps.is_empty() or pos in ps:
			out.append(d)
	return out


## Totais de carreira usados nos requisitos.
static func career_totals(player: Dictionary) -> Dictionary:
	var tot: Dictionary = {"apps": 0, "goals": 0, "assists": 0, "clean_sheets": 0, "trainings": 0, "titles": 0}
	var stats: Dictionary = player.get("stats", {})
	for y: Variant in stats:
		var s: Dictionary = stats[y]
		for k: String in ["apps", "goals", "assists", "clean_sheets"]:
			tot[k] = int(tot[k]) + int(s.get(k, 0))
	var extra: Dictionary = player.get("career_totals", {})
	for k: Variant in extra:
		tot[k] = int(tot.get(k, 0)) + int(extra[k])
	return tot


## Progresso 0..1 dos requisitos (1 = cumpre todos). Útil para a UI mostrar "falta pouco".
static func unlock_progress(player: Dictionary, trait_id: String) -> float:
	var d: Dictionary = GameData.get_trait(trait_id)
	if d.is_empty():
		return 0.0
	var req: Dictionary = d.get("requirements", {})
	var parts: Array[float] = []
	var attrs: Dictionary = player.get("attributes", {})
	var ra: Dictionary = req.get("attributes", {})
	for a: String in ra:
		parts.append(clampf(float(attrs.get(a, 0)) / maxf(float(ra[a]), 1.0), 0.0, 1.0))
	if req.has("overall"):
		parts.append(clampf(float(player.get("overall", 0)) / float(req["overall"]), 0.0, 1.0))
	if req.has("age"):
		parts.append(1.0 if int(player.get("age", 0)) >= int(req["age"]) else float(player.get("age", 0)) / float(req["age"]))
	if req.has("max_age"):
		parts.append(1.0 if int(player.get("age", 99)) <= int(req["max_age"]) else 0.0)
	if req.has("potential"):
		parts.append(clampf(float(player.get("potential", 0)) / float(req["potential"]), 0.0, 1.0))
	if req.has("skill_moves"):
		parts.append(clampf(float(player.get("skill_moves", 1)) / float(req["skill_moves"]), 0.0, 1.0))
	if req.has("alt_positions"):
		parts.append(clampf(float((player.get("alt_positions", []) as Array).size()) / float(req["alt_positions"]), 0.0, 1.0))
	var rs: Dictionary = req.get("stats", {})
	if not rs.is_empty():
		var tot: Dictionary = career_totals(player)
		for k: String in rs:
			parts.append(clampf(float(tot.get(k, 0)) / maxf(float(rs[k]), 1.0), 0.0, 1.0))
	if parts.is_empty():
		return 1.0
	var s: float = 0.0
	var all_ok: bool = true
	for v: float in parts:
		s += v
		if v < 1.0:
			all_ok = false
	return 1.0 if all_ok else minf(s / float(parts.size()), 0.99)


## true se o jogador pode desbloquear (requisitos cumpridos, posição permitida, ainda não tem, há vaga).
static func can_unlock(player: Dictionary, trait_id: String) -> bool:
	var d: Dictionary = GameData.get_trait(trait_id)
	if d.is_empty() or has_trait(player, trait_id):
		return false
	var ps: Array = d.get("positions", [])
	if not ps.is_empty() and not str(player.get("position", "")) in ps:
		return false
	if (player.get("traits", []) as Array).size() >= max_traits(player):
		return false
	return unlock_progress(player, trait_id) >= 1.0


## Ids que o jogador já pode desbloquear.
static func unlockable_now(player: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for d: Dictionary in GameData.get_traits():
		var id: String = str(d["id"])
		if can_unlock(player, id):
			out.append(id)
	return out


## Adiciona a característica (sem checar requisitos se `force`). Retorna true se adicionou.
static func add_trait(player: Dictionary, trait_id: String, force: bool = false) -> bool:
	if GameData.get_trait(trait_id).is_empty() or has_trait(player, trait_id):
		return false
	if not force and not can_unlock(player, trait_id):
		return false
	if not player.has("traits") or not player["traits"] is Array:
		player["traits"] = []
	(player["traits"] as Array).append(trait_id)
	return true
