class_name Commandes
extends Control
## Commandes tactiles multi-doigts dessinées à la main : manche (gauche), gaz (droite), palonnier, freins,
## trim, volets, boutons de vue. Écrit dans avion.commandes ; émet `action` pour les boutons à bascule.

signal action(nom: String)  # "vue", "libre", "recommencer", "heure", "meteo", "depart", "volets", "carte", "mini"

const CRANS_VOLETS := [0.0, 0.333, 0.666, 1.0]
const TEXTES_VOLETS := ["Volets 0°", "Volets 10°", "Volets 20°", "Volets 30°"]

var avion: Avion
var camera: CameraAvion  # reçoit les touchers hors des commandes (orbite, double toucher)
var mode_libre := false
var heure := "réelle"
var meteo := "réelle"
var depart := ""
var mini := false
var bloque := false  # carte plein écran ouverte : les commandes ne réagissent plus
var _police: Font

var _zones := {}  # nom -> Rect2
var _doigts := {}  # index -> nom de zone
var _manche_centre := Vector2.ZERO
var _manche_rayon := 120.0
var _manche_pos := Vector2.ZERO  # décalage du doigt, en pixels
var _cran_volets := 0
var menu_ouvert := false
var masque := false  # « Masquer » : seulement instruments et commandes de vol
var fps := false
var qualite_auto := true
var etiquette := FileAccess.get_file_as_string("user://etiquette.txt") != "0"  # étiquette de l'étape dans le décor
var son := FileAccess.get_file_as_string("user://son.txt") != "0"
var vibration := FileAccess.get_file_as_string("user://vibration.txt") != "0"
var pilotage := ""  # nom du niveau d'aide (affiché dans le menu)
const MENU := ["missions", "carnet", "carnet_vol", "depart", "heure", "meteo", "recommencer", "sauver", "reprendre", "avion", "mini", "livree", "pilotage", "etiquette", "son", "vibration", "fps", "qualite", "fermer_menu"]
const VOL := ["manche", "trim_haut", "trim_bas", "gaz", "volets", "train", "pal_g", "freins", "pal_d"]
var _trim_texte := Vector2.ZERO
# boutons de vol en icônes ; leur nom s'affiche à l'appui long, et sous l'icône pendant la première minute de la première partie
const ICONES := {"menu": ["Menu", "Menu"], "vue": ["Vue", "Changer de vue"], "carte": ["Carte", "Carte"],
	"libre": ["Libre", "Caméra libre"], "masquer": ["Masquer", "Masquer les commandes"], "trim_haut": ["Piquer", "Trim : piquer"],
	"trim_bas": ["Cabrer", "Trim : cabrer"], "pal_g": ["Gauche", "Palonnier gauche"], "pal_d": ["Droite", "Palonnier droit"],
	"freins": ["Freins", "Freins"], "volets": ["Volets", "Volets"], "train": ["Train", "Train"]}
var _appui_temps := {}  # index du doigt -> heure de l'appui (ms)
var _noms_jusqu_a := 0.0  # première partie : noms affichés sous les icônes jusqu'à cette heure (s)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not FileAccess.file_exists("user://icones_vues.txt"):
		_noms_jusqu_a = Time.get_ticks_msec() / 1000.0 + 60.0
		var f := FileAccess.open("user://icones_vues.txt", FileAccess.WRITE)
		if f:
			f.store_string("1")
	_police = Instruments.police_fixe()
	resized.connect(_disposer)
	_disposer()


func _process(_delta: float) -> void:
	if not _appui_temps.is_empty() or Time.get_ticks_msec() / 1000.0 < _noms_jusqu_a + 1.0:
		queue_redraw()  # nom à l'appui long, noms de la première minute


func _disposer() -> void:
	var t := size
	var portrait := t.y > t.x
	var barre_y := t.y - 186  # rangée de boutons juste au-dessus de la bande d'instruments
	const C := 56.0  # boutons icônes : petits carrés groupés (le décor reste dégagé)
	const P := 62.0
	if portrait:
		_manche_centre = Vector2(150, t.y - 420)
		_manche_rayon = 100.0
		_trim_texte = Vector2(_manche_centre.x - P + 3, _manche_centre.y - _manche_rayon - 94)
		_zones = {
			"manche": Rect2(_manche_centre - Vector2.ONE * (_manche_rayon + 25), Vector2.ONE * (2 * _manche_rayon + 50)),
			"trim_haut": Rect2(_manche_centre.x - P + 3, _manche_centre.y - _manche_rayon - 86, C, C),
			"trim_bas": Rect2(_manche_centre.x + 3, _manche_centre.y - _manche_rayon - 86, C, C),
			"gaz": Rect2(t.x - 95, t.y - 600, 76, 310), "volets": Rect2(t.x - 95, t.y - 690, 76, C), "train": Rect2(t.x - 95, t.y - 754, 76, C),
			"pal_g": Rect2(_manche_centre.x - 1.5 * P + 3, _manche_centre.y + _manche_rayon + 28, C, C),
			"freins": Rect2(_manche_centre.x - 0.5 * P + 3, _manche_centre.y + _manche_rayon + 28, C, C),
			"pal_d": Rect2(_manche_centre.x + 0.5 * P + 3, _manche_centre.y + _manche_rayon + 28, C, C),
		}
		_barre(Vector2(14, barre_y))
	else:
		_manche_centre = Vector2(170, t.y - 230)
		_manche_rayon = 90.0
		_trim_texte = Vector2(_manche_centre.x - P + 3, _manche_centre.y - _manche_rayon - 94)
		_zones = {
			"manche": Rect2(_manche_centre - Vector2.ONE * (_manche_rayon + 25), Vector2.ONE * (2 * _manche_rayon + 50)),
			"trim_haut": Rect2(_manche_centre.x - P + 3, _manche_centre.y - _manche_rayon - 86, C, C),
			"trim_bas": Rect2(_manche_centre.x + 3, _manche_centre.y - _manche_rayon - 86, C, C),
			"gaz": Rect2(t.x - 100, t.y - 380, 76, 310), "volets": Rect2(t.x - 100, t.y - 470, 76, C), "train": Rect2(t.x - 100, t.y - 534, 76, C),
			"pal_g": Rect2(_manche_centre.x - 1.5 * P + 3, _manche_centre.y + _manche_rayon + 28, C, C),
			"freins": Rect2(_manche_centre.x - 0.5 * P + 3, _manche_centre.y + _manche_rayon + 28, C, C),
			"pal_d": Rect2(_manche_centre.x + 0.5 * P + 3, _manche_centre.y + _manche_rayon + 28, C, C),
		}
		_barre(Vector2(390, barre_y))
	# menu : panneau centré
	var cols := 1 if MENU.size() * 66 + 100 < t.y else 2  # paysage : deux colonnes
	var l := minf(560.0, (t.x - 40) / cols - 10)
	var par_col := ceili(MENU.size() / float(cols))
	var y := maxf(40.0, (t.y - par_col * 66) / 2)
	var x0 := (t.x - cols * l - (cols - 1) * 16) / 2
	for k in MENU.size():
		_zones[MENU[k]] = Rect2(x0 + (k / par_col) * (l + 16), y + (k % par_col) * 66, l, 58)
	queue_redraw()


## Rangée Menu · Vue · Carte · Libre · Masquer : petits carrés à partir de p.
func _barre(p: Vector2) -> void:
	var noms := ["menu", "vue", "carte", "libre", "masquer"]
	for k in noms.size():
		_zones[noms[k]] = Rect2(p.x + k * 62.0, p.y, 56.0, 56.0)


func _visible(nom: String) -> bool:
	if nom == "train" and (avion == null or not avion.bimoteur):
		return false
	if menu_ouvert:
		return nom in MENU
	if nom in MENU:
		return false
	if masque:
		return nom == "masquer" or (nom in VOL and not mode_libre)
	if nom in ["menu", "carte", "libre", "masquer"]:
		return true
	return not mode_libre


func _input(e: InputEvent) -> void:
	if avion == null or bloque:
		return
	if e is InputEventScreenTouch:
		if e.pressed and menu_ouvert and not _zones.values().any(func(r): return r.has_point(e.position)):
			menu_ouvert = false  # toucher hors du menu : fermeture
			get_viewport().set_input_as_handled()
		elif e.pressed:
			var pris := false
			for nom in _zones:
				if _visible(nom) and _zones[nom].has_point(e.position):
					_doigts[e.index] = nom
					_appui_temps[e.index] = Time.get_ticks_msec()
					_appuyer(nom, e.position)
					get_viewport().set_input_as_handled()
					pris = true
					break
			if not pris and camera and not menu_ouvert:
				camera.toucher(e)
		elif _doigts.has(e.index):
			_relacher(_doigts[e.index])
			_doigts.erase(e.index)
			_appui_temps.erase(e.index)
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif camera:
			camera.toucher(e)
	elif e is InputEventScreenDrag:
		if _doigts.has(e.index):
			_glisser(_doigts[e.index], e.position)
			get_viewport().set_input_as_handled()
		elif camera:
			camera.toucher(e)
	queue_redraw()


func _appuyer(nom: String, p: Vector2) -> void:
	match nom:
		"manche", "gaz":
			_glisser(nom, p)
		"pal_g":
			avion.commandes.palonnier = -1.0
		"pal_d":
			avion.commandes.palonnier = 1.0
		"freins":
			avion.commandes.freins = 1.0
		"trim_haut":
			avion.commandes.trim = clampf(avion.commandes.trim - 0.05, -1.0, 1.0)
		"trim_bas":
			avion.commandes.trim = clampf(avion.commandes.trim + 0.05, -1.0, 1.0)
		"volets":
			_cran_volets = (_cran_volets + 1) % CRANS_VOLETS.size()
			avion.commandes.volets = CRANS_VOLETS[_cran_volets]
			action.emit("volets")
		"menu", "fermer_menu":
			menu_ouvert = nom == "menu"
		"masquer":
			masque = not masque
			action.emit(nom)
		"fps":
			fps = not fps
		"qualite":
			qualite_auto = not qualite_auto
			action.emit(nom)
		"etiquette", "son", "vibration":
			set(nom, not get(nom))
			var f := FileAccess.open("user://%s.txt" % nom, FileAccess.WRITE)
			if f:
				f.store_string("1" if get(nom) else "0")
			action.emit(nom)
		"train":
			avion.commandes.train = 0.0 if avion.commandes.train > 0.5 else 1.0
		"vue", "libre", "recommencer", "heure", "meteo", "depart", "carte", "mini", "missions", "livree", "sauver", "reprendre", "avion", "carnet", "pilotage", "carnet_vol":
			if nom == "recommencer":
				_cran_volets = 0
			menu_ouvert = false
			action.emit(nom)


func _relacher(nom: String) -> void:
	match nom:
		"manche":  # le manche revient au neutre
			_manche_pos = Vector2.ZERO
			avion.commandes.manche_x = 0.0
			avion.commandes.manche_y = 0.0
		"pal_g", "pal_d":
			avion.commandes.palonnier = 0.0
		"freins":
			avion.commandes.freins = 0.0


func _glisser(nom: String, p: Vector2) -> void:
	if nom == "manche":
		_manche_pos = (p - _manche_centre).limit_length(_manche_rayon)
		var v := _manche_pos / _manche_rayon
		avion.commandes.manche_x = v.x
		avion.commandes.manche_y = -v.y  # tirer vers soi (doigt vers le bas, y écran positif) = cabrer = profondeur négative
	elif nom == "gaz":
		var r: Rect2 = _zones.gaz
		avion.commandes.gaz = clampf(1.0 - (p.y - r.position.y - 20) / (r.size.y - 40), 0.0, 1.0)


## Pictogrammes des boutons de vol, tracés en code (style pixel : traits épais, formes simples).
func _icone(nom: String, r: Rect2, c: Color) -> void:
	var o := r.get_center()
	var k := minf(r.size.x, r.size.y) * 0.32  # demi-taille de l'icône
	var e := maxf(2.0, k * 0.16)  # épaisseur des traits
	match nom:
		"menu":
			for dy in [-0.6, 0.0, 0.6]:
				draw_line(o + Vector2(-k, dy * k), o + Vector2(k, dy * k), c, e)
		"vue":  # appareil photo
			draw_rect(Rect2(o + Vector2(-k, -k * 0.6), Vector2(2 * k, 1.3 * k)), c, false, e)
			draw_arc(o + Vector2(0, 0.05 * k), k * 0.4, 0, TAU, 16, c, e)
			draw_rect(Rect2(o + Vector2(-k * 0.4, -k * 0.85), Vector2(k * 0.6, k * 0.25)), c)
		"carte":  # carte pliée en trois
			var p := PackedVector2Array([o + Vector2(-k, -0.7 * k), o + Vector2(-k / 3, -k), o + Vector2(k / 3, -0.7 * k), o + Vector2(k, -k),
				o + Vector2(k, 0.7 * k), o + Vector2(k / 3, k), o + Vector2(-k / 3, 0.7 * k), o + Vector2(-k, k), o + Vector2(-k, -0.7 * k)])
			draw_polyline(p, c, e)
			draw_line(o + Vector2(-k / 3, -k), o + Vector2(-k / 3, 0.7 * k), c, e * 0.7)
			draw_line(o + Vector2(k / 3, -0.7 * k), o + Vector2(k / 3, k), c, e * 0.7)
		"libre":
			if mode_libre:  # retour à l'avion : petit avion vu de dessus
				draw_line(o + Vector2(0, -k), o + Vector2(0, k), c, e * 1.4)
				draw_line(o + Vector2(-k, -0.15 * k), o + Vector2(k, -0.15 * k), c, e * 1.4)
				draw_line(o + Vector2(-0.45 * k, 0.8 * k), o + Vector2(0.45 * k, 0.8 * k), c, e)
			else:  # quatre flèches : se déplacer librement
				for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
					var b: Vector2 = o + d * k
					draw_line(o + d * 0.25 * k, b, c, e)
					draw_line(b, b - d * 0.35 * k + d.orthogonal() * 0.3 * k, c, e)
					draw_line(b, b - d * 0.35 * k - d.orthogonal() * 0.3 * k, c, e)
		"masquer":  # œil (barré quand les commandes sont visibles)
			draw_arc(o + Vector2(0, 0.55 * k), 1.1 * k, deg_to_rad(-150), deg_to_rad(-30), 12, c, e)
			draw_arc(o - Vector2(0, 0.55 * k), 1.1 * k, deg_to_rad(30), deg_to_rad(150), 12, c, e)
			draw_circle(o, 0.28 * k, c)
			if not masque:
				draw_line(o + Vector2(-k, k * 0.8), o + Vector2(k, -k * 0.8), c, e)
		"trim_haut", "trim_bas":  # molette de trim et sens
			draw_rect(Rect2(o + Vector2(-0.35 * k, -k), Vector2(0.7 * k, 2 * k)), c, false, e)
			for dy in [-0.5, 0.0, 0.5]:
				draw_line(o + Vector2(-0.35 * k, dy * k), o + Vector2(0.35 * k, dy * k), c, e * 0.6)
			var s := -1.0 if nom == "trim_haut" else 1.0
			var t := o + Vector2(0.85 * k, s * 0.6 * k)
			draw_colored_polygon(PackedVector2Array([t + Vector2(0, s * 0.4 * k), t + Vector2(-0.3 * k, -s * 0.2 * k), t + Vector2(0.3 * k, -s * 0.2 * k)]), c)
		"pal_g", "pal_d":
			var s := -1.0 if nom == "pal_g" else 1.0
			draw_colored_polygon(PackedVector2Array([o + Vector2(s * k, 0), o + Vector2(-s * 0.4 * k, -0.8 * k), o + Vector2(-s * 0.4 * k, 0.8 * k)]), c)
		"freins":  # roue entre deux mâchoires
			draw_arc(o, 0.55 * k, 0, TAU, 16, c, e)
			draw_arc(o, 0.95 * k, deg_to_rad(120), deg_to_rad(240), 8, c, e)
			draw_arc(o, 0.95 * k, deg_to_rad(-60), deg_to_rad(60), 8, c, e)
		"volets":  # profil d'aile et volet braqué selon le cran
			var angle := deg_to_rad(float(CRANS_VOLETS[_cran_volets]) * 40.0)
			var a := o + Vector2(-k, -0.2 * k)
			var b := o + Vector2(0.3 * k, -0.2 * k)
			draw_line(a, b, c, e * 1.6)
			draw_line(b, b + Vector2(cos(angle), sin(angle)) * 0.7 * k, Color(1.0, 0.72, 0.25), e * 1.6)
			draw_string(_police, r.position + Vector2(0, r.size.y - 6), TEXTES_VOLETS[_cran_volets].replace("Volets ", ""), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 15, c)
		"train":  # roue et flèche (vert sorti, gris rentré)
			var sorti: bool = avion.commandes.train > 0.5
			var col := Color(0.45, 0.85, 0.4) if sorti else Color(0.65, 0.66, 0.7)
			draw_arc(o + Vector2(-0.25 * k, 0.35 * k), 0.5 * k, 0, TAU, 14, col, e)
			draw_line(o + Vector2(-0.25 * k, -k), o + Vector2(-0.25 * k, -0.15 * k), col, e)
			var s := 1.0 if sorti else -1.0
			var t := o + Vector2(0.75 * k, 0)
			draw_line(t - Vector2(0, s * 0.7 * k), t + Vector2(0, s * 0.5 * k), col, e)
			draw_colored_polygon(PackedVector2Array([t + Vector2(0, s * 0.8 * k), t + Vector2(-0.3 * k, s * 0.35 * k), t + Vector2(0.3 * k, s * 0.35 * k)]), col)


func _draw() -> void:
	if avion == null:
		return
	var police := _police
	var fond := Color(0.07, 0.08, 0.11, 0.6)
	var bord := Color(0.32, 0.35, 0.42)
	var texte_c := Color(0.92, 0.9, 0.84)
	if menu_ouvert:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.5))
		fond = Color(0.07, 0.08, 0.11, 0.95)
	for nom in _zones:
		if not _visible(nom) or nom in ["manche", "gaz"]:
			continue
		var r: Rect2 = _zones[nom]
		var actif: bool = nom in _doigts.values()
		draw_rect(r, Color(0.35, 0.3, 0.15, 0.8) if actif else fond)
		draw_rect(r, bord, false, 2.0)
		var texte: String = {"trim_haut": "Trim ▲", "trim_bas": "Trim ▼", "pal_g": "◀", "pal_d": "▶", "freins": "Freins",
			"volets": TEXTES_VOLETS[_cran_volets], "vue": "Vue", "libre": "Avion" if mode_libre else "Libre",
			"recommencer": "Recommencer", "heure": "Heure " + heure, "meteo": "Météo " + meteo, "depart": "Départ " + depart,
			"carte": "Carte", "missions": "Missions", "mini": "Mini-carte " + ("oui" if mini else "non"),
			"menu": "Menu", "masquer": "Afficher" if masque else "Masquer", "fps": "Images/s " + ("oui" if fps else "non"),
			"qualite": "Qualité auto " + ("oui" if qualite_auto else "non"),
			"fermer_menu": "Fermer", "carnet": "Carnet de route", "carnet_vol": "Carnet de vol", "etiquette": "Étiquette décor " + ("oui" if etiquette else "non"),
			"pilotage": "Pilotage " + pilotage, "son": "Son " + ("oui" if son else "non"), "vibration": "Vibrations " + ("oui" if vibration else "non"), "livree": "Livrée", "sauver": "Sauvegarder", "reprendre": "Reprendre", "avion": "Changer d'avion",
			"train": "Train " + ("sorti" if avion and avion.commandes.train > 0.5 else "rentré")}[nom]
		if ICONES.has(nom) and not menu_ouvert:
			var noms: bool = Time.get_ticks_msec() / 1000.0 < _noms_jusqu_a and nom != "volets"
			_icone(nom, Rect2(r.position, r.size - Vector2(0, 14)) if noms else r, texte_c)
			if noms:  # première minute : nom court dans le bas du bouton
				draw_string(police, r.position + Vector2(0, r.size.y - 5), ICONES[nom][0], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, texte_c)
			continue
		var a := Instruments.ajuste(police, texte, 21, r.size.x - 12.0)
		draw_string(police, r.position + Vector2(0, r.size.y / 2 + 8), a[0], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, a[1], texte_c)
	for i in _appui_temps:  # appui long : nom du bouton dans une bulle
		if Time.get_ticks_msec() - int(_appui_temps[i]) > 450 and _doigts.has(i) and ICONES.has(_doigts[i]) and not menu_ouvert:
			var r: Rect2 = _zones[_doigts[i]]
			var t: String = ICONES[_doigts[i]][1]
			var w := police.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 24
			var b := Rect2(clampf(r.get_center().x - w / 2, 4, size.x - w - 4), r.position.y - 46, w, 38)
			draw_rect(b, Color(0.07, 0.08, 0.11, 0.95))
			draw_rect(b, Color(1.0, 0.72, 0.25), false, 2.0)
			draw_string(police, b.position + Vector2(12, 26), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, texte_c)
	if mode_libre or menu_ouvert or not _zones.has("gaz"):  # zones pas encore calculées à la première image
		return
	draw_circle(_manche_centre, _manche_rayon + 20, fond)
	draw_arc(_manche_centre, _manche_rayon + 20, 0, TAU, 48, bord, 2.0)
	draw_line(_manche_centre - Vector2(_manche_rayon, 0), _manche_centre + Vector2(_manche_rayon, 0), Color(1, 1, 1, 0.3), 1.0)
	draw_line(_manche_centre - Vector2(0, _manche_rayon), _manche_centre + Vector2(0, _manche_rayon), Color(1, 1, 1, 0.3), 1.0)
	draw_circle(_manche_centre + _manche_pos, 42, Color(1.0, 0.72, 0.25, 0.8))
	var g: Rect2 = _zones.gaz
	draw_rect(g, fond)
	draw_rect(g, bord, false, 2.0)
	var y: float = g.position.y + 20 + (1.0 - avion.commandes.gaz) * (g.size.y - 40)
	draw_rect(Rect2(g.position.x + 8, y - 16, g.size.x - 16, 32), Color(0.9, 0.2, 0.15, 0.9))
	var tg := Instruments.ajuste(police, "GAZ %d%%" % roundi(avion.commandes.gaz * 100), 20, g.size.x + 20.0)
	draw_string(police, g.position + Vector2(-10, -10), tg[0], HORIZONTAL_ALIGNMENT_CENTER, g.size.x + 20.0, tg[1], texte_c)
	draw_string(police, _trim_texte, "TRIM %+d" % roundi(-avion.commandes.trim * 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, texte_c)
