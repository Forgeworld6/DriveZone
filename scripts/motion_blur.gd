extends CanvasLayer

var _rect: ColorRect
var _mat: ShaderMaterial
var _enabled := true

const BLUR_SHADER_CODE := """
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float blur_strength : hint_range(0.0, 0.05) = 0.0;
uniform vec2 center_offset = vec2(0.5, 0.44);

void fragment() {
	vec2 dir = SCREEN_UV - center_offset;
	float dist = length(dir);
	// Keep center sharp, ramp blur toward edges
	float mask = smoothstep(0.14, 0.85, dist) * blur_strength;
	if (mask <= 0.0005) {
		COLOR = texture(screen_tex, SCREEN_UV);
	} else {
		vec4 accum = vec4(0.0);
		const int SAMPLES = 6;
		for (int i = 0; i < SAMPLES; i++) {
			float t = float(i) / float(SAMPLES - 1);
			vec2 uv = clamp(SCREEN_UV - dir * mask * t, vec2(0.001), vec2(0.999));
			accum += texture(screen_tex, uv);
		}
		COLOR = accum / float(SAMPLES);
	}
}
"""

func _ready() -> void:
	layer = 0
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.visible = false

	var shader := Shader.new()
	shader.code = BLUR_SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_rect.material = _mat
	add_child(_rect)

func set_blur_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not _enabled and _rect:
		_rect.visible = false

func update_blur(speed_ratio: float, steer: float) -> void:
	if not _enabled or _rect == null or _mat == null:
		return
	var active := clampf((speed_ratio - 0.28) / 0.72, 0.0, 1.0)
	if active <= 0.01:
		_rect.visible = false
		return
	_rect.visible = true
	_mat.set_shader_parameter("blur_strength", active * 0.026)
	_mat.set_shader_parameter("center_offset", Vector2(0.5 - steer * 0.08, 0.44))
