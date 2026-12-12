class_name Decor
extends Node3D
## Bâtiments (un .glb par tuile), arbres et repères VFR (tampons MultiMesh préparés hors du jeu).

const TOIT_ET_MURS := preload("res://shaders/batiment.gdshader")

# Modèles de repères : hauteur totale 1, base en y = 0. [primitive, position, rotation y (degrés)]
var _couleurs := {
	"clocher": Color(0.62, 0.6, 0.56), "antenne": Color(0.75, 0.3, 0.28), "cheminee": Color(0.55, 0.35, 0.28),
	"eolienne": Color(0.92, 0.92, 0.9), "phare": Color(0.93, 0.92, 0.88), "chateau_eau": Color(0.78, 0.77, 0.72),
	"pylone": Color(0.35, 0.36, 0.37), "ligne": Color(0.15, 0.15, 0.15),
}


func construire(dossier: String, tuile_m: float, tuiles: int, taille: float, reglages: Dictionary) -> void:
	var mat_bat := ShaderMaterial.new()
	mat_bat.shader = TOIT_ET_MURS
	var mat_arbre := StandardMaterial3D.new()
	mat_arbre.vertex_color_use_as_albedo = true
	mat_arbre.vertex_color_is_srgb = true
	mat_arbre.roughness = 1.0
	var modeles_arbres := {"feuillu": _feuillu(), "conifere": _conifere()}
	for j in tuiles:
		for i in tuiles:
			var centre := Vector3((i + 0.5) * tuile_m - taille / 2, 0, (j + 0.5) * tuile_m - taille / 2)
			var glb := "%s/batiments/b_%d_%d.glb" % [dossier, i, j]
			if FileAccess.file_exists(glb):
				var mi := _charger_glb(glb)
				if mi:
					mi.material_override = mat_bat
					mi.position = centre
					mi.visibility_range_end = float(reglages.distance_batiments)
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					add_child(mi)
			for t in modeles_arbres:
				var mm := _multimesh("%s/arbres/a_%d_%d_%s.bin" % [dossier, i, j, t], modeles_arbres[t], true)
				if mm:
					mm.material_override = mat_arbre
					mm.position = centre
					mm.visibility_range_end = float(reglages.distance_arbres)
					add_child(mm)
	for t in _couleurs:
		var mm := _multimesh("%s/reperes/%s.bin" % [dossier, t], _modele_repere(t), false)
		if mm:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = _couleurs[t]
			mat.roughness = 0.8
			mm.material_override = mat
			add_child(mm)


func _charger_glb(chemin: String) -> MeshInstance3D:
	var doc := GLTFDocument.new()
	var etat := GLTFState.new()
	if doc.append_from_file(chemin, etat) != OK or etat.get_meshes().is_empty():
		return null
	var mi := MeshInstance3D.new()
	mi.mesh = (etat.get_meshes()[0] as GLTFMesh).mesh.get_mesh()
	return mi


func _multimesh(chemin: String, modele: Mesh, couleurs: bool) -> MultiMeshInstance3D:
	if not FileAccess.file_exists(chemin):
		return null
	var tampon := FileAccess.get_file_as_bytes(chemin).to_float32_array()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = couleurs
	mm.mesh = modele
	mm.instance_count = tampon.size() / (16 if couleurs else 12)
	mm.buffer = tampon
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


func _fusion(parties: Array) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parties:
		st.append_from(p[0], 0, p[1])
	return st.commit()


func _cyl(haut: float, bas: float, h: float, cotes: int) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = haut
	c.bottom_radius = bas
	c.height = h
	c.radial_segments = cotes
	c.rings = 1
	return c


func _boite(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


func _en(y: float, rot_y := 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(rot_y)), Vector3(0, y, 0))


func _feuillu() -> Mesh:
	var s := SphereMesh.new()
	s.radius = 0.5
	s.height = 0.8
	s.radial_segments = 8
	s.rings = 4
	return _fusion([[s, _en(0.6)]])


func _conifere() -> Mesh:
	return _fusion([[_cyl(0.0, 0.5, 0.85, 6), _en(0.575)]])


func _modele_repere(t: String) -> Mesh:
	match t:
		"clocher":
			return _fusion([[_boite(1, 0.55, 1), _en(0.275)], [_cyl(0.0, 0.72, 0.45, 4), _en(0.775, 45)]])
		"antenne":
			return _fusion([[_cyl(0.15, 0.5, 1.0, 6), _en(0.5)]])
		"cheminee":
			return _fusion([[_cyl(0.4, 0.5, 1.0, 8), _en(0.5)]])
		"pylone":
			return _fusion([[_cyl(0.08, 0.5, 1.0, 4), _en(0.5, 45)]])
		"phare":
			return _fusion([[_cyl(0.35, 0.5, 0.85, 10), _en(0.425)], [_cyl(0.2, 0.45, 0.15, 10), _en(0.925)]])
		"chateau_eau":
			return _fusion([[_cyl(0.2, 0.25, 0.6, 10), _en(0.3)], [_cyl(0.5, 0.35, 0.4, 12), _en(0.8)]])
		"eolienne":
			var parties := [[_cyl(0.012, 0.025, 0.7, 8), _en(0.35)], [_boite(0.03, 0.03, 0.07), _en(0.7)]]
			for a in [0.0, 120.0, 240.0]:
				var moyeu := Transform3D(Basis(Vector3.BACK, deg_to_rad(a)), Vector3(0, 0.7, 0.04))
				parties.append([_boite(0.012, 0.3, 0.004), moyeu * _en(0.15)])
			return _fusion(parties)
		_:  # ligne électrique : boîte unité étirée par sa transformée
			return _boite(1, 1, 1)
