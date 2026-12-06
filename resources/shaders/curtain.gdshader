shader_type canvas_item;
// Simple diagonal wipe, meant for a fullscreen ColorRect.

// 0 = fully covered, 1 = fully wiped away.
uniform float progress: hint_range(0.0, 1.0) = 0.0;
// Width of the soft edge, in UV units.
uniform float edge_softness: hint_range(0.0, 0.5) = 0.05;

void fragment() {
	float softness = max(edge_softness, 0.0001);
	// Diagonal coordinate: 0 at the top-left corner, 1 at the bottom-right.
	float coord = (UV.x + UV.y) * 0.5;
	float edge = mix(-softness, 1.0, progress);
	COLOR.a *= smoothstep(edge, edge + softness, coord);
}
