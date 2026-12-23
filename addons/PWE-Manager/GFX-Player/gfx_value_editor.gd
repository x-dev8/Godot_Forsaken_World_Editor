@tool
extends PopupPanel

# ====================================================
# Eingabefeld für einen Wert der .gfx (GFX-Player, K3): geht neben der angeklickten Zeile auf. Zahlen lassen sich ziehen oder
# tippen, Farben im Farbfeld wählen; die Vorschau folgt sofort (live), beim Schließen wird daraus ein Schritt im Verlauf (done).
# Unten steht immer der Rohwert der Datei: auch er ist änderbar. Esc nimmt die Änderung zurück.
#   edit(Rechteck auf dem Bildschirm, Feld (gfx_fields.gd), Schlüssel, Rohwert[, Vorschläge])
# Winkel in Grad (die Datei hat Bogenmaß), eine Richtung (Quaternion) als drei Winkel. Zahlen behalten die Schreibweise der Datei:
# wo eine ganze Zahl steht, bleibt es eine.
# ====================================================

signal live(raw: String)
signal done(raw: String, old: String)

const Fields = preload("gfx_fields.gd")
const AXES = {"vec3": ["x", "y", "z"], "vec4": ["r", "g", "b", "a"], "quat": ["x", "y", "z"], "scale3": ["je s", "von", "bis"], "argb": ["R", "G", "B", "A"]}
const ENDLESS = {"s": "bis zum Ende", "kp_ms": "bleibt", "count": "endlos"} # -1 bei diesen Arten
const SUFFIX = {"m": "m", "m/s": "m/s", "m/s²": "m/s²", "s": "s", "ms": "ms", "kp_ms": "ms", "rad": "°", "rad/s": "°/s", "%": "%", "x": "x", "f/s": "je s"}
const NOT_NEGATIVE = ["TexRow", "TexCol", "TexInterval", "TTL", "EmissionRate", "SegLife", "Sects", "Segs", "LightNum", "vertslife", "Range", "MinDist", "MaxDist",
	"StartTime", "RepeatDelay", "PSInterval", "OctaveNum", "BufLen", "Priority", "Volume", "VolMin", "VolMax"]
const AT_LEAST_ONE = ["TexRow", "TexCol", "Segs", "LightNum", "BufLen"]
const AT_MOST = {"TexRow": 64, "TexCol": 64, "Segs": 200, "LightNum": 50, "Sects": 256, "OctaveNum": 8, "BufLen": 4096, "EmissionRate": 5000,
	"Quota": 750, "TTL": 600, "AlphaSeg": 200, "BetaSeg": 200, "AvgGenSeg": 200, "Volume": 100, "VolMin": 100, "VolMax": 100} # mehr rechnet die Laufzeit nicht oder hielte sie auf

var _type = ""
var _key = ""
var _old = ""
var _raw = ""
var _busy = false # Felder werden gerade gesetzt
var _box: VBoxContainer
var _name: Label
var _hint: Label
var _spins: Array = []
var _spin_row: BoxContainer
var _end: CheckBox
var _color: ColorPicker
var _list: ItemList
var _line: LineEdit
var _raw_label: Label


func _init() -> void:
	_box = VBoxContainer.new()
	add_child(_box)
	_name = Label.new()
	_box.add_child(_name)
	_spin_row = HBoxContainer.new()
	_box.add_child(_spin_row)
	_end = CheckBox.new()
	_end.toggled.connect(_on_end)
	_box.add_child(_end)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(200, 130)
	_list.item_selected.connect(func(i): _take(str(_list.get_item_metadata(i))))
	_box.add_child(_list)
	var row = HBoxContainer.new()
	_box.add_child(row)
	_raw_label = Label.new()
	_raw_label.add_theme_font_size_override(&"font_size", 12)
	row.add_child(_raw_label)
	_line = LineEdit.new()
	_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line.custom_minimum_size.x = 170
	_line.text_changed.connect(_on_line)
	_line.text_submitted.connect(func(_t): hide())
	row.add_child(_line)
	_hint = Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.custom_minimum_size.x = 230
	_hint.add_theme_font_size_override(&"font_size", 12)
	_box.add_child(_hint)
	popup_hide.connect(_on_hide)
	window_input.connect(_on_input)

func is_editing() -> bool:
	return _key != "" or _type != ""

func edit(at: Rect2i, field: Dictionary, key: String, raw: String, choices: Array = []) -> void:
	_type = field["type"]
	_key = key
	_old = raw
	_raw = raw
	_name.text = "%s   %s" % [field["name"], key]
	_hint.text = str(field["hint"])
	_hint.visible = _hint.text != ""
	_build_spins()
	_end.visible = ENDLESS.has(_type)
	_end.text = ENDLESS.get(_type, "")
	if _type in ["color", "hex"]:
		if _color == null: # erst bei der ersten Farbe: das Farbfeld ist groß
			_color = ColorPicker.new()
			_color.edit_alpha = true
			_color.presets_visible = false
			_color.can_add_swatches = false
			_color.color_changed.connect(func(c): _take(Fields.color_raw(c, _type)))
			_box.add_child(_color)
			_box.move_child(_color, 1)
		_color.visible = true
	elif _color != null:
		_color.visible = false
	_list.clear()
	for c in choices:
		_list.add_item(c[0])
		_list.set_item_metadata(_list.item_count - 1, c[1])
		if c[1] == raw:
			_list.select(_list.item_count - 1)
	_list.visible = not choices.is_empty()
	_raw_label.text = "Text" if _type == "text" else "Rohwert"
	_line.text = raw
	_line.modulate = Color.WHITE
	_show_raw()
	reset_size()
	popup(Rect2i(at.position + Vector2i(0, at.size.y), Vector2i.ZERO))
	if _spins.is_empty() and not _type in ["color", "hex"]:
		_line.grab_focus()
		_line.select_all()

func _build_spins() -> void:
	for s in _spins:
		_spin_row.remove_child(s)
		s.queue_free()
	_spins.clear()
	var n = 0
	if AXES.has(_type):
		n = AXES[_type].size()
	elif _type in ["f", "int", "s", "ms", "kp_ms", "count", "rad", "rad/s", "m", "m/s", "m/s²", "x", "%", "f/s"]:
		n = 1
	var parts = _raw.split(",")
	for i in n:
		var s = EditorSpinSlider.new()
		s.hide_slider = true
		s.flat = false
		s.custom_minimum_size.x = 84 if n > 1 else 200
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.allow_greater = true
		s.allow_lesser = true
		s.min_value = -1000.0
		s.max_value = 1000.0
		var whole = (parts[i] if i < parts.size() else "").strip_edges().is_valid_int() and _type != "quat"
		var angle = _type in ["rad", "rad/s", "quat"]
		s.step = 1.0 if whole and not angle else (0.1 if angle else _fine(parts[i].to_float() if i < parts.size() else 0.0))
		if n == 1 and _key in NOT_NEGATIVE:
			s.allow_lesser = false
			s.min_value = 1.0 if _key in AT_LEAST_ONE else 0.0
		if n == 1 and AT_MOST.has(_key):
			s.allow_greater = false
			s.max_value = AT_MOST[_key]
		if AXES.has(_type):
			s.label = AXES[_type][i]
		s.suffix = SUFFIX.get(_type, "°" if _type == "quat" else "")
		s.value_changed.connect(func(_v): _on_spin(i))
		_spin_row.add_child(s)
		_spins.append(s)
	_spin_row.visible = n > 0

# Schrittweite: fein genug, dass der Wert der Datei unverändert dasteht
static func _fine(v: float) -> float:
	for st in [0.01, 0.001, 0.0001]:
		if absf(v - snappedf(v, st)) < 0.0000005:
			return st
	return 0.00001

# Felder nach dem Rohwert stellen
func _show_raw() -> void:
	_busy = true
	var parts = _raw.split(",")
	if _type == "quat" and parts.size() >= 4:
		var e = _quat(parts).get_euler()
		for i in 3:
			_spins[i].value = rad_to_deg(e[i])
	else:
		for i in _spins.size():
			var v = parts[i].to_float() if i < parts.size() else 0.0
			_spins[i].value = rad_to_deg(v) if _type in ["rad", "rad/s"] else v
	if _end.visible:
		_end.button_pressed = _raw.to_float() < 0.0
		_spins[0].read_only = _end.button_pressed
	if _color != null and _color.visible:
		_color.color = Fields.show(_type, _raw)["color"]
	_busy = false

static func _quat(parts: PackedStringArray) -> Quaternion:
	var q = Quaternion(parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), parts[3].to_float())
	return q.normalized() if q.length() > 0.0001 else Quaternion.IDENTITY

func _on_spin(i: int) -> void:
	if _busy:
		return
	if _type == "quat":
		var q = Quaternion.from_euler(Vector3(deg_to_rad(_spins[0].value), deg_to_rad(_spins[1].value), deg_to_rad(_spins[2].value)))
		_take("%.6f, %.6f, %.6f, %.6f" % [q.x, q.y, q.z, q.w])
		return
	var parts = Array(_raw.split(","))
	while parts.size() < _spins.size():
		parts.append("0.000000")
	var v: float = _spins[i].value
	parts[i] = Fields.to_raw(deg_to_rad(v) if _type in ["rad", "rad/s"] else v, parts[i])
	_take(", ".join(parts.map(func(p): return p.strip_edges())))

func _on_end(on: bool) -> void:
	if _busy:
		return
	_take(Fields.to_raw(-1.0 if on else (1000.0 if _type == "kp_ms" else 1.0), _raw))
	_show_raw()

func _on_line(t: String) -> void:
	var ok = _valid(t.strip_edges())
	_line.modulate = Color.WHITE if ok else Color(1.0, 0.5, 0.45)
	if not ok:
		return # der letzte gültige Wert bleibt
	_raw = t.strip_edges()
	_show_raw()
	live.emit(_raw)

# Passt ein getippter Rohwert zur Art? (Anzahl der Zahlen wie bisher, Grenzen wie bei den Zahlenfeldern)
func _valid(t: String) -> bool:
	match _type:
		"text", "tex", "gfx", "model", "sound", "ecm": return not "\n" in t
		"color": return t.is_valid_int()
		"hex": return t.is_valid_hex_number()
	var parts = t.split(",")
	if parts.size() != _old.split(",").size():
		return false
	for p in parts:
		if not p.strip_edges().is_valid_float() or is_inf(p.to_float()):
			return false
	if _type == "quat" and Vector4(parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), parts[3].to_float() if parts.size() > 3 else 0.0).length() < 0.0001:
		return false # keine Drehung
	if parts.size() == 1:
		var v = t.to_float()
		if v < 0.0 and _key in NOT_NEGATIVE or v < 1.0 and _key in AT_LEAST_ONE or AT_MOST.has(_key) and v > AT_MOST[_key]:
			return false
	return true

# Neuer Rohwert aus einem der Felder
func _take(raw: String) -> void:
	_raw = raw
	if _line.text != raw:
		_line.text = raw
	live.emit(raw)

func _input(event: InputEvent) -> void:
	_on_input(event)

# Esc: auch aus dem Textfeld, bevor das Fenster selbst darauf zugeht
func _on_input(event: InputEvent) -> void:
	if is_editing() and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_raw = _old
		live.emit(_old)
		hide()

func _on_hide() -> void:
	var raw = _raw
	var old = _old
	_type = ""
	_key = ""
	done.emit(raw, old)
