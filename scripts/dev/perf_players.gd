extends Node3D
## Medição de desempenho (Agente 3B): estádio + 22 jogadores + árbitro correndo (PlayerAnimator), câmera de
## transmissão, LOD por distância (0 < 12 m, 1 < 35 m, 2 além). Imprime ms/frame e FPS médios depois do aquecimento.
## tools/screenshot.sh res://scenes/dev/perf_players.tscn /tmp/p.png 12 1280x720   (ou --lod=0 força LOD0)
## --modelo=N: todos os jogadores com o modelo N do dono (ModelosDono.build; goleiros com uniformes próprios).

var players: Array = []
var anims: Array = []
var cam: Camera3D
var _t: float = 0.0
var _frames: int = 0
var _acc: float = 0.0
var _worst: float = 0.0
const WARMUP := 3.0
const MEASURE := 6.0


func _ready() -> void:
	var args: Dictionary = DevTools.args if DevTools else {}
	var st: Node3D = StadiumBuilder.build({"type": "arena_moderna", "name": "Teste", "capacity": 40000,
		"time_of_day": "noite", "home_colors": ["#c8102e", "#ffffff"], "away_colors": ["#1f5fd1", "#ffffff"],
		"crowd_density": 0.6}, 1)
	add_child(st)
	cam = Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 14, 30)
	cam.look_at(Vector3(0, 0, 0))
	cam.fov = 45
	cam.current = true
	var force: int = int(args.get("lod", -1))
	set_meta("close", args.has("close"))
	set_meta("terceira", args.has("terceira"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var styles: Array = AvatarCatalog.ids("hair_styles")
	for i: int in 23:
		var app: Dictionary = AppearanceIds.default_appearance()
		app["skin_tone"] = rng.randi_range(0, 9)
		app["hair_style"] = styles[rng.randi_range(0, styles.size() - 1)]
		app["age"] = float(rng.randi_range(17, 34))
		var home: bool = i < 11
		var kit: Dictionary = {"primary": "#c8102e" if home else "#1f5fd1", "secondary": "#ffffff", "accent": "#111111",
			"number": i + 1, "name": "J%d" % i, "is_goalkeeper": i == 0 or i == 11}
		if home:
			kit["shorts"] = "#ffffff"
			kit["socks"] = "#c8102e"
		else:
			kit["shorts"] = "#0b1f4d"
			kit["socks"] = "#ffffff"
		if i == 0 or i == 11:
			kit["primary"] = "#1fa34a" if home else "#f2c80f"
			kit["shorts"] = "#111111"
			kit["socks"] = kit["primary"]
		var av: PlayerAvatar
		if i == 22:
			av = CharacterFactory.referee(1)
		elif int(args.get("modelo", 0)) > 0:
			av = ModelosDono.build(int(args["modelo"]), kit, 1, app["age"])
		else:
			av = PlayerAvatar.new()
			av.build(app, kit, 1)
		var holder := Node3D.new()
		add_child(holder)
		holder.add_child(av)
		av.position = Vector3(rng.randf_range(-30, 30), 0, rng.randf_range(-20, 20))
		var an := PlayerAnimator.new()
		holder.add_child(an)
		an.setup(av)
		players.append(av)
		anims.append(an)
		av.set_meta("v", Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * rng.randf_range(2.0, 7.0))
		av.set_meta("force", force)


func _process(delta: float) -> void:
	_t += delta
	for i: int in players.size():
		var av: PlayerAvatar = players[i]
		var v: Vector3 = av.get_meta("v")
		av.position += v * delta
		if absf(av.position.x) > 40 or absf(av.position.z) > 25:
			v = -v
			av.set_meta("v", v)
		av.rotation.y = atan2(-v.x, -v.z)
		(anims[i] as PlayerAnimator).set_locomotion(Vector3(0, 0, -v.length()), v.length() > 6.0, false)
		var d: float = cam.global_position.distance_to(av.global_position)
		var f: int = int(av.get_meta("force"))
		var want: int = f if f >= 0 else (0 if d < 12.0 else (1 if d < 35.0 else 2))
		if want != av.lod:
			av.set_lod(want)
		(anims[i] as PlayerAnimator).set_detail_for_distance(d)
	if bool(get_meta("terceira", false)):
		# 3ª pessoa: atrás do jogador 3, na direção em que ele corre
		var p3: Node3D = players[3]
		var dir: Vector3 = (p3.get_meta("v") as Vector3).normalized()
		var want_pos: Vector3 = p3.global_position - dir * 3.6 + Vector3(0, 2.0, 0)
		cam.global_position = cam.global_position.lerp(want_pos, clampf(delta * 6.0, 0.0, 1.0)) if _t > 0.3 else want_pos
		cam.look_at(p3.global_position + Vector3(0, 1.25, 0) + dir * 2.5)
	elif bool(get_meta("close", false)):
		var tgt: Vector3 = (players[3] as Node3D).global_position
		cam.global_position = tgt + Vector3(2.6, 1.7, 4.2)
		cam.look_at(tgt + Vector3(0, 1.0, 0))
	if _t > WARMUP:
		_frames += 1
		_acc += delta
		_worst = maxf(_worst, delta)
		if _frames % 20 == 0:
			_report()


func _report() -> void:
	if _frames > 0:
		print("PERF: RAM %.1f MB, VRAM %.1f MB (texturas %.1f MB, buffers %.1f MB)" % [
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0])
		print("PERF: %d frames, %.2f ms/frame médio, %.1f FPS, pior %.1f ms, render %.0f objetos, %.0f draw calls, %.0f tri" % [
			_frames, _acc / _frames * 1000.0, _frames / _acc, _worst * 1000.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _exit_tree() -> void:
	_report()
