extends Node

func _ready() -> void:
	await get_tree().process_frame
	var w: Dictionary = CompetitionRunner.create_world("copa", 2026)
	var eng_before: Array = w.league_teams.ENG_1.duplicate()
	CompetitionRunner.simulate_weeks(w, 52)
	var H: Dictionary = w.history
	print("ENG_2 hist: ", H.ENG_2[-1].promoted, " ENG_1 releg: ", H.ENG_1[-1].relegated)
	var added: Array = []
	for t in w.league_teams.ENG_1:
		if not t in eng_before: added.append(t)
	print("ENG_1 novos: ", added, " size ", w.league_teams.ENG_1.size(), " ENG_2 size ", w.league_teams.ENG_2.size())
	for k in ["MEX_1", "COL_1", "ARG_1", "USA_1", "BEL_1"]:
		var e: Dictionary = H[k][-1]
		print(k, " titles=", e.titles, " champ=", CompetitionRunner.team_name(e.champion), " top=", CompetitionRunner.team_name(e.final_order[0]))
	var wc: Dictionary = H.WC[-1]
	print("WC ", wc.year, " campeão ", wc.champion, " vice ", wc.runner_up, " ordem ", wc.final_order.slice(0, 8))
	var c: Dictionary = w.comps.get(CompetitionRunner.edition_id(w, "WC"), {})
	print("WC teams ", c.teams.size(), ": ", c.teams)
	for g in 8:
		var rows: Array = CompetitionRunner.standings(w, "WC", g, 0)
		var s: String = ""
		for r in rows: s += "%s %d | " % [r.team_id, r.points]
		print("  G", g, ": ", s)
	var ko: Dictionary = c.stages[1]
	for lg in ko.log:
		var s2: String = ""
		for t in lg.ties: s2 += "%s-%s(%s) " % [t.a, t.b, t.w]
		print("  ", lg.slots, ": ", s2)
	print("3º: ", ko.get("third_place"))
	# validações de tabela
	for inst in w.comps:
		var cc: Dictionary = w.comps[inst]
		for st in cc.stages:
			for g in st.groups:
				var pts: int = 0; var gp: int = 0; var gc: int = 0; var pl: int = 0; var dr: int = 0
				for t in g.table:
					var r: Array = g.table[t]
					pts += r[6]; gp += r[4]; gc += r[5]; pl += r[0]; dr += r[2]
				if gp != gc: print("ERRO GP!=GC ", inst)
		var unpl: int = 0
		for fx in cc.fixtures:
			if fx.hg < 0: unpl += 1
		if cc.status == "finished" and unpl > 0: print("ERRO jogos pendentes em finalizada ", inst)
	var std: Array = CompetitionRunner.standings(w, "BRA_1")
	for r in std.slice(0, 20): print("  %2d %-32s %2d J %2d V %2d E %2d D %3d:%3d %3d" % [r.pos, r.team_name, r.played, r.wins, r.draws, r.losses, r.gf, r.ga, r.points])
	print(CompetitionRunner.top_scorers(w, "BRA_1", 5))
	print("ativos: ", w.comps.keys())
	print("próximo RNC: ", CompetitionRunner.next_fixture(w, "BRA_RNC"))
	print("próximo BRA: ", CompetitionRunner.next_fixture(w, "BRA"))
	var cwc: Dictionary = H.CWC[-1]
	print("CWC ", cwc.champion, " ", cwc.final_order)
	print("Libertadores: ", H.CONT_SA1[-1].champion, " ", H.CONT_SA1[-1].final_order.slice(0,4))
	print("UCL 26/27 em andamento: ", CompetitionRunner.competition_info(w, "CONT_EU1"))
	get_tree().quit()
