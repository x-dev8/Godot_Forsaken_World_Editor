extends Node

# ====================================================
# Hänger-Protokoll (Performance-Fahrplan 4 S13): jedes Bild ab HITCH_MS in der Welt eine Zeile ins Log, mit dem, was in
# diesem Bild und dem davor geschah - für die Ladediagnose (Docs/Laptop-Ladediagnose.sh fasst die Zeilen zusammen):
#   Hänger: 1834 ms (Zeichnen 1700, Takt 120, Physik 4 ms) - Kacheln +1, Figuren-Typen +2, GFX geladen +3, Knoten +311,
#           Schatten 2 -> 0 | s31 (123, -45)
# Zeichnen groß = Grafik / unter OpenGL Shader übersetzen (neue Materialien, Lichter, Schatten-Art); Takt groß = Skripte,
# unter OpenGL auch das Einhängen der Kacheln im Hauptthread. Die Zähler meldet world_screen.gd (note_event), dazu die
# Zahl der Knoten (Performance OBJECT_NODE_COUNT) und neu gebaute Angriffs-GFX (attack_fx.gd built). Im Ladebildschirm
# nichts (dort messen die Ladeschritte). Beim Verlassen der Welt eine Summe.
# Unter OpenGL dazu der Shader-Cache (shader_cache.gd, S15): "Shader übersetzt", wenn seit dem letzten Hänger eine Cache-Datei
# neu geschrieben wurde (Godot schreibt jedes neu übersetzte Programm sofort), und am Ende die Zahl der in dieser Sitzung neu
# übersetzten Programme - nach der Grafik-Vorbereitung im Patcher sollte sie 0 sein.
# ====================================================

const FrameSplit = preload("frame_split.gd")
const ShaderCache = preload("shader_cache.gd")
const HITCH_MS = 250.0

var world # world_screen.gd
var count = 0
var total_ms = 0.0
var worst_ms = 0.0
var _split
var _last = 0
var _nodes = 0
var _gfx_built = 0
var gl = false
var programs_start = -1 # Programme im Shader-Cache beim Betreten (nur OpenGL)
var _cache_mark = 0 # jüngste Cache-Datei beim letzten Blick
var _prev = {} # Ereignisse des vorigen Bilds: ein Hänger wird erst im Bild danach gemessen (Zeichnen nach den Skripten), was
				# vor diesem Knoten im Hänger-Bild geschah (z.B. nach await process_frame), lag beim letzten Blick schon vor


func _ready() -> void:
	process_priority = -1000 # vor den übrigen _process: die Bildzeit misst von Bild zu Bild
	_split = FrameSplit.new()
	_split.start(get_tree())
	_last = Time.get_ticks_usec()
	_nodes = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	gl = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	if gl:
		programs_start = ShaderCache.count(ShaderCache.programs())
		_cache_mark = ShaderCache.newest()

func _exit_tree() -> void:
	if _split != null:
		_split.stop()
	if count > 0:
		print("Hänger insgesamt: %d ab %.0f ms, zusammen %.1f s, längster %.0f ms" % [count, HITCH_MS, total_ms / 1000.0, worst_ms])
	if gl and programs_start >= 0:
		var now = ShaderCache.count(ShaderCache.programs())
		print("Shader-Programme in dieser Sitzung neu übersetzt: %d (im Cache %d)" % [now - programs_start, now])

func _process(_delta: float) -> void:
	var now = Time.get_ticks_usec()
	var ms = (now - _last) / 1000.0
	_last = now
	var sp: Dictionary = _split.take()
	var nodes = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var d_nodes = nodes - _nodes
	_nodes = nodes
	var built = int(world.attack_fx.built) if world != null and world.attack_fx != null else 0
	var d_gfx = built - _gfx_built
	_gfx_built = built
	var now_ev: Dictionary = world.take_events() if world != null else {}
	var ev = _prev.duplicate()
	for k in now_ev:
		ev[k] = int(ev.get(k, 0)) + now_ev[k] if now_ev[k] is int and ev.get(k, 0) is int else now_ev[k]
	_prev = now_ev
	if ms < HITCH_MS or world == null or not world.ready_in_world:
		return
	count += 1
	total_ms += ms
	worst_ms = maxf(worst_ms, ms)
	var parts = PackedStringArray()
	for k in ev:
		parts.append("%s %s" % [k, str(ev[k])] if not ev[k] is int else "%s +%d" % [k, ev[k]])
	if d_gfx > 0:
		parts.append("GFX geladen +%d" % d_gfx)
	if d_nodes != 0:
		parts.append("Knoten %+d" % d_nodes)
	if gl:
		var t = ShaderCache.newest()
		if t > _cache_mark:
			parts.append("Shader übersetzt")
			_cache_mark = t
	var where = ""
	if world.player != null:
		var p: Vector3 = world.player.global_position
		where = " | %s (%.0f, %.0f)" % [world.map_name, p.x, p.z]
	print("Hänger: %.0f ms (Zeichnen %.0f, Takt %.0f, Physik %.0f ms) - %s%s" % [ms, float(sp.get("draw", 0.0)),
		float(sp.get("process", 0.0)), float(sp.get("physics", 0.0)), ", ".join(parts) if not parts.is_empty() else "nichts gemeldet", where])
