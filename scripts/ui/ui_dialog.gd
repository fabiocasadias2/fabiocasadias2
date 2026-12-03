class_name UIDialog
extends Control
## Diálogos modais reutilizáveis (Agente 7): confirmação, mensagem com respostas (mensagens do técnico) e
## conteúdo livre. Tela escurecida + cartão central animado, foco no 1º botão, B/Esc cancela.
##   var d := UIDialog.confirm(self, "Abandonar partida?", "O resultado não conta.", "Abandonar", "Cancelar")
##   var idx: int = await d.closed          # 0 = confirmar, 1 = cancelar, -1 = fechado com B/Esc
##   var m := UIDialog.message(self, "Técnico", "Boa partida! ...", ["Obrigado, professor!", "Posso mais."], "whistle")
##   var c := UIDialog.custom(self, "Título", meu_control, ["Fechar"])
## Funciona com a árvore pausada (process_mode ALWAYS).

signal closed(index: int)

static var _open: int = 0

var card: PanelContainer
var content_box: VBoxContainer
var button_box: BoxContainer
var buttons: Array[Button] = []
var cancel_index: int = -1
var _closing: bool = false


static func open_count() -> int:
	return _open


static func _host(parent: Node) -> Node:
	# Num CanvasLayer próprio, acima do HUD da partida.
	var root: Node = parent.get_tree().root
	var layer: CanvasLayer = root.get_node_or_null("UIDialogLayer") as CanvasLayer
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "UIDialogLayer"
		layer.layer = 100
		layer.process_mode = Node.PROCESS_MODE_ALWAYS
		root.add_child(layer)
	return layer


static func _make(parent: Node, title: String, icon_name: String = "") -> UIDialog:
	var d := UIDialog.new()
	d.process_mode = Node.PROCESS_MODE_ALWAYS
	d.theme = UITheme.get_theme()
	d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host(parent).add_child(d)
	d._build(title, icon_name)
	return d


static func confirm(parent: Node, title: String, text: String, ok_text: String = "Confirmar",
		cancel_text: String = "Cancelar") -> UIDialog:
	var d: UIDialog = _make(parent, title, "info")
	d.add_text(text)
	d.set_buttons([ok_text, cancel_text], 1, 0)
	return d


## Mensagem com respostas (ex.: técnico). `from` aparece como remetente.
static func message(parent: Node, from: String, text: String, replies: Array = ["OK"], icon_name: String = "whistle") -> UIDialog:
	var d: UIDialog = _make(parent, from, icon_name)
	d.add_text(text)
	d.set_buttons(replies, -1, -1, true)
	return d


static func custom(parent: Node, title: String, content: Control, button_texts: Array = ["Fechar"]) -> UIDialog:
	var d: UIDialog = _make(parent, title, "")
	d.content_box.add_child(content)
	d.set_buttons(button_texts, button_texts.size() - 1, -1)
	return d


func _build(title: String, icon_name: String) -> void:
	_open += 1
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.02, 0.08, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	card = PanelContainer.new()
	card.theme_type_variation = "CardPanel"
	var opaque: StyleBoxFlat = (UITheme.get_theme().get_stylebox("panel", "CardPanel") as StyleBoxFlat).duplicate()
	opaque.bg_color = Color(UITheme.PURPLE.darkened(0.1), 1.0)
	card.add_theme_stylebox_override("panel", opaque)
	card.custom_minimum_size = Vector2(640, 0)
	center.add_child(card)
	var v: VBoxContainer = UIKit.vbox(16)
	card.add_child(v)
	var head: HBoxContainer = UIKit.hbox(14)
	v.add_child(head)
	if icon_name != "":
		var ic_bg := PanelContainer.new()
		ic_bg.add_theme_stylebox_override("panel", UITheme.panel(UITheme.RED, 28, Color(0, 0, 0, 0), 0, Vector4(10, 10, 10, 10)))
		ic_bg.add_child(UIIcon.make(icon_name, 34))
		head.add_child(ic_bg)
	var t: Label = UIKit.label(UIKit.tr_ui(title).to_upper(), "HeaderLabel")
	t.name = "Title"
	head.add_child(t)
	content_box = UIKit.vbox(10)
	v.add_child(content_box)
	button_box = UIKit.hbox(14)
	button_box.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(button_box)
	card.pivot_offset = card.custom_minimum_size * 0.5
	UIKit.pop_in.call_deferred(card)


func add_text(text: String) -> Label:
	var l: Label = UIKit.label(UIKit.tr_ui(text))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(580, 0)
	content_box.add_child(l)
	return l


## primary_index recebe o estilo vermelho; cancel_index é devolvido por B/Esc (-1 = sem cancelamento).
func set_buttons(texts: Array, cancel_idx: int = -1, primary_index: int = 0, vertical: bool = false) -> void:
	cancel_index = cancel_idx
	if vertical:
		var old: BoxContainer = button_box
		button_box = UIKit.vbox(10)
		old.replace_by(button_box)
		old.queue_free()
	for i: int in texts.size():
		var b: Button = UIKit.button(str(texts[i]), "PrimaryButton" if i == primary_index else "DarkButton", "",
			Vector2(220, 64))
		b.name = "Btn%d" % i
		if vertical:
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.theme_type_variation = "Button"
		b.pressed.connect(close.bind(i))
		button_box.add_child(b)
		buttons.append(b)
	if not buttons.is_empty():
		buttons[0].grab_focus.call_deferred()


func close(index: int) -> void:
	if _closing:
		return
	_closing = true
	_open = maxi(_open - 1, 0)
	closed.emit(index)
	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "modulate:a", 0.0, 0.15)
	tw.tween_callback(queue_free)


func _exit_tree() -> void:
	if not _closing:
		_closing = true
		_open = maxi(_open - 1, 0)


func _unhandled_input(event: InputEvent) -> void:
	if _closing:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close(cancel_index)
	elif event is InputEventKey or event is InputEventJoypadButton:
		# o modal segura o foco
		if get_viewport().gui_get_focus_owner() == null and not buttons.is_empty():
			buttons[0].grab_focus()


func _input(event: InputEvent) -> void:
	# Bloqueia LB/RB e afins para as telas abaixo enquanto aberto.
	if UIKit.tab_step(event) != 0:
		get_viewport().set_input_as_handled()
