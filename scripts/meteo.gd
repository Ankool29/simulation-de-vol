class_name Meteo
extends Node
## Météo : METAR réel de l'aérodrome (aviationweather.gov), secours Open-Meteo, ou temps choisi.
## État : vent (direction d'où il vient, kt, rafales), visibilité (m), couches [{octas, base_ft (sol)}], pluie 0..1.

signal changee

const MODES := ["réelle", "beau", "nuageux", "couvert", "pluie"]
const OCTAS := {"FEW": 2, "SCT": 4, "BKN": 6, "OVC": 8, "VV": 8}
const MANUELS := {
	"beau": {"vent_dir": 80.0, "vent_kt": 5.0, "rafales_kt": 0.0, "visibilite_m": 40000.0, "couches": [], "pluie": 0.0, "temperature": 15.0},
	"nuageux": {"vent_dir": 250.0, "vent_kt": 10.0, "rafales_kt": 0.0, "visibilite_m": 25000.0,
		"couches": [{"octas": 4, "base_ft": 2500.0}, {"octas": 2, "base_ft": 4500.0}], "pluie": 0.0, "temperature": 13.0},
	"couvert": {"vent_dir": 220.0, "vent_kt": 15.0, "rafales_kt": 0.0, "visibilite_m": 10000.0,
		"couches": [{"octas": 8, "base_ft": 1500.0}], "pluie": 0.0, "temperature": 10.0},
	"pluie": {"vent_dir": 230.0, "vent_kt": 18.0, "rafales_kt": 28.0, "visibilite_m": 4000.0,
		"couches": [{"octas": 8, "base_ft": 900.0}, {"octas": 6, "base_ft": 3000.0}], "pluie": 0.8, "temperature": 9.0},
}

var mode := 0
var etat := {}
var source := "en attente"
var brut := ""
var oaci := "LFRQ"
var lat := 0.0
var lon := 0.0
var _http: HTTPRequest
var _minuteur := 0.0
var _essai_secours := false


func preparer(code_oaci: String, latitude: float, longitude: float) -> void:
	oaci = code_oaci
	lat = latitude
	lon = longitude
	etat = MANUELS["beau"].duplicate(true)
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	add_child(_http)
	_http.request_completed.connect(_recu)
	_demander()


## Station proche de l'avion ; sa position sert au secours Open-Meteo.
func changer_station(code_oaci: String, latitude: float, longitude: float) -> void:
	oaci = code_oaci
	lat = latitude
	lon = longitude
	if mode == 0:
		_http.cancel_request()
		_demander()


func mode_suivant() -> String:
	mode = (mode + 1) % MODES.size()
	if mode == 0:
		_demander()
	else:
		etat = MANUELS[MODES[mode]].duplicate(true)
		source = "manuel"
		changee.emit()
	return MODES[mode]


## Ligne courte : « LFRQ 9°C couvert 200°/14 kt ».
func resume() -> String:
	var ciel := "ciel clair"
	var maxi := 0
	for c in etat.couches:
		maxi = maxi if maxi > int(c.octas) else int(c.octas)
	if maxi >= 8:
		ciel = "couvert"
	elif maxi >= 5:
		ciel = "très nuageux"
	elif maxi >= 3:
		ciel = "nuageux"
	elif maxi >= 1:
		ciel = "quelques nuages"
	if etat.pluie > 0.0:
		ciel += ", pluie"
	var vent := "%03d°/%d kt" % [roundi(etat.vent_dir), roundi(etat.vent_kt)]
	if etat.rafales_kt > etat.vent_kt:
		vent += " raf. %d" % roundi(etat.rafales_kt)
	var nom := oaci if source.begins_with("METAR") else ("Open-Meteo" if source == "Open-Meteo" else "Météo choisie")
	return "%s %d°C %s %s" % [nom, roundi(etat.temperature), ciel, vent]


func _process(delta: float) -> void:
	if mode != 0:
		return
	_minuteur -= delta
	if _minuteur <= 0.0:
		_demander()


func _demander() -> void:
	_minuteur = 1800.0
	_essai_secours = false
	if _http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
		_http.request("https://aviationweather.gov/api/data/metar?ids=%s&format=json" % oaci)


func _secours() -> void:
	_essai_secours = true
	_http.cancel_request()
	_http.request("https://api.open-meteo.com/v1/forecast?latitude=%f&longitude=%f&current=temperature_2m,cloud_cover,cloud_cover_low,cloud_cover_mid,precipitation,weather_code,wind_speed_10m,wind_direction_10m,wind_gusts_10m&wind_speed_unit=kn" % [lat, lon])


func _recu(resultat: int, code: int, _entetes: PackedStringArray, corps: PackedByteArray) -> void:
	var ok := resultat == HTTPRequest.RESULT_SUCCESS and code == 200
	var donnees = JSON.parse_string(corps.get_string_from_utf8()) if ok else null
	if not _essai_secours:
		if donnees is Array and not donnees.is_empty() and donnees[0] is Dictionary:
			appliquer_metar(donnees[0])
		else:
			_secours.call_deferred()
		return
	if donnees is Dictionary and donnees.has("current"):
		appliquer_open_meteo(donnees.current)
	else:
		source = "indisponible"
		changee.emit()


func appliquer_metar(m: Dictionary) -> void:
	var e := MANUELS["beau"].duplicate(true)
	e.vent_dir = _nombre(m.get("wdir"), 0.0)  # « VRB » -> 0
	e.vent_kt = _nombre(m.get("wspd"), 0.0)
	e.rafales_kt = _nombre(m.get("wgst"), 0.0)
	e.temperature = _nombre(m.get("temp"), 10.0)
	e.rosee = _nombre(m.get("dewp"), e.temperature - 5.0)
	var v = m.get("visib")
	if v is float or v is int:
		e.visibilite_m = clampf(v * 1609.0, 200.0, 40000.0)
	elif v is String:  # « 6+ » ou « 10+ » milles
		e.visibilite_m = 30000.0 if v.ends_with("+") else clampf(v.to_float() * 1609.0, 200.0, 40000.0)
	e.couches = []
	for c in m.get("clouds", []):
		if c is Dictionary and OCTAS.has(c.get("cover", "")) and c.get("base") != null:
			e.couches.append({"octas": OCTAS[c.cover], "base_ft": _nombre(c.base, 3000.0)})
	var temps := str(m.get("wxString", "")) if m.get("wxString") != null else ""
	e.pluie = 0.0
	for p in ["RA", "DZ", "SN", "SH", "GR"]:
		if p in temps:
			e.pluie = 1.0 if "+" in temps else (0.4 if "-" in temps else 0.7)
	etat = e
	brut = str(m.get("rawOb", ""))
	source = "METAR " + oaci
	changee.emit()


func appliquer_open_meteo(c: Dictionary) -> void:
	var e := MANUELS["beau"].duplicate(true)
	e.vent_dir = float(c.get("wind_direction_10m", 0))
	e.vent_kt = float(c.get("wind_speed_10m", 0))
	e.rafales_kt = float(c.get("wind_gusts_10m", 0))
	e.temperature = float(c.get("temperature_2m", 10))
	e.couches = []
	var bas := float(c.get("cloud_cover_low", 0))
	var moyen := float(c.get("cloud_cover_mid", 0))
	if bas > 5:
		e.couches.append({"octas": roundi(bas / 12.5), "base_ft": 2000.0})
	if moyen > 5:
		e.couches.append({"octas": roundi(moyen / 12.5), "base_ft": 7000.0})
	var p := float(c.get("precipitation", 0))
	e.pluie = clampf(p / 3.0, 0.3, 1.0) if p > 0.05 else 0.0
	e.visibilite_m = 6000.0 if e.pluie > 0.0 else 25000.0
	etat = e
	brut = "Open-Meteo : nuages bas %d %%, moyens %d %%, précipitations %.1f mm" % [bas, moyen, p]
	source = "Open-Meteo"
	changee.emit()


static func _nombre(v, defaut: float) -> float:
	return float(v) if v is float or v is int else defaut
