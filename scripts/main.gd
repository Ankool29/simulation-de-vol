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
var _pluie: ColorRect
var _env: Environment
var _info: Label
var _bulle: Label
var _terrain: Terrain
var _camera: CameraLibre
var _avion: Avion
var _camera_avion: CameraAvion
var _commandes: Commandes
var _calque: CanvasLayer
var _message := "Téléchargement des données…"
var _annonce_temps := 0.0


func _ready() -> void:
	_reglages = JSON.parse_string(FileAccess.get_file_as_string("res://reglages.json"))
	var fond := CanvasLayer.new()
	fond.layer = 0
	add_child(fond)
	var cadre := SubViewportContainer.new()
	cadre.stretch = true
	cadre.stretch_shrink = int(_reglages.rendu.reduction)
	cadre.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fond.add_child(cadre)
	cadre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_monde = SubViewport.new()
	_monde.msaa_3d = Viewport.MSAA_DISABLED
	cadre.add_child(_monde)
	_pluie = ColorRect.new()  # pluie à l'écran, par-dessus le monde pixelisé
	_pluie.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat_pluie := ShaderMaterial.new()
	mat_pluie.shader = preload("res://shaders/pluie.gdshader")
	_pluie.material = mat_pluie
	fond.add_child(_pluie)
	_pluie.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pluie.visible = false
	_decor()
	_calque = CanvasLayer.new()
	add_child(_calque)
	var police := Instruments.police_fixe()
	_info = _etiquette(police, 22)
	_info.position = Vector2(20, 14)
	_bulle = _etiquette(police, 24)
	_bulle.visible = false
	_donnees = Donnees.new()
	add_child(_donnees)
	_donnees.pret.connect(_construire)
	_donnees.erreur.connect(func(m: String) -> void: _message = m)
	_donnees.charger(_reglages.url_donnees, _reglages.zone, int(_reglages.version_donnees))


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
	var cam := _monde.get_camera_3d()
	if _camera and cam:
		_terrain.mettre_a_jour(cam.global_position, delta)
		var lieu := " · ALT %d m" % roundi(cam.global_position.y) if cam == _camera else " · " + str(_reglages.piste.nom)
		_info.text = "%s · %s%s · %d img/s\n%s" % [_ambiance.heure_texte(), _ambiance.moment(), lieu, Engine.get_frames_per_second(), _meteo.resume()]
	else:
		_info.text = _message + " " + _donnees.progression()
	_annonce_temps -= delta
	_bulle.visible = _annonce_temps > 0.0
	if _bulle.visible:
		var ecran := _calque.get_viewport().get_visible_rect().size
		_bulle.reset_size()
		_bulle.position = Vector2((ecran.x - _bulle.size.x) / 2, ecran.y - 190)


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
	env.glow_intensity = 0.3
	env.glow_hdr_threshold = 1.5
	_env = env
	var monde := WorldEnvironment.new()
	monde.environment = env
	_monde.add_child(monde)
	var soleil := DirectionalLight3D.new()
	_monde.add_child(soleil)
	_ambiance = Ambiance.new()
	add_child(_ambiance)
	_ambiance.preparer(env, soleil, _reglages.avion.depart_lat, _reglages.avion.depart_lon)
	_nuages = Nuages.new()
	_nuages.env = env
	_nuages.altitude_terrain_m = float(_reglages.meteo.altitude_aerodrome_m)
	_monde.add_child(_nuages)
	_meteo = Meteo.new()
	add_child(_meteo)
	_meteo.changee.connect(_meteo_changee)
	_meteo.preparer(_reglages.meteo.oaci, _reglages.avion.depart_lat, _reglages.avion.depart_lon)


func _construire(dossier: String) -> void:
	_message = "Construction du relief…"
	await get_tree().process_frame
	_terrain = Terrain.new()
	_monde.add_child(_terrain)
	_terrain.construire(dossier, _reglages.lod)
	_message = "Construction du décor…"
	await get_tree().process_frame
	var decor := Decor.new()
	_monde.add_child(decor)
	decor.construire(dossier, _terrain.tuile_m, _terrain.tuiles, _terrain.sous, _terrain.taille, _reglages.decor)
	var piste := Piste.new()
	_monde.add_child(piste)
	piste.construire(_terrain, _reglages.piste)
	var cam := CameraLibre.new()
	cam.reglages = _reglages.camera
	cam.terrain = _terrain
	cam.far = 30000.0
	cam.position = Vector3(0, float(_reglages.camera.altitude_depart), _terrain.taille * 0.45)
	_monde.add_child(cam)
	cam.current = true
	_camera = cam
	_preparer_avion()


func _preparer_avion() -> void:
	if not Avion.disponible():
		_annoncer("Modèle de vol JSBSim indisponible sur cet appareil : caméra libre seulement.", 8.0)
		return
	_avion = Avion.new()
	_monde.add_child(_avion)
	if not _avion.preparer(_terrain, _reglages.avion):
		_annoncer("JSBSim n'a pas pu charger l'avion : caméra libre seulement.", 8.0)
		_avion.queue_free()
		_avion = null
		return
	_avion.message.connect(func(t: String) -> void: _annoncer(t, 2.5))
	_camera_avion = CameraAvion.new()
	_camera_avion.avion = _avion
	_camera_avion.reglages = _reglages.camera_avion
	_camera_avion.far = 30000.0
	_monde.add_child(_camera_avion)
	_camera_avion.placer()
	var instruments := Instruments.new()
	instruments.avion = _avion
	_calque.add_child(instruments)
	_commandes = Commandes.new()
	_commandes.avion = _avion
	_commandes.heure = _ambiance.nom_mode()
	_meteo_changee()
	_calque.add_child(_commandes)
	_commandes.action.connect(_action)
	_mode_libre(false)


func _action(nom: String) -> void:
	match nom:
		"vue":
			_camera_avion.cockpit = not _camera_avion.cockpit
		"libre":
			_mode_libre(not _commandes.mode_libre)
		"recommencer":
			_avion.recommencer()
			_camera_avion.placer()
		"heure":
			_commandes.heure = _ambiance.mode_suivant()
			_annoncer("Heure : %s (%s)" % [_commandes.heure, _ambiance.heure_texte()], 2.0)
		"meteo":
			_commandes.meteo = _meteo.mode_suivant()
			_annoncer("Météo : %s" % _commandes.meteo if _meteo.mode != 0 else "Météo réelle : %s" % (_meteo.brut if _meteo.brut != "" else "en attente du bulletin"), 4.0)
		"volets":
			_annoncer("Volets %d°" % roundi(_avion.commandes.volets * 30), 1.5)


func _meteo_changee() -> void:
	var e := _meteo.etat
	_nuages.construire(e)
	var maxi := 0.0
	for c in e.couches:
		maxi = maxf(maxi, c.octas / 8.0)
	_ambiance.couverture = maxi
	_ambiance._appliquer()
	_pluie.visible = e.pluie > 0.0
	_pluie.material.set_shader_parameter("intensite", e.pluie)
	if _avion:
		_avion.vent = {"dir": e.vent_dir, "kt": e.vent_kt, "rafales": e.rafales_kt}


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
