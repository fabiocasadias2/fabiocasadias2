extends ManagerScreen
## ELENCO do técnico: lista ordenável e filtrável (SortableTable) com status na escalação (titular/banco), capitão,
## função, moral, condição física, forma, estatísticas da temporada, contrato e insatisfação. Cada linha abre o
## cartão do jogador (PlayerCard + radar + personalidade) com ações: escalar no lugar de um titular, banco, tirar do
## banco, capitão, treino individual, renovar contrato (NegotiationDialog) e rescindir. Tudo pela fachada
## (`set_lineup`, `set_captain`, `renew_player`, `release_player`, `set_individual_training`).
## Payload: {"player": pid} abre o cartão desse jogador; {"filter": i}.

const FILTERS: Array = [["Todos", ""], ["Goleiros", "GK"], ["Defesa", "DEF"], ["Meio", "MID"], ["Ataque", "ATT"],
	["Insatisfeitos", "unhappy"], ["Lesionados", "injured"], ["Contrato acabando", "contract"]]

var table: SortableTable
var filter_row: UISettingRow
var filter: String = ""
var rows: Array = []


func _init() -> void:
	ghost_title = "Elenco"


func _build_manager() -> void:
	if SceneRouter.payload.has("filter") and filter == "":
		filter = str(FILTERS[clampi(int(SceneRouter.payload["filter"]), 0, FILTERS.size() - 1)][1])
	var v: VBoxContainer = frame("Elenco")
	var top: HBoxContainer = UIKit.hbox(12)
	v.add_child(top)
	var items: Array = []
	for f: Array in FILTERS:
		items.append([f[1], f[0]])
	filter_row = UISettingRow.selector("Filtro", items, filter, func(x: Variant) -> void:
		filter = str(x)
		_fill())
	filter_row.name = "Filter"
	filter_row.custom_minimum_size = Vector2(660, 64)
	filter_row.size_flags_horizontal = Control.SIZE_FILL
	top.add_child(filter_row)
	var summary: Label = UIKit.label("", "SmallLabel")
	summary.name = "Summary"
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top.add_child(summary)
	table = SortableTable.new()
	table.name = "Table"
	table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table.row_activated.connect(func(_i: int, r: Dictionary) -> void: open_player(str(r["id"])))
	v.add_child(table)
	add_bottom("Escalação automática", "DarkButton", "reset", func() -> void:
		ManagerCareer.auto_lineup(c)
		UIToast.show_toast(self, "Assistente escalou o melhor time.", "ok")
		rebuild(), "AutoLineup")
	add_bottom("Tática", "PrimaryButton", "field", func() -> void: ManagerScreen.go("tactics"), "GoTactics")
	_fill()
	var focus_pid: String = str(SceneRouter.payload.get("player", ""))
	if focus_pid != "" and not has_meta("opened"):
		set_meta("opened", true)
		(func() -> void: open_player(focus_pid)).call_deferred()


func preferred_focus() -> Control:
	return table.row_buttons[0] if table != null and not table.row_buttons.is_empty() else filter_row


func _fill() -> void:
	var all: Array = ManagerCareer.squad(c)
	var lu: Dictionary = ManagerCareer.lineup(c)
	var y: int = CompetitionRunner.current_year(GameData.world)
	rows.clear()
	var n_unhappy: int = 0
	var cap: String = ""
	for r: Variant in all:
		var d: Dictionary = (r as Dictionary).duplicate()
		var pid: String = str(d["id"])
		if bool(d["unhappy"]) or bool(d["transfer_request"]):
			n_unhappy += 1
		if bool(d["captain"]):
			cap = str(d["name"])
		var slot: int = (lu["xi"] as Array).find(pid)
		# "01 GOL".."11 CA" (titulares na ordem dos slots), "Banco", "–" — a ordem alfabética já fica certa
		d["st"] = ("%02d %s" % [slot + 1, str(lu["roles"][slot]) if slot < (lu["roles"] as Array).size() else ""]) if slot >= 0 \
			else ("Banco" if bool(d["bench"]) else "–")
		d["name_flag"] = str(d["name"]) + (" (C)" if bool(d["captain"]) else "") + (" ✚" if int(d["injury_weeks"]) > 0 else "") \
			+ (" !" if bool(d["unhappy"]) or bool(d["transfer_request"]) else "")
		d["highlight"] = bool(d["transfer_request"])
		d["grp"] = Ratings.position_group(str(d["position"]))
		match filter:
			"", "GK", "DEF", "MID", "ATT":
				if filter != "" and d["grp"] != filter:
					continue
			"unhappy":
				if not (bool(d["unhappy"]) or bool(d["transfer_request"])):
					continue
			"injured":
				if int(d["injury_weeks"]) <= 0 and int(d["suspended"]) <= 0:
					continue
			"contract":
				if int(d["contract_until"]) > y:
					continue
		rows.append(d)
	table.setup([{"key": "st", "title": "Esc", "width": 112, "default_asc": true},
		{"key": "number", "title": "#", "width": 56, "numeric": true},
		{"key": "name_flag", "title": "Jogador", "expand": true, "width": 200},
		{"key": "position", "title": "Pos", "width": 72}, {"key": "age", "title": "Id", "width": 58, "numeric": true},
		{"key": "overall", "title": "OVR", "width": 74, "numeric": true},
		{"key": "morale", "title": "Moral", "width": 88, "numeric": true},
		{"key": "fitness", "title": "Cond", "width": 82, "numeric": true},
		{"key": "form", "title": "Forma", "width": 88, "numeric": true},
		{"key": "apps", "title": "J", "width": 54, "numeric": true}, {"key": "goals", "title": "G", "width": 54, "numeric": true},
		{"key": "contract_until", "title": "Contr", "width": 84, "numeric": true}], rows)
	table.sort_by("st", true)
	var s: Label = body.find_child("Summary", true, false) as Label
	if s != null:
		s.text = "%d jogadores · banco %d/9 · capitão: %s · %d insatisfeito(s)" % [all.size(), (lu["bench"] as Array).size(),
			cap if cap != "" else "—", n_unhappy]


## Cartão do jogador + ações do elenco.
func open_player(pid: String) -> void:
	var lu: Dictionary = ManagerCareer.lineup(c)
	var acts: Array = []
	var in_xi: bool = pid in lu["xi"]
	var in_bench: bool = pid in lu["bench"]
	acts.append(["Escalar como titular" if not in_xi else "Trocar de posição", func() -> void: _pick_slot(pid)])
	if in_xi or not in_bench:
		acts.append(["Banco", func() -> void: _to_bench(pid)])
	if in_bench:
		acts.append(["Tirar do banco", func() -> void: _apply(ManagerUI.lineup_swap(lu["xi"], lu["bench"], pid, -2), "Fora dos relacionados.")])
	acts.append(["Mais", func() -> void: _more(pid)])
	show_player(pid, acts)


func _more(pid: String) -> void:
	var opts: Array = ["Capitão", "Treino individual", "Renovar contrato", "Rescindir", "Voltar"]
	var d: UIDialog = UIDialog.message(self, ManagerCareer.player_detail(c, pid).get("name", ""), "O que fazer com o jogador?", opts, "person")
	d.closed.connect(func(i: int) -> void:
		match i:
			0:
				ManagerCareer.set_captain(c, pid)
				UIToast.show_toast(self, "Novo capitão definido.", "ok")
				rebuild()
			1:
				_individual(pid)
			2:
				renew(pid)
			3:
				_release(pid)
	)


func _pick_slot(pid: String) -> void:
	var lu: Dictionary = ManagerCareer.lineup(c)
	var opts: Array = []
	for i: int in (lu["xi"] as Array).size():
		var oid: String = str(lu["xi"][i])
		var role: String = str(lu["roles"][i]) if i < (lu["roles"] as Array).size() else "?"
		opts.append("%s · %s (%d → %d)" % [role, str(ManagerCareer.player_detail(c, oid).get("name", "?")),
			ManagerCareer.rating_at(oid, role), ManagerCareer.rating_at(pid, role)])
	opts.append("Cancelar")
	var box: VBoxContainer = UIKit.vbox(6)
	var sl: Array = ManagerUI.scroll_list(4)
	(sl[0] as Control).custom_minimum_size = Vector2(700, 470)
	box.add_child(sl[0])
	var dlg: UIDialog = UIDialog.custom(self, "Escalar no lugar de...", box, ["Cancelar"])
	for i2: int in (lu["xi"] as Array).size():
		var b: Button = ManagerUI.row_button(str(opts[i2]), "", "swap", 56)
		b.name = "Slot%d" % i2
		var k: int = i2
		b.pressed.connect(func() -> void:
			dlg.close(-1)
			_apply(ManagerUI.lineup_swap(lu["xi"], lu["bench"], pid, k), "Escalação atualizada."))
		(sl[1] as VBoxContainer).add_child(b)
	(func() -> void: ((sl[1] as VBoxContainer).get_child(0) as Control).grab_focus()).call_deferred()


func _to_bench(pid: String) -> void:
	var lu: Dictionary = ManagerCareer.lineup(c)
	if pid in lu["xi"]:
		# titular vai para o banco: entra o melhor reserva no mesmo slot
		var slot: int = (lu["xi"] as Array).find(pid)
		var role: String = str(lu["roles"][slot])
		var best: String = ""
		var bv: int = -1
		for b: Variant in lu["bench"]:
			var v: int = ManagerCareer.rating_at(str(b), role)
			if v > bv and (slot != 0 or str(ManagerCareer.player_detail(c, str(b)).get("position", "")) == "GOL"):
				bv = v
				best = str(b)
		if best == "":
			UIToast.show_toast(self, "Não há reserva para essa posição.", "aviso")
			return
		_apply(ManagerUI.lineup_swap(lu["xi"], lu["bench"], best, slot), "Trocado com o reserva.")
		return
	if (lu["bench"] as Array).size() >= SquadManager.BENCH_SIZE:
		UIToast.show_toast(self, "O banco já tem 9 jogadores.", "aviso")
		return
	_apply(ManagerUI.lineup_swap(lu["xi"], lu["bench"], pid, -1), "Relacionado no banco.")


func _apply(xb: Array, ok_text: String) -> bool:
	var r: Dictionary = ManagerCareer.set_lineup(c, xb[0], xb[1])
	var ok: bool = toast_result(r, ok_text)
	if ok:
		rebuild()
	return ok


func _individual(pid: String) -> void:
	var items: Array = [["", "Seguir o plano do time"]]
	for f: String in TrainingPlan.FOCI:
		if f != "equilibrado":
			items.append([f, str(TrainingPlan.FOCI[f]["name"])])
	var cur: String = str((ManagerCareer.training(c)["individual"] as Dictionary).get(pid, ""))
	var sel: Array = [cur]
	var row: UISettingRow = UISettingRow.selector("Foco individual", items, cur, func(x: Variant) -> void: sel[0] = str(x))
	row.custom_minimum_size = Vector2(620, 74)
	var d: UIDialog = UIDialog.custom(self, "Treino individual", row, ["Salvar", "Cancelar"])
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			ManagerCareer.set_individual_training(c, pid, str(sel[0]))
			UIToast.show_toast(self, "Plano individual salvo.", "ok"))


## Renovação pelo NegotiationDialog (salário semanal e anos). Contraproposta do jogador reabre o diálogo.
func renew(pid: String, wage: int = -1, years: int = 3) -> void:
	var dem: int = ManagerCareer.wage_demand(c, pid)
	var d: Dictionary = ManagerCareer.player_detail(c, pid)
	var w0: int = wage if wage > 0 else dem
	var dlg: UIDialog = NegotiationDialog.open(self, {"team_id": ManagerCareer.club_id(c), "kind": "renovacao", "value": w0,
		"wage": w0, "years": years, "wage_unit": "semana", "title": "Renovar: %s" % d.get("name", ""),
		"league_label": "Pedida: %s/sem" % ManagerUI.money(dem), "buttons": ["Propor", "Cancelar"]})
	dlg.closed.connect(func(i: int) -> void:
		if i != 0:
			return
		var o: Dictionary = dlg.get_meta("offer")
		var r: Dictionary = ManagerCareer.renew_player(c, pid, int(o["wage"]), int(o["years"]))
		toast_result(r, "Contrato renovado!")
		if str(r.get("status", "")) == "contraproposta":
			var ct: Dictionary = r["counter"]
			(func() -> void: renew(pid, int(ct["wage"]), int(ct["years"]))).call_deferred()
		else:
			rebuild())


func _release(pid: String) -> void:
	var d: UIDialog = UIDialog.confirm(self, "Rescindir contrato?", "O clube paga 50% dos salários restantes e o jogador fica livre.",
		"Rescindir", "Cancelar")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			var r: Dictionary = ManagerCareer.release_player(c, pid)
			if toast_result(r, "Contrato rescindido (%s)." % ManagerUI.money(r.get("cost", 0))):
				rebuild())
