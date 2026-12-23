@tool
extends RefCounted

# ====================================================
# Stempel der GFX-Platzhalter in Modell-Szenen und Kacheln. Seit K1 (2026-12-23) schreibt der Import je GFX nur einen Platzhalter
# (Runtime/fw_gfx_slot.gd); die Szenen tragen dafür STAMP_META = SLOT_STAMP. Er ändert sich nur, wenn sich der Aufbau der
# Platzhalter ändert. Szenen mit einem anderen oder ohne Stempel (Importe vor K1: Effekte als Knoten, deren Skripte es seit K5
# nicht mehr gibt - solche Szenen lassen sich nicht mehr laden) wandelt die Leiste EXPORT neu um (outdated).
#   add_cogfx      CoGfx an ein Modell ohne sie (Modelle, die der Client ohne Import baut)
# ====================================================

const STAMP_META = "gfx_code"
const SLOT_STAMP = "platzhalter-1"
const CoGfx = preload("ecm_cogfx.gd")


static func stamp() -> String:
	return SLOT_STAMP

# Stempel einer Szene (Meta ihrer Wurzel), ohne sie zu instanzieren; "" = keiner
static func scene_stamp(packed: PackedScene) -> String:
	return str(_root_meta(packed, STAMP_META, ""))

# Szene aus einem Import mit anderem Aufbau der Platzhalter?
static func outdated(packed: PackedScene) -> bool:
	if OS.has_feature("template"):
		return false # exportiertes Spiel: alle Szenen kommen frisch aus dem Export (Leiste EXPORT)
	return packed != null and scene_stamp(packed) != SLOT_STAMP

# Meta der Wurzel aus dem Szenen-Zustand
static func _root_meta(packed: PackedScene, key: String, def):
	var st = packed.get_state() if packed != null else null
	if st == null or st.get_node_count() == 0:
		return def
	var want = "metadata/" + key
	for i in st.get_node_property_count(0):
		if st.get_node_property_name(0, i) == want:
			return st.get_node_property_value(0, i)
	return def

# CoGfx einer .ecm (read_ecm) an ein Modell ohne sie hängen (Haken = Bones des Skeletts, ohne Groß / Klein), Stempel
# setzen; auch für Modelle, die der Client ohne Import baut (ecm_importer.gd build_ecm). -> Anzahl der GFX
static func add_cogfx(importer, root: Node3D, ecm: Dictionary) -> int:
	var sk = root.get_node_or_null("Skeleton3D") as Skeleton3D
	var entries: Array = ecm.get("cogfx", [])
	var n = 0
	if sk != null and not entries.is_empty():
		var hook_bones = {}
		for i in sk.get_bone_count():
			var k = sk.get_bone_name(i).to_lower()
			if not hook_bones.has(k):
				hook_bones[k] = i
		n = CoGfx.new(importer).build(root, sk, hook_bones, entries)
	root.set_meta(STAMP_META, SLOT_STAMP)
	return n
