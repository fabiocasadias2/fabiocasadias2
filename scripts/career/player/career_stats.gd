extends CareerScreen
## Estatísticas da carreira (tela_7) sobre o estádio: abas VISÃO GERAL (totais), TEMPORADA (ano atual),
## HISTÓRICO (temporadas e clubes) e PRÊMIOS (troféus e prêmios individuais: Chuteira de Ouro, Melhor Assistente,
## Melhor Jogador, Jogador Jovem). À esquerda o cartão do jogador (OVR, bandeira, posição, altura, peso, idade) com
## o modelo 3D; botão APOSENTADORIA (a partir dos 30, com confirmação). Também mostra a carreira encerrada.

var stage: MenuStage3D
var content: VBoxContainer
var tab_bar: UITabs


func _init() -> void:
	bg_style = "menu"


func allow_retired() -> bool:
	return true


func _build_career() -> void:
	bg.visible = false
	stage = MenuStage3D.new()
	stage.name = "Stage"
	add_child(stage)
	move_child(stage, bg.get_index() + 1)
	stage.setup({"scenery": "arena_moderna", "time_of_day": "tarde", "quality": 1})
	stage.add_player(CareerScreen.user_model(c), CareerScreen.user_kit(c), Vector3(0, 0, 0), 0.15, "vitrine_bracos_tras")
	stage.aim_camera(Vector3(3.15, 1.3, 5.6), Vector3(3.15, 1.15, 0), 36.0, false)
	var v: VBoxContainer = UIKit.vbox(0)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 40
	body.add_child(v)
	tab_bar = UITabs.new()
	tab_bar.name = "Tabs"
	tab_bar.custom_minimum_size = Vector2(1000, 72)
	tab_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tab_bar.setup(["Visão geral", "Temporada", "Histórico", "Prêmios"], "top")
	tab_bar.tab_changed.connect(_show)
	tabs = tab_bar
	v.add_child(tab_bar)
	var row: HBoxContainer = UIKit.hbox(0)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	row.add_child(_player_panel())
	content = UIKit.vbox(0)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(content)
	v.add_child(UIKit.vsep(16))
	var bar: HBoxContainer = make_bottom_bar()
	v.add_child(bar)
	if str(c.get("phase", "")) == "retired":
		back_route = GameState.MAIN_MENU
	else:
		var rb: Button = UIKit.button("Aposentadoria", "DarkButton", "close", Vector2(340, 72))
		rb.name = "Retire"
		rb.pressed.connect(_retire)
		bar.add_child(rb)
		bar.move_child(rb, 1)
		bar.add_child(UIKit.expand())
	_show(int(SceneRouter.payload.get("tab", 0)))
	if bool(SceneRouter.payload.get("retired", false)) or str(c.get("phase", "")) == "retired":
		_retired_banner.call_deferred()


func preferred_focus() -> Control:
	return tab_bar.buttons[0] if tab_bar != null and not tab_bar.buttons.is_empty() else null


func _player_panel() -> PanelContainer:
	var p: Dictionary = PlayerCareer.player(c)
	var pan := PanelContainer.new()
	pan.add_theme_stylebox_override("panel", UITheme.panel(Color(0.04, 0.06, 0.2, 0.35), 0, Color(0, 0, 0, 0), 0, Vector4(18, 14, 18, 18)))
	pan.custom_minimum_size = Vector2(520, 0)
	pan.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v: VBoxContainer = UIKit.vbox(6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pan.add_child(v)
	var ovr := PanelContainer.new()
	ovr.add_theme_stylebox_override("panel", UITheme.panel(UITheme.WHITE, 3, Color(0, 0, 0, 0), 0, Vector4(10, 0, 10, 2)))
	ovr.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var ol: Label = UIKit.label(str(int(p.get("overall", 0))), "InkLabel", HORIZONTAL_ALIGNMENT_CENTER)
	ol.add_theme_font_override("font", UITheme.font_title())
	ol.add_theme_font_size_override("font_size", 40)
	ovr.add_child(ol)
	v.add_child(ovr)
	v.add_child(UIKit.expand())
	var nb := PanelContainer.new()
	nb.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.BLUE, 0.85), 0, Color(0, 0, 0, 0), 0, Vector4(16, 8, 16, 10)))
	v.add_child(nb)
	var nv: VBoxContainer = UIKit.vbox(4)
	nb.add_child(nv)
	var nm: Label = UIKit.label(str(p.get("display_name", "")), "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	nm.add_theme_font_size_override("font_size", 36)
	nv.add_child(nm)
	var meta: HBoxContainer = UIKit.hbox(8)
	meta.alignment = BoxContainer.ALIGNMENT_CENTER
	nv.add_child(meta)
	meta.add_child(FlagChip.new().set_country(str(p.get("nationality", ""))))
	meta.add_child(chip(str(p.get("position", "")), UITheme.BLUE_2.darkened(0.2)))
	meta.add_child(chip(PlayerArchetypes.display_name(str(p.get("archetype", ""))), UITheme.PURPLE))
	nv.add_child(UIKit.label("%d cm, %d kg, %d anos" % [int(p.get("height_cm", 175)), int(p.get("weight_kg", 70)), int(p.get("age", 0))],
		"HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	return pan


func _clear() -> void:
	for ch: Node in content.get_children():
		ch.queue_free()


func _grid_for(s: Dictionary) -> StatsGrid:
	var avg: float = float(s.get("rating_sum", 0.0)) / float(s["apps"]) if int(s.get("apps", 0)) > 0 else 0.0
	var aw: Dictionary = _award_counts()
	var g := StatsGrid.new()
	g.setup([["Classificação", ("%.1f" % avg).replace(".", ",")], ["Vitórias", int(s.get("wins", 0))], ["Empates", int(s.get("draws", 0))],
		["Derrotas", int(s.get("losses", 0))], ["Aparições", int(s.get("apps", 0))], ["Titularidades", int(s.get("starts", 0))],
		["Gols", int(s.get("goals", 0))], ["Assistências", int(s.get("assists", 0))]], 4,
		[["ball", "Chuteira de ouro", int(aw.get("golden_boot", 0))], ["star", "Melhor assistente", int(aw.get("top_assists", 0))]])
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return g


func _award_counts() -> Dictionary:
	var out: Dictionary = {}
	for a: Variant in c.get("history", {}).get("awards", []):
		var k: String = str((a as Dictionary)["id"])
		out[k] = int(out.get(k, 0)) + 1
	return out


func _with_side(main: Control) -> void:
	var h: HBoxContainer = UIKit.hbox(0)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(h)
	h.add_child(main)
	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(460, 0)
	side.alignment = BoxContainer.ALIGNMENT_CENTER
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pan := PanelContainer.new()
	pan.add_theme_stylebox_override("panel", UITheme.panel(Color(0.04, 0.06, 0.2, 0.35), 0, Color(0, 0, 0, 0), 0, Vector4(16, 16, 16, 16)))
	pan.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(pan)
	pan.add_child(side)
	var trophies: Array = c.get("history", {}).get("trophies", [])
	var ic := UIIcon.make("trophy", 160, Color(1, 1, 1, 0.35 if trophies.is_empty() else 0.9))
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	side.add_child(ic)
	if trophies.is_empty():
		var l: Label = UIKit.label("Ainda não conquistou nenhum troféu", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
		side.add_child(l)
	else:
		var l2: Label = UIKit.label("%d troféu(s)" % trophies.size(), "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
		l2.add_theme_color_override("font_color", UITheme.GOLD)
		side.add_child(l2)
		for t: Variant in trophies.slice(maxi(trophies.size() - 4, 0)):
			side.add_child(UIKit.label("%s" % str((t as Dictionary)["name"]), "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER))


func _show(i: int) -> void:
	_clear()
	tab_bar.select(i, false)
	match i:
		0:
			_with_side(_grid_for(PlayerCareer.totals(c)))
		1:
			var s: Dictionary = c.get("season", {})
			var v: VBoxContainer = UIKit.vbox(10)
			v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			v.add_child(_grid_for(s))
			var extra := PanelContainer.new()
			extra.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY, 0.8), 0, Color(0, 0, 0, 0), 0, Vector4(20, 10, 20, 10)))
			var tr_avg: float = float(s.get("training_sum", 0.0)) / float(s["trainings"]) if int(s.get("trainings", 0)) > 0 else 0.0
			extra.add_child(UIKit.label("Temporada %d · %d min · %d jogos sem sofrer gol · %d vezes melhor em campo · treinos: %d (média %.1f) · confiança: %s" % [
				int(s.get("year", 0)), int(s.get("minutes", 0)), int(s.get("clean_sheets", 0)), int(s.get("motm", 0)),
				int(s.get("trainings", 0)), tr_avg, CareerCoach.trust_label(CareerCoach.trust(c))], "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER))
			v.add_child(extra)
			_with_side(v)
		2:
			_history()
		3:
			_awards()


func _history() -> void:
	var v: VBoxContainer = UIKit.vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(v)
	var pan := PanelContainer.new()
	pan.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY, 0.88), 0, Color(0, 0, 0, 0), 0, Vector4(12, 8, 12, 8)))
	pan.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(pan)
	var rows: Array = []
	var seasons: Array = (c.get("history", {}).get("seasons", []) as Array).duplicate()
	var cur: Dictionary = (c.get("season", {}) as Dictionary).duplicate()
	if int(cur.get("apps", 0)) > 0:
		cur["team_id"] = str(c.get("club_id", ""))
		cur["category"] = "(em andamento)"
		cur["avg_rating"] = snappedf(float(cur["rating_sum"]) / float(cur["apps"]), 0.01)
		cur["overall"] = int(PlayerCareer.player(c).get("overall", 0))
		seasons.append(cur)
	for s: Variant in seasons:
		var sd: Dictionary = s
		rows.append({"year": int(sd.get("year", 0)), "team_id": str(sd.get("team_id", "")), "team": CompetitionRunner.team_name(str(sd.get("team_id", ""))),
			"cat": str(sd.get("category", "")), "apps": int(sd.get("apps", 0)), "goals": int(sd.get("goals", 0)),
			"assists": int(sd.get("assists", 0)), "avg": float(sd.get("avg_rating", 0.0)), "ovr": int(sd.get("overall", 0))})
	var t := SortableTable.new()
	t.name = "Seasons"
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t.setup([{"key": "year", "title": "Ano", "width": 100, "numeric": true}, {"key": "team", "title": "Clube", "expand": true, "crest": true},
		{"key": "cat", "title": "Categoria", "width": 220}, {"key": "apps", "title": "J", "width": 80, "numeric": true},
		{"key": "goals", "title": "G", "width": 80, "numeric": true}, {"key": "assists", "title": "A", "width": 80, "numeric": true},
		{"key": "avg", "title": "Nota", "width": 100, "numeric": true}, {"key": "ovr", "title": "OVR", "width": 90, "numeric": true}], rows)
	pan.add_child(t)
	var clubs: Array = []
	for cl: Variant in c.get("history", {}).get("clubs", []):
		var cd: Dictionary = cl
		clubs.append("%s (%d–%s, %s)" % [CompetitionRunner.team_name(str(cd["team_id"])), int(cd["from"]),
			str(cd["to"]) if int(cd["to"]) > 0 else "hoje", {"base": "base", "profissional": "profissional", "transferencia": "transferência",
			"emprestimo": "empréstimo", "livre": "livre"}.get(str(cd["kind"]), str(cd["kind"]))])
	var nat: Dictionary = c.get("national", {})
	var caps: Array = []
	for lvl: Variant in nat.get("caps", {}):
		caps.append("%s: %d jogos, %d gols" % [str(lvl), int(nat["caps"][lvl]), int(nat.get("goals", {}).get(lvl, 0))])
	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY_2, 0.9), 0, Color(0, 0, 0, 0), 0, Vector4(16, 8, 16, 8)))
	var il: Label = UIKit.label("Clubes: %s\nSeleção: %s" % [", ".join(clubs), ", ".join(caps) if not caps.is_empty() else "sem jogos"], "SmallLabel")
	il.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(il)
	v.add_child(info)


func _awards() -> void:
	var h: HBoxContainer = UIKit.hbox(16)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(h)
	var aw: Dictionary = _award_counts()
	var g := StatsGrid.new()
	g.setup([["Troféus", (c.get("history", {}).get("trophies", []) as Array).size()], ["Chuteira de ouro", int(aw.get("golden_boot", 0))],
		["Melhor assistente", int(aw.get("top_assists", 0))], ["Melhor jogador", int(aw.get("best_player", 0))],
		["Jogador jovem", int(aw.get("young_player", 0))], ["Reputação", roundi(float(c.get("reputation", 0)))]], 3,
		[["trophy", "Títulos", (c.get("history", {}).get("trophies", []) as Array).size()]])
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(g)
	var lp := PanelContainer.new()
	lp.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY, 0.88), 0, Color(0, 0, 0, 0), 0, Vector4(18, 12, 18, 12)))
	lp.custom_minimum_size = Vector2(560, 0)
	h.add_child(lp)
	var lv: VBoxContainer = UIKit.vbox(6)
	lp.add_child(lv)
	lv.add_child(section_title("Conquistas"))
	var any: bool = false
	for t: Variant in c.get("history", {}).get("trophies", []):
		lv.add_child(UIKit.label("Título: %s" % str((t as Dictionary)["name"]), "HeaderLabel"))
		any = true
	for a: Variant in c.get("history", {}).get("awards", []):
		var ad: Dictionary = a
		lv.add_child(UIKit.label("Prêmio: %s — %s" % [str(ad["name"]), str(ad["comp"])], "SmallLabel"))
		any = true
	if not any:
		lv.add_child(UIKit.label("Nenhuma conquista ainda. Os prêmios saem no fim de cada liga.", "SmallLabel"))


func _retire() -> void:
	var chk: Dictionary = PlayerCareer.can_retire(c)
	if not bool(chk["ok"]):
		UIToast.show_toast(self, str(chk["reason"]), "aviso", 3.0)
		return
	var d: UIDialog = UIDialog.confirm(self, "Aposentadoria", "Pendurar as chuteiras agora? A carreira será encerrada.", "Aposentar", "Cancelar")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			PlayerCareer.retire(c, "Aposentadoria opcional")
			SaveSystem.autosave()
			SceneRouter.goto(PlayerCareer.ROUTES["stats"], {"retired": true}))


func _retired_banner() -> void:
	var r: Dictionary = c.get("retired", {})
	if r.is_empty():
		return
	var tot: Dictionary = r.get("totals", {})
	UIDialog.message(self, "Fim de carreira", "%s se aposentou aos %d anos (%d).\n%d jogos · %d gols · %d assistências · nota média %.2f\n%d troféu(s)." % [
		str((r.get("player", {}) as Dictionary).get("display_name", "")), int(r.get("age", 0)), int(r.get("year", 0)), int(tot.get("apps", 0)),
		int(tot.get("goals", 0)), int(tot.get("assists", 0)), float(tot.get("avg_rating", 0.0)),
		(c.get("history", {}).get("trophies", []) as Array).size()], ["OK"], "trophy")
