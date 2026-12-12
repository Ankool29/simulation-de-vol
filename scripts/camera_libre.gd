class_name CameraLibre
extends Camera3D
## Survol libre au doigt : un doigt tourne la vue, pincer avance/recule dans la direction du regard,
## deux doigts glissés vers le haut/bas montent/descendent. Vitesse proportionnelle à la hauteur.

var reglages := {}
var terrain: Terrain
var _doigts := {}  # index -> position à l'écran
var _lacet := 0.0
var _tangage := deg_to_rad(-25.0)


func _ready() -> void:
	_appliquer()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed:
			_doigts[e.index] = e.position
		else:
			_doigts.erase(e.index)
	elif e is InputEventScreenDrag:
		if _doigts.size() == 1:
			var v := float(reglages.vitesse_rotation)
			_lacet -= e.relative.x * v
			_tangage = clampf(_tangage - e.relative.y * v, deg_to_rad(-89.0), deg_to_rad(30.0))
			_doigts[e.index] = e.position
		elif _doigts.size() == 2 and _doigts.has(e.index):
			var avant := _geste()
			_doigts[e.index] = e.position
			var apres := _geste()
			var k := maxf(global_position.y - terrain.hauteur(global_position), 50.0)
			global_position += -global_basis.z * (apres.x - avant.x) * float(reglages.vitesse_pincement) * k
			global_position.y += (avant.y - apres.y) * float(reglages.vitesse_altitude) * k
		_appliquer()


## x : écart entre les deux doigts, y : hauteur moyenne des doigts à l'écran.
func _geste() -> Vector2:
	var p: Array = _doigts.values()
	return Vector2((p[0] as Vector2).distance_to(p[1]), ((p[0] as Vector2).y + (p[1] as Vector2).y) / 2.0)


func _appliquer() -> void:
	rotation = Vector3(_tangage, _lacet, 0.0)
	var limite := terrain.taille * 0.75
	global_position.x = clampf(global_position.x, -limite, limite)
	global_position.z = clampf(global_position.z, -limite, limite)
	var sol := terrain.hauteur(global_position) + float(reglages.altitude_min_sol)
	global_position.y = clampf(global_position.y, sol, float(reglages.altitude_max))
