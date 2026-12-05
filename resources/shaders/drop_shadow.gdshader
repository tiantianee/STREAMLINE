shader_type canvas_item;

uniform vec4 shadow_color : source_color = vec4(0.0, 0.0, 0.0, 0.45);
uniform vec2 shadow_offset = vec2(6.0, 10.0);
uniform float blur_radius : hint_range(0.0, 4.0) = 0.0;
uniform bool shadow_only = false;

void fragment() {
	if (shadow_only) {
		float alpha = texture(TEXTURE, UV).a;
		if (blur_radius > 0.0) {
			vec2 r = TEXTURE_PIXEL_SIZE * blur_radius;
			alpha = (
				alpha
				+ texture(TEXTURE, UV + vec2(r.x, 0.0)).a
				+ texture(TEXTURE, UV - vec2(r.x, 0.0)).a
				+ texture(TEXTURE, UV + vec2(0.0, r.y)).a
				+ texture(TEXTURE, UV - vec2(0.0, r.y)).a
			) / 5.0;
		}
		COLOR = vec4(shadow_color.rgb, alpha * shadow_color.a);
	} else {
		vec4 base = texture(TEXTURE, UV);
		vec2 px_offset = shadow_offset * TEXTURE_PIXEL_SIZE;
		float sh_a = texture(TEXTURE, UV - px_offset).a * shadow_color.a;
		vec4 sh = vec4(shadow_color.rgb, sh_a);
		COLOR = mix(sh, base * COLOR, base.a);
	}
}
