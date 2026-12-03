extends Node3D
## Vitrine de CONFERÊNCIA dos modelos do dono (Agente 3E; usada por tools/check_modelos_dono.sh).
## Duas fileiras com as mesmas 8 poses do animador: em cima o placeholder do contrato (referência), embaixo o
## modelo do dono adaptado — se os movimentos baterem, o retarget está certo.
##   poses: repouso, corrida, chute (no toque), passe (no toque), cabeceio, mergulho do goleiro, 2 comemorações
## Args (DevTools/--shot-payload):
##   --modelo=N            1..5 (padrão 1)
##   --dir=res://...       pasta dos arquivos (padrão assets/jogadores_dono/; testes: tests/fixtures/modelos_dono/)
##   --view=34|front|side|back   ângulo da câmera (padrão 34)
##   --kit=time            cores do uniforme: "time" (vermelho/branco), "listras", "goleiro", "arbitro"
##   --lod=0..2            nível de detalhe do modelo do dono
##   --so-dono             só a fileira do modelo do dono (maior)
## Ex.: tools/screenshot.sh res://scenes/dev/modelos_dono_preview.tscn /tmp/m.png 5 1920x1080 --modelo=1 \
##        --dir=res://tests/fixtures/modelos_dono/

const POSES: Array = [
	["repouso", "", 0.0],
	["corrida", "run", 0.3],
	["chute", "shoot", -1.0],
	["passe", "pass", -1.0],
	["cabeceio", "header_jump", -1.0],
	["mergulho (goleiro)", "gk_dive_left", 0.5],
	["comemoração 1", "celebrate_salto_soco", 0.42],
	["comemoração 2", "celebrate_coracao", 0.6],
]
const KITS: Dictionary = {
	"time": {"primary": "#c8102e", "secondary": "#ffffff", "accent": "#111111", "number": 10, "name": "DONO"},
	"listras": {"primary": "#111111", "secondary": "#ffffff", "accent": "#ffffff", "pattern": "listras_verticais",
		"number": 7, "name": "LISTRAS"},
	"goleiro": {"primary": "#2bb7e8", "secondary": "#0c2a44", "accent": "#0c2a44", "is_goalkeeper": true,
		"gloves": "#f2d000", "number": 1, "name": "GOLEIRO"},
	"arbitro": {"outfit": "referee", "primary": "#151515", "secondary": "#f2d000", "accent": "#f2d000",
		"shorts": "#151515", "socks": "#151515", "number": ""},
}

var cam: Camera3D
var label: Label
var content: Node3D
var model_id: int = 1


func _ready() -> void:
	var args: Dictionary = DevTools.args.duplicate() if DevTools else {}
	var pl: Dictionary = SceneRouter.payload if SceneRouter.payload is Dictionary else {}
	for k: Variant in pl:
		if not args.has(k):
			args[k] = pl[k]
	model_id = ModelosDono.clamp_id(int(args.get("modelo", 1)))
	if args.has("dir"):
		ModelosDono.search_dir = str(args["dir"]).trim_suffix("/") + "/"
		ModelosDono.clear_cache()
	var env := WorldEnvironment.new()
	env.environment = StadiumBuilder.make_environment("dia", false)
	add_child(env)
	add_child(StadiumBuilder.make_sun("dia"))
	cam = Camera3D.new()
	add_child(cam)
	cam.current = true
	var ui := CanvasLayer.new()
	add_child(ui)
	label = Label.new()
	label.position = Vector2(12, 8)
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	ui.add_child(label)
	_build(str(args.get("view", "34")), str(args.get("kit", "time")), int(args.get("lod", 0)), args.has("so-dono"))


func _build(view: String, kit_id: String, lod: int, only_owner: bool) -> void:
	content = Node3D.new()
	add_child(content)
	var floor_d := MeshUtil.new_data()
	MeshUtil.plane(floor_d, Vector3.ZERO, Vector2(60, 60), Color(0.3, 0.5, 0.27))
	var fl := MeshInstance3D.new()
	fl.mesh = floor_d.commit()
	fl.material_override = MaterialCache.vertex_color()
	content.add_child(fl)
	var kit: Dictionary = KITS.get(kit_id, KITS["time"])
	var has_owner: bool = ModelosDono.has_owner_file(model_id)
	var d: OwnerModelData = ModelosDono.owner_data(model_id) if has_owner else null
	var rows: Array = []
	if not only_owner:
		rows.append({"title": "placeholder (contrato)", "owner": false, "z": -1.6})
	rows.append({"title": "modelo do dono", "owner": true, "z": 0.0 if only_owner else 1.6})
	var spacing: float = 1.55
	for row: Dictionary in rows:
		for i: int in POSES.size():
			var pose: Array = POSES[i]
			var av: PlayerAvatar
			if bool(row["owner"]):
				av = ModelosDono.build(model_id, kit, lod)
			else:
				av = PlayerAvatar.new()
				av.build(ModelosDono.appearance(model_id), kit, 0)
			content.add_child(av)
			av.position = Vector3((i - (POSES.size() - 1) * 0.5) * spacing, 0, float(row["z"]))
			if view == "back":
				av.rotation.y = PI
			_pose(av, str(pose[1]), float(pose[2]))
			if bool(row["owner"]) or rows.size() == 1 or true:
				var lb := Label3D.new()
				lb.text = str(pose[0]) if float(row["z"]) <= 0.0 or rows.size() == 1 else ""
				lb.font_size = 40
				lb.pixel_size = 0.0035
				lb.outline_size = 10
				lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				lb.position = av.position + Vector3(0, 2.15, 0)
				if lb.text != "":
					content.add_child(lb)
				else:
					lb.free()
	var width: float = POSES.size() * spacing
	cam.fov = 30.0
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = vp.x / maxf(vp.y, 1.0)
	var half_h: float = atan(tan(deg_to_rad(cam.fov * 0.5)) * aspect)
	var dist: float = (width * 0.5 + 0.4) / tan(half_h)
	var center := Vector3(0, 0, 0.0 if only_owner else 0.0)
	match view:
		"side":
			cam.position = center + Vector3(dist, 1.3, 0.0)
		"front", "back":
			cam.position = center + Vector3(0.0, 1.6, -dist)
		_:
			cam.position = center + Vector3(dist * 0.18, 2.2, -dist)
	cam.look_at(center + Vector3(0, 0.95, 0.6 if not only_owner else 0.0), Vector3.UP)
	var txt: String = "Modelo %d — " % model_id
	if d == null:
		txt += "SEM ARQUIVO em %s (as duas fileiras são o placeholder)" % ModelosDono.search_dir
	elif not d.ok:
		txt += "ERRO: %s (fileira de baixo = placeholder)" % "; ".join(d.errors)
	else:
		txt += "%s | %s | altura %.2f m | LOD%d %d tri | %s" % [d.source.get_file(), d.convention, d.height, lod,
			d.lod_tris[clampi(lod, 0, 2)], d.orientation]
	txt += "\nem cima: placeholder do contrato  |  embaixo: modelo do dono (mesmas ações do animador)" if not only_owner else ""
	label.text = txt


## Congela a pose: repouso (sem animador), locomoção numa fase, ou ação num instante (−1 = no toque na bola).
func _pose(av: PlayerAvatar, action: String, at: float) -> void:
	if action == "":
		av.reset_pose()
		return
	var an := PlayerAnimator.new()
	av.add_child(an)
	an.setup(av)
	an.manual_update = true
	an.extract_root_motion = true
	if action == "run":
		an.set_locomotion(Vector3(0, 0, -5.5), false, false)
		an.snap_locomotion()
		an.set_phase(at)
		an.advance(0.0)
		return
	var clip: AnimLibrary.Clip = AnimLibrary.get_clip(action)
	an.set_locomotion(Vector3.ZERO, false, false)
	an.snap_locomotion()
	an.play(action, {"loops": 0})
	var t: float = at * clip.duration if at >= 0.0 else (clip.contacts[0] if clip.contacts.size() > 0 else 0.4 * clip.duration)
	an.seek(t)
