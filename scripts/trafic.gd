class_name Trafic
extends Node3D
## Voitures et trains d'un bloc, le long des tracés de reseau.json (préparés hors du jeu).
## Les voitures roulent sur des morceaux de route de 2 km au plus, animés seulement près de la caméra ;
## les trains font des allers-retours sur les voies principales. La nuit : phares, feux, fenêtres (points lumineux).

const LUMIERE := preload("res://shaders/lumiere.gdshader")
const COULEURS := [Color("ecebe6"), Color("bfc3c7"), Color("74787c"), Color("2a2c30"), Color("2e4270"),
		Color("8e2626"), Color("3e5c3c"), Color("d9d1b9"), Color("4a5a6c")]
const AVANT := Color(1.0, 0.95, 0.8)
const ARRIERE := Color(0.95, 0.12, 0.06)
const FENETRE := Color(0.95, 0.8, 0.45)
const PAS_WAGON := 27.0

static var _voiture: ArrayMesh
static var _wagon: ArrayMesh
static var _feu: QuadMesh
static var _mat_feu: ShaderMaterial

var _r := {}
var _groupes := []  # voitures par morceau de route
var _trains := []  # {p, cum, long, s, sens, v}
var _mm_wagons: MultiMeshInstance3D
var _mm_feux_trains: MultiMeshInstance3D
var _tampon_wagons := PackedFloat32Array()  # tampons tenus ici : le buffer d'un MultiMesh peut être vide (rendu sans écran)
var _tampon_feux_trains := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()


## Modèles partagés, construits sur le fil principal (comme Decor.prechauffer).
static func prechauffer() -> void:
	if _voiture:
		return
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	_voiture = _assembler([[Vector3(4.2, 0.8, 1.8), Vector3(0, 0.6, 0), Color.WHITE],
			[Vector3(2.2, 0.55, 1.62), Vector3(-0.25, 1.27, 0), Color(0.55, 0.6, 0.66)],
			[Vector3(3.6, 0.3, 1.7), Vector3(0, 0.2, 0), Color(0.12, 0.12, 0.13)]], mat)
	_wagon = _assembler([[Vector3(26.0, 2.3, 2.9), Vector3(0, 1.75, 0), Color(0.84, 0.85, 0.87)],
			[Vector3(25.4, 0.85, 2.96), Vector3(0, 2.3, 0), Color(0.16, 0.2, 0.28)],
			[Vector3(25.6, 0.35, 2.5), Vector3(0, 3.05, 0), Color(0.5, 0.52, 0.55)],
			[Vector3(23.0, 0.6, 2.3), Vector3(0, 0.3, 0), Color(0.14, 0.14, 0.15)]], mat)
	_feu = QuadMesh.new()
	_feu.size = Vector2(1, 1)
	_mat_feu = ShaderMaterial.new()
	_mat_feu.shader = LUMIERE
	_mat_feu.set_shader_parameter("taille_px", 0.9)


var _image_n := 0

func construire(dossier: String, tuile_m: float, tuiles: int, taille: float, reglages: Dictionary) -> void:
	var texte := FileAccess.get_file_as_string(dossier + "/reseau.json")
	if texte == "" or reglages.is_empty():
		return
	_r = reglages
	var res: Dictionary = JSON.parse_string(texte)
	_rng.seed = hash(dossier)
	var ville := _ville(dossier, tuile_m, tuiles, taille)
	for r: Dictionary in res.get("routes", []):
		_groupe(r, ville)
	for l: Array in res.get("rails", []):
		_ligne_train(l)
	if not _trains.is_empty():
		var n := _trains.size() * int(_r.wagons)
		_mm_wagons = _multimesh(_wagon, n, null, false)
		_mm_feux_trains = _multimesh(_feu, n * 3 + _trains.size(), _mat_feu, true)
		_tampon_wagons.resize(n * 12)
		var couleurs := []
		for k in n * 3:
			couleurs.append(FENETRE)
		for k in _trains.size():
			couleurs.append(AVANT)
		_tampon_feux_trains = _tampon_couleurs(couleurs)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or _r.is_empty():
		return
	var c := to_local(cam.global_position)
	var nuit := Ambiance.nuit_globale > 0.02
	var portee := float(_r.portee_voitures)
	_image_n += 1
	for i in _groupes.size():
		var g: Dictionary = _groupes[i]
		var d: float = c.distance_to(g.centre) - g.rayon
		var proche: bool = d < portee
		g.mm.visible = proche
		g.feux.visible = proche and nuit
		if not proche:
			continue
		g.retard = g.get("retard", 0.0) + delta
		if d < 1500.0 or (_image_n + i) % 3 == 0:  # loin : une image sur trois (même distance parcourue)
			_animer(g, g.retard, nuit)
			g.retard = 0.0
	if _mm_wagons:
		_animer_trains(delta, c, nuit)


## Cellules de 80 m qui ont un lampadaire : là, les voitures sont plus serrées.
func _ville(dossier: String, tuile_m: float, tuiles: int, taille: float) -> Dictionary:
	var cellules := {}
	for j in tuiles:
		for i in tuiles:
			var chemin := "%s/lumieres/l_%d_%d.bin" % [dossier, i, j]
			if not FileAccess.file_exists(chemin):
				continue
			var p := FileAccess.get_file_as_bytes(chemin).to_float32_array()
			var ox := (i + 0.5) * tuile_m - taille / 2
			var oz := (j + 0.5) * tuile_m - taille / 2
			for k in p.size() / 3:
				cellules[Vector2i(floori((p[k * 3] + ox) / 80.0), floori((p[k * 3 + 2] + oz) / 80.0))] = true
	return cellules


func _ligne(p: Array) -> Array:
	var pts := PackedVector3Array()
	var cum := PackedFloat32Array()
	for k in p.size() / 3:
		var q := Vector3(p[k * 3], p[k * 3 + 1], p[k * 3 + 2])
		cum.append(0.0 if pts.is_empty() else cum[cum.size() - 1] + Vector2(q.x - pts[pts.size() - 1].x, q.z - pts[pts.size() - 1].z).length())
		pts.append(q)
	return [pts, cum]


## Position et direction horizontale (unitaire) à la distance x le long de la ligne.
static func _sur(pts: PackedVector3Array, cum: PackedFloat32Array, x: float) -> Array:
	var i := clampi(cum.bsearch(x) - 1, 0, cum.size() - 2)
	var a := pts[i]
	var b := pts[i + 1]
	var t := clampf((x - cum[i]) / maxf(cum[i + 1] - cum[i], 0.001), 0.0, 1.0)
	return [a.lerp(b, t), Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()]


func _groupe(r: Dictionary, ville: Dictionary) -> void:
	var l := _ligne(r.p)
	var pts: PackedVector3Array = l[0]
	var cum: PackedFloat32Array = l[1]
	if pts.size() < 2 or cum[cum.size() - 1] < 20.0:
		return
	var long := cum[cum.size() - 1]
	var imp := clampi(int(r.i), 1, 3) - 1
	var pas := float(_r.espacement_m[imp])
	var vitesse := float(_r.vitesse_ms[imp])
	var deux := int(r.s) == 0
	var s := PackedFloat32Array()
	var v := PackedFloat32Array()
	var sens := PackedFloat32Array()
	for d in ([1.0, -1.0] if deux else [1.0]):
		var x := _rng.randf() * pas
		while x < long:
			s.append(x)
			v.append(vitesse * _rng.randf_range(0.85, 1.15) * d)
			sens.append(d)
			var q: Vector3 = _sur(pts, cum, x)[0]
			var urbain := ville.has(Vector2i(floori(q.x / 80.0), floori(q.z / 80.0)))
			x += pas * (float(_r.facteur_ville) if urbain else 1.0) * _rng.randf_range(0.6, 1.4)
	if s.is_empty():
		return
	var n := s.size()
	var mm := _multimesh(_voiture, n, null, true)
	var feux := _multimesh(_feu, n * 2, _mat_feu, true)
	var cv := []
	var cf := []
	for k in n:
		cv.append(COULEURS[_rng.randi() % COULEURS.size()])
		cf.append_array([AVANT, ARRIERE])
	var mini := pts[0]
	var maxi := pts[0]
	for q in pts:
		mini = mini.min(q)
		maxi = maxi.max(q)
	_groupes.append({"p": pts, "cum": cum, "long": long, "s": s, "v": v, "deux": deux,
			"centre": (mini + maxi) / 2, "rayon": (maxi - mini).length() / 2,
			"mm": mm, "feux": feux, "tampon": _tampon_couleurs(cv), "tampon_feux": _tampon_couleurs(cf)})


func _animer(g: Dictionary, delta: float, nuit: bool) -> void:
	var pts: PackedVector3Array = g.p
	var cum: PackedFloat32Array = g.cum
	var long: float = g.long
	var s: PackedFloat32Array = g.s
	var v: PackedFloat32Array = g.v
	var tampon: PackedFloat32Array = g.tampon
	var tf: PackedFloat32Array = g.tampon_feux
	var deux: bool = g.deux
	for k in s.size():
		var x := fposmod(s[k] + v[k] * delta, long)
		s[k] = x
		var e := _sur(pts, cum, x)
		var pos: Vector3 = e[0]
		var f: Vector3 = e[1] * signf(v[k])
		var droite := Vector3(-f.z, 0.0, f.x)
		if deux:
			pos += droite * 1.8  # on roule à droite
		pos.y += 0.1
		var o := k * 16
		tampon[o] = f.x
		tampon[o + 1] = 0.0
		tampon[o + 2] = droite.x
		tampon[o + 3] = pos.x
		tampon[o + 4] = 0.0
		tampon[o + 5] = 1.0
		tampon[o + 6] = 0.0
		tampon[o + 7] = pos.y
		tampon[o + 8] = f.z
		tampon[o + 9] = 0.0
		tampon[o + 10] = droite.z
		tampon[o + 11] = pos.z
		if nuit:
			_point(tf, k * 2, pos + f * 2.2 + Vector3(0, 0.7, 0))
			_point(tf, k * 2 + 1, pos - f * 2.2 + Vector3(0, 0.8, 0))
	g.s = s
	g.tampon = tampon
	g.mm.multimesh.buffer = tampon
	if nuit:
		g.tampon_feux = tf
		g.feux.multimesh.buffer = tf


func _ligne_train(p: Array) -> void:
	var l := _ligne(p)
	var cum: PackedFloat32Array = l[1]
	if cum.size() < 2:
		return
	var long := cum[cum.size() - 1]
	if long < 600.0:
		return
	for k in maxi(1, int(long / float(_r.train_tous_m))):
		_trains.append({"p": l[0], "cum": cum, "long": long, "s": _rng.randf_range(150.0, long - 150.0),
				"v": float(_r.vitesse_train_ms) * (1.0 if _rng.randf() < 0.5 else -1.0)})


func _animer_trains(delta: float, c: Vector3, nuit: bool) -> void:
	var wagons := int(_r.wagons)
	var tampon := _tampon_wagons
	var tf := _tampon_feux_trains
	var visible := false
	var bout := PAS_WAGON * wagons * 0.5 + 20.0
	for t in _trains.size():
		var tr: Dictionary = _trains[t]
		var pts: PackedVector3Array = tr.p
		var cum: PackedFloat32Array = tr.cum
		var long: float = tr.long
		tr.s += tr.v * delta
		if tr.s > long - bout:
			tr.v = -absf(tr.v)
		elif tr.s < bout:
			tr.v = absf(tr.v)
		var sens := signf(tr.v)
		for w in wagons:
			var x: float = tr.s - sens * (w - (wagons - 1) * 0.5) * PAS_WAGON
			var e := _sur(pts, cum, x)
			var pos: Vector3 = e[0]
			var f: Vector3 = e[1]
			if w == 0:
				visible = visible or pos.distance_to(c) < float(_r.portee_trains)
			var o := (t * wagons + w) * 12
			var droite := Vector3(-f.z, 0.0, f.x)
			tampon[o] = f.x
			tampon[o + 1] = 0.0
			tampon[o + 2] = droite.x
			tampon[o + 3] = pos.x
			tampon[o + 4] = 0.0
			tampon[o + 5] = 1.0
			tampon[o + 6] = 0.0
			tampon[o + 7] = pos.y + 0.2
			tampon[o + 8] = f.z
			tampon[o + 9] = 0.0
			tampon[o + 10] = droite.z
			tampon[o + 11] = pos.z
			if nuit:
				for m in 3:
					_point(tf, (t * wagons + w) * 3 + m, pos + f * ((m - 1) * 8.0) + Vector3(0, 2.4, 0))
				if w == 0:
					_point(tf, _trains.size() * wagons * 3 + t, pos + f * sens * 13.2 + Vector3(0, 1.3, 0))
	_mm_wagons.visible = visible
	_mm_feux_trains.visible = visible and nuit
	if visible:
		_mm_wagons.multimesh.buffer = tampon
		if nuit:
			_mm_feux_trains.multimesh.buffer = tf


## Tampon MultiMesh (16 floats par instance : transformation puis couleur), transformations à zéro.
static func _tampon_couleurs(couleurs: Array) -> PackedFloat32Array:
	var t := PackedFloat32Array()
	t.resize(couleurs.size() * 16)
	for k in couleurs.size():
		var c: Color = couleurs[k]
		t[k * 16 + 12] = c.r
		t[k * 16 + 13] = c.g
		t[k * 16 + 14] = c.b
		t[k * 16 + 15] = c.a
	return t


## Place le point lumineux k (tampon avec couleurs : 16 floats par instance, base identité).
static func _point(tf: PackedFloat32Array, k: int, p: Vector3) -> void:
	var o := k * 16
	tf[o] = 1.0
	tf[o + 3] = p.x
	tf[o + 5] = 1.0
	tf[o + 7] = p.y
	tf[o + 10] = 1.0
	tf[o + 11] = p.z


func _multimesh(modele: Mesh, n: int, mat: Material, couleurs: bool) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = couleurs
	mm.mesh = modele
	mm.instance_count = n
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visible = false
	add_child(mmi)
	return mmi


static func _assembler(parties: Array, mat: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parties:
		var boite := BoxMesh.new()
		boite.size = p[0]
		var a := boite.get_mesh_arrays()
		var sommets: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normales: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i: int in a[Mesh.ARRAY_INDEX]:
			st.set_color(p[2])
			st.set_normal(normales[i])
			st.add_vertex(sommets[i] + p[1])
	st.set_material(mat)
	return st.commit()
