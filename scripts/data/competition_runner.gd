class_name CompetitionRunner
extends RefCounted
## Estado do "mundo" do futebol (Dictionary serializável em JSON) e motor de temporadas:
## cria o mundo, gera calendário, simula semanas, registra resultados, tabelas, mata-mata, acesso/rebaixamento,
## classificação continental, seleções (convocação, eliminatórias, Copa), artilharia e virada de temporada.
##
##   var world := CompetitionRunner.create_world("minha-seed", 2027)    # ~ alguns segundos (gera ~11 mil jogadores)
##   var nxt := CompetitionRunner.next_fixture(world, "BRA_RNC")       # próximo jogo do time
##   CompetitionRunner.record_result(world, nxt["ref"], match_result)  # resultado da partida jogada em 3D
##   var summary := CompetitionRunner.advance_week(world)              # simula todo o resto da semana e avança
##
## Formato do world: ver docs/HANDOFF.md (seção do agente de Dados). Tudo é Dictionary/Array/String/número/bool;
## chaves de Dictionary são sempre String. Para salvar: JsonUtil; para carregar: JsonUtil.normalize_numbers.
## Regra de ouro para quem usa: NUNCA guarde arrays tipados dentro do world (o JSON devolve Array comum).

const WORLD_VERSION := 1
const PRESIM_START_WEEK := 26
const HISTORY_KEEP := 40
const NEWS_KEEP := 80
const PRUNE_AFTER_WEEKS := 30
const NATIONAL_TOURNAMENTS: Array[String] = ["WC", "EURO", "COPA_AM"]


# ============================================================================================ criação

## Cria um mundo novo. options: {start_week: 0..51 (padrão 0 = janeiro), leagues: [ids] (subconjunto; padrão todas)}.
## As competições de calendário europeu da temporada em andamento são pré-simuladas desde julho do ano anterior.
static func create_world(seed: String, start_year: int, options: Dictionary = {}) -> Dictionary:
	var base_year: int = start_year - 1
	var world: Dictionary = {
		"version": WORLD_VERSION, "seed": seed, "start_year": start_year, "base_year": base_year,
		"abs_week": PRESIM_START_WEEK, "presim": true,
		"teams": {}, "players": {}, "managers": {}, "scouts": {}, "nations": {},
		"league_teams": {}, "comps": {}, "week_index": {}, "history": {}, "edition_of": {}, "applied": {},
		"injured": {}, "user": {"team_id": "", "player_id": ""}, "news": [],
		"counters": {"seq": 0}, "options": options.duplicate(true),
	}
	var only: Array = options.get("leagues", [])
	var team_ids: Array = []
	for l: Dictionary in GameData.all_leagues():
		var lid: String = str(l["id"])
		if not only.is_empty() and not lid in only:
			continue
		world["league_teams"][lid] = (l["teams"] as Array).duplicate()
		team_ids.append_array(l["teams"])
	if only.is_empty() or "BRA_1" in only or "BRA_2" in only:
		for t: Dictionary in GameData.all_teams():
			if str(t.get("league_id", "")) == "" and str(t.get("country_id", "")) == "BRA":
				team_ids.append(t["id"])
	for tid: Variant in team_ids:
		_add_team(world, GameData.get_team(str(tid)), start_year)
	for c: Dictionary in GameData.countries():
		var cid: String = str(c["id"])
		var mrng: RandomNumberGenerator = RngUtil.make("%s:coach:%s" % [seed, cid])
		var coach: Dictionary = SquadGenerator.generate_manager(mrng, "MGR-" + cid, cid, 4)
		coach["team_id"] = cid
		world["managers"][coach["id"]] = coach
		world["nations"][cid] = {"id": cid, "rating": float(c.get("national_team_rating", 65)), "squad": [], "squad_week": -99,
			"coach_id": coach["id"], "force": [], "exclude": [], "lineup": [], "bench": []}
	_start_week(world)
	var target: int = SeasonCalendar.WEEKS_PER_YEAR + clampi(int(options.get("start_week", 0)), 0, 51)
	while int(world["abs_week"]) < target:
		advance_week(world)
	world["presim"] = false
	world["news"] = []
	_news(world, "Bem-vindo à temporada %d!" % start_year)
	return world


static func _add_team(world: Dictionary, team: Dictionary, year: int) -> void:
	if team.is_empty():
		return
	var tid: String = str(team["id"])
	var squad: Array[Dictionary] = SquadGenerator.generate_squad(team, year, str(world["seed"]))
	var ids: Array = []
	for p: Dictionary in squad:
		world["players"][p["id"]] = p
		ids.append(p["id"])
	var rng: RandomNumberGenerator = RngUtil.make("%s:mgr:%s" % [world["seed"], tid])
	var mgr: Dictionary = SquadGenerator.generate_manager(rng, "MGR-" + tid, str(team.get("country_id", "BRA")), int(team.get("prestige", 2)))
	mgr["team_id"] = tid
	world["managers"][mgr["id"]] = mgr
	world["teams"][tid] = {"id": tid, "league_id": str(team.get("league_id", "")), "squad": ids, "lineup": [], "bench": [],
		"formation": mgr["formation"], "rating": float(team.get("rating", 60)), "manager_id": mgr["id"], "dirty": true,
		"youth": [], "trophies": [], "susp": []}


# ============================================================================================ consultas básicas

static func current_year(world: Dictionary) -> int:
	return SeasonCalendar.year_of(int(world["base_year"]), int(world["abs_week"]))


static func current_week(world: Dictionary) -> int:
	return SeasonCalendar.week_of_year(int(world["abs_week"]))


static func date_label(world: Dictionary) -> String:
	return SeasonCalendar.week_label(current_year(world), current_week(world))


static func get_player(world: Dictionary, pid: String) -> Dictionary:
	return world["players"].get(pid, {})


static func team_state(world: Dictionary, tid: String) -> Dictionary:
	return world["teams"].get(tid, {})


static func team_squad(world: Dictionary, tid: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var t: Dictionary = world["teams"].get(tid, {})
	for pid: Variant in t.get("squad", []):
		var p: Dictionary = world["players"].get(str(pid), {})
		if not p.is_empty():
			out.append(p)
	return out


static func team_name(id: String) -> String:
	var t: Dictionary = GameData.get_team(id)
	if not t.is_empty():
		return str(t["name"])
	var c: Dictionary = GameData.get_country(id)
	if not c.is_empty():
		return str(c["name"])
	return id


static func rating_of(world: Dictionary, id: String) -> float:
	if world["nations"].has(id):
		return float(world["nations"][id]["rating"])
	if world["teams"].has(id):
		return float(world["teams"][id]["rating"])
	return float(GameData.get_team(id).get("rating", 60))


static func _news(world: Dictionary, text: String) -> void:
	var n: Array = world["news"]
	n.append({"week": int(world["abs_week"]), "text": text})
	if n.size() > NEWS_KEEP:
		n.remove_at(0)


# ============================================================================================ elencos / escalação

## Escala os 11 + reservas para a formação. Retorna [xi_ids, bench_ids].
static func pick_lineup(players: Array, formation: String) -> Array:
	var avail: Array = []
	var hurt: Array = []
	for p: Dictionary in players:
		if int(p.get("injury_weeks", 0)) > 0 or int(p.get("suspended", 0)) > 0:
			hurt.append(p)
		else:
			avail.append(p)
	if avail.size() < 11:
		avail.append_array(hurt)
	var n: int = avail.size()
	var ids: Array[String] = []
	var ovr: Array[int] = []
	var nat: Array[String] = []
	var alts: Array = []
	var poly: Array[bool] = []
	for p2: Dictionary in avail:
		ids.append(str(p2["id"]))
		ovr.append(int(p2.get("overall", 50)))
		nat.append(str(p2.get("position", "MC")))
		alts.append(p2.get("alt_positions", []))
		poly.append("polivalente" in p2.get("traits", []))
	var used: Array[bool] = []
	used.resize(n)
	used.fill(false)
	var xi: Array = []
	for slot: Dictionary in Consts.formation_slots(formation):
		var role: String = str(slot["role"])
		var best: int = -1
		var bv: int = -999
		for i: int in n:
			if used[i]:
				continue
			var v: int = ovr[i]
			if nat[i] != role:
				if role in alts[i]:
					v -= 1
				else:
					var pen: int = Ratings.position_penalty(nat[i], role)
					v -= pen / 2 if poly[i] else pen
			if v > bv:
				bv = v
				best = i
		if best < 0:
			break
		used[best] = true
		xi.append(ids[best])
	var rest: Array[int] = []
	for i2: int in n:
		if not used[i2]:
			rest.append(i2)
	rest.sort_custom(func(a: int, b: int) -> bool: return ovr[a] > ovr[b])
	var bench: Array = []
	for i3: int in rest:
		if nat[i3] == "GOL":
			bench.append(ids[i3])
			break
	for i4: int in rest:
		if bench.size() >= 9:
			break
		if not ids[i4] in bench:
			bench.append(ids[i4])
	return [xi, bench]


static func refresh_lineup(world: Dictionary, tid: String) -> void:
	var t: Dictionary = world["teams"].get(tid, {})
	if t.is_empty():
		return
	var players: Array = team_squad(world, tid)
	var lb: Array = pick_lineup(players, str(t.get("formation", "4-4-2")))
	t["lineup"] = lb[0]
	t["bench"] = lb[1]
	var s: float = 0.0
	for pid: Variant in lb[0]:
		s += float(world["players"][pid].get("overall", 60))
	if (lb[0] as Array).size() > 0:
		t["rating"] = snappedf(s / float((lb[0] as Array).size()), 0.1)
	t["dirty"] = false


## Marca a escalação do time do jogador para recalcular. `healing` = voltou de lesão/suspensão (só importa se
## for bom o bastante para jogar). Se o jogador ficou indisponível e estava escalado, troca-o no lugar pelo
## melhor reserva do mesmo setor (barato); a escalação completa é refeita na virada da temporada.
static func _mark_dirty(world: Dictionary, pid: String, healing: bool = false) -> void:
	var p: Dictionary = world["players"].get(pid, {})
	var tid: String = str(p.get("team_id", ""))
	if not world["teams"].has(tid):
		return
	var t: Dictionary = world["teams"][tid]
	if bool(t.get("dirty", false)):
		return
	var lineup: Array = t["lineup"]
	var bench: Array = t["bench"]
	if healing:
		var worst: int = 999
		for q: Variant in lineup:
			worst = mini(worst, int(world["players"].get(str(q), {}).get("overall", 0)))
		if int(p.get("overall", 0)) >= worst - 4 or lineup.size() < 11:
			t["dirty"] = true
		elif not pid in bench and bench.size() < 9:
			bench.append(pid)
		return
	var li: int = lineup.find(pid)
	if li < 0:
		bench.erase(pid)
		return
	var g: String = Ratings.position_group(str(p.get("position", "MC")))
	var best: int = -1
	var bv: int = -1
	for i: int in bench.size():
		var b: Dictionary = world["players"].get(str(bench[i]), {})
		if b.is_empty() or int(b.get("injury_weeks", 0)) > 0 or int(b.get("suspended", 0)) > 0:
			continue
		var v: int = int(b.get("overall", 0)) - (0 if Ratings.position_group(str(b.get("position", ""))) == g else 8)
		if g == "GK" and str(b.get("position", "")) != "GOL":
			v -= 40
		if v > bv:
			bv = v
			best = i
	if best < 0:
		t["dirty"] = true
		return
	lineup[li] = bench[best]
	bench.remove_at(best)


## Contexto do time para o MatchSimulator: {id, players (11 + reservas), formation, rating, is_national}.
static func team_context(world: Dictionary, id: String) -> Dictionary:
	if world["nations"].has(id):
		var n: Dictionary = world["nations"][id]
		if (n["squad"] as Array).is_empty():
			call_up(world, id, 23)
		var ps: Array = []
		for pid: Variant in n["squad"]:
			var p: Dictionary = world["players"].get(str(pid), {})
			if not p.is_empty():
				ps.append(p)
		var coach: Dictionary = world["managers"].get(str(n.get("coach_id", "")), {})
		var form: String = str(coach.get("formation", "4-3-3"))
		var lb: Array = [n.get("lineup", []), n.get("bench", [])]
		if (lb[0] as Array).size() < 11:
			lb = pick_lineup(ps, form)
		var out_p: Array = []
		for pid: Variant in lb[0] + lb[1]:
			if world["players"].has(pid):
				out_p.append(world["players"][pid])
		return {"id": id, "players": out_p, "formation": form, "rating": float(n["rating"]), "is_national": true}
	var t: Dictionary = world["teams"].get(id, {})
	if t.is_empty():
		return {"id": id, "players": [], "formation": "4-4-2", "rating": float(GameData.get_team(id).get("rating", 60)), "is_national": false}
	if bool(t.get("manual", false)):
		# time do técnico (Carreira de Técnico): respeita a escalação escolhida; só conserta o que ficou inválido
		repair_manual_lineup(world, id)
	elif bool(t.get("dirty", true)) or (t["lineup"] as Array).size() < 11:
		refresh_lineup(world, id)
	var players: Array = []
	for pid: Variant in t["lineup"]:
		players.append(world["players"][pid])
	for pid: Variant in t["bench"]:
		players.append(world["players"][pid])
	var ctx: Dictionary = {"id": id, "players": players, "formation": str(t["formation"]), "rating": float(t["rating"]), "is_national": false}
	if t.get("tactics", {}) is Dictionary and not (t.get("tactics", {}) as Dictionary).is_empty():
		ctx["tactics"] = t["tactics"]
		ctx["familiarity"] = float(t.get("familiarity", 60.0))
		ctx["manager_bonus"] = float(t.get("manager_bonus", 0.0))
		ctx["card_factor"] = float(t.get("card_factor", 1.0))
	return ctx


## Escalação manual (time do técnico): remove quem saiu do elenco ou está indisponível, troca pelo melhor reserva do
## mesmo setor e completa o banco; se não houver como completar 11, refaz automaticamente (mantendo `manual`).
static func repair_manual_lineup(world: Dictionary, tid: String) -> void:
	var t: Dictionary = world["teams"].get(tid, {})
	if t.is_empty():
		return
	var squad: Array = t["squad"]
	var ok := func(pid: Variant) -> bool:
		var p: Dictionary = world["players"].get(str(pid), {})
		return not p.is_empty() and str(pid) in squad and int(p.get("injury_weeks", 0)) <= 0 and int(p.get("suspended", 0)) <= 0
	var lineup: Array = t["lineup"]
	var bench: Array = []
	for b: Variant in t["bench"]:
		if ok.call(b) and not b in lineup and not b in bench:
			bench.append(b)
	var seen: Dictionary = {}
	for i: int in lineup.size():
		var pid: Variant = lineup[i]
		if ok.call(pid) and not seen.has(str(pid)):
			seen[str(pid)] = true
			continue
		var old: Dictionary = world["players"].get(str(pid), {})
		var g: String = Ratings.position_group(str(old.get("position", "MC")))
		var best: int = -1
		var bv: int = -999
		for k: int in bench.size():
			var q: Dictionary = world["players"][str(bench[k])]
			var v: int = int(q.get("overall", 0)) - (0 if Ratings.position_group(str(q.get("position", ""))) == g else 10)
			if g == "GK" and str(q.get("position", "")) != "GOL":
				v -= 40
			if v > bv:
				bv = v
				best = k
		if best < 0:
			for pid2: Variant in squad:
				if ok.call(pid2) and not pid2 in lineup and not seen.has(str(pid2)):
					bench.append(pid2)
					best = bench.size() - 1
					break
		if best < 0:
			refresh_lineup(world, tid)
			return
		lineup[i] = bench[best]
		seen[str(bench[best])] = true
		bench.remove_at(best)
	if lineup.size() < 11:
		refresh_lineup(world, tid)
		return
	# completa o banco (até 9) com os melhores fora da escalação
	if bench.size() < 9:
		var rest: Array = []
		for pid3: Variant in squad:
			if ok.call(pid3) and not pid3 in lineup and not pid3 in bench:
				rest.append(world["players"][str(pid3)])
		rest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("overall", 0)) > int(b.get("overall", 0)))
		for q2: Dictionary in rest:
			if bench.size() >= 9:
				break
			bench.append(str(q2["id"]))
	t["bench"] = bench
	t["dirty"] = false


## Adiciona um jogador (ex.: o do usuário) a um time do mundo. Também serve para transferências.
static func add_player(world: Dictionary, player: Dictionary, tid: String) -> void:
	var pid: String = str(player["id"])
	var old: Dictionary = world["players"].get(pid, {})
	if not old.is_empty():
		_remove_from_team(world, pid, str(old.get("team_id", "")))
	player["team_id"] = tid
	world["players"][pid] = player
	if world["teams"].has(tid):
		var sq: Array = world["teams"][tid]["squad"]
		if not pid in sq:
			sq.append(pid)
		_ensure_number(world, tid, player)
		world["teams"][tid]["dirty"] = true


static func transfer_player(world: Dictionary, pid: String, to_tid: String) -> bool:
	var p: Dictionary = world["players"].get(pid, {})
	if p.is_empty():
		return false
	add_player(world, p, to_tid)
	return true


static func remove_player(world: Dictionary, pid: String) -> void:
	var p: Dictionary = world["players"].get(pid, {})
	if p.is_empty():
		return
	_remove_from_team(world, pid, str(p.get("team_id", "")))
	world["players"].erase(pid)
	world["injured"].erase(pid)


static func _remove_from_team(world: Dictionary, pid: String, tid: String) -> void:
	if world["teams"].has(tid):
		var t: Dictionary = world["teams"][tid]
		(t["squad"] as Array).erase(pid)
		(t["youth"] as Array).erase(pid)
		t["dirty"] = true
	for cid: Variant in world["nations"]:
		(world["nations"][cid]["squad"] as Array).erase(pid)


static func _ensure_number(world: Dictionary, tid: String, player: Dictionary) -> void:
	var used: Dictionary = {}
	for q: Dictionary in team_squad(world, tid):
		if q != player:
			used[int(q.get("number", 0))] = true
	var n: int = int(player.get("number", 0))
	if n > 0 and not used.has(n):
		return
	for cand: int in SquadGenerator.CLASSIC_NUMBERS.get(str(player.get("position", "MC")), []):
		if not used.has(cand):
			player["number"] = cand
			return
	for cand2: int in range(13, 100):
		if not used.has(cand2):
			player["number"] = cand2
			return


## Jogadores da base do time (gerados na primeira consulta e guardados no mundo).
static func youth_squad(world: Dictionary, tid: String) -> Array[Dictionary]:
	var t: Dictionary = world["teams"].get(tid, {})
	var out: Array[Dictionary] = []
	if t.is_empty():
		return out
	if (t["youth"] as Array).is_empty():
		var gen: Array[Dictionary] = SquadGenerator.generate_youth(GameData.get_team(tid), current_year(world), 16, str(world["seed"]))
		for p: Dictionary in gen:
			world["players"][p["id"]] = p
			(t["youth"] as Array).append(p["id"])
	for pid: Variant in t["youth"]:
		var p2: Dictionary = world["players"].get(str(pid), {})
		if not p2.is_empty():
			out.append(p2)
	return out


## Olheiros do clube (gerados na primeira consulta).
static func team_scouts(world: Dictionary, tid: String) -> Array:
	if not world["scouts"].has(tid):
		var rng: RandomNumberGenerator = RngUtil.make("%s:scouts:%s" % [world["seed"], tid])
		var team: Dictionary = GameData.get_team(tid)
		var n: int = 1 + clampi(int(team.get("prestige", 2)) / 2, 0, 2)
		var arr: Array = []
		for i: int in n:
			var cid: String = str(team.get("country_id", "BRA"))
			if i > 0 and rng.randf() < 0.5:
				var cs: Array = GameData.countries()
				cid = str((cs[rng.randi_range(0, cs.size() - 1)] as Dictionary)["id"])
			arr.append(SquadGenerator.generate_scout(rng, "SCT-%s-%d" % [tid, i], cid))
		world["scouts"][tid] = arr
	return world["scouts"][tid]


static func manager_of(world: Dictionary, tid: String) -> Dictionary:
	var t: Dictionary = world["teams"].get(tid, world["nations"].get(tid, {}))
	var mid: String = str(t.get("manager_id", t.get("coach_id", "")))
	return world["managers"].get(mid, {})


# ============================================================================================ seleções

static func _players_by_nationality(world: Dictionary) -> Dictionary:
	var idx: Dictionary = {}
	for pid: Variant in world["players"]:
		var p: Dictionary = world["players"][pid]
		if bool(p.get("youth", false)) and int(p.get("age", 20)) < 17:
			continue
		var n: String = str(p.get("nationality", ""))
		if not idx.has(n):
			idx[n] = []
		(idx[n] as Array).append(pid)
	return idx


## Convoca a seleção `cid` (23 ou 26). O jogador do usuário entra se estiver entre os melhores ou perto deles em boa forma.
## Use world.nations[cid].force / .exclude (listas de ids) para forçar/excluir.
static func call_up(world: Dictionary, cid: String, size: int = 23, index: Dictionary = {}) -> Array:
	var n: Dictionary = world["nations"].get(cid, {})
	if n.is_empty():
		return []
	if index.is_empty():
		index = _players_by_nationality(world)
	var excl: Array = n.get("exclude", [])
	var cands: Array = []
	for pid: Variant in index.get(cid, []):
		if pid in excl:
			continue
		cands.append(world["players"][pid])
	if cands.size() < size + 3:
		var base: float = float(GameData.get_country(cid).get("national_team_rating", 65)) - 5.0
		var need: int = size + 5 - cands.size()
		var yr: int = current_year(world)
		var seq: int = int(world["counters"]["seq"])
		world["counters"]["seq"] = seq + 1
		var fill: Array[Dictionary] = SquadGenerator.generate_national_fillers(cid, yr * 100 + seq % 100, need, base, str(world["seed"]))
		for p: Dictionary in fill:
			world["players"][p["id"]] = p
			cands.append(p)
	var forced: Array = (n.get("force", []) as Array).duplicate()
	var picks: Array[String] = SquadGenerator.call_up(cands, size, forced)
	var upid: String = str(world["user"].get("player_id", ""))
	if upid != "" and not upid in picks and world["players"].has(upid):
		var u: Dictionary = world["players"][upid]
		if str(u.get("nationality", "")) == cid and not upid in excl:
			var g: String = Ratings.position_group(str(u.get("position", "MC")))
			var worst: String = ""
			var wv: int = 999
			for pid: String in picks:
				var q: Dictionary = world["players"][pid]
				if Ratings.position_group(str(q.get("position", ""))) == g and int(q.get("overall", 0)) < wv:
					wv = int(q.get("overall", 0))
					worst = pid
			if worst != "" and int(u.get("overall", 0)) >= wv - 2 and int(u.get("form", 60)) >= 70:
				picks[picks.find(worst)] = upid
	var arr: Array = []
	for pid: String in picks:
		arr.append(pid)
	n["squad"] = arr
	n["squad_week"] = int(world["abs_week"])
	var ps: Array = []
	for pid2: Variant in arr:
		ps.append(world["players"][pid2])
	var coach: Dictionary = world["managers"].get(str(n.get("coach_id", "")), {})
	var lb: Array = pick_lineup(ps, str(coach.get("formation", "4-3-3")))
	n["lineup"] = lb[0]
	n["bench"] = lb[1]
	var s: float = 0.0
	for pid3: Variant in lb[0]:
		s += float(world["players"][pid3].get("overall", 60))
	if (lb[0] as Array).size() > 0:
		n["rating"] = snappedf(s / float((lb[0] as Array).size()), 0.1)
	return arr


static func national_squad(world: Dictionary, cid: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pid: Variant in world["nations"].get(cid, {}).get("squad", []):
		var p: Dictionary = world["players"].get(str(pid), {})
		if not p.is_empty():
			out.append(p)
	return out


static func is_called_up(world: Dictionary, pid: String) -> bool:
	var p: Dictionary = world["players"].get(pid, {})
	var n: Dictionary = world["nations"].get(str(p.get("nationality", "")), {})
	return pid in n.get("squad", [])


static func _ensure_nation_squads(world: Dictionary, w: int) -> void:
	var key: String = str(w)
	if not world["week_index"].has(key):
		return
	var need: Dictionary = {}
	for ref: Variant in world["week_index"][key]:
		var c: Dictionary = _comp_of_ref(world, str(ref))
		if c.is_empty() or not bool(c.get("national", false)):
			continue
		var fx: Dictionary = _fx(world, str(ref))
		var size: int = 26 if str(c["def_id"]) in NATIONAL_TOURNAMENTS else 23
		for side: String in ["h", "a"]:
			need[str(fx[side])] = maxi(int(need.get(str(fx[side]), 0)), size)
	var index: Dictionary = {}
	for cid: Variant in need:
		var n: Dictionary = world["nations"].get(str(cid), {})
		if n.is_empty():
			continue
		if int(n["squad_week"]) >= w - 1 and not (n["squad"] as Array).is_empty():
			n["squad_week"] = w
			continue
		if index.is_empty():
			index = _players_by_nationality(world)
		call_up(world, str(cid), int(need[cid]), index)


# ============================================================================================ semana

static func _start_week(world: Dictionary) -> void:
	var w: int = int(world["abs_week"])
	var base_year: int = int(world["base_year"])
	var y: int = SeasonCalendar.year_of(base_year, w)
	var wk: int = SeasonCalendar.week_of_year(w)
	if wk == 0:
		for pid: Variant in world["players"]:
			var p: Dictionary = world["players"][pid]
			p["age"] = y - int(p.get("birth_year", y - 25))
	_create_due_editions(world, y, wk)
	if wk in SeasonCalendar.FIFA_WEEKS and y > base_year:
		_create_friendlies(world, w, y)
	_ensure_nation_squads(world, w)


## Simula todos os jogos da semana atual que ainda não têm resultado, processa a virada de temporada se for
## a semana certa e avança para a próxima semana. options: {track_teams: [ids]} => summary.results desses times.
static func advance_week(world: Dictionary, options: Dictionary = {}) -> Dictionary:
	var w: int = int(world["abs_week"])
	var y: int = current_year(world)
	var wk: int = current_week(world)
	var news_start: int = (world["news"] as Array).size()
	var track: Array = options.get("track_teams", [])
	var summary: Dictionary = {"week": w, "year": y, "week_of_year": wk, "played": 0, "results": []}
	var key: String = str(w)
	var guard: int = 0
	while world["week_index"].has(key) and guard < 12:
		guard += 1
		var pending: Array = []
		for ref: Variant in world["week_index"][key]:
			var fx: Dictionary = _fx(world, str(ref))
			if not fx.is_empty() and int(fx["hg"]) < 0:
				pending.append([int(fx["d"]), str(ref)])
		if pending.is_empty():
			break
		pending.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and str(a[1]) < str(b[1])))
		for e: Array in pending:
			var fx2: Dictionary = _fx(world, str(e[1]))
			if fx2.is_empty() or int(fx2["hg"]) >= 0:
				continue
			_play_ref(world, str(e[1]), {})
			summary["played"] = int(summary["played"]) + 1
			if not track.is_empty() and (str(fx2["h"]) in track or str(fx2["a"]) in track):
				(summary["results"] as Array).append(fixture_info(world, str(e[1])))
	world["week_index"].erase(key)
	_weekly_tick(world)
	if wk == SeasonCalendar.YEARLY_UPDATE_WEEK and y > int(world["base_year"]):
		yearly_update(world)
	if wk == SeasonCalendar.WEEKS_PER_YEAR - 1:
		_close_friendlies(world, y)
	_prune(world)
	world["abs_week"] = w + 1
	_start_week(world)
	summary["news"] = (world["news"] as Array).slice(news_start)
	return summary


## Avança `n` semanas (simulando tudo). Retorna o número de jogos simulados.
static func simulate_weeks(world: Dictionary, n: int) -> int:
	var total: int = 0
	for i: int in n:
		total += int(advance_week(world)["played"])
	return total


static func _weekly_tick(world: Dictionary) -> void:
	var inj: Dictionary = world["injured"]
	for pid: Variant in inj.keys():
		var p: Dictionary = world["players"].get(str(pid), {})
		if p.is_empty():
			inj.erase(pid)
			continue
		p["injury_weeks"] = int(p.get("injury_weeks", 0)) - 1
		if int(p["injury_weeks"]) <= 0:
			p["injury_weeks"] = 0
			inj.erase(pid)
			_mark_dirty(world, str(pid), true)


static func _prune(world: Dictionary) -> void:
	var w: int = int(world["abs_week"])
	for inst: Variant in world["comps"].keys():
		var c: Dictionary = world["comps"][inst]
		if str(c["status"]) == "finished" and int(c.get("finished_week", w)) + PRUNE_AFTER_WEEKS < w:
			world["comps"].erase(inst)


# ============================================================================================ edições

static func _league_create_week(league: Dictionary) -> int:
	var f: Dictionary = league.get("format", {})
	if f.has("windows"):
		return int(f["windows"][0][0]) - 1
	return int(f.get("window", [10, 40])[0]) - 1


static func _create_due_editions(world: Dictionary, y: int, wk: int) -> void:
	var base_year: int = int(world["base_year"])
	for l: Dictionary in GameData.all_leagues():
		var lid: String = str(l["id"])
		if not world["league_teams"].has(lid):
			continue
		if _league_create_week(l) != wk:
			continue
		if y == base_year and str(l.get("calendar", "anual")) != "europeu":
			continue
		_create_edition(world, l, true, y)
	for d: Dictionary in GameData.competitions():
		if int(d.get("create_week", -1)) != wk:
			continue
		var cal: String = str(d.get("calendar", "anual"))
		if y == base_year and cal != "europeu":
			continue
		if not SeasonCalendar.runs_in_year(d, y):
			continue
		_create_edition(world, d, false, y)


static func _league_stages(l: Dictionary) -> Array:
	var f: Dictionary = l.get("format", {})
	var t: String = str(f.get("type", "round_robin"))
	var legs: int = int(f.get("legs", 2))
	var out: Array = []
	match t:
		"apertura_clausura":
			var ws: Array = f["windows"]
			var pt: int = int(f.get("playoff_teams", 8))
			var pl: int = int(f.get("playoff_legs", 2))
			var rounds: Dictionary = {}
			var sz: int = StageEngine.next_pow2(pt)
			while sz >= 2:
				rounds[str(sz)] = {"legs": pl}
				sz /= 2
			for half: int in 2:
				var nm: String = "Apertura" if half == 0 else "Clausura"
				out.append({"type": "league", "name": nm, "legs": legs, "auto": true, "window": ws[half * 2],
					"limit": ws[half * 2], "entrants": [{"all": true}]})
				out.append({"type": "knockout", "name": "Liguilla do " + nm, "pairing": "seeded", "rounds": rounds.duplicate(true),
					"auto": true, "window": ws[half * 2 + 1], "limit": [ws[half * 2 + 1][0], ws[half * 2 + 1][1] + 1],
					"entrants": [{"prev_range": [1, pt]}], "tie": "better_seed", "final_tie": "penalties", "title": nm})
		"groups_playoff":
			var po: Dictionary = f.get("playoff", {})
			var per: int = int(po.get("per_group", 4))
			var names: Array = f.get("group_names", ["Grupo A", "Grupo B"])
			out.append({"type": "groups", "name": "Fase regular", "groups": names.size(), "group_by": str(f.get("group_by", "")),
				"group_names": names, "legs": legs, "advance": per, "auto": true, "window": f["window"],
				"limit": f.get("limit", f["window"])})
			var ko_rounds: Dictionary = {}
			var sz2: int = StageEngine.next_pow2(per * names.size())
			while sz2 >= 2:
				ko_rounds[str(sz2)] = {"legs": int(po.get("legs", 1))}
				sz2 /= 2
			out.append({"type": "knockout", "name": str(po.get("name", "Playoffs")), "pairing": str(po.get("pairing", "seeded")),
				"rounds": ko_rounds, "auto": true, "window": po["window"], "limit": [po["window"][0], po["window"][1] + 1]})
		_:
			out.append({"type": "league", "name": "Pontos corridos", "legs": legs, "auto": true, "window": f.get("window", [10, 40]),
				"limit": f.get("limit", f.get("window", [10, 40]))})
			if f.has("playoff"):
				var p: Dictionary = f["playoff"]
				var n: int = int(p["to"]) - int(p["from"]) + 1
				var r2: Dictionary = {}
				var s3: int = StageEngine.next_pow2(n)
				while s3 >= 2:
					r2[str(s3)] = {"legs": int(p.get("final_legs", 1)) if s3 == 2 else int(p.get("legs", 2))}
					s3 /= 2
				out.append({"type": "knockout", "name": str(p.get("name", "Playoffs")), "pairing": "seeded", "rounds": r2,
					"auto": true, "window": p["window"], "limit": p["window"], "neutral_final": true,
					"entrants": [{"prev_range": [int(p["from"]), int(p["to"])]}], "decides": str(p.get("decides", "title"))})
			if f.has("championship"):
				var c: Dictionary = f["championship"]
				out.append({"type": "league", "name": str(c.get("name", "Fase final")), "legs": int(c.get("legs", 2)), "auto": true,
					"window": c["window"], "limit": c["window"], "carry": float(c.get("carry", 1.0)),
					"entrants": [{"prev_range": [1, int(c.get("teams", 6))]}]})
	return out


## Aplica acesso/rebaixamento das últimas edições terminadas (da própria liga e das vizinhas de divisão).
static func _apply_membership(world: Dictionary, league: Dictionary) -> void:
	var lid: String = str(league["id"])
	var cid: String = str(league["country_id"])
	var tier: int = int(league.get("tier", 1))
	var members: Array = world["league_teams"][lid]
	if not world["applied"].has(lid):
		world["applied"][lid] = []
	var applied: Array = world["applied"][lid]
	var upper: String = ""
	var lower: String = ""
	for l: Dictionary in GameData.leagues_in_country(cid):
		if int(l.get("tier", 1)) == tier - 1:
			upper = str(l["id"])
		elif int(l.get("tier", 1)) == tier + 1:
			lower = str(l["id"])
	var changes: Array = [[lid, "promoted", false], [lid, "relegated", false], [upper, "relegated", true], [lower, "promoted", true]]
	for ch: Array in changes:
		var src: String = str(ch[0])
		if src == "" or not world["history"].has(src) or not world["league_teams"].has(src):
			continue
		var hist: Array = world["history"][src]
		if hist.is_empty():
			continue
		var last: Dictionary = hist[hist.size() - 1]
		var tag: String = "%s:%s:%s" % [str(last["inst"]), str(ch[1]), "in" if ch[2] else "out"]
		if tag in applied:
			continue
		applied.append(tag)
		for t: Variant in last.get(str(ch[1]), []):
			if bool(ch[2]):
				if not t in members:
					members.append(t)
					if world["teams"].has(t):
						world["teams"][t]["league_id"] = lid
			else:
				members.erase(t)
	if applied.size() > 40:
		applied.remove_at(0)


static func _create_edition(world: Dictionary, def: Dictionary, is_league: bool, year: int) -> Dictionary:
	var def_id: String = str(def["id"])
	var cal: String = str(def.get("calendar", "anual"))
	var label: String = SeasonCalendar.season_label(cal, year)
	var inst: String = def_id + "@" + label.replace("/", "-")
	if world["comps"].has(inst):
		return world["comps"][inst]
	var teams: Array = []
	var stage_specs: Array = []
	var kind: String = "league"
	if is_league:
		_apply_membership(world, def)
		teams = (world["league_teams"][def_id] as Array).duplicate()
		stage_specs = _league_stages(def)
	else:
		teams = _resolve_participants(world, def, year)
		stage_specs = (def.get("stages", []) as Array).duplicate(true)
		kind = str(def.get("type", "cup"))
	if teams.size() < 2:
		return {}
	var country: String = str(def.get("country_id", ""))
	var comp: Dictionary = {
		"id": inst, "def_id": def_id, "kind": kind, "name": str(def["name"]), "season": label, "year": year,
		"calendar": cal, "national": bool(def.get("national", false)), "country_id": country,
		"confederation": str(def.get("confederation", GameData.get_country(country).get("confederation", ""))),
		"teams": teams, "stages": [], "stage_index": 0, "fixtures": [], "status": "running",
		"champion": "", "runner_up": "", "titles": [], "scorers": {},
		"tiebreakers": def.get("tiebreakers", ["points", "goal_diff", "goals_for", "wins", "h2h"]),
		"points": def.get("points", {"win": 3, "draw": 1}),
		"order_mode": str((def.get("format", {}) as Dictionary).get("order", "table")),
		"promotion": int(def.get("promotion", 0)), "relegation": int(def.get("relegation", 0)),
		"base_abs": SeasonCalendar.to_abs(int(world["base_year"]), year, 0), "is_league": is_league,
		"prestige": int(def.get("prestige", 3)),
	}
	for spec: Variant in stage_specs:
		(comp["stages"] as Array).append({"name": str((spec as Dictionary).get("name", "")), "type": str(spec["type"]),
			"spec": spec, "status": "pending", "dates": [], "groups": [], "ranking": [], "qualified": [], "left": 0})
	_schedule_stages(world, comp)
	world["comps"][inst] = comp
	world["edition_of"][def_id] = inst
	_start_stage(world, comp, 0)
	return comp


# ---------------------------------------------------------------------------- datas

static func _expected_size(comp: Dictionary, si: int) -> int:
	if si < 0:
		return (comp["teams"] as Array).size()
	var spec: Dictionary = comp["stages"][si]["spec"]
	var n: int = 0
	if spec.has("entrants"):
		for e: Dictionary in spec["entrants"]:
			if e.has("prev_range"):
				n += int(e["prev_range"][1]) - int(e["prev_range"][0]) + 1
			elif e.has("all"):
				n += (comp["teams"] as Array).size()
			elif e.has("pos"):
				var g: int = int(comp["stages"][int(e.get("stage", 0))]["spec"].get("groups", 8))
				n += (e["pos"] as Array).size() * g
			elif e.has("stage_winners"):
				n += _expected_size(comp, int(e["stage_winners"])) / 2
	elif si == 0:
		n = (comp["teams"] as Array).size()
	else:
		n = _expected_out(comp, si - 1)
	return n


static func _expected_out(comp: Dictionary, si: int) -> int:
	var st: Dictionary = comp["stages"][si]
	var spec: Dictionary = st["spec"]
	var n: int = _expected_size(comp, si)
	match str(st["type"]):
		"groups":
			return int(spec.get("groups", 1)) * int(spec.get("advance", 2)) + int(spec.get("best_extra", 0))
		"knockout":
			if spec.has("max_rounds"):
				return maxi(StageEngine.next_pow2(n) >> int(spec["max_rounds"]), 1)
			return 1
	return n


static func _ko_legs(spec: Dictionary, slots: int) -> int:
	var rounds: Dictionary = spec.get("rounds", {})
	var r: Dictionary = rounds.get(str(slots), {})
	if r.has("legs"):
		return int(r["legs"])
	return int(spec.get("legs", 1))


static func _dates_needed(comp: Dictionary, si: int) -> int:
	var st: Dictionary = comp["stages"][si]
	var spec: Dictionary = st["spec"]
	var n: int = _expected_size(comp, si)
	match str(st["type"]):
		"league":
			return (n - 1 + n % 2) * int(spec.get("legs", 1))
		"groups":
			var g: int = maxi(int(spec.get("groups", 1)), 1)
			var per: int = ceili(float(n) / float(g))
			return (per - 1 + per % 2) * int(spec.get("legs", 1))
		"swiss":
			return int(spec.get("rounds", 8))
		"knockout":
			var p: int = StageEngine.next_pow2(maxi(n, 2))
			var total: int = 0
			var rounds_done: int = 0
			while p >= 2:
				total += _ko_legs(spec, p)
				rounds_done += 1
				if spec.has("max_rounds") and rounds_done >= int(spec["max_rounds"]):
					break
				p /= 2
			if spec.has("third_place"):
				total += 1
			return total
	return 1


## Semanas (abs) de meio de semana ocupadas por copas/continentais que os times desta liga/país podem disputar.
static func _reserved_weeks(world: Dictionary, country_id: String, league_ids: Array, from_abs: int, to_abs: int) -> Dictionary:
	var out: Dictionary = {}
	var base_year: int = int(world["base_year"])
	var y0: int = SeasonCalendar.year_of(base_year, from_abs) - 1
	var y1: int = SeasonCalendar.year_of(base_year, to_abs)
	for d: Dictionary in GameData.competitions():
		if bool(d.get("national", false)):
			continue
		var relevant: bool = str(d.get("country_id", "")) == country_id and country_id != ""
		if str(d.get("type", "")) == "world_club":
			relevant = true
		if not relevant:
			for e: Dictionary in d.get("participants", []):
				if str(e.get("league", e.get("fallback_league", ""))) in league_ids:
					relevant = true
					break
		if not relevant:
			continue
		for yy: int in range(y0, y1 + 1):
			if not SeasonCalendar.runs_in_year(d, yy):
				continue
			var base: int = SeasonCalendar.to_abs(base_year, yy, 0)
			for spec: Dictionary in d.get("stages", []):
				var ds: Array = []
				if spec.has("dates"):
					ds.append_array(spec["dates"])
				var rounds_v: Variant = spec.get("rounds", {})
				if rounds_v is Dictionary:
					for k: Variant in rounds_v:
						ds.append_array((rounds_v[k] as Dictionary).get("dates", []))
				for dd: Variant in ds:
					var a: int = base + int(dd[0])
					if a >= from_abs and a <= to_abs:
						out[a] = true
	return out


static func _schedule_stages(world: Dictionary, comp: Dictionary) -> void:
	var base: int = int(comp["base_abs"])
	var after: int = -1
	var conf: String = str(GameData.get_country(str(comp.get("country_id", ""))).get("confederation", comp.get("confederation", "")))
	var league_ids: Array = [comp["def_id"]] if bool(comp["is_league"]) else []
	for si: int in (comp["stages"] as Array).size():
		var st: Dictionary = comp["stages"][si]
		var spec: Dictionary = st["spec"]
		var dates: Array = []
		if bool(spec.get("auto", false)):
			var win: Array = [base + int(spec["window"][0]), base + int(spec["window"][1])]
			var lim_src: Array = spec.get("limit", spec["window"])
			var lim: Array = [base + int(lim_src[0]), base + int(lim_src[1])]
			var blocked: Dictionary = SeasonCalendar.league_blocked(int(world["base_year"]), conf, mini(win[0], lim[0]), maxi(win[1], lim[1]) + 8)
			var reserved: Dictionary = _reserved_weeks(world, str(comp.get("country_id", "")), league_ids, mini(win[0], lim[0]), maxi(win[1], lim[1]) + 8)
			dates = SeasonCalendar.allocate(_dates_needed(comp, si), win, lim, blocked, reserved, after)
		elif spec.has("dates"):
			for d: Variant in spec["dates"]:
				dates.append([base + int(d[0]), int(d[1])])
		elif spec.has("rounds"):
			var keys: Array = (spec["rounds"] as Dictionary).keys()
			keys.sort_custom(func(a: Variant, b: Variant) -> bool: return int(a) > int(b))
			for k: Variant in keys:
				for d2: Variant in (spec["rounds"][k] as Dictionary).get("dates", []):
					dates.append([base + int(d2[0]), int(d2[1])])
		st["dates"] = dates
		st["dp"] = 0
		if not dates.is_empty():
			var last: Array = dates[dates.size() - 1]
			after = maxi(after, int(last[0]) * 10 + int(last[1]))


# ============================================================================================ participantes

static func _host_for(def: Dictionary, year: int) -> String:
	var hosts: Array = def.get("hosts", [])
	if hosts.is_empty():
		return ""
	var every: int = maxi(int(def.get("host_every", 1)), 1)
	var idx: int = posmod(floori(float(year - int(def.get("host_base_year", 2026))) / float(every)), hosts.size())
	return str(hosts[idx])


static func _last_history(world: Dictionary, def_id: String) -> Dictionary:
	var h: Array = world["history"].get(def_id, [])
	return h[h.size() - 1] if not h.is_empty() else {}


## Classificação final mais recente de uma liga (ou, sem histórico, os membros por força).
static func league_order(world: Dictionary, lid: String) -> Array:
	var out: Array = []
	var last: Dictionary = _last_history(world, lid)
	for t: Variant in last.get("final_order", []):
		if world["teams"].has(t):
			out.append(t)
	var rest: Array = []
	for t2: Variant in world["league_teams"].get(lid, []):
		if not t2 in out:
			rest.append(t2)
	rest.sort_custom(func(a: Variant, b: Variant) -> bool:
		return float(GameData.get_team(str(a)).get("rating", 0)) > float(GameData.get_team(str(b)).get("rating", 0)))
	out.append_array(rest)
	return out


static func _confed_nations(world: Dictionary, conf: String) -> Array:
	var out: Array = []
	for c: Dictionary in GameData.countries():
		if str(c.get("confederation", "")) == conf:
			out.append(str(c["id"]))
	out.sort_custom(func(a: Variant, b: Variant) -> bool: return rating_of(world, str(a)) > rating_of(world, str(b)))
	return out


static func _resolve_participants(world: Dictionary, def: Dictionary, year: int) -> Array:
	var out: Array = []
	var taken: Dictionary = {}
	var excluded: Dictionary = {}
	for ex: Variant in def.get("exclude", []):
		var inst: String = str(world["edition_of"].get(str(ex), ""))
		var c: Dictionary = world["comps"].get(inst, {})
		if not c.is_empty() and int(c["year"]) == year:
			for t: Variant in c["teams"]:
				excluded[t] = true
	var add := func(t: String) -> bool:
		if t == "" or taken.has(t) or excluded.has(t):
			return false
		out.append(t)
		taken[t] = true
		return true
	var fallback_from := func(order: Array, count: int) -> void:
		var added: int = 0
		for t2: Variant in order:
			if added >= count:
				break
			if add.call(str(t2)):
				added += 1
	for e: Dictionary in def.get("participants", []):
		if e.has("teams"):
			for t3: Variant in e["teams"]:
				if world["teams"].has(t3):
					add.call(str(t3))
		elif e.has("league"):
			var lid: String = str(e["league"])
			if not world["league_teams"].has(lid):
				continue
			if bool(e.get("all", false)):
				for t4: Variant in world["league_teams"][lid]:
					add.call(str(t4))
			else:
				var order: Array = league_order(world, lid)
				var a: int = int(e.get("from", 1))
				var b: int = int(e.get("to", a))
				fallback_from.call(order.slice(a - 1), b - a + 1)
		elif e.has("champion") or e.has("runner_up"):
			var src: String = str(e.get("champion", e.get("runner_up", "")))
			var last: Dictionary = _last_history(world, src)
			var who: String = str(last.get("champion" if e.has("champion") else "runner_up", ""))
			if not world["teams"].has(who) or not add.call(who):
				if e.has("fallback_league") and world["league_teams"].has(str(e["fallback_league"])):
					fallback_from.call(league_order(world, str(e["fallback_league"])), 1)
				else:
					fallback_from.call(_all_teams_by_rating(world), 1)
		elif e.has("host_league_champion"):
			var host: String = _host_for(def, year)
			var top: String = ""
			for l: Dictionary in GameData.leagues_in_country(host):
				if world["league_teams"].has(str(l["id"])):
					top = str(l["id"])
					break
			var ok: bool = false
			if top != "":
				var who2: String = str(_last_history(world, top).get("champion", ""))
				ok = world["teams"].has(who2) and add.call(who2)
				if not ok:
					fallback_from.call(league_order(world, top), 1)
					ok = true
			if not ok:
				fallback_from.call(_all_teams_by_rating(world), 1)
		elif e.has("host"):
			add.call(_host_for(def, year))
		elif e.has("confed_all"):
			var excl_host: String = ""
			if e.has("exclude_host_of"):
				excl_host = _host_for(GameData.get_competition(str(e["exclude_host_of"])), year + int(e.get("host_year_offset", 0)))
			for cid: Variant in _confed_nations(world, str(e["confed_all"])):
				if str(cid) != excl_host:
					add.call(str(cid))
		elif e.has("confed_top"):
			fallback_from.call(_confed_nations(world, str(e["confed_top"])), int(e.get("count", 1)))
		elif e.has("qualifier"):
			var q: Dictionary = _last_history(world, str(e["qualifier"]))
			var order2: Array = q.get("final_order", [])
			var conf: String = str(e.get("confed", ""))
			var a2: int = int(e.get("pos", e.get("from", 1)))
			var b2: int = int(e.get("pos", e.get("to", a2)))
			if order2.is_empty() or int(q.get("year", -99)) < year - 3:
				fallback_from.call(_confed_nations(world, conf), b2 - a2 + 1)
			else:
				var added2: int = 0
				for i: int in range(a2 - 1, order2.size()):
					if added2 >= b2 - a2 + 1:
						break
					if add.call(str(order2[i])):
						added2 += 1
				if added2 < b2 - a2 + 1:
					fallback_from.call(_confed_nations(world, conf), b2 - a2 + 1 - added2)
		elif e.has("winners_of"):
			var q2: Dictionary = _last_history(world, str(e["winners_of"]))
			var cnt: int = int(e.get("count", 1))
			var added3: int = 0
			if int(q2.get("year", -99)) >= year - 1:
				for t5: Variant in q2.get("winners", []):
					if added3 < cnt and add.call(str(t5)):
						added3 += 1
			if added3 < cnt:
				var all_n: Array = world["nations"].keys()
				all_n.sort_custom(func(x: Variant, y: Variant) -> bool: return rating_of(world, str(x)) > rating_of(world, str(y)))
				fallback_from.call(all_n, cnt - added3)
	return out


static func _all_teams_by_rating(world: Dictionary) -> Array:
	var all: Array = world["teams"].keys()
	all.sort_custom(func(a: Variant, b: Variant) -> bool: return rating_of(world, str(a)) > rating_of(world, str(b)))
	return all


# ============================================================================================ fases

static func _stage_entrants(world: Dictionary, comp: Dictionary, si: int) -> Array:
	var spec: Dictionary = comp["stages"][si]["spec"]
	if not spec.has("entrants"):
		if si == 0:
			return (comp["teams"] as Array).duplicate()
		return (comp["stages"][si - 1]["qualified"] as Array).duplicate()
	var out: Array = []
	for e: Dictionary in spec["entrants"]:
		if e.has("prev_range"):
			var rk: Array = comp["stages"][si - 1]["ranking"]
			out.append_array(rk.slice(int(e["prev_range"][0]) - 1, int(e["prev_range"][1])))
		elif e.has("all"):
			out.append_array(comp["teams"])
		elif e.has("stage_winners"):
			out.append_array(comp["stages"][int(e["stage_winners"])]["qualified"])
		elif e.has("comp"):
			var other: Dictionary = world["comps"].get(str(world["edition_of"].get(str(e["comp"]), "")), {})
			if not other.is_empty() and int(other["year"]) == int(comp["year"]):
				out.append_array(_group_positions(other, int(e.get("stage", 0)), e.get("pos", [3])))
		elif e.has("pos"):
			out.append_array(_group_positions(comp, int(e.get("stage", 0)), e["pos"]))
	var uniq: Array = []
	for t: Variant in out:
		if not t in uniq:
			uniq.append(t)
	return uniq


static func _group_positions(comp: Dictionary, si: int, positions: Array) -> Array:
	var st: Dictionary = comp["stages"][si]
	var out: Array = []
	for pos: Variant in positions:
		for g: Dictionary in st["groups"]:
			var order: Array = g.get("order", [])
			if order.size() >= int(pos):
				out.append(order[int(pos) - 1])
	return out


static func _next_date(world: Dictionary, st: Dictionary) -> Array:
	var dates: Array = st["dates"]
	var dp: int = int(st.get("dp", 0))
	var d: Array
	if dp < dates.size():
		d = (dates[dp] as Array).duplicate()
	elif not dates.is_empty():
		var last: Array = dates[dates.size() - 1]
		d = [int(last[0]) + 1 + (dp - dates.size()), 2]
	else:
		d = [int(world["abs_week"]) + 1 + dp, 6]
	st["dp"] = dp + 1
	if int(d[0]) < int(world["abs_week"]):
		d[0] = int(world["abs_week"])
	return d


static func _add_fixture(world: Dictionary, comp: Dictionary, si: int, r: int, g: int, t: int, leg: int, h: String, a: String,
		date: Array, neutral: bool, decisive: bool) -> int:
	var w: int = maxi(int(date[0]), int(world["abs_week"]))
	var fx: Dictionary = {"s": si, "r": r, "g": g, "t": t, "l": leg, "w": w, "d": int(date[1]), "h": h, "a": a,
		"hg": -1, "ag": -1, "hp": -1, "ap": -1, "n": neutral, "k": decisive}
	var fixtures: Array = comp["fixtures"]
	fixtures.append(fx)
	var idx: int = fixtures.size() - 1
	var key: String = str(w)
	if not world["week_index"].has(key):
		world["week_index"][key] = []
	(world["week_index"][key] as Array).append(str(comp["id"]) + "|" + str(idx))
	return idx


static func _start_stage(world: Dictionary, comp: Dictionary, si: int) -> void:
	comp["stage_index"] = si
	var st: Dictionary = comp["stages"][si]
	var entrants: Array = _stage_entrants(world, comp, si)
	st["teams"] = entrants
	st["status"] = "running"
	st["left"] = 0
	var rng: RandomNumberGenerator = RngUtil.make("%s|%s|stage%d" % [world["seed"], comp["id"], si])
	match str(st["type"]):
		"league":
			_start_league(world, comp, si, entrants, rng)
		"groups":
			_start_groups(world, comp, si, entrants, rng)
		"swiss":
			_start_swiss(world, comp, si, entrants, rng)
		"knockout":
			_start_knockout(world, comp, si, entrants, rng)
		_:
			pass
	if int(st["left"]) == 0 and str(st["status"]) == "running" and str(st["type"]) != "knockout":
		_league_stage_done(world, comp, si)


static func _round_robin_fixtures(world: Dictionary, comp: Dictionary, si: int, g: int, teams: Array, legs: int,
		dates_for_round: Array, rng: RandomNumberGenerator, neutral: bool) -> int:
	var st: Dictionary = comp["stages"][si]
	var rounds: Array = StageEngine.round_robin(RngUtil.shuffled(rng, teams), legs)
	var n: int = 0
	for r: int in rounds.size():
		var date: Array = dates_for_round[mini(r, dates_for_round.size() - 1)] if not dates_for_round.is_empty() else [int(world["abs_week"]) + r, 6]
		if r >= dates_for_round.size() and not dates_for_round.is_empty():
			date = [int(date[0]) + (r - dates_for_round.size() + 1), int(date[1])]
		for p: Array in rounds[r]:
			_add_fixture(world, comp, si, r, g, -1, 1, str(p[0]), str(p[1]), date, neutral, false)
			n += 1
	st["left"] = int(st["left"]) + n
	return rounds.size()


static func _start_league(world: Dictionary, comp: Dictionary, si: int, entrants: Array, rng: RandomNumberGenerator) -> void:
	var st: Dictionary = comp["stages"][si]
	var spec: Dictionary = st["spec"]
	var table: Dictionary = {}
	for t: Variant in entrants:
		table[t] = StageEngine.new_row()
	if spec.has("carry") and si > 0:
		var prev: Dictionary = comp["stages"][si - 1]
		if not (prev["groups"] as Array).is_empty():
			var pt: Dictionary = prev["groups"][0]["table"]
			for t2: Variant in entrants:
				if pt.has(t2):
					(table[t2] as Array)[StageEngine.ROW_PTS] = ceili(float(pt[t2][StageEngine.ROW_PTS]) * float(spec["carry"]))
	st["groups"] = [{"name": str(st["name"]), "teams": entrants, "table": table, "order": []}]
	var nrounds: int = (entrants.size() - 1 + entrants.size() % 2) * int(spec.get("legs", 1))
	var dates: Array = st["dates"]
	if dates.size() > nrounds:
		dates = SeasonCalendar.spread(dates, nrounds)
	_round_robin_fixtures(world, comp, si, 0, entrants, int(spec.get("legs", 1)), dates, rng, false)


static func _start_groups(world: Dictionary, comp: Dictionary, si: int, entrants: Array, rng: RandomNumberGenerator) -> void:
	var st: Dictionary = comp["stages"][si]
	var spec: Dictionary = st["spec"]
	var gcount: int = maxi(int(spec.get("groups", 1)), 1)
	var groups: Array = []
	var by: String = str(spec.get("group_by", ""))
	if by != "":
		for i: int in gcount:
			groups.append([])
		var values: Array = []
		for t: Variant in entrants:
			var v: String = str(GameData.get_team(str(t)).get(by, ""))
			if v != "" and not v in values:
				values.append(v)
		values.sort()
		for t2: Variant in entrants:
			var v2: String = str(GameData.get_team(str(t2)).get(by, ""))
			var gi: int = values.find(v2)
			if gi < 0 or gi >= gcount:
				gi = 0
				for k: int in gcount:
					if (groups[k] as Array).size() < (groups[gi] as Array).size():
						gi = k
			(groups[gi] as Array).append(t2)
	else:
		var sorted: Array = entrants.duplicate()
		sorted.sort_custom(func(a: Variant, b: Variant) -> bool: return rating_of(world, str(a)) > rating_of(world, str(b)))
		var host: String = _host_for(GameData.get_competition(str(comp["def_id"])), int(comp["year"]))
		if host != "" and host in sorted:
			sorted.erase(host)
			sorted.insert(0, host)
		var ck: Dictionary = {}
		var max_same: Dictionary = {}
		for t3: Variant in sorted:
			if bool(comp["national"]):
				var conf: String = str(GameData.get_country(str(t3)).get("confederation", ""))
				ck[t3] = conf
				max_same[conf] = 2 if conf == "UEFA" else 1
			else:
				ck[t3] = str(GameData.get_team(str(t3)).get("country_id", ""))
		if str(comp["kind"]) == "qualifier":
			ck = {}
		groups = StageEngine.draw_groups(rng, sorted, gcount, ck, max_same)
	var names: Array = spec.get("group_names", [])
	var letters: String = "ABCDEFGHIJKLMNOP"
	var max_rounds: int = 0
	for g: Array in groups:
		max_rounds = maxi(max_rounds, (g.size() - 1 + g.size() % 2) * int(spec.get("legs", 1)))
	var dates: Array = st["dates"]
	if dates.size() > max_rounds:
		dates = SeasonCalendar.spread(dates, max_rounds)
	st["groups"] = []
	for gi2: int in groups.size():
		var gteams: Array = groups[gi2]
		var table: Dictionary = {}
		for t4: Variant in gteams:
			table[t4] = StageEngine.new_row()
		var gname: String = str(names[gi2]) if gi2 < names.size() else "Grupo " + letters[gi2]
		(st["groups"] as Array).append({"name": gname, "teams": gteams, "table": table, "order": []})
		_round_robin_fixtures(world, comp, si, gi2, gteams, int(spec.get("legs", 1)), dates, rng, false)


static func _start_swiss(world: Dictionary, comp: Dictionary, si: int, entrants: Array, rng: RandomNumberGenerator) -> void:
	var st: Dictionary = comp["stages"][si]
	var spec: Dictionary = st["spec"]
	var table: Dictionary = {}
	for t: Variant in entrants:
		table[t] = StageEngine.new_row()
	st["groups"] = [{"name": str(st["name"]), "teams": entrants, "table": table, "order": []}]
	var all_rounds: Array = StageEngine.berger(RngUtil.shuffled(rng, entrants))
	var nr: int = mini(int(spec.get("rounds", 8)), all_rounds.size())
	# rodadas espaçadas do ciclo completo: adversários variados
	var picked: Array = SeasonCalendar.spread(range(all_rounds.size()), nr)
	var dates: Array = st["dates"]
	var n: int = 0
	for r: int in picked.size():
		var date: Array = dates[mini(r, dates.size() - 1)] if not dates.is_empty() else [int(world["abs_week"]) + r, 2]
		for p: Array in all_rounds[int(picked[r])]:
			var h: String = str(p[0])
			var a: String = str(p[1])
			if r % 2 == 1:
				var tmp: String = h
				h = a
				a = tmp
			_add_fixture(world, comp, si, r, 0, -1, 1, h, a, date, false, false)
			n += 1
	st["left"] = n


# ---------------------------------------------------------------------------- mata-mata

static func _start_knockout(world: Dictionary, comp: Dictionary, si: int, entrants: Array, rng: RandomNumberGenerator) -> void:
	var st: Dictionary = comp["stages"][si]
	var spec: Dictionary = st["spec"]
	var pairing: String = str(spec.get("pairing", "draw"))
	var seeds: Dictionary = {}
	var ordered: Array = entrants.duplicate()
	if str(spec.get("seed_by", "")) == "rating":
		ordered.sort_custom(func(a: Variant, b: Variant) -> bool: return rating_of(world, str(a)) > rating_of(world, str(b)))
	for i: int in ordered.size():
		seeds[ordered[i]] = i
	st["seeds"] = seeds
	st["out"] = {}
	st["round"] = 0
	st["ties"] = []
	st["log"] = []
	if ordered.size() < 2:
		st["qualified"] = ordered
		st["champion"] = str(ordered[0]) if not ordered.is_empty() else ""
		st["runner_up"] = ""
		st["ranking"] = ordered
		st["status"] = "done"
		_on_stage_done(world, comp, si)
		return
	var slots: Array = []
	match pairing:
		"seeded":
			slots = StageEngine.seeded_slots(ordered)
		"group_cross":
			var g: int = maxi((ordered.size()) / 2, 1)
			slots = StageEngine.group_cross_slots(ordered, g)
		"zone_cross":
			slots = StageEngine.zone_cross_slots(ordered)
		"conference":
			slots = StageEngine.conference_slots(ordered)
		"bracket_order":
			slots = ordered.duplicate()
			if slots.size() % 2 == 1:
				slots.append("")
		"cross_draw":
			slots = _cross_draw(world, comp, ordered, rng)
		_:
			var by_r: Array = ordered.duplicate()
			by_r.sort_custom(func(a: Variant, b: Variant) -> bool: return rating_of(world, str(a)) > rating_of(world, str(b)))
			var p: int = StageEngine.next_pow2(by_r.size())
			var byes: int = p - by_r.size()
			var bye_teams: Array = by_r.slice(0, byes)
			var rest: Array = RngUtil.shuffled(rng, by_r.slice(byes))
			var pairs: Array = []
			for t: Variant in bye_teams:
				pairs.append([t, ""])
			for k: int in range(0, rest.size(), 2):
				pairs.append([rest[k], rest[k + 1] if k + 1 < rest.size() else ""])
			pairs = RngUtil.shuffled(rng, pairs)
			for pr: Array in pairs:
				slots.append_array(pr)
	var p2: int = StageEngine.next_pow2(slots.size())
	while slots.size() < p2:
		slots.append("")
	st["slots"] = slots
	var total: int = 0
	var s: int = slots.size()
	while s >= 2:
		total += 1
		s /= 2
	if spec.has("max_rounds"):
		total = mini(total, int(spec["max_rounds"]))
	st["rounds_total"] = total
	_ko_create_round(world, comp, si)


static func _cross_draw(world: Dictionary, comp: Dictionary, ordered: Array, rng: RandomNumberGenerator) -> Array:
	var half: int = ordered.size() / 2
	var a_side: Array = ordered.slice(0, half)
	var b_side: Array = ordered.slice(half)
	var group_of: Dictionary = {}
	for si: int in (comp["stages"] as Array).size():
		for gi: int in (comp["stages"][si]["groups"] as Array).size():
			for t: Variant in comp["stages"][si]["groups"][gi]["teams"]:
				if not group_of.has(t):
					group_of[t] = gi
	var best: Array = []
	var best_c: int = 1 << 30
	for attempt: int in 30:
		var sa: Array = RngUtil.shuffled(rng, a_side)
		var sb: Array = RngUtil.shuffled(rng, b_side)
		var c: int = 0
		for i: int in mini(sa.size(), sb.size()):
			if group_of.has(sa[i]) and group_of.get(sa[i]) == group_of.get(sb[i], -1):
				c += 2
			if not bool(comp["national"]) and GameData.get_team(str(sa[i])).get("country_id", "") == GameData.get_team(str(sb[i])).get("country_id", "x"):
				c += 1
		if c < best_c:
			best_c = c
			best = []
			for i2: int in maxi(sa.size(), sb.size()):
				best.append(sa[i2] if i2 < sa.size() else "")
				best.append(sb[i2] if i2 < sb.size() else "")
		if c == 0:
			break
	return best


static func _ko_round_dates(world: Dictionary, comp: Dictionary, st: Dictionary, slots: int, legs: int) -> Array:
	var spec: Dictionary = st["spec"]
	var out: Array = []
	if bool(spec.get("auto", false)):
		for i: int in legs:
			out.append(_next_date(world, st))
		return out
	var base: int = int(comp["base_abs"])
	var r: Dictionary = (spec.get("rounds", {}) as Dictionary).get(str(slots), {})
	for d: Variant in r.get("dates", []):
		out.append([base + int(d[0]), int(d[1])])
	while out.size() < legs:
		var last: Array = out[out.size() - 1] if not out.is_empty() else [int(world["abs_week"]), 2]
		out.append([int(last[0]) + 1, int(last[1])])
	for d2: Array in out:
		if int(d2[0]) < int(world["abs_week"]):
			d2[0] = int(world["abs_week"])
	return out


static func _ko_create_round(world: Dictionary, comp: Dictionary, si: int) -> void:
	var st: Dictionary = comp["stages"][si]
	var spec: Dictionary = st["spec"]
	var slots: Array = st["slots"]
	var p: int = slots.size()
	var legs: int = _ko_legs(spec, p)
	var dates: Array = _ko_round_dates(world, comp, st, p, legs)
	var is_final: bool = p == 2
	var neutral: bool = bool(spec.get("neutral_all", false)) or (is_final and bool(spec.get("neutral_final", false)) and legs == 1)
	var rule: String = str(spec.get("final_tie", spec.get("tie", "penalties"))) if is_final else str(spec.get("tie", "penalties"))
	var r: int = int(st["round"])
	var ties: Array = []
	var nfx: int = 0
	for i: int in range(0, p, 2):
		var a: String = str(slots[i])
		var b: String = str(slots[i + 1])
		var tie: Dictionary = {"a": a, "b": b, "legs": legs, "fx": [], "w": "", "rule": rule, "third": false, "slots": p}
		ties.append(tie)
		var ti: int = ties.size() - 1
		if a == "" or b == "":
			tie["w"] = a if a != "" else b
			continue
		if legs == 1:
			(tie["fx"] as Array).append(_add_fixture(world, comp, si, r, -1, ti, 1, a, b, dates[0], neutral, true))
			nfx += 1
		else:
			for leg: int in legs:
				var home: String = b if leg % 2 == 0 else a
				var away: String = a if leg % 2 == 0 else b
				var last_leg: bool = leg == legs - 1
				(tie["fx"] as Array).append(_add_fixture(world, comp, si, r, -1, ti, leg + 1, home, away, dates[mini(leg, dates.size() - 1)],
					false, last_leg))
				nfx += 1
	if is_final and spec.has("third_place") and st.has("sf_losers") and (st["sf_losers"] as Array).size() == 2:
		var tp: Array = spec["third_place"]
		var tdate: Array = [int(comp["base_abs"]) + int(tp[0]), int(tp[1])] if not bool(spec.get("auto", false)) else _next_date(world, st)
		var la: String = str(st["sf_losers"][0])
		var lb: String = str(st["sf_losers"][1])
		var tt: Dictionary = {"a": la, "b": lb, "legs": 1, "fx": [], "w": "", "rule": "penalties", "third": true, "slots": 2}
		ties.append(tt)
		(tt["fx"] as Array).append(_add_fixture(world, comp, si, r, -1, ties.size() - 1, 1, la, lb, tdate, true, true))
		nfx += 1
	st["ties"] = ties
	st["left"] = nfx
	if nfx == 0:
		_ko_round_done(world, comp, si)


static func _ko_tie_check(world: Dictionary, comp: Dictionary, si: int, ti: int) -> void:
	var st: Dictionary = comp["stages"][si]
	var tie: Dictionary = st["ties"][ti]
	var fixtures: Array = comp["fixtures"]
	var ga: int = 0
	var gb: int = 0
	for fi: Variant in tie["fx"]:
		var fx: Dictionary = fixtures[int(fi)]
		if int(fx["hg"]) < 0:
			return
		if str(fx["h"]) == str(tie["a"]):
			ga += int(fx["hg"])
			gb += int(fx["ag"])
		else:
			ga += int(fx["ag"])
			gb += int(fx["hg"])
	var a: String = str(tie["a"])
	var b: String = str(tie["b"])
	var w: String = ""
	if ga > gb:
		w = a
	elif gb > ga:
		w = b
	else:
		var last: Dictionary = fixtures[int(tie["fx"][(tie["fx"] as Array).size() - 1])]
		if int(last["hp"]) >= 0 and int(last["hp"]) != int(last["ap"]):
			w = str(last["h"]) if int(last["hp"]) > int(last["ap"]) else str(last["a"])
		else:
			var seeds: Dictionary = st.get("seeds", {})
			w = a if int(seeds.get(a, 99)) <= int(seeds.get(b, 99)) else b
	tie["w"] = w
	tie["score"] = [ga, gb]
	var loser: String = b if w == a else a
	if not bool(tie["third"]):
		st["out"][loser] = int(st["round"])


static func _ko_round_done(world: Dictionary, comp: Dictionary, si: int) -> void:
	var st: Dictionary = comp["stages"][si]
	var spec: Dictionary = st["spec"]
	var winners: Array = []
	var losers: Array = []
	for tie: Dictionary in st["ties"]:
		if bool(tie["third"]):
			st["third_place"] = tie["w"]
			st["fourth_place"] = tie["b"] if tie["w"] == tie["a"] else tie["a"]
			continue
		winners.append(tie["w"])
		var l: String = str(tie["b"]) if str(tie["w"]) == str(tie["a"]) else str(tie["a"])
		if l != "":
			losers.append(l)
	(st["log"] as Array).append({"slots": (st["slots"] as Array).size(), "ties": (st["ties"] as Array).duplicate(true)})
	st["round"] = int(st["round"]) + 1
	if winners.size() <= 1 or int(st["round"]) >= int(st["rounds_total"]):
		st["qualified"] = winners
		if winners.size() == 1:
			st["champion"] = winners[0]
			st["runner_up"] = losers[0] if not losers.is_empty() else ""
		var ranking: Array = []
		for t: Variant in winners:
			ranking.append(t)
		for t2: Variant in losers:
			ranking.append(t2)
		if st.has("third_place"):
			for t3: Variant in [st["third_place"], st["fourth_place"]]:
				if not t3 in ranking:
					ranking.append(t3)
		var outs: Array = (st["out"] as Dictionary).keys()
		outs.sort_custom(func(x: Variant, y: Variant) -> bool:
			return int(st["out"][x]) > int(st["out"][y]) or (int(st["out"][x]) == int(st["out"][y]) and rating_of(world, str(x)) > rating_of(world, str(y))))
		for t4: Variant in outs:
			if not t4 in ranking:
				ranking.append(t4)
		st["ranking"] = ranking
		st["status"] = "done"
		_on_stage_done(world, comp, si)
		return
	if winners.size() == 2 and spec.has("third_place"):
		st["sf_losers"] = losers
	if bool(spec.get("redraw", false)):
		var rng: RandomNumberGenerator = RngUtil.make("%s|%s|redraw%d" % [world["seed"], comp["id"], int(st["round"])])
		winners = RngUtil.shuffled(rng, winners)
	st["slots"] = winners
	_ko_create_round(world, comp, si)


# ---------------------------------------------------------------------------- fim de fase / edição

static func _stage_results(comp: Dictionary, si: int, g: int) -> Array:
	var out: Array = []
	for fx: Dictionary in comp["fixtures"]:
		if int(fx["s"]) == si and int(fx["g"]) == g and int(fx["hg"]) >= 0:
			out.append([fx["h"], fx["a"], fx["hg"], fx["ag"]])
	return out


static func _league_stage_done(world: Dictionary, comp: Dictionary, si: int) -> void:
	var st: Dictionary = comp["stages"][si]
	var spec: Dictionary = st["spec"]
	var tb: Array = comp["tiebreakers"]
	var groups: Array = st["groups"]
	for gi: int in groups.size():
		var g: Dictionary = groups[gi]
		g["order"] = StageEngine.rank(g["teams"], g["table"], tb, _stage_results(comp, si, gi), str(comp["id"]))
	if groups.size() == 1:
		st["ranking"] = (groups[0]["order"] as Array).duplicate()
		st["qualified"] = (groups[0]["order"] as Array).duplicate()
	else:
		var advance: int = int(spec.get("advance", 2))
		var qualified: Array = []
		var ranking: Array = []
		var maxsize: int = 0
		for g2: Dictionary in groups:
			maxsize = maxi(maxsize, (g2["order"] as Array).size())
		for pos: int in maxsize:
			var at_pos: Array = []
			var merged: Dictionary = {}
			for g3: Dictionary in groups:
				var o: Array = g3["order"]
				if pos < o.size():
					at_pos.append(o[pos])
					merged[o[pos]] = g3["table"][o[pos]]
			if pos < advance:
				qualified.append_array(at_pos)
			elif pos == advance and int(spec.get("best_extra", 0)) > 0:
				var best: Array = StageEngine.rank(at_pos, merged, ["ppg", "gdpg", "gfpg"], [], str(comp["id"]))
				qualified.append_array(best.slice(0, int(spec["best_extra"])))
			ranking.append_array(StageEngine.rank(at_pos, merged, ["ppg", "gdpg", "gfpg"], [], str(comp["id"])))
		st["qualified"] = qualified
		st["ranking"] = ranking
	st["status"] = "done"
	_on_stage_done(world, comp, si)


static func _on_stage_done(world: Dictionary, comp: Dictionary, si: int) -> void:
	var st: Dictionary = comp["stages"][si]
	var spec: Dictionary = st["spec"]
	if spec.has("title") and str(st.get("champion", "")) != "":
		(comp["titles"] as Array).append({"name": str(spec["title"]), "team": str(st["champion"])})
		_news(world, "%s conquista o %s da %s %s!" % [team_name(str(st["champion"])), str(spec["title"]), str(comp["name"]), str(comp["season"])])
	if si + 1 < (comp["stages"] as Array).size():
		_start_stage(world, comp, si + 1)
	else:
		_finish_edition(world, comp)


static func _aggregate_order(comp: Dictionary) -> Array:
	var agg: Dictionary = {}
	for st: Dictionary in comp["stages"]:
		if str(st["type"]) == "knockout":
			continue
		for g: Dictionary in st["groups"]:
			for t: Variant in g["table"]:
				if not agg.has(t):
					agg[t] = StageEngine.new_row()
				var row: Array = g["table"][t]
				for i: int in 7:
					agg[t][i] = int(agg[t][i]) + int(row[i])
	return StageEngine.rank(agg.keys(), agg, ["points", "goal_diff", "goals_for", "wins"], [], str(comp["id"]))


static func _finish_edition(world: Dictionary, comp: Dictionary) -> void:
	var stages: Array = comp["stages"]
	var order: Array = []
	if str(comp["order_mode"]) == "aggregate":
		order = _aggregate_order(comp)
	else:
		for i: int in range(stages.size() - 1, -1, -1):
			var st: Dictionary = stages[i]
			if str(st["type"]) == "knockout" and str(st["spec"].get("decides", "title")) == "promotion":
				continue
			for t: Variant in st["ranking"]:
				if not t in order:
					order.append(t)
	for t2: Variant in comp["teams"]:
		if not t2 in order:
			order.append(t2)
	var last: Dictionary = stages[stages.size() - 1]
	var champion: String = ""
	var runner: String = ""
	var title_ko: bool = str(last["type"]) == "knockout" and str(last["spec"].get("decides", "title")) != "promotion"
	if title_ko:
		champion = str(last.get("champion", ""))
		runner = str(last.get("runner_up", ""))
	if champion == "" and not order.is_empty():
		champion = str(order[0])
		runner = str(order[1]) if order.size() > 1 else ""
	comp["champion"] = champion
	comp["runner_up"] = runner
	comp["final_order"] = order
	var promoted: Array = []
	var relegated: Array = []
	if bool(comp["is_league"]):
		promoted = order.slice(0, int(comp["promotion"]))
		for st2: Dictionary in stages:
			if str(st2["type"]) == "knockout" and str(st2["spec"].get("decides", "")) == "promotion":
				var c2: String = str(st2.get("champion", ""))
				if c2 != "" and not c2 in promoted:
					promoted.append(c2)
		var rel: int = int(comp["relegation"])
		if rel > 0:
			relegated = order.slice(order.size() - rel)
	comp["promoted"] = promoted
	comp["relegated"] = relegated
	comp["status"] = "finished"
	comp["finished_week"] = int(world["abs_week"])
	var ts: Array = top_scorers(world, str(comp["id"]), 1)
	var summary: Dictionary = {
		"inst": comp["id"], "name": comp["name"], "season": comp["season"], "year": comp["year"], "champion": champion,
		"runner_up": runner, "final_order": order, "promoted": promoted, "relegated": relegated,
		"winners": (last.get("qualified", []) as Array).duplicate(), "titles": (comp["titles"] as Array).duplicate(true),
		"top_scorer": ts[0] if not ts.is_empty() else {},
	}
	var def_id: String = str(comp["def_id"])
	if not world["history"].has(def_id):
		world["history"][def_id] = []
	var h: Array = world["history"][def_id]
	h.append(summary)
	if h.size() > HISTORY_KEEP:
		h.remove_at(0)
	if champion != "" and str(comp["kind"]) != "qualifier":
		_news(world, "%s é campeão: %s %s!" % [team_name(champion), str(comp["name"]), str(comp["season"])])
		var trophy: String = "%s %s" % [str(comp["name"]), str(comp["season"])]
		if world["teams"].has(champion):
			(world["teams"][champion]["trophies"] as Array).append(trophy)
			for pid: Variant in world["teams"][champion]["squad"]:
				var p: Dictionary = world["players"].get(str(pid), {})
				if not p.is_empty():
					if not p.has("trophies"):
						p["trophies"] = []
					(p["trophies"] as Array).append(trophy)
		elif world["nations"].has(champion):
			for pid2: Variant in world["nations"][champion]["squad"]:
				var p2: Dictionary = world["players"].get(str(pid2), {})
				if not p2.is_empty():
					if not p2.has("trophies"):
						p2["trophies"] = []
					(p2["trophies"] as Array).append(trophy)


# ============================================================================================ jogos

static func _comp_of_ref(world: Dictionary, ref: String) -> Dictionary:
	var bar: int = ref.find("|")
	if bar < 0:
		return {}
	return world["comps"].get(ref.substr(0, bar), {})


static func _fx(world: Dictionary, ref: String) -> Dictionary:
	var bar: int = ref.find("|")
	if bar < 0:
		return {}
	var c: Dictionary = world["comps"].get(ref.substr(0, bar), {})
	if c.is_empty():
		return {}
	var idx: int = int(ref.substr(bar + 1))
	var fixtures: Array = c["fixtures"]
	return fixtures[idx] if idx >= 0 and idx < fixtures.size() else {}


## Gols anteriores do confronto (para o 2º jogo de ida e volta), do ponto de vista do mandante deste jogo.
## Procura os outros jogos da mesma fase/rodada/confronto (funciona também para rodadas já encerradas).
static func _agg_before(comp: Dictionary, fx: Dictionary) -> Array:
	var t: int = int(fx["t"])
	if t < 0 or int(fx["l"]) <= 1:
		return [0, 0]
	var gh: int = 0
	var ga: int = 0
	for f: Dictionary in _tie_fixtures(comp, fx):
		if int(f["l"]) >= int(fx["l"]) or int(f["hg"]) < 0:
			continue
		if str(f["h"]) == str(fx["h"]):
			gh += int(f["hg"])
			ga += int(f["ag"])
		else:
			gh += int(f["ag"])
			ga += int(f["hg"])
	return [gh, ga]


## Jogos do mesmo confronto de mata-mata (mesma fase, rodada e índice de confronto).
static func _tie_fixtures(comp: Dictionary, fx: Dictionary) -> Array:
	var st: Dictionary = comp["stages"][int(fx["s"])]
	var t: int = int(fx["t"])
	var out: Array = []
	if int(fx["r"]) == int(st.get("round", -1)) and t < (st.get("ties", []) as Array).size():
		for fi: Variant in st["ties"][t]["fx"]:
			out.append(comp["fixtures"][int(fi)])
		return out
	for f: Dictionary in comp["fixtures"]:
		if int(f["s"]) == int(fx["s"]) and int(f["r"]) == int(fx["r"]) and int(f["t"]) == t:
			out.append(f)
	return out


static func _tie_rule(comp: Dictionary, fx: Dictionary) -> String:
	var t: int = int(fx["t"])
	if t < 0:
		return ""
	var st: Dictionary = comp["stages"][int(fx["s"])]
	if int(fx["r"]) == int(st.get("round", -1)) and t < (st.get("ties", []) as Array).size():
		return str(st["ties"][t].get("rule", "penalties"))
	for lg: Dictionary in st.get("log", []):
		var ties: Array = lg["ties"]
		for tie: Dictionary in ties:
			if (str(tie["a"]) == str(fx["h"]) and str(tie["b"]) == str(fx["a"])) or (str(tie["a"]) == str(fx["a"]) and str(tie["b"]) == str(fx["h"])):
				return str(tie.get("rule", "penalties"))
	return "penalties"


static func _play_ref(world: Dictionary, ref: String, result: Dictionary) -> bool:
	var comp: Dictionary = _comp_of_ref(world, ref)
	var fx: Dictionary = _fx(world, ref)
	if fx.is_empty() or int(fx["hg"]) >= 0:
		return false
	var decisive: bool = bool(fx["k"])
	var rule: String = _tie_rule(comp, fx)
	var agg: Array = _agg_before(comp, fx)
	var res: Dictionary = result
	if res.is_empty():
		var rng: RandomNumberGenerator = RngUtil.make(str(world["seed"]) + "|" + ref)
		var opts: Dictionary = {"neutral": bool(fx["n"]), "events": "key",
			"knockout": decisive and rule == "penalties", "agg_home_before": agg[0], "agg_away_before": agg[1]}
		res = MatchSimulator.simulate(team_context(world, str(fx["h"])), team_context(world, str(fx["a"])), rng, opts)
	var hg: int = int(res.get("home_goals", 0))
	var ag: int = int(res.get("away_goals", 0))
	var hp: int = int(res.get("home_pens", -1))
	var ap: int = int(res.get("away_pens", -1))
	if decisive and rule == "penalties" and hg + int(agg[0]) == ag + int(agg[1]) and (hp < 0 or hp == ap):
		# resultado registrado sem pênaltis num jogo decisivo: decide a disputa aqui
		var rng2: RandomNumberGenerator = RngUtil.make(str(world["seed"]) + "|pens|" + ref)
		hp = rng2.randi_range(3, 5)
		ap = hp - 1 if rng2.randf() < 0.5 else hp + 1
		ap = maxi(ap, 0)
	if not (decisive and hg + int(agg[0]) == ag + int(agg[1])):
		hp = -1
		ap = -1
	fx["hg"] = hg
	fx["ag"] = ag
	fx["hp"] = hp
	fx["ap"] = ap
	_apply_stats(world, comp, fx, res)
	_after_fixture(world, comp, fx)
	return true


## Registra o resultado de uma partida jogada (MatchResult do contrato). Retorna false se o jogo não existe/já foi jogado.
static func record_result(world: Dictionary, ref: String, result: Dictionary) -> bool:
	var r: Dictionary = result.duplicate(true)
	# o MatchResult do motor 3D traz "minutes" = minuto final (int) e os minutos por jogador em player_stats
	if not (r.get("minutes", {}) is Dictionary):
		var mins: Dictionary = {}
		var ps: Variant = r.get("player_stats", {})
		if ps is Dictionary:
			for pid: Variant in ps:
				if (ps[pid] is Dictionary):
					mins[str(pid)] = int((ps[pid] as Dictionary).get("minutes", 0))
		r["final_minute"] = r.get("minutes", 90)
		r["minutes"] = mins
	if not r.has("home_pens") or (int(r.get("home_pens", 0)) == 0 and int(r.get("away_pens", 0)) == 0):
		r["home_pens"] = -1
		r["away_pens"] = -1
	return _play_ref(world, ref, r)


static func _after_fixture(world: Dictionary, comp: Dictionary, fx: Dictionary) -> void:
	var si: int = int(fx["s"])
	var stages: Array = comp["stages"]
	if si >= stages.size():
		return
	var st: Dictionary = stages[si]
	match str(st["type"]):
		"league", "groups", "swiss":
			var g: int = int(fx["g"])
			var table: Dictionary = st["groups"][g]["table"]
			var pts: Dictionary = comp["points"]
			StageEngine.add_result(table, str(fx["h"]), str(fx["a"]), int(fx["hg"]), int(fx["ag"]), int(pts.get("win", 3)), int(pts.get("draw", 1)))
			st["left"] = int(st["left"]) - 1
			if int(st["left"]) <= 0 and str(st["status"]) == "running":
				_league_stage_done(world, comp, si)
		"knockout":
			_ko_tie_check(world, comp, si, int(fx["t"]))
			st["left"] = int(st["left"]) - 1
			if int(st["left"]) <= 0 and str(st["status"]) == "running":
				_ko_round_done(world, comp, si)
		_:
			pass


static func _stat_row(p: Dictionary, year_key: String) -> Dictionary:
	if not p.has("stats") or not p["stats"] is Dictionary:
		p["stats"] = {}
	var s: Dictionary = p["stats"]
	if not s.has(year_key):
		s[year_key] = {"apps": 0, "goals": 0, "assists": 0, "minutes": 0, "rating_sum": 0.0, "yellow": 0, "red": 0, "clean_sheets": 0}
	return s[year_key]


static func _apply_stats(world: Dictionary, comp: Dictionary, fx: Dictionary, res: Dictionary) -> void:
	var players: Dictionary = world["players"]
	var year_key: String = str(SeasonCalendar.year_of(int(world["base_year"]), int(fx["w"])))
	var ratings: Dictionary = res.get("ratings", {})
	var minutes: Dictionary = res.get("minutes", {})
	var national: bool = bool(comp.get("national", false))
	var friendly: bool = str(comp["kind"]) == "friendly"
	var side_team: Dictionary = {"home": str(fx["h"]), "away": str(fx["a"])}
	for pid: Variant in ratings:
		var p: Dictionary = players.get(str(pid), {})
		if p.is_empty():
			continue
		var r: float = float(ratings[pid])
		var s: Dictionary = _stat_row(p, year_key)
		s["apps"] = int(s["apps"]) + 1
		s["rating_sum"] = float(s["rating_sum"]) + r
		s["minutes"] = int(s["minutes"]) + int(minutes.get(pid, 90))
		p["form"] = clampi(int(p.get("form", 60)) + roundi((r - 6.4) * 5.0), 20, 99)
		if national:
			p["intl_caps"] = int(p.get("intl_caps", 0)) + 1
	var scorers: Dictionary = comp["scorers"]
	var conceded: Dictionary = {"home": int(fx["ag"]), "away": int(fx["hg"])}
	for e: Dictionary in res.get("events", []):
		var t: String = str(e.get("type", ""))
		var pid2: String = str(e.get("player_id", ""))
		var p2: Dictionary = players.get(pid2, {})
		match t:
			"goal", "penalty_scored":
				if not p2.is_empty():
					var s2: Dictionary = _stat_row(p2, year_key)
					s2["goals"] = int(s2["goals"]) + 1
					if national:
						p2["intl_goals"] = int(p2.get("intl_goals", 0)) + 1
					if not friendly:
						if not scorers.has(pid2):
							scorers[pid2] = [0, 0, str(side_team.get(str(e.get("team", "")), ""))]
						scorers[pid2][0] = int(scorers[pid2][0]) + 1
				var ast: String = str((e.get("extra", {}) as Dictionary).get("assist", ""))
				var pa: Dictionary = players.get(ast, {})
				if not pa.is_empty():
					var s3: Dictionary = _stat_row(pa, year_key)
					s3["assists"] = int(s3["assists"]) + 1
					if not friendly:
						if not scorers.has(ast):
							scorers[ast] = [0, 0, str(side_team.get(str(e.get("team", "")), ""))]
						scorers[ast][1] = int(scorers[ast][1]) + 1
			"yellow":
				if not p2.is_empty():
					var s4: Dictionary = _stat_row(p2, year_key)
					s4["yellow"] = int(s4["yellow"]) + 1
			"red":
				if not p2.is_empty():
					var s5: Dictionary = _stat_row(p2, year_key)
					s5["red"] = int(s5["red"]) + 1
					var stid: String = str(p2.get("team_id", ""))
					if not national and world["teams"].has(stid):
						p2["suspended"] = 1 if bool((e.get("extra", {}) as Dictionary).get("second_yellow", false)) else 2
						var sl: Array = world["teams"][stid].get("susp", [])
						if not pid2 in sl:
							sl.append(pid2)
						world["teams"][stid]["susp"] = sl
						_mark_dirty(world, pid2)
			"injury":
				if not p2.is_empty():
					p2["injury_weeks"] = maxi(int(p2.get("injury_weeks", 0)), int((e.get("extra", {}) as Dictionary).get("weeks", 1)))
					world["injured"][pid2] = true
					_mark_dirty(world, pid2)
	# jogos sem gol sofrido (goleiros e defensores com 60+ minutos)
	var lineups: Dictionary = res.get("lineups", {})
	for side: String in ["home", "away"]:
		if int(conceded[side]) != 0:
			continue
		for pid3: Variant in lineups.get(side, []):
			var p3: Dictionary = players.get(str(pid3), {})
			if p3.is_empty() or int(minutes.get(pid3, 90)) < 60:
				continue
			var g: String = Ratings.position_group(str(p3.get("position", "")))
			if g == "GK" or g == "DEF":
				var s6: Dictionary = _stat_row(p3, year_key)
				s6["clean_sheets"] = int(s6["clean_sheets"]) + 1
	# cumprimento de suspensão (clubes): quem estava suspenso e não jogou cumpre 1 jogo
	if not national:
		for tid: String in [str(fx["h"]), str(fx["a"])]:
			var t: Dictionary = world["teams"].get(tid, {})
			if t.is_empty() or (t.get("susp", []) as Array).is_empty():
				continue
			var keep: Array = []
			for pid4: Variant in t["susp"]:
				var p4: Dictionary = players.get(str(pid4), {})
				if p4.is_empty() or str(p4.get("team_id", "")) != tid:
					continue
				if ratings.has(pid4):
					keep.append(pid4)
					continue
				p4["suspended"] = int(p4.get("suspended", 0)) - 1
				if int(p4["suspended"]) <= 0:
					p4["suspended"] = 0
					_mark_dirty(world, str(pid4), true)
				else:
					keep.append(pid4)
			t["susp"] = keep


# ============================================================================================ amistosos

static func _friendly_comp(world: Dictionary, y: int) -> Dictionary:
	var inst: String = "AMI@%d" % y
	if not world["comps"].has(inst):
		world["comps"][inst] = {
			"id": inst, "def_id": "AMI", "kind": "friendly", "name": "Amistosos internacionais", "season": str(y), "year": y,
			"calendar": "selecoes", "national": true, "country_id": "", "confederation": "", "teams": [],
			"stages": [{"name": "Amistoso", "type": "friendly", "spec": {}, "status": "running", "dates": [], "groups": [],
				"ranking": [], "qualified": [], "left": 0}],
			"stage_index": 0, "fixtures": [], "status": "running", "champion": "", "runner_up": "", "titles": [], "scorers": {},
			"tiebreakers": [], "points": {"win": 3, "draw": 1}, "order_mode": "table", "promotion": 0, "relegation": 0,
			"base_abs": SeasonCalendar.to_abs(int(world["base_year"]), y, 0), "is_league": false, "prestige": 1,
		}
	return world["comps"][inst]


static func _create_friendlies(world: Dictionary, w: int, y: int) -> void:
	var busy: Dictionary = {}
	for ref: Variant in world["week_index"].get(str(w), []):
		var c: Dictionary = _comp_of_ref(world, str(ref))
		if not c.is_empty() and bool(c.get("national", false)):
			var fx: Dictionary = _fx(world, str(ref))
			busy[fx["h"]] = int(busy.get(fx["h"], 0)) + 1
			busy[fx["a"]] = int(busy.get(fx["a"], 0)) + 1
	var comp: Dictionary = _friendly_comp(world, y)
	var rng: RandomNumberGenerator = RngUtil.make("%s|ami|%d" % [world["seed"], w])
	for day: int in [3, 6]:
		var free: Array = []
		for cid: Variant in world["nations"]:
			if int(busy.get(cid, 0)) < (1 if day == 3 else 2):
				free.append(cid)
		var keyed: Array = []
		for cid2: Variant in free:
			keyed.append([rating_of(world, str(cid2)) + rng.randf() * 14.0, cid2])
		keyed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		for i: int in range(0, keyed.size() - 1, 2):
			var a: String = str(keyed[i][1])
			var b: String = str(keyed[i + 1][1])
			if rng.randf() < 0.5:
				var tmp: String = a
				a = b
				b = tmp
			_add_fixture(world, comp, 0, 0, -1, -1, 1, a, b, [w, day], false, false)
			busy[a] = int(busy.get(a, 0)) + 1
			busy[b] = int(busy.get(b, 0)) + 1


static func _close_friendlies(world: Dictionary, y: int) -> void:
	var inst: String = "AMI@%d" % y
	if world["comps"].has(inst):
		var c: Dictionary = world["comps"][inst]
		c["status"] = "finished"
		c["finished_week"] = int(world["abs_week"])


# ============================================================================================ virada de temporada

## Virada anual (chamada automaticamente no fim da semana 27; pode ser chamada pela Carreira ao "fechar a temporada"):
## evolução/declínio, aposentadorias, renovação de contratos, reposição de elencos (jovens da base + reforços),
## força dos times e limpeza de estatísticas antigas.
static func yearly_update(world: Dictionary) -> Dictionary:
	var y: int = current_year(world)
	var report: Dictionary = {"year": y, "retired": [], "new_players": 0}
	var upid: String = str(world["user"].get("player_id", ""))
	for pid: Variant in (world["players"] as Dictionary).keys():
		var p: Dictionary = world["players"][pid]
		p["age"] = y - int(p.get("birth_year", y - 25))
		if str(pid) == upid or bool(p.get("is_user", false)):
			continue
		var st: Dictionary = p.get("stats", {})
		var mins: float = float((st.get(str(y), {}) as Dictionary).get("minutes", 0)) + float((st.get(str(y - 1), {}) as Dictionary).get("minutes", 0)) * 0.5
		var rng: RandomNumberGenerator = RngUtil.make("%s|dev|%s|%d" % [world["seed"], pid, y])
		var lp: int = int(GameData.get_league(str(world["teams"].get(str(p.get("team_id", "")), {}).get("league_id", ""))).get("prestige", 2))
		p["_league_prestige"] = lp
		var r: Dictionary = Progression.yearly_update(p, rng, clampf(mins / 2600.0, 0.0, 1.0))
		if bool(r["retired"]):
			if int(p.get("overall", 0)) >= 80:
				_news(world, "%s (%s) anuncia aposentadoria aos %d anos." % [p["display_name"], team_name(str(p.get("team_id", ""))), int(p["age"])])
			(report["retired"] as Array).append(pid)
			remove_player(world, str(pid))
			continue
		if int(p.get("contract_until", y)) <= y and _auto_contract(world, str(p.get("team_id", ""))):
			p["contract_until"] = y + rng.randi_range(1, 3)
			var league: Dictionary = GameData.get_league(str(world["teams"].get(str(p.get("team_id", "")), {}).get("league_id", "")))
			p["wage"] = Ratings.wage(int(p["overall"]), int(p["age"]), float(league.get("wage_factor", 0.3)),
				int(GameData.get_team(str(p.get("team_id", ""))).get("prestige", 3)))
		p["form"] = roundi(lerpf(float(p.get("form", 60)), 65.0, 0.5))
		for k: Variant in st.keys():
			if int(k) < y - 3:
				st.erase(k)
	for tid: Variant in world["teams"]:
		report["new_players"] = int(report["new_players"]) + _refill_squad(world, str(tid), y)
		refresh_lineup(world, str(tid))
	for mid: Variant in world["managers"]:
		var m: Dictionary = world["managers"][mid]
		m["age"] = int(m.get("age", 50)) + 1
	return report


## Renovação automática de contrato na virada: não vale para jogadores livres (sem clube) nem para o time do técnico
## (lá quem decide é a Carreira de Técnico — TransferMarket.renew / contratos vencidos viram jogadores livres).
static func _auto_contract(world: Dictionary, tid: String) -> bool:
	if tid == "" or not world["teams"].has(tid):
		return false
	return not (bool(world["user"].get("manager", false)) and str(world["user"].get("team_id", "")) == tid)


const REFILL_NEEDS: Dictionary = {"GK": 3, "DEF": 8, "MID": 8, "ATT": 5}
const REFILL_POS: Dictionary = {"GK": ["GOL"], "DEF": ["ZAG", "LD", "ZAG", "LE"], "MID": ["VOL", "MC", "MEI", "MC"], "ATT": ["CA", "PD", "PE", "CA"]}


static func _refill_squad(world: Dictionary, tid: String, y: int) -> int:
	var t: Dictionary = world["teams"][tid]
	if bool(world["user"].get("manager", false)) and str(world["user"].get("team_id", "")) == tid:
		return 0  # Carreira de Técnico: o elenco do usuário só muda por decisões dele (mercado, base)
	var team: Dictionary = GameData.get_team(tid)
	if team.is_empty():
		return 0
	var league: Dictionary = GameData.get_league(str(t.get("league_id", "")))
	var rng: RandomNumberGenerator = RngUtil.make("%s|refill|%s|%d" % [world["seed"], tid, y])
	var squad: Array = team_squad(world, tid)
	var counts: Dictionary = {"GK": 0, "DEF": 0, "MID": 0, "ATT": 0}
	for p: Dictionary in squad:
		var g: String = Ratings.position_group(str(p.get("position", "MC")))
		counts[g] = int(counts[g]) + 1
	var base_r: float = float(team.get("rating", 65))
	var plan: Array = []
	# 1–2 jovens promovidos da base todo ano
	var intake: int = 1 + (1 if rng.randf() < 0.5 else 0)
	var groups: Array = ["DEF", "MID", "ATT", "MID", "DEF", "ATT"]
	for i: int in intake:
		plan.append([str(groups[rng.randi_range(0, groups.size() - 1)]), true])
	for g2: String in REFILL_NEEDS:
		var missing: int = int(REFILL_NEEDS[g2]) - int(counts[g2])
		for k: int in missing:
			plan.append([g2, false])
	while squad.size() + plan.size() < 24:
		plan.append([str(groups[rng.randi_range(0, groups.size() - 1)]), false])
	var added: int = 0
	var seq: int = 0
	for e: Array in plan:
		var g3: String = str(e[0])
		var youth: bool = bool(e[1])
		var plist: Array = REFILL_POS[g3]
		var pos: String = str(plist[rng.randi_range(0, plist.size() - 1)])
		var age: int = rng.randi_range(17, 19) if youth else RngUtil.normal_int(rng, 26.0, 3.5, 20, 32)
		var ovr: float = rng.randfn(base_r - 13.0 + float(team.get("youth_rating", 60) - 60) * 0.1, 3.0) if youth else rng.randfn(base_r - 3.5, 3.0)
		var talent: float = clampf(rng.randf() + float(team.get("youth_rating", 60) - 60) / 80.0, 0.0, 1.0) if youth else -1.0
		var p2: Dictionary = SquadGenerator.generate_player(rng, {
			"id": "%s-%d-N%02d" % [tid, y, seq], "position": pos, "overall": roundi(ovr), "age": age,
			"nationality": SquadGenerator.pick_nationality(rng, team, league), "team_id": tid, "year": y, "talent": talent,
			"league_prestige": int(league.get("prestige", 2)), "wage_factor": float(league.get("wage_factor", 0.3)),
			"team_prestige": int(team.get("prestige", 2)), "team_color": str(team.get("colors", {}).get("primary", "")),
		})
		seq += 1
		if youth:
			p2["from_youth"] = true
		p2["number"] = 0
		add_player(world, p2, tid)
		added += 1
	# elenco inchado: libera os mais fracos e velhos
	var sq2: Array = team_squad(world, tid)
	if sq2.size() > 29:
		sq2.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.get("overall", 0)) - float(maxi(int(a.get("age", 25)) - 30, 0)) * 2.0 < float(b.get("overall", 0)) - float(maxi(int(b.get("age", 25)) - 30, 0)) * 2.0)
		var upid: String = str(world["user"].get("player_id", ""))
		for i2: int in sq2.size() - 28:
			var q: Dictionary = sq2[i2]
			if str(q["id"]) != upid and str(q.get("position", "")) != "GOL":
				remove_player(world, str(q["id"]))
	return added


# ============================================================================================ consultas de calendário / tabelas

## Informações legíveis de um jogo. ref = "<id da edição>|<índice>".
static func fixture_info(world: Dictionary, ref: String) -> Dictionary:
	var comp: Dictionary = _comp_of_ref(world, ref)
	var fx: Dictionary = _fx(world, ref)
	if fx.is_empty():
		return {}
	var base_year: int = int(world["base_year"])
	var w: int = int(fx["w"])
	var y: int = SeasonCalendar.year_of(base_year, w)
	var wk: int = SeasonCalendar.week_of_year(w)
	var st: Dictionary = comp["stages"][int(fx["s"])]
	var round_name: String = ""
	var ko_slots: int = 0
	match str(st["type"]):
		"league", "swiss":
			round_name = "%dª rodada" % (int(fx["r"]) + 1)
		"groups":
			round_name = "%s · %dª rodada" % [str(st["groups"][int(fx["g"])]["name"]), int(fx["r"]) + 1]
		"knockout":
			var ties: Array = st.get("ties", [])
			var slots: int = 2
			var third: bool = false
			var tie_legs: int = 1
			if int(fx["t"]) >= 0 and int(fx["t"]) < ties.size():
				slots = int(ties[int(fx["t"])].get("slots", 2))
				third = bool(ties[int(fx["t"])].get("third", false))
				tie_legs = int(ties[int(fx["t"])].get("legs", 1))
			round_name = "Disputa de 3º lugar" if third else StageEngine.round_name(slots)
			ko_slots = slots
			if tie_legs > 1:
				round_name += " (%s)" % ("ida" if int(fx["l"]) == 1 else "volta")
		_:
			round_name = "Amistoso"
	var played: bool = int(fx["hg"]) >= 0
	return {
		"ref": ref, "comp_id": str(comp["id"]), "def_id": str(comp["def_id"]), "comp_name": str(comp["name"]),
		"season": str(comp["season"]), "kind": str(comp["kind"]), "is_national": bool(comp.get("national", false)),
		"stage_name": str(st["name"]), "round_name": round_name,
		"abs_week": w, "year": y, "week_of_year": wk, "day": int(fx["d"]), "date_label": SeasonCalendar.date_label(y, wk, int(fx["d"])),
		"home": str(fx["h"]), "away": str(fx["a"]), "home_name": team_name(str(fx["h"])), "away_name": team_name(str(fx["a"])),
		"played": played, "home_goals": int(fx["hg"]), "away_goals": int(fx["ag"]), "home_pens": int(fx["hp"]),
		"away_pens": int(fx["ap"]), "neutral": bool(fx["n"]), "leg": int(fx["l"]), "decisive": bool(fx["k"]),
		"tie_rule": _tie_rule(comp, fx), "agg_before": _agg_before(comp, fx), "ko_slots": ko_slots, "stage_type": str(st["type"]),
	}


## Jogos de uma semana (padrão: a atual), em ordem de dia.
static func fixtures_in_week(world: Dictionary, abs_week: int = -1) -> Array:
	var w: int = int(world["abs_week"]) if abs_week < 0 else abs_week
	var out: Array = []
	for ref: Variant in world["week_index"].get(str(w), []):
		var info: Dictionary = fixture_info(world, str(ref))
		if not info.is_empty():
			out.append(info)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["day"]) < int(b["day"]))
	return out


## Próximos jogos (não jogados) do time/seleção a partir da semana atual, em ordem cronológica.
static func team_fixtures(world: Dictionary, team_id: String, count: int = 10, max_weeks: int = 80) -> Array:
	var out: Array = []
	var w0: int = int(world["abs_week"])
	for w: int in range(w0, w0 + max_weeks):
		var refs: Array = world["week_index"].get(str(w), [])
		var wk_list: Array = []
		for ref: Variant in refs:
			var fx: Dictionary = _fx(world, str(ref))
			if fx.is_empty() or int(fx["hg"]) >= 0:
				continue
			if str(fx["h"]) == team_id or str(fx["a"]) == team_id:
				wk_list.append(fixture_info(world, str(ref)))
		wk_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["day"]) < int(b["day"]))
		out.append_array(wk_list)
		if out.size() >= count:
			return out.slice(0, count)
	return out


static func next_fixture(world: Dictionary, team_id: String) -> Dictionary:
	var l: Array = team_fixtures(world, team_id, 1)
	return l[0] if not l.is_empty() else {}


## Resultados já jogados do time nas edições ativas (mais recentes primeiro).
static func team_results(world: Dictionary, team_id: String, count: int = 10) -> Array:
	var out: Array = []
	for inst: Variant in world["comps"]:
		var c: Dictionary = world["comps"][inst]
		var fixtures: Array = c["fixtures"]
		for i: int in fixtures.size():
			var fx: Dictionary = fixtures[i]
			if int(fx["hg"]) >= 0 and (str(fx["h"]) == team_id or str(fx["a"]) == team_id):
				out.append(fixture_info(world, "%s|%d" % [inst, i]))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["abs_week"]) * 10 + int(a["day"]) > int(b["abs_week"]) * 10 + int(b["day"]))
	return out.slice(0, count)


## MatchConfig pronto para a partida 3D a partir de um jogo do calendário.
static func match_config(world: Dictionary, ref: String, overrides: Dictionary = {}) -> Dictionary:
	var info: Dictionary = fixture_info(world, ref)
	if info.is_empty():
		return {}
	var hc: Dictionary = team_context(world, str(info["home"]))
	var ac: Dictionary = team_context(world, str(info["away"]))
	var stadium: Dictionary = GameData.get_team(str(info["home"])).get("stadium", {})
	if bool(info["is_national"]):
		stadium = {"name": "Estádio Nacional (%s)" % team_name(str(info["home"])), "type": "arena_moderna", "capacity": 60000}
	if bool(info["neutral"]):
		stadium = {"name": "Estádio da Final", "type": "arena_moderna", "capacity": 70000}
	var decisive_pens: bool = bool(info["decisive"]) and str(info["tie_rule"]) == "penalties"
	var cfg: Dictionary = {
		"home_squad": hc["players"], "away_squad": ac["players"],
		"home_formation": hc["formation"], "away_formation": ac["formation"],
		"competition_id": info["comp_id"], "competition_name": "%s %s" % [info["comp_name"], info["season"]],
		"stage_name": info["round_name"], "stadium": stadium,
		"extra_time": decisive_pens, "penalties": decisive_pens,
		"fixture_ref": ref, "agg_home_before": info["agg_before"][0], "agg_away_before": info["agg_before"][1],
	}
	for k: Variant in overrides:
		cfg[k] = overrides[k]
	return GameState.build_match_config(str(info["home"]), str(info["away"]), cfg)


## Edição atual (ou última) de uma competição/liga: id da instância ("BRA_1@2027").
static func edition_id(world: Dictionary, def_id: String) -> String:
	return str(world["edition_of"].get(def_id, ""))


static func get_competition(world: Dictionary, comp_id: String) -> Dictionary:
	if world["comps"].has(comp_id):
		return world["comps"][comp_id]
	return world["comps"].get(edition_id(world, comp_id), {})


## Tabela legível de uma fase de grupos/pontos corridos. comp_id aceita a instância ou o id da competição (edição atual).
## stage = índice da fase (-1 = fase atual), group = índice do grupo.
static func standings(world: Dictionary, comp_id: String, group: int = 0, stage: int = -1) -> Array[Dictionary]:
	var c: Dictionary = get_competition(world, comp_id)
	var out: Array[Dictionary] = []
	if c.is_empty():
		return out
	var si: int = int(c["stage_index"]) if stage < 0 else stage
	var stages: Array = c["stages"]
	while si >= 0 and str(stages[si]["type"]) == "knockout" and stage < 0:
		si -= 1
	if si < 0:
		return out
	var st: Dictionary = stages[si]
	var groups: Array = st["groups"]
	if group >= groups.size():
		return out
	var g: Dictionary = groups[group]
	var order: Array = g.get("order", [])
	if order.is_empty() or str(st["status"]) != "done":
		order = StageEngine.rank(g["teams"], g["table"], c["tiebreakers"], _stage_results(c, si, group), str(c["id"]))
	out = StageEngine.table_rows(order, g["table"])
	for row: Dictionary in out:
		row["team_name"] = team_name(str(row["team_id"]))
	return out


## Artilharia: [{player_id, name, team_id, goals, assists}]
static func top_scorers(world: Dictionary, comp_id: String, n: int = 10) -> Array:
	var c: Dictionary = get_competition(world, comp_id)
	var out: Array = []
	if c.is_empty():
		return out
	var sc: Dictionary = c["scorers"]
	var ids: Array = sc.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		return int(sc[a][0]) > int(sc[b][0]) or (int(sc[a][0]) == int(sc[b][0]) and int(sc[a][1]) > int(sc[b][1])))
	for pid: Variant in ids.slice(0, n):
		if int(sc[pid][0]) <= 0:
			break
		var p: Dictionary = world["players"].get(str(pid), {})
		out.append({"player_id": str(pid), "name": str(p.get("display_name", "?")), "team_id": str(sc[pid][2]),
			"goals": int(sc[pid][0]), "assists": int(sc[pid][1])})
	return out


## Resumo de uma edição: {id, name, season, status, stage, champion, runner_up, titles}
static func competition_info(world: Dictionary, comp_id: String) -> Dictionary:
	var c: Dictionary = get_competition(world, comp_id)
	if c.is_empty():
		return {}
	var st: Dictionary = c["stages"][int(c["stage_index"])]
	return {"id": c["id"], "def_id": c["def_id"], "name": c["name"], "season": c["season"], "kind": c["kind"],
		"status": c["status"], "stage": st["name"], "stage_type": st["type"], "champion": c["champion"],
		"runner_up": c["runner_up"], "titles": c["titles"], "teams": (c["teams"] as Array).size()}


## Edições em andamento em que o time/seleção está inscrito.
static func competitions_for_team(world: Dictionary, team_id: String) -> Array:
	var out: Array = []
	for inst: Variant in world["comps"]:
		var c: Dictionary = world["comps"][inst]
		if str(c["status"]) == "running" and team_id in c["teams"]:
			out.append(str(inst))
	return out


static func history(world: Dictionary, def_id: String) -> Array:
	return world["history"].get(def_id, [])


## Estatística resumida do jogador (soma de todos os anos guardados ou de um ano).
static func player_season_stats(player: Dictionary, year: int = -1) -> Dictionary:
	var tot: Dictionary = {"apps": 0, "goals": 0, "assists": 0, "minutes": 0, "yellow": 0, "red": 0, "clean_sheets": 0, "avg_rating": 0.0}
	var rs: float = 0.0
	var stats: Dictionary = player.get("stats", {})
	for k: Variant in stats:
		if year >= 0 and int(k) != year:
			continue
		var s: Dictionary = stats[k]
		for f: String in ["apps", "goals", "assists", "minutes", "yellow", "red", "clean_sheets"]:
			tot[f] = int(tot[f]) + int(s.get(f, 0))
		rs += float(s.get("rating_sum", 0.0))
	if int(tot["apps"]) > 0:
		tot["avg_rating"] = snappedf(rs / float(tot["apps"]), 0.01)
	return tot


## Simula até a semana absoluta `abs_week` (exclusiva).
static func simulate_until(world: Dictionary, abs_week: int) -> void:
	while int(world["abs_week"]) < abs_week:
		advance_week(world)


# ============================================================================================ usuário / persistência

## Registra o time e/ou jogador do usuário (o jogador do usuário não evolui pela IA na virada anual —
## a Carreira usa Progression — e é sempre considerado na convocação).
static func set_user(world: Dictionary, team_id: String, player_id: String = "") -> void:
	world["user"] = {"team_id": team_id, "player_id": player_id}
	if player_id != "" and world["players"].has(player_id):
		world["players"][player_id]["is_user"] = true


## Salva o world em binário comprimido: var_to_bytes do Dictionary inteiro + zstd num bloco só (bem melhor que os
## blocos pequenos do FileAccess.open_compressed). Formato: "RAEW" + versão(u32) + tamanho original(u64) + dados.
## Recomendado para a Carreira: guardar o world em user://saves/world_<slot>.bin e só o resto no JSON do slot.
const SAVE_MAGIC := "RAEW"


static func save_world(world: Dictionary, path: String) -> bool:
	var dir: String = path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var raw: PackedByteArray = var_to_bytes(world)
	var packed: PackedByteArray = raw.compress(FileAccess.COMPRESSION_ZSTD)
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("save_world: não abriu %s" % tmp)
		return false
	f.store_buffer(SAVE_MAGIC.to_ascii_buffer())
	f.store_32(WORLD_VERSION)
	f.store_64(raw.size())
	f.store_buffer(packed)
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)
	return DirAccess.rename_absolute(tmp, path) == OK


## Carrega um world salvo por save_world ({} se não existir/for inválido).
static func load_world(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 16:
		return {}
	if f.get_buffer(4).get_string_from_ascii() != SAVE_MAGIC:
		f.close()
		return {}
	f.get_32()
	var size: int = f.get_64()
	var packed: PackedByteArray = f.get_buffer(f.get_length() - 16)
	f.close()
	var raw: PackedByteArray = packed.decompress(size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size:
		return {}
	var v: Variant = bytes_to_var(raw)
	if v is Dictionary and int((v as Dictionary).get("version", 0)) >= 1:
		return v
	return {}
