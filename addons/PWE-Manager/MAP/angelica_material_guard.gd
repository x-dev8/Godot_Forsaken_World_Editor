@tool
extends Node

# ====================================================
# Schutz vor einem Hänger in Godot (Fehlerbericht godotengine/godot #125309, behoben erst ab 4.9; 4.7 und 4.8 betroffen).
# Neue und geänderte Materialien stehen bis zum nächsten Zeichnen in einer Änderungsliste (MaterialStorage
# material_update_list). Wird ein Material vorher gelöscht, trägt es sich OHNE Sperre aus. Hängt im selben Augenblick ein
# anderer Thread ein Material an (Kachel-Lader; mit Render-Thread auch der Hauptthread), ist die Liste kaputt: Godot läuft
# endlos im Kreis und schreibt ~4 GB Meldungen je Minute (self_list.h "p_elem->_root != this" / "p_elem->_root").
# Zwei Wege in die Liste kurz vor dem Löschen: eben angelegt oder geändert - oder das Material war der letzte Halter einer
# Textur: es gibt sie zuerst frei, Godot meldet es deshalb als geändert (_material_uniform_set_erased), dann erst löscht es
# sich selbst. Dagegen hilft nur, dass beim Freigeben niemand lädt: angelica_tile_loader.gd begin_free / idle.
# Gegen den ersten Weg: die Liste leeren, BEVOR frische Materialien frei werden - beim Freigeben einer Instanz macht Godot
# genau das (RendererSceneCull::free -> update_dirty_instances -> _update_queued_materials).
#   flush()           von Hand, wo Knoten mit frischen Materialien sofort gelöscht werden (Kachel einhängen, Weltwechsel)
#   der Knoten (of()) stellt am Anfang jedes Bilds und Physik-Schritts eine leere Instanz als erste in Godots Löschliste:
#                     die Liste ist dann leer, bevor die Knoten aus queue_free gelöscht werden (nach allen _process, Timern, Tweens)
# Nur Vulkan; OpenGL legt Materialien immer im Zeichen-Thread an.
# Nachgestellt: tests/material_race.gd (ohne Schutz hängt Godot nach Sekunden). Mit Godot ab 4.9 kann das weg.
# ====================================================

const NODE_NAME = "Material_Schutz"

static var _needed = -1 # 1 = Vulkan mit Fenster, 0 = nicht nötig


# Der Schutz der Sitzung (beim ersten Aufruf an der Wurzel angelegt)
static func of(tree: SceneTree) -> Node:
	var n = tree.root.get_node_or_null(NODE_NAME)
	if n == null:
		n = load("res://addons/PWE-Manager/MAP/angelica_material_guard.gd").new()
		n.name = NODE_NAME
		tree.root.add_child(n)
	return n

static func needed() -> bool:
	if _needed < 0:
		_needed = 1 if DisplayServer.get_name() != "headless" \
			and RenderingServer.get_current_rendering_method() != "gl_compatibility" else 0
	return _needed == 1

# Änderungsliste leeren; danach dürfen Materialien, die niemand mehr ändert, frei werden (auch aus einem Lade-Thread:
# Anlegen und Freigeben laufen dann in derselben Reihenfolge über Godots Befehlsliste)
static func flush() -> void:
	if needed():
		RenderingServer.free_rid(RenderingServer.instance_create())

func _enter_tree() -> void:
	if needed():
		get_tree().process_frame.connect(_queue_first)
		get_tree().physics_frame.connect(_queue_first)

func _exit_tree() -> void:
	if get_tree().process_frame.is_connected(_queue_first):
		get_tree().process_frame.disconnect(_queue_first)
		get_tree().physics_frame.disconnect(_queue_first)

func _queue_first() -> void:
	VisualInstance3D.new().queue_free()
