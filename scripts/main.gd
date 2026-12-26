extends Node3D
## Télécharge la zone si besoin, construit relief, décor, piste et avion ; bascule avion (poursuite/cockpit) ↔ caméra libre.
## Le monde 3D est rendu dans un SubViewport réduit (`rendu.reduction`) agrandi sans lissage : rendu pixelisé ;
## l'interface reste à pleine résolution par-dessus.

var _reglages: Dictionary
var _donnees: Donnees
var _monde: SubViewport
var _ambiance: Ambiance
var _meteo: Meteo
var _nuages: Nuages
var _pluie: Pluie
var _env: Environment
var _info: Label
var _bulle: Label
var _terrain: Carte
var _aerodromes := []
var _depart := {}
var _depart_lat := 0.0
var _depart_lon := 0.0
var _depart_cap := 0.0
var _depart_pos := Vector3.ZERO
var _attente_depart := false
var _attente_temps := 0.0
var _ecran_chargement: Control
var _carnet: Carnet
var _sons: Sons
var _mer: Mer
var _toucher: Toucher
var _decrochage_prec := false
var _minuteur_station := 0.0
var _camera: CameraLibre
var _avion: Avion
var _camera_avion: CameraAvion
var _commandes: Commandes
var _carte_nav: CarteNav
var _missions: Missions
var _bandeau: Bandeau
var _liste: Liste
var _reprise := {}  # sauvegarde à appliquer quand le bloc est chargé
const SAUVEGARDES := "user://sauvegardes.json"
const CENTRE := "user://centre.json"  # origine du jeu (Lambert 93), gardée tant que le départ est à moins de 150 km
const RELANCE := "user://relance.json"  # {depart: [oaci, piste, inverse]} ou {reprise: sauvegarde} : à appliquer après rechargement
const CENTRE_BRETAGNE := [250880.0, 6784000.0]  # origine des sauvegardes d'avant l'étape 29
var _cx := 0.0
var _cy := 0.0
var _relance := {}
var _oaci_depart := ""
var _cadre: SubViewportContainer
var _lent := 0.0  # secondes sous 50 images/s (qualité automatique)
var _rapide := 0.0  # secondes au-dessus de 58
var _calque: CanvasLayer
var _message := "Téléchargement des données…"
var _annonce_temps := 0.0


func _ready() -> void:
	_reglages = JSON.parse_string(FileAccess.get_file_as_string("res://reglages.json"))
	_origine()
	Engine.max_fps = int(_reglages.rendu.get("ips_max", 0))  # rythme constant (0 = sans limite)
	var fond := CanvasLayer.new()
	fond.layer = 0
	add_child(fond)
	var cadre := SubViewportContainer.new()
	_cadre = cadre
	cadre.stretch = true
	cadre.stretch_shrink = int(_reglages.rendu.reduction)
	cadre.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fond.add_child(cadre)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_monde = SubViewport.new()
	_monde.msaa_3d = Viewport.MSAA_DISABLED
	cadre.add_child(_monde)
	_decor()
	_style_pixel(cadre)
	get_window().size_changed.connect(_orientation)
	_calque = CanvasLayer.new()
	add_child(_calque)
	var police := Instruments.police_fixe()
	_info = _etiquette(police, 22)
	_info.position = Vector2(20, 14)
	_bulle = _etiquette(police, 24)
	_bulle.visible = false
	_bulle.mouse_filter = Control.MOUSE_FILTER_STOP
	_bulle.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventScreenTouch and e.pressed:
			_annonce_temps = 0.0)
	_donnees = Donnees.new()
	add_child(_donnees)
	_donnees.base_url = _reglages.donnees.base_url
	_donnees.version = int(_reglages.donnees.version)
	_donnees.version_apercu = int(_reglages.donnees.get("version_apercu", 0))
	_donnees.pret.connect(_archive)
	_donnees.erreur.connect(func(m: String) -> void: _annoncer(m, 4.0))
	_donnees.demander("france", "donnees-france")


## Aérodromes, aérodrome de départ et origine du jeu (avant tout le reste : soleil et météo du lieu).
func _origine() -> void:
	var fichier_ad := "res://donnees/aerodromes_france.json"
	if not FileAccess.file_exists(fichier_ad):
		fichier_ad = "res://donnees/aerodromes_bretagne.json"
	_aerodromes = JSON.parse_string(FileAccess.get_file_as_string(fichier_ad))
	if FileAccess.file_exists(RELANCE):
		var r = JSON.parse_string(FileAccess.get_file_as_string(RELANCE))
		_relance = r if r is Dictionary else {}
		DirAccess.remove_absolute(RELANCE)
	_oaci_depart = _relance.depart[0] if _relance.has("depart") else str(Missions.partie().get("aerodrome", _reglages.depart))
	var ad := _ad(_oaci_depart)
	if ad.is_empty():
		_oaci_depart = _reglages.depart
		ad = _ad(_oaci_depart)
	_reglages.avion.depart_lat = ad.lat
	_reglages.avion.depart_lon = ad.lon
	if ad.metar:
		_reglages.meteo.oaci = ad.oaci
	var p := Geo.l93(ad.lat, ad.lon)
	var c = _relance.get("centre", JSON.parse_string(FileAccess.get_file_as_string(CENTRE)) if FileAccess.file_exists(CENTRE) else null)
	if c is Array and (_relance.has("centre") or Vector2(p[0] - c[0], p[1] - c[1]).length() < 150000.0):
		_cx = float(c[0])
		_cy = float(c[1])
	else:
		_cx = roundf(p[0])
		_cy = roundf(p[1])
	var f := FileAccess.open(CENTRE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify([_cx, _cy]))


func _ad(oaci: String) -> Dictionary:
	for a in _aerodromes:
		if a.oaci == oaci:
			return a
	return {}


## Relance de la scène avec une autre origine (départ lointain, sauvegarde faite ailleurs).
func _relancer(r: Dictionary) -> void:
	var f := FileAccess.open(RELANCE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(r))
		f.close()
	get_tree().reload_current_scene()


func _etiquette(police: Font, taille: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", police)
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", Color(0.95, 0.85, 0.55))
	var cadre := StyleBoxFlat.new()
	cadre.bg_color = Color(0.07, 0.08, 0.11, 0.85)
	cadre.border_color = Color(0.32, 0.35, 0.42)
	cadre.set_border_width_all(2)
	cadre.set_content_margin_all(8)
	l.add_theme_stylebox_override("normal", cadre)
	_calque.add_child(l)
	return l


func _process(delta: float) -> void:
	_qualite(delta)
	if _avion and not _avion.gele:
		_verifier_train(delta)
		_avion.thermique = (1.0 - Ambiance.nuit_globale) * clampf(_ambiance.elevation / 40.0, 0.0, 1.0) * (1.0 - _ambiance.couverture * 0.7)
		if _avion.mesures.decrochage and not _decrochage_prec:
			_vibrer(0.8)
		_decrochage_prec = _avion.mesures.decrochage
	var cam := _monde.get_camera_3d()
	if _camera and cam:
		var foyer := _depart_pos if _attente_depart else cam.global_position
		_terrain.mettre_a_jour(foyer, delta)
		if _attente_depart:
			_chargement(delta)
		_station_proche(foyer, delta)
		_info.visible = _bandeau == null or _attente_depart  # en vol : le bandeau remplace la ligne d'info
		var lieu := " · ALT %d m" % roundi(cam.global_position.y) if cam == _camera else " · " + str(_depart.get("nom", ""))
		var charge := "  ↓ " + _donnees.progression() if _donnees.en_attente() > 0 else ""
		var etat := _message if _attente_depart else "%s · %s%s · %d img/s" % [_ambiance.heure_texte(), _ambiance.moment(), lieu, Engine.get_frames_per_second()]
		if _info.visible:  # texte mis en page seulement s'il est affiché
			_info.text = "%s%s\n%s" % [etat, charge, _meteo.resume()]
		if _avion and _carte_nav:
			var dest := _carte_nav.texte_destination(_avion.mesures.vitesse_kt)
			var mission := _missions.texte() if _missions else ""
			if mission != "":  # le délai de la mission remplace le temps estimé
				dest = dest.substr(0, dest.rfind(" · ")) if dest.ends_with(" min") else dest
				dest += " · " + mission
			if dest != "":
				_info.text += "\n" + dest
			_commandes.bloque = _carte_nav.plein or (_missions != null and _missions.ouvert) or (_liste != null and _liste.ouvert) or (_carnet != null and _carnet.ouvert)
			if not _avion.gele:
				var consigne := _carte_nav.route.avancer(Vector2(_avion.global_position.x, _avion.global_position.z), _avion.mesures.vitesse_kt)
				if consigne != "":
					_annoncer(consigne, 12.0)
					_carte_nav.route.consigne = consigne
	else:
		_info.text = _message + " " + _donnees.progression()
	_annonce_temps -= delta
	_bulle.visible = _annonce_temps > 0.0
	if _bulle.visible:
		var ecran := _calque.get_viewport().get_visible_rect().size
		_bulle.reset_size()
		_bulle.position = Vector2((ecran.x - _bulle.size.x) / 2, 180 if _bandeau else ecran.y - 190)


## Style pixel (reglages.rendu) : couleurs en paliers sur l'image du monde, liseré sombre des silhouettes.
func _style_pixel(cadre: SubViewportContainer) -> void:
	var r: Dictionary = _reglages.rendu
	if float(r.get("paliers", 0)) > 0.0:
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/paliers.gdshader")
		m.set_shader_parameter("paliers", float(r.paliers))
		m.set_shader_parameter("tramage", float(r.get("tramage", 1.0)))
		cadre.material = m
	if float(r.get("contour", 0)) > 0.0:
		var q := QuadMesh.new()
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/contour.gdshader")
		m.set_shader_parameter("force", float(r.contour))
		m.render_priority = -100  # avant les nuages et la pluie
		q.material = m
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.custom_aabb = AABB(Vector3(-1e6, -1e5, -1e6), Vector3(2e6, 2e5, 2e6))  # jamais écarté (le monde s'étend loin de l'origine)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_monde.add_child(mi)


func _decor() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var ciel := ProceduralSkyMaterial.new()
	ciel.sun_angle_max = 8.0
	env.sky.sky_material = ciel
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.fog_enabled = true
	env.fog_density = float(_reglages.brouillard)
	env.fog_sky_affect = 0.15
	env.glow_enabled = true
	env.glow_intensity = 0.55  # halo autour des lumières vives (points lumineux poussés au-delà de 1)
	env.glow_hdr_threshold = 0.9
	env.glow_bloom = 0.02
	env.fog_height = float(_reglages.lumiere.brume_hauteur_m)
	_env = env
	var monde := WorldEnvironment.new()
	monde.environment = env
	_monde.add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.shadow_enabled = bool(_reglages.lumiere.ombres)
	soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	soleil.directional_shadow_max_distance = float(_reglages.lumiere.distance_ombres)
	soleil.shadow_blur = 0.0  # ombres nettes, style pixel
	_monde.add_child(soleil)
	_ambiance = Ambiance.new()
	add_child(_ambiance)
	_ambiance.preparer(env, soleil, _reglages.avion.depart_lat, _reglages.avion.depart_lon)
	_nuages = Nuages.new()
	_nuages.env = env
	_nuages.altitude_terrain_m = float(_reglages.meteo.altitude_aerodrome_m)
	_monde.add_child(_nuages)
	_pluie = Pluie.new()
	_monde.add_child(_pluie)
	_meteo = Meteo.new()
	add_child(_meteo)
	_meteo.changee.connect(_meteo_changee)
	_meteo.preparer(_reglages.meteo.oaci, _reglages.avion.depart_lat, _reglages.avion.depart_lon)


func _archive(nom: String, dossier: String) -> void:
	if nom != "france" or _terrain != null:
		return
	_message = "Préparation de la carte…"
	await get_tree().process_frame
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dossier + "/index.json"))
	_terrain = Carte.new()
	_terrain.donnees = _donnees
	_terrain.reglages = _reglages.carte
	_terrain.centre_x = _cx
	_terrain.centre_y = _cy
	_monde.add_child(_terrain)
	var tous := _aerodromes
	_aerodromes = []
	_terrain.preparer(index, _cx, _cy)  # grille d'abord, puis seulement les aérodromes des régions préparées
	_aerodromes = tous.filter(func(a): return _terrain.connu(a.lat, a.lon))
	_terrain.aerodromes = _aerodromes
	_terrain.indexer_aerodromes()
	_carte_nav = CarteNav.new()
	_carte_nav.aerodromes = _aerodromes
	_calque.add_child(_carte_nav)
	_carte_nav.preparer(dossier, index, _cx, _cy)
	_terrain.tuile_chargee.connect(_carte_nav.ajouter_tuile)
	_terrain.tuile_liberee.connect(_carte_nav.retirer_tuile)
	var mer := Mer.new()
	_mer = mer
	_terrain.get_parent().add_child(mer)
	mer.construire(_terrain, _carte_nav)
	var cam := CameraLibre.new()
	cam.reglages = _reglages.camera
	cam.terrain = _terrain
	cam.far = 30000.0
	_monde.add_child(cam)
	cam.current = true
	_camera = cam
	if _ad(_oaci_depart).is_empty():
		_oaci_depart = _reglages.depart
	var d: Array = _relance.get("depart", [_oaci_depart, 0, false])
	_choisir_depart(_oaci_depart, int(d[1]), bool(d[2]))
	_message = "Chargement de %s…" % _depart.nom


## Départ : seuil « a » de la plus longue piste revêtue de l'aérodrome, 30 m dans l'axe.
func _choisir_depart(oaci: String, piste := 0, inverse := false) -> void:
	_fixer_depart(oaci, piste, inverse)
	_camera.global_position = _depart_pos + Vector3(0, 400, 900)
	_camera._appliquer()
	_attente_depart = true
	if _avion:
		_avion.gele = true


## Aérodrome de départ (seuil de la piste principale) sans déplacer l'avion : pris en compte au prochain « Recommencer ».
func _fixer_depart(oaci: String, piste := 0, inverse := false) -> void:
	for ad in _aerodromes:
		if ad.oaci == oaci:
			_depart = ad
	var p: Dictionary = _depart.pistes[clampi(piste, 0, _depart.pistes.size() - 1)]
	var a: Array = p.b if inverse else p.a
	var b: Array = p.a if inverse else p.b
	var t := 30.0 / float(p.longueur_m)
	_depart_lat = lerpf(a[0], b[0], t)
	_depart_lon = lerpf(a[1], b[1], t)
	_depart_cap = fposmod(float(p.cap) + (180.0 if inverse else 0.0), 360.0)
	var pos := Geo.vers_jeu(_depart_lat, _depart_lon, _terrain.centre_x, _terrain.centre_y)
	_depart_pos = Vector3(pos.x, 0, pos.y)
	var alt := float(_depart.get("altitude_m", _reglages.meteo.altitude_aerodrome_m))  # nuages et brume comptés depuis l'aérodrome (montagne)
	_env.fog_height = alt - float(_reglages.meteo.altitude_aerodrome_m) + float(_reglages.lumiere.brume_hauteur_m)
	_nuages.altitude_terrain_m = alt
	if not _meteo.etat.is_empty():
		_nuages.construire(_meteo.etat)
	if _avion:
		_avion.definir_depart(_depart_lat, _depart_lon, _depart_cap)
	if _commandes:
		_commandes.depart = _depart.nom
		_commandes.queue_redraw()


func _preparer_avion() -> void:
	if not Avion.disponible():
		_annoncer("Modèle de vol JSBSim indisponible sur cet appareil : caméra libre seulement.", 8.0)
		return
	_avion = Avion.new()
	_monde.add_child(_avion)
	_avion.definir_depart(_depart_lat, _depart_lon, _depart_cap)
	if not _avion.preparer(_terrain, _reglages.avion, _reglages.get("avions", {})):
		_annoncer("JSBSim n'a pas pu charger l'avion : caméra libre seulement.", 8.0)
		_avion.queue_free()
		_avion = null
		return
	_avion.message.connect(func(t: String) -> void: _annoncer(t, 2.5))
	_sons = Sons.new()
	_sons.avion = _avion
	add_child(_sons)
	_camera_avion = CameraAvion.new()
	_camera_avion.avion = _avion
	_camera_avion.reglages = _reglages.camera_avion
	_camera_avion.terrain = _terrain
	_camera_avion.far = 30000.0
	_monde.add_child(_camera_avion)
	_camera_avion.mode = CameraAvion.ORBITE
	_camera_avion.placer()
	var instruments := Instruments.new()
	instruments.avion = _avion
	_calque.add_child(instruments)
	_commandes = Commandes.new()
	_commandes.avion = _avion
	_commandes.camera = _camera_avion
	_commandes.heure = _ambiance.nom_mode()
	_commandes.depart = _depart.nom
	_meteo_changee()
	_calque.add_child(_commandes)
	_commandes.action.connect(_action)
	_carte_nav.avion = _avion
	_calque.move_child(_carte_nav, -1)  # au-dessus des commandes
	_missions = Missions.new()
	_missions.avion = _avion
	_missions.carte = _carte_nav
	_missions.aerodromes = _aerodromes
	_missions.centre = Vector2(_terrain.centre_x, _terrain.centre_y)
	_missions.reperes = _carte_nav._reperes
	_missions.mer = _mer
	_missions.monde = _terrain.get_parent()
	_calque.add_child(_missions)
	_missions.annonce.connect(_annoncer)
	_missions.arrivee.connect(_fixer_depart)
	_toucher = Toucher.new()
	_toucher.avion = _avion
	_toucher.aerodromes = _aerodromes
	_toucher.centre = Vector2(_terrain.centre_x, _terrain.centre_y)
	add_child(_toucher)
	_toucher.annonce.connect(_annoncer)
	_toucher.secousse.connect(_vibrer)
	_commandes.pilotage = Avion.NIVEAUX[_avion.niveau]
	_sons.actif = _commandes.son
	_carte_nav.route.croisiere_ft = float(_reglages.get("navigation", {}).get("croisiere_ft", 2500))
	_carnet = Carnet.new()
	_carnet.route = _carte_nav.route
	_calque.add_child(_carnet)
	_bandeau = Bandeau.new()
	_bandeau.hauteur = func(q: Vector3) -> float: return _terrain.hauteur_lisse(q)
	_bandeau.avion = _avion
	_bandeau.missions = _missions
	_bandeau.carte = _carte_nav
	_bandeau.meteo = _meteo
	_bandeau.ambiance = _ambiance
	_bandeau.donnees = _donnees
	_bandeau.commandes = _commandes
	_bandeau.monde = _monde
	_bandeau.reduction = float(_reglages.rendu.reduction)
	_bandeau.centre = Vector2(_terrain.centre_x, _terrain.centre_y)
	RenderingServer.viewport_set_measure_render_time(_monde.get_viewport_rid(), true)
	_bandeau.mesures = func() -> String:
		return "%.1f ms GPU · %.1f ms CPU · %dk triangles · %d appels · %d objets · ×%d · %d blocs" % [
				RenderingServer.viewport_get_measured_render_time_gpu(_monde.get_viewport_rid()),
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0 + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), _cadre.stretch_shrink, _terrain._blocs.size()]
	_calque.add_child(_bandeau)
	_calque.move_child(_bandeau, _commandes.get_index())  # sous les commandes, la carte et les missions
	_liste = Liste.new()
	_calque.add_child(_liste)
	var auto: Dictionary = _sauvegardes().get("auto", {})
	if _relance.has("reprise"):
		_reprendre(_relance.reprise)
	elif not auto.is_empty() and not _relance.has("depart"):
		_liste.ouvrir("Reprendre ?", [["Reprendre le dernier vol", auto.titre], ["Nouveau vol", "Départ de " + _depart.nom]],
				func(i: int) -> void:
					if i == 0:
						_reprendre(auto))
	_mode_libre(false)
	_orientation()


func _action(nom: String) -> void:
	match nom:
		"vue":
			_camera_avion.vue_suivante()
		"libre":
			_mode_libre(not _commandes.mode_libre)
		"recommencer":
			_avion.recommencer()
			_camera_avion.mode = CameraAvion.ORBITE
			_camera_avion.placer()
		"depart":
			_liste_departs()
		"sauver":
			_liste_sauvegardes(true)
		"reprendre":
			_liste_sauvegardes(false)
		"heure":
			_commandes.heure = _ambiance.mode_suivant()
			_annoncer("Heure : %s (%s)" % [_commandes.heure, _ambiance.heure_texte()], 2.0)
		"meteo":
			_commandes.meteo = _meteo.mode_suivant()
			_annoncer("Météo : %s" % _commandes.meteo if _meteo.mode != 0 else "Météo réelle : %s" % (_meteo.brut if _meteo.brut != "" else "en attente du bulletin"), 4.0)
		"qualite":
			if not _commandes.qualite_auto:
				_cadre.stretch_shrink = int(_reglages.rendu.reduction)
		"carte":
			_carte_nav.ouvrir(true)
		"masquer":
			_carte_nav.visible = not _commandes.masque
		"missions":
			_missions.ouvrir(true)
		"pilotage":
			_commandes.pilotage = _avion.niveau_suivant()
			_annoncer("Pilotage : %s" % _commandes.pilotage, 2.0)
		"son":
			_sons.actif = _commandes.son
		"carnet_vol":
			_missions.historique = true
			_missions.ouvrir(true)
		"carnet":
			_carnet.vitesse_kt = 150.0 if _avion.bimoteur else 95.0
			_carnet.ouvrir(true)
		"avion":
			if _avion.mesures.au_sol:
				_annoncer("Avion : " + _avion.avion_suivant(), 2.0)
				_camera_avion.mode = CameraAvion.ORBITE
				_camera_avion.placer()
			else:
				_annoncer("Changement d'avion au sol seulement", 2.0)
		"livree":
			_annoncer("Livrée : " + _avion.livree_suivante(), 1.5)
		"mini":
			_carte_nav.mini = not _carte_nav.mini
			_commandes.mini = _carte_nav.mini
			_commandes.queue_redraw()
			_carte_nav.queue_redraw()
		"volets":
			_annoncer("Volets %d°" % roundi(_avion.commandes.volets * 30), 1.5)


## Le bloc de départ est chargé : l'avion est (re)placé sur la piste.
## Écran de chargement : le vol commence quand tous les blocs autour du départ sont prêts
## (ou après 90 s si un bloc manque, dès que celui du départ est là).
func _chargement(delta: float) -> void:
	_attente_temps += delta
	var p := _terrain.progression_autour(_depart_pos)
	if _ecran_chargement == null:
		_ecran_chargement = _creer_ecran_chargement()
	_ecran_chargement.visible = true
	var barre: ColorRect = _ecran_chargement.find_child("barre", true, false)
	barre.size.x = 500.0 * (float(p.x) / maxf(p.y, 1))
	var texte: Label = _ecran_chargement.find_child("texte", true, false)
	texte.text = "%s\n%d / %d blocs prêts%s" % [_message, p.x, p.y, ("  ·  ↓ " + _donnees.progression()) if _donnees.en_attente() > 0 else ""]
	if (p.y > 0 and p.x >= p.y) or (_attente_temps > 90.0 and _terrain.bloc_detaille(_depart_pos)):
		_ecran_chargement.visible = false
		_depart_pret()


func _creer_ecran_chargement() -> Control:
	var couche := CanvasLayer.new()
	couche.layer = 10  # au-dessus des commandes et des listes
	add_child(couche)
	var ecran := ColorRect.new()
	ecran.color = Color(0.07, 0.09, 0.12)
	couche.add_child(ecran)
	ecran.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	ecran.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pile := VBoxContainer.new()
	pile.add_theme_constant_override("separation", 28)
	centre.add_child(pile)
	var titre := _etiquette(Instruments.police_fixe(), 48)
	titre.text = "SIMULATION DE VOL"
	titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	titre.reparent(pile)
	var fond := ColorRect.new()
	fond.name = "fond_barre"
	fond.color = Color(0.2, 0.22, 0.26)
	fond.custom_minimum_size = Vector2(500, 18)
	pile.add_child(fond)
	var barre := ColorRect.new()
	barre.name = "barre"
	barre.color = Color(0.9, 0.62, 0.2)
	barre.size = Vector2(0, 18)
	fond.add_child(barre)
	var texte := _etiquette(Instruments.police_fixe(), 24)
	texte.name = "texte"
	texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	texte.reparent(pile)
	return ecran


func _vibrer(force: float) -> void:
	if _commandes and _commandes.vibration:
		Input.vibrate_handheld(int(40.0 + 200.0 * force))


func _depart_pret() -> void:
	_attente_depart = false
	_attente_temps = 0.0
	if _avion == null:
		_preparer_avion()
		return
	_avion.definir_depart(_depart_lat, _depart_lon, _depart_cap)
	if _reprise.is_empty():
		_avion.recommencer()
	else:
		_avion.restaurer(_reprise.avion)
		_missions.restaurer(_reprise.get("mission", {}))
		if _reprise.get("destination", "") != "" and _missions.en_cours.is_empty():
			for ad in _aerodromes:
				if ad.oaci == _reprise.destination:
					_carte_nav.destination = ad
		if _reprise.has("route"):
			_carte_nav.route.restaurer(_reprise.route, _carte_nav.vent_dir)
		_reprise = {}
	_camera_avion.mode = CameraAvion.ORBITE
	_camera_avion.placer()
	_mode_libre(_commandes.mode_libre)


## Météo de l'aérodrome à METAR le plus proche (vérifié toutes les 30 s).
func _station_proche(p: Vector3, delta: float) -> void:
	_minuteur_station -= delta
	if _minuteur_station > 0.0:
		return
	_minuteur_station = 30.0
	var meilleur := {}
	var dmin := INF
	for ad in _aerodromes:
		if not ad.metar:
			continue
		var q := Geo.vers_jeu(ad.lat, ad.lon, _terrain.centre_x, _terrain.centre_y)
		var d := Vector2(p.x, p.z).distance_to(q)
		if d < dmin:
			dmin = d
			meilleur = ad
	if not meilleur.is_empty() and meilleur.oaci != _meteo.oaci:
		_meteo.changer_station(meilleur.oaci, meilleur.lat, meilleur.lon)


func _meteo_changee() -> void:
	var e := _meteo.etat
	_nuages.construire(e)
	var maxi := 0.0
	for c in e.couches:
		maxi = maxf(maxi, c.octas / 8.0)
	_ambiance.couverture = maxi
	RenderingServer.global_shader_parameter_set("couverture", maxi)
	RenderingServer.global_shader_parameter_set("vent_kt", float(e.vent_kt))
	if _carte_nav:
		_carte_nav.vent_dir = float(e.vent_dir)
	_ambiance._appliquer()
	_pluie.intensite = e.pluie
	var d := deg_to_rad(float(e.vent_dir))
	_pluie.vent = Vector3(-sin(d), 0.0, cos(d)) * float(e.vent_kt) * 0.514
	if _avion:
		_avion.vent = {"dir": e.vent_dir, "kt": e.vent_kt, "rafales": e.rafales_kt}
	Aerodrome.vent = {"dir": e.vent_dir, "kt": e.vent_kt}
	# brume de vallée : matin, vent faible, air proche de la saturation
	var matin := _ambiance.azimut < 180.0 and _ambiance.elevation > -3.0 and _ambiance.elevation < 14.0
	var ecart := float(e.temperature) - float(e.get("rosee", float(e.temperature) - 5.0))
	_env.fog_height_density = float(_reglages.lumiere.brume_densite) if matin and float(e.vent_kt) < 7.0 and ecart <= 2.5 else 0.0
	# visibilité réduite : rien à charger ni à dessiner au-delà
	var vis := float(e.visibilite_m)
	if _terrain:
		_terrain.rayon_meteo = clampf(vis + 3000.0, 6000.0, 1e9)
	for cam: Camera3D in [_camera, _camera_avion]:
		if cam:
			cam.far = clampf(vis * 3.0, 8000.0, 30000.0)


## Portrait : interface pensée pour 720 px de large ; la vue garde sa largeur (champ horizontal fixe).
func _orientation() -> void:
	var w := get_window()
	var portrait := w.size.y > w.size.x
	w.content_scale_size = Vector2i(720, 1280) if portrait else Vector2i(1280, 720)
	for cam: Camera3D in [_camera, _camera_avion]:
		if cam:
			cam.keep_aspect = Camera3D.KEEP_WIDTH if portrait else Camera3D.KEEP_HEIGHT
			cam.fov = float(_reglages.rendu.fov_portrait_largeur) if portrait else 75.0


func _mode_libre(libre: bool) -> void:
	_commandes.mode_libre = libre
	_commandes.queue_redraw()
	_avion.gele = libre
	_camera.set_process_unhandled_input(libre)
	if libre:
		_camera.global_position = _camera_avion.global_position
		_camera.current = true
	else:
		_camera_avion.current = true


func _annoncer(texte: String, duree: float) -> void:
	_bulle.text = texte
	_annonce_temps = duree


## Qualité automatique : un cran de pixels en plus après 4 s sous 50 images/s, un cran de moins après 10 s au-dessus de 58.
## Bimoteur : alerte si l'on descend près du sol, gaz réduits, train rentré.
var _alerte_train := 0.0


func _verifier_train(delta: float) -> void:
	_alerte_train -= delta
	var m := _avion.mesures
	if _avion.bimoteur and m.train < 0.5 and not m.au_sol and m.hauteur_sol_ft < 600.0 and m.vario_ftmin < -200.0 and _avion.commandes.gaz < 0.4 and _alerte_train <= 0.0:
		_annoncer("Train rentré !", 2.0)
		_alerte_train = 5.0


func _qualite(delta: float) -> void:
	if _commandes == null or not _commandes.qualite_auto or _avion == null or _avion.gele:
		return
	var fps := Engine.get_frames_per_second()
	var cible := Engine.max_fps if Engine.max_fps > 0 else 60
	_lent = _lent + delta if fps < cible * 0.83 else 0.0
	_rapide = _rapide + delta if fps > cible * 0.96 else 0.0
	var base := int(_reglages.rendu.reduction)
	if _lent > 4.0 and _cadre.stretch_shrink < base + 2:
		_cadre.stretch_shrink += 1
		_lent = 0.0
	elif _rapide > 10.0 and _cadre.stretch_shrink > base:
		_cadre.stretch_shrink -= 1
		_rapide = 0.0
	_bandeau.reduction = _cadre.stretch_shrink  # étiquette de destination : pixels du monde 3D


## Départ : liste des aérodromes (du plus proche), puis choix du seuil de piste.
func _liste_departs() -> void:
	var ici := _avion.global_position if _avion else _camera.global_position
	var dist := func(a) -> float: return Geo.vers_jeu(a.lat, a.lon, _terrain.centre_x, _terrain.centre_y).distance_to(Vector2(ici.x, ici.z))
	var regions := {}  # nom -> distance de son aérodrome le plus proche
	for a in _aerodromes:
		if a.pistes.size() > 0:
			var r: String = a.get("region", "Bretagne")
			regions[r] = minf(regions.get(r, INF), dist.call(a))
	var noms := regions.keys()
	noms.sort_custom(func(a, b): return regions[a] < regions[b])
	if noms.size() == 1:
		_departs_region(noms[0], dist)
		return
	_liste.ouvrir("Choisir la région", noms.map(func(r): return [r, "%d aérodromes · %d km" % [
			_aerodromes.filter(func(a): return a.get("region", "Bretagne") == r and a.pistes.size() > 0).size(), roundi(regions[r] / 1000.0)]]),
		func(i: int) -> void: _departs_region(noms[i], dist))


func _departs_region(region: String, dist: Callable) -> void:
	var liste := _aerodromes.filter(func(a): return a.pistes.size() > 0 and a.get("region", "Bretagne") == region)
	liste.sort_custom(func(a, b): return dist.call(a) < dist.call(b))
	var lignes := liste.map(func(a): return ["%s %s" % [a.oaci, a.nom], "%d km · %s" % [roundi(dist.call(a) / 1000.0),
			" · ".join(a.pistes.map(func(p): return "%s/%s %d m" % [p.noms[0], p.noms[1], p.longueur_m]))]])
	_liste.ouvrir("Choisir le départ", lignes, func(i: int) -> void:
		var ad: Dictionary = liste[i]
		var seuils := []
		for k in ad.pistes.size():
			for inverse in [false, true]:
				seuils.append([k, inverse])
		_liste.ouvrir("%s : piste" % ad.nom, seuils.map(func(s): return ["Piste " + ad.pistes[s[0]].noms[1 if s[1] else 0],
				"cap %03d° · %d m" % [roundi(fposmod(float(ad.pistes[s[0]].cap) + (180.0 if s[1] else 0.0), 360.0)), ad.pistes[s[0]].longueur_m]]),
			func(j: int) -> void:
				var q := Geo.l93(ad.lat, ad.lon)
				if Vector2(q[0] - _cx, q[1] - _cy).length() > 150000.0:  # loin de l'origine : relance centrée sur ce départ
					Missions.ecrire_partie({"aerodrome": ad.oaci})
					_relancer({"depart": [ad.oaci, seuils[j][0], seuils[j][1]]})
					return
				_choisir_depart(ad.oaci, seuils[j][0], seuils[j][1])
				_commandes.depart = _depart.nom
				_message = "Chargement de %s…" % _depart.nom
				_annoncer("Départ : %s, piste %s" % [_depart.nom, ad.pistes[seuils[j][0]].noms[1 if seuils[j][1] else 0]], 2.5)))


func _sauvegardes() -> Dictionary:
	var t := FileAccess.get_file_as_string(SAUVEGARDES)
	var d = JSON.parse_string(t) if t != "" else null
	return d if d is Dictionary else {}


## Sauvegarde du vol en cours dans l'emplacement `cle` (« 1 »..« 3 », « auto »).
func _sauver(cle: String) -> void:
	if _avion == null or _avion.gele:
		return
	var p := _avion.global_position
	var lieu := ""
	var dmin := INF
	for v in _carte_nav._villes:
		var d := Vector2(v.x, v.z).distance_to(Vector2(p.x, p.z))
		if d < dmin:
			dmin = d
			lieu = v.n
	var e := {"avion": _avion.etat_sauvegarde(), "mission": _missions.etat(), "centre": [_cx, _cy],
		"destination": _carte_nav.destination.get("oaci", ""), "route": _carte_nav.route.etat(), "heure": _ambiance.mode, "meteo": _meteo.mode,
		"titre": "%s · %d ft · %s" % [lieu if dmin < 8000 else "en vol", roundi(_avion.mesures.altitude_ft), Time.get_datetime_string_from_system(false, true).substr(5, 11).replace("T", " ")]}
	var tout := _sauvegardes()
	tout[cle] = e
	var f := FileAccess.open(SAUVEGARDES, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(tout))


func _liste_sauvegardes(ecrire: bool) -> void:
	var tout := _sauvegardes()
	var cles := ["1", "2", "3"] if ecrire else (["auto"] if tout.has("auto") else []) + ["1", "2", "3"].filter(func(c): return tout.has(c))
	if cles.is_empty():
		_annoncer("Aucune sauvegarde", 2.0)
		return
	var lignes := cles.map(func(c): return [("Dernier vol (automatique)" if c == "auto" else "Emplacement " + c),
			tout[c].titre if tout.has(c) else "vide"])
	_liste.ouvrir("Sauvegarder le vol" if ecrire else "Reprendre un vol", lignes, func(i: int) -> void:
		if ecrire:
			_sauver(cles[i])
			_annoncer("Vol sauvegardé (emplacement %s)" % cles[i], 2.0)
		else:
			_reprendre(tout[cles[i]]))


## Reprise : les blocs autour de la position sont chargés, puis l'avion est remis en vol (voir _depart_pret).
func _reprendre(e: Dictionary) -> void:
	var c: Array = e.get("centre", CENTRE_BRETAGNE)
	if absf(float(c[0]) - _cx) > 1.0 or absf(float(c[1]) - _cy) > 1.0:  # positions de la sauvegarde comptées depuis une autre origine
		_relancer({"reprise": e, "centre": c})
		return
	_reprise = e
	var a: Dictionary = e.avion
	var p := Geo.vers_jeu(a["position/lat-geod-deg"], a["position/long-gc-deg"], _terrain.centre_x, _terrain.centre_y)
	_depart_pos = Vector3(p.x, 0, p.y)
	for k in 12:  # heure et météo choisies (cycle borné)
		if _ambiance.mode == int(e.get("heure", 0)):
			break
		_commandes.heure = _ambiance.mode_suivant()
	if _meteo.mode != int(e.get("meteo", 0)) and int(e.get("meteo", 0)) < _meteo.MODES.size():
		_meteo.mode = int(e.get("meteo", 0)) - 1
		_commandes.meteo = _meteo.mode_suivant()
	_attente_depart = true
	_avion.gele = true
	_message = "Reprise du vol…"


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_sauver("auto")
