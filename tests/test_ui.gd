extends RefCounted
## Testes da UI (Agente 7): telas abrem/fecham sem erro, navegação por controle alcança todos os botões,
## Configurações aplicam e persistem, HUD de toque gera as ações certas no InputHub, escolha de jogador grava
## appearance.model_id, Partida Rápida monta o MatchConfig e componentes (tabela, calendário, prancheta).

const SCREENS: Array[String] = [
	"res://scenes/menus/main_menu.tscn", "res://scenes/menus/settings_menu.tscn", "res://scenes/menus/quick_match.tscn",
	"res://scenes/menus/player_select.tscn", "res://scenes/menus/match_result.tscn", "res://scenes/menus/hud_editor.tscn",
	"res://scenes/dev/ui_showcase.tscn",
]

var fails: Array[String] = []
var host: Node


func _check(cond: bool, msg: String) -> void:
	if not cond:
		fails.append(msg)


func _frames(n: int) -> void:
	for i: int in n:
		await host.get_tree().process_frame


func run(p_host: Node) -> Array[String]:
	host = p_host
	SceneRouter.navigation_blocked = true
	var old_scheme: String = InputHub.active_scheme
	await _test_screens()
	await _test_settings_persist()
	await _test_touch_hud()
	await _test_player_select()
	await _test_quick_match()
	await _test_components()
	InputHub.release_all_virtual()
	InputHub.gameplay_enabled = true
	InputHub.active_scheme = old_scheme
	for c: Node in host.get_tree().root.get_children():
		if c.name in ["UIDialogLayer", "UIToastLayer"]:
			for d: Node in c.get_children():
				d.queue_free()
	return fails


# ------------------------------------------------------------------------------------- telas + foco

func _test_screens() -> void:
	for path: String in SCREENS:
		var ps: PackedScene = load(path) as PackedScene
		_check(ps != null, "cena não carrega: " + path)
		if ps == null:
			continue
		var s: Control = ps.instantiate() as Control
		host.add_child(s)
		await _frames(4)
		_check(is_instance_valid(s) and s.get_child_count() > 0, "tela vazia: " + path)
		await _check_focus_reach(s, path)
		if s.has_method("on_back"):
			pass   # voltar navega (bloqueado no teste); fechar = liberar a cena
		s.queue_free()
		await _frames(2)
		_close_dialogs()


func _close_dialogs() -> void:
	var layer: Node = host.get_tree().root.get_node_or_null("UIDialogLayer")
	if layer:
		for d: Node in layer.get_children():
			if d is UIDialog:
				(d as UIDialog).close(-1)


## A partir do foco inicial, andando com ↑↓←→ (vizinhos de foco do Godot) e Tab, todo botão visível tem de ser
## alcançável — garantia de que a tela é 100% navegável no controle.
func _check_focus_reach(screen: Control, path: String) -> void:
	var all: Array[Control] = []
	for c: Control in UIKit.focusables(screen):
		if c.is_visible_in_tree():
			all.append(c)
	if all.is_empty():
		_check(path.ends_with("hud_editor.tscn") == false, "sem elementos focáveis: " + path)
		return
	var start: Control = all[0]
	if screen.has_method("preferred_focus"):
		var pf: Variant = screen.call("preferred_focus")
		if pf is Control and (pf as Control).is_visible_in_tree():
			start = pf
	start.grab_focus()
	await _frames(1)
	var seen: Dictionary = {start: true}
	var queue: Array[Control] = [start]
	while not queue.is_empty():
		var c: Control = queue.pop_front()
		var nexts: Array = [c.find_next_valid_focus(), c.find_prev_valid_focus()]
		for side: int in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			nexts.append(c.find_valid_focus_neighbor(side))
		for n: Variant in nexts:
			if n is Control and not seen.has(n) and screen.is_ancestor_of(n):
				seen[n] = true
				queue.append(n)
	var missing: Array[String] = []
	for c: Control in all:
		if not seen.has(c):
			missing.append(str(c.name))
	_check(missing.is_empty(), "foco não alcança %s em %s" % [missing, path])


# ------------------------------------------------------------------------------------- Configurações

func _test_settings_persist() -> void:
	var old_path: String = Settings.config_path
	var snap: Dictionary = {"match": Settings.match_settings.duplicate(true), "controls": Settings.controls.duplicate(true),
		"camera": Settings.camera.duplicate(true), "graphics": Settings.graphics.duplicate(true)}
	Settings.config_path = "user://test_ui_settings.cfg"
	var panel := SettingsPanel.new()
	host.add_child(panel)
	await _frames(2)
	panel.show_tab(0)
	var row: UISettingRow = panel.rows.get("match/difficulty")
	_check(row != null, "linha match/difficulty ausente")
	var keys: Dictionary = panel.all_keys()
	for need: String in ["camera/mode", "camera/fov", "graphics/preset", "controls/hud_opacity", "controls/touch_layout",
			"audio/master", "game/language", "match/half_minutes"]:
		var sec: String = need.get_slice("/", 0)
		var tab: String = {"camera": "camera", "graphics": "graphics", "controls": "controls", "audio": "audio",
			"game": "language", "match": "match"}[sec]
		_check(need in (keys.get(tab, []) as Array), "Configurações sem a opção " + need)
	panel.show_tab(0)
	row = panel.rows.get("match/difficulty")
	if row:
		var before: String = str(Settings.get_value("match", "difficulty", ""))
		row.step(1)
		var after: String = str(Settings.get_value("match", "difficulty", ""))
		_check(after != before, "seletor não aplicou dificuldade")
		_check(panel.save(), "Settings.save falhou")
		Settings.set_value("match", "difficulty", before)
		Settings.load_from_disk()
		_check(str(Settings.get_value("match", "difficulty", "")) == after, "dificuldade não persistiu no disco")
	panel.show_tab(1)
	var op: UISettingRow = panel.rows.get("controls/hud_opacity")
	if op:
		op.step(-1)
		var v: float = float(Settings.get_value("controls", "hud_opacity", 0))
		panel.save()
		Settings.set_value("controls", "hud_opacity", 0.99)
		Settings.load_from_disk()
		_check(is_equal_approx(float(Settings.get_value("controls", "hud_opacity", 0)), v), "opacidade do HUD não persistiu")
	panel.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.config_path))
	Settings.config_path = old_path
	for sec: String in snap:
		for k: Variant in (snap[sec] as Dictionary).keys():
			Settings.set_value(sec, str(k), snap[sec][k])
	await _frames(1)


# ------------------------------------------------------------------------------------- HUD de toque

func _test_touch_hud() -> void:
	InputHub.gameplay_enabled = true
	InputHub.release_all_virtual()
	var t := HUDTouch.new()
	host.add_child(t)            # ocupa a viewport inteira (âncoras FULL_RECT)
	t.side = "left"
	t.hud_scale = 1.0
	await _frames(1)
	var cases: Array = [["attack", "S0", "shoot"], ["attack", "S1", "pass"], ["attack", "S2", "through_pass"],
		["attack", "S3", "lob_pass"], ["attack", "S4", "sprint"], ["defense", "S0", "tackle"], ["defense", "S1", "switch_player"],
		["defense", "S2", "slide_tackle"], ["defense", "S3", "pressure"], ["gk", "S0", "gk_dive"], ["gk", "S2", "gk_rush"]]
	for c: Array in cases:
		t.set_context(str(c[0]))
		var p: Vector2 = t.get_global_transform_with_canvas() * t.slot_center(str(c[1]))
		t.handle_touch(3, p, true)
		await _frames(2)
		_check(InputHub.is_pressed(str(c[2])), "toque em %s/%s não gerou %s" % [c[0], c[1], c[2]])
		t.handle_touch(3, p, false)
		await _frames(3)
		_check(not InputHub.is_pressed(str(c[2])), "%s ficou preso após soltar" % c[2])
	# analógico flutuante
	t.set_context("attack")
	var o: Vector2 = Vector2(260, 500)
	t.handle_touch(1, o, true)
	t.handle_drag(1, o + Vector2(80, 0))
	await _frames(2)
	_check(InputHub.move.x > 0.5, "analógico virtual não moveu para a direita (%s)" % InputHub.move)
	t.handle_drag(1, o + Vector2(0, -80))
	await _frames(2)
	_check(InputHub.move.y > 0.5, "analógico virtual: arrastar para cima deve ser +y (%s)" % InputHub.move)
	t.handle_touch(1, o, false)
	await _frames(2)
	_check(InputHub.move.length() < 0.05, "analógico não zerou ao soltar")
	# drible por gesto: segurar Drible e arrastar para a direita = 1º drible da lista
	var sp: Vector2 = t.slot_center("S5")
	InputHub.set_skill_gesture(InputHub.SKILL_GESTURES[3])
	t.handle_touch(2, sp, true)
	t.handle_drag(2, sp + Vector2(90, 0))
	t.handle_touch(2, sp + Vector2(90, 0), false)
	await _frames(1)
	_check(InputHub.skill_gesture == InputHub.SKILL_GESTURES[0], "gesto de drible não escolheu %s" % InputHub.SKILL_GESTURES[0])
	# pausa
	var paused: Array = [false]
	t.pause_requested.connect(func() -> void: paused[0] = true)
	t.handle_touch(4, t.pause_rect().get_center(), true)
	_check(paused[0], "botão de pausa do HUD de toque não emitiu pause_requested")
	# layout editável: mover slot e serializar
	t.move_slot("S0", Vector2(200, 220))
	var lay: Dictionary = t.layout_dict()
	_check(lay["slots"]["S0"] == [200.0, 220.0], "layout_dict não reflete a posição editada")
	t.reset()
	t.queue_free()
	InputHub.release_all_virtual()
	await _frames(2)


# ------------------------------------------------------------------------------------- escolha de jogador

func _test_player_select() -> void:
	var script: GDScript = load("res://scripts/ui/screens/player_select.gd")
	script.call("save_choice", 3)
	var np: Dictionary = GameState.session.get("new_player", {})
	_check(int((np.get("appearance", {}) as Dictionary).get("model_id", 0)) == 3, "save_choice não gravou model_id=3")
	var s: Control = (load("res://scenes/menus/player_select.tscn") as PackedScene).instantiate()
	host.add_child(s)
	await _frames(3)
	s.call("select", 4, false)
	_check(int(s.get("selected")) == 4, "select(4) não selecionou o 5º modelo")
	s.call("confirm")
	np = GameState.session.get("new_player", {})
	_check(int((np.get("appearance", {}) as Dictionary).get("model_id", 0)) == 5, "confirmar não gravou model_id=5")
	_check((s.get("stage") as MenuStage3D).players.size() == ModelosDono.COUNT, "palco sem os 5 modelos")
	await _frames(2)
	s.queue_free()
	GameState.session.erase("new_player")
	await _frames(2)


# ------------------------------------------------------------------------------------- partida rápida

func _test_quick_match() -> void:
	var s: Control = (load("res://scenes/menus/quick_match.tscn") as PackedScene).instantiate()
	host.add_child(s)
	await _frames(3)
	var cfg: Dictionary = s.call("build_config")
	_check(not cfg.is_empty(), "Partida Rápida: config vazio")
	if not cfg.is_empty():
		_check(cfg["home_team_id"] != cfg["away_team_id"], "Partida Rápida: times iguais")
		for k: String in ["half_minutes", "difficulty", "control_mode", "home_kit", "away_kit", "time_of_day", "stadium"]:
			_check(cfg.has(k), "Partida Rápida: config sem " + k)
	var opts: Dictionary = s.get("opts")
	(opts["duration"] as UISettingRow).set_value(5.0)
	cfg = s.call("build_config")
	_check(is_equal_approx(float(cfg.get("half_minutes", 0)), 5.0), "duração 10 min (5+5) não aplicada")
	s.queue_free()
	GameState.session.erase("quick_match")
	await _frames(2)


# ------------------------------------------------------------------------------------- componentes

func _test_components() -> void:
	var t := SortableTable.new()
	host.add_child(t)
	t.setup([{"key": "name", "title": "Nome"}, {"key": "pts", "title": "Pts", "numeric": true}],
		[{"name": "B", "pts": 3}, {"name": "A", "pts": 9}, {"name": "C", "pts": 6}])
	t.sort_by("pts", false)
	_check(t.column_values("pts") == [9, 6, 3], "tabela não ordenou desc por pts")
	t.sort_by("name", true)
	_check(t.column_values("name") == ["A", "B", "C"], "tabela não ordenou por nome")
	t.queue_free()
	var cal := CalendarMonth.new()
	host.add_child(cal)
	cal.set_month(2027, 6)   # 1º de junho de 2027 = terça
	_check(cal.date_of(2) == "2027-06-01", "calendário: 1º de junho/2027 deveria cair na terça (%s)" % cal.date_of(2))
	_check(CalendarMonth.days_in(2028, 2) == 29, "calendário: fevereiro bissexto")
	cal.queue_free()
	var b := TacticalBoard.new()
	host.add_child(b)
	b.size = Vector2(420, 600)
	b.setup([{"id": "a"}, {"id": "b"}], "4-4-2")
	b.move_token(1, Vector2(0.2, 0.3))
	_check((b.get_positions()["b"] as Vector2).is_equal_approx(Vector2(0.2, 0.3)), "prancheta não moveu a ficha")
	b.queue_free()
	var rc := RadarChart.new().set_values(["A", "B", "C"], [10, 20, 30])
	_check(rc.values.size() == 3, "radar sem valores")
	rc.free()
	await _frames(1)
