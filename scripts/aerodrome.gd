class_name Aerodrome
extends Node3D
## Abords d'un aérodrome : voies de circulation et aires de stationnement (OpenStreetMap, donnees/aerodromes_osm.json),
## balisage bleu des voies, avions garés, manche à air orientée selon le vent (Aerodrome.vent, mis à jour par main).

const CHEMIN_OSM := "res://donnees/aerodromes_osm.json"
const COULEURS := [Color("f2f2ee"), Color("d43c2c"), Color("2c4c9c"), Color("e8c030"), Color("3c7c4c"), Color("e0e0e0")]

static var vent := {"dir": 0.0, "kt": 0.0}
static var _osm := {}
static var _mat: StandardMaterial3D

var _pivot: Node3D  # manche à air


static func _donnees() -> Dictionary:
	if _osm.is_empty():
		var t := FileAccess.get_file_as_string(CHEMIN_OSM)
		_osm = JSON.parse_string(t) if t != "" else {"": {}}
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 1.0
	return _osm


func construire(terrain: Carte, ad: Dictionary) -> void:
	var osm: Dictionary = Aerodrome._donnees().get(ad.oaci, {"voies": [], "aires": []})
	var ici := Geo.vers_jeu(ad.lat, ad.lon, terrain.centre_x, terrain.centre_y)
	var jeu := func(q: Array) -> Vector2: return Geo.vers_jeu(q[0], q[1], terrain.centre_x, terrain.centre_y)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var feux := []
	for v in osm.voies:
		var pts: Array = v.p.map(jeu)
		if pts[0].distance_to(ici) > 4000.0:
			continue
		_ruban(st, terrain, pts, float(v.l), 0.42, Color(0.3, 0.3, 0.32))  # au-dessus de la bande tondue de la piste
		_ruban(st, terrain, pts, 1.0, 0.46, Color(0.85, 0.7, 0.2))  # axe jaune
		_arrets(st, terrain, pts, ad, float(v.l))
		var reste := 0.0
		for k in pts.size() - 1:
			var a: Vector2 = pts[k]
			var b: Vector2 = pts[k + 1]
			var d := a.distance_to(b)
			var t := reste
			while t < d:
				var c := a.lerp(b, t / d)
				var n := (b - a).normalized().orthogonal() * (float(v.l) / 2 + 1.0)
				feux.append([c + n, Color(0.25, 0.45, 1.0)])
				feux.append([c - n, Color(0.25, 0.45, 1.0)])
				t += 45.0
			reste = t - d
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(ad.oaci)
	var places := []
	for aire in osm.aires:
		var poly := PackedVector2Array(aire.map(jeu))
		if poly[0].distance_to(ici) > 4000.0:
			continue
		var tri := Geometry2D.triangulate_polygon(poly)
		for i in tri:
			var q := poly[i]
			st.set_color(Color(0.36, 0.36, 0.38))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(q.x, terrain.hauteur_lisse(Vector3(q.x, 0, q.y)) + 0.38, q.y))
		var r := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			r = r.expand(q)
		var x := r.position.x + 12.0
		while x < r.end.x:
			var y := r.position.y + 12.0
			while y < r.end.y:
				if Geometry2D.is_point_in_polygon(Vector2(x, y), poly) and rng.randf() < 0.35:
					places.append(Vector2(x, y))
				y += 24.0
			x += 24.0
	if not feux.is_empty() or not places.is_empty() or osm.aires.size() > 0:
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	if not feux.is_empty():
		add_child(Piste.feux(terrain, feux, 0.4))
	var gros := 3 if ad.oaci == "LFRB" else 0
	for k in mini(places.size(), 14):
		var p: Vector2 = places[k]
		var avion := _avion_gare(k < gros, COULEURS[rng.randi() % COULEURS.size()])
		avion.position = Vector3(p.x, terrain.hauteur_lisse(Vector3(p.x, 0, p.y)), p.y)
		avion.rotation.y = rng.randf() * TAU if k >= gros else 0.0
		add_child(avion)
	_manche_a_air(terrain, ad)


func _process(_delta: float) -> void:
	if _pivot == null:
		return
	var d := deg_to_rad(float(vent.dir))
	var gonfle := clampf(float(vent.kt) / 15.0, 0.0, 1.0)
	_pivot.basis = Basis(Vector3.UP, -d) * Basis(Vector3.RIGHT, deg_to_rad(lerpf(80.0, 5.0, gonfle)))


## Marque d'arrêt (double trait jaune en travers) là où la voie entre dans la bande de la piste.
func _arrets(st: SurfaceTool, terrain: Carte, pts: Array, ad: Dictionary, l: float) -> void:
	for p in ad.pistes:
		var a := Geo.vers_jeu(p.a[0], p.a[1], terrain.centre_x, terrain.centre_y)
		var b := Geo.vers_jeu(p.b[0], p.b[1], terrain.centre_x, terrain.centre_y)
		var limite := float(p.largeur_m) / 2 + (45.0 if float(p.longueur_m) >= 1200.0 else 25.0)
		var dist := func(q: Vector2) -> float: return q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b))
		for k in pts.size() - 1:
			var d0: float = dist.call(pts[k])
			var d1: float = dist.call(pts[k + 1])
			if (d0 - limite) * (d1 - limite) >= 0.0:
				continue
			var u: Vector2 = (pts[k + 1] - pts[k]).normalized()
			var c: Vector2 = pts[k].lerp(pts[k + 1], (d0 - limite) / (d0 - d1))
			var dehors := -u if d1 < d0 else u
			for e in [0.0, 1.6]:
				var m: Vector2 = c + dehors * e
				_ruban(st, terrain, [m - u.orthogonal() * l / 2, m + u.orthogonal() * l / 2], 0.6, 0.47, Color(0.85, 0.7, 0.2))


## Bande au sol le long d'une polyligne (voie de circulation, axe jaune).
func _ruban(st: SurfaceTool, terrain: Carte, pts: Array, largeur: float, h: float, couleur: Color) -> void:
	for k in pts.size() - 1:
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[k + 1]
		var n := (b - a).normalized().orthogonal() * largeur / 2
		var q := [a - n, a + n, b + n, b - n]
		var s := []
		for c: Vector2 in q:
			s.append(Vector3(c.x, terrain.hauteur_lisse(Vector3(c.x, 0, c.y)) + h, c.y))
		for i in [0, 2, 1, 0, 3, 2]:
			st.set_color(couleur)
			st.set_normal(Vector3.UP)
			st.add_vertex(s[i])


## Avion garé en volumes simples : monomoteur (aile haute) ou avion de ligne.
func _avion_gare(ligne: bool, couleur: Color) -> Node3D:
	var n := Node3D.new()
	var e := 3.2 if ligne else 1.0  # échelle
	var parties := [[Vector3(1.2, 1.2, 8.0) * e, Vector3(0, 1.2 * e, 0), Color.WHITE if ligne else couleur],
		[Vector3(11.0 * e, 0.15 * e, 1.5 * e), Vector3(0, (0.9 if ligne else 1.9) * e, -0.3 * e), Color.WHITE],
		[Vector3(3.4, 0.12, 1.0) * e, Vector3(0, 1.5 * e, 3.6 * e), Color.WHITE],
		[Vector3(0.12, 1.6, 1.2) * e, Vector3(0, 2.1 * e, 3.7 * e), couleur]]
	for p in parties:
		var b := BoxMesh.new()
		b.size = p[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = p[2]
		m.roughness = 1.0
		b.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = b
		mi.position = p[1]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(mi)
	return n


## Manche à air près du seuil « a » de la piste principale, à gauche, 120 m après le seuil.
func _manche_a_air(terrain: Carte, ad: Dictionary) -> void:
	if ad.pistes.is_empty():
		return
	var p: Dictionary = ad.pistes[0]
	var a := Geo.vers_jeu(p.a[0], p.a[1], terrain.centre_x, terrain.centre_y)
	var b := Geo.vers_jeu(p.b[0], p.b[1], terrain.centre_x, terrain.centre_y)
	var axe := (b - a).normalized()
	var c := a + axe * 120.0 + Vector2(axe.y, -axe.x) * (float(p.largeur_m) / 2 + 45.0)
	var sol := terrain.hauteur_lisse(Vector3(c.x, 0, c.y))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.85, 0.82)
	var mat_c := StandardMaterial3D.new()
	mat_c.albedo_color = Color(1.0, 0.45, 0.1)
	var poteau := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.08
	cyl.bottom_radius = 0.1
	cyl.height = 6.0
	cyl.material = mat
	poteau.mesh = cyl
	poteau.position = Vector3(c.x, sol + 3.0, c.y)
	add_child(poteau)
	_pivot = Node3D.new()
	_pivot.position = Vector3(c.x, sol + 5.8, c.y)
	add_child(_pivot)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.18  # bout étroit, sous le vent
	cone.bottom_radius = 0.45
	cone.height = 3.6
	cone.material = mat_c
	var manche := MeshInstance3D.new()
	manche.mesh = cone
	manche.rotation.x = PI / 2  # axe du cône le long de +Z (vers où souffle le vent)
	manche.position = Vector3(0, 0, 1.8)
	_pivot.add_child(manche)
