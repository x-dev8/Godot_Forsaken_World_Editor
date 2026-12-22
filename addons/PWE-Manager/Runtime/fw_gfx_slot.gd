extends Node3D

# ====================================================
# Platzhalter einer nativen GFX in einer Szene (Performance-Fahrplan 3, C1d): steht dort, wo vorher die Knoten-GFX stand
# (Karten-Effekt, CoGfx eines Modells oder einer Waffe) - mit ihrem Namen, ihrer Lage samt Grundgröße und ihren Metas (z.B.
# valid_time der Karten-Objekte, angelica_world_objects.gd). Im Baum spielt er die GFX endlos über den Effekt-Manager der
# Welt (manager, setzt der Client), an sich selbst gebunden, mit Tempo und Alpha der alten GFX: unsichtbar geschaltet
# (Tageszeit, Abstand, ausgeblendete Figur) zeichnet der Manager sie nicht, aus dem Baum genommen endet sie, wieder
# eingehängt beginnt sie neu. Ohne Manager oder mit einer nicht vorbereiteten Vorlage bleibt er leer.
# Angelegt von fw_gfx.gd nativize_tree / nativize_scene.
# ====================================================

static var manager: Node3D = null # FwGfxManager der laufenden Welt (attack_fx.gd setup), null = keiner

@export var gfx_path: String = ""
@export var speed: float = 1.0
@export var alpha: float = 1.0
@export var late: bool = false # CoGfx eines ECModels in einer GFX (S3k): sein Halter (fw_gfx_ecm.gd) ruft start / stop
var handle: int = -1
var _by: Node3D = null # Manager, der sie spielt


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

func stop() -> void:
	if handle >= 0 and _by != null and is_instance_valid(_by):
		_by.stop(handle)
	handle = -1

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
