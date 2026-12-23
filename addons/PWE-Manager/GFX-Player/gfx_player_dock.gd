@tool
extends EditorDock

# ====================================================
# Leiste "GFX-Player" rechts im Editor (Docs/GFX-Player-Skizze.txt, K2: abspielen und ansehen; K3 macht die Werte änderbar).
# Eine .gfx öffnen (spielt sofort): Doppelklick in ECM-GFX-MAP, Suche oben, "Zuletzt", "Favoriten" oder der Knopf an einer Unter-GFX.
#   Vorschau   gfx_preview.gd: gespielt vom Effekt-Manager des Clients. Play / Pause / Stop, Schritt vor und zurück (Tasten
#              , und . im Bild, Leertaste = Play / Pause), Zeit-Regler, Schleife, Tempo, Hintergrund, Boden, Bewegung, Klang
#   Klappen    gfx_tree.gd: alle Werte der Datei mit deutschem Namen und Original-Schlüssel, Elemente ein- und ausblenden
#   Szene      "In Szene": die GFX als EIN Knoten (Platzhalter fw_gfx_slot.gd, spielt nativ) unter den gewählten Knoten. Mit
#              "Szene folgt" zeigen alle Platzhalter dieser GFX in der offenen Szene dieselbe Stelle und dieselben Elemente
#   als Fenster  der Inhalt in einem eigenen Fenster (breit: Spalte mit den Original-Namen); Schließen holt ihn zurück
#   Knoten-GFX   gfx_node_control.gd: Play / Stop für die alten Knoten-GFX der offenen Szene (Knopf "Importieren", bis K5)
# Zuletzt / Favoriten / Einstellungen: Projekt-Metadaten des Editors, nichts davon steht in den Dateien.
# ====================================================

const Preview = preload("gfx_preview.gd")
const Folds = preload("gfx_tree.gd")
const NodeControl = preload("gfx_node_control.gd")
const FwGfx = preload("../Runtime/fw_gfx.gd")
const SceneFx = preload("../Runtime/fw_gfx_editor.gd")
const Slot = preload("../Runtime/fw_gfx_slot.gd")
const Parser = preload("../GFX/gfx_parser.gd")
const META = "gfx_player"
const MAX_RECENT = 25
const MAX_HITS = 300
const WIDE = 430.0 # ab dieser Breite der Klappen (mal Editor-Maßstab) drei Spalten
const SIDE_BY_SIDE = 760.0 # ab dieser Breite Vorschau links, Klappen rechts
const STEPS = [["1 Bild", 1000.0 / 60.0], ["1 ms", 1.0], ["5 ms", 5.0], ["10 ms", 10.0], ["33 ms", 1000.0 / 30.0], ["100 ms", 100.0],
	["Keypoint", 0.0]]
const TEMPOS = [0.1, 0.25, 0.5, 1.0, 2.0, 4.0]
enum { LOOK_BACK = 0, LOOK_FLOOR = 10, LOOK_MOTION = 20, LOOK_CAMERA = 30 }
const LOOKS = [["Hintergrund", LOOK_BACK, ["Dunkel", "Mittel", "Hell"]], ["Boden", LOOK_FLOOR, ["Gitter", "Fläche", "keiner"]],
	["Bewegung (für Bänder und Spuren)", LOOK_MOTION, ["steht", "kreist", "fliegt hin und her"]]]
const HOLD_FIRST = 0.35 # s: Schritt-Taste gehalten, dann läuft es in Schritten
const HOLD_NEXT = 0.07

var undo: EditorUndoRedoManager = null # setzt das Plugin
var gfx_list = Callable() # -> PackedStringArray aller GFX (Leiste ECM-GFX-MAP)

var preview: Preview
var folds: Folds
var nodes: NodeControl
var path = ""
var _model = {}
var _marks = [] # Zeiten der Keypoints im Durchlauf (ms)
var _back = [] # Weg zurück von einer Unter-GFX
var _following = {} # Instanz-ID der Platzhalter, die gerade folgen
var _hold = 0 # gehaltener Schritt
var _hold_wait = 0.0
var _window: Window = null

var _content: VBoxContainer
var _search: LineEdit
var _hits: ItemList
var _recent_btn: MenuButton
var _fav_btn: MenuButton
var _back_btn: Button
var _title: Label
var _star: Button
var _scene_btn: Button
var _window_btn: Button
var _state: Label
var _split: SplitContainer
var _play_btn: Button
var _pause_btn: Button
var _slider: HSlider
var _time: Label
var _step: OptionButton
var _follow: Button
var _look: MenuButton
var _picked: Button # GFX des gewählten Platzhalters
var _sound_player: AudioStreamPlayer
var _image_popup: PopupPanel
var _image: TextureRect
var _image_text: Label
var _away: VBoxContainer # in der Leiste, solange der Inhalt im eigenen Fenster steht


func _init() -> void:
	title = "GFX-Player"
	layout_key = "GFX-Player"
	icon_name = &"Play"
	default_slot = DOCK_SLOT_RIGHT_UL

	_away = VBoxContainer.new()
	_away.visible = false
	add_child(_away)
	var hint = Label.new()
	hint.text = "Der GFX-Player ist in einem eigenen Fenster offen."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_away.add_child(hint)
	var home = Button.new()
	home.text = "Zurück in die Leiste"
	home.pressed.connect(toggle_window)
	_away.add_child(home)
	_content = VBoxContainer.new()
	_content.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED # sonst macht der Editor aus "Scale" "Skalierung"
	add_child(_content)
	var top = HBoxContainer.new()
	_content.add_child(top)
	_search = LineEdit.new()
	_search.placeholder_text = "Suche in allen GFX ..."
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.tooltip_text = "Teile von Name oder Ordner, mehrere mit Leerzeichen"
	_search.text_changed.connect(_on_search)
	_search.text_submitted.connect(func(_t): if _hits.item_count > 0: _on_hit(maxi(0, _hits.get_selected_items()[0] if _hits.is_anything_selected() else 0)))
	top.add_child(_search)
	_recent_btn = _menu(top, "Zuletzt geöffnet", "recent")
	_fav_btn = _menu(top, "Favoriten", "favorites")
	_hits = ItemList.new()
	_hits.visible = false
	_hits.custom_minimum_size.y = 170
	_hits.item_selected.connect(_on_hit)
	_content.add_child(_hits)

	var line = HBoxContainer.new()
	_content.add_child(line)
	_back_btn = _button(line, "Zurück zur GFX davor", func(): open_gfx(_back.pop_back(), false))
	_back_btn.visible = false
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.mouse_filter = Control.MOUSE_FILTER_PASS
	line.add_child(_title)
	_star = _button(line, "Favorit", _toggle_favorite)
	_star.toggle_mode = true
	_scene_btn = _button(line, "In die offene Szene einfügen: ein Knoten unter dem gewählten, spielt nativ", insert_in_scene)
	_window_btn = _button(line, "Als eigenes Fenster / zurück in die Leiste", toggle_window)
	_state = Label.new()
	_state.clip_text = true
	_state.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_state.mouse_filter = Control.MOUSE_FILTER_PASS
	_state.add_theme_font_size_override(&"font_size", 12)
	_content.add_child(_state)
	_picked = Button.new()
	_picked.visible = false
	_picked.clip_text = true
	_picked.pressed.connect(func(): open_gfx(str(_picked.get_meta(&"gfx", ""))))
	_content.add_child(_picked)

	_split = SplitContainer.new()
	_split.vertical = true
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(_split)
	var upper = VBoxContainer.new()
	upper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	upper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upper.size_flags_stretch_ratio = 0.9
	_split.add_child(upper)
	preview = Preview.new()
	preview.custom_minimum_size = Vector2(120, 150)
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.tooltip_text = ""
	preview.shown.connect(_on_shown)
	preview.playing_changed.connect(func(_on): _update_buttons())
	preview.gui_input.connect(_on_preview_input)
	upper.add_child(preview)
	_build_transport(upper)

	folds = Folds.new()
	folds.hidden_changed.connect(_on_hidden_changed)
	folds.gfx_wanted.connect(func(p): open_gfx(p))
	folds.image_wanted.connect(_show_image)
	folds.sound_wanted.connect(_play_sound)
	folds.textures = func(t): return preview.texture(t)
	folds.sources = func(p): return preview.file_of(p)
	_split.add_child(folds)
	nodes = NodeControl.new()
	_content.add_child(nodes)
	_sound_player = AudioStreamPlayer.new()
	add_child(_sound_player)
	_content.resized.connect(_on_resized)
	folds.resized.connect(_on_resized)
	_update_buttons()

func _build_transport(box: Control) -> void:
	var bar = HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(bar)
	_button(bar, "Zum Anfang", func(): preview.pause(); preview.seek(0.0)).set_meta(&"icon", "PlayStart")
	_step_button(bar, -1, "Schritt zurück (Taste , im Bild; halten = weiter)").set_meta(&"icon", "PlayBackwards")
	_play_btn = _button(bar, "Play (Leertaste im Bild)", func(): preview.play())
	_play_btn.set_meta(&"icon", "Play")
	_pause_btn = _button(bar, "Pause", func(): preview.pause())
	_pause_btn.set_meta(&"icon", "Pause")
	_button(bar, "Stop: zurück auf 0", func(): preview.stop()).set_meta(&"icon", "Stop")
	_step_button(bar, 1, "Schritt vor (Taste . im Bild; halten = weiter)").set_meta(&"icon", "ArrowRight")
	_button(bar, "Zum Ende", func(): preview.pause(); preview.seek(preview.length_ms() - 0.02)).set_meta(&"icon", "TransitionEnd")
	_slider = HSlider.new()
	_slider.step = 0.1
	_slider.tooltip_text = "Stelle im Durchlauf"
	_slider.value_changed.connect(func(v): preview.seek(v))
	box.add_child(_slider)
	_time = Label.new()
	_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time.clip_text = true
	_time.add_theme_font_size_override(&"font_size", 12)
	box.add_child(_time)
	var flow = HBoxContainer.new()
	flow.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(flow)
	_step = _options(flow, STEPS.map(func(s): return s[0]), 0, "Weite eines Schritts (1 Bild = 16,7 ms)")
	var tempo = _options(flow, TEMPOS.map(func(t): return ("%sx" % t).replace(".", ",")), 3, "Tempo")
	tempo.item_selected.connect(func(i): preview.tempo = TEMPOS[i])
	_switch(flow, "Loop", true, "Schleife: am Ende von vorn", func(on): preview.loop = on)
	_switch(flow, "AudioStreamPlayer", false, "Klänge der GFX abspielen", func(on): preview.set_sound(on))
	_follow = _switch(flow, "Instance", false,
		"Szene folgt: Platzhalter dieser GFX in der offenen Szene zeigen dieselbe Stelle und dieselben Elemente", _on_follow)
	_look = MenuButton.new()
	_look.tooltip_text = "Ansicht: Hintergrund, Boden, Bewegung, Kamera"
	_look.set_meta(&"icon", "GuiTabMenuHl")
	flow.add_child(_look)
	var p = _look.get_popup()
	p.hide_on_checkable_item_selection = false
	for group in LOOKS:
		p.add_separator(group[0])
		for i in group[2].size():
			p.add_radio_check_item(group[2][i], group[1] + i)
			p.set_item_checked(p.item_count - 1, i == 0)
	p.add_separator()
	p.add_item("Kamera zurückstellen", LOOK_CAMERA)
	p.id_pressed.connect(_on_look)

func _button(box: Control, tip: String, f: Callable) -> Button:
	var b = Button.new()
	b.tooltip_text = tip
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	if f.is_valid():
		b.pressed.connect(f)
	box.add_child(b)
	return b

func _step_button(box: Control, dir: int, tip: String) -> Button:
	var b = _button(box, tip, Callable())
	b.button_down.connect(func(): step(dir); _hold = dir; _hold_wait = HOLD_FIRST)
	b.button_up.connect(func(): _hold = 0)
	return b

func _options(box: Control, names: Array, chosen: int, tip: String) -> OptionButton:
	var o = OptionButton.new()
	for n in names:
		o.add_item(n)
	o.select(chosen)
	o.tooltip_text = tip
	o.focus_mode = Control.FOCUS_NONE
	box.add_child(o)
	return o

# Schalter mit Symbol, an = farbig
func _switch(box: Control, icon: String, on: bool, tip: String, f: Callable) -> Button:
	var b = _button(box, tip, Callable())
	b.set_meta(&"icon", icon)
	b.toggle_mode = true
	b.flat = false
	b.button_pressed = on
	b.toggled.connect(f)
	return b

func _on_look(id: int) -> void:
	if id == LOOK_CAMERA:
		preview.reset_camera()
		return
	var p = _look.get_popup()
	for group in LOOKS:
		var i = id - group[1]
		if i < 0 or i >= group[2].size():
			continue
		for k in group[2].size():
			p.set_item_checked(p.get_item_index(group[1] + k), k == i)
		match group[1]:
			LOOK_BACK: preview.set_background(i)
			LOOK_FLOOR: preview.set_floor(i)
			LOOK_MOTION: preview.set_motion(i)

func _menu(box: Control, tip: String, key: String) -> MenuButton:
	var m = MenuButton.new()
	m.tooltip_text = tip
	m.about_to_popup.connect(func():
		var p = m.get_popup()
		p.clear()
		for g in _list(key):
			p.add_item(str(g).get_file().get_basename())
			p.set_item_tooltip(p.item_count - 1, g)
			p.set_item_metadata(p.item_count - 1, g)
		if p.item_count == 0:
			p.add_item("(leer)")
			p.set_item_disabled(0, true))
	m.get_popup().index_pressed.connect(func(i): open_gfx(str(m.get_popup().get_item_metadata(i))))
	box.add_child(m)
	return m

func _ready() -> void:
	var th = EditorInterface.get_editor_theme()
	for e in [[_recent_btn, "History"], [_fav_btn, "Favorites"], [_back_btn, "Back"], [_star, "NonFavorite"], [_scene_btn, "Add"], [_window_btn, "MakeFloating"]]:
		e[0].icon = th.get_icon(e[1], &"EditorIcons")
	for b in _content.find_children("*", "Button", true, false):
		if b.has_meta(&"icon"):
			b.icon = th.get_icon(b.get_meta(&"icon"), &"EditorIcons")
	_search.right_icon = th.get_icon(&"Search", &"EditorIcons")
	_state.add_theme_color_override(&"font_color", th.get_color(&"font_disabled_color", &"Button"))
	_split.split_offset = 0
	_show_title()

func _enter_tree() -> void:
	var sel = EditorInterface.get_selection()
	if not sel.selection_changed.is_connected(_on_selection):
		sel.selection_changed.connect(_on_selection)

func _exit_tree() -> void:
	var sel = EditorInterface.get_selection()
	if sel.selection_changed.is_connected(_on_selection):
		sel.selection_changed.disconnect(_on_selection)
	_release_scene()

# Plugin aus / Editor zu
func shut_down() -> void:
	if _window != null:
		toggle_window()
	_release_scene()
	preview.close()

func _process(delta: float) -> void:
	if _hold != 0:
		_hold_wait -= delta
		if _hold_wait <= 0.0:
			_hold_wait = HOLD_NEXT
			step(_hold)


# ====================================================
# ÖFFNEN
# ====================================================
# file: Pfad in den Spieldaten (Leiste ECM-GFX-MAP) oder in GFX_Edit -> GfxPath
static func gfx_path_of(file: String) -> String:
	var p = file.replace("\\", "/")
	if p.begins_with(Parser.EDIT_DIR + "/"):
		return p.trim_prefix(Parser.EDIT_DIR + "/")
	var at = p.to_lower().rfind("/gfx/")
	return p.substr(at + 5) if at >= 0 else p

func open_file(file: String) -> String:
	return open_gfx(gfx_path_of(file))

func open_gfx(gfx_path: String, remember: bool = true) -> String:
	gfx_path = gfx_path.strip_edges().replace("\\", "/")
	if gfx_path == "":
		return "keine GFX"
	if remember and path != "" and path != gfx_path:
		_back.append(path)
		_back = _back.slice(-20)
	_release_scene()
	if _window != null:
		_window.grab_focus()
	else:
		make_visible()
	var err = preview.open(gfx_path)
	var file = preview.file_of(gfx_path)
	path = gfx_path if file != "" else ""
	_model = Parser.read_model(file) if file != "" else {}
	var msgs = PackedStringArray() if err == "" else PackedStringArray([err])
	msgs.append_array(preview.notes)
	msgs.append_array(preview.compile_notes(file))
	folds.show_gfx(path, _model, msgs)
	_marks = marks_of(_model)
	_remember(gfx_path)
	_slider.set_block_signals(true)
	_slider.max_value = preview.length_ms()
	_slider.set_block_signals(false)
	_show_title(err)
	_update_buttons()
	if err == "":
		if _follow.button_pressed:
			_on_follow(true)
		preview.play()
	return err

func _show_title(err: String = "") -> void:
	_back_btn.visible = not _back.is_empty()
	if _title == null:
		return
	if path == "":
		_title.text = "Keine GFX geöffnet"
		_title.tooltip_text = ""
		_state.text = err if err != "" else "Doppelklick in ECM-GFX-MAP oder oben suchen"
		_state.tooltip_text = _state.text
		return
	_title.text = path.get_file()
	_title.tooltip_text = path
	var edited = preview.file_of(path).begins_with(Parser.EDIT_DIR + "/")
	_state.text = err if err != "" else "%s  ·  %s" % ["geändert (GFX_Edit)" if edited else "Original", path.get_base_dir()]
	_state.tooltip_text = _state.text
	var fav = path in _list("favorites")
	_star.set_pressed_no_signal(fav)
	if is_node_ready():
		_star.icon = EditorInterface.get_editor_theme().get_icon(&"Favorites" if fav else &"NonFavorite", &"EditorIcons")

# Zeiten aller Keypoints eines Durchlaufs in echten ms (Schritt "Keypoint")
static func marks_of(model: Dictionary) -> Array:
	var speed = 1.0
	for l in model.get("header", []):
		if l["k"] == "PlaySpeed" and absf(str(l["v"]).to_float()) > 0.000001:
			speed = absf(str(l["v"]).to_float())
	var out = {0.0: true}
	for e in model.get("elements", []):
		var t = 0.0
		var spans = []
		for l in e["lines"]:
			if l.get("k", "") == "StartTime":
				t = str(l["v"]).to_float()
			elif l.get("block", "") == "keypoints":
				for kp in l["items"]:
					for x in kp["lines"]:
						if x["k"] == "TimeSpan":
							spans.append(str(x["v"]).to_float())
		out[snappedf(t / speed, 0.01)] = true
		for s in spans:
			if s <= 0.0:
				break
			t += s
			out[snappedf(t / speed, 0.01)] = true
	var list = out.keys()
	list.sort()
	return list


# ====================================================
# SUCHE, ZULETZT, FAVORITEN
# ====================================================
func _on_search(text: String) -> void:
	_hits.clear()
	var words = text.to_lower().split(" ", false)
	_hits.visible = not words.is_empty()
	if words.is_empty():
		return
	var all: PackedStringArray = gfx_list.call() if gfx_list.is_valid() else PackedStringArray()
	if all.is_empty():
		_hits.add_item("Die Leiste ECM-GFX-MAP liest die Spieldaten noch ein ...", null, false)
		return
	var n = 0
	for f in all:
		var low = f.to_lower()
		var fits = true
		for w in words:
			if not low.contains(w):
				fits = false
				break
		if not fits:
			continue
		n += 1
		if n > MAX_HITS:
			_hits.add_item("... weitere: genauer suchen", null, false)
			break
		var p = gfx_path_of(f)
		_hits.add_item(p.get_file().get_basename())
		_hits.set_item_tooltip(_hits.item_count - 1, p)
		_hits.set_item_metadata(_hits.item_count - 1, p)
	if n == 0:
		_hits.add_item("keine Treffer", null, false)

func _on_hit(i: int) -> void:
	var p = _hits.get_item_metadata(i)
	if p is String:
		open_gfx(p)

func _list(key: String) -> Array:
	return EditorInterface.get_editor_settings().get_project_metadata(META, key, [])

func _remember(p: String) -> void:
	var l = _list("recent").duplicate()
	l.erase(p)
	l.push_front(p)
	EditorInterface.get_editor_settings().set_project_metadata(META, "recent", l.slice(0, MAX_RECENT))

func _toggle_favorite() -> void:
	if path == "":
		return
	var l = _list("favorites").duplicate()
	if path in l:
		l.erase(path)
	else:
		l.append(path)
		l.sort()
	EditorInterface.get_editor_settings().set_project_metadata(META, "favorites", l)
	_show_title()


# ====================================================
# ZEIT
# ====================================================
func step(dir: int) -> void:
	var ms: float = STEPS[_step.selected][1]
	if ms > 0.0:
		preview.step(dir, ms)
		return
	preview.pause()
	var at = preview.position()
	var goal = -1.0
	for m in _marks:
		if m > preview.length_ms():
			break
		if dir > 0 and m > at + 0.05:
			goal = m
			break
		if dir < 0 and m < at - 0.05:
			goal = m
	if goal >= 0.0:
		preview.seek(goal)

func _on_shown(_ms: float) -> void:
	_slider.set_value_no_signal(preview.position())
	var s = "%s / %s s" % [_sec(preview.position()), _sec(preview.length_ms())]
	if preview.is_endless():
		s += "  endlos, seit %s s" % _sec(preview.time_ms())
	_time.text = s
	_drive_scene()

static func _sec(ms: float) -> String:
	return ("%.2f" % (ms / 1000.0)).replace(".", ",")

func _update_buttons() -> void:
	var on = preview.is_open()
	_slider.editable = on
	_play_btn.disabled = not on or preview.playing
	_pause_btn.disabled = not on or not preview.playing
	_scene_btn.disabled = path == ""
	_star.disabled = path == ""
	if not on:
		_time.text = "-"

func _on_preview_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	match event.keycode:
		KEY_COMMA: step(-1)
		KEY_PERIOD: step(1)
		KEY_SPACE:
			if preview.playing:
				preview.pause()
			else:
				preview.play()
		_: return
	preview.accept_event()


# ====================================================
# OFFENE SZENE
# ====================================================
func _on_hidden_changed(gfx_path: String) -> void:
	preview.set_hidden(gfx_path, folds.hidden_numbers(gfx_path))
	if _follow.button_pressed:
		SceneFx.set_hidden(gfx_path, preview.hidden_parts(gfx_path, true))
		_drive_scene()

# Platzhalter dieser GFX in der offenen Szene
func scene_slots() -> Array:
	var out = []
	var root = EditorInterface.get_edited_scene_root()
	if root != null and path != "":
		var key = path.to_lower()
		for n in [root] + root.find_children("*", "Node3D", true, false):
			if n.get_script() == Slot and str(n.gfx_path).replace("\\", "/").to_lower() == key:
				out.append(n)
	return out

func _on_follow(on: bool) -> void:
	_release_scene()
	if not on or path == "":
		return
	for s in scene_slots():
		_following[s.get_instance_id()] = true
		s.paused = true
	for p in folds.hidden_paths():
		SceneFx.set_hidden(p, preview.hidden_parts(p, true))
	_drive_scene()

func _drive_scene() -> void:
	if _following.is_empty():
		return
	var slots = []
	for id in _following.keys():
		var s = instance_from_id(id) if is_instance_id_valid(id) else null
		if s == null:
			_following.erase(id)
		elif s.is_inside_tree():
			slots.append(s)
	SceneFx.follow(slots, preview.gfx_ms())

# Platzhalter wieder frei laufen lassen
func _release_scene() -> void:
	if _following.is_empty():
		return
	for id in _following:
		var s = instance_from_id(id) if is_instance_id_valid(id) else null
		if s != null:
			s.paused = false
	_following.clear()
	for p in folds.hidden_paths():
		SceneFx.set_hidden(p, PackedInt32Array())

func insert_in_scene() -> void:
	var root = EditorInterface.get_edited_scene_root()
	if root == null or path == "":
		_state.text = "Keine Szene offen: erst eine Szene öffnen oder anlegen"
		return
	var slot: Node3D = preview.new_slot(path)
	if slot == null:
		return
	var chosen = EditorInterface.get_selection().get_selected_nodes().filter(func(n): return n == root or root.is_ancestor_of(n))
	var parent: Node = chosen[0] if chosen.size() == 1 else root
	if parent.get_script() == Slot:
		parent = parent.get_parent()
	if undo != null:
		undo.create_action("GFX einfügen: " + path.get_file(), UndoRedo.MERGE_DISABLE, root)
		undo.add_do_method(parent, &"add_child", slot, true)
		undo.add_do_method(slot, &"set_owner", root)
		undo.add_do_reference(slot)
		undo.add_undo_method(parent, &"remove_child", slot)
		undo.commit_action()
	else:
		parent.add_child(slot, true)
		slot.owner = root
	EditorInterface.get_selection().clear()
	EditorInterface.get_selection().add_node(slot)
	_state.text = "Eingefügt: %s unter %s" % [slot.name, parent.name]
	get_tree().create_timer(5.0).timeout.connect(_show_title)
	if _follow.button_pressed:
		_on_follow.call_deferred(true)

func _on_selection() -> void:
	var gfx = ""
	for n in EditorInterface.get_selection().get_selected_nodes():
		if n.get_script() == Slot:
			gfx = str(n.gfx_path)
			break
	_picked.visible = gfx != "" and gfx.replace("\\", "/").to_lower() != path.to_lower()
	_picked.text = "Gewählt: %s - öffnen" % gfx.get_file()
	_picked.tooltip_text = gfx
	_picked.set_meta(&"gfx", gfx)


# ====================================================
# FENSTER
# ====================================================
func toggle_window() -> void:
	if _window != null:
		_window.remove_child(_content)
		_away.visible = false
		add_child(_content)
		_window.queue_free()
		_window = null
		return
	_window = Window.new()
	_window.title = "GFX-Player"
	_window.size = Vector2i(Vector2(1180, 820) * EditorInterface.get_editor_scale())
	_window.wrap_controls = false
	_window.theme = EditorInterface.get_editor_theme()
	_window.close_requested.connect(toggle_window)
	remove_child(_content)
	_away.visible = true
	var back = Panel.new()
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_window.add_child(back)
	_window.add_child(_content)
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	EditorInterface.get_base_control().add_child(_window)
	_window.popup_centered()

func _on_resized() -> void:
	if not is_node_ready():
		return
	var s = EditorInterface.get_editor_scale()
	_split.vertical = _content.size.x < SIDE_BY_SIDE * s
	folds.set_wide(folds.size.x >= WIDE * s)

func _show_image(tex_path: String) -> void:
	var tex: Texture2D = preview.texture(tex_path)
	if tex == null:
		return
	if _image_popup == null:
		_image_popup = PopupPanel.new()
		var box = VBoxContainer.new()
		_image_popup.add_child(box)
		_image = TextureRect.new()
		_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_image.size_flags_vertical = Control.SIZE_EXPAND_FILL
		box.add_child(_image)
		_image_text = Label.new()
		box.add_child(_image_text)
		_content.add_child(_image_popup)
	var f = clampf(512.0 / maxf(tex.get_width(), tex.get_height()), 1.0 / 16.0, 4.0) * EditorInterface.get_editor_scale()
	_image.texture = tex
	_image.custom_minimum_size = tex.get_size() * f
	_image_text.text = "%s  %d x %d" % [tex_path.replace("\\", "/").get_file(), tex.get_width(), tex.get_height()]
	_image_popup.reset_size()
	_image_popup.popup_centered()

func _play_sound(sound_path: String) -> void:
	var s: AudioStream = preview.sound_stream(sound_path)
	if s != null:
		_sound_player.stream = s
		_sound_player.play()
