extends Node
## Roda um único tests/test_*.gd (desenvolvimento): -- --test=res://tests/test_match.gd

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	SceneRouter.navigation_blocked = true
	SaveSystem.autosave_enabled = false
	var path: String = str(DevTools.args.get("test", "res://tests/test_match.gd"))
	var t: Object = load(path).new()
	var fails: Array = await t.call("run", self)
	print("RESULT: %d falhas" % fails.size())
	for f: Variant in fails:
		print("  FAIL: ", f)
	get_tree().quit()
