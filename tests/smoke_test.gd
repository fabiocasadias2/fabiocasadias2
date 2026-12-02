extends Node
## Smoke test: roda os testes unitários do Core e instancia CADA cena de res://scenes/ por alguns
## frames, com os autoloads ativos (é rodado como cena principal, não com -s).
## Uso: /opt/godot47 --headless --path . res://tests/smoke_test.tscn [-- --smoke-only=<prefixo> --smoke-frames=N]
## Saída final: "SMOKE_RESULT: OK" ou "SMOKE_RESULT: FAIL" (código de saída 1).
##
## - A navegação do SceneRouter fica BLOQUEADA (as cenas não trocam de cena sozinhas).
## - Payloads por cena: tests/smoke_payloads.json  {"res://scenes/x.tscn": {<payload como --shot-payload>}}
## - Cenas a pular: SKIP abaixo (use só com justificativa no HANDOFF).

const SCENES_DIR := "res://scenes"
const PAYLOADS_FILE := "res://tests/smoke_payloads.json"
const SKIP: Array[String] = []
const DEFAULT_FRAMES := 40
const MIN_SECONDS := 0.4

var _logger: Logger
var _failures: Array[String] = []


func _ready() -> void:
	_logger = load("res://tests/smoke_logger.gd").new()
	OS.add_logger(_logger)
	_run.call_deferred()


func _run() -> void:
	var args: Dictionary = DevTools.parse_user_args(OS.get_cmdline_user_args())
	var frames: int = int(args.get("smoke-frames", DEFAULT_FRAMES))
	var only: String = str(args.get("smoke-only", ""))
	# Isola o teste do estado real do jogador.
	SceneRouter.navigation_blocked = true
	SaveSystem.autosave_enabled = false
	SaveSystem.saves_dir = "user://test_tmp/smoke_saves/"
	Settings.config_path = "user://test_tmp/smoke_settings.cfg"

	print("== Testes unitários do Core ==")
	var before: Dictionary = _logger.snapshot()
	var tests: RefCounted = load("res://tests/test_core.gd").new()
	var unit_failures: Array[String] = await tests.call("run", self)
	for f: String in unit_failures:
		_failures.append("unit: " + f)
	_check_errors("testes unitários", before)
	# Testes de outros agentes: qualquer tests/test_*.gd com func run(host) -> Array[String]
	for extra: String in _extra_test_files():
		print("== %s ==" % extra)
		var b2: Dictionary = _logger.snapshot()
		var t: Object = load(extra).new()
		if t.has_method("run"):
			var fails: Array = await t.call("run", self)
			for f: Variant in fails:
				_failures.append("%s: %s" % [extra.get_file(), str(f)])
		_check_errors(extra.get_file(), b2)

	var payloads: Dictionary = {}
	var raw: Variant = JsonUtil.load_file(PAYLOADS_FILE, {})
	if raw is Dictionary:
		payloads = raw

	var scenes: Array[String] = []
	_collect(SCENES_DIR, scenes)
	scenes.sort()
	print("== Smoke de %d cenas ==" % scenes.size())
	for path: String in scenes:
		if path in SKIP or (only != "" and not path.begins_with(only)):
			continue
		await _smoke_scene(path, frames, payloads.get(path, {}))

	await _test_router_transition()

	OS.remove_logger(_logger)
	if _failures.is_empty():
		print("SMOKE_RESULT: OK")
		SceneRouter.quit_game(0)
	else:
		for f: String in _failures:
			printerr("SMOKE_FAIL: ", f)
		print("SMOKE_RESULT: FAIL (%d)" % _failures.size())
		SceneRouter.quit_game(1)


func _extra_test_files() -> Array[String]:
	var out: Array[String] = []
	var dir: DirAccess = DirAccess.open("res://tests")
	if dir == null:
		return out
	for f: String in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_core.gd":
			out.append("res://tests/" + f)
	out.sort()
	return out


func _collect(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_collect(dir_path.path_join(sub), out)
	for f: String in dir.get_files():
		if f.ends_with(".tscn"):
			out.append(dir_path.path_join(f))


func _check_errors(label: String, before: Dictionary) -> void:
	var now: Dictionary = _logger.snapshot()
	var delta: int = int(now["errors"]) - int(before["errors"])
	if delta > 0:
		var last: Array = now["last"]
		var msgs: Array = last.slice(maxi(last.size() - delta, 0))
		_failures.append("%s: %d erro(s): %s" % [label, delta, " | ".join(msgs)])


func _smoke_scene(path: String, frames: int, payload: Variant) -> void:
	var before: Dictionary = _logger.snapshot()
	GameState.reset()
	SceneRouter.payload = {}
	if payload is Dictionary and not (payload as Dictionary).is_empty():
		DevTools.apply_payload(JsonUtil.normalize_numbers(payload))
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		_failures.append("%s: não carregou" % path)
		return
	var inst: Node = packed.instantiate()
	if inst == null:
		_failures.append("%s: não instanciou" % path)
		return
	var t0: int = Time.get_ticks_msec()
	get_tree().root.add_child(inst)
	get_tree().current_scene = inst
	var n: int = 0
	while n < frames or Time.get_ticks_msec() - t0 < int(MIN_SECONDS * 1000.0):
		await get_tree().process_frame
		n += 1
	var cur: Node = get_tree().current_scene
	if is_instance_valid(inst):
		inst.queue_free()
	if cur != null and cur != inst and cur != self and is_instance_valid(cur):
		cur.queue_free()
	get_tree().current_scene = null
	await get_tree().process_frame
	await get_tree().process_frame
	InputHub.set_mouse_look(false)
	InputHub.release_all_virtual()
	InputHub.gameplay_enabled = true
	get_tree().paused = false
	var ms: int = Time.get_ticks_msec() - t0
	_check_errors(path, before)
	print("  %-60s %4d frames %5d ms" % [path, n, ms])


## Testa uma transição real do SceneRouter (carregamento em thread) sem destruir o runner.
func _test_router_transition() -> void:
	var before: Dictionary = _logger.snapshot()
	var target: String = GameState.MAIN_MENU
	if not SceneRouter.scene_exists(target):
		return
	var dummy := Node.new()
	dummy.name = "SmokeDummyScene"
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy
	SceneRouter.navigation_blocked = false
	var done: Array = []
	var cb: Callable = func(p: String) -> void: done.append(p)
	SceneRouter.scene_changed.connect(cb)
	SceneRouter.goto(target, {"teste": true})
	var t0: int = Time.get_ticks_msec()
	while done.is_empty() and Time.get_ticks_msec() - t0 < 8000:
		await get_tree().process_frame
	SceneRouter.scene_changed.disconnect(cb)
	SceneRouter.navigation_blocked = true
	if done.is_empty():
		_failures.append("SceneRouter: transição para %s não terminou" % target)
	elif SceneRouter.payload.get("teste") != true:
		_failures.append("SceneRouter: payload não repassado")
	var cur: Node = get_tree().current_scene
	if cur and cur != self:
		cur.queue_free()
	get_tree().current_scene = null
	await get_tree().process_frame
	_check_errors("SceneRouter transição", before)
	print("  SceneRouter.goto -> %s em %d ms" % [target, Time.get_ticks_msec() - t0])
