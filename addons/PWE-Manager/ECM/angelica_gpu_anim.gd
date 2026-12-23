@tool
extends RefCounted

# ====================================================
# Figuren-Animation auf der GPU (Performance-Fahrplan 4, W5). Godots AnimationPlayer kostete je sichtbarer Figur und Bild
# 15 - 20 µs Prozessor (Abtasten und Anwenden der Spuren, Skelett, Hochladen), auf dem Laptop das Vierfache. Hier backt
# eine Bank je Modell-Typ (Szene) die Aktionen einmal in eine Textur, der Vertex-Shader (angelica_gpu_anim.gdshaderinc)
# häutet selbst; je Figur und Bild rechnet der Prozessor nichts mehr, nur beim Wechsel der Aktion drei Instanz-Werte.
#   Bank      je Modell-Typ: Aktionen über Godots eigenen AnimationPlayer und ein Skelett dieses Typs gebacken (seek,
#             get_bone_global_pose) - genau die Lagen, die Godot zeigen würde. Das macht ein Arbeits-Thread an einem eigenen
#             Gerüst (Skelett und AnimationPlayer): die Aktionen der NPCs (NPC_ACTIONS) gleich, sobald der Typ erscheint, jede
#             andere, wenn sie gebraucht wird; die Uhr übernimmt Fertiges je Bild im Budget. Eine Figur, deren Aktion noch
#             fehlt, bleibt so lange in der vorigen (eine neue unsichtbar) und steigt dann mit der richtigen Zeit ein - der
#             Hauptthread backt nichts mehr (Ruckler beim Laufen, H5; Bank.background aus: sofort, für Tests).
#             Je Bild eine Zeile, je Bind jedes Netzes 3 Texel (Matrix-Zeilen von Knochen-Lage * Bind-Pose), RGBA-Half
#             bzw. RGBA-Float bei großen Verschiebungen; Bilder im Takt der Spur (Animation.step), dazwischen linear.
#             Dazu je Bild die Lagen der Haken-Knochen (keine Spur, z.B. HH_..., und Knochen mit BoneAttachment3D) für
#             den Prozessor (bone_pose, Effekte an Haken).
#   Figure    eine Figur: Netze ohne Godot-Skin (skin / skeleton leer), Materialien als GPU-Varianten der Figur-Shader
#             (#define FIG_GPU), weite AABB; play(Aktion, Blende, Durchläufe) wie AnimationPlayer.play + queue.
#             Haken: Knochen mit BoneAttachment3D (CoGfx, Effekte an der Figur) setzt sync_hooks im Skelett auf die
#             gebackene Lage - nur sie, nur solange die Figur im Bild ist (game/client/anim_view.gd schaltet den Takt).
#   Uhr       eine gemeinsame Zeit aller Figuren (tick, globale Shader-Variable fig_zeit); alle REBASE s zurückgesetzt
#             (float-Genauigkeit), die Starts aller Figuren rücken mit.
# Ohne passendes Material (eigenes vertex(), Effekt-Modelle) oder ohne Skin bleibt eine Figur beim AnimationPlayer (null).
# ====================================================

const INCLUDE = "res://addons/PWE-Manager/ECM/angelica_gpu_anim.gdshaderinc"
const DEFINE = "#define FIG_GPU\n"
const CLOCK = &"fig_zeit"
const REBASE = 2048.0 # s
const REST = "_ruhe" # Ruhelage (wie world_npc.gd ACT_REST): eine Zeile
const MAX_ROWS = 16384
const HALF_LIMIT = 24.0 # m: größere Verschiebungen in RGBA-Float (Half hat dort ~1 cm Stufen)
const AABB_MARGIN = 1.0 # m Rand um die Ruhelage (Aktionen strecken die Figur; Godot kennt die Knochen nicht mehr)
const AABB_GROW = 0.5 # dazu ein Anteil der größten Seite
const FALLBACK_FPS = 30.0
const META = &"gpu_figur" # am Modell: seine Figure
const END_EPS = 0.0001 # s: letztes Bild einer Aktion knapp vor ihrem Ende abgetastet
# Aktionen der NPCs und Monster (world_npc.gd, configs\actions_npc.txt): im Hintergrund vorgebacken, sobald ein Modell-Typ
# erscheint - sonst müsste die Figur beim ersten Abspielen erst darauf warten
const NPC_ACTIONS = ["站立", "动作", "行走", "奔跑", "休闲", "休闲1", "战斗站立", "普通攻击1", "普通攻击2", "攻击1", "攻击",
	"受伤1", "受伤2", "受伤3", "死亡"]
const DRAIN_BUDGET_US = 1500 # je Bild höchstens so lange fertig Gebackenes übernehmen
const JOB_RANK = {"站立": 0, "动作": 0, "行走": 1, "奔跑": 1, "休闲": 1, "休闲1": 1, "战斗站立": 1} # sonst 3 (Kampf, Tod)

static var enabled = true # aus: alle Figuren beim AnimationPlayer (Vergleich, Prüfstand)
static var _globals_ok = false
static var _clock: Node = null
static var _banks = {} # Schlüssel (Szene / Pfad) -> Bank


# ====================================================
# UHR
# ====================================================
static func ensure_globals() -> void:
	if _globals_ok:
		return
	_globals_ok = true
	if not ProjectSettings.has_setting("shader_globals/" + CLOCK):
		RenderingServer.global_shader_parameter_add(CLOCK, RenderingServer.GLOBAL_VAR_TYPE_FLOAT, 0.0)

# Uhr ein Bild weiter (Knoten FigurenUhr je Baum; von Hand in Tests mit Uhr.manual)
static func tick(delta: float) -> void:
	Uhr.tick(delta)

# Uhr auf eine Zeit setzen (Tests)
static func set_now(t: float) -> void:
	Uhr.now = t
	RenderingServer.global_shader_parameter_set(CLOCK, t)

static func _ensure_clock(tree: SceneTree) -> void:
	if is_instance_valid(_clock) or tree == null:
		return
	_clock = _Clock.new()
	_clock.name = "FigurenUhr"
	tree.root.add_child.call_deferred(_clock)

# gemeinsame Zeit (innere Klassen sehen nur Konstanten und Klassen der Datei, deshalb hier)
class Uhr:
	static var now = 0.0 # s seit dem letzten Zurücksetzen
	static var manual = false # nur von Hand (tick / set_now, Tests)
	static var figures: Array = [] # WeakRef auf Figure (Zurücksetzen der Uhr)
	static var baking: Array = [] # Banken mit offenem Vorbacken (drain je Bild im Budget)
	static var drain_us = 0 # Hauptthread-Zeit für das Übernehmen (Messung)
	# EIN Arbeits-Thread für alle Banken: Transform3D-Werte legt Godot in einem gemeinsamen, gesperrten Speicher an - mehrere
	# Threads mit GDScript-Lagen-Rechnung waren je 30- bis 100-mal langsamer als einer. Aufträge [Rang, Nummer, Bank, Aktion,
	# Animation]
	# nach Rang (JOB_RANK: zuerst das Stehen aller Typen) und Reihenfolge; wartet eine Figur auf eine Aktion, kommt sie vor.
	static var jobs: Array = []
	static var mutex = Mutex.new()
	static var worker_on = false # (mutex)
	static var cancel = false
	static var task = -1
	static var seq = 0

	static func add_job(rank: int, bank, act: String, anim: Animation) -> void:
		mutex.lock()
		seq += 1
		jobs.append([rank, seq, bank, act, anim])
		mutex.unlock()
		kick()

	# Auftrag einer Aktion nach vorn (eine Figur wartet auf sie)
	static func bump(bank, act: String) -> void:
		mutex.lock()
		for j in jobs:
			if j[2] == bank and j[3] == act:
				j[0] = -1
		mutex.unlock()

	# Arbeits-Thread starten, falls Aufträge da sind und er nicht läuft
	static func kick() -> void:
		mutex.lock()
		var start = not worker_on and not jobs.is_empty() and not cancel
		if start:
			worker_on = true
		mutex.unlock()
		if start:
			if task >= 0:
				WorkerThreadPool.wait_for_task_completion(task) # der vorige ist fertig (worker_on war aus)
			task = WorkerThreadPool.add_task(_work, false, "Figuren-Aktionen backen")

	static func _work() -> void:
		while true:
			mutex.lock()
			if jobs.is_empty() or cancel:
				worker_on = false
				mutex.unlock()
				return
			var best = 0
			for i in jobs.size():
				if jobs[i][0] < jobs[best][0] or (jobs[i][0] == jobs[best][0] and jobs[i][1] < jobs[best][1]):
					best = i
			var j = jobs[best]
			jobs.remove_at(best)
			mutex.unlock()
			j[2].work(j[3], j[4])

	# fertig Gebackenes übernehmen, je Bild höchstens DRAIN_BUDGET_US
	static func drain_some() -> void:
		if baking.is_empty():
			return
		var t0 = Time.get_ticks_usec()
		var keep = []
		for b in baking:
			if Time.get_ticks_usec() - t0 > DRAIN_BUDGET_US or not b.drain():
				keep.append(b)
		baking = keep
		drain_us += Time.get_ticks_usec() - t0
		kick()

	# Arbeits-Thread anhalten und abwarten, offene Aufträge verwerfen
	static func stop_all() -> void:
		mutex.lock()
		cancel = true
		mutex.unlock()
		if task >= 0:
			WorkerThreadPool.wait_for_task_completion(task)
			task = -1
		mutex.lock()
		jobs.clear()
		worker_on = false
		cancel = false
		mutex.unlock()
		for b in baking:
			b.stop()
		baking = []

	static func tick(delta: float) -> void:
		now += delta
		if now >= REBASE:
			now -= REBASE
			var alive = []
			for w in figures:
				var f = w.get_ref()
				if f != null and f.valid():
					f.rebase(REBASE)
					alive.append(w)
			figures = alive
		RenderingServer.global_shader_parameter_set(CLOCK, now)

class _Clock extends Node:
	func _init() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS
		process_priority = -1000
	func _process(delta: float) -> void:
		if not Uhr.manual:
			Uhr.tick(delta)
		Uhr.drain_some()
	func _exit_tree() -> void:
		Uhr.stop_all() # Programmende: keine Arbeits-Threads mehr offen


# ====================================================
# FIGUR AUF DIE GPU
# ====================================================
# model: instanziertes Modell (Skeleton3D, Netze mit Skin, AnimationPlayer), schon im Baum; key: Modell-Typ (PackedScene
# oder Pfad, gleiche Szene = gleiche Bank) -> Figure oder null (bleibt beim AnimationPlayer)
# prebake: Aktionen, die im Hintergrund vorgebacken werden (nur mit einer PackedScene als key)
static func adopt(model: Node3D, key, prebake: Array = NPC_ACTIONS) -> Figure:
	if not enabled or model == null or not model.is_inside_tree() or Engine.is_editor_hint():
		return null
	var sk = model.get_node_or_null("Skeleton3D") as Skeleton3D
	var ap = model.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if sk == null or ap == null:
		return null
	var meshes = _skinned(sk)
	if meshes.is_empty():
		return null
	ensure_globals()
	var bank: Bank = _banks.get(key)
	if bank == null:
		bank = Bank.new()
		if not bank.setup(model, sk, ap, meshes):
			_banks[key] = Bank.new() # ungeeignet: merken (setup ohne Erfolg = leer)
			return null
		_banks[key] = bank
		if not prebake.is_empty():
			bank.prebake(prebake, sk, ap)
	elif not bank.ok:
		return null
	if bank.meshes.size() != meshes.size():
		return null
	var f = Figure.new()
	if not f.setup(bank, model, sk, ap, meshes):
		return null
	Uhr.figures.append(weakref(f))
	model.set_meta(META, f)
	_ensure_clock(model.get_tree())
	f.hook_node()
	return f

# Netze mit Skin am Skelett (in fester Reihenfolge)
static func _skinned(sk: Skeleton3D) -> Array:
	var out = []
	for c in sk.get_children():
		if c is MeshInstance3D and c.mesh != null and c.skin != null:
			out.append(c)
	return out

# GPU-Variante eines Figur-Shaders (ohne eigenes vertex()) oder null
static func variant(sh: Shader) -> Shader:
	return Bank.variant(sh)

# Varianten aller Modell-Shader des Plugins vorab (Ladebildschirm): die erste Figur mit einem Shader, den noch keine hatte,
# kostete sonst im Spiel bis 7 ms -> Anzahl
static func warm_variants() -> int:
	var dir = "res://addons/PWE-Manager/ECM"
	var n = 0
	for f in ResourceLoader.list_directory(dir):
		if f.get_extension() == "gdshader" and Bank.variant(load(dir.path_join(f))) != null:
			n += 1
	return n

# GPU-Figur eines Modells (Meta, adopt) oder null
static func figure_of(model: Node) -> Figure:
	# has_meta zuerst: get_meta mit Standard null meldet bei fehlendem Meta einen Fehler
	return model.get_meta(META) if is_instance_valid(model) and model.has_meta(META) else null

# Lage eines Knochens jetzt wie Skeleton3D.get_bone_global_pose - bei GPU-Figuren aus der Bank (das Skelett steht still)
static func bone_pose(model: Node, sk: Skeleton3D, bone: int) -> Transform3D:
	var f = figure_of(model)
	return f.bone_pose(bone) if f != null else sk.get_bone_global_pose(bone)

# Orte mehrerer Knochen jetzt (Skelett-Raum) wie bone_pose(...).origin, für Haken ohne ihre Drehung zu rechnen (je Bild:
# Blitz-Endpunkte, Runtime/fw_gfx_slot.gd)
static func bone_origins(model: Node, sk: Skeleton3D, bones: PackedInt32Array) -> PackedVector3Array:
	var f = figure_of(model)
	if f != null:
		return f.bone_origins(bones)
	var out = PackedVector3Array()
	for b in bones:
		out.append(sk.get_bone_global_pose(b).origin)
	return out

# Diesem Knochen folgt jetzt etwas (BoneAttachment3D, Effekt am Haken über den Effekt-Manager): bei GPU-Figuren das
# Skelett an dieser Stelle mitführen (Figure.sync_hooks)
static func follow(model: Node, bone: int) -> void:
	var f = figure_of(model)
	if f != null:
		f.follow(bone)

# -> {figures: GPU-Figuren, banks: Modell-Typen, rows: gebackene Zeilen, vram: Bytes, bake_ms / sync: im Hauptthread
# gebacken (ms / Aktionen), worker_ms: im Hintergrund, readbacks: Texturen von der Grafikkarte zurückgelesen, baking: Banken
# mit laufendem Backen}
static func stats() -> Dictionary:
	var n = 0
	for w in Uhr.figures:
		var f = w.get_ref()
		if f != null and f.valid():
			n += 1
	var d = {"figures": n, "banks": 0, "rows": 0, "vram": 0, "bake_ms": 0.0, "sync": 0, "readbacks": 0, "worker_ms": 0.0,
		"baking": Uhr.baking.size(), "drain_ms": Uhr.drain_us / 1000.0}
	for k in _banks:
		var b: Bank = _banks[k]
		if b.ok:
			d["banks"] += 1
			d["rows"] += b.rows
			d["vram"] += b.vram()
			d["bake_ms"] += b.bake_ms
			d["sync"] += b.sync_bakes
			d["readbacks"] += b.readbacks
			d["worker_ms"] += b.worker_ms
	return d

# Bank eines Modell-Typs (für Tests / Messung), null ohne
static func bank_of(key) -> Bank:
	return _banks.get(key)

# Banken freigeben (Welt verlassen; world_screen.gd), laufendes Vorbacken abbrechen
static func clear_banks() -> void:
	Uhr.stop_all()
	_banks.clear()


# ====================================================
# BANK (je Modell-Typ)
# ====================================================
class Bank extends RefCounted:
	static var _variants = {} # Figur-Shader -> GPU-Variante
	static var oversample = 2 # Zeilen je Schlüssel der Spur (zwischen den Schlüsseln dreht Godot die Knochen, der Shader mischt Matrizen)
	static var force_float = false # Prüfstand: immer RGBA-Float
	static var background = true # aus: fehlende Aktionen sofort im Hauptthread backen (Tests)
	static var _uniforms = {} # Shader -> [Uniform-Namen] (material)
	const WAIT = [-1] # ensure: die Aktion kommt aus dem Arbeits-Thread

	static func variant(sh: Shader) -> Shader:
		if sh == null:
			return null
		if _variants.has(sh):
			return _variants[sh]
		var code = sh.code
		var v: Shader = null
		if DEFINE in code:
			v = sh
		elif not "void vertex()" in code and "res://addons/PWE-Manager/ECM/angelica_" in code:
			var at = code.find("\n#") + 1 # vor die erste Präprozessor-Zeile (wie sneak_fade.gd)
			if at > 0:
				v = Shader.new()
				v.code = code.substr(0, at) + DEFINE + "#include \"" + INCLUDE + "\"\n" + code.substr(at)
		_variants[sh] = v
		return v

	var ok = false
	var meshes = [] # [{binds: [[Knochen, Bind-Pose]], base: erste Spalte, path: NodePath ab Skelett}]
	var cols = 0 # Binds aller Netze
	var actions = {} # Name -> [erste Zeile, K, Länge s] (gebacken)
	var names = {} # alle Aktionen des Typs -> Länge s
	var hooks = PackedInt32Array() # Knochen mit Lage für den Prozessor
	var hook_index = {} # Knochen -> Spalte in _hook_data
	var tex: ImageTexture
	var rows = 0
	var bake_ms = 0.0
	var img: Image # alle gebackenen Zeilen (RGBA-Half, bei großen Verschiebungen RGBA-Float)
	var _hook_data = PackedFloat32Array() # rows * hooks * 12
	var _bones = PackedInt32Array() # Knochen der Binds (je Zeile einmal gelesen)
	var _bound = {} # Knochen -> [Spalte, Bind-Pose invertiert] (Lage aus der Textur, wenn er kein Haken ist)
	var _mats = {} # [Material, Netz] -> GPU-Material
	var aabb = AABB()
	var sync_bakes = 0 # Aktionen im Hauptthread gebacken (nur ohne background)
	var _waiting = {} # Aktion -> [WeakRef Figure], die auf sie warten
	var readbacks = 0 # Textur von der Grafikkarte zurückgelesen
	var worker_ms = 0.0 # im Hintergrund gebacken
	var _jobs_left = 0 # Aufträge im Arbeits-Thread, deren Ergebnis noch fehlt
	var _pending = {} # Aktion -> true: kommt noch aus dem Arbeits-Thread
	var _rig: Node # Gerüst des Arbeits-Threads (dort angelegt, im Hauptthread freigegeben, wenn kein Auftrag mehr offen ist)
	var _bone_names = PackedStringArray() # Knochen für das Gerüst
	var _rests: Array[Transform3D] = []
	var _order = PackedInt32Array() # alle Knochen, Eltern vor Kindern
	var _need = PackedInt32Array() # Knochen der Binds und Haken
	var _parent = PackedInt32Array()
	var _results = [] # fertig abgetastet, noch nicht übernommen (Uhr.mutex)

	func setup(model: Node3D, sk: Skeleton3D, ap: AnimationPlayer, mis: Array) -> bool:
		for mi in mis:
			var m: MeshInstance3D = mi
			if not m.transform.is_equal_approx(Transform3D.IDENTITY):
				return false
			var skin: Skin = m.skin
			var binds = []
			for i in skin.get_bind_count():
				var b = skin.get_bind_bone(i)
				if b < 0:
					b = sk.find_bone(skin.get_bind_name(i))
				if b < 0:
					return false
				binds.append([b, skin.get_bind_pose(i)])
			meshes.append({"binds": binds, "base": cols})
			for i in binds.size():
				var bd = binds[i]
				if not bd[0] in _bones:
					_bones.append(bd[0])
				if not _bound.has(bd[0]):
					_bound[bd[0]] = [cols + i, (bd[1] as Transform3D).affine_inverse()]
			cols += binds.size()
			for s in m.mesh.get_surface_count():
				var mat = m.get_active_material(s)
				if not (mat is ShaderMaterial) or variant((mat as ShaderMaterial).shader) == null:
					return false
			aabb = m.get_aabb() if aabb.size == Vector3.ZERO else aabb.merge(m.get_aabb())
		if cols == 0 or cols * 3 > 16384:
			return false
		aabb = aabb.grow(AABB_MARGIN + AABB_GROW * aabb.get_longest_axis_size())
		# Haken: Knochen ohne Spur in den Aktionen (Hooks des Skeletts) und Knochen mit BoneAttachment3D
		var tracked = {}
		for n in ap.get_animation_list():
			var a = ap.get_animation(n)
			names[n] = a.length
			for t in a.get_track_count():
				var b = sk.find_bone(a.track_get_path(t).get_concatenated_subnames())
				if b >= 0:
					tracked[b] = true
		for b in sk.get_bone_count():
			if not tracked.has(b) and sk.get_bone_parent(b) >= 0:
				_add_hook(b)
		for c in model.find_children("*", "BoneAttachment3D", true, false):
			var b = sk.find_bone((c as BoneAttachment3D).bone_name)
			if b >= 0:
				_add_hook(b)
		names[REST] = 1.0
		_parent.resize(sk.get_bone_count())
		var kids = {}
		for b in sk.get_bone_count():
			_parent[b] = sk.get_bone_parent(b)
			_bone_names.append(sk.get_bone_name(b))
			_rests.append(sk.get_bone_rest(b))
			if _parent[b] >= 0:
				if not kids.has(_parent[b]):
					kids[_parent[b]] = []
				kids[_parent[b]].append(b)
		var stack = []
		for b in sk.get_bone_count():
			if _parent[b] < 0:
				stack.append(b)
		while not stack.is_empty():
			var b = stack.pop_back()
			_order.append(b)
			for c in kids.get(b, []):
				stack.append(c)
		if _order.size() != sk.get_bone_count():
			return false # Kreis im Skelett
		_need = _bones.duplicate()
		for b in hooks:
			if not b in _need:
				_need.append(b)
		tex = ImageTexture.new()
		ok = true
		return true

	func _add_hook(b: int) -> void:
		if not hook_index.has(b):
			hook_index[b] = hooks.size()
			hooks.append(b)

	func has(act: String) -> bool:
		return names.has(act)

	func length(act: String) -> float:
		return float(names.get(act, 0.0))

	# Zeilen einer Aktion -> [erste Zeile, K, Länge], [] (zu groß / fehlt) oder WAIT: sie kommt aus dem Arbeits-Thread, dann
	# ruft _append Figure.upgrade
	func ensure(act: String, sk: Skeleton3D, ap: AnimationPlayer, fig: Figure = null) -> Array:
		if actions.has(act):
			return actions[act]
		if not names.has(act):
			return []
		drain()
		if actions.has(act):
			return actions[act]
		if background:
			if not _pending.has(act):
				_request(act, ap, -1)
			else:
				Uhr.bump(self, act)
			_wait(act, fig)
			return WAIT
		var t0 = Time.get_ticks_usec()
		var was_active = ap.active
		var r = _sample(act, sk, ap)
		ap.active = was_active
		bake_ms += (Time.get_ticks_usec() - t0) / 1000.0
		sync_bakes += 1
		_append([r])
		return actions.get(act, [])

	func _wait(act: String, fig: Figure) -> void:
		if fig == null:
			return
		if not _waiting.has(act):
			_waiting[act] = []
		_waiting[act].append(weakref(fig))

	# Lagen einer Aktion abtasten (auch im Arbeits-Thread an einer eigenen Kopie des Modells): Godots eigener Weg -
	# Ruhelage, dann die Aktion an jeder Zeit anwenden und die Lagen lesen. Ändert nichts Geteiltes (Aktionen, Bank).
	# -> {name, n Zeilen, length, data (Binds), hooks (Haken), big (größte Verschiebung)}
	func _sample(act: String, sk: Skeleton3D, ap: AnimationPlayer) -> Dictionary:
		var times = PackedFloat32Array()
		var length = 1.0
		var anim: Animation = null
		if act != REST:
			anim = ap.get_animation(act)
			length = maxf(anim.length, 0.001)
			var fps = 1.0 / anim.step if anim.step > 0.0001 else FALLBACK_FPS
			var k = maxi(1, int(round(length * fps)) * oversample)
			for i in k + 1:
				# das letzte Bild knapp vor dem Ende: eine Schleife springt bei der Länge schon auf den Anfang
				times.append(minf(length * i / k, length - END_EPS) if k > 0 and i == k else length * i / k)
		else:
			times.append(0.0)
		# eigene Kopien der Bank-Daten: lesen mehrere Arbeits-Threads dieselben Arrays, zählen sie deren Verweise atomar mit -
		# 8 Threads waren so je 30-mal langsamer als einer
		var order = _order.duplicate()
		var parent = _parent.duplicate()
		var need = _need.duplicate()
		var hk = hooks.duplicate()
		var bind_bone = PackedInt32Array()
		var bind_pose: Array[Transform3D] = []
		for m in meshes:
			for bd in m["binds"]:
				bind_bone.append(int(bd[0]))
				bind_pose.append(bd[1])
		var nb = hk.size()
		var nc = bind_bone.size()
		var n = times.size()
		var data = PackedFloat32Array()
		data.resize(n * nc * 12)
		var hd = PackedFloat32Array()
		hd.resize(n * nb * 12)
		ap.active = true
		sk.reset_bone_poses()
		if anim != null:
			ap.play(act, 0.0)
		var big = 0.0
		var o = 0
		var h = 0
		var gp: Array[Transform3D] = []
		gp.resize(parent.size())
		var in_tree = sk.is_inside_tree()
		for i in n:
			if anim != null:
				ap.seek(times[i], true)
			if in_tree: # im Baum rechnet das Skelett nur die gefragten Knochen (schneller)
				for b in need:
					gp[b] = sk.get_bone_global_pose(b)
			else: # Gerüst außerhalb des Baums: get_bone_global_pose lieferte dort nach dem ersten Abtasten veraltete
				for b in order: # Lagen - selbst aus den Einzellagen, Eltern zuerst
					var par = parent[b]
					gp[b] = gp[par] * sk.get_bone_pose(b) if par >= 0 else sk.get_bone_pose(b)
			for c in nc:
				var x: Transform3D = gp[bind_bone[c]] * bind_pose[c]
				_put(data, o, x)
				big = maxf(big, maxf(absf(x.origin.x), maxf(absf(x.origin.y), absf(x.origin.z))))
				o += 12
			for b in hk:
				_put(hd, h, gp[b])
				h += 12
		if anim != null:
			ap.stop()
		sk.reset_bone_poses()
		return {"name": act, "n": n, "length": length, "data": data, "hooks": hd, "big": big}

	# Abgetastete Aktionen anhängen (Hauptthread): eine neue Textur für alle zusammen
	func _append(results: Array) -> void:
		var add_rows = 0
		var take = []
		for r in results:
			if actions.has(r["name"]):
				_pending.erase(r["name"])
				continue
			if rows + add_rows + int(r["n"]) > MAX_ROWS:
				_too_big(r["name"])
				continue
			take.append(r)
			add_rows += int(r["n"])
		if take.is_empty():
			return
		_image()
		var big = 0.0
		var data = PackedFloat32Array()
		for r in take:
			data.append_array(r["data"])
			big = maxf(big, float(r["big"]))
		var add = Image.create_from_data(cols * 3, add_rows, false, Image.FORMAT_RGBAF, data.to_byte_array())
		if (big > HALF_LIMIT or force_float) and (img == null or img.get_format() != Image.FORMAT_RGBAF):
			if img != null:
				img.convert(Image.FORMAT_RGBAF)
		elif img == null or img.get_format() == Image.FORMAT_RGBAH:
			add.convert(Image.FORMAT_RGBAH)
		var all = Image.create_empty(cols * 3, rows + add_rows, false, add.get_format())
		if img != null:
			all.blit_rect(img, Rect2i(0, 0, cols * 3, rows), Vector2i.ZERO)
		all.blit_rect(add, Rect2i(0, 0, cols * 3, add_rows), Vector2i(0, rows))
		img = all
		var done = []
		for r in take:
			_hook_data.append_array(r["hooks"])
			var e = [rows, int(r["n"]) - 1, float(r["length"])]
			actions[r["name"]] = e
			_pending.erase(r["name"])
			done.append(r["name"])
			rows += int(r["n"])
		tex.set_image(img)
		for act in done: # Figuren, die auf die Aktion warten, spielen sie jetzt
			for w in _waiting.get(act, []):
				var f = w.get_ref()
				if f != null and f.valid():
					f.upgrade(act, actions[act])
			_waiting.erase(act)

	# Aktion passt nicht mehr in die Textur: es gibt sie nicht mehr, wartende Figuren stehen in der Ruhelage
	func _too_big(act: String) -> void:
		_pending.erase(act)
		names.erase(act)
		var ws: Array = _waiting.get(act, [])
		_waiting.erase(act)
		for w in ws:
			var f = w.get_ref()
			if f != null and f.valid() and act != REST:
				f.play(REST)

	# ----- Backen im Hintergrund (ein Arbeits-Thread für alle, Uhr.jobs) -----
	# Aktionen names_wanted (die es gibt und die noch fehlen) als Aufträge; fertige übernimmt drain (Uhr, ensure)
	func prebake(names_wanted: Array, _sk: Skeleton3D, ap: AnimationPlayer) -> void:
		for n in names_wanted:
			if names.has(n) and not actions.has(n) and not _pending.has(n) and n != REST:
				_request(n, ap, JOB_RANK.get(n, 3))

	func _request(act: String, ap: AnimationPlayer, rank: int) -> void:
		_pending[act] = true
		_jobs_left += 1
		if not self in Uhr.baking:
			Uhr.baking.append(self)
		Uhr.add_job(rank, self, act, ap.get_animation(act) if act != REST else null)

	# Gerüst: eigenes Skelett (nur die Knochen, ohne Netze, Haken-Effekte, Skripte) und eigener AnimationPlayer. Er spielt
	# KOPIEN der Aktionen (work): die geteilten ändert der Hauptthread, z.B. loop_mode in world_npc.gd - das setzte den
	# Zwischenspeicher des Players im Arbeits-Thread zurück: Absturz
	func _make_rig() -> Node:
		var root = Node.new()
		var s = Skeleton3D.new()
		s.name = "Skeleton3D"
		for n in _bone_names:
			s.add_bone(n)
		for b in _bone_names.size():
			if _parent[b] >= 0:
				s.set_bone_parent(b, _parent[b])
			s.set_bone_rest(b, _rests[b])
		s.reset_bone_poses()
		root.add_child(s)
		var p = AnimationPlayer.new()
		p.name = "AnimationPlayer"
		root.add_child(p)
		return root

	# ein Auftrag (Arbeits-Thread): Aktion am Gerüst abtasten (anim null: Ruhelage). Auch das Kopieren der Aktion läuft hier (je
	# 1 - 4 ms, ein Modell-Typ hat bis zu 15); gelesen wird die geteilte Aktion nur
	func work(act: String, anim: Animation) -> void:
		var t0 = Time.get_ticks_usec()
		if _rig == null:
			_rig = _make_rig()
		var p = _rig.get_node("AnimationPlayer") as AnimationPlayer
		if anim != null:
			var lib = AnimationLibrary.new()
			lib.add_animation(act.get_slice("/", 1) if "/" in act else act, anim.duplicate())
			p.add_animation_library(act.get_slice("/", 0) if "/" in act else "", lib)
		var r = _sample(act, _rig.get_node("Skeleton3D") as Skeleton3D, p)
		for l in p.get_animation_library_list():
			p.remove_animation_library(l)
		r["us"] = Time.get_ticks_usec() - t0
		Uhr.mutex.lock()
		_results.append(r)
		Uhr.mutex.unlock()

	# Fertige Ergebnisse übernehmen (Hauptthread) -> true, wenn alle Aufträge dieser Bank da und übernommen sind
	func drain() -> bool:
		if _jobs_left <= 0:
			return true
		Uhr.mutex.lock()
		var rs = _results
		_results = []
		Uhr.mutex.unlock()
		if rs.is_empty():
			return false
		for r in rs:
			worker_ms += float(r.get("us", 0)) / 1000.0
		_jobs_left -= rs.size()
		_append(rs)
		if _jobs_left > 0:
			return false
		_free_rig()
		if DisplayServer.get_name() != "headless": # ohne Grafik (Tests, headless) gibt es nichts zurückzulesen
			img = null # die Textur ist auf der Grafikkarte; braucht es sie später (neue Aktion, Knochen-Lage), _image()
		return true

	# Alle gebackenen Zeilen im Arbeitsspeicher (nach dem Vorbacken freigegeben, dann von der Grafikkarte zurückgelesen)
	func _image() -> Image:
		if img == null and rows > 0:
			img = tex.get_image()
			readbacks += 1
		return img

	# Backen verworfen (Uhr.stop_all, der Arbeits-Thread steht schon)
	func stop() -> void:
		_free_rig()
		_results = []
		_waiting.clear()
		_pending.clear()
		_jobs_left = 0

	func _free_rig() -> void:
		if _rig != null:
			_rig.free()
			_rig = null

	static func _put(d: PackedFloat32Array, o: int, x: Transform3D) -> void:
		var b = x.basis
		d[o] = b.x.x
		d[o + 1] = b.y.x
		d[o + 2] = b.z.x
		d[o + 3] = x.origin.x
		d[o + 4] = b.x.y
		d[o + 5] = b.y.y
		d[o + 6] = b.z.y
		d[o + 7] = x.origin.y
		d[o + 8] = b.x.z
		d[o + 9] = b.y.z
		d[o + 10] = b.z.z
		d[o + 11] = x.origin.z

	static func _xform(d: PackedFloat32Array, o: int) -> Transform3D:
		return Transform3D(Vector3(d[o], d[o + 4], d[o + 8]), Vector3(d[o + 1], d[o + 5], d[o + 9]),
			Vector3(d[o + 2], d[o + 6], d[o + 10]), Vector3(d[o + 3], d[o + 7], d[o + 11]))

	# Lage eines Knochens in Zeile p (mit Bruchteil): Haken aus ihrer Tabelle, Knochen eines Binds aus der Textur, sonst null
	func pose_of(b: int, p: float, last: int) -> Variant:
		if hook_index.has(b):
			return hook_pose(b, p, last)
		if not _bound.has(b) or _image() == null:
			return null
		var y0 = int(floor(p))
		var k = p - y0
		var col = int(_bound[b][0]) * 3
		var x = _texel_xform(col, y0)
		if k > 0.0001:
			x = x.interpolate_with(_texel_xform(col, mini(y0 + 1, last)), k)
		return x * (_bound[b][1] as Transform3D)

	func _texel_xform(col: int, y: int) -> Transform3D:
		var r0 = img.get_pixel(col, y)
		var r1 = img.get_pixel(col + 1, y)
		var r2 = img.get_pixel(col + 2, y)
		return Transform3D(Vector3(r0.r, r1.r, r2.r), Vector3(r0.g, r1.g, r2.g), Vector3(r0.b, r1.b, r2.b), Vector3(r0.a, r1.a, r2.a))

	# Lage eines Haken-Knochens in Zeile p (mit Bruchteil) bzw. null
	func hook_pose(b: int, p: float, last: int) -> Variant:
		if not hook_index.has(b):
			return null
		var nb = hooks.size()
		var y0 = int(floor(p))
		var k = p - y0
		var x0 = _xform(_hook_data, (y0 * nb + int(hook_index[b])) * 12)
		if k < 0.0001:
			return x0
		var x1 = _xform(_hook_data, (mini(y0 + 1, last) * nb + int(hook_index[b])) * 12)
		return x0.interpolate_with(x1, k)

	# Ort eines Haken-Knochens (hook_index) in den Zeilen y0 und y1, dazwischen k
	func hook_origin(b: int, y0: int, y1: int, k: float) -> Vector3:
		var nb = hooks.size()
		var i = int(hook_index[b])
		var o = (y0 * nb + i) * 12
		var v = Vector3(_hook_data[o + 3], _hook_data[o + 7], _hook_data[o + 11])
		if k < 0.0001:
			return v
		o = (y1 * nb + i) * 12
		return v.lerp(Vector3(_hook_data[o + 3], _hook_data[o + 7], _hook_data[o + 11]), k)

	# Von Hand kopiert statt duplicate(): das fragt je Material den Renderer nach den Uniforms und wartet dafür auf den
	# Render-Thread (~1 ms je Material); hier einmal je Shader
	func material(src: Material, mesh: int) -> ShaderMaterial:
		var key = [src, mesh]
		if _mats.has(key):
			return _mats[key]
		var from = src as ShaderMaterial
		if not _uniforms.has(from.shader):
			_uniforms[from.shader] = from.shader.get_shader_uniform_list().map(func(u): return u["name"])
		var m = ShaderMaterial.new()
		m.shader = variant(from.shader)
		for u in _uniforms[from.shader]:
			var v = from.get_shader_parameter(u)
			if v != null:
				m.set_shader_parameter(u, v)
		m.render_priority = from.render_priority
		m.next_pass = from.next_pass
		for k in from.get_meta_list():
			m.set_meta(k, from.get_meta(k))
		m.set_shader_parameter("fig_bones", tex)
		m.set_shader_parameter("fig_base", int(meshes[mesh]["base"]))
		_mats[key] = m
		return m

	# Grafikspeicher der Textur / Arbeitsspeicher (Zeilen für neue Aktionen, Haken) in Bytes
	func vram() -> int:
		return rows * cols * 3 * (16 if _float_fmt() else 8)

	func ram() -> int:
		return (img.get_data_size() if img != null else 0) + _hook_data.size() * 4

	func _float_fmt() -> bool:
		return tex != null and tex.get_format() == Image.FORMAT_RGBAF


# ====================================================
# FIGUR
# ====================================================
class Figure extends RefCounted:
	var bank: Bank
	var model: Node3D
	var sk: Skeleton3D
	var ap: AnimationPlayer
	var mis = []
	var current = ""
	var _a = Vector4(0, 0, 1, 0) # erste Zeile, K, Länge, Start
	var _b = Vector4(0, 0, 1, 0)
	var _c = Vector4(0, 0, 0, 0) # Durchläufe a, b, Blende Start, Dauer
	var _follow = PackedInt32Array() # Knochen mit BoneAttachment3D (sync_hooks)
	var _hook_node: Node = null
	var _wish = [] # [Aktion, Durchläufe, Blende, Start (Uhr)]: gewählt, der Arbeits-Thread backt sie noch
	var _hidden = [] # Netze, die bis zur ersten Aktion unsichtbar sind

	func setup(p_bank: Bank, p_model: Node3D, p_sk: Skeleton3D, p_ap: AnimationPlayer, meshes: Array) -> bool:
		bank = p_bank
		model = p_model
		sk = p_sk
		ap = p_ap
		for i in meshes.size():
			var mi: MeshInstance3D = meshes[i]
			for s in mi.mesh.get_surface_count():
				mi.set_surface_override_material(s, bank.material(mi.get_active_material(s), i))
			mi.skin = null
			mi.skeleton = NodePath()
			mi.custom_aabb = bank.aabb
			mis.append(mi)
		ap.stop()
		ap.active = false
		ap.process_mode = Node.PROCESS_MODE_DISABLED
		for c in model.find_children("*", "BoneAttachment3D", true, false):
			var b = sk.find_bone((c as BoneAttachment3D).bone_name)
			if b >= 0 and not b in _follow:
				_follow.append(b)
		return true

	func valid() -> bool:
		return is_instance_valid(model)

	# noch unsichtbar, weil ihre erste Aktion gebacken wird?
	func waiting() -> bool:
		return not _hidden.is_empty()

	func has(act: String) -> bool:
		return bank.has(act)

	func length(act: String) -> float:
		return bank.length(act)

	# wie AnimationPlayer.play(act, blend) + (loops - 1) x queue(act); loops <= 0: endlos; offset: s schon gelaufen
	func play(act: String, blend: float = 0.0, loops: int = -1, offset: float = 0.0) -> bool:
		var e = bank.ensure(act, sk, ap, self)
		if e.is_empty():
			return false
		if e == Bank.WAIT: # bis sie da ist, die vorige weiter; eine neue Figur hat noch keine Lage: unsichtbar
			_wish = [act, loops, blend, Uhr.now - offset]
			if current == "" and _hidden.is_empty():
				for mi in mis:
					if mi.visible:
						mi.visible = false
						_hidden.append(mi)
			return true
		_start(act, e, blend, loops, Uhr.now - offset)
		return true

	func _start(act: String, e: Array, blend: float, loops: int, t: float) -> void:
		_wish = []
		for mi in _hidden:
			if is_instance_valid(mi):
				mi.visible = true
		_hidden = []
		if blend > 0.0 and current != "":
			_b = _a
			_c = Vector4(0.0, _c.x, Uhr.now, blend)
		else:
			_c = Vector4(0.0, 0.0, 0.0, 0.0)
		_a = Vector4(e[0], e[1], e[2], t)
		_c.x = float(maxi(loops, 0))
		current = act
		_push()

	# Aktion ist jetzt gebacken: spielen, als hätte sie zur gewünschten Zeit begonnen
	func upgrade(act: String, e: Array) -> void:
		if not _wish.is_empty() and _wish[0] == act:
			_start(act, e, _wish[2], _wish[1], _wish[3])

	# gewählte Aktion (auch wenn sie noch gebacken wird)
	func chosen() -> String:
		return _wish[0] if not _wish.is_empty() else current

	# läuft act noch (endlos immer; n Durchläufe bis zum Ende)?
	func is_playing(act: String = "") -> bool:
		if not _wish.is_empty():
			return (act == "" or act == _wish[0]) and (_wish[1] <= 0 or Uhr.now - _wish[3] < bank.length(_wish[0]) * _wish[1])
		if current == "" or (act != "" and act != current):
			return false
		return _c.x <= 0.0 or Uhr.now - _a.w < _a.z * _c.x

	func rebase(dt: float) -> void:
		_a.w -= dt
		_b.w -= dt
		_c.z -= dt
		if not _wish.is_empty():
			_wish[3] -= dt
		_push()

	func _push() -> void:
		for mi in mis:
			if is_instance_valid(mi):
				mi.set_instance_shader_parameter(&"fig_a", _a)
				mi.set_instance_shader_parameter(&"fig_b", _b)
				mi.set_instance_shader_parameter(&"fig_c", _c)

	# Sekunden seit dem Start der laufenden Aktion
	func time() -> float:
		return maxf(Uhr.now - (_a.w if _wish.is_empty() else _wish[3]), 0.0)

	# Zeile (mit Bruchteil) der laufenden Aktion jetzt
	func row() -> float:
		var u = maxf(Uhr.now - _a.w, 0.0) / maxf(_a.z, 0.0001)
		u = 1.0 if (_c.x > 0.0 and u >= _c.x) else fposmod(u, 1.0)
		return _a.x + u * _a.y

	# Lage eines Knochens jetzt (Skelett-Raum) - Haken aus der Bank, sonst die des Skeletts
	func bone_pose(b: int) -> Transform3D:
		if current != "":
			var x = bank.pose_of(b, row(), int(_a.x + _a.y))
			if x != null:
				return x
		return sk.get_bone_global_pose(b)

	# Orte mehrerer Knochen jetzt wie bone_pose(b).origin
	func bone_origins(bones: PackedInt32Array) -> PackedVector3Array:
		var out = PackedVector3Array()
		var p = row()
		var y0 = int(floor(p))
		var y1 = mini(y0 + 1, int(_a.x + _a.y))
		for b in bones:
			out.append(bank.hook_origin(b, y0, y1, p - y0) if current != "" and bank.hook_index.has(b) else bone_pose(b).origin)
		return out

	# Knochen mit BoneAttachment3D im Skelett auf die gebackene Lage setzen (Takt nur im Bild, anim_view.gd)
	func sync_hooks() -> void:
		if current == "" or _follow.is_empty():
			return
		var p = row()
		var last = int(_a.x + _a.y)
		for b in _follow:
			var x = bank.pose_of(b, p, last)
			if x != null:
				sk.set_bone_global_pose(b, x)

	func follows() -> bool:
		return not _follow.is_empty()

	# weiterer Knochen, dem etwas folgt (Effekt an einem Haken, attack_fx.gd)
	func follow(b: int) -> void:
		if b >= 0 and not b in _follow and (bank.hook_index.has(b) or bank._bound.has(b)):
			_follow.append(b)
			hook_node()
			sync_hooks()

	# Takt der Haken (nur mit Knochen, denen etwas folgt): Knoten HakenTakt unter dem Modell, ein VisibleOnScreenEnabler3D
	# schaltet ihn nur im Bild an (ohne Bild immer) -> der Knoten oder null
	func hook_node() -> Node:
		if _follow.is_empty() or not is_instance_valid(model):
			return null
		if is_instance_valid(_hook_node):
			return _hook_node
		_hook_node = _HookSync.new()
		_hook_node.fig = self
		_hook_node.name = "HakenTakt"
		model.add_child(_hook_node)
		if DisplayServer.get_name() != "headless":
			var e = VisibleOnScreenEnabler3D.new()
			e.name = "HakenSicht"
			e.aabb = bank.aabb
			e.enable_node_path = NodePath("../HakenTakt")
			model.add_child(e)
		return _hook_node

class _HookSync extends Node:
	var fig: Figure # hält die Figur (das Modell hält sie auch über die Meta)
	func _process(_delta: float) -> void:
		fig.sync_hooks()
