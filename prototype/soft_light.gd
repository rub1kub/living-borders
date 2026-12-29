extends ColorRect
## Add immediately after Sea. Both draw behind the parent's HUD, in tree order.
const SHADER := """
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;
uniform float softness : hint_range(0.0, 1.0);
const vec3 LUMA = vec3(0.2126, 0.7152, 0.0722);

void fragment() {
	vec3 original = texture(screen, SCREEN_UV).rgb;
	// Four bilinear reads give a 3x3 binomial filter in physical screen pixels.
	vec2 d = SCREEN_PIXEL_SIZE * 0.5;
	vec3 local = (texture(screen, SCREEN_UV + d).rgb
		+ texture(screen, SCREEN_UV - d).rgb
		+ texture(screen, SCREEN_UV + vec2(d.x, -d.y)).rgb
		+ texture(screen, SCREEN_UV + vec2(-d.x, d.y)).rgb) * 0.25;
	float edge = smoothstep(0.03, 0.22, abs(dot(original - local, LUMA)));
	vec3 color = mix(original, local, softness * (0.44 + 0.36 * edge));

	// Keep the midtones of grass and water. Ease the brightest roofs and foam.
	float y = dot(color, LUMA);
	color = mix(color, vec3(y), 0.18 * softness);
	color += softness * (0.12 * (0.40 - y) - 0.075 * smoothstep(0.62, 1.0, y));
	COLOR = vec4(color, 1.0);
}
"""

var _effect := ShaderMaterial.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	_effect.shader = Shader.new()
	_effect.shader.code = SHADER
	material = _effect
	set_softness(65)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func set_softness(amount: int) -> void:
	var value := clampi(amount, 0, 100)
	visible = value > 0
	_effect.set_shader_parameter("softness", value / 100.0)
