extends SceneTree

# ====================================================
# Lauf-Test (Bug-Fahrplan B12 "Nachlade-Ruckeln beim Laufen über die Map, RAM"): meldet sich wie der Welt-Test an,
# betritt s9 (Menschen-Start) und läuft per Autoroute eine Runde über WAYPOINTS. Gemessen je Bild: Dauer (zwischen zwei
# Bildern), Knoten im Baum; dazu Speicher (statisch, Grafik) am Anfang / Ende und wie lange die Prüfung der Sichtweite der
# Karten-Objekte (angelica_world_objects.gd apply_time, alle 0,25 s) dauert. Die längsten Bilder stehen mit Ort und
# Knoten-Zuwachs im Bericht.
#   godot [--headless | --rendering-driver vulkan | --rendering-method gl_compatibility] --path <Projekt>
#         -s res://game/tests/walk_test.gd -- --port=29000 [--frame-limit=<ms>] [--wechsel=s31,s1,s9] [--ohne-runde]
# Ohne --frame-limit nur Messung (Prüfungen: Welt geladen, alle Punkte erreicht); mit Grenze auch "längstes Bild < Grenze".
# --wechsel (Performance-Fahrplan P5-A): danach nacheinander in diese Maps wechseln (Server-Befehl debug_world, derselbe Weg
# wie ein Teleport mit Weltwechsel, an den Start STARTS) - je Wechsel Dauer, Ladezeiten der Welt, Speicher (RSS des
# Prozesses, statisch, Grafik), Knoten, Objekte, Ressourcen; am Ende je mehrfach besuchter Map der Zuwachs gegenüber dem
# ersten Besuch. Prüft je Wiederbesuch, dass die alte Welt frei ist: statischer Speicher höchstens REVISIT_STATIC_MB und
# Ressourcen höchstens REVISIT_RES über dem ersten Besuch (vorher hielten die GFX-Vorräte jede besuchte Map fest), und je
# Wechsel höchstens CHANGE_LIMIT_MS. --ohne-runde: ohne die Runde über WAYPOINTS (nur Betreten und Wechsel messen).
# --flug=s1 (P5-D, Map in Kacheln): danach in diese Map wechseln und die Figur ohne Physik FLY_SPEED m/s FLY_SECONDS lang
# quer über die Map bewegen (Höhe FLY_HEIGHT) - die Kacheln laden nach und werden frei; gemessen: Bildzeiten, eingehängte /
# freigegebene Kacheln, Speicher; mit --frame-limit auch "längstes Bild < Grenze".
# Ende: "LAUF-TEST OK" (Exit 0) oder "LAUF-TEST FEHLER" (Exit 1), nach 400 s (+ 90 s je Wechsel) Abbruch (Exit 2).
# ====================================================

const Settings = preload("../common/settings.gd")
const Proto = preload("../common/protocol.gd")
const LoginScreen = preload("../client/login_screen.gd")
const PASSWORD = "geheim-123"
const LOOK = {"face": 0, "hair": 0, "skin": 0, "hair_color": 0}
# Runde um den Menschen-Start von s9 (Punkte, die der Welt-Test schon zu Fuß erreicht: Giftjagdhunde, Wiederbelebung)
const WAYPOINTS = [Vector2(-54.0, 23.0), Vector2(20.0, 84.0), Vector2(-60.0, 120.0), Vector2(-151.0, 42.0)]
# Startpunkte der Maps für --wechsel (Menschen-Start s9, Werwolf-Start s31, Teleporter in Port Kalaires s1)
const STARTS = {"s9": Vector3(-144.556, 101.998, 34.636), "s31": Vector3(-294.964, 254.501, 239.983),
	"s1": Vector3(-44.52, 210.0, -108.9)}
const REVISIT_STATIC_MB = 200.0 # --wechsel: statischer Speicher beim Wiederbesuch höchstens so viel über dem ersten Besuch
const REVISIT_RES = 0.1 # ebenso die Zahl der Ressourcen (Anteil)
const CHANGE_LIMIT_MS = 30000 # ein Weltwechsel bis zum Spiel
const FLY_SPEED = 15.0 # m/s (--flug)
const FLY_SECONDS = 60.0
const FLY_HEIGHT = 40.0 # m über dem Startpunkt
const SLOW_MS = 50.0 # Bilder ab hier zählen als Ruckler
const TOP = 12 # so viele längste Bilder im Bericht

var ls
var checks = 0
var failures = 0
var frame_limit = 0.0
var _frames_ms: Array = [] # [ms, Knoten-Zuwachs, Ort, Objekte-Zuwachs, Ressourcen-Zuwachs, Prozess ms, Physik ms, Kampf]
var _last_us = 0
var _last_nodes = 0
var _last_objects = 0
var _last_res = 0
var _marks = {} # Bild (Engine.get_process_frames) -> {Abschnitt: µs}: physics, process, pre_draw, post_draw
var _measuring = false
var _w = null
var _changes: Array = [] # --wechsel: Maps nacheinander
var _fly = "" # --flug: Map für den Flug über die Kacheln
var _waypoints: Array = WAYPOINTS


func _initialize() -> void:
	var args = Settings.user_args()
	frame_limit = float(args.get("frame-limit", "0"))
	_changes = Array(str(args.get("wechsel", "")).split(",", false))
	if args.has("ohne-runde"):
		_waypoints = []
	_fly = str(args.get("flug", ""))
	var game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	create_timer(400.0 + 90.0 * _changes.size() + (FLY_SECONDS + 90.0 if _fly != "" else 0.0)).timeout.connect(func(): _end(2))
	_run.call_deferred(game)

func _process(_delta: float) -> bool:
	if _measuring:
		var now = Time.get_ticks_usec()
		var nodes = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		var objs = int(Performance.get_monitor(Performance.OBJECT_COUNT))
		var res = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
		if _last_us > 0:
			var ok_w = _w != null and is_instance_valid(_w) and _w.player != null
			var pos = _w.player.global_position if ok_w else Vector3.ZERO
			var fight = "%s%s" % ["kämpft " if ok_w and _w.player.fighting else "", "angegriffen" if ok_w and int(_w.hud.stats.get("hp", 0)) < int(_w.hud.stats.get("max_hp", 0)) else ""]
			var vp = get_root().get_viewport_rid()
			var fr = Engine.get_process_frames()
			_frames_ms.append([(now - _last_us) / 1000.0, nodes - _last_nodes, pos, objs - _last_objects, res - _last_res,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, fight,
				RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp),
				int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), fr])
		_last_us = now
		_last_nodes = nodes
		_last_objects = objs
		_last_res = res
	return false

func _run(game: Node) -> void:
	await _frames(5)
	ls = game.get_node_or_null("Login")
	if ls == null:
		_check("Login im Spielstil", false)
		_end(1)
		return
	var acc = "Lt_%05d" % (randi() % 100000)
	await ls.session.register(acc, PASSWORD)
	ls.dlg_login.set_text("DEFAULT_Txt_Account", acc)
	ls.dlg_login.set_text("Txt_PassWord", PASSWORD)
	ls._on_login_command("Btn_Login")
	await _until(func(): return ls.state == LoginScreen.State.SELECT_CHAR and ls.chars.dlg_list.visible)
	var r = await ls.session.create_char("Laeufer%03d" % (randi() % 1000), 1, 1, 0, LOOK)
	_check("Figur angelegt", r["code"] == Proto.Code.OK)
	await ls.chars.refresh()
	ls.chars.show_list()
	print("LAUF-TEST: Speicher in der Figurenauswahl: RSS %.0f MB, statisch %.0f MB, Grafik %.0f MB" % [_rss_mb(),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	var t_enter = Time.get_ticks_msec()
	ls.chars._on_enter_command("Btn_EnterWorld")
	await _until(func(): return ls.world != null and ls.world.ready_in_world, 120.0)
	var w = ls.world
	_w = w
	_check("Welt s9 geladen (%d ms)" % (Time.get_ticks_msec() - t_enter), w != null and w.ready_in_world)
	if w == null or not w.ready_in_world:
		_end(1)
		return
	var mem0 = _memory()
	await create_timer(3.0).timeout # Nachlaufen des Betretens (Modelle, Effekte) nicht mitmessen
	var objects = _world_objects(w.map_root)
	var apply_ms = _time_apply(objects)
	var music_n = ls.music.loaded.size() if ls.music != null else 0
	RenderingServer.viewport_set_measure_render_time(get_root().get_viewport_rid(), true)
	physics_frame.connect(func(): _mark("physics"))
	process_frame.connect(func(): _mark("process"))
	RenderingServer.frame_pre_draw.connect(func(): _mark("pre_draw"))
	RenderingServer.frame_post_draw.connect(func(): _mark("post_draw"))
	_measuring = true
	var t0 = Time.get_ticks_msec()
	var reached = 0
	var route_info = []
	for wp in _waypoints:
		var t_ray = Time.get_ticks_usec()
		var y = w._ground_y(Vector3(wp.x, 300.0, wp.y)) # Bodenhöhe des Punkts (Strahl des Tests, nicht des Spiels)
		var ray_ms = (Time.get_ticks_usec() - t_ray) / 1000.0
		if is_nan(y):
			route_info.append("%s ohne Boden" % str(wp))
			continue
		# Routenstart: Dauer des Aufrufs, bis die Figur läuft, längstes Bild in den ersten 2 s (Wegsuche im Thread)
		var first = _frames_ms.size()
		var t_call = Time.get_ticks_usec()
		w.route_to(Vector3(wp.x, y, wp.y), "Lauf", 0, 1.0, 0, true)
		var call_ms = (Time.get_ticks_usec() - t_call) / 1000.0
		await _until(func(): return w.player.following(), 10.0)
		var go_ms = (Time.get_ticks_usec() - t_call) / 1000.0
		await create_timer(2.0).timeout
		var start_max = 0.0
		for f in _frames_ms.slice(first):
			start_max = maxf(start_max, f[0])
		var ok = await _until(func(): return not w.routing(), 90.0)
		var at = w.player.global_position
		var dist = Vector2(at.x - wp.x, at.z - wp.y).length()
		route_info.append("%s: %.1f m daneben, Bodenhöhe (Test) %.0f ms, Start: Aufruf %.1f ms, läuft nach %.0f ms, längstes Bild %.0f ms" % [
			str(wp), dist, ray_ms, call_ms, go_ms, start_max])
		if ok and dist < 4.0:
			reached += 1
	_measuring = false
	var secs = (Time.get_ticks_msec() - t0) / 1000.0
	var mem1 = _memory()
	_check("Runde gelaufen: %d / %d Punkte in %.0f s (%s)" % [reached, _waypoints.size(), secs, "; ".join(route_info)], reached == _waypoints.size())
	var sorted = _frames_ms.duplicate()
	sorted.sort_custom(func(a, b): return a[0] > b[0])
	var slow = _frames_ms.filter(func(f): return f[0] >= SLOW_MS)
	var total = 0.0
	for f in _frames_ms:
		total += f[0]
	print("LAUF-TEST: %d Bilder, Mittel %.1f ms, %d ab %.0f ms; Sichtweiten-Prüfung %.2f ms (%d Objekte)" % [_frames_ms.size(),
		total / maxf(1.0, _frames_ms.size()), slow.size(), SLOW_MS, apply_ms, _count_objects(objects)])
	for f in sorted.slice(0, 3): # Abschnitte der Hauptschleife um die längsten Bilder (µs seit dem ersten Zeitstempel davor)
		var fr0 = int(f[11])
		var parts = []
		var base = -1
		for k in range(fr0 - 2, fr0 + 1):
			for part in ["physics", "process", "pre_draw", "post_draw"]:
				var us = int(_marks.get(k, {}).get(part, -1))
				if us >= 0:
					if base < 0:
						base = us
					parts.append("%d:%s %.0f" % [k - fr0, part, (us - base) / 1000.0])
		print("LAUF-TEST:   Ablauf um %.0f ms: %s" % [f[0], ", ".join(parts)])
	for f in sorted.slice(0, TOP):
		print("LAUF-TEST:   %.1f ms, Knoten %+d, Objekte %+d, Ressourcen %+d, Prozess %.0f ms, Physik %.0f ms, Zeichnen CPU %.1f / GPU %.1f ms, %d Draw-Calls, bei %s %s" % [
			f[0], f[1], f[3], f[4], f[5], f[6], f[8], f[9], f[10], str((f[2] as Vector3).round()), f[7]])
	# erst beim Abspielen geladene Effekte / Klänge (attack_fx.gd, z.B. die Treffer eines Monsters beim ersten Angriff)
	var late: Array = w.attack_fx.late_loads if w.attack_fx != null else []
	print("LAUF-TEST: nachgeladen beim Abspielen: %d (%s)" % [late.size(), ", ".join(late.map(func(l): return "%s %.0f ms" % [str(l[0]).get_file(), l[1]]))])
	# Musik / Umgebungsklänge, die erst unterwegs geladen wurden (music.gd loaded; vorab hinter dem Ladebildschirm)
	var music_late: Array = ls.music.loaded.slice(music_n) if ls.music != null else []
	print("LAUF-TEST: Musik / Umgebung unterwegs geladen: %d (%s)" % [music_late.size(), ", ".join(music_late.map(func(l): return "%s %.0f ms" % [
		str(l[0]).get_file(), l[1]]))])
	print("LAUF-TEST: Speicher statisch %.0f -> %.0f MB, Grafik %.0f -> %.0f MB, Knoten %d -> %d" % [mem0[0], mem1[0], mem0[1], mem1[1],
		mem0[2], mem1[2]])
	_check("unterwegs keine Musik / kein Umgebungsklang geladen (vorab: %d Stücke)" % music_n, music_late.is_empty())
	if frame_limit > 0.0:
		_check("längstes Bild %.1f ms < %.0f ms" % [sorted[0][0] if not sorted.is_empty() else 0.0, frame_limit],
			not sorted.is_empty() and sorted[0][0] < frame_limit)
	if not _changes.is_empty():
		await _world_changes(w.map_name, Time.get_ticks_msec() - t_enter)
	if _fly != "":
		await _fly_over(_fly)
	_end(0 if failures == 0 else 1)

# --flug: Figur ohne Physik quer über die Map (Kacheln laden nach, werden frei), Bildzeiten messen
func _fly_over(m: String) -> void:
	if ls.world == null or ls.world.map_name != m:
		var w_old = ls.world
		var old_id = w_old.get_instance_id()
		var r = await ls.session.debug_world(int(m.trim_prefix("s")), STARTS.get(m, Vector3.ZERO))
		if r["code"] != Proto.Code.OK or not r["data"].get("enter") is Dictionary:
			_check("Flug: Wechsel nach %s" % m, false)
			return
		w_old.ready_in_world = false
		await ls.change_world(r["data"]["enter"])
		if not await _until(func(): return ls.world != null and ls.world.get_instance_id() != old_id and ls.world.ready_in_world, 120.0):
			_check("Flug: Welt %s geladen" % m, false)
			return
	var w = ls.world
	_w = w
	var tiles = w.tiles
	if tiles == null:
		_check("Flug über %s: Map in Kacheln" % m, false)
		return
	await create_timer(3.0).timeout
	var lo = Vector2(INF, INF)
	var hi = Vector2(-INF, -INF)
	for k in tiles.Tiles:
		var rc: Rect2 = tiles.Tiles[k][1]
		lo = lo.min(rc.position)
		hi = hi.max(rc.end)
	var start: Vector3 = w.player.global_position
	var y = start.y + FLY_HEIGHT
	# Bahn: vom Start nach Westen bis an den Rand, dann nach Osten (so lange die Zeit reicht)
	var path = [Vector3(start.x, y, start.z), Vector3(lo.x + 64.0, y, start.z), Vector3(hi.x - 64.0, y, start.z)]
	var loaded_n = [0]
	var freed_n = [0]
	var on_load = func(_t): loaded_n[0] += 1
	var on_free = func(_k): freed_n[0] += 1
	tiles.tile_loaded.connect(on_load)
	tiles.tile_freed.connect(on_free)
	tiles.debug_events = {}
	var frames_at: Array = []
	w.player.set_physics_process(false)
	var rss0 = _rss_mb()
	var times: Array = []
	var seg = 0
	var at: Vector3 = path[0]
	var t_end = Time.get_ticks_msec() + int(FLY_SECONDS * 1000.0)
	var last = Time.get_ticks_usec()
	while Time.get_ticks_msec() < t_end and seg < path.size() - 1:
		await process_frame
		var now = Time.get_ticks_usec()
		var dt = (now - last) / 1000000.0
		times.append((now - last) / 1000.0)
		frames_at.append(Engine.get_process_frames() - 1)
		last = now
		var to: Vector3 = path[seg + 1]
		var step = FLY_SPEED * dt
		if at.distance_to(to) <= step:
			at = to
			seg += 1
		else:
			at = at.move_toward(to, step)
		w.player.global_position = at
	w.player.set_physics_process(true)
	tiles.tile_loaded.disconnect(on_load)
	tiles.tile_freed.disconnect(on_free)
	var sorted = times.duplicate()
	sorted.sort()
	sorted.reverse()
	var total = 0.0
	for t in times:
		total += t
	var slow = times.filter(func(t): return t >= SLOW_MS).size()
	print("LAUF-TEST: Flug über %s: %d Bilder, Mittel %.1f ms, %d ab %.0f ms, längste %s ms; Kacheln eingehängt %d, frei %d, jetzt %d von %d; RSS %.0f -> %.0f MB, statisch %.0f MB" % [
		m, times.size(), total / maxf(1.0, times.size()), slow, SLOW_MS, str(sorted.slice(0, 6).map(func(t): return int(t))), loaded_n[0], freed_n[0],
		tiles.loaded.size(), tiles.Tiles.size(), rss0, _rss_mb(), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	print("LAUF-TEST: Flug: teuerste Teile %s" % ", ".join(tiles.slow_units.map(func(u): return "%s %.0f ms" % [u[1], u[0]])))
	var idx = range(times.size())
	idx.sort_custom(func(a, b): return times[a] > times[b])
	for i in idx.slice(0, 8):
		var f = int(frames_at[i])
		var ev = []
		for d in [-1, 0, 1]:
			ev.append(str(tiles.debug_events.get(f + d, "-")).replace("teil teil", "teil+").strip_edges().left(80))
		print("LAUF-TEST:   Bild %.0f ms: davor %s | dabei %s | danach %s" % [times[i], ev[0], ev[1], ev[2]])
	tiles.debug_events = null
	_check("Flug über %s: Kacheln nachgeladen (%d) und frei (%d)" % [m, loaded_n[0], freed_n[0]], loaded_n[0] > 0 and freed_n[0] > 0)
	if frame_limit > 0.0:
		_check("Flug: längstes Bild %.1f ms < %.0f ms" % [sorted[0] if not sorted.is_empty() else 0.0, frame_limit],
			not sorted.is_empty() and sorted[0] < frame_limit)

# --wechsel: nacheinander in die Maps _changes wechseln (debug_world wie ein Teleport mit Weltwechsel), je Wechsel messen
func _world_changes(first_map: String, _first_ms: int) -> void:
	var visits = {} # Map -> [RSS je Besuch]
	visits[first_map] = [_rss_mb()]
	var first = {} # Map -> [statisch MB, Ressourcen] beim ersten Besuch
	first[first_map] = [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))]
	var n = 0
	for m in _changes:
		n += 1
		var w_old = ls.world
		var old_id = w_old.get_instance_id() # die alte Welt wird frei: das Lambda darf sie nicht festhalten
		var t = Time.get_ticks_msec()
		var r = await ls.session.debug_world(int(str(m).trim_prefix("s")), STARTS.get(m, Vector3.ZERO))
		var ok = r["code"] == Proto.Code.OK and r["data"].get("enter") is Dictionary
		if ok:
			w_old.ready_in_world = false
			if w_old.player != null:
				w_old.player.input_enabled = false
			await ls.change_world(r["data"]["enter"])
			ok = await _until(func(): return ls.world != null and ls.world.get_instance_id() != old_id and ls.world.ready_in_world, 120.0)
		var ms = Time.get_ticks_msec() - t
		_check("Weltwechsel %d nach %s (%d ms, Grenze %d ms)" % [n, m, ms, CHANGE_LIMIT_MS], ok and ms <= CHANGE_LIMIT_MS)
		if not ok:
			return
		_w = ls.world
		var lt: Dictionary = _w.load_times
		await create_timer(3.0).timeout # Nachlaufen (Modelle, Effekte) wie beim ersten Betreten
		var rss = _rss_mb()
		visits[m] = visits.get(m, []) + [rss]
		var st = Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
		var res = int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))
		if first.has(m):
			_check("Wiederbesuch %s: statisch %.0f MB (erster Besuch %.0f, Grenze +%.0f), Ressourcen %d (erster %d, Grenze +%.0f %%)" % [
				m, st, first[m][0], REVISIT_STATIC_MB, res, first[m][1], REVISIT_RES * 100.0],
				st <= first[m][0] + REVISIT_STATIC_MB and res <= int(first[m][1] * (1.0 + REVISIT_RES)))
		else:
			first[m] = [st, res]
		var keys = lt.keys()
		keys.sort_custom(func(a, b): return int(lt[a]) > int(lt[b]))
		print("LAUF-TEST: Wechsel %d nach %s: %d ms (%s); RSS %.0f MB, statisch %.0f MB (Höchststand bisher %.0f), Grafik %.0f MB, Knoten %d, Objekte %d, Ressourcen %d" % [
			n, m, ms, ", ".join(keys.slice(0, 5).map(func(k): return "%s %d" % [k, int(lt[k])])), rss,
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), int(Performance.get_monitor(Performance.OBJECT_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))])
	for m in visits:
		var v: Array = visits[m]
		if v.size() > 1:
			print("LAUF-TEST: %s: RSS je Besuch %s MB (%+.0f MB gegenüber dem ersten)" % [m, ", ".join(v.map(func(x): return "%.0f" % x)),
				float(v.back()) - float(v[0])])

# Belegter Speicher dieses Prozesses (Linux /proc/self/status VmRSS) in MB, 0 wenn unbekannt
static func _rss_mb() -> float:
	var f = FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return 0.0
	while not f.eof_reached():
		var l = f.get_line()
		if l.begins_with("VmRSS:"):
			return float(l.trim_prefix("VmRSS:").strip_edges().split(" ")[0]) / 1024.0
	return 0.0

# Knoten der Karten-Objekte (angelica_world_objects.gd, Sichtweite / Tageszeit) unter der Map
static func _world_objects(map_root: Node) -> Node:
	if map_root == null:
		return null
	for n in map_root.find_children("*", "Node3D", true, false):
		if n.has_method("apply_time") and n.get("Load_Radius") != null:
			return n
	return null

func _mark(part: String) -> void:
	var fr = Engine.get_process_frames()
	if not _marks.has(fr):
		_marks[fr] = {}
	if not _marks[fr].has(part):
		_marks[fr][part] = Time.get_ticks_usec()

# Objekte mit Tageszeit (die die Prüfung schaltet)
static func _count_objects(objects: Node) -> int:
	if objects == null:
		return 0
	return objects.find_children("*", "", true, false).filter(func(n): return n.has_meta("valid_time")).size()

# Mittlere Dauer einer Prüfung der Sichtweite (ms)
static func _time_apply(objects: Node) -> float:
	if objects == null:
		return -1.0
	var t = Time.get_ticks_usec()
	for i in 20:
		objects.apply_time()
	return (Time.get_ticks_usec() - t) / 20000.0

static func _memory() -> Array:
	return [Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))]

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _until(cond: Callable, seconds: float = 10.0) -> bool:
	var t = Time.get_ticks_msec() + int(seconds * 1000)
	while Time.get_ticks_msec() < t:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func _check(what: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("LAUF-TEST: ", "ok      " if ok else "FEHLER  ", what)

func _end(code: int) -> void:
	if code == 2:
		print("LAUF-TEST FEHLER: Zeitlimit (%d Prüfungen bis dahin)" % checks)
	elif failures == 0:
		print("LAUF-TEST OK (%d Prüfungen)" % checks)
	else:
		print("LAUF-TEST FEHLER: %d von %d Prüfungen" % [failures, checks])
	quit(code)
