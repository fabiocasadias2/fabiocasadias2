extends Node
## AudioManager — esqueleto funcional de áudio (autoload "AudioManager").
## Core criou; o agente de ÁUDIO completa (mais sons, cânticos, narração, música).
##
## Barramentos (criados em código se não existirem): Master, Music, SFX, Crowd, Commentary.
## Volumes ligados a Settings (seção "audio": master/music/sfx/crowd/commentary 0..1).
##
##   AudioManager.play_sfx("kick")                          # 2D
##   AudioManager.play_sfx("kick", bola.global_position)    # 3D posicional
##   AudioManager.play_ui("ui_click")
##   AudioManager.set_crowd_intensity(0.0..1.0)             # torcida em loop (0 = silêncio)
##   AudioManager.play_music(stream_ou_nome) / stop_music()
##   AudioManager.register_sound("nome", stream, volume_db)  # registro de sons (agente de Áudio)
##
## Sons iniciais sintetizados (SfxSynth): ui_click, ui_confirm, ui_back, whistle_short,
## whistle_long, whistle_end (3 apitos), kick, crowd_loop.

const BUSES: Dictionary = {
	"Music": "music",
	"SFX": "sfx",
	"Crowd": "crowd",
	"Commentary": "commentary",
}
const POOL_2D := 12
const POOL_3D := 16

## nome -> {stream: AudioStream, volume_db: float, bus: String}
var _sounds: Dictionary = {}
var _pool_2d: Array[AudioStreamPlayer] = []
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _music: AudioStreamPlayer
var _crowd: AudioStreamPlayer
var _crowd_target: float = 0.0
var _crowd_level: float = 0.0
var _music_tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	ensure_buses()
	_register_default_sounds()
	for i: int in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.name = "Sfx2D_%d" % i
		p.bus = "SFX"
		add_child(p)
		_pool_2d.append(p)
	for i: int in POOL_3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.name = "Sfx3D_%d" % i
		p3.bus = "SFX"
		p3.unit_size = 12.0
		p3.max_distance = 140.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_pool_3d.append(p3)
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	_music.bus = "Music"
	add_child(_music)
	_crowd = AudioStreamPlayer.new()
	_crowd.name = "Crowd"
	_crowd.bus = "Crowd"
	_crowd.volume_db = -80.0
	add_child(_crowd)
	apply_volumes()
	Settings.changed.connect(_on_settings_changed)


## Cria os barramentos que faltarem (todos mandam para Master).
func ensure_buses() -> void:
	for bus_name: String in BUSES.keys():
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func apply_volumes() -> void:
	_set_bus_volume("Master", Settings.volume("master"))
	for bus_name: String in BUSES.keys():
		_set_bus_volume(bus_name, Settings.volume(BUSES[bus_name]))


func _set_bus_volume(bus_name: String, linear: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.001)))


func _on_settings_changed(section: String, _key: String) -> void:
	if section == "audio":
		apply_volumes()


# ------------------------------------------------------------------------------------ Registro

func register_sound(sound_name: String, stream: AudioStream, volume_db: float = 0.0, bus: String = "SFX") -> void:
	if stream == null:
		push_warning("AudioManager: stream nulo para '%s'" % sound_name)
		return
	_sounds[sound_name] = {"stream": stream, "volume_db": volume_db, "bus": bus}


func has_sound(sound_name: String) -> bool:
	return _sounds.has(sound_name)


func get_sound(sound_name: String) -> AudioStream:
	return _sounds[sound_name]["stream"] if _sounds.has(sound_name) else null


func sound_names() -> Array:
	return _sounds.keys()


func _register_default_sounds() -> void:
	register_sound("ui_click", SfxSynth.click(), -4.0)
	register_sound("ui_confirm", SfxSynth.two_tone(880.0, 1320.0), -6.0)
	register_sound("ui_back", SfxSynth.two_tone(740.0, 494.0), -6.0)
	register_sound("whistle_short", SfxSynth.whistle(0.32), -3.0)
	register_sound("whistle_long", SfxSynth.whistle(1.1), -3.0)
	register_sound("whistle_end", _three_whistles(), -3.0)
	register_sound("kick", SfxSynth.kick(), 0.0)
	register_sound("crowd_loop", SfxSynth.crowd_loop(2.0), 0.0, "Crowd")


func _three_whistles() -> AudioStreamWAV:
	var parts: Array[AudioStreamWAV] = [SfxSynth.whistle(0.28, 2850.0, 1), SfxSynth.whistle(0.28, 2850.0, 2), SfxSynth.whistle(0.9, 2850.0, 3)]
	var gap := PackedByteArray()
	gap.resize(int(0.12 * SfxSynth.RATE) * 2)
	var data := PackedByteArray()
	for i: int in parts.size():
		data.append_array(parts[i].data)
		if i < parts.size() - 1:
			data.append_array(gap)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SfxSynth.RATE
	wav.data = data
	return wav


# ------------------------------------------------------------------------------------ Tocar

## Toca um som registrado. `position` = Vector3.INF => 2D; senão 3D posicional.
## Retorna o player usado (ou null se o som não existir).
func play_sfx(sound_name: String, position: Vector3 = Vector3.INF, volume_db: float = 0.0, pitch: float = 1.0) -> Node:
	if not _sounds.has(sound_name):
		push_warning("AudioManager: som não registrado '%s'" % sound_name)
		return null
	var entry: Dictionary = _sounds[sound_name]
	if position == Vector3.INF:
		var p: AudioStreamPlayer = _free_player_2d()
		p.stream = entry["stream"]
		p.bus = entry["bus"]
		p.volume_db = float(entry["volume_db"]) + volume_db
		p.pitch_scale = maxf(pitch, 0.01)
		p.play()
		return p
	var p3: AudioStreamPlayer3D = _free_player_3d()
	p3.stream = entry["stream"]
	p3.bus = entry["bus"]
	p3.volume_db = float(entry["volume_db"]) + volume_db
	p3.pitch_scale = maxf(pitch, 0.01)
	p3.global_position = position
	p3.play()
	return p3


func play_ui(sound_name: String) -> void:
	play_sfx(sound_name)


func play_commentary(sound_name: String, volume_db: float = 0.0) -> void:
	if not _sounds.has(sound_name):
		return
	var p: AudioStreamPlayer = _free_player_2d()
	p.stream = _sounds[sound_name]["stream"]
	p.bus = "Commentary"
	p.volume_db = float(_sounds[sound_name]["volume_db"]) + volume_db
	p.pitch_scale = 1.0
	p.play()


func _free_player_2d() -> AudioStreamPlayer:
	for p: AudioStreamPlayer in _pool_2d:
		if not p.playing:
			return p
	# Todos ocupados: reaproveita o que está tocando há mais tempo.
	var oldest: AudioStreamPlayer = _pool_2d[0]
	for p: AudioStreamPlayer in _pool_2d:
		if p.get_playback_position() > oldest.get_playback_position():
			oldest = p
	return oldest


func _free_player_3d() -> AudioStreamPlayer3D:
	for p: AudioStreamPlayer3D in _pool_3d:
		if not p.playing:
			return p
	var oldest: AudioStreamPlayer3D = _pool_3d[0]
	for p: AudioStreamPlayer3D in _pool_3d:
		if p.get_playback_position() > oldest.get_playback_position():
			oldest = p
	return oldest


func stop_all_sfx() -> void:
	for p: AudioStreamPlayer in _pool_2d:
		p.stop()
	for p3: AudioStreamPlayer3D in _pool_3d:
		p3.stop()


# ------------------------------------------------------------------------------------ Música

## Toca música (AudioStream ou nome registrado) com fade.
func play_music(stream_or_name: Variant, fade: float = 1.0) -> void:
	var stream: AudioStream = null
	if stream_or_name is AudioStream:
		stream = stream_or_name
	elif stream_or_name is String:
		stream = get_sound(stream_or_name)
	if stream == null:
		return
	if _music_tween:
		_music_tween.kill()
	_music.stream = stream
	_music.volume_db = -40.0 if fade > 0.0 else 0.0
	_music.play()
	if fade > 0.0:
		_music_tween = create_tween()
		_music_tween.tween_property(_music, "volume_db", 0.0, fade)


func stop_music(fade: float = 1.0) -> void:
	if not _music.playing:
		return
	if _music_tween:
		_music_tween.kill()
	if fade <= 0.0:
		_music.stop()
		return
	_music_tween = create_tween()
	_music_tween.tween_property(_music, "volume_db", -40.0, fade)
	_music_tween.tween_callback(_music.stop)


# ------------------------------------------------------------------------------------ Torcida

## Intensidade da torcida 0..1 (0 = desliga). Transição suave.
func set_crowd_intensity(x: float) -> void:
	_crowd_target = clampf(x, 0.0, 1.0)
	if _crowd_target > 0.0 and not _crowd.playing and has_sound("crowd_loop"):
		_crowd.stream = get_sound("crowd_loop")
		_crowd.play()


func get_crowd_intensity() -> float:
	return _crowd_target


func _process(delta: float) -> void:
	if not _crowd.playing:
		return
	_crowd_level = move_toward(_crowd_level, _crowd_target, delta * 0.8)
	if _crowd_level <= 0.001 and _crowd_target <= 0.0:
		_crowd.stop()
		return
	_crowd.volume_db = linear_to_db(lerpf(0.05, 1.0, _crowd_level)) + float(_sounds.get("crowd_loop", {}).get("volume_db", 0.0))
	_crowd.pitch_scale = 0.92 + 0.16 * _crowd_level



## Para todos os sons e solta os streams. Chamado por SceneRouter.quit_game() alguns frames antes
## de encerrar: o AudioServer precisa de um ciclo de mixagem para liberar os playbacks.
func prepare_quit() -> void:
	for p: Node in get_children():
		if p is AudioStreamPlayer or p is AudioStreamPlayer3D:
			p.stop()
			p.set("stream", null)
	_crowd_target = 0.0
	_crowd_level = 0.0
