@tool
extends "fw_gfx_model.gd"

# ====================================================
# Halter eines ECModel-Elements 230 der nativen Laufzeit (Performance-Fahrplan 4, S3k): ein ganzes Spielmodell aus einer .ecm
# mit einer kombinierten Aktion. Lage, Farbe und Material wie beim Modell 160 (fw_gfx_model.gd, Treiber gfx_ecmodel_230.gd),
# dazu wie das Original (A3DGFXECModel::Play = ShowCoGfx + PlayActionByName), was der Knoten-Version fehlt:
#   Aktion     Folge der Grundaktionen mit ihren Durchläufen (A3DCombActDynData::UpdateAct), danach bleibt das letzte Bild;
#              der Knoten spielt nur die erste. Die 100 ms Überblendung zwischen zwei Grundaktionen fehlt.
#   CoGfx      die dauerhaften GFX am Modell (native Platzhalter fw_gfx_slot.gd, late: dieser Halter startet und beendet sie)
#   Ereignisse GFX der Aktion (EventType 100) auf der Zeitachse der Aktion. Eine Grundaktion mit mehreren Durchläufen spult die
#              Zeit zurück (LoopCurAct) und löst ihre Ereignisse erneut aus, solange sie nicht noch laufen (Once: nur im
#              ersten Durchlauf); beginnt die ganze Aktion neu (LoopNext), blenden alle aus. Ohne TimeSpan läuft eine GFX, bis
#              sie selbst endet. Klänge (101) kommen in den ECModels der GFX nicht vor.
#   GfxParam   Blitz-Endpunkte an Haken (ID_PARAM_LTN_POS1 / 2) je Bild
# ECModels in den GFX eines ECModels legt das Original nicht an (IsCreatedByGFXECM): fw_gfx.gd bereitet solche GFX nicht vor.
# Der Manager ruft fw_apply, während er selbst rechnet: alles, was ihn aufruft, läuft deshalb aufgeschoben (_sync, _drop).
# ====================================================

const Slot = preload("fw_gfx_slot.gd")
const CoGfx = preload("../ECM/ecm_cogfx.gd")
const ECM_DRIVER = "res://addons/PWE-Manager/GFX/gfx_ecmodel_230.gd"
const ECM_SELF = "res://addons/PWE-Manager/Runtime/fw_gfx_ecm.gd"
const FADE_DEFAULT = 1000 # ms, DEFAULT_GFX_FADE_OUT_TIME (attack_fx.gd fade_ms)
const FADE_MAX = 2000

@export var seq: Array = [] # Grundaktionen der kombinierten Aktion: [[Name, Durchläufe], ...], -1 = endlos
@export var loops: int = 1 # Durchläufe der ganzen Aktion, -1 = endlos
@export var events: Array = [] # vorbereitete GFX-Ereignisse der Aktion (Meta action_events des Modells)

var _parts = [] # [[Animation oder "", Länge ms, Durchläufe, Beginn auf der Zeitachse ms], ...]
var _slots = []
var _on = false # CoGfx / Ereignisse laufen
var _last = {} # Zustand beim letzten _sync (_state)
var _live = [] # laufende Ereignisse: [Griff, Ereignis, Alpha des Ereignisses, [[Hash, 0 / 1, Knochen], ...]]
var _alpha = 1.0


func _ready() -> void:
	super._ready()
	if driver == null:
		return
	var at = 0.0
	for s in seq:
		var anim = driver._match_animation(driver._player, str(s[0])) if driver._player != null else &""
		var ms = driver._player.get_animation(anim).length * 1000.0 if anim != &"" else 0.0
		if ms <= 0.0:
			continue
		_parts.append([anim, ms, int(s[1]), at])
		at += ms
	if driver._model != null:
		for c in driver._model.find_children("*", "Node3D", true, false):
			if c.get_script() == Slot and c.late:
				_slots.append(c)

# Stelle der Aktion zur Zeit t ms: Grundaktion, ihr Durchlauf, der der ganzen Aktion, Zeit darin, Zeitachse der Ereignisse
func _state(t: float) -> Dictionary:
	if _parts.is_empty():
		return {"part": -1, "loop": 0, "whole": 0, "pos": 0.0, "line": t}
	var whole_ms = 0.0
	for p in _parts:
		whole_ms = INF if p[2] < 0 else whole_ms + p[1] * maxi(1, p[2])
	var whole = 0
	if is_finite(whole_ms):
		whole = int(t / whole_ms)
		if loops >= 0 and whole >= maxi(1, loops):
			var l = _parts[-1]
			return {"part": _parts.size() - 1, "loop": maxi(1, l[2]) - 1, "whole": maxi(1, loops) - 1, "pos": l[1], "line": l[3] + l[1]}
		t -= whole * whole_ms
	for i in _parts.size():
		var p = _parts[i]
		var span = INF if p[2] < 0 else p[1] * maxi(1, p[2])
		if t < span or i == _parts.size() - 1:
			var k = int(t / p[1])
			var pos = t - k * p[1]
			return {"part": i, "loop": k, "whole": whole, "pos": pos, "line": p[3] + pos}
		t -= span
	return {}

func _pose(action_ms: float) -> void:
	if driver._player == null or _parts.is_empty():
		return
	var s = _state(action_ms)
	var p = _parts[s["part"]]
	if driver._player.assigned_animation != p[0]:
		driver._player.play(p[0])
		driver._player.pause()
	driver._player.seek(minf(s["pos"], p[1] - 0.1) / 1000.0, true)

func fw_apply(world: Transform3D, local: Transform3D, color: Color, action_ms: float, el_ms: float = 0.0) -> void:
	super.fw_apply(world, local, color, action_ms, el_ms)
	if driver != null and not (_slots.is_empty() and events.is_empty()):
		_sync.call_deferred(action_ms, color.a)

# Die Instanz ist zu Ende (manager.rs stop_slot, aufgeschoben): alles am Modell sofort weg (StopAllActions(true), ShowCoGfx(false))
func fw_release() -> void:
	_drop(false)

func _sync(action_ms: float, alpha: float) -> void:
	var m = get_parent()
	if m == null or not is_inside_tree() or not m.has_method("play_on_node"):
		return
	var s = _state(action_ms)
	if not _on:
		_on = true
		_alpha = alpha
		for c in _slots:
			c.start(m, alpha)
		_fire_range(m, 0.0, s, true)
	else:
		if _last["whole"] != s["whole"] or (_last["part"] == s["part"] and _last["loop"] == s["loop"] and s["line"] < _last["line"]):
			_drop_events(true)
			_fire_range(m, 0.0, s, true)
		elif _last["part"] == s["part"] and _last["loop"] != s["loop"]:
			_fire_range(m, _parts[s["part"]][3], s, true)
		else:
			_fire_range(m, _last["line"], s, false)
		if absf(alpha - _alpha) > 0.002: # UseModelAlpha: Alpha des Modells (SetAlphaScale)
			_alpha = alpha
			for c in _slots:
				c.set_model_alpha(alpha)
			for l in _live:
				m.set_alpha(l[0], l[2] * (alpha if _with_model_alpha(l[1]) else 1.0))
	_last = s
	_links(m)

# Ereignisse mit Startzeit in (from, Stelle s] (first: from zählt mit), die nicht noch laufen
func _fire_range(m: Node3D, from: float, s: Dictionary, first: bool) -> void:
	for e in events:
		var t = float(e.get("start", 0))
		if t > s["line"] or t < from or (t == from and not first):
			continue
		if str(e.get("Once", "0")).strip_edges() == "1" and s["loop"] > 0:
			continue
		_live = _live.filter(func(l): return m.alive(l[0]))
		if _live.any(func(l): return is_same(l[1], e)):
			continue
		_fire(m, e)

func _fire(m: Node3D, e: Dictionary) -> void:
	var file = str(e["files"][0])
	var local = CoGfx.tran_matrix(e, maxf(0.01, float(m.default_scale(file))) * maxf(0.01, str(e.get("GfxScale", "1")).to_float()))
	var bound = str(e.get("BindParent", "1")).strip_edges() != "0"
	var model: Node3D = driver._model if driver._model is Node3D else driver
	var sk = model.get_node_or_null("Skeleton3D") as Skeleton3D
	var bone = _bone(sk, str(e.get("hook", "")))
	var h = -1
	if bone >= 0:
		var k = CoGfx.bone_scale_at(model, sk, bone)
		if not is_equal_approx(k, 1.0):
			local = Transform3D(Basis.from_scale(Vector3.ONE / k) * local.basis, local.origin)
		h = m.play_on_bone(file, sk, bone, local) if bound else m.play(file, sk.global_transform * sk.get_bone_global_pose(bone) * local)
	else:
		h = m.play_on_node(file, model, local) if bound else m.play(file, model.global_transform * local)
	if h < 0:
		return
	var span = str(e.get("TimeSpan", "-1")).to_int()
	var alpha = str(e.get("GfxAlpha", "1")).to_float()
	m.set_speed(h, str(e.get("GfxSpeed", "1")).to_float())
	m.set_alpha(h, alpha * (_alpha if _with_model_alpha(e) else 1.0))
	m.set_once(h, true)
	m.set_life(h, span / 1000.0 if span > 0 else -1.0, _fade_ms(e))
	var ends = []
	for p in e.get("params", []):
		var id = str(p.get("ParamId", "0")).to_int()
		var b = _bone(sk, str(p.get("ParamDataHook", "")))
		if id in [200, 201] and b >= 0:
			ends.append([str(p.get("ele", "")).strip_edges().hash(), id - 200, b])
	_live.append([h, e, alpha, ends])

# Blitz-Endpunkte an den Haken (InnerUpdateGfxParam)
func _links(m: Node3D) -> void:
	for l in _live:
		if l[3].is_empty() or not m.alive(l[0]):
			continue
		var sk = driver._model.get_node_or_null("Skeleton3D") as Skeleton3D
		for p in l[3]:
			m.set_lightning_end(l[0], p[0], p[1], sk.global_transform * sk.get_bone_global_pose(p[2]).origin)

func _drop(fade: bool) -> void:
	if not _on:
		return
	_on = false
	for c in _slots:
		c.stop()
	_drop_events(fade)

func _drop_events(fade: bool) -> void:
	var m = get_parent()
	if m != null and m.has_method("fade_out"):
		for l in _live:
			if m.alive(l[0]):
				m.fade_out(l[0], -1.0 if fade else 0.0)
	_live.clear()

static func _with_model_alpha(e: Dictionary) -> bool:
	return str(e.get("UseModelAlpha", "1")).strip_edges() != "0"

static func _fade_ms(e: Dictionary) -> int:
	var v = str(e.get("FadeOut", "")).strip_edges()
	var ms = int(v) if v.is_valid_int() else FADE_DEFAULT
	return clampi(FADE_DEFAULT if ms == 1 else ms, 0, FADE_MAX) # Dateien unter Version 50: 1 = an

static func _bone(sk: Skeleton3D, hook: String) -> int:
	var want = hook.strip_edges().to_lower()
	if sk == null or want == "":
		return -1
	for i in sk.get_bone_count():
		if sk.get_bone_name(i).to_lower() == want:
			return i
	return -1

# Vorlage wie fw_gfx_model.gd make: model = Szene der .ecm (CoGfx schon gegen Platzhalter getauscht), act_events = die
# vorbereiteten Ereignisse der Aktion, act_seq = {"base": [...], "base_loops": [[min, max], ...], "loops": n} (Meta action_seq)
static func make_ecm(info: Dictionary, model: PackedScene, act_events: Array, act_seq: Dictionary) -> Node3D:
	var h = make(info, model, null, ECM_SELF, ECM_DRIVER)
	h.events = act_events
	h.loops = int(act_seq.get("loops", 1))
	var base: Array = act_seq.get("base", [])
	h.get_child(0).get_node("Model_GFX").Base_Actions = PackedStringArray(base)
	var bl: Array = act_seq.get("base_loops", [])
	for i in base.size():
		h.seq.append([str(base[i]), int(bl[i][0]) if i < bl.size() else 1]) # Durchläufe: kleinster Wert (das Original würfelt)
	return h
