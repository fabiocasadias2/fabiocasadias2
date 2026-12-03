class_name UIToast
extends PanelContainer
## Notificações rápidas (toasts) empilhadas no topo da tela, com ícone e cor por tipo. Somem sozinhas.
##   UIToast.show_toast(self, "Configurações salvas", "ok")      tipos: info, ok, aviso, erro, gol, cartao
## Funcionam com a árvore pausada; ficam num CanvasLayer próprio (layer 110).

const KINDS: Dictionary = {
	"info": ["info", Color("#5d55ff")], "ok": ["check", Color("#36d07a")], "aviso": ["info", Color("#ff9d3c")],
	"erro": ["close", Color("#e8173f")], "gol": ["ball", Color("#e8173f")], "cartao": ["flag", Color("#ffc93c")],
}
const MAX_VISIBLE := 3

var life: float = 2.6


static func _stack(from: Node) -> VBoxContainer:
	var root: Node = from.get_tree().root
	var layer: CanvasLayer = root.get_node_or_null("UIToastLayer") as CanvasLayer
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "UIToastLayer"
		layer.layer = 110
		layer.process_mode = Node.PROCESS_MODE_ALWAYS
		root.add_child(layer)
		var box := VBoxContainer.new()
		box.name = "Stack"
		box.theme = UITheme.get_theme()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.anchor_left = 0.5
		box.anchor_right = 0.5
		box.offset_left = -330
		box.offset_right = 330
		box.offset_top = 26
		box.add_theme_constant_override("separation", 8)
		layer.add_child(box)
	return layer.get_node("Stack") as VBoxContainer


static func show_toast(from: Node, text: String, kind: String = "info", seconds: float = 2.6) -> UIToast:
	if from == null or not from.is_inside_tree():
		return null
	var stack: VBoxContainer = _stack(from)
	while stack.get_child_count() >= MAX_VISIBLE:
		var old: Node = stack.get_child(0)
		stack.remove_child(old)
		old.queue_free()
	var t := UIToast.new()
	t.life = seconds
	t._build(text, kind)
	stack.add_child(t)
	return t


func _build(text: String, kind: String) -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var k: Array = KINDS.get(kind, KINDS["info"])
	var sb: StyleBoxFlat = UITheme.panel(Color(0.05, 0.06, 0.16, 0.95), 30, Color(k[1], 0.9), 2, Vector4(14, 8, 22, 8))
	sb.shadow_color = Color(0, 0, 0, 0.4)
	sb.shadow_size = 8
	add_theme_stylebox_override("panel", sb)
	var h: HBoxContainer = UIKit.hbox(12)
	add_child(h)
	var dot := PanelContainer.new()
	dot.add_theme_stylebox_override("panel", UITheme.panel(k[1], 18, Color(0, 0, 0, 0), 0, Vector4(6, 6, 6, 6)))
	dot.add_child(UIIcon.make(str(k[0]), 24))
	h.add_child(dot)
	var l: Label = UIKit.label(UIKit.tr_ui(text))
	l.name = "Text"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(480, 0)
	h.add_child(l)
	modulate.a = 0.0


func _ready() -> void:
	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "modulate:a", 1.0, 0.18)
	tw.tween_interval(life)
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	tw.tween_callback(queue_free)


func get_text() -> String:
	return (find_child("Text", true, false) as Label).text
