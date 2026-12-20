class_name CarteNav
extends Control
## Carte de navigation du Finistère : fond = carte du sol de l'aperçu, aérodromes, villes, repères VFR, avion, destination.
## Deux modes : plein écran (zoom au pincement, déplacement au doigt, toucher un aérodrome = destination)
## et mini-carte (coin de l'écran, avion au centre, nord en haut, sans interaction).

const FOND := Color(0.07, 0.08, 0.11, 0.85)
const BORD := Color(0.32, 0.35, 0.42)
const TEXTE := Color(0.95, 0.93, 0.86)
const ORANGE := Color(1.0, 0.72, 0.25)
const COULEURS_REPERES := {"phare": Color(1.0, 0.9, 0.3), "eolienne": Color(0.95, 0.95, 0.95), "antenne": Color(0.95, 0.35, 0.3),
		"clocher": Color(0.85, 0.7, 0.5), "cheminee": Color(0.7, 0.7, 0.72)}

var avion: Node3D
var aerodromes := []
var destination := {}  # aérodrome choisi (vide = aucun)
var plein := false
var mini := false

var _fond: ImageTexture
var _image: Image  # même image, gardée pour Mer (zones d'eau)
var _coin := Vector2.ZERO  # coin nord-ouest de la grille, coordonnées du jeu (x, z)
var _taille := Vector2.ZERO  # taille de la grille en m
var _villes := []
var _reperes := []
var _ads := []  # [aérodrome, position Vector2, pistes [[a, b]...]]
var _centre := Vector2.ZERO  # point du jeu au centre de la vue
var _echelle := 0.01  # pixels par mètre
var _police: Font
var _doigts := {}  # index -> position
var _depart_doigt := Vector2.ZERO
var _bouge := false
var _boutons := {}  # nom -> Rect2


func preparer(dossier_apercu: String, index: Dictionary, centre_x: float, centre_y: float) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police = Instruments.police_fixe()
	var b := float(index.bloc_m)
	var cols := int(index.colonnes)
	var lignes := int(index.lignes)
	var px := int(index.px)
	_taille = Vector2(cols * b, lignes * b)
	_coin = -_taille / 2
	var img := Image.create(cols * px, lignes * px, false, Image.FORMAT_RGB8)
	img.fill(Color8(44, 64, 86))
	for by in lignes:
		for bx in cols:
			var s := Image.load_from_file("%s/s_%d_%d.png" % [dossier_apercu, bx, by])
			if s:
				s.convert(Image.FORMAT_RGB8)
				img.blit_rect(s, Rect2i(0, 0, px, px), Vector2i(bx * px, by * px))
	_fond = ImageTexture.create_from_image(img)
	_image = img
	var texte := FileAccess.get_file_as_string(dossier_apercu + "/carte.json")
	if texte != "":
		var c: Dictionary = JSON.parse_string(texte)
		_villes = c.get("villes", [])
		_reperes = c.get("reperes", [])
	for ad in aerodromes:
		var pistes := []
		for p in ad.pistes:
			pistes.append([Geo.vers_jeu(p.a[0], p.a[1], centre_x, centre_y), Geo.vers_jeu(p.b[0], p.b[1], centre_x, centre_y)])
		_ads.append([ad, Geo.vers_jeu(ad.lat, ad.lon, centre_x, centre_y), pistes])
	_tout_voir()


func ouvrir(oui: bool) -> void:
	plein = oui
	_doigts.clear()
	if oui:
		_tout_voir()
		if avion:
			_centre = _pos_avion()
	queue_redraw()


## « → Brest 32 km · cap 312° · 9 min » (cap vrai), vide sans destination.
func texte_destination(vitesse_kt: float) -> String:
	if destination.is_empty() or avion == null:
		return ""
	var cible := _position_ad(destination)
	var d := cible - _pos_avion()
	var cap := fposmod(rad_to_deg(atan2(d.x, -d.y) - Geo.convergence(destination.lat, destination.lon)), 360.0)
	var t := "→ %s %d km · cap %03d°" % [destination.nom, roundi(d.length() / 1000.0), roundi(cap) % 360]
	if vitesse_kt > 20.0:
		t += " · %d min" % ceili(d.length() / (vitesse_kt * 0.5144) / 60.0)
	return t


func _process(_delta: float) -> void:
	if plein or mini:
		queue_redraw()


func _tout_voir() -> void:
	var ecran := get_viewport_rect().size
	_echelle = minf(ecran.x / _taille.x, ecran.y / _taille.y) * 0.95
	_centre = _coin + _taille / 2


func _pos_avion() -> Vector2:
	return Vector2(avion.global_position.x, avion.global_position.z) if avion else Vector2.ZERO


func _position_ad(ad: Dictionary) -> Vector2:
	for a in _ads:
		if a[0] == ad:
			return a[1]
	return Vector2.ZERO


func _input(e: InputEvent) -> void:
	if not plein:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_doigts[e.index] = e.position
			if _doigts.size() == 1:
				_depart_doigt = e.position
				_bouge = false
		else:
			if _doigts.size() == 1 and not _bouge:
				_toucher(e.position)
			_doigts.erase(e.index)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag and _doigts.has(e.index):
		var avant: Vector2 = _doigts[e.index]
		if _doigts.size() == 2:
			var autre: Vector2 = _doigts[_doigts.keys().filter(func(k): return k != e.index)[0]]
			var f: float = e.position.distance_to(autre) / maxf(avant.distance_to(autre), 1.0)
			var milieu: Vector2 = (e.position + autre) / 2
			var point := _vers_jeu(milieu)
			_echelle = clampf(_echelle * f, 0.002, 0.25)
			_centre = point - (milieu - size / 2) / _echelle
		elif _doigts.size() == 1:
			_centre -= (e.position - avant) / _echelle
		if e.position.distance_to(_depart_doigt) > 15.0:
			_bouge = true
		_doigts[e.index] = e.position
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_echelle = clampf(_echelle * (1.25 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8), 0.002, 0.25)
	queue_redraw()


func _toucher(p: Vector2) -> void:
	for nom in _boutons:
		if _boutons[nom].has_point(p):
			match nom:
				"fermer":
					ouvrir(false)
				"centrer":
					_centre = _pos_avion()
					_echelle = maxf(_echelle, 0.02)
				"effacer":
					destination = {}
			return
	var proche := {}
	var dmin := 50.0
	for a in _ads:
		var d := _vers_ecran(a[1]).distance_to(p)
		if d < dmin:
			dmin = d
			proche = a[0]
	if not proche.is_empty():
		destination = proche


func _vers_ecran(q: Vector2) -> Vector2:
	return (q - _centre) * _echelle + _cadre().get_center()


func _vers_jeu(p: Vector2) -> Vector2:
	return (p - _cadre().get_center()) / _echelle + _centre


func _cadre() -> Rect2:
	if plein:
		return Rect2(Vector2.ZERO, size)
	if size.y > size.x:
		return Rect2(20, 180, 280, 220)
	return Rect2(20, 180, 300, 150)


func _draw() -> void:
	if not plein and not mini:
		return
	var r := _cadre()
	var garde_echelle := _echelle
	var garde_centre := _centre
	if not plein:  # mini-carte : 10 km de côté autour de l'avion
		_echelle = r.size.x / 10000.0
		_centre = _pos_avion()
		draw_rect(r.grow(3), FOND)
	else:
		draw_rect(r, Color(0.04, 0.05, 0.07))
	var haut_gauche := _vers_ecran(_coin)
	var cadre_fond := Rect2(haut_gauche, _taille * _echelle)
	var visible := cadre_fond.intersection(r)
	if visible.has_area():  # seulement la partie visible de l'image (rognée au cadre)
		var px := Vector2(_fond.get_width(), _fond.get_height()) / cadre_fond.size
		draw_texture_rect_region(_fond, visible, Rect2((visible.position - haut_gauche) * px, visible.size * px))
	var m_par_px := 1.0 / _echelle
	# repères
	if m_par_px < 30.0:
		for q in _reperes:
			if q.t in ["ligne", "pylone"] or (q.t == "clocher" and m_par_px > 12.0):
				continue
			var p := _vers_ecran(Vector2(q.x, q.z))
			if r.has_point(p):
				_symbole(p, q.t)
	# villes
	var seuil := 15000 if m_par_px > 150.0 else 3000 if m_par_px > 60.0 else 800 if m_par_px > 25.0 else 0
	if plein:
		for v in _villes:
			if v.p < seuil:
				break  # triées par population décroissante
			var p := _vers_ecran(Vector2(v.x, v.z))
			if r.has_point(p):
				draw_circle(p, 3.0, TEXTE)
				var taille := 22 if v.p >= 15000 else 18 if v.p >= 3000 else 15
				draw_string_outline(_police, p + Vector2(6, -4), v.n, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, 4, Color(0, 0, 0, 0.8))
				draw_string(_police, p + Vector2(6, -4), v.n, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, TEXTE)
	# aérodromes
	for a in _ads:
		var p := _vers_ecran(a[1])
		if not r.grow(40).has_point(p):
			continue
		for piste in a[2]:
			draw_line(_vers_ecran(piste[0]), _vers_ecran(piste[1]), Color.WHITE, 3.0)
		var choisi: bool = a[0] == destination
		draw_arc(p, 14.0, 0, TAU, 24, ORANGE if choisi else Color(0.4, 0.75, 1.0), 3.0)
		if plein:
			var nom := "%s %s" % [a[0].oaci, a[0].nom]
			draw_string_outline(_police, p + Vector2(18, 6), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 4, Color(0, 0, 0, 0.8))
			draw_string(_police, p + Vector2(18, 6), nom, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ORANGE if choisi else Color(0.6, 0.85, 1.0))
	# destination et avion
	if avion:
		var pa := _vers_ecran(_pos_avion())
		if not destination.is_empty():
			var pd := _vers_ecran(_position_ad(destination))
			if not plein:  # mini-carte : le trait s'arrête au bord (avion au centre)
				pd = pa + (pd - pa).limit_length(minf(r.size.x, r.size.y) / 2 - 4)
			draw_line(pa, pd, ORANGE, 2.0)
		var f := -avion.global_transform.basis.z
		var dir := Vector2(f.x, f.z).normalized()
		if dir == Vector2.ZERO:
			dir = Vector2.UP
		var cote := Vector2(-dir.y, dir.x)
		var pointe := [pa + dir * 16.0, pa - dir * 10.0 + cote * 10.0, pa - dir * 5.0, pa - dir * 10.0 - cote * 10.0]
		draw_colored_polygon(PackedVector2Array(pointe), ORANGE)
		draw_polyline(PackedVector2Array(pointe + [pointe[0]]), Color.BLACK, 1.5)
	if plein:
		_barre()
		_legende()
	else:
		draw_rect(r.grow(3), BORD, false, 2.0)
		draw_string(_police, r.position + Vector2(6, 20), "N ↑ 10 km", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, TEXTE)
		_echelle = garde_echelle
		_centre = garde_centre


func _symbole(p: Vector2, t: String) -> void:
	var c: Color = COULEURS_REPERES.get(t, Color(0.5, 0.8, 1.0))  # château d'eau et autres : bleu
	match t:
		"phare":
			draw_circle(p, 5.0, c)
			draw_arc(p, 8.0, 0, TAU, 12, c, 1.5)
		"eolienne":
			draw_line(p + Vector2(0, -6), p + Vector2(0, 6), c, 2.0)
			draw_line(p + Vector2(-5, 3), p + Vector2(5, -3), c, 2.0)
		"antenne", "cheminee":
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -7), p + Vector2(5, 4), p + Vector2(-5, 4)]), c)
		"clocher":
			draw_line(p + Vector2(0, -5), p + Vector2(0, 5), c, 2.0)
			draw_line(p + Vector2(-3, -2), p + Vector2(3, -2), c, 2.0)
		_:
			draw_circle(p, 4.0, c)


## Barre du haut (plein écran) : destination et boutons.
func _barre() -> void:
	var l := size.x
	_boutons = {"fermer": Rect2(l - 180, 14, 160, 56), "centrer": Rect2(l - 360, 14, 160, 56)}
	if not destination.is_empty():
		_boutons["effacer"] = Rect2(l - 640, 14, 260, 56) if l >= 1000 else Rect2(14, 14, l - 400, 56)
	for nom in _boutons:
		var b: Rect2 = _boutons[nom]
		draw_rect(b, FOND)
		draw_rect(b, BORD, false, 2.0)
		var t: String = {"fermer": "Fermer", "centrer": "Centrer", "effacer": "Effacer destination"}[nom]
		draw_string(_police, b.position + Vector2(0, b.size.y / 2 + 8), t, HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 21, TEXTE)
	var info := texte_destination(avion.get("mesures").vitesse_kt if avion and avion.get("mesures") else 0.0)
	if info == "":
		info = "Touchez un aérodrome pour le choisir comme destination"
	var y := 84.0 if size.x < 1000 else 14.0  # écran étroit : sous les boutons
	draw_rect(Rect2(14, y, minf(760, size.x - 28), 56), FOND)
	draw_string(_police, Vector2(28, y + 36), info, HORIZONTAL_ALIGNMENT_LEFT, minf(740, size.x - 56), 21, TEXTE)


## Légende des symboles (plein écran, en bas à gauche).
func _legende() -> void:
	var lignes := [["aerodrome", "Aérodrome (piste)"], ["ville", "Ville, bourg"], ["phare", "Phare"], ["eolienne", "Éolienne"],
		["antenne", "Antenne, cheminée"], ["chateau_eau", "Château d'eau"], ["clocher", "Clocher (zoom fort)"], ["avion", "Avion"], ["trajet", "Trajet vers la destination"]]
	var cadre := Rect2(14, size.y - 22 - lignes.size() * 28, 330, lignes.size() * 28 + 12)
	draw_rect(cadre, FOND)
	draw_rect(cadre, BORD, false, 2.0)
	for i in lignes.size():
		var p := cadre.position + Vector2(22, 22 + i * 28)
		match lignes[i][0]:
			"aerodrome":
				draw_arc(p, 9.0, 0, TAU, 20, Color(0.4, 0.75, 1.0), 2.5)
				draw_line(p - Vector2(6, 2), p + Vector2(6, 2), Color.WHITE, 2.0)
			"ville":
				draw_circle(p, 3.0, TEXTE)
			"avion":
				draw_colored_polygon(PackedVector2Array([p + Vector2(10, 0), p + Vector2(-6, 6), p + Vector2(-3, 0), p + Vector2(-6, -6)]), ORANGE)
			"trajet":
				draw_line(p - Vector2(10, 0), p + Vector2(10, 0), ORANGE, 2.0)
			_:
				_symbole(p, lignes[i][0])
		draw_string(_police, p + Vector2(22, 7), lignes[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, TEXTE)
