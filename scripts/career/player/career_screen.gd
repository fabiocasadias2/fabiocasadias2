class_name CareerScreen
extends UIScreen
## Base das telas 2D da Carreira de Jogador (Agente 8). Lê a carreira de GameState.career; sem carreira ativa
## mostra um aviso com "voltar" (as cenas abrem sozinhas no smoke test sem quebrar).
## Payload de desenvolvimento/capturas: {"demo": "youth"|"pro"|"veteran"} monta uma carreira de exemplo
## (world reduzido BRA_1+BRA_2) antes de construir a tela.
## Subclasses implementam `_build_career()` (e opcionalmente `allow_retired()`).

var c: Dictionary = {}


func _build() -> void:
	var demo: String = str(SceneRouter.payload.get("demo", ""))
	if demo != "" and not PlayerCareer.is_active(GameState.career):
		demo_career(demo)
	c = GameState.career
	if back_route == "":
		back_route = PlayerCareer.ROUTES["hub"]
	var ok: bool = str(c.get("kind", "")) == "player" and (PlayerCareer.is_active(c) or (allow_retired() and str(c.get("phase", "")) == "retired"))
	if not ok:
		_build_empty()
		return
	_build_career()
	var msg: String = str(SceneRouter.payload.get("toast", ""))
	if msg != "":
		(func() -> void: UIToast.show_toast(self, msg, "info", 3.0)).call_deferred()


func allow_retired() -> bool:
	return false


func _build_career() -> void:
	pass


func _build_empty() -> void:
	back_route = GameState.MAIN_MENU
	var v: VBoxContainer = UIKit.vbox(18)
	v.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(v)
	var p := PanelContainer.new()
	p.theme_type_variation = "GlassPanel"
	v.add_child(p)
	var l: Label = UIKit.label("Nenhuma carreira de jogador em andamento.", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	p.add_child(l)
	var b: Button = UIKit.button("Carreiras salvas", "PrimaryButton", "list", Vector2(360, 72))
	b.pressed.connect(func() -> void: SceneRouter.goto(PlayerCareer.ROUTES["slots"]))
	v.add_child(b)
	var bar: HBoxContainer = make_bottom_bar()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -80
	body.add_child(bar)


## Faixa de topo com o jogador: nome, bandeira, posição, clube, OVR, idade e semana.
func make_player_strip() -> PanelContainer:
	var p: Dictionary = PlayerCareer.player(c)
	var strip := PanelContainer.new()
	strip.add_theme_stylebox_override("panel", UITheme.panel(Color(0, 0, 0, 0.55), 2, Color(0, 0, 0, 0), 0, Vector4(16, 8, 22, 8)))
	var h: HBoxContainer = UIKit.hbox(12)
	strip.add_child(h)
	var ovr := PanelContainer.new()
	ovr.add_theme_stylebox_override("panel", UITheme.panel(UITheme.WHITE, 3, Color(0, 0, 0, 0), 0, Vector4(10, 2, 10, 2)))
	var ol: Label = UIKit.label(str(int(p.get("overall", 0))), "InkLabel", HORIZONTAL_ALIGNMENT_CENTER)
	ol.add_theme_font_override("font", UITheme.font_title())
	ol.add_theme_font_size_override("font_size", 30)
	ovr.add_child(ol)
	h.add_child(ovr)
	var v: VBoxContainer = UIKit.vbox(2)
	h.add_child(v)
	var nm: Label = UIKit.label(str(p.get("display_name", "")), "HeaderLabel")
	v.add_child(nm)
	var meta: HBoxContainer = UIKit.hbox(8)
	v.add_child(meta)
	meta.add_child(FlagChip.new().set_country(str(p.get("nationality", ""))))
	meta.add_child(chip(str(p.get("position", "")), UITheme.BLUE_2))
	meta.add_child(UIKit.label("%d anos" % int(p.get("age", 0)), "SmallLabel"))
	if GameData.has_world():
		var cr := TeamCrest.new()
		cr.custom_minimum_size = Vector2(40, 46)
		cr.set_team(str(c.get("club_id", "")))
		h.add_child(cr)
		var cv: VBoxContainer = UIKit.vbox(0)
		h.add_child(cv)
		cv.add_child(UIKit.label(CompetitionRunner.team_name(str(c.get("club_id", ""))), "HeaderLabel"))
		cv.add_child(UIKit.label(CompetitionRunner.date_label(GameData.world), "SmallLabel"))
	return strip


static func chip(t: String, col: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.panel(col, 2, Color(0, 0, 0, 0), 0, Vector4(8, 0, 8, 0)))
	var l: Label = UIKit.label(t, "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_color_override("font_color", UITheme.WHITE)
	p.add_child(l)
	return p


## Uniforme do jogador no clube atual (palco 3D / cinemáticas).
static func user_kit(career: Dictionary, team_id: String = "") -> Dictionary:
	var p: Dictionary = PlayerCareer.player(career)
	var tid: String = team_id if team_id != "" else str(career.get("club_id", ""))
	var team: Dictionary = GameData.get_team(tid)
	if team.is_empty():
		team = {"colors": {"primary": "#c8102e", "secondary": "#ffffff", "accent": "#111111"}}
	return AvatarCatalog.kit_from_team(team, int(p.get("number", 10)), str(p.get("display_name", "")).to_upper(),
		str(p.get("position", "")) == "GOL")


static func user_model(career: Dictionary) -> int:
	return ModelosDono.clamp_id(int(PlayerCareer.player(career).get("appearance", {}).get("model_id",
		career.get("creation", {}).get("model_id", 1))))


## Título de seção com o estilo das referências (faixa inclinada).
static func section_title(text: String) -> Label:
	var l: Label = UIKit.label(UIKit.tr_ui(text).to_upper(), "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_font_override("font", UITheme.font_title())
	l.add_theme_font_size_override("font_size", 30)
	return l


## Carreira de exemplo (capturas / desenvolvimento). Não salva nada.
static func demo_career(stage: String = "pro") -> Dictionary:
	var spec: Dictionary = {"first_name": "Caio", "last_name": "Ferreira", "nickname": "Caio Ferreira", "nationality": "BRA",
		"position": "PD", "foot": "E", "number": 11, "archetype": "velocista", "model_id": 3, "seed": "demo-carreira", "start_year": 2027}
	var car: Dictionary = PlayerCareer.create(spec, {"autosave": false}, {"leagues": ["BRA_1", "BRA_2"]})
	var w: Dictionary = GameData.world
	var p: Dictionary = PlayerCareer.player(car)
	if stage == "youth":
		for i: int in 6:
			PlayerCareer.auto_week(car)
		car["flags"]["intro_seen"] = true
		return car
	p["age"] = 17
	p["birth_year"] = CompetitionRunner.current_year(w) - 17
	for a: Variant in p["attributes"]:
		p["attributes"][a] = int(p["attributes"][a]) + 18
	Progression.refresh_derived(p)
	var offers: Array = CareerMarket.check_pro_offers(car, w, p, true)
	if not offers.is_empty():
		CareerMarket.accept(car, w, str((offers[0] as Dictionary)["id"]))
	car["flags"]["presentation"] = ""
	car["trust"] = 62.0
	var n: int = 16 if stage != "veteran" else 30
	for i2: int in n:
		PlayerCareer.auto_week(car)
	p["xp"] = 1450
	car["week"]["trained"] = false
	if stage == "veteran":
		p["age"] = 33
	CareerMarket.weekly_offers(car, w, p)
	if CareerMarket.open_offers(car).size() < 2:
		var rng: RandomNumberGenerator = RngUtil.make("demo-offers")
		var cand: Array = CareerMarket._candidate_clubs(w, p, [str(car["club_id"])], 50.0, 99.0, rng, "BRA")
		for i3: int in mini(2, cand.size()):
			CareerMarket._add(car, CareerMarket._make_offer(car, w, "transferencia" if i3 == 0 else "emprestimo", str(cand[i3]), p, rng))
		CareerMarket._add(car, CareerMarket._make_offer(car, w, "renovacao", str(car["club_id"]), p, rng))
	CareerCoach.add_message(car, "bench", {"name": PlayerCareer.player_name(car)})
	car["flags"]["intro_seen"] = true
	car["flags"]["trophy"] = {}
	return car
