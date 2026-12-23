extends Node3D

# ====================================================
# Angriffs-Effekte in der Welt (wie CECModel::PlayAttackAction -> SGCAttackPointMark::Start ->
# A3DSkillGfxComposer::Play -> A3DSkillGfxEvent):
# Ein Normalangriff spielt die Aktion des Angreifers; zu den Zeitpunkten ihrer Angriffspunkte
# (Ereignis 104 der kombinierten Aktion in der .ecm: Plugin ecm_importer.gd attack_points, bei
# Spielern als Meta attack_points am Modell) startet die .att (gfx\SkillAttack\, Plugin
# GFX/angelica_att.gd):
#   Flug-GFX (z.B. der Energieball des Magiers) vom Haken des Angreifers (HH_spine) zur Mitte des
#   Ziels, gerade oder als Parabel mit FlySpeed m/s (Schwerkraft 9,8 m/s², CGfxLinearMove /
#   CGfxParabolicMove; die Parabel zielt auf den Ort beim Abschuss), höchstens FlyTime ms;
#   beim Einschlag - ohne Flug-GFX bzw. mit "am Ziel" (OnTarget, z.B. Schwert, Dolch) sofort - das
#   Treffer-GFX am Ziel (Mitte oder Füße, Scale = Zielhöhe / TarScl * Scale, begrenzt, mal Grundgröße der .gfx; Richtung vom
#   Angreifer zum Ziel). Erst dann kommt die Wirkung (A3DSkillGfxEvent::FlushTargetsInfo): impact,
#   d.h. Schadenszahl, Treffer-Aktion, Leben - nur mit dem ersten Angriffspunkt einer Aktion (der
#   Assassine schlägt zweimal, die Zahl kommt mit dem ersten; SGCAttackPointMark leert danach
#   die Ziele).
# Ohne Angriffspunkt (Aktion ohne Ereignis, Modell unbekannt) kommt die Wirkung nach FALLBACK s.
# Fertigkeiten: der Treffer kommt erst nach dem Zaubern (Meldung hit mit elapsed ms seit Beginn der Aktion),
# die Angriffspunkte zählen ab dem Beginn der Aktion; play_events zeigt die GFX- und Klang-Ereignisse
# der Aktion (z.B. Feuer in der Hand beim Zaubern, Zauber-Klang).
# Fertigkeiten mit Zauberzeit wie das Original (CECHostPlayer::OnMsgHstCastSkill -> PlayAttackEffect mit der Seriennummer
# beim Zaubern): launch() plant die Angriffspunkte schon mit der Aktion - das Geschoss verlässt die Hand mit der Bewegung
# (Eispfeil 675 ms), nicht erst mit der Meldung des Servers, die nach Prozedur-Zeit und 10-Hz-Takt 75 - 225 ms später kommt
# (das Stocken vor dem Abfeuern); resolve() bindet den Treffer an das fliegende Geschoss: die Wirkung kommt beim Einschlag,
# frühestens mit der Meldung. Abgebrochen vor dem Abschuss (stop_events) fliegt nichts; bleibt die Meldung aus, gibt der
# Abschuss nach SHOT_WAIT s frei (Tod des Ziels sichtbar), bleibt aber bis zum Ende des Zauberns an seine Treffer gebunden:
# das Original spielt die .att nur mit der Seriennummer des Zauberns, nie noch einmal mit dem Schaden. Vorher lief sie bei
# Treffern später als SHOT_WAIT ganz neu (das Buch von Segen des Lebens: Abschuss 0,2 s, Treffer 2,7 s; Naturwut: 0,35 / 2,0 s).
# Stecken die Einschläge als spätere Unter-GFX in einem Effekt am Ziel ohne Treffer-GFX (Naturwut 雷鸣术_击中: Wolke ab 0 s,
# Blitze bei 2,09 / 2,49 s), wartet die Wirkung des n-ten Treffers (perform) auf den n-ten Einschlag (_strikes) - der Server
# meldet sie nach seinen Prozeduren schon 0,3 - 0,4 s vorher. Kommt die Meldung später, zeigt sie sich sofort.
# attach: Dauer-GFX eines Statuseffekts am Haken eines Modells bzw. an der Figur (world_screen.gd gibt es frei).
# pending(Ziel) zählt noch nicht eingeschlagene Treffer: ein Monster stirbt erst danach sichtbar
# (after_impacts).
# GFX baut ein eigener Importer im Laufzeit-Modus (nichts wird geschrieben), je Datei einmal
# (prewarm() vorab, z.B. für die eigene Figur im Ladebildschirm). Aktions- und Treffer-GFX laufen einmal wie A3DGFXEx im
# Spiel (gfx_data_node.gd play_once): jedes Element seine RepeatCount, kein Neustart nach der Länge der Datei; sind alle
# fertig, ist die GFX weg (auch mitten im Ausblenden). Ein endloses Treffer-GFX lebt höchstens HIT_MAX_LIFE s.
# Native Laufzeit (Performance-Fahrplan 3, C1b): steht eine GFX in den Paketen der Leiste EXPORT (X2) und sind ihre Texturen
# da, spielen Aktions-Ereignisse, Flug- und Treffer-GFX über den Effekt-Manager fx (FwGfxManager, Runtime/fw_gfx.gd) -
# Griffnummern statt Knoten, dieselbe Bindung (Haken mit Knochen-Maßstab, Modell, Welt), dasselbe Ende (einmal, TimeSpan,
# FadeOut). Sonst und mit --fx_nativ=aus die Knoten-Szene wie bisher. C1c: attach / attach_for (Statuseffekte, Stufenaufstieg,
# Verwandlung, Seelen-Wirbel) ebenso - dann ist das Ergebnis ein Griff statt eines Knotens; attached() / detach() behandeln
# beides gleich (die Welt-GFX in world_screen.gd, soul_fx.gd und water_waves.gd ebenso). Eine an Figur oder Knochen gebundene
# GFX ist mit dem Knoten unsichtbar (FwGfxManager wie ein Kind-Knoten) und endet mit ihm.
# C1d: nativize_scene / nativize_tree tauschen native Karten-GFX und CoGfx (Modelle, Waffen) gegen Platzhalter
# (Runtime/fw_gfx_slot.gd), die über fx spielen; fx ist dafür der Manager der Platzhalter (fw_gfx_slot.gd manager).
# C3: fx zeichnet gebündelt je Material; warm_shaders() wärmt die feste Shader-Menge im Ladebildschirm vor.
# ====================================================

const IMPORTER = "res://addons/PWE-Manager/ECM/ecm_importer.gd"
const ATT = "res://addons/PWE-Manager/GFX/angelica_att.gd"
const FALLBACK = 0.4 # s
const GRAVITY = 9.8
const MAX_LIFE = 3.0 # s
const HIT_MAX_LIFE = 2.0 # s: endloses Treffer-GFX (HIT_GFX_MAX_TIMESPAN, _ANGELICA21)
const DEFAULT_HEIGHT = 1.8
const MOVE_PARABOLIC = 1
const MOVE_CUSTOM_PARABOLIC = 10 # CGfxCustomParabolicMove (angelica_att.gd custom)
const ON_TARGET = [7, 13] # Treffer am Ziel, kein Flug - die "Flug"-GFX liegt dort (_on_target)
const MOVE_ON_TARGET_FIX = 13 # enumOnTargetFix: bleibt am Ort; 7 enumOnTarget folgt dem Ziel
const MAX_EVENT_LIFE = 10.0 # s: GFX eines Aktions-Ereignisses höchstens
# Ende eines Aktions-GFX wie GFX_BINDING::~GFX_BINDING -> A3DGFXExMan::QueueFadeOutGfx: es läuft weiter und wird über
# FadeOut ms (Ereignis der .ecm, fast immer 1000) linear durchsichtig (Alpha * Rest / FadeOut), höchstens FADE_MAX ms
# (_ANGELICA21); FadeOut 0 = sofort weg. Video 7 (0:45, Stich der Qual): der Bogen blendet nach der Aktion ~1 s aus.
const FADE_DEFAULT = 1000 # ms, DEFAULT_GFX_FADE_OUT_TIME
const FADE_MAX = 2000 # ms
const SHOT_WAIT = 1.0 # s: so lange hält ein eingeschlagener Abschuss (launch) ohne Treffer-Meldung den Tod des Ziels zurück
const SHOT_EXTRA = 2.0 # s: so lange nach dem Ende des Zauberns bindet ein Abschuss noch Treffer (Laufzeit der Meldung)
const STRIKE_MIN = 500.0 # ms: ab hier gilt eine Unter-GFX eines Effekts am Ziel als eigener Einschlag (_strikes)
const WorldTrail = preload("res://addons/PWE-Manager/GFX/gfx_world_trail.gd") # ungebundene Partikel bleiben in der Welt (B10)
const CoGfx = preload("res://addons/PWE-Manager/ECM/ecm_cogfx.gd") # Lage am Haken (tran_matrix), Knochen-Maßstab
const FwGfx = preload("res://addons/PWE-Manager/Runtime/fw_gfx.gd") # native Laufzeit (C1b)
const NATIVE_RESERVE = 2 # Netze je vorgewärmter nativer GFX im Vorrat des Managers
const Slot = preload("res://addons/PWE-Manager/Runtime/fw_gfx_slot.gd") # Platzhalter nativer GFX in Szenen (C1d)
const GpuAnim = preload("res://addons/PWE-Manager/ECM/angelica_gpu_anim.gd") # Knochen-Lagen der GPU-Figuren (W5)

var importer = null # ecm_importer.gd (runtime)
var _att_script: Script = null
var _att = {} # .att -> Dictionary
var _gfx = {} # GfxPath -> PackedScene oder null
var store = null # fx_store.gd (setzt world_screen.gd): Vorrat aller Fertigkeits-Effekte, wird zuerst gefragt
var _points = {} # .ecm -> attack_points
var _flying: Array = [] # {node, att, attacker, target, key, impact, from, t, mode, speed, max, total, vel, vy}
var _pending = {} # Instanz-ID des Ziels -> Anzahl ausstehender Wirkungen
var _after = {} # Instanz-ID des Ziels -> [Callable] nach dem letzten Einschlag
var built = 0 # gebaute GFX (Test)
var late_loads: Array = [] # GFX / Klänge, die erst beim Abspielen geladen wurden: [Datei, ms] (Test, Performance-Fahrplan P3)
var _snd = {} # Klang (sfx\) -> AudioStream oder null
var _prewarming = false
var _event_nodes = {} # Instanz-ID der Figur -> [Node] der laufenden Aktions-Ereignisse (stop_events)
var _event_gen = {} # Instanz-ID der Figur -> Zähler: stop_events verwirft noch ausstehende Ereignisse
# Instanz-ID des Angreifers -> [Abschuss {skill, key, fired, landed, resolved (1. Treffer da), done (abgebrochen), holding (zählt
# in _pending), strikes (Einschläge auf der Uhr clock_ms), impact}] (launch)
var _shots = {}
# Uhr der Effekte in ms: Summe der Bild-Zeiten wie die GFX und die Zeitgeber selbst. Nicht die Wanduhr - nach einem langen Bild
# (über 8 Physik-Schritte, 133 ms) kürzt Godot die Bild-Zeit, die GFX bleiben zurück und die Zahl käme vor dem Einschlag
var clock_ms = 0.0
var _strike_ms = {} # GfxPath -> [ms] (_strikes)
var launched = 0 # Abschüsse mit der Aktion (Test)
var on_target_plays = 0 # abgespielte Effekte am Ziel (_on_target; Test: je Zaubern einer)
var last_on_target = null # Griff oder Knoten des letzten (Test)
var resolved_shots = 0 # Treffer, die an einen solchen Abschuss gebunden wurden (Test)
var fx: Node3D = null # FwGfxManager dieser Welt (setup), null = alles als Knoten-Szene
var _native = {} # GfxPath -> true (über fx) / false (Knoten-Szene)
var native_played = 0 # über fx abgespielte GFX (Test)
var last_hit_native = -1 # Griff des letzten nativen Treffer-GFX (Test)
var attached_bone = "" # Knochen, an den attach zuletzt gehängt hat ("" = an Modell / Figur; Test)
var nativized = 0 # in Bäumen gegen Platzhalter getauschte GFX (Karten-GFX, CoGfx der eigenen Figur; Test)
var nativized_scenes = 0 # Modell- / Waffen-Szenen mit Platzhaltern neu gepackt (Test)
var warmed = 0 # vorgewärmte Shader-Varianten der nativen GFX (warm_shaders, Test)
var fresh: Array = [] # neu geladene GFX-Szenen (Pfade), noch nie gezeichnet: unter GL zeichnet world_screen.gd sie einmal vor


func setup(data_root: String) -> String:
	if not ResourceLoader.exists(IMPORTER) or not ResourceLoader.exists(ATT):
		return "Plugin PWE-Manager fehlt: keine Angriffs-Effekte"
	importer = load(IMPORTER).new(data_root)
	importer.runtime = true
	_att_script = load(ATT)
	if not "--fx_nativ=aus" in OS.get_cmdline_user_args():
		fx = FwGfx.new_manager()
		if fx != null:
			add_child(fx)
			Slot.manager = fx
	return ""

func _exit_tree() -> void:
	if fx != null and Slot.manager == fx:
		Slot.manager = null

# Feste Shader-Menge der nativen GFX vorwärmen (C3): je Shader-Variante ein Viereck 2 m vor der Kamera im nächsten Bild
# -> Anzahl Varianten (0 ohne Manager)
func warm_shaders(cam: Camera3D) -> int:
	if fx == null or cam == null:
		return 0
	var at = cam.global_transform * Transform3D(Basis(), Vector3(0.0, 0.0, -2.0))
	warmed = fx.warm(FwGfx.warm_materials(), at)
	if fx.has_method("warm_particles") and fx.gpu_particles:
		warmed += fx.warm_particles(FwGfx.warm_particle_materials(), at) # G3: GPU-Partikel-Shader
	if fx.has_method("warm_models") and fx.gpu_models:
		warmed += fx.warm_models(FwGfx.ModelMesh.warm_models(), at) # G5: Modelle auf der Grafikkarte
	return warmed

# Native GFX einer Szene (CoGfx eines Modells / einer Waffe) gegen Platzhalter -> neue Szene (ohne native dieselbe)
func nativize_scene(packed: PackedScene) -> PackedScene:
	if fx == null or packed == null:
		return packed
	_prewarming = true # gehört zum Laden der Szene (Vorlage samt Vorrat)
	var out = FwGfx.nativize_scene(packed, native)
	_prewarming = false
	if out != packed:
		nativized_scenes += 1
	return out

# Native GFX in einem Baum (Kachel der Karte, Modell der eigenen Figur) gegen Platzhalter -> Anzahl
func nativize_tree(root: Node) -> int:
	if fx == null or root == null:
		return 0
	_prewarming = true
	var n = FwGfx.nativize_tree(root, native)
	_prewarming = false
	nativized += n
	return n

# GFX über den Effekt-Manager? (im Paket und alle Texturen da; je Datei einmal geprüft, Materialien dabei angelegt)
func native(gfx_path: String) -> bool:
	if fx == null or gfx_path == "":
		return false
	if not _native.has(gfx_path):
		var t0 = Time.get_ticks_usec()
		_native[gfx_path] = FwGfx.prepare(fx, gfx_path, NATIVE_RESERVE if _prewarming else 0, Callable(importer, "source_texture"),
			_sound, Callable(importer, "source_model"))
		if _native[gfx_path] and not _prewarming:
			late_loads.append([gfx_path, (Time.get_ticks_usec() - t0) / 1000.0])
	return _native[gfx_path]

# Eine GFX samt Vorrat vorbereiten, bevor ihre Szene getauscht wird (npc_models.gd)
func prepare(gfx_path: String) -> void:
	_prewarming = true
	native(gfx_path)
	_prewarming = false

# GFX vorab: nativ vorbereitet (samt Vorrat) oder die Knoten-Szene geladen
func _prewarm_one(gfx_path: String) -> void:
	if not native(gfx_path):
		_scene(gfx_path)

# Angriffspunkte einer Aktion eines Modells -> [[ms, .att], ...]
func points_of(model: Node, action: String) -> Array:
	if model == null or action == "":
		return []
	if model.has_meta("attack_points"):
		return model.get_meta("attack_points").get(action, [])
	var ecm = str(model.get_meta("ecm_path", ""))
	if ecm == "" or importer == null:
		return []
	if not _points.has(ecm):
		_points[ecm] = importer.attack_points(importer.read_ecm(ecm))
	return _points[ecm].get(action, [])

# GFX und Klänge der Aktionen eines Modells vorab laden (P3: sonst ruckelt der erste Angriff / das erste Zaubern):
# Flug-, Boden- und Treffer-GFX der Angriffspunkte (.att) und die GFX- / Klang-Ereignisse der Aktionen (z.B. das Feuer in der
# Hand beim Zaubern) -> Anzahl neu geladen
func prewarm(model: Node, actions: Array) -> int:
	_prewarming = true
	var n = _gfx.size() + _snd.size() + _native.values().count(true)
	var events: Dictionary = model.get_meta("action_events", {}) if model != null else {}
	for a in actions:
		for p in points_of(model, a):
			for g in importer.att_gfx(_att_of(p[1])) if importer != null else []:
				_prewarm_one(g)
		for e in events.get(a, []):
			if e["files"].is_empty():
				continue
			if int(e["type"]) == 101:
				_sound(str(e["files"][0]))
			else:
				_prewarm_one(str(e["files"][0]))
	_prewarming = false
	return _gfx.size() + _snd.size() + _native.values().count(true) - n

# Klänge vorab laden (z.B. der Stufenaufstieg) -> Anzahl neu geladen
func prewarm_sounds(paths: Array) -> int:
	_prewarming = true
	var n = _snd.size()
	for p in paths:
		_sound(str(p))
	_prewarming = false
	return _snd.size() - n

# Einzelne GFX vorab laden (z.B. die Statuseffekte der eigenen Klasse; nativ samt Vorrat) -> Anzahl neu geladen
func prewarm_gfx(paths: Array) -> int:
	_prewarming = true
	var n = _gfx.size() + _native.values().count(true)
	for p in paths:
		_prewarm_one(str(p))
	_prewarming = false
	return _gfx.size() + _native.values().count(true) - n

# Angriff: Aktion action des Modells von attacker auf target; impact kommt mit dem ersten Einschlag.
# elapsed ms: die Aktion läuft schon so lange (Fertigkeit: Treffer kommt nach dem Zaubern)
func play(attacker: Node3D, model: Node, action: String, target: Node3D, impact: Callable, elapsed: int = 0) -> void:
	var pts = points_of(model, action)
	var key = target.get_instance_id()
	_pending[key] = int(_pending.get(key, 0)) + 1
	if pts.is_empty():
		get_tree().create_timer(maxf(0.0, FALLBACK - elapsed / 1000.0)).timeout.connect(_impact.bind(key, impact))
		return
	for i in pts.size():
		var cb = impact if i == 0 else Callable()
		get_tree().create_timer(maxf(0.0, (int(pts[i][0]) - elapsed) / 1000.0)).timeout.connect(_fire.bind(attacker, model, str(pts[i][1]), target, key, cb))

# Fertigkeit skill mit Zauberzeit (cast_ms) beim Zaubern: Angriffspunkte der Aktion ab jetzt (Abschuss mit der Bewegung), die
# Wirkung bringt resolve() -> false ohne Angriffspunkt (dann wie bisher play mit dem Treffer)
func launch(attacker: Node3D, model: Node, action: String, target: Node3D, skill: int, cast_ms: int = 0) -> bool:
	if skill == 0 or not is_instance_valid(attacker) or not is_instance_valid(target):
		return false
	var id = attacker.get_instance_id()
	for old in _shots.get(id, []).duplicate(): # ein früheres Zaubern ist vorbei: seine Meldung kommt nicht mehr
		_forget_shot(old)
		if not old["resolved"]:
			_release_shot(old)
	var pts = points_of(model, action)
	if pts.is_empty():
		return false
	var key = target.get_instance_id()
	_pending[key] = int(_pending.get(key, 0)) + 1
	var shot = {"skill": skill, "key": key, "fired": false, "landed": false, "resolved": false, "done": false, "holding": true,
		"strikes": [], "impact": Callable(), "attacker": id}
	var list: Array = _shots.get(id, [])
	list.append(shot)
	_shots[id] = list
	for i in pts.size():
		get_tree().create_timer(int(pts[i][0]) / 1000.0).timeout.connect(_fire_shot.bind(attacker, model, str(pts[i][1]), target, shot, i == 0))
	get_tree().create_timer(maxf(cast_ms, int(pts[0][0])) / 1000.0 + SHOT_EXTRA).timeout.connect(_forget_shot.bind(shot))
	launched += 1
	return true

# Treffer perform (1, 2 ...) der Fertigkeit skill von attacker auf target an dessen Abschuss binden -> true; false: kein
# Abschuss (play wie bisher). Der erste wartet auf die Landung, jeder auf seinen Einschlag im Effekt (_strikes)
func resolve(attacker: Node3D, skill: int, target: Node3D, impact: Callable, perform: int = 1) -> bool:
	if not is_instance_valid(attacker) or not is_instance_valid(target):
		return false
	for shot in _shots.get(attacker.get_instance_id(), []):
		if int(shot["skill"]) != skill or int(shot["key"]) != target.get_instance_id() or (perform <= 1 and shot["resolved"]):
			continue
		if not shot["resolved"]:
			shot["resolved"] = true
			resolved_shots += 1
			if not shot["landed"]:
				shot["impact"] = impact
				return true
		_strike_shot(shot, perform, impact)
		return true
	return false

func _fire_shot(attacker, model, att_path: String, target, shot: Dictionary, first: bool) -> void:
	if shot["done"]:
		return # abgebrochen
	if not first:
		_fire(attacker, model, att_path, target, int(shot["key"]), Callable())
		return
	shot["fired"] = true
	_fire(attacker, model, att_path, target, int(shot["key"]), Callable(), shot)

# Geschoss bzw. Treffer-GFX ist da: mit Meldung die Wirkung, sonst höchstens SHOT_WAIT s das Ziel für sie am Leben halten
func _shot_landed(shot: Dictionary) -> void:
	shot["landed"] = true
	if shot["resolved"]:
		_strike_shot(shot, 1, shot["impact"])
	else:
		get_tree().create_timer(SHOT_WAIT).timeout.connect(_release_shot.bind(shot))

# Wirkung des n-ten Treffers: mit dem n-ten Einschlag des Effekts, ohne eigene Einschläge oder danach sofort
func _strike_shot(shot: Dictionary, n: int, impact: Callable) -> void:
	var key = int(shot["key"])
	if shot["holding"] and (n <= 1 or shot["landed"]):
		shot["holding"] = false # die Wirkung übernimmt den Platz in _pending (ein 2. Treffer nicht den des noch fliegenden 1.)
	else:
		_pending[key] = int(_pending.get(key, 0)) + 1
	var at: Array = shot["strikes"]
	var wait = 0.0 if at.is_empty() else (float(at[clampi(n, 1, at.size()) - 1]) - clock_ms) / 1000.0
	if wait > 0.0:
		get_tree().create_timer(wait).timeout.connect(_impact.bind(key, impact))
	else:
		_impact(key, impact)

# Abschuss ohne Treffer-Meldung (zu lange, abgebrochen, neues Zaubern): das Ziel nicht länger zurückhalten
func _release_shot(shot: Dictionary) -> void:
	if shot["holding"]:
		shot["holding"] = false
		_impact(int(shot["key"]), shot["impact"])

# Abschuss bindet keine Treffer mehr
func _forget_shot(shot: Dictionary) -> void:
	var list: Array = _shots.get(shot["attacker"], [])
	list.erase(shot)
	if list.is_empty():
		_shots.erase(shot["attacker"])

# GFX- und Klang-Ereignisse einer Aktion (Ereignis 100 / 101 der .ecm, Meta action_events der Figur), z.B.
# der Feuerball in der Hand beim Zaubern: GFX am Haken bzw. ohne Haken am Modell, dazu Versatz und Drehung der .ecm
# (HookOffset, HookYaw / HookPitch / HookRot - z.B. die Bögen von Ermorden in Brusthöhe vor der Figur, Video-Fahrplan V1);
# BindParent: folgt Haken / Modell, sonst bleibt es an der Stelle des Starts; TimeSpan ms (-1 = bis die Aktion endet),
# Größe GfxScale mal Grundgröße der .gfx; Klang (sfx\) am Ort der Figur, hörbar bis MaxDist m
# total s > length: die Aktion läuft so lange als Schleife (Stadtportal 回城循环: bis zum Ende des Zauberns); GFX ohne
# TimeSpan bleiben dann bis zum Ende, Klänge ohne Once kommen in jeder Runde wieder; stop_events beendet alles vorher
func play_events(fig: Node3D, model: Node, action: String, length: float, total: float = 0.0) -> void:
	if model == null or importer == null or not model.has_meta("action_events") or not is_instance_valid(fig):
		return
	var key = fig.get_instance_id()
	var gen = int(_event_gen.get(key, 0))
	var loop = total > length and length > 0.05
	var span = total if loop else length
	for e in model.get_meta("action_events").get(action, []):
		var t = int(e.get("start", 0)) / 1000.0
		var times = [t]
		if loop and int(e["type"]) == 101 and str(e.get("Once", "1")) == "0":
			while times[-1] + length < total:
				times.append(times[-1] + length)
		for at in times:
			if at <= 0.0:
				_event(e, fig, model, span, gen)
			else:
				get_tree().create_timer(at).timeout.connect(_event.bind(e, fig, model, maxf(0.1, span - at), gen))

# Laufende und ausstehende Aktions-Ereignisse einer Figur beenden (Zaubern abgebrochen, Schleife zu Ende)
func stop_events(fig: Node) -> void:
	if not is_instance_valid(fig):
		return
	var key = fig.get_instance_id()
	_event_gen[key] = int(_event_gen.get(key, 0)) + 1
	for shot in _shots.get(key, []).duplicate():
		if not shot["fired"]: # vor dem Abschuss abgebrochen: nichts fliegt, die Wirkung (falls schon da) sofort
			shot["done"] = true
			_forget_shot(shot)
			_release_shot(shot)
	for n in _event_nodes.get(key, []).duplicate(): # A3DCombActDynData::Stop ohne bForceStopFx: ausblenden
		if typeof(n) == TYPE_INT:
			if fx != null:
				fx.fade_out(n, -1.0) # mit dem FadeOut des Ereignisses (set_life)
		elif is_instance_valid(n):
			if n.has_meta("fade_ms"):
				fade_out(n)
			else:
				n.queue_free()
	_event_nodes.erase(key)

# n: Knoten oder Griff des Effekt-Managers
func _track(fig: Node, n) -> void:
	var key = fig.get_instance_id()
	var list: Array = _event_nodes.get(key, []).filter(func(x): return fx != null and fx.alive(x) if typeof(x) == TYPE_INT else is_instance_valid(x))
	list.append(n)
	_event_nodes[key] = list

func _event(e: Dictionary, fig, model, left: float, gen: int = -1) -> void:
	if not is_instance_valid(fig) or not is_instance_valid(model) or not fig.is_inside_tree():
		return
	if gen >= 0 and gen != int(_event_gen.get(fig.get_instance_id(), 0)):
		return # inzwischen abgebrochen
	var file = str(e["files"][0])
	if int(e["type"]) == 101:
		var stream = _sound(file)
		if stream == null:
			return
		var sp = AudioStreamPlayer3D.new()
		sp.stream = stream
		sp.max_distance = maxf(1.0, float(e.get("MaxDist", "25")))
		sp.unit_size = maxf(1.0, float(e.get("MinDist", "5")))
		sp.volume_db = linear_to_db(clampf(float(e.get("VolMax", "100")) / 100.0, 0.01, 1.0))
		fig.add_child(sp)
		sp.finished.connect(sp.queue_free)
		sp.play()
		_track(fig, sp)
		return
	if native(file):
		_event_native(e, fig, model, file, left)
		return
	var scene = _scene(file)
	if scene == null:
		return
	var node: Node3D = scene.instantiate()
	# GfxSpeed / GfxAlpha des Ereignisses (A3DSkillGfxEvent wie die CoGfx, ecm_cogfx.gd): Tempo und Alpha der GFX
	if "Play_Speed" in node:
		node.Play_Speed = float(e.get("GfxSpeed", "1"))
	if "Alpha" in node:
		node.Alpha = float(e.get("GfxAlpha", "1"))
	var span = int(e.get("TimeSpan", "-1"))
	var life = minf(maxf(MAX_EVENT_LIFE, left), span / 1000.0 if span > 0 else left)
	var fade = fade_ms(e)
	var local = event_transform(e, node.scale.x)
	var bind = str(e.get("BindParent", "1")).strip_edges() != "0"
	var hook = str(e.get("hook", ""))
	var sk = model.get_node_or_null("Skeleton3D") as Skeleton3D
	var bone = _bone(sk, hook) if sk != null and hook != "" else -1
	if bone >= 0:
		# am Haken: Versatz mit dem Haken (samt Knochen-Maßstab der .ecm), die GFX behält ihre Größe (wie die CoGfx)
		var k = CoGfx.bone_scale_at(model, sk, bone) if model is Node3D else 1.0
		if not is_equal_approx(k, 1.0):
			local = Transform3D(Basis.from_scale(Vector3.ONE / k) * local.basis, local.origin)
		if bind:
			var ba = BoneAttachment3D.new()
			ba.bone_name = sk.get_bone_name(bone)
			sk.add_child(ba)
			GpuAnim.follow(model, bone) # GPU-Figur: Skelett an diesem Knochen mitführen
			ba.add_child(node)
			ba.set_meta("bound", true) # beim Ausblenden in der Welt stehen lassen (fade_out)
			node.transform = local
			WorldTrail.enable(node) # bewegt sich mit der Figur: ungebundene Partikel bleiben zurück
			_play_once(node, ba, _gfx_done)
			_expire_after(ba, node, life, fade)
			_track(fig, ba)
			return
		add_child(node) # BindParent 0: einmal an den Haken gesetzt, dann bleibt es in der Welt
		node.global_transform = sk.global_transform * GpuAnim.bone_pose(model, sk, bone) * local
	elif bind and model is Node3D:
		(model as Node3D).add_child(node) # ohne Haken am Modell (CECModel GetAbsTM), folgt ihm
		node.set_meta("bound", true)
		node.transform = local
		WorldTrail.enable(node)
	else:
		add_child(node)
		node.global_transform = ((model as Node3D).global_transform if model is Node3D else (fig as Node3D).global_transform) * local
	_track(fig, node)
	_play_once(node, node, _gfx_done)
	_expire_after(node, node, life, fade)

# Aktions-Ereignis über den Effekt-Manager: dieselbe Lage, Bindung, Tempo, Alpha und dasselbe Ende wie _event mit Knoten
func _event_native(e: Dictionary, fig, model, file: String, left: float) -> void:
	var span = int(e.get("TimeSpan", "-1"))
	var life = minf(maxf(MAX_EVENT_LIFE, left), span / 1000.0 if span > 0 else left)
	var local = event_transform(e, float(fx.default_scale(file)))
	var bind = str(e.get("BindParent", "1")).strip_edges() != "0"
	var hook = str(e.get("hook", ""))
	var sk = model.get_node_or_null("Skeleton3D") as Skeleton3D
	var bone = _bone(sk, hook) if sk != null and hook != "" else -1
	var h = -1
	if bone >= 0:
		var k = CoGfx.bone_scale_at(model, sk, bone) if model is Node3D else 1.0
		if not is_equal_approx(k, 1.0):
			local = Transform3D(Basis.from_scale(Vector3.ONE / k) * local.basis, local.origin)
		if bind:
			GpuAnim.follow(model, bone)
			h = fx.play_on_bone(file, sk, bone, local)
		else: # BindParent 0: einmal an den Haken gesetzt, dann bleibt es in der Welt
			h = fx.play(file, sk.global_transform * GpuAnim.bone_pose(model, sk, bone) * local)
	elif bind and model is Node3D:
		h = fx.play_on_node(file, model, local)
	else:
		h = fx.play(file, ((model as Node3D).global_transform if model is Node3D else (fig as Node3D).global_transform) * local)
	if h < 0:
		return
	fx.set_speed(h, float(e.get("GfxSpeed", "1")))
	fx.set_alpha(h, float(e.get("GfxAlpha", "1")))
	fx.set_once(h, true)
	fx.set_life(h, life, fade_ms(e))
	native_played += 1
	_track(fig, h)

# FadeOut eines Aktions-Ereignisses in ms (FX_BASE_INFO::Load: Version 15 - 49 ein Schalter, ab 50 die Zeit; negativ = 0)
static func fade_ms(e: Dictionary) -> int:
	var v = str(e.get("FadeOut", str(FADE_DEFAULT))).strip_edges()
	var ms = int(v) if v.is_valid_int() else FADE_DEFAULT
	if ms == 1: # alte Dateien (Version unter 50): 1 = an
		ms = FADE_DEFAULT
	return clampi(ms, 0, FADE_MAX)

func _expire_after(holder: Node, gfx: Node, life: float, fade: int) -> void:
	holder.set_meta("fade_gfx", gfx)
	holder.set_meta("fade_ms", fade)
	get_tree().create_timer(life).timeout.connect(fade_out.bind(holder))

# Ausblenden (QueueFadeOutGfx): die GFX läuft weiter, Alpha linear von jetzt auf 0, dann weg; ohne FadeOut sofort.
# Ein ausblendendes GFX zählt nicht mehr zu den laufenden der Figur (stop_events lässt es ausklingen). Eine an Figur / Haken
# gebundene GFX (Aktions-Ereignis, Meta bound) bleibt dabei stehen, wo sie gerade ist: die Bindung (GFX_BINDING) endet mit
# ihrer TimeSpan bzw. der Aktion (A3DCombActDynData::ExpireActFx / RemoveAllActiveFx), danach führt das Original die GFX in
# der Ausblend-Liste nicht mehr nach (A3DGFXExMan::UpdateFadeOutGfxLst) - sonst drehte z.B. der Nachhall von Kehlenschnitt
# mit der Figur
func fade_out(holder) -> void: # ungetypt: der Zeitgeber (_expire_after) kann einen schon freigegebenen Halter liefern
	if not is_instance_valid(holder) or holder.is_queued_for_deletion() or holder.has_meta("fading"):
		return
	holder.set_meta("fading", true)
	for key in _event_nodes:
		_event_nodes[key].erase(holder)
	var gfx = holder.get_meta("fade_gfx", null)
	var ms = int(holder.get_meta("fade_ms", 0))
	if ms <= 0 or not is_instance_valid(gfx) or not "Alpha" in gfx or not holder.is_inside_tree():
		holder.queue_free()
		return
	if holder.has_meta("bound"):
		holder = _unbind(holder, gfx)
	if gfx.has_method("start_fade_out"):
		gfx.start_fade_out() # Elemente mit CanDoFadeOut 0 sind sofort weg
	var tw = holder.create_tween()
	tw.tween_property(gfx, "Alpha", 0.0, ms / 1000.0)
	tw.tween_callback(holder.queue_free)

# Gebundene GFX von der Figur lösen, Lage in der Welt bleibt (unter diesem Knoten) -> Knoten, der jetzt ausblendet und dann frei
# wird (die GFX selbst; ein BoneAttachment3D als Halter ist dann weg)
func _unbind(holder: Node, gfx: Node) -> Node:
	if not gfx is Node3D or gfx.get_parent() == self:
		return holder
	gfx.reparent(self) # Weltlage bleibt; die Lage-Geschichte (gfx_world_trail.gd) zieht mit
	gfx.set_meta("fading", true)
	if holder != gfx:
		holder.queue_free()
		if gfx.has_signal("gfx_finished"): # einmal abgespielt (_play_once): jetzt die GFX selbst frei, der Halter ist weg
			for c in gfx.gfx_finished.get_connections():
				var cb: Callable = c["callable"]
				if cb.get_object() == self and cb.get_method() == "_gfx_done":
					gfx.gfx_finished.disconnect(cb)
					gfx.gfx_finished.connect(_gfx_done.bind(gfx), CONNECT_ONE_SHOT)
	return gfx

# Einmal abgespielt (gfx_data_node.gd play_once / gfx_finished): weg, auch mitten im Ausblenden (UpdateFadeOutGfxLst:
# ST_STOP beendet das Ausblenden)
func _gfx_done(holder) -> void: # ungetypt: ein schon freigegebener Halter darf ankommen
	if not is_instance_valid(holder) or holder.is_queued_for_deletion():
		return
	for key in _event_nodes:
		_event_nodes[key].erase(holder)
	holder.queue_free()

func _free_if_valid(n) -> void: # ungetypt: der Zeitgeber kann ein schon freigegebenes Objekt liefern
	if is_instance_valid(n) and not n.is_queued_for_deletion():
		n.queue_free()

# GFX einmal abspielen lassen (Aktions- und Treffer-GFX wie A3DGFXEx im Spiel); holder wird frei, wenn sie fertig ist
static func _play_once(node: Node, holder: Node, done: Callable) -> void:
	if not "play_once" in node:
		return
	node.play_once = true
	node.gfx_finished.connect(done.bind(holder), CONNECT_ONE_SHOT)

# Lage eines Aktions-GFX zu seinem Haken bzw. zum Modell wie GFX_BINDING::CalcGfxParentTM (A3DCombinedAction.cpp):
# matTran = Drehung HookPitch / HookYaw / HookRot (EulerAngleToQuad) mit Versatz HookOffset, Größe GfxScale mal die
# Grundgröße der .gfx (def_scale = DedaultScale, A3DGFXEx::CalcActualScale)
static func event_transform(e: Dictionary, def_scale: float = 1.0) -> Transform3D:
	return CoGfx.tran_matrix(e, maxf(0.01, def_scale) * maxf(0.01, float(e.get("GfxScale", "1"))))

# Dauer-GFX eines Statuseffekts (CECModel::PlayGfx am Haken, ohne Haken CECPlayer::_PlayBindGfx an der Figur):
# bleibt, bis der Aufrufer es mit detach() beendet (das GFX wiederholt sich selbst). Fehlt dem Modell
# der Haken, sitzt es in halber Höhe der Figur. Ungebundene Partikel (IsBind 0) bekommen die Lage-Geschichte
# (gfx_world_trail.gd): sie bleiben beim Laufen zurück wie im Original
# Nativ (C1c): ein Griff des Effekt-Managers statt des Knotens, gleiche Lage und Größe; freigeben mit detach()
func attach(fig: Node3D, model: Node, gfx_path: String, hook: String) -> Variant:
	attached_bone = ""
	if not is_instance_valid(fig):
		return null
	var sk = model.get_node_or_null("Skeleton3D") as Skeleton3D if is_instance_valid(model) else null
	var bone = _bone(sk, hook) if sk != null and hook != "" else -1
	if bone >= 0:
		attached_bone = sk.get_bone_name(bone)
	if native(gfx_path):
		var h = _attach_native(fig, model, gfx_path, hook, sk, bone)
		if h >= 0:
			return h
	var scene = _scene(gfx_path)
	if scene == null:
		return null
	var node: Node3D = scene.instantiate()
	if bone >= 0:
		var ba = BoneAttachment3D.new()
		ba.bone_name = sk.get_bone_name(bone)
		sk.add_child(ba)
		GpuAnim.follow(model, bone)
		ba.add_child(node)
		var k = CoGfx.bone_scale_at(model, sk, bone) if model is Node3D else 1.0
		if not is_equal_approx(k, 1.0):
			node.scale = node.scale / k # Knochen-Maßstab der .ecm: die GFX behält ihre Größe (wie die CoGfx)
		WorldTrail.enable(node) # z.B. Staubspur beim Überfall (加速.gfx): ungebundene Partikel bleiben in der Welt zurück
		return ba
	var parent: Node3D = model if is_instance_valid(model) and model is Node3D else fig
	parent.add_child(node)
	if hook != "":
		node.global_position = fig.global_position + Vector3.UP * _height(fig) * 0.5
	WorldTrail.enable(node)
	return node

# attach über den Effekt-Manager: am Knochen mit seinem Maßstab ausgeglichen, sonst am Modell bzw. an der Figur (Haken fehlt:
# halbe Höhe der Figur), Größe = DedaultScale wie die Wurzel der Szene -> Griff, -1 = ging nicht
func _attach_native(fig: Node3D, model: Node, file: String, hook: String, sk: Skeleton3D, bone: int) -> int:
	var size = float(fx.default_scale(file))
	var h = -1
	if bone >= 0:
		var k = CoGfx.bone_scale_at(model, sk, bone) if model is Node3D else 1.0
		GpuAnim.follow(model, bone)
		h = fx.play_on_bone(file, sk, bone, Transform3D(Basis.from_scale(Vector3.ONE * size / maxf(0.0001, k)), Vector3.ZERO))
	else:
		var parent: Node3D = model if is_instance_valid(model) and model is Node3D else fig
		var local = Transform3D(Basis.from_scale(Vector3.ONE * size), Vector3.ZERO)
		if hook != "" and parent.is_inside_tree():
			local.origin = parent.global_transform.affine_inverse() * (fig.global_position + Vector3.UP * _height(fig) * 0.5)
		h = fx.play_on_node(file, parent, local)
	if h >= 0:
		native_played += 1
	return h

# Einmal-GFX an der Figur (Stufenaufstieg, Verwandlung, Seelen-Wirbel): attach für einen Durchlauf der .gfx, begrenzt auf
# min_s - max_s (das GFX wiederholt sich sonst), danach weg -> Griff, Knoten oder null
func attach_for(fig: Node3D, model: Node, gfx_path: String, hook: String, min_s: float, max_s: float) -> Variant:
	var n = attach(fig, model, gfx_path, hook)
	if typeof(n) == TYPE_INT:
		fx.set_life(n, clampf(float(fx.loop_length_ms(gfx_path)) / 1000.0, min_s, max_s), 0.0)
	elif n != null:
		var g = n if n.has_method("player_length_ms") else n.find_child("*", false, false)
		var life = max_s
		if g != null and g.has_method("player_length_ms"):
			life = clampf(g.player_length_ms() / 1000.0, min_s, max_s)
		get_tree().create_timer(life).timeout.connect(_free_if_valid.bind(n)) # die Figur kann vorher frei werden
	return n

# Läuft die GFX noch (Griff des Managers oder Knoten)?
func attached(n) -> bool:
	if typeof(n) == TYPE_INT:
		return fx != null and fx.alive(n)
	return is_instance_valid(n) and n is Node and not n.is_queued_for_deletion() # erst prüfen: "is" auf Freigegebenem ist ein Fehler

# GFX sofort beenden: Griff zurück in den Vorrat, Knoten frei
func detach(n) -> void:
	if typeof(n) == TYPE_INT:
		if fx != null:
			fx.stop(n)
	elif is_instance_valid(n) and n is Node and not n.is_queued_for_deletion():
		n.queue_free()

# Frei stehende GFX (Zielring, Klickziel, Seelen-Kugeln, Wellen; C1c): Griff des Effekt-Managers, sonst ein Knoten der Szene
# unter parent. xform ohne die Grundgröße der .gfx (DedaultScale, kommt dazu wie die Wurzel der Szene); trail: ungebundene
# Partikel bleiben in der Welt (gfx_world_trail.gd) -> Griff, Knoten oder null
func spawn(gfx_path: String, xform: Transform3D, parent: Node, trail: bool = false) -> Variant:
	if native(gfx_path):
		var h = fx.play(gfx_path, _sized(xform, float(fx.default_scale(gfx_path))))
		if h >= 0:
			native_played += 1
			return h
	var scene = _scene(gfx_path)
	if scene == null or parent == null:
		return null
	var node: Node3D = scene.instantiate()
	node.set_meta(&"spawn_basis", node.basis)
	parent.add_child(node)
	node.global_transform = Transform3D(xform.basis * node.basis, xform.origin)
	if trail:
		WorldTrail.enable(node)
	return node

# GFX an einem Knoten (folgt ihm, ist mit ihm unsichtbar, endet mit ihm; local ohne Grundgröße wie bei spawn): Griff, sonst ein
# Kind-Knoten der Szene -> Griff, Knoten oder null
func spawn_on(gfx_path: String, on: Node3D, local: Transform3D = Transform3D.IDENTITY) -> Variant:
	if not is_instance_valid(on):
		return null
	if native(gfx_path):
		var h = fx.play_on_node(gfx_path, on, _sized(local, float(fx.default_scale(gfx_path))))
		if h >= 0:
			native_played += 1
			return h
	var scene = _scene(gfx_path)
	if scene == null:
		return null
	var node: Node3D = scene.instantiate()
	node.transform = Transform3D(local.basis * node.basis, local.origin)
	on.add_child(node)
	return node

# Frei stehende GFX (spawn) an einen neuen Ort, xform wie bei spawn
func place(n, gfx_path: String, xform: Transform3D) -> void:
	if typeof(n) == TYPE_INT:
		if fx != null:
			fx.place(n, _sized(xform, float(fx.default_scale(gfx_path))))
	elif attached(n):
		n.global_transform = Transform3D(xform.basis * (n.get_meta(&"spawn_basis", Basis.IDENTITY) as Basis), xform.origin)

# Lage in der Welt (mit Grundgröße); beendet: IDENTITY
func placement(n) -> Transform3D:
	if typeof(n) == TYPE_INT:
		return fx.placement(n) if fx != null and fx.alive(n) else Transform3D.IDENTITY
	return (n as Node3D).global_transform if attached(n) and n is Node3D else Transform3D.IDENTITY

# Ausblenden über ms wie fade_out (läuft weiter, wird linear durchsichtig, dann weg; 0 = sofort): Griff oder Knoten
func fade(n, ms: int) -> void:
	if typeof(n) == TYPE_INT:
		if fx != null:
			fx.fade_out(n, float(ms))
	elif attached(n):
		if not n.has_meta("fade_gfx"):
			n.set_meta("fade_gfx", n)
			n.set_meta("fade_ms", ms)
		fade_out(n)

# Blendet die GFX gerade aus?
func fading(n) -> bool:
	if typeof(n) == TYPE_INT:
		return fx != null and fx.is_fading(n)
	return attached(n) and n.has_meta("fading")

static func _sized(xform: Transform3D, size: float) -> Transform3D:
	return Transform3D(xform.basis * Basis.from_scale(Vector3.ONE * size), xform.origin)

# Knochen eines Hakens (Groß- / Kleinschreibung egal), -1 = fehlt
static func _bone(sk: Skeleton3D, hook: String) -> int:
	var want = hook.to_lower()
	for i in sk.get_bone_count():
		if sk.get_bone_name(i).to_lower() == want:
			return i
	return -1

func pending(target: Node) -> int:
	return int(_pending.get(target.get_instance_id(), 0)) if is_instance_valid(target) else 0

# "Flug"-GFX eines Angriffspunkts am Ziel (enumOnTarget 7 / enumOnTargetFix 13, A3DSkillGfxEvent / CGfxOnTargetMove): sie
# liegt an der Endlage des Flugs (fly end_pos, meist die Füße) am Ziel, +Z vom Angreifer zum Ziel (waagrecht), 7 folgt dem
# Ziel, 13 bleibt am Ort; sie läuft einmal, höchstens fly_time (MaxFlyTime). Vorher verworfen - z.B. die Naturwut des
# Magiers (法师_雷鸣术.att: 雷鸣术_击中 = Wolke über dem Ziel und zwei Blitze bei 2,05 / 2,45 s) zeigte nur einen Schlag.
# -> Einschläge auf der Uhr clock_ms (_strikes; leer mit eigenem Treffer-GFX: dann zählt die Landung)
func _on_target(att: Dictionary, attacker, target) -> Array:
	var fly: Dictionary = att.get("fly", {})
	var file = str(fly.get("gfx", ""))
	var pos = _pos_of(target, target.get("model"), fly.get("end_pos", {"bottom": true}))
	var dir = Vector3.FORWARD
	if is_instance_valid(attacker):
		var d = target.global_position - attacker.global_position
		d.y = 0
		if d.length() > 0.001:
			dir = d.normalized()
	var world = Transform3D(dir_basis(dir, float(fly.get("scale", 1.0))), pos)
	var life = maxf(0.1, int(att.get("fly_time", 5000)) / 1000.0)
	var n = null
	if int(att.get("move_mode", 7)) == MOVE_ON_TARGET_FIX:
		n = spawn(file, world, self)
	else:
		n = spawn_on(file, target, target.global_transform.affine_inverse() * world)
	on_target_plays += 1
	last_on_target = n
	if typeof(n) == TYPE_INT:
		fx.set_once(n, true)
		fx.set_life(n, life, 0.0)
	elif n is Node:
		_play_once(n, n, _free_if_valid)
		get_tree().create_timer(life).timeout.connect(_free_if_valid.bind(n))
	if n == null or str(att.get("hit", {}).get("gfx", "")) != "":
		return []
	return _strikes(file, n).filter(func(ms): return ms < life * 1000.0).map(func(ms): return clock_ms + ms)

# Einschläge in einem Effekt am Ziel: Unter-GFX (Container 200), die erst ab STRIKE_MIN einschlagen (ihr erster Blitz, ohne
# Blitze ihr erstes Element), in ms seit dem Start (Tempo der Datei eingerechnet), aufsteigend. Von den Klassen-Fertigkeiten
# hat das nur die Naturwut (798, 2006): 2087,5 und 2487,5 ms
# n: Griff oder Knoten der GFX (Knoten-Szene: Container unter den Element-Knoten, gfx_container_200.gd)
func _strikes(file: String, n) -> Array:
	if _strike_ms.has(file):
		return _strike_ms[file]
	var out = []
	if typeof(n) == TYPE_INT:
		var speed = maxf(0.01, absf(float(fx.file_speed(file)))) if fx.has_method("sub_starts") else 1.0
		for ms in fx.sub_starts(file) if fx.has_method("sub_starts") else []: # ältere Bibliothek: ohne
			out.append(float(ms) / speed)
	elif n is Node:
		var speed = maxf(0.01, absf(float(n.actual_speed()))) if n.has_method("actual_speed") else 1.0
		for c in n.find_children("GfxContainer_GFX*", "Node3D", true, false):
			var sub = c.get_node_or_null("Sub_GFX")
			if sub == null or not "Gfx_Path" in c or c.get("Is_Dummy") or _in_sub_gfx(c, n):
				continue
			var first = [INF, INF] # frühester Blitz (LightningEx_GFX / Lightning_GFX), frühestes anderes Element
			for e in sub.find_children("*", "GeometryInstance3D", true, false):
				var ms = e.material_override.get_shader_parameter("LocalStartTime") if e.material_override is ShaderMaterial else null
				if ms != null:
					var k = 0 if str(e.name).begins_with("Lightning") else 1
					first[k] = minf(first[k], float(ms))
			var hit_ms = first[0] if first[0] != INF else (first[1] if first[1] != INF else 0.0)
			out.append((float(c.LocalStartTime) + hit_ms / maxf(0.01, absf(c.Play_Speed * c.Sub_Gfx_Speed))) / speed)
	out = out.filter(func(ms): return ms >= STRIKE_MIN)
	out.sort()
	_strike_ms[file] = out
	return out

# Knoten in einer Unter-GFX (nicht selbst Element der Datei)?
static func _in_sub_gfx(c: Node, root: Node) -> bool:
	var p = c.get_parent()
	while p != null and p != root:
		if p.name == &"Sub_GFX":
			return true
		p = p.get_parent()
	return false

# cb nach dem letzten ausstehenden Einschlag auf target (sofort, wenn keiner aussteht)
func after_impacts(target: Node, cb: Callable) -> void:
	if pending(target) == 0:
		cb.call()
		return
	var key = target.get_instance_id()
	if not _after.has(key):
		_after[key] = []
	_after[key].append(cb)


# ====================================================
# ABLAUF
# ====================================================
# Figuren als Variant: sie können inzwischen freigegeben sein
func _fire(attacker, model, att_path: String, target, key: int, impact: Callable, shot: Dictionary = {}) -> void:
	if not is_instance_valid(target) or not is_instance_valid(attacker) or not target.is_inside_tree():
		if not shot.is_empty():
			_shot_landed(shot)
		elif impact.is_valid():
			_impact(key, impact)
		return
	var att = _att_of(att_path)
	var fly: Dictionary = att.get("fly", {})
	var mode = int(att.get("move_mode", 7))
	if mode in ON_TARGET and str(fly.get("gfx", "")) != "":
		var at = _on_target(att, attacker, target)
		if not shot.is_empty():
			shot["strikes"] = at
	var fly_gfx = str(fly.get("gfx", "")) if not mode in ON_TARGET else ""
	var is_native = native(fly_gfx)
	var scene = _scene(fly_gfx) if fly_gfx != "" and not is_native else null
	if scene == null and not is_native:
		_hit(att, attacker, target, key, impact, shot)
		return
	var from = _pos_of(attacker, model if is_instance_valid(model) else null, fly.get("pos", {}))
	var to = _pos_of(target, target.get("model"), att.get("hit", {}).get("pos", {}))
	var node: Node3D = null
	var h = -1
	var size: float
	if is_native:
		size = float(fx.default_scale(fly_gfx)) * float(fly.get("scale", 1.0))
		h = fx.play(fly_gfx, Transform3D(dir_basis((to - from).normalized(), size), from))
		native_played += 1
	else:
		node = scene.instantiate()
		add_child(node)
		node.global_position = from
		node.scale = node.scale * float(fly.get("scale", 1.0)) # mal die Grundgröße der .gfx (DedaultScale, CalcActualScale)
		size = node.scale.x
	var f = {"node": node, "handle": h, "size": size, "pos": from, "att": att, "attacker": attacker, "target": target, "key": key,
		"impact": impact, "shot": shot, "from": from, "t": 0.0,
		"mode": mode, "speed": maxf(0.1, float(att.get("fly_speed", 20.0))), "max": maxf(0.1, int(att.get("fly_time", 0)) / 1000.0)}
	if mode == MOVE_CUSTOM_PARABOLIC:
		# CGfxCustomParabolicMove::StartMove: waagrecht gerade zum Ziel, dazu ein Bogen entlang der um -InitYaw um die
		# Flugrichtung gedrehten Senkrechten
		var c: Dictionary = att.get("custom", {})
		var horz = (to - from).normalized() if (to - from).length() > 0.001 else Vector3.FORWARD
		f["hpos"] = from
		f["pdir"] = Quaternion(horz, deg_to_rad(-float(c.get("init_yaw", 0.0)))) * Vector3.UP
		f["ang"] = -float(c.get("angle_speed", 0.0)) * TAU # rad / s
		f["fix"] = absf(float(c.get("fix_amplitude", 0.0)))
		f["prop"] = absf(float(c.get("proportional_amplitude", 0.0)))
		f["seg"] = maxi(1, absi(int(c.get("seg", 1))))
	if mode == MOVE_PARABOLIC:
		var flat = Vector3(to.x - from.x, 0, to.z - from.z)
		var dist = flat.length()
		f["total"] = maxf(0.01, dist / f["speed"])
		f["vel"] = flat.normalized() * f["speed"] if dist > 0.001 else Vector3.ZERO
		f["vy"] = (to.y - from.y) / f["total"] + 0.5 * GRAVITY * f["total"]
	if node != null:
		_orient(node, (to - from).normalized())
	_flying.append(f)

func _process(delta: float) -> void:
	clock_ms += delta * 1000.0
	for f in _flying.duplicate():
		var node: Node3D = f["node"]
		var target = f["target"]
		var alive = is_instance_valid(target) and target.is_inside_tree()
		f["t"] += delta
		var arrived = false
		var pos: Vector3 = f["pos"]
		var dir = Vector3.ZERO
		if f["mode"] == MOVE_PARABOLIC:
			var t = minf(f["t"], f["total"])
			var vy = f["vy"] - GRAVITY * t
			pos = f["from"] + f["vel"] * t + Vector3(0, 0.5 * (vy + f["vy"]) * t, 0)
			dir = (f["vel"] + Vector3(0, vy, 0)).normalized()
			arrived = f["t"] >= f["total"]
		elif f["mode"] == MOVE_CUSTOM_PARABOLIC: # CGfxCustomParabolicMove::TickMove: Sinus-Bogen über den Rest des Wegs
			var to = _pos_of(target, target.get("model"), f["att"].get("hit", {}).get("pos", {})) if alive else f["hpos"]
			var hd: Vector3 = to - f["hpos"]
			var rest = hd.length()
			var hdir = hd / rest if rest > 0.000001 else Vector3.FORWARD
			var step = f["speed"] * delta
			if step >= rest:
				f["hpos"] = to
				arrived = true
			else:
				f["hpos"] += hdir * step
			var total = maxf(0.001, (to - f["from"]).length() / f["seg"])
			var amp = f["fix"] if f["fix"] != 0.0 else total * f["prop"]
			if f["ang"] != 0.0:
				f["pdir"] = Quaternion(hdir, f["ang"] * delta) * f["pdir"]
			var np: Vector3 = f["hpos"] + f["pdir"] * (amp * absf(sin(rest * PI / total)))
			dir = (np - pos).normalized() if (np - pos).length() > 0.000001 else hdir
			pos = np
		else: # gerade, folgt dem Ziel
			var to = _pos_of(target, target.get("model"), f["att"].get("hit", {}).get("pos", {})) if alive else pos
			var d = to - pos
			var step = f["speed"] * delta
			if step >= d.length():
				pos = to
				arrived = true
			else:
				pos += d.normalized() * step
				dir = d.normalized()
		f["pos"] = pos
		if node != null:
			if dir != Vector3.ZERO:
				_orient(node, dir)
			node.global_position = pos
		elif fx != null:
			var h: int = f["handle"]
			var basis = dir_basis(dir, f["size"]) if dir != Vector3.ZERO else fx.placement(h).basis
			fx.place(h, Transform3D(basis, pos))
		if arrived or f["t"] >= f["max"] or not alive:
			_flying.erase(f)
			if node != null:
				node.queue_free()
			elif fx != null:
				fx.stop(f["handle"])
			if alive:
				_hit(f["att"], f["attacker"], target, f["key"], f["impact"], f["shot"])
			elif not f["shot"].is_empty():
				_shot_landed(f["shot"])
			elif f["impact"].is_valid():
				_impact(f["key"], f["impact"])

# Treffer-GFX am Ziel, dann die Wirkung (Abschuss mit der Aktion: sobald die Meldung da ist)
func _hit(att: Dictionary, attacker, target, key: int, impact: Callable, shot: Dictionary = {}) -> void:
	var hit: Dictionary = att.get("hit", {})
	var hit_gfx = str(hit.get("gfx", ""))
	var on_target = is_instance_valid(target) and target.is_inside_tree()
	if on_target and native(hit_gfx):
		_hit_native(hit, hit_gfx, attacker, target)
		on_target = false # gespielt
	var scene = _scene(hit_gfx) if on_target else null
	if scene != null:
		var node: Node3D = scene.instantiate()
		add_child(node)
		node.global_position = _pos_of(target, target.get("model"), hit.get("pos", {}))
		var dir = Vector3.FORWARD
		if is_instance_valid(attacker):
			var d = target.global_position - attacker.global_position
			d.y = 0
			if d.length() > 0.001:
				dir = d.normalized()
		_orient(node, dir)
		var s = float(hit.get("scale", 1.0))
		var def_scale = node.scale.x # Grundgröße der .gfx (DedaultScale): A3DGFXEx::CalcActualScale = DefScale * Scale
		if hit.get("rel_scale", false):
			s = clampf(_height(target) / maxf(0.01, float(hit.get("target_scale", 1.8))) * s, float(hit.get("min_scale", 0.01)),
				float(hit.get("max_scale", 99999.0)))
		node.scale = Vector3.ONE * s * def_scale
		# Einmal abspielen, bis alle Elemente fertig sind (A3DSkillGfxEvent: ST_STOP gibt das Treffer-GFX frei); ein endloses
		# höchstens HIT_MAX_LIFE s; Zeitgeber als Rückfall, falls der Kopf nicht tickt
		var life = MAX_LIFE
		if node.has_method("end_ms"):
			_play_once(node, node, _free_if_valid)
			var end = float(node.end_ms())
			var speed = maxf(0.01, float(node.actual_speed()))
			life = HIT_MAX_LIFE if end == INF else end / speed / 1000.0 + 0.25
		get_tree().create_timer(life).timeout.connect(_free_if_valid.bind(node))
	if not shot.is_empty():
		_shot_landed(shot)
	elif impact.is_valid():
		_impact(key, impact)

# Treffer-GFX über den Effekt-Manager: Lage, Richtung und Größe wie _hit mit Knoten, einmal abgespielt, endlos höchstens
# HIT_MAX_LIFE s
func _hit_native(hit: Dictionary, file: String, attacker, target) -> void:
	var pos = _pos_of(target, target.get("model"), hit.get("pos", {}))
	var dir = Vector3.FORWARD
	if is_instance_valid(attacker):
		var d = target.global_position - attacker.global_position
		d.y = 0
		if d.length() > 0.001:
			dir = d.normalized()
	var s = float(hit.get("scale", 1.0))
	if hit.get("rel_scale", false):
		s = clampf(_height(target) / maxf(0.01, float(hit.get("target_scale", 1.8))) * s, float(hit.get("min_scale", 0.01)),
			float(hit.get("max_scale", 99999.0)))
	var h = fx.play(file, Transform3D(dir_basis(dir, s * float(fx.default_scale(file))), pos))
	if h < 0:
		return
	fx.set_once(h, true)
	if float(fx.end_ms(file)) == INF:
		fx.set_life(h, HIT_MAX_LIFE, 0.0)
	native_played += 1
	last_hit_native = h

func _impact(key: int, impact: Callable) -> void:
	if impact.is_valid():
		impact.call()
	var n = int(_pending.get(key, 0)) - 1
	if n > 0:
		_pending[key] = n
		return
	_pending.erase(key)
	for cb in _after.get(key, []):
		if cb.is_valid():
			cb.call()
	_after.erase(key)


# ====================================================
# HILFEN
# ====================================================
func _att_of(path: String) -> Dictionary:
	if not _att.has(path):
		# eingelesen und umgewandelt (Leiste EXPORT: <att>_att.bin), sonst aus den Spieldaten (ecm_importer.gd att_of)
		_att[path] = importer.att_of(path) if importer != null else {}
	return _att[path]

func _scene(gfx_path: String) -> PackedScene:
	if gfx_path == "" or importer == null:
		return null
	if not _gfx.has(gfx_path) and store != null and store.scene(gfx_path) != null:
		_gfx[gfx_path] = store.scene(gfx_path) # aus dem Vorrat: schon geladen, nichts zu bauen
		fresh.append(gfx_path)
	if not _gfx.has(gfx_path):
		var t0 = Time.get_ticks_usec()
		_gfx[gfx_path] = importer.gfx_scene(gfx_path)
		built += 1
		if not _prewarming:
			late_loads.append([gfx_path, (Time.get_ticks_usec() - t0) / 1000.0])
		if _gfx[gfx_path] != null:
			fresh.append(gfx_path)
	return _gfx[gfx_path]

func _sound(path: String) -> AudioStream:
	if path == "" or importer == null:
		return null
	if not _snd.has(path) and store != null and store.sound(path) != null:
		_snd[path] = store.sound(path)
	if not _snd.has(path):
		var t0 = Time.get_ticks_usec()
		_snd[path] = importer.source_sound(path)
		if not _prewarming:
			late_loads.append([path, (Time.get_ticks_usec() - t0) / 1000.0])
	return _snd[path]

# Ort an einer Figur wie A3DSkillGfxMan GetPositionById: Haken des Modells, sonst Mitte bzw. Füße
func _pos_of(fig, model, pos: Dictionary) -> Vector3:
	if not is_instance_valid(fig):
		return Vector3.ZERO
	var hook = str(pos.get("hook", ""))
	var sk = model.get_node_or_null("Skeleton3D") if model is Node else null
	if hook != "" and sk is Skeleton3D:
		var want = hook.to_lower()
		for i in sk.get_bone_count():
			if sk.get_bone_name(i).to_lower() == want:
				return sk.global_transform * GpuAnim.bone_pose(model, sk, i).origin + pos.get("offset", Vector3.ZERO)
	var p = fig.global_position
	if not pos.get("bottom", false):
		p.y += _height(fig) * 0.5
	return p + pos.get("offset", Vector3.ZERO)

static func _height(fig: Node) -> float:
	var h = fig.get("height") if is_instance_valid(fig) else null
	return float(h) if h != null and float(h) > 0.1 else DEFAULT_HEIGHT

# +Z der GFX in Flugrichtung (Angelica: Dir = +Z, Up = +Y)
static func _orient(node: Node3D, dir: Vector3) -> void:
	if dir.length() < 0.001:
		return
	node.global_basis = dir_basis(dir, 1.0) * Basis.from_scale(node.scale)

# Drehung mit +Z in Richtung dir, mal Größe size
static func dir_basis(dir: Vector3, size: float) -> Basis:
	if dir.length() < 0.001:
		return Basis.from_scale(Vector3.ONE * size)
	var up = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var x = up.cross(dir).normalized()
	return Basis(x, dir.cross(x).normalized(), dir) * Basis.from_scale(Vector3.ONE * size)
