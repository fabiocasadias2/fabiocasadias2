extends Node
## Settings — configurações persistidas em user://settings.cfg (autoload "Settings").
##
## Acesso:
##   Settings.get_value("camera", "fov")          -> Variant
##   Settings.set_value("graphics", "preset", "alto")  (emite `changed`, aplica gráficos/áudio, NÃO salva)
##   Settings.save()
##   Settings.camera.fov                          (cada seção também é um Dictionary público;
##                                                a seção "match" fica em Settings.match_settings)
##   Settings.configure_light(sol)                (ajusta sombras de uma DirectionalLight3D ao preset)
## Ao mudar `graphics/preset` para um preset conhecido, as chaves gráficas são sobrescritas pelos
## valores do preset. Mudar uma chave gráfica individual troca o preset para "personalizado".

signal changed(section: String, key: String)
signal graphics_applied

const CONFIG_PATH := "user://settings.cfg"
const SECTIONS: Array[String] = ["graphics", "camera", "controls", "audio", "match", "game"]

const PRESETS: Dictionary = {
	"baixo": {
		"render_scale": 0.6, "shadows": 0, "msaa": 0, "fxaa": false, "crowd_density": 0.3,
		"grass_detail": 0, "fps_limit": 30, "lod_bias": 0.5, "post_fx": false,
	},
	"medio": {
		"render_scale": 0.8, "shadows": 1, "msaa": 0, "fxaa": true, "crowd_density": 0.6,
		"grass_detail": 1, "fps_limit": 60, "lod_bias": 1.0, "post_fx": false,
	},
	"alto": {
		"render_scale": 1.0, "shadows": 2, "msaa": 2, "fxaa": false, "crowd_density": 0.85,
		"grass_detail": 2, "fps_limit": 60, "lod_bias": 1.5, "post_fx": true,
	},
	"ultra": {
		"render_scale": 1.0, "shadows": 2, "msaa": 4, "fxaa": false, "crowd_density": 1.0,
		"grass_detail": 2, "fps_limit": 0, "lod_bias": 2.0, "post_fx": true,
	},
}
const PRESET_NAMES: Array[String] = ["baixo", "medio", "alto", "ultra", "personalizado"]
## Chaves gráficas controladas pelos presets (mudar uma delas => "personalizado").
const PRESET_KEYS: Array[String] = [
	"render_scale", "shadows", "msaa", "fxaa", "crowd_density", "grass_detail", "fps_limit", "lod_bias", "post_fx",
]
## Tamanho do atlas de sombra direcional por nível de `shadows` (0 = sem sombras).
const SHADOW_SIZES: Array[int] = [0, 1024, 2048]
## Distância máxima de sombra por nível.
const SHADOW_DISTANCES: Array[float] = [0.0, 45.0, 80.0]

## Caminho do arquivo (pode ser trocado em testes ANTES de chamar load_from_disk/save).
var config_path: String = CONFIG_PATH
var is_mobile: bool = false

var graphics: Dictionary = {}
var camera: Dictionary = {}
var controls: Dictionary = {}
var audio: Dictionary = {}
## Seção "match" (o nome `match` é palavra reservada do GDScript).
var match_settings: Dictionary = {}
var game: Dictionary = {}

var _batch_depth: int = 0


func _init() -> void:
	is_mobile = OS.has_feature("mobile") or OS.get_name() in ["Android", "iOS"]
	_reset_to_defaults()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_from_disk()
	apply_graphics()
	# idioma da UI (tr() + assets/i18n/ui.csv): sem isto o Godot usa o idioma do sistema
	TranslationServer.set_locale(str(game.get("language", "pt_BR")))


## Valores padrão de todas as seções. `mobile` escolhe o preset inicial ("medio" no celular).
func defaults(mobile: bool = is_mobile) -> Dictionary:
	var preset_name: String = "medio" if mobile else "alto"
	var g: Dictionary = (PRESETS[preset_name] as Dictionary).duplicate()
	g["preset"] = preset_name
	g["vsync"] = true
	g["show_fps"] = false
	return {
		"graphics": g,
		"camera": {
			"mode": "primeira_pessoa", "fov": 80.0, "anti_nausea": true, "head_bob": 0.3,
			"sensitivity": 1.0, "invert_y": false, "vignette_on_sprint": true, "horizon_lock": true,
			"smoothing": 0.5, "height_offset": 0.0, "distance": 6.0,
			# Agente 6 (câmera): sensibilidade por eixo (multiplica `sensitivity`), assistência de olhar para a bola
			# (jogador de linha / goleiro), vinheta (intensidade), ponto central, limite de giro (graus/s, anti-enjoo)
			# e duração das transições (s).
			"sensitivity_x": 1.0, "sensitivity_y": 1.0, "ball_assist": 0.5, "gk_assist": 0.8, "vignette": 0.6,
			"center_dot": false, "max_turn_speed": 200.0, "transition_time": 0.6,
		},
		"controls": {
			"scheme": "auto", "hud_opacity": 0.7, "hud_scale": 1.0, "joystick_side": "esquerda",
			"vibration": true, "auto_switch": true, "assisted_pass": true, "assisted_shot": true,
			"deadzone": 0.2, "charge_time": 1.0,
			# Agente 7 (UI): radar/minimapa no HUD, dicas de botão no HUD de controle e posições dos botões do HUD de
			# toque editadas pelo jogador ({ação: [x, y]} normalizado 0..1 na tela; vazio = layout padrão).
			"radar": true, "button_hints": true, "touch_layout": {},
		},
		"audio": {"master": 0.9, "music": 0.6, "sfx": 0.8, "crowd": 0.8, "commentary": 0.8},
		"match": {
			"half_minutes": 5.0, "extra_time": false, "extra_half_minutes": 2.5, "penalties": true,
			"difficulty": "semi", "weather": "limpo", "time_of_day": "tarde",
		},
		"game": {"language": "pt_BR", "subtitles": true},
	}


func _reset_to_defaults() -> void:
	var d: Dictionary = defaults()
	graphics = d["graphics"]
	camera = d["camera"]
	controls = d["controls"]
	audio = d["audio"]
	match_settings = d["match"]
	game = d["game"]


func reset_to_defaults() -> void:
	_reset_to_defaults()
	for section: String in SECTIONS:
		changed.emit(section, "")
	apply_graphics()


## Dicionário de uma seção (referência viva — prefira set_value para alterar).
func get_section(section: String) -> Dictionary:
	match section:
		"graphics": return graphics
		"camera": return camera
		"controls": return controls
		"audio": return audio
		"match": return match_settings
		"game": return game
	return {}


func has_value(section: String, key: String) -> bool:
	return get_section(section).has(key)


func get_value(section: String, key: String, fallback: Variant = null) -> Variant:
	var s: Dictionary = get_section(section)
	if s.has(key):
		return s[key]
	return fallback


func set_value(section: String, key: String, value: Variant) -> void:
	if not section in SECTIONS:
		push_warning("Settings: seção desconhecida '%s'" % section)
		return
	var s: Dictionary = get_section(section)
	if s.has(key):
		value = _coerce(s[key], value)
	if s.has(key) and s[key] == value:
		return
	s[key] = value
	if section == "graphics":
		if key == "preset" and PRESETS.has(value):
			for k: String in (PRESETS[value] as Dictionary).keys():
				s[k] = PRESETS[value][k]
		elif key in PRESET_KEYS:
			s["preset"] = "personalizado"
		apply_graphics()
	changed.emit(section, key)


## Mantém o tipo do valor padrão (ex.: slider manda float para chave int).
func _coerce(old: Variant, value: Variant) -> Variant:
	match typeof(old):
		TYPE_INT:
			if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_BOOL:
				return int(value)
		TYPE_FLOAT:
			if typeof(value) == TYPE_INT:
				return float(value)
		TYPE_BOOL:
			if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
				return value != 0
	return value


func save() -> bool:
	var cfg := ConfigFile.new()
	for section: String in SECTIONS:
		var s: Dictionary = get_section(section)
		for key: String in s.keys():
			cfg.set_value(section, key, s[key])
	var err: Error = cfg.save(config_path)
	if err != OK:
		push_warning("Settings: falha ao salvar %s (erro %d)" % [config_path, err])
		return false
	return true


## Carrega do disco por cima dos padrões. Retorna false se o arquivo não existir/for inválido.
func load_from_disk() -> bool:
	_reset_to_defaults()
	if not FileAccess.file_exists(config_path):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(config_path) != OK:
		push_warning("Settings: arquivo de configurações inválido, usando padrões")
		return false
	for section: String in SECTIONS:
		if not cfg.has_section(section):
			continue
		var s: Dictionary = get_section(section)
		for key: String in cfg.get_section_keys(section):
			var v: Variant = cfg.get_value(section, key)
			if s.has(key):
				if typeof(v) != typeof(s[key]) and not (typeof(v) in [TYPE_INT, TYPE_FLOAT] and typeof(s[key]) in [TYPE_INT, TYPE_FLOAT, TYPE_BOOL]):
					continue
				v = _coerce(s[key], v)
			s[key] = v
	for section: String in SECTIONS:
		changed.emit(section, "")
	return true


# ---------------------------------------------------------------------------------------------
# Gráficos

func render_scale() -> float:
	return clampf(float(graphics.get("render_scale", 1.0)), 0.5, 1.0)


func shadow_level() -> int:
	return clampi(int(graphics.get("shadows", 1)), 0, 2)


func shadows_enabled() -> bool:
	return shadow_level() > 0


## Aplica as configurações gráficas na viewport raiz e no RenderingServer.
func apply_graphics() -> void:
	if not is_inside_tree():
		return
	var vp: Viewport = get_tree().root
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = render_scale()
	match int(graphics.get("msaa", 0)):
		2: vp.msaa_3d = Viewport.MSAA_2X
		4: vp.msaa_3d = Viewport.MSAA_4X
		8: vp.msaa_3d = Viewport.MSAA_8X
		_: vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if bool(graphics.get("fxaa", false)) else Viewport.SCREEN_SPACE_AA_DISABLED
	vp.mesh_lod_threshold = clampf(2.0 / maxf(float(graphics.get("lod_bias", 1.0)), 0.1), 0.0, 8.0)
	var lvl: int = shadow_level()
	if lvl > 0:
		RenderingServer.directional_shadow_atlas_set_size(SHADOW_SIZES[lvl], true)
		vp.positional_shadow_atlas_size = 1024 * lvl
		RenderingServer.directional_soft_shadow_filter_set_quality(
			RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW if lvl >= 2 else RenderingServer.SHADOW_QUALITY_HARD)
	else:
		vp.positional_shadow_atlas_size = 0
	Engine.max_fps = maxi(int(graphics.get("fps_limit", 60)), 0)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if bool(graphics.get("vsync", true)) else DisplayServer.VSYNC_DISABLED)
	# Atualiza luzes direcionais já existentes no grupo "sun".
	for n: Node in get_tree().get_nodes_in_group("sun"):
		if n is DirectionalLight3D:
			configure_light(n as DirectionalLight3D)
	graphics_applied.emit()


## Configura uma DirectionalLight3D conforme o nível de sombra. Também a coloca no grupo "sun"
## para ser reconfigurada quando o preset mudar.
func configure_light(light: DirectionalLight3D) -> void:
	if not light.is_in_group("sun"):
		light.add_to_group("sun")
	var lvl: int = shadow_level()
	light.shadow_enabled = lvl > 0
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if lvl <= 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_max_distance = SHADOW_DISTANCES[lvl] if lvl > 0 else 40.0
	light.shadow_blur = 1.0


## Aplica `post_fx` num Environment (glow + ajuste de cor baratos). Sem SSAO/SSR/SDFGI (mobile).
## Não altera o tonemapper (fica a cargo de quem monta a iluminação da cena).
func configure_environment(env: Environment) -> void:
	var fx: bool = bool(graphics.get("post_fx", false))
	env.glow_enabled = fx
	env.glow_intensity = 0.5
	env.glow_bloom = 0.03
	env.adjustment_enabled = fx
	env.adjustment_saturation = 1.1
	env.adjustment_contrast = 1.05
	env.ssao_enabled = false
	env.ssr_enabled = false
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = false


## Volume linear 0..1 de um barramento (master/music/sfx/crowd/commentary).
func volume(bus_key: String) -> float:
	return clampf(float(audio.get(bus_key, 1.0)), 0.0, 1.0)
