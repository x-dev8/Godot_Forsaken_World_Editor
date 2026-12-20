extends Node3D

# ====================================================
# Grafik-Vorbereitung (Performance-Fahrplan 4 S15, Wunsch des Spielers 20.12.: "die Analyse vom 1. Start in den Patcher
# verschieben, so dass der Client beim ersten Start gleich auf 100 % Leistung läuft").
# Unter OpenGL übersetzt Godot jedes Shader-Programm erst, wenn es zum ersten Mal gezeichnet wird - im Hauptthread, auf dem
# Laptop (GeForce 820M) Bilder von 1 bis 24 s und ~18 statt 25 - 30 FPS beim ersten Start. Ein Programm gibt es je
# Shader-Text und Lage (drivers/gles3, Godot 4.7): Farbe / Tiefen-Vorpass / Schatten-Durchgang, Sonne mit oder ohne Schatten
# (mit: eigener Zusatz-Durchgang je Objekt), Punkt- / Spotlicht in der Nähe ja / nein, Nebel, Instanzen. Godot legt jedes
# übersetzte Programm sofort in user://shader_cache (shader_cache.gd), der nächste Start lädt es in Millisekunden.
# Dieser Modus (Client mit -- --vorbereiten, gestartet vom Patcher) zeichnet deshalb einmal alles, was das Spiel zeichnen
# kann, in jeder dieser Lagen - in einem winzigen Fenster ohne Rahmen hinter dem Patcher - und füllt so den Cache, bevor
# das Spiel startet. Was gezeichnet wird:
#   Shader     jede Shader-Datei der Welt und der Figuren (Bestandsaufnahme aller 46 Karten 2026-12-20: Gebäude
#              angelica_litmodel / _2s, Gelände, Wasser, 52 der 100 GFX-Shader in ECM_Import/shaders; keine eingebetteten
#              Shader, keine Standard-Materialien), dazu die Laufzeit-Varianten der Figuren (GPU-Animation W5, Tarnung V9)
#              - je ein Viereck vor der Kamera (das Netz spielt für die Programme keine Rolle, nur einzeln / MultiMesh)
#   nativ      die feste Shader-Menge des Effekt-Managers (attack_fx.gd warm_shaders)
#   GFX        die Knoten-GFX, die nicht nativ laufen (Karten-GFX aller Maps nach den Abhängigkeiten ihrer Szenen, ohne
#              sie zu laden; GFX der Fertigkeiten; Programm-GFX) bauen zur Laufzeit eigene Shader-Varianten. Sie werden
#              erst gesichtet (_discover: unsichtbar aufgebaut, nichts gezeichnet), dann zeichnet die Vorbereitung je
#              verschiedenem Material und Art (einzeln / MultiMesh) ein Viereck - statt ~1.250 Szenen in jeder Lage
#              (erster Versuch: ~16 min auf dem Ryzen) nur die paar hundert verschiedenen. Nur Szenen mit Knoten, die so
#              nicht nachzubauen sind (GPU-Partikel, Text), zeichnet sie selbst.
#   Himmel, Spiegelung (mirror_view.gd), ein gehäutetes Netz (Skelett-Shader), Oberflächen-Shader des HUD und des
#              Linsenreflexes, Namen und Quest-Symbole über den Köpfen (Label3D / Sprite3D: Godot erzeugt ihr Material selbst),
#              Kopfbild und Figurenvorschau (portrait.gd / char_preview.gd: eigene Umgebung ohne Nebel, eigenes Licht)
# Lagen: Sonne mit Schatten (wie im Spiel world_screen.gd configure_sun, unter GL feste 2 Zonen) oder ohne, je ohne / mit
# Punktlicht (Spotlichter gibt es praktisch nicht: 1 GFX-Element von 278 Lichtern). Zwei Phasen: zuerst die Schatten-Lage
# der Einstellungen (danach Stempel "fertig": der Patcher gibt START frei), dann die andere (Stempel "komplett"; der
# Schatten-Regler im Spiel braucht dann nichts mehr zu übersetzen). Umgebung (Himmel, Nebel) je Art der Maps (heute eine).
# Halt: liegt HALT_FILE (Patcher: START während Phase 2), endet die Vorbereitung nach der laufenden Portion.
# Dateien im Ordner --vorbereiten_ordner=<Pfad> (Vorgabe user://; der Patcher gibt seinen, im Export derselbe).
# Stand für den Patcher (alle ~0,25 s): JSON in der Datei aus --vorbereiten=<Pfad> (sonst STAND_FILE): stand ("laeuft",
# "fertig", "angehalten"), teil, prozent (beide Phasen), phase (1 / 2), phase_prozent, fertig / gesamt, ms, pid. Am Ende STAMP_FILE: version (--vorbereiten_version),
# renderer, adapter, api, programme, ms, fertig (Phase 1), komplett (beide) - passt er, startet der Patcher sie nicht noch einmal.
# Prüfstand: --vorbereiten_karten=s1,s31 (nur diese Maps für Karten-GFX und Umgebung), --vorbereiten_ohne_gfx,
# --vorbereiten_bericht=<Datei> (Programme je Shader-Klasse vorher / nachher).
# ====================================================

const Settings = preload("../common/settings.gd")
const ShaderCache = preload("shader_cache.gd")
const MirrorView = preload("mirror_view.gd")
const AttackFx = preload("attack_fx.gd")
const SkyScript = preload("sky.gd")
const Fog = preload("fog.gd")
const DayNight = preload("day_night.gd")
const SneakFade = preload("sneak_fade.gd")
const Hud = preload("hud.gd")
const Pate = preload("pate.gd")
const Portrait = preload("portrait.gd")
const CharPreview = preload("char_preview.gd")
const WorldScreen = preload("world_screen.gd")
const Renderer = preload("renderer.gd")
const ModelLight = preload("res://addons/PWE-Manager/ECM/angelica_model_light.gd")
const GpuAnim = preload("res://addons/PWE-Manager/ECM/angelica_gpu_anim.gd")
const IMPORTER = "res://addons/PWE-Manager/ECM/ecm_importer.gd"
const WORLD = "res://addons/PWE-Manager/MAP/angelica_world.gd"
const SKILL_LIST = "res://addons/PWE-Manager/Data/skill_gfx.json"
const MAPS_DIR = "res://ECM_Import/maps"
const GFX_DIR = "res://ECM_Import/gfx/"
const POOL_DIR = "res://ECM_Import/shaders" # gemeinsame GFX-Shader (gfx_parser.gd, Performance-Fahrplan P1)
const ECM_DIR = "res://addons/PWE-Manager/ECM/"
const FIGURE_SHADERS = ["angelica_skin", "angelica_skin_2s", "angelica_skin_alpha", "angelica_skin_alpha_2s",
	"angelica_skin_scissor", "angelica_skin_scissor_2s", "angelica_reflect", "angelica_reflect_2s", "angelica_reflect_alpha",
	"angelica_reflect_alpha_2s", "angelica_body", "angelica_body_2s"]
const MODEL_SHADERS = ["angelica_litmodel", "angelica_litmodel_2s"] # Gebäude, Karten-Modelle
const OTHER_SHADERS = ["res://addons/PWE-Manager/MAP/angelica_terrain.gdshader", "res://addons/PWE-Manager/MAP/angelica_water.gdshader",
	"res://addons/PWE-Manager/GFX/ctrl_type.gdshader"]
const STAND_FILE = "grafik_vorbereitung_stand.json" # im Ordner --vorbereiten_ordner (Vorgabe user://, wie patcher.gd)
const STAMP_FILE = "grafik_vorbereitung.json"
const HALT_FILE = "grafik_vorbereitung_halt"
const STAGE = Vector3(0.0, 0.0, -5.0) # vor der Kamera
const STATE_FRAMES = 2 # Bilder je Lage (das erste übersetzt, das zweite sichert Schatten-Atlas / Licht-Zuordnung)
const DISCOVER_BATCH = 24 # GFX-Szenen je Sichtung
const DISCOVER_FRAMES = 2 # so viele Bilder laufen sie (Skripte bauen Materialien in _ready / im ersten Takt)
const BATCH_MS = 1500.0 # Ziel je Portion (alle Lagen): so oft gibt es neuen Stand
const MAX_BATCH = 64
const GFX_TIME_SCALE = 4.0 # Knoten-GFX laufen schneller, damit spät beginnende Elemente auch gezeichnet werden
const WINDOW = Vector2i(160, 90)

var dir = "user://"
var stand_path = ""
var stamp_path = ""
var halt_path = ""
var version = ""
var maps: Array = [] # Maps für Karten-GFX und Umgebung
var with_gfx = true
var report_path = ""
var shadow_on_level = 2 # Stufe für "Sonne mit Schatten" (die der Einstellungen, sonst 2)
var shadow_first = false # Einstellungen mit Schatten: diese Lage zuerst
var cam: Camera3D
var sun: DirectionalLight3D
var env_node: WorldEnvironment
var omni: OmniLight3D
var spot: SpotLight3D
var attack_fx: AttackFx
var items: Array = [] # ["mat", Material, "mesh" / "multi", wirft Schatten, Name] oder ["scene", Pfad, Name]
var _keys = {} # Schlüssel (Shader-Text bzw. Merkmale, Art, Schatten) -> true
var gfx_scenes = 0 # gesichtete Knoten-GFX
var phase = 0
var groups: Array = [] # Umgebungen: [Map, Signatur, Maps]
var done_items = 0
var total_units = 0
var done_units = 0
var counts = {} # Art -> Anzahl
var part = ""
var _t0 = 0
var _last_write = 0
var _before = {}
var _native_warmed = 0
var _data_root = ""
var _side: Array = [] # Kopfbild / Figurenvorschau (nur in der ersten Portion)
var _side_done = false


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	var a = Settings.user_args()
	dir = str(a.get("vorbereiten_ordner", "user://"))
	stand_path = dir.path_join(STAND_FILE)
	stamp_path = dir.path_join(STAMP_FILE)
	halt_path = dir.path_join(HALT_FILE)
	if str(a.get("vorbereiten", "true")) != "true":
		stand_path = str(a["vorbereiten"])
	version = str(a.get("vorbereiten_version", ""))
	with_gfx = not a.has("vorbereiten_ohne_gfx")
	report_path = str(a.get("vorbereiten_bericht", ""))
	var cs = Settings.new("client")
	var lv = int(cs.value("shadow"))
	shadow_first = lv > 0
	shadow_on_level = lv if lv > 0 else 2
	OS.low_processor_usage_mode = false
	Engine.max_fps = 0
	Renderer.apply_vsync(false)
	_window(a)
	_write_stand("laeuft", "Start")
	if a.has("vorbereiten_karten"):
		maps = Array(str(a["vorbereiten_karten"]).split(",", false))
	else:
		maps = Array(DirAccess.get_directories_at(MAPS_DIR))
	maps.sort()
	_run.call_deferred(str(cs.value("data_root")))

# Kleines Fenster ohne Rahmen (Ort / Größe vom Patcher: --vorbereiten_ort=x,y --vorbereiten_groesse=BxH), damit es hinter
# dem Patcher verschwindet; es muss aber zeichnen (ein minimiertes Fenster zeichnet nicht)
func _window(a: Dictionary) -> void:
	if DisplayServer.get_name() == "headless":
		return
	get_window().title = "Grafik-Vorbereitung" # über den Window-Knoten, sonst setzt Godot den Projektnamen wieder
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	var s = WINDOW
	var g = str(a.get("vorbereiten_groesse", "")).split("x")
	if g.size() == 2 and g[0].is_valid_int() and g[1].is_valid_int():
		s = Vector2i(maxi(1, int(g[0])), maxi(1, int(g[1])))
	DisplayServer.window_set_size(s)
	var p = str(a.get("vorbereiten_ort", "")).split(",")
	if p.size() == 2 and p[0].is_valid_int() and p[1].is_valid_int():
		DisplayServer.window_set_position(Vector2i(int(p[0]), int(p[1])))

func _run(data_root: String) -> void:
	var gl = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	_before = ShaderCache.programs() if gl else {}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(halt_path))
	GpuAnim.ensure_globals() # globale Uniform fig_zeit der GPU-Varianten (ohne sie scheitert das Übersetzen)
	_build_stage(data_root)
	part = "Liste"
	_write_stand("laeuft", part, true)
	_collect_shaders()
	if with_gfx:
		await _discover(_gfx_list())
	_collect_groups(data_root)
	if groups.is_empty():
		groups.append(["", "", []])
	var order = [shadow_first, not shadow_first]
	total_units = items.size() * 2 * groups.size() * order.size()
	print("Vorbereitung: %d Teile (%s), %d Knoten-GFX gesichtet (%d nativ ausgelassen) in %d ms, %d Umgebung(en) %s, Lagen 2 x 2, %s" % [
		items.size(), str(counts), gfx_scenes, int(counts.get("gfx_nativ", 0)), Time.get_ticks_msec() - _t0, groups.size(),
		str(groups.map(func(g): return "%s (%d Maps)" % [g[0], g[2].size()])), "OpenGL" if gl else RenderingServer.get_current_rendering_method()])
	var stamp = {}
	for ph in order.size():
		phase = ph
		var states = [[order[ph], false], [order[ph], true]] # [Sonne mit Schatten, Punktlicht]
		for gi in groups.size():
			_apply_group(groups[gi], data_root)
			if not await _draw_all(states):
				break
		if _halted():
			break
		stamp = _stamp(gl, ph == order.size() - 1)
		print("Vorbereitung Phase %d (%s) fertig nach %d ms, Programme %d" % [ph + 1, "mit Schatten" if order[ph] else "ohne Schatten",
			Time.get_ticks_msec() - _t0, int(stamp["programme"])])
	Engine.time_scale = 1.0
	var after = ShaderCache.programs() if gl else {}
	var neu = ShaderCache.added(_before, after)
	print("Vorbereitung %s in %d ms: %d Teile, %d native Varianten; Programme vorher %d, nachher %d (%d neu) %s" % [
		"angehalten" if _halted() else "fertig", Time.get_ticks_msec() - _t0, items.size(), _native_warmed, ShaderCache.count(_before),
		ShaderCache.count(after), ShaderCache.count(neu), str(ShaderCache.summary(neu))])
	if report_path != "":
		var r = FileAccess.open(report_path, FileAccess.WRITE)
		if r != null:
			r.store_string(JSON.stringify({"stempel": stamp, "teile": counts, "gfx_gesichtet": gfx_scenes, "umgebungen": groups.size(),
				"vorher": ShaderCache.summary(_before), "nachher": ShaderCache.summary(after), "neu": ShaderCache.summary(neu),
				"ms": Time.get_ticks_msec() - _t0, "angehalten": _halted()}, "  "))
			r.close()
	_write_stand("angehalten" if _halted() else "fertig", "fertig", true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(halt_path))
	get_tree().quit()

# Stempel nach einer Phase (Phase 1: fertig, beide: komplett) schreiben -> Stempel
func _stamp(gl: bool, complete: bool) -> Dictionary:
	var progs = ShaderCache.programs() if gl else {}
	var stamp = {"version": version, "renderer": Renderer.current(), "adapter": RenderingServer.get_video_adapter_name(),
		"api": RenderingServer.get_video_adapter_api_version(), "programme": ShaderCache.count(progs),
		"ms": Time.get_ticks_msec() - _t0, "fertig": true, "komplett": complete, "schatten_zuerst": shadow_first,
		"zeit": Time.get_datetime_string_from_system()}
	var f = FileAccess.open(stamp_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(stamp, "  "))
		f.close()
	return stamp

func _halted() -> bool:
	return FileAccess.file_exists(halt_path)


# ====================================================
# BÜHNE
# ====================================================
func _build_stage(data_root: String) -> void:
	_data_root = data_root
	cam = Camera3D.new()
	cam.name = "Kamera"
	cam.fov = 70.0
	cam.near = 0.1
	cam.far = WorldScreen.CAMERA_FAR
	add_child(cam)
	cam.make_current()
	var ml = MirrorView.layer()
	if ml != null:
		add_child(ml)
	omni = OmniLight3D.new()
	omni.name = "Punktlicht"
	omni.omni_range = 30.0
	omni.position = STAGE + Vector3(1.0, 1.0, 1.0)
	omni.shadow_enabled = false # wie die Lichter der Karten und GFX (create_id_130.gd)
	omni.visible = false
	add_child(omni)
	spot = SpotLight3D.new()
	spot.name = "Spotlicht"
	spot.spot_range = 30.0
	spot.spot_angle = 60.0
	spot.shadow_enabled = false
	spot.visible = false
	add_child(spot) # an der Kamera, Blick nach -Z auf die Bühne
	attack_fx = AttackFx.new()
	attack_fx.name = "Angriffe"
	add_child(attack_fx)
	var err = attack_fx.setup(data_root)
	if err != "":
		print("Vorbereitung: ", err)
	_add_skinned()
	_add_canvas()

# Gehäutetes Netz (Figuren der Spieler über Godots Skelett): Skelett-Shader der GL-Häutung
func _add_skinned() -> void:
	var sk = Skeleton3D.new()
	sk.name = "Skelett"
	sk.add_bone("b")
	sk.position = STAGE
	add_child(sk)
	var arr = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, -0.5, 0), Vector3(0.5, -0.5, 0), Vector3(0, 0.5, 0)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(1, 1), Vector2(0.5, 0)])
	arr[Mesh.ARRAY_BONES] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	arr[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi = MeshInstance3D.new()
	mi.mesh = mesh
	var skin = Skin.new()
	skin.add_bind(0, Transform3D.IDENTITY)
	mi.skin = skin
	var sh = load(ECM_DIR + "angelica_skin.gdshader") as Shader
	if sh != null:
		var m = ShaderMaterial.new()
		m.shader = sh
		mi.material_override = m
	sk.add_child(mi)
	mi.skeleton = mi.get_path_to(sk)

# Eigene Shader des HUD (Kopfbild-Maske, Minikarte) - Oberflächen-Shader hängen nicht an Licht und Sonne
func _add_canvas() -> void:
	var cl = CanvasLayer.new()
	cl.name = "Oberflaeche"
	add_child(cl)
	for code in [Hud.MASK_SHADER, Hud.RADAR_SHADER]:
		var sh = Shader.new()
		sh.code = code
		var m = ShaderMaterial.new()
		m.shader = sh
		var r = ColorRect.new()
		r.size = Vector2(8, 8)
		r.material = m
		cl.add_child(r)
	cl.add_child(FlareProbe.new()) # Linsenreflex (lens_flare.gd): additiv, Bild-Ausschnitte und ein Vieleck

# Zeichnet wie lens_flare.gd (CanvasItemMaterial additiv: draw_texture_rect_region, draw_polygon)
class FlareProbe extends Control:
	var tex: Texture2D
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(16, 16)
		var m = CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		material = m
		var img = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		tex = ImageTexture.create_from_image(img)
	func _draw() -> void:
		draw_texture_rect_region(tex, Rect2(0, 0, 8, 8), Rect2(0, 0, 2, 2), Color(1, 1, 1, 0.5))
		draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(8, 0), Vector2(8, 8), Vector2(0, 8)]),
			PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE]),
			PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), tex)


# ====================================================
# WAS GEZEICHNET WIRD
# ====================================================
func _collect_shaders() -> void:
	var files: Array = []
	for n in FIGURE_SHADERS + MODEL_SHADERS:
		files.append(ECM_DIR + n + ".gdshader")
	files.append_array(OTHER_SHADERS)
	for f in DirAccess.get_files_at(POOL_DIR):
		var p = f.trim_suffix(".remap")
		if p.ends_with(".gdshader"):
			files.append(POOL_DIR.path_join(p))
	for path in files:
		if not ResourceLoader.exists(path):
			continue
		var sh = load(path) as Shader
		if sh == null or sh.get_mode() != Shader.MODE_SPATIAL:
			continue
		var n = path.get_file().get_basename()
		var gfx = path.begins_with(POOL_DIR) or n == "ctrl_type"
		_add_shader(sh, "mesh", not gfx, n) # Welt und Figuren werfen Schatten, GFX nicht
		if n in FIGURE_SHADERS:
			var g = GpuAnim.variant(sh) # NPCs und Karten-Modelle (W5; Gebäude haben ein eigenes vertex())
			if g != null and g != sh:
				_add_shader(g, "mesh", true, n + " GPU")
			# Tarnung der Spieler (V9): Tiefe und Farbe
			_add_shader(SneakFade._variant(sh, true), "mesh", true, n + " Tarnung Tiefe")
			_add_shader(SneakFade._variant(sh, false), "mesh", true, n + " Tarnung")
	for k in ["name", "schwebend", "symbol"]: # Kopf-Texte und Quest-Symbole (world_npc.gd, remote_player.gd, world_screen.gd)
		items.append(["kopf", k, "Kopf " + k])
		counts["kopf"] = int(counts.get("kopf", 0)) + 1

func _add_shader(sh: Shader, kind: String, cast: bool, n: String) -> void:
	if sh == null:
		return
	var m = ShaderMaterial.new()
	m.shader = sh
	_add_mat(m, kind, cast, n)

# Material als Teil (gleicher Shader-Text bzw. gleiche Merkmale, Art und Schatten nur einmal) -> true wenn neu
func _add_mat(m: Material, kind: String, cast: bool, n: String) -> bool:
	var key = _mat_key(m)
	if key == null:
		return false
	key = [key, kind, cast]
	if _keys.has(key):
		return false
	_keys[key] = true
	var mm = m
	if m is ShaderMaterial:
		mm = ShaderMaterial.new() # Werte spielen keine Rolle, nur der Shader-Text
		mm.shader = (m as ShaderMaterial).shader
	elif m is BaseMaterial3D:
		mm = m.duplicate()
		(mm as BaseMaterial3D).next_pass = null
	items.append(["mat", mm, kind, cast, n])
	var c = "shader" if m is ShaderMaterial else "standard"
	counts[c] = int(counts.get(c, 0)) + 1
	return true

# Was das Programm bestimmt: Shader-Text bzw. die Merkmale eines BaseMaterial3D (Godot erzeugt je Kombination einen Shader)
static func _mat_key(m: Material) -> Variant:
	if m is ShaderMaterial:
		var sh = (m as ShaderMaterial).shader
		return sh.code if sh != null else null
	if m is BaseMaterial3D:
		var b = m as BaseMaterial3D
		var k = [b.get_class(), b.transparency, b.shading_mode, b.diffuse_mode, b.specular_mode, b.blend_mode, b.cull_mode,
			b.depth_draw_mode, b.billboard_mode, b.billboard_keep_scale, b.texture_filter, b.alpha_scissor_threshold > 0.0,
			b.alpha_antialiasing_mode, b.vertex_color_use_as_albedo, b.vertex_color_is_srgb, b.uv1_triplanar, b.uv2_triplanar,
			b.proximity_fade_enabled, b.distance_fade_mode, b.grow, b.use_point_size, b.fixed_size, b.no_depth_test]
		for i in BaseMaterial3D.FLAG_MAX:
			k.append(b.get_flag(i))
		for i in BaseMaterial3D.FEATURE_MAX:
			k.append(b.get_feature(i))
		return str(k)
	return null

# Knoten-GFX, die nicht nativ laufen -> [[Szenen-Pfad, GfxPath]]: Karten-GFX (Abhängigkeiten der Map- und Kachel-Szenen,
# ohne sie zu laden), Fertigkeiten (skill_gfx.json) und Programm-GFX (world_screen.gd)
func _gfx_list() -> Array:
	var seen = {}
	var scenes = []
	for m in maps:
		var root = MAPS_DIR.path_join(m)
		var files = [root.path_join(m + ".scn"), root.path_join(m + "_buildings.scn")]
		for f in DirAccess.get_files_at(root.path_join("tiles")):
			if f.trim_suffix(".remap").ends_with(".scn"):
				files.append(root.path_join("tiles").path_join(f.trim_suffix(".remap")))
		for f in files:
			if not ResourceLoader.exists(f):
				continue
			for d in ResourceLoader.get_dependencies(f):
				var p: String = d.get_slice("::", 2) if d.contains("::") else d
				if p.begins_with(GFX_DIR) and p.ends_with(".scn") and not seen.has(p):
					seen[p] = true
					scenes.append([p, p.substr(GFX_DIR.length()).get_basename() + ".gfx"])
	var list = []
	var d = JSON.parse_string(FileAccess.get_file_as_string(SKILL_LIST)) if FileAccess.file_exists(SKILL_LIST) else null
	if d is Dictionary:
		list.append_array(d.get("gfx", []))
	list.append_array([WorldScreen.LEVELUP_GFX, WorldScreen.SHAPE_GFX, WorldScreen.TASK_MINE_GFX, WorldScreen.MOVE_TARGET_GFX])
	list.append_array(WorldScreen.RING_GFX)
	list.append_array(WorldScreen.SOUL_GFX)
	var imp = attack_fx.importer
	for g in list:
		if imp == null:
			break
		var src = imp.find_game_file("gfx/" + str(g))
		var conv = imp.out_path(src, imp.SCENE_EXT) if src != "" else ""
		if conv != "" and not seen.has(conv) and ResourceLoader.exists(conv):
			seen[conv] = true
			scenes.append([conv, str(g)])
	var out = []
	for s in scenes:
		if attack_fx.fx != null and attack_fx.fx.has(s[1]):
			counts["gfx_nativ"] = int(counts.get("gfx_nativ", 0)) + 1
		else:
			out.append(s)
	return out

# Knoten-GFX sichten: portionsweise unsichtbar aufbauen und DISCOVER_FRAMES Bilder laufen lassen (ihre Skripte laufen, nichts
# wird gezeichnet, nichts übersetzt), dann jedes Material mit Art (einzeln / MultiMesh) und Schatten als Teil merken. Szenen mit
# Knoten, die ein Viereck nicht nachbildet (GPU-Partikel, Text, ...), zeichnet die Vorbereitung später selbst.
func _discover(scenes: Array) -> void:
	var t0 = Time.get_ticks_msec()
	var holder = Node3D.new()
	holder.name = "Sichtung"
	holder.visible = false # GFX haben 1000 m Rand gegen das Wegschneiden (create_id_100 ...): sonst würde alles gezeichnet
	add_child(holder)
	Engine.time_scale = GFX_TIME_SCALE
	var i = 0
	while i < scenes.size() and not _halted():
		var batch = []
		while batch.size() < DISCOVER_BATCH and i < scenes.size():
			var node = _gfx_instance(scenes[i][0])
			if node != null:
				holder.add_child(node)
				batch.append([node, scenes[i]])
			i += 1
		for f in DISCOVER_FRAMES:
			await get_tree().process_frame
		for b in batch:
			if is_instance_valid(b[0]):
				if not _harvest(b[0], str(b[1][1])):
					items.append(["scene", b[1][0], b[1][1]])
					counts["szene"] = int(counts.get("szene", 0)) + 1
				b[0].queue_free()
		gfx_scenes += batch.size()
		part = "GFX gesichtet %d von %d" % [i, scenes.size()]
		_write_stand("laeuft", part)
	Engine.time_scale = 1.0
	holder.queue_free()
	counts["sichtung_ms"] = Time.get_ticks_msec() - t0

# Materialien einer laufenden GFX als Teile -> false, wenn sie Knoten hat, die kein Viereck nachbildet
func _harvest(root: Node, n: String) -> bool:
	var ok = true
	for g in root.find_children("*", "GeometryInstance3D", true, false) + ([root] if root is GeometryInstance3D else []):
		var gi = g as GeometryInstance3D
		var cast = gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and (gi.layers & ModelLight.SHADOW_LAYER) != 0
		var mats = []
		var kind = "mesh"
		if gi is MeshInstance3D or gi is SpriteBase3D:
			if gi.material_override != null:
				mats.append(gi.material_override)
			if gi is MeshInstance3D and (gi as MeshInstance3D).mesh != null:
				var mi = gi as MeshInstance3D
				for s in mi.mesh.get_surface_count():
					var m = mi.get_surface_override_material(s)
					mats.append(m if m != null else mi.mesh.surface_get_material(s))
			if gi is SpriteBase3D and gi.material_override == null:
				ok = false # eigenes Sprite-Material von Godot
		elif gi is MultiMeshInstance3D:
			kind = "multi"
			if gi.material_override != null:
				mats.append(gi.material_override)
			var mm = (gi as MultiMeshInstance3D).multimesh
			if mm != null and mm.mesh != null:
				for s in mm.mesh.get_surface_count():
					mats.append(mm.mesh.surface_get_material(s))
		elif gi is CPUParticles3D:
			kind = "multi"
			if gi.material_override != null:
				mats.append(gi.material_override)
			var pm = (gi as CPUParticles3D).mesh
			if pm != null:
				for s in pm.get_surface_count():
					mats.append(pm.surface_get_material(s))
		else:
			ok = false # GPU-Partikel, Text, ...
			continue
		for m in mats:
			while m != null:
				_add_mat(m, kind, cast, n)
				m = m.next_pass if "next_pass" in m else null
	return ok

func _gfx_instance(path: String) -> Node3D:
	var sc = load(path) as PackedScene
	var inst = sc.instantiate() if sc != null else null
	if not inst is Node3D:
		if inst != null:
			inst.free()
		return null
	for c in inst.find_children("*", "", true, false):
		var s = c.get_script() as Script
		if s != null and s.resource_path.get_file() == "gfx_sound_170.gd":
			c.get_parent().remove_child(c)
			c.free()
	return inst

# Umgebungen der Maps nach ihrer Art (Nebel, Himmel, Nachbearbeitung): je Art eine Map, deren Sonne und Umgebung gelten
func _collect_groups(data_root: String) -> void:
	var by_sig = {}
	var imp = load(IMPORTER).new(data_root) if ResourceLoader.exists(IMPORTER) else null
	for m in maps:
		var path = MAPS_DIR.path_join(m).path_join(m + ".scn")
		if not ResourceLoader.exists(path):
			continue
		var info = _map_env(m, path, imp)
		if info.is_empty():
			continue
		var sig = str(info["sig"])
		if not by_sig.has(sig):
			by_sig[sig] = [m, sig, []]
			groups.append(by_sig[sig])
		by_sig[sig][2].append(m)

# Umgebung einer Map: Sonne, Umgebung, Nebel-Bereiche -> {sig, areas} oder {}
func _map_env(m: String, path: String, imp) -> Dictionary:
	var sc = load(path) as PackedScene
	if sc == null:
		return {}
	var inst = sc.instantiate()
	var we = inst.get_node_or_null("Environment") as WorldEnvironment
	var env: Environment = we.environment if we != null else null
	var areas = _fog_areas(m, imp)
	inst.free()
	if env == null:
		return {}
	var post = [env.glow_enabled, env.ssao_enabled, env.adjustment_enabled, env.tonemap_mode]
	var sig = [true, post] if not areas.is_empty() else [false, post, env.background_mode, env.fog_enabled, env.fog_mode,
		env.fog_sun_scatter > 0.001, env.ambient_light_source, env.reflected_light_source]
	return {"sig": sig, "areas": areas}

func _fog_areas(m: String, imp) -> Array:
	if imp == null or not ResourceLoader.exists(WORLD):
		return []
	var trn2: String = imp.find_game_file("maps/%s/%s.trn2" % [m, m])
	return load(WORLD).new(imp).fog_areas(trn2) if trn2 != "" else []

# Sonne und Umgebung der Map einer Art einsetzen, Himmel und Nebel wie world_screen.gd _setup_fog
func _apply_group(g: Array, data_root: String) -> void:
	if sun != null:
		sun.queue_free()
		sun = null
	if env_node != null:
		env_node.queue_free()
		env_node = null
	var m: String = g[0]
	if m == "":
		return
	var inst = (load(MAPS_DIR.path_join(m).path_join(m + ".scn")) as PackedScene).instantiate()
	var s = inst.get_node_or_null("Sun")
	var we = inst.get_node_or_null("Environment")
	if s is DirectionalLight3D:
		sun = s.duplicate()
	if we is WorldEnvironment and we.environment != null:
		env_node = WorldEnvironment.new()
		env_node.environment = we.environment.duplicate()
	inst.free()
	if sun == null:
		sun = DirectionalLight3D.new()
		sun.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(30.0), 0.0)
	sun.name = "Sun"
	add_child(sun)
	if env_node == null:
		return
	env_node.name = "Environment"
	add_child(env_node)
	var imp = load(IMPORTER).new(data_root) if ResourceLoader.exists(IMPORTER) else null
	var areas = _fog_areas(m, imp)
	if areas.is_empty():
		return
	var env = env_node.environment
	var synth = not DayNight.MOON.has(m)
	var sky = SkyScript.new()
	sky.setup(env, areas, m, imp, synth)
	var fog = Fog.new()
	fog.setup(areas, synth)
	fog.update(env, 1.0, Vector3.ZERO, 0.0)
	fog.apply(env, true)


# ====================================================
# ZEICHNEN
# ====================================================
# Lage [Sonne mit Schatten, Punktlicht]
func _apply_state(st: Array) -> void:
	if sun != null:
		if st[0]:
			WorldScreen.configure_sun(sun, shadow_on_level, Renderer.current() == "opengl", false)
		else:
			sun.shadow_enabled = false # echtes Aus (Start mit Schatten 0)
	omni.visible = st[1]
	spot.visible = false

# Alle Teile portionsweise in allen Lagen zeichnen -> false, wenn angehalten (HALT_FILE)
func _draw_all(states: Array) -> bool:
	var queue = items.duplicate()
	var batch = 4
	var per_item = 0.0
	var n_done = 0
	while not queue.is_empty():
		if _halted():
			return false
		if n_done > 0:
			batch = clampi(int(BATCH_MS / maxf(1.0, per_item)), 1, mini(MAX_BATCH, batch * 2))
		var group = Node3D.new()
		group.name = "Portion"
		group.position = STAGE
		add_child(group)
		var n = 0
		var scene = false
		var first = ""
		while n < batch and not queue.is_empty():
			var it = queue.pop_front()
			var node = _make(it)
			if node == null:
				done_units += states.size()
				continue
			if first == "":
				first = str(it[it.size() - 1])
			group.add_child(node)
			scene = scene or it[0] == "scene"
			n += 1
		part = "%s%s" % [first, " +%d" % (n - 1) if n > 1 else ""]
		Engine.time_scale = GFX_TIME_SCALE if scene else 1.0
		if not _side_done:
			_side_views()
		var t0 = Time.get_ticks_usec()
		for st in states:
			if _halted():
				break
			_apply_state(st)
			if n_done == 0:
				_native_warmed = attack_fx.warm_shaders(cam) # feste native Menge in jeder Lage der ersten Portion
			for f in STATE_FRAMES:
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
			done_units += n
			_write_stand("laeuft", part)
		var ms = (Time.get_ticks_usec() - t0) / 1000.0
		group.queue_free()
		for v in _side:
			if is_instance_valid(v):
				v.queue_free()
		_side.clear()
		_side_done = true
		if n > 0:
			per_item = (per_item * n_done + ms) / float(n_done + n)
			n_done += n
	return true

func _make(it: Array) -> Node3D:
	match it[0]:
		"mat":
			var q = QuadMesh.new()
			q.size = Vector2(1.0, 1.0)
			var gi: GeometryInstance3D
			if it[2] == "multi":
				var mm = MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = q
				mm.instance_count = 1
				mm.set_instance_transform(0, Transform3D.IDENTITY)
				var mmi = MultiMeshInstance3D.new()
				mmi.multimesh = mm
				gi = mmi
			else:
				var mi = MeshInstance3D.new()
				mi.mesh = q
				gi = mi
			gi.material_override = it[1]
			if it[3]:
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				gi.layers = 1 | ModelLight.SHADOW_LAYER # Schatten-Durchgang wie Figuren / Gebäude
			else:
				gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			return gi
		"scene":
			return _gfx_instance(it[1])
		"kopf":
			return _head(str(it[1]))
	return null

# Kopf-Text / Quest-Symbol wie im Spiel eingestellt (Godot erzeugt das Material aus diesen Merkmalen)
static func _head(k: String) -> Node3D:
	match k:
		"name": # world_npc.gd / remote_player.gd
			var l = Label3D.new()
			l.text = "Name"
			MirrorView.setup_label(l)
			l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			Pate.setup_label(l)
			l.visibility_range_end = 25.0
			l.visibility_range_end_margin = 2.0
			l.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			return l
		"schwebend": # world_screen.gd _float_text
			var l = Label3D.new()
			l.text = "123"
			MirrorView.setup_label(l)
			l.no_depth_test = true
			l.fixed_size = true
			l.pixel_size = 0.0009
			l.font_size = 40
			l.outline_size = 10
			l.render_priority = 2
			return l
		"symbol": # Quest-Symbol
			var s = Sprite3D.new()
			var img = Image.create(4, 4, false, Image.FORMAT_RGBA8)
			img.fill(Color.WHITE)
			s.texture = ImageTexture.create_from_image(img)
			MirrorView.setup_sprite(s)
			Pate.setup_icon(s)
			return s
	return null

# Kopfbild (portrait.gd) und Figurenvorschau (char_preview.gd) mit ihrer eigenen Umgebung, je die Figuren-Shader davor
func _side_views() -> void:
	var p = Portrait.new()
	p.name = "Kopfbild"
	add_child(p)
	p.setup(_data_root, {}, 0)
	var c = CharPreview.new()
	c.name = "Vorschau"
	add_child(c)
	c.setup(_data_root, false)
	c.viewport.size = Vector2i(64, 64)
	for v in [p.viewport, c.viewport]:
		for n in FIGURE_SHADERS:
			var sh = load(ECM_DIR + n + ".gdshader") as Shader
			if sh == null:
				continue
			var m = ShaderMaterial.new()
			m.shader = sh
			var mi = MeshInstance3D.new()
			mi.mesh = QuadMesh.new()
			mi.material_override = m
			mi.position = Vector3(0.0, 0.0, -3.0)
			v.add_child(mi)
	_side = [p, c]

func _write_stand(state: String, p: String, force: bool = false) -> void:
	var now = Time.get_ticks_msec()
	if not force and state == "laeuft" and now - _last_write < 250:
		return
	_last_write = now
	var pct = 100.0 * done_units / maxf(1.0, total_units) if total_units > 0 else 0.0
	if state == "fertig":
		pct = 100.0
	var half = maxf(1.0, total_units / 2.0)
	var ph_pct = clampf(100.0 * (done_units - phase * half) / half, 0.0, 100.0) if total_units > 0 else 0.0
	var d = {"stand": state, "teil": p, "prozent": snappedf(pct, 0.1), "phase": phase + 1, "phase_prozent": snappedf(ph_pct, 0.1),
		"fertig": done_units, "gesamt": total_units, "ms": now - _t0, "pid": OS.get_process_id()}
	var tmp = stand_path + ".tmp"
	var f = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(d))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(stand_path))
