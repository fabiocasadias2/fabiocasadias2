class_name UITheme
extends RefCounted
## Tema visual único do jogo (Agente 7 — UI/UX). Azul-escuro/roxo com destaques vermelho e lilás (referências
## tela_1..3), tipografia forte (fonte padrão do Godot com negrito sintético e itálico esportivo), cartões grandes.
##
##   UITheme.get_theme()            Theme compartilhado (carrega res://assets/ui/tema.tres; se faltar, gera em código)
##   UITheme.build()                gera o Theme do zero (tools/build_ui_theme.gd grava o .tres)
##   UITheme.font_bold() / font_title() / font_regular()
##   UITheme.panel(cor, raio, borda...) StyleBoxFlat pronto
##   Cores: UITheme.NAVY, PURPLE, BLUE, RED, LILAC, LILAC_DARK, INK, ...
## Variações de tipo (theme_type_variation) disponíveis:
##   Button: "PrimaryButton" (vermelho), "DarkButton" (cinza-escuro, voltar), "GhostButton" (transparente),
##           "TabButton" (aba), "RowArrow" (setas ‹ › das linhas de opção), "ChipButton" (pequeno)
##   Label: "TitleLabel", "HeaderLabel", "GhostTitle" (título gigante ao fundo), "SmallLabel", "InkLabel"
##          (texto escuro sobre lilás), "InkSmall", "ValueLabel"
##   PanelContainer: "CardPanel", "LilacPanel", "DarkPanel", "GlassPanel", "RowPanel", "BannerPanel"

const THEME_PATH := "res://assets/ui/tema.tres"

# ------------------------------------------------------------------------------------------------ paleta
const NAVY := Color("#0a0e2c")          # fundo mais escuro
const NAVY_2 := Color("#131a4d")        # fundo médio
const PURPLE := Color("#2b1f73")        # roxo dos painéis
const BLUE := Color("#3b33e6")          # azul-violeta vivo (bloco diagonal do splash)
const BLUE_2 := Color("#5d55ff")        # azul claro (aba ativa)
const RED := Color("#e8173f")           # destaque principal (aba ativa da barra, botão confirmar)
const RED_2 := Color("#ff3d62")
const LILAC := Color("#e4e2fb")         # linhas claras das configurações
const LILAC_2 := Color("#cfcaf5")
const LILAC_DARK := Color("#8f86ff")
const INK := Color("#1d1b3a")           # texto escuro sobre lilás
const DARK := Color("#24252d")          # botões escuros (voltar)
const DARK_2 := Color("#33343d")
const WHITE := Color("#ffffff")
const MUTED := Color(1, 1, 1, 0.62)
const GOLD := Color("#ffc93c")
const GREEN := Color("#36d07a")
const ORANGE := Color("#ff9d3c")
const FOCUS := Color("#ffffff")

# Tamanhos (unidades da viewport base 1280×720; em 2400×1080 a escala é 1,5×).
const TOUCH_MIN := 64.0      # alvo de toque mínimo
const RADIUS := 6

static var _theme: Theme = null
static var _fonts: Dictionary = {}


static func get_theme() -> Theme:
	if _theme == null:
		if ResourceLoader.exists(THEME_PATH):
			_theme = load(THEME_PATH) as Theme
		if _theme == null:
			_theme = build()
	return _theme


## Fonte regular (padrão do Godot, licença livre — embutida no motor).
static func font_regular() -> Font:
	if not _fonts.has("regular"):
		var f := FontVariation.new()
		f.variation_embolden = 0.25
		_fonts["regular"] = f
	return _fonts["regular"]


## Negrito forte (botões, rótulos de linha, abas).
static func font_bold() -> Font:
	if not _fonts.has("bold"):
		var f := FontVariation.new()
		f.variation_embolden = 0.85
		f.spacing_glyph = 1
		_fonts["bold"] = f
	return _fonts["bold"]


## Títulos: negrito pesado e levemente inclinado (estilo esportivo).
static func font_title() -> Font:
	if not _fonts.has("title"):
		var f := FontVariation.new()
		f.variation_embolden = 1.25
		f.variation_transform = Transform2D(Vector2(1.0, 0.0), Vector2(-0.16, 1.0), Vector2.ZERO)
		f.spacing_glyph = 1
		_fonts["title"] = f
	return _fonts["title"]


# ------------------------------------------------------------------------------------------------ estilos

static func panel(bg: Color, radius: int = RADIUS, border: Color = Color(0, 0, 0, 0), border_w: int = 0,
		margin: Vector4 = Vector4(16, 10, 16, 10)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_w > 0:
		sb.border_color = border
		sb.set_border_width_all(border_w)
	sb.content_margin_left = margin.x
	sb.content_margin_top = margin.y
	sb.content_margin_right = margin.z
	sb.content_margin_bottom = margin.w
	sb.anti_aliasing = true
	return sb


## Contorno de foco bem visível (navegação por controle): borda branca grossa + brilho.
static func focus_box(radius: int = RADIUS) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = FOCUS
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(radius + 2)
	sb.expand_margin_left = 4
	sb.expand_margin_right = 4
	sb.expand_margin_top = 4
	sb.expand_margin_bottom = 4
	sb.shadow_color = Color(LILAC_DARK, 0.75)
	sb.shadow_size = 10
	return sb


static func _button(t: Theme, type: String, normal: Color, hover: Color, pressed: Color, font_c: Color,
		font_size: int, radius: int = RADIUS, skew: float = 0.0, border: Color = Color(0, 0, 0, 0)) -> void:
	if type != "Button":
		t.set_type_variation(type, "Button")
	var m := Vector4(22, 10, 22, 10)
	var n: StyleBoxFlat = panel(normal, radius, border, 2 if border.a > 0 else 0, m)
	var h: StyleBoxFlat = panel(hover, radius, border.lightened(0.3), 2 if border.a > 0 else 0, m)
	var p: StyleBoxFlat = panel(pressed, radius, border, 2 if border.a > 0 else 0, m)
	var d: StyleBoxFlat = panel(Color(normal, normal.a * 0.45), radius, Color(0, 0, 0, 0), 0, m)
	for sb: StyleBoxFlat in [n, h, p, d]:
		sb.skew = Vector2(skew, 0)
	t.set_stylebox("normal", type, n)
	t.set_stylebox("hover", type, h)
	t.set_stylebox("pressed", type, p)
	t.set_stylebox("hover_pressed", type, p)
	t.set_stylebox("disabled", type, d)
	var f: StyleBoxFlat = focus_box(radius)
	f.skew = Vector2(skew, 0)
	t.set_stylebox("focus", type, f)
	for c: String in ["font_color", "font_hover_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, type, font_c)
	t.set_color("font_pressed_color", type, font_c)
	t.set_color("font_disabled_color", type, Color(font_c, 0.4))
	t.set_color("icon_normal_color", type, font_c)
	t.set_font("font", type, font_bold())
	t.set_font_size("font_size", type, font_size)


static func _label(t: Theme, type: String, font: Font, size: int, color: Color, outline: int = 0,
		outline_c: Color = Color(0, 0, 0, 0.6)) -> void:
	if type != "Label":
		t.set_type_variation(type, "Label")
	t.set_font("font", type, font)
	t.set_font_size("font_size", type, size)
	t.set_color("font_color", type, color)
	if outline > 0:
		t.set_constant("outline_size", type, outline)
		t.set_color("font_outline_color", type, outline_c)


static func _panel_type(t: Theme, type: String, sb: StyleBox) -> void:
	t.set_type_variation(type, "PanelContainer")
	t.set_stylebox("panel", type, sb)


## Gera o Theme completo.
static func build() -> Theme:
	var t := Theme.new()
	t.default_font = font_regular()
	t.default_font_size = 22
	# --- botões
	_button(t, "Button", Color(PURPLE, 0.92), BLUE_2.darkened(0.25), BLUE, WHITE, 24, RADIUS, 0.0, Color(LILAC_DARK, 0.6))
	_button(t, "PrimaryButton", RED, RED_2, RED.darkened(0.2), WHITE, 28, 4, -0.18)
	_button(t, "DarkButton", Color(DARK, 0.95), DARK_2, Color("#17181d"), WHITE, 24, 4, -0.18, Color(1, 1, 1, 0.08))
	_button(t, "GhostButton", Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.18), WHITE, 22)
	_button(t, "TabButton", Color(NAVY_2, 0.85), Color(PURPLE, 0.95), BLUE_2, WHITE, 19, 0)
	t.set_stylebox("pressed", "TabButton", panel(BLUE_2, 0))
	t.set_stylebox("hover_pressed", "TabButton", panel(BLUE_2.lightened(0.08), 0))
	# abas mais justas: cabem 7 títulos inteiros em 16:9
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var sbx: StyleBox = t.get_stylebox(st, "TabButton")
		if sbx:
			sbx.content_margin_left = 12
			sbx.content_margin_right = 12
	_button(t, "RowArrow", Color("#1b1b21"), Color("#2c2c36"), RED, WHITE, 26, 3)
	_button(t, "ChipButton", Color(NAVY_2, 0.9), PURPLE, BLUE_2, WHITE, 18, 14)
	for ty: String in ["RowArrow", "ChipButton"]:
		for s: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var sb: StyleBoxFlat = t.get_stylebox(s, ty) as StyleBoxFlat
			sb.content_margin_left = 10
			sb.content_margin_right = 10
			sb.content_margin_top = 4
			sb.content_margin_bottom = 4
	t.set_constant("h_separation", "Button", 10)
	# --- rótulos
	_label(t, "Label", font_regular(), 22, WHITE)
	_label(t, "TitleLabel", font_title(), 44, WHITE, 6, Color(NAVY, 0.7))
	_label(t, "HeaderLabel", font_bold(), 28, WHITE, 4, Color(NAVY, 0.5))
	_label(t, "GhostTitle", font_title(), 112, Color(1, 1, 1, 0.16))
	_label(t, "SmallLabel", font_regular(), 17, MUTED)
	_label(t, "InkLabel", font_bold(), 24, INK)
	_label(t, "InkSmall", font_regular(), 17, Color(INK, 0.7))
	_label(t, "ValueLabel", font_bold(), 26, WHITE)
	# --- painéis
	t.set_stylebox("panel", "PanelContainer", panel(Color(NAVY_2, 0.9), RADIUS))
	var card: StyleBoxFlat = panel(Color(PURPLE, 0.9), 8, Color(LILAC_DARK, 0.45), 2, Vector4(18, 14, 18, 14))
	card.shadow_color = Color(0, 0, 0, 0.35)
	card.shadow_size = 12
	_panel_type(t, "CardPanel", card)
	_panel_type(t, "LilacPanel", panel(LILAC, 2, Color(0, 0, 0, 0), 0, Vector4(0, 0, 0, 0)))
	_panel_type(t, "DarkPanel", panel(Color(NAVY, 0.92), RADIUS, Color(LILAC_DARK, 0.3), 1, Vector4(18, 14, 18, 14)))
	_panel_type(t, "GlassPanel", panel(Color(NAVY, 0.55), RADIUS, Color(1, 1, 1, 0.08), 1, Vector4(14, 8, 14, 8)))
	var row: StyleBoxFlat = panel(LILAC, 0, Color(0, 0, 0, 0), 0, Vector4(26, 6, 18, 6))
	row.border_color = Color(LILAC_2, 1)
	row.border_width_bottom = 2
	_panel_type(t, "RowPanel", row)
	var banner: StyleBoxFlat = panel(Color("#070a1c"), 0, Color(0, 0, 0, 0), 0, Vector4(48, 10, 48, 10))
	banner.skew = Vector2(-0.35, 0)
	_panel_type(t, "BannerPanel", banner)
	t.set_stylebox("panel", "Panel", panel(Color(NAVY_2, 0.9), RADIUS))
	# --- campos
	var slider_bg: StyleBoxFlat = panel(Color("#141420"), 3, Color(0, 0, 0, 0), 0, Vector4(0, 3, 0, 3))
	t.set_stylebox("slider", "HSlider", slider_bg)
	var fill: StyleBoxFlat = panel(RED, 3, Color(0, 0, 0, 0), 0, Vector4(0, 3, 0, 3))
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", panel(RED_2, 3, Color(0, 0, 0, 0), 0, Vector4(0, 3, 0, 3)))
	t.set_icon("grabber", "HSlider", _grabber_tex(RED, 26))
	t.set_icon("grabber_highlight", "HSlider", _grabber_tex(RED_2, 30))
	t.set_stylebox("focus", "HSlider", focus_box(4))
	t.set_stylebox("background", "ProgressBar", panel(Color(1, 1, 1, 0.14), 4, Color(0, 0, 0, 0), 0, Vector4.ZERO))
	t.set_stylebox("fill", "ProgressBar", panel(RED, 4, Color(0, 0, 0, 0), 0, Vector4.ZERO))
	# --- rolagem fina e discreta
	for sb_name: String in ["scroll", "scroll_focus"]:
		t.set_stylebox(sb_name, "VScrollBar", panel(Color(1, 1, 1, 0.06), 4, Color(0, 0, 0, 0), 0, Vector4(4, 0, 4, 0)))
		t.set_stylebox(sb_name, "HScrollBar", panel(Color(1, 1, 1, 0.06), 4, Color(0, 0, 0, 0), 0, Vector4(0, 4, 0, 4)))
	for g: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(g, "VScrollBar", panel(Color(LILAC_DARK, 0.7), 4, Color(0, 0, 0, 0), 0, Vector4(4, 4, 4, 4)))
		t.set_stylebox(g, "HScrollBar", panel(Color(LILAC_DARK, 0.7), 4, Color(0, 0, 0, 0), 0, Vector4(4, 4, 4, 4)))
	# --- linha de texto
	var le: StyleBoxFlat = panel(Color(NAVY, 0.8), 4, Color(LILAC_DARK, 0.5), 2, Vector4(12, 8, 12, 8))
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", focus_box(4))
	t.set_font_size("font_size", "LineEdit", 22)
	# --- tooltip
	t.set_stylebox("panel", "TooltipPanel", panel(Color(NAVY, 0.95), 4, Color(LILAC_DARK, 0.6), 1))
	return t


static func _grabber_tex(c: Color, size: int) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r: float = size * 0.5
	for y: int in size:
		for x: int in size:
			var dx: float = absf(x + 0.5 - r)
			var dy: float = absf(y + 0.5 - r)
			var inside: float = clampf(r - 1.0 - maxf(dx, dy) + 0.5, 0.0, 1.0)  # quadrado como na referência
			var edge: float = clampf(r - 4.0 - maxf(dx, dy) + 0.5, 0.0, 1.0)
			var col: Color = Color.WHITE.lerp(c, edge)
			col.a = inside
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


## Cor legível (preto/branco) sobre um fundo.
static func contrast(bg: Color) -> Color:
	return INK if bg.get_luminance() > 0.6 else WHITE
