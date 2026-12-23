@tool
extends Node3D

# ====================================================
# Kacheln einer Map (Performance-Fahrplan P5-C / D): der Map-Import speichert Gelände, Gebäude, Objekte und Kollision je
# Kachel (TILE_SIZE m, die Bereiche des Geländes) als eigene Szene (angelica_terrain.gd split_tiles); die Map-Szene behält Licht,
# Umgebung, Wasser, Spawns und diesen Knoten mit dem Verzeichnis (Tiles: "x_z" -> [Pfad, Rechteck in der Map (x, z)]).
# Im Spiel lädt er die Kacheln, die der Kreis Load_Radius um focus (sonst die Kamera) berührt - in den Threads von
# angelica_tile_loader.gd (die ganze Sitzung dieselben, zwei gleichzeitig), eingehängt höchstens eine je Bild; Kacheln weiter als Load_Radius + UNLOAD_MARGIN werden frei. Wie
# das Original, das Gelände und Szene in Blöcken um den Spieler nachlädt (CECWorld / CECScene, EC_SceneLoader).
# Im Editor lädt er alle Kacheln auf einmal (die Map soll vollständig zu sehen sein; jedes Einhängen während eines
# Kameraflugs ließe den Szenen-Dock neu aufbauen, P4-B).
# Einstellungen für alle geladenen und neuen Kacheln: Night und Object_Radius (Objekte, angelica_world_objects.gd),
# Building_Range (visibility_range der Gebäude-Netze, 0 = ohne).
# Signal tile_loaded(Kachel) nach dem Einhängen (z.B. für die Sichtweite), tile_freed(Schlüssel).
# share_hook (Callable, PackedScene): vor dem Instanzieren aufgerufen (world_screen.gd: gemeinsamer Shader-Vorrat).
# tile_hook (Callable, Kachel): nach dem Instanzieren, vor dem Einhängen auf dem Hauptthread (world_screen.gd: native
# Karten-GFX gegen Platzhalter, Performance-Fahrplan 3 C1d).
# Verdecker der Kachel (angelica_occluders.gd, Occlusion Culling): beim Einhängen auf dem Hauptthread angelegt.
# ====================================================

signal tile_loaded(tile: Node3D)
signal tile_freed(key: String)

const TILE_SIZE = 256.0 # m: ein Bereich des Geländes (Masken-Bereich, angelica_terrain.gd)
const UNLOAD_MARGIN = 64.0 # m: frei erst so viel weiter (ein Szenen-Block des Originals)
const UPDATE_INTERVAL = 0.2 # s zwischen zwei Prüfungen
const FREE_PATIENCE_MS = 5000 # so lange wartet das Löschen ferner Kacheln auf eine Pause der Lade-Threads
const Loader = preload("angelica_tile_loader.gd")
const Guard = preload("angelica_material_guard.gd") # Hänger in Godot beim Freigeben frischer Materialien
const RANGE_EXTRA_META = &"range_extra" # zusammengelegte Gebäude (angelica_terrain.gd): Zuschlag zu Building_Range in m
const Occluders = preload("angelica_occluders.gd") # Verdecker der Kachel (P6 E): angelegt erst hier auf dem Hauptthread
const ModelLight = preload("../ECM/angelica_model_light.gd")
const TILE_PARTS = ["Kollision", "KollisionGebaeude", "Terrain", "Buildings", "Objects"] # Reihenfolge beim Einhängen
const COLLISION_PART = 1000 # Dreiecke: größere Kollisions-Formen kommen in solchen Scheiben (Jolt baut je Form einen Suchbaum, ~1 ms je 1.000)
const FLAT_PARTS = ["Kollision", "KollisionGebaeude", "Terrain"] # Teile, deren Kinder einzeln eingehängt werden (sonst Enkel)

## Verzeichnis der Kacheln: "x_z" -> [Szene, Rect2 (x, z) in der Map]
@export var Tiles: Dictionary = {}
## Kacheln laden, die dieser Kreis um den Fokus berührt (m)
@export var Load_Radius: float = 250.0:
	set(value):
		Load_Radius = value
		_next = 0.0
## Nacht statt Tag (an die Objekte aller Kacheln)
@export var Night: bool = false:
	set(value):
		Night = value
		for t in loaded.values():
			_apply_night(t)
		_apply_light()
## Night schaltet auch Sonne / Umgebung der Map um (aus im Spiel: dort blendet der Client Tag und Nacht stetig über,
## Licht-Fahrplan L2)
@export var Switch_Light: bool = true
## Effekte und Modelle der Kacheln bis zu diesem Abstand (angelica_world_objects.gd Load_Radius)
@export var Object_Radius: float = 250.0:
	set(value):
		Object_Radius = value
		for t in loaded.values():
			_apply_objects(t)
## Gebäude bis zu diesem Abstand sichtbar (visibility_range der Netze), 0 = immer
@export var Building_Range: float = 0.0:
	set(value):
		Building_Range = value
		for t in loaded.values():
			_apply_buildings(t)
@export var Building_Margin: float = 16.0
## Nachgeladene Kacheln Stück für Stück einhängen: so viele µs je Bild (Kollision, Gelände, Gebäude, Objekte einzeln; das
## Einhängen einer ganzen Kachel kostete 70 - 340 ms in einem Bild); 0 = auf einmal (Ladebildschirm). Das ist die Obergrenze:
## es ist höchstens die halbe übliche Bildzeit (_budget) - bei 500 FPS wäre sonst jedes dieser Bilder ein Ruckler (H5)
@export var Stage_Budget_Us: int = 4000

const STAGE_MIN_US = 700
var _opening = {} # Kachel, die gerade in Schritten geöffnet wird (_open): {key, scene, job, tile, step, us}
var _frame_us = 16000.0 # übliche Bildzeit (gleitend, einzelne lange Bilder gedämpft)

var focus: Node3D = null # Spiel: die eigene Figur (sonst focus_point, sonst die Kamera)
var focus_point = null # Vector3 solange es keine Figur gibt (Ladebildschirm: der Startpunkt)
var share_hook: Callable = Callable()
var tile_hook: Callable = Callable() # Kachel -> nach dem Instanzieren (siehe oben)
var loaded = {} # Schlüssel -> Kachel-Knoten
var _jobs = {} # Schlüssel -> Job von angelica_tile_loader.gd (lädt in dessen Threads)
var _next = 0.0
var load_ms = {} # Schlüssel -> ms im Pool (Messung)
var attach_ms = {} # Schlüssel -> ms für Instanzieren + Einhängen (Messung)
var attach_parts = {} # Schlüssel -> [Shader teilen, Instanzieren, Einhängen] in ms (Messung)
var _staging: Array = [] # [Schlüssel, Kachel, [[Eltern, Knoten, Besitzer], ...]]: Teile, die noch eingehängt werden
var slow_units: Array = [] # Messung: die teuersten eingehängten Teile [ms, Teil/Name] (höchstens 12)
var debug_events = null # Messung (Tests): Dictionary Bild -> "frei / ein / teile" (null = aus)
var _free_since = 0 # ms: seit wann _freeing wartet
var _freeing: Array = [] # [Kachel, [Knoten]]: ausgehängte Kacheln, Stück für Stück gelöscht (mehrere auf einmal: bis 268 ms)
var _sync: Array = [] # ohne Fenster: Schlüssel, die der Hauptthread lädt (je Bild einer, nächste zuerst)


func _ready() -> void:
	add_to_group(Loader.GROUP)
	if Engine.is_editor_hint():
		load_all()

# Offene Aufträge verwerfen (der Lader vergisst ihr Ergebnis), noch nicht eingehängte Teile freigeben
func _exit_tree() -> void:
	var loader = get_tree().root.get_node_or_null(Loader.NODE_NAME)
	if loader != null:
		loader.pause() # ab hier wird die Welt frei: bis zum nächsten Bild lädt kein Thread
	for k in _jobs:
		_jobs[k].cancel()
	_jobs.clear()
	if not _opening.is_empty():
		if is_instance_valid(_opening["tile"]):
			_opening["tile"].free()
		if _opening["job"] != null:
			_opening["job"].cancel()
		_opening = {}
	for s in _staging:
		_free_units(s[2])
	_staging.clear()
	for f in _freeing:
		for n in f[1]:
			if is_instance_valid(n):
				n.free() # Teile einer nie fertig eingehängten Kachel hängen an nichts
		if is_instance_valid(f[0]):
			f[0].free()
	_freeing.clear()

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_frame_us = lerpf(_frame_us, minf(delta * 1000000.0, 2.0 * _frame_us), 0.05)
	var one = Stage_Budget_Us > 0 and _budget() < Stage_Budget_Us # schneller Rechner: je Bild nur eines davon
	if not (_free_some() and one) and not (_stage() and one):
		_attach_one()
	_next -= delta
	if _next <= 0.0:
		_next = UPDATE_INTERVAL
		var p = _focus_pos()
		if p != null:
			update_at(p)

# Kacheln um pos anfordern und ferne freigeben
func update_at(pos: Vector3) -> void:
	var want = keys_near(pos, Load_Radius)
	for key in _jobs.keys(): # Aufträge für Kacheln, die inzwischen außer Reichweite sind, verwerfen
		if _distance(key, pos) > Load_Radius + UNLOAD_MARGIN:
			_jobs[key].cancel()
			_jobs.erase(key)
	_sync = _sync.filter(func(k): return _distance(k, pos) <= Load_Radius + UNLOAD_MARGIN)
	for key in loaded.keys():
		if _distance(key, pos) > Load_Radius + UNLOAD_MARGIN:
			var t: Node = loaded[key]
			loaded.erase(key)
			for i in range(_staging.size() - 1, -1, -1):
				if _staging[i][0] == key:
					_free_later(null, _staging[i][2].map(func(u): return u[1]).filter(func(n): return n is Node))
					_staging.remove_at(i)
			_unload(t)
			_event("frei " + key)
			tile_freed.emit(key)
	var add = want.filter(func(k): return not loaded.has(k) and not _jobs.has(k) and not k in _sync and _opening.get("key", "") != k)
	add.sort_custom(func(a, b): return _distance(a, pos) < _distance(b, pos))
	if add.is_empty():
		return
	if not threads_ok():
		_sync.append_array(add)
		_sync.sort_custom(func(a, b): return _distance(a, pos) < _distance(b, pos))
		return
	var loader = Loader.of(get_tree())
	for k in add:
		_jobs[k] = loader.request(str(Tiles[k][0]), _distance(k, pos))

# Schlüssel der Kacheln, die der Kreis (pos, radius) berührt
func keys_near(pos: Vector3, radius: float) -> Array:
	var out = []
	for key in Tiles:
		if _distance(key, pos) <= radius:
			out.append(key)
	return out

# Sind alle Kacheln um pos (radius, sonst Load_Radius) eingehängt?
func ready_at(pos: Vector3, radius: float = -1.0) -> bool:
	for key in keys_near(pos, Load_Radius if radius < 0.0 else radius):
		if not loaded.has(key) or _staging.any(func(s): return s[0] == key):
			return false
	return true

# Kachel des Punkts (Schlüssel) oder ""
func key_at(pos: Vector3) -> String:
	for key in Tiles:
		var r: Rect2 = Tiles[key][1]
		if r.has_point(Vector2(pos.x, pos.z)):
			return key
	return ""

# Alle Kacheln sofort (Editor, Tests)
func load_all() -> void:
	for key in Tiles:
		if loaded.has(key):
			continue
		var scene = load(str(Tiles[key][0])) as PackedScene
		if scene != null:
			_attach(key, scene, false)

# Abstand von pos (x, z) zum Rechteck der Kachel
func _distance(key: String, pos: Vector3) -> float:
	var r: Rect2 = Tiles[key][1]
	var dx = maxf(maxf(r.position.x - pos.x, 0.0), pos.x - r.end.x)
	var dz = maxf(maxf(r.position.y - pos.z, 0.0), pos.z - r.end.y)
	return sqrt(dx * dx + dz * dz)

func _focus_pos():
	if focus != null and is_instance_valid(focus) and focus.is_inside_tree():
		return focus.global_position
	if focus_point != null:
		return focus_point
	var vp = get_viewport()
	var cam = vp.get_camera_3d() if vp != null else null
	return cam.global_position if cam != null else null

# Laden in Threads nur mit Vulkan (RenderingDevice). Nicht ohne Fenster: Godots Platzhalter-Renderer legt Texturen nicht
# thread-sicher an ("Attempting to initialize the wrong RID", texture_2d_initialize "t is null", Aufträge kamen nie zurück);
# nicht mit OpenGL (Kompatibilität): der Welt-Test hing beim zweiten Betreten der Welt. Dort lädt der Hauptthread je Bild eine.
static func threads_ok() -> bool:
	return DisplayServer.get_name() != "headless" and RenderingServer.get_current_rendering_method() != "gl_compatibility"

# Eine fertig geladene Kachel je Bild einhängen (die nächste zuerst); ohne Fenster eine je Bild auf dem Hauptthread laden
func _attach_one() -> void:
	if not _opening.is_empty():
		_open()
		return
	if not _sync.is_empty():
		var key = _sync.pop_front()
		if not loaded.has(key):
			var t0 = Time.get_ticks_msec()
			var scene = load(str(Tiles[key][0])) as PackedScene
			load_ms[key] = Time.get_ticks_msec() - t0
			if scene != null:
				_attach(key, scene, Stage_Budget_Us > 0)
		return
	var best = ""
	for k in _jobs:
		if _jobs[k].is_done() and (best == "" or _jobs[k].order < _jobs[best].order):
			best = k
	if best == "":
		return
	var job = _jobs[best]
	_jobs.erase(best)
	load_ms[best] = job.ms
	var p = _focus_pos()
	if p != null and _distance(best, p) > Load_Radius + UNLOAD_MARGIN:
		job.cancel() # fertig, aber die Figur ist schon weiter (sonst eingehängt und im selben Bild wieder frei)
		return
	if job.scene != null and not loaded.has(best):
		if Stage_Budget_Us > 0 and _budget() < Stage_Budget_Us:
			_opening = {"key": best, "scene": job.scene, "job": job, "tile": null, "step": 0, "us": [0, 0]}
			return
		_attach(best, job.scene, Stage_Budget_Us > 0)
	job.cancel() # die Szene gibt der Lader frei, sobald kein Thread lädt

# Instanzieren bleibt auf dem Hauptthread: im Lade-Thread instanziert verdarben die Materialien / Körper der Kachel
# interne Listen der Server (self_list.h-Fehler ohne Ende, P5-D)

# Teile der Kachel abnehmen (Kollisions-Formen, Gelände-Netze, die Knoten in den Gruppen von Gebäuden und Objekten)
static func _take_units(tile: Node) -> Array:
	var units = []
	for part in TILE_PARTS:
		var p = tile.get_node_or_null(part)
		if p == null:
			continue
		for c in p.get_children():
			if part in FLAT_PARTS:
				if c is CollisionShape3D and c.shape is ConcavePolygonShape3D and _slice_shape(p, c, units):
					continue
				units.append([p, c, c.owner])
				p.remove_child(c)
			else:
				for u in c.get_children():
					units.append([c, u, u.owner])
					c.remove_child(u)
	return units

# Ein Teil einer großen Kollisions-Form; die Form entsteht erst beim Einhängen
class ShapeSlice extends RefCounted:
	var faces: PackedVector3Array
	var from = 0
	var backface = false
	var name = ""
	var xf = Transform3D()

	func make() -> CollisionShape3D:
		var shape = ConcavePolygonShape3D.new()
		shape.backface_collision = backface
		shape.set_faces(faces.slice(from, from + COLLISION_PART * 3))
		var cs = CollisionShape3D.new()
		cs.name = name
		cs.shape = shape
		cs.transform = xf
		return cs

# Form c des Körpers p in Scheiben zerlegen (benachbarte Dreiecke stehen hintereinander: Gebäude für Gebäude). Ein 64-m-Block
# der Stadt hat bis 19.000 Dreiecke und kostete am Stück bis 15 ms -> false: klein genug, bleibt ganz
static func _slice_shape(p: Node, c: CollisionShape3D, units: Array) -> bool:
	var faces: PackedVector3Array = c.shape.get_faces()
	if faces.size() <= COLLISION_PART * 3:
		return false
	for i in range(0, faces.size(), COLLISION_PART * 3):
		var s = ShapeSlice.new()
		s.faces = faces
		s.from = i
		s.backface = c.shape.backface_collision
		s.name = "%s_%d" % [c.name, i / (COLLISION_PART * 3)]
		s.xf = c.transform
		units.append([p, s, c.owner])
	p.remove_child(c)
	c.free()
	return true

# Eine Kachel in Schritten öffnen, je Bild einer (schneller Rechner): Shader teilen, instanzieren, native GFX tauschen, Teile
# abnehmen und einhängen - zusammen 4 - 40 ms, sonst ein einziges langes Bild
func _open() -> void:
	var o = _opening
	var t0 = Time.get_ticks_usec()
	match int(o["step"]):
		0:
			if share_hook.is_valid():
				share_hook.call(o["scene"])
			o["us"][0] = Time.get_ticks_usec() - t0
		1:
			o["tile"] = o["scene"].instantiate()
			o["us"][1] = Time.get_ticks_usec() - t0
		2:
			Guard.flush() # wie _attach
			if tile_hook.is_valid():
				tile_hook.call(o["tile"])
			o["us"][1] += Time.get_ticks_usec() - t0
		3:
			var units = _take_units(o["tile"])
			_opening = {}
			var t2 = Time.get_ticks_usec()
			var t1 = t2 - int(o["us"][1]) - (t2 - t0)
			_insert(o["key"], o["tile"], units, true, t1 - int(o["us"][0]), t1, t2)
			if o["job"] != null:
				o["job"].cancel() # die Szene gibt der Lader frei, sobald kein Thread lädt
			return
	o["step"] += 1

func _attach(key: String, scene: PackedScene, staged: bool) -> void:
	var t0 = Time.get_ticks_usec()
	if share_hook.is_valid():
		share_hook.call(scene)
	var t1 = Time.get_ticks_usec()
	var tile = scene.instantiate()
	Guard.flush() # tile_hook löscht Knoten mit eben erst angelegten Materialien (GFX gegen native)
	if tile_hook.is_valid():
		tile_hook.call(tile)
	var units = _take_units(tile) if staged else []
	var t2 = Time.get_ticks_usec()
	_insert(key, tile, units, staged, t0, t1, t2)

func _insert(key: String, tile: Node3D, units: Array, _staged: bool, t0: int, t1: int, t2: int) -> void:
	tile.name = "Kachel_" + key
	add_child(tile)
	loaded[key] = tile
	_event("ein " + key)
	var t3 = Time.get_ticks_usec()
	attach_ms[key] = (t3 - t0) / 1000.0
	attach_parts[key] = [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0]
	_apply_night(tile)
	_apply_objects(tile)
	if units.is_empty():
		_complete(tile)
	else:
		_staging.append([key, tile, units])

# µs je Bild zum Einhängen / Freigeben (0 = ohne Grenze)
func _budget() -> int:
	return clampi(int(_frame_us * 0.5), mini(STAGE_MIN_US, Stage_Budget_Us), Stage_Budget_Us) if Stage_Budget_Us > 0 else 0

# Teile der Kacheln in Arbeit einhängen, bis _budget verbraucht ist (mindestens eines je Bild) -> gab es etwas zu tun?
func _stage() -> bool:
	if _staging.is_empty():
		return false
	var t0 = Time.get_ticks_usec()
	var budget = _budget()
	while not _staging.is_empty():
		var s = _staging[0]
		var units: Array = s[2]
		while not units.is_empty():
			var u = units.pop_front()
			if is_instance_valid(u[0]) and is_instance_valid(u[1]):
				var tu = Time.get_ticks_usec()
				var n: Node = u[1].make() if u[1] is ShapeSlice else u[1]
				u[0].add_child(n)
				if u[2] != null and is_instance_valid(u[2]) and n.owner != u[2]:
					n.owner = u[2]
				_note_slow((Time.get_ticks_usec() - tu) / 1000.0, "%s/%s" % [u[0].name, n.name])
				_event("teil")
			if budget > 0 and Time.get_ticks_usec() - t0 > budget:
				return true
		_staging.pop_front()
		_complete(s[1])
	return true

# Kachel aus dem Bild nehmen und stückweise löschen (_free_some); ohne Budget sofort
func _unload(t: Node) -> void:
	if Stage_Budget_Us <= 0 and not threads_ok():
		t.queue_free()
		return
	t.visible = false
	var nodes = []
	for part in TILE_PARTS:
		var p = t.get_node_or_null(part)
		if p == null:
			continue
		for c in p.get_children():
			if part in FLAT_PARTS:
				nodes.append(c)
			else:
				nodes.append_array(c.get_children())
	_free_later(t, nodes)

func _free_later(tile, nodes: Array) -> void:
	if _freeing.is_empty():
		_free_since = Time.get_ticks_msec()
	_freeing.append([tile, nodes])

# Ausgehängte Kacheln löschen, bis _budget verbraucht ist (-> wurde gelöscht?) - nur, solange kein Thread lädt (angelica_tile_loader.gd
# begin_free). Das Laden hat Vorrang; nach FREE_PATIENCE_MS fangen die Threads keinen neuen Auftrag an, bis alles frei ist
func _free_some() -> bool:
	if _freeing.is_empty():
		return false
	var loader = Loader.of(get_tree()) if threads_ok() else null
	if loader != null and not loader.begin_free(Time.get_ticks_msec() - _free_since > FREE_PATIENCE_MS):
		return false
	Guard.flush()
	_free_batch()
	if loader != null:
		loader.end_free()
	return true

func _free_batch() -> void:
	var t0 = Time.get_ticks_usec()
	var budget = _budget()
	while not _freeing.is_empty():
		var f = _freeing[0]
		var nodes: Array = f[1]
		while not nodes.is_empty():
			var n = nodes.pop_back()
			if is_instance_valid(n):
				n.free()
			if budget > 0 and Time.get_ticks_usec() - t0 > budget:
				return
		if is_instance_valid(f[0]):
			f[0].free()
		_freeing.pop_front()

func _event(what: String) -> void:
	if debug_events is Dictionary:
		var f = Engine.get_process_frames()
		debug_events[f] = str(debug_events.get(f, "")) + what + " "

func _note_slow(ms: float, what: String) -> void:
	if slow_units.size() < 12 or ms > float(slow_units.back()[0]):
		slow_units.append([ms, what])
		slow_units.sort_custom(func(a, b): return a[0] > b[0])
		if slow_units.size() > 12:
			slow_units.pop_back()

func _complete(tile: Node3D) -> void:
	_apply_buildings(tile)
	_apply_terrain(tile)
	Occluders.attach(tile)
	tile_loaded.emit(tile)

static func _free_units(units: Array) -> void:
	for u in units:
		if u[1] is Node and is_instance_valid(u[1]):
			u[1].free()
	units.clear()

# Licht der Map Tag / Nacht ("Sun" / "Environment" daneben, Werte als Meta von angelica_world.gd; vorher der Knoten Objects)
func _apply_light() -> void:
	var map = get_parent()
	if map == null or not Switch_Light:
		return
	var key = "night" if Night else "day"
	var sun = map.get_node_or_null("Sun")
	if sun is DirectionalLight3D and sun.has_meta(key + "_color"):
		sun.light_color = sun.get_meta(key + "_color")
	var we = map.get_node_or_null("Environment")
	if we is WorldEnvironment and we.environment != null and we.has_meta(key + "_ambient"):
		we.environment.ambient_light_color = we.get_meta(key + "_ambient")
		we.environment.background_color = we.get_meta(key + "_background")
		ModelLight.set_ambient(we.environment.ambient_light_color) # Figuren-Shader (Licht-Fahrplan L1)

func _apply_night(tile: Node) -> void:
	var o = tile.get_node_or_null("Objects")
	if o != null and "Night" in o:
		o.Night = Night

func _apply_objects(tile: Node) -> void:
	var o = tile.get_node_or_null("Objects")
	if o != null and "Load_Radius" in o:
		o.Load_Radius = Object_Radius

# Gelände wirft Schatten der Sonne (Licht-Fahrplan L5: die gebackenen Schatten sind aus der Lightmap herausgerechnet)
func _apply_terrain(tile: Node) -> void:
	var t = tile.get_node_or_null("Terrain")
	if t == null:
		return
	for gi in t.find_children("*", "GeometryInstance3D", true, false):
		gi.layers |= ModelLight.SHADOW_LAYER

func _apply_buildings(tile: Node) -> void:
	var b = tile.get_node_or_null("Buildings")
	if b == null:
		return
	for gi in b.find_children("*", "GeometryInstance3D", true, false):
		gi.visibility_range_end = Building_Range + float(gi.get_meta(RANGE_EXTRA_META, 0.0)) if Building_Range > 0.0 else 0.0
		gi.visibility_range_end_margin = Building_Margin if Building_Range > 0.0 else 0.0
		gi.layers |= ModelLight.SHADOW_LAYER # Gebäude werfen Schatten (Licht-Fahrplan L4)
