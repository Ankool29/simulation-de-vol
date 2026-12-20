class_name Donnees
extends Node
## Téléchargements (release GitHub « donnees-finistere ») : index, aperçu global, puis blocs à la demande.
## Un seul téléchargement à la fois (file d'attente) ; chaque archive est extraite dans user://finistere/<nom>/
## et gardée ; elle est retéléchargée seulement si sa version est inférieure à celle demandée.

signal pret(nom: String, dossier: String)
signal erreur(message: String)

var base_url := ""
var version := 0
var version_apercu := 0  # l'aperçu peut évoluer seul (carte de navigation) sans retélécharger les blocs
var _file: Array[String] = []  # noms d'archives à télécharger (sans .zip)
var _en_cours := ""
var _http: HTTPRequest


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 120.0
	add_child(_http)
	_http.request_completed.connect(_fini)


## Demande une archive (« apercu », « b_7_9 »…) ; émet `pret` quand elle est extraite.
func demander(nom: String) -> void:
	var dossier := "user://finistere/" + nom
	if _a_jour(dossier):
		pret.emit.call_deferred(nom, dossier)
		return
	if nom != _en_cours and not nom in _file:
		_file.append(nom)
		_suivant()


func en_attente() -> int:
	return _file.size() + (1 if _en_cours != "" else 0)


func progression() -> String:
	if _en_cours == "":
		return ""
	var total := _http.get_body_size()
	var recu := _http.get_downloaded_bytes()
	var t := "%.1f Mo" % (recu / 1048576.0) if total <= 0 else "%d %%" % int(100.0 * recu / total)
	return "%s %s" % [_en_cours, t]


func _a_jour(dossier: String) -> bool:
	var index := dossier + "/index.json"
	if not FileAccess.file_exists(index):
		return false
	var infos = JSON.parse_string(FileAccess.get_file_as_string(index))
	var requise := version_apercu if dossier.ends_with("/apercu") and version_apercu > 0 else version
	return infos is Dictionary and int(infos.get("version", 0)) >= requise


func _suivant() -> void:
	if _en_cours != "" or _file.is_empty():
		return
	_en_cours = _file.pop_front()
	_http.download_file = "user://%s.zip" % _en_cours
	if _http.request(base_url + _en_cours + ".zip") != OK:
		erreur.emit("Requête impossible (%s)" % _en_cours)
		_en_cours = ""


func _fini(resultat: int, code: int, _entetes: PackedStringArray, _corps: PackedByteArray) -> void:
	var nom := _en_cours
	_en_cours = ""
	var zip := "user://%s.zip" % nom
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:
		erreur.emit("Téléchargement de %s échoué (HTTP %d)" % [nom, code])
		_suivant()
		return
	var dossier := "user://finistere/" + nom
	var z := ZIPReader.new()
	if z.open(zip) != OK:
		erreur.emit("Archive %s illisible" % nom)
		_suivant()
		return
	var fichiers := z.get_files()
	fichiers.erase("index.json")
	fichiers.append("index.json")  # écrit en dernier : sa présence signifie « archive complète »
	for f in fichiers:
		if f.ends_with("/"):
			continue
		var chemin := dossier + "/" + f
		DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
		var sortie := FileAccess.open(chemin, FileAccess.WRITE)
		sortie.store_buffer(z.read_file(f))
		sortie.close()
	z.close()
	DirAccess.remove_absolute(zip)
	pret.emit(nom, dossier)
	_suivant()
