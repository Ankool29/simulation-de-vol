class_name Toucher
extends Node
## Note de chaque atterrissage (toutes les parties, avec ou sans mission) : vario, vitesse par rapport à Vapp,
## écart à l'axe, assiette, distance au seuil, rebond ; puis sortie de piste pendant le roulage.

signal annonce(texte: String, duree: float)
signal secousse(force: float)  # vibration du téléphone (0..1)

var avion: Avion
var aerodromes := []
var centre := Vector2.ZERO
var _piste := {}  # piste du dernier toucher : {a, u, largeur}
var _temps_toucher := -10.0
var _temps := 0.0
var _rebond_dit := false
var _sortie_dite := false


func _ready() -> void:
	avion.touche.connect(_touche)


func _process(delta: float) -> void:
	if avion.gele:
		return
	_temps += delta
	var m := avion.mesures
	if not m.au_sol and _temps - _temps_toucher < 2.5 and not _rebond_dit and m.hauteur_sol_ft > avion._reglages.hauteur_roues_ft + 1.0:
		_rebond_dit = true
		annonce.emit("Rebond !", 2.0)
	if m.au_sol and not _piste.is_empty() and not _sortie_dite and m.vitesse_kt > 20.0:
		var p := Vector2(avion.global_position.x, avion.global_position.z)
		if absf((p - _piste.a).cross(_piste.u)) > _piste.largeur / 2.0 + 3.0:
			_sortie_dite = true
			annonce.emit("Sortie de piste !", 3.0)
			secousse.emit(1.0)
	if not m.au_sol and _temps - _temps_toucher > 5.0:
		_piste = {}


func _touche(v: float) -> void:
	_temps_toucher = _temps
	_rebond_dit = false
	_sortie_dite = false
	var r: Dictionary = avion._reglages
	var m := avion.mesures
	var p := Vector2(avion.global_position.x, avion.global_position.z)
	var f := -avion.global_basis.z
	var dir := Vector2(f.x, f.z).normalized()
	_piste = {}
	var details := []
	for ad in aerodromes:
		if Geo.vers_jeu(ad.lat, ad.lon, centre.x, centre.y).distance_to(p) > 4000.0:
			continue
		for pi in ad.pistes:
			var a := Geo.vers_jeu(pi.a[0], pi.a[1], centre.x, centre.y)
			var b := Geo.vers_jeu(pi.b[0], pi.b[1], centre.x, centre.y)
			var u := (b - a).normalized()
			if u.dot(dir) < 0.0:  # seuil du sens d'atterrissage
				var t := a
				a = b
				b = t
				u = -u
			var long := (p - a).dot(u)
			var ecart := absf((p - a).cross(u))
			var largeur := float(pi.get("largeur_m", 30))
			if long > -30.0 and long < a.distance_to(b) and ecart < largeur / 2.0 + 10.0:
				_piste = {"a": a, "u": u, "largeur": largeur}
				details.append("axe %d m" % roundi(ecart))
				details.append("%d m du seuil%s" % [roundi(long), " (long)" if long > a.distance_to(b) / 3.0 else ""])
	var vapp := float(r.vapp)
	details.push_front("%d kt (Vapp %d)" % [roundi(m.vitesse_kt), roundi(vapp)])
	details.push_front("%d ft/min" % roundi(absf(v)))
	details.append("assiette %d°" % roundi(rad_to_deg(avion.tangage)))
	var note := "parfait" if v > -150.0 else "doux" if v > -250.0 else "correct" if v > -400.0 else "DUR"
	if m.vitesse_kt > vapp + 12.0:
		note += ", trop vite"
	if _piste.is_empty():
		note += ", hors piste"
	annonce.emit("Toucher %s : %s" % [note, " · ".join(details)], 5.0)
	secousse.emit(clampf(absf(v) / 600.0, 0.2, 1.0))
