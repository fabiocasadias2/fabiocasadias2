class_name MatchHUD
extends CanvasLayer
## HUD PROVISÓRIO da partida (Agente 5) — o Agente 7 faz o definitivo (hud_touch/hud_gamepad) usando os sinais
## e consultas do MatchEngine (ver HANDOFF [5]). Mostra: placar + relógio, notificações, barra de força,
## jogador controlado + fôlego, mira/curva das cobranças, controles do espectador (1x/2x/4x/pular), menu de pausa
## (continuar, câmera, substituições, sair), painel de resultado e controles de toque mínimos.

var engine: MatchEngine = null
var score_label: Label
var clock_label: Label
var info_label: Label
var notif_label: Label
var power_bar: ProgressBar
var power_label: Label
var player_label: Label
var stamina_bar: ProgressBar
var aim_label: Label
var spectate_box: HBoxContainer
var pause_panel: PanelContainer
var subs_panel: PanelContainer
var result_panel: PanelContainer
var touch_root: Control
var _notif_t: float = 0.0
var _subs_out: String = ""
var _subs_list_out: VBoxContainer
var _subs_list_in: VBoxContainer
var _subs_info: Label
var _cam_btn: Button
var _touch_stick_id: int = -1
var _touch_stick_origin: Vector2 = Vector2.ZERO
var _text_acc: float = 0.0
var warn_label: Label
var after_sub_panel: PanelContainer


func setup(e: MatchEngine) -> void:
	engine = e
	name = "MatchHUD"
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	e.notification.connect(_on_notification)
	e.goal_scored.connect(func(_s: String, _id: String) -> void: _refresh_score())
	e.clock_updated.connect(func(m: String, _h: int) -> void: clock_label.text = m)
	e.user_substituted.connect(func(_r: String) -> void: show_after_sub())


static func _panel_style(alpha: float = 0.62) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.07, 0.04, alpha)
	sb.border_color = Color("#d9a21b")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _label(text: String, size: int, color: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 4)
	return l


func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# placar
	var sp := PanelContainer.new()
	sp.add_theme_stylebox_override("panel", _panel_style())
	sp.position = Vector2(18, 14)
	root.add_child(sp)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	sp.add_child(row)
	score_label = _label("", 24, Color("#f5f1e0"))
	row.add_child(score_label)
	clock_label = _label("0'", 24, Color("#ffd75e"))
	row.add_child(clock_label)
	info_label = _label("", 16, Color(1, 1, 1, 0.75))
	info_label.position = Vector2(20, 58)
	root.add_child(info_label)
	_refresh_score()
	# notificação
	notif_label = _label("", 30, Color("#ffe08a"))
	notif_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	notif_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notif_label.offset_left = -400
	notif_label.offset_right = 400
	notif_label.offset_top = 70
	root.add_child(notif_label)
	# força
	power_bar = ProgressBar.new()
	power_bar.show_percentage = false
	power_bar.custom_minimum_size = Vector2(260, 16)
	power_bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	power_bar.offset_left = -130
	power_bar.offset_right = 130
	power_bar.offset_top = -60
	power_bar.offset_bottom = -44
	power_bar.max_value = 1.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#ffb21b")
	fill.set_corner_radius_all(4)
	power_bar.add_theme_stylebox_override("fill", fill)
	power_bar.visible = false
	root.add_child(power_bar)
	power_label = _label("", 16)
	power_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	power_label.offset_left = -130
	power_label.offset_top = -86
	root.add_child(power_label)
	# jogador controlado
	player_label = _label("", 18)
	player_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	player_label.offset_left = 20
	player_label.offset_top = -62
	root.add_child(player_label)
	stamina_bar = ProgressBar.new()
	stamina_bar.show_percentage = false
	stamina_bar.max_value = 1.0
	stamina_bar.custom_minimum_size = Vector2(160, 8)
	stamina_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	stamina_bar.offset_left = 20
	stamina_bar.offset_top = -30
	stamina_bar.offset_right = 180
	stamina_bar.offset_bottom = -22
	var sf := StyleBoxFlat.new()
	sf.bg_color = Color("#3fd16b")
	stamina_bar.add_theme_stylebox_override("fill", sf)
	root.add_child(stamina_bar)
	aim_label = _label("", 18, Color("#bfe8ff"))
	aim_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	aim_label.offset_left = -220
	aim_label.offset_right = 220
	aim_label.offset_top = -120
	aim_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(aim_label)
	# espectador
	spectate_box = HBoxContainer.new()
	spectate_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	spectate_box.offset_left = -470
	spectate_box.offset_top = 14
	spectate_box.add_theme_constant_override("separation", 6)
	root.add_child(spectate_box)
	var lbl := _label("Assistindo", 18, Color("#ffd75e"))
	lbl.name = "SpectateLabel"
	spectate_box.add_child(lbl)
	for s: float in [1.0, 2.0, 4.0]:
		var b := Button.new()
		b.text = "%dx" % int(s)
		b.custom_minimum_size = Vector2(56, 40)
		b.pressed.connect(func() -> void: engine.set_sim_speed(s))
		spectate_box.add_child(b)
	var skip := Button.new()
	skip.text = "Pular p/ o fim"
	skip.custom_minimum_size = Vector2(150, 40)
	skip.pressed.connect(func() -> void: engine.skip_to_end())
	spectate_box.add_child(skip)
	_build_pause(root)
	_build_subs(root)
	_build_result(root)
	_build_touch(root)
	_build_user_sub(root)


func _build_pause(root: Control) -> void:
	pause_panel = PanelContainer.new()
	pause_panel.add_theme_stylebox_override("panel", _panel_style(0.9))
	pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	pause_panel.offset_left = -200
	pause_panel.offset_right = 200
	pause_panel.offset_top = -170
	pause_panel.offset_bottom = 170
	pause_panel.visible = false
	root.add_child(pause_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	pause_panel.add_child(v)
	var t := _label("PAUSA", 30, Color("#ffd75e"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var cont := Button.new()
	cont.text = "Continuar"
	cont.pressed.connect(func() -> void: set_paused(false))
	v.add_child(cont)
	_cam_btn = Button.new()
	_cam_btn.pressed.connect(func() -> void:
		if engine.camera_rig:
			engine.camera_rig.cycle_mode()
		_update_cam_btn())
	v.add_child(_cam_btn)
	var subs := Button.new()
	subs.text = "Substituições"
	subs.pressed.connect(func() -> void: _open_subs())
	v.add_child(subs)
	var quit := Button.new()
	quit.text = "Abandonar partida"
	quit.pressed.connect(func() -> void: engine.exit_match(true))
	v.add_child(quit)
	for b: Node in v.get_children():
		if b is Button:
			(b as Button).custom_minimum_size = Vector2(320, 48)
	cont.name = "Continue"


func _update_cam_btn() -> void:
	if engine.camera_rig:
		_cam_btn.text = "Câmera: %s" % str(Consts.CAMERA_MODE_NAMES.get(engine.camera_rig.mode, engine.camera_rig.mode))


func _build_subs(root: Control) -> void:
	subs_panel = PanelContainer.new()
	subs_panel.add_theme_stylebox_override("panel", _panel_style(0.94))
	subs_panel.set_anchors_preset(Control.PRESET_CENTER)
	subs_panel.offset_left = -430
	subs_panel.offset_right = 430
	subs_panel.offset_top = -280
	subs_panel.offset_bottom = 280
	subs_panel.visible = false
	root.add_child(subs_panel)
	var v := VBoxContainer.new()
	subs_panel.add_child(v)
	_subs_info = _label("Escolha quem sai e depois quem entra", 20, Color("#ffd75e"))
	v.add_child(_subs_info)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 20)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	var s1 := ScrollContainer.new()
	s1.custom_minimum_size = Vector2(400, 420)
	h.add_child(s1)
	_subs_list_out = VBoxContainer.new()
	s1.add_child(_subs_list_out)
	var s2 := ScrollContainer.new()
	s2.custom_minimum_size = Vector2(400, 420)
	h.add_child(s2)
	_subs_list_in = VBoxContainer.new()
	s2.add_child(_subs_list_in)
	var close := Button.new()
	close.text = "Voltar"
	close.custom_minimum_size = Vector2(200, 44)
	close.pressed.connect(func() -> void:
		subs_panel.visible = false
		pause_panel.visible = true)
	v.add_child(close)


func _open_subs() -> void:
	var side: String = engine.user_side
	if side == "none" or engine.control_mode == "single_player":
		_on_notification("Substituições: decisão do técnico")
		return
	pause_panel.visible = false
	subs_panel.visible = true
	_subs_out = ""
	_fill_subs()


func _fill_subs() -> void:
	for c: Node in _subs_list_out.get_children():
		c.queue_free()
	for c: Node in _subs_list_in.get_children():
		c.queue_free()
	var t: TeamAI = engine.teams[engine.user_side]
	_subs_info.text = "Substituições: %d/%d  —  %s" % [t.subs_used + t.pending_subs.size(), t.max_subs,
		"agora escolha quem entra" if _subs_out != "" else "escolha quem sai"]
	for p: Footballer in t.active_players():
		var b := Button.new()
		b.text = "%s  %s  (%.0f%% fôlego)%s" % [p.role, p.display_name, p.stamina * 100.0, "  ⚠" if p.injured else ""]
		b.custom_minimum_size = Vector2(380, 36)
		b.toggle_mode = true
		b.button_pressed = p.pid == _subs_out
		var pid: String = p.pid
		b.pressed.connect(func() -> void:
			_subs_out = pid
			_fill_subs())
		_subs_list_out.add_child(b)
	for d: Dictionary in t.bench:
		var b2 := Button.new()
		b2.text = "%s  %s  (%d)" % [str(d.get("position", "")), str(d.get("display_name", "")), int(d.get("overall", 0))]
		b2.custom_minimum_size = Vector2(380, 36)
		b2.disabled = _subs_out == ""
		var in_id: String = str(d["id"])
		b2.pressed.connect(func() -> void:
			if engine.request_substitution(engine.user_side, _subs_out, in_id):
				_on_notification("Substituição confirmada (na próxima parada)")
			_subs_out = ""
			_fill_subs())
		_subs_list_in.add_child(b2)


## Carreira (Agente 5B): aviso fixo de substituição iminente do jogador do usuário e, depois que ele sai, a
## escolha entre continuar assistindo do banco ou simular até o fim (nunca vira espectador sem aviso).
func _build_user_sub(root: Control) -> void:
	warn_label = _label("", 20, Color("#ff9d5c"))
	warn_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	warn_label.offset_left = -420
	warn_label.offset_right = 420
	warn_label.offset_top = 118
	warn_label.visible = false
	root.add_child(warn_label)
	after_sub_panel = PanelContainer.new()
	after_sub_panel.add_theme_stylebox_override("panel", _panel_style(0.9))
	after_sub_panel.set_anchors_preset(Control.PRESET_CENTER)
	after_sub_panel.offset_left = -300
	after_sub_panel.offset_right = 300
	after_sub_panel.offset_top = -110
	after_sub_panel.offset_bottom = 110
	after_sub_panel.visible = false
	root.add_child(after_sub_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	after_sub_panel.add_child(v)
	var t := _label("Você foi substituído", 26, Color("#ffd75e"))
	t.name = "Title"
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	var watch := Button.new()
	watch.name = "Watch"
	watch.text = "Assistir do banco"
	watch.custom_minimum_size = Vector2(230, 56)
	watch.pressed.connect(func() -> void:
		after_sub_panel.visible = false
		engine.choose_after_sub("watch"))
	h.add_child(watch)
	var sim := Button.new()
	sim.text = "Simular até o fim"
	sim.custom_minimum_size = Vector2(230, 56)
	sim.pressed.connect(func() -> void:
		after_sub_panel.visible = false
		engine.choose_after_sub("simulate"))
	h.add_child(sim)


func show_after_sub() -> void:
	if after_sub_panel == null or engine.finished:
		return
	(after_sub_panel.find_child("Title", true, false) as Label).text = "Você foi substituído (%s)" % \
		(engine.user_sub_pending_reason if engine.user_sub_pending_reason != "" else "decisão do técnico")
	after_sub_panel.visible = true
	InputHub.set_mouse_look(false)
	(after_sub_panel.find_child("Watch", true, false) as Button).grab_focus.call_deferred()


func _build_result(root: Control) -> void:
	result_panel = PanelContainer.new()
	result_panel.add_theme_stylebox_override("panel", _panel_style(0.92))
	result_panel.set_anchors_preset(Control.PRESET_CENTER)
	result_panel.offset_left = -360
	result_panel.offset_right = 360
	result_panel.offset_top = -240
	result_panel.offset_bottom = 240
	result_panel.visible = false
	root.add_child(result_panel)


func show_result(r: Dictionary) -> void:
	for c: Node in result_panel.get_children():
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	result_panel.add_child(v)
	var t := _label("FIM DE JOGO", 30, Color("#ffd75e"))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sc: String = "%s  %d x %d  %s" % [engine.team_name("home"), int(r["home_goals"]), int(r["away_goals"]), engine.team_name("away")]
	if int(r["home_pens"]) + int(r["away_pens"]) > 0:
		sc += "\n(pênaltis %d x %d)" % [int(r["home_pens"]), int(r["away_pens"])]
	var s := _label(sc, 24)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(s)
	var st: Dictionary = r["stats"]
	var lines: Array[String] = [
		"Posse: %.0f%% x %.0f%%" % [float(st.get("possession_home", 50)), float(st.get("possession_away", 50))],
		"Finalizações: %d (%d no alvo) x %d (%d no alvo)" % [int(st.get("shots_home", 0)), int(st.get("shots_on_target_home", 0)), int(st.get("shots_away", 0)), int(st.get("shots_on_target_away", 0))],
		"Escanteios: %d x %d   Faltas: %d x %d" % [int(st.get("corners_home", 0)), int(st.get("corners_away", 0)), int(st.get("fouls_home", 0)), int(st.get("fouls_away", 0))],
	]
	for e: Dictionary in r["events"]:
		if str(e["type"]) in ["goal", "own_goal"]:
			var ps: Dictionary = (r.get("player_stats", {}) as Dictionary).get(str(e["player_id"]), {})
			lines.append("⚽ %d' %s (%s)%s" % [int(e["minute"]), str(ps.get("name", "?")), engine.team_short(str(e["team"])), " (contra)" if str(e["type"]) == "own_goal" else ""])
	var up: Dictionary = r.get("user_player", {})
	if engine.user_player_id != "":
		lines.append("Sua nota: %.1f  (%d min, %d gols, %d assist.)" % [float(up.get("rating", 6.0)), int(up.get("minutes", 0)), int(up.get("goals", 0)), int(up.get("assists", 0))])
	for l: String in lines:
		v.add_child(_label(l, 18))
	var b := Button.new()
	b.text = "Continuar"
	b.custom_minimum_size = Vector2(240, 50)
	b.pressed.connect(func() -> void: engine.exit_match(false))
	v.add_child(b)
	result_panel.visible = true
	InputHub.set_mouse_look(false)
	b.grab_focus.call_deferred()


func _build_touch(root: Control) -> void:
	touch_root = Control.new()
	touch_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(touch_root)
	var buttons: Array = [["shoot", "Chute", Vector2(-130, -150)], ["pass", "Passe", Vector2(-250, -90)],
		["through_pass", "Prof.", Vector2(-130, -270)], ["lob_pass", "Cruz.", Vector2(-250, -210)],
		["sprint", "Correr", Vector2(-370, -90)], ["skill", "Drible", Vector2(-370, -210)],
		["switch_player", "Trocar", Vector2(-250, -330)], ["tackle", "Desarme", Vector2(-130, -390)]]
	for b: Array in buttons:
		var btn := Button.new()
		btn.text = str(b[1])
		btn.custom_minimum_size = Vector2(104, 104)
		btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		btn.offset_left = (b[2] as Vector2).x
		btn.offset_top = (b[2] as Vector2).y
		btn.offset_right = (b[2] as Vector2).x + 104
		btn.offset_bottom = (b[2] as Vector2).y + 104
		btn.modulate.a = float(Settings.controls.get("hud_opacity", 0.7))
		var action: String = str(b[0])
		btn.button_down.connect(func() -> void: InputHub.press_virtual(action))
		btn.button_up.connect(func() -> void: InputHub.release_virtual(action))
		touch_root.add_child(btn)
	var pause := Button.new()
	pause.text = "II"
	pause.custom_minimum_size = Vector2(64, 52)
	pause.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	pause.offset_left = -80
	pause.offset_top = 70
	pause.pressed.connect(func() -> void: set_paused(true))
	touch_root.add_child(pause)


func _input(event: InputEvent) -> void:
	if touch_root == null or not touch_root.visible:
		return
	# joystick virtual flutuante na metade esquerda
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		var half: float = get_viewport().get_visible_rect().size.x * 0.45
		if t.pressed and t.position.x < half and _touch_stick_id < 0:
			_touch_stick_id = t.index
			_touch_stick_origin = t.position
		elif not t.pressed and t.index == _touch_stick_id:
			_touch_stick_id = -1
			InputHub.set_virtual_move(Vector2.ZERO)
	elif event is InputEventScreenDrag:
		var d: InputEventScreenDrag = event
		if d.index == _touch_stick_id:
			var v: Vector2 = (d.position - _touch_stick_origin) / 90.0
			InputHub.set_virtual_move(Vector2(v.x, -v.y).limit_length(1.0))


func set_paused(p: bool) -> void:
	if engine.finished and p:
		return
	get_tree().paused = p
	pause_panel.visible = p
	subs_panel.visible = false
	InputHub.gameplay_enabled = not p
	InputHub.set_mouse_look(not p)
	if p:
		_update_cam_btn()
		(pause_panel.find_child("Continue", true, false) as Button).grab_focus.call_deferred()


func _refresh_score() -> void:
	var t: String = "%s %d x %d %s" % [engine.team_short("home"), engine.home_goals, engine.away_goals, engine.team_short("away")]
	if score_label.text != t:
		score_label.text = t


func _on_notification(text: String) -> void:
	notif_label.text = text
	_notif_t = 2.6


func _process(delta: float) -> void:
	if engine == null:
		return
	if InputHub.just_pressed("pause") and not engine.finished:
		set_paused(not get_tree().paused)
	if _notif_t > 0.0:
		_notif_t -= delta
		notif_label.modulate.a = clampf(_notif_t, 0.0, 1.0)
	# textos a ~10 Hz (barra de força todo quadro)
	_text_acc += delta
	var do_text: bool = _text_acc > 0.1
	if do_text:
		_text_acc = 0.0
		_refresh_score()
	var st: String = engine.rules.state
	var extra: String = ""
	if engine.rules.state == "PENALTY_SHOOTOUT":
		extra = "Pênaltis: %d x %d" % [engine.rules.shootout_score("home"), engine.rules.shootout_score("away")]
	elif st == "HALF_TIME":
		extra = "Intervalo"
	elif st in MatchRules.RESTARTS:
		extra = {"KICKOFF": "Saída de bola", "THROW_IN": "Lateral", "CORNER": "Escanteio", "GOAL_KICK": "Tiro de meta",
			"FREE_KICK": "Falta", "PENALTY": "Pênalti", "OFFSIDE": "Impedimento"}.get(st, "")
	if st in MatchRules.RESTARTS and engine.rules.human_restart and not engine.rules.restart_executed and engine.rules.restart_ready_t >= 0.0:
		extra += " — sua cobrança: Passe / Chute / Cruzamento"
	elif st == "PRE_MATCH":
		extra = "Entrada dos times — aperte Passe para pular"
	if do_text:
		info_label.text = extra
		var warn: bool = engine.user_sub_pending_reason != "" and not engine.user_subbed_off and not engine.finished
		warn_label.visible = warn
		if warn:
			warn_label.text = "Atenção: o técnico vai te substituir na próxima parada (%s)" % engine.user_sub_pending_reason
	var h: HumanController = engine.human
	var fb: Footballer = h.active if h else null
	var ctrl: bool = fb != null and h.enabled
	player_label.visible = ctrl
	stamina_bar.visible = ctrl
	if ctrl and do_text:
		player_label.text = "%d %s (%s)" % [fb.number, fb.display_name, fb.role]
		stamina_bar.value = fb.stamina
	var charging: String = ""
	for a: String in ["shoot", "pass", "through_pass", "lob_pass"]:
		if InputHub.is_pressed(a) and InputHub.charge(a) > 0.02:
			charging = a
	power_bar.visible = ctrl and charging != ""
	power_label.visible = power_bar.visible
	if charging != "":
		power_bar.value = InputHub.charge(charging)
		power_label.text = {"shoot": "Força do chute", "pass": "Passe", "through_pass": "Profundidade", "lob_pass": "Lançamento"}[charging]
	aim_label.visible = h != null and h.aiming
	if aim_label.visible:
		aim_label.text = "Mira: analógico   Curva: %+.2f (RS / Prof.)   Chute: segure e solte" % h.curve
	var spect: bool = engine.control_mode == "spectate" or (h != null and not h.enabled)
	spectate_box.visible = spect and not engine.finished
	var sl: Label = spectate_box.get_node("SpectateLabel") as Label
	sl.text = "Assistindo do banco" if engine.user_on_bench or engine.user_subbed_off else "Assistindo"
	touch_root.visible = InputHub.active_scheme == "toque" and ctrl and not get_tree().paused and not engine.finished
