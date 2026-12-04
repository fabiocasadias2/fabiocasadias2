class_name ModelosDono
extends RefCounted
## Os 5 modelos 3D do dono (docs/MODELOS_DO_DONO.md; guia para o dono em assets/jogadores_dono/LEIA-ME.md).
## Quando existe `assets/jogadores_dono/jogador_N.glb` (ou .gltf/.fbx), o modelo é importado e adaptado ao rig do
## contrato pelo OwnerModelAdapter (retarget, escala, orientação, LODs, cores do uniforme) UMA vez e compartilhado
## por todos os jogadores. Sem o arquivo (ou se ele falhar), cai no PLACEHOLDER do gerador procedural
## (`scripts/models/chargen/`), com aviso no log.
##
##   ModelosDono.COUNT                           5
##   ModelosDono.build(id, kit, lod)             PlayerAvatar pronto (modelo do dono ou placeholder)
##   ModelosDono.appearance(id)                  aparência do placeholder (dicionário do contrato + model_id)
##   ModelosDono.info(id)                        {id, name, nickname, has_file} (lê jogador_N.json)
##   ModelosDono.has_owner_file(id)              true quando o arquivo do dono existe
##   ModelosDono.owner_data(id)                  OwnerModelData (adaptação em cache; .ok = false se falhou)
##   ModelosDono.model_for_player(pid, excluir)  1 + hash(pid) % 5, evitando o modelo do usuário (decisão do dono)
##   ModelosDono.team_model(pid, user_pid, user_model)  modelo de um jogador do time do usuário (exclusividade)
##   ModelosDono.user_model_id()                 modelo escolhido pelo usuário (carreira/sessão), 0 = nenhum
##   ModelosDono.search_dir                      pasta dos arquivos (os testes apontam para tests/fixtures/…)

const COUNT := 5
const DIR := "res://assets/jogadores_dono/"
const EXTENSIONS: Array[String] = ["glb", "gltf", "fbx"]
## Pasta onde procurar os arquivos (padrão DIR). Testes/ferramentas trocam e chamam clear_cache().
static var search_dir: String = DIR
static var _cache: Dictionary = {}      # id -> OwnerModelData
static var _warned: Dictionary = {}

## Placeholders: 5 aparências bem diferentes entre si (tom de pele, cor do cabelo, barba, rosto, altura, seed).
const PLACEHOLDERS: Array[Dictionary] = [
	{"skin_tone": 2, "hair_color": "#2a1a10", "face": "oval", "beard": "nenhuma", "brows": "grossa", "nose": "medio",
		"body_build": "atletico", "height_cm": 180, "seed": 1101, "eye_color": "#5e3b1d", "boots_color": "#9d8fd6"},
	{"skin_tone": 6, "hair_color": "#120c08", "face": "quadrado", "beard": "rala", "brows": "media", "nose": "largo",
		"body_build": "forte", "height_cm": 184, "seed": 2207, "eye_color": "#3a2412", "boots_color": "#2bb7e8"},
	{"skin_tone": 0, "hair_color": "#c9a25a", "face": "fino", "beard": "nenhuma", "brows": "reta", "nose": "pequeno",
		"body_build": "magro", "height_cm": 176, "seed": 3313, "eye_color": "#3b6fa0", "boots_color": "#f2f2f2"},
	{"skin_tone": 8, "hair_color": "#0b0806", "face": "anguloso", "beard": "cavanhaque", "brows": "grossa",
		"nose": "achatado", "body_build": "atletico", "height_cm": 186, "seed": 4421, "eye_color": "#2c1a0e",
		"boots_color": "#ff6a13"},
	{"skin_tone": 4, "hair_color": "#3b2414", "face": "jovial", "beard": "barba_curta", "brows": "arqueada",
		"nose": "aquilino", "body_build": "atletico", "height_cm": 178, "seed": 5531, "eye_color": "#4a6a2c",
		"boots_color": "#1b1b1b"},
]
const NAMES: Array[String] = ["Modelo 1", "Modelo 2", "Modelo 3", "Modelo 4", "Modelo 5"]


static func clamp_id(id: int) -> int:
	return clampi(id, 1, COUNT)


## Subpasta com os modelos SEM esqueleto já processados offline (auto-rig, LODs, texturas, máscara do uniforme)
## por tools/modelos_dono/processar.py (Agente 3F). Tem prioridade sobre o arquivo do dono na pasta principal.
const PROCESSED_SUBDIR := "processados/"


## Caminho do arquivo do dono para o modelo `id` (o primeiro que existir entre glb/gltf/fbx); "" se não houver.
## Ordem: processados/jogador_N.glb (modelo sem esqueleto processado pelo auto-rig) → jogador_N.glb/.gltf/.fbx.
static func owner_file(id: int) -> String:
	var proc: String = search_dir + PROCESSED_SUBDIR + "jogador_%d.glb" % clamp_id(id)
	if ResourceLoader.exists(proc):
		return proc
	var base: String = search_dir + "jogador_%d." % clamp_id(id)
	for e: String in EXTENSIONS:
		if ResourceLoader.exists(base + e):
			return base + e
	return ""


static func file_path(id: int) -> String:
	var f: String = owner_file(id)
	return f if f != "" else search_dir + "jogador_%d.glb" % clamp_id(id)


static func has_owner_file(id: int) -> bool:
	return owner_file(id) != ""


static func clear_cache() -> void:
	_cache.clear()
	_warned.clear()


## Ajustes opcionais do dono (`jogador_N.json`): nome, apelido, escala, rotacao_y, ossos, materiais…
static func owner_json(id: int) -> Dictionary:
	var jp: String = search_dir + "jogador_%d.json" % clamp_id(id)
	if FileAccess.file_exists(jp):
		var raw: Variant = JsonUtil.load_file(jp, {})
		if raw is Dictionary:
			return raw
		push_warning("ModelosDono: %s não é um JSON válido (ignorado)" % jp)
	return {}


## Modelo do dono adaptado (cache). Devolve null se não houver arquivo; `.ok == false` se a adaptação falhou.
static func owner_data(id: int) -> OwnerModelData:
	var i: int = clamp_id(id)
	if _cache.has(i):
		return _cache[i]
	var path: String = owner_file(i)
	if path == "":
		return null
	var js: Dictionary = owner_json(i)
	var d: OwnerModelData = null
	var res: Resource = ResourceLoader.load(path)
	# a máscara fica ao lado do modelo (na pasta principal ou em processados/)
	var mask_path: String = path.get_base_dir() + "/" + str(js.get("mascara", js.get("mask", "jogador_%d_mascara.png" % i)))
	if not ResourceLoader.exists(mask_path):
		mask_path = search_dir + str(js.get("mascara", js.get("mask", "jogador_%d_mascara.png" % i)))
	var mask: Texture2D = load(mask_path) as Texture2D if ResourceLoader.exists(mask_path) else null
	if res is PackedScene:
		var root: Node = (res as PackedScene).instantiate()
		d = OwnerModelAdapter.adapt(root, {"source": path, "json": _adapter_json(js, path), "mask": mask, "model_id": i})
		root.free()
		if path.contains("/" + PROCESSED_SUBDIR):
			d.auto_rig_source = str(js.get("arquivo", "(sem esqueleto)"))
	else:
		d = OwnerModelData.new()
		d.model_id = i
		d.source = path
		d.fail("o Godot não conseguiu importar %s (veja os erros de importação; GLB/glTF é o formato preferido)" % path)
	_cache[i] = d
	if not d.ok:
		push_warning("ModelosDono: modelo %d (%s) NÃO pôde ser usado — usando o placeholder. Motivo: %s" % [i, path,
			"; ".join(d.errors)])
	else:
		print("ModelosDono: modelo %d carregado de %s (%d ms; %s; LOD %s tri)" % [i, path, d.adapt_ms, d.convention,
			str(d.lod_tris)])
		for w: String in d.warnings:
			push_warning("ModelosDono: modelo %d: %s" % [i, w])
	return d


## O processado (auto-rig) já vem normalizado (escala, orientação, origem): campos do JSON que mexem nisso foram
## aplicados offline e não podem ser aplicados de novo no import.
static func _adapter_json(js: Dictionary, path: String) -> Dictionary:
	if not path.contains("/" + PROCESSED_SUBDIR):
		return js
	var out: Dictionary = js.duplicate()
	for k: String in ["altura_m", "escala", "scale", "rotacao_y", "rotation_y", "ossos", "bones", "materiais",
			"materials"]:
		out.erase(k)
	# auto-rig (Meshy, tronco largo): braços 9° mais junto do corpo que a pose A do contrato, salvo ajuste no JSON
	if not out.has("aducao_bracos"):
		out["aducao_bracos"] = 9.0
	return out


## true quando o modelo `id` vai usar o arquivo do dono (existe e foi adaptado sem erro).
static func using_owner(id: int) -> bool:
	var d: OwnerModelData = owner_data(id)
	return d != null and d.ok


static func appearance(id: int, age: float = 22.0) -> Dictionary:
	var a: Dictionary = AvatarCatalog.normalized(PLACEHOLDERS[clamp_id(id) - 1])
	a["age"] = age
	a["model_id"] = clamp_id(id)
	return a


## Nome/apelido do modelo: do `jogador_N.json` do dono, se houver; senão um rótulo genérico.
static func info(id: int) -> Dictionary:
	var i: int = clamp_id(id)
	var d: Dictionary = {"id": i, "name": NAMES[i - 1], "nickname": "", "has_file": has_owner_file(i)}
	var raw: Dictionary = owner_json(i)
	if not raw.is_empty():
		d["name"] = str(raw.get("nome", raw.get("name", d["name"])))
		d["nickname"] = str(raw.get("apelido", raw.get("nickname", "")))
	return d


## Avatar do modelo `id` com o uniforme `kit`: o modelo do dono quando o arquivo existe e foi adaptado; senão o
## placeholder procedural (com aviso no log). `age` é só dado (não muda o visual).
static func build(id: int, kit: Dictionary = {}, lod: int = 0, age: float = 22.0) -> PlayerAvatar:
	var i: int = clamp_id(id)
	var av := PlayerAvatar.new()
	av.name = "Modelo%d" % i
	var k: Dictionary = kit if not kit.is_empty() else AvatarCatalog.default_kit()
	var d: OwnerModelData = owner_data(i) if has_owner_file(i) else null
	if d != null and d.ok:
		av.build_owner(d, k, lod, {"age": age, "model_id": i})
	else:
		av.build(appearance(i, age), k, lod)
	av.set_meta("model_id", i)
	return av


## Modelo do jogador `pid` quando o usuário (`user_pid`, modelo `user_model`) está no MESMO time: o usuário fica
## com o modelo dele e os colegas se distribuem entre os outros 4 (sem "clones" do protagonista).
## `user_model` <= 0 = sem exclusividade (ex.: partida rápida sem jogador do usuário).
static func team_model(pid: String, user_pid: String, user_model: int) -> int:
	if user_model < 1 or user_model > COUNT:
		return model_for_player(pid)
	if pid == user_pid and user_pid != "":
		return user_model
	return model_for_player(pid, user_model)


## Modelo escolhido pelo usuário (tela ESCOLHE O TEU JOGADOR): carreira de jogador, senão a sessão; 0 = nenhum.
static func user_model_id() -> int:
	var gs: Node = Engine.get_main_loop().root.get_node_or_null("GameState") if Engine.get_main_loop() is SceneTree else null
	if gs == null:
		return 0
	for src: Variant in [(gs.get("career") as Dictionary).get("player", {}) if gs.get("career") is Dictionary else {},
			(gs.get("session") as Dictionary).get("new_player", {}) if gs.get("session") is Dictionary else {}]:
		if src is Dictionary:
			var app: Variant = (src as Dictionary).get("appearance", {})
			if app is Dictionary and int((app as Dictionary).get("model_id", 0)) >= 1:
				return clamp_id(int((app as Dictionary)["model_id"]))
	return 0


## Modelo determinístico de qualquer jogador (decisão do dono); `exclude` (1..5) = modelo do usuário no time.
static func model_for_player(player_id: String, exclude: int = 0) -> int:
	var h: int = absi(RngUtil.hash32(player_id))
	if exclude < 1 or exclude > COUNT:
		return 1 + h % COUNT
	var m: int = 1 + h % (COUNT - 1)
	return m + 1 if m >= exclude else m
