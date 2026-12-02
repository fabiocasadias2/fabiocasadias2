class_name CameraOverlay
extends CanvasLayer
## Camada 2D da câmera (Agente 6), desenhada ABAIXO do HUD (layer 1; o HUD usa 10):
##   - vinheta dinâmica do modo anti-enjoo (giros rápidos / acelerações / sprint)
##   - faixas de cinema (letterbox) e fade para preto das cinemáticas
##   - ponto de referência fixo no centro (opcional, anti-enjoo)
##   - legenda das cinemáticas (escalações, nomes) e selo "REPLAY"
##   - marcador 2D do indicador de trajetória do goleiro quando o anel 3D está fora da tela
## Um único ColorRect de tela cheia com shader barato faz vinheta + letterbox + fade; ele fica invisível
## (custo zero) enquanto os três estão em zero.

const SHADER_CODE := """
shader_type canvas_item;
uniform float vignette : hint_range(0.0, 1.0) = 0.0;
uniform float letterbox : hint_range(0.0, 0.5) = 0.0;
uniform float fade : hint_range(0.0, 1.0) = 0.0;
uniform float aspect = 1.7778;
void fragment() {
	vec2 uv = UV - vec2(0.5);
	uv.x *= aspect * 0.75;
	float d = length(uv);
	float v = smoothstep(0.62 - vignette * 0.34, 0.95 - vignette * 0.3, d) * (0.35 + vignette * 0.6);
	float bars = step(UV.y, letterbox) + step(1.0 - letterbox, UV.y);
	float a = clamp(max(max(v * step(0.001, vignette), bars), fade), 0.0, 1.0);
	COLOR = vec4(0.0, 0.0, 0.0, a);
}
"""

static var _shader: Shader

var _rect: ColorRect
var _mat: ShaderMaterial
var _dot: ColorRect
var _caption: Label
var _sub_caption: Label
var _badge: Label
var _marker: Control
var vignette: float = 0.0
var letterbox: float = 0.0
var fade: float = 0.0
var _caption_alpha: float = 0.0
var _caption_target: float = 0.0
var _marker_pos: Vector2 = Vector2.ZERO
var _marker_edge: bool = false


func _init() -> void:
	layer = 1
	name = "CameraOverlay"
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_rect = ColorRect.new()
	_rect.name = "Fx"
	_rect.material = _mat
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.visible = false
	add_child(_rect)
	_dot = ColorRect.new()
	_dot.name = "CenterDot"
	_dot.color = Color(1, 1, 1, 0.55)
	_dot.size = Vector2(6, 6)
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot.set_anchors_preset(Control.PRESET_CENTER)
	_dot.offset_left = -3
	_dot.offset_top = -3
	_dot.offset_right = 3
	_dot.offset_bottom = 3
	_dot.visible = false
	add_child(_dot)
	_caption = _make_label(34, -150.0)
	_caption.name = "Caption"
	_sub_caption = _make_label(22, -108.0)
	_sub_caption.name = "SubCaption"
	_badge = Label.new()
	_badge.name = "Badge"
	_badge.add_theme_font_size_override("font_size", 26)
	_badge.add_theme_color_override("font_color", Color("#ffd75e"))
	_badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_badge.add_theme_constant_override("outline_size", 8)
	_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_badge.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_badge.offset_left = -150
	_badge.offset_right = 150
	_badge.offset_top = 96
	_badge.offset_bottom = 136
	_badge.visible = false
	add_child(_badge)
	_marker = Control.new()
	_marker.name = "TrajectoryMarker"
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.size = Vector2(64, 64)
	_marker.visible = false
	_marker.draw.connect(_draw_marker)
	add_child(_marker)


func _make_label(font: int, offset_y: float) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	l.offset_left = -600
	l.offset_right = 600
	l.offset_top = offset_y
	l.offset_bottom = offset_y + font + 14
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.modulate.a = 0.0
	add_child(l)
	return l


func set_center_dot(on: bool) -> void:
	_dot.visible = on


func set_caption(text: String, sub: String = "") -> void:
	if text == "" and sub == "":
		_caption_target = 0.0
		return
	_caption.text = text
	_sub_caption.text = sub
	_caption_target = 1.0


func set_badge(text: String) -> void:
	_badge.text = text
	_badge.visible = text != ""


## Marcador do indicador do goleiro: `screen_pos` em pixels; `edge` = preso na borda (fora da tela).
func set_marker(visible_now: bool, screen_pos: Vector2 = Vector2.ZERO, edge: bool = false) -> void:
	if not visible_now:
		if _marker.visible:
			_marker.visible = false
		return
	_marker.visible = true
	_marker_pos = screen_pos
	_marker_edge = edge
	_marker.position = screen_pos - _marker.size * 0.5
	_marker.queue_redraw()


func _draw_marker() -> void:
	var c: Vector2 = _marker.size * 0.5
	var col := Color(1.0, 0.85, 0.1, 0.95)
	if _marker_edge:
		# seta apontando para fora da tela (para onde a bola vai cruzar)
		var vp: Vector2 = get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280, 720)
		var dir: Vector2 = (_marker_pos - vp * 0.5).normalized()
		var side := Vector2(-dir.y, dir.x)
		_marker.draw_colored_polygon(PackedVector2Array([c + dir * 22.0, c - dir * 8.0 + side * 14.0, c - dir * 8.0 - side * 14.0]), col)
	else:
		_marker.draw_arc(c, 18.0, 0.0, TAU, 24, col, 4.0, true)


func process_overlay(delta: float) -> void:
	_caption_alpha = move_toward(_caption_alpha, _caption_target, delta * 3.0)
	_caption.modulate.a = _caption_alpha
	_sub_caption.modulate.a = _caption_alpha
	var on: bool = vignette > 0.005 or letterbox > 0.001 or fade > 0.001
	_rect.visible = on
	if on:
		var vp: Vector2 = get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280, 720)
		_mat.set_shader_parameter(&"vignette", vignette)
		_mat.set_shader_parameter(&"letterbox", letterbox)
		_mat.set_shader_parameter(&"fade", fade)
		_mat.set_shader_parameter(&"aspect", vp.x / maxf(vp.y, 1.0))


func is_fx_visible() -> bool:
	return _rect.visible


func caption_text() -> String:
	return _caption.text if _caption_target > 0.0 else ""
