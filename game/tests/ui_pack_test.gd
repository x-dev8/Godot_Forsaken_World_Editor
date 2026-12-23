extends SceneTree

# ====================================================
# Test der Dialog-Muster (client/ui/aui_manager.gd _packs, Performance-Fahrplan 4 S7):
#   godot --headless --path <Projekt> -s res://game/tests/ui_pack_test.gd
# Jeder Dialog des HUD und der Anmeldung, in beiden Oberflächen (Skins): frisch gebaut (angelica_ui_builder.gd) gegen zweimal aus
# dem Muster - Knoten, Klassen, Skripte, alle gespeicherten Eigenschaften, Skript-Werte, Metadaten, Bilder (dieselben), Rahmen,
# Knopf-Gruppen (gleich verteilt, aber je Dialog eigene). Dazu warm_dialogs: danach baut das HUD nichts mehr selbst.
# Ende: "UI-MUSTER-TEST OK" (Exit 0) oder "UI-MUSTER-TEST FEHLER" (Exit 1).
# ====================================================

const AuiManager = preload("../client/ui/aui_manager.gd")
const Hud = preload("../client/hud.gd")
const Settings = preload("../common/settings.gd")
const LANGUAGE = "Deu"

var checks = 0
var failed = 0


func _initialize() -> void:
	_run()

func _check(what: String, ok: bool) -> void:
	checks += 1
	failed += 0 if ok else 1
	print("UI-MUSTER-TEST: %s  %s" % ["ok    " if ok else "FEHLER", what])

func _run() -> void:
	await process_frame
	var root_dir = Settings.data_dir("res://Stock-PWE-Client")
	var m = AuiManager.new()
	root.add_child(m)
	var err = m.setup(root_dir, LANGUAGE)
	if err != "":
		print("UI-MUSTER-TEST FEHLER: " + err)
		quit(1)
		return
	for skin in [1, 2]:
		var h = Hud.new()
		h.aui = m
		h.skin = skin
		m.load_layout("%dgameui" % skin)
		var files = Hud._dialog_shorts().map(func(s): return h._dialog_file(s)) + (["Login.xml", "LoginControl.xml"] if skin == 1 else [])
		var nodes = 0
		var values = 0
		var diffs = []
		var groups = 0
		var found = 0
		for f in files:
			var d = m.ui.read_dialog(f)
			if d.is_empty():
				continue
			found += 1
			var fresh: Control = m.builder.build_dialog(d)
			m._content(f).free() # legt das Muster an
			var a: Control = m._content(f)
			var b: Control = m._content(f)
			for other in [a, b]:
				var r = _compare(fresh, other, f)
				nodes += r[0]
				values += r[1]
				diffs.append_array(r[2])
			var ga = _groups(a)
			groups += ga.size()
			if ga.size() != _groups(fresh).size() or ga.any(func(g): return g in _groups(b)):
				diffs.append(f + ": Knopf-Gruppen")
			for c in [fresh, a, b]:
				c.free()
		_check("Oberfläche %d: %d Dialoge, %d Knoten, %d Werte, %d Knopf-Gruppen gleich; Unterschiede %d %s" % [skin, found, nodes, values,
			groups, diffs.size(), str(diffs.slice(0, 6))], found > 40 and nodes > 5000 and diffs.is_empty())
		h.free()
	# Vorrat: ein leerer Bestand, dann warm_dialogs - das HUD findet alles vor
	AuiManager._packs.clear()
	await Hud.warm_dialogs(self, root_dir, LANGUAGE, 2, func(): return true)
	var before = AuiManager._packs.size()
	var hud = Hud.new()
	root.add_child(hud)
	var t0 = Time.get_ticks_usec()
	var herr = hud.setup(root_dir, LANGUAGE, 2, "s9", 9)
	var ms = (Time.get_ticks_usec() - t0) / 1000
	_check("Vorrat: %d Muster, HUD '%s' in %d ms, danach %d Muster" % [before, herr, ms, AuiManager._packs.size()],
		before > 40 and herr == "" and AuiManager._packs.size() == before)
	hud.free()
	# Abbruch mittendrin: der Rest entsteht beim Betreten
	AuiManager._packs.clear()
	var left = [5]
	await Hud.warm_dialogs(self, root_dir, LANGUAGE, 2, func():
		left[0] -= 1
		return left[0] >= 0)
	_check("Abbruch: %d Muster" % AuiManager._packs.size(), AuiManager._packs.size() == 5)
	m.free()
	AuiManager._packs.clear()
	print("UI-MUSTER-TEST OK (%d Prüfungen)" % checks if failed == 0 else "UI-MUSTER-TEST FEHLER: %d von %d Prüfungen" % [failed, checks])
	quit(0 if failed == 0 else 1)

func _groups(n: Node) -> Array:
	var out = []
	for c in n.find_children("*", "BaseButton", true, false):
		if c.button_group != null and not c.button_group in out:
			out.append(c.button_group)
	return out

# -> [Knoten, Werte, Unterschiede]
func _compare(a: Node, b: Node, path: String) -> Array:
	var out = [1, 0, []]
	if a.get_class() != b.get_class() or a.name != b.name or a.get_script() != b.get_script() or a.get_child_count() != b.get_child_count():
		out[2].append("%s: %s / %s" % [path, a, b])
		return out
	for p in a.get_property_list():
		var name: String = p["name"]
		if not p["usage"] & (PROPERTY_USAGE_STORAGE | PROPERTY_USAGE_SCRIPT_VARIABLE) or name in ["owner", "multiplayer", "script"]:
			continue
		out[1] += 1
		if not _same(a.get(name), b.get(name), 0):
			out[2].append("%s.%s: %s / %s" % [path, name, str(a.get(name)).left(40), str(b.get(name)).left(40)])
	for k in a.get_meta_list():
		if not b.has_meta(k) or not _same(a.get_meta(k), b.get_meta(k), 0):
			out[2].append("%s Meta %s" % [path, k])
	if a is Tree:
		return out # nur Godots eigener Timer mit laufendem Namen (die Anzahl ist oben verglichen)
	for i in a.get_child_count():
		var r = _compare(a.get_child(i), b.get_child(i), path + "/" + a.get_child(i).name)
		out[0] += r[0]
		out[1] += r[1]
		out[2].append_array(r[2])
	return out

func _same(x, y, depth: int) -> bool:
	if x is Resource and y is Resource:
		if x == y:
			return true
		if x.get_class() != y.get_class() or depth > 3:
			return x.get_class() == y.get_class()
		for p in x.get_property_list():
			if p["usage"] & PROPERTY_USAGE_STORAGE and not p["name"] in ["resource_local_to_scene", "resource_path", "resource_name", "resource_scene_unique_id", "script"]:
				if not _same(x.get(p["name"]), y.get(p["name"]), depth + 1):
					return false
		return true
	return typeof(x) == typeof(y) and x == y
