class_name TeamAI
extends Node
## IA tática de um time (Agente 5). Decide a ~10 Hz (escalonado) o posicionamento coletivo e atribui papéis
## (pressão, cobertura, marcação, apoio, infiltração, perseguir bola); cada PlayerBrain executa e decide com a bola.
##
## Táticas (TacticsData, ver docs/MODO_TREINADOR.md) — aplicáveis a qualquer momento: `apply_tactics(t)`.
## Chaves aceitas (todas opcionais; string OU número):
##   formation: "4-3-3"...            positions: [11 × Vector2 | [x,z] | {x,z}] (frame de quem ataca +X, campo próprio)
##   pressure: "alta"|"media"|"baixa" | 0..1      defensive_line: "alta"|"media"|"baixa" | 0..1
##   width: "estreita"|"normal"|"larga" | 0..1     tempo: "lento"|"normal"|"rapido" | 0..1
##   style: "posse"|"equilibrado"|"contra_ataque" | -1..1 (−1 posse, +1 contra-ataque)
##   mentality: "defender_resultado"|"defensiva"|"equilibrada"|"ofensiva"|"buscar_vitoria" | -1..1
##   offside_trap: bool
##   instructions: {player_id: {"stay_back", "get_forward", "stay_wide", "cut_inside", "roam", "press_more",
##                  "mark": player_id, "shoot_more", "cross_more", "dribble_more", "hold_position"} (bool ou valor)}
##   captain, penalty_taker, free_kick_taker, corner_taker: player_id

signal tactics_changed(tactics: Dictionary)

const PRESETS_LEVEL: Dictionary = {"baixa": 0.2, "baixo": 0.2, "media": 0.5, "medio": 0.5, "normal": 0.5,
	"alta": 0.85, "alto": 0.85, "estreita": 0.2, "larga": 0.85, "lento": 0.2, "rapido": 0.85}
const STYLE_LEVEL: Dictionary = {"posse": -1.0, "posse_de_bola": -1.0, "equilibrado": 0.0, "contra_ataque": 1.0,
	"contra-ataque": 1.0, "direto": 0.6}
const MENTALITY_LEVEL: Dictionary = {"defender_resultado": -1.0, "retranca": -1.0, "defensiva": -0.5,
	"equilibrada": 0.0, "ofensiva": 0.5, "buscar_vitoria": 1.0, "tudo_ao_ataque": 1.0}

var side: String = "home"
var engine: Node = null
var ball: Ball = null
var players: Array[Footballer] = []        # titulares em campo (ordem dos slots; null = expulso)
var bench: Array[Dictionary] = []          # PlayerData dos reservas disponíveis
var bench_nodes: Dictionary = {}           # pid -> Node3D (avatar sentado no banco, se visual)
var formation: String = "4-4-2"
var slots: Array[Vector2] = []             # posição-base por slot (frame de ataque +X)
var slot_roles: Array[String] = []
var tactics: Dictionary = {}
var press: float = 0.5
var line: float = 0.5
var width: float = 0.5
var tempo: float = 0.5
var style: float = 0.0
var mentality: float = 0.0
var offside_trap: bool = false
var instructions: Dictionary = {}
var ai_skill: float = 0.85
var subs_used: int = 0
var max_subs: int = Consts.MAX_SUBS
var pending_subs: Array[Dictionary] = []   # [{out: pid, in: pid}]
var max_windows: int = 0                   # janelas de substituição (0 = sem limite; carreira de técnico = 3)
var windows_used: int = 0
var takers: Dictionary = {}                 # penalty/free_kick/corner -> pid

# estado coletivo (recalculado a 10 Hz)
var attack_dir: int = 1
var in_possession: bool = false
var possession_change_t: float = 0.0
var def_line_x: float = -35.0
var att_line_x: float = -5.0
var slot_target: Array[Vector3] = []
var pressers: Array[Footballer] = []
var chaser: Footballer = null
var chaser2: Footballer = null
var mark_of: Dictionary = {}               # Footballer -> Footballer marcado
var runner: Footballer = null
var runner_t: float = 0.0
var opp: TeamAI = null

var _frame: int = 0
var _think_acc: float = 0.0
var _slot_depth: Array[float] = []
var _offside_cache: float = 52.5


func setup(p_side: String, p_engine: Node, p_ball: Ball, p_formation: String) -> void:
	side = p_side
	engine = p_engine
	ball = p_ball
	name = "TeamAI_" + side
	set_formation(p_formation)


func set_formation(f: String, custom: Array = []) -> void:
	formation = f if Consts.FORMATIONS.has(f) else Consts.DEFAULT_FORMATION
	slots.clear()
	slot_roles.clear()
	var base: Array[Dictionary] = Consts.formation_slots(formation)
	for i: int in base.size():
		var p: Vector2 = base[i]["pos"]
		if i < custom.size():
			var c: Variant = _to_v2(custom[i])
			if c is Vector2:
				p = Vector2(clampf((c as Vector2).x, -51.0, -1.0), clampf((c as Vector2).y, -32.0, 32.0))
		slots.append(p)
		slot_roles.append(str(base[i]["role"]))
	_slot_depth.clear()
	var mn: float = 0.0
	var mx: float = -60.0
	for i: int in range(1, slots.size()):
		mn = minf(mn, slots[i].x)
		mx = maxf(mx, slots[i].x)
	for i: int in slots.size():
		_slot_depth.append(0.0 if i == 0 else clampf((slots[i].x - mn) / maxf(mx - mn, 1.0), 0.0, 1.0))
	slot_target.resize(slots.size())
	for i: int in slot_target.size():
		slot_target[i] = Vector3.ZERO


static func _to_v2(v: Variant) -> Variant:
	if v is Vector2:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	if v is Dictionary and (v as Dictionary).has("x"):
		return Vector2(float(v["x"]), float(v.get("z", v.get("y", 0.0))))
	return null


static func _level(v: Variant, table: Dictionary, default: float) -> float:
	if v is float or v is int:
		return float(v)
	var s: String = str(v).to_lower()
	return float(table.get(s, default))


## Aplica a tática (TacticsData) — pode ser chamada a qualquer momento da partida.
func apply_tactics(t: Dictionary) -> void:
	tactics = t.duplicate(true)
	press = clampf(_level(t.get("pressure", 0.5), PRESETS_LEVEL, 0.5), 0.0, 1.0)
	line = clampf(_level(t.get("defensive_line", 0.5), PRESETS_LEVEL, 0.5), 0.0, 1.0)
	width = clampf(_level(t.get("width", 0.5), PRESETS_LEVEL, 0.5), 0.0, 1.0)
	tempo = clampf(_level(t.get("tempo", 0.5), PRESETS_LEVEL, 0.5), 0.0, 1.0)
	style = clampf(_level(t.get("style", 0.0), STYLE_LEVEL, 0.0), -1.0, 1.0)
	mentality = clampf(_level(t.get("mentality", 0.0), MENTALITY_LEVEL, 0.0), -1.0, 1.0)
	offside_trap = bool(t.get("offside_trap", false))
	instructions = t.get("instructions", {}) if t.get("instructions", {}) is Dictionary else {}
	for k: String in ["penalty_taker", "free_kick_taker", "corner_taker", "captain"]:
		if t.has(k):
			takers[k] = str(t[k])
	var f: String = str(t.get("formation", formation))
	var custom: Array = t.get("positions", []) if t.get("positions", []) is Array else []
	if f != formation or not custom.is_empty():
		set_formation(f, custom)
		for i: int in players.size():
			if players[i] != null:
				players[i].role = slot_roles[i] if players[i].role != "GOL" else "GOL"
	tactics_changed.emit(tactics)


## Tática padrão coerente pela força relativa e pelo placar (usada se o MatchConfig não trouxer tática).
func default_tactics(rating_diff: float) -> Dictionary:
	return {"formation": formation, "pressure": clampf(0.5 + rating_diff * 0.01, 0.3, 0.75),
		"defensive_line": clampf(0.5 + rating_diff * 0.01, 0.3, 0.7), "width": 0.55, "tempo": 0.55,
		"style": clampf(-rating_diff * 0.03, -0.7, 0.7), "mentality": 0.0}


func instr(fb: Footballer, key: String) -> float:
	var d: Variant = instructions.get(fb.pid, null)
	if d is Dictionary:
		var v: Variant = (d as Dictionary).get(key, false)
		if v is bool:
			return 1.0 if v else 0.0
		if v is float or v is int:
			return float(v)
		return 1.0 if str(v) != "" else 0.0
	return 0.0


# ============================================================================================ frame

func to_frame(p: Vector3) -> Vector2:
	return Vector2(p.x * attack_dir, p.z * attack_dir)


func to_world(f: Vector2) -> Vector3:
	return Vector3(f.x * attack_dir, 0.0, f.y * attack_dir)


func own_goal() -> Vector3:
	return Vector3(-Consts.HALF_LENGTH * attack_dir, 0, 0)


func opp_goal() -> Vector3:
	return Vector3(Consts.HALF_LENGTH * attack_dir, 0, 0)


func active_players() -> Array[Footballer]:
	var out: Array[Footballer] = []
	for p: Footballer in players:
		if p != null and p.on_pitch:
			out.append(p)
	return out


func goalkeeper() -> Footballer:
	for p: Footballer in players:
		if p != null and p.on_pitch and p.is_goalkeeper:
			return p
	return null


func slot_of(fb: Footballer) -> int:
	return players.find(fb)


# ============================================================================================ atualização

func update(dt: float) -> void:
	_frame += 1
	attack_dir = engine.attack_dir(side)
	var poss: String = engine.possession_side
	var now_in: bool = poss == side
	if now_in != in_possession:
		in_possession = now_in
		possession_change_t = 0.0
	possession_change_t += dt
	if runner_t > 0.0:
		runner_t -= dt
		if runner_t <= 0.0:
			runner = null
	_think_acc += dt
	if _think_acc >= 0.1:
		_think_acc = 0.0
		_team_think()
	var n: int = players.size()
	for i: int in n:
		var p: Footballer = players[i]
		if p == null or not p.on_pitch or p.brain == null:
			continue
		if not p.ai_enabled:
			continue
		if (i + _frame) % 6 == 0:
			p.brain.think()
		p.brain.act(dt)


func _team_think() -> void:
	_offside_cache = offside_line_frame_now()
	var bf: Vector2 = to_frame(ball.pos)
	var ment: float = mentality + engine.score_mentality_shift(side)
	ment = clampf(ment, -1.0, 1.0)
	if in_possession:
		def_line_x = clampf(bf.x - 30.0 + line * 10.0 + ment * 4.0, -42.0, 14.0)
		att_line_x = clampf(bf.x + 12.0 + ment * 4.0, def_line_x + 22.0, 44.0)
	else:
		def_line_x = clampf(bf.x - 22.0 + (line - 0.5) * 16.0 + ment * 3.0, -44.0, -3.0 + line * 8.0)
		if bf.x < -28.0:
			def_line_x = minf(def_line_x, -38.0)
		att_line_x = clampf(def_line_x + 26.0 + press * 8.0, -20.0, 20.0)
	# linha nunca à frente do último atacante adversário com bola atrás dela (cobertura)
	var w_in: float = 0.95 + width * 0.35
	var w_out: float = 0.62 + width * 0.18
	for i: int in slots.size():
		var s: Vector2 = slots[i]
		var fb: Footballer = players[i] if i < players.size() else null
		var depth: float = _slot_depth[i]
		if fb != null:
			depth = clampf(depth + 0.18 * instr(fb, "get_forward") - 0.18 * instr(fb, "stay_back"), 0.0, 1.1)
		var x: float = lerpf(def_line_x, att_line_x, depth)
		var z: float
		if in_possession:
			z = s.y * w_in
			# abertos (pontas/laterais/alas) colam na linha lateral com a posse: o jogo usa a largura do campo
			# (antes ~25 m do centro; a bola quase nunca chegava perto da lateral) — Agente 5B
			if absf(s.y) >= 18.0:
				z = signf(s.y) * maxf(absf(z), lerpf(27.0, 31.5, width))
			if fb != null and instr(fb, "stay_wide") > 0.0:
				z = signf(s.y) * maxf(absf(z), 28.0)
			if fb != null and instr(fb, "cut_inside") > 0.0:
				z *= 0.6
			z += (bf.y - z) * 0.12
		else:
			z = s.y * w_out + bf.y * 0.4
		z = clampf(z, -31.5, 31.5)
		if i == 0:
			x = -48.0
			z = 0.0
		slot_target[i] = to_world(Vector2(x, z))
	_assign_roles(bf)


func _assign_roles(bf: Vector2) -> void:
	pressers.clear()
	mark_of.clear()
	chaser = null
	chaser2 = null
	var act: Array[Footballer] = active_players()
	var carrier: Footballer = ball.carrier as Footballer
	var holder: Footballer = ball.holder as Footballer
	if carrier == null and holder == null:
		# bola solta: quem chega primeiro
		var best_t: float = INF
		var second_t: float = INF
		var intended: Footballer = ball.intended as Footballer
		for p: Footballer in act:
			if p.is_goalkeeper and not _gk_should_chase(p):
				continue
			var t: float = engine.intercept_time(p)
			if intended == p:
				t *= 0.5
			if t < best_t:
				second_t = best_t
				chaser2 = chaser
				best_t = t
				chaser = p
			elif t < second_t:
				second_t = t
				chaser2 = p
		if chaser2 != null and second_t > best_t + 1.2:
			chaser2 = null
	elif carrier != null and carrier.side != side:
		# pressão
		var press_zone: float = lerpf(-35.0, 20.0, press)
		var cf: Vector2 = to_frame(carrier.pos)
		var engage: bool = cf.x < -press_zone or true
		var ranked: Array[Footballer] = []
		for p: Footballer in act:
			if p.is_goalkeeper:
				continue
			ranked.append(p)
		ranked.sort_custom(func(a: Footballer, b: Footballer) -> bool:
			return a.pos.distance_squared_to(carrier.pos) < b.pos.distance_squared_to(carrier.pos))
		if engage and ranked.size() > 0:
			pressers.append(ranked[0])
		var second: bool = press > 0.62 or cf.x > 18.0 or (-cf.x) > 30.0 or ranked.size() > 1 and instr(ranked[1], "press_more") > 0.0
		if second and ranked.size() > 1 and ranked[1].pos.distance_to(carrier.pos) < 14.0:
			pressers.append(ranked[1])
		_assign_marking(act, carrier)


## Marcação: cada adversário perigoso (exceto o condutor) recebe o defensor livre mais próximo do seu slot.
func _assign_marking(act: Array[Footballer], carrier: Footballer) -> void:
	if opp == null:
		return
	var threats: Array[Footballer] = []
	for o: Footballer in opp.active_players():
		if o == carrier or o.is_goalkeeper:
			continue
		var of: Vector2 = to_frame(o.pos)
		if of.x < 5.0:
			threats.append(o)
	threats.sort_custom(func(a: Footballer, b: Footballer) -> bool: return to_frame(a.pos).x < to_frame(b.pos).x)
	var used: Dictionary = {}
	for p: Footballer in pressers:
		used[p] = true
	# instruções individuais de marcação
	for p: Footballer in act:
		var d: Variant = instructions.get(p.pid, null)
		if d is Dictionary and (d as Dictionary).has("mark"):
			var target_id: String = str((d as Dictionary)["mark"])
			for o: Footballer in threats:
				if o.pid == target_id:
					mark_of[p] = o
					used[p] = true
	for o: Footballer in threats:
		var best: Footballer = null
		var bd: float = 18.0
		for p: Footballer in act:
			if p.is_goalkeeper or used.has(p):
				continue
			var si: int = slot_of(p)
			var anchor: Vector3 = slot_target[si] if si >= 0 else p.pos
			var d2: float = anchor.distance_to(o.pos)
			if d2 < bd:
				bd = d2
				best = p
		if best != null:
			mark_of[best] = o
			used[best] = true


func _gk_should_chase(gk: Footballer) -> bool:
	var bf: Vector2 = to_frame(ball.pos)
	return bf.x < -36.0 and absf(bf.y) < 20.0


## Linha de impedimento (frame) do time adversário (cache de 10 Hz para a IA; o MatchRules usa a versão exata).
func offside_line_frame() -> float:
	return _offside_cache


## x (frame) do penúltimo adversário mais avançado em direção ao gol dele — sem alocação.
func offside_line_frame_now() -> float:
	if opp == null:
		return 52.5
	var first: float = -INF
	var second: float = -INF
	for o: Footballer in opp.players:
		if o == null or not o.on_pitch:
			continue
		var x: float = to_frame(o.pos).x
		if x > first:
			second = first
			first = x
		elif x > second:
			second = x
	if second == -INF:
		return 52.5
	return maxf(second, 0.0)


# ============================================================================================ substituições (técnico IA)

func coach_think(game_minute: float) -> void:
	if not engine.is_user_coached(side) and subs_used + pending_subs.size() < max_subs:
		for p: Footballer in active_players():
			if subs_used + pending_subs.size() >= max_subs:
				break
			if _already_pending(p.pid):
				continue
			# jogador do usuário (carreira) protegido: só sai por lesão, desempenho muito ruim ou cansaço extremo,
			# sempre com aviso no HUD (Agente 5B)
			if engine.is_protected_user(p):
				var why: String = engine.user_sub_reason(p, game_minute)
				if why == "":
					continue
				var inc_u: Dictionary = best_bench_for(p.role if not p.is_goalkeeper else "GOL", p.is_goalkeeper)
				if not inc_u.is_empty():
					pending_subs.append({"out": p.pid, "in": str(inc_u["id"])})
					engine.warn_user_sub(why)
				continue
			var tired: bool = p.stamina < 0.32 and game_minute > 55.0
			var planned: bool = game_minute > 62.0 and p.stamina < 0.5 and engine.rng.randf() < 0.02
			if p.injured or tired or planned:
				var inc: Dictionary = best_bench_for(p.role if not p.is_goalkeeper else "GOL", p.is_goalkeeper)
				if not inc.is_empty():
					pending_subs.append({"out": p.pid, "in": str(inc["id"])})
	# jogador do usuário no banco: o técnico coloca em campo
	var up: String = engine.user_bench_player_id(side)
	if up != "" and subs_used + pending_subs.size() < max_subs and not _already_pending_in(up):
		if game_minute >= engine.user_sub_minute and engine.user_sub_minute >= 0.0:
			var out: Footballer = _weakest_for_role(engine.user_bench_role())
			if out != null:
				pending_subs.append({"out": out.pid, "in": up})


func _already_pending(pid: String) -> bool:
	for s: Dictionary in pending_subs:
		if str(s["out"]) == pid:
			return true
	return false


func _already_pending_in(pid: String) -> bool:
	for s: Dictionary in pending_subs:
		if str(s["in"]) == pid:
			return true
	return false


func _weakest_for_role(r: String) -> Footballer:
	var best: Footballer = null
	var bv: float = INF
	var grp: String = Ratings.position_group(r)
	for p: Footballer in active_players():
		if p.is_goalkeeper or _already_pending(p.pid):
			continue
		var v: float = p.overall * 0.5 + p.stamina * 40.0
		if Ratings.position_group(p.role) != grp:
			v += 25.0
		if v < bv:
			bv = v
			best = p
	return best


func best_bench_for(r: String, gk: bool) -> Dictionary:
	var best: Dictionary = {}
	var bv: float = -INF
	var grp: String = Ratings.position_group(r)
	for d: Dictionary in bench:
		if _already_pending_in(str(d["id"])):
			continue
		if str(d["id"]) == engine.user_player_id and engine.control_mode == "single_player":
			continue
		var is_gk: bool = str(d.get("position", "")) == "GOL"
		if gk != is_gk:
			continue
		var v: float = float(Ratings.overall_at(d, r))
		if Ratings.position_group(str(d.get("position", ""))) == grp:
			v += 5.0
		if v > bv:
			bv = v
			best = d
	return best


func bench_data(pid: String) -> Dictionary:
	for d: Dictionary in bench:
		if str(d["id"]) == pid:
			return d
	return {}
