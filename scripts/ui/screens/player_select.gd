extends UIScreen
## "ESCOLHA SEU JOGADOR" (docs/MODELOS_DO_DONO.md, referência referencias/telas/selecao_jogador.jpg): os 5 modelos
## do dono (ModelosDono — placeholders por enquanto) lado a lado no gramado do CT, cada um numa pose de vitrine
## (PlayerAnimator), todos com o mesmo uniforme; título gigante ao fundo, faixa com o título, destaque/zoom do
## selecionado, indicador de página, voltar e confirmar. Toque (tocar no jogador / setas) e controle (←/→, LB/RB, A, B).
##
## PONTO DE ENTRADA da Carreira de Jogador (Agente 8): o menu principal abre esta tela com
##   SceneRouter.goto("res://scenes/menus/player_select.tscn", {"next": "<cena seguinte>", "back": "<cena anterior>"})
## Ao confirmar, a escolha vai para `appearance.model_id` (1..5):
##   - GameState.session["new_player"]["appearance"]["model_id"]  (sempre — o criador de carreira lê daqui);
##   - GameState.career["player"]["appearance"]["model_id"]       (se já existir um jogador na carreira).
## Depois navega para payload.next (padrão: NEXT_DEFAULT, se existir; senão volta ao menu com aviso).

const SCENE := "res://scenes/menus/player_select.tscn"
const NEXT_DEFAULT := "res://scenes/career/player/player_creation.tscn"
const POSES: Array[String] = ["vitrine_bracos_tras", "vitrine_bracos_cruzados", "vitrine_bola", "vitrine_maos_cintura",
	"vitrine_relaxado"]
const SPACING := 1.45
## Uniforme único de apresentação (genérico, sem marca).
const KIT: Dictionary = {"primary": "#f2f2f4", "secondary": "#d0102c", "accent": "#d0102c", "pattern": "faixa_diagonal",
	"number": "", "name": "", "is_goalkeeper": false, "captain": false, "shorts": "#ededf0", "socks": "#f2f2f4", "collar": "v"}

var stage: MenuStage3D
var selected: int = 2              # índice 0..4 (começa no do meio)
var ring: MeshInstance3D
var name_label: Label
var sub_label: Label
var pages: HBoxContainer
var confirm_button: Button
var confirmed: bool = false


func _init() -> void:
	ghost_title = "Jogador"


func _build_backdrop() -> void:
	bg.visible = false
	stage = MenuStage3D.new()
	stage.name = "Stage"
	add_child(stage)
	stage.setup({"scenery": "ct_treino", "time_of_day": "tarde", "quality": 1})
	for i: int in ModelosDono.COUNT:
		stage.add_player(i + 1, KIT, Vector3((float(i) - 2.0) * SPACING, 0.0, 0.0), 0.0, POSES[i])
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.52
	tm.rings = 32
	ring.mesh = tm
	ring.scale = Vector3(1, 0.05, 1)
	ring.material_override = MaterialCache.emissive(Color(UITheme.RED, 1.0), 2.5)
	stage.world_root.add_child(ring)


func _build() -> void:
	if ghost:
		ghost.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	var top: HBoxContainer = UIKit.hbox(0)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 44
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(top)
	top.add_child(UIScreen.make_banner("Escolha seu jogador", 34))
	# setas laterais (toque)
	for d: int in [-1, 1]:
		var b: Button = UIKit.icon_button("left" if d < 0 else "right", 84, "DarkButton")
		b.name = "Prev" if d < 0 else "Next"
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void: select(selected + d))
		body.add_child(b)
		b.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT if d < 0 else Control.PRESET_CENTER_RIGHT)
	# rodapé: voltar · nome + páginas · confirmar
	var bar: HBoxContainer = make_bottom_bar()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -80
	body.add_child(bar)
	var mid: VBoxContainer = UIKit.vbox(6)
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_child(mid)
	bar.move_child(mid, 2)
	var card := PanelContainer.new()
	card.theme_type_variation = "GlassPanel"
	mid.add_child(card)
	var cv: VBoxContainer = UIKit.vbox(0)
	card.add_child(cv)
	name_label = UIKit.label("", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	name_label.custom_minimum_size = Vector2(380, 0)
	cv.add_child(name_label)
	sub_label = UIKit.label("", "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
	cv.add_child(sub_label)
	pages = UIKit.hbox(8)
	pages.alignment = BoxContainer.ALIGNMENT_CENTER
	mid.add_child(pages)
	for i: int in ModelosDono.COUNT:
		var p := ColorRect.new()
		p.custom_minimum_size = Vector2(44, 6)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pages.add_child(p)
	bar.add_child(UIKit.expand())
	confirm_button = UIKit.button("Confirmar", "PrimaryButton", "check", Vector2(300, 72))
	confirm_button.name = "ConfirmButton"
	confirm_button.pressed.connect(confirm)
	bar.add_child(confirm_button)
	select(selected, false)


func preferred_focus() -> Control:
	return confirm_button


func select(i: int, smooth: bool = true) -> void:
	selected = posmod(i, ModelosDono.COUNT)
	var x: float = (float(selected) - 2.0) * SPACING
	for k: int in stage.players.size():
		var av: PlayerAvatar = stage.players[k]
		var target_z: float = 0.55 if k == selected else 0.0    # o selecionado dá um passo à frente
		var tw: Tween = av.create_tween()
		tw.tween_property(av, "position:z", target_z, 0.35 if smooth else 0.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ring.position = Vector3(x, 0.02, 0.55)
	# câmera: plano geral levemente puxado para o selecionado (zoom)
	stage.aim_camera(Vector3(x * 0.45, 1.3, 7.4), Vector3(x * 0.6, 1.0, 0.0), 34.0, smooth)
	var inf: Dictionary = ModelosDono.info(selected + 1)
	name_label.text = str(inf["name"]).to_upper()
	sub_label.text = UIKit.tr_ui("Modelo %d de %d") % [selected + 1, ModelosDono.COUNT] if str(inf["nickname"]) == "" \
		else str(inf["nickname"])
	for k: int in pages.get_child_count():
		(pages.get_child(k) as ColorRect).color = UITheme.WHITE if k == selected else Color(1, 1, 1, 0.3)
	if smooth:
		AudioManager.play_ui("ui_click")


func confirm() -> void:
	if confirmed:
		return
	confirmed = true
	var id: int = selected + 1
	save_choice(id)
	AudioManager.play_ui("ui_confirm")
	# pequeno "pulo" de comemoração do escolhido
	if selected < stage.animators.size():
		stage.animators[selected].play("celebrate_punho_cerrado", {})
	UIToast.show_toast(self, UIKit.tr_ui("Jogador escolhido: %s") % str(ModelosDono.info(id)["name"]), "ok")
	var next: String = str(SceneRouter.payload.get("next", NEXT_DEFAULT))
	await get_tree().create_timer(0.6).timeout
	if SceneRouter.scene_exists(next):
		SceneRouter.goto(next, {"model_id": id})
	else:
		SceneRouter.goto(GameState.MAIN_MENU, {"toast": "A criação da carreira chega na próxima etapa (modelo %d salvo)." % id})
	confirmed = false


## Grava a escolha em appearance.model_id (ver cabeçalho). Estático: usado também pelos testes e pela Carreira.
static func save_choice(model_id: int) -> void:
	var id: int = ModelosDono.clamp_id(model_id)
	var np: Dictionary = GameState.session.get("new_player", {})
	var app: Dictionary = np.get("appearance", {})
	app["model_id"] = id
	np["appearance"] = app
	GameState.session["new_player"] = np
	if GameState.career.get("player") is Dictionary:
		var pl: Dictionary = GameState.career["player"]
		var app2: Dictionary = pl.get("appearance", {})
		app2["model_id"] = id
		pl["appearance"] = app2


func on_back() -> void:
	var back: String = str(SceneRouter.payload.get("back", GameState.MAIN_MENU))
	SceneRouter.goto(back if SceneRouter.scene_exists(back) else GameState.MAIN_MENU)


## ←/→ e LB/RB trocam o jogador (antes da navegação de foco dos botões do rodapé).
func _input(event: InputEvent) -> void:
	if UIDialog.open_count() > 0 or confirmed or not is_visible_in_tree():
		return
	var st: int = UIKit.tab_step(event)
	if st == 0:
		if event.is_action_pressed("ui_left", true):
			st = -1
		elif event.is_action_pressed("ui_right", true):
			st = 1
	if st != 0:
		select(selected + st)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if UIDialog.open_count() == 0 and not confirmed:
		if event.is_action_pressed("ui_accept") and get_viewport().gui_get_focus_owner() == null:
			confirm()
			get_viewport().set_input_as_handled()
			return
		# toque/clique num jogador seleciona; no já selecionado, confirma
		var pos: Vector2 = Vector2.INF
		if event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			pos = (event as InputEventMouseButton).position
		elif event is InputEventScreenTouch and event.pressed:
			pos = (event as InputEventScreenTouch).position
		if pos != Vector2.INF and pos.y > size.y * 0.2 and pos.y < size.y * 0.85:
			var best: int = -1
			var best_d: float = 1e9
			for k: int in stage.players.size():
				var sp: Vector2 = stage.to_screen(stage.players[k].global_position + Vector3(0, 1.0, 0))
				var d: float = absf(sp.x - pos.x)
				if d < best_d:
					best_d = d
					best = k
			if best >= 0 and best_d < size.x * 0.08:
				if best == selected:
					confirm()
				else:
					select(best)
				get_viewport().set_input_as_handled()
				return
	super(event)
