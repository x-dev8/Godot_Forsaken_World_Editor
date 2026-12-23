@tool
extends RefCounted

# ====================================================
# Terrain einer Map (A3DTerrain2 mit A3DTerrain2LoaderB, Angelica2) -> Godot-Szene.
# Dateien im Map-Ordner (maps\<map>\):
#   <map>.trn2   Kopf (Größe, Raster, Blöcke, Maskenbereiche), Texturliste, Namen der Teilkarten
#   <sub>.t2bk   Blöcke (BlockGrid x BlockGrid Raster): Höhen und Normalen (2 Winkelbytes),
#                zlib bzw. inkrementell gepackt (A3DTrn2SubLoaderB::ReadBlockData)
#   <sub>.t2mk   Textur-Ebenen (Textur, UV-Skalierung, Projektionsachse) und je Maskenbereich
#                seine Ebenen mit 8-Bit-Masken; die erste Ebene hat keine Maske (voll)
#   <sub>.t2lm   Lightmap (Tag) je Maskenbereich, meist als DDS; .t2lm1 (Nacht) ebenso, der Shader blendet nach dem
#                Tag-Nacht-Faktor über (Licht-Fahrplan L2)
# Ergebnis: <map>.tscn mit Node "Terrain", darunter je Maskenbereich (MaskBlock x MaskBlock
# Blöcke) ein MeshInstance3D "Area_<Nr>" mit Material (angelica_terrain.gdshader), und den
# Gebäuden der Map als eingebundene Szene "Buildings" (<map>_buildings.scn, angelica_buildings.gd),
# dem Wasser ("Water", water/*.res) und den Objekten ("Objects": Effekte, ECModelle, Sounds) aus
# <map>.ecwld (angelica_world.gd).
# Lage wie in Angelica: Mitte der Map im Ursprung, Zeile 0 oben (+z), Koordinaten unverändert
# (wie die Modelle). Bodentexturen der Map als ein Texture2DArray (<map>_layers.res, DXT1,
# angelica_texture_array.gd),
# Masken und Lightmap eines Bereichs im Material von terrain/area_<Nr>.res.
# Blöcke mit T2BKFLAG_NORENDER (Version 6) bleiben leer.
# ====================================================

const TRN2_ID = 0x54524E32 # "TRN2"
const GfxRefresh = preload("../ECM/gfx_refresh.gd")
const TILES = preload("angelica_tiles.gd") # Kacheln der Map (P5-C, split_tiles)
const OBJECTS = preload("angelica_world_objects.gd")
const TILES_NODE = "Kacheln"
const COLLISION_BLOCK = 64.0 # m: Gebäude-Kollision einer Kachel in Stücken dieser Größe (4 x 4 je Kachel)
const BUILDING_COLLISION = "KollisionGebaeude" # Körper der Gebäude-Kollision einer Kachel
const OCCLUDERS = preload("angelica_occluders.gd") # Verdecker je Kachel (Performance-Fahrplan P6 E)
const HEIGHTFIELD = preload("angelica_heightfield.gd") # Gelände-Kollision als Höhenfeld (Performance-Fahrplan P7 H)
# Gebäude einer Kachel je Block dieser Größe und Material zu einem Netz (Performance-Fahrplan P6 D); 0 = einzeln lassen
const BUILDING_BLOCK = 64.0
const Buildings = preload("angelica_buildings.gd")
# Nachtfarben der Gebäude in CUSTOM0 (Float-Bitmuster, angelica_buildings.gd NIGHT_FORMAT): beim Zusammenlegen mitnehmen
const NIGHT_FORMAT = Buildings.NIGHT_FORMAT
const T2BK_ID = 0x54424B42 # "TBKB"
const T2MK_ID = 0x544D4B42 # "TMKB"
const T2LM_ID = 0x54324C4D # "T2LM"
const T2BKCOMP_COL_ZIP = 0x01
const T2BKCOMP_HEI_ZIP = 0x04
const T2BKCOMP_HEI_INC = 0x08
const T2BKCOMP_NOR_ZIP = 0x10
const T2BKCOMP_NOR_DEG = 0x20
const T2BKFLAG_NORENDER = 0x01
const T2LMFILE_DDS = 0x01
const MAX_LAYERS = 16 # angelica_terrain.gdshader
const MAX_TEXTURE_SIZE = 1024 # Bodentexturen im Array
const SHADER = preload("angelica_terrain.gdshader")
const TextureArray = preload("angelica_texture_array.gd") # speichert seine Bilder selbst

var importer # ecm_importer.gd: Pfade, Hinweise, Speichern
var _cos = PackedFloat32Array()
var _sin = PackedFloat32Array()


func _init(p_importer) -> void:
	importer = p_importer
	# a3d_DecompressDir: 256 Schritte für 360 Grad
	for i in 256:
		_cos.append(cos(i * TAU / 256.0))
		_sin.append(sin(i * TAU / 256.0))

func _warn(msg: String) -> void:
	importer.warn(msg)


# ====================================================
# LESEN
# ====================================================
# .trn2 -> Kopf, Texturnamen, Teilkarten {name, min_height}, Maskengröße; {"error"} bei Fehlern
func read_trn2(path: String) -> Dictionary:
	var b = importer.files.get_bytes(path)
	if b.size() < 140 or b.decode_u32(0) != TRN2_ID:
		return {"error": path.get_file() + ": keine Terrain-Datei (TRN2)"}
	var t = {
		"width": b.decode_float(8), "length": b.decode_float(12), "block_size": b.decode_float(16),
		"block_grid": b.decode_s32(20), "num_block": b.decode_s32(24), "block_rows": b.decode_s32(28),
		"block_cols": b.decode_s32(32), "num_texture": b.decode_s32(36), "num_mask_area": b.decode_s32(40),
		"mask_block": b.decode_s32(44), "mask_grid": b.decode_s32(48), "num_sub": b.decode_s32(52),
		"sub_rows": b.decode_s32(56), "sub_cols": b.decode_s32(60), "sub_grid": b.decode_s32(64),
		"grid_size": b.decode_float(68), "loader_id": b.decode_s32(76),
	}
	if t["loader_id"] != 1:
		return {"error": path.get_file() + ": Terrain-Loader " + str(t["loader_id"]) + " wird nicht unterstützt (nur B)"}
	var subs = []
	for i in t["num_sub"]:
		subs.append({"min_height": b.decode_float(140 + i * 8), "max_height": b.decode_float(144 + i * 8)})
	var at = [b.decode_u32(72)]
	var textures = []
	for i in t["num_texture"]:
		textures.append(_string(b, at))
	at = [b.decode_u32(80)]
	t["mask_map_size"] = b.decode_s32(at[0])
	at[0] += 4
	for i in t["num_sub"]:
		subs[i]["name"] = _string(b, at)
	t["textures"] = textures
	t["subs"] = subs
	return t

# AFile::ReadString: Länge (int) + Bytes (GBK)
func _string(b: PackedByteArray, at: Array) -> String:
	var n = b.decode_s32(at[0])
	var s = importer.files.decode_gbk(b.slice(at[0] + 4, at[0] + 4 + n))
	at[0] += 4 + n
	return s

# <sub>.t2bk -> {Blockindex in der Teilkarte: {row, col, mask, flags, heights, normals}}
# (normals = false: ohne Normalen, schneller, z.B. für read_height_grid)
func read_blocks(path: String, num_vert: int, normals: bool = true) -> Dictionary:
	var b = importer.files.get_bytes(path)
	if b.size() < 16 or b.decode_u32(0) != T2BK_ID:
		return {"error": path.get_file() + ": keine Block-Datei (T2BK)"}
	var ver = b.decode_u32(4)
	var num = b.decode_s32(8)
	var comp = 0
	var at = 12
	if ver >= 2:
		comp = b[12] if ver >= 5 else ((T2BKCOMP_COL_ZIP | T2BKCOMP_HEI_ZIP | T2BKCOMP_NOR_ZIP) if b[12] != 0 else 0)
		at = 16
	var info_size = [16, 16, 24, 28, 32, 32, 36][mini(ver, 6)]
	var blocks = {}
	for i in num:
		var o = b.decode_u32(at + i * 4)
		var blk = {"mask": b.decode_s32(o), "row": b.decode_u16(o + 4), "col": b.decode_u16(o + 6), "flags": 0}
		var hei_size = num_vert * 4
		var nor_size = num_vert * 12
		if ver >= 2:
			hei_size = b.decode_u32(o + 16)
			nor_size = b.decode_u32(o + 20)
		if ver >= 6:
			blk["flags"] = b.decode_u32(o + 32)
		var p = o + info_size
		blk["heights"] = _heights(b.slice(p, p + hei_size), comp, num_vert)
		p += hei_size
		blk["normals"] = _normals(b.slice(p, p + nor_size), comp, num_vert) if normals else PackedVector3Array()
		if blk["heights"].size() != num_vert or (normals and blk["normals"].size() != num_vert):
			return {"error": path.get_file() + ": Block " + str(i) + " nicht lesbar"}
		blocks[i] = blk
	return blocks

# Höhenraster der ganzen Map ohne Mesh (z.B. für den Abgleich mit dem Server):
# {rows, cols (Punkte), step, left, top, heights: PackedFloat32Array zeilenweise von +Z} oder {"error"};
# Punkt (r, c) liegt bei x = left + c * step, z = top - r * step (wie die Meshes von build)
func read_height_grid(trn2_path: String) -> Dictionary:
	var t = read_trn2(trn2_path)
	if t.has("error"):
		return t
	var bg: int = t["block_grid"]
	var rows: int = t["block_rows"] * bg + 1
	var cols: int = t["block_cols"] * bg + 1
	var heights = PackedFloat32Array()
	heights.resize(rows * cols)
	var dir = trn2_path.get_base_dir()
	var num_vert = (bg + 1) * (bg + 1)
	var filled = 0
	for sub in t["subs"]:
		var blocks = read_blocks(_find(dir.path_join(sub["name"]) + ".t2bk"), num_vert, false)
		if blocks.has("error"):
			continue
		for k in blocks:
			var blk = blocks[k]
			var hs: PackedFloat32Array = blk["heights"]
			var r0 = int(blk["row"]) * bg
			var c0 = int(blk["col"]) * bg
			for li in bg + 1:
				var r = r0 + li
				if r >= rows:
					break
				for lj in bg + 1:
					var c = c0 + lj
					if c < cols:
						heights[r * cols + c] = hs[li * (bg + 1) + lj]
			filled += 1
	if filled == 0:
		return {"error": trn2_path.get_file() + ": keine Höhen"}
	return {"rows": rows, "cols": cols, "step": float(t["grid_size"]), "left": -t["width"] * 0.5, "top": t["length"] * 0.5,
		"heights": heights, "blocks": filled}

# Höhe im Raster von read_height_grid bei (x, z), bilinear; außerhalb der Rand
static func grid_height(g: Dictionary, x: float, z: float) -> float:
	var fc = clampf((x - g["left"]) / g["step"], 0.0, g["cols"] - 1.0)
	var fr = clampf((g["top"] - z) / g["step"], 0.0, g["rows"] - 1.0)
	var c = mini(int(fc), g["cols"] - 2)
	var r = mini(int(fr), g["rows"] - 2)
	var h: PackedFloat32Array = g["heights"]
	var n: int = g["cols"]
	var a = lerpf(h[r * n + c], h[r * n + c + 1], fc - c)
	var b = lerpf(h[(r + 1) * n + c], h[(r + 1) * n + c + 1], fc - c)
	return lerpf(a, b, fr - r)

# Höhen: zlib, inkrementell (CH_DATAINFO + short-Deltas) oder roh
func _heights(d: PackedByteArray, comp: int, num_vert: int) -> PackedFloat32Array:
	if comp & T2BKCOMP_HEI_ZIP:
		d = d.decompress_dynamic(num_vert * 4 + 64, FileAccess.COMPRESSION_DEFLATE)
	if not (comp & T2BKCOMP_HEI_INC):
		return d.to_float32_array()
	# A3DTerrain2::DecompressHeightMap
	var mn = d.decode_float(4)
	var delta = (d.decode_float(8) - mn) / 32767.0
	var n = mini(d.decode_s32(12), (d.size() - 16) / 2)
	var out = PackedFloat32Array()
	out.resize(n)
	var acc = 0
	for i in n:
		acc += d.decode_s16(16 + i * 2)
		out[i] = mn + acc * delta
	return out

# Normalen: zlib und/oder Winkelbytes (a3d_DecompressDir), sonst 3 Floats
func _normals(d: PackedByteArray, comp: int, num_vert: int) -> PackedVector3Array:
	if comp & T2BKCOMP_NOR_ZIP:
		d = d.decompress_dynamic(num_vert * 12 + 64, FileAccess.COMPRESSION_DEFLATE)
	var out = PackedVector3Array()
	if comp & T2BKCOMP_NOR_DEG:
		var n = mini(d.decode_s32(4), (d.size() - 8) / 2)
		out.resize(n)
		for i in n:
			var b1 = d[8 + i * 2]
			var b2 = d[9 + i * 2]
			var s = _sin[b2]
			out[i] = Vector3(s * _cos[b1], _cos[b2], s * _sin[b1])
	else:
		var f = d.to_float32_array()
		out.resize(f.size() / 3)
		for i in out.size():
			out[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
	return out

# <sub>.t2mk -> {layers: [{texture, mask_size, axis, u_scale, v_scale}], areas: [[{layer, mask}]]}
# mask = 8-Bit-Maske (mask_size²) bzw. leer für die erste Ebene
func read_masks(path: String) -> Dictionary:
	var b = importer.files.get_bytes(path)
	if b.size() < 16 or b.decode_u32(0) != T2MK_ID:
		return {"error": path.get_file() + ": keine Masken-Datei (T2MK)"}
	var ver = b.decode_u32(4)
	var num_area = b.decode_s32(8)
	var num_layer = b.decode_s32(12)
	var comp = ver >= 2 and b[16] != 0
	var at = 20 if ver >= 2 else 16
	var offs = []
	for i in num_area:
		offs.append(b.decode_u32(at + i * 4))
	at += num_area * 4
	var layers = []
	for i in num_layer:
		var o = at + i * 28 # T2MKFILELAYER
		layers.append({"texture": b.decode_s32(o), "mask_size": b.decode_s32(o + 8), "axis": b[o + 12],
			"u_scale": b.decode_float(o + 16), "v_scale": b.decode_float(o + 20)})
	var areas = []
	var entry = 12 if ver >= 2 else 8
	for o in offs:
		var n = b.decode_s32(o)
		var area = []
		for k in n:
			var e = o + 4 + k * entry
			var li = b.decode_s32(e)
			var mask = PackedByteArray()
			if k > 0 and li >= 0 and li < layers.size():
				var size: int = layers[li]["mask_size"]
				var data_off = b.decode_u32(e + 4)
				if comp:
					mask = b.slice(data_off, data_off + b.decode_u32(e + 8)).decompress(size * size, FileAccess.COMPRESSION_DEFLATE)
				else:
					mask = b.slice(data_off, data_off + size * size)
			area.append({"layer": li, "mask": mask})
		areas.append(area)
	return {"layers": layers, "areas": areas}

# <sub>.t2lm -> [Image je Maskenbereich] (leer = keine Lightmap)
func read_lightmaps(path: String) -> Array:
	if not importer.files.file_exists(path):
		return []
	var b = importer.files.get_bytes(path)
	if b.size() < 16 or b.decode_u32(0) != T2LM_ID:
		return []
	var ver = b.decode_u32(4)
	var num = b.decode_s32(8)
	var size = b.decode_s32(12)
	var flags = 0
	var data_size = size * size * 3
	var at = 16
	if ver >= 2:
		flags = b.decode_u32(16)
		data_size = b.decode_s32(20)
		at = 24
	var out = []
	for i in num:
		var o = b.decode_u32(at + i * 4)
		var img = Image.new()
		if flags & T2LMFILE_DDS:
			if img.load_dds_from_buffer(b.slice(o, o + data_size)) != OK:
				img = null
		else:
			# Rohdaten 24 Bit (A3DTerrain2LoaderB::FillLightMap: B, G, R)
			var raw = b.slice(o, o + data_size)
			for p in range(0, raw.size() - 2, 3):
				var t = raw[p]
				raw[p] = raw[p + 2]
				raw[p + 2] = t
			img = Image.create_from_data(size, size, false, Image.FORMAT_RGB8, raw)
		out.append(img)
	return out


# ====================================================
# BAUEN
# ====================================================
# .trn2 -> Szene unter scene_path; {"scene"} oder {"error"}
func build(trn2_path: String, scene_path: String) -> Dictionary:
	var t = read_trn2(trn2_path)
	if t.has("error"):
		return t
	var dir = trn2_path.get_base_dir()
	var out_dir = scene_path.get_base_dir()
	var map_name: String = trn2_path.get_file().get_basename()
	var layer_array = _layer_texture_array(t)
	importer.save_resource(layer_array, out_dir.path_join(map_name + "_layers.res"))

	var root = Node3D.new()
	root.name = map_name
	root.set_meta("trn2_path", trn2_path)
	var terrain = Node3D.new()
	terrain.name = "Terrain"
	root.add_child(terrain)
	terrain.owner = root

	var bg: int = t["block_grid"]
	var num_vert = (bg + 1) * (bg + 1)
	var sub_blocks: int = t["sub_grid"] / bg # Blöcke je Seite einer Teilkarte
	var sub_masks: int = t["sub_grid"] / t["mask_grid"] # Maskenbereiche je Seite einer Teilkarte
	var mask_pitch: int = t["block_cols"] * bg / t["mask_grid"] # Maskenbereiche je Zeile der Map
	var areas = 0
	for s in t["num_sub"]:
		var base = dir.path_join(t["subs"][s]["name"])
		var blocks = read_blocks(_find(base + ".t2bk"), num_vert)
		if blocks.has("error"):
			_warn(blocks["error"])
			continue
		var masks = read_masks(_find(base + ".t2mk"))
		if masks.has("error"):
			_warn(masks["error"])
			continue
		var lightmaps = read_lightmaps(_find(base + ".t2lm"))
		if lightmaps.is_empty():
			_warn(t["subs"][s]["name"] + ": keine Lightmap, Terrain ohne Licht")
		var lightmaps_n = read_lightmaps(_find(base + ".t2lm1")) if not lightmaps.is_empty() else [] # Nacht (L2)
		# Blöcke nach Zeile / Spalte in der Map
		var by_pos = {}
		for k in blocks:
			by_pos[Vector2i(blocks[k]["row"], blocks[k]["col"])] = blocks[k]
		var sub_row = s / t["sub_cols"]
		var sub_col = s % t["sub_cols"]
		for a in masks["areas"].size():
			var mr = sub_row * sub_masks + a / sub_masks # Zeile / Spalte des Bereichs in der Map
			var mc = sub_col * sub_masks + a % sub_masks
			var mesh = _area_mesh(t, by_pos, mr, mc)
			if mesh == null:
				continue
			mesh.surface_set_material(0, _area_material(t, masks, a, lightmaps[a] if a < lightmaps.size() else null,
				lightmaps_n[a] if a < lightmaps_n.size() else null, layer_array, t["subs"][s]["min_height"]))
			var index = mr * mask_pitch + mc
			importer.save_resource(mesh, out_dir.path_join("terrain/area_%03d.res" % index))
			var mi = MeshInstance3D.new()
			mi.name = "Area_%03d" % index
			mi.mesh = mesh
			terrain.add_child(mi)
			mi.owner = root
			areas += 1
	if areas == 0:
		root.free()
		return {"error": trn2_path.get_file() + ": kein Maskenbereich lesbar"}
	# Gebäude als eigene (binäre) Szene, hier eingebunden; nur die, die <map>.ecwld / .ecbsd nennen
	var world = preload("angelica_world.gd").new(importer)
	var buildings = Buildings.new(importer).build(map_name, out_dir.path_join(map_name + "_buildings.scn"), world.building_files(trn2_path))
	if buildings.has("error"):
		_warn(buildings["error"])
	elif buildings.has("scene"):
		var inst = load(buildings["scene"]).instantiate()
		root.add_child(inst)
		inst.owner = root
	var objects = world.build(trn2_path, root, out_dir)
	var tiles = split_tiles(root, map_name, out_dir, Buildings.new(importer).collision_faces(map_name)["faces"])
	var packed = PackedScene.new()
	var err = packed.pack(root)
	root.free()
	if err == OK:
		err = importer.save_resource(packed, scene_path)
	if err != OK:
		return {"error": "Speichern fehlgeschlagen (%s)" % error_string(err)}
	var out = {"scene": scene_path, "areas": areas, "buildings": buildings.get("count", 0), "tiles": tiles}
	out.merge(objects)
	out["unused_buildings"] = buildings.get("unused", 0)
	return out

# ====================================================
# KACHELN (Performance-Fahrplan P5-C)
# ====================================================
# Gelände, Gebäude, Objekte und Kollision je Kachel (angelica_tiles.gd TILE_SIZE = ein Bereich des Geländes) als eigene Szene
# <out_dir>/tiles/<map>_<Spalte>_<Zeile>.scn: Knoten Terrain (Bereich), Buildings (je 64-m-Block und Material ein Netz, Block_<x>_<z>/Netz_<n>; die einzelnen Gebäude in <map>_buildings.scn),
# Objects (angelica_world_objects.gd mit Effects / Models / Sounds), Kollision (StaticBody3D: Gelände als Höhenfeld, mit Löchern als Dreiecksnetz) und
# KollisionGebaeude (die Gebäude-Flächen der Kachel nach dem Schwerpunkt) - der Client rechnet keine Kollision mehr. Die Map-Szene behält Licht,
# Umgebung, Wasser, Spawns und den Knoten Kacheln (angelica_tiles.gd) mit dem Verzeichnis. -> Anzahl Kacheln (0: nichts geteilt)
func split_tiles(root: Node3D, map_name: String, out_dir: String, coll_faces: PackedVector3Array) -> int:
	var terrain: Node3D = root.get_node_or_null("Terrain")
	if terrain == null or terrain.get_child_count() == 0:
		return 0
	var size: float = TILES.TILE_SIZE
	var lo = Vector2(INF, INF)
	var hi = Vector2(-INF, -INF)
	for mi in terrain.get_children():
		if mi is MeshInstance3D and mi.mesh != null:
			var ab: AABB = mi.transform * mi.mesh.get_aabb()
			lo = Vector2(minf(lo.x, ab.position.x), minf(lo.y, ab.position.z))
			hi = Vector2(maxf(hi.x, ab.end.x), maxf(hi.y, ab.end.z))
	var grid = Vector2i(maxi(1, ceili((hi.x - lo.x) / size - 0.01)), maxi(1, ceili((hi.y - lo.y) / size - 0.01)))
	var t = {"root": root, "lo": lo, "grid": grid, "size": size, "tiles": {}}
	# Gelände: ein Bereich je Kachel, dazu seine Kollision
	for mi in terrain.get_children().duplicate():
		if not mi is MeshInstance3D or mi.mesh == null:
			continue
		var ab: AABB = mi.transform * mi.mesh.get_aabb()
		var tile = _tile(t, ab.get_center())
		_move(mi, _part(tile, "Terrain"), tile["root"], root)
		# Höhenfeld (eine Höhe je Punkt statt Dreiecksnetz mit Suchbaum); mit Löchern im Gelände das Dreiecksnetz
		var hf = HEIGHTFIELD.build(mi.mesh)
		var shape: Shape3D = hf[0] if not hf.is_empty() else mi.mesh.create_trimesh_shape()
		if shape != null:
			var cs = CollisionShape3D.new()
			cs.name = "Gelaende_" + String(mi.name)
			cs.shape = shape
			cs.transform = (mi.transform * hf[1]) if not hf.is_empty() else mi.transform
			_collision(tile).add_child(cs)
			cs.owner = tile["root"]
	# Gebäude: jedes Netz nach seinem Ort, in seine Gruppe
	var bld: Node3D = root.get_node_or_null("Buildings")
	if bld != null:
		for g in bld.get_children():
			for mi in g.get_children().duplicate():
				var x = _xform_to(mi, root)
				var tile = _tile(t, x.origin)
				var parent = _part(tile, "Buildings")
				var group: Node3D = parent.get_node_or_null(NodePath(String(g.name)))
				if group == null:
					group = Node3D.new()
					group.name = g.name
					parent.add_child(group)
					group.owner = tile["root"]
				_move(mi, group, tile["root"], mi.owner)
				mi.transform = x
	# Objekte: Effekte, Modelle, Klänge nach ihrem Ort
	var objs: Node3D = root.get_node_or_null("Objects")
	if objs != null:
		for g in objs.get_children():
			for n in g.get_children().duplicate():
				if not n is Node3D:
					continue
				var x = _xform_to(n, root)
				var tile = _tile(t, x.origin)
				var parent = _part(tile, "Objects")
				var group: Node3D = parent.get_node_or_null(NodePath(String(g.name)))
				if group == null:
					group = Node3D.new()
					group.name = g.name
					parent.add_child(group)
					group.owner = tile["root"]
				_move(n, group, tile["root"], root)
				n.transform = x
	# Gebäude-Kollision: Dreiecke nach ihrem Schwerpunkt, je Kachel in Stücken von COLLISION_BLOCK m (eine Form der ganzen
	# Kachel aufzubauen kostete beim Einhängen bis 66 ms in einem Bild)
	var faces = {} # Kachel -> {Stück -> Flächen}
	for i in range(0, coll_faces.size() - 2, 3):
		var c = (coll_faces[i] + coll_faces[i + 1] + coll_faces[i + 2]) / 3.0
		var key = _key(t, c)
		var r: Rect2 = _tile_key(t, key)["rect"]
		var sub = "%d_%d" % [clampi(floori((c.x - r.position.x) / COLLISION_BLOCK), 0, 3), clampi(floori((c.z - r.position.y) / COLLISION_BLOCK), 0, 3)]
		if not faces.has(key):
			faces[key] = {}
		if not faces[key].has(sub):
			faces[key][sub] = PackedVector3Array()
		faces[key][sub].append_array([coll_faces[i], coll_faces[i + 1], coll_faces[i + 2]])
	for key in faces:
		var tile = _tile_key(t, key)
		for sub in faces[key]:
			var shape = ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(faces[key][sub])
			var cs = CollisionShape3D.new()
			cs.name = "Gebaeude_" + sub
			cs.shape = shape
			_collision(tile, BUILDING_COLLISION).add_child(cs)
			cs.owner = tile["root"]
	# Verdecker je Kachel aus Gebäuden und Gelände (Occlusion Culling des Clients)
	var occ = OCCLUDERS.new()
	for key in t["tiles"]:
		var oi = occ.build(t["tiles"][key]["root"])
		if oi != null:
			t["tiles"][key]["root"].add_child(oi)
			oi.owner = t["tiles"][key]["root"]
	print("Verdecker %s: Dreiecke Gebäude %d, Gelände %d; ausgelassen: zweiseitig %d, mit Alpha %d Flächen, kleine Netze %d, kleine Dreiecke %d" % [
		map_name, occ.stats["tris_buildings"], occ.stats["tris_terrain"], occ.stats["skip_two_sided"], occ.stats["skip_alpha"],
		occ.stats["skip_small"], occ.stats["skip_tiny_tris"]])
	# Gebäude zusammenlegen (nach den Verdeckern: die wählen nach der Größe der einzelnen Gebäude)
	var merged = Vector2i.ZERO
	for key in t["tiles"]:
		merged += _merge_buildings(t["tiles"][key])
	print("Gebäude %s: %d Netze -> %d (je %.0f-m-Block und Material)" % [map_name, merged.x, merged.y, BUILDING_BLOCK])
	# speichern, Verzeichnis an den Knoten Kacheln
	var index = {}
	for key in t["tiles"]:
		var tile: Dictionary = t["tiles"][key]
		var path = out_dir.path_join("tiles/%s_%s.scn" % [map_name, key])
		var packed = PackedScene.new()
		var err = packed.pack(tile["root"])
		if err == OK:
			err = importer.save_resource(packed, path)
		if err != OK:
			_warn("Kachel %s nicht gespeichert (%s)" % [key, error_string(err)])
		else:
			index[key] = [path, tile["rect"]]
		tile["root"].free()
	for n in [terrain, bld, objs]:
		if n != null:
			root.remove_child(n)
			n.free()
	var node = Node3D.new()
	node.name = TILES_NODE
	node.set_script(TILES)
	node.Tiles = index
	root.add_child(node)
	node.owner = root
	return index.size()

# Gebäude der Kachel je Block (BUILDING_BLOCK m, nach der Mitte des Gebäudes) und Material zu einem Netz (Performance-Fahrplan
# P6 D): Port Kalaires hatte ~2.450 Gebäude-Netze mit je mehreren Flächen, jede ein Draw-Call samt Verwaltung je Bild (Sicht,
# Lage, Befehl). Das Original lädt Gebäude ebenso in 64-m-Blöcken. Die Sichtweite (visibility_range) misst Godot zur Mitte
# des Netzes: jedes Netz trägt als Meta RANGE_EXTRA_META den größten Abstand der Mitte eines seiner Gebäude zu seiner eigenen
# Mitte, angelica_tiles.gd zählt ihn zur Weite dazu - so ist das Netz sichtbar, sobald eines seiner Gebäude es einzeln wäre
# (ohne ihn verschwand bei Sicht 3 ein Turm am Rand der Sicht). Die einzelnen Gebäude bleiben in <map>_buildings.scn.
# Danach: Buildings/Block_<x>_<z>/Netz_<n> -> [Netze vorher, nachher]
# Sammler für zusammengelegte Gebäude-Netze. Statt SurfaceTool: der las die Nachtfarben (CUSTOM0, damals RGBA8) nicht
# ("Extracting Byte/Half formats is not supported") und ließ sie weg - nachts wären die Gebäude schwarz (Licht-Fahrplan L2)
static func _merge_new() -> Dictionary:
	return {"pos": PackedVector3Array(), "nrm": PackedVector3Array(), "uv": PackedVector2Array(), "col": PackedColorArray(),
		"night": PackedFloat32Array(), "idx": PackedInt32Array()}

static func _merge_add(acc: Dictionary, mesh: Mesh, s: int, x: Transform3D) -> void:
	var a = mesh.surface_get_arrays(s)
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n = pos.size()
	var base = acc["pos"].size()
	acc["pos"].append_array(x * pos)
	var nrm = a[Mesh.ARRAY_NORMAL]
	if nrm is PackedVector3Array and nrm.size() == n:
		acc["nrm"].append_array(Transform3D(x.basis.inverse().transposed(), Vector3.ZERO) * nrm)
	else:
		var up = PackedVector3Array()
		up.resize(n)
		up.fill(Vector3.UP)
		acc["nrm"].append_array(up)
	var uv = a[Mesh.ARRAY_TEX_UV]
	if uv is PackedVector2Array and uv.size() == n:
		acc["uv"].append_array(uv)
	else:
		var z = PackedVector2Array()
		z.resize(n)
		acc["uv"].append_array(z)
	var col = a[Mesh.ARRAY_COLOR]
	if not (col is PackedColorArray and col.size() == n):
		col = PackedColorArray()
		col.resize(n)
		col.fill(Color(0.5, 0.5, 0.5))
	acc["col"].append_array(col)
	var night = a[Mesh.ARRAY_CUSTOM0]
	if night is PackedFloat32Array and night.size() == n:
		acc["night"].append_array(night)
	elif night is PackedByteArray and night.size() == n * 4: # älterer Import (RGBA8)
		acc["night"].append_array(Buildings.pack_night(night))
	else: # ohne Nachtfarben: wie Tag
		var nb = PackedByteArray()
		nb.resize(n * 4)
		for i in n:
			var c: Color = col[i]
			nb[i * 4] = c.r8
			nb[i * 4 + 1] = c.g8
			nb[i * 4 + 2] = c.b8
		acc["night"].append_array(Buildings.pack_night(nb))
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	if base > 0:
		idx = idx.duplicate()
		for i in idx.size():
			idx[i] += base
	acc["idx"].append_array(idx)

static func _merge_mesh(acc: Dictionary) -> ArrayMesh:
	if acc["pos"].is_empty():
		return null
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = acc["pos"]
	arrays[Mesh.ARRAY_NORMAL] = acc["nrm"]
	arrays[Mesh.ARRAY_TEX_UV] = acc["uv"]
	arrays[Mesh.ARRAY_COLOR] = acc["col"]
	arrays[Mesh.ARRAY_CUSTOM0] = acc["night"]
	arrays[Mesh.ARRAY_INDEX] = acc["idx"]
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | NIGHT_FORMAT)
	return mesh

func _merge_buildings(tile: Dictionary) -> Vector2i:
	var root: Node3D = tile["root"]
	var b: Node3D = root.get_node_or_null("Buildings")
	if b == null or BUILDING_BLOCK <= 0.0:
		return Vector2i.ZERO
	var r: Rect2 = tile["rect"]
	var n = ceili(r.size.x / BUILDING_BLOCK)
	var blocks = {} # "x_z" -> {Material-ID -> [Material, Sammler (_merge_add), Mitten]}
	var count = 0
	for mi in b.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		var x = _xform_to(mi, root)
		var c = x * mi.mesh.get_aabb().get_center()
		var bk = "%d_%d" % [clampi(floori((c.x - r.position.x) / BUILDING_BLOCK), 0, n - 1),
			clampi(floori((c.z - r.position.y) / BUILDING_BLOCK), 0, n - 1)]
		if not blocks.has(bk):
			blocks[bk] = {}
		for s in mi.mesh.get_surface_count():
			var mat = mi.get_surface_override_material(s)
			if mat == null:
				mat = mi.mesh.surface_get_material(s)
			var mk = mat.get_instance_id() if mat != null else 0
			if not blocks[bk].has(mk):
				blocks[bk][mk] = [mat, _merge_new(), PackedVector3Array()]
			_merge_add(blocks[bk][mk][1], mi.mesh, s, x)
			blocks[bk][mk][2].append(c)
		count += 1
	if count == 0:
		return Vector2i.ZERO
	for g in b.get_children():
		b.remove_child(g)
		g.free()
	var out = 0
	var keys = blocks.keys()
	keys.sort()
	for bk in keys:
		var block = Node3D.new()
		block.name = "Block_" + bk
		b.add_child(block)
		block.owner = root
		var i = 0
		for mk in blocks[bk]:
			var mesh: ArrayMesh = _merge_mesh(blocks[bk][mk][1]) # verdichtet wie die Gebäude (P7 G)
			if mesh == null or mesh.get_surface_count() == 0:
				continue
			mesh.surface_set_material(0, blocks[bk][mk][0])
			var nm = MeshInstance3D.new()
			nm.name = "Netz_%d" % i
			nm.mesh = mesh
			var mid = mesh.get_aabb().get_center()
			var extra = 0.0
			for bc in blocks[bk][mk][2]:
				extra = maxf(extra, bc.distance_to(mid))
			nm.set_meta(TILES.RANGE_EXTRA_META, snappedf(extra, 0.01))
			block.add_child(nm)
			nm.owner = root
			i += 1
			out += 1
	return Vector2i(count, out)

func _key(t: Dictionary, p: Vector3) -> String:
	var g: Vector2i = t["grid"]
	var c = clampi(floori((p.x - t["lo"].x) / t["size"]), 0, g.x - 1)
	var r = clampi(floori((p.z - t["lo"].y) / t["size"]), 0, g.y - 1)
	return "%d_%d" % [c, r]

func _tile(t: Dictionary, p: Vector3) -> Dictionary:
	return _tile_key(t, _key(t, p))

func _tile_key(t: Dictionary, key: String) -> Dictionary:
	if not t["tiles"].has(key):
		var cr = key.split("_")
		var tr = Node3D.new()
		tr.name = "Kachel_" + key
		tr.set_meta(GfxRefresh.STAMP_META, GfxRefresh.stamp()) # Effekte als Platzhalter (K1): der Client sucht keine Knoten-GFX darin
		t["tiles"][key] = {"root": tr, "rect": Rect2(t["lo"].x + int(cr[0]) * t["size"], t["lo"].y + int(cr[1]) * t["size"], t["size"], t["size"])}
	return t["tiles"][key]

# Teil-Knoten der Kachel (Terrain, Buildings, Objects - dieser mit dem Skript der Karten-Objekte)
func _part(tile: Dictionary, part: String) -> Node3D:
	var tr: Node3D = tile["root"]
	var n: Node3D = tr.get_node_or_null(part)
	if n == null:
		n = Node3D.new()
		n.name = part
		if part == "Objects":
			n.set_script(OBJECTS)
		tr.add_child(n)
		n.owner = tr
	return n

# Kollisions-Körper der Kachel: "Kollision" (Gelände) bzw. BUILDING_COLLISION (Gebäude - eigener Körper: die Geländehöhe
# des Clients schließt ihn beim Strahl nach unten aus, "stößt an ein Gebäude" fragt nach ihm, world_screen.gd)
func _collision(tile: Dictionary, body_name: String = "Kollision") -> StaticBody3D:
	var tr: Node3D = tile["root"]
	var b: StaticBody3D = tr.get_node_or_null(body_name)
	if b == null:
		b = StaticBody3D.new()
		b.name = body_name
		tr.add_child(b)
		b.owner = tr
	return b

# Knoten n unter new_parent hängen; was old_owner gehörte, gehört dann new_owner (innere Knoten eingebundener Szenen bleiben)
func _move(n: Node, new_parent: Node, new_owner: Node, old_owner: Node) -> void:
	n.get_parent().remove_child(n)
	new_parent.add_child(n)
	_reown(n, new_owner, old_owner)

func _reown(n: Node, new_owner: Node, old_owner: Node) -> void:
	n.owner = new_owner
	for c in n.get_children():
		if c.owner == old_owner:
			_reown(c, new_owner, old_owner)

# Lage von n relativ zu top (ohne Szenenbaum)
static func _xform_to(n: Node, top: Node) -> Transform3D:
	var x = Transform3D.IDENTITY
	var p = n
	while p != null and p != top:
		if p is Node3D:
			x = (p as Node3D).transform * x
		p = p.get_parent()
	return x

# Teildatei ohne Groß/Klein-Unterscheidung
func _find(path: String) -> String:
	var p = importer.files.resolve(path.get_file(), path.get_base_dir())
	return p if p != "" else path

# Raster eines Maskenbereichs (mask_grid + 1)² aus seinen Blöcken
func _area_mesh(t: Dictionary, by_pos: Dictionary, mr: int, mc: int) -> ArrayMesh:
	var bg: int = t["block_grid"]
	var mb: int = t["mask_block"]
	var n: int = t["mask_grid"]
	var g: float = t["grid_size"]
	var left: float = -t["width"] * 0.5
	var top: float = t["length"] * 0.5
	# Blöcke des Bereichs, fehlende -> kein Mesh
	var grid = []
	for bi in mb:
		var line = []
		for bj in mb:
			var blk = by_pos.get(Vector2i(mr * mb + bi, mc * mb + bj))
			if blk == null:
				return null
			line.append(blk)
		grid.append(line)
	var verts = PackedVector3Array()
	var uvs = PackedVector2Array()
	verts.resize((n + 1) * (n + 1))
	uvs.resize(verts.size())
	var k = 0
	for i in n + 1:
		var bi = mini(i / bg, mb - 1)
		var li = i - bi * bg
		var z = top - (mr * n + i) * g
		for j in n + 1:
			var bj = mini(j / bg, mb - 1)
			var lj = j - bj * bg
			var blk = grid[bi][bj]
			var v = li * (bg + 1) + lj
			verts[k] = Vector3(left + (mc * n + j) * g, blk["heights"][v], z)
			uvs[k] = Vector2(float(j) / n, float(i) / n)
			k += 1
	# Normalen aus dem Höhenraster (zentrale Differenzen, am Rand einseitig): Echtzeit-Licht der Sonne (Licht-Fahrplan L5)
	var normals = PackedVector3Array()
	normals.resize(verts.size())
	for i in n + 1:
		for j in n + 1:
			var hl = verts[i * (n + 1) + maxi(j - 1, 0)].y
			var hr = verts[i * (n + 1) + mini(j + 1, n)].y
			var hu = verts[maxi(i - 1, 0) * (n + 1) + j].y
			var hd = verts[mini(i + 1, n) * (n + 1) + j].y
			var dx = (hr - hl) / (g * float(mini(j + 1, n) - maxi(j - 1, 0)))
			var dz = (hu - hd) / (g * float(mini(i + 1, n) - maxi(i - 1, 0))) # Zeilen laufen nach -Z
			normals[i * (n + 1) + j] = Vector3(-dx, 1.0, -dz).normalized()
	# Godot: Vorderseite im Uhrzeigersinn (von oben gesehen)
	var indices = PackedInt32Array()
	indices.resize(n * n * 6)
	var c = 0
	for i in n:
		for j in n:
			if grid[mini(i / bg, mb - 1)][mini(j / bg, mb - 1)]["flags"] & T2BKFLAG_NORENDER:
				continue
			var a = i * (n + 1) + j
			var b = a + 1
			var d = a + n + 1
			indices[c] = a
			indices[c + 1] = d
			indices[c + 2] = b
			indices[c + 3] = b
			indices[c + 4] = d
			indices[c + 5] = d + 1
			c += 6
	if c == 0:
		return null
	indices.resize(c)
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	# Normalen für die Sonne (L5; P7 G hatte sie weggelassen, als das Gelände noch ohne Licht zeichnete); nicht verdichtet: das
	# Höhenfeld (angelica_heightfield.gd) und die Verdecker lesen die genauen Rasterpunkte
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _area_material(t: Dictionary, masks: Dictionary, a: int, lightmap: Image, lightmap_n: Image, layer_array: Texture2DArray, min_height: float) -> ShaderMaterial:
	var area: Array = masks["areas"][a]
	if area.size() > MAX_LAYERS:
		_warn("Maskenbereich mit %d Ebenen, nur %d genutzt" % [area.size(), MAX_LAYERS])
	var count = mini(area.size(), MAX_LAYERS)
	var index = PackedInt32Array()
	var uv = PackedVector4Array()
	var mask_images = []
	for i in MAX_LAYERS:
		var li = area[i]["layer"] if i < count else -1
		var layer = masks["layers"][li] if li >= 0 and li < masks["layers"].size() else {}
		index.append(clampi(int(layer.get("texture", 0)), 0, maxi(0, t["num_texture"] - 1)))
		uv.append(Vector4(layer.get("u_scale", 1.0), layer.get("v_scale", 1.0), layer.get("axis", 1), 0.0))
		if i > 0 and i < count:
			var size: int = layer.get("mask_size", 0)
			var data: PackedByteArray = area[i]["mask"]
			var img: Image
			if size > 0 and data.size() == size * size:
				img = Image.create_from_data(size, size, false, Image.FORMAT_L8, data)
			else:
				img = Image.create(maxi(size, 4), maxi(size, 4), false, Image.FORMAT_L8)
			mask_images.append(img)
	# Alle Masken gleich groß (A3DTerrain2LoaderB: eine Maskengröße je Map)
	if mask_images.is_empty():
		mask_images.append(Image.create(4, 4, false, Image.FORMAT_L8))
	var mask_size = mask_images[0].get_size()
	for img in mask_images:
		if img.get_size() != mask_size:
			img.resize(mask_size.x, mask_size.y)
		img.generate_mipmaps()
	var mask_array = TextureArray.new()
	mask_array.layer_images = mask_images

	var mat = ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("layer_textures", layer_array)
	mat.set_shader_parameter("layer_masks", mask_array)
	mat.set_shader_parameter("layer_count", count)
	mat.set_shader_parameter("layer_index", index)
	mat.set_shader_parameter("layer_uv", uv)
	mat.set_shader_parameter("min_height", min_height)
	mat.set_shader_parameter("has_normals", true) # Normalen im Netz (L5)
	if lightmap != null and not lightmap.is_empty():
		mat.set_shader_parameter("lightmap", _lightmap_texture(lightmap))
		if lightmap_n != null and not lightmap_n.is_empty():
			mat.set_shader_parameter("lightmap_night", _lightmap_texture(lightmap_n))
			mat.set_shader_parameter("has_night", true)
	else:
		mat.set_shader_parameter("use_lightmap", false)
	return mat

# Lightmap mit Mipmaps, DXT1
static func _lightmap_texture(img: Image) -> ImageTexture:
	if img.is_compressed():
		img.decompress()
	img.generate_mipmaps()
	img.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
	return ImageTexture.create_from_image(img)

# Alle Bodentexturen der Map als ein Array: gleiche Größe (größte, höchstens MAX_TEXTURE_SIZE),
# RGB mit Mipmaps, DXT1. Das Alpha der Bodentexturen (Glanz) bleibt ungenutzt.
func _layer_texture_array(t: Dictionary) -> Texture2DArray:
	var images = []
	var size = 64
	var builder = importer.new_builder()
	for name in t["textures"]:
		var src = importer.find_game_file(name)
		var img: Image = builder.image_file(src) if src != "" else null
		if img == null or img.is_empty():
			_warn("Bodentextur " + name + " nicht gefunden")
			img = Image.create(64, 64, false, Image.FORMAT_RGB8)
			img.fill(Color(0.5, 0.5, 0.5))
		if img.is_compressed():
			img.decompress()
		img.clear_mipmaps()
		img.convert(Image.FORMAT_RGB8)
		size = maxi(size, mini(MAX_TEXTURE_SIZE, maxi(img.get_width(), img.get_height())))
		images.append(img)
	if images.is_empty():
		var img = Image.create(64, 64, false, Image.FORMAT_RGB8)
		img.fill(Color(0.5, 0.5, 0.5))
		images.append(img)
	size = nearest_po2(size)
	for img in images:
		if img.get_width() != size or img.get_height() != size:
			img.resize(size, size, Image.INTERPOLATE_CUBIC)
		img.generate_mipmaps()
		img.compress(Image.COMPRESS_S3TC, Image.COMPRESS_SOURCE_SRGB)
	# Das Array braucht ein Format für alle: scheitert das Packen einmal, alle ungepackt
	for img in images:
		if img.get_format() != images[0].get_format():
			for other in images:
				if other.is_compressed():
					other.decompress()
				other.convert(Image.FORMAT_RGB8)
			break
	var arr = TextureArray.new()
	arr.layer_images = images
	return arr
