extends SceneTree
## Lancer : VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run godot --rendering-driver vulkan --path . -s res://tools/vues_avions.gd (images dans /tmp/vue0..5.png)
## Vues de contrôle (profil, face, dessus) des deux avions, caméra orthographique, sol à la hauteur des roues.
var f := 0; var cam: Camera3D; var m: ModeleAvion; var w: Node3D; var i := 0; var sol: MeshInstance3D
const TYPES := ["c172x", "c310"]
const SOL := {"c172x": -1.40, "c310": -1.006}
func _init():
	w = Node3D.new(); root.add_child(w)
	var env := WorldEnvironment.new(); env.environment = Environment.new(); env.environment.background_mode = Environment.BG_COLOR; env.environment.background_color = Color(0.82, 0.86, 0.9); env.environment.ambient_light_color = Color(0.6,0.6,0.6); env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; w.add_child(env)
	var l := DirectionalLight3D.new(); l.rotation_degrees = Vector3(-55, 35, 0); w.add_child(l)
	sol = MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(40, 40); sol.mesh = pm
	var ms := StandardMaterial3D.new(); ms.albedo_color = Color(0.45, 0.55, 0.4); sol.material_override = ms; w.add_child(sol)
	cam = Camera3D.new(); w.add_child(cam); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 13.0
func _process(_d):
	f += 1
	var t: String = TYPES[i / 3]
	var v := i % 3
	if f % 4 == 1:
		if m: m.queue_free()
		m = ModeleAvion.new(); m.type_avion = t; w.add_child(m); m.construire(0); m.animer(0.0, 0.0, 0.0, 0.0, 0.0, 0, 0.0, 0, 1.0)
		sol.position.y = SOL[t]
		sol.visible = v != 2
		if v == 0: cam.position = Vector3(-30, 0.3, 1.2); cam.look_at(Vector3(0, 0.3, 1.2))
		elif v == 1: cam.position = Vector3(0, 0.3, -30); cam.look_at(Vector3(0, 0.3, 0))
		else: cam.position = Vector3(0, 30, 0.8); cam.look_at(Vector3(0, 0, 0.8), Vector3.FORWARD)
	if f % 4 == 0:
		root.get_viewport().get_texture().get_image().save_png("/tmp/vue%d.png" % i); i += 1
		if i >= 6: quit()
	return false
