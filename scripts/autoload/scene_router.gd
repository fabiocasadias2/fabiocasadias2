extends CanvasLayer
## SceneRouter — troca de cenas com fade preto + tela de carregamento (autoload "SceneRouter").
##
##   SceneRouter.goto("res://scenes/match/match.tscn", {"qualquer": "coisa"})
##   SceneRouter.payload            -> Dictionary passado no último goto()
##   SceneRouter.scene_exists(path) -> bool   (para botões de telas ainda não criadas)
##   SceneRouter.goto_main_menu()
##
## SEMPRE troque de cena por aqui (nunca get_tree().change_scene_to_file direto): o smoke test
## bloqueia a navegação via `navigation_blocked` para testar cada cena isoladamente.

signal transition_started(path: String)
signal scene_changed(path: String)
signal transition_failed(path: String, reason: String)

const FADE_TIME := 0.22

## Dados para a próxima cena (lidos no _ready dela).
var payload: Dictionary = {}
## Caminho da cena atual (último goto bem-sucedido).
var current_path: String = ""
## Quando true, goto() só valida e registra (usado pelo smoke test).
var navigation_blocked: bool = false
## Último destino pedido enquanto bloqueado (para testes).
var last_blocked_request: String = ""

var _busy: bool = false
var _fade: ColorRect
var _loading_box: Control
var _loading_label: Label
var _progress: ProgressBar
var _tip_label: Label

const TIPS: Array[String] = [
	"Dica: segure o chute para carregar a força.",
	"Dica: o modo anti-enjoo deixa a câmera em primeira pessoa mais estável.",
	"Dica: na carreira, treinar bem aumenta a confiança do técnico.",
	"Dica: passe em profundidade é ótimo contra defesas adiantadas.",
	"Dica: ajuste gráficos em Configurações para ganhar desempenho no celular.",
]


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().set_auto_accept_quit(false)
	_build_ui()
	var cs: Node = get_tree().current_scene
	if cs:
		current_path = cs.scene_file_path


func _build_ui() -> void:
	_fade = ColorRect.new()
	_fade.name = "Fade"
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_fade)

	_loading_box = VBoxContainer.new()
	_loading_box.name = "Loading"
	_loading_box.anchor_left = 0.5
	_loading_box.anchor_right = 0.5
	_loading_box.anchor_top = 1.0
	_loading_box.anchor_bottom = 1.0
	_loading_box.offset_left = -260.0
	_loading_box.offset_right = 260.0
	_loading_box.offset_top = -170.0
	_loading_box.offset_bottom = -60.0
	_loading_box.add_theme_constant_override("separation", 12)
	_loading_box.visible = false
	add_child(_loading_box)

	_loading_label = Label.new()
	_loading_label.text = "CARREGANDO"
	_loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading_label.add_theme_font_size_override("font_size", 28)
	_loading_label.add_theme_color_override("font_color", Color("#f2c94c"))
	_loading_box.add_child(_loading_label)

	_progress = ProgressBar.new()
	_progress.min_value = 0.0
	_progress.max_value = 1.0
	_progress.show_percentage = false
	_progress.custom_minimum_size = Vector2(520, 14)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(1, 1, 1, 0.12)
	bg.set_corner_radius_all(7)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color("#f2c94c")
	fill.set_corner_radius_all(7)
	_progress.add_theme_stylebox_override("background", bg)
	_progress.add_theme_stylebox_override("fill", fill)
	_loading_box.add_child(_progress)

	_tip_label = Label.new()
	_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	_tip_label.add_theme_font_size_override("font_size", 16)
	_loading_box.add_child(_tip_label)


func is_busy() -> bool:
	return _busy


func scene_exists(path: String) -> bool:
	return path != "" and ResourceLoader.exists(path)


func goto_main_menu(p: Dictionary = {}) -> void:
	goto(GameState.MAIN_MENU, p)


## Troca para a cena `path` com fade e carregamento em thread. Retorna imediatamente.
func goto(path: String, new_payload: Dictionary = {}) -> void:
	if not scene_exists(path):
		push_warning("SceneRouter: cena inexistente '%s'" % path)
		transition_failed.emit(path, "missing")
		return
	if navigation_blocked:
		last_blocked_request = path
		print("[SceneRouter] navegação bloqueada (teste): ", path)
		return
	if _busy:
		push_warning("SceneRouter: transição em andamento, ignorando '%s'" % path)
		return
	_run_transition(path, new_payload)


func _run_transition(path: String, new_payload: Dictionary) -> void:
	_busy = true
	transition_started.emit(path)
	_fade.mouse_filter = Control.MOUSE_FILTER_STOP
	await _tween_fade(1.0)
	_tip_label.text = TIPS[randi() % TIPS.size()]
	_progress.value = 0.0
	_loading_box.visible = true

	var err: Error = ResourceLoader.load_threaded_request(path, "PackedScene", true)
	var packed: PackedScene = null
	if err == OK:
		var progress: Array = []
		while true:
			var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path, progress)
			if not progress.is_empty():
				_progress.value = maxf(_progress.value, float(progress[0]))
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				packed = ResourceLoader.load_threaded_get(path) as PackedScene
				break
			if status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				break
			await get_tree().process_frame
	else:
		packed = load(path) as PackedScene

	if packed == null:
		push_warning("SceneRouter: falha ao carregar '%s'" % path)
		_loading_box.visible = false
		await _tween_fade(0.0)
		_finish_fail(path)
		return

	_progress.value = 1.0
	payload = new_payload
	var change_err: Error = get_tree().change_scene_to_packed(packed)
	if change_err != OK:
		_loading_box.visible = false
		await _tween_fade(0.0)
		_finish_fail(path)
		return
	current_path = path
	# Espera a nova cena entrar e fazer o primeiro frame (evita "piscar" sem conteúdo).
	await get_tree().process_frame
	await get_tree().process_frame
	_loading_box.visible = false
	await _tween_fade(0.0)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false
	scene_changed.emit(path)


func _finish_fail(path: String) -> void:
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_busy = false
	transition_failed.emit(path, "load_failed")


func _tween_fade(target_alpha: float) -> void:
	var tw: Tween = create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(_fade, "color:a", target_alpha, FADE_TIME)
	await tw.finished


## Encerra o jogo de forma limpa (para o áudio, espera o AudioServer liberar e sai).
## Use SEMPRE isto em vez de get_tree().quit() direto.
func quit_game(exit_code: int = 0) -> void:
	var am: Node = get_node_or_null("/root/AudioManager")
	if am and am.has_method("prepare_quit"):
		am.call("prepare_quit")
	await get_tree().create_timer(0.12, true, false, true).timeout
	get_tree().quit(exit_code)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


## Recarrega a cena atual (mantém o payload).
func reload_current() -> void:
	if current_path != "":
		goto(current_path, payload)
