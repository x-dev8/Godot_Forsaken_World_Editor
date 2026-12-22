extends SceneTree

# ====================================================
# Hänger in Godot beim Löschen frischer Materialien (godotengine/godot #125309, PWE-Manager/MAP/angelica_material_guard.gd):
# drei Threads legen Materialien an (wie die Kachel-Lader), der Hauptthread legt je 20 an und gibt sie sofort wieder frei
# (wie eine Kachel, deren GFX-Knoten durch native ersetzt werden). Mit dem Schutz läuft das durch, ohne hängt Godot nach
# 1 - 2 s in einer Endlosschleife. Jeder Thread braucht seinen eigenen Shader: die Sperre eines gemeinsamen Shaders brächte
# die Threads in Takt und der Fehler käme nie.
#   godot --path <Projekt> --rendering-method forward_plus --rendering-driver vulkan -s res://game/tests/material_race.gd
#     -- [--ohne] (ohne Schutz: soll hängen) [--s=20] (Dauer)
# Das ist nur der nackte Fehler und der einfache Schutz (flush); den Kachel-Lader mit echten Maps prüft tile_stress.gd.
# Bei einem Hänger beendet ein Wächter den Prozess (Exit-Code nicht 0), die Ausgabe trotzdem begrenzen: | head -c 5000000
# ====================================================

const Guard = preload("res://addons/PWE-Manager/MAP/angelica_material_guard.gd")
const BATCH = 20
const PER_FRAME = 1500 # so viele legen die Threads je Bild höchstens an
const HANG_MS = 8000 # so lange kein Bild = Hänger

var _stop = false
var _lock = Mutex.new()
var _made: Array = []
var _count = 0
var _beat = 0


func _initialize() -> void:
	_run.call_deferred()

func _shader(k: int) -> Shader:
	var s = Shader.new()
	s.code = "shader_type spatial;\nuniform vec4 c;\nvoid fragment() { ALBEDO = c.rgb * %d.0; }" % (k + 1)
	s.get_rid()
	return s

func _material(shader: Shader) -> ShaderMaterial:
	var m = ShaderMaterial.new()
	m.shader = shader
	m.get_rid()
	return m

func _loader(shader: Shader) -> void:
	while not _stop:
		if _count > PER_FRAME:
			OS.delay_usec(200)
			continue
		var l = []
		for i in BATCH:
			l.append(_material(shader))
		_lock.lock()
		_made.append(l)
		_count += BATCH
		l = []
		_lock.unlock()
		OS.delay_usec(150)

func _watch() -> void:
	while not _stop:
		OS.delay_msec(200)
		if Time.get_ticks_msec() - _beat > HANG_MS:
			print("FEHLER Hänger: seit %d ms kein Bild" % HANG_MS)
			OS.kill(OS.get_process_id())

func _run() -> void:
	var args = OS.get_cmdline_user_args()
	var guarded = not "--ohne" in args
	var secs = 20.0
	for a in args:
		if a.begins_with("--s="):
			secs = float(a.get_slice("=", 1))
	if not Guard.needed():
		print("OK    kein Vulkan: hier nicht möglich")
		quit()
		return
	root.add_child(Camera3D.new())
	_beat = Time.get_ticks_msec()
	var threads = []
	for i in 3:
		var t = Thread.new()
		t.start(_loader.bind(_shader(i + 1)))
		threads.append(t)
	var w = Thread.new()
	w.start(_watch)
	threads.append(w)
	var shader = _shader(0)
	var end = Time.get_ticks_msec() + int(secs * 1000.0)
	var old = []
	var total = 0
	var freed = 0
	while Time.get_ticks_msec() < end:
		var e = Time.get_ticks_usec() + 12000
		while Time.get_ticks_usec() < e:
			var own = []
			for i in BATCH:
				own.append(_material(shader))
			if guarded:
				Guard.flush()
			while not own.is_empty():
				own.pop_back() # vom Ende der Liste her
			freed += BATCH
		await process_frame
		await process_frame
		_beat = Time.get_ticks_msec()
		_lock.lock()
		total += _count
		_count = 0
		old.append(_made)
		_made = []
		_lock.unlock()
		if old.size() > 3:
			old.pop_front() # längst gezeichnet
	_stop = true
	for t in threads:
		t.wait_to_finish()
	print("OK    Materialien: %d in Threads angelegt, %d frische sofort gelöscht, kein Hänger (Schutz %s)" % [total, freed,
		"an" if guarded else "aus"])
	quit()
