class_name Press
extends RefCounted
## Imprensa (Etapa 9A): coletivas e entrevistas geradas SÓ a partir dos fatos (CareerEvents) da semana. Cada pergunta
## cita um fato real (último resultado, crise, transferência, clássico, ultimato) e tem respostas com consequências:
##   {morale (elenco), player_morale (jogador citado), board, fans, reputation}
## A resposta vira o fato "press" (com a citação), e as notícias sobre a coletiva saem desse fato.
## Estado em `career.press = {pending:[coletiva], seq}`. Coletiva: {id, week, questions:[{topic, text, pid, event_id,
##   answers:[{tone, text, effects}] }], answered:[índices]}. Sem resposta até a semana seguinte → "sem comentários".

const TONES: Dictionary = {
	"elogio": {"morale": 3, "board": 0.5, "fans": 1.0, "reputation": 0.1},
	"calma": {"morale": 1, "board": 1.0, "fans": 0.0, "reputation": 0.1},
	"cobranca": {"morale": -3, "board": 1.0, "fans": 1.5, "reputation": 0.0},
	"confiante": {"morale": 2, "board": -0.5, "fans": 2.0, "reputation": 0.2},
	"evasiva": {"morale": 0, "board": -0.5, "fans": -1.0, "reputation": -0.1},
}


static func state(c: Dictionary) -> Dictionary:
	if not c.has("press") or not (c["press"] is Dictionary):
		c["press"] = {"pending": [], "seq": 0}
	return c["press"]


static func pending(c: Dictionary) -> Array:
	return state(c)["pending"]


static func _q(topic: String, text: String, ev: Dictionary, pid: String, answers: Array) -> Dictionary:
	return {"topic": topic, "text": text, "event_id": int(ev.get("id", 0)), "pid": pid, "answers": answers}


static func _a(tone: String, text: String, extra: Dictionary = {}) -> Dictionary:
	var eff: Dictionary = (TONES[tone] as Dictionary).duplicate()
	eff.merge(extra, true)
	return {"tone": tone, "text": text, "effects": eff}


## Monta a coletiva da semana a partir dos fatos desde `since_id`. Retorna a coletiva ({} se não houver assunto).
static func build_conference(world: Dictionary, c: Dictionary, tid: String, since_id: int) -> Dictionary:
	var evs: Array = CareerEvents.query(c, {"since_id": since_id, "team": tid})
	var qs: Array = []
	var used: Dictionary = {}
	for e: Variant in evs:
		var ev: Dictionary = e
		var d: Dictionary = ev["data"]
		var t: String = str(ev["type"])
		if used.has(t) or qs.size() >= 3:
			continue
		match t:
			"match":
				var opp: String = CompetitionRunner.team_name(str(d["away"]) if str(d["home"]) == tid else str(d["home"]))
				var score: String = "%d x %d" % [int(d["hg"]), int(d["ag"])]
				match str(d["result"]):
					"V":
						qs.append(_q("vitoria", "Como avalia a vitória por %s sobre o %s?" % [score, opp], ev, "", [
							_a("elogio", "O grupo merece todos os elogios."),
							_a("calma", "Foi um bom resultado, mas ainda há muito a melhorar."),
							_a("confiante", "Esse time pode brigar por tudo.")]))
					"E":
						qs.append(_q("empate", "O empate em %s com o %s foi justo?" % [score, opp], ev, "", [
							_a("calma", "Faltou pouco. Vamos trabalhar."),
							_a("cobranca", "Esperava mais do time hoje."),
							_a("evasiva", "Prefiro não comentar a arbitragem.")]))
					_:
						qs.append(_q("derrota", "O que explica a derrota por %s para o %s?" % [score, opp], ev, "", [
							_a("calma", "Assumo a responsabilidade. Vamos reagir."),
							_a("cobranca", "Alguns jogadores precisam render mais."),
							_a("evasiva", "Não vou falar sobre isso agora.")]))
				used[t] = true
			"transfer_request", "player_unhappy":
				qs.append(_q("crise", "%s está insatisfeito. Ele fica?" % d["name"], ev, str(d["pid"]), [
					_a("elogio", "É um jogador importante e conto com ele.", {"player_morale": 8}),
					_a("cobranca", "Quem não estiver feliz pode procurar outro caminho.", {"player_morale": -10}),
					_a("evasiva", "Assunto interno, resolvemos no vestiário.", {"player_morale": 0})]))
				used[t] = true
			"transfer":
				if str(d["to"]) == tid:
					qs.append(_q("reforco", "O que esperar de %s, que acaba de chegar?" % d["name"], ev, str(d["pid"]), [
						_a("elogio", "Chega para ser protagonista.", {"player_morale": 6}),
						_a("calma", "Vai ter seu tempo de adaptação.", {"player_morale": 2})]))
				else:
					qs.append(_q("venda", "Por que liberar %s?" % d["name"], ev, "", [
						_a("calma", "Foi bom para todos os lados."),
						_a("confiante", "Temos peças para substituí-lo.")]))
				used[t] = true
			"board_warning":
				qs.append(_q("pressao", "A diretoria deu um ultimato. Seu cargo está em risco?", ev, "", [
					_a("confiante", "Confio no trabalho e vamos virar a situação."),
					_a("calma", "Entendo a cobrança, é do futebol."),
					_a("evasiva", "Não falo sobre a diretoria.")]))
				used[t] = true
			"squad_conflict":
				qs.append(_q("vestiario", "Houve uma discussão entre %s e %s no treino?" % [d["a_name"], d["b_name"]], ev, str(d["a"]), [
					_a("calma", "Coisas de quem quer vencer. Já está resolvido."),
					_a("cobranca", "Não admito indisciplina. Haverá punição.", {"player_morale": -6}),
					_a("evasiva", "O que acontece no vestiário fica no vestiário.")]))
				used[t] = true
	# clássico na semana que vem
	var nxt: Dictionary = CompetitionRunner.next_fixture(world, tid)
	if not nxt.is_empty() and qs.size() < 3:
		var opp_id: String = str(nxt["away"]) if str(nxt["home"]) == tid else str(nxt["home"])
		if opp_id in GameData.get_team(tid).get("rival_ids", []):
			qs.append(_q("classico", "Vem aí o clássico contra o %s. Qual o recado para a torcida?" % CompetitionRunner.team_name(opp_id),
				{}, "", [_a("confiante", "Vamos vencer, podem esperar."),
				_a("calma", "Clássico é diferente, respeito o adversário."),
				_a("elogio", "A torcida vai empurrar o time.")]))
	if qs.is_empty():
		return {}
	var ps: Dictionary = state(c)
	ps["seq"] = int(ps["seq"]) + 1
	var conf: Dictionary = {"id": "C%d" % int(ps["seq"]), "week": int(world["abs_week"]), "questions": qs, "answered": []}
	(ps["pending"] as Array).append(conf)
	while (ps["pending"] as Array).size() > 2:
		(ps["pending"] as Array).remove_at(0)
	return conf


## Responde uma pergunta. Aplica os efeitos (moral do elenco/jogador, diretoria, torcida, reputação) e registra o fato.
static func answer(world: Dictionary, c: Dictionary, tid: String, conf_id: String, q_index: int, a_index: int) -> Dictionary:
	var conf: Dictionary = {}
	for x: Variant in pending(c):
		if str((x as Dictionary)["id"]) == conf_id:
			conf = x
	if conf.is_empty() or q_index < 0 or q_index >= (conf["questions"] as Array).size() or q_index in conf["answered"]:
		return {"ok": false, "reason": "Pergunta indisponível"}
	var q: Dictionary = conf["questions"][q_index]
	var answers: Array = q["answers"]
	if a_index < 0 or a_index >= answers.size():
		return {"ok": false, "reason": "Resposta inválida"}
	var ans: Dictionary = answers[a_index]
	var eff: Dictionary = ans["effects"]
	var mot: float = 1.0 + ManagerProgression.bonus(c, "morale")
	for p: Dictionary in CompetitionRunner.team_squad(world, tid):
		p["morale"] = clampi(int(p.get("morale", 70)) + roundi(float(eff.get("morale", 0)) * (mot if float(eff.get("morale", 0)) > 0.0 else 1.0)), 5, 100)
	var pid: String = str(q.get("pid", ""))
	if pid != "" and world["players"].has(pid):
		var pp: Dictionary = world["players"][pid]
		pp["morale"] = clampi(int(pp.get("morale", 70)) + roundi(float(eff.get("player_morale", 0)) * Personality.morale_sensitivity(pp)), 5, 100)
	var b: Dictionary = Board.state(c)
	b["confidence"] = clampf(float(b["confidence"]) + float(eff.get("board", 0.0)), 0.0, 100.0)
	b["fans"] = clampf(float(b["fans"]) + float(eff.get("fans", 0.0)), 0.0, 100.0)
	ManagerProgression.change_reputation(c, float(eff.get("reputation", 0.0)))
	ManagerProgression.add_xp(c, 5, "imprensa")
	(conf["answered"] as Array).append(q_index)
	if (conf["answered"] as Array).size() >= (conf["questions"] as Array).size():
		pending(c).erase(conf)
	var ev: Dictionary = CareerEvents.record(c, "press", {"topic": q["topic"], "tone": ans["tone"], "quote": ans["text"],
		"question": q["text"], "pid": pid, "source_event": int(q.get("event_id", 0)), "team": tid}, [tid], [pid] if pid != "" else [])
	return {"ok": true, "reason": "", "event": ev}


## Responde automaticamente o que ficou pendente (simulação / "pular coletiva"): sempre o tom mais neutro (calma,
## senão a 1ª resposta).
static func auto_answer(world: Dictionary, c: Dictionary, tid: String) -> int:
	var n: int = 0
	for conf: Variant in pending(c).duplicate():
		var cd: Dictionary = conf
		for qi: int in (cd["questions"] as Array).size():
			if qi in cd["answered"]:
				continue
			var answers: Array = cd["questions"][qi]["answers"]
			var ai: int = 0
			for k: int in answers.size():
				if str((answers[k] as Dictionary)["tone"]) == "calma":
					ai = k
			if bool(answer(world, c, tid, str(cd["id"]), qi, ai)["ok"]):
				n += 1
	return n


## Coletivas antigas não respondidas expiram (sem efeito).
static func expire(world: Dictionary, c: Dictionary) -> void:
	var aw: int = int(world["abs_week"])
	var keep: Array = []
	for conf: Variant in pending(c):
		if aw - int((conf as Dictionary)["week"]) <= 1:
			keep.append(conf)
	state(c)["pending"] = keep
