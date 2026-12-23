extends SceneTree

# ====================================================
# Bildvergleich Vulkan / OpenGL (kein Teil von run_all): baut eine feste Szene und speichert Bildschirmfotos, je Renderer
# ein Lauf mit festem Takt (--fixed-fps: jedes Bild 1/30 s, unabhängig davon, wie lange das Übersetzen der Shader dauert)
# und festem Zufall (seed), damit beide Läufe dieselben Augenblicke zeigen:
#   godot --path <Projekt> --resolution 1280x720 --fixed-fps 30 [--rendering-method gl_compatibility] \
#         -s res://game/tests/render_compare.gd -- --shots=<Ordner> [--name=<Vorsilbe>] [--alpha-mix=1.4]
#         [--add-mode=screen|alpha] [--alpha-add=1.3]
# --name: Vorsilbe der Fotos statt des Renderers; --alpha-mix, --add-mode, --alpha-add: sRGB-Mischen unter Vulkan
# (gfx_parser.gd srgb_blend, B29) für diesen Lauf, zum Einstellen.
# Szene: Map s31 (Licht, Umgebung, Gelände und Karten-Effekte; Knoten-GFX eines alten Imports werden getauscht wie in
# world_screen.gd), dort, wo wolfini zuletzt stand:
#   - Rindenbeißer (Vorlage 43379, 农场奴隶.ecm) wie im Client: world_npc.gd mit der umgewandelten Szene, alte CoGfx gegen
#     Platzhalter getauscht (gfx_refresh.gd refresh_model), sonst zur Laufzeit gebaut (build_ecm + add_cogfx)
#   - Figur wie wolfini: Rasse 6, weiblich, Priester, Haarfarbe 0xEAF8FD (angelica_player.gd, ohne Ausrüstung)
#   - Magier (Rasse 1, Klasse 5), der den Feuerball (火球术, Fertigkeit 154) auf den Rindenbeißer wirft: Aktion, ihre
#     GFX-Ereignisse und Flug- / Treffer-GFX wie im Client (attack_fx.gd play_events / play)
# Fotos <Ordner>/<vulkan|opengl>_<Name>.png: gesamt, kopf_1..3 (Kopf des Rindenbeißers nah, Atem), figur (Haare),
# feuer_1..6 (Feuerball in der Hand, im Flug, Einschlag). Ende: "BILDVERGLEICH OK" (Exit 0) oder "BILDVERGLEICH FEHLER".
# ====================================================

const Settings = preload("../common/settings.gd")
const Renderer = preload("../client/renderer.gd")
const AttackFx = preload("../client/attack_fx.gd")
const NpcData = preload("../client/npc_data.gd")
const WorldNpc = preload("../client/world_npc.gd")
const GfxParser = preload("res://addons/PWE-Manager/GFX/gfx_parser.gd")
const PLAYER = "res://addons/PWE-Manager/ECM/angelica_player.gd"
const GFX_REFRESH = "res://addons/PWE-Manager/ECM/gfx_refresh.gd"
const HEIGHTMAP = "res://addons/PWE-Manager/Server/heightmap.gd"
const SPAWN_BUILDER = "res://addons/PWE-Manager/Server/spawn_builder.gd"
const MAP = "s31"
const MAP_SCENE = "res://ECM_Import/maps/s31/s31.scn" # binär seit P4-C, ältere Importe .tscn
const SPOT = Vector2(29.396, 244.266) # x, z: letzte Position von wolfini (s31)
const MONSTER = 43379 # Rindenbeißer
const FIREBALL_ACT = "法师_火球术"
const FPS = 30

var shots = ""
var tag = ""
var failures = 0
var data_root = ""
var attack_fx: AttackFx
var refresh = null
var terrain = null
var cam: Camera3D
var monster: WorldNpc
var priest: Node3D
var mage: Node3D
var mage_model: Node3D
var mage_anim: AnimationPlayer
var hits = 0


func _initialize() -> void:
	seed(12345)
	tag = Renderer.current()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8)
		elif a.begins_with("--name="):
			tag = a.substr(7)
		elif a.begins_with("--alpha-mix="):
			GfxParser.srgb_alpha_mix = float(a.substr(12))
		elif a.begins_with("--alpha-add="):
			GfxParser.srgb_alpha_add = float(a.substr(12))
		elif a.begins_with("--add-mode="):
			GfxParser.srgb_add_screen = a.substr(11) == "screen"
	if shots == "":
		shots = ProjectSettings.globalize_path("user://bildvergleich")
	_run.call_deferred()

func _run() -> void:
	var t0 = Time.get_ticks_msec()
	data_root = str(Settings.new("client").value("data_root"))
	print("BILDVERGLEICH: %s, Renderer %s, Fenster %s, Daten %s, sRGB-Mischen mix Alpha^%.2f, add %s" % [tag,
		RenderingServer.get_current_rendering_method(), str(root.size), data_root, GfxParser.srgb_alpha_mix,
		"Bildschirm" if GfxParser.srgb_add_screen else "Alpha^%.2f" % GfxParser.srgb_alpha_add])
	refresh = load(GFX_REFRESH) if ResourceLoader.exists(GFX_REFRESH) else null
	attack_fx = AttackFx.new()
	attack_fx.name = "AttackFx"
	root.add_child(attack_fx)
	var err = attack_fx.setup(data_root)
	_check("attack_fx: %s" % (err if err != "" else "bereit"), err == "")
	# Map
	var map_file = MAP_SCENE if ResourceLoader.exists(MAP_SCENE) else MAP_SCENE.get_basename() + ".tscn"
	var packed = load(map_file) as PackedScene
	if packed == null:
		_check("Map %s fehlt" % MAP_SCENE, false)
		return _end()
	var map_root: Node3D = packed.instantiate()
	root.add_child(map_root)
	var tiles = map_root.get_node_or_null("Kacheln") # Map in Kacheln (P5-C): für feste Bilder alle sofort
	if tiles != null and tiles.has_method("load_all"):
		tiles.load_all()
	terrain = load(HEIGHTMAP).new()
	var herr = terrain.load_dir(load(SPAWN_BUILDER).server_dir().path_join("data").path_join(MAP))
	if herr != "":
		terrain = null
	var spot = _ground(SPOT.x, SPOT.y)
	var n_gfx = attack_fx.nativize_tree(map_root)
	_check("Map %s, Höhen %s, Platz %s, Karten-GFX eines alten Imports getauscht: %d" % [MAP, herr if herr != "" else "ok", str(spot), n_gfx], true)
	# Rindenbeißer
	var npc_data = NpcData.new()
	var nerr = npc_data.open(data_root, "Deu", map_root)
	var info: Dictionary = npc_data.info(MONSTER)
	var scene = _monster_scene(npc_data, info)
	monster = WorldNpc.new()
	var mpos = spot
	monster.setup([1, MONSTER, mpos.x, mpos.y, mpos.z, 0.0, 4, []], info, scene, npc_data.display_name(info, 4),
		npc_data.name_color(info, 4))
	root.add_child(monster)
	monster.position = mpos
	_check("Rindenbeißer: %s, Szene %s, Höhe %.2f m, CoGfx %d %s" % [info.get("name", "?"), str(info.get("scene", "")).get_file(),
		monster.height, monster.model.find_children("*", "Node3D", true, false).filter(func(n): return n.has_meta("gfx_path") or str(n.name).to_lower().contains("gfx")).size() if monster.model != null else 0,
		nerr], scene != null and monster.model != null)
	# Magier vor ihm, die Priesterin daneben
	var mage_pos = _ground(mpos.x + 9.0, mpos.z + 1.0)
	mage = _figure(1, 0, 5, {}, mage_pos, "Magier", [FIREBALL_ACT])
	var priest_pos = _ground(mpos.x + 3.2, mpos.z - 2.6)
	priest = _figure(6, 1, 6, {"face": 0, "hair": 0, "hair_color": 15399165, "mask": 0, "skin": 0}, priest_pos, "Priesterin", [])
	monster.face(mage_pos)
	_turn(mage, mpos)
	_turn(priest, mage_pos)
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.far = 1500.0
	root.add_child(cam)
	cam.current = true
	print("BILDVERGLEICH: aufgebaut in %d ms" % (Time.get_ticks_msec() - t0))
	# Eingewöhnen: Shader übersetzt, Animationen und Partikel laufen (Zeit läuft im festen Takt)
	var head_y = mpos.y + monster.height * 0.78
	var to_mage = (Vector3(mage_pos.x, mpos.y, mage_pos.z) - mpos).normalized()
	var side = to_mage.cross(Vector3.UP).normalized()
	_aim(mpos + to_mage * 7.5 + side * 4.5 + Vector3.UP * 3.2, mpos + to_mage * 3.5 + Vector3.UP * 1.2)
	await _seconds(3.0)
	await _shot("gesamt")
	# Kopf nah: der Atem (CoGfx) zu drei Zeitpunkten
	_aim(mpos + to_mage * 2.6 + side * 0.6 + Vector3(0, head_y - mpos.y + 0.15, 0), Vector3(mpos.x, head_y, mpos.z))
	for i in 3:
		await _seconds(0.7)
		await _shot("kopf_%d" % (i + 1))
	# Figur nah (Haare, Ohren, Schwanz)
	if priest != null:
		var pp = priest.global_position
		var pdir = (mage_pos - pp).normalized()
		_aim(pp + pdir * 2.4 + side * 1.2 + Vector3.UP * 1.5, pp + Vector3.UP * 1.0)
		await _seconds(0.5)
		await _shot("figur")
	# Feuerball: vom Magier auf den Rindenbeißer
	_aim(mpos + to_mage * 4.5 + side * 6.5 + Vector3.UP * 2.6, mpos + to_mage * 4.5 + Vector3.UP * 1.0)
	var act = _fire()
	_check("Feuerball: Aktion %s, %d Angriffspunkte, %d GFX-Ereignisse" % [act, attack_fx.points_of(mage_model, act).size() if act != "" else 0,
		mage_model.get_meta("action_events", {}).get(act, []).size() if mage_model != null and act != "" else 0], act != "")
	for i in 6:
		await _seconds(0.25)
		await _shot("feuer_%d" % (i + 1))
	_check("Feuerball eingeschlagen: %d" % hits, hits > 0)
	_end()

# Szene des Rindenbeißers wie world_screen.gd (_scene / _refreshed / _build_model)
func _monster_scene(npc_data, info: Dictionary) -> PackedScene:
	var path = str(info.get("scene", ""))
	if path != "" and ResourceLoader.exists(path):
		var p = load(path) as PackedScene
		if refresh != null and refresh.outdated(p):
			var r: Dictionary = refresh.refresh_model(attack_fx.importer, p)
			print("BILDVERGLEICH: Modell mit veralteten GFX neu gebaut (gfx_refresh)")
			return r["scene"]
		return p
	var ecm = npc_data.ecm_of(MONSTER)
	if ecm == "":
		return null
	var r: Dictionary = npc_data.importer().build_ecm(ecm)
	if r.has("error"):
		_check("Modell bauen: %s" % r["error"], false)
		return null
	if refresh != null:
		var ecm_data: Dictionary = attack_fx.importer.read_ecm(ecm)
		if not ecm_data.has("error"):
			refresh.add_cogfx(attack_fx.importer, r["root"], ecm_data)
	var packed = PackedScene.new()
	packed.pack(r["root"])
	r["root"].free()
	print("BILDVERGLEICH: Modell zur Laufzeit gebaut")
	return packed

# Spielfigur (angelica_player.gd) unter einem eigenen Knoten
func _figure(race: int, gender: int, cls: int, look: Dictionary, pos: Vector3, node_name: String, extra: Array) -> Node3D:
	var p = load(PLAYER).new(data_root)
	var err: String = p.build(race, gender, cls, look, p.IDLE_ACTIONS + extra)
	if err != "" or p.root == null:
		_check("%s bauen: %s" % [node_name, err], false)
		return null
	var fig = Node3D.new()
	fig.name = node_name
	root.add_child(fig)
	fig.global_position = pos
	fig.add_child(p.root)
	p.play("站立_通用")
	if node_name == "Magier":
		mage_model = p.root
		mage_anim = p.root.get_node_or_null("AnimationPlayer")
	return fig

# Feuerball wirken: Aktion, GFX-Ereignisse, Flug zum Rindenbeißer -> Aktion oder ""
func _fire() -> String:
	if mage_model == null or mage_anim == null:
		return ""
	var act = FIREBALL_ACT
	if not mage_anim.has_animation(act):
		act = ""
		for a in mage_anim.get_animation_list():
			if str(a).contains("火球术"):
				act = str(a)
				break
	if act == "":
		return ""
	mage_anim.play(act, 0.1)
	var length = mage_anim.get_animation(act).length
	attack_fx.play_events(mage, mage_model, act, length, 0.0)
	attack_fx.play(mage, mage_model, act, monster, _on_hit)
	return act

func _on_hit() -> void:
	hits += 1
	monster.play_hurt()

# Figur zum Punkt drehen wie local_player.gd face (Modell-Vorderseite +Z)
func _turn(fig: Node3D, p: Vector3) -> void:
	if fig == null:
		return
	var d = p - fig.global_position
	fig.rotation.y = atan2(d.x, d.z)

func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, terrain.height(x, z) if terrain != null else 200.0, z)

func _aim(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)

func _seconds(s: float) -> void:
	for i in int(round(s * FPS)):
		await process_frame

func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(shots)
	var f = shots.path_join("%s_%s.png" % [tag, shot_name])
	root.get_texture().get_image().save_png(f)
	print("BILDVERGLEICH: Foto ", f)

func _check(what: String, ok: bool) -> void:
	if not ok:
		failures += 1
	print("BILDVERGLEICH: ", "ok      " if ok else "FEHLER  ", what)

func _end() -> void:
	print("BILDVERGLEICH OK" if failures == 0 else "BILDVERGLEICH FEHLER")
	quit(0 if failures == 0 else 1)
