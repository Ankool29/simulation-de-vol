shader_type spatial;
render_mode unshaded, cull_back;
// Cadran d'instrument dessiné sans texture (vue cockpit). Angles en radians, 0 = en haut, sens horaire.
// mode 0 : graduations + aiguilles (a1 longue, a2 courte si > -50) ; 1 : horizon (a1 roulis, a2 tangage) ;
// 2 : conservateur de cap (a1 = cap) ; 3 : indicateur de virage (a1 = inclinaison de la maquette, a2 = bille -1..1).
instance uniform int mode = 0;
instance uniform float a1 = 0.0;
instance uniform float a2 = -100.0;
instance uniform float graduations = 10.0;
instance uniform float origine = 0.0;

float aiguille(vec2 p, float a, float l, float e) {
	vec2 d = vec2(sin(a), cos(a));
	float t = dot(p, d);
	float n = abs(p.x * d.y - p.y * d.x);
	return (t > -0.12 && t < l && n < e) ? 1.0 : 0.0;
}

float graduation(vec2 p, float ang, float n, float r0) {
	float r = length(p);
	float t = abs(fract((ang - origine) / 6.2832 * n + 0.5) - 0.5) * 6.2832 / n * r;
	return (r > r0 && r < 0.88 && t < 0.035) ? 1.0 : 0.0;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float r = length(p);
	if (r > 1.0) discard;
	float ang = atan(p.x, p.y);
	vec3 c = vec3(0.05);
	if (mode == 1) {
		float h = -sin(a1) * p.x + cos(a1) * p.y + a2 * 2.5;
		c = h > 0.0 ? vec3(0.22, 0.48, 0.85) : vec3(0.5, 0.3, 0.13);
		if (abs(h) < 0.035) c = vec3(1.0);
		if ((abs(p.y) < 0.045 && abs(p.x) > 0.18 && abs(p.x) < 0.6) || r < 0.07) c = vec3(1.0, 0.75, 0.1);
	} else if (mode == 2) {
		c = mix(c, vec3(0.9), graduation(p, ang + a1, 36.0, 0.75));
		c = mix(c, vec3(0.9), graduation(p, ang + a1, 12.0, 0.6));
		float nord = abs(mod(ang + a1 + 3.1416, 6.2832) - 3.1416);
		if (nord * r < 0.06 && r > 0.45 && r < 0.88) c = vec3(0.9, 0.15, 0.1);
		if (abs(p.x) < 0.04 + (0.75 - p.y) * 0.1 && p.y > 0.55 && p.y < 0.75) c = vec3(1.0, 0.75, 0.1);
		if ((abs(p.x) < 0.04 && abs(p.y) < 0.3) || (abs(p.y) < 0.04 && abs(p.x) < 0.25)) c = vec3(1.0);
	} else if (mode == 3) {
		vec2 q = vec2(cos(a1) * p.x + sin(a1) * p.y, -sin(a1) * p.x + cos(a1) * p.y);
		if ((abs(q.y) < 0.045 && abs(q.x) < 0.62) || length(q) < 0.1) c = vec3(1.0);
		if (abs(p.y + 0.55) < 0.1 && abs(p.x) < 0.6) c = vec3(0.7);
		if (length(p - vec2(clamp(a2, -1.0, 1.0) * 0.5, -0.55)) < 0.09) c = vec3(0.02);
		c = mix(c, vec3(0.9), graduation(p, ang - 1.5708, 2.0, 0.7) + graduation(p, ang - 1.8326, 2.0, 0.7));
	} else {
		c = mix(c, vec3(0.9), graduation(p, ang, graduations, 0.72));
		c = mix(c, vec3(0.95), aiguille(p, a1, 0.8, 0.045));
		if (a2 > -50.0) c = mix(c, vec3(0.95), aiguille(p, a2, 0.5, 0.07));
	}
	if (r > 0.9) c = vec3(0.22);
	ALBEDO = c;
}
