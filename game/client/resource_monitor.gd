extends CanvasLayer

# ====================================================
# Ressourcenmonitor des Clients (Einstellung resmon, Fenster Einstellungen unter "Grafik:"): oben links eine Zeile
#   VRAM  Grafikspeicher, den Godot belegt (Texturen, Puffer: RenderingServer video_mem_used)
#   RAM   Arbeitsspeicher des Prozesses (Linux: VmRSS aus /proc/self/status, sonst Godots statischer Speicher)
#   CPU   Rechenzeit des Prozesses über alle Kerne (Linux: /proc/self/stat, 100 Takte je s), sonst -
#   GPU   Auslastung der Grafikkarte (AMD unter Linux: gpu_busy_percent der DRM-Karte), sonst GPU-Zeit je Bild / Bildzeit
#   FPS   Bilder je Sekunde
# Ausführlich (DETAIL_KEY = F11 schaltet, Einstellung resmon_detail; Performance-Fahrplan P7 K) - fünf Zeilen mehr:
#   Bild     Mittel der letzten UPDATE_SEC und längstes Bild der letzten WINDOW_SEC (selbst gemessen zwischen zwei Bildern);
#            Hauptthread im Mittel: Takt (Skripte) / Physik / Zeichnen / Rest (frame_split.gd, Performance-Fahrplan 4 A1;
#            mit Render-Thread steht "(Render-Thread)" dabei: Zeichnen ist dann nur das Übergeben, H1),
#            dazu Zeichnen CPU / GPU des Bildes (viewport_get_measured_render_time_*)
#   Szene    Draw-Calls, Objekte, Dreiecke im Bild
#   Speicher Texturen / Puffer auf der Grafikkarte, Godots statischer Speicher; Effekte: GFX-Köpfe im Baum und wie viele davon
#            je Bild takten (gfx_data_node.gd, die übrigen schlafen im Freilauf); Kopien an Partikeln: Treiber auf der GPU /
#            CPU je Bild (gfx_dummy_particles.gd); Animationen: Figuren mit AnimationPlayer im Bild / alle (anim_view.gd: nur
#            diese laufen, dann jedes Bild); GPU-Figuren (angelica_gpu_anim.gd, W5), ihre Modell-Typen und deren Knochen-Texturen;
#            native Effekte (Effekt-Manager, Runtime/fw_gfx_slot.gd manager): laufend, im letzten Bild gerechnet (die übrigen
#            liegen außerhalb des Bildes, G2) und Lichter an (G8a)
#   Knoten   gesamt (im Baum), mit Skript, davon mit _process / _physics_process an, ein- / ausgehängt je Sekunde
#            (node_census.gd, Performance-Fahrplan 4 A1: was die alte Technik - Knoten mit GDScript - kostet)
#   Skripte  die Skript-Dateien mit den meisten taktenden Knoten: Name Anzahl (takten)
#   Diagramm die Bildzeiten der letzten 20 s mit den Ausreißern und woran der größte lag (frame_graph.gd)
# Die Zähler laufen nur, solange die ausführliche Anzeige an ist (Kosten: ein Skript-Aufruf je ein- / ausgehängtem Knoten,
# 400 Prüfungen je Bild).
# Die ausführlichen Zeilen stehen in einem eigenen Kasten unter dem Figurenfeld (DETAIL_POS), damit Name und Balken der
# eigenen Figur frei bleiben. Ausführlich zeigt den Monitor auch, wenn resmon aus ist. main.gd legt ihn für den Client an; das Einstellungsfenster schaltet
# die kurze Zeile mit show_monitor (Vorschau, Übernehmen, Verwerfen). Die Dateien unter /proc und /sys melden die Größe 0 -
# darum zeilenweise lesen (get_as_text liefert "").
# ====================================================

const Settings = preload("res://game/common/settings.gd")
const AnimView = preload("anim_view.gd")
const GpuAnim = preload("res://addons/PWE-Manager/ECM/angelica_gpu_anim.gd") # Figuren-Animation auf der GPU (W5)
const GFX_HEADER = "res://addons/PWE-Manager/GFX/gfx_data_node.gd"
const GFX_DUMMIES = "res://addons/PWE-Manager/GFX/gfx_dummy_particles.gd"
const GFX_SLOT = "res://addons/PWE-Manager/Runtime/fw_gfx_slot.gd" # static manager: Effekt-Manager der Welt
const NodeCensus = preload("node_census.gd")
const Renderer = preload("renderer.gd")
const FrameSplit = preload("frame_split.gd")
const FrameGraph = preload("frame_graph.gd")
const TOP_SCRIPTS = 4 # Skript-Dateien in der letzten Zeile
const UPDATE_SEC = 0.5
const WINDOW_SEC = 1.0 # längstes Bild über diese Zeit
const CLK_TCK = 100.0 # Takte je Sekunde in /proc/self/stat (Linux-Standard)
const DETAIL_KEY = KEY_F11
const SEP = "  ·  "
const DETAIL_POS = Vector2(8, 172) # unter dem Figurenfeld oben links (Win_CharHead)

static var instance = null

var _panel: PanelContainer
var _label: Label
var _dpanel: PanelContainer # ausführliche Zeilen
var _dlabel: Label
var _glabel: Label # Zeile über dem Diagramm
var _graph: FrameGraph
var _t = 0.0
var _cpu_ticks = -1.0
var _cpu_at = 0
var _gpu_file = "" # /sys/class/drm/cardN/device/gpu_busy_percent oder ""
var _measuring = false
# Was lange dauert, liest ein Hintergrund-Auftrag (_ask): gpu_busy_percent kostet bis 5 ms (der Kernel fragt die Karte), die
# Zeichenzeiten warten auf den Render-Thread - auf dem Hauptthread machte die Anzeige sonst jede Sekunde selbst einen Ruckler
var _slow = {} # letztes Ergebnis: gpu (Text), cpu_ms, gpu_ms (Zeichnen)
var _slow_next = {}
var _slow_task = -1 # Auftrag im WorkerThreadPool (-1 = keiner; liest nur Zahlen, lädt keine Ressourcen)
var _resmon = false # kurze Zeile (Einstellung resmon)
var _detail = false # ausführlich (Einstellung resmon_detail)
var _frames: Array = [] # [Zeitpunkt µs, Bildzeit ms] der letzten WINDOW_SEC
var _last_us = 0
var _header = null # gfx_data_node.gd (Zähler), null ohne PWE-Manager
var _slot = null # fw_gfx_slot.gd (Effekt-Manager der Welt), null ohne PWE-Manager
var _dummies = null # gfx_dummy_particles.gd
var _counts = {} # Zählerstände beim letzten Aktualisieren
var _count_frames = 0 # Bilder seit dem letzten Aktualisieren
var _census = NodeCensus.new() # Knoten / Skripte (nur ausführlich)
var _split = FrameSplit.new() # Hauptthread je Bild (nur ausführlich)
var _census_at = [0, 0, 0] # [Zeit µs, eingehängt, ausgehängt] beim letzten Aktualisieren


# An / aus (Einstellung resmon); ohne Monitor (Server, Tests ohne Client) nichts
static func show_monitor(on: bool) -> void:
	if instance != null and is_instance_valid(instance):
		instance._resmon = on
		instance._apply()

static func shown() -> bool:
	return instance != null and is_instance_valid(instance) and instance.visible

# Ausführliche Anzeige an / aus (F11; gespeichert als resmon_detail)
static func set_detail(on: bool) -> void:
	if instance != null and is_instance_valid(instance):
		instance._set_detail(on)

static func detail() -> bool:
	return instance != null and is_instance_valid(instance) and instance._detail

# Letzter Text (Test): die Zeile, ausführlich mit den Zeilen darunter
static func text() -> String:
	if instance == null or not is_instance_valid(instance):
		return ""
	return instance._label.text + ("\n" + instance._dlabel.text if instance._dpanel.visible and instance._dlabel.text != "" else "")

static func graph() -> FrameGraph:
	return instance._graph if detail() else null

func _init() -> void:
	layer = 120 # über HUD und Fenstern
	var a = _box(Vector2(8, 6))
	_panel = a[0]
	_label = a[1]
	var b = _box(DETAIL_POS)
	_dpanel = b[0]
	_dlabel = b[1]
	var col = VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dpanel.remove_child(_dlabel)
	_dpanel.add_child(col)
	col.add_child(_dlabel)
	_glabel = _dlabel.duplicate()
	col.add_child(_glabel)
	_graph = FrameGraph.new()
	col.add_child(_graph)
	_dpanel.visible = false

# Halbdurchsichtiger Kasten mit einer Beschriftung an pos -> [PanelContainer, Label]
func _box(pos: Vector2) -> Array:
	var panel = PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = pos
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.45)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	panel.add_theme_stylebox_override("panel", sb)
	var label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	panel.add_child(label)
	add_child(panel)
	return [panel, label]

func _ready() -> void:
	instance = self
	for c in ["card0", "card1", "card2", "card3"]:
		var p = "/sys/class/drm/%s/device/gpu_busy_percent" % c
		if _read(p) != "":
			_gpu_file = p
			break
	if ResourceLoader.exists(GFX_HEADER):
		_header = load(GFX_HEADER)
	if ResourceLoader.exists(GFX_DUMMIES):
		_dummies = load(GFX_DUMMIES)
	if ResourceLoader.exists(GFX_SLOT):
		_slot = load(GFX_SLOT)
	var s = Settings.new("client")
	_resmon = bool(s.value("resmon"))
	_detail = bool(s.value("resmon_detail"))
	_apply()

# Auftrag abholen, sobald er fertig ist (wait: warten), und den nächsten geben
func _ask(again: bool, wait: bool = false) -> void:
	if _slow_task >= 0:
		if not wait and not WorkerThreadPool.is_task_completed(_slow_task):
			return
		WorkerThreadPool.wait_for_task_completion(_slow_task)
		_slow_task = -1
		_slow = _slow_next
	if again:
		_slow_next = {}
		var vp = get_viewport().get_viewport_rid() if _measuring else RID()
		# ohne Render-Thread beantwortet der Hauptthread die Fragen an den RenderingServer: hier kosten sie nichts, und der
		# Auftrag darf sie nicht stellen (beim Beenden warteten beide aufeinander)
		var threaded = Renderer.render_thread_on()
		if not threaded:
			_draw_times(_slow_next, vp)
		_slow_task = WorkerThreadPool.add_task(_read_slow.bind(_slow_next, _gpu_file, vp if threaded else RID()), false, "Leistungsanzeige")

static func _read_slow(out: Dictionary, gpu_file: String, vp: RID) -> void:
	if gpu_file != "":
		out["gpu"] = _read(gpu_file).strip_edges()
	_draw_times(out, vp)

static func _draw_times(out: Dictionary, vp: RID) -> void:
	if vp.is_valid():
		out["cpu_ms"] = RenderingServer.viewport_get_measured_render_time_cpu(vp)
		out["gpu_ms"] = RenderingServer.viewport_get_measured_render_time_gpu(vp)

func _exit_tree() -> void:
	_ask(false, true)
	_census.stop()
	_split.stop()
	if instance == self:
		instance = null

func _input(event: InputEvent) -> void:
	var k = event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == DETAIL_KEY:
		_set_detail(not _detail)
		get_viewport().set_input_as_handled()

func _set_detail(on: bool) -> void:
	_detail = on
	var s = Settings.new("client")
	s.set_value("resmon_detail", on)
	s.save()
	_apply()

# Sichtbar mit resmon oder ausführlich; beim Einschalten Vergleichswerte nehmen, die erste Zeile kommt nach UPDATE_SEC / 2
func _apply() -> void:
	var on = _resmon or _detail
	var was = visible
	visible = on
	set_process(on)
	_dpanel.visible = _detail
	if not _detail:
		_dlabel.text = ""
		_glabel.text = ""
		_census.stop()
		_split.stop()
	elif is_inside_tree() and not _census.running():
		_census.start(get_tree())
		_split.start(get_tree())
		_graph.clear()
		_census_at = [Time.get_ticks_usec(), _census.added, _census.removed]
	if not on:
		return
	if not was or _label.text == "":
		_cpu_ticks = -1.0
		_cpu() # Vergleichswert, die erste Zeile zeigt dann schon die CPU
		_label.text = "…"
		_t = UPDATE_SEC * 0.5
		_frames.clear()
		_last_us = 0
		_take_counts()
	if (_gpu_file == "" or _detail) and not _measuring:
		# Zeichenzeit je Bild messen (GPU-Anteil ohne gpu_busy_percent, ausführlich auch CPU)
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
		_measuring = true
	if visible:
		_ask(true)

func _process(delta: float) -> void:
	var now = Time.get_ticks_usec()
	if _last_us > 0:
		_frames.append([now, (now - _last_us) / 1000.0])
		if _detail and _split.last[0] > 0.0:
			_graph.push(now, _split.last[0], _split.last) # Bildzeit und Aufteilung desselben Bildes
	_last_us = now
	while not _frames.is_empty() and now - int(_frames[0][0]) > int(WINDOW_SEC * 1000000.0):
		_frames.pop_front()
	_count_frames += 1
	if _detail:
		_census.step()
	_t += delta
	if _t < UPDATE_SEC:
		return
	_t = 0.0
	_ask(true)
	var vram = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
	var line = "VRAM %s%sRAM %s%sCPU %s%sGPU %s%s%d FPS" % [_bytes(vram), SEP, _bytes(_rss()), SEP, _cpu(), SEP, _gpu(), SEP,
		int(Engine.get_frames_per_second())]
	_label.text = line
	if _detail:
		_dlabel.text = _detail_text(now)
		_glabel.text = _graph.summary(now)
	_take_counts()

# Drei Zeilen der ausführlichen Anzeige
func _detail_text(now: int) -> String:
	var sum = 0.0
	var n = 0
	var longest = 0.0
	for f in _frames:
		longest = maxf(longest, float(f[1]))
		if now - int(f[0]) <= int(UPDATE_SEC * 1000000.0):
			sum += float(f[1])
			n += 1
	var sp = _split.take()
	var l1 = "Bild Ø %s ms, längstes %s ms%sTakt %s%sPhysik %s%sZeichnen %s%s%sRest %s ms%sZeichnen CPU %s / GPU %s ms" % [
		_num(sum / maxf(1.0, n), 1), _num(longest, 1), SEP, _num(sp["process"], 1), SEP, _num(sp["physics"], 1), SEP,
		_num(sp["draw"], 1), " (Render-Thread)" if Renderer.render_thread_on() else "", SEP, _num(sp["rest"], 1), SEP,
		_num(_slow.get("cpu_ms", 0.0), 1), _num(_slow.get("gpu_ms", 0.0), 1)]
	var l2 = "Draw-Calls %s%sObjekte %s%sDreiecke %s M" % [
		_int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), SEP,
		_int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)), SEP,
		_num(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000000.0, 2)]
	var frames = maxf(1.0, _count_frames)
	var c = _counters()
	var l3 = "Texturen %s%sPuffer %s%sGodot statisch %s" % [
		_bytes(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED)), SEP,
		_bytes(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)), SEP,
		_bytes(int(Performance.get_monitor(Performance.MEMORY_STATIC)))]
	if c.has("alive"):
		l3 += "%sEffekte %s (Takt %s je Bild)" % [SEP, _int(c["alive"]), _num((c["ticked"] - _counts.get("ticked", 0)) / frames, 0)]
	if c.has("gpu"):
		l3 += "%sKopien GPU %s / CPU %s" % [SEP, _num((c["gpu"] - _counts.get("gpu", 0)) / frames, 0), _num((c["cpu"] - _counts.get("cpu", 0)) / frames, 0)]
	var av = AnimView.count(get_tree())
	l3 += "%sAnimationen im Bild %s von %s" % [SEP, _int(av[1]), _int(av[0])]
	var ga = GpuAnim.stats()
	l3 += "%sGPU-Figuren %s (%s Typen, %s)" % [SEP, _int(ga["figures"]), _int(ga["banks"]), _bytes(ga["vram"])]
	var fx = _slot.manager if _slot != null else null
	if fx != null and is_instance_valid(fx) and fx.has_method("cull_stats"):
		l3 += "%sNative Effekte %s (gerechnet %s, Lichter an %s)" % [SEP, _int(fx.live_count()), _int(fx.cull_stats()[1]),
			_int(fx.light_count()[0])]
	return l1 + "\n" + l2 + "\n" + l3 + "\n" + _census_text(now)

# Zwei Zeilen der Knoten- und Skript-Zähler (node_census.gd)
static func census_lines(cen, sec: float, d_added: int, d_removed: int) -> String:
	var l4 = "Knoten %s (im Baum %s)%smit Skript %s%stakten %s%sPhysik %s%seingehängt %s/s%sausgehängt %s/s" % [
		_int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), _int(cen.in_tree), SEP, _int(cen.scripted()), SEP,
		_int(cen.processing) if cen.passes > 0 else "…", SEP, _int(cen.physics) if cen.passes > 0 else "…", SEP,
		_int(d_added / maxf(0.001, sec)), SEP, _int(d_removed / maxf(0.001, sec))]
	var parts: Array = []
	for r in cen.top(TOP_SCRIPTS):
		parts.append("%s %s (%s)" % [r[0], _int(r[1]), _int(r[2])])
	var l5 = "Skripte: " + (SEP.join(parts) if not parts.is_empty() else "… (zählt)")
	return l4 + "\n" + l5

func _census_text(now: int) -> String:
	var sec = (now - int(_census_at[0])) / 1000000.0
	var out = census_lines(_census, sec, _census.added - int(_census_at[1]), _census.removed - int(_census_at[2]))
	_census_at = [now, _census.added, _census.removed]
	return out

# Zählerstände der Effekte und Kopien (laufen hoch; je Bild = Zuwachs / Bilder seit dem letzten Mal)
func _counters() -> Dictionary:
	var c = {}
	if _header != null:
		c["alive"] = _header.alive
		c["ticked"] = _header.ticked
	if _dummies != null:
		c["gpu"] = _dummies.gpu_ticks
		c["cpu"] = _dummies.cpu_ticks
	return c

func _take_counts() -> void:
	_counts = _counters()
	_count_frames = 0

# Arbeitsspeicher des Prozesses in Bytes
func _rss() -> int:
	for line in _read("/proc/self/status").split("\n"):
		if line.begins_with("VmRSS:"):
			return int(line.substr(6).strip_edges().split(" ")[0]) * 1024
	return OS.get_static_memory_usage()

# Rechenzeit des Prozesses seit dem letzten Aufruf, in % aller Kerne
func _cpu() -> String:
	var stat = _read("/proc/self/stat")
	var close = stat.rfind(")")
	if close < 0:
		return "-"
	var f = stat.substr(close + 2).split(" ")
	if f.size() < 13:
		return "-"
	var ticks = float(f[11]) + float(f[12]) # utime + stime (Felder 14 / 15)
	var now = Time.get_ticks_usec()
	var out = "-"
	if _cpu_ticks >= 0.0 and now > _cpu_at:
		var sec = (now - _cpu_at) / 1000000.0
		out = "%d %%" % roundi((ticks - _cpu_ticks) / CLK_TCK / sec / maxf(1.0, OS.get_processor_count()) * 100.0)
	_cpu_ticks = ticks
	_cpu_at = now
	return out

# Auslastung der Grafikkarte in %
func _gpu() -> String:
	if _gpu_file != "":
		var v = str(_slow.get("gpu", ""))
		return (v + " %") if v.is_valid_int() else "-"
	var gpu_ms = float(_slow.get("gpu_ms", 0.0))
	var fps = Engine.get_frames_per_second()
	if gpu_ms <= 0.0 or fps <= 0.0:
		return "-"
	return "%d %%" % clampi(roundi(gpu_ms * fps / 10.0), 0, 100) # GPU-Zeit je Bild / Bildzeit

static func _bytes(b: int) -> String:
	if b >= 1024 * 1024 * 1024:
		return ("%.1f GB" % (b / 1073741824.0)).replace(".", ",")
	return "%s MB" % _int(b / 1048576.0)

# Zahl mit Dezimal-Komma
static func _num(v: float, digits: int) -> String:
	if digits <= 0:
		return _int(roundf(v))
	return (("%." + str(digits) + "f") % v).replace(".", ",")

# Ganze Zahl mit Tausender-Punkt (1.424)
static func _int(v: float) -> String:
	var s = str(int(roundf(v)))
	var neg = s.begins_with("-")
	if neg:
		s = s.substr(1)
	var out = ""
	while s.length() > 3:
		out = "." + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if neg else "") + s + out

# /proc und /sys melden die Größe 0: zeilenweise lesen
static func _read(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var out = ""
	while out.length() < 8192:
		var line = f.get_line()
		if f.eof_reached() and line == "":
			break
		out += line + "\n"
	return out
