class_name Donnees
extends Node
## Télécharge l'archive de la zone (release GitHub) une fois, la garde dans user://, la retélécharge si sa version est périmée.

signal pret(dossier: String)
signal erreur(message: String)

var _http: HTTPRequest
var _zip := ""
var _dossier := ""


func charger(url: String, nom: String, version: int) -> void:
	_dossier = "user://zones/" + nom
	var index := _dossier + "/index.json"
	if FileAccess.file_exists(index):
		var infos = JSON.parse_string(FileAccess.get_file_as_string(index))
		if infos is Dictionary and int(infos.get("version", 1)) >= version:
			pret.emit.call_deferred(_dossier)
			return
		DirAccess.remove_absolute(index)  # données périmées : on retélécharge
	_zip = "user://" + nom + ".zip"
	_http = HTTPRequest.new()
	_http.download_file = _zip
	add_child(_http)
	_http.request_completed.connect(_fini)
	var e := _http.request(url)
	if e != OK:
		erreur.emit.call_deferred("Requête impossible (erreur %d)" % e)


func progression() -> String:
	if _http == null:
		return ""
	var total := _http.get_body_size()
	var recu := _http.get_downloaded_bytes()
	if total > 0:
		return "%d %%" % int(100.0 * recu / total)
	return "%.1f Mo" % (recu / 1048576.0)


func _fini(resultat: int, code: int, _entetes: PackedStringArray, _corps: PackedByteArray) -> void:
	_http.queue_free()
	_http = null
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:
		erreur.emit("Téléchargement échoué (résultat %d, HTTP %d)" % [resultat, code])
		return
	var z := ZIPReader.new()
	if z.open(_zip) != OK:
		erreur.emit("Archive illisible")
		return
	var fichiers := z.get_files()
	fichiers.erase("index.json")
	fichiers.append("index.json")  # écrit en dernier : sa présence signifie « archive complète »
	for f in fichiers:
		if f.ends_with("/"):
			continue
		var chemin := _dossier + "/" + f
		DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
		var sortie := FileAccess.open(chemin, FileAccess.WRITE)
		sortie.store_buffer(z.read_file(f))
		sortie.close()
	z.close()
	DirAccess.remove_absolute(_zip)
	pret.emit(_dossier)
