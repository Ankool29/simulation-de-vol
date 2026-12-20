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
global uniform float vent_kt;  // mer : moutons selon le vent du METAR
global uniform float couverture;  // mer plus sombre par ciel couvert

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

bool eau(vec3 c) {  // classes « mer » et « eau » de la palette (linéaire)
	return c.b > c.r * 2.0 && c.b > c.g * 1.35 && c.b < 0.25;
}

void fragment() {
	vec2 uv = UV * echelle + decalage;
	vec3 c = texture(sol, uv).rgb;
	float a = texture(sol_brut, uv).a;
	if (eau(c)) {
		// mer calme façon Pocket Pilots : surface presque lisse (long reflet doux du soleil),
		// fin scintillement granuleux de près ; pas de houle régulière (évite les moirés)
		vec2 w = monde.xz;
		float t = TIME;
		float dist = length(monde - CAMERA_POSITION_WORLD);
		float pres = 1.0 - smoothstep(300.0, 1800.0, dist);
		float e = 1.5;
		float b0 = bruit(w / 6.0 + vec2(t * 0.25, t * 0.15));
		vec2 grad = vec2(bruit((w + vec2(e, 0.0)) / 6.0 + vec2(t * 0.25, t * 0.15)) - b0, bruit((w + vec2(0.0, e)) / 6.0 + vec2(t * 0.25, t * 0.15)) - b0);
		float paillette = fract(sin(dot(floor(w * 0.7) + floor(t * 4.0), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
		grad = grad * (0.5 + vent_kt * 0.03) * pres + vec2(paillette) * 0.06 * pres;
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-grad.x, 1.0, -grad.y)), 0.0)).xyz);
		float vent = clamp((vent_kt - 8.0) / 20.0, 0.0, 1.0);
		float moutons = smoothstep(0.78, 0.92, bruit(w / 9.0 + vec2(t * 0.35, t * 0.2))) * vent * (1.0 - smoothstep(800.0, 2500.0, dist));
		vec2 px = 2.5 / vec2(textureSize(sol_brut, 0));
		bool bord = !eau(textureLod(sol, uv + vec2(px.x, 0.0), 0.0).rgb) || !eau(textureLod(sol, uv - vec2(px.x, 0.0), 0.0).rgb)
				|| !eau(textureLod(sol, uv + vec2(0.0, px.y), 0.0).rgb) || !eau(textureLod(sol, uv - vec2(0.0, px.y), 0.0).rgb);
		float ecume = bord ? 0.55 + 0.45 * sin(t * 2.2 + bruit(w / 4.0) * 6.0) : 0.0;
		c = mix(c * (1.0 - 0.3 * couverture), vec3(0.85, 0.88, 0.9), clamp(moutons * 0.7 + ecume * 0.75, 0.0, 1.0));
		ALBEDO = c;
		ROUGHNESS = 0.32 + 0.3 * couverture;  // reflet allongé et doux
		SPECULAR = 0.5;
	} else {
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
}
