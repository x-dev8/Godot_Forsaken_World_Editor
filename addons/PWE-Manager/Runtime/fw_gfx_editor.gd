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
#   release()                  beim Beenden des Plugins
# Klänge spielen im Editor nicht (wie Play_In_Editor der Klang-Elemente). Geschrieben wird nichts (Importer mit runtime = true).
# ====================================================

const FwGfx = preload("fw_gfx.gd")
const Sources = preload("../GFX/gfx_sources.gd")
const IMPORTER = "res://addons/PWE-Manager/ECM/ecm_importer.gd"
const BUDGET_MS = 8

static var _manager: Node3D = null
static var _importer = null
static var _queue: Array = [] # Instanz-IDs wartender Platzhalter
static var _running = {} # Instanz-ID eines laufenden Platzhalters -> true
static var _said = false


static func play(slot: Node3D) -> void:
	if _queue.is_empty():
		_step.call_deferred()
	_queue.append(slot.get_instance_id())

static func _step() -> void:
	var m = manager()
	if m == null:
		_queue.clear()
		return
	var t0 = Time.get_ticks_msec()
	while not _queue.is_empty() and Time.get_ticks_msec() - t0 < BUDGET_MS:
		var slot = instance_from_id(_queue.pop_front()) as Node3D
		if slot == null or not slot.is_inside_tree() or slot.handle >= 0:
			continue
		if FwGfx.prepare(m, slot.gfx_path, 0, Callable(_importer, "source_texture"), func(_path): return null, Callable(_importer, "source_model")):
			slot.start(m)
			slot_changed(slot)
	if not _queue.is_empty():
		m.get_tree().process_frame.connect(_step, CONNECT_ONE_SHOT)

static func slot_changed(slot: Node3D) -> void:
	if slot.handle >= 0 and not slot.paused:
		_running[slot.get_instance_id()] = true
	else:
		_running.erase(slot.get_instance_id())
	if _manager != null and is_instance_valid(_manager):
		_manager.set_process(not _running.is_empty())

# Teile einer GFX in allen offenen Szenen ausblenden (FwGfxManager.set_hidden), leer = alles zeigen
static func set_hidden(gfx_path: String, parts: PackedInt32Array) -> void:
	if _manager != null and is_instance_valid(_manager) and _manager.is_prepared(gfx_path):
		_manager.set_hidden(gfx_path, parts)
		_draw_once()

# Angehaltene Platzhalter auf die Zeit g (ms der GFX); zurück beginnt ihre GFX neu (Spuren in der Welt)
static func follow(slots: Array, g: float) -> void:
	if _manager == null or not is_instance_valid(_manager):
		return
	for s in slots:
		if s.handle < 0:
			continue
		if g < float(_manager.get_time(s.handle)) - 0.001:
			s.stop()
			s.start(_manager)
		_manager.set_time(s.handle, g)
	_draw_once()

static func _draw_once() -> void:
	if not _manager.is_processing():
		_manager.advance(0.0)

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
	Engine.get_singleton(&"EditorInterface").get_editor_viewport_3d(0).add_child(m)
	_manager = m
	return m

static func release() -> void:
	if _manager != null and is_instance_valid(_manager):
		_manager.free()
	_manager = null
	_importer = null
	_queue.clear()
	_running.clear()
	FwGfx.release()
