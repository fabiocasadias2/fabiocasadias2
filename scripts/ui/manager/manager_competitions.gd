extends ManagerScreen
## COMPETIÇÕES do clube (liga primeiro): seletor da competição (e do grupo, quando houver), abas Classificação
## (SortableTable com escudos, linha do clube destacada), Artilharia, Jogos do clube e Histórico (campeões das
## edições anteriores e artilheiro). Fonte: `ManagerCareer.competitions/standings/top_scorers/comp_fixtures/comp_history`.

var comps: Array = []
var comp_index: int = 0
var group: int = -1
var tab_index: int = 0
var page: VBoxContainer


func _init() -> void:
	ghost_title = "Competições"


func _build_manager() -> void:
	comps = ManagerCareer.competitions(c)
	var v: VBoxContainer = frame("Competições")
	if comps.is_empty():
		v.add_child(ManagerUI.para("Nenhuma competição em andamento.", "HeaderLabel"))
		return
	comp_index = clampi(comp_index, 0, comps.size() - 1)
	var ci: Dictionary = comps[comp_index]
	var top: HBoxContainer = UIKit.hbox(10)
	v.add_child(top)
	var opts: Array = []
	for i: int in comps.size():
		opts.append([i, "%s %s" % [str(comps[i]["name"]), str(comps[i]["season"])]])
	var sel: UISettingRow = UISettingRow.selector("Competição", opts, comp_index, func(x: Variant) -> void:
		comp_index = int(x)
		group = -1
		rebuild())
	sel.name = "Comp"
	sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(sel)
	if int(ci["groups"]) > 1:
		if group < 0:
			group = ManagerCareer.my_group(c, str(ci["inst"]))
		var gopts: Array = []
		for g: int in int(ci["groups"]):
			gopts.append([g, "Grupo %s" % char(65 + g)])
		var gs: UISettingRow = UISettingRow.selector("Grupo", gopts, group, func(x: Variant) -> void:
			group = int(x)
			_fill())
		gs.name = "Group"
		gs.custom_minimum_size = Vector2(420, 0)
		top.add_child(gs)
	else:
		group = 0
	var stage: Label = UIKit.label("%s %s · fase: %s" % [str(ci["name"]), str(ci["season"]), str(ci["stage"])], "HeaderLabel")
	v.add_child(stage)
	tabs = UITabs.new()
	tabs.name = "Tabs"
	tabs.setup(["Classificação", "Artilharia", "Jogos do clube", "Histórico"])
	tabs.tab_changed.connect(func(i: int) -> void:
		tab_index = i
		_fill())
	v.add_child(tabs)
	page = UIKit.vbox(8)
	page.name = "Page"
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(page)
	tabs.select(tab_index, false)
	_fill()


func preferred_focus() -> Control:
	var s: Node = body.find_child("Comp", true, false)
	return s as Control if s != null else null


func _fill() -> void:
	for ch: Node in page.get_children():
		page.remove_child(ch)
		ch.queue_free()
	var ci: Dictionary = comps[comp_index]
	var inst: String = str(ci["inst"])
	match tab_index:
		0:
			var rows: Array = []
			for r: Variant in ManagerCareer.standings(c, inst, maxi(group, 0)):
				var d: Dictionary = (r as Dictionary).duplicate()
				d["highlight"] = str(d["team_id"]) == ManagerCareer.club_id(c)
				rows.append(d)
			if rows.is_empty():
				page.add_child(ManagerUI.para("Fase eliminatória: veja os jogos do clube.", "HeaderLabel"))
				return
			var t := SortableTable.new()
			t.name = "Standings"
			t.size_flags_vertical = Control.SIZE_EXPAND_FILL
			t.setup([{"key": "pos", "title": "#", "width": 60, "numeric": true, "default_asc": true},
				{"key": "_crest", "title": "", "width": 50, "crest": true},
				{"key": "team_name", "title": "Clube", "expand": true, "width": 200},
				{"key": "points", "title": "P", "width": 70, "numeric": true}, {"key": "played", "title": "J", "width": 60, "numeric": true},
				{"key": "wins", "title": "V", "width": 60, "numeric": true}, {"key": "draws", "title": "E", "width": 60, "numeric": true},
				{"key": "losses", "title": "D", "width": 60, "numeric": true}, {"key": "gf", "title": "GP", "width": 66, "numeric": true},
				{"key": "ga", "title": "GC", "width": 66, "numeric": true}, {"key": "gd", "title": "SG", "width": 66, "numeric": true}], rows)
			page.add_child(t)
		1:
			var rows2: Array = []
			var i: int = 1
			for s: Variant in ManagerCareer.top_scorers(c, inst, 20):
				var d2: Dictionary = (s as Dictionary).duplicate()
				d2["rank"] = i
				d2["team_name"] = CompetitionRunner.team_name(str(d2["team_id"]))
				d2["highlight"] = str(d2["team_id"]) == ManagerCareer.club_id(c)
				rows2.append(d2)
				i += 1
			if rows2.is_empty():
				page.add_child(ManagerUI.para("Ninguém marcou ainda.", "HeaderLabel"))
				return
			var t2 := SortableTable.new()
			t2.name = "Scorers"
			t2.size_flags_vertical = Control.SIZE_EXPAND_FILL
			t2.setup([{"key": "rank", "title": "#", "width": 60, "numeric": true, "default_asc": true},
				{"key": "name", "title": "Jogador", "expand": true, "width": 200}, {"key": "_crest", "title": "", "width": 50, "crest": true},
				{"key": "team_name", "title": "Clube", "width": 280}, {"key": "goals", "title": "Gols", "width": 90, "numeric": true},
				{"key": "assists", "title": "Assist.", "width": 100, "numeric": true}], rows2)
			page.add_child(t2)
		2:
			var sl: Array = ManagerUI.scroll_list(6)
			page.add_child(sl[0])
			var fxs: Array = ManagerCareer.comp_fixtures(c, inst)
			if fxs.is_empty():
				(sl[1] as VBoxContainer).add_child(ManagerUI.para("Sem jogos.", "HeaderLabel"))
			for j: int in fxs.size():
				var f: Dictionary = fxs[j]
				var b := Button.new()
				b.name = "Fixture%d" % j
				b.theme_type_variation = "GhostButton"
				b.custom_minimum_size = Vector2(0, 64)
				b.focus_mode = Control.FOCUS_ALL
				var row: HBoxContainer = UIKit.hbox(10)
				row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				row.offset_left = 14
				row.offset_right = -14
				row.mouse_filter = Control.MOUSE_FILTER_IGNORE
				b.add_child(row)
				var lab: Label = UIKit.label("%s\n%s" % [str(f.get("date_label", "")), str(f.get("round_name", ""))], "SmallLabel")
				lab.custom_minimum_size = Vector2(230, 0)
				lab.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				row.add_child(lab)
				var line: HBoxContainer = ManagerUI.fixture_line(f)
				line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				line.mouse_filter = Control.MOUSE_FILTER_IGNORE
				row.add_child(line)
				(sl[1] as VBoxContainer).add_child(b)
		3:
			var sl2: Array = ManagerUI.scroll_list(6)
			page.add_child(sl2[0])
			var hist: Array = ManagerCareer.comp_history(c, str(ci["def_id"]))
			if hist.is_empty():
				(sl2[1] as VBoxContainer).add_child(ManagerUI.para("Primeira edição na carreira: o histórico aparece ao fim da temporada.", "HeaderLabel"))
			for k: int in range(hist.size() - 1, -1, -1):
				var h: Dictionary = hist[k]
				var row: HBoxContainer = UIKit.hbox(10)
				row.add_child(UIIcon.make("trophy", 36, UITheme.GOLD))
				if str(h.get("champion", "")) != "":
					row.add_child(ManagerUI.crest(str(h["champion"]), Vector2(40, 46)))
				var ts: Dictionary = h.get("top_scorer", {})
				var txt: String = "%s — campeão: %s · vice: %s" % [str(h.get("season", "")), CompetitionRunner.team_name(str(h.get("champion", ""))),
					CompetitionRunner.team_name(str(h.get("runner_up", "")))]
				if not ts.is_empty():
					txt += " · artilheiro: %s (%d)" % [str(ts.get("name", "")), int(ts.get("goals", 0))]
				row.add_child(ManagerUI.para(txt, "HeaderLabel"))
				(sl2[1] as VBoxContainer).add_child(row)
