extends Node3D
## Lookdev de UM modelo do dono (Agente 3F): repouso em vários ângulos, close do rosto, poses do animador, LODs,
## e comparação lado a lado com o ARQUIVO ORIGINAL do dono (carregado direto do disco pelo GLTFDocument, cinza,
## sem passar pelo importador) — para conferir fidelidade de forma, pesos/deformações e regiões do uniforme.
## Args (DevTools):
##   --modelo=N                 1..5 (padrão 1)
##   --view=tres|frente|perfil|costas|34|rosto|lods|comparar|poses|uniformes
##   --anims=a,b,c              ações do animador para --view=poses (padrão: as 8 da conferência + extras)
##   --t=0.5                    instante (fração) das ações; −1 = no toque da bola
##   --kit=time|listras|goleiro|azul|verde|amarelo
##   --lod=0..2  --sem-normal  --sem-textura (cinza)  --wire
## Ex.: tools/screenshot.sh res://scenes/dev/jogador_dono_lookdev.tscn /tmp/x.png 6 1600x900 --view=rosto

const KITS: Dictionary = {
	"time": {"primary": "#c8102e", "secondary": "#ffffff", "accent": "#111111", "shorts": "#ffffff",
		"socks": "#c8102e", "boots": "#111111", "number": 10, "name": "DONO"},
	"azul": {"primary": "#1747b8", "secondary": "#ffffff", "accent": "#ffffff", "shorts": "#ffffff",
		"socks": "#1747b8", "boots": "#f2f2f2", "number": 9, "name": "AZUL"},
	"verde": {"primary": "#0d7a3a", "secondary": "#f7d117", "accent": "#f7d117", "shorts": "#ffffff",
		"socks": "#ffffff", "boots": "#f7d117", "number": 11, "name": "VERDE"},
	"amarelo": {"primary": "#f7d117", "secondary": "#0d7a3a", "accent": "#0d7a3a", "shorts": "#1747b8",
		"socks": "#ffffff", "boots": "#2bb7e8", "number": 10, "name": "AMARELO"},
	"listras": {"primary": "#111111", "secondary": "#ffffff", "accent": "#ffffff", "pattern": "listras_verticais",
		"shorts": "#111111", "socks": "#111111", "number": 7, "name": "LISTRAS"},
	"goleiro": {"primary": "#2bb7e8", "secondary": "#0c2a44", "accent": "#0c2a44", "is_goalkeeper": true,
		"gloves": "#f2d000", "number": 1, "name": "GOLEIRO"},
}
const POSES_PADRAO: Array = [
	["repouso", "", 0.0], ["corrida", "run", 0.3], ["chute", "shoot", -1.0], ["passe", "pass", -1.0],
	["cabeceio", "header_jump", -1.0], ["mergulho", "gk_dive_left", 0.5],
	["comemoração 1", "celebrate_salto_soco", 0.42], ["comemoração 2", "celebrate_coracao", 0.6],
]

var cam: Camera3D
var label: Label
var args: Dictionary = {}
var model_id: int = 1


func _ready() -> void:
	args = DevTools.args.duplicate() if DevTools else {}
	model_id = ModelosDono.clamp_id(int(args.get("modelo", 1)))
	if args.has("dir"):
		ModelosDono.search_dir = str(args["dir"]).trim_suffix("/") + "/"
		ModelosDono.clear_cache()
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.17, 0.19, 0.22)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.62, 0.66, 0.72)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-38), deg_to_rad(155), 0)
	key.light_energy = 1.35
	key.shadow_enabled = true
	add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation = Vector3(deg_to_rad(-15), deg_to_rad(-120), 0)
	fill.light_energy = 0.45
	fill.light_color = Color(0.8, 0.88, 1.0)
	add_child(fill)
	var rim := DirectionalLight3D.new()
	rim.rotation = Vector3(deg_to_rad(-25), deg_to_rad(10), 0)
	rim.light_energy = 0.6
	add_child(rim)
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	var ui := CanvasLayer.new()
	add_child(ui)
	label = Label.new()
	label.position = Vector2(12, 8)
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	ui.add_child(label)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.28, 0.42, 0.25)
	fm.roughness = 1.0
	fl.material_override = fm
	add_child(fl)
	_build(str(args.get("view", "tres")))


func _avatar(kit_id: String = "", lod: int = -1) -> PlayerAvatar:
	var k: Dictionary = KITS.get(kit_id if kit_id != "" else str(args.get("kit", "time")), KITS["time"])
	var av: PlayerAvatar = ModelosDono.build(model_id, k, lod if lod >= 0 else int(args.get("lod", 0)))
	_debug_material(av)
	return av


func _debug_material(av: PlayerAvatar) -> void:
	if av.owner_model == null:
		return
	if not (args.has("sem-normal") or args.has("sem-textura") or args.has("wire") or args.has("slot") or args.has("sem-albedo")):
		return
	var mesh: ArrayMesh = av.body.mesh
	for s: int in mesh.get_surface_count():
		var m: Material = mesh.surface_get_material(s)
		if m is ShaderMaterial:
			var dup: ShaderMaterial = m.duplicate()
			if args.has("sem-normal"):
				dup.set_shader_parameter("has_normal", false)
			if args.has("slot"):
				dup.set_shader_parameter("slot", int(args["slot"]))
			if args.has("sem-albedo"):
				dup.set_shader_parameter("albedo_tex", null)
			if args.has("sem-textura"):
				dup.set_shader_parameter("albedo_tex", null)
				dup.set_shader_parameter("tint_strength", 0.0)
			av.body.set_surface_override_material(s, dup)
	if args.has("wire"):
		get_viewport().debug_draw = Viewport.DEBUG_DRAW_WIREFRAME


## x em "coordenada de tela" (a câmera olha de −Z para +Z, então a tela cresce para −X).
func _place(av: Node3D, x: float, yaw: float = 0.0) -> void:
	add_child(av)
	av.position = Vector3(-x, 0, 0)
	av.rotation.y = yaw


func _frame(center: Vector3, height: float, width: float, from: Vector3) -> void:
	cam.fov = 28.0
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = vp.x / maxf(vp.y, 1.0)
	var half_v: float = deg_to_rad(cam.fov * 0.5)
	var half_h: float = atan(tan(half_v) * aspect)
	var dist: float = maxf((height * 0.5) / tan(half_v), (width * 0.5) / tan(half_h)) * 1.08
	cam.position = center + from.normalized() * dist
	cam.look_at(center, Vector3.UP)


func _build(view: String) -> void:
	var d: OwnerModelData = ModelosDono.owner_data(model_id)
	var info: String = "Modelo %d" % model_id
	if d != null and d.ok:
		info += " — %s | %.2f m | LOD %s tri%s" % [d.source.get_file(), d.height, str(d.lod_tris),
			(" | auto-rig de " + d.auto_rig_source) if d.auto_rig_source != "" else ""]
	match view:
		"tres":
			var names: Array[String] = ["frente", "perfil", "costas"]
			for i: int in 3:
				var av := _avatar()
				_place(av, (i - 1) * 1.0, [0.0, -PI * 0.5, PI][i])
				av.reset_pose()
			_frame(Vector3(0, 0.95, 0), 2.0, 3.0, Vector3(0, 0.05, -1))
			info += "\nrepouso (pose A do jogo): frente | perfil | costas"
		"frente", "perfil", "costas", "34":
			var av := _avatar()
			_place(av, 0.0, {"frente": 0.0, "perfil": -PI * 0.5, "costas": PI, "34": -0.6}[view])
			_frame(Vector3(0, 0.95, 0), 2.0, 1.2, Vector3(0, 0.05, -1))
		"rosto":
			for i: int in 3:
				var av := _avatar()
				_place(av, (i - 1) * 0.42, [0.0, -0.65, -PI * 0.5][i])
			var hy: float = d.joints[4].y + 0.1 if d != null and d.ok else 1.7
			_frame(Vector3(0, hy, 0), 0.42, 1.2, Vector3(0, 0.0, -1))
			info += "\nrosto: frente | 3/4 | perfil"
		"lods":
			for l: int in 3:
				var av := _avatar("", l)
				_place(av, (l - 1) * 1.0, -0.4)
			_frame(Vector3(0, 0.95, 0), 2.0, 3.0, Vector3(0, 0.05, -1))
			info += "\nLOD0 | LOD1 | LOD2"
		"uniformes":
			var ks: Array = ["time", "azul", "verde", "amarelo", "listras", "goleiro"]
			for i: int in ks.size():
				var av := _avatar(ks[i])
				_place(av, (i - (ks.size() - 1) * 0.5) * 0.85, -0.35)
			_frame(Vector3(0, 0.95, 0), 2.0, ks.size() * 0.85 + 0.2, Vector3(0, 0.05, -1))
			info += "\ncores do uniforme por time (mesma malha e material; cor por instância)"
		"comparar":
			_comparar(d)
			info += "\nesquerda: ARQUIVO ORIGINAL (%s, cinza, T)  |  direita: no jogo (LOD0 em T e na pose A)" % \
				(d.auto_rig_source if d != null else "?")
		"corrida":
			# corrida de costas, de lado e de frente (como na 3ª pessoa / transmissão), 2 fases cada
			var acts: Array = str(args.get("anims", "run")).split(",")
			var yaws: Array = [PI, -PI / 2.0, 0.0]
			var names: Array = ["costas", "lado", "frente"]
			var i: int = 0
			var tot: int = acts.size() * 6
			for a: String in acts:
				for yi: int in 3:
					for ph: float in [0.15, 0.6]:
						var av := _avatar()
						_place(av, (i - (tot - 1) * 0.5) * 1.05, yaws[yi])
						_pose(av, a, ph)
						var lb := Label3D.new()
						lb.text = "%s %s" % [a, names[yi]] if ph < 0.5 else ""
						lb.font_size = 40
						lb.pixel_size = 0.003
						lb.outline_size = 10
						lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
						lb.position = Vector3(av.position.x - 0.5, 2.15, 0)
						add_child(lb)
						i += 1
			_frame(Vector3(0, 1.0, 0), 2.4, tot * 1.05 + 0.3, Vector3(0, 0.1, -1))
		"poses":
			var list: Array = []
			if args.has("anims"):
				for a: String in str(args["anims"]).split(","):
					list.append([a, a, float(args.get("t", 0.5))])
			else:
				list = POSES_PADRAO
			var sp: float = 1.45
			for i: int in list.size():
				var av := _avatar()
				_place(av, (i - (list.size() - 1) * 0.5) * sp, float(args.get("yaw", -0.45)))
				_pose(av, str(list[i][1]), float(list[i][2]))
				var lb := Label3D.new()
				lb.text = str(list[i][0])
				lb.font_size = 44
				lb.pixel_size = 0.003
				lb.outline_size = 10
				lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				lb.position = Vector3(av.position.x, 2.2, 0)
				add_child(lb)
			_frame(Vector3(0, 1.0, 0), 2.5, list.size() * sp + 0.3, Vector3(0, 0.12, -1))
	label.text = info


## Original do dono lido do disco (sem importador) × modelo no jogo, mesmo enquadramento.
func _comparar(d: OwnerModelData) -> void:
	var src: String = ""
	if d != null:
		var js: Dictionary = ModelosDono.owner_json(model_id)
		src = ModelosDono.search_dir + str(js.get("arquivo", ""))
	var gl := GLTFDocument.new()
	var st := GLTFState.new()
	var orig: Node3D = null
	if src != "" and gl.append_from_file(ProjectSettings.globalize_path(src), st) == OK:
		orig = gl.generate_scene(st) as Node3D
	if orig != null:
		add_child(orig)
		var grey := StandardMaterial3D.new()
		grey.albedo_color = Color(0.78, 0.78, 0.78)
		grey.roughness = 0.7
		var aabb := AABB()
		var first: bool = true
		for mi: Node in orig.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = grey
			var bb: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			aabb = bb if first else aabb.merge(bb)
			first = false
		# mesma normalização do processador: frente −Z (o Meshy olha para +Z → 180°), pés no chão, 1,80 m
		var info: Dictionary = {}
		var ip: String = ModelosDono.search_dir + "processados/jogador_%d_info.json" % model_id
		if FileAccess.file_exists(ip):
			info = JSON.parse_string(FileAccess.get_file_as_string(ip))
		var norm: Dictionary = info.get("normalizacao", {})
		var sc: float = float(norm.get("escala", 1.8 / maxf(aabb.size.y, 0.01)))
		orig.rotation.y = deg_to_rad(float(norm.get("rotacao_y", 0.0)))
		orig.scale = Vector3.ONE * sc
		orig.position = Vector3(1.85, -aabb.position.y * sc, 0)
	# no jogo: mesma pose T do arquivo (esqueleto em repouso do arquivo = juntas processadas) e pose A do jogo
	var avT := _avatar()
	_place(avT, 0.15, 0.0)
	_pose_t(avT)
	var avA := _avatar()
	_place(avA, 1.75, 0.0)
	avA.reset_pose()
	_frame(Vector3(0, 0.95, 0), 2.1, 5.6, Vector3(0, 0.03, -1))


## Volta os braços para a pose T do arquivo (desfaz o encaixe na pose A) — só para a comparação visual.
func _pose_t(av: PlayerAvatar) -> void:
	var d: OwnerModelData = av.owner_model
	if d == null:
		return
	var info: Dictionary = {}
	var ip: String = ModelosDono.search_dir + "processados/jogador_%d_info.json" % model_id
	if FileAccess.file_exists(ip):
		info = JSON.parse_string(FileAccess.get_file_as_string(ip))
	var jt: Dictionary = info.get("juntas", {})
	if jt.is_empty():
		return
	for seg: Array in [["UpperArmL", "ForearmL"], ["ForearmL", "HandL"], ["UpperArmR", "ForearmR"],
			["ForearmR", "HandR"]]:
		var a: Vector3 = _v(jt[seg[0]])
		var b: Vector3 = _v(jt[seg[1]])
		var ia: int = PlayerAvatar.BONES.find(seg[0])
		var ib: int = PlayerAvatar.BONES.find(seg[1])
		var cur_dir: Vector3 = (av.skeleton.get_bone_global_pose(ib).origin - av.skeleton.get_bone_global_pose(ia).origin).normalized()
		var want: Vector3 = (b - a).normalized()
		var q := Quaternion(cur_dir, want)
		var gp: Transform3D = av.skeleton.get_bone_global_pose(ia)
		var parent_basis: Basis = av.skeleton.get_bone_global_pose(PlayerAvatar.PARENTS[ia]).basis
		var new_global: Basis = Basis(q) * gp.basis
		av.skeleton.set_bone_pose_rotation(ia, (parent_basis.inverse() * new_global).get_rotation_quaternion())


func _v(a: Variant) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


func _pose(av: PlayerAvatar, action: String, at: float) -> void:
	if action == "":
		av.reset_pose()
		return
	var an := PlayerAnimator.new()
	av.add_child(an)
	an.setup(av)
	an.manual_update = true
	an.extract_root_motion = true
	if action in ["run", "sprint", "walk"]:
		an.set_locomotion(Vector3(0, 0, {"run": -5.5, "sprint": -8.0, "walk": -1.5}[action]), action == "sprint", false)
		an.snap_locomotion()
		an.set_phase(at)
		an.advance(0.0)
		return
	var clip: AnimLibrary.Clip = AnimLibrary.get_clip(action)
	if clip == null:
		push_warning("lookdev: ação desconhecida %s" % action)
		return
	an.set_locomotion(Vector3.ZERO, false, false)
	an.snap_locomotion()
	an.play(action, {"loops": 0})
	var t: float = at * clip.duration if at >= 0.0 else (clip.contacts[0] if clip.contacts.size() > 0 else 0.4 * clip.duration)
	an.seek(t)
