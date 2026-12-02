class_name AvatarCatalog
extends RefCounted
## Catálogos de aparência (nomes em PT-BR) usados pelo criador de jogador (UI), pelo gerador de elencos (Dados)
## e pelo PlayerAvatar. Os ids são EXATAMENTE os de `AppearanceIds` (scripts/data/appearance_ids.gd).
##
##   AvatarCatalog.HAIR_STYLES           -> [{id, name}]   (16 cortes)
##   AvatarCatalog.list("faces")         -> [{id, name}]   (categorias: hair_styles, faces, beards, brows, noses,
##                                                          boots, hair_colors, eye_colors, skin_tones, accessories,
##                                                          body_builds)
##   AvatarCatalog.display_name("beards", "cavanhaque")  -> "Cavanhaque"
##   AvatarCatalog.make_preview(app, kit, {"focus": "head"})  -> SubViewport pronto (ver abaixo)

const HAIR_STYLES: Array[Dictionary] = AppearanceIds.HAIR_STYLES
const FACES: Array[Dictionary] = AppearanceIds.FACES
const BEARDS: Array[Dictionary] = AppearanceIds.BEARDS
const BROWS: Array[Dictionary] = AppearanceIds.BROWS
const NOSES: Array[Dictionary] = AppearanceIds.NOSES
const BOOTS: Array[Dictionary] = AppearanceIds.BOOTS
const HAIR_COLORS: Array[Dictionary] = AppearanceIds.HAIR_COLORS
const EYE_COLORS: Array[Dictionary] = AppearanceIds.EYE_COLORS
const SKIN_TONES: Array[String] = AppearanceIds.SKIN_TONES
const ACCESSORIES: Array[Dictionary] = AppearanceIds.ACCESSORIES
const BODY_BUILDS: Array[Dictionary] = [
	{"id": "magro", "name": "Magro"}, {"id": "atletico", "name": "Atlético"}, {"id": "forte", "name": "Forte"},
]
const SKIN_TONE_NAMES: Array[String] = [
	"Muito clara", "Clara", "Clara rosada", "Média clara", "Morena clara", "Morena", "Morena escura",
	"Escura", "Muito escura", "Retinta",
]

## Pesos de blend shape por formato de rosto (nomes das shapes em assets/models/player/body_lod*.res).
const FACE_SHAPES: Dictionary = {
	"oval": {},
	"redondo": {"cheeks_full": 1.0, "face_narrow": -0.4, "chin_point": -0.4, "face_long": -0.3},
	"quadrado": {"jaw_wide": 0.9, "chin_point": -0.6, "cheekbones": 0.3},
	"fino": {"face_narrow": 1.0, "cheeks_full": -0.6, "chin_point": 0.3},
	"anguloso": {"cheekbones": 1.0, "cheeks_full": -0.8, "jaw_wide": 0.4, "brow_ridge": 0.5},
	"largo": {"face_narrow": -0.9, "jaw_wide": 0.5, "cheeks_full": 0.4},
	"triangular": {"jaw_wide": 0.8, "face_narrow": 0.5, "chin_point": -0.3},
	"longo": {"face_long": 1.0, "face_narrow": 0.4},
	"coracao": {"chin_point": 1.0, "cheekbones": 0.6, "face_narrow": -0.2},
	"maxilar_forte": {"jaw_wide": 1.0, "chin_point": -0.4, "brow_ridge": 0.6, "face_long": 0.2},
	"jovial": {"cheeks_full": 0.6, "chin_point": 0.4, "face_long": -0.4, "brow_ridge": -0.4},
	"marcante": {"brow_ridge": 1.0, "cheekbones": 0.8, "jaw_wide": 0.5, "nose_hook": 0.3},
}
const NOSE_SHAPES: Dictionary = {
	"pequeno": {"nose_big": -0.6},
	"medio": {},
	"largo": {"nose_wide": 1.0, "nose_big": 0.2},
	"aquilino": {"nose_hook": 1.0, "nose_big": 0.3},
	"arrebitado": {"nose_up": 1.0, "nose_big": -0.2},
	"achatado": {"nose_flat": 1.0, "nose_wide": 0.5},
}
const BROW_INDEX: Dictionary = {"fina": 0, "media": 1, "grossa": 2, "arqueada": 3, "reta": 4}
const BEARD_INDEX: Dictionary = {
	"nenhuma": 0, "rala": 1, "cavanhaque": 2, "bigode": 3, "barba_curta": 4, "barba_cheia": 5,
	"barba_lenhador": 6, "costeletas": 7, "contorno": 8,
}
## Chuteiras: cor (padrão), cor de detalhe, padrão de pintura (0 liso, 1 faixa lateral, 2 degradê, 3 respingos,
## 4 cano bicolor, 5 bico/ponta) e travas ("redondas", "laminas", "mistas", "society").
const BOOT_STYLES: Dictionary = {
	"classica_preta": {"accent": "#f2f2f2", "pattern": 1, "studs": "redondas", "stud_color": "#d0d0d0"},
	"velocidade_neon": {"accent": "#1b1b1b", "pattern": 2, "studs": "laminas", "stud_color": "#1b1b1b"},
	"controle_branca": {"accent": "#2a6cf0", "pattern": 5, "studs": "mistas", "stud_color": "#cfcfcf"},
	"precisao_azul": {"accent": "#ffffff", "pattern": 1, "studs": "laminas", "stud_color": "#ffffff"},
	"forca_vermelha": {"accent": "#111111", "pattern": 4, "studs": "redondas", "stud_color": "#111111"},
	"dourada": {"accent": "#4a3200", "pattern": 3, "studs": "mistas", "stud_color": "#f5e08a"},
	"laranja_fogo": {"accent": "#ffd23a", "pattern": 2, "studs": "laminas", "stud_color": "#ffd23a"},
	"verde_limao": {"accent": "#0e3d12", "pattern": 5, "studs": "society", "stud_color": "#0e3d12"},
	"rosa_choque": {"accent": "#ffffff", "pattern": 3, "studs": "laminas", "stud_color": "#ffffff"},
	"prata": {"accent": "#2b2b2b", "pattern": 2, "studs": "redondas", "stud_color": "#8a8f94"},
	"roxa_galaxia": {"accent": "#38e1ff", "pattern": 3, "studs": "mistas", "stud_color": "#38e1ff"},
	"bicolor_retro": {"accent": "#f0e6d0", "pattern": 4, "studs": "redondas", "stud_color": "#f0e6d0"},
}
## Padrões de camisa (data/teams.json: kit_pattern) -> índice do shader.
const KIT_PATTERNS: Dictionary = {
	"liso": 0, "listras_verticais": 1, "listras_horizontais": 2, "faixa_diagonal": 3, "meio_a_meio": 4, "aros": 5,
	"terno": 6, "casual": 7, "arbitro": 8, "simples": 9,
}
const KIT_PATTERN_NAMES: Dictionary = {
	"liso": "Liso", "listras_verticais": "Listras verticais", "listras_horizontais": "Listras horizontais",
	"faixa_diagonal": "Faixa diagonal", "meio_a_meio": "Meio a meio", "aros": "Aros",
}


static func list(category: String) -> Array:
	match category:
		"hair_styles":
			return HAIR_STYLES
		"faces":
			return FACES
		"beards":
			return BEARDS
		"brows":
			return BROWS
		"noses":
			return NOSES
		"boots":
			return BOOTS
		"hair_colors":
			return HAIR_COLORS
		"eye_colors":
			return EYE_COLORS
		"accessories":
			return ACCESSORIES
		"body_builds":
			return BODY_BUILDS
		"skin_tones":
			var out: Array = []
			for i: int in SKIN_TONES.size():
				out.append({"id": i, "name": SKIN_TONE_NAMES[i], "hex": SKIN_TONES[i]})
			return out
	return []


static func categories() -> Array[String]:
	return ["hair_styles", "hair_colors", "faces", "eye_colors", "brows", "noses", "beards", "skin_tones",
		"body_builds", "boots", "accessories"]


static func ids(category: String) -> Array:
	var out: Array = []
	for e: Dictionary in list(category):
		out.append(e["id"])
	return out


static func display_name(category: String, id: Variant) -> String:
	for e: Dictionary in list(category):
		if str(e["id"]) == str(id):
			return str(e["name"])
	return str(id)


static func boot_style(id: String) -> Dictionary:
	var base: Dictionary = BOOT_STYLES.get(id, BOOT_STYLES["classica_preta"])
	var d: Dictionary = base.duplicate()
	d["color"] = AppearanceIds.boot_color(id)
	return d


## Aparência completa e válida a partir de uma parcial (preenche com o padrão).
static func normalized(app: Dictionary) -> Dictionary:
	var d: Dictionary = AppearanceIds.default_appearance()
	for k: Variant in app:
		d[k] = app[k]
	if not str(d["hair_style"]) in ids("hair_styles"):
		d["hair_style"] = "militar"
	if not str(d["face"]) in ids("faces"):
		d["face"] = "oval"
	if not str(d["beard"]) in ids("beards"):
		d["beard"] = "nenhuma"
	if not str(d["boots"]) in ids("boots"):
		d["boots"] = "classica_preta"
	if not str(d["brows"]) in ids("brows"):
		d["brows"] = "media"
	if not str(d["nose"]) in ids("noses"):
		d["nose"] = "medio"
	d["skin_tone"] = clampi(int(d["skin_tone"]), 0, 9)
	return d


## Kit padrão (contrato: {primary, secondary, accent, pattern, number, name, is_goalkeeper}).
static func default_kit() -> Dictionary:
	return {"primary": "#c8102e", "secondary": "#ffffff", "accent": "#111111", "pattern": "liso", "number": 10,
		"name": "", "is_goalkeeper": false, "captain": false}


## Kit a partir de um time de data/teams.json (`GameData.get_team(id)`); goleiro usa cores alternativas.
static func kit_from_team(team: Dictionary, number: int = 10, player_name: String = "", goalkeeper: bool = false,
		away: bool = false) -> Dictionary:
	var c: Dictionary = team.get("colors", {})
	var p: String = str(c.get("primary", "#c8102e"))
	var s: String = str(c.get("secondary", "#ffffff"))
	var a: String = str(c.get("accent", "#111111"))
	if away:
		var t: String = p
		p = s
		s = t
	var k: Dictionary = {"primary": p, "secondary": s, "accent": a, "pattern": str(team.get("kit_pattern", "liso")),
		"number": number, "name": player_name, "is_goalkeeper": goalkeeper, "captain": false}
	if goalkeeper:
		k = goalkeeper_kit(k)
	return k


## Uniforme de goleiro: cor contrastante, manga longa, luvas.
static func goalkeeper_kit(field_kit: Dictionary) -> Dictionary:
	var options: Array[String] = ["#1f9e4a", "#f2c200", "#ff6a13", "#6b2fbf", "#1b1b1b", "#2bb7e8"]
	var base := Color(str(field_kit.get("primary", "#ffffff")))
	var best: String = options[0]
	var best_d: float = -1.0
	for o: String in options:
		var c := Color(o)
		var d: float = absf(c.r - base.r) + absf(c.g - base.g) + absf(c.b - base.b)
		if d > best_d:
			best_d = d
			best = o
	var k: Dictionary = field_kit.duplicate()
	k["primary"] = best
	k["secondary"] = "#111111"
	k["accent"] = "#f5f5f5"
	k["pattern"] = "liso"
	k["is_goalkeeper"] = true
	return k


## Pré-visualização para o criador de jogador: devolve um SubViewport (adicione-o num SubViewportContainer)
## com um PlayerAvatar iluminado e uma câmera. opts: {focus: "body"|"head"|"boots", size: Vector2i,
## rotate: bool (gira devagar), age: float, transparent: bool}.
## Para atualizar depois: `AvatarCatalog.update_preview(vp, app, kit)`.
static func make_preview(app: Dictionary, kit: Dictionary = {}, opts: Dictionary = {}) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = "AvatarPreview"
	vp.size = opts.get("size", Vector2i(512, 640))
	vp.own_world_3d = true
	vp.transparent_bg = bool(opts.get("transparent", true))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var root := AvatarPreviewRoot.new()
	root.name = "PreviewRoot"
	root.focus = str(opts.get("focus", "body"))
	root.auto_rotate = bool(opts.get("rotate", true))
	vp.add_child(root)
	root.setup(app, kit if not kit.is_empty() else default_kit(), float(opts.get("age", app.get("age", 22))))
	return vp


static func update_preview(vp: SubViewport, app: Dictionary, kit: Dictionary = {}) -> void:
	var root: AvatarPreviewRoot = vp.get_node_or_null("PreviewRoot") as AvatarPreviewRoot
	if root:
		root.setup(app, kit if not kit.is_empty() else default_kit(), float(app.get("age", root.age)))
