class_name OwnerModelAdapter
extends RefCounted
## Importador/adaptador dos MODELOS DO DONO (Agente 3E; docs/MODELOS_DO_DONO.md, assets/jogadores_dono/LEIA-ME.md).
## Recebe a cena importada pelo Godot (GLB/glTF/FBX) e devolve um OwnerModelData pronto para o PlayerAvatar:
##
##   1. acha o Skeleton3D e as malhas (com Skin, ou rígidas presas a um osso);
##   2. mapeia os ossos para os 19 do contrato (OwnerBoneMap: nomes Mixamo/Rigify/UE/Unity + hierarquia);
##   3. normaliza a ORIENTAÇÃO (frente −Z, +X direita do personagem, +Y cima) pelos próprios ossos
##      (cabeça − quadril = cima; perna/braço direito − esquerdo = direita);
##   4. RETARGET: calcula, segmento por segmento (coluna, pescoço, clavículas, braços, antebraços, coxas, canelas),
##      a rotação de correção entre o repouso do modelo (pose T, eixos de osso quaisquer) e o repouso do contrato
##      (pose A, base identidade) e "assa" a malha nessa pose (skinning linear com os pesos originais). O novo
##      esqueleto tem base de repouso identidade — exatamente o contrato — então as 75 ações do animador funcionam
##      sem nenhuma conversão por frame (custo zero na partida). Ossos extras (dedos, torção, pontas) somam o peso
##      no osso mapeado mais próximo acima deles;
##   5. normaliza a ESCALA (1 unidade = 1 m; arquivo em cm ou fora de 1,3–2,3 m vira 1,80 m) e põe os pés em y = 0;
##   6. materiais: camisa/detalhe/calção/meião/chuteira/luvas (por nome) ou máscara RGBA viram um ShaderMaterial
##      compartilhado (owner_kit.gdshader) com a textura do dono × cor do time por instance uniform;
##   7. LOD1/LOD2 por ImporterMesh.generate_lods (meshoptimizer), com vértices compactados.
##
##   OwnerModelAdapter.adapt(raiz_da_cena, {source, json: {...}, mask: Texture2D, model_id}) -> OwnerModelData
##   OwnerModelAdapter.slot_for(nomes, tem_mascara) -> int     (classificação de materiais; ver SLOT_*)

const VERSION := 1
const KIT_SHADER: Shader = preload("res://scripts/models/shaders/owner_kit.gdshader")
const BONES := PlayerAvatar.BONES
const PARENTS := PlayerAvatar.PARENTS

enum {SLOT_KEEP = -1, SLOT_MASK = 0, SLOT_SHIRT, SLOT_SHIRT2, SLOT_SHORTS, SLOT_SOCKS, SLOT_BOOTS, SLOT_GLOVES}
const SLOT_NAMES: Dictionary = {-1: "original", 0: "máscara", 1: "camisa", 2: "detalhe da camisa", 3: "calção",
	4: "meião", 5: "chuteira", 6: "luvas"}
## Palavras (sem acento, minúsculas) nos nomes de material/superfície/objeto. KEEP é testado primeiro.
const KEEP_WORDS: Array[String] = ["pele", "skin", "cabelo", "hair", "olho", "eye", "dente", "teeth", "sola",
	"sole", "trava", "stud", "cilio", "lash", "sobrancelha", "brow", "barba", "beard", "unha", "nail", "rosto",
	"face", "cabeca", "corpo_nu", "body_skin", "lingua", "tongue", "escudo", "badge", "logo", "numero", "number"]
const SLOT_WORDS: Array = [
	[SLOT_GLOVES, ["luva", "glove"]],
	[SLOT_SHIRT2, ["gola", "detalhe", "collar", "trim", "punho", "cuff", "friso", "listra", "secundari"]],
	[SLOT_SHIRT, ["camisa", "shirt", "jersey", "camiseta", "blusa", "manga", "sleeve", "top"]],
	[SLOT_SHORTS, ["calcao", "short", "bermuda"]],
	[SLOT_SOCKS, ["meiao", "meia", "sock", "stocking"]],
	[SLOT_BOOTS, ["chuteira", "boot", "shoe", "cleat", "tenis", "calcado"]],
]
const MASK_WORDS: Array[String] = ["uniforme", "uniform", "kit", "roupa", "outfit", "cloth", "traje"]
const REQUIRED: Array[String] = ["Hips", "Head", "UpperArmL", "ForearmL", "HandL", "UpperArmR", "ForearmR",
	"HandR", "ThighL", "ShinL", "FootL", "ThighR", "ShinR", "FootR"]
## Segmentos alinhados ao contrato (índices do contrato: de a até b), na ordem pai → filho.
const SEGMENTS: Array = [[1, 2], [2, 3], [3, 4], [5, 6], [6, 7], [7, 8], [9, 10], [10, 11], [11, 12],
	[13, 14], [14, 15], [16, 17], [17, 18]]
## CUSTOM0 = posição de repouso (x, y, z) em metros: padrões da camisa (listras etc.) no shader.
const CUSTOM_FLAGS: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
## Metas de triângulos dos LODs gerados (docs/ORCAMENTO.md: LOD1 ~5 mil, LOD2 ~1,5 mil).
const LOD_TARGETS: Array[int] = [0, 6000, 1800]


static func _plain(s: String) -> String:
	var t: String = s.to_lower()
	var from: String = "áàâãäéèêëíìîïóòôõöúùûüç"
	var to: String = "aaaaaeeeeiiiiooooouuuuc"
	for i: int in from.length():
		t = t.replace(from[i], to[i])
	return t


## Classifica uma superfície pelos nomes (material, superfície, objeto — nessa ordem de prioridade).
static func slot_for(names: Array, has_mask: bool) -> int:
	for nm: Variant in names:
		var s: String = _plain(str(nm))
		if s.strip_edges() == "":
			continue
		for w: String in KEEP_WORDS:
			if s.find(w) >= 0:
				return SLOT_KEEP
		for pair: Array in SLOT_WORDS:
			for w: String in pair[1]:
				if s.find(w) >= 0:
					return int(pair[0])
		for w: String in MASK_WORDS:
			if s.find(w) >= 0:
				return SLOT_MASK if has_mask else SLOT_KEEP
	return SLOT_KEEP


static func _rel(node: Node, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var n: Node = node
	while n != null and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


static func _find_skeleton(root: Node) -> Skeleton3D:
	var best: Skeleton3D = null
	for n: Node in root.find_children("*", "Skeleton3D", true, false):
		var s: Skeleton3D = n
		if best == null or s.get_bone_count() > best.get_bone_count():
			best = s
	if best == null and root is Skeleton3D:
		best = root
	return best


static func _subtree(children: Array, i: int, out: Array[int]) -> void:
	out.append(i)
	for c: int in children[i]:
		_subtree(children, c, out)


# ================================================================================================ adaptação

static func adapt(root: Node, opts: Dictionary = {}) -> OwnerModelData:
	var t0: int = Time.get_ticks_msec()
	var d := OwnerModelData.new()
	d.source = str(opts.get("source", ""))
	d.model_id = int(opts.get("model_id", 0))
	var js: Dictionary = opts.get("json", {})
	d.meta = js
	var mask: Texture2D = opts.get("mask", null)
	var sk: Skeleton3D = _find_skeleton(root)
	if sk == null or sk.get_bone_count() < 10:
		d.fail("o modelo não tem esqueleto (Skeleton3D) com ossos suficientes — exporte com a armadura/rig")
		return d
	var nb: int = sk.get_bone_count()
	d.source_bones = nb
	var T_sk: Transform3D = _rel(sk, root)
	var G: Array[Transform3D] = []      # repouso global de cada osso (espaço da raiz da cena)
	var names := PackedStringArray()
	var parents := PackedInt32Array()
	var pos := PackedVector3Array()
	var children: Array = []
	for b: int in nb:
		G.append(T_sk * sk.get_bone_global_rest(b))
		names.append(sk.get_bone_name(b))
		parents.append(sk.get_bone_parent(b))
		pos.append(G[b].origin)
		children.append(PackedInt32Array())
	for b: int in nb:
		if parents[b] >= 0:
			var ch: PackedInt32Array = children[parents[b]]
			ch.append(b)
			children[parents[b]] = ch
	# --- malhas
	var parts: Array[Dictionary] = []   # {mi, skin, rigid_bone, xform}
	var deform := PackedByteArray()
	deform.resize(nb)
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.mesh == null or mi.mesh.get_surface_count() == 0:
			continue
		var has_bones: bool = (mi.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_BONES) != 0
		var msk: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D if not mi.skeleton.is_empty() else null
		if has_bones and (msk == sk or msk == null):
			var skin: Skin = mi.skin
			if skin == null:
				skin = sk.create_skin_from_rest_transforms()
			var bind_bone := PackedInt32Array()
			for i: int in skin.get_bind_count():
				var bb: int = skin.get_bind_bone(i)
				if bb < 0:
					bb = sk.find_bone(str(skin.get_bind_name(i)))
				bind_bone.append(bb)
				if bb >= 0:
					deform[bb] = 1
			parts.append({"mi": mi, "skin": skin, "bind_bone": bind_bone, "rigid": -1, "xform": _rel(mi, root)})
		else:
			var rb: int = -1
			var xf: Transform3D = _rel(mi, root)
			var p: Node = mi.get_parent()
			while p != null and p != root:
				if p is BoneAttachment3D:
					rb = sk.find_bone((p as BoneAttachment3D).bone_name)
					if rb >= 0:
						xf = G[rb] * _rel(mi, p)
					break
				p = p.get_parent()
			parts.append({"mi": mi, "skin": null, "bind_bone": PackedInt32Array(), "rigid": rb, "xform": xf})
	# LODs prontos no arquivo (nós "<nome>_LOD1"/"_LOD2", ex.: gerados por tools/modelos_dono/processar.py):
	# usados no lugar dos LODs automáticos (mesmas UV/texturas, pesos transferidos)
	var lod_parts: Dictionary = {}
	var base_parts: Array[Dictionary] = []
	for part: Dictionary in parts:
		var lvl: int = premade_lod_level(str((part["mi"] as Node).name))
		if lvl > 0:
			if not lod_parts.has(lvl):
				lod_parts[lvl] = [] as Array[Dictionary]
			(lod_parts[lvl] as Array[Dictionary]).append(part)
		else:
			base_parts.append(part)
	if not base_parts.is_empty():
		parts = base_parts
	else:
		lod_parts.clear()
	if parts.is_empty():
		d.fail("o modelo não tem malha (MeshInstance3D)")
		return d
	# --- mapeamento
	var bm: Dictionary = OwnerBoneMap.map_skeleton(names, parents, pos, deform)
	var map: Dictionary = bm["map"]
	var how: Dictionary = bm["how"]
	d.convention = str(bm["convention"])
	for w: String in bm["warnings"]:
		d.warn(w)
	var jb: Dictionary = js.get("ossos", js.get("bones", {}))
	for k: Variant in jb:
		if str(k) in BONES:
			var bi: int = sk.find_bone(str(jb[k]))
			if bi >= 0:
				map[str(k)] = bi
				how[str(k)] = "json"
			else:
				d.warn("jogador.json: osso '%s' (para %s) não existe no arquivo" % [jb[k], k])
	var missing: Array[String] = []
	for r: String in REQUIRED:
		if int(map[r]) < 0:
			missing.append(r)
	if int(map["Spine"]) < 0 and int(map["Chest"]) < 0:
		missing.append("Spine/Chest")
	for b: String in BONES:
		d.mapping[b] = names[int(map[b])] if int(map[b]) >= 0 else ""
		d.mapping_how[b] = str(how.get(b, "ausente"))
	if not missing.is_empty():
		d.fail("ossos essenciais não encontrados: %s (use nomes Mixamo/Blender/Unreal ou o campo \"ossos\" do jogador_N.json)" % ", ".join(missing))
		return d
	var mapped_set: Dictionary = {}
	for b: String in BONES:
		if int(map[b]) >= 0:
			mapped_set[int(map[b])] = BONES.find(b)
	for b: int in nb:
		if not mapped_set.has(b):
			d.extra_bones.append(names[b])
	# --- orientação (modelo → contrato)
	var P := func(bn: String) -> Vector3: return pos[int(map[bn])]
	var up: Vector3 = ((P.call("Head") as Vector3) - (P.call("Hips") as Vector3)).normalized()
	var right: Vector3 = ((P.call("ThighR") as Vector3) - (P.call("ThighL") as Vector3)) \
		+ ((P.call("UpperArmR") as Vector3) - (P.call("UpperArmL") as Vector3))
	right = (right - up * right.dot(up)).normalized()
	var back: Vector3 = right.cross(up).normalized()
	var N: Basis = Basis(right, up, back).transposed()   # ortonormal: inversa = transposta
	var rot_y: float = float(js.get("rotacao_y", js.get("rotation_y", 0.0)))
	if rot_y != 0.0:
		N = Basis(Vector3.UP, deg_to_rad(rot_y)) * N
	d.orientation = _describe_orientation(N)
	var NT := Transform3D(N, Vector3.ZERO)
	# coerência: os dedos do pé devem apontar para a frente (−Z) depois da rotação
	for side: String in ["L", "R"]:
		var fb: int = int(map["Foot" + side])
		for c: int in children[fb]:
			var f: Vector3 = N * (pos[c] - pos[fb])
			if Vector2(f.x, f.z).length() > 0.02 and f.z > 0.0 and absf(f.z) > absf(f.x):
				d.warn("os pés apontam para trás depois de virar o modelo: os nomes Left/Right podem estar trocados")
				break
	# --- retarget: alinha os segmentos ao repouso do contrato (pose A, base identidade)
	var JC: PackedVector3Array = PlayerAvatar.joints(1.0)
	var adu: float = deg_to_rad(clampf(float(js.get("aducao_bracos", js.get("arm_adduction", 0.0))), -20.0, 25.0))
	var cur: Array[Transform3D] = []
	var D: Array[Transform3D] = []
	for b: int in nb:
		cur.append(NT * G[b])
		D.append(Transform3D.IDENTITY)
	for seg: Array in SEGMENTS:
		var a: int = int(seg[0])
		var c: int = int(seg[1])
		var sa: int = int(map[BONES[a]])
		var sc: int = int(map[BONES[c]])
		if sa < 0 or sc < 0:
			continue
		var v: Vector3 = cur[sc].origin - cur[sa].origin
		var tgt: Vector3 = JC[c] - JC[a]
		# "aducao_bracos" (graus): braços mais junto do corpo que a pose A do contrato — para modelos de tronco
		# largo (camisa folgada, ombro forte) a mesma animação não deixa os braços "abertos"
		if a in [6, 7, 10, 11] and adu != 0.0:
			tgt = tgt.rotated(Vector3(0, 0, 1), -adu * signf(JC[c].x))
		if v.length() < 1e-5:
			continue
		var ang: float = v.normalized().angle_to(tgt.normalized())
		d.corrections["%s→%s" % [BONES[a], BONES[c]]] = snappedf(rad_to_deg(ang), 0.1)
		if ang < deg_to_rad(0.3):
			continue
		var q := Quaternion(v.normalized(), tgt.normalized())
		var pa: Vector3 = cur[sa].origin
		var R := Transform3D(Basis(q), pa) * Transform3D(Basis.IDENTITY, -pa)
		var sub: Array[int] = []
		_subtree(children, sa, sub)
		for k: int in sub:
			cur[k] = R * cur[k]
			D[k] = R * D[k]
	# --- juntas do contrato (posadas, antes de escala/deslocamento); sintetiza as que faltam
	var Jp := PackedVector3Array()
	Jp.resize(19)
	var have: Array[bool] = []
	for i: int in 19:
		var sb: int = int(map[BONES[i]])
		have.append(sb >= 0)
		if sb >= 0:
			Jp[i] = cur[sb].origin
	if not have[3]:
		Jp[3] = (Jp[2] if have[2] else Jp[1]).lerp(Jp[4], 0.55)
		d.mapping_how["Neck"] = "sintetico"
	if not have[1]:
		Jp[1] = Jp[0].lerp(Jp[2], 0.35)
		d.mapping_how["Spine"] = "sintetico"
	if not have[2]:
		Jp[2] = Jp[1].lerp(Jp[3], 0.45)
		d.mapping_how["Chest"] = "sintetico"
	for s: int in 2:
		var sh: int = 5 if s == 0 else 9
		if not have[sh]:
			var ua: Vector3 = Jp[sh + 1]
			Jp[sh] = Vector3(lerpf(Jp[2].x, ua.x, 0.18), ua.y + 0.03, ua.z)
			d.mapping_how[BONES[sh]] = "sintetico"
	# --- osso de cada bind → osso do contrato (o mapeado mais próximo acima dele)
	var to_contract := PackedInt32Array()
	to_contract.resize(nb)
	for b: int in nb:
		var k: int = b
		var c: int = -1
		while k >= 0:
			if mapped_set.has(k):
				c = int(mapped_set[k])
				break
			k = parents[k]
		to_contract[b] = c if c >= 0 else 0
	# --- vértices posados + pesos remapeados
	var has_mask: bool = mask != null
	var ctx: Dictionary = {"sk": sk, "D": D, "NT": NT, "to_contract": to_contract, "cur": cur, "map": map,
		"js": js, "has_mask": has_mask}
	var posed: Dictionary = _pose_parts(parts, ctx, d)
	var surf_out: Array[Dictionary] = posed["surfs"]
	var miny: float = float(posed["miny"])
	var maxy: float = float(posed["maxy"])
	var lod_surfs: Dictionary = {}
	for lvl: int in lod_parts:
		var pl: Dictionary = _pose_parts(lod_parts[lvl], ctx, d)
		if not (pl["surfs"] as Array).is_empty():
			lod_surfs[lvl] = pl["surfs"]
	if surf_out.is_empty():
		d.fail("nenhuma superfície de triângulos utilizável")
		return d
	# --- escala e posição (pés em y = 0, quadril em x = z = 0)
	var h: float = maxy - miny
	d.source_height = h
	var s_: float = 1.0
	if float(js.get("altura_m", 0.0)) > 0.5:
		s_ = float(js["altura_m"]) / h
	elif float(js.get("escala", js.get("scale", 0.0))) > 0.0:
		s_ = float(js.get("escala", js.get("scale", 1.0)))
	elif h < 1.3 or h > 2.3:
		s_ = 1.80 / h
		d.warn("altura no arquivo = %.3f unidades (esperado ~1,80 m): ajustei a escala ×%.4f%s" % [h, s_,
			" (o arquivo parece estar em centímetros)" if h > 100.0 and h < 300.0 else ""])
	d.scale_applied = s_
	var off := Vector3(-Jp[0].x * s_, -miny * s_, -Jp[0].z * s_)
	var o_js: Variant = js.get("deslocamento", js.get("offset", null))
	if o_js is Array and (o_js as Array).size() == 3:
		off += Vector3(float(o_js[0]), float(o_js[1]), float(o_js[2]))
	for i: int in 19:
		Jp[i] = Jp[i] * s_ + off
	var bone_off: Dictionary = js.get("offsets_ossos", js.get("bone_offsets", {}))
	for k: Variant in bone_off:
		var bi: int = BONES.find(str(k))
		var v: Variant = bone_off[k]
		if bi >= 0 and v is Array and (v as Array).size() == 3:
			Jp[bi] += Vector3(float(v[0]), float(v[1]), float(v[2]))
	d.joints = Jp
	d.height = h * s_
	var n_js: Variant = js.get("numero_offset", js.get("number_offset", null))
	if n_js is Array and (n_js as Array).size() == 3:
		d.number_offset = Vector3(float(n_js[0]), float(n_js[1]), float(n_js[2]))
	for so: Dictionary in surf_out:
		var pp: PackedVector3Array = so["pos"]
		var c0 := PackedFloat32Array()
		c0.resize(pp.size() * 4)
		for i: int in pp.size():
			pp[i] = pp[i] * s_ + off
			c0[i * 4] = pp[i].x
			c0[i * 4 + 1] = pp[i].y
			c0[i * 4 + 2] = pp[i].z
		so["pos"] = pp
		so["custom0"] = c0
	for lvl: int in lod_surfs:
		for so: Dictionary in (lod_surfs[lvl] as Array[Dictionary]):
			var pp: PackedVector3Array = so["pos"]
			var c0 := PackedFloat32Array()
			c0.resize(pp.size() * 4)
			for i: int in pp.size():
				pp[i] = pp[i] * s_ + off
				c0[i * 4] = pp[i].x
				c0[i * 4 + 1] = pp[i].y
				c0[i * 4 + 2] = pp[i].z
			so["pos"] = pp
			so["custom0"] = c0
	_measure(d, surf_out)
	# --- materiais compartilhados e malhas por LOD
	var imesh := ImporterMesh.new()
	imesh.resource_name = "jogador_dono_%d" % d.model_id
	for so: Dictionary in surf_out:
		var vcol: bool = so["arrays"][Mesh.ARRAY_COLOR] != null and bool(js.get("usar_cor_de_vertice", true))
		var mat: Material = _make_material(so["material"], int(so["slot"]), mask, vcol)
		so["final_material"] = mat
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = so["pos"]
		arr[Mesh.ARRAY_NORMAL] = so["nrm"]
		if so.has("tan"):
			arr[Mesh.ARRAY_TANGENT] = so["tan"]
		for key: int in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
			if so["arrays"][key] != null:
				arr[key] = so["arrays"][key]
		arr[Mesh.ARRAY_CUSTOM0] = so["custom0"]
		arr[Mesh.ARRAY_BONES] = so["bones"]
		arr[Mesh.ARRAY_WEIGHTS] = so["weights"]
		arr[Mesh.ARRAY_INDEX] = so["idx"]
		imesh.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, mat, str(so["name"]), CUSTOM_FLAGS)
		d.surfaces.append({"name": so["name"], "material": so["material_name"], "slot": int(so["slot"]),
			"slot_name": SLOT_NAMES[int(so["slot"])], "tris": (so["idx"] as PackedInt32Array).size() / 3})
	# com LODs prontos, o LOD0 fica SEM os LODs automáticos do Godot (o simplificador solda vértices nas costuras
	# de UV e cria triângulos que atravessam o atlas: listras na máscara/cor quando a câmera se afasta)
	_build_lods(d, imesh, lod_surfs.is_empty())
	if not lod_surfs.is_empty():
		_use_premade_lods(d, lod_surfs, surf_out, js)
	_collect_textures(d, surf_out, mask)
	d.ok = d.meshes.size() == 3
	d.adapt_ms = Time.get_ticks_msec() - t0
	return d


## Skinning de todas as superfícies de `parts` para a pose do contrato (repouso em pose A) + slots do uniforme.
static func _pose_parts(parts: Array[Dictionary], ctx: Dictionary, d: OwnerModelData) -> Dictionary:
	var sk: Skeleton3D = ctx["sk"]
	var D: Array[Transform3D] = ctx["D"]
	var NT: Transform3D = ctx["NT"]
	var to_contract: PackedInt32Array = ctx["to_contract"]
	var cur: Array[Transform3D] = ctx["cur"]
	var map: Dictionary = ctx["map"]
	var js: Dictionary = ctx["js"]
	var has_mask: bool = ctx["has_mask"]
	var surf_out: Array[Dictionary] = []
	var miny: float = 1e9
	var maxy: float = -1e9
	for part: Dictionary in parts:
		var mi: MeshInstance3D = part["mi"]
		var mesh: Mesh = mi.mesh
		var K: Array[Transform3D] = []
		var Kn: Array[Basis] = []
		var bind_c := PackedInt32Array()
		var skin: Skin = part["skin"]
		var xf: Transform3D = part["xform"]
		if skin != null:
			var bb: PackedInt32Array = part["bind_bone"]
			for i: int in skin.get_bind_count():
				var b: int = maxi(bb[i], 0)
				var Mb: Transform3D = xf * sk.get_bone_global_rest(b) * skin.get_bind_pose(i)
				if bb[i] < 0:
					Mb = xf
				var kk: Transform3D = D[b] * NT * Mb
				K.append(kk)
				Kn.append(kk.basis.inverse().transposed())
				bind_c.append(to_contract[b])
		else:
			var rb: int = int(part["rigid"])
			if rb < 0:
				rb = _nearest_bone(mesh, xf, NT, cur, map)
			var kk: Transform3D = D[rb] * NT * xf
			K.append(kk)
			Kn.append(kk.basis.inverse().transposed())
			bind_c.append(to_contract[rb])
		for s: int in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				d.warn("superfície %d de %s não é de triângulos — ignorada" % [s, mi.name])
				continue
			var arr: Array = mesh.surface_get_arrays(s)
			var out: Dictionary = _pose_surface(arr, K, Kn, bind_c, skin != null)
			if out.is_empty():
				continue
			miny = minf(miny, float(out["miny"]))
			maxy = maxf(maxy, float(out["maxy"]))
			var mat: Material = mi.get_surface_override_material(s)
			if mat == null:
				mat = mesh.surface_get_material(s)
			if mat == null:
				mat = mi.material_override
			var mname: String = mat.resource_name if mat else ""
			var sname: String = mesh.surface_get_name(s) if mesh is ArrayMesh else ""
			var nm_list: Array = [mname, sname, str(mi.name)]
			var mat_slots: Dictionary = js.get("materiais", js.get("materials", {}))
			var slot: int = SLOT_KEEP
			var forced: bool = false
			for key: String in [mname, sname, str(mi.name)]:
				if key != "" and mat_slots.has(key):
					slot = _slot_from_word(str(mat_slots[key]), has_mask)
					forced = true
					break
			if not forced:
				slot = slot_for(nm_list, has_mask)
			out["material"] = mat
			out["slot"] = slot
			out["name"] = sname if sname != "" else (mname if mname != "" else "%s_%d" % [mi.name, s])
			out["material_name"] = mname
			surf_out.append(out)
	return {"surfs": surf_out, "miny": miny, "maxy": maxy}


## Nível de um LOD pronto pelo nome do nó ("Corpo_LOD1" → 1, "jogador_1_lod2" → 2); 0 = não é LOD.
static func premade_lod_level(node_name: String) -> int:
	var n: String = node_name.to_lower()
	for l: int in [1, 2]:
		if n.ends_with("_lod%d" % l) or n.ends_with("-lod%d" % l) or n.ends_with(".lod%d" % l):
			return l
	return 0


static func _slot_from_word(w: String, has_mask: bool) -> int:
	var s: String = _plain(w)
	if s in ["original", "manter", "keep", "pele", "cabelo"]:
		return SLOT_KEEP
	if s in ["mascara", "mask"]:
		return SLOT_MASK if has_mask else SLOT_KEEP
	return slot_for([s], has_mask)


static func _describe_orientation(N: Basis) -> String:
	# para onde o modelo olhava no arquivo: N * frente_do_arquivo = −Z → frente_do_arquivo = Nᵀ * −Z
	var f: Vector3 = N.transposed() * Vector3(0, 0, -1)
	var axis: String = ""
	var best: float = 0.0
	for pair: Array in [["+X", Vector3.RIGHT], ["−X", Vector3.LEFT], ["+Y", Vector3.UP], ["−Y", Vector3.DOWN],
			["+Z", Vector3.BACK], ["−Z", Vector3.FORWARD]]:
		var dd: float = f.dot(pair[1])
		if dd > best:
			best = dd
			axis = pair[0]
	return "olhava para %s no arquivo" % axis


static func _nearest_bone(mesh: Mesh, xf: Transform3D, NT: Transform3D, cur: Array[Transform3D], map: Dictionary) -> int:
	var c := Vector3.ZERO
	var a: Array = mesh.surface_get_arrays(0)
	var pp: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for v: Vector3 in pp:
		c += v
	c = NT * (xf * (c / maxf(pp.size(), 1.0)))
	var best: int = int(map["Hips"])
	var bd: float = 1e9
	for b: String in BONES:
		var sb: int = int(map[b])
		if sb >= 0 and cur[sb].origin.distance_to(c) < bd:
			bd = cur[sb].origin.distance_to(c)
			best = sb
	return best


## Skinning linear dos vértices para a pose do contrato + pesos remapeados para os 19 ossos (máx. 4).
static func _pose_surface(arr: Array, K: Array[Transform3D], Kn: Array[Basis], bind_c: PackedInt32Array,
		skinned: bool) -> Dictionary:
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: int = pos.size()
	if n == 0:
		return {}
	var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var tan: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT] if arr[Mesh.ARRAY_TANGENT] != null else PackedFloat32Array()
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] if skinned and arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var wts: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if skinned and arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var per: int = bones.size() / n if n > 0 and bones.size() > 0 else 0
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		idx.resize(n)
		for i: int in n:
			idx[i] = i
	var o_pos := PackedVector3Array()
	o_pos.resize(n)
	var o_nrm := PackedVector3Array()
	o_nrm.resize(n)
	var o_tan := PackedFloat32Array()
	if tan.size() == n * 4:
		o_tan.resize(n * 4)
	var o_b := PackedInt32Array()
	o_b.resize(n * 4)
	var o_w := PackedFloat32Array()
	o_w.resize(n * 4)
	var miny: float = 1e9
	var maxy: float = -1e9
	var acc_c := PackedInt32Array()
	acc_c.resize(8)
	var acc_w := PackedFloat32Array()
	acc_w.resize(8)
	var nk: int = bind_c.size()
	for v: int in n:
		var p := Vector3.ZERO
		var nn := Vector3.ZERO
		var tt := Vector3.ZERO
		var cnt: int = 0
		var wsum: float = 0.0
		var src_n: Vector3 = nrm[v] if nrm.size() == n else Vector3.UP
		var src_t := Vector3.ZERO
		if o_tan.size() > 0:
			src_t = Vector3(tan[v * 4], tan[v * 4 + 1], tan[v * 4 + 2])
		if per == 0:
			p = K[0] * pos[v]
			nn = Kn[0] * src_n
			tt = K[0].basis * src_t
			acc_c[0] = bind_c[0]
			acc_w[0] = 1.0
			cnt = 1
			wsum = 1.0
		else:
			for q: int in per:
				var w: float = wts[v * per + q]
				if w <= 0.0:
					continue
				var bi: int = bones[v * per + q]
				if bi < 0 or bi >= nk:
					continue
				p += (K[bi] * pos[v]) * w
				nn += (Kn[bi] * src_n) * w
				tt += (K[bi].basis * src_t) * w
				wsum += w
				var c: int = bind_c[bi]
				var found: bool = false
				for e: int in cnt:
					if acc_c[e] == c:
						acc_w[e] += w
						found = true
						break
				if not found and cnt < 8:
					acc_c[cnt] = c
					acc_w[cnt] = w
					cnt += 1
			if wsum <= 0.0:
				p = K[0] * pos[v] if nk > 0 else pos[v]
				nn = src_n
				acc_c[0] = bind_c[0] if nk > 0 else 0
				acc_w[0] = 1.0
				cnt = 1
				wsum = 1.0
			else:
				p /= wsum
		o_pos[v] = p
		o_nrm[v] = nn.normalized() if nn.length_squared() > 0.0 else Vector3.UP
		if o_tan.size() > 0:
			var tn: Vector3 = tt.normalized() if tt.length_squared() > 0.0 else Vector3.RIGHT
			o_tan[v * 4] = tn.x
			o_tan[v * 4 + 1] = tn.y
			o_tan[v * 4 + 2] = tn.z
			o_tan[v * 4 + 3] = tan[v * 4 + 3]
		miny = minf(miny, p.y)
		maxy = maxf(maxy, p.y)
		# 4 maiores pesos, normalizados
		var tot: float = 0.0
		for slot: int in 4:
			var best: int = -1
			for e: int in cnt:
				if acc_w[e] > 0.0 and (best < 0 or acc_w[e] > acc_w[best]):
					best = e
			if best >= 0:
				o_b[v * 4 + slot] = acc_c[best]
				o_w[v * 4 + slot] = acc_w[best]
				tot += acc_w[best]
				acc_w[best] = -1.0
			else:
				o_b[v * 4 + slot] = 0
				o_w[v * 4 + slot] = 0.0
		for slot: int in 4:
			o_w[v * 4 + slot] /= maxf(tot, 1e-6)
	var out: Dictionary = {"pos": o_pos, "nrm": o_nrm, "bones": o_b, "weights": o_w, "idx": idx, "arrays": arr,
		"miny": miny, "maxy": maxy}
	if o_tan.size() > 0:
		out["tan"] = o_tan
	return out


## Costas/frente do peito (número), olhos (câmera em 1ª pessoa).
static func _measure(d: OwnerModelData, surfs: Array[Dictionary]) -> void:
	var j: PackedVector3Array = d.joints
	var chest_y: float = j[2].y
	var top: float = d.height
	var eye_y: float = j[4].y + 0.42 * (top - j[4].y)
	var back: float = -1e9
	var front: float = 1e9
	var face: float = 1e9
	for so: Dictionary in surfs:
		for p: Vector3 in (so["pos"] as PackedVector3Array):
			if absf(p.x) < 0.07 and p.y > chest_y - 0.02 and p.y < chest_y + 0.16:
				back = maxf(back, p.z)
				front = minf(front, p.z)
			if absf(p.x) < 0.05 and absf(p.y - eye_y) < 0.03:
				face = minf(face, p.z)
	d.back_z = back if back > -1e8 else j[2].z + 0.12
	d.front_z = front if front < 1e8 else j[2].z - 0.12
	d.eye = Vector3(0.0, eye_y, (face + 0.03) if face < 1e8 else j[4].z - 0.06)


static func _tex(m: BaseMaterial3D, which: BaseMaterial3D.TextureParam) -> Texture2D:
	return m.get_texture(which)


## Material final da superfície: o original (pele, cabelo, olhos…) ou o ShaderMaterial do uniforme, que copia
## cor/textura/normal/rugosidade do original. Compartilhado por todas as instâncias do modelo.
## Cor de vértice (COLOR_0 do glTF) multiplica a cor base, como manda a especificação — o importador do Godot não
## liga isso sozinho; `"usar_cor_de_vertice": false` no jogador_N.json desliga.
static func _make_material(src: Material, slot: int, mask: Texture2D, vertex_color: bool = false) -> Material:
	if slot == SLOT_KEEP:
		if src == null:
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(0.8, 0.8, 0.8)
			m.vertex_color_use_as_albedo = vertex_color
			return m
		if vertex_color and src is BaseMaterial3D and not (src as BaseMaterial3D).vertex_color_use_as_albedo:
			var dup: BaseMaterial3D = src.duplicate()
			dup.vertex_color_use_as_albedo = true
			return dup
		return src
	var sm := ShaderMaterial.new()
	sm.shader = KIT_SHADER
	sm.resource_name = "kit_" + (src.resource_name if src else "superficie")
	sm.set_shader_parameter("slot", slot)
	if slot == SLOT_MASK and mask:
		sm.set_shader_parameter("mask_tex", mask)
	if src is BaseMaterial3D:
		var b: BaseMaterial3D = src
		sm.set_shader_parameter("albedo", b.albedo_color)
		if b.albedo_texture:
			sm.set_shader_parameter("albedo_tex", b.albedo_texture)
		sm.set_shader_parameter("use_vertex_color", b.vertex_color_use_as_albedo or vertex_color)
		sm.set_shader_parameter("roughness", b.roughness)
		sm.set_shader_parameter("metallic", b.metallic)
		sm.set_shader_parameter("uv1_scale", b.uv1_scale)
		sm.set_shader_parameter("uv1_offset", b.uv1_offset)
		if b.normal_enabled and b.normal_texture:
			sm.set_shader_parameter("has_normal", true)
			sm.set_shader_parameter("normal_tex", b.normal_texture)
			sm.set_shader_parameter("normal_scale", b.normal_scale)
		var rt: Texture2D = null
		var ch := Vector4(0, 1, 0, 0)
		if src is ORMMaterial3D and (src as ORMMaterial3D).orm_texture:
			rt = (src as ORMMaterial3D).orm_texture
		elif b.roughness_texture:
			rt = b.roughness_texture
			ch = [Vector4(1, 0, 0, 0), Vector4(0, 1, 0, 0), Vector4(0, 0, 1, 0), Vector4(0, 0, 0, 1),
				Vector4(0.333, 0.333, 0.333, 0)][int(b.roughness_texture_channel)]
		if rt:
			sm.set_shader_parameter("has_roughness_tex", true)
			sm.set_shader_parameter("roughness_tex", rt)
			sm.set_shader_parameter("roughness_channel", ch)
	return sm


## LOD1/LOD2: ImporterMesh.generate_lods (meshoptimizer) e, por superfície, o nível com triângulos mais perto da
## meta proporcional (LOD_TARGETS); cada LOD vira uma ArrayMesh própria com os vértices compactados.
static func _build_lods(d: OwnerModelData, imesh: ImporterMesh, auto: bool = true) -> void:
	var total: int = 0
	for s: int in imesh.get_surface_count():
		total += (imesh.get_surface_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var lods_ok: bool = true
	if not auto:
		# LOD1/LOD2 virão prontos do arquivo (_use_premade_lods); até lá, o próprio LOD0
		var m0: ArrayMesh = imesh.get_mesh()
		d.meshes = [m0, m0, m0]
		d.lod_tris = [total, total, total]
		d.lod_verts = [_verts(m0), _verts(m0), _verts(m0)]
		return
	if total > 600:
		imesh.generate_lods(25.0, 60.0, [])
	var lod0: ArrayMesh = imesh.get_mesh()
	d.meshes = [lod0]
	d.lod_tris = [total]
	d.lod_verts = [_verts(lod0)]
	for l: int in [1, 2]:
		var ratio: float = clampf(float(LOD_TARGETS[l]) / maxf(float(total), 1.0), 0.02, 1.0)
		var am := ArrayMesh.new()
		am.resource_name = "%s_lod%d" % [imesh.resource_name, l]
		var tris: int = 0
		for s: int in imesh.get_surface_count():
			var arr: Array = imesh.get_surface_arrays(s)
			var base_idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var want: float = float(base_idx.size()) * ratio
			var best: PackedInt32Array = base_idx
			for k: int in imesh.get_surface_lod_count(s):
				var li: PackedInt32Array = imesh.get_surface_lod_indices(s, k)
				if li.size() >= 3 and absf(float(li.size()) - want) < absf(float(best.size()) - want):
					best = li
			if imesh.get_surface_lod_count(s) == 0 and total > 600:
				lods_ok = false
			var comp: Array = _compact(arr, best)
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, comp, [], {}, CUSTOM_FLAGS)
			am.surface_set_material(am.get_surface_count() - 1, imesh.get_surface_material(s))
			am.surface_set_name(am.get_surface_count() - 1, imesh.get_surface_name(s))
			tris += best.size() / 3
		d.meshes.append(am)
		d.lod_tris.append(tris)
		d.lod_verts.append(_verts(am))
	if not lods_ok:
		d.warn("o simplificador não gerou LODs para alguma superfície (malha muito pequena ou cheia de costuras)")
	if d.lod_tris[2] > LOD_TARGETS[2] * 3:
		d.warn("LOD2 ficou com %d triângulos (meta ~%d): malha com muitas costuras/ilhas de UV" % [d.lod_tris[2], LOD_TARGETS[2]])


## Troca os LODs automáticos pelos LODs que vieram prontos no arquivo (mesmo material do LOD0 por nome/slot).
static func _use_premade_lods(d: OwnerModelData, lod_surfs: Dictionary, base: Array[Dictionary], js: Dictionary) -> void:
	for lvl: int in [1, 2]:
		if not lod_surfs.has(lvl):
			continue
		var am := ArrayMesh.new()
		am.resource_name = "jogador_dono_%d_lod%d" % [d.model_id, lvl]
		var tris: int = 0
		for so: Dictionary in (lod_surfs[lvl] as Array[Dictionary]):
			var mat: Material = null
			for b: Dictionary in base:
				if b["material"] == so["material"] and int(b["slot"]) == int(so["slot"]):
					mat = b["final_material"]
					break
			if mat == null:
				var vcol: bool = so["arrays"][Mesh.ARRAY_COLOR] != null and bool(js.get("usar_cor_de_vertice", true))
				mat = _make_material(so["material"], int(so["slot"]), null, vcol)
			var arr: Array = []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = so["pos"]
			arr[Mesh.ARRAY_NORMAL] = so["nrm"]
			if so.has("tan"):
				arr[Mesh.ARRAY_TANGENT] = so["tan"]
			for key: int in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
				if so["arrays"][key] != null:
					arr[key] = so["arrays"][key]
			arr[Mesh.ARRAY_CUSTOM0] = so["custom0"]
			arr[Mesh.ARRAY_BONES] = so["bones"]
			arr[Mesh.ARRAY_WEIGHTS] = so["weights"]
			arr[Mesh.ARRAY_INDEX] = so["idx"]
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, CUSTOM_FLAGS)
			am.surface_set_material(am.get_surface_count() - 1, mat)
			am.surface_set_name(am.get_surface_count() - 1, str(so["name"]))
			tris += (so["idx"] as PackedInt32Array).size() / 3
		d.meshes[lvl] = am
		d.lod_tris[lvl] = tris
		d.lod_verts[lvl] = _verts(am)
	d.lods_premade = true
	# os avisos de LOD automático não valem mais
	var keep: Array[String] = []
	for w: String in d.warnings:
		if not w.begins_with("LOD2 ficou com") and not w.begins_with("o simplificador não gerou"):
			keep.append(w)
	d.warnings = keep


static func _verts(m: ArrayMesh) -> int:
	var v: int = 0
	for s: int in m.get_surface_count():
		v += m.surface_get_array_len(s)
	return v


## Copia os atributos dos vértices usados por `idx` (índices renumerados).
static func _compact(arr: Array, idx: PackedInt32Array) -> Array:
	var n: int = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var remap := PackedInt32Array()
	remap.resize(n)
	remap.fill(-1)
	var keep := PackedInt32Array()
	var nidx := PackedInt32Array()
	nidx.resize(idx.size())
	for i: int in idx.size():
		var v: int = idx[i]
		if remap[v] < 0:
			remap[v] = keep.size()
			keep.append(v)
		nidx[i] = remap[v]
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	for key: int in Mesh.ARRAY_MAX:
		var src: Variant = arr[key]
		if src == null or key == Mesh.ARRAY_INDEX:
			continue
		out[key] = CgAssets._gather(src, keep, n)
	out[Mesh.ARRAY_INDEX] = nidx
	return out


static func _collect_textures(d: OwnerModelData, surfs: Array[Dictionary], mask: Texture2D) -> void:
	var seen: Dictionary = {}
	var list: Array[Texture2D] = []
	for so: Dictionary in surfs:
		var m: Variant = so["material"]
		if m is BaseMaterial3D:
			for tp: int in BaseMaterial3D.TEXTURE_MAX:
				var t: Texture2D = (m as BaseMaterial3D).get_texture(tp)
				if t:
					list.append(t)
		if m is ORMMaterial3D and (m as ORMMaterial3D).orm_texture:
			list.append((m as ORMMaterial3D).orm_texture)
	if mask:
		list.append(mask)
	for t: Texture2D in list:
		var key: String = t.resource_path if t.resource_path != "" else str(t.get_instance_id())
		if seen.has(key):
			continue
		seen[key] = true
		d.textures.append(texture_info(t))
		var ti: Dictionary = d.textures[-1]
		if maxi(int(ti["w"]), int(ti["h"])) > 4096:
			d.warn("textura %s com %dx%d: acima de 4096 (use 2048, no máximo 4096)" % [ti["path"], ti["w"], ti["h"]])
		if str(ti["compress"]) != "VRAM":
			d.warn("textura %s sem compressão VRAM (rode tools/check_modelos_dono.sh para configurar)" % ti["path"])


## Tamanho, compressão (lida do .import) e memória de vídeo estimada (com mipmaps) de uma textura.
static func texture_info(t: Texture2D) -> Dictionary:
	var w: int = t.get_width()
	var h: int = t.get_height()
	var path: String = t.resource_path
	var mode: int = -1
	var mip: bool = false
	var src: String = path
	if path.contains("::"):
		src = path.get_slice("::", 0)
	if src != "" and FileAccess.file_exists(src + ".import"):
		var cf := ConfigFile.new()
		if cf.load(src + ".import") == OK:
			mode = int(cf.get_value("params", "compress/mode", 0))
			mip = bool(cf.get_value("params", "mipmaps/generate", false))
	var compress: String = ["sem perdas", "com perdas", "VRAM", "VRAM sem compressão", "Basis Universal"][mode] \
		if mode >= 0 and mode <= 4 else ("embutida" if path.contains("::") or path == "" else "?")
	if path.contains("::") or path == "":
		mip = true
	var bpp: float = 1.0 if compress == "VRAM" or compress == "Basis Universal" else 4.0
	var bytes: int = int(float(w * h) * bpp * (1.34 if mip else 1.0))
	return {"path": path if path != "" else "(embutida)", "w": w, "h": h, "size": "%dx%d" % [w, h],
		"compress": compress, "mipmaps": mip, "vram_bytes": bytes}
