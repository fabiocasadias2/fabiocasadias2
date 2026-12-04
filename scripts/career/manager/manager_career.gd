class_name ManagerCareer
extends RefCounted
## Carreira de Técnico (Etapa 9A) — FACHADA única para as telas (9B) e a integração 3D (9C). Núcleo de regras SEM UI.
## Estado da carreira em `GameState.career` (JSON puro, mode "career_manager", kind "manager"); TODO o resto (clubes,
## jogadores, escalação, tática ativa, finanças, livres, empréstimos) fica em `GameData.world` — fonte única.
##
## Laço semanal (finish_week): escalação válida → treino (TrainingPlan) → jogos do técnico (3D já registrados ou
## simulados aqui, com tática/moral/condição) → CompetitionRunner.advance_week (resto do mundo, virada anual) →
## pós-jogo (moral, condição, diretoria, XP) → finanças → elenco (crises) → base → mercado (empréstimos, IA, propostas)
## → diretoria (reuniões, temporada, demissão, renovação, empregos) → imprensa → notícias.
##
##   var c := ManagerCareer.create({"name": "Ana Souza", "nationality": "BRA", "club_id": "BRA_RNB", "seed": "x"})
##   ManagerCareer.set_tactics(c, {...}); ManagerCareer.auto_lineup(c)
##   for fx in ManagerCareer.week_fixtures(c): ManagerCareer.simulate_fixture(c, fx)   # ou prepare_match (3D)
##   ManagerCareer.finish_week(c)
## Ver docs/HANDOFF.md seção [9A] para a API completa, eventos e fórmulas.

const VERSION := 1
const KIND := "manager"
const START_WEEK := 2
const USER_MANAGER_ID := "MGR-USER"
const ROUTES: Dictionary = {
	"setup": "res://scenes/menus/manager_setup.tscn",
	"hub": "res://scenes/career/manager/manager_hub.tscn",
	"match": "res://scenes/match/match.tscn",
	# telas da Etapa 9B (scenes/career/manager/)
	"squad": "res://scenes/career/manager/manager_squad.tscn",
	"tactics": "res://scenes/career/manager/manager_tactics.tscn",
	"market": "res://scenes/career/manager/manager_market.tscn",
	"training": "res://scenes/career/manager/manager_training.tscn",
	"finance": "res://scenes/career/manager/manager_finance.tscn",
	"board": "res://scenes/career/manager/manager_board.tscn",
	"news": "res://scenes/career/manager/manager_news.tscn",
	"calendar": "res://scenes/career/manager/manager_calendar.tscn",
	"competitions": "res://scenes/career/manager/manager_competitions.tscn",
	"profile": "res://scenes/career/manager/manager_profile.tscn",
	"youth": "res://scenes/career/manager/manager_youth.tscn",
	"prematch": "res://scenes/career/manager/manager_prematch.tscn",
}


# ============================================================================================ acesso

static func world() -> Dictionary:
	return GameData.world


static func is_active(c: Dictionary) -> bool:
	return str(c.get("kind", "")) == KIND and GameData.has_world()


static func club_id(c: Dictionary) -> String:
	return str(c.get("club_id", ""))


static func employed(c: Dictionary) -> bool:
	return str(c.get("status", "")) == "employed" and club_id(c) != ""


static func club_name(c: Dictionary) -> String:
	return CompetitionRunner.team_name(club_id(c)) if club_id(c) != "" else "Sem clube"


static func manager_name(c: Dictionary) -> String:
	return str(c.get("manager", {}).get("name", "Técnico"))


static func refresh_summary(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var y: int = CompetitionRunner.current_year(w) if not w.is_empty() else int(c.get("start_year", 2027))
	c["summary"] = "%s — %s (%d) · Técnico" % [manager_name(c), club_name(c), y]


static func default_options() -> Dictionary:
	return {"half_minutes": 5.0, "difficulty": "semi", "autosave": true, "auto_press": false, "assistant_lineup": true}


## Clubes para a criação (escolha por prestígio): [{id, name, league, country, prestige, rating, budget}] ordenados.
static func clubs_for_setup(country_id: String = "", max_prestige: int = 5) -> Array:
	var out: Array = []
	for t: Dictionary in GameData.all_teams():
		if str(t.get("league_id", "")) == "":
			continue
		if country_id != "" and str(t.get("country_id", "")) != country_id:
			continue
		if int(t.get("prestige", 1)) > max_prestige:
			continue
		out.append({"id": t["id"], "name": t["name"], "league": str(GameData.get_league(str(t["league_id"])).get("name", "")),
			"country": t["country_id"], "prestige": int(t.get("prestige", 1)), "rating": int(t.get("rating", 60)),
			"budget": int(t.get("budget", 0))})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["prestige"]) > int(b["prestige"]) or (int(a["prestige"]) == int(b["prestige"]) and int(a["rating"]) > int(b["rating"])))
	return out


# ============================================================================================ criação

## Cria a carreira (gera o world). spec: {name, nationality, age, club_id, seed, start_year}. world_options = opções do
## create_world (ex.: {"leagues": ["BRA_1", "BRA_2"]} em testes).
static func create(spec: Dictionary, options: Dictionary = {}, world_options: Dictionary = {}) -> Dictionary:
	var seed: String = str(spec.get("seed", "mgr-%d" % Time.get_ticks_usec()))
	var wopts: Dictionary = world_options.duplicate()
	if not wopts.has("start_week"):
		wopts["start_week"] = START_WEEK
	var w: Dictionary = CompetitionRunner.create_world(seed, int(spec.get("start_year", 2027)), wopts)
	return start_with_world(spec, w, options)


## Segunda metade (a UI cria o world numa thread e chama esta função).
static func start_with_world(spec: Dictionary, w: Dictionary, options: Dictionary = {}) -> Dictionary:
	GameData.world = w
	GameData.world_changed.emit()
	migrate_world(w)
	var y: int = CompetitionRunner.current_year(w)
	var club: String = str(spec.get("club_id", ""))
	if not w["teams"].has(club):
		var list: Array = clubs_for_setup(str(spec.get("nationality", "BRA")), 2)
		club = str((list[list.size() - 1] as Dictionary)["id"]) if not list.is_empty() else str(w["teams"].keys()[0])
	var opts: Dictionary = default_options()
	opts.merge(options, true)
	var c: Dictionary = {
		"version": VERSION, "kind": KIND, "mode": "coach", "summary": "", "seed": str(w.get("seed", "")), "start_year": y,
		"start_abs": int(w["abs_week"]), "status": "unemployed", "club_id": "",
		"manager": {"name": str(spec.get("name", "Técnico")), "nationality": str(spec.get("nationality", "BRA")),
			"age": int(spec.get("age", 40)), "xp": 0, "level": 1, "skill_points": 1, "skills": {},
			"reputation": clampf(float(spec.get("reputation", 18.0 + 8.0 * float(int(GameData.get_team(club).get("prestige", 2)) - 1))), 5.0, 90.0),
			"history": [], "trophies": []},
		"contract": {}, "options": opts, "tactic_presets": {}, "week": {"abs": int(w["abs_week"]), "trained": false,
			"home_games": [], "start_event": 0},
		"season": {}, "processed_editions": {}, "job_offers": [], "vacancies": [], "log": [],
	}
	CareerEvents.ensure(c)
	take_job(c, club, true)
	GameState.mode = "career_manager"
	GameState.career = c
	return c


## Assume um clube (criação ou proposta aceita). Substitui o técnico da IA, prepara tática, escalação, finanças e metas.
static func take_job(c: Dictionary, tid: String, first: bool = false) -> Dictionary:
	var w: Dictionary = GameData.world
	if not w["teams"].has(tid):
		return {"ok": false, "reason": "Clube inválido"}
	if employed(c):
		_leave_club(c, "saída para outro clube")
	var y: int = CompetitionRunner.current_year(w)
	var t: Dictionary = w["teams"][tid]
	var old: Dictionary = w["managers"].get(str(t.get("manager_id", "")), {})
	if not old.is_empty() and str(old.get("id", "")) != USER_MANAGER_ID:
		old["team_id"] = ""
	var m: Dictionary = c["manager"]
	w["managers"][USER_MANAGER_ID] = {"id": USER_MANAGER_ID, "name": m["name"], "nationality": m["nationality"],
		"age": m["age"], "reputation": roundi(float(m["reputation"])), "style": "equilibrado", "style_name": "Equilibrado",
		"formation": str(old.get("formation", t.get("formation", "4-3-3"))), "team_id": tid, "is_user": true}
	t["manager_id"] = USER_MANAGER_ID
	CompetitionRunner.set_user(w, tid, "")
	w["user"]["manager"] = true
	c["club_id"] = tid
	c["status"] = "employed"
	var tac: Dictionary = TacticsData.for_ai_manager(old)
	if not str(tac["formation"]) in TacticsData.FORMATIONS:
		tac["formation"] = "4-3-3"
	t["tactics"] = tac
	t["formation"] = tac["formation"]
	t["familiarity"] = 70.0 if first else 45.0
	_apply_manager_bonus(c)
	SquadManager.auto_lineup(w, tid)
	tac["captain"] = SquadManager.suggest_captain(w, tid)
	ClubFinance.ensure(w, tid)
	var pr: int = int(GameData.get_team(tid).get("prestige", 2))
	c["contract"] = {"team_id": tid, "until": y + 2, "wage": Ratings.round_money(2500.0 * pow(2.0, float(pr))), "signed_year": y}
	c["board"] = {}
	Board.state(c)
	c["season"] = _empty_season(y)
	c["week"]["home_games"] = []
	var b: Dictionary = Board.state(c)
	var lid: String = str(t.get("league_id", ""))
	var inst: String = CompetitionRunner.edition_id(w, lid)
	var comp: Dictionary = CompetitionRunner.get_competition(w, inst)
	if not comp.is_empty() and str(comp.get("status", "")) == "running":
		b["season_inst"] = inst
		b["season_label"] = str(comp.get("season", y))
	Board.set_goals(w, c, tid)
	ClubFinance.new_season_budget(w, tid, float(b["confidence"]), str(b["season_label"]))
	(m["history"] as Array).append({"team_id": tid, "from": y, "from_week": int(w["abs_week"]), "to": 0, "games": 0,
		"wins": 0, "draws": 0, "losses": 0, "trophies": 0, "reason": ""})
	CareerEvents.record(c, "manager_hired", {"manager": m["name"], "team": tid, "user": true}, [tid])
	c["job_offers"] = []
	refresh_summary(c)
	return {"ok": true, "reason": ""}


## Aceita uma proposta de emprego da lista `career.job_offers`.
static func accept_job(c: Dictionary, tid: String) -> Dictionary:
	for o: Variant in c.get("job_offers", []):
		if str((o as Dictionary)["team"]) == tid:
			var r: Dictionary = take_job(c, tid)
			if bool(r["ok"]):
				c["contract"]["wage"] = int((o as Dictionary).get("wage", c["contract"]["wage"]))
				c["contract"]["until"] = int((o as Dictionary).get("until", c["contract"]["until"]))
			return r
	return {"ok": false, "reason": "Proposta não encontrada"}


## Pede demissão.
static func resign(c: Dictionary) -> void:
	if employed(c):
		_leave_club(c, "pediu demissão")
		ManagerProgression.change_reputation(c, -2.0)


static func _leave_club(c: Dictionary, reason: String) -> void:
	var w: Dictionary = GameData.world
	var tid: String = club_id(c)
	if w["teams"].has(tid):
		var t: Dictionary = w["teams"][tid]
		var rng: RandomNumberGenerator = RngUtil.make("%s|succ|%s|%d" % [w["seed"], tid, int(w["abs_week"])])
		var mgr: Dictionary = SquadGenerator.generate_manager(rng, "MGR-%s-%d" % [tid, int(w["abs_week"])],
			str(GameData.get_team(tid).get("country_id", "BRA")), int(GameData.get_team(tid).get("prestige", 2)))
		mgr["team_id"] = tid
		w["managers"][mgr["id"]] = mgr
		t["manager_id"] = mgr["id"]
		t["formation"] = mgr["formation"]
		t.erase("tactics")
		t["manual"] = false
		t["dirty"] = true
		t["manager_bonus"] = 0.0
		t["card_factor"] = 1.0
	if w["managers"].has(USER_MANAGER_ID):
		w["managers"][USER_MANAGER_ID]["team_id"] = ""
	w["user"] = {"team_id": "", "player_id": "", "manager": true}
	var hist: Array = c["manager"]["history"]
	if not hist.is_empty():
		var h: Dictionary = hist[hist.size() - 1]
		h["to"] = CompetitionRunner.current_year(w)
		h["reason"] = reason
	TransferMarket.expire_deals(w, c)
	for d: Variant in TransferMarket.market(c)["deals"]:
		if str((d as Dictionary)["status"]) in ["aberta", "contraproposta"]:
			(d as Dictionary)["status"] = "cancelada"
	c["status"] = "unemployed"
	c["club_id"] = ""
	c["contract"] = {}
	refresh_summary(c)


static func _empty_season(year: int) -> Dictionary:
	return {"year": year, "games": 0, "wins": 0, "draws": 0, "losses": 0, "gf": 0, "ga": 0, "best_ko": 0, "trophies": 0,
		"recent": [], "comps": {}, "bad_run_week": -99}


## Bônus das especialidades que valem dentro da simulação ficam no time (o simulador lê do world).
static func _apply_manager_bonus(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var t: Dictionary = w["teams"].get(club_id(c), {})
	if t.is_empty():
		return
	t["manager_bonus"] = 0.6 * float(ManagerProgression.skill_level(c, "estrategista"))
	t["card_factor"] = 1.0 - 0.08 * float(ManagerProgression.skill_level(c, "disciplinador"))


static func learn_skill(c: Dictionary, id: String) -> Dictionary:
	var r: Dictionary = ManagerProgression.learn(c, id)
	if bool(r["ok"]):
		_apply_manager_bonus(c)
	return r


# ============================================================================================ tática / elenco

static func tactics(c: Dictionary) -> Dictionary:
	return GameData.world["teams"].get(club_id(c), {}).get("tactics", {})


## Grava a tática ativa (sanitizada). Mudar de formação derruba a familiaridade (−40 %).
static func set_tactics(c: Dictionary, t: Dictionary) -> Dictionary:
	if not employed(c):
		return {"ok": false, "reason": "Sem clube"}
	var w: Dictionary = GameData.world
	var team: Dictionary = w["teams"][club_id(c)]
	var nt: Dictionary = TacticsData.sanitize(t)
	var old: Dictionary = team.get("tactics", {})
	if str(old.get("formation", "")) != str(nt["formation"]):
		team["familiarity"] = float(team.get("familiarity", 60.0)) * 0.6
		team["formation"] = nt["formation"]
	team["tactics"] = nt
	return {"ok": true, "reason": ""}


static func save_preset(c: Dictionary, name: String) -> void:
	(c["tactic_presets"] as Dictionary)[name] = tactics(c).duplicate(true)


static func load_preset(c: Dictionary, name: String) -> Dictionary:
	var p: Dictionary = (c.get("tactic_presets", {}) as Dictionary).get(name, {})
	if p.is_empty():
		return {"ok": false, "reason": "Preset não encontrado"}
	return set_tactics(c, p)


static func set_lineup(c: Dictionary, xi: Array, bench: Array) -> Dictionary:
	return SquadManager.set_lineup(GameData.world, club_id(c), xi, bench)


static func auto_lineup(c: Dictionary) -> void:
	SquadManager.auto_lineup(GameData.world, club_id(c))


static func squad(c: Dictionary) -> Array:
	return SquadManager.squad_rows(GameData.world, club_id(c))


static func set_captain(c: Dictionary, pid: String) -> void:
	var t: Dictionary = tactics(c)
	t["captain"] = pid


# ============================================================================================ jogos da semana

## Jogos do clube nesta semana ainda não jogados (fixture_info + side).
static func week_fixtures(c: Dictionary) -> Array:
	var out: Array = []
	if not employed(c):
		return out
	var tid: String = club_id(c)
	for info: Variant in CompetitionRunner.fixtures_in_week(GameData.world):
		var d: Dictionary = info
		if bool(d["played"]) or (str(d["home"]) != tid and str(d["away"]) != tid):
			continue
		d["side"] = "home" if str(d["home"]) == tid else "away"
		out.append(d)
	return out


static func next_fixture(c: Dictionary) -> Dictionary:
	return CompetitionRunner.next_fixture(GameData.world, club_id(c)) if employed(c) else {}


## Contexto do adversário com a tática coerente do técnico da IA (estilo + força relativa).
static func _opp_context(w: Dictionary, opp: String, my_rating: float) -> Dictionary:
	var ctx: Dictionary = CompetitionRunner.team_context(w, opp)
	if not ctx.has("tactics"):
		var mgr: Dictionary = CompetitionRunner.manager_of(w, opp)
		ctx["tactics"] = TacticsData.for_ai_manager(mgr, float(ctx.get("rating", 60)) - my_rating)
		ctx["familiarity"] = 70.0
	return ctx


## Simula um jogo do técnico (tática, moral e condição contam) e aplica as consequências. Retorna o relatório.
static func simulate_fixture(c: Dictionary, fx: Dictionary) -> Dictionary:
	var w: Dictionary = GameData.world
	var tid: String = club_id(c)
	SquadManager.ensure_lineup(w, tid)
	var info: Dictionary = CompetitionRunner.fixture_info(w, str(fx["ref"]))
	if info.is_empty() or bool(info["played"]):
		return {}
	var mine: Dictionary = CompetitionRunner.team_context(w, tid)
	var home: bool = str(info["home"]) == tid
	var opp: String = str(info["away"]) if home else str(info["home"])
	var oc: Dictionary = _opp_context(w, opp, float(mine.get("rating", 60)))
	var opts: Dictionary = {"neutral": bool(info["neutral"]), "events": "all",
		"knockout": bool(info["decisive"]) and str(info["tie_rule"]) == "penalties",
		"agg_home_before": int(info["agg_before"][0]), "agg_away_before": int(info["agg_before"][1])}
	var rng: RandomNumberGenerator = RngUtil.make("%s|mgr|%s" % [w["seed"], str(fx["ref"])])
	var res: Dictionary = MatchSimulator.simulate(mine if home else oc, oc if home else mine, rng, opts)
	return apply_match_result(c, info, res)


## Monta o MatchConfig da partida 3D (9C). mode: "team" (técnico joga com o time) | "spectate" (assiste).
## Guarda o jogo em GameState.session["manager_fixture"]; na volta, chame `resolve_returned_match(c)`.
static func prepare_match(c: Dictionary, fx: Dictionary, mode: String = "spectate") -> Dictionary:
	var w: Dictionary = GameData.world
	var tid: String = club_id(c)
	SquadManager.ensure_lineup(w, tid)
	var info: Dictionary = CompetitionRunner.fixture_info(w, str(fx["ref"]))
	var home: bool = str(info["home"]) == tid
	var opp: String = str(info["away"]) if home else str(info["home"])
	var my_t: Dictionary = TacticsData.to_match(tactics(c))
	var oc: Dictionary = _opp_context(w, opp, float(w["teams"][tid].get("rating", 60)))
	var opp_t: Dictionary = TacticsData.to_match(oc["tactics"])
	var o: Dictionary = c.get("options", {})
	var cfg: Dictionary = CompetitionRunner.match_config(w, str(fx["ref"]), {
		"user_side": "home" if home else "away", "control_mode": mode, "user_player_id": "", "user_on_bench": false,
		"home_tactics": my_t if home else opp_t, "away_tactics": opp_t if home else my_t,
		"home_formation": str((my_t if home else opp_t)["formation"]), "away_formation": str((opp_t if home else my_t)["formation"]),
		"half_minutes": float(o.get("half_minutes", 5.0)), "difficulty": str(o.get("difficulty", "semi")),
		"manager_career": true})
	GameState.session["manager_fixture"] = info
	GameState.pending_match = cfg
	GameState.return_scene = str(ROUTES["hub"])
	return cfg


## Na volta da partida 3D: registra o resultado (abandonada → simulada). Retorna o relatório ou {}.
static func resolve_returned_match(c: Dictionary) -> Dictionary:
	var info: Dictionary = GameState.session.get("manager_fixture", {})
	if info.is_empty():
		return {}
	GameState.session.erase("manager_fixture")
	var r: Dictionary = GameState.last_match_result
	if r.is_empty() or bool(r.get("abandoned", false)):
		return simulate_fixture(c, info)
	return apply_match_result(c, info, r)


## Aplica o resultado de um jogo do técnico (3D ou simulado): registra no world e gera todas as consequências.
static func apply_match_result(c: Dictionary, info: Dictionary, res: Dictionary) -> Dictionary:
	var w: Dictionary = GameData.world
	var tid: String = club_id(c)
	var ref: String = str(info["ref"])
	if not CompetitionRunner.record_result(w, ref, res):
		return {}
	var fi: Dictionary = CompetitionRunner.fixture_info(w, ref)
	var home: bool = str(fi["home"]) == tid
	var gf: int = int(fi["home_goals"]) if home else int(fi["away_goals"])
	var ga: int = int(fi["away_goals"]) if home else int(fi["home_goals"])
	var outcome: String = "V" if gf > ga else ("D" if gf < ga else "E")
	var hp: int = int(fi["home_pens"])
	var ap: int = int(fi["away_pens"])
	if outcome == "E" and hp >= 0:
		var mp: int = hp if home else ap
		var op: int = ap if home else hp
		outcome = "V" if mp > op else "D"
	var opp: String = str(fi["away"]) if home else str(fi["home"])
	var rival: bool = opp in GameData.get_team(tid).get("rival_ids", [])
	var side: String = "home" if home else "away"
	# eliminado? (mata-mata decidido contra o técnico)
	var ko_out: bool = int(fi.get("ko_slots", 0)) > 0 and bool(fi["decisive"]) and outcome == "D"
	# fatos: resultado, gols, lesões e expulsões do time do técnico
	var scorers: Array = []
	var minutes: Dictionary = res.get("minutes", {}) if res.get("minutes", {}) is Dictionary else {}
	if minutes.is_empty() and res.get("player_stats", {}) is Dictionary:
		for pid0: Variant in res.get("player_stats", {}):
			minutes[str(pid0)] = int((res["player_stats"][pid0] as Dictionary).get("minutes", 0))
	var r2: Dictionary = res.duplicate()
	r2["minutes"] = minutes
	for e: Variant in res.get("events", []):
		var ed: Dictionary = e
		var et: String = str(ed.get("type", ""))
		var pid: String = str(ed.get("player_id", ""))
		var p: Dictionary = w["players"].get(pid, {})
		if et == "goal" or et == "penalty_scored":
			scorers.append([pid, str(p.get("display_name", "?")), str(ed.get("team", ""))])
		elif et == "own_goal":
			scorers.append([pid, "%s (contra)" % str(p.get("display_name", "?")), str(ed.get("team", ""))])
		elif (et == "injury" or et == "red") and str(ed.get("team", "")) == side and not p.is_empty():
			if et == "injury":
				CareerEvents.record(c, "injury", {"pid": pid, "name": p["display_name"], "team": tid,
					"weeks": maxi(int(p.get("injury_weeks", 1)), 1), "cause": "jogo"}, [tid], [pid])
			else:
				CareerEvents.record(c, "red_card", {"pid": pid, "name": p["display_name"], "team": tid}, [tid], [pid])
	var ev: Dictionary = CareerEvents.record(c, "match", {"ref": ref, "comp_name": str(fi["comp_name"]), "round": str(fi["round_name"]),
		"home": str(fi["home"]), "away": str(fi["away"]), "hg": int(fi["home_goals"]), "ag": int(fi["away_goals"]),
		"hp": hp, "ap": ap, "club": tid, "result": outcome, "rival": rival, "scorers": scorers, "kind": str(fi["kind"])},
		[str(fi["home"]), str(fi["away"])])
	SquadManager.after_match(w, c, tid, r2, outcome, rival)
	var my_r: float = float(w["teams"][tid].get("rating", 60))
	var diff: float = my_r - CompetitionRunner.rating_of(w, opp)
	Board.on_match(c, outcome, diff, home, bool(fi["neutral"]), rival, ko_out)
	ManagerProgression.on_result(c, outcome, 1.5 if rival or int(fi.get("ko_slots", 0)) > 0 else 1.0,
		int(GameData.get_team(tid).get("prestige", 2)), -diff)
	var s: Dictionary = c["season"]
	s["games"] = int(s["games"]) + 1
	s["gf"] = int(s["gf"]) + gf
	s["ga"] = int(s["ga"]) + ga
	match outcome:
		"V":
			s["wins"] = int(s["wins"]) + 1
		"E":
			s["draws"] = int(s["draws"]) + 1
		_:
			s["losses"] = int(s["losses"]) + 1
	var rec: Array = s["recent"]
	rec.append(outcome)
	while rec.size() > 6:
		rec.remove_at(0)
	if int(fi.get("ko_slots", 0)) > 0 and str(fi["kind"]) != "league":
		s["best_ko"] = int(fi["ko_slots"]) if int(s["best_ko"]) == 0 else mini(int(s["best_ko"]), int(fi["ko_slots"]))
	var hist: Array = c["manager"]["history"]
	if not hist.is_empty():
		var h: Dictionary = hist[hist.size() - 1]
		h["games"] = int(h["games"]) + 1
		var key: String = {"V": "wins", "E": "draws", "D": "losses"}[outcome]
		h[key] = int(h[key]) + 1
	if home:
		(c["week"]["home_games"] as Array).append({"ref": ref, "rival": rival, "ko_slots": int(fi.get("ko_slots", 0))})
	# sequência ruim: 4 derrotas nos últimos 5
	var losses: int = 0
	for o2: Variant in rec.slice(maxi(rec.size() - 5, 0)):
		if str(o2) == "D":
			losses += 1
	if losses >= 4 and int(w["abs_week"]) - int(s["bad_run_week"]) > 6:
		s["bad_run_week"] = int(w["abs_week"])
		CareerEvents.record(c, "bad_run", {"team": tid, "games": mini(rec.size(), 5), "losses": losses}, [tid])
		for p2: Dictionary in CompetitionRunner.team_squad(w, tid):
			p2["morale"] = clampi(int(p2.get("morale", 70)) - 2, 5, 100)
	return {"info": fi, "outcome": outcome, "gf": gf, "ga": ga, "event": ev, "result": res}


# ============================================================================================ treino / base / imprensa

static func set_training(c: Dictionary, focus: String, intensity: String) -> Dictionary:
	return TrainingPlan.set_plan(c, focus, intensity)


## Treina agora (uma vez por semana; finish_week treina sozinho se não foi feito).
static func train_now(c: Dictionary) -> Dictionary:
	if not employed(c) or bool(c["week"].get("trained", false)):
		return {}
	var w: Dictionary = GameData.world
	c["week"]["trained"] = true
	var rng: RandomNumberGenerator = RngUtil.make("%s|train|%d" % [w["seed"], int(w["abs_week"])])
	return TrainingPlan.apply_week(w, c, club_id(c), rng)


static func promote_youth(c: Dictionary, pid: String) -> Dictionary:
	return YouthAcademy.promote(GameData.world, c, club_id(c), pid)


static func sign_prospect(c: Dictionary, prospect_id: String) -> Dictionary:
	return YouthAcademy.sign_prospect(GameData.world, c, club_id(c), prospect_id)


static func press_answer(c: Dictionary, conf_id: String, q: int, a: int) -> Dictionary:
	return Press.answer(GameData.world, c, club_id(c), conf_id, q, a)


# ============================================================================================ mercado (atalhos)

static func make_offer(c: Dictionary, pid: String, fee: int, wage: int, years: int, kind: String = "compra",
		loan_weeks: int = TransferMarket.LOAN_WEEKS_DEFAULT, option_fee: int = 0) -> Dictionary:
	return TransferMarket.offer(GameData.world, c, pid, fee, wage, years, kind, loan_weeks, option_fee)


static func respond_offer(c: Dictionary, deal_id: String, action: String, fee: int = 0) -> Dictionary:
	return TransferMarket.respond(GameData.world, c, deal_id, action, fee)


static func renew_player(c: Dictionary, pid: String, wage: int, years: int) -> Dictionary:
	return TransferMarket.renew(GameData.world, c, pid, wage, years)


static func release_player(c: Dictionary, pid: String) -> Dictionary:
	return TransferMarket.release(GameData.world, c, pid)


## Aceita a oferta de renovação da diretoria.
static func accept_renewal(c: Dictionary) -> Dictionary:
	var b: Dictionary = Board.state(c)
	var off: Dictionary = b["contract_offer"]
	if off.is_empty():
		return {"ok": false, "reason": "Sem oferta"}
	c["contract"]["until"] = int(off["until"])
	c["contract"]["wage"] = int(off["wage"])
	b["contract_offer"] = {}
	CareerEvents.record(c, "manager_contract", {"team": club_id(c), "until": int(off["until"]), "wage": int(off["wage"])}, [club_id(c)])
	return {"ok": true, "reason": ""}


# ============================================================================================ semana

## Fecha a semana: treino (se faltou), jogos pendentes do técnico (simulados), mundo, e todos os sistemas.
## Retorna o resumo {week, results, events, news, sacked, transfers_ai, finance, training}.
static func finish_week(c: Dictionary) -> Dictionary:
	var w: Dictionary = GameData.world
	var out: Dictionary = {"week": int(w["abs_week"]), "date": CompetitionRunner.date_label(w), "results": [], "news": [],
		"sacked": false, "ai_market": {}, "finance": {}, "training": {}}
	var start_id: int = int(c["week"].get("start_event", 0))
	var tid: String = club_id(c)
	var was_employed: bool = employed(c)
	if was_employed:
		SquadManager.ensure_lineup(w, tid)
		if not bool(c["week"].get("trained", false)):
			out["training"] = train_now(c)
		for fx: Variant in week_fixtures(c):
			var rep: Dictionary = simulate_fixture(c, fx)
			if not rep.is_empty():
				(out["results"] as Array).append(rep["info"])
	var old_year: int = CompetitionRunner.current_year(w)
	var wk: int = CompetitionRunner.current_week(w)
	# contratos que vencem na virada (semana 26 → antes do yearly_update da semana 27)
	if was_employed and wk == SeasonCalendar.YEARLY_UPDATE_WEEK - 1:
		_expire_contracts(c)
	var adv: Dictionary = CompetitionRunner.advance_week(w, {"track_teams": [tid] if tid != "" else []})
	for line: Variant in adv.get("news", []):
		var txt: String = str((line as Dictionary).get("text", ""))
		if txt.contains("campeão") or txt.contains("aposentadoria"):
			CareerEvents.record(c, "world_news", {"text": txt})
	var rng: RandomNumberGenerator = RngUtil.make("%s|mweek|%d" % [w["seed"], int(w["abs_week"])])
	var new_year: bool = CompetitionRunner.current_year(w) != old_year
	if was_employed and employed(c):
		out["finance"] = ClubFinance.weekly_user(w, tid, c["week"]["home_games"], int(c["contract"].get("wage", 0)),
			float(Board.state(c)["fans"]))
		SquadManager.weekly(w, c, tid, rng)
		YouthAcademy.weekly(w, c, tid, rng)
		if new_year:
			YouthAcademy.new_year(w, c, tid)
	# mercado
	TransferMarket.process_loans(w, c)
	TransferMarket.expire_deals(w, c)
	out["ai_market"] = AITransfers.run_week(w, c)
	if not TransferMarket.in_window(w):
		AITransfers.cleanup_free_agents(w, c)
	if CompetitionRunner.current_week(w) == SeasonCalendar.YEARLY_UPDATE_WEEK + 1:
		for ot: Variant in w["teams"]:
			if str(ot) != tid:
				ClubFinance.ai_yearly(w, str(ot), RngUtil.make("%s|aifin|%s|%d" % [w["seed"], ot, old_year]))
	if employed(c):
		_emergency_squad(c)
	# clubes da IA abaixo do mínimo (fim de empréstimo, livre fora da janela): contratam livre/geram um jogador
	for ot2: Variant in w["teams"]:
		if str(ot2) != tid and not bool(SquadManager.squad_valid(w, str(ot2))["ok"]):
			_emergency_squad(c, str(ot2))
	# temporadas, troféus, diretoria
	_check_trophies(c)
	if employed(c):
		_check_season(c)
	if employed(c):
		Board.meeting(w, c, tid)
		if Board.should_sack(c):
			_sack(c, "ultimato não cumprido")
	if employed(c):
		Board.maybe_offer_renewal(w, c)
		var off: Dictionary = Board.state(c)["contract_offer"]
		if not off.is_empty() and int(off.get("expires", 0)) < int(w["abs_week"]):
			Board.state(c)["contract_offer"] = {}
		if int(c["contract"].get("until", 9999)) < CompetitionRunner.current_year(w):
			_leave_club(c, "fim de contrato")
			CareerEvents.record(c, "manager_sacked", {"manager": manager_name(c), "team": tid, "user": true, "reason": "fim de contrato"}, [tid])
	out["sacked"] = was_employed and not employed(c)
	if int(w["abs_week"]) % 4 == 0:
		Board.ai_manager_changes(w, c, rng)
		_league_leader_event(c)
	Board.job_offers(w, c, rng, not employed(c))
	# imprensa e notícias
	Press.expire(w, c)
	if employed(c):
		Press.build_conference(w, c, club_id(c), start_id)
		if bool(c.get("options", {}).get("auto_press", false)):
			Press.auto_answer(w, c, club_id(c))
	out["news"] = News.generate(c, club_id(c))
	out["events"] = CareerEvents.query(c, {"since_id": start_id}).size()
	c["week"] = {"abs": int(w["abs_week"]), "trained": false, "home_games": [], "start_event": CareerEvents.last_id(c)}
	refresh_summary(c)
	return out


## Semana completa no automático (treino + jogos simulados + avanço). Usado por "Simular semana" e pelos testes.
## `assistant` = decide pendências como um auxiliar: responde a coletiva no tom neutro, aceita renovação da diretoria,
## recusa propostas abaixo do pedido e aceita as boas, aceita a 1ª proposta de emprego quando desempregado.
static func auto_week(c: Dictionary, assistant: bool = true) -> Dictionary:
	var w: Dictionary = GameData.world
	if assistant:
		if employed(c):
			if bool(c.get("options", {}).get("assistant_lineup", true)):
				SquadManager.auto_lineup(w, club_id(c))
				var cap: Dictionary = w["players"].get(str(tactics(c).get("captain", "")), {})
				if cap.is_empty() or str(cap.get("team_id", "")) != club_id(c):
					set_captain(c, SquadManager.suggest_captain(w, club_id(c)))
			Press.auto_answer(w, c, club_id(c))
			if not (Board.state(c)["contract_offer"] as Dictionary).is_empty():
				accept_renewal(c)
			for d: Variant in TransferMarket.open_deals(c):
				var dd: Dictionary = d
				if str(dd["initiator"]) == "ai":
					var ask: int = TransferMarket.asking_price(w, str(dd["pid"]), c)
					var starter: bool = str(dd["pid"]) in w["teams"][club_id(c)].get("lineup", [])
					respond_offer(c, str(dd["id"]), "accept" if int(dd["fee"]) >= ask and not starter else "reject")
		elif not (c.get("job_offers", []) as Array).is_empty():
			accept_job(c, str((c["job_offers"][0] as Dictionary)["team"]))
	return finish_week(c)


# ============================================================================================ internos da semana

## Contratos do elenco do técnico que vencem: quem não renovou sai livre (a IA não renova por ele).
static func _expire_contracts(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var tid: String = club_id(c)
	var y: int = CompetitionRunner.current_year(w)
	for p: Dictionary in CompetitionRunner.team_squad(w, tid):
		if not (p.get("loan", {}) as Dictionary).is_empty():
			continue
		if int(p.get("contract_until", y + 1)) <= y:
			var t: Dictionary = w["teams"][tid]
			if (t["squad"] as Array).size() - 1 < SquadManager.MIN_SQUAD or \
					(str(p.get("position", "")) == "GOL" and SquadManager.gk_count(w, tid) <= SquadManager.MIN_GK):
				# elenco no limite: renovação automática por 1 ano com o salário atual (a diretoria não deixa o time sem gente)
				p["contract_until"] = y + 1
				CareerEvents.record(c, "contract_renewed", {"pid": p["id"], "name": p["display_name"], "team": tid,
					"wage": int(p.get("wage", 0)), "until": y + 1}, [tid], [p["id"]])
				continue
			TransferMarket.make_free_agent(w, str(p["id"]))
			CareerEvents.record(c, "contract_expired", {"pid": p["id"], "name": p["display_name"], "team": tid}, [tid], [p["id"]])


## Elenco abaixo do mínimo (vendas/contratos/aposentadorias/fim de empréstimo): promove da base (só o clube do
## técnico) e, se preciso, contrata livres baratos — fora da janela também, como no futebol real.
static func _emergency_squad(c: Dictionary, team_id: String = "") -> void:
	var w: Dictionary = GameData.world
	var tid: String = team_id if team_id != "" else club_id(c)
	var is_user: bool = tid == club_id(c)
	var t: Dictionary = w["teams"][tid]
	var guard: int = 0
	while guard < 10:
		guard += 1
		var v: Dictionary = SquadManager.squad_valid(w, tid)
		if bool(v["ok"]) or int(v["size"]) > SquadManager.MAX_SQUAD:
			return
		var need_gk: bool = int(v["gk"]) < SquadManager.MIN_GK
		var done: bool = false
		for pid: Variant in ((t["youth"] as Array).duplicate() if is_user else []):
			var p: Dictionary = w["players"].get(str(pid), {})
			if p.is_empty() or int(p.get("age", 15)) < 16:
				continue
			if need_gk and str(p.get("position", "")) != "GOL":
				continue
			done = bool(YouthAcademy.promote(w, c, tid, str(pid))["ok"])
			if done:
				break
		if done:
			continue
		var best: Dictionary = {}
		for pid2: Variant in w.get("free_agents", []):
			var q: Dictionary = w["players"].get(str(pid2), {})
			if q.is_empty() or (need_gk and str(q.get("position", "")) != "GOL"):
				continue
			if best.is_empty() or int(q.get("overall", 0)) > int(best.get("overall", 0)):
				best = q
		if best.is_empty():
			# nenhum livre: gera um jogador do mercado regional (fora do mundo modelado) — mesma regra do refill da IA
			var rng: RandomNumberGenerator = RngUtil.make("%s|emerg|%s|%d|%d" % [w["seed"], tid, int(w["abs_week"]), guard])
			var team: Dictionary = GameData.get_team(tid)
			best = SquadGenerator.generate_player(rng, {"id": "%s-E%d-%d" % [tid, int(w["abs_week"]), guard],
				"position": "GOL" if need_gk else "MC", "overall": roundi(float(t.get("rating", 60)) - 8.0), "age": 27,
				"nationality": str(team.get("country_id", "BRA")), "team_id": "", "year": CompetitionRunner.current_year(w)})
			best["team_id"] = ""
			w["players"][best["id"]] = best
			TransferMarket.make_free_agent(w, str(best["id"]))
		var deal: Dictionary = {"kind": "livre", "pid": str(best["id"]), "from": "", "to": tid, "fee": 0,
			"wage": mini(TransferMarket.reference_wage(w, best, tid), int(best.get("wage", 1000))), "years": 1}
		var f: Dictionary = ClubFinance.ensure(w, tid)
		f["wage_budget"] = maxi(int(f["wage_budget"]), ClubFinance.wage_bill(w, tid) + int(deal["wage"]))
		if not bool(TransferMarket.execute(w, c, deal)["ok"]):
			return


static func _sack(c: Dictionary, reason: String) -> void:
	var tid: String = club_id(c)
	CareerEvents.record(c, "manager_sacked", {"manager": manager_name(c), "team": tid, "user": true, "reason": reason}, [tid])
	ManagerProgression.change_reputation(c, -8.0)
	_leave_club(c, "demitido: " + reason)
	c["sacked_count"] = int(c.get("sacked_count", 0)) + 1


static func _league_leader_event(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var tid: String = club_id(c)
	if tid == "":
		return
	var lid: String = str(w["teams"][tid].get("league_id", ""))
	var inst: String = CompetitionRunner.edition_id(w, lid)
	var comp: Dictionary = CompetitionRunner.get_competition(w, inst)
	if comp.is_empty() or str(comp.get("status", "")) != "running":
		return
	var rows: Array = CompetitionRunner.standings(w, inst, 0)
	if rows.is_empty() or int((rows[0] as Dictionary).get("played", 0)) < 3:
		return
	var top: Dictionary = rows[0]
	CareerEvents.record(c, "league_leader", {"comp": str(comp["name"]), "team": str(top["team_id"]), "points": int(top["points"])},
		[str(top["team_id"])])


## Títulos: confere o histórico das competições disputadas (uma vez por edição).
static func _check_trophies(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var tid: String = club_id(c)
	if tid == "":
		return
	var s: Dictionary = c["season"]
	var comps: Dictionary = s["comps"]
	for inst: Variant in CompetitionRunner.competitions_for_team(w, tid):
		var comp: Dictionary = w["comps"][inst]
		comps[str(comp["def_id"])] = str(inst)
	var done: Dictionary = c["processed_editions"]
	for def_id: Variant in comps:
		var inst2: String = str(comps[def_id])
		if done.has(inst2):
			continue
		for h: Variant in CompetitionRunner.history(w, str(def_id)):
			var hd: Dictionary = h
			if str(hd["inst"]) != inst2:
				continue
			done[inst2] = true
			if str(hd["champion"]) == tid:
				s["trophies"] = int(s["trophies"]) + 1
				(c["manager"]["trophies"] as Array).append({"name": str(hd["name"]), "season": str(hd["season"]), "team": tid})
				var hist: Array = c["manager"]["history"]
				if not hist.is_empty():
					(hist[hist.size() - 1] as Dictionary)["trophies"] = int((hist[hist.size() - 1] as Dictionary)["trophies"]) + 1
				CareerEvents.record(c, "trophy", {"comp": str(hd["name"]), "season": str(hd["season"]), "team": tid, "def_id": str(def_id)}, [tid])
				ManagerProgression.add_xp(c, 400, "título")
				ManagerProgression.change_reputation(c, 5.0)
				var b: Dictionary = Board.state(c)
				b["confidence"] = clampf(float(b["confidence"]) + 8.0, 0.0, 100.0)
				b["fans"] = clampf(float(b["fans"]) + 10.0, 0.0, 100.0)


## Temporada da liga: liga a meta à edição em andamento e, quando ela termina, faz a avaliação da diretoria,
## premiação, novos orçamentos e novas metas.
static func _check_season(c: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var tid: String = club_id(c)
	var b: Dictionary = Board.state(c)
	var lid: String = str(w["teams"][tid].get("league_id", ""))
	var inst: String = str(b["season_inst"])
	if inst == "":
		var cur: String = CompetitionRunner.edition_id(w, lid)
		var comp: Dictionary = CompetitionRunner.get_competition(w, cur)
		if not comp.is_empty() and str(comp.get("status", "")) == "running" and not cur in b["evaluated"]:
			b["season_inst"] = cur
			b["season_label"] = str(comp.get("season", ""))
		return
	var def_id: String = inst.split("@")[0]
	var entry: Dictionary = {}
	for h: Variant in CompetitionRunner.history(w, def_id):
		if str((h as Dictionary)["inst"]) == inst:
			entry = h
	if entry.is_empty():
		return
	var order: Array = entry.get("final_order", [])
	var pos: int = order.find(tid) + 1
	var promoted: bool = tid in entry.get("promoted", [])
	var relegated: bool = tid in entry.get("relegated", [])
	var s: Dictionary = c["season"]
	var y: int = CompetitionRunner.current_year(w)
	var review: Dictionary = Board.season_review(w, c, tid, pos, order.size(), promoted, relegated, int(s["best_ko"]),
		YouthAcademy.promoted_in(c, y) + YouthAcademy.promoted_in(c, y - 1), int(s["trophies"]))
	ClubFinance.season_prize(w, tid, maxi(pos, 1), order.size(), int(s["trophies"]), tid)
	if promoted:
		CareerEvents.record(c, "promoted", {"team": tid, "league": lid}, [tid])
		ManagerProgression.change_reputation(c, 4.0)
	if relegated:
		CareerEvents.record(c, "relegated", {"team": tid, "league": lid}, [tid])
		ManagerProgression.change_reputation(c, -5.0)
	var ok_goals: int = 0
	for g: Variant in review["goals"]:
		if bool((g as Dictionary)["ok"]):
			ok_goals += 1
	ManagerProgression.add_xp(c, 200 * ok_goals, "metas")
	ManagerProgression.change_reputation(c, float(review["score"]) * 0.8)
	var arch: Dictionary = s.duplicate(true)
	arch["team"] = tid
	arch["league_pos"] = pos
	arch["season_label"] = str(b["season_label"])
	arch["goals"] = review["goals"]
	var seasons: Array = c.get("seasons", [])
	seasons.append(arch)
	c["seasons"] = seasons
	(b["evaluated"] as Array).append(inst)
	b["evaluated"] = (b["evaluated"] as Array).slice(maxi((b["evaluated"] as Array).size() - 6, 0))
	if bool(review["sacked"]):
		_sack(c, "metas da temporada não cumpridas")
		return
	c["season"] = _empty_season(y)
	b["season_inst"] = ""
	b["season_label"] = ""
	Board.set_goals(w, c, tid)
	var budget: Dictionary = ClubFinance.new_season_budget(w, tid, float(b["confidence"]), "")
	CareerEvents.record(c, "budget", {"team": tid, "transfer_budget": budget["transfer_budget"], "wage_budget": budget["wage_budget"]}, [tid])


# ============================================================================================ consultas para a UI

## Pendências que pedem decisão do técnico (caixa de entrada): propostas recebidas, contrapropostas, renovação,
## empregos, coletivas, pedidos de saída, contratos vencendo, metas.
static func inbox(c: Dictionary) -> Array:
	var w: Dictionary = GameData.world
	var out: Array = []
	for d: Variant in TransferMarket.open_deals(c):
		var dd: Dictionary = d
		var p: Dictionary = w["players"].get(str(dd["pid"]), {})
		if str(dd["initiator"]) == "ai":
			out.append({"kind": "proposta", "ref": dd["id"], "title": "Proposta do %s" % CompetitionRunner.team_name(str(dd["to"])),
				"text": "%s por %s" % [p.get("display_name", "?"), Ratings.format_money(int(dd["fee"]))], "actions": ["accept", "reject", "counter"]})
		elif str(dd["status"]) == "contraproposta":
			out.append({"kind": "contraproposta", "ref": dd["id"], "title": "Contraproposta por %s" % p.get("display_name", "?"),
				"text": str(dd["note"]), "actions": ["accept_counter", "improve", "cancel"]})
	var off: Dictionary = Board.state(c)["contract_offer"]
	if not off.is_empty():
		out.append({"kind": "renovacao", "ref": "", "title": "Diretoria oferece renovação",
			"text": "Até %d, %s por semana" % [int(off["until"]), Ratings.format_money(int(off["wage"]))], "actions": ["accept_renewal"]})
	for o: Variant in c.get("job_offers", []):
		var od: Dictionary = o
		out.append({"kind": "emprego", "ref": od["team"], "title": "Proposta do %s" % CompetitionRunner.team_name(str(od["team"])),
			"text": "Contrato até %d, %s por semana" % [int(od["until"]), Ratings.format_money(int(od["wage"]))], "actions": ["accept_job"]})
	for conf: Variant in Press.pending(c):
		out.append({"kind": "coletiva", "ref": (conf as Dictionary)["id"], "title": "Coletiva de imprensa",
			"text": "%d pergunta(s)" % ((conf as Dictionary)["questions"] as Array).size(), "actions": ["press"]})
	if employed(c):
		var y: int = CompetitionRunner.current_year(w)
		for p2: Dictionary in CompetitionRunner.team_squad(w, club_id(c)):
			if bool(p2.get("transfer_request", false)):
				out.append({"kind": "pedido_saida", "ref": p2["id"], "title": "%s quer sair" % p2["display_name"],
					"text": "Moral %d" % int(p2.get("morale", 0)), "actions": ["sell", "talk"]})
			elif int(p2.get("contract_until", y + 2)) <= y and (p2.get("loan", {}) as Dictionary).is_empty():
				out.append({"kind": "contrato", "ref": p2["id"], "title": "Contrato de %s termina em %d" % [p2["display_name"], y],
					"text": "Renove antes da virada da temporada", "actions": ["renew", "release"]})
	return out


## Painel resumido para o hub (9B).
static func dashboard(c: Dictionary) -> Dictionary:
	var w: Dictionary = GameData.world
	var tid: String = club_id(c)
	var b: Dictionary = Board.state(c)
	var m: Dictionary = ManagerProgression.state(c)
	return {"manager": manager_name(c), "club_id": tid, "club": club_name(c), "status": c.get("status", ""),
		"date": CompetitionRunner.date_label(w), "year": CompetitionRunner.current_year(w), "window_open": TransferMarket.in_window(w),
		"next_fixture": next_fixture(c), "week_fixtures": week_fixtures(c), "league": Board.league_status(w, tid) if tid != "" else {},
		"board_confidence": roundi(float(b["confidence"])), "fans": roundi(float(b["fans"])), "goals": b["goals"],
		"ultimatum": bool(b["ultimatum"]), "finance": ClubFinance.summary(w, tid, 8) if tid != "" else {},
		"reputation": roundi(float(m["reputation"])), "level": int(m["level"]), "xp": int(m["xp"]),
		"xp_next": ManagerProgression.xp_for_level(int(m["level"])), "skill_points": int(m["skill_points"]),
		"inbox": inbox(c).size(), "news": News.latest(c, 5), "contract": c.get("contract", {}),
		"season": c.get("season", {}), "training": TrainingPlan.state(c).duplicate(true)}


# ============================================================================================ consultas e atalhos das telas (9B)
# Só LEITURA de dados (ou repasse para as funções validadas dos módulos). As telas usam apenas estas funções.

## Finanças do clube do técnico (ClubFinance.summary) — {} sem clube.
static func finance(c: Dictionary, n: int = 30) -> Dictionary:
	return ClubFinance.summary(GameData.world, club_id(c), n) if employed(c) else {}


## Diretoria: estado + situação na liga + posição esperada pela força.
static func board(c: Dictionary) -> Dictionary:
	var b: Dictionary = Board.state(c).duplicate(true)
	if employed(c):
		b["league"] = Board.league_status(GameData.world, club_id(c))
		b["expected"] = Board.expected_position(GameData.world, club_id(c))
	else:
		b["league"] = {}
		b["expected"] = {}
	return b


static func news(c: Dictionary, n: int = 40, kind: String = "") -> Array:
	return News.latest(c, n, kind)


static func press_pending(c: Dictionary) -> Array:
	return Press.pending(c)


## Consequências já registradas das respostas à imprensa (fatos "press"), mais recentes primeiro.
static func press_history(c: Dictionary, n: int = 12) -> Array:
	return CareerEvents.query(c, {"type": "press", "limit": n})


## Fatos registrados (CareerEvents.query), mais novos primeiro. filter: {type, team, player, since_id, limit}.
static func events(c: Dictionary, filter: Dictionary = {}) -> Array:
	return CareerEvents.query(c, filter)


static func skills(c: Dictionary) -> Array:
	return ManagerProgression.skill_rows(c)


## Perfil do técnico: dados, reputação, nível/XP, troféus, histórico por clube e temporadas arquivadas.
static func profile(c: Dictionary) -> Dictionary:
	var m: Dictionary = ManagerProgression.state(c)
	return {"name": manager_name(c), "nationality": str(m.get("nationality", "BRA")), "age": int(m.get("age", 40)),
		"reputation": roundi(float(m["reputation"])), "level": int(m["level"]), "xp": int(m["xp"]),
		"xp_next": ManagerProgression.xp_for_level(int(m["level"])), "skill_points": int(m["skill_points"]),
		"trophies": (m.get("trophies", []) as Array).duplicate(true), "history": (m.get("history", []) as Array).duplicate(true),
		"seasons": (c.get("seasons", []) as Array).duplicate(true), "contract": (c.get("contract", {}) as Dictionary).duplicate(),
		"job_offers": (c.get("job_offers", []) as Array).duplicate(true), "sacked_count": int(c.get("sacked_count", 0)),
		"status": str(c.get("status", ""))}


## Opções da carreira (as mesmas de `default_options`). Só aceita chaves conhecidas, no tipo do padrão.
static func set_option(c: Dictionary, key: String, value: Variant) -> bool:
	var d: Dictionary = default_options()
	if not d.has(key):
		return false
	var o: Dictionary = c.get("options", {})
	match typeof(d[key]):
		TYPE_BOOL:
			o[key] = bool(value)
		TYPE_FLOAT:
			o[key] = clampf(float(value), 1.0, 45.0)
		_:
			o[key] = str(value)
	c["options"] = o
	return true


# ---------------------------------------------------------------- mercado
static func market_search(c: Dictionary, filters: Dictionary = {}) -> Array:
	return TransferMarket.search(GameData.world, c, filters) if employed(c) else []


static func window_open() -> bool:
	return TransferMarket.in_window(GameData.world)


## Semanas até a próxima janela (0 = aberta agora).
static func weeks_to_window() -> int:
	var wk: int = CompetitionRunner.current_week(GameData.world)
	var best: int = 99
	for win: Variant in TransferMarket.WINDOWS:
		var a: int = int((win as Array)[0])
		var b: int = int((win as Array)[1])
		if wk >= a and wk <= b:
			return 0
		var d: int = a - wk if a > wk else a + SeasonCalendar.WEEKS_PER_YEAR - wk
		best = mini(best, d)
	return best


static func asking_price(c: Dictionary, pid: String) -> int:
	return TransferMarket.asking_price(GameData.world, pid, c)


static func wage_demand(c: Dictionary, pid: String) -> int:
	var p: Dictionary = GameData.world["players"].get(pid, {})
	return TransferMarket.wage_demand(GameData.world, p, club_id(c), c) if not p.is_empty() and employed(c) else 0


## Lista de observação (ids em career.market.shortlist): linhas no formato de `market_search`.
static func shortlist(c: Dictionary) -> Array:
	var w: Dictionary = GameData.world
	var out: Array = []
	for pid: Variant in TransferMarket.market(c)["shortlist"]:
		var p: Dictionary = w["players"].get(str(pid), {})
		if p.is_empty():
			continue
		var tid: String = str(p.get("team_id", ""))
		out.append({"id": p["id"], "name": p["display_name"], "position": p["position"], "age": int(p.get("age", 0)),
			"overall": int(p.get("overall", 0)), "potential": int(p.get("potential", 0)), "value": int(p.get("value", 0)),
			"wage": int(p.get("wage", 0)), "team_id": tid, "team_name": CompetitionRunner.team_name(tid) if tid != "" else "Livre",
			"contract_until": int(p.get("contract_until", 0)), "asking": TransferMarket.asking_price(w, str(p["id"]), c),
			"wage_demand": wage_demand(c, str(p["id"])), "transfer_request": bool(p.get("transfer_request", false)),
			"on_loan": not (p.get("loan", {}) as Dictionary).is_empty(), "labels": Personality.labels(p),
			"mine": tid == club_id(c)})
	return out


static func is_shortlisted(c: Dictionary, pid: String) -> bool:
	return pid in TransferMarket.market(c)["shortlist"]


## Põe/tira da lista de observação. Retorna se ficou na lista.
static func shortlist_toggle(c: Dictionary, pid: String) -> bool:
	var sl: Array = TransferMarket.market(c)["shortlist"]
	if pid in sl:
		sl.erase(pid)
		return false
	if GameData.world["players"].has(pid):
		sl.append(pid)
		while sl.size() > 40:
			sl.remove_at(0)
		return true
	return false


## Negociações do técnico (abertas primeiro) com nomes prontos para exibir.
static func deals(c: Dictionary, include_closed: bool = true, n: int = 30) -> Array:
	var w: Dictionary = GameData.world
	var open: Array = []
	var closed: Array = []
	var all: Array = TransferMarket.market(c)["deals"]
	for i: int in range(all.size() - 1, -1, -1):
		var d: Dictionary = (all[i] as Dictionary).duplicate(true)
		var p: Dictionary = w["players"].get(str(d["pid"]), {})
		d["player_name"] = str(p.get("display_name", "?"))
		d["position"] = str(p.get("position", ""))
		d["overall"] = int(p.get("overall", 0))
		d["from_name"] = CompetitionRunner.team_name(str(d["from"])) if str(d["from"]) != "" else "Livre"
		d["to_name"] = CompetitionRunner.team_name(str(d["to"])) if str(d["to"]) != "" else ""
		if str(d["status"]) in ["aberta", "contraproposta"]:
			open.append(d)
		elif include_closed:
			closed.append(d)
	return (open + closed).slice(0, n)


static func accept_counter(c: Dictionary, deal_id: String) -> Dictionary:
	return TransferMarket.accept_counter(GameData.world, c, deal_id)


static func improve_offer(c: Dictionary, deal_id: String, fee: int, wage: int, years: int) -> Dictionary:
	return TransferMarket.improve(GameData.world, c, deal_id, fee, wage, years)


static func cancel_deal(c: Dictionary, deal_id: String) -> void:
	var d: Dictionary = TransferMarket.find_deal(c, deal_id)
	if not d.is_empty() and str(d["status"]) in ["aberta", "contraproposta"]:
		d["status"] = "cancelada"


static func exercise_option(c: Dictionary, pid: String) -> Dictionary:
	return TransferMarket.exercise_option(GameData.world, c, pid)


# ---------------------------------------------------------------- jogador (cartão / radar)
const RADAR_GROUPS: Dictionary = {
	"CHU": ["finalizacao", "forca_chute", "chute_longe", "posicionamento"],
	"VEL": ["velocidade", "aceleracao", "agilidade"],
	"PAS": ["passe_curto", "passe_longo", "visao", "cruzamento"],
	"DRI": ["drible", "controle_bola", "equilibrio"],
	"DEF": ["marcacao", "desarme", "interceptacao", "carrinho"],
	"FÍS": ["forca", "folego", "impulsao", "cabeceio"],
}
const RADAR_GROUPS_GK: Dictionary = {
	"REF": ["gol_reflexo"], "MER": ["gol_mergulho"], "MAN": ["gol_manejo"], "POS": ["gol_posicionamento"],
	"REP": ["gol_reposicao"], "FÍS": ["forca", "impulsao", "agilidade"],
}


## Detalhe de qualquer jogador do world para o cartão: dados, radar (6 eixos), personalidade, temporada e contrato.
static func player_detail(c: Dictionary, pid: String) -> Dictionary:
	var w: Dictionary = GameData.world
	var p: Dictionary = w["players"].get(pid, {})
	if p.is_empty():
		return {}
	var gk: bool = str(p.get("position", "")) == "GOL"
	var groups: Dictionary = RADAR_GROUPS_GK if gk else RADAR_GROUPS
	var attrs: Dictionary = p.get("attributes", {})
	var labels: Array = []
	var values: Array = []
	for g: String in groups:
		var s: float = 0.0
		for a: Variant in groups[g]:
			s += float(attrs.get(str(a), 50))
		labels.append(g)
		values.append(roundi(s / float((groups[g] as Array).size())))
	var y: int = CompetitionRunner.current_year(w)
	var tid: String = str(p.get("team_id", ""))
	return {"id": pid, "name": str(p["display_name"]), "position": str(p["position"]), "alt_positions": p.get("alt_positions", []),
		"age": int(p.get("age", 0)), "overall": int(p.get("overall", 0)), "potential": int(p.get("potential", 0)),
		"nationality": str(p.get("nationality", "")), "team_id": tid, "number": int(p.get("number", 0)),
		"value": int(p.get("value", 0)), "wage": int(p.get("wage", 0)), "contract_until": int(p.get("contract_until", y)),
		"morale": int(p.get("morale", 70)), "fitness": int(p.get("fitness", 100)), "form": int(p.get("form", 60)),
		"radar_labels": labels, "radar_values": values, "personality": Personality.of(p).duplicate(),
		"labels": Personality.labels(p), "season": CompetitionRunner.player_season_stats(p, y),
		"career": CompetitionRunner.player_season_stats(p), "injury_weeks": int(p.get("injury_weeks", 0)),
		"transfer_request": bool(p.get("transfer_request", false)), "loan": (p.get("loan", {}) as Dictionary).duplicate(),
		"mine": tid == club_id(c), "asking": TransferMarket.asking_price(w, pid, c) if tid != "" else 0}


## Nota do jogador numa posição (encaixe na formação, `Ratings.overall_at`).
static func rating_at(pid: String, pos: String) -> int:
	var p: Dictionary = GameData.world["players"].get(pid, {})
	return Ratings.overall_at(p, pos) if not p.is_empty() else 0


# ---------------------------------------------------------------- escalação
## Escalação atual {formation, xi:[ids na ordem dos slots], bench:[ids], roles:[papel do slot]}.
static func lineup(c: Dictionary) -> Dictionary:
	var t: Dictionary = GameData.world["teams"].get(club_id(c), {})
	if t.is_empty():
		return {"formation": "4-3-3", "xi": [], "bench": [], "roles": []}
	SquadManager.ensure_lineup(GameData.world, club_id(c))
	var tac: Dictionary = t.get("tactics", {})
	return {"formation": str(tac.get("formation", t.get("formation", "4-3-3"))), "xi": (t.get("lineup", []) as Array).duplicate(),
		"bench": (t.get("bench", []) as Array).duplicate(), "roles": TacticsData.slot_roles(tac)}


# ---------------------------------------------------------------- treino
static func training(c: Dictionary) -> Dictionary:
	return TrainingPlan.state(c)


static func set_individual_training(c: Dictionary, pid: String, focus: String) -> void:
	TrainingPlan.set_individual(c, pid, focus)


## Previsão do plano (mesmas constantes de TrainingPlan.apply_week, sem sortear nada): atributos trabalhados,
## multiplicador de XP, recuperação física, risco de lesão por jogador e esperado no elenco, ganho de familiaridade.
static func training_preview(c: Dictionary, focus: String, intensity: String) -> Dictionary:
	var w: Dictionary = GameData.world
	var rec: bool = focus == "recuperacao"
	var fit_b: float = ManagerProgression.bonus(c, "fitness")
	var base_risk: float = 0.0 if rec else float(TrainingPlan.INJURY_RISK.get(intensity, 0.006))
	var exp_inj: float = 0.0
	var n: int = 0
	if employed(c):
		for p: Dictionary in CompetitionRunner.team_squad(w, club_id(c)):
			if int(p.get("injury_weeks", 0)) > 0:
				continue
			n += 1
			exp_inj += base_risk * Personality.injury_factor(p) * (1.0 - fit_b / 3.0 * 0.2) * Traits.modifier(p, "injury_risk")
	var prestige: int = int(GameData.get_team(club_id(c)).get("prestige", 2))
	return {"focus": focus, "intensity": intensity, "attrs": (TrainingPlan.FOCI.get(focus, {}) as Dictionary).get("attrs", []),
		"xp_mult": 0.0 if rec else float(TrainingPlan.INTENSITY.get(intensity, 1.0)) * (0.85 + 0.05 * float(prestige)),
		"recovery": (35.0 if rec else float(TrainingPlan.RECOVERY.get(intensity, 22.0))) + fit_b,
		"injury_risk_pct": base_risk * 100.0 * (1.0 - fit_b / 3.0 * 0.2), "expected_injuries": exp_inj, "players": n,
		"familiarity_gain": (12.0 if focus == "tatico" else 3.0) * (1.0 + ManagerProgression.bonus(c, "tactics")),
		"morale_note": "recuperação +1 de moral" if rec else ("intensa: −1 de moral nos pouco profissionais" if intensity == "intensa" else "")}


# ---------------------------------------------------------------- base
static func youth(c: Dictionary) -> Dictionary:
	if not employed(c):
		return {"players": [], "prospects": [], "scouts": [], "assignments": {}}
	var w: Dictionary = GameData.world
	var rows: Array = []
	for p: Dictionary in YouthAcademy.players(w, club_id(c)):
		rows.append({"id": p["id"], "name": p["display_name"], "position": p["position"], "age": int(p.get("age", 15)),
			"overall": int(p.get("overall", 0)), "potential": int(p.get("potential", 0)), "nationality": str(p.get("nationality", "")),
			"labels": Personality.labels(p)})
	var ys: Dictionary = YouthAcademy.state(c)
	return {"players": rows, "prospects": (ys["prospects"] as Array).duplicate(true),
		"scouts": (YouthAcademy.scouts(w, club_id(c)) as Array).duplicate(true), "assignments": (ys["assignments"] as Dictionary).duplicate()}


static func assign_scout(c: Dictionary, scout_id: String, country_id: String) -> void:
	YouthAcademy.assign_scout(c, scout_id, country_id)


# ---------------------------------------------------------------- competições
## Competições em andamento do clube: [{inst, def_id, name, season, kind, stage, stage_type, groups, status}].
static func competitions(c: Dictionary) -> Array:
	var w: Dictionary = GameData.world
	var out: Array = []
	if not employed(c):
		return out
	var ids: Array = CompetitionRunner.competitions_for_team(w, club_id(c))
	var lid: String = str(w["teams"][club_id(c)].get("league_id", ""))
	var lg: String = CompetitionRunner.edition_id(w, lid)
	if lg != "" and not lg in ids:
		ids.push_front(lg)
	for inst: Variant in ids:
		var ci: Dictionary = CompetitionRunner.competition_info(w, str(inst))
		if ci.is_empty() or str(ci["kind"]) == "friendly":
			continue
		var comp: Dictionary = CompetitionRunner.get_competition(w, str(inst))
		var groups: int = 0
		for st: Variant in comp["stages"]:
			if str((st as Dictionary)["type"]) != "knockout":
				groups = maxi(groups, ((st as Dictionary).get("groups", []) as Array).size())
		ci["inst"] = str(inst)
		ci["groups"] = groups
		ci["is_league"] = str(inst) == lg
		out.append(ci)
	return out


static func standings(_c: Dictionary, inst: String, group: int = 0) -> Array:
	return CompetitionRunner.standings(GameData.world, inst, group)


## Grupo do clube na fase atual (0 se não houver grupos).
static func my_group(c: Dictionary, inst: String) -> int:
	var comp: Dictionary = CompetitionRunner.get_competition(GameData.world, inst)
	if comp.is_empty():
		return 0
	for st: Variant in comp["stages"]:
		var gs: Array = (st as Dictionary).get("groups", [])
		for g: int in gs.size():
			if club_id(c) in ((gs[g] as Dictionary).get("teams", []) as Array):
				return g
	return 0


static func top_scorers(_c: Dictionary, inst: String, n: int = 15) -> Array:
	return CompetitionRunner.top_scorers(GameData.world, inst, n)


static func comp_history(_c: Dictionary, def_id: String) -> Array:
	return CompetitionRunner.history(GameData.world, def_id)


## Jogos do clube na competição (jogados e a jogar), em ordem.
static func comp_fixtures(c: Dictionary, inst: String) -> Array:
	var w: Dictionary = GameData.world
	var comp: Dictionary = CompetitionRunner.get_competition(w, inst)
	var out: Array = []
	if comp.is_empty():
		return out
	var tid: String = club_id(c)
	var fixtures: Array = comp["fixtures"]
	for i: int in fixtures.size():
		var fx: Dictionary = fixtures[i]
		if str(fx["h"]) == tid or str(fx["a"]) == tid:
			out.append(CompetitionRunner.fixture_info(w, "%s|%d" % [str(comp["id"]), i]))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["abs_week"]) * 10 + int(a["day"]) < int(b["abs_week"]) * 10 + int(b["day"]))
	return out


# ---------------------------------------------------------------- calendário
## Agenda do técnico para o calendário mensal: jogos do clube (jogados/a jogar), dia de treino e janelas.
## [{date "AAAA-MM-DD", abs_week, kind "jogo"|"treino"|"transferencia", team_id (adversário), home, away, home_name,
##   away_name, comp_name, round_name, played, home_goals, away_goals, result, ref}]
static func agenda(c: Dictionary, weeks_back: int = 30, weeks_ahead: int = 60) -> Array:
	var out: Array = []
	if not employed(c):
		return out
	var w: Dictionary = GameData.world
	var base_year: int = int(w["base_year"])
	var aw: int = int(w["abs_week"])
	var tid: String = club_id(c)
	var seen: Dictionary = {}
	var infos: Array = CompetitionRunner.team_results(w, tid, 80) + CompetitionRunner.team_fixtures(w, tid, 80, weeks_ahead)
	for iv: Variant in infos:
		var info: Dictionary = iv
		if seen.has(str(info["ref"])):
			continue
		seen[str(info["ref"])] = true
		var abs_w: int = int(info["abs_week"])
		if abs_w < aw - weeks_back or abs_w > aw + weeks_ahead:
			continue
		var y: int = SeasonCalendar.year_of(base_year, abs_w)
		var d: Dictionary = SeasonCalendar.date_of(y, SeasonCalendar.week_of_year(abs_w), int(info["day"]))
		var played: bool = bool(info["played"])
		out.append({"date": "%04d-%02d-%02d" % [int(d["year"]), int(d["month"]), int(d["day"])], "abs_week": abs_w,
			"day": int(info["day"]), "kind": "jogo", "team_id": str(info["away"]) if str(info["home"]) == tid else str(info["home"]),
			"home": str(info["home"]), "away": str(info["away"]), "home_name": str(info["home_name"]),
			"away_name": str(info["away_name"]), "comp_name": str(info["comp_name"]), "round_name": str(info["round_name"]),
			"played": played, "home_goals": int(info["home_goals"]), "away_goals": int(info["away_goals"]),
			"result": ("%d-%d" % [int(info["home_goals"]), int(info["away_goals"])]) if played else "", "ref": str(info["ref"])})
	for k: int in range(-4, 9):
		var a2: int = aw + k
		var d2: Dictionary = SeasonCalendar.date_of(SeasonCalendar.year_of(base_year, a2), SeasonCalendar.week_of_year(a2), 1)
		out.append({"date": "%04d-%02d-%02d" % [int(d2["year"]), int(d2["month"]), int(d2["day"])], "abs_week": a2, "day": 1,
			"kind": "treino", "team_id": "", "comp_name": "Treino: %s" % str((TrainingPlan.FOCI.get(str(TrainingPlan.state(c)["focus"]), {}) as Dictionary).get("name", "")),
			"played": a2 < aw or (a2 == aw and bool(c["week"].get("trained", false))), "result": ""})
	var y0: int = CompetitionRunner.current_year(w)
	for yy: int in [y0, y0 + 1]:
		for win: Variant in TransferMarket.WINDOWS:
			var a3: int = aw + (int((win as Array)[0]) - CompetitionRunner.current_week(w)) + (yy - y0) * SeasonCalendar.WEEKS_PER_YEAR
			if a3 < aw - weeks_back or a3 > aw + weeks_ahead:
				continue
			var d3: Dictionary = SeasonCalendar.date_of(yy, int((win as Array)[0]), 0)
			out.append({"date": "%04d-%02d-%02d" % [int(d3["year"]), int(d3["month"]), int(d3["day"])], "abs_week": a3, "day": 0,
				"kind": "transferencia", "team_id": "", "comp_name": "Abre a janela de transferências", "played": a3 <= aw, "result": ""})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["abs_week"]) * 10 + int(a["day"]) < int(b["abs_week"]) * 10 + int(b["day"]))
	return out


# ============================================================================================ salvar / carregar / migrar

static func save(slot: int) -> bool:
	return SaveSystem.save_career(slot)


static func load_slot(slot: int) -> bool:
	if not SaveSystem.load_career(slot):
		return false
	return is_active(GameState.career)


## Migração do world (idempotente): personalidade em todos, listas de livres/empréstimos, finanças sob demanda.
static func migrate_world(w: Dictionary) -> void:
	if w.is_empty():
		return
	Personality.ensure_world(w)
	TransferMarket.ensure_world(w)
	if not w["user"].has("manager"):
		w["user"]["manager"] = false


## Migração do dicionário da carreira de técnico (versões antigas ganham as chaves novas).
static func migrate(c: Dictionary) -> Dictionary:
	if str(c.get("kind", "")) != KIND:
		return c
	var defaults: Dictionary = {"status": "employed" if str(c.get("club_id", "")) != "" else "unemployed", "contract": {},
		"options": default_options(), "tactic_presets": {}, "processed_editions": {}, "job_offers": [], "vacancies": [],
		"log": [], "season": _empty_season(int(c.get("start_year", 2027))),
		"week": {"abs": 0, "trained": false, "home_games": [], "start_event": 0}}
	for k: Variant in defaults:
		if not c.has(k):
			c[k] = defaults[k]
	var o: Dictionary = c["options"]
	for k2: Variant in default_options():
		if not o.has(k2):
			o[k2] = default_options()[k2]
	var s: Dictionary = c["season"]
	for k3: Variant in _empty_season(0):
		if not s.has(k3):
			s[k3] = _empty_season(int(c.get("start_year", 2027)))[k3]
	CareerEvents.ensure(c)
	ManagerProgression.state(c)
	Board.state(c)
	TrainingPlan.state(c)
	YouthAcademy.state(c)
	TransferMarket.market(c)
	Press.state(c)
	News.state(c)
	if not c["manager"].has("history"):
		c["manager"]["history"] = []
	if not c["manager"].has("trophies"):
		c["manager"]["trophies"] = []
	c["version"] = VERSION
	return c
