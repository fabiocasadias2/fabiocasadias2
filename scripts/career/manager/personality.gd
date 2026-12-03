class_name Personality
extends RefCounted
## Personalidade dos jogadores (Etapa 9A). Cinco traços de 1 a 20 guardados em `player.personality`
## (dentro de GameData.world.players — fonte única):
##   ambition (ambição), leadership (liderança), loyalty (lealdade), professionalism (profissionalismo),
##   temperament (temperamento: alto = explosivo).
## Gerada para TODOS os jogadores por SquadGenerator.make_personality (determinística pelo id + nome). Saves antigos
## sem personalidade são migrados por `ensure_world` com a mesma função (mesmo resultado de um mundo novo).
##
## Efeitos (usados pelos outros módulos):
##   morale_sensitivity  — quanto a moral oscila (temperamento ↑, profissionalismo ↓)
##   training_factor     — ganho de treino (profissionalismo)
##   injury_factor       — risco de lesão no treino (profissionalismo ↓)
##   wage_demand         — pedida salarial (ambição ↑, lealdade ↓ ao trocar de clube)
##   move_willingness    — vontade de trocar de clube (ambição, prestígio do destino, lealdade ao atual)
##   crisis_chance       — chance de criar crise quando insatisfeito (temperamento, ambição, liderança negativa)
##   captain_score       — aptidão para capitão (liderança + profissionalismo + idade)

const TRAITS: Array[String] = ["ambition", "leadership", "loyalty", "professionalism", "temperament"]
const NAMES: Dictionary = {"ambition": "Ambição", "leadership": "Liderança", "loyalty": "Lealdade",
	"professionalism": "Profissionalismo", "temperament": "Temperamento"}


static func of(p: Dictionary) -> Dictionary:
	if not p.has("personality") or not (p["personality"] is Dictionary) or (p["personality"] as Dictionary).size() < 5:
		p["personality"] = SquadGenerator.make_personality(p)
	return p["personality"]


static func value(p: Dictionary, key: String) -> int:
	return int(of(p).get(key, 10))


## Garante personalidade em todos os jogadores do mundo (migração). Retorna quantos foram criados.
static func ensure_world(w: Dictionary) -> int:
	var n: int = 0
	if w.is_empty() or not w.has("players"):
		return 0
	for pid: Variant in w["players"]:
		var p: Dictionary = w["players"][pid]
		if not p.has("personality") or not (p["personality"] is Dictionary) or (p["personality"] as Dictionary).size() < 5:
			p["personality"] = SquadGenerator.make_personality(p)
			n += 1
	return n


static func morale_sensitivity(p: Dictionary) -> float:
	return clampf(0.75 + float(value(p, "temperament")) * 0.03 - float(value(p, "professionalism") - 10) * 0.015, 0.5, 1.6)


static func training_factor(p: Dictionary) -> float:
	return 0.75 + float(value(p, "professionalism")) * 0.025


static func injury_factor(p: Dictionary) -> float:
	return clampf(1.35 - float(value(p, "professionalism")) * 0.03, 0.7, 1.35)


## Multiplicador da pedida salarial ao assinar com outro clube.
static func wage_demand(p: Dictionary, renewing: bool) -> float:
	var f: float = 1.0 + float(value(p, "ambition") - 10) * 0.02
	if renewing:
		f -= float(value(p, "loyalty") - 10) * 0.015
	return clampf(f, 0.8, 1.3)


## Vontade (−1..1) de ir para um clube de prestígio `dest_prestige` saindo de `cur_prestige`.
static func move_willingness(p: Dictionary, cur_prestige: int, dest_prestige: int, expected_role: String) -> float:
	var amb: float = float(value(p, "ambition") - 10) / 10.0
	var loy: float = float(value(p, "loyalty") - 10) / 10.0
	var diff: float = float(dest_prestige - cur_prestige)
	var s: float = diff * (0.22 + amb * 0.12) - loy * 0.25
	match expected_role:
		"titular":
			s += 0.2
		"reserva":
			s -= 0.25 + amb * 0.15
		"promessa":
			s -= 0.05
	if int(p.get("morale", 70)) < 45:
		s += 0.25
	return clampf(s, -1.0, 1.0)


static func crisis_chance(p: Dictionary) -> float:
	return clampf(0.02 + float(value(p, "temperament")) * 0.006 + float(value(p, "ambition")) * 0.003
		- float(value(p, "professionalism")) * 0.003, 0.005, 0.2)


static func captain_score(p: Dictionary) -> float:
	return float(value(p, "leadership")) * 2.0 + float(value(p, "professionalism")) * 0.7 + float(clampi(int(p.get("age", 24)) - 20, 0, 12)) * 0.5 \
		+ float(int(p.get("overall", 60))) * 0.08


## Rótulo curto para a UI ("Líder nato", "Explosivo", "Mercenário"...): no máximo 2.
static func labels(p: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var per: Dictionary = of(p)
	if int(per["leadership"]) >= 16:
		out.append("Líder nato")
	if int(per["temperament"]) >= 16:
		out.append("Explosivo")
	if int(per["professionalism"]) >= 16:
		out.append("Profissional exemplar")
	elif int(per["professionalism"]) <= 5:
		out.append("Indisciplinado")
	if int(per["loyalty"]) >= 16:
		out.append("Fiel ao clube")
	if int(per["ambition"]) >= 16 and int(per["loyalty"]) <= 8:
		out.append("Mercenário")
	elif int(per["ambition"]) >= 16:
		out.append("Ambicioso")
	return out.slice(0, 2)
