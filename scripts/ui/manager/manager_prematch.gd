extends ManagerScreen
## PRÉ-JOGO (dia de jogo do técnico). Payload {"ref": "<comp>|<índice>"} (sem ref = próximo jogo da semana).
## Esquerda: prancheta (somente leitura) com o XI final na formação/posições da tática ativa. Centro: titulares
## (slot, nota na posição, condição, moral) e banco. Direita: adversário, ajuste rápido de postura
## (TacticsData.QUICK) e presets salvos, atalhos para Elenco/Tática e as três saídas:
##   "Jogar em 3D"  → ManagerCareer.prepare_match(c, fx, "team")     → SceneRouter.goto(ROUTES.match)
##   "Assistir"     → ManagerCareer.prepare_match(c, fx, "spectate") → SceneRouter.goto(ROUTES.match)
##   "Simular"      → ManagerCareer.simulate_fixture(c, fx)          → relatório → hub
## A partida 3D volta para o hub (GameState.return_scene), que chama `resolve_returned_match` (ponto de entrada da 9C).

const QUICK_NAMES: Array = [["", "Manter a tática"], ["segurar_resultado", "Segurar o resultado"], ["equilibrar", "Equilibrar"],
	["buscar_vitoria", "Buscar a vitória"]]

var fx: Dictionary = {}
var board: TacticalBoard
var last_report: Dictionary = {}
var quick: String = ""


func _init() -> void:
	ghost_title = "Pré-jogo"


func _build_manager() -> void:
	var ref: String = str(SceneRouter.payload.get("ref", ""))
	fx = {}
	for f: Variant in ManagerCareer.week_fixtures(c):
		if ref == "" or str((f as Dictionary)["ref"]) == ref:
			fx = f
			break
	var v: VBoxContainer = frame("Dia de jogo")
	if fx.is_empty():
		v.add_child(ManagerUI.para("Nenhum jogo do clube nesta semana (ou ele já foi disputado).", "HeaderLabel"))
		return
	var tid: String = ManagerCareer.club_id(c)
	var opp: String = str(fx["away"]) if str(fx["home"]) == tid else str(fx["home"])
	var head := PanelContainer.new()
	head.name = "Fixture"
	head.add_theme_stylebox_override("panel", UITheme.panel(Color(0, 0, 0, 0.45), 4, Color(0, 0, 0, 0), 0, Vector4(16, 6, 16, 6)))
	var hv: VBoxContainer = UIKit.vbox(0)
	head.add_child(hv)
	hv.add_child(ManagerUI.fixture_line(fx))
	hv.add_child(UIKit.label("%s · %s · %s" % [str(fx["comp_name"]), str(fx["round_name"]), str(fx["date_label"])], "SmallLabel",
		HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(head)
	var h: HBoxContainer = UIKit.hbox(12)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	# --- prancheta
	board = TacticalBoard.new()
	board.name = "Board"
	board.focus_mode = Control.FOCUS_NONE
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.custom_minimum_size = Vector2(290, 0)
	h.add_child(board)
	_setup_board()
	# --- escalação
	var s1: Array = ManagerUI.section("Escalação final", Vector2.ZERO, UITheme.BLUE_2)
	(s1[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s1[0])
	var sl: Array = ManagerUI.scroll_list(2)
	(s1[1] as VBoxContainer).add_child(sl[0])
	var lu: Dictionary = ManagerCareer.lineup(c)
	var tac: Dictionary = ManagerCareer.tactics(c)
	for i: int in (lu["xi"] as Array).size():
		var pid: String = str(lu["xi"][i])
		var d: Dictionary = ManagerCareer.player_detail(c, pid)
		var role: String = str(lu["roles"][i]) if i < (lu["roles"] as Array).size() else ""
		var cap: String = " (C)" if str(tac.get("captain", "")) == pid else ""
		(sl[1] as VBoxContainer).add_child(_player_row(role, str(d.get("name", "?")) + cap, ManagerCareer.rating_at(pid, role), d))
	(sl[1] as VBoxContainer).add_child(UIKit.label(UIKit.tr_ui("Banco").to_upper(), "HeaderLabel"))
	for pid2: Variant in lu["bench"]:
		var d2: Dictionary = ManagerCareer.player_detail(c, str(pid2))
		(sl[1] as VBoxContainer).add_child(_player_row(str(d2.get("position", "")), str(d2.get("name", "?")), int(d2.get("overall", 0)), d2))
	# --- ações
	var right: VBoxContainer = UIKit.vbox(10)
	right.custom_minimum_size = Vector2(540, 0)
	h.add_child(right)
	var s2: Array = ManagerUI.section("Adversário", Vector2.ZERO, UITheme.RED)
	right.add_child(s2[0])
	var orow: HBoxContainer = UIKit.hbox(10)
	(s2[1] as VBoxContainer).add_child(orow)
	orow.add_child(ManagerUI.crest(opp, Vector2(48, 56)))
	var ot: VBoxContainer = UIKit.vbox(0)
	ot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	orow.add_child(ot)
	var on: Label = UIKit.label(CompetitionRunner.team_name(opp), "HeaderLabel")
	on.clip_text = true
	on.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ot.add_child(on)
	var my_r: int = roundi(float(GameData.world["teams"][tid].get("rating", 60)))
	var op_r: int = roundi(float(GameData.world["teams"].get(opp, {}).get("rating", 60)))
	ot.add_child(UIKit.label("Força %d × %d (seu time) · %s" % [op_r, my_r, "em casa" if str(fx["home"]) == tid else "fora"], "SmallLabel"))
	var qs: UISettingRow = UISettingRow.selector("", QUICK_NAMES, quick, func(x: Variant) -> void: set_quick(str(x)))
	qs.name = "Quick"
	qs.custom_minimum_size = Vector2(0, 62)
	right.add_child(qs)
	var pres: Array = (c.get("tactic_presets", {}) as Dictionary).keys()
	if not pres.is_empty():
		var popts: Array = [["", "Preset salvo: —"]]
		for pn: Variant in pres:
			popts.append([str(pn), "Preset: " + str(pn)])
		var ps: UISettingRow = UISettingRow.selector("", popts, "", func(x: Variant) -> void:
			if str(x) != "" and toast_result(ManagerCareer.load_preset(c, str(x)), "Preset carregado"):
				_setup_board())
		ps.name = "Preset"
		ps.custom_minimum_size = Vector2(0, 62)
		right.add_child(ps)
	var eh: HBoxContainer = UIKit.hbox(8)
	right.add_child(eh)
	for it: Array in [["Elenco", "team", "squad", "GoSquad"], ["Tática", "field", "tactics", "GoTactics"]]:
		var b: Button = UIKit.button(str(it[0]), "DarkButton", str(it[1]), Vector2(0, 60))
		b.name = str(it[3])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var route: String = str(it[2])
		b.pressed.connect(func() -> void: ManagerScreen.go(route))
		eh.add_child(b)
	var play: Button = UIKit.button("Jogar em 3D", "PrimaryButton", "gamepad", Vector2(0, 68))
	play.name = "Play3D"
	play.pressed.connect(func() -> void: start_match("team"))
	right.add_child(play)
	var hb: HBoxContainer = UIKit.hbox(8)
	right.add_child(hb)
	var watch: Button = UIKit.button("Assistir", "DarkButton", "monitor", Vector2(0, 60))
	watch.name = "Watch"
	watch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	watch.pressed.connect(func() -> void: start_match("spectate"))
	hb.add_child(watch)
	var sim: Button = UIKit.button("Simular", "DarkButton", "play", Vector2(0, 60))
	sim.name = "Simulate"
	sim.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sim.pressed.connect(simulate)
	hb.add_child(sim)


func preferred_focus() -> Control:
	var b: Node = body.find_child("Play3D", true, false)
	return b as Control


func _player_row(slot: String, pname: String, rating: int, d: Dictionary) -> HBoxContainer:
	var row: HBoxContainer = UIKit.hbox(8)
	var ch: PanelContainer = ManagerUI.chip(slot, ManagerUI.group_color(slot))
	ch.custom_minimum_size = Vector2(70, 0)
	row.add_child(ch)
	var nl: Label = UIKit.label(pname, "InkLabel")
	nl.add_theme_color_override("font_color", UITheme.WHITE)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.clip_text = true
	nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(nl)
	var inj: bool = int(d.get("injury_weeks", 0)) > 0
	var info: Label = UIKit.label("%d · cond %d%s" % [rating, int(d.get("fitness", 100)), " · LES" if inj else ""], "SmallLabel")
	info.tooltip_text = "Nota na posição %d · condição %d · moral %d" % [rating, int(d.get("fitness", 100)), int(d.get("morale", 70))]
	if inj or int(d.get("fitness", 100)) < 70:
		info.add_theme_color_override("font_color", UITheme.RED_2)
	row.add_child(info)
	return row


func _setup_board() -> void:
	if board == null:
		return
	var lu: Dictionary = ManagerCareer.lineup(c)
	var tac: Dictionary = ManagerCareer.tactics(c)
	var players: Array = []
	for pid: Variant in lu["xi"]:
		var d: Dictionary = ManagerCareer.player_detail(c, str(pid))
		var parts: PackedStringArray = str(d.get("name", "?")).split(" ")
		players.append({"id": str(pid), "number": int(d.get("number", 0)), "name": parts[parts.size() - 1]})
	board.setup(players, str(lu["formation"]))
	var pos: Array = TacticsData.slot_positions(tac)
	for i: int in mini(board.tokens.size(), pos.size()):
		board.tokens[i]["pos"] = ManagerUI.board_from_xz(pos[i])
	board.queue_redraw()


## Ajuste rápido de postura (não muda formação, então não custa familiaridade).
func set_quick(q: String) -> void:
	quick = q
	if q == "":
		return
	var r: Dictionary = ManagerCareer.set_tactics(c, TacticsData.apply_quick(ManagerCareer.tactics(c), q))
	toast_result(r, "Postura: " + str(QUICK_NAMES.filter(func(a: Array) -> bool: return str(a[0]) == q)[0][1]))


## Abre a partida 3D (mode "team" = joga com o time; "spectate" = assiste). Retorna o MatchConfig montado.
func start_match(mode: String) -> Dictionary:
	if fx.is_empty():
		return {}
	var cfg: Dictionary = ManagerCareer.prepare_match(c, fx, mode)
	if not cfg.is_empty():
		SceneRouter.goto(ManagerCareer.ROUTES["match"])
	return cfg


## Simula o jogo agora, mostra o relatório e volta ao hub.
func simulate() -> Dictionary:
	if fx.is_empty():
		return {}
	last_report = ManagerCareer.simulate_fixture(c, fx)
	if last_report.is_empty():
		UIToast.show_toast(self, "Este jogo já foi disputado.", "aviso")
		return {}
	var v: VBoxContainer = UIKit.vbox(8)
	v.custom_minimum_size = Vector2(760, 0)
	v.add_child(ManagerUI.fixture_line(last_report["info"], true))
	var o: String = {"V": "Vitória!", "E": "Empate.", "D": "Derrota."}.get(str(last_report.get("outcome", "")), "")
	v.add_child(UIKit.label(o, "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var d: UIDialog = UIDialog.custom(self, "Resultado", v, ["Voltar ao hub"])
	d.closed.connect(func(_i: int) -> void: ManagerScreen.go("hub"))
	return last_report
