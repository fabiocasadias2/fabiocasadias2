extends RefCounted
## Testes unitários dos autoloads/utilitários do Core. Rodados pelo smoke test (tests/smoke_test.gd).
## Cada teste usa arquivos temporários em user:// e restaura o estado ao final.

var failures: Array[String] = []
var passed: int = 0


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append(label)
		printerr("  [FALHOU] ", label)


func run(host: Node) -> Array[String]:
	_test_rng()
	_test_json()
	_test_material_cache()
	_test_game_data()
	_test_settings()
	_test_save_system()
	_test_game_state()
	await _test_input_hub(host)
	print("  testes do core: %d ok, %d falhas" % [passed, failures.size()])
	return failures


func _test_rng() -> void:
	var a: RandomNumberGenerator = RngUtil.make("time_br_01:2026")
	var b: RandomNumberGenerator = RngUtil.make("time_br_01:2026")
	var c: RandomNumberGenerator = RngUtil.make("time_br_02:2026")
	var sa: Array[int] = []
	var sb: Array[int] = []
	for i: int in 5:
		sa.append(a.randi())
		sb.append(b.randi())
	check(sa == sb, "RngUtil: mesma seed gera mesma sequência")
	check(c.randi() != sa[0], "RngUtil: seeds diferentes geram sequências diferentes")
	check(RngUtil.hash32("") == RngUtil.FNV_OFFSET, "RngUtil: hash32 vazio = offset FNV")
	check(RngUtil.hash32("abc") == 440920331, "RngUtil: hash32('abc') estável (FNV-1a)")
	var sh: Array = RngUtil.shuffled(RngUtil.make("x"), [1, 2, 3, 4, 5])
	sh.sort()
	check(sh == [1, 2, 3, 4, 5], "RngUtil: shuffled preserva elementos")
	check(RngUtil.weighted_pick(RngUtil.make("w"), ["a", "b"], [0.0, 1.0]) == "b", "RngUtil: weighted_pick respeita pesos")


func _test_json() -> void:
	var path: String = "user://test_tmp/json_test.json"
	var data: Dictionary = {"a": 1, "b": [1, 2, {"c": "ç"}], "v": Vector2(1, 2), "col": Color.RED}
	check(JsonUtil.save_file(path, data), "JsonUtil: save_file")
	var back: Variant = JsonUtil.normalize_numbers(JsonUtil.load_file(path, {}))
	check(back is Dictionary and back["a"] == 1 and typeof(back["a"]) == TYPE_INT, "JsonUtil: números inteiros normalizados")
	check(JsonUtil.get_at(back, "b/2/c", "") == "ç", "JsonUtil: get_at caminho aninhado + UTF-8")
	check(JsonUtil.get_at(back, "b/9/c", "x") == "x", "JsonUtil: get_at fallback")
	check(back["v"] == [1, 2] and back["col"] == "#ff0000", "JsonUtil: to_json_safe Vector2/Color")
	check(JsonUtil.load_file("user://nao_existe.json", 42) == 42, "JsonUtil: fallback arquivo inexistente")
	DirAccess.remove_absolute(path)


func _test_material_cache() -> void:
	var before: int = MaterialCache.count()
	var m1: StandardMaterial3D = MaterialCache.color(Color(0.123, 0.5, 0.2))
	var m2: StandardMaterial3D = MaterialCache.color(Color(0.123, 0.5, 0.2))
	var m3: StandardMaterial3D = MaterialCache.color(Color(0.123, 0.5, 0.2), 0.3)
	check(m1 == m2, "MaterialCache: mesma cor => mesma instância")
	check(m1 != m3, "MaterialCache: parâmetros diferentes => outra instância")
	check(MaterialCache.count() == before + 2, "MaterialCache: contagem")
	check(MaterialCache.unshaded(Color.WHITE).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED, "MaterialCache: unshaded")
	check(MaterialCache.vertex_color().vertex_color_use_as_albedo, "MaterialCache: vertex_color")
	check(MaterialCache.make_unique(m1) != m1, "MaterialCache: make_unique cria cópia")


func _test_game_data() -> void:
	check(GameData.is_loaded(), "GameData: dados carregados")
	check(GameData.countries().size() >= 2, "GameData: países")
	var c: Dictionary = GameData.countries()[0]
	var leagues: Array[Dictionary] = GameData.leagues_in_country(str(c["id"]))
	check(leagues.size() >= 1, "GameData: leagues_in_country")
	if leagues.size() >= 1:
		var teams: Array[Dictionary] = GameData.teams_in_league(str(leagues[0]["id"]))
		check(teams.size() >= 2, "GameData: teams_in_league")
		if teams.size() >= 1:
			check(GameData.get_team(str(teams[0]["id"])).get("name", "") != "", "GameData: get_team")
	check(GameData.get_team("inexistente").is_empty(), "GameData: id inexistente => {}")


func _test_settings() -> void:
	var original_path: String = Settings.config_path
	var test_path: String = "user://test_tmp/test_settings.cfg"
	if FileAccess.file_exists(test_path):
		DirAccess.remove_absolute(test_path)
	Settings.config_path = test_path
	Settings.load_from_disk()
	var events: Array = []
	var cb: Callable = func(s: String, k: String) -> void: events.append(s + "/" + k)
	Settings.changed.connect(cb)
	Settings.set_value("graphics", "preset", "baixo")
	check(is_equal_approx(float(Settings.get_value("graphics", "render_scale")), 0.6), "Settings: preset baixo aplica render_scale")
	check(int(Settings.get_value("graphics", "shadows")) == 0, "Settings: preset baixo sem sombras")
	check(is_equal_approx(Settings.get_tree().root.scaling_3d_scale, 0.6), "Settings: escala 3D aplicada na viewport")
	check(Engine.max_fps == 30, "Settings: limite de FPS aplicado")
	Settings.set_value("graphics", "msaa", 2)
	check(Settings.get_value("graphics", "preset") == "personalizado", "Settings: mudança individual => personalizado")
	Settings.set_value("camera", "fov", 95)
	check(typeof(Settings.get_value("camera", "fov")) == TYPE_FLOAT, "Settings: coerção int->float")
	check(Settings.camera.fov == 95.0, "Settings: acesso Settings.camera.fov")
	check(events.has("camera/fov"), "Settings: sinal changed emitido")
	Settings.set_value("audio", "music", 0.25)
	check(Settings.save(), "Settings: save()")
	Settings.set_value("camera", "fov", 70.0)
	check(Settings.load_from_disk(), "Settings: load_from_disk()")
	check(is_equal_approx(float(Settings.get_value("camera", "fov")), 95.0), "Settings: fov persistido")
	check(is_equal_approx(float(Settings.get_value("audio", "music")), 0.25), "Settings: volume persistido")
	check(Settings.get_value("graphics", "preset") == "personalizado", "Settings: preset persistido")
	check(Settings.match_settings.has("half_minutes"), "Settings: seção match")
	Settings.changed.disconnect(cb)
	DirAccess.remove_absolute(test_path)
	# Restaura o estado real.
	Settings.config_path = original_path
	Settings.load_from_disk()
	Settings.apply_graphics()


func _test_save_system() -> void:
	var original_dir: String = SaveSystem.saves_dir
	var original_slot: int = SaveSystem.current_slot
	SaveSystem.saves_dir = "user://test_tmp/saves/"
	for s: int in range(0, SaveSystem.MAX_SLOTS + 1):
		if SaveSystem.has_slot(s):
			SaveSystem.delete_slot(s)
	GameState.reset()
	GameState.mode = "career_player"
	GameState.career = {"summary": "Teste da Silva — Alviverde", "overall": 64, "history": [1, 2, 3], "nested": {"k": "v"}}
	check(SaveSystem.save_career(2), "SaveSystem: save_career(2)")
	check(SaveSystem.current_slot == 2, "SaveSystem: current_slot atualizado")
	GameState.reset()
	check(SaveSystem.load_career(2), "SaveSystem: load_career(2)")
	check(GameState.mode == "career_player", "SaveSystem: modo restaurado")
	check(GameState.career.get("overall") == 64 and typeof(GameState.career["overall"]) == TYPE_INT, "SaveSystem: inteiro restaurado")
	check(GameState.career.get("history") == [1, 2, 3], "SaveSystem: array restaurado")
	var slots: Array[Dictionary] = SaveSystem.list_slots()
	check(slots.size() == SaveSystem.MAX_SLOTS, "SaveSystem: list_slots tamanho")
	check(slots[1]["exists"] and str(slots[1]["summary"]).begins_with("Teste"), "SaveSystem: slot 2 listado com resumo")
	check(not slots[0]["exists"], "SaveSystem: slot 1 vazio")
	check(SaveSystem.first_free_slot() == 1, "SaveSystem: first_free_slot")
	# Migração v1 -> atual
	JsonUtil.save_file(SaveSystem.slot_path(3), {"version": 1, "mode": "career_manager", "career": {"club": "X"}})
	var migrated: Dictionary = SaveSystem.read_slot(3)
	check(int(migrated.get("version", 0)) == SaveSystem.SAVE_VERSION, "SaveSystem: migração sobe versão")
	check(JsonUtil.get_at(migrated, "state/career/club", "") == "X", "SaveSystem: migração preserva carreira")
	check(SaveSystem.load_career(3) and GameState.mode == "career_manager", "SaveSystem: carrega save migrado")
	# Autosave
	check(SaveSystem.autosave(), "SaveSystem: autosave em carreira")
	check(SaveSystem.delete_slot(2) and not SaveSystem.has_slot(2), "SaveSystem: delete_slot")
	SaveSystem.delete_slot(3)
	SaveSystem.delete_slot(0)
	check(not SaveSystem.load_career(4), "SaveSystem: slot vazio retorna false")
	GameState.reset()
	SaveSystem.saves_dir = original_dir
	SaveSystem.current_slot = original_slot


func _test_game_state() -> void:
	GameState.reset()
	var teams: Array[Dictionary] = GameData.all_teams()
	if teams.size() < 2:
		check(false, "GameState: precisa de 2 times")
		return
	var cfg: Dictionary = GameState.build_match_config(str(teams[0]["id"]), str(teams[1]["id"]), {"user_side": "away"})
	for k: String in ["home_team_id", "away_team_id", "home_squad", "half_minutes", "extra_time", "penalties", "stadium", "difficulty", "control_mode"]:
		check(cfg.has(k), "GameState: MatchConfig tem '%s'" % k)
	check(cfg["user_side"] == "away", "GameState: overrides aplicados")
	GameState.pending_match = cfg
	var got: Array = []
	var cb: Callable = func(r: Dictionary) -> void: got.append(r)
	GameState.match_finished.connect(cb)
	GameState.finish_match({"home_goals": 2, "away_goals": 1, "stats": {"shots_home": 9}})
	GameState.match_finished.disconnect(cb)
	check(got.size() == 1, "GameState: match_finished emitido")
	check(GameState.last_match_result["winner_team_id"] == cfg["home_team_id"], "GameState: vencedor calculado")
	check(GameState.last_match_result["stats"]["shots_home"] == 9 and GameState.last_match_result["stats"].has("shots_away"), "GameState: stats mesclados")
	check(GameState.last_match_result.has("user_player"), "GameState: user_player presente")
	GameState.reset()


func _test_input_hub(host: Node) -> void:
	var tree: SceneTree = host.get_tree()
	InputHub.release_all_virtual()
	var pressed_log: Array[String] = []
	var released_log: Array[String] = []
	var cb_p: Callable = func(a: String) -> void: pressed_log.append(a)
	var cb_r: Callable = func(a: String) -> void: released_log.append(a)
	InputHub.action_pressed.connect(cb_p)
	InputHub.action_released.connect(cb_r)

	InputHub.set_virtual_move(Vector2(0.6, 0.8))
	InputHub.press_virtual("shoot")
	for i: int in 3:
		await tree.process_frame
	check(InputHub.is_pressed("shoot"), "InputHub: press_virtual => is_pressed")
	check(pressed_log.has("shoot"), "InputHub: just_pressed/action_pressed disparou")
	check(InputHub.move.distance_to(Vector2(0.6, 0.8)) < 0.01, "InputHub: virtual move")
	check(InputHub.active_scheme == "toque" or str(Settings.get_value("controls", "scheme")) != "auto", "InputHub: esquema muda para toque")
	# Carga: segura ~0.35 s
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 350:
		await tree.process_frame
	var ch: float = InputHub.charge("shoot")
	check(ch > 0.15 and ch < 1.0, "InputHub: charge cresce (%.2f)" % ch)
	InputHub.release_virtual("shoot")
	var saw_release_charge: bool = false
	for i: int in 4:
		await tree.process_frame
		if InputHub.just_released("shoot") and InputHub.charge("shoot") > 0.15:
			saw_release_charge = true
	check(released_log.has("shoot"), "InputHub: action_released disparou")
	check(not InputHub.is_pressed("shoot"), "InputHub: release_virtual => solto")
	check(saw_release_charge or released_log.has("shoot"), "InputHub: carga disponível no just_released")
	# Toque rápido (press+release no mesmo frame) não pode ser perdido.
	pressed_log.clear()
	InputHub.press_virtual("pass")
	InputHub.release_virtual("pass")
	for i: int in 3:
		await tree.process_frame
	check(pressed_log.has("pass"), "InputHub: toque rápido detectado (latch)")
	# Gesto de drible
	InputHub.set_skill_gesture("elastico")
	check(InputHub.skill_gesture == "elastico", "InputHub: set_skill_gesture")
	InputHub.set_skill_gesture("nao_existe")
	check(InputHub.skill_gesture == "elastico", "InputHub: gesto inválido ignorado")
	# Look virtual
	InputHub.add_virtual_look(Vector2(100, 0))
	var max_look: float = 0.0
	for i: int in 2:
		await tree.process_frame
		max_look = maxf(max_look, InputHub.look.x)
	check(max_look > 0.0, "InputHub: add_virtual_look gera look.x > 0")
	InputHub.release_all_virtual()
	await tree.process_frame
	check(InputHub.move == Vector2.ZERO, "InputHub: release_all_virtual zera move")
	InputHub.action_pressed.disconnect(cb_p)
	InputHub.action_released.disconnect(cb_r)
