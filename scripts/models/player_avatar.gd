class_name PlayerAvatar
extends Node3D
## Avatar 3D de jogador/personagem (Modelador). Corpo vindo dos modelos do dono (referencias/modelos, processados
## por tools/model_pipeline) com Skeleton3D de 19 ossos, blend shapes de idade/físico/rosto e tingimento por região
## num único shader compartilhado (cores por instância).
##
## USO
##   var av := PlayerAvatar.new()
##   add_child(av)
##   av.build(player_data.appearance, kit, 0)     # kit: {primary, secondary, accent, pattern, number, name,
##                                                #       is_goalkeeper, captain[, shorts, socks, outfit]}
##   av.set_age(player_data.age)                  # 15 -> 18 (blend shape) -> adulto -> veterano
##
## RIG (para o Animador) — ossos com os nomes do contrato (BONES abaixo). Em repouso TODOS os ossos têm base
## identidade (eixos = eixos do personagem: +X direita, +Y cima, -Z frente), pose em "A" (braços ~25° abaixo
## da horizontal... ver docs/HANDOFF.md [3]). Animar = rotação LOCAL relativa ao repouso:
##   av.set_bone_rotation("ShinL", Quaternion(Vector3.RIGHT, -0.8))   # dobra o joelho (calcanhar para trás)
##   av.set_bone_rotation("UpperArmR", Quaternion(Vector3.BACK, 0.6)) # abre/abaixa o braço direito
##   av.reset_pose()
## Outras: get_bone_index(nome), get_bone_rest(nome), get_bone_rotation(nome), get_bone_global_transform(nome)
## (mundo), get_pivot(nome) (BoneAttachment3D para prender objetos), get_head_transform() (câmera 1ª pessoa),
## skeleton (Skeleton3D), debug_pose().

signal rebuilt

const BONES: PackedStringArray = ["Hips", "Spine", "Chest", "Neck", "Head",
	"ShoulderL", "UpperArmL", "ForearmL", "HandL", "ShoulderR", "UpperArmR", "ForearmR", "HandR",
	"ThighL", "ShinL", "FootL", "ThighR", "ShinR", "FootR"]
const PARENTS: PackedInt32Array = [-1, 0, 1, 2, 3, 2, 5, 6, 7, 2, 9, 10, 11, 0, 13, 14, 0, 16, 17]
const BODY_PATH := "res://assets/models/player/body_lod%d.res"
const TEX_DIR := "res://assets/models/player/"
const BODY_SHADER: Shader = preload("res://scripts/models/shaders/body.gdshader")
const HAIR_SHADER: Shader = preload("res://scripts/models/shaders/hair.gdshader")
## Orçamentos (triângulos do corpo por LOD; cabelo à parte).
const LOD_COUNT := 3
## Limites padrão das regiões do uniforme (t ao longo do braço/perna) — casam com as bainhas esculpidas do modelo.
const SLEEVE_T := 0.36
const SHORTS_T := 0.29

static var _bodies: Dictionary = {}
static var _body_mat: ShaderMaterial
static var _hair_mat: ShaderMaterial
static var _band_mesh: ArrayMesh
static var _back_z: Vector2 = Vector2(-1, -1)

var appearance: Dictionary = {}
var kit: Dictionary = {}
var lod: int = 0
var age: float = 24.0
var skeleton: Skeleton3D
var body: MeshInstance3D
var rig_root: Node3D
var hair: MeshInstance3D
var headband: MeshInstance3D
var number_label: Label3D
var name_label: Label3D
var armband: MeshInstance3D
var studs: Array[MeshInstance3D] = []

var _bone_idx: Dictionary = {}
var _skin: Skin
var _attach: Dictionary = {}
var _t: float = 0.0
var _recede: float = 0.0
var _height_m: float = 0.0


# ------------------------------------------------------------------------------------------ recursos estáticos

static func body_mesh(l: int) -> ArrayMesh:
	l = clampi(l, 0, LOD_COUNT - 1)
	if not _bodies.has(l):
		_bodies[l] = load(BODY_PATH % l) as ArrayMesh
	return _bodies[l]


static func rig_data() -> Dictionary:
	var m: ArrayMesh = body_mesh(0)
	return m.get_meta("rig", {}) if m else {}


static func body_material() -> ShaderMaterial:
	if _body_mat == null:
		_body_mat = ShaderMaterial.new()
		_body_mat.shader = BODY_SHADER
		_body_mat.resource_name = "player_body"
		# texturas compartilhadas (bake do high-poly do meshy_a, 2048²; detalhes repetíveis 256²)
		_body_mat.set_shader_parameter("nrm_tex", load(TEX_DIR + "body_nrm.png"))
		_body_mat.set_shader_parameter("mask_tex", load(TEX_DIR + "body_mask.png"))
		_body_mat.set_shader_parameter("detail_skin", load(TEX_DIR + "detail_skin_n.png"))
		_body_mat.set_shader_parameter("detail_cloth", load(TEX_DIR + "detail_cloth_n.png"))
	return _body_mat


static func hair_material() -> ShaderMaterial:
	if _hair_mat == null:
		_hair_mat = ShaderMaterial.new()
		_hair_mat.shader = HAIR_SHADER
		_hair_mat.resource_name = "player_hair"
		_hair_mat.set_shader_parameter("cards_tex", load(TEX_DIR + "hair_cards.png"))
	return _hair_mat


static func joints(t: float) -> PackedVector3Array:
	var r: Dictionary = rig_data()
	var out := PackedVector3Array()
	var jy: Array = r.get("joints_young", [])
	var ja: Array = r.get("joints_adult", [])
	for i: int in BONES.size():
		var a := Vector3(jy[i][0], jy[i][1], jy[i][2])
		var b := Vector3(ja[i][0], ja[i][1], ja[i][2])
		out.append(a.lerp(b, t))
	return out


## Estatura padrão (topo do crânio, sem cabelo) quando a aparência não traz height_cm: 1,68 m aos 15 e
## 1,80 m aos 18+ (as proporções vêm dos modelos do dono; a escala é uniforme).
static func default_stature(t: float) -> float:
	return lerpf(1.68, 1.80, t)


## Altura (topo do crânio) da malha sem escala, na idade t (0 = 15 anos, 1 = 18).
static func natural_height(t: float) -> float:
	var r: Dictionary = rig_data()
	return lerpf(float(r.get("height_young", 1.68)), float(r.get("height_adult", 1.8)), t)


static func skull(t: float) -> Dictionary:
	var r: Dictionary = rig_data()
	var sy: Dictionary = r.get("skull_young", {})
	var sa: Dictionary = r.get("skull_adult", {})
	var cy := Vector3(sy["center"][0], sy["center"][1], sy["center"][2])
	var ca := Vector3(sa["center"][0], sa["center"][1], sa["center"][2])
	var ry := Vector3(sy["radii"][0], sy["radii"][1], sy["radii"][2])
	var ra := Vector3(sa["radii"][0], sa["radii"][1], sa["radii"][2])
	return {"center": cy.lerp(ca, t), "radii": ry.lerp(ra, t)}


## z das costas na altura do peito (jovem, adulto) — para posicionar número/nome.
static func back_z() -> Vector2:
	if _back_z.x > -0.5:
		return _back_z
	var m: ArrayMesh = body_mesh(0)
	var arr: Array = m.surface_get_arrays(0)
	var bs: Array = m.surface_get_blend_shape_arrays(0)
	var vy: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ai: int = -1
	for i: int in m.get_blend_shape_count():
		if m.get_blend_shape_name(i) == &"age_adult":
			ai = i
	var va: PackedVector3Array = vy.duplicate()
	if ai >= 0:
		var dv: PackedVector3Array = (bs[ai] as Array)[Mesh.ARRAY_VERTEX]
		for i: int in va.size():
			va[i] += dv[i]
	var j0: PackedVector3Array = joints(0.0)
	var j1: PackedVector3Array = joints(1.0)
	var zy: float = 0.0
	var za: float = 0.0
	for i: int in vy.size():
		if absf(vy[i].x) < 0.04 and vy[i].y > j0[2].y + 0.02 and vy[i].y < j0[2].y + 0.12:
			zy = maxf(zy, vy[i].z)
		if absf(va[i].x) < 0.04 and va[i].y > j1[2].y + 0.02 and va[i].y < j1[2].y + 0.14:
			za = maxf(za, va[i].z)
	_back_z = Vector2(zy, za)
	return _back_z


# ------------------------------------------------------------------------------------------ construção

## Gera o personagem. `appearance` no formato do contrato (seção 5) — pode trazer `age` (anos); `kit` = uniforme.
func build(app: Dictionary, kit_in: Dictionary, lod_in: int = 0) -> void:
	appearance = AvatarCatalog.normalized(app)
	kit = AvatarCatalog.default_kit()
	for k: Variant in kit_in:
		kit[k] = kit_in[k]
	lod = clampi(lod_in, 0, LOD_COUNT - 1)
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	_attach.clear()
	studs.clear()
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
	body = MeshInstance3D.new()
	body.name = "Body"
	skeleton.add_child(body)
	body.mesh = body_mesh(lod)
	body.skeleton = NodePath("..")
	body.skin = _skin
	body.material_override = body_material()
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if lod < 2 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# cabelo e faixa presos à cabeça
	var head_att: BoneAttachment3D = get_pivot("Head")
	hair = MeshInstance3D.new()
	hair.name = "Hair"
	hair.material_override = hair_material()
	hair.cast_shadow = body.cast_shadow
	head_att.add_child(hair)
	if "faixa" in appearance.get("accessories", []):
		headband = MeshInstance3D.new()
		headband.name = "Headband"
		headband.mesh = HairBuilder.headband(lod)
		headband.material_override = hair_material()
		head_att.add_child(headband)
	else:
		headband = null
	_build_kit_extras()
	var a: float = float(app.get("age", kit_in.get("age", age)))
	age = -1.0
	set_age(a)
	_apply_colors()
	rebuilt.emit()


func _build_kit_extras() -> void:
	number_label = null
	name_label = null
	armband = null
	var outfit: String = str(kit.get("outfit", "football"))
	if outfit == "football" and lod < 2:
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
		if not nm.is_empty() and lod == 0:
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
			MeshUtil.cylinder(d, Vector3(0, -0.025, 0), Vector3(0, 0.025, 0), 1.0, 1.0, 14, Color.WHITE, false)
			_band_mesh = d.commit()
		armband.mesh = _band_mesh
		armband.material_override = MaterialCache.color(Color(str(kit.get("captain_color", "#f5c400"))), 0.7)
		arm.add_child(armband)
	# travas: fazem parte da malha (bake do modelo); a cor do solado/travas vem do estilo (shader)


## Idade em anos: 15 = modelo jovem (meshy_a), 18 = modelo de 18 anos (meshy_b, via blend shape);
## 22–30 mais massa e rosto anguloso; 33+ grisalho, rugas e entradas. Abaixo de 15 (criança) usa o jovem.
func set_age(years: float) -> void:
	age = years
	if skeleton == null:
		return
	_t = clampf((years - 15.0) / 3.0, 0.0, 1.0)
	_apply_rest()
	_apply_shapes()
	var style: String = str(appearance.get("hair_style", "militar"))
	var gene: float = float(absi(hash(str(appearance.get("face", "")) + str(appearance.get("skin_tone", 0)) + style)) % 100) / 100.0
	var rec: float = smoothstep(33.0, 40.0, years) * (0.35 + 0.65 * gene) if HairBuilder.has_mesh(style) else 0.0
	_recede = rec
	_update_hair()
	_place_attachments()
	if body != null:
		_apply_colors()


func _apply_rest() -> void:
	var j: PackedVector3Array = joints(_t)
	for i: int in BONES.size():
		var local: Vector3 = j[i] if PARENTS[i] < 0 else j[i] - j[PARENTS[i]]
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, local))
		skeleton.set_bone_pose_position(i, local)
		_skin.set_bind_pose(i, Transform3D(Basis.IDENTITY, -j[i]))
	# reatribui o Skin para garantir que o servidor de render use as novas bind poses
	body.skin = null
	body.skin = _skin
	var h_cm: float = float(appearance.get("height_cm", 0))
	var nat: float = natural_height(_t)
	var target: float = h_cm / 100.0 if h_cm > 50.0 else default_stature(_t)
	_height_m = target
	var s: float = target / nat
	rig_root.scale = Vector3(s, s, s)


func _shape_weights() -> Dictionary:
	var w: Dictionary = {}
	var y: float = age
	w["age_adult"] = _t
	var build: String = str(appearance.get("body_build", "atletico"))
	var bulk: float = {"magro": 0.0, "atletico": 0.05, "forte": 0.55}.get(build, 0.05)
	var slim: float = {"magro": 0.75, "atletico": 0.0, "forte": 0.0}.get(build, 0.0)
	bulk += smoothstep(18.0, 25.0, y) * 0.3 - smoothstep(33.0, 40.0, y) * 0.15
	# 15–17: corpo ainda de adolescente (mais magro); < 15 (criança) mais ainda
	slim += (1.0 - smoothstep(15.0, 18.5, y)) * 0.55
	bulk -= (1.0 - smoothstep(15.0, 18.5, y)) * 0.2
	if y < 15.0:
		slim += clampf((15.0 - y) / 6.0, 0.0, 1.0) * 0.5
	w["bulk"] = clampf(bulk, 0.0, 1.5)
	w["slim"] = clampf(slim, 0.0, 1.5)
	for k: Variant in AvatarCatalog.FACE_SHAPES.get(str(appearance.get("face", "oval")), {}):
		w[k] = float(w.get(k, 0.0)) + float(AvatarCatalog.FACE_SHAPES[appearance["face"]][k])
	for k: Variant in AvatarCatalog.NOSE_SHAPES.get(str(appearance.get("nose", "medio")), {}):
		w[k] = float(w.get(k, 0.0)) + float(AvatarCatalog.NOSE_SHAPES[appearance["nose"]][k])
	# maturidade (rosto mais anguloso, 19–27) e envelhecimento (papada/pálpebras, 33+): blend shapes do modelo
	w["mature"] = smoothstep(18.0, 27.0, y)
	w["aged"] = smoothstep(32.0, 45.0, y)
	w["cheeks_full"] = float(w.get("cheeks_full", 0.0)) + 0.35 * smoothstep(34.0, 44.0, y)
	return w


func _apply_shapes() -> void:
	var w: Dictionary = _shape_weights()
	for i: int in body.get_blend_shape_count():
		body.set_blend_shape_value(i, 0.0)
	for k: Variant in w:
		var idx: int = body.find_blend_shape_by_name(StringName(str(k)))
		if idx >= 0:
			body.set_blend_shape_value(idx, clampf(float(w[k]), -1.5, 1.5))


func _update_hair() -> void:
	var style: String = str(appearance.get("hair_style", "militar"))
	hair.mesh = HairBuilder.build(style, lod, _recede) if HairBuilder.has_mesh(style) else null
	var sk: Dictionary = skull(_t)
	var j: PackedVector3Array = joints(_t)
	var xf := Transform3D(Basis.from_scale(sk["radii"]), sk["center"] - j[4])
	# os cards foram gerados no espaço local do osso Head (jovem); com a idade a cabeça encolhe em volta da junta
	var r: Dictionary = rig_data()
	var hs: float = lerpf(1.0, float(r.get("head_scale_adult", 0.95)), _t)
	var hp: Vector3 = Vector3(0.0, float(r.get("head_scale_pivot_dy", 0.0035)), 0.0)
	hair.transform = Transform3D(Basis.from_scale(Vector3.ONE * hs), hp * (1.0 - hs))
	if headband:
		headband.transform = xf


func _place_attachments() -> void:
	var j: PackedVector3Array = joints(_t)
	var bz: Vector2 = back_z()
	var bulk: float = float(_shape_weights().get("bulk", 0.0))
	var back: float = lerpf(bz.x, bz.y, _t) + 0.004 + bulk * 0.01
	if number_label:
		number_label.position = Vector3(0, lerpf(0.06, 0.03, _t), back - j[2].z)
		number_label.rotation = Vector3(-0.08, 0, 0)
	if name_label:
		name_label.position = Vector3(0, lerpf(0.15, 0.13, _t), back - j[2].z - 0.006)
		name_label.rotation = Vector3(-0.15, 0, 0)
	if armband:
		var sh: Vector3 = j[6]
		var el: Vector3 = j[7]
		var dirv: Vector3 = (el - sh).normalized()
		var r: float = lerpf(0.062, 0.05, _t) + bulk * 0.006
		var b := Basis(Quaternion(Vector3.UP, dirv))
		armband.transform = Transform3D(b * Basis.from_scale(Vector3(r, 1.0, r)), (el - sh) * 0.32)


func _apply_colors() -> void:
	var app: Dictionary = appearance
	var skin := Color(AppearanceIds.SKIN_TONES[clampi(int(app.get("skin_tone", 4)), 0, 9)])
	var hc := Color(str(app.get("hair_color", "#3b2416")))
	var outfit: String = str(kit.get("outfit", "football"))
	var gk: bool = bool(kit.get("is_goalkeeper", false))
	var p := Color(str(kit.get("primary", "#c8102e")))
	var s := Color(str(kit.get("secondary", "#ffffff")))
	var acc := Color(str(kit.get("accent", "#111111")))
	var shorts := Color(str(kit.get("shorts", s.to_html() if not gk else "#1a1a1a")))
	var socks := Color(str(kit.get("socks", p.to_html())))
	var pattern: int = int(AvatarCatalog.KIT_PATTERNS.get(str(kit.get("pattern", "liso")), 0))
	var sleeve: float = 1.0 if gk or str(kit.get("sleeve", "")) == "long" else SLEEVE_T
	var shorts_len: float = SHORTS_T
	var sock_top: float = 0.30 if "caneleira_alta" in app.get("accessories", []) else 0.48
	var shoes: float = 0.0
	match outfit:
		"suit":
			pattern = 6
			sleeve = 1.0
			shorts_len = 0.95
			shoes = 2.0
			sock_top = 5.0
		"casual":
			pattern = 7
			shorts_len = float(kit.get("pants", 0.95))
			shoes = 1.0
			sock_top = 5.0
		"referee":
			pattern = 8
		"child":
			pattern = 9 if pattern == 0 else pattern
			sock_top = 5.0
			shoes = 1.0
	var boot_id: String = str(app.get("boots", "classica_preta"))
	var bst: Dictionary = AvatarCatalog.boot_style(boot_id)
	var boots := Color(str(app.get("boots_color", bst["color"])))
	if outfit != "football" and outfit != "referee":
		boots = Color(str(kit.get("shoes_color", "#1a1a1a" if outfit == "suit" else "#f0f0f0")))
	if bool(kit.get("barefoot", false)):
		boots = skin
		shoes = 3.0
	var mi: MeshInstance3D = body
	mi.set_instance_shader_parameter("skin_color", skin)
	mi.set_instance_shader_parameter("hair_color", hc)
	mi.set_instance_shader_parameter("eye_color", Color(str(app.get("eye_color", "#5e3b1d"))))
	mi.set_instance_shader_parameter("shirt1", p)
	mi.set_instance_shader_parameter("shirt2", s)
	mi.set_instance_shader_parameter("shirt3", acc)
	mi.set_instance_shader_parameter("shorts_color", shorts)
	mi.set_instance_shader_parameter("socks_color", socks)
	mi.set_instance_shader_parameter("boots_color", boots)
	mi.set_instance_shader_parameter("boots2", Color(str(bst.get("accent", "#ffffff"))))
	var sole: Color = Color(str(bst.get("stud_color", "#cccccc"))).srgb_to_linear()
	mi.set_instance_shader_parameter("boot_params", Vector4(float(bst.get("pattern", 0)), sole.r, sole.g, sole.b))
	mi.set_instance_shader_parameter("gloves_color", Color(str(kit.get("gloves", "#f4f4f4"))))
	mi.set_instance_shader_parameter("kit_params", Vector4(pattern, sleeve, shorts_len, sock_top))
	var style: String = str(app.get("hair_style", "militar"))
	var beard: int = int(AvatarCatalog.BEARD_INDEX.get(str(app.get("beard", "nenhuma")), 0))
	var brows: int = int(AvatarCatalog.BROW_INDEX.get(str(app.get("brows", "media")), 1))
	mi.set_instance_shader_parameter("face_params", Vector4(beard, brows, HairBuilder.scalp_paint(style), _recede))
	var grey: float = smoothstep(32.0, 44.0, age) * 0.8
	var wrinkles: float = smoothstep(29.0, 41.0, age)
	var accs: Array = app.get("accessories", [])
	var gloves: float = 1.0 if gk or "luvas_goleiro" in accs else 0.0
	mi.set_instance_shader_parameter("age_params", Vector4(grey, wrinkles, gloves, 1.0 if "munhequeira" in accs else 0.0))
	mi.set_instance_shader_parameter("extra_params", Vector4(1.0 if "tatuagem_braco" in accs else 0.0, shoes,
		0.0, float(kit.get("dirt", 0.0))))
	if hair:
		hair.set_instance_shader_parameter("hair_color", hc)
		hair.set_instance_shader_parameter("grey", grey)
		hair.set_instance_shader_parameter("tips", HairBuilder.tips(style))
		hair.set_instance_shader_parameter("recede", _recede)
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


## Troca só o uniforme (cores/número) sem refazer o corpo.
func set_kit(kit_in: Dictionary) -> void:
	for k: Variant in kit_in:
		kit[k] = kit_in[k]
	if number_label:
		number_label.text = str(kit.get("number", ""))
	if name_label:
		name_label.text = str(kit.get("name", "")).to_upper()
	_apply_colors()


## Troca o nível de detalhe (0 perto, 1 médio, 2 longe) mantendo idade/pose.
func set_lod(l: int) -> void:
	l = clampi(l, 0, LOD_COUNT - 1)
	if l == lod or body == null:
		return
	var poses: Array[Quaternion] = []
	for i: int in BONES.size():
		poses.append(skeleton.get_bone_pose_rotation(i))
	build(appearance.merged({"age": age}, true), kit, l)
	for i: int in BONES.size():
		skeleton.set_bone_pose_rotation(i, poses[i])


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
	var j: PackedVector3Array = joints(_t)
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
	var sk: Dictionary = skull(_t)
	var j: PackedVector3Array = joints(_t)
	var eye_local := Vector3(0.0, sk["center"].y - j[4].y - 0.01, sk["center"].z - j[4].z - sk["radii"].z * 0.85)
	return Transform3D(t.basis, t * eye_local)


func reset_pose() -> void:
	for i: int in BONES.size():
		skeleton.set_bone_pose_rotation(i, Quaternion.IDENTITY)
	var j: PackedVector3Array = joints(_t)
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
	var total: int = MeshUtil.triangle_count(body.mesh) if body else 0
	if hair and hair.mesh:
		total += MeshUtil.triangle_count(hair.mesh)
	if headband and headband.mesh:
		total += MeshUtil.triangle_count(headband.mesh)
	if armband and armband.mesh:
		total += MeshUtil.triangle_count(armband.mesh)
	for s: MeshInstance3D in studs:
		total += MeshUtil.triangle_count(s.mesh)
	return total


## Memória aproximada EXCLUSIVA desta instância (a malha do corpo é compartilhada): buffer de skinning/blend
## na GPU + nós. A malha compartilhada é contada em `shared_memory_bytes()`.
func estimated_memory_bytes() -> int:
	var verts: int = (body.mesh.surface_get_array_len(0) if body and body.mesh else 0)
	return verts * 48 + 6000


static func shared_memory_bytes() -> int:
	var total: int = 0
	for l: int in LOD_COUNT:
		var m: ArrayMesh = body_mesh(l)
		var v: int = m.surface_get_array_len(0)
		total += v * (12 + 12 + 8 + 8 + 16 + 16 + 16 + 16) + m.surface_get_array_index_len(0) * 4
		total += m.get_blend_shape_count() * v * 24
	return total
