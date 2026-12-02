extends Node3D
## Vitrine de animações (Animador).
##   Grade (padrão): avatares executando cada animação de uma categoria em laço, com rótulo.
##     --cat=<categoria>   locomocao | jogador | goleiro | drible | comemoracao | arbitro | banco | tecnico | outros
##     ←/→ trocam a categoria; ↑/↓ trocam a animação em destaque (modo --anim).
##   --anim=<nome>         uma animação só, em laço, câmera próxima (nome de ação ou de locomoção).
##   --strip=<nome>        tira de quadros: N cópias congeladas ao longo da animação (--frames=8, --view=34|side|front,
##                         --from=0 --to=1 (fração), --spacing=1.15, --root = aplica o deslocamento do clip).
## Nomes de locomoção: idle, walk, trot, run, sprint, backpedal, strafe, dribble, dribble_sprint, jockey, curve, brake.
## Ex.: tools/screenshot.sh res://scenes/dev/anim_showcase.tscn /tmp/s.png 3 1600x500 --strip=shoot --frames=8

const LOCO: Dictionary = {
	"idle": {"v": Vector3.ZERO},
	"walk": {"v": Vector3(0, 0, -1.4)},
	"trot": {"v": Vector3(0, 0, -3.0)},
	"run": {"v": Vector3(0, 0, -5.5)},
	"sprint": {"v": Vector3(0, 0, -8.5), "sprint": true},
	"backpedal": {"v": Vector3(0, 0, 2.2)},
	"strafe": {"v": Vector3(2.4, 0, 0)},
	"dribble": {"v": Vector3(0, 0, -4.0), "ball": true},
	"dribble_sprint": {"v": Vector3(0, 0, -7.0), "ball": true, "sprint": true},
	"jockey": {"v": Vector3(0.8, 0, 0.6), "jockey": true},
	"curve": {"v": Vector3(0, 0, -6.0), "turn": 1.1},
	"brake": {"v": Vector3(0, 0, -1.0), "brake": true},
}
const CATS: Array[String] = ["locomocao", "jogador", "goleiro", "drible", "comemoracao", "arbitro", "banco",
	"tecnico", "outros"]

var cam: Camera3D
var content: Node3D
var label: Label
var cat: String = "jogador"
var mode: String = "grid"
var _cells: Array[Dictionary] = []
var _env: WorldEnvironment
var _sun: DirectionalLight3D


func _ready() -> void:
	var args: Dictionary = DevTools.args if DevTools else {}
	var pl: Dictionary = SceneRouter.payload if SceneRouter.payload is Dictionary else {}
	for k: Variant in pl:
		if not args.has(k):
			args[k] = pl[k]
	_env = WorldEnvironment.new()
	_env.environment = StadiumBuilder.make_environment("dia", false)
	add_child(_env)
	_sun = StadiumBuilder.make_sun("dia")
	add_child(_sun)
	cam = Camera3D.new()
	cam.name = "Camera"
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
	if args.has("strip"):
		_build_strip(str(args["strip"]), int(args.get("frames", 8)), str(args.get("view", "34")),
			float(args.get("from", 0.0)), float(args.get("to", 1.0)), float(args.get("spacing", 1.15)),
			args.has("root"))
	elif args.has("anim"):
		_build_single(str(args["anim"]), str(args.get("view", "34")))
	else:
		_build_grid(str(args.get("cat", "jogador")))


func _unhandled_input(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed) or mode != "grid":
		return
	var i: int = CATS.find(cat)
	if ev.keycode == KEY_RIGHT:
		_build_grid(CATS[(i + 1) % CATS.size()])
	elif ev.keycode == KEY_LEFT:
		_build_grid(CATS[(i - 1 + CATS.size()) % CATS.size()])


func _clear() -> void:
	if content:
		content.queue_free()
	content = Node3D.new()
	content.name = "Content"
	add_child(content)
	_cells.clear()
	var floor_d := MeshUtil.new_data()
	MeshUtil.plane(floor_d, Vector3.ZERO, Vector2(80, 80), Color(0.3, 0.5, 0.27))
	var fl := MeshInstance3D.new()
	fl.mesh = floor_d.commit()
	fl.material_override = MaterialCache.vertex_color()
	content.add_child(fl)


static func names_for(category: String) -> PackedStringArray:
	if category == "locomocao":
		var out := PackedStringArray()
		for k: Variant in LOCO:
			out.append(str(k))
		return out
	return AnimLibrary.names_in(category)


func _make_character(action: String, idx: int) -> PlayerAvatar:
	var c: String = str(AnimLibrary.definition(action).get("cat", "jogador"))
	var app: Dictionary = {"skin_tone": [2, 5, 7, 3, 8, 1][idx % 6], "hair_style": ["topete", "militar",
		"cacheado_curto", "moicano", "coque_samurai", "black_power"][idx % 6], "age": 24.0}
	var av: PlayerAvatar
	match c:
		"arbitro":
			av = CharacterFactory.referee(0)
		"tecnico":
			av = CharacterFactory.coach() if not action.begins_with("scout") else CharacterFactory.scout()
		"outros":
			if action.begins_with("kid"):
				av = CharacterFactory.child()
			elif action.begins_with("scout"):
				av = CharacterFactory.scout()
			else:
				av = CharacterFactory.coach()
		_:
			av = PlayerAvatar.new()
			var gk: bool = c == "goleiro"
			var kit: Dictionary = {"primary": "#1f5fd1" if not gk else "#2e9e3a", "secondary": "#ffffff",
				"accent": "#0a2a6a", "pattern": "liso", "number": str(7 + idx % 4), "name": "SILVA", "is_goalkeeper": gk}
			av.build(app, kit, 0)
	return av


func _attach_animator(av: PlayerAvatar) -> PlayerAnimator:
	var an := PlayerAnimator.new()
	av.add_child(an)
	an.setup(av)
	an.show_ball_prop = true
	return an


## Configura locomoção ou ação; retorna a velocidade de deslocamento visual (para "andar no lugar").
func _start(an: PlayerAnimator, name: String) -> void:
	if LOCO.has(name):
		var d: Dictionary = LOCO[name]
		an.jockey = bool(d.get("jockey", false))
		an.set_locomotion(d["v"], bool(d.get("sprint", false)), bool(d.get("ball", false)))
		an.snap_locomotion()
		return
	var clip: AnimLibrary.Clip = AnimLibrary.get_clip(name)
	an.set_locomotion(Vector3(0, 0, -clip.loco_speed) if clip else Vector3.ZERO, clip.loco_speed > 6.0, false)
	an.snap_locomotion()
	an.play(name, {"loops": 0, "color": "amarelo" if name.find("vermelho") < 0 else "vermelho"})


func _process(delta: float) -> void:
	for cell: Dictionary in _cells:
		var an: PlayerAnimator = cell["anim"]
		var name: String = cell["name"]
		if LOCO.has(name):
			var d: Dictionary = LOCO[name]
			if d.has("turn"):
				var av: PlayerAvatar = cell["avatar"]
				av.rotate_y(float(d["turn"]) * delta)
			if bool(d.get("brake", false)):
				var t: float = fmod(float(cell.get("t", 0.0)) + delta, 2.6)
				cell["t"] = t
				var v: float = 6.0 if t < 1.2 else (maxf(0.0, 6.0 - (t - 1.2) * 9.0) if t < 2.0 else 0.0)
				an.set_locomotion(Vector3(0, 0, -v), false, false)
			continue
		if not an.is_playing():
			var w: float = float(cell.get("wait", 0.0)) + delta
			cell["wait"] = w
			if w > 0.6:
				cell["wait"] = 0.0
				an.play(name, {"loops": 0})


func _build_grid(category: String) -> void:
	mode = "grid"
	cat = category
	_clear()
	var list: PackedStringArray = names_for(category)
	var cols: int = maxi(1, ceili(sqrt(float(list.size()) * 1.6)))
	var sp := Vector2(2.2, 2.6)
	for i: int in list.size():
		var r: int = i / cols
		var c: int = i % cols
		var av: PlayerAvatar = _make_character(list[i], i)
		content.add_child(av)
		av.position = Vector3((c - (cols - 1) * 0.5) * sp.x, 0.0, r * sp.y)
		var an: PlayerAnimator = _attach_animator(av)
		an.extract_root_motion = true
		_start(an, list[i])
		var lb := Label3D.new()
		lb.text = list[i]
		lb.font_size = 40
		lb.pixel_size = 0.004
		lb.outline_size = 10
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.position = av.position + Vector3(0, 2.25, 0)
		content.add_child(lb)
		_cells.append({"anim": an, "name": list[i], "avatar": av})
	var rows: int = ceili(float(list.size()) / cols)
	var w: float = cols * sp.x
	var depth: float = rows * sp.y
	var dist: float = maxf(w * 0.62, depth * 0.9) + 2.0
	cam.fov = 50.0
	cam.position = Vector3(0, dist * 0.42, -dist * 0.62 - 1.0)
	cam.look_at(Vector3(0, 0.9, depth * 0.35), Vector3.UP)
	label.text = "Animações — %s (%d)   ←/→ categoria" % [category, list.size()]


func _build_single(name: String, view: String) -> void:
	mode = "single"
	_clear()
	var n: String = name if LOCO.has(name) else AnimLibrary.resolve(name)
	if n.is_empty():
		label.text = "animação desconhecida: " + name
		return
	var av: PlayerAvatar = _make_character(n, 0)
	content.add_child(av)
	var an: PlayerAnimator = _attach_animator(av)
	_start(an, n)
	_cells.append({"anim": an, "name": n, "avatar": av})
	_place_camera(view, 0.0, 4.2)
	label.text = n


func _place_camera(view: String, width: float, dist: float) -> void:
	cam.fov = 40.0
	var target := Vector3(0, 0.95, 0)
	match view:
		"side":
			cam.position = Vector3(dist + width * 0.6, 1.1, 0.0)
		"front":
			cam.position = Vector3(0.0, 1.1, -dist - width * 0.6)
		"top":
			cam.position = Vector3(0.0, dist + width * 0.6, -0.01)
		_:
			cam.position = Vector3(dist * 0.62 + width * 0.35, 1.5, -dist * 0.8 - width * 0.45)
	cam.look_at(target, Vector3.UP)


## Tira de quadros: N avatares lado a lado, cada um congelado num instante (sem deslocamento horizontal).
func _build_strip(name: String, frames: int, view: String, from: float, to: float, spacing: float = 1.15,
		root_motion: bool = false) -> void:
	mode = "strip"
	_clear()
	var is_loco: bool = LOCO.has(name)
	var n: String = name if is_loco else AnimLibrary.resolve(name)
	if n.is_empty():
		label.text = "animação desconhecida: " + name
		return
	frames = clampi(frames, 2, 16)
	var axis := Vector3(0, 0, -1) if view == "side" else Vector3(-1, 0, 0)
	var dur: float = 1.0
	if not is_loco:
		dur = AnimLibrary.get_clip(n).duration
	for i: int in frames:
		var f: float = lerpf(from, to, float(i) / float(frames - 1))
		var av: PlayerAvatar = _make_character(n, 0)
		content.add_child(av)
		av.position = axis * ((i - (frames - 1) * 0.5) * spacing)
		var an: PlayerAnimator = _attach_animator(av)
		an.manual_update = true
		an.extract_root_motion = not root_motion
		_start(an, n)
		if is_loco:
			an.set_phase(f)
			an.advance(0.0)
		else:
			an.seek(f * dur)
		var lb := Label3D.new()
		lb.text = ("%.0f%%" % (f * 100.0)) if is_loco else ("%.2fs" % (f * dur))
		lb.font_size = 32
		lb.pixel_size = 0.003
		lb.outline_size = 8
		lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lb.position = av.position + Vector3(0, 2.05, 0)
		content.add_child(lb)
	var width: float = frames * spacing
	var center := Vector3.ZERO
	if root_motion and not is_loco:
		var clip: AnimLibrary.Clip = AnimLibrary.get_clip(n)
		var lo := Vector3(1e9, 0, 1e9)
		var hi := Vector3(-1e9, 0, -1e9)
		for i: int in frames:
			var f: float = lerpf(from, to, float(i) / float(frames - 1))
			var p: Vector3 = axis * ((i - (frames - 1) * 0.5) * spacing) + clip.sample_hips(f * dur)
			lo = Vector3(minf(lo.x, p.x), 0, minf(lo.z, p.z))
			hi = Vector3(maxf(hi.x, p.x), 0, maxf(hi.z, p.z))
		center = (lo + hi) * 0.5
		width = maxf(hi.x - lo.x, hi.z - lo.z) + spacing + 1.6
	cam.fov = 30.0
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var aspect: float = vp.x / maxf(vp.y, 1.0)
	var half_h: float = atan(tan(deg_to_rad(cam.fov * 0.5)) * aspect)
	var dist: float = maxf((width * 0.5 + 0.3) / tan(half_h), 2.2 / tan(deg_to_rad(cam.fov * 0.5)) * 0.5)
	match view:
		"side":
			cam.position = center + Vector3(dist, 1.05, 0.0)
		"front":
			cam.position = center + Vector3(0.0, 1.05, -dist)
		_:
			cam.position = center + Vector3(dist * 0.25, 1.4, -dist)
	cam.look_at(center + Vector3(0, 0.95, 0), Vector3.UP)
	label.text = "%s — tira de %d quadros (%s)" % [n, frames, "ciclo" if is_loco else "%.2f s" % dur]
