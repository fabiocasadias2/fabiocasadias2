extends ManagerScreen
## DIRETORIA: confiança da diretoria e da torcida, aviso de ULTIMATO, metas da temporada (principal em destaque) com a
## situação atual na liga × posição esperada, contrato do técnico (renovação oferecida pela diretoria → aceitar),
## reuniões e avaliações (fatos board_meeting/board_warning/season_end) e "pedir demissão".
## Sem clube (ou payload {"sacked": true}) vira a TELA DE DEMISSÃO: motivo, campanha no clube, propostas de emprego.

func _init() -> void:
	ghost_title = "Diretoria"


func needs_club() -> bool:
	return false


func _build_manager() -> void:
	if not ManagerCareer.employed(c):
		_build_sacked()
		return
	var b: Dictionary = ManagerCareer.board(c)
	var v: VBoxContainer = frame("Diretoria")
	if bool(b["ultimatum"]):
		var warn := PanelContainer.new()
		warn.name = "Ultimatum"
		warn.add_theme_stylebox_override("panel", UITheme.panel(UITheme.RED.darkened(0.2), 4, Color(0, 0, 0, 0), 0, Vector4(16, 8, 16, 8)))
		var wl: Label = UIKit.label("ULTIMATO: a diretoria perdeu a paciência. Abaixo de 15 de confiança você será demitido.", "HeaderLabel")
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.add_child(wl)
		v.add_child(warn)
	var h: HBoxContainer = UIKit.hbox(12)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	# --- confiança + metas
	var s1: Array = ManagerUI.section("Confiança e metas", Vector2.ZERO, UITheme.BLUE_2)
	(s1[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s1[0])
	var l1: VBoxContainer = s1[1]
	l1.add_child(ManagerUI.meter("Confiança da diretoria", float(b["confidence"]), 100.0, ManagerUI.level_color(float(b["confidence"]))))
	l1.add_child(ManagerUI.meter("Humor da torcida", float(b["fans"]), 100.0, ManagerUI.level_color(float(b["fans"]))))
	var lg: Dictionary = b.get("league", {})
	var ex: Dictionary = b.get("expected", {})
	if lg.is_empty():
		l1.add_child(ManagerUI.para("Liga: o campeonato ainda não começou (ou já terminou) nesta temporada.", "SmallLabel"))
	else:
		l1.add_child(ManagerUI.para("Liga: %dº de %d (%d pts em %d jogos) · esperado pela força do elenco: %dº" % [int(lg["pos"]),
			int(lg["teams"]), int(lg["points"]), int(lg["played"]), int(ex.get("pos", 0))], "HeaderLabel"))
	for g: Variant in b["goals"]:
		var gd: Dictionary = g
		var st: String = str(gd.get("status", "andamento"))
		var col: Color = UITheme.GREEN if st == "cumprida" else (UITheme.RED if st == "falhou" else UITheme.BLUE_2)
		var row: HBoxContainer = UIKit.hbox(8)
		row.add_child(ManagerUI.chip("PRINCIPAL" if bool(gd.get("primary", false)) else "META", UITheme.GOLD.darkened(0.3) if bool(gd.get("primary", false)) else UITheme.DARK_2))
		var gl: Label = ManagerUI.para(str(gd["text"]), "HeaderLabel" if bool(gd.get("primary", false)) else "SmallLabel")
		row.add_child(gl)
		row.add_child(ManagerUI.chip(st.to_upper(), col))
		l1.add_child(row)
	# --- contrato + reuniões
	var rv: VBoxContainer = UIKit.vbox(12)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(rv)
	var s2: Array = ManagerUI.section("Seu contrato", Vector2.ZERO, UITheme.GOLD)
	rv.add_child(s2[0])
	var con: Dictionary = c.get("contract", {})
	(s2[1] as VBoxContainer).add_child(ManagerUI.para("Até %d · %s por semana" % [int(con.get("until", 0)), ManagerUI.money(con.get("wage", 0))], "HeaderLabel"))
	var off: Dictionary = b.get("contract_offer", {})
	var ch: HBoxContainer = UIKit.hbox(8)
	(s2[1] as VBoxContainer).add_child(ch)
	if not off.is_empty():
		(s2[1] as VBoxContainer).add_child(ManagerUI.para("A diretoria oferece renovação até %d por %s/semana." % [int(off["until"]), ManagerUI.money(off["wage"])]))
		var ab: Button = UIKit.button("Aceitar renovação", "PrimaryButton", "check", Vector2(0, 64))
		ab.name = "AcceptRenewal"
		ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ab.pressed.connect(func() -> void:
			if toast_result(ManagerCareer.accept_renewal(c), "Contrato renovado!"):
				rebuild())
		ch.add_child(ab)
	var rb: Button = UIKit.button("Pedir demissão", "DarkButton", "close", Vector2(0, 64))
	rb.name = "Resign"
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rb.pressed.connect(_resign)
	ch.add_child(rb)
	var s3: Array = ManagerUI.section("Reuniões e avaliações", Vector2.ZERO, UITheme.LILAC_DARK)
	(s3[0] as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(s3[0])
	var sl: Array = ManagerUI.scroll_list(4)
	(s3[1] as VBoxContainer).add_child(sl[0])
	var evs: Array = ManagerCareer.events(c, {"type": ["board_meeting", "board_warning", "season_end", "board_goals", "manager_contract"], "limit": 12})
	for e: Variant in evs:
		(sl[1] as VBoxContainer).add_child(ManagerUI.para("• " + _event_text(e as Dictionary)))
	if evs.is_empty():
		(sl[1] as VBoxContainer).add_child(ManagerUI.para("A primeira reunião acontece a cada 4 semanas."))


func preferred_focus() -> Control:
	var b: Node = body.find_child("AcceptRenewal", true, false)
	if b == null:
		b = body.find_child("Resign", true, false)
	if b == null:
		b = body.find_child("AcceptJob0", true, false)
	return b as Control


func _event_text(e: Dictionary) -> String:
	var d: Dictionary = e["data"]
	var when: String = str(e.get("date", ""))
	match str(e["type"]):
		"board_meeting":
			return "%s · Reunião: diretoria %s (confiança %d)" % [when, str(d.get("verdict", "")), int(d.get("confidence", 0))]
		"board_warning":
			return "%s · ADVERTÊNCIA: confiança %d — ultimato" % [when, int(d.get("confidence", 0))]
		"season_end":
			return "%s · Fim de temporada: %dº de %d" % [when, int(d.get("position", 0)), int(d.get("teams", 0))]
		"board_goals":
			return "%s · Metas: %s" % [when, "; ".join(d.get("goals", []))]
		"manager_contract":
			return "%s · Contrato renovado até %d" % [when, int(d.get("until", 0))]
	return "%s · %s" % [when, str(e["type"])]


func _resign() -> void:
	var d: UIDialog = UIDialog.confirm(self, "Pedir demissão?", "Você deixa o clube agora e perde reputação. Depois pode aceitar propostas de outros clubes.",
		"Pedir demissão", "Cancelar")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			ManagerCareer.resign(c)
			rebuild())


# ------------------------------------------------------------------ tela de demissão

func _build_sacked() -> void:
	back_route = ManagerCareer.ROUTES["hub"]
	var v: VBoxContainer = frame("Fim de ciclo")
	var last: Array = ManagerCareer.events(c, {"type": "manager_sacked", "limit": 1})
	var reason: String = "Você está sem clube."
	var team: String = ""
	if not last.is_empty():
		var d: Dictionary = (last[0] as Dictionary)["data"]
		team = str(d.get("team", ""))
		reason = "Demitido do %s: %s." % [CompetitionRunner.team_name(team), str(d.get("reason", ""))] if str(d.get("reason", "")) != "pediu demissão" \
			else "Você deixou o %s." % CompetitionRunner.team_name(team)
	var h: HBoxContainer = UIKit.hbox(14)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	var s1: Array = ManagerUI.section("", Vector2(560, 0), UITheme.RED)
	h.add_child(s1[0])
	var l1: VBoxContainer = s1[1]
	l1.alignment = BoxContainer.ALIGNMENT_CENTER
	if team != "":
		var cr: TeamCrest = ManagerUI.crest(team, Vector2(110, 126))
		cr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cr.modulate = Color(1, 1, 1, 0.6)
		l1.add_child(cr)
	var big: Label = UIKit.label("DEMITIDO" if reason.begins_with("Demitido") else "SEM CLUBE", "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	big.add_theme_color_override("font_color", UITheme.RED_2)
	l1.add_child(big)
	l1.add_child(ManagerUI.para(reason, "HeaderLabel"))
	var pr: Dictionary = ManagerCareer.profile(c)
	var hist: Array = pr["history"]
	if not hist.is_empty():
		var hh: Dictionary = hist[hist.size() - 1]
		l1.add_child(ManagerUI.para("Campanha: %d jogos · %dV %dE %dD · %d título(s)" % [int(hh["games"]), int(hh["wins"]), int(hh["draws"]),
			int(hh["losses"]), int(hh["trophies"])]))
	l1.add_child(ManagerUI.para("Reputação atual: %d. Avance as semanas no hub para receber propostas de clubes com vaga." % int(pr["reputation"])))
	var s2: Array = ManagerUI.section("Propostas de emprego", Vector2.ZERO, UITheme.GOLD)
	(s2[0] as Control).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s2[0])
	var offers: Array = pr["job_offers"]
	if offers.is_empty():
		(s2[1] as VBoxContainer).add_child(ManagerUI.para("Nenhuma proposta por enquanto.", "HeaderLabel"))
	for i: int in offers.size():
		var od: Dictionary = offers[i]
		var row: HBoxContainer = UIKit.hbox(10)
		row.add_child(ManagerUI.crest(str(od["team"]), Vector2(44, 50)))
		var lbl: Label = ManagerUI.para("%s · até %d · %s/sem" % [CompetitionRunner.team_name(str(od["team"])), int(od["until"]),
			ManagerUI.money(od["wage"])], "HeaderLabel")
		row.add_child(lbl)
		var ab: Button = UIKit.button("Aceitar", "PrimaryButton", "check", Vector2(170, 60))
		ab.name = "AcceptJob%d" % i
		var tid: String = str(od["team"])
		ab.pressed.connect(func() -> void:
			if toast_result(ManagerCareer.accept_job(c, tid), "Bem-vindo ao novo clube!"):
				ManagerScreen.go("hub"))
		row.add_child(ab)
		(s2[1] as VBoxContainer).add_child(row)
	add_bottom("Voltar ao hub", "PrimaryButton", "home", func() -> void: ManagerScreen.go("hub"), "ToHub")
