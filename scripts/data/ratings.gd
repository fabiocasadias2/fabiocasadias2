class_name Ratings
extends RefCounted
## Overall por posição, valor de mercado, salário e potencial.
## Moeda do jogo: euro (€). Valores de mercado arredondados para 2 algarismos significativos.

## Pesos dos atributos por posição (somam ~1). Atributos ausentes têm peso 0.
const POSITION_WEIGHTS: Dictionary = {
	"GOL": {"gol_reflexo": 0.22, "gol_mergulho": 0.21, "gol_manejo": 0.18, "gol_posicionamento": 0.20,
		"gol_reposicao": 0.08, "reacao": 0.08, "impulsao": 0.03},
	"ZAG": {"marcacao": 0.16, "desarme": 0.16, "carrinho": 0.10, "interceptacao": 0.12, "cabeceio": 0.12, "forca": 0.10,
		"reacao": 0.05, "velocidade": 0.04, "compostura": 0.04, "passe_curto": 0.05, "impulsao": 0.03, "agressividade": 0.03},
	"LD": {"velocidade": 0.10, "aceleracao": 0.07, "folego": 0.08, "cruzamento": 0.12, "marcacao": 0.10, "desarme": 0.12,
		"interceptacao": 0.10, "passe_curto": 0.08, "controle_bola": 0.07, "drible": 0.04, "reacao": 0.06, "carrinho": 0.06},
	"ALD": {"velocidade": 0.10, "aceleracao": 0.08, "folego": 0.10, "cruzamento": 0.14, "drible": 0.08, "controle_bola": 0.08,
		"passe_curto": 0.10, "marcacao": 0.07, "desarme": 0.07, "interceptacao": 0.08, "reacao": 0.06, "agilidade": 0.04},
	"VOL": {"interceptacao": 0.14, "desarme": 0.13, "marcacao": 0.10, "passe_curto": 0.14, "passe_longo": 0.10, "folego": 0.07,
		"forca": 0.07, "controle_bola": 0.07, "reacao": 0.07, "visao": 0.04, "agressividade": 0.04, "compostura": 0.03},
	"MC": {"passe_curto": 0.17, "passe_longo": 0.13, "visao": 0.13, "controle_bola": 0.14, "drible": 0.07, "reacao": 0.07,
		"folego": 0.06, "interceptacao": 0.06, "chute_longe": 0.05, "compostura": 0.06, "desarme": 0.03, "posicionamento": 0.03},
	"MEI": {"passe_curto": 0.15, "visao": 0.15, "controle_bola": 0.15, "drible": 0.12, "posicionamento": 0.08, "chute_longe": 0.07,
		"finalizacao": 0.07, "agilidade": 0.05, "reacao": 0.07, "compostura": 0.05, "curva": 0.04},
	"MD": {"cruzamento": 0.12, "drible": 0.12, "controle_bola": 0.12, "passe_curto": 0.12, "velocidade": 0.09, "aceleracao": 0.09,
		"visao": 0.07, "folego": 0.07, "reacao": 0.06, "posicionamento": 0.05, "agilidade": 0.05, "finalizacao": 0.04},
	"PD": {"velocidade": 0.11, "aceleracao": 0.11, "drible": 0.15, "controle_bola": 0.14, "finalizacao": 0.10, "cruzamento": 0.07,
		"agilidade": 0.07, "passe_curto": 0.07, "posicionamento": 0.07, "reacao": 0.06, "chute_longe": 0.03, "curva": 0.02},
	"SA": {"finalizacao": 0.14, "posicionamento": 0.12, "controle_bola": 0.13, "drible": 0.11, "passe_curto": 0.10, "visao": 0.08,
		"reacao": 0.08, "aceleracao": 0.07, "chute_longe": 0.06, "agilidade": 0.05, "compostura": 0.06},
	"CA": {"finalizacao": 0.20, "posicionamento": 0.14, "cabeceio": 0.10, "forca_chute": 0.10, "controle_bola": 0.10, "reacao": 0.08,
		"aceleracao": 0.07, "velocidade": 0.05, "forca": 0.05, "compostura": 0.06, "chute_longe": 0.03, "drible": 0.02},
}
## Posições espelhadas usam os pesos da posição-base.
const POSITION_ALIAS: Dictionary = {"LE": "LD", "ALE": "ALD", "ME": "MD", "PE": "PD"}

const GROUP_OF: Dictionary = {
	"GOL": "GK", "LD": "DEF", "ZAG": "DEF", "LE": "DEF", "ALD": "DEF", "ALE": "DEF",
	"VOL": "MID", "MC": "MID", "MEI": "MID", "MD": "MID", "ME": "MID",
	"PD": "ATT", "PE": "ATT", "SA": "ATT", "CA": "ATT",
}

## Penalidade de overall jogando fora de posição (de -> para). Sem entrada = 14 (ou 30 se envolve goleiro).
const POSITION_PENALTY: Dictionary = {
	"LD": {"LE": 4, "ALD": 1, "ALE": 5, "ZAG": 6, "MD": 6, "VOL": 9},
	"LE": {"LD": 4, "ALE": 1, "ALD": 5, "ZAG": 6, "ME": 6, "VOL": 9},
	"ALD": {"LD": 2, "MD": 3, "ALE": 4, "LE": 6, "PD": 7},
	"ALE": {"LE": 2, "ME": 3, "ALD": 4, "LD": 6, "PE": 7},
	"ZAG": {"VOL": 6, "LD": 7, "LE": 7},
	"VOL": {"MC": 3, "ZAG": 7, "MEI": 9},
	"MC": {"VOL": 3, "MEI": 4, "MD": 6, "ME": 6},
	"MEI": {"MC": 4, "SA": 4, "MD": 6, "ME": 6, "PD": 7, "PE": 7},
	"MD": {"PD": 3, "ME": 4, "ALD": 4, "MC": 6, "MEI": 6},
	"ME": {"PE": 3, "MD": 4, "ALE": 4, "MC": 6, "MEI": 6},
	"PD": {"MD": 3, "PE": 4, "SA": 6, "MEI": 7, "CA": 8},
	"PE": {"ME": 3, "PD": 4, "SA": 6, "MEI": 7, "CA": 8},
	"SA": {"CA": 3, "MEI": 4, "PD": 6, "PE": 6},
	"CA": {"SA": 3, "PD": 8, "PE": 8},
}


static func weights_for(pos: String) -> Dictionary:
	var p: String = POSITION_ALIAS.get(pos, pos)
	return POSITION_WEIGHTS.get(p, POSITION_WEIGHTS["MC"])


static func position_group(pos: String) -> String:
	return GROUP_OF.get(pos, "MID")


## Overall (0–99) dos atributos para a posição.
static func overall(attrs: Dictionary, pos: String) -> int:
	var w: Dictionary = weights_for(pos)
	var total: float = 0.0
	var wsum: float = 0.0
	for k: String in w:
		var wt: float = w[k]
		total += float(attrs.get(k, 40)) * wt
		wsum += wt
	if wsum <= 0.0:
		return 40
	return clampi(roundi(total / wsum), 1, 99)


## Penalidade (pontos de overall) de jogar `pos` sendo da posição `natural`.
static func position_penalty(natural: String, pos: String) -> int:
	if natural == pos:
		return 0
	if natural == "GOL" or pos == "GOL":
		return 30
	var row: Dictionary = POSITION_PENALTY.get(natural, {})
	return int(row.get(pos, 14))


## Overall de um PlayerData jogando em `pos` (considera alt_positions e a característica Polivalente).
static func overall_at(player: Dictionary, pos: String) -> int:
	var natural: String = str(player.get("position", "MC"))
	var base: int = int(player.get("overall", 50))
	if pos == natural:
		return base
	var attrs: Dictionary = player.get("attributes", {})
	var raw: int = overall(attrs, pos) if not attrs.is_empty() else base
	if pos in player.get("alt_positions", []):
		return mini(raw, base)
	var pen: float = float(position_penalty(natural, pos))
	pen *= Traits.modifier(player, "position_penalty")
	return maxi(1, mini(raw, base) - roundi(pen * 0.5))


## As `n` posições em que os atributos rendem mais (para alt_positions).
static func best_positions(attrs: Dictionary, n: int = 3) -> Array[String]:
	var scored: Array = []
	for pos: String in Consts.POSITIONS:
		scored.append([overall(attrs, pos), pos])
	scored.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array[String] = []
	for i: int in mini(n, scored.size()):
		out.append(str(scored[i][1]))
	return out


## Valor de mercado em euros.
##   overall 90 ≈ €110 mi, 80 ≈ €18 mi, 70 ≈ €3 mi, 60 ≈ €500 mil, 50 ≈ €80 mil (ajustado por idade, posição e liga).
static func market_value(ovr: int, age: int, potential: int, league_prestige: int = 3, pos: String = "MC") -> int:
	var v: float = 3.0e6 * exp(0.18 * float(ovr - 70))
	var af: float = 1.0
	if age <= 21:
		af = 1.0 + clampf(float(potential - ovr) * 0.045, 0.0, 1.2) * (1.0 - float(maxi(age - 17, 0)) * 0.12)
	elif age <= 28:
		af = 1.0 + clampf(float(potential - ovr) * 0.02, 0.0, 0.3)
	else:
		af = [0.85, 0.7, 0.55, 0.42, 0.3, 0.22, 0.16, 0.12, 0.1][mini(age - 29, 8)]
	var pf: float = {"GK": 0.7, "DEF": 0.85, "MID": 1.0, "ATT": 1.1}.get(position_group(pos), 1.0)
	if pos == "MEI" or pos == "PD" or pos == "PE":
		pf = 1.05
	var lf: float = [0.45, 0.45, 0.6, 0.8, 1.0, 1.15][clampi(league_prestige, 0, 5)]
	return round_money(v * af * pf * lf)


## Salário SEMANAL em euros. `wage_factor` vem da liga (Inglaterra 1.8, Brasil 0.6, Nigéria 0.08...).
static func wage(ovr: int, age: int, wage_factor: float = 1.0, team_prestige: int = 3) -> int:
	var w: float = 1000.0 * exp(0.16 * float(ovr - 60)) * wage_factor
	w *= 0.85 + 0.075 * float(clampi(team_prestige, 1, 5))
	if age < 20:
		w *= 0.55
	elif age > 32:
		w *= 0.85
	return maxi(int(round_money(w)), 150)


## Potencial a partir da idade e do overall atual. `talent` 0..1 (sorte/joia): define o teto.
static func potential_for(rng: RandomNumberGenerator, age: int, ovr: int, talent: float = -1.0) -> int:
	if talent < 0.0:
		talent = rng.randf()
	var growth: float = 0.0
	if age <= 17:
		growth = lerpf(6.0, 26.0, talent)
	elif age <= 20:
		growth = lerpf(4.0, 20.0, talent) * (1.0 - float(age - 18) * 0.15)
	elif age <= 23:
		growth = lerpf(1.0, 11.0, talent) * (1.0 - float(age - 21) * 0.25)
	elif age <= 26:
		growth = lerpf(0.0, 4.0, talent)
	return clampi(ovr + roundi(growth), ovr, 95)


## Arredonda para 2 algarismos significativos (valores "de mercado").
static func round_money(v: float) -> int:
	if v <= 0.0:
		return 0
	var mag: float = pow(10.0, floorf(log(v) / log(10.0)) - 1.0)
	return int(roundf(v / mag) * mag)


## "€ 12,5 mi", "€ 850 mil", "€ 9.000".
static func format_money(v: int) -> String:
	if v >= 1_000_000:
		var m: float = float(v) / 1.0e6
		var s: String = ("%.1f" % m) if m < 100.0 else ("%d" % roundi(m))
		return "€ %s mi" % s.replace(".", ",").trim_suffix(",0")
	if v >= 10_000:
		return "€ %d mil" % roundi(float(v) / 1000.0)
	var t: String = str(v)
	if v >= 1000:
		t = "%d.%03d" % [v / 1000, v % 1000]
	return "€ " + t


## Força de um conjunto de jogadores (11 titulares): ataque, meio, defesa e overall médio.
static func team_strength(players: Array) -> Dictionary:
	var att: float = 0.0
	var mid: float = 0.0
	var dfn: float = 0.0
	var na: float = 0.0
	var nm: float = 0.0
	var nd: float = 0.0
	var total: float = 0.0
	for p: Variant in players:
		if not p is Dictionary:
			continue
		var d: Dictionary = p
		var o: float = float(d.get("overall", 50))
		total += o
		match position_group(str(d.get("position", "MC"))):
			"ATT":
				att += o
				na += 1.0
			"MID":
				mid += o
				nm += 1.0
				att += o * 0.5
				na += 0.5
				dfn += o * 0.4
				nd += 0.4
			"DEF":
				dfn += o
				nd += 1.0
			"GK":
				dfn += o * 1.5
				nd += 1.5
	var n: float = maxf(float(players.size()), 1.0)
	var avg: float = total / n
	return {
		"overall": avg,
		"attack": att / na if na > 0.0 else avg,
		"midfield": mid / nm if nm > 0.0 else avg,
		"defense": dfn / nd if nd > 0.0 else avg,
	}
