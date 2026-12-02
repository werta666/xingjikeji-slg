shader_type canvas_item;

uniform float phase = 0.0;
uniform float strength = 4.5;

void vertex() {
	float sway = (1.0 - UV.y) * (1.0 - UV.y);
	VERTEX.x += sin(TIME * 1.75 + phase) * strength * sway;
}
