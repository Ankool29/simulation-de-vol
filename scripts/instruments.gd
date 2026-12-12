class_name Instruments
extends Control
## Quatre instruments de base dessinés en 2D en bas de l'écran : anémomètre, altimètre, cap, variomètre.

var avion: Avion
const RAYON := 62.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if avion == null or not avion.visible:
		return
	var m := avion.mesures
	var y := size.y - 80
	var x0 := size.x / 2 - 3 * (RAYON * 2 + 16) / 2
	var pas := RAYON * 2 + 16
	_cadran(Vector2(x0, y), "kt", m.vitesse_kt / 160.0 * TAU * 0.85 - TAU * 0.425, "%d" % roundi(m.vitesse_kt))
	_cadran(Vector2(x0 + pas, y), "ft", fmod(m.altitude_ft, 1000.0) / 1000.0 * TAU, "%d" % roundi(m.altitude_ft))
	_cadran(Vector2(x0 + 2 * pas, y), "cap", deg_to_rad(m.cap_deg), "%03d" % roundi(m.cap_deg))
	_cadran(Vector2(x0 + 3 * pas, y), "ft/min", clampf(m.vario_ftmin / 2000.0, -1.0, 1.0) * PI * 0.8 - PI / 2, "%+d" % (roundi(m.vario_ftmin / 10.0) * 10))


## angle : 0 = aiguille vers le haut, sens horaire.
func _cadran(c: Vector2, unite: String, angle: float, valeur: String) -> void:
	var police := ThemeDB.fallback_font
	draw_circle(c, RAYON, Color(0.05, 0.05, 0.06, 0.85))
	draw_arc(c, RAYON, 0, TAU, 48, Color(0.8, 0.8, 0.8), 2.0)
	for k in 12:
		var a := k * TAU / 12
		var d := Vector2(sin(a), -cos(a))
		draw_line(c + d * (RAYON - 9), c + d * (RAYON - 2), Color(0.85, 0.85, 0.85), 2.0)
	var dir := Vector2(sin(angle), -cos(angle))
	draw_line(c, c + dir * (RAYON - 12), Color(1, 0.95, 0.6), 3.0)
	draw_circle(c, 4, Color(1, 0.95, 0.6))
	draw_string(police, c + Vector2(-RAYON, 26), valeur, HORIZONTAL_ALIGNMENT_CENTER, RAYON * 2, 20)
	draw_string(police, c + Vector2(-RAYON, -20), unite, HORIZONTAL_ALIGNMENT_CENTER, RAYON * 2, 14, Color(0.7, 0.7, 0.7))
