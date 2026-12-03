class_name PlayerCareer
extends RefCounted
## Carreira de Jogador (Agente 8) — núcleo de regras SEM UI. Estado em `GameState.career` (JSON puro) e o jogador
## SEMPRE dentro de `GameData.world.players` (única fonte de dados; a carreira guarda só o id).
##
## Fluxo:  criação (create) → intro → BASE 15–17 anos (CareerYouth, clube formador) → proposta do 1º contrato
## profissional (só ≥ 17, CareerMarket.check_pro_offers) → PROFISSIONAL (calendário do world: ligas, copas,
## continentais, seleção) → aposentadoria (opcional a partir dos 30, forçada aos 40).
## Semana:  treino (train) → partidas da semana (jogar em 3D: prepare_match/apply_result, ou simular:
## simulate_fixture) → finish_week (simula o resto do mundo, mensagens, propostas, convocações, prêmios, autosave).
##
##   var c := PlayerCareer.create({"first_name": "Caio", "last_name": "Ferreira", "nationality": "BRA",
##       "position": "CA", "foot": "D", "number": 9, "archetype": "finalizador", "model_id": 3})
##   PlayerCareer.week_fixtures(c)      # partidas do usuário nesta semana
##   PlayerCareer.train(c, "finalizacao", 0.8)
##   PlayerCareer.finish_week(c)
## Saves: SaveSystem (JSON do slot) + world binário em user://saves/world_<slot>.bin (feito pelo SaveSystem).

const VERSION := 1
const START_WEEK := 2
const MIN_PRO_AGE := 17
const RETIRE_MIN_AGE := 30
const FORCED_RETIRE_AGE := 40
const ROUTES: Dictionary = {
	"slots": "res://scenes/career/player/career_slots.tscn",
	"creation": "res://scenes/career/player/player_creation.tscn",
	"intro": "res://scenes/career/player/intro_film.tscn",
	"hub": "res://scenes/career/player/career_hub.tscn",
	"calendar": "res://scenes/career/player/career_calendar.tscn",
	"upgrade": "res://scenes/career/player/career_upgrade.tscn",
	"messages": "res://scenes/career/player/career_messages.tscn",
	"training": "res://scenes/career/player/training_menu.tscn",
	"drill": "res://scenes/career/player/training_drill.tscn",
	"contracts": "res://scenes/career/player/career_contracts.tscn",
	"presentation": "res://scenes/career/player/presentation.tscn",
	"stats": "res://scenes/career/player/career_stats.tscn",
	"national": "res://scenes/career/player/career_national.tscn",
	"options": "res://scenes/career/player/career_options.tscn",
}


# ============================================================================================ acesso

static func world() -> Dictionary:
	return GameData.world


static func player(c: Dictionary) -> Dictionary:
	if not GameData.has_world():
		return c.get("retired", {}).get("player", {})
	var p: Dictionary = CompetitionRunner.get_player(GameData.world, str(c.get("player_id", "")))
	if p.is_empty():
		return c.get("retired", {}).get("player", {})
	return p


static func player_name(c: Dictionary) -> String:
	return str(player(c).get("display_name", c.get("creation", {}).get("nickname", "Jogador")))


static func is_active(c: Dictionary) -> bool:
	return str(c.get("kind", "")) == "player" and str(c.get("phase", "")) in ["youth", "pro"] and GameData.has_world()


static func add_log(c: Dictionary, text: String) -> void:
	var l: Array = c.get("log", [])
	l.push_front({"week": int(GameData.world.get("abs_week", 0)) if GameData.has_world() else 0, "text": text})
	while l.size() > 60:
		l.pop_back()
	c["log"] = l


static func refresh_summary(c: Dictionary) -> void:
	var p: Dictionary = player(c)
	var y: int = CompetitionRunner.current_year(GameData.world) if GameData.has_world() else int(c.get("start_year", 2027))
	var club: String = CompetitionRunner.team_name(str(c.get("club_id", "")))
	var phase: String = {"youth": "Base", "pro": "Profissional", "retired": "Aposentado"}.get(str(c.get("phase", "")), "")
	c["summary"] = "%s — %s (%d) · %s · OVR %d" % [str(p.get("display_name", "Jogador")), club, y, phase, int(p.get("overall", 0))]


# ============================================================================================ criação

static func default_options() -> Dictionary:
	return {"half_minutes": float(Settings.match_settings.get("half_minutes", 5.0)),
		"difficulty": str(Settings.match_settings.get("difficulty", "semi")), "autosave": true, "start_on_bench": false}


## Clube local (formador) para a nacionalidade: um clube modesto da 1ª/2ª divisão do país; sem liga no país, um
## clube da mesma confederação. Determinístico pela seed.
static func local_club_for(country_id: String, seed: String, available: Dictionary = {}) -> String:
	var cands: Array = []
	var cid: String = country_id
	if GameData.leagues_in_country(cid).is_empty():
		var conf: String = str(GameData.get_country(cid).get("confederation", "CONMEBOL"))
		var opts: Array = []
		for cc: Dictionary in GameData.countries_in_confederation(conf):
			if not GameData.leagues_in_country(str(cc["id"])).is_empty():
				opts.append(str(cc["id"]))
		if opts.is_empty():
			opts = ["BRA"]
		cid = str(opts[RngUtil.hash32(seed + cid) % opts.size()])
	for l: Dictionary in GameData.leagues_in_country(cid):
		if int(l.get("tier", 1)) > 2:
			continue
		for tid: Variant in l.get("teams", []):
			var t: Dictionary = GameData.get_team(str(tid))
			if available.is_empty() or available.has(str(tid)):
				if int(t.get("prestige", 3)) <= 3:
					cands.append(str(tid))
	if cands.is_empty():
		for t2: Dictionary in GameData.teams_in_country(cid):
			if available.is_empty() or available.has(str(t2["id"])):
				cands.append(str(t2["id"]))
	if cands.is_empty():
		return str(available.keys()[0]) if not available.is_empty() else ""
	cands.sort()
	return str(cands[RngUtil.hash32(seed + ":club") % cands.size()])


## Gera o PlayerData do usuário (15 anos) a partir das escolhas da criação.
static func build_player(spec: Dictionary, year: int, seed: String) -> Dictionary:
	var rng: RandomNumberGenerator = RngUtil.make(seed + "|user")
	var pos: String = str(spec.get("position", "CA"))
	if not pos in Consts.POSITIONS:
		pos = "CA"
	var nat: String = str(spec.get("nationality", "BRA"))
	var pid: String = "USR-" + RngUtil.short_id(seed)
	var p: Dictionary = SquadGenerator.generate_player(rng, {"id": pid, "position": pos, "overall": 46, "age": 15,
		"nationality": nat, "year": year, "talent": 0.9, "potential": rng.randi_range(84, 90), "team_id": "",
		"league_prestige": 2, "wage_factor": 0.05, "team_prestige": 2, "contract_years": 3})
	var first: String = str(spec.get("first_name", "")).strip_edges()
	var last: String = str(spec.get("last_name", "")).strip_edges()
	var nick: String = str(spec.get("nickname", "")).strip_edges()
	if first != "":
		p["first_name"] = first
	if last != "":
		p["last_name"] = last
	p["display_name"] = nick if nick != "" else (str(p["last_name"]) if last != "" else str(p["display_name"]))
	p["preferred_foot"] = "E" if str(spec.get("foot", "D")) == "E" else "D"
	p["weak_foot"] = clampi(int(spec.get("weak_foot", 2)), 1, 5)
	p["number"] = clampi(int(spec.get("number", 10)), 1, 99)
	p["traits"] = []
	p["alt_positions"] = []
	var arch: String = str(spec.get("archetype", "equilibrado"))
	if not PlayerArchetypes.allowed(arch, pos):
		arch = "equilibrado"
	PlayerArchetypes.apply(p, arch)
	p["potential"] = maxi(int(p["potential"]), int(p["overall"]) + 26)
	p["appearance"] = {"model_id": ModelosDono.clamp_id(int(spec.get("model_id", 1)))}
	p["is_user"] = true
	p["youth"] = true
	p["morale"] = 75
	p["form"] = 65
	p["fitness"] = 100
	p["xp"] = 300
	p["xp_total"] = 0
	p["contract_until"] = year + 2
	p["wage"] = 150
	return p


## Cria a carreira completa (gera o world se não houver um pronto). `world_options` = opções do create_world
## (ex.: {"leagues": ["BRA_1", "BRA_2"]} para testes). Deixa tudo em GameState.career / GameData.world.
static func create(spec: Dictionary, options: Dictionary = {}, world_options: Dictionary = {}) -> Dictionary:
	var seed: String = str(spec.get("seed", "car-%d" % Time.get_ticks_usec()))
	var year: int = int(spec.get("start_year", 2027))
	var wopts: Dictionary = world_options.duplicate()
	if not wopts.has("start_week"):
		wopts["start_week"] = START_WEEK
	var w: Dictionary = CompetitionRunner.create_world(seed, year, wopts)
	return start_with_world(spec, w, options)


## Segunda metade da criação (a UI gera o world numa thread e chama esta função no fim).
static func start_with_world(spec: Dictionary, w: Dictionary, options: Dictionary = {}) -> Dictionary:
	GameData.world = w
	GameData.world_changed.emit()
	var seed: String = str(w.get("seed", "car"))
	var year: int = CompetitionRunner.current_year(w)
	var p: Dictionary = build_player(spec, year, seed)
	var club: String = str(spec.get("club_id", ""))
	if club == "" or not w["teams"].has(club):
		club = local_club_for(str(p["nationality"]), seed, w["teams"])
	# entra na BASE do clube (não no elenco profissional)
	CompetitionRunner.youth_squad(w, club)
	p["team_id"] = club
	w["players"][p["id"]] = p
	var yl: Array = w["teams"][club]["youth"]
	if not str(p["id"]) in yl:
		yl.append(str(p["id"]))
	CompetitionRunner.set_user(w, club, str(p["id"]))
	var opts: Dictionary = default_options()
	opts.merge(options, true)
	var c: Dictionary = {
		"version": VERSION, "kind": "player", "summary": "", "seed": seed, "start_year": year,
		"start_abs": int(w["abs_week"]), "player_id": str(p["id"]), "phase": "youth",
		"club_id": club, "formation_club_id": club, "parent_club_id": "",
		"contract": {"team_id": club, "wage": 150, "until": year + 2, "role": "promessa", "kind": "base", "signed_year": year},
		"trust": 50.0, "coach_id": _youth_coach(w, club), "reputation": 5.0,
		"messages": [], "msg_seq": 0, "offers": [], "offer_seq": 0,
		"agent": {"hired": false, "name": "", "fee_pct": 5}, "transfer_requested": false,
		"week": {"abs": int(w["abs_week"]), "trained": false, "missed": 0},
		"national": {"level": "", "youth_called": false, "senior_called": false, "caps": {}, "goals": {}, "fixtures": []},
		"season": _empty_season(year), "comp_apps": {},
		"history": {"seasons": [], "clubs": [{"team_id": club, "from": year, "to": 0, "kind": "base"}], "awards": [],
			"trophies": [], "trophy_ids": [], "award_ids": []},
		"options": opts, "flags": {"intro_seen": false, "presentation": ""},
		"creation": {"nickname": str(p["display_name"]), "archetype": str(p["archetype"]), "model_id": int(p["appearance"]["model_id"])},
		"log": [], "last_match": {}, "selection": {},
	}
	CareerYouth.new_season(c, w, year)
	var scouts: Array = CompetitionRunner.team_scouts(w, club)
	c["scout"] = str((scouts[0] as Dictionary).get("name", "Olheiro")) if not scouts.is_empty() else "Olheiro"
	add_log(c, "%s chega à base do %s (%s)." % [p["display_name"], CompetitionRunner.team_name(club), c["youth"]["category"]])
	CareerCoach.add_message(c, "welcome", {"name": str(p["display_name"])})
	refresh_summary(c)
	GameState.mode = "career_player"
	GameState.career = c
	return c


static func _youth_coach(w: Dictionary, club: String) -> String:
	var mid: String = "YTH-" + club
	if not w["managers"].has(mid):
		var rng: RandomNumberGenerator = RngUtil.make("%s:ycoach:%s" % [w["seed"], club])
		var m: Dictionary = SquadGenerator.generate_manager(rng, mid, str(GameData.get_team(club).get("country_id", "BRA")), 2)
		m["team_id"] = club
		m["youth"] = true
		w["managers"][mid] = m
	return mid


static func _empty_season(year: int) -> Dictionary:
	return {"year": year, "apps": 0, "starts": 0, "goals": 0, "assists": 0, "rating_sum": 0.0, "minutes": 0, "wins": 0,
		"draws": 0, "losses": 0, "clean_sheets": 0, "motm": 0, "team_games": 0, "trainings": 0, "training_sum": 0.0}


static func season_avg(c: Dictionary) -> float:
	var s: Dictionary = c.get("season", {})
	return float(s.get("rating_sum", 0.0)) / float(s.get("apps", 0)) if int(s.get("apps", 0)) > 0 else 0.0


# ============================================================================================ semana / partidas

## Partidas do usuário na semana atual (jogadas ou não), em ordem de dia.
## Cada uma: {src ("world"|"youth"|"youth_nat"), ref, home, away, home_name, away_name, comp_name, round_name,
##   kind, day, date_label, played, home_goals, away_goals, team_id (time do usuário), side, is_national}
static func week_fixtures(c: Dictionary) -> Array:
	var out: Array = []
	if not is_active(c):
		return out
	var w: Dictionary = GameData.world
	var aw: int = int(w["abs_week"])
	var y: int = CompetitionRunner.current_year(w)
	var wk: int = CompetitionRunner.current_week(w)
	var club: String = str(c.get("club_id", ""))
	var p: Dictionary = player(c)
	if str(c["phase"]) == "youth":
		var yfx: Array = c.get("youth", {}).get("fixtures", [])
		for i: int in yfx.size():
			var f: Dictionary = yfx[i]
			if int(f["w"]) == aw and (str(f["h"]) == club or str(f["a"]) == club):
				out.append(_simple_fx(c, "youth", "Y|%d" % i, f, club, CareerYouth.comp_name(c), "%dª rodada" % (int(f["r"]) + 1), "youth", y, wk))
	else:
		for info: Dictionary in CompetitionRunner.fixtures_in_week(w, aw):
			if str(info["home"]) == club or str(info["away"]) == club:
				var e: Dictionary = info.duplicate()
				e["src"] = "world"
				e["team_id"] = club
				e["side"] = "home" if str(info["home"]) == club else "away"
				out.append(e)
	var nat: String = str(p.get("nationality", ""))
	if CompetitionRunner.is_called_up(w, str(c["player_id"])):
		for info2: Dictionary in CompetitionRunner.fixtures_in_week(w, aw):
			if str(info2["home"]) == nat or str(info2["away"]) == nat:
				var e2: Dictionary = info2.duplicate()
				e2["src"] = "world"
				e2["team_id"] = nat
				e2["side"] = "home" if str(info2["home"]) == nat else "away"
				out.append(e2)
	var nf: Array = c.get("national", {}).get("fixtures", [])
	for j: int in nf.size():
		var f2: Dictionary = nf[j]
		if int(f2["w"]) == aw:
			out.append(_simple_fx(c, "youth_nat", "N|%s" % str(f2["id"]), f2, nat, str(f2["comp"]), str(f2.get("level", "")), "friendly", y, wk))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["day"]) < int(b["day"]))
	return out


static func _simple_fx(c: Dictionary, src: String, ref: String, f: Dictionary, team: String, comp: String, rnd: String,
		kind: String, y: int, wk: int) -> Dictionary:
	return {"src": src, "ref": ref, "home": str(f["h"]), "away": str(f["a"]), "home_name": CompetitionRunner.team_name(str(f["h"])),
		"away_name": CompetitionRunner.team_name(str(f["a"])), "comp_name": comp, "round_name": rnd, "kind": kind,
		"day": int(f["d"]), "date_label": SeasonCalendar.date_label(y, wk, int(f["d"])), "abs_week": int(f["w"]),
		"played": int(f["hg"]) >= 0, "home_goals": int(f["hg"]), "away_goals": int(f["ag"]), "team_id": team,
		"side": "home" if str(f["h"]) == team else "away", "is_national": src == "youth_nat", "decisive": false,
		"tie_rule": "", "agg_before": [0, 0], "neutral": false, "season": str(y), "level": str(f.get("level", ""))}


static func pending_fixtures(c: Dictionary) -> Array:
	return week_fixtures(c).filter(func(f: Dictionary) -> bool: return not bool(f["played"]))


## Próximo jogo do usuário a partir desta semana (para o hub): semana atual pendente, senão o próximo do calendário.
static func next_fixture(c: Dictionary) -> Dictionary:
	var pf: Array = pending_fixtures(c)
	if not pf.is_empty():
		return pf[0]
	if not is_active(c):
		return {}
	var w: Dictionary = GameData.world
	var aw: int = int(w["abs_week"])
	if str(c["phase"]) == "youth":
		var club: String = str(c["club_id"])
		var best: Dictionary = {}
		for f: Variant in c.get("youth", {}).get("fixtures", []):
			var fd: Dictionary = f
			if int(fd["hg"]) < 0 and int(fd["w"]) > aw and (str(fd["h"]) == club or str(fd["a"]) == club):
				if best.is_empty() or int(fd["w"]) < int(best["w"]):
					best = fd
		if best.is_empty():
			return {}
		var y: int = SeasonCalendar.year_of(int(w["base_year"]), int(best["w"]))
		return _simple_fx(c, "youth", "", best, club, CareerYouth.comp_name(c), "%dª rodada" % (int(best["r"]) + 1), "youth", y,
			SeasonCalendar.week_of_year(int(best["w"])))
	var nf: Dictionary = CompetitionRunner.next_fixture(w, str(c["club_id"]))
	if not nf.is_empty():
		nf = nf.duplicate()
		nf["src"] = "world"
		nf["team_id"] = str(c["club_id"])
		nf["side"] = "home" if str(nf["home"]) == str(c["club_id"]) else "away"
	return nf


## Situação do usuário para uma partida: {status ("titular"|"reserva"|"fora"), score, quality, reason}.
static func status_for(c: Dictionary, fx: Dictionary) -> Dictionary:
	var p: Dictionary = player(c)
	var w: Dictionary = GameData.world
	var mates: Array = []
	var formation: String = "4-3-3"
	match str(fx.get("src", "")):
		"youth":
			mates = CompetitionRunner.youth_squad(w, str(c["club_id"]))
		"youth_nat":
			var st0: Dictionary = {"status": "titular" if CareerCoach.trust(c) >= 40.0 or int(p.get("form", 60)) >= 70 else "reserva",
				"score": 60.0, "quality": 60.0, "reason": "Convocado pela seleção"}
			return _bench_option(c, st0)
		_:
			var tid: String = str(fx.get("team_id", c["club_id"]))
			if w["nations"].has(tid):
				mates = CompetitionRunner.national_squad(w, tid)
				formation = str(w["managers"].get(str(w["nations"][tid].get("coach_id", "")), {}).get("formation", "4-3-3"))
				var sel: Dictionary = CareerCoach.selection({"trust": 55.0 + float(c.get("reputation", 0)) * 0.3}, mates, p, formation)
				return _bench_option(c, sel)
			mates = CompetitionRunner.team_squad(w, tid)
			formation = str(w["teams"].get(tid, {}).get("formation", "4-3-3"))
	return _bench_option(c, CareerCoach.selection(c, mates, p, formation))


## Opção da carreira "começar no banco": titular vira reserva (assiste do banco até o técnico colocá-lo).
static func _bench_option(c: Dictionary, st: Dictionary) -> Dictionary:
	if bool(c.get("options", {}).get("start_on_bench", false)) and str(st["status"]) == "titular":
		st["status"] = "reserva"
		st["reason"] = "Opção: começar no banco"
	return st


## Coloca o usuário na escalação do world (clube ou seleção) conforme o status, sem tirar ninguém do elenco.
static func apply_world_lineup(w: Dictionary, tid: String, pid: String, status: String) -> void:
	var is_nat: bool = w["nations"].has(tid)
	CompetitionRunner.team_context(w, tid)
	var t: Dictionary = w["nations"][tid] if is_nat else w["teams"].get(tid, {})
	if t.is_empty():
		return
	var lineup: Array = t.get("lineup", [])
	var bench: Array = t.get("bench", [])
	var u: Dictionary = w["players"].get(pid, {})
	var g: String = Ratings.position_group(str(u.get("position", "MC")))
	var li: int = lineup.find(pid)
	bench.erase(pid)
	if status == "titular":
		if li < 0:
			var swap: int = -1
			var worst: int = 999
			for i: int in lineup.size():
				var q: Dictionary = w["players"].get(str(lineup[i]), {})
				var gq: String = Ratings.position_group(str(q.get("position", "")))
				if gq == g and int(q.get("overall", 0)) < worst:
					worst = int(q.get("overall", 0))
					swap = i
			if swap < 0:
				if lineup.size() < 11:
					lineup.append(pid)
				else:
					swap = lineup.size() - 1
			if swap >= 0:
				bench.push_front(lineup[swap])
				lineup[swap] = pid
	else:
		if li >= 0:
			var best: int = -1
			var bv: int = -1
			for j: int in bench.size():
				var b: Dictionary = w["players"].get(str(bench[j]), {})
				if int(b.get("injury_weeks", 0)) > 0 or int(b.get("suspended", 0)) > 0:
					continue
				var v: int = int(b.get("overall", 0)) - (0 if Ratings.position_group(str(b.get("position", ""))) == g else 10)
				if v > bv:
					bv = v
					best = j
			if best >= 0:
				lineup[li] = bench[best]
				bench.remove_at(best)
			else:
				lineup.remove_at(li)
		if status == "reserva":
			bench.push_front(pid)
	while bench.size() > 9:
		bench.pop_back()
	t["lineup"] = lineup
	t["bench"] = bench
	if not is_nat:
		t["dirty"] = false


## Contextos (casa, fora) para o simulador/partida com o usuário escalado conforme o status.
static func _contexts(c: Dictionary, fx: Dictionary, status: String) -> Array:
	var w: Dictionary = GameData.world
	var pid: String = str(c["player_id"])
	var p: Dictionary = player(c)
	match str(fx["src"]):
		"youth":
			var club: String = str(c["club_id"])
			var hc: Dictionary = CareerYouth.team_ctx(w, str(fx["home"]), p if str(fx["home"]) == club else {}, status)
			var ac: Dictionary = CareerYouth.team_ctx(w, str(fx["away"]), p if str(fx["away"]) == club else {}, status)
			return [hc, ac]
		"youth_nat":
			var nat: String = str(p.get("nationality", ""))
			var lvl: String = str(fx.get("level", "Sub-17"))
			var h2: Dictionary = CareerNational.youth_ctx(c, w, str(fx["home"]), lvl, p if str(fx["home"]) == nat else {}, status)
			var a2: Dictionary = CareerNational.youth_ctx(c, w, str(fx["away"]), lvl, p if str(fx["away"]) == nat else {}, status)
			return [h2, a2]
	apply_world_lineup(w, str(fx["team_id"]), pid, status)
	return [CompetitionRunner.team_context(w, str(fx["home"])), CompetitionRunner.team_context(w, str(fx["away"]))]


## Simula uma partida do usuário (MatchSimulator com as estatísticas dele) e aplica o resultado.
static func simulate_fixture(c: Dictionary, fx: Dictionary) -> Dictionary:
	var st: Dictionary = status_for(c, fx)
	var ctx: Array = _contexts(c, fx, str(st["status"]))
	var rng: RandomNumberGenerator = RngUtil.make("%s|ufx|%s|%d" % [c["seed"], str(fx["ref"]), int(GameData.world["abs_week"])])
	var decisive: bool = bool(fx.get("decisive", false)) and str(fx.get("tie_rule", "")) == "penalties"
	var agg: Array = fx.get("agg_before", [0, 0])
	var opts: Dictionary = {"neutral": bool(fx.get("neutral", false)), "events": "all", "knockout": decisive,
		"agg_home_before": int(agg[0]), "agg_away_before": int(agg[1]), "user_player_id": str(c["player_id"])}
	var res: Dictionary = MatchSimulator.simulate(ctx[0], ctx[1], rng, opts)
	return apply_result(c, fx, res, false, str(st["status"]))


## MatchConfig da partida 3D do usuário (single_player, banco conforme a confiança, duração das opções da carreira).
## Guarda a partida em GameState.session.career_fixture para o hub aplicar o resultado na volta.
static func prepare_match(c: Dictionary, fx: Dictionary) -> Dictionary:
	var st: Dictionary = status_for(c, fx)
	var status: String = str(st["status"])
	var ctx: Array = _contexts(c, fx, status)
	var p: Dictionary = player(c)
	var opts: Dictionary = c.get("options", {})
	var half: float = clampf(float(opts.get("half_minutes", 5.0)), 1.0, 45.0)
	var rng: RandomNumberGenerator = RngUtil.make("%s|sub|%s" % [c["seed"], str(fx["ref"])])
	var sub_min: float = CareerCoach.sub_minute(c, rng) if status == "reserva" else -1.0
	var ov: Dictionary = {"control_mode": "single_player", "user_side": str(fx["side"]), "user_player_id": str(c["player_id"]),
		"user_on_bench": status == "reserva", "user_sub_minute": sub_min, "user_sub_chance": 1.0 if sub_min >= 0.0 else 0.0,
		"user_model_id": int(p.get("appearance", {}).get("model_id", 1)), "half_minutes": half, "extra_half_minutes": half * 0.5,
		"difficulty": str(opts.get("difficulty", "semi")), "career_player": true, "year": CompetitionRunner.current_year(GameData.world),
		"extensions": ["res://scripts/career/player/match_coach_link.gd"], "coach_name": CareerCoach.coach_name(c),
		"user_status": status}
	var cfg: Dictionary
	if str(fx["src"]) == "world":
		ov["home_squad"] = ctx[0]["players"]
		ov["away_squad"] = ctx[1]["players"]
		ov["home_formation"] = ctx[0]["formation"]
		ov["away_formation"] = ctx[1]["formation"]
		cfg = CompetitionRunner.match_config(GameData.world, str(fx["ref"]), ov)
	else:
		var youth: bool = str(fx["src"]) == "youth"
		ov["home_squad"] = ctx[0]["players"]
		ov["away_squad"] = ctx[1]["players"]
		ov["competition_name"] = str(fx["comp_name"])
		ov["stage_name"] = str(fx["round_name"])
		ov["is_youth"] = true
		var host: String = str(fx["home"])
		ov["stadium"] = {"name": ("CT do %s" % CompetitionRunner.team_name(host)) if youth else "Estádio Nacional da Base",
			"type": "estadio_pequeno", "capacity": 3000 if youth else 12000}
		ov["extra_time"] = false
		ov["penalties"] = false
		cfg = GameState.build_match_config(str(fx["home"]), str(fx["away"]), ov)
	GameState.pending_match = cfg
	GameState.session["career_fixture"] = fx.duplicate(true)
	GameState.session["career_fixture"]["status"] = status
	GameState.session.erase("coach_replies")
	GameState.last_match_result = {}
	GameState.return_scene = ROUTES["hub"]
	return cfg


## Na volta da partida 3D: aplica o resultado guardado (abandonada => simula). Retorna o relatório ou {}.
static func resolve_returned_match(c: Dictionary) -> Dictionary:
	var fx: Dictionary = GameState.session.get("career_fixture", {})
	if fx.is_empty():
		return {}
	GameState.session.erase("career_fixture")
	var r: Dictionary = GameState.last_match_result
	if r.is_empty() or bool(r.get("abandoned", false)):
		return simulate_fixture(c, fx)
	return apply_result(c, fx, r, true, str(fx.get("status", "titular")))


## Aplica o resultado de uma partida do usuário (3D ou simulada): registra no world/base/seleção de base,
## estatísticas da temporada, XP, forma, confiança, reputação e mensagens do técnico.
static func apply_result(c: Dictionary, fx: Dictionary, res: Dictionary, played_3d: bool, status: String = "titular") -> Dictionary:
	var w: Dictionary = GameData.world
	var p: Dictionary = player(c)
	var pid: String = str(c["player_id"])
	var hg: int = int(res.get("home_goals", 0))
	var ag: int = int(res.get("away_goals", 0))
	match str(fx["src"]):
		"world":
			CompetitionRunner.record_result(w, str(fx["ref"]), res)
			var inst: String = str(fx["ref"]).split("|")[0]
			var ca: Dictionary = c.get("comp_apps", {})
			ca[inst] = int(ca.get(inst, 0)) + 1
			c["comp_apps"] = ca
		"youth":
			var idx: int = int(str(fx["ref"]).split("|")[1])
			CareerYouth.add_result(c, c["youth"]["fixtures"][idx], hg, ag)
		"youth_nat":
			var nid: String = str(fx["ref"]).substr(2)
			for f: Variant in c.get("national", {}).get("fixtures", []):
				if str((f as Dictionary)["id"]) == nid:
					(f as Dictionary)["hg"] = hg
					(f as Dictionary)["ag"] = ag
	var up: Dictionary = res.get("user_player", {})
	var minutes: int = int(up.get("minutes", 0))
	var ps: Dictionary = res.get("player_stats", {}).get(pid, {})
	if minutes <= 0 and res.get("minutes", {}) is Dictionary:
		minutes = int((res.get("minutes", {}) as Dictionary).get(pid, 0)) if (res.get("ratings", {}) as Dictionary).has(pid) else 0
	var rating: float = float(up.get("rating", res.get("ratings", {}).get(pid, 6.0))) if minutes > 0 else 0.0
	var goals: int = int(up.get("goals", 0))
	var assists: int = int(up.get("assists", 0))
	if minutes > 0 and goals == 0 and assists == 0 and not ps.is_empty():
		goals = int(ps.get("goals", 0))
		assists = int(ps.get("assists", 0))
	var side: String = str(fx["side"])
	var gf: int = hg if side == "home" else ag
	var ga: int = ag if side == "home" else hg
	var s: Dictionary = c["season"]
	var national: bool = bool(fx.get("is_national", false)) or w["nations"].has(str(fx.get("team_id", "")))
	if not national:
		s["team_games"] = int(s["team_games"]) + 1
	var report: Dictionary = {"fixture": fx, "home_goals": hg, "away_goals": ag, "minutes": minutes, "rating": snappedf(rating, 0.1),
		"goals": goals, "assists": assists, "status": status, "played_3d": played_3d, "xp": 0, "trust": 0.0}
	if minutes > 0:
		s["apps"] = int(s["apps"]) + 1
		if status == "titular":
			s["starts"] = int(s["starts"]) + 1
		s["goals"] = int(s["goals"]) + goals
		s["assists"] = int(s["assists"]) + assists
		s["rating_sum"] = float(s["rating_sum"]) + rating
		s["minutes"] = int(s["minutes"]) + minutes
		if gf > ga:
			s["wins"] = int(s["wins"]) + 1
		elif gf == ga:
			s["draws"] = int(s["draws"]) + 1
		else:
			s["losses"] = int(s["losses"]) + 1
		if ga == 0 and minutes >= 60 and Ratings.position_group(str(p.get("position", ""))) in ["GK", "DEF"]:
			s["clean_sheets"] = int(s["clean_sheets"]) + 1
		var best: bool = true
		for k: Variant in res.get("ratings", {}):
			if float(res["ratings"][k]) > rating + 0.001:
				best = false
				break
		if best and rating >= 7.0:
			s["motm"] = int(s["motm"]) + 1
		var kind: String = str(fx.get("kind", "league"))
		if national and str(fx["src"]) == "world":
			kind = "world_cup" if str(fx.get("def_id", "")) == "WC" else ("qualifier" if kind == "qualifier" else kind)
		var xp: int = Progression.match_xp(p, minutes, rating, goals, assists, kind, ga == 0)
		Progression.add_xp(p, xp)
		report["xp"] = xp
		if str(fx["src"]) != "world":
			p["form"] = clampi(int(p.get("form", 60)) + roundi((rating - 6.4) * 5.0), 20, 99)
		var rep_w: float = {"youth": 0.25, "friendly": 0.3, "league": 0.6, "cup": 0.7, "continental": 1.0, "qualifier": 1.0,
			"world_cup": 1.6, "nations_cup": 1.3}.get(kind, 0.6)
		c["reputation"] = clampf(float(c.get("reputation", 5)) + (rating - 6.4) * 0.8 * rep_w + float(goals) * 0.3 * rep_w, 0.0, 100.0)
	if national:
		var nat: Dictionary = c["national"]
		var lvl: String = str(fx.get("level", "")) if str(fx["src"]) == "youth_nat" else "Principal"
		if minutes > 0:
			nat["caps"][lvl] = int(nat["caps"].get(lvl, 0)) + 1
			nat["goals"][lvl] = int(nat["goals"].get(lvl, 0)) + goals
	else:
		var dt: float = CareerCoach.match_delta(rating, minutes, status)
		CareerCoach.add_trust(c, dt)
		report["trust"] = dt
		var nm: String = player_name(c)
		if minutes >= 30 and rating >= 7.8:
			CareerCoach.add_message(c, "great_match", {"name": nm, "rating": rating})
		elif minutes >= 30 and rating <= 5.6:
			CareerCoach.add_message(c, "bad_match", {"name": nm, "rating": rating})
	# respostas dadas ao técnico durante a partida (MatchCoachLink)
	for d: Variant in GameState.session.get("coach_replies", []):
		CareerCoach.add_trust(c, float(d))
	GameState.session.erase("coach_replies")
	if int(p.get("injury_weeks", 0)) > 0 and not national:
		CareerCoach.add_message(c, "injury", {"name": player_name(c)})
		add_log(c, "Lesão: %d semana(s) fora." % int(p["injury_weeks"]))
	c["last_match"] = {"home": str(fx["home"]), "away": str(fx["away"]), "home_goals": hg, "away_goals": ag, "comp": str(fx["comp_name"]),
		"rating": snappedf(rating, 0.1), "minutes": minutes, "goals": goals, "assists": assists, "status": status,
		"week": int(w["abs_week"]), "xp": int(report["xp"])}
	add_log(c, "%s %d x %d %s — %s" % [str(fx["home_name"]), hg, ag, str(fx["away_name"]),
		("nota %.1f, %d min" % [rating, minutes]) if minutes > 0 else ("no banco" if status == "reserva" else "não relacionado")])
	refresh_summary(c)
	return report


# ============================================================================================ treino

static func training_done(c: Dictionary) -> bool:
	return bool(c.get("week", {}).get("trained", false))


## Registra o treino da semana (desempenho 0..1 do minijogo 3D ou simulado). 1 treino por semana.
static func train(c: Dictionary, drill: String, score01: float) -> Dictionary:
	if training_done(c) or not is_active(c):
		return {}
	var p: Dictionary = player(c)
	var rng: RandomNumberGenerator = RngUtil.make("%s|train|%d|%s" % [c["seed"], int(GameData.world["abs_week"]), drill])
	var r: Dictionary = TrainingGrades.apply(p, drill, score01, rng)
	CareerCoach.add_trust(c, float(r["trust"]))
	var wk: Dictionary = c["week"]
	wk["trained"] = true
	wk["missed"] = 0
	wk["training"] = r
	var tl: Array = c.get("training_log", [])
	tl.push_front({"drill": drill, "grade": str(r["grade"]), "score10": float(r["score10"]), "xp": int(r["xp"]),
		"week": int(GameData.world["abs_week"])})
	while tl.size() > 24:
		tl.pop_back()
	c["training_log"] = tl
	var s: Dictionary = c["season"]
	s["trainings"] = int(s["trainings"]) + 1
	s["training_sum"] = float(s["training_sum"]) + float(r["score10"])
	if str(r["grade"]) == "S" or (str(r["grade"]) == "A" and int(c.get("msg_seq", 0)) % 3 == 0):
		CareerCoach.add_message(c, "training_top", {"name": player_name(c), "grade": r["grade"]})
	elif str(r["grade"]) == "D":
		CareerCoach.add_message(c, "training_bad", {"name": player_name(c), "grade": r["grade"]})
	add_log(c, "Treino de %s: nota %s (+%d XP)%s" % [str(TrainingGrades.get_def(drill).get("name", drill)), r["grade"], int(r["xp"]),
		(" · +1 %s" % str(r["attr"])) if str(r["attr"]) != "" else ""])
	return r


static func simulate_training(c: Dictionary, drill: String = "") -> Dictionary:
	var p: Dictionary = player(c)
	if drill == "":
		var ds: Array[Dictionary] = TrainingGrades.drills_for(str(p.get("position", "MC")))
		drill = str(ds[int(GameData.world["abs_week"]) % ds.size()]["id"])
	var rng: RandomNumberGenerator = RngUtil.make("%s|simtrain|%d" % [c["seed"], int(GameData.world["abs_week"])])
	return train(c, drill, TrainingGrades.simulated_score(p, drill, rng))


# ============================================================================================ fim de semana

## Termina a semana: simula as partidas pendentes do usuário, o resto do mundo e processa a semana nova.
static func finish_week(c: Dictionary) -> Dictionary:
	if not is_active(c):
		return {}
	var w: Dictionary = GameData.world
	var reports: Array = []
	for fx: Dictionary in pending_fixtures(c):
		reports.append(simulate_fixture(c, fx))
	var aw: int = int(w["abs_week"])
	if str(c["phase"]) == "youth":
		CareerYouth.simulate_others(c, w, aw)
	if not training_done(c):
		var wk0: Dictionary = c["week"]
		wk0["missed"] = int(wk0.get("missed", 0)) + 1
		CareerCoach.add_trust(c, -1.0)
		if int(wk0["missed"]) == 2:
			CareerCoach.add_message(c, "no_training", {"name": player_name(c)})
	var p: Dictionary = player(c)
	CareerNational.update_senior_force(c, w, p)
	var old_year: int = CompetitionRunner.current_year(w)
	var was_called: bool = CompetitionRunner.is_called_up(w, str(c["player_id"]))
	var sm: Dictionary = CompetitionRunner.advance_week(w, {"track_teams": [str(c["club_id"])]})
	var out: Dictionary = {"matches": reports, "world": sm, "events": []}
	_post_week(c, old_year, was_called, out)
	return out


static func _event(out: Dictionary, kind: String, text: String, extra: Dictionary = {}) -> void:
	var e: Dictionary = {"kind": kind, "text": text}
	e.merge(extra, true)
	(out["events"] as Array).append(e)


static func _post_week(c: Dictionary, old_year: int, was_called: bool, out: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var p: Dictionary = player(c)
	var y: int = CompetitionRunner.current_year(w)
	c["week"] = {"abs": int(w["abs_week"]), "trained": false, "missed": int(c.get("week", {}).get("missed", 0))}
	if y != old_year:
		_new_year(c, old_year, out)
		if not is_active(c):
			return
		p = player(c)
	# base: campeão / proposta profissional
	if str(c["phase"]) == "youth":
		if CareerYouth.check_finished(c):
			var champ: String = str(c["youth"]["champion"])
			if champ == str(c["club_id"]):
				_add_trophy(c, "youth-%d" % int(c["youth"]["year"]), CareerYouth.comp_name(c), champ, int(c["youth"]["year"]), out)
		var made: Array = CareerMarket.check_pro_offers(c, w, p)
		if not made.is_empty():
			_event(out, "offer", "Você recebeu %d proposta(s) de contrato profissional!" % made.size())
			add_log(c, "Propostas de contrato profissional: %d." % made.size())
	else:
		CareerMarket.check_loan_return(c, w)
		CareerMarket.check_free_agent_autosign(c, w)
		var nw: Array = CareerMarket.weekly_offers(c, w, p)
		for o: Variant in nw:
			var od: Dictionary = o
			_event(out, "offer", "%s: %s" % [CareerMarket.KIND_NAMES.get(str(od["kind"]), "Proposta"), CompetitionRunner.team_name(str(od["team_id"]))])
	# seleção
	var called: bool = CompetitionRunner.is_called_up(w, str(c["player_id"]))
	var nat: Dictionary = c["national"]
	nat["senior_called"] = called
	if called and not was_called:
		nat["level"] = "Principal"
		CareerCoach.add_message(c, "called_up", {"name": player_name(c)})
		_event(out, "call_up", "Convocado para a Seleção %s principal!" % str(GameData.get_country(str(p.get("nationality", ""))).get("adjective", "")).capitalize())
		add_log(c, "Convocação para a seleção principal.")
		c["reputation"] = clampf(float(c["reputation"]) + 2.0, 0.0, 100.0)
	if CareerNational.youth_call_up(c, w, p, int(w["abs_week"])):
		_event(out, "call_up", "Convocado para a Seleção %s!" % str(nat["level"]))
		add_log(c, "Convocação para a seleção %s." % str(nat["level"]))
		CareerCoach.add_message(c, "called_up", {"name": player_name(c)})
	_check_trophies(c, out)
	_check_awards(c, out)
	# prévia da escalação do próximo jogo (mensagem quando muda)
	var nf: Dictionary = next_fixture(c)
	if not nf.is_empty() and str(nf.get("src", "")) != "youth_nat":
		var st: Dictionary = status_for(c, nf)
		var last: String = str(c.get("selection", {}).get("status", ""))
		if str(st["status"]) != last:
			var kind: String = {"titular": "starter", "reserva": "bench", "fora": "dropped"}[str(st["status"])]
			if last != "" or kind != "starter":
				CareerCoach.add_message(c, kind, {"name": player_name(c)})
		c["selection"] = st
	c["reputation"] = clampf(float(c.get("reputation", 5)) - 0.05, 0.0, 100.0)
	refresh_summary(c)
	if bool(c.get("options", {}).get("autosave", true)) and SaveSystem.autosave_enabled:
		SaveSystem.autosave()


## Virada do ano civil: arquiva a temporada, envelhece (só dados), declínio, aposentadoria, contrato, base.
static func _new_year(c: Dictionary, old_year: int, out: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var p: Dictionary = player(c)
	var y: int = CompetitionRunner.current_year(w)
	archive_season(c, old_year)
	c["season"] = _empty_season(y)
	p["age"] = y - int(p.get("birth_year", y - 15))
	var rng: RandomNumberGenerator = RngUtil.make("%s|age|%d" % [c["seed"], y])
	if int(p["age"]) >= 30:
		var lost: int = Progression.age_decline(p, rng)
		Progression.refresh_derived(p)
		if lost > 0:
			_event(out, "aging", "A idade pesa: -%d pontos de atributos físicos." % lost)
	if str(c["phase"]) == "pro":
		var age: int = int(p["age"]) + (-1 if str(p.get("position", "")) == "GOL" else 0)
		if age >= FORCED_RETIRE_AGE or (age >= 36 and int(p.get("overall", 60)) < 55):
			retire(c, "Aposentadoria aos %d anos" % int(p["age"]))
			_event(out, "retired", "Fim de carreira: você pendurou as chuteiras.")
			return
		if age >= 33:
			CareerCoach.add_message(c, "retirement", {"name": player_name(c)})
		if CareerMarket.check_contract_expiry(c, w, p):
			_event(out, "free", "Seu contrato acabou: você está livre no mercado.")
	else:
		if int(p["age"]) >= 19:
			# ignorou as propostas: assina com o clube formador
			var made: Array = CareerMarket.check_pro_offers(c, w, p, true)
			var oid: String = ""
			for o: Variant in CareerMarket.open_offers(c):
				if str((o as Dictionary)["kind"]) == "profissional":
					oid = str((o as Dictionary)["id"])
			if oid == "" and not made.is_empty():
				oid = str((made[0] as Dictionary)["id"])
			if oid != "":
				CareerMarket.accept(c, w, oid)
		if str(c["phase"]) == "youth":
			CareerYouth.new_season(c, w, y)
			var cat: String = str(c["youth"]["category"])
			_event(out, "youth", "Nova temporada na base: %s." % cat)
			add_log(c, "Nova temporada na base (%s)." % cat)


static func archive_season(c: Dictionary, year: int) -> void:
	var s: Dictionary = c.get("season", {})
	if int(s.get("apps", 0)) == 0 and int(s.get("trainings", 0)) == 0:
		return
	var hist: Dictionary = c["history"]
	var row: Dictionary = s.duplicate()
	row["year"] = year
	row["team_id"] = str(c.get("club_id", ""))
	row["phase"] = str(c.get("phase", ""))
	row["category"] = str(c.get("youth", {}).get("category", "")) if str(c.get("phase", "")) == "youth" else "Profissional"
	row["avg_rating"] = snappedf(float(s.get("rating_sum", 0.0)) / float(s["apps"]), 0.01) if int(s.get("apps", 0)) > 0 else 0.0
	row["overall"] = int(player(c).get("overall", 0))
	(hist["seasons"] as Array).append(row)


## Totais da carreira (todas as temporadas arquivadas + a atual).
static func totals(c: Dictionary) -> Dictionary:
	var t: Dictionary = _empty_season(0)
	var rows: Array = (c.get("history", {}).get("seasons", []) as Array).duplicate()
	rows.append(c.get("season", {}))
	for r: Variant in rows:
		var rd: Dictionary = r
		for k: String in ["apps", "starts", "goals", "assists", "minutes", "wins", "draws", "losses", "clean_sheets", "motm", "trainings"]:
			t[k] = int(t[k]) + int(rd.get(k, 0))
		t["rating_sum"] = float(t["rating_sum"]) + float(rd.get("rating_sum", 0.0))
	t["avg_rating"] = snappedf(float(t["rating_sum"]) / float(t["apps"]), 0.01) if int(t["apps"]) > 0 else 0.0
	return t


# ============================================================================================ troféus / prêmios

static func _add_trophy(c: Dictionary, id: String, name: String, team: String, year: int, out: Dictionary) -> void:
	var hist: Dictionary = c["history"]
	if id in hist["trophy_ids"]:
		return
	(hist["trophy_ids"] as Array).append(id)
	(hist["trophies"] as Array).append({"id": id, "name": name, "team_id": team, "year": year})
	c["reputation"] = clampf(float(c.get("reputation", 5)) + 5.0, 0.0, 100.0)
	var ct: Dictionary = player(c).get("career_totals", {})
	ct["titles"] = int(ct.get("titles", 0)) + 1
	player(c)["career_totals"] = ct
	_event(out, "trophy", "CAMPEÃO! %s" % name, {"comp": name, "team_id": team})
	add_log(c, "Título: %s (%d)." % [name, year])
	var flags: Dictionary = c.get("flags", {})
	flags["trophy"] = {"name": name, "team_id": team, "year": year}
	c["flags"] = flags


static func _check_trophies(c: Dictionary, out: Dictionary) -> void:
	var w: Dictionary = GameData.world
	var ca: Dictionary = c.get("comp_apps", {})
	for inst: Variant in w["comps"]:
		var comp: Dictionary = w["comps"][inst]
		if str(comp.get("status", "")) != "finished" or int(ca.get(str(inst), 0)) <= 0:
			continue
		var champ: String = str(comp.get("champion", ""))
		var mine: Array = [str(c["club_id"]), str(c.get("parent_club_id", "")), str(player(c).get("nationality", ""))]
		if champ != "" and champ in mine:
			_add_trophy(c, str(inst), "%s %s" % [str(comp["name"]), str(comp["season"])], champ, int(comp.get("year", 0)), out)


## Prêmios do fim da edição da liga do clube: Chuteira de Ouro, Melhor Assistente, Melhor Jogador, Jogador Jovem.
static func _check_awards(c: Dictionary, out: Dictionary) -> void:
	if str(c["phase"]) != "pro":
		return
	var w: Dictionary = GameData.world
	var lid: String = str(GameData.get_team(str(c["club_id"])).get("league_id", ""))
	var inst: String = CompetitionRunner.edition_id(w, lid)
	var comp: Dictionary = w["comps"].get(inst, {})
	var hist: Dictionary = c["history"]
	if comp.is_empty() or str(comp.get("status", "")) != "finished" or inst in hist["award_ids"]:
		return
	(hist["award_ids"] as Array).append(inst)
	if int(c.get("comp_apps", {}).get(inst, 0)) <= 0:
		return
	var res: Dictionary = league_awards(w, inst)
	var pid: String = str(c["player_id"])
	for k: String in ["golden_boot", "top_assists", "best_player", "young_player"]:
		if str(res.get(k, {}).get("player_id", "")) == pid:
			var nm: String = AWARD_NAMES[k]
			(hist["awards"] as Array).append({"id": k, "name": nm, "comp": "%s %s" % [comp["name"], comp["season"]],
				"year": int(comp.get("year", 0)), "value": res[k].get("value", 0)})
			c["reputation"] = clampf(float(c["reputation"]) + 6.0, 0.0, 100.0)
			_event(out, "award", "Prêmio: %s (%s)!" % [nm, str(comp["name"])])
			add_log(c, "Prêmio: %s." % nm)


const AWARD_NAMES: Dictionary = {"golden_boot": "Chuteira de Ouro", "top_assists": "Melhor Assistente",
	"best_player": "Melhor Jogador", "young_player": "Jogador Jovem"}


## Vencedores dos prêmios de uma edição de liga: {golden_boot, top_assists, best_player, young_player} → {player_id, value}.
static func league_awards(w: Dictionary, inst: String) -> Dictionary:
	var comp: Dictionary = w["comps"].get(inst, {})
	var out: Dictionary = {}
	if comp.is_empty():
		return out
	var sc: Dictionary = comp.get("scorers", {})
	var bg: String = ""
	var bgv: int = 0
	var ba: String = ""
	var bav: int = 0
	for pid: Variant in sc:
		var e: Array = sc[pid]
		if int(e[0]) > bgv:
			bgv = int(e[0])
			bg = str(pid)
		if int(e[1]) > bav:
			bav = int(e[1])
			ba = str(pid)
	if bg != "":
		out["golden_boot"] = {"player_id": bg, "value": bgv}
	if ba != "":
		out["top_assists"] = {"player_id": ba, "value": bav}
	var year: int = int(comp.get("year", CompetitionRunner.current_year(w)))
	var best: String = ""
	var bv: float = 0.0
	var young: String = ""
	var yv: float = 0.0
	for tid: Variant in comp.get("teams", []):
		for p: Dictionary in CompetitionRunner.team_squad(w, str(tid)):
			var st: Dictionary = CompetitionRunner.player_season_stats(p, year)
			if int(st["apps"]) < 10:
				continue
			var avg: float = float(st["avg_rating"]) + float(st["goals"]) * 0.01
			if avg > bv:
				bv = avg
				best = str(p["id"])
			if int(p.get("age", 30)) <= 21 and avg > yv:
				yv = avg
				young = str(p["id"])
	if best != "":
		out["best_player"] = {"player_id": best, "value": snappedf(bv, 0.01)}
	if young != "":
		out["young_player"] = {"player_id": young, "value": snappedf(yv, 0.01)}
	return out


# ============================================================================================ aposentadoria

static func can_retire(c: Dictionary) -> Dictionary:
	if not is_active(c):
		return {"ok": false, "reason": "Carreira encerrada"}
	if str(c["phase"]) != "pro":
		return {"ok": false, "reason": "Ainda na base: primeiro chegue ao profissional."}
	if int(player(c).get("age", 15)) < RETIRE_MIN_AGE:
		return {"ok": false, "reason": "Só é possível se aposentar a partir dos %d anos." % RETIRE_MIN_AGE}
	return {"ok": true, "reason": ""}


## Encerra a carreira: arquiva a temporada, tira o jogador do world (nenhum elenco fica com ele) e guarda o retrato final.
static func retire(c: Dictionary, reason: String = "Aposentadoria") -> Dictionary:
	var w: Dictionary = GameData.world
	var p: Dictionary = player(c)
	var y: int = CompetitionRunner.current_year(w) if GameData.has_world() else 0
	archive_season(c, y)
	c["season"] = _empty_season(y)
	var snap: Dictionary = p.duplicate(true)
	c["retired"] = {"year": y, "age": int(p.get("age", 0)), "reason": reason, "overall": int(p.get("overall", 0)),
		"totals": totals(c), "player": snap}
	var hist: Dictionary = c["history"]
	var clubs: Array = hist.get("clubs", [])
	if not clubs.is_empty() and int((clubs[clubs.size() - 1] as Dictionary).get("to", 0)) == 0:
		(clubs[clubs.size() - 1] as Dictionary)["to"] = y
	if GameData.has_world():
		CompetitionRunner.remove_player(w, str(c["player_id"]))
		for cid: Variant in w["nations"]:
			(w["nations"][cid]["force"] as Array).erase(str(c["player_id"]))
		CompetitionRunner.set_user(w, "", "")
	c["phase"] = "retired"
	add_log(c, "%s se aposenta aos %d anos." % [str(snap.get("display_name", "")), int(snap.get("age", 0))])
	refresh_summary(c)
	return c["retired"]


# ============================================================================================ salvar / carregar

static func save(slot: int) -> bool:
	return SaveSystem.save_career(slot)


## Carrega um slot (JSON + world). true se for uma carreira de jogador válida.
static func load_slot(slot: int) -> bool:
	if not SaveSystem.load_career(slot):
		return false
	GameState.career = migrate(GameState.career)
	return str(GameState.career.get("kind", "")) == "player" and (GameData.has_world() or str(GameState.career.get("phase", "")) == "retired")


## Migração do Dictionary da carreira (versões antigas ganham as chaves novas).
static func migrate(c: Dictionary) -> Dictionary:
	var v: int = int(c.get("version", 0))
	if v < 1:
		for k: String in ["messages", "offers", "log"]:
			if not c.has(k):
				c[k] = []
		if not c.has("options"):
			c["options"] = default_options()
		if not c.has("history"):
			c["history"] = {"seasons": [], "clubs": [], "awards": [], "trophies": [], "trophy_ids": [], "award_ids": []}
		if not c.has("national"):
			c["national"] = {"level": "", "youth_called": false, "senior_called": false, "caps": {}, "goals": {}, "fixtures": []}
		if not c.has("comp_apps"):
			c["comp_apps"] = {}
		c["kind"] = str(c.get("kind", "player"))
	c["version"] = VERSION
	var o: Dictionary = c.get("options", {})
	for k2: Variant in default_options():
		if not o.has(k2):
			o[k2] = default_options()[k2]
	c["options"] = o
	return c


## Uma semana inteira no automático (treino simulado + partidas simuladas + avanço). Usado por "Simular semana".
static func auto_week(c: Dictionary, with_training: bool = true) -> Dictionary:
	if with_training and not training_done(c):
		simulate_training(c)
	return finish_week(c)


# ============================================================================================ calendário

## Agenda do usuário (para o calendário mensal): jogos do clube (passados e futuros), base, seleção de base,
## seleção principal convocada, treinos semanais (terça) e janelas de transferência.
## Cada item: {date ("AAAA-MM-DD"), abs_week, day, kind ("jogo"|"treino"|"transferencia"), team_id (adversário),
##   home, away, home_name, away_name, comp_name, played, home_goals, away_goals, result, src}
static func agenda(c: Dictionary, weeks_back: int = 30, weeks_ahead: int = 60) -> Array:
	var out: Array = []
	if not is_active(c):
		return out
	var w: Dictionary = GameData.world
	var base_year: int = int(w["base_year"])
	var aw: int = int(w["abs_week"])
	var club: String = str(c["club_id"])
	var seen: Dictionary = {}
	var add_fx := func(info: Dictionary, team: String, src: String) -> void:
		var key: String = "%s|%s" % [src, str(info.get("ref", ""))]
		if seen.has(key):
			return
		seen[key] = true
		var abs_w: int = int(info["abs_week"])
		if abs_w < aw - weeks_back or abs_w > aw + weeks_ahead:
			return
		var y: int = SeasonCalendar.year_of(base_year, abs_w)
		var d: Dictionary = SeasonCalendar.date_of(y, SeasonCalendar.week_of_year(abs_w), int(info["day"]))
		var played: bool = bool(info.get("played", false))
		var opp: String = str(info["away"]) if str(info["home"]) == team else str(info["home"])
		out.append({"date": "%04d-%02d-%02d" % [int(d["year"]), int(d["month"]), int(d["day"])], "abs_week": abs_w,
			"day": int(info["day"]), "kind": "jogo", "team_id": opp, "home": str(info["home"]), "away": str(info["away"]),
			"home_name": str(info.get("home_name", CompetitionRunner.team_name(str(info["home"])))),
			"away_name": str(info.get("away_name", CompetitionRunner.team_name(str(info["away"])))),
			"comp_name": str(info.get("comp_name", "")), "played": played, "home_goals": int(info.get("home_goals", -1)),
			"away_goals": int(info.get("away_goals", -1)),
			"result": ("%d-%d" % [int(info["home_goals"]), int(info["away_goals"])]) if played else "", "src": src})
	if str(c["phase"]) == "youth":
		var yfx: Array = c.get("youth", {}).get("fixtures", [])
		for i: int in yfx.size():
			var f: Dictionary = yfx[i]
			if str(f["h"]) == club or str(f["a"]) == club:
				add_fx.call({"ref": "Y%d" % i, "abs_week": int(f["w"]), "day": int(f["d"]), "home": str(f["h"]), "away": str(f["a"]),
					"comp_name": CareerYouth.comp_name(c), "played": int(f["hg"]) >= 0, "home_goals": int(f["hg"]),
					"away_goals": int(f["ag"])}, club, "youth")
	else:
		for info: Variant in CompetitionRunner.team_results(w, club, 80):
			add_fx.call(info, club, "world")
		for info2: Variant in CompetitionRunner.team_fixtures(w, club, 80, weeks_ahead):
			add_fx.call(info2, club, "world")
	var nat: String = str(player(c).get("nationality", ""))
	for f2: Variant in c.get("national", {}).get("fixtures", []):
		var fd: Dictionary = f2
		add_fx.call({"ref": str(fd["id"]), "abs_week": int(fd["w"]), "day": int(fd["d"]), "home": str(fd["h"]), "away": str(fd["a"]),
			"comp_name": str(fd["comp"]), "played": int(fd["hg"]) >= 0, "home_goals": int(fd["hg"]), "away_goals": int(fd["ag"])},
			nat, "youth_nat")
	if CompetitionRunner.is_called_up(w, str(c["player_id"])):
		for info3: Variant in CompetitionRunner.team_fixtures(w, nat, 4, 3):
			add_fx.call(info3, nat, "world")
	# treinos (terça) e janelas de transferência
	for k: int in range(-4, 9):
		var a2: int = aw + k
		var y2: int = SeasonCalendar.year_of(base_year, a2)
		var wk2: int = SeasonCalendar.week_of_year(a2)
		var d2: Dictionary = SeasonCalendar.date_of(y2, wk2, 1)
		var ds: String = "%04d-%02d-%02d" % [int(d2["year"]), int(d2["month"]), int(d2["day"])]
		out.append({"date": ds, "abs_week": a2, "day": 1, "kind": "treino", "team_id": "", "comp_name": "Treino no CT",
			"played": a2 < aw or (a2 == aw and training_done(c)), "result": "", "src": "train"})
	for wk3: int in [CareerMarket.WINDOWS[0][0], CareerMarket.WINDOWS[1][0]]:
		var y3: int = CompetitionRunner.current_year(w)
		var d3: Dictionary = SeasonCalendar.date_of(y3, int(wk3), 0)
		out.append({"date": "%04d-%02d-%02d" % [int(d3["year"]), int(d3["month"]), int(d3["day"])], "abs_week":
			SeasonCalendar.to_abs(base_year, y3, int(wk3)), "day": 0, "kind": "transferencia", "team_id": "",
			"comp_name": "Abre a janela de transferências", "played": false, "result": "", "src": "window"})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["abs_week"]) * 10 + int(a["day"]) < int(b["abs_week"]) * 10 + int(b["day"]))
	return out
