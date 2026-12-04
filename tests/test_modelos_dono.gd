extends RefCounted
## Testes dos MODELOS DO DONO (Agente 3E): mapeamento de ossos (Mixamo, Rigify, Unreal, Unity, Biped, contrato,
## hierarquia sem nomes), adaptação dos fixtures (tests/fixtures/modelos_dono: Mixamo em pose T olhando para +Z;
## Unreal em cm, braços a 45°, olhando para +X, com máscara), RETARGET (pose final dos ossos-chave igual à do
## placeholder em várias ações + malha acompanhando o esqueleto), troca de cor, LOD, fallback, exclusividade do
## modelo do usuário e set_age sem efeito visual.

const FIX := "res://tests/fixtures/modelos_dono/"
const KEY_BONES: Array[String] = ["Head", "HandL", "HandR", "ForearmL", "ForearmR", "FootL", "FootR", "ShinL", "ShinR", "Chest"]
const ACTIONS: Array = [["run", 0.3], ["shoot", -1.0], ["pass", -1.0], ["header_jump", -1.0], ["gk_dive_left", 0.5],
	["celebrate_salto_soco", 0.42], ["celebrate_coracao", 0.6], ["slide_tackle", 0.5]]

var failures: Array[String] = []
var passed: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append(label)
		printerr("  [FALHOU] ", label)


func run(host: Node) -> Array[String]:
	var root := Node3D.new()
	root.name = "TestModelosDono"
	host.add_child(root)
	var old_dir: String = ModelosDono.search_dir
	_test_name_mapping()
	_test_hierarchy_mapping()
	_test_material_slots()
	_test_exclusivity()
	ModelosDono.search_dir = FIX
	ModelosDono.clear_cache()
	_test_fixtures()
	_test_retarget(root)
	_test_colors_lod(root)
	_test_fallback(root)
	ModelosDono.search_dir = old_dir
	ModelosDono.clear_cache()
	_test_default_folder()
	_test_premade_lod_names()
	_test_auto_rig(root)
	await host.get_tree().process_frame
	root.queue_free()
	await host.get_tree().process_frame
	print("  testes dos modelos do dono: %d ok, %d falhas" % [passed, failures.size()])
	return failures


# ------------------------------------------------------------------------------------------ esqueletos sintéticos

## Esqueleto com as juntas do contrato e nomes da convenção. `names`: osso do contrato -> nome ("" = não existe);
## `spine_extra`: nomes de ossos de coluna extras entre Spine e Chest; `extras`: [[nome, pai(contrato), offset]].
func _skel(names: Dictionary, spine_extra: Array = [], extras: Array = []) -> Dictionary:
	var J: PackedVector3Array = PlayerAvatar.joints(1.0)
	var n := PackedStringArray()
	var par := PackedInt32Array()
	var pos := PackedVector3Array()
	var idx: Dictionary = {}
	for i: int in 19:
		var b: String = PlayerAvatar.BONES[i]
		var pb: int = PlayerAvatar.PARENTS[i]
		var parent: int = -1 if pb < 0 else int(idx[PlayerAvatar.BONES[pb]])
		if b == "Chest" and spine_extra.size() > 0:
			for k: int in spine_extra.size():
				n.append(str(spine_extra[k]))
				par.append(parent)
				pos.append(J[1].lerp(J[2], float(k + 1) / float(spine_extra.size() + 1)))
				parent = n.size() - 1
		n.append(str(names[b]))
		par.append(parent)
		pos.append(J[i])
		idx[b] = n.size() - 1
	for e: Array in extras:
		n.append(str(e[0]))
		par.append(int(idx[str(e[1])]))
		pos.append(J[PlayerAvatar.BONES.find(str(e[1]))] + (e[2] as Vector3))
	return {"names": n, "parents": par, "pos": pos, "idx": idx}


func _check_map(label: String, sk: Dictionary, expect: Dictionary, conv: String = "") -> void:
	var r: Dictionary = OwnerBoneMap.map_skeleton(sk["names"], sk["parents"], sk["pos"])
	var bad: PackedStringArray = []
	for b: String in expect:
		var got: int = int(r["map"][b])
		var got_name: String = (sk["names"] as PackedStringArray)[got] if got >= 0 else "-"
		if got_name != str(expect[b]):
			bad.append("%s=%s (esperado %s)" % [b, got_name, expect[b]])
	check(bad.is_empty(), "mapeamento %s: %s" % [label, ", ".join(bad)])
	if conv != "":
		check(str(r["convention"]) == conv, "convenção %s detectada (%s)" % [conv, r["convention"]])


func _names_from(fmt: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for b: String in PlayerAvatar.BONES:
		out[b] = fmt[b]
	return out


func _test_name_mapping() -> void:
	# Mixamo (com o ':' trocado por '_' como o Godot importa) + Spine1/Spine2, dedos e pontas
	var mx: Dictionary = {"Hips": "mixamorig_Hips", "Spine": "mixamorig_Spine", "Chest": "mixamorig_Spine2",
		"Neck": "mixamorig_Neck", "Head": "mixamorig_Head"}
	var side_mx: Dictionary = {"Shoulder": "Shoulder", "UpperArm": "Arm", "Forearm": "ForeArm", "Hand": "Hand",
		"Thigh": "UpLeg", "Shin": "Leg", "Foot": "Foot"}
	for s: String in ["L", "R"]:
		for k: String in side_mx:
			mx[k + s] = "mixamorig_%s%s" % ["Left" if s == "L" else "Right", side_mx[k]]
	var sk: Dictionary = _skel(mx, ["mixamorig_Spine1"], [["mixamorig_LeftHandIndex1", "HandL", Vector3(-0.08, -0.05, 0)],
		["mixamorig_LeftHandThumb1", "HandL", Vector3(-0.03, -0.03, -0.03)], ["mixamorig_LeftHandPinky1", "HandL", Vector3(-0.07, -0.06, 0.02)],
		["mixamorig_LeftToeBase", "FootL", Vector3(0, -0.06, -0.13)], ["mixamorig_HeadTop_End", "Head", Vector3(0, 0.2, 0)]])
	var exp_mx: Dictionary = mx.duplicate()
	exp_mx["Chest"] = "mixamorig_Spine2"   # Spine1 fica a 0,5 da coluna; Spine2 é o osso de peito mais perto de 0,54? ver abaixo
	var r: Dictionary = OwnerBoneMap.map_skeleton(sk["names"], sk["parents"], sk["pos"])
	var chest_name: String = (sk["names"] as PackedStringArray)[int(r["map"]["Chest"])]
	check(chest_name in ["mixamorig_Spine1", "mixamorig_Spine2"], "Mixamo: peito em Spine1/Spine2 (%s)" % chest_name)
	exp_mx.erase("Chest")
	_check_map("Mixamo", sk, exp_mx, "mixamo")
	# com o ':' original (FBX/arquivos que preservam o nome)
	var mx2: Dictionary = {}
	for b: String in mx:
		mx2[b] = str(mx[b]).replace("mixamorig_", "mixamorig:")
	_check_map("Mixamo com ':'", _skel(mx2), mx2)
	# Rigify (DEF-): "spine" é o quadril, .001 coluna, .003 peito, .004 pescoço, .006 cabeça
	var rg: Dictionary = {"Hips": "DEF-spine", "Spine": "DEF-spine.001", "Chest": "DEF-spine.003",
		"Neck": "DEF-spine.004", "Head": "DEF-spine.006"}
	var side_rg: Dictionary = {"Shoulder": "shoulder", "UpperArm": "upper_arm", "Forearm": "forearm", "Hand": "hand",
		"Thigh": "thigh", "Shin": "shin", "Foot": "foot"}
	for s: String in ["L", "R"]:
		for k: String in side_rg:
			rg[k + s] = "DEF-%s.%s" % [side_rg[k], s]
	_check_map("Rigify", _skel(rg, ["DEF-spine.002"], [["DEF-upper_arm.L.001", "UpperArmL", Vector3(-0.06, -0.14, 0)],
		["DEF-toe.L", "FootL", Vector3(0, -0.06, -0.13)], ["DEF-f_index.01.L", "HandL", Vector3(-0.05, -0.08, 0)]]), rg, "rigify")
	# Blender simples (metarig sem prefixo): upper_arm.L etc. com "Hips/Spine/Chest"
	var bl: Dictionary = {"Hips": "Hips", "Spine": "Spine", "Chest": "Chest", "Neck": "Neck", "Head": "Head"}
	for s: String in ["L", "R"]:
		for k: String in side_rg:
			bl[k + s] = "%s.%s" % [side_rg[k], s]
	_check_map("Blender", _skel(bl), bl)
	# Unreal (UE4/UE5 mannequin): spine_01..03, clavicle, upperarm, lowerarm, calf, ball, twist
	var ue: Dictionary = {"Hips": "pelvis", "Spine": "spine_01", "Chest": "spine_03", "Neck": "neck_01", "Head": "head"}
	var side_ue: Dictionary = {"Shoulder": "clavicle", "UpperArm": "upperarm", "Forearm": "lowerarm", "Hand": "hand",
		"Thigh": "thigh", "Shin": "calf", "Foot": "foot"}
	for s: String in ["L", "R"]:
		for k: String in side_ue:
			ue[k + s] = "%s_%s" % [side_ue[k], s.to_lower()]
	_check_map("Unreal", _skel(ue, ["spine_02"], [["upperarm_twist_01_l", "UpperArmL", Vector3(-0.06, -0.14, 0)],
		["lowerarm_twist_01_l", "ForearmL", Vector3(-0.05, -0.12, 0)], ["ball_l", "FootL", Vector3(0, -0.06, -0.13)],
		["thigh_twist_01_r", "ThighR", Vector3(0, -0.2, 0)], ["index_01_l", "HandL", Vector3(-0.05, -0.08, 0)]]), ue, "unreal")
	# Unity/VRM/Godot humanoide
	var un: Dictionary = {"Hips": "Hips", "Spine": "Spine", "Chest": "UpperChest", "Neck": "Neck", "Head": "Head"}
	var side_un: Dictionary = {"Shoulder": "Shoulder", "UpperArm": "UpperArm", "Forearm": "LowerArm", "Hand": "Hand",
		"Thigh": "UpperLeg", "Shin": "LowerLeg", "Foot": "Foot"}
	for s: String in ["L", "R"]:
		for k: String in side_un:
			un[k + s] = "%s%s" % ["Left" if s == "L" else "Right", side_un[k]]
	_check_map("Unity", _skel(un, ["Chest"]), un, "unity")
	var vrm: Dictionary = {}
	for b: String in un:
		vrm[b] = "J_Bip_C_" + str(un[b]) if not (str(un[b]).begins_with("Left") or str(un[b]).begins_with("Right")) \
			else "J_Bip_%s_%s" % ["L" if str(un[b]).begins_with("Left") else "R", str(un[b]).trim_prefix("Left").trim_prefix("Right")]
	_check_map("VRM", _skel(vrm, ["J_Bip_C_Chest"]), vrm)
	# 3ds Max Biped
	var bp: Dictionary = {"Hips": "Bip01 Pelvis", "Spine": "Bip01 Spine", "Chest": "Bip01 Spine2", "Neck": "Bip01 Neck",
		"Head": "Bip01 Head"}
	var side_bp: Dictionary = {"Shoulder": "Clavicle", "UpperArm": "UpperArm", "Forearm": "Forearm", "Hand": "Hand",
		"Thigh": "Thigh", "Shin": "Calf", "Foot": "Foot"}
	for s: String in ["L", "R"]:
		for k: String in side_bp:
			bp[k + s] = "Bip01 %s %s" % [s, side_bp[k]]
	_check_map("Biped", _skel(bp, ["Bip01 Spine1"]), bp)
	# o próprio contrato
	var ct: Dictionary = {}
	for b: String in PlayerAvatar.BONES:
		ct[b] = b
	_check_map("contrato", _skel(ct), ct, "contrato")
	# classificação isolada
	check(OwnerBoneMap.classify("mixamorig:LeftForeArm")["slot"] == "forearm", "classify: ForeArm")
	check(OwnerBoneMap.classify("mixamorig_RightUpLeg")["side"] == "R", "classify: lado R")
	check(bool(OwnerBoneMap.classify("upperarm_twist_01_l")["extra"]), "classify: twist é extra")
	check(bool(OwnerBoneMap.classify("mixamorig_LeftHandIndex2")["extra"]), "classify: dedo é extra")
	check(OwnerBoneMap.classify("calf_r")["slot"] == "shin", "classify: calf = canela")


func _test_hierarchy_mapping() -> void:
	# nomes sem significado: o mapeamento sai só da hierarquia/posições (dedos nas mãos, dedo do pé para −Z)
	var gen: Dictionary = {}
	var k: int = 0
	for b: String in PlayerAvatar.BONES:
		gen[b] = "osso%02d" % k
		k += 1
	var extras: Array = []
	for s: String in ["L", "R"]:
		var sx: float = -1.0 if s == "L" else 1.0
		for f: int in 3:
			extras.append(["dedo%s%d" % [s, f], "Hand" + s, Vector3(sx * 0.05, -0.08, -0.02 + 0.02 * f)])
		extras.append(["pe%s" % s, "Foot" + s, Vector3(0, -0.06, -0.13)])
	var sk: Dictionary = _skel(gen, [], extras)
	var r: Dictionary = OwnerBoneMap.map_skeleton(sk["names"], sk["parents"], sk["pos"])
	var bad: PackedStringArray = []
	for b: String in PlayerAvatar.BONES:
		if int(r["map"][b]) != int(sk["idx"][b]):
			bad.append(b)
	check(bad.is_empty(), "mapeamento por hierarquia (nomes genéricos): errados %s" % ", ".join(bad))
	check(str(r["how"]["UpperArmL"]) == "hierarquia", "hierarquia marcada no relatório")


func _test_material_slots() -> void:
	var cases: Dictionary = {"Camisa": 1, "Camisa_Detalhe": 2, "gola": 2, "Shorts": 3, "Calção": 3, "Meião": 4,
		"socks": 4, "Chuteira": 5, "Boots.001": 5, "Luvas": 6, "Pele": -1, "Body_Skin": -1, "Cabelo": -1, "Solado": -1,
		"Material.001": -1, "Olhos": -1}
	for nm: String in cases:
		check(OwnerModelAdapter.slot_for([nm], false) == int(cases[nm]), "material '%s' → slot %d" % [nm, cases[nm]])
	check(OwnerModelAdapter.slot_for(["Uniforme"], true) == 0, "material 'Uniforme' com máscara → máscara")
	check(OwnerModelAdapter.slot_for(["Uniforme"], false) == -1, "material 'Uniforme' sem máscara → original")
	check(OwnerModelAdapter.slot_for(["Material.003", "", "Camisa"], false) == 1, "nome do objeto vale quando o material é genérico")


func _test_exclusivity() -> void:
	var counts: Array[int] = [0, 0, 0, 0, 0, 0]
	for i: int in 400:
		var m: int = ModelosDono.model_for_player("p%d" % i)
		check(m >= 1 and m <= 5, "model_for_player no intervalo")
		counts[m] += 1
	check(counts.slice(1).min() > 40, "os 5 modelos são usados (%s)" % str(counts.slice(1)))
	check(ModelosDono.model_for_player("abc") == ModelosDono.model_for_player("abc"), "atribuição determinística")
	for um: int in range(1, 6):
		var used: Dictionary = {}
		var ok: bool = true
		for i: int in 60:
			var pid: String = "time-%d" % i
			var m: int = ModelosDono.team_model(pid, "time-7", um)
			if pid == "time-7":
				ok = ok and m == um
			else:
				ok = ok and m != um
				used[m] = true
		check(ok, "modelo %d exclusivo do usuário no time" % um)
		check(used.size() == 4, "colegas usam os outros 4 modelos (%d)" % used.size())
	check(ModelosDono.team_model("x", "", 0) == ModelosDono.model_for_player("x"), "sem usuário: sem exclusividade")
	# no motor da partida (mesma regra usada na montagem dos 22 e do banco)
	var e := MatchEngine.new()
	e.user_side = "home"
	e.user_player_id = "u1"
	e.config = {"user_model_id": 3}
	var bad: int = 0
	for i: int in 40:
		if e.model_id_for("home", {"id": "h%d" % i}) == 3:
			bad += 1
	check(bad == 0, "partida: nenhum colega com o modelo do usuário")
	check(e.model_id_for("home", {"id": "u1"}) == 3, "partida: usuário com o modelo escolhido")
	var away_has: bool = false
	for i: int in 40:
		away_has = away_has or e.model_id_for("away", {"id": "a%d" % i}) == 3
	check(away_has, "partida: adversários podem usar o modelo 3")
	e.free()


# ------------------------------------------------------------------------------------------ fixtures

func _test_fixtures() -> void:
	var J: PackedVector3Array = PlayerAvatar.joints(1.0)
	for id: int in [1, 2]:
		check(ModelosDono.has_owner_file(id), "fixture %d presente" % id)
		var d: OwnerModelData = ModelosDono.owner_data(id)
		check(d != null and d.ok, "fixture %d adaptado (%s)" % [id, d.errors if d else "null"])
		if d == null or not d.ok:
			continue
		check(absf(d.height - 1.81) < 0.04, "fixture %d: altura ~1,80 m (%.3f)" % [id, d.height])
		var miny: float = 1e9
		for s: int in d.meshes[0].get_surface_count():
			for v: Vector3 in (d.meshes[0].surface_get_arrays(s)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				miny = minf(miny, v.y)
		check(absf(miny) < 0.002, "fixture %d: pés em y = 0 (%.4f)" % [id, miny])
		check(d.joints[6].x < -0.1 and d.joints[10].x > 0.1, "fixture %d: esquerda = −X" % id)
		check(d.eye.z < d.joints[4].z - 0.03, "fixture %d: rosto para −Z" % id)
		check(absf(d.joints[0].x) < 0.001 and absf(d.joints[0].z) < 0.001, "fixture %d: quadril centrado" % id)
		for seg: Array in [[6, 7], [7, 8], [10, 11], [13, 14], [14, 15]]:
			var a: Vector3 = d.joints[seg[1]] - d.joints[seg[0]]
			var b: Vector3 = J[seg[1]] - J[seg[0]]
			check(rad_to_deg(a.angle_to(b)) < 2.0, "fixture %d: %s→%s na pose A do contrato" % [id,
				PlayerAvatar.BONES[seg[0]], PlayerAvatar.BONES[seg[1]]])
		var all_named: bool = true
		for b: String in PlayerAvatar.BONES:
			all_named = all_named and str(d.mapping_how[b]) == "nome"
		check(all_named, "fixture %d: 19 ossos mapeados por nome" % id)
		check(d.extra_bones.size() >= 8, "fixture %d: ossos extras (dedos/twist/pontas) seguem o pai" % id)
	var d1: OwnerModelData = ModelosDono.owner_data(1)
	var d2: OwnerModelData = ModelosDono.owner_data(2)
	if d1 and d1.ok:
		check(d1.convention == "mixamo" and d1.orientation.contains("+Z"), "fixture 1: Mixamo olhando para +Z")
		check(float(d1.corrections.get("UpperArmL→ForearmL", 0.0)) > 60.0, "fixture 1: pose T corrigida (~66°)")
		check(d1.scale_applied == 1.0, "fixture 1: em metros, sem escala")
	if d2 and d2.ok:
		check(d2.convention == "unreal" and d2.orientation.contains("+X"), "fixture 2: Unreal olhando para +X")
		check(absf(d2.scale_applied - 0.01) < 0.0005, "fixture 2: centímetros → metros (×%.4f)" % d2.scale_applied)
		check(float(d2.corrections.get("UpperArmR→ForearmR", 0.0)) > 15.0, "fixture 2: braços a 45° corrigidos")
		for t: Dictionary in d2.textures:
			check(str(t["compress"]) == "VRAM" and bool(t["mipmaps"]), "textura %s comprimida (VRAM) com mipmaps" % str(t["path"]).get_file())


# ------------------------------------------------------------------------------------------ retarget

func _pose(av: PlayerAvatar, action: String, at: float) -> void:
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
	an.seek(at * clip.duration if at >= 0.0 else clip.contacts[0])


## Posição de cada osso-chave relativa ao avatar, dividida pela altura (compara corpos de tamanhos diferentes).
func _key_pose(av: PlayerAvatar) -> Dictionary:
	var out: Dictionary = {}
	var inv: Transform3D = av.global_transform.affine_inverse()
	for b: String in KEY_BONES:
		out[b] = (inv * av.get_bone_global_transform(b).origin) / av.get_height()
	return out


## Skinning na CPU (LOD0): centro dos vértices com peso > 0,9 no osso, depois da pose.
func _skinned_center(av: PlayerAvatar, bone: String) -> Vector3:
	var sk: Skeleton3D = av.skeleton
	var bi: int = av.get_bone_index(bone)
	var m: ArrayMesh = av.body.mesh
	var c := Vector3.ZERO
	var n: int = 0
	var J: PackedVector3Array = av.owner_model.joints
	for s: int in m.get_surface_count():
		var a: Array = m.surface_get_arrays(s)
		var pp: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bb: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var ww: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		for v: int in range(0, pp.size(), 3):
			if bb[v * 4] != bi or ww[v * 4] < 0.9:
				continue
			var p := Vector3.ZERO
			for q: int in 4:
				var b: int = bb[v * 4 + q]
				p += (sk.get_bone_global_pose(b) * Transform3D(Basis.IDENTITY, -J[b]) * pp[v]) * ww[v * 4 + q]
			c += p
			n += 1
	return sk.global_transform * (c / maxf(n, 1.0)) if n > 0 else Vector3.INF


func _test_retarget(root: Node3D) -> void:
	for id: int in [1, 2]:
		if not ModelosDono.using_owner(id):
			check(false, "retarget: fixture %d indisponível" % id)
			continue
		var worst: float = 0.0
		var worst_at: String = ""
		for act: Array in ACTIONS:
			var ref := PlayerAvatar.new()
			ref.build(ModelosDono.appearance(1), {}, 0)
			root.add_child(ref)
			var own: PlayerAvatar = ModelosDono.build(id, {}, 0)
			root.add_child(own)
			own.position = Vector3(3, 0, 0)
			_pose(ref, str(act[0]), float(act[1]))
			_pose(own, str(act[0]), float(act[1]))
			var a: Dictionary = _key_pose(ref)
			var b: Dictionary = _key_pose(own)
			for bn: String in KEY_BONES:
				var dd: float = (a[bn] as Vector3).distance_to(b[bn])
				if dd > worst:
					worst = dd
					worst_at = "%s/%s" % [act[0], bn]
			# a malha acompanha o esqueleto (vértices da mão/pé/cabeça perto da junta na pose final)
			for bn: String in ["HandR", "FootL", "Head", "ForearmL"]:
				var c: Vector3 = _skinned_center(own, bn)
				var j: Vector3 = own.get_bone_global_transform(bn).origin
				var lim: float = 0.16 if bn != "ForearmL" else 0.2
				check(c != Vector3.INF and c.distance_to(j) < lim, "fixture %d %s: malha de %s acompanha o osso (%.3f m)" % [
					id, act[0], bn, c.distance_to(j) if c != Vector3.INF else -1.0])
			ref.free()
			own.free()
		check(worst < 0.045, "fixture %d: pose final dos ossos-chave = placeholder em %d ações (pior %.3f × altura em %s)" % [
			id, ACTIONS.size(), worst, worst_at])


# ------------------------------------------------------------------------------------------ cor, LOD, fallback

func _test_colors_lod(root: Node3D) -> void:
	if not ModelosDono.using_owner(1):
		return
	var red: Dictionary = {"primary": "#ff0000", "secondary": "#00ff00", "shorts": "#0000ff", "socks": "#ffff00", "number": 9, "name": "TESTE"}
	var av: PlayerAvatar = ModelosDono.build(1, red, 0)
	root.add_child(av)
	check(av.owner_model != null, "build usa o modelo do dono quando o arquivo existe")
	check(av.skeleton.get_bone_count() == 19 and av.skeleton.get_bone_name(10) == "UpperArmR", "rig do contrato (19 ossos, mesma ordem)")
	var rest_ok: bool = true
	for i: int in 19:
		rest_ok = rest_ok and av.skeleton.get_bone_rest(i).basis.is_equal_approx(Basis.IDENTITY)
	check(rest_ok, "repouso com base identidade em todos os ossos")
	check(Color(av.body.get_instance_shader_parameter("shirt_color")).is_equal_approx(Color.RED), "cor da camisa por instância")
	check(Color(av.body.get_instance_shader_parameter("shorts_color")).is_equal_approx(Color.BLUE), "cor do calção por instância")
	av.set_kit({"primary": "#123456"})
	check(Color(av.body.get_instance_shader_parameter("shirt_color")).is_equal_approx(Color("#123456")), "set_kit troca a cor")
	var slots: Dictionary = {}
	var m: ArrayMesh = av.body.mesh
	for s: int in m.get_surface_count():
		var mat: Material = m.surface_get_material(s)
		slots[m.surface_get_name(s)] = int((mat as ShaderMaterial).get_shader_parameter("slot")) if mat is ShaderMaterial else -1
	check(slots.get("Camisa", -9) == 1 and slots.get("Calcao", -9) == 3 and slots.get("Meiao", -9) == 4 \
		and slots.get("Chuteira", -9) == 5 and slots.get("Camisa_Detalhe", -9) == 2, "materiais do uniforme por nome (%s)" % str(slots))
	check(slots.get("Pele", -9) == -1 and slots.get("Cabelo", -9) == -1 and slots.get("Solado", -9) == -1, "pele/cabelo/solado mantêm o material do dono")
	var av2: PlayerAvatar = ModelosDono.build(1, {"primary": "#0000ff"}, 0)
	root.add_child(av2)
	check(av2.body.mesh == av.body.mesh, "malha compartilhada entre instâncias")
	check(av2.body.mesh.surface_get_material(1) == av.body.mesh.surface_get_material(1), "material compartilhado entre instâncias")
	check(av.number_label != null and av.number_label.text == "9" and av.number_label.position.z > 0.05, "número nas costas")
	var hb: Vector3 = av.get_bone_global_transform("Head").origin
	var d: OwnerModelData = av.owner_model
	check(d.lod_tris[0] > d.lod_tris[1] and d.lod_tris[1] > d.lod_tris[2], "LODs decrescentes %s" % str(d.lod_tris))
	check(d.lod_tris[1] <= 9000 and d.lod_tris[2] <= 4500, "LOD1/LOD2 dentro do orçamento (%s)" % str(d.lod_tris))
	av.set_lod(2)
	check(av.body.mesh == d.meshes[2] and av.triangle_count() == d.lod_tris[2], "set_lod troca para o LOD2")
	check(av.get_bone_global_transform("Head").origin.distance_to(hb) < 0.001, "rig igual entre LODs")
	var h0: float = av.get_height()
	av.set_age(15.0)
	check(av.get_height() == h0 and av.body.mesh == d.meshes[2], "set_age não muda o modelo do dono")
	var ht: Transform3D = av.get_head_transform()
	check(ht.origin.y > hb.y and ht.origin.z < hb.z, "câmera 1ª pessoa entre os olhos (%s)" % str(ht.origin))
	# máscara (fixture 2): um material "Uniforme" com mask_tex
	if ModelosDono.using_owner(2):
		var m2: ArrayMesh = ModelosDono.owner_data(2).meshes[0]
		var found: bool = false
		for s: int in m2.get_surface_count():
			var mat: Material = m2.surface_get_material(s)
			if mat is ShaderMaterial and int((mat as ShaderMaterial).get_shader_parameter("slot")) == 0:
				found = (mat as ShaderMaterial).get_shader_parameter("mask_tex") != null
		check(found, "máscara do uniforme aplicada (jogador_2_mascara.png)")
	av.free()
	av2.free()


func _test_fallback(root: Node3D) -> void:
	check(not ModelosDono.has_owner_file(3), "fixture 3 ausente (de propósito)")
	var a3: PlayerAvatar = ModelosDono.build(3, {}, 1)
	root.add_child(a3)
	check(a3.owner_model == null and a3.outfit != null and a3.skeleton.get_bone_count() == 19, "sem arquivo → placeholder")
	a3.free()
	var d4: OwnerModelData = ModelosDono.owner_data(4)
	check(d4 != null and not d4.ok and d4.errors.size() > 0, "arquivo sem esqueleto → erro explicado")
	var a4: PlayerAvatar = ModelosDono.build(4, {}, 1)
	root.add_child(a4)
	check(a4.owner_model == null and a4.body.mesh != null, "arquivo com erro → placeholder")
	a4.free()
	check(ModelosDono.info(1)["name"] == "Teste Mixamo" and ModelosDono.info(1)["nickname"] == "Mixa", "jogador_1.json: nome/apelido")


func _test_default_folder() -> void:
	# a pasta oficial existe com o guia; sem os arquivos do dono o jogo usa o placeholder
	check(FileAccess.file_exists(ModelosDono.DIR + "LEIA-ME.md"), "assets/jogadores_dono/LEIA-ME.md existe")
	for id: int in range(1, 6):
		if not ModelosDono.has_owner_file(id):
			var av: PlayerAvatar = ModelosDono.build(id, {}, 2)
			check(av.owner_model == null, "modelo %d sem arquivo → placeholder" % id)
			av.free()


# ------------------------------------------------------------------------------------------ auto-rig (Agente 3F)

func _test_premade_lod_names() -> void:
	check(OwnerModelAdapter.premade_lod_level("jogador_1_LOD1") == 1, "LOD pronto: _LOD1 → 1")
	check(OwnerModelAdapter.premade_lod_level("Corpo_lod2") == 2, "LOD pronto: _lod2 → 2")
	check(OwnerModelAdapter.premade_lod_level("jogador_1") == 0, "sem sufixo → LOD0")


## Modelo SEM esqueleto (Meshy AI, só POSITION/NORMAL) processado por tools/modelos_dono/processar.py em
## assets/jogadores_dono/processados/: o jogo usa o processado (auto-rig de 19 ossos, pesos normalizados com até 4
## influências, regiões do uniforme na máscara, LODs prontos 30k/7k/2k).
func _test_auto_rig(root: Node3D) -> void:
	var info_path: String = ModelosDono.DIR + "processados/jogador_1_info.json"
	if not FileAccess.file_exists(info_path):
		print("  (auto-rig: sem assets/jogadores_dono/processados/jogador_1 — teste pulado)")
		return
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(info_path))
	var src: String = ModelosDono.DIR + str(info.get("fonte", ""))
	check(FileAccess.file_exists(src), "auto-rig: original intacto na pasta (%s)" % src.get_file())
	check(ModelosDono.owner_file(1).ends_with("processados/jogador_1.glb"), "auto-rig: o jogo usa processados/jogador_1.glb")
	# o original não tem esqueleto (por isso o auto-rig) — confere no JSON do glTF
	var raw := FileAccess.get_file_as_bytes(src)
	var jlen: int = raw.decode_u32(12)
	var gj: Variant = JSON.parse_string(raw.slice(20, 20 + jlen).get_string_from_utf8())
	check(gj is Dictionary and not (gj as Dictionary).has("skins"), "auto-rig: original sem esqueleto/skin")
	var d: OwnerModelData = ModelosDono.owner_data(1)
	check(d != null and d.ok, "auto-rig: modelo adaptado (%s)" % str(d.errors if d else "null"))
	if d == null or not d.ok:
		return
	check(d.auto_rig_source == str(info.get("fonte", "")), "auto-rig: origem registrada (%s)" % d.auto_rig_source)
	check(d.convention == "contrato", "auto-rig: ossos com os nomes do contrato (%s)" % d.convention)
	var all_named: bool = true
	for b: String in PlayerAvatar.BONES:
		all_named = all_named and str(d.mapping_how.get(b, "")) == "nome"
	check(all_named and PlayerAvatar.BONES.size() == 19, "auto-rig: 19 ossos do contrato mapeados")
	check(absf(d.height - 1.80) < 0.03, "auto-rig: altura ~1,80 m (%.3f)" % d.height)
	check(d.lods_premade, "auto-rig: LODs prontos do arquivo")
	check(d.lod_tris[0] <= 30000 and d.lod_tris[0] >= 20000, "auto-rig: LOD0 20–30 mil tri (%d)" % d.lod_tris[0])
	check(d.lod_tris[1] >= 6000 and d.lod_tris[1] <= 8000, "auto-rig: LOD1 6–8 mil tri (%d)" % d.lod_tris[1])
	check(d.lod_tris[2] >= 1500 and d.lod_tris[2] <= 2500, "auto-rig: LOD2 ~2 mil tri (%d)" % d.lod_tris[2])
	check(d.meshes[0].get_surface_count() == 1 and (RenderingServer.mesh_get_surface(d.meshes[0].get_rid(), 0).get("lods", []) as Array).is_empty(),
		"auto-rig: LOD0 com 1 superfície e sem LODs automáticos do Godot (costuras de UV intactas)")
	# pesos: até 4 influências por vértice, soma 1, ossos válidos — em todos os LODs
	for l: int in 3:
		var bad: int = 0
		var n: int = 0
		for s: int in d.meshes[l].get_surface_count():
			var arr: Array = d.meshes[l].surface_get_arrays(s)
			var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var bi: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			check(w.size() == (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() * 4, "auto-rig LOD%d: 4 pesos por vértice" % l)
			for i: int in range(0, w.size(), 4):
				var sum: float = w[i] + w[i + 1] + w[i + 2] + w[i + 3]
				n += 1
				if absf(sum - 1.0) > 0.01 or bi[i] < 0 or bi[i] >= 19:
					bad += 1
		check(n > 0 and bad == 0, "auto-rig LOD%d: pesos normalizados (%d de %d fora)" % [l, bad, n])
	# regiões: todas as peças achadas, em alturas plausíveis; a máscara tem os 4 canais
	var reg: Dictionary = info.get("regioes", {})
	var cnt: Dictionary = reg.get("vertices_por_regiao", {})
	for k: String in ["pele", "cabelo", "camisa", "calcao", "meiao", "chuteira"]:
		check(int(cnt.get(k, 0)) > 1000, "auto-rig: região %s detectada (%d vértices)" % [k, int(cnt.get(k, 0))])
	var pl: Dictionary = reg.get("pernaR", {})
	var cy: float = float(pl.get("chuteira_y", 0))
	var my: float = float(pl.get("meiao_y", 0))
	var sy: float = float(pl.get("calcao_y", 0))
	var hy: float = float(reg.get("camisa_y", 0))
	check(cy > 0.05 and cy < my and my < sy and sy < hy and hy < float(reg.get("pescoco_y", 0)),
		"auto-rig: chuteira < meião < calção < camisa < pescoço (%.2f %.2f %.2f %.2f)" % [cy, my, sy, hy])
	var mask_img: Image = Image.load_from_file(ProjectSettings.globalize_path(ModelosDono.DIR + "processados/jogador_1_mascara.png"))
	if mask_img != null:
		var small: Image = mask_img.duplicate()
		small.resize(128, 128, Image.INTERPOLATE_NEAREST)
		var seen := [false, false, false, false]
		for yy: int in 128:
			for xx: int in 128:
				var c: Color = small.get_pixel(xx, yy)
				for ch: int in 4:
					if [c.r, c.g, c.b, c.a][ch] > 0.5:
						seen[ch] = true
		check(seen == [true, true, true, true], "auto-rig: máscara com camisa/calção/meião/chuteira (%s)" % str(seen))
	# avatar: anima, troca LOD e a malha acompanha o esqueleto
	var av: PlayerAvatar = ModelosDono.build(1, {"primary": "#00ff00"}, 0)
	root.add_child(av)
	check(av.owner_model == d and av.skeleton.get_bone_count() == 19, "auto-rig: avatar com o modelo e 19 ossos")
	for act: Array in [["run", 0.3], ["celebrate_salto_soco", 0.42], ["gk_dive_left", 0.5]]:
		_pose(av, str(act[0]), float(act[1]))
		for bn: String in ["HandR", "FootL", "Head"]:
			var c: Vector3 = _skinned_center(av, bn)
			var j: Vector3 = av.get_bone_global_transform(bn).origin
			check(c != Vector3.INF and c.distance_to(j) < 0.16, "auto-rig %s: malha de %s acompanha o osso (%.3f m)" % [
				act[0], bn, c.distance_to(j) if c != Vector3.INF else -1.0])
	av.set_lod(2)
	check(av.body.mesh == d.meshes[2], "auto-rig: set_lod(2) usa o LOD2 pronto")
	av.free()
