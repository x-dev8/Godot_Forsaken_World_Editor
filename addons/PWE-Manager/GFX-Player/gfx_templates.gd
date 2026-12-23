@tool
extends RefCounted

# ====================================================
# Vorlagen für neue Teile einer .gfx (GFX-Player, K3): je Element-Art, CtrlType und PixelShader die Zeilen des Originals in ihrer
# Reihenfolge. Werte: was in den 17.424 GFX am häufigsten steht (gezählt 2026-12-23), Größen und Menge so, dass man sofort etwas
# sieht. "@93" hinter einer Zeile: gibt es erst ab dieser Dateiversion (MOXTVersion), in älteren Dateien fehlt sie auch hier
# ("@<89" nur davor, "@89-95" nur in diesen).
#   element(Art, Version, Name, Dauer[, Datei])  -> Element (Aufbau wie gfx_parser.gd read_model)
#   ctrl(Art, Version)                           -> CtrlType
#   keypoint(Dauer)                              -> Keypoint
#   shader_lines(.sdr)                           -> {"tex", "consts"}: übliche zweite Textur und PSConst
# Nicht dabei sind Arten, die es in den Spieldaten nur ein- bis dreimal gibt und die eigene Dateien brauchen: 122 (Partikel auf
# einem Modell), 220 (Physik), und die dort gar nicht vorkommen (111, 126, 151, 221, 240, 250).
# ====================================================

const COMMON = """GFXELEMENTID: {id}
Name: {name}
SrcBlend: 5
DestBlend: 2
RepeatCount: 1
RepeatDelay: 0
TexFile: {tex}
BindEle:
ZEnable: 1
MatchGrnd: 0
GroundHeight: 0 @57
TexRow: 1
TexCol: 1
TexInterval: 50
Priority: 1
IsDummy: 0 @33
DummyEle: @33
Warp: 0 @33
TileMode: 0 @34
TexSpeed: 0.000000 @34
TexSpeed: 0.000000 @34
UReverse: 0 @41
VReverse: 0 @41
UVExchg: 0 @41
RenderLayer: 0 @45
NoDownSample: 0 @58
ResetLoopEnd: 1 @74
TexAnimMaxTime: 0 @75
PSFileVersion: 1 @95
ShaderFile: @92
ShaderTex: @92
PSConstCount: 0 @92
CanDoFadeOut: 1 @92"""
const DECAL = """Width: 1.000000
Height: 1.000000
RotFromView: 0
GrndNormOnly: 0
NoScale: 0 @37
NoScale: 0 @37
OrgPt: 0.500000 @37
OrgPt: 0.500000 @37
ZOffset: 0.000000 @42
MatchSurface: 0 @55
SurfaceUseParentDir: 0 @87
MaxExtent: 0.750000 @55
YawEffect: 0 @62"""
const PARTICLES = """Quota: -1
ParticleWidth: 0.300000
ParticleHeight: 0.300000
3DParticle: 0
Facing: 0
ScaleNoOff: 0
NoScale: 0 @37
NoScale: 0 @37
OrgPt: 0.500000 @37
OrgPt: 0.500000 @37
IsUseParUV: 0 @73
IsStartOnGrnd: 0 @79
StopEmitWhenFade: 0 @92
InitRandomTexture: 0 @101
EmissionRate: 30.000000
Angle: {angle}
Speed: {speed}
ParAcc: 0.000000
AccDir: 0.000000, 0.000000, -1.000000
Acc: 0.000000
TTL: 1.500000
ColorMin: -1
ColorMax: -1
ScaleMin: 0.500000
ScaleMax: 1.000000
RotMin: 0.000000
RotMax: 6.283185
IsSurface: 0
IsBind: 1
IsDrag: 0 @43
DragPow: 1.000000 @50
ParIniDir: 0.000000, 0.000000, 0.000000 @64
IsUseHSVInterp: 0 @71"""
const LIGHTNING = """BufLen: 256
Amplitude: 2.000000
WaveLen: 1
Persistence: 0.250000
OctaveNum: 5
StartPos: 0.000000, 0.000000, 0.000000
EndPos: 0.000000, 2.000000, 0.000000
Segs: 15
LightNum: 1
WaveLen: 1.000000
Interval: 100
Width: 0.000000
Width: 0.000000
Alpha: 1.000000
Alpha: 1.000000
Width: 0.200000
Alpha: 1.000000
Amplitude: 0.300000
Pos1Enable: 0
Pos2Enable: 0
UseNormal: 0
Normal: 0.000000, 0.000000, 0.000000
Filter: 1 @73"""

# Art: [übliche Textur, eigene Zeilen nach den gemeinsamen, Schlüssel der Datei, ohne die sie nichts zeigt]
const ELEMENTS = {
	100: ["光晕\\通道粒子2.dds", DECAL, ""],
	101: ["光晕\\通道粒子2.dds", DECAL, ""],
	102: ["粒子\\lllll.dds", DECAL, ""],
	110: ["轨迹\\trail012.dds", """OrgPos1: 0.000000, 0.200000, 0.000000
OrgPos2: 0.000000, -0.200000, 0.000000
EnableMat: 0
EnableOrgPos1: 0
EnableOrgPos2: 0
SegLife: 500
Bind: 0
Spline: 0 @87""", ""],
	120: ["光晕\\通道粒子2.dds", PARTICLES, ""],
	121: ["光晕\\通道粒子2.dds", PARTICLES + "\nAreaSize: 0.500000, 0.500000, 0.500000", ""],
	123: ["光晕\\通道粒子2.dds", PARTICLES + "\nAreaSize: 0.500000, 0.500000, 0.500000\nIsAvgGen: 0 @71\nAlphaSeg: 10 @71\nBetaSeg: 10 @71", ""],
	124: ["光晕\\通道粒子2.dds", PARTICLES + "\nAreaSize: 0.500000, 0.500000, 1.000000\nIsAvgGen: 0 @101\nAlphaSeg: 10 @101\nBetaSeg: 10 @101", ""],
	125: ["光晕\\通道粒子2.dds", PARTICLES + """
Radius: 0.000000
IsAvgGen: 0 @71
AvgGenSeg: 0 @71
IsAvgGenSeq: 1 @71
InterpolateMode: 0
TimeSpan: 0
Position: 0.000000, 0.000000, 0.000000
Color: -1
Scale: 1.000000
Direction: 0.000000, 0.000000, 0.000000, 1.000000
Rad_2D: 0.000000
CtrlMethodCount: 1
CtrlType: 110
StartTime: 0.000000
EndTime: -1.000000
CalcDir: 0
Count: 5
Pos: 0.000000, 0.000000, 0.900000
Pos: 0.640000, 0.000000, 0.640000
Pos: 0.900000, 0.000000, 0.000000
Pos: 0.640000, 0.000000, -0.640000
Pos: 0.000000, 0.000000, -0.900000""", ""],
	130: ["", """LightType: 1
Diffuse: -1
Specular: -16777216
Ambient: -16777216
Position: 0.000000, 0.000000, 0.000000
Direction: 0.000000, 0.000000, 1.000000
Range: 10.000000
FallOff: 0.000000
Attenuation0: 1.000000
Attenuation0: 1.000000
Attenuation0: 1.000000
Theta: 0.000000
Phi: 0.000000""", ""],
	140: ["圆环光\\circle007.dds", """Radius: 1.000000
Height: 1.000000
Pitch: 0.000000
Sects: 0
NoRadScale: 0
NoHeiScale: 0
OrgAtCenter: 1""", ""],
	150: ["闪电\\ligbolt11.dds", LIGHTNING, ""],
	152: ["轨迹\\trail009.dds", LIGHTNING + """
isappend: 1
renderside: 0
istaildisappear: 1
vertslife: 1000
tailfadeout: 0""", ""],
	160: ["", """ModelPath: {file}
ModelActName:
Loops: -1
AlphaCmp: 0
WriteZ: 1
Use3DCam: 0 @77
FacingDir: 0 @101""", "ModelPath"],
	170: ["", """PathNum: 1 @89
Path: {file}
SoundVer: 1 @<89
SoundVer: 2 @89-100
SoundVer: 5 @101
Force2D: 0
IsLoop: 0
Volume: 100 @<89
VolMin: 100 @89
VolMax: 100 @89
AbsoluteVolume: 0 @101
PitchMin: 0.000000 @89
PitchMax: 0.000000 @89
MinDist: 5.000000
MaxDist: 25.000000
FixSpeed: 0 @101
SilentHeader: 0 @101
Path: @96
UseCustom: 1 @96
MinDist: 1.000000 @96
MaxDist: 100.000000 @96""", "Path"],
	180: ["闪电\\BlurLightning.dds", """Pos: 0.100000, 0.000000, 0.000000
Pos: -0.100000, 0.000000, 0.000000
SegLife: 500
Amp: 0.030000
Amp: 0.060000
Bind: 0
EnableMat: 0
EnablePos: 0
EnablePos: 0""", ""],
	190: ["放射光\\lightnew014.dds", "Coeff: 1.000000\nheight: 0.300000", ""],
	200: ["", """GfxPath: {file}
OutColor: 0
LoopFlag: 0 @56
PlaySpeed: 1.000000 @78
DummyUseGScale: 0 @95""", "GfxPath"],
	210: ["纹理\\棉网省_td.dds", "{grid}", ""],
	211: ["烟火\\云团03.dds", "{grid}", ""],
	230: ["", """ECMPath: {file}
ECMActName:
LDType: 0
UsrCmd:""", "ECMPath"],
}
const GRID_END = """fGridSize: 0.500000
fZOffset: 0.000000
keyNumber: 0 @101
AffByScl: 0 @101
RotFromView: 0 @101
fOffsetHeight: 0.100000 @101"""
const PARTICLE_IDS = [120, 121, 123, 124, 125]
const SPREAD = {120: ["3.141593", "1.000000"]} # Punkt: ohne Streuung lägen alle Partikel übereinander

const CTRLS = {
	100: "Dir: 0.000000, 1.000000, 0.000000\nVel: 1.000000\nAcc: 0.000000",
	101: "Vel: 3.141593\nAcc: 0.000000",
	102: "Pos: 0.000000, 0.000000, 0.000000\nAxis: 0.000000, 1.000000, 0.000000\nVel: 3.141593\nAcc: 0.000000",
	103: "Pos: 0.000000, 0.000000, 0.000000\nAxis: 0.000000, 1.000000, 0.000000\nVel: 3.141593\nAcc: 0.000000",
	104: "Pos: 0.000000, 0.000000, 0.000000\nVel: -1.000000\nAcc: 0.000000",
	105: "ColorDelta: 0, 0, 0, -255",
	106: "ScaleChage: 1.000000, 0.010000, 9999.000000",
	107: "BufLen: 256\nAmplitude: 200.000000\nWaveLen: 100\nPersistence: 0.250000\nOctaveNum: 5\nBaseColor: -1",
	108: "Color: 16777215\nCount: 3\nColor: -1\nTimeSpan: 300.000000\nColor: -1\nTimeSpan: 500.000000\nColor: 16777215\nTimeSpan: 500.000000\nAlphaOnly: 0 @87",
	109: "BufLen: 256\nAmplitude: 0.500000\nWaveLen: 1\nPersistence: 0.250000\nOctaveNum: 5",
	110: "CalcDir: 0\nCount: 3\nPos: 0.000000, 0.000000, 0.000000\nPos: 0.000000, 0.500000, 0.000000\nPos: 0.000000, 1.000000, 0.000000",
	111: "Scale: 1.000000\nCount: 2\nScale: 2.000000\nTimeSpan: 300.000000\nScale: 1.000000\nTimeSpan: 500.000000",
}
# Wo welcher CtrlType wirkt (Übersetzer der Laufzeit und Vorkommen in den Spieldaten)
const AT_KEYPOINT = [100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 110, 111]
const AT_KEYPOINT_ID = {130: [105, 107, 108, 109], 170: [], 230: [105, 106]}
const AT_PARTICLES = [100, 101, 102, 103, 104, 105, 106, 107, 108, 109, 111]
# Stufen in einem CtrlType: Zeilen je Stufe nach "Count"; Vorderste Zeile davor ist der Anfangswert
const STAGES = {108: ["Color", "TimeSpan"], 111: ["Scale", "TimeSpan"], 110: ["Pos"]}
const STAGE_MIN = {108: 1, 111: 1, 110: 3}
const STAGE_MAX = {108: 5, 111: 5, 110: 64} # mehr Stufen rechnet die Laufzeit nicht

# Kamerawackeln: diese Zeilen stehen nur bei ShakeCam 1 im Kopf, gleich danach
const SHAKE = """CtrlType: 112
StartTime: 0.000000
EndTime: 0.300000
BufLen: 256
Amplitude: 0.300000
WaveLen: 1
Persistence: 0.250000
OctaveNum: 5
ShakePeriod: 0
ShakeByDistance: 1
ShakeCamBlur: 0.000000, 0
ShakeCamPixOff: 0.000000"""

const SHADER_NAMES = {
	"溶解.sdr": "Auflösen", "溶解2.sdr": "Auflösen 2", "溶解边缘半透.sdr": "Auflösen, Rand halb durchsichtig",
	"溶解边缘颜色.sdr": "Auflösen, Rand farbig", "燃烧.sdr": "Brennen", "流动.sdr": "Fließen", "流动叠加.sdr": "Fließen addiert",
	"魔殿流沙.sdr": "Nur das Muster (Modelle)", "高光.sdr": "Glanz (Modelle)", "StreamLight.sdr": "Wandernder Glanz (Modelle)",
	"波光.sdr": "Wasserglanz (Modelle)", "137.sdr": "Wasserfall (Modelle)", "Fur.sdr": "Fell (Modelle)", "Fur2.sdr": "Fell 2 (Modelle)",
}
const MODEL_SHADERS = ["魔殿流沙.sdr", "高光.sdr", "StreamLight.sdr", "波光.sdr", "137.sdr", "Fur.sdr", "Fur2.sdr"]
const SHADER_HINTS = {
	"溶解.sdr": "Wo das Muster (zweite Textur) dunkler ist als c0, verschwindet das Element: c0 von 0 auf 1 löst es auf",
	"溶解2.sdr": "Wie Auflösen",
	"溶解边缘半透.sdr": "Wie Auflösen, mit weichem Rand (Breite c1)",
	"溶解边缘颜色.sdr": "Wie Auflösen, der Rand (Breite c1) bekommt die Farbe c2",
	"燃烧.sdr": "Wie Auflösen, der Rand (Breite c1) glüht rot mit der Farbe c2",
	"流动.sdr": "Das Muster fließt durch die Textur, c1 mischt es dazu. Rot und Grün der Textur verschieben es: bei einer einfarbigen Textur ist davon nichts zu sehen",
	"流动叠加.sdr": "Zählt das Muster mal c1 zur Textur dazu (auf Weiß nicht zu sehen)",
	"魔殿流沙.sdr": "Zeichnet das Modell mit dem Muster als Spiegelung statt mit seiner Textur",
	"高光.sdr": "Glanz auf dem Modell", "137.sdr": "Glanz auf dem Modell mit dem Muster", "波光.sdr": "Wasserglanz auf dem Modell",
	"StreamLight.sdr": "Ein Glanz wandert über das Modell (c0, c1), Farbe c3",
	"Fur.sdr": "Fell: Muster als Spiegelung über der Textur", "Fur2.sdr": "Fell: Muster als Spiegelung über der Textur",
}
const FADE = [["0", "1", [[500, "0.200000, 0.200000, 0.200000, 0.000000"], [700, "1.000000, 1.000000, 1.000000, 0.000000"]]]]
const FLOW = [["0", "-1", [[1000, "0.200000, 0.200000, 0.200000, 0.000000"], [1000, "0.500000, 0.500000, 0.500000, 0.000000"],
	[1000, "0.200000, 0.200000, 0.200000, 0.000000"], [1000, "0.000000, 0.000000, 0.000000, 0.000000"]]], ["1", "1", [], "1.000000, 0.000000, 0.000000, 0.000000"]]
const FUR = [["0", "-1", [[2000, "0.000000, 0.000000, 1.000000, 0.000000"]], "0.000000, 0.000000, 1.000000, 0.000000"],
	["1", "1", [[0, "0.000000, 0.000000, 0.000000, 0.000000"]], "1.000000, 0.000000, 0.000000, 0.000000"]]
# .sdr: [zweite Textur, PSConst als [Platz, Durchläufe, Ziele [ms, Wert], Startwert]]
const SHADERS = {
	"溶解.sdr": ["纹理\\newmap229.dds", FADE], "溶解2.sdr": ["纹理\\四方连续火.dds", [["0", "1", [[800, "1.000000, 0.000000, 0.000000, 0.000000"]]],
		["1", "1", [[200, "0.400000, 0.000000, 0.000000, 0.000000"], [300, "0.300000, 0.000000, 0.000000, 0.000000"]]]]],
	"溶解边缘半透.sdr": ["纹理\\pattern032.dds", FADE],
	"溶解边缘颜色.sdr": ["纹理\\血花2.dds", [["0", "1", [[800, "1.000000, 0.000000, 0.000000, 0.000000"]]],
		["1", "1", [], "1.000000, 0.000000, 0.000000, 0.000000"], ["2", "1", [], "1.000000, 0.200000, 0.000000, 0.000000"]]],
	"燃烧.sdr": ["纹理\\newmap229.dds", FADE + [["1", "1", [], "0.200000, 0.000000, 0.000000, 0.000000"], ["2", "1", [], "1.000000, 0.500000, 0.000000, 0.000000"]]],
	"流动.sdr": ["纹理\\newmap228.dds", FLOW], "流动叠加.sdr": ["纹理\\pattern0012345687456566.dds", FLOW], "魔殿流沙.sdr": ["物体\\紫色水晶.dds", FLOW],
	"高光.sdr": ["", []], "137.sdr": ["纹理\\纹理03.dds", []],
	"StreamLight.sdr": ["", [["0", "0", [[2000, "-1.000000, 0.000000, 0.000000, 0.000000"], [2000, "1.000000, 0.000000, 0.000000, 0.000000"]]],
		["1", "100", [[4000, "1.000000, 0.000000, 0.000000, 0.000000"]]]]],
	"波光.sdr": ["纹理\\320纹理.dds", [["0", "1", [[500, "1.000000, 0.000000, 0.000000, 0.000000"]]],
		["1", "-1", [[300, "0.200000, 0.000000, 0.000000, 0.000000"]]], ["2", "1", [], "0.400000, 0.400000, 1.000000, 0.000000"]]],
	"Fur.sdr": ["图案\\newmap9911.dds", FUR], "Fur2.sdr": ["图案\\newmap99.dds", FUR],
}
const ZERO4 = "0.000000, 0.000000, 0.000000, 0.000000"


static func line(k: String, v: String) -> Dictionary:
	return {"k": k, "v": v}

# Text mit "Schlüssel: Wert @Version" -> Zeilen, die es in dieser Dateiversion gibt
static func lines_of(text: String, version: int) -> Array:
	var out = []
	for l in text.split("\n"):
		var at = l.rfind(" @")
		if at >= 0:
			var when = l.substr(at + 2)
			if when.begins_with("<"):
				if version >= when.to_int():
					continue
			elif version < when.get_slice("-", 0).to_int() or ("-" in when and version > when.get_slice("-", 1).to_int()):
				continue
			l = l.substr(0, at)
		if ":" in l:
			out.append(line(l.get_slice(":", 0), l.substr(l.find(":") + 1).strip_edges()))
		else:
			out.append(line("", l))
	return out

static func ids() -> Array:
	return ELEMENTS.keys()

# Schlüssel der Datei, die eine Art braucht ("" = keine)
static func file_key(id: int) -> String:
	return ELEMENTS[id][2]

static func element(id: int, version: int, name: String, span_ms: int, file: String = "") -> Dictionary:
	var t: Array = ELEMENTS[id]
	var spread: Array = SPREAD.get(id, ["0.000000", "0.000000"])
	var own: String = t[1].replace("{grid}", _grid(id)).replace("{angle}", spread[0]).replace("{speed}", spread[1]).replace("{file}", file)
	var lines = lines_of(COMMON.replace("{id}", str(id)).replace("{name}", name).replace("{tex}", t[0]) + "\n" + own, version)
	var out = []
	for l in lines:
		out.append(l)
		if l["k"] == "PSConstCount":
			out.append({"block": "ps", "items": []})
	if id == 125: # die Kurve steht als CtrlType ohne Keypoint mitten im Element
		out = _curve(out)
	if id in PARTICLE_IDS:
		out.append(line("AffectorCount", "0"))
		out.append({"block": "affectors", "items": []})
	out.append(line("StartTime", "0"))
	out.append(line("KEYPOINTCOUNT", "1"))
	out.append({"block": "keypoints", "items": [keypoint(span_ms)]})
	return {"id": id, "name": name, "lines": out}

static func _curve(lines: Array) -> Array:
	var out = []
	var c = null
	for l in lines:
		if l.get("k", "") == "CtrlType":
			c = {"type": 110, "lines": []}
			out.append({"block": "ctrls", "items": [c]})
		if c == null:
			out.append(l)
		else:
			c["lines"].append(l)
	return out

# Ebenes Gitter aus 4 x 4 Punkten: 210 liegt, 211 steht zur Kamera
static func _grid(id: int) -> String:
	var out = PackedStringArray(["wNumber: 4", "hNumber: 4"])
	for j in 4:
		for i in 4:
			var x = (i - 1.5) * 0.5
			var y = (1.5 - j) * 0.5
			out.append("%f %f %f" % ([x, 0.0, y] if id == 210 else [x, y, 0.0]))
			out.append("dwColor: ffffffff")
	out.append(GRID_END)
	return "\n".join(out)

static func keypoint(span_ms: int) -> Dictionary:
	return {"lines": [line("InterpolateMode", "0"), line("TimeSpan", str(span_ms)), line("Position", "0.000000, 0.000000, 0.000000"),
		line("Color", "-1"), line("Scale", "1.000000"), line("Direction", "0.000000, 0.000000, 0.000000, 1.000000"), line("Rad_2D", "0.000000"),
		line("CtrlMethodCount", "0")], "ctrls": []}

static func ctrl(type: int, version: int) -> Dictionary:
	return {"type": type, "lines": lines_of("CtrlType: %d\nStartTime: 0.000000\nEndTime: -1.000000\n%s" % [type, CTRLS[type]], version)}

# CtrlTypes für die Liste "hinzufügen"
static func ctrls_for(id: int, particles: bool) -> Array:
	return AT_PARTICLES if particles else AT_KEYPOINT_ID.get(id, AT_KEYPOINT)

static func shake_lines() -> Array:
	return lines_of(SHAKE, 101)

static func ps_const(slot: String, loops: String = "1", targets: Array = [], start: String = ZERO4) -> Dictionary:
	return {"lines": [line("PSConstIndex", slot), line("PSConstValue", start), line("PSLoopCount", loops), line("PSTargetCount", str(targets.size()))],
		"targets": targets.map(func(t): return ps_target(int(t[0]), t[1]))}

static func ps_target(ms: int, value: String) -> Dictionary:
	return {"lines": [line("PSInterval", str(ms)), line("PSConstValue", value)]}

static func shader_lines(sdr: String) -> Dictionary:
	var s: Array = SHADERS.get(sdr, ["", []])
	return {"tex": s[0], "consts": s[1].map(func(c): return ps_const(c[0], c[1], c[2], c[3] if c.size() > 3 else ZERO4))}
