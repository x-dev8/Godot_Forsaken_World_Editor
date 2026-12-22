extends RefCounted

# ====================================================
# Hauptthread je Bild aufgeteilt (Performance-Fahrplan 4 A1): Zeitstempel an den Signalen, die Godot in jedem Bild der
# Reihe nach sendet (Main::iteration):
#   physics_frame (vor jedem Physik-Schritt) -> process_frame (vor den _process der Knoten) -> frame_pre_draw (vor dem
#   Zeichnen) -> frame_post_draw (nach dem Zeichnen) -> nächstes Bild
#   Physik   = process_frame - erstes physics_frame des Bildes (Physik-Takte der Skripte + Jolt; nicht in jedem Bild)
#   Takt     = frame_pre_draw - process_frame (alle _process, Signale, call_deferred, Animationen - die Skript-Last)
#   Zeichnen = frame_post_draw - frame_pre_draw (Zeichenaufrufe vorbereiten und abschicken, Warten auf die Grafikkarte)
#   Rest     = Bildzeit - Physik - Takt - Zeichnen (Eingaben, Fenster, Audio)
# Godots Performance TIME_PROCESS ist nur das Maximum der letzten Sekunde, darum selbst gemessen. Mit dem Render-Thread
# (--render-thread separate, Performance-Fahrplan 4 A4; gemessen unter Godot 4.7) ist Zeichnen nur das Übergeben an den
# Render-Thread, das Warten auf ihn (RenderingServer.sync vor frame_pre_draw) zählt zum Takt. Käme frame_post_draw aus dem
# Render-Thread, bleibt er unberührt; dann Zeichnen = Bild - Physik - Takt, Rest 0, "separate" true.
#   var f = FrameSplit.new(); f.start(get_tree()) ... f.take() -> {"frames", "frame", "physics", "process", "draw", "rest",
#   "separate"}
#   (ms je Bild seit dem letzten take) ... f.stop()
#   f.last = das letzte vollständige Bild einzeln: [Bild, Physik, Takt, Zeichnen] in ms (Diagramm im Ressourcenmonitor)
# ====================================================

var _tree: SceneTree = null
var _phys_at = 0 # erstes physics_frame des laufenden Bildes, 0 = noch keins
var _proc_at = 0
var _pre_at = 0
var _last_proc = 0 # process_frame des letzten Bildes (Bildzeit)
var _sum = {"frames": 0, "frame": 0, "physics": 0, "process": 0, "draw": 0, "posts": 0}
var last = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _cur_process = 0 # µs des laufenden Bildes
var _cur_draw = 0
var _main_thread = OS.get_main_thread_id()


func start(tree: SceneTree) -> void:
	if _tree != null:
		return
	_tree = tree
	tree.physics_frame.connect(_on_physics)
	tree.process_frame.connect(_on_process)
	RenderingServer.frame_pre_draw.connect(_on_pre_draw)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	_last_proc = 0
	take()

func stop() -> void:
	if _tree == null:
		return
	_tree.physics_frame.disconnect(_on_physics)
	_tree.process_frame.disconnect(_on_process)
	RenderingServer.frame_pre_draw.disconnect(_on_pre_draw)
	RenderingServer.frame_post_draw.disconnect(_on_post_draw)
	_tree = null

func running() -> bool:
	return _tree != null

# Mittel in ms je Bild seit dem letzten Aufruf, dann neu zählen
func take() -> Dictionary:
	var n = maxi(1, _sum["frames"])
	var out = {"frames": _sum["frames"]}
	for k in ["frame", "physics", "process", "draw"]:
		out[k] = _sum[k] / 1000.0 / n
	out["separate"] = _sum["frames"] > 0 and _sum["posts"] == 0 # frame_post_draw nie auf dem Hauptthread
	if out["separate"]:
		out["draw"] = maxf(0.0, out["frame"] - out["physics"] - out["process"])
	out["rest"] = maxf(0.0, out["frame"] - out["physics"] - out["process"] - out["draw"])
	_sum = {"frames": 0, "frame": 0, "physics": 0, "process": 0, "draw": 0, "posts": 0}
	return out

func _on_physics() -> void:
	if _phys_at == 0:
		_phys_at = Time.get_ticks_usec()

func _on_process() -> void:
	var now = Time.get_ticks_usec()
	var phys = now - _phys_at if _phys_at > 0 else 0
	_sum["physics"] += phys
	_phys_at = 0
	if _last_proc > 0:
		_sum["frames"] += 1
		_sum["frame"] += now - _last_proc
		last = PackedFloat32Array([(now - _last_proc) / 1000.0, phys / 1000.0, _cur_process / 1000.0, _cur_draw / 1000.0])
	_cur_process = 0
	_cur_draw = 0
	_last_proc = now
	_proc_at = now
	_pre_at = 0

func _on_pre_draw() -> void:
	if _proc_at > 0:
		_pre_at = Time.get_ticks_usec()
		_cur_process = _pre_at - _proc_at
		_sum["process"] += _cur_process

func _on_post_draw() -> void:
	if OS.get_thread_caller_id() != _main_thread: # Render-Thread: nichts anfassen
		return
	_sum["posts"] += 1
	if _pre_at > 0:
		_cur_draw = Time.get_ticks_usec() - _pre_at
		_sum["draw"] += _cur_draw
		_pre_at = 0
