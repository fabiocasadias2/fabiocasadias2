class_name MatchReplay
extends Node
## Replay curto (Agente 5): buffer circular barato (20 Hz, 10 s) com posição/orientação dos jogadores e a posição
## da bola, em arrays empacotados pré-alocados (sem alocação por quadro). `play_last(s)` reproduz os últimos s
## segundos movendo só os nós visuais (a simulação fica parada no estado de comemoração); a locomoção do
## PlayerAnimator é reconstruída a partir da velocidade gravada. A câmera provisória usa o modo "replay".

const HZ := 20.0
const SECONDS := 10.0
const MAX_ENT := 24

var engine: Node = null
var playing: bool = false
var frames: int = int(HZ * SECONDS)
var _pos: PackedVector3Array = PackedVector3Array()
var _yaw: PackedFloat32Array = PackedFloat32Array()
var _ball: PackedVector3Array = PackedVector3Array()
var _ents: Array[Footballer] = []
var _head: int = 0
var _count: int = 0
var _acc: float = 0.0
var _play_t: float = 0.0
var _play_len: float = 0.0
var _start: int = 0


func setup(e: Node) -> void:
	engine = e
	name = "Replay"
	_pos.resize(frames * MAX_ENT)
	_yaw.resize(frames * MAX_ENT)
	_ball.resize(frames)


func record(dt: float) -> void:
	_acc += dt
	if _acc < 1.0 / HZ:
		return
	_acc = 0.0
	var ps: Array[Footballer] = engine.all_players
	if _ents.size() != ps.size() or (ps.size() > 0 and _ents[0] != ps[0]):
		_ents = ps.duplicate()
	var base: int = _head * MAX_ENT
	for i: int in mini(ps.size(), MAX_ENT):
		var p: Footballer = ps[i]
		_pos[base + i] = p.pos
		_yaw[base + i] = p.rotation.y
	_ball[_head] = engine.ball.pos
	_head = (_head + 1) % frames
	_count = mini(_count + 1, frames)


func play_last(seconds: float) -> void:
	var n: int = mini(int(seconds * HZ), _count)
	if n < 4:
		return
	_ents = (engine.all_players as Array[Footballer]).duplicate()
	_start = (_head - n + frames) % frames
	_play_len = n / HZ
	_play_t = 0.0
	playing = true
	engine.ball.frozen_visual = true


func stop() -> void:
	if not playing:
		return
	playing = false
	engine.ball.frozen_visual = false
	engine.on_replay_finished()


func _process(delta: float) -> void:
	if not playing:
		return
	_play_t += delta * 0.6
	if _play_t >= _play_len - 1.0 / HZ:
		stop()
		return
	var f: float = _play_t * HZ
	var i0: int = (_start + int(f)) % frames
	var i1: int = (i0 + 1) % frames
	var w: float = f - floor(f)
	for i: int in mini(_ents.size(), MAX_ENT):
		var p: Footballer = _ents[i]
		if not is_instance_valid(p):
			continue
		var a: Vector3 = _pos[i0 * MAX_ENT + i]
		var b: Vector3 = _pos[i1 * MAX_ENT + i]
		var cur: Vector3 = a.lerp(b, w)
		p.global_position = cur
		p.rotation.y = lerp_angle(_yaw[i0 * MAX_ENT + i], _yaw[i1 * MAX_ENT + i], w)
		if p.anim:
			var v: Vector3 = (b - a) * HZ * 0.6
			p.anim.set_locomotion(p.global_basis.inverse() * v, v.length() > 6.0, false)
	var ball: Ball = engine.ball
	var bpos: Vector3 = _ball[i0].lerp(_ball[i1], w)
	ball.global_position = bpos
