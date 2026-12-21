class_name Sons
extends Node
## Sons générés en code (pas de fichiers) : moteur(s) selon le régime et les gaz, souffle selon la vitesse,
## roulement au sol, avertisseur de décrochage, choc du toucher. Un flux audio mono rempli à chaque image.

const FREQ := 22050.0

var avion: Avion
var actif := true
var _lecteur: AudioStreamPlayer
var _flux: AudioStreamGeneratorPlayback
var _ph := [0.0, 0.0]  # phases des moteurs
var _ph_alarme := 0.0
var _souffle := 0.0  # bruit filtré (vent)
var _grave := 0.0  # bruit filtré (roues)
var _choc := 0.0  # enveloppe du toucher
var _au_sol := true


func _ready() -> void:
	var g := AudioStreamGenerator.new()
	g.mix_rate = FREQ
	g.buffer_length = 0.2
	_lecteur = AudioStreamPlayer.new()
	_lecteur.stream = g
	_lecteur.volume_db = -6.0
	add_child(_lecteur)
	_lecteur.play()
	_flux = _lecteur.get_stream_playback()


func _process(_delta: float) -> void:
	if _flux == null:
		return
	var n := _flux.get_frames_available()
	if n <= 0:
		return
	var m: Dictionary = avion.mesures if avion else {}
	var muet: bool = not actif or avion == null or avion.gele
	var gaz: float = avion.commandes.gaz if avion else 0.0
	var regimes := [float(m.get("regime", 0.0)), float(m.get("regime2", 0.0)) if avion and avion.bimoteur else 0.0]
	var vit := float(m.get("vitesse_kt", 0.0))
	var sol: bool = m.get("au_sol", true)
	if sol and not _au_sol and vit > 25.0:
		_choc = 1.0
	_au_sol = sol
	var a_moteur := 0.0 if muet else (0.10 + 0.22 * gaz)
	var a_vent := 0.0 if muet else clampf(vit / 140.0, 0.0, 1.2) ** 2 * 0.35
	var k_vent := clampf(0.05 + vit / 600.0, 0.05, 0.4)
	var a_roues := 0.0 if muet or not sol else clampf(vit / 50.0, 0.0, 1.0) * 0.25
	var alarme: bool = not muet and m.get("decrochage", false)
	var pas := [regimes[0] / 60.0 * 2.0 / FREQ, regimes[1] / 60.0 * 2.0 * 1.013 / FREQ]  # 2 explosions par tour (4 cylindres)
	var tampon := PackedVector2Array()
	tampon.resize(n)
	for i in n:
		var s := 0.0
		for k in 2:
			if pas[k] > 0.0:
				_ph[k] = fmod(_ph[k] + pas[k], 1.0)
				var x: float = _ph[k]
				s += a_moteur * ((x * 2.0 - 1.0) * 0.6 + sin(x * TAU * 2.0) * 0.4) * (1.0 + randf_range(-0.15, 0.15))
		var b := randf_range(-1.0, 1.0)
		_souffle += (b - _souffle) * k_vent
		_grave += (b - _grave) * 0.02
		s += _souffle * a_vent + _grave * a_roues * 3.0
		if alarme:
			_ph_alarme = fmod(_ph_alarme + 560.0 / FREQ, 1.0)
			s += (0.18 if _ph_alarme < 0.5 else -0.18)
		if _choc > 0.0:
			s += _grave * 6.0 * _choc
			_choc = maxf(_choc - 1.0 / (0.18 * FREQ), 0.0)
		s = clampf(s, -1.0, 1.0)
		tampon[i] = Vector2(s, s)
	_flux.push_buffer(tampon)
