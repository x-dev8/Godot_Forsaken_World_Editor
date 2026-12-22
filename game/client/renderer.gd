extends RefCounted

# ====================================================
# Renderer des Clients (Bug-Fahrplan B28): "vulkan" = Forward+ über Vulkan (Vorgabe des Projekts), "opengl" = Kompatibilität
# über OpenGL 3. Godot wählt den Renderer beim Start; ein Wechsel startet das Programm neu mit
# --rendering-method / --rendering-driver (dieselben übrigen Argumente, ohne die Debug-Verbindung zum Editor).
#   switch_at_start(Einstellungen)  main.gd (Rolle Client): steht in den Einstellungen ein anderer Renderer als der laufende,
#                                   neu starten -> true (dann beendet sich dieses Programm). Nicht ohne Fenster, nicht wenn
#                                   die Kommandozeile den Renderer schon nennt bzw. ein anderer als die Projektvorgabe läuft
#                                   (Tests, eigene Wahl, Ausweichen) und nur einmal (--renderer-switched), falls der
#                                   gewünschte Renderer nicht startet.
# Die Argumente kommen aus /proc/self/cmdline: Godot nimmt seine eigenen Optionen (--path, --rendering-method, --headless ...)
# nicht in OS.get_cmdline_args auf (ohne /proc: get_cmdline_args und --path des Projekts).
#   relaunch(Renderer)              Einstellungsfenster "Jetzt neu starten"
#   kept_thread(Renderer, Einst.)   Render-Thread für remember aus einem Programm ohne Vulkan (Patcher mit OpenGL): behalten,
#                                   wenn er schon festgehalten ist - sonst startete das Spiel nach jedem OK im Patcher einmal
#                                   ohne ihn, mit halber Bildrate (Spieler 2026-12-21)
#   remember(Renderer, Thread)      Wahl für die nächsten Starts festhalten (Performance-Fahrplan 3, L2): "opengl" schreibt
#                                   user://renderer_override.cfg (project.godot application/config/project_settings_override),
#                                   Godot startet dann gleich mit OpenGL, ohne Vulkan-Versuch und ohne Neustart; "vulkan"
#                                   löscht die Datei - oder schreibt mit Thread = true nur den Render-Thread hinein (THREAD_KEY,
#                                   Performance-Fahrplan 4 H1). main.gd bei jedem Start (Einstellung renderer, thread_wanted),
#                                   das Einstellungsfenster beim Speichern, vulkan_guard.gd beim Ausweichen.
# Render-Thread (H1): Godots thread_model "Separate" verdoppelt unter Vulkan die Bildrate (A4). Er gilt nur im exportierten
# Spiel (Merkmal "template" am Schlüssel) und erst ab dem Start NACH einem, der Vulkan wirklich lief (thread_wanted): Godots
# eigene Ausweiche auf OpenGL beim ersten Start bleibt so ohne ihn - unter OpenGL stürzt Godot 4.7 mit ihm ab, sobald das
# Spiel einen Prozess startet (A4). Darum auch beim Neustart mit OpenGL ausdrücklich --render-thread safe. Abschalten:
# Einstellung render_thread = false (wirkt ab dem nächsten Start) oder einmalig godot --render-thread safe.
#   apply_vsync(an)                 V-Sync (Einstellung vsync): main.gd beim Start, das Kästchen im Einstellungsfenster sofort
#   apply_fps_limit(fps)            Obergrenze der Bilder je Sekunde (Einstellung fps_limit, 0 = Aus), ebenso; mit V-Sync gilt
#                                   die kleinere der beiden Grenzen
# ====================================================

const Settings = preload("res://game/common/settings.gd")
const MODES = {"vulkan": ["forward_plus", "vulkan"], "opengl": ["gl_compatibility", "opengl3"]}
const SWITCHED = "--renderer-switched"
# Argumente, die nicht in den neuen Start gehören (mit ihrem Wert): Renderer, Render-Thread und die Verbindung zum Editor (Lauf
# aus dem Editor)
const DROP_WITH_VALUE = ["--rendering-method", "--rendering-driver", "--render-thread", "--remote-debug", "--editor-pid",
	"--breakpoints"]
const OVERRIDE = "user://renderer_override.cfg" # muss zu application/config/project_settings_override in project.godot passen
const THREAD_KEY = "driver/threads/thread_model.template" # Abschnitt "rendering"; 2 = Separate, nur im exportierten Spiel
const THREAD_SEPARATE = 2


static var _start_max_fps = Engine.max_fps # Regler auf Aus: 0 bzw. was --max-fps vorgibt (Tests)


# V-Sync an: höchstens so viele Bilder je Sekunde wie der Bildschirm zeigt (60-Hz-Bildschirm: 60 FPS, ein Bild knapp über
# 16,7 ms: 30 FPS); aus: so viele wie möglich. Ohne Fenster nichts.
static func apply_vsync(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)

# Obergrenze der Bilder je Sekunde, 0 oder ein unbekannter Wert = Aus: hält die Grafikkarte kühl, ohne das Warten auf den
# Bildschirm (V-Sync). Ohne Fenster nichts: Server und Bots setzen Engine.max_fps selbst (main.gd).
static func apply_fps_limit(fps: int) -> void:
	if DisplayServer.get_name() == "headless":
		return
	Engine.max_fps = fps if fps > 0 and fps in Settings.FPS_LIMITS else _start_max_fps

# Fenster beim Start (Einstellungen windowed / resolution, gesetzt im Patcher): Größe "BxH" mittig auf dem Bildschirm, ohne
# "Im Fenster" Vollbild. Leere bzw. ungültige Größe = so lassen.
static func apply_window(windowed: bool, resolution: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var p = resolution.to_lower().split("x")
	if p.size() == 2 and p[0].strip_edges().is_valid_int() and p[1].strip_edges().is_valid_int():
		var s = Vector2i(int(p[0]), int(p[1]))
		if s.x >= 320 and s.y >= 240:
			var screen = DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
			DisplayServer.window_set_size(s)
			DisplayServer.window_set_position(screen.position + (screen.size - s) / 2)
	if not windowed:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

static func vsync_on() -> bool:
	return DisplayServer.window_get_vsync_mode() != DisplayServer.VSYNC_DISABLED

# Renderer (und unter Vulkan den Render-Thread) für die nächsten Starts festhalten (siehe oben); schreibt nur bei einer Änderung
static func remember(target: String, render_thread: bool = false) -> void:
	var want = override_values(target, render_thread)
	if want.is_empty():
		if FileAccess.file_exists(OVERRIDE):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(OVERRIDE))
		return
	var cfg = ConfigFile.new()
	if cfg.load(OVERRIDE) == OK and _values(cfg) == want:
		return
	cfg = ConfigFile.new()
	for k in want:
		cfg.set_value("rendering", k, want[k])
	cfg.save(OVERRIDE)

# Inhalt von OVERRIDE (Abschnitt "rendering") für Renderer und Render-Thread; {} = keine Datei
static func override_values(target: String, render_thread: bool) -> Dictionary:
	if target == "opengl":
		return {"renderer/rendering_method": MODES["opengl"][0]} # OpenGL immer ohne Render-Thread
	if render_thread:
		return {THREAD_KEY: THREAD_SEPARATE}
	return {}

static func _values(cfg: ConfigFile) -> Dictionary:
	var out = {}
	if cfg.has_section("rendering"):
		for k in cfg.get_section_keys("rendering"):
			out[k] = cfg.get_value("rendering", k)
	return out

# Render-Thread für die nächsten Starts? Nur im exportierten Spiel, wenn Vulkan gewünscht ist und gerade wirklich läuft (nicht
# Godots Ausweiche auf OpenGL), mit Fenster und Einstellung render_thread
static func thread_wanted(wanted: String, setting: bool) -> bool:
	return setting and OS.has_feature("template") and wanted == "vulkan" and current() == "vulkan" \
		and DisplayServer.get_name() != "headless"

# Läuft das Zeichnen gerade in einem eigenen Thread? (Hauptthread ist dann nicht der Render-Thread)
static func render_thread_on() -> bool:
	return not RenderingServer.is_on_render_thread()

# Render-Thread schon festgehalten (das Spiel lief hier mit Vulkan, H1)?
static func thread_remembered() -> bool:
	var cfg = ConfigFile.new()
	return cfg.load(OVERRIDE) == OK and int(cfg.get_value("rendering", THREAD_KEY, 0)) == THREAD_SEPARATE

static func kept_thread(wanted: String, setting: bool) -> bool:
	return setting and wanted == "vulkan" and thread_remembered()

static func remembered() -> String:
	var cfg = ConfigFile.new()
	if cfg.load(OVERRIDE) == OK and cfg.get_value("rendering", "renderer/rendering_method", "") == MODES["opengl"][0]:
		return "opengl"
	return "vulkan"

static func current() -> String:
	return "opengl" if RenderingServer.get_current_rendering_method() == "gl_compatibility" else "vulkan"

static func explicit(args: PackedStringArray) -> bool:
	for a in args:
		if a == "--rendering-method" or a == "--rendering-driver" or a.begins_with("--rendering-method=") or a.begins_with("--rendering-driver="):
			return true
	return false

# Argumente für den Neustart mit dem Renderer target (engine: OS.get_cmdline_args(), user: OS.get_cmdline_user_args())
static func restart_args(target: String, engine: PackedStringArray, user: PackedStringArray) -> PackedStringArray:
	var out = PackedStringArray()
	var skip = false
	for a in engine:
		if skip:
			skip = false
			continue
		if a in DROP_WITH_VALUE:
			skip = true
			continue
		if DROP_WITH_VALUE.any(func(d): return a.begins_with(d + "=")):
			continue
		out.append(a)
	var m: Array = MODES.get(target, MODES["vulkan"])
	out.append_array(["--rendering-method", m[0], "--rendering-driver", m[1]])
	if target == "opengl":
		out.append_array(["--render-thread", "safe"]) # OpenGL nie mit Render-Thread (siehe oben)
	out.append("--")
	for a in user:
		if a != SWITCHED:
			out.append(a)
	out.append(SWITCHED)
	return out

static func relaunch(target: String) -> int:
	var a = process_args()
	var engine: PackedStringArray = a[0]
	# ohne /proc fehlt --path (Godot wechselt nur ins Projektverzeichnis): im Entwicklungslauf ausdrücklich mitgeben,
	# das exportierte Programm findet seine .pck selbst
	if not OS.has_feature("template") and not "--path" in engine:
		engine = PackedStringArray(["--path", ProjectSettings.globalize_path("res://")]) + engine
	return OS.create_process(OS.get_executable_path(), restart_args(target, engine, a[1]))

static func switch_at_start(wanted: String) -> bool:
	if RenderingServer.get_current_rendering_method() != str(ProjectSettings.get_setting("rendering/renderer/rendering_method", "")):
		return false # Kommandozeile, override.cfg oder Ausweichen haben schon gewählt
	var a = process_args()
	if not should_switch(wanted, current(), DisplayServer.get_name(), a[0], a[1]):
		return false
	return relaunch(wanted) > 0

# [Argumente vor "--", danach] des laufenden Programms (ohne den Programmpfad)
static func process_args() -> Array:
	var f = FileAccess.open("/proc/self/cmdline", FileAccess.READ)
	if f == null:
		return [OS.get_cmdline_args(), OS.get_cmdline_user_args()]
	var parts = PackedStringArray()
	var cur = PackedByteArray()
	for b in f.get_buffer(1 << 16): # durch Null-Bytes getrennt
		if b == 0:
			parts.append(cur.get_string_from_utf8())
			cur = PackedByteArray()
		else:
			cur.append(b)
	if not cur.is_empty():
		parts.append(cur.get_string_from_utf8())
	if parts.size() > 0:
		parts.remove_at(0)
	var cut = parts.find("--")
	if cut < 0:
		return [parts, PackedStringArray()]
	return [parts.slice(0, cut), parts.slice(cut + 1)]

# Entscheidung ohne Nebenwirkung (Tests): gewünscht, laufend, Name des DisplayServers, Argumente
static func should_switch(wanted: String, running: String, display: String, engine: PackedStringArray, user: PackedStringArray) -> bool:
	if display == "headless" or explicit(engine) or SWITCHED in user:
		return false
	return MODES.has(wanted) and wanted != running
