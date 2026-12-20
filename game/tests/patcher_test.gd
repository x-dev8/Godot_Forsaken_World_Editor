extends SceneTree

# ====================================================
# Test des Patchers (game/patcher/, Export/client_patcher.gd) ohne Fenster:
#   godot --headless --path <Projekt> -s res://game/tests/patcher_test.gd
# Skin des Original-Patchers aus den Spieldaten (Einstellung data_root): Fenster, Stile, Felder der Farbkarten (START,
# Patch-Notes-Fläche, Regler, die freie Zeile für "OpenGL"), Auflösungsliste, Klang, Schrift; Vorschläge von "Optimieren"
# (Laptop -> OpenGL ohne Schatten, Ryzen -> Vulkan weit), Stufen-Umrechnung, Patch Notes aus README.md; Bau des Pakets mit
# eigenem Projektnamen in einen Test-Ordner (Dateien, project.godot darin, Verweis auf das Programm).
# Das Fenster selbst prüft der Prüflauf des Patchers (patcher.gd, -- --patcher_probe=<Ordner>).
# Ende: "PATCHER-TEST OK" (Exit 0) oder "PATCHER-TEST FEHLER" (Exit 1).
# ====================================================

const PatcherSkin = preload("../patcher/patcher_skin.gd")
const Patcher = preload("../patcher/patcher.gd")
const PatchNotes = preload("../patcher/patch_notes.gd")
const Builder = preload("res://addons/PWE-Manager/Export/client_patcher.gd")
const Settings = preload("../common/settings.gd")

var _ok = 0
var _fail = 0


func _initialize() -> void:
	_run.call_deferred()

func _check(text: String, ok: bool) -> void:
	if ok:
		_ok += 1
		print("ok      ", text)
	else:
		_fail += 1
		print("FEHLER  ", text)

func _run() -> void:
	var root = PatcherSkin.find_root([Settings.new("client").value("data_root")])
	_check("Spieldaten mit skin/mainuni.xml (%s)" % root, root != "")
	if root == "":
		_end()
		return
	var skin = PatcherSkin.new()
	var t0 = Time.get_ticks_msec()
	var err = skin.open(root)
	_check("Skin gelesen: %s, Fenster %s, Stile %d" % [err if err != "" else "ok", str(skin.windows.keys()), skin.styles.size()],
		err == "" and skin.windows.has("MainWindow") and skin.windows.has("SystemSetting") and skin.styles.size() >= 10)
	var main_map = PatcherSkin.images(skin.windows["MainWindow"]).get("MapImage", "")
	var video_map = PatcherSkin.images(skin.windows["SystemSetting"]).get("MapImage", "")
	var rects = skin.map_rects(main_map)
	var ms = Time.get_ticks_msec() - t0
	var play = rects.get(PatcherSkin.color_key("128,0,0"), Rect2i())
	var browser = rects.get(PatcherSkin.color_key("255,0,0"), Rect2i())
	_check("Farbkarte Hauptfenster: START %s, Patch-Notes-Fläche %s (%d Farben, %d ms)" % [play, browser, rects.size(), ms],
		play == Rect2i(1002, 508, 116, 116) and browser == Rect2i(411, 276, 584, 271))
	var missing = []
	for w in ["MainWindow", "SystemSetting"]:
		var map = PatcherSkin.images(skin.windows[w]).get("MapImage", "")
		for e in PatcherSkin.controls(skin.windows[w]):
			if not e["attrs"].has("ComboBox") and skin.rect_in(map, e).size == Vector2i.ZERO:
				missing.append(e["attrs"].get("Name", ""))
	_check("jedes Element hat ein Feld in seiner Farbkarte (fehlend: %s)" % str(missing), missing.is_empty())
	var vr = skin.map_rects(video_map)
	var gl_box = Patcher.gl_box_rect(vr) if vr.has(PatcherSkin.color_key(Patcher.GL_BOX_COLOR)) else Rect2i()
	var gl_text = vr.get(PatcherSkin.color_key(Patcher.GL_TEXT_COLOR), Rect2i())
	var sun = vr.get(PatcherSkin.color_key("175,0,0"), Rect2i())
	_check("freie Zeile für das Häkchen OpenGL unter \"Reflexionen\": Häkchen %s, Text %s (Reflexionen %s)" % [gl_box, gl_text, sun],
		gl_box.size == Vector2i(20, 20) and gl_box.position.x == sun.position.x and gl_box.position.y > sun.position.y
		and gl_text.size.x >= 60)
	var res = skin.resolutions()
	_check("Auflösungen des Originals: %s" % str(res), res.size() >= 5 and res[0] == "640x480")
	_check("Klick-Klang und Schrift", skin.sound("skin/sounds/click.wav") != null and skin.font() is FontFile)
	var slider = {}
	for e in PatcherSkin.controls(skin.windows["SystemSetting"]):
		if e["tag"] == "SkinSlider":
			slider[e["attrs"]["Name"]] = int(e["attrs"].get("Max", "0"))
	_check("Regler wie das Original: Entfernung 0 - %d, Schatten 0 - %d (Stufen %s / %s)" % [slider.get("SightSelect", -1),
		slider.get("ShadowSelect", -1), str(Patcher.SIGHT_STEPS), str(Patcher.SHADOW_STEPS)],
		slider.get("SightSelect", -1) == Patcher.SIGHT_STEPS.size() - 1 and slider.get("ShadowSelect", -1) == Patcher.SHADOW_STEPS.size() - 1)

	# Optimieren: Test-Laptop (i3, 4 Threads, 3,8 GB, GeForce 820M) und Ryzen AI Max+ 395 (32 Threads, 48 GB)
	var lap = Patcher.suggestion(4, int(3.8 * 1073741824.0), "GeForce 820M/PCIe/SSE2", false)
	var ryz = Patcher.suggestion(32, 48 * 1073741824, "Radeon 8060S Graphics", false)
	var failed = Patcher.suggestion(32, 48 * 1073741824, "Radeon 8060S Graphics", true)
	_check("Optimieren: Laptop %s, Ryzen %s, Ryzen nach gescheitertem Vulkan OpenGL %s" % [lap, ryz, failed[Patcher.GL_BOX]],
		lap[Patcher.GL_BOX] and lap["SightSelect"] == 0 and lap["ShadowSelect"] == 0 and not lap["SunFlareSelect"]
		and not ryz[Patcher.GL_BOX] and ryz["SightSelect"] == 2 and ryz["ShadowSelect"] == 2 and failed[Patcher.GL_BOX])
	_check("Stufen-Umrechnung: Sicht 3 -> %d, 10 -> %d, 4 -> %d; Schatten 4 -> %d, 1 -> %d" % [Patcher.nearest(Patcher.SIGHT_STEPS, 3),
		Patcher.nearest(Patcher.SIGHT_STEPS, 10), Patcher.nearest(Patcher.SIGHT_STEPS, 4), Patcher.nearest(Patcher.SHADOW_STEPS, 4),
		Patcher.nearest(Patcher.SHADOW_STEPS, 1)],
		Patcher.nearest(Patcher.SIGHT_STEPS, 3) == 1 and Patcher.nearest(Patcher.SIGHT_STEPS, 10) == 3
		and Patcher.nearest(Patcher.SIGHT_STEPS, 4) == 1 and Patcher.nearest(Patcher.SHADOW_STEPS, 4) == 2)

	# Grafik-Vorbereitung (S15): wann nötig, Befehlszeile
	var want = {"renderer": "opengl", "version": "2026-12-20", "adapter": "GeForce 820M/PCIe/SSE2", "api": "4.6.0 NVIDIA 390.157",
		"schatten": false}
	var done = {"renderer": "opengl", "version": "2026-12-20", "adapter": "GeForce 820M/PCIe/SSE2", "api": "4.6.0 NVIDIA 390.157",
		"fertig": true, "komplett": true, "schatten_zuerst": false}
	var half = done.duplicate()
	half["komplett"] = false
	var other_shadow = want.duplicate()
	other_shadow["schatten"] = true
	var new_version = want.duplicate()
	new_version["version"] = "2026-12-24"
	var new_driver = want.duplicate()
	new_driver["api"] = "4.6.0 NVIDIA 390.160"
	var vulkan = want.duplicate()
	vulkan["renderer"] = "vulkan"
	var cases = [[{}, want, "ganz"], [done, want, ""], [half, want, "rest"], [half, other_shadow, "ganz"], [done, other_shadow, ""],
		[done, new_version, "ganz"], [done, new_driver, "ganz"], [{}, vulkan, ""]]
	var bad = cases.filter(func(c): return Patcher.prep_needed(c[0], c[1]) != c[2])
	_check("Grafik-Vorbereitung nötig: ohne Stempel / fertig / nur Phase 1 / andere Schatten-Lage / neue Version / neuer Treiber / Vulkan (falsch: %d)" % bad.size(),
		bad.is_empty())
	var pa = Patcher.prep_args("", "/tmp/x", "2026-12-20", Vector2i(100, 200))
	var cut = pa.find("--")
	_check("Befehl der Vorbereitung: %s" % " ".join(pa), cut > 0 and "gl_compatibility" in pa.slice(0, cut) and "--windowed" in pa
		and pa.slice(0, cut).has("100,200") and "--vorbereiten=/tmp/x/grafik_vorbereitung_stand.json" in pa
		and "--vorbereiten_ordner=/tmp/x" in pa and "--vorbereiten_version=2026-12-20" in pa and not "--path" in pa)
	var pd = Patcher.prep_args("/home/p", "/tmp/x", "v", Vector2i.ZERO)
	_check("Befehl der Vorbereitung in der Entwicklung: Projekt vor \"--\"", pd.find("--path") >= 0 and pd.find("--path") < pd.find("--")
		and pd[pd.find("--path") + 1] == "/home/p")

	var md = "# T\n\n## Patch Notes\n\n<details>\n<summary><b>2026-12-16</b> – faster [loading]</summary>\n\n**Loading**\n- One `x` and\n  more **bold** [link](http://a)\n\n</details>\n\n## Next\nnot this"
	var bb = PatchNotes.to_bbcode(md)
	_check("Patch Notes: Datum, Titel, Zwischenüberschrift, Punkt mit Fortsetzung, ohne folgenden Abschnitt",
		bb.contains("2026-12-16") and bb.contains("faster [lb]loading]") and bb.contains("[b][color=%s]Loading" % PatchNotes.HEAD_COLOR)
		and bb.contains("• One [color=%s]x[/color] and more [b]bold[/b] link" % PatchNotes.CODE_COLOR) and not bb.contains("not this"))
	if FileAccess.file_exists("res://README.md"):
		var real = PatchNotes.from_file("res://README.md")
		_check("Patch Notes aus README.md: %d Zeichen" % real.length(), real.length() > 1000)

	# Paket bauen (eigener Projektname, Test-Ordner)
	var out = OS.get_user_data_dir().path_join("patcher_test")
	DirAccess.make_dir_recursive_absolute(out)
	var fake = out.path_join(Builder.CLIENT_BINARY)
	var f = FileAccess.open(fake, FileAccess.WRITE)
	f.store_string("#!/bin/sh\n")
	f.close()
	var r = Builder.build(out, root, "patcher_test")
	var pck = out.path_join(Builder.PCK)
	var ok_pack = not r.has("error") and FileAccess.file_exists(pck) and FileAccess.file_exists(out.path_join(Builder.BINARY))
	# eingehängt ohne Ersetzen: nur die neuen Pfade (res://patcher_daten) sind sichtbar; project.godot aus dem Arbeitsordner
	var mounted = ok_pack and ProjectSettings.load_resource_pack(pck, false)
	var project = FileAccess.get_file_as_string(Builder.WORK.path_join("project.godot"))
	_check("Paket gebaut: %s" % r.get("text", r.get("error", "")), ok_pack)
	_check("im Paket: Skin, Bilder, Schrift, Version", mounted and FileAccess.file_exists(Builder.DATA.path_join("skin/mainuni.xml"))
		and FileAccess.file_exists(Builder.DATA.path_join("skin/image/main-bg.png")) and FileAccess.file_exists(Builder.DATA.path_join("font/fzxh1jw.ttf"))
		and FileAccess.file_exists(Builder.DATA.path_join("version.txt")))
	_check("project.godot im Paket: Name patcher_test, OpenGL, durchsichtig, ohne Rahmen, Patcher-Szene",
		project.contains("config/name=\"patcher_test\"") and project.contains("gl_compatibility")
		and project.contains("per_pixel_transparency/allowed=true") and project.contains("borderless=true")
		and project.contains("res://game/patcher/patcher.tscn"))
	_end()

func _end() -> void:
	if _fail == 0:
		print("PATCHER-TEST OK (%d Prüfungen)" % _ok)
		quit(0)
	else:
		print("PATCHER-TEST FEHLER: %d von %d Prüfungen" % [_fail, _ok + _fail])
		quit(1)
