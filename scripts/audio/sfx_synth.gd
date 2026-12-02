class_name SfxSynth
extends RefCounted
## Síntese simples de sons em código (AudioStreamWAV 16 bits mono).
## Base usada pelo AudioManager para os sons iniciais; o agente de Áudio pode expandir/substituir.
##
##   var s: AudioStreamWAV = SfxSynth.from_samples(samples, 22050, loop)
##   SfxSynth.whistle(0.35)   SfxSynth.click()   SfxSynth.kick()   SfxSynth.crowd_loop(2.0)

const RATE := 22050


## Converte amostras float (-1..1) em AudioStreamWAV.
static func from_samples(samples: PackedFloat32Array, rate: int = RATE, loop: bool = false) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for i: int in samples.size():
		bytes.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = samples.size()
	return wav


## Envelope ataque/decaimento exponencial.
static func _env(t: float, attack: float, decay: float) -> float:
	if t < attack:
		return t / maxf(attack, 0.0001)
	return exp(-(t - attack) / maxf(decay, 0.0001))


## Clique curto de interface.
static func click(freq: float = 1700.0, duration: float = 0.045) -> AudioStreamWAV:
	var n: int = int(duration * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i: int in n:
		var t: float = float(i) / RATE
		s[i] = sin(TAU * freq * t) * _env(t, 0.002, 0.012) * 0.55
	return from_samples(s)


## Dois tons em sequência (confirmar: sobe; voltar: desce).
static func two_tone(f1: float, f2: float, duration: float = 0.14) -> AudioStreamWAV:
	var n: int = int(duration * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var half: float = duration * 0.5
	var phase: float = 0.0
	for i: int in n:
		var t: float = float(i) / RATE
		var f: float = f1 if t < half else f2
		phase += TAU * f / RATE
		var local_t: float = t if t < half else t - half
		var tone: float = sin(phase) + 0.25 * sin(phase * 2.0)
		s[i] = tone * _env(local_t, 0.004, 0.05) * 0.4
	return from_samples(s)


## Apito do árbitro: tom agudo com trinado (a "bolinha" do apito) e um pouco de sopro.
static func whistle(duration: float = 0.35, freq: float = 2850.0, seed_value: int = 7) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var n: int = int(duration * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase: float = 0.0
	for i: int in n:
		var t: float = float(i) / RATE
		var trill: float = 1.0 + 0.035 * sin(TAU * 38.0 * t)
		phase += TAU * freq * trill / RATE
		var amp: float = minf(t / 0.015, 1.0) * minf((duration - t) / 0.04, 1.0)
		var breath: float = rng.randf_range(-1.0, 1.0) * 0.06
		s[i] = (sin(phase) * 0.8 + sin(phase * 2.0) * 0.12 + breath) * amp * 0.5
	return from_samples(s)


## Chute na bola: "tum" grave com queda de frequência + estalo de ruído.
static func kick(seed_value: int = 3) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var duration: float = 0.16
	var n: int = int(duration * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var phase: float = 0.0
	for i: int in n:
		var t: float = float(i) / RATE
		var f: float = lerpf(150.0, 55.0, minf(t / 0.08, 1.0))
		phase += TAU * f / RATE
		var body: float = sin(phase) * _env(t, 0.001, 0.05)
		var snap: float = rng.randf_range(-1.0, 1.0) * _env(t, 0.0005, 0.008)
		s[i] = (body * 0.85 + snap * 0.5) * 0.8
	return from_samples(s)


## Ruído de torcida em loop (ruído filtrado com "ondas" lentas). O fim casa com o início.
static func crowd_loop(duration: float = 2.0, seed_value: int = 11) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var n: int = int(duration * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp1: float = 0.0
	var lp2: float = 0.0
	# Pré-aquece o filtro para não começar do zero (evita estalo no loop).
	for i: int in 2000:
		var w: float = rng.randf_range(-1.0, 1.0)
		lp1 += (w - lp1) * 0.18
		lp2 += (lp1 - lp2) * 0.35
	for i: int in n:
		var t: float = float(i) / RATE
		var w: float = rng.randf_range(-1.0, 1.0)
		lp1 += (w - lp1) * 0.18
		lp2 += (lp1 - lp2) * 0.35
		# Modulações periódicas no comprimento do loop (múltiplos inteiros de 1/duration).
		var swell: float = 0.75 + 0.15 * sin(TAU * t / duration) + 0.1 * sin(TAU * 3.0 * t / duration + 1.3)
		s[i] = lp2 * swell * 1.6
	# Crossfade curto entre fim e início.
	var xf: int = int(0.05 * RATE)
	for i: int in xf:
		var k: float = float(i) / xf
		s[n - xf + i] = lerpf(s[n - xf + i], s[i], k)
	return from_samples(s, RATE, true)
