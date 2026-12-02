extends Node
## InputHub — entrada unificada (autoload "InputHub"). TODA a jogabilidade lê daqui.
##
## Leitura (a cada frame):
##   InputHub.move            Vector2 -1..1 (x = direita, y = frente), já com deadzone
##   InputHub.look            Vector2 em RADIANOS por frame (x = guinada/direita, y = arfagem/cima),
##                            já com sensibilidade e inverter-Y aplicados
##   InputHub.is_pressed(a) / just_pressed(a) / just_released(a) / charge(a) -> 0..1
##   InputHub.skill_gesture   String (drible selecionado)
##   InputHub.active_scheme   "toque" | "controle" | "teclado"
## just_pressed/just_released funcionam tanto em _process quanto em _physics_process
## (cada contexto tem seu próprio estado, como o Input do Godot). charge(a) cresce enquanto a ação
## está pressionada (tempo = Settings controls/charge_time) e no frame do just_released ainda
## devolve a carga final — leia a força do chute no just_released("shoot").
##
## HUD de toque (agente UI):
##   set_virtual_move(v), press_virtual(a), release_virtual(a), add_virtual_look(delta_pixels),
##   set_skill_gesture(nome)
## Partida:
##   set_mouse_look(true/false)   captura o mouse só durante a partida (e só no esquema teclado)
##   vibrate(fraco, forte, segundos)

signal scheme_changed(scheme: String)
signal skill_gesture_changed(gesture: String)
signal action_pressed(action: String)
signal action_released(action: String)

const ACTIONS: Array[String] = [
	"sprint", "pass", "through_pass", "lob_pass", "shoot", "skill", "switch_player", "tackle",
	"slide_tackle", "pressure", "jockey", "call_pass", "celebrate", "pause", "camera_toggle",
	"gk_dive", "gk_rush",
]
const SKILL_GESTURES: Array[String] = [
	"pedalada", "elastico", "chapeu", "caneta", "roleta", "corte", "arrancada", "lambreta", "finta_corpo", "puxada",
]
## Radianos por pixel de mouse (sensibilidade 1.0).
const MOUSE_FACTOR := 0.0025
## Radianos por segundo com o analógico direito no máximo (sensibilidade 1.0).
const STICK_SPEED := 2.8
## Radianos por pixel arrastado na área de câmera do HUD de toque.
const TOUCH_FACTOR := 0.005

var move: Vector2 = Vector2.ZERO
var look: Vector2 = Vector2.ZERO
var skill_gesture: String = "pedalada"
var active_scheme: String = "teclado"
## Quando false, move/look/ações ficam zerados (ex.: menus de pausa, cutscenes).
var gameplay_enabled: bool = true

var _virtual_move: Vector2 = Vector2.ZERO
var _virtual_down: Dictionary = {}
var _mouse_accum: Vector2 = Vector2.ZERO
var _touch_look_accum: Vector2 = Vector2.ZERO
var _mouse_look_requested: bool = false
var _is_mobile: bool = false
## Estados separados para _process (idle) e _physics_process (phys).
var _views: Dictionary = {}
## Toques virtuais muito curtos (press+release no mesmo frame) ficam "presos" até cada contexto ver.
var _latch: Dictionary = {"idle": {}, "phys": {}}


func _init() -> void:
	_is_mobile = OS.has_feature("mobile") or OS.get_name() in ["Android", "iOS"]
	for view_name: String in ["idle", "phys"]:
		_views[view_name] = {"down": {}, "just_down": {}, "just_up": {}, "hold": {}, "last_charge": {}}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -1000
	process_physics_priority = -1000
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	Settings.changed.connect(_on_settings_changed)
	if _is_mobile:
		active_scheme = "toque"
	elif not Input.get_connected_joypads().is_empty():
		active_scheme = "controle"
	refresh_scheme()


# -------------------------------------------------------------------------------- Leitura

func is_pressed(action: String) -> bool:
	return bool(_view()["down"].get(action, false))


func just_pressed(action: String) -> bool:
	return bool(_view()["just_down"].get(action, false))


func just_released(action: String) -> bool:
	return bool(_view()["just_up"].get(action, false))


## Carga 0..1 da ação (tempo segurando / charge_time). No frame do just_released devolve a carga final.
func charge(action: String) -> float:
	var v: Dictionary = _view()
	if bool(v["down"].get(action, false)):
		return _charge_from_hold(float(v["hold"].get(action, 0.0)))
	if bool(v["just_up"].get(action, false)):
		return float(v["last_charge"].get(action, 0.0))
	return 0.0


## Tempo (s) que a ação está pressionada.
func hold_time(action: String) -> float:
	return float(_view()["hold"].get(action, 0.0))


func _view() -> Dictionary:
	return _views["phys"] if Engine.is_in_physics_frame() else _views["idle"]


func _charge_from_hold(t: float) -> float:
	var ct: float = maxf(float(Settings.get_value("controls", "charge_time", 1.0)), 0.05)
	return clampf(t / ct, 0.0, 1.0)


# -------------------------------------------------------------------------------- HUD de toque

func set_virtual_move(v: Vector2) -> void:
	_virtual_move = v.limit_length(1.0)
	if v.length_squared() > 0.0001:
		_set_scheme_auto("toque")


func press_virtual(action: String) -> void:
	_virtual_down[action] = true
	_latch["idle"][action] = true
	_latch["phys"][action] = true
	_set_scheme_auto("toque")


func release_virtual(action: String) -> void:
	_virtual_down.erase(action)


func release_all_virtual() -> void:
	_virtual_down.clear()
	_virtual_move = Vector2.ZERO


## Delta em pixels arrastados na área de câmera.
func add_virtual_look(delta: Vector2) -> void:
	_touch_look_accum += delta
	_set_scheme_auto("toque")


func set_skill_gesture(gesture: String) -> void:
	if gesture == skill_gesture or not gesture in SKILL_GESTURES:
		return
	skill_gesture = gesture
	skill_gesture_changed.emit(gesture)


# -------------------------------------------------------------------------------- Mouse / vibração

## Pede captura do mouse para olhar (true durante a partida). A captura só acontece no esquema teclado.
func set_mouse_look(enabled: bool) -> void:
	_mouse_look_requested = enabled
	_update_mouse_mode()


func is_mouse_captured() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func _update_mouse_mode() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var want: bool = _mouse_look_requested and active_scheme == "teclado" and not _is_mobile
	var target: Input.MouseMode = Input.MOUSE_MODE_CAPTURED if want else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != target:
		Input.mouse_mode = target


func vibrate(weak: float, strong: float, duration: float) -> void:
	if not bool(Settings.get_value("controls", "vibration", true)):
		return
	if active_scheme == "controle":
		for id: int in Input.get_connected_joypads():
			Input.start_joy_vibration(id, clampf(weak, 0.0, 1.0), clampf(strong, 0.0, 1.0), duration)
	elif _is_mobile:
		Input.vibrate_handheld(int(duration * 1000.0), clampf(maxf(weak, strong), 0.0, 1.0))


# -------------------------------------------------------------------------------- Esquema ativo

## Reaplica o esquema forçado em Settings (controls/scheme) ou mantém a detecção automática.
func refresh_scheme() -> void:
	var forced: String = str(Settings.get_value("controls", "scheme", "auto"))
	if forced in ["toque", "controle", "teclado"]:
		_apply_scheme(forced)
	else:
		_apply_scheme(active_scheme, true)


func _set_scheme_auto(scheme: String) -> void:
	if str(Settings.get_value("controls", "scheme", "auto")) != "auto":
		return
	_apply_scheme(scheme)


func _apply_scheme(scheme: String, force_emit: bool = false) -> void:
	if scheme == active_scheme and not force_emit:
		return
	active_scheme = scheme
	_update_mouse_mode()
	scheme_changed.emit(scheme)


func _on_settings_changed(section: String, key: String) -> void:
	if section == "controls" and (key == "scheme" or key == ""):
		refresh_scheme()


func _on_joy_connection_changed(_device: int, connected: bool) -> void:
	if connected:
		_set_scheme_auto("controle")
	elif Input.get_connected_joypads().is_empty() and active_scheme == "controle":
		_set_scheme_auto("toque" if _is_mobile else "teclado")


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if is_mouse_captured():
			_mouse_accum += mm.relative
		if mm.relative.length() > 3.0:
			_set_scheme_auto("teclado")
	elif event is InputEventMouseButton:
		if event.device != InputEvent.DEVICE_ID_EMULATION and event.pressed:
			_set_scheme_auto("teclado")
	elif event is InputEventKey:
		var k: InputEventKey = event
		if k.pressed and not k.echo:
			_set_scheme_auto("teclado")
			# Teclas 1..0 escolhem o drible no teclado.
			var idx: int = k.physical_keycode - KEY_1
			if k.physical_keycode == KEY_0:
				idx = 9
			if idx >= 0 and idx < SKILL_GESTURES.size():
				set_skill_gesture(SKILL_GESTURES[idx])
	elif event is InputEventJoypadButton:
		if event.pressed:
			_set_scheme_auto("controle")
	elif event is InputEventJoypadMotion:
		if absf((event as InputEventJoypadMotion).axis_value) > 0.5:
			_set_scheme_auto("controle")
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			_set_scheme_auto("toque")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		release_all_virtual()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_update_mouse_mode()


# -------------------------------------------------------------------------------- Atualização

func _process(delta: float) -> void:
	_update_axes(delta)
	_update_actions("idle", delta)


func _physics_process(delta: float) -> void:
	_update_actions("phys", delta)


func _deadzone() -> float:
	return clampf(float(Settings.get_value("controls", "deadzone", 0.2)), 0.0, 0.9)


func _update_axes(delta: float) -> void:
	if not gameplay_enabled:
		move = Vector2.ZERO
		look = Vector2.ZERO
		_mouse_accum = Vector2.ZERO
		_touch_look_accum = Vector2.ZERO
		return
	var dz: float = _deadzone()
	var m: Vector2 = Input.get_vector("move_left", "move_right", "move_back", "move_forward", dz)
	if _virtual_move.length() > m.length():
		m = _virtual_move
	move = m.limit_length(1.0)

	var sens: float = clampf(float(Settings.get_value("camera", "sensitivity", 1.0)), 0.1, 3.0)
	# Convenção: look.x > 0 = virar para a direita; look.y > 0 = olhar para cima.
	var l: Vector2 = Vector2(_mouse_accum.x, -_mouse_accum.y) * MOUSE_FACTOR
	l += Vector2(_touch_look_accum.x, -_touch_look_accum.y) * TOUCH_FACTOR
	var stick: Vector2 = Input.get_vector("look_left", "look_right", "look_down", "look_up", dz)
	# Com o botão de drible segurado no controle, o analógico direito escolhe o drible (não gira a câmera).
	if active_scheme == "controle" and Input.is_action_pressed("skill") and stick.length() > 0.6:
		_select_gesture_from_stick(stick)
	else:
		l += stick * STICK_SPEED * delta
	l *= sens
	# sensibilidade por eixo (Agente 6: Settings camera/sensitivity_x, sensitivity_y)
	l.x *= clampf(float(Settings.get_value("camera", "sensitivity_x", 1.0)), 0.1, 3.0)
	l.y *= clampf(float(Settings.get_value("camera", "sensitivity_y", 1.0)), 0.1, 3.0)
	if bool(Settings.get_value("camera", "invert_y", false)):
		l.y = -l.y
	look = l
	_mouse_accum = Vector2.ZERO
	_touch_look_accum = Vector2.ZERO


func _select_gesture_from_stick(stick: Vector2) -> void:
	# 8 direções -> 8 primeiros dribles; os dois últimos ficam para o HUD/teclado.
	var ang: float = fposmod(stick.angle(), TAU)
	var sector: int = int(round(ang / (TAU / 8.0))) % 8
	set_skill_gesture(SKILL_GESTURES[sector])


func _update_actions(view_name: String, delta: float) -> void:
	var v: Dictionary = _views[view_name]
	var latch: Dictionary = _latch[view_name]
	for a: String in ACTIONS:
		var real: bool = InputMap.has_action(a) and Input.is_action_pressed(a)
		var now: bool = gameplay_enabled and (real or _virtual_down.has(a) or latch.has(a))
		var was: bool = bool(v["down"].get(a, false))
		v["just_down"][a] = now and not was
		v["just_up"][a] = was and not now
		if now:
			v["hold"][a] = (float(v["hold"].get(a, 0.0)) + delta) if was else 0.0
			v["last_charge"][a] = _charge_from_hold(float(v["hold"][a]))
		elif was:
			v["hold"][a] = 0.0
		v["down"][a] = now
		if view_name == "idle":
			if now and not was:
				action_pressed.emit(a)
			elif was and not now:
				action_released.emit(a)
	latch.clear()
