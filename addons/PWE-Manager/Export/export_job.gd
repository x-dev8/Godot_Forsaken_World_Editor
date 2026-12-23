extends SceneTree

# ====================================================
# Ein Schritt des Exports in einem eigenen Godot-Prozess (Performance-Fahrplan P2f): der Speicher einer Map-Umwandlung
# (mehrere GB) ist mit dem Prozess wieder frei. Gestartet von client_export.gd:
#   godot --headless --path <Projekt> -s res://addons/PWE-Manager/Export/export_job.gd -- --job=<Art> ...
#   --job=map --src=maps/s9/s9.trn2 --root=res://Stock-PWE-Client --written=<Datei>
#       Map samt Gebäuden, Objekten, Effekten, Spawn-Modellen und Kollision umwandeln (ecm_importer.gd import_map);
#       die geschriebenen Dateien kommen zeilenweise nach --written.
#   --job=figuren --root=...    Spielfiguren je Rasse / Geschlecht, ihre Skins, Liste der Ausrüstung (client_assets.gd)
#   --job=ausruestung --part=<k> --parts=<n> --root=...   Teil k (ab 0) von n der Ausrüstungs-Liste (Skins, Waffen)
#       (P2f2; beide schreiben ihre Dateien wie --job=map nach --written)
#   --job=tabellen --root=...   Tabellen, Texte, Lua, Wegekarten in den umgewandelten Speicher (P2f3, client_tables.gd)
#   --job=oberflaeche --part=<gemeinsam|Deu|Eng|Franz> --root=...   Oberfläche: Bilder, Dialoge (fertig gelesen),
#       Texttabellen, Schriften (P2f4, client_ui.gd)
#   --job=klaenge --root=...    Klänge der Figuren, des Clients und der Oberfläche, Musik (P2f5, client_sounds.gd)
#   --job=gfx_pakete --root=... GFX-Pakete für die native Laufzeit je Gruppe (Fertigkeiten / übrige) nach
#       res://ECM_Import/GFX_Pakete, Bericht Export/logs/gfx_pakete_bericht.txt (Performance-Fahrplan 3 X2, client_gfx.gd)
#   --job=paket --out=<Datei>
#       Daten-Paket (P4-C): alle Dateien unter res://ECM_Import mit PCKPacker in eine .pck (Pfade res://ECM_Import/...), ohne
#       .uid (die UIDs stehen im uid_cache.bin des Godot-Exports), ohne Ordner mit .gdignore, ohne Zwischendateien; Dateien mit
#       .import wie Godots Export: die .import und die importierten Dateien ("keep": die Datei selbst, "skip": nichts). Erst in
#       <Datei>.tmp, dann umbenennen. Godots Export brauchte für dieselben Dateien ~10 ms CPU je Datei (131.000: 22 min),
#       PCKPacker 20 s. Das exportierte Spiel lädt das Paket beim Start (game/main.gd load_data_packs).
#       Knoten-Szenen einzelner GFX (K1: von früheren Importen oder von Hand importiert) und ihre Shader bleiben draußen, wenn
#       keine Szene sie mehr braucht (_node_gfx): der Client spielt alle GFX aus den GFX-Paketen.
#   --job=patcher --out=<Ordner> --root=...
#       Patcher wie das Original (client_patcher.gd): PWE-Patcher.pck mit eigenen Projekt-Einstellungen, Skin des Original-
#       Patchers aus den Spieldaten, Patch Notes; PWE-Patcher.x86_64 = PWE-Client.x86_64 (Verweis bzw. Kopie). Nach dem Export.
#       --name=<Projektname> nur für Tests (eigenes user://).
#   --job=cleanup
#       Verwaiste Dateien unter res://ECM_Import: alte Text-Szenen (.tscn) neben ihrer binären Szene (.scn, P2c; Maps seit
#       P4-C) in den Papierkorb, Shader-Dateien (P1), die keine Szene mehr braucht, gelöscht (nach Text benannt, jede
#       Umwandlung legt sie wieder an; der Papierkorb kostete ~15 ms je Datei - 47.737 alte Shader samt .uid: 24 min).
#       Weg kommt nur, worauf keine übrige Szene oder Ressource verweist (ResourceLoader.get_dependencies). Zwischendateien
#       abgebrochener Prozesse (safe_write.gd, P4-C) werden gelöscht - der Schritt läuft erst, wenn kein Umwandlungs-Prozess
#       mehr arbeitet.
# Letzte Zeile "EXPORT-JOB OK ..." bzw. "EXPORT-JOB FEHLER ...", Rückgabewert 0 / 1.
# ====================================================

const Importer = preload("../ECM/ecm_importer.gd")
const Assets = preload("client_assets.gd")
const Tables = preload("client_tables.gd")
const UIConv = preload("client_ui.gd")
const Sounds = preload("client_sounds.gd")
const GfxPacks = preload("client_gfx.gd")
const SafeWrite = preload("../ECM/safe_write.gd")
const Patcher = preload("client_patcher.gd")
const ECM_CACHE_DIR = "user://cache/ecm" # angelica_player.gd
const IMPORT_ROOT = "res://ECM_Import"
const SHADER_DIR = Importer.SHADER_DIR
const GFX_DIR = IMPORT_ROOT + "/gfx/"
const GFX_ROOT_SCRIPT = "res://addons/PWE-Manager/GFX/gfx_data_node.gd" # Wurzel einer Knoten-GFX (Skript bis K5; alte Szenen in ECM_Import/gfx nennen es noch)
const RESOURCE_EXT = ["tscn", "scn", "res", "tres"]


func _initialize() -> void:
	var args = {}
	for a in OS.get_cmdline_user_args():
		var kv = a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var out: Dictionary
	match str(args.get("job", "")):
		"map": out = _map(args)
		"figuren", "ausruestung": out = _assets(args)
		"tabellen", "oberflaeche": out = _tables(args)
		"klaenge": out = _sounds(args)
		"gfx_pakete": out = _gfx_packs(args)
		"cleanup": out = _cleanup()
		"paket": out = _pack(args)
		"patcher": out = Patcher.build(str(args.get("out", "")), str(args.get("root", "res://Stock-PWE-Client")), str(args.get("name", "")))
		_: out = {"error": "unbekannter Schritt '%s' (--job=map oder --job=cleanup)" % args.get("job", "")}
	if out.has("error"):
		print("EXPORT-JOB FEHLER ", out["error"])
		quit(1)
	else:
		print("EXPORT-JOB OK ", out.get("text", ""))
		quit(0)


func _map(args: Dictionary) -> Dictionary:
	var src = str(args.get("src", ""))
	if src == "":
		return {"error": "--src fehlt"}
	var t0 = Time.get_ticks_msec()
	var importer = Importer.new(str(args.get("root", "res://Stock-PWE-Client")))
	var res = importer.import_map(src)
	if res.has("error"):
		return res
	var written: Array = res.get("written", [])
	var path = str(args.get("written", ""))
	if path != "":
		var f = FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			for w in written:
				f.store_line(str(w))
	var warnings: Array = res.get("warnings", [])
	for w in warnings:
		print("Hinweis: ", w)
	return {"text": "%s: %d ms, %d Dateien, %d Hinweise" % [src.get_file(), Time.get_ticks_msec() - t0, written.size(), warnings.size()]}


func _assets(args: Dictionary) -> Dictionary:
	var t0 = Time.get_ticks_msec()
	var importer = Importer.new(str(args.get("root", "res://Stock-PWE-Client")))
	var assets = Assets.new()
	var part = int(args.get("part", "0"))
	var parts = int(args.get("parts", "1"))
	var res: Dictionary
	match str(args["job"]):
		"figuren": res = assets.figures(importer)
		_: res = assets.equipment(importer, part, parts)
	assets.collect(importer)
	for w in assets.warnings:
		print("Hinweis: ", w)
	if res.has("error"):
		return res
	var path = str(args.get("written", ""))
	if path != "":
		var f = FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			for w in assets.written:
				f.store_line(str(w))
	return {"text": "%s, %d ms, %d Dateien, %d Hinweise" % [res["text"], Time.get_ticks_msec() - t0, assets.written.size(), assets.warnings.size()]}

func _tables(args: Dictionary) -> Dictionary:
	var t0 = Time.get_ticks_msec()
	var tables = UIConv.new() if str(args["job"]) == "oberflaeche" else Tables.new()
	var root = str(args.get("root", "res://Stock-PWE-Client"))
	var res = tables.convert_part(root, str(args.get("part", ""))) if str(args["job"]) == "oberflaeche" else tables.convert(root)
	for w in tables.warnings:
		print("Hinweis: ", w)
	if res.has("error"):
		return res
	var path = str(args.get("written", ""))
	if path != "":
		var f = FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			for w in tables.written:
				f.store_line(str(w))
	return {"text": "%s, %d ms, %d Hinweise" % [res["text"], Time.get_ticks_msec() - t0, tables.warnings.size()]}

func _sounds(args: Dictionary) -> Dictionary:
	var t0 = Time.get_ticks_msec()
	var sounds = Sounds.new()
	var res = sounds.convert(Importer.new(str(args.get("root", "res://Stock-PWE-Client"))))
	for w in sounds.warnings:
		print("Hinweis: ", w)
	if res.has("error"):
		return res
	var path = str(args.get("written", ""))
	if path != "":
		var f = FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			for w in sounds.written:
				f.store_line(str(w))
	return {"text": "%s, %d ms, %d Dateien, %d Hinweise" % [res["text"], Time.get_ticks_msec() - t0, sounds.written.size(), sounds.warnings.size()]}

func _gfx_packs(args: Dictionary) -> Dictionary:
	var packs = GfxPacks.new()
	var res = packs.convert(str(args.get("root", "res://Stock-PWE-Client")))
	for w in packs.warnings:
		print("Hinweis: ", w)
	if res.has("error"):
		return res
	var path = str(args.get("written", ""))
	if path != "":
		var f = FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			for w in packs.written:
				f.store_line(str(w))
	return {"text": "%s, %d Hinweise" % [res["text"], packs.warnings.size()]}

func _cleanup() -> Dictionary:
	var temps = []
	for dir in [IMPORT_ROOT, ECM_CACHE_DIR]:
		_collect_temps(dir, temps)
	for t in temps:
		DirAccess.remove_absolute(t)
	var files = []
	_collect(IMPORT_ROOT, files)
	var candidates = {}
	var present = {}
	for f in files:
		present[f] = true
	for f in files:
		if f.get_extension() == "tscn" and present.has(f.get_basename() + Importer.SCENE_EXT):
			candidates[f] = true
	var used = {}
	for f in files:
		if candidates.has(f) or not f.get_extension() in RESOURCE_EXT:
			continue
		for p in _needs(f):
			used[p] = true
	var gone = []
	var kept = 0
	for f in candidates:
		if used.has(f):
			kept += 1
		else:
			gone.append(f)
	var shaders = []
	for f in files:
		if f.begins_with(SHADER_DIR + "/") and f.get_extension() == "gdshader" and not used.has(f):
			shaders.append(f)
	var failed = 0
	for f in gone:
		for p in [f, f + ".uid"]:
			if FileAccess.file_exists(p) and OS.move_to_trash(ProjectSettings.globalize_path(p)) != OK:
				failed += 1
				printerr("Nicht in den Papierkorb: ", p)
	for f in shaders:
		for p in [f, f + ".uid"]:
			if FileAccess.file_exists(p) and DirAccess.remove_absolute(p) != OK:
				failed += 1
				printerr("Nicht gelöscht: ", p)
	var text = "%d Dateien geprüft, %d alte Szenen in den Papierkorb, %d verwaiste Shader gelöscht" % [files.size(), gone.size(), shaders.size()]
	if not temps.is_empty():
		text += ", %d Zwischendateien abgebrochener Prozesse gelöscht" % temps.size()
	if kept > 0:
		text += ", %d alte Szenen bleiben (noch verwendet)" % kept
	if failed > 0:
		return {"error": text + ", %d ließen sich nicht entfernen" % failed}
	return {"text": text}


# Pfade, auf die eine Szene / Ressource verweist
static func _needs(file: String) -> Array:
	var out = []
	for d in ResourceLoader.get_dependencies(file):
		var p = d.get_slice("::", 2)
		if p == "":
			var uid = ResourceUID.text_to_id(d.get_slice("::", 0))
			if uid != ResourceUID.INVALID_ID and ResourceUID.has_id(uid):
				p = ResourceUID.get_id_path(uid)
		if p != "":
			out.append(p)
	return out

# Was der Client seit K1 nicht mehr braucht: Knoten-Szenen einzelner GFX (ECM_Import/gfx, Wurzel gfx_data_node.gd) und Shader-
# Dateien, auf die nur sie verweisen. Hängt noch ein alter Import daran (eine Map, die nicht neu umgewandelt wurde), bleiben sie
func _node_gfx(files: Array) -> Dictionary:
	var needs = {} # Kandidat -> seine Verweise
	var open = []
	for f in files:
		var ext = f.get_extension()
		if ext == "gdshader" and f.begins_with(SHADER_DIR + "/"):
			needs[f] = []
		elif ext in RESOURCE_EXT:
			var n = _needs(f)
			if f.begins_with(GFX_DIR) and ext in ["scn", "tscn"] and n.has(GFX_ROOT_SCRIPT):
				needs[f] = n
			else:
				open.append_array(n)
	while not open.is_empty(): # was die übrigen Dateien brauchen, samt dem, was das braucht
		var p = open.pop_back()
		if needs.has(p):
			open.append_array(needs[p])
			needs.erase(p)
	return needs


func _pack(args: Dictionary) -> Dictionary:
	var out = str(args.get("out", ""))
	if out == "":
		return {"error": "--out fehlt"}
	var t0 = Time.get_ticks_msec()
	var files = []
	_collect_pack(IMPORT_ROOT, files)
	var unused = _node_gfx(files)
	files = files.filter(func(f): return not unused.has(f))
	files.sort()
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var tmp = out + ".tmp"
	var packer = PCKPacker.new()
	var err = packer.pck_start(tmp)
	if err != OK:
		return {"error": "%s nicht schreibbar (%s)" % [tmp, error_string(err)]}
	for f in files:
		err = packer.add_file(f, f)
		if err != OK:
			DirAccess.remove_absolute(tmp)
			return {"error": "%s nicht gepackt (%s)" % [f, error_string(err)]}
	err = packer.flush(false)
	if err == OK:
		err = DirAccess.rename_absolute(tmp, out)
	if err != OK:
		DirAccess.remove_absolute(tmp)
		return {"error": "%s nicht geschrieben (%s)" % [out, error_string(err)]}
	var size = FileAccess.open(out, FileAccess.READ).get_length()
	return {"text": "%s: %d Dateien, %.2f GB, ohne %d Knoten-GFX und Shader früherer Importe, %d ms" % [out.get_file(), files.size(),
		size / 1073741824.0, unused.size(), Time.get_ticks_msec() - t0]}

# Dateien für das Daten-Paket (wie Godots Export: Ordner mit .gdignore nicht, importierte über ihre .import)
func _collect_pack(dir: String, out: Array) -> void:
	if FileAccess.file_exists(dir.path_join(".gdignore")):
		return
	for f in DirAccess.get_files_at(dir):
		if f.get_extension() in ["uid", "import"] or f.begins_with(".") or SafeWrite.is_temp(f):
			continue
		var p = dir.path_join(f)
		if FileAccess.file_exists(p + ".import"):
			var cfg = ConfigFile.new()
			if cfg.load(p + ".import") == OK:
				var importer = str(cfg.get_value("remap", "importer", ""))
				if importer == "skip":
					continue
				if importer != "keep":
					out.append(p + ".import")
					for d in cfg.get_value("deps", "dest_files", []):
						out.append(str(d))
					continue
		out.append(p)
	for sub in DirAccess.get_directories_at(dir):
		_collect_pack(dir.path_join(sub), out)

# Zwischendateien (safe_write.gd TEMP_MARK) jeder Endung
func _collect_temps(dir: String, out: Array) -> void:
	var d = DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if SafeWrite.is_temp(f):
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		_collect_temps(dir.path_join(sub), out)

func _collect(dir: String, out: Array) -> void:
	var d = DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.get_extension() in RESOURCE_EXT or f.get_extension() == "gdshader":
			out.append(dir.path_join(f))
	for sub in d.get_directories():
		_collect(dir.path_join(sub), out)
