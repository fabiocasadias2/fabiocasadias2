extends Node

func _ready() -> void:
	await get_tree().process_frame
	var w: Dictionary = CompetitionRunner.create_world("teste", 2027)
	var t0: int = Time.get_ticks_msec()
	CompetitionRunner.simulate_weeks(w, 20)
	print("20 semanas: ", Time.get_ticks_msec() - t0, " ms")
	t0 = Time.get_ticks_msec()
	CompetitionRunner.yearly_update(w)
	print("yearly_update: ", Time.get_ticks_msec() - t0, " ms")
	t0 = Time.get_ticks_msec()
	for tid: Variant in w.teams:
		CompetitionRunner.refresh_lineup(w, tid)
	print("refresh all: ", Time.get_ticks_msec() - t0, " ms")
	t0 = Time.get_ticks_msec()
	var idx: Dictionary = CompetitionRunner._players_by_nationality(w)
	print("by_nat: ", Time.get_ticks_msec() - t0, " ms")
	t0 = Time.get_ticks_msec()
	var b: PackedByteArray = var_to_bytes(w)
	var c: PackedByteArray = b.compress(FileAccess.COMPRESSION_ZSTD)
	print("var_to_bytes %.1f MB, zstd %.1f MB, %d ms" % [b.size() / 1048576.0, c.size() / 1048576.0, Time.get_ticks_msec() - t0])
	t0 = Time.get_ticks_msec()
	var w2: Variant = bytes_to_var(c.decompress(b.size(), FileAccess.COMPRESSION_ZSTD))
	print("load %d ms ok=%s" % [Time.get_ticks_msec() - t0, str(w2 is Dictionary)])
	get_tree().quit()
