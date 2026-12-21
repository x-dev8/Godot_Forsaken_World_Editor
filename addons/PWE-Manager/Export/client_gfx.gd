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
# Daten-Paket; der Client öffnet die Pakete mit fw_gfx.gd open_group. Im Paket stehen nur GFX, die ganz nativ laufen - die anderen spielt der Client
# weiter als Knoten-Szene, bis C2 ihre Element-Arten kann. Container (200) zählen nur, wenn ihre Unter-GFX (über alle Ebenen,
# in irgendeiner Gruppe) auch im Paket steht (FwGfxPackBuilder.close nach dem Übersetzen aller Gruppen).
# Bericht REPORT: je Gruppe Anzahlen, die Gründe (je GFX einmal gezählt; "allein" = der einzige Grund dieser GFX, also
# was C2 als Nächstes freischalten würde) und jede nicht native GFX mit ihren Gründen.
#   convert(root)                   alles wie oben -> {"text"} oder {"error"}; warnings / written danach
#   build(groups, importer, out_dir) {Gruppe: [GfxPath]} -> {Gruppe: Ergebnis} (auch für Tests mit kleinen Listen)
#   convert_assets(importer, packs)  Texturen und Modelle (160) der Pakete, die noch keine Datei unter res://ECM_Import haben,
#                                    umwandeln: der exportierte Client hat keine Spieldaten und lädt beides umgewandelt
#                                    (ecm_importer.gd converted_texture / converted_model); sonst liefe die GFX als Knoten-Szene
# ====================================================

const Importer = preload("../ECM/ecm_importer.gd")
const Sources = preload("../GFX/gfx_sources.gd")
const Parser = preload("../GFX/gfx_parser.gd")
const SafeWrite = preload("../ECM/safe_write.gd")
const Native = preload("../Runtime/fw_gfx.gd")
const BUILDER = "FwGfxPackBuilder"
const RUNTIME = "FwGfxRuntime"
const SKILL_LIST = "res://addons/PWE-Manager/Data/skill_gfx.json"
const OUT_DIR = Native.PACK_DIR
const EXT = Native.PACK_EXT
const GROUP_SKILLS = "fertigkeiten" # Native.GROUPS
const GROUP_OTHER = "uebrige"
const REPORT = "res://Export/logs/gfx_pakete_bericht.txt"
const TOP_REASONS = 6 # Gründe in der Zeile fürs Protokoll
const CLOSED_PREFIX = "Container: Unter-GFX " # Grund aus FwGfxPackBuilder.close (compile.rs close_programs)
const CLOSED_REASON = "Container: Unter-GFX nicht nativ"

var warnings: Array = []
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
	var lines = PackedStringArray()
	var summary = []
	for group in groups:
		var r: Dictionary = res[group]
		summary.append("%s %d von %d nativ (%.0f KB)" % [group, r["count"], r["total"], r["bytes"] / 1024.0])
		lines.append_array(_report_group(group, r))
	summary.append("Texturen %d / %d umgewandelt, Modelle %d / %d" % [assets["textures_new"], assets["textures"],
		assets["models_new"], assets["models"]])
	lines.append("=== Texturen und Modelle der Pakete: %d Texturen (%d neu umgewandelt, %d fehlen), %d Modelle (%d neu, %d fehlen)" % [
		assets["textures"], assets["textures_new"], assets["textures_missing"].size(), assets["models"], assets["models_new"],
		assets["models_missing"].size()])
	for t in assets["textures_missing"]:
		lines.append("TEXTUR FEHLT  " + str(t))
	for m in assets["models_missing"]:
		lines.append("MODELL FEHLT  " + str(m))
	var report_err = _write_report(lines)
	if report_err != "":
		warnings.append(report_err)
	return {"text": "%s, %d ms" % [", ".join(summary), Time.get_ticks_msec() - t0]}

# Texturen und Modelle der Pakete ohne umgewandelte Datei mit dem Importer (nicht runtime: schreibt unter res://ECM_Import)
# umwandeln -> {textures, textures_new, textures_missing: [Pfad], models, models_new, models_missing: [Pfad]}
func convert_assets(importer, packs: Array) -> Dictionary:
	var out = {"textures": 0, "textures_new": 0, "textures_missing": [], "models": 0, "models_new": 0, "models_missing": []}
	var fx: Node = ClassDB.instantiate(Native.MANAGER) if ClassDB.class_exists(Native.MANAGER) else null
	var tex = {}
	var models = {}
	for pack in packs:
		if pack == null:
			continue
		for t in pack.textures():
			tex[str(t)] = true
		if fx != null:
			fx.add_pack(pack)
			for p in pack.paths():
				for info in fx.model_infos(p):
					models[str(info.get("path", ""))] = true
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
	return out

func _collect(importer) -> void:
	for w in importer.warnings:
		if not w in warnings:
			warnings.append(w)
	importer.warnings.clear()
	for f in importer.written:
		if not f in written:
			written.append(f)
	importer.written.clear()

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
			var problems: PackedStringArray = builder.add(str(path), "\n".join(decoder.read_lines(file)))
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
