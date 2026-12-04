extends ManagerScreen
## PERFIL DO TÉCNICO: abas Perfil (reputação, nível/XP, troféus, histórico por clube e temporadas), Especialidades
## (árvore de 6 habilidades com 3 níveis; pontos ganhos ao subir de nível → `ManagerCareer.learn_skill`),
## Propostas (ofertas de emprego → `accept_job`) e Opções da carreira (duração da partida 3D, dificuldade,
## autosave, coletiva automática, auxiliar escala o time → `set_option`). Abre também sem clube.
## Payload: {"tab": 0..3}.

const DURATIONS: Array = [[3.0, "3 min por tempo"], [5.0, "5 min por tempo"], [7.0, "7 min por tempo"], [10.0, "10 min por tempo"],
	[15.0, "15 min por tempo"], [45.0, "45 min por tempo"]]

var tab_index: int = 0
var page: VBoxContainer


func _init() -> void:
	ghost_title = "Perfil"


func needs_club() -> bool:
	return false


func _build_manager() -> void:
	if SceneRouter.payload.has("tab") and not has_meta("tab_set"):
		set_meta("tab_set", true)
		tab_index = int(SceneRouter.payload["tab"])
	elif not has_meta("tab_set") and not ManagerCareer.employed(c):
		set_meta("tab_set", true)
		tab_index = 2
	var pr: Dictionary = ManagerCareer.profile(c)
	var v: VBoxContainer = frame("Perfil do técnico")
	tabs = UITabs.new()
	tabs.name = "Tabs"
	var offers: int = (pr["job_offers"] as Array).size()
	tabs.setup(["Perfil", "Especialidades" + (" (%d pt)" % int(pr["skill_points"]) if int(pr["skill_points"]) > 0 else ""),
		"Propostas" + (" (%d)" % offers if offers > 0 else ""), "Opções"])
	tabs.tab_changed.connect(func(i: int) -> void:
		tab_index = i
		_fill())
	v.add_child(tabs)
	page = UIKit.vbox(8)
	page.name = "Page"
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(page)
	tabs.select(clampi(tab_index, 0, 3), false)
	_fill()


func preferred_focus() -> Control:
	return tabs.buttons[tab_index] if tabs != null else null


func _fill() -> void:
	for ch: Node in page.get_children():
		page.remove_child(ch)
		ch.queue_free()
	var pr: Dictionary = ManagerCareer.profile(c)
	match tab_index:
		0: _tab_profile(pr)
		1: _tab_skills(pr)
		2: _tab_offers(pr)
		_: _tab_options()


func _tab_profile(pr: Dictionary) -> void:
	var h: HBoxContainer = UIKit.hbox(12)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(h)
	var s1: Array = ManagerUI.section("", Vector2(520, 0), UITheme.BLUE_2)
	h.add_child(s1[0])
	var l1: VBoxContainer = s1[1]
	var top: HBoxContainer = UIKit.hbox(12)
	l1.add_child(top)
	top.add_child(UIIcon.make("person", 72, UITheme.WHITE))
	var nv: VBoxContainer = UIKit.vbox(0)
	top.add_child(nv)
	nv.add_child(UIKit.label(str(pr["name"]), "TitleLabel"))
	nv.add_child(UIKit.label("%s · %d anos · %s" % [str(pr["nationality"]), int(pr["age"]),
		ManagerCareer.club_name(c) if ManagerCareer.employed(c) else UIKit.tr_ui("sem clube")], "SmallLabel"))
	l1.add_child(ManagerUI.meter("Reputação %d" % int(pr["reputation"]), float(pr["reputation"]), 100.0, UITheme.GOLD))
	l1.add_child(ManagerUI.meter("Nível %d · XP %d / %d" % [int(pr["level"]), int(pr["xp"]), int(pr["xp_next"])], float(pr["xp"]),
		maxf(float(pr["xp_next"]), 1.0), UITheme.BLUE_2))
	l1.add_child(ManagerUI.para("Pontos de especialidade: %d · Demissões: %d" % [int(pr["skill_points"]), int(pr["sacked_count"])], "HeaderLabel"))
	var con: Dictionary = pr["contract"]
	if not con.is_empty():
		l1.add_child(ManagerUI.para("Contrato até %d · %s/semana" % [int(con.get("until", 0)), ManagerUI.money(con.get("wage", 0))]))
	var tro: Array = pr["trophies"]
	l1.add_child(UIKit.label(UIKit.tr_ui("Títulos (%d)") % tro.size(), "HeaderLabel"))
	if tro.is_empty():
		l1.add_child(ManagerUI.para("Nenhum título ainda."))
	for t: Variant in tro.slice(maxi(tro.size() - 6, 0)):
		var td: Dictionary = t
		var r: HBoxContainer = UIKit.hbox(8)
		r.add_child(UIIcon.make("trophy", 28, UITheme.GOLD))
		r.add_child(ManagerUI.para("%s %s · %s" % [str(td["name"]), str(td["season"]), CompetitionRunner.team_name(str(td["team"]))]))
		l1.add_child(r)
	var s2: Array = ManagerUI.section("Histórico na carreira", Vector2.ZERO, UITheme.LILAC_DARK)
	(s2[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s2[0])
	var rows: Array = []
	for hh: Variant in pr["history"]:
		var d: Dictionary = hh
		var g: int = int(d["games"])
		rows.append({"team_id": str(d["team_id"]), "team": CompetitionRunner.team_name(str(d["team_id"])),
			"period": "%d–%s" % [int(d["from"]), str(d["to"]) if int(d["to"]) > 0 else "hoje"], "games": g, "wins": int(d["wins"]),
			"draws": int(d["draws"]), "losses": int(d["losses"]), "pct": roundi(100.0 * float(int(d["wins"]) * 3 + int(d["draws"])) / float(maxi(g * 3, 1))),
			"trophies": int(d["trophies"]), "reason": str(d.get("reason", ""))})
	rows.reverse()
	var t1 := SortableTable.new()
	t1.name = "History"
	t1.setup([{"key": "team_id", "title": "", "width": 50, "crest": true}, {"key": "team", "title": "Clube", "expand": true, "width": 180},
		{"key": "period", "title": "Período", "width": 150}, {"key": "games", "title": "J", "width": 60, "numeric": true},
		{"key": "wins", "title": "V", "width": 60, "numeric": true}, {"key": "draws", "title": "E", "width": 60, "numeric": true},
		{"key": "losses", "title": "D", "width": 60, "numeric": true}, {"key": "pct", "title": "Aprov.", "width": 90, "numeric": true},
		{"key": "trophies", "title": "Tít.", "width": 70, "numeric": true}], rows)
	t1.custom_minimum_size = Vector2(0, 150)
	(s2[1] as VBoxContainer).add_child(t1)
	var seasons: Array = pr["seasons"]
	(s2[1] as VBoxContainer).add_child(UIKit.label(UIKit.tr_ui("Temporadas"), "HeaderLabel"))
	if seasons.is_empty():
		(s2[1] as VBoxContainer).add_child(ManagerUI.para("A primeira temporada ainda está em andamento: %d jogos, %dV %dE %dD." % [
			int(c["season"]["games"]), int(c["season"]["wins"]), int(c["season"]["draws"]), int(c["season"]["losses"])]))
	for s: Variant in seasons.slice(maxi(seasons.size() - 5, 0)):
		var sd: Dictionary = s
		(s2[1] as VBoxContainer).add_child(ManagerUI.para("%s · %s · %dº na liga · %d jogos, %dV %dE %dD, %d título(s)" % [str(sd.get("season_label", sd.get("year", ""))),
			CompetitionRunner.team_name(str(sd.get("team", ""))), int(sd.get("league_pos", 0)), int(sd.get("games", 0)), int(sd.get("wins", 0)),
			int(sd.get("draws", 0)), int(sd.get("losses", 0)), int(sd.get("trophies", 0))]))


func _tab_skills(pr: Dictionary) -> void:
	page.add_child(ManagerUI.para("Pontos disponíveis: %d. Cada nível custa o número do nível (1, 2, 3). Ganhe pontos subindo de nível (XP de jogos, títulos e metas)." % int(pr["skill_points"]), "HeaderLabel"))
	var grid := GridContainer.new()
	grid.name = "Skills"
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	page.add_child(grid)
	var icons: Dictionary = {"motivador": "bolt", "estrategista": "field", "formador": "star", "negociador": "handshake",
		"disciplinador": "shield", "preparador": "whistle"}
	for sk: Variant in ManagerCareer.skills(c):
		var sd: Dictionary = sk
		var s: Array = ManagerUI.section("", Vector2.ZERO, UITheme.GOLD if int(sd["level"]) > 0 else UITheme.DARK_2)
		(s[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		(s[0] as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
		grid.add_child(s[0])
		var sv: VBoxContainer = s[1]
		var top: HBoxContainer = UIKit.hbox(10)
		sv.add_child(top)
		top.add_child(UIIcon.make(str(icons.get(str(sd["id"]), "star")), 40, UITheme.GOLD))
		top.add_child(UIKit.label(str(sd["name"]), "HeaderLabel"))
		var stars: HBoxContainer = UIKit.hbox(2)
		for i: int in int(sd["max"]):
			stars.add_child(UIIcon.make("star", 24, UITheme.GOLD if i < int(sd["level"]) else Color(1, 1, 1, 0.25)))
		top.add_child(UIKit.expand())
		top.add_child(stars)
		sv.add_child(ManagerUI.para(str(sd["desc"])))
		var maxed: bool = int(sd["level"]) >= int(sd["max"])
		var cost: int = int(sd["next_cost"])
		var b: Button = UIKit.button("Completa" if maxed else "Aprender nível %d (%d pt)" % [int(sd["level"]) + 1, cost],
			"PrimaryButton", "check" if maxed else "up", Vector2(0, 58))
		b.name = "Learn_" + str(sd["id"])
		b.disabled = maxed or cost > int(pr["skill_points"])
		var id: String = str(sd["id"])
		b.pressed.connect(func() -> void:
			if toast_result(ManagerCareer.learn_skill(c, id), "Especialidade aprendida!"):
				rebuild())
		sv.add_child(b)


func _tab_offers(pr: Dictionary) -> void:
	var offers: Array = pr["job_offers"]
	var sl: Array = ManagerUI.scroll_list(8)
	page.add_child(sl[0])
	var box: VBoxContainer = sl[1]
	if offers.is_empty():
		box.add_child(ManagerUI.para("Nenhuma proposta de emprego no momento. Clubes com vaga procuram técnicos pela reputação (%d)." % int(pr["reputation"]), "HeaderLabel"))
	for i: int in offers.size():
		var od: Dictionary = offers[i]
		var s: Array = ManagerUI.section("", Vector2.ZERO, UITheme.GOLD)
		box.add_child(s[0])
		var row: HBoxContainer = UIKit.hbox(12)
		(s[1] as VBoxContainer).add_child(row)
		row.add_child(ManagerUI.crest(str(od["team"]), Vector2(56, 64)))
		var tv: VBoxContainer = UIKit.vbox(0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(tv)
		tv.add_child(UIKit.label(CompetitionRunner.team_name(str(od["team"])), "HeaderLabel"))
		tv.add_child(UIKit.label("Contrato até %d · %s/semana" % [int(od["until"]), ManagerUI.money(od["wage"])], "SmallLabel"))
		var ab: Button = UIKit.button("Aceitar" if not ManagerCareer.employed(c) else "Trocar de clube", "PrimaryButton", "check", Vector2(240, 62))
		ab.name = "AcceptJob%d" % i
		var tid: String = str(od["team"])
		ab.pressed.connect(func() -> void: _accept(tid))
		row.add_child(ab)


func _accept(tid: String) -> void:
	var go_on := func() -> void:
		if toast_result(ManagerCareer.accept_job(c, tid), "Bem-vindo ao novo clube!"):
			ManagerScreen.go("hub")
	if not ManagerCareer.employed(c):
		go_on.call()
		return
	var d: UIDialog = UIDialog.confirm(self, "Trocar de clube?", "Você deixa o %s e assume o %s." % [ManagerCareer.club_name(c),
		CompetitionRunner.team_name(tid)], "Aceitar", "Cancelar")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			go_on.call())


func _tab_options() -> void:
	var o: Dictionary = c.get("options", {})
	var sl: Array = ManagerUI.scroll_list(8)
	page.add_child(sl[0])
	var box: VBoxContainer = sl[1]
	var cur: float = float(o.get("half_minutes", 5.0))
	var best: float = 5.0
	for d: Array in DURATIONS:
		if absf(float(d[0]) - cur) < absf(best - cur):
			best = float(d[0])
	var dur: UISettingRow = UISettingRow.selector("Partida 3D: duração", DURATIONS, best, func(x: Variant) -> void:
		ManagerCareer.set_option(c, "half_minutes", float(x)))
	dur.name = "OptDuration"
	box.add_child(dur)
	var diffs: Array = Consts.DIFFICULTIES.map(func(d: String) -> Array: return [d, Consts.DIFFICULTY_NAMES[d]])
	var df: UISettingRow = UISettingRow.selector("Dificuldade", diffs, str(o.get("difficulty", "semi")), func(x: Variant) -> void:
		ManagerCareer.set_option(c, "difficulty", str(x)))
	df.name = "OptDifficulty"
	box.add_child(df)
	for it: Array in [["autosave", "Salvar automaticamente a cada semana"], ["auto_press", "Coletivas respondidas pelo assessor"],
			["assistant_lineup", "Auxiliar escala o time ao simular"]]:
		var key: String = str(it[0])
		var t: UISettingRow = UISettingRow.toggle(str(it[1]), bool(o.get(key, false)), func(x: Variant) -> void:
			ManagerCareer.set_option(c, key, bool(x)))
		t.name = "Opt_" + key
		box.add_child(t)
	var sv: UISettingRow = UISettingRow.action("Salvar carreira agora", "Salvar", func() -> void:
		var slot: int = SaveSystem.current_slot if SaveSystem.current_slot > 0 else maxi(SaveSystem.first_free_slot(), 1)
		UIToast.show_toast(self, ("Salvo no slot %d" % slot) if ManagerCareer.save(slot) else "Falha ao salvar", "ok"), "check")
	sv.name = "OptSave"
	box.add_child(sv)
	var mm: UISettingRow = UISettingRow.action("Menu principal", "Sair", func() -> void: SceneRouter.goto(GameState.MAIN_MENU), "home")
	mm.name = "OptMenu"
	box.add_child(mm)
