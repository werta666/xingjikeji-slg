shader_type canvas_item;

uniform float speed = 0.55;
uniform float interval = 2.6;
uniform float width = 0.16;
uniform float strength = 0.42;
uniform vec4 shine_color : source_color = vec4(1.0, 0.92, 0.68, 1.0);

void fragment() {
	float base_a = COLOR.a * texture(TEXTURE, UV).a;
	float cycle = mod(TIME, interval);
	float sweep = cycle * speed * 2.4 - 0.55;
	float diag = UV.x * 0.82 + UV.y * 0.36;
	float dist = abs(diag - sweep);
	float band = smoothstep(width, 0.0, dist);
	float core = smoothstep(width * 0.38, 0.0, dist) * 0.45;
	float glint = clamp(band + core, 0.0, 1.0) * strength * shine_color.a;
	// Softly fade near extreme outer corners so shimmer stays inside rounded bezel
	vec2 edge = min(UV, vec2(1.0) - UV);
	float inset = smoothstep(0.0, 0.06, min(edge.x, edge.y));
	COLOR = vec4(shine_color.rgb, glint * inset * base_a);
}
