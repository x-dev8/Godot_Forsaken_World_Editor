@tool
extends RefCounted

# ====================================================
# Woher die GFX-Elemente Texturen, Unter-GFX, Modelle und Klänge holen: immer aus den Spieldaten,
# Pfade wie in Angelica: gfx\textures\<TexFile>, gfx\<GfxPath>, gfx\models\<ModelPath> (.smd ->
# Szene wie beim ECM-Import), ECMPath relativ zum Spielordner, sfx\<Path> (.wav).
#  - Während eines Imports (Leiste ECM-GFX-MAP; ecm_importer.gd ruft begin() / end()) über diesen
#    Import: Hinweise landen dort.
#  - Sonst (GFX-Player, EXPORT) über einen eigenen Importer auf dem Spieldaten-Ordner der Leiste
#    ECM-GFX-MAP (Projekt-Metadaten ecm_gfx_panel / root, Standard DEFAULT_ROOT); release() gibt ihn frei
#    (Plugin beenden).
# Was dabei entsteht (Texturen, Modell-Szenen ...), liegt wie beim Import unter res://ECM_Import/.
# ====================================================

const DEFAULT_ROOT = "res://Stock-PWE-Client"
const IMPORTER = "res://addons/PWE-Manager/ECM/ecm_importer.gd"

static var _importer: WeakRef = null
static var _default = null # eigener Importer außerhalb eines Imports


static func begin(importer) -> void:
	_importer = weakref(importer)

static func end() -> void:
	_importer = null

# Eigenen Importer freigeben (sonst hielte er Skripte und Ressourcen bis zum Beenden fest)
static func release() -> void:
	_edited = null
	if _default != null and _default.has_method("release_caches"):
		_default.release_caches()
	_default = null

# Spieldaten-Ordner der Leiste ECM-GFX-MAP (außerhalb des Editors DEFAULT_ROOT)
static func data_root() -> String:
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		var settings = Engine.get_singleton(&"EditorInterface").get_editor_settings()
		return str(settings.get_project_metadata("ecm_gfx_panel", "root", DEFAULT_ROOT)).trim_suffix("/")
	return DEFAULT_ROOT

static func _running():
	return _importer.get_ref() if _importer != null else null

# Laufender Import, sonst der eigene Importer; null, wenn der Spieldaten-Ordner fehlt
static func importer():
	var imp = _running()
	if imp != null:
		return imp
	var root = data_root()
	if _default == null or _default.data_root != root:
		_default = load(IMPORTER).new(root) if DirAccess.dir_exists_absolute(root) else null
	return _default

static func active() -> bool:
	return importer() != null

# TexFile der .gfx -> Textur, null = fehlt (Hinweis)
static func texture(tex_path) -> Texture2D:
	var raw = str(tex_path).strip_edges()
	if raw == "":
		return null
	var imp = importer()
	if imp == null:
		warn("Textur " + raw + ": keine Spieldaten (" + data_root() + ")")
		return null
	return imp.source_texture(raw)

# Textur relativ zum Spielordner (z.B. shaders/textures/高光.tga, Stufe 1 einer .sdr), null = fehlt
static func game_texture(rel_path: String) -> Texture2D:
	var imp = importer()
	return imp.source_game_texture(rel_path) if imp != null else null

# Geänderte GFX (Performance-Fahrplan 3, E2): res://GFX_Edit/<Pfad wie unter gfx\> überlagert das Original. Groß / klein
# egal wie in den Spieldaten; Liste des Ordners einmal gelesen, forget_edited() nach dem Speichern.
const EDIT_DIR = "res://GFX_Edit"
static var _edited = null # kleingeschriebener Pfad -> Datei

static func edited_gfx(gfx_path: String) -> String:
	if _edited == null:
		_edited = {}
		_scan_edited(EDIT_DIR, "")
	return _edited.get(gfx_path.strip_edges().replace("\\", "/").to_lower(), "")

static func forget_edited() -> void:
	_edited = null

static func _scan_edited(dir: String, rel: String) -> void:
	var d = DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		if f.get_extension().to_lower() == "gfx":
			_edited[(rel + f).to_lower()] = dir.path_join(f)
	for sub in d.get_directories():
		_scan_edited(dir.path_join(sub), rel + sub + "/")

# GfxPath (relativ zum gfx-Ordner) -> .gfx-Datei (geänderte Fassung in GFX_Edit zuerst), "" = fehlt
static func gfx_file(gfx_path: String) -> String:
	var imp = importer()
	return imp.source_gfx(gfx_path) if imp != null else ""

# ModelPath (relativ zu gfx\Models) -> Szene des Modells, null = fehlt
static func model(model_path: String) -> PackedScene:
	var imp = importer()
	return imp.source_model(model_path) if imp != null else null

# ECMPath -> {"scene": Szene oder null, "ecm": .ecm-Pfad oder ""}
static func ecm(ecm_path: String) -> Dictionary:
	var imp = importer()
	return imp.source_ecm(ecm_path) if imp != null else {"scene": null, "ecm": ""}

# Path (relativ zu sfx\) -> AudioStream, null = fehlt
static func sound(sound_path: String) -> AudioStream:
	var imp = importer()
	return imp.source_sound(sound_path) if imp != null else null

# Hinweis in den laufenden Import, sonst als Warnung
static func warn(msg: String) -> void:
	var imp = _running()
	if imp != null:
		imp.warn(msg)
	else:
		push_warning(msg)
