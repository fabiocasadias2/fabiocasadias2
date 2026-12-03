class_name CareerUpgrade
extends RefCounted
## Sessão da tela UPGRADE (tela_6) da Carreira de Jogador (Agente 8). Trabalha numa CÓPIA do jogador: os pontos
## comprados ficam pendentes até MELHORAR (commit); RESETAR desfaz; AUTO distribui o XP priorizando os atributos-foco
## do arquétipo. Respeita Progression (custo crescente, teto por idade, potencial) e o desconto do arquétipo.
##   var up := CareerUpgrade.new(player)       # player = PlayerData do world (única fonte)
##   up.add("CHU")  -> bool                    # +1 no atributo mais barato/baixo do grupo
##   up.reset(); up.auto(); up.commit()        # commit grava no player original
## Grupos (cartões): CHU, VEL, PAS, DRI, DEF, FÍS (linha) ou REF, MER, MAN, POS, REP, FÍS (goleiro).

const GROUPS: Dictionary = {
	"CHU": ["finalizacao", "forca_chute", "chute_longe", "posicionamento", "penalti", "cobranca_falta", "curva"],
	"VEL": ["velocidade", "aceleracao", "agilidade"],
	"PAS": ["passe_curto", "passe_longo", "visao", "cruzamento"],
	"DRI": ["drible", "controle_bola", "equilibrio", "reacao", "compostura"],
	"DEF": ["marcacao", "desarme", "interceptacao", "carrinho"],
	"FÍS": ["forca", "folego", "impulsao", "cabeceio", "agressividade"],
}
const GK_GROUPS: Dictionary = {
	"REF": ["gol_reflexo", "reacao"],
	"MER": ["gol_mergulho", "agilidade"],
	"MAN": ["gol_manejo", "compostura"],
	"POS": ["gol_posicionamento"],
	"REP": ["gol_reposicao", "passe_curto", "passe_longo"],
	"FÍS": ["impulsao", "forca", "velocidade", "folego"],
}
const GROUP_NAMES: Dictionary = {"CHU": "Chute", "VEL": "Velocidade", "PAS": "Passe", "DRI": "Drible", "DEF": "Defesa",
	"FÍS": "Físico", "REF": "Reflexo", "MER": "Mergulho", "MAN": "Manejo", "POS": "Posicionamento", "REP": "Reposição"}
const GROUP_ICONS: Dictionary = {"CHU": "ball", "VEL": "bolt", "PAS": "swap", "DRI": "person", "DEF": "shield", "FÍS": "stopwatch",
	"REF": "bolt", "MER": "down", "MAN": "check", "POS": "field", "REP": "swap"}

var original: Dictionary
var work: Dictionary
var pending: int = 0
var spent: int = 0
var history: Array = []


func _init(player: Dictionary) -> void:
	original = player
	work = player.duplicate(true)


static func groups_for(player: Dictionary) -> Dictionary:
	return GK_GROUPS if str(player.get("position", "")) == "GOL" else GROUPS


func group_ids() -> Array:
	return groups_for(work).keys()


## Custo do próximo ponto de um atributo (Progression × desconto do arquétipo).
static func cost_of(player: Dictionary, attr: String) -> int:
	return maxi(roundi(float(Progression.attribute_cost(player, attr)) * PlayerArchetypes.cost_factor(player, attr)), 1)


## {ok, cost, reason} para +1 no atributo (mesmas regras do Progression.can_upgrade com o custo do arquétipo).
static func check(player: Dictionary, attr: String) -> Dictionary:
	var c: Dictionary = Progression.can_upgrade(player, attr)
	var cost: int = cost_of(player, attr)
	if not bool(c["ok"]) and str(c["reason"]) != "XP insuficiente":
		return {"ok": false, "cost": cost, "reason": c["reason"]}
	if int(player.get("xp", 0)) < cost:
		return {"ok": false, "cost": cost, "reason": "XP insuficiente"}
	return {"ok": true, "cost": cost, "reason": ""}


## Compra +1 no atributo (cópia de trabalho). true se aplicou.
func add_attr(attr: String) -> bool:
	var c: Dictionary = check(work, attr)
	if not bool(c["ok"]):
		return false
	work["xp"] = int(work.get("xp", 0)) - int(c["cost"])
	var attrs: Dictionary = work["attributes"]
	attrs[attr] = int(attrs[attr]) + 1
	Progression.refresh_derived(work)
	pending += 1
	spent += int(c["cost"])
	history.append(attr)
	return true


## Atributo do grupo que o próximo ponto compra (o mais baixo entre os que podem subir; empate = mais barato).
func next_attr(group: String) -> String:
	var best: String = ""
	var bv: float = 1e9
	for a: Variant in groups_for(work).get(group, []):
		var k: String = str(a)
		var c: Dictionary = check(work, k)
		if not bool(c["ok"]) and str(c["reason"]) != "XP insuficiente":
			continue
		var v: float = float(work["attributes"].get(k, 40)) * 1000.0 + float(c["cost"])
		if v < bv:
			bv = v
			best = k
	return best


func add(group: String) -> bool:
	var a: String = next_attr(group)
	return a != "" and add_attr(a)


## Informações do cartão: {id, name, value (média), max, cost, ok, reason, focus (bool)}.
func group_info(group: String) -> Dictionary:
	var attrs: Array = groups_for(work).get(group, [])
	var s: float = 0.0
	var mx: float = 0.0
	var focus: bool = false
	var fl: Array = PlayerArchetypes.focus_of(work)
	for a: Variant in attrs:
		s += float(work["attributes"].get(str(a), 40))
		mx += float(Progression.attribute_cap(work, str(a)))
		if str(a) in fl:
			focus = true
	var n: float = maxf(float(attrs.size()), 1.0)
	var nxt: String = next_attr(group)
	var c: Dictionary = check(work, nxt) if nxt != "" else {"ok": false, "cost": 0, "reason": "Potencial atingido"}
	return {"id": group, "name": GROUP_NAMES.get(group, group), "value": roundi(s / n), "max": roundi(mx / n),
		"cost": int(c["cost"]), "ok": bool(c["ok"]), "reason": str(c["reason"]), "attr": nxt, "focus": focus,
		"icon": GROUP_ICONS.get(group, "star")}


## Valores dos grupos (para o radar).
func radar_values() -> Array:
	var out: Array = []
	for g: Variant in group_ids():
		out.append(int(group_info(str(g))["value"]))
	return out


func reset() -> void:
	work = original.duplicate(true)
	pending = 0
	spent = 0
	history.clear()


## Distribui o XP: atributos-foco do arquétipo primeiro (custo/benefício), depois os recomendados da posição.
func auto(max_points: int = 300) -> int:
	var n: int = 0
	var fl: Array = PlayerArchetypes.focus_of(work)
	var w: Dictionary = Ratings.weights_for(str(work.get("position", "MC")))
	while n < max_points:
		var best: String = ""
		var bv: float = -1.0
		for a: String in w:
			var c: Dictionary = check(work, a)
			if not bool(c["ok"]):
				continue
			var val: float = (float(w[a]) + (0.06 if a in fl else 0.0)) / float(c["cost"])
			if val > bv:
				bv = val
				best = a
		if best == "" or not add_attr(best):
			break
		n += 1
	return n


## Grava a cópia de trabalho no jogador original (mesmo Dictionary do world). Retorna os pontos aplicados.
func commit() -> int:
	var n: int = pending
	if n == 0:
		return 0
	original["attributes"] = work["attributes"].duplicate()
	original["xp"] = int(work.get("xp", 0))
	Progression.refresh_derived(original)
	var ct: Dictionary = original.get("career_totals", {})
	ct["upgrades"] = int(ct.get("upgrades", 0)) + n
	original["career_totals"] = ct
	work = original.duplicate(true)
	pending = 0
	spent = 0
	history.clear()
	return n
