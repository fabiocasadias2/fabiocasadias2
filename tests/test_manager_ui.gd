extends RefCounted
## Testes das telas do Modo Treinador (Etapa 9B). Rodados pelo smoke test. Carreira REAL criada pela fachada
## (world reduzido BRA_1 + BRA_2 + estaduais), saves numa pasta temporária; restaura GameState/GameData/SaveSystem.
## Cobre: todas as telas abrem com a carreira e o foco do controle alcança todos os botões; escalação e tática
## mudadas na tela persistem no world e chegam ao TacticsData.to_match; compra concluída pela tela do mercado muda
## elenco e finanças; plano de treino gravado; avançar a semana pelo hub (thread + spinner) atualiza calendário,
## notícias e finanças; pré-jogo monta a partida 3D (pending_match) e "Simular" registra o resultado.

const LEAGUES: Array = ["BRA_1", "BRA_2"]
const CLUB := "BRA_PXE"
const DIR := "res://scenes/career/manager/"
const SCREENS: Array[String] = ["hub", "squad", "tactics", "market", "training", "finance", "board", "news", "calendar",
	"competitions", "profile", "youth", "prematch"]

var fails: Array[String] = []
var host: Node
var c: Dictionary = {}


func _check(cond: bool, msg: String) -> void:
	if not cond:
		fails.append(msg)
		printerr("  [FALHOU] ", msg)


func _frames(n: int) -> void:
	for i: int in n:
		await host.get_tree().process_frame


func run(p_host: Node) -> Array[String]:
	host = p_host
	var old_world: Dictionary = GameData.world
	var old_mode: String = GameState.mode
	var old_career: Dictionary = GameState.career
	var old_pending: Dictionary = GameState.pending_match
	var old_return: String = GameState.return_scene
	var old_dir: String = SaveSystem.saves_dir
	var old_slot: int = SaveSystem.current_slot
	var old_auto: bool = SaveSystem.autosave_enabled
	var old_block: bool = SceneRouter.navigation_blocked
	SaveSystem.saves_dir = "user://test_tmp/manager_ui_saves/"
	SaveSystem.autosave_enabled = false
	SceneRouter.navigation_blocked = true
	var t0: int = Time.get_ticks_msec()
	c = ManagerCareer.create({"name": "Teste Telas", "nationality": "BRA", "age": 44, "club_id": CLUB, "seed": "teste-telas-9b",
		"start_year": 2027}, {"autosave": false}, {"leagues": LEAGUES})
	_check(ManagerCareer.is_active(GameState.career) and ManagerCareer.employed(c), "carreira de técnico não criada")
	await _test_market_purchase()
	await _test_lineup_tactics()
	await _test_training()
	await _test_advance_week()
	await _test_all_screens()
	await _test_prematch()
	await _test_no_career()
	print("  telas do técnico: %d falhas (%.1fs)" % [fails.size(), float(Time.get_ticks_msec() - t0) / 1000.0])
	_close_dialogs()
	for i: int in [1, 2, 3]:
		SaveSystem.delete_slot(i)
	SaveSystem.saves_dir = old_dir
	SaveSystem.current_slot = old_slot
	SaveSystem.autosave_enabled = old_auto
	SceneRouter.navigation_blocked = old_block
	SceneRouter.payload = {}
	GameData.world = old_world
	GameState.mode = old_mode
	GameState.career = old_career
	GameState.pending_match = old_pending
	GameState.return_scene = old_return
	GameState.session.erase("manager_fixture")
	# só os toasts (a pilha "Stack" da camada continua viva para os próximos testes)
	var stack: Node = host.get_tree().root.get_node_or_null("UIToastLayer/Stack")
	if stack != null:
		for t: Node in stack.get_children():
			t.queue_free()
	return fails


# ------------------------------------------------------------------------------------- utilidades

func _open(name: String, payload: Dictionary = {}) -> ManagerScreen:
	SceneRouter.payload = payload
	var ps: PackedScene = load(DIR + "manager_%s.tscn" % name) as PackedScene
	_check(ps != null, "cena não carrega: " + name)
	if ps == null:
		return null
	var s: ManagerScreen = ps.instantiate() as ManagerScreen
	host.add_child(s)
	await _frames(3)
	return s


func _close(s: Node) -> void:
	_close_dialogs()
	if is_instance_valid(s):
		s.queue_free()
	await _frames(2)


func _close_dialogs() -> void:
	var layer: Node = host.get_tree().root.get_node_or_null("UIDialogLayer")
	if layer:
		for d: Node in layer.get_children():
			if d is UIDialog:
				(d as UIDialog).close(-1)


## Mesmo critério do test_ui: partindo do foco inicial, ↑↓←→ e Tab alcançam todo botão visível da tela.
func _check_focus_reach(screen: Control, label: String) -> void:
	var all: Array[Control] = []
	for ctl: Control in UIKit.focusables(screen):
		if ctl.is_visible_in_tree():
			all.append(ctl)
	_check(not all.is_empty(), "sem elementos focáveis: " + label)
	if all.is_empty():
		return
	var start: Control = all[0]
	var pf: Variant = screen.call("preferred_focus")
	_check(pf == null or (pf is Control and (pf as Control).focus_mode != Control.FOCUS_NONE), "foco inicial não focável em " + label)
	if pf is Control and (pf as Control).is_visible_in_tree() and (pf as Control).focus_mode != Control.FOCUS_NONE:
		start = pf
	start.grab_focus()
	await _frames(1)
	var seen: Dictionary = {start: true}
	var queue: Array[Control] = [start]
	while not queue.is_empty():
		var cur: Control = queue.pop_front()
		var nexts: Array = [cur.find_next_valid_focus(), cur.find_prev_valid_focus()]
		for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			nexts.append(cur.find_valid_focus_neighbor(side))
		for n: Variant in nexts:
			if n is Control and not seen.has(n) and screen.is_ancestor_of(n):
				seen[n] = true
				queue.append(n)
	var missing: Array[String] = []
	for ctl: Control in all:
		if not seen.has(ctl):
			missing.append(str(ctl.name))
	_check(missing.is_empty(), "foco não alcança %s em %s" % [missing, label])


# ------------------------------------------------------------------------------------- mercado

func _test_market_purchase() -> void:
	_check(ManagerCareer.window_open(), "janela deveria estar aberta no início da carreira (semana 2)")
	var s: ManagerScreen = await _open("market")
	if s == null:
		return
	var tid: String = ManagerCareer.club_id(c)
	var squad_before: int = (GameData.world["teams"][tid]["squad"] as Array).size()
	var fin0: Dictionary = ManagerCareer.finance(c)
	var budget: int = int(fin0["transfer_budget"])
	var bought: String = ""
	var paid: int = 0
	var cands: Array = ManagerCareer.market_search(c, {"limit": 40, "max_value": budget, "min_overall": 50})
	_check(not cands.is_empty(), "busca do mercado vazia")
	for cand: Variant in cands:
		var d: Dictionary = cand
		if str(d["team_id"]) == "" or int(d["asking"]) <= 0 or int(d["asking"]) > budget:
			continue
		var r: Dictionary = s.call("submit_offer", str(d["id"]), int(d["asking"]), int(float(d["wage_demand"]) * 1.1), 3, "compra")
		await _frames(2)
		_close_dialogs()
		if str(r.get("status", "")) == "concluida":
			bought = str(d["id"])
			paid = int(d["asking"])
			break
	_check(bought != "", "nenhuma compra concluída pela tela do mercado")
	if bought != "":
		var squad: Array = GameData.world["teams"][tid]["squad"]
		_check(bought in squad, "comprado não entrou no elenco")
		_check(squad.size() == squad_before + 1, "elenco não cresceu 1 (%d → %d)" % [squad_before, squad.size()])
		_check(str(GameData.world["players"][bought]["team_id"]) == tid, "team_id do comprado não é o clube")
		var fin1: Dictionary = ManagerCareer.finance(c)
		_check(int(fin1["balance"]) < int(fin0["balance"]), "saldo não caiu após a compra")
		_check(int(fin1["transfer_budget"]) <= budget - paid + 1, "orçamento de transferências não caiu o valor pago")
		_check(int(fin1["wage_bill"]) > int(fin0["wage_bill"]), "folha não subiu após a compra")
		var in_table: bool = false
		var sq: ManagerScreen = await _open("squad")
		for r2: Variant in sq.get("rows"):
			if str((r2 as Dictionary)["id"]) == bought:
				in_table = true
		_check(in_table, "comprado não aparece na tela do elenco")
		await _close(sq)
	# contraproposta abre o NegotiationDialog / diálogo de resposta sem erro
	await _close(s)


# ------------------------------------------------------------------------------------- escalação e tática

func _test_lineup_tactics() -> void:
	var s: ManagerScreen = await _open("tactics")
	if s == null:
		return
	var tid: String = ManagerCareer.club_id(c)
	var lu: Dictionary = ManagerCareer.lineup(c)
	_check((lu["xi"] as Array).size() == 11, "escalação sem 11")
	var bench: Array = lu["bench"]
	var incoming: String = ""
	for b: Variant in bench:
		if str(GameData.world["players"][str(b)]["position"]) != "GOL":
			incoming = str(b)
			break
	if incoming != "":
		var outgoing: String = str(lu["xi"][5])
		_check(bool(s.call("swap_player", incoming, 5)), "troca de jogador recusada")
		var lu2: Dictionary = ManagerCareer.lineup(c)
		_check(str(lu2["xi"][5]) == incoming, "troca não gravou no slot 5")
		_check(str(GameData.world["teams"][tid]["lineup"][5]) == incoming, "lineup do world não mudou")
		_check(outgoing in lu2["bench"], "quem saiu não foi para o banco")
	s.call("set_value", "pressure", "alta")
	s.call("set_value", "mentality", "buscar_vitoria")
	s.call("set_value", "width", "aberta")
	_check(bool(s.get("dirty")), "tática não marcada como alterada")
	_check(bool(s.call("save_tactics", true)), "salvar tática falhou")
	var t: Dictionary = ManagerCareer.tactics(c)
	_check(str(t["pressure"]) == "alta" and str(t["mentality"]) == "buscar_vitoria", "tática não persistiu no world: %s" % str(t))
	var m: Dictionary = TacticsData.to_match(t)
	_check(str(m.get("pressure", "")) == "alta" and str(m.get("mentality", "")) == "buscar_vitoria", "to_match não reflete a tática")
	s.call("save_preset", "Teste")
	_check((c["tactic_presets"] as Dictionary).has("Teste"), "preset não salvo")
	await _close(s)
	# a tela reaberta lê a tática gravada
	var s2: ManagerScreen = await _open("tactics")
	_check(str((s2.get("tac") as Dictionary)["pressure"]) == "alta", "tela reaberta não mostra a tática salva")
	await _close(s2)


# ------------------------------------------------------------------------------------- treino

func _test_training() -> void:
	var s: ManagerScreen = await _open("training")
	if s == null:
		return
	_check(bool(s.call("set_plan", "fisico", "intensa")), "set_plan recusou")
	var st: Dictionary = ManagerCareer.training(c)
	_check(str(st["focus"]) == "fisico" and str(st["intensity"]) == "intensa", "plano de treino não gravado: %s" % str(st))
	_check((s.get("focus_buttons")["fisico"] as Button).button_pressed, "botão do foco não ficou marcado")
	var p: Dictionary = ManagerCareer.training_preview(c, "fisico", "intensa")
	var p2: Dictionary = ManagerCareer.training_preview(c, "fisico", "leve")
	_check(float(p["injury_risk_pct"]) > float(p2["injury_risk_pct"]), "previsão: intensa deveria ter mais risco que leve")
	await _close(s)
	# volta ao normal para o resto da carreira
	ManagerCareer.set_training(c, "equilibrado", "normal")


# ------------------------------------------------------------------------------------- avançar semana

func _test_advance_week() -> void:
	var hub: ManagerScreen = await _open("hub")
	if hub == null:
		return
	var aw0: int = int(GameData.world["abs_week"])
	var news0: Array = ManagerCareer.news(c, 200)
	var led0: int = (ManagerCareer.finance(c, 500).get("ledger", []) as Array).size()
	var agenda0: Array = ManagerCareer.agenda(c)
	var played0: int = 0
	for a: Variant in agenda0:
		if bool((a as Dictionary)["played"]):
			played0 += 1
	# primeira semana com a thread (spinner), a segunda síncrona
	hub.call("advance_week")
	_check(hub.get("busy") == true and hub.find_child("Busy", true, false) != null, "spinner de avanço não apareceu")
	var guard: int = 0
	while hub.get("busy") == true and guard < 2000:
		await _frames(1)
		guard += 1
	_check(hub.get("busy") == false, "avanço em thread não terminou")
	_close_dialogs()
	if ManagerCareer.employed(c):
		hub.call("advance_week", true)
		_close_dialogs()
	_check(int(GameData.world["abs_week"]) == aw0 + 2, "semana não avançou 2 (%d → %d)" % [aw0, int(GameData.world["abs_week"])])
	var news1: Array = ManagerCareer.news(c, 200)
	_check(news1.size() > news0.size() or (not news1.is_empty() and (news0.is_empty() or news1[0] != news0[0])), "notícias não mudaram")
	var led1: int = (ManagerCareer.finance(c, 500).get("ledger", []) as Array).size()
	_check(led1 > led0, "extrato não ganhou lançamentos (%d → %d)" % [led0, led1])
	var played1: int = 0
	for a2: Variant in ManagerCareer.agenda(c):
		if bool((a2 as Dictionary)["played"]):
			played1 += 1
	_check(played1 > played0, "calendário não marcou treino/jogo como feito (%d → %d)" % [played0, played1])
	var lw: Dictionary = hub.get("last_week")
	_check(lw.has("finance") and lw.has("news"), "resumo da semana incompleto")
	await _close(hub)
	# a tela do calendário marca o dia de hoje coerente com o world
	var cal: ManagerScreen = await _open("calendar")
	var cm: CalendarMonth = cal.get("cal")
	var d: Dictionary = SeasonCalendar.date_of(CompetitionRunner.current_year(GameData.world), CompetitionRunner.current_week(GameData.world), 0)
	_check(cm.today == "%04d-%02d-%02d" % [int(d["year"]), int(d["month"]), int(d["day"])], "calendário com 'hoje' errado")
	await _close(cal)


# ------------------------------------------------------------------------------------- todas as telas

func _test_all_screens() -> void:
	for name: String in SCREENS:
		var s: ManagerScreen = await _open(name)
		if s == null:
			continue
		_check(s.body.get_child_count() > 0, "tela vazia: " + name)
		await _check_focus_reach(s, name)
		var tb: UITabs = s.tabs
		if tb != null:
			for i: int in tb.buttons.size():
				tb.select(i, true)
				await _frames(2)
				await _check_focus_reach(s, "%s/aba %d" % [name, i])
		await _close(s)
	# perfil: especialidade aprendida pela tela (quando houver ponto)
	var pr: Dictionary = ManagerCareer.profile(c)
	if int(pr["skill_points"]) > 0:
		var s2: ManagerScreen = await _open("profile", {"tab": 1})
		var b: Button = s2.find_child("Learn_motivador", true, false) as Button
		_check(b != null and not b.disabled, "botão de especialidade indisponível com pontos")
		if b != null:
			b.pressed.emit()
			await _frames(2)
			_check(ManagerProgression.skill_level(c, "motivador") == 1, "especialidade não aprendida pela tela")
		await _close(s2)
	# opções da carreira
	_check(ManagerCareer.set_option(c, "half_minutes", 7.0) and is_equal_approx(float(c["options"]["half_minutes"]), 7.0), "set_option falhou")
	_check(not ManagerCareer.set_option(c, "nao_existe", 1), "set_option aceitou chave desconhecida")


# ------------------------------------------------------------------------------------- pré-jogo

func _test_prematch() -> void:
	var guard: int = 0
	while ManagerCareer.employed(c) and ManagerCareer.week_fixtures(c).is_empty() and guard < 10:
		ManagerCareer.auto_week(c, true)
		guard += 1
	var wf: Array = ManagerCareer.week_fixtures(c)
	_check(not wf.is_empty(), "nenhuma semana com jogo encontrada")
	if wf.is_empty():
		return
	var ref: String = str((wf[0] as Dictionary)["ref"])
	var s: ManagerScreen = await _open("prematch", {"ref": ref})
	for n: String in ["Play3D", "Watch", "Simulate", "Quick"]:
		_check(s.find_child(n, true, false) != null, "pré-jogo sem " + n)
	await _check_focus_reach(s, "prematch")
	s.call("set_quick", "buscar_vitoria")
	_check(str(ManagerCareer.tactics(c)["mentality"]) == "buscar_vitoria", "postura rápida não gravou")
	var cfg: Dictionary = s.call("start_match", "team")
	_check(not cfg.is_empty() and GameState.pending_match == cfg, "Jogar em 3D não montou pending_match")
	_check(GameState.session.has("manager_fixture"), "partida 3D sem manager_fixture na sessão")
	_check(GameState.return_scene == str(ManagerCareer.ROUTES["hub"]), "partida 3D não volta para o hub")
	_check(str(cfg.get("control_mode", "")) == "team" and bool(cfg.get("manager_career", false)), "config 3D sem modo/flag do técnico")
	GameState.session.erase("manager_fixture")
	GameState.pending_match = {}
	var cfg2: Dictionary = s.call("start_match", "spectate")
	_check(str(cfg2.get("control_mode", "")) == "spectate", "Assistir não usa control_mode spectate")
	GameState.session.erase("manager_fixture")
	GameState.pending_match = {}
	var rep: Dictionary = s.call("simulate")
	_check(not rep.is_empty() and bool(CompetitionRunner.fixture_info(GameData.world, ref)["played"]), "Simular não registrou o jogo")
	await _close(s)
	# hub sem o jogo da semana volta a oferecer "Avançar semana"
	var hub: ManagerScreen = await _open("hub")
	_check(ManagerCareer.week_fixtures(c).is_empty(), "jogo simulado ainda pendente na semana")
	await _close(hub)


# ------------------------------------------------------------------------------------- sem carreira

func _test_no_career() -> void:
	var keep: Dictionary = GameState.career
	GameState.career = {}
	for name: String in ["hub", "squad", "board"]:
		var s: ManagerScreen = await _open(name)
		_check(s != null and s.body.get_child_count() > 0, "tela sem carreira quebrou: " + name)
		await _close(s)
	GameState.career = keep
