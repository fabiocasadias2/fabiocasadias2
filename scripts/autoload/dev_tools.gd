extends Node
## DevTools — ferramentas de desenvolvimento (autoload "DevTools"). INATIVO sem argumentos.
## Ativado por argumentos de usuário (depois de `--` na linha de comando):
##   --shot=<arquivo.png>        salva captura da viewport (caminho absoluto ou relativo ao projeto)
##   --shot-delay=<segundos>     espera antes da 1ª captura (padrão 2.0)
##   --shot-frames=<N>           número de capturas (padrão 1). N>1 => arquivo_000.png, _001...
##   --shot-interval=<segundos>  intervalo entre capturas (padrão 0.5)
##   --shot-payload=<json>       dados repassados a SceneRouter.payload; chaves especiais:
##                                 "mode", "pending_match", "career", "return_scene", "session"
##                                 vão para o GameState; "settings": {secao: {chave: valor}} aplica no Settings
##   --quit-after-secs=<s>       encerra o jogo depois de s segundos (segurança)
## Usado por tools/screenshot.sh.

var shot_path: String = ""
var shot_delay: float = 2.0
var shot_frames: int = 1
var shot_interval: float = 0.5
var active: bool = false
var args: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	args = parse_user_args(OS.get_cmdline_user_args())
	if args.has("shot-payload"):
		_apply_payload(str(args["shot-payload"]))
	if args.has("quit-after-secs"):
		var secs: float = float(args["quit-after-secs"])
		get_tree().create_timer(maxf(secs, 0.1), true, false, true).timeout.connect(func() -> void: SceneRouter.quit_game(0))
	if args.has("shot"):
		active = true
		shot_path = _resolve_path(str(args["shot"]))
		shot_delay = float(args.get("shot-delay", 2.0))
		shot_frames = maxi(int(args.get("shot-frames", 1)), 1)
		shot_interval = maxf(float(args.get("shot-interval", 0.5)), 0.0)
		_run_shots.call_deferred()


## "--chave=valor" -> {chave: valor}; "--flag" -> {flag: true}.
static func parse_user_args(user_args: PackedStringArray) -> Dictionary:
	var out: Dictionary = {}
	for a: String in user_args:
		if not a.begins_with("--"):
			continue
		var body: String = a.substr(2)
		var eq: int = body.find("=")
		if eq == -1:
			out[body] = true
		else:
			out[body.substr(0, eq)] = body.substr(eq + 1)
	return out


func _resolve_path(p: String) -> String:
	if p.begins_with("res://") or p.begins_with("user://"):
		return ProjectSettings.globalize_path(p)
	if p.is_absolute_path():
		return p
	return ProjectSettings.globalize_path("res://").path_join(p)


func _apply_payload(text: String) -> void:
	var data: Variant = JsonUtil.parse(text, null, "--shot-payload")
	if not (data is Dictionary):
		push_warning("DevTools: --shot-payload não é um objeto JSON")
		return
	apply_payload(JsonUtil.normalize_numbers(data))


## Aplica um payload de teste: vira SceneRouter.payload e preenche GameState/Settings (ver topo).
## Também usado pelo smoke test (tests/smoke_payloads.json).
func apply_payload(d: Dictionary) -> void:
	SceneRouter.payload = d
	if d.has("mode"):
		GameState.mode = str(d["mode"])
	if d.get("pending_match") is Dictionary:
		GameState.pending_match = d["pending_match"]
	if d.get("career") is Dictionary:
		GameState.career = d["career"]
	if d.has("return_scene"):
		GameState.return_scene = str(d["return_scene"])
	if d.get("session") is Dictionary:
		GameState.session = d["session"]
	if d.get("settings") is Dictionary:
		for section: Variant in (d["settings"] as Dictionary).keys():
			var sec: Variant = d["settings"][section]
			if sec is Dictionary:
				for key: Variant in (sec as Dictionary).keys():
					Settings.set_value(str(section), str(key), sec[key])


func _run_shots() -> void:
	await get_tree().create_timer(shot_delay, true, false, true).timeout
	for i: int in shot_frames:
		await RenderingServer.frame_post_draw
		var path: String = shot_path
		if shot_frames > 1:
			path = "%s_%03d.%s" % [shot_path.get_basename(), i, shot_path.get_extension()]
		save_screenshot(path)
		if i < shot_frames - 1:
			await get_tree().create_timer(shot_interval, true, false, true).timeout
	SceneRouter.quit_game(0)


## Salva a imagem da viewport raiz em PNG. Retorna true se conseguiu.
func save_screenshot(path: String) -> bool:
	var tex: ViewportTexture = get_viewport().get_texture()
	var img: Image = tex.get_image() if tex else null
	if img == null or img.is_empty():
		push_warning("DevTools: viewport sem imagem (rodando headless?)")
		return false
	var dir: String = path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var err: Error = img.save_png(path)
	print("[DevTools] captura salva: %s (%dx%d) erro=%d" % [path, img.get_width(), img.get_height(), err])
	return err == OK
