class_name StageEngine
extends RefCounted
## Funções puras usadas pelo CompetitionRunner: round-robin (algoritmo de Berger), tabela, desempates,
## chaveamento (cabeças de chave, cruzamentos de grupos) e sorteio de grupos por potes.
## Linha da tabela (Array): [J, V, E, D, GP, GC, PTS]  — índices ROW_*.

const ROW_P := 0
const ROW_W := 1
const ROW_D := 2
const ROW_L := 3
const ROW_GF := 4
const ROW_GA := 5
const ROW_PTS := 6

## Nomes das rodadas de mata-mata pelo número de vagas na chave.
const ROUND_NAMES: Dictionary = {2: "Final", 4: "Semifinal", 8: "Quartas de final", 16: "Oitavas de final",
	32: "Segunda fase", 64: "Primeira fase", 128: "Fase preliminar"}


# ------------------------------------------------------------------------------------------ round-robin

## Rodadas de turno único pelo método do círculo (Berger). Retorna Array de rodadas; cada rodada é Array de [mandante, visitante].
## Com número ímpar de times, um folga por rodada. Mandos alternados.
static func berger(teams: Array) -> Array:
	var arr: Array = teams.duplicate()
	if arr.size() % 2 == 1:
		arr.append("")
	var n: int = arr.size()
	var rounds: Array = []
	if n < 2:
		return rounds
	for r: int in n - 1:
		var pairs: Array = []
		for i: int in n / 2:
			var a: Variant = arr[i]
			var b: Variant = arr[n - 1 - i]
			if str(a) == "" or str(b) == "":
				continue
			var flip: bool = (r % 2 == 1) if i == 0 else ((i + r) % 2 == 1)
			pairs.append([b, a] if flip else [a, b])
		rounds.append(pairs)
		# rotação: fixa arr[0], gira o resto
		var last: Variant = arr[n - 1]
		for k: int in range(n - 1, 1, -1):
			arr[k] = arr[k - 1]
		arr[1] = last
	return rounds


## Turnos completos: legs=1 (turno), 2 (turno e returno, espelhado), 3 (como a liga coreana).
static func round_robin(teams: Array, legs: int) -> Array:
	var first: Array = berger(teams)
	var out: Array = []
	for leg: int in maxi(legs, 1):
		for rnd: Array in first:
			var pairs: Array = []
			for p: Array in rnd:
				pairs.append([p[1], p[0]] if leg % 2 == 1 else [p[0], p[1]])
			out.append(pairs)
	return out


# ------------------------------------------------------------------------------------------ tabela

static func new_row() -> Array:
	return [0, 0, 0, 0, 0, 0, 0]


static func add_result(table: Dictionary, h: String, a: String, hg: int, ag: int, pts_win: int = 3, pts_draw: int = 1) -> void:
	if not table.has(h):
		table[h] = new_row()
	if not table.has(a):
		table[a] = new_row()
	var rh: Array = table[h]
	var ra: Array = table[a]
	rh[ROW_P] += 1
	ra[ROW_P] += 1
	rh[ROW_GF] += hg
	rh[ROW_GA] += ag
	ra[ROW_GF] += ag
	ra[ROW_GA] += hg
	if hg > ag:
		rh[ROW_W] += 1
		ra[ROW_L] += 1
		rh[ROW_PTS] += pts_win
	elif ag > hg:
		ra[ROW_W] += 1
		rh[ROW_L] += 1
		ra[ROW_PTS] += pts_win
	else:
		rh[ROW_D] += 1
		ra[ROW_D] += 1
		rh[ROW_PTS] += pts_draw
		ra[ROW_PTS] += pts_draw


static func _key_value(row: Array, key: String) -> float:
	match key:
		"points":
			return float(row[ROW_PTS])
		"wins":
			return float(row[ROW_W])
		"goal_diff":
			return float(int(row[ROW_GF]) - int(row[ROW_GA]))
		"goals_for":
			return float(row[ROW_GF])
		"ppg":
			return float(row[ROW_PTS]) / maxf(float(row[ROW_P]), 1.0)
		"gdpg":
			return float(int(row[ROW_GF]) - int(row[ROW_GA])) / maxf(float(row[ROW_P]), 1.0)
		"gfpg":
			return float(row[ROW_GF]) / maxf(float(row[ROW_P]), 1.0)
	return 0.0


## Ordena `ids` pela tabela e desempates (points, wins, goal_diff, goals_for, h2h, ppg...). `results` = [[h,a,hg,ag]...]
## (jogos do grupo, para o confronto direto). Empate total => sorteio determinístico por `lot_seed`.
static func rank(ids: Array, table: Dictionary, tiebreakers: Array, results: Array = [], lot_seed: String = "") -> Array:
	return _rank_rec(ids.duplicate(), table, tiebreakers, 0, results, lot_seed)


static func _rank_rec(ids: Array, table: Dictionary, tb: Array, ki: int, results: Array, seed: String) -> Array:
	if ids.size() <= 1:
		return ids
	if ki >= tb.size():
		var sorted: Array = ids.duplicate()
		sorted.sort_custom(func(a: Variant, b: Variant) -> bool: return RngUtil.hash32(seed + str(a)) < RngUtil.hash32(seed + str(b)))
		return sorted
	var key: String = str(tb[ki])
	var vals: Dictionary = {}
	if key == "h2h":
		var mini: Dictionary = {}
		var inset: Dictionary = {}
		for id: Variant in ids:
			inset[id] = true
			mini[id] = new_row()
		for r: Array in results:
			if inset.has(r[0]) and inset.has(r[1]):
				add_result(mini, str(r[0]), str(r[1]), int(r[2]), int(r[3]))
		for id: Variant in ids:
			var row: Array = mini[id]
			vals[id] = float(row[ROW_PTS]) * 10000.0 + float(int(row[ROW_GF]) - int(row[ROW_GA])) * 100.0 + float(row[ROW_GF])
	else:
		for id: Variant in ids:
			vals[id] = _key_value(table.get(id, new_row()), key)
	var sorted_ids: Array = ids.duplicate()
	sorted_ids.sort_custom(func(a: Variant, b: Variant) -> bool: return float(vals[a]) > float(vals[b]))
	var out: Array = []
	var i: int = 0
	while i < sorted_ids.size():
		var j: int = i + 1
		while j < sorted_ids.size() and is_equal_approx(float(vals[sorted_ids[j]]), float(vals[sorted_ids[i]])):
			j += 1
		var block: Array = sorted_ids.slice(i, j)
		if block.size() > 1:
			out.append_array(_rank_rec(block, table, tb, ki + 1, results, seed))
		else:
			out.append(block[0])
		i = j
	return out


## Linhas legíveis da tabela para a UI: [{pos, team_id, played, wins, draws, losses, gf, ga, gd, points}]
static func table_rows(order: Array, table: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pos: int = 1
	for id: Variant in order:
		var r: Array = table.get(id, new_row())
		out.append({"pos": pos, "team_id": str(id), "played": r[ROW_P], "wins": r[ROW_W], "draws": r[ROW_D], "losses": r[ROW_L],
			"gf": r[ROW_GF], "ga": r[ROW_GA], "gd": int(r[ROW_GF]) - int(r[ROW_GA]), "points": r[ROW_PTS]})
		pos += 1
	return out


# ------------------------------------------------------------------------------------------ chaveamento

## Ordem padrão de chave para `size` vagas (potência de 2): [1, size, size/2+1, size/2, ...] — 1 e 2 só se cruzam na final.
static func bracket_order(size: int) -> Array[int]:
	var order: Array[int] = [1, 2]
	while order.size() < size:
		var n: int = order.size() * 2
		var nxt: Array[int] = []
		for s: int in order:
			nxt.append(s)
			nxt.append(n + 1 - s)
		order = nxt
	return order


static func next_pow2(n: int) -> int:
	var p: int = 1
	while p < n:
		p *= 2
	return p


static func round_name(slots: int) -> String:
	return str(ROUND_NAMES.get(slots, "Mata-mata"))


## Chave com cabeças de chave: `seeds` em ordem (1º = melhor). Vagas sem time viram "" (folga).
static func seeded_slots(seeds: Array) -> Array:
	var p: int = next_pow2(maxi(seeds.size(), 2))
	var out: Array = []
	for s: int in bracket_order(p):
		out.append(str(seeds[s - 1]) if s <= seeds.size() else "")
	return out


## Cruzamento de grupos (1º x 2º de grupos vizinhos), estilo Copa do Mundo:
## qualified = [A1, B1, C1, ..., A2, B2, ...]. Retorna a ordem da chave (pares adjacentes).
static func group_cross_slots(qualified: Array, groups: int) -> Array:
	var winners: Array = qualified.slice(0, groups)
	var runners: Array = qualified.slice(groups, groups * 2)
	var first: Array = []
	var second: Array = []
	for j: int in groups / 2:
		var g1: int = j * 2
		var g2: int = j * 2 + 1
		first.append_array([winners[g1], runners[g2]])
		second.append_array([winners[g2], runners[g1]])
	if groups % 2 == 1:
		first.append_array([winners[groups - 1], runners[0] if groups > 1 else ""])
	var out: Array = first.duplicate()
	out.append_array(second)
	return out


## Duas zonas com 4 classificados cada (Argentina): A1xB4, B2xA3, B1xA4, A2xB3.
## qualified = [A1, B1, A2, B2, A3, B3, A4, B4]
static func zone_cross_slots(q: Array) -> Array:
	if q.size() < 8:
		return seeded_slots(q)
	return [q[0], q[7], q[3], q[4], q[1], q[6], q[2], q[5]]


## Conferências (EUA): 1x4 e 2x3 dentro de cada conferência; finais de conferência; final geral.
## qualified = [L1, O1, L2, O2, L3, O3, L4, O4]
static func conference_slots(q: Array) -> Array:
	if q.size() < 8:
		return seeded_slots(q)
	return [q[0], q[6], q[2], q[4], q[1], q[7], q[3], q[5]]


# ------------------------------------------------------------------------------------------ sorteio de grupos

## Distribui `teams` (já ordenados do mais forte ao mais fraco) em `groups` grupos por potes, evitando
## conflitos (mesmo país/confederação) via `conflict_key` {id: chave} e `max_same` por chave.
static func draw_groups(rng: RandomNumberGenerator, teams: Array, groups: int, conflict_key: Dictionary = {}, max_same: Dictionary = {}) -> Array:
	var out: Array = []
	for g: int in groups:
		out.append([])
	var pots: Array = []
	var i: int = 0
	while i < teams.size():
		pots.append(teams.slice(i, mini(i + groups, teams.size())))
		i += groups
	for pot: Array in pots:
		var best: Array = []
		var best_conf: int = 1 << 30
		for attempt: int in 24:
			var sh: Array = RngUtil.shuffled(rng, pot)
			# grupos de destino: os menores primeiro (potes incompletos)
			var dest: Array = []
			for g: int in groups:
				dest.append(g)
			dest.sort_custom(func(x: int, y: int) -> bool: return (out[x] as Array).size() < (out[y] as Array).size())
			var conf: int = 0
			for k: int in sh.size():
				conf += _conflicts(out[dest[k]], sh[k], conflict_key, max_same)
			if conf < best_conf:
				best_conf = conf
				best = []
				for k: int in sh.size():
					best.append([dest[k], sh[k]])
			if conf == 0:
				break
		for e: Array in best:
			(out[e[0]] as Array).append(e[1])
	return out


static func _conflicts(group: Array, team: Variant, conflict_key: Dictionary, max_same: Dictionary) -> int:
	if conflict_key.is_empty():
		return 0
	var k: Variant = conflict_key.get(team, null)
	if k == null:
		return 0
	var same: int = 0
	for t: Variant in group:
		if conflict_key.get(t, null) == k:
			same += 1
	var lim: int = int(max_same.get(k, 1))
	return 1 if same >= lim else 0
