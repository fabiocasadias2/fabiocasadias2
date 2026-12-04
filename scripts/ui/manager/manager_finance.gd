extends ManagerScreen
## FINANÇAS: StatsGrid (saldo, orçamento de transferências, folha × limite, receitas, despesas e resultado da
## temporada), gráficos simples (evolução do caixa pelo extrato e receitas × despesas por tipo) e o EXTRATO ordenável.
## Fonte: `ManagerCareer.finance(c)` (ClubFinance.summary — invariante saldo = inicial + carry + Σ extrato).

var chart_mode: int = 0


func _init() -> void:
	ghost_title = "Finanças"


func _build_manager() -> void:
	var f: Dictionary = ManagerCareer.finance(c, 120)
	var v: VBoxContainer = frame("Finanças")
	var g := StatsGrid.new()
	g.name = "Stats"
	g.setup([["Saldo", ManagerUI.money(f["balance"])], ["Transferências", ManagerUI.money(f["transfer_budget"])],
		["Folha / limite (sem.)", "%s / %s" % [ManagerUI.money(f["wage_bill"]), ManagerUI.money(f["wage_budget"])]],
		["Resultado da temporada", ManagerUI.money(f["season_result"])]], 4)
	v.add_child(g)
	var h: HBoxContainer = UIKit.hbox(12)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	var s1: Array = ManagerUI.section("Gráficos", Vector2.ZERO, UITheme.GREEN)
	(s1[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s1[0])
	tabs = UITabs.new()
	tabs.name = "ChartTabs"
	tabs.setup(["Caixa", "Receitas × despesas"])
	(s1[1] as VBoxContainer).add_child(UIKit.label("Receitas %s · despesas %s · receita anual base %s" % [ManagerUI.money(f["season_income"]),
		ManagerUI.money(f["season_expense"]), ManagerUI.money(f["revenue_base"])], "SmallLabel"))
	(s1[1] as VBoxContainer).add_child(tabs)
	var chart := FinanceChart.new()
	chart.name = "Chart"
	chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	chart.custom_minimum_size = Vector2(380, 200)
	chart.setup(f, chart_mode)
	(s1[1] as VBoxContainer).add_child(chart)
	tabs.select(chart_mode, false)
	tabs.tab_changed.connect(func(i: int) -> void:
		chart_mode = i
		chart.setup(f, i))
	var s2: Array = ManagerUI.section("Extrato", Vector2.ZERO, UITheme.GOLD)
	(s2[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s2[0])
	var rows: Array = []
	var led: Array = f.get("ledger", [])
	for i: int in range(led.size() - 1, -1, -1):
		var e: Dictionary = led[i]
		rows.append({"week": int(e.get("week", 0)), "text": str(e.get("text", "")), "amount": int(e.get("amount", 0)),
			"amount_txt": ManagerUI.money(e.get("amount", 0)), "kind": str(ClubFinance.KIND_NAMES.get(str(e.get("kind", "")), e.get("kind", "")))})
	var t := SortableTable.new()
	t.name = "Ledger"
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t.setup([{"key": "week", "title": "Sem", "width": 70, "numeric": true}, {"key": "text", "title": "Lançamento", "expand": true, "width": 160},
		{"key": "amount", "title": "Valor", "width": 140, "numeric": true}], rows)
	(s2[1] as VBoxContainer).add_child(t)
	# a coluna de valor mostra o número cru; troca por texto em moeda (a ordenação continua pelo número)
	t.sorted.connect(func(_k: String, _a: bool) -> void: _money_cells(t, rows))
	_money_cells(t, rows)


func preferred_focus() -> Control:
	return tabs.buttons[chart_mode] if tabs != null else null


func _money_cells(t: SortableTable, rows: Array) -> void:
	for i: int in t.row_buttons.size():
		var r: Dictionary = rows[t.order[i]]
		var hb: Node = t.row_buttons[i].get_child(0)
		var cell: Node = hb.get_child(hb.get_child_count() - 1)
		for ch: Node in cell.get_children():
			if ch is Label:
				(ch as Label).text = str(r["amount_txt"])
				(ch as Label).add_theme_color_override("font_color", Color("#0f8a3c") if int(r["amount"]) >= 0 else Color("#b3261e"))


## Gráfico simples desenhado (sem custo por quadro): modo 0 = caixa acumulado pelo extrato; 1 = barras por tipo.
class FinanceChart extends Control:
	var mode: int = 0
	var points: Array = []
	var bars: Array = []    # [rótulo, valor, cor]

	func setup(f: Dictionary, p_mode: int) -> void:
		mode = p_mode
		points.clear()
		bars.clear()
		var led: Array = f.get("ledger", [])
		var bal: float = float(f.get("balance", 0))
		var tot: float = 0.0
		for e: Variant in led:
			tot += float((e as Dictionary).get("amount", 0))
		var run: float = bal - tot
		points.append(run)
		for e2: Variant in led:
			run += float((e2 as Dictionary).get("amount", 0))
			points.append(run)
		var season: Dictionary = f.get("season", {})
		for k: Variant in season.get("income", {}):
			if int(season["income"][k]) != 0:
				bars.append([str(ClubFinance.KIND_NAMES.get(str(k), k)), float(season["income"][k]), UITheme.GREEN])
		for k2: Variant in season.get("expense", {}):
			if int(season["expense"][k2]) != 0:
				bars.append([str(ClubFinance.KIND_NAMES.get(str(k2), k2)), -absf(float(season["expense"][k2])), UITheme.RED_2])
		queue_redraw()

	func _draw() -> void:
		var font: Font = UITheme.font_bold()
		var r := Rect2(Vector2(8, 8), size - Vector2(16, 16))
		draw_rect(r, Color(1, 1, 1, 0.04))
		if mode == 0:
			if points.size() < 2:
				draw_string(font, r.position + Vector2(10, 30), "Sem lançamentos ainda", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UITheme.MUTED)
				return
			var lo: float = points.min()
			var hi: float = points.max()
			if hi - lo < 1.0:
				hi = lo + 1.0
			var pl := PackedVector2Array()
			for i: int in points.size():
				var x: float = r.position.x + r.size.x * float(i) / float(points.size() - 1)
				var y: float = r.end.y - 24.0 - (r.size.y - 48.0) * (float(points[i]) - lo) / (hi - lo)
				pl.append(Vector2(x, y))
			if lo < 0.0 and hi > 0.0:
				var y0: float = r.end.y - 24.0 - (r.size.y - 48.0) * (0.0 - lo) / (hi - lo)
				draw_line(Vector2(r.position.x, y0), Vector2(r.end.x, y0), Color(1, 1, 1, 0.3), 1.0)
			draw_polyline(pl, UITheme.GOLD, 3.0, true)
			draw_string(font, r.position + Vector2(8, 22), Ratings.format_money(int(hi)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UITheme.MUTED)
			draw_string(font, Vector2(r.position.x + 8, r.end.y - 4), Ratings.format_money(int(lo)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UITheme.MUTED)
			return
		if bars.is_empty():
			draw_string(font, r.position + Vector2(10, 30), "Sem movimentos na temporada", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, UITheme.MUTED)
			return
		var mx: float = 1.0
		for b: Array in bars:
			mx = maxf(mx, absf(float(b[1])))
		var bh: float = minf(34.0, r.size.y / float(bars.size()) - 6.0)
		var lw: float = 200.0
		for i2: int in bars.size():
			var b2: Array = bars[i2]
			var y2: float = r.position.y + 6.0 + float(i2) * (bh + 6.0)
			draw_string(font, Vector2(r.position.x + 6, y2 + bh * 0.7), str(b2[0]), HORIZONTAL_ALIGNMENT_LEFT, lw - 10, 15, UITheme.WHITE)
			var w: float = (r.size.x - lw - 120.0) * absf(float(b2[1])) / mx
			draw_rect(Rect2(Vector2(r.position.x + lw, y2), Vector2(maxf(w, 2.0), bh)), b2[2])
			draw_string(font, Vector2(r.position.x + lw + w + 8, y2 + bh * 0.7), Ratings.format_money(int(b2[1])),
				HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UITheme.WHITE)
