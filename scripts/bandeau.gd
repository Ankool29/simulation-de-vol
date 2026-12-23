class_name Bandeau
extends Control
## Haut de l'écran en vol (style Pocket Pilots) : carte de mission (ou route : étape suivante, cap, distance, altitude),
## bandeau météo d'une ligne, étiquette de l'étape suivante dans le décor (« LFRB · 6.5 NM »).

const FOND := Color(0.2, 0.21, 0.24, 0.88)
const BORD := Color(0.12, 0.13, 0.15)
const TEXTE := Color(0.95, 0.94, 0.9)
const PALE := Color(0.7, 0.71, 0.74)
const ORANGE := Color(1.0, 0.72, 0.25)
const BLEU := Color(0.55, 0.8, 1.0)
const ROUGE := Color(1.0, 0.55, 0.4)
const VERT := Color(0.5, 0.88, 0.45)

var avion: Avion
var missions: Missions
var carte: CarteNav
var meteo: Meteo
var ambiance: Ambiance
var donnees: Donnees
var commandes: Commandes
var monde: SubViewport
var reduction := 2.0
var centre := Vector2.ZERO  # Carte.centre_x / centre_y
var mesures: Callable  # détail des performances (main)
var hauteur: Callable  # hauteur du sol en un point (Carte.hauteur_lisse), pour l'étiquette d'un point libre

var _police: Font
var _dist_depart := 0.0  # distance au départ de la mission (barre de progression)
var _mission_suivie := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police = Instruments.police_fixe()


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if avion == null or commandes.masque:
		return
	var l := minf(760.0, size.x - 28)
	var x := (size.x - l) / 2
	var y := 14.0
	var pos := Vector2(avion.global_position.x, avion.global_position.z)
	var e := carte.route.suivante()
	if not e.is_empty():
		var fin: Dictionary = carte.route.etapes[-1]
		var km := pos.distance_to(fin.p) / 1000.0
		var nm := pos.distance_to(e.p) / Route.NM
		var m: Dictionary = missions.en_cours
		if m != _mission_suivie:
			_mission_suivie = m
			_dist_depart = maxf(km, 0.1)
		var haut := 104.0 if not m.is_empty() else 70.0
		_cadre(Rect2(x, y, l, haut))
		var titre: String = m.titre if not m.is_empty() else "Vers %s" % (fin.ad.nom if not fin.ad.is_empty() else fin.nom)
		_texte(Vector2(x + 16, y + 30), titre, 21, TEXTE, l - (32 if not m.is_empty() else 230))
		var vitesse: float = avion.mesures.vitesse_kt
		var minutes := km / (vitesse * 1.852) * 60.0 if vitesse > 20.0 else -1.0
		var suite := "→ %s · %.1f NM · cap %03d° · %d ft" % [e.nom, nm, roundi(carte.route.cap_vers(pos, e.p)) % 360, roundi(e.alt_ft / 100.0) * 100]
		if not m.is_empty():
			draw_rect(Rect2(x + 16, y + 42, l - 32, 6), Color(0.3, 0.3, 0.33))
			draw_rect(Rect2(x + 16, y + 42, (l - 32) * clampf(1.0 - km / _dist_depart, 0.0, 1.0), 6), ORANGE)
			_texte(Vector2(x + 16, y + 72), suite, 19, PALE)  # ligne entière : rien à droite
			_texte(Vector2(x + 16, y + 96), "%d €" % m.paie, 19, ORANGE)
			var fin_txt := missions.texte() + ("  ·  arrivée " + _heure_plus(minutes) if minutes >= 0 else "")
			_droite(Vector2(x, y + 96), l - 16, fin_txt, 19, ORANGE)
		else:
			_texte(Vector2(x + 16, y + 58), suite, 19, PALE)
			if minutes >= 0:
				_droite(Vector2(x, y + 30), l - 16, "arrivée " + _heure_plus(minutes), 19, ORANGE)
		if carte.route.consigne != "":
			_cadre(Rect2(x, y + haut, l, 30))
			_texte(Vector2(x + 16, y + haut + 22), carte.route.consigne, 17, ORANGE, l - 32)
			haut += 30
		y += haut + 8
		if commandes.etiquette:
			_etiquette(e, nm)
	_meteo_ligne(y)


## « 13:07 6°C Nuageux 330°/11 kt 9 kt face » (+ téléchargement, images/s).
func _meteo_ligne(y: float) -> void:
	var e: Dictionary = meteo.etat
	if e.is_empty():
		return
	var resume := meteo.resume()
	var ciel := resume.substr(resume.find("°C ") + 3)
	ciel = ciel.substr(0, ciel.rfind(" ", ciel.find("°/") ))
	var vent := "%03d°/%d kt" % [roundi(e.vent_dir), roundi(e.vent_kt)]
	var comp := float(e.vent_kt) * cos(deg_to_rad(float(e.vent_dir) - avion.mesures.cap_deg))  # > 0 : vent de face
	var morceaux := [[ambiance.heure_texte(), ORANGE], [" %d°C " % roundi(e.temperature), TEXTE], [ciel.left(1).to_upper() + ciel.substr(1) + " ", TEXTE],
		[vent, BLEU], [" %d kt %s" % [absi(roundi(comp)), "face" if comp >= 0 else "arrière"], ROUGE if comp >= 0 else VERT]]
	if donnees.en_attente() > 0:
		morceaux.append([" · ↓ " + donnees.progression(), PALE])
	_ligne_centree(y, morceaux, 19)
	if commandes.fps:  # mesures sur leur propre ligne (trop long en portrait)
		var perf := "%d img/s" % Engine.get_frames_per_second()
		if mesures.is_valid():
			perf += " · " + mesures.call()
		_ligne_centree(y + 40, [[perf, PALE]], 17)


## Cadre centré d'une ligne de morceaux [texte, couleur], police réduite pour tenir dans l'écran.
func _ligne_centree(y: float, morceaux: Array, taille: int) -> void:
	var texte := "".join(morceaux.map(func(mo): return mo[0]))
	var w := _police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x
	if w > size.x - 56.0:
		taille = maxi(11, floori(taille * (size.x - 56.0) / w))
		w = _police.get_string_size(texte, HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x
	var x := (size.x - w) / 2
	_cadre(Rect2(x - 14, y, w + 28, 36))
	for mo in morceaux:
		draw_string(_police, Vector2(x, y + 25), mo[0], HORIZONTAL_ALIGNMENT_LEFT, -1, taille, mo[1])
		x += _police.get_string_size(mo[0], HORIZONTAL_ALIGNMENT_LEFT, -1, taille).x


## Étiquette au-dessus de l'étape suivante, à sa place dans le décor (désactivable dans le menu).
func _etiquette(e: Dictionary, nm: float) -> void:
	var cam := monde.get_camera_3d()
	if cam == null:
		return
	var y: float = float(e.ad.altitude_m) if not e.ad.is_empty() else (hauteur.call(Vector3(e.p.x, 0, e.p.y)) if hauteur.is_valid() else 0.0)
	var p := Vector3(e.p.x, y, e.p.y)
	if cam.is_position_behind(p):
		return
	var ecran := cam.unproject_position(p) * reduction
	var t := "%s · %.1f NM" % [e.ad.get("oaci", e.nom), nm]
	var w := _police.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x + 20
	var haut := Vector2(clampf(ecran.x, w / 2 + 4, size.x - w / 2 - 4), maxf(ecran.y - 60, 180))
	draw_line(haut, ecran, ORANGE, 2.0)
	draw_rect(Rect2(haut.x - w / 2, haut.y - 30, w, 30), Color(0.15, 0.15, 0.17, 0.85))
	_texte(Vector2(haut.x - w / 2 + 10, haut.y - 9), t, 18, ORANGE)


func _heure_plus(minutes: float) -> String:
	var h := ambiance.heure_texte().split(":")
	var total := int(h[0]) * 60 + int(h[1]) + ceili(minutes)
	return "%02d:%02d" % [(total / 60) % 24, total % 60]


func _cadre(r: Rect2) -> void:
	draw_rect(r, FOND)
	draw_rect(r, BORD, false, 2.0)


func _texte(p: Vector2, t: String, taille: int, c: Color, largeur := -1.0) -> void:
	var a := Instruments.ajuste(_police, t, taille, largeur if largeur > 0.0 else size.x - p.x - 30.0)
	draw_string(_police, p, a[0], HORIZONTAL_ALIGNMENT_LEFT, -1, a[1], c)


func _droite(p: Vector2, largeur: float, t: String, taille: int, c: Color) -> void:
	draw_string(_police, p, t, HORIZONTAL_ALIGNMENT_RIGHT, largeur, taille, c)
