extends UIScreen
## Criação do jogador (depois de "ESCOLHA SEU JOGADOR"): nome, sobrenome, apelido, nacionalidade (todos os países),
## posição (todas, inclusive GOL), pé, número e ESTILO (arquétipo → traço com efeito real). Nenhuma escolha visual:
## a aparência é só o model_id escolhido antes (ModelosDono 1..5).
## O clube formador sai da nacionalidade (PlayerCareer.local_club_for). COMEÇAR gera o mundo numa thread
## (CompetitionRunner.create_world), cria a carreira (PlayerCareer.start_with_world), salva no slot livre e abre a intro.
## Payload: {"model_id": 1..5} (de player_select); também lê GameState.session.new_player.appearance.model_id.

const START_YEAR := 2027

var model_id: int = 1
var stage: MenuStage3D
var f_first: LineEdit
var f_last: LineEdit
var f_nick: LineEdit
var nat: String = "BRA"
var pos: String = "CA"
var foot: String = "D"
var number: int = 9
var arch: String = "finalizador"
var arch_row: UISettingRow
var arch_text: Label
var club_label: Label
var start_button: Button
var spinner_panel: PanelContainer
var _thread: Thread
var _world: Dictionary = {}
var _seed: String = ""
var _creating: bool = false


func _init() -> void:
	ghost_title = "Jogador"


func _build_backdrop() -> void:
	model_id = ModelosDono.clamp_id(int(SceneRouter.payload.get("model_id",
		GameState.session.get("new_player", {}).get("appearance", {}).get("model_id", 1))))
	bg.visible = false
	stage = MenuStage3D.new()
	stage.name = "Stage"
	add_child(stage)
	stage.setup({"scenery": "ct_treino", "time_of_day": "tarde", "quality": 1})
	stage.add_player(model_id, _kit(), Vector3(0, 0, 0), 0.25, "vitrine_bola")
	stage.aim_camera(Vector3(1.9, 1.2, 4.6), Vector3(1.9, 1.0, 0), 34.0, false)


func _kit() -> Dictionary:
	return {"primary": "#f2f2f4", "secondary": "#d0102c", "accent": "#d0102c", "pattern": "faixa_diagonal", "number": number,
		"name": "", "is_goalkeeper": pos == "GOL", "captain": false, "shorts": "#ededf0", "socks": "#f2f2f4", "collar": "v"}


func _build() -> void:
	back_route = "res://scenes/menus/player_select.tscn"
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_seed = "car-%d-%d" % [Time.get_unix_time_from_system(), rng.randi()]
	var root: HBoxContainer = UIKit.hbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(root)
	var left: VBoxContainer = UIKit.vbox(10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.custom_minimum_size = Vector2(420, 0)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(left)
	left.add_child(UIKit.vsep(60))
	var bh: HBoxContainer = UIKit.hbox(0)
	left.add_child(bh)
	bh.add_child(UIScreen.make_banner("Crie seu jogador", 32))
	left.add_child(UIKit.expand())
	club_label = UIKit.label("", "HeaderLabel")
	club_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	club_label.custom_minimum_size = Vector2(420, 0)
	var cp := PanelContainer.new()
	cp.theme_type_variation = "GlassPanel"
	cp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	cp.add_child(club_label)
	left.add_child(cp)
	var bar: HBoxContainer = make_bottom_bar()
	left.add_child(bar)
	# formulário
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
	var names: HBoxContainer = UIKit.hbox(10)
	v.add_child(names)
	f_first = _line(names, "Nome", "Caio")
	f_last = _line(names, "Sobrenome", "Ferreira")
	f_nick = _line(names, "Apelido (opcional)", "")
	var dice: Button = UIKit.icon_button("reset", 64, "DarkButton")
	dice.name = "RandomName"
	dice.tooltip_text = "Nome aleatório"
	dice.pressed.connect(_random_name)
	names.add_child(dice)
	var countries: Array = []
	for cc: Dictionary in GameData.countries():
		countries.append([str(cc["id"]), str(cc["name"])])
	countries.sort_custom(func(a: Array, b: Array) -> bool: return str(a[1]) < str(b[1]))
	v.add_child(UISettingRow.selector("Nacionalidade", countries, nat, func(x: Variant) -> void:
		nat = str(x)
		_refresh_club()))
	var poss: Array = []
	for p: String in Consts.POSITIONS:
		poss.append([p, "%s (%s)" % [Consts.POSITION_NAMES[p], p]])
	v.add_child(UISettingRow.selector("Posição", poss, pos, func(x: Variant) -> void:
		pos = str(x)
		_refresh_arch()))
	v.add_child(UISettingRow.selector("Pé preferido", [["D", "Direito"], ["E", "Esquerdo"]], foot, func(x: Variant) -> void: foot = str(x)))
	v.add_child(UISettingRow.slider("Número da camisa", 1, 99, 1, float(number), "%d", func(x: Variant) -> void: number = int(x)))
	arch_row = UISettingRow.selector("Estilo de jogo", [], arch, func(x: Variant) -> void:
		arch = str(x)
		_refresh_arch_text())
	arch_row.name = "Archetype"
	v.add_child(arch_row)
	arch_text = UIKit.label("", "SmallLabel")
	arch_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	arch_text.custom_minimum_size = Vector2(0, 54)
	v.add_child(arch_text)
	start_button = UIKit.button("Começar carreira", "PrimaryButton", "play", Vector2(0, 76))
	start_button.name = "StartButton"
	start_button.pressed.connect(_start)
	v.add_child(start_button)
	bar.add_child(UIKit.hsep(4))
	_refresh_arch()
	_refresh_club()


func _line(parent: Container, title: String, value: String) -> LineEdit:
	var b: VBoxContainer = UIKit.vbox(2)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	b.add_child(UIKit.label(title, "SmallLabel"))
	var e := LineEdit.new()
	e.name = "Field_" + title.split(" ")[0]
	e.text = value
	e.max_length = 18
	e.custom_minimum_size = Vector2(0, 60)
	e.add_theme_font_size_override("font_size", 26)
	b.add_child(e)
	return e


func preferred_focus() -> Control:
	return start_button


func _random_name() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var p: Dictionary = SquadGenerator.generate_player(rng, {"position": pos, "overall": 45, "age": 15, "nationality": nat})
	f_first.text = str(p["first_name"])
	f_last.text = str(p["last_name"])
	f_nick.text = ""


func _refresh_arch() -> void:
	var items: Array = []
	for d: Dictionary in PlayerArchetypes.for_position(pos):
		items.append([str(d["id"]), str(d["name"])])
	if not PlayerArchetypes.allowed(arch, pos):
		arch = "goleiro_reflexo" if pos == "GOL" else "equilibrado"
	arch_row.set_items(items, arch)
	_refresh_arch_text()


func _refresh_arch_text() -> void:
	arch_text.text = PlayerArchetypes.effects_text(arch)


func _refresh_club() -> void:
	var club: String = PlayerCareer.local_club_for(nat, _seed)
	var t: Dictionary = GameData.get_team(club)
	var cname: String = str(GameData.get_country(str(t.get("country_id", ""))).get("name", ""))
	club_label.text = UIKit.tr_ui("Clube formador: %s (%s) · início aos 15 anos na base") % [str(t.get("name", "?")), cname]


func spec() -> Dictionary:
	return {"first_name": f_first.text, "last_name": f_last.text, "nickname": f_nick.text, "nationality": nat, "position": pos,
		"foot": foot, "number": number, "archetype": arch, "model_id": model_id, "seed": _seed, "start_year": START_YEAR,
		"club_id": PlayerCareer.local_club_for(nat, _seed)}


func _start() -> void:
	if _creating:
		return
	if f_first.text.strip_edges() == "" and f_nick.text.strip_edges() == "":
		UIToast.show_toast(self, "Digite um nome para o jogador.", "aviso")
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
	var wopts: Dictionary = {"start_week": PlayerCareer.START_WEEK}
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
	var c: Dictionary = PlayerCareer.start_with_world(spec(), w)
	var slot: int = int(GameState.session.get("career_slot", SaveSystem.first_free_slot()))
	if slot > 0:
		PlayerCareer.save(slot)
	GameState.session.erase("new_player")
	SceneRouter.goto(PlayerCareer.ROUTES["intro"], {"career": c.get("summary", "")})


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	super()
