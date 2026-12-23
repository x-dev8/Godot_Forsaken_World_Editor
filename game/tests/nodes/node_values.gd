extends "../native_test.gd"

# ====================================================
# Vergleichswerte aus den Knoten-GFX (K4, 2026-12-23), bis die Knoten-Technik gelöscht wird (K5, dann fällt dieser Ordner weg):
#   godot --headless --path <Projekt> -s res://game/tests/nodes/node_values.gd [-- --ablegen]
# Läuft wie native_test.gd, rechnet die Vergleichswerte aber aus den Knoten-GFX (gebaut wie der Importer) statt sie zu lesen.
# --ablegen schreibt sie nach reference/values.bin. Dazu die Prüfungen, die nur die Knoten betreffen (_check_nodes): Knoten ->
# Modell -> Text ohne und mit Änderungen im Inspektor, "Als .gfx speichern" des Kopfs, Warp-Shader der Knoten.
# ====================================================

const Builder = preload("res://addons/PWE-Manager/GFX/create_id_200.gd")
const DummyDriver = preload("res://addons/PWE-Manager/GFX/gfx_dummy_particles.gd")

var _made_values = {} # wie _values


func _want(key: String, args: Array = []) -> Variant:
	if not _made_values.has(key):
		_made_values[key] = {"text": _text_hash(key), "values": await _compute(key.get_slice("|", 0), key.get_slice("|", 1), args)}
	return _made_values[key]["values"]

func _compute(kind: String, path: String, args: Array) -> Variant:
	match kind:
		"licht": return _light(path, args[0], args[1])
		"container": return _containers(path, args[0], args[1])
		"kopf": return _head(path, args[0], args[1])
		"abstand": return _distance(path, args[0])
		"klang": return _sound(path, args[0])
		"modell": return _model(path, args[0], args[1])
		"modell_ps": return await _model_shaders(path, args[0])
		"pfad": return await _path_containers(path, args[0])
		"keypoints": return _keypoints(path)
		"kopien": return _dummies(path, args[0], args[1], args[2])
		"laenge": return _length(path)
	return null

func _save_values() -> void:
	var raw = var_to_bytes(_made_values)
	var out = PackedByteArray([0, 0, 0, 0])
	out.encode_u32(0, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	DirAccess.make_dir_recursive_absolute(REF_FILE.get_base_dir())
	var f = FileAccess.open(REF_FILE, FileAccess.WRITE)
	f.store_buffer(out)
	f.close()
	var back = read_values()
	_check("Vergleichswerte geschrieben: %d Einträge, %d kB (gepackt %d kB), zurückgelesen gleich %s" % [_made_values.size(), raw.size() / 1024,
		out.size() / 1024, var_to_bytes(back) == raw], var_to_bytes(back) == raw)

# ====================================================
# KNOTEN-GFX
# ====================================================
func _build(path: String) -> Node3D: # wie der Importer (oberste GFX nicht in der Verschachtelung)
	var node: Node3D = Parser.new().build_file_node(Sources.gfx_file(path), "Sub_GFX", [])
	var b = Builder.new()
	b.build_elements(node)
	b.free()
	return node

func _head_node(path: String, parent: Node) -> Node3D: # unter parent, Kopf eingerichtet
	var node = _build(path)
	parent.add_child(node)
	node._read_cfg()
	return node

func _light(path: String, steps: int, step_ms: float) -> Array:
	var b = Builder.new()
	var node: Node3D = b.build_sub_gfx(path)
	b.free()
	var light: Light3D = node.find_children("*", "Light3D", true, false)[-1]
	var out = []
	for k in steps:
		light.apply_time(k * step_ms)
		out.append([light.visible, light.light_color, light.light_energy, _rel(light, node).origin])
	node.free()
	return out

func _containers(path: String, length: float, steps: int) -> Dictionary:
	var node = _build(path)
	root.add_child(node)
	node._read_cfg()
	node._apply_alpha(null)
	var tree = []
	var conts = []
	var queue = [[node, -1]]
	while not queue.is_empty(): # Ebene für Ebene, wie der Manager rechnet
		var q = queue.pop_front()
		var j = 0
		for el in (q[0] as Node).get_children():
			var c = el.get_node_or_null(Builder.CONTAINER_NODE_NAME)
			if c == null or c.Is_Dummy or c.Gfx_Path == "" or c.keypoints.is_empty():
				continue
			var sub = c.get_node_or_null(Builder.SUB_GFX_NODE_NAME)
			tree.append([q[1], j, sub != null])
			conts.append(c)
			j += 1
			if sub != null:
				queue.append([sub, tree.size() - 1])
	var out = []
	for k in steps:
		var t = _container_ms(k, length)
		for i in conts.size(): # oberste zuerst, Container darunter mit der Zeit von oben
			conts[i].apply_time(t if tree[i][0] < 0 else conts[i]._clock_ms())
		var row = PackedFloat32Array()
		for i in conts.size():
			var c: Node3D = conts[i]
			if not c.is_visible_in_tree():
				row.append_array(_zeros(CONTAINER_ROW))
				continue
			row.append(1.0)
			_xf_into(row, _rel(c, node))
			row.append(c.sub_gfx_ms(c._clock_ms() if tree[i][0] >= 0 else t) * c.Play_Speed * c.Sub_Gfx_Speed)
			row.append(c._last_alpha * Parser.outer_alpha(c.get_parent()))
		out.append(row)
	node.free()
	return {"tree": tree, "steps": out}

static func _zeros(n: int) -> PackedFloat32Array:
	var z = PackedFloat32Array()
	z.resize(n)
	return z

func _head(path: String, parent: Node3D, cam: Camera3D) -> Array:
	var node = _head_node(path, parent)
	var out = []
	for k in HEAD_STEPS:
		_head_step(cam, k)
		node.tick(33.0)
		out.append(node.global_basis.orthonormalized())
	node.free()
	return out

func _distance(path: String, cam: Camera3D) -> Array:
	var node = _head_node(path, root)
	var out = []
	for d in FADE_DIST:
		cam.global_position = Vector3(0, 0, d)
		node.tick(16.0)
		out.append(float(node.actual_alpha(cam)))
	node.free()
	return out

func _sound(path: String, times: Array) -> Array:
	var node = _head_node(path, root)
	var driver = _find_script(node, "gfx_sound_170.gd")
	var out = []
	for t in times:
		var st: Dictionary = driver.play_state(t)
		out.append([t, int(st.get("repeat", -1)), bool(st.get("finished", false)), driver.evaluate(maxf(0.0, t - driver.LocalStartTime))["pos"]])
	node.free()
	return out

func _model(path: String, place: Transform3D, ms: float) -> Array:
	var node = _head_node(path, root)
	node.transform = place
	node.Time_Manual = true
	node.Time_Ms = ms
	node.tick(0.0)
	var d = _find_script(node, "gfx_model_160.gd")
	d.apply_time(d._clock_ms()) # sonst im nächsten _process des Treibers
	var out = [d.global_transform.origin, d._player.current_animation_position if d._player != null else -1.0]
	node.free()
	return out

func _model_shaders(path: String, times: Array) -> Array:
	var node = _build(path)
	node.Time_Manual = true
	root.add_child(node)
	_rebuild_drivers(node)
	var drivers = []
	_collect(node, "gfx_model_160.gd", drivers)
	var out = []
	for t in times:
		node.Time_Ms = t
		node.tick(0.0)
		await process_frame
		await process_frame
		out.append(drivers.map(func(d): return [d.visible, d._dis_mats.map(func(m): return m.get_shader_parameter("Dis_Time")),
			d._eps_mats.map(func(m): return m[0].get_shader_parameter("Eps_C")), d.global_transform.origin]))
	node.queue_free()
	return out

func _path_containers(path: String, times: Array) -> Array:
	var node = _build(path)
	node.Time_Manual = true
	root.add_child(node)
	var conts = []
	_collect(node, "gfx_container_200.gd", conts)
	var out = []
	for t in times:
		node.Time_Ms = t
		node.tick(0.0)
		await process_frame
		await process_frame
		out.append(conts.map(func(c):
			var sub = c.get_node_or_null("Sub_GFX")
			return [true, sub.global_transform.origin] if sub != null and sub.is_visible_in_tree() else [false, Vector3.ZERO]))
	node.queue_free()
	return out

func _keypoints(path: String) -> Array:
	var node: Node3D = Parser.new().build_file_node(Sources.gfx_file(path), "Sub_GFX")
	var b = Builder.new()
	var out = []
	for el in node.get_children():
		var data = el.get("parsed_data")
		if typeof(data) == TYPE_DICTIONARY:
			out.append([int(str(data.get("_system_id", "0"))), str(el.name), _plain(data), b._build_keypoints(el, data)])
	b.free()
	node.free()
	return out

func _dummies(path: String, length: float, steps: int, place: Transform3D) -> Array:
	var node = _head_node(path, root)
	if not node.transform.is_equal_approx(place):
		_check("DummyEle %s: Knoten-GFX an derselben Stelle" % path, false)
	var drivers = []
	for el in node.get_children():
		for d in el.find_children("*", "", true, false):
			if d.get_script() == DummyDriver:
				d._build()
				if d._eval != null:
					drivers.append(d)
	var gfx_alpha = float(node.actual_alpha(null))
	var out = []
	for k in steps:
		var t = _dummy_ms(k, length)
		var row = []
		for drv in drivers:
			var seen = {}
			var parts: Array = drv._eval.particles(t)
			var facing = bool(drv._eval._val("Facing", false))
			var parent_scale = (drv.get_parent() as Node3D).global_basis.get_scale().x
			for i in parts.size():
				var p = parts[i]
				if p == null:
					continue
				var a = clampf((p["col"] as Vector4).w * p["k_alpha"] * gfx_alpha, 0.0, 1.0) * drv._sub_alpha
				if a <= Parser.HIDE_ALPHA:
					continue
				var rot: Basis
				if facing:
					rot = DummyDriver._build_matrix(p["move_dir"])
				else:
					var q: Quaternion = p["rot"]
					rot = Basis(q.normalized() if q.length() > 0.000001 else Quaternion.IDENTITY)
				var sc = float(p["size"]) * drv._sub_scale
				if not drv._use_gscale and absf(parent_scale) > 0.000001:
					sc /= parent_scale
				var v = PackedFloat32Array()
				_xf_into(v, (drv.get_parent() as Node3D).global_transform * Transform3D(rot.scaled(Vector3.ONE * sc), p["pos"]))
				v.append(float(p["age"]) * 1000.0 * drv._speed)
				v.append(a)
				seen[i] = v
			row.append(seen)
		out.append(row)
	node.free()
	return out

func _length(path: String) -> float:
	var b = Builder.new()
	var node: Node3D = b.build_sub_gfx(path)
	b.free()
	var ms = float(node.player_length_ms())
	node.free()
	return ms

func _rebuild_drivers(n: Node) -> void:
	if n.has_method("rebuild_model") and n.get("Model_Resource") != null:
		n.rebuild_model()
	for c in n.get_children():
		_rebuild_drivers(c)

func _collect(n: Node, file: String, out: Array) -> void:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with(file):
		out.append(n)
	for c in n.get_children():
		_collect(c, file, out)

func _find_script(n: Node, file: String) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with(file):
		return n
	for c in n.get_children(true):
		var f = _find_script(c, file)
		if f != null:
			return f
	return null

# Lage eines Knotens im Raum von top
func _rel(n: Node3D, top: Node3D) -> Transform3D:
	var xf = Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != top:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf

# ====================================================
# PRÜFUNGEN NUR DER KNOTEN
# ====================================================
func _check_nodes() -> void:
	_check_node_writer()
	_check_node_warp()
	if "--ablegen" in OS.get_cmdline_user_args():
		_save_values()

# Knoten -> Modell -> Text für alle Fertigkeits-GFX, Änderungen im Inspektor, Speichern über den Kopf
func _check_node_writer() -> void:
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(SKILL_GFX))["gfx"]
	var gp = Parser.new()
	var files = 0
	var bad_nodes = []
	for path in list:
		var file = Sources.gfx_file(str(path))
		if file == "":
			continue
		files += 1
		var orig = _norm("\n".join(Parser._decoder().read_lines(file)))
		var header = gp.build_file_node(file, "Sub_GFX")
		var r = Parser.model_from_nodes(header)
		header.free()
		if (r["error"] != "" or r["changes"] != 0 or _norm(Parser.write_model(r["model"])) != orig) and bad_nodes.size() < 3:
			bad_nodes.append("%s: %s %d %s" % [path, r["error"], r["changes"], str(r["notes"])])
	_check("Knoten -> Modell -> Text = Datei ohne Änderung (%d GFX) %s" % [files, str(bad_nodes)], files > 0 and bad_nodes.is_empty())
	# Änderungen über die Knoten wie im Inspektor
	var file = Sources.gfx_file(EDIT_GFX)
	var header = gp.build_file_node(file, "Sub_GFX")
	var el: Node = header.get_child(0)
	var ctrl: Node = el.get_node("CtrlMethods").get_child(0)
	header.set("🟢 PlaySpeed", 2.0)
	el.set("Width", 1.25)
	el.set("KeyPoint 0/Scale", 2.5)
	ctrl.set("StartTime", 0.25)
	var missing = "" # ein Kopf-Wert, den die Datei nicht hat (wie "🔵 [Fehlt]" im Inspektor gesetzt)
	for k in header.KNOWN_PARAMS:
		if not header.parsed_data.has(k) and header.PARAM_TYPES.get(k, TYPE_STRING) == TYPE_BOOL:
			missing = k
			break
	if missing != "":
		header.set("🔵 " + missing, true)
	var r = Parser.model_from_nodes(header)
	var before = _norm("\n".join(Parser._decoder().read_lines(file)))
	var after = _norm(Parser.write_model(r["model"]))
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
	if missing != "":
		want.append("+" + missing + ": 1")
	var ok = r["error"] == "" and diff.size() == want.size()
	for w in want:
		ok = ok and diff.any(func(d): return str(d).ends_with(w) or str(d) == w)
	_check("Knoten-Änderungen landen in ihren Zeilen (%d geändert, Hinweise %s): %s" % [r["changes"], str(r["notes"]), str(diff)], ok)
	var target = Parser.edit_path_for(file)
	if FileAccess.file_exists(target):
		_check("Speichern über den Kopf übersprungen: %s gibt es schon (wird nicht angefasst)" % target, true)
		header.free()
		return
	var made_dirs = []
	var d = target.get_base_dir()
	while d != Parser.EDIT_DIR.get_base_dir() and not DirAccess.dir_exists_absolute(d):
		made_dirs.append(d)
		d = d.get_base_dir()
	var saved = header.save_gfx() # Knopf "Als .gfx speichern (GFX_Edit)" des Kopfs
	header.free()
	var same = saved == target and _norm(FileAccess.get_file_as_string(target)) == after
	DirAccess.remove_absolute(ProjectSettings.globalize_path(target))
	for dd in made_dirs:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dd))
	Sources.forget_edited()
	_check("Speichern über den Kopf nach GFX_Edit mit den Änderungen %s, danach wieder weg" % same, same and not FileAccess.file_exists(target))

# Warp wie das Original an den Knoten: Shader-Text, Zeichenrang
func _check_node_warp() -> void:
	# Knoten: dieselben Regeln (Treibwind-Partikel mit Bildschirm-Warp im Vertex-Shader, Ring ohne Warp, Decal ohne Warp ohne
	# Bildschirm-Textur)
	var holder = Node3D.new()
	root.add_child(holder)
	var sn = _head_node(SPEED_GFX, holder)
	var rn = _head_node(WARP_RING_GFX, holder)
	var dn = _head_node(WARP_100_GFX, holder)
	var pn = _head_node(WARP_101_GFX, holder) # dazu Decals ohne Warp
	var speed_ok = false
	var ring_ok = true
	var ring_n = 0
	var plain_ok = true
	var plain_n = 0
	var d100_ok = false
	for pair in [[sn, "s"], [rn, "r"], [dn, "d"], [pn, "p"]]:
		for g in (pair[0] as Node).find_children("*", "GeometryInstance3D", true, false):
			var m = (g as GeometryInstance3D).material_override as ShaderMaterial
			var el = g.get_parent()
			if m == null or m.shader == null or el == null or not ("parsed_data" in el):
				continue
			var pd = el.get("parsed_data")
			if typeof(pd) != TYPE_DICTIONARY:
				continue
			var warp = str(pd.get("Warp", "0")).strip_edges() == "1"
			var code = m.shader.code
			if pair[1] == "s" and warp:
				speed_ok = "v_warp" in code and "warp_tl(" in code and "PROJECTION_MATRIX" in code and "FOG = vec4(0.0)" in code \
					and m.render_priority == Parser.WARP_PRIORITY
			elif pair[1] == "r" and warp:
				ring_n += 1
				ring_ok = ring_ok and not "warp_off" in code and m.render_priority != Parser.WARP_PRIORITY
			elif pair[1] == "d" and warp:
				d100_ok = "* 0.5" in code and "FOG = vec4(0.0)" in code and not "dFdx" in code
			elif not warp and (str(el.name).contains("_ID_100") or str(el.name).contains("_ID_101")):
				# (die sRGB-Mischung additiver Elemente liest die Bildschirm-Textur ohnehin - b29_screen, srgb_blend)
				plain_n += 1
				plain_ok = plain_ok and not "warp_off" in code and not "uniform sampler2D screen_texture" in code
	holder.queue_free()
	_check("Warp der Knoten: Treibwind-Partikel %s, Ring mit Warp 1 normal %s (%d), Decal 100 mit 0,5 %s, Decals ohne Warp ohne Bildschirm-Textur %s (%d)" % [
		speed_ok, ring_ok, ring_n, d100_ok, plain_ok, plain_n], speed_ok and ring_ok and ring_n > 0 and d100_ok and plain_ok and plain_n > 0)
