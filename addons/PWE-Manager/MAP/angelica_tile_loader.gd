@tool
extends Node

# ====================================================
# Lade-Threads der Kacheln (Performance-Fahrplan P5-D), ein Knoten an der Wurzel des Spiels für die ganze Sitzung
# (angelica_tiles.gd holt ihn mit of()). THREADS eigene Threads laden Szenen (ResourceLoader.load) aus einer Warteschlange.
# Warum nicht je Welt ein Thread: glibc gibt jedem neuen Thread einen eigenen Speicherbereich, der nach dem Freigeben belegt
# bleibt (Vulkan, drei Maps im Kreis: +2 GB je Runde). Warum nicht der WorkerThreadPool: dort geladene Kacheln hielten über
# den Weltwechsel ~2.900 Ressourcen fest (Wiederbesuch s9: 7.245 statt 4.389).
# Zur Szene lädt der Thread gleich die Texturen, Modelle und Klänge der GFX, deren Platzhalter darin stehen (Runtime/
# fw_gfx_files.gd): sonst lüde sie der Hauptthread, wenn die GFX erscheint. Der Job hält sie bis cancel().
# Ein Auftrag (Job) gehört dem Anfragenden; wird er verworfen (cancel), lädt der Thread ihn nicht mehr bzw. vergisst das
# Ergebnis. Beim Beenden des Spiels warten die Threads ihren laufenden Auftrag ab.
# LADEN UND FREIGEBEN NIE ZUGLEICH (Hänger beim Weltwechsel, angelica_material_guard.gd): ein Lade-Thread legt Materialien an;
# gibt der Hauptthread im selben Augenblick Materialien frei, kann Godots Änderungsliste kaputtgehen. Darum gibt der
# Hauptthread Kacheln und geladene Szenen nur zwischen begin_free() und end_free() frei: begin_free ist erst wahr, wenn kein
# Auftrag läuft, und bis end_free fängt keiner an. Geladene Szenen gibt niemand selbst frei, sie kommen in trash().
# Weltwechsel: ERST await idle(), dann die alte Welt freigeben. Blockierend warten geht nicht: Shader mit #include und
# Animations-Bibliotheken (*_actions.res) melden beim Laden Verbindungen an, dafür wartet der Lade-Thread auf das nächste Bild
# des Hauptthreads. Die Shader-Dateien des Plugins hält der Lader darum fest (_shaders): so wartet kaum noch ein Auftrag
# darauf (die ersten vier Kacheln von s10 zusammen 2,4 -> 1,9 s).
# OPENGL (S6, Performance-Fahrplan 4): jeder Aufruf eines Lade-Threads an den Renderer kommt in dessen Warteschlange, der
# Hauptthread arbeitet sie ab. Dabei verklemmt sich Godot 4.7: der Lade-Thread hält beim Eintragen einer Textur in Godots
# Verzeichnis der Ressourcen dessen Sperre und will in die Warteschlange (Pfad der Textur), der Hauptthread hält die Sperre der
# Warteschlange und will ins Verzeichnis (er gibt das Bild frei, das mit dem Auftrag kam). Darum lädt der Thread dort jede
# Datei für sich am Verzeichnis vorbei und trägt sie danach selbst ein (load_apart). Mit Vulkan legt der Lade-Thread Texturen
# selbst an, da gibt es das nicht.
# ====================================================

const NODE_NAME = "Kachel_Lader"
const GROUP = "Kachel_Welt" # Knoten angelica_tiles.gd, die gerade eine Welt zeigen
const THREADS = 2
const Guard = preload("angelica_material_guard.gd")
const GfxFiles = preload("../Runtime/fw_gfx_files.gd")
const SHADER_DIRS = ["res://addons/PWE-Manager/ECM", "res://addons/PWE-Manager/MAP"]
const APART = ["res", "scn", "tres", "tscn", "dds", "gdshader"] # Endungen, die load_apart selbst einträgt
const TRASH_BUDGET_US = 2000 # so lange gibt trash() je Bild frei
const PATIENCE_MS = 3000 # so lange wartet trash() auf eine Pause der Threads, dann fangen sie keinen neuen Auftrag an
const IDLE_LIMIT_MS = 5000 # idle() wartet höchstens so lange auf laufende Aufträge
const PAUSE_LIMIT_MS = 500 # pause() ohne idle() davor (Verbindung weg ...): so lange höchstens
const EXIT_LIMIT_MS = 1000 # Ende des Spiels: so lange auf laufende Aufträge

static var _left: Array = [] # beim Beenden noch wartende Threads

var _threads: Array = []
var _st = State.new() # Warteschlange und Schranke, gemeinsam mit den Lade-Threads
var _shaders: Array = [] # Shader-Dateien des Plugins, für die ganze Sitzung im Speicher
var _forced = false # begin_free(true) wartet noch: bis dahin fängt kein Auftrag an
var _leaving = 0 # ms: seit idle() steht das Laden still, bis die alte Welt frei ist (0 = nein)
var _resume = false # nach pause(): im nächsten Bild geht es weiter
var longest_wait_ms = 0 # Messung: längstes Warten in idle()
var longest_trash_us = 0 # Messung: längstes Freigeben abgelegter Szenen in einem Bild
var longest_sync_us = 0 # Messung: längstes force_sync in end_free()
var forced_pauses = 0 # Messung: so oft lief beim Freigeben einer Welt doch noch ein Auftrag


# Der Lader der Sitzung (beim ersten Aufruf an der Wurzel angelegt)
static func of(tree: SceneTree): # -> Knoten Kachel_Lader
	var n = tree.root.get_node_or_null(NODE_NAME)
	if n == null:
		n = load("res://addons/PWE-Manager/MAP/angelica_tile_loader.gd").new()
		n.name = NODE_NAME
		tree.root.add_child(n)
		Guard.of(tree)
	return n

func _enter_tree() -> void:
	if _shaders.is_empty():
		for dir in SHADER_DIRS:
			for f in ResourceLoader.list_directory(dir):
				if f.get_extension() == "gdshader":
					_shaders.append(load(dir + "/" + f))
	if _threads.is_empty():
		for i in THREADS:
			add_thread()

func add_thread() -> void:
	var t = Thread.new()
	t.start(_run.bind(_st))
	_threads.append(t)

func _exit_tree() -> void:
	_st.lock.lock()
	_st.quit = true
	_st.queue.clear()
	_st.lock.unlock()
	for t in _threads:
		_st.sem.post()
	# ein Auftrag kann auf ein Bild warten, das nicht mehr kommt (siehe oben): dann nicht ewig warten, sonst beendete sich das
	# Spiel nie. Den Thread beendet das Betriebssystem mit dem Prozess
	var t0 = Time.get_ticks_msec()
	while _threads.any(func(t): return t.is_alive()) and Time.get_ticks_msec() - t0 < EXIT_LIMIT_MS:
		RenderingServer.force_sync()
		OS.delay_msec(1)
	for t in _threads:
		if t.is_alive():
			_left.append(t)
		else:
			t.wait_to_finish()
	_threads.clear()

func _process(_delta: float) -> void:
	if _resume or (_leaving > 0 and Time.get_ticks_msec() - _leaving > IDLE_LIMIT_MS):
		_resume = false
		_leaving = 0
		end_free()
	_st.lock.lock()
	var wait = -1 if _st.trash.is_empty() else Time.get_ticks_msec() - _st.trash_since
	_st.lock.unlock()
	if wait >= 0 and begin_free(wait > PATIENCE_MS):
		Guard.flush()
		# eine große Kachel kostet bis 18 ms: höchstens TRASH_BUDGET_US je Bild (mindestens eine Szene), alle zusammen gäben
		# einen Ruckler
		var t0 = Time.get_ticks_usec()
		var more = true
		while more and Time.get_ticks_usec() - t0 < TRASH_BUDGET_US:
			_st.lock.lock()
			var s = _st.trash.pop_back() # hinten: billig, auch wenn viele warten
			more = not _st.trash.is_empty()
			_st.lock.unlock()
			s = null
		longest_trash_us = maxi(longest_trash_us, Time.get_ticks_usec() - t0)
		end_free(more and wait > PATIENCE_MS) # Laden ohne Pause: es bleibt angehalten, bis alles frei ist

# Szene laden lassen -> Job (is_done, scene, ms; cancel)
func request(path: String, order: float) -> Job:
	var job = Job.new()
	job.path = path
	job.order = order
	job.loader = self
	_st.lock.lock()
	_st.queue.append(job)
	_st.queue.sort_custom(func(a, b): return a.order < b.order)
	_st.lock.unlock()
	_st.sem.post()
	return job

# Geladene Szene abgeben: sie wird frei, sobald kein Thread lädt (auch aus einem Lade-Thread)
func trash(scene: Resource) -> void:
	_st.throw_away(scene)

# Darf der Hauptthread jetzt Kacheln freigeben? Wahr: kein Auftrag läuft, und bis end_free beginnt keiner. force: läuft noch
# einer, fängt danach keiner mehr an (dann ist es ein Bild später wahr); sonst hat das Laden Vorrang
func begin_free(force: bool = false) -> bool:
	_st.lock.lock()
	var idle = _st.running.is_empty()
	_forced = _forced or force
	_st.hold = idle or _forced or _resume or _leaving > 0
	_st.lock.unlock()
	return idle

# Freigeben fertig. force_sync: mit Render-Thread hat er dann alles abgearbeitet, bevor wieder jemand Materialien anlegt - auch
# der Hauptthread selbst, wenn er im selben Bild noch eine Kachel einhängt; darum nach JEDEM Freigeben. keep: die Lade-Threads
# bleiben trotzdem angehalten (im nächsten Bild geht es weiter)
func end_free(keep: bool = false) -> void:
	var t0 = Time.get_ticks_usec()
	RenderingServer.force_sync()
	longest_sync_us = maxi(longest_sync_us, Time.get_ticks_usec() - t0)
	if keep or _resume or _leaving > 0:
		return # Weltwechsel: erst weiter, wenn die alte Welt frei ist
	_st.lock.lock()
	_forced = false
	_st.hold = false
	_st.lock.unlock()

# Vor dem Freigeben einer Welt (await): keinen Auftrag mehr beginnen und die laufenden abwarten. Läuft keiner, kehrt es sofort
# zurück. Danach steht das Laden still, bis die alte Welt frei ist (pause aus ihrem _exit_tree)
static func idle(tree: SceneTree) -> void:
	var n = tree.root.get_node_or_null(NODE_NAME)
	if n == null or tree.get_first_node_in_group(GROUP) == null:
		return # keine Welt mit Kacheln: niemand lädt, und niemand riefe pause()
	var t0 = Time.get_ticks_msec()
	n._leaving = t0
	while is_instance_valid(n) and not n.begin_free(true) and Time.get_ticks_msec() - t0 < IDLE_LIMIT_MS:
		n._leaving = Time.get_ticks_msec()
		await tree.process_frame
	if is_instance_valid(n):
		n.longest_wait_ms = maxi(n.longest_wait_ms, Time.get_ticks_msec() - t0)

# Aus dem _exit_tree der Welt: bis zum nächsten Bild lädt niemand, so lange gibt Godot sie frei
func pause() -> void:
	var t0 = Time.get_ticks_msec()
	_resume = true
	while not begin_free(true):
		RenderingServer.force_sync() # Aufrufe der Lade-Threads an den Renderer abarbeiten
		if Time.get_ticks_msec() - t0 > PAUSE_LIMIT_MS:
			forced_pauses += 1
			_st.lock.lock()
			push_warning("Kachel-Lader: Welt wird frei, es laden noch %s" % ", ".join(_st.running))
			_st.lock.unlock()
			break
		OS.delay_usec(200)
	Guard.flush()

# Ein Lade-Thread. static und nur mit dem gemeinsamen Zustand: beim Beenden kann er länger leben als der Knoten
static func _run(st: State) -> void:
	while true:
		st.sem.wait()
		st.lock.lock()
		while st.hold and not st.quit:
			st.lock.unlock()
			OS.delay_msec(1)
			st.lock.lock()
		if st.quit:
			st.lock.unlock()
			return
		var job: Job = st.queue.pop_front() if not st.queue.is_empty() else null
		if job != null and job.is_cancelled():
			job = null
		if job != null:
			st.running.append(job.path)
		st.lock.unlock()
		if job == null:
			continue
		var path = job.path
		var t0 = Time.get_ticks_msec()
		var s = (load_apart(path, st) if st.gl else ResourceLoader.load(path, "PackedScene", ResourceLoader.CACHE_MODE_REUSE)) as PackedScene
		var files = []
		for f in GfxFiles.of_scene(s) if s != null else PackedStringArray():
			if not job.is_cancelled():
				files.append(load_apart(f, st) if st.gl else ResourceLoader.load(f))
		if not job.finish(s, files, Time.get_ticks_msec() - t0):
			st.throw_away(s) # verworfen: nicht hier im Thread freigeben
			for f in files:
				st.throw_away(f)
		files.clear()
		s = null
		job = null
		st.lock.lock()
		st.running.erase(path)
		st.lock.unlock()


# Datei laden, ohne dass Godot sie unter der Sperre seines Verzeichnisses einträgt (OpenGL, siehe oben): erst alles, was sie
# braucht (sonst lüde Godot es auf dem alten Weg), dann sie selbst mit CACHE_MODE_IGNORE, dann eintragen
static func load_apart(path: String, st: State) -> Resource:
	if not path.get_extension() in APART:
		return ResourceLoader.load(path) # Skripte u.a.: fassen den Renderer nicht an
	while true: # lädt der andere Thread sie gerade, auf ihn warten
		var known = ResourceLoader.get_cached_ref(path) if ResourceLoader.has_cached(path) else null
		if known != null:
			return known
		st.lock.lock()
		var mine = not st.apart.has(path)
		if mine:
			st.apart[path] = true
		st.lock.unlock()
		if mine:
			break
		OS.delay_usec(200)
	var keep: Array = []
	for p in needs(path):
		keep.append(load_apart(p, st))
	var r = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	var other = ResourceLoader.get_cached_ref(path) if ResourceLoader.has_cached(path) else null
	if other != null:
		r = other # der Hauptthread war schneller
	elif r != null:
		r.set_path_cache("") # der Pfad steht schon daran, nur nicht im Verzeichnis: sonst täte take_over_path nichts
		r.take_over_path(path)
	st.lock.lock()
	st.apart.erase(path)
	st.lock.unlock()
	return r


# Dateien, die eine Datei direkt braucht. Godot nennt sie "Pfad::Typ" oder mit UID "uid::Typ::Pfad"; kennt es die UID, lädt es
# deren Pfad, auch wenn der daneben veraltet ist
static func needs(path: String) -> PackedStringArray:
	var out = PackedStringArray()
	for d in ResourceLoader.get_dependencies(path):
		var parts = d.split("::")
		if parts[0].begins_with("uid://"):
			var id = ResourceUID.text_to_id(parts[0])
			if id != ResourceUID.INVALID_ID and ResourceUID.has_id(id):
				out.append(ResourceUID.get_id_path(id))
				continue
		for part in parts:
			if part.begins_with("res://"):
				out.append(part)
				break
	return out


# Was sich Hauptthread und Lade-Threads teilen (alles nur unter lock)
class State extends RefCounted:
	var lock = Mutex.new()
	var sem = Semaphore.new()
	var queue: Array = [] # Jobs, nach order (Priorität: kleiner zuerst)
	var apart = {} # Dateien, die gerade ein Thread mit load_apart lädt
	var running: Array = [] # Pfade der Kacheln, die gerade geladen werden
	var trash: Array = [] # geladene Szenen, die niemand mehr braucht
	var trash_since = 0
	var gl = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var hold = false # kein Thread fängt einen Auftrag an (begin_free / pause)
	var quit = false

	func throw_away(scene: Resource) -> void:
		if scene == null:
			return
		lock.lock()
		if trash.is_empty():
			trash_since = Time.get_ticks_msec()
		trash.append(scene)
		lock.unlock()


class Job extends RefCounted:
	var path = ""
	var order = 0.0
	var scene: PackedScene = null
	var files: Array = [] # Texturen, Modelle, Klänge der GFX in der Szene
	var ms = 0
	var loader = null # Knoten Kachel_Lader
	var _done = false
	var _cancelled = false
	var _m = Mutex.new()

	# -> false: verworfen, die Szene bleibt beim Aufrufer
	func finish(s: PackedScene, p_files: Array, p_ms: int) -> bool:
		_m.lock()
		var keep = not _cancelled
		if keep:
			scene = s
			files = p_files.duplicate()
		ms = p_ms
		_done = true
		_m.unlock()
		return keep

	func is_done() -> bool:
		_m.lock()
		var d = _done
		_m.unlock()
		return d

	# Nicht mehr gebraucht (vor oder nach dem Laden)
	func cancel() -> void:
		_m.lock()
		_cancelled = true
		var old = files + [scene]
		scene = null
		files = []
		_m.unlock()
		for r in old:
			if r != null and is_instance_valid(loader):
				loader.trash(r)

	func is_cancelled() -> bool:
		_m.lock()
		var c = _cancelled
		_m.unlock()
		return c
