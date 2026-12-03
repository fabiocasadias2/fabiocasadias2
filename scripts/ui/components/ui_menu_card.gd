class_name UIMenuCard
extends Button
## Cartão grande do menu principal (tela_2: CARREIRA DE EQUIPE / CARREIRA DE JOGADOR / AMISTOSO): fundo em gradiente
## com faixas diagonais, ícone grande, faixa de título inclinada e selo opcional ("NOVO"). Desenho vetorial próprio
## (sem arte de terceiros). Foco de controle visível (moldura branca) e leve zoom ao focar/passar o mouse.
##   var c := UIMenuCard.create("Carreira de jogador", "person", UITheme.RED, "Do campinho ao estrelato")
##   c.pressed.connect(...)

@export var title: String = ""
@export var subtitle: String = ""
@export var icon_name: String = "ball"
@export var accent: Color = UITheme.BLUE
@export var badge: String = ""
@export var banner_color: Color = UITheme.RED
var _hl: float = 0.0


static func create(p_title: String, p_icon: String, p_accent: Color, p_sub: String = "", p_badge: String = "") -> UIMenuCard:
	var c := UIMenuCard.new()
	c.title = p_title
	c.icon_name = p_icon
	c.accent = p_accent
	c.subtitle = p_sub
	c.badge = p_badge
	return c


func _ready() -> void:
	flat = true
	text = ""
	focus_mode = Control.FOCUS_ALL
	if custom_minimum_size == Vector2.ZERO:
		custom_minimum_size = Vector2(380, 150)
	var empty := StyleBoxEmpty.new()
	for s: String in ["normal", "hover", "pressed", "focus", "hover_pressed", "disabled"]:
		add_theme_stylebox_override(s, empty)
	tooltip_text = ""
	focus_entered.connect(_hover.bind(true))
	focus_exited.connect(_hover.bind(false))
	mouse_entered.connect(_hover.bind(true))
	mouse_exited.connect(_hover.bind(false))
	button_down.connect(func() -> void: _zoom(0.97))
	button_up.connect(func() -> void: _zoom(1.0 + 0.03 * _hl))
	pressed.connect(func() -> void: AudioManager.play_ui("ui_confirm"))
	resized.connect(func() -> void: pivot_offset = size * 0.5)


func _hover(on: bool) -> void:
	_hl = 1.0 if (on or has_focus()) else 0.0
	_zoom(1.0 + 0.03 * _hl)
	queue_redraw()


func _zoom(s: float) -> void:
	pivot_offset = size * 0.5
	create_tween().tween_property(self, "scale", Vector2(s, s), 0.12)


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	var top: Color = accent.lightened(0.12 + 0.08 * _hl)
	var bot: Color = accent.darkened(0.45)
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([top, top.darkened(0.15), bot, bot]))
	# faixas diagonais (dinamismo)
	for i: int in 4:
		var x0: float = w * (0.18 + 0.2 * i)
		var wid: float = w * (0.05 + 0.03 * float(i % 2))
		draw_colored_polygon(PackedVector2Array([Vector2(x0, 0), Vector2(x0 + wid, 0), Vector2(x0 + wid - h * 0.5, h),
			Vector2(x0 - h * 0.5, h)]), Color(1, 1, 1, 0.07))
	# ícone grande translúcido à direita + ícone nítido
	var isz: float = h * 0.95
	UIIcon.draw_icon(self, icon_name, Rect2(Vector2(w - isz * 0.92, -h * 0.02), Vector2(isz, isz)), Color(1, 1, 1, 0.07), 0.09)
	var s2: float = h * 0.42
	UIIcon.draw_icon(self, icon_name, Rect2(Vector2(w * 0.5 - s2 * 0.5, h * 0.12), Vector2(s2, s2)), Color(1, 1, 1, 0.95), 0.1)
	# faixa de título inclinada
	var font: Font = UITheme.font_title()
	var fs: int = int(clampf(h * 0.2, 18, 34))
	var t: String = UIKit.tr_ui(title).to_upper()
	var tw: float = font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if tw > w * 0.82:
		fs = int(fs * w * 0.82 / tw)
		tw = font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var bh: float = fs * 1.45
	var by: float = h * 0.62
	var bw: float = minf(tw + fs * 2.0, w * 0.96)
	var bx: float = (w - bw) * 0.5
	var sk: float = bh * 0.35
	draw_colored_polygon(PackedVector2Array([Vector2(bx + sk, by), Vector2(bx + bw + sk, by), Vector2(bx + bw - sk, by + bh),
		Vector2(bx - sk, by + bh)]), banner_color)
	draw_string(font, Vector2((w - tw) * 0.5, by + bh * 0.5 + fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.WHITE)
	if subtitle != "":
		var sf: Font = UITheme.font_bold()
		var ss: int = int(clampf(h * 0.1, 13, 18))
		var st: String = UIKit.tr_ui(subtitle)
		var sw: float = sf.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, ss).x
		draw_string(sf, Vector2((w - sw) * 0.5, by + bh + ss * 1.35), st, HORIZONTAL_ALIGNMENT_LEFT, -1, ss, Color(1, 1, 1, 0.85))
	if badge != "":
		var bf: Font = UITheme.font_title()
		var bs: int = 16
		var bt: String = UIKit.tr_ui(badge).to_upper()
		var bwid: float = bf.get_string_size(bt, HORIZONTAL_ALIGNMENT_LEFT, -1, bs).x + 26
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(bwid + 10, 0), Vector2(bwid, 30), Vector2(0, 30)]),
			UITheme.GREEN)
		draw_string(bf, Vector2(10, 22), bt, HORIZONTAL_ALIGNMENT_LEFT, -1, bs, UITheme.INK)
	# moldura (foco/hover)
	var bc: Color = Color(1, 1, 1, 0.18 + 0.82 * _hl)
	draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), bc, false, 2.0 + 2.0 * _hl)
