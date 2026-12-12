class_name Terrain
extends Node3D
## Relief en tuiles : maillage depuis les altitudes, texturé par l'orthophoto, deux niveaux de détail.
## Repère : x vers l'est, z vers le sud, y en mètres ; zone centrée sur l'origine.

var taille := 0.0
var tuile_m := 0.0
var n := 0
var tuiles := 0
var _hauteurs := {}  # Vector2i(i, j) -> PackedFloat32Array


func construire(dossier: String, pas_loin: int, bascule: float) -> void:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(dossier + "/index.json"))
	taille = index.taille_m
	tuile_m = index.tuile_m
	n = int(index.alti_pts)
	tuiles = int(index.tuiles)
	for j in tuiles:
		for i in tuiles:
			var base := "%s/tuiles/t_%d_%d" % [dossier, i, j]
			var h := FileAccess.get_file_as_bytes(base + ".bin").to_float32_array()
			_hauteurs[Vector2i(i, j)] = h
			var img := Image.load_from_file(base + ".jpg")
			img.generate_mipmaps()
			var mat := StandardMaterial3D.new()
			mat.albedo_texture = ImageTexture.create_from_image(img)
			mat.roughness = 1.0
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			var origine := Vector3(i * tuile_m - taille / 2, 0, j * tuile_m - taille / 2)
			_instance(h, 1, mat, origine).visibility_range_end = bascule
			_instance(h, pas_loin, mat, origine).visibility_range_begin = bascule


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


func _instance(h: PackedFloat32Array, pas: int, mat: Material, origine: Vector3) -> MeshInstance3D:
	var m := (n - 1) / pas + 1
	var ecart := tuile_m / (n - 1)
	var sommets := PackedVector3Array()
	var normales := PackedVector3Array()
	var uvs := PackedVector2Array()
	sommets.resize(m * m)
	normales.resize(m * m)
	uvs.resize(m * m)
	for r in m:
		for c in m:
			var gc := c * pas
			var gr := r * pas
			var k := r * m + c
			sommets[k] = Vector3(gc * ecart, h[gr * n + gc], gr * ecart)
			var dx := h[gr * n + mini(gc + 1, n - 1)] - h[gr * n + maxi(gc - 1, 0)]
			var dz := h[mini(gr + 1, n - 1) * n + gc] - h[maxi(gr - 1, 0) * n + gc]
			normales[k] = Vector3(-dx, 2.0 * ecart, -dz).normalized()
			uvs[k] = Vector2(float(gc) / (n - 1), float(gr) / (n - 1))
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
