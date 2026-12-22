class_name Carnet
extends Control
## Carnet de route (menu) : une carte par branche de la route — cap, distance, temps, altitude, repères croisés,
## consigne du tour de piste. Branche en cours en orange, faites en gris. Glisser pour faire défiler.

const FOND := Color(0.07, 0.08, 0.11, 0.95)
const BORD := Color(0.32, 0.35, 0.42)
const TEXTE := Color(0.95, 0.93, 0.86)
const PALE := Color(0.65, 0.66, 0.7)
const ORANGE := Color(1.0, 0.72, 0.25)
const BLEU := Color(0.55, 0.8, 1.0)

var route: Route
var vitesse_kt := 100.0  # vitesse de croisière de l'avion (temps estimés)
var ouvert := false
var _defile := 0.0
var _doigt := -1
var _avant := Vector2.ZERO
var _bouge := 0.0
var _police: Font
var _branches := []  # calculées à l'ouverture (la recherche des repères est coûteuse)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police = Instruments.police_fixe()


func ouvrir(oui: bool) -> void:
	ouvert = oui
	_defile = 0.0
	if oui and route:
		_branches = route.branches(vitesse_kt)
	queue_redraw()


func _input(e: InputEvent) -> void:
	if not ouvert:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			_doigt = e.index
			_avant = e.position
			_bouge = 0.0
		elif e.index == _doigt:
			_doigt = -1
			if _bouge < 15.0 and _fermer().has_point(e.position):
				ouvrir(false)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag and e.index == _doigt:
		_defile = maxf(0.0, _defile - (e.position.y - _avant.y))
		_bouge += e.position.distance_to(_avant)
		_avant = e.position
		queue_redraw()
		get_viewport().set_input_as_handled()


func _fermer() -> Rect2:
	return Rect2(size.x - 190, 20, 170, 56)


func _draw() -> void:
	if not ouvert:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
	var l := minf(820.0, size.x - 40)
	var x := (size.x - l) / 2
	var y := 96.0 - _defile
	var b := _branches
	if b.is_empty():
		_texte(Vector2(x, 140), "Pas de route : choisissez une destination ou « Créer un vol » sur la Carte.", 21, TEXTE)
	var total_nm := 0.0
	var total_min := 0
	for br in b:
		total_nm += br.nm
		total_min += br.min
		var lignes: int = 2 + br.reperes.size() + (1 if br.annonce != "" and br.circuit else 0)
		var h: float = 22.0 + lignes * 30.0
		if y + h > 80 and y < size.y:
			var en_cours: bool = br.numero == route.actuelle
			draw_rect(Rect2(x, y, l, h), FOND)
			draw_rect(Rect2(x, y, l, h), ORANGE if en_cours else BORD, false, 3.0 if en_cours else 2.0)
			var c := PALE if br.faite else (BLEU if br.circuit else TEXTE)
			_texte(Vector2(x + 16, y + 34), "%d. %s → %s" % [br.numero, br.de, br.vers], 22, ORANGE if en_cours else c)
			_texte(Vector2(x + 16, y + 64), "cap %03d° · %.1f NM · %d min · %d ft" % [br.cap, br.nm, br.min, br.alt_ft], 20, c)
			var yy := y + 94
			if br.annonce != "" and br.circuit:
				_texte(Vector2(x + 16, yy), br.annonce, 18, BLEU if not br.faite else PALE)
				yy += 30
			for r in br.reperes:
				_texte(Vector2(x + 32, yy), "· " + r, 18, PALE if br.faite else TEXTE)
				yy += 30
		y += h + 10
	draw_rect(Rect2(0, 0, size.x, 86), Color(0.05, 0.06, 0.08, 0.97))
	_texte(Vector2(x, 56), "Carnet de route" + (" · %.0f NM · %d min" % [total_nm, total_min] if not b.is_empty() else ""), 26, ORANGE)
	var f := _fermer()
	draw_rect(f, FOND)
	draw_rect(f, BORD, false, 2.0)
	draw_string(_police, f.position + Vector2(0, 36), "Fermer", HORIZONTAL_ALIGNMENT_CENTER, f.size.x, 21, TEXTE)


func _texte(p: Vector2, t: String, taille: int, c: Color) -> void:
	var a := Instruments.ajuste(_police, t, taille, size.x - p.x - 24.0)
	draw_string(_police, p, a[0], HORIZONTAL_ALIGNMENT_LEFT, -1, a[1], c)
