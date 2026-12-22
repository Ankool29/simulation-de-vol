class_name Mer
extends Node3D
## Phares (feux à éclats, pinceau tournant la nuit) et bateaux (ferries sur leurs lignes, voiliers et pêche près des côtes).
## Données : donnees/mer.json ; zones d'eau lues sur l'image de l'aperçu (CarteNav).

const LUMIERE := preload("res://shaders/lumiere.gdshader")
const BLANC := Color(1.0, 0.97, 0.85)
const ROUGE := Color(1.0, 0.2, 0.15)

var _phares := []  # {pos, n, p, c, pinceau (Node3D ou null)}
var _feux_phares: MultiMeshInstance3D
var _bateaux := []  # {pos Vector2, cap, v, ligne, s, sens, mm, k}
var _mm := {}  # type -> MultiMeshInstance3D
var _sillages: MultiMeshInstance3D
var _feux_bateaux: MultiMeshInstance3D
var _image: Image
var _coin := Vector2.ZERO
var _taille := Vector2.ONE
var _rng := RandomNumberGenerator.new()


var _image_n := 0

func construire(carte: Carte, nav: CarteNav) -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/mer.json"))
	_image = nav._image
	_coin = nav._coin
	_taille = nav._taille
	_rng.seed = 29
	var jeu := func(q: Array) -> Vector2: return Geo.vers_jeu(q[0], q[1], carte.centre_x, carte.centre_y)
	# phares
	var tour := _assembler([[Vector3(5, 1, 5), Vector3(0, 0.5, 0), Color.WHITE]])
	var tours := []
	for ph in d.phares:
		var p: Vector2 = jeu.call([ph.lat, ph.lon])
		var sol := maxf(carte.hauteur_lisse(Vector3(p.x, 0, p.y)), 0.0)
		var h := float(ph.h)
		var pos := Vector3(p.x, h if sol < 2.0 else sol + 30.0, p.y)
		if sol < 2.0:  # en mer : la tour n'est pas dans les données du sol
			tours.append(Transform3D(Basis().scaled(Vector3(1, h, 1)), Vector3(p.x, 0, p.y)))
		var pinceau: Node3D = _pinceau(pos, BLANC if ph.c == "blanc" else ROUGE) if ph.pinceau else null
		_phares.append({"pos": pos, "n": int(ph.n), "p": float(ph.p), "c": BLANC if ph.c == "blanc" else ROUGE, "pinceau": pinceau})
	_multi(tour, tours, null)
	var points := []
	for ph in _phares:
		points.append(Transform3D(Basis(), ph.pos))
	_feux_phares = _multi(QuadMesh.new(), points, _materiau_feu(3.0), true)
	# bateaux
	var types := {
		"ferry": _assembler([[Vector3(48, 4, 11), Vector3(0, 1.5, 0), Color(0.92, 0.92, 0.9)], [Vector3(48.2, 0.8, 11.1), Vector3(0, 0.2, 0), Color(0.7, 0.15, 0.12)],
				[Vector3(22, 5, 9), Vector3(-4, 5.5, 0), Color(0.95, 0.95, 0.93)], [Vector3(3, 3, 3), Vector3(-8, 9, 0), Color(0.2, 0.3, 0.6)]]),
		"peche": _assembler([[Vector3(14, 2.4, 5), Vector3(0, 0.8, 0), Color(0.2, 0.32, 0.6)], [Vector3(4, 3, 4), Vector3(-2, 3, 0), Color(0.9, 0.9, 0.88)],
				[Vector3(0.3, 7, 0.3), Vector3(3, 4.5, 0), Color(0.3, 0.3, 0.3)]]),
		"voilier": _assembler([[Vector3(10, 1.2, 3.2), Vector3(0, 0.4, 0), Color(0.95, 0.95, 0.95)], [Vector3(0.2, 13, 0.2), Vector3(0.5, 7.5, 0), Color(0.7, 0.7, 0.7)],
				[Vector3(4.2, 10, 0.1), Vector3(-1.6, 6.5, 0), Color(0.98, 0.97, 0.92)]]),
	}
	for f in d.ferries:
		var pts: Array = f.points.map(jeu)
		var long := 0.0
		for k in pts.size() - 1:
			long += pts[k].distance_to(pts[k + 1])
		for i in int(f.nombre):
			_bateaux.append({"type": "ferry", "ligne": pts, "long": long, "s": _rng.randf() * long, "sens": 1.0 if i % 2 == 0 else -1.0, "v": 8.0, "pos": pts[0], "cap": 0.0})
	var essais := 0
	var compte := {"peche": 0, "voilier": 0}
	while (compte.peche < 35 or compte.voilier < 30) and essais < 6000:
		essais += 1
		var p := _coin + Vector2(_rng.randf(), _rng.randf()) * _taille
		if not _eau(p) or not _pres_cote(p, 2500.0):
			continue
		var t := "peche" if compte.peche < 35 and _rng.randf() < 0.5 else "voilier"
		if compte[t] >= (35 if t == "peche" else 30):
			continue
		compte[t] += 1
		_bateaux.append({"type": t, "pos": p, "cap": _rng.randf() * TAU, "v": 4.0 if t == "peche" else 3.0})
	for t in types:
		var n := _bateaux.filter(func(b): return b.type == t).size()
		_mm[t] = _multi(types[t], [], null)
		_mm[t].multimesh.instance_count = n
	var k := {"ferry": 0, "peche": 0, "voilier": 0}
	for b in _bateaux:
		b.k = k[b.type]
		k[b.type] += 1
	var sillage := QuadMesh.new()
	sillage.size = Vector2(1, 1)
	sillage.orientation = PlaneMesh.FACE_Y
	var mat_s := StandardMaterial3D.new()
	mat_s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_s.albedo_color = Color(0.92, 0.95, 0.97, 0.45)
	_sillages = _multi(sillage, [], mat_s)
	_sillages.multimesh.instance_count = _bateaux.size()
	_feux_bateaux = _multi(QuadMesh.new(), [], _materiau_feu(0.9), true)
	_feux_bateaux.multimesh.instance_count = _bateaux.size()
	for i in _bateaux.size():
		_feux_bateaux.multimesh.set_instance_color(i, BLANC)


func _process(delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var nuit := Ambiance.nuit_globale
	_feux_phares.visible = nuit > 0.05
	for i in _phares.size():
		var ph: Dictionary = _phares[i]
		var phase := fmod(t + i * 1.7, ph.p)
		var allume: bool = phase < ph.n * 1.2 and fmod(phase, 1.2) < 0.45  # n éclats de 0,45 s espacés de 1,2 s
		_feux_phares.multimesh.set_instance_color(i, ph.c if allume else Color.BLACK)
		if ph.pinceau:
			ph.pinceau.visible = nuit > 0.05
			ph.pinceau.rotation.y = t * TAU / ph.p
	var cam := get_viewport().get_camera_3d()
	var c := Vector2(cam.global_position.x, cam.global_position.z) if cam else Vector2.ZERO
	_image_n += 1
	for i in _bateaux.size():
		var b: Dictionary = _bateaux[i]
		var loin: bool = b.pos.distance_to(c) > 8000.0
		if loin and (_image_n + i) % 6 != 0:  # loin : une image sur six (avec le temps cumulé)
			b.retard = b.get("retard", 0.0) + delta
			continue
		var dt: float = delta + b.get("retard", 0.0)
		b.retard = 0.0
		if b.type == "ferry":
			b.s += b.v * b.sens * dt
			if b.s > b.long or b.s < 0.0:
				b.sens = -b.sens
				b.s = clampf(b.s, 0.0, b.long)
			var e := _sur_ligne(b.ligne, b.s)
			b.pos = e[0]
			b.cap = atan2(e[1].x, e[1].y) + (PI if b.sens < 0 else 0.0)
		else:
			var dir := Vector2(sin(b.cap), cos(b.cap))
			var suivant: Vector2 = b.pos + dir * b.v * dt
			if _eau(b.pos + dir * 60.0):
				b.pos = suivant
			else:
				b.cap += PI * 0.6  # côte devant : demi-tour
			if _rng.randf() < dt * 0.02:
				b.cap += _rng.randf_range(-0.6, 0.6)
		var dir2 := Vector2(sin(b.cap), cos(b.cap))
		var base := Basis(Vector3.UP, b.cap - PI / 2)  # modèles orientés le long de +X
		var houle := sin(t * 1.3 + b.pos.x * 0.05) * 0.4
		_mm[b.type].multimesh.set_instance_transform(b.k, Transform3D(base * Basis(Vector3.FORWARD, houle * 0.05), Vector3(b.pos.x, houle * 0.3, b.pos.y)))
		var long := 60.0 if b.type == "ferry" else 18.0
		var arriere: Vector2 = b.pos - dir2 * (long / 2 + 4.0)
		_sillages.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, b.cap).scaled(Vector3(4.0 if b.type != "ferry" else 9.0, 1, long)), Vector3(arriere.x, 0.25, arriere.y)))
		_feux_bateaux.multimesh.set_instance_transform(i, Transform3D(Basis(), Vector3(b.pos.x, 12.0 if b.type == "ferry" else 8.0, b.pos.y)))
	_feux_bateaux.visible = nuit > 0.05


func _sur_ligne(pts: Array, s: float) -> Array:
	for k in pts.size() - 1:
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[k + 1]
		var d := a.distance_to(b)
		if s <= d or k == pts.size() - 2:
			return [a.lerp(b, clampf(s / d, 0.0, 1.0)), (b - a).normalized()]
		s -= d
	return [pts[0], Vector2.UP]


## Eau d'après l'image de l'aperçu (couleurs mer/eau de la palette).
func _eau(p: Vector2) -> bool:
	var q := Vector2i(((p - _coin) / _taille) * Vector2(_image.get_size()))
	if q.x < 0 or q.y < 0 or q.x >= _image.get_width() or q.y >= _image.get_height():
		return true
	var c := _image.get_pixel(q.x, q.y)
	return c.b > c.r * 1.6 and c.b > c.g * 1.2 and c.b < 0.5


func _pres_cote(p: Vector2, r: float) -> bool:
	for k in 8:
		if not _eau(p + Vector2.from_angle(k * TAU / 8) * r):
			return true
	return false


func _pinceau(pos: Vector3, c: Color) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = pos
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cote in [1.0, -1.0]:  # deux faisceaux opposés, qui s'estompent au loin
		var bout: float = 2000.0 * cote
		var proche := Color(c.r, c.g, c.b, 0.07)  # discret : un voile qui balaie, pas un rayon plein
		var loin := Color(c.r, c.g, c.b, 0.0)
		var pts := [[Vector3(0, 0, 0), proche], [Vector3(bout, -8.0, -35.0), loin], [Vector3(bout, -8.0, 35.0), loin],
				[Vector3(0, 0, 0), proche], [Vector3(bout, 12.0, 0), loin], [Vector3(bout, -25.0, 0), loin]]
		for q in pts:
			st.set_color(q[1])
			st.add_vertex(q[0])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	pivot.visible = false
	add_child(pivot)
	return pivot


func _materiau_feu(taille: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = LUMIERE
	m.set_shader_parameter("taille_px", taille)
	return m


func _multi(modele: Mesh, transfos: Array, mat: Material, couleurs := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = couleurs
	mm.mesh = modele
	mm.instance_count = transfos.size()
	for i in transfos.size():
		mm.set_instance_transform(i, transfos[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


func _assembler(parties: Array) -> ArrayMesh:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	return Trafic._assembler(parties, mat)
