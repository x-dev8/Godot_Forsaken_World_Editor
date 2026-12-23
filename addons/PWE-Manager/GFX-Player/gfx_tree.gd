@tool
extends Tree

# ====================================================
# Klappen des GFX-Players (K2, nur ansehen): Header, GFXELEMENTIDs mit ihren Werten, CtrlTypes, Keypoints und PixelShader,
# Meldungen. Grundlage ist das verlustfreie Modell der Datei (gfx_parser.gd read_model): jede Zeile der Datei steht in genau
# einer Klappe, Namen und Einheiten aus gfx_fields.gd, der Original-Schlüssel samt Rohwert im Tooltip (breit: eigene Spalte).
# Klappen füllen sich erst beim Aufklappen: die größte GFX hat 180 Elemente mit 11.400 Zeilen.
#   show_gfx(GfxPath, Modell, Meldungen)
#   set_wide(an)                    drei Spalten (Name, Original, Wert) statt zwei
#   hidden_numbers(GfxPath)         ausgeblendete Elemente; Signal hidden_changed(GfxPath) nach jeder Änderung
# Auge blendet ein Element aus, S zeigt nur dieses (Strg: mehrere). Ein Container lässt sich aufklappen: die Elemente seiner
# Unter-GFX haben eigene Schalter (sie gelten für diese Unter-GFX, auch wenn mehrere Container sie zeigen).
# ====================================================

signal hidden_changed(gfx_path: String)
signal gfx_wanted(gfx_path: String) # Unter-GFX öffnen
signal image_wanted(tex_path: String)
signal sound_wanted(sound_path: String)

const Fields = preload("gfx_fields.gd")
const Parser = preload("../GFX/gfx_parser.gd")
enum { B_EYE, B_SOLO, B_ALL_ON, B_ALL_OFF, B_INVERT, B_OPEN, B_IMAGE, B_SOUND, B_JUMP }
const MAX_RAW = 1500 # Zeilen je Rohtext / Gitter
const MAX_NESTING = 4 # Unter-GFX in Unter-GFX (wie die Laufzeit)
const S_ICON = """<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><circle cx="8" cy="8" r="6.6" fill="none" stroke="#e0e0e0" stroke-width="1.3"/><path d="M10.4 5.9C10 4.9 9.1 4.5 8 4.5 6.700 4.5 5.700 5.100 5.700 6.200 5.700 8.500 10.500 7.300 10.500 9.700 10.500 10.900 9.400 11.500 8 11.500 6.800 11.500 5.800 11 5.500 10" fill="none" stroke="#e0e0e0" stroke-width="1.4"/></svg>"""

var textures = Callable() # TexFile -> Texture2D (Vorschaubilder)
var sources = Callable() # GfxPath -> Datei

var _path = ""
var _model = {}
var _notes = PackedStringArray()
var _wide = false
var _open = {} # Kennung einer Klappe -> aufgeklappt (bleibt beim Umschalten der Spalten)
var _off = {} # GfxPath (klein) -> {Nummer: true}
var _solo = {} # GfxPath (klein) -> {Nummer: true}: nur diese
var _rows = {} # GfxPath (klein) -> {Nummer: [TreeItem]}
var _models = {} # Unter-GFX: GfxPath (klein) -> Modell
var _swatches = {} # Farbe -> kleines Bild
var _building = false
var _dim = Color(0.6, 0.6, 0.6)
var _head = Color(0.8, 0.85, 1.0)
var _icons = {}
var _scale = 1.0


func _init() -> void:
	hide_root = true
	columns = 2
	select_mode = SELECT_ROW
	allow_rmb_select = true
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size.y = 120
	item_collapsed.connect(_on_collapsed)
	button_clicked.connect(_on_button)

func _ready() -> void:
	_scale = EditorInterface.get_editor_scale()
	var th = EditorInterface.get_editor_theme()
	for e in [[B_EYE, "GuiVisibilityVisible"], [B_ALL_ON, "GuiVisibilityVisible"], [B_ALL_OFF, "GuiVisibilityHidden"], [B_INVERT, "Reload"],
			[B_OPEN, "ExternalLink"], [B_IMAGE, "ImageTexture"], [B_SOUND, "AudioStreamPlayer"], [B_JUMP, "ArrowRight"], ["aus", "GuiVisibilityHidden"]]:
		_icons[e[0]] = th.get_icon(e[1], &"EditorIcons")
	var img = Image.new()
	img.load_svg_from_string(S_ICON, _scale)
	_icons[B_SOLO] = ImageTexture.create_from_image(img)
	_dim = th.get_color(&"font_disabled_color", &"Button")
	_head = th.get_color(&"accent_color", &"Editor")
	_columns()

func set_wide(on: bool) -> void:
	if on == _wide:
		return
	_wide = on
	_columns()
	_build()

func _columns() -> void:
	columns = 3 if _wide else 2
	for i in columns:
		set_column_expand(i, true)
		set_column_clip_content(i, true)
	set_column_expand_ratio(0, 11)
	set_column_expand_ratio(1, 7 if _wide else 9)
	if _wide:
		set_column_expand_ratio(2, 12)

func _val() -> int:
	return columns - 1

func show_gfx(gfx_path: String, model: Dictionary, notes: PackedStringArray) -> void:
	_path = gfx_path
	_model = model
	_notes = notes
	_off.clear()
	_solo.clear()
	_models.clear()
	for id in _open.keys(): # Klappen der Elemente gehören zu dieser GFX, die obersten bleiben, wie sie sind
		if not id in ["kopf", "el", "meld"]:
			_open.erase(id)
	_build()

func set_notes(notes: PackedStringArray) -> void:
	_notes = notes
	_build()


# ====================================================
# KLAPPEN
# ====================================================
func _build() -> void:
	clear()
	_rows.clear()
	var root = create_item()
	if _model.is_empty():
		return
	_fold(root, "kopf", "HEADER", "", ["head"], true, true)
	var els: Array = _model["elements"]
	var it = _fold(root, "el", "GFXELEMENTIDs (%d)" % els.size(), "", ["elements", _path, _model, 0], true, true)
	_all_buttons(it, _path)
	_fold(root, "meld", "MELDUNGEN (%d)" % _notes.size(), "", ["notes"], false, true)

# Zeilen mit Knöpfen: schmal alles in der ersten Spalte über die ganze Breite, breit rechts
func _btn() -> int:
	return _val() if _wide else 0

func _all_buttons(it: TreeItem, gfx_path: String) -> void:
	var c = _btn()
	it.set_expand_right(0, not _wide)
	it.add_button(c, _icons[B_ALL_ON], B_ALL_ON, false, "Alle Elemente zeigen")
	it.add_button(c, _icons[B_ALL_OFF], B_ALL_OFF, false, "Alle Elemente ausblenden")
	it.add_button(c, _icons[B_INVERT], B_INVERT, false, "Gezeigte und ausgeblendete tauschen")
	it.set_meta(&"btn", gfx_path)

# Eine Klappe; what = womit _fill sie füllt
func _fold(parent: TreeItem, id: String, text: String, value: String, what: Array, open: bool, head: bool = false) -> TreeItem:
	var it = create_item(parent)
	it.set_text(0, text)
	it.set_text(_val(), value)
	it.set_metadata(0, {"id": id, "what": what, "filled": false})
	if head:
		it.set_custom_color(0, _head)
	else:
		it.set_custom_color(_val(), _dim)
	if _open.get(id, open):
		_fill(it)
	else:
		create_item(it) # Platzhalter für den Pfeil
		_building = true
		it.collapsed = true
		_building = false
	return it

func _on_collapsed(it: TreeItem) -> void:
	var m = it.get_metadata(0)
	if _building or not m is Dictionary:
		return
	_open[m["id"]] = not it.collapsed
	if not it.collapsed and not m["filled"]:
		_fill_later.call_deferred(it) # während des Mausereignisses legt der Tree keine Einträge an

func _fill_later(it) -> void:
	if is_instance_valid(it) and not it.get_metadata(0)["filled"]:
		for c in it.get_children():
			c.free()
		_fill(it)

func _fill(it: TreeItem) -> void:
	var m: Dictionary = it.get_metadata(0)
	m["filled"] = true
	var w: Array = m["what"]
	var id: String = m["id"]
	match w[0]:
		"head": _fill_head(it)
		"head_more": _fill_lines(it, w[1], func(k, n): return Fields.header_field(k, n))
		"elements": _fill_elements(it, id, w[1], w[2], w[3])
		"element": _fill_element(it, id, w[1], w[2], w[3], w[4])
		"lines": _fill_lines(it, w[1], func(k, n): return Fields.field(k, w[2], n))
		"points": _fill_points(it, w[1])
		"ctrls":
			for i in w[1].size():
				_ctrl(it, "%s/%d" % [id, i], w[1][i])
		"ctrl": _fill_lines(it, w[1]["lines"], func(k, n): return Fields.ctrl_field(k, int(w[1]["type"]), n))
		"keypoints":
			for i in w[1].size():
				_keypoint(it, "%s/%d" % [id, i], i, w[1][i])
		"keypoint":
			_fill_lines(it, w[1]["lines"], func(k, _n): return Fields.keypoint_field(k))
			if not w[1]["ctrls"].is_empty():
				_fold(it, id + "/c", "CtrlTypes (%d)" % w[1]["ctrls"].size(), "", ["ctrls", w[1]["ctrls"]], true)
		"ps": _fill_ps(it, id, w[1])
		"raw": _fill_raw(it, w[1])
		"sub": _fill_sub(it, id, w[1], w[2])
		"notes":
			for n in _notes:
				var r = create_item(it)
				r.set_text(0, n)
				r.set_tooltip_text(0, n)
				r.set_expand_right(0, true)

func _fill_head(it: TreeItem) -> void:
	var first = []
	var more = []
	for l in _model["header"]:
		(first if l["k"] in Fields.HEADER_FIRST else more).append(l)
	_fill_lines(it, first, func(k, n): return Fields.header_field(k, n))
	if not more.is_empty():
		_fold(it, "kopf/mehr", "weitere %d Werte" % more.size(), "", ["head_more", more], false)

# Werte: f(Schlüssel, wievielter) -> Feld (gfx_fields.gd)
func _fill_lines(it: TreeItem, lines: Array, f: Callable) -> void:
	var seen = {}
	for l in lines:
		var n = seen.get(l["k"], 0)
		seen[l["k"]] = n + 1
		_row(it, l, f.call(l["k"], n))

func _row(parent: TreeItem, line: Dictionary, field: Dictionary) -> TreeItem:
	var it = create_item(parent)
	var c = _val()
	var key: String = line["k"]
	var raw: String = line["v"]
	var shown = Fields.show(field["type"], raw)
	it.set_text(0, field["name"])
	it.set_text(c, shown["text"])
	var tip = "%s: %s" % [key, raw]
	if str(field["hint"]) != "":
		tip = "%s\n%s" % [field["hint"], tip]
	it.set_tooltip_text(0, tip)
	it.set_tooltip_text(c, tip)
	if _wide:
		it.set_text(1, key)
		it.set_custom_color(1, _dim)
		it.set_tooltip_text(1, tip)
	if key in Fields.COUNTERS:
		it.set_custom_color(0, _dim)
		it.set_custom_color(c, _dim)
	if shown["color"] != null:
		it.set_icon(c, _swatch([shown["color"]]))
	it.set_metadata(0, {"id": "", "filled": true})
	if raw.strip_edges() == "":
		return it
	match field["type"]:
		"tex": _add(it, B_IMAGE, raw, "Bild zeigen")
		"gfx": _add(it, B_OPEN, raw, "Diese GFX öffnen")
		"sound": _add(it, B_SOUND, raw, "Anhören")
	if key in ["BindEle", "DummyEle"]:
		_add(it, B_JUMP, raw, "Zu diesem Element")
	return it

func _add(it: TreeItem, button: int, meta, tip: String) -> void:
	it.add_button(_val(), _icons[button], button, false, tip)
	it.set_meta(&"btn", meta)


# ====================================================
# ELEMENTE
# ====================================================
func _fill_elements(it: TreeItem, id: String, gfx_path: String, model: Dictionary, level: int) -> void:
	var els: Array = model["elements"]
	for i in els.size():
		var e: Dictionary = els[i]
		var v = _values(e)
		var c = _btn()
		var item = _fold(it, "%s/%d" % [id, i], "%d · %d %s" % [i + 1, int(e["id"]), Fields.element_name(int(e["id"]))],
			_element_value(v) if _wide else "", ["element", gfx_path, i, e, level], false)
		item.set_expand_right(0, not _wide)
		var tip = "%d %s  ·  %s  ·  %s" % [int(e["id"]), Fields.element_name(int(e["id"])), e["name"], _element_value(v)]
		if Fields.ELEMENT_HINTS.has(int(e["id"])):
			tip += "\n" + Fields.ELEMENT_HINTS[int(e["id"])]
		if _is(v, "IsDummy"):
			tip += "\nVorlage: nur als Kopie an Partikeln zu sehen"
		item.set_tooltip_text(0, tip)
		item.set_tooltip_text(_val(), tip)
		if _wide:
			item.set_text(1, e["name"])
			item.set_custom_color(1, _dim)
		var thumb = _thumb(v)
		if thumb != null:
			item.set_icon(c, thumb)
			item.set_icon_max_width(c, int(18 * _scale))
		if int(e["id"]) == 200 and str(v.get("GfxPath", "")).strip_edges() != "":
			item.set_meta(&"sub", v["GfxPath"])
			item.add_button(c, _icons[B_OPEN], B_OPEN, false, "Unter-GFX öffnen: %s" % str(v["GfxPath"]).replace("\\", "/").get_file())
		item.add_button(c, _icons[B_EYE], B_EYE, false, "Ausblenden / zeigen (nur in der Vorschau)")
		item.add_button(c, _icons[B_SOLO], B_SOLO, false, "Nur dieses Element zeigen (Strg: mehrere)")
		item.set_meta(&"btn", [gfx_path, i])
		var rows: Dictionary = _rows.get_or_add(_key(gfx_path), {})
		rows.get_or_add(i, []).append(item)
	_mark(gfx_path)

# Bildchen eines Elements: quadratischer Ausschnitt aus der Mitte des ersten Einzelbilds seiner Textur
func _thumb(v: Dictionary) -> Texture2D:
	var file = str(v.get("TexFile", "")).strip_edges()
	var t: Texture2D = textures.call(file) if textures.is_valid() and file != "" else null
	if t == null:
		return null
	var cell = Vector2(t.get_size()) / Vector2(maxi(1, str(v.get("TexCol", "1")).to_int()), maxi(1, str(v.get("TexRow", "1")).to_int()))
	var a = AtlasTexture.new()
	a.atlas = t
	var side = maxf(1.0, minf(cell.x, cell.y))
	a.region = Rect2((cell - Vector2(side, side)) * 0.5, Vector2(side, side))
	return a

# Was in der Zeile des Elements rechts steht
func _element_value(v: Dictionary) -> String:
	for k in ["GfxPath", "ModelPath", "ECMPath", "Path", "TexFile"]:
		if str(v.get(k, "")).strip_edges() != "":
			return str(v[k]).replace("\\", "/").trim_suffix("/").get_file()
	return str(v.get("Name", ""))

func _values(e: Dictionary) -> Dictionary:
	var v = {}
	for l in e["lines"]:
		if l.has("k") and not v.has(l["k"]):
			v[l["k"]] = l["v"]
	return v

func _is(v: Dictionary, k: String) -> bool:
	return str(v.get(k, "0")).to_int() != 0

func _fill_element(it: TreeItem, id: String, _gfx_path: String, _i: int, e: Dictionary, level: int) -> void:
	var type = int(e["id"])
	var groups = {}
	var ps_lines = []
	var points = []
	for l in e["lines"]:
		if not l.has("k") or l["k"] == "GFXELEMENTID":
			continue
		if l["k"] in ["", "dwColor"]:
			points.append(l)
			continue
		var g: String = "" if l["k"] in Fields.COUNTERS else Fields.field(l["k"], type)["group"]
		if g == "PixelShader":
			ps_lines.append(l)
		elif g != "":
			groups.get_or_add(g, []).append(l)
	var v = _values(e)
	for g in Fields.GROUPS:
		if groups.has(g):
			var val = Fields.blend_name(str(v.get("SrcBlend", "")), str(v.get("DestBlend", ""))) if g == "Aussehen" and v.has("SrcBlend") else ""
			_fold(it, id + "/" + g, g, val, ["lines", groups[g], type], g in Fields.OPEN_GROUPS)
	if not points.is_empty():
		_fold(it, id + "/punkte", "Punkte (%d)" % points.filter(func(l): return l["k"] == "").size(), "", ["points", points], false)
	for b in e["lines"]:
		if not b.has("block"):
			continue
		var n: int = b["items"].size()
		match b["block"]:
			"affectors": _fold(it, id + "/aff", "CtrlTypes der Partikel (%d)" % n, "", ["ctrls", b["items"]], n > 0)
			"ctrls": _fold(it, id + "/lose", "CtrlTypes ohne Keypoint (%d)" % n, "", ["ctrls", b["items"]], n > 0)
			"keypoints": _fold(it, id + "/kp", "Keypoints (%d)" % n, "", ["keypoints", b["items"]], n > 0 and n <= 8)
			"grid": _fold(it, id + "/gitter", "Formen des Gitters (%d Zeilen)" % n, "", ["raw", b["items"]], false)
	var shader = str(v.get("ShaderFile", "")).strip_edges()
	if not ps_lines.is_empty():
		var consts = []
		for b in e["lines"]:
			if b.get("block", "") == "ps":
				consts = b["items"]
		_fold(it, id + "/ps", "PixelShader", shader.get_file() if shader not in ["", "0"] else "keiner", ["ps", [ps_lines, consts]], false)
	if type == 200 and str(v.get("GfxPath", "")).strip_edges() != "" and level < MAX_NESTING:
		_fold(it, id + "/sub", "Elemente der Unter-GFX", str(v["GfxPath"]).replace("\\", "/").get_file(), ["sub", v["GfxPath"], level + 1], false)
	_fold(it, id + "/roh", "Rohtext dieses Elements", "", ["raw", e], false)

func _fill_sub(it: TreeItem, id: String, gfx_path: String, level: int) -> void:
	var key = _key(gfx_path)
	if not _models.has(key):
		_models[key] = Parser.read_model(sources.call(gfx_path)) if sources.is_valid() else {}
	if _models[key].is_empty():
		create_item(it).set_text(0, "nicht in den Spieldaten")
		return
	_all_buttons(it, gfx_path)
	_fill_elements(it, id, gfx_path, _models[key], level)

func _fill_points(it: TreeItem, points: Array) -> void:
	var n = 0
	for i in mini(points.size(), MAX_RAW):
		var l: Dictionary = points[i]
		if l["k"] == "":
			n += 1
		_row(it, l, Fields.field(l["k"], 210)).set_text(0, ("Punkt %d" if l["k"] == "" else "Farbe %d") % n)
	if points.size() > MAX_RAW:
		create_item(it).set_text(0, "... noch %d Zeilen" % (points.size() - MAX_RAW))

func _keypoint(parent: TreeItem, id: String, i: int, kp: Dictionary) -> void:
	var v = _values(kp)
	var it = _fold(parent, id, "Keypoint %d" % i, Fields.show("kp_ms", str(v.get("TimeSpan", "")))["text"], ["keypoint", kp], false)
	if v.has("Color"):
		it.set_icon(_val(), _swatch([Fields.argb(v["Color"])]))

func _ctrl(parent: TreeItem, id: String, c: Dictionary) -> void:
	var type = int(c["type"])
	var v = _values(c)
	var it = _fold(parent, id, "%d %s" % [type, Fields.ctrl_name(type)], _ctrl_value(type, v), ["ctrl", c], false)
	it.set_tooltip_text(0, "%s\nCtrlType %d, %s - %s" % [Fields.CTRL_HINTS.get(type, ""), type, Fields.show("s", str(v.get("StartTime", "0")))["text"],
		Fields.show("s", str(v.get("EndTime", "-1")))["text"]])
	var cols = []
	for l in c["lines"]:
		if l["k"] in ["Color", "BaseColor"]:
			cols.append(Fields.argb(l["v"]))
	if not cols.is_empty():
		it.set_icon(_val(), _swatch(cols))

func _ctrl_value(type: int, v: Dictionary) -> String:
	var out = PackedStringArray()
	match type:
		100, 101, 102, 103, 104:
			for k in ["Vel", "Acc"]:
				if str(v.get(k, "0")).to_float() != 0.0:
					out.append("%s %s" % [k, Fields.show(Fields.ctrl_field(k, type, 0)["type"], v[k])["text"]])
		105: out.append(Fields.show("argb", str(v.get("ColorDelta", "")))["text"])
		106: out.append(Fields.show("scale3", str(v.get("ScaleChage", v.get("ScaleChange", ""))))["text"])
		107, 109: out.append("Ausschlag " + Fields.show("f", str(v.get("Amplitude", "0")))["text"])
		108, 110, 111: out.append("%d %s" % [str(v.get("Count", "0")).to_int(), "Punkte" if type == 110 else "Stufen"])
	return "  ".join(out)

func _fill_ps(it: TreeItem, id: String, w: Array) -> void:
	_fill_lines(it, w[0], func(k, n): return Fields.field(k, 0, n))
	for i in w[1].size():
		var c: Dictionary = w[1][i]
		var v = _values(c)
		var f = _fold(it, "%s/%d" % [id, i], "PSConst c%s" % str(v.get("PSConstIndex", i)), Fields.show("vec4", str(v.get("PSConstValue", "")))["text"],
			["ctrls", []], true)
		_fill_lines(f, c["lines"], func(k, _n): return Fields.ps_field(k))
		for t in c["targets"]:
			var tv = _values(t)
			var r = create_item(f)
			r.set_text(0, "nach %s" % Fields.show("ms", str(tv.get("PSInterval", "0")))["text"])
			r.set_text(_val(), "-> " + Fields.show("vec4", str(tv.get("PSConstValue", "")))["text"])
			r.set_tooltip_text(0, "PSInterval: %s\nPSConstValue: %s" % [tv.get("PSInterval", ""), tv.get("PSConstValue", "")])

# Zeilen wie in der Datei: ein Element (Dictionary) oder die Formen eines Gitters (Array)
func _fill_raw(it: TreeItem, what) -> void:
	var lines = PackedStringArray()
	if what is Array:
		for l in what:
			lines.append(str(l))
	else:
		_raw_lines(what, lines)
	for i in mini(lines.size(), MAX_RAW):
		var r = create_item(it)
		r.set_text(0, lines[i])
		r.set_tooltip_text(0, lines[i])
		r.set_expand_right(0, true)
		r.set_custom_color(0, _dim)
	if lines.size() > MAX_RAW:
		create_item(it).set_text(0, "... noch %d Zeilen" % (lines.size() - MAX_RAW))

func _raw_lines(d: Dictionary, out: PackedStringArray) -> void:
	for l in d.get("lines", []):
		if l.has("k"):
			out.append("%s: %s" % [l["k"], l["v"]] if l["k"] != "" else l["v"])
			continue
		for x in l["items"]:
			if x is Dictionary:
				_raw_lines(x, out)
				for sub in x.get("ctrls", []) + x.get("targets", []):
					_raw_lines(sub, out)
			else:
				out.append(str(x))


# ====================================================
# AUSBLENDEN
# ====================================================
static func _key(p: String) -> String:
	return p.strip_edges().replace("\\", "/").to_lower()

func _count_of(gfx_path: String) -> int:
	var m = _model if _key(gfx_path) == _key(_path) else _models.get(_key(gfx_path), {})
	return m.get("elements", []).size()

func hidden_numbers(gfx_path: String) -> Array:
	var key = _key(gfx_path)
	var solo: Dictionary = _solo.get(key, {})
	if solo.is_empty():
		return _off.get(key, {}).keys()
	return range(_count_of(gfx_path)).filter(func(i): return not solo.has(i))

# GFX (klein geschrieben, mit /), an denen etwas ausgeblendet wurde
func hidden_paths() -> Array:
	var out = _off.keys()
	for k in _solo:
		if not k in out:
			out.append(k)
	return out

func toggle(gfx_path: String, i: int) -> void:
	var key = _key(gfx_path)
	# ein "nur dieses" wird zur gewöhnlichen Auswahl, bevor einzelne umgeschaltet werden
	var off = {}
	for n in hidden_numbers(gfx_path):
		off[n] = true
	_solo.erase(key)
	if not off.erase(i):
		off[i] = true
	_off[key] = off
	_changed(gfx_path)

func solo(gfx_path: String, i: int, more: bool) -> void:
	var key = _key(gfx_path)
	var s: Dictionary = _solo.get(key, {})
	if more:
		if not s.erase(i):
			s[i] = true
	else:
		s = {} if s.size() == 1 and s.has(i) else {i: true}
	_solo[key] = s
	_changed(gfx_path)

func set_all(gfx_path: String, how: int) -> void:
	var key = _key(gfx_path)
	var hidden = hidden_numbers(gfx_path)
	var off = {}
	for i in _count_of(gfx_path):
		if how == B_ALL_OFF or (how == B_INVERT and not i in hidden):
			off[i] = true
	_solo.erase(key)
	_off[key] = off
	_changed(gfx_path)

func _changed(gfx_path: String) -> void:
	_mark(gfx_path)
	hidden_changed.emit(gfx_path)

# Zeilen der Elemente: Auge zu und grau, wenn ausgeblendet
func _mark(gfx_path: String) -> void:
	var key = _key(gfx_path)
	var hidden = {}
	for n in hidden_numbers(gfx_path):
		hidden[int(n)] = true
	var s: Dictionary = _solo.get(key, {})
	for i in _rows.get(key, {}):
		for it in _rows[key][i]:
			if not is_instance_valid(it):
				continue
			var c = _btn()
			for b in it.get_button_count(c):
				match it.get_button_id(c, b):
					B_EYE: it.set_button(c, b, _icons["aus"] if hidden.has(i) else _icons[B_EYE])
					B_SOLO: it.set_button_color(c, b, _head if s.has(i) else Color(1, 1, 1, 0.55))
			if hidden.has(i):
				it.set_custom_color(0, _dim)
			else:
				it.clear_custom_color(0)

func _on_button(it: TreeItem, _column: int, id: int, _mouse: int) -> void:
	var m = it.get_meta(&"btn")
	match id:
		B_EYE: toggle(m[0], m[1])
		B_SOLO: solo(m[0], m[1], Input.is_key_pressed(KEY_CTRL))
		B_ALL_ON, B_ALL_OFF, B_INVERT: set_all(m, id)
		B_OPEN: gfx_wanted.emit.call_deferred(str(it.get_meta(&"sub", m)))
		B_IMAGE: image_wanted.emit(m)
		B_SOUND: sound_wanted.emit(m)
		B_JUMP: _jump.call_deferred(it, str(m))

# Zum Element dieses Namens in derselben GFX (gleiche Namen: das letzte zählt, wie im Original)
func _jump(from: TreeItem, name: String) -> void:
	var up = from
	while up != null and not (up.get_meta(&"btn", null) is Array):
		up = up.get_parent()
	if up == null:
		return
	var gfx_path: String = up.get_meta(&"btn")[0]
	var els: Array = (_model if _key(gfx_path) == _key(_path) else _models.get(_key(gfx_path), {})).get("elements", [])
	for i in range(els.size() - 1, -1, -1):
		if str(els[i]["name"]).strip_edges() == name.strip_edges():
			for it in _rows.get(_key(gfx_path), {}).get(i, []):
				if is_instance_valid(it):
					it.select(0)
					scroll_to_item(it, true)
					return


# ====================================================
# BILDCHEN
# ====================================================
# Farben als Verlauf, links deckend, rechts mit ihrer Deckkraft über Karos
func _swatch(cols: Array) -> Texture2D:
	var key = str(cols)
	if _swatches.has(key):
		return _swatches[key]
	if _swatches.size() > 600:
		_swatches.clear()
	var w = int((26 if cols.size() == 1 else 64) * _scale)
	var h = int(12 * _scale)
	var img = Image.create(w, h, false, Image.FORMAT_RGB8)
	for x in w:
		var c: Color = cols[0]
		if cols.size() > 1:
			var f = float(x) / (w - 1) * (cols.size() - 1)
			var k = mini(int(f), cols.size() - 2)
			c = cols[k].lerp(cols[k + 1], f - k)
		for y in h:
			var a = c.a if (cols.size() > 1 and y >= h / 2.0) or (cols.size() == 1 and x >= w / 2.0) else 1.0
			var check = 0.35 if (int(x / (4 * _scale)) + int(y / (4 * _scale))) % 2 == 0 else 0.6
			img.set_pixel(x, y, Color(check, check, check).lerp(Color(c.r, c.g, c.b), a))
	_swatches[key] = ImageTexture.create_from_image(img)
	return _swatches[key]
