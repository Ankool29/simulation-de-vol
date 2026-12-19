class_name Nuages
extends Node3D
## Nuages d'après la météo : cumulus low-poly (MultiMesh) et couches continues pour BKN/OVC,
## dérive avec le vent (décalage dans le shader, enroulé sur un carré de `champ` m), brouillard
## selon la visibilité, brouillard dense quand la caméra est dans une couche.

const CUMULUS := preload("res://shaders/nuage.gdshader")
const COUCHE := preload("res://shaders/nuage_couche.gdshader")

var env: Environment
var altitude_terrain_m := 90.0
var champ := 24000.0
var _materiaux: Array[ShaderMaterial] = []
var _couches_denses := []  # [base_m, sommet_m]
var _brouillard := 0.00006
var _decalage := Vector2.ZERO
var _vent := Vector2.ZERO  # m/s vers où souffle le vent (x est, y = z sud)
var _modeles: Array[Mesh] = []


func construire(etat: Dictionary) -> void:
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
		var nombre := int(couverture * 430.0 * (0.35 if octas >= 5 else 1.0))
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
	var mat := _materiau(COUCHE)
	mat.set_shader_parameter("couverture", couverture)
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
		s.radial_segments = 9
		s.rings = 5
		var p := Vector3(rnd.randf_range(-0.28, 0.28), r * 0.55 + rnd.randf_range(0.0, 0.12), rnd.randf_range(-0.28, 0.28))
		if i == 0:
			p = Vector3(0, r * 0.7, 0)
		st.append_from(s, 0, Transform3D(Basis(), p))
	return st.commit()
