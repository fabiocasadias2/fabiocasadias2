extends Node

func _ready() -> void:
	await get_tree().process_frame
	var t: Object = load("res://tests/test_data.gd").new()
	var f: Array = await t.call("run", self)
	print("FALHAS: ", f)
	get_tree().quit()
