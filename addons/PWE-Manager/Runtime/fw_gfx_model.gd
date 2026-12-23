@tool
extends Node3D

# ====================================================
# Halter eines Modell-Elements 160 der nativen Laufzeit (Performance-Fahrplan 4, S3d). Gezeichnet wird das Modell vom
# Treiber der Knoten-GFX (GFX/gfx_model_160.gd: Modell instanzieren, Materialien wie A3DSkinRender, Farbe, Aktion) als
# Kind "Model_GFX" - dessen eigene Uhr ist aus (set_process(false)): Lage, Farbe samt Alpha der GFX und die Zeit der Aktion
# rechnet der Effekt-Manager (manager.rs tick_models) und gibt sie je Bild über fw_apply.
# Aufbau: Halter (dieses Skript, Name beliebig) -> Element-Knoten "Element_<Nr>_0_ID_160" (fw_gfx_model_el.gd: parsed_data
# RenderLayer / SrcBlend - der Treiber liest Zeichenrang und SrcBlend ONE wie vom Element-Knoten) -> Treiber "Model_GFX".
# make() baut die Vorlage (außerhalb des Baums); der Manager kopiert sie je Instanz (duplicate_node) und legt die Kopien
# nach dem Ende in seinen Vorrat.
# ====================================================

const DRIVER = "res://addons/PWE-Manager/GFX/gfx_model_160.gd"
const SELF = "res://addons/PWE-Manager/Runtime/fw_gfx_model.gd"
const ELEMENT = "res://addons/PWE-Manager/Runtime/fw_gfx_model_el.gd"
const NATIVE = "res://addons/PWE-Manager/Runtime/fw_gfx.gd"
const Parser = preload("../GFX/gfx_parser.gd")

var driver: Node3D = null

func _ready() -> void:
	driver = get_child(0).get_node_or_null("Model_GFX") as Node3D if get_child_count() > 0 else null
	if driver != null:
		driver.set_process(false) # die Uhr hat der Manager

# Lage der GFX in der Welt, Lage des Modells im Raum der GFX (Scale * GetTranMatrix), Keypoint-Farbe mal Alpha der GFX,
# Zeit der Aktion in ms
func fw_apply(world: Transform3D, local: Transform3D, color: Color, action_ms: float, el_ms: float = 0.0) -> void:
	if driver == null:
		return
	global_transform = world
	driver.transform = local # Element-Knoten ohne eigene Lage
	driver._apply_color(color)
	# Pixel-Shader der .sdr (S3f Teil 2): Zeit wie gfx_model_160.gd apply_time - Elementzeit seit StartTime
	for m in driver._dis_mats:
		m.set_shader_parameter("Dis_Time", el_ms)
	for e in driver._eps_mats:
		e[0].set_shader_parameter("Eps_C", Parser.ps_consts_at(e[1], el_ms))
	_pose(action_ms)
	driver.visible = true
	visible = true

func _pose(action_ms: float) -> void: # ECModels: Folge der Grundaktionen (fw_gfx_ecm.gd)
	if driver._player != null and driver._anim_name != &"":
		driver._apply_action(action_ms)

# Vorlage aus model_infos (manager.rs) und dem umgewandelten Modell (null = fehlt: zeichnet nichts wie der Knoten); shader_tex:
# Stufe-1-Textur des Pixel-Shaders (S3f Teil 2, info "shader"), wie sie der Import als Shader_Tex setzt
static func make(info: Dictionary, model: Resource, shader_tex: Texture2D = null, holder: String = SELF, driver_script: String = DRIVER) -> Node3D:
	var h: Node3D = load(holder).new()
	h.name = "Modell"
	var el: Node3D = load(ELEMENT).new()
	el.name = "Element_%d_0_ID_160" % (int(info.get("index", 0)) + 1)
	el.parsed_data = {"RenderLayer": str(int(info.get("layer", 0))), "SrcBlend": "2" if bool(info.get("src_one", false)) else "5"}
	if info.has("shader"): # ShaderFile / ShaderTex / _ps_consts wie im Element-Knoten der Knoten-GFX (gfx_parser.gd apply_dissolve)
		el.parsed_data.merge(load(NATIVE).dissolve_data(info["shader"]))
	h.add_child(el)
	el.owner = h
	var d = Node3D.new()
	d.set_script(load(driver_script))
	d.name = "Model_GFX"
	d.Model_Path = str(info.get("path", ""))
	d.Model_Resource = model
	d.Action_Name = str(info.get("act", ""))
	d.Action_Loops = int(info.get("loops", 1))
	d.Shader_Tex = shader_tex
	d.Facing_Dir = false
	d.Blend_Add = bool(info.get("add", false))
	d.Alpha_Compare = bool(info.get("alpha_cmp", false))
	d.Z_Write = bool(info.get("write_z", false))
	d.Z_Test = bool(info.get("z_test", true))
	# _can_fade des Treibers liest die Keypoints: kann die Farbe unter Alpha 1 fallen, ein Platzhalter mit Alpha < 1
	# (die Keypoints selbst rechnet der Manager)
	d.keypoints = [{"color": Color(1, 1, 1, 0.5), "ctrls": []}] if bool(info.get("fade", false)) else []
	el.add_child(d)
	d.owner = h
	return h
