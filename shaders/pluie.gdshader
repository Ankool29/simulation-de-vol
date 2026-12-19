// Pluie en traînées à l'écran (par-dessus le monde pixelisé), inclinées par le vent.
shader_type canvas_item;

uniform float intensite = 0.0;
uniform float inclinaison = 0.15;

float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 uv = SCREEN_UV * vec2(170.0, 9.0);
	uv.x += uv.y * inclinaison * 4.0;
	float colonne = floor(uv.x);
	float vitesse = 1.6 + h(vec2(colonne, 1.0)) * 1.2;
	float t = uv.y + TIME * vitesse + h(vec2(colonne, 2.0)) * 9.0;
	float goutte = step(0.82, fract(t)) * step(h(vec2(colonne, floor(t))), intensite * 0.7);
	goutte *= step(abs(fract(uv.x) - 0.5), 0.12);
	COLOR = vec4(0.72, 0.76, 0.85, goutte * 0.55);
}
