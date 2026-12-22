extends SceneTree

# ====================================================
# Effekt-Prüfstand (Performance-Fahrplan-2 P8): Fertigkeiten wie im Spiel zaubern und je Zauber messen, was ruckelt.
#   godot [--rendering-driver vulkan | --rendering-method gl_compatibility] --path <Projekt> -s res://game/tests/fx_bench.gd
#         -- --port=<Server> [--server_dir=<user://...>] [--out=<Datei.json>] [--plays=3] [--fx_store=aus] [--vsync=aus]
# --vsync=aus: ohne V-Sync zeigt die Bildzeit die echte Last (mit V-Sync ist jedes Bild mindestens 16,7 ms); dazu je Zauber die
# mittlere Bildzeit vorher (ruhig) und während der ersten 2 s des Effekts.
# Braucht einen Testserver mit debug_commands (wie der Welt-Test) und die importierte s9.
# Standplatz (Hinweis des Spielers: "du stehst vor einer Wand und die Fähigkeiten erreichen die Monster nicht"): je Zauber ein
# lebendes Monster mit einem Platz RANGE m daneben, an dem Boden ist (höchstens 3 m über / unter dem Monster) und die
# Sichtlinie (Kopf -> Monster) frei ist; Treffer der Fertigkeit werden gezählt (Meldung hit), ein Angriff ohne Treffer ist ein
# Problem.
# Ablauf: Konto und Figur (menschlicher Magier mit Novizen-Magiestab, Stufe 80) im echten Client (Login-Bildschirm, Welt s9,
# Effekt-Vorrat wie im Spiel), dazu eine zweite Sitzung: menschliche Kriegerin mit Schwert neben ihm (die Effekte einer
# fremden Klasse, "Barde neben dem Werwolf"; eine Bardin ginge nicht - Elfen starten in s10). Je Fertigkeit PLAYS Mal: Abklingzeiten weg / HP und MP voll (debug_refresh), nächstes lebende
# Monster als Ziel, zaubern (eigene: world_screen _start_skill wie die Schnellleiste; Kriegerin: skill_cast über ihre Sitzung),
# dann WATCH_MS lang jedes Bild messen:
#   längstes Bild, Bilder über 33 / 50 ms, Summe über 16,7 ms ("Ruckel-ms"), Zeit im Skript-Takt (Performance TIME_PROCESS,
#   höchstens), Pipeline-Übersetzungen der Grafikkarte (RenderingServer RENDERING_INFO_PIPELINE_COMPILATIONS_* je Art),
#   nachgeladene GFX / Klänge (attack_fx.gd late_loads), gebaute GFX, Knoten (höchstens), VRAM.
# Ausgabe: je Zauber eine Zeile "PRUEFSTAND: ..." und eine JSON-Datei (--out, Vorgabe user://effekt_pruefstand.json) mit
# System (Grafikkarte, Treiber, Renderer, Effekt-Vorrat) und allen Zeilen. Ende: "PRUEFSTAND OK" (Exit 0) bzw.
# "PRUEFSTAND FEHLER" (Exit 1, wenn etwas nicht zu messen war).
# ====================================================

const Settings = preload("../common/settings.gd")
const Proto = preload("../common/protocol.gd")
const Net = preload("../common/net.gd")
const Session = preload("../client/session.gd")
const LoginScreen = preload("../client/login_screen.gd")
const PASSWORD = "pruefstand-123"
const LOOK = {"face": 0, "mask": 0, "hair": 1, "skin": 0, "hair_color": 0x902E1E}
const STAFF = 15452 # Novizen-Magiestab
const SWORD = 15612 # Schwert der Kriegerin
const LEVEL = 80
const BOAR = 14563 # Wildschwein: Feld bei s9 (Ort über quest_where wie die Autoroute)
const WATCH_MS = 4000
const RANGE = 12.0 # m: so nah stellt sich der Magier an sein Ziel
const MELEE = 2.5 # m: so nah stellt sich die Kriegerin (Nahkampf)
# [ID, Name, Stufe, ohne Ziel]
# (Donnerschlag 156 und Eisfurie 256 - Fläche um das Ziel - setzt der Server noch nicht ein: skill_cast.gd usable)
const MAGE = [[154, "Feuerball", 6, false], [155, "Eispfeil", 8, false], [5235, "Arktische Wut", 1, false],
	[159, "Finsterer Schutz", 5, true]]
const BARD = [[122, "Hieb (Kriegerin)", 6, false], [124, "Blitzschläger (Kriegerin)", 8, false], [126, "Böser Wächter (Kriegerin)", 6, false]]
const PIPE = {"Zeichnen": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW,
	"Oberfläche": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
	"Netz": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH,
	"Spezialisierung": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION,
	"2D": RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS}

var ls
var port = Proto.DEFAULT_PORT
var plays = 3
var out_path = "user://effekt_pruefstand.json"
var rows: Array = []
var problems: Array = []
var vsync_off = false
var hits: Array = [] # [src, skill, dst] aus den Meldungen hit
var bard_id = 0


func _initialize() -> void:
	var args = Settings.user_args()
	port = int(args.get("port", str(Proto.DEFAULT_PORT)))
	plays = maxi(1, int(args.get("plays", "3")))
	out_path = str(args.get("out", out_path))
	vsync_off = str(args.get("vsync", "")) == "aus"
	var game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	create_timer(1500.0).timeout.connect(func(): _end())
	_run.call_deferred(game)

func _run(game: Node) -> void:
	await _frames(5)
	ls = game.get_node_or_null("Login")
	if ls == null:
		problems.append("kein Login im Spielstil (Spieldaten?)")
		_end()
		return
	var acc = "Pf_%05d" % (randi() % 100000)
	await ls.session.register(acc, PASSWORD)
	ls.dlg_login.set_text("DEFAULT_Txt_Account", acc)
	ls.dlg_login.set_text("Txt_PassWord", PASSWORD)
	ls._on_login_command("Btn_Login")
	await _until(func(): return ls.state == LoginScreen.State.SELECT_CHAR and ls.chars.dlg_list.visible, 30.0)
	var r = await ls.session.create_char("Magier%04d" % (randi() % 10000), 1, 5, 0, LOOK)
	if r["code"] != Proto.Code.OK:
		problems.append("Figur nicht angelegt: %s" % Proto.text(r["code"]))
		_end()
		return
	await ls.chars.refresh()
	ls.chars.show_list()
	ls.chars._on_enter_command("Btn_EnterWorld")
	await _until(func(): return ls.world != null and ls.world.ready_in_world, 120.0)
	var w = ls.world
	if w == null or not w.ready_in_world:
		problems.append("Welt nicht geladen")
		_end()
		return
	if vsync_off: # nach dem Start: main.gd setzt V-Sync aus den Einstellungen
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	print("PRUEFSTAND: Welt geladen - %s, V-Sync %s" % [_system(w), "aus" if vsync_off else "wie eingestellt"])
	ls.session.net.pushed.connect(func(what, d): if what == "hit": hits.append([int(d.get("src", 0)), int(d.get("skill", 0)), int(d.get("dst", 0))]))
	# Magier: Stufe 80, Stab, Fertigkeiten
	await ls.session.debug_char(LEVEL, 0, 0)
	await _arm(ls.session, w, STAFF)
	for s in MAGE:
		await ls.session.debug_skill(int(s[0]), int(s[2]))
	await _until(func(): return MAGE.all(func(x): return w.skill_info.has(str(x[0]))), 10.0)
	# Kriegerin daneben (fremde Klasse)
	var bard = await _second_player(w)
	if bard == null:
		problems.append("Kriegerin nicht in der Welt")
	# wo die Monster wirklich sind (Hinweis des Spielers): Ort der Wildschweine vom Server wie die Autoroute
	var wq = await ls.session.quest_where("mon", BOAR, 0)
	if wq["code"] == Proto.Code.OK:
		var bp: Array = wq["data"]["pos"]
		await ls.session.debug_pos(Vector3(float(bp[0]), float(bp[1]) + 0.5, float(bp[2]) + 6.0))
		await _until(func(): return w.npcs.values().any(func(n): return is_instance_valid(n) and n.tid == BOAR and not n.dead), 10.0)
		if bard != null:
			await bard.debug_pos(Vector3(float(bp[0]) + 1.5, float(bp[1]) + 0.5, float(bp[2]) + 6.0))
	else:
		problems.append("Ort der Wildschweine unbekannt (%s)" % Proto.text(wq["code"]))
	await _frames(30)
	for s in MAGE:
		for n in plays:
			await _cast(w, ls.session, s, n + 1, null)
	if bard != null:
		for s in BARD:
			for n in plays:
				await _cast(w, bard, s, n + 1, bard)
	_save(w)
	_end()

# Waffe in die Tasche (Testbefehl) und anlegen
func _arm(s, w, item: int) -> void:
	var g = await s.debug_item(item, 1)
	if g["code"] == Proto.Code.OK:
		await s.equip(int(g["data"].get("pos", 0)))
	if w != null:
		await _frames(20) # Modell mit Waffe neu (Aktionen der Waffe)

func _second_player(w):
	var branch = Node.new()
	branch.name = "Kriegerin"
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var g = Node.new()
	g.name = "Game"
	branch.add_child(g)
	var n = Net.new()
	n.name = "Net"
	g.add_child(n)
	var s = Session.new()
	s.name = "Session"
	s.port = port
	g.add_child(s)
	var acc = "Pb_%05d" % (randi() % 100000)
	await s.register(acc, PASSWORD)
	var r = await s.login(acc, PASSWORD)
	if r["code"] != Proto.Code.OK:
		return null
	r = await s.create_char("Krieg%04d" % (randi() % 10000), 1, 1, 1, LOOK) # Namen höchstens 12 Zeichen
	r = await s.enter_char(r["data"].get("char", {}).get("id", 0))
	if r["code"] != Proto.Code.OK:
		return null
	r = await s.world_ready()
	if r["code"] != Proto.Code.OK:
		return null
	await s.debug_char(LEVEL, 0, 0)
	await _arm(s, null, SWORD)
	for sk in BARD:
		await s.debug_skill(int(sk[0]), int(sk[2]))
	var at: Vector3 = w.player.global_position + Vector3(3.0, 0.0, 0.0)
	await s.debug_pos(at)
	await _until(func(): return not w.remotes.is_empty(), 10.0)
	bard_id = int(w.remotes.keys()[0]) if not w.remotes.is_empty() else 0
	return s

# Lebendes Monster mit Standplatz (Boden, freie Sicht) -> [Monster, Platz] oder []; die nächsten zuerst
func _target(w, from: Vector3, dist: float = RANGE) -> Array:
	# nur Wildschweine (Hinweis des Spielers; das nächste "Monster" war 20773, ein unsichtbares, nicht wählbares Hilfsobjekt)
	var mons = w.npcs.values().filter(func(n): return is_instance_valid(n) and n.monster and not n.dead and n.tid == BOAR)
	mons.sort_custom(func(a, b): return a.global_position.distance_to(from) < b.global_position.distance_to(from))
	var space = w.get_world_3d().direct_space_state
	for m in mons.slice(0, 40):
		var to: Vector3 = m.global_position
		for k in 12:
			var ang = TAU * k / 12.0
			var xz = to + Vector3(cos(ang), 0.0, sin(ang)) * dist
			var hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(xz + Vector3(0, 30, 0), xz - Vector3(0, 30, 0), 1))
			if hit.is_empty():
				continue
			var ground: Vector3 = hit["position"]
			if absf(ground.y - to.y) > 3.0:
				continue # Dach, Mauerkrone oder Senke
			var los = PhysicsRayQueryParameters3D.create(ground + Vector3(0, 1.6, 0), to + Vector3(0, 1.0, 0), 1)
			if space.intersect_ray(los).is_empty():
				return [m, ground]
	return []

# Ein Zauber: Ziel suchen und hinstellen, zaubern, WATCH_MS messen
func _cast(w, s, skill: Array, play: int, bard) -> void:
	await s.debug_refresh()
	if bard == null:
		w.cooldowns.clear()
	var caster_pos: Vector3 = w.player.global_position
	var t = null
	if not skill[3]:
		var found = _target(w, caster_pos, MELEE if bard != null else RANGE)
		if found.is_empty():
			problems.append("%s: kein Monster mit freier Sicht" % skill[1])
			return
		t = found[0]
		var stand: Vector3 = found[1]
		if bard == null:
			await ls.session.debug_pos(stand) # der Magier zaubert selbst
		else: # der Magier schaut aus 6 m zu, die Kriegerin steht am Ziel
			var back = (stand - t.global_position) * Vector3(1, 0, 1)
			await ls.session.debug_pos(stand + (back.normalized() if back.length() > 0.1 else Vector3(1, 0, 0)) * 6.0)
		await _frames(10)
		if bard != null:
			await bard.debug_pos(stand)
			await create_timer(1.5).timeout # die Sicht des Servers (npc_seen) erneuert sich etwa jede Sekunde
		await _frames(15)
		if not is_instance_valid(t) or t.dead:
			problems.append("%s: Ziel vor dem Zaubern weg" % skill[1])
			return
	var idle = 0.0 # mittlere Bildzeit vorher (ruhig)
	var li = Time.get_ticks_usec()
	for i in 30:
		await process_frame
	idle = (Time.get_ticks_usec() - li) / 30000.0
	var h0 = hits.size()
	var m0 = w.hud.chat_lines.size() if w.hud != null else 0
	var res = [null]
	var c0 = _counters(w)
	var frames: Array = []
	var at: Array = [] # ms seit dem Zaubern je Bild
	var procs: Array = [] # Skript-Takt je Bild
	var proc_max = 0.0
	var nodes_max = 0
	var last = Time.get_ticks_usec()
	var t0 = Time.get_ticks_msec()
	if bard == null:
		if t != null:
			w.select_target(t.id)
		w._start_skill(int(skill[0]), w.my_id if skill[3] else t.id)
	else:
		var go = func(): res[0] = await bard.skill_cast(int(skill[0]), t.id if t != null else 0)
		go.call()
	while Time.get_ticks_msec() - t0 < WATCH_MS:
		await process_frame
		var now = Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		at.append(Time.get_ticks_msec() - t0)
		last = now
		procs.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		proc_max = maxf(proc_max, procs[-1])
		nodes_max = maxi(nodes_max, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
	var c1 = _counters(w)
	# das erste Bild enthält den Zauber-Aufruf selbst (Aktion, Hand-GFX, Anfrage) - es zählt mit
	var worst = 0.0
	var worst_at = 0
	var worst_proc = 0.0
	var over33 = 0
	var over50 = 0
	var stutter = 0.0
	for i in frames.size():
		var f: float = frames[i]
		if f > worst:
			worst = f
			worst_at = int(at[i])
			worst_proc = float(procs[i])
		if f > 33.0:
			over33 += 1
		if f > 50.0:
			over50 += 1
		stutter += maxf(0.0, f - 16.7)
	var busy = [] # Bildzeiten der ersten 2 s
	for i in frames.size():
		if int(at[i]) <= 2000:
			busy.append(frames[i])
	var busy_avg = busy.reduce(func(a, x): return a + x, 0.0) / maxf(1.0, busy.size())
	var pipes = {}
	var pipe_sum = 0
	for k in PIPE:
		pipes[k] = int(c1["pipe"][k]) - int(c0["pipe"][k])
		pipe_sum += int(pipes[k])
	var late: Array = c1["late"].slice(c0["late"].size())
	var src = bard_id if bard != null else int(w.my_id)
	var landed = hits.slice(h0).filter(func(x): return int(x[0]) == src and int(x[1]) == int(skill[0])).size()
	var said: Array = w.hud.chat_lines.slice(m0).map(func(l): return str(l).left(80)) if w.hud != null else []
	if res[0] is Dictionary and int(res[0].get("code", 0)) != Proto.Code.OK:
		said.append("Kriegerin: " + Proto.text(int(res[0]["code"])))
	if not skill[3] and landed == 0:
		problems.append("%s %d. Mal: kein Treffer (Ziel %d in %.1f m; Meldungen %s)" % [skill[1], play, int(t.tid) if is_instance_valid(t) else 0,
			t.global_position.distance_to(w.player.global_position) if is_instance_valid(t) else -1.0, str(said.slice(0, 3))])
	var row = {"skill": skill[0], "name": skill[1], "play": play, "worst_ms": snappedf(worst, 0.1), "worst_at_ms": worst_at,
		"worst_process_ms": snappedf(worst_proc, 0.1), "idle_avg_ms": snappedf(idle, 0.01), "busy_avg_ms": snappedf(busy_avg, 0.01), "over33": over33, "over50": over50,
		"stutter_ms": int(stutter), "process_max_ms": snappedf(proc_max, 0.1), "pipelines": pipes, "pipelines_sum": pipe_sum,
		"late_loads": late.map(func(x): return [str(x[0]).get_file(), snappedf(float(x[1]), 0.1)]), "built": int(c1["built"]) - int(c0["built"]),
		"nodes_max": nodes_max, "nodes_before": int(c0["nodes"]), "vram_mb": int(c1["vram"]), "hits": landed, "messages": said,
		"target_tid": int(t.tid) if t != null and is_instance_valid(t) else 0}
	rows.append(row)
	print("PRUEFSTAND: %-30s %d. Mal: Bild ruhig %.2f / im Effekt %.2f ms, längstes Bild %6.1f ms (nach %d ms, Takt darin %.1f ms), >33 ms %d, >50 ms %d, Ruckel %5d ms, Treffer %d, Takt max %5.1f ms, Pipelines %d %s, nachgeladen %d %s, Knoten %d -> %d, VRAM %d MB" % [
		skill[1], play, idle, busy_avg, worst, worst_at, worst_proc, over33, over50, int(stutter), landed, proc_max, pipe_sum, str(pipes), late.size(), str(row["late_loads"].slice(0, 3)),
		int(c0["nodes"]), nodes_max, int(c1["vram"])])

func _counters(w) -> Dictionary:
	var pipe = {}
	for k in PIPE:
		pipe[k] = int(RenderingServer.get_rendering_info(PIPE[k]))
	return {"pipe": pipe, "late": w.attack_fx.late_loads.duplicate() if w.attack_fx != null else [],
		"built": int(w.attack_fx.built) if w.attack_fx != null else 0, "nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"vram": int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576)}

func _system(w) -> String:
	var store = ls.fx_store if ls != null else null
	return "Grafikkarte %s (%s), Treiber %s, Renderer %s, Anzeige %s, Effekt-Vorrat %s (%d GFX, %d ms)" % [
		RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor(),
		" ".join(OS.get_video_adapter_driver_info()), RenderingServer.get_current_rendering_method(), DisplayServer.get_name(),
		store.mode if store != null else "-", int(store.counts["gfx"]) if store != null else 0, store.ms if store != null else 0]

func _save(w) -> void:
	var store = ls.fx_store if ls != null else null
	var d = {"time": Time.get_datetime_string_from_system(), "system": _system(w), "gpu": RenderingServer.get_video_adapter_name(),
		"renderer": RenderingServer.get_current_rendering_method(), "display": DisplayServer.get_name(),
		"fx_store": {"mode": store.mode if store != null else "-", "gfx": int(store.counts["gfx"]) if store != null else 0,
		"ms": store.ms if store != null else 0, "counts": store.counts if store != null else {}}, "rows": rows, "problems": problems}
	var f = FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d, "\t") + "\n")
		f.close()
	print("PRUEFSTAND: gespeichert in %s" % ProjectSettings.globalize_path(out_path))

func _end() -> void:
	for p in problems:
		print("PRUEFSTAND: Problem - ", p)
	var ok = problems.is_empty() and not rows.is_empty()
	print("PRUEFSTAND OK (%d Zauber gemessen)" % rows.size() if ok else "PRUEFSTAND FEHLER (%d Zauber, %d Probleme)" % [rows.size(), problems.size()])
	quit(0 if ok else 1)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _until(cond: Callable, seconds: float = 10.0) -> void:
	var end = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end:
		await process_frame
