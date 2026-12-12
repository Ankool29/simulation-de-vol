extends Node3D
## Télécharge la zone si besoin, construit relief, décor et avion ; bascule avion (poursuite/cockpit) ↔ caméra libre.

var _reglages: Dictionary
var _donnees: Donnees
var _info: Label
var _terrain: Terrain
var _camera: CameraLibre
var _avion: Avion
var _camera_avion: CameraAvion
var _commandes: Commandes
var _calque: CanvasLayer
var _message := "Téléchargement des données…"
var _annonce := ""
var _annonce_temps := 0.0


func _ready() -> void:
	_reglages = JSON.parse_string(FileAccess.get_file_as_string("res://reglages.json"))
	_decor()
	_calque = CanvasLayer.new()
	var calque := _calque
	_info = Label.new()
	_info.position = Vector2(24, 16)
	_info.add_theme_font_size_override("font_size", 28)
	_info.add_theme_color_override("font_outline_color", Color.BLACK)
	_info.add_theme_constant_override("outline_size", 6)
	calque.add_child(_info)
	add_child(calque)
	_donnees = Donnees.new()
	add_child(_donnees)
	_donnees.pret.connect(_construire)
	_donnees.erreur.connect(func(m: String) -> void: _message = m)
	_donnees.charger(_reglages.url_donnees, _reglages.zone, int(_reglages.version_donnees))


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if _camera and cam:
		_terrain.mettre_a_jour(cam.global_position, delta)
		_annonce_temps -= delta
		if _annonce_temps > 0.0:
			_info.text = _annonce
		elif cam == _camera:
			var sol := _terrain.hauteur(cam.global_position)
			_info.text = "%d img/s   altitude %d m   sol %d m" % [Engine.get_frames_per_second(), cam.global_position.y, sol]
		else:
			_info.text = "%d img/s" % Engine.get_frames_per_second()
	else:
		_info.text = _message + " " + _donnees.progression()


func _decor() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_density = float(_reglages.brouillard)
	env.fog_sky_affect = 0.0
	var monde := WorldEnvironment.new()
	monde.environment = env
	add_child(monde)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-55, 30, 0)
	soleil.light_energy = 0.7
	add_child(soleil)


func _construire(dossier: String) -> void:
	_message = "Construction du relief…"
	await get_tree().process_frame
	_terrain = Terrain.new()
	add_child(_terrain)
	_terrain.construire(dossier, _reglages.lod)
	_message = "Construction du décor…"
	await get_tree().process_frame
	var decor := Decor.new()
	add_child(decor)
	decor.construire(dossier, _terrain.tuile_m, _terrain.tuiles, _terrain.sous, _terrain.taille, _reglages.decor)
	var cam := CameraLibre.new()
	cam.reglages = _reglages.camera
	cam.terrain = _terrain
	cam.far = 30000.0
	cam.position = Vector3(0, float(_reglages.camera.altitude_depart), _terrain.taille * 0.45)
	add_child(cam)
	cam.current = true
	_camera = cam
	_preparer_avion()


func _preparer_avion() -> void:
	if not Avion.disponible():
		_annoncer("Modèle de vol JSBSim indisponible sur cet appareil : caméra libre seulement.", 8.0)
		return
	_avion = Avion.new()
	add_child(_avion)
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
	add_child(_camera_avion)
	_camera_avion.placer()
	var instruments := Instruments.new()
	instruments.avion = _avion
	_calque.add_child(instruments)
	_commandes = Commandes.new()
	_commandes.avion = _avion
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
	_annonce = texte
	_annonce_temps = duree
