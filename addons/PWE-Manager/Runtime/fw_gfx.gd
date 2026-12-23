@tool
extends RefCounted

# ====================================================
# Anbindung der nativen GFX-Laufzeit (Performance-Fahrplan 3, N2 Durchstich; rust/src, Klassen FwGfxRuntime / FwGfxPlayer)
# ====================================================
#   available()                 Erweiterung geladen?
#   compile_text(Text)          .gfx-Text -> {ok, data (Kompilat), problems, notes, elements}
#   compile_path(GfxPath)       dasselbe für eine GFX der Spieldaten (Pfad relativ zu gfx\, gfx_sources.gd), dazu "path"
#   spawn(Kompilat[, Texturen]) -> FwGfxPlayer (MeshInstance3D) mit Materialien und Scale = DedaultScale; null wenn die
#                               Erweiterung fehlt oder das Kompilat nicht lesbar ist. GFX-Alpha: player.alpha (mal
#                               DefaultAlpha, rechnet der Player in die Vertex-Farbe)
#   open_pack(Bytes)            Paket übersetzter GFX (X1, Format in rust/src/pack.rs) -> FwGfxPack (count, has, paths,
#                               textures, error); null wenn die Erweiterung fehlt
#   spawn_from_pack(Paket, GfxPath[, Texturen])  wie spawn für eine GFX aus dem Paket (Pfad wie unter gfx\, Groß / klein
#                               und \ / egal); null wenn sie nicht im Paket ist
#   open_group(Gruppe)          Paket einer Gruppe aus der Leiste EXPORT (X2: PACK_DIR/<Gruppe>.fwgx, GROUPS) -> FwGfxPack,
#                               einmal geöffnet und behalten; null wenn es fehlt, unlesbar ist oder die Erweiterung fehlt
#                               (Grund: group_error(Gruppe)). close_groups() vergisst sie (neuer Export im Editor).
#   new_manager()               Effekt-Manager einer Welt (C1, FwGfxManager in rust/src/manager.rs) mit den Paketen aus
#                               open_group; null ohne Erweiterung. Abspielen über Griffnummern (play / play_on_node /
#                               play_on_bone, set_once, set_life, fade_out, stop, alive ...), siehe manager.rs
#   prepare(Manager, GfxPath[, Vorrat, Texturen, Klänge])  Vorlage vorbereiten: Materialien wie bei spawn, Vorrat an Netzen
#                               -> false, wenn sie sich nicht spielen lässt (GFX fehlt oder ist nicht übersetzbar, eine
#                               Textur ist nicht umgewandelt). Steht sie in keinem Paket, übersetzt provide() sie aus den
#                               Spieldaten (nicht im exportierten Spiel). Lichter (130, G8a) legt der Manager selbst an.
#                               Container (200): die Unter-GFX werden mit vorbereitet (Kind-Instanzen im Manager).
#                               Klänge (170, Performance-Fahrplan 4 S3a): Callable(Pfad relativ zu sfx\) -> AudioStream,
#                               Standard gfx_sources.gd; fehlende Dateien spielen nicht (wie bei den Knoten), die GFX bleibt nativ.
#   release()                   Shader und Materialien freigeben (Weltwechsel, Ende)
#   provide(Manager, GfxPath[, Importer])  GFX, die in keinem Paket steht (kein EXPORT, neue GFX), samt Unter-GFX übersetzen
#                               und als kleines Paket dazugeben -> steht sie jetzt drin?
#   gfx_paths_of(Szene)         GfxPath aller GFX einer Szene (Platzhalter fw_gfx_slot.gd; alte Importe: Knoten-GFX)
#   world_manager(Knoten, Importer)  Effekt-Manager einer eigenen 3D-Welt (Figurenvorschau, Kopfbild) samt ihren Platzhaltern
#   nativize_tree(Wurzel, native)  alte Importe (vor K1): Knoten-GFX eines Baums gegen Platzhalter tauschen (C1d): jede GFX-
#                               Wurzel mit Pfad (gfx_path_of), für die native.call(Pfad) true sagt -> Anzahl getauschter
#   late_scene(Szene, native)   Modell-Szene eines ECModels in einer GFX (S3k): ihre Platzhalter startet der Halter (late)
# Materialien: ein fester Shader je Mischmodus (additiv / Alpha / Warp) und Tiefentest, durch dieselben Nachbearbeitungen wie die
# Knoten-GFX (gfx_parser.gd add_gfx_alpha: GFX_Alpha, SrcBlend ONE, Pixel-Shader-Platz, sRGB-Mischen unter Vulkan, Nebel
# nach Schwarz) - so zeigen Knoten und native Laufzeit dieselben Farben. Je Element ein ShaderMaterial (Textur, Src_One,
# Zeichenrang wie gfx_parser.gd element_priority), geteilt von allen Kopien derselben GFX (GFX_Alpha bleibt 1). Die Farbe
# kommt als Vertex-Farbe (RGBA8) mal UV2.x (Helligkeit über 1).
# Texturen: Callable(TexFile) -> Texture2D; Standard gfx_sources.gd (Spieldaten, wie die Knoten-GFX).
# ====================================================

const RUNTIME = "FwGfxRuntime"
const PLAYER = "FwGfxPlayer"
const MISSING = "Native GFX-Laufzeit fehlt (addons/PWE-Manager/Runtime/bin, für dieses System nicht gebaut oder nicht geladen): keine Effekte"
const PACKER = "res://addons/PWE-Manager/Export/client_gfx.gd" # übersetzt GFX aus den Spieldaten (provide)
const PACK = "FwGfxPack"
const MANAGER = "FwGfxManager"
const PACK_DIR = "res://ECM_Import/GFX_Pakete" # schreibt Export/client_gfx.gd, kommt ins Daten-Paket
const PACK_EXT = "fwgx"
const GROUPS = ["fertigkeiten", "uebrige"]
const Parser = preload("../GFX/gfx_parser.gd")
const Sources = preload("../GFX/gfx_sources.gd")
const Slot = preload("fw_gfx_slot.gd")
const GfxFiles = preload("fw_gfx_files.gd")
const ModelHolder = preload("fw_gfx_model.gd")
const EcmHolder = preload("fw_gfx_ecm.gd")
const ModelMesh = preload("fw_gfx_mesh.gd")
const IMPORT_GFX_DIR = "res://ECM_Import/gfx/" # importierte GFX-Szenen (Karten-Effekte alter Importe)
const GFX_PATH_META = &"gfx_path" # CoGfx alter Importe (vor K1): GfxPath der GFX
const PARAM_NODE = "CoGfx_Param" # dort die Blitz-Endpunkte an Haken (ecm_cogfx_param.gd): setzt danach der Platzhalter (links)
const LTN_WHICH = {"StartPos": 0, "EndPos": 1} # Uniform des Knoten-Blitzes -> which von set_lightning_end

static var _shaders = {} # "add|z" -> Shader
static var _materials = {} # Hash des Kompilats -> [ShaderMaterial je Element]
static var _mat_cache = {} # "add|z|one|Rang|Textur" -> ShaderMaterial: gleiche Materialien über alle GFX (C3: ein Bündel je Material)
static var _warm = [] # je Shader-Variante ein Material mit weißer Textur (warm_materials)
static var _pwarm = [] # dasselbe für den GPU-Partikel-Shader (warm_particle_materials)
static var _groups = {} # Gruppe -> FwGfxPack oder Text (warum nicht)
static var _own_packs = {} # GfxPath (klein, mit /) -> FwGfxPack aus provide(), null = geht nicht
static var _loop_streams = {} # "<Instanz-ID>|loop" -> AudioStream mit dem Loop-Schalter eines Klang-Elements (S3a)

const SHADER = """shader_type spatial;
render_mode %s, depth_draw_opaque, cull_disabled, unshaded%s;

// Native Decals (addons/PWE-Manager/Runtime/fw_gfx.gd): Ecken, Bildkoordinaten und Farbe rechnet FwGfxPlayer
uniform sampler2D TexFile;
%s
void fragment() {
	vec4 tex_color = texture(TexFile, UV);
%s}
"""
const COLOR_OUT = "\ttex_color *= vec4(COLOR.rgb * UV2.x, COLOR.a);\n\tALBEDO = tex_color.rgb;\n\tALPHA = tex_color.a;\n"

# GPU-Partikel, -Gitter, -Bänder und Kopien an Partikeln des Effekt-Managers (Performance-Fahrplan 4, G3 / G5): Marken {BLEND} {ZOFF}
# {WARP} {OUT} (GLSL nutzt selbst %); {TL0} - {TL4}: Stärke des Warps (2D-Partikel auf dem Bildschirm, sonst Alpha), ohne Warp leer
const PARTICLE_SHADER = """shader_type spatial;
render_mode {BLEND}, depth_draw_opaque, cull_disabled, unshaded, skip_vertex_transform{ZOFF};

// GPU-Partikel des Effekt-Managers (Performance-Fahrplan 4, G3; Runtime/rust/src/gpu.rs): ein MultiMesh je Material, je
// Instanz ein Platz eines Emitters. Dieselbe Rechnung wie peval.rs (CPU, Vergleich / Abspieler) und der Universal-Shader
// der Knoten-Partikel (create_id_120.gd). Daten: fw_prog (G1, Programme), fw_emit (G2, Emitter dieses Bilds).
uniform sampler2D TexFile;
uniform sampler2D fw_prog : filter_nearest;
uniform sampler2D fw_emit : filter_nearest;
uniform int fw_first = 0;
uniform int fw_rows = 0;
{WARP}
varying vec2 v_uv;
varying vec4 v_color;
varying float v_alive;
varying float v_dis_t; // S3f: Elementzeit des Emitters in ms (Pixel-Shader der .sdr) wie v_current_time - LocalStartTime

const int PW = 256;
const int EW = 256;
const int EROW = 8;
const int PHEAD = 19;
const int PCTRL = 10;
const int PORBIT = 4;
const float TAU_ = 6.28318530718;
const float PI_ = 3.14159265359;

vec4 pg(int i) { return texelFetch(fw_prog, ivec2(i % PW, i / PW), 0); }
vec4 em(int i) { return texelFetch(fw_emit, ivec2(i % EW, i / EW), 0); }
bool bit(float flags, int b) { return (int(flags) & b) != 0; }

vec4 qmul(vec4 a, vec4 b) {
	return vec4(b.xyz * a.w + a.xyz * b.w + cross(a.xyz, b.xyz), a.w * b.w - dot(a.xyz, b.xyz));
}
vec4 qaxis(vec3 axis, float angle) {
	float l = length(axis);
	if (l < 0.000001) return vec4(0.0, 0.0, 0.0, 1.0);
	return vec4(axis * (sin(angle * 0.5) / l), cos(angle * 0.5));
}
vec3 qrot(vec4 q, vec3 v) {
	return v + cross(q.xyz, cross(q.xyz, v) + v * q.w) * 2.0;
}
vec3 nrm(vec3 a) {
	float l = length(a);
	return l > 0.0 ? a / l : a;
}

float rnd(uint seed, float idx, float k) {
	uint h = uint(idx) * 747796405u + uint(k) * 2891336453u + seed * 277803737u;
	h ^= h >> 16u;
	h *= 2246822519u;
	h ^= h >> 13u;
	h *= 3266489917u;
	h ^= h >> 16u;
	return float(h) / 4294967295.0;
}
float srnd(uint seed, float idx, float k) { return rnd(seed, idx, k) * 2.0 - 1.0; }
// Quotient und Rest ganzer Zahlen: die Grafikkarte teilt Kommazahlen nicht genau (floor(9.0 / 3.0) kann 2 sein)
float i_div(float a, float b) { return float(int(a + 0.5) / max(int(b + 0.5), 1)); }
float i_mod(float a, float b) { return float(int(a + 0.5) % max(int(b + 0.5), 1)); }

float hash12(float p) { return fract(sin(p * 12.9898) * 43758.5453); }
float noise1d(float p) {
	float i = floor(p);
	float f = fract(p);
	float s = f * f * (3.0 - 2.0 * f);
	return hash12(i) * (1.0 - s) + hash12(i + 1.0) * s;
}
float fbm1d(float x, int octaves, float persistence) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 8; i++) {
		if (i >= octaves) break;
		v += a * noise1d(x);
		x *= 2.0;
		a *= persistence;
	}
	return v;
}

vec3 rgb2hsv(vec3 c) {
	vec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
	vec4 p = mix(vec4(c.b, c.g, K.w, K.z), vec4(c.g, c.b, K.x, K.y), c.b <= c.g ? 1.0 : 0.0);
	vec4 q = mix(vec4(p.x, p.y, p.w, c.r), vec4(c.r, p.y, p.z, p.x), p.x <= c.r ? 1.0 : 0.0);
	float d = q.x - min(q.w, q.y);
	return vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1.0e-10)), d / (q.x + 1.0e-10), q.x);
}
vec3 hsv2rgb(vec3 c) {
	vec3 p = abs(fract(vec3(c.x + 1.0, c.x + 2.0 / 3.0, c.x + 1.0 / 3.0)) * 6.0 - 3.0);
	return c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);
}

// Laufzeit einer CtrlMethod in ihrem KeyPoint
float ctrl_run(vec4 c0, vec4 c1, float t) {
	float kp = max(t - c1.x, 0.0);
	float r = max(kp - c0.z, 0.0);
	if (c0.w >= 0.0) {
		r = min(r, max(c0.w - c0.z, 0.0));
	} else if (c1.y != -1.0) {
		r = min(r, max(c1.y - c0.z, 0.0));
	}
	return r;
}

// mehrstufiger Übergang (108 / 111); false = Count 0
bool stage_value(int cb, vec4 A, vec4 B, float t_ms, out vec4 v) {
	int stages = int(B.z);
	int cnt = int(B.y);
	v = pg(cb + 4);
	float st = 0.0;
	bool done = false;
	for (int s = 0; s < 5; s++) {
		if (s >= stages) break;
		if (!done && cnt >= s + 1) {
			float ts = max(s == 0 ? A.x : (s == 1 ? A.y : (s == 2 ? A.z : (s == 3 ? A.w : B.x))), 0.0001);
			if (t_ms <= st + ts) {
				v = mix(pg(cb + 4 + s), pg(cb + 5 + s), clamp((t_ms - st) / ts, 0.0, 1.0));
				done = true;
			}
			st += ts;
		}
	}
	if (!done && stages > 0) {
		if (cnt >= 1 && cnt <= stages) v = pg(cb + 4 + cnt);
		if (cnt > stages) v = pg(cb + 4 + stages);
	}
	return cnt > 0;
}

// Godot Quaternion.slerp (kpeval.rs slerp)
vec4 qslerp(vec4 a, vec4 b, float w) {
	float cosom = dot(a, b);
	vec4 to = b;
	if (cosom < 0.0) {
		cosom = -cosom;
		to = -b;
	}
	float s0 = 1.0 - w;
	float s1 = w;
	if (1.0 - cosom > 0.00001) {
		float omega = acos(min(cosom, 1.0));
		float sinom = sin(omega);
		s0 = sin((1.0 - w) * omega) / sinom;
		s1 = sin(w * omega) / sinom;
	}
	return s0 * a + s1 * to;
}

// A3DGFXCtrlCurveMove::GetInterpPoint (kpeval.rs curve_point): Abschnitt nach dem Anteil der Bogenlänge, Ort linear,
// Ausrichtung slerp, nach dem letzten Punkt dieser; Kurve ab cb je Punkt (Ort, Anteil), Ausrichtung
vec3 path_point(int cb, int n, float ratio, out vec4 q) {
	int cur = 0;
	for (int i = 0; i < n - 1; i++) {
		if (ratio <= pg(cb + (i + 1) * 2).w) break;
		cur = i + 1;
	}
	if (cur + 1 >= n) {
		q = pg(cb + (n - 1) * 2 + 1);
		return pg(cb + (n - 1) * 2).xyz;
	}
	vec4 a = pg(cb + cur * 2);
	vec4 b = pg(cb + cur * 2 + 2);
	float f = (ratio - a.w) / max(b.w - a.w, 0.000001);
	q = qslerp(pg(cb + cur * 2 + 1), pg(cb + cur * 2 + 3), f);
	return mix(a.xyz, b.xyz, f);
}

// S3g: Ort und Richtung des Emitters aus seinen Keypoints mit Pfad 110 wie das Original (kpeval.rs evaluate / process_ctrls,
// nur Ort und Richtung; Block gpu.rs path_block ab B, nk Keypoints), span_ms = Zeit seit StartTime
void path_pose(int B, int nk, float span_ms, out vec3 pos, out vec4 dir) {
	pos = pg(B + 1).xyz;
	dir = pg(B + 2);
	vec3 axis_off = vec3(0.0);
	float remaining = span_ms;
	int kb = B;
	for (int i = 0; i < nk; i++) {
		vec4 k0 = pg(kb);
		float ts = k0.x;
		bool infinite = ts < 0.0;
		bool last = i == nk - 1;
		bool inside = infinite || remaining < ts || last;
		float t_in = inside ? remaining : ts;
		int nc = int(k0.z);
		int next = kb + 3 + nc * 3;
		if (k0.y != 0.0) {
			// A3DGFXKeyPointSet::Interpolate (Richtung nur bei enumInterpAll = 1)
			if (last) {
				pos = pg(kb + 1).xyz;
				dir = pg(kb + 2);
			} else {
				float portion = infinite ? 0.0 : clamp(t_in / max(ts, 0.001), 0.0, 1.0);
				pos = mix(pg(kb + 1).xyz, pg(next + 1).xyz, portion);
				if (int(k0.y) == 1) dir = qslerp(pg(kb + 2), pg(next + 2), portion);
			}
		} else {
			float kp_span = infinite ? 4294967.295 : ts / 1000.0;
			float t = t_in / 1000.0;
			vec3 lin = vec3(0.0);
			vec3 jump = vec3(0.0);
			vec3 p_rel = pos;
			for (int c = 0; c < nc; c++) {
				int cb = kb + 3 + c * 3;
				vec4 c0 = pg(cb);
				vec4 A = pg(cb + 1);
				vec4 Bc = pg(cb + 2);
				float s = c0.y;
				float e = c0.z;
				if (t < s || (e >= 0.0 && s > e)) continue;
				float a1 = e < 0.0 ? t : min(t, e);
				float dist = c0.w * (a1 - s) + 0.5 * A.w * (a1 * a1 - s * s);
				int ty = int(c0.x);
				if (ty == 100) {
					lin += A.xyz * dist;
				} else if (ty == 102 || ty == 103) {
					if (length(Bc.xyz) > 0.000001 && dist != 0.0) {
						vec4 q = qaxis(Bc.xyz, dist);
						vec3 ctr = A.xyz + axis_off + jump;
						p_rel = qrot(q, p_rel - ctr) + ctr;
						if (ty == 102) dir = normalize(qmul(q, dir));
					}
				} else if (ty == 104) {
					if (c0.w != 0.0) {
						vec3 ctr = A.xyz + axis_off + jump;
						vec3 r = p_rel - ctr;
						float rl = length(r);
						if (rl > 0.000001) p_rel = ctr + r * (max(rl + dist, 0.0) / rl);
					}
				} else if (ty == 110) {
					// CurveMove: Ort absolut auf den Pfad (Anteil = Zeit / Keypoint-Dauer), CalcDir: Ausrichtung des Pfads
					int n = int(Bc.y);
					if (n > 0) {
						vec4 q;
						vec3 np = path_point(B + int(Bc.x), n, a1 / max(kp_span, 0.000001), q);
						jump += np - (p_rel + lin);
						p_rel = np - lin;
						if (Bc.z != 0.0) dir = q;
					}
				}
			}
			pos = p_rel + lin;
			axis_off += lin + jump;
		}
		if (inside) break;
		remaining -= ts;
		kb = next;
	}
}

// GetCurKeyPoint: KeyPoint 0 + CtrlMethods zur Element-Zeit t (s) (peval.rs emitter_state)
void emitter_state(int P, float t, out vec3 e_pos, out vec4 e_rot, out float e_scale, out float e_rad, out float e_alpha) {
	vec4 h0 = pg(P);
	vec4 kp = pg(P + 3);
	vec3 origin = bit(h0.z, 1024) ? kp.xyz : vec3(0.0);
	e_pos = origin;
	e_rot = pg(P + 4);
	e_scale = kp.w;
	vec4 h5 = pg(P + 5);
	e_rad = h5.x;
	e_alpha = h5.y;
	vec3 offset = vec3(0.0);
	vec4 h16 = pg(P + 16);
	int nc = int(h16.z);
	int no = int(h16.w);
	for (int i = 0; i < nc; i++) {
		int cb = P + PHEAD + i * PCTRL;
		vec4 c0 = pg(cb);
		vec4 c1 = pg(cb + 1);
		vec4 A = pg(cb + 2);
		vec4 B = pg(cb + 3);
		float tr = ctrl_run(c0, c1, t);
		float dist = c1.z * tr + 0.5 * c1.w * tr * tr;
		int ty = int(c0.x);
		if (ty == 100) {
			vec3 dir = length(A.xyz) > 0.0001 ? normalize(A.xyz) : vec3(0.0);
			if (c0.y < 0.5) offset += dir * dist;
		} else if (ty == 101) {
			e_rad += dist;
		} else if (ty == 104) {
			vec3 diff = origin - A.xyz;
			vec3 dir = length(diff) > 0.0001 ? normalize(diff) : vec3(0.0);
			if (c0.y < 0.5) offset += dir * dist;
		} else if (ty == 105) {
			e_alpha = clamp(e_alpha + A.w * tr, 0.0, 1.0);
		} else if (ty == 106) {
			e_scale = clamp(e_scale + A.x * tr, A.y, A.z);
		} else if (ty == 107) {
			float n = fbm1d(tr * max(B.y, 0.001), int(B.w), B.z);
			float flicker = max(1.0 + (n - 0.5) * B.x * 0.001 * 2.0, 0.0);
			e_alpha = clamp(A.w * flicker, 0.0, 1.0);
		} else if (ty == 108 || ty == 111) {
			vec4 v;
			if (stage_value(cb, A, B, tr * 1000.0, v)) {
				if (ty == 108) e_alpha = clamp(v.w, 0.0, 1.0);
				else e_scale = v.x;
			}
		} else if (ty == 109) {
			e_scale += fbm1d(tr * 1000.0 / max(B.y, 0.001), int(B.w), B.z) * B.x;
		}
	}
	for (int i = 0; i < no; i++) {
		int ob = P + PHEAD + nc * PCTRL + i * PORBIT;
		vec4 o0 = pg(ob);
		vec4 o1 = pg(ob + 1);
		vec3 opos = pg(ob + 2).xyz;
		vec3 oaxis = pg(ob + 3).xyz;
		float tr = ctrl_run(vec4(0.0, 0.0, o0.y, o0.z), vec4(o0.w, o1.x, 0.0, 0.0), t);
		float ang = o1.y * tr + 0.5 * o1.z * tr * tr;
		vec4 q = qaxis(oaxis, ang);
		e_pos = qrot(q, e_pos - opos) + opos;
		if (int(o0.x) == 102) e_rot = qmul(q, e_rot);
	}
	e_pos += offset;
	// Pfad 110 (S3g): Ort und Richtung aus den Keypoints (Block hinter der BindEle-Tabelle, Kopf-Texel 17.w Keypoints)
	vec4 h17 = pg(P + 17);
	int npk = int(h17.w);
	if (npk > 0) {
		int pb = P + PHEAD + (nc + int(h17.x)) * PCTRL + no * PORBIT + int(pg(P + 18).y) * 2 + int(h17.y) * 2;
		path_pose(pb, npk, t * 1000.0, e_pos, e_rot);
	}
}

// A3DParticleEmitter::GenDirection
vec3 gen_direction(int P, uint seed, float e_idx, bool is_bind, vec4 parent_rot) {
	vec3 d = vec3(0.0, 0.0, 1.0);
	float angle = pg(P + 7).w;
	if (angle != 0.0) {
		float az = rnd(seed, e_idx, 1.0) * TAU_;
		d = qrot(qaxis(vec3(cos(az), sin(az), 0.0), rnd(seed, e_idx, 2.0) * angle), d);
	}
	return is_bind ? d : qrot(parent_rot, d);
}

vec3 area_of(vec3 u, vec3 area, bool is_bind, vec4 ee_rot, float ee_scale) {
	vec3 local = u * area * 0.5;
	return is_bind ? local : qrot(ee_rot, local * ee_scale);
}

// CalcVertVec: beliebiger Vektor senkrecht zu d
vec3 calc_vert_vec(vec3 d) {
	vec3 v = abs(d.y) > 0.999 ? cross(d, vec3(1.0, 0.0, 0.0)) : cross(vec3(0.0, 1.0, 0.0), d);
	return length(v) > 0.000001 ? normalize(v) : vec3(1.0, 0.0, 0.0);
}

// A3DGFXCtrlCurveMove::GetInterpPoint (lineare Suche ab Punkt 0); Kurve ab cb: je Punkt (Ort, Anteil), (Richtung, 0)
vec3 curve_point(int cb, int n, float ratio, out int seg) {
	int last = n - 1;
	seg = 0;
	for (int i = 0; i < last; i++) {
		if (ratio <= pg(cb + (i + 1) * 2).w) break;
		seg = i + 1;
	}
	if (seg >= last) {
		seg = last;
		return pg(cb + last * 2).xyz;
	}
	vec4 p0 = pg(cb + seg * 2);
	vec4 p1 = pg(cb + seg * 2 + 2);
	float f = (ratio - p0.w) / max(0.000001, p1.w - p0.w);
	return mix(p0.xyz, p1.xyz, f);
}

// InitParticle der Emitter -> p_rel, move_dir, p_rot
void emitter_init(int P, int kind, float pf, uint seed, float e_idx, bool is_bind, vec4 ee_rot, float ee_scale, vec4 par_dir,
		out vec3 p_rel, out vec3 move_dir, out vec4 p_rot) {
	vec3 area = pg(P + 12).xyz;
	vec4 seg = pg(P + 13);
	vec4 rot0 = is_bind ? vec4(0.0, 0.0, 0.0, 1.0) : par_dir;
	p_rot = rot0;
	if (kind == 121) {
		vec3 u;
		if (bit(pf, 16)) {
			float s1 = area.x * area.y;
			float s2 = area.y * area.z;
			float s_sum = max(s1 + s2 + area.z * area.x, 0.000001);
			s1 /= s_sum;
			s2 /= s_sum;
			float side = rnd(seed, e_idx, 14.0) < 0.5 ? -1.0 : 1.0;
			float fr = rnd(seed, e_idx, 11.0);
			if (fr < s1) u = vec3(srnd(seed, e_idx, 12.0), srnd(seed, e_idx, 13.0), side);
			else if (fr < s2) u = vec3(side, srnd(seed, e_idx, 12.0), srnd(seed, e_idx, 13.0));
			else u = vec3(srnd(seed, e_idx, 12.0), side, srnd(seed, e_idx, 13.0));
		} else {
			u = vec3(srnd(seed, e_idx, 11.0), srnd(seed, e_idx, 12.0), srnd(seed, e_idx, 13.0));
		}
		p_rel = area_of(u, area, is_bind, ee_rot, ee_scale);
		move_dir = gen_direction(P, seed, e_idx, is_bind, ee_rot);
	} else if (kind == 123) {
		bool surface = bit(pf, 16);
		bool gen_dir = true;
		vec3 u;
		move_dir = vec3(0.0);
		if (bit(pf, 128)) {
			float a_delta = TAU_ / max(seg.x, 1.0);
			float b_delta = PI_ / max(seg.y, 1.0);
			float cycle = seg.w;
			float k = i_mod(e_idx, cycle);
			float alpha = 0.0;
			float beta = 0.0;
			if (k > cycle - 1.5) {
				beta = PI_;
			} else if (k > 0.5) {
				float m = k - 1.0;
				float n = seg.z;
				beta = (1.0 + i_div(m, n)) * b_delta;
				alpha = i_mod(m, n) * a_delta;
			}
			vec3 v = qrot(qaxis(vec3(0.0, 1.0, 0.0), alpha), qrot(qaxis(vec3(1.0, 0.0, 0.0), beta), vec3(0.0, 1.0, 0.0)));
			u = v * (surface ? 1.0 : rnd(seed, e_idx, 13.0));
		} else if (surface) {
			vec3 v = qrot(qaxis(vec3(0.0, 1.0, 0.0), rnd(seed, e_idx, 11.0) * TAU_), vec3(1.0, 0.0, 0.0));
			v = qrot(qaxis(v, rnd(seed, e_idx, 12.0) * TAU_), vec3(0.0, 1.0, 0.0));
			move_dir = -v;
			gen_dir = false;
			u = v;
		} else {
			float z = srnd(seed, e_idx, 11.0);
			float phi = rnd(seed, e_idx, 12.0) * TAU_;
			float rxy = sqrt(max(1.0 - z * z, 0.0));
			u = vec3(rxy * cos(phi), rxy * sin(phi), z) * pow(rnd(seed, e_idx, 13.0), 1.0 / 3.0);
		}
		if (gen_dir) move_dir = gen_direction(P, seed, e_idx, is_bind, ee_rot);
		p_rel = area_of(u, area, is_bind, ee_rot, ee_scale);
	} else if (kind == 124) {
		vec3 u;
		if (bit(pf, 128)) {
			float a_delta = TAU_ / max(seg.x, 1.0);
			float b_seg = max(seg.y, 1.0);
			float n = seg.z;
			float k = i_mod(e_idx, seg.w);
			float ring = i_div(k, n);
			vec3 v = qrot(qaxis(vec3(0.0, 0.0, 1.0), i_mod(k, n) * a_delta), vec3(0.0, 1.0, 1.0 - 2.0 * ring / b_seg));
			u = v * (bit(pf, 16) ? 1.0 : rnd(seed, e_idx, 13.0));
		} else if (bit(pf, 16)) {
			float phi = rnd(seed, e_idx, 11.0) * TAU_;
			u = vec3(cos(phi), sin(phi), srnd(seed, e_idx, 12.0));
		} else {
			float r = sqrt(rnd(seed, e_idx, 11.0));
			float phi = rnd(seed, e_idx, 12.0) * TAU_;
			u = vec3(r * cos(phi), r * sin(phi), srnd(seed, e_idx, 13.0));
		}
		p_rel = area_of(u, area, is_bind, ee_rot, ee_scale);
		move_dir = gen_direction(P, seed, e_idx, is_bind, ee_rot);
	} else if (kind == 122) {
		// A3DMultiPlaneEmitter::InitParticle: zufällige Stichprobe auf den Flächen des Referenzmodells
		int mn = int(pg(P + 18).y);
		vec4 m16 = pg(P + 16);
		int mb = P + PHEAD + (int(m16.z) + int(pg(P + 17).x)) * PCTRL + int(m16.w) * PORBIT;
		p_rel = mn > 0 ? pg(mb + min(int(rnd(seed, e_idx, 11.0) * float(mn)), mn - 1) * 2).xyz : vec3(0.0);
		p_rot = pg(P + 11);
		move_dir = gen_direction(P, seed, e_idx, is_bind, ee_rot);
	} else if (kind == 125) {
		// A3DCurveEmitter::InitParticle: auf der Kurve, im Schlauch mit Radius; ungebunden nur skaliert, nicht gedreht
		vec4 cv = pg(P + 18);
		int cn = int(cv.y);
		vec3 c_pos = vec3(0.0);
		if (cn >= 2) {
			float c_ratio = rnd(seed, e_idx, 11.0);
			if (bit(pf, 128)) {
				float seg_num = max(1.0, cv.z);
				if (bit(pf, 16384)) c_ratio = i_mod(e_idx, cv.w) / seg_num;
				else c_ratio = e_idx < 0.5 ? 0.0 : floor(rnd(seed, e_idx, 14.0) * seg_num) / seg_num;
			}
			vec4 h16 = pg(P + 16);
			int cb = P + PHEAD + (int(h16.z) + int(pg(P + 17).x)) * PCTRL + int(h16.w) * PORBIT;
			int c_seg;
			c_pos = curve_point(cb, cn, c_ratio, c_seg);
			if (cv.x > 0.001) {
				float c_r = bit(pf, 16) ? cv.x : cv.x * rnd(seed, e_idx, 12.0);
				vec3 c_d = pg(cb + c_seg * 2 + 1).xyz;
				c_pos += qrot(qaxis(c_d, rnd(seed, e_idx, 13.0) * TAU_), calc_vert_vec(c_d)) * c_r;
			}
		}
		p_rel = is_bind ? c_pos : c_pos * ee_scale;
		move_dir = gen_direction(P, seed, e_idx, is_bind, ee_rot);
	} else {
		// 120: A3DPointEmitter
		if (bit(pf, 16)) {
			float r_az = rnd(seed, e_idx, 1.0) * TAU_;
			vec3 up = vec3(cos(r_az), sin(r_az), 0.0);
			vec4 q = qmul(qaxis(up, PI_ * 0.5 - pg(P + 7).w), qaxis(vec3(0.0, 0.0, 1.0), r_az));
			p_rot = is_bind ? q : qmul(par_dir, q);
			move_dir = qrot(p_rot, vec3(0.0, 1.0, 0.0));
		} else {
			move_dir = gen_direction(P, seed, e_idx, is_bind, ee_rot);
		}
		p_rel = move_dir * 0.001;
	}
}

// Lage der GFX vor age s (Lage-Geschichte G7, wie peval.rs Trail::at) im Raum von jetzt
void trail_at(int tb, int tn, float age, out vec4 rot, out vec3 off) {
	rot = vec4(0.0, 0.0, 0.0, 1.0);
	off = vec3(0.0);
	if (tb < 0 || tn <= 1 || age <= 0.0) return;
	float a_prev = 0.0;
	vec3 o_prev = vec3(0.0);
	vec4 q_prev = vec4(0.0, 0.0, 0.0, 1.0);
	for (int k = 1; k < 64; k++) {
		if (k >= tn) break;
		vec4 s0 = em(tb + (k - 1) * 2);
		vec4 s1 = em(tb + (k - 1) * 2 + 1);
		if (age <= s0.w) {
			float f = (age - a_prev) / max(s0.w - a_prev, 0.0001);
			vec4 q1 = s1;
			if (dot(q_prev, q1) < 0.0) q1 = -q1;
			off = mix(o_prev, s0.xyz, f);
			rot = normalize(mix(q_prev, q1, f));
			return;
		}
		a_prev = s0.w;
		o_prev = s0.xyz;
		q_prev = s1;
	}
	off = o_prev;
	rot = q_prev;
}

// BindEle an ungebundenen Partikeln (IsBind 0): Lage des Ziels zur Emission t_emit (s) aus der Tabelle hinter der Kurve
// (bind.rs emit_table, Kopf-Texel 17: Proben, Abstand ms), dazwischen linear, danach die letzte Probe
void bind_emit(int P, float t_emit, inout vec3 pos, inout vec4 rot) {
	vec4 h16 = pg(P + 16);
	vec4 h17 = pg(P + 17);
	int n = int(h17.y);
	if (n < 2) return;
	int base = P + PHEAD + (int(h16.z) + int(h17.x)) * PCTRL + int(h16.w) * PORBIT + int(pg(P + 18).y) * 2;
	float f = clamp(t_emit * 1000.0 / max(h17.z, 0.001), 0.0, float(n - 1));
	int i = min(int(floor(f)), n - 2);
	float w = f - float(i);
	vec4 a0 = pg(base + i * 2);
	vec4 a1 = pg(base + i * 2 + 1);
	vec4 b0 = pg(base + i * 2 + 2);
	vec4 b1 = pg(base + i * 2 + 3);
	if (dot(a1, b1) < 0.0) b1 = -b1;
	pos = mix(a0.xyz, b0.xyz, w);
	rot = normalize(mix(a1, b1, w));
}

// Ein Partikel (peval.rs eval_particle): Lage im Raum der GFX, Flugrichtung, Achsen, Größe, Drehung, Farbe
void eval_particle(int P, float e_idx, float age, float t_emit, vec3 en_pos, vec4 en_rot, float en_scale, float en_rad,
		bool pos_only, int tb, int tn,
		out vec3 pos, out vec3 w_move, out vec3 ax_x, out vec3 ax_y, out float size, out float prad, out vec4 col) {
	vec4 h0 = pg(P);
	int kind = int(h0.x);
	float pf = h0.z;
	uint seed = uint(h0.w);
	bool is_bind = bit(pf, 1);
	bool sno = bit(pf, 2);
	vec3 ee_pos; vec4 ee_rot; float ee_scale; float ee_rad; float ee_alpha;
	emitter_state(P, t_emit, ee_pos, ee_rot, ee_scale, ee_rad, ee_alpha);
	if (!is_bind && bit(pf, 32768)) bind_emit(P, t_emit, ee_pos, ee_rot);
	vec3 ee_world = sno ? ee_pos : ee_pos * ee_scale;
	vec4 par_dir = qmul(ee_rot, pg(P + 11));
	vec3 p_rel; vec3 move_dir; vec4 p_rot;
	emitter_init(P, kind, pf, seed, e_idx, is_bind, ee_rot, ee_scale, par_dir, p_rel, move_dir, p_rot);
	vec4 sr = pg(P + 8);
	float p_size = mix(sr.x, sr.y, rnd(seed, e_idx, 3.0));
	float p_rad = mix(sr.z, sr.w, rnd(seed, e_idx, 4.0));
	vec4 cmin = pg(P + 9);
	vec4 cmax = pg(P + 10);
	vec4 p_col;
	if (bit(pf, 64)) {
		float f = rnd(seed, e_idx, 5.0);
		vec3 hmin = rgb2hsv(cmin.rgb);
		vec3 hmax = rgb2hsv(cmax.rgb);
		float hue;
		if (hmin.x > hmax.x) {
			float x = hmin.x * f + (1.0 + hmax.x) * (1.0 - f);
			hue = x - floor(x);
		} else {
			hue = hmin.x * f + hmax.x * (1.0 - f);
		}
		vec3 rgb = hsv2rgb(vec3(hue, hmin.y * f + hmax.y * (1.0 - f), hmin.z * f + hmax.z * (1.0 - f)));
		p_col = vec4(rgb, cmin.a * f + cmax.a * (1.0 - f));
	} else {
		p_col = vec4(mix(cmin.r, cmax.r, rnd(seed, e_idx, 5.0)), mix(cmin.g, cmax.g, rnd(seed, e_idx, 6.0)),
			mix(cmin.b, cmax.b, rnd(seed, e_idx, 7.0)), mix(cmin.a, cmax.a, rnd(seed, e_idx, 8.0)));
		p_col.a *= ee_alpha;
	}
	float p_noise = 0.0;
	vec4 h5 = pg(P + 5);
	vec4 h6 = pg(P + 6);
	vec3 lin = move_dir * (h5.z * age + 0.5 * h5.w * age * age);
	lin += h6.xyz * (0.5 * h6.w * age * age);
	vec3 axis_off = (bit(pf, 2048) && !is_bind) ? qrot(ee_rot, pg(P + 7).xyz) - pg(P + 7).xyz : vec3(0.0);
	vec4 h16 = pg(P + 16);
	int ab = P + PHEAD + int(h16.z) * PCTRL + int(h16.w) * PORBIT;
	int na = int(pg(P + 17).x);
	for (int i = 0; i < na; i++) {
		int cb = ab + i * PCTRL;
		vec4 c0 = pg(cb);
		if (!(age >= c0.z && (c0.w < 0.0 || c0.z <= c0.w))) continue;
		int ty = int(c0.x);
		if (pos_only && !(ty == 100 || ty == 102 || ty == 103 || ty == 104 || ty == 110)) continue;
		vec4 c1 = pg(cb + 1);
		vec4 A = pg(cb + 2);
		vec4 B = pg(cb + 3);
		float a0 = c0.z;
		float a1 = c0.w < 0.0 ? age : min(age, c0.w);
		float dist = c1.z * (a1 - a0) + 0.5 * c1.w * (a1 * a1 - a0 * a0);
		if (ty == 100) {
			lin += A.xyz * dist;
		} else if (ty == 101) {
			p_rad += dist;
		} else if (ty == 102 || ty == 103) {
			vec3 ctr = A.xyz + axis_off;
			vec4 q = qaxis(B.xyz, dist);
			p_rel = qrot(q, p_rel - ctr) + ctr;
			if (ty == 102) p_rot = qmul(q, p_rot);
		} else if (ty == 104) {
			if (c1.z != 0.0) {
				vec3 ctr = A.xyz + axis_off;
				vec3 r = p_rel - ctr;
				float rl = length(r);
				if (rl > 0.000001) p_rel = ctr + r * (max(rl + dist, 0.0) / rl);
			}
		} else if (ty == 105) {
			p_col = clamp(p_col + A * (a1 - a0), 0.0, 1.0);
		} else if (ty == 106) {
			p_size = clamp(p_size + A.x * (a1 - a0), A.y, A.z);
		} else if (ty == 107) {
			float n = fbm1d(a1 * 1000.0 / max(B.y, 1.0), int(B.w), B.z);
			p_col = vec4(A.rgb, clamp(A.a + (n * 2.0 - 1.0) * B.x / 255.0, 0.0, 1.0));
		} else if (ty == 108 || ty == 111) {
			vec4 v;
			if (stage_value(cb, A, B, a1 * 1000.0, v)) {
				if (ty == 111) p_size = v.x;
				else if (B.w > 0.5) p_col.a = v.a;
				else p_col = v;
			}
		} else if (ty == 109) {
			p_noise = fbm1d(a1 * 1000.0 / max(B.y, 0.001), int(B.w), B.z) * B.x;
		}
	}
	vec3 p_local = p_rel + lin;
	vec4 q3 = qmul(p_rot, qaxis(vec3(0.0, 0.0, 1.0), p_rad));
	ax_x = qrot(q3, vec3(1.0, 0.0, 0.0));
	ax_y = qrot(q3, vec3(0.0, 1.0, 0.0));
	if (is_bind) {
		vec4 bind_rot = qmul(en_rot, qaxis(vec3(0.0, 0.0, 1.0), en_rad));
		pos = sno ? qrot(bind_rot, p_local * en_scale) + en_pos : (qrot(bind_rot, p_local) + en_pos) * en_scale;
		ax_x = qrot(bind_rot, ax_x) * en_scale;
		ax_y = qrot(bind_rot, ax_y) * en_scale;
		w_move = qrot(bind_rot, move_dir);
	} else {
		vec4 t_rot; vec3 t_off;
		trail_at(tb, tn, age, t_rot, t_off);
		vec3 emit_now = qrot(t_rot, ee_world) + t_off;
		pos = qrot(t_rot, ee_world + p_local) + t_off;
		if (bit(pf, 32)) {
			vec3 en_world = sno ? en_pos : en_pos * en_scale;
			float portion = pow(max(clamp(age / max(pg(P + 2).z, 0.0001), 0.0, 1.0), 0.00001), pg(P + 12).w);
			pos += (en_world - emit_now) * (1.0 - portion);
		}
		ax_x = qrot(t_rot, ax_x);
		ax_y = qrot(t_rot, ax_y);
		w_move = qrot(t_rot, move_dir);
	}
	size = p_size + p_noise;
	prad = p_rad;
	col = p_col;
}

vec3 xfp(vec4 r0, vec4 r1, vec4 r2, vec3 p) {
	return vec3(dot(r0.xyz, p) + r0.w, dot(r1.xyz, p) + r1.w, dot(r2.xyz, p) + r2.w);
}
vec3 xfd(vec4 r0, vec4 r1, vec4 r2, vec3 d) {
	return vec3(dot(r0.xyz, d), dot(r1.xyz, d), dot(r2.xyz, d));
}

// Gitter 210 / 211 (G5, gpu.rs grid_block / grid_row; Vergleichsrechnung grid.rs grid_quads): Ecke des Felds slot
vec3 grid_vertex(int R, int P, int slot, vec2 corner, out vec4 color, out vec2 uv) {
	vec4 h = pg(P);
	vec4 r1 = em(R + 1);
	vec4 uvm = em(R + 6);
	int w = int(h.x);
	// Ecken wie grid_quads b, d, c, a (UV 0,0 - 1,0 - 1,1 - 0,1)
	int col = slot % (w - 1) + int(1.5 - corner.y);
	int row = slot / (w - 1) + int(corner.x + 0.5);
	int i = row * w + col;
	int A = P + 1 + (int(r1.y) + i) * 2;
	vec3 p = pg(A).xyz;
	vec4 c = pg(A + 1);
	float t = em(R + 7).x;
	if (bit(h.z, 4) && t > 0.0) {
		int B = P + 1 + (int(r1.z) + i) * 2;
		p = mix(p, pg(B).xyz, t);
		c = floor(mix(c, pg(B + 1), t) + 0.0001);
	}
	color = floor(c * em(R + 5) / 256.0) / 255.0;
	color.a *= r1.w * (bit(h.z, 2) ? 0.5 : 1.0);
	uv = vec2(float(col) / float(w - 1), float(row) / (h.y - 1.0)) * uvm.xz + uvm.yw;
	if (bit(h.z, 1)) uv = uv.yx;
	return xfp(em(R + 2), em(R + 3), em(R + 4), p);
}

// Band 110 (G5, gpu.rs ribbon_block / ribbon_row; Vergleichsrechnung ribbon.rs ribbon_quads): Ecke des Vierecks slot
vec3 ribbon_vertex(int R, int P, int slot, vec2 corner, out vec4 color, out vec2 uv) {
	vec4 h = pg(P); // Abstand der Tabelle, Abstände, SegLife, UVExchg
	vec4 h1 = pg(P + 1); // Dauer der Tabelle, davon wiederholt, Texel je Stück
	vec4 r1 = em(R + 1);
	vec4 win = em(R + 5); // Anfang, Kopf, Schwanz, Abstand der Teilungen
	vec4 uvm = em(R + 6);
	vec4 e7 = em(R + 7);
	int stride = int(h1.z);
	int n = slot + int(corner.y + 0.5);
	float side = 1.0 - corner.x; // 0 OrgPos1, 1 OrgPos2
	float s = n == 0 ? win.x : (n > int(e7.y) ? win.y : (e7.x + float(n - 1)) * win.w);
	float t = s;
	if (h1.y > 0.0 && t > h1.x) t = h1.x - h1.y + mod(t - (h1.x - h1.y), h1.y);
	float f = clamp(t / h.x, 0.0, h.y);
	int i = min(int(floor(f)), int(h.y) - 1);
	float w = f - float(i);
	int A = P + 3 + i * stride;
	int B = A + stride;
	vec3 p = mix(mix(pg(A).xyz, pg(A + 1).xyz, side), mix(pg(B).xyz, pg(B + 1).xyz, side), w);
	vec4 c = stride > 2 ? mix(pg(A + 2), pg(B + 2), w) : pg(P + 2);
	vec4 t_rot;
	vec3 t_off;
	trail_at(r1.z < 0.0 ? -1 : int(em(0).x) + int(r1.z), int(r1.w), win.y - s, t_rot, t_off);
	// Rest der Lebensdauer: Deckkraft und V (A3DTrail::FillVertexBuffer)
	float portion = clamp((s - win.z) / h.z, 0.0, 1.0);
	color = vec4(c.rgb, clamp(c.a * portion * r1.y, 0.0, 1.0));
	uv = vec2(side, portion) * uvm.xz + uvm.yw;
	if (h.w > 0.5) uv = uv.yx;
	return xfp(em(R + 2), em(R + 3), em(R + 4), qrot(t_rot, p) + t_off);
}

// Ring 140 / Paraboloid 190 (G5, gpu.rs ring_row; Vergleichsrechnung ring.rs ring_quads): Ecke des Segments slot
vec3 ring_vertex(int R, int slot, vec2 corner, out vec4 color, out vec2 uv) {
	vec4 r1 = em(R + 1);
	vec4 uvm = em(R + 6);
	vec4 e7 = em(R + 7);
	color = em(R + 5);
	vec3 v;
	if (e7.w > 0.5) {
		int per = int(e7.y);
		float part = (float(slot / per) + 1.0 - corner.y) / e7.x;
		float ang = float((slot % per + int(corner.x + 0.5)) % per) * TAU_ / e7.y;
		float z = r1.z * part;
		float rad = sqrt(max(r1.y * z, 0.0));
		v = vec3(rad * cos(ang), rad * sin(ang), z) * r1.w;
		uv = vec2(0.5 + 0.5 * part * cos(ang), 0.5 - 0.5 * part * sin(ang));
	} else {
		float i = float(slot) + 1.0 - corner.y;
		float ang = (i > e7.x - 0.5 ? 0.0 : i) * TAU_ / e7.x; // letzte Kante genau auf der ersten
		float rad = mix(r1.y, r1.z, corner.x);
		v = vec3(rad * cos(ang), mix(r1.w, e7.y, corner.x), rad * sin(ang));
		uv = vec2(i / e7.x, 1.0 - corner.x);
	}
	uv = uv * uvm.xz + uvm.yw;
	return xfp(em(R + 2), em(R + 3), em(R + 4), v);
}

// Anfang -> Mitte -> Ende (v = Anfang, Ende, Mitte)
float ltn_mid(float t, vec3 v) {
	return t < 0.5 ? mix(v.x, v.z, t * 2.0) : mix(v.z, v.y, (t - 0.5) * 2.0);
}

// Blitz 150 / 152 (G5, gpu.rs ltn_row / ltn_data; Vergleichsrechnung ltn.rs lightning_quads): Ecke des Vierecks slot
vec3 ltn_vertex(int R, int D, int slot, vec2 corner, out vec4 color, out vec2 uv) {
	vec4 r1 = em(R + 1); // Elementzeit, Schalter, aktive Zeit, ms je Punkt
	vec4 uvm = em(R + 6);
	vec4 e7 = em(R + 7); // Breiten, Leben der Punkte
	vec4 d0 = em(D); // Alphas, erster gezeigter Punkt
	vec4 d1 = em(D + 1); // Kamera im Raum der GFX bzw. Normal, Versatz unten
	vec4 d2 = em(D + 2); // Richtung am ersten Paar, Versatz oben
	bool bent = bit(r1.y, 1);
	int i = slot + int(corner.y + 0.5);
	vec4 p = em(D + 3 + i);
	float ratio = float(i) / em(R).z;
	float along = bent ? ratio : p.w;
	vec3 dir = bent && i > 0 ? p.xyz - em(D + 2 + i).xyz : d2.xyz;
	vec3 up = cross(dir, bit(r1.y, 2) ? d1.xyz : p.xyz - d1.xyz);
	float l = length(up);
	up = l > 0.000001 ? up * ((bent ? p.w : 1.0) / l) : vec3(0.0);
	float alpha = ltn_mid(along, d0.xyz);
	if (bit(r1.y, 8)) alpha *= 1.0 - clamp(r1.z - (d0.w + float(i) + 1.0) * r1.w, 0.0, e7.w) / e7.w;
	color = em(R + 5);
	color.a = clamp(color.a * alpha, 0.0, 1.0);
	uv = vec2(ratio, corner.x) * uvm.xz + uvm.yw;
	if (bit(r1.y, 4)) uv = uv.yx;
	return xfp(em(R + 2), em(R + 3), em(R + 4), p.xyz + up * (ltn_mid(along, e7.xyz) * (corner.x > 0.5 ? d1.w : d2.w)));
}

// Kopie an einem Partikel (DummyEle, G5; Blöcke und Rahmen: copies.rs, Vergleichsrechnung eval.rs / grid.rs / ring.rs): Ecke des
// Platzes si in der Zeile R für das Element P (Decal, Gitter oder Ring der Unter-GFX), eye = Kamera, view = VIEW_MATRIX; span =
// Elementzeit ms, tl = halbe Größe und Tiefe für den Bildschirm-Warp des Decals 101 (sonst -1); false = zeichnet gerade nichts
bool copy_vertex(int R, int P, int si, vec2 corner, vec3 eye, mat4 view, out vec3 world, out vec4 color, out vec2 uv, out float span, out vec3 tl) {
	world = vec3(0.0);
	color = vec4(0.0);
	uv = corner;
	span = 0.0;
	tl = vec3(-1.0, -1.0, 1.0);
	vec4 r1 = em(R + 1); // Versatz der Rahmen, Vierecke je Kopie
	int per = int(r1.y);
	int F = int(em(0).x) + int(r1.x) + (si / per) * 4;
	int slot = si % per;
	vec4 w0 = em(F);
	vec4 w1 = em(F + 1);
	vec4 w2 = em(F + 2);
	vec4 f3 = em(F + 3); // Zeit der Unter-GFX ms, Alpha, Tönung, 1 = blendet aus
	vec4 h0 = pg(P); // Art, Proben, Texel je Probe, Schalter
	vec4 h1 = pg(P + 1); // StartTime, Ende, RepeatCount, RepeatDelay
	float t = f3.x;
	if (h1.y > 0.0) {
		float since = t - h1.x;
		float full = max(h1.y - h1.x, 0.001) + max(h1.w, 0.0);
		if (since >= 0.0 && (h1.z < 0.0 || floor(since / full) < h1.z)) t = h1.x + mod(since, full);
	}
	if (!(bit(h0.w, 1) || (t >= h1.x && t <= h1.y)) || (f3.w > 0.5 && bit(h0.w, 2))) return false;
	span = max(t - h1.x, 0.0);
	// Zustand: letzte Probe bis span (Halbieren), zur nächsten hin gemischt
	int S = P + 6;
	int stride = int(h0.z);
	int lo = 0;
	int hi = int(h0.y) - 1;
	int last = hi;
	while (lo < hi) {
		int mid = (lo + hi + 1) / 2;
		if (pg(S + mid * stride + 3).x <= span) lo = mid;
		else hi = mid - 1;
	}
	int A = S + lo * stride;
	vec4 a = pg(A); // Ort, Scale bzw. Rad_2D
	vec4 q = pg(A + 1);
	vec4 c = pg(A + 2);
	vec4 d = pg(A + 3); // Zeit, Breite, Höhe
	float f = 0.0;
	if (lo < last && !bit(h0.w, 4096)) { // 4096: Rauschen, nicht mischen
		int B = A + stride;
		vec4 d1 = pg(B + 3);
		f = clamp((span - d.x) / max(d1.x - d.x, 0.0001), 0.0, 1.0);
		a = mix(a, pg(B), f);
		q = normalize(mix(q, pg(B + 1), f));
		c = mix(c, pg(B + 2), f);
		d = mix(d, d1, f);
	}
	vec4 h4 = pg(P + 4);
	vec3 p;
	int kind = int(h0.x);
	if (kind == 0) {
		// Gitter 210: Ecken wie grid_vertex
		int w = int(h4.x);
		int col = slot % (w - 1) + int(1.5 - corner.y);
		int row = slot / (w - 1) + int(corner.x + 0.5);
		int G = int(h4.z) + 1 + (row * w + col) * 2;
		vec4 dif = floor(c * 255.0 + 0.5);
		if (dif.w < 5.0) return false;
		color = floor(pg(G + 1) * dif / 256.0) / 255.0;
		p = qrot(q, pg(G).xyz) * a.w + a.xyz;
		uv = vec2(float(col) / float(w - 1), float(row) / (h4.y - 1.0));
	} else if (kind == 1) {
		// Decal 100 / 101 / 102 (eval.rs evaluate)
		vec2 e = vec2(corner.x - h4.x, h4.y - corner.y) * d.yz;
		float sn = sin(a.w);
		float cs = cos(a.w);
		bool ground = bit(h0.w, 512);
		if (!ground) e = vec2(e.x * cs - e.y * sn, e.x * sn + e.y * cs);
		p = slot > 0 ? vec3(0.0, e.y, -e.x) : vec3(e, 0.0);
		if (ground) p = vec3(p.x * cs + p.y * sn, 0.0, -p.x * sn + p.y * cs);
		vec3 cam = vec3(0.0);
		if (bit(h0.w, 128) || bit(h0.w, 256)) {
			// Kamera im Raum der Kopie
			cam = inverse(mat3(vec3(w0.x, w1.x, w2.x), vec3(w0.y, w1.y, w2.y), vec3(w0.z, w1.z, w2.z)))
				* (eye - vec3(w0.w, w1.w, w2.w)) - a.xyz;
		}
		if (bit(h0.w, 128)) {
			// RotFromView: um die Z-Achse der Fläche zur Kamera (nach dem Ort ohne die Bewegung)
			if (stride > 4) {
				vec4 o0 = pg(A + 4);
				vec4 o1 = pg(A + 5);
				if (f > 0.0) {
					o0 = mix(o0, pg(A + stride + 4), f);
					o1 = normalize(mix(o1, pg(A + stride + 5), f));
				}
				cam += o0.xyz;
				p = qrot(o1, p);
			}
			vec3 nz = qrot(q, vec3(0.0, 0.0, 1.0));
			vec3 ty = cam - nz * dot(cam, nz);
			if (length(ty) > 0.001) {
				ty = normalize(ty);
				p = nz * p.y + ty * p.z - normalize(cross(ty, nz)) * p.x;
			} else {
				p = qrot(q, p);
			}
		} else {
			p = qrot(q, p);
			if (bit(h0.w, 256) && length(cam) > 0.001) {
				vec3 look = normalize(cam);
				vec3 right = normalize(cross(abs(look.y) > 0.999 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0), look));
				p = right * p.x + normalize(cross(look, right)) * p.y + look * p.z;
			}
		}
		p += a.xyz;
		color = c;
		if (bit(h0.w, 2048)) tl = vec3(abs(d.yz) * 0.5 * length(vec3(w0.x, w1.x, w2.x)), -(view * vec4(xfp(w0, w1, w2, a.xyz), 1.0)).z);
	} else {
		// Ring 140 / Paraboloid 190 (ring.rs ring_state): Radius unten, oben, Höhe unten, oben bzw. Coeff, Höhe, Ringe, Felder
		vec4 h5 = pg(P + 5);
		if (h5.w > 0.5) {
			int seg = int(h4.w);
			float part = (float(slot / seg) + 1.0 - corner.y) / h4.z;
			float ang = float((slot % seg + int(corner.x + 0.5)) % seg) * TAU_ / h4.w;
			float z = h4.y * part;
			float rad = sqrt(max(h4.x * z, 0.0));
			p = vec3(rad * cos(ang), rad * sin(ang), z) * a.w;
			uv = vec2(0.5 + 0.5 * part * cos(ang), 0.5 - 0.5 * part * sin(ang));
		} else {
			float i = float(slot) + 1.0 - corner.y;
			float ang = (i > h5.x - 0.5 ? 0.0 : i) * TAU_ / h5.x; // letzte Kante genau auf der ersten
			float rad = mix(h4.x, h4.y, corner.x) * (h5.y > 0.5 ? 1.0 : a.w);
			p = vec3(rad * cos(ang), mix(h4.z, h4.w, corner.x) * (h5.z > 0.5 ? 1.0 : a.w), rad * sin(ang));
			uv = vec2(i / h5.x, 1.0 - corner.x);
		}
		p = qrot(q, p) + a.xyz;
		color = vec4(c.rgb * vec3(floor(f3.z / 65536.0), mod(floor(f3.z / 256.0), 256.0), mod(f3.z, 256.0)) / 255.0, c.a);
	}
	color = max(color, vec4(0.0));
	color.a = min(color.a * f3.y * (bit(h0.w, 64) ? 0.5 : 1.0), 1.0);
	// Bildkoordinaten: Spiegeln, Kacheln mit Verschieben bzw. Bildfolge ab StartTime, Tausch
	vec4 h2 = pg(P + 2);
	if (bit(h0.w, 8)) uv.x = 1.0 - uv.x;
	if (bit(h0.w, 16)) uv.y = 1.0 - uv.y;
	if (bit(h0.w, 4)) {
		uv = uv * h2.xy + pg(P + 3).xy * (span / 1000.0);
	} else {
		// ganze Zahlen: die Grafikkarte teilt nicht genau (floor(12.0 / 6.0) kann 1 sein)
		int cols = int(h2.x);
		int frame = int(span / h2.z + 0.0001) % (cols * int(h2.y));
		uv = (uv + vec2(float(frame % cols), float(frame / cols))) / h2.xy;
	}
	if (bit(h0.w, 32)) uv = uv.yx;
	world = xfp(w0, w1, w2, p);
	return true;
}

void vertex() {
	v_alive = 0.0;
	v_dis_t = 0.0;
	v_uv = vec2(0.0);
	v_color = vec4(0.0);
	vec3 world = vec3(0.0);
	int inst = INSTANCE_ID;
	// Emitter dieses Platzes: letzte Zeile mit erstem Platz <= inst (Halbieren)
	int lo = 0;
	int hi = fw_rows - 1;
	while (lo < hi) {
		int mid = (lo + hi + 1) / 2;
		if (int(em(1 + (fw_first + mid) * EROW).x) <= inst) lo = mid;
		else hi = mid - 1;
	}
	int R = 1 + (fw_first + lo) * EROW;
	vec4 r0 = em(R);
	vec4 r1 = em(R + 1);
	int si = inst - int(r0.x);
	int P = int(r0.y);
	bool used = fw_rows > 0 && si >= 0 && float(si) < r0.z;
	bool band = r0.w < -3.5 && r0.w > -4.5; // Bänder an Partikeln (ptrail.rs): Partikel-Element im Block des Bands
	if (r0.w < -6.5) {
		vec3 tl;
		if (used && copy_vertex(R, P, si, UV, INV_VIEW_MATRIX[3].xyz, VIEW_MATRIX, world, v_color, v_uv, v_dis_t, tl)) {{TL4}
			v_alive = 1.0;
		}
	} else if (r0.w < -1.5 && !band) {
		if (used) {
			if (r0.w < -5.5) world = ltn_vertex(R, int(em(0).x) + P, si, UV, v_color, v_uv);
			else if (r0.w < -4.5) world = ring_vertex(R, si, UV, v_color, v_uv);
			else if (r0.w < -2.5) world = ribbon_vertex(R, P, si, UV, v_color, v_uv);
			else world = grid_vertex(R, P, si, UV, v_color, v_uv);
			v_dis_t = r1.x;{TL3}
			v_alive = 1.0;
		}
	} else if (used) {
		vec4 e5 = em(R + 5);
		vec4 e6 = em(R + 6);
		vec4 e7 = em(R + 7);
		float slot = float(si);
		float t_now = r1.y;
		float e_last = r1.z;
		int tb = r0.w < 0.0 ? -1 : int(em(0).x) + int(r0.w);
		int tn = int(e7.w);
		int RB = P;
		vec4 rb0 = vec4(0.0);
		float st = 1.0;
		int piece = 0;
		if (band) {
			rb0 = pg(RB);
			vec4 rb3 = pg(RB + 3);
			P = int(rb0.x);
			t_now = r1.x;
			e_last = r1.y;
			tb = e7.z < 0.0 ? -1 : int(em(0).x) + int(e7.z);
			bool fine = tn > 1 || bit(rb0.y, 4);
			st = fine ? rb3.x : rb3.z;
			int per = max(int(fine ? rb3.y : rb3.w), 1);
			slot = float(si / per);
			piece = si % per;
		}
		vec4 h2 = pg(P + 2);
		float pool = h2.x;
		// + 0,5 / pool wie create_id_120.gd: die Grafikkarte teilt z.B. 3 / 3 zu 0,99999994 (Partikel im falschen Durchlauf)
		float e_idx = slot + pool * floor((e_last - slot) / pool + 0.5 / pool);
		float t_emit = (e_idx + 1.0) / h2.y;
		float age = t_now - t_emit;
		if (e_last >= slot && age >= 0.0 && age < h2.z) {
			vec4 w0 = em(R + 2);
			vec4 w1 = em(R + 3);
			vec4 w2 = em(R + 4);
			vec4 h0 = pg(P);
			float pf = h0.z;
			// Emitter und Alter, für die der Partikel gerechnet wird: jetzt - bei einem Band das Alter seines Stücks
			vec3 ep = e5.xyz; vec4 er = e6; float es = e5.w; float erad = e7.x; float ea = e7.y;
			float at_age = age;
			float back = 0.0;
			bool draw = true;
			if (band) {
				// Stücke im festen Abstand st des Partikel-Alters von max(Alter - SegLife, 0) bis jetzt; Vierecke dahinter sind leer
				float from = max(age - rb0.z, 0.0);
				float k0 = floor(from / st) + 1.0;
				if (k0 * st <= from + 0.0005) k0 += 1.0;
				draw = age - from >= 0.0001 && (piece == 0 || (k0 + float(piece - 1)) * st < age - 0.0005);
				int m = piece + int(UV.y + 0.5);
				at_age = m == 0 ? from : (k0 + float(m - 1)) * st;
				if (at_age >= age - 0.0005) at_age = age;
				back = age - at_age;
				if (draw && back > 0.0 && !bit(rb0.y, 8)) emitter_state(P, t_now - back, ep, er, es, erad, ea);
				if (tn > 1 && bit(pf, 32) && !bit(pf, 1)) {
					// Drag zieht zum Emitter von damals: seine Lage im Raum der GFX zur Emission
					float ds = bit(pf, 2) || abs(es) < 0.000001 ? 1.0 : es;
					vec4 q_e; vec3 o_e; vec4 q_b; vec3 o_b;
					trail_at(tb, tn, age, q_e, o_e);
					trail_at(tb, tn, back, q_b, o_b);
					ep = qrot(vec4(-q_e.xyz, q_e.w), qrot(q_b, ep * ds) + o_b - o_e) / ds;
				}
			}
			int tb1 = band ? -1 : tb;
			int tn1 = band ? 0 : tn;
			vec3 pos; vec3 mv; vec3 axx; vec3 axy; float size; float prad; vec4 col;
			eval_particle(P, e_idx, at_age, t_emit, ep, er, es, erad, false, tb1, tn1, pos, mv, axx, axy, size, prad, col);
			float alpha = col.a * ea;
			if (!band) draw = alpha * 255.0 >= 5.0;
			// Flugrichtung: Weg der letzten 20 ms (3D-Partikel und Bänder mit Facing)
			vec3 md = mv;
			if (draw && bit(pf, 8) && (band || bit(pf, 4))) {
				float age_prev = max(at_age - 0.02, 0.0);
				float ea0 = ea;
				// der Emitter vor 20 ms; mit BindEle (PA_BIND_ELE) und bei Bändern der von eben (peval.rs particle_quads, ptrail.rs)
				if (!band && !bit(pf, 32768)) emitter_state(P, t_emit + age_prev, ep, er, es, erad, ea0);
				vec3 o_pos; vec3 o_mv; vec3 o_x; vec3 o_y; float o_s; float o_r; vec4 o_c;
				eval_particle(P, e_idx, age_prev, t_emit, ep, er, es, erad, true, tb1, tn1, o_pos, o_mv, o_x, o_y, o_s, o_r, o_c);
				if (length(o_pos - pos) >= 0.000001) md = pos - o_pos;
			}
			if (draw && band) {
				// ein Stück am Band eines Partikels: Ecke OrgPos1 (UV.x 1) oder OrgPos2
				vec4 rb1 = pg(RB + 1);
				vec4 rb2 = pg(RB + 2);
				vec3 v = rb1.xyz + rb2.xyz * (UV.x > 0.5 ? -size : size);
				vec3 bx; vec3 by; vec3 bz;
				if (bit(pf, 8)) {
					// Lage aus der Flugrichtung (manager.rs facing_basis): +Z entlang
					bx = vec3(1.0, 0.0, 0.0);
					by = vec3(0.0, 1.0, 0.0);
					bz = vec3(0.0, 0.0, 1.0);
					if (length(md) >= 0.000001) {
						bz = normalize(md);
						if (abs(bz.y) > 0.999) {
							by = normalize(cross(bz, vec3(1.0, 0.0, 0.0)));
							bx = cross(by, bz);
						} else {
							bx = normalize(cross(vec3(0.0, 1.0, 0.0), bz));
							by = cross(bz, bx);
						}
					}
					bx *= size * es;
					by *= size * es;
					bz *= size * es;
				} else {
					float bs = bit(pf, 1) ? size : size / r1.w;
					float l = length(axx);
					bz = l > 0.000001 ? cross(axx, axy) * (bs / l) : vec3(0.0);
					bx = axx * bs;
					by = axy * bs;
				}
				vec4 t_rot;
				vec3 t_off;
				trail_at(tb, tn, bit(pf, 1) ? back : age, t_rot, t_off);
				world = xfp(w0, w1, w2, qrot(t_rot, pos + bx * v.x + by * v.y + bz * v.z) + t_off);
				float portion = clamp((rb0.z - back) / rb0.z, 0.0, 1.0);
				v_uv = vec2(UV.x > 0.5 ? rb1.w : rb2.w, (bit(rb0.y, 2) ? 1.0 - portion : portion) * rb0.w);
				if (bit(rb0.y, 1)) v_uv = v_uv.yx;
				v_color = vec4(col.rgb, clamp(alpha * r1.z, 0.0, 1.0) * portion * r1.z);{TL3}
				v_alive = 1.0;
			} else if (draw) {
				vec4 h14 = pg(P + 14);
				vec4 h15 = pg(P + 15);
				vec4 h16 = pg(P + 16);
				float g_scale = e7.z;
				float w_co = 1.0 - 2.0 * h14.z;
				float h_co = 1.0 - 2.0 * h14.w;
				bool ns1 = bit(h0.y, 64);
				bool ns2 = bit(h0.y, 128);
				vec2 cn = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
				vec2 cell;{TL0}
				vec3 cam_right = normalize(INV_VIEW_MATRIX[0].xyz);
				vec3 cam_up = normalize(INV_VIEW_MATRIX[1].xyz);
				vec3 cam_back = normalize(INV_VIEW_MATRIX[2].xyz);
				vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
				if (!bit(pf, 4)) {
					// 2D: Billboard zur Kamera, Drehung in der Bildebene, ZOffset zur Kamera hin
					float fw = ns1 ? h14.x : h14.x * size * e5.w * g_scale;
					float fh = ns2 ? h14.y : h14.y * size * e5.w * g_scale;
					vec3 c = xfp(w0, w1, w2, pos) + cam_back * h15.x;{TL1}
					float sn = sin(prad);
					float cs = cos(prad);
					float ox = (cn.x + w_co) * fw;
					float oy = (cn.y - h_co) * fh;
					world = c + cam_right * (ox * cs - oy * sn) + cam_up * (ox * sn + oy * cs);
					cell = vec2(0.5 + 0.5 * cn.x, 0.5 - 0.5 * cn.y);
				} else if (bit(pf, 8)) {
					// 3D entlang der Flugrichtung, zur Kamera gedreht
					float fw = (ns1 ? h14.x : h14.x * size) * e5.w * g_scale;
					float fh = (ns2 ? h14.y : h14.y * size) * e5.w * g_scale;
					vec3 c = xfp(w0, w1, w2, pos);
					vec3 md_w = nrm(xfd(w0, w1, w2, -md));
					vec3 up = cross(c - cam_pos, md_w);
					up = length(up) > 0.000001 ? normalize(up) : cam_up;
					world = c + md_w * fw * (cn.x + w_co) + up * fh * (cn.y + h_co);
					cell = vec2(0.5 - 0.5 * cn.y, 0.5 - 0.5 * cn.x);
				} else {
					// 3D-Fläche in der Ausrichtung des Partikels
					float fw = ns1 ? h14.x : h14.x * size;
					float fh = ns2 ? h14.y : h14.y * size;
					vec3 ax = axx * fw;
					vec3 ay = axy * fh;
					vec3 center = pos + ax * w_co + ay * h_co;
					world = xfp(w0, w1, w2, center + ax * cn.x + ay * cn.y);
					cell = vec2(0.5 - 0.5 * cn.y, 0.5 - 0.5 * cn.x);
				}
				// Bildkoordinaten: Spiegeln, Bildfolge (global oder je Partikel), Kacheln, Tausch
				float rows_ = max(h15.y, 1.0);
				float cols = max(h15.z, 1.0);
				float interval = max(h15.w, 1.0);
				float total_frames = cols * rows_;
				float frame = 0.0;
				uint seed = uint(h0.w);
				float v_time = r1.x;
				v_dis_t = max(v_time - pg(P + 1).x, 0.0);
				if (bit(pf, 256) || bit(pf, 512)) {
					if (bit(pf, 512)) {
						frame = min(floor(rnd(seed, e_idx, 9.0) * rows_), rows_ - 1.0) * cols
							+ min(floor(rnd(seed, e_idx, 10.0) * cols), cols - 1.0);
					}
					if (bit(pf, 256)) frame = i_mod(frame + floor(age * 1000.0 / interval), total_frames);
				} else {
					frame = i_mod(floor(max(v_time - pg(P + 1).x, 0.0) / interval), total_frames);
				}
				if (bit(h0.y, 512)) cell.x = 1.0 - cell.x;
				if (bit(h0.y, 1024)) cell.y = 1.0 - cell.y;
				vec2 uv = vec2((i_mod(frame, cols) + cell.x) / cols, (i_div(frame, cols) + cell.y) / rows_);
				if (bit(h0.y, 256)) {
					float t = max(v_time - pg(P + 1).x, 0.0) / 1000.0;
					uv = vec2(cell.x * cols + t * h16.x, cell.y * rows_ + t * h16.y);
				}
				if (bit(h0.y, 2048)) uv = uv.yx;
				v_uv = uv;
				v_color = vec4(col.rgb, alpha * r1.w);{TL2}
				v_alive = 1.0;
			}
		}
	}
	// tote Plätze fallen auf einen Punkt zusammen (keine Fläche)
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}

void fragment() {
	if (v_alive < 0.5) {
		discard;
	}
	vec4 tex_color = texture(TexFile, v_uv);
{OUT}}
"""
const PARTICLE_OUT = "\ttex_color *= v_color;\n\tALBEDO = tex_color.rgb;\n\tALPHA = tex_color.a;\n"


static func available() -> bool:
	return ClassDB.class_exists(PLAYER)

# Speicher der C-Bibliothek (rust/src/heap.rs, Performance-Fahrplan 4 R2; ohne Laufzeit oder glibc: false): Bereiche begrenzen
# (beim Programmstart) und Freies zurückgeben (hinter dem Ladebildschirm)
static func limit_memory_pools(pools: int) -> bool:
	return ClassDB.class_exists(RUNTIME) and ClassDB.class_call_static(RUNTIME, "limit_memory_pools", pools)

static func release_free_memory() -> bool:
	return ClassDB.class_exists(RUNTIME) and ClassDB.class_call_static(RUNTIME, "release_free_memory")

static func compile_text(text: String) -> Dictionary:
	if not ClassDB.class_exists(RUNTIME):
		return {"ok": false, "data": PackedByteArray(), "problems": PackedStringArray(["native Laufzeit nicht geladen"]),
			"notes": PackedStringArray(), "elements": 0}
	return ClassDB.class_call_static(RUNTIME, "compile_gfx", text)

static func compile_path(gfx_path: String) -> Dictionary:
	var file = Sources.gfx_file(gfx_path)
	if file == "":
		return {"ok": false, "data": PackedByteArray(), "problems": PackedStringArray(["GFX nicht in den Spieldaten"]),
			"notes": PackedStringArray(), "elements": 0, "path": ""}
	var r = compile_text("\n".join(Parser._decoder().read_lines(file)))
	r["path"] = file
	return r

# Fester Shader (aus dem gemeinsamen Vorrat der GFX-Shader). warp: Hitzeflimmern wie die Knoten-GFX (gfx_parser.gd
# warp_fragment: die Textur verschiebt das Bild dahinter; immer Alpha-Mischen) - 3D: Stärke = Alpha der Vertex-Farbe (bei
# 3D-Decals / -Gittern schon mal 0,5, eval.rs / grid.rs); warp_tl: Bildschirm-Warp (Decal 101, 2D-Partikel auf der CPU), die
# Größe auf dem Bild aus den Ecken der Fläche in UV2 (draw.rs uv2_of)
static func shader(blend_add: bool, z_off: bool, warp: bool = false, warp_tl: bool = false) -> Shader:
	var key = "%s|%s|%s%s" % [blend_add and not warp, z_off, warp, "|tl" if warp and warp_tl else ""]
	if not _shaders.has(key):
		var code = SHADER % ["blend_add" if blend_add and not warp else "blend_mix", ", depth_test_disabled" if z_off else "",
			Parser.WARP_UNIFORM if warp else "",
			Parser.warp_fragment("tex_color", "COLOR.a", "\t", "UV2" if warp_tl else "") if warp else COLOR_OUT]
		_shaders[key] = Parser.shared_shader(_element_time(Parser.add_gfx_alpha(code), "UV2.y"))
	return _shaders[key]

# Pixel-Shader der .sdr (S3f, gfx_parser.gd add_dissolve): die Knoten-Nachbearbeitung setzt bei Shadern ohne eigene Elementzeit
# die Uniform Dis_Time ein - bei den nativen teilen sich alle Kopien einer GFX das Material, die Zeit kommt darum je Ecke
# (UV2.y, draw.rs) bzw. aus dem Partikel-Shader (v_dis_t)
const DIS_TIME_LINE = "float dis_t = Dis_Time;"
static func _element_time(code: String, expr: String) -> String:
	return code.replace(DIS_TIME_LINE, "float dis_t = %s;" % expr)

# GPU-Partikel-Shader (G3) je Mischmodus / Tiefentest / Warp, durch dieselben Nachbearbeitungen wie die übrigen GFX-Shader.
# Warp wie das Original: 2D-Partikel auf dem Bildschirm (halbe Größe auf dem Bild aus Breite / Höhe und Tiefe der Mitte),
# 3D-Partikel mit ihrem Alpha (gfx_parser.gd warp_fragment)
static func particle_shader(blend_add: bool, z_off: bool, warp: bool = false) -> Shader:
	var key = "p|%s|%s|%s" % [blend_add and not warp, z_off, warp]
	if not _shaders.has(key):
		var code = PARTICLE_SHADER.replace("{BLEND}", "blend_add" if blend_add and not warp else "blend_mix") \
			.replace("{ZOFF}", ", depth_test_disabled" if z_off else "") \
			.replace("{WARP}", Parser.WARP_UNIFORM + "varying vec2 v_warp;\n" if warp else "") \
			.replace("{TL0}", "\n\t\t\t\tvec2 tl_half = vec2(-1.0);\n\t\t\t\tfloat tl_depth = 1.0;" if warp else "") \
			.replace("{TL1}", "\n\t\t\t\t\ttl_half = vec2(fw, fh);\n\t\t\t\t\ttl_depth = -(VIEW_MATRIX * vec4(c, 1.0)).z;" if warp else "") \
			.replace("{TL2}", "\n\t\t\t\tv_warp = tl_half.x >= 0.0 ? " + Parser.warp_tl_vertex("tl_half", "tl_depth", "v_color.a") \
				+ " : vec2(clamp(v_color.a, 0.0, 1.0));" if warp else "") \
			.replace("{TL3}", "\n\t\t\tv_warp = vec2(clamp(v_color.a, 0.0, 1.0));" if warp else "") \
			.replace("{TL4}", "\n\t\t\tv_warp = tl.x >= 0.0 ? " + Parser.warp_tl_vertex("tl.xy", "tl.z", "v_color.a") \
				+ " : vec2(clamp(v_color.a, 0.0, 1.0));" if warp else "") \
			.replace("{OUT}", Parser.warp_fragment_k("tex_color", "v_warp") if warp else PARTICLE_OUT)
		_shaders[key] = Parser.shared_shader(_element_time(Parser.add_gfx_alpha(code), "v_dis_t"))
	return _shaders[key]

static func release() -> void:
	_shaders.clear()
	_materials.clear()
	_mat_cache.clear()
	_warm.clear()
	_pwarm.clear()
	_loop_streams.clear()
	ModelMesh.release()

static func spawn(data: PackedByteArray, textures: Callable = Callable()) -> Node3D:
	if not available():
		return null
	var player: Node3D = ClassDB.instantiate(PLAYER)
	if not player.load_program(data):
		push_warning("Native GFX: " + str(player.error()))
		player.free()
		return null
	return _dress(player, "%d_%d" % [hash(data), data.size()], textures)

static func open_pack(data: PackedByteArray) -> RefCounted:
	if not ClassDB.class_exists(PACK):
		return null
	var pack: RefCounted = ClassDB.instantiate(PACK)
	pack.open(data)
	return pack

static func group_path(group: String) -> String:
	return PACK_DIR.path_join("%s.%s" % [group, PACK_EXT])

static func open_group(group: String) -> RefCounted:
	if not _groups.has(group):
		var path = group_path(group)
		if not ClassDB.class_exists(PACK):
			_groups[group] = "native Laufzeit nicht geladen"
		elif not FileAccess.file_exists(path):
			_groups[group] = path + " fehlt (Leiste EXPORT, Schritt GFX-Pakete)"
		else:
			var pack: RefCounted = ClassDB.instantiate(PACK)
			if pack.open_file(path): # nur das Verzeichnis im Speicher, die GFX einzeln nach Bedarf (R2)
				_groups[group] = pack
				if str(pack.error()) != "":
					push_warning("%s: %s" % [path, pack.error()])
			else:
				_groups[group] = "%s: %s" % [path, pack.error()]
	return _groups[group] if _groups[group] is RefCounted else null

static func group_error(group: String) -> String:
	var g = _groups.get(group, "")
	return g if g is String else str(g.error())

static func close_groups() -> void:
	_groups.clear()
	_own_packs.clear()

static func spawn_from_pack(pack: RefCounted, gfx_path: String, textures: Callable = Callable()) -> Node3D:
	if pack == null or not available():
		return null
	var player: Node3D = ClassDB.instantiate(PLAYER)
	if not player.load_from_pack(pack, gfx_path):
		player.free()
		return null
	return _dress(player, "%d:%s" % [pack.get_instance_id(), gfx_path.replace("\\", "/").to_lower()], textures)

# Materialien (je GFX einmal, von allen Kopien geteilt) und DedaultScale
static func _dress(player: Node3D, key: String, textures: Callable) -> Node3D:
	var mats: Array = _materials.get(key, [])
	if mats.size() != player.element_count():
		var infos = []
		for i in player.element_count():
			infos.append(player.element_info(i))
		mats = element_materials(infos, textures, false)
		_materials[key] = mats
	for i in mats.size():
		player.set_element_material(i, mats[i])
	player.scale = Vector3.ONE * player.default_scale()
	return player

# Ein Material je Element (element_info: Textur, Mischmodus, Tiefentest, SrcBlend ONE, Zeichenrang); gleiche Werte = dasselbe
# Material über alle GFX (C3: der Manager zeichnet je Material ein Bündel). Eine Textur, die es in den Spieldaten nicht gibt
# (49 Dateien, 132 GFX), hält nichts auf: das Original zeichnet dann weiß mal Farbe (A3DGFXRenderSlotMan::RegisterSlot PS_NO_TEX,
# m_pNoTex) wie die Knoten. strict: lädt eine vorhandene nicht, [] (der Manager spielt die GFX dann nicht)
# gpu_particles (G3 / G5, Effekt-Manager): Partikel (120 - 125), Gitter, Bänder, Ringe und Blitze (element_info "gpu") bekommen den GPU-Shader
# (PARTICLE_SHADER)
static func element_materials(infos: Array, textures: Callable = Callable(), strict: bool = false,
		gpu_particles: bool = false) -> Array:
	var mats = []
	var cache = {}
	for info in infos:
		if bool(info.get("dummy", false)):
			mats.append(null) # DummyEle: das Partikel-Element zeichnet nichts selbst (Kopien der Unter-GFX im Manager)
			continue
		var tex_path = str(info["texture"])
		var warp = bool(info.get("warp", false))
		var gpu = gpu_particles and (int(info.get("kind", 0)) in [120, 121, 122, 123, 124, 125] or bool(info.get("gpu", false)))
		var warp_tl = warp and bool(info.get("warp_tl", false)) and not gpu # der GPU-Shader rechnet den Bildschirm-Warp selbst
		var ps: Dictionary = info.get("shader", {})
		var key = "%s|%s|%s|%d|%s|%s%s%s%s" % [info["blend_add"], info["z_off"], info["src_one"], int(info["priority"]),
			tex_path.replace("\\", "/").to_lower(), warp, "|tl" if warp_tl else "", "|gpu" if gpu else "",
			"|ps" + str(ps).md5_text() if not ps.is_empty() else ""]
		if _mat_cache.has(key):
			mats.append(_mat_cache[key])
			continue
		var mat = ShaderMaterial.new()
		mat.shader = particle_shader(info["blend_add"], info["z_off"], warp) if gpu else shader(info["blend_add"], info["z_off"], warp, warp_tl)
		if info["src_one"]:
			mat.set_shader_parameter(Parser.SRC_ONE, true)
		mat.render_priority = int(info["priority"])
		mats.append(mat)
		if tex_path != "":
			if not cache.has(tex_path):
				cache[tex_path] = textures.call(tex_path) if textures.is_valid() else Sources.texture(tex_path)
			if cache[tex_path] == null:
				if strict and _in_game_data(textures, tex_path):
					return []
				continue # ohne Textur nicht teilen (eine spätere Quelle findet sie vielleicht)
			mat.set_shader_parameter("TexFile", cache[tex_path])
		if not ps.is_empty():
			# Pixel-Shader der .sdr (S3f): dieselben Werte wie bei den Knoten (gfx_parser.gd apply_dissolve) - ohne ShaderTex
			# zeichnen beide wie ohne .sdr
			var ps_tex = str(ps.get("tex", ""))
			var dis_tex = null
			if ps_tex != "":
				if not cache.has(ps_tex):
					cache[ps_tex] = textures.call(ps_tex) if textures.is_valid() else Sources.texture(ps_tex)
				dis_tex = cache[ps_tex]
			Parser.apply_dissolve(mat, dissolve_data(ps), dis_tex)
		_mat_cache[key] = mat
	return mats

# Gibt es die Textur (relativ zu gfx/textures) in den Spieldaten? Über den Importer hinter textures, sonst gfx_sources.gd; ohne
# beide nicht zu sagen -> ja (dann ist sie nur nicht geladen)
static func _in_game_data(textures: Callable, tex_path: String) -> bool:
	var owner = textures.get_object() if textures.is_valid() else Sources.importer()
	if owner == null or not owner.has_method("find_game_file"):
		return true
	return owner.find_game_file("gfx/textures/" + tex_path.replace("\\", "/")) != ""

# Pixel-Shader eines Elements (element_info "shader": sdr, tex, consts) -> die Werte, die gfx_parser.gd apply_dissolve von den
# Knoten kennt (ShaderFile, ShaderTex, _ps_consts mit PSConstIndex / PSConstValue / PSLoopCount / _targets als Text)
static func dissolve_data(ps: Dictionary) -> Dictionary:
	var blocks = []
	for c in ps.get("consts", []):
		var targets = []
		for t in c.get("targets", []):
			targets.append({"PSInterval": str(int(t[0])), "PSConstValue": _v4_text(t[1])})
		blocks.append({"PSConstIndex": str(int(c.get("index", 0))), "PSConstValue": _v4_text(c.get("value", Vector4.ZERO)),
			"PSLoopCount": str(int(c.get("loops", 0))), "_targets": targets})
	return {"ShaderFile": str(ps.get("sdr", "")), "ShaderTex": str(ps.get("tex", "")), "_ps_consts": blocks}

static func _v4_text(v: Vector4) -> String:
	return "%f, %f, %f, %f" % [v.x, v.y, v.z, v.w]

# Feste Shader-Menge (C3): je Variante (additiv / Alpha / Warp 3D / Warp Bildschirm, mit / ohne Tiefentest) ein Material mit weißer Textur - zum
# Vorwärmen (FwGfxManager.warm zeichnet damit ein Bild lang je ein kleines Viereck über den Bündel-Weg: gleicher Shader,
# gleicher Netz-Aufbau, also dieselben Pipelines wie jede native GFX)
static func warm_materials() -> Array:
	if _warm.is_empty():
		var img = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		var tex = ImageTexture.create_from_image(img)
		for v in [[false, false, false], [true, false, false], [false, true, false], [false, true, true]]: # [additiv, Warp, Bildschirm]
			for z in [false, true]:
				var mat = ShaderMaterial.new()
				mat.shader = shader(v[0], z, v[1], v[2])
				mat.set_shader_parameter("TexFile", tex)
				_warm.append(mat)
	return _warm

# GPU-Partikel (G3): je Shader-Variante ein Material mit weißer Textur zum Vorwärmen (FwGfxManager.warm_particles)
static func warm_particle_materials() -> Array:
	if _pwarm.is_empty():
		var img = Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		var tex = ImageTexture.create_from_image(img)
		for v in [[false, false], [true, false], [false, true]]: # [additiv, Warp]
			for z in [false, true]:
				var mat = ShaderMaterial.new()
				mat.shader = particle_shader(v[0], z, v[1])
				mat.set_shader_parameter("TexFile", tex)
				_pwarm.append(mat)
	return _pwarm

static func new_manager() -> Node3D:
	if not ClassDB.class_exists(MANAGER):
		return null
	var m: Node3D = ClassDB.instantiate(MANAGER)
	m.name = "Effekte nativ"
	for g in GROUPS:
		var pack = open_group(g)
		if pack != null:
			m.add_pack(pack)
	return m

# Effekt-Manager für eine eigene 3D-Welt (Figurenvorschau, Kopfbild): Kind von parent; die Platzhalter dort spielen über ihn
# (fw_gfx_slot.gd use_in), Texturen und Modelle aus importer, ohne Klänge. null = native Laufzeit fehlt
static func world_manager(parent: Node, importer) -> Node3D:
	var m = new_manager()
	if m == null:
		return null
	parent.add_child(m)
	var textures = Callable(importer, "source_texture")
	var models = Callable(importer, "source_model")
	Slot.use_in(m, func(p): return prepare(m, p, 0, textures, func(_w): return null, models))
	return m

static func prepare(manager: Node3D, gfx_path: String, count: int = 0, textures: Callable = Callable(), sounds: Callable = Callable(),
		models: Callable = Callable(), _busy: Dictionary = {}) -> bool:
	if manager == null:
		return false
	var key = gfx_path.replace("\\", "/").to_lower()
	if _busy.has(key):
		return true # Container-Kreis: wird gerade weiter oben vorbereitet (der Manager bricht ihn beim Abspielen ab)
	if not manager.is_prepared(gfx_path):
		var importer = textures.get_object() if textures.is_valid() else null
		if not manager.has(gfx_path) and not provide(manager, gfx_path, importer):
			return false
		# Container 200: erst die Unter-GFX (Kind-Instanzen im Manager); geht eine nicht, spielt die ganze GFX nicht.
		# Eine Unter-GFX in keinem Paket gibt es in den Spieldaten nicht (der Paketbau behält einen Container nur dann, S3e):
		# sie zeigt wie bei den Knoten nichts, der Manager legt für sie keine Kind-Instanz an
		_busy[key] = true
		for sub in manager.sub_paths(gfx_path):
			if not manager.has(sub) and not provide(manager, sub, importer):
				continue
			if not prepare(manager, sub, count, textures, sounds, models, _busy):
				_busy.erase(key)
				return false
		_busy.erase(key)
		var infos: Array = manager.element_infos(gfx_path) # leer: nur Lichter (G8a) / Container, keine Materialien nötig
		var mats = element_materials(infos, textures, true, bool(manager.get("gpu_particles")))
		if mats.is_empty() and not infos.is_empty():
			return false
		manager.set_materials(gfx_path, mats)
		_set_copies(manager, gfx_path, textures)
		_set_sounds(manager, gfx_path, sounds)
		_set_models(manager, gfx_path, models, textures, sounds, count, _busy)
	elif count > 0:
		for sub in manager.sub_paths(gfx_path):
			if not _busy.has(sub.replace("\\", "/").to_lower()):
				_busy[key] = true
				prepare(manager, sub, count, textures, sounds, models, _busy)
				_busy.erase(key)
	if count > 0:
		manager.reserve(gfx_path, count)
	return true

# GFX, die in keinem Paket des Managers steht, aus den Spieldaten übersetzen (Projekt ohne EXPORT, neue GFX in GFX_Edit) und als
# eigenes Paket dazugeben; je GFX einmal übersetzt, gilt für alle Manager. importer: ecm_importer.gd, sonst gfx_sources.gd.
# Das exportierte Spiel hat keine Spieldaten: dort stehen alle GFX in den Paketen (Leiste EXPORT)
static func provide(manager: Node3D, gfx_path: String, importer = null) -> bool:
	if OS.has_feature("template"):
		return false
	var key = gfx_path.strip_edges().replace("\\", "/").to_lower()
	if not _own_packs.has(key):
		if importer == null or not importer.has_method("gfx_source"):
			importer = Sources.importer()
		var data: PackedByteArray = load(PACKER).new().pack_one(gfx_path, importer) if importer != null else PackedByteArray()
		_own_packs[key] = open_pack(data) if not data.is_empty() else null
	if _own_packs[key] == null:
		return false
	manager.add_pack(_own_packs[key])
	return manager.has(gfx_path)

# Unter-GFX, die eine GFX als Kopien an ihren Partikeln zeigt (DummyEle, G5): ihre Decals zeichnet dort der Partikel-Shader, mit
# eigenen Materialien (allein abgespielt rechnet sie weiter der Prozessor). Fehlt etwas, bleiben die Kind-Instanzen
static func _set_copies(manager: Node3D, gfx_path: String, textures: Callable) -> void:
	for sub in manager.copy_subs(gfx_path):
		var infos: Array = manager.copy_infos(sub)
		if not infos.is_empty():
			var mats = element_materials(infos, textures, true, true)
			if mats.size() == infos.size():
				manager.set_copy_materials(sub, mats)

# Modelle 160 einer Vorlage: je Element sein Netz für die Grafikkarte (G5, fw_gfx_mesh.gd); geht das nicht (gpu_models aus, Modell
# anders aufgebaut), ein Halter mit dem Modell-Treiber der Knoten (S3d, fw_gfx_model.gd). ECModels 230 immer als Halter. Das Modell
# kommt aus models (ModelPath -> PackedScene, im Client der Importer), sonst gfx_sources.gd
static func _set_models(manager: Node3D, gfx_path: String, models: Callable, textures: Callable = Callable(), sounds: Callable = Callable(),
		count: int = 0, _busy: Dictionary = {}) -> void:
	if not manager.has_method("model_infos"):
		return
	var infos: Array = manager.model_infos(gfx_path)
	if infos.is_empty():
		return
	var protos = []
	var meshes = []
	var gpu = bool(manager.get("gpu_models"))
	for info in infos:
		meshes.append(null)
		var path = str(info["path"])
		if bool(info.get("ecm", false)): # ECModel 230 (S3k)
			var ready = func(p): return not has_ecm(manager, p) and prepare(manager, p, count, textures, sounds, models, _busy)
			protos.append(_ecm_holder(info, models, ready))
			continue
		var res = models.call(path) if models.is_valid() else Sources.model(path)
		if res == null and gpu:
			protos.append(null) # das Modell gibt es in den Spieldaten nicht (28 Dateien): zeichnet nichts
			continue
		var ps: Dictionary = info.get("shader", {})
		var ps_tex = _model_shader_tex(ps, textures, models) if not ps.is_empty() else null
		if gpu:
			var data = {"RenderLayer": str(int(info.get("layer", 0))), "SrcBlend": "2" if bool(info.get("src_one", false)) else "5"}
			data.merge(dissolve_data(ps))
			meshes[-1] = ModelMesh.build(info, res, data, ps_tex)
		protos.append(ModelHolder.make(info, res, ps_tex) if meshes[-1] == null else null)
	manager.set_models(gfx_path, protos)
	if gpu:
		ModelMesh.rank(meshes)
		manager.set_model_meshes(gfx_path, meshes)

# Halter eines ECModels 230 (S3k, fw_gfx_ecm.gd): Szene der .ecm, ihre CoGfx nativ (Platzhalter, die der Halter startet), die
# GFX-Ereignisse der Aktion vorbereitet; ready.call(Pfad) = GFX nativ vorbereiten
static func _ecm_holder(info: Dictionary, models: Callable, ready: Callable) -> Node3D:
	var path = str(info["path"])
	var act = str(info.get("act", ""))
	var owner = models.get_object() if models.is_valid() else null
	var src: Dictionary = owner.source_ecm(path) if owner != null and owner.has_method("source_ecm") else Sources.ecm(path)
	var packed = src["scene"] as PackedScene
	if packed == null:
		return EcmHolder.make_ecm(info, null, [], {})
	var evs = []
	for e in _root_meta(packed, "action_events", {}).get(act, []):
		if int(e["type"]) == 100 and not e["files"].is_empty():
			if ready.call(str(e["files"][0])):
				evs.append(e)
			else:
				push_warning("ECModel %s: GFX %s der Aktion %s nicht nativ, fehlt" % [path.get_file(), str(e["files"][0]), act])
	return EcmHolder.make_ecm(info, late_scene(packed, ready), evs, ecm_sequence(packed, act))

# Grundaktionen einer kombinierten Aktion: Meta action_seq (ecm_importer.gd: nur, wenn sie nicht aus der einen Grundaktion mit
# ihrem Namen besteht), sonst die Aktion selbst mit den Durchläufen aus action_loops
static func ecm_sequence(packed: PackedScene, act: String) -> Dictionary:
	if act == "":
		return {}
	var s = _root_meta(packed, "action_seq", {}).get(act, null)
	if s != null:
		return s
	var n = _root_meta(packed, "action_loops", {}).get(act, [1, 1])
	return {"base": [act], "base_loops": [n], "loops": 1}

static func _root_meta(packed: PackedScene, key: String, def: Variant) -> Variant:
	var st = packed.get_state()
	var want = StringName("metadata/" + key)
	for i in st.get_node_property_count(0):
		if st.get_node_property_name(0, i) == want:
			return st.get_node_property_value(0, i)
	return def

# Steckt in der GFX oder ihren Unter-GFX ein ECModel? In GFX an einem ECModel legt das Original keine an (IsCreatedByGFXECM)
static func has_ecm(manager: Node3D, gfx_path: String, _seen: Dictionary = {}) -> bool:
	var key = gfx_path.replace("\\", "/").to_lower()
	if _seen.has(key):
		return false
	_seen[key] = true
	return manager.model_infos(gfx_path).any(func(i): return bool(i.get("ecm", false))) \
		or Array(manager.sub_paths(gfx_path)).any(func(p): return has_ecm(manager, p, _seen))

# Stufe-1-Textur des Pixel-Shaders eines Modells (S3f Teil 2) wie gfx_parser.gd eps_texture: ShaderTex, bei den Modell-Arten
# ohne ShaderTex die Textur der .sdr (shaders/textures/..., über den Importer hinter models, sonst gfx_sources.gd)
static func _model_shader_tex(ps: Dictionary, textures: Callable, models: Callable) -> Texture2D:
	var raw = str(ps.get("tex", ""))
	var tex: Texture2D = null
	if raw != "":
		tex = textures.call(raw) if textures.is_valid() else Sources.texture(raw)
	var data = {"ShaderFile": str(ps.get("sdr", ""))}
	var sdr = str(data["ShaderFile"]).replace("\\", "/").get_file().to_lower()
	if tex == null and Parser.dissolve_mode(data) >= Parser.EPS_MODEL_ONLY and Parser.EPS_STAGE1_TEX.has(sdr):
		var owner = models.get_object() if models.is_valid() else null
		var rel = str(Parser.EPS_STAGE1_TEX[sdr])
		tex = owner.source_game_texture(rel) if owner != null and owner.has_method("source_game_texture") else Sources.game_texture(rel)
	return tex

# Klänge 170 einer Vorlage (S3a): je Element die gefundenen Dateien, auf den Loop-Schalter des Elements eingestellt
static func _set_sounds(manager: Node3D, gfx_path: String, sounds: Callable) -> void:
	if not manager.has_method("sound_paths"):
		return
	var per: Array = manager.sound_paths(gfx_path)
	if per.is_empty():
		return
	var loops: PackedInt32Array = manager.sound_loops(gfx_path)
	var out = []
	for j in per.size():
		var list = []
		for p in per[j]:
			var s: AudioStream = sounds.call(p) if sounds.is_valid() else Sources.sound(p)
			if s != null:
				list.append(loop_stream(s, j < loops.size() and loops[j] != 0))
		out.append(list)
	manager.set_sounds(gfx_path, out)

# Play(IsLoop) gilt unabhängig von den Import-Einstellungen der Datei (wie gfx_sound_170.gd _stream_for): Kopie mit dem
# passenden Loop-Schalter, je Datei und Schalter einmal
static func loop_stream(stream: AudioStream, loop: bool) -> AudioStream:
	var key = "%d|%s" % [stream.get_instance_id(), loop]
	if _loop_streams.has(key):
		return _loop_streams[key]
	var result = stream
	if stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stream
		if (wav.loop_mode != AudioStreamWAV.LOOP_DISABLED) != loop:
			var copy: AudioStreamWAV = wav.duplicate()
			if loop:
				copy.loop_mode = AudioStreamWAV.LOOP_FORWARD
				copy.loop_begin = 0
				copy.loop_end = int(round(wav.get_length() * wav.mix_rate))
			else:
				copy.loop_mode = AudioStreamWAV.LOOP_DISABLED
			result = copy
	elif "loop" in stream and bool(stream.get("loop")) != loop:
		var copy = stream.duplicate()
		copy.set("loop", loop)
		if "loop_offset" in copy:
			copy.set("loop_offset", 0.0)
		result = copy
	_loop_streams[key] = result
	return result

# GfxPath einer Knoten-GFX alter Importe: Meta gfx_path (CoGfx) bzw. Instanz einer importierten GFX-Szene
# (ECM_Import/gfx/<Pfad>.scn); "" = keine
static func gfx_path_of(n: Node) -> String:
	var p = str(n.get_meta(GFX_PATH_META, ""))
	if p == "" and n.scene_file_path.begins_with(IMPORT_GFX_DIR):
		p = n.scene_file_path.substr(IMPORT_GFX_DIR.length()).get_basename() + ".gfx"
	return p

# Knoten-GFX alter Importe (vor K1) unter root gegen Platzhalter tauschen (Performance-Fahrplan 3, C1d): jede GFX-Wurzel mit
# Pfad, für die native.call(Pfad) true sagt (der Aufrufer bereitet sie dabei vor, attack_fx.gd native) und nicht selbst Teil
# einer anderen GFX (Unter-GFX eines Containers), wird ein fw_gfx_slot.gd mit Name, Lage, Sichtbarkeit, Metas, Besitzer, Tempo
# (Play_Speed), Alpha und Blitz-Endpunkten (GfxParam) der alten; die alte ist danach frei. -> Anzahl getauschter
static func nativize_tree(root: Node, native: Callable) -> int:
	if root == null or not native.is_valid():
		return 0
	var n = 0
	for c in root.find_children("*", "Node3D", true, false):
		if not is_instance_valid(c) or c.get_script() == Slot:
			continue # Teil einer schon getauschten GFX bzw. ein Platzhalter
		var p = gfx_path_of(c)
		var param = c.get_node_or_null(PARAM_NODE)
		var ends = _ends_of(param) if param != null else {}
		if p == "" or (param != null and ends.is_empty()) or _inside_gfx(c, root) or not native.call(p):
			continue
		_swap(c, p, ends)
		n += 1
	return n

# Szene eines ECModels in einer GFX (S3k): ihre Platzhalter startet und beendet der Halter (fw_gfx_ecm.gd, late); die GFX, für die
# native.call(Pfad) false sagt (ECModels in GFX eines ECModels legt das Original nicht an), fallen weg. Ohne GFX dieselbe Szene
static func late_scene(packed: PackedScene, native: Callable) -> PackedScene:
	if gfx_paths_of(packed).is_empty():
		return packed
	var root = packed.instantiate()
	nativize_tree(root, native) # alter Import
	for c in root.find_children("*", "Node3D", true, false):
		if c.get_script() == Slot:
			if native.call(c.gfx_path):
				c.late = true
			else:
				c.get_parent().remove_child(c)
				c.free()
	var out = PackedScene.new()
	var ok = out.pack(root) == OK
	root.free()
	return out if ok else packed

# GfxPath aller GFX einer Szene, jeder einmal (aus ihrem Zustand, ohne zu instanzieren): Platzhalter (Eigenschaft gfx_path),
# in alten Importen die Meta bzw. die Instanzen von GFX-Szenen
static func gfx_paths_of(packed: PackedScene) -> Array:
	return GfxFiles.paths_of(packed).keys()

# Liegt n in einer anderen GFX (Datei-Knoten gfx_data_node.gd bzw. GFX mit Pfad zwischen n und root)?
static func _inside_gfx(n: Node, root: Node) -> bool:
	var p = n.get_parent()
	while p != null and p != root:
		if gfx_path_of(p) != "" or "Play_Speed" in p:
			return true
		p = p.get_parent()
	return false

# Blitz-Endpunkte eines GfxParam-Knotens (ecm_cogfx_param.gd) für den Platzhalter: {"skeleton": Pfad von der GFX aus, "links":
# fw_gfx_slot.gd links}; {} = nicht übertragbar (die GFX bleibt dann Knoten-GFX)
static func _ends_of(param: Node) -> Dictionary:
	if not ("links" in param and "skeleton" in param) or param.links.is_empty():
		return {}
	var sk = param.get_node_or_null(param.skeleton) as Skeleton3D
	if sk == null:
		return {}
	var out = []
	for l in param.links:
		var mesh = param.get_node_or_null(l.get("mesh", NodePath()))
		var data = mesh.get_parent().get("parsed_data") if mesh != null else null
		if typeof(data) != TYPE_DICTIONARY or not LTN_WHICH.has(l.get("uniform", "")):
			return {}
		out.append([str(data.get("Name", "")).strip_edges().hash(), LTN_WHICH[l["uniform"]], str(l.get("bone", ""))])
	return {"skeleton": param.get_parent().get_path_to(sk), "links": out}

static func _swap(old: Node3D, path: String, ends: Dictionary = {}) -> Node3D:
	var s: Node3D = Slot.new()
	s.gfx_path = path
	if not ends.is_empty():
		s.skeleton = ends["skeleton"]
		s.links = ends["links"]
	var sp = old.get("Play_Speed")
	var al = old.get("Alpha")
	s.speed = float(sp) if sp != null else 1.0
	s.alpha = float(al) if al != null else 1.0
	s.transform = old.transform
	s.visible = old.visible
	for m in old.get_meta_list():
		if m != GFX_PATH_META:
			s.set_meta(m, old.get_meta(m))
	var parent = old.get_parent()
	var idx = old.get_index()
	var own = old.owner
	s.name = old.name
	parent.remove_child(old)
	old.free()
	parent.add_child(s)
	parent.move_child(s, idx)
	if own != null:
		s.owner = own
	return s
