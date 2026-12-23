extends RefCounted

# ====================================================
# Modelle der NPCs und Monster, die im Spiel ins Bild kommen (Performance-Fahrplan 4, H5). Der Server meldet etwa jede halbe
# Sekunde neue Figuren; vorher lud und baute world_screen.gd sie alle im selben Bild - 15 bis 200 ms, beim Laufen durch Port
# Kalaires ein Ruckler nach dem anderen. Jetzt wie im Original (CECNPC::QueueLoadNPCModel, eigener Lade-Thread): die Figur
# ist sofort da, mit Namen, aber ohne Modell (world_npc.gd pending), und bekommt es nach:
#   want(Szene, NPC)   Szene in den Lade-Threads der Kacheln laden (angelica_tile_loader.gd, die nächste Figur zuerst);
#                      unter OpenGL und ohne Fenster auf dem Hauptthread, je Bild höchstens eine
#   want_icon(NPC)     Quest-Symbol, sobald die Quests des NPCs gelesen sind (quest_data.gd ready_for, im Hintergrund)
#   tick()             je Bild: Schritte, bis STEP_BUDGET_US verbraucht ist (mindestens einer) - die GFX eines Typs einzeln
#                      vorbereiten (ihre Texturen haben die Lade-Threads schon geholt), je Figur das Modell instanzieren,
#                      einhängen, an die GPU-Animation geben; dann Symbole
# Beim Betreten (S4, Entscheidung des Spielers 2026-12-23: die Welt erscheint, sobald alles in der Nähe fertig ist): bis NEAR um
# die Figur baut tick() hinter dem Ladebildschirm mit großem Budget (near_ready), die entfernten Figuren warten in _far und
# kommen nach dem Zeigen wie beim Laufen, die nächsten zuerst (release_far). Ohne Lade-Threads (ohne Fenster) baut
# world_screen.gd beim Betreten weiter alles sofort. Die Animation backt der Arbeits-Thread (angelica_gpu_anim.gd); bis zum
# Stehen bleibt das neue Modell unsichtbar - ein paar Bilder.
# ====================================================

const Tiles = preload("res://addons/PWE-Manager/MAP/angelica_tiles.gd")
const Loader = preload("res://addons/PWE-Manager/MAP/angelica_tile_loader.gd")
const FwGfx = preload("res://addons/PWE-Manager/Runtime/fw_gfx.gd")
const STEP_BUDGET_US = 1000
const NEAR = 45.0 # m: diese Figuren sind beim Zeigen der Welt fertig

static var enabled = true # aus: wie früher alles im selben Bild (Vergleich, Prüfstand --figuren=sofort)

var world # world_screen.gd
var debug_events = null # Messung (Tests): Dictionary Bild -> Schritte mit ms (null = aus)
var _jobs = {} # Szene -> Auftrag der Lade-Threads
var _wait = {} # Szene -> [NPC-IDs]: wartet auf den Typ
var _types = {} # Szene -> fertige PackedScene (ihre GFX sind vorbereitet)
var _steps: Array = [] # [Art, Szene, NPC-ID oder Zugabe]
var _icons = {} # NPC-ID -> true: Quest-Symbol fehlt noch
var threaded = false # Lade-Threads da: auch beim Betreten in Schritten bauen
var entering = false # hinter dem Ladebildschirm: entfernte Figuren zurückstellen
var _far: Array = [] # [Szene, NPC-ID]: entfernte Figuren bis zum Zeigen der Welt
var near_count = 0 # beim Betreten sofort gebaute / zurückgestellte Figuren (Ausgabe, Test)
var far_count = 0


func _init(p_world) -> void:
	world = p_world

func want(path: String, id: int) -> void:
	if entering:
		if _distance(id) > NEAR:
			_far.append([path, id])
			far_count += 1
			return
		near_count += 1
	if _types.has(path):
		_steps.append(["figur", path, id])
		return
	if _wait.has(path):
		_wait[path].append(id)
		return
	_wait[path] = [id]
	if world._scenes.has(path):
		_steps.append(["typ", path, 0])
	elif Tiles.threads_ok() and ResourceLoader.exists(path):
		_jobs[path] = Loader.of(world.get_tree()).request(path, _distance(id))
	else:
		_steps.append(["laden", path, 0])

func want_icon(id: int) -> void:
	_icons[id] = true

func busy() -> bool:
	return not (_jobs.is_empty() and _steps.is_empty() and _icons.is_empty() and _far.is_empty())

# Beginn des Betretens (vor den ersten Figuren des Servers)
func enter() -> void:
	threaded = enabled and Tiles.threads_ok()
	entering = threaded

# Beim Betreten: ist alles in der Nähe gebaut und steht (Animation gebacken)?
func near_ready() -> bool:
	if not (_jobs.is_empty() and _steps.is_empty() and _wait.is_empty()):
		return false
	for n in world.npcs.values():
		if is_instance_valid(n) and n.fig != null and n.fig.waiting() and _distance(n.id) <= NEAR:
			return false
	return true

# Die entfernten Figuren zum Laden geben, die nächsten zuerst
func release_far() -> void:
	entering = false
	var far = _far.filter(func(f): return world.npcs.has(f[1]))
	_far = []
	far.sort_custom(func(a, b): return _distance(a[1]) < _distance(b[1]))
	for f in far:
		want(f[0], f[1])

# Warteschlangen in Worten (Prüfstand --verlauf)
func state() -> String:
	var q = []
	for id in _icons.keys().slice(0, 3):
		var n = world.npcs.get(id)
		q.append("%d: %s" % [n.tid, str(world.quest_data._unread(n.tid))] if n != null else "weg")
	return "lädt %d, Schritte %d %s, wartende Typen %d, Quest-Symbole %d (fehlende Quests %s)" % [
		_jobs.size(), _steps.size(), str(_steps.slice(0, 2)), _wait.size(), _icons.size(), "; ".join(q)]

func tick(budget_us: int = STEP_BUDGET_US) -> void:
	for path in _jobs.keys():
		var job = _jobs[path]
		if job.is_done():
			_jobs.erase(path)
			_steps.append(["geladen", path, job])
	var t0 = Time.get_ticks_usec()
	while not _steps.is_empty():
		_step(_steps.pop_front())
		if Time.get_ticks_usec() - t0 > budget_us:
			return
	for id in _icons.keys():
		var n = world.npcs.get(id)
		if n != null and is_instance_valid(n):
			if not world.quest_data.ready_for(n.tid):
				continue # wird gelesen
			var ti = Time.get_ticks_usec()
			world.update_quest_icon(n)
			if debug_events is Dictionary:
				_event("symbol %d %.1f" % [n.tid, (Time.get_ticks_usec() - ti) / 1000.0])
		_icons.erase(id)
		if Time.get_ticks_usec() - t0 > budget_us:
			return

func _step(s: Array) -> void:
	var t0 = Time.get_ticks_usec()
	_do(s)
	if debug_events is Dictionary:
		_event("%s %s %.1f" % [s[0], str(s[1]).get_file().get_basename(), (Time.get_ticks_usec() - t0) / 1000.0])

func _event(what: String) -> void:
	var f = Engine.get_process_frames()
	debug_events[f] = str(debug_events.get(f, "")) + what + " "

func _do(s: Array) -> void:
	var path: String = s[1]
	match s[0]:
		"geladen":
			world.scene_loaded(path, s[2].scene)
			_steps.push_front(["typ", path, s[2]]) # der Auftrag hält die Texturen, bis die GFX vorbereitet sind
		"laden":
			world._scene(path)
			_steps.push_front(["typ", path, 0])
		"typ": # GFX der CoGfx einzeln vorbereiten
			_steps.push_front(["bereit", path, s[2]])
			for p in FwGfx.gfx_paths_of(world._scenes.get(path)):
				_steps.push_front(["gfx", p, 0])
		"gfx":
			world.prepare_gfx(path)
		"bereit":
			if s[2] is Loader.Job:
				s[2].cancel()
			var ids: Array = _wait.get(path, [])
			_wait.erase(path)
			var scene = world._scenes.get(path)
			if scene == null: # nicht umgewandelt: aus der .ecm bauen oder Platzhalter
				for id in ids:
					world.model_from_ecm(id)
				return
			_types[path] = scene
			for id in ids:
				_steps.append(["figur", path, id])
		"figur":
			var n = world.npcs.get(int(s[2]))
			if n != null and is_instance_valid(n) and n.model == null:
				_steps.push_front(["bau", path, int(s[2]), _types[path].instantiate()])
		"bau":
			var n = world.npcs.get(int(s[2]))
			if n != null and is_instance_valid(n) and n.model == null:
				n.set_model(_types[path], float(world.npc_data.info(n.tid)["scale"]), s[3])
				_steps.push_front(["gpu", path, int(s[2])])
			else:
				s[3].free()
		"gpu":
			var n = world.npcs.get(int(s[2]))
			if n != null and is_instance_valid(n):
				n.adopt()

func _distance(id: int) -> float:
	var n = world.npcs.get(id)
	if n == null or world.player == null:
		return 0.0
	return n.position.distance_to(world.player.global_position)

# Welt verlassen: offene Aufträge verwerfen (die Szenen gibt der Lader frei)
func close() -> void:
	for path in _jobs:
		_jobs[path].cancel()
	for s in _steps:
		if s[0] == "bau":
			s[3].free()
		elif s[2] is Loader.Job:
			s[2].cancel()
	_jobs.clear()
	_steps.clear()
	_icons.clear()
	_far.clear()
	_wait.clear()
