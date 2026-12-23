@tool
extends Node3D

# ====================================================
# Platzhalter einer GFX in einer Szene (Performance-Fahrplan 3, C1d): Karten-Effekt, CoGfx eines Modells oder einer Waffe. Seit
# K1 (2026-12-23) schreibt ihn schon der Import (ecm_importer.gd gfx_slot), mit Lage samt Grundgröße (DedaultScale), Tempo und
# Alpha; Karten-Effekte tragen ihre Metas (z.B. valid_time, angelica_world_objects.gd). Im Baum spielt er die GFX endlos über
# den Effekt-Manager der Welt (manager, setzt der Client; im Editor der von fw_gfx_editor.gd), an sich selbst gebunden:
# unsichtbar geschaltet (Tageszeit, Abstand, ausgeblendete Figur) zeichnet der Manager sie nicht, aus dem Baum genommen endet
# sie, wieder eingehängt beginnt sie neu. Eine noch nicht vorbereitete GFX bereitet prepare vor (setzt der Client). Gibt es
# in seiner 3D-Welt noch keinen Manager (Kacheln und Figur beim Betreten), wartet er bis use(). Eine eigene 3D-Welt
# (Figurenvorschau, Kopfbild) hat ihren eigenen Manager (fw_gfx.gd world_manager). Ohne native Laufzeit bleibt er leer - der
# Client meldet das einmal.
# GfxParam einer CoGfx (links): Blitze zwischen zwei Haken des Modells, z.B. am Drachen 黑龙王boss - er setzt ihre Endpunkte
# je Bild vor dem Manager auf die Lage der Haken jetzt (bei GPU-Figuren aus der Bank: ihr Skelett steht in der Ruhelage).
# paused hält die GFX an (Editor, Schalter Animate_In_Editor der Karten-Objekte).
# ====================================================

const GpuAnim = preload("../ECM/angelica_gpu_anim.gd")
const PRIORITY = 99 # nach den Animationen (0), vor dem Manager (manager.rs PROCESS_PRIORITY 100)

# Meta des Managers einer eigenen 3D-Welt: sein prepare. Nie in einer statischen Variable: ein Lambda, das beim Beenden noch dort
# steht, gibt Godot 4.7 nach den Skripten frei und beschädigt dabei den Speicher (Absturz beim Schließen, 2026-12-23)
const PREPARE_META = &"fx_prepare"
const EDITOR = "res://addons/PWE-Manager/Runtime/fw_gfx_editor.gd"

static var manager: Node3D = null # FwGfxManager der laufenden Welt (attack_fx.gd setup), null = keiner
static var prepare: Callable = Callable() # GfxPath: Vorlage vorbereiten (attack_fx.gd prepare)
static var _worlds = {} # Instanz-ID einer eigenen 3D-Welt -> Instanz-ID ihres Managers
static var _waiting = {} # Instanz-ID -> true: im Baum, bevor es einen Manager gab (use)

@export var gfx_path: String = "" # relativ zu gfx\, mit /
@export var speed: float = 1.0
@export var alpha: float = 1.0
@export var late: bool = false # CoGfx eines ECModels in einer GFX (S3k): sein Halter (fw_gfx_ecm.gd) ruft start / stop
@export var skeleton: NodePath # Skelett der Haken in links
@export var links: Array = [] # Blitz-Endpunkte: [[Name des Blitzes als hash(), 0 Anfang / 1 Ende, Haken-Knochen], ...]
var handle: int = -1
var _by: Node3D = null # Manager, der sie spielt
var _sk: Skeleton3D = null
var _bones = PackedInt32Array() # Knochen der Haken
var _ends = [] # Einträge aus links, deren Haken es gibt (wie _bones)
var paused = false:
	set(value):
		if paused != value:
			paused = value
			_apply_speed()
			if Engine.is_editor_hint():
				load(EDITOR).slot_changed(self)


func _ready() -> void:
	process_priority = PRIORITY
	set_process(handle >= 0 and not links.is_empty())


func _enter_tree() -> void:
	if late:
		return
	if Engine.is_editor_hint():
		load(EDITOR).play(self)
	else:
		_begin()

func _begin() -> void:
	var w = get_world_3d()
	var here: Array = [manager, prepare]
	if w != null and _worlds.has(w.get_instance_id()):
		var own = instance_from_id(_worlds[w.get_instance_id()])
		here = [own, own.get_meta(PREPARE_META, Callable()) if own != null else Callable()]
	var m = here[0]
	if m == null or not is_instance_valid(m) or not m.is_inside_tree() or m.get_world_3d() != w:
		_waiting[get_instance_id()] = true
		return
	var ready: Callable = here[1]
	if ready.is_valid() and gfx_path != "" and not m.is_prepared(gfx_path):
		ready.call(gfx_path)
	start(m)

# Effekt-Manager der Welt (null: keiner mehr) samt Vorbereitung; startet die Platzhalter, die schon warten -> ihre Anzahl
static func use(m: Node3D, p_prepare: Callable = Callable()) -> int:
	manager = m
	prepare = p_prepare
	return _wake(m)

# Manager m einer eigenen 3D-Welt (er hängt schon darin)
static func use_in(m: Node3D, p_prepare: Callable) -> int:
	for id in _worlds.keys():
		if not is_instance_id_valid(_worlds[id]):
			_worlds.erase(id)
	m.set_meta(PREPARE_META, p_prepare)
	_worlds[m.get_world_3d().get_instance_id()] = m.get_instance_id()
	return _wake(m)

static func _wake(m: Node3D) -> int:
	if m == null or not m.is_inside_tree():
		return 0
	var n = 0
	for id in _waiting.keys():
		var s = instance_from_id(id)
		if s == null or not s.is_inside_tree():
			_waiting.erase(id)
		elif s.get_world_3d() == m.get_world_3d():
			_waiting.erase(id)
			s._begin()
			n += 1
	return n

func start(m: Node3D, model_alpha: float = 1.0) -> void:
	if handle >= 0 or gfx_path == "" or m == null or not is_instance_valid(m) or not m.is_inside_tree() \
			or not m.is_prepared(gfx_path):
		return
	handle = m.play_on_node(gfx_path, self, Transform3D.IDENTITY)
	if handle >= 0:
		_by = m
		_apply_speed()
		m.set_alpha(handle, alpha * model_alpha)
		if not links.is_empty():
			_set_ends()
			set_process(true)

func _apply_speed() -> void:
	if handle >= 0 and _by != null and is_instance_valid(_by):
		_by.set_speed(handle, 0.0 if paused else speed)

func stop() -> void:
	if handle >= 0 and _by != null and is_instance_valid(_by):
		_by.stop(handle)
	handle = -1
	set_process(false)

func _process(_delta: float) -> void:
	if is_visible_in_tree():
		_set_ends()

# Endpunkte der Blitze auf ihre Haken (CECModel::InnerUpdateCoGfxParam, ID_PARAM_LTN_POS1 / 2)
func _set_ends() -> void:
	if handle < 0 or not is_instance_valid(_by):
		return
	if _sk == null:
		_sk = get_node_or_null(skeleton) as Skeleton3D
		if _sk == null:
			return
		for l in links:
			var b = _sk.find_bone(l[2])
			if b >= 0:
				_bones.append(b)
				_ends.append(l)
	if not _sk.is_inside_tree():
		return # beim Einhängen noch nicht da: im ersten Bild
	var at = _sk.global_transform * GpuAnim.bone_origins(_sk.get_parent(), _sk, _bones)
	for i in at.size():
		_by.set_lightning_end(handle, _ends[i][0], _ends[i][1], at[i])

# Alpha des Modells darüber (UseModelAlpha)
func set_model_alpha(a: float) -> void:
	if handle >= 0 and _by != null and is_instance_valid(_by):
		_by.set_alpha(handle, alpha * a)

func _exit_tree() -> void:
	if late: # der Manager kann gerade selbst rechnen oder seine Halter freigeben
		if handle >= 0 and _by != null and is_instance_valid(_by):
			_by.call_deferred("stop", handle)
		handle = -1
	else:
		stop()
		if Engine.is_editor_hint():
			load(EDITOR).slot_changed(self)
		else:
			_waiting.erase(get_instance_id())

# Läuft die GFX (Test)?
func playing() -> bool:
	return handle >= 0 and _by != null and is_instance_valid(_by) and _by.alive(handle)
