class_name Piste
extends Node3D
## Piste dessinée : bande suivant le relief, marquages par shader, balisage lumineux (bords, seuil, extrémité).

const LUMIERE := preload("res://shaders/lumiere.gdshader")
const MARQUAGES := preload("res://shaders/piste.gdshader")

var _balisage: MultiMeshInstance3D


## p : piste OurAirports (donnees/aerodromes_finistere.json) : extrémités a et b [lat, lon], largeur_m.
func construire(terrain: Carte, p: Dictionary) -> void:
	var seuil := Geo.vers_jeu(p.a[0], p.a[1], terrain.centre_x, terrain.centre_y)
	var bout := Geo.vers_jeu(p.b[0], p.b[1], terrain.centre_x, terrain.centre_y)
	var longueur := seuil.distance_to(bout)
	var axe := (bout - seuil) / longueur  # x est, y = z du jeu (sud)
	var travers := Vector2(-axe.y, axe.x)  # vers la droite
	var largeur := float(p.largeur_m)
	var segments := ceili(longueur / 40.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var precedent := []
	for k in segments + 1:
		var s := longueur * k / segments
		var c := seuil + axe * s
		var y := terrain.hauteur_lisse(Vector3(c.x, 0, c.y)) + 0.3
		var g := c - travers * largeur / 2
		var d := c + travers * largeur / 2
		var ligne := [[Vector3(g.x, y, g.y), Vector2(0, s)], [Vector3(d.x, y, d.y), Vector2(1, s)]]
		if precedent:
			for q in [precedent[0], precedent[1], ligne[1], precedent[0], ligne[1], ligne[0]]:
				st.set_uv(q[1])
				st.set_normal(Vector3.UP)
				st.add_vertex(q[0])
		precedent = ligne
	var mat := ShaderMaterial.new()
	mat.shader = MARQUAGES
	mat.set_shader_parameter("longueur", longueur)
	mat.set_shader_parameter("largeur", largeur)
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
