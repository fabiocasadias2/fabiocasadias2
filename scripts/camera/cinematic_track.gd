class_name CinematicTrack
extends RefCounted
## Linha do tempo de uma cinemática (Agente 6): uma sequência de PLANOS (Shot) com duração, movimento de câmera
## (posições inicial/final, órbita ou trilho com vários pontos), alvo do olhar, FOV, rolagem, faixas de cinema,
## fade, legenda e blend (transição suave a partir do fim do plano anterior; 0 = corte seco).
## Posições e alvos podem ser fixos (mundo) ou presos a nós (seguem personagens/bola ao vivo).
## A amostragem (`sample(t)`) não aloca memória: escreve em out_pos/out_look/out_fov/out_roll/out_letterbox/out_fade.
##
## Exemplo:
##   var tr := CinematicTrack.new()
##   tr.shot(3.0).move(Vector3(0, 2, 10), Vector3(4, 2, 8)).look(Vector3.ZERO).fov(50, 42).fades(0.6, 0.0)
##   tr.shot(4.0).orbit_around(jogador, 3.5, 1.6, 0.0, 1.2).look_at_node(jogador, Vector3(0, 1.5, 0)).with_blend(0.8)
##   camera_rig.play_track(tr)        # ou CinematicPlayer.play(tr) fora da partida

enum Ease { LINEAR, SMOOTH, IN, OUT }


class Shot:
	extends RefCounted
	var duration: float = 2.0
	var blend: float = 0.0
	var ease_mode: int = Ease.SMOOTH
	var pos0: Vector3 = Vector3(0, 10, 20)
	var pos1: Vector3 = Vector3(0, 10, 20)
	var rail: PackedVector3Array = PackedVector3Array()   # trilho com vários pontos (Catmull-Rom); vazio = pos0→pos1
	var look0: Vector3 = Vector3.ZERO
	var look1: Vector3 = Vector3.ZERO
	var fov0: float = 50.0
	var fov1: float = 50.0
	var roll0: float = 0.0
	var roll1: float = 0.0
	var anchor: Node3D = null            # posições relativas à posição global deste nó
	var look_node: Node3D = null         # olhar = posição global do nó + look0→look1
	var is_orbit: bool = false
	var orbit_r: Vector2 = Vector2(4, 4)        # raio inicial/final
	var orbit_h: Vector2 = Vector2(1.6, 1.6)    # altura inicial/final
	var orbit_a: Vector2 = Vector2(0, 1)        # ângulo inicial/final (rad, 0 = +Z do centro)
	var letterbox: float = 0.0
	var fade_in: float = 0.0
	var fade_out: float = 0.0
	var caption: String = ""
	var sub_caption: String = ""
	var callback: Callable = Callable()
	var tag: String = ""

	func move(a: Vector3, b: Variant = null) -> Shot:
		pos0 = a
		pos1 = a if b == null else b as Vector3
		return self

	func along(points: PackedVector3Array) -> Shot:
		rail = points
		if points.size() > 0:
			pos0 = points[0]
			pos1 = points[points.size() - 1]
		return self

	func look(a: Vector3, b: Variant = null) -> Shot:
		look0 = a
		look1 = a if b == null else b as Vector3
		return self

	func fov(a: float, b: float = -1.0) -> Shot:
		fov0 = a
		fov1 = a if b < 0.0 else b
		return self

	func roll(a: float, b: float = 0.0) -> Shot:
		roll0 = a
		roll1 = b
		return self

	func anchored(n: Node3D) -> Shot:
		anchor = n
		return self

	func look_at_node(n: Node3D, off0: Vector3 = Vector3.ZERO, off1: Variant = null) -> Shot:
		look_node = n
		look0 = off0
		look1 = off0 if off1 == null else off1 as Vector3
		return self

	## Órbita em volta do nó (ou do ponto fixo em pos0 se `center` for null).
	func orbit_around(center: Node3D, radius: float, height: float, a0: float, a1: float,
			radius_end: float = -1.0, height_end: float = -1.0) -> Shot:
		is_orbit = true
		anchor = center
		orbit_r = Vector2(radius, radius if radius_end < 0.0 else radius_end)
		orbit_h = Vector2(height, height if height_end < 0.0 else height_end)
		orbit_a = Vector2(a0, a1)
		return self

	func orbit_point(center: Vector3, radius: float, height: float, a0: float, a1: float,
			radius_end: float = -1.0, height_end: float = -1.0) -> Shot:
		orbit_around(null, radius, height, a0, a1, radius_end, height_end)
		pos0 = center
		pos1 = center
		return self

	func with_blend(seconds: float) -> Shot:
		blend = maxf(seconds, 0.0)
		return self

	func eased(e: int) -> Shot:
		ease_mode = e
		return self

	func bars(amount: float = 0.11) -> Shot:
		letterbox = amount
		return self

	func fades(in_s: float, out_s: float = 0.0) -> Shot:
		fade_in = in_s
		fade_out = out_s
		return self

	func with_caption(text: String, sub: String = "") -> Shot:
		caption = text
		sub_caption = sub
		return self

	func on_start(c: Callable) -> Shot:
		callback = c
		return self

	func tagged(t: String) -> Shot:
		tag = t
		return self


var shots: Array[Shot] = []
var name: String = ""
## Resultado da última amostragem.
var out_pos: Vector3 = Vector3.ZERO
var out_look: Vector3 = Vector3.FORWARD
var out_fov: float = 50.0
var out_roll: float = 0.0
var out_letterbox: float = 0.0
var out_fade: float = 0.0
var out_index: int = 0

var _sp: Vector3
var _sl: Vector3
var _sf: float
var _sr: float


func _init(p_name: String = "") -> void:
	name = p_name


func shot(duration: float) -> Shot:
	var s := Shot.new()
	s.duration = maxf(duration, 0.05)
	shots.append(s)
	return s


func total_duration() -> float:
	var d: float = 0.0
	for s: Shot in shots:
		d += s.duration
	return d


func is_empty() -> bool:
	return shots.is_empty()


## Índice do plano no instante t e tempo local dentro dele (em out_index / devolvido).
func locate(t: float) -> float:
	var acc: float = 0.0
	for i: int in shots.size():
		var d: float = shots[i].duration
		if t < acc + d or i == shots.size() - 1:
			out_index = i
			return clampf(t - acc, 0.0, d)
		acc += d
	out_index = 0
	return 0.0


func sample(t: float) -> void:
	if shots.is_empty():
		return
	var lt: float = locate(t)
	var i: int = out_index
	var s: Shot = shots[i]
	_sample_shot(s, lt)
	var p: Vector3 = _sp
	var l: Vector3 = _sl
	var f: float = _sf
	var r: float = _sr
	if s.blend > 0.0 and i > 0 and lt < s.blend:
		var prev: Shot = shots[i - 1]
		_sample_shot(prev, prev.duration)
		var w: float = smoothstep(0.0, 1.0, lt / s.blend)
		p = _sp.lerp(p, w)
		l = _sl.lerp(l, w)
		f = lerpf(_sf, f, w)
		r = lerpf(_sr, r, w)
	out_pos = p
	out_look = l
	out_fov = f
	out_roll = r
	out_letterbox = s.letterbox
	if s.blend > 0.0 and i > 0 and lt < s.blend:
		out_letterbox = lerpf(shots[i - 1].letterbox, s.letterbox, lt / s.blend)
	out_fade = 0.0
	if s.fade_in > 0.0 and lt < s.fade_in:
		out_fade = 1.0 - lt / s.fade_in
	if s.fade_out > 0.0 and lt > s.duration - s.fade_out:
		out_fade = maxf(out_fade, (lt - (s.duration - s.fade_out)) / s.fade_out)


static func ease_value(u: float, mode: int) -> float:
	u = clampf(u, 0.0, 1.0)
	match mode:
		Ease.LINEAR:
			return u
		Ease.IN:
			return u * u
		Ease.OUT:
			return 1.0 - (1.0 - u) * (1.0 - u)
	return u * u * (3.0 - 2.0 * u)


func _sample_shot(s: Shot, lt: float) -> void:
	var u: float = ease_value(lt / s.duration, s.ease_mode)
	var base: Vector3 = Vector3.ZERO
	if s.anchor != null and is_instance_valid(s.anchor):
		base = s.anchor.global_position
	if s.is_orbit:
		var c: Vector3 = base if s.anchor != null else s.pos0
		var a: float = lerpf(s.orbit_a.x, s.orbit_a.y, u)
		var rr: float = lerpf(s.orbit_r.x, s.orbit_r.y, u)
		_sp = c + Vector3(sin(a) * rr, lerpf(s.orbit_h.x, s.orbit_h.y, u), cos(a) * rr)
	elif s.rail.size() >= 2:
		_sp = base + _rail_point(s.rail, u)
	else:
		_sp = base + s.pos0.lerp(s.pos1, u)
	var lo: Vector3 = s.look0.lerp(s.look1, u)
	if s.look_node != null and is_instance_valid(s.look_node):
		_sl = s.look_node.global_position + lo
	elif s.anchor != null and is_instance_valid(s.anchor):
		_sl = base + lo
	else:
		_sl = lo
	_sf = lerpf(s.fov0, s.fov1, u)
	_sr = lerpf(s.roll0, s.roll1, u)


static func _rail_point(pts: PackedVector3Array, u: float) -> Vector3:
	var n: int = pts.size()
	var f: float = u * float(n - 1)
	var i: int = mini(int(f), n - 2)
	var w: float = f - float(i)
	var p0: Vector3 = pts[maxi(i - 1, 0)]
	var p1: Vector3 = pts[i]
	var p2: Vector3 = pts[i + 1]
	var p3: Vector3 = pts[mini(i + 2, n - 1)]
	return p1.cubic_interpolate(p2, p0, p3, w)
