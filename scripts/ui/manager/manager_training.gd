extends ManagerScreen
## TREINOS: plano semanal (foco: equilibrado, físico, finalização, passe, defesa, tático, recuperação, goleiros, bola
## parada, drible) e intensidade (leve / normal / intensa). Ao lado, a PREVISÃO calculada pela fachada
## (`ManagerCareer.training_preview`, mesmas constantes do TrainingPlan): atributos trabalhados, multiplicador de XP,
## recuperação física, risco de lesão por jogador e lesões esperadas no elenco, ganho de familiaridade tática e moral.
## Também: treinos individuais definidos no elenco e o relatório do último treino. O plano é gravado na hora
## (`set_training`); "Treinar agora" aplica a semana de treino (uma vez por semana, senão o avanço treina sozinho).

const FOCUS_ICONS: Dictionary = {"equilibrado": "reset", "fisico": "bolt", "finalizacao": "ball", "passe": "swap",
	"defesa": "shield", "tatico": "field", "recuperacao": "check", "goleiros": "person", "bola_parada": "flag", "drible": "star"}

var focus_buttons: Dictionary = {}
var preview_box: VBoxContainer
var intensity_row: UISettingRow


func _init() -> void:
	ghost_title = "Treinos"


func _build_manager() -> void:
	var st: Dictionary = ManagerCareer.training(c)
	var v: VBoxContainer = frame("Treinos")
	var h: HBoxContainer = UIKit.hbox(14)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	var s1: Array = ManagerUI.section("Plano da semana", Vector2.ZERO, UITheme.GREEN)
	(s1[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s1[0])
	var lv: VBoxContainer = s1[1]
	var grid := GridContainer.new()
	grid.name = "Foci"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_child(grid)
	focus_buttons.clear()
	var group := ButtonGroup.new()
	for f: String in TrainingPlan.FOCI:
		var b: Button = UIKit.button(str(TrainingPlan.FOCI[f]["name"]), "TabButton", str(FOCUS_ICONS.get(f, "whistle")), Vector2(0, 60))
		b.name = "Focus_" + f
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.button_pressed = f == str(st["focus"])
		var key: String = f
		b.pressed.connect(func() -> void: set_plan(key, str(ManagerCareer.training(c)["intensity"])))
		grid.add_child(b)
		focus_buttons[f] = b
	intensity_row = UISettingRow.selector("Intensidade", [["leve", "Leve"], ["normal", "Normal"], ["intensa", "Intensa"]],
		str(st["intensity"]), func(x: Variant) -> void: set_plan(str(ManagerCareer.training(c)["focus"]), str(x)))
	intensity_row.name = "Intensity"
	lv.add_child(intensity_row)
	var s2: Array = ManagerUI.section("Efeito previsto", Vector2(560, 0), UITheme.GOLD)
	h.add_child(s2[0])
	var sl: Array = ManagerUI.scroll_list(6)
	(s2[1] as VBoxContainer).add_child(sl[0])
	preview_box = sl[1]
	_preview()
	var trained: bool = bool(c.get("week", {}).get("trained", false))
	var tb: Button = add_bottom("Treino já feito nesta semana" if trained else "Treinar agora", "PrimaryButton", "whistle", train_now, "TrainNow")
	tb.disabled = trained


func preferred_focus() -> Control:
	return focus_buttons.get(str(ManagerCareer.training(c)["focus"]), null)


## Grava o plano pela fachada e atualiza a previsão.
func set_plan(focus: String, intensity: String) -> bool:
	var r: Dictionary = ManagerCareer.set_training(c, focus, intensity)
	if not bool(r.get("ok", false)):
		toast_result(r)
		return false
	if focus_buttons.has(focus):
		(focus_buttons[focus] as Button).set_pressed_no_signal(true)
	_preview()
	return true


func _preview() -> void:
	for ch: Node in preview_box.get_children():
		preview_box.remove_child(ch)
		ch.queue_free()
	var st: Dictionary = ManagerCareer.training(c)
	var p: Dictionary = ManagerCareer.training_preview(c, str(st["focus"]), str(st["intensity"]))
	var names: Array = []
	for a: Variant in p["attrs"]:
		names.append(str(a).replace("_", " ").replace("gol ", "gol. "))
	preview_box.add_child(UIKit.label(str((TrainingPlan.FOCI[str(st["focus"])] as Dictionary)["name"]).to_upper() + " · " +
		str(st["intensity"]).to_upper(), "HeaderLabel"))
	preview_box.add_child(ManagerUI.para("Atributos: " + (", ".join(names) if not names.is_empty() else
		("nenhum (descanso)" if str(st["focus"]) == "recuperacao" else "os mais indicados de cada jogador"))))
	preview_box.add_child(ManagerUI.meter("Evolução (XP ×%s)" % ("%.2f" % float(p["xp_mult"])).replace(".", ","),
		float(p["xp_mult"]) * 60.0, 100.0, UITheme.BLUE_2))
	preview_box.add_child(ManagerUI.meter("Recuperação física (+%d)" % roundi(float(p["recovery"])), float(p["recovery"]) * 2.5,
		100.0, UITheme.GREEN))
	var risk: float = float(p["injury_risk_pct"])
	preview_box.add_child(ManagerUI.meter("Risco de lesão por jogador: %s%%" % ("%.1f" % risk).replace(".", ","), risk * 50.0,
		100.0, UITheme.RED if risk > 1.0 else (UITheme.ORANGE if risk > 0.4 else UITheme.GREEN)))
	preview_box.add_child(ManagerUI.para("Lesões esperadas no elenco: %s em %d jogadores disponíveis." % [
		("%.2f" % float(p["expected_injuries"])).replace(".", ","), int(p["players"])]))
	preview_box.add_child(ManagerUI.para("Familiaridade tática: +%s" % ("%.1f" % float(p["familiarity_gain"])).replace(".", ",")))
	if str(p["morale_note"]) != "":
		preview_box.add_child(ManagerUI.para("Moral: " + str(p["morale_note"])))
	var ind: Dictionary = st["individual"]
	if not ind.is_empty():
		var parts: Array = []
		for pid: Variant in ind:
			parts.append("%s (%s)" % [str(ManagerCareer.player_detail(c, str(pid)).get("name", "?")),
				str((TrainingPlan.FOCI.get(str(ind[pid]), {}) as Dictionary).get("name", ""))])
		preview_box.add_child(ManagerUI.para("Individuais: " + ", ".join(parts)))
	else:
		preview_box.add_child(ManagerUI.para("Treinos individuais: defina no cartão do jogador (Elenco → Mais)."))
	var rep: Dictionary = st.get("last_report", {})
	if not rep.is_empty():
		preview_box.add_child(ManagerUI.para("Último treino: %d jogador(es) evoluíram, %d lesão(ões), condição média %d, familiaridade %d%%." % [
			(rep.get("gains", {}) as Dictionary).size(), (rep.get("injuries", []) as Array).size(), roundi(float(rep.get("fitness_avg", 0))),
			roundi(float(rep.get("familiarity", 0)))]))


func train_now() -> void:
	var rep: Dictionary = ManagerCareer.train_now(c)
	if rep.is_empty():
		UIToast.show_toast(self, "O treino desta semana já foi feito.", "aviso")
		return
	UIToast.show_toast(self, "Treino feito: %d evoluíram, %d lesão(ões)." % [(rep.get("gains", {}) as Dictionary).size(),
		(rep.get("injuries", []) as Array).size()], "ok", 3.5)
	rebuild()
