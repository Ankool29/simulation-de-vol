shader_type canvas_item;
// Style pixel : couleurs ramenées à des paliers (aplats plus nets) sur l'image finale du monde 3D.
// Tramage ordonné (Bayer 4x4, par pixel du monde réduit) : casse les grandes bandes des dégradés doux (mer, ciel).
uniform float paliers = 28.0;
uniform float tramage = 1.0;  // 0 = paliers nets, 1 = un palier d'amplitude

const float BAYER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec4 c = texture(TEXTURE, UV);
	if (!(max(c.r, max(c.g, c.b)) > 0.002)) {  // pixel noir isolé (calcul de lumière invalide) : voisin
		c = max(texture(TEXTURE, UV + vec2(TEXTURE_PIXEL_SIZE.x, 0.0)), texture(TEXTURE, UV - vec2(TEXTURE_PIXEL_SIZE.x, 0.0)));
	}
	ivec2 p = ivec2(UV / TEXTURE_PIXEL_SIZE) % 4;
	float seuil = (BAYER[p.y * 4 + p.x] + 0.5) / 16.0 - 0.5;
	COLOR = vec4(floor(c.rgb * paliers + 0.5 + seuil * tramage) / paliers, c.a);
}
