class_name Missions
extends Control
## Missions entre aérodromes du Finistère : liste proposée au sol (bouton Missions), mission en cours,
## note de l'atterrissage et paiement. Argent et aérodrome courant sauvegardés dans user://partie.json.

signal annonce(texte: String, duree: float)
signal arrivee(oaci: String)  # mission réussie : on repartira de cet aérodrome

const PARTIE := "user://partie.json"
const FOND := Color(0.07, 0.08, 0.11, 0.92)
const BORD := Color(0.32, 0.35, 0.42)
const TEXTE := Color(0.95, 0.93, 0.86)
const PALE := Color(0.6, 0.62, 0.66)
const ORANGE := Color(1.0, 0.72, 0.25)
const VERT := Color(0.45, 0.85, 0.4)
const MOTIFS := ["Attraper un ferry", "Rendez-vous médical", "Mariage", "Réunion de travail", "Week-end en famille",
		"Retour de vacances", "Concert", "Match de foot"]
const KG_LBS := 2.2046

var avion: Avion
var carte: CarteNav
var aerodromes := []
var centre := Vector2.ZERO  # Carte.centre_x / centre_y (Lambert 93)
var reperes := []  # repères de carte.json (vol photo)
var ouvert := false
var argent := 0
var en_cours := {}  # mission acceptée (vide = aucune)

var _proposees := []
var _ici := {}  # aérodrome où l'avion est posé
var _temps := 0.0
var _toucher := {}  # premier toucher sur la piste de destination : {v, ecart}
var _rebond := false
var _dernier_toucher := -10.0
var _photo_faite := false
var _au_sol_prec := true
var _pos_prec := Vector2.ZERO
var _boutons := {}  # nom -> Rect2
var _cartes := []  # Rect2 des missions proposées
var _police: Font
var _rng := RandomNumberGenerator.new()


static func partie() -> Dictionary:
	var t := FileAccess.get_file_as_string(PARTIE)
	var d = JSON.parse_string(t) if t != "" else null
	return d if d is Dictionary else {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police = Instruments.police_fixe()
	argent = int(partie().get("argent", 0))
	_rng.randomize()
	avion.touche.connect(_touche)
	avion.message.connect(func(t: String) -> void:
		if t.begins_with("Crash") and not en_cours.is_empty():
			_echec("Mission échouée : l'avion s'est écrasé."))


func ouvrir(oui: bool) -> void:
	ouvert = oui
	if oui:
		_ici = _aerodrome_proche()
		if en_cours.is_empty() and not _ici.is_empty():
			_proposer()
	queue_redraw()


## Suite de la ligne de destination : « reste 12 min » (+ photo à prendre).
func texte() -> String:
	if en_cours.is_empty():
		return ""
	var reste := (float(en_cours.delai_min) * 60.0 - _temps) / 60.0
	var t := ("reste %d min" % ceili(reste)) if reste > 0 else "retard %d min" % ceili(-reste)
	if en_cours.type == "photo":
		t += " · photo " + ("faite" if _photo_faite else "à prendre")
	return t


func _process(delta: float) -> void:
	if ouvert:
		queue_redraw()
	if en_cours.is_empty() or avion.gele:
		return
	_temps += delta
	var m := avion.mesures
	if not m.au_sol and _au_sol_prec and _temps - _dernier_toucher < 2.5 and m.vitesse_kt > 25.0:
		_rebond = true
	_au_sol_prec = m.au_sol
	var p := Vector2(avion.global_position.x, avion.global_position.z)
	var arret := p.distance_to(_pos_prec) / maxf(delta, 0.001) < 1.5  # vitesse sol (l'anémomètre lit le vent)
	_pos_prec = p
	if en_cours.type == "photo" and not _photo_faite and p.distance_to(en_cours.repere) < 500.0:
		_photo_faite = true
		annonce.emit("Photo prise : %s" % en_cours.repere_nom, 2.5)
	if m.au_sol and arret and not _toucher.is_empty() and _sur_piste(p, en_cours.dest) >= 0.0:
		_terminer()


func _touche(v: float) -> void:
	_dernier_toucher = _temps
	if en_cours.is_empty() or not _toucher.is_empty():
		return
	var e := _sur_piste(Vector2(avion.global_position.x, avion.global_position.z), en_cours.dest)
	if e >= 0.0:
		_toucher = {"v": v, "ecart": e}


## Écart à l'axe (m) si p est sur une piste de l'aérodrome, sinon -1.
func _sur_piste(p: Vector2, ad: Dictionary) -> float:
	for piste in ad.pistes:
		var a := Geo.vers_jeu(piste.a[0], piste.a[1], centre.x, centre.y)
		var b := Geo.vers_jeu(piste.b[0], piste.b[1], centre.x, centre.y)
		var ab := b - a
		var t := (p - a).dot(ab) / ab.length_squared()
		var ecart := absf((p - a).cross(ab)) / ab.length()
		if t > -0.05 and t < 1.05 and ecart < float(piste.get("largeur_m", 30)) / 2.0 + 8.0:
			return ecart
	return -1.0


func _aerodrome_proche() -> Dictionary:
	if not avion.mesures.au_sol:
		return {}
	var p := Vector2(avion.global_position.x, avion.global_position.z)
	for ad in aerodromes:
		if ad.pistes.size() > 0 and _sur_piste(p, ad) >= 0.0 or Geo.vers_jeu(ad.lat, ad.lon, centre.x, centre.y).distance_to(p) < 1500.0:
			return ad
	return {}


func _proposer() -> void:
	_proposees.clear()
	var depart := Geo.vers_jeu(_ici.lat, _ici.lon, centre.x, centre.y)
	var dests := aerodromes.filter(func(a): return a.oaci != _ici.oaci and a.pistes.size() > 0 and a.pistes[0].longueur_m >= 600)
	dests = dests.filter(func(a): return Geo.vers_jeu(a.lat, a.lon, centre.x, centre.y).distance_to(depart) < 130000.0)  # étapes de 130 km au plus
	var phares := reperes.filter(func(r): return r.t in ["phare", "eolienne", "chateau_eau"] and Vector2(r.x, r.z).distance_to(depart) < 30000.0)
	for k in 4:
		var dest: Dictionary = dests[_rng.randi() % dests.size()]
		var d := Geo.vers_jeu(dest.lat, dest.lon, centre.x, centre.y).distance_to(depart) / 1000.0
		var croisiere := 150.0 if avion.bimoteur else 95.0
		var m := {"dest": dest, "km": d, "delai_min": ceili(d / (croisiere * 1.852) * 60.0 * 1.3 + 6.0)}
		var tirage := _rng.randf()
		if tirage < 0.5:
			var n := _rng.randi_range(1, int(avion._reglages.get("passagers_max", 3)))
			m.merge({"type": "passagers", "n": n, "motif": MOTIFS[_rng.randi() % MOTIFS.size()],
					"titre": "%d passager%s → %s" % [n, "s" if n > 1 else "", dest.nom], "paie": roundi(120 + d * 11 + n * 45)})
		elif tirage < 0.8 or phares.is_empty():
			var kg := _rng.randi_range(2, 12) * 10
			m.merge({"type": "colis", "kg": kg, "motif": "Colis de %d kg" % kg,
					"titre": "Colis %d kg → %s" % [kg, dest.nom], "paie": roundi(100 + d * 10 + kg * 1.5)})
		else:
			var r: Dictionary = phares[_rng.randi() % phares.size()]
			var nom: String = {"phare": "le phare", "eolienne": "les éoliennes", "chateau_eau": "le château d'eau"}[r.t]
			m.merge({"type": "photo", "repere": Vector2(r.x, r.z), "repere_nom": nom,
					"motif": "Photographier %s (passer à moins de 500 m), puis se poser" % nom,
					"titre": "Photo → %s" % dest.nom, "paie": roundi(200 + d * 12)})
			m.delai_min += 10
		if avion.bimoteur:
			m.paie = roundi(m.paie * 1.3)
		_proposees.append(m)


func _accepter(m: Dictionary) -> void:
	en_cours = m
	_temps = 0.0
	_toucher = {}
	_rebond = false
	_photo_faite = false
	_au_sol_prec = true
	var pax := int(m.get("n", 0))
	var p := 80.0 * KG_LBS
	var bagages := float(m.get("kg", 0)) * KG_LBS
	avion.charger([p if pax >= 3 else 0.0, p if pax >= 1 else 0.0, p if pax >= 2 else 0.0, minf(bagages + maxf(pax - 3, 0) * p, 400.0)]
			if m.type != "colis" else [0.0, maxf(bagages - 120.0, 0.0), 0.0, minf(bagages, 120.0)])
	carte.destination = m.dest
	ouvrir(false)
	annonce.emit("Mission acceptée : %s (%d min)" % [m.titre, m.delai_min], 3.0)


func _echec(texte: String) -> void:
	en_cours = {}
	carte.destination = {}
	avion.charger()
	annonce.emit(texte, 4.0)


func _terminer() -> void:
	if en_cours.type == "photo" and not _photo_faite:
		_echec("Mission échouée : la photo n'a pas été prise.")
		return
	var v := absf(float(_toucher.v))
	var note := "très doux" if v < 200 else "correct" if v < 400 else "ferme" if v < 700 else "dur"
	var facteur: float = {"très doux": 1.15, "correct": 1.0, "ferme": 0.85, "dur": 0.5}[note]
	var details := ["atterrissage %s (%d ft/min)" % [note, roundi(v)]]
	if float(_toucher.ecart) > 8.0:
		facteur -= 0.1
		details.append("hors de l'axe (%d m)" % roundi(_toucher.ecart))
	if _rebond:
		facteur -= 0.15
		details.append("rebond")
	var retard := (_temps / 60.0) - float(en_cours.delai_min)
	if retard <= 0.0:
		facteur += 0.2
		details.append("à l'heure")
	else:
		facteur -= minf(retard * 0.02, 0.5)
		details.append("%d min de retard" % ceili(retard))
	var paie := maxi(roundi(float(en_cours.paie) * maxf(facteur, 0.1)), 0)
	argent += paie
	var dest: Dictionary = en_cours.dest
	en_cours = {}
	carte.destination = {}
	avion.charger()
	var f := FileAccess.open(PARTIE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"argent": argent, "aerodrome": dest.oaci}))
	arrivee.emit(dest.oaci)
	annonce.emit("Mission réussie : +%d € (%s). Total %d €" % [paie, ", ".join(details), argent], 7.0)


func _input(e: InputEvent) -> void:
	if not ouvert or not (e is InputEventScreenTouch):
		return
	get_viewport().set_input_as_handled()
	if e.pressed:
		return
	for nom in _boutons:
		if _boutons[nom].has_point(e.position):
			if nom == "fermer":
				ouvrir(false)
			elif nom == "abandonner":
				_echec("Mission abandonnée.")
				ouvrir(false)
			return
	if en_cours.is_empty():
		for i in _cartes.size():
			if _cartes[i].has_point(e.position):
				_accepter(_proposees[i])
				return


func _draw() -> void:
	if not ouvert:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55))
	var l := minf(760.0, size.x - 28)
	var x := (size.x - l) / 2
	_boutons = {"fermer": Rect2(x + l - 160, 14, 160, 56)}
	_cartes.clear()
	_cadre(Rect2(x, 14, l - 170, 56))
	_texte(Vector2(x + 14, 50), "Missions · %d €" % argent, 24, ORANGE)
	var y := 90.0
	if not en_cours.is_empty():
		_cadre(Rect2(x, y, l, 130))
		_texte(Vector2(x + 14, y + 34), "En cours : " + en_cours.titre, 22, TEXTE)
		_texte(Vector2(x + 14, y + 66), en_cours.motif, 18, PALE)
		_texte(Vector2(x + 14, y + 98), texte(), 18, VERT)
		_boutons["abandonner"] = Rect2(x + l - 220, y + 140, 220, 56)
	elif _ici.is_empty():
		_cadre(Rect2(x, y, l, 80))
		_texte(Vector2(x + 14, y + 48), "Posez-vous sur un aérodrome pour voir les missions.", 20, TEXTE)
	else:
		_texte(Vector2(x + 4, y + 20), "Depuis %s — touchez une mission pour l'accepter" % _ici.nom, 18, PALE)
		y += 34
		for m in _proposees:
			var r := Rect2(x, y, l, 104)
			_cartes.append(r)
			_cadre(r)
			_texte(Vector2(x + 14, y + 34), m.titre, 22, TEXTE)
			draw_string(_police, Vector2(x, y + 34), "%d €" % m.paie, HORIZONTAL_ALIGNMENT_RIGHT, l - 14, 22, ORANGE)
			_texte(Vector2(x + 14, y + 64), m.motif, 18, PALE)
			_texte(Vector2(x + 14, y + 92), "%d km · %s · délai %d min" % [roundi(m.km), m.dest.oaci, m.delai_min], 18, VERT)
			y += 116
	for nom in _boutons:
		var b: Rect2 = _boutons[nom]
		_cadre(b)
		draw_string(_police, b.position + Vector2(0, b.size.y / 2 + 8), {"fermer": "Fermer", "abandonner": "Abandonner"}[nom],
				HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 21, TEXTE)


func _cadre(r: Rect2) -> void:
	draw_rect(r, FOND)
	draw_rect(r, BORD, false, 2.0)


func _texte(p: Vector2, t: String, taille: int, c: Color) -> void:
	draw_string(_police, p, t, HORIZONTAL_ALIGNMENT_LEFT, -1, taille, c)


## Mission en cours pour une sauvegarde (aérodrome par son code, repère en tableau).
func etat() -> Dictionary:
	if en_cours.is_empty():
		return {}
	var m := en_cours.duplicate()
	m.dest = en_cours.dest.oaci
	if m.has("repere"):
		m.repere = [m.repere.x, m.repere.y]
	return {"mission": m, "temps": _temps, "photo": _photo_faite}


func restaurer(d: Dictionary) -> void:
	en_cours = {}
	carte.destination = {}
	if d.is_empty():
		return
	var m: Dictionary = d.mission.duplicate()
	var code := str(m.dest)
	m.dest = {}
	for ad in aerodromes:
		if ad.oaci == code:
			m.dest = ad
	if m.dest.is_empty():
		return
	if m.has("repere"):
		m.repere = Vector2(m.repere[0], m.repere[1])
	en_cours = m
	_temps = float(d.temps)
	_photo_faite = bool(d.photo)
	_toucher = {}
	_rebond = false
	carte.destination = m.dest
