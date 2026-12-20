class_name Pluie
extends MultiMeshInstance3D
## Pluie en 3D autour de la caméra : gouttes réparties dans un cube de `cote` m qui suit la caméra (positions
## enroulées dans le shader), étirées selon la vitesse relative goutte - caméra (effet de vitesse de l'avion).

const MAXI := 1200  # plafond (remplissage de pixels transparents coûteux sur mobile)
const CHUTE := 8.0  # m/s

var intensite := 0.0
var vent := Vector3.ZERO  # m/s, vers où souffle le vent (x est, z sud)
var cote := 36.0
var _decalage := Vector3.ZERO
var _precedente := Vector3.ZERO
var _vitesse_cam := Vector3.ZERO
var _mat: ShaderMaterial


func _ready() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = MAXI
	var rnd := RandomNumberGenerator.new()
	rnd.seed = 11
	for i in MAXI:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(rnd.randf(), rnd.randf(), rnd.randf()) * cote))
	mm.visible_instance_count = 0
	multimesh = mm
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://shaders/pluie3d.gdshader")
	_mat.set_shader_parameter("cote", cote)
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-1e6, -1e4, -1e6), Vector3(2e6, 2e4, 2e6))


func _process(delta: float) -> void:
	multimesh.visible_instance_count = int(MAXI * clampf(intensite, 0.0, 1.0))
	var cam := get_viewport().get_camera_3d()
	if cam == null or intensite <= 0.0 or delta <= 0.0:
		return
	var p := cam.global_position
	var v := (p - _precedente) / delta
	_precedente = p
	if v.length() < 200.0:  # pas de saut lors d'un changement de caméra
		_vitesse_cam = _vitesse_cam.lerp(v, 0.2)
	var goutte := vent + Vector3(0, -CHUTE, 0)
	_decalage += goutte * delta
	_mat.set_shader_parameter("centre", p)
	_mat.set_shader_parameter("decalage", _decalage)
	_mat.set_shader_parameter("relative", goutte - _vitesse_cam)
