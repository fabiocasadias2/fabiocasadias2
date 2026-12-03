class_name MatchStatsView
extends VBoxContainer
## Resultado / estatísticas de uma partida (HUD de fim de jogo, tela match_result e Carreira):
## cabeçalho com escudos, siglas e placar (+ pênaltis), barras comparativas (posse, finalizações, no alvo,
## escanteios, faltas, passes, cartões) e lista de gols/cartões; cartão "Sua atuação" quando há jogador do usuário.
##   var v := MatchStatsView.new(); add_child(v); v.setup(GameState.last_match_result, GameState.pending_match)

const ROWS: Array = [["possession", "Posse de bola", true], ["shots", "Finalizações", false],
	["shots_on_target", "No alvo", false], ["corners", "Escanteios", false], ["fouls", "Faltas", false],
	["passes", "Passes", false], ["yellow", "Amarelos", false]]


func setup(r: Dictionary, cfg: Dictionary, user_player_id: String = "") -> MatchStatsView:
	for c: Node in get_children():
		c.queue_free()
	add_theme_constant_override("separation", 8)
	var hid: String = str(cfg.get("home_team_id", ""))
	var aid: String = str(cfg.get("away_team_id", ""))
	var ht: Dictionary = GameData.get_team(hid)
	var at: Dictionary = GameData.get_team(aid)
	var hc: Color = UIKit.color((ht.get("colors", {}) as Dictionary).get("primary", "#e8173f"), UITheme.RED)
	var ac: Color = UIKit.color((at.get("colors", {}) as Dictionary).get("primary", "#3b33e6"), UITheme.BLUE)
	if hc.is_equal_approx(ac):
		ac = UIKit.color((at.get("away_colors", {}) as Dictionary).get("primary", "#ffffff"))
	# cabeçalho
	var head: HBoxContainer = UIKit.hbox(18)
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(head)
	var c1 := TeamCrest.new()
	c1.custom_minimum_size = Vector2(64, 72)
	c1.set_team(hid)
	head.add_child(c1)
	var hn: Label = UIKit.label(str(ht.get("name", "Mandante")).to_upper(), "HeaderLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	hn.custom_minimum_size = Vector2(260, 0)
	hn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(hn)
	var sp := PanelContainer.new()
	sp.add_theme_stylebox_override("panel", UITheme.panel(UITheme.WHITE, 2, Color(0, 0, 0, 0), 0, Vector4(18, 4, 18, 4)))
	head.add_child(sp)
	var sv: VBoxContainer = UIKit.vbox(0)
	sp.add_child(sv)
	var sc: Label = UIKit.label("%d - %d" % [int(r.get("home_goals", 0)), int(r.get("away_goals", 0))], "InkLabel",
		HORIZONTAL_ALIGNMENT_CENTER)
	sc.name = "Score"
	sc.add_theme_font_override("font", UITheme.font_title())
	sc.add_theme_font_size_override("font_size", 46)
	sv.add_child(sc)
	if int(r.get("home_pens", 0)) + int(r.get("away_pens", 0)) > 0:
		sv.add_child(UIKit.label("Pên. %d - %d" % [int(r["home_pens"]), int(r["away_pens"])], "InkSmall", HORIZONTAL_ALIGNMENT_CENTER))
	var an: Label = UIKit.label(str(at.get("name", "Visitante")).to_upper(), "HeaderLabel")
	an.custom_minimum_size = Vector2(260, 0)
	an.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_child(an)
	var c2 := TeamCrest.new()
	c2.custom_minimum_size = Vector2(64, 72)
	c2.set_team(aid)
	head.add_child(c2)
	var sub: String = str(cfg.get("competition_name", ""))
	if bool(r.get("abandoned", false)):
		sub += "  ·  " + UIKit.tr_ui("Partida abandonada")
	add_child(UIKit.label(sub, "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER))
	# corpo: barras | eventos
	var body: HBoxContainer = UIKit.hbox(20)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	var bars := PanelContainer.new()
	bars.theme_type_variation = "CardPanel"
	bars.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bars.size_flags_stretch_ratio = 1.5
	body.add_child(bars)
	var bv: VBoxContainer = UIKit.vbox(7)
	bars.add_child(bv)
	var st: Dictionary = r.get("stats", {})
	for row: Array in ROWS:
		var key: String = str(row[0])
		var hv: float = float(st.get(key + "_home", 0))
		var av: float = float(st.get(key + "_away", 0))
		if key == "possession":
			hv = float(st.get("possession_home", 50.0))
			av = float(st.get("possession_away", 100.0 - hv))
		bv.add_child(_bar_row(str(row[1]), hv, av, bool(row[2]), hc, ac))
	var ev_panel := PanelContainer.new()
	ev_panel.theme_type_variation = "CardPanel"
	ev_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(ev_panel)
	var ev: VBoxContainer = UIKit.vbox(6)
	ev_panel.add_child(ev)
	ev.add_child(UIKit.label("Lances", "HeaderLabel"))
	var ps: Dictionary = r.get("player_stats", {})
	var n: int = 0
	for e: Variant in r.get("events", []):
		if not e is Dictionary:
			continue
		var t: String = str((e as Dictionary).get("type", ""))
		if not t in ["goal", "own_goal", "yellow", "red", "penalty_goal"]:
			continue
		var pd: Dictionary = ps.get(str((e as Dictionary).get("player_id", "")), {})
		var icon: String = "ball" if t.contains("goal") else "flag"
		var col: Color = UITheme.WHITE if t.contains("goal") else (UITheme.GOLD if t == "yellow" else UITheme.RED)
		var line: HBoxContainer = UIKit.hbox(8)
		line.add_child(UIIcon.make(icon, 22, col))
		var side_s: String = str((e as Dictionary).get("team", ""))
		var txt: String = "%d'  %s (%s)%s" % [int((e as Dictionary).get("minute", 0)), str(pd.get("name", "?")),
			str(GameData.get_team(hid if side_s == "home" else aid).get("short", side_s)),
			"  " + UIKit.tr_ui("contra") if t == "own_goal" else ""]
		var l: Label = UIKit.label(txt, "")
		l.clip_text = true
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(l)
		ev.add_child(line)
		n += 1
		if n >= 9:
			break
	if n == 0:
		ev.add_child(UIKit.label("Sem gols nem cartões.", "SmallLabel"))
	var up: Dictionary = r.get("user_player", {})
	if user_player_id != "" and not up.is_empty():
		ev.add_child(UIKit.expand())
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.panel(UITheme.LILAC, 4, Color(0, 0, 0, 0), 0, Vector4(16, 6, 16, 6)))
		ev.add_child(card)
		var uh: HBoxContainer = UIKit.hbox(14)
		card.add_child(uh)
		var rating: Label = UIKit.label(("%.1f" % float(up.get("rating", 6.0))).replace(".", ","), "InkLabel")
		rating.add_theme_font_override("font", UITheme.font_title())
		rating.add_theme_font_size_override("font_size", 38)
		uh.add_child(rating)
		uh.add_child(UIKit.label(UIKit.tr_ui("Sua atuação") + "\n%d min · %d G · %d A" % [int(up.get("minutes", 0)),
			int(up.get("goals", 0)), int(up.get("assists", 0))], "InkSmall"))
	return self


func _bar_row(title: String, hv: float, av: float, pct: bool, hc: Color, ac: Color) -> Control:
	var v: VBoxContainer = UIKit.vbox(2)
	var h: HBoxContainer = UIKit.hbox(8)
	v.add_child(h)
	var hl: Label = UIKit.label(("%d%%" % roundi(hv)) if pct else str(int(hv)), "HeaderLabel")
	hl.add_theme_font_size_override("font_size", 20)
	hl.custom_minimum_size = Vector2(60, 0)
	h.add_child(hl)
	var tl: Label = UIKit.label(UIKit.tr_ui(title).to_upper(), "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tl)
	var al: Label = UIKit.label(("%d%%" % roundi(av)) if pct else str(int(av)), "HeaderLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	al.custom_minimum_size = Vector2(60, 0)
	al.add_theme_font_size_override("font_size", 20)
	h.add_child(al)
	var bar := _CompareBar.new()
	bar.custom_minimum_size = Vector2(0, 6)
	bar.k = 0.5 if hv + av <= 0.0 else hv / (hv + av)
	bar.hc = hc
	bar.ac = ac
	v.add_child(bar)
	return v


class _CompareBar extends Control:
	var k: float = 0.5
	var hc: Color = Color.RED
	var ac: Color = Color.BLUE

	func _draw() -> void:
		var w: float = size.x
		draw_rect(Rect2(0, 0, w * k - 2, size.y), hc)
		draw_rect(Rect2(w * k + 2, 0, w * (1.0 - k) - 2, size.y), ac)
