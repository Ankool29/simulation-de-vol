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


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police = Instruments.police_fixe()
	resized.connect(_disposer)
	_disposer()


func _disposer() -> void:
	var t := size
	var portrait := t.y > t.x
	var barre_y := t.y - 196  # rangée de boutons juste au-dessus de la bande d'instruments
	if portrait:
		_manche_centre = Vector2(145, t.y - 420)
		_manche_rayon = 110.0
		_trim_texte = Vector2(20, t.y - 650)
		_zones = {
			"manche": Rect2(_manche_centre - Vector2(130, 130), Vector2(260, 260)),
			"trim_haut": Rect2(20, t.y - 640, 110, 56), "trim_bas": Rect2(150, t.y - 640, 110, 56),
			"gaz": Rect2(t.x - 115, t.y - 620, 100, 360), "volets": Rect2(t.x - 175, t.y - 712, 160, 56), "train": Rect2(t.x - 175, t.y - 776, 160, 56),
			"pal_g": Rect2(t.x - 445, t.y - 300, 90, 64), "freins": Rect2(t.x - 345, t.y - 300, 120, 64),
			"pal_d": Rect2(t.x - 215, t.y - 300, 90, 64),
		}
		_barre(Rect2(10, barre_y, t.x - 20, 58))
	else:
		_manche_centre = Vector2(190, t.y - 230)
		_manche_rayon = 120.0
		_trim_texte = Vector2(390, t.y - 358)
		_zones = {
			"manche": Rect2(_manche_centre - Vector2(160, 160), Vector2(320, 320)),
			"trim_haut": Rect2(390, t.y - 350, 120, 60), "trim_bas": Rect2(520, t.y - 350, 120, 60),
			"gaz": Rect2(t.x - 150, t.y - 470, 110, 400), "volets": Rect2(t.x - 210, t.y - 560, 190, 56), "train": Rect2(t.x - 210, t.y - 624, 190, 56),
			"pal_g": Rect2(390, t.y - 276, 110, 64), "freins": Rect2(t.x / 2 - 70, t.y - 276, 140, 64),
			"pal_d": Rect2(t.x - 500, t.y - 276, 110, 64),
		}
		_barre(Rect2(390, barre_y, t.x - 390 - 175, 58))
	# menu : panneau centré
	var cols := 1 if MENU.size() * 66 + 100 < t.y else 2  # paysage : deux colonnes
	var l := minf(560.0, (t.x - 40) / cols - 10)
	var par_col := ceili(MENU.size() / float(cols))
	var y := maxf(40.0, (t.y - par_col * 66) / 2)
	var x0 := (t.x - cols * l - (cols - 1) * 16) / 2
	for k in MENU.size():
		_zones[MENU[k]] = Rect2(x0 + (k / par_col) * (l + 16), y + (k % par_col) * 66, l, 58)
	queue_redraw()


## Rangée Menu · Vue · Carte · Libre · Masquer.
func _barre(r: Rect2) -> void:
	var noms := ["menu", "vue", "carte", "libre", "masquer"]
	var l := r.size.x / noms.size()
	for k in noms.size():
		_zones[noms[k]] = Rect2(r.position.x + k * l + 3, r.position.y, l - 6, r.size.y)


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
					_appuyer(nom, e.position)
					get_viewport().set_input_as_handled()
					pris = true
					break
			if not pris and camera and not menu_ouvert:
				camera.toucher(e)
		elif _doigts.has(e.index):
			_relacher(_doigts[e.index])
			_doigts.erase(e.index)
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
		var a := Instruments.ajuste(police, texte, 21, r.size.x - 12.0)
		draw_string(police, r.position + Vector2(0, r.size.y / 2 + 8), a[0], HORIZONTAL_ALIGNMENT_CENTER, r.size.x, a[1], texte_c)
	if mode_libre or menu_ouvert:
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
	draw_string(police, g.position + Vector2(0, -10), "GAZ %d%%" % roundi(avion.commandes.gaz * 100), HORIZONTAL_ALIGNMENT_CENTER, g.size.x, 22, texte_c)
	draw_string(police, _trim_texte, "TRIM %+d" % roundi(-avion.commandes.trim * 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, texte_c)
