class_name Consts
extends RefCounted
## Constantes globais do jogo (campo, posições, formações, listas de ações).
## Unidades em metros, Y para cima. Campo com centro na origem: X = comprimento, Z = largura.
## Gol do lado "esquerdo" em x = -HALF_LENGTH e do "direito" em x = +HALF_LENGTH.

# ---------------------------------------------------------------- Campo (seção 4 da arquitetura)
const PITCH_LENGTH := 105.0
const PITCH_WIDTH := 68.0
const HALF_LENGTH := 52.5
const HALF_WIDTH := 34.0
const GOAL_WIDTH := 7.32
const GOAL_HEIGHT := 2.44
const GOAL_DEPTH := 2.0
const POST_RADIUS := 0.06
const PENALTY_AREA_DEPTH := 16.5
const PENALTY_AREA_WIDTH := 40.32
const GOAL_AREA_DEPTH := 5.5
const GOAL_AREA_WIDTH := 18.32
const PENALTY_SPOT_DIST := 11.0
const PENALTY_ARC_RADIUS := 9.15
const CENTER_CIRCLE_RADIUS := 9.15
const CORNER_ARC_RADIUS := 1.0
const WALL_DISTANCE := 9.15
const LINE_WIDTH := 0.12
## Margem de grama fora das linhas (área do estádio até a arquibancada/placas).
const RUNOFF := 6.0

# ---------------------------------------------------------------- Bola / física
const BALL_RADIUS := 0.11
const BALL_MASS := 0.43
const GRAVITY := 9.81
const PHYSICS_HZ := 60

# ---------------------------------------------------------------- Jogadores
const PLAYER_HEIGHT := 1.80
const PLAYER_RADIUS := 0.35
const CHILD_HEIGHT := 1.20
const MAX_SUBS := 5

const POSITIONS: Array[String] = ["GOL", "LD", "ZAG", "LE", "ALD", "ALE", "VOL", "MC", "MEI", "MD", "ME", "PD", "PE", "SA", "CA"]
const POSITION_NAMES: Dictionary = {
	"GOL": "Goleiro", "LD": "Lateral-direito", "ZAG": "Zagueiro", "LE": "Lateral-esquerdo",
	"ALD": "Ala-direito", "ALE": "Ala-esquerdo", "VOL": "Volante", "MC": "Meio-campista",
	"MEI": "Meia-atacante", "MD": "Meia-direita", "ME": "Meia-esquerda", "PD": "Ponta-direita",
	"PE": "Ponta-esquerda", "SA": "Segundo atacante", "CA": "Centroavante",
}

const ATTRIBUTES: Array[String] = [
	"velocidade", "aceleracao", "agilidade", "equilibrio", "forca", "folego", "impulsao", "reacao",
	"controle_bola", "drible", "passe_curto", "passe_longo", "cruzamento", "visao", "finalizacao",
	"forca_chute", "chute_longe", "curva", "cobranca_falta", "penalti", "cabeceio", "marcacao",
	"desarme", "carrinho", "interceptacao", "posicionamento", "compostura", "agressividade",
	"gol_reflexo", "gol_mergulho", "gol_manejo", "gol_posicionamento", "gol_reposicao",
]

const SKILL_GESTURES: Array[String] = [
	"pedalada", "elastico", "chapeu", "caneta", "roleta", "corte", "arrancada", "lambreta", "finta_corpo", "puxada",
]
const SKILL_GESTURE_NAMES: Dictionary = {
	"pedalada": "Pedalada", "elastico": "Elástico", "chapeu": "Chapéu", "caneta": "Caneta",
	"roleta": "Roleta", "corte": "Corte seco", "arrancada": "Arrancada", "lambreta": "Lambreta",
	"finta_corpo": "Finta de corpo", "puxada": "Puxada",
}

## Modos de câmera selecionáveis (Agente 6 acrescentou "treinador" e "espectador"; ver CameraRig).
const CAMERA_MODES: Array[String] = ["primeira_pessoa", "terceira_pessoa", "tv", "atras_do_jogador", "aerea", "dinamica",
	"treinador", "espectador"]
const CAMERA_MODE_NAMES: Dictionary = {
	"primeira_pessoa": "Primeira pessoa", "terceira_pessoa": "Terceira pessoa", "tv": "Transmissão (TV)",
	"atras_do_jogador": "Atrás do jogador", "aerea": "Alta / tática", "dinamica": "Dinâmica",
	"treinador": "Visão do treinador", "espectador": "Espectador (automática)",
}

const DIFFICULTIES: Array[String] = ["amador", "semi", "profissional", "classe_mundial", "lenda"]
const DIFFICULTY_NAMES: Dictionary = {
	"amador": "Amador", "semi": "Semiprofissional", "profissional": "Profissional",
	"classe_mundial": "Classe Mundial", "lenda": "Lenda",
}

const MATCH_EVENT_TYPES: Array[String] = [
	"goal", "own_goal", "assist", "yellow", "red", "foul", "penalty_awarded", "penalty_scored",
	"penalty_missed", "corner", "free_kick", "offside", "sub", "injury", "save", "half_time", "full_time",
]

const GAME_MODES: Array[String] = ["none", "quick_match", "career_player", "career_manager", "training"]

const KIT_PATTERNS: Array[String] = ["liso", "listras_verticais", "listras_horizontais", "faixa_diagonal", "meio_a_meio", "aros"]

# ---------------------------------------------------------------- Formações
## Posições-base de cada formação para um time que ATACA PARA +X, no próprio campo, em metros:
## Vector2(x, z) com x em [-52.5, 0] e z em [-34, 34]. Para quem olha para +X (Y para cima),
## +Z é o lado DIREITO (por isso LD/MD/PD ficam com z > 0). Ordem = escalação (11).
## Para o time que ataca para -X, use `mirror_x(pos)`.
const FORMATIONS: Dictionary = {
	"4-4-2": [
		["GOL", Vector2(-50.0, 0.0)],
		["LD", Vector2(-36.0, 22.0)], ["ZAG", Vector2(-40.0, 7.0)], ["ZAG", Vector2(-40.0, -7.0)], ["LE", Vector2(-36.0, -22.0)],
		["MD", Vector2(-20.0, 22.0)], ["MC", Vector2(-24.0, 7.0)], ["MC", Vector2(-24.0, -7.0)], ["ME", Vector2(-20.0, -22.0)],
		["CA", Vector2(-6.0, 6.0)], ["CA", Vector2(-6.0, -6.0)],
	],
	"4-3-3": [
		["GOL", Vector2(-50.0, 0.0)],
		["LD", Vector2(-36.0, 22.0)], ["ZAG", Vector2(-40.0, 7.0)], ["ZAG", Vector2(-40.0, -7.0)], ["LE", Vector2(-36.0, -22.0)],
		["VOL", Vector2(-28.0, 0.0)], ["MC", Vector2(-20.0, 10.0)], ["MC", Vector2(-20.0, -10.0)],
		["PD", Vector2(-8.0, 22.0)], ["CA", Vector2(-4.0, 0.0)], ["PE", Vector2(-8.0, -22.0)],
	],
	"4-2-3-1": [
		["GOL", Vector2(-50.0, 0.0)],
		["LD", Vector2(-36.0, 22.0)], ["ZAG", Vector2(-40.0, 7.0)], ["ZAG", Vector2(-40.0, -7.0)], ["LE", Vector2(-36.0, -22.0)],
		["VOL", Vector2(-27.0, 7.0)], ["VOL", Vector2(-27.0, -7.0)],
		["MD", Vector2(-14.0, 20.0)], ["MEI", Vector2(-14.0, 0.0)], ["ME", Vector2(-14.0, -20.0)],
		["CA", Vector2(-4.0, 0.0)],
	],
	"3-5-2": [
		["GOL", Vector2(-50.0, 0.0)],
		["ZAG", Vector2(-40.0, 12.0)], ["ZAG", Vector2(-41.0, 0.0)], ["ZAG", Vector2(-40.0, -12.0)],
		["ALD", Vector2(-22.0, 26.0)], ["VOL", Vector2(-28.0, 0.0)], ["MC", Vector2(-20.0, 9.0)], ["MC", Vector2(-20.0, -9.0)], ["ALE", Vector2(-22.0, -26.0)],
		["CA", Vector2(-6.0, 6.0)], ["CA", Vector2(-6.0, -6.0)],
	],
	"5-3-2": [
		["GOL", Vector2(-50.0, 0.0)],
		["ALD", Vector2(-34.0, 26.0)], ["ZAG", Vector2(-41.0, 12.0)], ["ZAG", Vector2(-42.0, 0.0)], ["ZAG", Vector2(-41.0, -12.0)], ["ALE", Vector2(-34.0, -26.0)],
		["MC", Vector2(-22.0, 12.0)], ["VOL", Vector2(-26.0, 0.0)], ["MC", Vector2(-22.0, -12.0)],
		["CA", Vector2(-6.0, 6.0)], ["CA", Vector2(-6.0, -6.0)],
	],
	"4-1-2-1-2": [
		["GOL", Vector2(-50.0, 0.0)],
		["LD", Vector2(-36.0, 22.0)], ["ZAG", Vector2(-40.0, 7.0)], ["ZAG", Vector2(-40.0, -7.0)], ["LE", Vector2(-36.0, -22.0)],
		["VOL", Vector2(-29.0, 0.0)], ["MC", Vector2(-21.0, 12.0)], ["MC", Vector2(-21.0, -12.0)], ["MEI", Vector2(-13.0, 0.0)],
		["CA", Vector2(-5.0, 6.0)], ["CA", Vector2(-5.0, -6.0)],
	],
}
const DEFAULT_FORMATION := "4-4-2"


static func formation_names() -> Array:
	return FORMATIONS.keys()


## Lista de {role: String, pos: Vector2} para a formação (ataca para +X). Formação desconhecida => 4-4-2.
static func formation_slots(formation: String) -> Array[Dictionary]:
	var raw: Array = FORMATIONS.get(formation, FORMATIONS[DEFAULT_FORMATION])
	var out: Array[Dictionary] = []
	for entry: Array in raw:
		out.append({"role": entry[0], "pos": entry[1]})
	return out


## Converte posição 2D do campo (x, z) em Vector3 no chão.
static func to_world(p: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


## Espelha para o time que ataca para -X.
static func mirror_x(p: Vector2) -> Vector2:
	return Vector2(-p.x, -p.y)


## Centro do gol em que o time que ataca na direção `attack_dir` (+1/-1) marca.
static func goal_center(attack_dir: int) -> Vector3:
	return Vector3(HALF_LENGTH * signf(attack_dir), 0.0, 0.0)


static func is_inside_pitch(p: Vector3, margin: float = 0.0) -> bool:
	return absf(p.x) <= HALF_LENGTH + margin and absf(p.z) <= HALF_WIDTH + margin


## true se o ponto está dentro da grande área do gol em x = sign * 52.5.
static func in_penalty_area(p: Vector3, goal_sign: int) -> bool:
	var dx: float = HALF_LENGTH - p.x * signf(goal_sign)
	return dx >= 0.0 and dx <= PENALTY_AREA_DEPTH and absf(p.z) <= PENALTY_AREA_WIDTH * 0.5


static func penalty_spot(goal_sign: int) -> Vector3:
	return Vector3((HALF_LENGTH - PENALTY_SPOT_DIST) * signf(goal_sign), 0.0, 0.0)
