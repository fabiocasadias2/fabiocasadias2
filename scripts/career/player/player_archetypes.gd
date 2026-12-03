class_name PlayerArchetypes
extends RefCounted
## Traços/arquétipos da criação do jogador (Carreira de Jogador, Agente 8).
## Cada arquétipo dá: uma característica REAL de `data/traits.json` (efeitos lidos pelo motor e pelo simulador via
## `Traits.modifier`), um viés de atributos na criação e um desconto no custo de evolução dos atributos-foco
## (tela UPGRADE). Goleiros só podem escolher os arquétipos de goleiro (e Equilibrado).
##   PlayerArchetypes.for_position("CA")            -> [{id, name, ...}]
##   PlayerArchetypes.apply(player, "finalizador")  -> aplica viés + característica
##   PlayerArchetypes.cost_factor(player, attr)     -> 0.85 nos atributos-foco, 1.0 nos demais

const FOCUS_DISCOUNT := 0.85

## id -> {name, description, trait, boosts {attr: +n}, focus [attrs], positions [] (vazio = todas de linha), gk (só goleiro)}
const ALL: Dictionary = {
	"equilibrado": {"name": "Equilibrado", "trait": "equilibrado", "positions": [], "gk": false, "any": true,
		"description": "Bom em tudo, sem pontos fracos. Evolui de forma uniforme.",
		"boosts": {"passe_curto": 2, "controle_bola": 2, "compostura": 2, "reacao": 2, "folego": 2},
		"focus": ["passe_curto", "controle_bola", "compostura", "reacao"]},
	"agil": {"name": "Ágil", "trait": "agil", "positions": [], "gk": false,
		"description": "Giros rápidos e mudanças de direção. Difícil de marcar no um contra um.",
		"boosts": {"agilidade": 7, "equilibrio": 5, "drible": 3, "reacao": 2},
		"focus": ["agilidade", "equilibrio", "drible", "reacao"]},
	"finalizador": {"name": "Finalizador", "trait": "finalizador", "positions": ["CA", "SA", "PD", "PE", "MEI"], "gk": false,
		"description": "Faro de gol: chutes mais precisos e fortes dentro e fora da área.",
		"boosts": {"finalizacao": 7, "forca_chute": 4, "posicionamento": 4, "compostura": 2},
		"focus": ["finalizacao", "forca_chute", "posicionamento", "chute_longe"]},
	"armador": {"name": "Armador", "trait": "armador", "positions": ["VOL", "MC", "MEI", "MD", "ME"], "gk": false,
		"description": "Enxerga o jogo: passes e enfiadas mais precisos.",
		"boosts": {"passe_curto": 6, "visao": 6, "passe_longo": 4},
		"focus": ["passe_curto", "passe_longo", "visao", "cruzamento"]},
	"muralha": {"name": "Muralha", "trait": "muralha", "positions": ["ZAG", "VOL", "LD", "LE", "ALD", "ALE"], "gk": false,
		"description": "Desarmes firmes, corpo forte e leitura de jogo para interceptar.",
		"boosts": {"marcacao": 6, "desarme": 6, "forca": 4, "interceptacao": 3, "cabeceio": 2},
		"focus": ["marcacao", "desarme", "interceptacao", "forca", "cabeceio"]},
	"velocista": {"name": "Velocista", "trait": "veloz", "positions": [], "gk": false,
		"description": "Arranque explosivo e velocidade máxima maior.",
		"boosts": {"velocidade": 7, "aceleracao": 7, "folego": 2},
		"focus": ["velocidade", "aceleracao", "folego"]},
	"tecnico": {"name": "Técnico", "trait": "driblador", "positions": [], "gk": false,
		"description": "Bola colada no pé: dribles mais eficientes e domínio refinado.",
		"boosts": {"drible": 7, "controle_bola": 6, "curva": 3}, "skill_moves": 1,
		"focus": ["drible", "controle_bola", "curva", "agilidade"]},
	"cabeceador": {"name": "Cabeceador", "trait": "cabeceador", "positions": [], "gk": false,
		"description": "Forte no jogo aéreo, no ataque e na defesa.",
		"boosts": {"cabeceio": 8, "impulsao": 6, "forca": 2},
		"focus": ["cabeceio", "impulsao", "forca"]},
	"cobrador": {"name": "Cobrador", "trait": "cobrador_falta", "positions": [], "gk": false,
		"description": "Especialista em bola parada: faltas com curva e precisão.",
		"boosts": {"cobranca_falta": 9, "curva": 6, "penalti": 3},
		"focus": ["cobranca_falta", "curva", "penalti", "chute_longe"]},
	"goleiro_reflexo": {"name": "Goleiro Reflexo", "trait": "paredao", "positions": ["GOL"], "gk": true,
		"description": "Reflexos rápidos e alcance maior embaixo das traves.",
		"boosts": {"gol_reflexo": 8, "gol_mergulho": 5, "reacao": 3},
		"focus": ["gol_reflexo", "gol_mergulho", "gol_manejo", "reacao"]},
	"goleiro_libero": {"name": "Goleiro Líbero", "trait": "goleiro_libero", "positions": ["GOL"], "gk": true,
		"description": "Sai do gol com coragem e joga com os pés como um zagueiro.",
		"boosts": {"gol_reposicao": 8, "passe_curto": 6, "velocidade": 4, "gol_posicionamento": 2},
		"focus": ["gol_reposicao", "gol_posicionamento", "passe_curto", "passe_longo"]},
}

const ORDER: Array[String] = ["equilibrado", "agil", "finalizador", "armador", "muralha", "velocista", "tecnico",
	"cabeceador", "cobrador", "goleiro_reflexo", "goleiro_libero"]


static func get_def(id: String) -> Dictionary:
	return ALL.get(id, {})


static func display_name(id: String) -> String:
	return str(ALL.get(id, {}).get("name", id.capitalize()))


## Arquétipos permitidos na posição (goleiro: só os de goleiro + Equilibrado).
static func for_position(pos: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var is_gk: bool = pos == "GOL"
	for id: String in ORDER:
		var d: Dictionary = ALL[id]
		var ok: bool = false
		if bool(d.get("any", false)):
			ok = true
		elif is_gk:
			ok = bool(d["gk"])
		elif not bool(d["gk"]):
			var ps: Array = d["positions"]
			ok = ps.is_empty() or pos in ps
		if ok:
			var e: Dictionary = d.duplicate(true)
			e["id"] = id
			out.append(e)
	return out


static func allowed(id: String, pos: String) -> bool:
	for d: Dictionary in for_position(pos):
		if str(d["id"]) == id:
			return true
	return false


## Aplica o viés de atributos e a característica do arquétipo (recalcula o overall).
static func apply(player: Dictionary, id: String) -> void:
	var d: Dictionary = ALL.get(id, ALL["equilibrado"])
	var attrs: Dictionary = player.get("attributes", {})
	for a: String in d["boosts"]:
		attrs[a] = clampi(int(attrs.get(a, 40)) + int(d["boosts"][a]), 10, Progression.attribute_cap(player, a))
	player["skill_moves"] = clampi(int(player.get("skill_moves", 2)) + int(d.get("skill_moves", 0)), 1, 5)
	player["archetype"] = id if ALL.has(id) else "equilibrado"
	var tid: String = str(d["trait"])
	if not tid in player.get("traits", []):
		Traits.add_trait(player, tid, true)
	Progression.refresh_derived(player)


static func focus_of(player: Dictionary) -> Array:
	return ALL.get(str(player.get("archetype", "")), {}).get("focus", [])


## Multiplicador de custo de evolução (desconto nos atributos-foco do arquétipo).
static func cost_factor(player: Dictionary, attr: String) -> float:
	return FOCUS_DISCOUNT if attr in focus_of(player) else 1.0


## Texto curto com os efeitos da característica (para a tela de criação).
static func effects_text(id: String) -> String:
	var d: Dictionary = ALL.get(id, {})
	var t: Dictionary = GameData.get_trait(str(d.get("trait", "")))
	var mods: Dictionary = t.get("modifiers", {})
	var parts: PackedStringArray = PackedStringArray()
	for k: String in mods:
		var m: float = float(mods[k])
		var pct: int = roundi((m - 1.0) * 100.0)
		if k in ["stamina_drain", "foul_risk", "injury_risk", "position_penalty"]:
			pct = -pct
		parts.append("%s %s%d%%" % [EFFECT_NAMES.get(k, k), "+" if pct >= 0 else "", pct])
	return ", ".join(parts)


const EFFECT_NAMES: Dictionary = {
	"shot_accuracy": "precisão do chute", "shot_power": "força do chute", "long_shot_accuracy": "chute de longe",
	"box_finishing": "finalização na área", "dribble_speed": "velocidade com bola", "dribble_control": "controle no drible",
	"skill_move_success": "dribles", "first_touch": "domínio", "agility_turn": "giro", "pass_accuracy": "passe",
	"through_pass_accuracy": "enfiada", "long_pass_accuracy": "lançamento", "cross_accuracy": "cruzamento",
	"sprint_speed": "velocidade", "acceleration": "aceleração", "stamina_drain": "economia de fôlego",
	"balance_contact": "equilíbrio no contato", "shoulder_charge": "trombada", "header_power": "força do cabeceio",
	"header_accuracy": "precisão do cabeceio", "jump_height": "impulsão", "free_kick_curve": "curva na falta",
	"free_kick_accuracy": "precisão na falta", "penalty_composure": "frieza no pênalti", "penalty_accuracy": "pênalti",
	"tackle_success": "desarme", "interception_range": "interceptação", "gk_reach": "alcance", "gk_reflex": "reflexo",
	"gk_handling": "encaixe", "gk_rush": "saída do gol", "injury_risk": "resistência a lesões", "xp_gain": "evolução",
	"position_penalty": "versatilidade", "slide_tackle_success": "carrinho", "foul_risk": "disciplina",
	"team_morale": "moral do time", "pressure_resistance": "pressão", "gk_dive_speed": "mergulho",
}
