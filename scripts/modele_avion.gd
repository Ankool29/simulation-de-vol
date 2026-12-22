class_name ModeleAvion
extends Node3D
## Cessna 172 fait en code (repère de l'avion : -Z vers l'avant, Y haut, X droite ; origine au centre de gravité) :
## fuselage profilé par sections, aile haute avec ailerons et volets, empennage avec profondeur et gouvernail,
## train caréné, hélice (pales puis disque flou), livrée et immatriculation. `animer()` suit les gouvernes de JSBSim.

const LIVREES := [
	{"nom": "Rouge", "base": Color(0.94, 0.94, 0.91), "bande": Color(0.72, 0.12, 0.1), "bande2": Color(0.2, 0.2, 0.22), "immat": "F-GKQB"},
	{"nom": "Bleue", "base": Color(0.94, 0.94, 0.92), "bande": Color(0.13, 0.27, 0.62), "bande2": Color(0.85, 0.7, 0.15), "immat": "F-HBZL"},
	{"nom": "Orange", "base": Color(0.86, 0.5, 0.14), "bande": Color(0.94, 0.94, 0.9), "bande2": Color(0.2, 0.3, 0.45), "immat": "F-GDRV"},
	{"nom": "Verte", "base": Color(0.94, 0.94, 0.9), "bande": Color(0.16, 0.45, 0.25), "bande2": Color(0.75, 0.75, 0.72), "immat": "F-BNXP"},
]
const VITRE := Color(0.1, 0.14, 0.2)
const SOMBRE := Color(0.12, 0.12, 0.13)
const METAL := Color(0.6, 0.62, 0.64)

# sections du fuselage : z, largeur, hauteur, centre y
# fuselage du 172 (z, largeur, hauteur, centre y) ; cotes : docs/AVIONS.md (CG à l'origine, sol à y = -1,40)
const SECTIONS := [[-1.97, 0.18, 0.18, -0.2], [-1.85, 0.62, 0.56, -0.25], [-1.45, 0.98, 0.84, -0.35], [-1.0, 1.1, 0.95, -0.33],
	[-0.55, 1.14, 1.33, -0.13], [0.6, 1.14, 1.36, -0.13], [1.4, 1.0, 1.1, -0.08], [2.5, 0.66, 0.78, 0.0], [4.0, 0.34, 0.48, 0.08], [5.6, 0.12, 0.26, 0.15]]

var livree := 0
var type_avion := "c172x"
var _helices: Array[Node3D] = []
var _pales_l: Array[MeshInstance3D] = []
var _disques: Array[MeshInstance3D] = []
var _trains := []  # [nœud, position sortie]
var _mat: StandardMaterial3D
var _aileron_g: Node3D
var _aileron_d: Node3D
var _volet_g: Node3D
var _volet_d: Node3D
var _profondeur: Node3D
var _direction: Node3D
var _parties: Array[Node3D] = []
var vue_interieure := false
var _interieur: Node3D
var _cadrans := {}  # nom -> cadran (MeshInstance3D)
var _manches: Array[Node3D] = []
var _gaz: Node3D
var _levier_train: Node3D
static var _mat_instrument: ShaderMaterial

const INTERIEUR := Color(0.3, 0.29, 0.27)
# zones peintes du fuselage : pare-brise [z0, z1] (haut), vitres [z0, z1, h0, h1] (h : hauteur relative -0.5..0.5), liserés de porte
# pare-brise [z0, z1, h mini] ; la lunette arrière du 172 est une « vitre » en haut du fuselage derrière l'aile
const PEINTURE_172 := {"pare_brise": [-0.85, -0.38, 0.15], "vitres": [[-0.36, 0.82, 0.05, 0.42], [0.95, 1.55, 0.05, 0.34], [1.3, 2.05, 0.36, 0.6]],
	"portes": [-0.38, 0.85]}
const PEINTURE_310 := {"pare_brise": [-1.45, -0.95, 0.05], "vitres": [[-0.9, -0.05, 0.1, 0.4], [0.1, 0.85, 0.1, 0.38], [1.0, 1.6, 0.1, 0.34]],
	"portes": [-0.95, 0.05]}
# place du pilote, tableau de bord (z de la face, y du haut, largeur), longueur de cabine habillée
const COCKPITS := {
	"c172x": {"oeil": Vector3(-0.27, 0.4, -0.08), "tableau": -0.62, "haut": 0.14, "largeur": 1.0, "cabine": Vector2(-0.8, 1.6)},
	"c310": {"oeil": Vector3(-0.3, 0.75, -0.28), "tableau": -0.95, "haut": 0.5, "largeur": 1.15, "cabine": Vector2(-1.2, 1.0)},
}
# profil d'aile (fraction de corde, épaisseur relative), boucle fermée du bord de fuite dessus au bord de fuite dessous
const PROFIL := [[1.0, 0.06], [0.6, 0.5], [0.3, 0.72], [0.12, 0.62], [0.03, 0.36], [0.0, 0.0], [0.03, -0.26], [0.12, -0.33],
	[0.3, -0.3], [0.6, -0.18], [1.0, -0.04]]


func construire(n_livree: int) -> void:
	livree = clampi(n_livree, 0, LIVREES.size() - 1)
	for p in _parties:
		p.queue_free()
	_parties.clear()
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.roughness = 0.55
	var l: Dictionary = LIVREES[livree]
	_helices.clear()
	_pales_l.clear()
	_disques.clear()
	_trains.clear()
	_manches.clear()
	_cadrans.clear()
	_levier_train = null
	vue_interieure = false
	if type_avion == "c310":
		_c310(l)
		return
	_ajouter(_fuselage(l, SECTIONS, PEINTURE_172))
	# aile haute profilée (corde 1,63 m puis effilée, dièdre ~1,7°) : partie centrale, panneaux extérieurs, saumons
	var y_aile := func(x: float) -> float: return 0.585 + 0.03 * absf(x)
	var aile := SurfaceTool.new()
	aile.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		_aile(aile, 0.0, s * 2.9, y_aile.call(0.0), y_aile.call(2.9), -0.38, 0.8, -0.38, 0.8, l.base, 0.17, 0.17)  # devant du volet
		_aile(aile, s * 2.9, s * 5.2, y_aile.call(2.9), y_aile.call(5.2), -0.38, 0.72, -0.08, 0.72, l.base, 0.17, 0.12)  # devant de l'aileron
		_aile(aile, s * 5.2, s * 5.5, y_aile.call(5.2), y_aile.call(5.5), -0.08, 1.05, 0.08, 0.85, l.bande, 0.12, 0.05)  # saumon
	_ajouter(_maille(aile))
	_volet_g = _gouverne(Vector3(-1.75, y_aile.call(1.75), 0.8), 2.3, 0.45, l.base)
	_volet_d = _gouverne(Vector3(1.75, y_aile.call(1.75), 0.8), 2.3, 0.45, l.base)
	_aileron_g = _gouverne(Vector3(-4.05, y_aile.call(4.05), 0.72), 2.3, 0.33, l.base)
	_aileron_d = _gouverne(Vector3(4.05, y_aile.call(4.05), 0.72), 2.3, 0.33, l.base)
	# haubans : du bas du fuselage au longeron avant
	for s in [-1.0, 1.0]:
		_ajouter(_barre(Vector3(s * 0.52, -0.6, 0.15), Vector3(s * 2.65, 0.6, -0.05), 0.05, METAL))
	# empennage horizontal (3,4 m) et profondeur
	var plan := SurfaceTool.new()
	plan.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		_aile(plan, 0.0, s * 1.7, 0.12, 0.12, 4.55, 5.15, 4.85, 5.15, l.base, 0.08, 0.06)
	_ajouter(_maille(plan))
	_profondeur = _gouverne(Vector3(0, 0.12, 5.15), 3.2, 0.42, l.bande, 0.06)
	# dérive en flèche (sommet à 2,72 m du sol), raccord dorsal et gouvernail
	var derive := SurfaceTool.new()
	derive.begin(Mesh.PRIMITIVE_TRIANGLES)
	_derive(derive, [Vector3(0, 0.3, 3.9), Vector3(0, 0.3, 5.45), Vector3(0, 1.27, 5.5), Vector3(0, 1.27, 5.12)], l.base)
	_derive(derive, [Vector3(0, 0.38, 2.7), Vector3(0, 0.3, 3.95), Vector3(0, 0.52, 3.95), Vector3(0, 0.41, 2.75)], l.base)
	_ajouter(_maille(derive))
	_direction = Node3D.new()
	_direction.position = Vector3(0, 0.28, 5.45)
	var gouv := SurfaceTool.new()
	gouv.begin(Mesh.PRIMITIVE_TRIANGLES)
	_derive(gouv, [Vector3(0, 0, 0), Vector3(0, 0, 0.5), Vector3(0, 0.99, 0.42), Vector3(0, 0.99, 0.08)], l.bande)
	_direction.add_child(_maille(gouv))
	_ajouter(_direction)
	# train fixe caréné aux points de contact JSBSim : voie 2,55 m, empattement 1,65 m, roues au sol (y = -1,40)
	for s in [-1.0, 1.0]:
		_ajouter(_barre(Vector3(s * 0.45, -0.62, 0.4), Vector3(s * 1.25, -1.15, 0.437), 0.06, METAL))
		_ajouter(_carenage(Vector3(s * 1.276, -1.12, 0.437), l.base))
	_ajouter(_barre(Vector3(0, -0.5, -1.2), Vector3(0, -1.12, -1.214), 0.05, METAL))
	_ajouter(_carenage(Vector3(0, -1.15, -1.214), l.base))
	_helice_en(Vector3(0, -0.2, -2.03), l, 0.95)
	# détails : antennes, Pitot, échappement, entrées d'air, feux de bout d'aile
	_antenne(SECTIONS, 2.0)
	_antenne(SECTIONS, 2.65)
	_antenne(SECTIONS, 1.35, true)
	_ajouter(_barre(Vector3(-3.6, 0.62, -0.25), Vector3(-3.6, 0.62, -0.72), 0.025, METAL))
	var b := _section(SECTIONS, -1.0)
	_ajouter(_barre(Vector3(0.22, b.z - b.y * 0.38, -1.05), Vector3(0.22, b.z - b.y * 0.38 - 0.14, -0.85), 0.06, SOMBRE))
	for s in [-1.0, 1.0]:
		_ajouter(_ovoide(Vector3(s * 0.22, -0.3, -1.84), Vector3(0.16, 0.1, 0.06), SOMBRE))
	_feux_bouts(Vector3(5.52, 0.75, 0.15))
	_immatriculation(l, Vector3(0.3, 0.02, 3.1), 0.0065)
	_cockpit(l, SECTIONS, PEINTURE_172)


## Vue cockpit : intérieur visible seulement depuis la place du pilote.
func vue_cockpit(v: bool) -> void:
	if _interieur and v != vue_interieure:
		vue_interieure = v
		_interieur.visible = v


func oeil() -> Vector3:
	return COCKPITS[type_avion].oeil


## Tableau de bord : aiguilles, horizon, manches, gaz et levier du train (vue cockpit seulement).
func tableau(m: Dictionary, cmd: Dictionary, roulis: float, tangage: float, taux_virage: float, ny: float) -> void:
	var vmax := 250.0 if type_avion == "c310" else 200.0
	_aiguille("vitesse", clampf(m.vitesse_kt / vmax, 0.0, 1.0) * 5.6)
	_aiguille("altitude", fposmod(m.altitude_ft, 1000.0) / 1000.0 * TAU, m.altitude_ft / 10000.0 * TAU)
	_aiguille("vario", -PI / 2 + clampf(m.vario_ftmin / 2000.0, -1.0, 1.0) * PI * 0.85)
	_aiguille("horizon", roulis, tangage)
	_aiguille("cap", deg_to_rad(m.cap_deg))
	_aiguille("virage", -clampf(taux_virage / deg_to_rad(3.0) * deg_to_rad(20.0), -0.7, 0.7), clampf(-ny * 5.0, -1.0, 1.0))
	_aiguille("regime", -2.618 + clampf(m.regime / 3500.0, 0.0, 1.0) * 5.236)
	if _cadrans.has("regime2"):
		_aiguille("regime2", -2.618 + clampf(m.regime2 / 3500.0, 0.0, 1.0) * 5.236)
	var cp: Dictionary = COCKPITS[type_avion]
	for k in _manches:
		k.position.z = cp.tableau + 0.2 + cmd.manche_y * 0.07
		k.rotation.z = -cmd.manche_x * 1.0
	_gaz.position.z = cp.tableau + 0.1 * (1.0 - cmd.gaz)
	if _levier_train:
		_levier_train.position.y = cp.haut - 0.36 + 0.06 * (1.0 - cmd.train)


func _aiguille(nom: String, a1: float, a2 := -100.0) -> void:
	var c: MeshInstance3D = _cadrans.get(nom)
	if c:
		c.set_instance_shader_parameter("a1", a1)
		c.set_instance_shader_parameter("a2", a2)


## Positions des gouvernes lues dans JSBSim (radians ; positif = bord de fuite vers le bas, gouvernail positif = vers la
## gauche), volets 0..1, régime moteur (tr/min).
func animer(aileron_g: float, aileron_d: float, profondeur: float, direction: float, volets: float, regime: float, delta: float,
		regime2 := 0.0, train := 1.0) -> void:
	if _aileron_g == null:
		return
	_aileron_g.rotation.x = aileron_g
	_aileron_d.rotation.x = aileron_d
	_volet_g.rotation.x = deg_to_rad(30.0 * volets)
	_volet_d.rotation.x = deg_to_rad(30.0 * volets)
	_profondeur.rotation.x = profondeur
	_direction.rotation.y = -direction
	for t in _trains:  # train rentrant : remonte dans la nacelle ou le fuselage
		t[0].position = t[1] + Vector3(0, 0.85 * (1.0 - train), 0)
		t[0].visible = train > 0.08
	var regimes := [regime, regime2 if _helices.size() > 1 else regime]
	for k in _helices.size():
		_helices[k].rotate_z(regimes[k] / 60.0 * TAU * delta * 0.13 * (1 if k == 0 else -1))  # ralenti visuel (stroboscopique)
		var flou := clampf((regimes[k] - 900.0) / 700.0, 0.0, 1.0)
		_pales_l[k].visible = flou < 0.8
		_disques[k].visible = flou > 0.2


func _ajouter(n: Node3D) -> void:
	if n is GeometryInstance3D:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(n)
	_parties.append(n)


## Les faces sont construites dans le sens trigonométrique ; Godot affiche le sens horaire : on inverse chaque triangle.
func _maille(st: SurfaceTool) -> MeshInstance3D:
	var a := st.commit_to_arrays()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, v.size(), 3):
		for k in [0, 2, 1]:
			t.set_color(c[i + k])
			t.add_vertex(v[i + k])
	t.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = t.commit()
	mi.material_override = _mat
	return mi


func _couleur(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	return m


## Triangle orienté vers l'extérieur (loin de ref), ou vers l'intérieur si dedans ; _maille inverse ensuite l'ordre.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ref: Vector3, col: Color, dedans := false) -> void:
	var dehors := (b - a).cross(c - a).dot((a + b + c) / 3.0 - ref) > 0.0
	for q in ([a, b, c] if dehors != dedans else [a, c, b]):
		st.set_color(col)
		st.add_vertex(q)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ref: Vector3, col: Color, dedans := false) -> void:
	_tri(st, a, b, c, ref, col, dedans)
	_tri(st, a, c, d, ref, col, dedans)


func _centre(pts: Array) -> Vector3:
	var c := Vector3.ZERO
	for q in pts:
		c += q
	return c / pts.size()


## Section du fuselage à la position z (largeur, hauteur, centre y), lissée entre les sections données (Catmull-Rom).
func _section(sections: Array, z: float) -> Vector3:
	var n := sections.size()
	var i := 0
	while i < n - 2 and z > float(sections[i + 1][0]):
		i += 1
	var t := clampf((z - float(sections[i][0])) / (float(sections[i + 1][0]) - float(sections[i][0])), 0.0, 1.0)
	var r := Vector3.ZERO
	for k in 3:
		var p0 := float(sections[maxi(i - 1, 0)][k + 1])
		var p1 := float(sections[i][k + 1])
		var p2 := float(sections[i + 1][k + 1])
		var p3 := float(sections[mini(i + 2, n - 1)][k + 1])
		r[k] = 0.5 * (2.0 * p1 + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (3.0 * p1 - p0 - 3.0 * p2 + p3) * t * t * t)
	r.x = maxf(r.x, 0.02)
	r.y = maxf(r.y, 0.02)
	return r


func _peinture(l: Dictionary, p: Dictionary, z: float, h: float) -> Color:
	var pb: Array = p.pare_brise
	if z > pb[0] and z < pb[1] and h > pb[2]:
		return VITRE
	for v in p.vitres:
		if z > v[0] and z < v[1] and h > v[2] and h < v[3]:
			return VITRE
	for zp in p.portes:
		if absf(z - zp) < 0.07 and h > -0.36 and h < 0.12:
			return l.base.darkened(0.4)
	if h > -0.12 and h < 0.02 and z > pb[0] - 0.8:
		return l.bande
	if h < -0.16 and h > -0.24 and z > pb[0] - 0.8:
		return l.bande2
	return l.base


## Fuselage lissé : anneaux tous les 12 cm (section arrondie, fond plus plat), couleur par facette (vitres, bandes, portes).
## Avec une cabine (z0, z1) : habillage intérieur de cette longueur, faces vers l'intérieur, vitres ouvertes.
func _fuselage(l: Dictionary, sections: Array, p: Dictionary, cabine := Vector2.ZERO) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 20
	var z0 := float(sections[0][0])
	var z1 := float(sections[sections.size() - 1][0])
	var nb := int((z1 - z0) / 0.12)
	var anneaux := []
	var secs := []
	for i in nb + 1:
		var z := lerpf(z0, z1, float(i) / nb)
		var s := _section(sections, z)
		var a := []
		for k in n:
			var t := TAU * k / n
			var sx := signf(sin(t)) * pow(absf(sin(t)), 0.8)
			var sy := signf(cos(t)) * pow(absf(cos(t)), 0.8)
			a.append(Vector3(sx * s.x / 2, s.z + (sy if sy > 0.0 else sy * 0.8) * s.y / 2, z))
		anneaux.append(a)
		secs.append(s)
	var dedans := cabine != Vector2.ZERO
	for i in nb:
		var s: Vector3 = (secs[i] + secs[i + 1]) / 2.0
		var zc := lerpf(z0, z1, (i + 0.5) / nb)
		if dedans and (zc < cabine.x or zc > cabine.y):
			continue
		var ref := Vector3(0, s.z, zc)
		for k in n:
			var q := [anneaux[i][k], anneaux[i][(k + 1) % n], anneaux[i + 1][(k + 1) % n], anneaux[i + 1][k]]
			var c := _centre(q)
			var couleur := _peinture(l, p, c.z, (c.y - s.z) / s.y)
			if dedans:
				if couleur == VITRE:
					continue
				couleur = INTERIEUR
			_quad(st, q[0], q[1], q[2], q[3], ref, couleur, dedans)
	if not dedans:
		var s0: Vector3 = secs[0]
		var sn: Vector3 = secs[nb]
		for k in n:
			_tri(st, anneaux[0][k], anneaux[0][(k + 1) % n], Vector3(0, s0.z, z0 - 0.02), Vector3(0, s0.z, z0 + 0.3), l.base)
			_tri(st, anneaux[nb][k], anneaux[nb][(k + 1) % n], Vector3(0, sn.z, z1 + 0.1), Vector3(0, sn.z, z1 - 0.3), l.base)
	return _maille(st)


## Aile profilée entre x0 et x1 (y0/y1), bord d'attaque za, bord de fuite zf, épaisseur ep à l'emplanture et ep1 au bout.
func _aile(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, za0: float, zf0: float, za1: float, zf1: float, c: Color,
		ep: float, ep1: float) -> void:
	var b0 := []
	var b1 := []
	for q in PROFIL:
		b0.append(Vector3(x0, y0 + q[1] * ep, lerpf(za0, zf0, q[0])))
		b1.append(Vector3(x1, y1 + q[1] * ep1, lerpf(za1, zf1, q[0])))
	var c0 := _centre(b0)
	var c1 := _centre(b1)
	var m := PROFIL.size()
	for k in m:
		_quad(st, b0[k], b0[(k + 1) % m], b1[(k + 1) % m], b1[k], (c0 + c1) / 2.0, c)
	for k in range(1, m - 1):
		_tri(st, b0[0], b0[k], b0[k + 1], c0.lerp(c1, 0.2), c)
		_tri(st, b1[0], b1[k], b1[k + 1], c1.lerp(c0, 0.2), c)


## Panneau épais (gouvernes) : trapèze entre x0 et x1 (y0/y1), bord d'attaque za, bord de fuite zf.
func _panneau(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, za0: float, zf0: float, za1: float, zf1: float, c: Color, ep := 0.15) -> void:
	var d := [Vector3(x0, y0 + ep / 2, za0), Vector3(x1, y1 + ep / 2, za1), Vector3(x1, y1 + ep / 4, zf1), Vector3(x0, y0 + ep / 4, zf0)]
	var u := [Vector3(x0, y0 - ep / 2, za0), Vector3(x1, y1 - ep / 2, za1), Vector3(x1, y1 - ep / 4, zf1), Vector3(x0, y0 - ep / 4, zf0)]
	var ref := _centre(d + u)
	for f in [[d[0], d[1], d[2], d[3]], [u[0], u[1], u[2], u[3]], [u[0], u[1], d[1], d[0]], [d[3], d[2], u[2], u[3]],
			[u[1], u[2], d[2], d[1]], [d[0], d[3], u[3], u[0]]]:
		_quad(st, f[0], f[1], f[2], f[3], ref, c)


## Gouverne articulée sur son bord d'attaque (rotation autour de X) : volet, aileron, profondeur.
func _gouverne(charniere: Vector3, envergure: float, corde: float, c: Color, ep := 0.08) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = charniere
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_panneau(st, -envergure / 2, envergure / 2, 0.0, 0.0, 0.0, corde, 0.0, corde, c, ep)
	pivot.add_child(_maille(st))
	_ajouter(pivot)
	return pivot


func _derive(st: SurfaceTool, p: Array, c: Color) -> void:
	var e := Vector3(0.04, 0, 0)
	var ref := _centre(p)
	for f in [[p[0] + e, p[1] + e, p[2] + e, p[3] + e], [p[3] - e, p[2] - e, p[1] - e, p[0] - e],
			[p[0] - e, p[0] + e, p[3] + e, p[3] - e], [p[1] + e, p[1] - e, p[2] - e, p[2] + e], [p[3] + e, p[2] + e, p[2] - e, p[3] - e],
			[p[0] + e, p[1] + e, p[1] - e, p[0] - e]]:
		_quad(st, f[0], f[1], f[2], f[3], ref, c)


func _barre(a: Vector3, b: Vector3, r: float, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(r, r, a.distance_to(b))
	mi.mesh = box
	mi.material_override = _couleur(c)
	mi.position = (a + b) / 2
	mi.basis = Basis.looking_at(b - a, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.FORWARD)
	return mi


func _boite(p: Vector3, taille: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = taille
	mi.mesh = box
	mi.position = p
	mi.material_override = _couleur(c)
	return mi


## Carénage de roue (ovoïde) et roue dessous.
func _carenage(p: Vector3, c: Color) -> Node3D:
	var n := Node3D.new()
	n.position = p
	var ov := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 10
	s.rings = 6
	ov.mesh = s
	ov.scale = Vector3(0.32, 0.5, 1.15)
	ov.material_override = _couleur(c)
	n.add_child(ov)
	var roue := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.2
	cyl.bottom_radius = 0.2
	cyl.height = 0.14
	cyl.radial_segments = 10
	roue.mesh = cyl
	roue.position = Vector3(0, -0.08, 0)
	roue.rotation_degrees.z = 90
	roue.material_override = _couleur(SOMBRE)
	n.add_child(roue)
	return n


## Antenne fine sur le dos (ou sous le ventre) du fuselage, inclinée vers l'arrière.
func _antenne(sections: Array, z: float, dessous := false) -> void:
	var s := _section(sections, z)
	var y := s.z - s.y * 0.4 if dessous else s.z + s.y * 0.5
	_ajouter(_barre(Vector3(0, y - (-0.02 if dessous else 0.02), z), Vector3(0, y + (-0.18 if dessous else 0.3), z + 0.12), 0.025, SOMBRE))


## Feux de navigation en relief : rouge à gauche, vert à droite.
func _feux_bouts(p: Vector3) -> void:
	for s in [-1.0, 1.0]:
		var f := _ovoide(Vector3(p.x * s, p.y, p.z), Vector3(0.1, 0.08, 0.16), Color(0.9, 0.1, 0.08) if s < 0 else Color(0.1, 0.85, 0.2))
		f.material_override.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ajouter(f)


func _immatriculation(l: Dictionary, p: Vector3, taille: float) -> void:
	for s in [-1.0, 1.0]:
		var t := Label3D.new()
		t.text = l.immat
		t.font = Instruments.police_fixe()
		t.font_size = 48
		t.pixel_size = taille
		t.outline_size = 0
		t.modulate = l.bande2
		t.double_sided = false
		t.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		t.position = Vector3(s * p.x, p.y, p.z)
		t.rotation_degrees = Vector3(0, -90.0 * s, 0)
		_ajouter(t)


## Cessna 310 : bimoteur à aile basse, nacelles, réservoirs de bout d'aile, train rentrant.
# 310 nez court (G à Q), sol à y = -1,01 ; roues aux points de contact JSBSim (voie 3,6 m, empattement 2,82 m)
const SECTIONS_310 := [[-3.55, 0.16, 0.16, 0.3], [-3.3, 0.62, 0.55, 0.3], [-2.5, 1.0, 0.95, 0.33], [-1.6, 1.25, 1.3, 0.42],
	[-0.6, 1.3, 1.45, 0.48], [1.2, 1.25, 1.35, 0.48], [2.5, 0.85, 0.95, 0.55], [3.8, 0.45, 0.6, 0.68], [5.0, 0.15, 0.3, 0.8]]


func _c310(l: Dictionary) -> void:
	_ajouter(_fuselage(l, SECTIONS_310, PEINTURE_310))
	var y_aile := func(x: float) -> float: return 0.02 + 0.06 * absf(x)
	var aile := SurfaceTool.new()
	aile.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		_aile(aile, 0.0, s * 3.5, y_aile.call(0.0), y_aile.call(3.5), -0.44, 0.95, -0.4, 0.95, l.base, 0.26, 0.2)
		_aile(aile, s * 3.5, s * 5.25, y_aile.call(3.5), y_aile.call(5.25), -0.4, 0.62, -0.25, 0.62, l.base, 0.18, 0.14)
	_ajouter(_maille(aile))
	_volet_g = _gouverne(Vector3(-2.2, y_aile.call(2.2) - 0.06, 0.95), 2.6, 0.36, l.base)
	_volet_d = _gouverne(Vector3(2.2, y_aile.call(2.2) - 0.06, 0.95), 2.6, 0.36, l.base)
	_aileron_g = _gouverne(Vector3(-4.35, y_aile.call(4.35), 0.62), 1.7, 0.33, l.base)
	_aileron_d = _gouverne(Vector3(4.35, y_aile.call(4.35), 0.62), 1.7, 0.33, l.base)
	for s in [-1.0, 1.0]:
		var reservoir := _ovoide(Vector3(s * 5.41, y_aile.call(5.25) + 0.03, -0.15), Vector3(0.42, 0.42, 2.5), l.bande)
		reservoir.rotation.z = -s * deg_to_rad(12.0)  # « Stabila-Tip » : relevé vers l'extérieur
		reservoir.rotation.x = deg_to_rad(-3.0)
		_ajouter(reservoir)
		_ajouter(_ovoide(Vector3(s * 1.8, 0.18, -0.65), Vector3(0.78, 0.82, 3.7), l.base))  # nacelle (dépasse derrière l'aile)
		_ajouter(_ovoide(Vector3(s * 1.8, -0.05, -2.35), Vector3(0.32, 0.14, 0.2), SOMBRE))  # entrée d'air
		_ajouter(_barre(Vector3(s * 2.13, 0.02, -0.6), Vector3(s * 2.16, -0.02, -0.1), 0.07, SOMBRE))  # échappement
		_helice_en(Vector3(s * 1.8, 0.22, -2.55), l, 0.99)
	var plan := SurfaceTool.new()
	plan.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		_aile(plan, 0.0, s * 2.3, 0.82, 0.87, 3.85, 4.55, 4.2, 4.55, l.base, 0.09, 0.06)
	_ajouter(_maille(plan))
	_profondeur = _gouverne(Vector3(0, 0.84, 4.55), 4.4, 0.4, l.bande, 0.06)
	var derive := SurfaceTool.new()
	derive.begin(Mesh.PRIMITIVE_TRIANGLES)
	_derive(derive, [Vector3(0, 0.95, 3.4), Vector3(0, 0.95, 4.9), Vector3(0, 2.01, 5.05), Vector3(0, 2.01, 4.55)], l.base)
	_ajouter(_maille(derive))
	_direction = Node3D.new()
	_direction.position = Vector3(0, 0.95, 4.9)
	var gouv := SurfaceTool.new()
	gouv.begin(Mesh.PRIMITIVE_TRIANGLES)
	_derive(gouv, [Vector3(0, 0, 0), Vector3(0, 0, 0.45), Vector3(0, 1.06, 0.45), Vector3(0, 1.06, 0.15)], l.bande)
	_direction.add_child(_maille(gouv))
	_ajouter(_direction)
	for g in [[Vector3(0, -0.12, -2.7), 0.18], [Vector3(-1.8, -0.19, 0.12), 0.22], [Vector3(1.8, -0.19, 0.12), 0.22]]:
		var p: Vector3 = g[0]
		var jambe := Node3D.new()
		jambe.position = p
		jambe.add_child(_barre(Vector3(0, 0.25, 0), Vector3(0, -0.5, 0), 0.08, METAL))
		var roue := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = g[1]
		cyl.bottom_radius = g[1]
		cyl.height = 0.16
		cyl.radial_segments = 10
		roue.mesh = cyl
		roue.position = Vector3(0, -0.6, 0)
		roue.rotation_degrees.z = 90
		roue.material_override = _couleur(SOMBRE)
		jambe.add_child(roue)
		if p.x == 0.0:  # trappes : deux sous le nez, une à l'extérieur de chaque train principal
			for s in [-1.0, 1.0]:
				jambe.add_child(_boite(Vector3(s * 0.2, 0.0, 0.0), Vector3(0.03, 0.45, 0.42), l.base))
		else:
			jambe.add_child(_boite(Vector3(signf(p.x) * 0.2, -0.08, 0.0), Vector3(0.03, 0.62, 0.55), l.base))
		_ajouter(jambe)
		_trains.append([jambe, p])
	_antenne(SECTIONS_310, 1.6)
	_antenne(SECTIONS_310, 2.5)
	_antenne(SECTIONS_310, 0.8, true)
	_ajouter(_barre(Vector3(-3.9, 0.17, -0.3), Vector3(-3.9, 0.17, -0.75), 0.025, METAL))
	_feux_bouts(Vector3(5.64, 0.4, -0.2))
	_immatriculation(l, Vector3(0.43, 0.55, 2.4), 0.0085)
	_cockpit(l, SECTIONS_310, PEINTURE_310)


## Intérieur vu de la place du pilote : habillage de cabine, tableau de bord à 6 instruments + compte-tours,
## deux manches, manette des gaz, levier du train (310).
func _cockpit(l: Dictionary, sections: Array, p: Dictionary) -> void:
	var cp: Dictionary = COCKPITS[type_avion]
	_interieur = Node3D.new()
	_interieur.visible = false
	_ajouter(_interieur)
	var coque := _fuselage(l, sections, p, cp.cabine)
	coque.scale = Vector3(0.96, 0.97, 1.0)
	_interieur.add_child(coque)
	var z: float = cp.tableau
	var haut: float = cp.haut
	_interieur.add_child(_boite(Vector3(0, haut - 0.25, z - 0.08), Vector3(cp.largeur, 0.5, 0.16), Color(0.22, 0.22, 0.24)))
	_interieur.add_child(_boite(Vector3(0, haut + 0.03, z - 0.05), Vector3(cp.largeur, 0.04, 0.16), SOMBRE))  # casquette
	if _mat_instrument == null:
		_mat_instrument = ShaderMaterial.new()
		_mat_instrument.shader = load("res://shaders/instrument.gdshader")
	var noms := [["vitesse", "horizon", "altitude"], ["virage", "cap", "vario"]]
	for j in 2:
		for i in 3:
			_cadran(noms[j][i], Vector3(-0.41 + 0.11 * i, haut - 0.08 - 0.11 * j, z + 0.002))
	_cadran("regime", Vector3(0.02, haut - 0.08, z + 0.002))
	if type_avion == "c310":
		_cadran("regime2", Vector3(0.13, haut - 0.08, z + 0.002))
	for x in [-0.3, 0.3]:
		var m := Node3D.new()
		m.position = Vector3(x, haut - 0.3, z + 0.2)
		m.add_child(_boite(Vector3(0, 0, -0.13), Vector3(0.035, 0.035, 0.26), SOMBRE))  # colonne
		m.add_child(_boite(Vector3.ZERO, Vector3(0.3, 0.035, 0.035), SOMBRE))  # volant en cornes
		for s in [-1.0, 1.0]:
			m.add_child(_boite(Vector3(s * 0.15, 0.04, 0), Vector3(0.035, 0.11, 0.035), SOMBRE))
		_interieur.add_child(m)
		_manches.append(m)
	_gaz = Node3D.new()
	_gaz.position = Vector3(0.0, haut - 0.4, z)
	_gaz.add_child(_boite(Vector3(0, 0, 0.06), Vector3(0.02, 0.02, 0.12), METAL))
	_gaz.add_child(_ovoide(Vector3(0, 0, 0.13), Vector3(0.05, 0.05, 0.05), SOMBRE))
	_interieur.add_child(_gaz)
	if type_avion == "c310":
		_levier_train = Node3D.new()
		_levier_train.position = Vector3(0.2, haut - 0.36, z + 0.03)
		_levier_train.add_child(_boite(Vector3(0, 0, -0.02), Vector3(0.015, 0.015, 0.05), METAL))
		_levier_train.add_child(_ovoide(Vector3.ZERO, Vector3(0.05, 0.03, 0.05), Color(0.92, 0.92, 0.9)))
		_interieur.add_child(_levier_train)
	for n in _interieur.find_children("*", "GeometryInstance3D", true, false):
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _cadran(nom: String, p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.1, 0.1)
	mi.mesh = q
	mi.material_override = _mat_instrument
	mi.position = p
	_interieur.add_child(mi)
	mi.set_instance_shader_parameter("mode", {"horizon": 1, "cap": 2, "virage": 3}.get(nom, 0))
	mi.set_instance_shader_parameter("graduations", {"vitesse": 11.22, "altitude": 10.0, "vario": 9.42}.get(nom, 8.4))
	mi.set_instance_shader_parameter("origine", {"vario": -PI / 2, "regime": -2.618, "regime2": -2.618}.get(nom, 0.0))
	_cadrans[nom] = mi


func _ovoide(p: Vector3, taille: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 1.0
	s.radial_segments = 12
	s.rings = 6
	mi.mesh = s
	mi.scale = taille
	mi.position = p
	mi.material_override = _couleur(c)
	return mi


## Hélice : casserole, deux pales vrillées et effilées (bouts jaunes), disque flou à haut régime.
func _helice_en(p: Vector3, l: Dictionary, rayon: float) -> void:
	var h := Node3D.new()
	h.position = p
	h.add_child(_ovoide(Vector3(0, 0, -0.08), Vector3(0.34, 0.34, 0.5), l.bande))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		var prec := []
		var nb := 6
		for i in nb + 1:
			var f := float(i) / nb
			var r := lerpf(0.12, rayon, f)
			var corde := (0.12 + 0.05 * sin(f * PI)) * (1.0 - 0.45 * pow(f, 4))
			var beta := deg_to_rad(lerpf(40.0, 12.0, f))
			var d := Vector3(0, cos(beta), sin(beta)) * corde / 2.0
			var e := Vector3(0, -sin(beta), cos(beta)) * 0.018
			var sec := []
			for q in [d + e, -d + e, -d - e, d - e]:
				sec.append(Vector3(s * r, s * q.y, q.z))  # deuxième pale : demi-tour autour de l'axe
			var col := Color(0.85, 0.7, 0.15) if f > 0.88 else SOMBRE
			if i > 0:
				var ref := Vector3(s * (r - (rayon - 0.12) / nb / 2.0), 0, 0)
				for k in 4:
					_quad(st, prec[k], prec[(k + 1) % 4], sec[(k + 1) % 4], sec[k], ref, col)
			prec = sec
		_quad(st, prec[0], prec[1], prec[2], prec[3], Vector3(s * (rayon - 0.05), 0, 0), Color(0.85, 0.7, 0.15))
	var pales := _maille(st)
	h.add_child(pales)
	var disque := MeshInstance3D.new()
	var dm := CylinderMesh.new()
	dm.top_radius = rayon
	dm.bottom_radius = rayon
	dm.height = 0.01
	dm.radial_segments = 20
	disque.mesh = dm
	disque.rotation_degrees.x = 90
	var md := StandardMaterial3D.new()
	md.albedo_color = Color(0.15, 0.15, 0.16, 0.22)
	md.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	md.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	disque.material_override = md
	disque.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	h.add_child(disque)
	_ajouter(h)
	_helices.append(h)
	_pales_l.append(pales)
	_disques.append(disque)
