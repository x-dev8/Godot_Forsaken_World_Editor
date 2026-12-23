extends SceneTree

# ====================================================
# Test der nativen Laufzeit (Performance-Fahrplan 3, N1: Rust / gdext, addons/PWE-Manager/Runtime), ohne Server:
#   godot --headless --path <Projekt> -s res://game/tests/native_test.gd
# Die Erweiterung ist geladen (Klasse FwGfxRuntime, Version), Daten kommen an (Summe eines PackedFloat32Array), und dieselbe
# Partikel-Rechnung ergibt in Rust und GDScript dieselbe Prüfsumme - mit Zeitvergleich (Rust muss schneller sein).
# N2 (Durchstich): der Übersetzer nimmt die GFX des Bildvergleichs (native_compare.gd GFX_LIST) an und lehnt eine Partikel-GFX
# mit Grund ab; Zählung über alle Fertigkeits-GFX (Data/skill_gfx.json), wie viele schon ganz nativ gehen; der Abspieler
# (FwGfxPlayer) lädt ein Kompilat und rechnet Ecken auch ohne Fenster.
# E1 (verlustfreies Modell): für alle Fertigkeits-GFX ergibt das Modell (gfx_parser.gd read_model) Zeile für Zeile den Text
# der Datei, und der GDScript-Leser, nach dem die Knoten-GFX gebaut werden (_parse_full_gfx_file_chunked), sieht dieselben
# Elemente, Keypoints, CtrlMethods, Affektoren und Werte.
# E2 (Schreiber): Modell -> Text (gfx_parser.gd write_model) gibt für alle Fertigkeits-GFX den Dateitext zurück; dasselbe über
# das Dokument der Leiste GFX-Player (GFX-Player/gfx_doc.gd) ohne Änderung; Änderungen (Kopf, Element, Keypoint, CtrlMethod)
# landen genau in ihren Zeilen; eine gespeicherte Fassung in res://GFX_Edit überlagert das Original
# (gfx_sources.gd gfx_file, Übersetzer, Pfad der umgewandelten Szene) und wird danach wieder entfernt.
# X1 (Paket): build_pack nimmt die nativen GFX auf und nennt die übrigen mit Grund; FwGfxPack findet sie per Pfad (Groß / klein,
# \ /), der Abspieler lädt aus dem Paket; eine andere Formatversion wird mit Meldung abgelehnt, eine andere Prüfsumme des
# Übersetzers geladen, aber gemeldet.
# X2 (Leiste EXPORT, Schritt GFX-Pakete, Export/client_gfx.gd build): je Gruppe ein Paket mit den nativen GFX, die übrigen mit
# gezählten Gründen, fehlende gemeldet; der Stempel des Schritts ändert sich mit einer Fassung in GFX_Edit und ist danach
# wieder der alte; fw_gfx.gd open_group meldet ein fehlendes Paket mit Grund.
# C1a (Effekt-Manager FwGfxManager): Vorlage vorbereiten, Vorrat (zweites Abspielen ohne neues Netz; C3: Bündel je Material,
# reserve sichert Platz, alle Instanzen in so vielen Zeichenaufrufen wie Bündel), alter Griff
# ungültig nach Wiederverwendung des Platzes, einmal abgespielt endet, Bindung an Knoten und Knochen folgt, Knoten weg ->
# Ende, Ausblenden bleibt stehen und endet, Lebensdauer mit und ohne Ausblenden. C1c: Länge eines Durchlaufs wie die
# Knoten-GFX, unsichtbarer gebundener Knoten -> nicht gezeichnet (Zeit läuft weiter). C1d: ein Platzhalter
# spielt im Baum, endet ausgehängt; Szenen mit Platzhaltern.
# G8a (Karten-Effekte ganz nativ): Warp-Elemente und Kamerawackeln ohne Dauer übersetzt; Lichter 130 (Kerzenflamme mit Farb-
# und Scale-Rauschen) gleichen dem Knoten-Licht (gfx_light_130.gd) zu 200 Zeiten in an / aus, Farbe, Energie und Ort; der
# Manager legt je Instanz ein RenderingServer-Licht an, nimmt es beim Ende in seinen Vorrat zurück und schaltet es mit einem
# unsichtbaren gebundenen Knoten aus.
# G7 (ungebundene Partikel): die roten Augen (眼光红_上升, Partikel 123 mit IsBind 0) laufen nativ; an einem Knoten, der sich
# 2 s mit 2 m/s bewegt, bleiben ihre Partikel in der Welt zurück (Lage-Geschichte des Managers), an einem stehenden nicht;
# GFX ohne ungebundene Partikel führen keine Geschichte.
# Container 200: für vier GFX mit Containern (verschachtelt, CtrlMethods, PlaySpeed, LoopFlag) stimmen Sichtbarkeit, Lage, Zeit
# und Alpha jeder Unter-GFX (Kind-Instanz des Managers) zu 120 Zeiten mit dem Knoten-Container (gfx_container_200.gd) überein;
# GFX, deren Unter-GFX nicht nativ ist, nimmt der Paketbau nicht auf (fehlt sie in den Spieldaten, schon - S3e); Ende der
# Eltern-Instanz beendet die Kinder.
# DummyEle: für vier GFX stimmen Sichtbarkeit, Lage, Zeit und Alpha jeder Kopie (Kind-Instanz je Pool-Platz) zu 60 Zeiten mit
# der Rechnung des Knoten-Treibers (gfx_dummy_particles.gd, Partikel aus gfx_particle_eval.gd) überein.
# Bänder 110: eine Klingen-Spur (Bind 0) an einem bewegten Knoten bleibt über SegLife in der Welt zurück, an einem stehenden
# nicht; Warp-Bänder nativ (S3j). S3g: Bänder auf Pfaden wie das Original - der neueste Querschnitt
# liegt dort und zeigt dorthin, wo die Keypoint-Rechnung der Knoten (gfx_keypoint_eval.gd) ihn hinsetzt.
# G3 (Partikel im Shader): das Lagerfeuer 20 Mal über den Manager - ein GPU-Bündel je Partikel-Material, Plätze = Summe der
# Pools der aktiven Emitter, jedes Programm einmal in der Programm-Textur; mit gpu_particles aus wieder auf dem Prozessor.
# S3a (Performance-Fahrplan 4): Kopf-Schalter und Klänge nativ - FaceToViewer und NoChangeDir an einem gedrehten Knoten
# ergeben dieselbe Lage wie der Knoten-Kopf (gfx_data_node.gd tick) bei wandernder Kamera, FadeByDist dasselbe Alpha nach
# Abstand; ShakeCam wackelt die Kamera nur in seiner Zeit und gibt sie danach genau zurück; der Klang 170 startet wie der
# Knoten-Treiber (gfx_sound_170.gd, Wiederholung je Zeit), mit der Datei am Ort der GFX, endet mit dem Element und gibt
# seinen Spieler in den Vorrat zurück; Loop-Kopie einer Datei.
# S3b: Kurven-Partikel 125 - die Kurve des Übersetzers (FwGfxRuntime.curve_path) gleicht gfx_curve_path.gd gen_path für jedes
# 125-Element aller Fertigkeits-GFX; Beispiele mit Radius, gleichmäßigen Schritten und ungebundenen Partikeln übersetzt und im
# Manager mit lebenden Partikeln (Bildvergleich mit den Knoten: native_compare.gd).
# Warp wie das Original (gfx_parser.gd warp_fragment): Treibwind-Partikel (2D) mit Bildschirm-Warp, Meditation (3D-Partikel)
# und Decal 100 mit 3D-Warp, Decal 101 auf dem Bildschirm, Ring und Blitze mit "Warp: 1" normal - nativ (element_info);
# Warp-Shader ohne Nebel; die Textur normalmap\气连续03.dds (5 von 10 Mipmap-Stufen)
# lädt, das fallende Wasser des Wolfsbrunnens ist mit strengen Texturen nativ.
# Zaubern (attack_fx.gd launch / resolve, 2026-12-22): Naturwut und Segen des Lebens mit den Zeiten des Servers, mit und
# ohne Laufzeit - der Effekt am Ziel läuft je Zaubern nur einmal, die beiden Zahlen der Naturwut kommen mit ihren Blitzen, der Tod
# des Ziels nicht vorher; ein abgebrochenes und ein wiederholtes Zaubern halten nichts zurück.
# S3h - S3k (die letzten Element-Arten, seitdem ist jede GFX der Spieldaten nativ): Kopien von Modellen und Ringen an Partikeln;
# ECModel 230 - Folge der Grundaktionen mit ihren Durchläufen, dauerhafte GFX (CoGfx) am Modell und Ereignisse der Aktion laufen als
# Instanzen des Managers, enden mit der GFX und beginnen beim nächsten Abspielen neu; Blitz-Endpunkte an Haken; das Modell lädt auch
# ohne Spieldaten (umgewandelte Szene). Werte aus anderen Dateien im Paketbau (RefPoint 122, PhysParams 220). Fehlt eine Textur in
# den Spieldaten, läuft die GFX trotzdem nativ (weiß mal Farbe wie im Original); lädt eine vorhandene nicht, bleibt sie Knoten-GFX.
# Blitze an Knochen (GfxParam einer CoGfx, 18 Modelle): am Drachen 黑龙王boss als GPU-Figur (ihr Skelett steht still) liegen beide
# Enden jedes Blitzes auf ihren Haken der laufenden Aktion wie bei Godots AnimationPlayer, als Platzhalter und als Knoten-GFX.
# Vergleichswerte der Knoten-GFX (K4, 2026-12-23): was die Knoten zu denselben Zeiten rechneten (Licht, Container, Kopien, Kopf-
# Schalter, Klang, Modelle, Keypoints, Länge) liegt in REF_FILE und wird mit _want geholt; geschrieben hat es nodes/node_values.gd
# (seit K5 gibt es die Knoten nicht mehr). Hat sich der Text einer GFX geändert, entfällt ihr Vergleich mit einem Hinweis.
# Aufrufe über ClassDB: fehlt die Erweiterung, meldet der Test das, statt am Klassennamen zu scheitern.
# Ende: "NATIV-TEST OK" (Exit 0) oder "NATIV-TEST FEHLER" (Exit 1).
# ====================================================

const CLASS = "FwGfxRuntime"
const FwGfx = preload("res://addons/PWE-Manager/Runtime/fw_gfx.gd")
const Sources = preload("res://addons/PWE-Manager/GFX/gfx_sources.gd")
const Parser = preload("res://addons/PWE-Manager/GFX/gfx_parser.gd")
const COMPARE = preload("native_compare.gd")
const OLD_GFX = preload("old_import/gfx_data_node.gd")
const GfxDoc = preload("res://addons/PWE-Manager/GFX-Player/gfx_doc.gd")
const REF_FILE = "res://game/tests/reference/values.bin" # {Schlüssel: {text, values}}, var_to_bytes mit Zstd
const GfxPacks = preload("res://addons/PWE-Manager/Export/client_gfx.gd")
const PACK_TEST_DIR = "user://native_test/gfx_pakete"
const MISSING_GFX = "gibt/es/nicht.gfx"
const SKILL_GFX = "res://addons/PWE-Manager/Data/skill_gfx.json"
# Seit S3k sind alle GFX der Spieldaten nativ: für die Tests des Wegs "nicht nativ" bekommt diese hier für die Dauer des Tests eine
# Fassung in GFX_Edit mit einer Element-Art, die es dort nicht gibt (151)
const NOT_NATIVE = "人物/武器效果/普通_人类女牧师权杖07_00亮.gfx"
const FIRST_SUFFIX = ["Vec", "TexSpeed", "NoScale", "OrgPt", "GridVector"] # gfx_parser.gd: schon das erste Vorkommen mit _1
const BENCH_COUNT = 2000
const BENCH_STEPS = 300
const RESERVE_N = 40 # Instanzen, für die reserve() im Manager-Test Platz schafft
const LIGHT_STEPS = 200
const LIGHT_STEP_MS = 37.3
const LIGHT_GFX = "场景/火/蜡烛火苗.gfx" # G8a: Kerzenflamme der Städte, Licht mit 107 / 109
const WARP_GFX = "场景/火/篝火.gfx" # G8a: Lagerfeuer, Partikel 121 mit Warp
const SHAKE_GFX = "场景/点光源/窗户框子光.gfx" # G8a: Fensterlicht, ShakeCam mit EndTime 0
const UNBOUND_GFX = "怪物/通用/眼光红_上升.gfx" # G7: rote Augen der Monster, 2 x Partikel 123 mit IsBind 0, TTL 2 s
# Container 200: verschachtelt (4 Ebenen), Keypoints mit CtrlMethods, PlaySpeed 1,5 / 1,6 bei 20 Containern, LoopFlag endlos
const CONTAINER_GFX = ["人物/技能/牧师/神族_冷若冰霜大冰块整体运动3.gfx", "人物/通用/精灵双人舞光束组_血魔.gfx",
	"场景/神魔场景特效/新主城水喷水组.gfx", "怪物/通用/火龙间隙喷火组.gfx"]
# DummyEle: Kopien an den Partikeln (Facing, gebunden, ungebunden)
const DUMMY_GFX = ["怪物/怪物身上效果/npc牧琳风舞蝴蝶.gfx", "怪物/怪物身上效果/npc精灵新手村祭祀师.gfx",
	"人物/技能/牧师/冰封世界吟唱手上效果.gfx", "怪物/通用/睡觉z.gfx"]
# Kopien im Shader (G5) -> die Unter-GFX braucht daneben noch Kind-Instanzen
const SHADER_COPY_GFX = {"怪物/怪物身上效果/噩梦精华.gfx": false, "策划联入/魔法盾.gfx": true, "场景/自然/沙坑.gfx": false}
const RIBBON_GFX = "怪物/怪物身上效果/npc威尼斯卫兵刀光1.gfx" # Band 110: Klingen-Spur (Bind 0, SegLife 500, ohne eigene Bewegung)
const WARP_LTN_GFX = "人物/飞行/狼人_败坏之攫_锁链.gfx" # 2 Blitze 150 mit "Warp: 1" - im Original ohne Warp (normal gezeichnet)
# Warp wie das Original (2026-12-22): Treibwind / alle Tempo-Buffs (2D-Partikel: Bildschirm-Warp), Magische Meditation (3D-Partikel
# 124), Decal 101 (Bildschirm), Decal 100 (3D, Alpha * 0,5), Ring 140 mit "Warp: 1" (normal), fallendes Wasser am Wolfsbrunnen
# (Textur normalmap\气连续03.dds mit unvollständiger Mipmap-Kette)
const SPEED_GFX = "策划联入/加速.gfx"
const MEDITATION_GFX = "人物/技能/法师/冥想_圣经.gfx"
const WARP_101_GFX = "人物/击中/刺客_闷棍击中子效果1.gfx"
const WARP_100_GFX = "场景/神魔场景特效/狼族顶光.gfx"
const WARP_RING_GFX = "人物/通用/狼人恶魔双人舞蹈_地面光束.gfx"
const FALL_GFX = "场景/水/下落的水2.gfx"
const FALL_TEX = "normalmap\\气连续03.dds"
# S3a: FaceToViewer + Klang, NoChangeDir + Klang, FadeByDist (0 .. 250 m), ShakeCam (Rauschen, 0 - 0,2 s) + Klang
const FACE_GFX = "人物/击中/巨人_重击.gfx"
const NODIR_GFX = "人物/击中/圣光护甲击中.gfx"
const FADE_GFX = "人物/技能/巨人/岩灵疾走.gfx"
const SHAKE_ON_GFX = "人物/击中/神族血魔_魔击_击中.gfx"
# S3b: Kurven-Partikel 125 - gleichmäßige Schritte, Radius, zufällige Stufen + Radius, Radius mit Oberfläche, ungebunden
# Modelle 160 (S3d): Waffe mit Aktion in Schleife (AlphaCmp) - Halter des Managers gegen den Modell-Treiber der Knoten
const MODEL_GFX = "怪物/技能/女战神跳跃起武器.gfx"
# S3g Teil 2: Decals auf Pfaden - 100 ohne / mit CalcDir, 102 mit Bahn 102 vor dem Pfad, 101 mit Bahn 102 hinter dem Pfad
const PATH_DECAL_GFX = ["怪物/击中/噩梦击中子.gfx", "人物/击中/断罪_炼狱火雨_下落.gfx", "程序联入/指向标子效果.gfx", "程序联入/问号.gfx"]
# S3g Bänder: Bänder auf Pfaden - Bind 0 ohne CalcDir, CalcDir (zwei GFX), Drehung 101, viele Bänder je GFX
const PATH_RIBBON_GFX = ["人物/击中/封魔射击击中子效果.gfx", "人物/技能/诗人/诗人_水纹回旋曲_定点旋转.gfx",
	"人物/技能/牧师/天赐盛宴_法阵_轨迹子效果.gfx", "人物/技能/诗人/诗人_音之灵_精灵脚底花朵子效果.gfx",
	"人物/技能/血魔/血魔_影波动_轨迹子效果.gfx"]
# Bänder 110 ohne Pfad: Bahnen, Stufen 108 / 111, mehrere und endlose Keypoints (TimeSpan -1)
const TRAIL_GFX = ["人物/技能/牧师/天堂之光_轨迹a.gfx", "策划联入/眩晕.gfx", "人物/技能/诗人/诗人_光痕幻想曲地面子效果2.gfx",
	"怪物/怪物身上效果/法师技能导师骷髅.gfx", "场景/魔法/魔法阵子效果.gfx", "人物/技能/牧师/愈合_吟唱子效果.gfx",
	"人物/武器效果/怪物_人类女战士巨剑怪物_03_光.gfx"]
const CURVE_GFX = ["人物/技能/刺客/刺客奇袭_第3次攻击击打出的效果.gfx", "人物/技能/战士/战士_拦截_刀锋.gfx",
	"怪物/技能/毁灭战神_技能攻击4_刀光02.gfx", "怪物/技能/npc露西技能攻击1_刀光.gfx", "人物/技能/刺客/刺客_终结技_二段刀光火.gfx"]

# Zaubern: Aktion -> Angriffspunkt (Menschen-ECM) und .att
const AttackFx = preload("res://game/client/attack_fx.gd")
# (Test_Schlag: ein Punkt bei 300 ms ohne Flug - der 2. Treffer kommt dort vor der Landung des ersten)
const CAST_POINTS = {"Test_Schlag": [[300, "人物\\圣光祝福.att"]], "法师_雷鸣术": [[350, "人物\\法师_雷鸣术.att"]], "牧师_圣光祝福": [[200, "人物\\圣光祝福.att"]]}
const WRATH_GFX = "人物\\击中\\雷鸣术_击中.gfx"
const CAST_HITCH = 700 # ms: künstliches langes Bild im Zauber-Test
const WRATH_BOLTS = [2087.5, 2487.5] # ms ab dem Start der GFX: Unter-GFX bei 2050 / 2450, ihre Blitze ab 75 ms mit Tempo 2

var checks = 0
var failures = 0


func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var loaded = ClassDB.class_exists(CLASS)
	var version = str(ClassDB.class_call_static(CLASS, "version")) if loaded else ""
	_check("Erweiterung geladen: Klasse %s %s, Version '%s'" % [CLASS, str(loaded), version], loaded and version.begins_with("fw_gfx "))
	if loaded:
		var values = PackedFloat32Array([1.5, 2.25, -0.75, 100.0])
		var sum = float(ClassDB.class_call_static(CLASS, "sum_f32", values))
		_check("Daten Godot -> Rust: Summe %.2f (erwartet 103.00)" % sum, is_equal_approx(sum, 103.0))
		var t0 = Time.get_ticks_usec()
		var native = float(ClassDB.class_call_static(CLASS, "bench_particles", BENCH_COUNT, BENCH_STEPS))
		var t_native = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()
		var script = bench_particles(BENCH_COUNT, BENCH_STEPS)
		var t_script = Time.get_ticks_usec() - t0
		_check("Partikel %d x %d Schritte: Rust %.3f ms, GDScript %.1f ms (%.0fx), Prüfsumme %.6f / %.6f" % [BENCH_COUNT, BENCH_STEPS,
			t_native / 1000.0, t_script / 1000.0, float(t_script) / maxf(1.0, t_native), native, script],
			absf(native - script) <= 1e-9 * maxf(1.0, absf(script)) and t_native < t_script)
		_make_not_native()
		_check_compiler()
		_check_model()
		_check_writer()
		_check_pack()
		_check_export_packs()
		_check_manager()
		_check_g8a()
		_check_g7()
		_check_g3()
		_check_containers()
		_check_dummies()
		_check_copies()
		_check_ribbons()
		_check_s3a()
		_check_s3b()
		_check_s3d()
		_check_s3e()
		_check_s3f()
		await _check_s3f_models()
		_check_models_gpu()
		await _check_s3g()
		_check_s3g2()
		_check_ribbon_pieces()
		_check_warp_original()
		await _check_s3k()
		_check_no_texture()
		_check_bone_lightning()
		_check_world_amplitude()
		_check_old_imports()
		_check_once()
		_check_hide()
		_check_looks()
		await _check_cast()
		_check_nodes()
		_drop_not_native()
	Sources.release()
	Parser.release_decoder()
	FwGfx.release()
	print("NATIV-TEST %s (%d Prüfungen)" % ["OK" if failures == 0 else "FEHLER", checks])
	quit(0 if failures == 0 else 1)

# ====================================================
# VERGLEICHSWERTE DER KNOTEN
# ====================================================
var _values = {} # Inhalt von REF_FILE
var _values_read = false

static func read_values() -> Dictionary:
	var raw = FileAccess.get_file_as_bytes(REF_FILE)
	if raw.size() < 8:
		return {}
	var v = bytes_to_var(raw.slice(4).decompress(raw.decode_u32(0), FileAccess.COMPRESSION_ZSTD))
	return v if v is Dictionary else {}

# Abgelegte Werte zu "<Art>|<GfxPath>" - null: keine (der Vergleich fehlt dann, Fehler) oder die GFX hat inzwischen einen anderen
# Text (Hinweis, _outdated). args braucht nur nodes/node_values.gd, das sie aus den Knoten rechnet.
func _want(key: String, _args: Array = []) -> Variant:
	if not _values_read:
		_values_read = true
		_values = read_values()
	var e = _values.get(key)
	return e["values"] if e is Dictionary and not _outdated(key) else null

func _outdated(key: String) -> bool:
	var e = _values.get(key)
	if not e is Dictionary or str(e["text"]) == _text_hash(key):
		return false
	print("  Hinweis %s: %s, nicht mit den abgelegten Werten verglichen" % [key,
		"in GFX_Edit geändert" if Sources.edited_gfx(key.get_slice("|", 1)) != "" else "Spieldaten geändert"])
	return true

# Prüfsumme der Texte der GFX samt Unter-GFX
func _text_hash(key: String) -> String:
	var texts = _texts_with_subs([key.get_slice("|", 1)])
	var keys = texts.keys()
	keys.sort()
	return "\n".join(keys.map(func(k): return k + "\n" + texts[k])).md5_text()

# Ohne Werte: Fehler, außer die GFX ist nur geändert -> true = Vergleich auslassen
func _no_values(key: String, v: Variant) -> bool:
	if v != null:
		return false
	_check("%s: %s" % [key, "ausgelassen (geändert)" if _values.has(key) else "keine Vergleichswerte in " + REF_FILE], _values.has(key))
	return true

# Eigene Prüfungen der Knoten: nodes/node_values.gd
func _check_nodes() -> void:
	pass

var _made = [] # für NOT_NATIVE angelegt: Datei, dann Ordner von innen nach außen

func _make_not_native() -> void:
	var file = Sources.gfx_file(NOT_NATIVE)
	var target = Parser.edit_path_for(file)
	if FileAccess.file_exists(target):
		_check("%s gibt es schon (wird nicht angefasst)" % target, false)
		return
	var text = "\n".join(Parser._decoder().read_lines(file))
	_made = [target]
	var d = target.get_base_dir()
	while not DirAccess.dir_exists_absolute(d):
		_made.append(d)
		d = d.get_base_dir()
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	var f = FileAccess.open(target, FileAccess.WRITE)
	f.store_string(text.replace("GFXELEMENTID: 190", "GFXELEMENTID: 151"))
	f.close()
	Sources.forget_edited()

func _drop_not_native() -> void:
	for p in _made:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_made.clear()
	Sources.forget_edited()

# Zaubern mit den Zeiten des Servers (Naturwut: Treffer nach 2,0 und 2,5 s, Segen des Lebens nach 2,7 s) - mit und ohne Laufzeit zugleich
func _check_cast() -> void:
	var runs = []
	for kind in ["nativ", "ohne Laufzeit"]:
		var a = AttackFx.new()
		root.add_child(a)
		var err = a.setup(Sources.data_root())
		if err != "" or (kind == "nativ" and not a.native(WRATH_GFX)):
			print("NATIV-TEST: Hinweis  Zaubern (%s) übersprungen: %s" % [kind, err if err != "" else WRATH_GFX + " nicht nativ (Leiste EXPORT)"])
			a.free()
			continue
		if kind == "ohne Laufzeit" and a.fx != null: # keine Effekte (K1): die Wirkungen kommen trotzdem, zu den Zeiten des Servers
			a.fx.free()
			a.fx = null
		var figs = []
		for i in 3: # Magier, Monster, Priester
			var f = Node3D.new()
			root.add_child(f)
			f.position = Vector3(4.0 * i, 0.0, 0.0)
			figs.append(f)
		var model = Node3D.new()
		model.set_meta("attack_points", CAST_POINTS)
		figs[0].add_child(model)
		a.prewarm(model, CAST_POINTS.keys())
		runs.append({"kind": kind, "fx": a, "figs": figs, "model": model, "log": {}, "bound": []})
	await process_frame
	await process_frame
	for r in runs:
		_cast_run(r)
	if runs.is_empty():
		return
	# mittendrin ein langes Bild (Godot kürzt seine Zeit, alle Effekte bleiben zurück): die Zahlen bleiben auf den Blitzen
	create_timer(1.0).timeout.connect(OS.delay_msec.bind(CAST_HITCH))
	await create_timer(3.6).timeout
	for r in runs:
		var a = r["fx"]
		var l: Dictionary = r["log"]
		var want = {"Zahl 1": 350.0 + WRATH_BOLTS[0], "Zahl 2": 350.0 + WRATH_BOLTS[1], "Tod": 350.0 + WRATH_BOLTS[1], "Segen": 2700.0}
		if r["kind"] == "ohne Laufzeit":
			want = {"Zahl 1": 2000.0, "Zahl 2": 2500.0, "Tod": 2500.0, "Segen": 2700.0}
		var ok = r["bound"] == [true, true, true] and a.on_target_plays == 2
		for k in want: # nie vor dem Einschlag, höchstens wenige Bilder danach
			ok = ok and l.has(k) and float(l[k]) >= want[k] - 2.0 and float(l[k]) <= want[k] + 120.0
		_check("Zaubern (%s): Treffer gebunden %s, Effekte am Ziel gespielt %d (2), Zeiten %s (erwartet %s), langes Bild: Effekte %d ms hinter der Wanduhr" % [
			r["kind"], str(r["bound"]), a.on_target_plays, str(l), str(want), r.get("wall", 0)], ok and float(r.get("wall", 0)) > CAST_HITCH * 0.5)
		# Abgebrochen vor dem Abschuss, zweimal begonnen: nichts bleibt offen, ein verspäteter Treffer findet keinen Abschuss
		var f: Array = r["figs"]
		var n0 = a.on_target_plays
		a.launch(f[0], r["model"], "法师_雷鸣术", f[1], 798, 3000)
		a.launch(f[0], r["model"], "法师_雷鸣术", f[1], 798, 3000)
		var twice = a.pending(f[1])
		a.stop_events(f[0])
		var open = a.pending(f[1])
		_check("Zaubern (%s) neu begonnen: %d ausstehend (1), abgebrochen: %d (0), danach gebunden %s" % [r["kind"], twice, open,
			str(a.resolve(f[0], 798, f[1], Callable()))], twice == 1 and open == 0 and a.on_target_plays == n0
			and not a.resolve(f[0], 798, f[1], Callable()))
		# zweiter Treffer vor der Landung des ersten: seine Zahl sofort, der Tod erst nach der ersten
		var order = []
		a.launch(f[0], r["model"], "Test_Schlag", f[1], 1, 600)
		a.resolve(f[0], 1, f[1], func(): order.append("1"), 1)
		a.resolve(f[0], 1, f[1], func(): order.append("2"), 2)
		a.after_impacts(f[1], func(): order.append("Tod"))
		await create_timer(0.5).timeout
		_check("Zaubern (%s), zwei Treffer vor der Landung: Reihenfolge %s, ausstehend %d" % [r["kind"], str(order), a.pending(f[1])],
			order == ["2", "1", "Tod"] and a.pending(f[1]) == 0)
		for x in f:
			x.free()
		if a.fx != null:
			a.fx.release()
		a.free()

func _cast_run(r: Dictionary) -> void:
	var a = r["fx"]
	var f: Array = r["figs"]
	var t0 = a.clock_ms
	var t_wall = Time.get_ticks_msec()
	var note = func(k):
		r["log"][k] = roundf(a.clock_ms - t0) # Uhr der Effekte
		r["wall"] = Time.get_ticks_msec() - t_wall - (a.clock_ms - t0) # so weit läuft sie der Wanduhr nach
	a.launch(f[0], r["model"], "法师_雷鸣术", f[1], 798, 3000)
	a.launch(f[2], r["model"], "牧师_圣光祝福", f[2], 168, 3000)
	create_timer(2.0).timeout.connect(func(): r["bound"].append(a.resolve(f[0], 798, f[1], note.bind("Zahl 1"), 1)))
	create_timer(2.5).timeout.connect(func():
		r["bound"].append(a.resolve(f[0], 798, f[1], note.bind("Zahl 2"), 2))
		a.after_impacts(f[1], note.bind("Tod")))
	create_timer(2.7).timeout.connect(func(): r["bound"].append(a.resolve(f[2], 168, f[2], note.bind("Segen"), 1)))

# N2: Übersetzer und Abspieler
func _check_compiler() -> void:
	var bad = []
	for path in COMPARE.GFX_LIST:
		var c = FwGfx.compile_path(path)
		if not c["ok"]:
			bad.append("%s %s" % [path, str(c["problems"])])
	_check("Übersetzer: %d GFX des Bildvergleichs nativ übersetzbar %s" % [COMPARE.GFX_LIST.size(), str(bad)], bad.is_empty())
	var n = FwGfx.compile_path(NOT_NATIVE)
	var why = str(n["problems"][0]) if not n["problems"].is_empty() else ""
	_check("Übersetzer lehnt %s ab: '%s'" % [NOT_NATIVE, why], not n["ok"] and why.contains("noch nicht nativ"))

	# alle Fertigkeits-GFX: wie viele schon ganz nativ, häufigste Gründe
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(SKILL_GFX))["gfx"]
	var ok = 0
	var reasons = {}
	var t_compile = 0
	for path in list:
		var file = Sources.gfx_file(str(path))
		if file == "":
			continue
		var text = "\n".join(Parser._decoder().read_lines(file))
		var t0 = Time.get_ticks_usec()
		var c = FwGfx.compile_text(text)
		t_compile += Time.get_ticks_usec() - t0
		if c["ok"]:
			ok += 1
		else:
			for pr in c["problems"]:
				var k = str(pr).get_slice(": ", 1)
				reasons[k] = reasons.get(k, 0) + 1
	var top = reasons.keys()
	top.sort_custom(func(a, b): return reasons[a] > reasons[b])
	var lines = PackedStringArray()
	for k in top.slice(0, 5):
		lines.append("%s (%d)" % [k, reasons[k]])
	_check("Fertigkeits-GFX: %d von %d ganz nativ, Übersetzen zusammen %.1f ms; häufigste Gründe: %s" % [ok, list.size(),
		t_compile / 1000.0, ", ".join(lines)], ok > 0)

	# Abspieler ohne Fenster: Kompilat laden, Zeit setzen, Ecken
	var c = FwGfx.compile_path(COMPARE.GFX_LIST[COMPARE.BENCH_GFX])
	var p = FwGfx.spawn(c["data"])
	var corners = 0
	var length = 0.0
	var loaded = p != null
	if loaded:
		root.add_child(p)
		p.playing = false
		length = p.length_ms()
		p.time_ms = length * 0.1
		p.update_now()
		for e in p.element_count():
			corners += p.element_corners(e).size()
		p.free()
	_check("Abspieler: geladen %s, Länge %.0f ms, %d Ecken sichtbar bei 10 %%" % [loaded, length, corners],
		loaded and length > 0.0 and corners > 0)

# E1: Modell verlustfrei und gleich mit dem GDScript-Leser
func _check_model() -> void:
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(SKILL_GFX))["gfx"]
	var gp = Parser.new()
	var files = 0
	var lines = 0
	var lossy = []
	var differ = []
	var refs = {}
	var t0 = Time.get_ticks_msec()
	for path in list:
		var file = Sources.gfx_file(str(path))
		if file == "":
			continue
		files += 1
		var m = Parser.read_model(file)
		var orig = PackedStringArray()
		for l in Parser._decoder().read_lines(file):
			var t = l.strip_edges()
			if t != "":
				orig.append(t)
		var back = model_lines(m)
		for i in back.size():
			back[i] = back[i].strip_edges()
		lines += orig.size()
		if back != orig and lossy.size() < 3:
			lossy.append(str(path))
		var why = _compare_parser(m, gp._parse_full_gfx_file_chunked(file))
		if why != "" and differ.size() < 3:
			differ.append("%s: %s" % [path, why])
		for kind in m.get("refs", {}):
			refs[kind] = refs.get(kind, 0) + m["refs"][kind].size()
	_check("Modell verlustfrei: %d Fertigkeits-GFX, %d Zeilen zurück wie in der Datei %s" % [files, lines, str(lossy)],
		files > 0 and lossy.is_empty())
	_check("GDScript-Leser sieht dasselbe wie das Modell (%d GFX, %.1f s) %s; Verweise %s" % [files,
		(Time.get_ticks_msec() - t0) / 1000.0, str(differ), str(refs)], files > 0 and differ.is_empty())

# E2: Schreiber, Knoten -> Modell, Überlagerung durch GFX_Edit
const EDIT_GFX = "人物/技能/战士/冲击_曝光.gfx"

static func _norm(text: String) -> PackedStringArray:
	var out = PackedStringArray()
	for l in text.replace("\r", "").split("\n"):
		var t = l.strip_edges()
		if t != "":
			out.append(t)
	return out

func _check_writer() -> void:
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(SKILL_GFX))["gfx"]
	var files = 0
	var bad_text = []
	for path in list:
		var file = Sources.gfx_file(str(path))
		if file == "":
			continue
		files += 1
		var orig = PackedStringArray()
		for l in Parser._decoder().read_lines(file):
			var t = l.strip_edges()
			if t != "":
				orig.append(t)
		if _norm(Parser.write_model(Parser.read_model(file))) != orig and bad_text.size() < 3:
			bad_text.append(str(path))
	_check("Schreiber: Modell -> Text = Datei für %d Fertigkeits-GFX %s" % [files, str(bad_text)], files > 0 and bad_text.is_empty())

	# Änderungen über das Dokument wie in der Leiste GFX-Player
	var file = Sources.gfx_file(EDIT_GFX)
	var doc = GfxDoc.new()
	doc.open(EDIT_GFX, file, "")
	var el: Dictionary = doc.model["elements"][0]
	var kp: Dictionary = GfxDoc.block(el, "keypoints")[0]
	var ctrl: Dictionary = kp["ctrls"][0]
	doc.set_values("Test", [[GfxDoc.find(doc.model["header"], "PlaySpeed"), "2.000000"]])
	doc.set_values("Test", [[GfxDoc.find(el["lines"], "Width"), "1.250000"]])
	doc.set_values("Test", [[GfxDoc.find(kp["lines"], "Scale"), "2.500000"], [GfxDoc.find(ctrl["lines"], "StartTime"), "0.250000"]])
	var before = _norm("\n".join(Parser._decoder().read_lines(file)))
	var after = _norm(doc.text())
	var diff = []
	var i = 0
	var j = 0
	while i < before.size() or j < after.size():
		if i < before.size() and j < after.size() and before[i] == after[j]:
			i += 1
			j += 1
		elif j < after.size() and (i >= before.size() or (j + 1 < after.size() and before[i] == after[j + 1])):
			diff.append("+" + after[j]) # eingefügte Zeile
			j += 1
		else:
			diff.append("%s -> %s" % [before[i], after[j] if j < after.size() else "?"])
			i += 1
			j += 1
	var want = ["-> PlaySpeed: 2.000000", "-> Width: 1.250000", "-> Scale: 2.500000", "-> StartTime: 0.250000"]
	var ok = diff.size() == want.size()
	for w in want:
		ok = ok and diff.any(func(d): return str(d).ends_with(w) or str(d) == w)
	_check("Änderungen im GFX-Player landen in ihren Zeilen: %s" % str(diff), ok)

	# Überlagerung: gespeicherte Fassung in GFX_Edit gilt überall, danach wieder weg
	var target = Parser.edit_path_for(file)
	if FileAccess.file_exists(target):
		_check("Überlagerung übersprungen: %s gibt es schon (wird nicht angefasst)" % target, true)
		doc.close()
		return
	var made_dirs = []
	var d = target.get_base_dir()
	while d != Parser.EDIT_DIR.get_base_dir() and not DirAccess.dir_exists_absolute(d):
		made_dirs.append(d)
		d = d.get_base_dir()
	var orig_data = FwGfx.compile_path(EDIT_GFX)["data"]
	var stamp0 = GfxPacks.input_stamp()
	var why = doc.save()
	var stamp1 = GfxPacks.input_stamp()
	var err = OK if why == "" and FileAccess.file_exists(target) else FAILED
	var src = Sources.gfx_file(EDIT_GFX)
	var src_upper = Sources.gfx_file(EDIT_GFX.to_upper())
	var edited_data = FwGfx.compile_path(EDIT_GFX)["data"]
	var imp = Sources.importer()
	var same_out = imp.out_path(target, ".scn") == imp.out_path(file, ".scn")
	doc.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	for dd in made_dirs:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dd))
	Sources.forget_edited()
	var stamp2 = GfxPacks.input_stamp()
	var back = Sources.gfx_file(EDIT_GFX)
	_check("Überlagerung: gespeichert %s, gefunden %s (groß geschrieben %s), Übersetzer sieht die Änderung %s, Szene am Pfad des Originals %s, danach wieder das Original %s" % [
		error_string(err), src == target, src_upper == target, edited_data != orig_data, same_out, back == file],
		err == OK and src == target and src_upper == target and edited_data != orig_data and same_out and back == file
		and not FileAccess.file_exists(target))
	_check("Stempel des Schritts GFX-Pakete: %s, mit der Fassung in GFX_Edit %s, danach %s" % [stamp0.left(8), stamp1.left(8),
		stamp2.left(8)], stamp0 != "" and stamp1 != stamp0 and stamp2 == stamp0)

# X1: Paket
func _check_pack() -> void:
	var texts = {}
	for path in COMPARE.GFX_LIST + [NOT_NATIVE]:
		texts[path] = "\n".join(Parser._decoder().read_lines(Sources.gfx_file(path)))
	var t0 = Time.get_ticks_usec()
	var r: Dictionary = ClassDB.class_call_static(CLASS, "build_pack", texts)
	var t_build = Time.get_ticks_usec() - t0
	var data: PackedByteArray = r["data"]
	t0 = Time.get_ticks_usec()
	var pack = FwGfx.open_pack(data)
	var found = 0
	for path in COMPARE.GFX_LIST:
		if pack.has(path.to_upper().replace("/", "\\")):
			found += 1
	var t_open = Time.get_ticks_usec() - t0
	var why = str(r["skipped"].get(NOT_NATIVE, [""])[0])
	_check("Paket: %d GFX (%d Byte, %d Texturen, Übersetzer %s), gefunden %d, ohne %s (%s); bauen %.1f ms, öffnen + suchen %.2f ms" % [
		pack.count(), data.size(), pack.textures().size(), ClassDB.class_call_static(CLASS, "compiler_id"), found, NOT_NATIVE, why,
		t_build / 1000.0, t_open / 1000.0],
		pack.error() == "" and pack.compiler_matches() and pack.count() == COMPARE.GFX_LIST.size() and found == pack.count()
		and not pack.has(NOT_NATIVE) and why.contains("noch nicht nativ") and pack.textures().size() > 0)
	var p = FwGfx.spawn_from_pack(pack, COMPARE.GFX_LIST[COMPARE.BENCH_GFX])
	var corners = 0
	var loaded = p != null
	if loaded:
		root.add_child(p)
		p.playing = false
		p.time_ms = p.length_ms() * 0.1
		p.update_now()
		for e in p.element_count():
			corners += p.element_corners(e).size()
		p.free()
	_check("Abspieler aus dem Paket: geladen %s, %d Ecken" % [loaded, corners], loaded and corners > 0)
	var old = data.duplicate()
	old[4] = 1
	var bad = FwGfx.open_pack(old)
	var other = data.duplicate()
	other[8] ^= 0xff
	var stale = FwGfx.open_pack(other)
	_check("Formatversion 1 abgelehnt ('%s'); anderer Übersetzer geladen mit Hinweis ('%s')" % [bad.error(), stale.error()],
		bad.count() == 0 and bad.error().contains("Formatversion 1") and stale.count() == pack.count()
		and not stale.compiler_matches() and stale.error().contains("neu übersetzen"))

# X2: Schritt GFX-Pakete im Kleinen - zwei Gruppen in einen Test-Ordner
func _check_export_packs() -> void:
	var packs = GfxPacks.new()
	var split = 5
	var groups = {"a": COMPARE.GFX_LIST.slice(0, split), "b": COMPARE.GFX_LIST.slice(split) + [NOT_NATIVE, MISSING_GFX,
		COMPARE.GFX_LIST[split].to_upper()]}
	var t0 = Time.get_ticks_usec()
	var res: Dictionary = packs.build(groups, Sources.importer(), PACK_TEST_DIR)
	var ms = (Time.get_ticks_usec() - t0) / 1000.0
	if res.has("error"):
		_check("Export-Pakete: " + str(res["error"]), false)
		return
	var a = FwGfx.open_pack(FileAccess.get_file_as_bytes(res["a"]["path"]))
	var b = FwGfx.open_pack(FileAccess.get_file_as_bytes(res["b"]["path"]))
	var rb: Dictionary = res["b"]
	var why = rb["skipped"].get(NOT_NATIVE, PackedStringArray())
	var reasons = rb["reasons"].keys()
	_check("Export-Pakete (%.0f ms): a %d / %d GFX, b %d / %d; b ohne %s (%s), Gründe %s, fehlt %s, doppelt %d, Dateien %s" % [
		ms, a.count(), res["a"]["total"], b.count(), rb["total"], NOT_NATIVE, " | ".join(why), str(reasons), str(rb["missing"]),
		rb["doubles"], str(packs.written)],
		a.count() == split and b.count() == COMPARE.GFX_LIST.size() - split and a.compiler_matches() and b.compiler_matches()
		and rb["total"] == b.count() + 1 and not why.is_empty() and not b.has(NOT_NATIVE) and not reasons.is_empty()
		and not str(reasons[0]).begins_with("Element ") and rb["missing"] == [MISSING_GFX] and rb["doubles"] == 1
		and packs.written.size() == 2 and b.has(COMPARE.GFX_LIST[split]))
	# R2: dieselbe Datei mit open_file - nur Kopf und Verzeichnis im Speicher, jede GFX einzeln gelesen, dieselben Programme
	var by_file: RefCounted = ClassDB.instantiate(FwGfx.PACK)
	var file_ok = by_file.open_file(res["b"]["path"])
	var none: RefCounted = ClassDB.instantiate(FwGfx.PACK)
	var none_ok = none.open_file(PACK_TEST_DIR.path_join("fehlt.fwgx"))
	var m_file: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	var m_whole: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m_file.add_pack(by_file)
	m_whole.add_pack(b)
	var same = 0
	for p in b.paths():
		same += int(str(m_file.element_infos(p)) == str(m_whole.element_infos(p)) and m_file.end_ms(p) == m_whole.end_ms(p)
			and m_file.sub_paths(p) == m_whole.sub_paths(p) and str(m_file.model_infos(p)) == str(m_whole.model_infos(p)))
	_check("Paket nach Bedarf gelesen: %d von %d GFX gleich, im Speicher %d statt %d Byte; fehlende Datei: '%s'" % [same, b.count(),
		by_file.held_bytes(), b.held_bytes(), none.error()], file_ok and same == b.count() and same > 0
		and by_file.paths() == b.paths() and by_file.size_bytes() == b.size_bytes() and by_file.held_bytes() < b.held_bytes() / 2
		and b.held_bytes() == b.size_bytes() and not none_ok and none.error() != "")
	m_file.free()
	m_whole.free()
	by_file = null # die Datei wird unten gelöscht
	for p in packs.written:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PACK_TEST_DIR))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PACK_TEST_DIR.get_base_dir()))
	var gone = FwGfx.open_group("gibt_es_nicht")
	_check("open_group ohne Paket: null, Grund '%s'" % FwGfx.group_error("gibt_es_nicht"), gone == null
		and FwGfx.group_error("gibt_es_nicht").contains("fehlt"))
	FwGfx.close_groups()

# G8a: Warp, Kamerawackeln ohne Dauer und Lichter 130
func _check_g8a() -> void:
	var w = FwGfx.compile_path(WARP_GFX)
	var sh = FwGfx.compile_path(SHAKE_GFX)
	var warp_el = false
	if w["ok"]:
		var pl: Node3D = FwGfx.spawn(w["data"])
		for i in pl.element_count():
			warp_el = warp_el or bool(pl.element_info(i).get("warp", false))
		pl.free()
	_check("Warp nativ (%s, Element mit warp %s); Kamerawackeln ohne Dauer nativ (%s, Hinweis %s)" % [str(w["problems"]), warp_el,
		str(sh["problems"]), str(sh["notes"])], w["ok"] and warp_el and sh["ok"] and " ".join(sh["notes"]).contains("wackelt nie"))

	var c = FwGfx.compile_path(LIGHT_GFX)
	if not c["ok"]:
		_check("Licht %s übersetzbar %s" % [LIGHT_GFX, str(c["problems"])], false)
		return
	var key = str(FwGfx.open_pack(c["data"]).paths()[0])
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m.add_pack(FwGfx.open_pack(c["data"]))
	root.add_child(m)
	m.set_process(false)
	var wkey = "licht|" + LIGHT_GFX
	var want = _want(wkey, [LIGHT_STEPS, LIGHT_STEP_MS]) # je Zeit [an, Farbe, Energie, Ort]
	var worst = [0.0, 0.0, 0.0]
	var mism = 0
	var on = 0
	for k in LIGHT_STEPS if want != null else 0:
		var w_k: Array = want[k]
		var p: Dictionary = m.light_probe(key, 0, k * LIGHT_STEP_MS)
		if bool(p.get("on", false)) != w_k[0]:
			mism += 1
			continue
		if not w_k[0]:
			continue
		on += 1
		var nc: Color = w_k[1]
		var pc: Color = p["color"]
		worst[0] = maxf(worst[0], maxf(absf(nc.r - pc.r), maxf(absf(nc.g - pc.g), absf(nc.b - pc.b))))
		worst[1] = maxf(worst[1], absf(w_k[2] - float(p["energy"])) / maxf(1.0, w_k[2]))
		worst[2] = maxf(worst[2], (w_k[3] as Vector3).distance_to((p["transform"] as Transform3D).origin))
	if not _no_values(wkey, want):
		_check("Licht %s wie das Knoten-Licht: %d Zeiten an, an / aus verschieden %d, Farbe bis %.6f, Energie bis %.6f, Ort bis %.6f m" % [
		LIGHT_GFX, on, mism, worst[0], worst[1], worst[2]], on > 0 and mism == 0 and worst[0] <= 1e-4 and worst[1] <= 1e-4
		and worst[2] <= 1e-5)

	var prepared = FwGfx.prepare(m, key)
	var xf = Transform3D(Basis.from_euler(Vector3(0, 0.5, 0)), Vector3(1, 2, 3))
	var h = m.play(key, xf)
	m.advance(0.02)
	var cnt: PackedInt64Array = m.light_count()
	var info: Dictionary = m.light_info(h, 0)
	var at_ok = (info.get("transform", Transform3D()) as Transform3D).origin.is_equal_approx(
		xf * (m.light_probe(key, 0, m.get_time(h))["transform"] as Transform3D).origin)
	m.stop(h)
	m.advance(0.02)
	var after: PackedInt64Array = m.light_count()
	var made = int(m.light_stats()[1])
	var holder = Node3D.new()
	root.add_child(holder)
	var h2 = m.play_on_node(key, holder, Transform3D.IDENTITY)
	m.advance(0.02)
	var reused = int(m.light_stats()[1]) == made
	holder.visible = false
	m.advance(0.02)
	var hidden: PackedInt64Array = m.light_count()
	holder.visible = true
	m.advance(0.02)
	var shown: PackedInt64Array = m.light_count()
	m.stop(h2)
	holder.free()
	m.release()
	m.free()
	_check("Licht im Manager: vorbereitet %s, an %s (Lage %s), nach dem Ende %s, wieder abgespielt ohne neues Licht %s, Knoten unsichtbar %s / sichtbar %s" % [
		prepared, str(cnt), at_ok, str(after), reused, str(hidden), str(shown)], prepared and cnt == PackedInt64Array([1, 1])
		and at_ok and after == PackedInt64Array([0, 0]) and reused and hidden == PackedInt64Array([0, 1])
		and shown == PackedInt64Array([1, 1]))

# G7: ungebundene Partikel bleiben zurück, wenn sich die GFX bewegt
func _check_g7() -> void:
	var c = FwGfx.compile_path(UNBOUND_GFX)
	if not c["ok"]:
		_check("ungebundene Partikel %s übersetzbar %s" % [UNBOUND_GFX, str(c["problems"])], false)
		return
	var texts = {UNBOUND_GFX: "\n".join(Parser._decoder().read_lines(Sources.gfx_file(UNBOUND_GFX))),
		COMPARE.GFX_LIST[COMPARE.BENCH_GFX]: "\n".join(Parser._decoder().read_lines(Sources.gfx_file(COMPARE.GFX_LIST[COMPARE.BENCH_GFX])))}
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m.add_pack(FwGfx.open_pack(ClassDB.class_call_static(CLASS, "build_pack", texts)["data"]))
	root.add_child(m)
	m.set_process(false)
	var moving = Node3D.new()
	var still = Node3D.new()
	still.position = Vector3(0, 0, 20)
	root.add_child(moving)
	root.add_child(still)
	var hm = m.play_on_node(UNBOUND_GFX, moving, Transform3D.IDENTITY)
	var hs = m.play_on_node(UNBOUND_GFX, still, Transform3D.IDENTITY)
	var hb = m.play(COMPARE.GFX_LIST[COMPARE.BENCH_GFX], Transform3D.IDENTITY)
	for k in 100:
		moving.position.x += 2.0 * 0.02
		m.advance(0.02)
	var pm: PackedVector3Array = m.instance_points(hm)
	var ps: PackedVector3Array = m.instance_points(hs)
	var behind = INF
	var ahead = -INF
	for p in pm:
		behind = minf(behind, p.x - moving.position.x)
		ahead = maxf(ahead, p.x - moving.position.x)
	var spread_still = 0.0
	for p in ps:
		spread_still = maxf(spread_still, absf(p.x - still.position.x))
	var samples = m.trail_samples(hm)
	var none = m.trail_samples(hb)
	m.release()
	m.free()
	moving.free()
	still.free()
	_check("Ungebundene Partikel (G7) %s: bewegt %d Partikel von %.2f bis %.2f m zur GFX (bleiben zurück), stehend %d Partikel bis %.2f m, Geschichte %d Proben, ohne ungebundene %d" % [
		UNBOUND_GFX, pm.size(), behind, ahead, ps.size(), spread_still, samples, none],
		pm.size() > 5 and ps.size() > 5 and behind < -1.5 and ahead > -0.5 and spread_still < 0.6 and samples > 10 and none == 0)

# G3: GPU-Partikel im Manager (ohne Fenster: nur Buchführung - Bilder prüft native_compare.gd)
func _check_g3() -> void:
	var stats = []
	for gpu in [true, false]:
		FwGfx.release()
		var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
		m.gpu_particles = gpu
		m.add_pack(FwGfx.open_pack(FwGfx.compile_path(WARP_GFX)["data"]))
		root.add_child(m)
		m.set_process(false)
		var key = str(FwGfx.open_pack(FwGfx.compile_path(WARP_GFX)["data"]).paths()[0])
		var ok = FwGfx.prepare(m, key)
		for i in 20:
			m.play(key, Transform3D(Basis(), Vector3(i, 0, 0)))
		for k in 30:
			m.advance(0.05)
		stats.append([ok, m.gpu_stats(), m.batch_count(), m.last_draw_count()])
		m.release()
		m.free()
	FwGfx.release()
	var g: PackedInt64Array = stats[0][1]
	var c: PackedInt64Array = stats[1][1]
	_check("GPU-Partikel (G3) %s x 20: %d GPU-Bündel, %d Plätze, Programm %d Texel, %d Zeichenaufrufe; aus: %d GPU-Bündel, %d Bündel auf dem Prozessor" % [
		WARP_GFX, g[0], g[1], g[2], stats[0][3], c[0], stats[1][2]], stats[0][0] and stats[1][0] and g[0] >= 1 and g[1] > 20
		and g[2] > 0 and c[0] == 0 and c[1] == 0 and stats[1][2] > 0)

# Container 200: Kind-Instanzen des Managers gegen die Knoten-Container
func _check_containers() -> void:
	# Texte aller beteiligten GFX (mit den Unter-GFX über alle Ebenen)
	var texts = {}
	var todo: Array = CONTAINER_GFX.duplicate()
	while not todo.is_empty():
		var p = str(todo.pop_back())
		var key = p.replace("\\", "/").to_lower()
		if texts.has(key):
			continue
		var file = Sources.gfx_file(p)
		if file == "":
			continue
		texts[key] = "\n".join(Parser._decoder().read_lines(file))
		todo.append_array(Array(ClassDB.class_call_static(CLASS, "compile_gfx", texts[key])["subs"]))
	var built: Dictionary = ClassDB.class_call_static(CLASS, "build_pack", texts)
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m.add_pack(FwGfx.open_pack(built["data"]))
	root.add_child(m)
	m.set_process(false)
	for path in CONTAINER_GFX:
		var key = path.to_lower()
		var prepared = FwGfx.prepare(m, key)
		var length = maxf(3000.0, float(m.loop_length_ms(key)) * float(m.file_speed(key)))
		var wkey = "container|" + path
		# {tree: je Container [Eltern-Eintrag (-1 = oberste GFX), Nummer in kids(), hat Unter-GFX], steps: je Zeit PackedFloat32Array mit
		# je Eintrag [sichtbar, Lage (12), Zeit, Alpha]}
		var want = _want(wkey, [length, CONTAINER_STEPS])
		if _no_values(wkey, want):
			continue
		var h = m.play(key, Transform3D.IDENTITY)
		var pairs = _pair_containers(m, h, want["tree"])
		var worst = [0.0, 0.0, 0.0]
		var mism = 0
		var on = 0
		for k in CONTAINER_STEPS:
			m.set_time(h, _container_ms(k, length))
			m.advance(0.0)
			var row: PackedFloat32Array = want["steps"][k]
			for pr in pairs:
				var kid: int = pr[0]
				var o = int(pr[1]) * CONTAINER_ROW
				var vis = row[o] > 0.5
				if vis != bool(m.is_shown(kid)):
					mism += 1
					continue
				if not vis:
					continue
				on += 1
				worst[0] = maxf(worst[0], _xf_diff(_xf_of(row, o + 1), m.placement(kid)))
				worst[1] = maxf(worst[1], absf(row[o + 13] - float(m.get_time(kid))))
				worst[2] = maxf(worst[2], absf(row[o + 14] - float(m.gfx_alpha(kid))))
		var kids_before = m.live_count()
		m.stop(h)
		var after = m.live_count()
		_check("Container %s: vorbereitet %s, %d Unter-GFX (%d Ebenen), %d Mal gezeigt, sichtbar verschieden %d, Lage bis %.6f, Zeit bis %.4f ms, Alpha bis %.6f; laufend %d -> nach stop %d" % [
			path, prepared, pairs.size(), _max_level(pairs), on, mism, worst[0], worst[1], worst[2], kids_before, after],
			prepared and pairs.size() > 0 and on > 0 and mism == 0 and worst[0] <= 1e-4 and worst[1] <= 0.01 and worst[2] <= 1e-5
			and kids_before == 1 + pairs.size() and after == 0)
	m.release()
	m.free()
	# ist eine Unter-GFX nicht nativ, kommt die GFX nicht ins Paket (sonst spielte der Manager sie ohne Teile); gibt es sie in den
	# Spieldaten gar nicht, zeigt sie wie bei den Knoten nichts und die GFX bleibt (S3e)
	var top = CONTAINER_GFX[0].to_lower()
	var broken = {}
	for k in texts:
		broken[k] = texts[k] if k == top else "MOXTVersion: 93\nGFXELEMENTCOUNT: 1\nGFXELEMENTID: 151\nName: E\n"
	var r: Dictionary = ClassDB.class_call_static(CLASS, "build_pack", broken)
	var why = PackedStringArray(r["skipped"].get(top, PackedStringArray()))
	var cut: Dictionary = ClassDB.class_call_static(CLASS, "build_pack", {top: texts[top]})
	_check("Container mit nicht nativer Unter-GFX: %d GFX im Paket, Grund %s; Unter-GFX fehlt in den Daten: %d GFX im Paket" % [
		r["count"], " | ".join(why), cut["count"]],
		int(r["count"]) == 0 and " ".join(why).contains("Container: Unter-GFX") and int(cut["count"]) == 1)

const CONTAINER_STEPS = 120
const CONTAINER_ROW = 15

static func _container_ms(k: int, length: float) -> float:
	return k * length * 2.0 / CONTAINER_STEPS + 0.37

static func _xf_of(row: PackedFloat32Array, o: int) -> Transform3D:
	return Transform3D(Basis(Vector3(row[o], row[o + 1], row[o + 2]), Vector3(row[o + 3], row[o + 4], row[o + 5]),
		Vector3(row[o + 6], row[o + 7], row[o + 8])), Vector3(row[o + 9], row[o + 10], row[o + 11]))

static func _xf_into(row: PackedFloat32Array, xf: Transform3D) -> void:
	for v in [xf.basis.x, xf.basis.y, xf.basis.z, xf.origin]:
		row.append_array(PackedFloat32Array([v.x, v.y, v.z]))

const HEAD_STEPS = 30
const FADE_DIST = [5.0, 60.0, 125.0, 200.0, 260.0]

static func _head_step(cam: Camera3D, k: int) -> void: # wandernde Kamera
	cam.global_position = Vector3(10.0 * cos(k * 0.4), 3.0 + k * 0.2, 10.0 * sin(k * 0.4))
	cam.look_at(Vector3.ZERO)

# S3a: Kopf-Schalter und Klänge im Manager gegen die Knoten
func _check_s3a() -> void:
	var paths = [FACE_GFX, NODIR_GFX, FADE_GFX, SHAKE_ON_GFX]
	var texts = _texts_with_subs(paths)
	var problems = []
	for p in paths:
		if not texts.has(p.to_lower()):
			_check("S3a: %s in den Spieldaten" % p, false)
			return
		var c: Dictionary = ClassDB.class_call_static(CLASS, "compile_gfx", texts[p.to_lower()])
		if not c["ok"]:
			problems.append("%s: %s" % [p, " | ".join(PackedStringArray(c["problems"]))])
	_check("S3a: FaceToViewer, NoChangeDir, FadeByDist, ShakeCam und Klang übersetzt %s" % str(problems), problems.is_empty())
	if not problems.is_empty():
		return
	var built: Dictionary = ClassDB.class_call_static(CLASS, "build_pack", texts)
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m.add_pack(FwGfx.open_pack(built["data"]))
	root.add_child(m)
	m.set_process(false)
	var cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	m.camera = cam
	var parent = Node3D.new()
	root.add_child(parent)
	parent.transform = Transform3D(Basis.from_euler(Vector3(0.3, 1.1, -0.2)), Vector3(2, 1, -3))

	# FaceToViewer / NoChangeDir: Drehung der Wurzel wie der Knoten-Kopf bei wandernder Kamera
	for p in [FACE_GFX, NODIR_GFX]:
		var key = p.to_lower()
		var prepared = FwGfx.prepare(m, key)
		var wkey = "kopf|" + p
		var want = _want(wkey, [parent, cam]) # Drehung des Knoten-Kopfs je Schritt
		if _no_values(wkey, want):
			continue
		var ds = float(m.default_scale(key))
		var h = m.play_on_node(key, parent, Transform3D(Basis.from_scale(Vector3.ONE * ds), Vector3.ZERO))
		var worst = 0.0
		for k in HEAD_STEPS:
			_head_step(cam, k)
			m.advance(0.033)
			var a: Basis = want[k]
			var b: Basis = m.placement(h).basis.orthonormalized()
			worst = maxf(worst, maxf((a.x - b.x).length(), maxf((a.y - b.y).length(), (a.z - b.z).length())))
		var turned = not (want[-1] as Basis).is_equal_approx(parent.global_basis.orthonormalized())
		m.stop(h)
		_check("S3a: %s an gedrehtem Knoten wie der Knoten-Kopf: vorbereitet %s, Drehung bis %.6f, eigene Richtung %s" % [p, prepared,
			worst, turned], prepared and worst <= 1e-4 and turned)

	# FadeByDist: Alpha nach dem Abstand der Kamera
	var fkey = FADE_GFX.to_lower()
	var fprep = FwGfx.prepare(m, fkey)
	var fwant = _want("abstand|" + FADE_GFX, [cam]) # Alpha des Knoten-Kopfs je Abstand
	var fh = m.play(fkey, Transform3D.IDENTITY)
	var fworst = 0.0
	var seen = []
	for i in FADE_DIST.size() if fwant != null else 0:
		cam.global_position = Vector3(0, 0, FADE_DIST[i])
		m.advance(0.016)
		var na = float(fwant[i])
		seen.append(snappedf(float(m.gfx_alpha(fh)), 0.001))
		fworst = maxf(fworst, absf(na - float(m.gfx_alpha(fh))))
	m.stop(fh)
	if not _no_values("abstand|" + FADE_GFX, fwant):
		_check("S3a: FadeByDist %s: vorbereitet %s, Alpha %s, bis %.6f vom Knoten-Kopf" % [FADE_GFX, fprep, str(seen), fworst],
		fprep and fworst <= 1e-5 and seen[0] > seen[3] and seen[4] == 0.0)

	# ShakeCam: wackelt nur bis EndTime und gibt die Kamera genau zurück
	var skey = SHAKE_ON_GFX.to_lower()
	var sprep = FwGfx.prepare(m, skey)
	cam.global_position = Vector3(0, 2, 6)
	cam.look_at(Vector3.ZERO)
	cam.h_offset = 0.0
	cam.v_offset = 0.0
	var sh = m.play(skey, Transform3D.IDENTITY)
	m.set_once(sh, true)
	var moved = 0
	var late = 0
	for k in 40:
		m.advance(0.016)
		var off = Vector2(cam.h_offset, cam.v_offset)
		if off.length() > 0.0:
			moved += 1
			if m.get_time(sh) > 260.0:
				late += 1
		if (off - m.shake_offset(sh)).length() > 1e-6:
			late += 100
	var mid = Vector2(cam.h_offset, cam.v_offset)
	m.stop(sh)
	var back = Vector2(cam.h_offset, cam.v_offset)
	# dasselbe beim Abbruch mitten im Wackeln
	var sh2 = m.play(skey, Transform3D.IDENTITY)
	m.advance(0.016) # erster Takt: Ausschlag (der zweite nimmt ihn zurück)
	var during = Vector2(cam.h_offset, cam.v_offset)
	m.stop(sh2)
	var after_stop = Vector2(cam.h_offset, cam.v_offset)
	_check("S3a: ShakeCam %s: vorbereitet %s, %d Bilder verschoben, danach %d, Versatz am Ende %s / nach stop %s, mitten %s -> %s" % [
		SHAKE_ON_GFX, sprep, moved, late, str(mid), str(back), str(during), str(after_stop)],
		sprep and moved > 0 and late == 0 and back == Vector2.ZERO and during != Vector2.ZERO and after_stop == Vector2.ZERO)

	# Klang 170: Zustand wie der Knoten-Treiber, Datei am Ort, Ende gibt den Spieler zurück
	var key = FACE_GFX.to_lower()
	var at = Transform3D(Basis(), Vector3(4, 0, 1))
	var made0 = int(m.sound_stats()[1])
	var hs = m.play(key, at)
	m.set_once(hs, true)
	var diff = 0
	var started = {}
	var file = ""
	var pos_ok = true
	var seen_at = [] # [Zeit, sound_info, Lage der GFX]
	for k in 70:
		m.advance(0.033)
		if not m.alive(hs):
			break
		seen_at.append([float(m.get_time(hs)), m.sound_info(hs, 0), m.placement(hs)])
	# Knoten-Treiber zu denselben Zeiten: je Zeit [Zeit, Wiederholung, fertig, Ort]
	var swant = _want("klang|" + FACE_GFX, [seen_at.map(func(x): return x[0])])
	for k in seen_at.size() if swant != null else 0:
		var info: Dictionary = seen_at[k][1]
		if k >= swant.size() or absf(swant[k][0] - seen_at[k][0]) > 0.01:
			diff += 1000 # andere Zeiten als beim Ablegen
			break
		if not swant[k][2] and int(info.get("wiederholung", -2)) != swant[k][1]:
			diff += 1
		if bool(info.get("aktiv", false)):
			started[int(info["wiederholung"])] = true
			file = str(info.get("datei", ""))
			pos_ok = pos_ok and (info["ort"] as Vector3).distance_to((seen_at[k][2] as Transform3D) * (swant[k][3] as Vector3)) < 1e-4
	var stats: PackedInt64Array = m.sound_stats()
	var hs2 = m.play(key, at)
	m.advance(0.033)
	var reused = int(m.sound_stats()[1]) == int(stats[1])
	m.stop(hs2)
	if not _no_values("klang|" + FACE_GFX, swant):
		_check("S3a: Klang %s: %d Zeiten, Wiederholung verschieden %d, gestartet %s, Datei %s, Ort %s, nach dem Ende [spielend, Spieler, Starts] %s (davon vor diesem Teil %d Spieler), wiederverwendet %s" % [
		FACE_GFX, seen_at.size(), diff, str(started.keys()), file.get_file(), pos_ok, str(stats), made0, reused],
		seen_at.size() > 20 and diff == 0 and started.has(0) and pos_ok and int(stats[0]) == 0 and int(stats[1]) >= 1
		and int(stats[2]) >= 1 and reused)

	# Loop-Kopie: dieselbe Datei mit IsLoop als Schleife, ohne als einmal
	var wav = AudioStreamWAV.new()
	wav.mix_rate = 22050
	wav.data = PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	var looped: AudioStreamWAV = FwGfx.loop_stream(wav, true)
	_check("S3a: Loop-Kopie %s, ohne Loop dieselbe Datei %s, zweimal dieselbe Kopie %s" % [looped.loop_mode == AudioStreamWAV.LOOP_FORWARD,
		FwGfx.loop_stream(wav, false) == wav, FwGfx.loop_stream(wav, true) == looped],
		looped != wav and looped.loop_mode == AudioStreamWAV.LOOP_FORWARD and FwGfx.loop_stream(wav, false) == wav
		and FwGfx.loop_stream(wav, true) == looped)
	m.release()
	m.free()
	parent.free()
	cam.free()

# S3b: Kurve der 125-Elemente gegen gfx_curve_path.gd, Beispiele übersetzt und im Manager mit Partikeln
func _check_s3b() -> void:
	var CurvePath = load("res://addons/PWE-Manager/GFX/gfx_curve_path.gd")
	var paths: Array = JSON.parse_string(FileAccess.get_file_as_string(SKILL_GFX))["gfx"]
	var n = 0
	var short = 0
	var worst = [0.0, 0.0, 0.0]
	var t0 = Time.get_ticks_msec()
	for p in paths:
		var file = Sources.gfx_file(str(p))
		if file == "":
			continue
		var m: Dictionary = ClassDB.class_call_static(CLASS, "read_gfx", "\n".join(Parser._decoder().read_lines(file)))
		for e in m.get("elements", []):
			if int(e["id"]) != 125:
				continue
			var verts = _curve_verts(e)
			if verts == null:
				continue
			n += 1
			var want: Dictionary = CurvePath.gen_path(verts)
			var got: Dictionary = ClassDB.class_call_static(CLASS, "curve_path", PackedVector3Array(verts))
			if want.is_empty() != got.is_empty():
				worst[0] = INF
				continue
			if want.is_empty():
				short += 1
				continue
			for i in (want["points"] as PackedVector3Array).size():
				worst[0] = maxf(worst[0], (want["points"][i] - got["points"][i]).length())
				worst[1] = maxf(worst[1], absf(want["ratios"][i] - got["ratios"][i]))
				worst[2] = maxf(worst[2], (want["dirs"][i] - got["dirs"][i]).length())
	_check("S3b: Kurve von %d 125-Elementen (%d mit < 3 Punkten) wie gfx_curve_path.gd: Ort bis %.7f, Anteil bis %.7f, Richtung bis %.7f (%d ms)" % [
		n, short, worst[0], worst[1], worst[2], Time.get_ticks_msec() - t0], n > 100 and worst[0] <= 1e-5 and worst[1] <= 1e-6
		and worst[2] <= 1e-5)
	var texts = _texts_with_subs(CURVE_GFX)
	var built: Dictionary = ClassDB.class_call_static(CLASS, "build_pack", texts)
	var mgr: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	mgr.add_pack(FwGfx.open_pack(built["data"]))
	root.add_child(mgr)
	mgr.set_process(false)
	var res = []
	var ok = true
	for p in CURVE_GFX:
		var key = p.to_lower()
		var prepared = FwGfx.prepare(mgr, key)
		var h = mgr.play(key, Transform3D.IDENTITY)
		mgr.set_time(h, 400.0)
		mgr.advance(0.0)
		var pts: PackedVector3Array = mgr.instance_points(h)
		var far = 0.0
		for q in pts:
			far = maxf(far, q.length())
		res.append("%s %d Partikel bis %.2f m" % [p.get_file(), pts.size(), far])
		ok = ok and prepared and pts.size() > 0 and far < 50.0
		mgr.stop(h)
	mgr.release()
	mgr.free()
	_check("S3b: Kurven-GFX im Manager: %s" % ", ".join(res), ok)

# Punkte der Kurve (CtrlType 110 ohne Keypoint) eines 125-Elements aus dem Modell, null ohne Kurve
static func _curve_verts(e: Dictionary):
	for item in e.get("lines", []):
		if not item.has("block") or str(item["block"]) != "ctrls":
			continue
		for c in item["items"]:
			if int(c.get("type", 0)) != 110:
				continue
			var count = 0
			var verts = []
			for kv in c.get("lines", []):
				if str(kv.get("k", "")) == "Count":
					count = int(str(kv["v"]))
				elif str(kv.get("k", "")) == "Pos":
					var a = str(kv["v"]).split(",")
					verts.append(Vector3(float(a[0]), float(a[1]), float(a[2])) if a.size() >= 3 else Vector3.ZERO)
			while verts.size() < count:
				verts.append(Vector3.ZERO)
			return verts.slice(0, count)
	return null

# S3d: Modell 160 über den Manager - Halter mit dem Modell-Treiber der Knoten, Lage und Aktion wie der Knoten-Treiber zur
# selben Zeit, nach dem Ende versteckt im Vorrat, beim nächsten Abspielen wiederverwendet
func _check_s3d() -> void:
	var texts = _texts_with_subs([MODEL_GFX])
	var built: Dictionary = ClassDB.class_call_static(CLASS, "build_pack", texts)
	var mgr: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	mgr.add_pack(FwGfx.open_pack(built["data"]))
	mgr.gpu_models = false # Vergleichsweg mit Haltern; auf der Grafikkarte: _check_models_gpu
	root.add_child(mgr)
	mgr.set_process(false)
	var key = MODEL_GFX.to_lower()
	var prepared = FwGfx.prepare(mgr, key)
	var place = Transform3D(Basis(Vector3.UP, 0.7), Vector3(5.0, 1.0, -2.0))
	var h = mgr.play(key, place)
	mgr.set_time(h, 400.0)
	mgr.advance(0.0)
	var holders: Array = mgr.model_nodes(h)
	var holder: Node3D = holders[0] if not holders.is_empty() else null
	var drv = holder.get_child(0).get_node_or_null("Model_GFX") if holder != null and holder.get_child_count() > 0 else null
	var want = _want("modell|" + MODEL_GFX, [place, 400.0]) # [Ort, Zeit der Aktion] des Knoten-Treibers
	var n_pos: Vector3 = want[0] if want != null else Vector3.INF
	var m_pos = drv.global_transform.origin if drv != null else Vector3.ZERO
	var n_anim = float(want[1]) if want != null else -1.0
	var m_anim = drv._player.current_animation_position if drv != null and drv._player != null else -2.0
	var shown = holder != null and holder.visible and drv != null and drv.visible and drv._model != null
	mgr.stop(h)
	var hidden = holder != null and not holder.visible
	var made = mgr.models_made()
	var h2 = mgr.play(key, place)
	mgr.set_time(h2, 100.0)
	mgr.advance(0.0)
	var again: Array = mgr.model_nodes(h2)
	var reused = not again.is_empty() and again[0] == holder and mgr.models_made() == made
	# Alte Modell-Dateien (Eiszapfen des Eispfeil-Frosts 冰刺: .smd 5 / .bon 5 / .ski 8; 狮子吼: Aktionen mit Spuren im
	# Skelett) wie der Client sie zur Laufzeit liest
	var imp = load("res://addons/PWE-Manager/ECM/ecm_importer.gd").new(Sources.data_root())
	imp.runtime = true
	var old_ok = []
	for mp in ["冰刺\\冰刺.SMD", "狮子吼效果\\狮子吼.SMD"]:
		var sc = imp.source_model(mp)
		var faces = 0
		var acts = []
		if sc != null:
			var inst = sc.instantiate()
			for mi in inst.find_children("*", "MeshInstance3D", true, false):
				if mi.mesh != null:
					for k in mi.mesh.get_surface_count():
						faces += mi.mesh.surface_get_array_len(k) if mi.mesh.surface_get_format(k) & Mesh.ARRAY_FORMAT_INDEX == 0 else mi.mesh.surface_get_array_index_len(k)
			for ap in inst.find_children("*", "AnimationPlayer", true, false):
				acts.append_array(ap.get_animation_list())
			inst.free()
		old_ok.append([mp.get_file(), faces, acts])
	_check("S3d: alte Modelle gelesen %s (Netz-Indizes, Aktionen)" % str(old_ok),
		old_ok[0][1] > 0 and old_ok[1][1] > 0 and old_ok[1][2].size() == 2)
	# Wie der exportierte Client ohne Spieldaten (Pfadverzeichnis P2f6): der Eispfeil-Frost 寒冰.gfx samt Unter-GFX nativ mit
	# den umgewandelten Texturen und dem Modell 冰刺 (Leiste EXPORT, Schritt GFX-Pakete wandelt fehlende um)
	var bare = load("res://addons/PWE-Manager/ECM/ecm_importer.gd").new("res://Stock-ohne-Spieldaten")
	bare.runtime = true
	var frost = "策划联入\\寒冰.gfx"
	var grp = FwGfx.new_manager()
	if grp == null or not grp.has(frost):
		print("NATIV-TEST: Hinweis  S3d ohne Spieldaten übersprungen: ", frost, " nicht in den GFX-Paketen (Leiste EXPORT)")
	else:
		var conv_tex = 0
		var all_tex = 0
		for p in [frost] + Array(grp.sub_paths(frost)):
			for info in grp.element_infos(p):
				if str(info.get("texture", "")) != "":
					all_tex += 1
					var src = imp.find_game_file("gfx/textures/" + str(info["texture"]))
					conv_tex += 1 if src != "" and imp.converted_texture(src) != "" else 0
		if conv_tex < all_tex:
			print("NATIV-TEST: Hinweis  S3d ohne Spieldaten übersprungen: %d von %d Texturen des Eispfeil-Frosts nicht umgewandelt (Leiste EXPORT)" % [all_tex - conv_tex, all_tex])
		else:
			var bare_ok = FwGfx.prepare(grp, frost, 0, Callable(bare, "source_texture"), Callable(), Callable(bare, "source_model"))
			var ice = bare.source_model("冰刺\\冰刺.SMD")
			_check("S3d: ohne Spieldaten (wie exportiert) Eispfeil-Frost nativ vorbereitet %s (%d Texturen umgewandelt geladen), Eiszapfen-Modell %s" % [
				str(bare_ok), all_tex, str(ice != null)], bare_ok and ice != null)
		grp.release()
	if grp != null:
		grp.free()
	_check("S3d: Modell im Manager (vorbereitet %s): Halter sichtbar %s, Lage %s = Knoten %s, Aktion %.3f = %.3f s; nach dem Ende versteckt %s, wieder benutzt %s (angelegt %d)" % [
		str(prepared), str(shown), str(m_pos), str(n_pos), m_anim, n_anim, str(hidden), str(reused), made],
		prepared and shown and m_pos.distance_to(n_pos) < 0.001 and absf(m_anim - n_anim) < 0.001 and hidden and reused)
	mgr.release()
	mgr.free()

const COPY_GFX = {"怪物/击中/冰封击中.gfx": 3, "怪物/通用/小飞船加速火.gfx": 3} # Kopien an Partikeln -> gezeigte bei 900 ms
const TORCH_GFX = "人物/技能/人类男火把动作.gfx" # ECModel 230: Fackel mit drei Flammen (CoGfx)
const MARK_GFX = "策划联入/猎手标记.gfx" # ECModel 230: nur eine GFX als Ereignis der Aktion
const WINGS_GFX = "人物/时装/巨人装备四级子效果.gfx" # ECModel 230: Flügel, viele Ereignisse, Blitze zwischen Haken
const PLANE_GFX = "程序联入/坐骑效果子二.gfx" # 2 x Partikel auf Modellflächen (122)
const PHYS_GFX = "怪物/技能/独眼巨怪技能1_脚下爆炸效果.gfx" # Physik-Partikel 220

func _check_s3k() -> void:
	var packs = GfxPacks.new()
	var data = []
	for p in [PLANE_GFX, PHYS_GFX]:
		var file = Sources.gfx_file(p)
		var text = "\n".join(Parser._decoder().read_lines(file))
		var full = packs.with_data(text, file, Sources.importer())
		var bare: Dictionary = ClassDB.class_call_static(CLASS, "compile_gfx", text)
		var ok = FwGfx.compile_text(full)
		data.append([full.count("\nRefPoint: "), full.count("\nPhysParams: "), bare["problems"].size(), ok["ok"], str(ok.get("problems", ""))])
	_check("S3k: Werte aus anderen Dateien - RefPoint %d (2 x 128), PhysParams %d; ohne sie abgelehnt (%d / %d Gründe), mit ihnen nativ %s / %s %s" % [
		data[0][0], data[1][1], data[0][2], data[1][2], data[0][3], data[1][3], str(packs.warnings)], data[0][0] == 256 and data[1][1] == 1
		and data[0][2] > 0 and data[1][2] > 0 and data[0][3] and data[1][3] and packs.warnings.is_empty())
	var texts = _texts_with_subs(COPY_GFX.keys() + [TORCH_GFX, MARK_GFX, WINGS_GFX])
	for p in [TORCH_GFX, MARK_GFX, WINGS_GFX]:
		texts.merge(_texts_with_subs(_ecm_gfx(p)))
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m.add_pack(FwGfx.open_pack(ClassDB.class_call_static(CLASS, "build_pack", texts)["data"]))
	root.add_child(m)
	m.set_process(false)
	for p in COPY_GFX:
		var prepared = FwGfx.prepare(m, p)
		var h = m.play(p, Transform3D.IDENTITY)
		for t in [100.0, 900.0]:
			m.set_time(h, t)
			m.advance(0.0)
		var shown = 0
		var ready = 0
		for k in m.dummy_kids(h, 0):
			if m.is_shown(k):
				shown += 1
				var hs = m.model_nodes(k)
				ready += 1 if hs.is_empty() or (hs[0] == null and not m.model_state(k, 0).is_empty()) or (hs[0] != null and hs[0].visible
					and hs[0].driver._model != null) else 0
		if m.dummy_kids(h, 0).is_empty(): # nur Decals, Gitter, Ringe: ganz im Shader (G5, copies.rs)
			shown = m.copy_stats()[0]
			ready = shown
		m.stop(h)
		_check("S3h: Kopien an Partikeln %s: vorbereitet %s, gezeigt %d (erwartet %d, bereit %d), nach stop laufend %d" % [p, prepared, shown,
			COPY_GFX[p], ready, m.live_count()], prepared and shown == COPY_GFX[p] and ready == shown and m.live_count() == 0)
	# Ablauf einer kombinierten Aktion (A3DCombActDynData): a einmal, b dreimal (Zeitachse springt zurück), c einmal
	var e = load("res://addons/PWE-Manager/Runtime/fw_gfx_ecm.gd").new()
	e._parts = [[&"a", 1000.0, 1, 0.0], [&"b", 500.0, 3, 1000.0], [&"c", 200.0, 1, 1500.0]]
	var line = []
	for t in [999.0, 1700.0, 2600.0, 5000.0]:
		var st = e._state(t)
		line.append([st["part"], st["loop"], int(st["line"])])
	e.loops = -1
	var again = e._state(2800.0)
	e.free()
	_check("S3k: Zeitachse der Aktion %s, endlos im zweiten Durchlauf %s" % [str(line), str(again)],
		line == [[0, 0, 999], [1, 1, 1200], [2, 0, 1600], [2, 0, 1700]] and again["whole"] == 1 and again["part"] == 0 and is_equal_approx(again["pos"], 100.0))
	# Fackel: drei CoGfx als Instanzen am bewegten Modell, Ende und Neubeginn mit demselben Halter
	var torch_ok = FwGfx.prepare(m, TORCH_GFX)
	var h1 = m.play(TORCH_GFX, Transform3D(Basis(Vector3.UP, 0.5), Vector3(3, 1, -2)))
	m.set_time(h1, 450.0)
	m.advance(0.0)
	await process_frame
	m.advance(0.016)
	var holder = m.model_nodes(h1)[0]
	var off = 0.0
	for c in holder._slots:
		off = maxf(off, c.global_transform.origin.distance_to(m.placement(c.handle).origin) if c.playing() else INF)
	var run = m.live_count()
	var pos = holder.driver._player.current_animation_position
	m.stop(h1)
	await process_frame
	var left = m.live_count()
	var h2 = m.play(TORCH_GFX, Transform3D.IDENTITY)
	m.advance(0.016)
	await process_frame
	var same = m.model_nodes(h2)[0] == holder and holder._slots.all(func(c): return c.playing())
	m.stop(h2)
	await process_frame
	_check("S3k: Fackel vorbereitet %s, %d CoGfx (laufend %d), Abstand zum Platz am Modell bis %.5f m, Aktion bei %.3f s; nach stop %d, wieder abgespielt %s, danach %d" % [
		torch_ok, holder._slots.size(), run, off, pos, left, same, m.live_count()], torch_ok and holder._slots.size() == 3 and run >= 4
		and off < 0.001 and absf(pos - 0.466) < 0.02 and left == 0 and same and m.live_count() == 0)
	# Zielmarke: die GFX kommt als Ereignis, je Durchlauf nur einmal; unsichtbar läuft sie weiter statt neu zu beginnen
	var mark_ok = FwGfx.prepare(m, MARK_GFX)
	var h3 = m.play(MARK_GFX, Transform3D.IDENTITY)
	for k in 4:
		m.advance(0.05)
		await process_frame
	var mh = m.model_nodes(h3)[0]
	var first = mh._live.map(func(l): return l[0])
	for k in 4:
		m.advance(0.05)
		await process_frame
	var still = mh._live.map(func(l): return l[0])
	m.fade_out(h3, 500.0)
	for k in 6:
		m.advance(0.05)
		await process_frame
	var faded = float(m.gfx_alpha(first[0])) if not first.is_empty() and m.alive(first[0]) else -1.0
	for k in 6:
		m.advance(0.05)
		await process_frame
	_check("S3k: Zielmarke vorbereitet %s, Ereignis läuft %s und startet nicht doppelt %s, blendet mit der GFX aus (Alpha %.2f), danach laufend %d" % [
		mark_ok, str(first), first == still, faded, m.live_count()], mark_ok and first.size() == 1 and first == still and faded > 0.0
		and faded < 0.6 and m.live_count() == 0)
	# Flügel: über die ganze Aktion alle Ereignisse, die Blitze bekommen beide Enden von ihren Haken
	var wings_ok = FwGfx.prepare(m, WINGS_GFX)
	var h4 = m.play(WINGS_GFX, Transform3D.IDENTITY)
	var fired = {}
	var ends = 0
	var wh = null
	for k in 120:
		m.advance(0.05)
		await process_frame
		wh = m.model_nodes(h4)[0] if not m.model_nodes(h4).is_empty() else wh
		for l in wh._live:
			fired[l[0]] = true
			ends = maxi(ends, l[3].size())
	var evs = wh.events.size()
	m.stop(h4)
	await process_frame
	_check("S3k: Flügel vorbereitet %s, Folge %s, %d Ereignisse, in 6 s %d gestartet, Blitz-Enden je Ereignis %d, nach stop laufend %d" % [wings_ok,
		str(wh.seq), evs, fired.size(), ends, m.live_count()], wings_ok and evs > 20 and fired.size() >= evs and ends == 2 and m.live_count() == 0)
	m.release()
	m.free()
	# wie der exportierte Client: die umgewandelte Szene (Leiste EXPORT, Schritt GFX-Pakete) statt der .ecm
	var imp = load("res://addons/PWE-Manager/ECM/ecm_importer.gd").new(Sources.data_root())
	imp.runtime = true
	var ecm = "Models\\特效用ECM\\巨人翅膀04\\巨人翅膀04.ecm"
	var conv: String = imp.converted_ecm(imp.find_game_file(ecm))
	if conv == "":
		print("NATIV-TEST: Hinweis  S3k umgewandeltes ECModel übersprungen: %s fehlt (Leiste EXPORT)" % ecm)
		return
	var sc: PackedScene = imp.source_ecm(ecm)["scene"]
	var seq = FwGfx.ecm_sequence(sc, "动作1")
	var params = 0
	for ev in FwGfx._root_meta(sc, "action_events", {}).get("动作1", []):
		params += ev.get("params", []).size()
	_check("S3k: Flügel aus der umgewandelten Szene %s, Folge %s, %d Blitz-Endpunkte" % [sc.resource_path, str(seq), params],
		sc.resource_path == conv and seq.get("base", []).size() == 5 and params > 0)

const NO_TEX_GFX = "人物/技能/刺客/刺客奇袭_第2次刀光效果.gfx" # Blitze mit 轨迹\\113轨迹.dds, das es in den Spieldaten nicht gibt

# Texturen, die nicht laden: alle vorhandenen (find_game_file) oder nur fehlende
class TexSource:
	var there = true
	func texture(_path: String) -> Texture2D:
		return null
	func find_game_file(rel: String) -> String:
		return "res://" + rel if there else ""

func _check_no_texture() -> void:
	var infos = [{"texture": "gibt\\es_nicht.dds", "blend_add": true, "z_off": false, "src_one": false, "priority": 0}]
	var src = TexSource.new()
	var broken = FwGfx.element_materials(infos, Callable(src, "texture"), true).size()
	src.there = false
	var white = FwGfx.element_materials(infos, Callable(src, "texture"), true)
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m.add_pack(FwGfx.open_pack(ClassDB.class_call_static(CLASS, "build_pack", _texts_with_subs([NO_TEX_GFX]))["data"]))
	var gone = Array(m.element_infos(NO_TEX_GFX)).filter(func(i): return Sources.importer().find_game_file("gfx/textures/"
		+ str(i["texture"]).replace("\\", "/")) == "").size()
	var ok = FwGfx.prepare(m, NO_TEX_GFX)
	m.release()
	m.free()
	_check("Fehlende Textur: vorhandene, die nicht lädt -> %d Materialien, nicht in den Spieldaten -> %d ohne TexFile; %s mit %d solchen Elementen nativ vorbereitet %s" % [
		broken, white.size(), NO_TEX_GFX, gone, ok], broken == 0 and white.size() == 1 and white[0].get_shader_parameter("TexFile") == null
		and gone > 0 and ok)

# GFX an den ECModels einer GFX: ihre CoGfx und die Ereignisse der gespielten Aktion
func _ecm_gfx(path: String) -> Array:
	var out = []
	var d: Dictionary = {}
	for line in Parser._decoder().read_lines(Sources.gfx_file(path)):
		var k = str(line).get_slice(": ", 0)
		if k in ["ECMPath", "ECMActName"]:
			d[k] = str(line).substr(k.length() + 2).strip_edges()
	var sc: PackedScene = Sources.ecm(d["ECMPath"])["scene"]
	for e in FwGfx._root_meta(sc, "action_events", {}).get(d["ECMActName"], []):
		if int(e["type"]) == 100:
			out.append(str(e["files"][0]).replace("\\", "/"))
	var inst = sc.instantiate()
	for n in inst.find_children("*", "", true, false):
		if n.has_meta(&"gfx_path"):
			out.append(str(n.get_meta(&"gfx_path")).replace("\\", "/"))
	inst.free()
	return out

# S3e: GFX ohne Elemente und Container mit einer Unter-GFX, die es in den Spieldaten nicht gibt, laufen nativ wie die Knoten:
# die leere zeichnet nichts und endet nicht von selbst; der Container legt für die fehlende Unter-GFX keine Kind-Instanz an
# (Glückssegen-Treffer des Werwolf-Priesters 狼人_牧师幸运赐福击中.gfx: 人物\技能\狼人\狼人_圣光护甲圣光子效果.gfx fehlt)
func _check_s3e() -> void:
	var grp = FwGfx.new_manager()
	if grp == null:
		_check("S3e: Effekt-Manager fehlt", false)
		return
	root.add_child(grp)
	grp.set_process(false)
	var imp = Sources.importer()
	var empty = "人物/技能/巨人/绝对反制子效果2.gfx"
	var blizz = "人物/击中/狼人_牧师幸运赐福击中.gfx"
	var missing = "人物\\技能\\狼人\\狼人_圣光护甲圣光子效果.gfx"
	var in_pack = grp.has(empty) and grp.has(blizz)
	var prep = in_pack and FwGfx.prepare(grp, empty, 0, Callable(imp, "source_texture"), Callable(), Callable(imp, "source_model")) \
		and FwGfx.prepare(grp, blizz, 0, Callable(imp, "source_texture"), Callable(), Callable(imp, "source_model"))
	var he = grp.play(empty, Transform3D.IDENTITY) if prep else -1
	var hb = grp.play(blizz, Transform3D.IDENTITY) if prep else -1
	grp.advance(0.2)
	var kids: PackedInt64Array = grp.kids(hb) if hb >= 0 else PackedInt64Array()
	for i in 50:
		grp.advance(0.2)
	var subs: PackedStringArray = grp.sub_paths(blizz) if in_pack else PackedStringArray()
	var gap = subs.find(missing)
	var no_kid = gap >= 0 and gap < kids.size() and kids[gap] == -1
	_check("S3e: leere GFX im Paket %s, nach 10 s noch da %s; Glückssegen-Treffer mit fehlender Unter-GFX vorbereitet %s, Kinder %s (Unter-GFX %s)" % [
		str(in_pack), str(he >= 0 and grp.alive(he)), str(prep), str(kids), str(subs)],
		in_pack and prep and grp.alive(he) and no_kid and not grp.has(missing))
	grp.release()
	grp.free()

# S3f: Pixel-Shader der .sdr nativ - die Element-Infos tragen .sdr / ShaderTex / PSConst, das Material bekommt dieselben Werte wie
# die Knoten (Dis_Mode, Dis_Tex, Dis_Keys) und der Shader nimmt die Elementzeit je Ecke (UV2.y) bzw. aus dem Partikel-Shader
func _check_s3f() -> void:
	var grp = FwGfx.new_manager()
	if grp == null:
		_check("S3f: Effekt-Manager fehlt", false)
		return
	var imp = Sources.importer()
	var decal = "人物/技能/狼人/刺客_封.gfx" # Decals mit 溶解边缘半透 (Modus 2)
	var part = "怪物/通用/死亡灰飞.gfx" # Partikel 123 mit 溶解 (Modus 1)
	var info_ok = false
	var mode = -1
	var tex_ok = false
	var code_ok = false
	var gpu_ok = false
	if grp.has(decal) and grp.has(part):
		for info in grp.element_infos(decal):
			if info.has("shader"):
				info_ok = str(info["shader"].get("sdr", "")).ends_with(".sdr") and not info["shader"].get("consts", []).is_empty()
				break
		var mats = FwGfx.element_materials(grp.element_infos(decal), Callable(imp, "source_texture"))
		for m in mats:
			var dm = m.get_shader_parameter("Dis_Mode") if m != null else null
			if dm != null and int(dm) > 0:
				mode = int(dm)
				tex_ok = m.get_shader_parameter("Dis_Tex") != null
				code_ok = "float dis_t = UV2.y;" in m.shader.code
				break
		var pm = FwGfx.element_materials(grp.element_infos(part), Callable(imp, "source_texture"), false, true)
		for m in pm:
			var dm = m.get_shader_parameter("Dis_Mode") if m != null else null
			if dm != null and int(dm) == 1:
				gpu_ok = "float dis_t = v_dis_t;" in m.shader.code
	_check("S3f: Pixel-Shader im Paket (Infos %s), Decal-Material Modus %d mit Muster %s, Zeit je Ecke %s; GPU-Partikel mit Zeit des Emitters %s" % [
		str(info_ok), mode, str(tex_ok), str(code_ok), str(gpu_ok)], info_ok and mode == 2 and tex_ok and code_ok and gpu_ok)
	grp.free()

# S3f Teil 2: Pixel-Shader an Modellen 160 - Lykan-Schatten 暗伤模型4.gfx (7 Modelle: 高光, Auflösen, streamlight) zu drei
# Zeiten: Dis_Time, Eps_C (c0..c4), Lage, Aktion und Farbe jedes Modell-Treibers unter den Haltern des Managers wie in der
# Knoten-GFX
const MODEL_PS_MS = [400.0, 1312.5, 2100.0]

func _check_s3f_models() -> void:
	var path = "人物/技能/狼人/暗伤模型4.gfx"
	var file = Sources.gfx_file(path)
	if file == "":
		_check("S3f Modelle: " + path + " fehlt in den Spieldaten", false)
		return
	var built: Dictionary = ClassDB.class_call_static(CLASS, "build_pack", {path.to_lower(): "\n".join(Parser._decoder().read_lines(file))})
	var mgr: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	mgr.add_pack(FwGfx.open_pack(built["data"]))
	mgr.gpu_models = false # Vergleichsweg mit Haltern
	root.add_child(mgr)
	mgr.set_process(false)
	var prepared = FwGfx.prepare(mgr, path.to_lower())
	# je Zeit und Modell-Treiber der Knoten [sichtbar, Dis_Time je Material, Eps_C je Material, Ort]
	var wkey = "modell_ps|" + path
	var want = await _want(wkey, [MODEL_PS_MS])
	var h = mgr.play(path.to_lower(), _place(mgr, path.to_lower())) if prepared else -1
	var worst = 0.0
	var compared = 0
	var with_ps = 0
	for i in MODEL_PS_MS.size() if want != null else 0:
		mgr.set_time(h, MODEL_PS_MS[i])
		mgr.advance(0.0)
		await process_frame
		await process_frame
		var nat = []
		for hn in mgr.model_nodes(h) if h >= 0 else []:
			if hn != null and hn.driver != null:
				nat.append(hn.driver)
		if want[i].size() != nat.size():
			worst = INF
			break
		for k in nat.size():
			var a: Array = want[i][k]
			var c = nat[k]
			if a[0] != (c.visible and c.get_parent().get_parent().visible) or a[1].size() != c._dis_mats.size() or a[2].size() != c._eps_mats.size():
				worst = INF
				continue
			compared += 1
			with_ps += 1 if not a[1].is_empty() or not a[2].is_empty() else 0
			for j in a[1].size():
				worst = maxf(worst, absf(float(a[1][j]) - float(c._dis_mats[j].get_shader_parameter("Dis_Time"))))
			for j in a[2].size():
				var ea: PackedVector4Array = a[2][j]
				var ec: PackedVector4Array = c._eps_mats[j][0].get_shader_parameter("Eps_C")
				for q in ea.size():
					worst = maxf(worst, (ea[q] - ec[q]).length() if q < ec.size() else INF)
			worst = maxf(worst, (a[3] as Vector3).distance_to(c.global_transform.origin))
	if not _no_values(wkey, want):
		_check("S3f Modelle: Lykan-Schatten vorbereitet %s, %d Modell-Zeitpunkte verglichen (%d mit Pixel-Shader), größte Abweichung Zeit / c0..c4 / Lage %.5f" % [
		str(prepared), compared, with_ps, worst], prepared and compared == 21 and with_ps >= 12 and worst < 0.001)
	mgr.release()
	mgr.queue_free()

# G5: Modelle 160 auf der Grafikkarte (fw_gfx_mesh.gd, gfxmodel.rs). Lage, Farbe, Element- und Aktionszeit gegen die Halter
# zu drei Zeiten; kein Modell-Knoten unter dem Manager; die gebackene Aktion gegen Skeleton3D + AnimationPlayer an den
# Knochen; alle Modelle der Fertigkeits-GFX ohne Halter und ohne Shader außerhalb der vorgewärmten Menge
const GPU_MODEL_GFX = ["怪物/技能/女战神跳跃起武器.gfx", "人物/技能/狼人/暗伤模型4.gfx", "人物/时装/矮人装备三级子效果.gfx"]
func _check_models_gpu() -> void:
	var MM = FwGfx.ModelMesh
	var texts = _texts_with_subs(GPU_MODEL_GFX)
	var pack = FwGfx.open_pack(ClassDB.class_call_static(CLASS, "build_pack", texts)["data"])
	var ms = []
	for gpu in [false, true]:
		var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
		m.add_pack(pack)
		m.gpu_models = gpu
		root.add_child(m)
		m.set_process(false)
		ms.append(m)
	var ok = true
	var worst = 0.0
	var worst_t = 0.0
	var compared = 0
	var moving = 0
	for p in GPU_MODEL_GFX:
		var hs = []
		for m in ms:
			ok = FwGfx.prepare(m, p) and ok
			hs.append(m.play(p, Transform3D(Basis(Vector3.UP, 0.7).scaled(Vector3.ONE * 1.3), Vector3(5, 1, -2))))
		for t in [150.0, 900.0, 2100.0]:
			for k in 2:
				ms[k].set_time(hs[k], t)
				ms[k].advance(0.0)
			var old: Array = ms[0].model_nodes(hs[0])
			for j in old.size():
				var st: Dictionary = ms[1].model_state(hs[1], j)
				var on = old[j] != null and old[j].visible and old[j].driver.visible
				if on == st.is_empty():
					ok = false
					continue
				if not on:
					continue
				compared += 1
				var d = old[j].driver
				var a: Transform3D = d.global_transform
				var b: Transform3D = st["lage"]
				worst = maxf(worst, a.origin.distance_to(b.origin))
				for e in 3:
					worst = maxf(worst, (a.basis[e] - b.basis[e]).length())
				if st["zeilen"] > 1: # eine Zeile = unbewegt, dort gibt es keine Zeit
					moving += 1
					worst_t = maxf(worst_t, absf(_row_time(ms[1], p, j, st) - d._player.current_animation_position))
		for k in 2:
			ms[k].stop(hs[k])
	var nodes = ms[1].find_children("*", "VisualInstance3D", true, false).size() + ms[1].models_made()
	_check("G5 Modelle: %d Zustände wie an den Haltern (Lage bis %.5f, %d bewegte Aktionen bis %.4f s), Modell-Knoten im Manager %d" % [compared, worst, moving, worst_t, nodes],
		ok and compared >= 20 and moving >= 8 and worst < 0.001 and worst_t < 0.002 and nodes == 0)
	for m in ms:
		m.release()
		m.free()
	# gebackene Knochen: Zeilen dazwischen gemischt wie im Shader
	var imp = load("res://addons/PWE-Manager/ECM/ecm_importer.gd").new(Sources.data_root())
	imp.runtime = true
	var err = 0.0
	var rows = 0
	var acts = 0
	for e in [["章鱼怪\\章鱼怪.SMD", "技能攻击1"], ["男矮人翅膀03\\男矮人翅膀03.SMD", "动作1"], ["蝙蝠\\蝙蝠.SMD", "飞行"]]:
		var r = _bake_error(imp.source_model(e[0]), e[1])
		err = maxf(err, r[0])
		rows += r[1]
		acts += 1 if r[1] > 1 else 0
	_check("G5 Modelle: %d gebackene Aktionen (%d Zeilen) gegen Skeleton3D, größter Fehler %.3f %% der Modellgröße" % [acts, rows, err * 100.0],
		acts == 3 and err < 0.003)
	# Bestand der Fertigkeits-GFX (Pakete der Leiste EXPORT)
	var grp = FwGfx.open_group("fertigkeiten")
	if grp == null:
		print("NATIV-TEST: Hinweis  G5 Modelle: Bestand übersprungen, keine GFX-Pakete (Leiste EXPORT)")
		return
	var warm = MM.warm_models().size()
	var known = MM._shaders.size()
	var one = FwGfx.new_manager()
	var n = 0
	var left = []
	for p in grp.paths():
		for info in one.model_infos(p):
			var sc = imp.source_model(info["path"]) if not info["ecm"] else null
			if sc == null:
				continue
			n += 1
			var data = {"RenderLayer": str(int(info["layer"])), "SrcBlend": "2" if info["src_one"] else "5"}
			data.merge(FwGfx.dissolve_data(info.get("shader", {})))
			if MM.build(info, sc, data, null) == null:
				left.append(info["path"])
	one.release()
	one.free()
	_check("G5 Modelle: %d Modell-Elemente der Fertigkeits-GFX, am Halter geblieben %s; %d vorgewärmte Shader, unterwegs neu %d" % [n, str(left),
		warm, MM._shaders.size() - known], n >= 40 and left.is_empty() and MM._shaders.size() == known)

# Zeit (s) in der Aktion zur Zeile der gebackenen Textur, die der Manager gerade zeichnet
func _row_time(m: Node3D, path: String, j: int, st: Dictionary) -> float:
	var info: Dictionary = m.model_infos(path)[j]
	var imp = load("res://addons/PWE-Manager/ECM/ecm_importer.gd").new(Sources.data_root())
	imp.runtime = true
	var baked = FwGfx.ModelMesh._model(imp.source_model(info["path"]), str(info["act"]).strip_edges())
	var times: PackedFloat32Array = baked.times
	var y = int(st["zeile"])
	return lerpf(times[y], times[mini(y + 1, times.size() - 1)], st["zeile"] - y)

# -> [größte Abweichung einer Ecke der Hüllbox je Knochen im Verhältnis zur Modellgröße, Zeilen]
func _bake_error(sc: PackedScene, act: String) -> Array:
	if sc == null:
		return [INF, 0]
	var r = sc.instantiate()
	var m = FwGfx.ModelMesh._bake(r, act, "")
	if m == null:
		r.free()
		return [INF, 0]
	var img: Image = m.tex.get_image()
	img.convert(Image.FORMAT_RGBAF)
	var data = img.get_data().to_float32_array()
	var w = img.get_width() * 4
	root.add_child(r)
	var sk: Skeleton3D = r.find_children("*", "Skeleton3D", true, false)[0]
	var ap: AnimationPlayer = r.find_children("*", "AnimationPlayer", true, false)[0]
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play(FwGfx.ModelMesh._match(ap, act))
	ap.pause()
	var mi: MeshInstance3D = r.find_children("*", "MeshInstance3D", true, false)[0]
	var size = maxf(mi.mesh.get_aabb().size.length() * 0.5, 0.01)
	var arrays = mi.mesh.surface_get_arrays(0)
	var err = 0.0
	for k in 12:
		var t = m.length * (k + 0.37) / 12.0
		ap.seek(t, true)
		var y1 = clampi(m.times.bsearch(t, false), 1, m.times.size() - 1)
		var f = clampf((t - m.times[y1 - 1]) / maxf(m.times[y1] - m.times[y1 - 1], 0.000001), 0.0, 1.0)
		var xf = []
		for b in mi.skin.get_bind_count():
			var bone = mi.skin.get_bind_bone(b)
			if bone < 0:
				bone = sk.find_bone(mi.skin.get_bind_name(b))
			var v = []
			for e in 12:
				v.append(lerpf(data[(y1 - 1) * w + b * 12 + e], data[y1 * w + b * 12 + e], f))
			xf.append([sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(b), Transform3D(Vector3(v[0], v[4], v[8]),
				Vector3(v[1], v[5], v[9]), Vector3(v[2], v[6], v[10]), Vector3(v[3], v[7], v[11]))])
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for q in range(0, vs.size(), maxi(1, vs.size() / 60)):
			var a = Vector3.ZERO
			var b = Vector3.ZERO
			for e in 4:
				var wt = arrays[Mesh.ARRAY_WEIGHTS][q * 4 + e]
				if wt > 0.0:
					a += xf[arrays[Mesh.ARRAY_BONES][q * 4 + e]][0] * vs[q] * wt
					b += xf[arrays[Mesh.ARRAY_BONES][q * 4 + e]][1] * vs[q] * wt
			err = maxf(err, a.distance_to(b) / size)
	r.free()
	return [err, m.times.size()]

# S3g: Pfad 110 an Keypoints - Container auf einer Kurve (饱和轰击聚气单个.gfx): Lage und Sichtbarkeit der Unter-GFX (Kind-
# Instanzen des Managers) wie die Knoten-Container (gfx_keypoint_eval.gd CurveMove) zu vier Zeiten
const PATH_MS = [100.0, 300.0, 600.0, 1000.0]

static func _place(m: Node3D, key: String) -> Transform3D: # Größe der GFX-Datei (DedaultScale), Ursprung
	return Transform3D(Basis.from_scale(Vector3.ONE * float(m.default_scale(key))), Vector3.ZERO)

func _check_s3g() -> void:
	var path = "人物/技能/火枪手/饱和轰击聚气单个.gfx"
	var texts = _texts_with_subs([path])
	var built: Dictionary = ClassDB.class_call_static(CLASS, "build_pack", texts)
	var mgr: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	mgr.add_pack(FwGfx.open_pack(built["data"]))
	root.add_child(mgr)
	mgr.set_process(false)
	var prepared = FwGfx.prepare(mgr, path.to_lower())
	var wkey = "pfad|" + path
	var want = await _want(wkey, [PATH_MS]) # je Zeit und Container der Knoten [sichtbar, Ort]
	var h = mgr.play(path.to_lower(), _place(mgr, path.to_lower())) if prepared else -1
	var worst = 0.0
	var moved = 0.0
	var seen = 0
	var first = Vector3.INF
	for i in PATH_MS.size() if want != null else 0:
		mgr.set_time(h, PATH_MS[i])
		mgr.advance(0.0)
		await process_frame
		await process_frame
		var kids: PackedInt64Array = mgr.kids(h) if h >= 0 else PackedInt64Array()
		for j in want[i].size():
			if not want[i][j][0]:
				continue
			var k = kids[j] if j < kids.size() else -1
			if k < 0 or not mgr.is_shown(k):
				worst = INF
				continue
			seen += 1
			var o = mgr.placement(k).origin
			worst = maxf(worst, o.distance_to(want[i][j][1]))
			if first == Vector3.INF:
				first = o
			moved = maxf(moved, o.distance_to(first))
	if not _no_values(wkey, want):
		_check("S3g: Container auf einem Pfad (vorbereitet %s): %d sichtbare Unter-GFX verglichen, auf dem Pfad %.2f m bewegt, größte Abweichung zu den Knoten %.6f m" % [
		str(prepared), seen, moved, worst], prepared and seen >= 4 and moved > 1.0 and worst < 0.0005)
	mgr.release()
	mgr.queue_free()

# S3g Teil 2: Decals auf Pfaden (CurveMove 110) wie das Original - Ankerpunkt der Fläche (OrgPt, bilinear aus den Ecken) und
# ihre Ausrichtung (100 / 102: Normale, mit RotFromView die senkrechte Kante = Z des Keypoints) gegen gfx_keypoint_eval.gd über
# die Keypoints der Knoten (create_id_130.gd _build_keypoints, dieselbe Rechnung wie bei den Containern, Modellen und Lichtern
# der Knoten); die Knoten-Decals selbst verschieben auf dem Pfad nur gerade zwischen den Punkten
func _check_s3g2() -> void:
	var KP = preload("res://addons/PWE-Manager/GFX/gfx_keypoint_eval.gd")
	var compared = 0
	var dirs = 0
	var decals = 0
	var worst = 0.0
	var worst_dir = 1.0
	var moved = 0.0
	var ok = true
	for path in PATH_DECAL_GFX:
		var file = Sources.gfx_file(path)
		var c = FwGfx.compile_text("\n".join(Parser._decoder().read_lines(file)))
		if not c["ok"]:
			_check("S3g Teil 2: %s übersetzbar %s" % [path, str(c["problems"])], false)
			ok = false
			continue
		var native = FwGfx.spawn(c["data"])
		native.playing = false
		root.add_child(native)
		var wkey = "keypoints|" + path
		var want = _want(wkey) # je Element [Art, Name, Werte der Datei, Keypoints für gfx_keypoint_eval.gd]
		if _no_values(wkey, want):
			ok = ok and _values.has(wkey)
			native.queue_free()
			continue
		var di = -1
		var fi = -1
		for el in want:
			var data: Dictionary = el[2]
			fi += 1
			var id: int = el[0]
			if id < 100 or id > 102 or str(data.get("IsDummy", "0")).strip_edges() == "1":
				continue
			di += 1
			var kps: Array = el[3]
			var has = false
			for k in kps:
				for ct in k["ctrls"]:
					has = has or int(ct["type"]) == 110
			if not has:
				continue
			decals += 1
			var u = 1.0 - float(data.get("OrgPt_1", 0.5))
			var v = 1.0 - float(data.get("OrgPt_2", 0.5))
			var from_view = str(data.get("RotFromView", "0")).strip_edges() == "1"
			var flat = id != 101 and not from_view
			var start = float(data.get("StartTime", 0.0))
			var span0 = float(kps[0]["time_span"])
			var first = Vector3.INF
			for f in [0.05, 0.3, 0.55, 0.8, 0.98]:
				var t = start + span0 * f
				native.time_ms = t
				native.update_now()
				var corners: PackedVector3Array = native.element_corners(di)
				if corners.is_empty():
					continue
				# Ecken 0 - 3 zu den Bildkoordinaten (0, 0), (1, 0), (1, 1), (0, 1); der Anker liegt bei (1 - OrgPt)
				var mid = corners[0] * (1.0 - u) * (1.0 - v) + corners[1] * u * (1.0 - v) + corners[2] * u * v + corners[3] * (1.0 - u) * v
				var st: Dictionary = KP.evaluate(kps, t - start)
				compared += 1
				# Versatz der Fläche: Elementnummer * 1 mm (compile.rs, wie die Knoten)
				worst = maxf(worst, maxf(0.0, mid.distance_to(st["pos"]) - 0.001 * (fi + 1)))
				if first == Vector3.INF:
					first = mid
				moved = maxf(moved, mid.distance_to(first))
				var z = (st["dir"] as Quaternion) * Vector3(0.0, 0.0, 1.0)
				if flat:
					var n = (corners[1] - corners[0]).cross(corners[3] - corners[0]).normalized()
					worst_dir = minf(worst_dir, absf(n.dot(z)))
					dirs += 1
				elif from_view and id == 100 and (corners[3] - corners[0]).length() > 0.001:
					worst_dir = minf(worst_dir, absf((corners[3] - corners[0]).normalized().dot(z)))
					dirs += 1
		native.queue_free()
	_check("S3g Teil 2: %d Decals auf Pfaden zu %d Zeiten gegen die Keypoint-Rechnung der Knoten, auf dem Pfad bis %.2f m bewegt, größte Abweichung %.6f m, Ausrichtung (%d Zeiten) mindestens %.6f" % [
		decals, compared, moved, worst, dirs, worst_dir], ok and decals >= 8 and compared >= 35 and moved > 0.5 and worst < 0.0005 and dirs >= 30 and worst_dir > 0.9999)

# Bänder 110 wie das Original (A3DTrail hängt je Tick ein Stück an der Lage des Keypoint-Zustands an): Mitte und Kante des neuesten
# Stücks gegen gfx_keypoint_eval.gd über die Keypoints der Knoten - Pfade 110 (S3g), Bahnen, Farb- / Breiten-Stufen, mehrere und
# endlose Keypoints; Kante = Richtung * Rad_2D um Z * (OrgPos1 - OrgPos2) * Scale. Die Stücke kommen aus der Tabelle
# (ribbon.rs build_table: höchstens 0,1 % der Größe daneben)
func _check_ribbon_pieces() -> void:
	var KP = preload("res://addons/PWE-Manager/GFX/gfx_keypoint_eval.gd")
	var v3 = func(v) -> Vector3:
		if typeof(v) == TYPE_VECTOR3:
			return v
		var f = str(v).split_floats(",")
		return Vector3(f[0], f[1], f[2]) if f.size() >= 3 else Vector3.ZERO
	var ribbons = 0
	var paths = 0
	var calc = 0
	var forever = 0
	var compared = 0
	var worst = 0.0
	var worst_edge = 0.0
	var moved = 0.0
	var ok = true
	for path in PATH_RIBBON_GFX + TRAIL_GFX:
		var file = Sources.gfx_file(path)
		var c = FwGfx.compile_text("\n".join(Parser._decoder().read_lines(file)))
		if not c["ok"]:
			_check("Bänder 110: %s übersetzbar %s" % [path, str(c["problems"])], false)
			ok = false
			continue
		var native = FwGfx.spawn(c["data"])
		native.playing = false
		root.add_child(native)
		var counts: PackedInt32Array = native.kind_counts()
		var off = counts[0] + counts[1] + counts[2]
		var wkey = "keypoints|" + path
		var want = _want(wkey) # je Element [Art, Name, Werte der Datei, Keypoints für gfx_keypoint_eval.gd]
		if _no_values(wkey, want):
			ok = ok and _values.has(wkey)
			native.queue_free()
			continue
		var ri = -1
		for el in want:
			var data: Dictionary = el[2]
			if el[0] != 110 or str(data.get("IsDummy", "0")).strip_edges() == "1":
				continue
			var kps: Array = el[3]
			if kps.is_empty():
				continue
			ri += 1
			var has = false
			var calc_dir = false
			var span = 0.0
			var endless = false
			for k in kps:
				var ts = float(k["time_span"])
				if ts < 0.0:
					endless = true
				elif ts > 0.0:
					span += ts
				for ct in k["ctrls"]:
					if int(ct["type"]) == 110:
						has = true
						calc_dir = calc_dir or bool(ct["calc_dir"])
			if (not endless and span <= 0.0) or str(data.get("BindEle", "")).strip_edges() != "":
				continue
			ribbons += 1
			paths += int(has)
			calc += int(calc_dir)
			forever += int(endless)
			if endless:
				span += 4000.0
			var start = float(data.get("StartTime", 0.0))
			var o1: Vector3 = v3.call(data.get("OrgPos1", "0, 0, 0"))
			var o2: Vector3 = v3.call(data.get("OrgPos2", "0, 0, 0"))
			var first = Vector3.INF
			var far = 0.0
			var off_mid = 0.0
			var off_edge = 0.0
			for k in 12:
				var t = span * (0.03 + 0.08 * k)
				native.time_ms = start + t
				native.update_now()
				var corners: PackedVector3Array = native.element_corners(off + ri)
				var n = corners.size()
				if n < 4:
					continue
				# neuestes Stück: Ecken 2 (OrgPos1) und 3 (OrgPos2) des letzten Vierecks
				var a = corners[n - 2]
				var z = corners[n - 1]
				var st: Dictionary = KP.evaluate(kps, t)
				var rot = (st["dir"] as Quaternion).normalized() * Quaternion(Vector3.BACK, float(st["rad"]))
				var mid = rot * ((o1 + o2) * 0.5) + (st["pos"] as Vector3)
				compared += 1
				off_mid = maxf(off_mid, ((a + z) * 0.5).distance_to(mid))
				off_edge = maxf(off_edge, (a - z).distance_to(rot * (o1 - o2) * float(st["scale"])))
				if first == Vector3.INF:
					first = mid
				far = maxf(far, maxf(mid.distance_to(first), (o1 - o2).length() * absf(float(st["scale"]))))
			moved = maxf(moved, far)
			worst = maxf(worst, off_mid / maxf(far, 0.1))
			worst_edge = maxf(worst_edge, off_edge / maxf(far, 0.1))
			if maxf(off_mid, off_edge) / maxf(far, 0.1) > 0.01:
				print("  Band %s Element %s: Mitte %.4f, Kante %.4f m bei %.2f m Größe" % [path, el[1], off_mid, off_edge, far])
		native.queue_free()
	_check("Bänder 110: %d Bänder (%d auf Pfaden, %d mit CalcDir, %d endlos) zu %d Zeiten gegen die Keypoint-Rechnung der Knoten, bis %.2f m groß, größte Abweichung der Mitte %.3f %%, der Kante %.3f %% der Größe" % [
		ribbons, paths, calc, forever, compared, moved, worst * 100.0, worst_edge * 100.0],
		ok and ribbons >= 60 and paths >= 20 and calc >= 4 and forever >= 5 and compared >= 500 and moved > 0.5 and worst < 0.01 and worst_edge < 0.01)

# DummyEle: Kopien an den Partikeln gegen die Rechnung des Knoten-Treibers (CPU-Weg von gfx_dummy_particles.gd tick)
const DUMMY_STEPS = 60

static func _dummy_ms(k: int, length: float) -> float:
	return k * length * 2.0 / DUMMY_STEPS + 0.37

func _check_dummies() -> void:
	var texts = _texts_with_subs(DUMMY_GFX)
	var built: Dictionary = ClassDB.class_call_static(CLASS, "build_pack", texts)
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m.add_pack(FwGfx.open_pack(built["data"]))
	root.add_child(m)
	m.gpu_copies = false # die Rechnung je Kopie, an Kind-Instanzen abzulesen
	m.set_process(false)
	for path in DUMMY_GFX:
		var key = path.to_lower()
		var prepared = FwGfx.prepare(m, key)
		var length = maxf(3000.0, float(m.loop_length_ms(key)) * float(m.file_speed(key)))
		var wkey = "kopien|" + path
		# je Zeit und Emitter {Platz: PackedFloat32Array [Lage (12), Zeit, Alpha]} der sichtbaren Kopien
		var want = _want(wkey, [length, DUMMY_STEPS, _place(m, key)])
		if _no_values(wkey, want):
			continue
		var h = m.play(key, _place(m, key))
		var worst = [0.0, 0.0, 0.0]
		var mism = 0
		var on = 0
		var slots = 0
		for k in DUMMY_STEPS:
			m.set_time(h, _dummy_ms(k, length))
			m.advance(0.0)
			for n in want[k].size():
				var kids: PackedInt64Array = m.dummy_kids(h, n)
				slots = maxi(slots, kids.size())
				var seen: Dictionary = want[k][n]
				for i in seen: # mehr Kopien als Plätze
					mism += 1 if i >= kids.size() else 0
				for i in kids.size():
					if seen.has(i) != bool(m.is_shown(kids[i])):
						mism += 1
						continue
					if not seen.has(i):
						continue
					on += 1
					var row: PackedFloat32Array = seen[i]
					worst[0] = maxf(worst[0], _xf_diff(_xf_of(row, 0), m.placement(kids[i])))
					worst[1] = maxf(worst[1], absf(row[12] - float(m.get_time(kids[i]))))
					worst[2] = maxf(worst[2], absf(row[13] - float(m.gfx_alpha(kids[i]))))
		var live = m.live_count()
		m.stop(h)
		var after = m.live_count()
		_check("DummyEle %s: vorbereitet %s, %d Emitter, %d Plätze, %d Kopien gezeigt, sichtbar verschieden %d, Lage bis %.5f, Zeit bis %.3f ms, Alpha bis %.5f; laufend %d -> nach stop %d" % [
			path, prepared, want[0].size(), slots, on, mism, worst[0], worst[1], worst[2], live, after],
			prepared and want[0].size() > 0 and on > 0 and mism == 0 and worst[0] <= 2e-3 and worst[1] <= 0.05
			and worst[2] <= 1e-4 and after == 0)
	m.release()
	m.free()

# G5: Decals, Gitter und Ringe der Kopien im Shader (copies.rs) - gleich viele Kopien wie Kind-Instanzen, die es nur noch gibt, wo
# die Unter-GFX mehr enthält (Partikel ...); mehrere GFX teilen sich eine Zeile je Element; nach stop ist nichts übrig
func _check_copies() -> void:
	var built: Dictionary = ClassDB.class_call_static(CLASS, "build_pack", _texts_with_subs(SHADER_COPY_GFX.keys()))
	var mgrs = []
	for on in [true, false]:
		var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
		m.gpu_copies = on
		m.add_pack(FwGfx.open_pack(built["data"]))
		root.add_child(m)
		m.set_process(false)
		mgrs.append(m)
	for path in SHADER_COPY_GFX:
		var key = path.to_lower()
		var hs = [[], []]
		var ok = true
		for k in 2:
			ok = FwGfx.prepare(mgrs[k], key) and ok
			for n in 3:
				hs[k].append(mgrs[k].play(key, Transform3D(Basis.IDENTITY, Vector3(n * 2.0, 0, 0))))
		var other = 0
		var top = 0
		var usec = [0, 0]
		var length = maxf(1500.0, float(mgrs[0].loop_length_ms(key)))
		for s in 60:
			for k in 2:
				for h in hs[k]:
					mgrs[k].set_time(h, s * length / 40.0)
				mgrs[k].advance(0.0)
				usec[k] += int(mgrs[k].last_update_usec())
			var shown = 0
			for h in hs[1]:
				for kid in _all_dummy_kids(mgrs[1], h):
					shown += int(mgrs[1].is_shown(kid))
			top = maxi(top, shown)
			other += int(shown != int(mgrs[0].copy_stats()[0]))
		var kids = [_all_dummy_kids(mgrs[0], hs[0][0]).size(), _all_dummy_kids(mgrs[1], hs[1][0]).size()]
		for k in 2:
			for h in hs[k]:
				mgrs[k].stop(h)
			mgrs[k].advance(0.0)
		_check("Kopien im Shader %s: vorbereitet %s, bis %d Kopien, Bilder mit anderer Zahl %d, Kind-Instanzen je GFX %d statt %d, Prozessor je Bild %d statt %d µs, nach stop %d Kopien / %d Instanzen" % [
			path, ok, top, other, kids[0], kids[1], usec[0] / 60, usec[1] / 60, mgrs[0].copy_stats()[0], mgrs[0].live_count()],
			ok and top > 0 and other == 0 and kids[1] > 0 and (kids[0] > 0) == bool(SHADER_COPY_GFX[path])
			and mgrs[0].copy_stats()[0] == 0 and mgrs[0].live_count() == 0)
	for m in mgrs:
		m.release()
		m.free()

# Kind-Instanzen an den Partikeln aller Emitter einer Instanz
func _all_dummy_kids(m: Node3D, h: int) -> Array:
	var out = []
	for n in 16:
		out.append_array(Array(m.dummy_kids(h, n)))
	return out

# Bänder 110: Spur an einem bewegten Knoten (Lage-Geschichte), Warp-Band und Warp-Blitz nativ (S3j)
func _check_ribbons() -> void:
	var c = FwGfx.compile_path(RIBBON_GFX)
	var text = "\n".join(Parser._decoder().read_lines(Sources.gfx_file(RIBBON_GFX)))
	var warp = FwGfx.compile_text(text.replace("Warp: 0", "Warp: 1"))
	if not c["ok"]:
		_check("Band %s übersetzbar %s" % [RIBBON_GFX, str(c["problems"])], false)
		return
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m.add_pack(FwGfx.open_pack(ClassDB.class_call_static(CLASS, "build_pack", {RIBBON_GFX: text})["data"]))
	root.add_child(m)
	m.set_process(false)
	var prepared = FwGfx.prepare(m, RIBBON_GFX)
	var moving = Node3D.new()
	var still = Node3D.new()
	still.position = Vector3(0, 0, 30)
	root.add_child(moving)
	root.add_child(still)
	var hm = m.play_on_node(RIBBON_GFX, moving, Transform3D.IDENTITY)
	var hs = m.play_on_node(RIBBON_GFX, still, Transform3D.IDENTITY)
	for k in 20:
		moving.position.x += 5.0 * 0.02
		m.advance(0.02)
	var spread = func(pts: PackedVector3Array, ref: float) -> Array:
		var lo = INF
		var hi = -INF
		for p in pts:
			lo = minf(lo, p.x - ref)
			hi = maxf(hi, p.x - ref)
		return [lo, hi]
	var pm: PackedVector3Array = m.instance_points(hm)
	var ps: PackedVector3Array = m.instance_points(hs)
	var sm = spread.call(pm, moving.position.x)
	var ss = spread.call(ps, still.position.x)
	m.release()
	m.free()
	moving.free()
	still.free()
	# S3j: Warp an Bändern nativ (Element mit warp, Zeichenrang zuerst); Blitze mit "Warp: 1" zeichnen wie das Original normal
	var warp_info = func(c2: Dictionary) -> Array:
		var out = [false, 0]
		if c2["ok"]:
			var pl: Node3D = FwGfx.spawn(c2["data"])
			for i in pl.element_count():
				var info: Dictionary = pl.element_info(i)
				if bool(info.get("warp", false)):
					out = [true, int(info.get("priority", 0))]
			pl.free()
		return out
	var wb = warp_info.call(warp)
	var lt = FwGfx.compile_path(WARP_LTN_GFX)
	var wl = warp_info.call(lt)
	_check("Band %s: vorbereitet %s, bewegt (2 m in 0,4 s) %d Ecken von %.2f bis %.2f m zur GFX, stehend %d Ecken %.2f bis %.2f m; Warp-Band nativ %s %s (Element mit warp %s, Rang %d), Blitz mit Warp 1 %s nativ %s (warp %s - erwartet nein, Rang %d)" % [
		RIBBON_GFX, prepared, pm.size(), sm[0], sm[1], ps.size(), ss[0], ss[1], warp["ok"], str(warp["problems"]), wb[0], wb[1],
		WARP_LTN_GFX, lt["ok"], wl[0], wl[1]],
		prepared and pm.size() > 0 and ps.size() > 0 and sm[0] < ss[0] - 1.5 and warp["ok"] and wb[0] and wb[1] == -128
		and lt["ok"] and not wl[0])

# Warp wie das Original (gfx_parser.gd warp_fragment): Stärke je Art, Bildschirm-Warp, ohne Nebel, Ringe / Blitze normal,
# Textur mit kurzer Mipmap-Kette
func _check_warp_original() -> void:
	# nativ: element_info warp / warp_tl je Art
	var infos = func(path: String) -> Array:
		var out = []
		var c = FwGfx.compile_path(path)
		if c["ok"]:
			var pl: Node3D = FwGfx.spawn(c["data"])
			for i in pl.element_count():
				out.append(pl.element_info(i))
			pl.free()
		return out
	var kinds = func(list: Array) -> Array: # [Art, warp, warp_tl] der Elemente mit Warp-Angabe
		var out = []
		for info in list:
			if bool(info.get("warp", false)):
				out.append([int(info.get("kind", 0)), true, bool(info.get("warp_tl", false))])
		return out
	var speed = kinds.call(infos.call(SPEED_GFX))
	var medi = kinds.call(infos.call(MEDITATION_GFX))
	var d101 = kinds.call(infos.call(WARP_101_GFX))
	var d100 = kinds.call(infos.call(WARP_100_GFX))
	var ring = infos.call(WARP_RING_GFX)
	var ring_warp = ring.filter(func(i): return bool(i.get("warp", false)))
	_check("Warp wie das Original nativ: Treibwind %s (2D-Partikel: Bildschirm), Meditation %s (3D-Partikel 124), Decal 101 %s, Decal 100 %s, Ring mit Warp 1: %d Elemente, davon mit warp %d" % [
		str(speed), str(medi), str(d101), str(d100), ring.size(), ring_warp.size()],
		speed == [[123, true, true]] and not medi.is_empty() and medi.all(func(x): return x[0] == 124 and not x[2])
		and d101.any(func(x): return x[0] == 101 and x[2]) and not d100.is_empty() and d100.all(func(x): return x[0] == 100 and not x[2])
		and ring.size() > 0 and ring_warp.is_empty())
	# Shader: ohne Nebel, Bildschirm-Warp aus den Ecken in UV2 bzw. im Partikel-Shader aus Größe und Tiefe
	var s3d = FwGfx.shader(false, false, true, false).code
	var stl = FwGfx.shader(false, false, true, true).code
	var sp = FwGfx.particle_shader(false, false, true).code
	var sp0 = FwGfx.particle_shader(false, false, false).code
	var fog_off = "FOG = vec4(0.0)"
	_check("Warp-Shader: 3D ohne Nebel %s / ohne Bildschirm-Rechnung %s, Bildschirm aus UV2 %s, GPU-Partikel %s (ohne Warp ohne %s), vorgewärmt %d Varianten" % [
		fog_off in s3d, not "dFdx" in s3d, "dFdx(UV2.x)" in stl and "warp_tl(" in stl and fog_off in stl,
		"v_warp = tl_half.x >= 0.0" in sp and "PROJECTION_MATRIX" in sp and fog_off in sp, not "tl_half" in sp0,
		FwGfx.warm_materials().size()],
		fog_off in s3d and not "dFdx" in s3d and "dFdx(UV2.x)" in stl and "warp_tl(" in stl and fog_off in stl
		and "v_warp = tl_half.x >= 0.0" in sp and "PROJECTION_MATRIX" in sp and not "tl_half" in sp0 and not "v_warp" in sp0
		and FwGfx.warm_materials().size() == 8)
	# Textur mit 5 von 10 Mipmap-Stufen (vorher "fehlt"): lädt, und das fallende Wasser ist mit strengen Texturen nativ
	var tex = Sources.texture(FALL_TEX)
	var fall = FwGfx.compile_path(FALL_GFX)
	var mats = []
	if fall["ok"]:
		var pl: Node3D = FwGfx.spawn(fall["data"])
		var list = []
		for i in pl.element_count():
			list.append(pl.element_info(i))
		pl.free()
		mats = FwGfx.element_materials(list, Callable(), true)
	_check("Warp-Textur %s: %s; %s nativ %s %s, Materialien (streng) %d" % [FALL_TEX, str(tex.get_size()) if tex != null else "fehlt",
		FALL_GFX, fall["ok"], str(fall["problems"]), mats.size()], tex != null and tex.get_size() == Vector2(256, 512) and fall["ok"] and mats.size() > 0)

# Texte der GFX samt aller Unter-GFX (Container, Dummies) über alle Ebenen: {Pfad klein: Text}
func _texts_with_subs(paths: Array) -> Dictionary:
	var texts = {}
	var todo: Array = paths.duplicate()
	while not todo.is_empty():
		var p = str(todo.pop_back())
		var key = p.replace("\\", "/").to_lower()
		if texts.has(key) or Sources.gfx_file(p) == "":
			continue
		texts[key] = "\n".join(Parser._decoder().read_lines(Sources.gfx_file(p)))
		todo.append_array(Array(ClassDB.class_call_static(CLASS, "compile_gfx", texts[key])["subs"]))
	return texts

# Container der Knoten (tree: [Eltern-Eintrag, Nummer in kids(), hat Unter-GFX]) und Kind-Instanzen paaren: [Griff, Eintrag, Ebene]
func _pair_containers(m: Node3D, h: int, tree: Array) -> Array:
	var out = []
	var at = [] # je Eintrag [Griff, Ebene]
	for i in tree.size():
		var up = [h, -1] if tree[i][0] < 0 else at[tree[i][0]]
		var kids: PackedInt64Array = m.kids(up[0]) if up[0] >= 0 else PackedInt64Array()
		var kid = kids[tree[i][1]] if tree[i][1] < kids.size() else -1
		at.append([kid, up[1] + 1])
		if kid >= 0 or tree[i][2]: # sonst beide ohne Unter-GFX (fehlt, zu tief, Kreis); nur einer mit: fällt als sichtbar verschieden auf
			out.append([kid, i, up[1] + 1])
	return out

func _max_level(pairs: Array) -> int:
	var l = 0
	for pr in pairs:
		l = maxi(l, int(pr[2]) + 1)
	return l

func _xf_diff(a: Transform3D, b: Transform3D) -> float:
	return maxf(a.origin.distance_to(b.origin), maxf((a.basis.x - b.basis.x).length(), maxf((a.basis.y - b.basis.y).length(),
		(a.basis.z - b.basis.z).length())))

# C1a: Effekt-Manager ohne Fenster (Zeichnen prüft native_compare.gd)
func _check_manager() -> void:
	var texts = {}
	for path in COMPARE.GFX_LIST:
		texts[path] = "\n".join(Parser._decoder().read_lines(Sources.gfx_file(path)))
	var pack = FwGfx.open_pack(ClassDB.class_call_static(CLASS, "build_pack", texts)["data"])
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m.add_pack(pack)
	root.add_child(m)
	m.set_process(false) # Zeit nur über advance()
	var path: String = COMPARE.GFX_LIST[COMPARE.BENCH_GFX]
	var prepared = FwGfx.prepare(m, path)
	var not_native = FwGfx.prepare(m, NOT_NATIVE)
	var h1 = m.play(path, Transform3D.IDENTITY)
	var first = m.meshes_created()
	m.stop(h1)
	var h2 = m.play(path, Transform3D.IDENTITY)
	var reused = m.meshes_created() == first
	_check("Manager: vorbereitet %s (nicht nativ abgelehnt %s), Griffe %d / %d, zweites Abspielen ohne neues Netz %s, alter Griff tot %s" % [
		prepared, not not_native, h1, h2, reused, not m.alive(h1)],
		prepared and not not_native and h1 >= 0 and h2 >= 0 and h1 != h2 and reused and not m.alive(h1) and m.alive(h2))
	m.stop(h2)
	# C3: Platz in den Bündeln (je Material eins); reserve sichert ihn für weitere Instanzen
	var made = m.reserve(path, RESERVE_N)
	var before = m.meshes_created()
	var hs = []
	for i in RESERVE_N:
		hs.append(m.play(path, Transform3D(Basis(), Vector3(i * 0.5, 0, 0))))
	var after_n = m.meshes_created()
	hs.append(m.play(path, Transform3D.IDENTITY))
	m.advance(0.0)
	var elements = m.element_infos(path).size()
	_check("Bündel: %d (je Material, %d Elemente), reserve vergrößert %d, %d Abspielen ohne neues Netz %s, das nächste vergrößert %s; %d laufend in %d Zeichenaufrufen" % [
		m.batch_count(), elements, made, RESERVE_N, after_n == before, m.meshes_created() > before, m.live_count(), m.last_draw_count()],
		made == m.batch_count() and m.batch_count() <= elements and after_n == before and m.meshes_created() > before
		and m.live_count() == RESERVE_N + 1 and m.last_draw_count() > 0 and m.last_draw_count() <= m.batch_count())
	m.clear()
	# einmal abspielen: endet nach dem spätesten Element
	var end = float(m.end_ms(path))
	var speed = float(m.file_speed(path))
	# Länge eines Durchlaufs (attach_for) wie die Knoten-GFX (gfx_data_node.gd player_length_ms)
	var node_len = _want("laenge|" + path)
	if not _no_values("laenge|" + path, node_len):
		_check("Durchlauf: %.0f ms, Knoten-GFX %.0f ms" % [float(m.loop_length_ms(path)), node_len],
			node_len > 0.0 and absf(float(m.loop_length_ms(path)) - node_len) < 0.5)
	var h = m.play(path, Transform3D.IDENTITY)
	m.set_once(h, true)
	var done0 = m.finished_count()
	m.advance(end / speed / 1000.0 * 0.5)
	var mid = m.alive(h)
	m.advance(end / speed / 1000.0 * 0.6)
	_check("Einmal abspielen: Ende %.0f ms (Tempo %.2f), zur Hälfte läuft %s, danach fertig %s" % [end, speed, mid, not m.alive(h)],
		end > 0.0 and end != INF and mid and not m.alive(h) and m.finished_count() == done0 + 1)
	# Bindung an einen Knoten und einen Knochen
	var holder = Node3D.new()
	root.add_child(holder)
	holder.position = Vector3(3, 1, -2)
	var local = Transform3D(Basis.from_euler(Vector3(0, 0.5, 0)), Vector3(0, 1.5, 0.2))
	var hn = m.play_on_node(path, holder, local)
	holder.position = Vector3(-4, 2, 5)
	holder.rotation = Vector3(0, 1.2, 0)
	m.advance(0.0)
	var follows = m.placement(hn).is_equal_approx(holder.global_transform * local)
	var sk = Skeleton3D.new()
	sk.add_bone("HH_spine")
	sk.add_bone("HH_righthand")
	sk.set_bone_parent(1, 0)
	holder.add_child(sk)
	sk.set_bone_pose_position(0, Vector3(0, 1, 0))
	sk.set_bone_pose_position(1, Vector3(0.4, 0.3, 0))
	sk.set_bone_pose_rotation(1, Quaternion(Vector3.UP, 0.7))
	var hb = m.play_on_bone(path, sk, 1, local)
	sk.set_bone_pose_position(1, Vector3(-0.4, 0.5, 0.1))
	m.advance(0.0)
	var on_bone = m.placement(hb).is_equal_approx(sk.global_transform * sk.get_bone_global_pose(1) * local)
	_check("Bindung: folgt dem Knoten %s, dem Knochen %s" % [follows, on_bone], follows and on_bone)
	# C1c: unsichtbarer Knoten (z.B. ausgeblendete Figur) -> nicht gezeichnet, läuft weiter; wieder sichtbar -> gezeichnet
	var t_before = float(m.get_time(hb))
	holder.visible = false
	m.advance(0.1)
	var hidden = not m.is_shown(hn) and not m.is_shown(hb) and m.alive(hb) and float(m.get_time(hb)) > t_before
	holder.visible = true
	m.advance(0.0)
	var hw = m.play(path, Transform3D.IDENTITY)
	_check("Sichtbarkeit: Knoten unsichtbar -> nicht gezeichnet, Zeit läuft %s; wieder sichtbar %s; frei stehend %s" % [hidden,
		m.is_shown(hn) and m.is_shown(hb), m.is_shown(hw)], hidden and m.is_shown(hn) and m.is_shown(hb) and m.is_shown(hw))
	m.stop(hw)
	# Ausblenden: bleibt stehen, endet nach ms
	var at = m.placement(hn)
	m.fade_out(hn, 500.0)
	holder.position += Vector3(10, 0, 0)
	m.advance(0.3)
	var stays = m.placement(hn).is_equal_approx(at) and m.alive(hn) and m.is_fading(hn)
	m.advance(0.3)
	_check("Ausblenden: bleibt stehen %s, nach 500 ms weg %s" % [stays, not m.alive(hn)], stays and not m.alive(hn))
	# Knoten weg -> Ende
	holder.free()
	m.advance(0.0)
	_check("Gebundener Knoten weg: GFX endet %s" % [not m.alive(hb)], not m.alive(hb))
	# Lebensdauer
	var la = m.play(path, Transform3D.IDENTITY)
	m.set_life(la, 0.2, 0.0)
	var lb = m.play(path, Transform3D.IDENTITY)
	m.set_life(lb, 0.2, 300.0)
	m.advance(0.25)
	var a_gone = not m.alive(la)
	var b_fading = m.alive(lb) and m.is_fading(lb)
	m.advance(0.35)
	_check("Lebensdauer: ohne Ausblenden weg %s, mit Ausblenden blendet %s und ist danach weg %s" % [a_gone, b_fading, not m.alive(lb)],
		a_gone and b_fading and not m.alive(lb))
	_check_slots(m, path)
	var pooled = m.pooled_count()
	m.release()
	_check("Freigeben: Platz für %d Vierecke in den Bündeln, danach %d Vorlagen / %d Bündel" % [pooled, m.template_count(), m.batch_count()],
		pooled > 0 and m.template_count() == 0 and m.batch_count() == 0)
	m.free()

# C1d: Platzhalter (fw_gfx_slot.gd) in einem Baum, in eigener 3D-Welt und in Szenen (K1); Tausch alter Importe: _check_old_imports
func _check_slots(m: Node3D, path: String) -> void:
	var Slot = load("res://addons/PWE-Manager/Runtime/fw_gfx_slot.gd")
	var top = Node3D.new()
	var slot = Slot.new()
	slot.gfx_path = path
	slot.transform = Transform3D(Basis.from_euler(Vector3(0, 0.4, 0)).scaled(Vector3.ONE * 1.5), Vector3(2, 3, 4))
	top.add_child(slot)
	# im Baum: wartet auf den Manager seiner Welt (K1: Kacheln hängen schon, bevor es ihn gibt), spielt dann über ihn an sich
	# gebunden; unsichtbar -> nicht gezeichnet; aus dem Baum -> beendet
	self.root.add_child(top)
	var waits = slot.handle == -1
	var woken = Slot.use(m)
	m.advance(0.0)
	var h: int = slot.handle
	var at = m.placement(h).is_equal_approx(slot.global_transform) if h >= 0 else false
	slot.visible = false
	m.advance(0.0)
	var hidden = h >= 0 and m.alive(h) and not m.is_shown(h)
	slot.visible = true
	self.root.remove_child(top)
	var stopped = h >= 0 and not m.alive(h) and slot.handle == -1
	self.root.add_child(top)
	var again = slot.playing()
	self.root.remove_child(top)
	Slot.use(null)
	_check("Platzhalter im Baum: wartet %s, geweckt %d, spielt %s an seiner Lage %s, unsichtbar nicht gezeichnet %s, ausgehängt beendet %s, wieder eingehängt spielt %s" % [
		waits, woken, h >= 0, at, hidden, stopped, again], waits and woken == 1 and h >= 0 and at and hidden and stopped and again)
	# eigene 3D-Welt (Figurenvorschau, Kopfbild): ihr eigener Manager, der der Hauptwelt spielt sie nicht
	Slot.use(m)
	var vp = SubViewport.new()
	vp.own_world_3d = true
	self.root.add_child(vp)
	var own: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	own.add_pack(FwGfx.open_pack(FwGfx.compile_path(path)["data"]))
	vp.add_child(own)
	own.set_process(false)
	var s2 = Slot.new()
	s2.gfx_path = path
	vp.add_child(s2)
	var alone = s2.handle == -1
	Slot.use_in(own, func(p): FwGfx.prepare(own, p))
	var mine = s2.playing() and own.alive(s2.handle)
	vp.free()
	Slot.use(null)
	_check("Platzhalter in eigener 3D-Welt: ohne ihren Manager still %s, mit ihm spielt er dort %s" % [alone, mine], alone and mine)
	# Szene mit Platzhalter: ihre GFX und Dateien stehen in ihrem Zustand (NPC-Modelle, Lade-Threads der Kacheln)
	var packed = PackedScene.new()
	var src = Node3D.new()
	var s3 = Slot.new()
	s3.gfx_path = path
	src.add_child(s3)
	s3.owner = src
	packed.pack(src)
	src.free()
	var paths = FwGfx.gfx_paths_of(packed)
	_check("Szene mit Platzhalter: GFX aus ihrem Zustand gelesen %s" % str(paths), paths == [path])
	top.free()

const DRAGON_ECM = "models\\npcs\\怪物\\boss\\黑龙王boss\\黑龙王boss.ecm" # 10 CoGfx mit je einem Blitz zwischen zwei Haken

# Merkt sich statt des Effekt-Managers die Blitz-Endpunkte der Platzhalter
class EndsMock extends Node3D:
	var ends = [] # je Griff {0 / 1: Ort in der Welt}
	func is_prepared(_p: String) -> bool:
		return true
	func play_on_node(_p: String, _n: Node3D, _x: Transform3D) -> int:
		ends.append({})
		return ends.size() - 1
	func set_speed(_h: int, _v: float) -> void:
		pass
	func set_alpha(_h: int, _v: float) -> void:
		pass
	func stop(_h: int) -> void:
		pass
	func set_lightning_end(h: int, _name: int, which: int, pos: Vector3) -> void:
		ends[h][which] = pos

# Blitze an Knochen: Endpunkte an der GPU-Figur (Platzhalter der umgewandelten Szene, K1) gegen die Haken einer zweiten Figur, die Godots AnimationPlayer stellt
func _check_bone_lightning() -> void:
	var Slot = load("res://addons/PWE-Manager/Runtime/fw_gfx_slot.gd")
	var Gpu = load("res://addons/PWE-Manager/ECM/angelica_gpu_anim.gd")
	var imp = load("res://addons/PWE-Manager/ECM/ecm_importer.gd").new(Sources.data_root())
	imp.runtime = true
	var src: String = imp.converted_ecm(imp.find_game_file(DRAGON_ECM))
	if src == "":
		print("NATIV-TEST: Hinweis  Blitze an Knochen übersprungen: %s ist nicht umgewandelt" % DRAGON_ECM)
		return
	var packed: PackedScene = load(src)
	var m = FwGfx.new_manager() # alle Pakete wie im Client
	root.add_child(m)
	m.set_process(false)
	if not m.has("怪物/怪物身上效果/黑龙王BOOS闪电连接.gfx"):
		print("NATIV-TEST: Hinweis  Blitze an Knochen übersprungen: GFX-Pakete fehlen (Leiste EXPORT)")
		m.free()
		return
	var mock = EndsMock.new()
	root.add_child(mock)
	Slot.use(mock)
	var figs = [] # GPU-Figur, Vergleich
	for i in 2:
		var n: Node3D = packed.instantiate()
		n.transform = Transform3D(Basis.from_euler(Vector3(0.0, 0.7, 0.0)), Vector3(3.0, 1.0, -2.0))
		root.add_child(n)
		figs.append(n)
	Slot.use(null)
	var slots = figs[0].find_children("*", "Node3D", true, false).filter(func(n): return n.get_script() == Slot and not n.links.is_empty())
	var left = figs[0].find_children("CoGfx_Param", "", true, false).size()
	var was = Gpu.Uhr.manual
	Gpu.Uhr.manual = true
	var back = Gpu.Bank.background
	Gpu.Bank.background = false # hier laufen keine Bilder, die auf den Arbeits-Thread warten
	var f = Gpu.adopt(figs[0], packed, [])
	var ok = f != null and f.play("站立")
	var t0: float = Gpu.Uhr.now
	var sk: Skeleton3D = figs[1].get_node("Skeleton3D")
	var ap: AnimationPlayer = figs[1].get_node("AnimationPlayer")
	var rest = {}
	for b in sk.get_bone_count():
		rest[b] = sk.get_bone_global_rest(b).origin
	ap.play("站立")
	var worst = 0.0
	var moved = 0.0
	var count = 0
	for t in [0.31, 0.9, 1.7]:
		Gpu.set_now(t0 + t)
		ap.seek(t, true)
		var hook = func(bone: String) -> Vector3: return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin
		for s in slots:
			s._process(0.0)
			for l in s.links:
				worst = maxf(worst, hook.call(l[2]).distance_to(mock.ends[s.handle].get(l[1], Vector3.INF)))
				moved = maxf(moved, sk.get_bone_global_pose(sk.find_bone(l[2])).origin.distance_to(rest[sk.find_bone(l[2])]))
				count += 1
	Gpu.Uhr.manual = was
	Gpu.Bank.background = back
	_check("Blitze an Knochen: %d Platzhalter mit Endpunkten am Drachen (Knoten-GFX übrig %d), %d Enden zu 3 Zeiten höchstens %.4f m neben ihrem Haken (Haken bis %.1f m neben der Ruhelage)" % [
		slots.size(), left, count, worst, moved], ok and slots.size() == 10 and left == 0 and count == 60 and worst < 0.02 and moved > 3.0)
	for n in figs:
		n.free()
	mock.free()
	m.release()
	m.free()

# Zeilen eines Modells in der Reihenfolge der Datei
# Kopf einer Knoten-GFX alter Importe mit einem Element und einer Unter-GFX darin (Stellvertreter)
func _old_gfx(path: String) -> Node3D:
	var g = Node3D.new()
	g.set_script(OLD_GFX)
	g.set_meta(&"gfx_path", path)
	var el = Node3D.new()
	el.name = "Element_1"
	g.add_child(el)
	var sub = Node3D.new()
	sub.set_script(OLD_GFX)
	sub.set_meta(&"gfx_path", path) # Teil der äußeren GFX: nicht für sich getauscht
	el.add_child(sub)
	return g

# Alte Importe (Szenen mit Knoten-GFX, vor K1): Tausch gegen Platzhalter
func _check_old_imports() -> void:
	var path: String = COMPARE.GFX_LIST[COMPARE.BENCH_GFX]
	var Slot = load("res://addons/PWE-Manager/Runtime/fw_gfx_slot.gd")
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m.add_pack(FwGfx.open_pack(FwGfx.compile_path(path)["data"]))
	root.add_child(m)
	m.set_process(false)
	var native = func(p): return FwGfx.prepare(m, p)
	var gfx = _old_gfx(path)
	var other = _old_gfx(NOT_NATIVE)
	var param = _old_gfx(path)
	var top = Node3D.new()
	var group = Node3D.new()
	group.name = "Objects"
	top.add_child(group)
	gfx.name = "Lampe"
	gfx.set_meta("valid_time", 1)
	gfx.transform = Transform3D(Basis.from_euler(Vector3(0, 0.4, 0)).scaled(Vector3.ONE * 1.5), Vector3(2, 3, 4))
	gfx.Play_Speed = 0.5
	gfx.Alpha = 0.8
	group.add_child(gfx)
	group.add_child(other)
	var pn = Node.new()
	pn.name = "CoGfx_Param"
	param.add_child(pn)
	group.add_child(param)
	for c in group.get_children():
		c.owner = top
	var xf = gfx.transform
	var nodes0 = top.find_children("*", "", true, false).size()
	var swapped = FwGfx.nativize_tree(top, native)
	var slot = group.get_node_or_null("Lampe")
	var is_slot = slot != null and slot.get_script() == Slot
	_check("Platzhalter: %d getauscht (nicht nativ und mit leerem GfxParam bleiben), Name / Lage / Tageszeit / Tempo / Alpha übernommen %s, Knoten %d -> %d" % [
		swapped, is_slot and slot.transform.is_equal_approx(xf) and int(slot.get_meta("valid_time", -1)) == 1 and is_equal_approx(slot.speed, 0.5)
		and is_equal_approx(slot.alpha, 0.8), nodes0, top.find_children("*", "", true, false).size()], swapped == 1 and is_slot
		and slot.transform.is_equal_approx(xf) and int(slot.get_meta("valid_time", -1)) == 1 and is_equal_approx(slot.speed, 0.5)
		and is_equal_approx(slot.alpha, 0.8) and group.get_child_count() == 3 and slot.get_index() == 0)
	top.free()
	m.release()
	m.free()

# ====================================================
# ZEICHNEN WIE DAS ORIGINAL (Video-Fahrplan V7; bis K4 im Welt-Test an den Knoten geprüft)
# ====================================================
const STAB_GFX = "人物/技能/刺客/刺客_闷棍刀光1.gfx" # Stich der Qual: Container mit Modellen, Kurven-Partikel
const STAB_ARC = "人物/技能/刺客/刺客_闷棍刀光.gfx" # ihr Bogen: 6 Modelle 160 und Decals
const HIDE_GFX = "人物/技能/刺客/刺击修改_闪光子效果缩放.gfx" # Ermorden: zwei Container, deren Alpha auf 0 geht
const BALL_GFX = "人物/飞行/飞火球.gfx"
const ECHO_GFX = "人物/技能/狼人/狼人_技能缴喉1.gfx" # Nachhall von Kehlenschnitt (Lykan)
const FLUID_GFX = "人物/击中/刺击奇袭_击中效果.gfx" # Stich-Überfall
const SHADOW_GFX = "人物/技能/狼人/暗伤模型4.gfx" # Lykan-Schatten
const AMP_GFX = "怪物/怪物身上效果/黑龙王BOOS闪电连接.gfx" # Drachen-Blitz (gerade, Endpunkte vom Spiel)

func _manager_for(paths: Array) -> Node3D:
	var m: Node3D = ClassDB.instantiate(FwGfx.MANAGER)
	m.add_pack(FwGfx.open_pack(ClassDB.class_call_static(CLASS, "build_pack", _texts_with_subs(paths))["data"]))
	root.add_child(m)
	m.set_process(false)
	return m

# Gerader Blitz: Ausschlag in m der Welt - dieselbe Strecke bei vierfachem Maßstab der GFX hat in der Welt denselben Verlauf
func _check_world_amplitude() -> void:
	var text = "\n".join(Parser._decoder().read_lines(Sources.gfx_file(AMP_GFX)))
	var mids = []
	for sc in [1.0, 4.0]:
		var c = FwGfx.compile_text(text.replace("EndPos: 0.000000, 0.000000, 0.000000", "EndPos: 0.000000, %f, 0.000000" % (2.0 / sc)))
		var pl: Node3D = FwGfx.spawn(c["data"])
		pl.playing = false
		root.add_child(pl)
		pl.transform = Transform3D(Basis.from_scale(Vector3.ONE * sc), Vector3.ZERO)
		pl.time_ms = 200.0
		pl.update_now()
		var corners: PackedVector3Array = pl.element_corners(0)
		var pts = PackedVector3Array()
		for k in range(0, corners.size() - 3, 4): # Mitte der ersten Kante jedes Vierecks
			pts.append(pl.transform * ((corners[k] + corners[k + 1]) * 0.5))
		mids.append(pts)
		pl.free()
	var worst = 0.0
	var amp = 0.0
	for k in mini(mids[0].size(), mids[1].size()):
		worst = maxf(worst, mids[0][k].distance_to(mids[1][k]))
		amp = maxf(amp, Vector2(mids[0][k].x, mids[0][k].z).length())
	_check("Drachen-Blitz: Ausschlag bis %.3f m in Weltmaßen, bei vierfachem Maßstab derselbe Verlauf (%d / %d Punkte, bis %.5f m)" % [amp,
		mids[0].size(), mids[1].size(), worst], mids[0].size() > 4 and mids[0].size() == mids[1].size() and amp > 0.01 and worst < 0.001)

# Aktions- und Treffer-GFX laufen einmal (wie A3DGFXEx im Spiel): Stich der Qual endet nach dem spätesten Element, ohne set_once
# läuft sie weiter (Dauer-GFX)
func _check_once() -> void:
	var m = _manager_for([STAB_GFX])
	var ok = FwGfx.prepare(m, STAB_GFX)
	var once = m.play(STAB_GFX, Transform3D.IDENTITY)
	m.set_once(once, true)
	var again = m.play(STAB_GFX, Transform3D.IDENTITY)
	var end = float(m.end_ms(STAB_GFX))
	var full = end / float(m.file_speed(STAB_GFX)) / 1000.0
	m.advance(full * 0.5)
	var mid = m.alive(once) and m.is_shown(once)
	m.advance(full * 0.6)
	var gone = not m.alive(once)
	var goes_on = m.alive(again) and m.is_shown(again)
	m.release()
	m.free()
	_check("V7 einmal abspielen (Stich der Qual): Ende %.0f ms, zur Hälfte sichtbar %s, danach weg %s, ohne set_once läuft sie weiter %s" % [end, mid,
		gone, goes_on], ok and end > 1000.0 and end < INF and mid and gone and goes_on)

# A3DGFXEx::Render zeichnet eine (Unter-)GFX mit Alpha <= 0,05 gar nicht: der Ring von Ermorden (SrcBlend ONE, sieht sein Alpha
# nicht) verschwindet mit dem Keypoint seines Containers; das Ausblenden des Kopfs erreicht die Container
func _check_hide() -> void:
	var m = _manager_for([HIDE_GFX])
	var ok = FwGfx.prepare(m, HIDE_GFX)
	var h = m.play(HIDE_GFX, Transform3D.IDENTITY)
	var seen = []
	for t in [100.0, 180.0, 400.0]:
		m.set_time(h, t)
		m.advance(0.0)
		seen.append(Array(m.kids(h)).map(func(k): return k >= 0 and m.is_shown(k)))
	m.set_time(h, 100.0)
	m.set_alpha(h, 0.5)
	m.advance(0.0)
	var half = float(m.gfx_alpha(m.kids(h)[0]))
	m.set_alpha(h, 0.04)
	m.advance(0.0)
	var hidden = not Array(m.kids(h)).any(func(k): return m.is_shown(k))
	m.release()
	m.free()
	_check("V7 Ende (Ermorden): Container sichtbar bei 100 / 180 / 400 ms %s; Kopf-Alpha 0,5 im Container %.2f, 0,04 versteckt %s" % [str(seen),
		half, hidden], ok and seen == [[true, true], [false, true], [false, false]] and absf(half - 0.5) < 0.02 and hidden)

# Elemente einer GFX so, wie der Client sie zeichnet: [[Werte der Datei, Angaben des Übersetzers, Materialien]]; Modelle 160 mit ihren
# Materialien aus fw_gfx_mesh.gd. Zuordnung über die Reihenfolge je Element-Art
func _drawn(path: String) -> Array:
	var m = _manager_for([path])
	var infos: Array = m.element_infos(path)
	var mats = FwGfx.element_materials(infos, Callable(), false, true)
	var by_kind = {}
	for i in infos.size():
		var kind = int(infos[i].get("kind", 0))
		by_kind[kind] = by_kind.get(kind, []) + [[infos[i], [mats[i]]]]
	for info in m.model_infos(path):
		var ps: Dictionary = info.get("shader", {})
		var data = {"RenderLayer": str(int(info.get("layer", 0))), "SrcBlend": "2" if bool(info.get("src_one", false)) else "5"}
		data.merge(FwGfx.dissolve_data(ps))
		var tex = FwGfx._model_shader_tex(ps, Callable(), Callable()) if not ps.is_empty() else null
		var built = FwGfx.ModelMesh.build(info, Sources.model(str(info["path"])), data, tex)
		by_kind[160] = by_kind.get(160, []) + [[info, built["layers"][0].map(func(x): return x[1]) if built != null else []]]
	m.release()
	m.free()
	var out = []
	var n = -1
	for e in Parser.read_model(Sources.gfx_file(path))["elements"]:
		n += 1
		var list: Array = by_kind.get(int(e["id"]), [])
		var d = _expect(e["lines"])
		if list.is_empty() or str(d.get("IsDummy", "0")).strip_edges() == "1":
			continue
		var x = list.pop_front()
		d["_index"] = n
		out.append([d, x[0], x[1]])
	return out

func _check_looks() -> void:
	# Reihenfolge und Mischen: Modelle zeichnen in der Reihenfolge der übrigen Elemente (RenderLayer, dann Nummer), Alpha-Test nach
	# AlphaCmp auch beim Mischen, SrcBlend ONE addiert die Farbe ohne Alpha
	var bad = []
	var models = 0
	var ones = 0
	var warps = 0
	for x in _drawn(STAB_ARC):
		var d: Dictionary = x[0]
		var want_prio = int(Parser.LAYER_RANK.get(int(str(d.get("RenderLayer", "0"))), 0)) * Parser.ORDER_STEP + int(d["_index"])
		if str(d.get("Warp", "0")).strip_edges() == "1": # zuerst, unter allen anderen
			want_prio = Parser.WARP_PRIORITY
			warps += 1
		var one = str(d.get("SrcBlend", "5")).strip_edges() == "2"
		ones += int(one)
		if x[2].is_empty():
			bad.append("%s ohne Material" % d["Name"])
		for mat in x[2]:
			if mat.render_priority != want_prio:
				bad.append("%s Reihenfolge %d statt %d" % [d["Name"], mat.render_priority, want_prio])
			if (mat.get_shader_parameter("Src_One") == true) != one:
				bad.append("%s Src_One" % d["Name"])
			if int(x[1].get("kind", 160)) == 160:
				models += 1
				if (float(mat.get_shader_parameter("alpha_ref")) > 0.3) != (str(d.get("AlphaCmp", "0")).strip_edges() == "1"):
					bad.append("%s Alpha-Test %s" % [d["Name"], str(mat.get_shader_parameter("alpha_ref"))])
	_check("V7 Farben (Bogen von Stich der Qual): %d Modell-Materialien, %d Elemente mit SrcBlend ONE, %d mit Warp (zuerst); Reihenfolge, Alpha-Test und Src_One wie die Daten %s" % [
		models, ones, warps, str(bad)], models >= 6 and ones >= 3 and bad.is_empty())
	# Feuerball: Warp zeichnet zuerst und zeigt nur das verschobene Bild, der Kern 101 zuletzt, Partikel mit dem Maßstab der GFX
	var warp_prio = 999
	var warp_code = ""
	var core = -999
	var others = []
	var scaled = false
	for x in _drawn(BALL_GFX):
		var mat: ShaderMaterial = x[2][0]
		if bool(x[1].get("warp", false)):
			warp_prio = mat.render_priority
			warp_code = mat.shader.code
			continue
		others.append(mat.render_priority)
		if int(x[1]["kind"]) == 101:
			core = mat.render_priority
		elif int(x[1]["kind"]) == 123:
			scaled = "g_scale" in mat.shader.code
	_check("Feuerball: Warp zeichnet zuerst (%d), Kern 101 zuletzt (%d von %s), Warp zeigt nur das verschobene Bild, Partikel mit GFX-Maßstab (%s)" % [
		warp_prio, core, str(others), scaled], warp_prio == Material.RENDER_PRIORITY_MIN and not others.is_empty() and core == others.max()
		and "screen_texture" in warp_code and not "normal_map" in warp_code and scaled)
	# Auflösen (溶解*.sdr): eingestellt, wo die Datei es verlangt, sonst aus; Kurve von "hou": Start 0, 4 Ziele (10 / 200 / 200 / 500 ms),
	# 1 Durchlauf, zusammen 910 ms
	var on = [0, 0]
	var off = [0, 0]
	var hou = Vector4(-1, -1, -1, -1)
	var code_ok = true
	for x in _drawn(ECHO_GFX):
		var mat: ShaderMaterial = x[2][0]
		var mode = Parser.dissolve_mode(x[0])
		var m = mat.get_shader_parameter("Dis_Mode")
		code_ok = code_ok and "dis_pixel(" in mat.shader.code
		if mode > 0:
			on[1] += 1
			on[0] += int(m == mode and mat.get_shader_parameter("Dis_Tex") != null)
			if str(x[0].get("Name", "")).strip_edges() == "hou":
				hou = mat.get_shader_parameter("Dis_Keys")[0]
		else:
			off[1] += 1
			off[0] += int(m == null or int(m) == 0)
	_check("V7 Auflösen (狼人_技能缴喉1): %d / %d Elemente mit 溶解-Shader eingestellt, %d / %d ohne aus, Kurve hou %s, Code in allen %s" % [on[0], on[1],
		off[0], off[1], str(hou), code_ok], on == [10, 10] and off[1] >= 2 and off[0] == off[1] and hou.is_equal_approx(Vector4(0, 4, 1, 910)) and code_ok)
	# Fließen (流动.sdr): Spur c0.g (Dis_Keys ab 8) mit derselben Kopfzeile wie c0.r; 高光 = feste Stufen (Modus 7), streamlight (Modus 9)
	# mit c0..c4 aus dem Skript (c2 = 1, c1 läuft 0 -> 1 in 4 s)
	var fluid = [0, 0]
	for x in _drawn(FLUID_GFX):
		if Parser.dissolve_mode(x[0]) != 5:
			continue
		var mat: ShaderMaterial = x[2][0]
		var keys = mat.get_shader_parameter("Dis_Keys")
		fluid[1] += 1
		fluid[0] += int(mat.get_shader_parameter("Dis_Mode") == 5 and mat.get_shader_parameter("Dis_Tex") != null and keys != null
			and keys[8].y == keys[0].y and keys[8].w == keys[0].w and keys[0].y >= 1.0)
	var hl = [0, 0]
	var stream = 0
	var c = PackedVector4Array()
	for x in _drawn(SHADOW_GFX):
		var mode = Parser.dissolve_mode(x[0])
		if mode == 7:
			hl[1] += 1
			hl[0] += int(not x[2].is_empty() and x[2][0].get_shader_parameter("Dis_Mode") == 7 and x[2][0].get_shader_parameter("Dis_Tex") != null
				and x[2][0].get_shader_parameter("Ff_Ops") == Vector4i(0x18, 0x18, 0x58, 0x58) and "ff_op(" in x[2][0].shader.code)
		elif mode == 9 and not x[2].is_empty() and x[2][0].get_shader_parameter("Dis_Mode") == 9:
			stream += 1
			c = Parser.ps_consts_at(Parser.ps_const_blocks(FwGfx.dissolve_data(x[1]["shader"])), 2000.0)
	_check("Pixel-Shader: Fließen (刺击奇袭) %d / %d eingestellt, 高光 am Lykan-Schatten %d / %d, streamlight %d mit c1 / c2 bei 2 s %s" % [fluid[0],
		fluid[1], hl[0], hl[1], stream, str(c.slice(1, 3))], fluid == [4, 4] and hl == [2, 2] and stream >= 1 and absf(c[1].x - 0.5) < 0.01
		and is_equal_approx(c[2].x, 1.0))

static func model_lines(m: Dictionary) -> PackedStringArray:
	var out = PackedStringArray()
	_lines_into(out, m.get("header", []))
	for e in m.get("elements", []):
		_lines_into(out, e["lines"])
	return out

static func _lines_into(out: PackedStringArray, entries: Array) -> void:
	for x in entries:
		if x.has("block"):
			for item in x["items"]:
				match str(x["block"]):
					"keypoints":
						_lines_into(out, item["lines"])
						for c in item["ctrls"]:
							_lines_into(out, c["lines"])
					"affectors", "ctrls":
						_lines_into(out, item["lines"])
					"ps":
						_lines_into(out, item["lines"])
						for t in item["targets"]:
							_lines_into(out, t["lines"])
					"grid":
						out.append(str(item))
		else:
			out.append(str(x["v"]) if x["k"] == "" else "%s: %s" % [x["k"], x["v"]])

# Schlüssel so benannt wie gfx_parser.gd _parse_single_line (doppelte mit _2, _3 ...)
static func _expect(entries: Array, skip: Array = []) -> Dictionary:
	var d = {}
	var seen = {}
	for x in entries:
		if x.has("block") or x["k"] in skip:
			continue
		var key = str(x["k"]) if x["k"] != "" else "GridVector"
		seen[key] = seen.get(key, 0) + 1
		if seen[key] > 1:
			d[key + "_" + str(seen[key])] = x["v"]
		else:
			d[key + "_1" if key in FIRST_SUFFIX else key] = x["v"]
	return d

static func _plain(d: Dictionary) -> Dictionary:
	var out = {}
	for k in d:
		if not str(k).begins_with("_"):
			out[k] = d[k]
	return out

# "" = gleich, sonst die erste Abweichung
static func _compare_parser(m: Dictionary, parsed: Dictionary) -> String:
	if _plain(parsed["header"]) != _expect(m["header"]):
		return "Kopf"
	var els: Array = m["elements"]
	if els.size() != parsed["elements"].size():
		return "Elemente %d / %d" % [els.size(), parsed["elements"].size()]
	for i in els.size():
		var e: Dictionary = els[i]
		var p: Dictionary = parsed["elements"][i]
		if str(p["_system_id"]) != str(e["id"]):
			return "Element %d: ID" % i
		if _plain(p) != _expect(e["lines"], ["GridAnimationLines"]):
			return "Element %d: Hauptwerte" % i
		var kps = []
		var affs = []
		var loose = []
		for x in e["lines"]:
			if x.has("block"):
				match str(x["block"]):
					"keypoints": kps.append_array(x["items"])
					"affectors": affs.append_array(x["items"])
					"ctrls": loose.append_array(x["items"])
		if kps.size() != p["_keypoints"].size():
			return "Element %d: Keypoints %d / %d" % [i, kps.size(), p["_keypoints"].size()]
		var all_ctrls = []
		for k in kps.size():
			var pk: Dictionary = p["_keypoints"][k]
			if _plain(pk) != _expect(kps[k]["lines"]):
				return "Element %d Keypoint %d: Werte" % [i, k]
			if kps[k]["ctrls"].size() != pk["_ctrl_methods"].size():
				return "Element %d Keypoint %d: CtrlMethods" % [i, k]
			for c in kps[k]["ctrls"].size():
				if pk["_ctrl_methods"][c] != _expect(kps[k]["ctrls"][c]["lines"]):
					return "Element %d Keypoint %d CtrlMethod %d" % [i, k, c]
			all_ctrls.append_array(kps[k]["ctrls"])
		all_ctrls.append_array(loose)
		if all_ctrls.size() != p["_ctrl_methods"].size():
			return "Element %d: alle CtrlMethods %d / %d" % [i, all_ctrls.size(), p["_ctrl_methods"].size()]
		if affs.size() != p["_affectors"].size():
			return "Element %d: Affektoren %d / %d" % [i, affs.size(), p["_affectors"].size()]
		for a in affs.size():
			if p["_affectors"][a] != _expect(affs[a]["lines"]):
				return "Element %d Affektor %d" % [i, a]
	return ""

# Dieselbe Rechnung wie FwGfxRuntime.bench_particles (rust/src/lib.rs), in derselben Reihenfolge
static func bench_particles(count: int, steps: int) -> float:
	var dt = 1.0 / 60.0
	var px = PackedFloat64Array()
	var py = PackedFloat64Array()
	var vx = PackedFloat64Array()
	var vy = PackedFloat64Array()
	px.resize(count)
	py.resize(count)
	vx.resize(count)
	vy.resize(count)
	for i in count:
		var f = float(i)
		py[i] = 1.0 + fmod(f, 7.0)
		vx[i] = fmod(f, 5.0) - 2.0
		vy[i] = fmod(f, 3.0) * 2.0
	for _s in steps:
		for i in count:
			vy[i] -= 9.81 * dt
			px[i] += vx[i] * dt
			py[i] += vy[i] * dt
			if py[i] < 0.0:
				py[i] = -py[i] * 0.5
				vy[i] = -vy[i] * 0.5
	var sum = 0.0
	for i in count:
		sum += px[i] + py[i]
	return sum

func _check(what: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("NATIV-TEST: ", "ok      " if ok else "FEHLER  ", what)
