extends Node

func _ready() -> void:
	await get_tree().process_frame
	var w: Dictionary = CompetitionRunner.create_world("teste", 2027)
	for k in CompetitionRunner.T: CompetitionRunner.T[k] = 0
	for k in CompetitionRunner.TW: CompetitionRunner.TW[k] = 0
	var t0: int = Time.get_ticks_msec()
	CompetitionRunner.simulate_weeks(w, 52)
	print("52 semanas: ", Time.get_ticks_msec() - t0, " ms ", CompetitionRunner.T, CompetitionRunner.TW)
	get_tree().quit()
