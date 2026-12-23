@tool
extends Node3D

# ====================================================
# Objekte einer Map (angelica_world.gd): Effekte, ECModelle und Sounds tragen ihre Tageszeit
# als Meta "valid_time" (0 Tag, 1 Nacht, 2 immer, wie iValidTime / nShowType der .ecwld).
# Aktiv ist ein Objekt, wenn es zur Tageszeit passt (Night) und nah genug an der Kamera ist
# (Load_Radius, Sounds bis zu ihrem max_distance) - wie das Spiel, das nur die Blöcke um den
# Spieler lädt. Inaktive Objekte sind unsichtbar, laufen nicht und sind stumm.
# Night schaltet auch das Licht der Map um ("Sun" / "Environment" daneben, Tag- und Nachtwerte
# als Meta von angelica_world.gd).
# Animate_In_Editor aus: im Editor bleiben alle Objekte stehen (sichtbar, aber ohne Ablauf), der
# Editor zeichnet dann nur bei Änderungen neu statt jedes Frame.
# Kamera: im Spiel die aktive, im Editor die des 3D-Viewports.
# Effekte sind Platzhalter (Runtime/fw_gfx_slot.gd), die native Laufzeit spielt sie; im Editor hält Animate_In_Editor sie an.
# Anhalten über gfx_hold.gd: im Spiel process_mode, im Editor ohne (jede process_mode-Änderung
# ließ dort den Szenen-Dock alle Einträge neu aufbauen, der Kameraflug über s1 stand dann bis zu
# 1,3 Sekunden, P4-B).
# ====================================================

const UPDATE_INTERVAL = 0.25 # Sekunden zwischen zwei Prüfungen
const Hold = preload("../GFX/gfx_hold.gd")
const ModelLight = preload("../ECM/angelica_model_light.gd")

## Nacht statt Tag
@export var Night: bool = false:
	set(value):
		Night = value
		_due = true
## Night schaltet auch Sonne / Umgebung der Map um (aus im Spiel: dort blendet der Client Tag und Nacht stetig über,
## Licht-Fahrplan L2)
@export var Switch_Light: bool = true
## Effekte und Modelle nur bis zu diesem Abstand von der Kamera (Meter), 0 = alle
@export var Load_Radius: float = 250.0:
	set(value):
		Load_Radius = value
		_due = true
## Effekte, Modelle und Dummies im Editor abspielen (aus: sie stehen still, der Editor zeichnet
## nicht mehr jedes Frame neu und die CPU-Last fällt)
@export var Animate_In_Editor: bool = true:
	set(value):
		Animate_In_Editor = value
		_due = true

var _next = 0.0
var _due = false # Einstellung geändert: im nächsten Bild prüfen, ohne die eigene Phase zu verlieren
var _light_night = null # zuletzt gesetztes Licht (Tag / Nacht)
var _hold = Hold.new()


func _enter_tree() -> void:
	_hold.watch(self)

func _exit_tree() -> void:
	_hold.unwatch()

# Jeder Knoten prüft mit eigener Phase (Performance-Fahrplan P7 B): mit allen Kacheln gleichzeitig geladen liefen sonst alle
# Prüfungen im selben Bild (Port Kalaires bei Sicht 10: 26 Knoten, 1,9 ms alle 0,25 s)
func _ready() -> void:
	_next = randf() * UPDATE_INTERVAL
	apply_time()

func _process(delta: float) -> void:
	_hold.tick()
	_next -= delta
	if _next <= 0.0 or _due:
		if _next <= 0.0:
			_next += UPDATE_INTERVAL
			if _next <= 0.0:
				_next = UPDATE_INTERVAL
		_due = false
		apply_time()

func apply_time() -> void:
	var cam = _camera()
	_apply(self, cam.global_position if cam != null else null)
	if _light_night != Night:
		_light_night = Night
		_apply_light()

func _apply_light() -> void:
	var map = get_parent()
	if map == null or not Switch_Light:
		return
	var key = "night" if Night else "day"
	var sun = map.get_node_or_null("Sun")
	if sun is DirectionalLight3D and sun.has_meta(key + "_color"):
		sun.light_color = sun.get_meta(key + "_color")
	var we = map.get_node_or_null("Environment")
	if we is WorldEnvironment and we.environment != null and we.has_meta(key + "_ambient"):
		we.environment.ambient_light_color = we.get_meta(key + "_ambient")
		we.environment.background_color = we.get_meta(key + "_background")
		ModelLight.set_ambient(we.environment.ambient_light_color) # Figuren-Shader (Licht-Fahrplan L1)

func _apply(node: Node, cam_pos) -> void:
	for child in node.get_children():
		if not child.has_meta("valid_time"):
			_apply(child, cam_pos)
			continue
		var vt = int(child.get_meta("valid_time"))
		var on = vt == 2 or vt == (1 if Night else 0)
		var radius = child.max_distance if child is AudioStreamPlayer3D else Load_Radius
		if on and cam_pos != null and radius > 0.0 and child is Node3D:
			on = (child as Node3D).global_position.distance_to(cam_pos) <= radius
		if child is Node3D and child.visible != on:
			child.visible = on
		var run = on and (Animate_In_Editor or not Engine.is_editor_hint())
		if Engine.is_editor_hint() and child.get("paused") == run:
			child.paused = not run
		_hold.set_running(child, run)
		if child is AudioStreamPlayer3D and child.stream_paused == on:
			child.stream_paused = not on

func _camera() -> Camera3D:
	if not is_inside_tree():
		return null
	var vp: Viewport = get_viewport()
	if Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		vp = Engine.get_singleton(&"EditorInterface").get_editor_viewport_3d(0)
	return vp.get_camera_3d() if vp != null else null
