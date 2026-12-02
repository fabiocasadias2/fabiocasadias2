class_name JsonUtil
extends RefCounted
## Utilidades de JSON: leitura/escrita segura (escrita atômica), cópia profunda, acesso por caminho.
## Erros recuperáveis viram push_warning (nunca derrubam o jogo).


## Lê e faz parse de um arquivo JSON. Retorna `fallback` se não existir ou for inválido.
static func load_file(path: String, fallback: Variant = null) -> Variant:
	if not FileAccess.file_exists(path):
		return fallback
	var text: String = FileAccess.get_file_as_string(path)
	if text.is_empty():
		return fallback
	return parse(text, fallback, path)


## Faz parse de texto JSON. `context` só aparece na mensagem de aviso.
static func parse(text: String, fallback: Variant = null, context: String = "") -> Variant:
	var json := JSON.new()
	var err: Error = json.parse(text)
	if err != OK:
		push_warning("JSON inválido %s (linha %d): %s" % [context, json.get_error_line(), json.get_error_message()])
		return fallback
	return json.data


## Grava JSON de forma atômica (arquivo .tmp + rename). Cria a pasta se preciso.
static func save_file(path: String, data: Variant, pretty: bool = true) -> bool:
	var dir_path: String = path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir_path):
		var mk: Error = DirAccess.make_dir_recursive_absolute(dir_path)
		if mk != OK:
			push_warning("JsonUtil: não foi possível criar %s" % dir_path)
			return false
	var tmp_path: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_warning("JsonUtil: não foi possível abrir %s (%d)" % [tmp_path, FileAccess.get_open_error()])
		return false
	f.store_string(JSON.stringify(to_json_safe(data), "\t" if pretty else "", false))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	var err: Error = DirAccess.rename_absolute(tmp_path, path)
	if err != OK:
		push_warning("JsonUtil: falha ao renomear %s -> %s" % [tmp_path, path])
		return false
	return true


## Converte tipos Godot comuns (Vector2/3, Color) em formas JSON (arrays/hex). Recursivo.
static func to_json_safe(v: Variant) -> Variant:
	match typeof(v):
		TYPE_DICTIONARY:
			var d: Dictionary = {}
			for k: Variant in (v as Dictionary).keys():
				d[str(k)] = to_json_safe(v[k])
			return d
		TYPE_ARRAY, TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY:
			var a: Array = []
			for item: Variant in v:
				a.append(to_json_safe(item))
			return a
		TYPE_VECTOR2, TYPE_VECTOR2I:
			return [v.x, v.y]
		TYPE_VECTOR3, TYPE_VECTOR3I:
			return [v.x, v.y, v.z]
		TYPE_COLOR:
			return "#" + (v as Color).to_html(false)
		TYPE_STRING_NAME, TYPE_NODE_PATH:
			return str(v)
		TYPE_OBJECT:
			return null
	return v


## Cópia profunda de Dictionary/Array.
static func deep_copy(v: Variant) -> Variant:
	if v is Dictionary:
		return (v as Dictionary).duplicate(true)
	if v is Array:
		return (v as Array).duplicate(true)
	return v


## Lê um valor aninhado por caminho "a/b/0/c". Retorna `fallback` se faltar algo.
static func get_at(data: Variant, path: String, fallback: Variant = null) -> Variant:
	var cur: Variant = data
	for part: String in path.split("/", false):
		if cur is Dictionary:
			if not (cur as Dictionary).has(part):
				return fallback
			cur = cur[part]
		elif cur is Array and part.is_valid_int():
			var idx: int = part.to_int()
			if idx < 0 or idx >= (cur as Array).size():
				return fallback
			cur = cur[idx]
		else:
			return fallback
	return cur


## JSON devolve números como float; converte floats inteiros de volta para int (recursivo).
static func normalize_numbers(v: Variant) -> Variant:
	if v is Dictionary:
		var d: Dictionary = v
		for k: Variant in d.keys():
			d[k] = normalize_numbers(d[k])
		return d
	if v is Array:
		var a: Array = v
		for i: int in a.size():
			a[i] = normalize_numbers(a[i])
		return a
	if typeof(v) == TYPE_FLOAT and is_equal_approx(v, roundf(v)) and absf(v) < 9.0e15:
		return int(v)
	return v


## Cor a partir de "#rrggbb" (ou nome) com fallback.
static func color(v: Variant, fallback: Color = Color.WHITE) -> Color:
	if v is Color:
		return v
	if v is String and Color.html_is_valid(v):
		return Color.html(v)
	return fallback
