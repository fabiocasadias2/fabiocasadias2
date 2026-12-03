extends Node
## Executa partidas IA×IA aceleradas sem visual e imprime o resumo (desenvolvimento do Agente 5).
## /opt/godot47 --headless --path . res://tests/dev/match_sim_runner.tscn -- --n=3 --half=1.0 --steps=40

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	print("run start")
	var args: Dictionary = DevTools.args
	var n: int = int(args.get("n", 2))
	var half: float = float(args.get("half", 1.0))
	var steps: int = int(args.get("steps", 40))
	SceneRouter.navigation_blocked = true
	var teams: Array[Dictionary] = GameData.all_teams()
	var tot: Dictionary = {}
	var avg: Dictionary = {}
	var causes: Dictionary = {}
	var first: int = int(args.get("first", 0))
	for i: int in range(first, first + n):
		var h: String = str(teams[(i * 7) % teams.size()]["id"])
		var a: String = str(teams[(i * 7 + 3) % teams.size()]["id"])
		var cm: String = str(args.get("mode", "spectate"))
		GameState.pending_match = GameState.build_match_config(h, a, {"half_minutes": half, "control_mode": cm,
			"user_side": "none" if cm == "spectate" else "home", "extra_time": bool(args.get("et", false)), "penalties": true, "seed": i + int(args.get("seed0", 0)), "debug_scenario": str(args.get("scenario", ""))})
		var m: MatchEngine = load("res://scenes/match/match.tscn").instantiate()
		m.set_meta("headless_test", true)
		m.fast_steps = steps
		var t0: int = Time.get_ticks_msec()
		add_child(m)
		m.goal_scored.connect(func(sd: String, _id: String) -> void:
			var gk: Footballer = m.teams[m.other(sd)].goalkeeper()
			print("   GOL %s %s kind=%s carrier=%s gk=(%.1f,%.1f) act=%s mode=%d ball=(%.1f,%.1f,%.1f)" % [sd, m.rules.minute_display(), m.ball.last_kick_kind, (m.ball.carrier as Footballer).display_name if m.ball.carrier else "-", gk.pos.x, gk.pos.z, gk.act_name, gk.brain.mode, m.ball.pos.x, m.ball.pos.y, m.ball.pos.z]))
		var bot: MatchBot = null
		if args.has("bot"):
			bot = MatchBot.new()
			m.add_child(bot)
		if args.has("verbose"):
			m.restart_prepared.connect(func(k: String, sd: String, tk: Footballer) -> void:
				print("   %s %s %s por %s | last_touch=%s kind=%s" % [m.rules.minute_display(), k, sd, tk.display_name if tk else "-", (m.ball.last_touch as Footballer).display_name if m.ball.last_touch else "-", m.ball.last_kick_kind]))
		var frames: int = 0
		while not m.finished and frames < 20000:
			await get_tree().physics_frame
			frames += 1
			if args.has("trace-gk") and frames % 3 == 0 and m.sim_time < 6.0:
				var gk: Footballer = m.teams["home"].goalkeeper()
				print("  t=%.2f %s gk=(%.1f,%.1f) act=%s mode=%d ball=(%.1f,%.1f,%.1f) v=%.1f shot_in=%s" % [m.sim_time, m.rules.state, gk.pos.x, gk.pos.z, gk.act_name, gk.brain.mode, m.ball.pos.x, m.ball.pos.y, m.ball.pos.z, m.ball.speed(), m.shot_incoming("home")])
			if args.has("trace-restart") and frames % 6 == 0 and m.sim_time < 12.0:
				print("  t=%.2f %s st=%.2f ready=%.2f exec=%s taker=%s d=%.2f human=%s" % [m.sim_time, m.rules.state, m.rules.state_t, m.rules.restart_ready_t, m.rules.restart_executed, m.rules.restart_taker.display_name if m.rules.restart_taker else "-", m.rules.restart_taker.pos.distance_to(Vector3(m.rules.restart_spot.x, 0, m.rules.restart_spot.z)) if m.rules.restart_taker else -1.0, m.rules.human_restart])
			if args.has("trace") and frames % 30 == 0:
				print("  f=%d sim=%.1f %s %s human=%s taker=%s ready=%.2f exec=%s" % [frames, m.sim_time, m.rules.state, m.rules.minute_display(), m.human.active.display_name if m.human.active else "-", m.rules.restart_taker.display_name if m.rules.restart_taker else "-", m.rules.restart_ready_t, m.rules.restart_executed])
		var r: Dictionary = GameState.last_match_result
		var st: Dictionary = r.get("stats", {})
		var types: Dictionary = {}
		for e: Dictionary in r.get("events", []):
			types[e["type"]] = int(types.get(e["type"], 0)) + 1
		print("MATCH %d: %s %d x %d %s (pens %d-%d) em %d ms, %d quadros, sim %.0f s | posse %.0f | chutes %d/%d no alvo %d/%d | passes %d/%d compl %d/%d | eventos %s" % [
			i, h, r.get("home_goals", -1), r.get("away_goals", -1), a, r.get("home_pens", 0), r.get("away_pens", 0),
			Time.get_ticks_msec() - t0, frames, m.sim_time, float(st.get("possession_home", 0)),
			st.get("shots_home", 0), st.get("shots_away", 0), st.get("shots_on_target_home", 0), st.get("shots_on_target_away", 0),
			st.get("passes_home", 0), st.get("passes_away", 0), st.get("passes_completed_home", 0), st.get("passes_completed_away", 0), str(types)])
		var keys: Array[String] = ["corners", "throw_ins", "goal_kicks", "offsides", "fouls", "yellow", "red", "saves", "tackles", "interceptions", "subs"]
		var line: String = "   "
		for k2: String in keys:
			line += " %s %d/%d" % [k2, int(st.get(k2 + "_home", 0)), int(st.get(k2 + "_away", 0))]
		print(line)
		if bot != null:
			print("    bot: ", bot.actions_done, " user=", m.human.active.display_name if m.human.active else "-")
		if args.has("causes"):
			print("    bola fora: ", m.out_causes)
		for k2: String in ["goals", "shots", "shots_on_target", "corners", "throw_ins", "goal_kicks", "fouls", "yellow", "red", "offsides", "saves", "passes", "passes_completed", "handballs"]:
			var v: int = int(st.get(k2 + "_home", 0)) + int(st.get(k2 + "_away", 0))
			if k2 == "goals":
				v = int(r.get("home_goals", 0)) + int(r.get("away_goals", 0))
			avg[k2] = int(avg.get(k2, 0)) + v
		for k3: Variant in m.out_causes:
			causes[k3] = int(causes.get(k3, 0)) + int(m.out_causes[k3])
		for k: Variant in types:
			tot[k] = int(tot.get(k, 0)) + int(types[k])
		m.queue_free()
		await get_tree().process_frame
	print("TOTAL eventos: ", tot)
	var line2: String = "MÉDIA por partida (%d):" % n
	for k4: Variant in avg:
		line2 += " %s %.1f" % [k4, float(avg[k4]) / maxf(n, 1.0)]
	print(line2)
	var ck: Array = causes.keys()
	ck.sort_custom(func(x: Variant, y: Variant) -> bool: return int(causes[x]) > int(causes[y]))
	var line3: String = "BOLA FORA (total):"
	for k5: Variant in ck:
		line3 += " %s=%d" % [k5, int(causes[k5])]
	print(line3)
	get_tree().quit()
