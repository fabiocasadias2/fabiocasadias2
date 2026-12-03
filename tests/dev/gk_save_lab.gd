extends Node
## Laboratório de defesas do goleiro (Agente 5B): N chutes de posições aleatórias (12–25 m) contra o goleiro IA,
## imprime gols / defesas / fora. /opt/godot47 --headless --path . res://tests/dev/gk_save_lab.tscn -- --n=60

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	SceneRouter.navigation_blocked = true
	var n: int = int(DevTools.args.get("n", 60))
	var teams: Array[Dictionary] = GameData.all_teams()
	GameState.pending_match = GameState.build_match_config(str(teams[0]["id"]), str(teams[3]["id"]), {"half_minutes": 30.0,
		"control_mode": "spectate", "user_side": "none", "seed": 9})
	var m: MatchEngine = load("res://scenes/match/match.tscn").instantiate()
	m.set_meta("headless_test", true)
	m.fast_steps = 4
	add_child(m)
	while m.rules.state != "PLAYING":
		await get_tree().physics_frame
	var res: Dictionary = {"gol": 0, "defesa": 0, "fora": 0, "no_alvo": 0}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i: int in n:
		var sh: Footballer = m.most_advanced("away")
		var gx: float = Consts.HALF_LENGTH * m.attack_dir("away")
		var gk: Footballer = m.opponent_keeper("away")
		var d: float = rng.randf_range(12.0, 25.0)
		var z: float = rng.randf_range(-12.0, 12.0)
		for p: Footballer in m.all_players:
			if p != sh and p != gk:
				p.place(Vector3(-gx * 0.3, 0, p.slot * 2.0 - 10.0), Vector3(1, 0, 0))
		sh.place(Vector3(gx - signf(gx) * d, 0, z), Vector3(signf(gx), 0, 0))
		gk.reset_state()
		gk.place(Vector3(gx - signf(gx) * 1.5, 0, z * 0.12), Vector3(-signf(gx), 0, 0))
		m.ball.reset_to(sh.pos + Vector3(signf(gx) * 0.5, 0, 0))
		m.ball.carrier = sh
		m._set_possession("away")
		for k: int in 3:
			await get_tree().physics_frame
		sh.brain.decide_t = 5.0
		var aim: Vector3 = sh.brain._shot_aim()
		sh.request_action("shoot", {"target": aim, "power": clampf(0.55 + d / 40.0, 0.4, 0.98)})
		var g0: int = m.home_goals
		var s0: int = int(m.stats.team["home"]["saves"])
		var on0: int = int(m.stats.team["away"]["shots_on_target"])
		var f: int = 0
		while f < 120 and m.rules.state == "PLAYING" and m.home_goals == g0 and int(m.stats.team["home"]["saves"]) == s0 and m.away_goals == m.away_goals:
			await get_tree().physics_frame
			f += 1
		if int(m.stats.team["away"]["shots_on_target"]) > on0:
			res["no_alvo"] += 1
		if m.away_goals > 0:
			res["gol"] += 1
			m.away_goals = 0
		elif int(m.stats.team["home"]["saves"]) > s0:
			res["defesa"] += 1
		else:
			res["fora"] += 1
		# volta a jogar
		while m.rules.state != "PLAYING":
			await get_tree().physics_frame
	print("GK_LAB: ", res)
	get_tree().quit()
