extends CareerScreen
## Seleção (convocação): faixa CONVOCADO! (ou o que falta para ser chamado), categoria (Sub-17 / Sub-20 /
## Principal), jogos da seleção na agenda e o histórico de jogos/gols por categoria. O jogador 3D veste as cores
## da bandeira. Regras: CareerNational (base) + convocação do world (principal).

var stage: MenuStage3D


func _init() -> void:
	ghost_title = "Seleção"


func _nat_kit(cid: String) -> Dictionary:
	var fc: Array = GameData.get_country(cid).get("flag_colors", ["#ffffff", "#1f5fd1", "#111111"])
	var p: Dictionary = PlayerCareer.player(c)
	return {"primary": str(fc[0]), "secondary": str(fc[1 % fc.size()]), "accent": str(fc[2 % fc.size()]), "pattern": "liso",
		"number": int(p.get("number", 10)), "name": str(p.get("display_name", "")).to_upper(), "is_goalkeeper": str(p.get("position", "")) == "GOL",
		"captain": false}


func _build_career() -> void:
	var p: Dictionary = PlayerCareer.player(c)
	var cid: String = str(p.get("nationality", ""))
	var country: Dictionary = GameData.get_country(cid)
	stage = MenuStage3D.new()
	stage.name = "Stage"
	add_child(stage)
	move_child(stage, bg.get_index() + 1)
	stage.setup({"scenery": "", "floor": false})
	stage.add_player(CareerScreen.user_model(c), _nat_kit(cid), Vector3(0, 0, 0), -0.2, "vitrine_maos_cintura")
	stage.aim_camera(Vector3(1.45, 1.2, 4.6), Vector3(1.45, 1.1, 0), 36.0, false)
	var nat: Dictionary = c.get("national", {})
	var senior: bool = CompetitionRunner.is_called_up(GameData.world, str(c["player_id"]))
	var youth: bool = bool(nat.get("youth_called", false)) and not CareerNational.pending_youth_fixtures(c, int(GameData.world["abs_week"])).is_empty()
	var level: String = "Principal" if senior else (str(nat.get("level", "")) if youth else CareerNational.level_for_age(int(p.get("age", 15))))
	var root: HBoxContainer = UIKit.hbox(20)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_top = 80
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(root)
	var mid: VBoxContainer = UIKit.vbox(0)
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(mid)
	var right: VBoxContainer = UIKit.vbox(14)
	right.custom_minimum_size = Vector2(940, 0)
	root.add_child(right)
	var banner := PanelContainer.new()
	banner.add_theme_stylebox_override("panel", UITheme.panel(UITheme.GREEN.darkened(0.35) if senior or youth else Color(UITheme.NAVY_2, 0.9), 4,
		Color(UITheme.GOLD, 0.8) if senior or youth else Color(0, 0, 0, 0), 2, Vector4(24, 14, 24, 14)))
	right.add_child(banner)
	var bh: HBoxContainer = UIKit.hbox(18)
	banner.add_child(bh)
	var flag := FlagChip.new().set_country(cid)
	flag.custom_minimum_size = Vector2(84, 56)
	flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bh.add_child(flag)
	var bv: VBoxContainer = UIKit.vbox(2)
	bh.add_child(bv)
	var tt: Label = UIKit.label(("CONVOCADO!" if senior or youth else "SELEÇÃO · %s" % str(country.get("name", "")).to_upper()), "TitleLabel")
	tt.add_theme_font_override("font", UITheme.font_title())
	tt.add_theme_font_size_override("font_size", 44)
	tt.add_theme_color_override("font_color", UITheme.GOLD if senior or youth else UITheme.WHITE)
	bv.add_child(tt)
	var sub: String
	if senior or youth:
		sub = "Seleção %s %s · %s" % [str(country.get("name", "")), level, "chamado pelo técnico da seleção"]
	elif level != "":
		sub = "Categoria %s: overall %d+ e boa forma (ou nota média 7,2+) para ser chamado na próxima data FIFA." % [level,
			CareerNational.youth_threshold(cid, int(p.get("age", 15)))]
	else:
		sub = "Seleção principal: seja um dos melhores do país na posição e esteja em boa forma."
	var sl: Label = UIKit.label(sub, "HeaderLabel")
	sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sl.custom_minimum_size = Vector2(760, 0)
	bv.add_child(sl)
	# jogos e histórico
	var row: HBoxContainer = UIKit.hbox(14)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(row)
	var games := PanelContainer.new()
	games.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY_2, 0.9), 4, Color(0, 0, 0, 0), 0, Vector4(18, 12, 18, 12)))
	games.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(games)
	var gv: VBoxContainer = UIKit.vbox(8)
	games.add_child(gv)
	gv.add_child(section_title("Jogos da seleção"))
	var n: int = 0
	for e: Variant in PlayerCareer.agenda(c, 20, 20):
		var ed: Dictionary = e
		if str(ed["kind"]) != "jogo" or not (str(ed["home"]) == cid or str(ed["away"]) == cid):
			continue
		var h: HBoxContainer = UIKit.hbox(10)
		h.add_child(FlagChip.new().set_country(str(ed["home"])))
		var score: String = ("%d x %d" % [int(ed["home_goals"]), int(ed["away_goals"])]) if bool(ed["played"]) else "x"
		var gl: Label = UIKit.label("%s  %s  %s" % [str(GameData.get_country(str(ed["home"])).get("name", ed["home_name"])), score,
			str(GameData.get_country(str(ed["away"])).get("name", ed["away_name"]))], "HeaderLabel")
		gl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(gl)
		h.add_child(FlagChip.new().set_country(str(ed["away"])))
		gv.add_child(h)
		gv.add_child(UIKit.label("%s/%s · %s" % [str(ed["date"]).substr(8, 2), str(ed["date"]).substr(5, 2), str(ed["comp_name"])], "SmallLabel"))
		n += 1
		if n >= 5:
			break
	if n == 0:
		gv.add_child(UIKit.label("Nenhum jogo de seleção marcado para você.", "SmallLabel"))
	var caps := StatsGrid.new()
	var items: Array = []
	for lvl: String in ["Sub-17", "Sub-20", "Principal"]:
		items.append(["%s jogos" % lvl, int(nat.get("caps", {}).get(lvl, 0))])
		items.append(["%s gols" % lvl, int(nat.get("goals", {}).get(lvl, 0))])
	caps.setup(items, 2)
	caps.custom_minimum_size = Vector2(340, 0)
	row.add_child(caps)
	mid.add_child(UIKit.expand())
	mid.add_child(make_bottom_bar())
