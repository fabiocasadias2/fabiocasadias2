class_name StatsGrid
extends PanelContainer
## Painel de estatísticas (tela_7): grade de "RÓTULO / valor grande" sobre painel azul, com destaques opcionais
## (ícone + rótulo + valor em dourado, ex.: Chuteira de Ouro).
##   var g := StatsGrid.new(); g.setup([["Vitórias", 8], ["Gols", 13]], 4, [["ball", "Chuteira de ouro", 0]])

var grid: GridContainer


func setup(items: Array, columns: int = 4, highlights: Array = []) -> StatsGrid:
	for c: Node in get_children():
		c.queue_free()
	add_theme_stylebox_override("panel", UITheme.panel(UITheme.BLUE, 0, Color(0, 0, 0, 0), 0, Vector4(26, 20, 26, 20)))
	var v: VBoxContainer = UIKit.vbox(18)
	add_child(v)
	grid = GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 30)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	for it: Array in items:
		var cell: VBoxContainer = UIKit.vbox(0)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var l: Label = UIKit.label(UIKit.tr_ui(str(it[0])).to_upper(), "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
		l.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
		cell.add_child(l)
		var val: Label = UIKit.label(_fmt(it[1]), "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
		val.name = "Value"
		cell.add_child(val)
		grid.add_child(cell)
	if not highlights.is_empty():
		var h: HBoxContainer = UIKit.hbox(40)
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(h)
		for hl: Array in highlights:
			var c2: VBoxContainer = UIKit.vbox(4)
			var ic := UIIcon.make(str(hl[0]), 72, UITheme.GOLD)
			ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			c2.add_child(ic)
			var hl_l: Label = UIKit.label(UIKit.tr_ui(str(hl[1])).to_upper(), "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
			hl_l.add_theme_color_override("font_color", UITheme.GOLD)
			c2.add_child(hl_l)
			var hv: Label = UIKit.label(_fmt(hl[2]), "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
			hv.add_theme_color_override("font_color", UITheme.GOLD)
			c2.add_child(hv)
			h.add_child(c2)
	return self


static func _fmt(v: Variant) -> String:
	if v is float:
		return ("%.1f" % v).replace(".", ",")
	return str(v)
