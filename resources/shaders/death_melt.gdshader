shader_type canvas_item;
// Pixel melt used for the death transition; progress is animated by MainHUD.

// 0 = fully covered, 1 = fully melted away.
uniform float progress: hint_range(0.0, 1.0) = 1.0;
// How jagged the melting edge is.
uniform float meltiness: hint_range(0.0, 16.0) = 1.0;
// Number of vertical melt bands.
uniform float bands: hint_range(1.0, 256.0) = 64.0;

float psuedo_rand(float x) {
	return mod(x * 2048103.0 + cos(x * 1912.0), 1.0);
}

void fragment() {
	vec2 uv = UV;

	// Move pixels near the top faster.
	uv.y -= progress / max(UV.y, 0.0001);

	// Jagged edges for each band on the x-axis.
	uv.y -= progress * meltiness * psuedo_rand(UV.x - mod(UV.x, 1.0 / bands));

	COLOR = texture(TEXTURE, uv) * COLOR;

	// "Delete" pixels out of range.
	if (uv.y <= 0.0) {
		COLOR.a = 0.0;
	}
}
