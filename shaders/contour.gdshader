shader_type spatial;
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// Style pixel : liseré sombre là où la profondeur saute (silhouettes des bâtiments, arbres, avions), quad plein écran.
uniform sampler2D profondeur : hint_depth_texture, filter_nearest;
uniform float force = 0.55;
uniform float saut = 0.12;  // écart relatif de distance qui fait un bord
uniform float portee = 2500.0;  // pas de liseré au-delà (m)

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0);
}

float distance_vue(vec2 uv, mat4 inv) {
	vec4 v = inv * vec4(uv * 2.0 - 1.0, texture(profondeur, uv).r, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float d = distance_vue(SCREEN_UV, INV_PROJECTION_MATRIX);
	float m = max(max(distance_vue(SCREEN_UV + vec2(px.x, 0.0), INV_PROJECTION_MATRIX), distance_vue(SCREEN_UV - vec2(px.x, 0.0), INV_PROJECTION_MATRIX)),
		max(distance_vue(SCREEN_UV + vec2(0.0, px.y), INV_PROJECTION_MATRIX), distance_vue(SCREEN_UV - vec2(0.0, px.y), INV_PROJECTION_MATRIX)));
	float bord = step(d * saut + 0.5, m - d) * (1.0 - smoothstep(portee * 0.6, portee, d));
	ALBEDO = vec3(0.03, 0.03, 0.05);
	ALPHA = bord * force;
}
