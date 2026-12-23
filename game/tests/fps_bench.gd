extends SceneTree

# ====================================================
# Bildraten-Prüfstand (Performance-Fahrplan 4 A1 - A4): der echte Client an einer Stelle, ohne V-Sync, mehrere
# Blickrichtungen; misst, wer im Bild Zeit kostet, und zählt die Knoten und Skripte (alte Technik).
#   godot --rendering-method forward_plus --rendering-driver vulkan --path <Projekt> -s res://game/tests/fps_bench.gd -- [Optionen]
#   (oder --rendering-method gl_compatibility --rendering-driver opengl3; den Renderer immer auf der Kommandozeile nennen,
#   sonst startet der Client neu). Render-Thread (A4): Godot-Option --render-thread separate vor "-s". Wenige Kerne wie der
#   Test-Laptop (i3-4030U: 2 Kerne, 4 Threads): taskset -c 0,1,16,17 godot ... (die Zeile "System" nennt die erlaubten Kerne).
# Optionen (alle wahlfrei):
#   --map=s1 | s9           Stelle: s1 Port Kalaires (dicht, Vorgabe; aus dem Log des Spielers), s9 Start bei Ritterlager (offen)
#   --welt=1 --ort=x,y,z    eigene Map und Stelle statt --map
#   --zeit=05:20            Tageszeit des Testservers
#   --figur=magier | neu    magier: Stufe 80, 23 Fertigkeiten, Ausrüstung, Statuseffekt (wie mage1234); neu: frische Figur
#   --sight=6 --shadow=4    Einstellungen des Clients (jede Einstellung aus settings.gd geht so, gilt nur für diesen Lauf)
#   --settings_from=<Datei> Einstellungen als Ausgangspunkt (Vorgabe user://settings.cfg); der Prüfstand arbeitet auf einer
#                           Kopie (BENCH_SETTINGS, Settings.file_override) - die Datei des Spielers bleibt unberührt
#   --settle=15 --frames=400 --blicke=4   Wartezeit nach dem Betreten (s), Bilder je Blick, Blickrichtungen (je 90°)
#   --port=29170 --server=eigen | extern  eigen: startet einen Testserver (debug_commands, eigener Ordner); extern: nutzt
#                           einen laufenden mit debug_commands
#   --out=<Datei>           Ausgabe (Vorgabe user://bildrate_pruefstand.txt), jede Zeile auch als "BILDRATE: ..." im Log
#   --fx_nativ=aus          native Effekte aus (attack_fx.gd)
#   --gpu_anim=aus          Figuren-Animation mit Godots AnimationPlayer statt auf der GPU (W5, angelica_gpu_anim.gd)
#   --gruppen[=gelaende,...] Kostenaufteilung (A2): je Blick jede Gruppe (GROUPS) einmal aus (unsichtbar und angehalten,
#                           Schatten: Sonne ohne Schatten), --gruppen_frames=300 Bilder; Ausgabe Unterschied zu "alles an".
#                           Teile der NPCs (W7) nur ausdrücklich: npc_namen, npc_schatten, npc_anim, npc_takt, npc_modelle
#   --schatten_wechsel=2,0,2,4,1,0   Schatten-Regler wie im Spiel nacheinander stellen (Performance-Fahrplan 4 S14): je Wechsel
#                           das längste Bild der nächsten 20 (unter OpenGL übersetzt ein Wechsel der Schatten-Art alle
#                           Materialien neu); --schatten_alt = ohne S14 (alte Tabelle auch unter OpenGL) zum Vergleich
#   --sicht_stufen=3,6,10 --schatten_stufen=0,1,2,3,4   Stufen-Tabelle (A3) statt der Einzel-Blicke: je Paar alle Blicke,
#                           --tabelle_frames=200, --tabelle_settle=5 s nach dem Nachladen der Kacheln
#   --laufen[=x,z;x,z;...]  Ruckler beim Spielen (H5) statt der Blicke: die Figur läuft per Autoroute über die Punkte (Vorgabe
#                           WALK), jedes Bild einzeln aufgeteilt. Ausreißer nach der Regel des Diagramms (frame_graph.gd), aber
#                           an der Rechenzeit (Physik + Takt, ohne Render-Thread auch Zeichnen) - so darf die Bildrate
#                           begrenzt sein: --fps=240. Mit Render-Thread meldet Godot das Ende des Zeichnens erst im nächsten
#                           Bild, darin steckt das Warten auf die Bildraten-Grenze; das Warten auf ihn zählt zum Takt
#   --figuren=sofort --backen=sofort   zum Vergleich: neue Figuren im selben Bild aufbauen, Aktionen im Hauptthread backen
#   --threads               beim Laufen je Spitze die Rechenzeit der Threads (rechnet der Hauptthread oder wartet er?)
#   --verlauf               beim Laufen jede Sekunde Speicher und Warteschlangen (Nachladen der Figuren, Quests, Animationen)
#   --klicks                danach (oder allein, ohne --laufen) je 6 Mal: Karte auf / zu, Klick auf die Karte und die Minimap, dazu je
#                           2 Lebens- und Manatränke; je Mal das längste der nächsten Bilder und jedes, das auffällt
# Ausgabe je Blick: Bild (FPS, längstes), Hauptthread (frame_split.gd: Physik / Takt / Zeichnen / Rest), Zeichnen CPU / GPU
# des Viewports, Aufrufe, Objekte, Dreiecke, Effekt-Manager; Knoten (node_census.gd): gesamt / im Baum, mit Skript, takten,
# ein- / ausgehängt je Sekunde. Am Ende: beim Betreten eingehängte Knoten, Tabelle der Skript-Dateien (Anzahl, takten,
# Physik), Speicher. Letzte Zeile "BILDRATE OK" (Exit 0) bzw. "BILDRATE FEHLER ..." (Exit 1).
# ====================================================

const GpuAnim = preload("res://addons/PWE-Manager/ECM/angelica_gpu_anim.gd")
const Settings = preload("../common/settings.gd")
const Proto = preload("../common/protocol.gd")
const LoginScreen = preload("../client/login_screen.gd")
const TestServer = preload("test_server.gd")
const NodeCensus = preload("../client/node_census.gd")
const FrameSplit = preload("../client/frame_split.gd")
const Renderer = preload("../client/renderer.gd")
const BENCH_SETTINGS = "user://bildrate_pruefstand/settings.cfg"
const SERVER_DIR = "user://test_server/bildrate"
const PASSWORD = "bildrate-123"
const LOOK = {"face": 0, "mask": 0, "hair": 1, "skin": 0, "hair_color": 0x902E1E}
const TOP_SCRIPTS = 15
const FwGfx = preload("res://addons/PWE-Manager/Runtime/fw_gfx.gd")
const GFX_HEAD = "gfx_data_node.gd" # Kopf einer Knoten-GFX
# Kostenaufteilung (A2, --gruppen): Schlüssel -> Name in der Ausgabe
const FrameGraph = preload("../client/frame_graph.gd")
const NpcModels = preload("../client/npc_models.gd")
# Weg für --laufen in s1 (x, z): vom Platz am Hafen über den ersten Teleporter und zurück
const WALK = [Vector2(-225.6, 1.1), Vector2(-44.5, -108.9), Vector2(111.8, 215.8), Vector2(-234.6, -28.9)]
const GROUPS = {"gelaende": "Gelände", "gebaeude": "Gebäude", "objekte": "Objekte", "knoten_gfx": "Knoten-GFX",
	"npcs": "NPCs/Figuren", "schatten": "Schatten", "wasser": "Wasser", "oberflaeche": "Oberfläche",
	# Teile der NPCs / Figuren (W7, nur auf Wunsch: --gruppen=npc_namen,...): Namen und Quest-Symbole, Schatten der Modelle,
	# Animation (AnimationPlayer angehalten), Skript-Takt (_process der Figur aus), Modelle unsichtbar (Animation läuft)
	"npc_namen": "NPC-Namen", "npc_schatten": "NPC-Schatten", "npc_anim": "NPC-Animation", "npc_takt": "NPC-Takt",
	"npc_modelle": "NPC-Modelle"}
const NPC_PARTS = ["npc_namen", "npc_schatten", "npc_anim", "npc_takt", "npc_modelle"]
# Stellen (--map): Welt-ID und Ort
const PLACES = {"s1": [1, Vector3(-234.6, 228.1, -28.9)], "s9": [9, Vector3(-144.556, 101.998, 34.636)]}
const LIMIT = 900.0 # s für alles
const PORT = 29170
# Figur "magier" (mage1234 des Spielers): Fertigkeiten [ID, Stufe], Ausrüstung, Statuseffekt
const SKILLS = [[154, 10], [155, 12], [156, 12], [157, 11], [158, 7], [159, 8], [160, 9], [161, 7], [162, 8], [163, 4], [164, 6],
	[195, 4], [256, 4], [257, 1], [798, 3], [799, 2], [800, 2], [1288, 1], [1421, 5], [1958, 1], [2497, 1], [5235, 1], [5237, 1]]
const ITEMS = [15628, 15629]
const STATE = 1237

var ls
var args = {}
var out_path = "user://bildrate_pruefstand.txt"
var lines: Array = []
var server = null


func _initialize() -> void:
	args = Settings.user_args()
	out_path = str(args.get("out", out_path))
	if not _prepare_settings():
		return
	var game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	create_timer(LIMIT).timeout.connect(func(): _end("Zeitlimit"))
	_run.call_deferred(game)

# Kopie der Einstellungen für den Prüfstand: ohne V-Sync, ohne ausführlichen Monitor (eigene Zähler); alle Einstellungs-
# Objekte des Clients lesen und schreiben ab jetzt die Kopie
func _prepare_settings() -> bool:
	var src = str(args.get("settings_from", Settings.FILE))
	DirAccess.make_dir_recursive_absolute(BENCH_SETTINGS.get_base_dir())
	var cfg = ConfigFile.new()
	if FileAccess.file_exists(src) and cfg.load(src) != OK:
		_out("FEHLER Einstellungen nicht lesbar: " + src)
		_quit(1)
		return false
	cfg.set_value("client", "vsync", false)
	cfg.set_value("client", "resmon_detail", false)
	cfg.set_value("client", "host", "127.0.0.1")
	cfg.set_value("client", "port", int(args.get("port", str(PORT))))
	cfg.save(BENCH_SETTINGS)
	Settings.file_override = BENCH_SETTINGS
	return true

func _out(s: String) -> void:
	print("BILDRATE: ", s)
	lines.append(s)
	var f = FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(lines) + "\n")
		f.close()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _until(cond: Callable, seconds: float = 10.0) -> bool:
	var end = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end:
		await process_frame
	return cond.call()

func _end(error: String) -> void:
	_out("BILDRATE FEHLER " + error)
	_quit(1)

func _quit(code: int) -> void:
	if server != null:
		await server.stop(self)
		server = null
	Settings.file_override = ""
	quit(code)

func _vec(key: String, def: Vector3) -> Vector3:
	if not args.has(key):
		return def
	var p = str(args[key]).split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2])) if p.size() == 3 else def

func _run(game: Node) -> void:
	GpuAnim.enabled = str(args.get("gpu_anim", "an")) != "aus"
	GpuAnim.Bank.background = str(args.get("backen", "")) != "sofort"
	NpcModels.enabled = str(args.get("figuren", "")) != "sofort"
	var port = int(args.get("port", str(PORT)))
	if str(args.get("server", "eigen")) != "extern":
		server = TestServer.new(SERVER_DIR, port, ["--debug_commands", "--tageszeit=" + str(args.get("zeit", "05:20"))])
		server.fresh()
		if not await server.start(self):
			_end("Testserver startet nicht")
			return
	var cs = Settings.new("client")
	await _frames(5)
	ls = game.get_node_or_null("Login")
	if ls == null:
		_end("kein Login")
		return
	var acc = "Bild_%05d" % (randi() % 100000)
	await ls.session.register(acc, PASSWORD)
	ls.dlg_login.set_text("DEFAULT_Txt_Account", acc)
	ls.dlg_login.set_text("Txt_PassWord", PASSWORD)
	ls._on_login_command("Btn_Login")
	if not await _until(func(): return ls.state == LoginScreen.State.SELECT_CHAR and ls.chars.dlg_list.visible, 60.0):
		_end("Anmeldung")
		return
	var r = await ls.session.create_char("Bild%04d" % (randi() % 10000), 1, 5, 0, LOOK)
	if r["code"] != Proto.Code.OK:
		_end("Figur: %s" % Proto.text(r["code"]))
		return
	await ls.chars.refresh()
	ls.chars.show_list()
	ls.chars._on_enter_command("Btn_EnterWorld")
	if not await _until(func(): return ls.world != null and ls.world.ready_in_world, 240.0):
		_end("Welt nicht geladen")
		return
	if str(args.get("figur", "magier")) == "magier":
		await ls.session.debug_char(80, 0, 0)
		for sk in SKILLS:
			await ls.session.debug_skill(int(sk[0]), int(sk[1]))
		for it in ITEMS:
			var g = await ls.session.debug_item(it, 1)
			if g["code"] == Proto.Code.OK:
				await ls.session.equip(int(g["data"].get("pos", 0)))
		await ls.session.debug_state(STATE, 0, 3600000)
		await _frames(30)
	# an die Stelle: Weltwechsel wie im Spiel (debug_world -> change_world); Knoten ab hier zählen
	var census = NodeCensus.new()
	census.start(self)
	var w_old = ls.world
	var old_id = w_old.get_instance_id()
	var t = Time.get_ticks_msec()
	var place: Array = PLACES.get(str(args.get("map", "s1")), PLACES["s1"])
	r = await ls.session.debug_world(int(args.get("welt", str(place[0]))), _vec("ort", place[1]))
	if r["code"] != Proto.Code.OK or not (r["data"].get("enter") is Dictionary):
		_end("debug_world: %s" % str(r))
		return
	w_old.ready_in_world = false
	if w_old.player != null:
		w_old.player.input_enabled = false
	var added0 = census.added
	await ls.change_world(r["data"]["enter"])
	if not await _until(func(): return ls.world != null and ls.world.get_instance_id() != old_id and ls.world.ready_in_world, 240.0):
		_end("Weltwechsel")
		return
	var w = ls.world
	var enter_ms = Time.get_ticks_msec() - t
	var enter_added = census.added - added0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var fx = w.attack_fx.fx if w.attack_fx != null else null
	_out("System: %s, %s, Renderer %s, Render-Thread %s, %d Kerne, erlaubt %s" % [RenderingServer.get_video_adapter_name(),
		RenderingServer.get_video_adapter_api_version(), RenderingServer.get_current_rendering_method(), _render_thread(),
		OS.get_processor_count(), _cpus_allowed()])
	var ga = GpuAnim.stats()
	_out("Welt %s betreten in %d ms (%s Knoten eingehängt), Sicht %d, Schatten %d, native GFX %s, Ressourcenmonitor %s, GPU-Animation %s (%d Figuren, %d Typen, Hauptthread %d Aktionen %.0f ms, Hintergrund %.0f ms, übernommen %.0f ms, noch %d Typen, %d KB)" % [
		str(args.get("map", "s1")), enter_ms, _int(enter_added), w.sight_level, w.shadow_level, "an" if fx != null else "aus",
		"an" if bool(cs.value("resmon")) else "aus", "an" if GpuAnim.enabled else "aus", ga["figures"], ga["banks"],
		ga["sync"], ga["bake_ms"], ga["worker_ms"], ga["drain_ms"], ga["baking"], ga["vram"] / 1024])
	var settle = float(args.get("settle", "15"))
	var a_settle = census.added
	var r_settle = census.removed
	await create_timer(settle).timeout
	var gs = GpuAnim.stats()
	_out("Einschwingen %.0f s: %s eingehängt, %s ausgehängt; GPU-Animation: noch %d Typen im Vorbacken, Hintergrund %.0f ms, übernommen %.0f ms, %d KB" % [
		settle, _int(census.added - a_settle), _int(census.removed - r_settle), gs["baking"], gs["worker_ms"], gs["drain_ms"], gs["vram"] / 1024])
	var vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var split = FrameSplit.new()
	split.start(self)
	var views = int(args.get("blicke", "4"))
	var base_yaw = w.player.cam_yaw.rotation.y
	if args.has("schatten_wechsel"):
		await _shadow_switches(w)
	elif args.has("laufen") or args.has("klicks"):
		Engine.max_fps = int(args.get("fps", "240"))
		RenderingServer.viewport_set_measure_render_time(vp, false) # das Ablesen hielte den Render-Thread an
		if str(args.get("laufen", "ohne")) != "ohne":
			await _walk(w, split)
		if args.has("klicks"):
			await _clicks(w, split)
	elif args.has("sicht_stufen") or args.has("schatten_stufen"):
		await _level_table(w, vp, fx, split, views, base_yaw)
	else:
		var frames = int(args.get("frames", "400"))
		var gframes = int(args.get("gruppen_frames", "300"))
		var groups = _group_list()
		for k in views:
			w.player.cam_yaw.rotation.y = base_yaw + k * TAU / views
			await _frames(60)
			var a0 = census.added
			var r0 = census.removed
			var m = await _measure(vp, fx, split, frames)
			census.full_pass()
			_out("Blick %d: %s" % [k, _m_text(m)])
			if _cost_text(m["cost"]) != "":
				_out("Blick %d: %s" % [k, _cost_text(m["cost"])])
			_out("        Knoten %s (im Baum %s), mit Skript %s, takten %s, Physik %s, eingehängt %s/s, ausgehängt %s/s" % [
				_int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), _int(census.in_tree), _int(census.scripted()),
				_int(census.processing), _int(census.physics), _int((census.added - a0) / m["sec"]), _int((census.removed - r0) / m["sec"])])
			for g in groups:
				var saved = _group_off(w, g)
				await _frames(30)
				var mg = await _measure(vp, fx, split, gframes)
				_group_on(saved)
				await _frames(30)
				_out("        ohne %-13s %s" % [GROUPS[g], _delta_text(m, mg, saved.filter(func(e): return e[0] == "takt").size())])
	split.stop()
	census.full_pass()
	_script_table(census, false, "den meisten Takten (Kosten je Bild)")
	_script_table(census, true, "den meisten Knoten (Kosten beim Anlegen, Speicher)")
	_gfx_table(w)
	census.stop()
	if fx != null:
		_out("Manager: %d Vorlagen, %d Bündel, Platz %d Vierecke, gezeichnet %d Bündel, Netze angelegt %d" % [fx.template_count(),
			fx.batch_count(), fx.pooled_count(), fx.last_draw_count(), fx.meshes_created()])
	_out("Speicher: RSS %s MB, statisch %s MB, Grafik %s MB, Objekte %s, Ressourcen %s, Knoten außerhalb des Baums %s" % [
		_int(_rss_mb()), _int(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0),
		_int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0), _int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		_int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), _int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))])
	_out(_texture_text())
	_out("BILDRATE OK")
	_quit(0)

# --- Ruckler (H5) ---

var _rec: Array = [] # je Bild [Zeit µs, Bild, Physik, Takt, Zeichnen (ms), Knoten, Objekte, Ort, Bildnummer]
var _rec_world = null
var _rec_split = null
var _rec_said = 0 # --verlauf: letzte Zeile (Speicher, Warteschlangen)
var _rec_threaded = false # Render-Thread: Zeichnen nicht mitzählen

# Ein Bild mitschreiben (Signal process_frame, nach frame_split.gd): das zuletzt vollendete
# Rechenzeit der Threads in ms (Linux, /proc/self/task): [Hauptthread, alle anderen zusammen, der fleißigste Name -> ms]
var _tids = {} # Thread-Nummer -> Name
func _thread_ms() -> Dictionary:
	if _tids.is_empty():
		var d = DirAccess.open("/proc/self/task")
		for t in d.get_directories() if d != null else []:
			_tids[t] = FileAccess.get_file_as_string("/proc/self/task/%s/comm" % t).strip_edges() + " " + t
	var out = {}
	for t in _tids:
		var f = FileAccess.open("/proc/self/task/%s/schedstat" % t, FileAccess.READ)
		if f != null:
			out[t] = f.get_line().get_slice(" ", 0).to_int() / 1000000.0
	return out

# Teile des Takts im letzten Bild in ms: [bis zum ersten Knoten, Knoten, Effekt-Manager darin, danach bis zum Zeichnen]
class Mark extends Node:
	var at = 0
	func _process(_d: float) -> void:
		at = Time.get_ticks_usec()
var _marks: Array = []
var _branches: Array = [] # Marken hinter den Zweigen von Wurzel, Welt und Map
var _frame_at = 0
var _draw_at = 0
func _phases() -> Array:
	if _marks.is_empty():
		for prio in [-1000000, 1000000]:
			var m = Mark.new()
			m.process_priority = prio
			get_root().add_child(m)
			_marks.append(m)
		RenderingServer.frame_pre_draw.connect(func(): _draw_at = Time.get_ticks_usec())
		for p in [get_root(), _rec_world, _rec_world.map_root]: # Marken hinter jedem Zweig (die Knoten laufen in Baum-Reihenfolge)
			for c in p.get_children():
				if c is Mark or (c.get_script() != null and "quest_icon" in c):
					continue
				var m = Mark.new()
				m.name = "Marke_%s_%s" % [p.name, c.name]
				p.add_child(m)
				p.move_child(m, c.get_index() + 1)
				_branches.append(m)
	var fx = _rec_world.attack_fx.fx
	var out = [(_marks[0].at - _frame_at) / 1000.0, (_marks[1].at - _marks[0].at) / 1000.0, fx.last_update_usec() / 1000.0 if fx != null else 0.0,
		(_draw_at - _marks[1].at) / 1000.0]
	var parts = []
	var last = _marks[0].at
	var order = _branches.filter(is_instance_valid)
	order.sort_custom(func(a, b): return a.at < b.at)
	for m in order:
		if m.at - last > 700:
			parts.append("%s %.1f" % [str(m.name).trim_prefix("Marke_"), (m.at - last) / 1000.0])
		last = maxi(last, m.at)
	if _marks[1].at - last > 700:
		parts.append("Rest %.1f" % ((_marks[1].at - last) / 1000.0))
	out.append(", ".join(parts))
	_frame_at = Time.get_ticks_usec()
	return out

func _record() -> void:
	if _rec_world == null or not is_instance_valid(_rec_world) or _rec_world.player == null:
		return
	var l: PackedFloat32Array = _rec_split.last
	if args.has("verlauf") and (_rec.is_empty() or Time.get_ticks_usec() - _rec_said > 1000000):
		_rec_said = Time.get_ticks_usec()
		var q = _rec_world.quest_data
		_out("Verlauf: statisch %.0f MB, Objekte %d, Knoten %d, Modelle offen %s, Quests gelesen %d, Lese-Auftrag %s, Animationen %s" % [
			Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, int(Performance.get_monitor(Performance.OBJECT_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), str(_rec_world.npc_models.busy()), q.tasks.tasks.size(), str(q._read_ids.size()),
			str(GpuAnim.stats())])
		_out("Verlauf: " + _rec_world.npc_models.state())
	_rec.append([Time.get_ticks_usec(), l[0], l[1], l[2], l[3] if not _rec_threaded else 0.0, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		int(Performance.get_monitor(Performance.OBJECT_COUNT)), _rec_world.player.global_position, Engine.get_process_frames() - 1,
		_thread_ms() if args.has("threads") else {}, _phases()])

# Ausreißer in _rec ab Bild from: [Index, Rechenzeit, üblich]
func _spikes(from: int = 1) -> Array:
	var out = []
	var avg = 0.0
	for i in range(from, _rec.size()):
		var f: Array = _rec[i]
		var busy = f[2] + f[3] + f[4]
		if avg > 0.0 and busy > avg * FrameGraph.SPIKE_FACTOR and busy > avg + FrameGraph.SPIKE_MIN_MS:
			out.append([i, busy, avg])
		avg = busy if avg <= 0.0 else lerpf(avg, minf(busy, avg * FrameGraph.SPIKE_FACTOR), minf(1.0, f[1] / 1000.0 / FrameGraph.AVG_SEC))
	return out

# Klicks und Tränke: Bildzeiten der nächsten Bilder nach jeder Handlung (--klicks). Je Handlung das längste Bild jedes Mals
func _clicks(w, split) -> void:
	_rec_world = w
	_rec_split = split
	_rec_threaded = _render_thread() == "separate"
	process_frame.connect(_record)
	await _frames(120)
	var h = w.hud
	var here = func(dx: float): return Vector2(w.player.global_position.x + dx, w.player.global_position.z + dx)
	var rows = [["Karte auf", 6, 60, func(_k): h.toggle_midmap(), func(): h.close_midmap()],
		["Karte zu", 6, 60, func(_k): h.close_midmap(), func(): h.toggle_midmap()],
		["Klick auf die Karte", 6, 120, func(k): h._midmap_click(h.world_to_midmap(here.call(40.0 if k % 2 == 0 else -40.0))), func():
			w.cancel_route()
			if not h.midmap_open():
				h.toggle_midmap()],
		["Klick auf die Minimap", 6, 120, func(k): h.map_route_requested.emit(here.call(40.0 if k % 2 == 0 else -40.0)), func():
			w.cancel_route()
			h.close_midmap()],
		["Lebenstrank", 2, 900, func(_k): _drink(w, 4534), func(): w.cancel_route()],
		["Manatrank", 2, 900, func(_k): _drink(w, 4540), Callable()]]
	await w.session.debug_item(4534, 5)
	await w.session.debug_item(4540, 5)
	for r in rows:
		var tops = []
		var lines = []
		for k in int(r[1]):
			if r[4].is_valid():
				r[4].call()
			await _frames(150)
			_rec.clear()
			await _frames(60)
			var from = _rec.size()
			var usual = _rec.map(func(f): return f[2] + f[3] + f[4])
			usual.sort()
			r[3].call(k)
			await _frames(int(r[2]))
			var best = -1
			for i in range(from, _rec.size()):
				var f = _rec[i]
				var b = f[2] + f[3] + f[4]
				if best < 0 or b > _rec[best][2] + _rec[best][3] + _rec[best][4]:
					best = i
				if b > usual[usual.size() / 2] + FrameGraph.SPIKE_MIN_MS:
					lines.append("   %s %d, Bild +%d: %.1f ms (üblich %.1f) = Physik %.1f / Takt %.1f | vor den Knoten %.1f, Knoten %.1f (davon Effekte %.1f), danach %.1f, Zweige: %s" % (
						[r[0], k + 1, i - from, b, usual[usual.size() / 2], f[2], f[3]] + _rec[i][10]))
			tops.append(snappedf(_rec[best][2] + _rec[best][3] + _rec[best][4], 0.1))
		_out("Klicks: %s - längstes Bild je Mal %s ms" % [r[0], str(tops)])
		for l in lines.slice(0, 14):
			_out(l)
	process_frame.disconnect(_record)

func _drink(w, id: int) -> void:
	for pos in w.hud.inventory["bag"]:
		if int(w.hud.inventory["bag"][pos][0]) == id:
			w._use_item(pos)
			return
	_out("Klicks: Trank %d nicht in der Tasche" % id)

func _walk(w, split) -> void:
	var points: Array = WALK
	var given = str(args["laufen"])
	if given.contains(","):
		points = Array(given.split(";")).map(func(p): return Vector2(float(p.get_slice(",", 0)), float(p.get_slice(",", 1))))
	_rec_world = w
	_rec_split = split
	_rec_threaded = _render_thread() == "separate"
	if w.tiles != null:
		w.tiles.debug_events = {}
	w.npc_models.debug_events = {}
	process_frame.connect(_record)
	var t0 = Time.get_ticks_msec()
	for wp in points:
		var y = w._ground_y(Vector3(wp.x, 400.0, wp.y))
		if is_nan(y):
			_out("Laufen: %s ohne Boden" % str(wp))
			continue
		var from = _rec.size()
		w.route_to(Vector3(wp.x, y, wp.y), "Lauf", 0, 1.0, 0, true)
		await _until(func(): return w.player.following(), 10.0)
		await _until(func(): return not w.routing(), 200.0)
		var at: Vector3 = w.player.global_position
		_out("Laufen nach %s: %.1f m daneben, Bilder %d" % [str(wp), Vector2(at.x - wp.x, at.z - wp.y).length(), _rec.size() - from])
	process_frame.disconnect(_record)
	var secs = (Time.get_ticks_msec() - t0) / 1000.0
	var sp = _spikes()
	var busy = _rec.map(func(f): return f[2] + f[3] + f[4])
	busy.sort()
	_out("Laufen: %d Bilder in %.0f s, Rechenzeit Mitte %.2f ms, 1 %% langsamste ab %.2f ms, 0,1 %% ab %.2f ms; Ausreißer %d = %.1f je Minute" % [
		_rec.size(), secs, busy[busy.size() / 2], busy[int(busy.size() * 0.99)], busy[int(busy.size() * 0.999)], sp.size(), sp.size() * 60.0 / secs])
	var ev: Dictionary = w.tiles.debug_events if w.tiles != null and w.tiles.debug_events is Dictionary else {}
	if w.tiles != null:
		w.tiles.debug_events = null
		_out("Laufen: teuerste Teile der Kacheln: %s" % ", ".join(w.tiles.slow_units.map(func(u): return "%s %.1f ms" % [u[1], u[0]])))
	var fig: Dictionary = w.npc_models.debug_events
	w.npc_models.debug_events = null
	for e in sp:
		if args.has("threads"):
			var ta: Dictionary = _rec[e[0] - 1][9]
			var tb: Dictionary = _rec[e[0]][9]
			var l = []
			for t in tb:
				if tb[t] - ta.get(t, tb[t]) > 0.3:
					l.append([tb[t] - ta.get(t, tb[t]), "Haupt" if int(t) == OS.get_process_id() else _tids[t]])
			l.sort_custom(func(a, b): return a[0] > b[0])
			_out("Phasen %d: vor den Knoten %.1f, Knoten %.1f (davon Effekte %.1f), danach %.1f, Zweige: %s" % ([_rec[e[0]][8]] + _rec[e[0]][10]))
			_out("Threads %d: %s" % [_rec[e[0]][8], ", ".join(l.slice(0, 7).map(func(x): return "%s %.1f" % [x[1], x[0]]))])
		var f: Array = _rec[e[0]]
		var b: Array = _rec[e[0] - 1]
		_out("Spitze Bild %d: %.1f ms (üblich %.1f) = Physik %.1f / Takt %.1f / Zeichnen %.1f | Knoten %+d, Objekte %+d | %s | Kacheln: %s | Figuren: %s" % [f[8], e[1], e[2],
			f[2], f[3], f[4], f[5] - b[5], f[6] - b[6], str((f[7] as Vector3).round()), str(ev.get(f[8], "-")).left(120), str(fig.get(f[8], "-")).left(160)])

const COST_NAMES = ["Decals", "Ringe", "Bänder", "Gitter", "Partikel", "Blitze und übrige", "Bündel schreiben", "GPU-Bündel",
	"Zustand", "davon Kopien an Partikeln", "Klänge und Modelle"]
# Byte je Pixel nach Image.Format (Rest: 4)
const TEX_BYTES = {Image.FORMAT_L8: 1.0, Image.FORMAT_R8: 1.0, Image.FORMAT_LA8: 2.0, Image.FORMAT_RG8: 2.0, Image.FORMAT_DXT1: 0.5,
	Image.FORMAT_DXT3: 1.0, Image.FORMAT_DXT5: 1.0, Image.FORMAT_BPTC_RGBA: 1.0, Image.FORMAT_RGBAH: 8.0, Image.FORMAT_RGBAF: 16.0}

# Grafikspeicher: Texturen und Puffer, dazu die Texturen an den Materialien im Baum und was halbe Auflösung ab 256 Pixeln
# Kantenlänge an ihnen sparen würde (Größe aus Format und Pixeln, mit Mipmaps)
func _texture_text() -> String:
	var seen = {} # Textur -> [Byte, kleinere Kante]
	var mats = {}
	for g in get_root().find_children("*", "GeometryInstance3D", true, false):
		if g.material_override != null:
			mats[g.material_override] = true
		var mesh = g.mesh if g is MeshInstance3D else (g.multimesh.mesh if g is MultiMeshInstance3D and g.multimesh != null else null)
		for i in mesh.get_surface_count() if mesh != null else 0:
			var m = mesh.surface_get_material(i)
			if m != null:
				mats[m] = true
			if g is MeshInstance3D and g.get_surface_override_material(i) != null:
				mats[g.get_surface_override_material(i)] = true
	for m in mats:
		var values = []
		if m is ShaderMaterial and m.shader != null:
			values = m.shader.get_shader_uniform_list().map(func(u): return m.get_shader_parameter(u["name"]))
		elif m is BaseMaterial3D:
			values = range(BaseMaterial3D.TEXTURE_MAX).map(func(t): return m.get_texture(t))
		for v in values:
			if (v is Texture2D or v is Texture2DArray) and not seen.has(v):
				var layers = v.get_layers() if v is Texture2DArray else 1
				var format = v.get_format() if v is Texture2DArray else RenderingServer.texture_get_format(v.get_rid())
				seen[v] = [float(v.get_width()) * v.get_height() * layers * TEX_BYTES.get(format, 4.0) * 4.0 / 3.0,
					mini(v.get_width(), v.get_height())]
	var all = 0.0
	var saved = 0.0
	var n = 0
	for t in seen:
		all += seen[t][0]
		if seen[t][1] >= 256:
			saved += seen[t][0] * 0.75
			n += 1
	return "Grafikspeicher: Texturen %s MB (an Materialien der Welt: %d Stück, %s MB; %d davon ab 256 Pixeln, halbe Auflösung spart %s MB), Puffer %s MB" % [
		_int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0), seen.size(), _int(all / 1048576.0), n,
		_int(saved / 1048576.0), _int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0)]

# Eine Messung über frames Bilder -> {sec, wall, fps, worst, physics, process, draw, rest, separate, cpu, gpu, draws, objs,
# prims, mgr, live}
func _measure(vp: RID, fx, split, frames: int) -> Dictionary:
	split.take()
	if fx != null and fx.has_method("set_cost"):
		fx.set_cost(true)
	var t0 = Time.get_ticks_usec()
	var upd = 0
	var drawn = 0
	var draws = 0
	var objs = 0
	var prims = 0
	var worst = 0.0
	var last = t0
	for i in frames:
		await process_frame
		var now = Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		draws += int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		objs += int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		prims += int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		if fx != null:
			upd += int(fx.last_update_usec())
			if fx.has_method("cull_stats"):
				drawn += int(fx.cull_stats()[1])
	var sec = (Time.get_ticks_usec() - t0) / 1000000.0
	var m = split.take()
	m["sec"] = sec
	m["wall"] = sec * 1000.0 / frames
	m["fps"] = 1000.0 / m["wall"]
	m["worst"] = worst
	m["cpu"] = RenderingServer.viewport_get_measured_render_time_cpu(vp)
	m["gpu"] = RenderingServer.viewport_get_measured_render_time_gpu(vp)
	m["draws"] = draws / frames
	m["objs"] = objs / frames
	m["prims"] = prims / float(frames)
	m["mgr"] = upd / 1000.0 / frames
	m["live"] = fx.live_count() if fx != null else 0
	m["drawn"] = drawn / float(frames)
	m["cost"] = fx.cost() if fx != null and fx.has_method("cost") else PackedInt64Array()
	if fx != null and fx.has_method("set_cost"):
		fx.set_cost(false)
	return m

# Kosten des Effekt-Managers je Art von Fläche (FwGfxManager.cost, mit etwas Aufschlag der Messung selbst)
func _cost_text(c: PackedInt64Array) -> String:
	if c.size() < 1 + COST_NAMES.size() * 2 or c[0] == 0:
		return ""
	var parts = []
	for k in COST_NAMES.size():
		if c[2 + k * 2] > 0:
			parts.append("%s %.0f µs (%.0f)" % [COST_NAMES[k], c[1 + k * 2] / 1000.0 / c[0], c[2 + k * 2] / float(c[0])])
	return "Effekt-Manager je Bild: " + ", ".join(parts)

func _m_text(m: Dictionary) -> String:
	return "Bild %.2f ms (%.0f FPS, längstes %.1f) | Hauptthread Physik %.2f / Takt %.2f / Zeichnen %.2f / Rest %.2f ms%s | Zeichnen CPU %.2f / GPU %.2f ms | Aufrufe %d, Objekte %d, Dreiecke %.2f M | Manager %.3f ms (%d laufend, %.0f gerechnet)" % [
		m["wall"], m["fps"], m["worst"], m["physics"], m["process"], m["draw"], m["rest"], " (Render-Thread)" if m["separate"] else "",
		m["cpu"], m["gpu"], m["draws"], m["objs"], m["prims"] / 1000000.0, m["mgr"], m["live"], m["drawn"]]

# Unterschied einer Messung ohne Gruppe zur Messung mit allem (negativ = so viel kostet die Gruppe)
func _delta_text(m: Dictionary, g: Dictionary, nodes: int) -> String:
	return "Bild %+.2f ms (%.0f FPS) | Physik %+.2f / Takt %+.2f / Zeichnen %+.2f ms | Zeichnen CPU %+.2f / GPU %+.2f ms | Aufrufe %+d, Objekte %+d%s" % [
		g["wall"] - m["wall"], g["fps"], g["physics"] - m["physics"], g["process"] - m["process"], g["draw"] - m["draw"],
		g["cpu"] - m["cpu"], g["gpu"] - m["gpu"], g["draws"] - m["draws"], g["objs"] - m["objs"],
		(" | %s Knoten aus" % _int(nodes)) if nodes > 0 else ""]

# Kostenaufteilung (A2): --gruppen (alle) oder --gruppen=gelaende,schatten
func _group_list() -> Array:
	if not args.has("gruppen"):
		return []
	var v = str(args["gruppen"])
	if v == "true" or v == "alle":
		return GROUPS.keys().filter(func(g): return not g in NPC_PARTS)
	return Array(v.split(",")).filter(func(g): return GROUPS.has(g))

# Gruppe aus: unsichtbar und angehalten (Skripte und Animationen) -> gemerkte Werte für _group_on; Schatten: Sonne ohne Schatten
func _group_off(w, g: String) -> Array:
	var saved: Array = []
	if g == "schatten":
		var sun = w.map_root.get_node_or_null("Sun") if w.map_root != null else null
		if sun is DirectionalLight3D:
			saved.append(["schatten", sun, sun.shadow_enabled])
			sun.shadow_enabled = false
		return saved
	if g in NPC_PARTS:
		return _npc_part_off(w, g)
	for n in _group_nodes(w, g):
		if n == null or not is_instance_valid(n):
			continue
		var targets: Array = [n] if "visible" in n else n.get_children().filter(func(c): return "visible" in c)
		for t in targets:
			saved.append(["sicht", t, t.visible])
			t.visible = false
		saved.append(["takt", n, n.process_mode])
		n.process_mode = Node.PROCESS_MODE_DISABLED
	return saved

func _group_on(saved: Array) -> void:
	for i in range(saved.size() - 1, -1, -1):
		var e: Array = saved[i]
		if not is_instance_valid(e[1]):
			continue
		match e[0]:
			"schatten":
				e[1].shadow_enabled = e[2]
			"sicht":
				e[1].visible = e[2]
			"takt":
				e[1].process_mode = e[2]
			"wurf":
				e[1].cast_shadow = e[2]
			"proc":
				e[1].set_process(e[2])

# Teil der NPCs / Figuren aus (W7) -> gemerkte Werte für _group_on
func _npc_part_off(w, g: String) -> Array:
	var saved: Array = []
	var figs: Array = w.npcs.values() + w.remotes.values() + w.corpses.filter(func(c): return c is Node and is_instance_valid(c))
	for f in figs:
		var model = f.get("model") as Node3D
		match g:
			"npc_namen":
				for n in [f.get("label"), f.get("quest_icon")]:
					if n is Node3D and n.visible:
						saved.append(["sicht", n, true])
						n.visible = false
			"npc_schatten":
				if model != null:
					for gi in model.find_children("*", "GeometryInstance3D", true, false):
						saved.append(["wurf", gi, gi.cast_shadow])
						gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"npc_anim": # nur AnimationPlayer; GPU-Figuren kosten je Bild keinen Prozessor (Vergleich: --gpu_anim=aus)
				var a = f.get("anim") as Node
				if a != null and f.get("fig") == null:
					saved.append(["takt", a, a.process_mode])
					a.process_mode = Node.PROCESS_MODE_DISABLED
			"npc_takt":
				saved.append(["proc", f, f.is_processing()])
				f.set_process(false)
			"npc_modelle":
				if model != null:
					saved.append(["sicht", model, model.visible])
					model.visible = false
	return saved

func _group_nodes(w, g: String) -> Array:
	var out: Array = []
	match g:
		"gelaende", "gebaeude", "objekte":
			var part = {"gelaende": "Terrain", "gebaeude": "Buildings", "objekte": "Objects"}[g]
			var holders: Array = w.tiles.loaded.values() if w.tiles != null else [w.map_root]
			for t in holders:
				var p = t.get_node_or_null(part)
				if p != null:
					out.append(p)
		"knoten_gfx":
			var stack: Array = [w]
			while not stack.is_empty():
				var n: Node = stack.pop_back()
				var sc = n.get_script()
				if sc != null and str(sc.resource_path).ends_with(GFX_HEAD):
					out.append(n)
					continue # Unter-GFX gehen mit
				stack.append_array(n.get_children())
		"npcs":
			out.append_array(w.npcs.values())
			out.append_array(w.remotes.values())
			out.append_array(w.corpses.filter(func(c): return c is Node))
		"wasser":
			var wn = w.map_root.get_node_or_null("Water") if w.map_root != null else null
			if wn != null:
				out.append(wn)
			if w.waves != null:
				out.append(w.waves)
		"oberflaeche":
			out.append(w.hud)
	return out

# Schatten-Regler nacheinander (S14): je Wechsel das längste Bild der nächsten 20 Bilder (Zeit von Bild zu Bild), dazu ob
# Figuren / Gebäude danach Schatten werfen
func _shadow_switches(w) -> void:
	w.shadow_gl_fixed = not args.has("schatten_alt")
	var steps = Array(str(args.get("schatten_wechsel", "2,0,2,4,1,0")).split(",")).map(func(v): return int(v))
	_out("Schatten-Wechsel (%s, %s): Stufe beim Betreten %d" % [Renderer.current(), "S14" if w.shadow_gl_fixed else "ohne S14",
		w.shadow_level])
	for sh in steps:
		var from = w.shadow_level
		await _frames(30)
		var t_prev = Time.get_ticks_usec()
		w.apply_shadow(sh)
		var longest = 0.0
		var total = 0.0
		for i in 20:
			await process_frame
			var now = Time.get_ticks_usec()
			longest = maxf(longest, (now - t_prev) / 1000.0)
			total += (now - t_prev) / 1000.0
			t_prev = now
		_out("Schatten %d -> %d: längstes Bild %.0f ms, 20 Bilder %.0f ms, Schatten sichtbar %s" % [from, sh, longest, total,
			str(w.shadows_visible())])

# Stufen-Tabelle (A3): je Sichtstufe (--sicht_stufen=3,6,10; Kacheln nachladen lassen) und Schattenstufe (--schatten_stufen=0,2,4)
# alle Blicke messen (--tabelle_frames, Vorgabe 200); eine Zeile je Paar: Mittel und schlechtester Blick
func _level_table(w, vp: RID, fx, split, views: int, base_yaw: float) -> void:
	var sights = Array(str(args.get("sicht_stufen", str(w.sight_level))).split(",")).map(func(v): return int(v))
	var shadows = Array(str(args.get("schatten_stufen", str(w.shadow_level))).split(",")).map(func(v): return int(v))
	var frames = int(args.get("tabelle_frames", "200"))
	_out("Stufen-Tabelle: Sicht / Schatten -> Mittel über %d Blicke | schlechtester Blick (Bild, Takt, Zeichnen, Zeichnen-CPU, GPU, Aufrufe)" % views)
	for si in sights:
		w.apply_sight(si)
		await create_timer(3.0).timeout
		await _until(func(): return w.tiles == null or w.tiles._jobs.is_empty(), 60.0)
		await create_timer(float(args.get("tabelle_settle", "5"))).timeout
		for sh in shadows:
			w.apply_shadow(sh)
			await _frames(30)
			var ms: Array = []
			for k in views:
				w.player.cam_yaw.rotation.y = base_yaw + k * TAU / views
				await _frames(30)
				ms.append(await _measure(vp, fx, split, frames))
			w.player.cam_yaw.rotation.y = base_yaw
			var avg = {}
			for key in ["wall", "process", "draw", "cpu", "gpu", "draws"]:
				var sum = 0.0
				for m in ms:
					sum += float(m[key])
				avg[key] = sum / ms.size()
			var worst: Dictionary = ms[0]
			for m in ms:
				if m["wall"] > worst["wall"]:
					worst = m
			_out("  Sicht %2d  Schatten %d | Mittel %6.2f ms (%4.0f FPS) Takt %5.2f Zeichnen %5.2f CPU %5.2f GPU %5.2f Aufrufe %5d | schlechtester %6.2f ms (%4.0f FPS) Takt %5.2f Zeichnen %5.2f CPU %5.2f GPU %5.2f Aufrufe %5d" % [
				si, sh, avg["wall"], 1000.0 / avg["wall"], avg["process"], avg["draw"], avg["cpu"], avg["gpu"], int(avg["draws"]),
				worst["wall"], worst["fps"], worst["process"], worst["draw"], worst["cpu"], worst["gpu"], int(worst["draws"])])

# Übrige Knoten-GFX (G8): je Pfad Anzahl, Knoten darunter, wo (Karte / NPC / Figur) und der erste Grund, warum sie nicht
# nativ läuft (Übersetzer)
func _gfx_table(w) -> void:
	var rows = {}
	for head in _group_nodes(w, "knoten_gfx"):
		var path = FwGfx.gfx_path_of(head)
		if path == "":
			path = "(ohne Pfad) " + str(head.name)
		if not rows.has(path):
			var where = "Karte"
			var p: Node = head.get_parent()
			while p != null and p != w:
				if p in w.npcs.values() or p in w.remotes.values():
					where = "NPC"
					break
				if p == w.player:
					where = "Figur"
					break
				p = p.get_parent()
			rows[path] = [0, 0, where, _gfx_reason(path) if not path.begins_with("(") else "-"]
		rows[path][0] += 1
		rows[path][1] += head.find_children("*", "", true, false).size() + 1
	var keys = rows.keys()
	keys.sort_custom(func(a, b): return rows[a][1] > rows[b][1])
	_out("Übrige Knoten-GFX (%d Pfade, %d Köpfe): Anzahl / Knoten / wo / erster Grund" % [keys.size(),
		keys.reduce(func(acc, k): return acc + rows[k][0], 0)])
	for k in keys.slice(0, TOP_SCRIPTS):
		_out("  %-44s %4d %6s  %-5s %s" % [k, rows[k][0], _int(rows[k][1]), rows[k][2], rows[k][3]])

# Erster Grund, warum eine GFX nicht nativ läuft; bei Containern (200) der erste Grund der ersten nicht nativen Unter-GFX
func _gfx_reason(path: String, depth: int = 0) -> String:
	var c: Dictionary = FwGfx.compile_path(path)
	var probs: PackedStringArray = c.get("problems", PackedStringArray())
	if not probs.is_empty():
		return probs[0]
	if depth < 4:
		for sub in c.get("subs", PackedStringArray()):
			var why = _gfx_reason(sub, depth + 1)
			if why != "-":
				return "Container -> %s: %s" % [str(sub).get_file(), why]
	return "-"

# Tabelle der Skript-Dateien: Knoten / takten / Physik, die TOP_SCRIPTS ersten und der Rest; bei Skripten ohne eigene Datei
# ein Knoten als Beispiel
func _script_table(census, by_count: bool, title: String) -> void:
	_out("Skript-Dateien mit %s: Knoten / takten / Physik" % title)
	var rows = census.top(100000, by_count)
	var rest = [0, 0, 0, 0]
	for i in rows.size():
		var row: Array = rows[i]
		if i < TOP_SCRIPTS:
			var where = str(census.samples.get(row[0], "")) if str(row[0]).begins_with("(") or str(row[0]).ends_with(")") else ""
			_out("  %-34s %7s %7s %7s%s" % [row[0], _int(row[1]), _int(row[2]), _int(row[3]), ("   z.B. " + where) if where != "" else ""])
		else:
			rest[0] += 1
			for j in 3:
				rest[j + 1] += int(row[j + 1])
	if rest[0] > 0:
		_out("  %-34s %7s %7s %7s" % ["(%d weitere Dateien)" % rest[0], _int(rest[1]), _int(rest[2]), _int(rest[3])])

# Render-Thread (A4 / H1): "separate", wenn der Hauptthread nicht zeichnet (Kommandozeile --render-thread oder Einstellung)
static func _render_thread() -> String:
	return "separate" if Renderer.render_thread_on() else "safe"

# Kerne, auf denen der Prozess laufen darf (taskset; Linux /proc/self/status Cpus_allowed_list), sonst "alle"
static func _cpus_allowed() -> String:
	var f = FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return "alle"
	while not f.eof_reached():
		var l = f.get_line()
		if l.begins_with("Cpus_allowed_list:"):
			return l.trim_prefix("Cpus_allowed_list:").strip_edges()
	return "alle"

static func _rss_mb() -> float:
	var f = FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return 0.0
	while not f.eof_reached():
		var l = f.get_line()
		if l.begins_with("VmRSS:"):
			return float(l.trim_prefix("VmRSS:").strip_edges().split(" ")[0]) / 1024.0
	return 0.0

# Ganze Zahl mit Tausender-Punkt
static func _int(v: float) -> String:
	var s = str(int(roundf(v)))
	var neg = s.begins_with("-")
	if neg:
		s = s.substr(1)
	var o = ""
	while s.length() > 3:
		o = "." + s.right(3) + o
		s = s.left(s.length() - 3)
	return ("-" if neg else "") + s + o
