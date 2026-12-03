extends CareerScreen
## Mensagens do técnico: lista à esquerda (não respondidas em destaque) e a conversa à direita, no estilo da caixa
## de diálogo do HUD (UIDialog/coach card). As respostas mexem na confiança (titularidade e minutos) e na moral.
## Payload {"open": "<id>"} abre direto uma mensagem.

var list_box: VBoxContainer
var detail: VBoxContainer
var current: String = ""
var first_button: Button


func _init() -> void:
	ghost_title = "Mensagens"


func _build_career() -> void:
	var root: HBoxContainer = UIKit.hbox(18)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_top = 80
	body.add_child(root)
	var lv: VBoxContainer = UIKit.vbox(10)
	lv.custom_minimum_size = Vector2(760, 0)
	root.add_child(lv)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.follow_focus = true
	lv.add_child(sc)
	list_box = UIKit.vbox(8)
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list_box)
	lv.add_child(make_bottom_bar())
	var rv: VBoxContainer = UIKit.vbox(12)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(rv)
	rv.add_child(make_player_strip())
	var dp := PanelContainer.new()
	dp.add_theme_stylebox_override("panel", UITheme.panel(UITheme.LILAC, 6, Color(0, 0, 0, 0), 0, Vector4(26, 20, 26, 20)))
	dp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(dp)
	detail = UIKit.vbox(14)
	dp.add_child(detail)
	_fill_list()
	var open: String = str(SceneRouter.payload.get("open", ""))
	if open == "":
		for m: Variant in c.get("messages", []):
			if int((m as Dictionary)["answered"]) < 0 and not ((m as Dictionary)["replies"] as Array).is_empty():
				open = str((m as Dictionary)["id"])
				break
	if open == "" and not (c.get("messages", []) as Array).is_empty():
		open = str((c["messages"][0] as Dictionary)["id"])
	_open(open)


func preferred_focus() -> Control:
	return first_button


func _fill_list() -> void:
	for ch: Node in list_box.get_children():
		ch.queue_free()
	first_button = null
	var w: Dictionary = GameData.world
	for m: Variant in c.get("messages", []):
		var md: Dictionary = m
		var pending: bool = int(md["answered"]) < 0 and not (md["replies"] as Array).is_empty()
		var y: int = SeasonCalendar.year_of(int(w["base_year"]), int(md["week"]))
		var when: String = SeasonCalendar.week_label(y, SeasonCalendar.week_of_year(int(md["week"])))
		var txt: String = "%s · %s\n%s" % [str(md["from"]), when, _short(str(md["text"]))]
		var b: Button = UIKit.button(txt, "PrimaryButton" if pending else "DarkButton", "message" if pending else "check", Vector2(0, 92))
		b.name = "Msg_" + str(md["id"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 22)
		b.pressed.connect(_open.bind(str(md["id"])))
		list_box.add_child(b)
		if first_button == null:
			first_button = b
	if first_button == null:
		list_box.add_child(UIKit.label("Nenhuma mensagem.", "", HORIZONTAL_ALIGNMENT_CENTER))


func _short(t: String) -> String:
	return t if t.length() <= 52 else t.substr(0, 50) + "…"


func _open(id: String) -> void:
	current = id
	for ch: Node in detail.get_children():
		ch.queue_free()
	var m: Dictionary = CareerCoach.find_message(c, id)
	if m.is_empty():
		detail.add_child(UIKit.label("Sem mensagens do técnico por enquanto.", "InkLabel"))
		return
	var head: HBoxContainer = UIKit.hbox(12)
	detail.add_child(head)
	head.add_child(UIIcon.make("whistle", 56, UITheme.RED))
	var hv: VBoxContainer = UIKit.vbox(0)
	head.add_child(hv)
	var from: Label = UIKit.label(str(m["from"]).to_upper(), "InkLabel")
	from.add_theme_font_override("font", UITheme.font_title())
	from.add_theme_font_size_override("font_size", 30)
	hv.add_child(from)
	hv.add_child(UIKit.label("Técnico · confiança %s" % CareerCoach.trust_label(CareerCoach.trust(c)), "InkSmall"))
	var t: Label = UIKit.label(str(m["text"]), "InkLabel")
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_font_size_override("font_size", 30)
	detail.add_child(t)
	detail.add_child(UIKit.expand())
	var replies: Array = m.get("replies", [])
	var answered: int = int(m["answered"])
	for i: int in replies.size():
		var r: Dictionary = replies[i]
		var var_name: String = "PrimaryButton" if answered < 0 else ("DarkButton" if i == answered else "GhostButton")
		var b: Button = UIKit.button(str(r["text"]), var_name, "check" if i == answered else "message", Vector2(0, 72))
		b.name = "Reply%d" % i
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = answered >= 0 and i != answered
		if answered < 0:
			b.pressed.connect(_answer.bind(id, i))
		detail.add_child(b)
	if answered < 0 and not replies.is_empty():
		var first: Button = detail.get_node_or_null("Reply0")
		if first:
			first.grab_focus.call_deferred()


func _answer(id: String, i: int) -> void:
	var dt: int = CareerCoach.answer(c, id, i, PlayerCareer.player(c))
	var txt: String = "O técnico gostou da resposta." if dt > 0 else ("O técnico não gostou nada disso." if dt < 0 else "Resposta registrada.")
	UIToast.show_toast(self, "%s (confiança %+d)" % [txt, dt], "ok" if dt >= 0 else "aviso")
	_fill_list()
	_open(id)
