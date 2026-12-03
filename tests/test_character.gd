extends RefCounted
## Testes do personagem gerado (Agente 3D: scripts/models/chargen/). Faixas de triângulos por peça e LOD, os 19
## ossos do contrato, pesos normalizados com ≤ 4 influências, rostos diferentes entre jogadores (e iguais para o
## mesmo jogador), LODs e envelhecimento (15 / 18 / adulto / veterano).

var failures: Array[String] = []
var passed: int = 0

const BODY_LOD0 := Vector2i(15000, 25000)
const HAIR_LOD0 := Vector2i(3000, 6000)
const BOOTS_LOD0 := Vector2i(10000, 20000)
## Personagem completo de partida (corpo + uniforme + chuteira + cabelo), LOD1 e LOD2.
const PLAYER_LOD1_MAX := 8500
const PLAYER_LOD2_MAX := 2600
const BONES: Array[String] = ["Hips", "Spine", "Chest", "Neck", "Head", "ShoulderL", "UpperArmL", "ForearmL",
	"HandL", "ShoulderR", "UpperArmR", "ForearmR", "HandR", "ThighL", "ShinL", "FootL", "ThighR", "ShinR", "FootR"]


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append(label)
		printerr("  [FALHOU] ", label)


func run(host: Node) -> Array[String]:
	var root := Node3D.new()
	root.name = "TestCharacter"
	host.add_child(root)
	_test_triangles(root)
	_test_bones(root)
	_test_weights()
	_test_faces(root)
	_test_lods(root)
	_test_shape_normals()
	_test_aging(root)
	await host.get_tree().process_frame
	root.queue_free()
	await host.get_tree().process_frame
	print("  testes do personagem: %d ok, %d falhas" % [passed, failures.size()])
	return failures


func _tris(m: Mesh) -> int:
	return MeshUtil.triangle_count(m) if m else 0


func _in(v: int, r: Vector2i) -> bool:
	return v >= r.x and v <= r.y


# ------------------------------------------------------------------------------------------ triângulos

func _test_triangles(root: Node3D) -> void:
	var b0: int = _tris(CgAssets.body(0))
	check(_in(b0, BODY_LOD0), "corpo LOD0 entre 15k e 25k tri (%d)" % b0)
	var styles: Dictionary = {}
	for id: String in CgHair.STYLE_MAP:
		var st: String = CgHair.engine_style(id)
		if st == "":
			check(CgAssets.hair(id, 0) == null, "careca sem malha de cabelo")
			continue
		styles[st] = true
		var t: int = _tris(CgAssets.hair(id, 0))
		check(_in(t, HAIR_LOD0), "cabelo %s (%s) LOD0 entre 3k e 6k tri (%d)" % [id, st, t])
		check(_tris(CgAssets.hair(id, 1)) < t and _tris(CgAssets.hair(id, 2)) < _tris(CgAssets.hair(id, 1)),
			"cabelo %s: LODs decrescentes" % id)
	check(styles.size() == 1, "um único corte de cabelo (decisão do dono) (%d)" % styles.size())
	check(CgHair.engine_style("black_power") == CgHair.STYLE and CgHair.engine_style("id_desconhecido") == CgHair.STYLE,
		"ids antigos/desconhecidos de corte viram o corte único")
	var boot_kinds: int = 0
	for k: String in CgBoot.KINDS:
		boot_kinds += 1 if k.begins_with("boots") else 0
	check(boot_kinds == 1, "um único modelo de chuteira (decisão do dono) (%d)" % boot_kinds)
	for k: String in CgBoot.KINDS:
		var t: int = _tris(CgAssets.piece(k, 0))
		check(_in(t, BOOTS_LOD0), "par %s LOD0 entre 10k e 20k tri (%d)" % [k, t])
	# calçado tem as partes pedidas (regiões na malha: solado, travas/sola, cadarço, língua, pesponto, painel)
	var regs: Dictionary = _regions(CgAssets.piece(CgBoot.BOOT_KIND, 0))
	for r: int in [50, 51, 52, 53, 54, 55, 56, 57, 58]:
		check(regs.has(r), "chuteira LOD0 com região %d" % r)
	# camisa: golas diferentes têm geometria diferente
	var sigs: Dictionary = {}
	for c: String in CgOutfit.COLLARS:
		var m: ArrayMesh = CgAssets.piece(CgOutfit.shirt_id(c, false), 0)
		sigs[_tris(m)] = c
		check(_regions(m).has(12) and _regions(m).has(13), "camisa %s com gola/barra e costuras" % c)
	check(sigs.size() == 3, "golas redonda/V/polo com malhas distintas")
	# jogador completo de partida por LOD
	for lod: int in 3:
		var av: PlayerAvatar = _avatar(root, {"hair_style": "black_power"}, {"number": 10}, lod)
		var t: int = av.triangle_count()
		if lod == 1:
			check(t <= PLAYER_LOD1_MAX, "jogador LOD1 <= %d tri (%d)" % [PLAYER_LOD1_MAX, t])
		elif lod == 2:
			check(t <= PLAYER_LOD2_MAX, "jogador LOD2 <= %d tri (%d)" % [PLAYER_LOD2_MAX, t])
		print("    jogador LOD%d: %d tri (corpo %d, roupa+calçado %d, cabelo %d)" % [lod, t, _tris(av.body.mesh),
			_tris(av.outfit.mesh), _tris(av.hair.mesh)])
		av.free()


func _regions(m: ArrayMesh) -> Dictionary:
	var out: Dictionary = {}
	var c: PackedFloat32Array = m.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM0]
	for i: int in range(0, c.size(), 4):
		out[roundi(c[i])] = true
	return out


func _avatar(root: Node3D, app_over: Dictionary, kit: Dictionary, lod: int = 0) -> PlayerAvatar:
	var app: Dictionary = AppearanceIds.default_appearance()
	for k: Variant in app_over:
		app[k] = app_over[k]
	var av := PlayerAvatar.new()
	root.add_child(av)
	av.build(app, kit, lod)
	return av


# ------------------------------------------------------------------------------------------ ossos

func _test_bones(root: Node3D) -> void:
	var av: PlayerAvatar = _avatar(root, {}, {})
	var sk: Skeleton3D = av.skeleton
	check(sk.get_bone_count() == 19, "19 ossos")
	for i: int in BONES.size():
		check(sk.get_bone_name(i) == BONES[i], "osso %d = %s" % [i, BONES[i]])
		check(sk.get_bone_rest(i).basis.is_equal_approx(Basis.IDENTITY), "repouso identidade: " + BONES[i])
	# skin: bind = inversa da junta global de repouso (pose em A)
	var sm: Skin = av.body.skin
	check(sm != null and sm.get_bind_count() == 19, "skin com 19 binds")
	for i: int in 19:
		var g: Transform3D = sk.get_bone_global_rest(i)
		check((sm.get_bind_pose(i) * g).origin.length() < 1e-4, "bind pose coerente: " + BONES[i])
	check(av.outfit.skin == sm, "roupa usa o mesmo Skin do corpo")
	check(av.hair.get_parent() is BoneAttachment3D and (av.hair.get_parent() as BoneAttachment3D).bone_name == "Head",
		"cabelo preso ao osso Head")
	# pose em A: mãos abaixo dos ombros e afastadas do quadril
	var hand: Vector3 = av.get_bone_global_transform("HandL").origin
	var sh: Vector3 = av.get_bone_global_transform("UpperArmL").origin
	check(hand.y < sh.y - 0.3 and absf(hand.x) > absf(sh.x), "repouso em A")
	av.free()


# ------------------------------------------------------------------------------------------ pesos

func _test_weights() -> void:
	var meshes: Dictionary = {}
	for lod: int in 3:
		meshes["corpo LOD%d" % lod] = CgAssets.body(lod)
		if lod > 0:
			meshes["corpo_kit LOD%d" % lod] = CgAssets.body_kit(lod)
		for p: String in [CgOutfit.shirt_id("v", false), CgOutfit.shirt_id("polo", true), "shorts", "pants", "socks",
			CgBoot.BOOT_KIND, "shoes_sapato"]:
			meshes["%s LOD%d" % [p, lod]] = CgAssets.piece(p, lod)
	for nm: String in meshes:
		var m: ArrayMesh = meshes[nm]
		if m == null:
			check(false, "malha ausente: " + nm)
			continue
		var fmt: int = m.surface_get_format(0)
		check((fmt & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS) == 0, "%s: até 4 influências" % nm)
		var arr: Array = m.surface_get_arrays(0)
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var n: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		check(bones.size() == n * 4 and w.size() == n * 4, "%s: 4 slots de peso por vértice" % nm)
		var bad_sum: int = 0
		var bad_idx: int = 0
		for v: int in n:
			var s: float = 0.0
			for k: int in 4:
				s += w[v * 4 + k]
				if w[v * 4 + k] > 0.0 and (bones[v * 4 + k] < 0 or bones[v * 4 + k] >= 19):
					bad_idx += 1
			if absf(s - 1.0) > 0.01:
				bad_sum += 1
		check(bad_sum == 0, "%s: pesos normalizados (%d vértices fora)" % [nm, bad_sum])
		check(bad_idx == 0, "%s: índices de osso válidos" % nm)


# ------------------------------------------------------------------------------------------ rostos

func _test_faces(root: Node3D) -> void:
	var apps: Array = []
	var faces: Array = AvatarCatalog.ids("faces")
	for i: int in 6:
		apps.append({"face": faces[i % faces.size()], "skin_tone": i, "seed": 1000 + i * 37})
	var sigs: Array = []
	for a: Dictionary in apps:
		var av: PlayerAvatar = _avatar(root, a, {})
		sigs.append(_face_signature(av))
		av.free()
	var min_d: float = 1e9
	for i: int in sigs.size():
		for j: int in range(i + 1, sigs.size()):
			min_d = minf(min_d, _dist(sigs[i], sigs[j]))
	check(min_d > 0.25, "rostos diferentes entre jogadores (distância mínima %.2f)" % min_d)
	# mesmo jogador = mesmo rosto (determinístico)
	var a1: PlayerAvatar = _avatar(root, apps[2], {})
	var a2: PlayerAvatar = _avatar(root, apps[2], {})
	check(_dist(_face_signature(a1), _face_signature(a2)) < 1e-6, "rosto determinístico pela identidade")
	# a mesma aparência de catálogo com sementes diferentes ainda difere (identidade própria)
	var a3: PlayerAvatar = _avatar(root, (apps[2] as Dictionary).merged({"seed": 77}, true), {})
	check(_dist(_face_signature(a1), _face_signature(a3)) > 0.2, "semente diferente muda o rosto")
	# a geometria deformada muda de fato (posição dos vértices da cabeça com os blend shapes aplicados)
	check(_head_shape_delta(a1, a3) > 0.002, "rostos diferentes deslocam a malha (%.4f m)" % _head_shape_delta(a1, a3))
	for a: PlayerAvatar in [a1, a2, a3]:
		a.free()


func _face_signature(av: PlayerAvatar) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for k: String in CgAssets.FACE_SHAPES:
		var i: int = av.body.find_blend_shape_by_name(StringName(k))
		out.append(av.body.get_blend_shape_value(i) if i >= 0 else 0.0)
	return out


func _dist(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var s: float = 0.0
	for i: int in a.size():
		s += (a[i] - b[i]) * (a[i] - b[i])
	return sqrt(s)


## Maior deslocamento (m) entre as cabeças dos dois avatares, somando os deltas (shape − base) dos blend shapes.
func _head_shape_delta(a: PlayerAvatar, b: PlayerAvatar) -> float:
	var m: ArrayMesh = a.body.mesh
	var nv: int = m.surface_get_array_len(0)
	var acc := PackedVector3Array()
	acc.resize(nv)
	var shapes: Array = m.surface_get_blend_shape_arrays(0)
	var base: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for s: int in m.get_blend_shape_count():
		var dw: float = a.body.get_blend_shape_value(s) - b.body.get_blend_shape_value(s)
		if absf(dw) < 1e-5:
			continue
		var d: PackedVector3Array = shapes[s][Mesh.ARRAY_VERTEX]
		for v: int in nv:
			acc[v] += (d[v] - base[v]) * dw   # modo NORMALIZED: shapes absolutos
	var mx: float = 0.0
	for v: int in nv:
		mx = maxf(mx, acc[v].length())
	return mx


# ------------------------------------------------------------------------------------------ LODs

func _test_lods(root: Node3D) -> void:
	var t: Array[int] = []
	for lod: int in 3:
		t.append(_tris(CgAssets.body(lod)))
	check(t[0] > t[1] and t[1] > t[2], "corpo: LODs decrescentes %s" % [t])
	check(t[1] <= 5000 and t[2] <= 1600, "corpo LOD1 <= 5k e LOD2 <= 1,6k (%d, %d)" % [t[1], t[2]])
	for lod: int in [1, 2]:
		check(_tris(CgAssets.body_kit(lod)) < t[lod], "corpo sem pele coberta menor no LOD%d" % lod)
	for k: String in CgBoot.KINDS:
		check(_tris(CgAssets.piece(k, 1)) < _tris(CgAssets.piece(k, 0)) and _tris(CgAssets.piece(k, 2)) < _tris(CgAssets.piece(k, 1)),
			"calçado %s: LODs decrescentes" % k)
	# troca de LOD preserva rig, idade e cores; blend shapes do corpo existem em todos os LODs
	var av: PlayerAvatar = _avatar(root, {"age": 30.0}, {"primary": "#123456"}, 0)
	var head0: Vector3 = av.get_bone_global_transform("Head").origin
	var bulk0: float = av.body.get_blend_shape_value(av.body.find_blend_shape_by_name(&"bulk"))
	for lod: int in [1, 2, 0]:
		av.set_lod(lod)
		check(av.get_bone_global_transform("Head").origin.distance_to(head0) < 1e-4, "LOD%d: mesmo rig" % lod)
		var bi: int = av.body.find_blend_shape_by_name(&"bulk")
		check(bi >= 0 and absf(av.body.get_blend_shape_value(bi) - bulk0) < 1e-4, "LOD%d: mesmo físico" % lod)
		check(av.outfit.get_instance_shader_parameter("shirt1") == Color("#123456"), "LOD%d: mesmas cores" % lod)
	av.free()
	# as malhas são compartilhadas (cache) e gravadas em .res
	check(CgAssets.body(1) == CgAssets.body(1), "malhas compartilhadas (cache)")
	check(ResourceLoader.exists(CgAssets.body_path(0)) and ResourceLoader.exists(CgAssets.hair_path(CgHair.STYLE, 0)),
		"malhas gravadas em res://assets/characters/")


## Regressão: no modo RELATIVO o Godot soma peso × normal do shape à normal base; com os pesos negativos do rosto a
## normal da perna virava e a pele "engolia" o meião. Os shapes são NORMALIZED (absolutos) e um shape do rosto não
## pode mexer na normal do corpo.
func _test_shape_normals() -> void:
	for m: ArrayMesh in [CgAssets.body(0), CgAssets.body(1), CgAssets.outfit([CgOutfit.shirt_id("v", false), "shorts",
			"socks_high", CgBoot.BOOT_KIND], 0)]:
		check(m.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED, "%s: blend shapes NORMALIZED" % m.resource_name)
	var m: ArrayMesh = CgAssets.body(0)
	var a: Array = m.surface_get_arrays(0)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var shapes: Array = m.surface_get_blend_shape_arrays(0)
	var bad: int = 0
	for s: int in m.get_blend_shape_count():
		if str(m.get_blend_shape_name(s)) in CgAssets.BODY_SHAPES:
			continue
		var sn: PackedVector3Array = shapes[s][Mesh.ARRAY_NORMAL]
		for v: int in range(0, pos.size(), 13):
			if pos[v].y < 1.2 and sn[v].dot(nrm[v]) < 0.99:
				bad += 1
	check(bad == 0, "shapes do rosto não mexem nas normais do corpo (%d)" % bad)


# ------------------------------------------------------------------------------------------ idade

func _test_aging(root: Node3D) -> void:
	var app := {"height_cm": 0, "hair_style": "militar", "beard": "barba_curta", "age": 15.0}
	var av: PlayerAvatar = _avatar(root, app, {})
	var data: Dictionary = {}
	for y: float in [15.0, 18.0, 26.0, 38.0]:
		av.set_age(y)
		var head_t: Transform3D = av.get_bone_global_transform("Head")
		var hs: float = av.hair.transform.basis.get_scale().x
		data[y] = {
			"h": av.get_height(),
			"ratio": _head_ratio(av),
			"bulk": av.body.get_blend_shape_value(av.body.find_blend_shape_by_name(&"bulk")),
			"young": av.body.get_blend_shape_value(av.body.find_blend_shape_by_name(&"young")),
			"beard": av.body.get_blend_shape_value(av.body.find_blend_shape_by_name(&"beard_full")),
			"stubble": (av.body.get_instance_shader_parameter("extra_params") as Vector4).y,
			"grey": (av.body.get_instance_shader_parameter("age_params") as Vector4).x,
			"recede": float(av.hair.get_instance_shader_parameter("recede")),
			"head_y": head_t.origin.y,
			"hair_s": hs,
		}
	check(data[15.0]["h"] < data[18.0]["h"] - 0.08, "15 anos mais baixo que 18 (%.2f x %.2f)" % [data[15.0]["h"], data[18.0]["h"]])
	check(data[15.0]["ratio"] > data[18.0]["ratio"] * 1.03, "15 anos: cabeça proporcionalmente maior (%.3f x %.3f)" % [
		data[15.0]["ratio"], data[18.0]["ratio"]])
	check(data[15.0]["young"] == 1.0 and data[18.0]["young"] == 0.0, "shape young 15 -> 18")
	check(data[26.0]["bulk"] > data[15.0]["bulk"] + 0.2, "adulto mais musculoso que o de 15")
	check(data[15.0]["stubble"] == 0.0 and data[26.0]["stubble"] > 0.0, "sombra de barba só depois dos 17")
	check(data[38.0]["grey"] > 0.3 and data[26.0]["grey"] == 0.0, "veterano grisalho")
	check(data[38.0]["recede"] > 0.1 and data[26.0]["recede"] == 0.0, "veterano com entradas")
	check(data[15.0]["hair_s"] != data[26.0]["hair_s"], "cabelo acompanha a escala da cabeça")
	av.free()


## Altura da cabeça (topo do crânio − queixo ~ junta do pescoço) dividida pela altura total.
func _head_ratio(av: PlayerAvatar) -> float:
	var neck: float = av.get_bone_global_transform("Neck").origin.y
	return (av.get_height() - neck) / av.get_height()
