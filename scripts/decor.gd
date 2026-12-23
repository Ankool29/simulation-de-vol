class_name Decor
extends Node3D
## Bâtiments (un .glb par tuile), arbres (par sous-tuile, deux niveaux de détail) et repères VFR (tampons MultiMesh préparés hors du jeu).

const TOIT_ET_MURS := preload("res://shaders/batiment.gdshader")

# Modèles de repères : hauteur totale 1, base en y = 0. [primitive, position, rotation y (degrés)]
var _couleurs := {
	"clocher": Color(0.62, 0.6, 0.56), "antenne": Color(0.75, 0.3, 0.28), "cheminee": Color(0.55, 0.35, 0.28),
	"eolienne": Color(0.92, 0.92, 0.9), "phare": Color(0.93, 0.92, 0.88), "chateau_eau": Color(0.78, 0.77, 0.72),
	"pylone": Color(0.35, 0.36, 0.37), "ligne": Color(0.15, 0.15, 0.15),
}


func construire(dossier: String, tuile_m: float, tuiles: int, sous: int, taille: float, reglages: Dictionary) -> void:
	var mat_bat := ShaderMaterial.new()
	mat_bat.shader = TOIT_ET_MURS
	if _modeles.is_empty():
		prechauffer()
	var arbres: Dictionary = _modeles.arbres
	var detail := float(reglages.distance_arbres_detail)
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
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					add_child(mi)
	var ns := tuiles * sous
	var cote := tuile_m / sous
	var loin := {}  # Vector2i tuile -> {type: tampon} : niveau lointain regroupé par tuile (16 fois moins de nœuds)
	for sj in ns:
		for si in ns:
			var centre := Vector3((si + 0.5) * cote - taille / 2, 0, (sj + 0.5) * cote - taille / 2)
			var tuile := Vector2i(si / sous, sj / sous)
			var ct := Vector3((tuile.x + 0.5) * tuile_m - taille / 2, 0, (tuile.y + 0.5) * tuile_m - taille / 2)
			var tampons := _arbres_compacts("%s/arbres/a_%d_%d.bin" % [dossier, si, sj])
			for t in arbres:
				var tampon: PackedFloat32Array = tampons[t]
				if tampon.is_empty():
					continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = arbres[t][1]
				mm.instance_count = tampon.size() / 16
				mm.buffer = tampon
				var pres := MultiMeshInstance3D.new()
				pres.multimesh = mm
				pres.position = centre
				pres.visibility_range_end = detail
				pres.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				add_child(pres)
				var d := centre - ct  # positions ramenées au centre de la tuile
				for k in range(0, tampon.size(), 16):
					tampon[k + 3] += d.x
					tampon[k + 11] += d.z
				if not loin.has(tuile):
					loin[tuile] = {}
				loin[tuile][t] = loin[tuile].get(t, PackedFloat32Array()) + tampon
	for tuile: Vector2i in loin:
		for t in loin[tuile]:
			var tampon: PackedFloat32Array = loin[tuile][t]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = arbres[t][0]
			mm.instance_count = tampon.size() / 16
			mm.buffer = tampon
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = Vector3((tuile.x + 0.5) * tuile_m - taille / 2, 0, (tuile.y + 0.5) * tuile_m - taille / 2)
			mmi.visibility_range_begin = detail
			mmi.visibility_range_end = float(reglages.distance_arbres)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
	_lampadaires(dossier, tuile_m, tuiles, taille)
	for t in _couleurs:
		var mm := _multimesh("%s/reperes/%s.bin" % [dossier, t], _modeles.reperes[t], false)
		if mm:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = _couleurs[t]
			mat.roughness = 0.8
			mm.material_override = mat
			add_child(mm)


# types d'arbres des données (octet 8) : modèle, largeur / hauteur, teinte sombre, teinte claire (selon la nuance)
const ARBRES := [["feuillu", 0.7, Color(0.2, 0.3, 0.14), Color(0.28, 0.38, 0.18)], ["conifere", 0.45, Color(0.13, 0.22, 0.13), Color(0.18, 0.28, 0.13)],
	["hetre", 0.55, Color(0.25, 0.36, 0.15), Color(0.33, 0.44, 0.19)], ["saule", 0.85, Color(0.36, 0.42, 0.27), Color(0.45, 0.5, 0.33)],
	["arbuste", 1.0, Color(0.2, 0.29, 0.13), Color(0.27, 0.36, 0.16)], ["pin", 0.55, Color(0.12, 0.2, 0.12), Color(0.17, 0.26, 0.14)]]


## Arbres compacts (10 octets : x, z, y en dm, hauteur /5 m, lacet /256, type, nuance) -> tampons MultiMesh par type.
func _arbres_compacts(chemin: String) -> Dictionary:
	var sortie := {}
	for t in ARBRES:
		sortie[t[0]] = PackedFloat32Array()
	if not FileAccess.file_exists(chemin):
		return sortie
	var o := FileAccess.get_file_as_bytes(chemin)
	for k in range(0, o.size() - 9, 10):
		var t: Array = ARBRES[mini(o.decode_u8(k + 8), ARBRES.size() - 1)]
		var h := o.decode_u8(k + 6) / 5.0
		var l: float = h * t[1]
		var a := o.decode_u8(k + 7) / 256.0 * TAU
		var n := o.decode_u8(k + 9) / 255.0
		var c := cos(a)
		var s := sin(a)
		var vert: Color = t[2].lerp(t[3], n)
		sortie[t[0]].append_array(PackedFloat32Array([
			c * l, 0.0, s * l, o.decode_s16(k) / 10.0,
			0.0, h, 0.0, o.decode_s16(k + 4) / 10.0,
			-s * l, 0.0, c * l, o.decode_s16(k + 2) / 10.0,
			vert.r, vert.g, vert.b, 1.0]))
	return sortie


## Lampadaires (float32 x, y, z relatifs au centre de tuile) : points lumineux visibles la nuit.
func _lampadaires(dossier: String, tuile_m: float, tuiles: int, taille: float) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/lumiere.gdshader")
	mat.set_shader_parameter("teinte", Color(0.75, 0.5, 0.25))
	mat.set_shader_parameter("taille_px", 0.6)
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	for j in tuiles:
		for i in tuiles:
			var chemin := "%s/lumieres/l_%d_%d.bin" % [dossier, i, j]
			if not FileAccess.file_exists(chemin):
				continue
			var p := FileAccess.get_file_as_bytes(chemin).to_float32_array()
			var tampon := PackedFloat32Array()
			tampon.resize(p.size() / 3 * 12)
			for k in p.size() / 3:
				var b := k * 12
				tampon[b] = 1.0
				tampon[b + 3] = p[k * 3]
				tampon[b + 5] = 1.0
				tampon[b + 7] = p[k * 3 + 1]
				tampon[b + 10] = 1.0
				tampon[b + 11] = p[k * 3 + 2]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = quad
			mm.instance_count = p.size() / 3
			mm.buffer = tampon
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.position = Vector3((i + 0.5) * tuile_m - taille / 2, 0, (j + 0.5) * tuile_m - taille / 2)
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)


## Modèles d'arbres et de repères (maillages générés par Godot) : construits une fois, sur le fil principal,
## puis partagés par tous les blocs construits en tâche de fond.
static var _modeles := {}


static func prechauffer() -> void:
	if not _modeles.is_empty():
		return
	var d := Decor.new()
	var mat_tronc := StandardMaterial3D.new()
	mat_tronc.albedo_color = Color(0.3, 0.22, 0.15)
	mat_tronc.roughness = 1.0
	var mat_feuillage := StandardMaterial3D.new()
	mat_feuillage.vertex_color_use_as_albedo = true
	mat_feuillage.vertex_color_is_srgb = true
	mat_feuillage.roughness = 1.0
	mat_feuillage.specular_mode = BaseMaterial3D.SPECULAR_DISABLED  # inutile sur du mat ; calcul instable sur téléphone (pixels noirs)
	# [modèle simple (loin), modèle détaillé (près)] ; feuillage en surface 0, tronc en surface 1
	_modeles.arbres = {
		"feuillu": [d._arbre([[d._sphere(0.5, 0.8, 6, 3), d._en(0.6)]], null, mat_feuillage, mat_tronc),
			d._arbre([[d._sphere(0.36, 0.55, 6, 3), d._en(0.68)], [d._sphere(0.26, 0.42, 6, 3), Transform3D(Basis(), Vector3(0.17, 0.52, 0.06))],
				[d._sphere(0.26, 0.42, 6, 3), Transform3D(Basis(), Vector3(-0.13, 0.56, -0.14))]], d._cyl(0.025, 0.045, 0.5, 5), mat_feuillage, mat_tronc)],
		"conifere": [d._arbre([[d._cyl(0.0, 0.5, 0.85, 5), d._en(0.575)]], null, mat_feuillage, mat_tronc),
			d._arbre([[d._cyl(0.0, 0.5, 0.42, 5), d._en(0.36)], [d._cyl(0.0, 0.38, 0.38, 5), d._en(0.6)], [d._cyl(0.0, 0.25, 0.34, 5), d._en(0.83)]],
				d._cyl(0.02, 0.035, 0.3, 5), mat_feuillage, mat_tronc)],
		"hetre": [d._arbre([[d._sphere(0.5, 0.78, 6, 3), d._en(0.6)]], null, mat_feuillage, mat_tronc),
			d._arbre([[d._sphere(0.42, 0.62, 6, 3), d._en(0.66)], [d._sphere(0.3, 0.42, 6, 3), Transform3D(Basis(), Vector3(0.12, 0.4, -0.08))]],
				d._cyl(0.022, 0.04, 0.4, 5), mat_feuillage, mat_tronc)],
		"saule": [d._arbre([[d._sphere(0.5, 0.75, 6, 3), d._en(0.5)]], null, mat_feuillage, mat_tronc),
			d._arbre([[d._sphere(0.5, 0.7, 6, 3), d._en(0.55)], [d._cyl(0.42, 0.5, 0.3, 5), d._en(0.32)]],
				d._cyl(0.04, 0.06, 0.3, 5), mat_feuillage, mat_tronc)],
		"arbuste": [d._arbre([[d._sphere(0.5, 0.9, 6, 3), d._en(0.45)]], null, mat_feuillage, mat_tronc),
			d._arbre([[d._sphere(0.4, 0.75, 6, 3), d._en(0.42)], [d._sphere(0.32, 0.6, 6, 3), Transform3D(Basis(), Vector3(0.2, 0.34, 0.05))],
				[d._sphere(0.3, 0.55, 6, 3), Transform3D(Basis(), Vector3(-0.2, 0.32, -0.04))]], null, mat_feuillage, mat_tronc)],
		"pin": [d._arbre([[d._sphere(0.5, 0.32, 6, 3), d._en(0.82)], [d._cyl(0.03, 0.04, 0.68, 4), d._en(0.34)]], null, mat_feuillage, mat_tronc),
			d._arbre([[d._sphere(0.4, 0.26, 6, 3), d._en(0.84)], [d._sphere(0.3, 0.22, 6, 3), Transform3D(Basis(), Vector3(0.22, 0.78, 0.1))],
				[d._sphere(0.28, 0.2, 6, 3), Transform3D(Basis(), Vector3(-0.2, 0.8, -0.12))]], d._cyl(0.025, 0.04, 0.8, 5), mat_feuillage, mat_tronc)],
	}
	_modeles.reperes = {}
	for t in d._couleurs:
		_modeles.reperes[t] = d._modele_repere(t)
	d.free()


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


func _sphere(r: float, h: float, cotes: int, anneaux: int) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = cotes
	s.rings = anneaux
	return s


## Arbre de hauteur 1 : feuillage (surface 0, couleur d'instance) et tronc facultatif (surface 1).
func _arbre(feuillage: Array, tronc: PrimitiveMesh, mat_f: Material, mat_t: Material) -> ArrayMesh:
	var mesh := _fusion(feuillage)
	mesh.surface_set_material(0, mat_f)
	if tronc:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(tronc, 0, _en(tronc.height / 2))
		st.commit(mesh)
		mesh.surface_set_material(1, mat_t)
	return mesh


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
