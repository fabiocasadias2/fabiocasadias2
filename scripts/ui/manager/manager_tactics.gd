extends ManagerScreen
## CENTRAL TÁTICA: prancheta arrastável (TacticalBoard do Agente 7; toque/mouse arrastam, no controle LB/RB escolhe a
## ficha e o direcional move) com os 11 titulares nas posições da tática; abas:
##   Estilo      formação (TacticsData.FORMATIONS), pressão, linha defensiva, largura, ritmo, posse × contra-ataque,
##               mentalidade, linha de impedimento;
##   Jogadores   os 11 slots (função do slot, jogador, nota na posição): trocar jogador, papel e instruções individuais;
##   Bola parada capitão e cobradores (pênalti, falta, escanteio);
##   Presets     "segurar resultado / equilibrar / buscar vitória" e táticas personalizadas salvas.
## As mudanças ficam numa cópia local até SALVAR (`ManagerCareer.set_tactics`, que sanitiza; trocar a formação custa
## familiaridade). Trocas de jogador vão direto para `set_lineup`. Posições arrastadas viram `positions` (frame do
## TacticsData, ver ManagerUI.xz_from_board) e chegam ao motor 3D por `TacticsData.to_match`.

const LEVELS3: Array = [["baixa", "Baixa"], ["media", "Média"], ["alta", "Alta"]]
const WIDTHS: Array = [["estreita", "Estreita"], ["normal", "Normal"], ["larga", "Larga"]]
const TEMPOS: Array = [["lento", "Lento"], ["normal", "Normal"], ["rapido", "Rápido"]]
const STYLES: Array = [["posse", "Posse de bola"], ["equilibrado", "Equilibrado"], ["direto", "Jogo direto"], ["contra_ataque", "Contra-ataque"]]
const MENTALITIES: Array = [["defender_resultado", "Segurar resultado"], ["defensiva", "Defensiva"], ["equilibrada", "Equilibrada"],
	["ofensiva", "Ofensiva"], ["buscar_vitoria", "Buscar a vitória"]]

var tac: Dictionary = {}
var dirty: bool = false
var board: TacticalBoard
var panel_box: VBoxContainer
var tab_index: int = 0
var info_label: Label
var save_button: Button


func _init() -> void:
	ghost_title = "Tática"


func _build_manager() -> void:
	if tac.is_empty():
		tac = ManagerCareer.tactics(c).duplicate(true)
		tac = TacticsData.sanitize(tac)
	if SceneRouter.payload.has("tab") and not has_meta("tab_set"):
		set_meta("tab_set", true)
		tab_index = int(SceneRouter.payload["tab"])
	var v: VBoxContainer = frame("Central tática")
	var h: HBoxContainer = UIKit.hbox(14)
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(h)
	# prancheta
	var lv: VBoxContainer = UIKit.vbox(6)
	lv.custom_minimum_size = Vector2(380, 0)
	h.add_child(lv)
	board = TacticalBoard.new()
	board.name = "Board"
	board.custom_minimum_size = Vector2(380, 380)
	board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(board)
	info_label = UIKit.label("", "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lv.add_child(info_label)
	_setup_board()
	board.token_moved.connect(func(_id: String, _p: Vector2) -> void: _positions_from_board())
	board.token_selected.connect(func(id: String) -> void: _info_for(id))
	# painel de abas
	var rv: VBoxContainer = UIKit.vbox(8)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(rv)
	tabs = UITabs.new()
	tabs.name = "Tabs"
	tabs.setup(["Estilo", "Jogadores", "Bola parada", "Presets"])
	tabs.tab_changed.connect(func(i: int) -> void:
		tab_index = i
		_fill_panel())
	rv.add_child(tabs)
	var sl: Array = ManagerUI.scroll_list(6)
	rv.add_child(sl[0])
	panel_box = sl[1]
	tabs.select(clampi(tab_index, 0, 3), false)
	_fill_panel()
	add_bottom("Restaurar posições", "DarkButton", "reset", reset_positions, "ResetPositions")
	add_bottom("Escalação automática", "DarkButton", "team", func() -> void:
		save_tactics(true)
		ManagerCareer.auto_lineup(c)
		UIToast.show_toast(self, "Assistente escalou o melhor time para a %s." % str(tac["formation"]), "ok")
		rebuild(), "AutoLineup")
	save_button = add_bottom("Salvar tática", "PrimaryButton", "check", func() -> void: save_tactics(), "SaveTactics")
	_refresh_info()


func preferred_focus() -> Control:
	return tabs.buttons[tab_index] if tabs != null else null


func on_back() -> void:
	if not dirty:
		super()
		return
	var d: UIDialog = UIDialog.confirm(self, "Salvar a tática?", "Há mudanças não salvas na tática.", "Salvar", "Descartar")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			save_tactics(true)
		dirty = false
		SceneRouter.goto(back_route))


# ------------------------------------------------------------------ prancheta

func _setup_board() -> void:
	var lu: Dictionary = ManagerCareer.lineup(c)
	var players: Array = []
	for pid: Variant in lu["xi"]:
		var d: Dictionary = ManagerCareer.player_detail(c, str(pid))
		var nm: String = str(d.get("name", "?"))
		var parts: PackedStringArray = nm.split(" ")
		players.append({"id": str(pid), "number": int(d.get("number", 0)), "name": parts[parts.size() - 1] if parts.size() > 0 else nm})
	board.setup(players, str(tac["formation"]))
	var pos: Array = TacticsData.slot_positions(tac)
	for i: int in mini(board.tokens.size(), pos.size()):
		board.tokens[i]["pos"] = ManagerUI.board_from_xz(pos[i])
	board.queue_redraw()


func _positions_from_board() -> void:
	var out: Array = []
	for t: Dictionary in board.tokens:
		out.append(ManagerUI.xz_from_board(t["pos"]))
	if out.size() == 11:
		tac["positions"] = out
		_mark()


func reset_positions() -> void:
	tac["positions"] = []
	_setup_board()
	_mark()


func _info_for(pid: String) -> void:
	var lu: Dictionary = ManagerCareer.lineup(c)
	var i: int = (lu["xi"] as Array).find(pid)
	if i < 0:
		return
	var role: String = str(lu["roles"][i])
	var d: Dictionary = ManagerCareer.player_detail(c, pid)
	var papel: String = str((TacticsData.ROLES.get(str((tac["roles"] as Dictionary).get(pid, "")), {}) as Dictionary).get("name", "sem função"))
	info_label.text = "%s · %s · nota na posição %d · %s" % [role, str(d.get("name", "")), ManagerCareer.rating_at(pid, role), papel]


func _refresh_info() -> void:
	var fam: float = float(GameData.world["teams"][ManagerCareer.club_id(c)].get("familiarity", 60.0))
	info_label.text = "Formação %s · familiaridade %d%%%s" % [str(tac["formation"]), roundi(fam),
		" · posições personalizadas" if (tac.get("positions", []) as Array).size() == 11 else ""]


func _mark() -> void:
	dirty = true
	if save_button != null:
		save_button.text = UIKit.tr_ui("Salvar tática") + " *"


# ------------------------------------------------------------------ abas

func _clear_panel() -> void:
	for ch: Node in panel_box.get_children():
		panel_box.remove_child(ch)
		ch.queue_free()


func _fill_panel() -> void:
	_clear_panel()
	match tab_index:
		0:
			_tab_style()
		1:
			_tab_players()
		2:
			_tab_set_pieces()
		3:
			_tab_presets()


func _sel(title: String, items: Array, key: String, cb: Callable = Callable()) -> UISettingRow:
	var r: UISettingRow = UISettingRow.selector(title, items, tac.get(key, items[0][0]), func(x: Variant) -> void:
		set_value(key, x)
		if cb.is_valid():
			cb.call())
	r.name = "Opt_" + key
	panel_box.add_child(r)
	return r


func _tab_style() -> void:
	var forms: Array = []
	for f: String in TacticsData.FORMATIONS:
		forms.append([f, f])
	_sel("Formação", forms, "formation", func() -> void:
		tac["positions"] = []
		_setup_board()
		_refresh_info())
	_sel("Mentalidade", MENTALITIES, "mentality")
	_sel("Estilo (posse × contra-ataque)", STYLES, "style")
	_sel("Pressão", LEVELS3, "pressure")
	_sel("Linha defensiva", LEVELS3, "defensive_line")
	_sel("Largura", WIDTHS, "width")
	_sel("Ritmo", TEMPOS, "tempo")
	var trap: UISettingRow = UISettingRow.toggle("Linha de impedimento", bool(tac.get("offside_trap", false)), func(x: Variant) -> void:
		set_value("offside_trap", bool(x)))
	trap.name = "Opt_offside_trap"
	panel_box.add_child(trap)
	panel_box.add_child(ManagerUI.para(_effect_text()))


## Resumo do efeito da tática na simulação (TacticsData.sim_modifiers).
func _effect_text() -> String:
	var m: Dictionary = TacticsData.sim_modifiers(tac, {}, 60.0)
	var f := func(v: float) -> String: return ("%+.1f" % v).replace(".", ",")
	return "Efeito estimado na simulação: ataque %s · defesa %s · meio-campo %s · posse %s · desgaste ×%s" % [
		f.call(float(m["attack"])), f.call(float(m["defense"])), f.call(float(m["midfield"])), f.call(float(m["possession"])),
		("%.2f" % float(m["fatigue"])).replace(".", ",")]


func set_value(key: String, v: Variant) -> void:
	tac[key] = v
	_mark()
	_refresh_info()


func _tab_players() -> void:
	var lu: Dictionary = ManagerCareer.lineup(c)
	for i: int in (lu["xi"] as Array).size():
		var pid: String = str(lu["xi"][i])
		var role: String = str(lu["roles"][i]) if i < (lu["roles"] as Array).size() else "?"
		var d: Dictionary = ManagerCareer.player_detail(c, pid)
		var papel: String = str((TacticsData.ROLES.get(str((tac["roles"] as Dictionary).get(pid, "")), {}) as Dictionary).get("name", ""))
		var n_instr: int = ((tac["instructions"] as Dictionary).get(pid, {}) as Dictionary).size()
		var right: String = "nota %d" % ManagerCareer.rating_at(pid, role)
		if papel != "":
			right += " · " + papel
		if n_instr > 0:
			right += " · %d instr." % n_instr
		var b: Button = ManagerUI.row_button("%s  %s" % [role, str(d.get("name", "?"))], right, "person", 58)
		b.name = "Slot%d" % i
		var k: int = i
		b.pressed.connect(func() -> void: _slot_menu(k))
		panel_box.add_child(b)
	var bench: Array = lu["bench"]
	var names: Array = []
	for b2: Variant in bench:
		names.append(str(ManagerCareer.player_detail(c, str(b2)).get("name", "?")))
	panel_box.add_child(ManagerUI.para("Banco (%d): %s" % [bench.size(), ", ".join(names)]))


func _slot_menu(slot: int) -> void:
	var lu: Dictionary = ManagerCareer.lineup(c)
	var pid: String = str(lu["xi"][slot])
	var d: UIDialog = UIDialog.message(self, "%s · %s" % [str(lu["roles"][slot]), str(ManagerCareer.player_detail(c, pid).get("name", ""))],
		"Escolha o que mudar neste slot.", ["Trocar jogador", "Função (papel)", "Instruções individuais", "Ver jogador", "Voltar"], "field")
	d.closed.connect(func(i: int) -> void:
		match i:
			0:
				_pick_player(slot)
			1:
				_pick_role(pid, str(lu["roles"][slot]))
			2:
				_instructions(pid)
			3:
				show_player(pid)
	)


## Escolhe quem joga no slot (todos os disponíveis, ordenados pela nota na função do slot).
func _pick_player(slot: int) -> void:
	var lu: Dictionary = ManagerCareer.lineup(c)
	var role: String = str(lu["roles"][slot])
	var cands: Array = []
	for r: Variant in ManagerCareer.squad(c):
		var rd: Dictionary = r
		if int(rd["injury_weeks"]) > 0 or int(rd["suspended"]) > 0:
			continue
		cands.append([ManagerCareer.rating_at(str(rd["id"]), role), rd])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) > int(b[0]))
	var box: VBoxContainer = UIKit.vbox(4)
	var sl: Array = ManagerUI.scroll_list(4)
	(sl[0] as Control).custom_minimum_size = Vector2(720, 470)
	box.add_child(sl[0])
	var dlg: UIDialog = UIDialog.custom(self, "Quem joga de %s?" % role, box, ["Cancelar"])
	for cd: Variant in cands:
		var rd2: Dictionary = (cd as Array)[1]
		var tag: String = "titular" if bool(rd2["starter"]) else ("banco" if bool(rd2["bench"]) else "fora")
		var b: Button = ManagerUI.row_button("%s (%s)" % [str(rd2["name"]), str(rd2["position"])],
			"nota %d · cond. %d · %s" % [int((cd as Array)[0]), int(rd2["fitness"]), tag], "person", 54)
		var id: String = str(rd2["id"])
		b.pressed.connect(func() -> void:
			dlg.close(-1)
			swap_player(id, slot))
		(sl[1] as VBoxContainer).add_child(b)
	(func() -> void:
		if (sl[1] as VBoxContainer).get_child_count() > 0:
			((sl[1] as VBoxContainer).get_child(0) as Control).grab_focus()).call_deferred()


## Põe `pid` no slot e grava a escalação (validada pela fachada).
func swap_player(pid: String, slot: int) -> bool:
	var lu: Dictionary = ManagerCareer.lineup(c)
	var xb: Array = ManagerUI.lineup_swap(lu["xi"], lu["bench"], pid, slot)
	var r: Dictionary = ManagerCareer.set_lineup(c, xb[0], xb[1])
	if toast_result(r, "Escalação atualizada."):
		_setup_board()
		_fill_panel()
		return true
	return false


func _pick_role(pid: String, slot_role: String) -> void:
	var grp: String = Ratings.position_group(slot_role)
	var items: Array = [["", "Sem função específica"]]
	for id: String in TacticsData.ROLES:
		if str(TacticsData.ROLES[id]["group"]) == grp:
			items.append([id, str(TacticsData.ROLES[id]["name"])])
	var cur: String = str((tac["roles"] as Dictionary).get(pid, ""))
	var sel: Array = [cur]
	var row: UISettingRow = UISettingRow.selector("Função", items, cur, func(x: Variant) -> void: sel[0] = str(x))
	row.custom_minimum_size = Vector2(640, 74)
	var d: UIDialog = UIDialog.custom(self, "Função do jogador", row, ["Aplicar", "Cancelar"])
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			set_role(pid, str(sel[0])))


func set_role(pid: String, role_id: String) -> void:
	if role_id == "":
		(tac["roles"] as Dictionary).erase(pid)
	else:
		(tac["roles"] as Dictionary)[pid] = role_id
	_mark()
	_fill_panel()


func _instructions(pid: String) -> void:
	var cur: Dictionary = ((tac["instructions"] as Dictionary).get(pid, {}) as Dictionary).duplicate()
	var box: VBoxContainer = UIKit.vbox(4)
	var sl: Array = ManagerUI.scroll_list(4)
	(sl[0] as Control).custom_minimum_size = Vector2(640, 460)
	box.add_child(sl[0])
	for k: String in ManagerUI.INSTRUCTIONS:
		var key: String = k
		var t: UISettingRow = UISettingRow.toggle(str(ManagerUI.INSTRUCTIONS[k]), bool(cur.get(k, false)), func(x: Variant) -> void:
			if bool(x):
				cur[key] = true
			else:
				cur.erase(key))
		(sl[1] as VBoxContainer).add_child(t)
	var d: UIDialog = UIDialog.custom(self, "Instruções individuais", box, ["Aplicar", "Cancelar"])
	(func() -> void: ((sl[1] as VBoxContainer).get_child(0) as Control).grab_focus()).call_deferred()
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			set_instructions(pid, cur))


func set_instructions(pid: String, instr: Dictionary) -> void:
	if instr.is_empty():
		(tac["instructions"] as Dictionary).erase(pid)
	else:
		(tac["instructions"] as Dictionary)[pid] = instr
	_mark()
	_fill_panel()


func _tab_set_pieces() -> void:
	var lu: Dictionary = ManagerCareer.lineup(c)
	var items: Array = [["", "Automático"]]
	for pid: Variant in (lu["xi"] as Array) + (lu["bench"] as Array):
		items.append([str(pid), str(ManagerCareer.player_detail(c, str(pid)).get("name", "?"))])
	_sel("Capitão", items, "captain")
	_sel("Pênaltis", items, "penalty_taker")
	_sel("Faltas", items, "free_kick_taker")
	_sel("Escanteios", items, "corner_taker")
	panel_box.add_child(ManagerUI.para("O capitão com liderança alta (15+) melhora a moral de todos a cada semana."))


func _tab_presets() -> void:
	var quick: HBoxContainer = UIKit.hbox(8)
	panel_box.add_child(quick)
	for q: Array in [["segurar_resultado", "Segurar"], ["equilibrar", "Equilibrar"], ["buscar_vitoria", "Buscar vitória"]]:
		var b: Button = UIKit.button(str(q[1]), "DarkButton", "", Vector2(0, 64))
		b.name = "Quick_" + str(q[0])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var key: String = str(q[0])
		b.pressed.connect(func() -> void:
			tac = TacticsData.apply_quick(tac, key)
			_mark()
			UIToast.show_toast(self, "Preset aplicado: %s (salve para valer)." % str(q[1]), "info"))
		quick.add_child(b)
	var nh: HBoxContainer = UIKit.hbox(8)
	panel_box.add_child(nh)
	var name_edit := LineEdit.new()
	name_edit.name = "PresetName"
	name_edit.placeholder_text = UIKit.tr_ui("Nome da tática")
	name_edit.text = "Minha tática %d" % ((c.get("tactic_presets", {}) as Dictionary).size() + 1)
	name_edit.custom_minimum_size = Vector2(0, 64)
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nh.add_child(name_edit)
	var sb: Button = UIKit.button("Salvar como preset", "PrimaryButton", "check", Vector2(0, 64))
	sb.name = "SavePreset"
	sb.pressed.connect(func() -> void: save_preset(name_edit.text.strip_edges()))
	nh.add_child(sb)
	var presets: Dictionary = c.get("tactic_presets", {})
	if presets.is_empty():
		panel_box.add_child(ManagerUI.para("Nenhuma tática personalizada salva ainda."))
	for pname: Variant in presets:
		var p: Dictionary = presets[pname]
		var b2: Button = ManagerUI.row_button(str(pname), "%s · %s · pressão %s" % [str(p.get("formation", "")),
			str(p.get("mentality", "")), str(p.get("pressure", ""))], "list", 56)
		var nm: String = str(pname)
		b2.pressed.connect(func() -> void: load_preset(nm))
		panel_box.add_child(b2)


func save_preset(pname: String) -> void:
	if pname == "":
		UIToast.show_toast(self, "Dê um nome à tática.", "aviso")
		return
	save_tactics(true)
	ManagerCareer.save_preset(c, pname)
	UIToast.show_toast(self, "Tática \"%s\" salva." % pname, "ok")
	_fill_panel()


func load_preset(pname: String) -> void:
	var r: Dictionary = ManagerCareer.load_preset(c, pname)
	if toast_result(r, "Tática \"%s\" carregada." % pname):
		tac = TacticsData.sanitize(ManagerCareer.tactics(c).duplicate(true))
		dirty = false
		rebuild()


## Grava a tática local na fonte única (world.teams[clube].tactics) pela fachada.
func save_tactics(quiet: bool = false) -> bool:
	var r: Dictionary = ManagerCareer.set_tactics(c, tac)
	if not bool(r.get("ok", false)):
		toast_result(r)
		return false
	tac = TacticsData.sanitize(ManagerCareer.tactics(c).duplicate(true))
	dirty = false
	if save_button != null:
		save_button.text = UIKit.tr_ui("Salvar tática")
	_refresh_info()
	if not quiet:
		UIToast.show_toast(self, "Tática salva.", "ok")
	return true
