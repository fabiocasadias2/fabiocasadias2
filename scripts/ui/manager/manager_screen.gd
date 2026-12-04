class_name ManagerScreen
extends UIScreen
## Base das telas 2D do Modo Treinador (Etapa 9B). Lê a carreira de `GameState.career` e conversa SÓ com a fachada
## `ManagerCareer`. Sem carreira de técnico ativa mostra um aviso (as cenas abrem sozinhas no smoke test).
## Payload de desenvolvimento/capturas: {"demo": "start"|"season"} monta uma carreira de exemplo (world reduzido).
## Layout padrão (`frame`): faixa de título à esquerda + faixa do clube à direita, conteúdo no meio e barra inferior
## com "voltar" (B/Esc volta ao hub). Subclasses implementam `_build_manager()` e podem exigir clube (`needs_club`).

var c: Dictionary = {}
var content: VBoxContainer
var bottom_bar: HBoxContainer
var title_text: String = ""


func _build() -> void:
	var demo: String = str(SceneRouter.payload.get("demo", ""))
	if demo != "" and not ManagerCareer.is_active(GameState.career):
		ManagerUI.demo_career(demo)
	c = GameState.career
	if back_route == "":
		back_route = ManagerCareer.ROUTES["hub"]
	if not ManagerCareer.is_active(c):
		_build_empty("Nenhuma carreira de técnico em andamento.")
		return
	if needs_club() and not ManagerCareer.employed(c):
		_build_empty("Você está sem clube. Veja as propostas de emprego no perfil.")
		return
	_build_manager()
	var msg: String = str(SceneRouter.payload.get("toast", ""))
	if msg != "":
		(func() -> void: UIToast.show_toast(self, msg, "info", 3.0)).call_deferred()


func needs_club() -> bool:
	return true


func _build_manager() -> void:
	pass


## Reconstrói a tela (depois de uma ação que muda dados).
func rebuild() -> void:
	var had_focus: String = ""
	var fo: Control = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if fo != null and is_ancestor_of(fo):
		had_focus = str(get_path_to(fo))
	for ch: Node in body.get_children():
		body.remove_child(ch)
		ch.queue_free()
	tabs = null
	_build_manager()
	if had_focus != "":
		(func() -> void:
			var n: Node = get_node_or_null(had_focus)
			if n is Control and (n as Control).is_visible_in_tree() and (n as Control).focus_mode != Control.FOCUS_NONE:
				(n as Control).grab_focus()
			else:
				focus_default()).call_deferred()


func _build_empty(text: String) -> void:
	back_route = GameState.MAIN_MENU if not ManagerCareer.is_active(c) else str(ManagerCareer.ROUTES["profile"])
	var v: VBoxContainer = UIKit.vbox(18)
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(v)
	var p := PanelContainer.new()
	p.theme_type_variation = "GlassPanel"
	v.add_child(p)
	p.add_child(UIKit.label(text, "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	var b: Button
	if ManagerCareer.is_active(c):
		b = UIKit.button("Perfil e propostas", "PrimaryButton", "person", Vector2(360, 72))
		b.pressed.connect(func() -> void: SceneRouter.goto(ManagerCareer.ROUTES["profile"]))
	else:
		b = UIKit.button("Nova carreira de técnico", "PrimaryButton", "whistle", Vector2(360, 72))
		b.pressed.connect(func() -> void: SceneRouter.goto(ManagerCareer.ROUTES["setup"]))
	v.add_child(b)
	var bar: HBoxContainer = make_bottom_bar()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -80
	body.add_child(bar)


## Layout padrão: [banner do título | faixa do clube] / conteúdo / barra inferior. Retorna o VBox de conteúdo.
func frame(title: String) -> VBoxContainer:
	title_text = title
	var root: VBoxContainer = UIKit.vbox(10)
	root.name = "Frame"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(root)
	var top: HBoxContainer = UIKit.hbox(12)
	top.name = "Top"
	root.add_child(top)
	top.add_child(UIScreen.make_banner(title, 28))
	top.add_child(UIKit.expand())
	top.add_child(club_strip())
	content = UIKit.vbox(10)
	content.name = "Content"
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(content)
	bottom_bar = make_bottom_bar()
	root.add_child(bottom_bar)
	return content


## Faixa compacta do clube: escudo, nome, data e estado da janela.
func club_strip() -> PanelContainer:
	var strip := PanelContainer.new()
	strip.name = "ClubStrip"
	strip.add_theme_stylebox_override("panel", UITheme.panel(Color(0, 0, 0, 0.55), 2, Color(0, 0, 0, 0), 0, Vector4(12, 4, 16, 4)))
	var h: HBoxContainer = UIKit.hbox(10)
	strip.add_child(h)
	if ManagerCareer.employed(c):
		h.add_child(ManagerUI.crest(ManagerCareer.club_id(c), Vector2(36, 42)))
	var v: VBoxContainer = UIKit.vbox(0)
	h.add_child(v)
	v.add_child(UIKit.label(ManagerCareer.club_name(c), "HeaderLabel"))
	v.add_child(UIKit.label("%s · %s" % [ManagerCareer.manager_name(c), CompetitionRunner.date_label(GameData.world)], "SmallLabel"))
	return strip


## Botão de ação no rodapé.
func add_bottom(text: String, variation: String, icon_name: String, cb: Callable, node_name: String = "") -> Button:
	var b: Button = UIKit.button(text, variation, icon_name, Vector2(0, 72))
	if node_name != "":
		b.name = node_name
	b.pressed.connect(cb)
	bottom_bar.add_child(b)
	return b


## Abre outra tela do técnico (rota da fachada).
static func go(route: String, pl: Dictionary = {}) -> void:
	SceneRouter.goto(str(ManagerCareer.ROUTES[route]), pl)


## Diálogo com o cartão do jogador (radar, personalidade, contrato, temporada) e ações extras.
## actions: [[texto, Callable]]. Retorna o diálogo.
func show_player(pid: String, actions: Array = []) -> UIDialog:
	var d: Dictionary = ManagerCareer.player_detail(c, pid)
	if d.is_empty():
		return null
	var box: HBoxContainer = UIKit.hbox(18)
	var lv: VBoxContainer = UIKit.vbox(8)
	box.add_child(lv)
	var pc: PlayerCard = ManagerUI.player_card(d)
	pc.focus_mode = Control.FOCUS_NONE
	lv.add_child(pc)
	var radar := RadarChart.new()
	radar.custom_minimum_size = Vector2(300, 250)
	radar.set_values(d["radar_labels"], d["radar_values"])
	lv.add_child(radar)
	var rv: VBoxContainer = UIKit.vbox(6)
	rv.custom_minimum_size = Vector2(380, 0)
	box.add_child(rv)
	rv.add_child(ManagerUI.meter("Moral", float(d["morale"]), 100.0, ManagerUI.level_color(float(d["morale"]))))
	rv.add_child(ManagerUI.meter("Condição física", float(d["fitness"]), 100.0, ManagerUI.level_color(float(d["fitness"]))))
	rv.add_child(ManagerUI.meter("Forma", float(d["form"]), 100.0, ManagerUI.level_color(float(d["form"]))))
	var per: Dictionary = d["personality"]
	var pl: Array = []
	for k: String in Personality.TRAITS:
		pl.append("%s %d" % [str(Personality.NAMES.get(k, k)), int(per.get(k, 10))])
	rv.add_child(ManagerUI.para("Personalidade: " + ", ".join(pl)))
	if not (d["labels"] as Array).is_empty():
		rv.add_child(ManagerUI.para("Perfil: " + ", ".join(d["labels"])))
	var s: Dictionary = d["season"]
	rv.add_child(ManagerUI.para("Temporada: %d jogos · %d gols · %d assist. · nota %s" % [int(s["apps"]), int(s["goals"]),
		int(s["assists"]), ("%.1f" % float(s["avg_rating"])).replace(".", ",")]))
	rv.add_child(ManagerUI.para("Contrato até %d · %s/sem · valor %s · potencial %d" % [int(d["contract_until"]),
		ManagerUI.money(d["wage"]), ManagerUI.money(d["value"]), int(d["potential"])]))
	if int(d["injury_weeks"]) > 0:
		rv.add_child(ManagerUI.para("Lesionado: %d semana(s)" % int(d["injury_weeks"])))
	if bool(d["transfer_request"]):
		rv.add_child(ManagerUI.para("Pediu para sair do clube."))
	var texts: Array = []
	for a: Variant in actions:
		texts.append(str((a as Array)[0]))
	texts.append("Fechar")
	var dlg: UIDialog = UIDialog.custom(self, str(d["name"]), box, texts)
	dlg.closed.connect(func(i: int) -> void:
		if i >= 0 and i < actions.size():
			((actions[i] as Array)[1] as Callable).call())
	return dlg


## Mostra o resultado de uma ação da fachada ({ok, reason} ou {status, reason}).
func toast_result(r: Dictionary, ok_text: String = "Feito.") -> bool:
	var ok: bool = bool(r.get("ok", false)) or str(r.get("status", "")) == "concluida"
	var txt: String = ok_text if ok else str(r.get("reason", "Não foi possível."))
	if str(r.get("status", "")) == "contraproposta":
		txt = str(r.get("reason", "Contraproposta"))
	UIToast.show_toast(self, txt, "ok" if ok else ("aviso" if str(r.get("status", "")) == "contraproposta" else "erro"), 3.2)
	return ok
