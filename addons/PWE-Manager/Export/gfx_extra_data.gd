@tool
extends RefCounted

# ====================================================
# Werte, die eine GFX braucht, die aber nicht in der .gfx stehen (client_gfx.gd with_data schreibt sie als Zeilen in den Text der
# Pakete, die native Laufzeit liest nur ihn). Bis K5 Teil der Knoten-Technik (create_id_122.gd, create_id_220.gd, gfx_phys_220.gd).
#   mesh_samples(Netz, Zufallskern)     GFXELEMENTID 122 (A3DMultiPlaneEmitter): Partikel entstehen auf den Dreiecken eines
#                                       Referenzmodells -> SAMPLE_COUNT flächengewichtete Zufallspunkte [Orte, Normalen]
#   ref_mesh(RefModel)                  das Netz dazu (gfx\Models\<RefModel>, gfx_sources.gd), null = fehlt
#   phys_values(.gfx-Datei, PhysDesc)   GFXELEMENTID 220 (A3DPhysEmitter): Werte aus der .gphy neben der GFX in der Reihenfolge
#                                       von phys.rs; {"values": [...], "found": gefunden, "sph": nutzt Partikel-Wechselwirkung}
# .gphy (A3DGFXPhysDataMan::LoadPhys): "yhpg", Version, Anzahl, je Eintrag: Typ (0 = Fluid), Name (Länge + Text),
# APhysXFluidParameters (132 Byte), APhysXFluidEmitterParameters (104 Byte), Fluid-Objekt-Typ (0 = normal, 1 = orientiert
# + 16 Byte). Ohne Eintrag gelten die PhysX-Standardwerte (A3DPhysFluidSyncData::SetInitParameters).
# ====================================================

const Parser = preload("../GFX/gfx_parser.gd")
const Sources = preload("../GFX/gfx_sources.gd")

const SAMPLE_COUNT = 128
const GPHY_MAGIC = "yhpg"
const FLUID_PARAM_BYTES = 132
const EMITTER_PARAM_BYTES = 104
const ORIENT_CREATOR_BYTES = 16
const MAX_POOL = 1024 # A3DPhysEmitter::s_MaxSupportParticleNum

# PhysX-Flags (NxFluidDesc.h / NxFluidEmitterDesc.h)
const NX_F_SPH = 1
const NX_F_STATIC = 1
const NX_FF_DISABLE_GRAVITY = 2
const NX_FEF_ENABLED = 16


# ====================================================
# 122: PUNKTE AUF EINEM REFERENZMODELL
# ====================================================
static func ref_mesh(ref_model: String) -> Mesh:
	if ref_model == "":
		return null
	var scene: PackedScene = Sources.model(ref_model)
	if scene == null:
		return null
	var inst = scene.instantiate()
	var found = _find_mesh(inst)
	inst.free()
	return found

static func _find_mesh(node: Node) -> Mesh:
	if node is MeshInstance3D and node.mesh != null:
		return node.mesh
	for child in node.get_children():
		var m = _find_mesh(child)
		if m != null:
			return m
	return null

# -> [Punkte, Normalen], flächengewichtet wie CalcPlanePortion / RandDecidePlane / RandGenVert
static func mesh_samples(mesh: Mesh, seed_value: int) -> Array:
	var tris = []
	var cumulative = PackedFloat32Array()
	var total_area = 0.0
	for s in range(mesh.get_surface_count()):
		var arrays = mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices = arrays[Mesh.ARRAY_INDEX]
		var has_indices = indices != null and indices.size() > 0
		var count = indices.size() if has_indices else verts.size()
		for t in range(0, count - 2, 3):
			var v1 = verts[indices[t]] if has_indices else verts[t]
			var v2 = verts[indices[t + 1]] if has_indices else verts[t + 1]
			var v3 = verts[indices[t + 2]] if has_indices else verts[t + 2]
			# norm = CrossProduct(v2 - v1, v3 - v1), Fläche = |norm| / 2
			var norm = (v2 - v1).cross(v3 - v1)
			var area = norm.length() * 0.5
			if area <= 0.0:
				continue
			total_area += area
			cumulative.append(total_area)
			tris.append([v1, v2, v3, norm.normalized()])
	var points = PackedVector3Array()
	var normals = PackedVector3Array()
	if tris.is_empty():
		return [points, normals]
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in range(SAMPLE_COUNT):
		var tri = tris[mini(cumulative.bsearch(rng.randf() * total_area), tris.size() - 1)]
		var r1 = rng.randf()
		var r2 = rng.randf()
		if r1 + r2 > 1.0: # Parallelogramm-Trick: Punkt außerhalb -> an der Diagonale spiegeln
			r1 = 1.0 - r1
			r2 = 1.0 - r2
		points.append(tri[0] + (tri[1] - tri[0]) * r1 + (tri[2] - tri[0]) * r2)
		normals.append(tri[3])
	return [points, normals]


# ====================================================
# 220: PHYSIK-WERTE AUS DER .gphy
# ====================================================
static func phys_values(gfx_file: String, desc: String) -> Dictionary:
	var gphy = _find_nocase(gfx_file.get_base_dir(), gfx_file.get_file().get_basename() + ".gphy")
	var p = read_gphy(gphy, desc) if gphy != "" else {}
	var rest_spacing = 1.0 / maxf(0.001, float(p.get("rest_per_meter", 10.0)))
	var pose: Transform3D = p.get("pose", Transform3D.IDENTITY)
	var b = pose.basis
	return {"found": not p.is_empty(), "sph": (int(p.get("sim_method", 2)) & NX_F_SPH) != 0, "values": [
		mini(int(p.get("max_particles", 1000)), MAX_POOL),
		float(p.get("motion_limit_mult", 3.6)) * rest_spacing,
		float(p.get("collision_dist_mult", 0.12)) * rest_spacing,
		float(p.get("damping", 0.0)),
		p.get("ext_acc", Vector3.ZERO),
		float(p.get("restitution", 0.5)),
		float(p.get("dyn_friction", 0.05)),
		(int(p.get("fluid_flags", 9)) & NX_FF_DISABLE_GRAVITY) != 0,
		(int(p.get("collision_method", 3)) & NX_F_STATIC) != 0, # Boden
		b.x, b.y, b.z, pose.origin,
		1 if int(p.get("shape", 2)) == 1 else 2, # 1 Rechteck, 2 Ellipse
		p.get("dim", Vector2(0.25, 0.25)),
		p.get("random_pos", Vector3(0.05, 0.05, 0.05)),
		float(p.get("random_angle", 0.5)),
		float(p.get("velocity", 5.0)),
		int(p.get("emitter_max", 0)),
		float(p.get("rate", 100.0)),
		float(p.get("lifetime", 10.0)),
		(int(p.get("emitter_flags", NX_FEF_ENABLED)) & NX_FEF_ENABLED) != 0]}

# Datei ohne Groß / Klein-Unterscheidung, "" = fehlt
static func _find_nocase(dir: String, file_name: String) -> String:
	var want = file_name.to_lower()
	for f in Parser._decoder().list_dir(dir)["files"]:
		if f.to_lower() == want:
			return dir.path_join(f)
	return ""

# Eintrag desc der .gphy ({} = nicht gefunden / unlesbar)
static func read_gphy(path: String, desc: String) -> Dictionary:
	var b: PackedByteArray = Parser._decoder().get_bytes(path)
	if b.size() < 12 or b.slice(0, 4).get_string_from_ascii() != GPHY_MAGIC:
		return {}
	var count = b.decode_u32(8)
	var o = 12
	for k in range(count):
		if o + 8 > b.size():
			return {}
		var sync_type = b.decode_u32(o)
		var name_len = b.decode_u32(o + 4)
		var entry_name = b.slice(o + 8, o + 8 + name_len).get_string_from_utf8()
		o += 8 + name_len
		if sync_type != 0 or o + FLUID_PARAM_BYTES + EMITTER_PARAM_BYTES + 4 > b.size():
			return {} # nur Fluid-Einträge bekannt
		var entry = _decode_fluid(b, o)
		o += FLUID_PARAM_BYTES
		entry.merge(_decode_emitter(b, o))
		o += EMITTER_PARAM_BYTES
		var object_type = b.decode_u32(o)
		o += 4
		if object_type == 1:
			o += ORIENT_CREATOR_BYTES
		if entry_name == desc:
			return entry
	return {}

# APhysXFluidParameters
static func _decode_fluid(b: PackedByteArray, o: int) -> Dictionary:
	var f = func(i: int) -> float: return b.decode_float(o + 4 * i)
	var u = func(i: int) -> int: return b.decode_u32(o + 4 * i)
	return {
		"max_particles": u.call(0), "rest_per_meter": f.call(2), "motion_limit_mult": f.call(5),
		"collision_dist_mult": f.call(6), "damping": f.call(11), "ext_acc": Vector3(f.call(13), f.call(14), f.call(15)),
		"restitution": f.call(20), "dyn_friction": f.call(21),
		"sim_method": u.call(29), "collision_method": u.call(30), "fluid_flags": u.call(32),
	}

# APhysXFluidEmitterParameters (NxMat34: Zeilen der Drehung, dann Position)
static func _decode_emitter(b: PackedByteArray, o: int) -> Dictionary:
	var f = func(i: int) -> float: return b.decode_float(o + 4 * i)
	var u = func(i: int) -> int: return b.decode_u32(o + 4 * i)
	var basis = Basis(Vector3(f.call(0), f.call(3), f.call(6)), Vector3(f.call(1), f.call(4), f.call(7)), Vector3(f.call(2), f.call(5), f.call(8)))
	return {
		"pose": Transform3D(basis, Vector3(f.call(9), f.call(10), f.call(11))),
		"emitter_max": u.call(13), "shape": u.call(14), "dim": Vector2(f.call(15), f.call(16)),
		"random_pos": Vector3(f.call(17), f.call(18), f.call(19)), "random_angle": f.call(20), "velocity": f.call(21),
		"rate": f.call(22), "lifetime": f.call(23), "emitter_flags": u.call(25),
	}
