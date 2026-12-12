extends Node3D
## Étape 1 : télécharge la zone si besoin, construit le relief, survol libre, compteur d'images/s.

var _reglages: Dictionary
var _donnees: Donnees
var _info: Label
var _terrain: Terrain
var _camera: CameraLibre
var _message := "Téléchargement des données…"


func _ready() -> void:
	_reglages = JSON.parse_string(FileAccess.get_file_as_string("res://reglages.json"))
	_decor()
	var calque := CanvasLayer.new()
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
	_donnees.charger(_reglages.url_donnees, _reglages.zone)


func _process(_delta: float) -> void:
	if _camera:
		var sol := _terrain.hauteur(_camera.global_position)
		_info.text = "%d img/s   altitude %d m   sol %d m" % [Engine.get_frames_per_second(), _camera.global_position.y, sol]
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
	_terrain.construire(dossier, int(_reglages.lod.pas_loin), float(_reglages.lod.distance_bascule))
	var cam := CameraLibre.new()
	cam.reglages = _reglages.camera
	cam.terrain = _terrain
	cam.far = 30000.0
	cam.position = Vector3(0, float(_reglages.camera.altitude_depart), _terrain.taille * 0.45)
	add_child(cam)
	cam.current = true
	_camera = cam
