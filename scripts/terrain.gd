class_name Terrain
extends Node3D
## Relief en tuiles : maillage depuis les altitudes, texturé par l'orthophoto.
## De près : sous-tuiles texturées par la carte du sol en aplats (ou, données anciennes, photo + photo 50 cm près de la caméra).
## De loin : une maille allégée par tuile. Repère : x vers l'est, z vers le sud, zone centrée sur l'origine.

const SOL := preload("res://shaders/sol.gdshader")

var taille := 0.0
var tuile_m := 0.0
var n := 0
var tuiles := 0
var sous := 1
var centre_x := 0.0  # centre de la zone en Lambert 93 (double précision)
var centre_y := 0.0
var _dossier := ""
var _hauteurs := {}  # Vector2i(i, j) -> PackedFloat32Array
var _sous_tuiles := {}  # Vector2i(si, sj) global -> MeshInstance3D
var _hd := {}  # Vector2i -> StandardMaterial3D (ou null si l'image manque)
var _taches := {}  # Vector2i -> identifiant WorkerThreadPool
var _prets := []  # [Vector2i, Image], rempli par les tâches
var _verrou := Mutex.new()
var _rayon_hd := 0.0
var _marge_hd := 0.0
var _minuteur := 0.0
var _sillons := {}
var _avec_hd := false  # photos 50 cm (données v2-v4) ; v5 : carte en aplats, pas de photos


func construire(dossier: String, lod: Dictionary, sillons := {}) -> void:
	_sillons = sillons
	_dossier = dossier
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dossier + "/index.json"))
	taille = index.taille_m
	tuile_m = index.tuile_m
	n = int(index.alti_pts)
	tuiles = int(index.tuiles)
	sous = int(index.get("sous_tuiles", 1))
	centre_x = float(index.origine_l93[0]) + taille / 2
	centre_y = float(index.origine_l93[1]) - taille / 2
	_avec_hd = bool(index.get("hd", true))
	_rayon_hd = float(lod.get("rayon_hd", 0.0))
	_marge_hd = float(lod.get("marge_hd", 0.0))
	var bascule := float(lod.distance_bascule)
	var pts := (n - 1) / sous
	for j in tuiles:
		for i in tuiles:
			var base := "%s/tuiles/t_%d_%d" % [dossier, i, j]
			var h := FileAccess.get_file_as_bytes(base + ".bin").to_float32_array()
			_hauteurs[Vector2i(i, j)] = h
			var mat := _materiau(Image.load_from_file("%s/sol/s_%d_%d.png" % [dossier, i, j]))
			var origine := Vector3(i * tuile_m - taille / 2, 0, j * tuile_m - taille / 2)
			var pas := int(lod.pas_loin)
			var loin := _instance(h, 0, 0, (n - 1) / pas + 1, pas, mat, origine)
			loin.visibility_range_begin = bascule
			for sj in sous:
				for si in sous:
					var m: ShaderMaterial = mat.duplicate()
					m.set_shader_parameter("echelle", Vector2(1.0 / sous, 1.0 / sous))
					m.set_shader_parameter("decalage", Vector2(float(si) / sous, float(sj) / sous))
					var o := origine + Vector3(si, 0, sj) * (tuile_m / sous)
					var mi := _instance(h, si * pts, sj * pts, pts + 1, 1, m, o)
					mi.visibility_parent = mi.get_path_to(loin)  # visible exactement quand la maille lointaine est cachée
					_sous_tuiles[Vector2i(i * sous + si, j * sous + sj)] = mi


## Charge ou libère les photos fines selon la position de la caméra.
func mettre_a_jour(pos: Vector3, delta: float) -> void:
	_appliquer_prets(2)
	_minuteur -= delta
	if _minuteur > 0.0 or sous <= 1 or not _avec_hd:
		return
	_minuteur = 0.25
	var cote := tuile_m / sous
	for cle: Vector2i in _sous_tuiles:
		var d := Vector2(pos.x - ((cle.x + 0.5) * cote - taille / 2), pos.z - ((cle.y + 0.5) * cote - taille / 2)).length()
		if d < _rayon_hd:
			if not _hd.has(cle) and not _taches.has(cle):
				_taches[cle] = WorkerThreadPool.add_task(_charger_hd.bind(cle))
		elif d > _rayon_hd + _marge_hd and _hd.has(cle):
			_hd.erase(cle)
			_sous_tuiles[cle].material_override = null


## Altitude du sol sous un point (point d'altitude le plus proche), 0 hors zone.
func hauteur(p: Vector3) -> float:
	var x := p.x + taille / 2
	var z := p.z + taille / 2
	if x < 0 or z < 0 or x >= taille or z >= taille:
		return 0.0
	var i := int(x / tuile_m)
	var j := int(z / tuile_m)
	var h: PackedFloat32Array = _hauteurs.get(Vector2i(i, j), PackedFloat32Array())
	if h.is_empty():
		return 0.0
	var ecart := tuile_m / (n - 1)
	var c := clampi(roundi((x - i * tuile_m) / ecart), 0, n - 1)
	var r := clampi(roundi((z - j * tuile_m) / ecart), 0, n - 1)
	return h[r * n + c]


## Altitude du sol interpolée (bilinéaire), pour les roues de l'avion.
func hauteur_lisse(p: Vector3) -> float:
	var x := clampf(p.x + taille / 2, 0.0, taille - 0.01)
	var z := clampf(p.z + taille / 2, 0.0, taille - 0.01)
	var i := int(x / tuile_m)
	var j := int(z / tuile_m)
	var h: PackedFloat32Array = _hauteurs.get(Vector2i(i, j), PackedFloat32Array())
	if h.is_empty():
		return 0.0
	var ecart := tuile_m / (n - 1)
	var fc := (x - i * tuile_m) / ecart
	var fr := (z - j * tuile_m) / ecart
	var c := mini(int(fc), n - 2)
	var r := mini(int(fr), n - 2)
	var tc := fc - c
	var tr := fr - r
	var haut := lerpf(h[r * n + c], h[r * n + c + 1], tc)
	var bas := lerpf(h[(r + 1) * n + c], h[(r + 1) * n + c + 1], tc)
	return lerpf(haut, bas, tr)


func _charger_hd(cle: Vector2i) -> void:
	var img := Image.load_from_file("%s/hd/h_%d_%d.jpg" % [_dossier, cle.x, cle.y])
	if img:
		img.generate_mipmaps()
	_verrou.lock()
	_prets.append([cle, img])
	_verrou.unlock()


func _appliquer_prets(maxi_par_image: int) -> void:
	_verrou.lock()
	var lot := _prets.slice(0, maxi_par_image)
	_prets = _prets.slice(maxi_par_image)
	_verrou.unlock()
	for p in lot:
		var cle: Vector2i = p[0]
		WorkerThreadPool.wait_for_task_completion(_taches[cle])
		_taches.erase(cle)
		var mat: ShaderMaterial = _materiau(p[1]) if p[1] else null
		_hd[cle] = mat
		_sous_tuiles[cle].material_override = mat


func _materiau(img: Image) -> ShaderMaterial:
	if not img.has_mipmaps():
		img.generate_mipmaps()
	var mat := ShaderMaterial.new()
	mat.shader = SOL
	var tex := ImageTexture.create_from_image(img)
	mat.set_shader_parameter("sol", tex)
	mat.set_shader_parameter("sol_brut", tex)
	mat.set_shader_parameter("espacement", float(_sillons.get("espacement_m", 3.0)))
	mat.set_shader_parameter("portee", float(_sillons.get("portee_m", 500.0)))
	return mat


## Maille de m x m points de la grille h, à partir du point (c0, r0), tous les `pas` points.
func _instance(h: PackedFloat32Array, c0: int, r0: int, m: int, pas: int, mat: Material, origine: Vector3) -> MeshInstance3D:
	var ecart := tuile_m / (n - 1)
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	var uvs := PackedVector2Array()
	sommets.resize(m * m)
	normales.resize(m * m)
	uvs.resize(m * m)
	for r in m:
		for c in m:
			var gc := c0 + c * pas
			var gr := r0 + r * pas
			var k := r * m + c
			sommets[k] = Vector3((gc - c0) * ecart, h[gr * n + gc], (gr - r0) * ecart)
			var dx := h[gr * n + mini(gc + 1, n - 1)] - h[gr * n + maxi(gc - 1, 0)]
			var dz := h[mini(gr + 1, n - 1) * n + gc] - h[maxi(gr - 1, 0) * n + gc]
			normales[k] = Vector3(-dx, 2.0 * ecart, -dz).normalized()
			uvs[k] = Vector2(float(c) / (m - 1), float(r) / (m - 1))
	var indices := PackedInt32Array()
	indices.resize((m - 1) * (m - 1) * 6)
	var t := 0
	for r in m - 1:
		for c in m - 1:
			var a := r * m + c
			indices[t] = a
			indices[t + 1] = a + 1
			indices[t + 2] = a + m
			indices[t + 3] = a + 1
			indices[t + 4] = a + m + 1
			indices[t + 5] = a + m
			t += 6
	var tableaux := []
	tableaux.resize(Mesh.ARRAY_MAX)
	tableaux[Mesh.ARRAY_VERTEX] = sommets
	tableaux[Mesh.ARRAY_NORMAL] = normales
	tableaux[Mesh.ARRAY_TEX_UV] = uvs
	tableaux[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, tableaux)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = origine
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi
