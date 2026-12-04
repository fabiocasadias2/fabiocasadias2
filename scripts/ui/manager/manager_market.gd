extends ManagerScreen
## MERCADO (estilo tela_5): faixa com janela aberta/fechada, orçamento de transferências e folha salarial; abas
##   Buscar        filtros (setor, idade, OVR, valor, livres, quem quer sair) + tabela ordenável → cartão do jogador
##                 com "Comprar", "Empréstimo (com opção de compra)", "Contratar livre" e "Observar";
##   Observação    lista de observação (ManagerCareer.shortlist);
##   Propostas     cartões das negociações (tela_5): recebidas da IA (aceitar / recusar / contrapropor) e as do técnico
##                 em contraproposta (aceitar / melhorar / desistir), além do histórico recente;
##   Meu elenco    renovações (contratos acabando), insatisfeitos/pedidos de saída e emprestados com opção de compra.
## Propostas e contrapropostas usam o NegotiationDialog do Agente 7. Toda ação passa pela fachada (`make_offer`,
## `respond_offer`, `accept_counter`, `improve_offer`, `renew_player`, `exercise_option`), que valida janela, orçamento,
## folha e elenco de forma atômica. Payload: {"tab": i}.

const GROUPS: Array = [["", "Todos os setores"], ["GK", "Goleiros"], ["DEF", "Defensores"], ["MID", "Meio-campistas"], ["ATT", "Atacantes"]]
const AGES: Array = [[99, "Qualquer idade"], [21, "Até 21"], [25, "Até 25 anos"], [29, "Até 29 anos"], [32, "Até 32 anos"]]
const OVRS: Array = [[0, "Qualquer OVR"], [60, "OVR 60+"], [65, "OVR 65+"], [70, "OVR 70+"], [75, "OVR 75+"], [80, "OVR 80+"]]
const SOURCES: Array = [["all", "Todos os clubes"], ["free", "Só livres"], ["listed", "Querem sair"], ["budget", "Cabem no orçamento"]]

var tab_index: int = 0
var page: VBoxContainer
var filters: Dictionary = {"group": "", "max_age": 99, "min_overall": 0, "source": "all"}
var table: SortableTable
var last_result: Dictionary = {}


func _init() -> void:
	ghost_title = "Mercado"


func _build_manager() -> void:
	if SceneRouter.payload.has("tab") and not has_meta("tab_set"):
		set_meta("tab_set", true)
		tab_index = int(SceneRouter.payload["tab"])
	var v: VBoxContainer = frame("Mercado")
	v.add_child(_money_strip())
	tabs = UITabs.new()
	tabs.name = "Tabs"
	var n_open: int = 0
	for d: Variant in ManagerCareer.deals(c, false):
		n_open += 1
	tabs.setup(["Buscar", "Observação", "Propostas (%d)" % n_open, "Meu elenco"])
	tabs.tab_changed.connect(func(i: int) -> void:
		tab_index = i
		_fill())
	v.add_child(tabs)
	page = UIKit.vbox(8)
	page.name = "Page"
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(page)
	tabs.select(clampi(tab_index, 0, 3), false)
	_fill()


func preferred_focus() -> Control:
	return tabs.buttons[tab_index] if tabs != null else null


func _money_strip() -> PanelContainer:
	var fin: Dictionary = ManagerCareer.finance(c)
	var p := PanelContainer.new()
	p.name = "MoneyStrip"
	p.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY_2, 0.92), 4, Color(UITheme.GOLD, 0.5), 2, Vector4(14, 6, 14, 6)))
	var h: HBoxContainer = UIKit.hbox(18)
	p.add_child(h)
	var open: bool = ManagerCareer.window_open()
	h.add_child(ManagerUI.chip("JANELA ABERTA" if open else "JANELA FECHADA · abre em %d sem." % ManagerCareer.weeks_to_window(),
		UITheme.GREEN.darkened(0.25) if open else UITheme.RED.darkened(0.2)))
	h.add_child(UIKit.label("Orçamento: %s" % ManagerUI.money(fin.get("transfer_budget", 0)), "HeaderLabel"))
	var bill: int = int(fin.get("wage_bill", 0))
	var lim: int = int(fin.get("wage_budget", 0))
	var wl: Label = UIKit.label("Folha: %s / %s por sem." % [ManagerUI.money(bill), ManagerUI.money(lim)], "HeaderLabel")
	if bill > lim:
		wl.add_theme_color_override("font_color", UITheme.RED_2)
	h.add_child(wl)
	if not open:
		var hint: Label = UIKit.label("Livres podem ser contratados fora da janela", "SmallLabel", HORIZONTAL_ALIGNMENT_RIGHT)
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint.clip_text = true
		hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		h.add_child(hint)
	return p


func _clear() -> void:
	for ch: Node in page.get_children():
		page.remove_child(ch)
		ch.queue_free()
	table = null


func _fill() -> void:
	_clear()
	match tab_index:
		0:
			_tab_search()
		1:
			_tab_shortlist()
		2:
			_tab_deals()
		3:
			_tab_mine()


# ------------------------------------------------------------------ busca

func _tab_search() -> void:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	page.add_child(g)
	for spec: Array in [["Setor", GROUPS, "group"], ["Idade", AGES, "max_age"], ["Nível", OVRS, "min_overall"], ["Origem", SOURCES, "source"]]:
		var key: String = str(spec[2])
		var r: UISettingRow = UISettingRow.selector(str(spec[0]), spec[1], filters[key], func(x: Variant) -> void:
			filters[key] = x
			_search_results())
		r.name = "Filter_" + key
		r.custom_minimum_size = Vector2(0, 56)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.title_label.custom_minimum_size = Vector2(0, 0)
		r.title_label.size_flags_horizontal = Control.SIZE_FILL
		g.add_child(r)
	table = SortableTable.new()
	table.name = "Results"
	table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table.row_activated.connect(func(_i: int, r: Dictionary) -> void: open_target(str(r["id"])))
	page.add_child(table)
	_search_results()


func search_filters() -> Dictionary:
	var f: Dictionary = {"limit": 60, "group": str(filters["group"]), "max_age": int(filters["max_age"]),
		"min_overall": int(filters["min_overall"])}
	match str(filters["source"]):
		"free":
			f["free_only"] = true
		"listed":
			f["listed_only"] = true
		"budget":
			f["max_value"] = int(ManagerCareer.finance(c).get("transfer_budget", 0))
	return f


func _search_results() -> void:
	if table == null:
		return
	var rows: Array = []
	for r: Variant in ManagerCareer.market_search(c, search_filters()):
		var d: Dictionary = (r as Dictionary).duplicate()
		d["price"] = ManagerUI.money(d["asking"]) if str(d["team_id"]) != "" else "Livre"
		d["wage_txt"] = ManagerUI.money(d["wage_demand"])
		d["flag"] = ("★ " if ManagerCareer.is_shortlisted(c, str(d["id"])) else "") + str(d["name"]) + (" !" if bool(d["transfer_request"]) else "")
		rows.append(d)
	_table(rows)


func _table(rows: Array) -> void:
	table.setup([{"key": "flag", "title": "Jogador", "expand": true, "width": 200},
		{"key": "position", "title": "Pos", "width": 70}, {"key": "age", "title": "Id", "width": 58, "numeric": true},
		{"key": "overall", "title": "OVR", "width": 72, "numeric": true}, {"key": "potential", "title": "Pot", "width": 70, "numeric": true},
		{"key": "team_name", "title": "Clube", "width": 240, "crest": true},
		{"key": "price", "title": "Valor", "width": 140},
		{"key": "wage_txt", "title": "Salário", "width": 130}], rows)
	table.sort_by("overall", false)


## Cartão de um jogador de outro clube (ou livre) com as ações de mercado.
func open_target(pid: String) -> void:
	var d: Dictionary = ManagerCareer.player_detail(c, pid)
	if d.is_empty():
		return
	if bool(d["mine"]):
		show_player(pid)
		return
	var acts: Array = []
	if str(d["team_id"]) == "":
		acts.append(["Contratar (livre)", func() -> void: offer_dialog(pid, "livre")])
	else:
		acts.append(["Comprar", func() -> void: offer_dialog(pid, "compra")])
		acts.append(["Empréstimo", func() -> void: offer_dialog(pid, "emprestimo")])
	var on_list: bool = ManagerCareer.is_shortlisted(c, pid)
	acts.append(["Tirar da observação" if on_list else "Observar", func() -> void:
		var now: bool = ManagerCareer.shortlist_toggle(c, pid)
		UIToast.show_toast(self, "Na lista de observação." if now else "Removido da observação.", "info")
		_fill()])
	show_player(pid, acts)


## Diálogo de proposta (NegotiationDialog com valor, opção de compra, salário e anos).
func offer_dialog(pid: String, kind: String, start: Dictionary = {}) -> UIDialog:
	var d: Dictionary = ManagerCareer.player_detail(c, pid)
	var ask: int = ManagerCareer.asking_price(c, pid)
	var dem: int = ManagerCareer.wage_demand(c, pid)
	var o: Dictionary = {"team_id": str(d["team_id"]) if str(d["team_id"]) != "" else ManagerCareer.club_id(c),
		"kind": "emprestimo" if kind == "emprestimo" else "transferencia", "value": ask if kind == "compra" else (0 if kind == "livre" else int(d["wage"])),
		"wage": int(start.get("wage", dem)), "years": int(start.get("years", 3)), "wage_unit": "semana",
		"title": "%s · %s" % [str(d["name"]), {"compra": "Compra", "emprestimo": "Empréstimo", "livre": "Livre"}[kind]],
		"league_label": "Pedida %s · salário pedido %s/sem" % [ManagerUI.money(ask), ManagerUI.money(dem)] if kind != "livre" else
			"Jogador livre · salário pedido %s/sem" % ManagerUI.money(dem),
		"buttons": ["Enviar proposta", "Cancelar"]}
	if kind == "compra":
		o["fee"] = int(start.get("fee", ask))
	if kind == "emprestimo":
		o["option_fee"] = int(start.get("option_fee", ask))
		o["no_wage"] = true
		o["no_years"] = true
	var dlg: UIDialog = NegotiationDialog.open(self, o)
	dlg.closed.connect(func(i: int) -> void:
		if i != 0:
			return
		var of: Dictionary = dlg.get_meta("offer")
		submit_offer(pid, int(of.get("fee", 0)), int(of.get("wage", dem)), int(of.get("years", 3)), kind,
			int(of.get("option_fee", 0))))
	return dlg


## Envia a proposta pela fachada e trata o retorno (concluída / contraproposta / recusada). Retorna o resultado.
func submit_offer(pid: String, fee: int, wage: int, years: int, kind: String, option_fee: int = 0) -> Dictionary:
	var r: Dictionary = ManagerCareer.make_offer(c, pid, fee, wage, years, kind, TransferMarket.LOAN_WEEKS_DEFAULT, option_fee)
	last_result = r
	_after_deal(r, "Contratação concluída! %s chega ao clube." % str(ManagerCareer.player_detail(c, pid).get("name", "")))
	return r


func _after_deal(r: Dictionary, ok_text: String) -> void:
	toast_result(r, ok_text)
	if str(r.get("status", "")) == "contraproposta" and not (r.get("deal", {}) as Dictionary).is_empty():
		var deal: Dictionary = r["deal"]
		(func() -> void: counter_dialog(str(deal["id"]))).call_deferred()
	rebuild()


## Contraproposta pendente de uma negociação do técnico: aceitar / melhorar / desistir.
func counter_dialog(deal_id: String) -> void:
	var deal: Dictionary = {}
	for d: Variant in ManagerCareer.deals(c, false):
		if str((d as Dictionary)["id"]) == deal_id:
			deal = d
	if deal.is_empty():
		return
	var ct: Dictionary = deal.get("counter", {})
	var lines: Array = [str(deal.get("note", ""))]
	if ct.has("fee"):
		lines.append("Valor pedido: %s (você ofereceu %s)" % [ManagerUI.money(ct["fee"]), ManagerUI.money(deal["fee"])])
	if ct.has("wage"):
		lines.append("Salário pedido: %s/sem (você ofereceu %s)" % [ManagerUI.money(ct["wage"]), ManagerUI.money(deal["wage"])])
	if ct.has("option_fee"):
		lines.append("Opção de compra mínima: %s" % ManagerUI.money(ct["option_fee"]))
	var dlg: UIDialog = UIDialog.message(self, "Contraproposta · %s" % str(deal["player_name"]), "\n".join(lines),
		["Aceitar contraproposta", "Melhorar proposta", "Desistir"], "swap")
	dlg.closed.connect(func(i: int) -> void:
		match i:
			0:
				var r: Dictionary = ManagerCareer.accept_counter(c, deal_id)
				last_result = r
				_after_deal(r, "Negócio fechado!")
			1:
				_improve(deal)
			2:
				ManagerCareer.cancel_deal(c, deal_id)
				UIToast.show_toast(self, "Negociação encerrada.", "info")
				rebuild()
	)


func _improve(deal: Dictionary) -> void:
	var ct: Dictionary = deal.get("counter", {})
	var o: Dictionary = {"team_id": str(deal["from"]) if str(deal["from"]) != "" else ManagerCareer.club_id(c),
		"kind": "transferencia", "value": int(ct.get("fee", deal["fee"])), "wage": int(ct.get("wage", deal["wage"])),
		"years": int(ct.get("years", deal["years"])), "wage_unit": "semana", "title": "Melhorar: %s" % str(deal["player_name"]),
		"buttons": ["Enviar", "Cancelar"]}
	if str(deal["kind"]) == "compra":
		o["fee"] = int(ct.get("fee", deal["fee"]))
	var dlg: UIDialog = NegotiationDialog.open(self, o)
	dlg.closed.connect(func(i: int) -> void:
		if i != 0:
			return
		var of: Dictionary = dlg.get_meta("offer")
		var r: Dictionary = ManagerCareer.improve_offer(c, str(deal["id"]), int(of.get("fee", 0)), int(of["wage"]), int(of["years"]))
		last_result = r
		_after_deal(r, "Negócio fechado!"))


# ------------------------------------------------------------------ observação

func _tab_shortlist() -> void:
	var rows: Array = []
	for r: Variant in ManagerCareer.shortlist(c):
		var d: Dictionary = (r as Dictionary).duplicate()
		d["price"] = ManagerUI.money(d["asking"]) if str(d["team_id"]) != "" else "Livre"
		d["wage_txt"] = ManagerUI.money(d["wage_demand"])
		d["flag"] = str(d["name"])
		rows.append(d)
	if rows.is_empty():
		page.add_child(ManagerUI.para("Lista de observação vazia. Na busca, abra um jogador e toque em \"Observar\".", "HeaderLabel"))
		return
	table = SortableTable.new()
	table.name = "Shortlist"
	table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table.row_activated.connect(func(_i: int, r: Dictionary) -> void: open_target(str(r["id"])))
	page.add_child(table)
	_table(rows)


# ------------------------------------------------------------------ propostas (cartões tela_5)

func _tab_deals() -> void:
	var all: Array = ManagerCareer.deals(c, true, 16)
	if all.is_empty():
		page.add_child(ManagerUI.para("Nenhuma negociação ainda. Propostas de outros clubes pelos seus jogadores aparecem aqui.", "HeaderLabel"))
		return
	var sl: Array = ManagerUI.scroll_list(10)
	page.add_child(sl[0])
	var grid := GridContainer.new()
	grid.name = "DealCards"
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(sl[1] as VBoxContainer).add_child(grid)
	for d: Variant in all:
		grid.add_child(_deal_card(d as Dictionary))


func _deal_card(d: Dictionary) -> Control:
	var open: bool = str(d["status"]) in ["aberta", "contraproposta"]
	var incoming: bool = str(d["initiator"]) == "ai"
	var v: VBoxContainer = UIKit.vbox(6)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var other: String = str(d["to"]) if incoming else str(d["from"])
	var kind_map: Dictionary = {"compra": "transferencia", "venda": "transferencia", "emprestimo": "emprestimo", "livre": "transferencia"}
	var card: PanelContainer = NegotiationDialog.offer_card({"team_id": other if other != "" else ManagerCareer.club_id(c),
		"kind": kind_map.get(str(d["kind"]), "transferencia"), "value": int(d["fee"]) if int(d["fee"]) > 0 else int(d["wage"]),
		"league_label": "%s · %s" % ["RECEBIDA" if incoming else "ENVIADA", str(d["player_name"])]})
	card.custom_minimum_size = Vector2(0, 0)
	if not open:
		card.modulate = Color(1, 1, 1, 0.55)
	v.add_child(card)
	var st: String = {"aberta": "Aguardando você" if incoming else "Em análise", "contraproposta": "Contraproposta",
		"concluida": "Concluída", "recusada": "Recusada", "expirada": "Expirada", "cancelada": "Cancelada"}.get(str(d["status"]), str(d["status"]))
	var info: Label = ManagerUI.para("%s · %s (%s, OVR %d)%s" % [st, str(d["player_name"]), str(d["position"]), int(d["overall"]),
		(" · " + str(d["note"])) if str(d.get("note", "")) != "" else ""])
	v.add_child(info)
	if open:
		var h: HBoxContainer = UIKit.hbox(6)
		v.add_child(h)
		var id: String = str(d["id"])
		if incoming:
			_mini_button(h, "Aceitar", "PrimaryButton", func() -> void: respond(id, "accept"), "Accept_" + id)
			_mini_button(h, "Contrapropor", "DarkButton", func() -> void: _counter_incoming(d), "Counter_" + id)
			_mini_button(h, "Recusar", "DarkButton", func() -> void: respond(id, "reject"), "Reject_" + id)
		elif str(d["status"]) == "contraproposta":
			_mini_button(h, "Responder", "PrimaryButton", func() -> void: counter_dialog(id), "Answer_" + id)
	return v


func _mini_button(h: HBoxContainer, text: String, variation: String, cb: Callable, node_name: String) -> void:
	var b: Button = UIKit.button(text, variation, "", Vector2(0, 58))
	b.name = node_name
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(cb)
	h.add_child(b)


## Resposta a uma proposta recebida da IA.
func respond(deal_id: String, action: String, fee: int = 0) -> Dictionary:
	var r: Dictionary = ManagerCareer.respond_offer(c, deal_id, action, fee)
	last_result = r
	var txt: String = "Venda concluída!" if action != "reject" else "Proposta recusada."
	if action == "reject" and str(r.get("status", "")) == "recusada":
		UIToast.show_toast(self, txt, "info")
		rebuild()
	else:
		_after_deal(r, txt)
	return r


func _counter_incoming(d: Dictionary) -> void:
	var o: Dictionary = {"team_id": str(d["to"]), "kind": "transferencia", "value": int(d["fee"]), "fee": int(round(float(d["fee"]) * 1.2)),
		"no_wage": true, "no_years": true, "title": "Contraproposta: %s" % str(d["player_name"]), "buttons": ["Enviar", "Cancelar"]}
	var dlg: UIDialog = NegotiationDialog.open(self, o)
	dlg.closed.connect(func(i: int) -> void:
		if i == 0:
			respond(str(d["id"]), "counter", int((dlg.get_meta("offer") as Dictionary)["fee"])))


# ------------------------------------------------------------------ meu elenco: renovações, insatisfeitos, opções

func _tab_mine() -> void:
	var y: int = CompetitionRunner.current_year(GameData.world)
	var h: HBoxContainer = UIKit.hbox(12)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(h)
	var s1: Array = ManagerUI.section("Renovações", Vector2.ZERO, UITheme.GOLD)
	(s1[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s1[0])
	var s2: Array = ManagerUI.section("Insatisfeitos e emprestados", Vector2.ZERO, UITheme.RED)
	(s2[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s2[0])
	var l1: Array = ManagerUI.scroll_list(4)
	(s1[1] as VBoxContainer).add_child(l1[0])
	var l2: Array = ManagerUI.scroll_list(4)
	(s2[1] as VBoxContainer).add_child(l2[0])
	var squad: Array = ManagerCareer.squad(c)
	squad.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["contract_until"]) < int(b["contract_until"]))
	var n1: int = 0
	for r: Variant in squad:
		var d: Dictionary = r
		if int(d["contract_until"]) > y + 1 or str(d["loan_from"]) != "":
			continue
		var b: Button = ManagerUI.row_button("%s (%s, OVR %d)" % [str(d["name"]), str(d["position"]), int(d["overall"])],
			"até %d · %s/sem" % [int(d["contract_until"]), ManagerUI.money(d["wage"])], "edit", 54)
		var pid: String = str(d["id"])
		b.pressed.connect(func() -> void: _renew(pid))
		(l1[1] as VBoxContainer).add_child(b)
		n1 += 1
	if n1 == 0:
		(l1[1] as VBoxContainer).add_child(ManagerUI.para("Nenhum contrato acabando."))
	var n2: int = 0
	for r2: Variant in squad:
		var d2: Dictionary = r2
		var why: String = ""
		if bool(d2["transfer_request"]):
			why = "pediu para sair"
		elif bool(d2["unhappy"]):
			why = "insatisfeito (moral %d)" % int(d2["morale"])
		elif str(d2["loan_from"]) != "":
			why = "emprestado pelo %s" % CompetitionRunner.team_name(str(d2["loan_from"]))
		if why == "":
			continue
		var b2: Button = ManagerUI.row_button("%s (%s)" % [str(d2["name"]), str(d2["position"])], why, "info", 54)
		var pid2: String = str(d2["id"])
		b2.pressed.connect(func() -> void: _mine_actions(pid2))
		(l2[1] as VBoxContainer).add_child(b2)
		n2 += 1
	if n2 == 0:
		(l2[1] as VBoxContainer).add_child(ManagerUI.para("Elenco satisfeito."))


func _renew(pid: String) -> void:
	# mesma negociação do elenco (NegotiationDialog com salário/anos)
	var dem: int = ManagerCareer.wage_demand(c, pid)
	var d: Dictionary = ManagerCareer.player_detail(c, pid)
	var dlg: UIDialog = NegotiationDialog.open(self, {"team_id": ManagerCareer.club_id(c), "kind": "renovacao", "value": dem,
		"wage": dem, "years": 3, "wage_unit": "semana", "title": "Renovar: %s" % d.get("name", ""),
		"league_label": "Pedida: %s/sem" % ManagerUI.money(dem), "buttons": ["Propor", "Cancelar"]})
	dlg.closed.connect(func(i: int) -> void:
		if i == 0:
			var o: Dictionary = dlg.get_meta("offer")
			var r: Dictionary = ManagerCareer.renew_player(c, pid, int(o["wage"]), int(o["years"]))
			last_result = r
			toast_result(r, "Contrato renovado!")
			rebuild())


func _mine_actions(pid: String) -> void:
	var d: Dictionary = ManagerCareer.player_detail(c, pid)
	var acts: Array = []
	var loan: Dictionary = d.get("loan", {})
	if not loan.is_empty() and int(loan.get("option_fee", 0)) > 0:
		acts.append(["Exercer opção (%s)" % ManagerUI.money(loan["option_fee"]), func() -> void:
			var r: Dictionary = ManagerCareer.exercise_option(c, pid)
			toast_result(r, "Opção exercida: compra definitiva.")
			rebuild()])
	if loan.is_empty():
		acts.append(["Renovar", func() -> void: _renew(pid)])
	show_player(pid, acts)
