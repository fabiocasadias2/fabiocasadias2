extends RefCounted
## Testes do motor da partida (Agente 5): física da bola (quique, rolamento, gol só com a bola inteira além da
## linha, traves, rede, KickSolver), partidas IA×IA aceleradas sem visual (terminam, placar plausível, MatchResult
## completo, notas), regras forçadas (lateral, escanteio, tiro de meta, falta → cartão, 2 amarelos = expulsão,
## impedimento, substituição), disputa de pênaltis no empate, jogador do usuário entrando do banco, táticas
## em jogo e bot humano (InputHub virtual) no modo "team".
## Agente 5B: frequência de bola fora (laterais/escanteios/tiros de meta) em IA×IA, mão na bola forçada (falta e
## pênalti, cartão, estatística, evento), replay com ações gravadas e reproduzidas, e proteção do jogador do
## usuário na carreira (cansaço comum não tira; lesão tira com aviso; depois escolhe assistir/simular).

var failures: Array[String] = []
var passed: int = 0
var host: Node


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append(label)
		printerr("  [FALHOU] ", label)


func run(p_host: Node) -> Array[String]:
	host = p_host
	SceneRouter.navigation_blocked = true
	_test_ball_physics()
	_test_kick_solver()
	await _test_ai_matches()
	await _test_forced_rules()
	await _test_shootout()
	await _test_user_from_bench()
	await _test_bot_team_mode()
	await _test_handball()
	await _test_replay_actions()
	await _test_user_protection()
	InputHub.release_all_virtual()
	Engine.time_scale = 1.0
	print("  test_match: %d ok, %d falhas" % [passed, failures.size()])
	return failures


# ============================================================================================ bola

func _sim_ball(b: Ball, secs: float) -> void:
	var n: int = int(secs * 60.0)
	for i: int in n:
		b.step(1.0 / 60.0)


func _test_ball_physics() -> void:
	var b := Ball.new()
	# quique: solta de 2 m
	b.reset_to(Vector3(0, 2.0, 0))
	var max_after: float = 0.0
	var bounced: bool = false
	var prev_vy: float = 0.0
	for i: int in 240:
		b.step(1.0 / 60.0)
		if prev_vy < 0.0 and b.vel.y > 0.0:
			bounced = true
		if bounced:
			max_after = maxf(max_after, b.pos.y)
		prev_vy = b.vel.y
	check(bounced, "bola quica")
	check(max_after > 0.4 and max_after < 1.0, "altura do 1º quique plausível (%.2f m de 2 m)" % max_after)
	_sim_ball(b, 6.0)
	check(b.pos.y < Ball.R + 0.01 and b.vel.length() < 0.05, "bola assenta no chão")
	# rolamento: velocidade inicial → distância prevista
	b.reset_to(Vector3(-30, Ball.R, 0))
	b.kick(Vector3(10, 0, 0), Vector3.ZERO, null, "pass")
	_sim_ball(b, 12.0)
	var expect: float = Ball.ground_range(10.0)
	var got: float = b.pos.x + 30.0
	check(absf(got - expect) / expect < 0.06, "rolamento: %.1f m (esperado %.1f)" % [got, expect])
	check(b.vel.length() < 0.01, "bola rolando para")
	check(expect > 18.0 and expect < 40.0, "passe de 10 m/s rola 18–40 m (%.1f)" % expect)
	var v0: float = Ball.ground_speed_for(20.0, 4.0)
	b.reset_to(Vector3(0, Ball.R, 0))
	b.kick(Vector3(v0, 0, 0), Vector3.ZERO, null, "pass")
	var t_hit: float = -1.0
	for i: int in 600:
		b.step(1.0 / 60.0)
		if b.pos.x >= 20.0:
			t_hit = i / 60.0
			check(absf(b.vel.x - 4.0) < 0.35, "passe chega com a velocidade pedida (%.2f)" % b.vel.x)
			break
	check(t_hit > 0.0, "passe rasteiro alcança 20 m")
	# gol: só quando a bola inteira cruza a linha
	var p := Vector3(Consts.HALF_LENGTH + Ball.R * 0.5, 0.5, 0.0)
	check(Ball.goal_side(p) == 0, "bola sobre a linha não é gol")
	p.x = Consts.HALF_LENGTH + Ball.R + 0.01
	check(Ball.goal_side(p) == 1, "bola inteira além da linha é gol (+X)")
	p.x = -p.x
	check(Ball.goal_side(p) == -1, "gol no lado −X")
	p.z = Consts.GOAL_WIDTH * 0.5 + 0.2
	check(Ball.goal_side(p) == 0, "fora das traves não é gol")
	p = Vector3(Consts.HALF_LENGTH + 0.5, Consts.GOAL_HEIGHT + 0.2, 0)
	check(Ball.goal_side(p) == 0, "acima do travessão não é gol")
	# trave: chute na trave volta
	b.reset_to(Vector3(Consts.HALF_LENGTH - 6.0, 1.0, Consts.GOAL_WIDTH * 0.5 + 0.06))
	b.kick(Vector3(22.0, 0.6, 0.0), Vector3.ZERO, null, "shoot")
	var hit_post: bool = false
	for i: int in 60:
		b.step(1.0 / 60.0)
		if b.vel.x < 0.0:
			hit_post = true
			break
	check(hit_post, "trave rebate a bola")
	# rede: chute no meio do gol fica dentro
	b.reset_to(Vector3(Consts.HALF_LENGTH - 8.0, 0.8, 0.5))
	b.kick(Vector3(28.0, 1.2, 0.3), Vector3.ZERO, null, "shoot")
	var scored: bool = false
	for i: int in 240:
		b.step(1.0 / 60.0)
		if Ball.goal_side(b.pos) == 1:
			scored = true
	check(scored, "chute no meio entra")
	check(b.pos.x < Consts.HALF_LENGTH + Consts.GOAL_DEPTH + Ball.R + 0.01 and b.pos.x > Consts.HALF_LENGTH, "rede segura a bola (x=%.2f)" % b.pos.x)
	# efeito: curva lateral com spin
	b.reset_to(Vector3(0, 0.3, 0))
	b.kick(Vector3(25, 4, 0), Vector3(0, -9, 0), null, "shoot")
	_sim_ball(b, 1.0)
	check(absf(b.pos.z) > 0.6, "efeito Magnus curva a bola (%.2f m)" % b.pos.z)
	# previsão
	b.reset_to(Vector3(0, 1.0, 0))
	b.kick(Vector3(15, 6, 2), Vector3.ZERO, null, "lob")
	var pred: Vector3 = b.predicted_at(0.8)
	_sim_ball(b, 0.8)
	check(pred.distance_to(b.pos) < 0.25, "previsão da trajetória (erro %.2f m)" % pred.distance_to(b.pos))
	b.free()


func _test_kick_solver() -> void:
	var from := Vector3(0, Ball.R, 0)
	var to := Vector3(30, Ball.R, 8)
	var v: Vector3 = KickSolver.air_to_point(from, to, 1.6)
	var end: Vector3 = Ball.simulate_air(from, v, Vector3.ZERO, 1.6)
	check(end.distance_to(to) < 0.3, "KickSolver lançamento acerta o alvo (erro %.2f)" % end.distance_to(to))
	var s: Vector3 = KickSolver.shot(Vector3(30, Ball.R, 0), Vector3(52.5, 2.0, 3.0), 28.0, Vector3(0, -8, 0))
	check(s.length() > 20.0 and s.length() < 36.0, "chute com velocidade plausível (%.1f)" % s.length())


# ============================================================================================ partidas

func _new_match(overrides: Dictionary, steps: int = 40) -> MatchEngine:
	var teams: Array[Dictionary] = GameData.all_teams()
	var h: String = str(overrides.get("home_team_id", teams[0]["id"]))
	var a: String = str(overrides.get("away_team_id", teams[3 % teams.size()]["id"]))
	var base: Dictionary = {"half_minutes": 1.0, "control_mode": "spectate", "user_side": "none", "extra_time": false,
		"penalties": false}
	base.merge(overrides, true)
	GameState.pending_match = GameState.build_match_config(h, a, base)
	var m: MatchEngine = load("res://scenes/match/match.tscn").instantiate()
	m.set_meta("headless_test", true)
	m.fast_steps = steps
	host.add_child(m)
	return m


func _wait_finished(m: MatchEngine, max_frames: int = 6000) -> bool:
	var f: int = 0
	while not m.finished and f < max_frames:
		await host.get_tree().physics_frame
		f += 1
	return m.finished


func _test_ai_matches() -> void:
	var totals: Dictionary = {}
	var total_goals: int = 0
	var t0: int = Time.get_ticks_msec()
	var steps_total: float = 0.0
	for i: int in 3:
		var teams: Array[Dictionary] = GameData.all_teams()
		var m: MatchEngine = _new_match({"home_team_id": str(teams[(i * 5) % teams.size()]["id"]),
			"away_team_id": str(teams[(i * 5 + 2) % teams.size()]["id"]), "half_minutes": 1.5, "seed": 100 + i})
		var ok: bool = await _wait_finished(m)
		check(ok, "partida IA×IA %d termina" % i)
		steps_total += m.sim_time * 60.0
		var r: Dictionary = GameState.last_match_result
		var hg: int = int(r.get("home_goals", -1))
		var ag: int = int(r.get("away_goals", -1))
		check(hg >= 0 and ag >= 0 and hg + ag <= 12, "placar plausível %d x %d" % [hg, ag])
		total_goals += hg + ag
		for k: String in GameState.empty_match_result():
			check(r.has(k), "MatchResult tem '%s'" % k)
		var st: Dictionary = r.get("stats", {})
		check(float(st.get("possession_home", 0)) > 15.0 and float(st.get("possession_home", 0)) < 85.0, "posse plausível")
		check(int(st.get("passes_home", 0)) + int(st.get("passes_away", 0)) > 20, "houve passes (%d)" % (int(st.get("passes_home", 0)) + int(st.get("passes_away", 0))))
		check(int(st.get("shots_home", 0)) + int(st.get("shots_away", 0)) > 0, "houve finalizações")
		var ratings: Dictionary = r.get("ratings", {})
		check(ratings.size() >= 22, "notas para todos os jogadores (%d)" % ratings.size())
		var rating_ok: bool = true
		for pid: String in ratings:
			var v: float = float(ratings[pid])
			if v < 0.0 or v > 10.0:
				rating_ok = false
		check(rating_ok, "notas entre 0 e 10")
		var goal_events: int = 0
		for e: Dictionary in r.get("events", []):
			totals[e["type"]] = int(totals.get(e["type"], 0)) + 1
			if str(e["type"]) in ["goal", "own_goal"]:
				goal_events += 1
			check(int(e["minute"]) >= 0 and int(e["minute"]) <= 135, "minuto do evento válido")
		check(goal_events == hg + ag, "eventos de gol batem com o placar")
		for k2: String in ["corners", "throw_ins", "goal_kicks", "fouls", "offsides", "handballs"]:
			totals["stat_" + k2] = int(totals.get("stat_" + k2, 0)) + int(st.get(k2 + "_home", 0)) + int(st.get(k2 + "_away", 0))
		m.queue_free()
		await host.get_tree().process_frame
	var ms: float = float(Time.get_ticks_msec() - t0)
	print("  partidas IA×IA: gols %d, eventos %s" % [total_goals, str(totals)])
	print("  custo da simulação (sem visual): %.3f ms por passo de 60 Hz" % (ms / maxf(steps_total, 1.0)))
	check(int(totals.get("half_time", 0)) >= 3, "intervalo em todas as partidas")
	check(int(totals.get("stat_fouls", 0)) > 0, "faltas acontecem em jogo corrido")
	check(total_goals > 0, "gols acontecem")
	# Agente 5B: bola sai de jogo com frequência realista (3 partidas de 2×1,5 min ≈ 9 min de jogo; a 90' a meta
	# é 30–45 laterais e 8–12 escanteios — aqui o piso é bem mais baixo que a média medida para não oscilar)
	var outs: int = int(totals.get("stat_throw_ins", 0))
	var ends: int = int(totals.get("stat_corners", 0)) + int(totals.get("stat_goal_kicks", 0))
	print("  bola fora (3 partidas): laterais %d, escanteios %d, tiros de meta %d" % [outs,
		int(totals.get("stat_corners", 0)), int(totals.get("stat_goal_kicks", 0))])
	check(outs >= 12, "laterais acontecem com frequência (%d)" % outs)
	check(ends >= 4, "bola sai pela linha de fundo (escanteios + tiros de meta = %d)" % ends)


# ============================================================================================ regras forçadas

func _step_until(m: MatchEngine, cond: Callable, max_frames: int = 600) -> bool:
	var f: int = 0
	while not cond.call() and f < max_frames:
		await host.get_tree().physics_frame
		f += 1
	return cond.call()


func _test_forced_rules() -> void:
	var m: MatchEngine = _new_match({"half_minutes": 4.0, "seed": 7}, 4)
	var r: MatchRules = m.rules
	check(await _step_until(m, func() -> bool: return r.state == "PLAYING"), "saída de bola leva ao jogo")
	var home: TeamAI = m.teams["home"]
	var away: TeamAI = m.teams["away"]
	var d: int = m.attack_dir("home")
	# lateral
	var hp: Footballer = home.active_players()[5]
	m.ball.reset_to(Vector3(5, Ball.R, 33.0))
	m.ball.kick(Vector3(0, 0, 8), Vector3.ZERO, hp, "pass")
	check(await _step_until(m, func() -> bool: return r.state == "THROW_IN"), "bola pela lateral → lateral")
	check(r.restart_side == "away", "lateral para o adversário de quem tocou por último")
	check(await _step_until(m, func() -> bool: return r.state == "PLAYING", 900), "lateral cobrado")
	# escanteio: defensor (away) manda pela linha de fundo do próprio gol
	var ap: Footballer = away.active_players()[3]
	m.ball.reset_to(Vector3(d * 50.0, Ball.R, 12.0))
	m.ball.kick(Vector3(d * 9.0, 0, 0), Vector3.ZERO, ap, "clear")
	check(await _step_until(m, func() -> bool: return r.state == "CORNER"), "defensor pela linha de fundo → escanteio")
	check(r.restart_side == "home", "escanteio para o atacante")
	check(await _step_until(m, func() -> bool: return r.state == "PLAYING", 900), "escanteio cobrado")
	# tiro de meta: atacante (home) manda pela linha de fundo
	await _step_until(m, func() -> bool: return r.state == "PLAYING")
	m.ball.reset_to(Vector3(d * 50.0, Ball.R, -14.0))
	m.ball.kick(Vector3(d * 9.0, 0, 0), Vector3.ZERO, hp, "shoot")
	check(await _step_until(m, func() -> bool: return r.state == "GOAL_KICK"), "atacante pela linha de fundo → tiro de meta")
	check(r.restart_taker != null and r.restart_taker.is_goalkeeper, "goleiro cobra o tiro de meta")
	check(await _step_until(m, func() -> bool: return r.state == "PLAYING", 900), "tiro de meta cobrado")
	# impedimento
	var passer: Footballer = home.active_players()[6]
	var runner: Footballer = home.active_players()[10]
	m.ball.reset_to(Vector3(d * 5.0, Ball.R, 0))
	m.ball.carrier = null
	passer.place(Vector3(d * 4.0, 0, 0), Vector3(d, 0, 0))
	for o: Footballer in away.active_players():
		o.place(Vector3(d * (o.slot * 1.0 + 10.0), 0, -20.0 + o.slot * 3.0), Vector3(-d, 0, 0))
	runner.place(Vector3(d * 45.0, 0, 5.0), Vector3(d, 0, 0))
	r.on_pass_made(passer, "pass")
	check(r.offside_set.has(runner), "atacante além do penúltimo defensor fica marcado no passe")
	r.on_touch(runner)
	check(r.state == "OFFSIDE", "toque do impedido → impedimento")
	var has_off: bool = false
	for e: Dictionary in m.stats.events:
		if str(e["type"]) == "offside":
			has_off = true
	check(has_off, "evento de impedimento registrado")
	check(await _step_until(m, func() -> bool: return r.state == "PLAYING", 900), "tiro livre do impedimento cobrado")
	# faltas e cartões: 2 amarelos = vermelho e expulsão
	var fouler: Footballer = away.active_players()[4]
	var victim: Footballer = home.active_players()[7]
	victim.place(Vector3(0, 0, 10), Vector3(1, 0, 0))
	m.ball.carrier = null
	r.on_foul({"fouler": fouler, "victim": victim, "severity": 0.9, "pos": victim.pos})
	check(await _step_until(m, func() -> bool: return r.state == "FREE_KICK"), "falta sem vantagem → tiro livre")
	check(fouler.yellow_cards == 1, "falta dura → amarelo")
	await _step_until(m, func() -> bool: return r.state == "PLAYING", 900)
	victim.place(Vector3(0, 0, -10), Vector3(1, 0, 0))
	m.ball.carrier = null
	r.on_foul({"fouler": fouler, "victim": victim, "severity": 0.95, "pos": victim.pos})
	await _step_until(m, func() -> bool: return r.state == "FREE_KICK")
	check(fouler.yellow_cards == 2 and fouler.sent_off and not fouler.on_pitch, "2º amarelo → vermelho e expulsão")
	check(away.active_players().size() == 10, "time joga com 10 após expulsão")
	var reds: int = 0
	for e: Dictionary in m.stats.events:
		if str(e["type"]) == "red":
			reds += 1
	check(reds == 1, "evento de vermelho")
	# pênalti: falta na área
	await _step_until(m, func() -> bool: return r.state == "PLAYING", 900)
	var att: Footballer = home.active_players()[9]
	att.place(Consts.penalty_spot(d) + Vector3(-d * 2.0, 0, 3.0), Vector3(d, 0, 0))
	m.ball.carrier = null
	r.on_foul({"fouler": away.active_players()[2], "victim": att, "severity": 0.3, "pos": att.pos})
	check(await _step_until(m, func() -> bool: return r.state == "PENALTY"), "falta na área → pênalti")
	check(await _step_until(m, func() -> bool: return r.state != "PENALTY", 1200), "pênalti cobrado")
	# substituição (aplicada na próxima parada)
	await _step_until(m, func() -> bool: return r.state == "PLAYING", 900)
	var out_fb: Footballer = home.active_players()[8]
	var inc: Dictionary = home.bench[0]
	var out_id: String = out_fb.pid
	check(m.request_substitution("home", out_id, str(inc["id"])), "pedido de substituição aceito")
	m.ball.reset_to(Vector3(0, Ball.R, 33.5))
	m.ball.kick(Vector3(0, 0, 6), Vector3.ZERO, away.active_players()[5], "pass")
	await _step_until(m, func() -> bool: return r.state == "THROW_IN")
	var found_in: bool = false
	for p: Footballer in home.active_players():
		if p.pid == str(inc["id"]):
			found_in = true
		check(p.pid != out_id, "jogador substituído saiu de campo")
	check(found_in, "reserva entrou em campo")
	check(home.subs_used == 1, "substituição contada")
	# táticas no meio do jogo
	home.apply_tactics({"formation": "3-5-2", "pressure": "alta", "defensive_line": 0.8, "mentality": "buscar_vitoria",
		"style": "contra_ataque", "width": "larga", "tempo": "rapido", "offside_trap": true,
		"instructions": {home.active_players()[2].pid: {"get_forward": true}}})
	check(home.formation == "3-5-2" and home.press > 0.8 and home.mentality > 0.9 and home.style > 0.9, "apply_tactics em jogo")
	check(home.slots.size() == 11, "nova formação com 11 posições")
	await _step_until(m, func() -> bool: return r.state == "PLAYING", 900)
	for i: int in 60:
		await host.get_tree().physics_frame
	m.finished = true
	var res: Dictionary = m.build_result(false)
	var ps: Dictionary = res["player_stats"]
	check(ps.has(out_id) and int(ps[out_id]["minutes"]) < 90, "minutos do substituído registrados (%s)" % str(ps.get(out_id, {}).get("minutes", -1)))
	var subs_ev: int = 0
	for e2: Dictionary in res["events"]:
		if str(e2["type"]) == "sub":
			subs_ev += 1
	check(subs_ev >= 1, "evento de substituição no resultado")
	m.queue_free()
	await host.get_tree().process_frame


func _test_shootout() -> void:
	var m: MatchEngine = _new_match({"half_minutes": 0.25, "penalties": true, "extra_time": true, "extra_half_minutes": 0.1, "seed": 3})
	var saw_et: bool = false
	var f: int = 0
	while not m.finished and f < 8000:
		# força o empate para exercitar prorrogação + pênaltis
		if m.rules.state in ["PLAYING", "KICKOFF"] and m.home_goals != m.away_goals:
			m.away_goals = m.home_goals
		if m.rules.period >= 3:
			saw_et = true
		await host.get_tree().physics_frame
		f += 1
	check(m.finished, "partida com pênaltis termina")
	check(saw_et, "empate leva à prorrogação")
	var r: Dictionary = GameState.last_match_result
	check(int(r["home_pens"]) != int(r["away_pens"]), "pênaltis decidem (%d x %d)" % [int(r["home_pens"]), int(r["away_pens"])])
	check(str(r["winner_team_id"]) != "", "vencedor definido nos pênaltis")
	check(int(r["home_pens"]) + int(r["away_pens"]) >= 3, "cobranças contadas")
	m.queue_free()
	await host.get_tree().process_frame


func _test_user_from_bench() -> void:
	var teams: Array[Dictionary] = GameData.all_teams()
	var team: Dictionary = teams[1]
	var squad: Array = SquadGenerator.generate_squad(team, 2027, "t")
	var lb: Array = CompetitionRunner.pick_lineup(squad, "4-4-2")
	var by: Dictionary = {}
	for p: Dictionary in squad:
		by[str(p["id"])] = p
	var ordered: Array = []
	for pid: Variant in lb[0] + lb[1]:
		ordered.append(by[pid])
	var user_id: String = str(lb[1][2])
	var m: MatchEngine = _new_match({"home_team_id": str(team["id"]), "home_squad": ordered, "home_formation": "4-4-2",
		"control_mode": "single_player", "user_side": "home", "user_player_id": user_id, "user_on_bench": true,
		"user_sub_minute": 20.0, "half_minutes": 0.6, "seed": 11}, 10)
	check(m.human.enabled == false, "usuário no banco começa assistindo")
	var entered: bool = false
	var f: int = 0
	while not m.finished and f < 6000:
		if m.human.active != null and m.human.active.pid == user_id and m.human.enabled:
			entered = true
		await host.get_tree().physics_frame
		f += 1
	check(entered, "técnico coloca o jogador do usuário e o controle passa para ele")
	var r: Dictionary = GameState.last_match_result
	check(int(r["user_player"]["minutes"]) > 0 and int(r["user_player"]["minutes"]) < 90, "minutos do usuário (%d)" % int(r["user_player"]["minutes"]))
	m.queue_free()
	await host.get_tree().process_frame


func _test_bot_team_mode() -> void:
	var m: MatchEngine = _new_match({"control_mode": "team", "user_side": "home", "half_minutes": 0.5, "seed": 5}, 4)
	var bot := MatchBot.new()
	m.add_child(bot)
	var ok: bool = await _wait_finished(m, 9000)
	check(ok, "partida com bot humano termina")
	var ball_actions: int = 0
	for a: String in ["pass", "through_pass", "lob_pass", "shoot", "skill"]:
		ball_actions += int(bot.actions_done.get(a, 0))
	check(ball_actions >= 2, "bot usou passe/chute (%s)" % str(bot.actions_done))
	var r: Dictionary = GameState.last_match_result
	check(int(r["stats"].get("passes_home", 0)) > 0, "passes do time do usuário contados")
	m.queue_free()
	await host.get_tree().process_frame
	InputHub.release_all_virtual()


# ============================================================================================ Agente 5B

## Abre o braço de `p` (pose aproximada, abertura forçada) e chuta a bola de fora para dentro na altura da mão.
func _throw_at_arm(m: MatchEngine, p: Footballer, kicker: Footballer, kind: String) -> void:
	p.arm_spread_override = 1.0
	p.update_arms()
	var hand: Vector3 = p.arm_pts[5]          # mão direita
	# bola chegando de frente, já no contato com a mão; a checagem roda na hora (sem esperar um passo de
	# simulação, em que a IA giraria o jogador e tiraria o braço da trajetória)
	m.ball.reset_to(hand + p.facing * 0.05)
	m.ball.kick(-p.facing * 11.0, Vector3.ZERO, kicker, kind)
	m.ball.last_kick_time = m.sim_time - 0.5
	m._handball_check()


func _test_handball() -> void:
	var m: MatchEngine = _new_match({"half_minutes": 4.0, "seed": 21}, 1)
	var r: MatchRules = m.rules
	check(await _step_until(m, func() -> bool: return r.state == "PLAYING"), "mão: jogo começa")
	var d: int = m.attack_dir("home")
	var home: TeamAI = m.teams["home"]
	var away: TeamAI = m.teams["away"]
	# fora da área → tiro livre + amarelo (braço muito aberto) + estatística + evento
	var def: Footballer = away.active_players()[4]
	var att: Footballer = home.active_players()[9]
	def.place(Vector3(d * 10.0, 0, 6.0), Vector3(-d, 0, 0))
	att.place(Vector3(d * 2.0, 0, 6.0), Vector3(d, 0, 0))
	_throw_at_arm(m, def, att, "pass")
	check(await _step_until(m, func() -> bool: return r.state == "FREE_KICK", 120), "mão fora da área → tiro livre (%s)" % r.state)
	check(r.restart_side == "home", "tiro livre para o adversário de quem pôs a mão")
	check(int(m.stats.team["away"]["handballs"]) == 1, "estatística de mão (time)")
	check(int(m.stats.players[def.pid]["handballs"]) == 1, "estatística de mão (jogador)")
	var ev_hb: int = 0
	var ev_fk_hb: int = 0
	for e: Dictionary in m.stats.events:
		if str(e["type"]) == "handball":
			ev_hb += 1
		if str(e["type"]) == "free_kick" and bool((e["extra"] as Dictionary).get("handball", false)):
			ev_fk_hb += 1
	check(ev_hb == 1, "evento de mão na bola registrado")
	check(ev_fk_hb == 1, "tiro livre marcado por mão na bola")
	check(def.yellow_cards == 1, "braço muito aberto → amarelo")
	await _step_until(m, func() -> bool: return r.state == "PLAYING", 900)
	# dentro da própria área → pênalti
	var def2: Footballer = away.active_players()[2]
	def2.place(Vector3(d * 45.0, 0, 5.0), Vector3(-d, 0, 0))
	att.place(Vector3(d * 36.0, 0, 5.0), Vector3(d, 0, 0))
	_throw_at_arm(m, def2, att, "cross")
	check(await _step_until(m, func() -> bool: return r.state == "PENALTY", 120), "mão na área → pênalti (%s)" % r.state)
	check(def2.yellow_cards >= 1 or def2.sent_off, "mão parando cruzamento → cartão")
	var res: Dictionary = m.build_result(false)
	var st: Dictionary = res["stats"]
	check(int(st.get("handballs_away", 0)) == 2, "estatística de mão na bola no resultado (%d)" % int(st.get("handballs_away", 0)))
	# braço junto ao corpo: não é mão (a bola só passa/desvia)
	await _step_until(m, func() -> bool: return r.state == "PLAYING", 1500)
	var def3: Footballer = away.active_players()[5]
	def3.place(Vector3(-d * 5.0, 0, -8.0), Vector3(-d, 0, 0))
	def3.arm_spread_override = 0.1
	def3.update_arms()
	var hand: Vector3 = def3.arm_pts[5]
	m.ball.reset_to(hand + def3.facing * 0.05)
	m.ball.kick(-def3.facing * 11.0, Vector3.ZERO, att, "pass")
	m.ball.last_kick_time = m.sim_time - 0.5
	m._handball_check()
	for i: int in 30:
		await host.get_tree().physics_frame
	var hb_after: int = 0
	for e2: Dictionary in m.stats.events:
		if str(e2["type"]) == "handball":
			hb_after += 1
	check(hb_after == 2, "braço junto ao corpo não é mão na bola")
	m.queue_free()
	await host.get_tree().process_frame


func _test_replay_actions() -> void:
	var m: MatchEngine = _new_match({"half_minutes": 3.0, "seed": 9}, 2)
	var rp := MatchReplay.new()
	m.add_child(rp)
	rp.setup(m)
	m.replay = rp
	var r: MatchRules = m.rules
	check(await _step_until(m, func() -> bool: return r.state == "PLAYING"), "replay: jogo começa")
	check(await _step_until(m, func() -> bool: return rp.actions_recorded >= 6 and rp._count >= 120, 3000),
		"ações gravadas no replay (%d)" % rp.actions_recorded)
	var pos_before: Vector3 = m.all_players[3].pos
	rp.play_last(6.0)
	check(rp.playing, "replay começa")
	var f: int = 0
	var fired: int = 0
	while rp.playing and f < 2000:
		rp.step_playback(1.0 / 30.0)
		fired = maxi(fired, rp.actions_replayed)
		f += 1
	check(not rp.playing, "replay termina sozinho")
	check(fired >= 1, "ações reproduzidas no replay (%d, última '%s')" % [fired, rp.last_replayed])
	check(m.all_players[3].pos.is_equal_approx(pos_before), "replay não mexe no estado da simulação")
	check(rp._ev_t.size() == MatchReplay.MAX_EV and rp._pos.size() == rp.frames * MatchReplay.MAX_ENT,
		"buffers do replay continuam pré-alocados")
	m.queue_free()
	await host.get_tree().process_frame


func _test_user_protection() -> void:
	var teams: Array[Dictionary] = GameData.all_teams()
	var team: Dictionary = teams[2]
	var squad: Array = SquadGenerator.generate_squad(team, 2027, "u")
	var lb: Array = CompetitionRunner.pick_lineup(squad, "4-4-2")
	var by: Dictionary = {}
	for p: Dictionary in squad:
		by[str(p["id"])] = p
	var ordered: Array = []
	for pid: Variant in lb[0] + lb[1]:
		ordered.append(by[pid])
	var user_id: String = str(lb[0][6])
	var m: MatchEngine = _new_match({"home_team_id": str(team["id"]), "home_squad": ordered, "home_formation": "4-4-2",
		"control_mode": "single_player", "user_side": "home", "user_player_id": user_id, "half_minutes": 1.0,
		"seed": 13}, 8)
	var r: MatchRules = m.rules
	await _step_until(m, func() -> bool: return r.state == "PLAYING")
	var up: Footballer = m.human.active
	check(up != null and up.pid == user_id, "usuário controla o próprio jogador")
	check(m.is_protected_user(up), "jogador do usuário protegido na carreira")
	# cansaço comum (fôlego 20 %, bem abaixo do limite de troca da IA) não tira o usuário
	up.stamina = 0.2
	check(m.user_sub_reason(up, 80.0) != "cansaço extremo", "fôlego 20 % não é motivo para tirar o usuário")
	up.stamina = 0.05
	check(m.user_sub_reason(up, 80.0) in ["cansaço extremo", "desempenho"], "fôlego 5 % após 70' é motivo")
	var mate: Footballer = null
	for p2: Footballer in (m.teams["home"] as TeamAI).active_players():
		if p2 != up and not p2.is_goalkeeper:
			mate = p2
			break
	var f: int = 0
	while r.game_minute() < 70.0 and f < 6000:
		if is_instance_valid(up):
			up.stamina = 0.2
		if is_instance_valid(mate) and mate.on_pitch:
			mate.stamina = 0.2
		await host.get_tree().physics_frame
		f += 1
	var mate_subbed: bool = not is_instance_valid(mate) or not mate.on_pitch or (m.teams["home"] as TeamAI)._already_pending(mate.pid)
	check(mate_subbed, "colega cansado é substituído pelo técnico IA")
	check(m.user_subbed_off == false or m.user_sub_pending_reason == "desempenho",
		"usuário cansado (não extremo) continua em campo (%s)" % m.user_sub_pending_reason)
	# lesão: aviso + substituição + escolha "simular até o fim"
	if not m.user_subbed_off and is_instance_valid(up):
		up.injured = true
	var warned: bool = false
	f = 0
	while not m.user_subbed_off and not m.finished and f < 6000:
		if m.user_sub_pending_reason != "":
			warned = true
		await host.get_tree().physics_frame
		f += 1
	check(warned or m.user_sub_pending_reason != "", "aviso de substituição do usuário (%s)" % m.user_sub_pending_reason)
	check(m.user_subbed_off, "usuário lesionado é substituído")
	check(m.human.active == null and not m.human.enabled, "controle sai do jogador substituído")
	m.choose_after_sub("simulate")
	check(m.user_after_sub == "simulate", "escolha depois da substituição registrada")
	check(await _wait_finished(m, 4000), "simular até o fim termina a partida")
	m.queue_free()
	await host.get_tree().process_frame
