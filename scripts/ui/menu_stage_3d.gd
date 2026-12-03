class_name MenuStage3D
extends SubViewportContainer
## Palco 3D para menus (splash, menu principal, escolha de jogador): SubViewport com mundo próprio, luz de estúdio,
## cenário opcional (estádio/CT do StadiumBuilder ou fundo transparente sobre a arte 2D), jogadores dos 5 modelos
## (ModelosDono) com PlayerAnimator em pose de vitrine e uma câmera com movimento suave.
##   var st := MenuStage3D.new(); add_child(st); st.setup({"scenery": "ct_treino", "time_of_day": "tarde"})
##   var av := st.add_player(1, kit, Vector3(0, 0, 0), 0.0, "vitrine_bracos_tras")
##   st.aim_camera(Vector3(0, 1.2, 6), Vector3(0, 1.0, 0), 30.0)   # posição, alvo, fov (move suave: smooth=true)
## A resolução interna segue a escala de renderização do Settings (stretch_shrink), e o mundo só existe enquanto
## a tela está aberta.

var viewport: SubViewport
var world_root: Node3D
var camera: Camera3D
var players: Array[PlayerAvatar] = []
var animators: Array[PlayerAnimator] = []
var _cam_pos: Vector3 = Vector3(0, 1.2, 6)
var _cam_look: Vector3 = Vector3(0, 1.0, 0)
var _cam_fov: float = 30.0
var _cur_look: Vector3 = Vector3(0, 1.0, 0)
var _sway: float = 0.0
var sway_amount: float = 0.04


func _init() -> void:
	stretch = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport = SubViewport.new()
	viewport.name = "Viewport"
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	world_root = Node3D.new()
	world_root.name = "World"
	viewport.add_child(world_root)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = _cam_fov
	world_root.add_child(camera)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	camera.current = true
	_apply_cam(1.0)


## opts: scenery ("" = só luzes, fundo transparente; "ct_treino", "arena_moderna", "estadio_classico"...),
## time_of_day, floor (bool: piso escuro refletivo no palco sem cenário), quality (0..2).
func setup(opts: Dictionary = {}) -> void:
	var scenery: String = str(opts.get("scenery", ""))
	var tod: String = str(opts.get("time_of_day", "tarde"))
	if scenery != "":
		viewport.transparent_bg = false
		var st: Node3D = StadiumBuilder.build({"type": scenery, "time_of_day": tod, "capacity": int(opts.get("capacity", 30000)),
			"crowd_density": float(opts.get("crowd", 0.6))}, int(opts.get("quality", 1)))
		st.name = "Scenery"
		world_root.add_child(st)
	else:
		var we := WorldEnvironment.new()
		var e := Environment.new()
		e.background_mode = Environment.BG_CLEAR_COLOR
		e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e.ambient_light_color = Color(0.5, 0.52, 0.75)
		e.ambient_light_energy = 0.35
		e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		e.tonemap_exposure = 1.05
		Settings.configure_environment(e)
		we.environment = e
		world_root.add_child(we)
		var key := DirectionalLight3D.new()
		key.rotation_degrees = Vector3(-38, 160, 0)
		key.light_energy = 1.15
		key.light_color = Color(1.0, 0.96, 0.9)
		world_root.add_child(key)
		Settings.configure_light(key)
		key.directional_shadow_max_distance = 25.0
		if bool(opts.get("floor", true)):
			var fl := MeshInstance3D.new()
			var pm := PlaneMesh.new()
			pm.size = Vector2(40, 40)
			fl.mesh = pm
			var fm := StandardMaterial3D.new()
			fm.albedo_color = Color(0.08, 0.09, 0.22)
			fm.roughness = 0.35
			fm.metallic = 0.3
			fl.material_override = fm
			world_root.add_child(fl)
	# luzes de contorno azul/lilás (estilo dos menus) — sem sombra, baratas
	for cfg: Array in [[Vector3(-12, 200, 0), Color(0.55, 0.6, 1.0), 0.6], [Vector3(-8, -30, 0), Color(1.0, 0.45, 0.6), 0.25]]:
		var rim := DirectionalLight3D.new()
		rim.rotation_degrees = cfg[0]
		rim.light_color = cfg[1]
		rim.light_energy = cfg[2]
		rim.shadow_enabled = false
		world_root.add_child(rim)


## Coloca um jogador do modelo `model_id` (1..5) em `pos`, virado para a câmera (yaw em rad) e em `pose`
## (clip do PlayerAnimator, ex. "vitrine_bracos_tras"; "" = parado respirando).
func add_player(model_id: int, kit: Dictionary, pos: Vector3, yaw: float = 0.0, pose: String = "", lod: int = 0) -> PlayerAvatar:
	var av: PlayerAvatar = ModelosDono.build(model_id, kit, lod)
	world_root.add_child(av)
	av.position = pos
	av.rotation.y = PI + yaw   # o avatar olha para −Z: girado, olha para +Z, onde fica a câmera do palco
	var an := PlayerAnimator.new()
	an.name = "Anim%d" % players.size()
	av.add_child(an)
	an.setup(av)
	an.show_ball_prop = true
	an.set_locomotion(Vector3.ZERO, false, false)
	if pose != "" and AnimLibrary.has(pose):
		an.play(pose, {"loops": 0})
	players.append(av)
	animators.append(an)
	return av


func aim_camera(pos: Vector3, look: Vector3, fov: float = 30.0, smooth: bool = true) -> void:
	_cam_pos = pos
	_cam_look = look
	_cam_fov = fov
	if not smooth:
		_cur_look = look
		_apply_cam(1.0)


func _apply_cam(k: float) -> void:
	var p: Vector3 = camera.position.lerp(_cam_pos, k) if k < 1.0 else _cam_pos
	_cur_look = _cur_look.lerp(_cam_look, k)
	camera.fov = lerpf(camera.fov, _cam_fov, k)
	var sway := Vector3(sin(_sway * 0.5), sin(_sway * 0.37) * 0.4, 0.0) * sway_amount
	camera.position = p
	var target: Vector3 = _cur_look + sway
	if (target - (p + sway)).length() > 0.01:
		camera.transform = Transform3D(Basis.looking_at(target - (p + sway), Vector3.UP), p + sway)
	camera.position = p


func _process(delta: float) -> void:
	_sway += delta
	_apply_cam(1.0 - exp(-delta * 4.0))
	for an: PlayerAnimator in animators:
		if is_instance_valid(an):
			an.look_at_target(camera.global_position + Vector3(0, -0.2, 0))


## Posição na TELA (coordenadas deste Control) de um ponto 3D.
func to_screen(world_pos: Vector3) -> Vector2:
	var vp_pos: Vector2 = camera.unproject_position(world_pos)
	var k: Vector2 = size / Vector2(viewport.size) if viewport.size.x > 0 else Vector2.ONE
	return vp_pos * k
