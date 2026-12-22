class_name Instruments
extends Control
## Bande d'instruments en bas de l'écran, style « Pocket Pilots » : horizon, phase de vol, vitesse,
## altitude, variomètre, cap, régime, volets, hauteur sol. Police à chasse fixe.

const FOND := Color(0.07, 0.08, 0.11, 0.88)
const BORD := Color(0.32, 0.35, 0.42)
const TEXTE := Color(0.9, 0.9, 0.86)
const PALE := Color(0.55, 0.57, 0.6)
const VERT := Color(0.45, 0.85, 0.4)
const ORANGE := Color(1.0, 0.72, 0.25)
const CIEL := Color(0.28, 0.58, 0.9)
const TERRE := Color(0.45, 0.3, 0.18)

var avion: Avion
var police: Font


## Texte qui tient dans largeur : police réduite jusqu'à 13, puis coupé avec « … ». Renvoie [texte, taille].
static func ajuste(police: Font, t: String, taille: int, largeur: float) -> Array:
	if largeur <= 0.0:
		return [t, taille]
	while taille > 13 and police.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x > largeur:
		taille -= 1
	while t.length() > 2 and police.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x > largeur:
		t = t.substr(0, t.length() - 2) + "…"
	return [t, taille]


static func police_fixe() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["monospace", "Droid Sans Mono", "DejaVu Sans Mono", "Courier New"])
	return f


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	police = police_fixe()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if avion == null or avion.gele:
		return
	var m := avion.mesures
	var r := Rect2(10, size.y - 128, size.x - 20, 118) if size.y > size.x else Rect2(390, size.y - 128, size.x - 390 - 175, 118)
	draw_rect(r, FOND)
	draw_rect(r, BORD, false, 2.0)
	var c := r.position + Vector2(62, r.size.y / 2)
	_horizon(c, 46.0, avion.roulis, avion.tangage)
	var x := r.position.x + 128
	var y := r.position.y
	var phase := "AU SOL" if m.au_sol else ("MONTÉE" if m.vario_ftmin > 300 else ("DESCENTE" if m.vario_ftmin < -300 else "PALIER"))
	var alerte: bool = m.decrochage or m.survitesse
	if m.decrochage:
		phase = "DÉCROCHAGE"
	elif m.survitesse:
		phase = "SURVITESSE"
	var clignote := alerte and int(Time.get_ticks_msec() / 250) % 2 == 0
	draw_rect(Rect2(x - 4, y + 8, 14 * phase.length() + 10, 28), Color(0.6, 0.1, 0.08) if clignote else (Color(0.35, 0.08, 0.06) if alerte else Color(0.12, 0.25, 0.12)))
	_texte(Vector2(x, y + 30), phase, 22, Color.WHITE if alerte else VERT)
	var ligne := "GAZ %d %% · VOLETS %d°" % [roundi(avion.commandes.gaz * 100), roundi(avion.commandes.volets * 30)]
	var couleur := VERT
	if avion.bimoteur:  # état du train : vert sorti, orange en mouvement, rentré
		var t: float = m.train
		ligne += " · TRAIN " + ("SORTI" if t > 0.99 else "RENTRÉ" if t < 0.01 else "…")
		couleur = VERT if t > 0.99 else ORANGE if t > 0.01 else PALE
	_texte(Vector2(x + 14 * phase.length() + 24, y + 30), ligne, 20, couleur)
	var champs := [["%d" % roundi(m.vitesse_kt), "KT"], [_milliers(roundi(m.altitude_ft)), "FT"],
		["%s%d" % ["▲" if m.vario_ftmin >= 0 else "▼", absi(roundi(m.vario_ftmin / 10.0) * 10)], "FT/MIN"], ["%03d°" % roundi(m.cap_deg), "CAP"]]
	var pas := (r.end.x - x - 10) / champs.size()
	_bande_vitesse(Vector2(x, y + 40), pas - 24, m.vitesse_kt, m.au_sol)
	champs[0][1] = "KT · VAPP %d" % int(avion._reglages.vapp)
	for i in champs.size():
		_texte(Vector2(x + i * pas, y + 74), champs[i][0], 36, TEXTE)
		_texte(Vector2(x + i * pas, y + 94), champs[i][1], 16, PALE)
	var regime := clampf(m.regime / 2700.0, 0.0, 1.0)
	for k in 10:
		draw_rect(Rect2(x + k * 11, y + 102, 8, 10), ORANGE if k < roundi(regime * 10) else Color(0.25, 0.25, 0.28))
	_texte(Vector2(x + 122, y + 113), "%s TR/MIN · SOL %d FT" % [_milliers(roundi(m.regime)) + (" / " + _milliers(roundi(m.regime2)) if avion.bimoteur else ""), maxi(roundi(m.hauteur_sol_ft - 4.6), 0)], 16, PALE)


## Bande de vitesse (comme l'anémomètre) : arc blanc (volets), vert, jaune, trait rouge (Vne), Vapp en orange, curseur.
func _bande_vitesse(p: Vector2, l: float, v: float, au_sol: bool) -> void:
	var r: Dictionary = avion._reglages
	var vmax := float(r.vne) * 1.1
	var px := func(kt: float) -> float: return p.x + clampf(kt / vmax, 0.0, 1.0) * l
	draw_rect(Rect2(p.x, p.y, l, 4), Color(0.25, 0.25, 0.28))
	draw_rect(Rect2(px.call(float(r.vs0)), p.y + 3, px.call(float(r.vfe)) - px.call(float(r.vs0)), 3), Color(0.92, 0.92, 0.92))
	draw_rect(Rect2(px.call(float(r.vs1)), p.y, px.call(float(r.vno)) - px.call(float(r.vs1)), 3), VERT)
	draw_rect(Rect2(px.call(float(r.vno)), p.y, px.call(float(r.vne)) - px.call(float(r.vno)), 3), Color(0.95, 0.85, 0.2))
	draw_rect(Rect2(px.call(float(r.vne)) - 1, p.y - 3, 3, 10), Color(1, 0.2, 0.15))
	draw_rect(Rect2(px.call(float(r.vapp)) - 1, p.y - 3, 2, 10), ORANGE)
	var c: float = px.call(v)
	var trop_lent := not au_sol and v < float(r.vs1)
	draw_colored_polygon(PackedVector2Array([Vector2(c, p.y + 2), Vector2(c - 5, p.y - 6), Vector2(c + 5, p.y - 6)]),
		Color(1, 0.3, 0.2) if trop_lent or v > float(r.vne) else Color.WHITE)


func _texte(p: Vector2, t: String, taille: int, couleur: Color) -> void:
	var a := Instruments.ajuste(police, t, taille, size.x - p.x - 10.0)
	draw_string(police, p, a[0], HORIZONTAL_ALIGNMENT_LEFT, -1, a[1], couleur)


func _milliers(v: int) -> String:
	var s := str(absi(v))
	if s.length() > 3:
		s = s.substr(0, s.length() - 3) + " " + s.substr(s.length() - 3)
	return ("-" if v < 0 else "") + s


## Horizon artificiel : disque terre, partie ciel découpée par la ligne d'horizon (roulis, tangage en radians).
func _horizon(c: Vector2, rayon: float, roulis: float, tangage: float) -> void:
	var disque := PackedVector2Array()
	for k in 36:
		disque.append(c + Vector2.from_angle(k * TAU / 36) * rayon)
	draw_colored_polygon(disque, TERRE)
	var haut := Vector2(0, -1).rotated(-roulis)
	var centre_ligne := c - haut * clampf(tangage / deg_to_rad(30.0), -1.0, 1.0) * rayon
	var cote := haut.orthogonal() * rayon * 3
	var demi_plan := PackedVector2Array([centre_ligne - cote, centre_ligne + cote, centre_ligne + cote + haut * rayon * 3, centre_ligne - cote + haut * rayon * 3])
	for p in Geometry2D.intersect_polygons(disque, demi_plan):
		draw_colored_polygon(p, CIEL)
	draw_line(c + Vector2(-26, 0), c + Vector2(-8, 0), ORANGE, 4.0)
	draw_line(c + Vector2(8, 0), c + Vector2(26, 0), ORANGE, 4.0)
	draw_circle(c, 3.0, ORANGE)
	draw_arc(c, rayon, 0, TAU, 36, BORD, 2.0)
