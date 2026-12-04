class_name NegotiationDialog
extends RefCounted
## Diálogo de negociação/oferta (tela_5): cartão creme com faixa do time (sigla da liga), escudo, OVR do clube,
## tipo (TRANSFERÊNCIA / RENOVAÇÃO / EMPRÉSTIMO), valor; linhas para ajustar salário e anos de contrato;
## botões Aceitar / Contraproposta / Recusar. Retorna o UIDialog — `closed(i)`: 0 aceitar, 1 contraproposta,
## 2 recusar (ou B). Os valores ajustados ficam em `dialog.get_meta("offer")`.
##   var d := NegotiationDialog.open(self, {"team_id": "BRA_RNC", "kind": "transferencia", "value": 1200000,
##       "wage": 18000, "years": 3, "league_label": "BRA-A"})
##   var i: int = await d.closed ; var oferta: Dictionary = d.get_meta("offer")
## Chaves opcionais (Modo Treinador, 9B): "fee" (linha VALOR com 70–130 % do valor), "option_fee" (linha OPÇÃO DE
## COMPRA), "wage_unit" (padrão "mês"), "no_wage"/"no_years" (esconde a linha), "buttons" (textos dos 3 botões).

const KINDS: Dictionary = {"transferencia": "Transferência", "renovacao": "Renovação", "emprestimo": "Empréstimo"}


static func money(v: float) -> String:
	if v >= 1000000.0:
		return ("R$ %.1f mi" % (v / 1000000.0)).replace(".", ",")
	if v >= 1000.0:
		return "R$ %d mil" % int(round(v / 1000.0))
	return "R$ %d" % int(v)


static func offer_card(offer: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.panel(Color("#ece6da"), 2, Color(0, 0, 0, 0), 0, Vector4(0, 0, 0, 14)))
	card.custom_minimum_size = Vector2(460, 0)
	var v: VBoxContainer = UIKit.vbox(8)
	card.add_child(v)
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", UITheme.panel(Color("#8a3ff0"), 0, Color(0, 0, 0, 0), 0, Vector4(14, 4, 14, 4)))
	v.add_child(top)
	var team: Dictionary = GameData.get_team(str(offer.get("team_id", "")))
	top.add_child(UIKit.label(str(offer.get("league_label", team.get("league_id", ""))).to_upper(), "HeaderLabel"))
	var h: HBoxContainer = UIKit.hbox(18)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	var lv: VBoxContainer = UIKit.vbox(2)
	h.add_child(lv)
	var cr := TeamCrest.new()
	cr.custom_minimum_size = Vector2(92, 104)
	cr.set_team(str(offer.get("team_id", "")))
	lv.add_child(cr)
	lv.add_child(UIKit.label(str(team.get("name", "")), "InkSmall", HORIZONTAL_ALIGNMENT_CENTER))
	var rv: VBoxContainer = UIKit.vbox(4)
	h.add_child(rv)
	var kind_l: Label = UIKit.label(UIKit.tr_ui(str(KINDS.get(str(offer.get("kind", "transferencia")), "Oferta"))).to_upper(), "InkLabel")
	kind_l.add_theme_font_size_override("font_size", 28)
	rv.add_child(kind_l)
	var vp := PanelContainer.new()
	vp.add_theme_stylebox_override("panel", UITheme.panel(Color("#dcd3c2"), 0, Color(0, 0, 0, 0), 0, Vector4(16, 4, 26, 4)))
	rv.add_child(vp)
	var val: Label = UIKit.label(money(float(offer.get("value", 0))), "InkLabel")
	val.add_theme_font_override("font", UITheme.font_title())
	val.add_theme_font_size_override("font_size", 36)
	vp.add_child(val)
	rv.add_child(UIKit.label("%s %d" % [UIKit.tr_ui("Força do clube"), int(team.get("rating", 0))], "InkSmall"))
	return card


static func open(parent: Node, offer: Dictionary) -> UIDialog:
	var o: Dictionary = offer.duplicate()
	var box: VBoxContainer = UIKit.vbox(10)
	var cc: HBoxContainer = UIKit.hbox(0)
	cc.alignment = BoxContainer.ALIGNMENT_CENTER
	cc.add_child(offer_card(o))
	box.add_child(cc)
	var d: UIDialog
	var rows: Array[UISettingRow] = []
	if o.has("fee"):
		var fee0: float = float(o["fee"])
		var fees: Array = []
		for k0: float in [0.7, 0.8, 0.9, 0.95, 1.0, 1.05, 1.1, 1.2, 1.3]:
			fees.append([roundf(fee0 * k0), money(fee0 * k0)])
		var fr: UISettingRow = UISettingRow.selector("Valor", fees, roundf(fee0), func(x: Variant) -> void: o["fee"] = float(x))
		fr.name = "Fee"
		rows.append(fr)
	if o.has("option_fee"):
		var of0: float = float(o["option_fee"])
		var ofs: Array = [[0.0, UIKit.tr_ui("Sem opção")]]
		for k1: float in [0.9, 1.0, 1.1, 1.25]:
			ofs.append([roundf(of0 * k1), money(of0 * k1)])
		var orow: UISettingRow = UISettingRow.selector("Opção de compra", ofs, roundf(of0), func(x: Variant) -> void: o["option_fee"] = float(x))
		orow.name = "OptionFee"
		rows.append(orow)
	if not bool(o.get("no_wage", false)):
		var wage0: float = float(o.get("wage", 10000))
		var wages: Array = []
		for k: float in [0.8, 0.9, 1.0, 1.1, 1.2, 1.35, 1.5]:
			wages.append([wage0 * k, "%s / %s" % [money(wage0 * k), UIKit.tr_ui(str(o.get("wage_unit", "mês")))]])
		var wr: UISettingRow = UISettingRow.selector("Salário", wages, wage0, func(x: Variant) -> void: o["wage"] = float(x))
		wr.name = "Wage"
		rows.append(wr)
	if not bool(o.get("no_years", false)):
		var yr: UISettingRow = UISettingRow.selector("Contrato", [[1, "1 ano"], [2, "2 anos"], [3, "3 anos"], [4, "4 anos"],
			[5, "5 anos"]], int(o.get("years", 3)), func(x: Variant) -> void: o["years"] = int(x))
		yr.name = "Years"
		rows.append(yr)
	for r: UISettingRow in rows:
		box.add_child(r)
	d = UIDialog.custom(parent, UIKit.tr_ui(str(o.get("title", "Proposta"))), box,
		o.get("buttons", ["Aceitar", "Contraproposta", "Recusar"]))
	d.set_meta("offer", o)
	for r2: UISettingRow in rows:
		r2.value_changed.connect(func(_x: Variant) -> void: d.set_meta("offer", o))
	if not d.buttons.is_empty():
		d.buttons[0].theme_type_variation = "PrimaryButton"
	return d
