class_name CareerMarket
extends RefCounted
## Contratos e mercado da Carreira de Jogador (Agente 8): proposta do 1º contrato profissional (só a partir dos 17
## anos), renovação, transferências, empréstimos, pedido de transferência e agente. Toda mudança de clube passa por
## CompetitionRunner.transfer_player / add_player (o jogador nunca fica em dois elencos).
## Oferta: {id, kind ("profissional"|"transferencia"|"emprestimo"|"renovacao"), team_id, wage (semanal, €), years,
##   role ("titular"|"rotacao"|"reserva"|"promessa"), fee (€), week (criada), expires (abs_week), status
##   ("aberta"|"aceita"|"recusada"|"expirada"), loan_weeks}

const WINDOWS: Array = [[0, 7], [26, 35]]
const ROLE_NAMES: Dictionary = {"titular": "Titular", "rotacao": "Rotação", "reserva": "Reserva", "promessa": "Promessa"}
const KIND_NAMES: Dictionary = {"profissional": "Contrato profissional", "transferencia": "Transferência",
	"emprestimo": "Empréstimo", "renovacao": "Renovação"}


static func in_window(abs_week: int) -> bool:
	var wk: int = SeasonCalendar.week_of_year(abs_week)
	for win: Variant in WINDOWS:
		if wk >= int((win as Array)[0]) and wk <= int((win as Array)[1]):
			return true
	return false


static func open_offers(c: Dictionary) -> Array:
	var out: Array = []
	for o: Variant in c.get("offers", []):
		if str((o as Dictionary).get("status", "")) == "aberta":
			out.append(o)
	return out


static func find_offer(c: Dictionary, oid: String) -> Dictionary:
	for o: Variant in c.get("offers", []):
		if str((o as Dictionary).get("id", "")) == oid:
			return o
	return {}


static func _league_info(tid: String) -> Dictionary:
	return GameData.get_league(str(GameData.get_team(tid).get("league_id", "")))


## Papel esperado no elenco pelo overall do jogador comparado aos titulares do clube.
static func expected_role(world: Dictionary, tid: String, p: Dictionary) -> String:
	var t: Dictionary = world["teams"].get(tid, {})
	var g: String = Ratings.position_group(str(p.get("position", "MC")))
	var vals: Array[int] = []
	for pid: Variant in t.get("lineup", []):
		var q: Dictionary = world["players"].get(str(pid), {})
		if Ratings.position_group(str(q.get("position", ""))) == g and str(pid) != str(p["id"]):
			vals.append(int(q.get("overall", 0)))
	var ref: float = float(t.get("rating", 60))
	if not vals.is_empty():
		vals.sort()
		ref = float(vals[0])
	var d: float = float(int(p.get("overall", 50))) - ref
	if int(p.get("age", 20)) <= 19 and d < -6.0:
		return "promessa"
	if d >= -1.0:
		return "titular"
	if d >= -5.0:
		return "rotacao"
	return "reserva"


static func _make_offer(c: Dictionary, world: Dictionary, kind: String, tid: String, p: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var league: Dictionary = _league_info(tid)
	var team: Dictionary = GameData.get_team(tid)
	var wage: int = Ratings.wage(int(p.get("overall", 50)), int(p.get("age", 18)), float(league.get("wage_factor", 0.4)),
		int(team.get("prestige", 2)))
	wage = int(float(wage) * rng.randf_range(1.0, 1.3) * (1.1 if bool(c.get("agent", {}).get("hired", false)) else 1.0))
	var seq: int = int(c.get("offer_seq", 0)) + 1
	c["offer_seq"] = seq
	var w: int = int(world["abs_week"])
	var fee: int = 0
	if kind == "transferencia":
		fee = Ratings.round_money(float(p.get("value", 100000)) * rng.randf_range(0.85, 1.35))
	var years: int = rng.randi_range(2, 5) if kind != "emprestimo" else 0
	if kind == "profissional":
		years = rng.randi_range(2, 3)
	return {"id": "O%d" % seq, "kind": kind, "team_id": tid, "wage": maxi(wage, 150), "years": years,
		"role": expected_role(world, tid, p), "fee": fee, "week": w, "expires": w + (6 if kind != "renovacao" else 12),
		"status": "aberta", "loan_weeks": 26 if kind == "emprestimo" else 0}


static func _add(c: Dictionary, o: Dictionary) -> Dictionary:
	var arr: Array = c.get("offers", [])
	for e: Variant in arr:
		var ed: Dictionary = e
		if str(ed["status"]) == "aberta" and str(ed["team_id"]) == str(o["team_id"]) and str(ed["kind"]) == str(o["kind"]):
			return {}
	arr.push_front(o)
	while arr.size() > 24:
		arr.pop_back()
	c["offers"] = arr
	return o


## Clubes interessados: força perto do overall do jogador, fora do clube atual (preferência pelo país e confederação).
static func _candidate_clubs(world: Dictionary, p: Dictionary, exclude: Array, lo: float, hi: float, rng: RandomNumberGenerator,
		country_first: String = "") -> Array:
	var out: Array = []
	for tid: Variant in world["teams"]:
		var id: String = str(tid)
		if id in exclude:
			continue
		var r: float = float(world["teams"][id].get("rating", 60))
		if r < lo or r > hi:
			continue
		out.append(id)
	out = RngUtil.shuffled(rng, out)
	if country_first != "":
		out.sort_custom(func(a: String, b: String) -> bool:
			return int(GameData.get_team(a).get("country_id", "") == country_first) > int(GameData.get_team(b).get("country_id", "") == country_first))
	return out


## Base → profissional: a partir dos 17 anos, conforme o desempenho, chegam as propostas (clube formador e outros).
## Aos 18 o clube formador SEMPRE oferece. Retorna as ofertas criadas.
static func check_pro_offers(c: Dictionary, world: Dictionary, p: Dictionary, force: bool = false) -> Array:
	var made: Array = []
	if str(c.get("phase", "")) != "youth" or int(p.get("age", 15)) < 17:
		return made
	var w: int = int(world["abs_week"])
	var wk: int = SeasonCalendar.week_of_year(w)
	var avg: float = PlayerCareer.season_avg(c)
	var good: bool = avg >= 6.9 or int(p.get("overall", 0)) >= 60
	var flags: Dictionary = c.get("flags", {})
	var due: bool = force or int(p.get("age", 15)) >= 18 or (good and wk >= 20) or wk >= 44
	if not due or int(flags.get("pro_offer_week", -99)) > w - 8:
		return made
	flags["pro_offer_week"] = w
	c["flags"] = flags
	var rng: RandomNumberGenerator = RngUtil.make("%s|pro|%d" % [c.get("seed", ""), w])
	var home: String = str(c.get("formation_club_id", c.get("club_id", "")))
	var o: Dictionary = _add(c, _make_offer(c, world, "profissional", home, p, rng))
	if not o.is_empty():
		made.append(o)
	if good:
		var ovr: float = float(p.get("overall", 55))
		var n: int = 1 + (1 if avg >= 7.2 else 0) + (1 if ovr >= 64 else 0)
		var cand: Array = _candidate_clubs(world, p, [home], ovr - 4.0, ovr + 10.0, rng, str(p.get("nationality", "")))
		for i: int in mini(n, cand.size()):
			var o2: Dictionary = _add(c, _make_offer(c, world, "profissional", str(cand[i]), p, rng))
			if not o2.is_empty():
				made.append(o2)
	return made


## Semana a semana (profissional): propostas de outros clubes na janela, empréstimo para quem joga pouco e
## renovação perto do fim do contrato. Retorna as ofertas novas.
static func weekly_offers(c: Dictionary, world: Dictionary, p: Dictionary) -> Array:
	var made: Array = []
	if str(c.get("phase", "")) != "pro":
		return made
	var w: int = int(world["abs_week"])
	var y: int = CompetitionRunner.current_year(world)
	var wk: int = SeasonCalendar.week_of_year(w)
	var rng: RandomNumberGenerator = RngUtil.make("%s|mkt|%d" % [c.get("seed", ""), w])
	for o: Variant in c.get("offers", []):
		var od: Dictionary = o
		if str(od["status"]) == "aberta" and int(od["expires"]) < w:
			od["status"] = "expirada"
	var contract: Dictionary = c.get("contract", {})
	var club: String = str(c.get("club_id", ""))
	# renovação: último ano de contrato, a partir de junho
	if str(contract.get("kind", "")) != "emprestimo" and int(contract.get("until", y + 5)) <= y and wk >= 22 \
			and CareerCoach.trust(c) >= 30.0:
		var o1: Dictionary = _add(c, _make_offer(c, world, "renovacao", club, p, rng))
		if not o1.is_empty():
			made.append(o1)
	if not in_window(w):
		return made
	var rep: float = float(c.get("reputation", 10))
	var agent: bool = bool(c.get("agent", {}).get("hired", false))
	var chance: float = 0.12 + rep / 400.0 + (0.12 if agent else 0.0) + (0.25 if bool(c.get("transfer_requested", false)) else 0.0)
	var ovr: float = float(p.get("overall", 55))
	var exclude: Array = [club, str(c.get("parent_club_id", ""))]
	if rng.randf() < chance:
		var cand: Array = _candidate_clubs(world, p, exclude, ovr - 6.0, ovr + 6.0 + rep / 20.0, rng)
		if not cand.is_empty():
			var o2: Dictionary = _add(c, _make_offer(c, world, "transferencia", str(cand[0]), p, rng))
			if not o2.is_empty():
				made.append(o2)
	# empréstimo: jovem que joga pouco
	var s: Dictionary = c.get("season", {})
	var share: float = float(s.get("minutes", 0)) / maxf(float(s.get("team_games", 1)) * 90.0, 1.0)
	if int(p.get("age", 20)) <= 22 and int(s.get("team_games", 0)) >= 4 and share < 0.35 and str(contract.get("kind", "")) != "emprestimo" \
			and rng.randf() < 0.35:
		var cand2: Array = _candidate_clubs(world, p, exclude, ovr - 12.0, ovr - 1.0, rng, str(p.get("nationality", "")))
		if not cand2.is_empty():
			var o3: Dictionary = _add(c, _make_offer(c, world, "emprestimo", str(cand2[0]), p, rng))
			if not o3.is_empty():
				made.append(o3)
	return made


## Pede transferência: o clube passa a ouvir propostas (mais ofertas), mas o técnico perde confiança.
static func request_transfer(c: Dictionary) -> void:
	if bool(c.get("transfer_requested", false)):
		return
	c["transfer_requested"] = true
	CareerCoach.add_trust(c, -12.0)
	CareerCoach.add_message(c, "transfer_request", {"name": PlayerCareer.player_name(c)})


static func hire_agent(c: Dictionary) -> void:
	var rng: RandomNumberGenerator = RngUtil.make("%s|agent" % c.get("seed", ""))
	var nm: Dictionary = SquadGenerator.make_name(rng, GameData.name_pool("pt_br"))
	c["agent"] = {"hired": true, "name": "%s %s" % [nm.get("first_name", "Carlos"), nm.get("last_name", "Silva")], "fee_pct": 5}


## Contraproposta: pede `wage` (semanal). O clube aceita se o aumento couber no interesse (prestígio × reputação).
## Retorna {accepted, offer}.
static func counter(c: Dictionary, oid: String, wage: int, years: int) -> Dictionary:
	var o: Dictionary = find_offer(c, oid)
	if o.is_empty() or str(o["status"]) != "aberta":
		return {"accepted": false, "offer": o}
	var ratio: float = float(wage) / maxf(float(o["wage"]), 1.0)
	var rng: RandomNumberGenerator = RngUtil.make("%s|ctr|%s|%d" % [c.get("seed", ""), oid, wage])
	var limit: float = 1.12 + float(c.get("reputation", 10)) / 400.0 + (0.08 if bool(c.get("agent", {}).get("hired", false)) else 0.0)
	var ok: bool = ratio <= limit or rng.randf() < clampf((limit + 0.15 - ratio) * 2.0, 0.0, 0.6)
	if ok:
		o["wage"] = wage
		o["years"] = clampi(years, 1, 5)
	else:
		o["status"] = "recusada"
		o["reason"] = "O clube não aceitou a contraproposta."
	return {"accepted": ok, "offer": o}


static func reject(c: Dictionary, oid: String) -> void:
	var o: Dictionary = find_offer(c, oid)
	if not o.is_empty() and str(o["status"]) == "aberta":
		o["status"] = "recusada"


## Aceita uma oferta (atômico): valida, move o jogador de elenco, atualiza contrato/clube/técnico/histórico.
## Retorna {ok, reason}.
static func accept(c: Dictionary, world: Dictionary, oid: String) -> Dictionary:
	var o: Dictionary = find_offer(c, oid)
	if o.is_empty() or str(o["status"]) != "aberta":
		return {"ok": false, "reason": "Proposta indisponível"}
	var pid: String = str(c.get("player_id", ""))
	var p: Dictionary = CompetitionRunner.get_player(world, pid)
	if p.is_empty():
		return {"ok": false, "reason": "Jogador não encontrado"}
	var kind: String = str(o["kind"])
	var tid: String = str(o["team_id"])
	if not world["teams"].has(tid):
		return {"ok": false, "reason": "Clube inválido"}
	if kind == "profissional" and int(p.get("age", 15)) < 17:
		return {"ok": false, "reason": "Contrato profissional só a partir dos 17 anos"}
	var y: int = CompetitionRunner.current_year(world)
	var w: int = int(world["abs_week"])
	var old_club: String = str(c.get("club_id", ""))
	match kind:
		"renovacao":
			pass
		"profissional":
			_leave_youth(world, pid, old_club)
			p["youth"] = false
			CompetitionRunner.add_player(world, p, tid)
			c["phase"] = "pro"
		"emprestimo":
			c["parent_club_id"] = old_club
			c["loan_until"] = w + int(o.get("loan_weeks", 26))
			CompetitionRunner.transfer_player(world, pid, tid)
		_:
			c["parent_club_id"] = ""
			c.erase("loan_until")
			CompetitionRunner.transfer_player(world, pid, tid)
	o["status"] = "aceita"
	var wage_k: float = float(o["wage"])
	p["wage"] = int(wage_k)
	if kind != "emprestimo":
		p["contract_until"] = y + int(o["years"])
	c["contract"] = {"team_id": tid if kind != "emprestimo" else str(c.get("parent_club_id", tid)), "wage": int(wage_k),
		"until": int(p.get("contract_until", y + 1)), "role": str(o.get("role", "rotacao")), "kind": kind if kind != "renovacao" else
		str(c.get("contract", {}).get("kind", "profissional")), "signed_year": y}
	if kind != "renovacao":
		_change_club(c, world, tid, kind)
		c["transfer_requested"] = false
		for e: Variant in c.get("offers", []):
			var ed: Dictionary = e
			if str(ed["status"]) == "aberta" and str(ed["kind"]) != "renovacao":
				ed["status"] = "expirada"
	else:
		CareerCoach.add_trust(c, 3.0)
	PlayerCareer.add_log(c, "%s: %s (%s/sem até %d)." % [KIND_NAMES.get(kind, kind), CompetitionRunner.team_name(tid),
		Ratings.format_money(int(wage_k)), int(p.get("contract_until", y))])
	PlayerCareer.refresh_summary(c)
	return {"ok": true, "reason": ""}


static func _leave_youth(world: Dictionary, pid: String, tid: String) -> void:
	var t: Dictionary = world["teams"].get(tid, {})
	if not t.is_empty():
		(t["youth"] as Array).erase(pid)


## Troca de clube: técnico, confiança, histórico de clubes e apresentação pendente (cinemática).
static func _change_club(c: Dictionary, world: Dictionary, tid: String, kind: String) -> void:
	var y: int = CompetitionRunner.current_year(world)
	var hist: Dictionary = c.get("history", {})
	var clubs: Array = hist.get("clubs", [])
	if not clubs.is_empty():
		var last: Dictionary = clubs[clubs.size() - 1]
		if int(last.get("to", 0)) == 0:
			last["to"] = y
	clubs.append({"team_id": tid, "from": y, "to": 0, "kind": kind})
	hist["clubs"] = clubs
	c["history"] = hist
	c["club_id"] = tid
	var t: Dictionary = world["teams"].get(tid, {})
	c["coach_id"] = str(t.get("manager_id", ""))
	var role: String = str(c.get("contract", {}).get("role", "rotacao"))
	c["trust"] = {"titular": 60.0, "rotacao": 50.0, "reserva": 42.0, "promessa": 45.0}.get(role, 50.0)
	var flags: Dictionary = c.get("flags", {})
	flags["presentation"] = tid
	c["flags"] = flags
	t["dirty"] = true
	CareerCoach.add_message(c, "welcome", {"name": PlayerCareer.player_name(c)})


## Fim de empréstimo: volta ao clube dono do contrato.
static func check_loan_return(c: Dictionary, world: Dictionary) -> bool:
	if not c.has("loan_until") or int(world["abs_week"]) < int(c["loan_until"]):
		return false
	var parent: String = str(c.get("parent_club_id", ""))
	c.erase("loan_until")
	if parent == "" or not world["teams"].has(parent):
		return false
	CompetitionRunner.transfer_player(world, str(c["player_id"]), parent)
	c["parent_club_id"] = ""
	var ct: Dictionary = c.get("contract", {})
	ct["kind"] = "profissional"
	_change_club(c, world, parent, "retorno")
	PlayerCareer.add_log(c, "Fim do empréstimo: de volta ao %s." % CompetitionRunner.team_name(parent))
	return true


## Contrato vencido (virada do ano) sem renovar: vira agente livre e recebe propostas; sem resposta em 4 semanas,
## assina a melhor automaticamente. Retorna true se ficou livre agora.
static func check_contract_expiry(c: Dictionary, world: Dictionary, p: Dictionary) -> bool:
	if str(c.get("phase", "")) != "pro":
		return false
	var y: int = CompetitionRunner.current_year(world)
	var ct: Dictionary = c.get("contract", {})
	if int(ct.get("until", y + 1)) >= y or str(ct.get("kind", "")) == "emprestimo":
		return false
	var rng: RandomNumberGenerator = RngUtil.make("%s|free|%d" % [c.get("seed", ""), int(world["abs_week"])])
	var ovr: float = float(p.get("overall", 55))
	var cand: Array = _candidate_clubs(world, p, [str(c.get("club_id", ""))], ovr - 8.0, ovr + 3.0, rng)
	var made: int = 0
	for i: int in mini(3, cand.size()):
		var o: Dictionary = _make_offer(c, world, "transferencia", str(cand[i]), p, rng)
		o["fee"] = 0
		if not _add(c, o).is_empty():
			made += 1
	ct["until"] = y
	ct["free_since"] = int(world["abs_week"])
	c["contract"] = ct
	PlayerCareer.add_log(c, "Contrato encerrado: você está livre no mercado (%d propostas)." % made)
	return true


static func check_free_agent_autosign(c: Dictionary, world: Dictionary) -> bool:
	var ct: Dictionary = c.get("contract", {})
	if not ct.has("free_since") or int(world["abs_week"]) - int(ct["free_since"]) < 4:
		return false
	var best: Dictionary = {}
	for o: Variant in open_offers(c):
		var od: Dictionary = o
		if str(od["kind"]) == "transferencia" and (best.is_empty() or int(od["wage"]) > int(best["wage"])):
			best = od
	if best.is_empty():
		var p: Dictionary = CompetitionRunner.get_player(world, str(c["player_id"]))
		var rng: RandomNumberGenerator = RngUtil.make("%s|free2|%d" % [c.get("seed", ""), int(world["abs_week"])])
		var cand: Array = _candidate_clubs(world, p, [], 0.0, 99.0, rng)
		cand.sort_custom(func(a: String, b: String) -> bool:
			return absf(float(world["teams"][a]["rating"]) - float(p.get("overall", 55))) < absf(float(world["teams"][b]["rating"]) - float(p.get("overall", 55))))
		if cand.is_empty():
			return false
		best = _add(c, _make_offer(c, world, "transferencia", str(cand[0]), p, rng))
		if best.is_empty():
			return false
	ct.erase("free_since")
	return bool(accept(c, world, str(best["id"]))["ok"])
