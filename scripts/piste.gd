class_name Piste
extends Node3D
## Piste dessinée : bande suivant le relief, marquages par shader, balisage lumineux (bords, seuil, extrémité).

const LUMIERE := preload("res://shaders/lumiere.gdshader")
const MARQUAGES := preload("res://shaders/piste.gdshader")

var _balisage: MultiMeshInstance3D
var _papis := []  # [MultiMeshInstance3D, centre Vector3]


## p : piste OurAirports (donnees/aerodromes_finistere.json) : extrémités a et b [lat, lon], largeur_m.
func construire(terrain: Carte, p: Dictionary) -> void:
	var seuil := Geo.vers_jeu(p.a[0], p.a[1], terrain.centre_x, terrain.centre_y)
	var bout := Geo.vers_jeu(p.b[0], p.b[1], terrain.centre_x, terrain.centre_y)
	var longueur := seuil.distance_to(bout)
	var axe := (bout - seuil) / longueur  # x est, y = z du jeu (sud)
	var travers := Vector2(-axe.y, axe.x)  # vers la droite
	var largeur := float(p.largeur_m)
	var revetue: bool = p.get("revetue", true)
	var bande := 60.0 if longueur >= 1200.0 else 30.0  # bande tondue de chaque côté
	var prolong := 60.0 if revetue and longueur >= 1500.0 else 30.0
	# en travers : bande sur le relief (sous les voies de circulation), piste plane à la hauteur de l'axe
	var travers_x := [-bande, 0.0, 0.0, largeur, largeur, largeur + bande]
	var sur_piste := [false, false, true, true, false, false]
	var segments := ceili((longueur + 2.0 * prolong) / 40.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var precedent := []
	for k in segments + 1:
		var s := -prolong + (longueur + 2.0 * prolong) * k / segments
		var c := seuil + axe * s
		var y := terrain.hauteur_lisse(Vector3(c.x, 0, c.y)) + 0.5
		var ligne := []
		for i in 6:
			var q: Vector2 = c + travers * (travers_x[i] - largeur / 2)
			var h := y if sur_piste[i] else terrain.hauteur_lisse(Vector3(q.x, 0, q.y)) + 0.15
			ligne.append([Vector3(q.x, h, q.y), Vector2(travers_x[i], s)])
		if precedent:
			for i in 5:
				for q in [precedent[i], ligne[i + 1], precedent[i + 1], precedent[i], ligne[i], ligne[i + 1]]:  # face vers le haut
					st.set_uv(q[1])
					st.set_normal(Vector3.UP)
					st.add_vertex(q[0])
		precedent = ligne
	var mat := ShaderMaterial.new()
	mat.shader = MARQUAGES
	mat.set_shader_parameter("longueur", longueur)
	mat.set_shader_parameter("largeur", largeur)
	mat.set_shader_parameter("revetue", revetue)
	mat.set_shader_parameter("chevrons", prolong >= 60.0)
	var noms: Array = p.get("noms", [])
	if noms.size() == 2:
		mat.set_shader_parameter("num_a", Piste._numero(str(noms[0])))
		mat.set_shader_parameter("num_b", Piste._numero(str(noms[1])))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# balisage : bords tous les 60 m (blanc), seuil (vert), extrémité (rouge)
	var feux := []
	var s2 := 0.0
	while s2 <= longueur:
		for cote in [-1.0, 1.0]:
			feux.append([seuil + axe * s2 + travers * cote * (largeur / 2 + 1.5), Color(1, 0.95, 0.8)])
		s2 += 60.0
	var x := -largeur / 2
	while x <= largeur / 2:
		feux.append([seuil - axe * 3.0 + travers * x, Color(0.3, 1, 0.4)])
		feux.append([seuil + axe * (longueur + 3.0) + travers * x, Color(1, 0.25, 0.2)])
		x += 3.0
	_balisage = Piste.feux(terrain, feux, 0.5)
	add_child(_balisage)
	if longueur >= 1500.0:  # pistes principales : rampe d'approche et PAPI aux deux bouts
		_approche(terrain, seuil, -axe, travers, largeur)
		_approche(terrain, bout, axe, -travers, largeur)


## Rampe d'approche (barres blanches tous les 30 m sur 450 m, flash séquentiel vers le seuil) et PAPI à gauche.
## `dehors` : direction qui s'éloigne de la piste depuis ce seuil ; `droite` : droite du pilote à l'atterrissage.
func _approche(terrain: Carte, seuil: Vector2, dehors: Vector2, droite: Vector2, largeur: float) -> void:
	var barres := []
	for k in 15:
		var c := seuil + dehors * (30.0 + k * 30.0)
		for x in [-6.0, -3.0, 0.0, 3.0, 6.0]:
			barres.append([c + droite * x, Color(1, 0.96, 0.85)])
		var flash := Piste.feux(terrain, [[c, Color(1, 1, 1)]], 2.2)
		var m: ShaderMaterial = flash.material_override
		m.set_shader_parameter("clignote", 1.0)
		m.set_shader_parameter("decalage", 1.0 - (14 - k) * 0.045)  # du plus loin vers le seuil
		m.set_shader_parameter("taille_px", 1.4)
		add_child(flash)
	add_child(Piste.feux(terrain, barres, 1.5))
	var papi := []
	for i in 4:
		papi.append([seuil - dehors * 300.0 - droite * (largeur / 2 + 15.0 + i * 9.0), Color.RED])
	var mmi := Piste.feux(terrain, papi, 1.0)
	var mat: ShaderMaterial = mmi.material_override
	mat.set_shader_parameter("jour", 0.8)  # visible aussi le jour
	mat.set_shader_parameter("taille_px", 1.3)
	add_child(mmi)
	var c2: Vector2 = seuil - dehors * 300.0 - droite * (largeur / 2 + 28.5)
	_papis.append([mmi, Vector3(c2.x, terrain.hauteur_lisse(Vector3(c2.x, 0, c2.y)) + 1.0, c2.y), dehors])


## PAPI : chaque feu est blanc au-dessus de son angle (intérieur 3,5° ... extérieur 2,5°), rouge en dessous.
func _process(_delta: float) -> void:
	if _papis.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for p in _papis:
		var v: Vector3 = cam.global_position - (p[1] + global_position)
		var dehors: Vector2 = p[2]
		var loin := Vector2(v.x, v.z).dot(dehors)
		if loin < 50.0 or loin > 15000.0:
			continue
		var angle := rad_to_deg(atan2(v.y, loin))
		var mm: MultiMesh = p[0].multimesh
		for i in 4:
			mm.set_instance_color(i, Color(1, 1, 0.95) if angle > [3.5, 3.17, 2.83, 2.5][i] else Color(1, 0.15, 0.1))


## « 07 », « 13L » -> Vector3i(chiffre, chiffre, lettre 10 L / 11 R / 12 C ou -1) ; -1 partout si illisible.
static func _numero(nom: String) -> Vector3i:
	var chiffres := nom.left(2)
	if not chiffres.is_valid_int():
		return Vector3i(-1, -1, -1)
	var lettre := {"L": 10, "R": 11, "C": 12}.get(nom.substr(2, 1), -1) as int
	return Vector3i(int(chiffres[0]), int(chiffres[1]), lettre)


## MultiMesh de points lumineux (taille fixe à l'écran) ; feux = [[Vector2 position, Color], ...].
static func feux(terrain: Carte, liste: Array, hauteur: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	mm.mesh = quad
	mm.instance_count = liste.size()
	for i in liste.size():
		var p: Vector2 = liste[i][0]
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(p.x, terrain.hauteur_lisse(Vector3(p.x, 0, p.y)) + hauteur, p.y)))
		mm.set_instance_color(i, liste[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = LUMIERE
	mat.set_shader_parameter("taille_px", 0.8)
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi
