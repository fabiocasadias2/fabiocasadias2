extends UIScreen
## Vitrine dos componentes de UI (Agente 7) para as Etapas 8 (Carreira) e 9B (Treinador). Abas (LB/RB):
##   Cartões (PlayerCard + RadarChart) · Tabela (SortableTable) · Prancheta (TacticalBoard) · Calendário
##   (CalendarMonth) · Estatísticas (StatsGrid + MatchStatsView) · Diálogos (UIDialog confirm/message, NegotiationDialog,
##   UIToast).
## Payload (capturas/QA): {"tab": 0..5, "open": "negotiation"|"message"|"confirm"|"toasts"}.

const SCENE := "res://scenes/dev/ui_showcase.tscn"
const TABS: Array[String] = ["Cartões", "Tabela", "Prancheta", "Calendário", "Estatísticas", "Diálogos"]

var pages: Array[Control] = []
var table: SortableTable
var board: TacticalBoard
var calendar: CalendarMonth


func _init() -> void:
	ghost_title = "Componentes"


func _build() -> void:
	var v: VBoxContainer = UIKit.vbox(12)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.add_child(v)
	v.add_child(UIKit.vsep(50))
	tabs = UITabs.new()
	v.add_child(tabs)
	tabs.setup(TABS, "top")
	tabs.tab_changed.connect(_show)
	var stack := Control.new()
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(stack)
	for builder: Callable in [_page_cards, _page_table, _page_board, _page_calendar, _page_stats, _page_dialogs]:
		var pg: Control = builder.call()
		stack.add_child(pg)
		pg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pages.append(pg)
	v.add_child(make_bottom_bar())
	var start: int = clampi(int(SceneRouter.payload.get("tab", 0)), 0, TABS.size() - 1)
	tabs.select(start, false)
	_show(start)
	var open: String = str(SceneRouter.payload.get("open", ""))
	if open != "":
		_open_demo.call_deferred(open)


func _show(i: int) -> void:
	for k: int in pages.size():
		pages[k].visible = k == i


static func sample_players() -> Array:
	var names: Array = ["Zezinho", "Leandro Reis", "Tiago M.", "Caio Bento", "Rafa Lopes", "Davi Nunes", "Juninho",
		"Igor Sá", "Mateus P.", "Bruno K.", "Gabriel T."]
	var pos: Array = ["GOL", "LD", "ZAG", "ZAG", "LE", "VOL", "MC", "MC", "PE", "CA", "PD"]
	var out: Array = []
	for i: int in 11:
		out.append({"id": "p%d" % i, "number": [1, 2, 3, 4, 6, 5, 8, 10, 11, 9, 7][i], "name": names[i], "position": pos[i],
			"overall": 60 + (i * 7) % 25, "age": 18 + (i * 3) % 15, "country_id": ["BRA", "ARG", "POR"][i % 3]})
	return out


func _page_cards() -> Control:
	var h: HBoxContainer = UIKit.hbox(24)
	var cards: VBoxContainer = UIKit.vbox(14)
	h.add_child(cards)
	var teams: Array[Dictionary] = GameData.all_teams()
	var tid: String = str(teams[0]["id"]) if not teams.is_empty() else ""
	var row: HBoxContainer = UIKit.hbox(14)
	cards.add_child(row)
	var attrs: Array = [{"CHU": 78, "VEL": 81, "PAS": 66, "DRI": 75, "DEF": 31, "FÍS": 64},
		{"CHU": 41, "VEL": 70, "PAS": 72, "DRI": 63, "DEF": 79, "FÍS": 77}]
	for k: int in 2:
		var c := PlayerCard.new()
		c.name = "Card%d" % k
		row.add_child(c)
		c.setup({"name": ["Zezinho", "Leandro Reis"][k], "position": ["CA", "ZAG"][k], "overall": [74, 69][k],
			"country_id": ["BRA", "ARG"][k], "age": [19, 24][k], "attrs": attrs[k], "team_id": tid})
		c.pressed.connect(func() -> void: UIToast.show_toast(self, "Cartão %d tocado" % (k + 1), "info"))
	var info: Label = UIKit.label("PlayerCard: OVR, posição, bandeira, idade e atributos. RadarChart: atributos com " +
		"comparação (contorno dourado = potencial).", "SmallLabel")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(620, 0)
	cards.add_child(info)
	var rp := PanelContainer.new()
	rp.theme_type_variation = "CardPanel"
	h.add_child(rp)
	var rc := RadarChart.new()
	rc.custom_minimum_size = Vector2(400, 380)
	rc.set_values(["CHU", "VEL", "PAS", "DRI", "DEF", "FÍS"], [78, 81, 66, 75, 31, 64], [85, 86, 74, 82, 40, 72])
	rp.add_child(rc)
	return h


func _page_table() -> Control:
	table = SortableTable.new()
	table.name = "Table"
	var rows: Array = []
	var teams: Array[Dictionary] = GameData.all_teams()
	for i: int in mini(teams.size(), 16):
		var t: Dictionary = teams[i]
		var w: int = (i * 7) % 13
		var d: int = (i * 3) % 6
		var l: int = 19 - w - d
		rows.append({"pos": 0, "name": str(t["name"]), "team_id": str(t["id"]), "j": 19, "v": w, "e": d, "d": l,
			"sg": w * 2 - l, "pts": w * 3 + d, "highlight": i == 0})
	table.setup([{"key": "pos", "title": "#", "width": 56, "numeric": true},
		{"key": "name", "title": "Time", "expand": true, "crest": true},
		{"key": "j", "title": "J", "width": 64, "numeric": true}, {"key": "v", "title": "V", "width": 64, "numeric": true},
		{"key": "e", "title": "E", "width": 64, "numeric": true}, {"key": "d", "title": "D", "width": 64, "numeric": true},
		{"key": "sg", "title": "SG", "width": 72, "numeric": true}, {"key": "pts", "title": "Pts", "width": 80, "numeric": true}], rows)
	table.sort_by("pts", false)
	var vals: Array = table.column_values("name")
	for k: int in table.order.size():
		table.rows[table.order[k]]["pos"] = k + 1
	table.sort_by("pts", false)
	vals.clear()
	table.row_activated.connect(func(_i: int, r: Dictionary) -> void: UIToast.show_toast(self, str(r["name"]), "info"))
	return table


func _page_board() -> Control:
	var h: HBoxContainer = UIKit.hbox(20)
	board = TacticalBoard.new()
	board.name = "Board"
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.setup(sample_players(), "4-3-3")
	h.add_child(board)
	var side: VBoxContainer = UIKit.vbox(10)
	side.custom_minimum_size = Vector2(360, 0)
	h.add_child(side)
	side.add_child(UIKit.label("Formação", "HeaderLabel"))
	for f: String in TacticalBoard.FORMATIONS.keys():
		var b: Button = UIKit.button(f, "Button", "field", Vector2(340, 60))
		b.name = "F_" + f
		b.pressed.connect(func() -> void: board.apply_formation(f))
		side.add_child(b)
	var tip: Label = UIKit.label("Arraste as fichas. Controle: foco na prancheta, LB/RB escolhem, direcional move.", "SmallLabel")
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	side.add_child(tip)
	return h


func _page_calendar() -> Control:
	calendar = CalendarMonth.new()
	calendar.name = "Calendar"
	var teams: Array[Dictionary] = GameData.all_teams()
	var t := func(i: int) -> String: return str(teams[i % teams.size()]["id"]) if not teams.is_empty() else ""
	calendar.today = "2027-06-10"
	calendar.set_events({"2027-06-02": {"kind": "jogo", "team_id": t.call(1), "result": "2-0"},
		"2027-06-09": {"kind": "jogo", "team_id": t.call(2)}, "2027-06-10": {"kind": "transferencia"},
		"2027-06-17": {"kind": "jogo", "team_id": t.call(3)}, "2027-06-24": {"kind": "jogo", "team_id": t.call(4)},
		"2027-06-05": {"kind": "treino"}, "2027-06-12": {"kind": "treino"}})
	calendar.set_month(2027, 6)
	calendar.day_selected.connect(func(ds: String, _e: Dictionary) -> void: UIToast.show_toast(self, ds, "info"))
	return calendar


func _page_stats() -> Control:
	var h: HBoxContainer = UIKit.hbox(20)
	var g := StatsGrid.new()
	g.name = "StatsGrid"
	g.setup([["Nota média", 7.9], ["Vitórias", 8], ["Empates", 0], ["Derrotas", 0], ["Jogos", 8], ["Titular", 5], ["Gols", 13],
		["Assistências", 7]], 4, [["ball", "Chuteira de ouro", 0], ["star", "Melhor assistente", 0]])
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(g)
	return h


func _page_dialogs() -> Control:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 20)
	g.add_theme_constant_override("v_separation", 16)
	for it: Array in [["Proposta (negociação)", "negotiation", "handshake"], ["Mensagem do técnico", "message", "whistle"],
			["Confirmação", "confirm", "check"], ["Notificações (toasts)", "toasts", "message"]]:
		var b: Button = UIKit.button(str(it[0]), "Button", str(it[2]), Vector2(460, 72))
		b.name = "Open_" + str(it[1])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(_open_demo.bind(str(it[1])))
		g.add_child(b)
	return g


func _open_demo(what: String) -> void:
	var teams: Array[Dictionary] = GameData.all_teams()
	match what:
		"negotiation":
			var d: UIDialog = NegotiationDialog.open(self, {"team_id": str(teams[2]["id"]) if teams.size() > 2 else "",
				"kind": "transferencia", "value": 1250000, "wage": 18000, "years": 3, "league_label": "BRA-A"})
			d.closed.connect(func(i: int) -> void:
				UIToast.show_toast(self, ["Proposta aceita", "Contraproposta enviada", "Proposta recusada"][clampi(i, 0, 2)],
					"ok" if i == 0 else "info"))
		"message":
			UIDialog.message(self, "Técnico", "Gostei da sua atuação no último jogo. Quer começar como titular no domingo?",
				["Estou pronto, professor!", "Prefiro entrar no segundo tempo.", "Preciso descansar."], "whistle")
		"confirm":
			UIDialog.confirm(self, "Recusar proposta", "Tem certeza? O clube pode não voltar a procurar você.", "Recusar", "Cancelar")
		"toasts":
			UIToast.show_toast(self, "Contrato renovado até 2030", "ok")
			UIToast.show_toast(self, "Cartão amarelo: Zezinho", "cartao")
			UIToast.show_toast(self, "Lesão leve: 1 semana fora", "aviso")
