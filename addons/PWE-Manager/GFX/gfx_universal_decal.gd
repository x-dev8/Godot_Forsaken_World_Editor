@tool
extends RefCounted

# ====================================================
# Universal-Shader der Decals 100 / 101 / 102 und des Schweifs 110 (Performance-Fahrplan P1-e, U3); 102 (Billboard-Decal,
# A3DDecalEx::Update_Billboard) sind zwei gekreuzte Flächen: die zweite Fläche (Cross_Plane) liegt in der Ebene ZY
# ====================================================
# create_id_100.gd / create_id_101.gd bauen ihren Shader-Text weiter wie bisher und merken sich dabei die Entscheidungen,
# die sie aus den Daten treffen (info: welche CtrlMethods in welcher Reihenfolge, Keypoint-Zeiten, BindEle, welche
# Parameter vorhanden sind). build() schreibt daraus einen Text, der nur noch vom Typ und der Render-Variante abhängt
# (Blend, Tiefentest, Warp 1), und legt alle Werte ins Material bzw. in die Datentextur GFX_Data.
# Die Rechnung ist Zeile für Zeile die des alten Texts (Zeit-Synchronisation, CtrlMethods, Größe, Drehung, Bahnen,
# Billboard, Bildfolge, Warp).
# Datentextur (gd(i), 64 Texel je Zeile):
#   0  (CtrlMethods, Bahnen, Version, 0)   1 (erster Texel der CtrlMethods, der Bahnen, der Pfade, 0)
#   2  Keypoint-0-Farbe   3 Keypoint-0-Richtung   4 (Keypoint-0-Position, Keypoint-0-Scale)
#   je CtrlMethod ENTRY: (Typ, StartTime, EndTime, Keypoint-Basis), (Keypoint-Dauer, Vel, Acc, Zeit des Transforms?),
#      A, B, 6 Stufenwerte; A / B: 100 Dir / (blockiert), 104 Pos / (blockiert), 105 ColorDelta, 106 ScaleChage,
#      107 BaseColor / (Amplitude, WaveLen, Persistence, OctaveNum), 108 / 111 TimeSpan 1 - 4 / (TimeSpan 5, Count),
#      109 - / (Amplitude, WaveLen, Persistence, OctaveNum), 110 - / (erster Pfad-Texel, Punkte, CalcDir); Typ 0 = nichts
#   je Bahn ENTRY: (Typ, StartTime, EndTime, Keypoint-Basis), (Keypoint-Dauer, Vel, Acc, 0), Pos, Axis
#   Pfade (Type_110_Pos_Array, je Punkt ein Texel)
# ====================================================

const KPS = preload("gfx_keypoint_shader.gd")
const ENTRY = 10
const TIME_RANGE = 60000.0


# -> [Shader-Text, Material-Werte]
static func build(parent_node: Node, parsed_data: Dictionary, param_types: Dictionary, info: Dictionary, old: Dictionary,
		normal_billboard: bool, blend: String, z_disabled: bool, has_warp: bool, times: Array) -> Array:
	var declared = {}
	var a = {}
	var c = "shader_type spatial;\n"
	c += "render_mode " + blend + ", depth_draw_opaque, cull_disabled, unshaded" + (", depth_test_disabled" if z_disabled else "") + ";\n\n"
	if has_warp:
		c += preload("gfx_parser.gd").WARP_UNIFORM
	c += "varying float v_current_time;\n"
	c += "varying vec4 v_base_color;\n\n"

	c += "group_uniforms Time_Settings;\n"
	c += "uniform bool Time_Manual = false;\n"
	c += "uniform float Time_Rate = 1.0; // Tempo der eigenen Zeit (Freilauf der Map-Effekte, gfx_data_node.gd)\n"
	c += "uniform float Time : hint_range(0.0, %.6f) = 0.0;\n" % TIME_RANGE
	c += "uniform float GlobalLoopTime;\nuniform float LocalStartTime;\nuniform float LocalTotalTime;\nuniform bool Is_Endless;\n"
	c += "group_uniforms;\n\n"
	a["GlobalLoopTime"] = times[0]
	a["LocalStartTime"] = times[1]
	a["LocalTotalTime"] = times[2]
	a["Is_Endless"] = times[3]

	c += "group_uniforms Main_Parameters;\n"
	c += KPS.declare_main_universal(parent_node, parsed_data, param_types, declared, a, func(_k): return false)
	c += "uniform sampler2D TexFile;\n"
	if old.has("TexFile"):
		a["TexFile"] = old["TexFile"]
	c += "group_uniforms;\n\n"
	# Ersatzwerte des alten Texts für fehlende Parameter
	if not info.get("has_interval", false):
		a["TexInterval"] = 50

	c += "group_uniforms Universal;\n"
	c += "uniform bool Bind_On;\nuniform float Bind_Start;\nuniform float Bind_Total;\nuniform float Bind_Delay;\nuniform float Bind_Repeat;\n"
	c += "uniform bool Has_Width;\nuniform bool Has_Height;\nuniform float U_Org1;\nuniform float U_Org2;\n"
	c += "uniform bool Cross_Plane = false; // 102: zweite Fläche des Kreuzes (create_id_100.gd build_cross_node)\n"
	c += "uniform sampler2D GFX_Data : filter_nearest;\n"
	c += "group_uniforms;\n\n"
	var bind: Array = info.get("bind", [])
	a["Bind_On"] = not bind.is_empty()
	a["Bind_Start"] = bind[0] if not bind.is_empty() else 0.0
	a["Bind_Total"] = bind[1] if not bind.is_empty() else 0.0
	a["Bind_Delay"] = bind[2] if not bind.is_empty() else 0.0
	a["Bind_Repeat"] = bind[3] if not bind.is_empty() else 0.0
	a["Has_Width"] = parsed_data.has("Width")
	a["Has_Height"] = parsed_data.has("Height")
	a["U_Org1"] = float(old.get("OrgPt_1", 0.5)) if info.get("has_org1", false) else 0.5
	a["U_Org2"] = float(old.get("OrgPt_2", 0.5)) if info.get("has_org2", false) else 0.5
	a["GFX_Data"] = _pack(info, old)

	c += GLSL_FUNCS.replace("%W%", str(KPS.DATA_W))
	c += GLSL_VERTEX.replace("%N%", str(ENTRY)).replace("%BILLBOARD%", BILLBOARD_NORMAL if normal_billboard else BILLBOARD_Z).replace("%SURFACE%", SURFACE) \
		.replace("%ORGX%", "MatchSurface ? U_Org1 : 1.0 - U_Org1" if normal_billboard else "RotFromView ? 1.0 - U_Org1 : U_Org1")
	c += _fragment(blend, has_warp, normal_billboard)
	return [c, a]


# Schweif 110 (create_id_110.gd): gleiche Datentextur, eigene Rechnung (get_curve_data, Querschnitte, SegLife-Maske);
# Variante zusätzlich nach aktivem Warp und Bind 0 (Lage-Geschichte) -> [Shader-Text, Material-Werte]
static func build_trail(parent_node: Node, parsed_data: Dictionary, param_types: Dictionary, info: Dictionary, old: Dictionary,
		blend: String, z_disabled: bool, warp_active: bool, trail_world: bool, times: Array) -> Array:
	var declared = {}
	var a = {}
	var c = "shader_type spatial;\n"
	c += "render_mode " + blend + ", depth_draw_opaque, cull_disabled, unshaded" + (", depth_test_disabled" if z_disabled else "") + ";\n\n"
	if warp_active:
		c += preload("gfx_parser.gd").WARP_UNIFORM
	c += "varying float v_current_time;\n"
	c += "varying vec4 v_base_color;\n\n"
	c += "// --- TRAIL PARAMETER ---\n"
	c += "uniform int SegLife : hint_range(25, 10000, 25) = 1000;\n"
	c += "uniform float Speed_Vel = 1.0;\n"
	c += "uniform float FadeLength : hint_range(0.01, 0.5) = 0.15;\n\n"
	for k in ["SegLife", "Speed_Vel", "FadeLength"]:
		if old.has(k):
			a[k] = old[k]
	c += "group_uniforms Time_Settings;\n"
	c += "uniform bool Time_Manual = false;\n"
	c += "uniform float Time_Rate = 1.0; // Tempo der eigenen Zeit (Freilauf der Map-Effekte, gfx_data_node.gd)\n"
	c += "uniform float Time : hint_range(0.0, %.6f) = 0.0;\n" % TIME_RANGE
	c += "uniform float GlobalLoopTime;\nuniform float LocalStartTime;\nuniform float LocalTotalTime;\nuniform bool Is_Endless;\n"
	c += "group_uniforms;\n\n"
	a["GlobalLoopTime"] = times[0]
	a["LocalStartTime"] = times[1]
	a["LocalTotalTime"] = times[2]
	a["Is_Endless"] = times[3]
	c += "group_uniforms Main_Parameters;\n"
	c += KPS.declare_main_universal(parent_node, parsed_data, param_types, declared, a,
		func(k): return k in ["SegLife", "Speed_Vel", "FadeLength", "Bind", "BindEle"])
	c += "uniform sampler2D TexFile;\n"
	if old.has("TexFile"):
		a["TexFile"] = old["TexFile"]
	c += "uniform sampler2D GFX_Data : filter_nearest;\n"
	c += "group_uniforms;\n\n"
	if not info.get("has_interval", false):
		a["TexInterval"] = 50
	a["GFX_Data"] = _pack(info, old)
	c += GLSL_FUNCS.replace("%W%", str(KPS.DATA_W))
	c += TRAIL_CURVE.replace("%N%", str(ENTRY))
	if trail_world:
		c += preload("gfx_parser.gd").trail_code()
	c += TRAIL_VERTEX.replace("%WORLD%", TRAIL_WORLD if trail_world else "")
	c += TRAIL_FRAGMENT
	if warp_active:
		c += preload("gfx_parser.gd").warp_fragment("tex_color", "v_base_color.a * mask")
	else:
		c += "\ttex_color *= v_base_color;\n"
		c += "\tALBEDO = tex_color.rgb;\n\tALPHA = tex_color.a * mask;\n"
	c += "}\n"
	return [c, a]


static func _v(v) -> Vector4:
	if v == null:
		return Vector4.ZERO
	if v is Color:
		return Vector4(v.r, v.g, v.b, v.a)
	if v is Vector4:
		return v
	if v is Vector3:
		return Vector4(v.x, v.y, v.z, 0.0)
	if v is Quaternion:
		return Vector4(v.x, v.y, v.z, v.w)
	if v is bool:
		return Vector4(1.0 if v else 0.0, 0, 0, 0)
	if typeof(v) == TYPE_STRING:
		var t = str(v).to_lower()
		if t == "true" or t == "false":
			return Vector4(1.0 if t == "true" else 0.0, 0, 0, 0)
		return Vector4(float(t) if t.is_valid_float() else 0.0, 0, 0, 0)
	return Vector4(float(v), 0, 0, 0)

static func _pack(info: Dictionary, old: Dictionary) -> ImageTexture:
	var ctrls: Array = info.get("ctrls", [])
	var orbits: Array = info.get("orbits", [])
	var ctrl_base = 5
	var orbit_base = ctrl_base + ctrls.size() * ENTRY
	var path_base = orbit_base + orbits.size() * ENTRY
	var t: Array = []
	t.resize(path_base)
	t.fill(Vector4.ZERO)
	var paths: Array = []
	t[2] = _v(old.get("KP_0_Color")) if info.get("kp0_color", false) else Vector4.ONE
	t[3] = _v(old.get("KP_0_Direction")) if info.get("kp0_dir", false) else Vector4(0, 0, 0, 1)
	var pos = _v(old.get("KP_0_Position")) if info.get("kp0_pos", false) else Vector4.ZERO
	t[4] = Vector4(pos.x, pos.y, pos.z, _v(old.get("KP_0_Scale")).x if info.get("kp0_scale", false) else 1.0)
	for k in ctrls.size():
		var e: Dictionary = ctrls[k]
		var cb = ctrl_base + k * ENTRY
		var p = "CtrlMethod_" + str(e["i"]) + "_"
		var g = func(n: String) -> Vector4: return _v(old.get(p + n))
		var ty = int(e["t"])
		var A = Vector4.ZERO
		var B = Vector4.ZERO
		match ty:
			100:
				A = g.call("Dir")
				B = Vector4(1.0 if e["blocked"] else 0.0, 0, 0, 0)
			104:
				A = g.call("Pos")
				B = Vector4(1.0 if e["blocked"] else 0.0, 0, 0, 0)
			105:
				A = g.call("ColorDelta")
			106:
				A = g.call(str(e.get("scale_key", "ScaleChange")))
			107:
				A = g.call("BaseColor")
				B = Vector4(g.call("Amplitude").x, g.call("WaveLen").x, g.call("Persistence").x, g.call("OctaveNum").x)
			109:
				B = Vector4(g.call("Amplitude").x, g.call("WaveLen").x, g.call("Persistence").x, g.call("OctaveNum").x)
			108, 111:
				var base = "Color" if ty == 108 else "Scale"
				A = Vector4(g.call("TimeSpan").x, g.call("TimeSpan_2").x, g.call("TimeSpan_3").x, g.call("TimeSpan_4").x)
				B = Vector4(g.call("TimeSpan_5").x, g.call("Count").x, 0, 0)
				for s in range(6):
					t[cb + 4 + s] = g.call(base if s == 0 else base + "_" + str(s + 1))
			110:
				var count = int(e.get("count", 0))
				var arr = old.get(p + "Type_110_Pos_Array", PackedVector3Array())
				B = Vector4(path_base + paths.size(), count, 1.0 if e.get("calc", false) else 0.0, 0)
				for j in maxi(count, 0):
					var v: Vector3 = arr[j] if j < arr.size() else Vector3.ZERO
					paths.append(Vector4(v.x, v.y, v.z, 0.0))
		t[cb] = Vector4(ty, g.call("StartTime").x, g.call("EndTime").x, e["base"])
		t[cb + 1] = Vector4(e["dur"], g.call("Vel").x, g.call("Acc").x, 1.0 if e["tr"] else 0.0)
		t[cb + 2] = A
		t[cb + 3] = B
	for k in orbits.size():
		var e: Dictionary = orbits[k]
		var cb = orbit_base + k * ENTRY
		var p = "CtrlMethod_" + str(e["i"]) + "_"
		t[cb] = Vector4(int(e["t"]), _v(old.get(p + "StartTime")).x, _v(old.get(p + "EndTime")).x, e["base"])
		t[cb + 1] = Vector4(e["dur"], _v(old.get(p + "Vel")).x, _v(old.get(p + "Acc")).x, 0.0)
		t[cb + 2] = _v(old.get(p + "Pos"))
		t[cb + 3] = _v(old.get(p + "Axis"))
	t.append_array(paths)
	t[0] = Vector4(ctrls.size(), orbits.size(), KPS.DATA_VERSION, 0)
	t[1] = Vector4(ctrl_base, orbit_base, path_base, 0)
	return KPS.texture_from_texels(t)


# has_warp: nur Elemente mit Warp 1 (create_id_100 / 101); normal_billboard = 101: Bildschirm-Warp, sonst 3D mal 0,5
static func _fragment(blend: String, has_warp: bool, normal_billboard: bool = false) -> String:
	var c = "void fragment() {\n"
	c += "\t// --- SICHTBARKEITS-PRÜFUNG ---\n"
	c += "\tif (!Is_Endless && (v_current_time < LocalStartTime || v_current_time > LocalTotalTime)) {\n\t\tdiscard;\n\t}\n\n"
	c += "\tvec2 final_uv = UV;\n"
	c += "\tif (UReverse) {\n\t\tfinal_uv.x = 1.0 - final_uv.x;\n\t}\n"
	c += "\tif (VReverse) {\n\t\tfinal_uv.y = 1.0 - final_uv.y;\n\t}\n"
	c += "\t// --- TILE MODE & SPRITE ANIMATION (ab StartTime, wie create_id_140) ---\n"
	c += "\tfloat f_cols = max(1.0, float(TexCol));\n"
	c += "\tfloat f_rows = max(1.0, float(TexRow));\n"
	c += "\tfloat f_interval = max(1.0, float(TexInterval));\n"
	c += "\tif (TileMode) {\n"
	c += "\t\tfinal_uv.x *= f_cols;\n\t\tfinal_uv.y *= f_rows;\n"
	c += "\t\tfinal_uv.x += (max(0.0, v_current_time - LocalStartTime) / 1000.0) * float(TexSpeed_1);\n"
	c += "\t\tfinal_uv.y += (max(0.0, v_current_time - LocalStartTime) / 1000.0) * float(TexSpeed_2);\n"
	c += "\t} else {\n"
	c += "\t\tif (f_cols > 1.0 || f_rows > 1.0) {\n"
	c += "\t\t\tfloat total_frames = f_cols * f_rows;\n"
	c += "\t\t\tfloat current_frame = floor(max(0.0, v_current_time - LocalStartTime) / f_interval);\n"
	c += "\t\t\tcurrent_frame = mod(current_frame, total_frames);\n"
	c += "\t\t\tfloat frame_x = mod(current_frame, f_cols);\n"
	c += "\t\t\tfloat frame_y = floor(current_frame / f_cols);\n"
	c += "\t\t\tfinal_uv.x = (final_uv.x / f_cols) + (frame_x / f_cols);\n"
	c += "\t\t\tfinal_uv.y = (final_uv.y / f_rows) + (frame_y / f_rows);\n"
	c += "\t\t}\n\t}\n"
	c += "\tif (UVExchg) {\n\t\tfinal_uv = final_uv.yx;\n\t}\n"
	c += "\n\tvec4 tex_color = texture(TexFile, final_uv);\n"
	if has_warp:
		c += "\tif (Warp) {\n"
		if normal_billboard: # 101: Bildschirm-Warp (A3DTLWARPVERTEX), Größe auf dem Bild aus der Flächen-Koordinate UV
			c += preload("gfx_parser.gd").warp_fragment("tex_color", "v_base_color.a", "\t\t", "UV")
		else: # 100 / 102: 3D-Warp, A3DDecalEx::DrawToBuffer Alpha * 0,5
			c += preload("gfx_parser.gd").warp_fragment("tex_color", "v_base_color.a", "\t\t", "", 0.5)
		c += "\t} else {\n"
		c += "\t\ttex_color *= v_base_color;\n"
		c += "\t\tALBEDO = tex_color.rgb;\n\t\tALPHA = tex_color.a;\n\t}\n"
	else:
		c += "\ttex_color *= v_base_color;\n"
		c += "\tALBEDO = tex_color.rgb;\n\tALPHA = tex_color.a;\n"
	c += "}\n"
	return c


const GLSL_FUNCS = """vec4 gd(int i) {
	return texelFetch(GFX_Data, ivec2(i % %W%, i / %W%), 0);
}

// --- NOISE FUNKTIONEN FÜR CTRL 107 & 109 ---
float hash12(float p) {
	return fract(sin(p * 12.9898) * 43758.5453);
}
float noise1D(float p) {
	float i = floor(p);
	float f = fract(p);
	return mix(hash12(i), hash12(i + 1.0), f * f * (3.0 - 2.0 * f));
}
float fbm1D(float x, int octaves, float persistence) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 8; ++i) {
		if (i >= octaves) break;
		v += a * noise1D(x);
		x *= 2.0;
		a *= persistence;
	}
	return v;
}

// Mehrstufige Übergänge des Decals (108 / 111): Count Stufen, danach der letzte Zielwert
vec4 decal_stage(int cb, float t_ms) {
	vec4 A = gd(cb + 2);
	vec4 B = gd(cb + 3);
	int count = int(B.y);
	vec4 v_out = gd(cb + 4);
	float cur_time = 0.0;
	for (int k = 1; k <= 5; k++) {
		if (count >= k && (k == 1 || t_ms > cur_time - 0.0001)) {
			float ts = max(0.0001, k < 5 ? A[k - 1] : B.x);
			if (t_ms <= cur_time + ts) v_out = mix(gd(cb + 3 + k), gd(cb + 4 + k), (t_ms - cur_time) / ts);
			cur_time += ts;
		}
	}
	if (t_ms > cur_time) {
		v_out = gd(cb + 4 + clamp(count, 0, 5));
	}
	return v_out;
}

"""

const GLSL_VERTEX = """void vertex() {
	// --- ZEIT-SYNCHRONISATION ---
	float active_time = Time_Manual ? Time : (TIME * 1000.0 * Time_Rate);
	v_current_time = 0.0;
	float f_repeat = float(RepeatCount);
	float f_delay = float(RepeatDelay);
	float loop_active_duration = max(0.001, LocalTotalTime - StartTime);
	float loop_full_duration = loop_active_duration + max(0.0, f_delay);
	if (LocalTotalTime <= 0.0) {
		v_current_time = active_time;
	} else {
		float t_global = active_time;
		if (f_repeat >= 0.0) {
			t_global = mod(active_time, max(0.001, GlobalLoopTime));
		}
		float t_since_start = t_global - StartTime;
		if (t_since_start < 0.0) {
			v_current_time = t_global;
		} else {
			float current_loop = floor(t_since_start / loop_full_duration);
			if (f_repeat >= 0.0 && current_loop >= f_repeat) {
				v_current_time = t_global;
			} else {
				float t_in_loop = mod(t_since_start, loop_full_duration);
				v_current_time = StartTime + t_in_loop;
			}
		}
	}
	v_base_color = gd(2);

	// --- TRANSFORM ZEIT (FÜR BIND-ELE SYNCHRONISATION) ---
	float v_transform_time = v_current_time;
	if (Bind_On) {
		float b_loop_active = max(0.001, Bind_Total - Bind_Start);
		float b_loop_full = b_loop_active + max(0.0, Bind_Delay);
		if (Bind_Total <= 0.0) {
			v_transform_time = active_time;
		} else {
			float bt_global = active_time;
			if (Bind_Repeat >= 0.0) bt_global = mod(active_time, max(0.001, GlobalLoopTime));
			float bt_since = bt_global - Bind_Start;
			if (bt_since < 0.0) {
				v_transform_time = bt_global;
			} else {
				float b_loop = floor(bt_since / b_loop_full);
				if (Bind_Repeat >= 0.0 && b_loop >= Bind_Repeat) {
					v_transform_time = bt_global;
				} else {
					v_transform_time = Bind_Start + mod(bt_since, b_loop_full);
				}
			}
		}
	}

	// --- CTRL METHODS BERECHNEN ---
	vec3 ctrl_offset = vec3(0.0);
	float ctrl_rot_z = 0.0;
	vec2 ctrl_scale_offset = vec2(0.0);
	float t_elem_local = max(0.0, (v_current_time - LocalStartTime) * 0.001);
	float t_elem_transform = Bind_On ? max(0.0, max(0.0, v_transform_time * 0.001) - (Bind_Start * 0.001))
		: max(0.0, (v_transform_time - LocalStartTime) * 0.001);
	bool apply_path_dir = false;
	vec3 path_align_forward = vec3(0.0, 0.0, 1.0);
	vec4 h0 = gd(0);
	vec4 h1 = gd(1);
	for (int ci = 0; ci < int(h0.x); ci++) {
		int cb = int(h1.x) + ci * %N%;
		vec4 c0 = gd(cb);
		int type = int(c0.x);
		if (type == 0) continue;
		vec4 c1 = gd(cb + 1);
		vec4 A = gd(cb + 2);
		vec4 B = gd(cb + 3);
		float kp_time = max(0.0, (c1.w > 0.5 ? t_elem_transform : t_elem_local) - c0.w);
		float start = c0.y;
		float end = c0.z;
		float t_run = max(0.0, kp_time - start);
		float duration = 0.0;
		if (end != -1.0) {
			duration = max(0.0001, end - start);
			t_run = min(t_run, duration);
		} else if (c1.x != -1.0) {
			duration = max(0.0001, c1.x - start);
			t_run = min(t_run, duration);
		}
		float vel = c1.y;
		float acc = c1.z;
		if (type == 100) {
			vec3 dir = length(A.xyz) > 0.0001 ? normalize(A.xyz) : vec3(0.0);
			float dist = (vel * t_run) + (0.5 * acc * t_run * t_run);
			if (B.x < 0.5) ctrl_offset += dir * dist; // sonst blockiert: ein Type_110 im selben KeyPoint
		} else if (type == 101) {
			ctrl_rot_z += (vel * t_run) + (0.5 * acc * t_run * t_run);
		} else if (type == 104) {
			vec3 diff = gd(4).xyz - A.xyz;
			vec3 dir = length(diff) > 0.0001 ? normalize(diff) : vec3(0.0);
			float dist = (vel * t_run) + (0.5 * acc * t_run * t_run);
			if (B.x < 0.5) ctrl_offset += dir * dist;
		} else if (type == 105) {
			v_base_color += vec4(A.r, A.g, A.a, A.b) * t_run;
			v_base_color.rgb = max(v_base_color.rgb, vec3(0.0));
			v_base_color.a = clamp(v_base_color.a, 0.0, 1.0);
		} else if (type == 106) {
			float ds = clamp(A.x * t_run, A.y - 1.0, A.z - 1.0);
			if (!NoScale_1) ctrl_scale_offset.x += ds;
			if (!NoScale_2) ctrl_scale_offset.y += ds;
		} else if (type == 107) {
			float n = fbm1D(t_run * max(0.001, B.y), int(B.w), B.z);
			float flicker = max(0.0, 1.0 + (n - 0.5) * (B.x * 0.001) * 2.0);
			v_base_color = A * vec4(flicker, flicker, flicker, flicker);
			v_base_color.rgb = max(v_base_color.rgb, vec3(0.0));
			v_base_color.a = clamp(v_base_color.a, 0.0, 1.0);
		} else if (type == 108) {
			v_base_color = decal_stage(cb, t_run * 1000.0);
			v_base_color.rgb = max(v_base_color.rgb, vec3(0.0));
			v_base_color.a = clamp(v_base_color.a, 0.0, 1.0);
		} else if (type == 109) {
			float ds = fbm1D((t_run * 1000.0) / max(0.001, B.y), int(B.w), B.z) * B.x;
			if (!NoScale_1) ctrl_scale_offset.x += ds;
			if (!NoScale_2) ctrl_scale_offset.y += ds;
		} else if (type == 110) {
			int count = int(B.y);
			if (count > 1) {
				int po = int(B.x);
				float progress = 0.0;
				if (duration > 0.001) progress = clamp(t_run / duration, 0.0, 1.0);
				float f_idx = progress * float(count - 1);
				int i0 = int(floor(f_idx));
				int i1 = min(i0 + 1, count - 1);
				vec3 p0 = gd(po + i0).xyz;
				vec3 p1 = gd(po + i1).xyz;
				ctrl_offset += mix(p0, p1, fract(f_idx));
				if (B.z > 0.5) {
					vec3 p_dir = p1 - p0;
					if (length(p_dir) < 0.001 && i0 > 0) p_dir = p0 - gd(po + i0 - 1).xyz;
					if (length(p_dir) > 0.001) {
						apply_path_dir = true;
						path_align_forward = normalize(p_dir);
					}
				}
			}
		} else if (type == 111) {
			float ds = decal_stage(cb, t_run * 1000.0).x - 1.0;
			if (!NoScale_1) ctrl_scale_offset.x += ds;
			if (!NoScale_2) ctrl_scale_offset.y += ds;
		}
	}

	// --- INITIALE GRÖSSE ---
	vec3 local_pos = VERTEX;
	// Anker in x (OrgPt): nach der Keypoint-Richtung bzw. auf dem Boden wie das Original (A3DDecalEx::Fill_Verts_3D: -OrgPt * 2B
	// bis (1 - OrgPt) * 2B - an einem Ende verankerte Streifen wachsen nach innen, der Stern der Engelsharmonie); zur Kamera
	// gedrehte Flächen (101, RotFromView) gespiegelt wie unsere Welt (game/client/mirror_view.gd)
	if (Has_Width) local_pos.x = (UV.x - (%ORGX%)) * (Width * 2.0);
	if (Has_Height) local_pos.y = ((1.0 - U_Org2) - UV.y) * (Height * 2.0);
	local_pos *= gd(4).w;
	// --- DYNAMISCHE SKALIERUNG (CtrlType 106) ---
	local_pos.xy *= max(vec2(0.0), vec2(1.0) + ctrl_scale_offset);
	// --- LOKALE Z-ROTATION (CtrlType 101) ---
	if (!MatchSurface && abs(ctrl_rot_z) > 0.0001) {
		float s = sin(ctrl_rot_z);
		float c = cos(ctrl_rot_z);
		float nx = local_pos.x * c - local_pos.y * s;
		float ny = local_pos.x * s + local_pos.y * c;
		local_pos.x = nx;
		local_pos.y = ny;
	}
	// --- KREUZ (102): zweite Fläche in der Ebene ZY (Update_Billboard: Ecken 0, +-H, +-W) ---
	if (Cross_Plane) local_pos = vec3(0.0, local_pos.y, -local_pos.x);
	// --- ROTATION (Path CalcDir oder KP 0 Direction) ---
	if (apply_path_dir) {
		vec3 forward = path_align_forward;
		vec3 up = vec3(0.0, 1.0, 0.0);
		if (abs(dot(forward, up)) > 0.999) up = vec3(1.0, 0.0, 0.0);
		vec3 right = normalize(cross(up, forward));
		up = normalize(cross(forward, right));
		local_pos = local_pos.x * right + local_pos.y * up + local_pos.z * forward;
	}
	vec4 q0 = gd(3);
	if (MatchSurface) {
%SURFACE%	} else {
		local_pos = local_pos + 2.0 * cross(q0.xyz, cross(q0.xyz, local_pos) + q0.w * local_pos);
	}
	vec3 target_pos = gd(4).xyz;

	// --- 3D ORBIT & ACHSENROTATION (CtrlType 102 & 103) ---
	for (int oi = 0; oi < int(h0.y); oi++) {
		int cb = int(h1.y) + oi * %N%;
		vec4 c0 = gd(cb);
		vec4 c1 = gd(cb + 1);
		float kp_time = max(0.0, t_elem_transform - c0.w);
		float start = c0.y;
		float end = c0.z;
		float t_run = max(0.0, kp_time - start);
		if (end != -1.0) {
			t_run = min(t_run, max(0.0, end - start));
		} else if (c1.x != -1.0) {
			t_run = min(t_run, max(0.0, c1.x - start));
		}
		float angle = (c1.y * t_run) + (0.5 * c1.z * t_run * t_run);
		vec3 pivot = gd(cb + 2).xyz;
		vec3 axis = gd(cb + 3).xyz;
		if (length(axis) > 0.0001 && abs(angle) > 0.0001) {
			vec3 k = normalize(axis);
			float c = cos(angle);
			float s = sin(angle);
			vec3 v_center = target_pos - pivot;
			target_pos = v_center * c + cross(k, v_center) * s + k * dot(k, v_center) * (1.0 - c) + pivot;
			if (int(c0.x) == 102) {
				vec3 v_axis = axis;
				if (RotFromView) {
					v_axis.y = 0.0;
				}
				if (length(v_axis) > 0.0001) {
					vec3 vk = normalize(v_axis);
					local_pos = local_pos * c + cross(vk, local_pos) * s + vk * dot(vk, local_pos) * (1.0 - c);
				}
			}
		}
	}
%BILLBOARD%
	// --- VERSCHIEBUNG (Orbit-Position + Translation aus Ctrl 100/104/110) ---
	local_pos += target_pos + ctrl_offset;
	VERTEX = local_pos;
}

"""

# MatchSurface (A3DDecalEx::Update, Video-Fahrplan V5): das Decal liegt auf dem Boden statt in der Ebene XY der Richtung des
# Keypoints - Breite nach rechts, Höhe nach vorn (vDir = Z um Rad_2D um die Senkrechte gedreht, CtrlType 101 ändert Rad_2D;
# Drehung wie D3DXMatrixRotationY: x' = x cos + z sin, z' = -x sin + z cos); SurfaceUseParentDir: vDir aus der Richtung des
# Keypoints (waagrecht) und dann Rad_2D. Das Original legt die Fläche auf die Dreiecke des Bodens im Umkreis
# (SetupSurfaceData) - hier eine Ebene (gekippt mit dem Node, z.B. der Zielring zur Bodennormale, world_screen.gd).
const SURFACE = """		float surf_a = ctrl_rot_z;
		if (SurfaceUseParentDir) {
			vec3 fz = vec3(0.0, 0.0, 1.0);
			fz = fz + 2.0 * cross(q0.xyz, cross(q0.xyz, fz) + q0.w * fz);
			if (length(fz.xz) > 0.0001) surf_a += atan(fz.x, fz.z);
		}
		float surf_s = sin(surf_a);
		float surf_c = cos(surf_a);
		local_pos = vec3(local_pos.x * surf_c + local_pos.y * surf_s, 0.0, -local_pos.x * surf_s + local_pos.y * surf_c);
"""

# 100: Z-Billboard (RotFromView), sonst keine Ausrichtung zur Kamera
const BILLBOARD_Z = """	// --- Z-BILLBOARD (Richtet sich nach lokaler Z-Achse, rotiert durch KP_0_Direction) ---
	if (RotFromView) {
		vec3 cam_pos_local = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
		vec3 look_dir = cam_pos_local - target_pos;
		vec4 q = gd(3);
		vec3 base_z = vec3(0.0, 0.0, 1.0);
		vec3 new_z = base_z + 2.0 * cross(q.xyz, cross(q.xyz, base_z) + q.w * base_z);
		vec3 base_y = vec3(0.0, 1.0, 0.0);
		vec3 new_y = base_y + 2.0 * cross(q.xyz, cross(q.xyz, base_y) + q.w * base_y);
		vec3 base_x = vec3(1.0, 0.0, 0.0);
		vec3 new_x = base_x + 2.0 * cross(q.xyz, cross(q.xyz, base_x) + q.w * base_x);
		vec3 target_y = look_dir - new_z * dot(look_dir, new_z);
		if (length(target_y) > 0.001) {
			target_y = normalize(target_y);
			vec3 target_x = normalize(cross(target_y, new_z));
			float px = dot(local_pos, new_x);
			float py = dot(local_pos, new_y);
			float pz = dot(local_pos, new_z);
			local_pos = -px * target_x + py * new_z + pz * target_y;
		}
	}
"""

# 101: Z-Billboard (RotFromView) oder immer zur Kamera
const BILLBOARD_NORMAL = """	// --- BILLBOARDING ---
	vec3 cam_pos_local = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
	if (RotFromView) {
		vec3 look_dir = cam_pos_local - target_pos;
		vec4 q = gd(3);
		vec3 base_z = vec3(0.0, 0.0, 1.0);
		vec3 new_z = base_z + 2.0 * cross(q.xyz, cross(q.xyz, base_z) + q.w * base_z);
		vec3 base_y = vec3(0.0, 1.0, 0.0);
		vec3 new_y = base_y + 2.0 * cross(q.xyz, cross(q.xyz, base_y) + q.w * base_y);
		vec3 base_x = vec3(1.0, 0.0, 0.0);
		vec3 new_x = base_x + 2.0 * cross(q.xyz, cross(q.xyz, base_x) + q.w * base_x);
		vec3 target_y = look_dir - new_z * dot(look_dir, new_z);
		if (length(target_y) > 0.001) {
			target_y = normalize(target_y);
			vec3 target_x = normalize(cross(target_y, new_z));
			float px = dot(local_pos, new_x);
			float py = dot(local_pos, new_y);
			float pz = dot(local_pos, new_z);
			local_pos = -px * target_x + py * new_z + pz * target_y;
		}
	} else if (!MatchSurface) { // MatchSurface: liegt auf dem Boden (A3DDecalEx::Update gilt für alle Decal-Arten)
		vec3 look_dir = cam_pos_local - (target_pos + ctrl_offset);
		if (length(look_dir) > 0.001) {
			look_dir = normalize(look_dir);
			vec3 b_up = vec3(0.0, 1.0, 0.0);
			if (abs(dot(look_dir, b_up)) > 0.999) b_up = vec3(1.0, 0.0, 0.0);
			vec3 b_right = normalize(cross(b_up, look_dir));
			b_up = normalize(cross(look_dir, b_right));
			local_pos = local_pos.x * b_right + local_pos.y * b_up + local_pos.z * look_dir;
		}
	}
"""


# Schweif: KeyPoint-Zustand einer Element-Zeit (get_curve_data des alten Texts, CtrlMethods als Schleife)
const TRAIL_CURVE = """void get_curve_data(float t_elem_local, out vec3 out_pos, out vec4 out_color, out vec2 out_scale, out mat3 out_rot) {
	out_rot = mat3(1.0);
	vec3 ctrl_offset = vec3(0.0);
	float ctrl_rot_z = 0.0;
	vec2 ctrl_scale_offset = vec2(0.0);
	bool apply_path_dir = false;
	vec3 path_align_forward = vec3(0.0, 0.0, 1.0);
	vec4 c_base_color = gd(2);
	vec4 h0 = gd(0);
	vec4 h1 = gd(1);
	for (int ci = 0; ci < int(h0.x); ci++) {
		int cb = int(h1.x) + ci * %N%;
		vec4 c0 = gd(cb);
		int type = int(c0.x);
		if (type == 0) continue;
		vec4 c1 = gd(cb + 1);
		vec4 A = gd(cb + 2);
		vec4 B = gd(cb + 3);
		float kp_time = max(0.0, t_elem_local - c0.w);
		float start = c0.y;
		float end = c0.z;
		float t_run = max(0.0, kp_time - start);
		float duration = 0.0;
		if (end != -1.0) {
			duration = max(0.0001, end - start);
			t_run = min(t_run, duration);
		} else if (c1.x != -1.0) {
			duration = max(0.0001, c1.x - start);
			t_run = min(t_run, duration);
		}
		float vel = c1.y;
		float acc = c1.z;
		if (type == 100) {
			vec3 dir = length(A.xyz) > 0.0001 ? normalize(A.xyz) : vec3(0.0);
			float dist = (vel * t_run) + (0.5 * acc * t_run * t_run);
			if (B.x < 0.5) ctrl_offset += dir * dist;
		} else if (type == 101) {
			ctrl_rot_z += (vel * t_run) + (0.5 * acc * t_run * t_run);
		} else if (type == 104) {
			vec3 diff = gd(4).xyz - A.xyz;
			vec3 dir = length(diff) > 0.0001 ? normalize(diff) : vec3(0.0);
			float dist = (vel * t_run) + (0.5 * acc * t_run * t_run);
			if (B.x < 0.5) ctrl_offset += dir * dist;
		} else if (type == 105) {
			c_base_color += vec4(A.r, A.g, A.a, A.b) * t_run;
			c_base_color.rgb = max(c_base_color.rgb, vec3(0.0));
			c_base_color.a = clamp(c_base_color.a, 0.0, 1.0);
		} else if (type == 106) {
			float ds = clamp(A.x * t_run, A.y - 1.0, A.z - 1.0);
			ctrl_scale_offset.x += ds;
			ctrl_scale_offset.y += ds;
		} else if (type == 107) {
			float n = fbm1D(t_run * max(0.001, B.y), int(B.w), B.z);
			float flicker = max(0.0, 1.0 + (n - 0.5) * (B.x * 0.001) * 2.0);
			c_base_color = A * vec4(vec3(flicker), flicker);
		} else if (type == 108) {
			// nur zwei Stufen (wie der alte Text des Schweifs)
			int count = int(B.y);
			float t_ms = t_run * 1000.0;
			float cur_time = 0.0;
			vec4 c_out = gd(cb + 4);
			if (count >= 1) { float ts = max(0.0001, A.x); if (t_ms <= cur_time + ts) c_out = mix(gd(cb + 4), gd(cb + 5), (t_ms - cur_time) / ts); cur_time += ts; }
			if (count >= 2 && t_ms > cur_time - 0.0001) { float ts = max(0.0001, A.y); if (t_ms <= cur_time + ts) c_out = mix(gd(cb + 5), gd(cb + 6), (t_ms - cur_time) / ts); cur_time += ts; }
			c_base_color = c_out;
		} else if (type == 109) {
			float n = fbm1D((t_run * 1000.0) / max(0.001, B.y), int(B.w), B.z);
			float ds = n * B.x;
			ctrl_scale_offset.x += ds;
			ctrl_scale_offset.y += ds;
		} else if (type == 110) {
			int count = int(B.y);
			if (count > 1) {
				int po = int(B.x);
				float progress = duration > 0.001 ? clamp(t_run / duration, 0.0, 1.0) : 0.0;
				float f_idx = progress * float(count - 1);
				int i0 = int(floor(f_idx));
				int i1 = min(i0 + 1, count - 1);
				vec3 p0 = gd(po + i0).xyz;
				vec3 p1 = gd(po + i1).xyz;
				ctrl_offset += mix(p0, p1, fract(f_idx));
				if (B.z > 0.5) {
					vec3 p_dir = p1 - p0;
					if (length(p_dir) > 0.001) { apply_path_dir = true; path_align_forward = normalize(p_dir); }
				}
			}
		} else if (type == 111) {
			// nur eine Stufe (wie der alte Text des Schweifs)
			int count = int(B.y);
			float t_ms = t_run * 1000.0;
			float cur_time = 0.0;
			float s_out = gd(cb + 4).x;
			if (count >= 1) { float ts = max(0.0001, A.x); if (t_ms <= cur_time + ts) s_out = mix(gd(cb + 4).x, gd(cb + 5).x, (t_ms - cur_time) / ts); cur_time += ts; }
			float ds = s_out - 1.0;
			ctrl_scale_offset.x += ds;
			ctrl_scale_offset.y += ds;
		}
	}
	vec3 target_pos = gd(4).xyz;
	// Lineare Bewegung VOR der Orbit-Rotation (verhindert Ellipsen)
	target_pos += ctrl_offset;
	for (int oi = 0; oi < int(h0.y); oi++) {
		int cb = int(h1.y) + oi * %N%;
		vec4 c0 = gd(cb);
		vec4 c1 = gd(cb + 1);
		float kp_time = max(0.0, t_elem_local - c0.w);
		float start = c0.y;
		float end = c0.z;
		float t_run = max(0.0, kp_time - start);
		if (end != -1.0) t_run = min(t_run, max(0.0, end - start));
		else if (c1.x != -1.0) t_run = min(t_run, max(0.0, c1.x - start));
		float angle = (c1.y * t_run) + (0.5 * c1.z * t_run * t_run);
		vec3 pivot = gd(cb + 2).xyz;
		vec3 axis = gd(cb + 3).xyz;
		if (length(axis) > 0.0001 && abs(angle) > 0.0001) {
			vec3 k = normalize(axis);
			float c = cos(angle);
			float s = sin(angle);
			mat3 rot_m = mat3(
				vec3(c + k.x*k.x*(1.0-c), k.y*k.x*(1.0-c) + k.z*s, k.z*k.x*(1.0-c) - k.y*s),
				vec3(k.x*k.y*(1.0-c) - k.z*s, c + k.y*k.y*(1.0-c), k.z*k.y*(1.0-c) + k.x*s),
				vec3(k.x*k.z*(1.0-c) + k.y*s, k.y*k.z*(1.0-c) - k.x*s, c + k.z*k.z*(1.0-c))
			);
			out_rot = rot_m * out_rot;
			vec3 v_center = target_pos - pivot;
			target_pos = rot_m * v_center + pivot;
		}
	}
	out_pos = target_pos;
	out_color = c_base_color;
	out_scale = ctrl_scale_offset;
	float cz = cos(ctrl_rot_z);
	float sz = sin(ctrl_rot_z);
	out_rot = out_rot * mat3(vec3(cz, sz, 0.0), vec3(-sz, cz, 0.0), vec3(0.0, 0.0, 1.0));
}

"""

const TRAIL_VERTEX = """void vertex() {
	// --- ZEIT BERECHNUNG ---
	float active_time = Time_Manual ? Time : (TIME * 1000.0 * Time_Rate);
	v_current_time = 0.0;
	float f_repeat = float(RepeatCount);
	float f_delay = float(RepeatDelay);
	float loop_active_duration = max(0.001, LocalTotalTime - StartTime);
	float loop_full_duration = loop_active_duration + max(0.0, f_delay);
	if (LocalTotalTime <= 0.0) {
		v_current_time = active_time;
	} else {
		float t_global = active_time;
		if (f_repeat >= 0.0) {
			t_global = mod(active_time, max(0.001, GlobalLoopTime));
		}
		float t_since_start = t_global - StartTime;
		if (t_since_start < 0.0) {
			v_current_time = t_global;
		} else {
			float current_loop = floor(t_since_start / loop_full_duration);
			if (f_repeat >= 0.0 && current_loop >= f_repeat) {
				v_current_time = t_global;
			} else {
				float t_in_loop = mod(t_since_start, loop_full_duration);
				v_current_time = StartTime + t_in_loop;
			}
		}
	}
	// --- FAKE TRAIL AUSWERTUNG ---
	float active_dur_sec = max(0.001, (LocalTotalTime - LocalStartTime) * 0.001);
	float eval_t_local = UV.x * active_dur_sec;
	vec3 curve_pos; vec4 c_col; vec2 c_scale; mat3 c_rot;
	get_curve_data(eval_t_local, curve_pos, c_col, c_scale, c_rot);
	// --- TANGENTE BERECHNEN ---
	float dt = 0.01 * active_dur_sec;
	vec3 pos_next; vec4 dummy_col1; vec2 dummy_s1; mat3 dummy_rot1;
	get_curve_data(clamp(eval_t_local + dt, 0.0, active_dur_sec), pos_next, dummy_col1, dummy_s1, dummy_rot1);
	vec3 pos_prev; vec4 dummy_col2; vec2 dummy_s2; mat3 dummy_rot2;
	get_curve_data(clamp(eval_t_local - dt, 0.0, active_dur_sec), pos_prev, dummy_col2, dummy_s2, dummy_rot2);
	vec3 tangent = normalize(pos_next - pos_prev);
	if (length(pos_next - pos_prev) < 0.0001) tangent = vec3(0.0, 0.0, 1.0);
	// --- BASIS LOKALE FORM (OrgPos1 & OrgPos2) ---
	float dynamic_width = 1.0 + c_scale.x;
	vec3 local_pos;
	if (length(OrgPos1) > 0.001 || length(OrgPos2) > 0.001) {
		vec3 p1 = OrgPos2.zyx;
		vec3 p2 = OrgPos1.zyx;
		local_pos = mix(p1, p2, UV.y) * dynamic_width;
	} else {
		local_pos = vec3(0.0, (0.5 - UV.y) * dynamic_width, (UV.x - 0.5) * dynamic_width);
	}
	// --- BASE ROTATION FIX FÜR ID 110 (Angelica-Achsen) ---
	vec4 q_base = vec4(0.5, 0.5, 0.5, 0.5);
	local_pos = local_pos + 2.0 * cross(q_base.xyz, cross(q_base.xyz, local_pos) + q_base.w * local_pos);
	// --- KEYPOINT 0 DIRECTION (ohne bzw. bei (0, 0, 0, 1): X = 0,7 / W = 0,7) ---
	vec4 q = gd(3);
	if (length(q.xyz) < 0.001) {
		q = vec4(0.707106, 0.0, 0.0, 0.707106);
	}
	local_pos = local_pos + 2.0 * cross(q.xyz, cross(q.xyz, local_pos) + q.w * local_pos);
	// --- ORBIT ROTATION AUF DAS GEWEBE ANWENDEN (Tornado-Fix) ---
	local_pos = c_rot * local_pos;
	VERTEX = curve_pos + local_pos;
	VERTEX *= gd(4).w;
%WORLD%	v_base_color = c_col;
}

"""

const TRAIL_WORLD = """	// Bind 0: jeder Querschnitt dort, wo das Element zu seiner Geburtszeit war (Bogen hinter der Klinge, B10)
	float trail_age = max(0.0, (v_current_time - LocalStartTime) * 0.001 - eval_t_local);
	vec3 tr_off; vec4 tr_rot = trail_at(trail_age, tr_off);
	VERTEX = trail_qrot(tr_rot, VERTEX) + tr_off;
"""

const TRAIL_FRAGMENT = """void fragment() {
	if (!Is_Endless && (v_current_time < LocalStartTime || v_current_time > LocalTotalTime)) {
		discard;
	}
	// --- PHYSIKALISCHES TRAIL TIMING (Angelica Engine) ---
	float seg_life_sec = max(0.001, float(SegLife) / 1000.0);
	float active_dur_sec = max(0.001, (LocalTotalTime - LocalStartTime) * 0.001);
	float current_t_sec = max(0.0, (v_current_time - LocalStartTime) * 0.001);
	float birth_t_sec = UV.x * active_dur_sec;
	float head_t = current_t_sec;
	float tail_t = current_t_sec - seg_life_sec;
	float fade_sec = max(0.001, FadeLength * seg_life_sec);
	float mask = smoothstep(tail_t, tail_t + fade_sec, birth_t_sec) * smoothstep(head_t, head_t - fade_sec, birth_t_sec);
	float mapped_u = (birth_t_sec - tail_t) / seg_life_sec;
	mapped_u = clamp(mapped_u, 0.0, 1.0);
	vec2 final_uv = vec2(UV.y, mapped_u);
	if (UReverse) final_uv.x = 1.0 - final_uv.x;
	if (VReverse) final_uv.y = 1.0 - final_uv.y;
	float f_cols = max(1.0, float(TexCol));
	float f_rows = max(1.0, float(TexRow));
	float f_interval = max(1.0, float(TexInterval));
	if (TileMode) {
		final_uv.x *= f_cols; final_uv.y *= f_rows;
		final_uv.x += (max(0.0, v_current_time - LocalStartTime) / 1000.0) * float(TexSpeed_1);
		final_uv.y += (max(0.0, v_current_time - LocalStartTime) / 1000.0) * float(TexSpeed_2);
	} else {
		if (f_cols > 1.0 || f_rows > 1.0) {
			float total_frames = f_cols * f_rows;
			float current_frame = mod(floor(max(0.0, v_current_time - LocalStartTime) / f_interval), total_frames);
			float frame_x = mod(current_frame, f_cols);
			float frame_y = floor(current_frame / f_cols);
			final_uv.x = (final_uv.x / f_cols) + (frame_x / f_cols);
			final_uv.y = (final_uv.y / f_rows) + (frame_y / f_rows);
		}
	}
	if (UVExchg) final_uv = final_uv.yx;
	vec4 tex_color = texture(TexFile, final_uv);
"""
