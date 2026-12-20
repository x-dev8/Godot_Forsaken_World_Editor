extends RefCounted

# ====================================================
# Skin des Original-Patchers (patcher.exe des Spiels, skin/mainuni.xml), Grundlage von patcher.gd:
#   skin/mainuni.xml   SkinApp mit Style (Schrift, Farben), Option (Einstellungsdateien) und SkinWindow (Fenster). Jedes
#                      Fenster hat ein Hintergrundbild (die Form: Alpha des PNG) und eine Farbkarte (MapImage) gleicher Größe;
#                      ein Bedienelement (SkinButton, SkinSlider, SkinComboBox, SkinProgressBar, SkinBrowser ...) liegt dort,
#                      wo seine Kennfarbe (MapColor "R,G,B") in der Karte steht (Rechteck um alle Pixel dieser Farbe).
#                      Liste, Rollbalken und Pfeile einer Auswahlliste (ComboBox="...") liegen in der Karte der Liste
#                      (combo-map.png), nicht in der des Fensters.
#   skin/image/*.png   Bilder (die .bmp daneben braucht es nicht), skin/sounds/click.wav
#   update/config/patcher/resolution.txt   Auswahl "Auflösung" (UTF-16, je Zeile "BxH")
# Texte des Originals sind UTF-16 LE mit BOM. Wurzel (root): der Spielordner (Entwicklung: Einstellung data_root) bzw. im
# exportierten Patcher res://patcher_daten (Leiste EXPORT, Export/client_patcher.gd packt die Dateien dorthin).
# ====================================================

const XML = "skin/mainuni.xml"
const RESOLUTIONS = "update/config/patcher/resolution.txt"
const FONT = "font/fzxh1jw.ttf" # Schrift der Oberfläche des Spiels ("方正细黑一简体"); 宋体 des Originals fehlt unter Linux
const CONTROL_TAGS = ["SkinButton", "SkinSlider", "SkinComboBox", "SkinListBox", "SkinScrollBar", "SkinScrollArrow",
	"SkinProgressBar", "SkinBrowser", "SkinTextField"]

var root = "" # Ordner mit skin/ (ohne "/" am Ende)
var styles = {} # Name -> {size, bold, default, disabled, hover, selected}
var windows = {} # Name -> Element {tag, attrs, kids}
var error = ""
var _tex = {} # Pfad (relativ zu root) -> Texture2D
var _rects = {} # Pfad der Farbkarte -> {Farbe (int RGB): Rect2i}
var _font: Font


# Erste Wurzel aus der Liste, unter der skin/mainuni.xml liegt ("" = keine)
static func find_root(candidates: Array) -> String:
	for c in candidates:
		var r = str(c).trim_suffix("/")
		if r != "" and FileAccess.file_exists(r.path_join(XML)):
			return r
	return ""

# Skin unter root lesen -> "" oder Fehlertext (auch in error)
func open(p_root: String) -> String:
	root = p_root.trim_suffix("/")
	var text = read_text(root.path_join(XML))
	if text == "":
		error = "%s nicht lesbar" % root.path_join(XML)
		return error
	var tree = parse_xml(text)
	for e in tree["kids"]:
		if e["tag"] != "SkinApp":
			continue
		for k in e["kids"]:
			match k["tag"]:
				"Style":
					styles[str(k["attrs"].get("Name", ""))] = _style(k["attrs"])
				"SkinWindow":
					windows[str(k["attrs"].get("Name", ""))] = k
	if windows.is_empty():
		error = "keine Fenster in %s" % XML
	return error

# Textdatei des Originals (UTF-16 LE mit BOM, sonst UTF-8) -> Text ohne BOM und ohne \r
static func read_text(path: String) -> String:
	var b = FileAccess.get_file_as_bytes(path)
	if b.is_empty():
		return ""
	var s: String
	if b.size() >= 2 and b[0] == 0xFF and b[1] == 0xFE:
		s = b.slice(2).get_string_from_utf16()
	elif b.size() >= 3 and b[0] == 0xEF and b[1] == 0xBB and b[2] == 0xBF:
		s = b.slice(3).get_string_from_utf8()
	else:
		s = b.get_string_from_utf8()
	return s.replace("\r", "")

# XML -> Baum {tag, attrs, kids}; die Wurzel hat tag "" (der Original-Text ist nicht überall sauber eingerückt, aber gültig)
static func parse_xml(text: String) -> Dictionary:
	var top = {"tag": "", "attrs": {}, "kids": []}
	var stack = [top]
	var p = XMLParser.new()
	if p.open_buffer(text.to_utf8_buffer()) != OK:
		return top
	while p.read() == OK:
		match p.get_node_type():
			XMLParser.NODE_ELEMENT:
				var e = {"tag": p.get_node_name(), "attrs": {}, "kids": []}
				for i in p.get_attribute_count():
					e["attrs"][p.get_attribute_name(i)] = p.get_attribute_value(i)
				stack[-1]["kids"].append(e)
				if not p.is_empty():
					stack.append(e)
			XMLParser.NODE_ELEMENT_END:
				if stack.size() > 1:
					stack.pop_back()
	return top

static func _style(a: Dictionary) -> Dictionary:
	return {"size": int(a.get("Height", "13")), "bold": int(a.get("Weight", "400")) >= 700,
		"default": color(str(a.get("Default", "255,255,255"))), "disabled": color(str(a.get("Disabled", "0,0,0"))),
		"hover": color(str(a.get("Hover", a.get("Default", "255,255,255")))),
		"selected": color(str(a.get("Selected", a.get("Hover", a.get("Default", "255,255,255")))))}

# "R,G,B" -> Color
static func color(rgb: String) -> Color:
	var p = rgb.split(",")
	if p.size() < 3:
		return Color.WHITE
	return Color8(int(p[0]), int(p[1]), int(p[2]))

# "R,G,B" -> Schlüssel der Farbkarte (wie map_rects)
static func color_key(rgb: String) -> int:
	var p = rgb.split(",")
	if p.size() < 3:
		return -1
	return (int(p[0]) << 16) | (int(p[1]) << 8) | int(p[2])

# Bedienelemente eines Fensters in Reihenfolge (auch verschachtelt eingerückte)
static func controls(win: Dictionary) -> Array:
	var out = []
	_collect(win, out)
	return out

static func _collect(e: Dictionary, out: Array) -> void:
	for k in e["kids"]:
		if k["tag"] in CONTROL_TAGS:
			out.append(k)
		if k["tag"] != "SkinArt":
			_collect(k, out)

# Bilder eines Elements aus seinem SkinArt: Type -> Pfad (BackgroundImage, MapImage, HoverImage ...)
static func images(e: Dictionary) -> Dictionary:
	var out = {}
	for k in e["kids"]:
		if k["tag"] == "SkinArt":
			for i in k["kids"]:
				if i["tag"] == "Image":
					out[str(i["attrs"].get("Type", ""))] = str(i["attrs"].get("Path", "")).replace("\\", "/")
	return out

# Befehle eines Elements: [{Event, Name, ...}]
static func commands(e: Dictionary) -> Array:
	var out = []
	for k in e["kids"]:
		if k["tag"] == "Command":
			out.append(k["attrs"])
	return out

# Bild (Pfad relativ zur Wurzel, z.B. skin/image/main-bg.png) -> Texture2D oder null
func texture(rel: String) -> Texture2D:
	if rel == "":
		return null
	if _tex.has(rel):
		return _tex[rel]
	var t: Texture2D = null
	var img = image(rel)
	if img != null:
		t = ImageTexture.create_from_image(img)
	_tex[rel] = t
	return t

func image(rel: String) -> Image:
	var b = FileAccess.get_file_as_bytes(root.path_join(rel))
	if b.is_empty():
		return null
	var img = Image.new()
	var err = img.load_png_from_buffer(b) if rel.get_extension().to_lower() == "png" else img.load_bmp_from_buffer(b)
	return img if err == OK else null

# Farbkarte -> {Farbe: Rechteck}; einmal je Karte (main-map 1146 x 750: ~0,2 s)
func map_rects(rel: String) -> Dictionary:
	if _rects.has(rel):
		return _rects[rel]
	var out = {}
	var img = image(rel)
	if img != null:
		img.convert(Image.FORMAT_RGBA8)
		var w = img.get_width()
		var h = img.get_height()
		var px = img.get_data().to_int32_array() # RGBA8 little endian: 0xAABBGGRR
		var boxes = {} # Farbe -> [x0, y0, x1, y1]
		var i = 0
		for y in h:
			var run_c = -1
			var run_x = 0
			for x in w:
				var v = px[i]
				i += 1
				var c = ((v & 0xFF) << 16) | (v & 0xFF00) | ((v >> 16) & 0xFF)
				if c == run_c:
					continue
				if run_c >= 0:
					_grow(boxes, run_c, run_x, x - 1, y)
				run_c = c
				run_x = x
			_grow(boxes, run_c, run_x, w - 1, y)
		for c in boxes:
			var b = boxes[c]
			out[c] = Rect2i(b[0], b[1], b[2] - b[0] + 1, b[3] - b[1] + 1)
	_rects[rel] = out
	return out

static func _grow(boxes: Dictionary, c: int, x0: int, x1: int, y: int) -> void:
	var b = boxes.get(c)
	if b == null:
		boxes[c] = [x0, y, x1, y]
		return
	if x0 < b[0]:
		b[0] = x0
	if x1 > b[2]:
		b[2] = x1
	b[3] = y

# Rechteck eines Elements in der Karte seines Fensters (Rect2i() = Farbe fehlt)
func rect_in(map_rel: String, e: Dictionary) -> Rect2i:
	var k = color_key(str(e["attrs"].get("MapColor", "")))
	return map_rects(map_rel).get(k, Rect2i())

# Schrift: die der Spiel-Oberfläche (Original-Spielordner font/ bzw. patcher_daten/font), Godots Schrift als Ausweiche für
# fehlende Zeichen
func font() -> Font:
	if _font != null:
		return _font
	var b = FileAccess.get_file_as_bytes(root.path_join(FONT))
	if b.is_empty():
		_font = ThemeDB.fallback_font
		return _font
	var f = FontFile.new()
	f.data = b
	f.fallbacks = [ThemeDB.fallback_font]
	_font = f
	return _font

# Auswahl "Auflösung" des Originals: ["640x480", ...]
func resolutions() -> PackedStringArray:
	var out = PackedStringArray()
	for line in read_text(root.path_join(RESOLUTIONS)).split("\n"):
		var s = line.strip_edges().trim_prefix("\"").trim_suffix("\"")
		if s.contains("x"):
			out.append(s)
	return out

# Klick-Klang des Originals (skin/sounds/click.wav) -> AudioStream oder null
func sound(rel: String) -> AudioStream:
	var b = FileAccess.get_file_as_bytes(root.path_join(rel.replace("\\", "/")))
	if b.is_empty():
		return null
	return AudioStreamWAV.load_from_buffer(b)
