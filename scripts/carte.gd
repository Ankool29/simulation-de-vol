class_name Carte
extends Node3D
## Le Finistère en blocs : aperçu global (relief 65x65 et carte 256 px par bloc) toujours affiché,
## remplacé bloc par bloc par le décor détaillé (Terrain + Decor + pistes) autour de l'avion.
## Les blocs détaillés sont construits en tâche de fond puis ajoutés à la scène ; libérés quand on s'éloigne.
## Repère du jeu : x est, z sud, origine au centre de la grille (Lambert 93 centre_x, centre_y).

signal bloc_charge(cle: Vector2i)

var centre_x := 0.0
var centre_y := 0.0
var taille := 0.0
var donnees: Donnees
var reglages := {}
var aerodromes := []

var _x0 := 0.0
var _y0 := 0.0
var _b := 10240.0
var _colonnes := 0
var _lignes := 0
var _terrestres := {}  # Vector2i -> true
var _pts := 65
var _apercu_h := {}  # Vector2i -> PackedFloat32Array
var _apercu_mi := {}  # Vector2i -> MeshInstance3D
var _portee_apercu := 0.0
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


func preparer(index: Dictionary, dossier_apercu: String) -> void:
	_x0 = float(index.x0)
	_y0 = float(index.y0)
	_b = float(index.bloc_m)
	_colonnes = int(index.colonnes)
	_lignes = int(index.lignes)
	for c in index.blocs:
		_terrestres[Vector2i(int(c[0]), int(c[1]))] = true
	centre_x = _x0 + _colonnes * _b / 2
	centre_y = _y0 - _lignes * _b / 2
	taille = maxf(_colonnes, _lignes) * _b
	var ia: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dossier_apercu + "/index.json"))
	_pts = int(ia.pts)
	for by in _lignes:
		for bx in _colonnes:
			var cle := Vector2i(bx, by)
			var h := FileAccess.get_file_as_bytes("%s/r_%d_%d.bin" % [dossier_apercu, bx, by]).to_float32_array()
			if h.size() != _pts * _pts:
				h.resize(_pts * _pts)
			_apercu_h[cle] = h
			var img := Image.load_from_file("%s/s_%d_%d.png" % [dossier_apercu, bx, by])
			var mi := _maille_apercu(h, img)
			mi.position = _coin(cle)
			add_child(mi)
			_apercu_mi[cle] = mi
	Decor.prechauffer()  # modèles partagés, construits ici sur le fil principal
	Trafic.prechauffer()
	Routes.prechauffer()
	donnees.pret.connect(_archive_prete)


## Coin nord-ouest du bloc dans le repère du jeu.
func _coin(cle: Vector2i) -> Vector3:
	return Vector3(_x0 + cle.x * _b - centre_x, 0, centre_y - (_y0 - cle.y * _b))


func cle_de(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x + centre_x - _x0) / _b), floori((_y0 - (centre_y - p.z)) / _b))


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
	var charge := minf(float(reglages.rayon_charge), rayon_meteo)
	var libere := float(reglages.rayon_libere)
	var proches := []
	for cle: Vector2i in _terrestres:
		var d := Vector2(pos.x - (_coin(cle).x + _b / 2), pos.z - (_coin(cle).z + _b / 2)).length()
		if d < charge and not _blocs.has(cle) and not _demandes.has(cle):
			proches.append([d, cle])
		elif d > libere and _blocs.has(cle):
			_liberer(cle)
	proches.sort()
	for p in proches:  # le plus proche d'abord
		_demandes[p[1]] = true
		donnees.demander("b_%d_%d" % [p[1].x, p[1].y])


func _archive_prete(nom: String, dossier: String) -> void:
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
	for t in _taches.values():
		while not WorkerThreadPool.is_task_completed(t) and Time.get_ticks_msec() - debut < 5000:
			OS.delay_msec(10)
	_taches.clear()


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
	for cle: Vector2i in _terrestres:
		if Vector2(p.x - (_coin(cle).x + _b / 2), p.z - (_coin(cle).z + _b / 2)).length() < charge:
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
		_apercu_mi[cle].visible = false
		_pistes(cle, c[1])
		bloc_charge.emit(cle)
		_lancer_construction()


func _liberer(cle: Vector2i) -> void:
	_blocs[cle].queue_free()
	_blocs.erase(cle)
	_terrains.erase(cle)
	_apercu_mi[cle].visible = true


## Pistes dont le seuil « a » est dans ce bloc ; enfants du bloc (libérées avec lui).
func _pistes(cle: Vector2i, bloc: Node3D) -> void:
	for ad in aerodromes:
		var o := Geo.vers_jeu(ad.lat, ad.lon, centre_x, centre_y)
		if cle_de(Vector3(o.x, 0, o.y)) == cle:
			var abords := Aerodrome.new()
			abords.position = -bloc.position
			bloc.add_child(abords)
			abords.construire(self, ad)
		for p in ad.pistes:
			var a := Geo.vers_jeu(p.a[0], p.a[1], centre_x, centre_y)
			if cle_de(Vector3(a.x, 0, a.y)) != cle:
				continue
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
