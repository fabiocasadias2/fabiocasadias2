extends RefCounted
## Medição (Etapa 9A): tempo de uma semana e de uma temporada da Carreira de Técnico no world COMPLETO.
## Rodar: /opt/godot47 --headless --path . res://tests/dev/run_one_test.tscn -- --test=res://tests/dev/bench_manager.gd
## Não é rodado pelo smoke test (fica em tests/dev).

func run(_h: Node) -> Array[String]:
	SaveSystem.autosave_enabled = false
	SaveSystem.saves_dir = "user://test_tmp/bench_saves/"
	var t0: int = Time.get_ticks_msec()
	var c: Dictionary = ManagerCareer.create({"name": "Bench", "nationality": "BRA", "age": 45, "club_id": "BRA_PXE",
		"seed": "bench-9a", "start_year": 2027})
	var w: Dictionary = GameData.world
	print("criação do world completo: %d ms (%d times, %d jogadores)" % [Time.get_ticks_msec() - t0, (w["teams"] as Dictionary).size(),
		(w["players"] as Dictionary).size()])
	var times: Array[int] = []
	t0 = Time.get_ticks_msec()
	for i: int in 52:
		var tw: int = Time.get_ticks_msec()
		ManagerCareer.auto_week(c, true)
		times.append(Time.get_ticks_msec() - tw)
	var total: int = Time.get_ticks_msec() - t0
	var sorted: Array[int] = times.duplicate()
	sorted.sort()
	print("temporada completa: %d ms | semana média %d ms, mediana %d ms, p90 %d ms, pior %d ms" % [total, total / 52,
		sorted[26], sorted[46], sorted[51]])
	var ts: int = Time.get_ticks_msec()
	ManagerCareer.save(3)
	print("save: %d ms" % (Time.get_ticks_msec() - ts))
	SaveSystem.delete_slot(3)
	print("mercado: %s" % str(AITransfers.stats(w)))
	return []
