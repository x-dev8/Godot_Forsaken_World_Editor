@tool
extends Node3D

# ====================================================
# Modell eines Elements 160 (A3DGFXModel) unter seinem Halter (Runtime/fw_gfx_model.gd): instanziert das Modell, legt seine
# Materialien an und setzt Farbe und Aktion. Lage, Keypoint-Farbe und die Zeit der Aktion rechnet der Effekt-Manager
# (Runtime/rust/src/manager.rs tick_models), der Halter reicht sie je Bild durch (_apply_color, _apply_action).
# A3DGFXModel::TickAnimation / UpdateModel:
#   Farbe     = kp.m_color: RGB skaliert das Material (MTL_SCALED), Alpha -> SetTransparent(1 - a)
#   Aktion    = PlayActionByNameDC(ModelActName, Loops) beim ersten aktiven Tick
# Modelle, die der Manager auf der Grafikkarte zeichnet (Runtime/fw_gfx_mesh.gd), brauchen diesen Knoten nicht; sie nutzen nur
# model_shader_code() und _base_material().
# ====================================================

const GfxParser = preload("gfx_parser.gd")

const ALPHA_REF = 84.0 / 255.0 # SetAlphaRef(84) der Angelica-Modell-Elemente

@export_group("Model")
## ModelPath aus der .gfx (relativ zu gfx\Models\), nur zur Info
@export var Model_Path: String = ""
## Konvertiertes Modell: PackedScene (.glb / .gltf / .tscn ...) oder Mesh
@export var Model_Resource: Resource:
	set(value):
		Model_Resource = value
		_dirty = true
## ModelActName: Aktion (Animation) des Modells, leer = keine
@export var Action_Name: String = "":
	set(value):
		Action_Name = value
		_dirty = true
## Loops: Wiederholungen der Aktion, -1 = endlos
@export var Action_Loops: int = 1
## DestBlend ONE / INVSRCCOLOR: additiv statt Alpha-Mischung
@export var Blend_Add: bool = false:
	set(value):
		Blend_Add = value
		_dirty = true
## AlphaCmp: Alpha-Test mit Referenz 84
@export var Alpha_Compare: bool = false:
	set(value):
		Alpha_Compare = value
		_dirty = true
## WriteZ: Tiefe schreiben (sonst wie ein Effekt im transparenten Durchgang)
@export var Z_Write: bool = false:
	set(value):
		Z_Write = value
		_dirty = true
## ZEnable: Tiefentest
@export var Z_Test: bool = true:
	set(value):
		Z_Test = value
		_dirty = true
## Stufe-1-Textur des Pixel-Shaders der .sdr (ShaderTex bzw. Textur der .sdr, gfx_parser.gd eps_texture): beim Import gesetzt,
## damit das Spiel sie nicht erst zur Laufzeit aus den Spieldaten holt
@export var Shader_Tex: Texture2D = null:
	set(value):
		Shader_Tex = value
		_dirty = true

## Kann die Keypoint-Farbe je unter Alpha 1 fallen? Dann liegt das Modell von Anfang an im Alpha-Durchgang
@export var Can_Fade: bool = false:
	set(value):
		Can_Fade = value
		_dirty = true

var _dirty = true
var _model: Node = null
var _player: AnimationPlayer = null
var _anim_name: StringName = &""
var _alpha_geometries: Array = [] # Geometrie mit fremdem Material (ShaderMaterial): Alpha über transparency
var _materials: Array = [] # {mat, albedo, emission, srgb: Alpha unter Forward+ umgerechnet (B29)}
# Je Material-Art (Quelle + Zustand der .gfx) bleibt das erste benutzte Material (B30): Godot gibt den Shader eines BaseMaterial3D frei,
# sobald kein Material derselben Art mehr lebt - endete die letzte GFX mit diesem Modell, übersetzte die nächste ihn neu
# (~7 ms je Material; Eingefroren 冰冻.gfx des Eispfeils: 16 - 21 ms bei jedem Treffer, so 1,5 ms)
static var _shader_keep = {}

# Gemerkte Materialien freigeben (Weltwechsel, P5-A): sie hielten die Texturen und Shader der Modell-GFX jeder besuchten Map
static func release_kept_materials() -> void:
	_shader_keep.clear()
var _last_color = null


func _ready() -> void:
	if _dirty:
		rebuild_model()
	# Bis zum ersten fw_apply unsichtbar: wird die GFX nach dem Takt des Bildes eingehängt, zeichnete das Bild sonst das Modell in
	# Ruhestellung - beim Bogen von Stich der Qual ein schwarz-weißes Brett an den Füßen (Video-Fahrplan V7)
	if not Engine.is_editor_hint():
		visible = false


# ====================================================
# MODELL INSTANZIEREN (A3DGFXModel::ChangeModel)
# ====================================================
func rebuild_model() -> void:
	_dirty = false
	if _model != null:
		remove_child(_model)
		_model.queue_free()
	_model = null
	_player = null
	_anim_name = &""
	_alpha_geometries.clear()
	_materials.clear()
	_dis_mats.clear()
	_eps_mats.clear()
	_eps_cache = -1
	_last_color = null

	var inst: Node = null
	if Model_Resource is PackedScene:
		inst = (Model_Resource as PackedScene).instantiate()
	elif Model_Resource is Mesh:
		inst = MeshInstance3D.new()
		inst.mesh = Model_Resource
	if inst == null:
		return

	# Die Aktion steuert _apply_action, nichts darf von selbst abspielen
	_player = _find_player(inst)
	if _player != null:
		_player.autoplay = ""
		_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		_anim_name = _match_animation(_player, Action_Name.strip_edges())
		if _anim_name == &"" and Action_Name.strip_edges() != "":
			push_warning("GFX Model: Aktion '" + Action_Name + "' nicht im Modell " + Model_Path + " gefunden")

	add_child(inst, false, Node.INTERNAL_MODE_BACK)
	_model = inst
	_setup_materials(inst)

func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children(true):
		var p = _find_player(child)
		if p != null:
			return p
	return null

# Angelica-Aktionsname -> Godot-Animation (auch in benannten Bibliotheken, ohne Groß/Klein)
func _match_animation(player: AnimationPlayer, act_name: String) -> StringName:
	if act_name == "":
		return &""
	var names = player.get_animation_list()
	for n in names:
		if n == act_name:
			return StringName(n)
	for n in names:
		if n.get_slice("/", n.get_slice_count("/") - 1).to_lower() == act_name.to_lower():
			return StringName(n)
	return &""

# Eigene Materialkopien: Farbe skalieren (MTL_SCALED) + Blend / Z-Zustand der .gfx
func _setup_materials(node: Node) -> void:
	if node is GeometryInstance3D:
		var own_alpha = false
		if node is MeshInstance3D and node.mesh != null:
			var mi: MeshInstance3D = node
			own_alpha = true
			if mi.material_override != null:
				mi.material_override = _prepare_material(mi.material_override)
				own_alpha = _own(mi.material_override)
			else:
				for s in range(mi.mesh.get_surface_count()):
					var nm = _prepare_material(mi.get_active_material(s))
					mi.set_surface_override_material(s, nm)
					own_alpha = own_alpha and _own(nm)
		if not own_alpha:
			_alpha_geometries.append(node)
	for child in node.get_children(true):
		_setup_materials(child)

# Material mit Farbe / Alpha aus _apply_color (eigene Kopie oder eigener Shader)
static func _own(m: Material) -> bool:
	return m is BaseMaterial3D or (m != null and m.has_meta(MODEL_SHADER_META))

func _prepare_material(src: Material) -> Material:
	var mat: BaseMaterial3D
	if src == null:
		mat = StandardMaterial3D.new()
	elif src is BaseMaterial3D:
		mat = src.duplicate()
	elif src is ShaderMaterial and not Engine.is_editor_hint() and _eps_mode() > 0:
		# Der Pixel-Shader der .sdr ersetzt auch einen Shader des Modells (z.B. Reflexion r_...): A3DSkinRender zeichnet mit
		# RAO_NOPIXELSHADER nur dessen Grundtextur (GetBaseTexture)
		mat = _base_material(src)
	else:
		return src # ShaderMaterial: Alpha nur über GeometryInstance3D.transparency (Forward+ / Mobile)
	if not Engine.is_editor_hint() and (Blend_Add or not Z_Write or Can_Fade or _eps_mode() > 0):
		return _effect_material(mat)

	# Ohne WriteZ zeichnet Angelica das Modell nach der Szene wie einen Effekt.
	# Kann es ausblenden, liegt es von Anfang an im Alpha-Durchgang (kein Shaderwechsel zur Laufzeit).
	if Blend_Add or not Z_Write or Can_Fade:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif Alpha_Compare:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = ALPHA_REF
	if Blend_Add:
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	# Zeichenreihenfolge wie die übrigen Elemente (B10, RenderLayer und Platz in der Datei): ohne sie lagen z.B. die weißen
	# additiven Schichten (FRONT4) des Bogens von Stich der Qual unter seinen türkisen und dunklen (Video-Fahrplan V7)
	mat.render_priority = _render_priority()
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS if Z_Write else BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.no_depth_test = not Z_Test
	if not Engine.is_editor_hint():
		var key = "%d|%s|%s|%s|%s|%s" % [src.get_instance_id() if src != null else 0, Blend_Add, Z_Write, Z_Test, Can_Fade, Alpha_Compare]
		if not _shader_keep.has(key):
			_shader_keep[key] = mat # das benutzte Material selbst (eine bloße Kopie hält nur die Hälfte, gemessen 8,8 statt 1,4 ms)
	var albedo = mat.albedo_color
	var srgb = mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA
	if srgb: # Vulkan (Forward+): Material-Alpha wie gfx_parser.gd srgb_blend (B29), GL unverändert
		mat.albedo_color.a = GfxParser.srgb_alpha(albedo.a, Blend_Add)
	_materials.append({"mat": mat, "albedo": albedo, "emission": mat.emission, "srgb": srgb})
	return mat


# Durchsichtiges Modell im Spiel wie A3DGFXModel / A3DSkinRender des Originals (Video-Fahrplan V7), statt Godots
# Standard-Material:
#  - Licht wie Fixed Function in Gamma-Werten (D3D-Vertex-Licht): Farbe = Textur * min(1, Leuchten + Material * (Umgebung
#    der Gegend + GFX-Licht * N·L)); das GFX-Licht ist das feste von AfxGetLightparam (Diffus 0,8 / 0,8 / 0,9, Richtung
#    0 / -0,7 / 1 - der FW-Client setzt keinen eigenen), die Umgebung der globale Wert angelica_ambient. Material = Farbe der
#    .ski mal Keypoint-Farbe (MTL_SCALED: Umgebung, Diffus und Leuchten skaliert).
#  - AlphaCmp als Alpha-Test (Referenz 84) auch beim Mischen: die zarten Ränder der schwarzen Schicht des Bogens von
#    Stich der Qual fallen weg wie im Original (Godots Standard-Material kennt Alpha-Test nur ohne Mischen - dort lag ein
#    dunkler Saum um den Bogen).
#  - Ausgabe, GFX-Alpha, SrcBlend ONE und Nebel wie alle GFX-Shader (gfx_parser.gd add_gfx_alpha / srgb_blend).
#  - Pixel-Shader der .sdr (ShaderFile, gfx_parser.gd PIXEL-SHADER DER ELEMENTE): Auflösen / Fließen über den gemeinsamen Code,
#    die Modell-Arten (Dis_Mode ab 7: feste Stufen wie 高光, fur, streamlight) hier mit Stufe 1 an v_sph = oT1 der
#    Skin-Vertex-Shader (skin_mesh_m4_s.txt: Kugelkarte aus der Normalen im Kameraraum, 0,5 + 0,5 * n.x / 0,5 - 0,5 * n.y; die
#    Welt liegt hier gespiegelt und das Bild wird zurückgespiegelt - mirror_view.gd -, daher -x). Ein Modell mit WriteZ schreibt
#    dabei Tiefe wie das Original (Variante depth_draw_always nur für diese Elemente).
const MODEL_SHADER_META = &"gfx_model_shader"
const GFX_LIGHT = "vec3(0.8, 0.8, 0.9)" # AfxGetLightparam: Diffus
const GFX_LIGHT_DIR = "vec3(0.0, -0.7, 1.0)" # AfxGetLightparam: Richtung (Lichtlauf)
const FF_GLSL = """uniform ivec4 Ff_Ops = ivec4(0); // feste Stufen (Dis_Mode 7): Farbe / Alpha Stufe 0, Farbe / Alpha Stufe 1 (gfx_parser.gd FF_STAGES)
uniform vec4 Ff_Factor = vec4(1.0); // texturefactor
uniform vec4 Eps_C[5]; // c0..c4 zur Elementzeit (Skript, Dis_Mode 8 / 9)

vec4 ff_arg(int a, vec4 cur, vec4 dif, vec4 tex) {
	return a == 0 ? cur : (a == 1 ? dif : (a == 2 ? tex : Ff_Factor));
}

// D3D-Texturstufe: Op * 16 + Arg1 * 4 + Arg2
vec4 ff_op(int code, vec4 cur, vec4 dif, vec4 tex) {
	int op = code / 16;
	vec4 a1 = ff_arg((code / 4) % 4, cur, dif, tex);
	vec4 a2 = ff_arg(code % 4, cur, dif, tex);
	if (op == 1) {
		return a1;
	} else if (op == 2) {
		return a2;
	} else if (op == 3) {
		return a1 * a2;
	} else if (op == 4) {
		return clamp(a1 + a2, 0.0, 1.0);
	} else if (op == 5) {
		return clamp(a1 + a2 - 0.5, 0.0, 1.0);
	} else if (op == 6) {
		return mix(a2, a1, tex.a);
	}
	return cur;
}

"""
const FF_FRAGMENT = """	if (Dis_Mode == 7) {
		vec4 t1 = texture(Dis_Tex, v_sph);
		vec4 s0 = vec4(ff_op(Ff_Ops.x, dif, dif, t).rgb, ff_op(Ff_Ops.y, dif, dif, t).a);
		px = vec4(ff_op(Ff_Ops.z, s0, dif, t1).rgb, ff_op(Ff_Ops.w, s0, dif, t1).a);
	} else if (Dis_Mode == 8) {
		vec4 t1 = texture(Dis_Tex, v_sph);
		px = vec4((mix(clamp(t * Eps_C[1], 0.0, 1.0), t1, t1.a) * dif).rgb, t.a * dif.a);
	} else if (Dis_Mode == 9) {
		vec4 s = texture(Dis_Tex, (v_sph - 0.5) * Eps_C[2].x + vec2(Eps_C[0].x, Eps_C[1].x) - 0.5);
		s = vec4(s.rgb * Eps_C[3].rgb, s.a * Eps_C[4].x);
		px = clamp(vec4(mix(px.rgb, 2.0 * s.rgb, s.a), px.a + s.a), 0.0, 1.0);
	}
"""

static func model_shader_code(add: bool, z_test: bool, z_write: bool = false) -> String:
	var c = "shader_type spatial;\n"
	c += "render_mode %s, %s, cull_disabled, unshaded%s;\n\n" % ["blend_add" if add else "blend_mix",
		"depth_draw_always" if z_write else "depth_draw_never", "" if z_test else ", depth_test_disabled"]
	c += "// GFX-Modell (gfx_model_160.gd): Licht wie A3DSkinRender, Alpha-Test AlphaCmp\n"
	c += "global uniform vec4 angelica_ambient;\n"
	c += "uniform sampler2D tex_albedo : filter_linear_mipmap, repeat_enable;\n"
	c += "uniform bool has_tex = false;\n"
	c += "uniform vec4 albedo = vec4(1.0);\n"
	c += "uniform vec3 emissive = vec3(0.0);\n"
	c += "uniform float alpha_ref = 0.0;\n"
	c += "varying vec3 v_light;\n"
	c += "varying vec2 v_sph;\n"
	c += FF_GLSL
	c += "void vertex() {\n"
	c += "\tvec3 n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);\n"
	c += "\tfloat ndl = max(dot(n, -normalize(" + GFX_LIGHT_DIR + ")), 0.0);\n"
	c += "\tv_light = clamp(emissive + albedo.rgb * (angelica_ambient.rgb + " + GFX_LIGHT + " * ndl), 0.0, 1.0);\n"
	c += "\tvec3 vn = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);\n"
	c += "\tv_sph = vec2(0.5 - 0.5 * vn.x, 0.5 - 0.5 * vn.y);\n"
	c += "}\n\n"
	c += "void fragment() {\n"
	c += "\tvec4 t = has_tex ? texture(tex_albedo, UV) : vec4(1.0);\n"
	c += "\tvec4 dif = vec4(v_light, albedo.a);\n"
	c += "\tvec4 px = t * dif;\n"
	c += FF_FRAGMENT
	c += "\tif (alpha_ref > 0.0 && px.a < alpha_ref) {\n\t\tdiscard;\n\t}\n"
	c += "\tALBEDO = px.rgb;\n"
	c += "\tALPHA = px.a;\n"
	c += "}\n"
	return GfxParser.add_gfx_alpha(c)

var _dis_mats = [] # Materialien mit Element-Pixel-Shader 1-6 (Elementzeit als Dis_Time)
var _eps_mats = [] # [Material, PSConst-Blöcke] der Modell-Arten 8 / 9 (c0..c4 im Skript, Eps_C)

# Pixel-Shader-Art der .sdr des Elements (gfx_parser.gd dissolve_mode), 0 = keine
var _eps_cache = -1
func _eps_mode() -> int:
	if _eps_cache < 0:
		var el = get_parent()
		var d = el.get("parsed_data") if el != null else null
		_eps_cache = GfxParser.dissolve_mode(d) if typeof(d) == TYPE_DICTIONARY else 0
	return _eps_cache

# Grundtextur und Farben eines Modell-Shaders (angelica_model_light.gd reflect_material: texture_albedo / albedo / emission)
static func _base_material(sm: ShaderMaterial) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	for n in ["texture_albedo", "tex_albedo", "albedo_texture"]:
		var t = sm.get_shader_parameter(n)
		if t is Texture2D:
			m.albedo_texture = t
			break
	var c = sm.get_shader_parameter("albedo")
	if c is Color:
		m.albedo_color = c
	var e = sm.get_shader_parameter("emission")
	if e is Vector3 and e != Vector3.ZERO:
		m.emission_enabled = true
		m.emission = Color(e.x, e.y, e.z)
	return m

func _effect_material(src: BaseMaterial3D) -> ShaderMaterial:
	var sm = ShaderMaterial.new()
	sm.shader = GfxParser.shared_shader(model_shader_code(Blend_Add, Z_Test, Z_Write and _eps_mode() > 0))
	sm.set_meta(MODEL_SHADER_META, true)
	var tex = src.albedo_texture
	sm.set_shader_parameter("tex_albedo", tex)
	sm.set_shader_parameter("has_tex", tex != null)
	sm.set_shader_parameter("alpha_ref", ALPHA_REF if Alpha_Compare else 0.0)
	sm.render_priority = _render_priority()
	var el = get_parent()
	var d = el.get("parsed_data") if el != null else null
	if typeof(d) == TYPE_DICTIONARY:
		GfxParser.apply_src_blend(sm, d)
		GfxParser.apply_dissolve(sm, d, Shader_Tex) # Pixel-Shader der .sdr: Zeit setzt der Halter (Dis_Time bzw. Eps_C)
		var mode = int(sm.get_shader_parameter("Dis_Mode") if sm.get_shader_parameter("Dis_Mode") != null else 0)
		if mode > 0 and mode < GfxParser.EPS_MODEL_ONLY:
			_dis_mats.append(sm)
		elif mode > GfxParser.EPS_MODEL_ONLY:
			_eps_mats.append([sm, GfxParser.ps_const_blocks(d)])
	var emission = src.emission * src.emission_energy_multiplier if src.emission_enabled else Color.BLACK
	_materials.append({"mat": sm, "albedo": src.albedo_color, "emission": emission, "shader": true})
	return sm

# Platz in der Zeichenreihenfolge (gfx_parser.gd element_priority): das Element mit seinen Daten ist der Eltern-Node
# (Runtime/fw_gfx_model_el.gd)
func _render_priority() -> int:
	var el = get_parent()
	var d = el.get("parsed_data") if el != null else null
	if typeof(d) != TYPE_DICTIONARY or d.is_empty():
		return 0
	return GfxParser.element_priority(el, d)

# ====================================================
# FARBE UND AKTION (A3DGFXModel::TickAnimation / UpdateModel)
# ====================================================
# RGB skaliert die Materialfarbe, Alpha die Deckkraft des ganzen Modells
# (Materialalpha statt GeometryInstance3D.transparency: wirkt auch im Compatibility-Renderer)
func _apply_color(c: Color) -> void:
	if _last_color != null and c.is_equal_approx(_last_color):
		return
	_last_color = c
	var ca = 1.0 if _is_src_one() else c.a # SrcBlend ONE: Alpha zählt nicht (gfx_parser.gd SRC_ONE)
	for m in _materials:
		var albedo: Color = m["albedo"]
		var emission: Color = m["emission"]
		if m.get("shader", false): # eigener Shader (_effect_material): Gamma-Werte, Ausgabe macht der Shader
			m["mat"].set_shader_parameter("albedo", Color(albedo.r * c.r, albedo.g * c.g, albedo.b * c.b, albedo.a * c.a))
			m["mat"].set_shader_parameter("emissive", Vector3(emission.r * c.r, emission.g * c.g, emission.b * c.b))
			continue
		var a = albedo.a * ca
		if m.get("srgb", false):
			a = GfxParser.srgb_alpha(a, Blend_Add)
		m["mat"].albedo_color = Color(albedo.r * c.r, albedo.g * c.g, albedo.b * c.b, a)
		m["mat"].emission = Color(emission.r * c.r, emission.g * c.g, emission.b * c.b, emission.a)
	for g in _alpha_geometries:
		g.transparency = 1.0 - GfxParser.srgb_alpha(ca, false)

# SrcBlend ONE des Elements (Daten am Eltern-Node, wie _render_priority)
var _src_one_cache = -1
func _is_src_one() -> bool:
	if _src_one_cache < 0:
		var el = get_parent()
		var d = el.get("parsed_data") if el != null else null
		_src_one_cache = 1 if typeof(d) == TYPE_DICTIONARY and GfxParser.src_one(d) else 0
	return _src_one_cache == 1

# PlayActionByNameDC(name, Loops): nach Loops Durchläufen bleibt das letzte Bild stehen
func _apply_action(action_ms: float) -> void:
	var anim = _player.get_animation(_anim_name)
	if anim == null:
		return
	var length = anim.length
	var pos = action_ms / 1000.0
	if length <= 0.0:
		pos = 0.0
	elif Action_Loops >= 0 and pos >= length * maxi(1, Action_Loops):
		pos = maxf(0.0, length - 0.0001)
	else:
		pos = fmod(pos, length)
	if _player.assigned_animation != _anim_name:
		_player.play(_anim_name)
		_player.pause()
	_player.seek(pos, true)
