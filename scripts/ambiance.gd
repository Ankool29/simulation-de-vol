class_name Ambiance
extends Node
## Heure et lumière : position réelle du soleil au-dessus de la zone (heure du téléphone ou heure choisie),
## couleurs du ciel, du brouillard et de la lumière interpolées selon la hauteur du soleil,
## paramètre global de shader `nuit` (0 jour, 1 nuit).

const MODES := [-1.0, 9.0, 13.0, 17.25, 21.0]  # -1 = heure réelle ; sinon heure locale du jour
const NOMS_MODES := ["réelle", "9 h", "13 h", "17 h 15", "21 h"]

# hauteur du soleil (degrés) -> [haut du ciel, horizon, lumière (couleur), énergie lumière, énergie ambiante]
const CLES := [
	[-12.0, Color8(8, 10, 22), Color8(22, 24, 40), Color8(120, 140, 200), 0.06, 0.18],
	[-4.0, Color8(34, 36, 70), Color8(110, 80, 104), Color8(200, 130, 140), 0.12, 0.3],
	[2.0, Color8(72, 82, 130), Color8(214, 132, 96), Color8(255, 150, 85), 0.6, 0.42],
	[7.0, Color8(80, 104, 156), Color8(222, 170, 120), Color8(255, 196, 135), 0.8, 0.5],  # heure dorée
	[12.0, Color8(86, 120, 176), Color8(176, 178, 186), Color8(255, 230, 200), 0.85, 0.6],
	[30.0, Color8(84, 128, 192), Color8(170, 188, 206), Color8(255, 250, 240), 1.0, 0.7],
]

var mode := 0
var couverture := 0.0  # 0 ciel clair, 1 couvert (réglé par la météo)
var elevation := 0.0
var azimut := 0.0
var nuit := 0.0
static var nuit_globale := 0.0  # lisible partout (le paramètre global de shader ne se relit pas hors éditeur)
var lat := 0.0
var lon := 0.0

var _env: Environment
var _ciel: ProceduralSkyMaterial
var _soleil: DirectionalLight3D
var _disque: DirectionalLight3D  # soleil dessiné dans le ciel : la lumière du décor, trop faible au crépuscule, en faisait une tache sombre
var _minuteur := 0.0


func preparer(env: Environment, soleil: DirectionalLight3D, latitude: float, longitude: float) -> void:
	_env = env
	_ciel = env.sky.sky_material
	_ciel.ground_curve = 1.0  # sous l'horizon, couleur de la brume gardée longtemps (sinon bande sombre au bout du décor, vu de haut)
	_soleil = soleil
	_soleil.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_disque = DirectionalLight3D.new()
	_disque.sky_mode = DirectionalLight3D.SKY_MODE_SKY_ONLY
	_disque.light_angular_distance = _soleil.light_angular_distance
	_soleil.add_sibling(_disque)
	lat = latitude
	lon = longitude
	_actualiser()


func mode_suivant() -> String:
	mode = (mode + 1) % MODES.size()
	_actualiser()
	return NOMS_MODES[mode]


func nom_mode() -> String:
	return NOMS_MODES[mode]


## Heure locale affichée "HH:MM".
func heure_texte() -> String:
	var t := Time.get_datetime_dict_from_system()
	if MODES[mode] < 0.0:
		return "%02d:%02d" % [t.hour, t.minute]
	var h: float = MODES[mode]
	return "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)]


func moment() -> String:
	if elevation > 6.0:
		return "jour"
	if elevation > -6.0:
		return "crépuscule"
	return "nuit"


func _process(delta: float) -> void:
	_minuteur -= delta
	if _minuteur <= 0.0:
		_actualiser()


func _actualiser() -> void:
	_minuteur = 5.0
	var unix := Time.get_unix_time_from_system()
	if MODES[mode] >= 0.0:  # même jour, heure locale choisie
		var t := Time.get_datetime_dict_from_system()
		unix += (float(MODES[mode]) - (t.hour + t.minute / 60.0 + t.second / 3600.0)) * 3600.0
	var s := soleil(unix, lat, lon)
	elevation = s.x
	azimut = s.y
	_appliquer()


func _appliquer() -> void:
	var a: Array = CLES[0]
	var b: Array = CLES[CLES.size() - 1]
	var k := 0.0
	if elevation <= CLES[0][0]:
		b = a
	elif elevation < b[0]:
		for i in CLES.size() - 1:
			if elevation < CLES[i + 1][0]:
				a = CLES[i]
				b = CLES[i + 1]
				k = (elevation - a[0]) / (b[0] - a[0])
				break
	else:
		a = b
	var haut: Color = a[1].lerp(b[1], k)
	var horizon: Color = a[2].lerp(b[2], k)
	var gris := couverture * 0.75  # temps couvert : ciel plus gris et plus sombre
	haut = haut.lerp(Color(haut.get_luminance(), haut.get_luminance(), haut.get_luminance()), gris).darkened(couverture * 0.25)
	horizon = horizon.lerp(Color(horizon.get_luminance(), horizon.get_luminance(), horizon.get_luminance()), gris).darkened(couverture * 0.2)
	_ciel.sky_top_color = haut
	_ciel.sky_horizon_color = horizon
	_ciel.ground_horizon_color = horizon
	_ciel.ground_bottom_color = haut.darkened(0.3)
	_env.fog_light_color = horizon
	_env.ambient_light_energy = lerpf(a[5], b[5], k)
	_soleil.light_color = a[3].lerp(b[3], k)
	_soleil.light_energy = lerpf(a[4], b[4], k) * (1.0 - 0.6 * couverture)
	# vers le soleil : x est, y haut, z sud ; la nuit, lumière faible venant du haut (clair de lune)
	var el := deg_to_rad(maxf(elevation, 25.0 if elevation < -4.0 else 2.0))
	var az := deg_to_rad(azimut)
	var vers_soleil := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	_soleil.global_basis = Basis.looking_at(-vers_soleil, Vector3.UP if absf(vers_soleil.y) < 0.99 else Vector3.BACK)
	_disque.visible = elevation > -1.0 and couverture < 0.7
	if _disque.visible:
		var bas := clampf(inverse_lerp(12.0, 2.0, elevation), 0.0, 1.0)  # près de l'horizon : plus vif que le ciel
		_disque.light_color = _soleil.light_color
		_disque.light_energy = maxf(_soleil.light_energy, lerpf(1.0, 2.0, bas) * (1.0 - 0.6 * couverture))
		var ed := deg_to_rad(elevation)
		_disque.global_basis = Basis.looking_at(-Vector3(sin(az) * cos(ed), sin(ed), -cos(az) * cos(ed)), Vector3.UP if absf(sin(ed)) < 0.99 else Vector3.BACK)
	nuit = clampf(inverse_lerp(3.0, -6.0, elevation), 0.0, 1.0)
	nuit_globale = nuit
	RenderingServer.global_shader_parameter_set("nuit", nuit)


## (hauteur, azimut depuis le nord, sens horaire) du soleil en degrés ; formules simplifiées (précision ~0,5°).
static func soleil(unix: float, latitude: float, longitude: float) -> Vector2:
	var n := unix / 86400.0 + 2440587.5 - 2451545.0
	var l := fposmod(280.460 + 0.9856474 * n, 360.0)
	var g := deg_to_rad(fposmod(357.528 + 0.9856003 * n, 360.0))
	var lam := deg_to_rad(l + 1.915 * sin(g) + 0.020 * sin(2.0 * g))
	var eps := deg_to_rad(23.439 - 0.0000004 * n)
	var dec := asin(sin(eps) * sin(lam))
	var ra := atan2(cos(eps) * sin(lam), cos(lam))
	var gmst := fposmod(280.46061837 + 360.98564736629 * n, 360.0)
	var ha := deg_to_rad(gmst + longitude) - ra
	var la := deg_to_rad(latitude)
	var el := asin(sin(la) * sin(dec) + cos(la) * cos(dec) * cos(ha))
	var az := atan2(sin(ha), cos(ha) * sin(la) - tan(dec) * cos(la)) + PI
	return Vector2(rad_to_deg(el), fposmod(rad_to_deg(az), 360.0))
