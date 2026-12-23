class_name Route
extends RefCounted
## Plan de vol : étapes choisies (aérodromes ou points), tour de piste ajouté à l'arrivée (piste face au vent, à gauche,
## 1 000 ft au-dessus du terrain), carnet de route (cap vrai, distance, temps, altitude, repères croisés), suivi en vol.

const NM := 1852.0
const SCORES := {"phare": 7.0, "chateau_eau": 4.0, "eolienne": 4.0, "antenne": 3.0, "cheminee": 3.0}
const NOMS := {"phare": "phare", "chateau_eau": "château d'eau", "eolienne": "éoliennes", "antenne": "antenne", "cheminee": "cheminée"}

var carte: CarteNav
var croisiere_ft := 2500.0
var points: Array = []  # étapes choisies : {nom, p: Vector2 (jeu x, z), ad}
var etapes: Array = []  # points + tour de piste : {nom, p, ad, alt_ft, annonce, circuit}
var actuelle := 0  # étape visée (0 = départ, pas encore parti)
var consigne := ""  # dernière consigne annoncée (rappelée dans le bandeau jusqu'à l'étape suivante)


func active() -> bool:
	return etapes.size() >= 2 and actuelle < etapes.size()


func effacer() -> void:
	consigne = ""
	points.clear()
	etapes.clear()
	actuelle = 0


func ajouter(nom: String, p: Vector2, ad := {}) -> void:
	points.append({"nom": nom, "p": p, "ad": ad})


func retirer() -> void:
	if not points.is_empty():
		points.pop_back()


## Route directe de p (position de l'avion) vers l'aérodrome ad, un point tous les ~15 NM (verticale d'une ville si possible).
func directe(depart: Vector2, ad: Dictionary, vent_dir: float) -> void:
	effacer()
	ajouter(_nom_lieu(depart, "Départ"), depart, _ad_proche(depart, 3000.0))
	var arrivee := carte._position_ad(ad)
	var n := int(depart.distance_to(arrivee) / (15.0 * NM))
	for k in range(1, n + 1):
		var q := depart.lerp(arrivee, float(k) / (n + 1))
		var v := _ville_proche(q, 3000.0, 500)
		if v.is_empty():
			ajouter("Point %d" % k, q)
		else:
			ajouter("Verticale " + v.n, Vector2(v.x, v.z))
	ajouter(ad.nom, arrivee, ad)
	valider(vent_dir)


## Étapes définitives : points choisis + tour de piste si l'arrivée est un aérodrome à piste.
func valider(vent_dir: float) -> void:
	etapes.clear()
	for k in points.size():
		var e: Dictionary = points[k].duplicate()
		e.alt_ft = croisiere_ft if k == 0 else _alt_sure(points[k - 1].p, e.p)
		e.annonce = ""
		e.circuit = false
		etapes.append(e)
	actuelle = 1
	if etapes.size() < 2:
		return
	var fin: Dictionary = etapes[-1]
	if fin.ad.is_empty() or fin.ad.pistes.is_empty():
		return
	var ad: Dictionary = fin.ad
	var tdp := float(ad.get("altitude_m", 0.0)) * 3.281 + 1000.0
	var meilleur := -2.0
	var seuil := Vector2.ZERO
	var u := Vector2.ZERO
	var nom := ""
	var longueur := 0.0
	for pi in ad.pistes:
		var a := Geo.vers_jeu(pi.a[0], pi.a[1], carte.centre_x, carte.centre_y)
		var b := Geo.vers_jeu(pi.b[0], pi.b[1], carte.centre_x, carte.centre_y)
		for sens in 2:
			var t := a if sens == 0 else b
			var d := (b - a if sens == 0 else a - b).normalized()  # sens de l'atterrissage
			var face := cos(deg_to_rad(vent_dir) - atan2(d.x, -d.y))  # vent venant de face (direction d'où il souffle)
			if face > meilleur + 0.01:
				meilleur = face
				seuil = t
				u = d
				nom = pi.noms[sens]
				longueur = a.distance_to(b)
	var gauche := Vector2(u.y, -u.x)
	var ecart := 1300.0
	var milieu := seuil + u * longueur / 2
	var cap_piste := roundi(_cap(u, seuil)) % 360
	var circuit := [
		["Entrée vent arrière", milieu + gauche * ecart, "Rejoindre la vent arrière piste %s à %d ft (tour de piste à gauche)" % [nom, _arrondi(tdp)]],
		["Fin de vent arrière", seuil - u * 1500.0 + gauche * ecart, "Vent arrière piste %s, cap %03d°, %d ft" % [nom, (cap_piste + 180) % 360, _arrondi(tdp)]],
		["Début de finale", seuil - u * 1500.0, "Base : virer à gauche, réduire, volets 10°"],
	]
	etapes.pop_back()
	# relief avant le terrain : rester haut, puis point de descente (3 NM par 1 000 ft à perdre)
	var avant: Vector2 = etapes[-1].p
	var entree: Vector2 = circuit[0][1]
	var sure := _alt_sure(avant, entree)
	if sure > tdp + 500.0:
		var d := avant.distance_to(entree)
		var descente := minf((sure - tdp) / 1000.0 * 3.0 * NM, d)
		var annonce := "Descendre vers %d ft" % _arrondi(tdp)
		var p := entree + (avant - entree).normalized() * descente
		if carte.relief_max(p, entree) * 3.281 > tdp - 500.0:
			annonce += " en suivant la vallée : relief proche"
		if d - descente > 2.0 * NM:
			etapes.append({"nom": "Début de descente", "p": p, "ad": {}, "alt_ft": sure, "annonce": "", "circuit": false})
		circuit[0][2] = annonce + ", vent arrière piste %s (à gauche)" % nom
	for c in circuit:
		etapes.append({"nom": c[0], "p": c[1], "ad": {}, "alt_ft": tdp, "annonce": c[2], "circuit": true})
	etapes.append({"nom": "%s piste %s" % [ad.nom, nom], "p": seuil, "ad": ad, "alt_ft": tdp - 1000.0,
		"annonce": "Finale piste %s, cap %03d° : volets 30°, descendre" % [nom, cap_piste], "circuit": true})


## Altitude de croisière d'une branche : au moins 1 000 ft au-dessus du relief, arrondie aux 500 ft supérieurs.
func _alt_sure(a: Vector2, b: Vector2) -> float:
	return maxf(croisiere_ft, ceilf((carte.relief_max(a, b) * 3.281 + 1000.0) / 500.0) * 500.0)


## Appelé en vol : passe à l'étape suivante à moins de 0,5 NM (ou une fois dépassée) ; renvoie la consigne à annoncer.
func avancer(pos: Vector2, vitesse_kt: float) -> String:
	if not active():
		return ""
	var cible: Vector2 = etapes[actuelle].p
	var d := pos.distance_to(cible)
	var dir: Vector2 = (cible - etapes[actuelle - 1].p).normalized()
	if d > 0.5 * NM and not (d < 2.0 * NM and (pos - cible).dot(dir) > 0.0):
		return ""
	actuelle += 1
	if actuelle >= etapes.size():
		return "Arrivée : %s" % etapes[-1].nom
	var e: Dictionary = etapes[actuelle]
	if e.annonce != "":
		return e.annonce
	return "→ %s · cap %03d° · %s" % [e.nom, roundi(cap_vers(pos, e.p)) % 360, _duree(pos.distance_to(e.p), vitesse_kt)]


func suivante() -> Dictionary:
	return etapes[actuelle] if active() else {}


func cap_vers(de: Vector2, vers: Vector2) -> float:
	return _cap((vers - de).normalized(), vers)


## Carnet : une ligne par branche {numero, de, vers, cap, nm, min, alt_ft, reperes, annonce, circuit, faite}.
func branches(vitesse_kt: float) -> Array:
	var r := []
	for k in range(1, etapes.size()):
		var a: Dictionary = etapes[k - 1]
		var b: Dictionary = etapes[k]
		var l: float = a.p.distance_to(b.p)
		r.append({"numero": k, "de": a.nom, "vers": b.nom, "cap": roundi(cap_vers(a.p, b.p) / 5.0) * 5 % 360,
			"nm": l / NM, "min": ceili(l / (maxf(vitesse_kt, 40.0) * 0.5144) / 60.0), "alt_ft": _arrondi(b.alt_ft),
			"reperes": [] if l < 3.0 * NM else reperes(a.p, b.p), "annonce": b.annonce, "circuit": b.circuit, "faite": k < actuelle})
	return r


## 2 ou 3 repères visibles à moins de 2 NM de la branche (villes, phares, châteaux d'eau, éoliennes…, voies croisées).
func reperes(a: Vector2, b: Vector2) -> Array:
	var cands := []
	for v in carte._villes:
		if v.p < 500:
			break  # triées par population décroissante
		var s := 10.0 if v.p >= 10000 else 6.0 if v.p >= 2000 else 3.0
		_candidat(cands, a, b, Vector2(v.x, v.z), s, v.n)
	for q in carte._reperes:
		if SCORES.has(q.t):
			var pos := Vector2(q.x, q.z)
			var v := _ville_proche(pos, 3000.0, 0)
			_candidat(cands, a, b, pos, SCORES[q.t], NOMS[q.t] + ("" if v.is_empty() else " de " + v.n))
	cands.sort_custom(func(x, y): return x.score > y.score)
	var choisis := []
	for c in cands:
		if choisis.size() >= 2:
			break
		if choisis.all(func(o): return o.p.distance_to(c.p) > 1500.0 and o.texte != c.texte):
			choisis.append(c)
	for t in ["rail", "route"]:  # première voie croisée de chaque sorte
		var x := _croisement(a, b, t)
		if x >= 0.0 and choisis.size() < 3:
			choisis.append({"t": x, "texte": ("voie ferrée" if t == "rail" else "route principale") + " en dessous", "p": a.lerp(b, x)})
	choisis.sort_custom(func(x, y): return x.t < y.t)
	return choisis.map(func(c): return c.texte)


func _candidat(cands: Array, a: Vector2, b: Vector2, p: Vector2, score: float, nom: String) -> void:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1.0), 0.0, 1.0)
	if t < 0.05 or t > 0.95:
		return
	var proj := a + ab * t
	var d := p.distance_to(proj)
	if d > 2.0 * NM:
		return
	var cote := "en dessous" if d < 0.3 * NM else ("à droite" if ab.cross(p - a) > 0.0 else "à gauche")
	cands.append({"t": t, "p": p, "score": score * (1.0 - 0.4 * d / (2.0 * NM)), "texte": "%s %s" % [nom, cote]})


## Fraction de la branche où elle croise la première voie de ce type (-1 si aucune).
func _croisement(a: Vector2, b: Vector2, t: String) -> float:
	var meilleur := 2.0
	for ax in carte._axes:
		if ax.t != t:
			continue
		var p: Array = ax.p
		for k in range(0, p.size() - 3, 2):
			var x = Geometry2D.segment_intersects_segment(a, b, Vector2(p[k], p[k + 1]), Vector2(p[k + 2], p[k + 3]))
			if x != null:
				meilleur = minf(meilleur, a.distance_to(x) / maxf(a.distance_to(b), 1.0))
	return meilleur if meilleur <= 1.0 else -1.0


## Cap vrai d'une direction du jeu (x est, z sud), corrigé de la convergence des méridiens près de p.
func _cap(dir: Vector2, p: Vector2) -> float:
	var ad := _ad_proche(p, INF)
	var conv := Geo.convergence(ad.lat, ad.lon) if not ad.is_empty() else 0.0
	return fposmod(rad_to_deg(atan2(dir.x, -dir.y) - conv), 360.0)


func _ad_proche(p: Vector2, rayon: float) -> Dictionary:
	var r := {}
	for a in carte._ads:
		if p.distance_to(a[1]) < rayon:
			rayon = p.distance_to(a[1])
			r = a[0]
	return r


func _ville_proche(p: Vector2, rayon: float, population: int) -> Dictionary:
	var r := {}
	for v in carte._villes:
		if v.p < population:
			break
		var d := p.distance_to(Vector2(v.x, v.z))
		if d < rayon:
			rayon = d
			r = v
	return r


func _nom_lieu(p: Vector2, defaut: String) -> String:
	var ad := _ad_proche(p, 3000.0)
	if not ad.is_empty():
		return ad.nom
	var v := _ville_proche(p, 3000.0, 0)
	return "Verticale " + v.n if not v.is_empty() else defaut


func _duree(m: float, vitesse_kt: float) -> String:
	return "%d min" % ceili(m / (maxf(vitesse_kt, 40.0) * 0.5144) / 60.0)


func _arrondi(ft: float) -> int:
	return roundi(ft / 100.0) * 100


## Pour les sauvegardes : étapes choisies (aérodromes par code OACI) et étape visée.
func etat() -> Dictionary:
	return {"points": points.map(func(e): return [e.nom, e.p.x, e.p.y, e.ad.get("oaci", "")]), "actuelle": actuelle}


func restaurer(e: Dictionary, vent_dir: float) -> void:
	effacer()
	for q in e.get("points", []):
		var ad := {}
		for a in carte._ads:
			if a[0].oaci == q[3]:
				ad = a[0]
		ajouter(q[0], Vector2(q[1], q[2]), ad)
	valider(vent_dir)
	actuelle = clampi(int(e.get("actuelle", 1)), 1, etapes.size())
