extends SceneTree

# ====================================================
# Test der Figuren-Animationen wie im Original (Performance-Fahrplan 4, W7), ohne Server:
#   godot [--headless] --path <Projekt> -s res://game/tests/anim_test.gd
# .ecm-Durchläufe (ecm_importer.gd action_loops): Adler-Berserker 休闲 / 休闲1 einmal, 行走 / 战斗站立 endlos, kein 站立;
#   LoopCount der ganzen Aktion mal LoopMinNum / LoopMaxNum, -1 irgendwo = endlos, alte Form (LoopCount je Grundaktion).
# world_npc.gd mit echten Modellen (zur Laufzeit gebaut, Zeit von Hand weitergeschoben):
#   Adler-Berserker (ohne 站立): steht in der Ruhelage statt 休闲 in Dauerschleife; als Monster in 30 s genau 2 Leerlauf-
#   Bewegungen (alle 15 s), als NPC genau 1 (alle 25 s), dazwischen läuft nichts (letztes Bild gehalten); nach dem Gehen
#   (行走 endlos) zurück in die Ruhelage; Treffer 受伤1 - 3 zufällig (nur vorhandene); Angriff: Monster würfeln
#   普通攻击1 / 2, NPCs nur 1.
#   Adler-Prätorianer (站立 endlos): steht mit 站立 in Schleife. Fern-Mumie (站立 einmal laut .ecm): spielt 站立 einmal, hält.
#   Holzpfahl (nur 动作): als Sammelpunkt 动作, als Monster die Ruhelage (das Original spielt nur 站立).
# Map-Modell (angelica_world_model.gd): 休闲 (einmal) endet und hält, 行走 (endlos) läuft weiter - mit AnimationPlayer und GPU.
# Mit Fenster: Schalter der Animation (anim_view.gd) - vor der Kamera läuft der AnimationPlayer, hinter ihr ruht er;
#   ohne Fenster läuft er immer (kein Schalter).
# Ruhender Takt: ein stehender NPC schaltet _process ab, wacht zur Leerlauf-Bewegung auf (Zeitgeber), schläft danach wieder
#   und wacht bei move_to sofort. Schatten der Figuren (world_screen.gd figure_shadow, nur unter 30 m): aus nimmt allen
#   Netzen das Schatten-Bit, an gibt es zurück.
# Die NPC-Prüfungen laufen zweimal: mit Godots AnimationPlayer (GpuAnim.enabled aus) und auf der GPU (W5,
# angelica_gpu_anim.gd; Uhr von Hand). Dazu GPU: übernommen (Netze ohne Skin, GPU-Shader), Haken-Lage gegen das Skelett des
# AnimationPlayers, Haken folgen (sync_hooks), Zurücksetzen der Uhr; mit Fenster Pixel-Vergleich GPU gegen Skelett.
# Ende: "ANIMATIONS-TEST OK" (Exit 0) oder "ANIMATIONS-TEST FEHLER" (Exit 1).
# ====================================================

const Importer = preload("res://addons/PWE-Manager/ECM/ecm_importer.gd")
const WorldModel = preload("res://addons/PWE-Manager/MAP/angelica_world_model.gd")
const WorldNpc = preload("../client/world_npc.gd")
const AnimView = preload("../client/anim_view.gd")
const ModelLight = preload("res://addons/PWE-Manager/ECM/angelica_model_light.gd")
const GpuAnim = preload("res://addons/PWE-Manager/ECM/angelica_gpu_anim.gd")
const DATA = "res://Stock-PWE-Client"
const ADLER = "models/npcs/怪物/精英/雄鹰狂战士/雄鹰狂战士.ecm" # Adler-Berserker: kein 站立, aber "战立"
const PRAETORIANER = "models/npcs/怪物/精英/雄鹰侍卫/雄鹰侍卫.ecm" # 站立 endlos
const MUMIE = "models/npcs/怪物/不死生物/法老木乃伊远程/法老木乃伊远程.ecm" # 站立 / 行走 einmal
const PFAHL = "models/npcs/怪物/可破坏物品/木桩1/木桩1.ecm" # nur 动作
const STEP = 0.05

var checks = 0
var failures = 0
var imp
var scenes = {}
var mode = "" # Kennung vor den NPC-Prüfungen ("Player: " / "GPU: ")


func _initialize() -> void:
	_run.call_deferred()

func _check(text: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print(("  OK     " if ok else "  FEHLER ") + mode + text)

func _run() -> void:
	imp = Importer.new(DATA)
	_loops_data()
	for p in [ADLER, PRAETORIANER, MUMIE, PFAHL]:
		var r = imp.build_ecm(imp.find_game_file(p))
		if r.has("error"):
			_check("Modell %s gebaut (%s)" % [p.get_file(), r["error"]], false)
			_finish()
			return
		var packed = PackedScene.new()
		packed.pack(r["root"])
		r["root"].free()
		scenes[p] = packed
	GpuAnim.Uhr.manual = true
	GpuAnim.Bank.background = false # ohne Bilder: Aktionen sofort; im Hintergrund wie im Spiel: _gpu_prebake
	for gpu in [false, true]:
		GpuAnim.enabled = gpu
		mode = "GPU: " if gpu else "Player: "
		_stand_rest()
		_idle_rate(true, 2)
		_idle_rate(false, 1)
		_walk_back()
		_hurt_attack()
		_stands()
	_gpu_adopted()
	_gpu_hooks()
	_gpu_rebase()
	GpuAnim.Bank.background = true
	await _gpu_prebake()
	await _gpu_pixels()
	GpuAnim.Uhr.manual = false
	GpuAnim.enabled = false
	await _map_model()
	await _view()
	GpuAnim.enabled = true
	await _sleep()
	_shadows()
	_finish()

func _finish() -> void:
	print("ANIMATIONS-TEST %s (%d Prüfungen)" % ["OK" if failures == 0 else "FEHLER", checks])
	quit(0 if failures == 0 else 1)

# ----------------------------------------------------
func _loops_data() -> void:
	var l = imp.action_loops(imp.read_ecm(imp.find_game_file(ADLER)))
	_check("Adler-Berserker: Durchläufe aus der .ecm (休闲 %s, 休闲1 %s, 行走 %s, 战斗站立 %s, 站立 fehlt %s)" % [
		str(l.get("休闲")), str(l.get("休闲1")), str(l.get("行走")), str(l.get("战斗站立")), str(not l.has("站立"))],
		l.get("休闲") == [1, 1] and l.get("休闲1") == [1, 1] and l.get("行走") == [-1, -1] and l.get("战斗站立") == [-1, -1]
		and not l.has("站立"))
	var syn = {"actions": [
		{"name": "a", "loops": 2, "base": ["x"], "base_loops": [[2, 3]]},
		{"name": "b", "loops": -1, "base": ["x", "y"], "base_loops": [[1, 1], [1, 1]]},
		{"name": "c", "loops": 1, "base": ["x"], "base_loops": [[1, -1]]},
		{"name": "d", "loops": 1, "base": [], "base_loops": []}]}
	var s = imp.action_loops(syn)
	_check("Durchläufe: LoopCount 2 x [2, 3] = %s, LoopCount -1 = %s, LoopMaxNum -1 = %s, ohne Grundaktion fehlt %s" % [
		str(s.get("a")), str(s.get("b")), str(s.get("c")), str(not s.has("d"))],
		s.get("a") == [4, 6] and s.get("b") == [-1, -1] and s.get("c") == [-1, -1] and not s.has("d"))

# NPC mit Modell p aufstellen; Zeit läuft nur über _tick
func _npc(p: String, monster: bool, mine: bool = false) -> Node3D:
	var n = WorldNpc.new()
	var info = {"scale": 1.0, "title": "", "mine": mine}
	if monster:
		info["size"] = 1.0
	n.setup([1, 1, 0.0, 0.0, 0.0, 0.0, 1, []], info, scenes[p], "Test", Color.WHITE)
	root.add_child(n)
	n.set_process(false)
	if n.anim != null and n.fig == null:
		n.anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		n.anim.process_mode = Node.PROCESS_MODE_INHERIT
	if GpuAnim.enabled != (n.fig != null):
		_check("%s auf der GPU: %s (erwartet %s)" % [p.get_file(), str(n.fig != null), str(GpuAnim.enabled)], false)
	return n

func _tick(n: Node3D, dt: float) -> void:
	n._process(dt)
	if n.fig != null:
		GpuAnim.tick(dt)
	elif n.anim != null:
		n.anim.advance(dt)

func _stand_rest() -> void:
	var n = _npc(ADLER, true)
	_check("Adler-Berserker ohne 站立 steht in der Ruhelage (spielt '%s', früher 休闲 in Schleife)" % n.act_now(),
		n.act_now() == WorldNpc.ACT_REST and n._has(WorldNpc.ACT_REST))
	n.free()

# in 30 s als Monster / NPC: Zahl der Leerlauf-Bewegungen und wie lange überhaupt eine lief
func _idle_rate(monster: bool, want: int) -> void:
	var n = _npc(ADLER, monster)
	var c0 = n._idle_c
	n._idle_c = 0.5 # fest statt gewürfelt: erste Bewegung nach 14,5 s (Monster) bzw. 24,5 s (NPC)
	var starts = 0
	var busy = 0.0
	var was = false
	for i in int(30.0 / STEP):
		_tick(n, STEP)
		var on = n.act_now() in WorldNpc.ACT_IDLES
		if on and not was:
			starts += 1
		if on:
			busy += STEP
		was = on
	var longest = maxf(n._len("休闲"), n._len("休闲1"))
	var start_max = WorldNpc.IDLE_START_NPC + (WorldNpc.IDLE_START_MONSTER if monster else 0.0)
	_check("%s: %d Leerlauf-Bewegungen in 30 s (erwartet %d, alle %d s), Leerlauf lief %.1f s (höchstens %.1f s), Startwert %.1f s (< %.0f)" % [
		"Monster" if monster else "NPC", starts, want, int(WorldNpc.IDLE_MONSTER if monster else WorldNpc.IDLE_NPC), busy,
		want * longest + STEP, c0, start_max], starts == want and busy <= want * longest + STEP * 2 and c0 >= 0.0 and c0 < start_max)
	n.free()

func _walk_back() -> void:
	var n = _npc(ADLER, true)
	n.move_to(Vector3.ZERO, Vector3(0, 0, 3), 1.0)
	_tick(n, STEP)
	var walking = n.act_now() == "行走" and n._act_n < 0
	for i in int(3.5 / STEP):
		_tick(n, STEP)
	var sk = n.model.get_node("Skeleton3D") as Skeleton3D
	var off = 0.0
	for b in sk.get_bone_count():
		if n.fig != null: # GPU: Lage aus der Bank gegen die Ruhelage (das Skelett selbst steht still)
			off = maxf(off, n.fig.bone_pose(b).origin.distance_to(sk.get_bone_global_rest(b).origin))
		else:
			off = maxf(off, sk.get_bone_pose_rotation(b).angle_to(sk.get_bone_rest(b).basis.get_rotation_quaternion()))
	_check("Gehen (行走 endlos %s), angekommen zurück in der Ruhelage (spielt '%s', größte Abweichung %.3f)" % [
		str(walking), n.act_now(), off], walking and n.act_now() == WorldNpc.ACT_REST and off < 0.01)
	n.free()

func _hurt_attack() -> void:
	var n = _npc(ADLER, true)
	var hurt = {}
	for i in 40:
		n._idle_end = 0.0
		n.target = null
		n.play_hurt()
		hurt[n.act_now()] = true
	_check("Treffer 受伤1 - 3 zufällig, nur vorhandene (%s)" % ", ".join(hurt.keys()),
		hurt.has("受伤1") and hurt.has("受伤2") and not hurt.has("受伤3") and hurt.keys().all(func(k): return k in ["受伤1", "受伤2", "战斗站立"]))
	var mon = {}
	for i in 30:
		mon[n.play_attack()] = true
	n.free()
	var npc = _npc(ADLER, false)
	var npc_acts = {}
	for i in 30:
		npc_acts[npc.play_attack()] = true
	npc.free()
	_check("Angriff: Monster würfeln (%s), NPCs nur 普通攻击1 (%s)" % [", ".join(mon.keys()), ", ".join(npc_acts.keys())],
		mon.has("普通攻击1") and mon.has("普通攻击2") and npc_acts.keys() == ["普通攻击1"])

func _stands() -> void:
	var p = _npc(PRAETORIANER, true)
	p._idle_c = 0.0 # sonst gewürfelt bis 14 s: die Leerlauf-Bewegung nach 15 s fiele manchmal in den Test
	for i in 40:
		_tick(p, STEP)
	_check("Adler-Prätorianer steht mit 站立 in Schleife (spielt '%s', endlos %s)" % [p.act_now(), str(p._act_n < 0)],
		p.act_now() == "站立" and p._act_n < 0)
	p.free()
	var w = _npc(MUMIE, true)
	w._idle_c = 0.0
	var len = w._len("站立")
	var first = w.act_now()
	for i in int((len + 0.5) / STEP):
		_tick(w, STEP)
	_check("Fern-Mumie: 站立 einmal laut .ecm ('%s', danach spielt %s)" % [first, str(w.act_playing("站立"))],
		first == "站立" and not w.act_playing("站立"))
	w.free()
	var mine = _npc(PFAHL, false, true)
	var mon = _npc(PFAHL, true)
	_check("Holzpfahl: als Sammelpunkt 动作 ('%s'), als Monster Ruhelage ('%s')" % [mine.act_now(), mon.act_now()],
		mine.act_now() == "动作" and mon.act_now() == WorldNpc.ACT_REST)
	mine.free()
	mon.free()

func _map_model() -> void:
	for gpu in [false, true]:
		GpuAnim.enabled = gpu
		mode = "GPU: " if gpu else "Player: "
		Engine.time_scale = 8.0
		var a = WorldModel.new()
		a.Model_Scene = scenes[ADLER]
		a.Action_Name = "休闲"
		var b = WorldModel.new()
		b.Model_Scene = scenes[PRAETORIANER]
		b.Action_Name = "行走"
		root.add_child(a)
		root.add_child(b)
		var end = Time.get_ticks_msec() + 900 # 900 ms x 8 = 7,2 s Spielzeit (休闲 3,3 s)
		while Time.get_ticks_msec() < end:
			await process_frame
		Engine.time_scale = 1.0
		var on_gpu = a.gpu_figure() != null and b.gpu_figure() != null
		_check("Map-Modell: 休闲 (einmal) endet und hält (spielt %s), 行走 (endlos) läuft weiter (%s), auf der GPU %s" % [
			str(a.playing()), str(b.playing()), str(on_gpu)],
			a.animation_player() != null and not a.playing() and b.playing() and on_gpu == gpu)
		a.free()
		b.free()
	GpuAnim.enabled = false
	mode = ""

func _view() -> void:
	var n = WorldNpc.new()
	n.setup([1, 1, 0.0, 0.0, 0.0, 0.0, 1, []], {"scale": 1.0, "title": "", "size": 1.0}, scenes[ADLER], "Test", Color.WHITE)
	root.add_child(n)
	if DisplayServer.get_name() == "headless":
		_check("ohne Fenster: kein Schalter, die Animation läuft (%s)" % str(n.anim.can_process()),
			n._view == null and n.anim.can_process())
		n.free()
		return
	var cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.position = Vector3(0, 1.5, 6)
	cam.look_at(Vector3(0, 1, 0))
	for i in 6:
		await process_frame
	var seen = n.anim.can_process()
	var counted = AnimView.count(self)
	n.position = Vector3(0, 0, 30) # hinter der Kamera
	for i in 6:
		await process_frame
	var hidden = not n.anim.can_process()
	n.position = Vector3.ZERO
	for i in 6:
		await process_frame
	_check("Schalter: vor der Kamera läuft die Animation (%s, gezählt %s), dahinter ruht sie (%s), wieder davor läuft sie (%s)" % [
		str(seen), str(counted), str(hidden), str(n.anim.can_process())], seen and hidden and n.anim.can_process() and counted == [1, 1])
	n.free()
	cam.free()

func _sleep() -> void:
	var n = WorldNpc.new()
	n.setup([1, 1, 0.0, 0.0, 0.0, 0.0, 1, []], {"scale": 1.0, "title": "", "size": 1.0}, scenes[ADLER], "Test", Color.WHITE)
	root.add_child(n)
	n._idle_c = WorldNpc.IDLE_MONSTER - 1.0 # nächste Leerlauf-Bewegung in 1 s
	Engine.time_scale = 8.0
	for i in 4:
		await process_frame
	var slept = not n.is_processing()
	var idle = false
	var end = Time.get_ticks_msec() + 600 # 600 ms x 8 = 4,8 s Spielzeit
	while Time.get_ticks_msec() < end and not idle:
		await process_frame
		idle = n.act_now() in WorldNpc.ACT_IDLES
	end = Time.get_ticks_msec() + 1200
	while Time.get_ticks_msec() < end and n.is_processing():
		await process_frame
	var again = not n.is_processing()
	n.move_to(Vector3.ZERO, Vector3(0, 0, 2), 1.0)
	var woke = n.is_processing()
	Engine.time_scale = 1.0
	_check("Ruhender Takt: stehend aus (%s), Leerlauf kommt trotzdem (%s), danach wieder aus (%s), move_to weckt (%s)" % [
		str(slept), str(idle), str(again), str(woke)], slept and idle and again and woke)
	n.free()

func _shadows() -> void:
	var WS = load("res://game/client/world_screen.gd")
	var m = scenes[PRAETORIANER].instantiate()
	ModelLight.cast_shadow(m)
	var geo = m.find_children("*", "GeometryInstance3D", true, false)
	var before = geo.filter(func(g): return g.layers & ModelLight.SHADOW_LAYER).size()
	WS.figure_shadow(m, false)
	var off = geo.filter(func(g): return g.layers & ModelLight.SHADOW_LAYER).size()
	WS.figure_shadow(m, true)
	var on = geo.filter(func(g): return g.layers & ModelLight.SHADOW_LAYER).size()
	_check("Figuren-Schatten: %d Netze werfen, aus %d, wieder an %d (Grenze %.0f m)" % [before, off, on, WS.FIGURE_SHADOW_RANGE],
		before > 0 and off == 0 and on == before and WS.FIGURE_SHADOW_RANGE == 30.0)
	m.free()

# ----------------------------------------------------
# GPU (W5)
func _gpu_adopted() -> void:
	mode = "GPU: "
	GpuAnim.enabled = true
	var n = _npc(PRAETORIANER, true)
	_bake_done(n.fig.bank)
	var mis = n.model.find_children("*", "MeshInstance3D", true, false)
	var skinless = mis.all(func(m): return m.skin == null)
	var shaders = true
	for m in mis:
		for s in m.mesh.get_surface_count():
			var mat = m.get_active_material(s)
			shaders = shaders and mat is ShaderMaterial and GpuAnim.DEFINE in mat.shader.code \
				and mat.get_shader_parameter("fig_bones") is ImageTexture
	var bank = GpuAnim.bank_of(scenes[PRAETORIANER])
	_check("übernommen: %d Netze ohne Skin (%s), GPU-Shader (%s), AnimationPlayer aus (%s), gebacken %s (%d Zeilen, %d KB)" % [
		mis.size(), str(skinless), str(shaders), str(not n.anim.active), ", ".join(bank.actions.keys()), bank.rows, bank.vram() / 1024],
		n.fig != null and skinless and shaders and not n.anim.active and bank.actions.has("站立"))
	n.free()

# Lage eines Hakens und eines Knochens aus der Bank gegen das Skelett des AnimationPlayers zur selben Zeit; einem Haken folgen
func _gpu_hooks() -> void:
	var n = _npc(ADLER, true)
	_bake_done(n.fig.bank)
	n.move_to(Vector3.ZERO, Vector3(0, 0, 30), 1.0)
	for i in 7:
		_tick(n, STEP)
	var sk = n.model.get_node("Skeleton3D") as Skeleton3D
	var bank = n.fig.bank
	var hook = bank.hooks[0] if not bank.hooks.is_empty() else -1
	var bone = bank._bones[bank._bones.size() / 2]
	var ref = scenes[ADLER].instantiate()
	root.add_child(ref)
	var ap = ref.get_node("AnimationPlayer") as AnimationPlayer
	var rsk = ref.get_node("Skeleton3D") as Skeleton3D
	ap.play("行走", 0.0)
	ap.seek(fposmod(GpuAnim.Uhr.now - n.fig._a.w, n._len("行走")), true)
	var e_hook = n.fig.bone_pose(hook).origin.distance_to(rsk.get_bone_global_pose(hook).origin) if hook >= 0 else 1.0
	var e_bone = n.fig.bone_pose(bone).origin.distance_to(rsk.get_bone_global_pose(bone).origin)
	ref.free()
	var ba = BoneAttachment3D.new()
	ba.bone_name = sk.get_bone_name(hook)
	sk.add_child(ba)
	GpuAnim.follow(n.model, hook)
	_tick(n, STEP)
	n.fig.sync_hooks()
	var e_follow = sk.get_bone_global_pose(hook).origin.distance_to(n.fig.bone_pose(hook).origin)
	_check("Haken %s %.1f mm, Knochen %s %.1f mm neben dem Skelett; ihm folgen: Skelett dort %.2f mm daneben, Takt %s" % [
		sk.get_bone_name(hook), e_hook * 1000.0, sk.get_bone_name(bone), e_bone * 1000.0, e_follow * 1000.0,
		str(n.model.get_node_or_null("HakenTakt") != null)],
		e_hook < 0.02 and e_bone < 0.02 and e_follow < 0.001 and n.model.get_node_or_null("HakenTakt") != null)
	n.free()

# Uhr zurücksetzen (float-Genauigkeit): die Aktionen laufen ohne Sprung weiter, eine Einmal-Aktion endet zur selben Zeit
func _gpu_rebase() -> void:
	var n = _npc(PRAETORIANER, true)
	var m = _npc(PRAETORIANER, true)
	_bake_done(n.fig.bank)
	GpuAnim.set_now(GpuAnim.REBASE - 0.5)
	n.fig.play("行走", 0.0, -1)
	var len = n._len("行走")
	m.fig.play("普通攻击1", 0.0, 1)
	var atk = m._len("普通攻击1")
	for i in 20:
		GpuAnim.tick(0.05)
	var e = n.fig.bank.actions["行走"]
	var want = e[0] + fposmod(1.0 / len, 1.0) * e[1]
	var row = n.fig.row()
	var running = m.fig.is_playing("普通攻击1")
	for i in int(atk / 0.05) + 2:
		GpuAnim.tick(0.05)
	_check("Uhr zurückgesetzt (jetzt %.2f s): 行走 bei Zeile %.2f (erwartet %.2f), Angriff lief weiter (%s) und endete (%s)" % [
		GpuAnim.Uhr.now, row, want, str(running), str(not m.fig.is_playing())],
		GpuAnim.Uhr.now < 5.0 and absf(row - want) < 0.01 and running == (atk > 0.5) and not m.fig.is_playing())
	n.free()
	m.free()

# Backen im Hintergrund (H5): der Hauptthread backt nichts; ein neuer Modell-Typ ist unsichtbar, bis der Arbeits-Thread sein
# Stehen hat, und läuft dann, als hätte es gleich begonnen. Eine Aktion, die nicht vorgebacken ist, kommt auf Anfrage
func _gpu_prebake() -> void:
	GpuAnim.clear_banks()
	var n = _npc(MUMIE, true)
	var bank = n.fig.bank
	var hidden = n.fig.mis.all(func(m): return not m.visible) and n.act_now() == "站立"
	GpuAnim.tick(0.3) # vergeht, während gebacken wird
	var end = Time.get_ticks_msec() + 20000
	while not GpuAnim.Uhr.baking.is_empty() and Time.get_ticks_msec() < end:
		await process_frame
	var want = GpuAnim.NPC_ACTIONS.filter(func(a): return bank.has(a))
	var baked = want.filter(func(a): return bank.actions.has(a))
	var stand_ok = n.fig.current == "站立" and n.fig._a.y > 0 and n.fig.mis.all(func(m): return m.visible) and absf(n.act_time() - 0.3) < 0.01
	n.move_to(Vector3.ZERO, Vector3(0, 0, 3), 1.0)
	n.play_attack()
	n.play_hurt()
	var freed = bank.img == null or DisplayServer.get_name() == "headless" # ohne Grafik bleibt die Kopie
	_check("Backen im Hintergrund: %d von %d NPC-Aktionen (%.0f ms), im Hauptthread %d, bis zum Stehen unsichtbar %s, dann sichtbar mit richtiger Zeit %s, Arbeitsspeicher frei %s" % [
		baked.size(), want.size(), bank.worker_ms, bank.sync_bakes, str(hidden), str(stand_ok), str(freed)],
		GpuAnim.Uhr.baking.is_empty() and baked.size() == want.size() and bank.sync_bakes == 0 and hidden and stand_ok and freed)
	# später eine weitere Aktion: Textur von der Grafikkarte zurückgelesen, die alten Zeilen bleiben
	var other = ""
	for a in bank.names:
		if not a in GpuAnim.NPC_ACTIONS and a != GpuAnim.REST and not bank.actions.has(a):
			other = a
			break
	var rows0 = bank.rows
	if other != "":
		n.fig.play(other, 0.0, 1)
		_bake_done(bank)
	var ref = bank._sample("站立", n.model.get_node("Skeleton3D"), n.anim)
	var e = bank.actions["站立"]
	var backs = bank.readbacks
	var px = bank._image().get_pixel(0, int(e[0])) # nach dem Backen wieder frei
	var d = Vector4(px.r, px.g, px.b, px.a).distance_to(Vector4(ref["data"][0], ref["data"][1], ref["data"][2], ref["data"][3]))
	_check("weitere Aktion '%s' danach: zurückgelesen %d, Zeilen %d -> %d, alte Zeile 站立 weicht %.4f ab" % [
		other, backs, rows0, bank.rows, d], other != "" and backs == (0 if DisplayServer.get_name() == "headless" else 1)
		and bank.rows > rows0 and d < 0.01)
	n.free()

# Vorbacken dieser Bank abwarten (ohne Bilder: drain von Hand)
func _bake_done(bank) -> void:
	var end = Time.get_ticks_msec() + 20000
	while not bank.drain() and Time.get_ticks_msec() < end:
		OS.delay_msec(2)

# Mit Fenster: Bild der GPU-Figur gegen das Skelett (AnimationPlayer) zur selben Zeit
func _gpu_pixels() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.position = Vector3(0.6, 1.6, 3.6)
	cam.look_at(Vector3(0, 0.9, 0))
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(sun)
	var env = WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.BLACK
	root.add_child(env)
	var worst = 0.0
	var parts = []
	for act in ["行走", "普通攻击1"]:
		var ref = scenes[PRAETORIANER].instantiate() as Node3D
		root.add_child(ref)
		var ap = ref.get_node("AnimationPlayer") as AnimationPlayer
		var a_len = ap.get_animation(act).length
		var k = maxi(1, int(round(a_len / ap.get_animation(act).step)) * GpuAnim.Bank.oversample)
		var t = a_len * int(k * 0.4) / k # auf einer gebackenen Zeile (dazwischen mischt der Shader Matrizen, Godot dreht)
		ap.play(act, 0.0)
		ap.seek(t, true)
		ap.pause()
		var a = await _shot()
		ref.free()
		var n = _npc(PRAETORIANER, true)
		_bake_done(n.fig.bank) # sonst zeigt sie bis dahin nur das erste Bild der Aktion
		n.label.visible = false
		GpuAnim.set_now(10.0)
		n.fig.play(act, 0.0, -1)
		GpuAnim.set_now(10.0 + t)
		var b = await _shot()
		n.free()
		var d = _diff(a, b)
		worst = maxf(worst, d[0] / maxf(1.0, d[1]))
		parts.append("%s %d von %d" % [act, d[0], d[1]])
	_check("Bild GPU gegen Skelett: abweichende Pixel %s (höchstens 3 %%)" % ", ".join(parts), worst <= 0.03)
	cam.free()
	sun.free()
	env.free()

func _shot() -> Image:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var img = root.get_viewport().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	return img

# -> [Pixel mit > 0,1 Unterschied, Pixel der Figur]
func _diff(a: Image, b: Image) -> Array:
	var n = 0
	var fg = 0
	var bg = Color.BLACK
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca = a.get_pixel(x, y)
			var cb = b.get_pixel(x, y)
			if not ca.is_equal_approx(bg) or not cb.is_equal_approx(bg):
				fg += 1
			if maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b))) > 0.1:
				n += 1
	return [n, fg]
