class_name MatchSimulator
extends RefCounted
## Simulação estatística de partidas que o usuário não joga (resto da rodada, carreira de técnico "simular").
##
##   var r: Dictionary = MatchSimulator.simulate(home_ctx, away_ctx, rng, {"knockout": true})
##
## Contexto de time (Dictionary): {id, players:[PlayerData...] (11 titulares na ordem da escalação + reservas),
##   formation, rating (usado se não houver jogadores)}. Use CompetitionRunner.team_context(world, team_id).
## Retorno no formato MatchResult do contrato, mais as chaves extras:
##   minutes {player_id: minutos}, lineups {home:[ids], away:[ids]}, injuries {player_id: semanas},
##   decided_by ("regular"|"extra_time"|"penalties"), extra_time_played, shootout [{team, player_id, scored}].
##
## Calibragem (temporada inteira de todas as ligas): ~2,6–2,7 gols por jogo, mandante vence ~45%, empate ~26%.
## Gols: Poisson em 6 blocos de 15 min a partir de ataque x defesa (+ componente comum que gera empates
## realistas); expulsão enfraquece o time no restante do jogo; prorrogação/pênaltis quando pedido.
##
## options:
##   neutral: bool          — campo neutro (sem vantagem de mando)
##   knockout: bool         — jogo eliminatório: se empatar (no agregado), prorrogação + pênaltis
##   extra_time / penalties: bool — controle fino (padrão = knockout)
##   agg_home_before / agg_away_before: int — gols já marcados por ESTE mandante/visitante nos jogos anteriores do confronto
##   user_player_id: String — preenche user_player com as estatísticas desse jogador
##   events: "all" | "key"  — "key" omite faltas/escanteios/impedimentos/defesas (simulação em massa)
##
## Carreira de Técnico (9A) — chaves opcionais do contexto de time:
##   tactics: TacticsData (ver scripts/career/manager/tactics.gd) → TacticsData.sim_modifiers (mentalidade, pressão,
##     linha, estilo x estilo do rival, largura, ritmo) e encaixe dos titulares nos papéis da formação (overall_at).
##   familiarity: 0..100 (familiaridade tática), manager_bonus: pontos extras (especialidade Estrategista).
## Moral e condição física (PlayerData.morale/fitness) valem para todos os times: moral média 70 = neutro
## (±0,05 por ponto), condição física média abaixo de 92 penaliza 0,15 por ponto (time cansado rende menos).

const BASE_HOME := 1.45
const BASE_AWAY := 0.97
const BASE_NEUTRAL := 1.19
const COMMON_GOALS := 0.11
const K_STRENGTH := 0.046
const BLOCK_WEIGHTS: Array[float] = [0.92, 0.96, 1.06, 0.96, 1.02, 1.08]
const SCORER_POS_W: Dictionary = {"CA": 4.4, "SA": 3.7, "PD": 3.1, "PE": 3.1, "MEI": 2.6, "MD": 1.9, "ME": 1.9, "MC": 1.4,
	"VOL": 0.75, "ALD": 0.9, "ALE": 0.9, "LD": 0.55, "LE": 0.55, "ZAG": 0.65, "GOL": 0.0}
const ASSIST_POS_W: Dictionary = {"CA": 2.2, "SA": 3.0, "PD": 3.4, "PE": 3.4, "MEI": 4.0, "MD": 3.0, "ME": 3.0, "MC": 2.4,
	"VOL": 1.2, "ALD": 2.2, "ALE": 2.2, "LD": 1.6, "LE": 1.6, "ZAG": 0.5, "GOL": 0.05}
const CARD_POS_W: Dictionary = {"CA": 0.8, "SA": 0.7, "PD": 0.6, "PE": 0.6, "MEI": 0.7, "MD": 0.8, "ME": 0.8, "MC": 1.0,
	"VOL": 1.6, "ALD": 1.0, "ALE": 1.0, "LD": 1.2, "LE": 1.2, "ZAG": 1.5, "GOL": 0.15}
const SIDES: Array[String] = ["home", "away"]
const GROUPS: Array[String] = ["GK", "DEF", "MID", "ATT"]

## Cache de pesos por jogador (dependem só de posição/atributos/características). Não vai para o save.
static var _wcache: Dictionary = {}


## [overall, peso_artilheiro, peso_assistência, peso_cartão, valor_pênalti, moral, reflexo_gol, grupo, nº_traits, posição]
static func _weights(p: Dictionary) -> Array:
	var pid: String = str(p.get("id", ""))
	var ovr: int = int(p.get("overall", 0))
	var pos: String = str(p.get("position", "MC"))
	var ntr: int = (p.get("traits", []) as Array).size()
	var c: Variant = _wcache.get(pid, null)
	if c != null:
		var ca: Array = c
		if int(ca[0]) == ovr and int(ca[8]) == ntr and str(ca[9]) == pos:
			return ca
	var a: Dictionary = p.get("attributes", {})
	var fin: float = float(a.get("finalizacao", 50))
	var sw: float = float(SCORER_POS_W.get(pos, 1.0)) * pow(fin / 70.0, 1.8) * Traits.modifier(p, "shot_accuracy") * Traits.modifier(p, "box_finishing")
	var q: float = (float(a.get("passe_curto", 50)) + float(a.get("visao", 50)) + float(a.get("cruzamento", 50))) / 210.0
	var aw: float = float(ASSIST_POS_W.get(pos, 1.0)) * q * q * Traits.modifier(p, "through_pass_accuracy")
	var cw: float = float(CARD_POS_W.get(pos, 1.0)) * (0.5 + float(a.get("agressividade", 55)) / 100.0) * Traits.modifier(p, "foul_risk")
	var pv: float = float(a.get("penalti", 50)) * Traits.modifier(p, "penalty_accuracy") * (0.2 if pos == "GOL" else 1.0)
	var out: Array = [ovr, sw, aw, cw, pv, Traits.modifier(p, "team_morale"), Traits.modifier(p, "gk_reflex"),
		Ratings.position_group(pos), ntr, pos]
	if _wcache.size() > 40000:
		_wcache.clear()
	_wcache[pid] = out
	return out


static func poisson(rng: RandomNumberGenerator, lam: float) -> int:
	if lam <= 0.0:
		return 0
	var l: float = exp(-lam)
	var k: int = 0
	var p: float = rng.randf()
	while p > l and k < 15:
		k += 1
		p *= rng.randf()
	return k


## Estado de um lado durante a simulação (arrays paralelos por participante).
class SimSide:
	var id: String = ""
	var players: Array = []      # PlayerData dos participantes (titulares + quem entrou)
	var w: Array = []            # pesos (_weights) de cada participante
	var start: Array[int] = []
	var finish: Array[int] = []
	var bench: Array = []
	var attack: float = 65.0
	var defense: float = 65.0
	var midfield: float = 65.0
	var red_minute: int = 999
	var generic: bool = true
	var tactics: Dictionary = {}
	var familiarity: float = 60.0
	var manager_bonus: float = 0.0
	var possession_mod: float = 0.0
	var card_mod: float = 1.0

	func on_pitch(i: int, m: int) -> bool:
		return start[i] <= m and finish[i] > m


static func _make_side(ctx: Dictionary) -> SimSide:
	var s := SimSide.new()
	s.id = str(ctx.get("id", ""))
	var ps: Array = ctx.get("players", [])
	var r: float = float(ctx.get("rating", 65))
	s.attack = r
	s.defense = r
	s.midfield = r
	if ps.size() < 11:
		return s
	s.generic = false
	var sums: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var cnt: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var form: float = 0.0
	var morale: float = 1.0
	var total: float = 0.0
	var mood: float = 0.0
	var fit: float = 0.0
	var tac: Variant = ctx.get("tactics", null)
	var roles: Array[Dictionary] = []
	if tac is Dictionary and not (tac as Dictionary).is_empty():
		s.tactics = tac
		s.familiarity = float(ctx.get("familiarity", 60.0))
		s.manager_bonus = float(ctx.get("manager_bonus", 0.0))
		s.card_mod = float(ctx.get("card_factor", 1.0))
		roles = Consts.formation_slots(str((tac as Dictionary).get("formation", ctx.get("formation", "4-4-2"))))
	for i: int in 11:
		var p: Dictionary = ps[i]
		var w: Array = _weights(p)
		s.players.append(p)
		s.w.append(w)
		s.start.append(0)
		s.finish.append(999)
		var o: float = float(p.get("overall", 60))
		if i < roles.size():
			# time do técnico: o jogador rende pelo papel do slot (fora de posição rende menos)
			o = float(Ratings.overall_at(p, str(roles[i]["role"])))
		mood += float(p.get("morale", 70))
		fit += float(p.get("fitness", 100))
		var gi: int = GROUPS.find(str(w[7]))
		if gi == 0:
			o *= float(w[6])
		sums[gi] += o
		cnt[gi] += 1.0
		total += o
		form += float(p.get("form", 60))
		morale = maxf(morale, float(w[5]))
	for i2: int in range(11, mini(ps.size(), 20)):
		s.bench.append(ps[i2])
	var avg: float = total / 11.0
	var gk: float = sums[0] / cnt[0] if cnt[0] > 0.0 else avg - 10.0
	var dfn: float = sums[1] / cnt[1] if cnt[1] > 0.0 else avg - 5.0
	var mid: float = sums[2] / cnt[2] if cnt[2] > 0.0 else avg
	var att: float = sums[3] / cnt[3] if cnt[3] > 0.0 else mid - 3.0
	var bonus: float = (form / 11.0 - 60.0) * 0.04 + (morale - 1.0) * 20.0
	bonus += (mood / 11.0 - 70.0) * 0.05 + minf(fit / 11.0 - 92.0, 0.0) * 0.15
	s.attack = att * 0.6 + mid * 0.4 + bonus
	s.defense = dfn * 0.55 + mid * 0.3 + gk * 0.15 + bonus
	s.midfield = mid + bonus
	return s


## Efeitos táticos (só para lados com `tactics` no contexto — times da IA sem tática ficam como antes).
static func _apply_tactics(sd: Array[SimSide]) -> void:
	for s: int in 2:
		var side: SimSide = sd[s]
		if side.tactics.is_empty():
			continue
		var m: Dictionary = TacticsData.sim_modifiers(side.tactics, sd[1 - s].tactics, side.familiarity, side.manager_bonus)
		side.attack += float(m["attack"])
		side.defense += float(m["defense"])
		side.midfield += float(m["midfield"])
		side.possession_mod = float(m["possession"])
		side.card_mod *= float(m["cards"])


## Sorteia um participante em campo no minuto `m` pelo peso de índice `wi` (1 artilheiro, 2 assistência, 3 cartão).
static func _pick(rng: RandomNumberGenerator, s: SimSide, m: int, wi: int, exclude: int = -1) -> int:
	var total: float = 0.0
	var n: int = s.players.size()
	for i: int in n:
		if i != exclude and s.on_pitch(i, m):
			total += float(s.w[i][wi])
	if total <= 0.0:
		for i2: int in n:
			if i2 != exclude and s.on_pitch(i2, m):
				return i2
		return -1
	var r: float = rng.randf() * total
	var last: int = -1
	for i3: int in n:
		if i3 != exclude and s.on_pitch(i3, m):
			last = i3
			r -= float(s.w[i3][wi])
			if r <= 0.0:
				return i3
	return last


static func _pid(s: SimSide, i: int) -> String:
	return str(s.players[i]["id"]) if i >= 0 else ""


## Simula a partida. Ver cabeçalho para `options`.
static func simulate(home: Dictionary, away: Dictionary, rng: RandomNumberGenerator, options: Dictionary = {}) -> Dictionary:
	var neutral: bool = bool(options.get("neutral", false))
	var knockout: bool = bool(options.get("knockout", false))
	var allow_et: bool = bool(options.get("extra_time", knockout))
	var allow_pens: bool = bool(options.get("penalties", knockout))
	var agg: Array[int] = [int(options.get("agg_home_before", 0)), int(options.get("agg_away_before", 0))]
	var light: bool = str(options.get("events", "all")) == "key"
	var sd: Array[SimSide] = [_make_side(home), _make_side(away)]
	_apply_tactics(sd)
	var lam: Array[float] = [
		clampf((BASE_NEUTRAL if neutral else BASE_HOME) * exp(K_STRENGTH * (sd[0].attack - sd[1].defense)), 0.1, 5.0),
		clampf((BASE_NEUTRAL if neutral else BASE_AWAY) * exp(K_STRENGTH * (sd[1].attack - sd[0].defense)), 0.1, 5.0)]
	var events: Array = []
	# substituições (3 a 5, entre 46' e 88'), reserva do mesmo setor
	for s: int in 2:
		var side: SimSide = sd[s]
		if side.generic or side.bench.is_empty():
			continue
		var avail: Array = side.bench.duplicate()
		var mins: Array[int] = []
		for i: int in rng.randi_range(3, 5):
			mins.append(rng.randi_range(46, 88))
		mins.sort()
		for m: int in mins:
			var outs: Array[int] = []
			for i2: int in side.players.size():
				if side.finish[i2] == 999 and str(side.w[i2][7]) != "GK":
					outs.append(i2)
			if outs.is_empty() or avail.is_empty():
				break
			var oi: int = outs[rng.randi_range(0, outs.size() - 1)]
			var grp: String = str(side.w[oi][7])
			var bi: int = -1
			for k: int in avail.size():
				var g: String = Ratings.position_group(str((avail[k] as Dictionary).get("position", "")))
				if g == grp:
					bi = k
					break
				if bi < 0 and g != "GK":
					bi = k
			if bi < 0:
				break
			var inp: Dictionary = avail[bi]
			avail.remove_at(bi)
			side.finish[oi] = m
			side.players.append(inp)
			side.w.append(_weights(inp))
			side.start.append(m)
			side.finish.append(999)
			events.append({"minute": m, "type": "sub", "team": SIDES[s], "player_id": str(inp["id"]), "extra": {"out": _pid(side, oi)}})
	# cartões
	var yellow: Array = [{}, {}]
	for s: int in 2:
		var side: SimSide = sd[s]
		var n_y: int = poisson(rng, (1.65 + (0.25 if s == 1 else 0.0)) * side.card_mod)
		for i: int in n_y:
			var m: int = rng.randi_range(5, 90)
			var pi: int = -1 if side.generic else _pick(rng, side, m, 3)
			var pid: String = _pid(side, pi)
			if pi >= 0 and (yellow[s] as Dictionary).has(pid):
				if rng.randf() < 0.3 and side.red_minute == 999:
					events.append({"minute": m, "type": "yellow", "team": SIDES[s], "player_id": pid, "extra": {"second": true}})
					events.append({"minute": m, "type": "red", "team": SIDES[s], "player_id": pid, "extra": {"second_yellow": true}})
					side.red_minute = m
					side.finish[pi] = m
				continue
			yellow[s][pid] = true
			events.append({"minute": m, "type": "yellow", "team": SIDES[s], "player_id": pid, "extra": {}})
		if side.red_minute == 999 and rng.randf() < 0.035:
			var m2: int = rng.randi_range(15, 88)
			var ri: int = -1 if side.generic else _pick(rng, side, m2, 3)
			if ri >= 0 and str(side.w[ri][7]) == "GK":
				ri = _pick(rng, side, m2, 3, ri)
			events.append({"minute": m2, "type": "red", "team": SIDES[s], "player_id": _pid(side, ri), "extra": {}})
			side.red_minute = m2
			if ri >= 0:
				side.finish[ri] = m2
	# gols: 6 blocos de 15 min + componente comum (gols "de resposta", deixa os empates realistas)
	var goals: Array[int] = [0, 0]
	for b: int in 6:
		var start_m: int = b * 15 + 1
		for s: int in 2:
			var l: float = lam[s] / 6.0 * BLOCK_WEIGHTS[b]
			if sd[s].red_minute < start_m:
				l *= 0.7
			if sd[1 - s].red_minute < start_m:
				l *= 1.22
			for i: int in poisson(rng, l):
				var m: int = rng.randi_range(start_m, start_m + 14)
				if (b == 2 or b == 5) and rng.randf() < 0.18:
					m = start_m + 14
				events.append(_goal(rng, sd, s, m))
				goals[s] += 1
	for i: int in poisson(rng, COMMON_GOALS):
		for s: int in 2:
			events.append(_goal(rng, sd, s, rng.randi_range(10, 88)))
			goals[s] += 1
	var et_played: bool = false
	var decided: String = "regular"
	if allow_et and goals[0] + agg[0] == goals[1] + agg[1]:
		et_played = true
		decided = "extra_time"
		for b: int in 2:
			var start_m: int = 91 + b * 15
			for s: int in 2:
				var l: float = lam[s] / 6.0 * 0.9 * (0.7 if sd[s].red_minute < start_m else 1.0)
				for i: int in poisson(rng, l):
					events.append(_goal(rng, sd, s, rng.randi_range(start_m, start_m + 14)))
					goals[s] += 1
	var pens: Array[int] = [0, 0]
	var shootout: Array = []
	if allow_pens and goals[0] + agg[0] == goals[1] + agg[1]:
		decided = "penalties"
		pens = _shootout(rng, sd, shootout)
	var end_min: int = 120 if et_played else 90
	# lesões
	var injuries: Dictionary = {}
	for s: int in 2:
		var side: SimSide = sd[s]
		if side.generic or rng.randf() > 0.045:
			continue
		var ii: int = rng.randi_range(0, side.players.size() - 1)
		var p: Dictionary = side.players[ii]
		var wks: int = int(RngUtil.weighted_pick(rng, [1, 2, 3, 4, 6, 10], [30, 25, 18, 12, 10, 5]))
		wks = maxi(1, roundi(float(wks) * Traits.modifier(p, "injury_risk")))
		injuries[str(p["id"])] = wks
		var lo: int = mini(side.start[ii] + 1, end_min)
		var hi: int = maxi(mini(side.finish[ii], end_min), lo)
		events.append({"minute": rng.randi_range(lo, hi), "type": "injury", "team": SIDES[s], "player_id": str(p["id"]), "extra": {"weeks": wks}})
	# estatísticas
	var poss: float = clampf(50.0 + (sd[0].midfield - sd[1].midfield) * 0.9 + (0.0 if neutral else 2.5) + rng.randfn(0.0, 4.0)
		+ sd[0].possession_mod - sd[1].possession_mod, 25.0, 75.0)
	var shots: Array[int] = [0, 0]
	var on_t: Array[int] = [0, 0]
	for s: int in 2:
		shots[s] = goals[s] + poisson(rng, lam[s] * 6.2 + 4.5)
		on_t[s] = mini(shots[s], goals[s] + poisson(rng, float(shots[s] - goals[s]) * 0.27))
	var saves: Array[int] = [maxi(on_t[1] - goals[1], 0), maxi(on_t[0] - goals[0], 0)]
	var stats: Dictionary = {
		"possession_home": snappedf(poss, 0.1), "shots_home": shots[0], "shots_away": shots[1],
		"shots_on_target_home": on_t[0], "shots_on_target_away": on_t[1],
		"corners_home": poisson(rng, 4.6 * poss / 50.0), "corners_away": poisson(rng, 4.6 * (100.0 - poss) / 50.0),
		"fouls_home": poisson(rng, 11.5), "fouls_away": poisson(rng, 12.0),
		"passes_home": maxi(roundi(poss * 9.2 + rng.randfn(0.0, 25.0)), 0),
		"passes_away": maxi(roundi((100.0 - poss) * 9.2 + rng.randfn(0.0, 25.0)), 0),
		"offsides_home": poisson(rng, 1.8), "offsides_away": poisson(rng, 1.8),
		"saves_home": saves[0], "saves_away": saves[1], "xg_home": snappedf(lam[0], 0.01), "xg_away": snappedf(lam[1], 0.01),
	}
	if not light:
		_flavor_events(rng, events, stats, sd)
	events.append({"minute": 45, "type": "half_time", "team": "", "player_id": "", "extra": {}})
	events.append({"minute": end_min, "type": "full_time", "team": "", "player_id": "", "extra": {}})
	events.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["minute"]) < int(y["minute"]))
	# minutos, escalações e notas
	var minutes: Dictionary = {}
	var lineups: Dictionary = {"home": [], "away": []}
	for s: int in 2:
		var side: SimSide = sd[s]
		for i: int in side.players.size():
			var pid: String = _pid(side, i)
			minutes[pid] = maxi(mini(side.finish[i], end_min) - side.start[i], 1)
			if i < 11:
				(lineups[SIDES[s]] as Array).append(pid)
	var ratings: Dictionary = _ratings(rng, sd, events, goals, minutes, saves)
	var result: Dictionary = {
		"home_goals": goals[0], "away_goals": goals[1], "home_pens": pens[0], "away_pens": pens[1], "winner_team_id": "",
		"events": events, "ratings": ratings, "stats": stats, "minutes": minutes, "lineups": lineups, "injuries": injuries,
		"decided_by": decided, "extra_time_played": et_played, "shootout": shootout, "user_player": {}, "abandoned": false,
	}
	var th: int = goals[0] + agg[0]
	var ta: int = goals[1] + agg[1]
	if th > ta or (th == ta and pens[0] > pens[1]):
		result["winner_team_id"] = sd[0].id
	elif ta > th or (th == ta and pens[1] > pens[0]):
		result["winner_team_id"] = sd[1].id
	result["user_player"] = _user_stats(rng, str(options.get("user_player_id", "")), sd, events, minutes, ratings, saves)
	return result


static func _goal(rng: RandomNumberGenerator, sd: Array[SimSide], s: int, m: int) -> Dictionary:
	var side: SimSide = sd[s]
	var team: String = SIDES[s]
	if side.generic:
		return {"minute": m, "type": "goal", "team": team, "player_id": "", "extra": {}}
	var r: float = rng.randf()
	if r < 0.03 and not sd[1 - s].generic:
		var opp: SimSide = sd[1 - s]
		var defs: Array[int] = []
		for i: int in opp.players.size():
			if opp.on_pitch(i, m) and str(opp.w[i][7]) == "DEF":
				defs.append(i)
		if not defs.is_empty():
			return {"minute": m, "type": "own_goal", "team": team, "player_id": _pid(opp, defs[rng.randi_range(0, defs.size() - 1)]), "extra": {}}
	if r < 0.11:
		var best: int = -1
		var bv: float = -1.0
		for i2: int in side.players.size():
			if side.on_pitch(i2, m) and float(side.w[i2][4]) > bv:
				bv = float(side.w[i2][4])
				best = i2
		if best >= 0 and rng.randf() < 0.3:
			best = _pick(rng, side, m, 1)
		if best >= 0:
			return {"minute": m, "type": "penalty_scored", "team": team, "player_id": _pid(side, best), "extra": {"penalty": true}}
	var si: int = _pick(rng, side, m, 1)
	var ev: Dictionary = {"minute": m, "type": "goal", "team": team, "player_id": _pid(side, si), "extra": {}}
	if si >= 0 and rng.randf() < 0.72:
		var ai: int = _pick(rng, side, m, 2, si)
		if ai >= 0:
			ev["extra"] = {"assist": _pid(side, ai)}
	return ev


static func _shootout(rng: RandomNumberGenerator, sd: Array[SimSide], kicks: Array) -> Array[int]:
	var takers: Array = [[], []]
	var gk_q: Array[float] = [65.0, 65.0]
	for s: int in 2:
		var side: SimSide = sd[s]
		var list: Array = []
		for i: int in side.players.size():
			if side.finish[i] >= 200:
				list.append(side.players[i])
				if str(side.w[i][7]) == "GK":
					gk_q[s] = float((side.players[i].get("attributes", {}) as Dictionary).get("gol_reflexo", 65)) * Traits.modifier(side.players[i], "gk_penalty_save")
		if list.is_empty():
			list = [{"id": "", "attributes": {"penalti": 65, "compostura": 65}}]
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float((a.get("attributes", {}) as Dictionary).get("penalti", 50)) > float((b.get("attributes", {}) as Dictionary).get("penalti", 50)))
		takers[s] = list
	var score: Array[int] = [0, 0]
	var rnd: int = 0
	while true:
		for s: int in 2:
			var list2: Array = takers[s]
			var p: Dictionary = list2[rnd % list2.size()]
			var a: Dictionary = p.get("attributes", {})
			var prob: float = 0.74 + (float(a.get("penalti", 60)) - 70.0) * 0.004 + (float(a.get("compostura", 60)) - 70.0) * 0.002
			prob *= Traits.modifier(p, "penalty_composure")
			prob -= (gk_q[1 - s] - 70.0) * 0.003
			var ok: bool = rng.randf() < clampf(prob, 0.45, 0.93)
			if ok:
				score[s] += 1
			kicks.append({"team": SIDES[s], "player_id": str(p.get("id", "")), "scored": ok})
		rnd += 1
		if rnd < 5:
			var left: int = 5 - rnd
			if score[0] > score[1] + left or score[1] > score[0] + left:
				break
			continue
		if score[0] != score[1]:
			break
		if rnd > 30:
			score[0] += 1
			break
	return score


static func _flavor_events(rng: RandomNumberGenerator, events: Array, stats: Dictionary, sd: Array[SimSide]) -> void:
	var types: Array[String] = ["corner", "foul", "offside", "save"]
	for s: int in 2:
		var side: SimSide = sd[s]
		var suffix: String = "_home" if s == 0 else "_away"
		var keys: Array[String] = ["corners" + suffix, "fouls" + suffix, "offsides" + suffix, "saves" + suffix]
		var gk_id: String = ""
		for i: int in side.players.size():
			if str(side.w[i][7]) == "GK":
				gk_id = _pid(side, i)
				break
		for t: int in 4:
			for k: int in int(stats.get(keys[t], 0)):
				var m: int = rng.randi_range(1, 90)
				var pid: String = gk_id if types[t] == "save" else ""
				if pid == "" and not side.generic:
					pid = _pid(side, _pick(rng, side, m, 3 if types[t] == "foul" else 1))
				events.append({"minute": m, "type": types[t], "team": SIDES[s], "player_id": pid, "extra": {}})


static func _ratings(rng: RandomNumberGenerator, sd: Array[SimSide], events: Array, goals: Array[int], minutes: Dictionary,
		saves: Array[int]) -> Dictionary:
	var out: Dictionary = {}
	var bonus: Dictionary = {}
	var scored: Dictionary = {}
	for e: Dictionary in events:
		var pid: String = str(e.get("player_id", ""))
		if pid == "":
			continue
		match str(e["type"]):
			"goal", "penalty_scored":
				bonus[pid] = float(bonus.get(pid, 0.0)) + (0.7 if scored.has(pid) else 0.9)
				scored[pid] = true
				var ast: String = str((e.get("extra", {}) as Dictionary).get("assist", ""))
				if ast != "":
					bonus[ast] = float(bonus.get(ast, 0.0)) + 0.55
			"own_goal":
				bonus[pid] = float(bonus.get(pid, 0.0)) - 0.8
			"yellow":
				bonus[pid] = float(bonus.get(pid, 0.0)) - 0.25
			"red":
				bonus[pid] = float(bonus.get(pid, 0.0)) - 1.5
			"penalty_missed":
				bonus[pid] = float(bonus.get(pid, 0.0)) - 0.6
	for s: int in 2:
		var side: SimSide = sd[s]
		if side.generic:
			continue
		var conceded: int = goals[1 - s]
		var res: float = 0.35 if goals[s] > conceded else (-0.3 if goals[s] < conceded else 0.0)
		var avg: float = 0.0
		for p: Dictionary in side.players:
			avg += float(p.get("overall", 60))
		avg /= float(side.players.size())
		for i: int in side.players.size():
			var p2: Dictionary = side.players[i]
			var pid2: String = str(p2["id"])
			var g: String = str(side.w[i][7])
			var r: float = 6.1 + res + (float(p2.get("overall", 60)) - avg) * 0.03 + rng.randfn(0.0, 0.45) + float(bonus.get(pid2, 0.0))
			if g == "GK":
				r += minf(float(saves[s]) * 0.12, 0.8) - float(conceded) * 0.25 + (0.6 if conceded == 0 else 0.0)
			elif g == "DEF":
				r += -float(conceded) * 0.2 + (0.4 if conceded == 0 else 0.0)
			elif g == "MID" and conceded == 0:
				r += 0.15
			var mins: int = int(minutes.get(pid2, 90))
			if mins < 30:
				r = lerpf(6.0, r, float(mins) / 30.0)
			out[pid2] = snappedf(clampf(r, 3.0, 10.0), 0.1)
	return out


static func _user_stats(rng: RandomNumberGenerator, upid: String, sd: Array[SimSide], events: Array, minutes: Dictionary,
		ratings: Dictionary, saves: Array[int]) -> Dictionary:
	var u: Dictionary = {"minutes": 0, "goals": 0, "assists": 0, "shots": 0, "passes": 0, "passes_completed": 0,
		"tackles": 0, "saves": 0, "rating": 6.0, "cards": 0}
	if upid == "" or not minutes.has(upid):
		return u
	var p: Dictionary = {}
	var side_i: int = 0
	for s: int in 2:
		for q: Dictionary in sd[s].players:
			if str(q["id"]) == upid:
				p = q
				side_i = s
	var mins: int = int(minutes[upid])
	u["minutes"] = mins
	u["rating"] = float(ratings.get(upid, 6.0))
	for e: Dictionary in events:
		var t: String = str(e["type"])
		if str(e.get("player_id", "")) == upid:
			if t == "goal" or t == "penalty_scored":
				u["goals"] = int(u["goals"]) + 1
			elif t == "yellow" or t == "red":
				u["cards"] = int(u["cards"]) + 1
		if str((e.get("extra", {}) as Dictionary).get("assist", "")) == upid:
			u["assists"] = int(u["assists"]) + 1
	var g: String = Ratings.position_group(str(p.get("position", "MC")))
	var f: float = float(mins) / 90.0
	var pass_base: float = {"GK": 25.0, "DEF": 45.0, "MID": 55.0, "ATT": 28.0}.get(g, 40.0)
	u["passes"] = maxi(roundi(pass_base * f + rng.randfn(0.0, 5.0)), 0)
	var acc: float = clampf(float((p.get("attributes", {}) as Dictionary).get("passe_curto", 60)) / 100.0 + 0.08, 0.5, 0.95)
	u["passes_completed"] = roundi(float(u["passes"]) * acc)
	u["shots"] = int(u["goals"]) + poisson(rng, float({"GK": 0.0, "DEF": 0.4, "MID": 1.0, "ATT": 2.2}.get(g, 1.0)) * f)
	u["tackles"] = poisson(rng, float({"GK": 0.1, "DEF": 2.6, "MID": 2.0, "ATT": 0.6}.get(g, 1.0)) * f)
	if g == "GK":
		u["saves"] = saves[side_i]
	return u
