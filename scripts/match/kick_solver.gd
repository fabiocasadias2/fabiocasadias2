class_name KickSolver
extends RefCounted
## Cálculo da velocidade de lançamento da bola (Agente 5). Tudo estático e determinístico.
## Compensa arrasto e efeito simulando o voo com Ball.simulate_air e corrigindo (método do tiro, 3 iterações).


## Passe rasteiro de `from` até `to` chegando com `arrive` m/s.
static func ground_pass(from: Vector3, to: Vector3, arrive: float) -> Vector3:
	var d := Vector3(to.x - from.x, 0.0, to.z - from.z)
	var dist: float = d.length()
	if dist < 0.05:
		return Vector3.ZERO
	var v0: float = Ball.ground_speed_for(dist, arrive)
	return d / dist * v0


## Bola aérea de `from` para chegar em `to` (posição 3D) em `flight` s, com efeito `spin`.
static func air_to_point(from: Vector3, to: Vector3, flight: float, spin: Vector3 = Vector3.ZERO) -> Vector3:
	flight = maxf(flight, 0.1)
	var v: Vector3 = (to - from) / flight
	v.y += 0.5 * Consts.GRAVITY * flight
	for i: int in 3:
		var end: Vector3 = Ball.simulate_air(from, v, spin, flight)
		v += (to - end) / flight
	return v


## Tempo de voo "natural" de um lançamento (cruzamento/lançamento): cresce com a distância e com a altura desejada.
static func lob_flight_time(dist: float, loft: float) -> float:
	# loft 0 = tenso/baixo, 1 = bem alto
	return clampf(0.55 + dist * lerpf(0.028, 0.05, loft), 0.6, 3.2)


## Chute: velocidade `speed` mirando `target` (no plano do gol), com efeito `spin`.
static func shot(from: Vector3, target: Vector3, speed: float, spin: Vector3 = Vector3.ZERO) -> Vector3:
	var dist: float = from.distance_to(target)
	var t: float = dist / maxf(speed * 0.92, 1.0)
	return air_to_point(from, target, t, spin)


## Gira um vetor no plano horizontal (rad, + = anti-horário visto de cima).
static func rotate_y(v: Vector3, ang: float) -> Vector3:
	return v.rotated(Vector3.UP, ang)
