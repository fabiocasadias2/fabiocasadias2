class_name Progression
extends RefCounted
## Evolução equilibrada de jogadores.
## Carreira de jogador (usuário): ganha XP em treinos (nota 0–10) e partidas e GASTA XP em pontos de atributo
## (custo crescente por ponto, teto pelo potencial e pela idade). Características desbloqueáveis por requisitos.
## IA (todos os outros): `yearly_update` 1x por ano (semana 27, virada da temporada europeia) — crescimento até o
## potencial conforme idade e minutos jogados, declínio após ~31 anos, aposentadoria.
##
## Ritmo de referência (usuário bem avaliado): ~10–14 mil XP por temporada → +2 a +4 de overall por ano
## dos 17 aos 23 anos, desacelerando perto do potencial.

const PHYSICAL: Array[String] = ["velocidade", "aceleracao", "agilidade", "equilibrio", "folego", "impulsao", "forca", "reacao"]
const GK_ATTRS: Array[String] = ["gol_reflexo", "gol_mergulho", "gol_manejo", "gol_posicionamento", "gol_reposicao"]
## Peso da competição no XP de partida.
const COMP_WEIGHTS: Dictionary = {
	"league": 1.0, "cup": 1.1, "state": 0.9, "supercup": 1.1, "continental": 1.3, "world_club": 1.4,
	"qualifier": 1.4, "world_cup": 1.7, "nations_cup": 1.5, "friendly": 0.5, "youth": 0.6, "training": 0.4,
}
## Tipos de treino (minijogos) e atributos que mais evoluem com eles (para sugestões).
const TRAINING_FOCUS: Dictionary = {
	"falta": ["cobranca_falta", "curva", "forca_chute"],
	"penalti": ["penalti", "compostura", "finalizacao"],
	"finalizacao": ["finalizacao", "forca_chute", "posicionamento", "chute_longe"],
	"passe": ["passe_curto", "passe_longo", "visao", "cruzamento"],
	"drible": ["drible", "controle_bola", "agilidade", "equilibrio"],
	"goleiro": ["gol_reflexo", "gol_mergulho", "gol_manejo", "gol_posicionamento"],
	"fisico": ["velocidade", "aceleracao", "folego", "forca"],
	"defesa": ["marcacao", "desarme", "interceptacao", "carrinho"],
}


# --------------------------------------------------------------------------------------------- XP

static func _age_learn_factor(age: int) -> float:
	if age <= 18:
		return 1.25
	if age <= 21:
		return 1.15
	if age <= 27:
		return 1.0
	if age <= 30:
		return 0.85
	return 0.7


## XP de um treino com nota 0–10 (10 → ~125 XP para um jovem).
static func training_xp(score: float, player: Dictionary = {}, _kind: String = "") -> int:
	var s: float = clampf(score, 0.0, 10.0)
	var xp: float = pow(s, 1.5) * 3.6 + 5.0
	xp *= _age_learn_factor(int(player.get("age", 22)))
	xp *= Traits.modifier(player, "xp_gain") if not player.is_empty() else 1.0
	return roundi(xp)


## XP de uma partida. `comp_kind` é o `kind` da competição (league, cup, continental, world_cup...).
static func match_xp(player: Dictionary, minutes: int, rating: float, goals: int = 0, assists: int = 0,
		comp_kind: String = "league", clean_sheet: bool = false) -> int:
	if minutes <= 0:
		return 0
	var base: float = 30.0 + (rating - 6.0) * 18.0 + float(goals) * 14.0 + float(assists) * 9.0
	if clean_sheet:
		base += 10.0
	base = maxf(base, 8.0)
	var xp: float = base * clampf(float(minutes) / 90.0, 0.15, 1.33) * float(COMP_WEIGHTS.get(comp_kind, 1.0))
	xp *= _age_learn_factor(int(player.get("age", 22))) * Traits.modifier(player, "xp_gain")
	return maxi(roundi(xp), 5)


## Soma XP ao jogador (campo `xp`, saldo disponível; `xp_total` histórico). Retorna o saldo.
static func add_xp(player: Dictionary, amount: int) -> int:
	player["xp"] = int(player.get("xp", 0)) + maxi(amount, 0)
	player["xp_total"] = int(player.get("xp_total", 0)) + maxi(amount, 0)
	return int(player["xp"])


# --------------------------------------------------------------------------------------------- custo / teto

## Custo em XP do próximo ponto do atributo (cresce com o valor e após os 30 anos).
static func attribute_cost(player: Dictionary, attr: String) -> int:
	var v: int = int((player.get("attributes", {}) as Dictionary).get(attr, 40))
	var cost: float = 40.0 + 4.0 * pow(float(maxi(v, 30) - 30), 1.45)
	var age: int = int(player.get("age", 22))
	if age > 30:
		cost *= 1.0 + 0.15 * float(age - 30)
	# atributos-chave da posição custam um pouco mais (pesam mais no overall)
	var w: float = float(Ratings.weights_for(str(player.get("position", "MC"))).get(attr, 0.0))
	cost *= 1.0 + w
	return roundi(cost)


## Teto do atributo pela idade (físico só amadurece perto dos 20) e por ser goleiro/linha.
static func attribute_cap(player: Dictionary, attr: String) -> int:
	var age: int = int(player.get("age", 22))
	var cap: int = 99
	if attr in PHYSICAL:
		if age <= 16:
			cap = 78
		elif age <= 18:
			cap = 86
		elif age <= 19:
			cap = 92
	var is_gk: bool = str(player.get("position", "")) == "GOL"
	if attr in GK_ATTRS and not is_gk:
		cap = mini(cap, 40)
	return cap


## {ok, cost, reason}: se o jogador pode comprar +1 no atributo.
static func can_upgrade(player: Dictionary, attr: String) -> Dictionary:
	var attrs: Dictionary = player.get("attributes", {})
	if not attrs.has(attr):
		return {"ok": false, "cost": 0, "reason": "Atributo desconhecido"}
	var cost: int = attribute_cost(player, attr)
	var v: int = int(attrs[attr])
	if v >= attribute_cap(player, attr):
		return {"ok": false, "cost": cost, "reason": "Limite atual do atributo"}
	var pos: String = str(player.get("position", "MC"))
	var trial: Dictionary = attrs.duplicate()
	trial[attr] = v + 1
	if Ratings.overall(trial, pos) > int(player.get("potential", 99)):
		return {"ok": false, "cost": cost, "reason": "Potencial atingido"}
	if int(player.get("xp", 0)) < cost:
		return {"ok": false, "cost": cost, "reason": "XP insuficiente"}
	return {"ok": true, "cost": cost, "reason": ""}


## Compra +1 no atributo (gasta XP, recalcula overall e valor). Retorna true se aplicou.
static func upgrade(player: Dictionary, attr: String) -> bool:
	var chk: Dictionary = can_upgrade(player, attr)
	if not bool(chk["ok"]):
		return false
	player["xp"] = int(player.get("xp", 0)) - int(chk["cost"])
	var attrs: Dictionary = player["attributes"]
	attrs[attr] = int(attrs[attr]) + 1
	refresh_derived(player)
	return true


## Atributos recomendados para evoluir (maior ganho de overall por XP).
static func recommended_upgrades(player: Dictionary, count: int = 5) -> Array[String]:
	var pos: String = str(player.get("position", "MC"))
	var w: Dictionary = Ratings.weights_for(pos)
	var scored: Array = []
	for a: String in w:
		var cost: int = attribute_cost(player, a)
		var v: int = int((player.get("attributes", {}) as Dictionary).get(a, 40))
		if v >= attribute_cap(player, a):
			continue
		scored.append([float(w[a]) / float(cost), a])
	scored.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
	var out: Array[String] = []
	for i: int in mini(count, scored.size()):
		out.append(str(scored[i][1]))
	return out


## Gasta o XP automaticamente nos atributos recomendados (uso: IA / botão "distribuir automaticamente").
static func auto_spend(player: Dictionary, max_points: int = 200) -> int:
	var spent: int = 0
	while spent < max_points:
		var recs: Array[String] = recommended_upgrades(player, 3)
		var done: bool = false
		for a: String in recs:
			if upgrade(player, a):
				spent += 1
				done = true
				break
		if not done:
			break
	return spent


# --------------------------------------------------------------------------------------------- derivados

## Recalcula overall, alt_positions (se ausentes), valor e salário de referência.
static func refresh_derived(player: Dictionary, league_prestige: int = -1, wage_factor: float = -1.0, team_prestige: int = -1) -> void:
	var pos: String = str(player.get("position", "MC"))
	var attrs: Dictionary = player.get("attributes", {})
	player["overall"] = Ratings.overall(attrs, pos)
	if int(player["overall"]) > int(player.get("potential", 0)):
		player["potential"] = player["overall"]
	if league_prestige < 0:
		league_prestige = int(player.get("_league_prestige", 3))
	else:
		player["_league_prestige"] = league_prestige
	player["value"] = Ratings.market_value(int(player["overall"]), int(player.get("age", 25)), int(player.get("potential", 0)),
		league_prestige, pos)
	if wage_factor >= 0.0:
		player["wage"] = Ratings.wage(int(player["overall"]), int(player.get("age", 25)), wage_factor,
			team_prestige if team_prestige > 0 else 3)


# --------------------------------------------------------------------------------------------- características

## Ids de características que o jogador acabou de cumprir os requisitos (não adiciona).
static func new_trait_unlocks(player: Dictionary) -> Array[String]:
	return Traits.unlockable_now(player)


static func unlock_trait(player: Dictionary, trait_id: String) -> bool:
	return Traits.add_trait(player, trait_id, false)


# --------------------------------------------------------------------------------------------- anual (IA)

## Ajusta atributos para o overall alvo (positivo = cresce nos atributos da posição; negativo = declínio).
static func shift_overall(player: Dictionary, delta: int, rng: RandomNumberGenerator) -> void:
	if delta == 0:
		return
	var pos: String = str(player.get("position", "MC"))
	var attrs: Dictionary = player["attributes"]
	var w: Dictionary = Ratings.weights_for(pos)
	var target: int = clampi(int(player.get("overall", 50)) + delta, 1, 99)
	# todos os atributos que pesam mudam ~delta (com variação), depois corrige o resíduo
	for a: String in w:
		var v: int = int(attrs[a]) + delta + rng.randi_range(-1, 1)
		attrs[a] = clampi(v, 10, attribute_cap(player, a) if delta > 0 else 99)
	for i: int in 4:
		var diff: int = target - Ratings.overall(attrs, pos)
		if diff == 0:
			break
		for a2: String in w:
			attrs[a2] = clampi(int(attrs[a2]) + diff, 10, attribute_cap(player, a2) if diff > 0 else 99)
	# pequenas variações nos atributos secundários
	for i2: int in 3:
		var k: String = Consts.ATTRIBUTES[rng.randi_range(0, Consts.ATTRIBUTES.size() - 1)]
		if w.has(k):
			continue
		attrs[k] = clampi(int(attrs.get(k, 40)) + (1 if delta > 0 else -1), 10, 99)


## Declínio físico anual após os 30 (velocidade/aceleração primeiro). Retorna pontos perdidos.
static func age_decline(player: Dictionary, rng: RandomNumberGenerator) -> int:
	var age: int = int(player.get("age", 25))
	if age < 30:
		return 0
	var attrs: Dictionary = player["attributes"]
	var lost: int = 0
	var phys_loss: int = clampi(age - 29, 1, 7)
	for a: String in ["velocidade", "aceleracao", "agilidade", "folego", "reacao", "equilibrio", "impulsao"]:
		var l: int = rng.randi_range(maxi(phys_loss - 2, 0), phys_loss)
		if a == "reacao" and age < 33:
			l = mini(l, 1)
		attrs[a] = maxi(int(attrs.get(a, 40)) - l, 10)
		lost += l
	if age >= 33:
		for a: String in ["drible", "controle_bola", "finalizacao", "desarme", "marcacao", "gol_reflexo", "gol_mergulho"]:
			var l2: int = rng.randi_range(0, mini(age - 32, 3))
			attrs[a] = maxi(int(attrs.get(a, 40)) - l2, 10)
			lost += l2
	# experiência compensa um pouco a parte mental
	for a: String in ["visao", "compostura", "posicionamento", "gol_posicionamento"]:
		if rng.randf() < 0.5:
			attrs[a] = mini(int(attrs.get(a, 40)) + 1, 99)
	return lost


## Probabilidade de aposentar ao fim da temporada.
static func retirement_chance(player: Dictionary) -> float:
	var age: int = int(player.get("age", 25))
	if str(player.get("position", "")) == "GOL":
		age -= 2
	var o: int = int(player.get("overall", 60))
	if age < 32:
		return 0.0
	if age >= 40:
		return 1.0
	var c: float = [0.04, 0.10, 0.2, 0.33, 0.48, 0.62, 0.78, 0.9][age - 32]
	if o >= 80:
		c *= 0.55
	elif o < 62:
		c *= 1.4
	return clampf(c, 0.0, 1.0)


## Evolução anual de um jogador da IA. `minutes_share` 0..1 (fração de minutos jogados na temporada).
## Retorna {before, after, retired: bool}.
static func yearly_update(player: Dictionary, rng: RandomNumberGenerator, minutes_share: float = 0.5) -> Dictionary:
	var before: int = int(player.get("overall", 50))
	var age: int = int(player.get("age", 25))
	var pot: int = int(player.get("potential", before))
	var gap: int = maxi(pot - before, 0)
	var delta: int = 0
	if age <= 23:
		var f: float = lerpf(0.18, 0.42, clampf(minutes_share, 0.0, 1.0)) + rng.randf_range(-0.06, 0.1)
		delta = mini(roundi(float(gap) * f + rng.randf_range(0.0, 1.2)), gap)
	elif age <= 27:
		delta = mini(roundi(float(gap) * rng.randf_range(0.2, 0.5)), gap)
	elif age <= 29:
		delta = rng.randi_range(-1, 1) if gap == 0 else mini(1, gap)
	if delta != 0:
		shift_overall(player, delta, rng)
	if age >= 30:
		age_decline(player, rng)
	# potencial jovem oscila um pouco (surpresas e decepções)
	if age <= 21:
		player["potential"] = clampi(pot + rng.randi_range(-2, 2), int(player.get("overall", 0)), 95)
	refresh_derived(player)
	if int(player["potential"]) < int(player["overall"]) or age >= 27:
		player["potential"] = maxi(int(player["overall"]), mini(int(player["potential"]), int(player["overall"]) + maxi(0, 27 - age)))
	var retired: bool = rng.randf() < retirement_chance(player)
	return {"before": before, "after": int(player["overall"]), "retired": retired}
