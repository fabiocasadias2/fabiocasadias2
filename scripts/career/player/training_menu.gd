extends CareerScreen
## Treino da semana (1 por semana): cartões dos minijogos da posição (goleiro tem Reflexos e Defesa), com a última
## nota de cada um. Escolher um abre o minijogo 3D no CT (training_drill.tscn); "Simular treino" resolve na hora
## (TrainingGrades.simulated_score). A nota S/A/B/C/D vira XP, chance de +1 atributo e confiança do técnico.

var cards: Array[UIMenuCard] = []


func _init() -> void:
	ghost_title = "Treino"


func _build_career() -> void:
	var v: VBoxContainer = UIKit.vbox(14)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 70
	body.add_child(v)
	var top: HBoxContainer = UIKit.hbox(16)
	v.add_child(top)
	top.add_child(UIScreen.make_banner("Treino da semana", 32))
	top.add_child(UIKit.expand())
	top.add_child(make_player_strip())
	var done: bool = PlayerCareer.training_done(c)
	if done:
		var r: Dictionary = c.get("week", {}).get("training", {})
		var info := PanelContainer.new()
		info.theme_type_variation = "GlassPanel"
		v.add_child(info)
		info.add_child(UIKit.label("Treino desta semana concluído: %s, nota %s (+%d XP). Volte na próxima semana." % [
			str(TrainingGrades.get_def(str(r.get("drill", ""))).get("name", "")), str(r.get("grade", "-")), int(r.get("xp", 0))],
			"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(grid)
	var last: Dictionary = {}
	for e: Variant in c.get("training_log", []):
		var ed: Dictionary = e
		if not last.has(str(ed["drill"])):
			last[str(ed["drill"])] = str(ed["grade"])
	var drills: Array[Dictionary] = TrainingGrades.drills_for(str(PlayerCareer.player(c).get("position", "MC")))
	for d: Dictionary in drills:
		var id: String = str(d["id"])
		var badge: String = ("Última: %s" % last[id]) if last.has(id) else ""
		var card: UIMenuCard = UIMenuCard.create(str(d["name"]), str(d["icon"]), UITheme.BLUE.darkened(0.1) if not done else UITheme.DARK_2,
			str(d.get("description", "")), badge)
		card.name = "Drill_" + id
		card.custom_minimum_size = Vector2(500, 210)
		card.banner_color = UITheme.RED if not done else Color(0, 0, 0, 0.4)
		card.disabled = done
		card.pressed.connect(func() -> void: SceneRouter.goto(PlayerCareer.ROUTES["drill"], {"drill": id}))
		grid.add_child(card)
		cards.append(card)
	var bar: HBoxContainer = make_bottom_bar()
	v.add_child(bar)
	if not done:
		var sim: Button = UIKit.button("Simular treino", "DarkButton", "play", Vector2(320, 72))
		sim.name = "SimTraining"
		sim.pressed.connect(_simulate)
		bar.add_child(sim)


func preferred_focus() -> Control:
	return cards[0] if not cards.is_empty() else null


func _simulate() -> void:
	var r: Dictionary = PlayerCareer.simulate_training(c)
	if r.is_empty():
		return
	show_result(self, r)


## Diálogo de resultado do treino (usado também pelo minijogo 3D). Ao fechar volta ao HUB.
static func show_result(parent: Node, r: Dictionary) -> UIDialog:
	var v: VBoxContainer = UIKit.vbox(10)
	v.custom_minimum_size = Vector2(620, 0)
	var g: String = str(r.get("grade", "C"))
	var gl: Label = UIKit.label(g, "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	gl.add_theme_font_override("font", UITheme.font_title())
	gl.add_theme_font_size_override("font_size", 140)
	gl.add_theme_color_override("font_color", Color(str(TrainingGrades.GRADE_COLORS.get(g, "#ffffff"))))
	v.add_child(gl)
	v.add_child(UIKit.label("%s · nota %.1f" % [str(TrainingGrades.get_def(str(r.get("drill", ""))).get("name", "")), float(r.get("score10", 0))],
		"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var extra: String = "+%d XP" % int(r.get("xp", 0))
	if str(r.get("attr", "")) != "":
		extra += "  ·  +1 %s" % str(r["attr"]).replace("_", " ").capitalize()
	var xl: Label = UIKit.label(extra, "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	xl.add_theme_color_override("font_color", UITheme.GOLD)
	v.add_child(xl)
	var tr: float = float(r.get("trust", 0))
	v.add_child(UIKit.label("Confiança do técnico %+d" % int(tr), "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var d: UIDialog = UIDialog.custom(parent, "Resultado do treino", v, ["Continuar"])
	d.closed.connect(func(_i: int) -> void: SceneRouter.goto(PlayerCareer.ROUTES["hub"]))
	return d
