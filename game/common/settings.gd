extends RefCounted

# ====================================================
# Einstellungen in user://settings.cfg, Abschnitte [client] und [server] (DEFAULTS).
# Werte von der Kommandozeile nach "--" (z.B. --port=29001 --dtls) gehen vor und gelten nur für
# diesen Start; save() schreibt nur, was mit set_value gesetzt wurde.
# ====================================================

const FILE = "user://settings.cfg"
const SIGHT_LEVELS = 11 # Stufen des Reglers Sichtweite: 0 - 4 wie das Original, 5 - 10 weiter (world_screen.gd SIGHT)
const SHADOW_LEVELS = 5 # Stufen des Reglers Schatten: 0 aus, 1 - 4 immer weiter (world_screen.gd SHADOW, Licht-Fahrplan L4)
const FPS_LIMITS = [60, 120, 144, 0] # Stufen des Reglers FPS-Limit, 0 = Aus (client/renderer.gd apply_fps_limit)
const DEFAULTS = {
	"client": {
		"host": "127.0.0.1",
		"port": 29000,
		"language": "Deu", # Deu / Eng / Franz (Ordner der Spieldaten)
		"data_root": "res://Stock-PWE-Client", # Spieldaten (Oberfläche, Modelle)
		"maps_root": "res://ECM_Import/maps", # importierte Maps (Leiste ECM-GFX-MAP): <map>/<map>.tscn
		"account": "",
		"remember": true, # Kontoname merken (Login "Merken")
		"dtls": false,
		"dtls_cert": "", # Zertifikat des Servers (dtls.crt); leer = verschlüsselt, aber ungeprüft
		"ui_skin": 2, # Spiel-Oberfläche: 2 = <2>gameui (neuer), 1 = 1gameui ("Fenster wechseln" im Systemmenü)
		# Einstellungen des Spiels (Systemmenü -> Einstellung, Win_SettingSystem; Bug-Fahrplan B28)
		"renderer": "vulkan", # vulkan (Forward+) / opengl (Kompatibilität), gilt ab dem nächsten Start (client/renderer.gd)
		# Render-Thread unter Vulkan im exportierten Spiel (client/renderer.gd, Performance-Fahrplan 4 H1): Zeichnen auf einem
		# eigenen Kern, gilt ab dem übernächsten Start nach dieser Einstellung (erst muss Vulkan einmal laufen); OpenGL nie
		"render_thread": true,
		"resmon": false, # Ressourcenmonitor oben links: VRAM / RAM / CPU / GPU (client/resource_monitor.gd)
		"vsync": true, # V-Sync: höchstens so viele Bilder je Sekunde wie der Bildschirm zeigt; aus = so viele wie möglich
		"fps_limit": 0, # höchstens so viele Bilder je Sekunde (FPS_LIMITS, Regler unter V-Sync): 60 / 120 / 144, 0 = Aus
		"resmon_detail": false, # Ressourcenmonitor ausführlich (F11): Bildzeiten, Szene, Speicher, Effekte (P7 K)
		"music": true, # "Spielsounds": Hintergrundmusik an
		"sound": true, # "Effekte": Klangeffekte und Umgebungsklang an
		"music_vol": 50, # 0 - 99 wie die Regler des Originals (Standard 50, EC_Configs DefaultUserSettings)
		"sound_vol": 50,
		"env_vol": 50,
		"sight": 3, # Sichtweite 0 - 4 wie der Regler des Originals (Sight, Standard 3), darüber weiter (world_screen.gd SIGHT)
		"shadow": 2, # Echte Schatten der Sonne 0 (aus) - 4 (world_screen.gd SHADOW, Licht-Fahrplan L4)
		"sunflare": true, # Linsenreflex der Sonne (Chk_Sunflare, client/lens_flare.gd; im Original Standard an)
		# Fenster des Spiels beim Start (Patcher, Grafikfenster "System" wie das Original: "Im Fenster", "Auflösung";
		# client/renderer.gd apply_window): windowed false = Vollbild; resolution "BxH", leer = "Anpassen" (nicht vorgeben)
		"windowed": true,
		"resolution": "",
		"ui_scale": 100, # Größe der Oberfläche in Prozent (50 - 150) zum Maßstab aus der Fenstergröße (GUI-Fahrplan G5)
		"equip_compare": true, # Ausrüstungsvergleich im Tooltip (Chk_EquipCompare, bShowEquipCompare; GUI-Fahrplan G10)
		"chat_size": Vector2.ZERO, # Größe von Win_ChatInfo / Win_ChatInfo2 (Griff Img_ZoomIn; 0 = wie im XML; GUI-Fahrplan G8)
		"chat2_size": Vector2.ZERO,
		"quickbar_lock": false, # Schloss der Schnellleisten (Chk_Lock, bLockQuickBar): nichts herausziehen, nichts überschreiben
	},
	"server": {
		"port": 29000,
		"bind": "*",
		"max_clients": 64,
		"dir": "user://server", # Log, Status, Stopp-Datei, DTLS-Schlüssel (Tests: eigener Ordner)
		"database": "", # leer = <dir>/game.db
		"maps": "", # Spawns nur dieser Maps laden (z.B. "s9,s10"), leer = alle
		"dtls": false,
		"debug_commands": false, # Testbefehle wie debug_state erlauben (nur Testserver: --debug_commands)
		# s ohne Antwort, bis der Server eine Verbindung aufgibt (ENet-Zeitlimit, höchstens das Doppelte); ein Client, der
		# lädt (Map einhängen, mehrere Sekunden), darf nicht fliegen (Bug-Fahrplan B16; ENet-Vorgabe wären nur 5 s)
		"net_timeout": 30,
		# dasselbe im Ladebildschirm (ab char_enter / Weltwechsel bis world_loaded des Clients; Performance-Fahrplan 4 S2): ein
		# langsamer Rechner hängt beim Laden lange, ohne das Netz abzufragen (Test-Laptop unter OpenGL: Minuten)
		"net_timeout_load": 300,
		# Namen im Tooltip des Gebietsnamens an der Minikarte (MINIMAP_DETAILHINT: Realm, Region - Server; Licht-Fahrplan L3)
		"realm": "1",
		"region": "Lokal",
		"name": "", # leer = Godot-FW-Server
		# Tageszeit der Welt (Licht-Fahrplan L5): leer = nach der Server-Uhr (24-Stunden-Tag wie die Uhr der Minikarte),
		# sonst feste Spielzeit "HH:MM" (z.B. "22:00" für Nacht); Mondlicht-Gebiete bleiben Nacht
		"tageszeit": "",
		# Mondphase am Himmel (Himmel-Fahrplan H3): leer = nach dem echten Mondkalender, sonst fester Tag des Mondzyklus
		# 0 - 29 (0 Neumond, 7 zunehmender Halbmond, 15 Vollmond, 22 abnehmender Halbmond)
		"mondphase": "",
	},
}

# Bildraten-Prüfstand (tests/fps_bench.gd): alle Einstellungs-Objekte lesen und schreiben diese Datei statt FILE - die
# Einstellungen des Spielers bleiben unberührt ("" = FILE)
static var file_override = ""

var section: String
var _path: String
var _cfg = ConfigFile.new()
var _args: Dictionary
var _changed = {} # mit set_value gesetzte Schlüssel (nur sie schreibt save)


func _init(p_section: String, path: String = FILE) -> void:
	section = p_section
	_path = file_override if file_override != "" and path == FILE else path
	_cfg.load(_path)
	_args = user_args()

func value(key: String) -> Variant:
	var def = DEFAULTS[section][key]
	var v = _convert(_args[key], def) if _args.has(key) else _convert(_cfg.get_value(section, key, def), def)
	return data_dir(v) if key == "data_root" else v

# Exportiertes Spiel (Feature "template", Leiste EXPORT): Ordner mit .gdignore wie res://Stock-PWE-Client stecken nicht in
# der .pck - dort liegen sie neben dem Programm (bis der Export alles umwandelt, Performance-Fahrplan P2f)
static func data_dir(path: String) -> String:
	if OS.has_feature("template") and path.begins_with("res://") and not DirAccess.dir_exists_absolute(path):
		return OS.get_executable_path().get_base_dir().path_join(path.trim_prefix("res://"))
	return path

func set_value(key: String, v: Variant) -> void:
	_cfg.set_value(section, key, v)
	_changed[key] = v

# Nur die selbst gesetzten Schlüssel in die Datei, wie sie jetzt ist: mehrere Einstellungs-Objekte (Oberfläche, Login,
# Ressourcenmonitor mit F11) überschreiben so nicht gegenseitig ihre Werte mit einem alten Stand
func save() -> Error:
	DirAccess.make_dir_recursive_absolute(_path.get_base_dir())
	var fresh = ConfigFile.new()
	fresh.load(_path)
	for k in _changed:
		fresh.set_value(section, k, _changed[k])
	return fresh.save(_path)

static func _convert(v: Variant, def: Variant) -> Variant:
	match typeof(def):
		TYPE_BOOL:
			if v is String:
				return v.to_lower() in ["1", "true", "ja", "yes", "on"]
			return bool(v)
		TYPE_INT:
			return v.to_int() if v is String else int(v)
		TYPE_FLOAT:
			return v.to_float() if v is String else float(v)
	return str(v)

# Kommandozeile nach "--" als {Schlüssel: Wert} (--port=29000 -> {"port": "29000"}, --dtls -> {"dtls": "true"})
static func user_args() -> Dictionary:
	var out = {}
	for a in OS.get_cmdline_user_args():
		var s: String = a.trim_prefix("--")
		var eq = s.find("=")
		if eq >= 0:
			out[s.left(eq)] = s.substr(eq + 1)
		else:
			out[s] = "true"
	return out
