extends SceneTree

# ====================================================
# Dauertest Kachel-Lader und Weltwechsel (Hänger in Godot, PWE-Manager/MAP/angelica_material_guard.gd) mit echten Maps, ohne
# Server: ständig neue Welten (Map laden, Kacheln in den Lade-Threads, einhängen, GFX gegen native, weiterlaufen, mitten im
# Laden abbrechen), dazu EXTRA weitere Lade-Threads, die pausenlos Kacheln anderer Maps laden und verwerfen - alles über den
# echten Lader. Ohne den Schutz (Laden und Freigeben nie zugleich) hing Godot dabei meist in unter einer Minute.
#   godot --path <Projekt> --rendering-method forward_plus --rendering-driver vulkan -s res://game/tests/tile_stress.gd
#     -- [--s=60] [--maps=s9,s31] [--fremd=s10,s11] [--ohne] (ohne die Schranke: Gegenprobe, soll hängen)
# Mit OpenGL (gl_compatibility / opengl3) seit S6 genauso: dort gilt es den Stillstand auszuschließen, in dem Hauptthread und
# Lade-Thread aufeinander warten.
# Bei einem Hänger beendet ein Wächter den Prozess (Exit-Code nicht 0); Ausgabe begrenzen: | head -c 5000000
# ====================================================

const Tiles = preload("res://addons/PWE-Manager/MAP/angelica_tiles.gd")
const Guard = preload("res://addons/PWE-Manager/MAP/angelica_material_guard.gd")
const Loader = preload("res://addons/PWE-Manager/MAP/angelica_tile_loader.gd")
const Parser = preload("res://addons/PWE-Manager/GFX/gfx_parser.gd")
const AttackFx = preload("res://game/client/attack_fx.gd")
const EXTRA = 4 # zusätzliche Lade-Threads
const OPEN = 8 # so viele fremde Aufträge zugleich
const HANG_MS = 12000

# Gegenprobe --ohne: Laden und Freigeben dürfen zusammenfallen (Verhalten vor der Schranke)
class OpenLoader extends "res://addons/PWE-Manager/MAP/angelica_tile_loader.gd":
	func begin_free(_force: bool = false) -> bool:
		return true

	func end_free(_keep: bool = false) -> void:
		pass

	func pause() -> void:
		pass

	static func idle(_tree: SceneTree) -> void:
		pass

var _stop = false
var _beat = 0
var _loader = null
var _jobs: Array = []
var _others: Array = []
var _shared = {} # Dateien, die fremde Kacheln brauchen
var _shared_list: Array = []
var _mine: Array = []
var _here = 0 # davon im Hauptthread geladen
var _loaded = 0
var _cancelled = 0
var _trash_max = 0 # so viele Szenen warteten höchstens auf das Freigeben


func _initialize() -> void:
	_run.call_deferred()

func _process(_delta: float) -> bool:
	_beat = Time.get_ticks_msec()
	if _loader != null and not _others.is_empty():
		_trash_max = maxi(_trash_max, _loader._st.trash.size())
		for i in range(_jobs.size() - 1, -1, -1):
			if _jobs[i].is_done():
				_loaded += 1
				_jobs[i].cancel()
				_jobs.remove_at(i)
		while _jobs.size() < OPEN:
			_jobs.append(_loader.request(_others.pick_random(), 1.0))
		if randi() % 20 == 0: # verworfen, während er lädt
			_jobs.pop_at(randi() % _jobs.size()).cancel()
			_cancelled += 1
	return false

func _watch() -> void:
	while not _stop:
		OS.delay_msec(200)
		if Time.get_ticks_msec() - _beat > HANG_MS:
			print("FEHLER Hänger: seit %d ms kein Bild" % HANG_MS)
			OS.kill(OS.get_process_id())

static func _tile_files(map: String) -> Array:
	var dir = "res://ECM_Import/maps/%s/tiles" % map
	return Array(DirAccess.get_files_at(dir)).filter(func(f): return f.ends_with(".scn")).map(func(f): return dir + "/" + f)

func _run() -> void:
	var args = {"s": "60", "maps": "s9,s31", "fremd": "s10,s11"}
	for a in OS.get_cmdline_user_args():
		args[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1)
	if not Tiles.threads_ok():
		print("OK    ohne Fenster lädt niemand in Threads: hier nicht möglich")
		quit()
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var fx = AttackFx.new()
	root.add_child(fx)
	fx.setup("res://Stock-PWE-Client")
	var cam = Camera3D.new()
	cam.far = 600.0
	root.add_child(cam)
	_beat = Time.get_ticks_msec()
	var w = Thread.new()
	w.start(_watch)
	if args.has("ohne"):
		var open = OpenLoader.new()
		open.name = Loader.NODE_NAME
		root.add_child(open)
	var t0 = Time.get_ticks_msec()
	_loader = Loader.of(self)
	print("Lader mit %d Shader-Dateien in %d ms" % [_loader._shaders.size(), Time.get_ticks_msec() - t0])
	Guard.of(self)
	_check_apart(_tile_files(args["fremd"].split(",")[0])[0])
	for i in EXTRA:
		_loader.add_thread()
	for m in args["fremd"].split(",", false):
		_others.append_array(_tile_files(m))
	var maps = args["maps"].split(",", false)
	var end = Time.get_ticks_msec() + int(float(args["s"]) * 1000.0)
	var worlds = 0
	var broken_off = 0
	while Time.get_ticks_msec() < end:
		if not await _world(maps[randi() % maps.size()], fx, cam):
			broken_off += 1
		worlds += 1
	print("%s Kacheln: %d Weltwechsel (%d mitten im Laden), %d fremde Kacheln geladen und verworfen (%d beim Laden), %d Dateien im Hauptthread, kein Hänger; längstes Warten vor dem Weltwechsel %d ms, trotzdem noch am Laden %d-mal; höchstens %d Szenen im Abfall" % [
		"OK   " if _loader.forced_pauses == 0 else "FEHLER", worlds, broken_off, _loaded, _cancelled, _here, _loader.longest_wait_ms, _loader.forced_pauses, _trash_max])
	_stop = true
	w.wait_to_finish()
	quit()

# Der Ladeweg für OpenGL (load_apart, S6) trägt jede Datei in Godots Verzeichnis ein: sonst lüde die nächste Kachel alles noch
# einmal, und das auf dem Weg, der sich verklemmt
func _check_apart(file: String) -> void:
	var all = {}
	var open = [file]
	while not open.is_empty():
		for p in Loader.needs(open.pop_back()):
			if not all.has(p):
				all[p] = true
				open.append(p)
	var res = Loader.load_apart(file, _loader._st)
	var missing = (all.keys() + [file]).filter(func(p): return not ResourceLoader.has_cached(p))
	var again = Loader.load_apart(file, _loader._st)
	print("%s Einzeln laden: %s mit %d Dateien, nicht eingetragen %s, zweites Mal dieselbe %s" % [
		"OK   " if res is PackedScene and missing.is_empty() and again == res and all.size() > 5 and _loader._st.apart.is_empty() else "FEHLER",
		file.get_file(), all.size(), str(missing.slice(0, 3)), str(again == res)])
	_mine.append(res)

# Der Hauptthread lädt selbst etwas, das gerade auch ein Lade-Thread holen könnte (wie die Ausrüstung im Spiel): load() wartet
# dann auf ihn, ohne die Warteschlange des Renderers abzuarbeiten - darf unter OpenGL nicht hängen (S6)
func _load_here() -> void:
	if "--allein" in OS.get_cmdline_user_args():
		return
	if _shared.is_empty():
		for f in _others:
			for p in Loader.needs(f):
				if p.get_extension() in ["scn", "res"]:
					_shared[p] = true
		_shared_list = _shared.keys()
	for i in 3 if not _shared_list.is_empty() else 0:
		var got = load(_shared_list.pick_random())
		if got != null:
			_here += 1
			_mine.append(got) # nicht gleich wieder freigeben: das darf nur zwischen begin_free und end_free sein
	if _mine.size() > 200 and _loader.begin_free():
		_mine.clear()
		_loader.end_free()

# Eine Welt wie world_screen.gd _load: Map, Kacheln, ein Stück laufen, freigeben. -> false: mitten im Laden verlassen
func _world(map: String, fx, cam: Camera3D) -> bool:
	var scene = load("res://ECM_Import/maps/%s/%s.scn" % [map, map]) as PackedScene
	var world = scene.instantiate()
	scene = null
	root.add_child(world)
	var tiles = world.get_node("Kacheln")
	tiles.Stage_Budget_Us = 0
	tiles.Load_Radius = 400.0
	var r: Rect2 = tiles.Tiles.values().pick_random()[1]
	var at = Vector3(r.get_center().x, 80.0, r.get_center().y)
	tiles.focus_point = at
	cam.position = at + Vector3(0.0, 60.0, 0.0)
	tiles.update_at(at)
	var leave = randi() % 4 == 0
	var frames = 0
	while not tiles.ready_at(at):
		frames += 1
		if leave and frames > 10 + randi() % 40:
			break
		_load_here()
		await process_frame
	var ready = tiles.ready_at(at)
	tiles.Stage_Budget_Us = 4000
	if ready and randi() % 2 == 0: # weiterlaufen: Kacheln laden nach und fallen weg
		for i in 60:
			tiles.focus_point += Vector3(20.0, 0.0, 10.0)
			cam.position = tiles.focus_point + Vector3(0.0, 60.0, 0.0)
			_load_here()
			await process_frame
	await _loader.idle(self) # wie login_screen.gd change_world
	world.queue_free()
	world = null
	tiles = null
	await process_frame
	await process_frame
	Guard.flush()
	Parser.release_shader_pool()
	return ready
