extends Node

# ====================================================
# Gesicht einer Spielfigur im Kopf- bzw. Ziel-Fenster (GUI-Fahrplan G4) wie DlgHost RenderHostDemo / PlayerRenderDemonstration:
# eigenes Modell der Figur (CECLoginPlayer, Plugin angelica_player.gd: Körper, Kopf, Haare, Ausrüstung) in einem eigenen
# SubViewport 128 x 128 mit durchsichtigem Hintergrund; Kamera aus script\PlayerDemoCamera.lua [Art][Rasse] = {männlich,
# weiblich} (Art 0 eigener Kopf, 2 anderer Kopf), um ANGLE Grad um die Figur gedreht, Blick +Z (Angelica), Sichtfeld 25°;
# Punktlicht weiß bei (-0,4, max(Kopfhöhe + 0,3, 1), -0,8) ohne Abschwächung, Umgebung 0,2. Die Textur zeigt hud.gd in
# Pic_HeadFrame mit der Maske Surfaces\InGame\Charhead_Frame.tga (Alpha, MODULATE wie das Original).
# Angelica -> Godot: z gespiegelt (die Figuren schauen in Godot nach +Z); bei gespiegelter Spielkamera (local_player.gd
# MIRROR_VIEW) auch die Kamera dieses Bilds, damit das Gesicht seitenrichtig erscheint (wie char_preview.gd).
# ====================================================

const PLAYER = "res://addons/PWE-Manager/ECM/angelica_player.gd"
const LocalPlayer = preload("local_player.gd")
const FwGfx = preload("res://addons/PWE-Manager/Runtime/fw_gfx.gd")
const SIZE = 128
const FOV = 25.0
const ANGLE = 30.0 # nAngel; Elfin und Kindred-Mann 25
const ANGLE_NARROW = 25.0
const RACE_ELF = 2
const RACE_VAMPIRE = 5
const IDLE = "站立_通用"
const LIGHT_POS = Vector3(-0.4, 2.0, -0.8) # Angelica; y = max(Kopfhöhe + 0,3, 1)
const AMBIENT = Color(0.2, 0.2, 0.2)
const FALLBACK_POS = Vector3(0.0, 1.0, -1.0) # GetPlayerDemoCameraPos ohne Eintrag

var viewport: SubViewport
var camera: Camera3D
var light: OmniLight3D
var model # angelica_player.gd
var fx = null # Effekt-Manager dieser eigenen 3D-Welt (GFX der Ausrüstung)
var kind = 0 # Art der Kamera-Tabelle (0 eigener Kopf, 2 anderer)
var cam_table = {} # [Art][Rasse] -> [männlich, weiblich] (Vector3, Angelica)
var center_y = 0.5 # Höhe der Bildmitte im Feld (0 oben, 1 unten): ohne Maskendatei die Mitte des Kreises (hud.gd)
var warnings: Array = []
var _data_root = ""
var _active = true
var _key = ""


func setup(data_root: String, p_cam_table: Dictionary, p_kind: int = 0) -> void:
	_data_root = data_root
	cam_table = p_cam_table
	kind = p_kind
	viewport = SubViewport.new()
	viewport.name = "Gesicht"
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.size = Vector2i(SIZE, SIZE)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(viewport)
	var env = WorldEnvironment.new()
	var e = Environment.new()
	e.background_mode = Environment.BG_CLEAR_COLOR
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = AMBIENT
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = e
	viewport.add_child(env)
	light = OmniLight3D.new()
	light.omni_range = 4096.0
	light.omni_attenuation = 0.0
	light.light_energy = 1.0
	viewport.add_child(light)
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.05
	viewport.add_child(camera)

func texture() -> Texture2D:
	return viewport.get_texture()

func set_active(on: bool) -> void:
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_active = on
	if fx != null:
		fx.set_process(on) # nicht zu sehen: seine Effekte ruhen

# Figur (Rasse, Geschlecht 0 / 1, Klasse, Aussehen) und Ausrüstung {Platz: Modellpfad} -> "" / Fehler
func show_char(race: int, gender: int, cls: int, look: Dictionary, equip: Dictionary = {}) -> String:
	var key = "%d_%d_%d" % [race, gender, cls]
	if key != _key or model == null or model.root == null:
		if model != null:
			model.free_model()
		if model == null:
			model = load(PLAYER).new(_data_root)
			fx = FwGfx.world_manager(viewport, model.importer)
			if fx != null:
				fx.set_process(_active)
		var err = model.build(race, gender, cls, look)
		_take_warnings()
		if err != "":
			_key = ""
			return err
		_key = key
		viewport.add_child(model.root)
		model.play(IDLE)
	else:
		model.set_appearance(look)
	if not equip.is_empty():
		model.set_equipment(equip)
		_take_warnings()
	_frame(race, gender)
	return ""

func set_equipment(equip: Dictionary) -> void:
	if model != null and model.root != null:
		model.set_equipment(equip)
		_take_warnings()

# Kamera wie RenderHostDemo: Stelle aus der Tabelle, mit der Figur um ANGLE gedreht (a3d_RotateY), Blick +Z gedreht
func _frame(race: int, gender: int) -> void:
	var pos = demo_pos(race, gender)
	var deg = ANGLE_NARROW if (race == RACE_ELF and gender == 1) or (race == RACE_VAMPIRE and gender == 0) else ANGLE
	var rot = Basis(Vector3.UP, deg_to_rad(deg))
	var p = rot * pos
	var dir = rot * Vector3(0, 0, 1)
	# Angelica -> Godot: z spiegeln
	var p_g = Vector3(p.x, p.y, -p.z)
	var dir_g = Vector3(dir.x, dir.y, -dir.z)
	var b = Basis.looking_at(dir_g, Vector3.UP)
	if LocalPlayer.MIRROR_VIEW:
		b.x = -b.x
	camera.transform = Transform3D(b, p_g)
	# Bildmitte nach unten in die Mitte des Kreises: Kamera um den Anteil der sichtbaren Höhe anheben
	var half = tan(deg_to_rad(FOV) / 2.0) * Vector2(pos.x, pos.z).length()
	camera.v_offset = (center_y - 0.5) * 2.0 * half
	var head = pos.y
	var lp = Vector3(LIGHT_POS.x, maxf(head + 0.3, 1.0), LIGHT_POS.z)
	light.position = Vector3(lp.x, lp.y, -lp.z)

# Kamera-Stelle (Angelica) aus PlayerDemoCamera.lua [kind][Rasse][Geschlecht]
func demo_pos(race: int, gender: int) -> Vector3:
	var by_race = cam_table.get(kind, {})
	var pair = by_race.get(race, []) if by_race is Dictionary else []
	if pair is Array and pair.size() > clampi(gender, 0, 1) and pair[clampi(gender, 0, 1)] is Vector3:
		return pair[clampi(gender, 0, 1)]
	return FALLBACK_POS

# Beim Beenden das Modell freigeben (sonst hielte es Gitter / Materialien über das Ende hinaus, "resources still in use")
func _exit_tree() -> void:
	if model != null:
		model.free_model()
		model = null
	_key = ""

func _take_warnings() -> void:
	if model == null:
		return
	for w in model.warnings:
		if not w in warnings:
			warnings.append(w)
			push_warning("Gesicht: " + w)
	model.warnings.clear()

# Lua-Tabelle PlayerDemoCamera (Dictionary mit Zahl-Schlüsseln) -> {Art: {Rasse: [Vector3 männlich, Vector3 weiblich]}}
static func parse_table(t) -> Dictionary:
	var out = {}
	if not t is Dictionary:
		return out
	for k in t:
		if not t[k] is Dictionary:
			continue
		var races = {}
		for r in t[k]:
			var pair = t[k][r]
			if not pair is Dictionary:
				continue
			var v = []
			for i in [1, 2]:
				var p = pair.get(i)
				if p is Dictionary and p.has(1) and p.has(2) and p.has(3):
					v.append(Vector3(float(p[1]), float(p[2]), float(p[3])))
				else:
					v.append(null)
			races[int(r)] = v
		out[int(k)] = races
	return out
