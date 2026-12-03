class_name MatchHUD
extends CanvasLayer
## HUD DEFINITIVO da partida (Agente 7). Mesma interface usada pelo MatchEngine:
##   hud = MatchHUD.new(); add_child(hud); hud.setup(engine)
##   hud.show_result(result)      fim de jogo (estatísticas + Continuar → engine.exit_match(false))
##   hud.set_paused(bool)         menu de pausa (continuar, câmera, substituições, configurações, abandonar)
##   hud.show_after_sub()         usuário substituído: assistir do banco ou simular
## Extras para Carreira/Treinador (Etapas 8/9B):
##   hud.show_coach_message(texto, de, respostas)  mensagem do técnico (cartão; com respostas = caixa de diálogo)
##   hud.show_banner(texto, cor)                    faixa grande central (ex.: "GOL!")
## Partes: placar (HUDScoreboard), radar (HUDRadar, opcional), jogador controlado + fôlego + barra de força,
## avisos (substituição, cobranças), dicas de botões (HUDGamepad) e HUD de toque (HUDTouch). O HUD mostra o de
## toque ou o de controle/teclado conforme o ÚLTIMO dispositivo usado (InputHub.active_scheme).
## Leve: textos a ~10 Hz, sem recriar nós por quadro.

var engine: MatchEngine = null
var root: Control
var scoreboard: HUDScoreboard
var radar: HUDRadar
var touch: HUDTouch
var hints: HUDGamepad
var info_label: Label
var notif_panel: PanelContainer
var notif_label: Label
var banner: PanelContainer
var banner_label: Label
var warn_panel: PanelContainer
var warn_label: Label
var player_box: VBoxContainer
var player_label: Label
var stamina_bar: ProgressBar
var power_box: VBoxContainer
var power_bar: ProgressBar
var power_label: Label
var aim_label: Label
var spectate_box: HBoxContainer
var coach_card: PanelContainer
var coach_label: Label
var pause_panel: Control
var subs_panel: Control
var settings_panel: Control
var after_sub_panel: Control
var result_panel: Control
var _cam_btn: Button
var _subs_out: String = ""
var _subs_list_out: VBoxContainer
var _subs_list_in: VBoxContainer
var _subs_info: Label
var _notif_t: float = 0.0
var _banner_t: float = 0.0
var _coach_t: float = 0.0
var _text_acc: float = 0.0
var _context: String = "attack"


func setup(e: MatchEngine) -> void:
	engine = e
	name = "MatchHUD"
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	e.notification.connect(_on_notification)
	e.goal_scored.connect(_on_goal)
	e.clock_updated.connect(func(_m: String, _h: int) -> void: scoreboard.refresh())
	e.user_substituted.connect(func(_r: String) -> void: show_after_sub())
	e.card_shown.connect(_on_card)
	Settings.changed.connect(_on_settings)
	if DevTools and DevTools.args.has("hud-demo"):
		_demo.call_deferred(str(DevTools.args["hud-demo"]))


## Capturas/QA: --hud-demo=pause|subs|settings|result|coach|after_sub abre o estado depois de alguns segundos.
func _demo(what: String) -> void:
	await get_tree().create_timer(float(DevTools.args.get("hud-demo-at", 3.0)), true).timeout
	match what:
		"pause": set_paused(true)
		"subs":
			set_paused(true)
			_open_subs()
		"settings":
			set_paused(true)
			_open_settings()
		"result": engine.skip_to_end()
		"coach":
			show_coach_message("Abre pela direita e cruza na área! O lateral deles está cansado.", "Técnico")
			show_banner("Gol!  RNC", UITheme.RED, 30.0)
		"after_sub": show_after_sub()


# ============================================================================================ construção

func _build() -> void:
	root = Control.new()
	root.name = "Root"
	root.theme = UITheme.get_theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var safe := Control.new()
	safe.name = "Safe"
	safe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(safe)
	safe.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sm: Vector4 = UIKit.safe_margins(root)
	safe.offset_left = 18 + sm.x
	safe.offset_top = 12 + sm.y
	safe.offset_right = -(18 + sm.z)
	safe.offset_bottom = -(10 + sm.w)
	# toque (embaixo de tudo)
	touch = HUDTouch.new()
	touch.name = "Touch"
	safe.add_child(touch)
	touch.pause_requested.connect(func() -> void: set_paused(true))
	# placar + informação da jogada
	var tl: VBoxContainer = UIKit.vbox(6)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(tl)
	tl.position = Vector2.ZERO
	scoreboard = HUDScoreboard.new()
	scoreboard.name = "Scoreboard"
	scoreboard.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tl.add_child(scoreboard)
	scoreboard.setup(engine)
	info_label = _outlined("", 18, UITheme.WHITE)
	tl.add_child(info_label)
	# notificação (topo-centro) e faixa grande
	notif_panel = PanelContainer.new()
	notif_panel.add_theme_stylebox_override("panel", UITheme.panel(Color(0.04, 0.05, 0.16, 0.85), 2, Color(0, 0, 0, 0), 0,
		Vector4(22, 6, 22, 6)))
	notif_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(notif_panel)
	notif_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	notif_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	notif_panel.offset_top = 150
	notif_label = UIKit.label("", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	notif_panel.add_child(notif_label)
	notif_panel.visible = false
	banner = UIScreen.make_banner("Gol!", 72)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(banner)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner.grow_vertical = Control.GROW_DIRECTION_BOTH
	banner_label = banner.get_child(0) as Label
	banner.visible = false
	# aviso de substituição
	warn_panel = PanelContainer.new()
	warn_panel.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.ORANGE, 0.92), 2, Color(0, 0, 0, 0), 0,
		Vector4(18, 6, 18, 6)))
	warn_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(warn_panel)
	warn_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	warn_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	warn_panel.offset_top = 204
	warn_label = UIKit.label("", "InkLabel", HORIZONTAL_ALIGNMENT_CENTER)
	warn_panel.add_child(warn_label)
	warn_panel.visible = false
	# mensagem do técnico (cartão à esquerda)
	coach_card = PanelContainer.new()
	coach_card.theme_type_variation = "LilacPanel"
	coach_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coach_card.custom_minimum_size = Vector2(360, 0)
	safe.add_child(coach_card)
	coach_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	coach_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	var ch: HBoxContainer = UIKit.hbox(12)
	coach_card.add_child(ch)
	ch.add_child(UIIcon.make("whistle", 40, UITheme.INK))
	coach_label = UIKit.label("", "InkSmall")
	coach_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coach_label.custom_minimum_size = Vector2(290, 0)
	ch.add_child(coach_label)
	coach_card.visible = false
	# centro-baixo: mira, força, jogador controlado, radar
	var bc: VBoxContainer = UIKit.vbox(6)
	bc.name = "BottomCenter"
	bc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bc.alignment = BoxContainer.ALIGNMENT_END
	safe.add_child(bc)
	bc.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bc.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bc.grow_vertical = Control.GROW_DIRECTION_BEGIN
	aim_label = _outlined("", 17, Color("#bfe8ff"))
	aim_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bc.add_child(aim_label)
	power_box = UIKit.vbox(2)
	power_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bc.add_child(power_box)
	power_label = _outlined("", 16, UITheme.WHITE)
	power_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	power_box.add_child(power_label)
	power_bar = _bar(Vector2(280, 16), UITheme.GOLD)
	power_box.add_child(power_bar)
	power_box.visible = false
	player_box = UIKit.vbox(3)
	player_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bc.add_child(player_box)
	player_label = _outlined("", 18, UITheme.WHITE)
	player_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	player_box.add_child(player_label)
	stamina_bar = _bar(Vector2(200, 7), UITheme.GREEN)
	stamina_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	player_box.add_child(stamina_bar)
	radar = HUDRadar.new()
	radar.name = "Radar"
	radar.setup(engine)
	radar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	bc.add_child(radar)
	# dicas de botões (controle/teclado)
	hints = HUDGamepad.new()
	hints.name = "Hints"
	safe.add_child(hints)
	hints.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hints.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hints.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# espectador (topo-direita)
	spectate_box = UIKit.hbox(8)
	spectate_box.name = "Spectate"
	safe.add_child(spectate_box)
	spectate_box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	spectate_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var lbl: Label = _outlined("Assistindo", 18, UITheme.GOLD)
	lbl.name = "SpectateLabel"
	spectate_box.add_child(lbl)
	for s: float in [1.0, 2.0, 4.0]:
		var b: Button = UIKit.button("%dx" % int(s), "ChipButton", "", Vector2(64, 52))
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: engine.set_sim_speed(s))
		spectate_box.add_child(b)
	var skip: Button = UIKit.button("Pular p/ o fim", "ChipButton", "", Vector2(170, 52))
	skip.focus_mode = Control.FOCUS_NONE
	skip.pressed.connect(func() -> void: engine.skip_to_end())
	spectate_box.add_child(skip)
	var pb: Button = UIKit.icon_button("pause", 52, "ChipButton")
	pb.focus_mode = Control.FOCUS_NONE
	pb.pressed.connect(func() -> void: set_paused(true))
	spectate_box.add_child(pb)
	_build_pause()
	_build_subs()
	_build_settings()
	_build_user_sub()
	_build_result()
	_on_settings("controls", "")


func _outlined(text: String, size_px: int, c: Color) -> Label:
	var l: Label = UIKit.label(text, "HeaderLabel")
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _bar(sz: Vector2, c: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.max_value = 1.0
	b.custom_minimum_size = sz
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_stylebox_override("background", UITheme.panel(Color(0, 0, 0, 0.55), 2, Color(1, 1, 1, 0.5), 1, Vector4.ZERO))
	b.add_theme_stylebox_override("fill", UITheme.panel(c, 2, Color(0, 0, 0, 0), 0, Vector4.ZERO))
	return b


## Camada modal: fundo escurecido + painel central. Retorna o painel (conteúdo vai em panel.get_child(0)).
func _overlay(node_name: String, min_size: Vector2, variation: String = "GlassPanel") -> Control:
	var ov := Control.new()
	ov.name = node_name
	ov.visible = false
	ov.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(ov)
	ov.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.1, 0.72)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ov.add_child(cc)
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var p := PanelContainer.new()
	p.name = "Panel"
	p.theme_type_variation = variation
	p.custom_minimum_size = min_size
	cc.add_child(p)
	var v: VBoxContainer = UIKit.vbox(12)
	v.name = "V"
	p.add_child(v)
	return ov


func _content(ov: Control) -> VBoxContainer:
	return ov.find_child("V", true, false) as VBoxContainer


func _build_pause() -> void:
	pause_panel = _overlay("Pause", Vector2(460, 0))
	var v: VBoxContainer = _content(pause_panel)
	var t: Label = UIKit.label("Pausa", "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	t.text = t.text.to_upper()
	t.add_theme_font_override("font", UITheme.font_title())
	v.add_child(t)
	var cont: Button = UIKit.button("Continuar", "PrimaryButton", "play", Vector2(420, 68))
	cont.name = "Continue"
	cont.pressed.connect(func() -> void: set_paused(false))
	v.add_child(cont)
	_cam_btn = UIKit.button("Câmera", "Button", "camera", Vector2(420, 64))
	_cam_btn.name = "Camera"
	_cam_btn.pressed.connect(func() -> void:
		if engine.camera_rig:
			engine.camera_rig.cycle_mode()
		_update_cam_btn())
	v.add_child(_cam_btn)
	var subs: Button = UIKit.button("Substituições", "Button", "swap", Vector2(420, 64))
	subs.name = "Subs"
	subs.pressed.connect(_open_subs)
	v.add_child(subs)
	var cfg: Button = UIKit.button("Configurações", "Button", "gear", Vector2(420, 64))
	cfg.name = "Settings"
	cfg.pressed.connect(_open_settings)
	v.add_child(cfg)
	var quit: Button = UIKit.button("Abandonar partida", "DarkButton", "close", Vector2(420, 64))
	quit.name = "Quit"
	quit.pressed.connect(func() -> void:
		var d: UIDialog = UIDialog.confirm(root, "Abandonar partida", "O resultado conta como abandono. Sair mesmo?", "Abandonar",
			"Cancelar")
		d.closed.connect(func(i: int) -> void:
			if i == 0:
				get_tree().paused = false
				engine.exit_match(true)
			else:
				quit.grab_focus()))
	v.add_child(quit)
	for b: Node in v.get_children():
		if b is Button:
			(b as Button).alignment = HORIZONTAL_ALIGNMENT_LEFT


func _update_cam_btn() -> void:
	if engine.camera_rig:
		_cam_btn.text = "%s: %s" % [UIKit.tr_ui("Câmera"), CameraRig.mode_display_name(engine.camera_rig.mode)]


func _build_subs() -> void:
	subs_panel = _overlay("Subs", Vector2(940, 560), "CardPanel")
	var v: VBoxContainer = _content(subs_panel)
	_subs_info = UIKit.label("", "HeaderLabel")
	v.add_child(_subs_info)
	var h: HBoxContainer = UIKit.hbox(20)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	for k: int in 2:
		var col: VBoxContainer = UIKit.vbox(6)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(col)
		col.add_child(UIKit.label("Em campo (sai)" if k == 0 else "Banco (entra)", "SmallLabel"))
		var s := ScrollContainer.new()
		s.custom_minimum_size = Vector2(440, 400)
		s.follow_focus = true
		s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		col.add_child(s)
		var list: VBoxContainer = UIKit.vbox(4)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.add_child(list)
		if k == 0:
			_subs_list_out = list
		else:
			_subs_list_in = list
	var back: Button = UIKit.back_button()
	back.pressed.connect(_close_subs)
	v.add_child(back)


func _open_subs() -> void:
	if engine.user_side == "none" or engine.control_mode == "single_player":
		_on_notification(UIKit.tr_ui("Substituições: decisão do técnico"))
		return
	pause_panel.visible = false
	subs_panel.visible = true
	_subs_out = ""
	_fill_subs()


func _close_subs() -> void:
	subs_panel.visible = false
	pause_panel.visible = true
	(pause_panel.find_child("Subs", true, false) as Button).grab_focus()


func _fill_subs() -> void:
	for c: Node in _subs_list_out.get_children():
		c.queue_free()
	for c: Node in _subs_list_in.get_children():
		c.queue_free()
	var t: TeamAI = engine.teams[engine.user_side]
	_subs_info.text = "%s %d/%d — %s" % [UIKit.tr_ui("Substituições"), t.subs_used + t.pending_subs.size(), t.max_subs,
		UIKit.tr_ui("agora escolha quem entra") if _subs_out != "" else UIKit.tr_ui("escolha quem sai")]
	var first: Button = null
	for p: Footballer in t.active_players():
		var b: Button = UIKit.button("%s  %d %s  ·  %d%% %s%s" % [p.role, p.number, p.display_name, roundi(p.stamina * 100.0),
			UIKit.tr_ui("fôlego"), "  ✚" if p.injured else ""], "Button", "", Vector2(420, 52))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_pressed = p.pid == _subs_out
		var pid: String = p.pid
		b.pressed.connect(func() -> void:
			_subs_out = pid
			_fill_subs())
		_subs_list_out.add_child(b)
		if first == null or p.pid == _subs_out:
			first = b
	var first_in: Button = null
	for d: Dictionary in t.bench:
		var b2: Button = UIKit.button("%s  %s  (%d)" % [str(d.get("position", "")), str(d.get("display_name", "")),
			int(d.get("overall", 0))], "Button", "", Vector2(420, 52))
		b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b2.disabled = _subs_out == ""
		var in_id: String = str(d["id"])
		b2.pressed.connect(func() -> void:
			if engine.request_substitution(engine.user_side, _subs_out, in_id):
				UIToast.show_toast(root, UIKit.tr_ui("Substituição confirmada (na próxima parada)"), "ok")
			_subs_out = ""
			_fill_subs())
		_subs_list_in.add_child(b2)
		if first_in == null:
			first_in = b2
	var f: Button = first_in if (_subs_out != "" and first_in) else first
	if f:
		f.grab_focus.call_deferred()


func _build_settings() -> void:
	settings_panel = _overlay("SettingsOverlay", Vector2(1100, 600), "GlassPanel")
	var v: VBoxContainer = _content(settings_panel)
	var sp := SettingsPanel.new()
	sp.name = "SettingsPanel"
	sp.in_match = true
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sp.custom_minimum_size = Vector2(1060, 470)
	v.add_child(sp)
	sp.hud_editor_requested.connect(func() -> void:
		_on_notification(UIKit.tr_ui("Edite o layout pelo menu Configurações → Controles")))
	var back: Button = UIKit.back_button()
	back.pressed.connect(_close_settings)
	v.add_child(back)


func _open_settings() -> void:
	pause_panel.visible = false
	settings_panel.visible = true
	var sp: SettingsPanel = settings_panel.find_child("SettingsPanel", true, false) as SettingsPanel
	var r: Control = sp.first_row()
	if r:
		r.grab_focus.call_deferred()


func _close_settings() -> void:
	var sp: SettingsPanel = settings_panel.find_child("SettingsPanel", true, false) as SettingsPanel
	sp.save()
	settings_panel.visible = false
	pause_panel.visible = true
	(pause_panel.find_child("Settings", true, false) as Button).grab_focus()


## Carreira (Agente 5B): depois que o usuário sai, escolher entre assistir do banco ou simular até o fim.
func _build_user_sub() -> void:
	after_sub_panel = _overlay("AfterSub", Vector2(620, 0), "GlassPanel")
	var v: VBoxContainer = _content(after_sub_panel)
	var t: Label = UIKit.label("Você foi substituído", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	t.name = "Title"
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(t)
	var h: HBoxContainer = UIKit.hbox(16)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	var watch: Button = UIKit.button("Assistir do banco", "PrimaryButton", "camera", Vector2(280, 68))
	watch.name = "Watch"
	watch.pressed.connect(func() -> void:
		after_sub_panel.visible = false
		engine.choose_after_sub("watch"))
	h.add_child(watch)
	var sim: Button = UIKit.button("Simular até o fim", "DarkButton", "stopwatch", Vector2(280, 68))
	sim.name = "Simulate"
	sim.pressed.connect(func() -> void:
		after_sub_panel.visible = false
		engine.choose_after_sub("simulate"))
	h.add_child(sim)


func show_after_sub() -> void:
	if after_sub_panel == null or engine.finished:
		return
	(after_sub_panel.find_child("Title", true, false) as Label).text = "%s (%s)" % [UIKit.tr_ui("Você foi substituído"),
		engine.user_sub_pending_reason if engine.user_sub_pending_reason != "" else UIKit.tr_ui("decisão do técnico")]
	after_sub_panel.visible = true
	touch.reset()
	InputHub.set_mouse_look(false)
	(after_sub_panel.find_child("Watch", true, false) as Button).grab_focus.call_deferred()


func _build_result() -> void:
	result_panel = _overlay("Result", Vector2(1120, 600), "GlassPanel")


func show_result(r: Dictionary) -> void:
	var v: VBoxContainer = _content(result_panel)
	for c: Node in v.get_children():
		c.queue_free()
	var t: Label = UIKit.label("Fim de jogo", "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	t.text = t.text.to_upper()
	t.add_theme_font_override("font", UITheme.font_title())
	v.add_child(t)
	var sv := MatchStatsView.new()
	sv.name = "Stats"
	sv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sv)
	sv.setup(r, engine.config, engine.user_player_id)
	var bar: HBoxContainer = UIKit.hbox(12)
	bar.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(bar)
	var b: Button = UIKit.button("Continuar", "PrimaryButton", "check", Vector2(300, 68))
	b.name = "Continue"
	b.pressed.connect(func() -> void: engine.exit_match(false))
	bar.add_child(b)
	for ov: Control in [pause_panel, subs_panel, settings_panel, after_sub_panel]:
		ov.visible = false
	result_panel.visible = true
	touch.reset()
	InputHub.set_mouse_look(false)
	b.grab_focus.call_deferred()


# ============================================================================================ API extra

## Mensagem do técnico/clube. Sem respostas: cartão à esquerda por alguns segundos. Com respostas: caixa de diálogo
## (UIDialog.message) — conecte `closed(índice)` no retorno.
func show_coach_message(text: String, from: String = "Técnico", replies: Array = []) -> UIDialog:
	if replies.is_empty():
		coach_label.text = "%s\n%s" % [UIKit.tr_ui(from).to_upper(), text]
		coach_card.visible = true
		_coach_t = 5.0
		UIKit.slide_in(coach_card, Vector2(-80, 0))
		return null
	touch.reset()
	return UIDialog.message(root, from, text, replies, "whistle")


func show_banner(text: String, c: Color = UITheme.RED, seconds: float = 2.4) -> void:
	banner_label.text = UIKit.tr_ui(text).to_upper()
	var sb: StyleBoxFlat = (banner.get_theme_stylebox("panel") as StyleBoxFlat).duplicate()
	sb.bg_color = c
	banner.add_theme_stylebox_override("panel", sb)
	banner.visible = true
	banner.reset_size()
	UIKit.pop_in(banner, 0.0, 0.6)
	_banner_t = seconds


func _on_goal(side: String, _scorer: String) -> void:
	scoreboard.refresh()
	var k: Dictionary = engine.kit_for(side, {}, false)
	show_banner("%s  %s" % [UIKit.tr_ui("Gol!"), engine.team_short(side)], UIKit.color(k.get("primary", "#e8173f")).darkened(0.1))


func _on_card(_pid: String, color: String) -> void:
	UIToast.show_toast(root, UIKit.tr_ui("Cartão amarelo") if color == "yellow" else UIKit.tr_ui("Cartão vermelho"), "cartao", 2.0)


func _on_notification(text: String) -> void:
	notif_label.text = text
	notif_panel.visible = text != ""
	notif_panel.reset_size()
	notif_panel.modulate.a = 1.0
	_notif_t = 2.6


func _on_settings(section: String, _key: String) -> void:
	if section != "controls" or radar == null:
		return
	radar.visible = bool(Settings.get_value("controls", "radar", true))


# ============================================================================================ pausa / entrada

func set_paused(p: bool) -> void:
	if engine.finished and p:
		return
	get_tree().paused = p
	pause_panel.visible = p
	subs_panel.visible = false
	settings_panel.visible = false
	InputHub.gameplay_enabled = not p
	InputHub.set_mouse_look(not p)
	touch.reset()
	if p:
		InputHub.release_all_virtual()
		_update_cam_btn()
		(pause_panel.find_child("Continue", true, false) as Button).grab_focus.call_deferred()


func is_paused() -> bool:
	return pause_panel.visible or subs_panel.visible or settings_panel.visible


func _input(event: InputEvent) -> void:
	if engine == null or UIDialog.open_count() > 0:
		return
	if subs_panel.visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close_subs()
	elif settings_panel.visible:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_close_settings()
		else:
			var st: int = UIKit.tab_step(event)
			if st != 0:
				get_viewport().set_input_as_handled()
				(settings_panel.find_child("SettingsPanel", true, false) as SettingsPanel).tabs.step(st)
	elif pause_panel.visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		set_paused(false)


# ============================================================================================ atualização

func _process(delta: float) -> void:
	if engine == null:
		return
	if InputHub.just_pressed("pause") and not engine.finished and not is_paused():
		set_paused(true)
	if _notif_t > 0.0:
		_notif_t -= delta
		notif_panel.modulate.a = clampf(_notif_t * 2.0, 0.0, 1.0)
		if _notif_t <= 0.0:
			notif_panel.visible = false
	if _banner_t > 0.0:
		_banner_t -= delta
		if _banner_t <= 0.0:
			banner.visible = false
	if _coach_t > 0.0:
		_coach_t -= delta
		if _coach_t <= 0.0:
			coach_card.visible = false
	var h: HumanController = engine.human
	var fb: Footballer = h.active if h else null
	var ctrl: bool = fb != null and h.enabled and not engine.finished
	# barra de força: todo quadro (é a única coisa que precisa ser fluida)
	var charging: String = ""
	if ctrl:
		for a: String in ["shoot", "pass", "through_pass", "lob_pass"]:
			if InputHub.is_pressed(a) and InputHub.charge(a) > 0.02:
				charging = a
	power_box.visible = charging != ""
	if charging != "":
		var c: float = InputHub.charge(charging)
		power_bar.value = c
		(power_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UITheme.GOLD.lerp(UITheme.RED, clampf(c * 1.2 - 0.2, 0.0, 1.0))
	_text_acc += delta
	if _text_acc < 0.1:
		return
	_text_acc = 0.0
	scoreboard.refresh()
	_refresh_info()
	var warn: bool = engine.user_sub_pending_reason != "" and not engine.user_subbed_off and not engine.finished
	warn_panel.visible = warn
	if warn:
		var wt: String = "%s (%s)" % [UIKit.tr_ui("Atenção: o técnico vai te substituir na próxima parada"), engine.user_sub_pending_reason]
		if warn_label.text != wt:
			warn_label.text = wt
			warn_panel.reset_size()
	player_box.visible = ctrl
	if ctrl:
		var pt: String = "%d  %s  ·  %s" % [fb.number, fb.display_name.to_upper(), fb.role]
		if player_label.text != pt:
			player_label.text = pt
		stamina_bar.value = fb.stamina
		(stamina_bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = UITheme.GREEN if fb.stamina > 0.45 else \
			(UITheme.ORANGE if fb.stamina > 0.2 else UITheme.RED)
	if charging != "":
		power_label.text = UIKit.tr_ui({"shoot": "Força do chute", "pass": "Passe", "through_pass": "Enfiada",
			"lob_pass": "Cruzamento"}[charging])
	aim_label.visible = h != null and h.aiming
	if aim_label.visible:
		aim_label.text = "%s   %s %+.2f" % [UIKit.tr_ui("Mira: analógico · Chute: segure e solte"), UIKit.tr_ui("Curva"), h.curve]
	var spect: bool = engine.control_mode == "spectate" or (h != null and not h.enabled)
	spectate_box.visible = spect and not engine.finished
	(spectate_box.get_node("SpectateLabel") as Label).text = UIKit.tr_ui("Assistindo do banco") \
		if engine.user_on_bench or engine.user_subbed_off else UIKit.tr_ui("Assistindo")
	# contexto dos botões e dispositivo
	_context = "attack"
	if ctrl and not fb.has_ball and not _human_restart():
		_context = "gk" if fb.is_goalkeeper else "defense"
	var scheme: String = InputHub.active_scheme
	var modal: bool = is_paused() or result_panel.visible or after_sub_panel.visible
	touch.visible = scheme == "toque" and ctrl and not modal
	touch.set_context(_context)
	hints.visible = scheme != "toque" and ctrl and not modal and bool(Settings.get_value("controls", "button_hints", true))
	if hints.visible:
		hints.set_context(_context, scheme)


func _human_restart() -> bool:
	return engine.rules.state in MatchRules.RESTARTS and engine.rules.human_restart and not engine.rules.restart_executed


func _refresh_info() -> void:
	var st: String = engine.rules.state
	var extra: String = ""
	if st == "PENALTY_SHOOTOUT":
		extra = "%s %d x %d" % [UIKit.tr_ui("Pênaltis:"), engine.rules.shootout_score("home"), engine.rules.shootout_score("away")]
	elif st == "HALF_TIME":
		extra = UIKit.tr_ui("Intervalo")
	elif st in MatchRules.RESTARTS:
		extra = UIKit.tr_ui(str({"KICKOFF": "Saída de bola", "THROW_IN": "Lateral", "CORNER": "Escanteio", "GOAL_KICK": "Tiro de meta",
			"FREE_KICK": "Falta", "PENALTY": "Pênalti", "OFFSIDE": "Impedimento"}.get(st, "")))
	if _human_restart() and engine.rules.restart_ready_t >= 0.0:
		extra += " — " + UIKit.tr_ui("sua cobrança: Passe / Chute / Cruzar")
	elif st == "PRE_MATCH":
		extra = UIKit.tr_ui("Entrada dos times — aperte Passe para pular")
	if info_label.text != extra:
		info_label.text = extra
