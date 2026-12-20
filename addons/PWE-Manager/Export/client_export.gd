@tool
extends Node

# ====================================================
# "Client Export for Linux" (Leiste EXPORT, Performance-Fahrplan P2f / P4-C). Schritte, jeder in einem eigenen Godot-Prozess
# (der Speicher einer Umwandlung ist danach wieder frei), mehrere gleichzeitig (P4-C):
#   1. Maps: jede Map der Spieldaten (maps/<Name>/<Name>.trn2) mit export_job.gd --job=map umwandeln. Übersprungen wird,
#      was schon mit dem jetzigen Code umgewandelt ist (Stempel in STATE_FILE; "alles neu" wandelt alles um).
#   1b. Figuren (P2f2): export_job.gd --job=figuren (Skelette, Aktionen, Köpfe / Frisuren / Standardkleidung, Listen), danach
#      die Listen in Teilen: --job=ausruestung (je PART_EQUIP Rüstungs-Skins / Waffen) und --job=effekte (je PART_GFX GFX);
#      jeder Teil hat seinen Stempel (Code + Liste), fertige Teile überspringt der nächste Lauf
#   1c. Tabellen (P2f3): export_job.gd --job=tabellen - Lua, Quests samt Index, elements.data (je Liste), path.data,
#      Konfigurationen, Wegekarten in den umgewandelten Speicher (Data/angelica_store.gd); unveränderte Dateien bleiben
#   1d. Oberfläche (P2f4): export_job.gd --job=oberflaeche in 4 Teilen (gemeinsam, Deu, Eng, Franz) - Bilder, Dialoge
#      (fertig gelesen), Texttabellen, Dialog-Listen, Schriften; Stempel samt Stand des Dialog-Lesers (angelica_ui.gd)
#   1e. Klänge (P2f5): export_job.gd --job=klaenge - Klänge der Figuren, des Clients und der Oberfläche, Musik
#   1f. GFX-Pakete (Performance-Fahrplan 3 X2): export_job.gd --job=gfx_pakete - alle GFX mit der nativen Laufzeit übersetzt,
#      je Gruppe ein Paket (Fertigkeiten / übrige) nach res://ECM_Import/GFX_Pakete (client_gfx.gd); Stempel = Code +
#      Übersetzer + Fertigkeits-Liste + geänderte GFX in GFX_Edit (client_gfx.gd input_stamp)
#   2. Aufräumen: export_job.gd --job=cleanup (alte .tscn neben .scn -> Papierkorb; verwaiste Shader-Dateien und
#      Zwischendateien abgebrochener Prozesse löschen)
#   3. Export: Vorgabe PRESET in export_presets.cfg anlegen, falls sie fehlt, dann
#      godot --headless --path <Projekt> --export-release PRESET res://Export/Client-Linux/PWE-Client.x86_64
#      ohne res://ECM_Import (EXCLUDE) - Code, Plugin-Daten, eigene Dialoge; gleichzeitig daneben
#   3b. Daten-Paket (P4-C): export_job.gd --job=paket packt res://ECM_Import mit PCKPacker nach PWE-Client.daten.pck. Godots
#      Export braucht ~10 ms CPU je Datei auf einem Kern (131.000 Dateien: 22 min), PCKPacker für dieselben 9,5 GB 20 s.
#      Das exportierte Spiel lädt die Zusatz-Pakete beim Start (game/main.gd load_data_packs).
#   3c. Patcher (Performance-Fahrplan 4, 2026-12-20): export_job.gd --job=patcher nach dem Export - PWE-Patcher.pck (eigene
#      Projekt-Einstellungen, Skin des Original-Patchers) und PWE-Patcher.x86_64 neben dem Spiel (client_patcher.gd).
# Gleichzeitig (P4-C): Phasen - 1. alle Umwandlungen nebeneinander (die Teile von Ausrüstung / Effekten erst nach den
# Figuren), 2. Aufräumen allein, 3. Export und Daten-Paket nebeneinander. Wie viele zugleich:
#   - Kerne: options.processes, 0 = automatisch Kerne - 1 (cpu_info: /proc/cpuinfo, sonst Godots Prozessorzahl)
#   - Speicher: ein Schritt startet nur, wenn der freie Speicher (MemAvailable) abzüglich des Puffers für andere Programme
#     (options.reserve_gb, < 0 = automatisch auto_reserve) und abzüglich dessen, was die laufenden Prozesse noch brauchen
#     werden, für seine Schätzung reicht. Schätzung = Spitze desselben Schritts im letzten Lauf (Stempel-Datei) * 1,25 +
#     256 MB, sonst DEFAULT_PEAK_MB. Allein startet ein Schritt immer, sobald etwas mehr als die Untergrenze frei ist.
#   - Fällt der freie Speicher unter die Untergrenze (halber Puffer, 1 - 3 GB), endet der zuletzt gestartete Prozess und
#     läuft später allein; war er allein, schlägt der Schritt fehl.
#   - Die längsten Schritte zuerst (Dauer aus dem letzten Lauf), die Figuren vor allem anderen (sie geben die Teile frei).
# Die Prozesse laufen unter Linux mit niedrigerer Priorität (nice 10), damit der Editor bedienbar bleibt. Dateien, die
# mehrere Prozesse schreiben können (Modelle, GFX, Shader, Texturen, Speicher-Blobs), schreibt ECM/safe_write.gd über eine
# Zwischendatei. Abbrechen beendet alle laufenden Prozesse; fertige Schritte bleiben im Stempel, der nächste Lauf macht dort
# weiter. Ausgaben der Prozesse: res://Export/logs/ (je Schritt eine Datei).
# Benutzt von export_panel.gd (Editor), export_cli.gd (Kommandozeile) und ecm_gfx_panel.gd (Speicher-Rechnung beim Map-Import).
# ====================================================

signal line(text: String) # eine Zeile für das Protokoll
signal progress(fraction: float, text: String)
signal finished(ok: bool, summary: String)

const PLUGIN = "res://addons/PWE-Manager/"
const JOB = PLUGIN + "Export/export_job.gd"
const OUT_DIR = "res://Export"
const STATE_FILE = OUT_DIR + "/client_linux.json"
const LOG_DIR = OUT_DIR + "/logs"
const BUILD_DIR = OUT_DIR + "/Client-Linux"
const BINARY = "PWE-Client.x86_64"
const PRESET = "PWE-Client Linux"
const PRESETS_FILE = "res://export_presets.cfg"
const IMPORT_ROOT = "res://ECM_Import"
# Was nicht ins Spiel gehört (Ordner mit .gdignore erfasst Godot ohnehin nicht)
# res://ECM_Import packt der Schritt Daten-Paket (P4-C)
const EXCLUDE = "Stock-PWE-Client/*, Stock-PWE-Server/*, GFX_Load/*, Export/*, addons/PWE-Manager/Docs/*, addons/PWE-Manager/tools/*, ECM_Import/*"
# Dateien ohne Godot-Ressource, die Client und Plugin-Leser zur Laufzeit lesen (GBK-Tabelle, Server-Daten der Maps, eigene
# Dialoge des Spiels game/client/ui/*.xml)
const INCLUDE = "*.json, *.bin, *.data, *.prmap, *.pdhmap, *.hmap, *.bht, *.cfg, *.txt, *.xml"
# Code, von dem das Ergebnis einer Map-Umwandlung abhängt (Leisten / Docks nicht)
const STAMP_DIRS = ["ECM", "GFX", "MAP", "Data"]
const STAMP_FILES = ["Server/spawn_builder.gd", "Server/npcgen.gd", "Server/brushes.gd", "Export/export_job.gd", "Export/client_assets.gd",
	"Export/client_tables.gd", "Export/client_ui.gd", "Export/client_sounds.gd", "Export/client_gfx.gd"]
const WEIGHT_SOUNDS = 1.0
const GfxPacks = preload("client_gfx.gd")
const Patcher = preload("client_patcher.gd")
const WEIGHT_GFX_PACKS = 0.5
const UIConv = preload("client_ui.gd")
const WEIGHT_UI = 1.5
const WEIGHT_TABLES = 2.0
const Assets = preload("client_assets.gd")
const PART_EQUIP = 400 # Einträge der Ausrüstungs-Liste je Prozess
const PART_GFX = 300 # GFX je Prozess
const WEIGHT_FIGURES = 2.0
const WEIGHT_PART = 1.0
const STAMP_SKIP = ["_panel.gd", "_dock.gd", "gfx_buttons.gd"]
const WEIGHT_MAP = 1.0
const WEIGHT_CLEANUP = 0.5
const WEIGHT_EXPORT = 1.0
const WEIGHT_PACK = 1.0
const WEIGHT_PATCHER = 0.2
const DATA_PACK = "PWE-Client.daten.pck" # neben BINARY, lädt game/main.gd
const POLL = 0.25 # s zwischen zwei Blicken auf die Prozesse
const GB = 1073741824.0
const MB = 1048576
# Speicher-Schätzung ohne Messung aus einem früheren Lauf (MB, je Art; gemessen 2026-11: Maps 0,3 - 1,9 GB, Teile < 1 GB)
const DEFAULT_PEAK_MB = {"map": 2048, "figuren": 2048, "ausruestung": 1536, "effekte": 1536, "tabellen": 2048, "oberflaeche": 1536,
	"klaenge": 1024, "gfx_pakete": 768, "cleanup": 512, "export": 2048, "paket": 1024, "patcher": 256}
# Dauer ohne Messung (ms, für Reihenfolge und Restzeit)
const DEFAULT_MS = {"map": 60000, "figuren": 120000, "ausruestung": 40000, "effekte": 40000, "tabellen": 120000, "oberflaeche": 60000,
	"klaenge": 60000, "gfx_pakete": 15000, "cleanup": 10000, "export": 120000, "paket": 60000, "patcher": 3000}
const PEAK_MARGIN = 1.25
const PEAK_EXTRA_MB = 256
const KILL_PAUSE_MS = 3000 # nach dem Beenden eines Prozesses wegen Speichers so lange nichts Neues starten
const NICE = "/usr/bin/nice"

var options = {
	"root": "res://Stock-PWE-Client", # Spieldaten
	"maps": [], # nur diese Maps (Namen wie "s9"), leer = alle
	"force": false, # alles neu umwandeln
	"processes": 0, # gleichzeitige Prozesse, 0 = automatisch (auto_processes)
	"reserve_gb": -1.0, # Speicher-Puffer für andere Programme (GB), < 0 = automatisch (auto_reserve)
	"assets": true, # Figuren, Ausrüstung, Effekte (P2f2)
	"tables": true, # Tabellen, Texte, Lua (P2f3)
	"ui": true, # Oberfläche (P2f4)
	"sounds": true, # Klänge und Musik (P2f5)
	"gfx_packs": true, # GFX-Pakete für die native Laufzeit (Performance-Fahrplan 3 X2)
	"cleanup": true,
	"export": true,
}
var running = false

var _jobs: Array = [] # {kind, name, label, weight, args, stamp?, status: wait / run / ok / fail, alone?, phase (0 Umwandeln, 1 Aufräumen, 2 Export)}
var _active: Array = [] # laufende Prozesse {job, pid, stdio, stderr, log, out, peak, rss, t0, est}
var _parallel = 1
var _reserve = 0 # Bytes, die anderen Programmen bleiben
var _floor = 0 # darunter endet der zuletzt gestartete Prozess
var _run_t0 = 0
var _poll_left = 0.0
var _hold_until = 0
var _state = {}
var _stamp = ""
var _failed: Array = []
var _skipped = 0
var _done_weight = 0.0
var _total_weight = 0.0
var _cancel = false
var _skipped_assets: Array = [] # übersprungene (aktuelle) Figuren / Teile
var _peak_sum = 0 # größte Summe des Speichers aller laufenden Prozesse
var _most_active = 0 # meiste Prozesse zugleich
var _waiting_ram = false # nichts läuft, und der nächste Schritt wartet auf Speicher


# ====================================================
# START / ABBRUCH
# ====================================================
func start(opts: Dictionary = {}) -> String:
	if running:
		return "läuft schon"
	options.merge(opts, true)
	_stamp = code_stamp()
	_state = _load_state()
	var maps = list_maps(str(options["root"]))
	if maps.is_empty():
		return "keine Maps unter %s/maps" % options["root"]
	var wanted: Array = options["maps"]
	_jobs = []
	_skipped = 0
	_skipped_assets = []
	var parts_now = false
	for m in maps:
		if not wanted.is_empty() and not m["name"] in wanted:
			continue
		if not bool(options["force"]) and map_current(m["name"]):
			_skipped += 1
			continue
		_add({"kind": "map", "name": m["name"], "src": m["src"], "weight": WEIGHT_MAP,
			"label": "Map " + m["name"], "args": ["--job=map", "--src=" + m["src"], "--root=" + str(options["root"]),
			"--written=" + ProjectSettings.globalize_path(LOG_DIR.path_join("map_%s_dateien.txt" % m["name"]))]})
	if bool(options["assets"]):
		if not bool(options["force"]) and str(_state.get("figuren", "")) == _stamp and FileAccess.file_exists(Assets.LIST_EQUIP) \
				and FileAccess.file_exists(Assets.LIST_GFX):
			_skipped_assets = ["Figuren"]
			parts_now = true # Listen liegen schon da: Teile gleich einplanen
		else:
			_add({"kind": "figuren", "name": "figuren", "weight": WEIGHT_FIGURES, "label": "Figuren",
				"args": ["--job=figuren", "--root=" + str(options["root"]),
				"--written=" + ProjectSettings.globalize_path(LOG_DIR.path_join("figuren_dateien.txt"))]})
	if bool(options["tables"]):
		if not bool(options["force"]) and str(_state.get("tabellen", "")) == _stamp:
			_skipped_assets.append("Tabellen")
		else:
			_add({"kind": "tabellen", "name": "tabellen", "weight": WEIGHT_TABLES, "label": "Tabellen",
				"args": ["--job=tabellen", "--root=" + str(options["root"]),
				"--written=" + ProjectSettings.globalize_path(LOG_DIR.path_join("tabellen_dateien.txt"))]})
	if bool(options["ui"]):
		var ui_stamp = "%s_%s" % [_stamp, UIConv.UI.code_stamp()]
		for part in UIConv.PARTS:
			var name = "oberflaeche_" + part.to_lower()
			if not bool(options["force"]) and str(_state.get(name, "")) == ui_stamp:
				_skipped_assets.append("Oberfläche " + part)
				continue
			_add({"kind": "oberflaeche", "name": name, "weight": WEIGHT_UI, "label": "Oberfläche " + part,
				"stamp": ui_stamp, "args": ["--job=oberflaeche", "--part=" + part, "--root=" + str(options["root"]),
				"--written=" + ProjectSettings.globalize_path(LOG_DIR.path_join("%s_dateien.txt" % name))]})
	if bool(options["sounds"]):
		if not bool(options["force"]) and str(_state.get("klaenge", "")) == _stamp:
			_skipped_assets.append("Klänge")
		else:
			_add({"kind": "klaenge", "name": "klaenge", "weight": WEIGHT_SOUNDS, "label": "Klänge",
				"args": ["--job=klaenge", "--root=" + str(options["root"]),
				"--written=" + ProjectSettings.globalize_path(LOG_DIR.path_join("klaenge_dateien.txt"))]})
	if bool(options["gfx_packs"]):
		var gfx_stamp = "%s_%s" % [_stamp, GfxPacks.input_stamp()]
		var have = FileAccess.file_exists(GfxPacks.pack_path(GfxPacks.GROUP_SKILLS)) and FileAccess.file_exists(GfxPacks.pack_path(GfxPacks.GROUP_OTHER))
		if not bool(options["force"]) and have and str(_state.get("gfx_pakete", "")) == gfx_stamp:
			_skipped_assets.append("GFX-Pakete")
		else:
			_add({"kind": "gfx_pakete", "name": "gfx_pakete", "weight": WEIGHT_GFX_PACKS, "label": "GFX-Pakete",
				"stamp": gfx_stamp, "args": ["--job=gfx_pakete", "--root=" + str(options["root"]),
				"--written=" + ProjectSettings.globalize_path(LOG_DIR.path_join("gfx_pakete_dateien.txt"))]})
	if bool(options["cleanup"]):
		_add({"kind": "cleanup", "name": "aufraeumen", "weight": WEIGHT_CLEANUP, "label": "Aufräumen", "phase": 1,
			"args": ["--job=cleanup"]})
	if bool(options["export"]):
		_add({"kind": "export", "name": "export", "weight": WEIGHT_EXPORT, "label": "Godot-Export Linux", "phase": 2})
		_add({"kind": "paket", "name": "daten_paket", "weight": WEIGHT_PACK, "label": "Daten-Paket", "phase": 2,
			"args": ["--job=paket", "--out=" + ProjectSettings.globalize_path(BUILD_DIR.path_join(DATA_PACK))]})
		_add({"kind": "patcher", "name": "patcher", "weight": WEIGHT_PATCHER, "label": "Patcher", "phase": 3,
			"args": ["--job=patcher", "--out=" + ProjectSettings.globalize_path(BUILD_DIR), "--root=" + str(options["root"])]})
	DirAccess.make_dir_recursive_absolute(LOG_DIR)
	_write_gdignore()
	_total_weight = 0.0
	for j in _jobs:
		_total_weight += float(j["weight"])
	_done_weight = 0.0
	_failed = []
	_cancel = false
	_active = []
	_peak_sum = 0
	_most_active = 0
	_waiting_ram = false
	var cpu = cpu_info()
	_parallel = int(options["processes"]) if int(options["processes"]) > 0 else auto_processes(cpu)
	_reserve = int(float(options["reserve_gb"]) * GB) if float(options["reserve_gb"]) >= 0.0 else auto_reserve()
	_floor = memory_floor(_reserve)
	var n_maps = _jobs.filter(func(j): return j["kind"] == "map").size()
	line.emit("Client-Export Linux: %d Maps umwandeln, %d schon aktuell; Stand des Codes %s" % [n_maps, _skipped, _stamp.left(8)])
	line.emit("Rechner: %d Kerne / %d Threads -> bis zu %d Prozesse gleichzeitig%s; Speicher %.1f GB, frei %.1f GB, Puffer für andere Programme %.1f GB%s"
		% [cpu["cores"], cpu["threads"], _parallel, "" if int(options["processes"]) <= 0 else " (eingestellt)", total_memory() / GB,
		available_memory() / GB, _reserve / GB, "" if float(options["reserve_gb"]) < 0.0 else " (eingestellt)"])
	if not _skipped_assets.is_empty():
		line.emit("Schon aktuell: " + ", ".join(_skipped_assets))
	if parts_now:
		_insert_parts(_first_barrier())
	_run_t0 = Time.get_ticks_msec()
	_hold_until = 0
	_poll_left = 0.0
	running = true
	return ""

func _add(job: Dictionary) -> void:
	job["status"] = "wait"
	if not job.has("phase"):
		job["phase"] = 0
	_jobs.append(job)

func cancel() -> void:
	if not running:
		return
	_cancel = true
	for a in _active:
		if OS.is_process_running(a["pid"]):
			OS.kill(a["pid"])
		_pump(a)
		_close(a)
	_active = []
	line.emit("Abgebrochen - fertige Schritte bleiben, der nächste Lauf macht weiter.")
	_finish(false, "abgebrochen")


# ====================================================
# ABLAUF
# ====================================================
func _process(delta: float) -> void:
	if not running:
		return
	_poll_left -= delta
	if _poll_left > 0.0:
		return
	_poll_left = POLL
	for a in _active.duplicate():
		_poll(a)
	if _cancel or not running:
		return
	_guard()
	_schedule()
	if _active.is_empty() and _open_jobs() == 0:
		_finish_run()
		return
	_report()

# Ausgaben lesen, Speicher messen, Ende erkennen
func _poll(a: Dictionary) -> void:
	_pump(a)
	a["rss"] = _rss(a["pid"])
	a["peak"] = max(int(a["peak"]), int(a["rss"]))
	if not OS.is_process_running(a["pid"]):
		_pump(a)
		var code = OS.get_process_exit_code(a["pid"])
		_job_done(a, code == 0, _result_line(a, code))

# Zu wenig freier Speicher: den zuletzt gestarteten Prozess beenden (läuft später allein), war er allein: Fehler
func _guard() -> void:
	if _active.is_empty():
		return
	var sum = 0
	for a in _active:
		sum += int(a["rss"])
	_peak_sum = max(_peak_sum, sum)
	var avail = available_memory()
	if avail >= _floor:
		return
	var a: Dictionary = _active.back()
	OS.kill(a["pid"])
	_pump(a)
	_close(a)
	_active.erase(a)
	_hold_until = Time.get_ticks_msec() + KILL_PAUSE_MS
	var job: Dictionary = a["job"]
	if _active.is_empty():
		_job_finished(job, false, "zu wenig freier Speicher (%.1f GB frei, Untergrenze %.1f GB)" % [avail / GB, _floor / GB],
			Time.get_ticks_msec() - int(a["t0"]), int(a["peak"]))
		return
	job["status"] = "wait"
	job["alone"] = true
	line.emit("PAUSE  %s: nur noch %.1f GB frei (Untergrenze %.1f GB) - beendet, läuft später allein" % [job["label"], avail / GB, _floor / GB])

# Neue Prozesse starten, solange Kerne und Speicher reichen
func _schedule() -> void:
	if Time.get_ticks_msec() < _hold_until:
		return
	_waiting_ram = false
	while _active.size() < _parallel:
		var job = _pick()
		if job == null:
			return
		_start(job)
		if not running:
			return

# Nächster startbarer Schritt: aus der ersten Phase mit offenen Schritten der längste, der in den Speicher passt (eine Phase
# beginnt erst, wenn alle früheren fertig sind)
func _pick():
	var phase = _open_phase()
	var best = null
	var best_ms = -1.0
	for j in _jobs:
		if j["status"] != "wait" or int(j["phase"]) != phase:
			continue
		if j["kind"] in ["export", "paket", "patcher"] and not _failed.is_empty():
			if j["kind"] == "export":
				line.emit("Godot-Export und Daten-Paket übersprungen: erst die fehlgeschlagenen Schritte beheben (%s)." % ", ".join(_failed))
			_job_finished(j, false, "übersprungen", 0, 0, true)
			continue
		if j.get("alone", false) and not _active.is_empty():
			continue
		if not _fits(j):
			if _active.is_empty():
				_waiting_ram = true
			continue
		var ms = 1e12 if j["kind"] == "figuren" else float(_estimate_ms(j))
		if ms > best_ms:
			best = j
			best_ms = ms
	return best

# Passt der Schritt in den freien Speicher? Allein: sobald etwas mehr als die Untergrenze frei ist
func _fits(job: Dictionary) -> bool:
	var est = _estimate_bytes(job)
	if _active.is_empty():
		return lone_fits(est, _floor)
	var pending = 0
	for a in _active:
		pending += max(0, int(a["est"]) - int(a["rss"]))
	return available_memory() - pending - est >= _reserve

func _start(job: Dictionary) -> void:
	var args: Array
	if job["kind"] == "export":
		var err = ensure_preset()
		if err != "":
			_job_finished(job, false, err, 0, 0)
			return
		DirAccess.make_dir_recursive_absolute(BUILD_DIR)
		args = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--export-release", PRESET,
			ProjectSettings.globalize_path(BUILD_DIR.path_join(BINARY))]
	else:
		args = ["--headless", "--path", ProjectSettings.globalize_path("res://"), "-s", JOB, "--"] + job["args"]
	if job["kind"] == "paket":
		DirAccess.make_dir_recursive_absolute(BUILD_DIR)
	var info = start_process(args)
	if info.is_empty():
		_job_finished(job, false, "Prozess ließ sich nicht starten", 0, 0)
		return
	_forget(job)
	job["status"] = "run"
	_active.append({"job": job, "pid": int(info["pid"]), "stdio": info["stdio"], "stderr": info["stderr"],
		"log": FileAccess.open(LOG_DIR.path_join("%s.log" % job["name"]), FileAccess.WRITE), "out": "", "peak": 0, "rss": 0,
		"t0": Time.get_ticks_msec(), "est": _estimate_bytes(job)})
	_most_active = max(_most_active, _active.size())

# Godot-Prozess mit diesen Argumenten starten (Linux: niedrigere Priorität, der Editor bleibt bedienbar) -> execute_with_pipe
static func start_process(args: Array) -> Dictionary:
	var exe = OS.get_executable_path()
	var full = PackedStringArray(args)
	if OS.get_name() == "Linux" and FileAccess.file_exists(NICE):
		full = PackedStringArray(["-n", "10", exe]) + full
		exe = NICE # nice ersetzt sich durch Godot, die Prozess-ID bleibt
	return OS.execute_with_pipe(exe, full, false)

# Eine halb geschriebene Map / ein halber Teil darf nicht als aktuell gelten
func _forget(job: Dictionary) -> void:
	var changed = false
	match job["kind"]:
		"map":
			if _state.get("maps", {}).has(job["name"]):
				_state["maps"].erase(job["name"])
				changed = true
		"figuren", "tabellen", "klaenge", "oberflaeche", "gfx_pakete":
			if _state.has(job["name"]):
				_state.erase(job["name"])
				changed = true
		"ausruestung", "effekte":
			if _state.get("parts", {}).has(job["name"]):
				_state["parts"].erase(job["name"])
				changed = true
	if changed:
		_save_state()

func _job_done(a: Dictionary, ok: bool, text: String) -> void:
	_close(a)
	_active.erase(a)
	_job_finished(a["job"], ok, text, Time.get_ticks_msec() - int(a["t0"]), int(a["peak"]))

func _job_finished(job: Dictionary, ok: bool, text: String, ms: int, peak: int, quiet: bool = false) -> void:
	job["status"] = "ok" if ok else "fail"
	if not quiet:
		var mem = " (%.1f GB Speicher)" % (peak / GB) if peak > 0 else ""
		line.emit("%s %s: %s, %s%s" % ["OK    " if ok else "FEHLER", job["label"], text, _fmt_time(ms / 1000.0), mem])
	if peak > 0 or ms > 0:
		_remember(job, ms, peak)
	if ok:
		match job["kind"]:
			"map":
				var maps: Dictionary = _state.get("maps", {})
				maps[job["name"]] = {"stamp": _stamp, "ms": ms, "peak_mb": int(peak / MB), "time": Time.get_datetime_string_from_system(),
					"root": str(options["root"])}
				_state["maps"] = maps
			"tabellen", "klaenge", "figuren":
				_state[job["name"]] = _stamp
			"oberflaeche", "gfx_pakete":
				_state[job["name"]] = job["stamp"]
			"ausruestung", "effekte":
				var parts: Dictionary = _state.get("parts", {})
				parts[job["name"]] = job["stamp"]
				_state["parts"] = parts
			"export":
				_state["export"] = {"stamp": _stamp, "time": Time.get_datetime_string_from_system(), "ms": ms, "peak_mb": int(peak / MB)}
		_save_state()
		if job["kind"] == "figuren":
			_insert_parts(_jobs.find(job) + 1)
	else:
		_failed.append(job["label"])
	_done_weight += float(job["weight"])

# Messung für die nächste Schätzung (Maps und Export: in ihrem eigenen Eintrag)
func _remember(job: Dictionary, ms: int, peak: int) -> void:
	if job["kind"] in ["map", "export"]:
		return
	var peaks: Dictionary = _state.get("peaks", {})
	var times: Dictionary = _state.get("durations", {})
	if peak > 0:
		peaks[job["name"]] = int(peak / MB)
	if ms > 0:
		times[job["name"]] = ms
	_state["peaks"] = peaks
	_state["durations"] = times
	_save_state()

func _finish_run() -> void:
	var ok = _failed.is_empty()
	var secs = (Time.get_ticks_msec() - _run_t0) / 1000.0
	var summary = ("fertig in %s" % _fmt_time(secs)) if ok else ("%d Schritte fehlgeschlagen: %s" % [_failed.size(), ", ".join(_failed)])
	if ok and bool(options["export"]):
		summary += " - " + ProjectSettings.globalize_path(BUILD_DIR.path_join(BINARY)) + " (dazu %s und %s; Patcher %s)" % [
			BINARY.get_basename() + ".pck", DATA_PACK, Patcher.BINARY]
	if _most_active > 1:
		line.emit("Gleichzeitig höchstens %d Prozesse, zusammen höchstens %.1f GB." % [_most_active, _peak_sum / GB])
	_finish(ok, summary)

func _finish(ok: bool, summary: String) -> void:
	running = false
	_active = []
	progress.emit(1.0 if ok else _fraction(), summary)
	finished.emit(ok, summary)


# ====================================================
# PROZESS
# ====================================================
func _pump(a: Dictionary) -> void:
	for key in ["stdio", "stderr"]:
		var pipe = a[key]
		if pipe == null:
			continue
		while true:
			var b: PackedByteArray = pipe.get_buffer(65536)
			if b.is_empty():
				break
			var t = b.get_string_from_utf8()
			a["out"] = (str(a["out"]) + t).right(20000)
			if a["log"] != null:
				a["log"].store_string(t)

func _close(a: Dictionary) -> void:
	if a["log"] != null:
		a["log"].flush()
		a["log"] = null
	a["stdio"] = null
	a["stderr"] = null

# Ergebniszeile des Prozesses: "EXPORT-JOB OK ..." bzw. die Fehlerzeile; beim Godot-Export die Datei
func _result_line(a: Dictionary, code: int) -> String:
	var job: Dictionary = a["job"]
	if job["kind"] == "export":
		var bin = BUILD_DIR.path_join(BINARY)
		var pck = bin.get_basename() + ".pck"
		if code == 0 and FileAccess.file_exists(bin) and FileAccess.file_exists(pck):
			return "%s und %s (%s)" % [BINARY, pck.get_file(), _fmt_size(_file_size(pck))]
		return "Godot-Export fehlgeschlagen (Rückgabe %d, siehe %s)" % [code, LOG_DIR.path_join("export.log")]
	for l in str(a["out"]).split("\n"):
		if l.begins_with("EXPORT-JOB OK "):
			return l.trim_prefix("EXPORT-JOB OK ")
		if l.begins_with("EXPORT-JOB FEHLER "):
			return l.trim_prefix("EXPORT-JOB FEHLER ")
	return "Prozess endete mit %d ohne Ergebnis (siehe %s)" % [code, LOG_DIR.path_join("%s.log" % job["name"])]

func _report() -> void:
	var done = _jobs.filter(func(j): return j["status"] == "ok" or j["status"] == "fail").size()
	var text: String
	if _active.is_empty():
		text = ("warte auf freien Speicher (%.1f GB frei, Untergrenze %.1f GB)" % [available_memory() / GB, _floor / GB]) if _waiting_ram \
			else "warte"
	else:
		var names = []
		var mem = 0
		for a in _active:
			names.append(a["job"]["label"])
			mem += int(a["rss"])
		var shown = ", ".join(names.slice(0, 4)) + (" + %d" % (names.size() - 4) if names.size() > 4 else "")
		if _active.size() == 1:
			text = "%s: %s, %.1f GB" % [shown, _fmt_time((Time.get_ticks_msec() - int(_active[0]["t0"])) / 1000.0), mem / GB]
		else:
			text = "%d Prozesse (%s), zusammen %.1f GB" % [_active.size(), shown, mem / GB]
	text += " - %d / %d fertig" % [done, _jobs.size()]
	var rest = _rest_seconds()
	if rest > 0.0:
		text += ", noch etwa " + _fmt_time(rest)
	progress.emit(_fraction(), text)

func _fraction() -> float:
	if _total_weight <= 0.0:
		return 0.0
	var w = _done_weight
	for a in _active:
		var part = clamp((Time.get_ticks_msec() - int(a["t0"])) / max(1.0, float(_estimate_ms(a["job"]))), 0.0, 0.95)
		w += part * float(a["job"]["weight"])
	return clamp(w / _total_weight, 0.0, 1.0)

# Restzeit: je Phase die noch offene Dauer, verteilt auf die gleichzeitigen Prozesse (höchstens so lang wie der längste Schritt)
func _rest_seconds() -> float:
	var sums = {}
	var longest = {}
	var counts = {}
	for j in _jobs:
		var left = -1.0
		if j["status"] == "wait":
			left = float(_estimate_ms(j))
		elif j["status"] == "run":
			for a in _active:
				if a["job"] == j:
					left = max(0.0, float(_estimate_ms(j)) - (Time.get_ticks_msec() - int(a["t0"])))
		if left < 0.0:
			continue
		var ph = int(j["phase"])
		sums[ph] = float(sums.get(ph, 0.0)) + left
		longest[ph] = max(float(longest.get(ph, 0.0)), left)
		counts[ph] = int(counts.get(ph, 0)) + 1
	var total = 0.0
	for ph in sums:
		total += max(float(longest[ph]), float(sums[ph]) / max(1, min(_parallel, int(counts[ph]))))
	return total / 1000.0

func _open_jobs() -> int:
	return _jobs.filter(func(j): return j["status"] == "wait" or j["status"] == "run").size()

# Erste Phase mit offenen Schritten (99 = keine)
func _open_phase() -> int:
	var ph = 99
	for j in _jobs:
		if j["status"] == "wait" or j["status"] == "run":
			ph = mini(ph, int(j["phase"]))
	return ph

# Stelle vor dem ersten Schritt einer späteren Phase (dort kommen die Teile hin)
func _first_barrier() -> int:
	for i in _jobs.size():
		if int(_jobs[i]["phase"]) > 0:
			return i
	return _jobs.size()


# ====================================================
# RECHNER: KERNE UND SPEICHER (P4-C)
# ====================================================
# Kerne und Threads: Linux /proc/cpuinfo (Paare physical id / core id), sonst Godots Prozessorzahl (Threads, Kerne = Hälfte)
static func cpu_info() -> Dictionary:
	var threads = max(1, OS.get_processor_count())
	var cores = 0
	var f = FileAccess.open("/proc/cpuinfo", FileAccess.READ)
	if f != null:
		var seen = {}
		var phys = "0"
		while not f.eof_reached():
			var l = f.get_line()
			if l.begins_with("physical id"):
				phys = l.get_slice(":", 1).strip_edges()
			elif l.begins_with("core id"):
				seen[phys + "/" + l.get_slice(":", 1).strip_edges()] = true
		cores = seen.size()
	if cores <= 0:
		cores = max(1, int(threads * 0.5))
	return {"cores": min(cores, threads), "threads": threads}

# Gleichzeitige Prozesse automatisch: ein Kern bleibt für Editor und System
static func auto_processes(cpu: Dictionary = {}) -> int:
	if cpu.is_empty():
		cpu = cpu_info()
	return clampi(int(cpu["cores"]) - 1, 1, int(cpu["threads"]))

# Puffer für andere Programme automatisch: 12 % des Arbeitsspeichers, mindestens 3 GB, höchstens 8 GB
static func auto_reserve() -> int:
	var total = total_memory()
	if total <= 0:
		return int(3 * GB)
	return clampi(int(total * 0.12), int(3 * GB), int(8 * GB))

# Untergrenze des freien Speichers: darunter endet ein Prozess (halber Puffer, 1 - 3 GB)
static func memory_floor(reserve: int) -> int:
	return clampi(int(reserve * 0.5), int(GB), int(3 * GB))

# Ein Prozess allein startet, wenn danach noch die Untergrenze frei bliebe - oder spätestens bei Untergrenze + 0,5 GB
static func lone_fits(est: int, floor_bytes: int) -> bool:
	var avail = available_memory()
	return avail - est >= floor_bytes or avail >= floor_bytes + 512 * MB

# Puffer aus den Einstellungen der Leiste EXPORT (Projekt-Metadaten export / puffer_gb, < 0 = automatisch)
static func reserve_setting(gb: float) -> int:
	return int(gb * GB) if gb >= 0.0 else auto_reserve()

# Speicher-Schätzung einer Map-Umwandlung (Bytes): Spitze des letzten Laufs * 1,25 + 256 MB, sonst DEFAULT_PEAK_MB
static func estimate_map_bytes(map_name: String) -> int:
	var mb = int(_read_state().get("maps", {}).get(map_name, {}).get("peak_mb", 0))
	return _bytes_from_peak(mb, int(DEFAULT_PEAK_MB["map"]))

static func _bytes_from_peak(peak_mb: int, default_mb: int) -> int:
	if peak_mb <= 0:
		return default_mb * MB
	return int(peak_mb * PEAK_MARGIN + PEAK_EXTRA_MB) * MB

func _estimate_bytes(job: Dictionary) -> int:
	var mb = 0
	if job["kind"] == "map":
		mb = int(_state.get("maps", {}).get(job["name"], {}).get("peak_mb", 0))
	elif job["kind"] == "export":
		mb = int(_state.get("export", {}).get("peak_mb", 0))
	else:
		mb = int(_state.get("peaks", {}).get(job["name"], 0))
	return _bytes_from_peak(mb, int(DEFAULT_PEAK_MB.get(job["kind"], 2048)))

func _estimate_ms(job: Dictionary) -> int:
	var ms = 0
	if job["kind"] == "map":
		ms = int(_state.get("maps", {}).get(job["name"], {}).get("ms", 0))
	elif job["kind"] == "export":
		ms = int(_state.get("export", {}).get("ms", 0))
	else:
		ms = int(_state.get("durations", {}).get(job["name"], 0))
	return ms if ms > 0 else int(DEFAULT_MS.get(job["kind"], 60000))

# Gesamter Arbeitsspeicher in Bytes (Linux MemTotal, sonst Godot)
static func total_memory() -> int:
	var v = _meminfo("MemTotal:")
	return v if v > 0 else int(OS.get_memory_info().get("physical", 0))

# Verfügbarer Speicher in Bytes: Linux MemAvailable (samt freigebbarem Datei-Zwischenspeicher); Godots
# get_memory_info()["available"] zählt nur freien Speicher und Auslagerung (z.B. 7 GB statt 25 GB)
static func available_memory() -> int:
	var v = _meminfo("MemAvailable:")
	return v if v > 0 else int(OS.get_memory_info().get("available", 0))

static func _meminfo(key: String) -> int:
	var f = FileAccess.open("/proc/meminfo", FileAccess.READ)
	if f == null:
		return 0
	while not f.eof_reached():
		var l = f.get_line()
		if l.begins_with(key):
			return int(l.trim_prefix(key).strip_edges().split(" ")[0]) * 1024
	return 0

# Belegter Speicher eines Prozesses (Linux /proc), 0 wenn unbekannt
static func _rss(pid: int) -> int:
	var f = FileAccess.open("/proc/%d/status" % pid, FileAccess.READ)
	if f == null:
		return 0
	while not f.eof_reached():
		var l = f.get_line()
		if l.begins_with("VmRSS:"):
			return int(l.trim_prefix("VmRSS:").strip_edges().split(" ")[0]) * 1024
	return 0


# Teile von Ausrüstung und Effekten an Stelle at einplanen (Listen aus dem Schritt Figuren); aktuelle überspringen
func _insert_parts(at: int) -> void:
	var added = []
	var skipped = 0
	for spec in [[Assets.LIST_EQUIP, "ausruestung", PART_EQUIP, "Ausrüstung"], [Assets.LIST_GFX, "effekte", PART_GFX, "Effekte"]]:
		var n = Assets.read_list(spec[0]).size()
		if n == 0:
			continue
		var parts = int(ceil(float(n) / float(spec[2])))
		var list_md5 = FileAccess.get_md5(spec[0])
		for k in parts:
			var name = "%s_%d" % [spec[1], k + 1]
			var stamp = "%s_%s_%d" % [_stamp, list_md5, parts]
			if not bool(options["force"]) and str(_state.get("parts", {}).get(name, "")) == stamp:
				skipped += 1
				continue
			added.append({"kind": spec[1], "name": name, "weight": WEIGHT_PART, "stamp": stamp, "status": "wait", "phase": 0,
				"label": "%s %d / %d" % [spec[3], k + 1, parts],
				"args": ["--job=" + spec[1], "--part=%d" % k, "--parts=%d" % parts, "--root=" + str(options["root"]),
				"--written=" + ProjectSettings.globalize_path(LOG_DIR.path_join("%s_dateien.txt" % name))]})
	for i in added.size():
		_jobs.insert(at + i, added[i])
		_total_weight += float(added[i]["weight"])
	line.emit("Ausrüstung / Effekte: %d Teile einzeln umwandeln, %d schon aktuell" % [added.size(), skipped])


# ====================================================
# MAPS / STEMPEL
# ====================================================
# Maps der Spieldaten: [{name, src}] (src relativ zum Spieldaten-Ordner wie in der Leiste ECM-GFX-MAP)
static func list_maps(root: String) -> Array:
	var files = load(PLUGIN + "Data/angelica_files.gd").new(root)
	var out = []
	var dirs: Array = files.list_dir(root.path_join("maps"))["dirs"]
	dirs.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	for d in dirs:
		var src = "maps/%s/%s.trn2" % [d, d]
		if files.file_exists(root.path_join(src)):
			out.append({"name": d, "src": root.path_join(src)})
	return out

# Ist die Map mit dem jetzigen Code umgewandelt (Stempel) und liegt ihre Szene noch da?
func map_current(map_name: String) -> bool:
	var e = _state.get("maps", {}).get(map_name, {})
	if str(e.get("stamp", "")) != _stamp or str(e.get("root", "")) != str(options["root"]):
		return false
	return ResourceLoader.exists("%s/maps/%s/%s.scn" % [IMPORT_ROOT, map_name, map_name]) # binär seit P4-C

# Stand des Umwandlungs-Codes: MD5 über die Skripte / Shader in STAMP_DIRS und STAMP_FILES
static func code_stamp() -> String:
	var files: Array = []
	for d in STAMP_DIRS:
		_collect_code(PLUGIN + d, files)
	for f in STAMP_FILES:
		files.append(PLUGIN + f)
	files.sort()
	var ctx = HashingContext.new()
	ctx.start(HashingContext.HASH_MD5)
	for f in files:
		if FileAccess.file_exists(f):
			ctx.update((f + FileAccess.get_md5(f)).to_utf8_buffer())
	return ctx.finish().hex_encode()

static func _collect_code(dir: String, out: Array) -> void:
	var d = DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if not f.get_extension() in ["gd", "gdshader", "gdshaderinc"]:
			continue
		if STAMP_SKIP.any(func(s): return f.ends_with(s)):
			continue
		out.append(dir.path_join(f))
	for sub in d.get_directories():
		_collect_code(dir.path_join(sub), out)

func _load_state() -> Dictionary:
	return _read_state()

func _save_state() -> void:
	_write_state(_state)

# Map einzeln umgewandelt (Leiste ECM-GFX-MAP im eigenen Prozess, Performance-Fahrplan P4): als aktuell eintragen bzw. vor dem
# Start austragen (eine halb geschriebene Map darf nicht als aktuell gelten) - der nächste Export überspringt sie dann
static func record_map(map_name: String, ms: int, peak_bytes: int, root: String) -> void:
	var state = _read_state()
	var maps: Dictionary = state.get("maps", {})
	maps[map_name] = {"stamp": code_stamp(), "ms": ms, "peak_mb": int(peak_bytes / MB), "time": Time.get_datetime_string_from_system(),
		"root": root}
	state["maps"] = maps
	_write_state(state)

static func forget_map(map_name: String) -> void:
	var state = _read_state()
	if state.get("maps", {}).has(map_name):
		state["maps"].erase(map_name)
		_write_state(state)

static func _read_state() -> Dictionary:
	if not FileAccess.file_exists(STATE_FILE):
		return {}
	var v = JSON.parse_string(FileAccess.get_file_as_string(STATE_FILE))
	return v if v is Dictionary else {}

static func _write_state(state: Dictionary) -> void:
	_write_gdignore()
	var f = FileAccess.open(STATE_FILE, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(state, " ", true))

# res://Export soll der Editor nicht erfassen (das Programm und die .pck sind keine Projekt-Dateien)
static func _write_gdignore() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	var p = OUT_DIR.path_join(".gdignore")
	if not FileAccess.file_exists(p):
		FileAccess.open(p, FileAccess.WRITE)


# ====================================================
# EXPORT-VORGABE
# ====================================================
# Legt die Vorgabe PRESET in export_presets.cfg an, wenn sie fehlt; in einer vorhandenen ergänzt es nur fehlende Muster
# von INCLUDE / EXCLUDE (sonst bleibt sie, wie der Spieler sie eingestellt hat) -> Fehler oder ""
static func ensure_preset() -> String:
	var cfg = ConfigFile.new()
	if FileAccess.file_exists(PRESETS_FILE) and cfg.load(PRESETS_FILE) != OK:
		return PRESETS_FILE + " ist nicht lesbar"
	var n = 0
	while cfg.has_section("preset.%d" % n):
		var sec = "preset.%d" % n
		if str(cfg.get_value(sec, "name", "")) == PRESET:
			var changed = false
			for pair in [["include_filter", INCLUDE], ["exclude_filter", EXCLUDE]]:
				var merged = _merge_patterns(str(cfg.get_value(sec, pair[0], "")), pair[1])
				if merged != str(cfg.get_value(sec, pair[0], "")):
					cfg.set_value(sec, pair[0], merged)
					changed = true
			if changed and cfg.save(PRESETS_FILE) != OK:
				return PRESETS_FILE + " ist nicht schreibbar"
			return ""
		n += 1
	var s = "preset.%d" % n
	var values = {
		"name": PRESET, "platform": "Linux", "runnable": false, "advanced_options": false, "dedicated_server": false,
		"custom_features": "fw_game", "export_filter": "all_resources", "include_filter": INCLUDE, "exclude_filter": EXCLUDE,
		"export_path": BUILD_DIR.trim_prefix("res://").path_join(BINARY), "patches": PackedStringArray(),
		"encryption_include_filters": "", "encryption_exclude_filters": "", "seed": 0, "encrypt_pck": false,
		"encrypt_directory": false, "script_export_mode": 2,
	}
	for k in values:
		cfg.set_value(s, k, values[k])
	var opts = {
		"custom_template/debug": "", "custom_template/release": "", "debug/export_console_wrapper": 1,
		"binary_format/embed_pck": false, "texture_format/s3tc_bptc": true, "texture_format/etc2_astc": false,
		"binary_format/architecture": "x86_64",
	}
	for k in opts:
		cfg.set_value(s + ".options", k, opts[k])
	if cfg.save(PRESETS_FILE) != OK:
		return PRESETS_FILE + " ist nicht schreibbar"
	return ""


# "a, b" + "b, c" -> "a, b, c"
static func _merge_patterns(have: String, need: String) -> String:
	var out: Array = []
	for p in (have + "," + need).split(",", false):
		p = p.strip_edges()
		if p != "" and not p in out:
			out.append(p)
	return ", ".join(out)


# ====================================================
# HILFEN
# ====================================================
static func _file_size(path: String) -> int:
	var f = FileAccess.open(path, FileAccess.READ)
	return f.get_length() if f != null else 0

static func _fmt_size(n: int) -> String:
	if n >= 1073741824:
		return "%.2f GB" % (n / 1073741824.0)
	return "%.0f MB" % (n / 1048576.0)

static func _fmt_time(secs: float) -> String:
	var s = int(secs)
	if s >= 3600:
		return "%d h %02d min" % [s / 3600, (s / 60) % 60]
	if s >= 60:
		return "%d min %02d s" % [s / 60, s % 60]
	return "%d s" % s
