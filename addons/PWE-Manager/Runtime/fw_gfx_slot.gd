extends Node3D

# ====================================================
# Platzhalter einer nativen GFX in einer Szene (Performance-Fahrplan 3, C1d): steht dort, wo vorher die Knoten-GFX stand
# (Karten-Effekt, CoGfx eines Modells oder einer Waffe) - mit ihrem Namen, ihrer Lage samt Grundgröße und ihren Metas (z.B.
# valid_time der Karten-Objekte, angelica_world_objects.gd). Im Baum spielt er die GFX endlos über den Effekt-Manager der
# Welt (manager, setzt der Client), an sich selbst gebunden, mit Tempo und Alpha der alten GFX: unsichtbar geschaltet
# (Tageszeit, Abstand, ausgeblendete Figur) zeichnet der Manager sie nicht, aus dem Baum genommen endet sie, wieder
# eingehängt beginnt sie neu. Ohne Manager oder mit einer nicht vorbereiteten Vorlage bleibt er leer.
# GfxParam einer CoGfx (links): Blitze zwischen zwei Haken des Modells, z.B. am Drachen 黑龙王boss - er setzt ihre Endpunkte
# je Bild vor dem Manager auf die Lage der Haken jetzt (bei GPU-Figuren aus der Bank: ihr Skelett steht in der Ruhelage).
# Angelegt von fw_gfx.gd nativize_tree / nativize_scene.
# ====================================================

const GpuAnim = preload("../ECM/angelica_gpu_anim.gd")
const PRIORITY = 99 # nach den Animationen (0), vor dem Manager (manager.rs PROCESS_PRIORITY 100)

static var manager: Node3D = null # FwGfxManager der laufenden Welt (attack_fx.gd setup), null = keiner

@export var gfx_path: String = ""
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


func _ready() -> void:
	process_priority = PRIORITY
	set_process(handle >= 0 and not links.is_empty())


func _enter_tree() -> void:
	if not late:
		start(manager)

func start(m: Node3D, model_alpha: float = 1.0) -> void:
	if handle >= 0 or gfx_path == "" or m == null or not is_instance_valid(m) or not m.is_inside_tree() \
			or not m.is_prepared(gfx_path):
		return
	handle = m.play_on_node(gfx_path, self, Transform3D.IDENTITY)
	if handle >= 0:
		_by = m
		m.set_speed(handle, speed)
		m.set_alpha(handle, alpha * model_alpha)
		if not links.is_empty():
			_set_ends()
			set_process(true)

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

# Läuft die GFX (Test)?
func playing() -> bool:
	return handle >= 0 and _by != null and is_instance_valid(_by) and _by.alive(handle)
