class_name CareerCoach
extends RefCounted
## Técnico da Carreira de Jogador (Agente 8): CONFIANÇA (0–100), decisão de titularidade e caixa de mensagens.
## A confiança sobe/desce com notas de partidas e treinos, respostas às mensagens e pedidos de transferência, e
## decide se o jogador é titular, reserva (assiste do banco até entrar: `user_on_bench`) ou não relacionado.
##   CareerCoach.selection(career, teammates, user, formation) -> {status: "titular"|"reserva"|"fora", score, reason}
##   CareerCoach.add_message(career, kind, ctx)                -> mensagem com 2–3 respostas (efeitos na confiança)
##   CareerCoach.answer(career, msg_id, reply_index)           -> aplica o efeito da resposta
##   CareerCoach.sub_minute(career, rng)                       -> minuto em que o técnico coloca quem está no banco
## Mensagens durante a partida: MatchCoachLink (MatchHUD.show_coach_message) devolve as respostas em
## GameState.session["coach_replies"] (aplicadas depois da partida por PlayerCareer).

const STARTER_SCORE := 58.0
const BENCH_SCORE := 36.0
const MAX_MESSAGES := 40

## Modelos de mensagem: kind -> [ [texto, [[resposta, confiança, moral], ...]], ... ] (vários textos por tipo).
const TEMPLATES: Dictionary = {
	"welcome": [
		["Bem-vindo, %s! Aqui ninguém tem lugar garantido: quem treina bem, joga. Conto com você.", [
			["Pode contar comigo, professor!", 4, 3], ["Vim para ser titular.", -1, 2], ["Vou aprender com os mais velhos.", 2, 1]]],
	],
	"great_match": [
		["Que partida, %s! Nota %s. Continue com essa fome.", [
			["Obrigado! O mérito é do grupo.", 4, 3], ["Eu sei que mereço jogar sempre.", -2, 3], ["Ainda posso render mais.", 3, 2]]],
		["Você decidiu o jogo hoje, %s. A torcida já canta o seu nome.", [
			["Trabalho é para isso, professor.", 3, 3], ["Quero mais minutos então!", -1, 2]]],
	],
	"bad_match": [
		["%s, você esteve abaixo hoje (nota %s). Preciso de mais intensidade.", [
			["Tem razão, vou treinar dobrado.", 3, -1], ["O time todo jogou mal.", -5, -2], ["Me dê sequência que eu respondo.", -1, 0]]],
		["Partida apagada, %s. Erros bobos e pouca participação.", [
			["Vou corrigir na semana.", 3, -1], ["Discordo, fiz o que o senhor pediu.", -4, -1]]],
	],
	"bench": [
		["%s, você começa no banco. Fique ligado: posso precisar de você no segundo tempo.", [
			["Entendido, estarei pronto.", 3, -1], ["Eu deveria ser titular!", -5, -3], ["Vou mostrar no treino.", 2, 0]]],
	],
	"dropped": [
		["%s, você não foi relacionado desta vez. Mostre no treino que merece voltar.", [
			["Vou dar a resposta em campo.", 3, -2], ["Isso é injusto.", -6, -4]]],
	],
	"starter": [
		["%s, você é titular no próximo jogo. Não me decepcione.", [
			["Pode deixar, professor!", 2, 3], ["Já era hora.", -2, 2]]],
	],
	"training_top": [
		["Treino excelente (nota %s), %s! É assim que se ganha posição.", [
			["Obrigado, vou manter o ritmo.", 3, 2], ["Quero isso valendo nos jogos.", 0, 2]]],
	],
	"training_bad": [
		["Treino fraco hoje (nota %s), %s. Concentração!", [
			["Desculpe, amanhã será diferente.", 2, -1], ["Foi só um dia ruim.", -2, -1]]],
	],
	"no_training": [
		["%s, você faltou ao treino da semana. Isso pesa na escalação.", [
			["Desculpe, não vai se repetir.", 1, 0], ["Eu estava descansando.", -4, 0]]],
	],
	"transfer_request": [
		["Fiquei sabendo que você pediu para sair, %s. Vou respeitar, mas o grupo precisa de comprometimento.", [
			["Quero novos desafios.", -3, 0], ["Pensei melhor, quero ficar.", 6, 1]]],
	],
	"called_up": [
		["Parabéns pela convocação, %s! Volte da seleção ainda melhor.", [
			["Obrigado, professor!", 2, 4], ["Vou representar o clube.", 3, 3]]],
	],
	"injury": [
		["%s, cuide bem da recuperação. O departamento médico vai te acompanhar.", [
			["Volto o quanto antes.", 2, 0], ["Quero jogar mesmo assim.", -1, 1]]],
	],
	"retirement": [
		["%s, você já fez história. Está pensando em pendurar as chuteiras ao fim da temporada?", [
			["Ainda tenho lenha para queimar!", 1, 2], ["Estou pensando nisso.", 0, -1]]],
	],
}


static func trust(c: Dictionary) -> float:
	return float(c.get("trust", 50.0))


static func add_trust(c: Dictionary, delta: float) -> void:
	c["trust"] = clampf(trust(c) + delta, 0.0, 100.0)


## Rótulo legível da confiança.
static func trust_label(t: float) -> String:
	if t >= 80.0:
		return "Intocável"
	if t >= 62.0:
		return "Alta"
	if t >= 45.0:
		return "Boa"
	if t >= 28.0:
		return "Baixa"
	return "Muito baixa"


## Decisão de titularidade: confiança do técnico + forma + atributos (comparado aos concorrentes do mesmo setor).
## `teammates`: PlayerData do elenco (pode incluir o usuário). Retorna {status, score, quality, reason}.
static func selection(c: Dictionary, teammates: Array, user: Dictionary, formation: String) -> Dictionary:
	if int(user.get("injury_weeks", 0)) > 0:
		return {"status": "fora", "score": 0.0, "quality": 0.0, "reason": "Lesionado"}
	if int(user.get("suspended", 0)) > 0:
		return {"status": "fora", "score": 0.0, "quality": 0.0, "reason": "Suspenso"}
	var g: String = Ratings.position_group(str(user.get("position", "MC")))
	var slots: int = 0
	for s: Dictionary in Consts.formation_slots(formation):
		if Ratings.position_group(str(s["role"])) == g:
			slots += 1
	slots = maxi(slots, 1)
	var rivals: Array[int] = []
	for p: Variant in teammates:
		var q: Dictionary = p
		if str(q.get("id", "")) == str(user.get("id", "")):
			continue
		if int(q.get("injury_weeks", 0)) > 0 or int(q.get("suspended", 0)) > 0:
			continue
		if Ratings.position_group(str(q.get("position", ""))) != g:
			continue
		rivals.append(int(q.get("overall", 50)))
	rivals.sort()
	rivals.reverse()
	var threshold: int = rivals[slots - 1] if rivals.size() >= slots else 0
	var quality: float = clampf(50.0 + float(int(user.get("overall", 50)) - threshold) * 6.0, 0.0, 100.0)
	var form: float = float(user.get("form", 60))
	var score: float = 0.45 * trust(c) + 0.20 * form + 0.35 * quality
	var status: String = "titular" if score >= STARTER_SCORE else ("reserva" if score >= BENCH_SCORE else "fora")
	var reason: String = "Escolha do técnico"
	if status == "titular":
		reason = "Confiança do técnico" if trust(c) >= 60.0 else "Boa fase"
	elif quality < 35.0:
		reason = "Concorrência forte no setor"
	elif trust(c) < 35.0:
		reason = "Pouca confiança do técnico"
	return {"status": status, "score": snappedf(score, 0.1), "quality": snappedf(quality, 0.1), "reason": reason}


## Minuto em que o técnico IA coloca o usuário que começou no banco (mais confiança = entra antes e com mais chance).
## -1 = não entra.
static func sub_minute(c: Dictionary, rng: RandomNumberGenerator) -> float:
	var t: float = trust(c)
	var chance: float = clampf(0.35 + t / 100.0 * 0.6, 0.35, 0.95)
	if rng.randf() > chance:
		return -1.0
	return clampf(rng.randf_range(lerpf(70.0, 50.0, t / 100.0), lerpf(84.0, 68.0, t / 100.0)), 46.0, 88.0)


## Variação de confiança por uma partida (nota e minutos).
static func match_delta(rating: float, minutes: int, status: String) -> float:
	if minutes <= 0:
		return -0.5 if status == "reserva" else 0.0
	var d: float = (rating - 6.6) * 3.2
	if minutes < 30:
		d *= 0.6
	return clampf(d, -6.0, 7.0)


# --------------------------------------------------------------------------------------------- mensagens

static func coach_name(c: Dictionary) -> String:
	var w: Dictionary = GameData.world
	if w.is_empty():
		return "Técnico"
	var m: Dictionary = w.get("managers", {}).get(str(c.get("coach_id", "")), {})
	return str(m.get("name", "Técnico"))


## Cria uma mensagem do técnico. ctx: {name, rating, grade, week}. Retorna a mensagem (ou {} se o tipo não existir).
static func add_message(c: Dictionary, kind: String, ctx: Dictionary = {}, from: String = "") -> Dictionary:
	var list: Array = TEMPLATES.get(kind, [])
	if list.is_empty():
		return {}
	var seq: int = int(c.get("msg_seq", 0)) + 1
	c["msg_seq"] = seq
	var tpl: Array = list[seq % list.size()]
	var text: String = str(tpl[0])
	var nm: String = str(ctx.get("name", "garoto"))
	match kind:
		"great_match", "bad_match":
			text = text % [nm, "%.1f" % float(ctx.get("rating", 6.0))] if text.count("%s") == 2 else text % nm
		"training_top", "training_bad":
			text = text % [str(ctx.get("grade", "B")), nm]
		_:
			text = text % nm if text.count("%s") == 1 else text
	var replies: Array = []
	for r: Variant in tpl[1]:
		var ra: Array = r
		replies.append({"text": str(ra[0]), "trust": int(ra[1]), "morale": int(ra[2])})
	var msg: Dictionary = {"id": "M%d" % seq, "kind": kind, "week": int(GameData.world.get("abs_week", 0)) if GameData.has_world() else 0,
		"from": from if from != "" else coach_name(c), "text": text, "replies": replies, "answered": -1}
	var msgs: Array = c.get("messages", [])
	msgs.push_front(msg)
	while msgs.size() > MAX_MESSAGES:
		msgs.pop_back()
	c["messages"] = msgs
	return msg


static func unread_count(c: Dictionary) -> int:
	var n: int = 0
	for m: Variant in c.get("messages", []):
		if int((m as Dictionary).get("answered", -1)) < 0 and not ((m as Dictionary).get("replies", []) as Array).is_empty():
			n += 1
	return n


static func find_message(c: Dictionary, msg_id: String) -> Dictionary:
	for m: Variant in c.get("messages", []):
		if str((m as Dictionary).get("id", "")) == msg_id:
			return m
	return {}


## Responde a uma mensagem: aplica confiança/moral. Retorna o delta de confiança aplicado (0 se inválido).
static func answer(c: Dictionary, msg_id: String, idx: int, player: Dictionary = {}) -> int:
	var m: Dictionary = find_message(c, msg_id)
	if m.is_empty() or int(m.get("answered", -1)) >= 0:
		return 0
	var replies: Array = m.get("replies", [])
	if idx < 0 or idx >= replies.size():
		return 0
	m["answered"] = idx
	var r: Dictionary = replies[idx]
	var dt: int = int(r.get("trust", 0))
	add_trust(c, float(dt))
	if not player.is_empty():
		player["morale"] = clampi(int(player.get("morale", 70)) + int(r.get("morale", 0)), 10, 100)
	if str(m.get("kind", "")) == "transfer_request" and dt > 0:
		c["transfer_requested"] = false
	return dt
