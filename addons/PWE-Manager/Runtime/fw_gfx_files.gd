@tool
extends RefCounted

# ====================================================
# Welche umgewandelten Dateien (Texturen, Modelle, Klänge) eine GFX braucht (K1, 2026-12-23). Ein Platzhalter (fw_gfx_slot.gd)
# nennt nur den Pfad seiner GFX - ohne diese Liste lüde der Hauptthread ihre Dateien erst, wenn er erscheint. So laden die
# Lade-Threads (MAP/angelica_tile_loader.gd) sie gleich mit der Kachel bzw. dem Modell.
# Die Leiste EXPORT schreibt die Liste neben die GFX-Pakete (FILE, Export/client_gfx.gd write_files); ohne sie (Projekt ohne
# EXPORT) lädt der Hauptthread beim Vorbereiten. Alles hier darf auch ein Lade-Thread aufrufen.
#   FILE  {"files": [Datei], "first": {Hash des Pfads: Stelle}, "list": [Anzahl, Nummer, Nummer ...]} (store_var)
#   of(GfxPath) -> Dateien samt denen der Unter-GFX
#   paths_of(Szene) -> {GfxPath: true} ihrer Platzhalter, auch in den Modellen darin (angelica_world_model.gd Model_Scene)
#   of_scene(Szene) -> alle Dateien dieser GFX, jede einmal
# ====================================================

const FILE = "res://ECM_Import/GFX_Pakete/dateien.bin"
const IMPORT_GFX_DIR = "res://ECM_Import/gfx/"

static var _data = null # null = noch nicht gelesen, {} = keine Liste
static var _lock = Mutex.new()


static func key(gfx_path: String) -> int:
	return gfx_path.strip_edges().replace("\\", "/").to_lower().hash()

static func _read() -> Dictionary:
	_lock.lock()
	if _data == null:
		var f = FileAccess.open(FILE, FileAccess.READ) if FileAccess.file_exists(FILE) else null
		var v = f.get_var() if f != null else null
		_data = v if v is Dictionary and v.has("list") else {}
	var d: Dictionary = _data
	_lock.unlock()
	return d

# Neue Liste (Leiste EXPORT im selben Prozess): beim nächsten Mal neu lesen
static func forget() -> void:
	_lock.lock()
	_data = null
	_lock.unlock()

static func of(gfx_path: String) -> PackedStringArray:
	var out = PackedStringArray()
	var d = _read()
	var at = int(d.get("first", {}).get(key(gfx_path), -1))
	if at < 0:
		return out
	var list: PackedInt32Array = d["list"]
	var files: PackedStringArray = d["files"]
	for i in range(at + 1, at + 1 + list[at]):
		out.append(files[list[i]])
	return out

static func paths_of(packed: PackedScene, out: Dictionary = {}) -> Dictionary:
	var st = packed.get_state() if packed != null else null
	if st == null:
		return out
	for i in st.get_node_count():
		var inst = st.get_node_instance(i)
		if inst != null and inst.resource_path.begins_with(IMPORT_GFX_DIR):
			out[inst.resource_path.substr(IMPORT_GFX_DIR.length()).get_basename() + ".gfx"] = true
		for k in st.get_node_property_count(i):
			var n = st.get_node_property_name(i, k)
			if n == &"gfx_path" or n == &"metadata/gfx_path":
				out[str(st.get_node_property_value(i, k))] = true
			elif n == &"Model_Scene":
				paths_of(st.get_node_property_value(i, k) as PackedScene, out)
	return out

static func of_scene(packed: PackedScene) -> PackedStringArray:
	var out = {}
	for p in paths_of(packed):
		for f in of(p):
			out[f] = true
	return PackedStringArray(out.keys())
