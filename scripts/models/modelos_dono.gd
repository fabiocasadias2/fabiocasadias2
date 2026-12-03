class_name ModelosDono
extends RefCounted
## Os 5 modelos 3D do dono (docs/MODELOS_DO_DONO.md). Enquanto os arquivos `assets/jogadores_dono/jogador_N.glb` não
## chegam, cada modelo é um PLACEHOLDER do gerador procedural (`scripts/models/chargen/`) com aparência e seed
## próprias — assim a UI, a seleção de jogador e a partida já funcionam com "5 modelos distintos".
##
##   ModelosDono.COUNT                         5
##   ModelosDono.build(id, kit, lod)           PlayerAvatar pronto (placeholder; ver has_owner_file)
##   ModelosDono.appearance(id)                aparência do placeholder (dicionário do contrato + model_id)
##   ModelosDono.info(id)                      {id, name, nickname, has_file} (lê jogador_N.json se existir)
##   ModelosDono.has_owner_file(id)            true quando o .glb do dono existe
##   ModelosDono.model_for_player(pid, excluir) 1 + hash(pid) % 5, evitando o modelo do usuário (decisão do dono)
##
## PONTO DE TROCA: quando o importador/adaptador dos modelos do dono existir (retarget para os 19 ossos do contrato,
## LODs, troca de cor do uniforme), ele deve ser chamado em `build()` no lugar do placeholder quando
## `has_owner_file(id)` for true, devolvendo um nó compatível com PlayerAvatar (skeleton, rebuilt, get_pivot…).

const COUNT := 5
const DIR := "res://assets/jogadores_dono/"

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


static func file_path(id: int) -> String:
	return DIR + "jogador_%d.glb" % clamp_id(id)


static func has_owner_file(id: int) -> bool:
	return ResourceLoader.exists(file_path(id))


static func appearance(id: int, age: float = 22.0) -> Dictionary:
	var a: Dictionary = AvatarCatalog.normalized(PLACEHOLDERS[clamp_id(id) - 1])
	a["age"] = age
	a["model_id"] = clamp_id(id)
	return a


## Nome/apelido do modelo: do `jogador_N.json` do dono, se houver; senão um rótulo genérico.
static func info(id: int) -> Dictionary:
	var i: int = clamp_id(id)
	var d: Dictionary = {"id": i, "name": NAMES[i - 1], "nickname": "", "has_file": has_owner_file(i)}
	var jp: String = DIR + "jogador_%d.json" % i
	if FileAccess.file_exists(jp):
		var raw: Variant = JsonUtil.load_file(jp, {})
		if raw is Dictionary:
			d["name"] = str((raw as Dictionary).get("nome", (raw as Dictionary).get("name", d["name"])))
			d["nickname"] = str((raw as Dictionary).get("apelido", (raw as Dictionary).get("nickname", "")))
	return d


## Avatar do modelo `id` com o uniforme `kit`. Hoje sempre o placeholder procedural (ver PONTO DE TROCA acima).
static func build(id: int, kit: Dictionary = {}, lod: int = 0, age: float = 22.0) -> PlayerAvatar:
	var av := PlayerAvatar.new()
	av.name = "Modelo%d" % clamp_id(id)
	av.build(appearance(id, age), kit if not kit.is_empty() else AvatarCatalog.default_kit(), lod)
	av.set_meta("model_id", clamp_id(id))
	return av


## Modelo determinístico de qualquer jogador (decisão do dono); `exclude` (1..5) = modelo do usuário no time.
static func model_for_player(player_id: String, exclude: int = 0) -> int:
	var h: int = absi(RngUtil.hash32(player_id))
	if exclude < 1 or exclude > COUNT:
		return 1 + h % COUNT
	var m: int = 1 + h % (COUNT - 1)
	return m + 1 if m >= exclude else m
