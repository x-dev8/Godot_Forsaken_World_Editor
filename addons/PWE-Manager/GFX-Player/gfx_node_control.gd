@tool
extends VBoxContainer

# ====================================================
# GFX-Player: Play / Stop / Zeit für die Knoten-GFX der offenen Szene (GFX/gfx_data_node.gd, von "Importieren" oder "GFX
# Ausführen" gebaut). Bis K5 der Weg, eine GFX im Inspektor zu ändern; die Leiste zeigt diese Zeile nur, wenn die Szene
# solche Knoten hat. Gesteuert werden die GFX in der Auswahl (gewählte GFX, GFX unter gewählten Nodes und die GFX über einem
# gewählten Element), sonst alle. GFX unter einem Container (ID 200) steuert der Container.
# Anhalten gilt nur im Editor und wird nicht gespeichert (gfx_data_node.player_paused).
# ====================================================

const HEADER = preload("../GFX/gfx_data_node.gd")
const MIN_LENGTH_MS = 100.0
const REFRESH_DELAY = 0.3 # s nach Änderungen im Szenenbaum, bevor die GFX neu gesammelt werden

var _targets: Array = []
var _scene_id = 0
var _dirty = true
var _wait = 0.0
var _length = MIN_LENGTH_MS
var _dragging = false
var _resume = false
var _info: Label
var _play_btn: Button
var _stop_btn: Button
var _slider: HSlider
var _time: Label


func _init() -> void:
	visible = false
	add_child(HSeparator.new())
	var bar = HBoxContainer.new()
	add_child(bar)
	_info = Label.new()
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.clip_text = true
	_info.mouse_filter = Control.MOUSE_FILTER_PASS
	bar.add_child(_info)
	_time = Label.new()
	bar.add_child(_time)
	_play_btn = _button(bar, "Knoten-GFX ab der Zeit am Regler laufen lassen", play)
	_stop_btn = _button(bar, "Knoten-GFX anhalten und auf 0 setzen", stop)
	_slider = HSlider.new()
	_slider.step = 1.0
	_slider.tooltip_text = "Zeit der Knoten-GFX (ms)"
	_slider.value_changed.connect(seek)
	_slider.drag_started.connect(func():
		_dragging = true
		_resume = is_playing()
		for h in _valid():
			h.player_paused = true)
	_slider.drag_ended.connect(func(_c):
		_dragging = false
		if _resume:
			play())
	add_child(_slider)

func _button(box: Control, tip: String, f: Callable) -> Button:
	var b = Button.new()
	b.flat = true
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	box.add_child(b)
	return b

func _ready() -> void:
	var th = EditorInterface.get_editor_theme()
	_play_btn.icon = th.get_icon(&"Play", &"EditorIcons")
	_stop_btn.icon = th.get_icon(&"Stop", &"EditorIcons")

func _enter_tree() -> void:
	EditorInterface.get_selection().selection_changed.connect(_mark)
	get_tree().node_added.connect(_on_tree_changed)
	get_tree().node_removed.connect(_on_tree_changed)

func _exit_tree() -> void:
	EditorInterface.get_selection().selection_changed.disconnect(_mark)
	get_tree().node_added.disconnect(_on_tree_changed)
	get_tree().node_removed.disconnect(_on_tree_changed)

func _process(delta: float) -> void:
	var root = EditorInterface.get_edited_scene_root()
	var id = root.get_instance_id() if root != null else 0
	if id != _scene_id:
		_scene_id = id
		_mark()
	if _dirty:
		_wait -= delta
		if _wait <= 0.0:
			refresh()
	if is_visible_in_tree():
		_show_time()

func _mark() -> void:
	_dirty = true
	_wait = 0.0

func _on_tree_changed(node: Node) -> void:
	if _dirty and _wait > 0.0:
		return
	var root = EditorInterface.get_edited_scene_root()
	if root != null and (node == root or root.is_ancestor_of(node)):
		_dirty = true
		_wait = REFRESH_DELAY


# ====================================================
# STEUERN
# ====================================================
func play() -> void:
	var t = _slider.value
	for h in _valid():
		h.player_seek(t)
		h.player_paused = false

func stop() -> void:
	for h in _valid():
		h.player_paused = true
		h.player_seek(0.0)
	_slider.set_value_no_signal(0.0)
	_show_time()

func seek(ms: float) -> void:
	for h in _valid():
		h.player_seek(ms)
	_show_time()

func is_playing() -> bool:
	return _valid().any(func(h): return not h.player_paused)


# ====================================================
# GESTEUERTE GFX
# ====================================================
func refresh() -> void:
	_dirty = false
	_targets.clear()
	var root = EditorInterface.get_edited_scene_root()
	var chosen = false
	if root != null:
		for n in EditorInterface.get_selection().get_selected_nodes():
			if n == root or not root.is_ancestor_of(n):
				continue
			var above = n.get_parent()
			while above != null and above != root:
				if _is_target(above):
					_add(above)
					break
				above = above.get_parent()
			_collect(n)
		chosen = not _targets.is_empty()
		if not chosen:
			_collect(root)
	visible = not _targets.is_empty()
	if not visible:
		return
	_length = MIN_LENGTH_MS
	for h in _targets:
		_length = maxf(_length, h.player_length_ms())
	_slider.max_value = _length
	_info.text = "Knoten-GFX in der %s: %d" % ["Auswahl" if chosen else "Szene", _targets.size()]
	var names = PackedStringArray()
	for h in _targets.slice(0, 30):
		names.append(str(root.get_path_to(h)))
	if _targets.size() > 30:
		names.append("...")
	_info.tooltip_text = "\n".join(names)
	_show_time()

func _is_target(n: Node) -> bool:
	return n.get_script() == HEADER and n.Header_Control and not n.is_passive()

func _add(h: Node) -> void:
	if not h in _targets:
		_targets.append(h)

func _collect(n: Node) -> void:
	if _is_target(n):
		_add(n)
	for child in n.get_children():
		_collect(child)

func _valid() -> Array:
	return _targets.filter(func(h): return is_instance_valid(h) and h.is_inside_tree())

func _show_time() -> void:
	var t = _valid()
	if t.is_empty():
		_time.text = "-"
		return
	if not _dragging:
		_slider.set_value_no_signal(fposmod(t[0].player_time_ms(), _length))
	_time.text = ("%.2f / %.2f s" % [_slider.value / 1000.0, _length / 1000.0]).replace(".", ",")
