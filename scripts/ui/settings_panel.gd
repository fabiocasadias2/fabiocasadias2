class_name SettingsPanel
extends VBoxContainer
## Painel de Configurações (tela_3) — reutilizado na tela `scenes/menus/settings_menu.tscn` e na pausa da partida.
## Abas: Partida, Controles, Câmera, Gráficos, Áudio, Idioma, Outros. TODAS as chaves do `Settings` estão ligadas
## (inclui as de câmera do HANDOFF [6], presets gráficos + avançado, layout/opacidade/tamanho do HUD de toque).
## As mudanças aplicam na hora (Settings.set_value); `save()` grava em user://settings.cfg (botão "Aplicar e
## salvar" e ao sair da tela).
##   var p := SettingsPanel.new(); p.in_match = true; add_child(p)
##   p.tabs.step(1); p.save(); p.rows["camera/fov"].step(1)

signal hud_editor_requested
signal saved

const TAB_IDS: Array[String] = ["match", "controls", "camera", "graphics", "audio", "language", "other"]
const TAB_TITLES: Array[String] = ["Partida", "Controles", "Câmera", "Gráficos", "Áudio", "Idioma", "Outros"]
const HALF_MINUTES: Array[float] = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 8.0, 10.0, 15.0, 20.0, 45.0]
const LANGUAGES: Array = [["pt_BR", "Português (Brasil)"], ["en", "English (parcial)"]]

## Na partida, algumas opções (duração, dificuldade) só valem para a próxima partida — mostramos aviso.
var in_match: bool = false
var tabs: UITabs
var scroll: ScrollContainer
var list: VBoxContainer
var rows: Dictionary = {}          # "secao/chave" -> UISettingRow
var current_tab: int = 0
var _note: Label
var _dirty: bool = false


func _ready() -> void:
	add_theme_constant_override("separation", 0)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs = UITabs.new()
	tabs.name = "Tabs"
	tabs.setup(TAB_TITLES, "top")
	tabs.tab_changed.connect(show_tab)
	add_child(tabs)
	var frame := PanelContainer.new()
	frame.theme_type_variation = "LilacPanel"
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(frame)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	frame.add_child(scroll)
	list = UIKit.vbox(0)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_note = UIKit.label("", "SmallLabel")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_note)
	Settings.changed.connect(_on_settings_changed)
	show_tab(0)


func _exit_tree() -> void:
	if Settings.changed.is_connected(_on_settings_changed):
		Settings.changed.disconnect(_on_settings_changed)


func save() -> bool:
	var ok: bool = Settings.save()
	_dirty = false
	saved.emit()
	return ok


func is_dirty() -> bool:
	return _dirty


func show_tab(i: int) -> void:
	current_tab = clampi(i, 0, TAB_IDS.size() - 1)
	if tabs.current != current_tab:
		tabs.select(current_tab, false)
	for c: Node in list.get_children():
		list.remove_child(c)
		c.queue_free()
	rows.clear()
	_note.text = ""
	call("_tab_" + TAB_IDS[current_tab])
	scroll.scroll_vertical = 0
	for idx: int in list.get_child_count():
		var r: Control = list.get_child(idx) as Control
		r.modulate.a = 0.0
		var tw: Tween = r.create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(r, "modulate:a", 1.0, 0.18).set_delay(0.02 * idx)


## Todas as linhas criáveis em todas as abas (para testes): {aba: [chaves]}.
func all_keys() -> Dictionary:
	var out: Dictionary = {}
	var keep: int = current_tab
	for i: int in TAB_IDS.size():
		show_tab(i)
		out[TAB_IDS[i]] = rows.keys()
	show_tab(keep)
	return out


func first_row() -> Control:
	return list.get_child(0) as Control if list.get_child_count() > 0 else null


# ------------------------------------------------------------------------------------------- construtores

func _bind(r: UISettingRow, section: String, key: String) -> UISettingRow:
	rows["%s/%s" % [section, key]] = r
	r.value_changed.connect(func(v: Variant) -> void:
		Settings.set_value(section, key, v)
		_dirty = true)
	list.add_child(r)
	return r


func _sel(section: String, key: String, title: String, items: Array) -> UISettingRow:
	return _bind(UISettingRow.selector(title, items, Settings.get_value(section, key)), section, key)


func _sld(section: String, key: String, title: String, a: float, b: float, st: float, fmt: String) -> UISettingRow:
	return _bind(UISettingRow.slider(title, a, b, st, float(Settings.get_value(section, key, a)), fmt), section, key)


func _pct(section: String, key: String, title: String, a: float = 0.0, b: float = 1.0) -> UISettingRow:
	return _bind(UISettingRow.slider(title, a, b, 0.05, float(Settings.get_value(section, key, a)), "pct"), section, key)


func _tgl(section: String, key: String, title: String) -> UISettingRow:
	return _bind(UISettingRow.toggle(title, bool(Settings.get_value(section, key, false))), section, key)


func _header(text: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.panel(UITheme.LILAC_2, 0, Color(0, 0, 0, 0), 0, Vector4(30, 8, 18, 6)))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: Label = UIKit.label(UIKit.tr_ui(text).to_upper(), "InkSmall")
	l.add_theme_font_override("font", UITheme.font_bold())
	p.add_child(l)
	list.add_child(p)


# ------------------------------------------------------------------------------------------- abas

func _tab_match() -> void:
	var dur: Array = []
	for m: float in HALF_MINUTES:
		dur.append([m, "%s min (%s+%s)" % [_n(m * 2.0), _n(m), _n(m)]])
	var r: UISettingRow = _sel("match", "half_minutes", "Duração da partida", dur)
	r.value_changed.connect(func(v: Variant) -> void: Settings.set_value("match", "extra_half_minutes", float(v) * 0.5))
	_sel("match", "difficulty", "Dificuldade", Consts.DIFFICULTIES.map(func(d: String) -> Array: return [d, Consts.DIFFICULTY_NAMES[d]]))
	_tgl("match", "extra_time", "Prorrogação")
	_tgl("match", "penalties", "Pênaltis no empate")
	_sel("match", "weather", "Clima", [["limpo", "Limpo"], ["nublado", "Nublado"], ["chuva", "Chuva"]])
	_sel("match", "time_of_day", "Horário", [["manha", "Manhã"], ["tarde", "Tarde"], ["entardecer", "Entardecer"], ["noite", "Noite"]])
	if in_match:
		_note.text = UIKit.tr_ui("Duração, dificuldade e horário valem a partir da próxima partida.")


static func _n(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, round(v)) else ("%.1f" % v).replace(".", ",")


func _tab_controls() -> void:
	_sel("controls", "scheme", "Esquema de controle", [["auto", "Automático"], ["toque", "Toque"], ["controle", "Controle"],
		["teclado", "Teclado e mouse"]])
	_header("HUD de toque")
	var lay: UISettingRow = UISettingRow.action("Layout dos botões", "Editar", Callable(), "edit")
	lay.activated.connect(func() -> void: hud_editor_requested.emit())
	rows["controls/touch_layout"] = lay
	list.add_child(lay)
	var rst: UISettingRow = UISettingRow.action("Restaurar layout padrão", "Restaurar", Callable(), "reset")
	rst.activated.connect(func() -> void:
		Settings.set_value("controls", "touch_layout", {})
		_dirty = true
		UIToast.show_toast(self, "Layout do HUD restaurado", "ok"))
	list.add_child(rst)
	_pct("controls", "hud_opacity", "Opacidade dos botões", 0.2, 1.0)
	_pct("controls", "hud_scale", "Tamanho dos botões", 0.7, 1.4)
	_sel("controls", "joystick_side", "Lado do analógico", [["esquerda", "Esquerda"], ["direita", "Direita"]])
	_tgl("controls", "radar", "Radar (mini-mapa)")
	_tgl("controls", "button_hints", "Dicas de botão (controle)")
	_header("Jogabilidade")
	_tgl("controls", "auto_switch", "Troca automática de jogador")
	_tgl("controls", "assisted_pass", "Passe assistido")
	_tgl("controls", "assisted_shot", "Chute assistido")
	_sld("controls", "charge_time", "Tempo de carga (chute/passe)", 0.4, 2.0, 0.1, "%.1f s")
	_pct("controls", "deadzone", "Zona morta do analógico", 0.05, 0.5)
	_tgl("controls", "vibration", "Vibração")


func _tab_camera() -> void:
	var modes: Array = []
	for m: String in CameraRig.USER_MODES:
		modes.append([m, CameraRig.mode_display_name(m)])
	_sel("camera", "mode", "Câmera", modes)
	_sld("camera", "fov", "Campo de visão", 50.0, 110.0, 1.0, "%d°")
	_tgl("camera", "anti_nausea", "Modo anti-enjoo")
	_sld("camera", "sensitivity", "Sensibilidade", 0.1, 3.0, 0.1, "%.1f")
	_sld("camera", "sensitivity_x", "Sensibilidade horizontal", 0.1, 3.0, 0.1, "%.1f")
	_sld("camera", "sensitivity_y", "Sensibilidade vertical", 0.1, 3.0, 0.1, "%.1f")
	_tgl("camera", "invert_y", "Inverter eixo Y")
	_header("Conforto")
	_pct("camera", "ball_assist", "Olhar assistido para a bola")
	_pct("camera", "gk_assist", "Assistência do goleiro")
	_pct("camera", "head_bob", "Balanço da cabeça")
	_pct("camera", "smoothing", "Suavização")
	_sld("camera", "max_turn_speed", "Velocidade máxima de giro", 45.0, 1080.0, 15.0, "%d °/s")
	_tgl("camera", "horizon_lock", "Travar horizonte")
	_pct("camera", "vignette", "Vinheta")
	_tgl("camera", "vignette_on_sprint", "Vinheta ao correr")
	_tgl("camera", "center_dot", "Ponto central")
	_sld("camera", "transition_time", "Tempo de transição", 0.0, 2.0, 0.1, "%.1f s")
	_header("Terceira pessoa")
	_sld("camera", "distance", "Distância", 2.5, 14.0, 0.5, "%.1f m")
	_sld("camera", "height_offset", "Altura", -1.5, 6.0, 0.25, "%.2f m")


func _tab_graphics() -> void:
	var pr: Array = [["baixo", "Baixo"], ["medio", "Médio"], ["alto", "Alto"], ["ultra", "Ultra"], ["personalizado", "Personalizado"]]
	_sel("graphics", "preset", "Qualidade gráfica", pr)
	_tgl("graphics", "show_fps", "Mostrar FPS")
	_tgl("graphics", "vsync", "Sincronização vertical")
	_sel("graphics", "fps_limit", "Limite de FPS", [[30, "30"], [60, "60"], [0, "Sem limite"]])
	_header("Avançado")
	_pct("graphics", "render_scale", "Escala de renderização", 0.5, 1.0)
	_sel("graphics", "shadows", "Sombras", [[0, "Desligadas"], [1, "Baixas"], [2, "Altas"]])
	_sel("graphics", "msaa", "Antisserrilhado (MSAA)", [[0, "Desligado"], [2, "2x"], [4, "4x"]])
	_tgl("graphics", "fxaa", "FXAA")
	_pct("graphics", "crowd_density", "Densidade da torcida")
	_sel("graphics", "grass_detail", "Detalhe do gramado", [[0, "Baixo"], [1, "Médio"], [2, "Alto"]])
	_sld("graphics", "lod_bias", "Distância de detalhe (LOD)", 0.5, 2.0, 0.25, "%.2f")
	_tgl("graphics", "post_fx", "Pós-processamento")
	_note.text = UIKit.tr_ui("Mudar um ajuste avançado troca a qualidade para \"Personalizado\".")


func _tab_audio() -> void:
	_pct("audio", "master", "Volume geral")
	_pct("audio", "music", "Música")
	_pct("audio", "sfx", "Efeitos")
	_pct("audio", "crowd", "Torcida")
	_pct("audio", "commentary", "Narração")


func _tab_language() -> void:
	var r: UISettingRow = _sel("game", "language", "Idioma", LANGUAGES)
	r.value_changed.connect(func(v: Variant) -> void: TranslationServer.set_locale(str(v)))
	_tgl("game", "subtitles", "Legendas")
	_note.text = UIKit.tr_ui("Os textos usam tr() + assets/i18n/ui.csv; o inglês ainda é parcial.")


func _tab_other() -> void:
	var about: UISettingRow = UISettingRow.action("Sobre o jogo", "Ver", Callable(), "info")
	about.activated.connect(func() -> void:
		UIDialog.message(self, "RUMO AO ESTRELATO", "Versão %s\nJogo de futebol 3D com carreira de jogador e técnico.\nTudo gerado em código: modelos, animações, sons e ícones." % str(ProjectSettings.get_setting("application/config/version", "0.1")), ["Fechar"], "star"))
	list.add_child(about)
	rows["other/about"] = about
	var reset: UISettingRow = UISettingRow.action("Restaurar configurações padrão", "Restaurar", Callable(), "reset")
	reset.activated.connect(_confirm_reset)
	list.add_child(reset)
	rows["other/reset"] = reset


func _confirm_reset() -> void:
	var d: UIDialog = UIDialog.confirm(self, "Restaurar padrões?", "Todas as configurações voltam ao padrão.", "Restaurar", "Cancelar")
	var idx: int = await d.closed
	if idx == 0:
		Settings.reset_to_defaults()
		InputHub.refresh_scheme()
		save()
		show_tab(current_tab)
		UIToast.show_toast(self, "Configurações restauradas", "ok")


func _on_settings_changed(section: String, key: String) -> void:
	# Mantém as linhas em dia (ex.: preset muda várias chaves gráficas; personalizado ao mexer num avançado).
	for k: String in rows.keys():
		var parts: PackedStringArray = k.split("/")
		if parts.size() != 2 or (parts[0] != section and key != ""):
			continue
		var r: UISettingRow = rows[k]
		if r.kind == "action":
			continue
		var v: Variant = Settings.get_value(parts[0], parts[1])
		if v != null and v != r.value:
			r.set_value(v)
