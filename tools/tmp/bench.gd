extends Node

func _ready() -> void:
	await get_tree().process_frame
	var t0: int = Time.get_ticks_msec()
	var n: int = 0
	for t: Dictionary in GameData.all_teams():
		n += SquadGenerator.generate_squad(t, 2027, "x").size()
	print("gerar %d jogadores: %d ms" % [n, Time.get_ticks_msec() - t0])
	var w: Dictionary = {"seed": "x", "base_year": 2026, "abs_week": 60, "teams": {}, "players": {}, "managers": {}, "nations": {}, "injured": {}, "suspended": {}}
	for tid: String in ["BRA_RNC", "BRA_AVP"]:
		CompetitionRunner._add_team(w, GameData.get_team(tid), 2027)
	var h: Dictionary = CompetitionRunner.team_context(w, "BRA_RNC")
	var a: Dictionary = CompetitionRunner.team_context(w, "BRA_AVP")
	t0 = Time.get_ticks_msec()
	for i: int in 500:
		CompetitionRunner.refresh_lineup(w, "BRA_RNC")
	print("refresh_lineup: %.3f ms" % ((Time.get_ticks_msec() - t0) / 500.0))
	t0 = Time.get_ticks_msec()
	for i: int in 500:
		h = CompetitionRunner.team_context(w, "BRA_RNC")
	print("team_context: %.3f ms" % ((Time.get_ticks_msec() - t0) / 500.0))
	var rng := RandomNumberGenerator.new()
	t0 = Time.get_ticks_msec()
	var hw: int = 0; var dr: int = 0; var gl: int = 0
	for i: int in 2000:
		var r: Dictionary = MatchSimulator.simulate(h, a, rng, {"events": "key"})
		gl += r.home_goals + r.away_goals
	print("simulate key: %.3f ms  gols/j %.2f" % [(Time.get_ticks_msec() - t0) / 2000.0, gl / 2000.0])
	t0 = Time.get_ticks_msec()
	for i: int in 500:
		MatchSimulator.simulate(h, a, rng, {})
	print("simulate all: %.3f ms" % ((Time.get_ticks_msec() - t0) / 500.0))
	t0 = Time.get_ticks_msec()
	for i: int in 20000:
		Traits.modifier(h.players[3], "shot_accuracy")
	print("Traits.modifier: %.4f ms" % ((Time.get_ticks_msec() - t0) / 20000.0))
	get_tree().quit()
