class_name Carte
extends Node3D
## La France en blocs de 10,24 km : aperçu (relief 65x65 et carte 128 px par bloc) chargé par tuiles autour de l'avion
## jusqu'à la visibilité, remplacé bloc par bloc par le décor détaillé (Terrain + Decor + pistes) près de l'avion.
## Les blocs détaillés sont construits en tâche de fond puis ajoutés à la scène ; libérés quand on s'éloigne.
## Une mer plate suit la caméra sous l'aperçu (là où aucune tuile n'est chargée).
## Repère du jeu : x est, z sud, origine au point (Lambert 93) centre_x, centre_y choisi par main (aérodrome de départ).

signal bloc_charge(cle: Vector2i)
signal tuile_chargee(t: Vector2i, dossier: String)
signal tuile_liberee(t: Vector2i)

var centre_x := 0.0
var centre_y := 0.0
var taille := 0.0
var donnees: Donnees
var reglages := {}
var aerodromes := []

var _x0 := 0.0
var _y0 := 0.0
var _b := 10240.0
var _terrestres := {}  # Vector2i -> index de la région (release)
var _releases := []
var _tb := 4  # blocs par tuile d'aperçu
var _tuiles_dispo := {}  # Vector2i -> true (tuiles publiées)
var _tuiles := {}  # Vector2i -> true (demandée ou chargée)
var _a_apercu := []  # [cle, MeshInstance3D] : maillages d'aperçu à poser (un par image), protégé par _verrou
var _taches_apercu := []
var _ad_blocs := {}  # Vector2i -> [aérodromes dont le centre est dans le bloc, pistes dont le seuil a est dans le bloc]
var _mer: MeshInstance3D
var _pts := 65
var _apercu_h := {}  # Vector2i -> PackedFloat32Array
var _apercu_mi := {}  # Vector2i -> MeshInstance3D
var _portee_apercu := 60000.0
var _blocs := {}  # Vector2i -> Node3D (bloc détaillé dans la scène)
var _terrains := {}  # Vector2i -> Terrain
var _demandes := {}  # Vector2i -> true (téléchargement ou construction en cours)
const BUDGET_US := 3000
var _a_attacher: Array = []  # [parent, enfant] en attente d'ajout
var _a_attacher_i := 0
var _en_attente := {}  # blocs dont le décor n'est pas encore entièrement ajouté
var _taches := {}  # Vector2i -> identifiant WorkerThreadPool (une construction à la fois)
var _a_construire := []  # [cle, dossier] en attente de construction
var _construits := []  # [cle, Node3D, Terrain] prêts, à ajouter dans la scène
var _verrou := Mutex.new()
var _minuteur := 0.0
var _position := Vector3.ZERO


var rayon_meteo := INF  # rayon de chargement ramené à la visibilité (main, selon la météo)


## index : index.json de « france » (grille, régions, blocs [bx, by, région], tuiles) ; cx, cy : origine du jeu en Lambert 93.
func preparer(index: Dictionary, cx: float, cy: float) -> void:
	_x0 = float(index.x0)
	_y0 = float(index.y0)
	_b = float(index.bloc_m)
	_tb = int(index.tuile_blocs)
	_pts = int(index.pts)
	for r in index.regions:
		_releases.append(r.release)
	for c in index.blocs:
		_terrestres[Vector2i(int(c[0]), int(c[1]))] = int(c[2])
	for t in index.tuiles:
		_tuiles_dispo[Vector2i(int(t[0]), int(t[1]))] = true
	centre_x = cx
	centre_y = cy
	taille = maxf(float(index.bx_max), float(index.by_max) - float(index.by_min)) * _b
	indexer_aerodromes()
	_mer = MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(240000, 240000)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/mer_plate.gdshader")
	plan.material = mat
	_mer.mesh = plan
	_mer.position.y = -4.0
	_mer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mer)
	Decor.prechauffer()  # modèles partagés, construits ici sur le fil principal
	Trafic.prechauffer()
	Routes.prechauffer()
	donnees.pret.connect(_archive_prete)


## Coin nord-ouest du bloc dans le repère du jeu.
func _coin(cle: Vector2i) -> Vector3:
	return Vector3(_x0 + cle.x * _b - centre_x, 0, centre_y - (_y0 - cle.y * _b))


func cle_de(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x + centre_x - _x0) / _b), floori((_y0 - (centre_y - p.z)) / _b))


## Pistes et abords construits avec le bloc qui les contient (à refaire si `aerodromes` change).
func indexer_aerodromes() -> void:
	_ad_blocs.clear()
	for ad in aerodromes:
		var o := Geo.vers_jeu(ad.lat, ad.lon, centre_x, centre_y)
		_ad_blocs.get_or_add(cle_de(Vector3(o.x, 0, o.y)), [[], []])[0].append(ad)
		for p in ad.pistes:
			var a := Geo.vers_jeu(p.a[0], p.a[1], centre_x, centre_y)
			_ad_blocs.get_or_add(cle_de(Vector3(a.x, 0, a.y)), [[], []])[1].append(p)


## Le point (lat, lon) est-il dans un bloc préparé ?
func connu(lat: float, lon: float) -> bool:
	var o := Geo.vers_jeu(lat, lon, centre_x, centre_y)
	return _terrestres.has(cle_de(Vector3(o.x, 0, o.y)))


func bloc_detaille(p: Vector3) -> bool:
	var cle := cle_de(p)
	return _blocs.has(cle) or not _terrestres.has(cle)


func hauteur(p: Vector3) -> float:
	return hauteur_lisse(p)


func hauteur_lisse(p: Vector3) -> float:
	var cle := cle_de(p)
	if _terrains.has(cle) and _blocs.has(cle):
		return _terrains[cle].hauteur_lisse(p - _blocs[cle].position)
	var h: PackedFloat32Array = _apercu_h.get(cle, PackedFloat32Array())
	if h.is_empty():
		return 0.0
	var ecart := _b / (_pts - 1)
	var l := p - _coin(cle)
	var fc := clampf(l.x / ecart, 0.0, _pts - 1.001)
	var fr := clampf(l.z / ecart, 0.0, _pts - 1.001)
	var c := int(fc)
	var r := int(fr)
	var haut := lerpf(h[r * _pts + c], h[r * _pts + c + 1], fc - c)
	var bas := lerpf(h[(r + 1) * _pts + c], h[(r + 1) * _pts + c + 1], fc - c)
	return lerpf(haut, bas, fr - r)


## Appelé à chaque image : demande les blocs proches, libère les lointains, ajoute les blocs construits.
func mettre_a_jour(pos: Vector3, delta: float) -> void:
	_position = pos
	_ajouter_construits()
	_minuteur -= delta
	if _minuteur > 0.0:
		return
	_minuteur = 1.0
	var portee := clampf(rayon_meteo * 2.5, 20000.0, 80000.0)  # au-delà, le brouillard cache tout
	if absf(portee - _portee_apercu) > 2000.0:
		_portee_apercu = portee
		for mi in _apercu_mi.values():
			mi.visibility_range_end = portee
	_mer.position = Vector3(snappedf(pos.x, 1000.0), -4.0, snappedf(pos.z, 1000.0))
	_tuiles_autour(pos, portee)
	var charge := minf(float(reglages.rayon_charge), rayon_meteo)
	var libere := float(reglages.rayon_libere)
	for cle: Vector2i in _blocs.keys():
		if _distance_de(cle, pos) > libere:
			_liberer(cle)
	var proches := []
	for cle in _cles_autour(pos, charge):
		if not _blocs.has(cle) and not _demandes.has(cle):
			proches.append([_distance_de(cle, pos), cle])
	proches.sort()
	for p in proches:  # le plus proche d'abord
		_demandes[p[1]] = true
		donnees.demander("b_%d_%d" % [p[1].x, p[1].y], _releases[_terrestres[p[1]]])


## Blocs terrestres dont le centre est à moins de r de p.
func _cles_autour(p: Vector3, r: float) -> Array[Vector2i]:
	var c := cle_de(p)
	var n := ceili(r / _b) + 1
	var liste: Array[Vector2i] = []
	for by in range(c.y - n, c.y + n + 1):
		for bx in range(c.x - n, c.x + n + 1):
			var cle := Vector2i(bx, by)
			if _terrestres.has(cle) and _distance_de(cle, p) < r:
				liste.append(cle)
	return liste


func _distance_de(cle: Vector2i, p: Vector3) -> float:
	return Vector2(p.x - (_coin(cle).x + _b / 2), p.z - (_coin(cle).z + _b / 2)).length()


## Tuiles d'aperçu dans la portée : demandées (les plus proches en tête de file), libérées au-delà.
func _tuiles_autour(pos: Vector3, portee: float) -> void:
	var cote := _b * _tb
	for t: Vector2i in _tuiles.keys():
		if _distance_tuile(t, pos) > portee + cote:
			_liberer_tuile(t)
	var c := cle_de(pos)
	var ct := Vector2i(floori(float(c.x) / _tb), floori(float(c.y) / _tb))
	var n := ceili(portee / cote) + 1
	var voulues := []
	for ty in range(ct.y - n, ct.y + n + 1):
		for tx in range(ct.x - n, ct.x + n + 1):
			var t := Vector2i(tx, ty)
			if _tuiles_dispo.has(t) and not _tuiles.has(t):
				var d := _distance_tuile(t, pos)
				if d < portee:
					voulues.append([d, t])
	voulues.sort()
	voulues.reverse()  # mises en tête une à une : la plus proche finit première
	for v in voulues:
		_tuiles[v[1]] = true
		donnees.demander("a_%d_%d" % [v[1].x, v[1].y], "donnees-france", v[0] < 15000.0)


## Distance de p au carré de la tuile t.
func _distance_tuile(t: Vector2i, p: Vector3) -> float:
	var coin := _coin(t * _tb)
	var cote := _b * _tb
	return Vector2(clampf(p.x, coin.x, coin.x + cote), clampf(p.z, coin.z, coin.z + cote)).distance_to(Vector2(p.x, p.z))


func _liberer_tuile(t: Vector2i) -> void:
	_tuiles.erase(t)
	for by in range(t.y * _tb, t.y * _tb + _tb):
		for bx in range(t.x * _tb, t.x * _tb + _tb):
			var cle := Vector2i(bx, by)
			if _apercu_mi.has(cle):
				_apercu_mi[cle].queue_free()
				_apercu_mi.erase(cle)
			_apercu_h.erase(cle)
	tuile_liberee.emit(t)


## Tuile arrivée : reliefs lus tout de suite (hauteur du sol), maillages construits un par image.
func _tuile_prete(nom: String, dossier: String) -> void:
	var m := nom.split("_")
	var t := Vector2i(int(m[1]), int(m[2]))
	if not _tuiles.has(t):
		return
	var lot := []
	for by in range(t.y * _tb, t.y * _tb + _tb):
		for bx in range(t.x * _tb, t.x * _tb + _tb):
			var cle := Vector2i(bx, by)
			if not _terrestres.has(cle) or _apercu_h.has(cle):
				continue
			var h := FileAccess.get_file_as_bytes("%s/r_%d_%d.bin" % [dossier, bx, by]).to_float32_array()
			if h.size() != _pts * _pts:
				continue
			_apercu_h[cle] = h
			lot.append([cle, h, "%s/s_%d_%d.png" % [dossier, bx, by]])
	if not lot.is_empty():
		_taches_apercu.append(WorkerThreadPool.add_task(_construire_apercu.bind(lot)))
	tuile_chargee.emit(t, dossier)


## En tâche de fond : maillages d'une tuile d'aperçu, posés ensuite par _ajouter_construits.
func _construire_apercu(lot: Array) -> void:
	for a in lot:
		var mi := _maille_apercu(a[1], Image.load_from_file(a[2]))
		_verrou.lock()
		_a_apercu.append([a[0], mi])
		_verrou.unlock()


func _archive_prete(nom: String, dossier: String) -> void:
	if nom.begins_with("a_"):
		_tuile_prete(nom, dossier)
		return
	if not nom.begins_with("b_"):
		return
	var morceaux := nom.split("_")
	var cle := Vector2i(int(morceaux[1]), int(morceaux[2]))
	if not _demandes.has(cle) or _taches.has(cle):
		return
	_a_construire.append([cle, dossier])
	_lancer_construction()


## Une seule construction à la fois, le bloc en attente le plus proche de la caméra d'abord.
func _lancer_construction() -> void:
	if not _taches.is_empty() or _a_construire.is_empty():
		return
	var meilleur := 0
	for k in _a_construire.size():
		if _distance(_a_construire[k][0]) < _distance(_a_construire[meilleur][0]):
			meilleur = k
	var c: Array = _a_construire.pop_at(meilleur)
	_taches[c[0]] = WorkerThreadPool.add_task(_construire.bind(c[0], c[1]))


func _distance(cle: Vector2i) -> float:
	return Vector2(_position.x - (_coin(cle).x + _b / 2), _position.z - (_coin(cle).z + _b / 2)).length()


## À la sortie du jeu, attendre la construction en cours (sinon plantage en quittant).
func _exit_tree() -> void:
	var debut := Time.get_ticks_msec()
	for t in _taches.values() + _taches_apercu:
		while not WorkerThreadPool.is_task_completed(t) and Time.get_ticks_msec() - debut < 5000:
			OS.delay_msec(10)
	_taches.clear()
	_taches_apercu.clear()
	_verrou.lock()  # nœuds construits mais pas encore dans la scène (rechargement pour un départ lointain)
	for n in _construits.map(func(c): return c[1]) + _a_apercu.map(func(a): return a[1]) + _a_attacher.slice(_a_attacher_i).map(func(p): return p[1]):
		if is_instance_valid(n):
			n.free()
	_construits.clear()
	_a_apercu.clear()
	_a_attacher.clear()
	_verrou.unlock()


## En tâche de fond : bloc complet hors de la scène (relief, décor, pistes).
func _construire(cle: Vector2i, dossier: String) -> void:
	var bloc := Node3D.new()
	bloc.position = _coin(cle) + Vector3(_b / 2, 0, _b / 2)
	var terrain := Terrain.new()
	bloc.add_child(terrain)
	terrain.construire(dossier, reglages.lod, reglages.get("sillons", {}))
	var decor := Decor.new()
	bloc.add_child(decor)
	decor.construire(dossier, terrain.tuile_m, terrain.tuiles, terrain.sous, terrain.taille, reglages.decor)
	var trafic := Trafic.new()
	bloc.add_child(trafic)
	trafic.construire(dossier, terrain.tuile_m, terrain.tuiles, terrain.taille, reglages.get("trafic", {}))
	var routes := Routes.new()
	bloc.add_child(routes)
	routes.construire(dossier, terrain.tuile_m, terrain.tuiles, terrain.taille, float(reglages.get("portee_routes", 3000)))
	_verrou.lock()
	_construits.append([cle, bloc, terrain])
	_verrou.unlock()


## Blocs complets autour de p (dans le rayon de chargement) : Vector2i(prêts, total). Prêt = construit et décor entièrement ajouté.
func progression_autour(p: Vector3) -> Vector2i:
	var charge := minf(float(reglages.rayon_charge), rayon_meteo)
	var r := Vector2i.ZERO
	for cle in _cles_autour(p, charge):
		r.y += 1
		if _blocs.has(cle) and not _en_attente.has(cle):
			r.x += 1
	return r


## Décor des blocs arrivés : ajouté à la scène par petits morceaux (BUDGET_US par image) pour éviter les à-coups.
func _attacher() -> void:
	var debut := Time.get_ticks_usec()
	while _a_attacher_i < _a_attacher.size() and Time.get_ticks_usec() - debut < BUDGET_US:
		var p: Array = _a_attacher[_a_attacher_i]
		_a_attacher_i += 1
		if is_instance_valid(p[0]) and p[0].is_inside_tree():
			p[0].add_child(p[1])
		else:
			p[1].free()  # bloc libéré entre-temps
	if _a_attacher_i >= _a_attacher.size():
		_a_attacher.clear()
		_a_attacher_i = 0
		_en_attente.clear()


func _ajouter_construits() -> void:
	_attacher()
	for id in _taches_apercu.duplicate():
		if WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_taches_apercu.erase(id)
	_verrou.lock()
	var a = _a_apercu.pop_front()  # un maillage d'aperçu par image
	_verrou.unlock()
	if a != null and (not _apercu_h.has(a[0]) or _apercu_mi.has(a[0])):  # tuile libérée (ou redemandée) entre-temps
		a[1].free()
	elif a != null:
		var mi: MeshInstance3D = a[1]
		mi.position = _coin(a[0])
		mi.visibility_range_end = _portee_apercu
		mi.visible = not _blocs.has(a[0])
		add_child(mi)
		_apercu_mi[a[0]] = mi
	_verrou.lock()
	var lot := _construits.slice(0, 1)  # un bloc par image
	_construits = _construits.slice(1)
	_verrou.unlock()
	for c in lot:
		var cle: Vector2i = c[0]
		WorkerThreadPool.wait_for_task_completion(_taches[cle])
		_taches.erase(cle)
		_demandes.erase(cle)
		for n in c[1].get_children():
			if n is Decor or n is Trafic or n is Routes:  # gros paquets de nœuds (arbres, bâtiments, voitures, lampadaires)
				for e in n.get_children():
					n.remove_child(e)
					_a_attacher.append([n, e])
				_en_attente[cle] = true
		add_child(c[1])
		_blocs[cle] = c[1]
		_terrains[cle] = c[2]
		if _apercu_mi.has(cle):
			_apercu_mi[cle].visible = false
		_pistes(cle, c[1])
		bloc_charge.emit(cle)
		_lancer_construction()


func _liberer(cle: Vector2i) -> void:
	_blocs[cle].queue_free()
	_blocs.erase(cle)
	_terrains.erase(cle)
	if _apercu_mi.has(cle):
		_apercu_mi[cle].visible = true


## Pistes dont le seuil « a » est dans ce bloc ; enfants du bloc (libérées avec lui).
func _pistes(cle: Vector2i, bloc: Node3D) -> void:
	var ici: Array = _ad_blocs.get(cle, [[], []])
	for ad in ici[0]:
		var abords := Aerodrome.new()
		abords.position = -bloc.position
		bloc.add_child(abords)
		abords.construire(self, ad)
	for p in ici[1]:
		var piste := Piste.new()
		piste.position = -bloc.position
		bloc.add_child(piste)
		piste.construire(self, p)


func _maille_apercu(h: PackedFloat32Array, img: Image) -> MeshInstance3D:
	var n := _pts
	var ecart := _b / (n - 1)
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	var uvs := PackedVector2Array()
	sommets.resize(n * n)
	normales.resize(n * n)
	uvs.resize(n * n)
	for r in n:
		for c in n:
			var k := r * n + c
			sommets[k] = Vector3(c * ecart, h[k] - 2.0, r * ecart)  # 2 m sous le détail (pas de chevauchement visible)
			var dx := h[r * n + mini(c + 1, n - 1)] - h[r * n + maxi(c - 1, 0)]
			var dz := h[mini(r + 1, n - 1) * n + c] - h[maxi(r - 1, 0) * n + c]
			normales[k] = Vector3(-dx, 2.0 * ecart, -dz).normalized()
			uvs[k] = Vector2(float(c) / (n - 1), float(r) / (n - 1))
	var niveaux := []  # pas de 1, 2 et 4 points : 65², 33², 17² quads
	for pas in [1, 2, 4]:
		var indices := PackedInt32Array()
		for r in range(0, n - 1, pas):
			for c in range(0, n - 1, pas):
				var a := r * n + c
				var b := mini(r + pas, n - 1) * n + c
				var cd := mini(c + pas, n - 1) - c
				indices.append_array(PackedInt32Array([a, a + cd, b, a + cd, b + cd, b]))
		niveaux.append(indices)
	var indices: PackedInt32Array = niveaux[0]
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_TEX_UV] = uvs
	tableaux[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux, [], {ecart * 1.5: niveaux[1], ecart * 5.0: niveaux[2]})
	var mat := StandardMaterial3D.new()
	if img:
		img.generate_mipmaps()
		mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.roughness = 1.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 60000.0  # ajusté à la visibilité météo (mettre_a_jour)
	return mi
