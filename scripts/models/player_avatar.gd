class_name PlayerAvatar
extends Node3D
## Avatar 3D de jogador/personagem (Agente 3D). Corpo, rosto, olhos, roupa, chuteiras e cabelo GERADOS por
## código (scripts/models/chargen/: CgBody + CgHead + Catmull-Clark, CgOutfit, CgBoot, CgHair), gravados uma vez
## em res://assets/characters/*.res (tools/build_characters.gd) e compartilhados por todos. A variação por jogador
## (idade, físico, rosto, barba) é feita por BLEND SHAPES determinísticos e as cores por parâmetros de instância.
## Skeleton3D com os 19 ossos do contrato; até 4 influências por vértice.
##
## USO
##   var av := PlayerAvatar.new()
##   add_child(av)
##   av.build(player_data.appearance, kit, 0)     # kit: {primary, secondary, accent, pattern, number, name,
##                                                #       is_goalkeeper, captain[, shorts, socks, outfit, collar]}
##   av.set_age(player_data.age)                  # só DADO: a idade não muda mais o visual (decisão do dono)
##
## MODELOS DO DONO (Agente 3E): `build_owner(OwnerModelData, kit, lod)` monta o avatar com um dos 5 modelos 3D do
## dono (assets/jogadores_dono/, via ModelosDono.build) — mesmo esqueleto do contrato, mesma API; `owner_model`
## fica != null. Sem os arquivos, tudo continua no placeholder procedural abaixo.
##
## RIG (para o Animador) — ossos com os nomes do contrato (BONES abaixo). Em repouso TODOS os ossos têm base
## identidade (eixos = eixos do personagem: +X direita, +Y cima, -Z frente), pose em "A". Animar = rotação LOCAL
## relativa ao repouso:
##   av.set_bone_rotation("ShinL", Quaternion(Vector3.RIGHT, -0.8))   # dobra o joelho (calcanhar para trás)
##   av.set_bone_rotation("UpperArmR", Quaternion(Vector3.BACK, 0.6)) # abre/abaixa o braço direito
##   av.reset_pose()
## Outras: get_bone_index(nome), get_bone_rest(nome), get_bone_rotation(nome), get_bone_global_transform(nome)
## (mundo), get_pivot(nome) (BoneAttachment3D para prender objetos), get_head_transform() (câmera 1ª pessoa),
## skeleton (Skeleton3D), debug_pose().
##
## Extensões (só adições): kit["collar"] = "redonda" | "v" | "polo" (padrão: determinístico pelas cores do time);
## appearance["seed"] (opcional) = semente da identidade do rosto (padrão: hash da aparência).

signal rebuilt

const BONES: PackedStringArray = ["Hips", "Spine", "Chest", "Neck", "Head",
	"ShoulderL", "UpperArmL", "ForearmL", "HandL", "ShoulderR", "UpperArmR", "ForearmR", "HandR",
	"ThighL", "ShinL", "FootL", "ThighR", "ShinR", "FootR"]
const PARENTS: PackedInt32Array = [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 0, 16, 17]
const SKIN_SHADER: Shader = preload("res://scripts/models/shaders/skin.gdshader")
const OUTFIT_SHADER: Shader = preload("res://scripts/models/shaders/outfit.gdshader")
const HAIR_SHADER: Shader = preload("res://scripts/models/shaders/hair.gdshader")
const LOD_COUNT := 3
const OWNER_SHADER_KIT: Shader = preload("res://scripts/models/shaders/owner_kit.gdshader")
## Idade VISUAL fixa (docs/MODELOS_DO_DONO.md: sem envelhecimento visual). Só o filme da infância (kit "child")
## mantém o corpo de criança da idade passada no build.
const VISUAL_AGE := 24.0
## Limites padrão das regiões do uniforme (t ao longo do braço/perna) — os mesmos do gerador da roupa.
const SLEEVE_T := CgOutfit.SLEEVE_T
const SHORTS_T := CgOutfit.SHORTS_T

static var _body_mat: ShaderMaterial
static var _outfit_mat: ShaderMaterial
static var _hair_mat: ShaderMaterial
static var _band_mesh: ArrayMesh

var appearance: Dictionary = {}
var kit: Dictionary = {}
var lod: int = 0
var age: float = 24.0
var skeleton: Skeleton3D
var body: MeshInstance3D
var outfit: MeshInstance3D
var rig_root: Node3D
var hair: MeshInstance3D
var headband: MeshInstance3D
var number_label: Label3D
var name_label: Label3D
var armband: MeshInstance3D
var studs: Array[MeshInstance3D] = []   # (compatibilidade: as travas fazem parte da malha da chuteira)
## Modelo do dono em uso (null = placeholder procedural).
var owner_model: OwnerModelData = null

var _bone_idx: Dictionary = {}
var _skin: Skin
var _attach: Dictionary = {}
var _young: float = 0.0     # 1 = 15 anos, 0 = adulto (18+)
var _bulk: float = 0.0
var _slim: float = 0.0
var _recede: float = 0.0
var _height_m: float = 0.0
var _face: Dictionary = {}
var _outfit_parts: Array[String] = []
var _vis_age: float = VISUAL_AGE


# ------------------------------------------------------------------------------------------ recursos estáticos

static func body_mesh(l: int) -> ArrayMesh:
	return CgAssets.body(l)


static func rig_data() -> Dictionary:
	return CgAssets.rig()


static func body_material() -> ShaderMaterial:
	if _body_mat == null:
		_body_mat = ShaderMaterial.new()
		_body_mat.shader = SKIN_SHADER
		_body_mat.resource_name = "player_skin"
	return _body_mat


static func outfit_material() -> ShaderMaterial:
	if _outfit_mat == null:
		_outfit_mat = ShaderMaterial.new()
		_outfit_mat.shader = OUTFIT_SHADER
		_outfit_mat.resource_name = "player_outfit"
	return _outfit_mat


static func hair_material() -> ShaderMaterial:
	if _hair_mat == null:
		_hair_mat = ShaderMaterial.new()
		_hair_mat.shader = HAIR_SHADER
		_hair_mat.resource_name = "player_hair"
	return _hair_mat


## Juntas de repouso na idade t (0 = 15 anos, 1 = 18+), físico padrão.
static func joints(t: float) -> PackedVector3Array:
	return CgBody.joints({"young": 1.0 - clampf(t, 0.0, 1.0)})


## Estatura padrão (topo do crânio, sem cabelo) quando a aparência não traz height_cm: 1,68 m aos 15 e
## 1,80 m aos 18+.
static func default_stature(t: float) -> float:
	return lerpf(1.68, 1.80, t)


## Altura (topo do crânio) da malha sem escala, na idade t (0 = 15 anos, 1 = 18).
static func natural_height(t: float) -> float:
	var r: Dictionary = rig_data()
	return lerpf(float(r["young"]["top"]), float(r["adult"]["top"]), t)


## Crânio aproximado (centro e raios, espaço do corpo) na idade t — usado por acessórios (faixa).
static func skull(t: float) -> Dictionary:
	var r: Dictionary = rig_data()
	var ya: Dictionary = r["young"]
	var aa: Dictionary = r["adult"]
	return {"center": (ya["head_origin"] as Vector3).lerp(aa["head_origin"], t),
		"radii": (ya["skull_r"] as Vector3).lerp(aa["skull_r"], t)}


## z das costas na altura do peito (jovem, adulto) — para posicionar número/nome.
static func back_z() -> Vector2:
	var r: Dictionary = rig_data()
	return Vector2(float(r["young"]["back_z"]), float(r["adult"]["back_z"]))


# ------------------------------------------------------------------------------------------ construção

## Gera o personagem. `appearance` no formato do contrato (seção 5) — pode trazer `age` (anos); `kit` = uniforme.
func build(app: Dictionary, kit_in: Dictionary, lod_in: int = 0) -> void:
	appearance = AvatarCatalog.normalized(app)
	kit = AvatarCatalog.default_kit()
	for k: Variant in kit_in:
		kit[k] = kit_in[k]
	lod = clampi(lod_in, 0, LOD_COUNT - 1)
	owner_model = null
	_make_rig()
	body = MeshInstance3D.new()
	body.name = "Body"
	skeleton.add_child(body)
	body.skeleton = NodePath("..")
	body.skin = _skin
	body.material_override = body_material()
	outfit = MeshInstance3D.new()
	outfit.name = "Outfit"
	skeleton.add_child(outfit)
	outfit.skeleton = NodePath("..")
	outfit.skin = _skin
	outfit.material_override = outfit_material()
	var head_att: BoneAttachment3D = get_pivot("Head")
	hair = MeshInstance3D.new()
	hair.name = "Hair"
	hair.material_override = hair_material()
	head_att.add_child(hair)
	if "faixa" in appearance.get("accessories", []):
		headband = MeshInstance3D.new()
		headband.name = "Headband"
		hair.add_child(headband)
	else:
		headband = null
	_face = _face_weights()
	_build_kit_extras()
	_assign_meshes()
	var a: float = float(app.get("age", kit_in.get("age", age)))
	age = a
	_apply_profile(_visual_age_for(a))
	rebuilt.emit()


## Monta o avatar com um MODELO DO DONO já adaptado (OwnerModelAdapter): esqueleto do contrato (19 ossos, base
## identidade, pose A — as juntas vêm do modelo), malha/materiais compartilhados e cores do uniforme por instância.
## Mesma API do placeholder (skeleton, rebuilt, get_pivot, set_kit, set_lod, get_head_transform…).
func build_owner(data: OwnerModelData, kit_in: Dictionary, lod_in: int = 0, app: Dictionary = {}) -> void:
	appearance = app.duplicate()
	kit = AvatarCatalog.default_kit()
	for k: Variant in kit_in:
		kit[k] = kit_in[k]
	lod = clampi(lod_in, 0, LOD_COUNT - 1)
	owner_model = data
	_make_rig()
	body = MeshInstance3D.new()
	body.name = "Body"
	skeleton.add_child(body)
	body.skeleton = NodePath("..")
	body.skin = _skin
	outfit = null
	hair = null
	headband = null
	_face = {}
	_outfit_parts = []
	_build_kit_extras()
	_assign_meshes()
	age = float(app.get("age", age))
	_apply_profile(VISUAL_AGE)
	rebuilt.emit()


func _make_rig() -> void:
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_attach.clear()
	rig_root = Node3D.new()
	rig_root.name = "Rig"
	add_child(rig_root)
	skeleton = Skeleton3D.new()
	skeleton.name = "Skeleton"
	rig_root.add_child(skeleton)
	_bone_idx.clear()
	for i: int in BONES.size():
		skeleton.add_bone(BONES[i])
		_bone_idx[BONES[i]] = i
	for i: int in BONES.size():
		if PARENTS[i] >= 0:
			skeleton.set_bone_parent(i, PARENTS[i])
	_skin = Skin.new()
	for i: int in BONES.size():
		_skin.add_bind(i, Transform3D.IDENTITY)


## Partes da roupa (ids das peças geradas) a partir do kit.
func _outfit_spec() -> Array[String]:
	var o: String = str(kit.get("outfit", "football"))
	var gk: bool = bool(kit.get("is_goalkeeper", false))
	var long_sleeve: bool = gk or str(kit.get("sleeve", "")) == "long"
	var collar: String = str(kit.get("collar", ""))
	if not collar in CgOutfit.COLLARS:
		collar = "v"   # modelo-alvo do dono: gola V (kit.collar escolhe outra)
	var accs: Array = appearance.get("accessories", [])
	var parts: Array[String] = []
	match o:
		"suit":
			parts = [CgOutfit.shirt_id("v", true), "pants", "shoes_sapato"]
		"casual":
			parts = [CgOutfit.shirt_id("redonda", false), "pants", "shoes_tenis"]
		"tracksuit":
			# agasalho do técnico (Etapa 9C): blusa de manga comprida + calça + tênis, nas cores do clube
			parts = [CgOutfit.shirt_id("redonda", true), "pants", "shoes_tenis"]
		"child":
			parts = [CgOutfit.shirt_id("redonda", false), "shorts"]
			if not bool(kit.get("barefoot", false)):
				parts.append("shoes_tenis")
		"referee":
			parts = [CgOutfit.shirt_id("polo", false), "shorts", "socks", CgBoot.BOOT_KIND]
		_:
			parts = [CgOutfit.shirt_id(collar, long_sleeve), "shorts",
				"socks_high" if "caneleira_alta" in accs else "socks", CgBoot.BOOT_KIND]
	if bool(kit.get("barefoot", false)):
		var keep: Array[String] = []
		for p: String in parts:
			if not p.begins_with("boots") and not p.begins_with("shoes") and not p.begins_with("socks"):
				keep.append(p)
		parts = keep
	return parts


func _assign_meshes() -> void:
	if owner_model != null:
		body.mesh = owner_model.meshes[clampi(lod, 0, owner_model.meshes.size() - 1)]
		body.material_override = null
		body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod < 2 \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if number_label:
			number_label.visible = lod < 2
		if name_label:
			name_label.visible = lod == 0
		return
	_outfit_parts = _outfit_spec()
	# LOD1/LOD2 com uniforme de jogo completo: corpo sem a pele que fica sempre coberta (menos vértices/triângulos)
	var full_kit: bool = str(kit.get("outfit", "football")) in ["football", "referee"] and _outfit_parts.size() >= 4
	body.mesh = CgAssets.body_kit(lod) if full_kit and lod >= 1 else CgAssets.body(lod)
	outfit.mesh = CgAssets.outfit(_outfit_parts, lod)
	var style: String = str(appearance.get("hair_style", "militar"))
	hair.mesh = CgAssets.hair(style, lod)
	if headband:
		headband.mesh = CgAssets.headband(lod)
	var cast: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod < 2 \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.cast_shadow = cast
	outfit.cast_shadow = cast
	hair.cast_shadow = cast
	if number_label:
		number_label.visible = lod < 2
	if name_label:
		name_label.visible = lod == 0


func _build_kit_extras() -> void:
	number_label = null
	name_label = null
	armband = null
	var o: String = str(kit.get("outfit", "football"))
	if o == "football":
		var chest: BoneAttachment3D = get_pivot("Chest")
		number_label = Label3D.new()
		number_label.name = "Number"
		number_label.text = str(kit.get("number", ""))
		number_label.font_size = 96
		number_label.outline_size = 18
		number_label.pixel_size = 0.0016
		number_label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
		number_label.shaded = true
		number_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		chest.add_child(number_label)
		var nm: String = str(kit.get("name", ""))
		if not nm.is_empty():
			name_label = Label3D.new()
			name_label.name = "PlayerName"
			name_label.text = nm.to_upper()
			name_label.font_size = 40
			name_label.outline_size = 8
			name_label.pixel_size = 0.0011
			name_label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
			name_label.shaded = true
			chest.add_child(name_label)
	if bool(kit.get("captain", false)):
		var arm: BoneAttachment3D = get_pivot("UpperArmL")
		armband = MeshInstance3D.new()
		armband.name = "CaptainArmband"
		if _band_mesh == null:
			var d := MeshUtil.new_data()
			MeshUtil.cylinder(d, Vector3(0, -0.025, 0), Vector3(0, 0.025, 0), 1.0, 1.0, 18, Color.WHITE, false)
			_band_mesh = d.commit()
		armband.mesh = _band_mesh
		armband.material_override = MaterialCache.color(Color(str(kit.get("captain_color", "#f5c400"))), 0.7)
		arm.add_child(armband)


## Idade em anos — SÓ DADO (decisão do dono, docs/MODELOS_DO_DONO.md): guarda `age`, mas não muda mais a malha,
## a altura, o rosto nem as cores. A API continua existindo para quem já a chama (partida, carreira).
func set_age(years: float) -> void:
	age = years


## Idade visual usada na construção: adulto fixo (VISUAL_AGE), exceto a criança do filme da infância.
func _visual_age_for(years: float) -> float:
	if str(kit.get("outfit", "football")) == "child" and years < 15.0:
		return years
	return VISUAL_AGE


## Perfil visual por idade do placeholder (aplicado UMA vez no build): 15 = corpo/rosto adolescente, 18 = adulto
## jovem; 19–27 mais anguloso e com mais massa; 33+ grisalho, rugas, entradas; < 15 (criança) o jovem mais magro.
func _apply_profile(years: float) -> void:
	_vis_age = years
	if skeleton == null:
		return
	if owner_model != null:
		_apply_rest()
		_place_attachments()
		_apply_colors()
		return
	_young = 1.0 - clampf((years - 15.0) / 3.0, 0.0, 1.0)
	var build_id: String = str(appearance.get("body_build", "atletico"))
	var bulk: float = {"magro": 0.0, "atletico": 0.05, "forte": 0.55}.get(build_id, 0.05)
	var slim: float = {"magro": 0.75, "atletico": 0.0, "forte": 0.0}.get(build_id, 0.0)
	bulk += smoothstep(18.0, 25.0, years) * 0.3 - smoothstep(33.0, 40.0, years) * 0.15
	slim += (1.0 - smoothstep(15.0, 18.5, years)) * 0.45
	bulk -= (1.0 - smoothstep(15.0, 18.5, years)) * 0.2
	if years < 15.0:
		slim += clampf((15.0 - years) / 6.0, 0.0, 1.0) * 0.5
	_bulk = clampf(bulk, 0.0, 1.2)
	_slim = clampf(slim, 0.0, 1.2)
	_apply_rest()
	_apply_shapes()
	var gene: float = float(_seed() % 100) / 100.0
	_recede = smoothstep(33.0, 40.0, years) * (0.35 + 0.65 * gene)
	_update_hair()
	_place_attachments()
	_apply_colors()


func _seed() -> int:
	if appearance.has("seed"):
		return absi(int(appearance["seed"]))
	var a: Dictionary = appearance.duplicate()
	a.erase("age")
	return absi(hash(var_to_str(a)))


func _cur_joints() -> PackedVector3Array:
	if owner_model != null:
		return owner_model.joints
	return CgBody.joints({"young": _young, "bulk": _bulk, "slim": _slim})


func _apply_rest() -> void:
	var j: PackedVector3Array = _cur_joints()
	for i: int in BONES.size():
		var local: Vector3 = j[i] if PARENTS[i] < 0 else j[i] - j[PARENTS[i]]
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
		skeleton.set_bone_pose_position(i, local)
		_skin.set_bind_pose(i, Transform3D(Basis.IDENTITY, -j[i]))
	# reatribui o Skin para o servidor de render usar as novas bind poses
	for mi: MeshInstance3D in [body, outfit]:
		if mi == null:
			continue
		mi.skin = null
		mi.skin = _skin
	if owner_model != null:
		rig_root.scale = Vector3.ONE
		_height_m = owner_model.height
		return
	var h_cm: float = float(appearance.get("height_cm", 0))
	var t: float = 1.0 - _young
	var nat: float = natural_height(t)
	var target: float = h_cm / 100.0 if h_cm > 50.0 else default_stature(t)
	_height_m = target
	var s: float = target / nat
	rig_root.scale = Vector3(s, s, s)


## Pesos do rosto: formato (catálogo) + nariz + identidade determinística por jogador (pequenas variações em
## TODOS os traços), somados aos de idade em _shape_weights().
func _face_weights() -> Dictionary:
	var w: Dictionary = {}
	for k: Variant in AvatarCatalog.FACE_SHAPES.get(str(appearance.get("face", "oval")), {}):
		w[k] = float(w.get(k, 0.0)) + float(AvatarCatalog.FACE_SHAPES[appearance["face"]][k])
	for k: Variant in AvatarCatalog.NOSE_SHAPES.get(str(appearance.get("nose", "medio")), {}):
		w[k] = float(w.get(k, 0.0)) + float(AvatarCatalog.NOSE_SHAPES[appearance["nose"]][k])
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed()
	for k: String in CgAssets.FACE_SHAPES:
		if k == "mature" or k == "aged":
			continue
		var amp: float = 0.55 if k in ["eyes_big", "eye_spacing", "eye_tilt", "lips_full", "mouth_wide", "ears_big",
			"head_long", "head_wide", "forehead_high", "chin_long", "eyes_deep"] else 0.35
		w[k] = float(w.get(k, 0.0)) + rng.randf_range(-amp, amp)
	return w


func _shape_weights() -> Dictionary:
	var w: Dictionary = _face.duplicate()
	var y: float = _vis_age
	w["young"] = _young
	w["bulk"] = _bulk
	w["slim"] = _slim
	w["mature"] = smoothstep(18.0, 27.0, y)
	w["aged"] = smoothstep(32.0, 45.0, y)
	w["cheeks_full"] = float(w.get("cheeks_full", 0.0)) + 0.35 * smoothstep(34.0, 44.0, y)
	# barba: volume geométrico por tipo (a cor/fios vêm do shader)
	var bd: String = str(appearance.get("beard", "nenhuma"))
	var vol: Dictionary = {"rala": {"beard_full": 0.2}, "cavanhaque": {"beard_chin": 1.0, "beard_mous": 0.8},
		"bigode": {"beard_mous": 1.0}, "barba_curta": {"beard_full": 0.45, "beard_mous": 0.5, "beard_side": 0.6},
		"barba_cheia": {"beard_full": 1.0, "beard_chin": 0.4, "beard_mous": 0.9, "beard_side": 1.0},
		"barba_lenhador": {"beard_full": 1.6, "beard_chin": 1.2, "beard_mous": 1.0, "beard_side": 1.2},
		"costeletas": {"beard_side": 1.0}, "contorno": {"beard_chin": 0.6, "beard_mous": 0.6, "beard_full": 0.25}}.get(bd, {})
	for k: Variant in vol:
		w[k] = vol[k]
	return w


func _apply_shapes() -> void:
	var w: Dictionary = _shape_weights()
	for mi: MeshInstance3D in [body, outfit]:
		if mi == null or mi.mesh == null:
			continue
		for i: int in mi.get_blend_shape_count():
			mi.set_blend_shape_value(i, 0.0)
		for k: Variant in w:
			var idx: int = mi.find_blend_shape_by_name(StringName(str(k)))
			if idx >= 0:
				mi.set_blend_shape_value(idx, clampf(float(w[k]), -1.5, 1.6))


func _update_hair() -> void:
	# o cabelo é gerado no espaço do osso Head do adulto; escala com a cabeça (idade) e o formato do crânio
	var r: Dictionary = rig_data()
	var hs: float = lerpf(float(r["adult"]["head_scale"]), float(r["young"]["head_scale"]), _young) / float(r["adult"]["head_scale"])
	var hw: float = float(_face.get("head_wide", 0.0))
	var hl: float = float(_face.get("head_long", 0.0))
	var fh: float = float(_face.get("forehead_high", 0.0))
	var sc := Vector3(1.0 + 0.05 * hw, 1.0 + 0.035 * fh, 1.0 + 0.045 * hl) * hs
	hair.transform = Transform3D(Basis.from_scale(sc), Vector3.ZERO)


func _place_attachments() -> void:
	var j: PackedVector3Array = _cur_joints()
	if owner_model != null:
		var ob: float = owner_model.back_z + 0.012
		if number_label:
			number_label.position = Vector3(0, 0.04, ob - j[2].z) + owner_model.number_offset
			number_label.rotation = Vector3(-0.06, 0, 0)
		if name_label:
			name_label.position = Vector3(0, 0.15, ob - j[2].z - 0.008) + owner_model.number_offset
			name_label.rotation = Vector3(-0.14, 0, 0)
		if armband:
			var d0: Vector3 = j[7] - j[6]
			var b0 := Basis(Quaternion(Vector3.UP, d0.normalized()))
			armband.transform = Transform3D(b0 * Basis.from_scale(Vector3(0.065, 1.0, 0.065)), d0 * 0.30)
		return
	var bz: Vector2 = back_z()
	var back: float = lerpf(bz.y, bz.x, _young) + 0.017 + _bulk * 0.008 - _slim * 0.006
	if number_label:
		number_label.position = Vector3(0, lerpf(0.04, 0.03, _young), back - j[2].z)
		number_label.rotation = Vector3(-0.06, 0, 0)
	if name_label:
		name_label.position = Vector3(0, lerpf(0.15, 0.135, _young), back - j[2].z - 0.008)
		name_label.rotation = Vector3(-0.14, 0, 0)
	if armband:
		var sh: Vector3 = j[6]
		var el: Vector3 = j[7]
		var dirv: Vector3 = (el - sh).normalized()
		var rr: float = 0.064 - 0.008 * _young + _bulk * 0.006 - _slim * 0.004
		var b := Basis(Quaternion(Vector3.UP, dirv))
		armband.transform = Transform3D(b * Basis.from_scale(Vector3(rr, 1.0, rr)), (el - sh) * 0.30)


func _apply_colors() -> void:
	if owner_model != null:
		_apply_owner_colors()
		return
	var app: Dictionary = appearance
	var skin := Color(AppearanceIds.SKIN_TONES[clampi(int(app.get("skin_tone", 4)), 0, 9)])
	var hc := Color(str(app.get("hair_color", "#3b2416")))
	var o: String = str(kit.get("outfit", "football"))
	var gk: bool = bool(kit.get("is_goalkeeper", false))
	var p := Color(str(kit.get("primary", "#c8102e")))
	var s := Color(str(kit.get("secondary", "#ffffff")))
	var acc := Color(str(kit.get("accent", "#111111")))
	var shorts := Color(str(kit.get("shorts", s.to_html() if not gk else "#1a1a1a")))
	var socks := Color(str(kit.get("socks", p.to_html())))
	var pattern: int = int(AvatarCatalog.KIT_PATTERNS.get(str(kit.get("pattern", "liso")), 0))
	match o:
		"suit":
			pattern = 6
		"casual":
			pattern = 7
		"tracksuit":
			pattern = 7
		"referee":
			pattern = 8
		"child":
			pattern = 9 if pattern == 0 else pattern
	var bst: Dictionary = AvatarCatalog.boot_style(str(app.get("boots", "classica_preta")))
	var boots := Color(str(app.get("boots_color", bst["color"])))
	var boots2 := Color(str(bst.get("accent", "#ffffff")))
	var sole := Color(str(bst.get("stud_color", "#cccccc")))
	var boot_pat: float = float(bst.get("pattern", 0))
	if o != "football" and o != "referee":
		boots = Color(str(kit.get("shoes_color", "#1a1a1a" if o == "suit" else "#f0f0f0")))
		boots2 = boots.darkened(0.25) if o == "suit" else Color("#d9d9d9")
		sole = Color("#1b1b1b") if o == "suit" else Color("#f4f4f4")
		boot_pat = 0.0
	var accs: Array = app.get("accessories", [])
	var barefoot: bool = bool(kit.get("barefoot", false))
	# pele (cobertura pela roupa para recuar a pele por baixo)
	var sleeve: float = 1.0 if CgOutfit.has_long_sleeve(_outfit_parts) else SLEEVE_T
	var lower: float = 1.0 if "pants" in _outfit_parts else SHORTS_T
	var sock_top: float = 5.0
	for part: String in _outfit_parts:
		if part.begins_with("socks"):
			sock_top = CgOutfit.SOCK_TOP_HIGH if part == "socks_high" else CgOutfit.SOCK_TOP
	var feet_cov: float = 0.0 if barefoot else 1.0
	var grey: float = smoothstep(32.0, 44.0, _vis_age) * 0.8
	var wrinkles: float = smoothstep(29.0, 41.0, _vis_age)
	var gloves: float = 1.0 if gk or "luvas_goleiro" in accs else 0.0
	var style: String = str(app.get("hair_style", "militar"))
	var beard: int = int(AvatarCatalog.BEARD_INDEX.get(str(app.get("beard", "nenhuma")), 0))
	var brows: int = int(AvatarCatalog.BROW_INDEX.get(str(app.get("brows", "media")), 1))
	var stubble: float = 0.0 if _vis_age < 17.0 else (0.25 + 0.5 * float(_seed() % 7) / 7.0) * (1.0 - 0.6 * float(hc.get_luminance() > 0.45))
	var mi: MeshInstance3D = body
	mi.set_instance_shader_parameter("skin_color", skin)
	mi.set_instance_shader_parameter("hair_color", hc)
	mi.set_instance_shader_parameter("eye_color", Color(str(app.get("eye_color", "#5e3b1d"))))
	mi.set_instance_shader_parameter("gloves_color", Color(str(kit.get("gloves", "#f4f4f4"))))
	mi.set_instance_shader_parameter("band_color", acc)
	mi.set_instance_shader_parameter("cover_params", Vector4(sleeve, lower, sock_top, feet_cov))
	mi.set_instance_shader_parameter("face_params", Vector4(beard, brows, CgHair.scalp_paint(style), _recede))
	mi.set_instance_shader_parameter("age_params", Vector4(grey, wrinkles, gloves, 1.0 if "munhequeira" in accs else 0.0))
	mi.set_instance_shader_parameter("extra_params", Vector4(1.0 if "tatuagem_braco" in accs else 0.0, stubble,
		0.0, float(kit.get("dirt", 0.0))))
	var om: MeshInstance3D = outfit
	om.set_instance_shader_parameter("shirt1", p)
	om.set_instance_shader_parameter("shirt2", s)
	om.set_instance_shader_parameter("shirt3", acc)
	om.set_instance_shader_parameter("shorts_color", shorts)
	om.set_instance_shader_parameter("socks_color", socks)
	om.set_instance_shader_parameter("boots_color", boots)
	om.set_instance_shader_parameter("boots2", boots2)
	om.set_instance_shader_parameter("sole_color", sole)
	om.set_instance_shader_parameter("kit_params", Vector4(pattern, boot_pat, float(kit.get("dirt", 0.0)), 1.0 if gk else 0.0))
	if hair:
		hair.set_instance_shader_parameter("hair_color", hc)
		hair.set_instance_shader_parameter("grey", grey)
		hair.set_instance_shader_parameter("tips", CgHair.tips(style))
		hair.set_instance_shader_parameter("recede", _recede)
		hair.set_instance_shader_parameter("accent_color", Color(str(kit.get("headband_color", acc.to_html()))))
	if headband:
		headband.set_instance_shader_parameter("accent_color", Color(str(kit.get("headband_color", acc.to_html()))))
	if number_label:
		number_label.modulate = s if pattern != 0 or s.get_luminance() < 0.9 or p.get_luminance() < 0.6 else acc
		if (number_label.modulate as Color).is_equal_approx(p):
			number_label.modulate = acc
		number_label.outline_modulate = acc if not acc.is_equal_approx(number_label.modulate) else p
	if name_label:
		name_label.modulate = number_label.modulate if number_label else s
		name_label.outline_modulate = number_label.outline_modulate if number_label else acc


## Cores do uniforme no modelo do dono (instance uniforms do owner_kit.gdshader, materiais compartilhados).
func _apply_owner_colors() -> void:
	var o: String = str(kit.get("outfit", "football"))
	var gk: bool = bool(kit.get("is_goalkeeper", false))
	var p := Color(str(kit.get("primary", "#c8102e")))
	var s := Color(str(kit.get("secondary", "#ffffff")))
	var acc := Color(str(kit.get("accent", "#111111")))
	var shorts := Color(str(kit.get("shorts", s.to_html() if not gk else "#1a1a1a")))
	var socks := Color(str(kit.get("socks", p.to_html())))
	var pattern: int = int(AvatarCatalog.KIT_PATTERNS.get(str(kit.get("pattern", "liso")), 0))
	if o != "football":
		pattern = 0
	var bst: Dictionary = AvatarCatalog.boot_style(str(appearance.get("boots", "classica_preta")))
	var boots := Color(str(kit.get("boots_color", appearance.get("boots_color", bst["color"]))))
	if o != "football" and o != "referee":
		boots = Color(str(kit.get("shoes_color", "#1a1a1a")))
	body.set_instance_shader_parameter("shirt_color", p)
	body.set_instance_shader_parameter("shirt2_color", s)
	body.set_instance_shader_parameter("shirt3_color", acc)
	body.set_instance_shader_parameter("shorts_color", shorts)
	body.set_instance_shader_parameter("socks_color", socks)
	body.set_instance_shader_parameter("boots_color", boots)
	body.set_instance_shader_parameter("gloves_color", Color(str(kit.get("gloves", "#f4f4f4"))))
	body.set_instance_shader_parameter("kit_params", Vector4(pattern, float(kit.get("dirt", 0.0)), 1.0 if gk else 0.0, 0.0))
	if number_label:
		number_label.modulate = s if pattern != 0 or s.get_luminance() < 0.9 or p.get_luminance() < 0.6 else acc
		if (number_label.modulate as Color).is_equal_approx(p):
			number_label.modulate = acc
		number_label.outline_modulate = acc if not acc.is_equal_approx(number_label.modulate) else p
	if name_label:
		name_label.modulate = number_label.modulate if number_label else s
		name_label.outline_modulate = number_label.outline_modulate if number_label else acc


## Troca só o uniforme (cores/número) sem refazer o corpo.
func set_kit(kit_in: Dictionary) -> void:
	var old_spec: Array[String] = _outfit_parts
	for k: Variant in kit_in:
		kit[k] = kit_in[k]
	if number_label:
		number_label.text = str(kit.get("number", ""))
	if name_label:
		name_label.text = str(kit.get("name", "")).to_upper()
	if outfit and _outfit_spec() != old_spec:
		_assign_meshes()
		_apply_shapes()
	_apply_colors()


## Troca o nível de detalhe (0 perto, 1 médio, 2 longe) mantendo idade/pose (só troca as malhas compartilhadas).
func set_lod(l: int) -> void:
	l = clampi(l, 0, LOD_COUNT - 1)
	if l == lod or body == null:
		return
	lod = l
	_assign_meshes()
	_apply_shapes()
	_apply_colors()
	rebuilt.emit()


# ------------------------------------------------------------------------------------------ API do rig

func get_bone_index(bone: String) -> int:
	return int(_bone_idx.get(bone, -1))


func bone_names() -> PackedStringArray:
	return BONES


## Rotação local relativa ao repouso (base de repouso = identidade).
func set_bone_rotation(bone: String, q: Quaternion) -> void:
	var i: int = get_bone_index(bone)
	if i >= 0:
		skeleton.set_bone_pose_rotation(i, q)


func get_bone_rotation(bone: String) -> Quaternion:
	var i: int = get_bone_index(bone)
	return skeleton.get_bone_pose_rotation(i) if i >= 0 else Quaternion.IDENTITY


## Deslocamento extra da raiz (ex.: abaixar o quadril ao agachar), em metros no espaço do personagem.
func set_hips_offset(offset: Vector3) -> void:
	var j: PackedVector3Array = _cur_joints()
	skeleton.set_bone_pose_position(0, j[0] + offset / rig_root.scale.x)


func get_bone_rest(bone: String) -> Transform3D:
	var i: int = get_bone_index(bone)
	return skeleton.get_bone_rest(i) if i >= 0 else Transform3D.IDENTITY


## Transform GLOBAL (mundo) do osso na pose atual.
func get_bone_global_transform(bone: String) -> Transform3D:
	var i: int = get_bone_index(bone)
	if i < 0:
		return global_transform
	return skeleton.global_transform * skeleton.get_bone_global_pose(i)


## Para câmera em 1ª pessoa: posição entre os olhos, orientação da cabeça.
func get_head_transform() -> Transform3D:
	var t: Transform3D = get_bone_global_transform("Head")
	if owner_model != null:
		return Transform3D(t.basis, t * (owner_model.eye - owner_model.joints[4]))
	var r: Dictionary = rig_data()
	var eye: Vector3 = (r["adult"]["eye"] as Vector3).lerp(r["young"]["eye"], _young)
	var j: PackedVector3Array = _cur_joints()
	return Transform3D(t.basis, t * (eye - j[4]))


func reset_pose() -> void:
	for i: int in BONES.size():
		skeleton.set_bone_pose_rotation(i, Quaternion.IDENTITY)
	var j: PackedVector3Array = _cur_joints()
	skeleton.set_bone_pose_position(0, j[0])


## BoneAttachment3D do osso (criado sob demanda) — para prender bola, luvas, objetos, câmera.
func get_pivot(bone: String) -> BoneAttachment3D:
	if _attach.has(bone):
		return _attach[bone]
	var a := BoneAttachment3D.new()
	a.name = bone + "Pivot"
	a.bone_name = bone
	skeleton.add_child(a)
	_attach[bone] = a
	return a


## Altura final em metros (sem cabelo).
func get_height() -> float:
	return _height_m


## Pose de teste para validar pesos do rig (braços, joelho, tronco e cabeça).
func debug_pose() -> void:
	reset_pose()
	set_bone_rotation("UpperArmL", Quaternion(Vector3.BACK, -0.9) * Quaternion(Vector3.RIGHT, 0.6))
	set_bone_rotation("ForearmL", Quaternion(Vector3.RIGHT, 1.2))
	set_bone_rotation("UpperArmR", Quaternion(Vector3.RIGHT, -0.9))
	set_bone_rotation("ForearmR", Quaternion(Vector3.RIGHT, 1.0))
	set_bone_rotation("ThighR", Quaternion(Vector3.RIGHT, 1.1))
	set_bone_rotation("ShinR", Quaternion(Vector3.RIGHT, -1.5))
	set_bone_rotation("FootR", Quaternion(Vector3.RIGHT, 0.3))
	set_bone_rotation("ThighL", Quaternion(Vector3.RIGHT, -0.3))
	set_bone_rotation("Spine", Quaternion(Vector3.UP, 0.25))
	set_bone_rotation("Chest", Quaternion(Vector3.RIGHT, 0.12))
	set_bone_rotation("Head", Quaternion(Vector3.UP, -0.5) * Quaternion(Vector3.RIGHT, -0.15))


# ------------------------------------------------------------------------------------------ medições

func triangle_count() -> int:
	var total: int = 0
	for mi: MeshInstance3D in [body, outfit, hair, headband, armband]:
		if mi and mi.mesh:
			total += MeshUtil.triangle_count(mi.mesh)
	return total


## Memória aproximada EXCLUSIVA desta instância (as malhas são compartilhadas): buffers de skinning/blend
## na GPU (corpo + roupa) + nós. As malhas compartilhadas são contadas em `shared_memory_bytes()`.
func estimated_memory_bytes() -> int:
	var verts: int = 0
	for mi: MeshInstance3D in [body, outfit]:
		if mi and mi.mesh:
			for si: int in mi.mesh.get_surface_count():
				verts += mi.mesh.surface_get_array_len(si)
	return verts * 48 + 8000


static func shared_memory_bytes() -> int:
	var total: int = 0
	for l: int in LOD_COUNT:
		total += CgAssets.mesh_bytes(body_mesh(l))
	return total
