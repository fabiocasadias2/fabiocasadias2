class_name SortableTable
extends VBoxContainer
## Tabela rolável e ordenável (classificação, elenco, mercado, artilharia). Cabeçalho clicável ordena (asc/desc);
## linhas focáveis (controle ↑/↓, A ativa) — sinal row_activated(índice_original, linha). Reconstrói só ao ordenar
## ou ao trocar os dados (nada por quadro).
##   var t := SortableTable.new()
##   t.setup([{"key": "pos", "title": "#", "width": 50, "numeric": true}, {"key": "name", "title": "Time", "expand": true},
##            {"key": "pts", "title": "P", "width": 60, "numeric": true}], linhas)
##   t.sort_by("pts", false)
## Coluna com "crest": true mostra o escudo do time da linha (chave team_id); "highlight_key" pinta linhas (ex.: usuário).

signal row_activated(index: int, row: Dictionary)
signal sorted(key: String, ascending: bool)

var columns: Array = []
var rows: Array = []
var order: Array[int] = []
var sort_key: String = ""
var ascending: bool = true
var highlight_key: String = "highlight"
var header: HBoxContainer
var scroll: ScrollContainer
var list: VBoxContainer
var row_buttons: Array[Button] = []


func _init() -> void:
	add_theme_constant_override("separation", 0)
	header = UIKit.hbox(0)
	header.name = "Header"
	add_child(header)
	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	list = UIKit.vbox(0)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)


func setup(p_columns: Array, p_rows: Array) -> SortableTable:
	columns = p_columns
	rows = p_rows
	order.clear()
	for i: int in rows.size():
		order.append(i)
	_build_header()
	_build_rows()
	return self


func _col_width(c: Dictionary) -> float:
	return float(c.get("width", 120))


func _build_header() -> void:
	for ch: Node in header.get_children():
		header.remove_child(ch)    # tira já da árvore: senão as linhas novas ficam depois das velhas neste quadro
		ch.queue_free()
	header.add_theme_constant_override("separation", 0)
	for c: Dictionary in columns:
		var b := Button.new()
		b.theme_type_variation = "TabButton"
		b.focus_mode = Control.FOCUS_NONE
		var arrow: String = ""
		if str(c["key"]) == sort_key:
			arrow = " ▲" if ascending else " ▼"
		b.text = UIKit.tr_ui(str(c.get("title", c["key"]))).to_upper() + arrow
		b.add_theme_font_size_override("font_size", 17)
		b.custom_minimum_size = Vector2(_col_width(c), 46)
		b.alignment = HORIZONTAL_ALIGNMENT_RIGHT if bool(c.get("numeric", false)) else HORIZONTAL_ALIGNMENT_LEFT
		if bool(c.get("expand", false)):
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = str(c["key"])
		b.pressed.connect(func() -> void: sort_by(key, not ascending if key == sort_key else bool(c.get("default_asc", not c.get("numeric", false)))))
		header.add_child(b)


func _build_rows() -> void:
	for ch: Node in list.get_children():
		list.remove_child(ch)
		ch.queue_free()
	row_buttons.clear()
	for k: int in order.size():
		var idx: int = order[k]
		var r: Dictionary = rows[idx]
		var b := Button.new()
		b.name = "Row%d" % k
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(0, 52)
		var hl: bool = bool(r.get(highlight_key, false))
		var base: Color = UITheme.LILAC if k % 2 == 0 else UITheme.LILAC_2
		if hl:
			base = Color("#ffd9e0")
		b.add_theme_stylebox_override("normal", UITheme.panel(base, 0, Color(0, 0, 0, 0), 0, Vector4.ZERO))
		b.add_theme_stylebox_override("hover", UITheme.panel(base.lightened(0.3), 0, Color(0, 0, 0, 0), 0, Vector4.ZERO))
		b.add_theme_stylebox_override("pressed", UITheme.panel(base.darkened(0.1), 0, Color(0, 0, 0, 0), 0, Vector4.ZERO))
		var fsb: StyleBoxFlat = UITheme.panel(Color("#f8f7ff"), 0, UITheme.RED, 0, Vector4.ZERO)
		fsb.border_width_left = 8
		b.add_theme_stylebox_override("focus", fsb)
		var h: HBoxContainer = UIKit.hbox(0)
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(h)
		h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		for c: Dictionary in columns:
			var cell: HBoxContainer = UIKit.hbox(6)
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.custom_minimum_size = Vector2(_col_width(c), 0)
			if bool(c.get("expand", false)):
				cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.alignment = BoxContainer.ALIGNMENT_END if bool(c.get("numeric", false)) else BoxContainer.ALIGNMENT_BEGIN
			cell.add_child(UIKit.hsep(12))
			if bool(c.get("crest", false)) and str(r.get("team_id", "")) != "":
				var cr := TeamCrest.new()
				cr.custom_minimum_size = Vector2(30, 34)
				cr.show_text = false
				cr.set_team(str(r["team_id"]))
				cell.add_child(cr)
			var l: Label = UIKit.label(_fmt(r.get(str(c["key"]), "")), "InkLabel")
			if bool(c.get("expand", false)):
				l.clip_text = true      # (clip zera o tamanho mínimo: só nas colunas que expandem)
				l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.add_child(l)
			if bool(c.get("numeric", false)):
				cell.add_child(UIKit.hsep(12))
			h.add_child(cell)
		b.pressed.connect(func() -> void: row_activated.emit(idx, r))
		list.add_child(b)
		row_buttons.append(b)


static func _fmt(v: Variant) -> String:
	if v is float:
		return ("%.1f" % v).replace(".", ",")
	return str(v)


func sort_by(key: String, asc: bool = true) -> void:
	sort_key = key
	ascending = asc
	var numeric: bool = false
	for c: Dictionary in columns:
		if str(c["key"]) == key:
			numeric = bool(c.get("numeric", false))
	order.sort_custom(func(a: int, b: int) -> bool:
		var va: Variant = rows[a].get(key, 0 if numeric else "")
		var vb: Variant = rows[b].get(key, 0 if numeric else "")
		if numeric:
			if float(va) == float(vb):
				return a < b
			return float(va) < float(vb) if asc else float(va) > float(vb)
		var sa: String = str(va).to_lower()
		var sb: String = str(vb).to_lower()
		if sa == sb:
			return a < b
		return sa < sb if asc else sa > sb)
	_build_header()
	_build_rows()
	sorted.emit(key, asc)


## Valores da coluna `key` na ordem exibida (testes).
func column_values(key: String) -> Array:
	var out: Array = []
	for i: int in order:
		out.append(rows[i].get(key))
	return out
