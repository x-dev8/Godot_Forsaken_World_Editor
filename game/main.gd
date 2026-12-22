extends Node

# ====================================================
# Einstieg des Spiels, Hauptszene res://game/main.tscn (Knoten "Game"). Die Rolle kommt aus der
# Kommandozeile nach "--" bzw. dem Export:
#   Server   --server oder Export mit "dedicated_server"   -> Net + Server (server/server.gd)
#   Bot      --bot (Test ohne Fenster)                      -> Bot (tests/bot.gd)
#   Rauchtest --smoke (exportiertes Programm, Leiste EXPORT) -> Client wie unten + tests/smoke.gd (betritt die Welt)
#   Vorbereitung --vorbereiten (vom Patcher)                 -> client/shader_prep.gd: zeichnet alle Shader-Varianten einmal,
#            damit OpenGL sie vor dem ersten Spielstart in den Shader-Cache legt (Performance-Fahrplan 4 S15)
#   sonst    Client                                        -> Net + Session + Login im Spielstil
#            (client/login_screen.gd; ohne Spieldaten das einfache Fenster client/client.gd); vorher der Renderer aus den
#            Einstellungen (client/renderer.gd: für die nächsten Starts festhalten, anderer als der laufende -> Neustart), der
#            Vulkan-Wächter (client/vulkan_guard.gd: schwache Grafik oder kein Bild -> OpenGL) und die Klang-Busse (client/audio.gd)
# Statt Autoloads hängen Netz und Sitzung hier, so braucht project.godot keine Einträge.
# Exportiertes Spiel: zuerst die Zusatz-Pakete neben dem Programm (load_data_packs, PWE-Client.daten.pck mit res://ECM_Import).
# ====================================================

const Settings = preload("common/settings.gd")
const Net = preload("common/net.gd")
const Server = preload("server/server.gd")
const Session = preload("client/session.gd")
const Client = preload("client/client.gd")
const LoginScreen = preload("client/login_screen.gd")
const Bot = preload("tests/bot.gd")
const Smoke = preload("tests/smoke.gd")
const Renderer = preload("client/renderer.gd")
const VulkanGuard = preload("client/vulkan_guard.gd")
const MATERIAL_GUARD = "res://addons/PWE-Manager/MAP/angelica_material_guard.gd"
const FW_GFX = "res://addons/PWE-Manager/Runtime/fw_gfx.gd"
const MEMORY_POOLS = 4 # Speicherbereiche der C-Bibliothek (glibc nimmt sonst bis zu 8 je Kern)
const TEXTURE_ARRAY = "res://addons/PWE-Manager/MAP/angelica_texture_array.gd"
const Audio = preload("client/audio.gd")
const ResourceMonitor = preload("client/resource_monitor.gd")
const ShaderPrep = preload("client/shader_prep.gd")

enum Role {CLIENT, SERVER, BOT}


static func role() -> int:
	var args = Settings.user_args()
	if OS.has_feature("dedicated_server") or args.has("server"):
		return Role.SERVER
	if args.has("bot"):
		return Role.BOT
	return Role.CLIENT

func _ready() -> void:
	load_data_packs()
	# Globaler Nebelwert der GFX-Shader (gfx_parser.gd fog_black), bevor eine Map ihre Shader lädt
	if ResourceLoader.exists("res://addons/PWE-Manager/GFX/gfx_parser.gd"):
		load("res://addons/PWE-Manager/GFX/gfx_parser.gd").ensure_fog_global()
	# globale Licht-Werte der Figuren-Shader (Licht-Fahrplan L1)
	if ResourceLoader.exists("res://addons/PWE-Manager/ECM/angelica_model_light.gd"):
		load("res://addons/PWE-Manager/ECM/angelica_model_light.gd").ensure_globals()
	match role():
		Role.SERVER:
			Engine.max_fps = 60 # ohne Fenster sonst Dauerlast
			_add(Net.new(), "Net")
			_add(Server.new(), "Server")
		Role.BOT:
			Engine.max_fps = 60
			_add(Bot.new(), "Bot")
		_:
			if Settings.user_args().has("vorbereiten"):
				_add(ShaderPrep.new(), "Vorbereitung") # ohne Login, Netz, Klang; Renderer kommt vom Patcher (Kommandozeile)
				return
			var cs = Settings.new("client")
			var wanted_renderer = str(cs.value("renderer"))
			if DisplayServer.get_name() != "headless":
				# nächster Start gleich mit dem richtigen Renderer (Performance-Fahrplan 3, L2), unter Vulkan im exportierten Spiel
				# mit Render-Thread, sobald Vulkan hier wirklich läuft (Performance-Fahrplan 4 H1)
				Renderer.remember(wanted_renderer, Renderer.thread_wanted(wanted_renderer, bool(cs.value("render_thread"))))
			if Renderer.switch_at_start(wanted_renderer):
				get_tree().quit() # der neue Start mit dem gewählten Renderer übernimmt
				return
			if _guard_vulkan():
				get_tree().quit() # Vulkan taugt hier nicht: der neue Start mit OpenGL übernimmt
				return
			Renderer.apply_vsync(bool(cs.value("vsync")))
			Renderer.apply_fps_limit(int(cs.value("fps_limit")))
			if not Settings.user_args().has("smoke"):
				Renderer.apply_window(bool(cs.value("windowed")), str(cs.value("resolution"))) # aus dem Patcher
			# nicht je Thread ein eigener Speicherbereich: glibc behielte darin nach jedem Laden mehrere 100 MB (R2)
			if ResourceLoader.exists(FW_GFX):
				load(FW_GFX).limit_memory_pools(MEMORY_POOLS)
			# Gelände-Arrays: Bilder nach dem Aufbau freigeben (angelica_texture_array.gd keep_images, P7 F)
			if ResourceLoader.exists(TEXTURE_ARRAY):
				load(TEXTURE_ARRAY).keep_images = false
			# Schutz vor einem Hänger in Godot beim Freigeben frischer Materialien (angelica_material_guard.gd)
			if ResourceLoader.exists(MATERIAL_GUARD):
				load(MATERIAL_GUARD).of.call_deferred(get_tree())
			_add(Audio.new(), "Klang")
			_add(ResourceMonitor.new(), "Ressourcenmonitor") # an / aus im Einstellungsfenster (Einstellung resmon)
			_add(Net.new(), "Net")
			_add(Session.new(), "Session")
			if LoginScreen.available(Settings.new("client")):
				_add(LoginScreen.new(), "Login")
			else:
				_add(Client.new(), "Client")
			if Settings.user_args().has("smoke"):
				_add(Smoke.new(), "Smoke")

# Vulkan-Wächter (client/vulkan_guard.gd): schwache Grafik -> sofort OpenGL (true: Neustart läuft); sonst wacht er die
# ersten Sekunden über gescheiterte Bildketten
func _guard_vulkan() -> bool:
	var a = Renderer.process_args()
	if not VulkanGuard.wanted(DisplayServer.get_name(), Renderer.current(), a[0], a[1]):
		return false
	var weak = VulkanGuard.weak_device(RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_type())
	if weak != "" and VulkanGuard.fall_back(weak):
		return true
	_add(VulkanGuard.new(), "Vulkan-Waechter")
	return false

# Exportiertes Spiel: Zusatz-Pakete <Programm>.<Teil>.pck neben dem Programm laden (Leiste EXPORT, Schritt Daten-Paket,
# Performance-Fahrplan P4-C: Godots Export packt res://ECM_Import nicht mehr selbst, das ist ~60-mal schneller). Vor allem
# anderen, sonst fehlen Maps, Modelle und Daten.
static func load_data_packs() -> void:
	if not OS.has_feature("template"):
		return
	var exe = OS.get_executable_path()
	var dir = exe.get_base_dir()
	var base = exe.get_file().get_basename() + "."
	var names = Array(DirAccess.get_files_at(dir)).filter(func(f): return f.begins_with(base) and f.ends_with(".pck") and f != base + "pck")
	names.sort()
	for f in names:
		if not ProjectSettings.load_resource_pack(dir.path_join(f)):
			push_error("Paket nicht geladen: " + dir.path_join(f))

func _add(node: Node, node_name: String) -> void:
	node.name = node_name
	add_child(node)
