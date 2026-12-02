extends RefCounted
## Testes do Animador: todas as ações do contrato existem e retornam duração > 0, sinais contact/finished,
## sincronização por contact_time, espelhamento de pé, IK de contato, sem NaN, limites articulares
## (joelho/cotovelo/pescoço), locomoção sem pé deslizando, LOD e custo de 22 jogadores + árbitro.

var failures: Array[String] = []
var passed: int = 0
var _contacts: int = 0
var _finished: Array[String] = []

const REQUIRED: Array[String] = ["pass", "long_pass", "through_pass", "cross", "shoot", "shoot_power", "chip",
	"volley", "bicycle", "header", "header_jump", "chest_control", "first_touch", "tackle", "slide_tackle",
	"shoulder_charge", "fall", "get_up", "throw_in", "gk_ready", "gk_dive_left", "gk_dive_right", "gk_dive_high",
	"gk_dive_low", "gk_catch", "gk_punch", "gk_throw", "gk_kick", "gk_set", "gk_save_low", "gk_step_side",
	"pedalada", "elastico", "chapeu", "caneta", "roleta", "corte", "arrancada", "lambreta", "finta_corpo", "puxada",
	"celebrate_corrida_bracos_abertos", "celebrate_joelhada", "celebrate_dancinha", "celebrate_aviaozinho",
	"celebrate_mao_no_ouvido", "celebrate_beijo_no_escudo", "celebrate_salto_soco", "celebrate_cambalhota",
	"celebrate_silencio", "celebrate_coracao", "celebrate_ajoelhado_rezando", "celebrate_robo",
	"ref_whistle", "ref_card", "ref_advantage", "ref_corner", "ref_penalty", "bench_celebrate", "bench_lament",
	"applaud", "bench_sit", "coach_point", "coach_gesture", "handshake", "hold_shirt", "kid_kick", "kid_celebrate",
	"scout_contract"]
## Ações com bola: precisam de contato.
const BALL_ACTIONS: Array[String] = ["pass", "long_pass", "through_pass", "cross", "shoot", "shoot_power", "chip",
	"volley", "bicycle", "header", "header_jump", "chest_control", "first_touch", "tackle", "slide_tackle", "throw_in",
	"gk_dive_left", "gk_dive_right", "gk_dive_high", "gk_dive_low", "gk_catch", "gk_punch", "gk_throw", "gk_kick",
	"gk_save_low", "pedalada", "elastico", "chapeu", "caneta", "roleta", "corte", "arrancada", "lambreta",
	"finta_corpo", "puxada", "kid_kick"]
const ALIASES: Dictionary = {"celebrate:aviãozinho": "celebrate_aviaozinho", "skill:pedalada": "pedalada",
	"celebrate:corrida_braços_abertos": "celebrate_corrida_bracos_abertos", "celebrate:mão_no_ouvido": "celebrate_mao_no_ouvido",
	"celebrate:coração": "celebrate_coracao", "celebrate:silêncio": "celebrate_silencio",
	"celebrate:deslizar_de_joelhos": "celebrate_joelhada", "cartão": "ref_card", "apito": "ref_whistle",
	"aplaudir": "applaud", "aperto_de_mao": "handshake", "scout_clap": "applaud", "scout_handshake": "handshake"}


func check(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failures.append(label)
		printerr("  [FALHOU] ", label)


func run(host: Node) -> Array[String]:
	var root := Node3D.new()
	root.name = "TestAnim"
	host.add_child(root)
	_test_library()
	var av: PlayerAvatar = _avatar(root, {})
	var an: PlayerAnimator = _animator(av)
	_test_actions(an)
	_test_contact_time(an)
	_test_mirror_and_ik(an)
	_test_locomotion(root)
	_test_lod(an)
	await host.get_tree().process_frame
	_test_npc(root)
	await host.get_tree().process_frame
	_test_performance(root)
	await host.get_tree().process_frame
	root.queue_free()
	await host.get_tree().process_frame
	print("  testes de animação: %d ok, %d falhas" % [passed, failures.size()])
	return failures


func _avatar(root: Node3D, kit: Dictionary, lod: int = 0) -> PlayerAvatar:
	var av := PlayerAvatar.new()
	root.add_child(av)
	av.build({"age": 24.0}, kit, lod)
	return av


func _animator(av: PlayerAvatar) -> PlayerAnimator:
	var an := PlayerAnimator.new()
	av.add_child(an)
	an.manual_update = true
	an.setup(av)
	an.contact.connect(func() -> void: _contacts += 1)
	an.finished.connect(func(a: String) -> void: _finished.append(a))
	return an


func _test_library() -> void:
	for a: String in REQUIRED:
		check(AnimLibrary.has(a), "ação existe: " + a)
	for a: String in BALL_ACTIONS:
		var c: AnimLibrary.Clip = AnimLibrary.get_clip(a)
		check(c != null and c.contacts.size() > 0, "ação com bola tem contact_time: " + a)
		if c:
			for t: float in c.contacts:
				check(t > 0.0 and t < c.duration, "contact_time dentro do clip: %s (%.2f)" % [a, t])
	for k: String in ALIASES:
		check(AnimLibrary.resolve(k) == ALIASES[k], "alias %s -> %s" % [k, ALIASES[k]])
	check(AnimLibrary.names_in("comemoracao").size() >= 12, "≥ 12 comemorações")
	check(AnimLibrary.names_in("drible").size() >= 10, "≥ 10 dribles")
	check(AnimLibrary.resolve("nao_existe") == "", "ação desconhecida resolve vazio")


## Executa cada ação até o fim (30 fps), conferindo duração, sinais, NaN e limites articulares.
func _test_actions(an: PlayerAnimator) -> void:
	for a: String in AnimLibrary.names():
		for foot: String in ["R", "L"]:
			_contacts = 0
			_finished.clear()
			an.set_locomotion(Vector3.ZERO, false, false)
			var params := {"foot": foot, "loops": 1}
			var dur: float = an.play(a, params)
			check(dur > 0.0, "duração > 0: %s/%s" % [a, foot])
			var clip: AnimLibrary.Clip = AnimLibrary.get_clip(a, foot)
			var steps: int = int(ceil(dur * 30.0)) + 3
			var bad_nan: bool = false
			var bad_limit: String = ""
			for i: int in steps:
				an.advance(1.0 / 30.0)
				var pose: Array[Quaternion] = an.get_pose()
				for b: int in pose.size():
					var q: Quaternion = pose[b]
					if is_nan(q.x) or is_nan(q.y) or is_nan(q.z) or is_nan(q.w) or absf(q.length() - 1.0) > 0.01:
						bad_nan = true
				var hp: Vector3 = an.get_hips_position()
				if is_nan(hp.x) or is_nan(hp.y) or is_nan(hp.z):
					bad_nan = true
				if bad_limit.is_empty():
					bad_limit = _limit_violation(pose)
			check(not bad_nan, "sem NaN/quaternion não normalizado: %s/%s" % [a, foot])
			check(bad_limit.is_empty(), "limites articulares: %s/%s %s" % [a, foot, bad_limit])
			check(_contacts == clip.contacts.size(), "contatos emitidos %s/%s: %d de %d" % [a, foot, _contacts,
				clip.contacts.size()])
			check(_finished.size() == 1 and _finished[0] == AnimLibrary.resolve(a), "finished emitido 1x: %s/%s (%s)" % [
				a, foot, str(_finished)])
			var cts: PackedFloat32Array = params.get("contact_times", PackedFloat32Array())
			check(cts.size() == clip.contacts.size() and float(params.get("duration", 0.0)) > 0.0,
				"params devolve duration/contact_times: " + a)
			an.stop(0.01)
			an.advance(0.05)


## Retorna "" se ok, ou descrição da violação. Joelho só dobra para trás, cotovelo só para frente, pescoço/cabeça
## e punhos dentro de faixas anatômicas.
func _limit_violation(pose: Array[Quaternion]) -> String:
	for b: int in [PlayerAnimator.SHIN_L, PlayerAnimator.SHIN_R]:
		var rv: Vector3 = _rotvec(pose[b])
		# dobra = rotação NEGATIVA em X (calcanhar para trás); torção/abdução do joelho limitadas
		if rv.x > 8.0 or rv.x < -165.0 or Vector2(rv.y, rv.z).length() > 30.0:
			return "joelho %s %s" % [AnimLibrary.BONES[b], str(rv)]
	for b: int in [PlayerAnimator.FARM_L, PlayerAnimator.FARM_R]:
		var rv2: Vector3 = _rotvec(pose[b])
		if rv2.x < -12.0 or rv2.x > 160.0 or Vector2(rv2.y, rv2.z).length() > 50.0:
			return "cotovelo %s %s" % [AnimLibrary.BONES[b], str(rv2)]
	for b: int in [PlayerAnimator.NECK, PlayerAnimator.HEAD, PlayerAnimator.HAND_L, PlayerAnimator.HAND_R,
			PlayerAnimator.FOOT_L, PlayerAnimator.FOOT_R]:
		var ang: float = rad_to_deg(pose[b].get_angle())
		if ang > 95.0 and ang < 265.0:
			return "%s gira %.0f°" % [AnimLibrary.BONES[b], ang]
	return ""


## Vetor de rotação (eixo × ângulo, graus) com ângulo em [0, 180].
static func _rotvec(q: Quaternion) -> Vector3:
	var qq: Quaternion = q if q.w >= 0.0 else -q
	var ang: float = qq.get_angle()
	if ang < 0.0001:
		return Vector3.ZERO
	return qq.get_axis() * rad_to_deg(ang)


func _test_contact_time(an: PlayerAnimator) -> void:
	for req: float in [0.15, 0.6]:
		_contacts = 0
		var params := {"contact_time": req}
		an.play("shoot", params)
		var t: float = 0.0
		var hit: float = -1.0
		for i: int in 120:
			an.advance(1.0 / 60.0)
			t += 1.0 / 60.0
			if _contacts > 0 and hit < 0.0:
				hit = t
		check(absf(hit - req) < 0.035, "contact_time %.2f respeitado (contato em %.3f s)" % [req, hit])
		var cts: PackedFloat32Array = params["contact_times"]
		check(cts.size() == 1 and absf(cts[0] - req) < 0.001, "contact_times devolvido = pedido")
	an.stop(0.01)
	an.advance(0.1)


func _test_mirror_and_ik(an: PlayerAnimator) -> void:
	var r: AnimLibrary.Clip = AnimLibrary.get_clip("shoot", "R")
	var l: AnimLibrary.Clip = AnimLibrary.get_clip("shoot", "L")
	check(r.contact_bones[0] == "FootR" and l.contact_bones[0] == "FootL", "espelho troca o pé de contato")
	var dl: AnimLibrary.Clip = AnimLibrary.get_clip("gk_dive_left")
	check(dl.hips_p[dl.hips_p.size() - 1].x < -1.0, "gk_dive_left desloca para a esquerda")
	# IK: com a bola deslocada 25 cm para o lado, o pé no contato fica mais perto dela.
	var expected: Vector3 = an.expected_ball_position(r)
	check(expected != Vector3.INF and expected.z < 0.1, "posição esperada da bola calculada (%s)" % str(expected))
	var ball: Vector3 = expected + Vector3(0.22, 0.0, -0.1)
	var d_ik: float = _foot_to_ball(an, "shoot", ball, true)
	var d_no: float = _foot_to_ball(an, "shoot", ball, false)
	check(d_ik < d_no - 0.08, "IK aproxima o pé da bola (%.3f com IK vs %.3f sem)" % [d_ik, d_no])


func _foot_to_ball(an: PlayerAnimator, action: String, ball: Vector3, use_ik: bool) -> float:
	var params := {"foot": "R"}
	if use_ik:
		params["ball_local"] = ball
	an.play(action, params)
	var c: AnimLibrary.Clip = AnimLibrary.get_clip(action)
	an.seek(c.contacts[0])
	an._fk(an.get_pose(), an.get_hips_position())
	var foot: Vector3 = an._gp[PlayerAnimator.FOOT_R] * an.avatar.rig_root.scale.x
	an.stop(0.01)
	an.advance(0.05)
	return Vector2(foot.x - ball.x, foot.z - ball.z).length()


## Locomoção: sem NaN, joelho nunca invertido, pé de apoio parado no mundo (sem deslizar).
func _test_locomotion(root: Node3D) -> void:
	var av: PlayerAvatar = _avatar(root, {})
	var an: PlayerAnimator = _animator(av)
	var dt: float = 1.0 / 60.0
	var worst_slip: float = 0.0
	for v: float in [1.4, 3.0, 5.5, 8.5]:
		for dir: Vector3 in [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(1, 0, 0)]:
			if dir.z > 0.0 and v > 5.0:
				continue
			av.position = Vector3.ZERO
			an.set_locomotion(dir * v, v > 7.0, false)
			an.snap_locomotion()
			var slip_sum: float = 0.0
			var slip_n: int = 0
			var prev: Array[Vector3] = [Vector3.INF, Vector3.INF]
			var bad: String = ""
			var s: float = av.rig_root.scale.x
			for i: int in 240:
				av.position += dir * v * dt
				an.advance(dt)
				var pose: Array[Quaternion] = an.get_pose()
				if bad.is_empty():
					bad = _limit_violation(pose)
				an._fk(pose, an.get_hips_position())
				for f: int in 2:
					var bi: int = PlayerAnimator.FOOT_L if f == 0 else PlayerAnimator.FOOT_R
					var p: Vector3 = av.position + an._gp[bi] * s
					var grounded: bool = p.y < an._ankle_h * s + 0.012
					if grounded and prev[f] != Vector3.INF and i > 60:
						slip_sum += Vector2(p.x - prev[f].x, p.z - prev[f].z).length() / dt
						slip_n += 1
					prev[f] = p if grounded else Vector3.INF
			var slip: float = slip_sum / maxf(slip_n, 1)
			var tag: String = "v=%.1f dir=%s" % [v, str(dir)]
			check(bad.is_empty(), "locomoção sem violar limites " + tag + " " + bad)
			check(slip_n > 10, "pé toca o chão na locomoção " + tag)
			worst_slip = maxf(worst_slip, slip / v)
			check(slip < 0.06 * v + 0.12, "pé de apoio não desliza %s (%.2f m/s)" % [tag, slip])
	print("  deslize do pé de apoio: pior caso %.1f%% da velocidade" % (worst_slip * 100.0))
	# toques de condução
	var touches: Array[int] = [0]
	an.dribble_touch.connect(func(_f: String) -> void: touches[0] += 1)
	an.set_locomotion(Vector3(0, 0, -4.0), false, true)
	an.snap_locomotion()
	for i: int in 180:
		an.advance(dt)
	check(touches[0] >= 2, "conduzindo a bola emite dribble_touch (%d em 3 s)" % touches[0])
	# olhar
	an.set_locomotion(Vector3.ZERO, false, false)
	an.look_at_target(av.global_position + Vector3(3, 1.6, 0))
	for i: int in 90:
		an.advance(dt)
	var head_yaw: float = an.get_pose()[PlayerAnimator.HEAD].get_euler().y + an.get_pose()[PlayerAnimator.NECK].get_euler().y
	check(head_yaw < -0.5, "cabeça vira para o alvo à direita (yaw %.2f)" % head_yaw)
	an.clear_look()
	av.queue_free()


func _test_lod(an: PlayerAnimator) -> void:
	an.set_update_rate(10.0)
	_contacts = 0
	_finished.clear()
	var dur: float = an.play("elastico")
	for i: int in int(dur * 60.0) + 4:
		an.advance(1.0 / 60.0)
	check(_contacts == 2 and _finished.size() == 1, "LOD 10 Hz mantém contatos e fim (%d, %d)" % [_contacts, _finished.size()])
	an.set_update_rate(0.0)
	an.set_detail(2)
	check(an.update_hz == 12.0, "detalhe 2 => 12 Hz")
	an.set_detail(0)
	check(an.update_hz == 0.0, "detalhe 0 => todo frame")


func _test_npc(root: Node3D) -> void:
	var list: Array = [CharacterFactory.referee(1), CharacterFactory.coach(), CharacterFactory.child(),
		CharacterFactory.scout()]
	var acts: Array[String] = ["ref_card", "handshake", "kid_kick", "scout_contract"]
	for i: int in list.size():
		var av: PlayerAvatar = list[i]
		root.add_child(av)
		var an: PlayerAnimator = _animator(av)
		_finished.clear()
		var dur: float = an.play(acts[i], {"color": "vermelho"})
		for k: int in int(dur * 30.0) + 3:
			an.advance(1.0 / 30.0)
		check(_finished.size() == 1, "personagem %s executa %s" % [av.name, acts[i]])
		av.queue_free()


## 22 jogadores + árbitro animando (locomoção variada + ações): custo de CPU do animador por frame.
func _test_performance(root: Node3D) -> void:
	var anims: Array[PlayerAnimator] = []
	for i: int in 23:
		var av: PlayerAvatar = CharacterFactory.referee(1) if i == 22 else _avatar(root, {"number": i + 1}, 1)
		if i == 22:
			root.add_child(av)
		av.position = Vector3((i % 6) * 3.0, 0, (i / 6) * 3.0)
		var an := PlayerAnimator.new()
		av.add_child(an)
		an.manual_update = true
		an.setup(av)
		anims.append(an)
	var acts: Array[String] = ["pass", "shoot", "pedalada", "header", "tackle", "gk_ready"]
	var results: Dictionary = {}
	for mode: String in ["completo", "lod"]:
		for i: int in anims.size():
			anims[i].set_detail(0 if mode == "completo" else (i % 3))
			anims[i].look_at_target(Vector3(10, 0.2, 5))
		var total_us: int = 0
		var frames: int = 240
		for f: int in frames:
			for i: int in anims.size():
				var an: PlayerAnimator = anims[i]
				var sp: float = fmod(float(i) * 1.3 + f * 0.01, 9.0)
				an.set_locomotion(Vector3(sin(f * 0.01 + i), 0, -1).normalized() * sp, sp > 7.0, i % 4 == 0)
				if (f + i * 7) % 90 == 0:
					an.play(acts[i % acts.size()])
			var t0: int = Time.get_ticks_usec()
			for an: PlayerAnimator in anims:
				an.advance(1.0 / 60.0)
			total_us += Time.get_ticks_usec() - t0
		results[mode] = float(total_us) / frames / 1000.0
	print("  custo do animador (23 personagens, headless): %.2f ms/frame completo, %.2f ms/frame com LOD misto" % [
		results["completo"], results["lod"]])
	check(float(results["completo"]) < 12.0, "23 personagens animando em < 12 ms/frame (%.2f ms)" % results["completo"])
	check(float(results["lod"]) < float(results["completo"]), "LOD reduz o custo")
	for an: PlayerAnimator in anims:
		an.avatar.queue_free()
