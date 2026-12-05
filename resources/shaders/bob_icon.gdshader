shader_type canvas_item;

uniform float amplitude : hint_range(0.0, 20.0) = 3.0;
uniform float speed : hint_range(0.0, 20.0) = 4.0;
uniform float phase_offset = 0.0;

void vertex() {
	VERTEX.y += sin(TIME * speed + phase_offset) * amplitude;
}
