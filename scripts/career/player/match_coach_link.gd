extends Node
## Extensão da partida 3D da Carreira de Jogador (carregada via MatchConfig.extensions): o técnico fala com o
## jogador durante o jogo (HUD.show_coach_message). As respostas mexem na confiança e ficam em
## GameState.session["coach_replies"] (Array de deltas), aplicadas por PlayerCareer.apply_result na volta.
## Momentos: início (titular ou banco), quando entra do banco, gol do usuário e intervalo (com respostas).

var engine: Node
var _half_done: bool = false
var _coach: String = "Técnico"


func setup(e: Node) -> void:
	engine = e
	_coach = str(e.config.get("coach_name", "Técnico"))
	e.state_changed.connect(_on_state)
	e.goal_scored.connect(_on_goal)
	e.substitution_made.connect(_on_sub)
	if not GameState.session.has("coach_replies"):
		GameState.session["coach_replies"] = []
	var status: String = str(e.config.get("user_status", "titular"))
	var t: String = "Você começa no banco. Fique ligado, vou precisar de você." if status == "reserva" \
		else "Confio em você hoje. Jogue simples e faça o que treinamos."
	_say.call_deferred(t, [])


func _hud() -> Node:
	return engine.get("hud") if engine != null else null


func _say(text: String, replies: Array) -> void:
	var h: Node = _hud()
	if h == null or not h.has_method("show_coach_message"):
		return
	var dlg: Variant = h.call("show_coach_message", text, _coach, replies.map(func(r: Array) -> String: return str(r[0])))
	if dlg != null and dlg is UIDialog:
		(dlg as UIDialog).closed.connect(func(i: int) -> void:
			if i >= 0 and i < replies.size():
				(GameState.session["coach_replies"] as Array).append(float(replies[i][1])))


func _user_side() -> String:
	return str(engine.config.get("user_side", "home"))


func _on_state(s: String) -> void:
	if s != "HALF_TIME" or _half_done:
		return
	_half_done = true
	var side: String = _user_side()
	var gf: int = int(engine.home_goals if side == "home" else engine.away_goals)
	var ga: int = int(engine.away_goals if side == "home" else engine.home_goals)
	if bool(engine.user_on_bench):
		_say("Intervalo. Aqueça bem: posso te colocar no segundo tempo.", [["Estou pronto, professor!", 1.0], ["Já devia estar jogando.", -2.0]])
	elif gf > ga:
		_say("Bom primeiro tempo. Mantenha a intensidade e não relaxe.", [["Pode deixar!", 1.0], ["Está fácil demais.", -1.5]])
	elif gf < ga:
		_say("Precisamos de mais de você. Quero mais movimentação!", [["Vou virar esse jogo.", 1.5], ["Não recebo a bola!", -1.5]])
	else:
		_say("Jogo travado. Arrisque mais no último terço.", [["Entendido.", 1.0], ["Vou fazer do meu jeito.", -2.0]])


func _on_goal(side: String, scorer_id: String) -> void:
	if side == _user_side() and scorer_id == str(engine.config.get("user_player_id", "")):
		_say("Golaço! É isso que eu quero de você!", [])


func _on_sub(side: String, _out_id: String, in_id: String) -> void:
	if side == _user_side() and in_id == str(engine.config.get("user_player_id", "")):
		_say("Sua vez! Entre e faça a diferença.", [])
