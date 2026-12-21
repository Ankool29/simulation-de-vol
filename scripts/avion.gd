class_name Avion
extends Node3D
## Avion piloté par JSBSim (extension « vol », classe JSBSimFDM) : commandes -> JSBSim, JSBSim -> position et attitude.
## L'origine du nœud est le centre de gravité ; avant = -Z, haut = +Y.

const PIEDS := 0.3048

signal message(texte: String)
signal touche(vario_ftmin: float)  # toucher des roues en vol (pas au roulage)

var commandes := {"manche_x": 0.0, "manche_y": 0.0, "gaz": 0.0, "palonnier": 0.0, "freins": 0.0, "volets": 0.0, "trim": 0.0, "train": 1.0}
var mesures := {"vitesse_kt": 0.0, "altitude_ft": 0.0, "cap_deg": 0.0, "vario_ftmin": 0.0, "hauteur_sol_ft": 0.0, "regime": 0.0, "regime2": 0.0,
	"au_sol": true, "train": 1.0}
const TYPES := {"c172x": "Cessna 172", "c310": "Cessna 310"}
const FICHIER_TYPE := "user://avion.txt"
var type_avion := "c172x"
var bimoteur := false
var _base := {}  # réglages communs (reglages.avion), complétés par reglages.avions[type]
var _avions := {}
var gele := false  # vrai en caméra libre : la simulation est en pause
var vent := {"dir": 0.0, "kt": 0.0, "rafales": 0.0}  # d'où vient le vent (degrés vrais), force, rafales
var _temps := 0.0
var roulis := 0.0  # radians, positif = aile droite basse
var tangage := 0.0  # radians, positif = nez haut

var _fdm: RefCounted
var _terrain: Carte
var _reglages: Dictionary
var _convergence := 0.0
var _modele: ModeleAvion
var _feux_avion: Array[Node3D] = []
var _demarreur := false
var _phare: SpotLight3D
var _attente_crash := 0.0
var _cap_tenu := 0.0  # aide au roulage : cap à tenir au sol quand le palonnier est relâché
var _assiette_tenue := 0.0  # aide au pilotage : assiette (rad) tenue quand le manche est au neutre en tangage
var _integrale := 0.0
var _integrale_lacet := 0.0
var _integrale_roulis := 0.0
var _profondeur := 0.0  # dernière commande de profondeur envoyée


static func disponible() -> bool:
	return ClassDB.class_exists("JSBSimFDM")


func preparer(terrain: Carte, reglages: Dictionary, avions := {}) -> bool:
	_terrain = terrain
	_base = reglages
	_avions = avions
	var t := FileAccess.get_file_as_string(FICHIER_TYPE).strip_edges() if FileAccess.file_exists(FICHIER_TYPE) else ""
	return _charger_type(t if TYPES.has(t) else String(reglages.modele))


## Charge le modèle de vol et le modèle 3D d'un type d'avion, puis repart au seuil de piste.
func _charger_type(t: String) -> bool:
	var depart := {"depart_lat": _base.depart_lat, "depart_lon": _base.depart_lon, "depart_cap": _base.depart_cap}
	if not _reglages.is_empty():
		depart = {"depart_lat": _reglages.depart_lat, "depart_lon": _reglages.depart_lon, "depart_cap": _reglages.depart_cap}
	_reglages = _base.duplicate(true)
	_reglages.merge(_avions.get(t, {}), true)
	_reglages.merge(depart, true)
	type_avion = t
	bimoteur = t == "c310"
	if _modele:
		_modele.queue_free()
	_construire_modele()
	var racine := _copier_donnees_jsbsim()
	_fdm = ClassDB.instantiate("JSBSimFDM")
	if not _fdm.charger(racine, t, 1.0 / float(_reglages.frequence)):
		return false
	commandes.train = 1.0
	recommencer()
	return true


## Avion suivant (menu, au sol) ; renvoie son nom.
func avion_suivant() -> String:
	var liste := TYPES.keys()
	var t: String = liste[(liste.find(type_avion) + 1) % liste.size()]
	var f := FileAccess.open(FICHIER_TYPE, FileAccess.WRITE)
	if f:
		f.store_string(t)
	_charger_type(t)
	return TYPES[t]


## Nouveau point de départ (seuil de piste, cap vrai) ; prend effet au prochain `recommencer()`.
func definir_depart(lat: float, lon: float, cap: float) -> void:
	_reglages.depart_lat = lat
	_reglages.depart_lon = lon
	_reglages.depart_cap = cap


## Charge à bord en livres : copilote, passager 1, passager 2, bagages (masses ponctuelles 1 à 4 de c172x).
## Sans argument : charge d'origine du modèle.
func charger(lbs := [140.0, 130.0, 106.0, 120.0]) -> void:
	if _fdm == null:
		return
	for i in 4:
		_fdm.ecrire("inertia/pointmass-weight-lbs[%d]" % (i + 1), float(lbs[i]))


## État complet pour une sauvegarde en vol (position, attitude, vitesses du corps, commandes).
func etat_sauvegarde() -> Dictionary:
	var e := {}
	for k in ["position/lat-geod-deg", "position/long-gc-deg", "position/h-sl-ft", "attitude/psi-deg", "attitude/theta-deg", "attitude/phi-deg",
			"velocities/u-fps", "velocities/v-fps", "velocities/w-fps", "velocities/p-rad_sec", "velocities/q-rad_sec", "velocities/r-rad_sec"]:
		e[k] = _fdm.lire(k)
	e.commandes = commandes.duplicate()
	e.au_sol = mesures.au_sol
	return e


## Remet l'avion dans un état sauvegardé (moteur en marche, commandes restituées).
func restaurer(e: Dictionary) -> void:
	var c := {"ic/lat-geod-deg": "position/lat-geod-deg", "ic/long-gc-deg": "position/long-gc-deg", "ic/h-sl-ft": "position/h-sl-ft",
		"ic/psi-true-deg": "attitude/psi-deg", "ic/theta-deg": "attitude/theta-deg", "ic/phi-deg": "attitude/phi-deg",
		"ic/u-fps": "velocities/u-fps", "ic/v-fps": "velocities/v-fps", "ic/w-fps": "velocities/w-fps",
		"ic/p-rad_sec": "velocities/p-rad_sec", "ic/q-rad_sec": "velocities/q-rad_sec", "ic/r-rad_sec": "velocities/r-rad_sec"}
	var p := Geo.vers_jeu(e["position/lat-geod-deg"], e["position/long-gc-deg"], _terrain.centre_x, _terrain.centre_y)
	_fdm.ecrire("ic/terrain-elevation-ft", _terrain.hauteur_lisse(Vector3(p.x, 0, p.y)) / PIEDS)
	for k in c:
		_fdm.ecrire(k, float(e[c[k]]))
	_fdm.initialiser()
	_fdm.ecrire("propulsion/set-running", -1)
	if bimoteur:  # c310 : magnétos et démarreur, coupé dès que les moteurs tournent (voir _physics_process)
		_fdm.ecrire("propulsion/magneto_cmd", 3)
		_fdm.ecrire("propulsion/starter_cmd", 1)
		_demarreur = true
	_fdm.ecrire("fcs/mixture-cmd-norm", 1.0)
	_fdm.ecrire("fcs/mixture-cmd-norm[1]", 1.0)
	for k in e.commandes:
		commandes[k] = e.commandes[k]
	_integrale = 0.0
	_integrale_roulis = 0.0
	_integrale_lacet = 0.0
	_attente_crash = 0.0
	_lire_etat()
	_cap_tenu = mesures.cap_deg


func recommencer() -> void:
	var r := _reglages
	var p := Geo.vers_jeu(r.depart_lat, r.depart_lon, _terrain.centre_x, _terrain.centre_y)
	var sol := _terrain.hauteur_lisse(Vector3(p.x, 0, p.y)) / PIEDS
	_fdm.ecrire("ic/lat-geod-deg", r.depart_lat)
	_fdm.ecrire("ic/long-gc-deg", r.depart_lon)
	_fdm.ecrire("ic/terrain-elevation-ft", sol)
	_fdm.ecrire("ic/h-agl-ft", float(r.hauteur_roues_ft))
	_fdm.ecrire("ic/psi-true-deg", r.depart_cap)
	_fdm.ecrire("ic/theta-deg", 0.0)
	_fdm.ecrire("ic/phi-deg", 0.0)
	var d := deg_to_rad(float(vent.dir))  # vent connu avant l'initialisation : l'avion part immobile par rapport au sol
	_fdm.ecrire("atmosphere/wind-north-fps", -cos(d) * float(vent.kt) * 1.68781)
	_fdm.ecrire("atmosphere/wind-east-fps", -sin(d) * float(vent.kt) * 1.68781)
	_fdm.ecrire("ic/vg-kts", 0.0)  # vitesse sol nulle (vc nulle = reculer à la vitesse du vent)
	_fdm.initialiser()
	_fdm.ecrire("propulsion/set-running", -1)
	if bimoteur:  # c310 : magnétos et démarreur, coupé dès que les moteurs tournent (voir _physics_process)
		_fdm.ecrire("propulsion/magneto_cmd", 3)
		_fdm.ecrire("propulsion/starter_cmd", 1)
		_demarreur = true
	_fdm.ecrire("fcs/mixture-cmd-norm", 1.0)
	_fdm.ecrire("fcs/mixture-cmd-norm[1]", 1.0)
	commandes.gaz = 0.0
	commandes.volets = 0.0
	commandes.trim = 0.0
	_integrale = 0.0
	_integrale_roulis = 0.0
	_integrale_lacet = 0.0
	_profondeur = 0.0
	_attente_crash = 0.0
	_lire_etat()
	_cap_tenu = mesures.cap_deg


func _physics_process(delta: float) -> void:
	if _fdm == null or gele:
		return
	if _attente_crash > 0.0:
		_attente_crash -= delta
		if _attente_crash <= 0.0:
			recommencer()
		return
	var r := _reglages
	var lat := _courbe(commandes.manche_x, r.zone_morte, 1.0)
	var tang := _courbe(commandes.manche_y, r.zone_morte, 1.0)
	var theta: float = _fdm.lire("attitude/theta-rad")
	var ailerons := lat * float(r.autorite_ailerons)
	if r.aide_pilotage and not mesures.au_sol:
		# roulis : le manche commande une inclinaison (lâché = ailes à plat) ; PID sur l'inclinaison
		var e_phi := lat * deg_to_rad(float(r.inclinaison_max)) - roulis
		_integrale_roulis = clampf(_integrale_roulis + e_phi * delta * float(r.roulis_ki), -0.6, 0.6)
		ailerons = clampf(e_phi * float(r.roulis_kp) + _integrale_roulis - _fdm.lire("velocities/p-rad_sec") * float(r.roulis_kd), -1.0, 1.0)
		# tangage : le manche commande une vitesse de tangage (lâché = assiette tenue), tirer = cabrer
		var amax := deg_to_rad(float(r.assiette_max))
		_assiette_tenue = clampf(_assiette_tenue - tang * deg_to_rad(float(r.taux_tangage)) * delta, -amax, amax)
		var cible := _assiette_tenue - deg_to_rad(maxf(float(r.vitesse_mini_kt) - mesures.vitesse_kt, 0.0) * 0.8)  # protection décrochage
		var e := theta - cible
		_integrale = clampf(_integrale + e * delta * float(r.tenue_ki), -0.6, 0.6)
		_profondeur = clampf(e * float(r.tenue_kp) + _integrale + _fdm.lire("velocities/q-rad_sec") * float(r.tenue_kd), -1.0, 1.0)
	else:
		_assiette_tenue = theta
		_profondeur = tang * float(r.autorite_profondeur)
		_integrale = _profondeur
		_integrale_roulis = 0.0
	var lat_sortie := ailerons
	_fdm.ecrire("fcs/aileron-cmd-norm", lat_sortie)
	_fdm.ecrire("fcs/elevator-cmd-norm", _profondeur)
	var palonnier: float = commandes.palonnier
	if commandes.palonnier != 0.0 or not mesures.au_sol:
		_cap_tenu = mesures.cap_deg
	elif _reglages.aide_roulage:
		palonnier = clampf(wrapf(_cap_tenu - mesures.cap_deg, -180.0, 180.0) * float(_reglages.aide_roulage_gain), -1.0, 1.0)
	var freins_g: float = commandes.freins
	var freins_d: float = commandes.freins
	if mesures.au_sol and mesures.vitesse_kt < float(_reglages.freinage_diff_kt):  # freinage différentiel au palonnier
		freins_g = maxf(freins_g, maxf(-palonnier, 0.0) * 0.5)  # aussi pour la tenue d'axe automatique
		freins_d = maxf(freins_d, maxf(palonnier, 0.0) * 0.5)
	if commandes.palonnier == 0.0 and not mesures.au_sol and _reglages.aide_conjugaison:
		# conjugaison automatique : le gouvernail annule le dérapage (PI sur l'angle de dérapage, en degrés)
		var beta := rad_to_deg(_fdm.lire("aero/beta-rad"))
		_integrale_lacet = clampf(_integrale_lacet + beta * delta * float(_reglages.conjugaison_ki), -0.6, 0.6)
		palonnier = clampf(beta * float(_reglages.conjugaison_kp) + _integrale_lacet, -1.0, 1.0)
	else:
		_integrale_lacet = palonnier  # reprise sans à-coup au décollage
	_fdm.ecrire("fcs/rudder-cmd-norm", -palonnier)  # dans ce modèle JSBSim, positif = nez à gauche
	_fdm.ecrire("fcs/steer-cmd-norm", -palonnier)
	_fdm.ecrire("ap/attitude_hold", 0.0)
	_fdm.ecrire("fcs/throttle-cmd-norm", commandes.gaz)
	_fdm.ecrire("fcs/flap-cmd-norm", commandes.volets)
	if bimoteur:
		if _demarreur and mesures.regime > 600.0 and mesures.regime2 > 600.0:
			_fdm.ecrire("propulsion/starter_cmd", 0)
			_demarreur = false
		_fdm.ecrire("fcs/throttle-cmd-norm[1]", commandes.gaz)
		_fdm.ecrire("fcs/advance-cmd-norm", 1.0)
		_fdm.ecrire("fcs/advance-cmd-norm[1]", 1.0)
		_fdm.ecrire("gear/gear-cmd-norm", 1.0 if mesures.au_sol else commandes.train)  # pas de rentrée au sol
	_fdm.ecrire("fcs/pitch-trim-cmd-norm", commandes.trim)
	_fdm.ecrire("fcs/left-brake-cmd-norm", freins_g)
	_fdm.ecrire("fcs/right-brake-cmd-norm", freins_d)
	_fdm.ecrire("position/terrain-elevation-asl-ft", _terrain.hauteur_lisse(position) / PIEDS)
	# vent : rafales irrégulières, un peu plus fort en altitude ; repère NED (vers où il souffle)
	_temps += delta
	var bouffee := maxf(0.0, sin(_temps * 0.7) * 0.6 + sin(_temps * 1.9 + 1.3) * 0.4)
	var force: float = lerpf(vent.kt, maxf(vent.rafales, vent.kt), bouffee) * (1.0 + 0.3 * clampf(mesures.hauteur_sol_ft / 1500.0, 0.0, 1.0))
	var d := deg_to_rad(float(vent.dir))
	var vn := -cos(d) * force * 1.68781
	var ve := -sin(d) * force * 1.68781
	if mesures.au_sol:
		# au sol, un vent arrière plus rapide que l'avion ferait circuler l'air à l'envers : les tables
		# aérodynamiques du modèle n'en tiennent pas compte (queue soulevée, avion retourné). On l'écrête.
		var psi: float = _fdm.lire("attitude/psi-rad")
		var fn := cos(psi)
		var fe := sin(psi)
		var arriere := vn * fn + ve * fe
		var sol: float = maxf(_fdm.lire("velocities/v-north-fps") * fn + _fdm.lire("velocities/v-east-fps") * fe, 0.0)
		if arriere > sol:
			vn -= (arriere - sol) * fn
			ve -= (arriere - sol) * fe
	_fdm.ecrire("atmosphere/wind-north-fps", vn)
	_fdm.ecrire("atmosphere/wind-east-fps", ve)
	_fdm.avancer(delta)
	_lire_etat()
	_verifier_crash()


## Zone morte au centre puis courbe progressive (fin autour du neutre), limitée à `autorite`.
func _courbe(v: float, zone: float, autorite: float) -> float:
	var a := absf(v)
	if a < zone:
		return 0.0
	var x := (a - zone) / (1.0 - zone)
	var expo := float(_reglages.expo)
	return signf(v) * ((1.0 - expo) * x + expo * x * x * x) * autorite


func _process(delta: float) -> void:
	if _modele and _fdm:
		_modele.animer(_fdm.lire("fcs/left-aileron-pos-rad"), _fdm.lire("fcs/right-aileron-pos-rad"), _fdm.lire("fcs/elevator-pos-rad"),
				_fdm.lire("fcs/rudder-pos-rad"), _fdm.lire("fcs/flap-pos-norm"), mesures.regime, delta, mesures.regime2, mesures.train)
		if _modele.vue_interieure:
			_modele.tableau(mesures, commandes, _fdm.lire("attitude/phi-rad"), _fdm.lire("attitude/theta-rad"),
					_fdm.lire("velocities/psidot-rad_sec"), _fdm.lire("accelerations/Ny"))


func vue_cockpit(v: bool) -> void:
	if _modele:
		_modele.vue_cockpit(v)


func oeil_cockpit() -> Vector3:
	return _modele.oeil() if _modele else Vector3(-0.3, 0.66, -0.45)


const LIVREE := "user://livree.txt"


static func livree_sauvee() -> int:
	return int(FileAccess.get_file_as_string(LIVREE)) if FileAccess.file_exists(LIVREE) else 0


## Livrée suivante (bouton du menu), gardée d'une partie à l'autre ; renvoie son nom.
func livree_suivante() -> String:
	var n := (_modele.livree + 1) % ModeleAvion.LIVREES.size()
	_modele.construire(n)
	var f := FileAccess.open(LIVREE, FileAccess.WRITE)
	if f:
		f.store_string(str(n))
	return ModeleAvion.LIVREES[n].nom


func _lire_etat() -> void:
	var lat: float = _fdm.lire("position/lat-geod-deg")
	var lon: float = _fdm.lire("position/long-gc-deg")
	var p := Geo.vers_jeu(lat, lon, _terrain.centre_x, _terrain.centre_y)
	_convergence = Geo.convergence(lat, lon)
	position = Vector3(p.x, _fdm.lire("position/h-sl-ft") * PIEDS, p.y)
	var cap: float = _fdm.lire("attitude/psi-rad") + _convergence
	basis = Basis(Vector3.UP, -cap) * Basis(Vector3.RIGHT, _fdm.lire("attitude/theta-rad")) * Basis(Vector3.FORWARD, _fdm.lire("attitude/phi-rad"))
	mesures.vitesse_kt = _fdm.lire("velocities/vc-kts")
	mesures.altitude_ft = _fdm.lire("position/h-sl-ft")
	mesures.cap_deg = fposmod(rad_to_deg(_fdm.lire("attitude/psi-rad")), 360.0)
	mesures.vario_ftmin = _fdm.lire("velocities/h-dot-fps") * 60.0
	mesures.hauteur_sol_ft = _fdm.lire("position/h-agl-ft")
	mesures.regime = _fdm.lire("propulsion/engine/engine-rpm")
	mesures.regime2 = _fdm.lire("propulsion/engine[1]/engine-rpm") if bimoteur else mesures.regime
	mesures.train = _fdm.lire("gear/gear-pos-norm") if bimoteur else 1.0
	roulis = _fdm.lire("attitude/phi-rad")
	tangage = _fdm.lire("attitude/theta-rad")
	var etait_au_sol: bool = mesures.au_sol
	mesures.au_sol = _fdm.lire("gear/unit[0]/WOW") > 0.5 or _fdm.lire("gear/unit[1]/WOW") > 0.5 or _fdm.lire("gear/unit[2]/WOW") > 0.5
	if etait_au_sol != mesures.au_sol and _attente_crash <= 0.0 and mesures.vitesse_kt > 30.0:
		message.emit("Décollage" if not mesures.au_sol else "Toucher des roues, %d ft/min" % roundi(mesures.vario_ftmin))
		if mesures.au_sol:
			touche.emit(mesures.vario_ftmin)
	if _phare:
		_phare.visible = Ambiance.nuit_globale > 0.3


func _verifier_crash() -> void:
	var agl: float = mesures.hauteur_sol_ft
	var phi := absf(rad_to_deg(_fdm.lire("attitude/phi-rad")))
	var theta := absf(rad_to_deg(_fdm.lire("attitude/theta-rad")))
	var trop_bas: bool = agl < float(_reglages.hauteur_roues_ft) + 1.0
	if agl < -3.0 or (trop_bas and (phi > 45.0 or theta > 35.0 or mesures.vario_ftmin < -1100.0)):
		_attente_crash = 2.0
		message.emit("Crash ! Retour au départ…")


## JSBSim lit des fichiers réels : copie de res://jsbsim vers user://jsbsim (fonctionne aussi une fois exporté).
func _copier_donnees_jsbsim() -> String:
	_copier_dossier("res://jsbsim", "user://jsbsim")
	return ProjectSettings.globalize_path("user://jsbsim")


func _copier_dossier(source: String, cible: String) -> void:
	DirAccess.make_dir_recursive_absolute(cible)
	var d := DirAccess.open(source)
	if d == null:
		return
	for f in d.get_files():
		var contenu := FileAccess.get_file_as_bytes(source.path_join(f))
		var sortie := FileAccess.open(cible.path_join(f), FileAccess.WRITE)
		sortie.store_buffer(contenu)
		sortie.close()
	for sous in d.get_directories():
		_copier_dossier(source.path_join(sous), cible.path_join(sous))


## Cessna simplifié généré en code (dimensions approchées du C172, en mètres, origine au centre de gravité).
func _construire_modele() -> void:
	_modele = ModeleAvion.new()
	_modele.type_avion = type_avion
	add_child(_modele)
	_modele.construire(livree_sauvee())
	var bout := Vector3(5.75, -0.1, -0.9) if bimoteur else Vector3(5.55, 0.88, -0.4)  # bouts d'aile
	var derive := Vector3(0, 2.35, 5.2) if bimoteur else Vector3(0, 1.98, 4.95)
	for f in _feux_avion:
		f.queue_free()
	_feux_avion.clear()
	_feu(Vector3(-bout.x, bout.y, bout.z), Color(1, 0.15, 0.1), 0.0)  # feux de navigation (saumons, dérive)
	_feu(bout, Color(0.2, 1, 0.3), 0.0)
	_feu(derive, Color(1, 1, 1), 0.0)
	_feu(Vector3(-bout.x, bout.y + 0.04, bout.z + 0.1), Color(1, 1, 1), 1.2)  # flashs
	_feu(Vector3(bout.x, bout.y + 0.04, bout.z + 0.1), Color(1, 1, 1), 1.2)
	var phare := SpotLight3D.new()  # phare d'atterrissage
	phare.position = Vector3(-1.6, 0.75, -1.2)
	phare.rotation_degrees = Vector3(-6, 0, 0)
	phare.spot_range = 250.0
	phare.spot_angle = 18.0
	phare.light_energy = 6.0
	phare.light_color = Color(1, 0.95, 0.85)
	add_child(phare)
	_phare = phare


func _feu(pos: Vector3, couleur: Color, periode: float) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mi.mesh = q
	mi.position = pos
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/lumiere.gdshader")
	mat.set_shader_parameter("teinte", couleur)
	mat.set_shader_parameter("jour", 0.6)
	mat.set_shader_parameter("clignote", periode)
	mat.set_shader_parameter("taille_px", 2.5)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_feux_avion.append(mi)


func _piece(mesh: Mesh, pos: Vector3, mat: Material, rot_deg := Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	add_child(mi)


func _boite(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _roue() -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.25
	c.bottom_radius = 0.25
	c.height = 0.15
	c.radial_segments = 12
	return c
