@tool
extends RefCounted

# ====================================================
# Eine geöffnete .gfx zum Bearbeiten (GFX-Player, K3): das verlustfreie Modell der Datei (gfx_parser.gd read_model), sein eigener
# Rückgängig-Verlauf, der Vergleich mit dem Original und das Speichern nach res://GFX_Edit (nie in die .pck).
#   open(GfxPath, Datei, Original)   Original "" = neue GFX ohne Gegenstück in den Spieldaten
#   show_value / set_values          Wert ändern: show_value nur zum Ansehen (Ziehen an einer Zahl), set_values als ein Schritt
#   splice(Liste, Stelle, weg, neu)  Teile einfügen / löschen; der Zähler davor (AffectorCount ...) stimmt danach wieder
#   changes()                        Unterschiede zum Original, jeder mit revert() einzeln zurückzunehmen
#   text() / unsaved() / save() / reset()
# Jede Zeile trägt neben "k" und "v" ihren Original-Wert ("o"), jeder Teil seine Stelle im Original ("oi") und eine eigene Nummer
# ("u", bleibt beim Verschieben); der Schreiber liest nur k und v. Ein Teil ohne "oi" ist neu.
# ====================================================

signal changed(structure: bool, doc: RefCounted) # structure: Zeilen kamen dazu, fielen weg oder wechselten den Platz (auch bei Rückgängig)

const Parser = preload("../GFX/gfx_parser.gd")
const Sources = preload("../GFX/gfx_sources.gd")
const SafeWrite = preload("../ECM/safe_write.gd")
const Templates = preload("gfx_templates.gd")
const PARTS = ["items", "ctrls", "targets"] # Listen von Teilen in einem Block, Keypoint, PSConst
# Zähler je Block; Keypoint und PSConst tragen ihren in den eigenen Zeilen
const COUNTER = {"ps": "PSConstCount", "affectors": "AffectorCount", "keypoints": "KEYPOINTCOUNT", "ctrls": "CtrlMethodCount"}

static var _next = 0

var path = "" # GfxPath
var file = "" # woraus gelesen
var model = {}
var oem = {} # Modell des Originals, {} = keines
var undo = UndoRedo.new()
var _stamp = 0 # Zeit der Datei in GFX_Edit, als sie gelesen / geschrieben wurde
var _saved = "" # Text beim Öffnen / letzten Speichern
var _oem_text = ""
var _text = "" # Text des Modells, "" = neu bilden


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and undo != null:
		undo.free()

# Vor dem Wegwerfen: der Verlauf hält sein eigenes Objekt fest
func close() -> void:
	undo.clear_history(false)

func open(gfx_path: String, src: String, oem_file: String) -> bool:
	path = gfx_path
	file = src
	model = Parser.read_model(src)
	if model.is_empty():
		return false
	oem = Parser.read_model(oem_file) if oem_file != "" else {}
	_oem_text = Parser.write_model(oem) if not oem.is_empty() else ""
	_saved = Parser.write_model(model)
	_text = _saved
	_stamp = _file_time()
	_tag()
	return true

func version() -> int:
	return int(model.get("version", 101))

func text() -> String:
	if _text == "":
		_text = Parser.write_model(model)
	return _text

func oem_text() -> String:
	return _oem_text

func unsaved() -> bool:
	return text() != _saved

func has_oem() -> bool:
	return not oem.is_empty()

# Weicht vom Original ab (eine neue GFX hat keines: nein)
func differs() -> bool:
	return has_oem() and text() != _oem_text

# Hat jemand anderes die Datei in GFX_Edit inzwischen geschrieben oder gelöscht?
func changed_outside() -> bool:
	return is_edited_file() and _file_time() != _stamp

func _file_time() -> int:
	return FileAccess.get_modified_time(file) if is_edited_file() and FileAccess.file_exists(file) else 0

func is_edited_file() -> bool:
	return file.begins_with(Parser.EDIT_DIR + "/")


# ====================================================
# LESEN
# ====================================================
static func find(lines: Array, key: String, nth: int = 0) -> Dictionary:
	for l in lines:
		if l.get("k", "#") == key:
			if nth == 0:
				return l
			nth -= 1
	return {}

static func value(d: Dictionary, key: String) -> String:
	return str(find(d["lines"], key).get("v", ""))

static func block(e: Dictionary, kind: String) -> Array:
	for l in e["lines"]:
		if l.get("block", "") == kind:
			return l["items"]
	return []

static func uid(d: Dictionary) -> int:
	if not d.has("u"):
		_next += 1
		d["u"] = _next
	return d["u"]

func element_names() -> PackedStringArray:
	var out = PackedStringArray()
	for e in model["elements"]:
		out.append(value(e, "Name").strip_edges())
	return out

# Elemente, die sich über diesen Namen auf ein anderes beziehen -> ["3 (DummyEle)", ...]
func users_of(name: String) -> PackedStringArray:
	var out = PackedStringArray()
	name = name.strip_edges()
	if name == "":
		return out
	for i in model["elements"].size():
		for k in ["BindEle", "DummyEle"]:
			if value(model["elements"][i], k).strip_edges() == name:
				out.append("%d (%s)" % [i + 1, k])
	return out

func free_name(base: String = "Neu") -> String:
	var used = element_names()
	var n = 1
	while "%s%d" % [base, n] in used:
		n += 1
	return "%s%d" % [base, n]


# ====================================================
# WERTE ÄNDERN
# ====================================================
# Ein Wert während des Ziehens: gleich im Modell, noch kein Schritt im Verlauf (danach set_values mit dem alten Wert)
func show_value(line: Dictionary, v: String) -> void:
	if line["v"] != v:
		line["v"] = v
		_text = ""
		changed.emit(false, self)

# pairs: [[Zeile, neuer Wert[, alter Wert]], ...] in einem Schritt
func set_values(action: String, pairs: Array) -> void:
	pairs = pairs.filter(func(p): return (p[2] if p.size() > 2 else p[0]["v"]) != p[1])
	if pairs.is_empty():
		return
	undo.create_action(action)
	for p in pairs:
		_step_value(p[0], p[1], p[2] if p.size() > 2 else p[0]["v"])
	undo.add_do_method(_done.bind(false))
	undo.add_undo_method(_done.bind(false))
	undo.commit_action()

func _step_value(line: Dictionary, v: String, old: String) -> void:
	undo.add_do_method(_put.bind(line, v))
	undo.add_undo_method(_put.bind(line, old))

func _put(line: Dictionary, v: String) -> void:
	line["v"] = v

func _done(structure: bool) -> void:
	_text = ""
	for e in model["elements"]:
		e["name"] = value(e, "Name")
	changed.emit(structure, self)

# Name eines Elements: wer sich darauf bezieht (BindEle, DummyEle), zieht mit - außer ein zweites Element heißt genauso
func rename(e: Dictionary, name: String) -> void:
	var line = find(e["lines"], "Name")
	var old = str(line.get("v", "")).strip_edges()
	name = name.strip_edges()
	if line.is_empty() or name == "" or name == old:
		return
	var pairs = [[line, name]]
	if old != "" and Array(element_names()).count(old) == 1:
		for x in model["elements"]:
			for k in ["BindEle", "DummyEle"]:
				var l = find(x["lines"], k)
				if not l.is_empty() and str(l["v"]).strip_edges() == old:
					pairs.append([l, name])
	set_values("Umbenennen in " + name, pairs)


# ====================================================
# TEILE EINFÜGEN, LÖSCHEN, VERSCHIEBEN
# ====================================================
# owner: wo der Zähler der Liste steht (Zeilen des Elements, Keypoints, PSConst oder Kopfs), key sein Schlüssel.
# more: weitere Schritte [Liste, Stelle, weg, neu] bzw. [Zeile, Wert] desselben Vorgangs
func splice(action: String, list: Array, at: int, gone: int, fresh: Array, owner: Array, key: String, more: Array = []) -> void:
	undo.create_action(action)
	_step_splice(list, at, gone, fresh)
	var c = find(owner, key)
	if not c.is_empty():
		_step_value(c, str(list.size() - gone + fresh.size()), c["v"])
	for m in more:
		if m[0] is Array:
			_step_splice(m[0], m[1], m[2], m[3])
		else:
			_step_value(m[0], m[1], m[0]["v"])
	undo.add_do_method(_done.bind(true))
	undo.add_undo_method(_done.bind(true))
	undo.commit_action()

func _step_splice(list: Array, at: int, gone: int, fresh: Array) -> void:
	undo.add_do_method(_swap.bind(list, at, gone, fresh))
	undo.add_undo_method(_swap.bind(list, at, fresh.size(), list.slice(at, at + gone)))

func _swap(list: Array, at: int, gone: int, fresh: Array) -> void:
	for i in gone:
		list.remove_at(at)
	for i in fresh.size():
		list.insert(at + i, fresh[i])

func add_element(at: int, e: Dictionary) -> void:
	splice("Element hinzufügen", model["elements"], at, 0, [e], model["header"], "GFXELEMENTCOUNT")

func remove_element(i: int) -> void:
	splice("Element löschen", model["elements"], i, 1, [], model["header"], "GFXELEMENTCOUNT")

func copy_element(i: int) -> void:
	var e = _fresh(model["elements"][i])
	var name = free_name(value(e, "Name").rstrip("0123456789") if value(e, "Name").strip_edges() != "" else "Neu")
	find(e["lines"], "Name")["v"] = name
	e["name"] = name
	splice("Element kopieren", model["elements"], i + 1, 0, [e], model["header"], "GFXELEMENTCOUNT")

# Teil um einen Platz verschieben (Elemente, Keypoints, CtrlTypes)
func move(list: Array, i: int, dir: int) -> bool:
	var to = i + dir
	if to < 0 or to >= list.size():
		return false
	var a = mini(i, to)
	undo.create_action("Verschieben")
	_step_splice(list, a, 2, [list[a + 1], list[a]])
	undo.add_do_method(_done.bind(true))
	undo.add_undo_method(_done.bind(true))
	undo.commit_action()
	return true

func add_ctrl(owner: Dictionary, list: Array, key: String, type: int) -> void:
	splice("CtrlType %d hinzufügen" % type, list, list.size(), 0, [Templates.ctrl(type, version())], owner["lines"], key)

func remove_ctrl(owner: Dictionary, list: Array, key: String, i: int) -> void:
	splice("CtrlType löschen", list, i, 1, [], owner["lines"], key)

func copy_part(action: String, owner: Dictionary, list: Array, key: String, i: int) -> void:
	splice(action, list, i + 1, 0, [_fresh(list[i])], owner["lines"], key)

# Keypoint nach dem i-ten: Kopie seiner Werte ohne CtrlTypes (i < 0: der erste). Ein letzter Keypoint, der "bleibt" (-1), gäbe
# dem neuen nie die Reihe: er dauert dann 1 s, der neue bleibt. -> true, wenn das so war
func add_keypoint(e: Dictionary, i: int) -> bool:
	var list = block(e, "keypoints")
	if i < 0 or list.is_empty():
		splice("Keypoint hinzufügen", list, 0, 0, [Templates.keypoint(2000)], e["lines"], "KEYPOINTCOUNT")
		return false
	var kp = _fresh(list[i])
	kp["ctrls"] = []
	var c = find(kp["lines"], "CtrlMethodCount")
	if not c.is_empty():
		c["v"] = "0"
	var span = find(list[i]["lines"], "TimeSpan")
	var stays = not span.is_empty() and str(span["v"]).to_float() < 0.0
	splice("Keypoint hinzufügen", list, i + 1, 0, [kp], e["lines"], "KEYPOINTCOUNT", [[span, "1000"]] if stays else [])
	return stays

func remove_keypoint(e: Dictionary, i: int) -> void:
	splice("Keypoint löschen", block(e, "keypoints"), i, 1, [], e["lines"], "KEYPOINTCOUNT")

# Stufen mit einem Zähler davor: Verlauf (108, 111), Punkte einer Kurve (110), Klänge eines Elements (170) -> [Zähler, Zeilen je
# Stufe, mindestens, höchstens], [] = keine
static func stages_of(part: Dictionary) -> Array:
	if part.has("type") and Templates.STAGES.has(int(part["type"])):
		var t = int(part["type"])
		return ["Count", Templates.STAGES[t], Templates.STAGE_MIN[t], Templates.STAGE_MAX[t]]
	if int(part.get("id", 0)) == 170:
		return ["PathNum", ["Path"], 1, 16]
	return []

# Letzte Stufe verdoppeln bzw. wegnehmen -> ging das?
func set_stage(part: Dictionary, add: bool) -> bool:
	var st = stages_of(part)
	if st.is_empty():
		return false
	var lines: Array = part["lines"]
	var count = find(lines, st[0])
	var n = str(count.get("v", "0")).to_int()
	if count.is_empty() or (n >= st[3] if add else n <= st[2]):
		return false
	var wide: int = st[1].size()
	var at = mini(_index(lines, count) + 1 + n * wide, lines.size()) # hinter die letzte Stufe
	undo.create_action("Stufe hinzufügen" if add else "Stufe löschen")
	if add:
		_step_splice(lines, at, 0, lines.slice(at - wide, at).map(func(l): return {"k": l["k"], "v": l["v"]}))
	else:
		_step_splice(lines, at - wide, wide, [])
	_step_value(count, str(n + 1 if add else n - 1), count["v"])
	undo.add_do_method(_done.bind(true))
	undo.add_undo_method(_done.bind(true))
	undo.commit_action()
	return true

# PixelShader setzen ("" = weg), mit üblicher zweiter Textur und Werten. Ältere Dateien haben die Zeilen noch nicht: sie kommen dazu
func set_shader(e: Dictionary, sdr: String) -> void:
	var t = Templates.shader_lines(sdr)
	var lines: Array = e["lines"].duplicate()
	var at = -1
	for i in range(lines.size() - 1, -1, -1):
		if lines[i].get("block", "") == "ps" or lines[i].get("k", "") in ["PSFileVersion", "ShaderFile", "ShaderTex", "PSConstCount"]:
			lines.remove_at(i)
			at = i
	if at < 0: # hinter die letzte der gemeinsamen Zeilen
		for k in ["TexAnimMaxTime", "ResetLoopEnd", "NoDownSample", "RenderLayer", "UVExchg", "TexSpeed", "Warp", "DummyEle", "Priority", "TexInterval", "TexFile"]:
			var l = find(lines, k, 1 if k == "TexSpeed" else 0)
			if not l.is_empty():
				at = _index(lines, l) + 1
				break
	var fresh = [Templates.line("PSFileVersion", "1"), Templates.line("ShaderFile", sdr), Templates.line("ShaderTex", t["tex"]),
		Templates.line("PSConstCount", str(t["consts"].size())), {"block": "ps", "items": t["consts"]}]
	if version() < 95:
		fresh.remove_at(0) # PSFileVersion gibt es erst ab 95
	for l in fresh: # vorhandene Zeilen behalten ihren Original-Wert zum Vergleich
		var old = find(e["lines"], l.get("k", "#"))
		if old.has("o"):
			l["o"] = old["o"]
	for i in fresh.size():
		lines.insert(at + i, fresh[i])
	undo.create_action("PixelShader " + (sdr if sdr != "" else "entfernen"))
	_step_splice(e["lines"], 0, e["lines"].size(), lines)
	undo.add_do_method(_done.bind(true))
	undo.add_undo_method(_done.bind(true))
	undo.commit_action()

# Kamerawackeln an / aus: seine Zeilen stehen nur bei ShakeCam 1 im Kopf
func set_shake(on: bool) -> void:
	var h: Array = model["header"]
	var l = find(h, "ShakeCam")
	if l.is_empty():
		return
	var at = _index(h, l) + 1
	var n = 0
	if at < h.size() and h[at]["k"] == "CtrlType":
		while at + n < h.size() and n < 12 and h[at + n]["k"] != "ShakeDamp":
			n += 1
	undo.create_action("Kamera wackelt")
	_step_value(l, "1" if on else "0", l["v"])
	if on and n == 0:
		_step_splice(h, at, 0, Templates.shake_lines())
	elif not on and n > 0:
		_step_splice(h, at, n, [])
	undo.add_do_method(_done.bind(true))
	undo.add_undo_method(_done.bind(true))
	undo.commit_action()

# Array.find vergleicht den Inhalt: zwei gleiche Zeilen (TexSpeed 0, TexSpeed 0) wären dasselbe
static func _index(list: Array, d: Dictionary) -> int:
	for i in list.size():
		if is_same(list[i], d):
			return i
	return -1

# Kopie eines Teils als neuer Teil: ohne Nummer, Stelle und Werte des Originals
static func _fresh(d: Dictionary) -> Dictionary:
	var out = {}
	for k in d:
		if k in ["u", "oi", "o"]:
			continue
		var v = d[k]
		out[k] = v.map(func(x): return _fresh(x) if x is Dictionary else x) if v is Array else v
	return out

# Elemente als Text der Datei (Zwischenablage) und zurück
func element_text(i: int) -> String:
	return Parser.write_model({"header": [], "elements": [_fresh(model["elements"][i])]})

static func elements_of(raw: String) -> Array:
	if not raw.strip_edges().begins_with("GFXELEMENTID:"):
		return []
	var m = ClassDB.class_call_static("FwGfxRuntime", "read_gfx", raw)
	return m.get("elements", [])

func paste(at: int, els: Array) -> void:
	var used = element_names()
	for e in els:
		var l = find(e["lines"], "Name")
		if not l.is_empty() and str(l["v"]).strip_edges() in used:
			l["v"] = free_name(str(l["v"]).strip_edges().rstrip("0123456789"))
			e["name"] = l["v"]
		used.append(str(l.get("v", "")).strip_edges())
	splice("%d Elemente einfügen" % els.size() if els.size() > 1 else "Element einfügen", model["elements"], at, 0, els, model["header"], "GFXELEMENTCOUNT")


# ====================================================
# SPEICHERN UND ORIGINAL
# ====================================================
# to: GfxPath einer neuen GFX ("Speichern unter"), "" = diese. -> "" / Fehler
func save(to: String = "") -> String:
	var t = text()
	if t == "":
		return "Die GFX lässt sich nicht schreiben (Hinweis in der Ausgabe)"
	var target = Parser.EDIT_DIR.path_join(to) if to != "" else Parser.edit_path_for(file)
	DirAccess.make_dir_recursive_absolute(target.get_base_dir())
	var err = SafeWrite.store_bytes(target, t.to_utf8_buffer())
	if err != OK:
		return "%s nicht geschrieben (%s)" % [target, error_string(err)]
	Sources.forget_edited()
	if to != "":
		path = to
		oem = {}
		_oem_text = ""
		_tag()
	file = target
	_saved = t
	_stamp = _file_time()
	return ""

# Alles wie im Original, als ein Schritt (Rückgängig holt die Änderungen zurück). Die Datei in GFX_Edit räumt der Aufrufer weg
func reset(oem_file: String) -> void:
	var fresh = Parser.read_model(oem_file)
	if fresh.is_empty():
		return
	var old = model
	model = fresh
	_tag()
	model = old
	undo.create_action("Zurücksetzen auf OEM")
	undo.add_do_method(_take.bind(fresh))
	undo.add_undo_method(_take.bind(old))
	undo.add_do_method(_done.bind(true))
	undo.add_undo_method(_done.bind(true))
	undo.commit_action()
	file = oem_file
	_saved = text()

func _take(m: Dictionary) -> void:
	model = m

# Original-Werte und Stellen an die Teile schreiben
func _tag() -> void:
	_tag_lines(model["header"], oem.get("header", []))
	_tag_parts(model["elements"], oem.get("elements", []), func(d): return "%s|%s" % [d["id"], value(d, "Name").strip_edges()], func(d): return str(d["id"]))

static func _tag_lines(now: Array, was: Array) -> void:
	var by = {}
	var seen = {}
	for l in was:
		if l.has("k"):
			var n = seen.get(l["k"], 0)
			seen[l["k"]] = n + 1
			by["%s#%d" % [l["k"], n]] = l["v"]
	seen.clear()
	for l in now:
		if not l.has("k"):
			continue
		var n = seen.get(l["k"], 0)
		seen[l["k"]] = n + 1
		var id = "%s#%d" % [l["k"], n]
		if by.has(id):
			l["o"] = by[id]
		else:
			l.erase("o")

# Teile zuordnen: gleiche Stelle und gleiches Merkmal, dann dasselbe Merkmal woanders, dann nur dieselbe Art
static func _tag_parts(now: Array, was: Array, exact: Callable, loose: Callable) -> void:
	var free = {}
	for i in was.size():
		free[i] = true
	var open = []
	for i in now.size():
		now[i].erase("oi")
		if free.has(i) and exact.call(now[i]) == exact.call(was[i]):
			now[i]["oi"] = i
			free.erase(i)
		else:
			open.append(i)
	for f in [exact, loose]:
		for i in open.duplicate():
			for j in free.keys():
				if f.call(now[i]) == f.call(was[j]):
					now[i]["oi"] = j
					free.erase(j)
					open.erase(i)
					break
	for d in now:
		if not d.has("oi"):
			_untag(d)
			continue
		var o: Dictionary = was[d["oi"]]
		_tag_lines(d["lines"], o["lines"])
		for l in d["lines"]:
			if l.has("block") and l["block"] != "grid":
				_tag_parts(l["items"], block(o, l["block"]), _kind, _kind)
		for k in ["ctrls", "targets"]:
			if d.has(k):
				_tag_parts(d[k], o.get(k, []), _kind, _kind)

static func _kind(d: Dictionary) -> String:
	return str(d.get("type", "")) if d.has("type") else value(d, "PSConstIndex")

static func _untag(d: Dictionary) -> void:
	d.erase("oi")
	for l in d.get("lines", []):
		l.erase("o")
		for x in l.get("items", []):
			if x is Dictionary:
				_untag(x)
	for k in ["ctrls", "targets"]:
		for x in d.get(k, []):
			_untag(x)

# Unterschiede zum Original: [{"kind": "wert" | "neu" | "weg" | "platz", "element": Nummer oder -1 (Kopf), "path": [Teil ...],
# "line", "old", "new", dazu für revert(): "list", "at", "owner", "key", "part"}]
func changes() -> Array:
	var out = []
	if not differs():
		return out
	_line_changes(model["header"], oem["header"], -1, [], out)
	_part_changes(model["elements"], oem["elements"], -1, [], model["header"], "GFXELEMENTCOUNT", "element", out)
	return out

func _line_changes(now: Array, was: Array, element: int, where: Array, out: Array) -> void:
	var with = 0
	for l in now:
		if not l.has("k"):
			continue
		if l.has("o"):
			with += 1
		if l["k"] in COUNTER.values() or l["k"] in ["GFXELEMENTCOUNT", "PSTargetCount", "Count", "PathNum"]:
			continue
		if not l.has("o"):
			out.append({"kind": "zeile", "element": element, "path": where, "line": l, "old": "", "new": l["v"]})
		elif l["o"] != l["v"]:
			out.append({"kind": "wert", "element": element, "path": where, "line": l, "old": l["o"], "new": l["v"]})
	var gone = was.filter(func(l): return l.has("k")).size() - with
	if gone > 0:
		out.append({"kind": "zeilen_weg", "element": element, "path": where, "count": gone})

func _part_changes(now: Array, was: Array, element: int, where: Array, owner: Array, key: String, what: String, out: Array) -> void:
	var used = {}
	var last = -1
	var moved = false
	for i in now.size():
		var d: Dictionary = now[i]
		var el = i if what == "element" else element
		var here = where + [[what, i, d]] if what != "element" else []
		if not d.has("oi"):
			out.append({"kind": "neu", "element": el, "path": here, "what": what, "part": d, "list": now, "owner": owner, "key": key})
			continue
		used[int(d["oi"])] = true
		moved = moved or int(d["oi"]) < last
		last = maxi(last, int(d["oi"]))
		var o: Dictionary = was[d["oi"]]
		_line_changes(d["lines"], o["lines"], el, here, out)
		for l in d["lines"]:
			if not l.has("block"):
				continue
			var ob = block(o, l["block"])
			if l["block"] == "grid":
				if l["items"] != ob:
					out.append({"kind": "gitter", "element": el, "path": here})
				continue
			_part_changes(l["items"], ob, el, here, d["lines"], COUNTER[l["block"]], l["block"], out)
		if d.has("ctrls"):
			_part_changes(d["ctrls"], o["ctrls"], el, here, d["lines"], "CtrlMethodCount", "ctrls", out)
		if d.has("targets"):
			_part_changes(d["targets"], o["targets"], el, here, d["lines"], "PSTargetCount", "targets", out)
	for j in was.size():
		if not used.has(j):
			out.append({"kind": "weg", "element": element, "path": where, "what": what, "part": was[j], "at": j, "list": now, "owner": owner, "key": key})
	if moved:
		out.append({"kind": "platz", "element": element, "path": where, "what": what, "list": now})

# Einen Unterschied zurücknehmen (ein Schritt im Verlauf) -> geht das?
func revert(c: Dictionary) -> bool:
	match c["kind"]:
		"wert": set_values("Original-Wert", [[c["line"], c["old"]]])
		"neu":
			var i = _index(c["list"], c["part"])
			if i < 0:
				return false
			splice("Neues entfernen", c["list"], i, 1, [], c["owner"], c["key"])
		"weg":
			var part = _fresh(c["part"])
			var tmp = [part]
			_tag_parts(tmp, [c["part"]], func(_d): return "", func(_d): return "")
			part["oi"] = c["at"]
			var at = c["list"].size()
			for i in c["list"].size():
				if int(c["list"][i].get("oi", -1)) > c["at"]:
					at = i
					break
			splice("Wiederherstellen", c["list"], at, 0, [part], c["owner"], c["key"])
		"platz":
			var list: Array = c["list"]
			var sorted = list.filter(func(d): return d.has("oi"))
			sorted.sort_custom(func(a, b): return a["oi"] < b["oi"])
			sorted.append_array(list.filter(func(d): return not d.has("oi")))
			undo.create_action("Reihenfolge des Originals")
			_step_splice(list, 0, list.size(), sorted)
			undo.add_do_method(_done.bind(true))
			undo.add_undo_method(_done.bind(true))
			undo.commit_action()
		_: return false
	return true
