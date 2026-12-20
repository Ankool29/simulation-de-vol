class_name Commandes
extends Control
## Commandes tactiles multi-doigts dessinées à la main : manche (gauche), gaz (droite), palonnier, freins,
## trim, volets, boutons de vue. Écrit dans avion.commandes ; émet `action` pour les boutons à bascule.

signal action(nom: String)  # "vue", "libre", "recommencer", "heure", "meteo", "depart", "volets", "carte", "mini"

const CRANS_VOLETS := [0.0, 0.333, 0.666, 1.0]
const TEXTES_VOLETS := ["Volets 0°", "Volets 10°", "Volets 20°", "Volets 30°"]

var avion: Avion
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
var _trim_texte := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police = Instruments.police_fixe()
	resized.connect(_disposer)
	_disposer()


func _disposer() -> void:
	var t := size
	if t.y > t.x:
		_disposer_portrait(t)
		return
	_trim_texte = Vector2(40, t.y - 440)
	_manche_rayon = 120.0
	_manche_centre = Vector2(190, t.y - 190)
	_zones = {
		"manche": Rect2(_manche_centre - Vector2(160, 160), Vector2(320, 320)),
		"trim_haut": Rect2(40, t.y - 430, 120, 60), "trim_bas": Rect2(220, t.y - 430, 120, 60),
		"gaz": Rect2(t.x - 150, t.y - 470, 110, 400),
		"pal_g": Rect2(390, t.y - 210, 110, 70), "freins": Rect2(t.x / 2 - 70, t.y - 210, 140, 70),
		"pal_d": Rect2(t.x - 500, t.y - 210, 110, 70),
		"volets": Rect2(t.x - 660, 14, 170, 56), "vue": Rect2(t.x - 480, 14, 90, 56),
		"libre": Rect2(t.x - 380, 14, 110, 56), "recommencer": Rect2(t.x - 260, 14, 240, 56),
		"heure": Rect2(t.x - 500, 80, 230, 50), "meteo": Rect2(t.x - 260, 80, 240, 50),
		"depart": Rect2(t.x - 780, 80, 270, 50),
		"carte": Rect2(t.x - 800, 14, 130, 56), "mini": Rect2(t.x - 1010, 80, 220, 50),
		"missions": Rect2(t.x - 990, 14, 180, 56),
	}
	queue_redraw()


## Portrait (720 px de large) : boutons en trois rangées sous la ligne d'info, commandes au-dessus des instruments.
func _disposer_portrait(t: Vector2) -> void:
	_manche_centre = Vector2(145, t.y - 320)
	_manche_rayon = 110.0
	_trim_texte = Vector2(20, t.y - 570)
	var l := (t.x - 40) / 3.0
	var col := func(c: int) -> float: return 20 + c * l
	_zones = {
		"manche": Rect2(_manche_centre - Vector2(130, 130), Vector2(260, 260)),
		"trim_haut": Rect2(20, t.y - 560, 110, 56), "trim_bas": Rect2(150, t.y - 560, 110, 56),
		"gaz": Rect2(t.x - 115, t.y - 560, 100, 380),
		"pal_g": Rect2(t.x - 445, t.y - 235, 90, 64), "freins": Rect2(t.x - 345, t.y - 235, 120, 64),
		"pal_d": Rect2(t.x - 215, t.y - 235, 90, 64),
		"volets": Rect2(col.call(0), 126, l - 8, 54), "vue": Rect2(col.call(1), 126, l - 8, 54), "libre": Rect2(col.call(2), 126, l - 8, 54),
		"recommencer": Rect2(col.call(0), 186, l - 8, 54), "carte": Rect2(col.call(1), 186, l - 8, 54), "mini": Rect2(col.call(2), 186, l - 8, 54),
		"depart": Rect2(col.call(0), 246, l - 8, 54), "heure": Rect2(col.call(1), 246, l - 8, 54), "meteo": Rect2(col.call(2), 246, l - 8, 54),
		"missions": Rect2(col.call(0), 306, l - 8, 54),
	}
	queue_redraw()


func _visible(nom: String) -> bool:
	return nom in ["libre", "heure", "meteo", "carte"] or not mode_libre


func _input(e: InputEvent) -> void:
	if avion == null or bloque:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			for nom in _zones:
				if _visible(nom) and _zones[nom].has_point(e.position):
					_doigts[e.index] = nom
					_appuyer(nom, e.position)
					get_viewport().set_input_as_handled()
					break
		elif _doigts.has(e.index):
			_relacher(_doigts[e.index])
			_doigts.erase(e.index)
			get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag and _doigts.has(e.index):
		_glisser(_doigts[e.index], e.position)
		get_viewport().set_input_as_handled()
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
		"vue", "libre", "recommencer", "heure", "meteo", "depart", "carte", "mini", "missions":
			if nom == "recommencer":
				_cran_volets = 0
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
			"carte": "Carte", "missions": "Missions", "mini": "Mini-carte " + ("oui" if mini else "non")}[nom]
		draw_string(police, r.position + Vector2(0, r.size.y / 2 + 8), texte, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 21, texte_c)
	if mode_libre:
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
