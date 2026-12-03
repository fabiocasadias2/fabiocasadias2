class_name MatchReplay
extends Node
## Replay curto (Agente 5): buffer circular barato (20 Hz, 10 s) com posição/orientação dos jogadores e a posição
## da bola, em arrays empacotados pré-alocados (sem alocação por quadro). `play_last(s)` reproduz os últimos s
## segundos movendo só os nós visuais (a simulação fica parada no estado de comemoração); a locomoção do
## PlayerAnimator é reconstruída a partir da velocidade gravada. A câmera provisória usa o modo "replay".
##
## Ações (Agente 5B): cada clip disparado por um jogador (chute, passe, drible, carrinho, mergulho, cabeceio,
## comemoração, domínio...) vira um evento com carimbo de tempo em outro buffer circular empacotado
## (`note_action`, chamado por Footballer). No replay os animadores passam a `manual_update` e avançam em câmera
## lenta (`advance(delta * SLOWMO)`); quando o tempo de reprodução cruza um evento, o clip é tocado de novo com
## os mesmos parâmetros (um Dictionary reaproveitado — nada é alocado por quadro).

const HZ := 20.0
const SECONDS := 10.0
const MAX_ENT := 24
const MAX_EV := 256
const SLOWMO := 0.6
## Flags de _ev_flags: quais parâmetros opcionais o evento tem.
const F_DIR_F := 1
const F_DIR_V := 2
const F_BALL := 4
const F_HEIGHT := 8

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
var _ftime: PackedFloat32Array = PackedFloat32Array()
var _rec_t: float = 0.0
var _ev_t: PackedFloat32Array = PackedFloat32Array()
var _ev_ent: PackedInt32Array = PackedInt32Array()
var _ev_clip: PackedStringArray = PackedStringArray()
var _ev_foot: PackedStringArray = PackedStringArray()
## speed, contact_time, power, height, loops por evento (5 floats)
var _ev_num: PackedFloat32Array = PackedFloat32Array()
var _ev_vec: PackedVector3Array = PackedVector3Array()   # direction, ball_local (2 por evento)
var _ev_flags: PackedByteArray = PackedByteArray()
var _ev_head: int = 0
var _ev_count: int = 0
var _ev_next: int = 0        # quantos eventos (desde o primeiro do trecho) já foram reproduzidos
var _ev_first: int = 0       # índice circular do primeiro evento do trecho
var _ev_n: int = 0           # eventos no trecho
var _play_base: float = 0.0
var _params: Dictionary = {}
## Diagnóstico/testes: ações gravadas e reproduzidas no último replay.
var actions_recorded: int = 0
var actions_replayed: int = 0
var last_replayed: String = ""


func setup(e: Node) -> void:
	engine = e
	name = "Replay"
	_pos.resize(frames * MAX_ENT)
	_yaw.resize(frames * MAX_ENT)
	_ball.resize(frames)
	_ftime.resize(frames)
	_ev_t.resize(MAX_EV)
	_ev_ent.resize(MAX_EV)
	_ev_clip.resize(MAX_EV)
	_ev_foot.resize(MAX_EV)
	_ev_num.resize(MAX_EV * 5)
	_ev_vec.resize(MAX_EV * 2)
	_ev_flags.resize(MAX_EV)


## Gancho do Footballer: o jogador `fb` começou o clip `clip` com `params` (só eventos — não roda por quadro).
func note_action(fb: Node, clip: String, params: Dictionary) -> void:
	if playing:
		return
	var idx: int = (engine.all_players as Array[Footballer]).find(fb)
	if idx < 0 or idx >= MAX_ENT:
		return
	var i: int = _ev_head
	_ev_t[i] = _rec_t
	_ev_ent[i] = idx
	_ev_clip[i] = clip
	_ev_foot[i] = str(params.get("foot", ""))
	var b: int = i * 5
	_ev_num[b] = float(params.get("speed", 1.0))
	_ev_num[b + 1] = float(params.get("contact_time", -1.0))
	_ev_num[b + 2] = float(params.get("power", 0.5))
	_ev_num[b + 3] = float(params.get("height", 0.0))
	_ev_num[b + 4] = float(params.get("loops", 0))
	var fl: int = 0
	var dv: Variant = params.get("direction", null)
	if dv is float or dv is int:
		fl |= F_DIR_F
		_ev_vec[i * 2] = Vector3(float(dv), 0, 0)
	elif dv is Vector3:
		fl |= F_DIR_V
		_ev_vec[i * 2] = dv
	elif dv is Vector2:
		fl |= F_DIR_V
		_ev_vec[i * 2] = Vector3((dv as Vector2).x, 0, (dv as Vector2).y)
	var bl: Variant = params.get("ball_local", null)
	if bl is Vector3:
		fl |= F_BALL
		_ev_vec[i * 2 + 1] = bl
	if params.has("height"):
		fl |= F_HEIGHT
	_ev_flags[i] = fl
	_ev_head = (_ev_head + 1) % MAX_EV
	_ev_count = mini(_ev_count + 1, MAX_EV)
	actions_recorded += 1


func record(dt: float) -> void:
	_rec_t += dt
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
	_ftime[_head] = _rec_t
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
	_play_base = _ftime[_start]
	# trecho de eventos: do mais antigo ainda no buffer com t >= início do replay
	_ev_first = (_ev_head - _ev_count + MAX_EV) % MAX_EV
	_ev_n = 0
	var skipped: int = 0
	for k: int in _ev_count:
		var j: int = (_ev_first + k) % MAX_EV
		if _ev_t[j] < _play_base:
			skipped += 1
	_ev_first = (_ev_first + skipped) % MAX_EV
	_ev_n = _ev_count - skipped
	_ev_next = 0
	actions_replayed = 0
	playing = true
	engine.ball.frozen_visual = true
	for p: Footballer in _ents:
		if is_instance_valid(p) and p.anim:
			p.anim.manual_update = true
			p.anim.stop(0.12)


func stop() -> void:
	if not playing:
		return
	playing = false
	engine.ball.frozen_visual = false
	for p: Footballer in _ents:
		if is_instance_valid(p) and p.anim:
			p.anim.manual_update = false
			p.anim.stop(0.2)
	engine.on_replay_finished()


func _process(delta: float) -> void:
	if not playing:
		return
	step_playback(delta)


## Avança a reprodução `delta` segundos de tempo real (também usado pelos testes sem visual).
func step_playback(delta: float) -> void:
	_play_t += delta * SLOWMO
	_fire_events(_play_base + _play_t)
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
			var v: Vector3 = (b - a) * HZ
			p.anim.set_locomotion(p.global_basis.inverse() * v, v.length() > 6.0, false)
			p.anim.advance(delta * SLOWMO)
	var ball: Ball = engine.ball
	var bpos: Vector3 = _ball[i0].lerp(_ball[i1], w)
	ball.global_position = bpos


func _fire_events(t_now: float) -> void:
	while _ev_next < _ev_n:
		var i: int = (_ev_first + _ev_next) % MAX_EV
		if _ev_t[i] > t_now:
			return
		_ev_next += 1
		var e: int = _ev_ent[i]
		if e >= _ents.size():
			continue
		var p: Footballer = _ents[e]
		if not is_instance_valid(p):
			continue
		actions_replayed += 1
		last_replayed = _ev_clip[i]
		if p.anim == null:
			continue
		_params.clear()
		var b: int = i * 5
		_params["speed"] = _ev_num[b]
		if _ev_num[b + 1] > 0.0:
			_params["contact_time"] = _ev_num[b + 1]
		_params["power"] = _ev_num[b + 2]
		_params["loops"] = int(_ev_num[b + 4])
		if _ev_foot[i] != "":
			_params["foot"] = _ev_foot[i]
		var fl: int = _ev_flags[i]
		if fl & F_HEIGHT:
			_params["height"] = _ev_num[b + 3]
		if fl & F_DIR_F:
			_params["direction"] = _ev_vec[i * 2].x
		elif fl & F_DIR_V:
			_params["direction"] = _ev_vec[i * 2]
		if fl & F_BALL:
			_params["ball_local"] = _ev_vec[i * 2 + 1]
		p.anim.play(_ev_clip[i], _params)
