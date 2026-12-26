class_name Donnees
extends Node
## Téléchargements (releases GitHub du dépôt : « donnees-france » pour l'index et les tuiles d'aperçu, une release par région pour les blocs).
## Un seul téléchargement à la fois (file d'attente) ; chaque archive est extraite dans user://finistere/<nom>/
## et gardée ; elle est retéléchargée seulement si sa version est inférieure à celle demandée.

signal pret(nom: String, dossier: String)
signal erreur(message: String)

var base_url := ""  # …/releases/download/ ; la release est donnée à chaque demande
var version := 0
var version_apercu := 0  # index « france » et tuiles « a_* » : évoluent sans retélécharger les blocs
var _file: Array[String] = []  # noms d'archives à télécharger (sans .zip)
var _en_cours := ""
var _release := {}  # nom -> release
var _http: HTTPRequest
var _tache := -1  # extraction en cours (WorkerThreadPool)
var _essais := {}  # nom -> échecs de suite
var _reprises := []  # [heure (ms), nom] : téléchargements ratés à retenter
var _recus := 0  # octets reçus au dernier progrès
var _progres_ms := 0
const BLOCAGE_MS := 20000  # rien reçu depuis ce temps : téléchargement abandonné puis retenté
var cache_max_mo := 2048.0  # au-delà, les blocs utilisés il y a le plus longtemps sont supprimés
const CACHE := "user://finistere/cache.json"
var _cache := {}  # nom -> {"mo": taille de l'archive, "t": dernière demande (s unix)}


func _ready() -> void:
	var c = JSON.parse_string(FileAccess.get_file_as_string(CACHE)) if FileAccess.file_exists(CACHE) else null
	_cache = c if c is Dictionary else {}
	_http = HTTPRequest.new()
	_http.timeout = 0.0  # gros blocs sur réseau lent : seul un blocage arrête (voir _process)
	add_child(_http)
	_http.request_completed.connect(_fini)
	if DirAccess.dir_exists_absolute("user://finistere/apercu"):  # ancien aperçu de la Bretagne, remplacé par les tuiles
		_supprimer("user://finistere/apercu")
		_cache.erase("apercu")


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec()
	if _en_cours != "" and _tache < 0:
		var recu := _http.get_downloaded_bytes()
		if recu != _recus:
			_recus = recu
			_progres_ms = t
		elif t - _progres_ms > BLOCAGE_MS:
			_http.cancel_request()
			_rate("réseau bloqué")
	for r in _reprises.duplicate():
		if t >= r[0]:
			_reprises.erase(r)
			if r[1] != _en_cours and not r[1] in _file:
				_file.append(r[1])
				_suivant()


func _exit_tree() -> void:
	if _tache >= 0:
		WorkerThreadPool.wait_for_task_completion(_tache)


## Échec : l'ancienne version déjà sur le téléphone sert si elle existe ; sinon nouvel essai après 5, 10, 20… 120 s.
func _rate(raison: String) -> void:
	var nom := _en_cours
	_en_cours = ""
	var dossier := "user://finistere/" + nom
	if FileAccess.file_exists(dossier + "/index.json"):
		pret.emit(nom, dossier)
	else:
		var n: int = _essais.get(nom, 0)
		_essais[nom] = n + 1
		_reprises.append([Time.get_ticks_msec() + mini(5 << mini(n, 5), 120) * 1000, nom])
		if n == 0:
			erreur.emit("Téléchargement de %s raté (%s), nouvel essai…" % [nom, raison])
	_suivant()


## Demande une archive (« france », « a_3_2 », « b_7_9 »…) de la release donnée ; émet `pret` quand elle est extraite.
## devant : passe en tête de la file (tuiles d'aperçu proches).
func demander(nom: String, release: String, devant := false) -> void:
	_release[nom] = release
	var dossier := "user://finistere/" + nom
	if _cache.has(nom):
		_cache[nom].t = Time.get_unix_time_from_system()
	if _a_jour(dossier):
		if not _cache.has(nom):  # bloc téléchargé avant le plafond du cache : taille estimée
			_cache[nom] = {"mo": 8.0, "t": Time.get_unix_time_from_system()}
		pret.emit.call_deferred(nom, dossier)
		return
	if nom != _en_cours and not nom in _file:
		if devant:
			_file.push_front(nom)
		else:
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
	var nom := dossier.get_file()
	var requise := version_apercu if nom == "france" or nom.begins_with("a_") else version
	return infos is Dictionary and int(infos.get("version", 0)) >= requise


func _suivant() -> void:
	if _en_cours != "" or _file.is_empty():
		return
	_en_cours = _file.pop_front()
	_http.download_file = "user://%s.zip" % _en_cours
	_recus = 0
	_progres_ms = Time.get_ticks_msec()
	if _http.request(base_url + str(_release.get(_en_cours, "")) + "/" + _en_cours + ".zip") != OK:
		_rate.call_deferred("requête impossible")


func _fini(resultat: int, code: int, _entetes: PackedStringArray, _corps: PackedByteArray) -> void:
	if resultat != HTTPRequest.RESULT_SUCCESS or code != 200:
		_rate("HTTP %d" % code)
		return
	_tache = WorkerThreadPool.add_task(_extraire.bind(_en_cours))


## En tâche de fond : un bloc de grande ville fige le jeu plus d'une demi-seconde sinon.
func _extraire(nom: String) -> void:
	var zip := "user://%s.zip" % nom
	var dossier := "user://finistere/" + nom
	var z := ZIPReader.new()
	var ok := z.open(zip) == OK
	var mo := 0.0
	if ok:
		mo = FileAccess.open(zip, FileAccess.READ).get_length() / 1048576.0
		var fichiers := z.get_files()
		fichiers.erase("index.json")
		fichiers.append("index.json")  # écrit en dernier : sa présence signifie « archive complète »
		for f in fichiers:
			if f.ends_with("/"):
				continue
			var chemin := dossier + "/" + f
			DirAccess.make_dir_recursive_absolute(chemin.get_base_dir())
			var sortie := FileAccess.open(chemin, FileAccess.WRITE)
			if sortie == null or not sortie.store_buffer(z.read_file(f)):  # mémoire du téléphone pleine
				ok = false
				break
			sortie.close()
		z.close()
	DirAccess.remove_absolute(zip)
	_extrait.call_deferred(nom, dossier, mo, ok)


func _extrait(nom: String, dossier: String, mo: float, ok: bool) -> void:
	WorkerThreadPool.wait_for_task_completion(_tache)
	_tache = -1
	if not ok:
		_rate("archive illisible ou mémoire pleine")
		return
	_en_cours = ""
	_essais.erase(nom)
	_cache[nom] = {"mo": mo, "t": Time.get_unix_time_from_system()}
	_nettoyer()
	pret.emit(nom, dossier)
	_suivant()


## Plafond du cache : supprime les blocs demandés il y a le plus longtemps (jamais l'index national ni ceux de la dernière heure).
func _nettoyer() -> void:
	var total := 0.0
	for n in _cache:
		total += float(_cache[n].mo)
	var noms := _cache.keys().filter(func(n): return n != "france" and Time.get_unix_time_from_system() - float(_cache[n].t) > 3600.0)
	noms.sort_custom(func(a, b): return float(_cache[a].t) < float(_cache[b].t))
	for n in noms:
		if total <= cache_max_mo:
			break
		_supprimer("user://finistere/" + n)
		total -= float(_cache[n].mo)
		_cache.erase(n)
	var f := FileAccess.open(CACHE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_cache))


static func _supprimer(dossier: String) -> void:
	var d := DirAccess.open(dossier)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	for sous in d.get_directories():
		_supprimer(dossier.path_join(sous))
	DirAccess.remove_absolute(dossier)
