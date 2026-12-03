extends SceneTree
## Gera os MODELOS DE TESTE do importador dos modelos do dono (Agente 3E) em `tests/fixtures/modelos_dono/`.
## Eles imitam o que o dono vai mandar, mas com tudo "diferente" do contrato do jogo, para provar o retarget:
##
##   jogador_1.glb  estilo MIXAMO: ossos `mixamorig:*` (Spine/Spine1/Spine2, dedos, ToeBase, HeadTop_End),
##                  pose T, olhando para +Z, eixos de osso "Y ao longo do osso" (como o Mixamo), metros,
##                  materiais com nome (Pele, Camisa, Camisa_Detalhe, Calcao, Meiao, Chuteira, Solado, Cabelo),
##                  textura na camisa. Malha = LOD0 do placeholder (~50 mil triângulos).
##   jogador_2.glb  estilo UNREAL (mannequin): pelvis/spine_01..03/clavicle_l/upperarm_l/lowerarm_l/calf_l/ball_l +
##                  ossos de torção (twist), braços a 45°, olhando para +X, eixos "X ao longo do osso",
##                  em CENTÍMETROS (1,80 m = 180 unidades), UM material "Uniforme" + máscara
##                  `jogador_2_mascara.png` (R camisa, G calção, B meião, A chuteira). Malha = LOD1 (~10 mil).
##   jogador_4.glb  caixa SEM esqueleto (o importador deve recusar e cair no placeholder).
##
## Uso: /opt/godot47 --headless --path . -s res://tools/gerar_fixtures_modelos_dono.gd
## (depois rode `/opt/godot47 --headless --path . --import`). Não precisa de rede: tudo vem do gerador procedural.

const OUT := "res://tests/fixtures/modelos_dono/"
const J_NAMES := PlayerAvatar.BONES
const SKIN_RGB := Color(0.78, 0.56, 0.42)

var J: PackedVector3Array


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	J = PlayerAvatar.joints(1.0)
	_fixture_mixamo()
	_fixture_unreal()
	_fixture_sem_esqueleto()
	print("FIXTURES OK")
	quit()


# =============================================================================================== fonte (placeholder)

## Peças do placeholder (espaço do corpo do contrato, pose A, −Z frente) separadas por material.
## Cada peça: {name, pos, nrm, uv, col, bones, weights, idx, region}. `lod` escolhe a malha.
func _parts(lod: int, atlas: bool) -> Array:
	var out: Array = []
	# --- corpo (pele): tira a pele sempre coberta pelo uniforme (o dono também não modela pele por baixo da roupa)
	var bm: ArrayMesh = CgAssets.body(lod)
	var a: Array = bm.surface_get_arrays(0)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv2: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var c0: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
	var colr: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var n: int = pos.size()
	var covered := PackedByteArray()
	covered.resize(n)
	var vcol := PackedColorArray()
	vcol.resize(n)
	for i: int in n:
		var region: float = c0[i * 4]
		var ta: float = uv2[i].x
		var tl: float = uv2[i].y
		var cov: bool = false
		if region < 0.5:
			if ta >= 0.0 and ta < CgOutfit.SLEEVE_T - 0.02:
				cov = true
			elif tl >= 0.0 and (tl < CgOutfit.SHORTS_T - 0.02 or tl > CgOutfit.SOCK_TOP + 0.02):
				cov = true
			elif ta < -0.5 and tl < -0.5 and pos[i].y < 1.40 and pos[i].y > 0.75:
				cov = true
		covered[i] = 1 if cov else 0
		var c: Color = SKIN_RGB * lerpf(0.55, 1.0, colr[i].a)
		if region > 4.5 and region < 5.5:
			var r: float = uv[i].length()
			c = Color(0.93, 0.92, 0.9) if r > 0.47 else (Color(0.03, 0.02, 0.02) if r < 0.18 else Color(0.32, 0.2, 0.1))
		elif colr[i].r > 0.5:
			c = Color(0.62, 0.36, 0.33)
		elif colr[i].g > 0.52 and region > 0.5 and region < 1.5:
			c = Color(0.12, 0.08, 0.06)
		c.a = 1.0
		vcol[i] = c
	var body_tri := PackedInt32Array()
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for t: int in range(0, idx.size(), 3):
		if covered[idx[t]] and covered[idx[t + 1]] and covered[idx[t + 2]]:
			continue
		body_tri.append_array([idx[t], idx[t + 1], idx[t + 2]])
	out.append(_compact("Pele", a, body_tri, vcol, PackedVector2Array(), -1))
	# --- uniforme: separa as regiões do outfit (CUSTOM0.x) em materiais
	var om: ArrayMesh = CgAssets.outfit([CgOutfit.shirt_id("v", false), "shorts", "socks", CgBoot.BOOT_KIND], lod)
	var oa: Array = om.surface_get_arrays(0)
	var oc0: PackedFloat32Array = oa[Mesh.ARRAY_CUSTOM0]
	var opos: PackedVector3Array = oa[Mesh.ARRAY_VERTEX]
	var oidx: PackedInt32Array = oa[Mesh.ARRAY_INDEX]
	var groups: Dictionary = {}
	var order: Array[String] = ["Camisa", "Camisa_Detalhe", "Calcao", "Meiao", "Chuteira", "Solado"]
	for g: String in order:
		groups[g] = PackedInt32Array()
	for t: int in range(0, oidx.size(), 3):
		var reg: int = int(round(oc0[oidx[t] * 4]))
		var g: String = "Camisa"
		if reg == 12:
			g = "Camisa_Detalhe"
		elif reg >= 20 and reg < 30:
			g = "Calcao"
		elif reg >= 30 and reg < 40:
			g = "Meiao"
		elif reg == 52 or reg == 53:
			g = "Solado"
		elif reg >= 50:
			g = "Chuteira"
		var gl: PackedInt32Array = groups[g]
		gl.append_array([oidx[t], oidx[t + 1], oidx[t + 2]])
		groups[g] = gl
	# UV: posição de repouso (x, y) → textura; no atlas (jogador_2) cada peça numa coluna
	var ouv := PackedVector2Array()
	ouv.resize(opos.size())
	if atlas:
		var groups_vals: Dictionary = {}
		for g: String in order:
			var col: int = {"Camisa": 0, "Camisa_Detalhe": 0, "Calcao": 1, "Meiao": 2, "Chuteira": 3, "Solado": 3}[g]
			for k: int in (groups[g] as PackedInt32Array):
				ouv[k] = Vector2((float(col) + clampf(opos[k].x * 0.9 + 0.5, 0.02, 0.98)) * 0.25,
					clampf(1.0 - opos[k].y / 1.9, 0.01, 0.99))
			groups_vals[g] = true
		var all := PackedInt32Array()
		for g: String in order:
			all.append_array(groups[g])
		out.append(_compact("Uniforme", oa, all, PackedColorArray(), ouv, -1))
	else:
		for k: int in opos.size():
			ouv[k] = Vector2(opos[k].x * 0.9 + 0.5, 1.0 - opos[k].y / 1.9)
		for g: String in order:
			if (groups[g] as PackedInt32Array).size() > 0:
				out.append(_compact(g, oa, groups[g], PackedColorArray(), ouv, -1))
	# --- cabelo (espaço do osso Head → corpo; peso 1 na cabeça)
	var hm: ArrayMesh = CgAssets.hair("curto", lod)
	if hm:
		var ha: Array = hm.surface_get_arrays(0)
		var hp: PackedVector3Array = ha[Mesh.ARRAY_VERTEX]
		var moved := PackedVector3Array()
		for v: Vector3 in hp:
			moved.append(v + J[4])
		ha[Mesh.ARRAY_VERTEX] = moved
		var hidx: PackedInt32Array = ha[Mesh.ARRAY_INDEX]
		out.append(_compact("Cabelo", ha, hidx, PackedColorArray(), PackedVector2Array(), 4))
	return out


## Compacta os vértices usados pelos triângulos `tri` (os índices viram locais).
func _compact(nm: String, a: Array, tri: PackedInt32Array, vcol: PackedColorArray, uv_over: PackedVector2Array,
		rigid_bone: int) -> Dictionary:
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var bones: PackedInt32Array = a[Mesh.ARRAY_BONES] if a[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var wts: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS] if a[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var src_uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
	var remap: Dictionary = {}
	var o_pos := PackedVector3Array()
	var o_nrm := PackedVector3Array()
	var o_uv := PackedVector2Array()
	var o_col := PackedColorArray()
	var o_b := PackedInt32Array()
	var o_w := PackedFloat32Array()
	var o_idx := PackedInt32Array()
	for k: int in tri:
		if not remap.has(k):
			remap[k] = o_pos.size()
			o_pos.append(pos[k])
			o_nrm.append(nrm[k])
			if uv_over.size() > 0:
				o_uv.append(uv_over[k])
			elif src_uv.size() > 0:
				o_uv.append(src_uv[k])
			else:
				o_uv.append(Vector2.ZERO)
			if vcol.size() > 0:
				o_col.append(vcol[k])
			if rigid_bone >= 0:
				o_b.append_array([rigid_bone, 0, 0, 0])
				o_w.append_array([1.0, 0.0, 0.0, 0.0])
			else:
				for q: int in 4:
					o_b.append(bones[k * 4 + q])
					o_w.append(wts[k * 4 + q])
		o_idx.append(remap[k])
	return {"name": nm, "pos": o_pos, "nrm": o_nrm, "uv": o_uv, "col": o_col, "bones": o_b, "weights": o_w, "idx": o_idx}


# =============================================================================================== pose e esqueleto

## Pose dos braços: rotação global (giro mínimo) que leva o braço da pose A do contrato à direção `arm_dir`
## (no lado esquerdo; o direito é espelhado). Devolve rotações globais por osso do contrato e as juntas posadas.
func _pose(arm_dir_left: Vector3) -> Dictionary:
	var rot: Array[Basis] = []
	rot.resize(19)
	for i: int in 19:
		rot[i] = Basis.IDENTITY
	var P := PackedVector3Array(J)
	for side: int in 2:
		var ua: int = 6 if side == 0 else 10
		var tgt: Vector3 = arm_dir_left if side == 0 else Vector3(-arm_dir_left.x, arm_dir_left.y, arm_dir_left.z)
		var d1: Vector3 = (J[ua + 1] - J[ua]).normalized()
		var r1 := Basis(Quaternion(d1, tgt.normalized()))
		var d2: Vector3 = r1 * (J[ua + 2] - J[ua + 1]).normalized()
		var r2 := Basis(Quaternion(d2, tgt.normalized())) * r1
		rot[ua] = r1
		rot[ua + 1] = r2
		rot[ua + 2] = r2
		P[ua + 1] = J[ua] + r1 * (J[ua + 1] - J[ua])
		P[ua + 2] = P[ua + 1] + r2 * (J[ua + 2] - J[ua + 1])
	return {"rot": rot, "P": P}


## Aplica a pose (LBS com os pesos do contrato) às peças.
func _apply_pose(parts: Array, pose: Dictionary) -> void:
	var rot: Array = pose["rot"]
	var P: PackedVector3Array = pose["P"]
	var M: Array[Transform3D] = []
	for i: int in 19:
		M.append(Transform3D(rot[i], P[i]) * Transform3D(Basis.IDENTITY, -J[i]))
	for d: Dictionary in parts:
		var pos: PackedVector3Array = d["pos"]
		var nrm: PackedVector3Array = d["nrm"]
		var b: PackedInt32Array = d["bones"]
		var w: PackedFloat32Array = d["weights"]
		for v: int in pos.size():
			var p := Vector3.ZERO
			var nn := Vector3.ZERO
			for q: int in 4:
				var wt: float = w[v * 4 + q]
				if wt <= 0.0:
					continue
				p += (M[b[v * 4 + q]] * pos[v]) * wt
				nn += (M[b[v * 4 + q]].basis * nrm[v]) * wt
			pos[v] = p
			nrm[v] = nn.normalized()
		d["pos"] = pos
		d["nrm"] = nrm


## Base de um osso com o eixo `along` ("y" Mixamo / "x" Unreal) apontando de `a` para `b`.
func _bone_basis(a: Vector3, b: Vector3, along: String, roll_ref: Vector3) -> Basis:
	var u: Vector3 = (b - a).normalized()
	if u.length() < 0.5:
		u = Vector3.UP
	var r: Vector3 = roll_ref - u * u.dot(roll_ref)
	if r.length() < 0.01:
		r = Vector3.FORWARD - u * u.dot(Vector3.FORWARD)
	r = r.normalized()
	var third: Vector3 = u.cross(r).normalized()
	if along == "y":
		return Basis(r, u, -third).orthonormalized()  # X = roll_ref, Y = osso, Z = X × Y
	return Basis(u, r, u.cross(r)).orthonormalized()   # X = osso


## Monta Skeleton3D + MeshInstance3D com Skin a partir de uma lista de ossos
## [{name, parent(idx), head(Vector3), tail(Vector3)}] (posições já na pose/orientação finais).
func _build_scene(root_name: String, bones: Array, along: String, parts: Array, materials: Dictionary,
		remap_weights: Callable) -> Node3D:
	var root := Node3D.new()
	root.name = root_name
	var sk := Skeleton3D.new()
	sk.name = "Armature"
	root.add_child(sk)
	sk.owner = root
	var globals: Array[Transform3D] = []
	for i: int in bones.size():
		var bd: Dictionary = bones[i]
		sk.add_bone(str(bd["name"]))
		var roll: Vector3 = Vector3(0, 0, 1) if absf(((bd["tail"] as Vector3) - (bd["head"] as Vector3)).normalized().y) > 0.7 \
			else Vector3.UP
		globals.append(Transform3D(_bone_basis(bd["head"], bd["tail"], along, roll), bd["head"]))
	for i: int in bones.size():
		var p: int = int((bones[i] as Dictionary)["parent"])
		if p >= 0:
			sk.set_bone_parent(i, p)
		var local: Transform3D = globals[i] if p < 0 else globals[p].affine_inverse() * globals[i]
		sk.set_bone_rest(i, local)
		sk.set_bone_pose(i, local)
	var skin := Skin.new()
	for i: int in bones.size():
		skin.add_named_bind(str((bones[i] as Dictionary)["name"]), globals[i].affine_inverse())
	var mesh := ArrayMesh.new()
	for d: Dictionary in parts:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = d["pos"]
		arr[Mesh.ARRAY_NORMAL] = d["nrm"]
		arr[Mesh.ARRAY_TEX_UV] = d["uv"]
		if (d["col"] as PackedColorArray).size() > 0:
			arr[Mesh.ARRAY_COLOR] = d["col"]
		var nb: Dictionary = remap_weights.call(d)
		arr[Mesh.ARRAY_BONES] = nb["bones"]
		arr[Mesh.ARRAY_WEIGHTS] = nb["weights"]
		arr[Mesh.ARRAY_INDEX] = d["idx"]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var si: int = mesh.get_surface_count() - 1
		mesh.surface_set_name(si, str(d["name"]))
		mesh.surface_set_material(si, materials[d["name"]])
	var mi := MeshInstance3D.new()
	mi.name = "Corpo"
	mi.mesh = mesh
	sk.add_child(mi)
	mi.owner = root
	mi.skin = skin
	mi.skeleton = NodePath("..")
	return root


func _mat(nm: String, c: Color, tex: Texture2D = null, vcol: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.resource_name = nm
	m.albedo_color = c
	m.roughness = 0.8
	if tex:
		m.albedo_texture = tex
	if vcol:
		m.vertex_color_use_as_albedo = true
	return m


## Textura de tecido (branca com trama e uma faixa) — o jogo multiplica pela cor do time.
func _fabric(size: int, atlas: bool) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	for y: int in size:
		for x: int in size:
			var v: float = 0.93 + 0.05 * sin(float(x) * 1.7) * sin(float(y) * 1.3)
			var u: float = float(x) / float(size)
			var vv: float = float(y) / float(size)
			if not atlas and absf(vv - 0.38) < 0.012:
				v *= 0.72   # friso horizontal no peito (detalhe que deve sobreviver ao tingimento)
			if atlas and u > 0.75:
				v = 0.85 + 0.1 * float((x / 6 + y / 6) % 2)
			img.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(img)


func _write(root: Node3D, path: String) -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	var err: int = doc.append_from_scene(root, st)
	if err != OK:
		push_error("GLTF append falhou: %d" % err)
		return
	err = doc.write_to_filesystem(st, ProjectSettings.globalize_path(path))
	print("  gravado ", path, " (", err, ")")
	root.free()


## Troca um texto no JSON de um .glb (refaz o preenchimento e os tamanhos dos blocos).
func _patch_glb(path: String, from: String, to: String) -> void:
	var raw: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var json_len: int = raw.decode_u32(12)
	var json: String = raw.slice(20, 20 + json_len).get_string_from_utf8().replace(from, to)
	var jb: PackedByteArray = json.strip_edges(false, true).to_utf8_buffer()
	while jb.size() % 4 != 0:
		jb.append(0x20)
	var rest: PackedByteArray = raw.slice(20 + json_len)
	var out := PackedByteArray()
	out.resize(20)
	out.encode_u32(0, 0x46546C67)
	out.encode_u32(4, 2)
	out.encode_u32(12, jb.size())
	out.encode_u32(16, 0x4E4F534A)
	out.append_array(jb)
	out.append_array(rest)
	out.encode_u32(8, out.size())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(out)
	f.close()


# =============================================================================================== jogador_1 (Mixamo)

func _fixture_mixamo() -> void:
	var parts: Array = _parts(0, false)
	var pose: Dictionary = _pose(Vector3(-1, 0, 0))   # pose T
	_apply_pose(parts, pose)
	var P: PackedVector3Array = pose["P"]
	var hand_dir_l: Vector3 = (P[8] - P[7]).normalized()
	var hand_dir_r: Vector3 = (P[12] - P[11]).normalized()
	var mx := "mixamorigCOLON"   # o Godot não aceita ':' em nome de osso: trocado por ':' direto no .glb (_patch_glb)
	# lista de ossos (Spine1 extra, dedos, dedos do pé, pontas)
	var bones: Array = []
	var add := func(nm: String, parent: int, head: Vector3, tail: Vector3) -> int:
		bones.append({"name": mx + nm, "parent": parent, "head": head, "tail": tail})
		return bones.size() - 1
	var spine2 := Vector3(0, 1.38, 0.02)
	var hips: int = add.call("Hips", -1, P[0], P[1])
	var sp: int = add.call("Spine", hips, P[1], P[2])
	var sp1: int = add.call("Spine1", sp, P[2], spine2)
	var sp2: int = add.call("Spine2", sp1, spine2, P[3])
	var nk: int = add.call("Neck", sp2, P[3], P[4])
	var hd: int = add.call("Head", nk, P[4], P[4] + Vector3(0, 0.2, 0))
	add.call("HeadTop_End", hd, P[4] + Vector3(0, 0.2, 0), P[4] + Vector3(0, 0.3, 0))
	var finger_bones: Dictionary = {}
	for s: int in 2:
		var side: String = "Left" if s == 0 else "Right"
		var o: int = 0 if s == 0 else 4
		var hdir: Vector3 = hand_dir_l if s == 0 else hand_dir_r
		var sh: int = add.call(side + "Shoulder", sp2, P[5 + o], P[6 + o])
		var ar: int = add.call(side + "Arm", sh, P[6 + o], P[7 + o])
		var fa: int = add.call(side + "ForeArm", ar, P[7 + o], P[8 + o])
		var hn: int = add.call(side + "Hand", fa, P[8 + o], P[8 + o] + hdir * 0.09)
		var f1: int = add.call(side + "HandIndex1", hn, P[8 + o] + hdir * 0.09, P[8 + o] + hdir * 0.13)
		var f2: int = add.call(side + "HandIndex2", f1, P[8 + o] + hdir * 0.13, P[8 + o] + hdir * 0.16)
		add.call(side + "HandIndex3", f2, P[8 + o] + hdir * 0.16, P[8 + o] + hdir * 0.18)
		var th: int = add.call(side + "HandThumb1", hn, P[8 + o] + hdir * 0.03 + Vector3(0, 0, 0.03),
			P[8 + o] + hdir * 0.07 + Vector3(0, 0, 0.05))
		finger_bones[s] = {"hand": hn, "f1": f1, "f2": f2, "thumb": th}
	var toe: Dictionary = {}
	for s: int in 2:
		var side: String = "Left" if s == 0 else "Right"
		var o: int = 0 if s == 0 else 3
		var up: int = add.call(side + "UpLeg", hips, P[13 + o], P[14 + o])
		var lg: int = add.call(side + "Leg", up, P[14 + o], P[15 + o])
		var ft: int = add.call(side + "Foot", lg, P[15 + o], P[15 + o] + Vector3(0, -0.06, -0.13))
		var tb: int = add.call(side + "ToeBase", ft, P[15 + o] + Vector3(0, -0.06, -0.13), P[15 + o] + Vector3(0, -0.07, -0.2))
		add.call(side + "Toe_End", tb, P[15 + o] + Vector3(0, -0.07, -0.2), P[15 + o] + Vector3(0, -0.07, -0.25))
		toe[s] = {"foot": ft, "toe": tb}
	# os ossos foram definidos olhando para −Z (contrato); o arquivo olha para +Z: gira 180° tudo (osso e malha)
	var flip := Basis(Vector3.UP, PI)
	for bd: Dictionary in bones:
		bd["head"] = flip * (bd["head"] as Vector3)
		bd["tail"] = flip * (bd["tail"] as Vector3)
	# o pé do Mixamo aponta para a frente (+Z depois do giro): toe tail já foi girado junto
	for d: Dictionary in parts:
		var pos: PackedVector3Array = d["pos"]
		var nrm: PackedVector3Array = d["nrm"]
		for v: int in pos.size():
			pos[v] = flip * pos[v]
			nrm[v] = flip * nrm[v]
		d["pos"] = pos
		d["nrm"] = nrm
	# contrato → Mixamo (pesos): Chest se divide em Spine1/Spine2 pela altura; dedos e ponta do pé ganham pesos
	var c2m: Dictionary = {0: hips, 1: sp, 2: sp1, 3: nk, 4: hd}
	var names_side: Array = ["Shoulder", "Arm", "ForeArm", "Hand"]
	for s: int in 2:
		for k: int in 4:
			c2m[5 + k + (0 if s == 0 else 4)] = _find(bones, mx + ("Left" if s == 0 else "Right") + names_side[k])
		var legn: Array = ["UpLeg", "Leg", "Foot"]
		for k: int in 3:
			c2m[13 + k + (0 if s == 0 else 3)] = _find(bones, mx + ("Left" if s == 0 else "Right") + legn[k])
	var hand_l: Vector3 = flip * P[8]
	var hand_r: Vector3 = flip * P[12]
	var hdl: Vector3 = flip * hand_dir_l
	var hdr: Vector3 = flip * hand_dir_r
	var remap := func(d: Dictionary) -> Dictionary:
		var b: PackedInt32Array = d["bones"]
		var w: PackedFloat32Array = d["weights"]
		var pos: PackedVector3Array = d["pos"]
		var nb := PackedInt32Array()
		var nw := PackedFloat32Array()
		nb.resize(b.size())
		nw.resize(w.size())
		for v: int in pos.size():
			for q: int in 4:
				var cb: int = b[v * 4 + q]
				var mb: int = int(c2m[cb])
				if cb == 2 and pos[v].y > 1.38:
					mb = sp2
				elif cb == 8 or cb == 12:
					var s: int = 0 if cb == 8 else 1
					var along: float = (pos[v] - (hand_l if s == 0 else hand_r)).dot(hdl if s == 0 else hdr)
					if along > 0.13:
						mb = finger_bones[s]["f2"]
					elif along > 0.09:
						mb = finger_bones[s]["f1"]
				elif cb == 15 or cb == 18:
					var s2: int = 0 if cb == 15 else 1
					if pos[v].z > (flip * P[15 + (0 if s2 == 0 else 3)]).z + 0.11:
						mb = toe[s2]["toe"]
				nb[v * 4 + q] = mb
				nw[v * 4 + q] = w[v * 4 + q]
		return {"bones": nb, "weights": nw}
	var fabric: ImageTexture = _fabric(256, false)
	var mats: Dictionary = {
		"Pele": _mat("Pele", Color.WHITE, null, true),
		"Camisa": _mat("Camisa", Color(0.95, 0.95, 0.95), fabric),
		"Camisa_Detalhe": _mat("Camisa_Detalhe", Color(0.9, 0.9, 0.9)),
		"Calcao": _mat("Calcao", Color(0.92, 0.92, 0.92)),
		"Meiao": _mat("Meiao", Color(0.92, 0.92, 0.92)),
		"Chuteira": _mat("Chuteira", Color(0.9, 0.9, 0.9)),
		"Solado": _mat("Solado", Color(0.85, 0.85, 0.82)),
		"Cabelo": _mat("Cabelo", Color(0.13, 0.08, 0.05)),
	}
	var root: Node3D = _build_scene("Jogador1_Mixamo", bones, "y", parts, mats, remap)
	_write(root, OUT + "jogador_1.glb")
	_patch_glb(OUT + "jogador_1.glb", "mixamorigCOLON", "mixamorig:")
	var f := FileAccess.open(OUT + "jogador_1.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"nome": "Teste Mixamo", "apelido": "Mixa",
		"comentario": "Modelo de TESTE gerado por tools/gerar_fixtures_modelos_dono.gd (não é do dono)"}, "  "))
	f.close()


func _find(bones: Array, nm: String) -> int:
	for i: int in bones.size():
		if str((bones[i] as Dictionary)["name"]) == nm:
			return i
	return -1


# =============================================================================================== jogador_2 (Unreal)

func _fixture_unreal() -> void:
	var parts: Array = _parts(1, true)
	var pose: Dictionary = _pose(Vector3(-1, -1, 0).normalized())   # braços a 45°
	_apply_pose(parts, pose)
	var P: PackedVector3Array = pose["P"]
	var bones: Array = []
	var add := func(nm: String, parent: int, head: Vector3, tail: Vector3) -> int:
		bones.append({"name": nm, "parent": parent, "head": head, "tail": tail})
		return bones.size() - 1
	var root_b: int = add.call("root", -1, Vector3.ZERO, Vector3(0, 0, -0.1))
	var pelvis: int = add.call("pelvis", root_b, P[0], P[1])
	var s1: int = add.call("spine_01", pelvis, P[1], Vector3(0, 1.19, 0.008))
	var s2: int = add.call("spine_02", s1, Vector3(0, 1.19, 0.008), P[2])
	var s3: int = add.call("spine_03", s2, P[2], P[3])
	var nk: int = add.call("neck_01", s3, P[3], P[4])
	var hd: int = add.call("head", nk, P[4], P[4] + Vector3(0, 0.2, 0))
	var c2u: Dictionary = {0: pelvis, 1: s1, 2: s3, 3: nk, 4: hd}
	var twist: Dictionary = {}
	for s: int in 2:
		var sf: String = "_l" if s == 0 else "_r"
		var o: int = 0 if s == 0 else 4
		var cl: int = add.call("clavicle" + sf, s3, P[5 + o], P[6 + o])
		var ua: int = add.call("upperarm" + sf, cl, P[6 + o], P[7 + o])
		var la: int = add.call("lowerarm" + sf, ua, P[7 + o], P[8 + o])
		var hn: int = add.call("hand" + sf, la, P[8 + o], P[8 + o] + (P[8 + o] - P[7 + o]).normalized() * 0.1)
		var uat: int = add.call("upperarm_twist_01" + sf, ua, P[6 + o].lerp(P[7 + o], 0.5), P[7 + o])
		var lat: int = add.call("lowerarm_twist_01" + sf, la, P[7 + o].lerp(P[8 + o], 0.6), P[8 + o])
		c2u[5 + o] = cl
		c2u[6 + o] = ua
		c2u[7 + o] = la
		c2u[8 + o] = hn
		twist[6 + o] = [uat, P[6 + o], P[7 + o]]
		twist[7 + o] = [lat, P[7 + o], P[8 + o]]
		var lo: int = 0 if s == 0 else 3
		var th: int = add.call("thigh" + sf, pelvis, P[13 + lo], P[14 + lo])
		var cf: int = add.call("calf" + sf, th, P[14 + lo], P[15 + lo])
		var ft: int = add.call("foot" + sf, cf, P[15 + lo], P[15 + lo] + Vector3(0, -0.06, -0.13))
		add.call("ball" + sf, ft, P[15 + lo] + Vector3(0, -0.06, -0.13), P[15 + lo] + Vector3(0, -0.07, -0.2))
		var tt: int = add.call("thigh_twist_01" + sf, th, P[13 + lo].lerp(P[14 + lo], 0.5), P[14 + lo])
		c2u[13 + lo] = th
		c2u[14 + lo] = cf
		c2u[15 + lo] = ft
		twist[13 + lo] = [tt, P[13 + lo], P[14 + lo]]
	# pesos: metade final dos braços/coxas vai para o osso de torção (como no mannequin)
	var spine_mid: float = 1.19
	var remap := func(d: Dictionary) -> Dictionary:
		var b: PackedInt32Array = d["bones"]
		var w: PackedFloat32Array = d["weights"]
		var pos: PackedVector3Array = d["pos"]
		var nb := PackedInt32Array()
		var nw := PackedFloat32Array()
		nb.resize(b.size())
		nw.resize(w.size())
		for v: int in pos.size():
			for q: int in 4:
				var cb: int = b[v * 4 + q]
				var mb: int = int(c2u[cb])
				if cb == 1 and pos[v].y > spine_mid:
					mb = s2
				elif twist.has(cb):
					var tw: Array = twist[cb]
					var a0: Vector3 = tw[1]
					var a1: Vector3 = tw[2]
					var t: float = (pos[v] - a0).dot((a1 - a0).normalized()) / (a1 - a0).length()
					if t > 0.5:
						mb = int(tw[0])
				nb[v * 4 + q] = mb
				nw[v * 4 + q] = w[v * 4 + q]
		return {"bones": nb, "weights": nw}
	# orientação: o contrato olha para −Z; o arquivo olha para +X (gira −90° em Y) e fica em CENTÍMETROS
	var rot := Basis(Vector3.UP, PI * 0.5)   # −Z → −X ... (frente vira +X com o sinal abaixo)
	rot = Basis(Vector3.UP, -PI * 0.5)
	const CM := 100.0
	for bd: Dictionary in bones:
		bd["head"] = rot * (bd["head"] as Vector3) * CM
		bd["tail"] = rot * (bd["tail"] as Vector3) * CM
	for d: Dictionary in parts:
		var pos: PackedVector3Array = d["pos"]
		var nrm: PackedVector3Array = d["nrm"]
		for v: int in pos.size():
			pos[v] = rot * pos[v] * CM
			nrm[v] = rot * nrm[v]
		d["pos"] = pos
		d["nrm"] = nrm
	# a divisão de pesos usa posições de antes da rotação: refaz com as posições finais
	var inv := rot.inverse()
	var remap_final := func(d: Dictionary) -> Dictionary:
		var tmp: Dictionary = d.duplicate()
		var pp := PackedVector3Array()
		for v: Vector3 in (d["pos"] as PackedVector3Array):
			pp.append(inv * v / CM)
		tmp["pos"] = pp
		return remap.call(tmp)
	var mats: Dictionary = {
		"Pele": _mat("Pele", Color.WHITE, null, true),
		"Uniforme": _mat("Uniforme", Color.WHITE, _fabric(512, true)),
		"Cabelo": _mat("Cabelo", Color(0.06, 0.04, 0.03)),
	}
	var root: Node3D = _build_scene("Jogador2_Unreal", bones, "x", parts, mats, remap_final)
	_write(root, OUT + "jogador_2.glb")
	# máscara do uniforme: colunas do atlas → R camisa, G calção, B meião, A chuteira
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y: int in 256:
		for x: int in 256:
			var col: int = x / 64
			var c := Color(0, 0, 0, 0)
			if col == 0:
				c.r = 1.0
			elif col == 1:
				c.g = 1.0
			elif col == 2:
				c.b = 1.0
			else:
				c.a = 1.0
			img.set_pixel(x, y, c)
	img.save_png(ProjectSettings.globalize_path(OUT + "jogador_2_mascara.png"))


# =============================================================================================== jogador_4 (sem esqueleto)

func _fixture_sem_esqueleto() -> void:
	var root := Node3D.new()
	root.name = "Caixa"
	var mi := MeshInstance3D.new()
	mi.name = "Caixa"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.5, 1.8, 0.3)
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bm.get_mesh_arrays())
	mi.mesh = am
	root.add_child(mi)
	mi.owner = root
	_write(root, OUT + "jogador_4.glb")
