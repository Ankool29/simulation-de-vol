// Piste et ses abords dessinés au shader. UV = mètres (x depuis le bord gauche de la piste vu du seuil a, s depuis le seuil a).
// Bande tondue de chaque côté (`bande`), prolongements aux deux bouts (`prolong`, chevrons jaunes si `chevrons`).
// Marquages gardés à au moins ~1 pixel de loin (largeur selon fwidth), motifs fins fondus en teinte moyenne pour ne pas scintiller.
shader_type spatial;

uniform float longueur = 2000.0;
uniform float largeur = 45.0;
uniform bool revetue = true;
uniform bool chevrons = false;
uniform ivec3 num_a = ivec3(-1);  // chiffres et lettre (10 L, 11 R, 12 C) peints au seuil a ; -1 = rien
uniform ivec3 num_b = ivec3(-1);

const int MASQUES[13] = int[](63, 6, 91, 79, 102, 109, 125, 7, 127, 111, 56, 115, 57);  // 7 segments : a=1 haut … g=64 milieu

float hasard(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float bruit(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hasard(i), hasard(i + vec2(1, 0)), f.x), mix(hasard(i + vec2(0, 1)), hasard(i + vec2(1, 1)), f.x), f.y);
}

// trait centré de largeur réelle w (m), élargi à ~1,3 pixel de loin
float trait(float d, float w, float fw) {
	float l = max(w, fw * 1.3);
	return clamp((l * 0.5 - d) / max(fw, 1e-4) + 0.5, 0.0, 1.0);
}

float rect(vec2 p, vec2 a, vec2 b) {
	return step(a.x, p.x) * step(p.x, b.x) * step(a.y, p.y) * step(p.y, b.y);
}

// chiffre ou lettre en 7 segments ; p dans [0,1]² (y vers le bout opposé de la piste)
float chiffre(vec2 p, int code) {
	if (code < 0 || code > 12 || p.x < 0.0 || p.x > 1.0 || p.y < 0.0 || p.y > 1.0) {
		return 0.0;
	}
	int m = MASQUES[code];
	float t = 0.11;
	float c = 0.0;
	if ((m & 1) != 0) c += rect(p, vec2(0.0, 1.0 - 2.0 * t), vec2(1.0, 1.0));
	if ((m & 2) != 0) c += rect(p, vec2(1.0 - 2.0 * t, 0.5), vec2(1.0, 1.0));
	if ((m & 4) != 0) c += rect(p, vec2(1.0 - 2.0 * t, 0.0), vec2(1.0, 0.5));
	if ((m & 8) != 0) c += rect(p, vec2(0.0, 0.0), vec2(1.0, 2.0 * t));
	if ((m & 16) != 0) c += rect(p, vec2(0.0, 0.0), vec2(2.0 * t, 0.5));
	if ((m & 32) != 0) c += rect(p, vec2(0.0, 0.5), vec2(2.0 * t, 1.0));
	if ((m & 64) != 0) c += rect(p, vec2(0.0, 0.5 - t), vec2(1.0, 0.5 + t));
	return min(c, 1.0);
}

// numéro peint après les bandes de seuil ; q = (x depuis le bord gauche, distance au seuil) vus par le pilote
float numero(vec2 q, ivec3 n) {
	if (n.x < 0) {
		return 0.0;
	}
	float w = min(9.0, (largeur - 4.0) / 2.4);  // chiffres agrandis (≈2×) pour être lus en finale
	float h = w * 2.3;
	float x0 = largeur * 0.5 - w * 1.15;
	float y0 = 44.0;
	float c = 0.0;
	if (n.z >= 10) {  // lettre avant les chiffres (plus près du seuil)
		c += chiffre((q - vec2(largeur * 0.5 - w * 0.5, y0)) / vec2(w, h), n.z);
		y0 += h + 6.0;
	}
	c += chiffre((q - vec2(x0, y0)) / vec2(w, h), n.x);
	c += chiffre((q - vec2(x0 + w * 1.3, y0)) / vec2(w, h), n.y);
	return min(c, 1.0);
}

void fragment() {
	vec2 m = UV;
	vec2 fw = max(fwidth(m), vec2(0.02));
	vec3 herbe = vec3(0.17, 0.27, 0.07) * (0.92 + 0.08 * step(0.5, fract(m.x / 12.0)));  // bande tondue, passes de tondeuse
	bool sur_piste = m.x >= 0.0 && m.x <= largeur && m.y >= 0.0 && m.y <= longueur;
	vec3 c = herbe;
	float rugo = 1.0;
	if (sur_piste && revetue) {
		float milieu = abs(m.x - largeur * 0.5);
		vec3 enrobe = vec3(0.19, 0.19, 0.195) * (0.9 + 0.2 * bruit(m / vec2(3.0, 9.0)));
		float toucher = max(1.0 - smoothstep(150.0, 650.0, m.y), smoothstep(longueur - 650.0, longueur - 150.0, m.y));
		enrobe *= 1.0 - 0.45 * toucher * (1.0 - smoothstep(largeur * 0.12, largeur * 0.3, milieu)) * bruit(m / vec2(1.5, 25.0));  // gomme des pneus
		float p = 0.0;
		p = max(p, trait(m.x, 1.8, fw.x) + trait(largeur - m.x, 1.8, fw.x));  // bords
		float seuil = step(6.0, m.y) * step(m.y, 36.0) + step(longueur - 36.0, m.y) * step(m.y, longueur - 6.0);
		float bandes = mix(step(mod(m.x - 3.0, 4.0), 1.8), 0.45, smoothstep(0.8, 2.0, fw.x)) * step(3.0, m.x) * step(m.x, largeur - 3.0);
		p = max(p, seuil * bandes);
		float tirets = mix(step(mod(m.y - 60.0, 50.0), 30.0), 0.6, smoothstep(10.0, 30.0, fw.y));
		p = max(p, trait(milieu, 0.9, fw.x) * tirets * step(60.0, m.y) * step(m.y, longueur - 60.0));  // axe
		float visee = step(300.0, m.y) * step(m.y, 345.0) + step(longueur - 345.0, m.y) * step(m.y, longueur - 300.0);
		p = max(p, visee * trait(abs(milieu - 9.0), 6.0, fw.x));  // points de visée
		p = max(p, numero(m, num_a));
		p = max(p, numero(vec2(largeur, longueur) - m, num_b));
		c = mix(enrobe, vec3(0.75, 0.75, 0.72), clamp(p, 0.0, 1.0));
		rugo = 0.9;
	} else if (sur_piste) {  // piste en herbe : plus claire, balises blanches tous les 50 m et aux seuils
		c = vec3(0.22, 0.34, 0.09) * (0.94 + 0.06 * step(0.5, fract(m.x / 8.0)));
		float balise = trait(min(m.x, largeur - m.x), 1.2, fw.x) * trait(abs(mod(m.y + 25.0, 50.0) - 25.0), 3.0, fw.y);
		balise = max(balise, trait(min(m.y, longueur - m.y), 1.5, fw.y) * trait(abs(mod(m.x, largeur / 4.0) - largeur / 8.0), 2.0, fw.x));
		c = mix(c, vec3(0.8, 0.8, 0.78), balise);
	} else if (chevrons && m.x >= 0.0 && m.x <= largeur) {  // prolongements : enrobé sombre et chevrons jaunes
		float d = m.y < 0.0 ? -m.y : m.y - longueur;
		float v = d - abs(m.x - largeur * 0.5) * 0.8;
		float chev = mix(trait(abs(mod(v, 15.0) - 7.5), 3.0, fw.y), 0.3, smoothstep(4.0, 10.0, fw.y)) * step(8.0, d);
		c = mix(vec3(0.07, 0.07, 0.075), vec3(0.55, 0.42, 0.04), chev);
		rugo = 0.9;
	}
	ALBEDO = c;
	ROUGHNESS = rugo;
}
