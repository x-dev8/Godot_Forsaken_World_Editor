extends Control

# ====================================================
# Spiel-Oberfläche zur Laufzeit (wie AUIManager): baut Dialoge aus den Spieldaten mit dem Plugin
# (angelica_ui.gd lesen, angelica_ui_builder.gd bauen, ohne etwas zu speichern), ordnet sie wie
# die Dialog-Liste (.dcf) an und zeigt Meldungsfenster.
#   setup(Datenordner, Sprache) -> "" oder Fehler     load_layout("loginui")  (.dcf + .stf)
#   dialog("Login.xml") -> aui_dialog.gd (einmal gebaut, danach wiederverwendet; auch eigene
#                          Dialoge als Pfad res://...xml)
#   show_dialog / hide_dialog, set_background(Bild der Spieldaten, auf den Bildschirm gestreckt)
#   set_scene(Textur): Ebene zwischen Hintergrund und Dialogen (z.B. 3D-Vorschau einer Figur)
#   texture(Bild der Spieldaten) -> Texture2D
#   await message_box(Text, MB_OK / MB_OKCANCEL / MB_YESNO) -> "IDOK" / "IDCANCEL" / "IDYES" / "IDNO"
#   text(Nummer) aus der Texttabelle der Dialog-Liste
# Position (AUIDialog::TranslatePosForAlign): x / y = -1 mittig, < -1 rechts / unten bündig
# (x + Breite - Dialogbreite + 2), sonst links / oben; ein Dialog mit below (aui_dialog.gd) mittig unter jenem (BELOW_GAP
# Abstand, notfalls am unteren Rand); mit fill_screen über die ganze Oberfläche gestreckt (aui_dialog.gd fit, auch bei
# neuer Fenstergröße), mit fill_width nur über die ganze Breite (fit_width). Verschieben mit der Maus: aui_dialog.gd. Das Spiel
# ist für 1024 x 768 gebaut: die ganze Oberfläche wird mit min(Breite / 1024, Höhe / 768) gestreckt (AUIManager::CalcWindowScale,
# auch größer; GUI-Fahrplan G5), dazu size_factor (Einstellung ui_scale).
# Meldungsfenster wie AUIManager::MessageBox: Rahmen MsgBoxFrame.tga, Knöpfe Button\Button.tga,
# Texte der Knöpfe aus MsgBox.stf, Größe aus Text und Rahmen; modal (darunter ist alles gesperrt,
# auch der Tastatur-Fokus: ein DEFAULT_-Feld, das sich beim Zeigen seines Dialogs verzögert den Fokus
# holt, schluckte sonst Enter für das Meldungsfenster - es bekommt ihn erst nach dem Schließen).
# Esc / Enter gehen an das oberste Meldungsfenster bzw. den obersten Dialog (aui_dialog.gd).
# Muster (Performance-Fahrplan 4 S7): jeder gebaute Dialog bleibt gepackt liegen (_packs), auch über den Weltwechsel. Die 48 Dialoge
# des HUD zu lesen und zu bauen kostete jedes Mal ~370 ms, aus dem Muster ~35 ms; prepare() baut eines auf Vorrat (hud.gd
# warm_dialogs in der Figurenauswahl). Bilder und Schriften teilen sich alle Manager.
# ====================================================

const Dialog = preload("aui_dialog.gd")
const UI = "res://addons/PWE-Manager/UI-XML/angelica_ui.gd"
const UI_BUILDER = "res://addons/PWE-Manager/UI-XML/angelica_ui_builder.gd"
const FILES = "res://addons/PWE-Manager/Data/angelica_files.gd"
const DESIGN = Vector2(1024, 768)
const MSGBOX_FRAME = "MsgBoxFrame.tga"
const MSGBOX_BUTTON = "Button\\Button.tga"
const MSGBOX_BUTTON_DOWN = "Button\\ButtonDown.tga"
const MSGBOX_BUTTON_HOVER = "Button\\ButtonHover.tga"
const MSGBOX_COLOR = Color.WHITE
const MSGBOX_LINE_SPACE = 3
const ID_TEXT = {"IDOK": 1, "IDCANCEL": 2, "IDYES": 6, "IDNO": 7} # Windows-Werte, Nummern in MsgBox.stf
const BELOW_GAP = 8 # Abstand eines Dialogs mit below (z.B. "Konto anlegen") unter seinem Bezugsdialog
const SIZE_MIN = 0.5 # Grenzen von size_factor
const SIZE_MAX = 1.5

enum {MB_OK, MB_OKCANCEL, MB_YESNO}

static var _packs = {} # Sprache|Dialog-Datei (klein) -> PackedScene des gebauten Inhalts
static var _props = {} # Klasse -> Eigenschaften mit einem Objekt (_object_props)
static var _textures = {} # Bilder und Schriften aller Manager (angelica_ui_builder.gd)
static var _fonts = {}

var ui # angelica_ui.gd
var builder # angelica_ui_builder.gd
var language = ""
var strings = {} # Texttabelle der geladenen Dialog-Liste
var warnings: Array = []
var keys_enabled = true # Enter / Esc an den obersten Dialog (das HUD schaltet das ab und verteilt selbst)
var _layout = {} # Dialog-Datei (klein) -> Vector2i aus der .dcf
var _by_file = {} # Dialog-Datei (klein) -> Dialog
var _msg_strings = {}
var _background: TextureRect
var _scene: TextureRect
var _back: Control # Hintergrund-Dialoge
var _front: Control # übrige Dialoge
var _top: Control # Meldungsfenster
var _blocker: ColorRect
var _focus_after_box: Control # wollte den Fokus, während ein Meldungsfenster offen war
var _scale = 1.0
var size_factor = 1.0 # Größe der Oberfläche (Einstellung ui_scale, GUI-Fahrplan G5): mal dem Maßstab aus der Fenstergröße


# Gibt es Dialoge der Sprache unter dem Datenordner (entpackt oder in den .pck)?
# (über das VFS: im exportierten Spiel ohne Original-Daten antwortet das Pfadverzeichnis, Performance-Fahrplan P2f6)
static func data_available(data_root: String, lang: String) -> bool:
	if not ResourceLoader.exists(FILES):
		return false
	var files = load(FILES).new(data_root)
	if not files.dir_exists(data_root):
		return false
	for base in [lang, "resources/" + lang]:
		if files.resolve(base + "/interfaces") != "":
			return true
	return false

func _init() -> void:
	name = "AUI"
	mouse_filter = MOUSE_FILTER_IGNORE
	_background = TextureRect.new()
	_background.name = "Hintergrund"
	_background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_background.stretch_mode = TextureRect.STRETCH_SCALE
	_background.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_background)
	_scene = TextureRect.new()
	_scene.name = "Szene"
	_scene.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scene.stretch_mode = TextureRect.STRETCH_SCALE
	_scene.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_scene)
	_back = _layer("Hintergrund-Dialoge")
	_front = _layer("Dialoge")
	_top = _layer("Meldungen")
	_blocker = ColorRect.new()
	_blocker.name = "Sperre"
	_blocker.color = Color(0, 0, 0, 0)
	_blocker.mouse_filter = MOUSE_FILTER_STOP
	_blocker.visible = false
	_top.add_child(_blocker)

func setup(data_root: String, lang: String) -> String:
	if not ResourceLoader.exists(UI_BUILDER):
		return "Plugin PWE-Manager fehlt"
	if not data_available(data_root, lang):
		return "Keine Oberfläche unter %s für Sprache %s" % [data_root, lang]
	language = lang
	ui = load(UI).new(data_root, lang)
	builder = load(UI_BUILDER).new(ui)
	builder.save_files = false
	builder._textures = _textures
	builder._fonts = _fonts
	_msg_strings = ui.read_string_table("MsgBox.stf")
	return ""

func _ready() -> void:
	get_viewport().size_changed.connect(_relayout)
	get_viewport().gui_focus_changed.connect(_on_focus_changed)
	_relayout()

func _layer(layer_name: String) -> Control:
	var c = Control.new()
	c.name = layer_name
	c.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(c)
	return c


# ====================================================
# DIALOGE
# ====================================================
# Dialog-Liste (.dcf) und Texttabelle (.stf) laden -> Anzahl der Einträge (0 = Liste fehlt)
func load_layout(layout_name: String) -> int:
	_layout = {}
	for e in ui.read_layout(layout_name):
		_layout[e["file"].to_lower()] = Vector2i(e["x"], e["y"])
	strings = ui.read_string_table(layout_name)
	# Die Tabellen der Skins (1gameui.stf / 2gameui.stf) sind nicht übersetzt (Skin 2 Chinesisch, Skin 1 Englisch), die
	# Sprache steht in der Tabelle ohne Skin-Ziffer (gameui.stf, z.B. 236 "Wollt Ihr den ausgewählten Quest wirklich
	# aufgeben?") - sie gilt, wo sie einen Eintrag hat
	var base = layout_name.lstrip("0123456789")
	if base != layout_name and base != "":
		strings.merge(ui.read_string_table(base), true)
	return _layout.size()

# Maßstab der Oberfläche (AUIManager::GetWindowScale): min(Breite / 1024, Höhe / 768) * size_factor
func ui_scale() -> float:
	return _scale

func set_size_factor(f: float) -> void:
	f = clampf(f, SIZE_MIN, SIZE_MAX)
	if not is_equal_approx(f, size_factor):
		size_factor = f
		if is_inside_tree():
			_relayout()

func text(id: int) -> String:
	return str(strings.get(id, ""))

func dialog(file_name: String) -> Dialog:
	var key = file_name.get_file().to_lower()
	if _by_file.has(key):
		return _by_file[key]
	var content = _content(file_name)
	if content == null:
		_warn("Dialog %s nicht gefunden" % file_name)
		return null
	var dlg = _wrap(content)
	dlg.layout_pos = _layout.get(key, Vector2i(-1, -1))
	_by_file[key] = dlg
	_place(dlg)
	return dlg

# Inhalt eines Dialogs: aus dem Muster, beim ersten Mal gebaut und als Muster gepackt (null = Datei fehlt)
func _content(file_name: String) -> Control:
	var key = _pack_key(file_name)
	if _packs.has(key):
		return _packs[key].instantiate()
	var d = ui.read_dialog(file_name)
	if d.is_empty():
		return null
	var c: Control = builder.build_dialog(d)
	_packs[key] = _pack(c)
	return c

func _pack_key(file_name: String) -> String:
	return language + "|" + file_name.to_lower()

# Muster auf Vorrat bauen; false = gab es schon
func prepare(file_name: String) -> bool:
	if _packs.has(_pack_key(file_name)):
		return false
	var c = _content(file_name)
	if c != null:
		c.free()
	return c != null

static func _pack(c: Control) -> PackedScene:
	var nodes = [c]
	_own_children(c, nodes)
	for n in nodes:
		if n != c:
			n.owner = c
		for prop in _object_props(n):
			var r = n.get(prop)
			# je Dialog eigene: das HUD ändert sie, Knopf-Gruppen dürfen nicht über zwei Dialoge gehen
			if r is StyleBox or r is ButtonGroup or r is AtlasTexture or r is Material or r is LabelSettings:
				r.resource_local_to_scene = true
	var p = PackedScene.new()
	p.pack(c)
	for n in nodes:
		n.owner = null
	return p

# Eigenschaften, die ein Objekt halten - je Klasse einmal gesucht (alle Listen abzufragen kostete ~0,5 s für das HUD)
static func _object_props(n: Node) -> PackedStringArray:
	var key = n.get_class()
	if not _props.has(key):
		var names = PackedStringArray()
		for p in n.get_property_list():
			if p["type"] == TYPE_OBJECT and p["name"] != "script":
				names.append(p["name"])
		_props[key] = names
	return _props[key]

# ohne die internen Kinder (Rollbalken, Auswahllisten) und den Timer eines Tree: die macht Godot beim Erzeugen selbst, gepackt
# gäbe es sie doppelt
static func _own_children(n: Node, out: Array) -> void:
	if n is Tree:
		return
	for c in n.get_children():
		out.append(c)
		_own_children(c, out)

func show_dialog(dlg: Dialog) -> void:
	if dlg == null:
		return
	dlg.get_parent().move_child(dlg, -1)
	_place(dlg)
	dlg.open()

func hide_dialog(dlg: Dialog) -> void:
	if dlg != null:
		dlg.close()

func set_background(file_name: String) -> void:
	var path = ui.surface(file_name)
	var img = builder._images.image_file(path) if path != "" else null
	if img == null:
		_warn("Hintergrund %s nicht lesbar" % file_name)
		_background.texture = null
		return
	if img.is_compressed():
		img.decompress()
	_background.texture = ImageTexture.create_from_image(img)

func clear_background() -> void:
	_background.texture = null

func set_scene(tex: Texture2D) -> void:
	_scene.texture = tex

func texture(file_name: String) -> Texture2D:
	return builder._texture(_resource(file_name))

func screen_size() -> Vector2:
	return size

func _wrap(content: Control) -> Dialog:
	for w in builder.warnings:
		_warn(w)
	builder.warnings.clear()
	var dlg = Dialog.new()
	dlg.builder = builder
	dlg.setup(content)
	(_back if dlg.background else _front).add_child(dlg)
	return dlg

func _place(dlg: Dialog) -> void:
	if dlg.fill_screen:
		dlg.fit(size)
		dlg.position = Vector2.ZERO
		return
	if dlg.fill_width:
		dlg.fit_width(size.x)
	var s = dlg.size
	if dlg.below != null and is_instance_valid(dlg.below) and dlg.below != dlg and dlg.get_parent() is Control:
		var owner_dlg = dlg.below
		while owner_dlg != null and not owner_dlg is Dialog:
			owner_dlg = owner_dlg.get_parent()
		if owner_dlg != null and owner_dlg != dlg:
			_place(owner_dlg)
		var r = _rect_in(dlg.get_parent(), dlg.below)
		dlg.position = Vector2(clampf(roundf(r.position.x + (r.size.x - s.x) / 2.0), 0.0, maxf(0.0, size.x - s.x)),
			clampf(roundf(r.end.y + BELOW_GAP), 0.0, maxf(0.0, size.y - s.y)))
		return
	var x = dlg.layout_pos.x
	var y = dlg.layout_pos.y
	if x == -1:
		x = int((size.x - s.x) / 2)
	elif x < -1:
		x += int(size.x - s.x) + 2
	if y == -1:
		y = int((size.y - s.y) / 2)
	elif y < -1:
		y += int(size.y - s.y) + 2
	dlg.position = Vector2(x, y)

# Rechteck des Steuerelements c in Koordinaten der Ebene layer (auch ein Steuerelement in einem anderen Dialog)
static func _rect_in(layer: Control, c: Control) -> Rect2:
	var t = c.get_global_transform_with_canvas()
	var a = layer.make_canvas_position_local(t * Vector2.ZERO)
	return Rect2(a, layer.make_canvas_position_local(t * c.size) - a)

func _relayout() -> void:
	var vp = get_viewport_rect().size
	# wie CalcWindowScale; v260 begrenzt im Spiel auf 1 (SetMaxWindowScale) - hier wächst die Oberfläche mit dem Fenster mit
	# (Wunsch des Spielers), die Einstellung ui_scale macht sie kleiner oder größer
	_scale = minf(vp.x / DESIGN.x, vp.y / DESIGN.y) * size_factor
	scale = Vector2(_scale, _scale)
	position = Vector2.ZERO
	size = vp / _scale
	for layer in [_back, _front, _top]:
		layer.size = size
	_background.size = size
	_scene.size = size
	_blocker.size = size
	for dlg in _by_file.values():
		_place(dlg)
	for c in _top.get_children():
		if c is Dialog:
			_place(c)

func _warn(msg: String) -> void:
	if not msg in warnings:
		warnings.append(msg)
		push_warning("AUI: " + msg)


# ====================================================
# MELDUNGSFENSTER
# ====================================================
func message_box(msg: String, type: int = MB_OK) -> String:
	var dlg = _wrap(builder.build_dialog(_message_box_dialog(msg, type)))
	dlg.message_box = true
	dlg.reparent(_top)
	_place(dlg)
	dlg.open()
	_update_blocker()
	var cmd = await dlg.command
	dlg.queue_free()
	_top.remove_child(dlg)
	_update_blocker()
	if not has_message_box() and is_instance_valid(_focus_after_box) and _focus_after_box.is_visible_in_tree():
		_focus_after_box.grab_focus()
	_focus_after_box = null
	return cmd

func has_message_box() -> bool:
	return _top.get_child_count() > 1

func _on_focus_changed(c: Control) -> void:
	if has_message_box() and c != null and not _top.is_ancestor_of(c):
		_focus_after_box = c
		c.release_focus.call_deferred()

# Dialog wie AUIManager::MessageBox (Rahmen, Beschriftung, 1 - 2 Knöpfe) als Beschreibung für den Builder
func _message_box_dialog(msg: String, type: int) -> Dictionary:
	msg = msg.replace("\r\n", "\n").replace("\r", "\n")
	var defaults = ui.ui_defaults(strings) if not strings.is_empty() else {"font": "", "size": 10}
	var t = {"string": msg, "font": defaults["font"], "size": int(strings.get(5, defaults["size"])),
		"color": MSGBOX_COLOR, "shadow": Color(0, 0, 0, 1)}
	var font_px = maxi(1, roundi(t["size"] * 96.0 / 72.0))
	var ts: Vector2 = builder._text_size(msg, t, MSGBOX_LINE_SPACE)
	var text_h = roundi(builder._font(t).get_height(font_px)) if builder._font(t) != null else font_px
	var lines = msg.count("\n") + 1
	var frame = _resource(MSGBOX_FRAME)
	var limit = Vector2i.ZERO
	var frame_tex = builder._texture(frame)
	if frame_tex != null:
		var m = builder._frame_margins(frame_tex.get_size(), 0)
		limit = Vector2i(m.x * 2, m.y * 2)
	var buttons = {MB_OK: ["IDOK"], MB_OKCANCEL: ["IDOK", "IDCANCEL"], MB_YESNO: ["IDYES", "IDNO"]}[type]
	var res = {"FrameUpImage": _resource(MSGBOX_BUTTON), "FrameDownImage": _resource(MSGBOX_BUTTON_DOWN)}
	if ui.surface(MSGBOX_BUTTON_HOVER) != "":
		res["FrameOnHoverImage"] = _resource(MSGBOX_BUTTON_HOVER)
	var button_size = Vector2i.ZERO
	var up_tex = builder._texture(res["FrameUpImage"])
	if up_tex != null:
		var bm = builder._frame_margins(up_tex.get_size(), 0)
		button_size = Vector2i(bm.x * 2, bm.y * 2)
	button_size += Vector2i(text_h * 4, text_h)
	var h = limit.y + text_h * (lines + 2) + button_size.y + text_h * 2
	var w = limit.x + maxi(int(ts.x) + text_h * 2, (buttons.size() + 1) * button_size.x)
	var controls = [_control("LABEL", "Txt_Message", Rect2i((w - int(ts.x)) / 2, limit.y / 2 + text_h, int(ts.x) + 2, int(ts.y) + 2), t, {},
		{"line_space": MSGBOX_LINE_SPACE})]
	var by = h - limit.y / 2 - text_h - button_size.y
	for i in buttons.size():
		var bx = (w - button_size.x) / 2
		if buttons.size() == 2:
			bx = w / 2 - button_size.x - text_h / 2 if i == 0 else w / 2 + text_h / 2
		var bt = t.duplicate()
		bt["string"] = str(_msg_strings.get(ID_TEXT[buttons[i]], buttons[i]))
		controls.append(_control("STILLIMAGEBUTTON", "Btn_" + buttons[i], Rect2i(bx, by, button_size.x, button_size.y), bt, res,
			{"command": buttons[i]}))
	return {"file": "", "name": "MsgBox", "rect": Rect2i(0, 0, w, h), "props": {"CanEscClose": true}, "frame": frame,
		"sound": "", "sound_close": "", "controls": controls, "item": null}

func _resource(file_name: String) -> Dictionary:
	return {"file": file_name, "path": ui.surface(file_name), "gfx": false}

func _control(type: String, ctl_name: String, rect: Rect2i, t: Dictionary, res: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var c = {"type": type, "name": ctl_name, "rect": rect, "show": true, "enable": true, "template": "", "command": "",
		"sound": "", "text": t, "hint": "", "resources": res, "attrs": {}, "item": null}
	c.merge(extra, true)
	return c

func _update_blocker() -> void:
	var n = _top.get_child_count()
	_blocker.visible = n > 1
	if n > 1:
		_top.move_child(_blocker, n - 2) # direkt unter dem obersten Meldungsfenster


# ====================================================
# TASTEN
# ====================================================
func _unhandled_key_input(event: InputEvent) -> void:
	var k = event as InputEventKey
	if k == null or not k.pressed or k.echo or (not keys_enabled and not has_message_box()):
		return
	var target = _top_dialog()
	if target == null:
		return
	if k.keycode == KEY_ESCAPE and (target.can_esc_close or target.message_box):
		target.send("IDCANCEL")
		get_viewport().set_input_as_handled()
	elif k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		target.send("IDOK")
		get_viewport().set_input_as_handled()

# Oberstes Meldungsfenster, sonst der oberste sichtbare Dialog
func _top_dialog() -> Dialog:
	for layer in [_top, _front, _back]:
		for i in range(layer.get_child_count() - 1, -1, -1):
			var c = layer.get_child(i)
			if c is Dialog and c.visible:
				return c
	return null
