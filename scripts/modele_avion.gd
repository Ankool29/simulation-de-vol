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
const SECTIONS := [[-2.72, 0.18, 0.18, -0.12], [-2.6, 0.62, 0.62, -0.12], [-2.2, 0.98, 0.95, -0.06], [-1.45, 1.1, 1.22, 0.05],
	[-0.9, 1.14, 1.42, 0.14], [0.3, 1.14, 1.42, 0.14], [1.1, 1.0, 1.15, 0.18], [2.2, 0.66, 0.8, 0.26], [3.6, 0.34, 0.48, 0.36], [4.95, 0.12, 0.24, 0.45]]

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
var _helice: Node3D
var _pales: MeshInstance3D
var _disque: MeshInstance3D
var _parties: Array[Node3D] = []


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
	if type_avion == "c310":
		_c310(l)
		return
	_ajouter(_fuselage(l, SECTIONS))
	# aile haute : partie centrale, panneaux extérieurs effilés, saumons
	var aile := SurfaceTool.new()
	aile.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		_panneau(aile, s * 0.0, s * 2.9, 0.85, 0.85, -1.15, 0.42, -1.15, 0.42, l.base)  # intérieur (devant du bord de fuite : volet)
		_panneau(aile, s * 2.9, s * 5.2, 0.85, 0.9, -1.15, 0.38, -0.95, 0.12, l.base)  # extérieur (devant de l'aileron)
		_panneau(aile, s * 5.2, s * 5.5, 0.9, 0.9, -0.95, 0.42, -0.85, 0.3, l.bande)  # saumon
	_ajouter(_maille(aile))
	_volet_g = _gouverne(Vector3(-1.75, 0.85, 0.42), 2.3, 0.45, l.base)
	_volet_d = _gouverne(Vector3(1.75, 0.85, 0.42), 2.3, 0.45, l.base)
	_aileron_g = _gouverne(Vector3(-4.05, 0.87, 0.3), 2.3, 0.4, l.base)
	_aileron_d = _gouverne(Vector3(4.05, 0.87, 0.3), 2.3, 0.4, l.base)
	# haubans
	for s in [-1.0, 1.0]:
		_ajouter(_barre(Vector3(s * 0.55, -0.4, -0.55), Vector3(s * 2.75, 0.8, -0.55), 0.05, METAL))
	# empennage horizontal et profondeur
	var plan := SurfaceTool.new()
	plan.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		_panneau(plan, 0.0, s * 1.75, 0.42, 0.42, 4.0, 4.65, 4.35, 4.65, l.base, 0.07)
	_ajouter(_maille(plan))
	_profondeur = _gouverne(Vector3(0, 0.42, 4.65), 3.3, 0.42, l.bande, 0.06)
	# dérive en flèche et gouvernail
	var derive := SurfaceTool.new()
	derive.begin(Mesh.PRIMITIVE_TRIANGLES)
	_derive(derive, [Vector3(0, 0.45, 3.5), Vector3(0, 0.45, 4.75), Vector3(0, 1.95, 4.95), Vector3(0, 1.95, 4.55)], l.base)
	_ajouter(_maille(derive))
	_direction = Node3D.new()
	_direction.position = Vector3(0, 0.45, 4.75)
	var gouv := SurfaceTool.new()
	gouv.begin(Mesh.PRIMITIVE_TRIANGLES)
	_derive(gouv, [Vector3(0, 0, 0), Vector3(0, 0, 0.5), Vector3(0, 1.5, 0.5), Vector3(0, 1.5, 0.2)], l.bande)
	_direction.add_child(_maille(gouv))
	_ajouter(_direction)
	# train fixe caréné
	for s in [-1.0, 1.0]:
		_ajouter(_barre(Vector3(s * 0.4, -0.5, 0.35), Vector3(s * 1.2, -0.95, 0.4), 0.06, METAL))
		_ajouter(_carenage(Vector3(s * 1.22, -1.0, 0.4), l.base))
	_ajouter(_barre(Vector3(0, -0.5, -2.0), Vector3(0, -0.95, -2.0), 0.05, METAL))
	_ajouter(_carenage(Vector3(0, -1.0, -2.0), l.base))
	# hélice : cône, deux pales, disque flou
	_helice = Node3D.new()
	_helice.position = Vector3(0, -0.12, -2.78)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.17
	cone.height = 0.32
	cone.radial_segments = 8
	var mc := MeshInstance3D.new()
	mc.mesh = cone
	mc.rotation_degrees.x = -90
	mc.material_override = _couleur(l.bande)
	_helice.add_child(mc)
	_pales = MeshInstance3D.new()
	var pales := BoxMesh.new()
	pales.size = Vector3(1.9, 0.13, 0.04)
	_pales.mesh = pales
	_pales.material_override = _couleur(SOMBRE)
	_helice.add_child(_pales)
	_disque = MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 0.95
	disque.bottom_radius = 0.95
	disque.height = 0.01
	disque.radial_segments = 20
	_disque.mesh = disque
	_disque.rotation_degrees.x = 90
	var md := StandardMaterial3D.new()
	md.albedo_color = Color(0.15, 0.15, 0.16, 0.22)
	md.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	md.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_disque.material_override = md
	_disque.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_helice.add_child(_disque)
	_ajouter(_helice)
	_helices.append(_helice)
	_pales_l.append(_pales)
	_disques.append(_disque)
	# immatriculation peinte sur les flancs
	for s in [-1.0, 1.0]:
		var t := Label3D.new()
		t.text = l.immat
		t.font = Instruments.police_fixe()
		t.font_size = 48
		t.pixel_size = 0.0075
		t.outline_size = 0
		t.modulate = l.bande2
		t.double_sided = false
		t.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		t.position = Vector3(s * 0.43, 0.22, 2.0)
		t.rotation_degrees = Vector3(0, -90.0 * s, 0)
		_ajouter(t)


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
		t[0].position = t[1] + Vector3(0, 0.75 * (1.0 - train), 0)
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


## Fuselage : anneaux elliptiques (fond aplati) reliés en facettes ; couleur par facette (bande, vitres, ventre).
func _fuselage(l: Dictionary, sections: Array, vitres := Vector2(-1.5, 0.9)) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	var anneaux := []
	for s in sections:
		var a := []
		for k in n:
			var t := TAU * k / n
			var y := cos(t)
			y = y if y > 0.0 else y * 0.8  # fond plus plat
			a.append(Vector3(sin(t) * s[1] / 2, s[3] + y * s[2] / 2, s[0]))
		anneaux.append(a)
	for i in anneaux.size() - 1:
		for k in n:
			var p := [anneaux[i][k], anneaux[i][(k + 1) % n], anneaux[i + 1][(k + 1) % n], anneaux[i + 1][k]]
			var c: Vector3 = (p[0] + p[1] + p[2] + p[3]) / 4.0
			var s0: Array = sections[i]
			var h: float = (c.y - float(s0[3])) / float(s0[2])  # hauteur relative dans la section (-0.5..0.5)
			var couleur: Color = l.base
			if c.z > vitres.x and c.z < vitres.y and h > 0.2:
				couleur = VITRE  # pare-brise et vitres latérales
			elif h > -0.12 and h < 0.02 and c.z > -2.3:
				couleur = l.bande
			elif h < -0.16 and h > -0.24 and c.z > -2.3:
				couleur = l.bande2
			for q in [p[0], p[2], p[1], p[0], p[3], p[2]]:
				st.set_color(couleur)
				st.add_vertex(q)
	var bout: Array = anneaux[anneaux.size() - 1]
	var fin := Vector3(0, sections[sections.size() - 1][3], float(sections[sections.size() - 1][0]) + 0.1)
	for k in n:
		for q in [bout[k], fin, bout[(k + 1) % n]]:
			st.set_color(l.base)
			st.add_vertex(q)
	return _maille(st)


## Panneau d'aile ou de plan : trapèze épais entre x0 et x1 (y0/y1), bord d'attaque za, bord de fuite zf.
func _panneau(st: SurfaceTool, x0: float, x1: float, y0: float, y1: float, za0: float, zf0: float, za1: float, zf1: float, c: Color, ep := 0.15) -> void:
	var dessus := [Vector3(x0, y0 + ep / 2, za0), Vector3(x1, y1 + ep / 2, za1), Vector3(x1, y1 + ep / 4, zf1), Vector3(x0, y0 + ep / 4, zf0)]
	var dessous := [Vector3(x0, y0 - ep / 2, za0), Vector3(x1, y1 - ep / 2, za1), Vector3(x1, y1 - ep / 4, zf1), Vector3(x0, y0 - ep / 4, zf0)]
	var faces := [[dessus[0], dessus[1], dessus[2], dessus[3]], [dessous[3], dessous[2], dessous[1], dessous[0]],
		[dessous[0], dessous[1], dessus[1], dessus[0]], [dessus[3], dessus[2], dessous[2], dessous[3]],
		[dessous[1], dessous[2], dessus[2], dessus[1]], [dessus[0], dessus[3], dessous[3], dessous[0]]]
	for f in faces:
		for q in [f[0], f[1], f[2], f[0], f[2], f[3]]:
			st.set_color(c)
			st.add_vertex(q)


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
	var faces := [[p[0] + e, p[1] + e, p[2] + e, p[3] + e], [p[3] - e, p[2] - e, p[1] - e, p[0] - e],
		[p[0] - e, p[0] + e, p[3] + e, p[3] - e], [p[1] + e, p[1] - e, p[2] - e, p[2] + e], [p[3] + e, p[2] + e, p[2] - e, p[3] - e]]
	for f in faces:
		for q in [f[0], f[1], f[2], f[0], f[2], f[3]]:
			st.set_color(c)
			st.add_vertex(q)


func _barre(a: Vector3, b: Vector3, r: float, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(r, r, a.distance_to(b))
	mi.mesh = box
	mi.material_override = _couleur(c)
	mi.position = (a + b) / 2
	mi.basis = Basis.looking_at(b - a, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.FORWARD)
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
	cyl.top_radius = 0.24
	cyl.bottom_radius = 0.24
	cyl.height = 0.14
	cyl.radial_segments = 10
	roue.mesh = cyl
	roue.position = Vector3(0, -0.08, 0)
	roue.rotation_degrees.z = 90
	roue.material_override = _couleur(SOMBRE)
	n.add_child(roue)
	return n


## Cessna 310 : bimoteur à aile basse, nacelles, réservoirs de bout d'aile, train rentrant.
const SECTIONS_310 := [[-4.3, 0.16, 0.16, -0.05], [-4.0, 0.62, 0.55, -0.05], [-3.0, 0.98, 0.9, 0.0], [-1.8, 1.25, 1.3, 0.1],
	[-0.8, 1.3, 1.45, 0.2], [1.0, 1.25, 1.35, 0.2], [2.4, 0.85, 0.95, 0.3], [3.8, 0.45, 0.6, 0.45], [5.2, 0.15, 0.3, 0.6]]


func _c310(l: Dictionary) -> void:
	_ajouter(_fuselage(l, SECTIONS_310, Vector2(-2.1, 1.2)))
	var aile := SurfaceTool.new()
	aile.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		_panneau(aile, 0.0, s * 3.5, -0.38, -0.2, -1.0, 0.75, -0.85, 0.55, l.base, 0.22)
		_panneau(aile, s * 3.5, s * 5.4, -0.2, -0.08, -0.85, 0.45, -0.65, 0.3, l.base, 0.16)
	_ajouter(_maille(aile))
	_volet_g = _gouverne(Vector3(-2.2, -0.3, 0.75), 2.6, 0.4, l.base)
	_volet_d = _gouverne(Vector3(2.2, -0.3, 0.75), 2.6, 0.4, l.base)
	_aileron_g = _gouverne(Vector3(-4.45, -0.14, 0.4), 1.8, 0.35, l.base)
	_aileron_d = _gouverne(Vector3(4.45, -0.14, 0.4), 1.8, 0.35, l.base)
	for s in [-1.0, 1.0]:
		_ajouter(_ovoide(Vector3(s * 5.62, -0.1, -0.9), Vector3(0.42, 0.42, 2.5), l.bande))  # réservoir de bout d'aile
		_ajouter(_ovoide(Vector3(s * 1.95, -0.2, -0.9), Vector3(0.8, 0.85, 3.6), l.base))  # nacelle moteur
		_helice_en(Vector3(s * 1.95, -0.18, -2.75), l, 0.95)
	var plan := SurfaceTool.new()
	plan.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in [-1.0, 1.0]:
		_panneau(plan, 0.0, s * 2.3, 0.6, 0.65, 4.2, 4.95, 4.55, 4.95, l.base, 0.08)
	_ajouter(_maille(plan))
	_profondeur = _gouverne(Vector3(0, 0.62, 4.95), 4.4, 0.4, l.bande, 0.06)
	var derive := SurfaceTool.new()
	derive.begin(Mesh.PRIMITIVE_TRIANGLES)
	_derive(derive, [Vector3(0, 0.5, 3.6), Vector3(0, 0.5, 5.1), Vector3(0, 2.35, 5.25), Vector3(0, 2.35, 4.75)], l.base)
	_ajouter(_maille(derive))
	_direction = Node3D.new()
	_direction.position = Vector3(0, 0.5, 5.1)
	var gouv := SurfaceTool.new()
	gouv.begin(Mesh.PRIMITIVE_TRIANGLES)
	_derive(gouv, [Vector3(0, 0, 0), Vector3(0, 0, 0.45), Vector3(0, 1.85, 0.45), Vector3(0, 1.85, 0.15)], l.bande)
	_direction.add_child(_maille(gouv))
	_ajouter(_direction)
	for p in [Vector3(0, -0.55, -3.0), Vector3(-1.95, -0.7, 0.3), Vector3(1.95, -0.7, 0.3)]:
		var jambe := Node3D.new()
		jambe.position = p
		jambe.add_child(_barre(Vector3(0, 0.25, 0), Vector3(0, -0.5, 0), 0.08, METAL))
		var roue := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.28
		cyl.bottom_radius = 0.28
		cyl.height = 0.16
		cyl.radial_segments = 10
		roue.mesh = cyl
		roue.position = Vector3(0, -0.6, 0)
		roue.rotation_degrees.z = 90
		roue.material_override = _couleur(SOMBRE)
		jambe.add_child(roue)
		_ajouter(jambe)
		_trains.append([jambe, p])
	for s in [-1.0, 1.0]:
		var t := Label3D.new()
		t.text = l.immat
		t.font = Instruments.police_fixe()
		t.font_size = 48
		t.pixel_size = 0.0085
		t.modulate = l.bande2
		t.double_sided = false
		t.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		t.position = Vector3(s * 0.5, 0.35, 2.4)
		t.rotation_degrees = Vector3(0, -90.0 * s, 0)
		_ajouter(t)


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


func _helice_en(p: Vector3, l: Dictionary, rayon: float) -> void:
	var h := Node3D.new()
	h.position = p
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.17
	cone.height = 0.32
	cone.radial_segments = 8
	var mc := MeshInstance3D.new()
	mc.mesh = cone
	mc.rotation_degrees.x = -90
	mc.material_override = _couleur(l.bande)
	h.add_child(mc)
	var pales := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(rayon * 2.0, 0.13, 0.04)
	pales.mesh = b
	pales.material_override = _couleur(SOMBRE)
	h.add_child(pales)
	var disque := MeshInstance3D.new()
	var d := CylinderMesh.new()
	d.top_radius = rayon
	d.bottom_radius = rayon
	d.height = 0.01
	d.radial_segments = 20
	disque.mesh = d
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
