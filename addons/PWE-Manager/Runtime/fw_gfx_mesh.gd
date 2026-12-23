@tool
extends RefCounted

# ====================================================
# Modelle 160 der nativen GFX auf der Grafikkarte (Performance-Fahrplan 4, G5; Rust: gfxmodel.rs). Aus dem umgewandelten
# Modell (PackedScene: Skeleton3D, AnimationPlayer, gehäutete Netze) werden
#   - je Aktion eine Textur mit allen Knochen-Matrizen (FwGfxManager.bake_action), geteilt über alle GFX (_models, schwach
#     gehalten: die Materialien halten sie),
#   - je Fläche ein Netz für das MultiMesh des Effekt-Managers,
#   - je Element und Fläche ein Material. Drei Arten, jede zeichnet genau wie der Halter vorher (fw_gfx_model.gd über
#     GFX/gfx_model_160.gd _prepare_material):
#       Effekt      durchsichtig, additiv oder mit Pixel-Shader der .sdr: der Shader des Treibers (model_shader_code)
#       deckend     mit WriteZ, ohne Ausblenden: das StandardMaterial3D des Modells als eigener Shader (Licht und Schatten von
#                   Godot wie bisher)
#       Reflexion   Modelle mit r_-Texturen (ECM/angelica_reflect.gdshaderinc); beim Ausblenden die durchsichtige Fassung
# In allen häutet der Vertex-Shader selbst (SKIN) und setzt die Ecken in die Welt; Lage, Farbe, Bild der Aktion und Elementzeit
# schreibt der Manager je Modell und Bild in seine Daten-Textur (fw_emit, 5 Texel, mit c0 - c4 der Arten fur / streamlight 10).
# build() liefert null, wenn ein Modell nicht so aufgebaut ist (dann der Halter); ECModels 230 behalten ihren Halter.
# ====================================================

const Parser = preload("../GFX/gfx_parser.gd")
const Driver = preload("../GFX/gfx_model_160.gd")
const REFLECT_INC = "angelica_reflect.gdshaderinc"
const REFLECT = ["res://addons/PWE-Manager/ECM/angelica_reflect.gdshader", "res://addons/PWE-Manager/ECM/angelica_reflect_2s.gdshader"]
const USED_META = &"fw_binds"
const HALF_FROM = 131072 # Byte: kleinere Texturen bleiben immer in Float (die meisten Modelle)
const BACK = 5e-5 # fw_back spiegelnder Flächen additiver Elemente (rank)
const HALF_LIMIT = 24.0 # größere Werte (Verschiebungen in m) in RGBA-Float statt Half (wie ECM/angelica_gpu_anim.gd)

const SKIN_HEAD = """// Modell auf der Grafikkarte (Runtime/fw_gfx_mesh.gd): Daten je Modell in fw_emit ab fw_first, Knochen-Matrizen in fw_bones
uniform highp sampler2D fw_emit : filter_nearest, repeat_disable;
uniform highp sampler2D fw_bones : filter_nearest, repeat_disable;
uniform int fw_first = 0;
uniform int fw_stride = 5;
uniform int fw_base = 0; // erste Bind-Spalte dieses Netzes
uniform float fw_back = 0.0; // Anteil des Abstands zur Kamera nach hinten (rank), im Bild an derselben Stelle

// sRGB -> linear wie Color.srgb_to_linear
vec3 fw_linear(vec3 c) {
	return mix(pow((max(c, vec3(0.0)) + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), c * (1.0 / 12.92), lessThan(c, vec3(0.04045)));
}

// Farbe des Elements: Godot rechnet eine Color als Material-Wert nur unter Vulkan linear um (auch die des StandardMaterial3D)
vec3 fw_tint(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return fw_linear(c);
#endif
}

vec4 fw_em(int i) { return texelFetch(fw_emit, ivec2(i % 256, i / 256), 0); }

void fw_add(int col, vec4 t, float w, inout vec4 m0, inout vec4 m1, inout vec4 m2) {
	if (w <= 0.0) return;
	float y = floor(t.x);
	float k = t.x - y;
	ivec2 a = ivec2((fw_base + col) * 3, int(y));
	m0 += texelFetch(fw_bones, a, 0) * (w * (1.0 - k));
	m1 += texelFetch(fw_bones, a + ivec2(1, 0), 0) * (w * (1.0 - k));
	m2 += texelFetch(fw_bones, a + ivec2(2, 0), 0) * (w * (1.0 - k));
	if (k > 0.0) {
		a.y = int(min(y + 1.0, t.y));
		m0 += texelFetch(fw_bones, a, 0) * (w * k);
		m1 += texelFetch(fw_bones, a + ivec2(1, 0), 0) * (w * k);
		m2 += texelFetch(fw_bones, a + ivec2(2, 0), 0) * (w * k);
	}
}

"""
const SKIN = """	int fw_at = fw_first + INSTANCE_ID * fw_stride;
	vec4 fw_color = fw_em(fw_at + 3); // Keypoint-Farbe, Alpha samt GFX
	vec4 fw_time = fw_em(fw_at + 4); // Zeile der Aktion, letzte Zeile, Elementzeit ms
	{
		vec4 m0 = vec4(0.0);
		vec4 m1 = vec4(0.0);
		vec4 m2 = vec4(0.0);
		fw_add(int(BONE_INDICES.x), fw_time, BONE_WEIGHTS.x, m0, m1, m2);
		fw_add(int(BONE_INDICES.y), fw_time, BONE_WEIGHTS.y, m0, m1, m2);
		fw_add(int(BONE_INDICES.z), fw_time, BONE_WEIGHTS.z, m0, m1, m2);
		fw_add(int(BONE_INDICES.w), fw_time, BONE_WEIGHTS.w, m0, m1, m2);
		vec4 v = vec4(VERTEX, 1.0);
		v = vec4(dot(m0, v), dot(m1, v), dot(m2, v), 1.0);
		vec3 n = normalize(vec3(dot(m0.xyz, NORMAL), dot(m1.xyz, NORMAL), dot(m2.xyz, NORMAL)));
		vec4 w0 = fw_em(fw_at);
		vec4 w1 = fw_em(fw_at + 1);
		vec4 w2 = fw_em(fw_at + 2);
		VERTEX = vec3(dot(w0, v), dot(w1, v), dot(w2, v));
		VERTEX += (VERTEX - CAMERA_POSITION_WORLD) * fw_back;
		NORMAL = normalize(vec3(dot(w0.xyz, n), dot(w1.xyz, n), dot(w2.xyz, n)));
	}
"""

# StandardMaterial3D der Effekt-Modelle (ECM/angelica_model_builder.gd _material) als Shader: Rauheit 1, Glanz, Leuchten mal
# Textur, Alpha-Test. Farben kommen als sRGB-Werte und werden erst nach dem Malnehmen umgerechnet (wie Godot die Material-Farbe)
const LIT = """shader_type spatial;
render_mode blend_mix, depth_draw_always, %s, diffuse_burley, specular_schlick_ggx%s;

// Deckendes GFX-Modell (Runtime/fw_gfx_mesh.gd)
uniform sampler2D tex_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform bool has_tex = false;
uniform vec4 fw_albedo = vec4(1.0);
uniform vec3 fw_emissive = vec3(0.0);
uniform float specular = 0.5;
uniform bool alpha_one = false; // SrcBlend ONE: das Alpha des Keypoints zählt nicht
varying flat vec4 v_albedo;
varying flat vec3 v_emission;

{HEAD}void vertex() {
{SKIN}	v_albedo = vec4(fw_tint(fw_albedo.rgb * fw_color.rgb), fw_albedo.a * (alpha_one ? 1.0 : fw_color.a));
	v_emission = fw_tint(fw_emissive * fw_color.rgb);
}

void fragment() {
	vec4 t = has_tex ? texture(tex_albedo, UV) : vec4(1.0);
	ALBEDO = v_albedo.rgb * t.rgb;
	METALLIC = 0.0;
	SPECULAR = specular;
	ROUGHNESS = 1.0;
	EMISSION = v_emission * t.rgb;
{ALPHA}}
"""

# Gebackenes Modell mit einer Aktion, geteilt über alle Elemente
class Model extends RefCounted:
	var surfaces = [] # [Netz (eine Fläche), Material des Modells, erste Bind-Spalte]
	var tex: ImageTexture
	var times = PackedFloat32Array()
	var length = 1.0
	var bounds = PackedFloat32Array() # je Zeile Mitte und Radius der Kugel um das Modell

static var _models = {} # "<Szene>|<Aktion>" -> WeakRef auf Model
static var _single = {} # "<Netz>|<Fläche>" -> WeakRef auf ArrayMesh (Netze mit mehreren Flächen)
static var _shaders = {}
static var _warm = [] # je Shader-Variante ein kleines Dreieck (warm_models)
static var _warm_many = [] # ... dasselbe Dreieck WARM_MANY-mal
const WARM_MANY = 64 # 192 Punkte: ab 128 je Zeichenaufruf nimmt der OpenGL-Treiber von AMD eine zweite Fassung des Shaders

static func release() -> void:
	_models.clear()
	_single.clear()
	_shaders.clear()
	_warm.clear()
	_warm_many.clear()

# Feste Shader-Menge der Modelle zum Vorwärmen (FwGfxManager.warm_models zeichnet jede ein Bild lang über denselben Weg): alle
# Varianten, die in den 1383 GFX mit Modellen der Spieldaten vorkommen; Netz im Format der umgewandelten Modelle. many: das Dreieck
# WARM_MANY-mal im Netz (S6: OpenGL zeichnete sonst das erste größere Modell je Shader ~65 ms lang)
static func warm_models(many: bool = false) -> Array:
	var made = _warm_many if many else _warm
	if not made.is_empty():
		return made
	var white = Image.create(4, 4, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	var tex = ImageTexture.create_from_image(white)
	var bones = Image.create_from_data(3, 1, false, Image.FORMAT_RGBAF,
		PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0]).to_byte_array())
	var m = Model.new()
	m.tex = ImageTexture.create_from_image(bones)
	var a = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.02, -0.02, 0), Vector3(0, 0.02, 0), Vector3(0.02, -0.02, 0)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2.ZERO, Vector2.RIGHT, Vector2.DOWN])
	a[Mesh.ARRAY_BONES] = PackedInt32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
	a[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
	var index = PackedInt32Array()
	for i in WARM_MANY if many else 1:
		index.append_array([0, 1, 2])
	a[Mesh.ARRAY_INDEX] = index
	var tri = ArrayMesh.new()
	tri.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var shaders = [] # [Shader, deckend]
	for v in [[true, false], [false, false], [true, true], [false, true]]: # [additiv, WriteZ mit Pixel-Shader]
		shaders.append([effect_shader(v[0], true, v[1]), false])
	for v in [[BaseMaterial3D.CULL_BACK, 0], [BaseMaterial3D.CULL_BACK, 1], [BaseMaterial3D.CULL_DISABLED, 0],
			[BaseMaterial3D.CULL_DISABLED, 1], [BaseMaterial3D.CULL_DISABLED, 2]]: # [Seiten, 0 deckend / 1 Alpha-Test / 2 durchsichtig]
		shaders.append([lit_shader(v[0], v[1], true), v[1] < 2])
	for path in REFLECT:
		var code = (load(path) as Shader).code
		shaders.append([reflect_shader(code, false), true])
		if Parser.forward_plus():
			shaders.append([reflect_shader(code, true), false])
	for s in shaders:
		var mat = ShaderMaterial.new()
		mat.shader = s[0]
		for n in ["tex_albedo", "texture_albedo", "texture_reflect"]:
			mat.set_shader_parameter(n, tex)
		mat.set_shader_parameter("has_tex", true)
		_common(mat, m, [null, null, 0], 5)
		made.append({"layers": [[[tri, mat, s[1]]]], "times": PackedFloat32Array([0.0]), "length": 0.0,
			"bounds": PackedFloat32Array([0.0, 0.0, 0.0, 0.05]), "sort": false, "cull": false, "eps": false})
	return made

# Beschreibung für FwGfxManager.set_model_meshes; null = Halter nehmen. info: model_infos, data: parsed_data des Elements wie beim
# Halter (RenderLayer / SrcBlend / ShaderFile / _ps_consts)
static func build(info: Dictionary, scene: Resource, data: Dictionary, shader_tex: Texture2D) -> Variant:
	if not scene is PackedScene:
		return null
	var act = str(info.get("act", "")).strip_edges()
	var m = _model(scene, act)
	if m == null:
		return null
	var mode = Parser.dissolve_mode(data)
	var add = bool(info.get("add", false))
	var write_z = bool(info.get("write_z", false))
	var effect = add or not write_z or bool(info.get("fade", false)) or mode > 0
	var full = []
	var faded = []
	var fades = false
	var sort = false
	var shadow = false
	var mirror_add = false
	var stride = 10 if mode > Parser.EPS_MODEL_ONLY else 5
	for s in m.surfaces:
		var src: Material = s[1]
		var mat: ShaderMaterial
		var casts = false
		var fade_mat: ShaderMaterial = null
		if src is ShaderMaterial and mode == 0:
			mat = _reflect(src, false)
			if mat == null:
				return null
			casts = true
			mirror_add = add
			# GL kennt kein Ausblenden über GeometryInstance3D.transparency (bisher ebenso); mit SrcBlend ONE zählt das Alpha nicht
			if Parser.forward_plus() and not Parser.src_one(data):
				fade_mat = _reflect(src, true)
			if add:
				mat.set_shader_parameter("fw_back", BACK)
		else:
			var base: BaseMaterial3D = src as BaseMaterial3D
			if src is ShaderMaterial:
				base = Driver._base_material(src)
			elif base == null:
				base = StandardMaterial3D.new()
			if effect:
				mat = _effect(base, info, data, shader_tex, write_z and mode > 0)
				sort = sort or not add
			else:
				mat = _lit(base, info, data)
				casts = mat.shader != null and not mat.get_meta(&"blend", false)
				sort = sort or not casts
			mat.render_priority = priority(info)
		_common(mat, m, s, stride)
		shadow = shadow or casts
		full.append([s[0], mat, casts])
		# Schicht für das Ausblenden: spiegelnde Flächen mit eigenem Shader, die übrigen (z.B. die Flügel am Zauberschild) mit einer
		# Kopie ihres Materials - fw_first gehört zu einer Schicht
		if fade_mat != null:
			_common(fade_mat, m, s, stride)
		fades = fades or fade_mat != null
		faded.append([s[0], fade_mat, false])
	if fades:
		for i in faded.size():
			if faded[i][1] == null:
				faded[i][1] = full[i][1].duplicate()
				faded[i][1].set_meta(&"fw_model", m)
				faded[i][2] = full[i][2]
	return {"layers": [full, faded] if fades else [full], "times": m.times, "length": m.length, "bounds": m.bounds,
		"sort": sort, "cull": not shadow, "eps": stride == 10, "order": priority(info) - (1000 if mirror_add else 0)}

# Modelle einer GFX, die genau aufeinander liegen (Schichten der Harfe des Barden, Zauberschilde), in der Reihenfolge des
# Originals zeichnen: nach Ebene und Element. Spiegelnde Flächen additiver Elemente zeichnet der Client bisher deckend statt
# additiv (angelica_reflect.gdshader) - sie kommen zuerst und liegen ein wenig hinter dem Schild, das sie sonst abdunkeln
static func rank(meshes: Array) -> void:
	var order = []
	for i in meshes.size():
		if meshes[i] != null:
			order.append([meshes[i]["order"], i])
	order.sort()
	for k in order.size():
		meshes[order[k][1]]["rank"] = k

static func _common(mat: ShaderMaterial, m: Model, s: Array, stride: int) -> void:
	mat.set_shader_parameter("fw_bones", m.tex)
	mat.set_shader_parameter("fw_base", s[2])
	mat.set_shader_parameter("fw_stride", stride)
	mat.set_meta(&"fw_model", m) # hält das gebackene Modell für die nächste GFX mit demselben

# Platz in der Zeichenreihenfolge wie gfx_parser.gd element_priority über den Namen des Element-Knotens
static func priority(info: Dictionary) -> int:
	return clampi(int(Parser.LAYER_RANK.get(int(info.get("layer", 0)), 0)) * Parser.ORDER_STEP
		+ clampi(int(info.get("index", 0)), 0, Parser.ORDER_STEP - 1), Parser.WARP_PRIORITY + 1, Material.RENDER_PRIORITY_MAX)

# ====================================================
# Materialien
# ====================================================
static func _effect(src: BaseMaterial3D, info: Dictionary, data: Dictionary, shader_tex: Texture2D, z_write: bool) -> ShaderMaterial:
	var sm = ShaderMaterial.new()
	sm.shader = effect_shader(bool(info.get("add", false)), bool(info.get("z_test", true)), z_write)
	sm.set_shader_parameter("tex_albedo", src.albedo_texture)
	sm.set_shader_parameter("has_tex", src.albedo_texture != null)
	sm.set_shader_parameter("alpha_ref", Driver.ALPHA_REF if bool(info.get("alpha_cmp", false)) else 0.0)
	Parser.apply_src_blend(sm, data)
	Parser.apply_dissolve(sm, data, shader_tex)
	_colors(sm, src)
	return sm

static func _colors(sm: ShaderMaterial, src: BaseMaterial3D) -> void:
	var a = src.albedo_color # als Vector4: eine Color rechnete Godot beim Setzen nach linear um
	sm.set_shader_parameter("fw_albedo", Vector4(a.r, a.g, a.b, a.a))
	var e = src.emission * src.emission_energy_multiplier if src.emission_enabled else Color.BLACK
	sm.set_shader_parameter("fw_emissive", Vector3(e.r, e.g, e.b))

# Shader des Treibers mit Farbe, Leuchten, Elementzeit und Konstanten je Modell statt je Material
static func effect_shader(add: bool, z_test: bool, z_write: bool) -> Shader:
	var key = "e|%s|%s|%s" % [add, z_test, z_write]
	if not _shaders.has(key):
		var c = Driver.model_shader_code(add, z_test, z_write)
		for r in [
			["uniform vec4 albedo = vec4(1.0);", "uniform vec4 fw_albedo = vec4(1.0);\nvarying flat vec4 albedo;\nvarying flat float fw_ms;\nvarying flat int fw_row;"],
			["uniform vec3 emissive = vec3(0.0);", "uniform vec3 fw_emissive = vec3(0.0);"],
			["uniform vec4 Eps_C[5];", "//"],
			["float dis_t = Dis_Time;", "float dis_t = fw_ms;"],
			["void vertex() {\n", "%svoid vertex() {\n%s\talbedo = vec4(fw_tint(fw_albedo.rgb * fw_color.rgb), fw_albedo.a * fw_color.a);\n\tvec3 emissive = fw_emissive * fw_color.rgb;\n\tfw_ms = fw_time.z;\n\tfw_row = fw_at + 5;\n"
				% [SKIN_HEAD, SKIN]]]:
			if not r[0] in c:
				push_error("fw_gfx_mesh: Zeile fehlt im Modell-Shader: " + r[0].strip_edges())
			c = c.replace(r[0], r[1])
		for k in 5:
			c = c.replace("Eps_C[%d]" % k, "fw_em(fw_row + %d)" % k)
		_shaders[key] = Parser.shared_shader(c)
	return _shaders[key]

static func _lit(src: BaseMaterial3D, info: Dictionary, data: Dictionary) -> ShaderMaterial:
	var alpha = 0 # 0 deckend, 1 Alpha-Test, 2 durchsichtig (Material des Modells selbst)
	if bool(info.get("alpha_cmp", false)) or src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
		alpha = 1
	elif src.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		alpha = 2
	var cull = src.cull_mode
	if bool(info.get("mirror", false)) and cull != BaseMaterial3D.CULL_DISABLED: # negativer Maßstab: Umlauf der Dreiecke dreht sich um
		cull = BaseMaterial3D.CULL_BACK if cull == BaseMaterial3D.CULL_FRONT else BaseMaterial3D.CULL_FRONT
	var sm = ShaderMaterial.new()
	sm.shader = lit_shader(cull, alpha, bool(info.get("z_test", true)))
	sm.set_shader_parameter("tex_albedo", src.albedo_texture)
	sm.set_shader_parameter("has_tex", src.albedo_texture != null)
	sm.set_shader_parameter("specular", src.metallic_specular)
	sm.set_shader_parameter("alpha_one", Parser.src_one(data))
	_colors(sm, src)
	sm.set_meta(&"blend", alpha == 2 or not bool(info.get("z_test", true)))
	return sm

static func lit_shader(cull: int, alpha: int, z_test: bool) -> Shader:
	var key = "l|%d|%d|%s" % [cull, alpha, z_test]
	if not _shaders.has(key):
		var a = ""
		if alpha == 1:
			a = "\tALPHA *= v_albedo.a * t.a;\n\tALPHA_SCISSOR_THRESHOLD = %f;\n" % Driver.ALPHA_REF
		elif alpha == 2: # Material-Alpha unter Forward+ wie gfx_parser.gd srgb_alpha
			a = "#if CURRENT_RENDERER != RENDERER_COMPATIBILITY\n\tALPHA *= pow(clamp(v_albedo.a, 0.0, 1.0), %f) * t.a;\n#else\n\tALPHA *= v_albedo.a * t.a;\n#endif\n" % Parser.srgb_alpha_mix
		_shaders[key] = Parser.shared_shader((LIT % [["cull_back", "cull_front", "cull_disabled"][cull], "" if z_test else ", depth_test_disabled"])
			.replace("{HEAD}", SKIN_HEAD).replace("{SKIN}", SKIN).replace("{ALPHA}", a))
	return _shaders[key]

# Reflexion: derselbe Shader wie am Modell mit eigenem vertex(); fade = Ausblenden über das GFX-Alpha
static func _reflect(src: ShaderMaterial, fade: bool) -> ShaderMaterial:
	if src.shader == null or not REFLECT_INC in src.shader.code or "void vertex()" in src.shader.code:
		return null
	var sm = ShaderMaterial.new()
	sm.shader = reflect_shader(src.shader.code, fade)
	for u in src.shader.get_shader_uniform_list():
		var v = src.get_shader_parameter(u["name"])
		if v != null:
			sm.set_shader_parameter(u["name"], v)
	sm.render_priority = src.render_priority # wie am Halter: nicht der Rang des Elements
	return sm

static func reflect_shader(code: String, fade: bool) -> Shader:
	var key = "r|%d|%s" % [code.hash(), fade]
	if not _shaders.has(key):
		var c = code
		var at = c.find("#include")
		var head = "varying flat float fw_fade;\n" + SKIN_HEAD + "void vertex() {\n" + SKIN + "\tfw_fade = fw_color.a;\n}\n\n"
		if fade: # wie GeometryInstance3D.transparency = 1 - gfx_parser.gd srgb_alpha, ebenso ohne Tiefe zu schreiben
			head = ("#define SNEAK_ALPHA\n#if CURRENT_RENDERER == RENDERER_COMPATIBILITY\n#define sneak_alpha clamp(fw_fade, 0.0, 1.0)\n#else\n"
				+ "#define sneak_alpha pow(clamp(fw_fade, 0.0, 1.0), %f)\n#endif\n") % Parser.srgb_alpha_mix + head
		_shaders[key] = Parser.shared_shader(c.substr(0, at) + head + c.substr(at))
	return _shaders[key]

# ====================================================
# Modell: Netze und Aktion
# ====================================================
static func _model(scene: PackedScene, act: String) -> Model:
	var key = "%d|%s" % [scene.get_instance_id(), act.to_lower()]
	var m: Model = _models[key].get_ref() if _models.has(key) else null
	if m != null:
		return m
	var root = scene.instantiate()
	m = _bake(root, act, scene.resource_path)
	root.free()
	if m != null:
		_models[key] = weakref(m)
	return m

static func _bake(root: Node, act: String, path: String) -> Model:
	var player: AnimationPlayer = null
	for n in root.find_children("*", "AnimationPlayer", true, false):
		player = n
		break
	var anim: Animation = null
	if player != null and act != "":
		var found = _match(player, act)
		if found != &"":
			anim = player.get_animation(found)
		else:
			push_warning("GFX Model: Aktion '%s' nicht im Modell %s gefunden" % [act, path])
	var m = Model.new()
	var sk: Skeleton3D = null
	var bones = PackedInt32Array()
	var binds: Array[Transform3D] = []
	var centers = PackedVector3Array()
	var radii = PackedFloat32Array()
	var parts = [] # je Fläche [Bind-Spalten, Mitte, Radius]
	for g in root.find_children("*", "GeometryInstance3D", true, false):
		var mi = g as MeshInstance3D
		if mi == null or mi.mesh == null or mi.skin == null or mi.mesh.get_blend_shape_count() > 0:
			return null
		var s = mi.get_node_or_null(mi.skeleton) as Skeleton3D
		if s == null or (sk != null and s != sk) or not _at_origin(mi, root) or not mi.visible:
			return null
		sk = s
		var base = bones.size()
		var box = mi.mesh.get_aabb()
		for b in mi.skin.get_bind_count():
			var bone = mi.skin.get_bind_bone(b)
			if bone < 0:
				bone = sk.find_bone(mi.skin.get_bind_name(b))
			if bone < 0:
				return null
			bones.append(bone)
			binds.append(mi.skin.get_bind_pose(b))
			centers.append(box.get_center())
			radii.append(box.size.length() * 0.5)
		for f in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_format(f) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS:
				return null
			var one = _surface_mesh(mi.mesh, f)
			m.surfaces.append([one, mi.material_override if mi.material_override != null else mi.get_active_material(f), base])
			var used = PackedInt32Array()
			for b in one.get_meta(USED_META, range(mi.skin.get_bind_count())):
				used.append(base + b)
			box = one.get_aabb()
			parts.append([used, box.get_center(), box.size.length() * 0.5])
	if sk == null or bones.is_empty():
		return null
	var d: Dictionary = ClassDB.class_call_static("FwGfxManager", "bake_action", sk, anim, bones, binds, centers, radii, parts)
	if d.is_empty():
		return null
	m.times = d["times"]
	m.length = float(d["length"])
	m.bounds = d["bounds"]
	var img = Image.create_from_data(bones.size() * 3, m.times.size(), false, Image.FORMAT_RGBAF, (d["data"] as PackedFloat32Array).to_byte_array())
	if float(d["big"]) <= HALF_LIMIT and img.get_data_size() > HALF_FROM:
		img.convert(Image.FORMAT_RGBAH)
	m.tex = ImageTexture.create_from_image(img)
	return m

# Angelica-Aktionsname -> Animation (gfx_model_160.gd _match_animation)
static func _match(player: AnimationPlayer, act: String) -> StringName:
	var names = player.get_animation_list()
	for n in names:
		if n == act:
			return StringName(n)
	for n in names:
		if n.get_slice("/", n.get_slice_count("/") - 1).to_lower() == act.to_lower():
			return StringName(n)
	return &""

static func _at_origin(n: Node, root: Node) -> bool:
	while n != null:
		if n is Node3D and not (n as Node3D).transform.is_equal_approx(Transform3D.IDENTITY):
			return false
		if n == root:
			break
		n = n.get_parent()
	return true

# Eine Fläche als eigenes Netz (Godot zeichnet ein MultiMesh nur mit einem Material für alle Flächen); eine einzige: das Netz selbst
static func _surface_mesh(mesh: Mesh, f: int) -> Mesh:
	if mesh.get_surface_count() == 1:
		return mesh
	var key = "%d|%d" % [mesh.get_instance_id(), f]
	var old = _single[key].get_ref() if _single.has(key) else null
	if old != null:
		return old
	var out = ArrayMesh.new()
	var flags = mesh.surface_get_format(f) & (Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
	var a = mesh.surface_get_arrays(f)
	out.add_surface_from_arrays(mesh.surface_get_primitive_type(f), a, [], {}, flags)
	var used = {} # genutzte Binds: Hülle der Fläche
	for k in a[Mesh.ARRAY_BONES].size():
		if a[Mesh.ARRAY_WEIGHTS][k] > 0.0:
			used[a[Mesh.ARRAY_BONES][k]] = true
	out.set_meta(USED_META, used.keys())
	_single[key] = weakref(out)
	return out
