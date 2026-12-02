class_name CinematicLibrary
extends RefCounted
## Cinemáticas prontas (Agente 6) — cada função devolve um CinematicTrack (só os PLANOS de câmera; quem monta
## o cenário/personagens é a cena que chama). Na partida o CameraRig toca entrance/celebration/goal_replay
## sozinho; a Carreira usa as demais com um CinematicPlayer (ou `CameraRig.play_track`).
##   entrance(engine)                          entrada dos times + apresentação das escalações (legendas)
##   lineup(players, titulo, sub)              trilho ao longo de uma fila de jogadores com nome/número
##   celebration(scorer, spot)                 comemoração (acompanha, órbita, close)
##   goal_replay(ball, goal_sign, dur)         replay de gol em 3 ângulos (usa a bola reproduzida pelo MatchReplay)
##   trophy(captain, trophy, center, facing)   entrega/comemoração de troféu
##   signing(player, presenter, facing, ...)   apresentação de contratação (camisa + aperto de mão)
##   player_to_coach(player, coach, ...)       apresentação do jogador ao técnico (plano/contraplano)
##   kid_intro(kid, ball, center, facing)      intro "filme" do menino no campo de terra
## Convenção: `facing` = direção (XZ) para onde os personagens olham; a câmera fica desse lado.

const E := CinematicTrack.Ease


# ============================================================================================ partida

static func entrance(engine: Node) -> CinematicTrack:
	var tr := CinematicTrack.new("entrada")
	var home: Array = (engine.teams["home"] as TeamAI).active_players()
	var away: Array = (engine.teams["away"] as TeamAI).active_players()
	var first: Node3D = home[0] if home.size() > 0 else null
	var cfg: Dictionary = engine.config
	var comp: String = str(cfg.get("competition_name", ""))
	var stadium: String = str((cfg.get("stadium", {}) as Dictionary).get("name", ""))
	var sub: String = comp
	if stadium != "":
		sub = (comp + " · " + stadium) if comp != "" else stadium
	# 1) boca do túnel: os times saindo
	var s1 := tr.shot(3.0).move(Vector3(6.0, 1.25, -27.5), Vector3(5.0, 1.45, -24.5)).fov(48.0, 44.0).bars().fades(0.8)
	if first != null:
		s1.look_at_node(first, Vector3(0, 1.4, 0))
	else:
		s1.look(Vector3(0, 1.4, -36))
	# 2) grua no estádio com o placar do confronto
	tr.shot(3.2).orbit_point(Vector3(0, 0, -6), 24.0, 5.0, 2.55, 2.0, 30.0, 15.0).look(Vector3(0, 1.0, -7), Vector3(0, 1.0, -5)) \
		.fov(55.0).bars().with_blend(0.6) \
		.with_caption("%s  x  %s" % [str(engine.team_name("home")), str(engine.team_name("away"))], sub)
	# 3) escalações (a fila se forma em z = -4, de frente para +Z)
	_lineup_segments(tr, home, str(engine.team_name("home")), -1.0)
	_lineup_segments(tr, away, str(engine.team_name("away")), 1.0)
	# 4) plano geral final (o CameraRig mescla para a câmera de jogo)
	tr.shot(2.2).move(Vector3(0, 9.0, 24.0), Vector3(0, 14.0, 34.0)).look(Vector3(0, 0.5, -3.0), Vector3(0, 0, 0)).fov(52.0) \
		.bars().with_blend(0.8)
	return tr


## Fila de jogadores em 3 grupos (goleiro+defesa, meio, ataque): trilho lateral com legendas número/nome.
static func _lineup_segments(tr: CinematicTrack, players: Array, team: String, dir: float) -> void:
	if players.is_empty():
		return
	var groups: Array = [[], [], []]
	var n: int = players.size()
	for i: int in n:
		groups[mini(int(float(i) * 3.0 / float(n)), 2)].append(players[i])
	var titles: Array[String] = ["Goleiro e defesa", "Meio-campo", "Ataque"]
	var first_seg: bool = true
	for gi: int in 3:
		var g: Array = groups[gi]
		if g.is_empty():
			continue
		var names: PackedStringArray = PackedStringArray()
		for p: Variant in g:
			names.append("%s %s" % [str(p.get("number")), str(p.get("display_name"))])
		var a: Node3D = g[0]
		var b: Node3D = g[g.size() - 1]
		var mid: Node3D = g[int(g.size() * 0.5)]
		# posição final da fila (o motor alinha em x = ∓(2 + k·1,4), z = -4)
		var k0: int = players.find(a)
		var k1: int = players.find(b)
		var x0: float = dir * (2.0 + k0 * 1.4)
		var x1: float = dir * (2.0 + k1 * 1.4)
		var s := tr.shot(1.5).move(Vector3(x0 - dir * 0.6, 1.62, -0.9), Vector3(x1 + dir * 0.4, 1.66, -1.1)) \
			.look_at_node(mid, Vector3(0, 1.45, 0)).fov(40.0).eased(E.LINEAR).bars() \
			.with_caption(team.to_upper() if first_seg else team, "%s: %s" % [titles[gi], "  ·  ".join(names)])
		if first_seg:
			s.with_blend(0.5)
		first_seg = false


## Trilho genérico ao longo de uma fila de personagens (qualquer cena): legenda = título + nomes.
static func lineup(players: Array, title: String, sub: String = "", seconds_per_player: float = 0.55) -> CinematicTrack:
	var tr := CinematicTrack.new("escalacao")
	if players.is_empty():
		return tr
	var a: Node3D = players[0]
	var b: Node3D = players[players.size() - 1]
	var side: Vector3 = (b.global_position - a.global_position)
	side.y = 0.0
	side = side.normalized() if side.length() > 0.1 else Vector3(1, 0, 0)
	# câmera do lado para onde os jogadores olham (-Z local do nó = frente do personagem)
	var fwd: Vector3 = -a.global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.1:
		fwd = Vector3.UP.cross(side)
	fwd = fwd.normalized()
	var pts := PackedVector3Array()
	for p: Variant in players:
		pts.append((p as Node3D).global_position + fwd * 2.9 + Vector3(0, 1.62, 0))
	var mid: Node3D = players[int(players.size() * 0.5)]
	tr.shot(maxf(players.size() * seconds_per_player, 2.0)).along(pts).look_at_node(mid, Vector3(0, 1.45, 0)) \
		.fov(44.0).eased(E.LINEAR).bars().with_caption(title, sub)
	return tr


static func celebration(scorer: Node3D, spot: Vector3, total: float = 6.5) -> CinematicTrack:
	var tr := CinematicTrack.new("comemoracao")
	var to_spot: Vector3 = spot - scorer.global_position
	to_spot.y = 0.0
	var run_dir: Vector3 = to_spot.normalized() if to_spot.length() > 0.5 else Vector3(0, 0, 1)
	var inward: Vector3 = Vector3(-spot.x, 0, -spot.z * 0.4)
	inward = inward.normalized() if inward.length() > 0.1 else Vector3(0, 0, 1)
	var a0: float = atan2(inward.x, inward.z)
	var side: Vector3 = run_dir.cross(Vector3.UP)
	var t1: float = total * 0.38
	var t2: float = total * 0.4
	var t3: float = total - t1 - t2
	# 1) à frente do artilheiro, recuando com ele (ele corre para a câmera)
	tr.shot(t1).anchored(scorer).move(run_dir * 7.0 + side * 1.4 + Vector3(0, 1.8, 0), run_dir * 5.0 + side * 1.0 + Vector3(0, 1.6, 0)) \
		.look_at_node(scorer, Vector3(0, 1.25, 0)).fov(46.0, 42.0).bars(0.08)
	# 2) órbita com a torcida ao fundo
	tr.shot(t2).orbit_around(scorer, 4.4, 1.75, a0 - 0.55, a0 + 0.45, 3.6, 1.45).look_at_node(scorer, Vector3(0, 1.3, 0)) \
		.fov(44.0).bars(0.08).with_blend(0.5)
	# 3) close (teleobjetiva)
	tr.shot(t3).anchored(scorer).move(inward * 8.0 + Vector3(0, 1.6, 0), inward * 7.2 + Vector3(0, 1.55, 0)) \
		.look_at_node(scorer, Vector3(0, 1.3, 0)).fov(30.0, 26.0).bars(0.08).with_blend(0.35)
	return tr


## `ball`: nó da bola (o MatchReplay move a bola visual); `goal_sign`: gol onde a bola entrou (±1).
static func goal_replay(ball: Node3D, goal_sign: float, duration: float, end_ball: Vector3 = Vector3.ZERO) -> CinematicTrack:
	var tr := CinematicTrack.new("replay")
	var g: float = signf(goal_sign) if goal_sign != 0.0 else 1.0
	var d1: float = duration * 0.45
	var d2: float = duration * 0.33
	var d3: float = duration - d1 - d2
	# 1) lateral elevada acompanhando a bola
	tr.shot(d1).anchored(ball).move(Vector3(-g * 9.0, 8.0, 19.0), Vector3(-g * 6.0, 6.5, 16.0)) \
		.look_at_node(ball).fov(40.0, 36.0).eased(E.LINEAR).bars(0.07).fades(0.25)
	# 2) atrás do gol, por cima da rede
	var zb: float = clampf(end_ball.z * 0.4, -6.0, 6.0) + 2.5
	tr.shot(d2).move(Vector3(g * (Consts.HALF_LENGTH + 7.5), 5.2, zb), Vector3(g * (Consts.HALF_LENGTH + 7.0), 4.6, zb - 1.0)) \
		.look_at_node(ball).fov(40.0, 34.0).bars(0.07)
	# 3) contracampo baixo junto à trave
	var zs: float = 6.5 if end_ball.z <= 0.0 else -6.5
	tr.shot(d3).move(Vector3(g * (Consts.HALF_LENGTH - 4.5), 0.55, zs), Vector3(g * (Consts.HALF_LENGTH - 3.2), 0.6, zs * 0.85)) \
		.look_at_node(ball).fov(48.0, 42.0).bars(0.07).fades(0.0, 0.3)
	return tr


# ============================================================================================ carreira

## Entrega/comemoração de troféu. `trophy` pode ser null (usa o capitão).
static func trophy(captain: Node3D, trophy_node: Node3D, center: Vector3, facing: Vector3,
		title: String = "CAMPEÃO!", sub: String = "") -> CinematicTrack:
	var tr := CinematicTrack.new("trofeu")
	var f: Vector3 = _flat(facing)
	var side: Vector3 = f.cross(Vector3.UP)
	var a0: float = atan2(f.x, f.z)
	var focus: Node3D = trophy_node if trophy_node != null else captain
	tr.shot(3.0).move(center + f * 13.0 + Vector3(0, 0.9, 0), center + f * 16.0 + side * 2.0 + Vector3(0, 5.0, 0)) \
		.look(center + Vector3(0, 1.5, 0), center + Vector3(0, 1.3, 0)).fov(46.0, 50.0).bars().fades(0.9) \
		.with_caption(title, sub)
	tr.shot(3.2).orbit_around(focus, 2.3, 0.25, a0 - 0.7, a0 + 0.5, 1.9, 0.05).look_at_node(focus) \
		.fov(40.0).bars().with_blend(0.6)
	tr.shot(3.4).move(captain.global_position + f * 4.2 + side * 0.7 + Vector3(0, 0.5, 0),
			captain.global_position + f * 3.6 + side * 0.5 + Vector3(0, 0.6, 0)) \
		.look(captain.global_position + Vector3(0, 1.75, 0), captain.global_position + Vector3(0, 1.9, 0)).fov(48.0, 42.0) \
		.bars().with_blend(0.5)
	tr.shot(4.2).orbit_point(center, 10.0, 3.5, a0 + 0.35, a0 - 0.45, 22.0, 13.0).look(center + Vector3(0, 1.4, 0), center + Vector3(0, 2.5, 0)) \
		.fov(50.0).bars().with_blend(0.8).fades(0.0, 1.1)
	return tr


## Apresentação de contratação: `player` segurando a camisa (anim hold_shirt) e `presenter` (dirigente/técnico).
static func signing(player: Node3D, presenter: Node3D, facing: Vector3, player_name: String = "",
		club_name: String = "") -> CinematicTrack:
	var tr := CinematicTrack.new("contratacao")
	var f: Vector3 = _flat(facing)
	var side: Vector3 = f.cross(Vector3.UP)
	var pp: Vector3 = player.global_position
	var mid: Vector3 = pp if presenter == null else pp.lerp(presenter.global_position, 0.5)
	tr.shot(2.8).move(mid + f * 8.5 + side * 1.5 + Vector3(0, 2.6, 0), mid + f * 6.5 + side * 0.8 + Vector3(0, 1.9, 0)) \
		.look(mid + Vector3(0, 1.3, 0)).fov(46.0).bars().fades(0.8).with_caption(club_name, "Apresentação oficial")
	tr.shot(3.2).move(pp + f * 4.2 + side * 0.3 + Vector3(0, 1.5, 0), pp + f * 2.6 + side * 0.2 + Vector3(0, 1.52, 0)) \
		.look(pp + Vector3(0, 1.35, 0), pp + Vector3(0, 1.4, 0)).fov(40.0, 34.0).bars().with_blend(0.5) \
		.with_caption(player_name, "Novo reforço")
	if presenter != null:
		var rail := PackedVector3Array([mid + side * 3.8 + f * 1.6 + Vector3(0, 1.6, 0), mid + side * 3.0 + f * 2.6 + Vector3(0, 1.55, 0),
			mid + side * 1.8 + f * 3.3 + Vector3(0, 1.5, 0)])
		tr.shot(3.2).along(rail).look(mid + Vector3(0, 1.2, 0)).fov(42.0).bars().with_blend(0.5)
	tr.shot(2.6).move(pp + f * 3.4 + Vector3(0, 1.62, 0), pp + f * 3.1 + Vector3(0, 1.62, 0)) \
		.look(pp + Vector3(0, 1.58, 0)).fov(20.0, 17.0).bars().fades(0.0, 0.9)
	return tr


## Apresentação do jogador ao técnico (plano e contraplano por cima do ombro + plano dos dois).
static func player_to_coach(player: Node3D, coach: Node3D, player_name: String = "", coach_name: String = "") -> CinematicTrack:
	var tr := CinematicTrack.new("jogador_tecnico")
	var pp: Vector3 = player.global_position
	var cp: Vector3 = coach.global_position
	var ax: Vector3 = _flat(cp - pp)
	var side: Vector3 = ax.cross(Vector3.UP)
	var mid: Vector3 = pp.lerp(cp, 0.5)
	tr.shot(2.6).move(mid + side * 5.5 + Vector3(0, 1.7, 0), mid + side * 4.4 + Vector3(0, 1.6, 0)).look(mid + Vector3(0, 1.3, 0)) \
		.fov(44.0).bars().fades(0.7)
	tr.shot(2.8).move(pp - ax * 0.9 + side * 0.45 + Vector3(0, 1.72, 0), pp - ax * 0.75 + side * 0.4 + Vector3(0, 1.7, 0)) \
		.look(cp + Vector3(0, 1.6, 0)).fov(38.0).bars().with_caption(coach_name, "Técnico")
	tr.shot(2.8).move(cp + ax * 0.9 - side * 0.45 + Vector3(0, 1.72, 0), cp + ax * 0.75 - side * 0.4 + Vector3(0, 1.7, 0)) \
		.look(pp + Vector3(0, 1.6, 0)).fov(38.0).bars().with_caption(player_name, "Bem-vindo ao elenco")
	tr.shot(2.6).move(mid - side * 4.2 + Vector3(0, 1.5, 0), mid - side * 5.4 + Vector3(0, 2.0, 0)).look(mid + Vector3(0, 1.2, 0)) \
		.fov(42.0).bars().with_blend(0.5).fades(0.0, 0.8)
	return tr


## Intro "filme" do menino no campo de terra (só os planos; a Carreira monta o cenário e anima o menino).
static func kid_intro(kid: Node3D, ball: Node3D, center: Vector3, facing: Vector3, title: String = "") -> CinematicTrack:
	var tr := CinematicTrack.new("intro_menino")
	var f: Vector3 = _flat(facing)
	var side: Vector3 = f.cross(Vector3.UP)
	var a0: float = atan2(f.x, f.z)
	tr.shot(4.5).orbit_point(center, 40.0, 24.0, a0 + 0.9, a0 + 0.35, 27.0, 9.0).look(center + Vector3(0, 0.5, 0), kid.global_position + Vector3(0, 0.8, 0)) \
		.fov(50.0).bars(0.12).fades(1.6).with_caption(title, "")
	var low: Node3D = ball if ball != null else kid
	tr.shot(3.2).anchored(kid).move(f * 2.2 + side * 1.6 + Vector3(0, 0.28, 0), f * 1.8 + side * 1.0 + Vector3(0, 0.25, 0)) \
		.look_at_node(low, Vector3(0, 0.1, 0)).fov(52.0, 46.0).bars(0.12).with_blend(0.0)
	tr.shot(3.6).anchored(kid).move(side * 4.6 + f * 0.6 + Vector3(0, 0.9, 0), side * 4.2 - f * 0.6 + Vector3(0, 1.0, 0)) \
		.look_at_node(kid, Vector3(0, 0.85, 0)).fov(44.0).eased(E.LINEAR).bars(0.12).with_blend(0.4)
	tr.shot(3.2).anchored(kid).move(f * 2.7 + Vector3(0, 1.05, 0), f * 1.7 + side * 0.15 + Vector3(0, 1.1, 0)) \
		.look_at_node(kid, Vector3(0, 1.08, 0)).fov(38.0, 30.0).bars(0.12).with_blend(0.4)
	tr.shot(4.6).anchored(kid).move(f * 3.0 - side * 2.5 + Vector3(0, 1.6, 0), f * 9.0 - side * 7.0 + Vector3(0, 9.0, 0)) \
		.look_at_node(kid, Vector3(0, 0.9, 0), Vector3(0, 3.0, 0)).fov(44.0, 54.0).bars(0.12).with_blend(0.5).fades(0.0, 1.6)
	return tr


## Converte o formato antigo de `play_cinematic(points, duration)` (Vector3 ou {pos, look[, fov]}).
static func from_points(points: Array, duration: float, default_look: Vector3, fov: float) -> CinematicTrack:
	var tr := CinematicTrack.new("pontos")
	if points.is_empty():
		return tr
	var n: int = maxi(points.size() - 1, 1)
	var seg: float = maxf(duration, 0.1) / float(n)
	for i: int in n:
		var a: Variant = points[i]
		var b: Variant = points[mini(i + 1, points.size() - 1)]
		var pa: Vector3 = (a as Dictionary).get("pos", Vector3.ZERO) if a is Dictionary else a as Vector3
		var pb: Vector3 = (b as Dictionary).get("pos", Vector3.ZERO) if b is Dictionary else b as Vector3
		var la: Vector3 = (a as Dictionary).get("look", default_look) if a is Dictionary else default_look
		var lb: Vector3 = (b as Dictionary).get("look", default_look) if b is Dictionary else default_look
		var fa: float = float((a as Dictionary).get("fov", fov)) if a is Dictionary else fov
		var fb: float = float((b as Dictionary).get("fov", fov)) if b is Dictionary else fov
		tr.shot(seg).move(pa, pb).look(la, lb).fov(fa, fb).eased(E.LINEAR)
	return tr


static func _flat(v: Vector3) -> Vector3:
	var f := Vector3(v.x, 0.0, v.z)
	return f.normalized() if f.length() > 0.01 else Vector3(0, 0, 1)
