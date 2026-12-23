@tool
extends RefCounted

# ====================================================
# GFX-Pakete für den Client (Leiste EXPORT, Performance-Fahrplan 3 X2), aufgerufen von export_job.gd --job=gfx_pakete.
# Übersetzt jede GFX der Spieldaten (gfx\; eine geänderte Fassung aus res://GFX_Edit geht vor, gfx_sources.gd) mit der
# nativen Laufzeit (FwGfxPackBuilder, Runtime/rust) und schreibt je Gruppe ein Paket (Format X1, Runtime/rust/src/pack.rs):
#   fertigkeiten  GFX der Spieler-Fertigkeiten (Data/skill_gfx.json, dieselbe Liste wie game/client/fx_store.gd)
#   uebrige       alle anderen GFX der Spieldaten (Maps, NPCs, Waffen, Oberfläche ...) und neue GFX, die es nur in
#                 GFX_Edit gibt
# nach OUT_DIR/<Gruppe>.fwgx (Runtime/fw_gfx.gd PACK_DIR). OUT_DIR liegt unter res://ECM_Import und kommt so ins
# Daten-Paket; der Client öffnet die Pakete mit fw_gfx.gd open_group. Im Paket stehen nur GFX, die ganz nativ laufen - seit S3k
# (2026-12-22) alle der Spieldaten; eine GFX mit einer Element-Art, die der Übersetzer nicht kennt (z.B. in GFX_Edit), zeigt
# der Client seit K1 (2026-12-23) nicht - sie steht mit ihrem Grund im Bericht. Container (200) zählen nur, wenn ihre Unter-GFX (über alle Ebenen,
# in irgendeiner Gruppe) auch im Paket steht (FwGfxPackBuilder.close nach dem Übersetzen aller Gruppen).
# Bericht REPORT: je Gruppe Anzahlen, die Gründe (je GFX einmal gezählt; "allein" = der einzige Grund dieser GFX, also
# was C2 als Nächstes freischalten würde) und jede nicht native GFX mit ihren Gründen.
#   convert(root)                   alles wie oben -> {"text"} oder {"error"}; warnings / written danach
#   with_data(text, file, importer)  Text einer GFX samt Werten aus anderen Dateien (RefModel 122, .gphy 220) als Zeilen
#                                    RefPoint / PhysParams, die nur der Übersetzer kennt
#   build(groups, importer, out_dir) {Gruppe: [GfxPath]} -> {Gruppe: Ergebnis} (auch für Tests mit kleinen Listen)
#   convert_assets(importer, packs)  Texturen, Modelle (160 / 230) und Klänge (170) der Pakete, die noch keine Datei unter
#                                    res://ECM_Import haben, umwandeln: der exportierte Client hat keine Spieldaten und lädt
#                                    alles umgewandelt (ecm_importer.gd converted_texture / converted_model / source_sound);
#                                    ohne Textur zeigte er die GFX nicht
#   write_files(importer, packs, out) welche dieser Dateien jede GFX braucht -> OUT_DIR/dateien.bin (Runtime/fw_gfx_files.gd):
#                                    die Lade-Threads holen sie mit der Kachel bzw. dem Modell
#   pack_one(GfxPath, importer)      kleines Paket mit einer einzelnen GFX (Runtime/fw_gfx.gd provide: Projekt ohne EXPORT, Editor)
# ====================================================

const Importer = preload("../ECM/ecm_importer.gd")
const Sources = preload("../GFX/gfx_sources.gd")
const Parser = preload("../GFX/gfx_parser.gd")
const SafeWrite = preload("../ECM/safe_write.gd")
const GfxRefresh = preload("../ECM/gfx_refresh.gd")
const Native = preload("../Runtime/fw_gfx.gd")
const Files = preload("../Runtime/fw_gfx_files.gd")
const BUILDER = "FwGfxPackBuilder"
const RUNTIME = "FwGfxRuntime"
const SKILL_LIST = "res://addons/PWE-Manager/Data/skill_gfx.json"
const OUT_DIR = Native.PACK_DIR
const EXT = Native.PACK_EXT
const PlaneEmitter = preload("../GFX/create_id_122.gd")
const PhysEmitter = preload("../GFX/create_id_220.gd")
const PhysDriver = preload("../GFX/gfx_phys_220.gd")
const GROUP_SKILLS = "fertigkeiten" # Native.GROUPS
const GROUP_OTHER = "uebrige"
const REPORT = "res://Export/logs/gfx_pakete_bericht.txt"
const TOP_REASONS = 6 # Gründe in der Zeile fürs Protokoll
const CLOSED_PREFIX = "Container: Unter-GFX " # Grund aus FwGfxPackBuilder.close (compile.rs close_programs)
const CLOSED_REASON = "Container: Unter-GFX nicht nativ"

var warnings: Array = []
var _ref_points = {} # RefModel (122) -> [Orte, Normalen]
var written: Array = []
var _reason_re = RegEx.create_from_string("^Element \\d+ \\(.*\\): (.*)$")


static func available() -> bool:
	return ClassDB.class_exists(BUILDER)

static func pack_path(group: String, out_dir: String = OUT_DIR) -> String:
	return out_dir.path_join("%s.%s" % [group, EXT])

static func norm(p: String) -> String:
	return p.strip_edges().replace("\\", "/").to_lower()

# Stand der Eingaben außer den Spieldaten: Übersetzer, Fertigkeits-Liste, geänderte GFX (Pfad, Größe, Zeit) -> Text
static func input_stamp() -> String:
	if not ClassDB.class_exists(RUNTIME):
		return ""
	var parts = [str(ClassDB.class_call_static(RUNTIME, "compiler_id")), FileAccess.get_md5(SKILL_LIST)]
	var edited = []
	_edited_files(Sources.EDIT_DIR, edited)
	edited.sort()
	for f in edited:
		parts.append("%s|%d|%d" % [f, FileAccess.open(f, FileAccess.READ).get_length(), FileAccess.get_modified_time(f)])
	return "|".join(parts).md5_text()

static func _edited_files(dir: String, out: Array) -> void:
	var d = DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.get_extension().to_lower() == "gfx":
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		_edited_files(dir.path_join(sub), out)


func convert(root: String) -> Dictionary:
	if not available():
		return {"error": "native Laufzeit nicht geladen (Runtime/fw_gfx.gdextension - Projekt einmal im Editor öffnen)"}
	var t0 = Time.get_ticks_msec()
	var importer = Importer.new(root)
	var gfx_dir: String = importer.find_game_dir("gfx")
	if gfx_dir == "":
		return {"error": "gfx-Ordner nicht in den Spieldaten unter " + root}
	# alle GFX: Spieldaten, dann neue nur in GFX_Edit (kleingeschrieben -> Pfad wie in den Spieldaten)
	var all = {}
	_walk(importer, gfx_dir, "", all)
	Sources.forget_edited()
	Sources.edited_gfx("") # Ordner GFX_Edit einmal lesen
	for key in Sources._edited:
		if not all.has(key):
			all[key] = key
	var skill_keys = {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(SKILL_LIST)) if FileAccess.file_exists(SKILL_LIST) else null
	if not d is Dictionary:
		return {"error": SKILL_LIST + " fehlt oder ist nicht lesbar"}
	var groups = {GROUP_SKILLS: [], GROUP_OTHER: []}
	for g in d.get("gfx", []):
		var k = norm(str(g))
		if skill_keys.has(k):
			continue
		skill_keys[k] = true
		groups[GROUP_SKILLS].append(all.get(k, str(g)))
	for k in all:
		if not skill_keys.has(k):
			groups[GROUP_OTHER].append(all[k])
	groups[GROUP_OTHER].sort()
	var res = build(groups, importer, OUT_DIR)
	if res.has("error"):
		return res
	var packs = []
	for group in groups:
		packs.append(Native.open_pack(FileAccess.get_file_as_bytes(res[group]["path"])))
	var assets = convert_assets(importer, packs)
	var files_err = write_files(importer, packs, Files.FILE)
	if files_err != "":
		return {"error": files_err}
	var lines = PackedStringArray()
	var summary = []
	for group in groups:
		var r: Dictionary = res[group]
		summary.append("%s %d von %d nativ (%.0f KB)" % [group, r["count"], r["total"], r["bytes"] / 1024.0])
		lines.append_array(_report_group(group, r))
	summary.append("Texturen %d / %d umgewandelt, Modelle %d / %d, Klänge %d / %d" % [assets["textures_new"], assets["textures"],
		assets["models_new"], assets["models"], assets["sounds_new"], assets["sounds"]])
	lines.append("=== Dateien der Pakete: %d Texturen (%d neu umgewandelt, %d fehlen), %d Modelle (%d neu, %d fehlen), %d Klänge (%d neu, %d fehlen)" % [
		assets["textures"], assets["textures_new"], assets["textures_missing"].size(), assets["models"], assets["models_new"],
		assets["models_missing"].size(), assets["sounds"], assets["sounds_new"], assets["sounds_missing"].size()])
	for t in assets["textures_missing"]:
		lines.append("TEXTUR FEHLT  " + str(t))
	for m in assets["models_missing"]:
		lines.append("MODELL FEHLT  " + str(m))
	for m in assets["sounds_missing"]:
		lines.append("KLANG FEHLT  " + str(m))
	var report_err = _write_report(lines)
	if report_err != "":
		warnings.append(report_err)
	return {"text": "%s, %d ms" % [", ".join(summary), Time.get_ticks_msec() - t0]}

# Texturen, Modelle und Klänge der Pakete ohne umgewandelte Datei mit dem Importer (nicht runtime: schreibt unter
# res://ECM_Import) umwandeln -> {textures, textures_new, textures_missing: [Pfad], ebenso models und sounds}
func convert_assets(importer, packs: Array) -> Dictionary:
	var out = {"textures": 0, "textures_new": 0, "textures_missing": [], "models": 0, "models_new": 0, "models_missing": [],
		"sounds": 0, "sounds_new": 0, "sounds_missing": []}
	var fx: Node = ClassDB.instantiate(Native.MANAGER) if ClassDB.class_exists(Native.MANAGER) else null
	var tex = {}
	var models = {}
	var ecms = {}
	var sounds = {}
	for pack in packs:
		if pack == null:
			continue
		for t in pack.textures():
			tex[str(t)] = true
		for w in pack.sounds():
			sounds[str(w)] = true
		if fx != null:
			fx.add_pack(pack)
			for p in pack.paths():
				# samt der Modelle, die als Kopie an Partikeln hängen (S3h, "<GFX>#n"), und der ECModels 230 (S3k)
				for q in [p] + Array(fx.sub_paths(p)).filter(func(s): return s.contains("#")):
					for info in fx.model_infos(q):
						(ecms if bool(info.get("ecm", false)) else models)[str(info.get("path", ""))] = true
	if fx != null:
		fx.free()
	models.erase("")
	for t in tex:
		out["textures"] += 1
		var src: String = importer.find_game_file("gfx/textures/" + t)
		if src == "" or src.get_extension().to_lower() == "sdr":
			out["textures_missing"].append(t)
		elif importer.converted_texture(src) == "":
			importer.source_texture(t)
			_collect(importer)
			if importer.converted_texture(src) != "":
				out["textures_new"] += 1
			else:
				out["textures_missing"].append(t)
	# Stufe-1-Texturen der Modell-Pixel-Shader ohne ShaderTex (S3f Teil 2, gfx_parser.gd EPS_STAGE1_TEX: shaders/textures/...)
	for rel in Parser.EPS_STAGE1_TEX.values():
		var gsrc: String = importer.find_game_file(str(rel))
		if gsrc != "" and importer.converted_texture(gsrc) == "":
			importer.source_game_texture(str(rel))
			_collect(importer)
	for m in models:
		out["models"] += 1
		var src: String = importer._model_source(m)
		if src == "":
			out["models_missing"].append(m)
		elif importer.converted_model(src) == "":
			importer.source_model(m)
			_collect(importer) # jeder Modell-Import setzt die Listen des Importers zurück
			if importer.converted_model(src) != "":
				out["models_new"] += 1
			else:
				out["models_missing"].append(m)
	for m in ecms:
		out["models"] += 1
		var src: String = importer.find_game_file(m)
		if src == "" or src.get_extension().to_lower() != "ecm":
			out["models_missing"].append(m)
			continue
		var conv: String = importer.converted_ecm(src)
		var old = load(conv) as PackedScene if conv != "" else null
		if old != null and Native._root_meta(old, "action_seq", null) != null and not GfxRefresh.outdated(old):
			continue # Szenen vor S3k haben die Folge der Grundaktionen noch nicht, die vor K1 Knoten-GFX statt Platzhalter
		var scene = importer.source_ecm(m)["scene"]
		_collect(importer)
		if scene != null:
			out["models_new"] += 1
		else:
			out["models_missing"].append(m)
	# Klänge 170: bis K1 entstanden sie mit den Knoten-Szenen
	for w in sounds:
		out["sounds"] += 1
		if _sound_file(importer, w) != "":
			continue
		importer.source_sound(w)
		_collect(importer)
		if _sound_file(importer, w) != "":
			out["sounds_new"] += 1
		else:
			out["sounds_missing"].append(w)
	return out

# Umgewandelte Datei eines Klangs (ecm_importer.gd source_sound), "" = keine
static func _sound_file(importer, sound_path: String) -> String:
	var src: String = importer.find_game_file("sfx/" + sound_path.strip_edges())
	var conv: String = importer.out_path(src, "_sfx.res") if src != "" else ""
	return conv if conv != "" and ResourceLoader.exists(conv) else ""

# Kleines Paket mit einer GFX samt den Kopien-Programmen ihrer DummyEle (leer = fehlt oder nicht übersetzbar, dann ein Hinweis);
# Unter-GFX (Container) holt fw_gfx.gd prepare einzeln nach
func pack_one(gfx_path: String, importer) -> PackedByteArray:
	if not available() or importer == null:
		return PackedByteArray()
	var file: String = importer.gfx_source(gfx_path)
	if file == "":
		push_warning("GFX %s nicht in den Spieldaten" % gfx_path)
		return PackedByteArray()
	var builder: RefCounted = ClassDB.instantiate(BUILDER)
	var problems: PackedStringArray = builder.add(gfx_path, with_data("\n".join(Parser._decoder().read_lines(file)), file, importer))
	for w in warnings:
		push_warning(w)
	if not problems.is_empty():
		push_warning("GFX %s nicht spielbar: %s" % [gfx_path, " | ".join(problems)])
		return PackedByteArray()
	return builder.finish()

# Umgewandelte Dateien jeder GFX der Pakete (Texturen, Modelle, Klänge, samt denen ihrer Unter-GFX) nach path (Aufbau:
# Runtime/fw_gfx_files.gd) -> "" / Fehler
func write_files(importer, packs: Array, path: String) -> String:
	var fx: Node = ClassDB.instantiate(Native.MANAGER) if ClassDB.class_exists(Native.MANAGER) else null
	if fx == null:
		return "native Laufzeit nicht geladen"
	for pack in packs:
		if pack != null:
			fx.add_pack(pack)
	var ctx = {"fx": fx, "importer": importer, "files": {}, "own": {}, "conv": {}}
	var first = {}
	var list = PackedInt32Array()
	for pack in packs:
		for p in pack.paths() if pack != null else []:
			var ids = {}
			_files_of(ctx, str(p), ids, {})
			if ids.is_empty():
				continue
			first[Files.key(str(p))] = list.size()
			list.append(ids.size())
			list.append_array(PackedInt32Array(ids.keys()))
	fx.free()
	var data = var_to_bytes({"files": PackedStringArray(ctx["files"].keys()), "first": first, "list": list})
	var size = PackedByteArray()
	size.resize(4)
	size.encode_u32(0, data.size())
	var err = SafeWrite.store_bytes(path, size + data) # wie FileAccess.store_var: Länge, dann der Wert
	Files.forget()
	if err != OK:
		return "%s nicht geschrieben (%s)" % [path, error_string(err)]
	written.append(path)
	return ""

# Nummern der Dateien von p und seinen Unter-GFX (auch der GFX an seinen ECModels) -> ids
func _files_of(ctx: Dictionary, p: String, ids: Dictionary, seen: Dictionary) -> void:
	var k = Files.key(p)
	if seen.has(k):
		return
	seen[k] = true
	if not ctx["own"].has(k):
		ctx["own"][k] = _own_files(ctx, p)
	var own: Array = ctx["own"][k]
	for i in own[0]:
		ids[i] = true
	for sub in own[1]:
		_files_of(ctx, sub, ids, seen)

# Eine GFX allein -> [[Nummern ihrer Dateien], [Unter-GFX]]
func _own_files(ctx: Dictionary, p: String) -> Array:
	var fx = ctx["fx"]
	var importer = ctx["importer"]
	var files = {}
	var subs = Array(fx.sub_paths(p))
	var infos: Array = fx.element_infos(p)
	for s in fx.copy_subs(p):
		infos = infos + fx.copy_infos(s)
	for info in infos:
		files[_tex_file(ctx, str(info.get("texture", "")))] = true
		files[_tex_file(ctx, str(info.get("shader", {}).get("tex", "")))] = true
	for info in fx.model_infos(p):
		files[_tex_file(ctx, str(info.get("shader", {}).get("tex", "")))] = true
		var m = str(info.get("path", ""))
		if m == "":
			continue
		if not bool(info.get("ecm", false)):
			var src: String = importer._model_source(m)
			files[importer.converted_model(src) if src != "" else ""] = true
			continue
		var esrc: String = importer.find_game_file(m)
		var conv: String = importer.converted_ecm(esrc) if esrc != "" else ""
		files[conv] = true
		if conv != "":
			var packed = load(conv) as PackedScene
			subs.append_array(Files.paths_of(packed).keys())
			for e in Native._root_meta(packed, "action_events", {}).get(str(info.get("act", "")), []):
				if int(e["type"]) == 100 and not e["files"].is_empty():
					subs.append(str(e["files"][0]))
	for per in fx.sound_paths(p):
		for w in per:
			files[_sound_file(importer, str(w))] = true
	files.erase("")
	var ids = []
	for f in files:
		if not ctx["files"].has(f):
			ctx["files"][f] = ctx["files"].size()
		ids.append(ctx["files"][f])
	return [ids, subs]

func _tex_file(ctx: Dictionary, tex: String) -> String:
	if tex == "":
		return ""
	var k = norm(tex)
	if not ctx["conv"].has(k):
		var src: String = ctx["importer"].find_game_file("gfx/textures/" + tex)
		ctx["conv"][k] = ctx["importer"].converted_texture(src) if src != "" else ""
	return ctx["conv"][k]

func _collect(importer) -> void:
	for w in importer.warnings:
		if not w in warnings:
			warnings.append(w)
	importer.warnings.clear()
	for f in importer.written:
		if not f in written:
			written.append(f)
	importer.written.clear()

# Daten, die nicht in der .gfx stehen, als Zeilen ins Element (S3k; die Laufzeit liest nur den Text):
#   RefModel (122)   Stichproben auf den Flächen des Modells wie create_id_122.gd: "RefPoint: x, y, z, nx, ny, nz"
#   PhysDesc (220)   Werte aus der .gphy neben der GFX wie create_id_220.gd: "PhysParams: ..." (Reihenfolge: phys.rs)
func with_data(text: String, file: String, importer) -> String:
	if not text.contains("\nRefModel: ") and not text.contains("\nPhysDesc: "):
		return text
	var out = PackedStringArray()
	for line in text.split("\n"):
		out.append(line)
		if line.begins_with("RefModel: "):
			out.append_array(ref_lines(line.trim_prefix("RefModel: ").strip_edges(), importer))
		elif line.begins_with("PhysDesc: "):
			out.append(phys_line(file, line.trim_prefix("PhysDesc: ").strip_edges()))
	return "\n".join(out)

func ref_lines(ref_model: String, importer) -> PackedStringArray:
	var out = PackedStringArray()
	if ref_model == "":
		return out
	if not _ref_points.has(ref_model):
		var gen = PlaneEmitter.new()
		var mesh: Mesh
		if ref_model.get_extension().to_lower() == "mox": # A3DMultiPlaneEmitter::LoadMox: Pfad unter models\, genau ein Netz
			var src: String = importer.find_game_file("models/" + ref_model.replace("\\", "/"))
			mesh = mox_mesh(Parser._decoder().get_bytes(src)) if src != "" else null
		else:
			mesh = gen._load_ref_mesh(ref_model)
		_ref_points[ref_model] = gen._sample_mesh(mesh, hash(ref_model)) if mesh != null else [[], []]
	var pts = _ref_points[ref_model]
	for i in pts[0].size():
		var p: Vector3 = pts[0][i]
		var n: Vector3 = pts[1][i]
		out.append("RefPoint: %f, %f, %f, %f, %f, %f" % [p.x, p.y, p.z, n.x, n.y, n.z])
	return out

# Netz einer .mox in Textform (MOXTVERSION, A3DMesh): Ecken des einzigen Bilds und Dreiecke (null = nicht lesbar)
static func mox_mesh(bytes: PackedByteArray) -> ArrayMesh:
	var verts = PackedVector3Array()
	var indices = PackedInt32Array()
	var part = ""
	for raw in bytes.get_string_from_ascii().split("\n"):
		var line = raw.strip_edges()
		if line.begins_with("INDEX:") or line == "FRAME0" or line.begins_with("TEXTURE:"):
			part = line.get_slice(":", 0)
		elif part == "INDEX" and line.contains(","):
			for v in line.split(",", false):
				indices.append(v.strip_edges().to_int())
		elif part == "FRAME0" and line.begins_with("("):
			var v = line.trim_prefix("(").split(",")
			verts.append(Vector3(v[0].to_float(), v[1].to_float(), v[2].to_float()))
	if verts.is_empty() or indices.size() < 3 or indices.size() % 3 != 0 or Array(indices).max() >= verts.size():
		return null
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = indices
	var m = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m

func phys_line(file: String, desc: String) -> String:
	var gen = PhysEmitter.new()
	var gphy: String = gen._find_file_nocase(file.get_base_dir(), file.get_file().get_basename() + ".gphy")
	var data: Dictionary = gen.read_gphy(gphy, desc) if gphy != "" else {}
	if data.is_empty():
		warnings.append("GFX Phys: %s nicht gefunden (%s) -> PhysX-Standardwerte" % [desc, file.get_file()])
	var n = PhysDriver.new()
	gen._apply_phys(n, data)
	var b: Basis = n.Emitter_Pose.basis
	var v = [n.Max_Particles, n.Motion_Limit, n.Collision_Distance, n.Damping, n.External_Acceleration, n.Restitution, n.Dynamic_Friction,
		n.Disable_Gravity, n.Ground_Collision, b.x, b.y, b.z, n.Emitter_Pose.origin, n.Emitter_Shape, n.Emitter_Dimension, n.Random_Pos,
		n.Random_Angle, n.Velocity, n.Emitter_Max_Particles, n.Rate, n.Lifetime, n.Emitter_Enabled]
	n.free()
	var out = PackedStringArray()
	for x in v:
		for k in (3 if x is Vector3 else 2 if x is Vector2 else 1):
			out.append("%f" % float(x[k] if x is Vector3 or x is Vector2 else x))
	return "PhysParams: " + ", ".join(out)

# Ordner der Spieldaten -> all[kleingeschrieben] = Pfad relativ zu gfx\ (mit "/")
func _walk(importer, dir: String, rel: String, all: Dictionary) -> void:
	var l: Dictionary = importer.files.list_dir(dir)
	for name in l["files"]:
		if str(name).get_extension().to_lower() == "gfx":
			var p = rel + str(name)
			if not all.has(p.to_lower()):
				all[p.to_lower()] = p
	for sub in l["dirs"]:
		_walk(importer, dir.path_join(sub), rel + str(sub) + "/", all)

# Je Gruppe ein Paket nach out_dir -> {Gruppe: {count, total, bytes, missing: [Pfad], skipped: {Pfad: [Gründe]},
# reasons: {Grund: GFX}, alone: {Grund: GFX}, path}} oder {"error"}
func build(groups: Dictionary, importer, out_dir: String) -> Dictionary:
	if not available():
		return {"error": "native Laufzeit nicht geladen"}
	var decoder = Parser._decoder()
	var out = {}
	var builders = {}
	DirAccess.make_dir_recursive_absolute(out_dir)
	for group in groups:
		var builder: RefCounted = ClassDB.instantiate(BUILDER)
		builders[group] = builder
		var r = {"count": 0, "total": 0, "bytes": 0, "missing": [], "skipped": {}, "reasons": {}, "alone": {}, "doubles": 0}
		for path in groups[group]:
			var file: String = importer.gfx_source(str(path))
			if file == "":
				r["missing"].append(str(path))
				continue
			r["total"] += 1
			var problems: PackedStringArray = builder.add(str(path), with_data("\n".join(decoder.read_lines(file)), file, importer))
			if problems.is_empty():
				continue
			if problems.size() == 1 and problems[0] == "doppelt":
				r["doubles"] += 1
				r["total"] -= 1
				continue
			_skip(r, str(path), problems)
		out[group] = r
	# Container 200: eine GFX bleibt nur mit allen Unter-GFX im Paket (über alle Gruppen, der Client öffnet alle)
	var gone: Dictionary = ClassDB.class_call_static(BUILDER, "close", builders.values())
	for group in groups:
		var r: Dictionary = out[group]
		var keys = {}
		for path in groups[group]:
			keys[str(path)] = true
		for path in gone:
			if keys.has(str(path)):
				_skip(r, str(path), PackedStringArray([CLOSED_REASON + " (" + str(gone[path]).trim_prefix(CLOSED_PREFIX).trim_suffix(" nicht nativ") + ")"]))
	for group in groups:
		var r: Dictionary = out[group]
		var builder: RefCounted = builders[group]
		r["count"] = int(builder.count())
		var data: PackedByteArray = builder.finish()
		r["bytes"] = data.size()
		r["path"] = pack_path(group, out_dir)
		var err = SafeWrite.store_bytes(r["path"], data)
		if err != OK:
			return {"error": "%s nicht geschrieben (%s)" % [r["path"], error_string(err)]}
		written.append(r["path"])
		for m in r["missing"]:
			warnings.append("GFX %s (%s) fehlt in den Spieldaten" % [m, group])
	return out

# nicht nativ: Gründe merken und zählen (je GFX einmal; "allein" = einziger Grund)
func _skip(r: Dictionary, path: String, problems: PackedStringArray) -> void:
	r["skipped"][path] = problems
	var seen = {}
	for p in problems:
		seen[_reason(p)] = true
	for reason in seen:
		r["reasons"][reason] = int(r["reasons"].get(reason, 0)) + 1
	if seen.size() == 1:
		r["alone"][seen.keys()[0]] = int(r["alone"].get(seen.keys()[0], 0)) + 1

# Grund ohne "Element n (Art, Name): " - gleiche Gründe verschiedener Elemente zählen zusammen
func _reason(problem: String) -> String:
	if problem.begins_with(CLOSED_REASON):
		return CLOSED_REASON # ohne den Pfad der Unter-GFX
	var m = _reason_re.search(problem)
	return m.get_string(1) if m != null else problem

func _report_group(group: String, r: Dictionary) -> PackedStringArray:
	var lines = PackedStringArray()
	lines.append("=== %s: %d von %d GFX nativ (%d nicht), Paket %s %d Bytes%s" % [group, r["count"], r["total"],
		r["skipped"].size(), r["path"], r["bytes"], ", %d fehlen" % r["missing"].size() if not r["missing"].is_empty() else ""])
	lines.append("Gründe (GFX mit diesem Grund / davon einziger Grund):")
	var reasons: Array = r["reasons"].keys()
	reasons.sort_custom(func(a, b): return r["reasons"][a] > r["reasons"][b] or (r["reasons"][a] == r["reasons"][b] and a < b))
	for reason in reasons:
		lines.append("  %6d / %6d  %s" % [r["reasons"][reason], int(r["alone"].get(reason, 0)), reason])
	var top = []
	for reason in reasons.slice(0, TOP_REASONS):
		top.append("%s: %d" % [reason, r["reasons"][reason]])
	print("%s - häufigste Gründe: %s" % [group, "; ".join(top)])
	for m in r["missing"]:
		lines.append("FEHLT  " + str(m))
	var paths: Array = r["skipped"].keys()
	paths.sort()
	for p in paths:
		lines.append("%s\t%s" % [p, " | ".join(r["skipped"][p])])
	lines.append("")
	return lines

func _write_report(lines: PackedStringArray) -> String:
	DirAccess.make_dir_recursive_absolute(REPORT.get_base_dir())
	var f = FileAccess.open(REPORT, FileAccess.WRITE)
	if f == null:
		return REPORT + " nicht schreibbar"
	f.store_string("\n".join(lines))
	return ""
