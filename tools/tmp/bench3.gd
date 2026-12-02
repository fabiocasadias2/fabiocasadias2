extends Node

func _ready() -> void:
	await get_tree().process_frame
	var t0: int = Time.get_ticks_msec()
	var w: Dictionary = CompetitionRunner.create_world("teste", 2027)
	print("create_world ", Time.get_ticks_msec() - t0, " ms players=", w.players.size(), " comps=", w.comps.size())
	t0 = Time.get_ticks_msec()
	var n: int = CompetitionRunner.simulate_weeks(w, 52)
	print("1 ano: ", n, " jogos em ", Time.get_ticks_msec() - t0, " ms")
	var gl: int = 0; var hw: int = 0; var dr: int = 0; var m: int = 0
	for h: Variant in w.history:
		for e: Dictionary in w.history[h]:
			pass
	for inst: Variant in w.comps:
		var c: Dictionary = w.comps[inst]
		if c.kind != "league": continue
		for fx: Dictionary in c.fixtures:
			if fx.hg < 0 or fx.n: continue
			m += 1; gl += fx.hg + fx.ag
			if fx.hg > fx.ag: hw += 1
			elif fx.hg == fx.ag: dr += 1
	print("ligas: jogos %d gols/j %.2f mandante %.1f%% empate %.1f%%" % [m, float(gl)/m, 100.0*hw/m, 100.0*dr/m])
	for h: Variant in w.history:
		var e: Dictionary = w.history[h][-1]
		print("%-12s %-10s campeão %-34s vice %-30s %s" % [h, e.season, CompetitionRunner.team_name(e.champion), CompetitionRunner.team_name(e.runner_up), e.top_scorer.get("name", "") + " " + str(e.top_scorer.get("goals", ""))])
	print(w.news.slice(0, 12))
	var s: String = JSON.stringify(w)
	print("save JSON: %.1f MB" % (s.length() / 1048576.0))
	print("mem static: %.1f MB" % (OS.get_static_memory_usage() / 1048576.0))
	get_tree().quit()
