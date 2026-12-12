class_name CameraAvion
extends Camera3D
## Caméra de l'avion : poursuite (derrière et au-dessus, lissée) ou cockpit (place du pilote).

var avion: Avion
var reglages := {}
var cockpit := false


func _process(delta: float) -> void:
	if avion == null:
		return
	if cockpit:
		var oeil: Array = reglages.oeil_cockpit
		global_transform = avion.global_transform * Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-6.0)), Vector3(oeil[0], oeil[1], oeil[2]))
		return
	var arriere := avion.global_basis.z
	arriere.y = 0.0
	arriere = arriere.normalized() if arriere.length() > 0.01 else Vector3.BACK
	var cible := avion.global_position + arriere * float(reglages.distance) + Vector3.UP * float(reglages.hauteur)
	var k := 1.0 - exp(-float(reglages.lissage) * delta)
	global_position = global_position.lerp(cible, k)
	look_at(avion.global_position + Vector3.UP * 1.0, Vector3.UP)


func placer() -> void:
	if avion:
		global_position = avion.global_position + avion.global_basis.z * float(reglages.distance) + Vector3.UP * float(reglages.hauteur)
