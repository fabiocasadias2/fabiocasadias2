extends ManagerScreen
## CATEGORIAS DE BASE: jogadores da base (idade, posição, OVR, potencial, personalidade) com PROMOVER ao profissional;
## relatórios dos olheiros (promessas com faixa estimada de OVR/potencial, validade) com CONTRATAR para a base;
## olheiros do clube com o país que cada um observa (seletor → `assign_scout`). Fonte: `ManagerCareer.youth(c)`.

var tab_index: int = 0
var page: VBoxContainer


func _init() -> void:
	ghost_title = "Base"


func _build_manager() -> void:
	var y: Dictionary = ManagerCareer.youth(c)
	var v: VBoxContainer = frame("Categorias de base")
	tabs = UITabs.new()
	tabs.name = "Tabs"
	tabs.setup(["Jogadores da base (%d)" % (y["players"] as Array).size(), "Promessas (%d)" % (y["prospects"] as Array).size(), "Olheiros"])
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
	return tabs.buttons[tab_index] if tabs != null else null


func _fill() -> void:
	for ch: Node in page.get_children():
		page.remove_child(ch)
		ch.queue_free()
	var y: Dictionary = ManagerCareer.youth(c)
	match tab_index:
		0: _tab_players(y)
		1: _tab_prospects(y)
		_: _tab_scouts(y)


func _tab_players(y: Dictionary) -> void:
	var rows: Array = []
	for p: Variant in y["players"]:
		var d: Dictionary = (p as Dictionary).duplicate()
		d["pers"] = ", ".join(d.get("labels", []))
		rows.append(d)
	if rows.is_empty():
		page.add_child(ManagerUI.para("A base está vazia. Contrate promessas dos olheiros; na virada do ano chegam novos jovens.", "HeaderLabel"))
		return
	page.add_child(ManagerUI.para("Toque num jovem para promovê-lo ao elenco profissional (vaga no elenco e salário de profissional).", "SmallLabel"))
	var t := SortableTable.new()
	t.name = "YouthTable"
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	t.setup([{"key": "name", "title": "Nome", "expand": true, "width": 220}, {"key": "position", "title": "Pos", "width": 80},
		{"key": "age", "title": "Id", "width": 70, "numeric": true}, {"key": "overall", "title": "OVR", "width": 80, "numeric": true},
		{"key": "potential", "title": "Pot", "width": 80, "numeric": true}, {"key": "pers", "title": "Personalidade", "width": 380}], rows)
	t.sort_by("potential", false)
	t.row_activated.connect(func(_i: int, row: Dictionary) -> void: _promote_dialog(row))
	page.add_child(t)


func _promote_dialog(row: Dictionary) -> void:
	var pid: String = str(row["id"])
	var d: UIDialog = UIDialog.confirm(self, str(row["name"]), "%s · %d anos · OVR %d · potencial %d\n%s" % [str(row["position"]),
		int(row["age"]), int(row["overall"]), int(row["potential"]), str(row.get("pers", ""))], "Promover ao profissional", "Cancelar")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			promote(pid))


func promote(pid: String) -> Dictionary:
	var r: Dictionary = ManagerCareer.promote_youth(c, pid)
	if toast_result(r, "Promovido ao elenco principal!"):
		rebuild()
	return r


func _tab_prospects(y: Dictionary) -> void:
	var sl: Array = ManagerUI.scroll_list(8)
	page.add_child(sl[0])
	var box: VBoxContainer = sl[1]
	var pros: Array = y["prospects"]
	if pros.is_empty():
		box.add_child(ManagerUI.para("Nenhum relatório. Os olheiros descobrem promessas toda semana no país que observam (aba Olheiros).", "HeaderLabel"))
	var aw: int = int(GameData.world["abs_week"])
	for i: int in pros.size():
		var pr: Dictionary = pros[i]
		var row: HBoxContainer = UIKit.hbox(12)
		var s: Array = ManagerUI.section("", Vector2.ZERO, UITheme.GREEN)
		(s[1] as VBoxContainer).add_child(row)
		box.add_child(s[0])
		row.add_child(ManagerUI.chip(str(pr["position"]), ManagerUI.group_color(str(pr["position"]))))
		var tv: VBoxContainer = UIKit.vbox(0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(tv)
		tv.add_child(UIKit.label("%s · %d anos · %s" % [str(pr["name"]), int(pr["age"]), str(pr["nationality"])], "HeaderLabel"))
		var eo: Array = pr["est_overall"]
		var ep: Array = pr["est_potential"]
		tv.add_child(UIKit.label("OVR estimado %d–%d · potencial %d–%d · olheiro %s · vale por %d sem." % [int(eo[0]), int(eo[1]),
			int(ep[0]), int(ep[1]), str(pr.get("scout", "")), maxi(int(pr["expires"]) - aw, 0)], "SmallLabel"))
		var b: Button = UIKit.button("Contratar para a base", "PrimaryButton", "check", Vector2(300, 60))
		b.name = "Sign%d" % i
		var prid: String = str(pr["id"])
		b.pressed.connect(func() -> void:
			if toast_result(ManagerCareer.sign_prospect(c, prid), "Promessa contratada para a base!"):
				rebuild())
		row.add_child(b)


func _tab_scouts(y: Dictionary) -> void:
	var sl: Array = ManagerUI.scroll_list(8)
	page.add_child(sl[0])
	var box: VBoxContainer = sl[1]
	var countries: Array = []
	for cd: Dictionary in GameData.countries():
		countries.append([str(cd["id"]), str(cd.get("name", cd["id"]))])
	countries.sort_custom(func(a: Array, b: Array) -> bool: return str(a[1]) < str(b[1]))
	var home: String = str(GameData.get_team(ManagerCareer.club_id(c)).get("country_id", "BRA"))
	var asg: Dictionary = y["assignments"]
	var scouts: Array = y["scouts"]
	for i: int in scouts.size():
		var sd: Dictionary = scouts[i]
		var s: Array = ManagerUI.section("", Vector2.ZERO, UITheme.BLUE_2)
		box.add_child(s[0])
		var row: HBoxContainer = UIKit.hbox(12)
		(s[1] as VBoxContainer).add_child(row)
		row.add_child(UIIcon.make("globe", 44, UITheme.BLUE_2))
		var tv: VBoxContainer = UIKit.vbox(0)
		tv.custom_minimum_size = Vector2(420, 0)
		row.add_child(tv)
		tv.add_child(UIKit.label("%s · %d anos" % [str(sd["name"]), int(sd.get("age", 40))], "HeaderLabel"))
		tv.add_child(UIKit.label("Avalia habilidade %d/20 · potencial %d/20" % [int(sd.get("judging_ability", 10)),
			int(sd.get("judging_potential", 10))], "SmallLabel"))
		var sid: String = str(sd["id"])
		var sel: UISettingRow = UISettingRow.selector("Observando", countries, str(asg.get(sid, home)), func(x: Variant) -> void:
			ManagerCareer.assign_scout(c, sid, str(x)))
		sel.name = "Scout%d" % i
		sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(sel)
	box.add_child(ManagerUI.para("Olheiros melhores em potencial acham promessas mais vezes e estimam com menos erro.", "SmallLabel"))
