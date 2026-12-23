@tool
extends RefCounted

# ====================================================
# Platzhalter (fw_gfx_slot.gd) im Editor spielen (K1, 2026-12-23): Modelle und Maps tragen seit K1 keine Knoten-GFX mehr, die GFX
# zeigt auch im 3D-Fenster des Editors die native Laufzeit. Ein Effekt-Manager für alle offenen Szenen hängt unsichtbar am ersten
# 3D-Fenster (dessen Kamera er nimmt; die gezeigte Szene liegt in derselben Welt).
#   play(Platzhalter)          beim Einhängen: GFX vorbereiten (aus den Paketen der Leiste EXPORT, sonst gleich aus den Spieldaten
#                              übersetzt, fw_gfx.gd prepare) und starten - aufgeschoben, höchstens BUDGET_MS je Bild
#   slot_changed(Platzhalter)  angehalten oder aus dem Baum: läuft keiner mehr, ruht der Manager (der Editor zeichnet dann nicht
#                              jedes Bild neu)
#   set_hidden / follow        GFX-Player (K2, "Szene folgt"): Elemente ausblenden, angehaltene Platzhalter auf seine Zeit setzen
#   set_text(GfxPath, Text)    GFX-Player (K3): noch nicht gespeicherte Fassung einer GFX, "" = vergessen; refresh() zeigt sie
#   refresh(GfxPath)           Platzhalter, die diese GFX zeigen (auch als Unter-GFX), mit ihrer neuesten Fassung an derselben Stelle
#   release()                  beim Beenden des Plugins
# Geänderte GFX (GFX_Edit oder noch nicht gespeichert) stehen in den Paketen der Leiste EXPORT noch in der alten Fassung: jede
# bekommt einen eigenen Manager, der ihre neue Fassung zuerst nimmt. Ändert sie sich, beginnt nur dieser neu, nicht die ganze Map.
# Klänge spielen im Editor nicht (wie Play_In_Editor der Klang-Elemente). Geschrieben wird nichts (Importer mit runtime = true).
# ====================================================

const FwGfx = preload("fw_gfx.gd")
const Sources = preload("../GFX/gfx_sources.gd")
const Parser = preload("../GFX/gfx_parser.gd")
const IMPORTER = "res://addons/PWE-Manager/ECM/ecm_importer.gd"
const PACKER = "res://addons/PWE-Manager/Export/client_gfx.gd"
const BUDGET_MS = 8

static var _manager: Node3D = null
static var _importer = null
static var _queue: Array = [] # Instanz-IDs wartender Platzhalter
static var _running = {} # Instanz-ID eines laufenden Platzhalters -> true
static var _said = false
static var _own = {} # GfxPath (klein, mit /) einer geänderten GFX -> ihr Manager
static var _slots = {} # Instanz-ID jedes Platzhalters, der hier spielt oder spielen soll -> true
static var _texts = {} # GfxPath (klein) -> Text der noch nicht gespeicherten Fassung
static var _packs = {} # GfxPath (klein) -> [Prüfsumme des Texts, FwGfxPack oder null, warum nicht übersetzbar]
static var _written = {} # GfxPath (klein): stand schon einmal in GFX_Edit (note_written)
static var _subs = {} # Datei einer GFX -> ihre Unter-GFX


static func play(slot: Node3D) -> void:
	if _queue.is_empty():
		_step.call_deferred()
	_queue.append(slot.get_instance_id())
	_slots[slot.get_instance_id()] = true

static func _step() -> void:
	var m = manager()
	if m == null:
		_queue.clear()
		return
	var t0 = Time.get_ticks_msec()
	while not _queue.is_empty() and Time.get_ticks_msec() - t0 < BUDGET_MS:
		_begin(instance_from_id(_queue.pop_front()) as Node3D)
	if not _queue.is_empty():
		m.get_tree().process_frame.connect(_step, CONNECT_ONE_SHOT)

static func _begin(slot: Node3D) -> void:
	if slot == null or not slot.is_inside_tree() or slot.handle >= 0:
		return
	var m = _manager_of(slot.gfx_path)
	if m != null and FwGfx.prepare(m, slot.gfx_path, 0, Callable(_importer, "source_texture"), func(_path): return null, Callable(_importer, "source_model")):
		slot.start(m)
		slot_changed(slot)

static func slot_changed(slot: Node3D) -> void:
	if slot.handle >= 0 and not slot.paused:
		_running[slot.get_instance_id()] = true
	else:
		_running.erase(slot.get_instance_id())
	if not slot.is_inside_tree():
		_slots.erase(slot.get_instance_id())
	for m in _managers():
		m.set_process(not _running.is_empty())

static func _managers() -> Array:
	return ([_manager] + _own.values()).filter(func(m): return m != null and is_instance_valid(m))

# Teile einer GFX in allen offenen Szenen ausblenden (FwGfxManager.set_hidden), leer = alles zeigen
static func set_hidden(gfx_path: String, parts: PackedInt32Array) -> void:
	for m in _managers():
		if m.is_prepared(gfx_path):
			m.set_hidden(gfx_path, parts)
	_draw_once()

# Angehaltene Platzhalter auf die Zeit g (ms der GFX); zurück beginnt ihre GFX neu (Spuren in der Welt)
static func follow(slots: Array, g: float) -> void:
	for s in slots:
		var m = s._by
		if s.handle < 0 or m == null or not is_instance_valid(m):
			continue
		if g < float(m.get_time(s.handle)) - 0.001:
			s.stop()
			s.start(m)
		m.set_time(s.handle, g)
	_draw_once()

static func _draw_once() -> void:
	for m in _managers():
		if not m.is_processing():
			m.advance(0.0)


# ====================================================
# GEÄNDERTE GFX
# ====================================================
static func key(gfx_path: String) -> String:
	return gfx_path.strip_edges().replace("\\", "/").to_lower()

# Alle Dateien in GFX_Edit
static func edited_files() -> Array:
	Sources.edited_gfx("") # Ordner gelesen?
	return Sources._edited.values()

static func set_text(gfx_path: String, text: String) -> void:
	if text == "":
		_texts.erase(key(gfx_path))
	else:
		_texts[key(gfx_path)] = text

# Text der noch nicht gespeicherten Fassung, "" = keine
static func text_of(gfx_path: String) -> String:
	return _texts.get(key(gfx_path), "")

# Neueste Fassung einer GFX als Zeilen mit "\n": noch nicht gespeichert, GFX_Edit, Original; "" = fehlt
static func newest_text(gfx_path: String, importer) -> String:
	var t = text_of(gfx_path)
	if t != "":
		return t.replace("\r\n", "\n")
	var src: String = importer.gfx_source(gfx_path)
	return "\n".join(Parser._decoder().read_lines(src)) if src != "" else ""

# Kann sie anders sein als in den Paketen der Leiste EXPORT? Dann zählt ihr Text, nicht das Paket. Auch eine GFX, die wieder wie
# das Original ist: der letzte EXPORT kann noch ihre geänderte Fassung haben
static func is_edited(gfx_path: String) -> bool:
	return _texts.has(key(gfx_path)) or _written.has(key(gfx_path)) or Sources.edited_gfx(gfx_path) != ""

# GFX, die in GFX_Edit stehen oder standen -> alle bisher bekannten (der GFX-Player hebt sie in den Projekt-Metadaten auf)
static func note_written(paths: Array) -> Array:
	for p in paths:
		_written[key(p)] = true
	edited_files()
	for p in Sources._edited:
		_written[p] = true
	return _written.keys()

# Unter-GFX der neuesten Fassung
static func subs_of(gfx_path: String, importer) -> Array:
	if text_of(gfx_path) == "":
		var src: String = importer.gfx_source(gfx_path)
		if src == "":
			return []
		if not importer.is_edited(src):
			if not _subs.has(src):
				_subs[src] = Array(Parser.read_model(src).get("refs", {}).get("gfx", []))
			return _subs[src]
	var m = ClassDB.class_call_static(FwGfx.RUNTIME, "read_gfx", newest_text(gfx_path, importer))
	return Array(m.get("refs", {}).get("gfx", []))

# Diese GFX und alle Unter-GFX darin (Kreise einmal)
static func family(gfx_path: String, importer) -> Array:
	var out = []
	var seen = {}
	var todo = [gfx_path]
	while not todo.is_empty():
		var p: String = todo.pop_back()
		if seen.has(key(p)):
			continue
		seen[key(p)] = true
		out.append(p)
		todo.append_array(subs_of(p, importer))
	return out

# Geänderte Fassungen dieser GFX und ihrer Unter-GFX als eigene Pakete dazugeben; sie gelten vor allen Paketen, die danach kommen.
# -> Anzahl
static func add_edited(m: Node3D, gfx_path: String, importer) -> int:
	var n = 0
	for p in family(gfx_path, importer):
		var pack = edited_pack(p, importer) if is_edited(p) else null
		if pack != null:
			m.add_pack(pack)
			n += 1
	return n

static func edited_pack(gfx_path: String, importer) -> RefCounted:
	var text = newest_text(gfx_path, importer)
	if text == "":
		return null
	var k = key(gfx_path)
	var sum = hash(text)
	if not _packs.has(k) or _packs[k][0] != sum:
		var file: String = importer.gfx_source(gfx_path)
		var builder: RefCounted = ClassDB.instantiate("FwGfxPackBuilder")
		# RefModel 122 und Physik 220: ihre Werte stehen in anderen Dateien
		var problems: PackedStringArray = builder.add(gfx_path, load(PACKER).new().with_data(text, file, importer))
		_packs[k] = [sum, FwGfx.open_pack(builder.finish()) if problems.is_empty() else null, ", ".join(problems)]
	return _packs[k][1]

# Warum sich die neueste Fassung nicht übersetzen lässt (nach edited_pack), "" = sie geht
static func problem_of(gfx_path: String) -> String:
	return str(_packs.get(key(gfx_path), [0, null, ""])[2])

# Manager für einen Platzhalter: der gemeinsame, für eine geänderte GFX ihr eigener
static func _manager_of(gfx_path: String) -> Node3D:
	var k = key(gfx_path)
	if _own.has(k) and is_instance_valid(_own[k]):
		return _own[k]
	Sources.edited_gfx("") # Ordner GFX_Edit gelesen?
	if (_texts.is_empty() and _written.is_empty() and Sources._edited.is_empty()) or not family(gfx_path, _importer).any(func(q): return is_edited(q)):
		return manager()
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	add_edited(m, gfx_path, _importer)
	for g in FwGfx.GROUPS:
		var pack = FwGfx.open_group(g)
		if pack != null:
			m.add_pack(pack)
	Engine.get_singleton(&"EditorInterface").get_editor_viewport_3d(0).add_child(m)
	_own[k] = m
	return m

# Eine GFX hat sich geändert: ihre Platzhalter an derselben Stelle weiter mit der neuen Fassung -> Anzahl
static func refresh(gfx_path: String) -> int:
	if _manager == null or not is_instance_valid(_manager):
		return 0
	var k = key(gfx_path)
	var hit = {} # GFX eines Platzhalters -> zeigt sie die geänderte?
	var again = []
	for id in _slots.keys():
		var s = instance_from_id(id) as Node3D if is_instance_id_valid(id) else null
		if s == null or not s.is_inside_tree():
			_slots.erase(id)
			continue
		var p = key(s.gfx_path)
		if not hit.has(p):
			hit[p] = p == k or family(s.gfx_path, _importer).any(func(q): return key(q) == k)
		if hit[p]:
			var by = s._by
			again.append([s, float(by.get_time(s.handle)) if s.handle >= 0 and by != null and is_instance_valid(by) else 0.0])
			s.stop()
	for p in hit:
		if hit[p] and _own.has(p):
			if is_instance_valid(_own[p]):
				_own[p].free()
			_own.erase(p)
	for a in again:
		_begin(a[0])
		if a[0].handle >= 0:
			a[0]._by.set_time(a[0].handle, a[1])
	_draw_once()
	return again.size()

# Effekt-Manager des Editors (legt ihn an), null ohne native Laufzeit
static func manager() -> Node3D:
	if _manager != null and is_instance_valid(_manager):
		return _manager
	_manager = null
	_running.clear()
	if not Engine.has_singleton(&"EditorInterface"):
		return null
	var m = FwGfx.new_manager()
	if m == null:
		if not _said:
			_said = true
			push_warning(FwGfx.MISSING)
		return null
	_importer = load(IMPORTER).new(Sources.data_root())
	_importer.runtime = true
	_subs.clear()
	Engine.get_singleton(&"EditorInterface").get_editor_viewport_3d(0).add_child(m)
	_manager = m
	return m

static func release() -> void:
	if _manager != null and is_instance_valid(_manager):
		_manager.free()
	_manager = null
	for m in _own.values():
		if is_instance_valid(m):
			m.free()
	_own.clear()
	_importer = null
	_queue.clear()
	_running.clear()
	_slots.clear()
	_texts.clear()
	_packs.clear()
	_subs.clear()
	FwGfx.release()
