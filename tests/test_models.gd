extends RefCounted
## Testes do Modelador: catálogo completo (ids de AppearanceIds), construção de avatares em todas as combinações
## de catálogo, nomes de ossos/pivôs, idade, LODs, orçamentos de triângulos e memória aproximada,
## bola/gol/campo/estádios/torcida.

var failures: Array[String] = []
var passed: int = 0

const BODY_BUDGET: Array[int] = [16500, 5200, 1600]    # triângulos do corpo por LOD (3B, docs/ORCAMENTO.md)
const AVATAR_BUDGET: Array[int] = [23000, 7300, 2300]  # corpo + cabelo (hair cards) + extras
const STADIUM_BUDGET := 150000                          # sem a torcida


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append(label)
		printerr("  [FALHOU] ", label)


func run(host: Node) -> Array[String]:
	var root := Node3D.new()
	root.name = "TestModels"
	host.add_child(root)
	_test_catalog()
	_test_rig(root)
	_test_catalog_combinations(root)
	_test_age_and_lod(root)
	_test_characters(root)
	_test_props(root)
	await host.get_tree().process_frame
	_test_stadiums(root)
	await host.get_tree().process_frame
	root.queue_free()
	await host.get_tree().process_frame
	print("  testes de modelos: %d ok, %d falhas" % [passed, failures.size()])
	return failures


func _test_catalog() -> void:
	check(AvatarCatalog.HAIR_STYLES.size() >= 16, "catálogo: >= 16 cortes")
	check(AvatarCatalog.FACES.size() >= 12, "catálogo: >= 12 rostos")
	check(AvatarCatalog.BEARDS.size() >= 9, "catálogo: >= 9 barbas")
	check(AvatarCatalog.BOOTS.size() >= 12, "catálogo: >= 12 chuteiras")
	for cat: String in AvatarCatalog.categories():
		var lst: Array = AvatarCatalog.list(cat)
		check(lst.size() > 0, "catálogo: categoria %s vazia" % cat)
		for e: Dictionary in lst:
			check(not str(e.get("name", "")).is_empty(), "catálogo: %s/%s sem nome" % [cat, e.get("id")])
	for id: String in AppearanceIds.ids(AppearanceIds.HAIR_STYLES):
		check(id in HairBuilder.STYLES, "cabelo implementado: " + id)
	for id: String in AppearanceIds.ids(AppearanceIds.FACES):
		check(AvatarCatalog.FACE_SHAPES.has(id), "rosto implementado: " + id)
	for id: String in AppearanceIds.ids(AppearanceIds.NOSES):
		check(AvatarCatalog.NOSE_SHAPES.has(id), "nariz implementado: " + id)
	for id: String in AppearanceIds.ids(AppearanceIds.BROWS):
		check(AvatarCatalog.BROW_INDEX.has(id), "sobrancelha implementada: " + id)
	for id: String in AppearanceIds.ids(AppearanceIds.BEARDS):
		check(AvatarCatalog.BEARD_INDEX.has(id), "barba implementada: " + id)
	for id: String in AppearanceIds.ids(AppearanceIds.BOOTS):
		check(AvatarCatalog.BOOT_STYLES.has(id), "chuteira implementada: " + id)
	for p: String in ["liso", "listras_verticais", "listras_horizontais", "faixa_diagonal", "meio_a_meio", "aros"]:
		check(AvatarCatalog.KIT_PATTERNS.has(p), "padrão de camisa: " + p)
	check(AvatarCatalog.display_name("hair_styles", "trancas_nago") == "Tranças nagô", "catálogo: nome PT-BR")
	# nomes de blend shapes usados pelo catálogo existem na malha
	var m: ArrayMesh = PlayerAvatar.body_mesh(0)
	check(m != null, "malha do corpo carregada")
	var shapes: Array[String] = []
	for i: int in m.get_blend_shape_count():
		shapes.append(str(m.get_blend_shape_name(i)))
	for d: Dictionary in [AvatarCatalog.FACE_SHAPES, AvatarCatalog.NOSE_SHAPES]:
		for id: Variant in d:
			for k: Variant in d[id]:
				check(str(k) in shapes, "blend shape existe: %s" % k)
	for k: String in ["age_adult", "bulk", "slim"]:
		check(k in shapes, "blend shape existe: " + k)


func _test_rig(root: Node3D) -> void:
	var av := PlayerAvatar.new()
	root.add_child(av)
	av.build(AppearanceIds.default_appearance(), AvatarCatalog.default_kit(), 0)
	var names: Array[String] = ["Hips", "Spine", "Chest", "Neck", "Head", "ShoulderL", "ShoulderR", "UpperArmL",
		"UpperArmR", "ForearmL", "ForearmR", "HandL", "HandR", "ThighL", "ThighR", "ShinL", "ShinR", "FootL", "FootR"]
	check(av.skeleton.get_bone_count() == names.size(), "rig: 19 ossos")
	for n: String in names:
		check(av.skeleton.find_bone(n) >= 0, "rig: osso " + n)
		check(av.get_bone_index(n) == av.skeleton.find_bone(n), "rig: índice " + n)
	# hierarquia do contrato
	var sk: Skeleton3D = av.skeleton
	check(sk.get_bone_parent(sk.find_bone("Head")) == sk.find_bone("Neck"), "rig: Head filho de Neck")
	check(sk.get_bone_parent(sk.find_bone("ShoulderL")) == sk.find_bone("Chest"), "rig: ShoulderL filho de Chest")
	check(sk.get_bone_parent(sk.find_bone("ThighR")) == sk.find_bone("Hips"), "rig: ThighR filho de Hips")
	check(sk.get_bone_parent(sk.find_bone("FootL")) == sk.find_bone("ShinL"), "rig: FootL filho de ShinL")
	# pés no chão, cabeça na altura certa, frente -Z, esquerda -X
	var head: Transform3D = av.get_bone_global_transform("Head")
	var foot: Transform3D = av.get_bone_global_transform("FootL")
	check(head.origin.y > 1.4 and head.origin.y < 1.7, "rig: cabeça a ~1,5–1,6 m (%.2f)" % head.origin.y)
	check(foot.origin.y > 0.03 and foot.origin.y < 0.16, "rig: tornozelo perto do chão (%.2f)" % foot.origin.y)
	check(av.get_bone_global_transform("HandL").origin.x < 0.0, "rig: mão esquerda em -X")
	var eye: Transform3D = av.get_head_transform()
	check(eye.origin.z < head.origin.z, "rig: olhos à frente (-Z) da junta da cabeça")
	check(absf(av.get_height() - 1.80) < 0.01, "avatar: altura pelo height_cm")
	# API de pose
	av.set_bone_rotation("ShinL", Quaternion(Vector3.RIGHT, -0.8))
	check(av.get_bone_rotation("ShinL").is_equal_approx(Quaternion(Vector3.RIGHT, -0.8)), "rig: set/get_bone_rotation")
	av.debug_pose()
	av.reset_pose()
	check(av.get_bone_rotation("Head").is_equal_approx(Quaternion.IDENTITY), "rig: reset_pose")
	check(av.get_pivot("HandR") is BoneAttachment3D and av.get_pivot("HandR").bone_name == "HandR", "rig: pivô HandR")
	check(av.get_bone_rest("Head").basis.is_equal_approx(Basis.IDENTITY), "rig: repouso com base identidade")
	av.queue_free()


func _test_catalog_combinations(root: Node3D) -> void:
	# cada id de cada categoria pelo menos uma vez, variando os outros (combinações cíclicas)
	var hairs: Array = AvatarCatalog.ids("hair_styles")
	var faces: Array = AvatarCatalog.ids("faces")
	var beards: Array = AvatarCatalog.ids("beards")
	var boots: Array = AvatarCatalog.ids("boots")
	var brows: Array = AvatarCatalog.ids("brows")
	var noses: Array = AvatarCatalog.ids("noses")
	var accs: Array = AvatarCatalog.ids("accessories")
	var pats: Array = ["liso", "listras_verticais", "listras_horizontais", "faixa_diagonal", "meio_a_meio", "aros"]
	var max_tris: Array[int] = [0, 0, 0]
	var n: int = maxi(hairs.size(), boots.size())
	for i: int in n:
		var app: Dictionary = AppearanceIds.default_appearance()
		app["hair_style"] = hairs[i % hairs.size()]
		app["face"] = faces[i % faces.size()]
		app["beard"] = beards[i % beards.size()]
		app["boots"] = boots[i % boots.size()]
		app["boots_color"] = AppearanceIds.boot_color(boots[i % boots.size()])
		app["brows"] = brows[i % brows.size()]
		app["nose"] = noses[i % noses.size()]
		app["skin_tone"] = i % 10
		app["body_build"] = AppearanceIds.BODY_BUILDS[i % 3]
		app["accessories"] = [accs[i % accs.size()]]
		app["age"] = 15.0 + float(i) * 1.5
		check(AppearanceIds.is_valid(app), "combinação %d válida" % i)
		var kit := {"primary": "#c8102e", "secondary": "#ffffff", "accent": "#111111", "pattern": pats[i % pats.size()],
			"number": i + 1, "name": "Teste", "is_goalkeeper": i % 7 == 0, "captain": i % 5 == 0}
		for lod: int in 3:
			var av := PlayerAvatar.new()
			root.add_child(av)
			av.build(app, kit, lod)
			var body_t: int = MeshUtil.triangle_count(av.body.mesh)
			var t: int = av.triangle_count()
			max_tris[lod] = maxi(max_tris[lod], t)
			check(body_t <= BODY_BUDGET[lod], "orçamento corpo LOD%d: %d" % [lod, body_t])
			check(t <= AVATAR_BUDGET[lod], "orçamento avatar LOD%d (%s): %d" % [lod, app["hair_style"], t])
			if HairBuilder.has_mesh(str(app["hair_style"])):
				check(av.hair.mesh != null and MeshUtil.triangle_count(av.hair.mesh) > 0, "cabelo gerado: %s" % app["hair_style"])
			av.free()
	print("    triângulos máx. por avatar (LOD0/1/2): %s" % [max_tris])
	print("    memória compartilhada das malhas do corpo: %.1f KB; por instância ~%.1f KB" % [
		PlayerAvatar.shared_memory_bytes() / 1024.0, PlayerAvatar.body_mesh(0).surface_get_array_len(0) * 48 / 1024.0 + 6.0])
	check(PlayerAvatar.shared_memory_bytes() < 16 * 1024 * 1024, "memória das malhas do corpo < 16 MB")
	# texturas compartilhadas do corpo (bake 2048²) e tangentes exportadas (normal map)
	var mat: ShaderMaterial = PlayerAvatar.body_material()
	for tp: String in ["nrm_tex", "mask_tex", "detail_skin", "detail_cloth"]:
		var tx: Texture2D = mat.get_shader_parameter(tp)
		check(tx != null, "textura do corpo: " + tp)
	check((mat.get_shader_parameter("nrm_tex") as Texture2D).get_width() == 2048, "normal map 2048²")
	var fmt: int = PlayerAvatar.body_mesh(0).surface_get_format(0)
	check((fmt & Mesh.ARRAY_FORMAT_TANGENT) != 0, "corpo exporta tangentes (bake)")
	for sn: String in ["age_adult", "mature", "aged", "bulk", "slim", "jaw_wide", "nose_big", "ears_big"]:
		check(_has_shape(PlayerAvatar.body_mesh(0), sn), "blend shape: " + sn)
	check(PlayerAvatar.hair_material().get_shader_parameter("cards_tex") != null, "textura de mechas dos cabelos")
	# cabelos todos diferentes entre si
	var sigs: Dictionary = {}
	for st: String in HairBuilder.STYLES:
		if HairBuilder.has_mesh(st):
			var m: ArrayMesh = HairBuilder.build(st, 0, 0.0)
			var aabb: AABB = m.get_aabb()
			sigs["%d|%s" % [MeshUtil.triangle_count(m), aabb.size.snappedf(0.01)]] = st
	check(sigs.size() == 14, "14 cortes com malha distintos entre si (%d)" % sigs.size())


func _has_shape(m: ArrayMesh, sn: String) -> bool:
	for i: int in m.get_blend_shape_count():
		if str(m.get_blend_shape_name(i)) == sn:
			return true
	return false


func _test_age_and_lod(root: Node3D) -> void:
	var av := PlayerAvatar.new()
	root.add_child(av)
	var app: Dictionary = AppearanceIds.default_appearance()
	app["height_cm"] = 0
	app["age"] = 15.0
	av.build(app, {}, 0)
	var h15: float = av.get_height()
	var w15: float = av.body.get_blend_shape_value(av.body.find_blend_shape_by_name(&"age_adult"))
	av.set_age(18.0)
	var h18: float = av.get_height()
	var w18: float = av.body.get_blend_shape_value(av.body.find_blend_shape_by_name(&"age_adult"))
	check(absf(h15 - 1.68) < 0.03, "idade: 15 anos ~1,68 m (%.2f)" % h15)
	check(absf(h18 - 1.80) < 0.03, "idade: 18 anos ~1,80 m (%.2f)" % h18)
	check(w15 == 0.0 and w18 == 1.0, "idade: blend shape 15->18")
	av.set_age(16.5)
	var w165: float = av.body.get_blend_shape_value(av.body.find_blend_shape_by_name(&"age_adult"))
	check(absf(w165 - 0.5) < 0.01, "idade: interpolação 16,5")
	av.set_age(26.0)
	var bulk: float = av.body.get_blend_shape_value(av.body.find_blend_shape_by_name(&"bulk"))
	check(bulk > 0.25, "idade: adulto ganha massa (%.2f)" % bulk)
	av.set_age(38.0)
	var ap: Vector4 = av.body.get_instance_shader_parameter("age_params")
	check(ap.x > 0.3 and ap.y > 0.5, "idade: veterano grisalho e com rugas")
	var hb: Vector3 = av.get_bone_global_transform("Head").origin
	av.set_lod(2)
	check(av.lod == 2 and MeshUtil.triangle_count(av.body.mesh) <= BODY_BUDGET[2], "LOD: troca para 2")
	check(av.get_bone_global_transform("Head").origin.distance_to(hb) < 0.01, "LOD: rig igual entre LODs")
	av.queue_free()


func _test_characters(root: Node3D) -> void:
	var list: Array = [CharacterFactory.referee(), CharacterFactory.coach(), CharacterFactory.scout(),
		CharacterFactory.child(), CharacterFactory.fan(["#c8102e", "#ffffff"], 2)]
	for c: PlayerAvatar in list:
		root.add_child(c)
		check(c.skeleton.get_bone_count() == 19, "personagem %s com rig" % c.name)
	check(absf((list[3] as PlayerAvatar).get_height() - 1.30) < 0.02, "criança ~1,30 m")
	for c: PlayerAvatar in list:
		c.queue_free()
	var vp: SubViewport = AvatarCatalog.make_preview(AppearanceIds.default_appearance(), {}, {"focus": "head"})
	root.add_child(vp)
	check(vp.get_node_or_null("PreviewRoot/Avatar") is PlayerAvatar, "preview do criador de jogador")
	AvatarCatalog.update_preview(vp, AppearanceIds.default_appearance().merged({"hair_style": "dreads"}, true))
	vp.queue_free()


func _test_props(root: Node3D) -> void:
	for lod: int in 3:
		var b: MeshInstance3D = BallBuilder.build(lod)
		check(MeshUtil.triangle_count(b.mesh) == [1280, 320, 80][lod], "bola LOD%d" % lod)
		var aabb: AABB = b.mesh.get_aabb()
		check(absf(aabb.size.x - 0.22) < 0.01, "bola com 22 cm")
		b.free()
	var g: Node3D = GoalBuilder.build({})
	root.add_child(g)
	check(g.get_node_or_null("Net") != null and g.get_node_or_null("Frame") != null, "gol com rede e traves")
	GoalBuilder.shake_net(g, Vector3(1, 1, 0), 1.0)
	g.queue_free()
	for kind: String in ["grama", "varzea", "ct_treino"]:
		var p: Node3D = PitchBuilder.build({"kind": kind})
		root.add_child(p)
		check(p.get_node_or_null("Ground") != null, "campo " + kind)
		check(p.get_node_or_null("GoalHome") != null and p.get_node_or_null("GoalAway") != null, "campo %s com gols" % kind)
		var gh: Node3D = p.get_node("GoalAway")
		if kind == "grama":
			check(is_equal_approx(gh.position.x, 52.5), "gol em x = +52,5")
		p.queue_free()


func _test_stadiums(root: Node3D) -> void:
	for t: String in StadiumBuilder.TYPES:
		for q: int in [0, 2]:
			var cfg := {"type": t, "name": "Teste", "capacity": 50000, "time_of_day": "noite" if q == 2 else "tarde"}
			var s: Node3D = StadiumBuilder.build(cfg, q)
			root.add_child(s)
			var tri: Dictionary = StadiumBuilder.count_triangles(s)
			check(int(tri["static"]) <= STADIUM_BUDGET, "estádio %s q%d <= 150k tri (%d)" % [t, q, tri["static"]])
			check(s.get_node_or_null("Environment") is WorldEnvironment and s.get_node_or_null("Sun") is DirectionalLight3D,
				"estádio %s com ambiente e luz" % t)
			if t in ["arena_moderna", "estadio_classico", "estadio_pequeno"]:
				var crowd: CrowdBuilder.Crowd = s.get_node_or_null("Crowd") as CrowdBuilder.Crowd
				check(crowd != null and crowd.person_count() > 100, "estádio %s com torcida" % t)
				if crowd:
					crowd.set_excitement(1.0)
					check(is_equal_approx(crowd.excitement, 1.0), "torcida: set_excitement")
				check(s.get_node_or_null("Benches") != null and s.get_node_or_null("AdBoards") != null, "estádio %s com bancos e placas" % t)
				StadiumBuilder.set_scoreboard_text(s, "CASA 1 x 0 VIS")
			if q == 2:
				print("    %s: %d tri estáticos + %d tri de torcida" % [t, tri["static"], tri["crowd"]])
			s.free()
