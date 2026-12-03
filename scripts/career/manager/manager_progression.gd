class_name ManagerProgression
extends RefCounted
## Evolução do treinador (Etapa 9A): XP, níveis, pontos de habilidade e especialidades com BÔNUS REAIS, reputação.
## Estado em `career.manager`: {xp, level, skill_points, skills:{id: nível 0..3}, reputation 0..100}.
##
## XP: vitória 30, empate 12, derrota 4 (×1,5 em clássico/mata-mata), título 400, meta da diretoria cumprida 200,
##   jovem promovido 25, coletiva 5. Nível n exige 300·n^1,35 XP acumulado no nível; cada nível = 1 ponto.
## Especialidades (nível 1–3; custo = nível desejado):
##   motivador      bonus("morale")      +12 % por nível na moral após vitórias, −7 %/nível na queda após derrotas
##   estrategista   bonus("tactics")     +25 %/nível no ganho de familiaridade tática e +0,6/nível de força simulada
##   formador       bonus("youth")       +30 %/nível no desenvolvimento da base e +12 %/nível no treino de ≤ 21 anos
##   negociador     bonus("negotiation") −5 %/nível nas taxas de compra, +5 %/nível nas vendas, −4 %/nível nos salários pedidos
##   disciplinador  bonus("discipline")  −20 %/nível em crises/conflitos e −8 %/nível em cartões
##   preparador     bonus("fitness")     +3/nível de recuperação física semanal e −20 %/nível de lesões no treino
## Reputação: sobe com vitórias/títulos/metas, cai com demissão; define propostas de emprego e aceitação de jogadores.

const SKILLS: Dictionary = {
	"motivador": {"name": "Motivador", "desc": "Moral do elenco sobe mais com vitórias e cai menos com derrotas.", "key": "morale", "per": 0.12},
	"estrategista": {"name": "Estrategista", "desc": "Familiaridade tática mais rápida e time mais forte na simulação.", "key": "tactics", "per": 0.25},
	"formador": {"name": "Formador de Base", "desc": "Jovens evoluem mais rápido na base e nos treinos.", "key": "youth", "per": 0.3},
	"negociador": {"name": "Negociador", "desc": "Paga menos nas compras, vende melhor e economiza salários.", "key": "negotiation", "per": 0.05},
	"disciplinador": {"name": "Disciplinador", "desc": "Menos crises, conflitos e cartões.", "key": "discipline", "per": 0.2},
	"preparador": {"name": "Preparador Físico", "desc": "Recuperação física melhor e menos lesões nos treinos.", "key": "fitness", "per": 3.0},
}
const MAX_LEVEL := 3


static func state(c: Dictionary) -> Dictionary:
	if not c.has("manager"):
		c["manager"] = {}
	var m: Dictionary = c["manager"]
	for k: String in ["xp", "level", "skill_points"]:
		if not m.has(k):
			m[k] = 0 if k != "level" else 1
	if not m.has("skills") or not (m["skills"] is Dictionary):
		m["skills"] = {}
	if not m.has("reputation"):
		m["reputation"] = 30.0
	return m


static func skill_level(c: Dictionary, id: String) -> int:
	return int((state(c)["skills"] as Dictionary).get(id, 0))


## Bônus real de uma especialidade pela chave de efeito (ver tabela no cabeçalho).
static func bonus(c: Dictionary, key: String) -> float:
	if c.is_empty():
		return 0.0
	for id: String in SKILLS:
		var s: Dictionary = SKILLS[id]
		if str(s["key"]) == key:
			return float(s["per"]) * float(skill_level(c, id))
	return 0.0


static func xp_for_level(level: int) -> int:
	return roundi(300.0 * pow(float(level), 1.35))


## Soma XP e sobe de nível quantas vezes couber. Retorna os níveis ganhos.
static func add_xp(c: Dictionary, amount: int, reason: String = "") -> int:
	var m: Dictionary = state(c)
	m["xp"] = int(m["xp"]) + maxi(amount, 0)
	var ups: int = 0
	while int(m["xp"]) >= xp_for_level(int(m["level"])):
		m["xp"] = int(m["xp"]) - xp_for_level(int(m["level"]))
		m["level"] = int(m["level"]) + 1
		m["skill_points"] = int(m["skill_points"]) + 1
		ups += 1
		CareerEvents.record(c, "level_up", {"level": int(m["level"]), "skill_points": int(m["skill_points"]), "reason": reason})
	return ups


## Compra o próximo nível de uma especialidade. {ok, reason}
static func learn(c: Dictionary, id: String) -> Dictionary:
	if not SKILLS.has(id):
		return {"ok": false, "reason": "Especialidade desconhecida"}
	var m: Dictionary = state(c)
	var lv: int = skill_level(c, id)
	if lv >= MAX_LEVEL:
		return {"ok": false, "reason": "Nível máximo"}
	var cost: int = lv + 1
	if int(m["skill_points"]) < cost:
		return {"ok": false, "reason": "Pontos insuficientes (precisa de %d)" % cost}
	m["skill_points"] = int(m["skill_points"]) - cost
	(m["skills"] as Dictionary)[id] = lv + 1
	return {"ok": true, "reason": ""}


static func change_reputation(c: Dictionary, delta: float) -> void:
	var m: Dictionary = state(c)
	m["reputation"] = clampf(float(m["reputation"]) + delta, 1.0, 100.0)


static func reputation(c: Dictionary) -> float:
	return float(state(c)["reputation"])


## XP e reputação por um resultado. `weight` 1 normal; 1,5 clássico/mata-mata.
static func on_result(c: Dictionary, outcome: String, weight: float, club_prestige: int, opp_rating_diff: float) -> void:
	var xp: float = {"V": 30.0, "E": 12.0, "D": 4.0}.get(outcome, 0.0) * weight
	add_xp(c, roundi(xp), "resultado")
	var rep: float = {"V": 0.25, "E": 0.03, "D": -0.2}.get(outcome, 0.0) * weight
	if outcome == "V" and opp_rating_diff < -3.0:
		rep += 0.25  # vitória sobre time mais forte
	if outcome == "D" and opp_rating_diff > 3.0:
		rep -= 0.2  # derrota para time mais fraco
	rep *= 1.0 + float(club_prestige - 3) * 0.1
	change_reputation(c, rep)


## Lista para a tela de perfil (9B): [{id, name, desc, level, max, next_cost}]
static func skill_rows(c: Dictionary) -> Array:
	var out: Array = []
	for id: String in SKILLS:
		var lv: int = skill_level(c, id)
		out.append({"id": id, "name": SKILLS[id]["name"], "desc": SKILLS[id]["desc"], "level": lv, "max": MAX_LEVEL,
			"next_cost": lv + 1 if lv < MAX_LEVEL else 0})
	return out
