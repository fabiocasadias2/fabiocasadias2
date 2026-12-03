extends UIScreen
## Carreiras salvas (entrada da Carreira de Jogador a partir do menu principal): 5 slots (SaveSystem) com resumo
## (jogador, clube, ano, fase, OVR) e data; NOVA CARREIRA abre "Escolha seu jogador" → criação.
## Carregar: PlayerCareer.load_slot (JSON + world binário) → HUB. Apagar pede confirmação.

var slot_buttons: Array[Button] = []
var new_button: Button


func _init() -> void:
	ghost_title = "Carreira"


func _build() -> void:
	back_route = GameState.MAIN_MENU
	var v: VBoxContainer = UIKit.vbox(16)
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 70
	body.add_child(v)
	var top: HBoxContainer = UIKit.hbox(0)
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(top)
	top.add_child(UIScreen.make_banner("Carreira de jogador", 34))
	var row: HBoxContainer = UIKit.hbox(24)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(row)
	var newc: UIMenuCard = UIMenuCard.create("Nova carreira", "person", UITheme.RED.darkened(0.15), "Do campinho ao estrelato")
	newc.name = "NewCareer"
	newc.custom_minimum_size = Vector2(420, 300)
	newc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	newc.pressed.connect(_new_career)
	row.add_child(newc)
	new_button = newc
	var list: VBoxContainer = UIKit.vbox(10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(list)
	for info: Dictionary in SaveSystem.list_slots():
		list.add_child(_slot_row(info))
	var bar: HBoxContainer = make_bottom_bar()
	v.add_child(bar)


func preferred_focus() -> Control:
	return new_button


func _slot_row(info: Dictionary) -> Control:
	var h: HBoxContainer = UIKit.hbox(8)
	var slot: int = int(info["slot"])
	var is_player: bool = bool(info["exists"]) and str(info["mode"]) == "career_player"
	var txt: String = "SLOT %d   ·   %s" % [slot, str(info["summary"]) if bool(info["exists"]) else UIKit.tr_ui("Vazio")]
	if bool(info["exists"]) and not is_player:
		txt += "  (%s)" % ("Carreira de técnico" if str(info["mode"]) == "career_manager" else str(info["mode"]))
	var b: Button = UIKit.button(txt, "DarkButton" if is_player else "GhostButton", "play" if is_player else "", Vector2(0, 76))
	b.name = "Slot%d" % slot
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.disabled = not is_player
	b.pressed.connect(_load.bind(slot))
	h.add_child(b)
	var when := UIKit.label(str(info.get("saved_at_text", "")).replace("T", " ").substr(0, 16), "SmallLabel")
	when.custom_minimum_size = Vector2(170, 0)
	h.add_child(when)
	if bool(info["exists"]):
		var d: Button = UIKit.icon_button("close", 64, "GhostButton")
		d.name = "Delete%d" % slot
		d.pressed.connect(_delete.bind(slot))
		h.add_child(d)
	slot_buttons.append(b)
	return h


func _new_career() -> void:
	var free: int = SaveSystem.first_free_slot()
	if free < 0:
		UIToast.show_toast(self, "Todos os slots estão ocupados: apague um para começar outra carreira.", "aviso", 3.5)
		return
	GameState.mode = "career_player"
	GameState.session["career_slot"] = free
	SceneRouter.goto("res://scenes/menus/player_select.tscn", {"next": PlayerCareer.ROUTES["creation"], "back": PlayerCareer.ROUTES["slots"]})


func _load(slot: int) -> void:
	if PlayerCareer.load_slot(slot):
		SceneRouter.goto(PlayerCareer.ROUTES["hub"], {"toast": "Carreira carregada (slot %d)" % slot})
	else:
		UIToast.show_toast(self, "Não foi possível carregar este save.", "erro")


func _delete(slot: int) -> void:
	var d: UIDialog = UIDialog.confirm(self, "Apagar carreira", "Apagar o slot %d? Não dá para desfazer." % slot, "Apagar", "Cancelar")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			SaveSystem.delete_slot(slot)
			SceneRouter.goto(PlayerCareer.ROUTES["slots"]))
