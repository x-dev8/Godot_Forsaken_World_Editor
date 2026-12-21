extends Control

# ====================================================
# Patcher wie das Original (patcher.exe des Spiels, Performance-Fahrplan 4 S14 / W6): eigenes Programm PWE-Patcher.x86_64
# (Leiste EXPORT, Export/client_patcher.gd) mit eigenem Paket und eigenen Projekt-Einstellungen (patcher_projekt.cfg:
# OpenGL, Fenster ohne Rahmen, durchsichtig) - das Spielfenster bleibt davon unberührt (unter Vulkan wäre ein Fenster mit
# erlaubter Durchsicht fast überall durchsichtig, gemessen 2026-12-20). Aufbau aus dem Skin des Originals (patcher_skin.gd):
#   Hauptfenster  freie Form (Alpha des Hintergrunds), an jeder sichtbaren Stelle verschiebbar; START (Play) speichert und
#                 startet PWE-Client.x86_64 daneben, dann endet der Patcher. OPTIONEN (DisplaySettings) öffnet das
#                 Grafikfenster. Die übrigen Menüpunkte (Registrieren, Webseite, Spielinfo, Support, Forum, Update,
#                 Prüfen, Reparieren) mit den Bildern "deaktiviert" des Originals - das Patchen kommt später.
#                 Mitte (im Original eine Webseite): unsere Patch Notes (README.md, patch_notes.gd).
#   Grafikfenster "System" (SystemSetting) über dem Hauptfenster: Systemangaben, Häkchen, Auflösung, Regler; OK speichert
#                 nach user://settings.cfg [client] (dieselbe Datei wie das Spiel), Abbrechen verwirft, Optimieren schlägt
#                 Werte nach dem Rechner vor. Mit Funktion: Im Fenster (windowed), Reflexionen (sunflare), V-sync (vsync),
#                 Auflösung (resolution), Entfernung (sight, Stufen SIGHT_STEPS), Schatten (shadow, SHADOW_STEPS), dazu
#                 das Häkchen "OpenGL" (renderer) in der freien sechsten Zeile des Original-Rasters. Die übrigen Regler
#                 und Häkchen ausgegraut, bis ihre Technik da ist.
#   Grafik-Vorbereitung (Performance-Fahrplan 4 S15): mit OpenGL startet der Patcher den Client im Modus -- --vorbereiten
#                 (client/shader_prep.gd, kleines Fenster hinter dem Patcher), der alle Shader-Varianten einmal zeichnet und
#                 so Godots Shader-Cache füllt - der erste Spielstart läuft dann gleich mit voller Leistung. Fortschritt in
#                 den Balken des Originals (oben die Phase, unten alles), START erst nach Phase 1 (Schatten-Lage der
#                 Einstellungen); Phase 2 (die andere Schatten-Lage) läuft weiter, START oder Schließen hält sie an
#                 (Halt-Datei, nach PREP_HALT_WAIT_MS beendet). Nur nötig, wenn der Stempel (grafik_vorbereitung.json)
#                 nicht zu Version, Grafikkarte und Treiber passt (prep_needed).
# Entwicklung: Testprojekt mit patcher_projekt.cfg als project.godot (Spieldaten über die Einstellung data_root), Spielstart
# dann mit -- --spiel_projekt=<Projektordner>. Prüflauf: -- --patcher_probe=<Ordner> (Bilder, Bericht, ohne Spielstart).
# ====================================================

const PatcherSkin = preload("patcher_skin.gd")
const PatchNotes = preload("patch_notes.gd")
const Settings = preload("../common/settings.gd")
const Renderer = preload("../client/renderer.gd")
const VulkanGuard = preload("../client/vulkan_guard.gd")
const DATA = "res://patcher_daten" # Skin, Schrift, Patch Notes im exportierten Patcher
const NOTES = ["res://patcher_daten/README.md", "res://README.md"]
const VERSION_FILE = "res://patcher_daten/version.txt"
const CLIENT_BINARY = "PWE-Client.x86_64"
const SIGHT_STEPS = [1, 3, 6, 10] # Regler "Entfernung" 0 - 3 -> Sichtweite des Spiels (0 - 10, Standard 3)
const SHADOW_STEPS = [0, 2, 4] # Regler "Schatten" 0 - 2 -> Schatten-Stufe des Spiels (0 - 4)
const MENU_OFF = ["Regist", "HomePage", "Gameinfo", "Service", "BBS", "UpdateSettings", "CleanPack", "FullCheck"]
const VIDEO_ON = ["FullScreenSelect", "SunFlareSelect", "VerticalSyncSelect", "ResolutionSelectCombo", "SightSelect",
	"ShadowSelect", "Apply", "Suggest", "Cancel"]
const GL_BOX = "OpenGLSelect" # eigenes Häkchen im Raster des Originals (freie Zeile unter "Reflexionen")
const GL_BOX_COLOR = "0,0,175" # dort liegen in video-map.png ein Häkchen- und ein Textfeld ohne Element im XML
const GL_TEXT_COLOR = "175,175,0"
const CUSTOM = "Anpassen" # Auswahl "Auflösung": Fenstergröße nicht vorgeben
const DIM = 0.45 # Helligkeit ausgegrauter Texte (das Original nimmt Schwarz, auf dem dunklen Grund unsichtbar)
const PREP_STAMP = "grafik_vorbereitung.json" # Dateien der Vorbereitung (shader_prep.gd) im Ordner user:// (Spiel = Patcher)
const PREP_STAND = "grafik_vorbereitung_stand.json"
const PREP_HALT = "grafik_vorbereitung_halt"
const PREP_WINDOW = Vector2i(160, 90) # Fenster der Vorbereitung, mitten hinter dem Patcher
const PREP_POLL = 0.25 # s
const PREP_HALT_WAIT_MS = 10000 # so lange darf die Vorbereitung nach START / Schließen noch zu Ende zeichnen (Ryzen 2,5 s)

var skin: PatcherSkin
var main_win: Control
var video_win: Control
var ctl = {} # "Fenster/Name" -> Control
var video = {} # Werte des Grafikfensters: FullScreenSelect, SunFlareSelect, VerticalSyncSelect, OpenGLSelect (bool),
				# SightSelect, ShadowSelect (Stufe des Reglers), ResolutionSelect (Text)
var started_with = PackedStringArray() # Prüflauf: Befehl des Spielstarts
var _modal: Control
var _click: AudioStreamPlayer
var _drag = false
var _probe = ""
var prep = {} # Prüflauf: {noetig, befehl} der Grafik-Vorbereitung
var _prep_pid = 0
var _prep_dir = ""
var _prep_poll = 0.0
var _prep_phase1 = false # Phase 1 fertig: START frei
var _prep_after = "" # nach dem Anhalten: "start" / "quit"
var _prep_halt_at = 0


func _ready() -> void:
	get_viewport().transparent_bg = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_probe = str(Settings.user_args().get("patcher_probe", ""))
	if _probe != "":
		OS.low_processor_usage_mode = false # sonst zeichnet Godot ohne Änderung kein Bild (Warten auf frame_post_draw)
		Settings.file_override = _probe.path_join("settings.cfg") # nie in die Einstellungen des Spielers
	var t0 = Time.get_ticks_msec()
	var root = PatcherSkin.find_root([DATA, Settings.new("client").value("data_root")])
	skin = PatcherSkin.new()
	if root == "" or skin.open(root) != "" or not skin.windows.has("MainWindow"):
		_fail("Skin des Original-Patchers nicht gefunden (skin/mainuni.xml unter %s bzw. den Spieldaten)." % DATA)
		return
	_click = AudioStreamPlayer.new()
	_click.stream = skin.sound("skin/sounds/click.wav")
	add_child(_click)
	main_win = _build("MainWindow")
	add_child(main_win)
	_fit_window(main_win.size)
	_setup_main()
	_load_video()
	print("Patcher: Skin %s, Hauptfenster %d Elemente in %d ms" % [root, ctl.size(), Time.get_ticks_msec() - t0])
	get_tree().auto_accept_quit = false # Schließen hält erst eine laufende Grafik-Vorbereitung an (_quit)
	if _probe != "":
		_run_probe.call_deferred()
	else:
		_check_prep.call_deferred()

# Ohne Skin: schlichtes Fenster mit der Meldung und einem Start-Knopf
func _fail(text: String) -> void:
	get_viewport().transparent_bg = false
	var box = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	add_child(box)
	var l = Label.new()
	l.text = text
	box.add_child(l)
	var b = Button.new()
	b.text = "Spiel starten"
	b.pressed.connect(_start_game)
	box.add_child(b)
	print("PATCHER: ", text)

func _fit_window(size_px: Vector2) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var s = Vector2i(size_px)
	DisplayServer.window_set_size(s)
	var screen = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	DisplayServer.window_set_position(screen.position + (screen.size - s) / 2)


# ====================================================
# AUFBAU AUS DEM SKIN
# ====================================================
func _build(win_name: String) -> Control:
	var win: Dictionary = skin.windows[win_name]
	var art = PatcherSkin.images(win)
	var bg = skin.texture(art.get("BackgroundImage", ""))
	var panel = TextureRect.new()
	panel.name = win_name
	panel.texture = bg
	panel.size = bg.get_size() if bg != null else Vector2(400, 300)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.gui_input.connect(_on_bg_input.bind(panel))
	var map: String = art.get("MapImage", "")
	for e in PatcherSkin.controls(win):
		if e["attrs"].has("ComboBox"):
			continue # Liste einer Auswahl: baut die Auswahl selbst
		var r = skin.rect_in(map, e)
		if r.size == Vector2i.ZERO:
			continue
		var c = _make(win_name, e, r)
		if c != null:
			c.name = str(e["attrs"].get("Name", "Element"))
			panel.add_child(c)
			ctl["%s/%s" % [win_name, c.name]] = c
	return panel

func _make(win_name: String, e: Dictionary, r: Rect2i) -> Control:
	match e["tag"]:
		"SkinButton":
			return _button(win_name, e, r)
		"SkinSlider":
			return _slider(e, r)
		"SkinComboBox":
			return _combo(win_name, e, r)
		"SkinProgressBar":
			var imgs = PatcherSkin.images(e)
			var p = TextureProgressBar.new()
			p.texture_under = skin.texture(imgs.get("UnfilledImage", ""))
			p.texture_progress = skin.texture(imgs.get("FilledImage", ""))
			p.position = r.position
			p.value = 100.0
			p.mouse_filter = Control.MOUSE_FILTER_IGNORE
			return p
		"SkinBrowser":
			return _notes(r)
	return null

func _style(e: Dictionary) -> Dictionary:
	return skin.styles.get(str(e["attrs"].get("Style", "")), {"size": 13, "bold": false, "default": Color.WHITE,
		"disabled": Color.GRAY, "hover": Color.WHITE, "selected": Color.WHITE})

func _label(text: String, st: Dictionary, align: String, r: Rect2i) -> Label:
	var l = Label.new()
	l.text = text
	l.position = r.position
	l.size = r.size
	l.clip_text = false
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if align == "left" else (
		HORIZONTAL_ALIGNMENT_RIGHT if align == "right" else HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var f: Font = skin.font()
	if st.get("bold", false):
		var v = FontVariation.new()
		v.base_font = f
		v.variation_embolden = 0.7
		f = v
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", int(st.get("size", 13)))
	l.add_theme_color_override("font_color", st.get("default", Color.WHITE))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _button(win_name: String, e: Dictionary, r: Rect2i) -> Control:
	var a: Dictionary = e["attrs"]
	var imgs = PatcherSkin.images(e)
	var text = str(a.get("Text", a.get("text", "")))
	var st = _style(e)
	if not imgs.has("BackgroundImage"):
		# Text (auch die Beschriftung eines Häkchens oder "-" / "+" eines Reglers: Klick wie im Original)
		var l = _label(text, st, str(a.get("Align", "center")), r)
		if not PatcherSkin.commands(e).is_empty() or str(a.get("Name", "")).ends_with("Left") or str(a.get("Name", "")).ends_with("Right"):
			l.mouse_filter = Control.MOUSE_FILTER_STOP
			l.gui_input.connect(_on_label_input.bind(win_name, e))
		return l
	var b = TextureButton.new()
	b.texture_normal = skin.texture(imgs["BackgroundImage"])
	b.texture_hover = skin.texture(imgs.get("HoverImage", imgs["BackgroundImage"]))
	b.texture_disabled = skin.texture(imgs.get("DisabledImage", imgs["BackgroundImage"]))
	b.focus_mode = Control.FOCUS_NONE
	# Bild auf das Feld der Farbkarte gestreckt wie das Original (START: Bild 90 x 90 im Feld 116 x 116 - nur so deckt es
	# sich mit dem START des Hintergrunds)
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.position = r.position
	b.size = r.size
	if a.has("Selected"): # Häkchen
		b.toggle_mode = true
		b.texture_pressed = skin.texture(imgs.get("SelectedImage", imgs["BackgroundImage"]))
		b.set_meta(&"disabled_selected", skin.texture(imgs.get("DisabledAndSelectedImage", imgs.get("SelectedImage", ""))))
		b.button_pressed = str(a["Selected"]) == "true"
		b.toggled.connect(func(_on): _play_click())
	else:
		b.texture_pressed = skin.texture(imgs.get("ClickedImage", imgs["BackgroundImage"]))
		b.pressed.connect(_on_click.bind(win_name, e))
	if text != "":
		var l = _label(text, st, str(a.get("Align", "center")), Rect2i(Vector2i.ZERO, r.size))
		b.add_child(l)
		b.mouse_entered.connect(func(): l.add_theme_color_override("font_color", st["hover"]))
		b.mouse_exited.connect(func(): l.add_theme_color_override("font_color", st["default"]))
	return b

func _slider(e: Dictionary, r: Rect2i) -> Control:
	var imgs = PatcherSkin.images(e)
	var s = SkinSlider.new()
	s.track = skin.texture(imgs.get("BackgroundImage", ""))
	s.knob = skin.texture(imgs.get("FocusedImage", ""))
	s.fill = skin.texture(imgs.get("ExpandBackgroundImage", ""))
	s.off = skin.texture("skin/image/slider-disabled.png")
	s.max_value = int(e["attrs"].get("Max", "4"))
	s.position = r.position
	s.size = r.size
	s.changed.connect(func(_v): _play_click())
	return s

func _combo(win_name: String, e: Dictionary, r: Rect2i) -> Control:
	var imgs = PatcherSkin.images(e)
	var c = SkinCombo.new()
	c.position = r.position
	c.normal = skin.texture(imgs.get("BackgroundImage", ""))
	c.hover = skin.texture(imgs.get("HoverImage", imgs.get("BackgroundImage", "")))
	c.down = skin.texture(imgs.get("ClickedImage", imgs.get("BackgroundImage", "")))
	c.list_bg = skin.texture(imgs.get("ExpandBackgroundImage", ""))
	c.size = c.normal.get_size() if c.normal != null else Vector2(r.size)
	var st = skin.styles.get(str(e["attrs"].get("Style", "")), {})
	c.font = skin.font()
	c.font_size = int(st.get("size", 13))
	c.color = st.get("default", Color.WHITE)
	c.hover_color = st.get("hover", Color.WHITE)
	var list_style = {}
	for lst in PatcherSkin.controls(skin.windows[win_name]):
		if str(lst["attrs"].get("ComboBox", "")) == str(e["attrs"].get("Name", "")) and lst["tag"] == "SkinListBox":
			list_style = skin.styles.get(str(lst["attrs"].get("Style", "")), {})
			c.sel_bg = PatcherSkin.color(str(lst["attrs"].get("bgSelected", "132,122,105")))
			c.hover_bg = PatcherSkin.color(str(lst["attrs"].get("bgHover", "173,162,151")))
	c.item_color = list_style.get("default", Color.WHITE)
	c.item_hover = list_style.get("hover", Color.WHITE)
	c.items = PackedStringArray([CUSTOM]) + skin.resolutions()
	c.text = str(e["attrs"].get("Text", CUSTOM))
	c.picked.connect(func(_t): _play_click())
	return c

# Mitte des Hauptfensters: Patch Notes statt der Webseite des Originals
func _notes(r: Rect2i) -> Control:
	var t = RichTextLabel.new()
	t.position = Vector2(r.position) + Vector2(14, 10)
	t.size = Vector2(r.size) - Vector2(28, 16)
	t.bbcode_enabled = true
	t.scroll_active = true
	t.add_theme_font_override("normal_font", skin.font())
	var bold = FontVariation.new()
	bold.base_font = skin.font()
	bold.variation_embolden = 0.7
	t.add_theme_font_override("bold_font", bold)
	t.add_theme_font_size_override("normal_font_size", 13)
	t.add_theme_font_size_override("bold_font_size", 13)
	t.add_theme_color_override("default_color", Color8(222, 214, 196))
	var sb = t.get_v_scroll_bar()
	var grab = StyleBoxFlat.new()
	grab.bg_color = Color8(150, 110, 50, 200)
	grab.set_corner_radius_all(3)
	var track = StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0.35)
	track.set_corner_radius_all(3)
	for k in ["grabber", "grabber_highlight", "grabber_pressed"]:
		sb.add_theme_stylebox_override(k, grab)
	sb.add_theme_stylebox_override("scroll", track)
	var text = ""
	for p in NOTES:
		if FileAccess.file_exists(p):
			text = PatchNotes.from_file(p)
			break
	t.text = text if text != "" else "[color=#fdeb85]Keine Patch Notes gefunden.[/color]"
	return t


# ====================================================
# HAUPTFENSTER
# ====================================================
func _setup_main() -> void:
	for n in MENU_OFF:
		var b = ctl.get("MainWindow/" + n)
		if b is BaseButton:
			b.disabled = true
	_set_text("MainWindow/UpdateInfo", "")
	_set_text("MainWindow/UpdateState", "Bereit zum Spielen")
	_set_text("MainWindow/LocalVersion", _version())
	_set_text("MainWindow/ServerVersion", "")

func _version() -> String:
	var f = FileAccess.open(VERSION_FILE, FileAccess.READ)
	return f.get_line().strip_edges() if f != null else "Entwicklung"

func _set_text(key: String, text: String) -> void:
	var l = ctl.get(key)
	if l is Label:
		l.text = text

# Verschieben am sichtbaren Hintergrund (wie das Original), durchsichtige Stellen tun nichts
func _on_bg_input(ev: InputEvent, panel: TextureRect) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed and panel == main_win and _opaque(panel, ev.position):
			if DisplayServer.has_method("window_start_drag"):
				DisplayServer.window_start_drag()
			else:
				_drag = true
		elif not ev.pressed:
			_drag = false
	elif ev is InputEventMouseMotion and _drag:
		DisplayServer.window_set_position(DisplayServer.window_get_position() + Vector2i(ev.relative))

func _opaque(panel: TextureRect, at: Vector2) -> bool:
	var img = panel.texture.get_image() if panel.texture != null else null
	if img == null:
		return true
	var p = Vector2i(at)
	if p.x < 0 or p.y < 0 or p.x >= img.get_width() or p.y >= img.get_height():
		return false
	return img.get_pixelv(p).a > 0.1

func _play_click() -> void:
	if _click != null and _click.stream != null:
		_click.play()

# Befehle eines Knopfs (Command Event="click")
func _on_click(win_name: String, e: Dictionary) -> void:
	for c in PatcherSkin.commands(e):
		if str(c.get("Event", "")) != "click":
			continue
		match str(c.get("Name", "")):
			"PlaySound":
				_play_click()
			"Update":
				_on_play()
			"ShowWindow":
				if str(c.get("Window", "")) == "SystemSetting":
					_open_video()
			"MinimizeWindow":
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
			"CloseWindow":
				if win_name == "MainWindow":
					_quit()
				else:
					_close_video()
			"SaveVideoSetting":
				_save_video()
			"LoadOption":
				_load_video()
			"SuggestSetting":
				_suggest()

# Klick auf einen Text: Beschriftung eines Häkchens (SetSelected) oder "-" / "+" eines Reglers
func _on_label_input(ev: InputEvent, win_name: String, e: Dictionary) -> void:
	if not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	var n = str(e["attrs"].get("Name", ""))
	for c in PatcherSkin.commands(e):
		if str(c.get("Name", "")) == "SetSelected":
			var box = ctl.get("%s/%s" % [win_name, str(c.get("Item", ""))])
			if box is BaseButton and not box.disabled:
				box.button_pressed = not box.button_pressed
			return
	if n.ends_with("Left") or n.ends_with("Right"):
		var s = ctl.get("%s/%s" % [win_name, n.trim_suffix("Left").trim_suffix("Right").replace("Selectt", "Select")])
		if s is SkinSlider and s.enabled:
			s.set_value(s.value + (1 if n.ends_with("Right") else -1))


# ====================================================
# GRAFIKFENSTER "SYSTEM"
# ====================================================
func _open_video() -> void:
	if video_win == null:
		_modal = Control.new()
		_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
		_modal.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(_modal)
		video_win = _build("SystemSetting")
		_modal.add_child(video_win)
		_add_gl_box()
		for k in ctl:
			if not k.begins_with("SystemSetting/"):
				continue
			var n = k.get_slice("/", 1)
			var c: Control = ctl[k]
			if c is BaseButton and not n in VIDEO_ON and n != GL_BOX:
				c.disabled = true
				if c.button_pressed and c.has_meta(&"disabled_selected"):
					c.texture_disabled = c.get_meta(&"disabled_selected")
			elif c is SkinSlider and not n in VIDEO_ON:
				c.enabled = false
		_dim_inactive_texts()
		_system_info()
	_modal.visible = true
	video_win.position = ((main_win.size - video_win.size) / 2.0).round()
	_show_video()

func _close_video() -> void:
	if _modal != null:
		_modal.visible = false

# Häkchen "OpenGL" in der freien Zeile des Original-Rasters (video-map.png hat dort Felder ohne Element im XML)
func _add_gl_box() -> void:
	var map = PatcherSkin.images(skin.windows["SystemSetting"]).get("MapImage", "")
	var rects = skin.map_rects(map)
	var box_r = gl_box_rect(rects)
	var text_r: Rect2i = rects.get(PatcherSkin.color_key(GL_TEXT_COLOR), Rect2i(75, 335, 80, 20))
	var proto = ctl.get("SystemSetting/SunFlareSelect") as TextureButton
	var b = TextureButton.new()
	b.name = GL_BOX
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.ignore_texture_size = true
	b.stretch_mode = TextureButton.STRETCH_SCALE
	b.position = box_r.position
	b.size = box_r.size
	if proto != null:
		b.texture_normal = proto.texture_normal
		b.texture_hover = proto.texture_hover
		b.texture_pressed = proto.texture_pressed
	b.toggled.connect(func(_on): _play_click())
	video_win.add_child(b)
	ctl["SystemSetting/" + GL_BOX] = b
	var st = skin.styles.get("ButtonStyle1", {"size": 13, "default": Color.WHITE})
	var l = _label("OpenGL", st, "left", text_r)
	l.mouse_filter = Control.MOUSE_FILTER_STOP
	l.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			b.button_pressed = not b.button_pressed)
	video_win.add_child(l)

# Feld des Häkchens: in video-map.png innen 18 x 18 (Rand in Nachbarfarbe), die übrigen Häkchen 20 x 20 -> um 1 Pixel größer
static func gl_box_rect(rects: Dictionary) -> Rect2i:
	var r: Rect2i = rects.get(PatcherSkin.color_key(GL_BOX_COLOR), Rect2i(55, 336, 18, 18))
	return r.grow(1) if r.size.x < 20 else r

# Beschriftungen ausgegrauter Regler / Häkchen dunkler (der Regler heißt XSelect, seine Texte XText / XSelectLeft / ...)
func _dim_inactive_texts() -> void:
	for k in ctl:
		if not k.begins_with("SystemSetting/") or not ctl[k] is Label:
			continue
		var n: String = k.get_slice("/", 1)
		var base = n.trim_suffix("Text").trim_suffix("Left").trim_suffix("Right").replace("Selectt", "Select")
		if not base.ends_with("Select"):
			base += "Select"
		var target = ctl.get("SystemSetting/" + base)
		var off = (target is BaseButton and target.disabled) or (target is SkinSlider and not target.enabled)
		if off:
			var l: Label = ctl[k]
			l.add_theme_color_override("font_color", l.get_theme_color("font_color") * Color(DIM, DIM, DIM, 1.0))
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _system_info() -> void:
	var mem = OS.get_memory_info()
	_set_text("SystemSetting/OsInfo", "Betriebssystem: %s %s" % [OS.get_distribution_name(), OS.get_version()])
	_set_text("SystemSetting/CpuInfo", "Prozessor: %s (%d Threads)" % [OS.get_processor_name(), OS.get_processor_count()])
	_set_text("SystemSetting/MemInfo", "Arbeitsspeicher: %d MB" % int(mem.get("physical", 0) / 1048576))
	var gpu = RenderingServer.get_video_adapter_name()
	if gpu.find(" (") > 0:
		gpu = gpu.left(gpu.find(" (")) # Mesa hängt Treiber, LLVM und Kernel an
	var api = RenderingServer.get_video_adapter_api_version().get_slice(" ", 0)
	_set_text("SystemSetting/VideoInfo", "Grafik: %s (%s %s)" % [gpu.get_slice("/", 0),
		"OpenGL" if Renderer.current() == "opengl" else "Vulkan", api])
	for n in ["OsInfo", "CpuInfo", "MemInfo", "VideoInfo"]:
		var l = ctl.get("SystemSetting/" + n)
		if l is Label:
			l.clip_text = true
			l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS

# Einstellungen -> Werte des Grafikfensters
func _load_video() -> void:
	var s = Settings.new("client")
	video = {"FullScreenSelect": bool(s.value("windowed")), "SunFlareSelect": bool(s.value("sunflare")),
		"VerticalSyncSelect": bool(s.value("vsync")), GL_BOX: str(s.value("renderer")) == "opengl",
		"SightSelect": nearest(SIGHT_STEPS, int(s.value("sight"))), "ShadowSelect": nearest(SHADOW_STEPS, int(s.value("shadow"))),
		"ResolutionSelect": str(s.value("resolution")) if str(s.value("resolution")) != "" else CUSTOM}
	_show_video()

func _show_video() -> void:
	if video_win == null:
		return
	for n in ["FullScreenSelect", "SunFlareSelect", "VerticalSyncSelect", GL_BOX]:
		var b = ctl.get("SystemSetting/" + n)
		if b is BaseButton:
			b.set_pressed_no_signal(bool(video.get(n, false)))
	for n in ["SightSelect", "ShadowSelect"]:
		var s = ctl.get("SystemSetting/" + n)
		if s is SkinSlider:
			s.value = int(video.get(n, 0))
			s.queue_redraw()
	var c = ctl.get("SystemSetting/ResolutionSelectCombo")
	if c is SkinCombo:
		c.text = str(video.get("ResolutionSelect", CUSTOM))
		c.queue_redraw()

func _read_video() -> void:
	for n in ["FullScreenSelect", "SunFlareSelect", "VerticalSyncSelect", GL_BOX]:
		var b = ctl.get("SystemSetting/" + n)
		if b is BaseButton:
			video[n] = b.button_pressed
	for n in ["SightSelect", "ShadowSelect"]:
		var s = ctl.get("SystemSetting/" + n)
		if s is SkinSlider:
			video[n] = s.value
	var c = ctl.get("SystemSetting/ResolutionSelectCombo")
	if c is SkinCombo:
		video["ResolutionSelect"] = c.text

# OK: in die Einstellungen des Spiels; der Renderer gilt ab dem nächsten Start des Spiels (renderer.gd remember: OpenGL
# gleich beim Start, ohne Vulkan-Versuch)
func _save_video() -> void:
	_read_video()
	var s = Settings.new("client")
	s.set_value("windowed", bool(video["FullScreenSelect"]))
	s.set_value("sunflare", bool(video["SunFlareSelect"]))
	s.set_value("vsync", bool(video["VerticalSyncSelect"]))
	var renderer = "opengl" if bool(video[GL_BOX]) else "vulkan"
	s.set_value("renderer", renderer)
	s.set_value("sight", SIGHT_STEPS[clampi(int(video["SightSelect"]), 0, SIGHT_STEPS.size() - 1)])
	s.set_value("shadow", SHADOW_STEPS[clampi(int(video["ShadowSelect"]), 0, SHADOW_STEPS.size() - 1)])
	var res = str(video["ResolutionSelect"])
	s.set_value("resolution", "" if res == CUSTOM else res)
	s.save()
	if _probe == "":
		# den Render-Thread, den das Spiel schon festgehalten hat, behalten (der Patcher läuft mit OpenGL und kann Vulkan nicht
		# prüfen); ohne ihn liefe der nächste Start mit halber Bildrate
		Renderer.remember(renderer, Renderer.kept_thread(renderer, bool(s.value("render_thread"))))
		_check_prep.call_deferred() # jetzt OpenGL oder andere Schatten-Lage: Vorbereitung nötig?

# Optimieren: Vorschlag nach dem Rechner (Laptop-Stufe W6: wenige Threads / wenig Speicher / Grafik ohne gutes Vulkan ->
# OpenGL, kurze Sicht, keine Schatten); erst OK speichert
func _suggest() -> void:
	var p = suggestion(OS.get_processor_count(), int(OS.get_memory_info().get("physical", 0)),
		RenderingServer.get_video_adapter_name(), FileAccess.file_exists(VulkanGuard.NOTE))
	for k in p:
		video[k] = p[k]
	_show_video()

static func suggestion(threads: int, ram_bytes: int, adapter: String, vulkan_failed: bool) -> Dictionary:
	var gb = ram_bytes / 1073741824.0
	var weak = threads <= 4 or gb < 6.0
	var gl = weak or vulkan_failed or VulkanGuard.weak_device(adapter, RenderingDevice.DEVICE_TYPE_OTHER) != ""
	var strong = threads >= 12 and gb >= 16.0
	return {GL_BOX: gl, "SightSelect": 0 if weak else (2 if strong else 1), "ShadowSelect": 0 if weak else (2 if strong else 1),
		"SunFlareSelect": not weak, "VerticalSyncSelect": true}

static func nearest(steps: Array, v: int) -> int:
	var best = 0
	for i in steps.size():
		if absi(int(steps[i]) - v) < absi(int(steps[best]) - v):
			best = i
	return best


# ====================================================
# SPIEL STARTEN
# ====================================================
# Wie patcher.exe -> game.exe: das Spiel daneben als eigenes Programm, dann endet der Patcher. Den Renderer nimmt das Spiel
# aus den Einstellungen (renderer.gd remember / switch_at_start).
func _start_game() -> void:
	var c = _client()
	if c.is_empty():
		return
	var exe: String = c[0]
	var args = PackedStringArray(["--path", c[1], "res://game/main.tscn"]) if c[1] != "" else PackedStringArray()
	started_with = PackedStringArray([exe]) + args
	if _probe != "":
		return
	if OS.create_process(exe, args) <= 0:
		_set_text("MainWindow/UpdateState", "Spiel ließ sich nicht starten")
		return
	get_tree().quit()


# Programm des Spiels -> [Pfad, Projektordner ("" im Export)] oder [] (mit Meldung)
func _client() -> Array:
	if OS.has_feature("template"):
		var exe = OS.get_executable_path().get_base_dir().path_join(CLIENT_BINARY)
		if not FileAccess.file_exists(exe):
			_set_text("MainWindow/UpdateState", "%s fehlt neben dem Patcher" % CLIENT_BINARY)
			return []
		return [exe, ""]
	var proj = str(Settings.user_args().get("spiel_projekt", ""))
	if proj == "":
		_set_text("MainWindow/UpdateState", "Entwicklung: -- --spiel_projekt=<Projektordner> fehlt")
		return []
	return [OS.get_executable_path(), proj]

# START: während Phase 2 der Vorbereitung erst anhalten
func _on_play() -> void:
	if _prep_pid > 0:
		if _prep_phase1 and _prep_after == "":
			_halt_prep("start")
		return
	_start_game()

func _quit() -> void:
	if _prep_pid > 0:
		if _prep_after == "":
			_halt_prep("quit")
		return
	get_tree().quit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()

func _exit_tree() -> void:
	if _prep_pid > 0 and OS.is_process_running(_prep_pid):
		OS.kill(_prep_pid)


# ====================================================
# GRAFIK-VORBEREITUNG (client/shader_prep.gd)
# ====================================================
# Braucht das Spiel noch eine Vorbereitung? -> "" nein, "ganz" (START wartet auf Phase 1), "rest" (nur Phase 2 fehlt)
# stamp: grafik_vorbereitung.json; want: {renderer, version, adapter, api, schatten (Einstellung > 0)}
static func prep_needed(stamp: Dictionary, want: Dictionary) -> String:
	if str(want.get("renderer", "")) != "opengl":
		return "" # Vulkan übersetzt im Hintergrund
	if stamp.is_empty() or not bool(stamp.get("fertig", false)) or str(stamp.get("renderer", "")) != "opengl":
		return "ganz"
	for k in ["version", "adapter", "api"]:
		if str(stamp.get(k, "")) != str(want.get(k, "")):
			return "ganz"
	if bool(stamp.get("komplett", false)):
		return ""
	return "rest" if bool(stamp.get("schatten_zuerst", false)) == bool(want.get("schatten", false)) else "ganz"

# Befehlszeile der Vorbereitung (nach dem Programm): OpenGL, kleines Fenster an at, Dateien in dir
static func prep_args(project: String, dir: String, version: String, at: Vector2i) -> PackedStringArray:
	var a = PackedStringArray(["--rendering-method", "gl_compatibility", "--rendering-driver", "opengl3", "--windowed",
		"--resolution", "%dx%d" % [PREP_WINDOW.x, PREP_WINDOW.y], "--position", "%d,%d" % [at.x, at.y]])
	if project != "":
		a.append_array(["--path", project, "res://game/main.tscn"])
	a.append_array(["--", "--vorbereiten=" + dir.path_join(PREP_STAND), "--vorbereiten_ordner=" + dir,
		"--vorbereiten_version=" + version, "--vorbereiten_ort=%d,%d" % [at.x, at.y],
		"--vorbereiten_groesse=%dx%d" % [PREP_WINDOW.x, PREP_WINDOW.y]])
	return a

func _prep_want() -> Dictionary:
	var s = Settings.new("client")
	return {"renderer": str(s.value("renderer")), "version": _version(), "adapter": RenderingServer.get_video_adapter_name(),
		"api": RenderingServer.get_video_adapter_api_version(), "schatten": int(s.value("shadow")) > 0}

func _check_prep() -> void:
	if _prep_pid > 0:
		return
	_prep_dir = OS.get_user_data_dir() if _probe == "" else _probe
	var need = prep_needed(_read_json(_prep_dir.path_join(PREP_STAMP)), _prep_want())
	if need == "":
		return
	var c = _client() if _probe == "" or OS.has_feature("template") else [OS.get_executable_path(), "<Projekt>"]
	if c.is_empty():
		return
	var at = DisplayServer.window_get_position() + Vector2i(main_win.size / 2.0) - PREP_WINDOW / 2
	var args = prep_args(c[1], _prep_dir, _version(), at)
	prep = {"noetig": need, "befehl": PackedStringArray([c[0]]) + args}
	if _probe != "":
		return
	DirAccess.remove_absolute(_prep_dir.path_join(PREP_HALT))
	DirAccess.remove_absolute(_prep_dir.path_join(PREP_STAND))
	_prep_pid = OS.create_process(c[0], args)
	if _prep_pid <= 0:
		_prep_pid = 0
		_set_text("MainWindow/UpdateState", "Grafik-Vorbereitung ließ sich nicht starten")
		return
	_prep_phase1 = need == "rest"
	_prep_after = ""
	_set_play(_prep_phase1)
	_set_bars(0.0, 0.0)
	_set_text("MainWindow/UpdateState", "Bereit zum Spielen" if _prep_phase1 else "Grafik wird vorbereitet ...")
	_set_text("MainWindow/UpdateInfo", "Grafik-Vorbereitung startet")
	print("Patcher: Grafik-Vorbereitung (%s), PID %d" % [need, _prep_pid])
	for d in [0.5, 1.5, 3.0]: # Patcher wieder nach vorn: das kleine Fenster der Vorbereitung liegt dahinter
		get_tree().create_timer(d).timeout.connect(_to_front)

func _to_front() -> void:
	if _prep_pid > 0 and DisplayServer.get_name() != "headless":
		DisplayServer.window_move_to_foreground()

func _process(delta: float) -> void:
	if _prep_pid <= 0:
		return
	_prep_poll -= delta
	if _prep_poll > 0.0:
		return
	_prep_poll = PREP_POLL
	var running = OS.is_process_running(_prep_pid)
	if not _prep_phase1 and bool(_read_json(_prep_dir.path_join(PREP_STAMP)).get("fertig", false)):
		_prep_phase1 = true
		_set_play(_prep_after == "")
	if _prep_after != "":
		if running and Time.get_ticks_msec() - _prep_halt_at < PREP_HALT_WAIT_MS:
			return
		if running:
			OS.kill(_prep_pid)
		_prep_pid = 0
		var after = _prep_after
		_prep_after = ""
		if after == "start":
			_start_game()
		else:
			get_tree().quit()
		return
	if not running:
		_prep_pid = 0
		_prep_done()
		return
	_show_prep(_read_json(_prep_dir.path_join(PREP_STAND)))

# Stand der Vorbereitung in Balken und Texten des Originals: oben (FileProgress) die laufende Phase, unten (TotalProgress) alles
func _show_prep(st: Dictionary) -> void:
	if st.is_empty():
		return
	var total = int(st.get("gesamt", 0))
	var ph = int(st.get("phase", 1))
	_set_bars(float(st.get("phase_prozent", 0.0)), float(st.get("prozent", 0.0)))
	if total == 0:
		_set_text("MainWindow/UpdateInfo", "Effekte werden gesichtet: " + str(st.get("teil", "")).trim_prefix("GFX gesichtet "))
	elif ph == 1 and not _prep_phase1:
		_set_text("MainWindow/UpdateState", "Grafik wird vorbereitet ... %d %%" % int(float(st.get("phase_prozent", 0.0))))
		_set_text("MainWindow/UpdateInfo", "Shader werden übersetzt (einmalig)")
	else:
		_set_text("MainWindow/UpdateState", "Bereit zum Spielen")
		_set_text("MainWindow/UpdateInfo", "Weitere Schatten-Varianten ... %d %%" % int(float(st.get("phase_prozent", 0.0))))

func _prep_done() -> void:
	var stamp = _read_json(_prep_dir.path_join(PREP_STAMP))
	_set_play(true)
	if bool(stamp.get("fertig", false)):
		_set_bars(100.0, 100.0)
		_set_text("MainWindow/UpdateState", "Bereit zum Spielen")
		_set_text("MainWindow/UpdateInfo", "Grafik vorbereitet" if bool(stamp.get("komplett", false)) else "")
	else:
		_set_text("MainWindow/UpdateState", "Bereit zum Spielen")
		_set_text("MainWindow/UpdateInfo", "Grafik-Vorbereitung abgebrochen")
	print("Patcher: Grafik-Vorbereitung beendet ", JSON.stringify(stamp))

func _halt_prep(after: String) -> void:
	var f = FileAccess.open(_prep_dir.path_join(PREP_HALT), FileAccess.WRITE)
	if f != null:
		f.store_string("halt")
		f.close()
	_prep_after = after
	_prep_halt_at = Time.get_ticks_msec()
	_set_play(false)
	_set_text("MainWindow/UpdateInfo", "Grafik-Vorbereitung wird angehalten ...")

func _set_play(on: bool) -> void:
	var b = ctl.get("MainWindow/Play")
	if b is BaseButton:
		b.disabled = not on

func _set_bars(file_pct: float, total_pct: float) -> void:
	for e in [["MainWindow/FileProgress", file_pct], ["MainWindow/TotalProgress", total_pct]]:
		var p = ctl.get(e[0])
		if p is Range:
			p.value = clampf(float(e[1]), 0.0, 100.0)

static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


# ====================================================
# PRÜFLAUF (-- --patcher_probe=<Ordner>)
# ====================================================
# Bilder des Haupt- und des Grafikfensters, Optimieren, OK, START (ohne Start), Bericht als JSON; dann Ende
func _run_probe() -> void:
	var out = _probe
	DirAccess.make_dir_recursive_absolute(out)
	var rep = {"fenster": skin.windows.keys(), "elemente": ctl.size(), "fehlend": []}
	for w in ["MainWindow", "SystemSetting"]:
		var map = PatcherSkin.images(skin.windows[w]).get("MapImage", "")
		for e in PatcherSkin.controls(skin.windows[w]):
			if not e["attrs"].has("ComboBox") and skin.rect_in(map, e).size == Vector2i.ZERO:
				rep["fehlend"].append("%s/%s" % [w, e["attrs"].get("Name", "")])
	for i in 3:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_shot(out.path_join("hauptfenster.png"))
	_open_video()
	for i in 2:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_shot(out.path_join("grafikfenster.png"))
	rep["geladen"] = video.duplicate()
	_on_click("SystemSetting", _element("SystemSetting", "Suggest"))
	rep["optimiert"] = video.duplicate()
	var combo = ctl.get("SystemSetting/ResolutionSelectCombo")
	if combo is SkinCombo:
		combo.open_list()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		_shot(out.path_join("aufloesung.png"))
		combo.pick(1)
	_on_click("SystemSetting", _element("SystemSetting", "Apply"))
	var cfg = ConfigFile.new()
	cfg.load(Settings.file_override)
	var saved = {}
	for k in ["windowed", "sunflare", "vsync", "renderer", "sight", "shadow", "resolution"]:
		saved[k] = cfg.get_value("client", k, null)
	rep["gespeichert"] = saved
	rep["fenster_zu"] = not _modal.visible
	_check_prep() # nach OK (OpenGL?): nur Befehl, kein Start
	rep["vorbereitung"] = prep.duplicate()
	_on_click("MainWindow", _element("MainWindow", "Play"))
	rep["start"] = started_with
	rep["notizen"] = (ctl.get("MainWindow/UpdateBrowser") as RichTextLabel).get_parsed_text().length() if ctl.get("MainWindow/UpdateBrowser") is RichTextLabel else 0
	var f = FileAccess.open(out.path_join("bericht.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(rep, "  "))
	f.close()
	print("PATCHER-PROBE ", JSON.stringify(rep))
	get_tree().quit()

func _element(win_name: String, n: String) -> Dictionary:
	for e in PatcherSkin.controls(skin.windows[win_name]):
		if str(e["attrs"].get("Name", "")) == n:
			return e
	return {"tag": "", "attrs": {}, "kids": []}

func _shot(path: String) -> void:
	var img = get_viewport().get_texture().get_image()
	if img != null:
		img.save_png(path)


# ====================================================
# REGLER UND AUSWAHL IM STIL DES ORIGINALS
# ====================================================
# Regler (SkinSlider): Schiene (slider-bg), blauer Füllbalken bis zum Wert (slider-expand*), goldener Griff (slider-focused);
# ausgegraut: Balken slider-disabled, kein Griff. Klick / Ziehen setzt den Wert, "-" / "+" daneben (patcher.gd) schrittweise.
class SkinSlider extends Control:
	signal changed(value: int)
	var track: Texture2D
	var knob: Texture2D
	var fill: Texture2D
	var off: Texture2D
	var max_value = 4
	var value = 0
	var enabled = true

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func set_value(v: int) -> void:
		var n = clampi(v, 0, max_value)
		if n != value:
			value = n
			queue_redraw()
			changed.emit(value)

	func _inner() -> Rect2:
		var w = fill.get_width() if fill != null else size.x - 12.0
		return Rect2((size.x - w) / 2.0, size.y / 2.0, w, 0.0)

	func _draw() -> void:
		if track != null:
			draw_texture(track, ((size - track.get_size()) / 2.0).round())
		var r = _inner()
		if not enabled:
			if off != null:
				draw_texture(off, (Vector2(r.position.x, (size.y - off.get_height()) / 2.0)).round())
			return
		var frac = float(value) / float(max(1, max_value))
		if fill != null and frac > 0.0:
			draw_texture_rect_region(fill, Rect2(Vector2(r.position.x, (size.y - fill.get_height()) / 2.0).round(),
				Vector2(round(r.size.x * frac), fill.get_height())), Rect2(Vector2.ZERO, Vector2(fill.get_width() * frac, fill.get_height())))
		if knob != null:
			draw_texture(knob, Vector2(round(r.position.x + r.size.x * frac - knob.get_width() / 2.0), round((size.y - knob.get_height()) / 2.0)))

	func _gui_input(ev: InputEvent) -> void:
		if not enabled:
			return
		var down = ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed
		var drag = ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if down or drag:
			var r = _inner()
			set_value(roundi(clampf((ev.position.x - r.position.x) / maxf(1.0, r.size.x), 0.0, 1.0) * max_value))
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_value(value + 1)
		elif ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_value(value - 1)


# Auswahl (SkinComboBox + SkinListBox): Feld mit Text, darunter beim Klick die Liste auf combo-expandbg (Mausrad rollt)
class SkinCombo extends Control:
	signal picked(text: String)
	var normal: Texture2D
	var hover: Texture2D
	var down: Texture2D
	var list_bg: Texture2D
	var font: Font
	var font_size = 13
	var color = Color.WHITE
	var hover_color = Color.WHITE
	var item_color = Color.WHITE
	var item_hover = Color.WHITE
	var sel_bg = Color8(132, 122, 105)
	var hover_bg = Color8(173, 162, 151)
	var items = PackedStringArray()
	var text = ""
	var _over = false
	var _list: Control

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func(): _over = true; queue_redraw())
		mouse_exited.connect(func(): _over = false; queue_redraw())

	func _draw() -> void:
		var t = hover if _over else normal
		if _list != null and _list.visible:
			t = down
		if t != null:
			draw_texture(t, Vector2.ZERO)
		var tw = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var y = (size.y + font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
		draw_string(font, Vector2(round((size.x - 18.0 - tw) / 2.0), round(y)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size,
			hover_color if _over else color)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if _list != null and _list.visible:
				_list.visible = false
			else:
				open_list()
			queue_redraw()

	func open_list() -> void:
		if _list == null:
			_list = ComboList.new()
			_list.combo = self
			get_parent().add_child(_list)
		_list.position = position + Vector2(0, size.y - 2)
		_list.size = list_bg.get_size() if list_bg != null else Vector2(size.x, 110)
		_list.visible = true
		_list.queue_redraw()

	func pick(i: int) -> void:
		if i >= 0 and i < items.size():
			text = items[i]
			picked.emit(text)
		if _list != null:
			_list.visible = false
		queue_redraw()


class ComboList extends Control:
	var combo
	var first = 0
	var _hover = -1

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _rows() -> int:
		return maxi(1, int((size.y - 6.0) / _row_h()))

	func _row_h() -> float:
		return combo.font_size + 5.0

	func _draw() -> void:
		if combo.list_bg != null:
			draw_texture(combo.list_bg, Vector2.ZERO)
		var h = _row_h()
		for r in _rows():
			var i = first + r
			if i >= combo.items.size():
				break
			var y = 3.0 + r * h
			var sel = combo.items[i] == combo.text
			if i == _hover or sel:
				draw_rect(Rect2(3, y, size.x - 6, h), combo.hover_bg if i == _hover else combo.sel_bg)
			var tw = combo.font.get_string_size(combo.items[i], HORIZONTAL_ALIGNMENT_LEFT, -1, combo.font_size).x
			draw_string(combo.font, Vector2(round((size.x - tw) / 2.0), round(y + h - 4.0)), combo.items[i],
				HORIZONTAL_ALIGNMENT_LEFT, -1, combo.font_size, combo.item_hover if i == _hover else combo.item_color)

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseMotion:
			var r = int((ev.position.y - 3.0) / _row_h())
			_hover = first + r if r >= 0 and r < _rows() and first + r < combo.items.size() else -1
			queue_redraw()
		elif ev is InputEventMouseButton and ev.pressed:
			match ev.button_index:
				MOUSE_BUTTON_WHEEL_UP:
					first = maxi(0, first - 1)
				MOUSE_BUTTON_WHEEL_DOWN:
					first = clampi(first + 1, 0, maxi(0, combo.items.size() - _rows()))
				MOUSE_BUTTON_LEFT:
					if _hover >= 0:
						combo.pick(_hover)
			queue_redraw()
