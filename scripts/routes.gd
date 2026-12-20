class_name Routes
extends Node3D
## Chaussées en relief d'un bloc (routes.bin, préparé hors du jeu) : une maille par tuile, visible de près,
## teinte par classe, marquages dans shaders/route.gdshader ; taches de lumière sous les lampadaires la nuit.

const ROUTE := preload("res://shaders/route.gdshader")
const FLAQUE := preload("res://shaders/flaque_lumiere.gdshader")
const TEINTES := [Color(0.2, 0.2, 0.22), Color(0.25, 0.25, 0.27), Color(0.29, 0.29, 0.3), Color(0.33, 0.33, 0.34), Color(0.37, 0.36, 0.36)]

static var _mat: ShaderMaterial
static var _mat_flaque: ShaderMaterial


## Matériaux partagés, créés sur le fil principal (comme Decor.prechauffer).
static func prechauffer() -> void:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = ROUTE
		_mat_flaque = ShaderMaterial.new()
		_mat_flaque.shader = FLAQUE


func construire(dossier: String, tuile_m: float, tuiles: int, taille: float, portee: float) -> void:
	var chemin := dossier + "/routes.bin"
	if not FileAccess.file_exists(chemin):
		return
	var d := FileAccess.get_file_as_bytes(chemin).to_float32_array()
	var par_tuile := {}
	var k := 0
	while k + 3 <= d.size():
		var n := int(d[k])
		var largeur := d[k + 1]
		var classe := clampi(int(d[k + 2]), 1, 5)
		var debut := k + 3
		k = debut + n * 3
		if n < 2 or k > d.size():
			break
		var i := clampi(floori((d[debut] + taille / 2) / tuile_m), 0, tuiles - 1)
		var j := clampi(floori((d[debut + 2] + taille / 2) / tuile_m), 0, tuiles - 1)
		var st: SurfaceTool = par_tuile.get(Vector2i(i, j))
		if st == null:
			st = SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			par_tuile[Vector2i(i, j)] = st
		_ruban(st, d, debut, n, largeur, classe)
	for cle in par_tuile:
		var mi := MeshInstance3D.new()
		mi.mesh = par_tuile[cle].commit()
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = portee
		mi.visibility_range_end_margin = 200.0
		add_child(mi)
	_flaques(dossier, tuile_m, tuiles, taille, portee)


## Bande le long de la route : sommets décalés de ±largeur/2 (normale moyenne aux coudes), 0,35 m au-dessus du sol.
func _ruban(st: SurfaceTool, d: PackedFloat32Array, debut: int, n: int, largeur: float, classe: int) -> void:
	var c: Color = TEINTES[classe - 1]
	var marquage := 2.0 if classe <= 2 else 1.0 if classe == 3 else 0.0
	var pts := PackedVector3Array()
	for m in n:
		pts.append(Vector3(d[debut + m * 3], d[debut + m * 3 + 1] + 0.35, d[debut + m * 3 + 2]))
	var precedent := []
	var s := 0.0
	for m in n:
		var avant := pts[maxi(m - 1, 0)]
		var apres := pts[mini(m + 1, n - 1)]
		var dir := Vector2(apres.x - avant.x, apres.z - avant.z).normalized()
		var cote := Vector3(-dir.y, 0, dir.x) * largeur / 2
		if m > 0:
			s += Vector2(pts[m].x - pts[m - 1].x, pts[m].z - pts[m - 1].z).length()
		var g := [pts[m] - cote, Vector2(0, s)]
		var dr := [pts[m] + cote, Vector2(1, s)]
		if precedent:
			for q in [precedent[0], dr, precedent[1], precedent[0], g, dr]:
				st.set_color(c)
				st.set_uv(q[1])
				st.set_uv2(Vector2(marquage, largeur))
				st.set_normal(Vector3.UP)
				st.add_vertex(q[0])
		precedent = [g, dr]


func _flaques(dossier: String, tuile_m: float, tuiles: int, taille: float, portee: float) -> void:
	var transfos := []
	for j in tuiles:
		for i in tuiles:
			var chemin := "%s/lumieres/l_%d_%d.bin" % [dossier, i, j]
			if not FileAccess.file_exists(chemin):
				continue
			var p := FileAccess.get_file_as_bytes(chemin).to_float32_array()
			var ox := (i + 0.5) * tuile_m - taille / 2
			var oz := (j + 0.5) * tuile_m - taille / 2
			for q in p.size() / 3:
				transfos.append(Transform3D(Basis().scaled(Vector3(16, 1, 16)), Vector3(p[q * 3] + ox, p[q * 3 + 1] - 5.5, p[q * 3 + 2] + oz)))
	if transfos.is_empty():
		return
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	quad.orientation = PlaneMesh.FACE_Y
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = transfos.size()
	for q in transfos.size():
		mm.set_instance_transform(q, transfos[q])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _mat_flaque
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = portee * 1.5
	add_child(mmi)
