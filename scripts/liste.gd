class_name Liste
extends Control
## Panneau de choix plein écran (départ, sauvegardes) : un titre, des lignes à toucher, « Fermer ».
## `ouvrir(titre, lignes, rappel)` : rappel(index) quand une ligne est touchée. Défilement au doigt si la liste est longue.

const FOND := Color(0.07, 0.08, 0.11, 0.95)
const BORD := Color(0.32, 0.35, 0.42)
const TEXTE := Color(0.95, 0.93, 0.86)
const PALE := Color(0.6, 0.62, 0.66)
const ORANGE := Color(1.0, 0.72, 0.25)

var ouvert := false
var _titre := ""
var _lignes := []  # [texte principal, détail]
var _rappel: Callable
var _cases := []
var _fermer := Rect2()
var _defile := 0.0
var _appui := Vector2.ZERO
var _glisse := false
var _police: Font


var _appui_ici := false  # le doigt s'est posé alors que la liste était ouverte

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police = Instruments.police_fixe()


func ouvrir(titre: String, lignes: Array, rappel: Callable) -> void:
	_titre = titre
	_lignes = lignes
	_rappel = rappel
	_defile = 0.0
	ouvert = true
	_appui_ici = false
	queue_redraw()


func fermer() -> void:
	ouvert = false
	queue_redraw()


func _input(e: InputEvent) -> void:
	if not ouvert:
		return
	if e is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if e.pressed:
			_appui = e.position
			_glisse = false
			_appui_ici = true
			return
		if _glisse or not _appui_ici:  # doigt posé avant l'ouverture (bouton qui a ouvert la liste)
			return
		_appui_ici = false
		if _fermer.has_point(e.position):
			fermer()
			return
		for i in _cases.size():
			if _cases[i].has_point(e.position):
				fermer()
				_rappel.call(i)
				return
	elif e is InputEventScreenDrag:
		get_viewport().set_input_as_handled()
		if e.position.distance_to(_appui) > 15.0:
			_glisse = true
		_defile = clampf(_defile - e.relative.y, 0.0, maxf(0.0, _lignes.size() * 84.0 - (size.y - 120.0)))
		queue_redraw()


func _draw() -> void:
	if not ouvert:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.6))
	var l := minf(760.0, size.x - 28)
	var x := (size.x - l) / 2
	_fermer = Rect2(x + l - 160, 14, 160, 56)
	_cadre(Rect2(x, 14, l - 170, 56))
	draw_string(_police, Vector2(x + 14, 50), Instruments.ajuste(_police, _titre, 22, l - 190)[0], HORIZONTAL_ALIGNMENT_LEFT, -1, Instruments.ajuste(_police, _titre, 22, l - 190)[1], ORANGE)
	_cadre(_fermer)
	draw_string(_police, _fermer.position + Vector2(0, 36), "Fermer", HORIZONTAL_ALIGNMENT_CENTER, 160, 21, TEXTE)
	_cases.clear()
	var y := 84.0 - _defile
	for ligne in _lignes:
		var r := Rect2(x, y, l, 76)
		_cases.append(r if y > 70.0 else Rect2())
		if y > 70.0 and y < size.y:
			_cadre(r)
			draw_string(_police, Vector2(x + 14, y + 32), Instruments.ajuste(_police, ligne[0], 21, l - 28)[0], HORIZONTAL_ALIGNMENT_LEFT, -1, Instruments.ajuste(_police, ligne[0], 21, l - 28)[1], TEXTE)
			draw_string(_police, Vector2(x + 14, y + 60), Instruments.ajuste(_police, ligne[1], 17, l - 28)[0], HORIZONTAL_ALIGNMENT_LEFT, -1, Instruments.ajuste(_police, ligne[1], 17, l - 28)[1], PALE)
		y += 84.0


func _cadre(r: Rect2) -> void:
	draw_rect(r, FOND)
	draw_rect(r, BORD, false, 2.0)
