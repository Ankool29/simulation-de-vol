// Sol d'une tuile : carte en aplats (filtrage au plus proche), sillons orientés dans les cultures,
// taches de teinte douces dans les prairies et les bois.
// L'alpha de la carte (lu sans mipmaps) porte l'orientation des sillons : 255 = aucun, 128 + 16 k = k × 22,5° de l'est.
shader_type spatial;

uniform sampler2D sol : source_color, filter_nearest_mipmap;
uniform sampler2D sol_brut : filter_nearest;  // même image : alpha exact, sans moyenne des mipmaps
uniform vec2 echelle = vec2(1.0);
uniform vec2 decalage = vec2(0.0);
uniform float espacement = 3.0;
uniform float portee = 500.0;

varying vec3 monde;

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
	float b = fract(sin(dot(i + vec2(1.0, 0.0), vec2(127.1, 311.7))) * 43758.5453);
	float c = fract(sin(dot(i + vec2(0.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	float d = fract(sin(dot(i + vec2(1.0, 1.0), vec2(127.1, 311.7))) * 43758.5453);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	monde = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV * echelle + decalage;
	vec3 c = texture(sol, uv).rgb;
	float a = texture(sol_brut, uv).a;
	if (a < 0.99) {
		float proche = 1.0 - smoothstep(portee * 0.25, portee * 0.7, length(monde - CAMERA_POSITION_WORLD));
		float k = floor((a * 255.0 - 128.0) / 16.0 + 0.5);
		float ang = k * PI / 8.0;
		// sillons parallèles à (cos, sin) en Lambert 93 ; dans le jeu z va vers le sud
		float d = dot(monde.xz, vec2(sin(ang), cos(ang)));
		float rang = step(0.5, fract(d / espacement));
		c *= mix(1.0, mix(0.84, 1.05, rang), proche);
	} else if (c.g > c.r && c.g > c.b) {
		c *= 0.93 + 0.12 * bruit(monde.xz / 70.0);
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.5;
}
