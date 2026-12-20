extends RefCounted

# ====================================================
# Godots Shader-Cache unter OpenGL lesen (Performance-Fahrplan 4 S9 / S15 Grafik-Vorbereitung im Patcher).
# Godot (drivers/gles3/shader_gles3.cpp, 4.7) legt je Shader-Klasse (SceneShaderGLES3 = alle 3D-Materialien,
# CanvasShaderGLES3, SkyShaderGLES3 ...) und Treiber (Ordner = Hash aus Shader-Grundtext und GL_VENDOR / GL_RENDERER /
# GL_VERSION) eine Datei je Shader-Text an (<sha1>.cache). Darin stehen alle bisher übersetzten Programme dieses Texts:
# "GLSC", Version 3, Zahl der Varianten (3D: Farbe, Farbe mit Instanzen, Tiefe, Tiefe mit Instanzen), je Variante die
# Programme als [Schlüssel der Spezialisierung (Bits: Lichter, Nebel, Schatten, Durchgang ...), Länge, Format, Binärdaten
# aus glGetProgramBinary]. Ein neues Programm schreibt Godot sofort mit der ganzen Datei (_save_to_cache), beim nächsten
# Start lädt glProgramBinary es in Millisekunden statt es neu zu übersetzen.
#   programs(root)          -> {"Klasse/Treiber/sha1": [[Variante, Schlüssel], ...]} aller lesbaren Dateien
#   count(progs)            -> Zahl der Programme
#   added(before, after)    -> {"Klasse/...": [[Variante, Schlüssel], ...]} neu dazugekommen
#   summary(progs)          -> {Klasse: Programme}
#   newest(root)            -> jüngste Änderung (Unix-Sekunden) einer Cache-Datei: ein neues Programm schreibt seine Datei
# ====================================================

const DIR = "user://shader_cache"
const HEADER = "GLSC"
const VERSION = 3


static func programs(root: String = DIR) -> Dictionary:
	var out = {}
	var base = ProjectSettings.globalize_path(root)
	for cls in DirAccess.get_directories_at(base):
		if not cls.ends_with("GLES3"):
			continue
		for drv in DirAccess.get_directories_at(base.path_join(cls)):
			var dir = base.path_join(cls).path_join(drv)
			for f in DirAccess.get_files_at(dir):
				if not f.ends_with(".cache"):
					continue
				var list = read_file(dir.path_join(f))
				if list != null:
					out["%s/%s/%s" % [cls, drv, f.get_basename()]] = list
	return out

# Eine Cache-Datei -> [[Variante, Schlüssel], ...] oder null (unlesbar / anderes Format)
static func read_file(path: String) -> Variant:
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 12:
		return null
	if f.get_buffer(4).get_string_from_ascii() != HEADER or f.get_32() != VERSION:
		return null
	var out = []
	var variants = f.get_32()
	for v in variants:
		if f.eof_reached():
			return null
		var n = f.get_32()
		for i in n:
			var key = f.get_64()
			var size = f.get_32()
			if size == 0:
				continue
			f.get_32() # Format
			f.seek(f.get_position() + size)
			out.append([v, key])
	return out

static func count(progs: Dictionary) -> int:
	var n = 0
	for k in progs:
		n += (progs[k] as Array).size()
	return n

static func added(before: Dictionary, after: Dictionary) -> Dictionary:
	var out = {}
	for k in after:
		var old = {}
		for p in before.get(k, []):
			old[p] = true
		var neu = []
		for p in after[k]:
			if not old.has(p):
				neu.append(p)
		if not neu.is_empty():
			out[k] = neu
	return out

static func summary(progs: Dictionary) -> Dictionary:
	var out = {}
	for k in progs:
		var cls = (k as String).get_slice("/", 0)
		out[cls] = int(out.get(cls, 0)) + (progs[k] as Array).size()
	return out

static func newest(root: String = DIR) -> int:
	var t = 0
	var base = ProjectSettings.globalize_path(root)
	for cls in DirAccess.get_directories_at(base):
		if not cls.ends_with("GLES3"):
			continue
		for drv in DirAccess.get_directories_at(base.path_join(cls)):
			var dir = base.path_join(cls).path_join(drv)
			for f in DirAccess.get_files_at(dir):
				t = maxi(t, FileAccess.get_modified_time(dir.path_join(f)))
	return t
