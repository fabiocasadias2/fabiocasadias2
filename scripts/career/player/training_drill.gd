extends Node3D
## Minijogo 3D de treino (Carreira de Jogador) no CT (StadiumBuilder "ct_treino", gol em x = +52,5). Curto (~30–60 s),
## nota S/A/B/C/D no fim (TrainingGrades) → XP / atributo / confiança via PlayerCareer.train.
## Mecânicas (toque: botões na tela; controle: A / direcionais):
##  - finalizacao, penalti, falta: mira oscilando no gol → A trava o chute (erro pela habilidade); goleiro tenta adivinhar.
##    Falta tem barreira (chute baixo do lado dela é bloqueado).
##  - cabeceio: cruzamento da lateral; A no tempo certo (anel) + mira.
##  - passe: alvos no chão a 15/25/35 m; a mira gira em volta do alvo; nota pela distância.
##  - drible: circuito de cones; aperte ← ou → quando a seta aparecer.
##  - fisico: tiro de 40 m; toque A no ritmo (barra na zona verde).
##  - reflexos / defesa_gol (goleiro): chute contra você; aperte ←, ↑ ou → antes da bola chegar.
## Payload: {"drill": id, "auto": true (bot: testes/capturas)}. Sem carreira ativa usa um jogador genérico.

const GOAL_X := 52.5
const HALF_W := 3.66
const BAR_H := 2.44

var drill: String = "finalizacao"
var def: Dictionary = {}
var c: Dictionary = {}
var p: Dictionary = {}
var skill: float = 0.5
var auto: bool = false
var rng := RandomNumberGenerator.new()

var cam: Camera3D
var stage: Node3D
var user: Node3D
var user_anim: PlayerAnimator
var keeper: Node3D
var keeper_anim: PlayerAnimator
var ball: MeshInstance3D
var reticle: MeshInstance3D
var cones: Array[Node3D] = []
var target_ring: MeshInstance3D

var ui: CanvasLayer
var title_label: Label
var count_label: Label
var hint_label: Label
var feedback: Label
var power_bar: ProgressBar
var buttons: Dictionary = {}

var attempts: int = 5
var attempt: int = 0
var scores: Array[float] = []
var state: String = "intro"       # intro, aim, flight, wait, run, done
var t: float = 0.0
var aim_t: float = 0.0
var shot_from: Vector3
var shot_to: Vector3
var shot_dur: float = 0.8
var shot_peak: float = 1.0
var shot_result: float = 0.0
var shot_text: String = ""
var wall_z: float = 0.0
var spot: Vector3
var cross_t: float = -1.0
var gk_dir: String = ""
var gk_pressed: String = ""
var gk_press_t: float = -1.0
var drib_i: int = 0
var drib_need: String = ""
var drib_ok: int = 0
var drib_prompt_t: float = -1.0
var drib_answered: bool = false
var run_x: float = 0.0
var run_speed: float = 0.0
var taps: Array[float] = []
var zone_time: float = 0.0
var finished_result: Dictionary = {}


func _ready() -> void:
	name = "TrainingDrill"
	rng.randomize()
	var demo: String = str(SceneRouter.payload.get("demo", ""))
	if demo != "" and not PlayerCareer.is_active(GameState.career):
		CareerScreen.demo_career(demo)
	c = GameState.career
	drill = str(SceneRouter.payload.get("drill", "finalizacao"))
	auto = bool(SceneRouter.payload.get("auto", false)) or (DevTools != null and DevTools.args.has("bot"))
	if PlayerCareer.is_active(c):
		p = PlayerCareer.player(c)
	else:
		p = SquadGenerator.generate_player(RngUtil.make("drill"), {"position": "GOL" if drill in ["reflexos", "defesa_gol"] else "CA",
			"overall": 60, "age": 18})
	def = TrainingGrades.get_def(drill)
	if def.is_empty():
		drill = "finalizacao"
		def = TrainingGrades.get_def(drill)
	attempts = int(def.get("attempts", 5))
	skill = clampf((TrainingGrades.skill_of(p, drill) - 35.0) / 55.0, 0.05, 0.98)
	stage = Node3D.new()
	add_child(stage)
	var st: Node3D = StadiumBuilder.build({"type": "ct_treino", "time_of_day": "manha"}, clampi(int(Settings.graphics.get("shadows", 1)), 0, 2))
	stage.add_child(st)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 600.0
	add_child(cam)
	cam.current = true
	ball = BallBuilder.build(0)
	stage.add_child(ball)
	_build_people()
	_build_ui()
	InputHub.gameplay_enabled = false
	_next_attempt()


func _exit_tree() -> void:
	InputHub.gameplay_enabled = true


func _kit() -> Dictionary:
	if PlayerCareer.is_active(c):
		return CareerScreen.user_kit(c)
	return AvatarCatalog.default_kit()


func _avatar(model: int, kit: Dictionary, pos: Vector3, face: Vector3) -> Array:
	var av: PlayerAvatar = ModelosDono.build(model, kit, 0)
	var root := Node3D.new()
	stage.add_child(root)
	root.add_child(av)
	root.global_position = pos
	root.rotation.y = atan2(-face.x, -face.z)
	var an := PlayerAnimator.new()
	root.add_child(an)
	an.setup(av)
	an.set_locomotion(Vector3.ZERO, false, false)
	return [root, an]


func _is_gk_drill() -> bool:
	return drill in ["reflexos", "defesa_gol"]


func _build_people() -> void:
	var model: int = CareerScreen.user_model(c) if PlayerCareer.is_active(c) else 1
	if _is_gk_drill():
		var u: Array = _avatar(model, _kit(), Vector3(GOAL_X - 0.6, 0, 0), Vector3(-1, 0, 0))
		user = u[0]
		user_anim = u[1]
		user_anim.play("gk_ready", {"loops": 0})
		var kk: Dictionary = AvatarCatalog.kit_from_team({"colors": {"primary": "#2b2f3a", "secondary": "#ffffff", "accent": "#111111"}}, 9)
		var s: Array = _avatar(ModelosDono.model_for_player("chutador", model), kk, Vector3(GOAL_X - 11.0, 0, 0), Vector3(1, 0, 0))
		keeper = s[0]
		keeper_anim = s[1]
	else:
		var u2: Array = _avatar(model, _kit(), Vector3(GOAL_X - 14.0, 0, 0), Vector3(1, 0, 0))
		user = u2[0]
		user_anim = u2[1]
		if drill in ["finalizacao", "penalti", "falta", "cabeceio"]:
			var gkk: Dictionary = AvatarCatalog.goalkeeper_kit(AvatarCatalog.default_kit())
			var g: Array = _avatar(ModelosDono.model_for_player("goleiro", model), gkk, Vector3(GOAL_X - 0.5, 0, 0), Vector3(-1, 0, 0))
			keeper = g[0]
			keeper_anim = g[1]
			keeper_anim.play("gk_ready", {"loops": 0})
	reticle = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.22
	tm.outer_radius = 0.3
	reticle.mesh = tm
	reticle.material_override = MaterialCache.emissive(UITheme.RED, 2.0)
	reticle.visible = false
	stage.add_child(reticle)
	target_ring = MeshInstance3D.new()
	var tm2 := TorusMesh.new()
	tm2.inner_radius = 1.6
	tm2.outer_radius = 2.0
	target_ring.mesh = tm2
	target_ring.material_override = MaterialCache.emissive(UITheme.GOLD, 1.6)
	target_ring.visible = false
	stage.add_child(target_ring)


func _cone(pos: Vector3, col: Color = Color("#ff7a1a")) -> Node3D:
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.03
	cm.bottom_radius = 0.22
	cm.height = 0.5
	m.mesh = cm
	m.material_override = MaterialCache.emissive(col, 0.3)
	stage.add_child(m)
	m.global_position = pos + Vector3(0, 0.25, 0)
	cones.append(m)
	return m


# ============================================================================================ UI

func _build_ui() -> void:
	ui = CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UITheme.get_theme()
	ui.add_child(root)
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", UITheme.panel(Color(0.02, 0.03, 0.12, 0.8), 0, Color(0, 0, 0, 0), 0, Vector4(26, 10, 26, 10)))
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	root.add_child(top)
	var th: HBoxContainer = UIKit.hbox(20)
	top.add_child(th)
	th.add_child(UIIcon.make(str(def.get("icon", "whistle")), 44, UITheme.GOLD))
	title_label = UIKit.label("TREINO · " + str(def.get("name", "")).to_upper(), "HeaderLabel")
	title_label.add_theme_font_override("font", UITheme.font_title())
	title_label.add_theme_font_size_override("font_size", 34)
	th.add_child(title_label)
	th.add_child(UIKit.expand())
	count_label = UIKit.label("", "HeaderLabel")
	th.add_child(count_label)
	var quit: Button = UIKit.button("Sair", "DarkButton", "close", Vector2(150, 56))
	quit.name = "Quit"
	quit.focus_mode = Control.FOCUS_NONE
	quit.pressed.connect(_quit)
	th.add_child(quit)
	hint_label = UIKit.label("", "HeaderLabel", HORIZONTAL_ALIGNMENT_CENTER)
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	hint_label.position.y = 110
	hint_label.add_theme_font_size_override("font_size", 28)
	root.add_child(hint_label)
	feedback = UIKit.label("", "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	feedback.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	feedback.add_theme_font_override("font", UITheme.font_title())
	feedback.add_theme_font_size_override("font_size", 96)
	feedback.modulate.a = 0.0
	root.add_child(feedback)
	power_bar = ProgressBar.new()
	power_bar.show_percentage = false
	power_bar.custom_minimum_size = Vector2(700, 26)
	power_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	power_bar.position.y -= 190
	power_bar.visible = false
	root.add_child(power_bar)
	# botões de toque (direita embaixo): ← ↑ → e A
	var pad: HBoxContainer = UIKit.hbox(14)
	pad.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	pad.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	pad.grow_vertical = Control.GROW_DIRECTION_BEGIN
	pad.position += Vector2(-40, -40)
	root.add_child(pad)
	for it: Array in [["left", "left"], ["up", "up"], ["right", "right"], ["a", "check"]]:
		var b: Button = UIKit.icon_button(str(it[1]), 120 if it[0] == "a" else 96, "PrimaryButton" if it[0] == "a" else "DarkButton")
		b.name = "Btn_" + str(it[0])
		b.focus_mode = Control.FOCUS_NONE
		b.button_down.connect(_press.bind(str(it[0])))
		pad.add_child(b)
		buttons[str(it[0])] = b
	var dir_needed: bool = drill == "drible" or _is_gk_drill()
	for k: String in ["left", "up", "right"]:
		(buttons[k] as Button).visible = dir_needed and (k != "up" or _is_gk_drill())
	(buttons["a"] as Button).visible = not _is_gk_drill() and drill != "drible"


func _flash(text: String, col: Color) -> void:
	feedback.text = text
	feedback.add_theme_color_override("font_color", col)
	feedback.reset_size()
	feedback.position = (get_viewport().get_visible_rect().size - feedback.size) * 0.5 - Vector2(0, 80)
	feedback.modulate.a = 1.0
	feedback.scale = Vector2.ONE
	var tw: Tween = create_tween()
	tw.tween_interval(0.7)
	tw.tween_property(feedback, "modulate:a", 0.0, 0.4)


func _update_count() -> void:
	var avg: float = 0.0
	for s: float in scores:
		avg += s
	avg = avg / float(scores.size()) if not scores.is_empty() else 0.0
	if drill in ["drible", "fisico"]:
		count_label.text = UIKit.tr_ui("Nota parcial %.1f") % (avg * 10.0) if not scores.is_empty() else ""
	else:
		count_label.text = "%d/%d  ·  %.1f" % [mini(attempt, attempts), attempts, avg * 10.0]


# ============================================================================================ fluxo

func _next_attempt() -> void:
	attempt += 1
	_update_count()
	if attempt > attempts:
		_finish()
		return
	t = 0.0
	aim_t = rng.randf() * 10.0
	reticle.visible = false
	target_ring.visible = false
	match drill:
		"finalizacao":
			spot = Vector3(GOAL_X - rng.randf_range(12.0, 18.0), 0, rng.randf_range(-7.0, 7.0))
			_setup_shot("Mire e aperte A no momento certo")
		"penalti":
			spot = Vector3(GOAL_X - 11.0, 0, 0)
			_setup_shot("Pênalti: escolha o canto e aperte A")
		"falta":
			spot = Vector3(GOAL_X - rng.randf_range(20.0, 26.0), 0, rng.randf_range(-6.0, 6.0))
			_setup_shot("Falta: passe por cima ou ao lado da barreira")
			_build_wall()
		"cabeceio":
			spot = Vector3(GOAL_X - 8.0, 0, rng.randf_range(-2.0, 2.0))
			_setup_shot("Cabeceio: aperte A quando a bola chegar ao anel")
			cross_t = 0.0
		"passe":
			spot = Vector3(GOAL_X - 50.0, 0, 0)
			_setup_pass()
		"drible":
			_setup_dribble()
		"fisico":
			_setup_sprint()
		_:
			_setup_gk()


func _place_user(pos: Vector3, face: Vector3) -> void:
	user.global_position = pos
	user.rotation.y = atan2(-face.x, -face.z)


func _setup_shot(hint: String) -> void:
	hint_label.text = hint
	for cn: Node3D in cones:
		cn.queue_free()
	cones.clear()
	var face: Vector3 = (Vector3(GOAL_X, 0, 0) - spot).normalized()
	_place_user(spot - face * 0.6, face)
	user_anim.set_locomotion(Vector3.ZERO, false, false)
	ball.global_position = spot + Vector3(0, 0.11, 0)
	if keeper:
		keeper.global_position = Vector3(GOAL_X - 0.5, 0, clampf(spot.z * 0.15, -1.0, 1.0))
		keeper.rotation.y = atan2(1.0, 0.0)
		keeper_anim.play("gk_ready", {"loops": 0})
	var back: Vector3 = spot - face * 6.0
	cam.global_position = back + Vector3(0, 2.4, 0)
	cam.look_at(Vector3(GOAL_X, 1.1, spot.z * 0.3), Vector3.UP)
	cam.fov = 48.0
	reticle.visible = true
	reticle.rotation = Vector3(0, 0, PI * 0.5)
	state = "aim"
	if drill == "cabeceio":
		ball.global_position = Vector3(GOAL_X - 14.0, 0.11, 24.0)
		cam.global_position = spot + Vector3(-5.5, 2.6, 3.0)
		cam.look_at(Vector3(GOAL_X, 1.4, 0), Vector3.UP)


func _build_wall() -> void:
	var to_goal: Vector3 = (Vector3(GOAL_X, 0, 0) - spot).normalized()
	var wall_c: Vector3 = spot + to_goal * 9.15
	wall_z = wall_c.z
	var side: Vector3 = to_goal.cross(Vector3.UP)
	for i: int in 4:
		var mk := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.25
		cap.height = 1.85
		mk.mesh = cap
		mk.material_override = MaterialCache.emissive(Color("#ffd02a"), 0.15)
		stage.add_child(mk)
		mk.global_position = wall_c + side * (float(i) - 1.5) * 0.55 + Vector3(0, 0.92, 0)
		cones.append(mk)


func _setup_pass() -> void:
	for cn: Node3D in cones:
		cn.queue_free()
	cones.clear()
	var dists: Array[float] = [15.0, 25.0, 35.0, 20.0, 30.0, 40.0]
	var d: float = dists[(attempt - 1) % dists.size()]
	var tz: float = rng.randf_range(-12.0, 12.0)
	_place_user(spot, Vector3(1, 0, 0))
	ball.global_position = spot + Vector3(0.6, 0.11, 0)
	target_ring.global_position = spot + Vector3(d, 0.03, tz)
	target_ring.visible = true
	reticle.visible = true
	reticle.rotation = Vector3.ZERO
	cam.global_position = spot + Vector3(-7.0, 4.5, 0)
	cam.look_at(spot + Vector3(d * 0.7, 0, tz * 0.6), Vector3.UP)
	cam.fov = 50.0
	hint_label.text = UIKit.tr_ui("Passe de %d m: aperte A com a mira dentro do alvo") % int(d)
	state = "aim"


func _setup_dribble() -> void:
	attempts = 1
	drib_i = 0
	drib_ok = 0
	run_x = GOAL_X - 45.0
	for i: int in 8:
		_cone(Vector3(run_x + 4.0 + i * 4.0, 0, 0.9 if i % 2 == 0 else -0.9))
	_place_user(Vector3(run_x, 0, 0), Vector3(1, 0, 0))
	hint_label.text = "Circuito de cones: aperte a seta que aparecer"
	state = "run"
	run_speed = 4.2 + skill * 1.6


func _setup_sprint() -> void:
	attempts = 1
	run_x = GOAL_X - 50.0
	_cone(Vector3(run_x, 0, 1.5), Color.WHITE)
	_cone(Vector3(run_x + 40.0, 0, 1.5), UITheme.GREEN)
	_cone(Vector3(run_x + 40.0, 0, -1.5), UITheme.GREEN)
	_place_user(Vector3(run_x, 0, 0), Vector3(1, 0, 0))
	ball.visible = false
	power_bar.visible = true
	hint_label.text = "Toque A no ritmo: mantenha a barra na zona verde"
	taps.clear()
	zone_time = 0.0
	run_speed = 0.0
	state = "run"


func _setup_gk() -> void:
	var dist: float = 9.0 if drill == "reflexos" else 20.0
	spot = Vector3(GOAL_X - dist, 0, rng.randf_range(-4.0, 4.0) if drill == "defesa_gol" else 0.0)
	keeper.global_position = spot - Vector3(0.6, 0, 0)
	keeper.rotation.y = atan2(-1.0, 0.0)
	ball.global_position = spot + Vector3(0, 0.11, 0)
	user.global_position = Vector3(GOAL_X - 0.6, 0, 0)
	user_anim.play("gk_ready", {"loops": 0})
	cam.global_position = Vector3(GOAL_X + 3.2, 2.0, 0)
	cam.look_at(Vector3(spot.x, 0.8, spot.z * 0.5), Vector3.UP)
	cam.fov = 55.0
	hint_label.text = "Defenda: aperte ←, ↑ ou → para o lado do chute"
	gk_pressed = ""
	gk_press_t = -1.0
	var tz: float = rng.randf_range(1.2, 3.3) * (1.0 if rng.randf() < 0.5 else -1.0)
	if rng.randf() < 0.22:
		tz = rng.randf_range(-0.6, 0.6)
	shot_to = Vector3(GOAL_X, rng.randf_range(0.3, 2.1), tz)
	gk_dir = "up" if absf(tz) < 0.8 else ("left" if tz > 0.0 else "right")
	shot_from = ball.global_position
	shot_dur = (0.62 if drill == "reflexos" else 0.95) * (1.15 - skill * 0.25)
	shot_peak = 0.3 if drill == "reflexos" else 0.8
	state = "wait"
	t = -0.9


# ============================================================================================ entrada

func _unhandled_input(ev: InputEvent) -> void:
	if ev.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_quit()
		return
	for k: String in ["left", "right", "up"]:
		if ev.is_action_pressed("ui_" + k):
			get_viewport().set_input_as_handled()
			_press(k)
			return
	if ev.is_action_pressed("ui_accept") or (InputMap.has_action("shoot") and ev.is_action_pressed("shoot")):
		get_viewport().set_input_as_handled()
		_press("a")


func _press(k: String) -> void:
	match state:
		"aim":
			if k == "a":
				if drill == "passe":
					_kick_pass()
				else:
					_kick_shot()
		"run":
			if drill == "drible" and drib_need != "" and not drib_answered:
				drib_answered = true
				if k == drib_need:
					drib_ok += 1
					_flash("BOA!", UITheme.GREEN)
				else:
					_flash("ERROU", UITheme.RED)
			elif drill == "fisico" and k == "a":
				taps.append(t)
		"wait", "flight":
			if _is_gk_drill() and gk_pressed == "" and k in ["left", "right", "up"]:
				gk_pressed = k
				gk_press_t = t
				var anim: String = {"left": "gk_dive_left", "right": "gk_dive_right", "up": "gk_dive_high"}[k]
				user_anim.play(anim, {})
				var dz: float = {"left": 1.8, "right": -1.8, "up": 0.0}[k]
				var tw: Tween = create_tween()
				tw.tween_property(user, "global_position:z", dz, 0.35)


func _aim_point() -> Vector3:
	var sp: float = 0.8 + (1.0 - skill) * 0.9
	var z: float = sin(aim_t * 1.7 * sp) * (HALF_W - 0.1)
	var y: float = 1.15 + sin(aim_t * 2.3 * sp + 1.0) * 1.0
	return Vector3(GOAL_X - 0.05, clampf(y, 0.15, 2.35), z)


func _kick_shot() -> void:
	var q: float = 1.0
	if drill == "cabeceio":
		var dt: float = absf(cross_t - 1.5)
		q = clampf(1.0 - dt / 0.35, 0.0, 1.0)
		if q <= 0.0:
			_resolve_shot(Vector3(GOAL_X, 3.5, rng.randf_range(-3, 3)), "PASSOU DO TEMPO", 0.0)
			return
		user_anim.play("header_jump", {})
	else:
		user_anim.play("shoot_power" if drill == "falta" else "shoot", {})
	var aim: Vector3 = _aim_point()
	var err: float = (1.0 - skill) * 0.75 + (1.0 - q) * 0.8 + 0.08
	var tgt: Vector3 = aim + Vector3(0, rng.randfn(0.0, err * 0.55), rng.randfn(0.0, err))
	shot_from = ball.global_position
	shot_to = tgt
	shot_dur = 0.55 if drill != "cabeceio" else 0.45
	shot_peak = 0.6 if drill != "falta" else 2.4
	reticle.visible = false
	# resultado (goleiro adivinha, barreira bloqueia chute baixo do lado dela)
	var out: bool = absf(tgt.z) > HALF_W or tgt.y > BAR_H or tgt.y < 0.0
	var score: float = 0.0
	var txt: String = ""
	if out:
		txt = "FORA!"
	elif drill == "falta" and tgt.y < 1.7 and absf(tgt.z - wall_z) < 1.9:
		txt = "NA BARREIRA"
	else:
		var read: float = {"penalti": 0.33, "finalizacao": 0.4, "falta": 0.35, "cabeceio": 0.3}.get(drill, 0.35)
		var corner: bool = absf(tgt.z) > 2.9 or tgt.y > 2.05
		var central: bool = absf(tgt.z) < 1.0 and tgt.y < 1.9
		var keeper_right: bool = rng.randf() < read
		var dive_z: float = (signf(tgt.z) if keeper_right else -signf(tgt.z)) * 1.9
		if central and rng.randf() < 0.55:
			dive_z = 0.0
		if keeper:
			var anim: String = "gk_dive_high" if dive_z == 0.0 else ("gk_dive_left" if dive_z < 0.0 else "gk_dive_right")
			keeper_anim.play(anim, {})
			var tw: Tween = create_tween()
			tw.tween_property(keeper, "global_position:z", dive_z, 0.4)
		var saved: bool = (dive_z == 0.0 and central) or (keeper_right and dive_z != 0.0 and not corner)
		if saved:
			txt = "DEFENDEU"
		else:
			txt = "GOL!"
			score = 1.0 if corner else (0.85 if not central else 0.65)
	_resolve_shot(tgt, txt, score)


func _resolve_shot(tgt: Vector3, txt: String, score: float) -> void:
	shot_from = ball.global_position
	shot_to = tgt
	shot_result = score
	shot_text = txt
	state = "flight"
	t = 0.0


func _kick_pass() -> void:
	user_anim.play("long_pass" if (target_ring.global_position - spot).length() > 22.0 else "pass", {})
	var err: float = (1.0 - skill) * 3.2 + 0.4
	var tgt: Vector3 = reticle.global_position + Vector3(rng.randfn(0.0, err), 0, rng.randfn(0.0, err))
	tgt.y = 0.11
	var dist: float = Vector2(tgt.x - target_ring.global_position.x, tgt.z - target_ring.global_position.z).length()
	var score: float = clampf(1.0 - dist / 4.0, 0.0, 1.0)
	reticle.visible = false
	shot_peak = 1.0 + (target_ring.global_position - spot).length() * 0.12
	shot_dur = 0.9 + (target_ring.global_position - spot).length() * 0.02
	_resolve_shot(tgt, "NA MOSCA!" if score >= 0.8 else ("BOM PASSE" if score >= 0.45 else ("PERTO" if score > 0.0 else "ERROU O ALVO")), score)


# ============================================================================================ quadro

func _process(delta: float) -> void:
	t += delta
	match state:
		"aim":
			aim_t += delta
			if drill == "passe":
				var tr: Vector3 = target_ring.global_position
				var sp: float = 1.0 + (1.0 - skill) * 1.2
				reticle.global_position = tr + Vector3(cos(aim_t * 1.9 * sp) * 3.6, 0.05, sin(aim_t * 2.6 * sp) * 3.6)
			else:
				reticle.global_position = _aim_point()
				if drill == "cabeceio":
					cross_t += delta
					var a: Vector3 = Vector3(GOAL_X - 14.0, 0.11, 24.0)
					var b: Vector3 = spot + Vector3(0.2, 1.85, 0)
					var k: float = clampf(cross_t / 1.5, 0.0, 1.3)
					ball.global_position = a.lerp(b, k) + Vector3(0, sin(clampf(k, 0, 1) * PI) * 4.0, 0)
					if cross_t > 1.85:
						_resolve_shot(Vector3(GOAL_X - 4.0, 0.11, -6.0), "PERDEU O TEMPO", 0.0)
			if auto:
				_bot_aim()
		"flight":
			var k2: float = clampf(t / shot_dur, 0.0, 1.0)
			ball.global_position = shot_from.lerp(shot_to, k2) + Vector3(0, sin(k2 * PI) * shot_peak, 0)
			ball.rotate_x(delta * 18.0)
			if k2 >= 1.0:
				_end_attempt()
		"wait":
			if t >= 0.0:
				state = "flight_gk"
				t = 0.0
				keeper_anim.play("shoot", {})
			if auto:
				_bot_gk()
		"flight_gk":
			var k3: float = clampf(t / shot_dur, 0.0, 1.0)
			ball.global_position = shot_from.lerp(shot_to, k3) + Vector3(0, sin(k3 * PI) * shot_peak, 0)
			if auto:
				_bot_gk()
			if k3 >= 1.0:
				var ok: bool = gk_pressed == gk_dir and gk_press_t >= 0.0 and gk_press_t < shot_dur * 0.92 + 0.9
				shot_result = (1.0 if gk_press_t < 0.0 or gk_press_t < shot_dur * 0.6 else 0.8) if ok else 0.0
				shot_text = "DEFENDEU!" if ok else "GOL"
				_end_attempt()
		"run":
			if drill == "drible":
				_run_dribble(delta)
			else:
				_run_sprint(delta)


func _end_attempt() -> void:
	state = "result"
	scores.append(shot_result)
	var good: bool = shot_result > 0.0
	_flash(shot_text, UITheme.GREEN if good else UITheme.RED)
	if shot_text.begins_with("GOL") and not _is_gk_drill():
		var g: Node3D = stage.find_child("GoalHome", true, false) as Node3D
		if g:
			GoalBuilder.shake_net(g, g.to_local(ball.global_position), 1.0)
	_update_count()
	await get_tree().create_timer(1.3).timeout
	if is_inside_tree() and state == "result":
		_next_attempt()


func _run_dribble(delta: float) -> void:
	run_x += run_speed * delta
	var start: float = GOAL_X - 45.0
	var zz: float = sin((run_x - start) / 4.0 * PI) * 0.9 * -1.0
	user.global_position = Vector3(run_x, 0, zz * 0.6)
	user_anim.set_locomotion(Vector3(0, 0, -run_speed), run_speed > 5.0, true)
	ball.global_position = user.global_position + Vector3(0.7, 0.11, 0)
	cam.global_position = Vector3(run_x - 6.5, 3.2, 3.5)
	cam.look_at(Vector3(run_x + 4.0, 0.6, 0), Vector3.UP)
	var next_cone: float = start + 4.0 + drib_i * 4.0
	if drib_i < 8 and drib_need == "" and run_x > next_cone - 3.4:
		drib_need = "left" if rng.randf() < 0.5 else "right"
		drib_answered = false
		drib_prompt_t = t
		hint_label.text = "◀  ESQUERDA" if drib_need == "left" else "DIREITA  ▶"
	if auto and drib_need != "" and not drib_answered and t - drib_prompt_t > 0.35:
		_press(drib_need if rng.randf() < 0.55 + skill * 0.4 else ("left" if drib_need == "right" else "right"))
	if drib_i < 8 and run_x > next_cone:
		if not drib_answered:
			_flash("CONE!", UITheme.RED)
			var cn: Node3D = cones[drib_i]
			create_tween().tween_property(cn, "rotation:z", -1.3, 0.3)
		drib_i += 1
		drib_need = ""
		hint_label.text = ""
	if run_x > start + 38.0 and state == "run":
		state = "result"
		user_anim.set_locomotion(Vector3.ZERO, false, false)
		shot_result = float(drib_ok) / 8.0
		scores.append(shot_result)
		_flash("%d/8" % drib_ok, UITheme.GOLD)
		await get_tree().create_timer(1.2).timeout
		if is_inside_tree():
			_finish()


func _run_sprint(delta: float) -> void:
	if auto and (taps.is_empty() or t - taps[taps.size() - 1] > 0.15 - skill * 0.03 + rng.randf_range(-0.02, 0.03)):
		taps.append(t)
	while not taps.is_empty() and t - taps[0] > 1.0:
		taps.pop_front()
	var rate: float = float(taps.size())          # toques por segundo
	var target_rate: float = 6.5
	var effort: float = clampf(rate / target_rate, 0.0, 1.3)
	power_bar.value = clampf(effort / 1.3 * 100.0, 0.0, 100.0)
	var in_zone: bool = effort >= 0.75 and effort <= 1.15
	var fill: StyleBoxFlat = UITheme.panel(UITheme.GREEN if in_zone else UITheme.ORANGE, 3, Color(0, 0, 0, 0), 0, Vector4.ZERO)
	power_bar.add_theme_stylebox_override("fill", fill)
	if in_zone:
		zone_time += delta
	var top: float = 6.0 + skill * 3.0
	var want: float = top * clampf(effort, 0.0, 1.0) * (1.0 if effort <= 1.15 else 0.8)
	run_speed = move_toward(run_speed, want, delta * 6.0)
	run_x += run_speed * delta
	user.global_position = Vector3(run_x, 0, 0)
	user_anim.set_locomotion(Vector3(0, 0, -run_speed), run_speed > 5.0, false)
	cam.global_position = Vector3(run_x - 2.0, 2.2, 6.5)
	cam.look_at(Vector3(run_x + 2.5, 1.0, 0), Vector3.UP)
	var start: float = GOAL_X - 50.0
	count_label.text = "%.1f s · %d m" % [t, int(run_x - start)]
	if (run_x - start >= 40.0 or t > 14.0) and state == "run":
		state = "result"
		user_anim.set_locomotion(Vector3.ZERO, false, false)
		var time_score: float = clampf((11.0 - t) / 5.0, 0.0, 1.0)
		shot_result = clampf(time_score * 0.7 + clampf(zone_time / maxf(t, 0.1), 0.0, 1.0) * 0.3, 0.0, 1.0)
		scores.append(shot_result)
		_flash("%.1f s" % t, UITheme.GOLD)
		power_bar.visible = false
		await get_tree().create_timer(1.2).timeout
		if is_inside_tree():
			_finish()


# ============================================================================================ bot

func _bot_aim() -> void:
	if t < 0.6:
		return
	if drill == "cabeceio":
		if cross_t > 1.42 + rng.randf_range(-0.12, 0.12):
			_press("a")
		return
	var r: Vector3 = reticle.global_position
	if drill == "passe":
		if Vector2(r.x - target_ring.global_position.x, r.z - target_ring.global_position.z).length() < 1.2 + (1.0 - skill) * 1.5 or t > 4.0:
			_press("a")
	elif (absf(r.z) > 2.6 and r.y < 2.2) or t > 4.0:
		_press("a")


func _bot_gk() -> void:
	if gk_pressed != "" or state != "flight_gk":
		return
	if t > shot_dur * (0.25 + (1.0 - skill) * 0.3):
		var right: bool = rng.randf() < 0.45 + skill * 0.45
		_press(gk_dir if right else ["left", "right", "up"][rng.randi_range(0, 2)])


# ============================================================================================ fim

func _finish() -> void:
	if state == "done":
		return
	state = "done"
	reticle.visible = false
	hint_label.text = ""
	var avg: float = 0.0
	for s: float in scores:
		avg += s
	avg = avg / float(scores.size()) if not scores.is_empty() else 0.0
	if PlayerCareer.is_active(c) and not PlayerCareer.training_done(c):
		finished_result = PlayerCareer.train(c, drill, avg)
	else:
		finished_result = {"drill": drill, "grade": TrainingGrades.grade(avg), "score10": snappedf(avg * 10.0, 0.1), "xp": 0,
			"attr": "", "trust": 0.0}
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.theme = UITheme.get_theme()
	ui.add_child(holder)
	var d: UIDialog = load("res://scripts/career/player/training_menu.gd").show_result(holder, finished_result)
	if not PlayerCareer.is_active(c):
		d.closed.connect(func(_i: int) -> void: SceneRouter.goto(GameState.MAIN_MENU))


func _quit() -> void:
	if state == "done":
		return
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.theme = UITheme.get_theme()
	ui.add_child(holder)
	var d: UIDialog = UIDialog.confirm(holder, "Sair do treino", "Sair agora? O treino não conta.", "Sair", "Continuar")
	d.closed.connect(func(i: int) -> void:
		if i == 0:
			SceneRouter.goto(PlayerCareer.ROUTES["training"] if PlayerCareer.is_active(c) else GameState.MAIN_MENU)
		else:
			holder.queue_free())
