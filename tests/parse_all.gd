extends SceneTree
## Carrega TODOS os .gd e .tscn/.tres do projeto e reporta falhas de parse/carregamento.
## Uso: /opt/godot47 --headless --path . -s res://tests/parse_all.gd
## Saída final: "PARSE_RESULT: OK (<n> arquivos)" ou "PARSE_RESULT: FAIL ..." (código 1).

const SKIP_DIRS: Array[String] = [".godot", ".git", "builds", "android", ".import"]
const EXTENSIONS: Array[String] = ["gd", "tscn", "tres"]


func _initialize() -> void:
	var files: Array[String] = []
	_collect("res://", files)
	files.sort()
	var failures: Array[String] = []
	for path: String in files:
		var ext: String = path.get_extension()
		var res: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REUSE)
		if res == null:
			failures.append(path + " (não carregou)")
			continue
		if ext == "gd":
			var script: Script = res as Script
			if script == null or not script.can_instantiate():
				failures.append(path + " (script inválido)")
	if failures.is_empty():
		print("PARSE_RESULT: OK (%d arquivos)" % files.size())
		quit(0)
	else:
		for f: String in failures:
			printerr("PARSE_FAIL: ", f)
		print("PARSE_RESULT: FAIL (%d de %d)" % [failures.size(), files.size()])
		quit(1)


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.include_hidden = false
	for sub: String in dir.get_directories():
		if sub in SKIP_DIRS or sub.begins_with("."):
			continue
		_collect(dir_path.path_join(sub), out)
	for f: String in dir.get_files():
		if f.get_extension() in EXTENSIONS:
			out.append(dir_path.path_join(f))
