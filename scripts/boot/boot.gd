extends Control
## Splash inicial (tela_1): três jogadores dos modelos do dono no gramado do estádio (palco 3D), bloco diagonal azul
## à direita com o título "RUMO AO ESTRELATO" e o indicador de carregamento. Aplica Settings e segue para o menu
## principal. Toque/clique/tecla pula a espera.

const NEXT_SCENE := "res://scenes/menus/main_menu.tscn"
const SPLASH_TIME := 2.4
## Uniforme de apresentação (genérico, sem marca): azul-claro com detalhe branco; goleiro em verde-água.
const KIT: Dictionary = {"primary": "#6fb4ea", "secondary": "#ffffff", "accent": "#ffffff", "pattern": "liso",
	"number": "", "name": "", "is_goalkeeper": false, "captain": false, "shorts": "#ffffff", "socks": "#6fb4ea", "collar": "redondo"}
const KIT_GK: Dictionary = {"primary": "#1f9aa0", "secondary": "#0d5e63", "accent": "#0d5e63", "pattern": "liso",
	"number": "", "name": "", "is_goalkeeper": true, "captain": false, "shorts": "#12686d", "socks": "#1f9aa0", "collar": "v"}

var stage: MenuStage3D
var _overlay: UIBackground
var _title_box: VBoxContainer
var _spinner: UISpinner
var _hint: Label
var _elapsed: float = 0.0
var _leaving: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UITheme.get_theme()
	Settings.apply_graphics()
	TranslationServer.set_locale(str(Settings.get_value("game", "language", "pt_BR")))   # textos via tr() / assets/i18n/ui.csv
	_build()
	_animate_in()


func _build() -> void:
	var base := UIBackground.new()
	base.style = "menu"
	add_child(base)
	stage = MenuStage3D.new()
	stage.name = "Stage"
	add_child(stage)
	stage.setup({"scenery": "arena_moderna", "time_of_day": "noite", "quality": 1, "crowd": 0.8})
	stage.add_player(2, KIT_GK, Vector3(-1.05, 0, -0.35), 0.25, "vitrine_bracos_cruzados")
	stage.add_player(3, KIT, Vector3(0.45, 0, -0.35), -0.2, "vitrine_maos_cintura")
	stage.add_player(1, KIT, Vector3(-0.3, 0, 0.45), 0.05, "vitrine_bracos_tras")
	stage.sway_amount = 0.06
	stage.aim_camera(Vector3(1.4, 1.4, 5.4), Vector3(1.4, 1.15, 0.0), 40.0, false)
	_overlay = UIBackground.new()
	_overlay.style = "splash_overlay"
	add_child(_overlay)
	# título à direita, sobre o bloco azul
	var right := Control.new()
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(right)
	right.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	right.anchor_left = 0.62
	_title_box = UIKit.vbox(0)
	_title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_child(_title_box)
	_title_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for t: Array in [["RUMO AO", 64], ["ESTRELATO", 92]]:
		var l: Label = UIKit.label(str(t[0]), "TitleLabel")
		l.add_theme_font_override("font", UITheme.font_title())
		# em 16:9 a coluna da direita é estreita: título menor para "ESTRELATO" não cortar
		var narrow: bool = get_viewport().get_visible_rect().size.x < 1500.0
		l.add_theme_font_size_override("font_size", int(float(t[1]) * (0.72 if narrow else 1.0)))
		l.add_theme_color_override("font_color", UITheme.WHITE)
		_title_box.add_child(l)
	var sub: Label = UIKit.label("Do campinho de terra ao topo do mundo", "SmallLabel")
	sub.add_theme_font_size_override("font_size", 20)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	_title_box.add_child(sub)
	_title_box.add_child(UIKit.vsep(60))
	var sp_row: HBoxContainer = UIKit.hbox(0)
	sp_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_title_box.add_child(sp_row)
	sp_row.add_child(UIKit.hsep(150))
	_spinner = UISpinner.new()
	_spinner.custom_minimum_size = Vector2(72, 72)
	sp_row.add_child(_spinner)
	_hint = UIKit.label("Carregando...", "SmallLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -320
	_hint.offset_top = -56
	_hint.offset_right = -40
	_hint.offset_bottom = -24


func _animate_in() -> void:
	# só desliza (sem esmaecer): o título fica legível desde o 1º quadro, mesmo se o carregamento demorar
	var end: Vector2 = _title_box.position
	_title_box.position = end + Vector2(80, 0)
	_title_box.create_tween().tween_property(_title_box, "position", end, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	stage.aim_camera(Vector3(1.2, 1.35, 5.0), Vector3(1.2, 1.15, 0.0), 40.0, true)


func _process(delta: float) -> void:
	_elapsed += delta
	_hint.modulate.a = 0.55 + 0.45 * sin(_elapsed * 4.0)
	if _elapsed >= SPLASH_TIME:
		_leave()


func _unhandled_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey \
		or event is InputEventJoypadButton) and event.is_pressed()
	if pressed and _elapsed > 0.4:
		_leave()


func _leave() -> void:
	if _leaving:
		return
	_leaving = true
	_hint.text = ""
	SceneRouter.goto(NEXT_SCENE)
