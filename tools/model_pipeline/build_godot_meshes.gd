extends SceneTree
## (3B) Também grava TANGENT (mesmo frame usado no bake do normal map) e CUSTOM1 (posição de repouso x,y,z).
## Converte a saída do pipeline Python (tools/model_pipeline/_cache/player_lod*.bin/.json) em recursos do Godot:
##   assets/models/player/body_lod{0,1,2}.res  (ArrayMesh com skin weights, blend shapes, UV, UV2, COLOR, CUSTOM0)
## Uso: /opt/godot47 --headless --path . -s res://tools/model_pipeline/build_godot_meshes.gd

const SRC := "res://tools/model_pipeline/_cache/player_lod%d"
const DST := "res://assets/models/player/body_lod%d.res"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/models/player"))
	var ok := true
	for lod: int in 3:
		if not _convert(lod):
			ok = false
	# cabelos (hair cards) — tools/model_pipeline/hair.py
	var idx_txt: String = FileAccess.get_file_as_string("res://tools/model_pipeline/_cache/hair_index.json")
	if not idx_txt.is_empty():
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/models/player/hair"))
		var idx: Dictionary = JSON.parse_string(idx_txt)
		var n: int = 0
		for st: String in idx["styles"]:
			for lod: int in 3:
				if _convert_hair(st, lod):
					n += 1
		print("cabelos: %d malhas" % n)
	quit(0 if ok else 1)


func _load_chunks(base: String) -> Array:
	var meta_txt: String = FileAccess.get_file_as_string(base + ".json")
	if meta_txt.is_empty():
		return []
	var meta: Dictionary = JSON.parse_string(meta_txt)
	var blob: PackedByteArray = FileAccess.get_file_as_bytes(base + ".bin")
	var chunks: Dictionary = {}
	for e: Dictionary in meta["layout"]:
		var off: int = int(e["offset"])
		var cnt: int = int(e["count"])
		var bytes: PackedByteArray = blob.slice(off, off + cnt * 4)
		chunks[e["name"]] = bytes.to_int32_array() if bool(e.get("int", false)) else bytes.to_float32_array()
	return [meta, chunks]


func _convert_hair(style: String, lod: int) -> bool:
	var r: Array = _load_chunks("res://tools/model_pipeline/_cache/hair_%s_lod%d" % [style, lod])
	if r.is_empty():
		return false
	var chunks: Dictionary = r[1]
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v3(chunks["vertex"])
	arrays[Mesh.ARRAY_NORMAL] = _v3(chunks["normal"])
	arrays[Mesh.ARRAY_TANGENT] = chunks["tangent"] as PackedFloat32Array
	arrays[Mesh.ARRAY_TEX_UV] = _v2(chunks["uv"])
	arrays[Mesh.ARRAY_TEX_UV2] = _v2(chunks["uv2"])
	arrays[Mesh.ARRAY_COLOR] = _col(chunks["color"])
	arrays[Mesh.ARRAY_INDEX] = chunks["index"] as PackedInt32Array
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.resource_name = "hair_%s_lod%d" % [style, lod]
	return ResourceSaver.save(mesh, "res://assets/models/player/hair/%s_lod%d.res" % [style, lod], ResourceSaver.FLAG_COMPRESS) == OK


func _convert(lod: int) -> bool:
	var base: String = SRC % lod
	var meta_txt: String = FileAccess.get_file_as_string(base + ".json")
	if meta_txt.is_empty():
		push_error("pipeline: faltando %s.json (rode build_player.py)" % base)
		return false
	var meta: Dictionary = JSON.parse_string(meta_txt)
	var blob: PackedByteArray = FileAccess.get_file_as_bytes(base + ".bin")
	var chunks: Dictionary = {}
	for e: Dictionary in meta["layout"]:
		var off: int = int(e["offset"])
		var cnt: int = int(e["count"])
		var bytes: PackedByteArray = blob.slice(off, off + cnt * 4)
		if bool(e.get("int", false)):
			chunks[e["name"]] = bytes.to_int32_array()
		else:
			chunks[e["name"]] = bytes.to_float32_array()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v3(chunks["vertex"])
	arrays[Mesh.ARRAY_NORMAL] = _v3(chunks["normal"])
	if chunks.has("tangent"):
		arrays[Mesh.ARRAY_TANGENT] = chunks["tangent"] as PackedFloat32Array
	arrays[Mesh.ARRAY_TEX_UV] = _v2(chunks["uv"])
	arrays[Mesh.ARRAY_TEX_UV2] = _v2(chunks["uv2"])
	arrays[Mesh.ARRAY_COLOR] = _col(chunks["color"])
	arrays[Mesh.ARRAY_CUSTOM0] = chunks["custom0"] as PackedFloat32Array
	if chunks.has("custom1"):
		arrays[Mesh.ARRAY_CUSTOM1] = chunks["custom1"] as PackedFloat32Array
	var bf: PackedFloat32Array = chunks["bones"]
	var bones := PackedInt32Array()
	bones.resize(bf.size())
	for i: int in bf.size():
		bones[i] = int(bf[i])
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = chunks["weights"] as PackedFloat32Array
	arrays[Mesh.ARRAY_INDEX] = chunks["index"] as PackedInt32Array
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_RELATIVE
	var shapes: Array = []
	for nm: String in meta["shapes"]:
		mesh.add_blend_shape(nm)
		var sa: Array = []
		sa.resize(Mesh.ARRAY_MAX)
		# Godot (BLEND_SHAPE_MODE_RELATIVE): POSIÇÕES em delta (base + peso * delta); NORMAIS absolutas
		# (unitárias — o formato comprimido de normal só aceita vetores unitários; conferido nas capturas)
		var pv: PackedVector3Array = _v3(chunks["shape:%s:pos" % nm])
		var pn: PackedVector3Array = _v3(chunks["shape:%s:nrm" % nm])
		var bv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i: int in pv.size():
			pv[i] -= bv[i]
		sa[Mesh.ARRAY_VERTEX] = pv
		sa[Mesh.ARRAY_NORMAL] = pn
		if chunks.has("tangent"):
			sa[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
		shapes.append(sa)
	var flags: int = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT
	if chunks.has("custom1"):
		flags |= Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes, {}, flags)
	mesh.resource_name = "player_body_lod%d" % lod
	var rig: Dictionary = {}
	for k: String in ["bones", "parents", "joints_young", "joints_adult", "head_top_young", "head_top_adult",
			"skull_young", "skull_adult", "height_young", "height_adult", "eye_y", "texture_size", "head_scale_adult", "head_scale_pivot_dy", "triangles",
			"vertex_count", "shapes"]:
		if meta.has(k):
			rig[k] = meta[k]
	mesh.set_meta("rig", rig)
	var err: int = ResourceSaver.save(mesh, DST % lod, ResourceSaver.FLAG_COMPRESS)
	print("body_lod%d: %d vértices, %d triângulos, %d blend shapes -> %s (%s)" % [lod, int(meta["vertex_count"]),
		int(meta["triangles"]), shapes.size(), DST % lod, error_string(err)])
	return err == OK


func _v3(a: PackedFloat32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(a.size() / 3)
	for i: int in out.size():
		out[i] = Vector3(a[i * 3], a[i * 3 + 1], a[i * 3 + 2])
	return out


func _v2(a: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(a.size() / 2)
	for i: int in out.size():
		out[i] = Vector2(a[i * 2], a[i * 2 + 1])
	return out


func _col(a: PackedFloat32Array) -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(a.size() / 4)
	for i: int in out.size():
		out[i] = Color(a[i * 4], a[i * 4 + 1], a[i * 4 + 2], a[i * 4 + 3])
	return out
