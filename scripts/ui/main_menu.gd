extends UIScreen
## Menu principal definitivo (tela_2): três jogadores 3D (modelos do dono) no centro sobre o fundo azul/roxo,
## cartões grandes à direita (CARREIRA DE JOGADOR, CARREIRA DE TREINADOR, PARTIDA RÁPIDA), à esquerda o cartão
## "Momentos" (último resultado) e atalhos, ícones de troféus/configurações no topo e barra de abas embaixo.
## Controle: ↑↓←→ navegam (foco visível), A confirma, B pergunta se quer sair, LB/RB percorrem a barra inferior.
## Payload opcional: {"toast": "texto"} mostra um aviso ao abrir (usado por telas que ainda não existem).

const ROUTES: Dictionary = {
	"career_player": "res://scenes/career/player/career_slots.tscn",
	"career_player_select": "res://scenes/menus/player_select.tscn",
	"career_player_next": "res://scenes/career/player/player_creation.tscn",
	"career_manager": "res://scenes/menus/manager_setup.tscn",
	"quick_match": "res://scenes/menus/quick_match.tscn",
	"training": "res://scenes/training/training_menu.tscn",
	"settings": "res://scenes/menus/settings_menu.tscn",
	"achievements": "res://scenes/menus/achievements.tscn",
}
## Uniforme dos jogadores da vitrine (genérico).
const KIT: Dictionary = {"primary": "#6fb4ea", "secondary": "#ffffff", "accent": "#ffffff", "pattern": "liso",
	"number": "", "name": "", "is_goalkeeper": false, "captain": false, "shorts": "#ffffff", "socks": "#6fb4ea", "collar": "redondo"}
const KIT_GK: Dictionary = {"primary": "#1f9aa0", "secondary": "#0d5e63", "accent": "#0d5e63", "pattern": "liso",
	"number": "", "name": "", "is_goalkeeper": true, "captain": false, "shorts": "#12686d", "socks": "#1f9aa0", "collar": "v"}

var stage: MenuStage3D
var cards: Array[UIMenuCard] = []
var bottom: UITabs
var moments: PanelContainer


func _init() -> void:
	bg_style = "menu"


func _build_backdrop() -> void:
	stage = MenuStage3D.new()
	stage.name = "Stage"
	add_child(stage)
	stage.setup({"scenery": "", "floor": false})
	stage.add_player(2, KIT_GK, Vector3(-0.72, 0, -0.45), 0.2, "vitrine_bracos_cruzados")
	stage.add_player(4, KIT, Vector3(0.72, 0, -0.45), -0.2, "vitrine_maos_cintura")
	stage.add_player(1, KIT, Vector3(0.0, 0, 0.25), 0.0, "vitrine_bracos_tras")
	stage.aim_camera(Vector3(0, 1.3, 3.9), Vector3(0, 1.12, 0), 36.0, false)


func _build() -> void:
	GameState.mode = "none"
	var root: HBoxContainer = UIKit.hbox(0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(root)
	# ---- coluna esquerda ----
	var left: VBoxContainer = UIKit.vbox(16)
	left.custom_minimum_size = Vector2(340, 0)
	root.add_child(left)
	var icons_l: HBoxContainer = UIKit.hbox(14)
	left.add_child(icons_l)
	for it: Array in [["trophy", "achievements"], ["chart", "stats"], ["info", "about"]]:
		var b: Button = UIKit.icon_button(str(it[0]), 64, "GhostButton")
		b.name = "Top_" + str(it[1])
		b.pressed.connect(_on_action.bind(str(it[1])))
		icons_l.add_child(b)
	moments = _build_moments()
	left.add_child(moments)
	var tiles: HBoxContainer = UIKit.hbox(14)
	left.add_child(tiles)
	for it2: Array in [["Treino", "whistle", "training", UITheme.GOLD.darkened(0.35)], ["Desafios", "star", "challenges",
			UITheme.LILAC_DARK]]:
		var c: UIMenuCard = UIMenuCard.create(str(it2[0]), str(it2[1]), it2[3])
		c.name = "Tile_" + str(it2[2])
		c.custom_minimum_size = Vector2(163, 176)
		c.banner_color = Color(0, 0, 0, 0.35)
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.pressed.connect(_on_action.bind(str(it2[2])))
		tiles.add_child(c)
	# ---- centro (jogadores 3D) + barra inferior ----
	var center: VBoxContainer = UIKit.vbox(0)
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	center.add_child(UIKit.expand())
	var bh: HBoxContainer = UIKit.hbox(0)
	bh.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(bh)
	bottom = UITabs.new()
	bottom.name = "BottomTabs"
	bottom.custom_minimum_size = Vector2(440, 84)
	bottom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(UIKit.hsep(12))
	bh.add_child(bottom)
	bh.add_child(UIKit.hsep(12))
	bottom.setup(["Início", "Treino", "Partida", "Opções"], "bottom", ["home", "whistle", "ball", "gear"])
	for i: int in bottom.buttons.size():
		bottom.buttons[i].custom_minimum_size = Vector2(100, 84)
		bottom.buttons[i].pressed.connect(_on_bottom.bind(i))
	# ---- coluna direita ----
	var right: VBoxContainer = UIKit.vbox(14)
	right.custom_minimum_size = Vector2(350, 0)
	root.add_child(right)
	var icons_r: HBoxContainer = UIKit.hbox(14)
	icons_r.alignment = BoxContainer.ALIGNMENT_END
	right.add_child(icons_r)
	for it3: Array in [["gear", "settings"], ["close", "quit"]]:
		var b2: Button = UIKit.icon_button(str(it3[0]), 64, "GhostButton")
		b2.name = "Top_" + str(it3[1])
		b2.pressed.connect(_on_action.bind(str(it3[1])))
		icons_r.add_child(b2)
	for it4: Array in [["Carreira de jogador", "person", UITheme.RED.darkened(0.15), "Do campinho ao estrelato", "career_player", ""],
			["Carreira de treinador", "whistle", UITheme.PURPLE.lightened(0.15), "Monte seu time e vença tudo", "career_manager", "Novo"],
			["Partida rápida", "handshake", UITheme.BLUE, "Amistoso: escolha times e jogue", "quick_match", ""]]:
		var mc: UIMenuCard = UIMenuCard.create(str(it4[0]), str(it4[1]), it4[2], str(it4[3]), str(it4[5]))
		mc.name = "Card_" + str(it4[4])
		mc.custom_minimum_size = Vector2(350, 184)
		if it4[4] == "quick_match":
			mc.banner_color = Color(1, 1, 1, 0.16)
		mc.pressed.connect(_on_action.bind(str(it4[4])))
		right.add_child(mc)
		cards.append(mc)
	right.add_child(UIKit.expand())
	left.add_child(UIKit.expand())
	_wire_focus()
	var msg: String = str(SceneRouter.payload.get("toast", ""))
	if msg != "":
		UIToast.show_toast(self, msg, "info")


## Cartão "Momentos": último resultado (ou convite para jogar), estilo gramado.
func _build_moments() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "Moments"
	var sb: StyleBoxFlat = UITheme.panel(Color("#1d5a2c"), 4, Color(UITheme.GOLD, 0.7), 2, Vector4(14, 10, 14, 10))
	sb.bg_color = Color("#20622f")
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(340, 300)
	var v: VBoxContainer = UIKit.vbox(6)
	p.add_child(v)
	var t: Label = UIKit.label("Momentos", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	t.text = t.text.to_upper()
	t.add_theme_color_override("font_color", UITheme.GOLD)
	t.add_theme_font_override("font", UITheme.font_title())
	v.add_child(t)
	var r: Dictionary = GameState.last_match_result
	var pm: Dictionary = GameState.pending_match
	if r.is_empty() or pm.is_empty():
		var l: Label = UIKit.label("Nenhuma partida ainda.\nJogue uma Partida Rápida!", "", HORIZONTAL_ALIGNMENT_CENTER)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_vertical = Control.SIZE_EXPAND_FILL
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v.add_child(l)
	else:
		var row: HBoxContainer = UIKit.hbox(10)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		v.add_child(row)
		var hc := TeamCrest.new()
		hc.set_team(str(pm.get("home_team_id", "")))
		row.add_child(hc)
		var mid: VBoxContainer = UIKit.vbox(2)
		mid.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(mid)
		var score: Label = UIKit.label("%d - %d" % [int(r.get("home_goals", 0)), int(r.get("away_goals", 0))], "TitleLabel",
			HORIZONTAL_ALIGNMENT_CENTER)
		mid.add_child(score)
		var ft := PanelContainer.new()
		ft.add_theme_stylebox_override("panel", UITheme.panel(Color(0, 0, 0, 0.75), 2, Color(0, 0, 0, 0), 0, Vector4(14, 2, 14, 2)))
		ft.add_child(UIKit.label("FIM" if not bool(r.get("abandoned", false)) else "ABANDONADA", "HeaderLabel",
			HORIZONTAL_ALIGNMENT_CENTER))
		mid.add_child(ft)
		var ac := TeamCrest.new()
		ac.set_team(str(pm.get("away_team_id", "")))
		row.add_child(ac)
		var names: Label = UIKit.label("%s  x  %s" % [str(GameData.get_team(str(pm.get("home_team_id", ""))).get("short", "")),
			str(GameData.get_team(str(pm.get("away_team_id", ""))).get("short", ""))], "SmallLabel", HORIZONTAL_ALIGNMENT_CENTER)
		v.add_child(names)
	var cmp: Label = UIKit.label(str(pm.get("competition_name", "Amistoso")) if not pm.is_empty() else "", "SmallLabel",
		HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(cmp)
	return p


## Vizinhos de foco explícitos entre as colunas (o automático do Godot erra com o palco 3D no meio).
func _wire_focus() -> void:
	var left_tiles: Array[Node] = find_children("Tile_*", "", true, false)
	for c: UIMenuCard in cards:
		if not left_tiles.is_empty():
			c.focus_neighbor_left = c.get_path_to(left_tiles[0])
	for t: Node in left_tiles:
		(t as Control).focus_neighbor_right = (t as Control).get_path_to(cards[0]) if t == left_tiles[-1] else NodePath("")
	if not bottom.buttons.is_empty():
		cards[-1].focus_neighbor_bottom = cards[-1].get_path_to(bottom.buttons[-1])
		bottom.buttons[-1].focus_neighbor_right = bottom.buttons[-1].get_path_to(cards[-1])
		bottom.buttons[0].focus_neighbor_left = bottom.buttons[0].get_path_to(left_tiles[-1] if not left_tiles.is_empty() else cards[0])
		for b: Button in bottom.buttons:
			b.focus_neighbor_top = b.get_path_to(cards[-1])


func preferred_focus() -> Control:
	return cards[0] if not cards.is_empty() else null


func _unhandled_input(event: InputEvent) -> void:
	# LB/RB percorrem a barra inferior (só foco; A abre)
	var st: int = UIKit.tab_step(event)
	if st != 0 and UIDialog.open_count() == 0:
		get_viewport().set_input_as_handled()
		var i: int = posmod(bottom.current + st, bottom.buttons.size())
		bottom.select(i, false)
		bottom.buttons[i].grab_focus()
		return
	super(event)


func _on_bottom(i: int) -> void:
	bottom.select(0, false)
	match i:
		1: _on_action("training")
		2: _on_action("quick_match")
		3: _on_action("settings")


func _on_action(id: String) -> void:
	match id:
		"quit":
			on_back()
			return
		"about":
			UIDialog.message(self, "Rumo ao Estrelato", "Jogo de futebol 3D. Versão %s.\nArte e modelos próprios ou livres." \
				% str(ProjectSettings.get_setting("application/config/version", "0.1")), ["OK"], "info")
			return
		"stats", "challenges", "achievements":
			if not SceneRouter.scene_exists(str(ROUTES.get(id, ""))):
				UIToast.show_toast(self, "Em breve: chega numa próxima etapa.", "info")
				return
		"career_player":
			# Carreira de Jogador (Agente 8): carreiras salvas → nova carreira (Escolha seu jogador → criação)
			GameState.mode = "career_player"
			if SceneRouter.scene_exists(ROUTES["career_player"]):
				SceneRouter.goto(ROUTES["career_player"])
			else:
				SceneRouter.goto(ROUTES["career_player_select"], {"next": ROUTES["career_player_next"], "back": GameState.MAIN_MENU})
			return
		"quick_match":
			if not SceneRouter.scene_exists(ROUTES["quick_match"]):
				_start_fallback_quick_match()
				return
	var path: String = str(ROUTES.get(id, ""))
	if SceneRouter.scene_exists(path):
		if id in ["career_manager", "quick_match", "training"]:
			GameState.mode = id
		SceneRouter.goto(path)
	else:
		UIToast.show_toast(self, "Em desenvolvimento", "info")


## B / Esc no menu principal: confirmar saída.
func on_back() -> void:
	var d: UIDialog = UIDialog.confirm(self, "Sair do jogo", "Deseja mesmo sair?", "Sair", "Cancelar")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			SceneRouter.quit_game())


## Sem a tela de Partida Rápida: joga com os dois primeiros times.
func _start_fallback_quick_match() -> void:
	var teams: Array[Dictionary] = GameData.all_teams()
	if teams.size() < 2:
		UIToast.show_toast(self, "Em desenvolvimento", "info")
		return
	GameState.mode = "quick_match"
	GameState.return_scene = GameState.MAIN_MENU
	GameState.pending_match = GameState.build_match_config(str(teams[0]["id"]), str(teams[1]["id"]))
	SceneRouter.goto(GameState.MATCH_SCENE)
