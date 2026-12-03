extends CareerScreen
## Opções da carreira de jogador: DURAÇÃO DA PARTIDA (minutos totais; 10 min = 5+5, a prorrogação é proporcional:
## metade de um tempo) lida pelo motor via MatchConfig.half_minutes / extra_half_minutes (PlayerCareer.prepare_match),
## dificuldade, começar sempre no banco, autosave, salvar agora e sair para o menu.

const DURATIONS: Array = [[1.0, "2 min (1+1)"], [2.0, "4 min (2+2)"], [3.0, "6 min (3+3)"], [5.0, "10 min (5+5)"], [7.5, "15 min (7,5+7,5)"],
	[10.0, "20 min (10+10)"], [15.0, "30 min (15+15)"], [22.5, "45 min (22,5+22,5)"], [45.0, "90 min (45+45)"]]

var first: Control


func _init() -> void:
	ghost_title = "Opções"


func _build_career() -> void:
	var o: Dictionary = c["options"]
	var v: VBoxContainer = UIKit.vbox(10)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 110
	v.offset_left = 220
	v.offset_right = -220
	body.add_child(v)
	var cur: float = float(o.get("half_minutes", 5.0))
	var best: float = 5.0
	for d: Array in DURATIONS:
		if absf(float(d[0]) - cur) < absf(best - cur):
			best = float(d[0])
	var dur: UISettingRow = UISettingRow.selector("Duração da partida", DURATIONS, best, func(x: Variant) -> void:
		o["half_minutes"] = float(x))
	dur.name = "Duration"
	v.add_child(dur)
	first = dur
	var note: Label = UIKit.label("A prorrogação dura metade de um tempo (ex.: 10 min → 2,5 + 2,5).", "SmallLabel")
	v.add_child(note)
	v.add_child(UISettingRow.selector("Dificuldade", Consts.DIFFICULTIES.map(func(d: String) -> Array: return [d, Consts.DIFFICULTY_NAMES[d]]),
		str(o.get("difficulty", "semi")), func(x: Variant) -> void: o["difficulty"] = str(x)))
	v.add_child(UISettingRow.toggle("Começar sempre no banco", bool(o.get("start_on_bench", false)), func(x: Variant) -> void:
		o["start_on_bench"] = bool(x)))
	v.add_child(UISettingRow.toggle("Salvar automaticamente", bool(o.get("autosave", true)), func(x: Variant) -> void: o["autosave"] = bool(x)))
	v.add_child(UISettingRow.action("Salvar agora", "Salvar", func() -> void:
		var slot: int = SaveSystem.current_slot if SaveSystem.current_slot > 0 else maxi(SaveSystem.first_free_slot(), 1)
		UIToast.show_toast(self, ("Salvo no slot %d" % slot) if PlayerCareer.save(slot) else "Falha ao salvar", "ok"), "check"))
	v.add_child(UISettingRow.action("Menu principal", "Sair", func() -> void: SceneRouter.goto(GameState.MAIN_MENU), "home"))
	v.add_child(UIKit.expand())
	v.add_child(make_bottom_bar())


func preferred_focus() -> Control:
	return first
