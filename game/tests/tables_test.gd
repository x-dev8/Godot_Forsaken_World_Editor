extends SceneTree

# ====================================================
# Test der mitgenommenen Welt-Tabellen (client/world_tables.gd, Performance-Fahrplan 4 S4) mit eigenem Server (tests/test_server.gd:
# Ordner user://test_server/tabellen, frische Datenbank, nur s9 und s31); s9 und s31 müssen importiert sein:
#   godot --headless --path <Projekt> -s res://game/tests/tables_test.gd [-- --port=29134]
# Prüft: die Figurenauswahl liest die Tabellen und baut die Fenster auf Vorrat; die Welt nimmt dieselben; Weltwechsel nach s31:
# dieselben Tabellen, die alte Welt ist frei; zurück in die Auswahl und mit einer Figur anderer Klasse wieder hinein: dieselben
# Tabellen, aber Name, Klasse, Quests und Fertigkeits-Symbole der neuen Figur; Namen, Quest-Texte, Tooltips und Monster-Liste da;
# Abmelden gibt sie frei, auch mitten im Lesen; sofortiges Betreten ohne Vorrat.
# Ende: "TABELLEN-TEST OK" (Exit 0) oder "TABELLEN-TEST FEHLER" (Exit 1), nach 240 s Abbruch (Exit 2).
# ====================================================

const Settings = preload("../common/settings.gd")
const Proto = preload("../common/protocol.gd")
const LoginScreen = preload("../client/login_screen.gd")
const AuiManager = preload("../client/ui/aui_manager.gd")
const TestServer = preload("test_server.gd")
const DIR = "user://test_server/tabellen"
const DEFAULT_PORT = 29134
const PASSWORD = "geheim-123"
const LOOK = {"face": 0, "mask": 0, "hair": 1, "skin": 0, "hair_color": 0x902E1E}
const S31 = Vector3(-294.486, 0.0, 244.987)
const POTION = 14240 # irgendein Gegenstand mit Beschreibung
const TIMEOUT = 240.0

var srv: TestServer
var ls
var checks = 0
var failures = 0
var _ended = false


func _initialize() -> void:
	var port = int(Settings.user_args().get("port", str(DEFAULT_PORT)))
	srv = TestServer.new(DIR, port, ["--maps=s9,s31", "--debug_commands"])
	create_timer(TIMEOUT).timeout.connect(func(): _end(2))
	_run.call_deferred(port)

func _check(what: String, ok: bool) -> void:
	checks += 1
	failures += 0 if ok else 1
	print("TABELLEN-TEST: %s  %s" % ["ok    " if ok else "FEHLER", what])

func _end(code: int) -> void:
	if _ended:
		return
	_ended = true
	await srv.stop(self)
	print("TABELLEN-TEST OK (%d Prüfungen)" % checks if code == 0 and failures == 0 else "TABELLEN-TEST FEHLER: %d von %d Prüfungen%s" % [
		failures, checks, " (Zeit abgelaufen)" if code == 2 else ""])
	quit(code if code != 0 else (0 if failures == 0 else 1))

func _until(cond: Callable, seconds: float = 20.0) -> bool:
	var end = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end:
		await process_frame
	return cond.call()

func _login(acc: String) -> bool:
	ls.dlg_login.set_text("DEFAULT_Txt_Account", acc)
	ls.dlg_login.set_text("Txt_PassWord", PASSWORD)
	ls._on_login_command("Btn_Login")
	return await _until(func(): return ls.state == LoginScreen.State.SELECT_CHAR and ls.chars.dlg_list.visible)

func _enter(hero: String):
	await ls.chars.refresh()
	ls.chars.show_list()
	for i in ls.chars.chars.size():
		if str(ls.chars.chars[i]["name"]) == hero:
			ls.chars._select(i)
	ls.chars._on_enter_command("Btn_EnterWorld")
	return ls.world if await _until(func(): return ls.world != null and ls.world.ready_in_world, 90.0) else null

# Sind die Tabellen dieser Welt vollständig und gehören zur Figur?
func _content(w, hero: String, cls: int, what: String) -> void:
	var names = 0
	for id in w.npcs:
		names += 1 if str(w.npc_data.info(w.npcs[id].tid)["name"]) != "" else 0
	var classes = {}
	for id in w.skill_data.skill_class:
		classes[w.skill_data.skill_class[id]] = true
	var tip: String = w.item_data.tooltip(POTION, 1, w.hud.me, w.hud.texts(), w.hud.class_name_of)
	_check("%s: Figur %s (Klasse %d), %d Quests im Index, %d NPC-Namen, Symbole der Klassen %s, Tooltip %d Zeichen, %d Monster, %d Effekte" % [
		what, w.quest_data.player["name"], w.quest_data.player["class"], w.quest_data.tasks.index.size(), names, classes.keys(), tip.length(),
		w.hud.map_monsters.size(), w.quest_data.icons.size()], w.quest_data.player["name"] == hero and w.quest_data.player["class"] == cls
		and w.quest_data.tasks.index.size() > 1000 and names > 5 and classes.keys() == [cls] and tip.length() > 20
		and not w.hud.map_monsters.is_empty() and not w.quest_data.icons.is_empty())

func _objects(w) -> Array:
	return [w.npc_data.elements, w.item_data, w.quest_data, w.skill_data, w.buff_data, w.item_data.desc]

func _run(port: int) -> void:
	srv.fresh()
	if not await srv.start(self):
		_check("Server startet", false)
		_end(1)
		return
	var game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	for i in 5:
		await process_frame
	ls = game.get_node_or_null("Login")
	ls.session.port = port
	var acc = "Tab_%05d" % (randi() % 100000)
	await ls.session.register(acc, PASSWORD)
	if not await _login(acc):
		_check("anmelden", false)
		_end(1)
		return
	var a = "Tabea%03d" % (randi() % 1000)
	var b = "Tabor%03d" % (randi() % 1000)
	var ra = await ls.session.create_char(a, 1, 5, 0, LOOK)
	var rb = await ls.session.create_char(b, 1, 1, 0, LOOK)
	_check("zwei Figuren verschiedener Klassen", ra["code"] == Proto.Code.OK and rb["code"] == Proto.Code.OK)
	# Vorrat der Auswahl
	var read = func(): return ls._tables != null and ls._tables.threads.values().all(func(t): return not t.is_alive())
	var got = await _until(func(): return read.call() and AuiManager._packs.size() > 40)
	_check("Figurenauswahl bereitet vor: Tabellen gelesen, %d Fenster" % AuiManager._packs.size(), got)
	var kept = [ls._tables.quests, ls._tables.skills, ls._tables.buffs, ls._tables.texts] if ls._tables != null else []
	var w = await _enter(a)
	if w == null:
		_check("Welt s9", false)
		_end(1)
		return
	_check("die Welt nimmt die vorbereiteten Tabellen", kept == [w.quest_data, w.skill_data, w.buff_data, w._item_desc] and ls._tables == null)
	_content(w, a, 5, "s9")
	# Weltwechsel
	var first = _objects(w)
	var old = weakref(w)
	var r = await ls.session.debug_world(31, S31)
	w.ready_in_world = false
	w = null
	await ls.change_world(r["data"]["enter"])
	var ok = await _until(func(): return ls.world != null and ls.world != old.get_ref() and ls.world.ready_in_world, 90.0)
	w = ls.world
	_check("Weltwechsel nach s31: dieselben Tabellen, alte Welt frei %s" % str(old.get_ref() == null),
		ok and _objects(w) == first and old.get_ref() == null)
	_content(w, a, 5, "s31")
	_check("Quest-Fenster in der neuen Welt: %d Einträge" % w.quest_data.log_entries(func(tid): return w.npc_data.info(tid)["name"], w.hud.texts()).size(),
		w.quest_data.item_count.is_valid() and w.quest_data.money_text.is_valid())
	# zurück in die Auswahl, andere Figur
	old = weakref(w)
	await w.leave()
	w = null
	await _until(func(): return ls.state == LoginScreen.State.SELECT_CHAR and ls.chars.dlg_list.visible)
	await _until(func(): return old.get_ref() == null, 5.0)
	_check("Verlassen: Tabellen bleiben für die nächste Figur, alte Welt frei %s" % str(old.get_ref() == null),
		ls._tables != null and ls._tables.quests == first[2] and ls._tables.elements == first[0] and old.get_ref() == null)
	w = await _enter(b)
	_check("andere Figur in s9: dieselben Tabellen", w != null and _objects(w) == first)
	if w != null:
		_content(w, b, 1, "andere Figur")
		await w.leave()
	w = null
	first = []
	kept = []
	await _until(func(): return ls.state == LoginScreen.State.SELECT_CHAR and ls.chars.dlg_list.visible)
	# Abmelden gibt sie frei
	var q = weakref(ls._tables.quests) if ls._tables != null else null
	await ls._on_back_to_login()
	await process_frame
	_check("Abmelden: Tabellen frei", ls._tables == null and q != null and q.get_ref() == null)
	# mitten im Lesen abmelden, dann ohne Vorrat sofort hinein
	AuiManager._packs.clear()
	await _login(acc)
	var began = await _until(func(): return ls._tables != null, 5.0)
	var busy = began and ls._tables.threads.values().any(func(t): return t.is_alive())
	await ls._on_back_to_login()
	_check("Abmelden mitten im Lesen (Threads liefen noch %s)" % busy, began and ls._tables == null and ls.state == LoginScreen.State.LOGIN)
	await _login(acc)
	w = await _enter(a)
	_check("sofort betreten ohne Vorrat", w != null)
	if w != null:
		_content(w, a, 5, "ohne Vorrat")
		await w.leave()
	_end(0)
