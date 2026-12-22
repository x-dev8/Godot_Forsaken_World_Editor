extends Node

# ====================================================
# Dauerhafter Vorrat der Fertigkeits-Effekte (Wunsch des Spielers 07.12.: "alle Skill GFX Effekte bereits in den VRam
# laden ... der Werwolf soll auch die Skill GFX Effekte vom Barden im Vram haben ... genau ein mal zum Spielstart geladen
# ... unter jedem Ladebildschirm ... erst beim Beenden des Spiels wieder frei gegeben"; Grenze 1,9 GB VRAM).
# Die Liste (Plugin Data/skill_gfx.json, tools/player_data/skill_gfx.gd; lesbar in Docs/Skill-GFX-Liste.txt) nennt die GFX
# aller Spieler-Fertigkeiten aller Klassen, Rassen und Geschlechter (Aktions-, Flug-, Treffer- und Statuseffekt-GFX,
# häufigste zuerst) und ihre Klänge. Der Login-Bildschirm (login_screen.gd) legt den Vorrat beim Programmstart an; er lebt
# so lange wie das Programm (Login, Figurenauswahl, jede Welt und jeder Weltwechsel) - damit bleiben Texturen und Netze auf
# der Grafikkarte. Geladen wird im Hintergrund (ResourceLoader.load_threaded_request, höchstens IN_FLIGHT zugleich), was
# umgewandelt ist (Leiste EXPORT bzw. Map-Import: <gfx>.scn / <wav>_sfx.res); eine Szene aus älterem GFX-Code
# (gfx_refresh.gd outdated) bleibt draußen - die baut attack_fx.gd wie bisher beim ersten Abspielen. Über BUDGET_MB VRAM
# (RenderingServer: belegter Grafikspeicher) kommt nichts mehr dazu.
# Nur mit Vulkan und Fenster (wie der Kartenlader, angelica_tiles.gd threads_ok): ohne Fenster legt Godots Platzhalter-
# Renderer Texturen aus Threads nicht sicher an ("Attempting to initialize the wrong RID", texture_2d_initialize "t is null"
# - gesehen im ersten Testlauf), OpenGL hing beim Kartenlader mit Threads. Dort bleibt der Vorrat aus (mode "aus") und alles
# lädt wie bisher beim ersten Abspielen; im Hauptthread wären es ~49 ms je Datei, ~85 s für alle.
# Ebenfalls aus bei wenig Arbeitsspeicher (memory_ok: Rechner unter MIN_RAM_MB oder beim Start unter MIN_FREE_MB verfügbar,
# memory_info: unter Linux MemAvailable samt freigebbarem Datei-Zwischenspeicher) -
# Laptop des Spielers (4 GB, ~2,7 GB frei): mit Vorrat 1,9 GB RAM in 80 s, danach meldete der Intel-Treiber "out of device
# memory" (Performance-Fahrplan 3, L-g / L2).
# Messung (Testprojekt, Vulkan, 1730 GFX umgewandelt): ~8,5 s im Hintergrund, VRAM +290 MB (Texturen 190 MB, Puffer 65 MB),
# RAM +1,3 GB; ohne Vorrat kostete das erste Laden einer Datei beim Zaubern im Mittel 49 ms, höchstens 286 ms.
#   start(data_root) - Liste lesen und loslegen (einmal); scene(GfxPath) / sound(Pfad) -> geladen oder null
#   done, progress(), counts {gfx, sounds, outdated, missing, failed, budget} für Ladebildschirm, Ausgabe und Tests
# ====================================================

const LIST = "res://addons/PWE-Manager/Data/skill_gfx.json"
const IMPORTER = "res://addons/PWE-Manager/ECM/ecm_importer.gd"
const REFRESH = "res://addons/PWE-Manager/ECM/gfx_refresh.gd"
const BUDGET_MB = 1900 # MB belegter Grafikspeicher, darüber lädt der Vorrat nichts mehr nach (2-GB-Karten, Puffer nach oben)
const IN_FLIGHT = 16 # gleichzeitige Lade-Aufträge (alle auf einmal: einzelne Bilder bis 150 ms)
const MIN_RAM_MB = 6144 # Arbeitsspeicher des Rechners, darunter kein Vorrat (er kostet ~1,3 GB RAM)
const MIN_FREE_MB = 3072 # verfügbarer Arbeitsspeicher beim Start, darunter kein Vorrat

signal finished

var scenes = {} # GfxPath (relativ zu gfx\) -> PackedScene
var sounds = {} # Klang-Pfad (relativ zu sfx\) -> AudioStream
var done = false
var started = false
var mode = "" # "threads" (lädt) oder "aus" (ohne Fenster / OpenGL / wenig Arbeitsspeicher / --fx_store=aus)
var counts = {"gfx": 0, "sounds": 0, "outdated": 0, "missing": 0, "failed": 0, "budget": 0}
var total = 0 # Einträge der Liste (GFX + Klänge)
var ms = 0 # Dauer bis fertig
var vram_mb = 0 # belegter Grafikspeicher, als der Vorrat fertig war

var _queue: Array = [] # [Art "gfx" / "sfx", Pfad der Liste, Ressource]
var _loading = {} # Ressource -> [Art, Pfad der Liste]
var _refresh: Script = null
var _t0 = 0
var _handled = 0


# Liste lesen, umgewandelte Dateien suchen und das Laden beginnen -> "" oder Grund, warum es keinen Vorrat gibt
func start(data_root: String) -> String:
	if started:
		return ""
	started = true
	_t0 = Time.get_ticks_msec()
	var mem = memory_info()
	mode = "threads" if threads_ok() and memory_ok(mem) and not "--fx_store=aus" in OS.get_cmdline_user_args() else "aus" # P8
	if threads_ok() and not memory_ok(mem):
		print("Effekt-Vorrat aus: wenig Arbeitsspeicher (%d MB, davon %d MB frei)" % [int(mem.get("physical", -1)) / 1048576,
			int(mem.get("available", -1)) / 1048576])
	if mode == "aus":
		done = true
		finished.emit()
		return ""
	var d = JSON.parse_string(FileAccess.get_file_as_string(LIST)) if FileAccess.file_exists(LIST) else null
	if not d is Dictionary or not ResourceLoader.exists(IMPORTER):
		_finish()
		return "Effekt-Vorrat: %s fehlt (Plugin tools/player_data/skill_gfx.gd)" % LIST
	var importer = load(IMPORTER).new(data_root)
	importer.runtime = true
	_refresh = load(REFRESH) if ResourceLoader.exists(REFRESH) else null
	for g in d.get("gfx", []):
		var src = importer.find_game_file("gfx/" + str(g))
		var conv = importer.out_path(src, importer.SCENE_EXT) if src != "" else ""
		if conv != "" and ResourceLoader.exists(conv):
			_queue.append(["gfx", str(g), conv])
		else:
			counts["missing"] += 1
	for s in d.get("sounds", []):
		var src = importer.find_game_file("sfx/" + str(s))
		var conv = importer.out_path(src, "_sfx.res") if src != "" else ""
		if conv != "" and ResourceLoader.exists(conv):
			_queue.append(["sfx", str(s), conv])
		else:
			counts["missing"] += 1
	total = _queue.size()
	if _queue.is_empty():
		_finish()
	return ""

func scene(gfx_path: String) -> PackedScene:
	return scenes.get(gfx_path)

func sound(path: String) -> AudioStream:
	return sounds.get(path)

# Anteil fertig 0 - 1 (für den Ladebildschirm)
func progress() -> float:
	return 1.0 if done or total == 0 else float(_handled) / float(total)

# Laden in Threads möglich? (Vulkan mit Fenster, wie MAP/angelica_tiles.gd threads_ok)
static func threads_ok() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() != "gl_compatibility"

# Arbeitsspeicher wie OS.get_memory_info() (physical / available in Byte, -1 = unbekannt), unter Linux "available" aus
# /proc/meminfo MemAvailable: Godot zählt dort nur freien Speicher und Auslagerung (MemFree + SwapFree) - mit vollem
# Datei-Zwischenspeicher z.B. 1 GB statt 32 GB verfügbar, und der Vorrat blieb aus (Welt-Test 2026-12-22)
static func memory_info() -> Dictionary:
	var mem = OS.get_memory_info()
	var avail = _meminfo_kb("MemAvailable:")
	if avail > 0:
		mem["available"] = avail * 1024
	return mem

# Wert einer Zeile von /proc/meminfo in kB (0 = nicht vorhanden, z.B. nicht Linux)
static func _meminfo_kb(key: String) -> int:
	var f = FileAccess.open("/proc/meminfo", FileAccess.READ)
	if f == null:
		return 0
	while not f.eof_reached():
		var l = f.get_line()
		if l.begins_with(key):
			return int(l.trim_prefix(key).strip_edges().split(" ")[0])
	return 0

# Genug Arbeitsspeicher für den Vorrat? (memory_info(): physical / available in Byte, -1 = unbekannt)
static func memory_ok(info: Dictionary) -> bool:
	var physical = int(info.get("physical", -1))
	var available = int(info.get("available", -1))
	if physical > 0 and physical < MIN_RAM_MB * 1048576:
		return false
	return available <= 0 or available >= MIN_FREE_MB * 1048576

static func video_mb() -> int:
	return int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576)

func _process(_delta: float) -> void:
	if done or not started:
		return
	for res in _loading.keys():
		var st = ResourceLoader.load_threaded_get_status(res)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		var what: Array = _loading[res]
		_loading.erase(res)
		_handled += 1
		var r = ResourceLoader.load_threaded_get(res) if st == ResourceLoader.THREAD_LOAD_LOADED else null
		if what[0] == "gfx":
			if not r is PackedScene:
				counts["failed"] += 1
			elif _refresh != null and _refresh.outdated(r):
				counts["outdated"] += 1 # älterer GFX-Code: attack_fx.gd baut sie neu, wenn sie gebraucht wird
			else:
				scenes[what[1]] = r
				counts["gfx"] += 1
		elif r is AudioStream:
			sounds[what[1]] = r
			counts["sounds"] += 1
		else:
			counts["failed"] += 1
	var room = video_mb() < BUDGET_MB
	while room and not _queue.is_empty() and _loading.size() < IN_FLIGHT:
		var e: Array = _queue.pop_front()
		if ResourceLoader.load_threaded_request(e[2], "", true) == OK:
			_loading[e[2]] = [e[0], e[1]]
		else:
			_handled += 1
			counts["failed"] += 1
	if not room and not _queue.is_empty():
		counts["budget"] = _queue.size() # über der Grenze: der Rest lädt wie bisher beim ersten Abspielen
		_handled += _queue.size()
		_queue.clear()
	if _queue.is_empty() and _loading.is_empty():
		_finish()

# Programmende während des Ladens: laufende Aufträge abholen (sonst hängen ihre Ressourcen beim Beenden)
func _exit_tree() -> void:
	for res in _loading.keys():
		ResourceLoader.load_threaded_get(res)
	_loading.clear()
	_queue.clear()

func _finish() -> void:
	done = true
	ms = Time.get_ticks_msec() - _t0
	vram_mb = video_mb()
	print("Effekt-Vorrat: %d GFX, %d Klänge in %d ms (VRAM jetzt %d MB; nicht umgewandelt %d, veraltet %d, Fehler %d, über der Grenze %d)" % [
		counts["gfx"], counts["sounds"], ms, vram_mb, counts["missing"], counts["outdated"], counts["failed"], counts["budget"]])
	finished.emit()
