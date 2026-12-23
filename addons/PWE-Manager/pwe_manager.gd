@tool
extends EditorPlugin

# ====================================================
# PWE-Manager (früher gfx_importer). Ordner:
#   GFX/     .gfx lesen und schreiben (gfx_parser.gd), ihre Texturen, Modelle und Klänge (gfx_sources.gd)
#   GFX-Player/ Leiste GFX-Player: .gfx abspielen, ansehen und bearbeiten, gespielt von der nativen Laufzeit (Runtime/)
#   ECM/     Modelle (.ecm / .smd / .ski), Import-Leiste ECM-GFX-MAP, Spielfiguren (angelica_player.gd)
#   MAP/     Maps: Terrain, Gebäude, Wasser, Licht, Objekte (angelica_terrain.gd, angelica_world.gd)
#   UI-XML/  Oberfläche des Spiels (AUI-XML) lesen und bauen, Leiste XML
#   Server/  Server-Daten (Spawns, Höhen, Kollision, Vorlagen) und Leiste SERVER
#   Abgleich/ Leiste ABGLEICH: passen Server- und Client-Daten zusammen (Match in %)
#   Export/  Leiste EXPORT: Client / Server je Plattform exportieren (Client für Linux: alle Maps umwandeln + Godot-Export)
#   Data/    gemeinsame Leser: Dateien / GBK, .pck-Pakete (angelica_pck.gd, angelica_vfs.gd: die
#            Spieldaten werden direkt aus den Original-Paketen gelesen), elements.data, tasks.data
#   Docs/    Fahrplan, Todo-Listen;  tools/  Erzeuger der Beschreibungen (Python / GDScript)
# Leiste "ECM-GFX-MAP" unten im Editor: alle .ecm, .gfx und Maps der Spieldaten; Modelle und Maps als Szene (ecm_gfx_panel.gd).
# Leiste "GFX-Player" rechts: eine .gfx abspielen, ansehen, bearbeiten und in die Szene einfügen (GFX-Player/); Doppelklick
# oder "Öffnen" in ECM-GFX-MAP öffnet sie dort. Die Effekte als Knoten ("GFX Ausführen", Import einer .gfx als Szene,
# create_id_*.gd) gibt es seit K5 (2026-12-23) nicht mehr: letzter Stand damit = Git-Marke "letzter-mit-knotenweg".
# Leiste "XML" unten: Dialoge der Oberfläche je Sprache, Klick öffnet sie in 2D (aui_xml_panel.gd).
# Leiste "SERVER" unten: Godot-FW-Server starten / stoppen, Log, Test-Client, Spawns in die offene
# Map (Server/server_panel.gd; Spawn-Daten und Server in Server/).
# ====================================================

const Parser = preload("GFX/gfx_parser.gd")
const EcmPanel = preload("ECM/ecm_gfx_panel.gd")
const PlayerDock = preload("GFX-Player/gfx_player_dock.gd")
const XmlPanel = preload("UI-XML/aui_xml_panel.gd")
const ServerPanel = preload("Server/server_panel.gd")
const CheckPanel = preload("Abgleich/check_panel.gd")
const ExportPanel = preload("Export/export_panel.gd")
const Sources = preload("GFX/gfx_sources.gd")
const GfxEditor = preload("Runtime/fw_gfx_editor.gd") # Effekte der Szenen im 3D-Fenster (K1)
const VFS = preload("Data/angelica_vfs.gd")

var _ecm_panel: EditorDock = null
var _player_dock: EditorDock = null
var _xml_panel: EditorDock = null
var _server_panel: EditorDock = null
var _check_panel: EditorDock = null
var _export_panel: EditorDock = null

func _enter_tree():
	preload("GFX/gfx_parser.gd").ensure_fog_global() # globaler Nebelwert der GFX-Shader (fog_black)
	preload("ECM/angelica_model_light.gd").ensure_globals() # globale Licht-Werte der Figuren-Shader (Licht-Fahrplan L1)
	_ecm_panel = EcmPanel.new()
	add_dock(_ecm_panel)
	_player_dock = PlayerDock.new()
	_player_dock.undo = get_undo_redo()
	_player_dock.gfx_list = _ecm_panel.gfx_files
	add_dock(_player_dock)
	_ecm_panel.gfx_opened.connect(_player_dock.open_file)
	_xml_panel = XmlPanel.new()
	add_dock(_xml_panel)
	_server_panel = ServerPanel.new()
	add_dock(_server_panel)
	_check_panel = CheckPanel.new()
	add_dock(_check_panel)
	_export_panel = ExportPanel.new()
	add_dock(_export_panel)

# Beim Beenden fragt der Editor nach GFX mit nicht gespeicherten Änderungen (GFX-Player, K3). _save_external_data kommt auch bei
# jedem Speichern einer Szene: nur nach dieser Frage schreibt es die GFX mit
const ASKED_MS = 60000
var _asked = -ASKED_MS

func _get_unsaved_status(for_scene: String) -> String:
	if for_scene != "" or _player_dock == null:
		return ""
	var docs = _player_dock.unsaved_docs()
	_asked = Time.get_ticks_msec() if not docs.is_empty() else -ASKED_MS
	if docs.is_empty():
		return ""
	var ask = "GFX-Player: %s vor dem Beenden speichern?" % ", ".join(docs.map(func(d): return d.path.get_file()))
	var other = docs.filter(func(d): return d.changed_outside())
	if not other.is_empty():
		ask += "\n\nAchtung, inzwischen an anderer Stelle geändert und dabei überschrieben: %s" % ", ".join(other.map(func(d): return d.file))
	return ask

func _save_external_data() -> void:
	if _player_dock != null and Time.get_ticks_msec() - _asked < ASKED_MS:
		_asked = -ASKED_MS
		for err in _player_dock.save_all():
			push_error("[GFX-Player] " + err)

func _exit_tree():
	if _ecm_panel != null:
		remove_dock(_ecm_panel)
		_ecm_panel.queue_free()
		_ecm_panel = null
	if _player_dock != null:
		_player_dock.shut_down()
		remove_dock(_player_dock)
		_player_dock.queue_free()
		_player_dock = null
	if _xml_panel != null:
		remove_dock(_xml_panel)
		_xml_panel.queue_free()
		_xml_panel = null
	if _check_panel != null:
		remove_dock(_check_panel)
		_check_panel.queue_free()
		_check_panel = null
	if _export_panel != null:
		remove_dock(_export_panel)
		_export_panel.queue_free()
		_export_panel = null
	if _server_panel != null:
		remove_dock(_server_panel)
		_server_panel.queue_free()
		_server_panel = null
	GfxEditor.release() # Effekt-Manager des 3D-Fensters
	Parser.release_decoder()
	Sources.release()
	VFS.reset() # offene .pck schließen
