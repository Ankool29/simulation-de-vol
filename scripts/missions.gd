class_name Missions
extends Control
## Missions entre aérodromes de Bretagne : liste proposée au sol (bouton Missions), mission en cours, note (1 à 3 étoiles)
## et paiement. Types : passagers, colis, photo, baptême, îles, évacuation sanitaire, recherche en mer, banderole,
## courrier de nuit, école (tours de piste), rallye. Argent, aérodrome, carnet de vol et records dans user://partie.json.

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
var reperes := []  # repères de carte.json (vol photo, baptême, rallye)
var mer: Mer  # recherche en mer : eau et côtes
var monde: Node  # où poser le bateau à retrouver (le monde 3D)
var historique := false  # panneau « Carnet de vol » au lieu de la liste des missions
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
var _passes := 0  # points de la mission déjà survolés, dans l'ordre
var _inconfort := 0.0  # baptême : secondes de virage serré ou de descente brutale
var _hors := 0.0  # banderole : secondes hors altitude ou trop vite
var _vu := 0.0  # recherche : secondes passées au-dessus du bateau
var _notes := []  # école : vario de chaque toucher sur la piste
var _bavard := 0.0  # baptême : pause entre deux remarques des passagers
var _bateau: Node3D
var _appui_ici := false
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
	_appui_ici = false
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
	match en_cours.type:
		"photo":
			t += " · photo " + ("faite" if _photo_faite else "à prendre")
		"rallye":
			t = "chrono %d:%02d · point %d/%d" % [int(_temps) / 60, int(_temps) % 60, mini(_passes + 1, en_cours.points.size()), en_cours.points.size()]
		"bapteme", "banderole":
			t += " · site %d/%d" % [_passes, en_cours.points.size()]
		"recherche":
			t += " · bateau " + ("repéré" if _vu >= 3.0 else "à trouver")
		"ecole":
			t = "toucher %d/3" % _notes.size()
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
	_suivre(p, m, delta)
	var fini: bool = not _toucher.is_empty() if en_cours.type != "ecole" else _notes.size() >= 3
	if m.au_sol and arret and fini and _sur_piste(p, en_cours.dest) >= 0.0:
		_terminer()


## Points à survoler dans l'ordre et consignes propres à chaque type.
func _suivre(p: Vector2, m: Dictionary, delta: float) -> void:
	var points: Array = en_cours.get("points", [])
	var agl: float = m.hauteur_sol_ft
	if _passes < points.size() and en_cours.type in ["bapteme", "rallye", "banderole"]:
		var q: Array = points[_passes]
		if p.distance_to(Vector2(q[1], q[2])) < float(en_cours.get("rayon", 800.0)):
			_passes += 1
			var dire: String = {"bapteme": "« %s ! Magnifique. »", "rallye": "Point %s passé", "banderole": "%s : vu depuis la plage"}[en_cours.type]
			annonce.emit(dire % q[0] + (" (%d:%02d)" % [int(_temps) / 60, int(_temps) % 60] if en_cours.type == "rallye" else ""), 2.5)
	match en_cours.type:
		"bapteme":
			_bavard -= delta
			var serre: bool = absf(rad_to_deg(avion.roulis)) > 30.0
			var brutal: bool = not m.au_sol and m.vario_ftmin < -1000.0
			if serre or brutal or m.decrochage:
				_inconfort += delta
				if _bavard <= 0.0:
					_bavard = 15.0
					annonce.emit("« Pas si serré, s'il vous plaît… »" if serre else "« Mon estomac ! »", 2.5)
		"banderole":
			if _passes >= 1 and _passes < points.size() and not m.au_sol:
				if agl < 500.0 or agl > 1000.0 or m.vitesse_kt > float(en_cours.vmax):
					_hors += delta
					if _bavard <= 0.0:
						_bavard = 10.0
						annonce.emit("Banderole : rester entre 500 et 1 000 ft, %d kt au plus" % int(en_cours.vmax), 2.5)
			_bavard -= delta
		"recherche":
			if _vu < 3.0 and _bateau and not m.au_sol:
				var b := Vector2(_bateau.position.x, _bateau.position.z)
				if p.distance_to(b) < 350.0 and agl < 1000.0:
					_vu += delta
					if _vu >= 3.0:
						annonce.emit("Bateau repéré ! Position transmise aux secours. Retour à %s" % en_cours.dest.nom, 4.0)


func _touche(v: float) -> void:
	_dernier_toucher = _temps
	if en_cours.is_empty():
		return
	var e := _sur_piste(Vector2(avion.global_position.x, avion.global_position.z), en_cours.dest)
	if e < 0.0:
		return
	if en_cours.type == "ecole":
		_notes.append(absf(v))
		annonce.emit("Toucher %d/3 : %d ft/min%s" % [_notes.size(), roundi(absf(v)), "" if _notes.size() >= 3 else " — remettez les gaz"], 3.0)
		_toucher = {"v": v, "ecart": e}
	elif _toucher.is_empty():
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
	var depart := _pos(_ici)
	var dests := aerodromes.filter(func(a): return a.oaci != _ici.oaci and a.pistes.size() > 0 and a.pistes[0].longueur_m >= 600)
	dests = dests.filter(func(a): return _pos(a).distance_to(depart) < 130000.0)  # étapes de 130 km au plus
	var iles := dests.filter(func(a): return a.oaci in ["LFEC", "LFEA"])
	var sites := reperes.filter(func(r): return r.t in ["phare", "eolienne", "chateau_eau"] and Vector2(r.x, r.z).distance_to(depart) < 30000.0)
	var nuit := Ambiance.nuit_globale > 0.5
	var types := ["passagers", "passagers", "colis", "evasan", "ecole"]
	if not sites.is_empty():
		types += ["photo", "bapteme", "rallye"]
	if not iles.is_empty():
		types.append("iles")
	if mer and sites.any(func(r): return r.t == "phare"):
		types += ["recherche", "banderole"]
	if nuit:
		types += ["nuit", "nuit"]
	var vus := {}
	var essais := 0
	while _proposees.size() < 5 and essais < 40:
		essais += 1
		var t: String = types[_rng.randi() % types.size()]
		if vus.get(t, 0) >= (2 if t == "passagers" else 1):
			continue
		var m := _creer(t, depart, dests, iles, sites)
		if m.is_empty():
			continue
		vus[t] = vus.get(t, 0) + 1
		if avion.bimoteur:
			m.paie = roundi(m.paie * 1.3)
		_proposees.append(m)


func _pos(ad: Dictionary) -> Vector2:
	return Geo.vers_jeu(ad.lat, ad.lon, centre.x, centre.y)


func _nom_site(r: Dictionary) -> String:
	var v := carte.route._ville_proche(Vector2(r.x, r.z), 4000.0, 0)
	var n: String = {"phare": "Phare", "eolienne": "Éoliennes", "chateau_eau": "Château d'eau", "ville": ""}.get(r.t, "Site")
	return (n + (" de " if n != "" else "") + v.n) if not v.is_empty() else n


## Une mission du type demandé depuis l'aérodrome courant (vide si impossible ici).
func _creer(t: String, depart: Vector2, dests: Array, iles: Array, sites: Array) -> Dictionary:
	var croisiere := 150.0 if avion.bimoteur else 95.0
	var dest: Dictionary = (iles if t == "iles" else dests)[_rng.randi() % maxi((iles if t == "iles" else dests).size(), 1)] if not dests.is_empty() else {}
	if t in ["bapteme", "ecole", "rallye", "recherche", "banderole"]:
		dest = _ici
	if dest.is_empty():
		return {}
	var d := _pos(dest).distance_to(depart) / 1000.0
	var m := {"type": t, "dest": dest, "km": d, "points": [], "delai_min": ceili(d / (croisiere * 1.852) * 60.0 * 1.3 + 6.0)}
	match t:
		"passagers", "iles", "nuit":
			var n := _rng.randi_range(1, int(avion._reglages.get("passagers_max", 3)))
			var motif: String = "Courrier postal de nuit" if t == "nuit" else MOTIFS[_rng.randi() % MOTIFS.size()]
			if t == "nuit":
				n = 0
				m.kg = _rng.randi_range(4, 12) * 10
			m.merge({"n": n, "motif": motif + (" — île, piste courte, prime si vent de travers" if t == "iles" else ""),
				"titre": ("Courrier → %s" if t == "nuit" else ("%d passager%s → %%s" % [n, "s" if n > 1 else ""])) % dest.nom,
				"paie": roundi((120 + d * 11 + n * 45) * (1.6 if t == "nuit" else 1.25 if t == "iles" else 1.0))})
		"colis":
			var kg := _rng.randi_range(2, 12) * 10
			m.merge({"kg": kg, "motif": "Colis de %d kg" % kg, "titre": "Colis %d kg → %s" % [kg, dest.nom], "paie": roundi(100 + d * 10 + kg * 1.5)})
		"evasan":
			m.merge({"n": 1, "motif": "Évacuation sanitaire : partez tout de suite, posé très doux obligatoire",
				"titre": "Évasan → %s" % dest.nom, "paie": roundi(300 + d * 15)})
			m.delai_min = ceili(d / (croisiere * 1.852) * 60.0 * 1.1 + 4.0)
		"photo":
			var r: Dictionary = sites[_rng.randi() % sites.size()]
			var nom: String = {"phare": "le phare", "eolienne": "les éoliennes", "chateau_eau": "le château d'eau"}[r.t]
			m.merge({"repere": Vector2(r.x, r.z), "repere_nom": nom, "motif": "Photographier %s (passer à moins de 500 m), puis se poser" % nom,
				"titre": "Photo → %s" % dest.nom, "paie": roundi(200 + d * 12)})
			m.points = [[_nom_site(r), r.x, r.z]]
			m.delai_min += 10
		"bapteme", "rallye":
			var choix := sites.duplicate()
			choix.shuffle()
			var n := mini(choix.size(), 3 if t == "bapteme" else _rng.randi_range(3, 5))
			if n < 2:
				return {}
			for r in choix.slice(0, n):
				m.points.append([_nom_site(r), r.x, r.z])
			var long := _longueur(depart, m.points) / 1000.0
			m.km = long
			m.delai_min = ceili(long / (croisiere * 1.852) * 60.0 * 1.4 + 8.0)
			if t == "bapteme":
				m.merge({"n": mini(2, int(avion._reglages.get("passagers_max", 3))), "titre": "Baptême de l'air · %d sites" % n,
					"motif": "Survolez les sites en douceur (≤ 30° d'inclinaison), retour à %s" % _ici.nom, "paie": roundi(150 + long * 8), "rayon": 900.0})
			else:
				var cle := _cle_rallye(m.points)
				var record = partie().get("records", {}).get(cle)
				m.merge({"cle": cle, "titre": "Rallye · %d points" % n, "rayon": 926.0, "paie": roundi(180 + long * 9),
					"motif": "Points à survoler dans l'ordre (< 0,5 NM), chronométré" + (" — record %d:%02d" % [int(record) / 60, int(record) % 60] if record != null else "")})
		"banderole":
			var phares := sites.filter(func(r): return r.t == "phare")
			phares.sort_custom(func(a, b): return Vector2(a.x, a.z).distance_to(depart) < Vector2(b.x, b.z).distance_to(depart))
			var a: Dictionary = phares[0]
			var b: Dictionary = phares[1] if phares.size() > 1 and Vector2(phares[1].x, phares[1].z).distance_to(Vector2(a.x, a.z)) < 20000.0 else {}
			m.points = [[_nom_site(a), a.x, a.z]]
			if not b.is_empty():
				m.points.append([_nom_site(b), b.x, b.z])
			else:  # un seul phare : aller-retour le long de la côte
				var c := _cote_pres(Vector2(a.x, a.z), 6000.0)
				if c == Vector2.INF:
					return {}
				m.points.append(["Côte", c.x, c.y])
			var long := _longueur(depart, m.points) / 1000.0
			m.merge({"km": long, "vmax": 120.0 if avion.bimoteur else 80.0, "rayon": 1000.0, "titre": "Banderole publicitaire",
				"motif": "Longer la côte entre 500 et 1 000 ft, %d kt au plus" % (120 if avion.bimoteur else 80), "paie": roundi(160 + long * 9)})
			m.delai_min = ceili(long / 70.0 * 60.0 * 1.4 + 8.0)
		"recherche":
			var phares := sites.filter(func(r): return r.t == "phare")
			var r: Dictionary = phares[_rng.randi() % phares.size()]
			var b := _cote_pres(Vector2(r.x, r.z), 5000.0)
			if b == Vector2.INF:
				return {}
			var zone := b + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(500.0, 2000.0)
			m.merge({"bateau": [b.x, b.y], "zone": [zone.x, zone.y, 3000.0], "titre": "Recherche en mer",
				"motif": "Bateau en difficulté près de %s : le trouver et le survoler à moins de 1 000 ft" % _nom_site(r), "paie": roundi(260 + d * 10)})
			m.points = [["Zone de recherche", zone.x, zone.y]]
			m.km = depart.distance_to(zone) / 1000.0 * 2.0
			m.paie = roundi(260 + m.km * 10)
			m.delai_min = ceili(m.km / (croisiere * 1.852) * 60.0 * 1.3 + 15.0)
		"ecole":
			m.merge({"titre": "École : 3 tours de piste", "motif": "3 posés-décollés à %s, circuit à 1 000 ft, chaque toucher noté" % _ici.nom,
				"paie": 180, "km": 0.0})
			m.delai_min = 25
	return m


func _longueur(depart: Vector2, points: Array) -> float:
	var l := 0.0
	var prec := depart
	for q in points:
		l += prec.distance_to(Vector2(q[1], q[2]))
		prec = Vector2(q[1], q[2])
	return l + prec.distance_to(depart)


## Clé du record en Lambert 93 : ne dépend pas de l'origine du jeu, qui change avec le départ.
func _cle_rallye(points: Array) -> String:
	return _ici.oaci + ":" + ",".join(points.map(func(q): return "%d_%d" % [roundi(centre.x + q[1]) / 100, roundi(centre.y - q[2]) / 100]))


## Point de mer près de p (à moins de r), le long d'une côte ; Vector2.INF si aucun.
func _cote_pres(p: Vector2, r: float) -> Vector2:
	for k in 40:
		var q := p + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(800.0, r)
		if mer._eau(q) and mer._pres_cote(q, 1500.0):
			return q
	return Vector2.INF


func _accepter(m: Dictionary) -> void:
	en_cours = m
	_temps = 0.0
	_toucher = {}
	_rebond = false
	_photo_faite = false
	_au_sol_prec = true
	_passes = 0
	_inconfort = 0.0
	_hors = 0.0
	_vu = 0.0
	_notes = []
	_bavard = 0.0
	var pax := int(m.get("n", 0))
	var p := 80.0 * KG_LBS
	var bagages := float(m.get("kg", 0)) * KG_LBS
	avion.charger([p if pax >= 3 else 0.0, p if pax >= 1 else 0.0, p if pax >= 2 else 0.0, minf(bagages + maxf(pax - 3, 0) * p, 400.0)]
			if m.type != "colis" else [0.0, maxf(bagages - 120.0, 0.0), 0.0, minf(bagages, 120.0)])
	_preparer_route(m)
	ouvrir(false)
	annonce.emit("Mission acceptée : %s (%d min)" % [m.titre, m.delai_min], 3.0)


## Route du carnet, zone de recherche sur la carte et bateau à retrouver.
func _preparer_route(m: Dictionary) -> void:
	if m.points.is_empty() and m.dest != _ici:
		carte.destination = m.dest
	else:
		carte.route_mission(m.points.map(func(q): return [q[0], Vector2(q[1], q[2])]), m.dest)
	carte.zone = m.get("zone", [])
	if _bateau:
		_bateau.queue_free()
		_bateau = null
	if m.has("bateau") and monde:
		_bateau = Node3D.new()
		var coque := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.0, 1.2, 9.0)
		coque.mesh = bm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.45, 0.1)
		mat.emission_enabled = true
		mat.emission = Color(0.6, 0.2, 0.0)
		coque.material_override = mat
		_bateau.add_child(coque)
		var mat2 := StandardMaterial3D.new()
		mat2.albedo_color = Color(0.9, 0.9, 0.85)
		var mat_m := MeshInstance3D.new()
		var mm := BoxMesh.new()
		mm.size = Vector3(0.2, 7.0, 0.2)
		mat_m.mesh = mm
		mat_m.position = Vector3(0, 3.5, 0)
		mat_m.rotation_degrees.z = 25.0  # démâté : mât penché
		mat_m.material_override = mat2
		_bateau.add_child(mat_m)
		monde.add_child(_bateau)
		_bateau.position = Vector3(m.bateau[0], 0.5, m.bateau[1])
		_bateau.rotation.y = _rng.randf() * TAU


func _echec(texte: String) -> void:
	en_cours = {}
	carte.destination = {}
	carte.zone = []
	if _bateau:
		_bateau.queue_free()
		_bateau = null
	avion.charger()
	annonce.emit(texte, 4.0)


func _terminer() -> void:
	var t: String = en_cours.type
	if t == "photo" and not _photo_faite:
		_echec("Mission échouée : la photo n'a pas été prise.")
		return
	if t in ["bapteme", "rallye", "banderole"] and _passes < en_cours.points.size():
		_echec("Mission échouée : %d point(s) non survolé(s)." % (en_cours.points.size() - _passes))
		return
	if t == "recherche" and _vu < 3.0:
		_echec("Mission échouée : le bateau n'a pas été retrouvé.")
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
	if t != "rallye" and t != "ecole":
		if retard <= 0.0:
			facteur += 0.2
			details.append("à l'heure")
		else:
			facteur -= minf(retard * 0.02, 0.5)
			details.append("%d min de retard" % ceili(retard))
	match t:
		"bapteme":
			facteur += 0.15 - _inconfort * 0.03
			details.append("passagers ravis" if _inconfort < 3.0 else "passagers secoués" if _inconfort < 12.0 else "passagers malades")
		"evasan":
			if v > 300.0:
				facteur -= 0.4
				details.append("patient secoué")
		"iles":
			var vent: Dictionary = avion.vent
			var travers := absf(float(vent.kt) * sin(deg_to_rad(float(vent.dir) - avion.mesures.cap_deg)))
			if travers > 8.0:
				facteur += minf((travers - 8.0) * 0.03, 0.3)
				details.append("vent de travers %d kt" % roundi(travers))
		"banderole":
			facteur -= minf(_hors * 0.01, 0.5)
			details.append("consignes tenues" if _hors < 10.0 else "%d s hors consignes" % roundi(_hors))
		"ecole":
			var moy := 0.0
			for n in _notes:
				moy += float(n) / _notes.size()
			facteur = 1.2 if moy < 200.0 else 1.0 if moy < 350.0 else 0.75
			details = ["touchers à %d ft/min en moyenne" % roundi(moy)]
		"rallye":
			var records: Dictionary = partie().get("records", {})
			var ancien = records.get(en_cours.cle)
			details.append("temps %d:%02d" % [int(_temps) / 60, int(_temps) % 60])
			if ancien == null or _temps < float(ancien):
				records[en_cours.cle] = roundi(_temps)
				facteur += 0.2
				details.append("nouveau record")
			_sauver({"records": records})
	var etoiles := 3 if facteur >= 1.15 else 2 if facteur >= 0.85 else 1
	var paie := maxi(roundi(float(en_cours.paie) * maxf(facteur, 0.1)), 0)
	argent += paie
	var dest: Dictionary = en_cours.dest
	var titre: String = en_cours.titre
	en_cours = {}
	carte.destination = {}
	carte.zone = []
	if _bateau:
		_bateau.queue_free()
		_bateau = null
	avion.charger()
	var liste: Array = partie().get("historique", [])
	liste.push_front({"titre": titre, "etoiles": etoiles, "paie": paie, "date": Time.get_datetime_string_from_system().substr(0, 16).replace("T", " ")})
	_sauver({"argent": argent, "aerodrome": dest.oaci, "historique": liste.slice(0, 40)})
	arrivee.emit(dest.oaci)
	annonce.emit("Mission réussie %s : +%d € (%s). Total %d €" % ["★".repeat(etoiles) + "☆".repeat(3 - etoiles), paie, ", ".join(details), argent], 8.0)


func _sauver(champs: Dictionary) -> void:
	ecrire_partie(champs)


static func ecrire_partie(champs: Dictionary) -> void:
	var d := partie()
	d.merge(champs, true)
	var f := FileAccess.open(PARTIE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


func _input(e: InputEvent) -> void:
	if not ouvert or not (e is InputEventScreenTouch):
		return
	get_viewport().set_input_as_handled()
	if e.pressed:
		_appui_ici = true
		return
	if not _appui_ici:  # doigt posé avant l'ouverture (bouton Missions) : pas de choix au relâcher
		return
	_appui_ici = false
	for nom in _boutons:
		if _boutons[nom].has_point(e.position):
			if nom == "fermer":
				historique = false
				ouvrir(false)
			elif nom == "abandonner":
				_echec("Mission abandonnée.")
				ouvrir(false)
			return
	if en_cours.is_empty() and not historique:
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
	if historique:
		var liste: Array = partie().get("historique", [])
		_texte(Vector2(x + 4, y + 20), "Carnet de vol · %d missions · %d records de rallye" % [liste.size(), partie().get("records", {}).size()], 18, PALE)
		y += 34
		if liste.is_empty():
			_texte(Vector2(x + 14, y + 30), "Aucune mission terminée pour l'instant.", 20, TEXTE)
		for h in liste:
			if y > size.y - 60:
				break
			_cadre(Rect2(x, y, l, 64))
			_texte(Vector2(x + 14, y + 28), "%s  %s" % ["★".repeat(int(h.etoiles)) + "☆".repeat(3 - int(h.etoiles)), h.titre], 20, TEXTE, l - 130)
			_texte(Vector2(x + 14, y + 54), h.date, 16, PALE)
			draw_string(_police, Vector2(x, y + 28), "+%d €" % int(h.paie), HORIZONTAL_ALIGNMENT_RIGHT, l - 14, 20, ORANGE)
			y += 72
	elif not en_cours.is_empty():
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
			_texte(Vector2(x + 14, y + 34), m.titre, 22, TEXTE, l - 150)
			draw_string(_police, Vector2(x, y + 34), "%d €" % m.paie, HORIZONTAL_ALIGNMENT_RIGHT, l - 14, 22, ORANGE)
			_texte(Vector2(x + 14, y + 64), m.motif, 18, PALE)
			_texte(Vector2(x + 14, y + 92), "%d km · %s · délai %d min · %s" % [roundi(m.km), m.dest.oaci, m.delai_min, _difficulte(m)], 18, VERT)
			y += 116
	for nom in _boutons:
		var b: Rect2 = _boutons[nom]
		_cadre(b)
		draw_string(_police, b.position + Vector2(0, b.size.y / 2 + 8), {"fermer": "Fermer", "abandonner": "Abandonner"}[nom],
				HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 21, TEXTE)


func _difficulte(m: Dictionary) -> String:
	var d := 1
	if m.type in ["iles", "evasan", "banderole", "nuit", "recherche"]:
		d += 1
	if m.type in ["rallye", "ecole"] or float(avion.vent.kt) > 15.0:
		d += 1
	return "difficulté " + "●".repeat(mini(d, 3)) + "○".repeat(3 - mini(d, 3))


func _cadre(r: Rect2) -> void:
	draw_rect(r, FOND)
	draw_rect(r, BORD, false, 2.0)


func _texte(p: Vector2, t: String, taille: int, c: Color, largeur := -1.0) -> void:
	var a := Instruments.ajuste(_police, t, taille, largeur if largeur > 0.0 else size.x - p.x - 28.0)
	draw_string(_police, p, a[0], HORIZONTAL_ALIGNMENT_LEFT, -1, a[1], c)


## Mission en cours pour une sauvegarde (aérodrome par son code, repère en tableau).
func etat() -> Dictionary:
	if en_cours.is_empty():
		return {}
	var m := en_cours.duplicate()
	m.dest = en_cours.dest.oaci
	if m.has("repere"):
		m.repere = [m.repere.x, m.repere.y]
	return {"mission": m, "temps": _temps, "photo": _photo_faite, "passes": _passes, "inconfort": _inconfort, "hors": _hors, "vu": _vu, "notes": _notes}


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
	_passes = int(d.get("passes", 0))
	_inconfort = float(d.get("inconfort", 0.0))
	_hors = float(d.get("hors", 0.0))
	_vu = float(d.get("vu", 0.0))
	_notes = d.get("notes", [])
	_toucher = {}
	_rebond = false
	if not m.has("points"):
		m.points = []
	_preparer_route(m)
