class_name AppearanceIds
extends RefCounted
## Ids GENÉRICOS de aparência usados pelo gerador de elencos (Dados) e pelo criador de jogador (UI).
## O Modelador (AvatarCatalog / PlayerAvatar.build) deve implementar EXATAMENTE estes ids.
## Formato do Dictionary `appearance` (contrato, seção 5 da arquitetura):
##   { skin_tone: int 0..9, hair_style: id, hair_color: "#hex", face: id, eye_color: "#hex", brows: id,
##     beard: id ("nenhuma" = sem barba), nose: id, boots: id, boots_color: "#hex",
##     body_build: "magro"|"atletico"|"forte", height_cm: int, accessories: [id...] }
## Os ids de cor também vêm em `hair_color_id` / `eye_color_id` (opcionais, para a UI mostrar o nome).

## Tons de pele: índice 0 (muito clara) .. 9 (muito escura). Cores sugeridas para o material.
const SKIN_TONES: Array[String] = [
	"#f6dcc8", "#efc9ae", "#e3b493", "#d6a27e", "#c48a63", "#ad734d", "#93603e", "#7a4c30", "#5f3a25", "#45291b",
]

## Texturas de cabelo (o gerador escolhe a textura pela origem e depois o corte compatível).
const HAIR_TEXTURES: Array[String] = ["liso", "ondulado", "cacheado", "crespo"]

const HAIR_STYLES: Array[Dictionary] = [
	{"id": "careca", "name": "Careca"},
	{"id": "raspado", "name": "Raspado"},
	{"id": "militar", "name": "Militar"},
	{"id": "moicano", "name": "Moicano"},
	{"id": "topete", "name": "Topete"},
	{"id": "black_power", "name": "Black power"},
	{"id": "dreads", "name": "Dreads"},
	{"id": "trancas_nago", "name": "Tranças nagô"},
	{"id": "rabo_cavalo", "name": "Rabo de cavalo"},
	{"id": "coque_samurai", "name": "Coque samurai"},
	{"id": "cacheado_curto", "name": "Cacheado curto"},
	{"id": "liso_longo", "name": "Liso longo"},
	{"id": "franja", "name": "Franja"},
	{"id": "undercut", "name": "Undercut"},
	{"id": "descolorido", "name": "Descolorido"},
	{"id": "ondulado_medio", "name": "Ondulado médio"},
]

## Pesos de corte por textura de cabelo (usados pelo SquadGenerator).
const HAIR_STYLE_WEIGHTS: Dictionary = {
	"liso": {"careca": 2, "raspado": 7, "militar": 11, "moicano": 3, "topete": 10, "rabo_cavalo": 2, "coque_samurai": 4,
		"liso_longo": 5, "franja": 9, "undercut": 12, "descolorido": 3, "ondulado_medio": 6, "cacheado_curto": 1},
	"ondulado": {"careca": 2, "raspado": 6, "militar": 9, "moicano": 3, "topete": 9, "rabo_cavalo": 3, "coque_samurai": 5,
		"liso_longo": 3, "franja": 5, "undercut": 10, "descolorido": 3, "ondulado_medio": 14, "cacheado_curto": 3},
	"cacheado": {"careca": 2, "raspado": 7, "militar": 7, "moicano": 4, "topete": 4, "black_power": 3, "dreads": 2,
		"coque_samurai": 3, "undercut": 6, "descolorido": 4, "ondulado_medio": 6, "cacheado_curto": 16},
	"crespo": {"careca": 6, "raspado": 15, "militar": 7, "moicano": 5, "black_power": 6, "dreads": 7, "trancas_nago": 7,
		"descolorido": 6, "cacheado_curto": 6, "undercut": 4, "coque_samurai": 2},
}

const FACES: Array[Dictionary] = [
	{"id": "oval", "name": "Oval"},
	{"id": "redondo", "name": "Redondo"},
	{"id": "quadrado", "name": "Quadrado"},
	{"id": "fino", "name": "Fino"},
	{"id": "anguloso", "name": "Anguloso"},
	{"id": "largo", "name": "Largo"},
	{"id": "triangular", "name": "Triangular"},
	{"id": "longo", "name": "Longo"},
	{"id": "coracao", "name": "Coração"},
	{"id": "maxilar_forte", "name": "Maxilar forte"},
	{"id": "jovial", "name": "Jovial"},
	{"id": "marcante", "name": "Marcante"},
]

const BEARDS: Array[Dictionary] = [
	{"id": "nenhuma", "name": "Sem barba"},
	{"id": "rala", "name": "Rala"},
	{"id": "cavanhaque", "name": "Cavanhaque"},
	{"id": "bigode", "name": "Bigode"},
	{"id": "barba_curta", "name": "Barba curta"},
	{"id": "barba_cheia", "name": "Barba cheia"},
	{"id": "barba_lenhador", "name": "Barba de lenhador"},
	{"id": "costeletas", "name": "Costeletas"},
	{"id": "contorno", "name": "Contorno"},
]

const BROWS: Array[Dictionary] = [
	{"id": "fina", "name": "Fina"}, {"id": "media", "name": "Média"}, {"id": "grossa", "name": "Grossa"},
	{"id": "arqueada", "name": "Arqueada"}, {"id": "reta", "name": "Reta"},
]

const NOSES: Array[Dictionary] = [
	{"id": "pequeno", "name": "Pequeno"}, {"id": "medio", "name": "Médio"}, {"id": "largo", "name": "Largo"},
	{"id": "aquilino", "name": "Aquilino"}, {"id": "arrebitado", "name": "Arrebitado"}, {"id": "achatado", "name": "Achatado"},
]

## Chuteiras: id, nome e cor principal sugerida (boots_color pode variar).
const BOOTS: Array[Dictionary] = [
	{"id": "classica_preta", "name": "Clássica preta", "color": "#151515"},
	{"id": "velocidade_neon", "name": "Velocidade neon", "color": "#d7ff3a"},
	{"id": "controle_branca", "name": "Controle branca", "color": "#f2f2f2"},
	{"id": "precisao_azul", "name": "Precisão azul", "color": "#1f5fd1"},
	{"id": "forca_vermelha", "name": "Força vermelha", "color": "#d11f2a"},
	{"id": "dourada", "name": "Dourada", "color": "#d4af37"},
	{"id": "laranja_fogo", "name": "Laranja fogo", "color": "#ff6a13"},
	{"id": "verde_limao", "name": "Verde-limão", "color": "#7ed321"},
	{"id": "rosa_choque", "name": "Rosa-choque", "color": "#ff3fa4"},
	{"id": "prata", "name": "Prata", "color": "#c7ccd1"},
	{"id": "roxa_galaxia", "name": "Roxa galáxia", "color": "#6b2fbf"},
	{"id": "bicolor_retro", "name": "Bicolor retrô", "color": "#202a44"},
]

const HAIR_COLORS: Array[Dictionary] = [
	{"id": "preto", "name": "Preto", "hex": "#16110d"},
	{"id": "castanho_escuro", "name": "Castanho-escuro", "hex": "#3b2416"},
	{"id": "castanho", "name": "Castanho", "hex": "#5c3a21"},
	{"id": "castanho_claro", "name": "Castanho-claro", "hex": "#8a5a35"},
	{"id": "loiro", "name": "Loiro", "hex": "#c9a25a"},
	{"id": "loiro_claro", "name": "Loiro-claro", "hex": "#e3cb8f"},
	{"id": "ruivo", "name": "Ruivo", "hex": "#a4421f"},
	{"id": "grisalho", "name": "Grisalho", "hex": "#9a9a9a"},
	{"id": "platinado", "name": "Platinado", "hex": "#efe9d8"},
	{"id": "tingido_loiro", "name": "Tingido de loiro", "hex": "#d8b25c"},
	{"id": "tingido_azul", "name": "Tingido de azul", "hex": "#2c5fd6"},
	{"id": "tingido_vermelho", "name": "Tingido de vermelho", "hex": "#b3202d"},
]

const EYE_COLORS: Array[Dictionary] = [
	{"id": "castanho_escuro", "name": "Castanho-escuro", "hex": "#3a2314"},
	{"id": "castanho", "name": "Castanho", "hex": "#5e3b1d"},
	{"id": "mel", "name": "Mel", "hex": "#9a6b2c"},
	{"id": "verde", "name": "Verde", "hex": "#4f7b45"},
	{"id": "azul", "name": "Azul", "hex": "#4a78b5"},
	{"id": "cinza", "name": "Cinza", "hex": "#7c8791"},
]

const BODY_BUILDS: Array[String] = ["magro", "atletico", "forte"]

const ACCESSORIES: Array[Dictionary] = [
	{"id": "faixa", "name": "Faixa de cabelo"},
	{"id": "munhequeira", "name": "Munhequeira"},
	{"id": "caneleira_alta", "name": "Meião por cima do joelho"},
	{"id": "luvas_goleiro", "name": "Luvas de goleiro"},
	{"id": "tatuagem_braco", "name": "Tatuagem no braço"},
]


static func ids(list: Array) -> Array[String]:
	var out: Array[String] = []
	for e: Dictionary in list:
		out.append(str(e["id"]))
	return out


static func hair_color_hex(id: String) -> String:
	for e: Dictionary in HAIR_COLORS:
		if e["id"] == id:
			return str(e["hex"])
	return "#16110d"


static func eye_color_hex(id: String) -> String:
	for e: Dictionary in EYE_COLORS:
		if e["id"] == id:
			return str(e["hex"])
	return "#3a2314"


static func boot_color(id: String) -> String:
	for e: Dictionary in BOOTS:
		if e["id"] == id:
			return str(e["color"])
	return "#151515"


## Aparência padrão válida (usada como base pelo criador de jogador).
static func default_appearance() -> Dictionary:
	return {
		"skin_tone": 4, "hair_style": "militar", "hair_color": hair_color_hex("castanho_escuro"),
		"hair_color_id": "castanho_escuro", "face": "oval", "eye_color": eye_color_hex("castanho"),
		"eye_color_id": "castanho", "brows": "media", "beard": "nenhuma", "nose": "medio", "boots": "classica_preta",
		"boots_color": boot_color("classica_preta"), "body_build": "atletico", "height_cm": 180, "accessories": [],
	}


## true se todos os ids do Dictionary existem nos catálogos.
static func is_valid(app: Dictionary) -> bool:
	if int(app.get("skin_tone", -1)) < 0 or int(app.get("skin_tone", -1)) > 9:
		return false
	if not str(app.get("hair_style", "")) in ids(HAIR_STYLES):
		return false
	if not str(app.get("face", "")) in ids(FACES):
		return false
	if not str(app.get("beard", "")) in ids(BEARDS):
		return false
	if not str(app.get("boots", "")) in ids(BOOTS):
		return false
	if not str(app.get("brows", "")) in ids(BROWS) or not str(app.get("nose", "")) in ids(NOSES):
		return false
	if not str(app.get("body_build", "")) in BODY_BUILDS:
		return false
	for a: Variant in app.get("accessories", []):
		if not str(a) in ids(ACCESSORIES):
			return false
	return true
