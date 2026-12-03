extends UIScreen
## Criação da Carreira de Técnico (Etapa 9A, fluxo mínimo): nome, nacionalidade e clube escolhido por prestígio
## (filtros país + prestígio máximo). COMEÇAR gera o world numa thread (CompetitionRunner.create_world), cria a carreira
## (ManagerCareer.start_with_world), salva no 1º slot livre e abre o hub do técnico (ManagerCareer.ROUTES.hub, Etapa 9B);
## sem o hub, volta ao menu com aviso. Payload opcional: {"leagues": [...]} (testes: world reduzido).

const START_YEAR := 2027

var f_name: LineEdit
var nat: String = "BRA"
var country: String = "BRA"
var max_prestige: int = 2
var club: String = ""
var club_row: UISettingRow
var club_info: Label
var start_button: Button
var spinner_panel: PanelContainer
var _clubs: Array = []
var _thread: Thread
var _seed: String = ""
var _creating: bool = false


func _init() -> void:
	ghost_title = "Técnico"


func _build() -> void:
	back_route = GameState.MAIN_MENU
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_seed = "mgr-%d-%d" % [Time.get_unix_time_from_system(), rng.randi()]
	var root: HBoxContainer = UIKit.hbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(root)
	var left: VBoxContainer = UIKit.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.custom_minimum_size = Vector2(380, 0)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(left)
	left.add_child(UIKit.vsep(60))
	var bh: HBoxContainer = UIKit.hbox(0)
	left.add_child(bh)
	bh.add_child(UIScreen.make_banner("Carreira de técnico", 32))
	left.add_child(UIKit.expand())
	var bar: HBoxContainer = make_bottom_bar()
	left.add_child(bar)
	var form := PanelContainer.new()
	form.add_theme_stylebox_override("panel", UITheme.panel(Color(UITheme.NAVY, 0.86), 4, Color(UITheme.BLUE_2, 0.6), 2,
		Vector4(18, 14, 18, 14)))
	form.custom_minimum_size = Vector2(900, 0)
	root.add_child(form)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	form.add_child(scroll)
	var v: VBoxContainer = UIKit.vbox(8)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	v.add_child(UIKit.label("Nome do técnico", "SmallLabel"))
	f_name = LineEdit.new()
	f_name.name = "Field_Nome"
	f_name.text = "Carlos Moura"
	f_name.max_length = 28
	f_name.custom_minimum_size = Vector2(0, 60)
	f_name.add_theme_font_size_override("font_size", 26)
	v.add_child(f_name)
	var all_c: Array = []
	var club_c: Array = []
	var with_clubs: Dictionary = {}
	for t: Dictionary in GameData.all_teams():
		if str(t.get("league_id", "")) != "":
			with_clubs[str(t.get("country_id", ""))] = true
	for cc: Dictionary in GameData.countries():
		all_c.append([str(cc["id"]), str(cc["name"])])
		if with_clubs.has(str(cc["id"])):
			club_c.append([str(cc["id"]), str(cc["name"])])
	var by_name := func(a: Array, b: Array) -> bool: return str(a[1]) < str(b[1])
	all_c.sort_custom(by_name)
	club_c.sort_custom(by_name)
	v.add_child(UISettingRow.selector("Nacionalidade", all_c, nat, func(x: Variant) -> void: nat = str(x)))
	v.add_child(UISettingRow.selector("País do clube", club_c, country, func(x: Variant) -> void:
		country = str(x)
		_refresh_clubs()))
	v.add_child(UISettingRow.selector("Prestígio máximo", [[1, "★"], [2, "★★"], [3, "★★★"], [4, "★★★★"], [5, "★★★★★"]],
		max_prestige, func(x: Variant) -> void:
			max_prestige = int(x)
			_refresh_clubs()))
	club_row = UISettingRow.selector("Clube", [], "", func(x: Variant) -> void:
		club = str(x)
		_refresh_info())
	club_row.name = "Club"
	v.add_child(club_row)
	club_info = UIKit.label("", "SmallLabel")
	club_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	club_info.custom_minimum_size = Vector2(0, 80)
	v.add_child(club_info)
	start_button = UIKit.button("Começar carreira", "PrimaryButton", "play", Vector2(0, 76))
	start_button.name = "StartButton"
	start_button.pressed.connect(_start)
	v.add_child(start_button)
	bar.add_child(UIKit.hsep(4))
	_refresh_clubs()


func preferred_focus() -> Control:
	return start_button


func _refresh_clubs() -> void:
	_clubs = ManagerCareer.clubs_for_setup(country, max_prestige)
	var items: Array = []
	for d: Dictionary in _clubs:
		items.append([str(d["id"]), "%s (%s)" % [d["name"], "★".repeat(int(d["prestige"]))]])
	if items.is_empty():
		items.append(["", "Nenhum clube com esse prestígio"])
	var keep: bool = false
	for it: Array in items:
		if str(it[0]) == club:
			keep = true
	if not keep:
		club = str(items[0][0])
	club_row.set_items(items, club)
	_refresh_info()


func _refresh_info() -> void:
	for d: Dictionary in _clubs:
		if str(d["id"]) == club:
			club_info.text = UIKit.tr_ui("%s · força %d · prestígio %d/5 · orçamento %s\nClubes de prestígio alto exigem resultados imediatos; os pequenos dão mais tempo ao técnico.") % [
				str(d["league"]), int(d["rating"]), int(d["prestige"]), Ratings.format_money(int(d["budget"]))]
			start_button.disabled = false
			return
	club_info.text = UIKit.tr_ui("Aumente o prestígio máximo ou escolha outro país.")
	start_button.disabled = true


func spec() -> Dictionary:
	return {"name": f_name.text.strip_edges(), "nationality": nat, "age": 40, "club_id": club, "seed": _seed, "start_year": START_YEAR}


func _start() -> void:
	if _creating or club == "":
		return
	if f_name.text.strip_edges() == "":
		UIToast.show_toast(self, "Digite o nome do técnico.", "aviso")
		return
	_creating = true
	start_button.disabled = true
	spinner_panel = PanelContainer.new()
	spinner_panel.theme_type_variation = "GlassPanel"
	spinner_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var sv: VBoxContainer = UIKit.vbox(10)
	spinner_panel.add_child(sv)
	var sp := UISpinner.new()
	sp.custom_minimum_size = Vector2(64, 64)
	sp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sv.add_child(sp)
	sv.add_child(UIKit.label("Gerando o mundo do futebol...", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER))
	add_child(spinner_panel)
	var wopts: Dictionary = {"start_week": ManagerCareer.START_WEEK}
	if SceneRouter.payload.has("leagues"):
		wopts["leagues"] = SceneRouter.payload["leagues"]
	_thread = Thread.new()
	if _thread.start(func() -> Dictionary: return CompetitionRunner.create_world(_seed, START_YEAR, wopts)) != OK:
		_thread = null
		_finish(CompetitionRunner.create_world(_seed, START_YEAR, wopts))


func _process(_delta: float) -> void:
	if _thread != null and not _thread.is_alive():
		var w: Dictionary = _thread.wait_to_finish()
		_thread = null
		_finish(w)


func _finish(w: Dictionary) -> void:
	var c: Dictionary = ManagerCareer.start_with_world(spec(), w)
	var slot: int = SaveSystem.first_free_slot()
	if slot > 0:
		ManagerCareer.save(slot)
	var hub: String = str(ManagerCareer.ROUTES["hub"])
	if SceneRouter.scene_exists(hub):
		SceneRouter.goto(hub, {"career": c.get("summary", "")})
	else:
		UIToast.show_toast(self, "Carreira criada e salva. As telas do técnico chegam na próxima etapa.", "info")
		SceneRouter.goto(GameState.MAIN_MENU)


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	super()
