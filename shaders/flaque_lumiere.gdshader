// Tache de lumière orangée au sol sous un lampadaire, la nuit (quad horizontal, dégradé radial, additif).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled;

global uniform float nuit;

void fragment() {
	float r = length(UV - vec2(0.5)) * 2.0;
	float a = (1.0 - smoothstep(0.0, 1.0, r));
	ALBEDO = vec3(1.0, 0.62, 0.28) * a * a * 0.22 * nuit;
}
