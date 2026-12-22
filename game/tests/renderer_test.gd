extends SceneTree

# ====================================================
# Test der Renderer-Wahl beim Start (Performance-Fahrplan 3, L2), ohne Server:
#   godot --headless --path <Projekt> -s res://game/tests/renderer_test.gd
# Vulkan-Wächter (client/vulkan_guard.gd): schwache Geräte (Software-Renderer, Intel Gen7 / hasvk wie die HD 4400 des Laptops)
# gegen taugliche (Radeon, Nvidia, neuere Intel); Fehlermeldung der Bildkette erkannt (Godots swap_chain_resize und der Text);
# wann er wacht (ohne Fenster / OpenGL / Renderer auf der Kommandozeile nicht, eigener Neustart schon); der Knoten im Probelauf
# (dry_run): FAIL_LIMIT - 1 gescheiterte Bildketten -> nichts, eine mehr -> Ausweichen mit Grund, Logger abgemeldet; nach
# WATCH_MS ohne Fehler -> hört auf. Renderer.remember: Datei user://renderer_override.cfg für OpenGL geschrieben, für Vulkan
# gelöscht, und project.godot zeigt mit application/config/project_settings_override auf genau diese Datei. Render-Thread
# (Performance-Fahrplan 4 H1): Vulkan mit Thread schreibt nur den Schlüssel mit Merkmal "template", OpenGL nie; Neustart mit
# OpenGL bekommt --render-thread safe; hier (kein exportiertes Spiel) will thread_wanted ihn nicht, das Zeichnen bleibt im
# Hauptthread.
# Effekt-Vorrat (client/fx_store.gd memory_ok): Laptop (4 GB, 2,7 GB frei) aus, großer Rechner an, unbekannt an.
# Das echte Ausweichen (Einstellung, Neustart mit OpenGL) prüft ein Lauf mit Fenster und --test_swapchain_fail.
# Ende: "GRAFIK-TEST OK" (Exit 0) oder "GRAFIK-TEST FEHLER" (Exit 1).
# ====================================================

const VulkanGuard = preload("../client/vulkan_guard.gd")
const Renderer = preload("../client/renderer.gd")
const FxStore = preload("../client/fx_store.gd")
const GB = 1073741824

var checks = 0
var failures = 0


func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_devices()
	_errors()
	_wanted()
	await _node()
	_remember()
	_memory()
	print("GRAFIK-TEST %s (%d Prüfungen)" % ["OK" if failures == 0 else "FEHLER", checks])
	quit(0 if failures == 0 else 1)

func _devices() -> void:
	var cpu = RenderingDevice.DEVICE_TYPE_CPU
	var integrated = RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
	var discrete = RenderingDevice.DEVICE_TYPE_DISCRETE_GPU
	var weak = [["Intel(R) HD Graphics 4400 (HSW GT2)", integrated], ["Intel(R) HD Graphics 4000 (IVB GT2)", integrated],
		["Intel(R) HD Graphics (BYT)", integrated], ["llvmpipe (LLVM 15.0.7, 256 bits)", cpu], ["Irgendein Gerät", cpu]]
	var fine = [["Radeon 8060S Graphics (RADV GFX1151)", integrated], ["AMD Radeon RX 6600 XT (RADV NAVI23)", discrete],
		["NVIDIA GeForce GTX 1060 6GB", discrete], ["Intel(R) UHD Graphics 620 (KBL GT2)", integrated],
		["Intel(R) HD Graphics 5500 (BDW GT2)", integrated]]
	var bad = []
	for d in weak:
		if VulkanGuard.weak_device(d[0], d[1]) == "":
			bad.append(d[0])
	for d in fine:
		if VulkanGuard.weak_device(d[0], d[1]) != "":
			bad.append(d[0])
	_check("Geräte: %d schwache erkannt (Laptop: %s), %d taugliche bleiben bei Vulkan; falsch: %s" % [weak.size(),
		VulkanGuard.weak_device(weak[0][0], weak[0][1]), fine.size(), str(bad)], bad.is_empty())

func _errors() -> void:
	var real = VulkanGuard.is_swapchain_error("swap_chain_resize", "drivers/vulkan/rendering_device_driver_vulkan.cpp",
		"Couldn't create Vulkan swapchain (VkResult error -3).")
	var text = VulkanGuard.is_swapchain_error("push_error", "Couldn't create Vulkan swapchain (VkResult error -3).", "")
	var other = VulkanGuard.is_swapchain_error("load", "Can't open dynamic library", "GLIBC_2.38 not found")
	_check("Bildketten-Fehler: aus swap_chain_resize %s, am Text %s, anderer Fehler nicht %s" % [str(real), str(text), str(not other)],
		real and text and not other)

func _wanted() -> void:
	var none = PackedStringArray()
	var explicit = PackedStringArray(["--rendering-driver", "vulkan"])
	var switched = PackedStringArray([Renderer.SWITCHED])
	var cases = [VulkanGuard.wanted("x11", "vulkan", none, none), VulkanGuard.wanted("headless", "vulkan", none, none),
		VulkanGuard.wanted("x11", "opengl", none, none), VulkanGuard.wanted("x11", "vulkan", explicit, none),
		VulkanGuard.wanted("x11", "vulkan", explicit, switched), VulkanGuard.wanted("wayland", "vulkan", none, none)]
	_check("Wächter an: Vorgabe-Start %s, ohne Fenster %s, OpenGL %s, Kommandozeile %s, eigener Neustart %s, Wayland %s" % cases.map(str),
		cases == [true, false, false, false, true, true])

func _node() -> void:
	var g = VulkanGuard.new()
	g.dry_run = true
	root.add_child(g)
	await process_frame
	for i in VulkanGuard.FAIL_LIMIT - 1:
		g.inject_failure()
	await process_frame
	await process_frame
	var quiet = g.reason == "" and g.failures() == VulkanGuard.FAIL_LIMIT - 1
	g.inject_failure()
	await process_frame
	await process_frame
	var fell = g.reason != "" and g._logger == null and not g.is_processing()
	var why = g.reason
	g.queue_free()
	var h = VulkanGuard.new()
	h.dry_run = true
	root.add_child(h)
	await process_frame
	h._t0 -= VulkanGuard.WATCH_MS + 1000
	await process_frame
	await process_frame
	var ended = h.reason == "" and h._logger == null and not h.is_processing()
	h.queue_free()
	_check("Wächter-Knoten: %d Fehler -> ruhig %s; %d -> ausweichen %s ('%s'); nach %d ms ohne Fehler Schluss %s" % [
		VulkanGuard.FAIL_LIMIT - 1, str(quiet), VulkanGuard.FAIL_LIMIT, str(fell), why, VulkanGuard.WATCH_MS, str(ended)],
		quiet and fell and ended)

func _remember() -> void:
	var backup = FileAccess.get_file_as_bytes(Renderer.OVERRIDE) if FileAccess.file_exists(Renderer.OVERRIDE) else null
	Renderer.remember("opengl")
	var cfg = ConfigFile.new()
	var written = cfg.load(Renderer.OVERRIDE) == OK and cfg.get_value("rendering", "renderer/rendering_method", "") == "gl_compatibility"
	var gl = Renderer.remembered()
	Renderer.remember("vulkan")
	var gone = not FileAccess.file_exists(Renderer.OVERRIDE)
	var vk = Renderer.remembered()
	if backup != null:
		var f = FileAccess.open(Renderer.OVERRIDE, FileAccess.WRITE)
		f.store_buffer(backup)
	var setting = str(ProjectSettings.get_setting("application/config/project_settings_override", ""))
	_check("Renderer merken: OpenGL -> Datei %s (%s), Vulkan -> gelöscht %s (%s); project.godot liest '%s'" % [str(written), gl,
		str(gone), vk, setting], written and gl == "opengl" and gone and vk == "vulkan" and setting == Renderer.OVERRIDE)
	# Render-Thread (H1)
	backup = FileAccess.get_file_as_bytes(Renderer.OVERRIDE) if FileAccess.file_exists(Renderer.OVERRIDE) else null
	Renderer.remember("vulkan", true)
	cfg = ConfigFile.new()
	var th_ok = cfg.load(Renderer.OVERRIDE) == OK and cfg.get_section_keys("rendering") == PackedStringArray([Renderer.THREAD_KEY]) \
		and int(cfg.get_value("rendering", Renderer.THREAD_KEY)) == 2 and Renderer.remembered() == "vulkan"
	# Patcher-OK (OpenGL, kann Vulkan nicht prüfen): festgehaltenen Thread behalten, nicht neu anlegen, nicht mit OpenGL
	var kept = Renderer.kept_thread("vulkan", true) and not Renderer.kept_thread("vulkan", false) \
		and not Renderer.kept_thread("opengl", true)
	Renderer.remember("vulkan", Renderer.kept_thread("vulkan", true))
	th_ok = th_ok and kept and Renderer.thread_remembered()
	Renderer.remember("opengl", true)
	cfg = ConfigFile.new()
	var gl_safe = cfg.load(Renderer.OVERRIDE) == OK and not cfg.has_section_key("rendering", Renderer.THREAD_KEY) \
		and Renderer.remembered() == "opengl"
	Renderer.remember("vulkan", false)
	var th_gone = not FileAccess.file_exists(Renderer.OVERRIDE)
	if backup != null:
		var f2 = FileAccess.open(Renderer.OVERRIDE, FileAccess.WRITE)
		f2.store_buffer(backup)
	var args = Renderer.restart_args("opengl", PackedStringArray(["--render-thread", "separate", "--path", "/p"]), PackedStringArray())
	var vk_args = Renderer.restart_args("vulkan", PackedStringArray(["--render-thread", "separate"]), PackedStringArray())
	var wanted_here = Renderer.thread_wanted("vulkan", true)
	_check("Render-Thread merken: Vulkan + Thread -> nur %s = 2 %s, OpenGL + Thread -> ohne %s, Vulkan ohne -> gelöscht %s; Neustart OpenGL '%s', Vulkan '%s'; hier gewollt %s, an %s" % [
		Renderer.THREAD_KEY, str(th_ok), str(gl_safe), str(th_gone), " ".join(args), " ".join(vk_args), str(wanted_here),
		str(Renderer.render_thread_on())], th_ok and gl_safe and th_gone
		and args == PackedStringArray(["--path", "/p", "--rendering-method", "gl_compatibility", "--rendering-driver", "opengl3",
			"--render-thread", "safe", "--", Renderer.SWITCHED])
		and not "--render-thread" in vk_args and not wanted_here and not Renderer.render_thread_on())

func _memory() -> void:
	var laptop = FxStore.memory_ok({"physical": 3909832 * 1024, "available": 2743164 * 1024})
	var big = FxStore.memory_ok({"physical": 32 * GB, "available": 20 * GB})
	var busy = FxStore.memory_ok({"physical": 16 * GB, "available": 2 * GB})
	var unknown = FxStore.memory_ok({"physical": -1, "available": -1})
	_check("Effekt-Vorrat: Laptop 4 GB aus %s, 32 GB an %s, 16 GB mit 2 GB frei aus %s, unbekannt an %s" % [str(not laptop), str(big),
		str(not busy), str(unknown)], not laptop and big and not busy and unknown)
	# (zwei Lesungen nacheinander: bis 256 MB Unterschied unter Last)
	# verfügbar wie Linux MemAvailable (samt Datei-Zwischenspeicher), nicht Godots MemFree + SwapFree
	var mi = FxStore.memory_info()
	var godot = int(OS.get_memory_info().get("available", -1))
	var linux = FileAccess.file_exists("/proc/meminfo")
	_check("Effekt-Vorrat: verfügbarer Speicher %d MB (Godot meldet %d MB, Linux %s)" % [int(mi.get("available", -1)) / 1048576,
		godot / 1048576, str(linux)], not linux
		or absi(int(mi.get("available", -1)) - FxStore._meminfo_kb("MemAvailable:") * 1024) < 256 * 1048576)

func _check(what: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("GRAFIK-TEST: ", "ok      " if ok else "FEHLER  ", what)
