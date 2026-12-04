extends ManagerScreen
## NOTÍCIAS E IMPRENSA. Aba Notícias: manchetes geradas SÓ dos fatos (News), filtráveis por tipo (resultados,
## transferências, rumores, crises, base, diretoria, imprensa, lesões, mundo), com o corpo da notícia ao lado.
## Aba Imprensa: coletivas pendentes (perguntas citando fatos reais; cada resposta tem um tom) e, depois de
## responder, as CONSEQUÊNCIAS (moral do elenco/jogador, diretoria, torcida, reputação) — também no histórico de
## declarações. Responder usa `ManagerCareer.press_answer`. Payload: {"tab": 0|1}.

const KINDS: Array = [["", "Todas"], ["resultado", "Resultados"], ["transferencia", "Transferências"], ["rumor", "Rumores"],
	["crise", "Crises"], ["base", "Base"], ["diretoria", "Diretoria"], ["imprensa", "Imprensa"], ["lesao", "Lesões"],
	["mundo", "Mundo"], ["carreira", "Carreira"]]
const TONE_NAMES: Dictionary = {"elogio": "Elogio", "calma": "Calma", "cobranca": "Cobrança", "confiante": "Confiante", "evasiva": "Evasiva"}

var tab_index: int = 0
var page: VBoxContainer
var kind: String = ""
var detail: VBoxContainer


func _init() -> void:
	ghost_title = "Notícias"


func needs_club() -> bool:
	return false


func _build_manager() -> void:
	if SceneRouter.payload.has("tab") and not has_meta("tab_set"):
		set_meta("tab_set", true)
		tab_index = int(SceneRouter.payload["tab"])
	var v: VBoxContainer = frame("Notícias e imprensa")
	tabs = UITabs.new()
	tabs.name = "Tabs"
	var pend: int = ManagerCareer.press_pending(c).size()
	tabs.setup(["Notícias", "Imprensa" + (" (%d)" % pend if pend > 0 else "")])
	tabs.tab_changed.connect(func(i: int) -> void:
		tab_index = i
		_fill())
	v.add_child(tabs)
	page = UIKit.vbox(8)
	page.name = "Page"
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(page)
	tabs.select(clampi(tab_index, 0, 1), false)
	_fill()


func preferred_focus() -> Control:
	return tabs.buttons[tab_index] if tabs != null else null


func _fill() -> void:
	for ch: Node in page.get_children():
		page.remove_child(ch)
		ch.queue_free()
	if tab_index == 0:
		_tab_news()
	else:
		_tab_press()


func _tab_news() -> void:
	var r: UISettingRow = UISettingRow.selector("Tipo", KINDS, kind, func(x: Variant) -> void:
		kind = str(x)
		_fill())
	r.name = "Kind"
	r.custom_minimum_size = Vector2(0, 62)
	page.add_child(r)
	var h: HBoxContainer = UIKit.hbox(12)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(h)
	var sl: Array = ManagerUI.scroll_list(4)
	(sl[0] as Control).size_flags_stretch_ratio = 1.3
	h.add_child(sl[0])
	var s2: Array = ManagerUI.section("", Vector2.ZERO, UITheme.LILAC_DARK)
	(s2[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s2[0])
	detail = s2[1]
	var list: Array = ManagerCareer.news(c, 40, kind)
	if list.is_empty():
		(sl[1] as VBoxContainer).add_child(ManagerUI.para("Sem notícias deste tipo ainda.", "HeaderLabel"))
	var icons: Dictionary = {"resultado": "ball", "transferencia": "swap", "rumor": "message", "crise": "info", "base": "star",
		"diretoria": "shield", "imprensa": "message", "lesao": "close", "mundo": "globe", "carreira": "person"}
	for i: int in list.size():
		var n: Dictionary = list[i]
		var b: Button = ManagerUI.row_button(str(n["headline"]), str(n.get("date", "")), str(icons.get(str(n["kind"]), "news")), 56)
		b.name = "News%d" % i
		b.pressed.connect(func() -> void: _show(n))
		b.focus_entered.connect(func() -> void: _show(n))
		(sl[1] as VBoxContainer).add_child(b)
	if not list.is_empty():
		_show(list[0])


func _show(n: Dictionary) -> void:
	for ch: Node in detail.get_children():
		detail.remove_child(ch)
		ch.queue_free()
	var k: String = str(n.get("kind", ""))
	var label: String = k
	for kk: Array in KINDS:
		if str(kk[0]) == k:
			label = str(kk[1])
	detail.add_child(ManagerUI.chip(label.to_upper(), UITheme.RED.darkened(0.2) if k in ["crise", "rumor"] else UITheme.BLUE_2.darkened(0.2)))
	var hl: Label = ManagerUI.para(str(n["headline"]), "TitleLabel")
	hl.add_theme_font_size_override("font_size", 30)
	detail.add_child(hl)
	detail.add_child(UIKit.label(str(n.get("date", "")), "SmallLabel"))
	var crs: HBoxContainer = UIKit.hbox(8)
	for t: Variant in (n.get("teams", []) as Array).slice(0, 3):
		if str(t) != "":
			crs.add_child(ManagerUI.crest(str(t), Vector2(40, 46)))
	detail.add_child(crs)
	detail.add_child(ManagerUI.para(str(n.get("body", "")), "HeaderLabel"))


# ------------------------------------------------------------------ imprensa

func _tab_press() -> void:
	var h: HBoxContainer = UIKit.hbox(12)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(h)
	var s1: Array = ManagerUI.section("Coletiva de imprensa", Vector2.ZERO, UITheme.RED)
	(s1[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	(s1[0] as Control).size_flags_stretch_ratio = 1.4
	h.add_child(s1[0])
	var sl: Array = ManagerUI.scroll_list(8)
	(s1[1] as VBoxContainer).add_child(sl[0])
	var box: VBoxContainer = sl[1]
	var pend: Array = ManagerCareer.press_pending(c)
	if pend.is_empty():
		box.add_child(ManagerUI.para("Nenhuma coletiva pendente. Elas aparecem depois dos fatos da semana (jogos, crises, mercado).", "HeaderLabel"))
	for conf: Variant in pend:
		var cd: Dictionary = conf
		for qi: int in (cd["questions"] as Array).size():
			if qi in cd["answered"]:
				continue
			var q: Dictionary = cd["questions"][qi]
			box.add_child(ManagerUI.para("“%s”" % str(q["text"]), "HeaderLabel"))
			for ai: int in (q["answers"] as Array).size():
				var a: Dictionary = q["answers"][ai]
				var b: Button = ManagerUI.row_button("%s — %s" % [str(TONE_NAMES.get(str(a["tone"]), a["tone"])), str(a["text"])], "", "message", 56)
				b.name = "Answer_%s_%d_%d" % [str(cd["id"]), qi, ai]
				var cid: String = str(cd["id"])
				var qq: int = qi
				var aa: int = ai
				b.pressed.connect(func() -> void: answer(cid, qq, aa))
				box.add_child(b)
			box.add_child(UIKit.vsep(6))
	var s2: Array = ManagerUI.section("Declarações e consequências", Vector2.ZERO, UITheme.LILAC_DARK)
	(s2[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s2[0])
	var sl2: Array = ManagerUI.scroll_list(6)
	(s2[1] as VBoxContainer).add_child(sl2[0])
	var hist: Array = ManagerCareer.press_history(c, 10)
	if hist.is_empty():
		(sl2[1] as VBoxContainer).add_child(ManagerUI.para("Suas respostas e o efeito delas aparecem aqui."))
	for e: Variant in hist:
		var d: Dictionary = (e as Dictionary)["data"]
		(sl2[1] as VBoxContainer).add_child(ManagerUI.para("%s · “%s”" % [str((e as Dictionary).get("date", "")), str(d.get("quote", ""))], "HeaderLabel"))
		(sl2[1] as VBoxContainer).add_child(ManagerUI.para(effects_text(str(d.get("tone", "")))))


## Texto das consequências de um tom de resposta (Press.TONES).
static func effects_text(tone: String) -> String:
	var eff: Dictionary = Press.TONES.get(tone, {})
	if eff.is_empty():
		return ""
	var f := func(v: float) -> String: return ("%+.1f" % v).replace(".", ",").replace(",0", "")
	return "Efeito (%s): moral do elenco %s · diretoria %s · torcida %s · reputação %s" % [str(TONE_NAMES.get(tone, tone)),
		f.call(float(eff.get("morale", 0))), f.call(float(eff.get("board", 0))), f.call(float(eff.get("fans", 0))),
		f.call(float(eff.get("reputation", 0)))]


func answer(conf_id: String, q: int, a: int) -> Dictionary:
	var tone: String = ""
	for conf: Variant in ManagerCareer.press_pending(c):
		if str((conf as Dictionary)["id"]) == conf_id:
			tone = str(((conf as Dictionary)["questions"][q]["answers"][a] as Dictionary)["tone"])
	var r: Dictionary = ManagerCareer.press_answer(c, conf_id, q, a)
	if bool(r.get("ok", false)):
		UIToast.show_toast(self, effects_text(tone), "info", 4.0)
		rebuild()
	else:
		toast_result(r)
	return r
