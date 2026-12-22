class_name Nuages
extends Node3D
## Nuages d'après la météo : cumulus low-poly (MultiMesh) et couches continues pour BKN/OVC,
## dérive avec le vent (décalage dans le shader, enroulé sur un carré de `champ` m), brouillard
## selon la visibilité, brouillard dense quand la caméra est dans une couche.

const CUMULUS := preload("res://shaders/nuage.gdshader")
const COUCHE := preload("res://shaders/nuage_couche.gdshader")
const COUCHE_PLEINE := preload("res://shaders/nuage_couche_pleine.gdshader")

var env: Environment
var altitude_terrain_m := 90.0
var champ := 24000.0
var _materiaux: Array[ShaderMaterial] = []
var _couches_denses := []  # [base_m, sommet_m]
var _brouillard := 0.00006
var _decalage := Vector2.ZERO
var _vent := Vector2.ZERO  # m/s vers où souffle le vent (x est, y = z sud)
var _modeles: Array[Mesh] = []
var _bruit: ImageTexture  # bruit de la couche, calculé une fois (périodique : 7 200 m)
var _signature := ""  # couches et vent déjà construits (le METAR rafraîchi ne reconstruit pas tout)


func construire(etat: Dictionary) -> void:
	var signature := "%s|%s|%s|%s|%s" % [altitude_terrain_m, etat.couches, etat.visibilite_m, etat.vent_dir, etat.vent_kt]
	if signature == _signature:
		return
	_signature = signature
	for n in get_children():
		n.queue_free()
	_materiaux.clear()
	_couches_denses.clear()
	if _modeles.is_empty():
		for k in 3:
			_modeles.append(_cumulus(k))
	_brouillard = clampf(3.0 / float(etat.visibilite_m), 0.00006, 0.01)
	var d := deg_to_rad(float(etat.vent_dir))
	_vent = Vector2(-sin(d), cos(d)) * float(etat.vent_kt) * 0.514
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 7
	for c in etat.couches:
		var octas := int(c.octas)
		var base := altitude_terrain_m + float(c.base_ft) * 0.3048
		var couverture := octas / 8.0
		# couche pleine (7-8 octas) : le plan suffit, pas de cumulus (le plus coûteux par mauvais temps)
		var nombre := 0 if octas >= 7 else int(couverture * 300.0 * (0.4 if octas >= 5 else 1.0))
		_semer(rnd, nombre, base, octas)
		if octas >= 5:
			_couche(base, couverture)
			_couches_denses.append([base, base + 250.0])


func _process(delta: float) -> void:
	_decalage += _vent * delta
	for m in _materiaux:
		m.set_shader_parameter("decalage", _decalage)
	if env == null:
		return
	var cam := get_viewport().get_camera_3d()
	var y := cam.global_position.y if cam else 0.0
	var dense := 0.0
	for c in _couches_denses:
		if y > c[0] - 30.0 and y < c[1]:
			dense = maxf(dense, clampf((y - (c[0] - 30.0)) / 60.0, 0.0, 1.0))
	env.fog_density = lerpf(_brouillard, 0.03, dense)


func _semer(rnd: RandomNumberGenerator, nombre: int, base: float, octas: int) -> void:
	if nombre <= 0:
		return
	var parties := [[], [], []]
	for i in nombre:
		var l := rnd.randf_range(350.0, 1000.0)
		var h := l * rnd.randf_range(0.35, 0.6) * (0.6 if octas >= 5 else 1.0)
		var a := rnd.randf() * TAU
		var t := Transform3D(Basis(Vector3.UP, a).scaled(Vector3(l, h, l)),
			Vector3(rnd.randf_range(-champ / 2, champ / 2), base + rnd.randf_range(-40.0, 60.0), rnd.randf_range(-champ / 2, champ / 2)))
		parties[i % 3].append(t)
	for k in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _modeles[k]
		mm.instance_count = parties[k].size()
		for i in parties[k].size():
			mm.set_instance_transform(i, parties[k][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _materiau(CUMULUS)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(Vector3(-champ, -500, -champ), Vector3(champ * 2, base + 2000, champ * 2))
		add_child(mmi)


func _couche(base: float, couverture: float) -> void:
	var plan := PlaneMesh.new()
	plan.size = Vector2(champ * 1.6, champ * 1.6)
	var mi := MeshInstance3D.new()
	mi.mesh = plan
	mi.position = Vector3(0, base + 20.0, 0)
	var mat := _materiau(COUCHE_PLEINE if couverture >= 0.99 else COUCHE)  # pleine : sans « discard »
	mat.set_shader_parameter("couverture", couverture)
	mat.set_shader_parameter("bruit_tex", _texture_bruit())
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _materiau(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("champ", champ)
	_materiaux.append(m)
	return m


## Cumulus de base 1 x ~0,5 (base en y = 0) : quelques sphères aplaties fusionnées.
func _cumulus(variante: int) -> Mesh:
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 100 + variante
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 5 + variante
	for i in n:
		var s := SphereMesh.new()
		var r := rnd.randf_range(0.18, 0.32) * (1.25 if i == 0 else 1.0)
		s.radius = r
		s.height = r * 1.6
		s.radial_segments = 7
		s.rings = 4
		var p := Vector3(rnd.randf_range(-0.28, 0.28), r * 0.55 + rnd.randf_range(0.0, 0.12), rnd.randf_range(-0.28, 0.28))
		if i == 0:
			p = Vector3(0, r * 0.7, 0)
		st.append_from(s, 0, Transform3D(Basis(), p))
	return st.commit()


## Bruit de valeur périodique (8 cellules de 900 m + 24 de 300 m sur 7 200 m), même rendu qu'avant mais lu dans une texture.
func _texture_bruit() -> ImageTexture:
	if _bruit:
		return _bruit
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_L8)
	for y in n:
		for x in n:
			var u := Vector2(x, y) / n
			img.set_pixel(x, y, Color.from_hsv(0, 0, _valeur(u * 8.0, 8) * 0.65 + _valeur(u * 24.0, 24) * 0.35))
	_bruit = ImageTexture.create_from_image(img)
	return _bruit


static func _valeur(p: Vector2, periode: int) -> float:
	var i := Vector2i(floori(p.x), floori(p.y))
	var f := p - Vector2(i)
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	var h := func(q: Vector2i) -> float:
		var r := Vector2(posmod(q.x, periode), posmod(q.y, periode))
		return fposmod(sin(r.dot(Vector2(127.1, 311.7))) * 43758.5453, 1.0)
	return lerpf(lerpf(h.call(i), h.call(i + Vector2i(1, 0)), f.x), lerpf(h.call(i + Vector2i(0, 1)), h.call(i + Vector2i(1, 1)), f.x), f.y)
