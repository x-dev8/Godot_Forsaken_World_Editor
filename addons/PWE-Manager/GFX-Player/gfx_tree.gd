@tool
extends Tree

# ====================================================
# Klappen des GFX-Players: Header, GFXELEMENTIDs mit ihren Werten, CtrlTypes, Keypoints und PixelShader, Änderungen, Meldungen
# (K2 ansehen, K3 bearbeiten). Grundlage ist das verlustfreie Modell der Datei (gfx_parser.gd read_model): jede Zeile der Datei steht in genau
# einer Klappe, Namen und Einheiten aus gfx_fields.gd, der Original-Schlüssel samt Rohwert im Tooltip (breit: eigene Spalte).
# Klappen füllen sich erst beim Aufklappen: die größte GFX hat 180 Elemente mit 11.400 Zeilen.
#   show_gfx(Dokument, Meldungen)   (gfx_doc.gd; null = nichts offen), refresh() nach einer Änderung: Klappen, Auswahl und Stelle bleiben
#   set_wide(an)                    drei Spalten (Name, Original, Wert) statt zwei
#   hidden_numbers(GfxPath)         ausgeblendete Elemente; Signal hidden_changed(GfxPath) nach jeder Änderung
# Auge blendet ein Element aus, S zeigt nur dieses (Strg: mehrere). Ein Container lässt sich aufklappen: die Elemente seiner
# Unter-GFX haben eigene Schalter (sie gelten für diese Unter-GFX, auch wenn mehrere Container sie zeigen).
# Bearbeiten: Klick auf einen Wert (oder Eingabe) öffnet sein Feld, ja / nein schaltet um; + an einer Klappe fügt etwas hinzu, die
# drei Punkte (oder die rechte Maustaste) an einem Teil öffnen sein Menü; Entf löscht, Strg + D verdoppelt, Alt + Pfeil verschiebt.
# Elemente einer Unter-GFX sind hier nur zu sehen: geändert wird sie, wenn man sie öffnet.
# ====================================================

signal hidden_changed(gfx_path: String)
signal gfx_wanted(gfx_path: String) # Unter-GFX öffnen
signal image_wanted(tex_path: String)
signal sound_wanted(sound_path: String)
signal told(text: String) # kurzer Hinweis für die Statuszeile

const Fields = preload("gfx_fields.gd")
const Parser = preload("../GFX/gfx_parser.gd")
const Doc = preload("gfx_doc.gd")
const Templates = preload("gfx_templates.gd")
const ValueEditor = preload("gfx_value_editor.gd")
const Picker = preload("gfx_picker.gd")
enum { B_EYE, B_SOLO, B_ALL_ON, B_ALL_OFF, B_INVERT, B_OPEN, B_IMAGE, B_SOUND, B_JUMP, B_ADD, B_LESS, B_MENU, B_REVERT }
enum { M_EDIT, M_ORIGINAL, M_COPY_VALUE, M_EMPTY, M_UP, M_DOWN, M_COPY, M_DELETE, M_AS_TEXT, M_PASTE, M_ADD_KEYPOINT, M_ADD_CTRL, M_ADD_AFFECTOR, M_SHADER,
	M_ADD_TARGET, M_ADD_CONST, M_NO_SHADER, M_STAGE, M_STAGE_LESS }
const FILE_TYPES = ["tex", "gfx", "model", "sound", "ecm"]
const MAX_CHANGES = 300 # Zeilen der Klappe ÄNDERUNGEN
const MAX_RAW = 1500 # Zeilen je Rohtext / Gitter
const MAX_NESTING = 4 # Unter-GFX in Unter-GFX (wie die Laufzeit)
const S_ICON = """<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><circle cx="8" cy="8" r="6.6" fill="none" stroke="#e0e0e0" stroke-width="1.3"/><path d="M10.4 5.9C10 4.9 9.1 4.5 8 4.5 6.700 4.5 5.700 5.100 5.700 6.200 5.700 8.500 10.500 7.300 10.500 9.700 10.500 10.900 9.400 11.500 8 11.500 6.800 11.500 5.800 11 5.500 10" fill="none" stroke="#e0e0e0" stroke-width="1.4"/></svg>"""

var textures = Callable() # TexFile -> Texture2D (Vorschaubilder)
var sources = Callable() # GfxPath -> Datei

var _path = ""
var doc: Doc = null
var locked = false # Vergleich mit dem Original läuft: nichts ändern
var span_ms = Callable() # -> Dauer für neue Elemente (ms der GFX, -1 = bleibt)
var live = false # ein Wert wird gerade gezogen / getippt
var _editor: ValueEditor = null
var _picker: Picker = null
var _menu: PopupMenu = null
var _confirm: ConfirmationDialog = null
var _on_yes = Callable()
var _menu_do = Callable() # Nummer im Menü -> tun
var _edited: TreeItem = null # Zeile, deren Feld offen ist
var _pressed: TreeItem = null
var _again = false # refresh() ist bestellt
var _scroll_back = -1.0
var _changes = [] # doc.changes()
var _touched = {} # Nummern der Elemente mit Änderungen
var _mine = Color(1.0, 0.8, 0.4) # geänderte Werte
var _model = {}
var _notes = PackedStringArray()
var _wide = false
var _open = {} # Kennung einer Klappe -> aufgeklappt (bleibt beim Umschalten der Spalten)
var _off = {} # GfxPath (klein) -> {eigene Nummer (Doc.uid): true}
var _solo = {} # GfxPath (klein) -> {eigene Nummer: true}: nur diese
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
	allow_reselect = true
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_minimum_size.y = 120
	item_collapsed.connect(_on_collapsed)
	button_clicked.connect(_on_button)
	item_activated.connect(func(): _edit_value.call_deferred(get_selected()))

func _ready() -> void:
	_scale = EditorInterface.get_editor_scale()
	var th = EditorInterface.get_editor_theme()
	for e in [[B_EYE, "GuiVisibilityVisible"], [B_ALL_ON, "GuiVisibilityVisible"], [B_ALL_OFF, "GuiVisibilityHidden"], [B_INVERT, "Reload"],
			[B_OPEN, "ExternalLink"], [B_IMAGE, "ImageTexture"], [B_SOUND, "AudioStreamPlayer"], [B_JUMP, "ArrowRight"], ["aus", "GuiVisibilityHidden"],
			[B_ADD, "Add"], [B_LESS, "Remove"], [B_MENU, "GuiTabMenuHl"], [B_REVERT, "UndoRedo"]]:
		_icons[e[0]] = th.get_icon(e[1], &"EditorIcons")
	_icons["ja"] = th.get_icon(&"checked", &"CheckBox")
	_icons["nein"] = th.get_icon(&"unchecked", &"CheckBox")
	_mine = th.get_color(&"warning_color", &"Editor")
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

func show_gfx(d: Doc, notes: PackedStringArray) -> void:
	doc = d
	_path = d.path if d != null else ""
	_model = d.model if d != null else {}
	_notes = notes
	_off.clear()
	_solo.clear()
	_models.clear()
	for id in _open.keys(): # Klappen der Elemente gehören zu dieser GFX, die obersten bleiben, wie sie sind
		if not id in ["kopf", "el", "meld", "neu"]:
			_open.erase(id)
	_find_changes()
	_build()

# Nach einer Änderung am Dokument: alles neu, aber an derselben Stelle (aufgeschoben, denn oft kommt sie aus einem Klick hier)
func refresh() -> void:
	if not _again:
		_again = true
		_refresh.call_deferred()

func _refresh() -> void:
	_again = false
	if doc == null:
		return
	_path = doc.path
	_model = doc.model
	_find_changes()
	_build()

func set_notes(notes: PackedStringArray) -> void:
	if notes != _notes:
		_notes = notes
		refresh()

func _find_changes() -> void:
	_changes = doc.changes() if doc != null else []
	_touched.clear()
	for c in _changes:
		if c["element"] >= 0:
			_touched[c["element"]] = true

func change_count() -> int:
	return _changes.size()


# ====================================================
# KLAPPEN
# ====================================================
func _build() -> void:
	var chosen = str(get_selected().get_meta(&"rid", "")) if get_selected() != null else ""
	var bar = _bar()
	var at = bar.value if bar != null else 0.0
	_edited = null
	_pressed = null
	clear()
	_rows.clear()
	var root = create_item()
	if _model.is_empty():
		return
	_fold(root, "kopf", "HEADER", "", ["head"], true, true)
	var els: Array = _model["elements"]
	var it = _fold(root, "el", "GFXELEMENTIDs (%d)" % els.size(), "", ["elements", _path, _model, 0], true, true)
	_all_buttons(it, _path)
	if not _changes.is_empty():
		_fold(root, "neu", "ÄNDERUNGEN (%d)" % _changes.size(), "", ["changes"], false, true)
	_fold(root, "meld", "MELDUNGEN (%d)" % _notes.size(), "", ["notes"], false, true)
	if chosen != "":
		_select(chosen)
	_scroll_back = at
	_restore_scroll.call_deferred()

# Nach dem Neuaufbau wieder an dieselbe Stelle, außer inzwischen wurde zu einer Zeile gesprungen
func _restore_scroll() -> void:
	var bar = _bar()
	if _scroll_back >= 0.0 and bar != null:
		bar.value = _scroll_back
	_scroll_back = -1.0

func _show_row(it: TreeItem) -> void:
	_scroll_back = -1.0
	it.select(0)
	scroll_to_item(it, true)

# Klappe ÄNDERUNGEN auf und zeigen
func show_changes() -> void:
	for it in get_root().get_children() if get_root() != null else []:
		if str(it.get_meta(&"rid", "")) == "neu":
			it.collapsed = false
			_show_row(it)

func _bar() -> VScrollBar:
	for c in get_children(true):
		if c is VScrollBar:
			return c
	return null

func _select(rid: String) -> bool:
	var it = get_root()
	while it != null:
		if str(it.get_meta(&"rid", "")) == rid:
			it.select(0)
			return true
		it = it.get_next_in_tree()
	return false

# Einen Teil (Element, Keypoint, CtrlType, PSConst, Ziel) zeigen und wählen, etwa nach dem Hinzufügen; open: auch ihn aufklappen
func reveal(d: Dictionary, open: bool = true) -> void:
	_reveal_later.call_deferred(d, open)

func _reveal_later(d: Dictionary, open: bool) -> void:
	var ids = _way_to(d)
	if ids.is_empty():
		return
	for id in ids.slice(0, ids.size() if open else -1):
		_open[id] = true
	_again = false
	_refresh()
	_find_row(ids[-1])

func _find_row(rid: String) -> void:
	var it = get_root()
	while it != null:
		if str(it.get_meta(&"rid", "")) == rid:
			_show_row(it)
			return
		it = it.get_next_in_tree()

# Klappen von oben bis zu einem Teil
const FOLD_OF = {"keypoints": "kp", "affectors": "aff", "ps": "ps", "ctrls": "lose"}

func _way_to(d: Dictionary) -> Array:
	for e in _model.get("elements", []):
		var way = ["el", "el/%d" % Doc.uid(e)]
		if is_same(e, d):
			return way
		for l in e["lines"]:
			if not FOLD_OF.has(l.get("block", "")):
				continue
			var fold = "%s/%s" % [way[1], FOLD_OF[l["block"]]]
			for x in l["items"]:
				var id = "%s/%d" % [fold, Doc.uid(x)]
				if is_same(x, d):
					return way + [fold, id]
				for c in x.get("ctrls", []):
					if is_same(c, d):
						return way + [fold, id, id + "/c", "%s/c/%d" % [id, Doc.uid(c)]]
				for t in x.get("targets", []):
					if is_same(t, d):
						return way + [fold, id, "%s/%d" % [id, Doc.uid(t)]]
	return []

# In einer aufgeklappten Unter-GFX (nur ansehen)?
func _nested(it: TreeItem) -> bool:
	while it != null:
		var m = it.get_metadata(0)
		if m is Dictionary and m.get("what", [""])[0] == "sub":
			return true
		it = it.get_parent()
	return false

func _can_edit(it: TreeItem) -> bool:
	return doc != null and not locked and not _nested(it)

func _part_button(it: TreeItem, button: int, tip: String) -> void:
	if doc != null and not _nested(it):
		it.add_button(_btn(), _icons[button], button, false, tip)

# Zeilen mit Knöpfen: schmal alles in der ersten Spalte über die ganze Breite, breit rechts
func _btn() -> int:
	return _val() if _wide else 0

func _all_buttons(it: TreeItem, gfx_path: String) -> void:
	var c = _btn()
	it.set_expand_right(0, not _wide)
	_part_button(it, B_ADD, "Element hinzufügen")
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
	it.set_meta(&"rid", id)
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
		"lines": _fill_lines(it, w[1], func(k, n): return Fields.field(k, w[2], n), w[3])
		"points": _fill_points(it, w[1])
		"ctrls":
			for i in w[1].size():
				_ctrl(it, "%s/%d" % [id, Doc.uid(w[1][i])], w[1], i, w[2], w[3])
		"ctrl": _fill_lines(it, w[1]["lines"], func(k, n): return Fields.ctrl_field(k, int(w[1]["type"]), n), w[1])
		"keypoints":
			for i in w[1].size():
				_keypoint(it, "%s/%d" % [id, Doc.uid(w[1][i])], w[1], i, w[2])
		"keypoint":
			_fill_lines(it, w[1]["lines"], func(k, _n): return Fields.keypoint_field(k))
			var n = w[1]["ctrls"].size()
			var types = Templates.ctrls_for(int(w[2]["id"]), false)
			if n > 0 or (not types.is_empty() and not _nested(it)):
				var c = _fold(it, id + "/c", "CtrlTypes (%d)" % n, "", ["ctrls", w[1]["ctrls"], w[1], "CtrlMethodCount"], n > 0)
				_adder(c, "CtrlType hinzufügen: wirkt auf das Element" if not int(w[2]["id"]) in Templates.PARTICLE_IDS else "CtrlType hinzufügen: wirkt auf die Quelle der Partikel",
					{"kind": "ctrls", "owner": w[1], "list": w[1]["ctrls"], "key": "CtrlMethodCount", "e": w[2]})
		"ps": _fill_ps(it, id, w[1], w[2])
		"ps_const": _fill_const(it, id, w[1])
		"target": _fill_lines(it, w[1]["lines"], func(k, _n): return Fields.ps_field(k))
		"changes": _fill_changes(it)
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

# Plus an einer Klappe; add: was das Menü dazu braucht
func _adder(it: TreeItem, tip: String, add: Dictionary) -> void:
	if doc != null and not _nested(it):
		it.set_expand_right(0, not _wide)
		it.add_button(_btn(), _icons[B_ADD], B_ADD, false, tip)
		it.set_meta(&"add", add)

# Werte: f(Schlüssel, wievielter) -> Feld (gfx_fields.gd); part: Teil, dessen Zeilen es sind (Stufen)
func _fill_lines(it: TreeItem, lines: Array, f: Callable, part: Dictionary = {}) -> void:
	var seen = {}
	var rid = str(it.get_meta(&"rid", ""))
	for l in lines:
		var n = seen.get(l["k"], 0)
		seen[l["k"]] = n + 1
		var r = _row(it, l, f.call(l["k"], n))
		r.set_meta(&"rid", "%s/%s#%d" % [rid, l["k"], n])
		if not part.is_empty() and l["k"] in ["Count", "PathNum"] and not Doc.stages_of(part).is_empty() and not _nested(it):
			r.set_meta(&"stages", part)
			r.add_button(_val(), _icons[B_ADD], B_ADD, false, "Noch eine (Kopie der letzten)")
			r.add_button(_val(), _icons[B_LESS], B_LESS, false, "Die letzte löschen")

func _row(parent: TreeItem, line: Dictionary, field: Dictionary) -> TreeItem:
	var it = create_item(parent)
	var key: String = line["k"]
	var raw: String = line["v"]
	it.set_text(0, field["name"])
	if _wide:
		it.set_text(1, key)
		it.set_custom_color(1, _dim)
	it.set_metadata(0, {"id": "", "filled": true})
	it.set_meta(&"line", line)
	it.set_meta(&"field", field)
	_paint(it)
	if raw.strip_edges() == "":
		return it
	match field["type"]:
		"tex": _add(it, B_IMAGE, raw, "Bild zeigen")
		"gfx": _add(it, B_OPEN, raw, "Diese GFX öffnen")
		"sound": _add(it, B_SOUND, raw, "Anhören")
	if key in ["BindEle", "DummyEle"]:
		_add(it, B_JUMP, raw, "Zu diesem Element")
	return it

# Wert, Farbe und Tooltip einer Zeile nach ihrem jetzigen Stand
func _paint(it: TreeItem) -> void:
	var line: Dictionary = it.get_meta(&"line")
	var field: Dictionary = it.get_meta(&"field")
	var key: String = line["k"]
	var raw: String = line["v"]
	var c = _val()
	var shown = Fields.show(field["type"], raw)
	it.set_text(c, shown["text"])
	var tip = "%s: %s" % [key, raw]
	var why = Fields.locked(key)
	if why != "":
		tip = "%s\n%s" % [why, tip]
	if str(field["hint"]) != "":
		tip = "%s\n%s" % [field["hint"], tip]
	var mine = doc != null and doc.has_oem() and line.has("o") and line["o"] != raw
	if mine:
		tip += "\nOriginal: %s" % line["o"]
	for i in columns:
		it.set_tooltip_text(i, tip)
	if why != "":
		it.set_custom_color(0, _dim)
		it.set_custom_color(c, _dim)
	elif mine:
		it.set_custom_color(0, _mine)
	else:
		it.clear_custom_color(0)
	if shown["color"] != null:
		it.set_icon(c, _swatch([shown["color"]]))
	elif field["type"] == "bool":
		it.set_icon(c, _icons["ja" if shown["text"] == "ja" else "nein"])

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
		var item = _fold(it, "%s/%d" % [id, Doc.uid(e)], "%d · %d %s" % [i + 1, int(e["id"]), Fields.element_name(int(e["id"]))],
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
		_part_button(item, B_MENU, "Kopieren, verschieben, löschen, etwas hinzufügen (auch rechte Maustaste)")
		item.set_meta(&"btn", [gfx_path, i])
		if level == 0:
			item.set_meta(&"part", {"kind": "element", "i": i, "e": e})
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
	var fits = Templates.ctrls_for(type, false)
	for g in Fields.GROUPS:
		if groups.has(g):
			var val = Fields.blend_name(str(v.get("SrcBlend", "")), str(v.get("DestBlend", ""))) if g == "Aussehen" and v.has("SrcBlend") else ""
			_fold(it, id + "/" + g, g, val, ["lines", groups[g], type, e], g in Fields.OPEN_GROUPS)
	if not points.is_empty():
		_fold(it, id + "/punkte", "Punkte (%d)" % points.filter(func(l): return l["k"] == "").size(), "", ["points", points], false)
	for b in e["lines"]:
		if not b.has("block"):
			continue
		var n: int = b["items"].size()
		match b["block"]:
			"affectors":
				var f = _fold(it, id + "/aff", "CtrlTypes der Partikel (%d)" % n, "", ["ctrls", b["items"], e, "AffectorCount"], n > 0)
				if type in Templates.PARTICLE_IDS:
					_adder(f, "CtrlType hinzufügen: wirkt auf jeden Partikel", {"kind": "affectors", "owner": e, "list": b["items"], "key": "AffectorCount", "e": e})
			"ctrls": _fold(it, id + "/lose", "Kurve der Partikel" if type == 125 else "CtrlTypes ohne Keypoint (%d)" % n, "", ["ctrls", b["items"], e, "CtrlMethodCount"], n > 0)
			"keypoints":
				var f = _fold(it, id + "/kp", "Keypoints (%d)" % n, "", ["keypoints", b["items"], e], n > 0 and n <= 8)
				_adder(f, "Keypoint hinzufügen (Kopie des letzten)", {"kind": "keypoints", "e": e})
			"grid": _fold(it, id + "/gitter", "Formen des Gitters (%d Zeilen)" % n, "", ["raw", b["items"]], false)
	var shader = str(v.get("ShaderFile", "")).strip_edges()
	if not ps_lines.is_empty() or (level == 0 and not fits.is_empty() and type != 130 and doc != null):
		var consts = []
		for b in e["lines"]:
			if b.get("block", "") == "ps":
				consts = b["items"]
		var on = shader not in ["", "0"]
		var f = _fold(it, id + "/ps", "PixelShader", ("%s (%s)" % [shader.get_file(), Templates.SHADER_NAMES[shader]] if Templates.SHADER_NAMES.has(shader) else shader) if on else "keiner",
			["ps", [ps_lines, consts], e], false)
		_adder(f, "Shader wählen, PSConst hinzufügen", {"kind": "ps", "e": e})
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
		var r = _row(it, l, Fields.field(l["k"], 210))
		r.set_text(0, ("Punkt %d" if l["k"] == "" else "Farbe %d") % n)
		r.set_meta(&"rid", "%s/%s#%d" % [it.get_meta(&"rid", ""), l["k"], n])
	if points.size() > MAX_RAW:
		create_item(it).set_text(0, "... noch %d Zeilen" % (points.size() - MAX_RAW))

func _keypoint(parent: TreeItem, id: String, list: Array, i: int, e: Dictionary) -> void:
	var kp: Dictionary = list[i]
	var v = _values(kp)
	var it = _fold(parent, id, "Keypoint %d" % i, Fields.show("kp_ms", str(v.get("TimeSpan", "")))["text"], ["keypoint", kp, e], false)
	_new_mark(it, kp)
	_part_button(it, B_MENU, "Kopieren, verschieben, löschen")
	it.set_meta(&"part", {"kind": "keypoint", "i": i, "list": list, "owner": e, "key": "KEYPOINTCOUNT", "e": e, "d": kp})
	if v.has("Color"):
		it.set_icon(_val(), _swatch([Fields.argb(v["Color"])]))

# Neuer Teil (nicht im Original)
func _new_mark(it: TreeItem, d: Dictionary) -> void:
	if doc != null and doc.has_oem() and not d.has("oi") and not _nested(it):
		it.set_custom_color(0, _mine)

func _ctrl(parent: TreeItem, id: String, list: Array, i: int, owner: Dictionary, key: String) -> void:
	var c: Dictionary = list[i]
	var type = int(c["type"])
	var v = _values(c)
	var it = _fold(parent, id, "%d %s" % [type, Fields.ctrl_name(type)], _ctrl_value(type, v), ["ctrl", c], false)
	_new_mark(it, c)
	_part_button(it, B_MENU, "Kopieren, verschieben, löschen")
	it.set_meta(&"part", {"kind": "ctrl", "i": i, "list": list, "owner": owner, "key": key, "d": c})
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

func _fill_ps(it: TreeItem, id: String, w: Array, e: Dictionary) -> void:
	_fill_lines(it, w[0], func(k, n): return Fields.field(k, 0, n))
	for i in w[1].size():
		var c: Dictionary = w[1][i]
		var v = _values(c)
		var cid = "%s/%d" % [id, Doc.uid(c)]
		var f = _fold(it, cid, "PSConst c%s" % str(v.get("PSConstIndex", i)), Fields.show("vec4", str(v.get("PSConstValue", "")))["text"],
			["ps_const", c], true)
		_new_mark(f, c)
		_part_button(f, B_MENU, "Ziel hinzufügen, kopieren, verschieben, löschen")
		f.set_meta(&"part", {"kind": "const", "i": i, "list": w[1], "owner": e, "key": "PSConstCount", "d": c})

func _fill_const(it: TreeItem, id: String, c: Dictionary) -> void:
	_fill_lines(it, c["lines"], func(k, _n): return Fields.ps_field(k))
	for i in c["targets"].size():
		var t: Dictionary = c["targets"][i]
		var tv = _values(t)
		var r = _fold(it, "%s/%d" % [id, Doc.uid(t)], "nach %s" % Fields.show("ms", str(tv.get("PSInterval", "0")))["text"],
			"-> " + Fields.show("vec4", str(tv.get("PSConstValue", "")))["text"], ["target", t], false)
		_new_mark(r, t)
		_part_button(r, B_MENU, "Kopieren, verschieben, löschen")
		r.set_meta(&"part", {"kind": "target", "i": i, "list": c["targets"], "owner": c, "key": "PSTargetCount", "d": t})

# Unterschiede zum Original, jeder einzeln zurückzunehmen
const PART_NAMES = {"element": "Element", "keypoints": "Keypoint", "ctrls": "CtrlType", "affectors": "CtrlType", "ps": "PSConst", "targets": "Ziel"}

func _fill_changes(it: TreeItem) -> void:
	for n in mini(_changes.size(), MAX_CHANGES):
		var c: Dictionary = _changes[n]
		var where = PackedStringArray(["Kopf" if c["element"] < 0 and c.get("what", "") != "element" else ""])
		if c["element"] >= 0:
			where = PackedStringArray([str(c["element"] + 1)])
		for p in c["path"]:
			where.append(_part_text(p[0], p[2], p[1]))
		var value = ""
		match c["kind"]:
			"wert", "zeile":
				var f = _field_of(c)
				where.append(f["name"])
				value = "%s -> %s" % [Fields.show(f["type"], c["old"])["text"] if c["kind"] == "wert" else "(neu)", Fields.show(f["type"], c["new"])["text"]]
			"neu": value = "neu" if not c["path"].is_empty() or c["what"] == "element" else "neu: " + _part_text(c["what"], c["part"], -1)
			"weg":
				where.append(_part_text(c["what"], c["part"], c["at"]))
				value = "gelöscht"
			"zeilen_weg": value = "%d Zeilen weniger" % c["count"]
			"platz": value = "andere Reihenfolge (%s)" % PART_NAMES[c["what"]]
			"gitter": value = "Formen des Gitters"
		if c["kind"] == "neu" and c["what"] == "element":
			where.append(_part_text("element", c["part"], -1))
		var r = create_item(it)
		var text = " · ".join(Array(where).filter(func(w): return w != ""))
		r.set_text(0, text)
		r.set_text(_val(), value)
		for i in columns:
			r.set_tooltip_text(i, "%s\n%s" % [text, value])
		r.set_metadata(0, {"id": "", "filled": true})
		r.set_meta(&"change", c)
		if c["kind"] in ["wert", "neu", "weg", "platz"]:
			r.add_button(_val(), _icons[B_REVERT], B_REVERT, false, "Das wieder wie im Original")
	if _changes.size() > MAX_CHANGES:
		create_item(it).set_text(0, "... noch %d" % (_changes.size() - MAX_CHANGES))

func _part_text(what: String, d: Dictionary, i: int) -> String:
	match what:
		"element": return ("%d %s %s" % [int(d["id"]), Fields.element_name(int(d["id"])), d.get("name", "")]).strip_edges()
		"ctrls", "affectors": return "%d %s" % [int(d["type"]), Fields.ctrl_name(int(d["type"]))]
		"ps": return "PSConst c%s" % Doc.value(d, "PSConstIndex")
	return PART_NAMES[what] + (" %d" % i if i >= 0 else "")

func _field_of(c: Dictionary) -> Dictionary:
	var key: String = c["line"]["k"]
	if c["element"] < 0:
		return Fields.header_field(key)
	if c["path"].is_empty():
		return Fields.field(key, int(_model["elements"][c["element"]]["id"]))
	var p: Array = c["path"][-1]
	match p[0]:
		"keypoints": return Fields.keypoint_field(key)
		"ctrls", "affectors": return Fields.ctrl_field(key, int(p[2]["type"]), 0)
	return Fields.ps_field(key)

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

func _elements_of(gfx_path: String) -> Array:
	return (_model if _key(gfx_path) == _key(_path) else _models.get(_key(gfx_path), {})).get("elements", [])

# Nummern (ab 0) der ausgeblendeten Elemente, wie sie jetzt stehen
func hidden_numbers(gfx_path: String) -> Array:
	var key = _key(gfx_path)
	var solo: Dictionary = _solo.get(key, {})
	var off: Dictionary = _off.get(key, {})
	if solo.is_empty() and off.is_empty():
		return []
	var els = _elements_of(gfx_path)
	return range(els.size()).filter(func(i): return off.has(Doc.uid(els[i])) if solo.is_empty() else not solo.has(Doc.uid(els[i])))

# Dieselben im Original (Vergleich)
func hidden_oem_numbers() -> Array:
	return hidden_numbers(_path).map(func(i): return int(_model["elements"][i].get("oi", -1))).filter(func(i): return i >= 0)

# GFX (klein geschrieben, mit /), an denen etwas ausgeblendet wurde
func hidden_paths() -> Array:
	var out = _off.keys()
	for k in _solo:
		if not k in out:
			out.append(k)
	return out

func toggle(gfx_path: String, i: int) -> void:
	var key = _key(gfx_path)
	var els = _elements_of(gfx_path)
	# ein "nur dieses" wird zur gewöhnlichen Auswahl, bevor einzelne umgeschaltet werden
	var off = {}
	for n in hidden_numbers(gfx_path):
		off[Doc.uid(els[n])] = true
	_solo.erase(key)
	if not off.erase(Doc.uid(els[i])):
		off[Doc.uid(els[i])] = true
	_off[key] = off
	_changed(gfx_path)

func solo(gfx_path: String, i: int, more: bool) -> void:
	var key = _key(gfx_path)
	var u = Doc.uid(_elements_of(gfx_path)[i])
	var s: Dictionary = _solo.get(key, {})
	if more:
		if not s.erase(u):
			s[u] = true
	else:
		s = {} if s.size() == 1 and s.has(u) else {u: true}
	_solo[key] = s
	_changed(gfx_path)

func set_all(gfx_path: String, how: int) -> void:
	var key = _key(gfx_path)
	var hidden = hidden_numbers(gfx_path)
	var els = _elements_of(gfx_path)
	var off = {}
	for i in els.size():
		if how == B_ALL_OFF or (how == B_INVERT and not i in hidden):
			off[Doc.uid(els[i])] = true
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
	var els = _elements_of(gfx_path)
	var own = key == _key(_path)
	for i in _rows.get(key, {}):
		for it in _rows[key][i]:
			if not is_instance_valid(it):
				continue
			var c = _btn()
			for b in it.get_button_count(c):
				match it.get_button_id(c, b):
					B_EYE: it.set_button(c, b, _icons["aus"] if hidden.has(i) else _icons[B_EYE])
					B_SOLO: it.set_button_color(c, b, _head if s.has(Doc.uid(els[i])) else Color(1, 1, 1, 0.55))
			if hidden.has(i):
				it.set_custom_color(0, _dim)
			elif own and _touched.has(i):
				it.set_custom_color(0, _mine)
			else:
				it.clear_custom_color(0)

func _on_button(it: TreeItem, _column: int, id: int, mouse: int) -> void:
	if mouse != MOUSE_BUTTON_LEFT:
		return
	var m = it.get_meta(&"btn", null)
	match id:
		B_EYE: toggle(m[0], m[1])
		B_SOLO: solo(m[0], m[1], Input.is_key_pressed(KEY_CTRL))
		B_ALL_ON, B_ALL_OFF, B_INVERT: set_all(m, id)
		B_OPEN: gfx_wanted.emit.call_deferred(str(it.get_meta(&"sub", m)))
		B_IMAGE: image_wanted.emit(m)
		B_SOUND: sound_wanted.emit(m)
		B_JUMP: _jump.call_deferred(it, str(m))
		B_ADD: _add_clicked.call_deferred(it)
		B_LESS:
			if _can_edit(it) and not doc.set_stage(it.get_meta(&"stages"), false):
				told.emit("Weniger geht hier nicht")
		B_MENU: _show_menu.call_deferred(it)
		B_REVERT:
			if _can_edit(it):
				doc.revert(it.get_meta(&"change"))

# Zum Element dieses Namens in derselben GFX (gleiche Namen: das letzte zählt, wie im Original)
func _jump(from: TreeItem, name: String) -> void:
	var up = from
	while up != null and not (up.get_meta(&"btn", null) is Array):
		up = up.get_parent()
	if up == null:
		return
	var gfx_path: String = up.get_meta(&"btn")[0]
	var els = _elements_of(gfx_path)
	for i in range(els.size() - 1, -1, -1):
		if str(els[i]["name"]).strip_edges() == name.strip_edges():
			for it in _rows.get(_key(gfx_path), {}).get(i, []):
				if is_instance_valid(it):
					it.select(0)
					scroll_to_item(it, true)
					return


# ====================================================
# BEARBEITEN
# ====================================================
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var it = get_item_at_position(event.position)
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_pressed = it if it != null and get_button_id_at_position(event.position) < 0 else null
			elif it != null and it == _pressed:
				_pressed = null
				if it.has_meta(&"change"):
					_go_to_change.call_deferred(it.get_meta(&"change"))
				elif get_column_at_position(event.position) == _val():
					_edit_value.call_deferred(it)
		elif event.button_index == MOUSE_BUTTON_RIGHT and not event.pressed and it != null:
			_show_menu.call_deferred(it)
	elif event is InputEventKey and event.pressed and get_selected() != null:
		var part: Dictionary = get_selected().get_meta(&"part", {})
		if part.is_empty() or not _can_edit(get_selected()):
			return
		if event.keycode == KEY_DELETE:
			_delete.call_deferred(part)
		elif event.keycode == KEY_D and event.ctrl_pressed:
			_copy.call_deferred(part)
		elif event.keycode in [KEY_UP, KEY_DOWN] and event.alt_pressed:
			_move.call_deferred(part, -1 if event.keycode == KEY_UP else 1)
		else:
			return
		accept_event()

# Feld eines Werts öffnen; ja / nein schaltet gleich um
func _edit_value(it) -> void:
	if not is_instance_valid(it) or it == null or not it.has_meta(&"line"):
		return
	var line: Dictionary = it.get_meta(&"line")
	var field: Dictionary = it.get_meta(&"field")
	var key: String = line["k"]
	var why = Fields.locked(key)
	if doc == null or locked or _nested(it):
		told.emit("Vergleich mit dem Original läuft: erst ausschalten" if locked else "Teil einer Unter-GFX: zum Ändern diese GFX öffnen")
		return
	if why != "":
		told.emit("%s: %s" % [field["name"], why])
		return
	var type: String = field["type"]
	var name: String = field["name"]
	if type == "bool":
		var on = Fields.show("bool", line["v"])["text"] == "ja"
		if key == "ShakeCam" and _of_header(it):
			doc.set_shake(not on)
		else:
			doc.set_values(name, [[line, "0" if on else "1"]])
		return
	var part = _element_of(it)
	if Fields.CHOICES.has(type):
		_choose(it, _choice_items(type, line, part))
		return
	if type in FILE_TYPES:
		_pick(type, line["v"], func(v): doc.set_values(name, [[line, v]]))
		return
	if key == "ShaderFile":
		_choose(it, _shader_items(part))
		return
	var choices = []
	if key in ["BindEle", "DummyEle"] and not part.is_empty():
		choices.append(["(keines)", ""])
		for e in _model["elements"]:
			if not is_same(e, part) and (key == "BindEle" or _is(_values(e), "IsDummy")):
				choices.append(["%s  ·  %d %s" % [e["name"], int(e["id"]), Fields.element_name(int(e["id"]))], str(e["name"])])
	_edited = it
	live = true
	_popup_editor().edit(_screen_rect(it, _val()), field, key, line["v"], choices)

func _popup_editor() -> ValueEditor:
	if _editor == null:
		_editor = ValueEditor.new()
		_editor.live.connect(_on_live)
		_editor.done.connect(_on_value_done)
		add_child(_editor, false, Node.INTERNAL_MODE_FRONT)
	return _editor

func _on_live(raw: String) -> void:
	if is_instance_valid(_edited) and _edited != null:
		doc.show_value(_edited.get_meta(&"line"), raw)
		_paint(_edited)

func _on_value_done(raw: String, old: String) -> void:
	live = false
	if not is_instance_valid(_edited) or _edited == null:
		return
	var it = _edited
	_edited = null
	var line: Dictionary = it.get_meta(&"line")
	var e = _element_of(it)
	if raw != old and line["k"] == "Name" and not e.is_empty() and is_same(Doc.find(e["lines"], "Name"), line):
		doc.show_value(line, old)
		doc.rename(e, raw)
		return
	line["v"] = raw
	doc.set_values(str(it.get_meta(&"field")["name"]), [[line, raw, old]])
	if raw == old:
		refresh()

func _screen_rect(it: TreeItem, column: int) -> Rect2i:
	var r = get_item_area_rect(it, column)
	return Rect2i(Vector2i(get_screen_position() + r.position), Vector2i(r.size))

# Element, zu dem eine Zeile gehört, {} = Kopf
func _element_of(it: TreeItem) -> Dictionary:
	while it != null:
		var p: Dictionary = it.get_meta(&"part", {})
		if p.get("kind", "") == "element":
			return p["e"]
		it = it.get_parent()
	return {}

func _of_header(it: TreeItem) -> bool:
	return _element_of(it).is_empty()

func _pick(kind: String, now: String, after: Callable) -> void:
	if _picker == null:
		_picker = Picker.new()
		_picker.source = importer
		_picker.texture = textures
		_picker.play_sound = func(p): sound_wanted.emit(p)
		_picker.extra = new_gfx
		add_child(_picker, false, Node.INTERNAL_MODE_FRONT)
	_picker.pick(kind, now, after)

var importer = Callable() # -> Importer der Vorschau (Dateilisten)
var new_gfx = Callable() # -> GFX nur in GFX_Edit

# Auswahl als Menü: items = [[Text, tun (Callable), angehakt, Tooltip], ...], Text "" = Trennlinie
func _choose(it: TreeItem, items: Array, column: int = -1) -> void:
	if _menu == null:
		_menu = PopupMenu.new()
		_menu.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		_menu.id_pressed.connect(func(id): _menu_do.call(id))
		add_child(_menu, false, Node.INTERNAL_MODE_FRONT)
	_menu.clear()
	var todo = {}
	for i in items.size():
		if items[i][0] == "" or not items[i][1] is Callable:
			_menu.add_separator(items[i][0])
			continue
		_menu.add_item(items[i][0], i)
		var at = _menu.item_count - 1
		if items[i].size() > 2 and items[i][2]:
			_menu.set_item_as_radio_checkable(at, true)
			_menu.set_item_checked(at, true)
		if items[i].size() > 3:
			_menu.set_item_tooltip(at, items[i][3])
		todo[i] = items[i][1]
	_menu_do = func(id): todo[id].call()
	_menu.reset_size()
	var r = _screen_rect(it, _val() if column < 0 else column)
	_menu.popup(Rect2i(r.position + Vector2i(0, r.size.y), Vector2i.ZERO))

func _choice_items(type: String, line: Dictionary, e: Dictionary) -> Array:
	var out = []
	if type == "blend":
		var src = Doc.find(e["lines"], "SrcBlend")
		var dst = Doc.find(e["lines"], "DestBlend")
		var now = "%d/%d" % [str(src["v"]).to_int(), str(dst["v"]).to_int()]
		for k in Fields.BLEND_PAIR:
			var p = k.split("/")
			out.append(["%s (%s)" % [Fields.BLEND_PAIR[k], k], func(): doc.set_values("Mischen", [[src, p[0]], [dst, p[1]]]), k == now])
		out.append(["nur dieser Wert", null])
	var names: Dictionary = Fields.CHOICES[type]
	for k in names:
		out.append(["%s (%d)" % [names[k], k], func(): doc.set_values("Auswahl", [[line, str(k)]]), str(line["v"]).to_int() == k])
	return out

func _shader_items(e: Dictionary) -> Array:
	var now = Doc.value(e, "ShaderFile").strip_edges()
	var out = [["keiner", func(): doc.set_shader(e, ""), now in ["", "0"]], ["", null]]
	var model = int(e["id"]) in [160, 230]
	for k in Templates.SHADERS:
		if (k in Templates.MODEL_SHADERS) and not model:
			continue # wirken nur auf Modelle
		out.append(["%s  ·  %s" % [Templates.SHADER_NAMES[k], k], func(): _set_shader(e, k), k == now, Templates.SHADER_HINTS.get(k, "")])
	return out

func _set_shader(e: Dictionary, sdr: String) -> void:
	doc.set_shader(e, sdr)
	if doc.version() < 92:
		told.emit("Dateiversion %d kennt PixelShader noch nicht: Player und Client zeigen ihn, der Original-Client nicht" % doc.version())

# Plus an einer Klappe
func _add_clicked(it) -> void:
	if not is_instance_valid(it) or not _can_edit(it):
		if locked:
			told.emit("Vergleich mit dem Original läuft: erst ausschalten")
		return
	if it.has_meta(&"stages"):
		if not doc.set_stage(it.get_meta(&"stages"), true):
			told.emit("Mehr rechnet die Laufzeit nicht")
		return
	var a: Dictionary = it.get_meta(&"add", {})
	match a.get("kind", "element"):
		"element": _choose(it, _new_element_items(), _btn())
		"ctrls", "affectors": _choose(it, _ctrl_items(a), _btn())
		"keypoints": _add_keypoint(a["e"], Doc.block(a["e"], "keypoints").size() - 1)
		"ps":
			var items = _shader_items(a["e"])
			items.append(["", null])
			items.append(["PSConst hinzufügen", func(): _add_const(a["e"])])
			_choose(it, items, _btn())

func _add_const(e: Dictionary) -> void:
	var list = Doc.block(e, "ps")
	if Doc.value(e, "ShaderFile").strip_edges() in ["", "0"]:
		told.emit("Erst einen Shader wählen")
		return
	var used = list.map(func(c): return Doc.value(c, "PSConstIndex").to_int())
	var n = 0
	while n in used:
		n += 1
	var c = Templates.ps_const(str(n))
	doc.splice("PSConst hinzufügen", list, list.size(), 0, [c], e["lines"], "PSConstCount")
	reveal(c)

func _add_keypoint(e: Dictionary, i: int) -> void:
	if doc.add_keypoint(e, i):
		told.emit("Keypoint %d blieb für immer (-1): er dauert jetzt 1000 ms, der neue bleibt" % i)
	reveal(Doc.block(e, "keypoints")[i + 1 if i >= 0 else 0])

func _ctrl_items(a: Dictionary) -> Array:
	var out = []
	for t in Templates.ctrls_for(int(a["e"]["id"]), a["kind"] == "affectors"):
		out.append(["%d  %s" % [t, Fields.ctrl_name(t)], func(): _add_ctrl(a, t), false, Fields.CTRL_HINTS.get(t, "")])
	return out

func _add_ctrl(a: Dictionary, type: int) -> void:
	doc.add_ctrl(a["owner"], a["list"], a["key"], type)
	reveal(a["list"][-1])

func _new_element_items() -> Array:
	var out = []
	for id in Templates.ids():
		out.append(["%d  %s" % [id, Fields.element_name(id)], func(): _new_element(id), false, Fields.ELEMENT_HINTS.get(id, "")])
	if not Doc.elements_of(DisplayServer.clipboard_get()).is_empty():
		out.append(["", null])
		out.append(["Element aus der Zwischenablage", _paste])
	return out

# Neu und trotzdem nichts zu sehen: warum
const NOT_SEEN = {110: "Ein Band entsteht erst in Bewegung: im Menü Ansicht (drei Punkte) \"kreist\" wählen",
	180: "Ein Blitz-Band entsteht erst in Bewegung: im Menü Ansicht (drei Punkte) \"kreist\" wählen",
	130: "Licht sieht man nur auf Flächen: im Menü Ansicht (drei Punkte) den Boden \"Fläche\" wählen",
	170: "Klang: hörbar mit dem Lautsprecher-Schalter unter dem Bild"}

# Hinter das gewählte Element, sonst ans Ende; Arten mit einer Datei fragen erst nach ihr
func _new_element(id: int) -> void:
	var key = Templates.file_key(id)
	if key == "":
		_insert_element(id, "")
		return
	_pick(Fields.field(key, id)["type"], "", func(f): _insert_element(id, f))

func _insert_element(id: int, file: String) -> void:
	var e = Templates.element(id, doc.version(), doc.free_name(), int(span_ms.call()) if span_ms.is_valid() else 2000, file)
	doc.add_element(_insert_at(), e)
	reveal(e)
	if NOT_SEEN.has(id):
		told.emit(NOT_SEEN[id])

func _insert_at() -> int:
	var e = _element_of(get_selected()) if get_selected() != null and not _nested(get_selected()) else {}
	for i in _model["elements"].size():
		if is_same(_model["elements"][i], e):
			return i + 1
	return _model["elements"].size()

func _paste() -> void:
	var els = Doc.elements_of(DisplayServer.clipboard_get())
	if not els.is_empty():
		doc.paste(_insert_at(), els)
		reveal(els[0])

# Menü einer Zeile: Wert oder Teil
func _show_menu(it) -> void:
	if not is_instance_valid(it) or it == null:
		return
	var out = []
	if it.has_meta(&"line"):
		var line: Dictionary = it.get_meta(&"line")
		var field: Dictionary = it.get_meta(&"field")
		var free = _can_edit(it) and Fields.locked(line["k"]) == ""
		if free:
			out.append(["Ändern ...", func(): _edit_value(it)])
			if doc.has_oem() and line.has("o") and line["o"] != line["v"]:
				out.append(["Original-Wert: %s" % Fields.show(field["type"], line["o"])["text"], func(): doc.set_values("Original-Wert", [[line, line["o"]]])])
			if field["type"] in ["tex", "sound", "text"] and line["v"] != "" and not line["k"] in ["Name", "ShaderFile"]:
				out.append(["Leeren", func(): doc.set_values(field["name"] + " leeren", [[line, ""]])])
		out.append(["Rohwert kopieren", func(): DisplayServer.clipboard_set(line["v"])])
		_choose(it, out)
		return
	var part: Dictionary = it.get_meta(&"part", {})
	if part.is_empty():
		return
	if not _can_edit(it):
		if locked:
			told.emit("Vergleich mit dem Original läuft: erst ausschalten")
		return
	if part["kind"] == "element":
		var e: Dictionary = part["e"]
		out.append(["Keypoint hinzufügen", func(): _add_keypoint(e, Doc.block(e, "keypoints").size() - 1)])
		if not Templates.ctrls_for(int(e["id"]), false).is_empty() and int(e["id"]) != 130:
			out.append(["PixelShader wählen ...", func(): _choose(it, _shader_items(e), _btn())])
		out.append(["", null])
	elif part["kind"] == "const":
		out.append(["Ziel hinzufügen", func(): _add_target(part["d"])])
		out.append(["", null])
	elif part["kind"] == "keypoint":
		out.append(["Keypoint danach einfügen", func(): _add_keypoint(part["e"], part["i"])])
	out.append(["Verdoppeln   (Strg + D)", func(): _copy(part)])
	out.append(["Nach oben   (Alt + Pfeil auf)", func(): _move(part, -1)])
	out.append(["Nach unten   (Alt + Pfeil ab)", func(): _move(part, 1)])
	if part["kind"] == "element":
		out.append(["Als Text kopieren (auch für andere GFX)", func(): DisplayServer.clipboard_set(doc.element_text(part["i"]))])
		if not Doc.elements_of(DisplayServer.clipboard_get()).is_empty():
			out.append(["Aus der Zwischenablage danach einfügen", _paste])
	out.append(["", null])
	out.append(["Löschen   (Entf)", func(): _delete(part)])
	_choose(it, out, _btn())

func _add_target(c: Dictionary) -> void:
	var t = Templates.ps_target(500, Doc.value(c, "PSConstValue") if c["targets"].is_empty() else Doc.value(c["targets"][-1], "PSConstValue"))
	doc.splice("Ziel hinzufügen", c["targets"], c["targets"].size(), 0, [t], c["lines"], "PSTargetCount")
	reveal(t)

func _copy(part: Dictionary) -> void:
	if part["kind"] == "element":
		doc.copy_element(part["i"])
		reveal(_model["elements"][part["i"] + 1], false)
	else:
		doc.copy_part("Verdoppeln", part["owner"], part["list"], part["key"], part["i"])
		reveal(part["list"][part["i"] + 1], false)

func _move(part: Dictionary, dir: int) -> void:
	doc.move(_model["elements"] if part["kind"] == "element" else part["list"], part["i"], dir)

func _delete(part: Dictionary) -> void:
	if part["kind"] != "element":
		doc.splice("Löschen", part["list"], part["i"], 1, [], part["owner"]["lines"], part["key"])
		return
	var name = str(part["e"]["name"]).strip_edges()
	var users = doc.users_of(name) if Array(doc.element_names()).count(name) == 1 else PackedStringArray()
	if users.is_empty():
		doc.remove_element(part["i"])
		return
	ask("Element %d (%s) löschen?\n\nDarauf beziehen sich: Element %s.\nSie laufen danach ohne diese Bindung bzw. Vorlage." % [part["i"] + 1, name, ", ".join(users)],
		"Löschen", func(): doc.remove_element(part["i"]))

func ask(text: String, ok: String, yes: Callable) -> void:
	if _confirm == null:
		_confirm = ConfirmationDialog.new()
		_confirm.title = "GFX-Player"
		_confirm.cancel_button_text = "Abbrechen"
		_confirm.confirmed.connect(func(): _on_yes.call())
		add_child(_confirm, false, Node.INTERNAL_MODE_FRONT)
	_confirm.dialog_text = text
	_confirm.ok_button_text = ok
	_on_yes = yes
	_confirm.reset_size()
	_confirm.popup_centered()

# Zu der Zeile eines Unterschieds
func _go_to_change(c: Dictionary) -> void:
	var ids = ["kopf", "kopf/mehr"]
	if not c["path"].is_empty():
		ids = _way_to(c["path"][-1][2])
	elif c["element"] >= 0:
		ids = _way_to(_model["elements"][c["element"]])
		if c.has("line"):
			var g: String = Fields.field(c["line"]["k"], int(_model["elements"][c["element"]]["id"]))["group"]
			ids.append("%s/%s" % [ids[-1], "ps" if g == "PixelShader" else g])
	for id in ids:
		_open[id] = true
	_build()
	if not c.has("line"):
		_find_row(ids[-1])
		return
	var it = get_root()
	while it != null:
		if it.has_meta(&"line") and is_same(it.get_meta(&"line"), c["line"]):
			_show_row(it)
			return
		it = it.get_next_in_tree()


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
