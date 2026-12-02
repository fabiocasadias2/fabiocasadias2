class_name CinematicPlayer
extends Node
## Toca um CinematicTrack numa Camera3D (Agente 6). Usado pelo CameraRig na partida e, fora dela, por qualquer
## cena (carreira, apresentação, filme da infância):
##   var cp := CinematicPlayer.new(); add_child(cp)
##   cp.setup(minha_camera)                    # cria a camada 2D (faixas, fade, legenda) se `with_overlay`
##   cp.play(CinematicLibrary.signing(...))    # sinal finished(skipped) no fim; skip() pula
## `skippable`: toque na tela / clique / ui_accept / Passe pulam (a cena decide o que fazer em `finished`).
## `manual = true`: quem chama avança com advance(dt) e lê `track.out_*` (o CameraRig faz assim para mesclar).

signal finished(skipped: bool)
signal shot_changed(index: int, shot: CinematicTrack.Shot)

var camera: Camera3D = null
var overlay: CameraOverlay = null
var track: CinematicTrack = null
var playing: bool = false
var time: float = 0.0
var speed: float = 1.0
var skippable: bool = true
var manual: bool = false
var _shot_i: int = -1
var _skip_req: bool = false
var _own_overlay: bool = false


func setup(cam: Camera3D, with_overlay: bool = true, p_overlay: CameraOverlay = null) -> void:
	camera = cam
	name = "CinematicPlayer"
	if p_overlay != null:
		overlay = p_overlay
	elif with_overlay and overlay == null:
		overlay = CameraOverlay.new()
		add_child(overlay)
		_own_overlay = true


func play(t: CinematicTrack, p_skippable: bool = true) -> void:
	if t == null or t.is_empty():
		finished.emit(false)
		return
	track = t
	time = 0.0
	playing = true
	skippable = p_skippable
	_shot_i = -1
	_skip_req = false
	advance(0.0)


func stop() -> void:
	if not playing:
		return
	playing = false
	_clear_overlay()


func skip() -> void:
	if playing:
		_skip_req = true


func duration() -> float:
	return track.total_duration() if track else 0.0


func progress() -> float:
	var d: float = duration()
	return clampf(time / d, 0.0, 1.0) if d > 0.0 else 1.0


func current_shot_index() -> int:
	return _shot_i


func _unhandled_input(ev: InputEvent) -> void:
	if not playing or not skippable or manual:
		return
	if (ev is InputEventScreenTouch and (ev as InputEventScreenTouch).pressed) \
			or (ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed) \
			or ev.is_action_pressed("ui_accept") or ev.is_action_pressed("ui_cancel"):
		_skip_req = true


func _process(delta: float) -> void:
	if manual or not playing:
		return
	if skippable and InputHub.just_pressed("pass"):
		_skip_req = true
	advance(delta)


## Avança a linha do tempo; devolve false quando terminou. Aplica na câmera se não for manual.
func advance(delta: float) -> bool:
	if not playing or track == null:
		return false
	if _skip_req:
		_finish(true)
		return false
	time += delta * speed
	var dur: float = track.total_duration()
	track.sample(minf(time, dur))
	if track.out_index != _shot_i:
		_shot_i = track.out_index
		var s: CinematicTrack.Shot = track.shots[_shot_i]
		if s.callback.is_valid():
			s.callback.call()
		if overlay != null:
			overlay.set_caption(s.caption, s.sub_caption)
		shot_changed.emit(_shot_i, s)
	if overlay != null:
		overlay.letterbox = track.out_letterbox
		overlay.fade = track.out_fade
		if _own_overlay:
			overlay.process_overlay(delta)
	if not manual and camera != null:
		apply_to(camera, track)
	if time >= dur:
		_finish(false)
		return false
	return true


static func apply_to(cam: Camera3D, t: CinematicTrack) -> void:
	cam.global_transform = look_transform(t.out_pos, t.out_look, t.out_roll)
	cam.fov = clampf(t.out_fov, 10.0, 120.0)


static func look_transform(p: Vector3, look: Vector3, roll: float = 0.0) -> Transform3D:
	var d: Vector3 = look - p
	if d.length_squared() < 0.000001:
		d = Vector3(0, 0, -1)
	var up: Vector3 = Vector3.UP
	if absf(d.normalized().dot(up)) > 0.995:
		up = Vector3(0, 0, -1)
	var b: Basis = Basis.looking_at(d, up)
	if absf(roll) > 0.0001:
		b = b * Basis(Vector3(0, 0, 1), roll)
	return Transform3D(b, p)


func _finish(skipped: bool) -> void:
	playing = false
	_clear_overlay()
	finished.emit(skipped)


func _clear_overlay() -> void:
	if overlay != null:
		overlay.letterbox = 0.0
		overlay.fade = 0.0
		overlay.set_caption("")
		if _own_overlay:
			overlay.process_overlay(0.0)
