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
	for i: int in n:
		var h: String = str(teams[(i * 7) % teams.size()]["id"])
		var a: String = str(teams[(i * 7 + 3) % teams.size()]["id"])
		GameState.pending_match = GameState.build_match_config(h, a, {"half_minutes": half, "control_mode": "spectate",
			"user_side": "none", "extra_time": bool(args.get("et", false)), "penalties": true, "seed": i})
		var m: MatchEngine = load("res://scenes/match/match.tscn").instantiate()
		m.set_meta("headless_test", true)
		m.fast_steps = steps
		var t0: int = Time.get_ticks_msec()
		print("adding"); add_child(m); print("added")
		var frames: int = 0
		while not m.finished and frames < 20000:
			await get_tree().physics_frame
			frames += 1
			if frames % 50 == 0:
				print("  f=%d sim=%.1f state=%s min=%s" % [frames, m.sim_time, m.rules.state, m.rules.minute_display()])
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
		for k: Variant in types:
			tot[k] = int(tot.get(k, 0)) + int(types[k])
		m.queue_free()
		await get_tree().process_frame
	print("TOTAL eventos: ", tot)
	get_tree().quit()
