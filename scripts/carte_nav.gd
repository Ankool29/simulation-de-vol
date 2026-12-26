class_name CarteNav
extends Control
## Carte de navigation : fond national léger (fond.png de « france »), carte du sol détaillée des tuiles d'aperçu chargées par-dessus,
## aérodromes, villes, repères VFR (carte.json des tuiles, en Lambert 93), avion, destination.
## Deux modes : plein écran (zoom au pincement, déplacement au doigt, toucher un aérodrome = destination,
## « Créer un vol » : chaque toucher ajoute une étape) et mini-carte (coin de l'écran, avion au centre, nord en haut).
## La route (Route) part de l'avion ; le tour de piste de l'arrivée y est ajouté.

const FOND := Color(0.07, 0.08, 0.11, 0.85)
const BORD := Color(0.32, 0.35, 0.42)
const TEXTE := Color(0.95, 0.93, 0.86)
const ORANGE := Color(1.0, 0.72, 0.25)
const COULEURS_REPERES := {"phare": Color(1.0, 0.9, 0.3), "eolienne": Color(0.95, 0.95, 0.95), "antenne": Color(0.95, 0.35, 0.3),
		"clocher": Color(0.85, 0.7, 0.5), "cheminee": Color(0.7, 0.7, 0.72)}

var avion: Node3D
var aerodromes := []
var destination := {}:  # aérodrome d'arrivée (vide = aucun) ; le choisir trace une route directe
	set(ad):
		destination = ad
		if _route_libre:
			return
		if ad.is_empty():
			route.effacer()
		else:
			route.directe(_pos_avion(), ad, vent_dir)
var route := Route.new()
var vent_dir := 270.0  # pour choisir la piste d'arrivée (Meteo)
var creation := false  # « Créer un vol » : les touchers ajoutent des étapes
var centre_x := 0.0
var centre_y := 0.0
var _route_libre := false
var _axes := []  # voies ferrées et routes principales (carte.json de l'aperçu)
var zone := []  # zone de recherche [x, z, rayon] (missions), vide sinon
var _rafraichir := 0.0
var plein := false
var mini := false

var _fond: ImageTexture
var _image: Image  # même image (zones d'eau là où aucune tuile n'est chargée)
var _coin := Vector2.ZERO  # coin nord-ouest de la grille, coordonnées du jeu (x, z)
var _taille := Vector2.ZERO  # taille de la grille en m
var _b := 10240.0
var _tb := 4
var _px := 128
var _by_min := 0
var _relief := PackedByteArray()  # relief_max.bin : altitude maximale (int16, m) par carré de 2,56 km, toute la France
var _tuiles := {}  # Vector2i -> [ImageTexture, Image, coin Vector2] (tuiles d'aperçu chargées)
var _lues := {}  # Vector2i -> true : villes, repères et axes de la tuile déjà ajoutés (gardés ensuite)
var _voulues := {}  # Vector2i -> true : tuiles demandées ou affichées (lecture en tâche de fond)
var _taches := []
var _cles_villes := {}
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


func preparer(dossier: String, index: Dictionary, centre_x: float, centre_y: float) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police = Instruments.police_fixe()
	route.carte = self
	self.centre_x = centre_x
	self.centre_y = centre_y
	_b = float(index.bloc_m)
	_tb = int(index.tuile_blocs)
	_px = int(index.px)
	_by_min = int(index.by_min)
	_taille = Vector2(float(index.bx_max) * _b, (float(index.by_max) - _by_min) * _b)
	_coin = Vector2(float(index.x0) - centre_x, centre_y - (float(index.y0) - _by_min * _b))
	_image = Image.load_from_file(dossier + "/fond.png")
	_image.convert(Image.FORMAT_RGB8)
	_fond = ImageTexture.create_from_image(_image)
	_relief = FileAccess.get_file_as_bytes(dossier + "/relief_max.bin")
	var v = JSON.parse_string(FileAccess.get_file_as_string(dossier + "/villes.json"))
	_ranger(_lieux({"villes": v if v is Array else []}))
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


## « → Verticale Briec 3,2 NM · cap 045° · 2 min » (étape suivante, cap vrai), vide sans route.
func texte_destination(vitesse_kt: float) -> String:
	var e := route.suivante()
	if e.is_empty() or avion == null:
		return ""
	var d: float = e.p.distance_to(_pos_avion())
	var t := "→ %s %.1f NM · cap %03d°" % [e.nom, d / Route.NM, roundi(route.cap_vers(_pos_avion(), e.p)) % 360]
	if vitesse_kt > 20.0:
		t += " · %d min" % ceili(d / (vitesse_kt * 0.5144) / 60.0)
	return t


## Route d'une mission : de l'avion par les points donnés ([nom, Vector2]) jusqu'à l'aérodrome ad (tour de piste compris).
func route_mission(points: Array, ad: Dictionary) -> void:
	route.effacer()
	route.ajouter(route._nom_lieu(_pos_avion(), "Départ"), _pos_avion(), route._ad_proche(_pos_avion(), 3000.0))
	for q in points:
		route.ajouter(q[0], q[1])
	route.ajouter(ad.nom, _position_ad(ad), ad)
	route.valider(vent_dir)
	_route_libre = true
	destination = ad
	_route_libre = false


## Route faite à la main : étapes choisies sur la carte (le point de départ est l'avion).
func _ajouter_etape(p: Vector2) -> void:
	if route.points.is_empty():
		route.ajouter(route._nom_lieu(_pos_avion(), "Départ"), _pos_avion(), route._ad_proche(_pos_avion(), 3000.0))
	var proche := {}
	var dmin := 50.0
	for a in _ads:
		var d := _vers_ecran(a[1]).distance_to(p)
		if d < dmin:
			dmin = d
			proche = a[0]
	if not proche.is_empty():
		if route.points[-1].ad != proche:  # pas deux fois le même aérodrome de suite
			route.ajouter(proche.nom, _position_ad(proche), proche)
	else:
		var q := _vers_jeu(p)
		route.ajouter(route._nom_lieu(q, "Point %d" % route.points.size()), q)


func _process(delta: float) -> void:
	_rafraichir -= delta
	if plein or (mini and _rafraichir <= 0.0):  # mini-carte : 10 fois par seconde suffisent
		_rafraichir = 0.1
		queue_redraw()


func _tout_voir() -> void:
	var ecran := get_viewport_rect().size
	_echelle = minf(ecran.x, ecran.y) / 250000.0  # 250 km
	_centre = _pos_avion()


## Altitude maximale du sol (m) entre a et b, sur ~1 km de chaque côté ; 0 hors de France.
func relief_max(a: Vector2, b: Vector2) -> float:
	var cote := _b / 4.0
	var cols := roundi(_taille.x / cote)
	var lignes := roundi(_taille.y / cote)
	if _relief.size() != cols * lignes * 2:
		return 0.0
	var travers := (b - a).normalized().orthogonal() * 1000.0
	var n := ceili(a.distance_to(b) / 1000.0)
	var m := 0
	for k in n + 1:
		var c := a.lerp(b, float(k) / maxi(n, 1))
		for e in [-1.0, 0.0, 1.0]:
			var q := Vector2i(((c + travers * e - _coin) / cote).floor())
			if q.x >= 0 and q.y >= 0 and q.x < cols and q.y < lignes:
				m = maxi(m, _relief.decode_s16((q.y * cols + q.x) * 2))
	return float(m)


## Tuile d'aperçu chargée (Carte) : image détaillée du sol, villes, repères et axes.
func ajouter_tuile(t: Vector2i, dossier: String) -> void:
	_voulues[t] = true
	_taches.append(WorkerThreadPool.add_task(_lire_tuile.bind(t, dossier, not _lues.has(t))))
	_lues[t] = true


func retirer_tuile(t: Vector2i) -> void:
	_voulues.erase(t)
	_tuiles.erase(t)


func _exit_tree() -> void:
	for id in _taches:
		WorkerThreadPool.wait_for_task_completion(id)
	_taches.clear()


## En tâche de fond : image assemblée et lieux de la tuile.
func _lire_tuile(t: Vector2i, dossier: String, avec_lieux: bool) -> void:
	var n := _tb * _px
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	img.fill(Color8(44, 64, 86))
	for j in _tb:
		for i in _tb:
			var chemin := "%s/s_%d_%d.png" % [dossier, t.x * _tb + i, t.y * _tb + j]
			if FileAccess.file_exists(chemin):
				var s := Image.load_from_file(chemin)
				s.convert(Image.FORMAT_RGB8)
				img.blit_rect(s, Rect2i(0, 0, _px, _px), Vector2i(i * _px, j * _px))
	var c = JSON.parse_string(FileAccess.get_file_as_string(dossier + "/carte.json")) if avec_lieux else null
	_tuile_lue.call_deferred(t, img, _lieux(c if c is Dictionary else {}))


func _tuile_lue(t: Vector2i, img: Image, lieux: Array) -> void:
	for id in _taches.duplicate():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_taches.erase(id)
	_ranger(lieux)
	if _voulues.has(t):
		_tuiles[t] = [ImageTexture.create_from_image(img), img, _coin + Vector2(t.x * _tb, t.y * _tb - _by_min) * _b]
	queue_redraw()


## [villes, repères, axes] de Lambert 93 en coordonnées du jeu (utilisable hors du fil principal).
func _lieux(c: Dictionary) -> Array:
	var villes := []
	for v in c.get("villes", []):
		villes.append({"n": v.n, "p": v.p, "x": float(v.x) - centre_x, "z": centre_y - float(v.y), "cle": "%s|%d|%d" % [v.n, v.x, v.y]})
	var reperes := []
	for q in c.get("reperes", []):
		reperes.append({"t": q.t, "x": float(q.x) - centre_x, "z": centre_y - float(q.y)})
	var axes := []
	for ax in c.get("axes", []):
		var p := []
		for k in range(0, ax.p.size(), 2):
			p.append(float(ax.p[k]) - centre_x)
			p.append(centre_y - float(ax.p[k + 1]))
		axes.append({"t": ax.t, "p": p})
	return [villes, reperes, axes]


## Ajoute aux tableaux existants (partagés avec Missions) ; villes gardées triées par population décroissante.
func _ranger(lieux: Array) -> void:
	for v in lieux[0]:
		if not _cles_villes.has(v.cle):
			_cles_villes[v.cle] = true
			_villes.insert(_villes.bsearch_custom(v, func(a, b): return a.p > b.p, false), v)
	_reperes.append_array(lieux[1])
	_axes.append_array(lieux[2])


## Eau d'après la carte du sol (tuile chargée, sinon fond national) : couleurs mer/eau de la palette.
func eau(p: Vector2) -> bool:
	var img := _image
	var coin := _coin
	var taille := _taille
	var bx := floori((p.x - _coin.x) / _b)
	var by := floori((p.y - _coin.y) / _b) + _by_min
	var t := Vector2i(floori(float(bx) / _tb), floori(float(by) / _tb))
	if _tuiles.has(t):
		img = _tuiles[t][1]
		coin = _tuiles[t][2]
		taille = Vector2.ONE * _b * _tb
	var q := Vector2i(((p - coin) / taille) * Vector2(img.get_size()))
	if q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
		return true
	var c := img.get_pixel(q.x, q.y)
	return c.b > c.r * 1.6 and c.b > c.g * 1.2 and c.b < 0.5


## Seulement la partie visible de l'image (rognée au cadre r).
func _image_rognee(tex: Texture2D, coin: Vector2, taille: Vector2, r: Rect2) -> void:
	var haut_gauche := _vers_ecran(coin)
	var cadre := Rect2(haut_gauche, taille * _echelle)
	var visible := cadre.intersection(r)
	if visible.has_area():
		var px := Vector2(tex.get_width(), tex.get_height()) / cadre.size
		draw_texture_rect_region(tex, visible, Rect2((visible.position - haut_gauche) * px, visible.size * px))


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
			_echelle = clampf(_echelle * f, 0.0008, 0.25)
			_centre = point - (milieu - size / 2) / _echelle
		elif _doigts.size() == 1:
			_centre -= (e.position - avant) / _echelle
		if e.position.distance_to(_depart_doigt) > 15.0:
			_bouge = true
		_doigts[e.index] = e.position
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_echelle = clampf(_echelle * (1.25 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8), 0.0008, 0.25)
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
					creation = false
				"creer":
					creation = true
					destination = {}
				"retirer":
					route.retirer()
					if route.points.size() == 1:
						route.points.clear()
				"valider":
					creation = false
					route.valider(vent_dir)
					_route_libre = true
					destination = route.points[-1].ad if route.points.size() >= 2 else {}
					_route_libre = false
					if route.points.size() < 2:
						route.effacer()
			return
	if creation:
		_ajouter_etape(p)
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
	_image_rognee(_fond, _coin, _taille, r)
	for t in _tuiles.values():
		_image_rognee(t[0], t[2], Vector2.ONE * _b * _tb, r)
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
	var seuil := 100000 if m_par_px > 600.0 else 40000 if m_par_px > 300.0 else 15000 if m_par_px > 150.0 else 3000 if m_par_px > 60.0 else 800 if m_par_px > 25.0 else 0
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
		_dessiner_route(r, pa)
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


## Route : étapes faites en gris, à venir en orange, tour de piste en bleu ; pointillés de l'avion à l'étape suivante.
## En création : étapes choisies, numérotées.
func _dessiner_route(r: Rect2, pa: Vector2) -> void:
	if zone.size() == 3:  # zone de recherche : cercle hachuré, sans la position exacte du bateau
		var c := _vers_ecran(Vector2(zone[0], zone[1]))
		var rr := _vers_ecran(Vector2(zone[0] + zone[2], zone[1])).x - c.x
		draw_circle(c, rr, Color(1.0, 0.45, 0.1, 0.18))
		draw_arc(c, rr, 0.0, TAU, 48, Color(1.0, 0.45, 0.1), 2.0)
	var liste: Array = route.points if creation else route.etapes
	var pts := []
	for e in liste:
		pts.append(_vers_ecran(e.p))
	for k in range(1, pts.size()):
		var c := ORANGE
		if not creation and k < route.actuelle:
			c = Color(0.6, 0.6, 0.6, 0.7)
		elif not creation and liste[k].circuit:
			c = Color(0.45, 0.8, 1.0)
		draw_line(pts[k - 1], pts[k], c, 3.0 if plein else 2.0)
	for k in pts.size():
		if r.has_point(pts[k]):
			draw_circle(pts[k], 6.0 if plein else 4.0, ORANGE if creation or k >= route.actuelle else Color(0.6, 0.6, 0.6))
			if plein and (creation or not liste[k].circuit):
				var t: String = "%d %s" % [k, liste[k].nom] if creation else liste[k].nom
				draw_string_outline(_police, pts[k] + Vector2(10, 22), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, 4, Color(0, 0, 0, 0.8))
				draw_string(_police, pts[k] + Vector2(10, 22), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ORANGE)
	var e := route.suivante()
	if not creation and not e.is_empty():
		var pd := _vers_ecran(e.p)
		if not plein:  # mini-carte : le trait s'arrête au bord (avion au centre)
			pd = pa + (pd - pa).limit_length(minf(r.size.x, r.size.y) / 2 - 4)
		draw_dashed_line(pa, pd, ORANGE, 2.0, 8.0)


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
	var bas := size.y - 76 if l >= 1100 else size.y - 350  # écran étroit : au-dessus de la légende
	var w := minf(760.0, l - 28)
	var x0 := l - 14 - w
	if creation:
		_boutons["retirer"] = Rect2(x0, bas, w * 0.42 - 8, 56)
		_boutons["effacer"] = Rect2(x0 + w * 0.42, bas, w * 0.26 - 8, 56)
		_boutons["valider"] = Rect2(x0 + w * 0.68, bas, w * 0.32, 56)
	else:
		_boutons["creer"] = Rect2(l - 14 - w * 0.4, bas, w * 0.4, 56)
		if route.active():
			_boutons["effacer"] = Rect2(x0 + w * 0.15, bas, w * 0.42, 56)
	for nom in _boutons:
		var b: Rect2 = _boutons[nom]
		draw_rect(b, FOND)
		draw_rect(b, BORD, false, 2.0)
		var t: String = {"fermer": "Fermer", "centrer": "Centrer", "effacer": "Effacer" if creation else "Effacer la route",
			"creer": "Créer un vol", "retirer": "Retirer la dernière", "valider": "Valider"}[nom]
		var a := Instruments.ajuste(_police, t, 21, b.size.x - 12.0)
		draw_string(_police, b.position + Vector2(0, b.size.y / 2 + 8), a[0], HORIZONTAL_ALIGNMENT_CENTER, b.size.x, a[1], TEXTE)
	var info := texte_destination(avion.get("mesures").vitesse_kt if avion and avion.get("mesures") else 0.0)
	if creation:
		info = "Touchez un aérodrome ou un point du sol : étape %d" % maxi(route.points.size(), 1)
	elif info == "":
		info = "Touchez un aérodrome (route directe) ou « Créer un vol »"
	var y := 84.0 if size.x < 1000 else 14.0  # écran étroit : sous les boutons
	draw_rect(Rect2(14, y, minf(760, size.x - 28), 56), FOND)
	var a := Instruments.ajuste(_police, info, 21, minf(740, size.x - 56))
	draw_string(_police, Vector2(28, y + 36), a[0], HORIZONTAL_ALIGNMENT_LEFT, -1, a[1], TEXTE)


## Légende des symboles (plein écran, en bas à gauche).
func _legende() -> void:
	var lignes := [["aerodrome", "Aérodrome (piste)"], ["ville", "Ville, bourg"], ["phare", "Phare"], ["eolienne", "Éolienne"],
		["antenne", "Antenne, cheminée"], ["chateau_eau", "Château d'eau"], ["clocher", "Clocher (zoom fort)"], ["avion", "Avion"], ["trajet", "Route (bleu : tour de piste)"]]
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
