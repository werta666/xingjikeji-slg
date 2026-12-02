shader_type canvas_item;

uniform float intensity : hint_range(0.0, 1.0) = 0.34;

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * vec2(1.18, 1.0);
	float dist = length(centered);
	float vig = smoothstep(0.36, 0.88, dist) * intensity;
	COLOR = vec4(0.03, 0.045, 0.075, vig);
}
