extends RefCounted

# ====================================================
# Gelesene Tabellen einer Welt, die sich mit der Karte nicht ändern (Performance-Fahrplan 4 S4): Gegenstände und NPCs
# (elements.data samt Pfadtabelle), Quests (tasks.data), Fertigkeiten und Beschreibungen (Lua), Statuseffekte.
#   start(Datenordner, Sprache)   alles anlegen, je Tabelle ein Lese-Thread (zusammen gut 2 s Rechenzeit)
# login_screen.gd beginnt damit in der Figurenauswahl, world_screen.gd übernimmt sie beim Laden (samt laufender Threads: es wartet
# auf jede erst dort, wo es sie braucht) und gibt sie beim Weltwechsel und beim Verlassen fertig weiter (take_tables). Vorher
# las jede Welt alles neu. Wer sie nicht weitergibt, ruft close().
# ====================================================

const NpcData = preload("npc_data.gd")
const QuestData = preload("quest_data.gd")
const FILES = "res://addons/PWE-Manager/Data/angelica_files.gd"
const SKILL_DATA = "res://addons/PWE-Manager/Data/angelica_skills.gd"
const BUFF_DATA = "res://addons/PWE-Manager/Data/angelica_buffs.gd"
const ITEM_DESC = "res://addons/PWE-Manager/Data/angelica_itemdesc.gd" # Tooltips wie das Original (LuaItemDesc)

var key = "" # Datenordner|Sprache
var elements = null # angelica_elements.gd (null, solange der Thread läuft: sein Ergebnis ist [elements, Fehler])
var items = null # item_data.gd (legt die erste Welt an: Symbole und Beschreibungen bleiben dann auch)
var quests = null # quest_data.gd
var skills = null # angelica_skills.gd
var buffs = null # angelica_buffs.gd
var texts = null # angelica_itemdesc.gd
var threads = {} # elements / quests / skills / buffs / texts -> noch nicht abgeholter Lese-Thread


static func key_of(data_root: String, language: String) -> String:
	return data_root + "|" + language

func start(data_root: String, language: String) -> void:
	key = key_of(data_root, language)
	_read("elements", NpcData.open_elements.bind(data_root, language))
	quests = QuestData.new() # Quests indizieren (gut 1 s)
	_read("quests", quests.open.bind(data_root, language))
	if ResourceLoader.exists(SKILL_DATA): # Beschreibungs-Skripte (Lua, gut 1 s)
		skills = load(SKILL_DATA).new(load(FILES).new(data_root), language)
		_read("skills", skills.open)
	if ResourceLoader.exists(BUFF_DATA): # Art, Symbol, Text (configs), GFX (buff_gfx.lua), ~0,1 s
		buffs = load(BUFF_DATA).new(load(FILES).new(data_root), language)
		_read("buffs", buffs.open)
	if ResourceLoader.exists(ITEM_DESC): # Lua-Skripte itemdesc + global_string, item_ext_desc.txt, ~0,2 s
		texts = load(ITEM_DESC).new(load(FILES).new(data_root), language)
		_read("texts", texts.open)

func _read(what: String, job: Callable) -> void:
	threads[what] = Thread.new()
	threads[what].start(job)

func take_thread(what: String) -> Thread:
	var t = threads.get(what)
	threads.erase(what)
	return t

func close() -> void:
	for t in threads.values():
		t.wait_to_finish()
	threads.clear()
	for t in [quests, skills, texts]:
		if t != null:
			t.close() # Lese-Thread der Quests; Lua-Tabellen und -Funktionen halten sich sonst gegenseitig fest
	quests = null
	skills = null
	texts = null
