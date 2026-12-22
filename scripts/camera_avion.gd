class_name CameraAvion
extends Camera3D
## Caméra de l'avion : poursuite (derrière et au-dessus, lissée), cockpit (place du pilote) ou orbite
## (un doigt hors des commandes : tourner autour de l'avion ; pincer : zoom 8-300 m). Double toucher : poursuite.

enum { POURSUITE, COCKPIT, ORBITE }

var avion: Avion
var terrain: Carte
var reglages := {}
var mode := ORBITE  # vue par défaut (double toucher = poursuite)

var _azimut := 0.0  # autour de l'avion, relatif à son cap (0 = derrière)
var _elevation := deg_to_rad(15.0)
var _distance := 25.0
var _doigts := {}  # index -> position
var _dernier_toucher := -1.0
var _pos_toucher := Vector2.ZERO


func vue_suivante() -> void:
	mode = (mode + 1) % 3
	if mode == ORBITE:
		_azimut = 0.0
		_elevation = deg_to_rad(15.0)
		_distance = 25.0


func _process(delta: float) -> void:
	if avion == null:
		return
	avion.vue_cockpit(mode == COCKPIT and current)
	if mode == COCKPIT:
		global_transform = avion.global_transform * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-10.0)), avion.oeil_cockpit())
		return
	var arriere := avion.global_basis.z
	arriere.y = 0.0
	arriere = arriere.normalized() if arriere.length() > 0.01 else Vector3.BACK
	if mode == ORBITE:
		var dir := (Basis(Vector3.UP, _azimut) * Basis(arriere.cross(Vector3.UP).normalized(), _elevation)) * arriere
		var p := avion.global_position + dir * _distance
		if terrain:
			p.y = maxf(p.y, terrain.hauteur_lisse(p) + 1.5)
		global_position = p
		look_at(avion.global_position, Vector3.UP)
		return
	var cible := avion.global_position + arriere * float(reglages.distance) + Vector3.UP * float(reglages.hauteur)
	var k := 1.0 - exp(-float(reglages.lissage) * delta)
	global_position = global_position.lerp(cible, k)
	look_at(avion.global_position + Vector3.UP * 1.0, Vector3.UP)
	if avion.mesures.decrochage:  # tremblement (buffeting)
		rotate_object_local(Vector3.RIGHT, randf_range(-0.006, 0.006))
		rotate_object_local(Vector3.UP, randf_range(-0.006, 0.006))


## Touchers hors des commandes, transmis par Commandes.
func toucher(e: InputEvent) -> void:
	if not current:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			var t := Time.get_ticks_msec() / 1000.0
			if _doigts.is_empty() and t - _dernier_toucher < 0.35 and e.position.distance_to(_pos_toucher) < 60.0:
				mode = POURSUITE  # double toucher : vue par défaut
				placer()
			_dernier_toucher = t
			_pos_toucher = e.position
			_doigts[e.index] = e.position
		else:
			_doigts.erase(e.index)
	elif e is InputEventScreenDrag and _doigts.has(e.index) and mode == ORBITE:
		var avant: Vector2 = _doigts[e.index]
		if _doigts.size() == 1:
			_azimut -= (e.position.x - avant.x) * 0.008
			_elevation = clampf(_elevation + (e.position.y - avant.y) * 0.006, deg_to_rad(-20.0), deg_to_rad(85.0))
		elif _doigts.size() == 2:
			var autre: Vector2 = _doigts[_doigts.keys().filter(func(k): return k != e.index)[0]]
			var f: float = avant.distance_to(autre) / maxf(e.position.distance_to(autre), 1.0)
			_distance = clampf(_distance * f, 8.0, 300.0)
		_doigts[e.index] = e.position


func placer() -> void:
	if avion:
		global_position = avion.global_position + avion.global_basis.z * float(reglages.distance) + Vector3.UP * float(reglages.hauteur)
