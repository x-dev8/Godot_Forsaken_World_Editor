extends Node

# ====================================================
# Hintergrundmusik und Umgebungsklang (CELBackMusic, Bug-Fahrplan B28). Hängt am Login (login_screen.gd) und bleibt über
# Figurenauswahl und Welt bestehen.
#   play_list(Dateien, Schleife)  Musik wie CECWorld::_UpdatePrecinctMusic: neue Liste -> beim ersten Stück anfangen
#                                 (gleiche Liste: nichts); Schleife 0 einmal, 1 die ganze Liste immer wieder, 2 das erste
#                                 Stück einmal, dann die übrigen (LOOP_NONE / LOOP_WHOLE / LOOP_SKIPFIRST); Pause 0
#                                 (SetSilenceTime(0)). Dateien wie in precinct.clt ("Music\Human04_Other.ogg") oder relativ
#                                 zu music\ ("login01_login.ogg").
#   play_ambience(Datei)          Umgebungsklang (PlayBackSFX, relativ zu sfx\, endlos), "" = aus
#   stop_music()
# Wechsel blenden über (FADE). Busse "Musik" / "Umgebung" aus audio.gd.
# Ein noch nicht geladenes Stück lädt ein Hintergrund-Thread (WorkerThreadPool; der erste Zugriff des Importers baut den
# Index der Spieldaten, ~1 s) und es beginnt, sobald es da ist. Immer nur ein Thread am Importer: wer ihn im Hauptthread
# braucht (preload_music, play_ambience), wartet erst auf den laufenden. Umgebungsklänge (B12): preload_ambience lädt die der
# Gebiete einer Map hinter dem Ladebildschirm in einen Zwischenspeicher - beim Betreten eines Gebiets lud play_ambience sonst
# mitten im Spiel und wartete dazu noch auf das Laden der Musik (Lauf-Test: ~250 ms in einem Bild).
# Login und Figurenauswahl: LOGIN_MUSIC (CECGameRun::PlayLoginMusic(1): music\login01_login.ogg).
# ====================================================

const Audio = preload("audio.gd")
const IMPORTER = "res://addons/PWE-Manager/ECM/ecm_importer.gd"
const LOGIN_MUSIC = "login01_login.ogg"
const FADE = 1.5 # s
const LOOP_NONE = 0
const LOOP_WHOLE = 1
const LOOP_SKIPFIRST = 2

var importer = null # ecm_importer.gd (runtime): source_music / source_sound
var playlist: Array = []
var loop_type = LOOP_WHOLE
var index = -1
var current = "" # laufendes Stück (wie übergeben)
var ambience = "" # laufender Umgebungsklang
var loaded: Array = [] # [Datei, ms] geladene Stücke (Tests, Messung)
var _music: AudioStreamPlayer = null
var _env: AudioStreamPlayer = null
var _streams = {} # Datei -> AudioStream (auch null = fehlt)
var _ambience_streams = {} # Umgebungsklang -> endloser AudioStream (auch null = fehlt)
var _task = -1 # WorkerThreadPool-Aufgabe, die ein Stück lädt
var _task_file = ""
var _task_result: AudioStream = null
var _task_ms = 0.0


func setup(data_root: String) -> String:
	if not ResourceLoader.exists(IMPORTER):
		return "Plugin PWE-Manager fehlt: keine Musik"
	importer = load(IMPORTER).new(data_root)
	importer.runtime = true
	Audio.ensure_buses()
	return ""

func play_list(files: Array, loop: int = LOOP_WHOLE) -> void:
	if files == playlist and loop == loop_type: # dieselbe Liste (auch wenn sie mit Schleife 0 zu Ende ist): nichts
		return
	playlist = files.duplicate()
	loop_type = loop
	index = -1
	if playlist.is_empty():
		stop_music()
		return
	_play_index(0)

func stop_music() -> void:
	playlist = []
	index = -1
	current = ""
	_fade_out(_music)
	_music = null

func play_ambience(file: String) -> void:
	if file == ambience:
		return
	ambience = file
	_fade_out(_env)
	_env = null
	if file == "" or importer == null:
		return
	var stream = _ambience(file)
	if stream == null:
		return
	_env = _player(Audio.AMBIENCE, stream, "Umgebungsklang")

# Umgebungsklänge vorab (die der Gebiete einer Map, hinter dem Ladebildschirm) -> Anzahl geladener
func preload_ambience(files: Array) -> int:
	var n = 0
	for f in files:
		if str(f) != "" and _ambience(str(f)) != null:
			n += 1
	return n

# Umgebungsklang aus dem Zwischenspeicher, sonst jetzt laden (wartet auf eine laufende Musik-Aufgabe: ein Thread am Importer)
func _ambience(file: String) -> AudioStream:
	if not _ambience_streams.has(file):
		_finish_task()
		var t0 = Time.get_ticks_usec()
		var raw = importer.source_sound(file) if importer != null else null
		_ambience_streams[file] = _endless(raw)
		if raw != null and _ambience_streams[file] != raw:
			importer._cache.erase("sfx:" + file.strip_edges().to_lower()) # nur die endlose Kopie halten (WAV: s1 sonst doppelt, 18 MB)
		loaded.append(["Umgebung: " + file, (Time.get_ticks_usec() - t0) / 1000.0])
	return _ambience_streams[file]

# Musik vorab laden (Stücke der Gebiete einer Map), damit der Wechsel beim Betreten eines Gebiets nicht ruckelt
func preload_music(files: Array) -> int:
	var n = 0
	for f in files:
		if _stream(str(f)) != null:
			n += 1
	return n

func is_playing() -> bool:
	return _music != null and _music.playing

func _play_index(i: int) -> void:
	index = i
	_fade_out(_music)
	_music = null
	current = ""
	_kick()

# Das gewünschte Stück (playlist[index]) starten bzw. laden lassen
func _kick() -> void:
	if index < 0 or index >= playlist.size() or _music != null:
		return
	var file = str(playlist[index])
	if _streams.has(file):
		var stream: AudioStream = _streams[file]
		if stream == null:
			return
		current = file
		_music = _player(Audio.MUSIC, stream, "Musik")
		_music.finished.connect(_on_finished.bind(_music))
	elif _task < 0 and importer != null:
		_task_file = file
		_task_result = null
		_task = WorkerThreadPool.add_task(_load_task.bind(file), false, "Musik laden")

func _load_task(file: String) -> void:
	var t0 = Time.get_ticks_usec()
	_task_result = importer.source_music(_rel(file))
	_task_ms = (Time.get_ticks_usec() - t0) / 1000.0

func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		_finish_task()

# Laufende Lade-Aufgabe abschließen (wartet, falls sie noch läuft), dann das gewünschte Stück starten / laden
func _finish_task() -> void:
	if _task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_streams[_task_file] = _task_result
	loaded.append([_task_file, _task_ms])
	_task_file = ""
	_task_result = null
	_kick()

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

func _on_finished(p: AudioStreamPlayer) -> void:
	if p != _music:
		return
	var n = playlist.size()
	var next: int
	match loop_type:
		LOOP_NONE:
			next = index + 1 if index + 1 < n else -1
		LOOP_SKIPFIRST:
			next = index + 1 if index + 1 < n else (1 if n > 1 else 0)
		_:
			next = (index + 1) % n
	if next < 0:
		_music.queue_free()
		_music = null
		current = ""
		return
	_play_index(next)

func _stream(file: String) -> AudioStream:
	_finish_task()
	if not _streams.has(file):
		var t0 = Time.get_ticks_usec()
		_streams[file] = importer.source_music(_rel(file)) if importer != null else null
		loaded.append([file, (Time.get_ticks_usec() - t0) / 1000.0])
	return _streams[file]

# Pfad relativ zu music\ (precinct.clt nennt "Music\Datei.ogg")
static func _rel(file: String) -> String:
	var rel = file.replace("/", "\\")
	return rel.substr(6) if rel.to_lower().begins_with("music\\") else rel

# Umgebungsklang endlos (die WAV der Gebiete haben keine Schleife)
static func _endless(stream: AudioStream) -> AudioStream:
	var wav = stream as AudioStreamWAV
	if wav == null or wav.loop_mode != AudioStreamWAV.LOOP_DISABLED:
		return stream
	var copy: AudioStreamWAV = wav.duplicate()
	copy.loop_mode = AudioStreamWAV.LOOP_FORWARD
	copy.loop_begin = 0
	copy.loop_end = int(wav.get_length() * wav.mix_rate)
	return copy

func _player(bus: StringName, stream: AudioStream, node_name: String) -> AudioStreamPlayer:
	var p = AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus
	p.stream = stream
	p.volume_db = linear_to_db(0.0001)
	add_child(p)
	p.play()
	create_tween().tween_method(func(v): if is_instance_valid(p): p.volume_db = linear_to_db(v), 0.0001, 1.0, FADE)
	return p

func _fade_out(p: AudioStreamPlayer) -> void:
	if p == null or not is_instance_valid(p):
		return
	var from = db_to_linear(p.volume_db)
	var tw = create_tween()
	tw.tween_method(func(v): if is_instance_valid(p): p.volume_db = linear_to_db(v), maxf(from, 0.0001), 0.0001, FADE)
	tw.tween_callback(p.queue_free)
