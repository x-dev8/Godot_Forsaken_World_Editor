extends Node3D

# ====================================================
# Andere Spielfigur in der Welt: Modell (angelica_player.gd), Name darüber, Position / Richtung
# vom Server (STATE, 10 / s) weich nachgeführt, Animation nach dem Zustand (Stehen, Gehen, Rennen,
# Springen, Schwimmen und Treiben - beim Schwimmen neigt sich die Figur in die Richtung, in die sie auf- oder abtaucht; Tod
# im Wasser 游泳死亡 wie local_player.gd). Klick-Auswahl: Kapsel auf Ebene PICK_LAYER (Meta "pick_id" = ID, local_player.gd).
# Ausrüstung (player_enter equip, player_equip): world_screen.gd baut das Modell neu, replace_model().
# Kampf: play_attack(Endung), play_skill(Aktion einer Fertigkeit), face, die / revive, Kampfzustand
# (mark_fight, Waffen in der Hand, Kampf-Stehen / -Rennen) wie local_player.gd.
# ====================================================

const Proto = preload("../common/protocol.gd")
const WorldNpc = preload("world_npc.gd")
const MirrorView = preload("mirror_view.gd")
const Pate = preload("pate.gd") # Kopf-Texte wie das Original (Schrift, feste Bildschirmgröße)
const SneakFade = preload("sneak_fade.gd") # Tarnung (Video-Fahrplan V9): unsichtbar für andere
const LocalPlayer = preload("local_player.gd") # with_suffix (Aktionen der Verwandlung)
const AnimView = preload("anim_view.gd") # Animation nur im Bild, dort jedes Bild (wie das Original, CECElsePlayer)
const FOLLOW = 12.0 # je größer, desto schneller holt die Figur die gemeldete Position ein
const SNAP = 15.0 # weiter weg: springen statt gleiten
const PICK_LAYER = 4 # Ebene 3: Klick-Auswahl
const PICK_RADIUS = 0.45
const ANIM = {Proto.MOVE_STAND: "站立_通用", Proto.MOVE_WALK: "行走_通用", Proto.MOVE_RUN: "奔跑_通用",
	Proto.MOVE_JUMP: "跳跃循环_通用", Proto.MOVE_SWIM: "游泳前进_通用", Proto.MOVE_FLOAT: "游泳站立_通用"}
const FIGHT_ANIM = {Proto.MOVE_STAND: "战斗站立_%s", Proto.MOVE_RUN: "战斗奔跑_%s"} # Waffenart
const FIGHT_TIME = 6.0 # s
const PLAYER_MODEL = "res://addons/PWE-Manager/ECM/angelica_player.gd"

var id = 0
var char_name = ""
var level = 1
var cls = 0
var model: Node3D
var anim: AnimationPlayer
var _view: Node = null # Schalter der Animation (anim_view.gd)
var label: Label3D
var target_pos = Vector3.ZERO
var target_dir = 0.0
var state = Proto.MOVE_STAND
var race = 0
var gender = 0
var appearance = {}
var equip: Array = [] # [[Platz, ID]] (Meldungen des Servers)
var dead = false
var suffix = "空手"
var height = 1.8
var fighting = false
var _fight_until = 0 # ms
var _once = ""
var sneak = SneakFade.new()
var shape_id = 0 # Verwandlung (wie local_player.gd set_shape)
var _human: Node3D = null
var _born = 0 # ms: in Sicht gekommen (Tarnung dann ohne Übergang)
const LOOK_NEW_MS = 1500 # so kurz nach dem Erscheinen gilt eine Tarnung sofort
var _pick: Area3D


func setup(p_id: int, p_name: String, p_model: Node3D, p_height: float, pos: Vector3, dir: float) -> void:
	id = p_id
	char_name = p_name
	height = p_height
	_born = Time.get_ticks_msec()
	name = "Spieler_%d" % id
	if p_model != null:
		model = p_model
		add_child(model)
		anim = model.get_node_or_null("AnimationPlayer")
		_view = AnimView.attach(self, model, anim, _view)
	label = Label3D.new()
	label.text = p_name
	MirrorView.setup_label(label) # lesbar trotz gespiegeltem Bild (mirror_view.gd)
	label.position.y = height + 0.35
	Pate.setup_label(label) # Schrift und feste Bildschirmgröße wie das Original (pate.gd)
	label.modulate = Color(1.0, 0.95, 0.75) # mit Tiefentest wie die NPC-Namen (B11)
	label.visibility_range_end = WorldNpc.NAME_RANGE # bis 25 m wie das Original (cElsePlayerName, nShowHeadInfoDist)
	label.visibility_range_end_margin = WorldNpc.NAME_FADE
	label.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	add_child(label)
	var pick = Area3D.new()
	pick.name = "Auswahl"
	pick.collision_layer = PICK_LAYER
	pick.collision_mask = 0
	pick.monitoring = false
	pick.set_meta("pick_id", id)
	var shape = CapsuleShape3D.new()
	shape.radius = PICK_RADIUS
	shape.height = maxf(height, PICK_RADIUS * 2.0)
	var cs = CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = shape.height / 2.0
	pick.add_child(cs)
	add_child(pick)
	_pick = pick
	position = pos
	target_pos = pos
	set_dir(dir)
	target_dir = dir
	_animate()

func replace_model(p_model: Node3D) -> void:
	if _human != null: # verwandelt: nur die versteckte eigene Gestalt tauschen
		_human.queue_free()
		_human = p_model
		if _human != null:
			add_child(_human)
			_human.visible = false
			load(PLAYER_MODEL).place_weapons(_human, weapons_drawn())
		return
	var dir = model.rotation.y if model != null else target_dir
	if model != null:
		model.queue_free()
	model = p_model
	if model == null:
		anim = null
		_view = AnimView.attach(self, null, null, _view)
		return
	add_child(model)
	model.rotation.y = dir
	anim = model.get_node_or_null("AnimationPlayer")
	_view = AnimView.attach(self, model, anim, _view)
	load(PLAYER_MODEL).place_weapons(model, weapons_drawn())
	if sneak.cur > 0.0:
		SneakFade.apply(model, sneak.cur)
	_animate()

# Verwandlung einer anderen Figur (look shape, Video-Fahrplan V9; CECPlayer::TransformShape / SetChangedModelLoadResult): das Modell der Gestalt
# (CHANGE_SHAPE_ESSENCE file_model, z.B. der Werwolf) ersetzt die eigene, die versteckt bleibt; model / anim zeigen solange
# auf die Gestalt (Fertigkeiten, Effekt-Haken und Ereignisse kommen aus ihrer .ecm - Werwolf: spielerartige Aktionen mit
# Waffen-Endung, "_通用" fällt auf "_<Waffenart>" / "_空手" zurück). scene null = zurück zur eigenen Gestalt.
func set_shape(id: int, scene: PackedScene, prepare: Callable = Callable()) -> void:
	shape_id = id if scene != null else 0
	var dir = model.rotation.y if model != null else target_dir
	if scene == null:
		if _human == null:
			return
		if model != null:
			model.queue_free()
		model = _human
		_human = null
		model.visible = true
	else:
		if _human == null:
			_human = model
			if _human != null:
				_human.visible = false
		elif model != null:
			model.queue_free()
		model = scene.instantiate() as Node3D
		add_child(model)
		if prepare.is_valid():
			prepare.call(model) # Aktionen der Gestalt bauen (world_screen.gd)
	model.rotation.y = dir
	anim = model.get_node_or_null("AnimationPlayer")
	_view = AnimView.attach(self, model, anim, _view)
	load(PLAYER_MODEL).place_weapons(model, weapons_drawn())
	if sneak.cur > 0.0:
		_show_sneak()
	_once = ""
	_animate()

# Tarnung an / aus (Meldung look): für andere in 2 s unsichtbar, ohne Namen und nicht wählbar; beim Erscheinen in Sicht sofort
func set_sneak(on: bool) -> void:
	var ms = SneakFade.FADE_MS if Time.get_ticks_msec() - _born > LOOK_NEW_MS else 0.0
	if sneak.set_sneak(on, SneakFade.OTHER, ms):
		load(PLAYER_MODEL).place_weapons(model, weapons_drawn())
		if ms <= 0.0:
			_show_sneak()
		_animate()

# Waffen in der Hand: im Kampf und getarnt als Assassine (wie local_player.gd weapons_drawn)
func weapons_drawn() -> bool:
	return fighting or (sneak.on and cls == SneakFade.THIEF_CLASS)

func _show_sneak() -> void:
	SneakFade.apply(model, sneak.cur)
	if label != null:
		label.visible = not sneak.hidden()
	if _pick != null:
		_pick.collision_layer = 0 if sneak.hidden() else PICK_LAYER

# Angriff / Treffer: FIGHT_TIME s im Kampf
func mark_fight() -> void:
	_fight_until = Time.get_ticks_msec() + int(FIGHT_TIME * 1000.0)
	if not fighting:
		set_fighting(true)

func set_fighting(on: bool) -> void:
	fighting = on
	load(PLAYER_MODEL).place_weapons(model, weapons_drawn())
	_animate()

# -> gespielte Aktion (für die Angriffs-Effekte)
func play_attack() -> String:
	var act = "普通攻击%d_%s" % [randi() % 3 + 1, suffix]
	if anim != null and not anim.has_animation(act):
		act = "普通攻击1_空手"
	if anim != null and anim.has_animation(act) and not dead:
		anim.play(act, 0.1)
		_once = act
	return act

# Aktion einer Fertigkeit einmal abspielen -> Länge s (0 = Figur hat sie nicht); Schleifen-Aktionen (循环,
# Stadtportal) laufen bis stop_once (skill_end)
func play_skill(act: String) -> float:
	if anim == null or act == "" or not anim.has_animation(act) or dead:
		return 0.0
	if act.contains("循环"):
		anim.get_animation(act).loop_mode = Animation.LOOP_LINEAR
	anim.play(act, 0.1)
	_once = act
	return anim.get_animation(act).length

# Laufende Fertigkeits-Aktion beenden (abgebrochen bzw. Schleife zu Ende)
func stop_once() -> void:
	_once = ""
	_animate()

func die() -> void:
	dead = true
	var wet = state == Proto.MOVE_SWIM or state == Proto.MOVE_FLOAT
	var act = LocalPlayer.with_suffix(anim, "游泳死亡_通用", suffix) if wet else "死亡_通用"
	var loop = LocalPlayer.with_suffix(anim, "游泳死亡循环_通用", suffix) if wet else "死亡循环_通用"
	if anim != null and anim.has_animation(act):
		anim.play(act, 0.1)
		if anim.has_animation(loop):
			anim.queue(loop)

func revive(pos: Vector3) -> void:
	dead = false
	position = pos
	target_pos = pos
	_once = ""
	set_fighting(false)

# Zu einem Punkt drehen (Fertigkeit auf ein Ziel)
func face(p: Vector3) -> void:
	var d = p - global_position
	if model != null and Vector2(d.x, d.z).length() > 0.05:
		model.rotation.y = atan2(d.x, d.z)

func set_dir(dir: float) -> void:
	if model != null:
		model.rotation.y = dir

# Ansturm (skill_move): zum Ziel (die Nachführung gleitet; weit weg springt sie)
func dash(to: Vector3, _secs: float) -> void:
	var d = to - position
	if Vector2(d.x, d.z).length() > 0.05:
		target_dir = atan2(d.x, d.z)
	target_pos = to

func update_state(pos: Vector3, dir: float, p_state: int) -> void:
	target_pos = pos
	target_dir = dir
	if p_state != state:
		state = p_state
		_animate()

func _process(delta: float) -> void:
	if sneak.step(delta):
		_show_sneak()
	if fighting and Time.get_ticks_msec() > _fight_until and not dead:
		set_fighting(false)
	if _once != "" and anim != null and not anim.is_playing():
		_animate()
	var step = target_pos - position
	if position.distance_to(target_pos) > SNAP:
		position = target_pos
	else:
		position = position.lerp(target_pos, clampf(FOLLOW * delta, 0.0, 1.0))
	if model != null:
		var w = clampf(FOLLOW * delta, 0.0, 1.0)
		model.rotation.y = lerp_angle(model.rotation.y, target_dir, w)
		var pitch = 0.0 # beim Schwimmen in die Richtung des Auf- / Abtauchens (wie local_player.gd)
		if state == Proto.MOVE_SWIM and not dead and Vector2(step.x, step.z).length() > 0.02:
			pitch = clampf(-asin(clampf(step.normalized().y, -1.0, 1.0)), -LocalPlayer.SWIM_PITCH_MAX, LocalPlayer.SWIM_PITCH_MAX)
		model.rotation.x = lerpf(model.rotation.x, pitch, w)

func _animate() -> void:
	if dead:
		return
	if _once != "" and anim != null and anim.current_animation == _once and anim.is_playing() \
			and (state == Proto.MOVE_STAND or state == Proto.MOVE_FLOAT):
		return
	_once = ""
	var a = ANIM.get(state, ANIM[Proto.MOVE_STAND])
	var sa = SneakFade.sneak_anim(anim, {Proto.MOVE_STAND: "stand", Proto.MOVE_RUN: "run"}.get(state, ""), suffix) if sneak.on and cls == SneakFade.THIEF_CLASS else ""
	if sa != "":
		a = sa
	elif fighting and FIGHT_ANIM.has(state) and anim != null and anim.has_animation(FIGHT_ANIM[state] % suffix):
		a = FIGHT_ANIM[state] % suffix
	a = LocalPlayer.with_suffix(anim, a, suffix)
	if anim != null and anim.has_animation(a) and anim.current_animation != a:
		anim.play(a, 0.15)
