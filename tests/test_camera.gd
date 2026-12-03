extends RefCounted
## Testes da câmera (Agente 6): limites do estádio (CameraBounds), linha do tempo das cinemáticas (CinematicTrack /
## CinematicPlayer / CinematicLibrary terminam e devolvem o controle), persistência das opções de câmera no Settings,
## e numa partida REAL com visual: troca de modos (todos os modos, ciclo, nunca dentro de geometria), 1ª pessoa com o
## corpo escondido, goleiro nunca atrás da rede (1ª e 3ª pessoa, mesmo com o goleiro dentro do gol), anti-enjoo
## limitando a velocidade angular, transição suave na troca de jogador, cinemáticas na partida (play_track, entrada
## pulada) devolvendo o controle, visão do banco (user_on_bench) e visão do treinador.

var failures: Array[String] = []
var passed: int = 0
var host: Node
var _finished_log: Array[String] = []


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append(label)
		printerr("  [FALHOU] ", label)


func run(p_host: Node) -> Array[String]:
	host = p_host
	SceneRouter.navigation_blocked = true
	var saved_cam: Dictionary = Settings.camera.duplicate()
	_test_bounds()
	_test_track()
	await _test_player_and_library()
	_test_settings_persistence()
	_restore_camera(saved_cam)
	await _test_match_camera()
	_restore_camera(saved_cam)
	await _test_bench_and_coach()
	_restore_camera(saved_cam)
	await _test_entrance()
	_restore_camera(saved_cam)
	InputHub.release_all_virtual()
	Engine.time_scale = 1.0
	print("  test_camera: %d ok, %d falhas" % [passed, failures.size()])
	return failures


func _restore_camera(saved: Dictionary) -> void:
	for k: Variant in saved:
		Settings.set_value("camera", str(k), saved[k])


# ============================================================================================ limites

func _test_bounds() -> void:
	var hl: float = Consts.HALF_LENGTH
	check(not CameraBounds.inside_geometry(Vector3(0, 1.7, 0)), "bounds: centro do campo é livre")
	check(CameraBounds.inside_geometry(Vector3(0, -0.5, 0)), "bounds: abaixo do gramado é geometria")
	check(CameraBounds.inside_geometry(Vector3(hl + 1.0, 1.0, 0.5)), "bounds: dentro da rede é geometria")
	check(CameraBounds.inside_geometry(Vector3(0, 3.0, Consts.HALF_WIDTH + 12.0)), "bounds: dentro da arquibancada é geometria")
	for p: Vector3 in [Vector3(hl + 1.0, 1.0, 0.5), Vector3(0, 3.0, Consts.HALF_WIDTH + 12.0), Vector3(-hl - 0.5, 0.0, -2.0),
			Vector3(300, -5, 300), Vector3(0, 0.0, Consts.HALF_WIDTH + 4.0), Vector3(-hl - 20.0, 2.0, 0)]:
		var q: Vector3 = CameraBounds.constrain(p)
		check(not CameraBounds.inside_geometry(q), "bounds: constrain tira %s de dentro da geometria (%s)" % [p, q])
	var k: Vector3 = CameraBounds.constrain_keeper(Vector3(hl + 3.0, 1.7, 0.0), 1.0)
	check(not CameraBounds.is_behind_net(k, 1.0) and k.x < hl, "bounds: câmera do goleiro nunca atrás da rede (+X)")
	var k2: Vector3 = CameraBounds.constrain_keeper(Vector3(-hl - 6.0, 4.5, 1.0), -1.0)
	check(not CameraBounds.is_behind_net(k2, -1.0) and k2.x > -hl, "bounds: câmera do goleiro nunca atrás da rede (-X)")
	check(CameraBounds.is_behind_net(Vector3(hl + 2.0, 1.5, 0), 1.0), "bounds: detecta posição atrás da rede")


# ============================================================================================ cinemáticas

func _test_track() -> void:
	var tr := CinematicTrack.new("teste")
	tr.shot(1.0).move(Vector3(0, 2, 10), Vector3(10, 2, 10)).look(Vector3.ZERO).fov(50, 40).eased(CinematicTrack.Ease.LINEAR)
	tr.shot(2.0).move(Vector3(0, 5, 0), Vector3(0, 10, 0)).look(Vector3(0, 0, -5)).with_blend(0.5).fades(0.0, 0.5).bars(0.1)
	check(absf(tr.total_duration() - 3.0) < 0.001, "track: duração total = soma dos planos")
	tr.sample(0.5)
	check(tr.out_index == 0 and tr.out_pos.distance_to(Vector3(5, 2, 10)) < 0.01 and absf(tr.out_fov - 45.0) < 0.01,
		"track: interpolação linear no 1º plano")
	tr.sample(1.0)
	check(tr.out_index == 1 and tr.out_pos.distance_to(Vector3(10, 2, 10)) < 0.05, "track: blend começa do fim do plano anterior")
	tr.sample(1.25)
	var mid: Vector3 = tr.out_pos
	check(mid.x > 0.5 and mid.x < 9.5, "track: blend intermediário entre os planos (%s)" % mid)
	tr.sample(2.9)
	check(tr.out_fade > 0.5 and absf(tr.out_letterbox - 0.1) < 0.001, "track: fade no fim e faixas de cinema")
	var orbit := CinematicTrack.new()
	orbit.shot(1.0).orbit_point(Vector3(5, 0, 5), 4.0, 2.0, 0.0, PI)
	orbit.sample(0.0)
	check(orbit.out_pos.distance_to(Vector3(5, 2, 9)) < 0.01, "track: órbita começa no ângulo 0 (+Z)")
	orbit.sample(1.0)
	check(orbit.out_pos.distance_to(Vector3(5, 2, 1)) < 0.01, "track: órbita termina no ângulo final")


func _on_finished(skipped: bool, tag: String) -> void:
	_finished_log.append("%s:%s" % [tag, "pulou" if skipped else "fim"])


func _test_player_and_library() -> void:
	var stage := Node3D.new()
	stage.name = "CineStage"
	host.add_child(stage)
	var cam := Camera3D.new()
	stage.add_child(cam)
	var a := Node3D.new()
	stage.add_child(a)
	a.global_position = Vector3(1, 0, 2)
	var b := Node3D.new()
	stage.add_child(b)
	b.global_position = Vector3(3, 0, 2)
	var c := Node3D.new()
	stage.add_child(c)
	c.global_position = Vector3(5, 0, 2)
	var tracks: Dictionary = {
		"trofeu": CinematicLibrary.trophy(a, b, Vector3(2, 0, 2), Vector3(0, 0, 1), "CAMPEÃO", "Copa"),
		"contratacao": CinematicLibrary.signing(a, b, Vector3(0, 0, 1), "Fulano", "Clube"),
		"jogador_tecnico": CinematicLibrary.player_to_coach(a, b, "Fulano", "Técnico"),
		"intro_menino": CinematicLibrary.kid_intro(a, b, Vector3.ZERO, Vector3(0, 0, 1), "Título"),
		"escalacao": CinematicLibrary.lineup([a, b, c], "Time", "4-3-3"),
		"comemoracao": CinematicLibrary.celebration(a, Vector3(50, 0, 30)),
		"replay": CinematicLibrary.goal_replay(b, 1.0, 6.0, Vector3(52.6, 0.5, 1.0)),
	}
	for n: String in tracks:
		var tr: CinematicTrack = tracks[n]
		check(not tr.is_empty() and tr.total_duration() > 1.0, "biblioteca: '%s' tem planos" % n)
		var ok: bool = true
		var t: float = 0.0
		while t <= tr.total_duration():
			tr.sample(t)
			if not (tr.out_pos.is_finite() and tr.out_look.is_finite()) or tr.out_pos.distance_to(tr.out_look) < 0.05:
				ok = false
			t += 0.1
		check(ok, "biblioteca: '%s' amostra posições válidas (olhar ≠ posição)" % n)
	# player: termina sozinho e emite finished(false); pular emite finished(true)
	var cp := CinematicPlayer.new()
	stage.add_child(cp)
	cp.setup(cam, true)
	cp.finished.connect(_on_finished.bind("p1"))
	var short := CinematicTrack.new("curta")
	short.shot(0.3).move(Vector3(0, 2, 5), Vector3(1, 2, 5)).look(Vector3.ZERO)
	short.shot(0.3).move(Vector3(0, 3, 5)).look(Vector3.ZERO).with_blend(0.1)
	cp.play(short, true)
	check(cp.playing, "player: começa tocando")
	var frames: int = 0
	while cp.playing and frames < 200:
		await host.get_tree().process_frame
		frames += 1
	check(not cp.playing and "p1:fim" in _finished_log, "player: cinemática termina e emite finished (%d quadros)" % frames)
	check(cam.global_position.distance_to(Vector3(0, 3, 5)) < 0.2, "player: câmera no último quadro do último plano")
	_finished_log.clear()
	var long := CinematicLibrary.trophy(a, b, Vector3(2, 0, 2), Vector3(0, 0, 1))
	cp.play(long, true)
	await host.get_tree().process_frame
	cp.skip()
	await host.get_tree().process_frame
	check(not cp.playing and "p1:pulou" in _finished_log, "player: skip() encerra e emite finished(true)")
	stage.queue_free()
	await host.get_tree().process_frame


# ============================================================================================ opções

func _test_settings_persistence() -> void:
	var old_path: String = Settings.config_path
	Settings.config_path = "user://test_tmp/camera_settings_test.cfg"
	DirAccess.make_dir_recursive_absolute("user://test_tmp")
	var want: Dictionary = {"mode": "tv", "fov": 95.0, "anti_nausea": false, "head_bob": 0.7, "sensitivity": 1.6,
		"sensitivity_x": 1.4, "sensitivity_y": 0.6, "invert_y": true, "ball_assist": 0.2, "gk_assist": 1.0,
		"smoothing": 0.9, "distance": 8.5, "height_offset": 1.5, "vignette": 0.3, "center_dot": true,
		"max_turn_speed": 150.0, "transition_time": 1.1, "horizon_lock": false, "vignette_on_sprint": false}
	for k: String in want:
		check(Settings.camera.has(k), "settings: chave camera/%s existe com padrão" % k)
		Settings.set_value("camera", k, want[k])
	check(Settings.save(), "settings: salvou as opções de câmera")
	Settings.reset_to_defaults()
	check(str(Settings.camera["mode"]) == "primeira_pessoa", "settings: padrão de câmera = primeira_pessoa")
	check(Settings.load_from_disk(), "settings: carregou do disco")
	var all_ok: bool = true
	for k: String in want:
		if Settings.camera.get(k) != want[k]:
			all_ok = false
			printerr("    camera/%s = %s (esperado %s)" % [k, Settings.camera.get(k), want[k]])
	check(all_ok, "settings: todas as opções de câmera persistem")
	DirAccess.remove_absolute(Settings.config_path)
	Settings.config_path = old_path


# ============================================================================================ partida real

func _new_visual_match(overrides: Dictionary) -> MatchEngine:
	var teams: Array[Dictionary] = GameData.all_teams()
	var base: Dictionary = {"half_minutes": 2.0, "control_mode": "single_player", "user_side": "home", "user_role": "CA",
		"extra_time": false, "penalties": false, "skip_entrance": true, "replays": false, "seed": 11,
		"stadium": {"name": "Teste", "type": "estadio_pequeno", "capacity": 8000}}
	base.merge(overrides, true)
	GameState.pending_match = GameState.build_match_config(str(teams[0]["id"]), str(teams[1 % teams.size()]["id"]), base)
	var m: MatchEngine = load("res://scenes/match/match.tscn").instantiate()
	host.add_child(m)
	return m


func _frames(n: int) -> void:
	for i: int in n:
		await host.get_tree().process_frame


func _step(rig: CameraRig, n: int, dt: float = 1.0 / 60.0) -> void:
	for i: int in n:
		rig._process(dt)


func _cam_ok(rig: CameraRig) -> bool:
	var p: Vector3 = rig.get_camera().global_position
	return p.is_finite() and not CameraBounds.inside_geometry(p)


func _test_match_camera() -> void:
	Settings.set_value("camera", "mode", "primeira_pessoa")
	Settings.set_value("camera", "anti_nausea", true)
	var m: MatchEngine = _new_visual_match({})
	await _frames(3)
	var rig: CameraRig = m.camera_rig
	check(rig != null and rig.get_camera() != null and rig.get_camera().current, "partida: CameraRig criado com câmera ativa")
	if rig == null:
		m.queue_free()
		return
	rig.set_process(false)
	var user: Footballer = m.human.active
	check(user != null and rig.target == user, "partida: alvo = jogador controlado")
	_step(rig, 30)
	check(rig.effective_mode() == "primeira_pessoa", "partida: 1ª pessoa é o padrão (%s)" % rig.effective_mode())
	check(rig.is_hidden_from_camera(user.avatar), "1ª pessoa: corpo do próprio jogador escondido da câmera")
	check((rig.get_camera().cull_mask & CameraRig.HIDDEN_LAYER) == 0, "1ª pessoa: camada escondida fora do cull_mask")
	var eye: Vector3 = user.get_head_transform().origin
	check(rig.get_camera().global_position.distance_to(eye) < 0.45, "1ª pessoa: câmera na cabeça do jogador (%.2f m)" % rig.get_camera().global_position.distance_to(eye))
	check(rig.get_camera().near <= 0.06, "1ª pessoa: near plane curto")
	# ---- todos os modos
	for md: String in CameraRig.USER_MODES:
		rig.set_mode(md)
		_step(rig, 50)
		var expect: String = md
		check(rig.effective_mode() == expect, "modos: '%s' em uso (efetivo %s)" % [md, rig.effective_mode()])
		check(_cam_ok(rig), "modos: '%s' fora de geometria (%s)" % [md, rig.get_camera().global_position])
		if md != "primeira_pessoa":
			check(not rig.is_hidden_from_camera(user.avatar), "modos: '%s' mostra o jogador" % md)
	var seen: Dictionary = {}
	rig.set_mode("primeira_pessoa")
	for i: int in 10:
		rig.cycle_mode()
		seen[rig.mode] = true
	check(seen.size() == rig.available_modes().size(), "modos: cycle_mode percorre todos os modos disponíveis (%d)" % seen.size())
	Settings.set_value("camera", "mode", "aerea")
	check(rig.mode == "aerea", "modos: reage ao Settings.changed (camera/mode)")
	# ---- anti-enjoo: limite de velocidade angular
	Settings.set_value("camera", "mode", "primeira_pessoa")
	Settings.set_value("camera", "max_turn_speed", 120.0)
	Settings.set_value("camera", "ball_assist", 0.0)
	_step(rig, 60)
	var limit: float = deg_to_rad(120.0)
	var dt: float = 1.0 / 60.0
	rig._yaw += PI * 0.9
	rig._look_idle = 0.0
	var worst: float = 0.0
	var q0: Quaternion = rig.get_camera().global_basis.get_rotation_quaternion()
	for i: int in 40:
		rig._look_idle = 0.0
		rig._process(dt)
		var q1: Quaternion = rig.get_camera().global_basis.get_rotation_quaternion()
		worst = maxf(worst, q0.angle_to(q1) / dt)
		q0 = q1
	check(worst <= limit * 1.06 + 0.05, "anti-enjoo: velocidade angular ≤ limite (%.0f°/s ≤ %.0f°/s)" % [rad_to_deg(worst), rad_to_deg(limit)])
	check(worst > limit * 0.5, "anti-enjoo: a câmera ainda gira (%.0f°/s)" % rad_to_deg(worst))
	Settings.set_value("camera", "anti_nausea", false)
	_step(rig, 60)
	rig._yaw += PI * 0.9
	var worst2: float = 0.0
	q0 = rig.get_camera().global_basis.get_rotation_quaternion()
	for i: int in 30:
		rig._look_idle = 0.0
		rig._process(dt)
		var q2: Quaternion = rig.get_camera().global_basis.get_rotation_quaternion()
		worst2 = maxf(worst2, q0.angle_to(q2) / dt)
		q0 = q2
	check(worst2 > limit * 1.2, "sem anti-enjoo: giro mais rápido que o limite do anti-enjoo (%.0f°/s)" % rad_to_deg(worst2))
	Settings.set_value("camera", "anti_nausea", true)
	# vinheta reage a giro rápido no anti-enjoo
	rig._yaw += PI * 0.9
	var vig: float = 0.0
	for i: int in 20:
		rig._look_idle = 0.0
		rig._process(dt)
		vig = maxf(vig, rig.overlay.vignette)
	check(vig > 0.05, "anti-enjoo: vinheta dinâmica em giro rápido (%.2f)" % vig)
	# horizonte estável: sem rolagem
	check(absf(rig.get_camera().global_basis.x.y) < 0.02, "anti-enjoo: horizonte estável (sem rolagem)")
	Settings.set_value("camera", "center_dot", true)
	_step(rig, 2)
	check(rig.overlay.get_node("CenterDot").visible, "anti-enjoo: ponto central opcional")
	Settings.set_value("camera", "center_dot", false)
	# FOV maior no anti-enjoo
	Settings.set_value("camera", "fov", 80.0)
	_step(rig, 60)
	check(rig.get_camera().fov >= 87.0, "anti-enjoo: FOV maior (%.1f)" % rig.get_camera().fov)
	# ---- troca de jogador: transição suave
	Settings.set_value("camera", "max_turn_speed", 200.0)
	_step(rig, 30)
	var other: Footballer = null
	for p: Footballer in (m.teams["home"] as TeamAI).active_players():
		if p != user and not p.is_goalkeeper and p.pos.distance_to(user.pos) > 8.0:
			other = p
			break
	if other != null:
		var start: Vector3 = rig.get_camera().global_position
		m.human.set_active(other)
		rig._process(dt)
		var jump: float = rig.get_camera().global_position.distance_to(start)
		check(rig._b_t < 1.0, "troca de jogador: blend em andamento")
		check(jump < start.distance_to(other.get_head_transform().origin) * 0.5, "troca de jogador: sem corte seco (%.2f m no 1º quadro)" % jump)
		_step(rig, 120)
		check(rig.get_camera().global_position.distance_to(other.get_head_transform().origin) < 0.6, "troca de jogador: chega na cabeça do novo jogador")
		check(rig.is_hidden_from_camera(other.avatar) and not rig.is_hidden_from_camera(user.avatar), "troca de jogador: esconde só o novo corpo")
	# ---- goleiro: nunca atrás da rede
	var gk: Footballer = (m.teams["home"] as TeamAI).goalkeeper()
	m.human.set_active(gk)
	var gsign: float = -float(m.attack_dir("home"))
	for md2: String in ["primeira_pessoa", "terceira_pessoa", "atras_do_jogador"]:
		rig.set_mode(md2)
		var worst_x: float = -999.0
		var bad: bool = false
		for pos_x: float in [Consts.HALF_LENGTH - 2.0, Consts.HALF_LENGTH - 0.2, Consts.HALF_LENGTH + 0.6]:
			gk.place(Vector3(gsign * pos_x, 0, 0.5), Vector3(-gsign, 0, 0))
			gk.ai_enabled = false
			for i: int in 40:
				gk.global_position = gk.pos
				rig._process(dt)
				var cp: Vector3 = rig.get_camera().global_position
				worst_x = maxf(worst_x, cp.x * gsign)
				if CameraBounds.is_behind_net(cp, gsign) or CameraBounds.inside_geometry(cp):
					bad = true
		check(not bad and worst_x < Consts.HALF_LENGTH, "goleiro (%s): câmera nunca atrás da rede/dentro do gol (x máx %.2f)" % [md2, worst_x])
	rig.set_mode("primeira_pessoa")
	_step(rig, 5)
	check(rig.effective_mode() == "goleiro_1p", "goleiro: 1ª pessoa própria do goleiro")
	# goleiro olha para a bola (assistência forte)
	gk.place(Vector3(gsign * (Consts.HALF_LENGTH - 1.5), 0, 0), Vector3(-gsign, 0, 0))
	m.ball.reset_to(Vector3(gsign * (Consts.HALF_LENGTH - 20.0), Ball.R, 9.0))
	rig._yaw += 1.2
	_step(rig, 150)
	var fwd: Vector3 = -rig.get_camera().global_basis.z
	var to_ball: Vector3 = (m.ball.pos - rig.get_camera().global_position).normalized()
	check(fwd.dot(to_ball) > 0.9, "goleiro: assistência traz a bola para o centro da visão (%.2f)" % fwd.dot(to_ball))
	# ---- cinemática na partida devolve o controle
	_finished_log.clear()
	rig.cinematic_finished.connect(func(n: String, s: bool) -> void: _finished_log.append("%s:%s" % [n, s]))
	var tr := CinematicTrack.new("teste_partida")
	tr.shot(0.5).move(Vector3(0, 10, 30), Vector3(5, 10, 30)).look(Vector3.ZERO)
	rig.play_track(tr)
	_step(rig, 3)
	check(rig.is_cinematic_playing() and rig.effective_mode() == "cinematic", "cinemática: toca na partida")
	_step(rig, 60)
	check(not rig.is_cinematic_playing() and "teste_partida:false" in _finished_log, "cinemática: termina e emite cinematic_finished")
	_step(rig, 80)
	check(rig.effective_mode() == "goleiro_1p", "cinemática: devolve a câmera de jogo (%s)" % rig.effective_mode())
	rig.play_cinematic([Vector3(0, 8, 20), {"pos": Vector3(4, 8, 20), "look": Vector3(0, 0, 0)}], 0.3)
	_step(rig, 40)
	check(not rig.is_cinematic_playing(), "cinemática: play_cinematic(points) do contrato termina")
	# ---- espectador (diretor automático)
	m.human.set_active(null)
	rig.set_target(null)
	rig.set_mode("espectador")
	_step(rig, 30)
	check(rig.effective_mode() == "espectador" and _cam_ok(rig), "espectador: diretor automático sem alvo")
	rig.set_mode("primeira_pessoa")
	_step(rig, 10)
	check(rig.effective_mode() == "espectador", "espectador: sem jogador, 1ª pessoa cai no diretor")
	m.queue_free()
	await _frames(2)


func _test_bench_and_coach() -> void:
	Settings.set_value("camera", "mode", "primeira_pessoa")
	var m: MatchEngine = _new_visual_match({"user_on_bench": true, "user_sub_chance": 0.0})
	await _frames(2)
	var rig: CameraRig = m.camera_rig
	rig.set_process(false)
	var bench_pid: String = ""
	var t: TeamAI = m.teams["home"]
	if t.bench.size() > 0:
		bench_pid = str(t.bench[0].get("id", ""))
	m.user_player_id = bench_pid
	m.human.enabled = false
	m.human.active = null
	rig.set_target(null)
	_step(rig, 150)
	check(rig.effective_mode() == "banco", "banco: user_on_bench assiste do banco (%s)" % rig.effective_mode())
	var cp: Vector3 = rig.get_camera().global_position
	check(cp.z < -Consts.HALF_WIDTH - 1.0 and cp.y < 1.6, "banco: câmera sentada no banco (%s)" % cp)
	# a parede do banco fica ATRÁS dos reservas (StadiumBuilder._benches: c.z + 0,3); a câmera olha para o campo
	var bc: Vector3 = BenchArea.bench_center("home")
	var look_dir: Vector3 = -rig.get_camera().global_basis.z
	check(cp.z > bc.z + 0.45 and look_dir.z > 0.3, "banco: câmera à frente da parede do banco, olhando o campo (%s, %s)" % [cp, look_dir])
	rig.set_mode("treinador")
	m.user_on_bench = false
	_step(rig, 40)
	cp = rig.get_camera().global_position
	check(rig.effective_mode() == "treinador" and cp.z < -Consts.HALF_WIDTH and cp.y > 1.5 and cp.y < 2.2 and _cam_ok(rig),
		"treinador: câmera na área técnica à altura dos olhos (%s)" % cp)
	# presets gráficos: "baixo" encurta o plano distante e desliga a vinheta cosmética do sprint
	var old_gfx: Dictionary = Settings.graphics.duplicate()
	Settings.set_value("graphics", "preset", "baixo")
	check(rig.s_fx_low and is_equal_approx(rig.get_camera().far, 450.0), "presets: 'baixo' reduz o custo da câmera")
	Settings.set_value("graphics", "preset", "alto")
	check(not rig.s_fx_low and is_equal_approx(rig.get_camera().far, 900.0), "presets: 'alto' restaura")
	for gk: Variant in old_gfx:
		Settings.graphics[gk] = old_gfx[gk]
	Settings.changed.emit("graphics", "")
	m.queue_free()
	await _frames(2)


func _test_entrance() -> void:
	Settings.set_value("camera", "mode", "primeira_pessoa")
	var m: MatchEngine = _new_visual_match({"skip_entrance": false})
	await _frames(3)
	var rig: CameraRig = m.camera_rig
	check(rig.is_cinematic_playing() and rig.effective_mode() == "entrada", "entrada: cinemática dos times toca no início")
	check(m.entrance_min_time > 7.0, "entrada: motor espera a cinemática das escalações (%.1f s)" % m.entrance_min_time)
	var captions: Dictionary = {}
	rig.set_process(false)
	for i: int in 800:
		rig._process(1.0 / 30.0)
		var ct: String = rig.overlay.caption_text()
		if ct != "":
			captions[ct] = true
		if not rig.is_cinematic_playing():
			break
	check(captions.size() >= 3, "entrada: legendas do confronto e das escalações (%d)" % captions.size())
	var m2_done: bool = not rig.is_cinematic_playing()
	check(m2_done, "entrada: termina sozinha")
	m.queue_free()
	await _frames(2)
	# pular a entrada devolve o controle
	var m2: MatchEngine = _new_visual_match({"skip_entrance": false})
	await _frames(3)
	var rig2: CameraRig = m2.camera_rig
	rig2.set_process(false)
	_finished_log.clear()
	rig2.cinematic_finished.connect(func(n: String, s: bool) -> void: _finished_log.append("%s:%s" % [n, s]))
	rig2._process(1.0 / 60.0)
	m2.skip_entrance()
	_step(rig2, 4)
	check(not rig2.is_cinematic_playing() and "entrada:true" in _finished_log, "entrada: pular encerra a cinemática")
	_step(rig2, 90)
	check(rig2.effective_mode() == "primeira_pessoa", "entrada: depois de pular volta para a 1ª pessoa (%s)" % rig2.effective_mode())
	m2.queue_free()
	await _frames(2)
