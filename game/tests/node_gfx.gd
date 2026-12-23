extends RefCounted

# ====================================================
# Knoten-GFX für Tests: der Client spielt seit K1 (2026-12-23) alle GFX nativ, die Knoten-Technik (Plugin GFX/) lebt bis K4
# noch im Editor (Import einer einzelnen .gfx, "GFX ausführen"). Tests, die ihr Aussehen prüfen oder einen alten Import
# nachstellen, bauen sie hier aus den Spieldaten.
#   scene(importer, GfxPath) -> PackedScene (Wurzel gfx_data_node.gd mit Meta gfx_path) oder null; je Datei einmal gebaut
# ====================================================

static var _scenes = {} # GfxPath -> PackedScene / null

static func scene(importer, gfx_path: String) -> PackedScene:
	if not _scenes.has(gfx_path):
		_scenes[gfx_path] = _build(importer, gfx_path)
	return _scenes[gfx_path]

static func _build(importer, gfx_path: String) -> PackedScene:
	var src: String = importer.find_game_file("gfx/" + gfx_path) if importer != null else ""
	if src == "":
		return null
	var node: Node3D = importer.build_gfx(src, importer._node_name(gfx_path.get_file().get_basename()))
	node.set_meta(&"gfx_path", gfx_path)
	for c in node.get_children():
		importer._set_owner(c, node)
	var packed = PackedScene.new()
	var ok = packed.pack(node) == OK
	node.free()
	return packed if ok else null
