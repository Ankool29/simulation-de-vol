# Vérification sans écran : charge chaque script .gd du projet et compte les échecs.
# godot --headless --path . -s res://tools/verif.gd
extends SceneTree

func _init() -> void:
	var echecs := 0
	var total := 0
	for chemin in _scripts("res://"):
		total += 1
		var s = load(chemin)
		if s == null or (s is GDScript and not s.can_instantiate()):
			echecs += 1
			print("ÉCHEC : ", chemin)
	print("=== VERIF : %d script(s), %d échec(s) ===" % [total, echecs])
	quit(1 if echecs > 0 else 0)

func _scripts(dossier: String) -> Array:
	var liste := []
	var d := DirAccess.open(dossier)
	if d == null:
		return liste
	for f in d.get_files():
		if f.ends_with(".gd"):
			liste.append(dossier.path_join(f))
	for sous in d.get_directories():
		if not sous.begins_with(".") and not FileAccess.file_exists(dossier.path_join(sous).path_join(".gdignore")):
			liste.append_array(_scripts(dossier.path_join(sous)))
	return liste
