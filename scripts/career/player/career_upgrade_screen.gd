extends CareerScreen
## UPGRADE (tela_6): radar dos 6 grupos à esquerda, o jogador 3D em pé no centro, e à direita o OVR + 6 cartões
## (custo em XP, MÁX pelo potencial/idade, ícone, valor atual). Tocar/A num cartão compra +1 (pendente);
## RESETAR desfaz, AUTO distribui (foco do arquétipo), MELHORAR grava no jogador do world. Lógica: CareerUpgrade.

var up: CareerUpgrade
var stage: MenuStage3D
var radar: RadarChart
var cards: Array[Button] = []
var ovr_label: Label
var xp_label: Label
var pending_label: Label
var commit_button: Button


func _init() -> void:
	ghost_title = "Upgrade"


func _build_backdrop() -> void:
	bg.visible = true


func _build_career() -> void:
	up = CareerUpgrade.new(PlayerCareer.player(c))
	stage = MenuStage3D.new()
	stage.name = "Stage"
	add_child(stage)
	move_child(stage, bg.get_index() + 1)
	stage.setup({"scenery": "", "floor": false})
	stage.add_player(CareerScreen.user_model(c), CareerScreen.user_kit(c), Vector3(0, 0, 0), 0.0, "vitrine_bracos_tras")
	stage.aim_camera(Vector3(1.05, 1.05, 4.4), Vector3(1.05, 0.98, 0), 34.0, false)
	var root: HBoxContainer = UIKit.hbox(10)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_top = 76
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(root)
	var left: VBoxContainer = UIKit.vbox(10)
	left.custom_minimum_size = Vector2(520, 0)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(left)
	var nm := PanelContainer.new()
	nm.add_theme_stylebox_override("panel", UITheme.panel(Color(0, 0, 0, 0.75), 0, Color(0, 0, 0, 0), 0, Vector4(18, 6, 40, 6)))
	nm.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var nv: VBoxContainer = UIKit.vbox(2)
	nm.add_child(nv)
	var p: Dictionary = up.work
	nv.add_child(UIKit.label(str(p.get("display_name", "")), "HeaderLabel"))
	var meta: HBoxContainer = UIKit.hbox(6)
	nv.add_child(meta)
	meta.add_child(FlagChip.new().set_country(str(p.get("nationality", ""))))
	meta.add_child(chip(str(p.get("position", "")), UITheme.BLUE_2))
	meta.add_child(chip(PlayerArchetypes.display_name(str(p.get("archetype", "equilibrado"))), UITheme.PURPLE.lightened(0.2)))
	left.add_child(nm)
	radar = RadarChart.new()
	radar.name = "Radar"
	radar.custom_minimum_size = Vector2(500, 500)
	radar.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(radar)
	var mid := Control.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(mid)
	var right: VBoxContainer = UIKit.vbox(10)
	right.custom_minimum_size = Vector2(1000, 0)
	root.add_child(right)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY_2, 0.85), 0, Color(0, 0, 0, 0), 0, Vector4(22, 12, 22, 22)))
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(panel)
	var pv: VBoxContainer = UIKit.vbox(12)
	panel.add_child(pv)
	var oh: HBoxContainer = UIKit.hbox(0)
	oh.alignment = BoxContainer.ALIGNMENT_CENTER
	pv.add_child(oh)
	var ob := PanelContainer.new()
	ob.add_theme_stylebox_override("panel", UITheme.panel(UITheme.WHITE, 4, Color(0, 0, 0, 0), 0, Vector4(22, 2, 22, 4)))
	oh.add_child(ob)
	var ov: VBoxContainer = UIKit.vbox(0)
	ob.add_child(ov)
	ovr_label = UIKit.label("", "InkLabel", HORIZONTAL_ALIGNMENT_CENTER)
	ovr_label.add_theme_font_override("font", UITheme.font_title())
	ovr_label.add_theme_font_size_override("font_size", 44)
	ov.add_child(ovr_label)
	ov.add_child(UIKit.label("OVR", "InkSmall", HORIZONTAL_ALIGNMENT_CENTER))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pv.add_child(grid)
	for g: Variant in up.group_ids():
		var b := Button.new()
		b.name = "Card_" + str(g)
		b.custom_minimum_size = Vector2(310, 250)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_buy.bind(str(g)))
		grid.add_child(b)
		cards.append(b)
	var bar: HBoxContainer = make_bottom_bar()
	bar.add_theme_constant_override("separation", 14)
	right.add_child(bar)
	var rb: Button = UIKit.icon_button("reset", 72, "DarkButton")
	rb.name = "Reset"
	rb.pressed.connect(func() -> void:
		up.reset()
		_refresh())
	bar.add_child(rb)
	var ab: Button = UIKit.button("Auto", "DarkButton", "up", Vector2(220, 72))
	ab.name = "Auto"
	ab.pressed.connect(func() -> void:
		if up.auto() == 0:
			UIToast.show_toast(self, "XP insuficiente para melhorar.", "aviso")
		_refresh())
	bar.add_child(ab)
	var xv: VBoxContainer = UIKit.vbox(0)
	bar.add_child(xv)
	xp_label = UIKit.label("", "HeaderLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	xv.add_child(xp_label)
	pending_label = UIKit.label("", "SmallLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	xv.add_child(pending_label)
	commit_button = UIKit.button("Melhorar", "PrimaryButton", "check", Vector2(300, 72))
	commit_button.name = "Commit"
	commit_button.pressed.connect(_commit)
	bar.add_child(commit_button)
	_refresh()


func preferred_focus() -> Control:
	return cards[0] if not cards.is_empty() else null


func _buy(g: String) -> void:
	if up.add(g):
		AudioManager.play_ui("ui_click")
	else:
		var inf: Dictionary = up.group_info(g)
		UIToast.show_toast(self, str(inf["reason"]) if str(inf["reason"]) != "" else "Não dá para melhorar", "aviso")
	_refresh()


func _commit() -> void:
	var n: int = up.commit()
	if n > 0:
		UIToast.show_toast(self, "+%d ponto(s) de atributo · OVR %d" % [n, int(up.original["overall"])], "ok")
		AudioManager.play_ui("ui_confirm")
		if bool(c.get("options", {}).get("autosave", true)):
			SaveSystem.autosave()
	_refresh()


func _refresh() -> void:
	var p: Dictionary = up.work
	ovr_label.text = str(int(p.get("overall", 0)))
	var delta: int = int(p.get("overall", 0)) - int(up.original.get("overall", 0))
	if delta > 0:
		ovr_label.text += " (+%d)" % delta
	xp_label.text = "%d XP" % int(p.get("xp", 0))
	pending_label.text = ("%d ponto(s) pendente(s) · -%d XP" % [up.pending, up.spent]) if up.pending > 0 else "Pot. %d" % int(p.get("potential", 0))
	commit_button.disabled = up.pending == 0
	var labels: Array = []
	var ids: Array = up.group_ids()
	for i: int in ids.size():
		labels.append(str(ids[i]))
		_draw_card(cards[i], up.group_info(str(ids[i])))
	var orig := CareerUpgrade.new(up.original)
	radar.set_values(labels, up.radar_values(), orig.radar_values() if up.pending > 0 else [], 100.0)


func _draw_card(b: Button, inf: Dictionary) -> void:
	for ch: Node in b.get_children():
		ch.queue_free()
	var focus_c: bool = bool(inf["focus"])
	var base: Color = UITheme.BLUE.darkened(0.15)
	b.add_theme_stylebox_override("normal", UITheme.panel(base, 0, Color(0, 0, 0, 0), 0, Vector4.ZERO))
	b.add_theme_stylebox_override("hover", UITheme.panel(base.lightened(0.12), 0, Color(0, 0, 0, 0), 0, Vector4.ZERO))
	b.add_theme_stylebox_override("pressed", UITheme.panel(base.darkened(0.1), 0, Color(0, 0, 0, 0), 0, Vector4.ZERO))
	b.add_theme_stylebox_override("focus", UITheme.panel(Color(0, 0, 0, 0), 0, UITheme.WHITE, 4, Vector4.ZERO))
	var h: HBoxContainer = UIKit.hbox(0)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var lv: VBoxContainer = UIKit.vbox(6)
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(lv)
	var cost := PanelContainer.new()
	cost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ok: bool = bool(inf["ok"])
	cost.add_theme_stylebox_override("panel", UITheme.panel(UITheme.RED if not ok else UITheme.BLUE_2, 0, Color(0, 0, 0, 0), 0,
		Vector4(14, 2, 14, 2)))
	var ct: String = ("%d XP" % int(inf["cost"])) if str(inf["attr"]) != "" else "MÁX"
	var cl: Label = UIKit.label(ct, "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	cl.text = ct
	cost.add_child(cl)
	lv.add_child(cost)
	var ic := UIIcon.make(str(inf["icon"]), 86, UITheme.WHITE)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_child(ic)
	var nl: Label = UIKit.label(str(inf["id"]), "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	lv.add_child(nl)
	var rv: VBoxContainer = UIKit.vbox(0)
	rv.custom_minimum_size = Vector2(120, 0)
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(rv)
	var mx: Label = UIKit.label("MÁX %d" % int(inf["max"]), "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
	mx.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	rv.add_child(mx)
	if focus_c:
		var fl: Label = UIKit.label("FOCO", "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
		fl.add_theme_color_override("font_color", UITheme.GOLD)
		rv.add_child(fl)
	rv.add_child(UIKit.expand())
	var vp := PanelContainer.new()
	vp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp.add_theme_stylebox_override("panel", UITheme.panel(UITheme.BLUE_2.darkened(0.25) if not ok else UITheme.BLUE_2, 0,
		Color(0, 0, 0, 0), 0, Vector4(8, 8, 8, 8)))
	rv.add_child(vp)
	var vl: Label = UIKit.label(str(int(inf["value"])), "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	vl.add_theme_font_size_override("font_size", 52)
	vp.add_child(vl)
	rv.add_child(UIKit.expand())
	var gn: Label = UIKit.label(str(inf["name"]), "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
	rv.add_child(gn)
