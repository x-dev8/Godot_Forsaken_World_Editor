extends RefCounted

# ====================================================
# Patcher des exportierten Spiels (Leiste EXPORT, Schritt "Patcher" nach dem Godot-Export; game/patcher/patcher.gd):
#   PWE-Patcher.pck   eigenes Hauptpaket: res://project.godot aus game/patcher/patcher_projekt.cfg (OpenGL, Fenster ohne
#                     Rahmen und durchsichtig - nur hier, das Spielfenster bliebe sonst unter Vulkan durchsichtig), die
#                     Skripte des Patchers als Text, dazu unter res://patcher_daten der Skin des Original-Patchers aus den
#                     Spieldaten (skin/mainuni.xml, skin/image/*.png, skin/sounds/click.wav, Auflösungsliste), die Schrift der
#                     Oberfläche, README.md (Patch Notes) und version.txt (Stand des Exports)
#   PWE-Patcher.x86_64  dasselbe Programm wie PWE-Client.x86_64 (Godot lädt die .pck mit dem Namen des Programms) - als
#                     harter Verweis, wo das geht, sonst als Kopie
# Ohne GDExtensions (keine extension_list.cfg im Paket): der Patcher braucht weder SQLite noch die native GFX-Laufzeit.
# ====================================================

const PCK = "PWE-Patcher.pck"
const BINARY = "PWE-Patcher.x86_64"
const CLIENT_BINARY = "PWE-Client.x86_64"
const PROJECT = "res://game/patcher/patcher_projekt.cfg"
const SCRIPTS = ["res://game/patcher/patcher.tscn", "res://game/patcher/patcher.gd", "res://game/patcher/patcher_skin.gd",
	"res://game/patcher/patch_notes.gd", "res://game/common/settings.gd", "res://game/client/renderer.gd",
	"res://game/client/vulkan_guard.gd"]
const DATA = "res://patcher_daten"
const DATA_FILES = ["skin/mainuni.xml", "skin/sounds/click.wav", "update/config/patcher/resolution.txt", "font/fzxh1jw.ttf"]
const README = "res://README.md"
const WORK = "res://Export/patcher_bau" # erzeugte Dateien (project.godot, version.txt) vor dem Packen (Export/ hat .gdignore)


# out_dir: Ordner des Exports (absolut oder res://), data_root: Spieldaten mit skin/, project_name: nur für Tests (anderes
# user:// als das Spiel, sonst schriebe ein Probelauf in die Einstellungen des Spielers) -> {text} oder {error}
static func build(out_dir: String, data_root: String, project_name: String = "") -> Dictionary:
	var t0 = Time.get_ticks_msec()
	var root = data_root.trim_suffix("/")
	if not FileAccess.file_exists(root.path_join("skin/mainuni.xml")):
		return {"error": "Skin des Original-Patchers fehlt (%s/skin/mainuni.xml)" % root}
	var files = [] # [Pfad im Paket, Quelle]
	DirAccess.make_dir_recursive_absolute(WORK)
	var proj = WORK.path_join("project.godot")
	var src = FileAccess.get_file_as_string(PROJECT)
	if src == "":
		return {"error": "%s fehlt" % PROJECT}
	if project_name != "":
		src = src.replace("config/name=\"PWE-Manager\"", "config/name=\"%s\"" % project_name)
	var f = FileAccess.open(proj, FileAccess.WRITE)
	f.store_string(src)
	f.close()
	files.append(["res://project.godot", proj])
	for s in SCRIPTS:
		if not FileAccess.file_exists(s):
			return {"error": "%s fehlt" % s}
		files.append([s, s])
	for rel in DATA_FILES:
		if not FileAccess.file_exists(root.path_join(rel)):
			return {"error": "%s fehlt" % root.path_join(rel)}
		files.append([DATA.path_join(rel), root.path_join(rel)])
	var images = Array(DirAccess.get_files_at(root.path_join("skin/image"))).filter(func(n): return n.get_extension().to_lower() == "png")
	images.sort()
	for n in images:
		files.append([DATA.path_join("skin/image").path_join(n), root.path_join("skin/image").path_join(n)])
	if FileAccess.file_exists(README):
		files.append([DATA.path_join("README.md"), README])
	var ver = WORK.path_join("version.txt")
	f = FileAccess.open(ver, FileAccess.WRITE)
	f.store_line("Stand %s" % Time.get_date_string_from_system())
	f.close()
	files.append([DATA.path_join("version.txt"), ver])

	var dir = ProjectSettings.globalize_path(out_dir)
	DirAccess.make_dir_recursive_absolute(dir)
	var out = dir.path_join(PCK)
	var tmp = out + ".tmp"
	var packer = PCKPacker.new()
	var err = packer.pck_start(tmp)
	if err != OK:
		return {"error": "%s nicht schreibbar (%s)" % [tmp, error_string(err)]}
	for e in files:
		err = packer.add_file(e[0], e[1])
		if err != OK:
			DirAccess.remove_absolute(tmp)
			return {"error": "%s nicht gepackt (%s)" % [e[1], error_string(err)]}
	err = packer.flush(false)
	if err == OK:
		err = DirAccess.rename_absolute(tmp, out)
	if err != OK:
		DirAccess.remove_absolute(tmp)
		return {"error": "%s nicht geschrieben (%s)" % [out, error_string(err)]}
	var how = link_binary(dir)
	return {"text": "%s: %d Dateien, %d KB; %s; %d ms" % [PCK, files.size(),
		FileAccess.open(out, FileAccess.READ).get_length() / 1024, how, Time.get_ticks_msec() - t0]}

# PWE-Patcher.x86_64 = PWE-Client.x86_64 (harter Verweis, sonst Kopie) -> Beschreibung
static func link_binary(dir: String) -> String:
	var client = dir.path_join(CLIENT_BINARY)
	var patcher = dir.path_join(BINARY)
	if not FileAccess.file_exists(client):
		return "%s fehlt noch (Godot-Export), %s nicht angelegt" % [CLIENT_BINARY, BINARY]
	if FileAccess.file_exists(patcher):
		DirAccess.remove_absolute(patcher)
	if OS.get_name() == "Linux" and OS.execute("ln", [client, patcher]) == 0:
		return "%s als Verweis auf %s" % [BINARY, CLIENT_BINARY]
	if DirAccess.copy_absolute(client, patcher) != OK:
		return "%s nicht angelegt" % BINARY
	if OS.get_name() == "Linux":
		OS.execute("chmod", ["+x", patcher])
	return "%s als Kopie von %s" % [BINARY, CLIENT_BINARY]
