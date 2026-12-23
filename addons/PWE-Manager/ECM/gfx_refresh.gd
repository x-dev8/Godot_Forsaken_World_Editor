@tool
extends RefCounted

# ====================================================
# Alte Importe mit eingebackenen Knoten-GFX (vor K1, 2026-12-23) zur Laufzeit auf Platzhalter umstellen.
# Seit K1 schreibt der Import je CoGfx nur einen Platzhalter (Runtime/fw_gfx_slot.gd); Modell-Szenen tragen dafür den Stempel
# STAMP_META = SLOT_STAMP. Er ändert sich nur, wenn sich der Aufbau der Platzhalter ändert - nicht mehr mit jeder Zeile im
# GFX-Code wie früher, als die Shader der GFX in den Szenen standen. Szenen mit einem anderen oder ohne Stempel gelten als
# veraltet (outdated); der Client (nicht das exportierte Spiel) stellt sie im Speicher um:
#   refresh_model  Modell-Szene: alte CoGfx weg, Platzhalter aus der .ecm (Meta ecm_path) mit ecm_cogfx.gd; Skelett, Netze,
#                  Aktionen bleiben
#   add_cogfx      CoGfx an ein Modell ohne sie (auch für Modelle, die der Client ohne Import baut)
# Karten-Effekte alter Importe (Instanzen von ECM_Import/gfx/...) tauscht Runtime/fw_gfx.gd nativize_tree je Kachel.
# ====================================================

const STAMP_META = "gfx_code"
const SLOT_STAMP = "platzhalter-1"
const CoGfx = preload("ecm_cogfx.gd")


static func stamp() -> String:
	return SLOT_STAMP

# Stempel einer Szene (Meta ihrer Wurzel), ohne sie zu instanzieren; "" = keiner
static func scene_stamp(packed: PackedScene) -> String:
	return str(_root_meta(packed, STAMP_META, ""))

# Szene mit eingebackenen Knoten-GFX (alter Import)?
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

# Modell-Szene mit alten CoGfx -> neue Szene im Speicher mit Platzhaltern; ohne .ecm bzw. bei Fehlern die alte.
# importer: ecm_importer.gd (read_ecm, gfx_slot) -> {"scene": PackedScene, "gfx": Anzahl neuer CoGfx, "removed": entfernte alte}
static func refresh_model(importer, packed: PackedScene, ecm_path: String = "") -> Dictionary:
	if ecm_path == "":
		ecm_path = str(_root_meta(packed, "ecm_path", ""))
	var out = {"scene": packed, "gfx": 0, "removed": 0}
	if packed == null or ecm_path == "" or importer == null:
		return out
	var ecm: Dictionary = importer.read_ecm(ecm_path)
	if ecm.has("error"):
		return out
	var root = packed.instantiate()
	var sk = root.get_node_or_null("Skeleton3D") as Skeleton3D
	var old: Array = []
	for c in root.get_children():
		if is_gfx(c):
			old.append(c)
	if sk != null:
		for att in sk.get_children():
			if att is BoneAttachment3D and str(att.name).begins_with(CoGfx.ATTACH_PREFIX):
				for c in att.get_children():
					if is_gfx(c):
						old.append(c)
	for n in old:
		n.get_parent().remove_child(n)
		n.free()
	out["removed"] = old.size()
	out["gfx"] = add_cogfx(importer, root, ecm)
	var neu = PackedScene.new()
	var err = neu.pack(root)
	root.free()
	if err == OK:
		out["scene"] = neu
	return out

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

# Datei-Knoten einer Knoten-GFX (gfx_data_node.gd) oder ein Platzhalter?
static func is_gfx(n: Node) -> bool:
	var s = n.get_script() as Script
	return s != null and s.resource_path.get_file() in ["gfx_data_node.gd", "fw_gfx_slot.gd"]
