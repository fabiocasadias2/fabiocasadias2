class_name AnimProps
extends RefCounted
## Objetos de apoio das animações (presos ao BoneAttachment3D da mão): cartão, apito, contrato, camisa
## (foto de apresentação) e bola (só vitrine; no jogo o motor usa a bola real). Malhas compartilhadas.

static var _meshes: Dictionary = {}

const CARD_COLORS := {"amarelo": "#f2d000", "yellow": "#f2d000", "vermelho": "#d4141c", "red": "#d4141c"}


static func _mesh(kind: String) -> Mesh:
	if _meshes.has(kind):
		return _meshes[kind]
	var m: Mesh
	match kind:
		"card":
			var b := BoxMesh.new()
			b.size = Vector3(0.065, 0.095, 0.004)
			m = b
		"whistle":
			var d := MeshUtil.new_data()
			MeshUtil.cylinder(d, Vector3(0, 0, 0.0), Vector3(0, 0, -0.05), 0.012, 0.012, 8, Color(0.75, 0.75, 0.78))
			MeshUtil.sphere(d, Vector3(0, -0.012, 0.0), Vector3(0.016, 0.016, 0.016), 8, 5, Color(0.75, 0.75, 0.78))
			m = d.commit()
		"contract":
			var b2 := BoxMesh.new()
			b2.size = Vector3(0.21, 0.003, 0.29)
			m = b2
		"shirt":
			var d2 := MeshUtil.new_data()
			# camisa estendida (tronco + mangas) num plano vertical
			MeshUtil.box(d2, Vector3(0, -0.36, 0), Vector3(0.24, 0.36, 0.008), Color.WHITE)
			MeshUtil.box(d2, Vector3(-0.31, -0.1, 0), Vector3(0.09, 0.1, 0.008), Color.WHITE)
			MeshUtil.box(d2, Vector3(0.31, -0.1, 0), Vector3(0.09, 0.1, 0.008), Color.WHITE)
			m = d2.commit()
		"ball", "ball2":
			m = BallBuilder.mesh(1)
		_:
			var s := SphereMesh.new()
			s.radius = 0.03
			s.height = 0.06
			m = s
	_meshes[kind] = m
	return m


static func make(kind: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Prop_" + kind
	mi.mesh = _mesh(kind)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match kind:
		"whistle":
			mi.material_override = MaterialCache.vertex_color(0.3)
		"contract":
			mi.material_override = MaterialCache.color(Color(0.96, 0.95, 0.9), 0.9)
		"shirt":
			mi.material_override = MaterialCache.vertex_color()
		"ball", "ball2":
			mi.material_override = MaterialCache.vertex_color(0.45)
		_:
			mi.material_override = MaterialCache.color(Color("#f2d000"), 0.6)
	return mi


## Posiciona o objeto em relação ao pivô do osso (mão: o pivô é o punho; a mão aponta para −Y em repouso).
static func configure(node: Node3D, kind: String, bone: String, params: Dictionary) -> void:
	var mi: MeshInstance3D = node as MeshInstance3D
	var side: float = -1.0 if bone.ends_with("L") else 1.0
	match kind:
		"card":
			var c: String = str(params.get("color", "amarelo")).to_lower()
			mi.material_override = MaterialCache.color(Color(str(CARD_COLORS.get(c, "#f2d000"))), 0.55)
			node.position = Vector3(0.0, -0.11, -0.012)
			node.rotation = Vector3.ZERO
		"whistle":
			node.position = Vector3(-0.01 * side, -0.085, -0.03)
			node.rotation = Vector3(0.0, 0.0, 0.0)
		"contract":
			node.position = Vector3(0.0, -0.1, -0.12)
			node.rotation = Vector3(0.35, 0.0, 0.0)
		"shirt":
			var col: Color = Color.from_string(str(params.get("shirt_color", params.get("color", "#c8102e"))),
				Color("#c8102e"))
			mi.material_override = MaterialCache.color(col, 0.85)
			# preso ao peito, à frente do corpo, a gola na altura das mãos
			node.position = Vector3(0.0, 0.12, -0.24)
			node.rotation = Vector3.ZERO
		"ball":
			node.position = Vector3(-0.02 * side, -0.12, -0.08)
			node.rotation = Vector3.ZERO
		"ball2":
			node.position = Vector3(-0.12 * side, -0.09, -0.02)
			node.rotation = Vector3.ZERO
