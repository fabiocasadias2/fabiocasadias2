class_name CareerEvents
extends RefCounted
## Registro ÚNICO de fatos da Carreira de Técnico (Etapa 9A). Tudo o que acontece (resultado, lesão, transferência,
## demissão, crise, promoção da base, troféu, coletiva...) entra aqui UMA vez, no momento em que acontece, com os ids
## reais do GameData.world. Notícias, imprensa e rumores são gerados SÓ a partir destes fatos (News/Press) — por isso
## nunca contradizem o jogo.
##
## Guardado em `career.events = {seq, list:[evento...]}` (JSON puro). Evento:
##   {id:int, week:abs_week, year:int, date:"sem 12 · mar 2027", type:String, teams:[ids], players:[ids], data:{...}}
## Tipos e `data` (todos os textos de jogadores/clubes vêm do world no momento do fato):
##   match            {ref, comp_name, round, home, away, hg, ag, hp, ap, club, result "V"|"E"|"D", rival, scorers:[[pid, nome, lado]]}
##   injury           {pid, name, team, weeks, cause "jogo"|"treino"}      red_card {pid, name, team}
##   transfer         {pid, name, from, to, fee, wage, years, kind "compra"|"emprestimo"|"livre", loan_until}
##   loan_return      {pid, name, from, to}             option_exercised {pid, name, from, to, fee}
##   release          {pid, name, team, reason}         contract_expired {pid, name, team}
##   contract_renewed {pid, name, team, wage, until}    transfer_interest {pid, name, from, to}
##   offer_received   {deal_id, pid, name, from, to, fee}       offer_rejected {deal_id, pid, name, from, to, fee}
##   transfer_request {pid, name, team}                 player_unhappy {pid, name, team, morale}
##   squad_conflict   {a, a_name, b, b_name, team}      position_dispute {a, a_name, b, b_name, team, position}
##   youth_promoted   {pid, name, team}                 prospect_found {name, age, nationality, position, team}
##   prospect_signed  {pid, name, team}                 trophy {comp, season, team, def_id}
##   season_end       {team, league, position, teams, goals:[{text, ok}]}    board_goals {team, goals:[text]}
##   board_warning    {team, confidence}                board_meeting {team, confidence, verdict}
##   manager_sacked   {manager, team, user:bool, reason}            manager_hired {manager, team, user:bool}
##   manager_contract {team, until, wage}               job_offer {team, prestige}
##   press            {topic, tone, quote, pid}         level_up {level, skill_points}
##   promoted / relegated {team, league}                bad_run {team, games, losses}
##   league_leader    {comp, team, points}              budget {team, transfer_budget, wage_budget}
##   retired          {pid, name, age} (livre que encerrou a carreira)  world_news {text} (resumo do CompetitionRunner)

const KEEP := 700


static func ensure(c: Dictionary) -> Dictionary:
	if not c.has("events") or not (c["events"] is Dictionary):
		c["events"] = {"seq": 0, "list": []}
	return c["events"]


## Registra um fato. `teams`/`players` = ids envolvidos (para filtros). Retorna o evento criado.
static func record(c: Dictionary, type: String, data: Dictionary, teams: Array = [], players: Array = []) -> Dictionary:
	var ev_root: Dictionary = ensure(c)
	var w: Dictionary = GameData.world
	var seq: int = int(ev_root["seq"]) + 1
	ev_root["seq"] = seq
	var aw: int = int(w.get("abs_week", 0)) if not w.is_empty() else 0
	var ev: Dictionary = {
		"id": seq, "week": aw, "year": CompetitionRunner.current_year(w) if not w.is_empty() else 0,
		"date": CompetitionRunner.date_label(w) if not w.is_empty() else "", "type": type,
		"teams": teams.duplicate(), "players": players.duplicate(), "data": data.duplicate(true),
	}
	var lst: Array = ev_root["list"]
	lst.append(ev)
	if lst.size() > KEEP:
		lst.remove_at(0)
	return ev


static func all(c: Dictionary) -> Array:
	return ensure(c)["list"]


static func get_event(c: Dictionary, id: int) -> Dictionary:
	var lst: Array = all(c)
	# ids são crescentes: busca de trás para frente (os recentes são os mais consultados)
	for i: int in range(lst.size() - 1, -1, -1):
		var e: Dictionary = lst[i]
		if int(e["id"]) == id:
			return e
		if int(e["id"]) < id:
			break
	return {}


## Filtro: {type: String | [Strings], since_week: int, team: id, player: id, limit: int (mais recentes primeiro)}.
static func query(c: Dictionary, filter: Dictionary = {}) -> Array:
	var out: Array = []
	var types: Array = []
	if filter.has("type"):
		types = filter["type"] if filter["type"] is Array else [filter["type"]]
	var since: int = int(filter.get("since_week", -1))
	var since_id: int = int(filter.get("since_id", 0))
	var team: String = str(filter.get("team", ""))
	var pl: String = str(filter.get("player", ""))
	var limit: int = int(filter.get("limit", 0))
	var lst: Array = all(c)
	for i: int in range(lst.size() - 1, -1, -1):
		var e: Dictionary = lst[i]
		if since >= 0 and int(e["week"]) < since:
			break
		if int(e["id"]) <= since_id:
			break
		if not types.is_empty() and not str(e["type"]) in types:
			continue
		if team != "" and not team in e["teams"]:
			continue
		if pl != "" and not pl in e["players"]:
			continue
		out.append(e)
		if limit > 0 and out.size() >= limit:
			break
	return out


static func last_id(c: Dictionary) -> int:
	return int(ensure(c)["seq"])
