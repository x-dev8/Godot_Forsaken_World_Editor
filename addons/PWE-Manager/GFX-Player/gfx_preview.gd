@tool
extends Control

# ====================================================
# Vorschau des GFX-Players (Docs/GFX-Player-Skizze.txt, K2): eine GFX in einer eigenen 3D-Welt, gespielt vom selben
# Effekt-Manager wie im Client (Runtime/fw_gfx.gd). Das Bild steht seitenrichtig wie im Spiel (dort mirror_view.gd).
#   open(GfxPath) -> "" / Fehler   spielt ab 0; je GFX ein neuer Manager: die geänderte Fassung (noch nicht gespeichert oder aus
#                                  GFX_Edit, Runtime/fw_gfx_editor.gd) geht vor die Pakete der Leiste EXPORT, die alte gibt ihren
#                                  Speicher frei
#   update() -> "" / Fehler        neueste Fassung an derselben Stelle weiter (K3, nach jeder Änderung); lässt sie sich nicht
#                                  spielen, bleibt das alte Bild
#   show_oem(an, Text)             stattdessen das Original zeigen (Vergleich)
#   play / pause / stop / step(Richtung, ms) / seek(ms)   Zeiten in echten ms seit dem Start (PlaySpeed der Datei eingerechnet)
#   position() / length_ms()       Stelle im Durchlauf und seine Länge; eine endlose GFX läuft weiter (time_ms), eine endliche
#                                  beginnt mit Schleife von vorn, sonst hält sie am Ende
#   set_hidden(GfxPath, Nummern)   Elemente dieser (Unter-)GFX ausblenden (FwGfxManager.set_hidden); die Zeit läuft weiter
#   shown(ms)                      Signal nach jedem gezeigten Bild
# Zurück und Springen: der Manager rechnet das Bild aus der Zeit. Wo etwas in der Welt zurückbleibt (Bänder, Partikel in bewegten
# Unter-GFX; die ganze GFX bei "Bewegung"), rechnet show_at die Zeit davor nach (memory_ms).
# Rechnet nur, solange sie zu sehen ist und spielt; angehalten zeichnet der Editor nichts neu.
# Spielt nur umgewandelte ECModels (230): das Original einer ganzen Spielerfigur läse über 20 GB ein (Notiz statt Modell).
# Maus: ziehen dreht, mittlere / rechte Taste verschiebt, Rad fährt heran, Doppelklick stellt die Kamera zurück.
# ====================================================

signal shown(ms: float)
signal playing_changed(on: bool)

const FwGfx = preload("../Runtime/fw_gfx.gd")
const Slot = preload("../Runtime/fw_gfx_slot.gd")
const Sources = preload("../GFX/gfx_sources.gd")
const Parser = preload("../GFX/gfx_parser.gd")
const SceneFx = preload("../Runtime/fw_gfx_editor.gd")
const PACKER = "res://addons/PWE-Manager/Export/client_gfx.gd"
const RUNTIME = "FwGfxRuntime"
const KIND_SOUND = 9 # elmap.rs SOUND
const FOV = 45.0
const FALLBACK_REACH = 1.5 # m, wenn die GFX keine Fläche hat, an der man sie messen könnte (Modelle, Lichter)
const MAX_DELTA = 0.1 # s: nach einer Ruhe des Editors kommt das erste Bild mit langer Zeit
const MIN_LENGTH_MS = 100.0
const PROBES = 10 # Stellen, an denen open() die Größe misst
const KEEP_UPDATES = 300 # nach so vielen Änderungen auch
const KEEP_OPENS = 40 # nach so vielen GFX Texturen und Materialien der alten vergessen
const BACKGROUNDS = [Color(0.05, 0.05, 0.07), Color(0.3, 0.32, 0.35), Color(0.75, 0.77, 0.8)] # Dunkel, Mittel, Hell
enum { FLOOR_GRID, FLOOR_PLANE, FLOOR_NONE }
enum { MOVE_NONE, MOVE_CIRCLE, MOVE_LINE } # Bewegung der ganzen GFX (Bänder und Spuren sieht man nur dann)
const MOVE_RADIUS = 1.5 # m
const MOVE_PERIOD = 2000.0 # ms

# Spieldaten wie im Client (runtime: umgewandelte Dateien zuerst, schreibt nichts), ohne eine Figur umzuwandeln
class Source extends "../ECM/ecm_importer.gd":
	var left_out = PackedStringArray()

	func source_ecm(ecm_path: String) -> Dictionary:
		var src = find_game_file(ecm_path.strip_edges())
		if src != "" and converted_ecm(src) == "":
			left_out.append("ECModel %s ist noch nicht umgewandelt (Leiste EXPORT oder ECM-GFX-MAP) und fehlt hier" % ecm_path)
			return {"scene": null, "ecm": src}
		return super(ecm_path)

var path = "" # gezeigte GFX, "" = keine
var playing = false
var loop = true
var tempo = 1.0
var sound = false # Klänge 170 hörbar
var motion = MOVE_NONE
var notes = PackedStringArray() # Meldungen zur gezeigten GFX

var _source: Source = null
var _opens = 0
var _fx: Node3D = null # FwGfxManager
var _handle = -1
var _t = 0.0 # echte ms seit dem Start
var _speed = 1.0 # PlaySpeed der Datei
var _length = MIN_LENGTH_MS
var _endless = false
var _memory = 0.0 # GFX-ms, die show_at vor einer Stelle nachrechnet
var _hidden = {} # GfxPath (klein, mit /) -> {Nummer des Elements: true}
var _maps = {} # GfxPath -> Teile je Element (element_map)
var _lost = false # der Manager war aus dem Baum
var _oem = "" # Original, das gerade statt der neuesten Fassung zu sehen ist
var _updates = 0
var _dirty = false # neu zeichnen, obwohl angehalten

var _view: SubViewport
var _image: TextureRect
var _camera: Camera3D
var _env: Environment
var _grid: MeshInstance3D
var _plane: MeshInstance3D
var _yaw = 0.0
var _pitch = 0.0
var _dist = 5.0
var _target = Vector3.ZERO
var _reach = FALLBACK_REACH
var _middle = Vector3.ZERO # worauf die Kamera anfangs schaut


func _init() -> void:
	clip_contents = true
	focus_mode = Control.FOCUS_CLICK
	_view = SubViewport.new()
	_view.name = "Vorschau"
	_view.own_world_3d = true
	_view.audio_listener_enable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_view)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = BACKGROUNDS[0]
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.62, 0.62, 0.66)
	_env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we = WorldEnvironment.new()
	we.environment = _env
	_view.add_child(we)
	var sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 25, 0)
	sun.light_energy = 0.9
	_view.add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = FOV
	_view.add_child(_camera)
	_grid = MeshInstance3D.new()
	_grid.mesh = _grid_mesh()
	_view.add_child(_grid)
	_plane = MeshInstance3D.new()
	var pm = PlaneMesh.new()
	pm.size = Vector2(40, 40)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.32, 0.3)
	pm.material = mat
	_plane.mesh = pm
	_plane.position.y = -0.01
	_plane.visible = false
	_view.add_child(_plane)
	_image = TextureRect.new()
	_image.set_anchors_preset(Control.PRESET_FULL_RECT)
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_SCALE
	_image.flip_h = true
	_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_image.texture = _view.get_texture()
	add_child(_image)
	resized.connect(_on_resized)
	reset_camera()

func _on_resized() -> void:
	_view.size = Vector2i(maxi(2, int(size.x)), maxi(2, int(size.y)))
	_dirty = true

static func _grid_mesh() -> ArrayMesh:
	var v = PackedVector3Array()
	var c = PackedColorArray()
	for i in range(-10, 11):
		var col = Color(0.55, 0.55, 0.6, 0.3 if i % 5 == 0 else 0.1)
		for p in [[Vector3(i, 0, -10), Vector3(i, 0, 10)], [Vector3(-10, 0, i), Vector3(10, 0, i)]]:
			v.append_array(PackedVector3Array(p))
			c.append_array(PackedColorArray([col, col]))
	var a = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_COLOR] = c
	var m = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, a)
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.render_priority = Material.RENDER_PRIORITY_MIN
	m.surface_set_material(0, mat)
	return m


# ====================================================
# ÖFFNEN
# ====================================================
func open(gfx_path: String) -> String:
	close()
	if not FwGfx.available():
		return FwGfx.MISSING
	_opens += 1
	Sources.forget_edited() # auch eine von Hand in GFX_Edit abgelegte Datei
	if _opens % KEEP_OPENS == 0:
		_source = null
		FwGfx.release()
	_src().warnings.clear()
	if _source.gfx_source(gfx_path) == "":
		return "%s nicht in den Spieldaten" % gfx_path
	_source.left_out.clear()
	if not _load(gfx_path):
		close()
		return "%s lässt sich nicht abspielen (Hinweise in der Ausgabe)" % gfx_path.get_file()
	_take_notes()
	if not sound:
		_mute_all()
	_begin()
	_measure()
	reset_camera()
	show_at(0.0)
	return ""

func _take_notes() -> void:
	notes = _source.left_out.duplicate()
	for w in _source.warnings:
		notes.append(str(w))

# Neueste Fassung zeigen, an derselben Stelle und mit derselben Kamera
func update() -> String:
	if path == "" or not is_inside_tree():
		return ""
	_updates += 1
	if _updates % KEEP_UPDATES == 0:
		FwGfx.release()
	_src().warnings.clear()
	_source.left_out.clear()
	var old = [_fx, _handle, _speed, _endless, _length, _memory]
	var at = position()
	_handle = -1
	if not _load(path):
		_drop()
		_fx = old[0]
		_handle = old[1]
		_speed = old[2]
		_endless = old[3]
		_length = old[4]
		_memory = old[5]
		if _fx != null:
			Slot.use_in(_fx, _prepare)
		var why = SceneFx.problem_of(path)
		return "So nicht spielbar%s. Die Vorschau zeigt noch die Fassung davor" % (": " + why if why != "" else "")
	_take_notes()
	if old[0] != null:
		_view.remove_child(old[0])
		old[0].free()
	_maps.clear()
	for p in _hidden:
		_apply_hidden(p)
	_mute_all()
	_begin()
	show_at(minf(at, _last_ms()) if _length != old[4] or not _endless else _t)
	if playing:
		_pause_sounds(false)
	return ""

func show_oem(on: bool, text: String = "") -> String:
	_oem = text if on else ""
	return update()

# Neuer Manager mit den Paketen, die GFX darin vorbereitet
func _load(gfx_path: String) -> bool:
	_fx = ClassDB.instantiate(FwGfx.MANAGER)
	_fx.name = "Effekte"
	if _oem != "":
		var pack = _oem_pack()
		if pack != null:
			_fx.add_pack(pack)
	SceneFx.add_edited(_fx, gfx_path, _source)
	if _oem == "" and SceneFx.is_edited(gfx_path) and SceneFx.edited_pack(gfx_path, _source) == null:
		return false # sonst spielte still die alte Fassung aus den Paketen
	for g in FwGfx.GROUPS:
		var pack = FwGfx.open_group(g)
		if pack != null:
			_fx.add_pack(pack)
	_view.add_child(_fx)
	_fx.set_process(false) # die Zeit stellt diese Vorschau
	_fx.camera = _camera
	Slot.use_in(_fx, _prepare)
	if not _prepare(gfx_path):
		return false
	path = gfx_path
	var file_speed = absf(float(_fx.file_speed(path)))
	_speed = file_speed if file_speed > 0.000001 else 1.0
	var end = float(_fx.end_ms(path)) / _speed
	_endless = is_inf(end) or end < 1.0
	_length = maxf(MIN_LENGTH_MS, float(_fx.loop_length_ms(path)) if _endless else end)
	_memory = float(_fx.memory_ms(path, motion != MOVE_NONE))
	return true

func close() -> void:
	path = ""
	_oem = ""
	notes = PackedStringArray()
	_hidden.clear()
	_maps.clear()
	_t = 0.0
	_drop()
	_set_playing(false)
	_dirty = true

func _drop() -> void:
	_handle = -1
	if _fx != null:
		if _fx.get_parent() != null: # nicht nach einem gescheiterten _load
			_view.remove_child(_fx)
		_fx.free()
		_fx = null

# Umgehängt (eigenes Fenster, Leiste an einen anderen Platz gezogen): außerhalb des Baums gibt der Manager alles frei -
# mit einem neuen an derselben Stelle weiter
func _exit_tree() -> void:
	_lost = path != ""

func _enter_tree() -> void:
	if _lost:
		_restore.call_deferred()

func _restore() -> void:
	if not _lost or path == "" or not is_inside_tree():
		return
	_lost = false
	_drop()
	if not _load(path):
		close()
		return
	_mute_all()
	for p in _hidden:
		_apply_hidden(p)
	_begin()
	show_at(_t)

func _src() -> Source:
	if _source == null or _source.data_root != Sources.data_root():
		_source = Source.new(Sources.data_root())
		_source.runtime = true
	return _source

# Importer mit den Spieldaten (Dateilisten, Suche)
func source() -> Source:
	return _src()

# Datei einer GFX (geänderte Fassung vor dem Original), "" = fehlt
func file_of(gfx_path: String) -> String:
	return _src().gfx_source(gfx_path)

func texture(tex_path: String) -> Texture2D:
	return _src().source_texture(tex_path)

func sound_stream(sound_path: String) -> AudioStream:
	return _src().source_sound(sound_path)

# Platzhalter für die offene Szene (ein Knoten, spielt nativ), null = GFX fehlt
func new_slot(gfx_path: String) -> Node3D:
	return _src().gfx_slot(gfx_path)

# Was der Übersetzer zur neuesten Fassung sagt (leere Texturen, unbekannte Werte ...)
func compile_notes(gfx_path: String) -> PackedStringArray:
	var text = _text_of(gfx_path)
	if text == "" or not FwGfx.available():
		return PackedStringArray()
	var r = FwGfx.compile_text(text)
	var out: PackedStringArray = r["problems"]
	out.append_array(r["notes"])
	return out

# RefModel 122 und Physik 220: ihre Werte stehen in anderen Dateien, ohne sie fehlten ihre Teile
func _text_of(gfx_path: String) -> String:
	var text = _oem.replace("\r\n", "\n") if _oem != "" and _key(gfx_path) == _key(path) else SceneFx.newest_text(gfx_path, _src())
	return load(PACKER).new().with_data(text, file_of(gfx_path), _src()) if text != "" else ""

func _oem_pack() -> RefCounted:
	var builder: RefCounted = ClassDB.instantiate("FwGfxPackBuilder")
	return FwGfx.open_pack(builder.finish()) if builder.add(path, _text_of(path)).is_empty() else null

func _prepare(p: String) -> bool:
	return FwGfx.prepare(_fx, p, 0, Callable(_source, "source_texture"), Callable(_source, "source_sound"), Callable(_source, "source_model"))

static func _key(p: String) -> String:
	return p.strip_edges().replace("\\", "/").to_lower()

func _begin() -> void:
	if _handle >= 0:
		_fx.stop(_handle)
	_handle = _fx.play(path, _placement(_t))
	_fx.set_once(_handle, not _endless)

# Größe der GFX (Kamera): ein Durchlauf in wenigen Schritten, weitester Punkt samt Unter-GFX
func _measure() -> void:
	_reach = 0.0
	for i in PROBES:
		_fx.set_time(_handle, minf(_length * (i + 0.5) / PROBES, _last_ms()) * _speed)
		_fx.advance(0.0)
		_reach = maxf(_reach, _reach_of(_handle))
	if _reach >= 0.02: # die Laufzeit kennt nur den Abstand vom Ursprung; große Effekte stehen meist über dem Boden
		_middle = Vector3(0, clampf((_reach - 1.0) * 0.4, 0.0, 8.0), 0)
		return
	_reach = FALLBACK_REACH
	_middle = Vector3.ZERO
	var box = AABB() # nur Modelle: ihre Knoten kennen ihre Größe
	for n in _fx.find_children("*", "VisualInstance3D", true, false):
		var b: AABB = n.global_transform * n.get_aabb()
		if n.is_visible_in_tree() and not n is Light3D and b.size.length() > 0.001:
			box = b if box.size == Vector3.ZERO else box.merge(b)
	if box.size != Vector3.ZERO:
		_middle = box.get_center()
		_reach = maxf(0.05, box.size.length() * 0.6)

func _reach_of(h: int) -> float:
	if h < 0 or not _fx.is_shown(h):
		return 0.0
	var at: Transform3D = _fx.placement(h)
	var r = float(_fx.instance_reach(h))
	var out = at.origin.length() + r * at.basis.get_scale().abs()[at.basis.get_scale().abs().max_axis_index()] if r > 0.0 else 0.0
	for k in _fx.kids(h):
		out = maxf(out, _reach_of(k))
	return out


# ====================================================
# ABSPIELEN
# ====================================================
func is_open() -> bool:
	return _handle >= 0

func time_ms() -> float:
	return _t

# Zeit der GFX selbst (mit PlaySpeed der Datei)
func gfx_ms() -> float:
	return _t * _speed

func length_ms() -> float:
	return _length

func is_endless() -> bool:
	return _endless

func position() -> float:
	return fposmod(_t, _length) if _endless else minf(_t, _length)

func play() -> void:
	if not is_open():
		return
	if not _endless and _t >= _last_ms() - 0.5:
		show_at(0.0)
	_set_playing(true)

func pause() -> void:
	_set_playing(false)

func stop() -> void:
	_set_playing(false)
	if is_open():
		show_at(0.0)

# Einen Schritt vor (1) oder zurück (-1), hält an
func step(dir: int, ms: float) -> void:
	_set_playing(false)
	if is_open():
		show_at(_t + dir * ms)

# Stelle im Durchlauf; eine endlose GFX bleibt in ihrem laufenden Durchlauf (die Partikel von davor sind noch da)
func seek(ms: float) -> void:
	if is_open():
		show_at((floorf(_t / _length) * _length if _endless else 0.0) + clampf(ms, 0.0, _length))

func set_motion(m: int) -> void:
	motion = m
	if is_open():
		_memory = float(_fx.memory_ms(path, motion != MOVE_NONE))
		_begin()
		show_at(_t)

func _set_playing(on: bool) -> void:
	if playing == on:
		return
	playing = on
	_pause_sounds(not on)
	playing_changed.emit(on)

# Letzte Stelle, an der eine endliche GFX noch da ist (an ihrem Ende nimmt der Manager sie weg)
func _last_ms() -> float:
	return INF if _endless else maxf(0.0, _length - 0.02)

# Bild zur Zeit ms (echte ms seit dem Start)
func show_at(ms: float) -> void:
	ms = clampf(ms, 0.0, _last_ms())
	var g = ms * _speed
	var back = g < float(_fx.get_time(_handle)) - 0.001
	if back or (_memory > 0.0 and g - float(_fx.get_time(_handle)) > _memory / 8.0):
		_begin()
		if _memory > 0.0:
			var step_g = maxf(_memory / 63.0, 8.0) # wie die Proben der Laufzeit (peval.rs TRAIL_N)
			var s = maxf(0.0, g - _memory)
			while s < g:
				_fx.set_time(_handle, s)
				_fx.place(_handle, _placement(s / _speed))
				_fx.advance(0.0)
				s += step_g
	_t = ms
	_fx.set_time(_handle, g)
	_fx.place(_handle, _placement(ms))
	_fx.advance(0.0)
	if not playing:
		_pause_sounds(true)
	_dirty = false
	shown.emit(_t)

var _asleep = false # unsichtbar: Klänge angehalten

func _process(delta: float) -> void:
	if not is_open() or not is_visible_in_tree():
		if not _asleep and is_open():
			_asleep = true
			_pause_sounds(true)
		return
	if _asleep:
		_asleep = false
		_pause_sounds(not playing)
	if not playing:
		if _dirty:
			_dirty = false
			_fx.advance(0.0)
		return
	var d = minf(delta, MAX_DELTA) * tempo
	var next = _t + d * 1000.0
	if next >= (_length if not _endless else INF) or (_endless and not loop and next >= (floorf(_t / _length) + 1.0) * _length):
		if loop:
			_t = 0.0
			_begin()
			show_at(fmod(next, _length))
		else:
			show_at(minf(next, _last_ms()) if not _endless else (floorf(_t / _length) + 1.0) * _length - 0.02)
			_set_playing(false)
		return
	_t = next
	_dirty = false
	_fx.set_speed(_handle, 1.0)
	_fx.place(_handle, _placement(_t))
	_fx.advance(d)
	shown.emit(_t)

func _placement(ms: float) -> Transform3D:
	var s = float(_fx.default_scale(path)) if _fx != null and path != "" else 1.0
	var b = Basis.from_scale(Vector3.ONE * s)
	var a = TAU * ms / MOVE_PERIOD
	match motion:
		MOVE_CIRCLE:
			return Transform3D(Basis(Vector3.UP, -a) * b, Vector3(cos(a), 0, sin(a)) * MOVE_RADIUS)
		MOVE_LINE:
			return Transform3D(b, Vector3(sin(a) * MOVE_RADIUS * 2.0, 0, 0))
	return Transform3D(b, Vector3.ZERO)

# Laufende Klänge anhalten: die Spieler sind Kinder des Managers (sound.rs)
func _pause_sounds(on: bool) -> void:
	if _fx == null:
		return
	for c in _fx.get_children(true):
		if c is AudioStreamPlayer or c is AudioStreamPlayer3D:
			c.stream_paused = on


# ====================================================
# ELEMENTE AUSBLENDEN
# ====================================================
# numbers: Nummern (ab 0) der ausgeblendeten Elemente dieser GFX oder Unter-GFX
func set_hidden(gfx_path: String, numbers: Array) -> void:
	var d = {}
	for n in numbers:
		d[int(n)] = true
	_hidden[_key(gfx_path)] = d
	_apply_hidden(gfx_path)

func set_sound(on: bool) -> void:
	sound = on
	if not is_open():
		return
	_mute_all()
	_dirty = true

# Teile je Element einer GFX (element_map), auch für die offene Szene (fw_gfx_editor.gd)
func parts_of(gfx_path: String) -> Array:
	var key = _key(gfx_path)
	if not _maps.has(key):
		_maps[key] = []
		var text = _text_of(gfx_path)
		if text != "" and FwGfx.available():
			_maps[key] = ClassDB.class_call_static(RUNTIME, "element_map", ClassDB.class_call_static(RUNTIME, "read_gfx", text))
	return _maps[key]

# plain: nur die ausgeblendeten Elemente, ohne die stummen Klänge der Vorschau
func hidden_parts(gfx_path: String, plain: bool = false) -> PackedInt32Array:
	var out = PackedInt32Array()
	var off: Dictionary = _hidden.get(_key(gfx_path), {})
	var mute = not sound and not plain
	var parts = parts_of(gfx_path) if not off.is_empty() or mute else []
	for i in parts.size():
		for k in range(0, parts[i].size(), 2):
			if off.has(i) or (mute and parts[i][k] == KIND_SOUND):
				out.append_array(PackedInt32Array([parts[i][k], parts[i][k + 1]]))
	return out

func _apply_hidden(gfx_path: String) -> void:
	if _fx != null:
		_fx.set_hidden(gfx_path, hidden_parts(gfx_path))
		_dirty = true

# Klänge der GFX und aller ihrer Unter-GFX stumm / hörbar
func _mute_all() -> void:
	var todo = [path]
	var seen = {}
	while not todo.is_empty():
		var p: String = todo.pop_back()
		if seen.has(_key(p)):
			continue
		seen[_key(p)] = true
		if not _fx.sound_paths(p).is_empty() or _hidden.has(_key(p)):
			_apply_hidden(p)
		todo.append_array(Array(_fx.sub_paths(p)))


# ====================================================
# BILD UND KAMERA
# ====================================================
func set_background(i: int) -> void:
	_env.background_color = BACKGROUNDS[clampi(i, 0, BACKGROUNDS.size() - 1)]
	_dirty = true

func set_floor(kind: int) -> void:
	_grid.visible = kind == FLOOR_GRID
	_plane.visible = kind == FLOOR_PLANE
	_dirty = true

func reset_camera() -> void:
	_yaw = deg_to_rad(25)
	_pitch = deg_to_rad(18)
	_target = _middle
	_dist = clampf(_reach * 0.65 / tan(deg_to_rad(FOV * 0.5)), 0.6, 150.0)
	_update_camera()

func _update_camera() -> void:
	var b = Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -_pitch)
	_camera.transform = Transform3D(b, _target + b.z * _dist)
	_camera.near = clampf(_dist * 0.01, 0.01, 0.2)
	_camera.far = maxf(200.0, _dist * 6.0)
	_dirty = true

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: _dist = maxf(0.05, _dist * 0.9)
			MOUSE_BUTTON_WHEEL_DOWN: _dist = minf(400.0, _dist * 1.1)
			MOUSE_BUTTON_LEFT:
				if event.double_click:
					reset_camera()
				return
			_: return
		_update_camera()
		accept_event()
	elif event is InputEventMouseMotion and event.button_mask != 0:
		var d: Vector2 = event.relative
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT and not event.shift_pressed:
			_yaw += d.x * 0.008 # gespiegeltes Bild: andersherum als bei einer gewöhnlichen Kamera
			_pitch = clampf(_pitch + d.y * 0.008, -1.5, 1.5)
		else:
			var m = _dist * 2.0 * tan(deg_to_rad(FOV * 0.5)) / maxf(1.0, size.y)
			_target += _camera.basis.x * d.x * m + _camera.basis.y * d.y * m
		_update_camera()
		accept_event()

# Bild der Vorschau, wie man es sieht (Tests)
func snapshot() -> Image:
	var img = _view.get_texture().get_image()
	img.flip_x()
	return img
