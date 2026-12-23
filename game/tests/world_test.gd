extends SceneTree

# ====================================================
# Test der Spielwelt (client/world_screen.gd) gegen einen laufenden Server; die Startmap s9 muss
# importiert sein (maps_root, Standard res://ECM_Import/maps):
#   godot [--headless | --rendering-driver vulkan | --rendering-method gl_compatibility] --path <Projekt>
#         -s res://game/tests/world_test.gd -- --port=29000 [--shots=<Ordner>]
# Legt ein Konto mit einem Menschen-Krieger an, betritt s9 und prüft: Figur steht auf dem Boden am
# Start, "W" läuft nach vorn, ein zweiter Spieler (eigene Sitzung im selben Prozess) erscheint mit
# Namen und läuft sichtbar mit, der zweite sieht die eigene Figur an ihrer Position, Esc öffnet das
# Systemmenü, "Wechseln" führt zur Figurenauswahl, erneutes "Start" setzt die Figur an die gelaufene
# Stelle.
# Fertigkeiten: das Fenster "Neue Fertigkeiten" zeigt Hieb und Überfall (Tooltip), Ziehen in die Leiste unten, K
# zeigt sie (Tooltip mit Beschreibung), Ziehen in die Leiste rechts, Verschieben, Herausziehen leert,
# Schließen legt den Rest weg, Esc; nach dem Wiedereintritt liegt Hieb noch in der Leiste.
# HUD (Schritt 8): eigener Kopf mit 1500/1500 HP und 500/500 MP, Name der Map auf der Minimap, Tab
# wählt ein Monster (Ziel-Fenster, Ring), Klick auf Lady Vestry wählt sie, F1 die eigene Figur, Esc
# wählt ab; Chat: Enter öffnet die Eingabe, "W" läuft dabei nicht, Enter sendet, beide Seiten sehen
# die Nachricht; Systemmenü: "Fenster wechseln" baut das HUD im anderen Skin und zurück.
# Quests (Schritt 10): Verfolgung zeigt "Zerrüttete Zuflucht" mit "Sprecht mit Lady Vestry", Symbol
# über Lady Vestry, zweiter Klick öffnet ihr Fenster, Gespräch bis "abschließen" durchklicken,
# Belohnung (120 EXP = 40 * Stufenfaktor, Rüstung; Stufe 2) im Chat und im EXP-Balken, Folgequest "Greift zu den Waffen!" bei Lady
# Vestry annehmen.
# Autoroute: Klick auf den Quest-Titel der Verfolgung öffnet Win_QuestMinionDes mit Beschreibung und
# NPC-Link, "-" klappt ein, der grüne Link "Adam" führt die Figur über die Wegfindung um die Plattform
# zu Adam, dort geht sein Fenster auf, der Link "Lady Vestry" zurück; NPC in einem anderen Gebiet (laut Server,
# quest_where "npc") -> Meldung, ein NPC, den nur die neuere task_npc.data des Clients woanders hat -> Autoroute (B19);
# Klick auf die Minimap startet eine Autoroute (Ziel-Marke), W bricht sie ab.
# Quest-Popups (B19): Rechtsklick auf eine Quest im Quest-Fenster (Win_QuestOption) bzw. in der Verfolgung
# (Win_QuestMinionOption) an der Maus, Aufgeben fragt erst (gameui.stf 236), "Ansehen" wählt die Quest im Quest-Fenster,
# ein Klick daneben schließt; 5679 (ohne giveup) lehnt der Server ab.
# Shylias Markt (Z5): Geschenk-Knopf, Reiter, Tausch gegen Essenz, Cocktail per Rechtsklick trinken (Leiste, EXP im Chat).
# Gegenstände (Bug-Fahrplan B1): Tooltips wie das Original (LuaItemDesc: Rüstung mit Werten, Essenz mit Preis-Symbol und
# Zusatztext), Zerstören über Btn_Destroy + Klick (Meldungsfenster, OK -> weg, Chat "%d %s zerstört"), die Essenz ist nicht
# zerstörbar (Hinweis), ein Rechtsklick auf sie bewirkt nichts. Fertigkeits-Gegenstand (B17): das Blut des Werwolfgottes
# (Testbefehl debug_item) zaubert per Rechtsklick (Balken mit seinem Namen), danach liegt Effekt 2886 an, das Blut bleibt;
# die Verfolgung von 15358 "Segen des Wolfs" (Methode 11) verlinkt das Grab des Werwolf-Gottes, das 15396 vergibt; das Grab
# zeigt 15396 ohne den Blut-Effekt mit grauem "!" und mit ihm gelb (B20, als Werwolf geprüft). Quest-Würfel mit Ort (B22):
# die Giftige Bombe außerhalb ihres Orts nennt per Rechtsklick die Richtung, ohne sie zu benutzen; Richtungen an mehreren
# Stellen, Hinweis-Modell in der Nähe, der Samen (s31) auf s9 "nicht auf dieser Karte".
# GFX (B10): im Feuerball zeichnet das Warp-Element zuerst, der Kern zuletzt, der Warp zeigt nur das verschobene Bild;
# der Treffer einer Sofort-Fertigkeit spielt keine gemerkte Aktion einer anderen Fertigkeit ab; das Überfall-GFX bekommt die
# Lage-Geschichte; das Waffenregal glitzert, solange seine Quest läuft, Sammeln spielt die Aktion der Vorlage (am Boden, Art
# 0: nur die Schleife); Stufenaufstieg mit GFX und Klang; die Blitzschläger-Klinge tauscht U / V erst nach dem Bild der Folge,
# der Drachen-Blitz rechnet seinen Ausschlag in Weltmaßen; GFX aus alten Importen baut der Client mit dem aktuellen Code neu
# (künstlich veraltete Modell-Szene, getauschter Karten-Effekt); GFX-Shader der Map aus gemeinsamen Dateien, gleicher Text =
# ein Objekt, Vorwärmen nur mit GL (Performance-Fahrplan P1); Gebäude-Kollision aus der beim Import gespeicherten Datei (P2b).
# Seelenmünzen (Z4): Inventar-Zeile Lab_BindMoney / Txt_BindMoney0..3 sichtbar (Hinweis aus dem XML), Wert aufgeteilt
# wie das Gold; Chatmeldung bei kill mit bind.
# Inventar und Ausrüstung (Schritt 10b): B öffnet das Inventar mit der Rüstung (Symbol, Belegung,
# Tooltip), Rechtsklick legt sie an (anderes Modell), C zeigt sie und Verteidigung 94; über den Link
# "Johnny" zu ihm (Teil 7994), die Verfolgung zeigt "Novizen-Langschwert 0/1 (Waffenregal)", der Link
# führt zum Regal, Klick darauf sammelt (Fortschrittsbalken), das Schwert liegt in der Tasche,
# Ziehen auf den Waffenplatz legt es an (Waffe außerhalb des Kampfes auf dem Rücken der Figur und im Figurenbild, Angriff
# 301-321 auf Stufe 2), Rechtsklick legt ab und wieder an, Johnny schließt 5679 ab (Stufe 3).
# Kampf (Schritt 9): Johnny gibt 5680, die Verfolgung zählt die Beute; zweiter Klick auf ein Wildschwein
# läuft hin und greift an (Angriffs-Aktion, schwebende Zahlen, Leben im Ziel-Fenster), W beendet den
# Angriff, das Wildschwein schlägt zurück (zwischen seinen Angriffen in der Kampfhaltung 战斗站立), stirbt sichtbar (die
# Sterbe-Aktion läuft durch, die Leiche blendet aus), Chat "6 EXP"; zehn Stück, 5680 bei Lady
# Vestry abschließen; jeder Treffer zeigt beim Einschlag (Angriffspunkt der Aktion) sein Treffer-GFX, erst
# dann die Zahl; ein Magier schießt seinen Energieball (Flug-GFX) und die Wirkung kommt mit dem Einschlag;
# im Kampf hängt das Schwert in der Hand, 6 s danach wieder auf dem Rücken; ein
# Assassine trägt zwei Dolche (Gürtel, im Kampf in beiden Händen, der linke wirbelt im Angriff 1);
# Statuseffekte (F3): Client merkt sich buffs, zeigt Brand-Schaden / Heilung als Zahlen; Anzeige (F4): eigene
# Effekte in Win_Buff (Symbol, Restzeit, Stapel, Reihen), Brennen im Ziel-Fenster, Tooltips, Flammen-GFX am Monster;
# Kontrolle (F5): mit gemeldeten Siegeln (seal) bewegt W die Figur nicht, Taste 2 und ein Angriff werden mit Meldung
# abgewiesen, das Hieb-Symbol ist dunkel; danach wieder frei; Startfertigkeiten (F6): Ansturm (skill_move) lässt die
# Figur gleiten, das Stadtportal (120) zaubert 9,85 s mit Balken und Schleifen-Aktion und bringt sie zum Stadtpunkt;
# Passiv / Schalter (F7, Testbefehl debug_skill): eine passive Fertigkeit erscheint im K-Fenster, kommt auf keine Leiste,
# einsetzen -> Meldung; ein Schalter (2093) bekommt eingeschaltet einen hellen Rahmen, erneut eingesetzt ist er aus;
# K-Fenster (F8): Reiter Grundlagen / Klasse / Rasse / Beruf / Talent / Seele, Klasse mit allen Klassen-Fertigkeiten (noch
# nicht gelernte "ab Lv"), Rasse mit dem Stadtportal, Grundlagen mit Symbolen, Talent / Seele nur Hinweis (Stufe zu
# niedrig); C (Z6): Rdo_Reputation zeigt Win_CharacterDetail an derselben Stelle (Win_Character aus) mit den Grundwerten
# der Klasse (Meisterschaft / Widerstand je Element wie der Server, Platz 07 PvE = 0), Rdo_Title wieder zurück;
# Fertigkeiten (F2): Taste 2 ohne Ziel -> Meldung, Hieb auf ein Wildschwein (hinlaufen, Aktion, Zauberbalken,
# Treffer, Mana, Abklingzeit-Uhr, gleich wieder -> "noch nicht bereit", nach 3 s bereit, der Angriff startet mit der Aktion
# und der Treffer wird an ihn gebunden); Magier-Feuerball an einer gebauten Figur (Aktion nachgebaut, Feuer in der Hand,
# Feuerball fliegt mit elapsed sofort; mit launch zum Angriffspunkt ohne Meldung, Wirkung erst mit ihr); Aktions-GFX blenden am
# Ende aus und laufen nur einmal (Stich der Qual ohne Neustart, Video-Fahrplan V7), Farben der Schichten wie das Original,
# ganz durchsichtige (Unter-)GFX unsichtbar (Ring von Ermorden), Bildfolgen ab StartTime (Kehlenschnitt), Auflöse-Shader
# 溶解*.sdr eingestellt (Lykan-Kehlenschnitt), Fließen 流动.sdr und die Modell-Arten 高光 / streamlight eingestellt;
# ohne Ausrüstung bei den Giftjagdhunden sterben (Win_Message4), "Wiederbeleben"
# bringt die Figur zum Wiederbelebungspunkt.
# NPCs und Monster: erscheinen mit Modell (importiert oder, wenn nicht, zur Laufzeit gebaut), Lady Vestry
# mit Namen in NPC-Farbe, alle stehen auf dem Boden des Clients, der zweite Spieler kennt sie an
# derselben Stelle, ein umherlaufendes Monster kommt genau am Ziel des Servers an.
# Nebel und Sichtweite (P5-B): Nebel des Bereichs am Start (40 - 160 m bei Sichtstufe 3), Hintergrund, Kamera-Weite, Weiten
# von Gebäuden und Effekten; Regler Sichtweite wirkt sofort, Verwerfen stellt zurück;
# Einstellungen und Musik (B28): Login-Musik in der Figurenauswahl, Gebietsmusik und Umgebungsklang am Start (precinct.clt)
# auf ihren Bussen, Klangpunkte der Map auf "Umgebung", kein Klang mehr auf "Master"; Systemmenü -> Einstellung öffnet
# Win_SettingSystem mit den gespeicherten Werten, "Spielsounds" aus macht die Musik stumm und sperrt ihren Regler, der
# Umgebungs-Regler wirkt sofort, Verwerfen stellt zurück, "Effekte" aus + Bestätigen speichert; andere Grafik-Schnittstelle
# + Übernehmen fragt nach dem Neustart (Nein: kein Neustart); Neustart-Argumente (renderer.gd). Die Einstellungen werden
# danach wiederhergestellt.
# Ende: "WELT-TEST OK" (Exit 0) oder "WELT-TEST FEHLER" (Exit 1), nach 420 s Abbruch (Exit 2).
# ====================================================

const Settings = preload("../common/settings.gd")
const Proto = preload("../common/protocol.gd")
const Net = preload("../common/net.gd")
const Session = preload("../client/session.gd")
const LoginScreen = preload("../client/login_screen.gd")
const LoadingScreen = preload("../client/loading_screen.gd") # Ladebildschirm (Video-Fahrplan V12)
const FILES = "res://addons/PWE-Manager/Data/angelica_files.gd"
const NpcData = preload("../client/npc_data.gd")
const Audio = preload("../client/audio.gd")
const Music = preload("../client/music.gd")
const Renderer = preload("../client/renderer.gd")
const ResourceMonitor = preload("../client/resource_monitor.gd")
const NodeCensus = preload("../client/node_census.gd")
const FrameSplit = preload("../client/frame_split.gd")
const DayNight = preload("../client/day_night.gd")
const CustomItems = preload("../common/custom_items.gd")
var server_dir = "" # Ordner des laufenden Test-Servers (run_all.gd --server_dir): Tageszeit von Hand
const MirrorView = preload("../client/mirror_view.gd")
const ModelLight = preload("res://addons/PWE-Manager/ECM/angelica_model_light.gd")
const Gfx = preload("res://addons/PWE-Manager/GFX/gfx_data_node.gd")
const GfxParserScript = preload("res://addons/PWE-Manager/GFX/gfx_parser.gd")
const LensFlare = preload("res://game/client/lens_flare.gd")
const SneakFade = preload("res://game/client/sneak_fade.gd")
const VESTRY = 14429
const ADAM = 14432
const JOHNNY = 21041
const RACK = 13533
const SWORD = 15612
const ARMOR = 15613
const BOAR = 14563
const BOAR_LOOT = 14533
const DAGGER = 15436 # Novizen-Assassinenklinge
const STAFF = 15452 # Novizen-Magiestab
const BLOOD = 44134 # Blut des Werwolfgottes (Fertigkeits-Gegenstand, B17)
const BLOOD_STATE = 2886 # sein Effekt (Fertigkeit 4572)
const WOLF_BLESSING = 15358 # "Segen des Wolfs" (Methode 11: 15396 erfüllen)
const WOLF_TOMB = 43385 # Grab des Werwolf-Gottes (vergibt 15396)
const WOLF_CALL = 15396 # "Lauscht dem Ruf" (B20: erst mit dem Blut-Effekt annehmbar)
const BOMB = 14548 # Giftige Bombe: Quest-Würfel mit Ort in s9 (B22)
const SEED = 43953 # Samen: Quest-Würfel mit Ort in s31
const HOUNDS_AT = Vector3(20.0, 82.0, 84.0)
const PASSWORD = "geheim-123"
const LOOK = {"face": 0, "mask": 0, "hair": 1, "skin": 0, "hair_color": 0x902E1E}

var shots = ""
var _login_music = "" # Musik in der Figurenauswahl (B28)
var port = Proto.DEFAULT_PORT
var ls
var checks = 0
var failures = 0
var other_pushes = []
var _corrections = 0
var _sk_cool = false # Hieb: Meldung cooldown gesehen
const SECOND = 126 # zweite Fertigkeit der Kette (_skill_chain): Krieger 破魔斩
var _sk_mp = [-1, -1] # Mana vor / nach der Wirkung (stats vor bzw. direkt nach cooldown)


func _initialize() -> void:
	var args = Settings.user_args()
	shots = str(args.get("shots", ""))
	port = int(args.get("port", str(Proto.DEFAULT_PORT)))
	server_dir = str(args.get("server_dir", ""))
	var game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	create_timer(1000.0).timeout.connect(func(): _end(2))
	_run.call_deferred(game)

func _run(game: Node) -> void:
	await _frames(5)
	ls = game.get_node_or_null("Login")
	if ls == null:
		_check("Login im Spielstil", false)
		_end(1)
		return
	# Konto und Figur über die Sitzung des Clients, dann "Start" wie im Spiel
	var acc = "Wt_%05d" % (randi() % 100000)
	await ls.session.register(acc, PASSWORD)
	ls.dlg_login.set_text("DEFAULT_Txt_Account", acc)
	ls.dlg_login.set_text("Txt_PassWord", PASSWORD)
	ls._on_login_command("Btn_Login")
	await _until(func(): return ls.state == LoginScreen.State.SELECT_CHAR and ls.chars.dlg_list.visible)
	await _until(func(): return ls.music != null and ls.music.current != "", 5.0) # lädt im Hintergrund (~1 s)
	_login_music = ls.music.current if ls.music != null else ""
	var hero = "Wanderer%03d" % (randi() % 1000)
	var r = await ls.session.create_char(hero, 1, 1, 0, LOOK)
	_check("Figur %s angelegt" % hero, r["code"] == Proto.Code.OK)
	await ls.chars.refresh()
	ls.chars.show_list()
	ls.chars._on_enter_command("Btn_EnterWorld")
	await _until(func(): return ls.world != null and ls.world.ready_in_world, 90.0)
	var w = ls.world
	ls.session.net.pushed.connect(func(what, _d): if what == "pos_correct": _corrections += 1)
	_check("Welt s9 geladen (%s)" % ", ".join(w.warnings if w != null else []), w != null and w.ready_in_world and w.map_root != null)
	if w == null or not w.ready_in_world:
		_end(1)
		return
	_check("Map hat Licht (%s)" % ("aus dem Import" if w.light_added == "" else "ergänzt: " + w.light_added),
		w.map_root.get_node_or_null("Sun") is DirectionalLight3D and w.map_root.get_node_or_null("Environment") is WorldEnvironment)
	await _zone(w)
	await _physics(20)
	var p = w.player
	var start = p.global_position
	_check("Figur steht auf dem Boden am Start", p.is_on_floor() and Vector2(start.x + 144.556, start.z - 34.636).length() < 1.5)
	await _shot("1_world")

	# zweiter Spieler
	var other = await _second_player()
	_check_ok("zweiter Spieler in der Welt", other != null)
	if other == null:
		_end(1)
		return
	await _until(func(): return not w.remotes.is_empty(), 5.0)
	_check("zweiter Spieler erscheint mit Namen", w.remotes.size() == 1 and w.remotes.values()[0].label.text.begins_with("Gast"))
	await _npcs(w)
	_gfx_refresh(w)
	_shader_pool(w)
	await _fog_and_sight(w)
	await _fps_limit(w)
	await _light(w)
	await _settings_and_music(w)
	await _ui_settings(w)
	await _midmap(w)
	# Kollision: mit Kacheln (P5-C) in den Kacheln, sonst vorab beim Map-Import gespeichert (P2b)
	var tiled = w.tiles != null
	# (je Kachel ein Gelände-Körper "Kollision", Gebäude-Körper "KollisionGebaeude" nur wo Gebäude stehen; die Geländehöhe
	# der Figur schließt diese aus, world_screen _building_bodies)
	var tile_bodies = w.map_nodes("Kollision").size() if tiled else 0
	var building_bodies = w._building_bodies().size() if tiled else 0
	_check("Kollision %s: %s, %d Gelände- / %d Gebäude-Körper in den Kacheln" % ["aus den Kacheln (P5-C)" if tiled
		else "vorab beim Map-Import gespeichert und geladen (P2b)", str(w.collision_info), tile_bodies, building_bodies],
		(tiled and tile_bodies == w.tiles.loaded.size() and tile_bodies > 0 and building_bodies > 0) or (not tiled
		and str(w.collision_info.get("source", "")).ends_with("(vorab)") and int(w.collision_info.get("hulls", 0)) > 10000 and w._buildings != null))
	await _skills(w) # schließt das Fenster "Neue Fertigkeiten" (es läge sonst über der Welt)
	await _hud(w, other)
	await _quests(w)
	var seen_me = []
	other.net.state_received.connect(func(entries): seen_me.append(entries))

	# "W" 1,5 s halten
	_key(KEY_W, true)
	await create_timer(1.5).timeout
	_key(KEY_W, false)
	await _physics(10)
	await _until(func(): return p.state == Proto.MOVE_STAND, 3.0) # am Hang: erst landen
	var moved = p.global_position
	_check("W läuft (%.1f m)" % Vector2(moved.x - start.x, moved.z - start.z).length(), Vector2(moved.x - start.x, moved.z - start.z).length() > 3.0)
	_check("Lauf-Animation lief, jetzt Stehen", p.state == Proto.MOVE_STAND)
	# zweiter Spieler läuft 2 m zur Seite
	var o_pos: Vector3 = other.get_meta("pos")
	for i in 10:
		o_pos.x += 0.2
		other.send_move(o_pos, 1.5, Proto.MOVE_RUN)
		await create_timer(0.1).timeout
	other.send_move(o_pos, 1.5, Proto.MOVE_STAND)
	await create_timer(0.8).timeout
	var remote = w.remotes.values()[0]
	_check("zweiter Spieler läuft sichtbar mit", remote.position.distance_to(o_pos) < 0.3)
	var me = func():
		for entries in seen_me:
			for e in entries:
				if absf(e[1] - moved.x) < 0.5 and absf(e[3] - moved.z) < 0.5:
					return true
		return false
	_check("der zweite sieht die eigene Figur dort", await _until_ok(me, 3.0))
	await _shot("2_moved")

	# Esc -> Systemmenü -> "Wechseln" -> Figurenauswahl, dann wieder hinein
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	await _until(func(): return w.hud.menu_open())
	_check("Esc öffnet das Systemmenü", w.hud.menu_open())
	await _shot("5_menu")
	w.hud.dlg("Quit").send("Btn_Return")
	await _until(func(): return ls.state == LoginScreen.State.SELECT_CHAR and ls.chars.dlg_list.visible, 10.0)
	_check("zurück in der Figurenauswahl", ls.state == LoginScreen.State.SELECT_CHAR and ls.world == null)
	ls.chars._on_enter_command("Btn_EnterWorld")
	await _until(func(): return ls.world != null and ls.world.ready_in_world, 90.0)
	await _physics(10)
	var again = ls.world.player.global_position if ls.world != null and ls.world.player != null else Vector3.ZERO
	_check("wieder an der gelaufenen Stelle", Vector2(again.x - moved.x, again.z - moved.z).length() < 0.5)
	var h2 = ls.world.hud if ls.world != null else null
	# "Wetzt Eure Knochen" (5680, schon erledigt) lehrt die Menschen-Fertigkeit 1958 (Quest-Belohnung, F8): nur sie ist neu
	_check("nach dem Wiedereintritt: Hieb auf Platz 2 unten, 'Neue Fertigkeiten' nur mit der Quest-Fertigkeit 1958 (Leiste %s, neu %s)" % [
		str([h2.skill_at("bar0", 0), h2.skill_at("bar0", 1)]) if h2 != null else "-", str(h2.skill_state["new"]) if h2 != null else "-"],
		h2 != null and h2.skill_at("bar0", 1) == 122 and h2.skill_at("bar0", 0) == 0 and h2.skill_state["new"] == [1958]
		and h2.new_skills_shown())
	if h2 != null and h2.new_skills_shown():
		h2.dlg(h2.NEW_SKILLS).send("Btn_Close")
	if ls.world != null and h2 != null:
		_fx_store(ls)
		await _prayer(ls.world) # erst hier: vorher würde der Testbefehl Gebet vor der Quest-Belohnung lehren
		await _market(ls.world)
		await _free_potions(ls.world)
		await _potion(ls.world)
		_swim_done = false
		await _swim(ls.world, other)
		_check("Schwimm-Test lief bis zum Ende (kein Skriptfehler)", _swim_done)
		_transfer_done = false
		await _transfer(ls.world) # zuletzt: hebt die Stufe (debug_char) und versetzt die Figur
		_check("Teleport-Test lief bis zum Ende (kein Skriptfehler)", _transfer_done)
		_world_done = false
		var store_before = ls.fx_store
		await _world_change(ls)
		_check("Weltwechsel-Test lief bis zum Ende (kein Skriptfehler)", _world_done)
		_check("Effekt-Vorrat übersteht den Weltwechsel (derselbe, %d GFX, an den Angriffs-Effekten der neuen Welt %s)" % [
			int(ls.fx_store.counts["gfx"]) if ls.fx_store != null else -1, str(ls.world != null and ls.world.attack_fx != null
			and ls.world.attack_fx.store == store_before)], ls.fx_store != null and ls.fx_store == store_before and ls.fx_store.done
			and ls.world != null and ls.world.attack_fx.store == store_before)
		_travel_done = false
		await _travel(ls)
		_check("Teleport-Autoroute-Test lief bis zum Ende (kein Skriptfehler)", _travel_done)
	other.close()
	_end(0 if failures == 0 else 1)

# Fertigkeiten: Fenster "Neue Fertigkeiten" mit den Startfertigkeiten, Ziehen in die Leisten, K, Tooltips,
# Verschieben in der Leiste, Herausziehen leert, Schließen legt den Rest weg
func _skills(w) -> void:
	var h = w.hud
	var sd = w.skill_data
	_check("Fertigkeiten-Skripte geladen", sd != null)
	if sd == null:
		return
	await _until(func(): return h.new_skills_shown(), 3.0)
	var pop = h.dlg(h.NEW_SKILLS)
	var icons = [0, 1].map(func(i): return h.skill_control("new", i).get_node("Symbol").texture != null)
	_check("Fenster 'Neue Fertigkeiten' mit Hieb und Überfall (Segen der Menschen erst ab Stufe 10) (Symbole %s, neu %s)" % [str(icons), str(h.skill_state["new"])],
		h.new_skills_shown() and h.skill_state["new"] == [122, 1581] and icons == [true, true])
	h._on_skill_hover("new", 0)
	_check("Tooltip im Fenster: %s" % h.tooltip_text().get_slice("\n", 0).strip_edges(), h.tooltip_text().contains(sd.skill_name(122)))
	await _shot("3_new_skills")
	h._skill_drop(Vector2.ZERO, {"skill": 122, "from": "new", "idx": 0}, "bar0", 0)
	await _until(func(): return h.skill_at("bar0", 0) == 122, 3.0)
	_check("Hieb in die Leiste unten gezogen, im Fenster bleibt Überfall", h.skill_at("bar0", 0) == 122
		and h.skill_control("bar0", 0).get_node("Symbol").texture != null and h.skill_state["new"] == [1581])
	_key(KEY_K, true)
	_key(KEY_K, false)
	await _until(func(): return h.window_open(h.SKILLS), 3.0)
	var d = h.dlg(h.SKILLS)
	var names = [1, 2].map(func(i): return str(d.get_text("Name_%d" % i)))
	_check("K öffnet die Fertigkeiten, Reiter Klasse: %s" % str(names), h.window_open(h.SKILLS) and h.skill_tab == "class"
		and names == [Hud_plain(sd.skill_name(122)), Hud_plain(sd.skill_name(1581))]
		and h.skill_control("skill", 0).get_node("Symbol").texture != null)
	h._on_skill_hover("skill", 0)
	var tip = h.tooltip_text()
	_check("Tooltip mit Beschreibung (%d Zeilen)" % tip.count("\n"), tip.contains(sd.skill_name(122)) and tip.count("\n") >= 4)
	await _shot("3_skills")
	h._skill_drop(Vector2.ZERO, {"skill": 1581, "from": "skill", "idx": 2}, "bar1", 2)
	await _until(func(): return h.skill_at("bar1", 2) == 1581, 3.0)
	_check("Überfall aus K in die Leiste rechts gezogen", h.skill_at("bar1", 2) == 1581)
	h._on_skill_hover("bar1", 2)
	_check("Tooltip in der Leiste", h.tooltip_text().contains(sd.skill_name(1581)))
	h._skill_drop(Vector2.ZERO, {"skill": 122, "from": "bar0", "idx": 0}, "bar0", 1)
	await _until(func(): return h.skill_at("bar0", 1) == 122 and h.skill_at("bar0", 0) == 0, 3.0)
	_check("in der Leiste verschoben (Platz 1 -> 2)", h.skill_at("bar0", 1) == 122 and h.skill_at("bar0", 0) == 0)
	h._drag_shortcut = Vector2i(1, 2) # wie _skill_drag aus der Leiste rechts, Platz 3
	h._notification(Node.NOTIFICATION_DRAG_END) # nirgends abgelegt
	await _until(func(): return h.skill_at("bar1", 2) == 0, 3.0)
	_check("aus der Leiste herausgezogen: Platz leer", h.skill_at("bar1", 2) == 0)
	pop.send("Btn_Close")
	await _until(func(): return not h.new_skills_shown(), 3.0)
	_check("Schließen legt die übrigen neuen weg", not h.new_skills_shown() and h.skill_state["new"].is_empty())
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	await _until(func(): return not h.window_open(h.SKILLS), 3.0)
	_check("Esc schließt die Fertigkeiten", not h.window_open(h.SKILLS))
	h.hide_tooltip()

# Zweite Sitzung mit eigenem Konto und Figur neben dem Start
func _second_player():
	var branch = Node.new()
	branch.name = "Zweiter"
	root.add_child(branch)
	set_multiplayer(SceneMultiplayer.new(), branch.get_path())
	var g = Node.new()
	g.name = "Game"
	branch.add_child(g)
	var n = Net.new()
	n.name = "Net"
	g.add_child(n)
	var s = Session.new()
	s.name = "Session"
	s.port = port
	g.add_child(s)
	var acc = "Wg_%05d" % (randi() % 100000)
	await s.register(acc, PASSWORD)
	var r = await s.login(acc, PASSWORD)
	if r["code"] != Proto.Code.OK:
		return null
	s.net.pushed.connect(func(what, data): other_pushes.append([what, data]))
	r = await s.create_char("Gast%04d" % (randi() % 10000), 1, 6, 1, LOOK)
	r = await s.enter_char(r["data"].get("char", {}).get("id", 0))
	if r["code"] != Proto.Code.OK:
		return null
	var pos: Array = r["data"]["pos"]
	r = await s.world_ready()
	if r["code"] != Proto.Code.OK:
		return null
	s.set_meta("pos", Vector3(pos[0], pos[1], pos[2]))
	return s


# NPCs und Monster in der Welt
func _npcs(w) -> void:
	await _until(func(): return w.npcs.size() > 20, 5.0)
	var with_model = w.npcs.values().filter(func(n): return n.anim != null).size()
	_check("NPCs und Monster erscheinen (%d, %d mit Modell; %d Modelle nicht importiert, %d gebaut)" % [w.npcs.size(),
		with_model, w.missing_models.size(), w.built_models],
		w.npcs.size() > 20 and with_model >= w.npcs.size() - 2)
	var vestry = null
	for n in w.npcs.values():
		if n.tid == VESTRY:
			vestry = n
	_check("Lady Vestry mit Namen in NPC-Farbe (%s)" % (vestry.label.text.replace("\n", " ") if vestry != null else "fehlt"),
		vestry != null and vestry.label.text.length() > 2 and not vestry.label.text.is_valid_int()
		and vestry.label.modulate.is_equal_approx(NpcData._argb(NpcData.NPC_COLOR)))
	# B11: Namen und Quest-Symbole mit Tiefentest wie im Original (CECNPC::FillPateContent: Text in der Tiefe des Kopfpunkts) -
	# Gebäude davor verdecken sie. Ohne Fenster nur die Einstellung; mit Fenster ein Brett zwischen Kamera und einem freien Namen
	var depth_set = w.npcs.values().all(func(n): return (n.label == null or not n.label.no_depth_test) and (n.quest_icon == null or not n.quest_icon.no_depth_test))
	var cover = ["ohne Fenster nur die Einstellung", true]
	if DisplayServer.get_name() != "headless":
		cover = await _name_cover(w)
	_check("Namen und Quest-Symbole mit Tiefentest: %s" % cover[0], depth_set and cover[1])
	await _physics(2)
	var off = []
	for n in w.npcs.values():
		if not n.is_moving():
			var g = n._ground(n.position.x, n.position.y, n.position.z)
			if absf(g - n.position.y) > 0.15:
				off.append("%d %.2f" % [n.tid, g - n.position.y])
	_check("stehen auf dem Boden des Clients (%d daneben %s)" % [off.size(), off.slice(0, 4)], off.size() <= 2)
	# der zweite Spieler kennt sie an derselben Stelle (Ziel, wenn sie laufen)
	var known = {}
	for e in other_pushes:
		if e[0] == "npc_enter":
			for x in e[1]["list"]:
				known[x[0]] = Vector2(x[7][0], x[7][2]) if x[7].size() == 4 else Vector2(x[2], x[4])
		elif e[0] == "npc_move" and known.has(e[1]["id"]):
			known[e[1]["id"]] = Vector2(e[1]["to"][0], e[1]["to"][2])
	var same = 0
	var differ = []
	for id in w.npcs:
		if known.has(id):
			var n = w.npcs[id]
			var at: Vector3 = n.target if n.is_moving() else n.position
			if Vector2(at.x, at.z).distance_to(known[id]) < 0.01:
				same += 1
			else:
				differ.append(id)
	_check("zweiter Spieler: %d an derselben Stelle, %d anders" % [same, differ.size()], same > 20 and differ.is_empty())
	await _shot("2_npcs")
	await _until(func(): return w.npcs.values().any(func(n): return n.is_moving()), 12.0)
	# das nächste laufende (weiter außen kann es während des Gangs aus der Sicht laufen)
	var walker = null
	var best = INF
	for n in w.npcs.values():
		var d = n.position.distance_to(w.player.global_position)
		if n.is_moving() and d < best:
			walker = n
			best = d
	var tid = walker.tid if walker != null else 0
	var goal: Vector3 = walker.target if walker != null else Vector3.ZERO
	if walker != null:
		var end = Time.get_ticks_msec() + 20000
		while is_instance_valid(walker) and walker.is_moving() and Time.get_ticks_msec() < end:
			goal = walker.target # bekommt es unterwegs ein neues Ziel (npc_move), zählt das
			await process_frame
		await _frames(2)
	var arrived = walker != null and is_instance_valid(walker) and not walker.is_moving() \
		and Vector2(walker.position.x - goal.x, walker.position.z - goal.z).length() < 0.01
	_check("Monster läuft umher und hält am Ziel des Servers (%s, %.0f m entfernt)" % [str(tid) if tid != 0 else "keins", best], arrived)
	# P7 D: stehende NPCs drehen nicht weiter (Modell genau in Richtung); Effekt-Lichter fern / außerhalb des Bildes seltener
	await create_timer(1.5).timeout
	var turning = 0
	var standing = 0
	for n in w.npcs.values():
		if not n.dead and n.model != null and not n.is_moving():
			standing += 1
			turning += int(absf(angle_difference(n.model.rotation.y, n._dir)) > n.TURN_DONE)
	var l_near = 0
	var l_near_every = 0
	var l_far = 0
	var l_far_slow = 0
	var cam_pos = w.player.camera.global_position
	for l in get_root().find_children("*", "OmniLight3D", true, false):
		if not "lod_step" in l or not l.is_visible_in_tree() or not l.can_process(): # ferne Map-Objekte ruhen
			continue
		var d = l.global_position.distance_to(cam_pos) - l.omni_range
		if d <= 0.0:
			l_near += 1
			l_near_every += int(l.lod_step == 0.0)
		elif d > 30.0:
			l_far += 1
			l_far_slow += int(l.lod_step > 0.0)
	# G8a: Effekt-Lichter der Karte laufen nativ (RenderingServer-Lichter im Manager), Effekte außerhalb des Bildes rechnet der
	# Manager nicht (G2)
	var fx = w.attack_fx.fx
	var lights = fx.light_count() if fx != null else PackedInt64Array([0, 0])
	var cull = fx.cull_stats() if fx != null else PackedInt64Array([0, 0])
	var live = fx.live_count() if fx != null else 0
	_check("je Bild nur das Nötige: %d von %d stehenden NPCs drehen noch; Knoten-Lichter in Reichweite %d (jedes Bild %d), weiter als 30 m %d (seltener %d); native Lichter %d (an %d), native Effekte %d laufend, %d gerechnet, %d außerhalb des Bildes ausgelassen" % [
		turning, standing, l_near, l_near_every, l_far, l_far_slow, lights[1], lights[0], live, cull[1], cull[0]],
		turning <= 2 and l_near_every == l_near and l_far_slow == l_far and lights[0] <= lights[1] and cull[0] + cull[1] <= live)


# HUD: Werte, Ziel (Tab, Klick, F1, Esc), Chat, Skin-Wechsel
func _hud(w, other) -> void:
	var h = w.hud
	_check("HUD gebaut (Skin %d, %s)" % [h.skin if h != null else 0, ", ".join(h.warnings) if h != null else "fehlt"],
		h != null and h.aui.visible and h.dlg("CharHead") != null and h.dlg("CharHead").visible)
	if h == null:
		return
	# Ladebildschirm über die ganze Oberfläche gestreckt wie CDlgLoading (B8)
	var ld = w._loading
	var room: Vector2 = ld.get_parent().size if ld != null else Vector2.ZERO
	_check("Ladebildschirm gestreckt: Dialog %s, Bild %s, Oberfläche %s" % [str(ld.size) if ld != null else "-",
		str(ld.item("Img_Loading1").size) if ld != null else "-", str(room)], ld != null and ld.fill_screen
		and ld.size.is_equal_approx(room) and ld.item("Img_Loading1").size.is_equal_approx(room))
	# V12: Eintritt -> Win_LoadingGame mit dem Bild des Gebiets am Start (Ritterlager: Instance[9][901] s9human), farbiges
	# Bild "_alpha" am Ende voll deckend, Ersteintritts-Tipp aus LoadingTips.lua, Königreichskrieg-Zeile versteckt
	var lsc = w._load_screen
	var first_tip: Array = LoadingScreen.random_tips(load(FILES).new(str(ls.settings.value("data_root"))),
		LoadingScreen._script_dir(load(FILES).new(str(ls.settings.value("data_root"))), ls.language), 1, true)
	var color = ld.item("Img_Loading2") if ld != null else null
	_check("Ladebildschirm beim Eintritt: %s, Bild %s, farbig %s (Deckkraft %.2f), Tipp '%s' / '%s', erster Eintritt %s" % [
		str(ld.name) if ld != null else "-", lsc.image if lsc != null else "-", str(color != null and color.visible),
		color.modulate.a if color != null else -1.0, ld.get_text("Txt_Tips") if ld != null else "", ld.get_text("Txt_Tip") if ld != null else "",
		str(ls.first_session)], ld != null and str(ld.name) == "Win_LoadingGame" and lsc.image == "maploading\\s9human.dds"
		and color.visible and color.texture != null and is_equal_approx(color.modulate.a, 1.0) and first_tip.size() == 2
		and ls.first_session and ld.get_text("Txt_Tips") == first_tip[0] and ld.get_text("Txt_Tip") == first_tip[1]
		and not ld.item("Txt_Kingdom_Battle").visible)
	var head = h.dlg("CharHead")
	_check("Kopf: Name, Stufe 1, 1500/1500 HP, 500/500 MP (%s, %s, %s, %s)" % [head.get_text("Txt_Name"), head.get_text("Txt_Lv0"),
		head.get_text("Txt_HP"), head.get_text("Txt_MP")], head.get_text("Txt_Name") == w.info["char"]["name"]
		and head.get_text("Txt_Lv0") == "1" and head.get_text("Txt_HP") == "1500/1500" and head.get_text("Txt_MP") == "500/500")
	var title = h.dlg("MiniMap").get_text("Btn_Bar")
	_check("Minimap: %s mit Kartenbild" % title, title == h.map_title and title != "s9" and (title == "Morgenrotland" or ls.language != "Deu")
		and h._radar != null and h._radar.material.get_shader_parameter("has_map"))
	# Tab: Regel aus SelectTargetRule.lua (höchstens R m); am Start steht keins so nah -> nichts gewählt
	var p = w.player.global_position
	var cam_dir = -w.player.camera.global_basis.z
	var expect: Array = w.tab_candidates(p, cam_dir)
	_check("Tab-Regel aus SelectTargetRule.lua (r %s, R %s, Winkel %s)" % [h.tab_rule["r"], h.tab_rule["R"], h.tab_rule["angle"]],
		h.tab_rule["R"] == 20.0 and h.tab_rule["r"] == 5.0)
	_key(KEY_TAB, true)
	_key(KEY_TAB, false)
	await _until(func(): return w.target_id != 0, 2.0)
	_check("Tab am Start: %d Monster in Reichweite, gewählt %d" % [expect.size(), w.target_id],
		(expect.is_empty() and w.target_id == 0) or (not expect.is_empty() and w.target_id == expect[0]) and not h.chat_focused())
	# Kandidaten neben einem Tab-wählbaren Monster: es kommt zuerst, auch hinter der Kamera bis r
	var monster = null
	for n in w.npcs.values():
		var i = w.npc_data.info(n.tid)
		if not i["npc"] and i["tab"]:
			monster = n
	var near: Array = w.tab_candidates(monster.global_position + Vector3(3, 0, 0), Vector3(1, 0, 0)) if monster != null else []
	var far: Array = w.tab_candidates(monster.global_position + Vector3(-15, 0, 0), Vector3(-1, 0, 0)) if monster != null else []
	_check("Tab-Kandidaten: 3 m daneben dabei, 15 m hinter der Kamera nicht", monster != null and monster.id in near
		and not monster.id in far)
	# Monster wie mit Tab auswählen (Server, Fenster, Ring)
	if monster != null:
		w.select_target(monster.id)
	await _until(func(): return w.target_kind == "monster", 3.0)
	_check("Monster als Ziel (%s, Stufe %s)" % [h.dlg("TargetMonster").get_text("Txt_Name"), h.dlg("TargetMonster").get_text("Txt_LV")],
		w.target_kind == "monster" and h.dlg("TargetMonster").visible and h.dlg("TargetMonster").get_text("Txt_LV") == str(monster.level))
	await _frames(2)
	var circle = clampi(int(w.npc_data.info(monster.tid).get("circle", 0)) + 1, 0, 5) if monster != null else -1
	var ring_pos = w.attack_fx.placement(w._ring).origin if w._ring != null else Vector3.INF
	var ring_shown = w._ring != null and (w.attack_fx.fx.is_shown(w._ring) if typeof(w._ring) == TYPE_INT else w._ring.visible)
	if typeof(w._ring) == TYPE_INT: # gebündelt (C3): der Ring steckt in mindestens einem gezeichneten Bündel
		ring_shown = ring_shown and w.attack_fx.fx.last_draw_count() > 0
	_check("Ring unter dem Ziel: 目标被选中%d.gfx (id_circle + 1 = %d, %s)" % [w._ring_idx, circle, "nativ" if typeof(w._ring) == TYPE_INT else "Knoten"],
		ring_shown and w._ring_idx == circle and ring_pos.distance_to(w._target_node().global_position) < 0.2
		and (typeof(w._ring) == TYPE_INT) == (w.attack_fx.fx != null and w.attack_fx.native(w.RING_GFX[circle])))
	await _shot("3_target")
	# Klick auf Lady Vestry (Kamera zu ihr gedreht)
	var vestry = null
	for n in w.npcs.values():
		if n.tid == VESTRY:
			vestry = n
	if vestry != null:
		var d: Vector3 = vestry.global_position - w.player.global_position
		w.player.cam_yaw.rotation.y = atan2(-d.x, -d.z)
		await _frames(3)
		var at = vestry.global_position + Vector3(0, vestry.height * 0.6, 0)
		var screen = w.player.camera.unproject_position(at)
		_click(screen)
		await _until(func(): return w.target_id == vestry.id, 3.0)
	_check("Klick wählt Lady Vestry (NPC-Fenster: %s)" % (h.dlg("TargetNPC").get_text("Txt_Name") if h.dlg("TargetNPC") != null else "-"),
		vestry != null and w.target_id == vestry.id and w.target_kind == "npc" and h.dlg("TargetNPC").visible
		and not h.dlg("TargetMonster").visible)
	_check("Klick auf eine Figur läuft nicht", w.player.target == null)
	# B3: Mauszeiger des Spiels (cursors\, CECHostPlayer::EstimateCursor) - NPC talk, Monster attack, Sammelpunkt dig, sonst normal
	var gc = ls.cursor
	var gmine = null
	for n in w.npcs.values():
		if w.npc_data.info(n.tid).get("mine", false) and int(w.npc_data.info(n.tid).get("task", 0)) == 0:
			gmine = n
	var gmine_kind = LoginScreen.GameCursor.DIG_0 + clampi(int(w.npc_data.info(gmine.tid).get("cursor", 0)), 0, 5) if gmine != null else -1
	_check("Mauszeiger: %d Zeiger gelesen, über Lady Vestry %d (talk), Monster %d (attack), Sammelpunkt %d (%d), Boden %d, jetzt %d" % [
		gc.loaded if gc != null else 0, w.cursor_kind(vestry.id) if vestry != null else -1, w.cursor_kind(monster.id) if monster != null else -1,
		w.cursor_kind(gmine.id) if gmine != null else -1, gmine_kind, w.cursor_kind(0), gc.kind if gc != null else -1], gc != null
		and gc.loaded >= 20 and vestry != null and w.cursor_kind(vestry.id) == LoginScreen.GameCursor.TALK and monster != null
		and w.cursor_kind(monster.id) == LoginScreen.GameCursor.ATTACK and w.cursor_kind(0) == LoginScreen.GameCursor.NORMAL
		and (gmine == null or w.cursor_kind(gmine.id) == gmine_kind) and gc.current_image() != null and gc.current_image().get_width() == 32)
	# B3: Linksklick auf den Boden -> Pfeil 程序联入\指向标.gfx am Ziel (0,2 m über dem Boden), mit den gekreuzten Flächen der
	# Billboard-Decals (ID 102), weg bei der Ankunft
	# Kamera von Lady Vestry weg drehen, dann 3 m vor die Figur auf den Boden klicken
	var yaw_keep = w.player.cam_yaw.rotation.y
	w.player.cam_yaw.rotation.y += PI * 0.5
	await _frames(3)
	var fwd = -w.player.camera.global_basis.z.slide(Vector3.UP).normalized()
	_click(w.player.camera.unproject_position(w.player.global_position + fwd * 3.0))
	await _frames(3)
	var mark = w.move_mark
	var crosses = 0
	if typeof(mark) == TYPE_INT: # nativ: Kreuz-Flächen (102) der Vorlage und ihrer Unter-GFX (指向标.gfx ist ein Container)
		var todo = [w.MOVE_TARGET_GFX]
		var seen = {}
		while not todo.is_empty():
			var gp = str(todo.pop_back())
			if seen.has(gp.to_lower()):
				continue
			seen[gp.to_lower()] = true
			crosses += w.attack_fx.fx.element_infos(gp).filter(func(i): return int(i["kind"]) == 102).size()
			todo.append_array(Array(w.attack_fx.fx.sub_paths(gp)))
	elif mark != null:
		crosses = mark.find_children("Sprite3D_GFX_Kreuz", "", true, false).size()
	var mark_up = w.attack_fx.placement(mark).origin.y - (w.player.target as Vector3).y if mark != null and w.player.target is Vector3 else -1.0
	var had_mark = mark != null # nach der Ankunft ist der Knoten freigegeben
	await _until(func(): return w.player.target == null, 8.0)
	await _frames(3)
	w.player.cam_yaw.rotation.y = yaw_keep
	_check("Klick auf den Boden: Pfeil %s, %.2f m über dem Ziel, %d gekreuzte Flächen (ID 102), nach der Ankunft weg %s" % [
		str(had_mark), mark_up, crosses, str(w.move_mark == null)], had_mark and absf(mark_up - 0.2) < 0.05
		and crosses >= 1 and w.move_mark == null)
	# Kopf-Texte wie das Original (pate.gd): Spielschrift fzxh1jw, 12 Punkt, feste Bildschirmgröße; Chat-Schatten hart (1 Pixel)
	var cam_px = 2.0 * tan(deg_to_rad(w.player.camera.fov) / 2.0) / w.get_viewport().get_visible_rect().size.y
	var vl: Label3D = vestry.label if vestry != null else null
	var chat_text = h.dlg("ChatInfo").item("Txt_Content") if h.dlg("ChatInfo") != null else null
	_check("Namen: Schrift %s, %d px (12 pt), feste Größe %s, Pixel %.5f (Kamera %.5f), Quest-Symbol fest %s; Chat-Schatten gedehnt %s" % [
		str(vl.font.resource_name if vl != null and vl.font != null else "-"), vl.font_size if vl != null else 0, str(vl.fixed_size if vl != null else false),
		vl.pixel_size if vl != null else 0.0, cam_px, str(vestry.quest_icon.fixed_size if vestry != null and vestry.quest_icon != null else "-"),
		str(chat_text.get_theme_constant("shadow_outline_size") if chat_text != null else "-")], vl != null and vl.font is FontFile
		and vl.font_size == maxi(8, roundi(16.0 * h.aui.ui_scale())) and vl.fixed_size and absf(vl.pixel_size - cam_px) < 0.00001
		and (vestry.quest_icon == null or vestry.quest_icon.fixed_size) and chat_text != null
		and chat_text.get_theme_constant("shadow_outline_size") == 0)
	_key(KEY_F1, true)
	_key(KEY_F1, false)
	await _until(func(): return w.target_id == w.my_id, 3.0)
	_check("F1 wählt die eigene Figur (%s)" % h.dlg("TargetPlayer").get_text("Txt_Name"), w.target_kind == "player"
		and h.dlg("TargetPlayer").visible and h.dlg("TargetPlayer").get_text("Txt_Name") == w.info["char"]["name"])
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	await _frames(3)
	_check("Esc wählt ab", w.target_id == 0 and not h.dlg("TargetPlayer").visible and not h.menu_open())
	# Seitenrichtige Ansicht (local_player.gd MIRROR_VIEW): Bild gespiegelt wie Direct3D (mirror_view.gd: normale Kamera, das
	# fertige 3D-Bild waagrecht gespiegelt - mit gespiegelter Kamera stimmten die Schatten nicht); Blick nach Norden (+Z): Osten (+X)
	# rechts wie im Original und auf Minimap / Gebietskarte; der Haken der rechten Hand erscheint von hinten rechts; D läuft auf
	# dem Bildschirm nach rechts, Ziehen mit der rechten Maustaste nach rechts dreht die Ansicht nach rechts (ein Punkt vor der
	# Kamera wandert nach links); der Mausstrahl trifft, was unter der Maus zu sehen ist
	var cam: Camera3D = w.player.camera
	var det = cam.get_camera_transform().basis.determinant()
	var flip = w.player.get_node_or_null("Spiegelung") != null
	var sx = func(p: Vector3) -> float: return MirrorView.render_point(cam.get_viewport(), cam.unproject_position(p)).x # Bildschirm-X
	var q0 = w.player.global_position
	_key(KEY_D, true)
	await create_timer(0.3).timeout
	_key(KEY_D, false)
	await _physics(3)
	var q1 = w.player.global_position
	var strafe = sx.call(q1) - sx.call(q0)
	var ahead = cam.global_position - cam.global_basis.z * 10.0
	var ax0 = sx.call(ahead)
	var rb = InputEventMouseButton.new()
	rb.button_index = MOUSE_BUTTON_RIGHT
	rb.pressed = true
	w.player._unhandled_input(rb)
	var drag = InputEventMouseMotion.new()
	drag.relative = Vector2(40, 0)
	w.player._unhandled_input(drag)
	rb.pressed = false
	w.player._unhandled_input(rb)
	await _frames(2)
	var ax1 = sx.call(ahead)
	var ray = cam.project_ray_normal(MirrorView.render_point(cam.get_viewport(), Vector2(ax1, cam.unproject_position(ahead).y)))
	var yaw0 = w.player.cam_yaw.rotation.y
	w.player.cam_yaw.rotation.y = PI
	await _frames(2)
	var mid_n = w.player.global_position + Vector3(0, 1, 12)
	var east = sx.call(mid_n + Vector3(3, 0, 0)) - sx.call(mid_n)
	# rechte Hand: Kamera hinter der Figur (Blickrichtung der Figur), Haken HH_righthandweapon gegenüber der Figurenmitte
	var hand = 0.0
	var sk_list = w.player.model.find_children("*", "Skeleton3D", true, false) if w.player.model != null else []
	if not sk_list.is_empty():
		var sk: Skeleton3D = sk_list[0]
		var bi = sk.find_bone("HH_righthandweapon")
		if bi >= 0:
			w.player.cam_yaw.rotation.y = w.player.model.rotation.y + PI
			await _frames(2)
			var hp = sk.global_transform * sk.get_bone_global_pose(bi).origin
			hand = sx.call(hp) - sx.call(w.player.model.global_position + Vector3(0, hp.y - w.player.model.global_position.y, 0))
	w.player.cam_yaw.rotation.y = yaw0
	await _frames(2)
	_check("Seitenrichtige Ansicht: Bild gespiegelt %s, Kamera normal (Det. %.0f), Blick nach Norden: Osten rechts (%+.0f px), rechte Hand von hinten rechts (%+.0f px), D läuft nach rechts (%+.0f px), Ziehen nach rechts dreht nach rechts (%+.0f px), Mausstrahl %.3f" % [
		str(flip), det, east, hand, strafe, ax1 - ax0, ray.dot((ahead - cam.global_position).normalized())], flip == w.LocalPlayer.MIRROR_VIEW and det > 0.0
		and (east > 0.5) == w.LocalPlayer.MIRROR_VIEW and (hand > 0.5) == w.LocalPlayer.MIRROR_VIEW and q1.distance_to(q0) > 0.3
		and strafe > 0.5 and ax1 < ax0 - 0.5 and ray.dot((ahead - cam.global_position).normalized()) > 0.999) # ohne Fenster nur 64 px breit
	# Chat
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	await _frames(2)
	_check("Enter öffnet die Chat-Eingabe", h.chat_focused())
	var before = w.player.global_position
	_key(KEY_W, true)
	await create_timer(0.5).timeout
	_key(KEY_W, false)
	await _physics(3)
	_check("W läuft beim Tippen nicht", w.player.global_position.distance_to(before) < 0.05)
	h._chat_edit.text = "Hallo aus dem Welt-Test!"
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	var mine = func(): return h.chat_lines.any(func(l): return l.contains("Hallo aus dem Welt-Test!"))
	_check("Enter sendet, eigene Nachricht im Verlauf", await _until_ok(mine, 3.0) and not h.chat_focused())
	var heard = func(): return other_pushes.any(func(e): return e[0] == "chat" and e[1]["text"] == "Hallo aus dem Welt-Test!")
	_check("zweiter Spieler hört sie", await _until_ok(heard, 3.0))
	await other.say("Hallo zurück vom Gast")
	var theirs = func(): return h.chat_lines.any(func(l): return l.contains("Hallo zurück vom Gast") and l.contains("Gast"))
	_check("Nachricht des zweiten im Verlauf", await _until_ok(theirs, 3.0))
	await _chat_channels(w, other)
	await _shot("4_chat")
	# Skin wechseln und zurück
	var lines = h.chat_lines.size()
	var skin0 = h.skin
	h.open_menu()
	h.dlg("Quit").send("Btn_ChangeUI")
	await _until(func(): return w.hud != h and w.hud.skin != h.skin, 5.0)
	var h1 = w.hud
	_check("Fenster wechseln: Skin %d, Kopf und Verlauf da" % h1.skin, h1.aui.visible and h1.dlg("CharHead").visible
		and h1.dlg("CharHead").get_text("Txt_HP") == "1500/1500" and h1.chat_lines.size() == lines)
	await _shot("4b_skin%d" % h1.skin)
	h1.open_menu()
	h1.dlg("Quit").send("Btn_ChangeUI")
	await _until(func(): return w.hud != h1, 5.0)
	_check("und zurück zu Skin %d" % w.hud.skin, w.hud.skin == skin0 and w.hud.dlg("CharHead").visible)

# Erste Menschen-Quest über die Oberfläche
func _quests(w) -> void:
	var h = w.hud
	var vestry = null
	var adam = null
	for n in w.npcs.values():
		if n.tid == VESTRY:
			vestry = n
		elif n.tid == ADAM:
			adam = n
	var trace: Array = h.trace_items()
	var vname = w.npc_data.info(VESTRY)["name"]
	_check("Verfolgung: %s" % str(trace), not trace.is_empty() and trace[0].size() >= 3 and trace[0][2].contains(vname))
	_check("Symbol über Lady Vestry (abschließbar)", vestry != null and vestry.quest_icon != null and vestry.quest_icon.visible)
	await _shot("6_quest_icon")
	# zweimal wählen = ansprechen
	w.select_target(vestry.id)
	await _until(func(): return w.target_id == vestry.id, 3.0)
	w.select_target(vestry.id)
	await _until(func(): return h.npc_open(), 5.0)
	var entries: Array = h.npc_entries
	_check("Fenster von Lady Vestry mit 'Aufwachen' (%s)" % str(entries.map(func(e): return e["title"])),
		h.npc_open() and entries.any(func(e): return e["id"] == 5699))
	await _shot("7_npc")
	_check("Teil 1 über das Gespräch abgeschlossen", await _talk_through(w, 5699, 5700))
	_check("Verfolgung: weiter mit 'Was ist passiert?' bei Adam (%s)" % str(h.trace_items()),
		h.trace_items()[0].any(func(l): return l.contains(w.npc_data.info(ADAM)["name"])))
	# Verfolgung: Titel öffnet die Beschreibung, "-" klappt ein / aus, NPC als grüner Link
	var qid = int(h.trace_entries[0]["id"])
	var text: String = h._trace_label.text
	_check("Verfolgung: Adam als grüner Link (%s)" % text.replace("\n", " | "), text.contains("[url=npc:%d][color=%s][u]" % [ADAM, h.LINK_COLOR])
		and text.contains("[url=quest:%d]" % qid) and text.contains("[url=fold:%d]-" % qid))
	h._trace_label.meta_clicked.emit("quest:%d" % qid)
	await _frames(2)
	var des = h.dlg("QuestMinionDes")
	_check("Klick auf den Titel öffnet die Beschreibung links daneben (%s)" % (des.get_text("Txt_Content").left(40) if des != null else "-"),
		h.des_open() and des.get_text("Txt_Content").length() > 20 and des.item("Txt_QuestItem").text.contains("npc:%d" % ADAM)
		and des.position.x + des.size.x <= h.dlg("QuestMinion").position.x + 1.0)
	await _shot("7b_quest_des")
	h._trace_label.meta_clicked.emit("quest:%d" % qid)
	await _frames(2)
	_check("zweiter Klick schließt sie", not h.des_open())
	h._trace_label.meta_clicked.emit("fold:%d" % qid)
	await _frames(1)
	var folded: String = h._trace_label.text
	h._trace_label.meta_clicked.emit("fold:%d" % qid)
	await _frames(1)
	_check("'-' klappt die Quest ein, '+' wieder aus", not folded.contains("npc:%d" % ADAM) and folded.contains("[url=fold:%d]+" % qid)
		and h._trace_label.text == text)
	# zu Adam über den Link: zwischen ihm und Lady Vestry steht eine Plattform
	var from = w.player.global_position
	h._trace_label.meta_clicked.emit("npc:%d" % ADAM)
	await _until(func(): return w.player.following(), 3.0)
	var path: PackedVector3Array = w.player.path
	_check("Link startet die Autoroute (%d Wegpunkte, Ziel-Marke auf der Minimap)" % path.size(), w.routing() and path.size() >= 3
		and h.route_target != null)
	var bends = path.size() >= 3 and _off_line(path, from, adam.global_position) > 1.5
	_check("Weg führt um die Plattform herum", bends)
	await _until(func(): return h.npc_open(), 40.0)
	_check("Figur läuft zu Adam, sein Fenster geht auf (%.1f m)" % w.player.global_position.distance_to(adam.global_position),
		h.npc_open() and w.talk_npc == adam.id and not w.routing() and h.route_target == null)
	await _shot("7c_adam")
	_check("Teil 2 bei Adam", await _talk_through(w, 5700, 5701))
	_check("Verfolgung: zurück zu Lady Vestry als Link", h._trace_label.text.contains("[url=npc:%d]" % VESTRY))
	h._trace_label.meta_clicked.emit("npc:%d" % VESTRY)
	await _until(func(): return h.npc_open(), 40.0)
	_check("zurück bei Lady Vestry über den Link", h.npc_open() and w.talk_npc == vestry.id)
	var done = await _talk_through(w, 5701, 0)
	await _until(func(): return h.chat_lines.any(func(l): return l.contains("120 EXP")), 3.0)
	var lines = h.chat_lines.filter(func(l): return l.contains("ffff00"))
	_check("Quest erfüllt: Meldung, 120 EXP (40 * Stufenfaktor 3), Gegenstand im Chat (%d Zeilen)" % lines.size(), done and lines.size() >= 3
		and h.chat_lines.any(func(l): return l.contains("120 EXP")))
	_check("Werte: Stufe 2, 50 / 140 EXP (Balken %.0f %%)" % h.dlg("ExpBar").item("Pro_Exp").value, w.info.get("exp") == 50
		and int(h.stats.get("level", 1)) == 2 and absf(h.dlg("ExpBar").item("Pro_Exp").value - 100.0 * 50 / 140) < 1.0)
	_exp_bar(h)
	await _bars_and_links(w)
	_class_bars(h)
	await _faces(w)
	await _until(func(): return vestry.quest_icon != null and vestry.quest_icon.visible, 3.0)
	_check("Lady Vestry bietet die Folgequest an (Symbol)", vestry.quest_icon != null and vestry.quest_icon.visible)
	# Folgequest annehmen
	w.select_target(vestry.id)
	await _until(func(): return h.npc_open(), 5.0)
	_check("Folgequest 'Greift zu den Waffen!' im Fenster", h.npc_entries.any(func(e): return e["id"] == 5679))
	_check("Folgequest angenommen", await _talk_through(w, 5679, 7994))
	_check("Verfolgung: 5679 (%s)" % str(h.trace_items()), h.trace_items().any(func(t): return t[0].contains(Hud_plain(w.quest_data.task(5679)["name"]))))
	await _shot("8_quest_done")
	# Quest-Fenster (Q)
	_key(KEY_Q, true)
	_key(KEY_Q, false)
	await _until(func(): return h.quest_open(), 3.0)
	var ql: Array = h.quest_list
	_check("Q öffnet das Quest-Fenster mit 5679, Beschreibung, nicht aufgebbar (%s)" % str(ql.map(func(e): return e["name"])),
		h.quest_open() and ql.any(func(e): return e["id"] == 5679 and str(e["description"]).length() > 20)
		and h.quest_selected != 0 and h.dlg("Quest").item("Btn_Abandon").disabled)
	var qc = h.dlg("Quest").item("Txt_Content")
	var qsub = h.dlg("Quest").item("Sub_QuestContent")
	_check("Q: Beschreibung rollt (Mausrad, Leiste) und endet im Unterdialog (%s, Höhe %.0f von %.0f, Inhalt %d)" % [
		str(qc.scroll_active) if qc is RichTextLabel else "-", qc.position.y + qc.size.y if qc != null else -1.0,
		qsub.size.y if qsub != null else -1.0, qc.get_content_height() if qc is RichTextLabel else -1],
		qc is RichTextLabel and qc.scroll_active and qc.mouse_filter == Control.MOUSE_FILTER_STOP and qsub != null
		and qc.position.y + qc.size.y <= qsub.size.y + 0.5)
	await _shot("9_quests")
	await _quest_popups(w)
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	await _frames(3)
	_check("Esc schließt das Quest-Fenster", not h.quest_open())
	await _inventory(w)
	await _combat(w)
	# NPC in einem anderen Gebiet: den Ort sagt der Server (quest_where "npc", B19); die task_npc.data des Clients ist neuer und
	# hat manche NPCs dieser Welt schon woanders (Werwolf-NPCs in s43) - so einer bekommt trotzdem eine Autoroute
	var far_tid = 0
	var moved_tid = 0
	for tid in w.quest_data.npc_pos:
		if int(w.quest_data.npc_pos[tid][0]) == int(w.info.get("world", 0)) or (far_tid != 0 and moved_tid != 0):
			continue
		var wr = await w.session.quest_where("npc", tid, 0)
		await create_timer(0.025).timeout # höchstens 40 Anfragen / s: der Server trennt ab 60 / s (Flutbremse, mit den Positionen)
		var ww = int(wr.get("data", {}).get("world", 0))
		if wr["code"] == Proto.Code.OK and ww == -1 and far_tid == 0:
			far_tid = tid
		elif wr["code"] == Proto.Code.OK and ww == int(w.info.get("world", 0)) and moved_tid == 0:
			moved_tid = tid
	var lines_far = h.chat_lines.size()
	w.route_npc(far_tid)
	var far_name = Hud_plain(str(w.npc_data.info(far_tid)["name"]))
	await _until(func(): return h.chat_lines.size() > lines_far, 3.0)
	# Meldung: "<Name> ist in einem anderen Gebiet" oder der Grund, an dem die Reise scheitert (B31f: Stufe, Geld, Map fehlt)
	var far_said = Hud_plain(h.chat_lines.back()) if not h.chat_lines.is_empty() else ""
	var why_starts = [h.texts()["level_low"].get_slice("%d", 0), h.texts()["map_not_here"].get_slice("%s", 0),
		Hud_plain(h._transfer_text("NPC_TRANSMIT_ERR_MONEY"))]
	_check("NPC-Link in ein anderes Gebiet: Meldung (%s: '%s')" % [far_name, far_said], far_tid != 0 and not w.routing()
		and (far_said.contains(far_name) or why_starts.any(func(s): return far_said.begins_with(s))))
	h.chat_lines.pop_back() # keine Fehlermeldung der Quests
	if moved_tid != 0:
		var moved_name = Hud_plain(str(w.npc_data.info(moved_tid)["name"]))
		var lines_moved = h.chat_lines.size()
		w.route_npc(moved_tid)
		var moved_routes = await _until_ok(func(): return w.routing(), 5.0)
		var far_text = Hud_plain(h.texts()["route_far"] % moved_name)
		_check("NPC %d (%s) laut Client-Daten in Welt %d, laut Server hier: Autoroute statt 'anderes Gebiet' (%s)" % [moved_tid,
			moved_name, int(w.quest_data.npc_pos[moved_tid][0]), moved_routes], moved_routes
			and not h.chat_lines.slice(lines_moved).any(func(l): return Hud_plain(l).contains(far_text)))
		w.cancel_route()
		await _frames(3)
	# Klick auf die Minimap: rechts / links / unten / oben der Mitte, der erste begehbare Punkt (Karte wie das Original:
	# rechts = Welt +x, oben = Welt +z; hud._radar_mx)
	var area: Control = h._radar_marks
	var off = Vector2.ZERO
	for r in [20, 10, 30, 40]:
		for a in 8:
			var o = Vector2(r, 0).rotated(a * PI / 4.0).round()
			var wp = h.radar_to_world(o)
			var c = w.movemap.cell_of(wp.x, wp.y) if w.movemap != null else Vector2i.ZERO
			if off == Vector2.ZERO and w.movemap != null and w.movemap.passable(0, c.x, c.y):
				off = o
	var ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = area.size / 2.0 + off
	var expect = h.radar_to_world(off)
	var me_pos = w.player.global_position
	area.gui_input.emit(ev)
	await _until(func(): return w.player.following(), 3.0)
	var side = Vector2(expect.x - me_pos.x, expect.y - me_pos.z).normalized().dot(Vector2(h._radar_mx() * off.x, -off.y).normalized())
	_check("Klick auf die Minimap %s startet die Autoroute (Ziel %s, Richtung passt %.2f)" % [off, expect, side], off != Vector2.ZERO
		and w.routing() and h.route_target != null and Vector2(h.route_target.x, h.route_target.z).distance_to(expect) < 0.01
		and side > 0.9 and h._radar_mx() == (1.0 if w.LocalPlayer.MIRROR_VIEW else -1.0))
	await _shot("9b_route")
	_key(KEY_W, true)
	await _physics(3)
	_key(KEY_W, false)
	await _physics(3)
	_check("W bricht die Autoroute ab", not w.routing() and not w.player.following() and h.route_target == null)
	_check("keine Rücksetzung durch den Server beim Laufen (%d)" % _corrections, _corrections == 0)
	var errs = h.chat_lines.filter(func(l): return l.begins_with("^" + h.SYSTEM_COLOR))
	_check("keine Fehlermeldung der Quests im Chat (%s)" % str(errs), errs.is_empty())
	w.select_target(0)
	await _frames(3)

# Inventar, Charakter, Waffenregal, Schwert anlegen, 5679 abschließen
func _inventory(w) -> void:
	var h = w.hud
	var bag_pos = func(id: int) -> int:
		for pos in h.inventory["bag"]:
			if h.inventory["bag"][pos][0] == id:
				return pos
		return -1
	_key(KEY_B, true)
	_key(KEY_B, false)
	await _until(func(): return h.window_open(h.INVENTORY), 3.0)
	var inv = h.dlg(h.INVENTORY)
	var apos = bag_pos.call(ARMOR)
	var slot: Control = inv.item("Item_%02d" % apos) if apos >= 0 else null
	_check("B öffnet das Inventar: Rüstung mit Symbol, Belegung %s" % inv.get_text("Txt_BagNum"), h.window_open(h.INVENTORY)
		and slot != null and slot.get_node("Symbol").texture != null and inv.get_text("Txt_BagNum") == "1/24"
		and inv.item("Item_30").get_node("Sperre").visible)
	h._on_slot_hover("bag", apos)
	var tip: String = h.tooltip_text()
	var armor_name = Hud_plain(w.item_data.info(ARMOR)["name"])
	_check("Tooltip wie das Original (LuaItemDesc %s): %s" % [w.item_data.desc != null and w.item_data.desc.ready(), tip.replace("\n", " | ")],
		w.item_data.desc != null and w.item_data.desc.ready() and tip.contains(armor_name) and tip.contains("34")
		and h._tooltip_text.text.contains("[img"))
	# Seelenmünzen (Z4): Zeile über den Goldmünzen sichtbar, mit Hinweis aus dem XML; Wert aufgeteilt wie das Gold
	var bind_before = int(h.stats.get("bind_money", 0))
	w._on_pushed("stats", {"bind_money": 1234567})
	var hint_node: Control = inv.item("Img_FrameBindMoney_Back_1")
	var row = [inv.get_text("Txt_BindMoney0"), inv.get_text("Txt_BindMoney1"), inv.get_text("Txt_BindMoney2"), inv.get_text("Txt_BindMoney3")]
	_check("Inventar: Seelenmünzen-Zeile '%s' %s, Hinweis '%s'" % [inv.get_text("Lab_BindMoney"), str(row),
		hint_node.tooltip_text.get_slice("\n", 0) if hint_node != null else "-"], inv.is_shown("Lab_BindMoney") and inv.is_shown("Txt_BindMoney3")
		and inv.is_shown("Img_FrameBindMoney") and row == ["1", "23", "45", "67"] and inv.get_text("Lab_BindMoney") != ""
		and hint_node != null and hint_node.tooltip_text.contains(inv.get_text("Lab_BindMoney").substr(0, 4))) # Eng: "Soul Coin(s)"
	var gain = h.texts()["gain_bind"] % h.money_text(321)
	w._on_pushed("kill", {"id": 0, "tid": 0, "exp": 0, "bind": 321})
	_check("Chat: '%s'" % gain, h.chat_lines.any(func(l): return l.contains(gain)) and gain.contains("3"))
	await _shot("10_inventory")
	w._on_pushed("stats", {"bind_money": bind_before})
	h.hide_tooltip()
	var body_before = _skin(w.player.model, "body")
	_right_click(slot)
	await _until(func(): return h.inventory["equip"].get(3, 0) == ARMOR, 3.0)
	await _frames(3)
	_check("Rechtsklick legt die Rüstung an, die Figur trägt sie (neuer Körper-Skin)", h.inventory["equip"].get(3, 0) == ARMOR
		and bag_pos.call(ARMOR) < 0 and _skin(w.player.model, "body") != null and _skin(w.player.model, "body") != body_before)
	_key(KEY_C, true)
	_key(KEY_C, false)
	await _until(func(): return h.window_open(h.CHARACTER), 3.0)
	var ch = h.dlg(h.CHARACTER)
	await _frames(5)
	var figure = ch.is_shown("Img_Male") != ch.is_shown("Img_Female")
	_check("C öffnet das Charakter-Fenster: Rüstung, Verteidigung %s, Mana %s, %s (Figur als Bild wie im Original %s, kein 3D-Bild)" % [
		ch.get_text("Txt_Defense"), ch.get_text("Txt_Mp"), ch.get_text("Txt_Prof1"), str(figure)], h.window_open(h.CHARACTER)
		and ch.item("Equip_03").get_node("Symbol").texture != null and ch.get_text("Txt_Defense") == "96" and ch.get_text("Txt_Mp").ends_with("/587")
		and ch.get_text("Txt_Damage") == "201-201" and figure and not "preview" in h and h.find_child("Figurenbild", true, false) == null)
	await _shot("11_character")
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	await _frames(3)
	_check("Esc schließt Inventar und Charakter", not h.window_open(h.INVENTORY) and not h.window_open(h.CHARACTER))
	# zu Johnny über den Link in der Verfolgung
	_check("Verfolgung: Johnny als Link", h._trace_label.text.contains("[url=npc:%d]" % JOHNNY))
	h._trace_label.meta_clicked.emit("npc:%d" % JOHNNY)
	await _until(func(): return h.npc_open(), 60.0)
	var johnny = w.npcs.get(w.talk_npc)
	_check("Autoroute zu Johnny, sein Fenster geht auf", h.npc_open() and johnny != null and johnny.tid == JOHNNY)
	_check("Teil 7994 bei Johnny", await _talk_through(w, 7994, 8366))
	var text: String = h._trace_label.text
	var sword_name = Hud_plain(w.item_data.info(SWORD)["name"])
	_check("Verfolgung: %s 0/1 mit Link zum Waffenregal" % sword_name, text.contains(sword_name + " 0/1") and text.contains("[url=pos:"))
	var rack_where = await w.session.quest_where("item", SWORD, 8366) # Ziel-Link des Gegenstands (Z3): Sammelpunkt der Quest
	_check("Verfolgung: %s als Ziel-Link (item:%d:8366), Server kennt den Sammelpunkt (%s)" % [sword_name, SWORD, Proto.text(rack_where["code"])],
		text.contains("[url=item:%d:8366]" % SWORD) and rack_where["code"] == Proto.Code.OK)
	var at = text.find("[url=pos:")
	var meta = text.substr(at + 5, text.find("]", at) - at - 5)
	h._trace_label.meta_clicked.emit(meta)
	await _until(func(): return w.player.following(), 3.0)
	_check("Koordinaten-Link startet die Autoroute (%s)" % meta, w.routing())
	await _until(func(): return not w.routing(), 40.0)
	var rack = null
	for n in w.npcs.values():
		if n.tid == RACK:
			rack = n
	_check("am Waffenregal angekommen (%.1f m)" % (w.player.global_position.distance_to(rack.global_position) if rack != null else -1.0),
		rack != null and w.player.global_position.distance_to(rack.global_position) < 8.0 and rack.model != null)
	var rp: Array = rack_where["data"].get("pos", [0, 0, 0])
	_check("quest_where nannte dieses Waffenregal (%.1f m daneben)" % (Vector3(rp[0], rp[1], rp[2]).distance_to(rack.global_position) if rack != null else -1.0),
		rack != null and Vector3(rp[0], rp[1], rp[2]).distance_to(rack.global_position) < 1.0)
	await _shot("12_rack")
	var rinfo: Dictionary = w.npc_data.info(RACK)
	var glow_before = w.attack_fx.attached(w._mine_glow.get(rack.id)) and (typeof(w._mine_glow[rack.id]) == TYPE_INT or rack.get_node_or_null("Quest_Glitzer") != null)
	w.select_target(rack.id)
	await _until(func(): return h.progress_shown(), 10.0)
	_check("Klick auf das Regal: Sammeln mit Fortschrittsbalken (%s)" % h.dlg(h.PROGRESS).get_text("Txt_info"), h.progress_shown())
	# B10: Quest-Sammelpunkt glitzert (task_in läuft), Sammel-Aktion der Vorlage (Start / Schleife in der Waffen-Variante)
	var acts: Array = w.gathering.get("acts", [])
	var cur = str(w.player.anim.current_animation) if w.player.anim != null else ""
	_check("Waffenregal (task_in %d) glitzert vor dem Sammeln (%s); Sammel-Aktion %s (Art %d '%s'), läuft '%s'" % [int(rinfo.get("task", 0)),
		glow_before, str(acts), int(rinfo.get("act_type", 0)), str(rinfo.get("action", "")), cur], glow_before
		and (acts.is_empty() if w.gather_acts(rinfo).is_empty() else (cur == acts[0] or cur == acts[1])))
	# Sammeln am Boden (Art 0, z.B. Lagerfeuer 14554, Kürbis 21072): nur die Schleife <action>_<Waffe> wie PlayVocationAction
	var fire_acts = w.gather_acts(w.npc_data.info(14554))
	var pump_acts = w.gather_acts(w.npc_data.info(21072))
	_check("Sammeln am Boden (Art 0, nur Schleife): Lagerfeuer %s, Kürbis %s" % [str(fire_acts), str(pump_acts)],
		fire_acts.size() == 3 and fire_acts[0] == "" and fire_acts[2] == "" and str(fire_acts[1]).begins_with("开锁循环")
		and pump_acts.size() == 3 and pump_acts[0] == "" and pump_acts[2] == "" and str(pump_acts[1]).begins_with("采摘循环"))
	await _shot("13_gather")
	await _until(func(): return bag_pos.call(SWORD) >= 0 and not h.progress_shown(), 10.0)
	await _until(func(): return w.quest_data.is_active(7997), 3.0)
	_check("Schwert in der Tasche (Chat), 8366 erfüllt, weiter mit 7997", bag_pos.call(SWORD) >= 0 and w.quest_data.is_active(7997)
		and h.chat_lines.any(func(l): return l.contains(sword_name)))
	_check("nach dem Sammeln kein Glitzer mehr am Waffenregal", not is_instance_valid(rack) or (rack.get_node_or_null("Quest_Glitzer") == null
		and not w._mine_glow.has(rack.id)))
	# Ziehen auf den Waffenplatz
	_key(KEY_B, true)
	_key(KEY_B, false)
	_key(KEY_C, true)
	_key(KEY_C, false)
	await _frames(3)
	var drag = {"kind": "bag", "idx": bag_pos.call(SWORD), "id": SWORD}
	_check("Waffenplatz nimmt das Schwert an, der Körperplatz nicht", h._slot_can_drop(Vector2.ZERO, drag, "equip", 0)
		and not h._slot_can_drop(Vector2.ZERO, drag, "equip", 3))
	h._slot_drop(Vector2.ZERO, drag, "equip", 0)
	await _until(func(): return h.inventory["equip"].get(0, 0) == SWORD, 3.0)
	await _frames(5)
	var weapon = w.player.model.get_node_or_null("Skeleton3D/Waffe")
	_check("Schwert angelegt: an der Figur (außerhalb des Kampfes auf dem Rücken: %s), Angriff %s, Leben %s" % [
		weapon.bone_name if weapon != null else "-", ch.get_text("Txt_Damage"), ch.get_text("Txt_Hp")],
		h.inventory["equip"].get(0, 0) == SWORD and weapon != null and weapon.get_child_count() > 0 and weapon.bone_name == "HH_背_巨剑"
		and ch.get_text("Txt_Damage") == "301-321" and ch.get_text("Txt_Hp").ends_with("/1730"))
	await _shot("14_sword")
	_right_click(ch.item("Equip_00"))
	await _until(func(): return bag_pos.call(SWORD) >= 0, 3.0)
	await _frames(3)
	_check("Rechtsklick legt das Schwert ab (wieder in der Tasche, keine Waffe an der Figur)", bag_pos.call(SWORD) >= 0
		and w.player.model.get_node_or_null("Skeleton3D/Waffe") == null)
	_right_click(inv.item("Item_%02d" % bag_pos.call(SWORD)))
	await _until(func(): return h.inventory["equip"].get(0, 0) == SWORD, 3.0)
	_check("und wieder angelegt", h.inventory["equip"].get(0, 0) == SWORD)
	# GUI-Fahrplan G10: Ausrüstungsvergleich - Kasten rechts neben dem Tooltip mit dem angelegten Teil am selben Platz
	var cmp = h.compare_text(ARMOR)
	h.show_tooltip(h.items.tooltip(ARMOR, 1, h.me, h.texts(), h.class_name_of), cmp)
	var t1: Control = h._tooltip
	var t2: Control = h._tooltip2
	var beside = t2.visible and (t2.position.x >= t1.position.x + t1.size.x or t2.position.x + t2.size.x <= t1.position.x)
	var cmp_text = h.compare_tooltip_text()
	h.equip_compare = false
	var off = h.compare_text(ARMOR)
	h.equip_compare = true
	h.hide_tooltip()
	_check("Ausrüstungsvergleich: '%s' neben dem Tooltip %s, Waffe vergleicht nicht mit der Rüstung %s, aus -> leer %s" % [
		cmp_text.get_slice("\n", 0), beside, h.compare_text(SWORD) != "" and not h.compare_text(SWORD).contains(cmp_text.get_slice("\n", 1)),
		off == ""], cmp != "" and beside and cmp_text.contains(h.items.info(ARMOR).get("name", "?")) and off == "" and not t2.visible)
	h.close_window(h.INVENTORY)
	h.close_window(h.CHARACTER)
	h._trace_label.meta_clicked.emit("npc:%d" % JOHNNY)
	await _until(func(): return h.npc_open(), 40.0)
	var lvl_native0 = w.attack_fx.native_played
	var done = await _talk_through(w, 7997, 0)
	await _until(func(): return int(h.stats.get("level", 1)) == 3, 3.0)
	await _frames(2)
	var lvl_gfx = w.attack_fx.native_played > lvl_native0 if w.attack_fx.native(w.LEVELUP_GFX) else \
		w.player.model.find_children("*", "Node3D", false, false).any(func(c): return c.has_method("player_length_ms"))
	_check("Stufenaufstieg (B10): Klang 升级音效 spielt (%s), GFX 角色升级 am Modell" % str(w.get_node_or_null("Stufenaufstieg") != null),
		w.get_node_or_null("Stufenaufstieg") != null and lvl_gfx)
	_check("5679 bei Johnny abgeschlossen: Stufe 3 (40 * 5 EXP)", done and int(h.stats.get("level", 1)) == 3
		and w.quest_data.task(5679) != {} and not w.quest_data.is_active(5679))

# Todes-Meldungen mitschneiden (npc_leave mit die): ID -> info (Rückstoß, Seelen-Kugeln)
func _note_death(what: String, d: Dictionary, deaths: Dictionary) -> void:
	if what == "npc_leave" and d.get("die", false):
		for id in d.get("ids", []):
			deaths[int(id)] = d.get("info", {}).get(str(int(id)), {})

# Kampf: 5680 (zehn Wildschweine), Treffer, Tod, EXP; Tod und Wiederbeleben bei den Giftjagdhunden
func _combat(w) -> void:
	var h = w.hud
	var me = w.my_id
	var hits_on_me = [0]
	var my_hits = [0]
	var first_hit_ms = [0] # Zeit der ersten eigenen Treffer-Meldung
	var first_hit = {} # ihre Daten (verfehlt: Leben bleibt)
	ls.session.net.pushed.connect(func(what, d): if what == "hit" and int(d["dst"]) == me: hits_on_me[0] += 1)
	ls.session.net.pushed.connect(func(what, d): if what == "hit" and int(d["src"]) == me: my_hits[0] += 1)
	ls.session.net.pushed.connect(func(what, d): if what == "hit" and int(d["src"]) == me and first_hit.is_empty(): first_hit.merge(d))
	ls.session.net.pushed.connect(func(what, d): if what == "hit" and int(d["src"]) == me and first_hit_ms[0] == 0: first_hit_ms[0] = Time.get_ticks_msec())
	var deaths = {} # ID -> info des Todes (npc_leave: Rückstoß, Seelen-Kugeln; Video-Fahrplan V5)
	ls.session.net.pushed.connect(_note_death.bind(deaths))
	var orbs0 = w.soul_fx.started
	await create_timer(0.5).timeout
	w.route_npc(JOHNNY)
	await _until(func(): return h.npc_open(), 40.0)
	_check("Johnny bietet 5680 'Wetzt Eure Knochen' an", h.npc_open() and h.npc_entries.any(func(e): return e["id"] == 5680))
	_check("5680 angenommen", await _talk_through(w, 5680, 5680))
	var loot_name = Hud_plain(w.item_data.info(BOAR_LOOT)["name"])
	_check("Verfolgung: %s 0/10" % loot_name, h._trace_label.text.contains(loot_name + " 0/10"))
	# Ziel-Link (Z3): Beute-Ziel -> das Monster, das sie fallen lässt; der Server nennt das nächste lebende Wildschwein
	var mon_link = "mon:%d:5680" % BOAR
	var linked = h._trace_label.text.contains("[url=%s]" % mon_link)
	h._trace_label.meta_clicked.emit(mon_link)
	await _until(func(): return w.routing(), 5.0)
	var goal = w.route.get("goal", Vector3.INF)
	var near_boar = INF
	for n in w.npcs.values():
		if n.tid == BOAR and not n.dead and goal is Vector3:
			near_boar = minf(near_boar, Vector2(n.global_position.x - goal.x, n.global_position.z - goal.z).length())
	var boar_name = Hud_plain(w.npc_data.display_name(w.npc_data.info(BOAR), 0))
	_check("Verfolgung: Wildschwein-Link (%s) startet die Autoroute zu '%s' (%s), %.1f m vom nächsten Wildschwein" % [str(linked),
		str(w.route.get("label", "")), boar_name, near_boar], linked and w.routing() and str(w.route.get("label", "")) == boar_name
		and near_boar < 12.0)
	w.cancel_route()
	var killed = 0
	var back_checked = false # Gegenangriff geprüft (stirbt das erste am ersten Schlag - Krit -, zählen die übrigen)
	for k in 10:
		var boar = _nearest(w, BOAR)
		if boar == null:
			break
		var bid: int = boar.id # das Modell wird nach dem Tod freigegeben
		# Zahlen ohne EXP: ist der erste Schlag tödlich, steht die EXP-Zahl sofort über dem Kopf, der Schaden erst nach dem Einschlag
		var hits_made = func(): return w.bubbles.made - int(w.bubbles.made_kinds.get(w.bubbles.EXP, 0))
		var made_k = hits_made.call()
		w.select_target(bid)
		await _until(func(): return w.target_id == bid, 3.0)
		w.select_target(bid)
		var started = func(): return w.attacking == bid or (k == 0 and my_hits[0] > 0) # Krit kann es sofort töten
		await _until(started, 30.0)
		if k == 0:
			_check("zweiter Klick auf das Wildschwein: hinlaufen und angreifen", started.call())
			await _until(func(): return my_hits[0] > 0, 6.0)
			await _frames(1)
			var early = hits_made.call() - made_k
			await _until(func(): return hits_made.call() > made_k, 3.0)
			var delay = Time.get_ticks_msec() - first_hit_ms[0]
			var hit_fx = w.attack_fx.get_children().size()
			_check("Einschlag: Treffer-GFX am Wildschwein (%d), Zahl erst danach (%d ms nach der Meldung, vorher %d)" % [hit_fx, delay, early],
				hit_fx > 0 and early == 0 and delay >= 250)
			var act = str(w.player.anim.current_animation)
			var bar = h.dlg("TargetMonster").item("Prg_HP")
			# die erste Zahl kann auch der Gegenschlag sein: auf das Leben im Ziel-Fenster warten (der erste Einschlag baut
			# sein GFX, unter Vulkan samt Shadern, das kann dauern); eine Zahl lebt nur FLOAT_TIME: mitzählen, solange gewartet wird
			var seen = [0]
			await _until(_hit_shown.bind(w, seen, bar, first_hit), 6.0)
			_check("Treffer: Aktion %s, %d schwebende Zahlen, Leben im Ziel-Fenster %.0f %%%s" % [act, seen[0], bar.value if bar != null else -1.0,
				" (verfehlt)" if first_hit.get("miss", false) else (" (erster Schlag tödlich)" if _one_shot(first_hit) else "")],
				my_hits[0] > 0 and seen[0] > 0 and bar != null
				and (bar.value < 100.0 or first_hit.get("miss", false) or _one_shot(first_hit)) and act.begins_with("普通攻击"))
			var held = w.player.model.get_node_or_null("Skeleton3D/Waffe")
			_check("im Kampf: Schwert in der Hand (%s)" % (held.bone_name if held != null else "-"), w.player.fighting and held != null
				and held.bone_name == "HH_righthandweapon")
			await _shot("15_attack")
			_key(KEY_W, true)
			await _physics(2)
			# solange W gedrückt bleibt, weicht ein neuer Normalangriff gleich wieder dem Laufen (OnMsgHstPushMove je Takt)
			var again = 0
			if w.npcs.has(bid) and not w.npcs[bid].dead:
				w._start_attack(bid)
				for i in 10:
					await physics_frame
					again = again + (1 if w.attacking != 0 else 0)
			_key(KEY_W, false)
			await _physics(2)
			_check("W beendet den Angriff, mit gedrückter W-Taste greift die Figur nicht an (%d von 10 Bildern angreifend)" % again,
				w.attacking == 0 and again <= 2)
			if w.npcs.has(bid) and not w.npcs[bid].dead:
				await _until(func(): return hits_on_me[0] > 0, 6.0)
				_check("das Wildschwein schlägt zurück (%d Treffer, Leben %s)" % [hits_on_me[0], h.stats.get("hp")], hits_on_me[0] > 0)
				back_checked = true
				# Kampfhaltung (Video-Fahrplan V4): zwischen seinen Angriffen steht es in 战斗站立, nicht in 站立
				var stands = {}
				var t_end = Time.get_ticks_msec() + 3000
				while Time.get_ticks_msec() < t_end and w.npcs.has(bid) and not w.npcs[bid].dead:
					var ca = w.npcs[bid].act_now() # GPU-Figur oder AnimationPlayer (W5)
					if ca in ["站立", "战斗站立"]:
						stands[ca] = int(stands.get(ca, 0)) + 1
					await process_frame
				_check("im Kampf: Wildschwein steht in der Kampfhaltung (%s)" % str(stands), stands.has("战斗站立") and not stands.has("站立"))
				w.select_target(bid)
				await _until(func(): return w.attacking == bid, 20.0)
		var boar_ref = weakref(boar) # das Modell kann schon freigegeben sein (Lambda mit freigegebenem Objekt = Fehler)
		var dead_seen = [false] # Modell tot gesehen, während es noch da war (unter GL kann es danach schnell frei sein)
		var removed = func():
			var b = boar_ref.get_ref()
			if b != null and b.dead:
				dead_seen[0] = true
			return not w.npcs.has(bid)
		await _until(removed, 20.0)
		if w.npcs.has(bid):
			break
		killed += 1
		if k == 0:
			await _until(_gone_or_dead.bind(boar_ref), 3.0) # nach dem Einschlag
			var dead_boar = boar_ref.get_ref()
			if dead_boar != null and dead_boar.dead:
				dead_seen[0] = true
			var exp_line = h.chat_lines.any(func(l): return l.contains("6 EXP"))
			# erster Schlag tödlich: das Modell kann nach dem Sterben schon freigegeben sein
			_check("Wildschwein stirbt sichtbar (Modell tot gesehen %s, noch da %s), Chat: 6 EXP %s%s" % [str(dead_seen[0]),
				str(dead_boar != null), str(exp_line), " (erster Schlag tödlich)" if _one_shot(first_hit) else ""],
				(dead_seen[0] or (dead_boar == null and _one_shot(first_hit))) and exp_line)
			await _shot("16_dead_boar")
			# Sterbe-Aktion läuft durch (GPU-Figur bzw. im Bild jedes Bild, anim_view.gd), danach blendet die Leiche aus
			if dead_boar != null and is_instance_valid(dead_boar) and dead_boar.anim != null:
				var p0 = dead_boar.act_time()
				await create_timer(0.6).timeout
				var p1 = dead_boar.act_time() if is_instance_valid(dead_boar) else -1.0
				# Rückstoß (V5, gnpc_imp::OnDeath KnockBack 10 m): die Leiche gleitet in ~0,5 s zum Ziel des Servers
				var kp: Array = deaths.get(bid, {}).get("knock", [])
				var kv = Vector3(kp[0], kp[1], kp[2]) if kp.size() == 3 else Vector3.INF
				var at = Vector2(dead_boar.global_position.x - kv.x, dead_boar.global_position.z - kv.z).length() if is_instance_valid(dead_boar) and kp.size() == 3 else INF
				var away = Vector2(kv.x - w.player.global_position.x, kv.z - w.player.global_position.z).length() if kp.size() == 3 else 0.0
				# ohne Beute (Seelen-Energie und Geld gewürfelt) stößt der Server nicht zurück, mit Beute nur von vorne und mit
				# KNOCK_CHANCE (combat.gd knock_allowed, im Statuseffekte-Test geprüft)
				var no_knock = kp.size() != 3
				_check("Leiche: Rückstoß zum Ziel des Servers (%.1f m von der Figur, nach 0,6 s %.2f m davon entfernt)%s" % [away, at,
					" - kein Rückstoß gewürfelt" if no_knock else ""], (kp.size() == 3 and away > 3.0 and at < 0.3) or no_knock)
				var faded = [false]
				var fade_end = Time.get_ticks_msec() + 4000
				while Time.get_ticks_msec() < fade_end and is_instance_valid(dead_boar):
					if dead_boar.model != null and dead_boar.model.find_children("*", "GeometryInstance3D", true, false).any(
						func(g): return (g as GeometryInstance3D).transparency > 0.0):
						faded[0] = true
					await process_frame
				_check("Leiche: 死亡 läuft weiter (%.2f -> %.2f s, in corpses %s), blendet aus %s und ist weg %s" % [p0, p1,
					str(w.corpses.has(dead_boar) if is_instance_valid(dead_boar) else true), str(faded[0]), str(not is_instance_valid(dead_boar))],
					p1 > p0 + 0.3 and faded[0] and not is_instance_valid(dead_boar))
	if not back_checked:
		_check("die Wildschweine schlagen zurück (%d Treffer; das erste starb am ersten Schlag)" % hits_on_me[0], hits_on_me[0] > 0)
	# Seelen-Kugeln (V5, gnpc_imp::DispatchEnergy: grün mit 44 % beim Wildschwein, dazu eine gelbe für die Seelenmünzen):
	# in zehn Kills fast sicher welche (kein grünes: 0,3 %); jede fliegt zur Figur, dort der Wirbel 魂吸收 an HH_spine
	var want = 0
	var with_soul = 0
	for di in deaths.values():
		var sn: Array = di.get("soul", {}).get("n", [])
		if not sn.is_empty() and int(di["soul"].get("to", 0)) == me:
			with_soul += 1
			for c in sn:
				want += int(c)
	# der letzte Kill stirbt sichtbar (und startet seine Kugeln) erst nach dem Einschlag
	await _until(func(): return w.soul_fx.started - orbs0 >= want, 3.0)
	await _until(func(): return w.soul_fx.active() == 0, 5.0)
	_check("Seelen-Kugeln: %d von %d Kills, %d erwartet, %d gestartet, %d angekommen, Wirbel an '%s'" % [with_soul, deaths.size(), want,
		w.soul_fx.started - orbs0, w.soul_fx.absorbed, w.soul_fx.absorb_bone], with_soul > 0 and w.soul_fx.started - orbs0 == want
		and w.soul_fx.absorbed >= want and w.soul_fx.absorb_bone.to_lower() == "hh_spine")
	await _until(func(): return h._trace_label.text.contains(loot_name + " 10/10"), 3.0)
	_check("zehn Wildschweine (%d), Verfolgung %s 10/10" % [killed, loot_name], killed == 10 and h._trace_label.text.contains(loot_name + " 10/10"))
	await _quest_bag(h)
	var vestry_name = Hud_plain(w.npc_data.info(VESTRY)["name"])
	var back_line = h.texts()["return_to"] % vestry_name
	_check("Ziel erreicht: '%s' als Link (npc:%d) in der Verfolgung" % [back_line, VESTRY], h.trace_items().any(func(t): return t.has(back_line))
		and h._trace_label.text.contains("[url=npc:%d]" % VESTRY))
	w.route_npc(VESTRY)
	await _until(func(): return h.npc_open(), 60.0)
	_check("5680 bei Lady Vestry abgeschlossen (Beute eingezogen)", await _talk_through(w, 5680, 0)
		and w._bag_count(BOAR_LOOT) == 0)
	await _until(func(): return not w.player.fighting, 8.0)
	var back = w.player.model.get_node_or_null("Skeleton3D/Waffe")
	_check("6 s nach dem Kampf: Schwert wieder auf dem Rücken, Stehen %s" % str(w.player.anim.current_animation), not w.player.fighting
		and back != null and back.bone_name == "HH_背_巨剑" and not str(w.player.anim.current_animation).begins_with("战斗"))
	await _skill_cast(w)
	_dual_daggers(w)
	await _mage_projectile(w)
	await _mage_fireball(w)
	await _frost_pool(w)
	# Tod: ohne Ausrüstung bei den Giftjagdhunden
	for slot in [0, 3]:
		h.unequip_requested.emit(slot, -1)
		await _until(func(): return not h.inventory["equip"].has(slot), 3.0)
	var stuck_at = []
	var hound_from = w.player.global_position
	var on_stuck = func(): stuck_at.append(w.player.global_position.snapped(Vector3(0.1, 0.1, 0.1)))
	w.player.route_stuck.connect(on_stuck)
	w.route_to(HOUNDS_AT, "Giftjagdhunde")
	await _until(func(): return not w.routing(), 90.0)
	w.player.route_stuck.disconnect(on_stuck)
	var hound_route = "Weg von %s, steckte bei %s, angekommen bei %s, gesperrte Felder %d (Kollision %s)" % [hound_from.snapped(Vector3(0.1, 0.1, 0.1)),
		str(stuck_at), w.player.global_position.snapped(Vector3(0.1, 0.1, 0.1)), w.blocked_cells, str(w.collision_info)]
	print("WELT-TEST: Giftjagdhunde: ", hound_route)
	for i in 3:
		var hound = _nearest(w, 14578)
		if hound == null or w.player.dead:
			break
		w.select_target(hound.id)
		await _until(func(): return w.target_id == hound.id, 3.0)
		w.select_target(hound.id)
		var hits_before = my_hits[0]
		await _until(func(): return my_hits[0] > hits_before or w.player.dead, 25.0)
		w.stop_attack()
		w.select_target(0)
	await _until(func(): return w.player.dead, 90.0)
	await _frames(5)
	_check("ohne Ausrüstung bei den Giftjagdhunden gestorben: Win_Message4, Sterbe-Aktion, keine Steuerung (%s)" % hound_route,
		w.player.dead and h.revive_shown() and not w.player.input_enabled and str(w.player.anim.current_animation).begins_with("死亡"))
	await _shot("17_dead")
	var corrections = _corrections
	h.dlg("Message4").send("Btn_Decide")
	await _until(func(): return not w.player.dead, 5.0)
	await _frames(5)
	_corrections = corrections # das Wiederbeleben setzt die Figur absichtlich um (pos_correct)
	await _physics(5)
	var p = w.player.global_position
	_check("Wiederbeleben: am Wiederbelebungspunkt (%.0f, %.0f), %s HP" % [p.x, p.z, h.stats.get("hp")], not w.player.dead
		and not h.revive_shown() and Vector2(p.x + 151.0, p.z - 42.0).length() < 2.0 and int(h.stats.get("hp", 0)) < int(h.stats.get("max_hp", 0)))
	for e in h.bag_items():
		if e[1] == SWORD or e[1] == ARMOR:
			h.equip_requested.emit(e[0])
	await _until(func(): return h.inventory["equip"].has(0) and h.inventory["equip"].has(3), 5.0)

func _nearest(w, tid: int):
	var best = null
	for n in w.npcs.values():
		if n.tid == tid and not n.dead and (best == null or n.global_position.distance_to(w.player.global_position) < best.global_position.distance_to(w.player.global_position)):
			best = n
	return best

func _skin(model: Node3D, slot: String):
	var sk = model.get_node_or_null("Skeleton3D") if model != null else null
	if sk == null:
		return null
	for c in sk.get_children():
		if c is MeshInstance3D and c.get_meta("slot", "") == slot:
			return c.mesh
	return null

# Popups der Quests (B19): Rechtsklick auf 5679 im Quest-Fenster -> Win_QuestOption an der Maus (Verfolgen gesperrt),
# Aufgeben fragt (gameui.stf 236), Abbrechen lässt die Quest; Rechtsklick auf ihre Zeile in der Verfolgung ->
# Win_QuestMinionOption, "Ansehen" wählt sie im Quest-Fenster; Aufgeben mit OK -> der Server lehnt ab (5679 ohne giveup),
# Meldung im Chat, die Quest läuft weiter; ein Klick daneben schließt ein Popup
func _quest_popups(w) -> void:
	var h = w.hud
	var tree = h.dlg("Quest").item("Tv_Quest") as Tree
	var item: TreeItem = null
	for it in tree.get_root().get_children():
		if int(it.get_metadata(0)) == 5679:
			item = it
	var ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	ev.position = tree.get_item_area_rect(item).get_center() if item != null else Vector2.ZERO
	ev.global_position = tree.get_global_transform() * ev.position
	tree.gui_input.emit(ev)
	await _frames(2)
	var pop = h.dlg(h.QUEST_OPTION)
	_check("Rechtsklick im Quest-Fenster: Win_QuestOption für 5679 (%s, %d), Verfolgen gesperrt" % [h.quest_option_open(),
		h.option_quest], item != null and h.quest_option_open() == h.QUEST_OPTION and h.option_quest == 5679
		and pop.item("Btn_Focus").disabled and not pop.item("Btn_Abandon").disabled
		and pop.get_global_rect().has_point(ev.global_position + Vector2(1, 1)))
	await _shot("9a_quest_option")
	pop.send("Btn_Abandon")
	await _until(func(): return h.aui.has_message_box(), 3.0)
	var box = h.aui._top.get_child(h.aui._top.get_child_count() - 1) if h.aui.has_message_box() else null
	var ask = Hud_plain(box.get_text("Txt_Message")) if box != null else ""
	if box != null:
		box.send("IDCANCEL")
	await _frames(10)
	_check("Aufgeben fragt '%s' (gameui.stf 236, übersetzt), Abbrechen: 5679 läuft weiter, Popup zu" % ask,
		ask == Hud_plain(h.aui.text(h.STF_ABANDON_ASK)) and ask != "" and not h._has_cjk(ask) and w.quest_data.is_active(5679)
		and h.quest_option_open() == "")
	h.close_quests()
	await _frames(2)
	var line = h._trace_line_quest.find(5679)
	var y = h._trace_label.get_paragraph_offset(line) + 3.0 if line >= 0 else -1.0
	var rc = InputEventMouseButton.new()
	rc.button_index = MOUSE_BUTTON_RIGHT
	rc.pressed = true
	rc.position = Vector2(20, y)
	rc.global_position = h._trace_label.get_global_transform() * rc.position
	h._trace_label.gui_input.emit(rc)
	await _frames(2)
	var mpop = h.dlg(h.QUEST_MINION_OPTION)
	_check("Rechtsklick in der Verfolgung (Zeile %d): Win_QuestMinionOption für 5679 (%s, %d), Verfolgung abbrechen gesperrt" % [
		line, h.quest_option_open(), h.option_quest], line >= 0 and h.quest_option_open() == h.QUEST_MINION_OPTION
		and h.option_quest == 5679 and mpop.item("Btn_Delete").disabled)
	await _shot("9b_trace_option")
	mpop.send("Btn_Info")
	await _frames(3)
	_check("'Ansehen' öffnet das Quest-Fenster mit 5679 (%d)" % h.quest_selected, h.quest_open() and h.quest_selected == 5679
		and h.quest_option_open() == "")
	h._trace_label.gui_input.emit(rc)
	await _frames(2)
	var outside = InputEventMouseButton.new()
	outside.button_index = MOUSE_BUTTON_LEFT
	outside.pressed = true
	outside.position = Vector2(2, 2)
	outside.global_position = Vector2(2, 2)
	var was_open = h.quest_option_open()
	h._input(outside)
	await _frames(2)
	_check("Klick neben das Popup schließt es (%s -> '%s')" % [was_open, h.quest_option_open()], was_open == h.QUEST_MINION_OPTION
		and h.quest_option_open() == "")
	h._trace_label.gui_input.emit(rc)
	await _frames(2)
	var lines = h.chat_lines.size()
	mpop.send("Btn_Abandon")
	await _until(func(): return h.aui.has_message_box(), 3.0)
	box = h.aui._top.get_child(h.aui._top.get_child_count() - 1) if h.aui.has_message_box() else null
	var asked = box != null
	if asked:
		box.send("IDOK") # danach freigegeben
	await _until(func(): return h.chat_lines.size() > lines, 3.0)
	var said = h.chat_lines.slice(lines).map(func(l): return Hud_plain(l))
	_check("Aufgeben mit OK bei 5679 (ohne giveup): Server lehnt ab %s, 5679 läuft weiter" % str(said), asked
		and said.any(func(l): return l.contains(Proto.text(Proto.Code.QUEST_NO_GIVEUP, w.login.language)))
		and w.quest_data.is_active(5679))
	while h.chat_lines.size() > lines: # erwartete Ablehnung, keine Fehlermeldung der Quests
		h.chat_lines.pop_back()

func _right_click(c: Control) -> void:
	if c == null:
		return
	var ev = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	c.gui_input.emit(ev)

# Größter Abstand der Wegpunkte von der geraden Linie a -> b (x / z)
static func _off_line(path: PackedVector3Array, a: Vector3, b: Vector3) -> float:
	var a2 = Vector2(a.x, a.z)
	var d = Vector2(b.x, b.z) - a2
	var n = Vector2(-d.y, d.x).normalized()
	var best = 0.0
	for p in path:
		best = maxf(best, absf((Vector2(p.x, p.z) - a2).dot(n)))
	return best

static func Hud_plain(s: String) -> String:
	return load("res://game/client/hud.gd")._plain(s)

# Eintrag id im offenen NPC-Fenster wählen und jeweils die erste Option klicken, bis das Fenster
# zugeht; danach muss next_id laufen (0 = id ist nicht mehr da)
func _talk_through(w, id: int, next_id: int) -> bool:
	var h = w.hud
	var idx = -1
	for i in h._npc_options.size():
		if h._npc_options[i][0] == "entry" and int(h._npc_options[i][1]["id"]) == id:
			idx = i
	if idx < 0:
		return false
	h._on_npc_list(idx)
	for step in 12:
		await _frames(1)
		if not h.npc_open():
			break
		h._on_npc_list(0)
	var ok = func(): return (next_id == 0 and not w.quest_data.is_active(id)) or w.quest_data.is_active(next_id)
	await _until(ok, 3.0)
	return ok.call() and not h.npc_open()

func _click(screen: Vector2) -> void:
	for pressed in [true, false]:
		var ev = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = screen
		ev.global_position = screen
		Input.parse_input_event(ev)


# ====================================================
# HILFEN
# ====================================================
# Magier (Mensch, Klasse 5) mit dem Novizen-Magiestab greift das nächste Monster an (nur Effekte, ohne
# Server): der Angriffspunkt (750 ms, 法系普攻3.att) schießt den Energieball (Flug-GFX) von der Brust
# zum Ziel, beim Einschlag Treffer-GFX und erst dann die Wirkung
func _mage_projectile(w) -> void:
	var eq = w.equip_models({0: STAFF}, 1, 5, 0)
	var err = w.factory.build(1, 0, 5, LOOK, w._actions({0: STAFF}), eq)
	var mage: Node3D = w.factory.detach() if err == "" else null
	var target = _nearest(w, BOAR)
	if target == null:
		target = _nearest(w, 14578)
	if mage == null or target == null:
		_check("Magier gebaut, Ziel da (%s)" % err, false)
		return
	var holder = Node3D.new()
	w.add_child(holder)
	holder.add_child(mage)
	var to = target.global_position
	var away = Vector3(to.x - w.player.global_position.x, 0, to.z - w.player.global_position.z).normalized()
	holder.global_position = to - (away if away.length() > 0.1 else Vector3.FORWARD) * 10.0
	var pts = w.attack_fx.points_of(mage, "普通攻击1_法杖")
	var t0 = Time.get_ticks_msec()
	var hit_at = [0]
	mage.get_node("AnimationPlayer").play("普通攻击1_法杖")
	w.attack_fx.play(holder, mage, "普通攻击1_法杖", target, func(): hit_at[0] = Time.get_ticks_msec())
	var flew = await _until_ok(func(): return not w.attack_fx._flying.is_empty(), 3.0)
	var fly_ms = Time.get_ticks_msec() - t0
	await _until(func(): return hit_at[0] > 0, 3.0)
	_check("Magier: Angriffspunkt %s, Energieball fliegt ab %d ms, Einschlag nach %d ms (Wirkung erst dann)" % [str(pts), fly_ms,
		hit_at[0] - t0], pts.size() == 1 and str(pts[0][1]).ends_with("法系普攻3.att") and flew and fly_ms >= 580 # 600 ms - ein Bild Spielraum (Bildtakt)
		and hit_at[0] - t0 > fly_ms and w.attack_fx.importer.written.is_empty())
	holder.queue_free()
	_gfx_order(w)

# GFX-Reihenfolge und Warp (B10): im Feuerball 飞火球 zeichnet das Warp-Element (云团03, Warp 1) zuerst, die übrigen in der
# Reihenfolge der Datei - der Kern (101 火球, letztes Element, Priority 0) zuletzt statt unter den Wolken; der Warp-Shader zeigt
# nur das verschobene Bild (Formel des Originals, ohne Mip-Wahl), nie die Farbe der Textur; Partikel-Größe mit dem GFX-Maßstab
# Alte Importe (B10 Teil 4): beim Laden neu gebaute Modelle / Karten-Effekte zählen, Warteschlange leer; dazu der Weg selbst
# an einer künstlich veralteten Modell-Szene (Stempel entfernt: CoGfx neu, Stempel aktuell) und einem getauschten Karten-Effekt
# Nebel und Sichtweite (Performance-Fahrplan P5-B): am Start von s9 der Standardbereich (Tag 50 - 200 m, #66b5c6), Sichtstufe 3
# Licht (Licht-Fahrplan L1 - L4): Server-Uhr und Namen aus world_ready, Tag-Nacht-Faktor nach der Tageszeit, Licht der
# Gegend auf Sonne / Umgebung / Shader, feste Tageszeit Mitternacht und Mittag (Nacht für Effekte, Nachtwerte), NPCs mit
# Licht-Teil und Zusatz-Leuchten, Tooltip der Minikarte, Schatten-Stufen und Regler, Schattenwerfer
func _light(w) -> void:
	var dn_obj = w.day_night
	var lag = absf(dn_obj.server_unix() - Time.get_unix_time_from_system())
	var fixed = dn_obj.fixed_time # Test-Server mit tageszeit=12:00 (run_all.gd)
	_check("Server-Uhr aus world_ready: Abstand %.1f s, Zone %d s, feste Tageszeit %.3f (Test-Server 12:00); Realm %s, Region %s, Server %s" % [lag, dn_obj.zone,
		fixed, w.server_info.get("realm", ""), w.server_info.get("region", ""), w.server_info.get("server", "")],
		dn_obj.has_time and lag < 5.0 and str(w.server_info.get("server", "")) != "" and (fixed < 0.0 or absf(fixed - 0.5) < 0.001))
	var want = DayNight.factor(dn_obj.time_of_day())
	var sun: DirectionalLight3D = w.map_root.get_node_or_null("Sun")
	var env: Environment = w._environment()
	var l: Dictionary = w.fog.light() if w.fog != null else {}
	_check("Tag-Nacht-Faktor %.3f (Tageszeit %.3f -> %.3f), Sonne %s, Umgebung %s wie die Gegend, Licht der Map nicht mehr umgeschaltet" % [
		w.dn, dn_obj.time_of_day(), want, sun.light_color.to_html(false) if sun != null else "-", env.ambient_light_color.to_html(false) if env != null else "-"],
		absf(w.dn - want) < 0.01 and not l.is_empty() and sun != null and _close(sun.light_color, l["sun"])
		and _close(env.ambient_light_color, l["ambient"]) and w.tiles != null and not w.tiles.Switch_Light)
	var area = w.fog.area_at(w.player.global_position) if w.fog != null else {}
	for t in [[0.0, 1.0], [0.5, 0.0]]:
		dn_obj.fixed_time = t[0]
		await _frames(3)
		var lt: Dictionary = area.get("light", {})
		var sun_want: Color = lt.get("sun_n" if t[1] > 0.5 else "sun", Color.BLACK)
		# zuletzt an die Shader gegebene Werte (global_shader_parameter_get ist nur im Editor erlaubt: "should never be used
		# outside the editor")
		var g = w._light_key[3] if w._light_key.size() > 3 else null
		_check("Feste Tageszeit %02d:00: Faktor %.2f, Nacht %s, Sonne %s (Bereich %s), Shader-Wert %s" % [int(t[0] * 24.0), w.dn,
			str(w.tiles.Night), sun.light_color.to_html(false), sun_want.to_html(false), str(g)],
			absf(w.dn - t[1]) < 0.001 and w.tiles.Night == (t[1] > 0.5) and _close(sun.light_color, sun_want)
			and g != null and absf(float(g) - t[1]) < 0.002)
	# wandernde Sonne (L5): mittags die gebackene Richtung, morgens eine andere
	dn_obj.fixed_time = (DayNight.DAWN + DayNight.SUN_SET) / 2.0
	await _frames(2)
	var noon_dir = -sun.global_basis.z
	dn_obj.fixed_time = 8.0 / 24.0
	await _frames(2)
	var morning_dir = -sun.global_basis.z
	_check("Sonne wandert: mittags %.2f° von der gebackenen Richtung, 8 Uhr %.0f° davon; Gelände wirft Schatten %s" % [
		rad_to_deg(noon_dir.angle_to(w._sun_base)), rad_to_deg(morning_dir.angle_to(w._sun_base)),
		str(w.map_nodes("Terrain").all(func(t): return t.find_children("*", "GeometryInstance3D", true, false).all(func(g): return g.layers & ModelLight.SHADOW_LAYER)))],
		noon_dir.angle_to(w._sun_base) < 0.01 and morning_dir.angle_to(w._sun_base) > deg_to_rad(10.0)
		and w.map_nodes("Terrain").all(func(t): return t.find_children("*", "GeometryInstance3D", true, false).all(func(g): return g.layers & ModelLight.SHADOW_LAYER)))
	dn_obj.fixed_time = fixed
	await _frames(2)
	await _lens_flare(w)
	# Himmel (Himmel-Fahrplan H1): Godot-Himmel mit den Bildern des Bereichs am Ort (geladen), mittags Sonne, kein Mond
	var env_sky: Environment = w._environment()
	var sky_st: Dictionary = w.sky.state() if w.sky != null else {}
	var want_sets: Array = w.sky.sets_for(w.fog.area).map(func(s): return s["names"]) if w.sky != null and w.fog != null else []
	var sp: Dictionary = sky_st.get("params", {})
	_check("Himmel: Hintergrund %s, Bilder des Bereichs %d %s geladen (%d Bilder), Sonne sichtbar %s, Mond %s, Nacht-Anteil %.2f" % [
		str(env_sky.background_mode if env_sky != null else -1), w.fog.area_id if w.fog != null else -1,
		str(sky_st.get("cur", [[]])[0] if not sky_st.get("cur", []).is_empty() else []), int(sky_st.get("textures", 0)),
		str(sp.get("sun_color", Vector4.ZERO).w), str(sp.get("moon_color", Vector4.ZERO).w), float(sp.get("night_mix", -1.0))],
		env_sky != null and env_sky.background_mode == Environment.BG_SKY and env_sky.sky != null and not want_sets.is_empty()
		and sky_st.get("cur", []) == want_sets and int(sky_st.get("textures", 0)) >= 3 and float(sp.get("sun_color", Vector4.ZERO).w) == 1.0
		and float(sp.get("moon_color", Vector4.ZERO).w) == 0.0 and float(sp.get("night_mix", -1.0)) == 0.0)
	# Tageszeit von Hand am laufenden Server (Leiste SERVER: Datei tageszeit -> server.gd set_time_of_day, Push "clock")
	if server_dir != "":
		var tf = server_dir.path_join("tageszeit")
		var f = FileAccess.open(tf, FileAccess.WRITE)
		f.store_string("22:00")
		f = null
		await _until(func(): return absf(dn_obj.fixed_time - 22.0 / 24.0) < 0.001, 5.0)
		await _frames(3)
		var night_dn = w.dn
		var night_ok = absf(dn_obj.fixed_time - 22.0 / 24.0) < 0.001 and w.tiles.Night
		var np: Dictionary = w.sky.state()["params"] if w.sky != null else {}
		# Mondphase von Hand (Datei mondphase -> server.gd set_moon_phase, Push "clock"): Tag 7 = zunehmender Halbmond
		var mf = server_dir.path_join("mondphase")
		f = FileAccess.open(mf, FileAccess.WRITE)
		f.store_string("7")
		f = null
		await _until(func(): return dn_obj.fixed_moon >= 0.0, 5.0)
		await _frames(3)
		var moon_fixed = dn_obj.fixed_moon
		var moon_param = float(w.sky.state()["params"].get("moon_phase", -1.0)) if w.sky != null else -1.0
		f = FileAccess.open(mf, FileAccess.WRITE)
		f.store_string("")
		f = null
		await _until(func(): return dn_obj.fixed_moon < 0.0, 5.0)
		var real = dn_obj.moon_phase()
		_check("Himmel nachts: Nacht-Anteil %.2f, Mond sichtbar %s, Sonne %s, Sterne %.2f; Mondphase von Hand Tag 7 -> %.3f (Shader %.3f), zurück zum Mondkalender %.3f" % [
			float(np.get("night_mix", -1.0)), str(np.get("moon_color", Vector4.ZERO).w), str(np.get("sun_color", Vector4.ZERO).w),
			float(np.get("stars", 0.0)), moon_fixed, moon_param, real], float(np.get("night_mix", -1.0)) > 0.99
			and float(np.get("moon_color", Vector4.ZERO).w) == 1.0 and float(np.get("sun_color", Vector4.ZERO).w) == 0.0
			and float(np.get("stars", 0.0)) > 0.9 and absf(moon_fixed - 7.0 / DayNight.SYNODIC_DAYS) < 0.001
			and absf(moon_param - moon_fixed) < 0.001 and dn_obj.fixed_moon < 0.0)
		f = FileAccess.open(tf, FileAccess.WRITE)
		f.store_string("12:00")
		f = null
		await _until(func(): return absf(dn_obj.fixed_time - 0.5) < 0.001, 5.0)
		await _frames(3)
		_check("Tageszeit von Hand am laufenden Server: 22:00 -> Faktor %.2f, Nacht %s; 12:00 -> Faktor %.2f" % [night_dn, str(night_ok), w.dn],
			night_ok and night_dn > 0.99 and w.dn < 0.01 and not w.tiles.Night)
	# NPCs: Licht-Teil und Zusatz-Leuchten
	var n_ok = 0
	var n_bad = []
	for n in w.npcs.values():
		if n.model == null or n.anim == null:
			continue
		for mi in n.model.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh == null or _in_gfx(mi, n.model):
				continue
			for s in mi.mesh.get_surface_count():
				var m = mi.get_active_material(s)
				if m is ShaderMaterial and m.has_meta(ModelLight.META) and float(m.get_meta(ModelLight.META)) > 0.2199:
					n_ok += 1
				else:
					n_bad.append("%s %s" % [n.name, m.get_class() if m != null else "ohne"])
		if n_ok > 30:
			break
	_check("NPC-Flächen mit Licht-Teil und Zusatz-Leuchten 0,22: %d%s" % [n_ok, (" - ohne: " + ", ".join(n_bad.slice(0, 5))) if not n_bad.is_empty() else ""],
		n_ok > 0 and n_bad.is_empty())
	# Tooltip der Minikarte
	var h = w.hud
	h._on_bar_entered()
	await _frames(1)
	var tip: String = h.tooltip_text()
	h._on_bar_exited()
	var re = RegEx.create_from_string("\\d\\d:\\d\\d")
	_check("Tooltip Gebietsname: '%s'" % tip.replace("\n", " | "), tip.contains("Ping") and re.search(tip) != null
		and tip.contains(str(w.server_info.get("server", "?"))) and h.tooltip_text() == "")
	# Schatten: Stufe aus den Einstellungen beim Betreten, Regler wirkt sofort, Verwerfen stellt zurück
	var saved = int(Settings.new("client").value("shadow"))
	var casters = w.map_nodes("Buildings").all(func(b): return b.find_children("*", "GeometryInstance3D", true, false).all(func(g): return g.layers & ModelLight.SHADOW_LAYER))
	var own = w.player.model.find_children("*", "MeshInstance3D", true, false).filter(func(mi): return mi.layers & ModelLight.SHADOW_LAYER).size() if w.player.model != null else 0
	_check("Schatten beim Betreten: Stufe %d (Einstellung %d), Sonne %s, Werfer-Maske %s; Gebäude werfen %s, eigene Figur %d Netze" % [
		w.shadow_level, saved, str(sun.shadow_enabled), str(sun.shadow_caster_mask == ModelLight.SHADOW_LAYER), str(casters), own],
		w.shadow_level == saved and w.shadows_visible() == (saved > 0) and (saved == 0 or sun.shadow_caster_mask == ModelLight.SHADOW_LAYER)
		and casters and own > 0)
	var gl = Renderer.current() == "opengl"
	var mode0 = sun.directional_shadow_mode
	h.open_settings()
	await _frames(1)
	var d = h.dlg(h.SETTINGS)
	var slider = d.item("Slider_Shadow") if d != null else null
	if slider == null:
		_check("Regler Schatten im Einstellungsfenster", false)
		return
	d.set_level("Slider_Shadow", 0)
	h._on_settings_command("shadow")
	await _frames(1)
	var off = not w.shadows_visible() and w.shadow_level == 0
	var off_kept = sun.shadow_enabled # unter OpenGL nach Schatten in dieser Sitzung: Sonne bleibt an, ohne Werfer (S14)
	d.set_level("Slider_Shadow", 4)
	h._on_settings_command("shadow")
	await _frames(4) # unter OpenGL nach einem Start ohne Schatten erst Hinweis, dann zwei Bilder später die Stufe
	var far = w.shadows_visible() and absf(sun.directional_shadow_max_distance - 320.0) < 0.1
	var mode4 = sun.directional_shadow_mode
	d.set_level("Slider_Shadow", 0)
	h._on_settings_command("shadow")
	await _frames(1)
	var off_again = not w.shadows_visible() and (not gl or sun.shadow_enabled)
	h.close_settings(true)
	await _frames(4)
	_check("Regler Schatten: 0 -> aus %s, 4 -> 320 m %s, wieder 0 -> aus %s, Verwerfen -> Stufe %d" % [str(off), str(far),
		str(off_again), w.shadow_level], off and far and off_again and w.shadow_level == saved and w.shadows_visible() == (saved > 0))
	if gl:
		# S14: unter OpenGL feste Schatten-Art - immer 2 Zonen, "aus" nach Schatten in dieser Sitzung ohne Werfer statt aus
		_check("OpenGL (S14): 2 Zonen bei Stufe 4 (%s, beim Betreten %s), aus nach Schatten = Sonne an ohne Werfer (%s / %s), bereit %s" % [
			mode4, mode0, str(off_kept), str(off_again), str(w.gl_shadow_ready)],
			mode4 == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS and (saved == 0 or mode0 == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
			and off_again and w.gl_shadow_ready and (saved == 0 or off_kept))

# Farben gleich bis auf die Schwelle, ab der der Client das Licht nachführt (world_screen.gd _near)
static func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.01 and absf(a.g - b.g) < 0.01 and absf(a.b - b.b) < 0.01

# Liegt node in einem Effekt (CoGfx: Knoten mit Skript aus GFX/) unter stop?
func _in_gfx(node: Node, stop: Node) -> bool:
	var p = node
	while p != null and p != stop:
		if ModelLight._is_gfx(p):
			return true
		p = p.get_parent()
	return false

# Regler FPS-Limit unter V-Sync (60 / 120 / 144 / Aus): wirkt sofort, Verwerfen stellt zurück, Übernehmen speichert
func _fps_limit(w) -> void:
	var h = w.hud
	var windowed = DisplayServer.get_name() != "headless"
	var before = Engine.max_fps
	h.open_settings()
	await _frames(1)
	var d = h.dlg(h.SETTINGS)
	var sl = d.item("Slider_FpsLimit") if d != null else null
	if sl == null:
		_check("Regler FPS-Limit im Einstellungsfenster", false)
		return
	var seen = []
	for i in Settings.FPS_LIMITS.size():
		sl.value = i
		await _frames(1)
		seen.append([h.settings_values()["fps_limit"], Engine.max_fps, d.item("Lab_FpsLimitValue").text])
	sl.value = 0
	await _frames(1)
	_press(d, "Btn_Exit")
	await _frames(2)
	var back = [Engine.max_fps, Settings.new("client").value("fps_limit")]
	h.open_settings()
	await _frames(1)
	sl.value = Settings.FPS_LIMITS.find(120)
	await _frames(1)
	_press(d, "Btn_Apply")
	await _frames(2)
	var saved = [Engine.max_fps, Settings.new("client").value("fps_limit")]
	sl.value = Settings.FPS_LIMITS.find(0)
	await _frames(1)
	_press(d, "Btn_Apply")
	await _frames(2)
	h.close_settings(false)
	await _frames(1)
	var want = Settings.FPS_LIMITS.map(func(f): return [f, (f if f > 0 else before) if windowed else before, str(f) if f > 0 else h.texts()["off"]])
	_check("Regler FPS-Limit: Stufen [Wert, Obergrenze, Anzeige] %s; Verwerfen -> Obergrenze %d, gespeichert %s; Übernehmen mit 120 -> %d, gespeichert %s; danach wieder Aus %s" % [
		str(seen), back[0], str(back[1]), saved[0], str(saved[1]), str(Settings.new("client").value("fps_limit"))],
		seen == want and back == [before, 0] and saved == [120 if windowed else before, 120]
		and Settings.new("client").value("fps_limit") == 0 and Engine.max_fps == before)

# (Faktor 0,8): Tiefennebel 40 - 160 m, Hintergrund = Nebelfarbe, Kamera 1.000 m, Gebäude und Effekte / Modelle bis 120 + 64 m;
# der Regler Sichtweite auf 4 wirkt sofort (Nebel 50 - 200 m, Weiten 160 + 64 m), Verwerfen stellt Stufe 3 wieder her
func _fog_and_sight(w) -> void:
	var h = w.hud
	var env: Environment = w._environment()
	var f: Array = w.fog.current().duplicate() if w.fog != null else []
	var gis: Array = []
	for b in w.map_nodes("Buildings"):
		gis.append_array(b.find_children("*", "GeometryInstance3D", true, false))
	var all_objs: Array = w.map_nodes("Objects")
	var objs = all_objs[0] if not all_objs.is_empty() else null
	var ranges_ok = not gis.is_empty() and gis.all(func(g): return absf(g.visibility_range_end - 184.0 - float(g.get_meta("range_extra", 0.0))) < 0.01)
	var load_r = float(objs.Load_Radius) if objs != null and all_objs.all(func(o): return absf(o.Load_Radius - objs.Load_Radius) < 0.01) else -1.0
	_check("Nebel am Start von s9: Bereich %s, Nebel %s, an %s, Hintergrund %s; Sichtstufe %d, Kamera %.0f m, Gebäude bis 184 m %s (%d Netze), Objekte bis %.0f m" % [
		w.fog.area_key if w.fog != null else "-", str(f), str(env.fog_enabled if env != null else false), env.background_color.to_html(false) if env != null else "-",
		w.sight_level, w.player.camera.far, str(ranges_ok), gis.size(), load_r],
		w.fog != null and env != null and env.fog_enabled and env.fog_mode == Environment.FOG_MODE_DEPTH and f.size() == 3
		and absf(float(f[0]) - 40.0) < 0.1 and absf(float(f[1]) - 160.0) < 0.1 and (f[2] as Color).to_html(false) == "66b5c6"
		and env.background_color.is_equal_approx(f[2]) and w.sight_level == 3 and absf(w.player.camera.far - 1000.0) < 0.1 and ranges_ok
		and absf(load_r - 184.0) < 0.1)
	h.open_settings()
	await _frames(1)
	var d = h.dlg(h.SETTINGS)
	if d == null or d.item("Slider_Range") == null:
		_check("Regler Sichtweite im Einstellungsfenster", false)
		return
	d.item("Slider_Range").value = 4
	await _frames(2)
	var f4: Array = w.fog.current().duplicate()
	var r4 = gis[0].visibility_range_end - float(gis[0].get_meta("range_extra", 0.0)) if not gis.is_empty() else 0.0
	var l4 = float(objs.Load_Radius)
	var editable = d.item("Slider_Range").editable
	_press(d, "Btn_Exit")
	await _frames(2)
	var f3: Array = w.fog.current()
	_check("Regler Sichtweite (frei %s) 3 -> 4: Nebel %.0f - %.0f m, Gebäude bis %.0f m, Objekte bis %.0f m; Verwerfen: Stufe %d, Nebel bis %.0f m, Objekte bis %.0f m" % [
		str(editable), f4[0], f4[1], r4, l4, w.sight_level, f3[1], float(objs.Load_Radius)],
		editable and absf(float(f4[0]) - 50.0) < 0.1 and absf(float(f4[1]) - 200.0) < 0.1 and absf(r4 - 224.0) < 0.1 and absf(l4 - 224.0) < 0.1
		and w.sight_level == 3 and absf(float(f3[1]) - 160.0) < 0.1 and absf(float(objs.Load_Radius) - 184.0) < 0.1)
	# Über das Original hinaus (30.11.): 11 Stufen, die oberste mit einem Kachel-Radius so groß wie Port Kalaires (2048 m);
	# Ressourcenmonitor unter "Grafik:" (Vorschau sofort, Verwerfen schaltet zurück)
	h.open_settings()
	await _frames(1)
	var steps = int(d.item("Slider_Range").max_value) + 1
	d.item("Slider_Range").value = steps - 1
	await _frames(2)
	var tiles_r = float(w.tiles.Load_Radius) if w.tiles != null else -1.0
	var far_max = w.player.camera.far
	# Verdeckung ab Stufe 5 (P6 E): Viewport an, die Kacheln mit Verdeckern aus der Umwandlung (angelica_occluders.gd)
	var occ_on = get_root().use_occlusion_culling
	var occ_tiles = 0
	for t in (w.tiles.loaded.values() if w.tiles != null else []):
		var oi = t.get_node_or_null("Verdecker")
		if oi is OccluderInstance3D and oi.occluder != null:
			occ_tiles += 1
	var tile_n = w.tiles.loaded.size() if w.tiles != null else 0
	var f10: Array = w.fog.current().duplicate()
	var chk = d.item("Chk_ResMon")
	if chk is BaseButton:
		chk.button_pressed = true
	await _until(func(): return ResourceMonitor.text().contains("VRAM"), 3.0)
	var mon_on = ResourceMonitor.shown()
	var mon_text = ResourceMonitor.text()
	# ausführlich mit F11 (P7 K): fünf Zeilen mehr (Bildzeiten mit Hauptthread-Aufteilung, Szene, Speicher / Effekte /
	# Animationen, Knoten- und Skript-Zähler aus Performance-Fahrplan 4 A1), gespeichert als resmon_detail; noch einmal F11 ->
	# wieder kurz
	var f11 = InputEventKey.new()
	f11.keycode = KEY_F11
	f11.pressed = true
	ResourceMonitor.instance._input(f11)
	await _until(func(): return ResourceMonitor.text().contains("Draw-Calls"), 3.0)
	var det_text = ResourceMonitor.text()
	var det_saved = Settings.new("client").value("resmon_detail")
	# Diagramm der Bildzeiten: ein künstlicher Hänger von 180 ms ist ein Ausreißer mit Aufteilung
	await _frames(20)
	OS.delay_msec(180)
	await _frames(4)
	var graph = ResourceMonitor.graph()
	var gr_big: Array = graph.biggest() if graph != null else []
	var gr_text = graph.summary(Time.get_ticks_usec()) if graph != null else ""
	await _shot("7a_monitor_detail")
	ResourceMonitor.instance._input(f11)
	await _until(func(): return not ResourceMonitor.text().contains("Draw-Calls"), 3.0)
	var det_off = not ResourceMonitor.detail() and not ResourceMonitor.text().contains("Draw-Calls") and Settings.new("client").value("resmon_detail") == false
	_check("Ressourcenmonitor ausführlich (F11, gespeichert %s): %d Zeilen '%s'; F11 wieder kurz %s" % [str(det_saved), det_text.split("\n").size(),
		det_text.replace("\n", " | "), str(det_off)], det_saved == true and det_text.split("\n").size() == 6 and det_text.contains("längstes")
		and det_text.contains("Takt") and det_text.contains("Draw-Calls") and det_text.contains("Texturen")
		and det_text.contains("Animationen") and det_text.contains("mit Skript") and det_text.contains("Skripte:") and det_off)
	_check("F11-Diagramm: Hänger 180 ms -> größter Ausreißer %.0f ms, Zeile '%s'; nach F11 weg %s" % [
		float(gr_big[1]) if gr_big.size() > 1 else 0.0, gr_text, str(ResourceMonitor.graph() == null)],
		graph != null and gr_big.size() > 1 and float(gr_big[1]) >= 175.0 and gr_text.contains("Ausreißer") and gr_text.contains("Takt")
		and ResourceMonitor.graph() == null)
	# Knoten- und Skript-Zähler (Performance-Fahrplan 4 A1): drei Knoten mit einem Skript ohne Datei, zwei davon takten;
	# Hauptthread-Aufteilung misst Bilder
	var cen = NodeCensus.new()
	cen.start(self)
	var split = FrameSplit.new()
	split.start(self)
	var gs = GDScript.new()
	gs.source_code = "extends Node\nfunc _process(_d):\n\tpass\n"
	gs.reload()
	cen.full_pass()
	var base_s = cen.scripted()
	var base_in = cen.in_tree
	var base_row: Array = cen.by_script.get("(ohne Datei: Zaehlprobe)", [0, 0, 0]).duplicate()
	var made: Array = []
	for i in 3:
		var nn = Node.new()
		nn.name = "Zaehlprobe"
		nn.set_script(gs)
		get_root().add_child(nn)
		made.append(nn)
	made[2].set_process(false)
	cen.full_pass()
	var row: Array = cen.by_script.get("(ohne Datei: Zaehlprobe)", [0, 0, 0])
	var cen_in = [cen.scripted() - base_s, cen.in_tree - base_in, [row[0] - base_row[0], row[1] - base_row[1], row[2] - base_row[2]]]
	for nn in made:
		nn.queue_free()
	await _frames(10)
	var sp = split.take()
	cen.full_pass()
	var row_out: Array = cen.by_script.get("(ohne Datei: Zaehlprobe)", [0, 0, 0])
	var cen_out = [row_out[0] - base_row[0], cen.removed] # nur die Probe: in 10 Bildern verschwinden auch andere Knoten
	cen.stop()
	split.stop()
	_check("Knoten-Zähler: +%d mit Skript, +%d im Baum, Zeile %s; danach %d, ausgehängt %d; Hauptthread %d Bilder, Bild %.1f ms (Takt %.1f, Zeichnen %.1f)" % [
		cen_in[0], cen_in[1], str(cen_in[2]), cen_out[0], cen_out[1], sp["frames"], sp["frame"], sp["process"], sp["draw"]],
		cen_in[0] == 3 and cen_in[1] == 3 and cen_in[2] == [3, 2, 0] and cen_out[0] == 0 and cen_out[1] >= 3 and sp["frames"] >= 8
		and sp["frame"] > 0.0 and sp["process"] > 0.0 and not cen.running())
	# V-Sync: Kästchen frei, aus wirkt sofort (mit Fenster), Verwerfen schaltet wieder ein
	var windowed = DisplayServer.get_name() != "headless"
	var vs = d.item("Chk_VerticalSync")
	var vs_free = vs is BaseButton and not vs.disabled and vs.button_pressed
	if vs is BaseButton:
		vs.button_pressed = false
	await _frames(2)
	var vs_off = not Renderer.vsync_on()
	var vs_val = h.settings_values().get("vsync", true)
	await _shot("7_settings")
	_press(d, "Btn_Exit")
	await _frames(2)
	var vs_back = Renderer.vsync_on()
	_check("V-Sync: Kästchen frei und an %s, aus -> Wert %s, Fenster ohne V-Sync %s; Verwerfen -> wieder an %s (mit Fenster: %s)" % [
		str(vs_free), str(vs_val), str(vs_off), str(vs_back), str(windowed)],
		vs_free and vs_val == false and (vs_off or not windowed) and (vs_back or not windowed) and Settings.new("client").value("vsync") == true)
	_check("Sichtweite %d Stufen, oberste: Kachel-Radius %.0f m (Port Kalaires 2048 m), Kamera %.0f m, Nebel %.0f - %.0f m, Verdeckung %s (Kacheln mit Verdeckern %d von %d); Ressourcenmonitor (Kästchen %s) an %s: '%s'; Verwerfen: Stufe %d, Kamera %.0f m, Verdeckung %s, Monitor aus %s" % [
		steps, tiles_r, far_max, f10[0], f10[1], str(occ_on), occ_tiles, tile_n, str(chk != null), str(mon_on), mon_text, w.sight_level, w.player.camera.far,
		str(get_root().use_occlusion_culling), str(not ResourceMonitor.shown())],
		steps == 11 and (w.tiles == null or absf(tiles_r - 2048.0) < 0.1) and far_max >= 2048.0 and float(f10[1]) > 1500.0
		and float(f10[1]) <= tiles_r + 0.1 and chk != null and mon_on and mon_text.contains("RAM") and mon_text.contains("GPU")
		and not mon_text.contains("CPU -") and (w.tiles == null or (occ_on and occ_tiles > 0))
		and not get_root().use_occlusion_culling
		and w.sight_level == 3 and absf(w.player.camera.far - 1000.0) < 0.1 and not ResourceMonitor.shown())

# B28: Musik, Klang-Busse, Einstellungsfenster, Neustart-Argumente
func _settings_and_music(w) -> void:
	var h = w.hud
	var m = ls.music
	var keep = Settings.new("client")
	var orig = {}
	for k in w.hud.SETTINGS_KEYS:
		orig[k] = keep.value(k)
	_check("Login-Musik in der Figurenauswahl: '%s'" % _login_music, _login_music == Music.LOGIN_MUSIC)
	var pos = w.player.global_position
	var want: Dictionary = w.precinct.music_at(pos.x, pos.z) if w.precinct != null else {}
	await _until(func(): return m.is_playing(), 5.0)
	var with_music = w.precinct.precincts.filter(func(x): return not x["music"].is_empty()).size() if w.precinct != null else 0
	_check("Gebietsmusik am Start: '%s' (Gebiet %s, Schleife %s), läuft %s auf %s; Umgebung '%s' auf %s; %d von %d Gebieten mit Musik, geladen %s" % [
		m.current, want.get("name", "-"), str(want.get("music_loop", "-")), str(m.is_playing()), str(m._music.bus) if m._music != null else "-",
		m.ambience, str(m._env.bus) if m._env != null else "-", with_music, w.precinct.precincts.size() if w.precinct != null else 0,
		str(m.loaded.map(func(e): return "%s %.0f ms" % [str(e[0]).get_file(), e[1]]))],
		not want.is_empty() and m.current == str(want["music"][0]) and m.is_playing() and m._music.bus == Audio.MUSIC
		and m.ambience != "" and m._env != null and m._env.bus == Audio.AMBIENCE)
	var all_players = get_root().find_children("*", "AudioStreamPlayer3D", true, false) + get_root().find_children("*", "AudioStreamPlayer", true, false)
	var map_snd = w.map_root.find_children("*", "AudioStreamPlayer3D", true, false).filter(func(x): return str(x.get_parent().name) == Audio.MAP_SOUNDS)
	var on_master = all_players.filter(func(x): return x.bus == &"Master")
	_check("Klang-Busse: %d Klangpunkte der Map auf Umgebung (%d), auf Master %d von %d Spielern" % [map_snd.size(),
		map_snd.filter(func(x): return x.bus == Audio.AMBIENCE).size(), on_master.size(), all_players.size()],
		not map_snd.is_empty() and map_snd.all(func(x): return x.bus == Audio.AMBIENCE) and on_master.is_empty())
	# Systemmenü -> Einstellung
	h.open_menu()
	_press(h.dlg(h.MENU), "Btn_Setting")
	await _frames(2)
	var d = h.dlg(h.SETTINGS)
	var v0: Dictionary = h.settings_values() if d != null else {}
	_check("Systemmenü -> Einstellung: Win_SettingSystem offen %s, Menü zu %s, Werte %s (gespeichert %s)" % [str(h.settings_open()),
		str(not h.menu_open()), str(v0), str(orig)], h.settings_open() and not h.menu_open() and v0 == orig)
	if d == null:
		return
	var music_before = Audio.level(Audio.MUSIC)
	d.item("Chk_Music").button_pressed = false
	d.item("Slider_Environment").value = 20
	await _frames(1)
	var music_off = Audio.level(Audio.MUSIC)
	var env20 = Audio.level(Audio.AMBIENCE)
	var locked = not d.item("Slider_Music").editable
	_press(d, "Btn_Exit")
	await _frames(1)
	_check("Spielsounds aus: Musik %.2f -> %.2f, Regler gesperrt %s; Umgebung 20 -> %.2f; Verwerfen: zu %s, Musik %.2f, Umgebung %.2f" % [
		music_before, music_off, str(locked), env20, str(not h.settings_open()), Audio.level(Audio.MUSIC), Audio.level(Audio.AMBIENCE)],
		music_off == 0.0 and locked and absf(env20 - 20.0 / 99.0) < 0.01 and not h.settings_open()
		and absf(Audio.level(Audio.MUSIC) - music_before) < 0.01 and absf(Audio.level(Audio.AMBIENCE) - (int(orig["env_vol"]) / 99.0 if orig["sound"] else 0.0)) < 0.01)
	h.open_settings()
	d.item("Chk_Ambience").button_pressed = false
	_press(d, "Btn_Decide")
	await _frames(2)
	var saved = Settings.new("client")
	_check("Effekte aus + Bestätigen: gespeichert sound %s, Effekte %.2f, Umgebung %.2f, Fenster zu %s" % [str(saved.value("sound")),
		Audio.level(Audio.EFFECTS), Audio.level(Audio.AMBIENCE), str(not h.settings_open())],
		saved.value("sound") == false and Audio.level(Audio.EFFECTS) == 0.0 and Audio.level(Audio.AMBIENCE) == 0.0 and not h.settings_open())
	# andere Grafik-Schnittstelle: Übernehmen fragt nach dem Neustart, Nein (erst die laufende speichern: unter GL steht
	# in den Einstellungen sonst "vulkan", das wäre keine Änderung)
	var restarts = []
	h.restart_requested.connect(func(r): restarts.append(r))
	var other_r = "opengl" if Renderer.current() == "vulkan" else "vulkan"
	h.open_settings()
	d.item("Chk_Ambience").button_pressed = true
	d.item("Combo_Renderer").select(h.RENDERERS.find(Renderer.current()))
	_press(d, "Btn_Decide")
	await _frames(2)
	var quiet = not h.aui.has_message_box()
	h.open_settings()
	d.item("Combo_Renderer").select(h.RENDERERS.find(other_r))
	_press(d, "Btn_Apply")
	await _until(func(): return h.aui.has_message_box(), 3.0)
	var box = _message_box(h)
	var asked = box != null
	if box != null:
		box.send("IDNO")
	await _frames(2)
	var after = Settings.new("client")
	d.item("Combo_Renderer").select(h.RENDERERS.find(Renderer.current()))
	_press(d, "Btn_Decide")
	await _frames(2)
	var again = h.aui.has_message_box()
	_check("Grafik: laufende %s gespeichert ohne Frage %s; %s + Übernehmen: gespeichert '%s', Frage nach dem Neustart %s, Nein -> kein Neustart %s; zurück auf %s ohne Frage %s" % [
		Renderer.current(), str(quiet), other_r, str(after.value("renderer")), str(asked), str(restarts), Renderer.current(), str(not again)],
		quiet and after.value("renderer") == other_r and asked and restarts.is_empty() and not again
		and Settings.new("client").value("renderer") == Renderer.current())
	# OpenGL nie mit Render-Thread (Performance-Fahrplan 4 H1): ein mitgegebenes --render-thread fällt weg, dafür "safe"
	var args = Renderer.restart_args("opengl", PackedStringArray(["--path", "/p", "--remote-debug", "tcp://127.0.0.1:6007", "--rendering-driver",
		"vulkan", "--editor-pid", "42", "--render-thread", "separate", "res://game/main.tscn"]), PackedStringArray(["--port=29000", Renderer.SWITCHED]))
	var want_args = PackedStringArray(["--path", "/p", "res://game/main.tscn", "--rendering-method", "gl_compatibility", "--rendering-driver",
		"opengl3", "--render-thread", "safe", "--", "--port=29000", Renderer.SWITCHED])
	var cases = [Renderer.should_switch("opengl", "vulkan", "x11", PackedStringArray(), PackedStringArray()),
		Renderer.should_switch("vulkan", "vulkan", "x11", PackedStringArray(), PackedStringArray()),
		Renderer.should_switch("opengl", "vulkan", "headless", PackedStringArray(), PackedStringArray()),
		Renderer.should_switch("opengl", "vulkan", "x11", PackedStringArray(["--rendering-driver", "vulkan"]), PackedStringArray()),
		Renderer.should_switch("opengl", "vulkan", "x11", PackedStringArray(), PackedStringArray([Renderer.SWITCHED]))]
	_check("Neustart-Argumente: %s; Wechsel beim Start (anders / gleich / ohne Fenster / Renderer genannt / schon gewechselt) %s" % [
		" ".join(args), str(cases)], args == want_args and cases == [true, false, false, false, false])
	# Einstellungen wie vorher
	for k in orig:
		keep.set_value(k, orig[k])
	keep.save()
	if h.settings != null:
		for k in orig:
			h.settings.set_value(k, orig[k])
	Audio.apply_settings(keep)

# Knopf eines Dialogs drücken wie mit der Maus: sendet seinen Befehl aus der XML (Command="confirm" ...), nicht den Namen
func _press(d, button: String) -> void:
	var b = d.item(button)
	if b is BaseButton:
		b.pressed.emit()
	else:
		_check("Knopf %s fehlt" % button, false)

# Gebietskarte (B31a): M öffnet Win_MidMap mit dem Bild des Gebiets am Ort (Lua Instance[9], 1024 x 1024), Pfeil an der eigenen
# Lage (hin und zurück gerechnet), Koordinaten der Figur; NPC-Liste mit dem Teleportstein (Art 1), Symbolliste: "Teleporter" abhaken
# nimmt seine Marke von der Karte;
# Monster-Liste aus den Spawns der Map (Stufe, Name), Häkchen -> ihre Spawn-Orte als Marken; Klick auf die Karte -> Autoroute zum
# Kartenpunkt; Doppelklick auf die NPC-Zeile -> Autoroute mit ihrem Namen; Esc schließt, M öffnet und schließt
func _midmap(w) -> void:
	var h = w.hud
	w.cancel_route()
	_key(KEY_M, true)
	_key(KEY_M, false)
	await _until(func(): return h.midmap_open(), 3.0)
	await _frames(2)
	var d = h.dlg(h.MIDMAP)
	if d == null or not h.midmap_open():
		_check("Gebietskarte mit M offen", false)
		return
	var img = d.item("Img_MidMap")
	var tex: Texture2D = img.texture if img is TextureRect else null
	var p: Vector3 = h._radar_pos
	var at: Vector2 = h.world_to_midmap(Vector2(p.x, p.z))
	var view = h._midmap_view
	var back: Vector2 = h.midmap_to_world(at)
	var coord = d.get_text("Lab_Coordinate")
	_check("M: Gebietskarte offen, Gebiet %d (übergeordnet %d), Bild %s, Titel '%s', Pfeil %s (Figur %s, zurückgerechnet %s), Koordinaten '%s'" % [
		h.midmap_zone, h._midmap_parent, str(tex.get_size()) if tex != null else "-", d.get_text("Title"), str(view.arrow_at.round()),
		str(at.round()), str(back.round()), coord], tex != null and tex.get_size() == Vector2(1024, 1024) and d.get_text("Title") != ""
		and view.arrow_at.distance_to(at) < 0.5 and Rect2(Vector2.ZERO, view.size).has_point(at)
		and back.distance_to(Vector2(p.x, p.z)) < 0.5 and coord == "%d, %d" % [roundi(p.x), roundi(p.z)])
	# eigene Figur als einfacher Cursor (Host.tga, 20 x 20, wie MAPMARK_HOST; nicht die Kompassrose der Minimap), die Spitze
	# zeigt in Laufrichtung: W kurz halten, den Weg auf der Karte mit der Spitze vergleichen
	var p0: Vector3 = w.player.global_position
	_key(KEY_W, true)
	await create_timer(0.6).timeout
	_key(KEY_W, false)
	await _physics(10)
	var p1: Vector3 = w.player.global_position
	h._update_midmap()
	var walked: Vector2 = h.world_to_midmap(Vector2(p1.x, p1.z)) - h.world_to_midmap(Vector2(p0.x, p0.z))
	var tip = Vector2(sin(view.arrow_rot), -cos(view.arrow_rot))
	_check("Gebietskarte: eigene Figur als Cursor %s, Spitze %s zeigt in Laufrichtung %s (%.3f)" % [str(view.arrow.get_size())
		if view.arrow != null else "-", str(tip.snappedf(0.01)), str(walked.normalized().snappedf(0.01)),
		tip.dot(walked.normalized()) if walked.length() > 0.0 else 0.0], view.arrow != null and view.arrow.get_size() == Vector2(20, 20)
		and walked.length() > 0.5 and tip.dot(walked.normalized()) > 0.95)
	# Minimap ebenso (wie das Original: +X nach rechts, +Z nach oben)
	var mini = h._arrow
	var mini_tip = Vector2(sin(mini.rotation), -cos(mini.rotation))
	var mini_walk = Vector2(h._radar_mx() * (p1.x - p0.x), -(p1.z - p0.z)).normalized()
	_check("Minimap: Cursor %s statt Kompassrose, Spitze %s zeigt in Laufrichtung %s (%.3f)" % [str(mini.size), str(mini_tip.snappedf(0.01)),
		str(mini_walk.snappedf(0.01)), mini_tip.dot(mini_walk)], mini.texture != null and mini.texture.get_size() == Vector2(20, 20)
		and mini_tip.dot(mini_walk) > 0.95)
	var combo = h._midmap_sub_item("Sub_Npc_Name", "Combo_Npc")
	var names = h._midmap_sub_item("Sub_Npc_Name", "List_Region")
	var rows = h._midmap_npc_rows.map(func(m): return str(m["desc"]))
	var listed = []
	if names is ItemList:
		for i in names.item_count:
			listed.append(names.get_item_text(i))
	# Teleportstein an seiner Art (markType 1 = Teleporter), nicht am Text: Eng hat hier einen chinesischen, Franz "Téléportation"
	var tele = h._zones[h.midmap_zone]["marks"].filter(func(m): return (int(m["type"]) & 1) != 0)
	var marks_now = func(): return view.marks.filter(func(m): return not tele.is_empty() and m[1] == h._midmap_tex(tele[0]["image"])).size()
	var shown_before = marks_now.call()
	# NPC-Symbolliste nach Funktion: die Arten mit Häkchen, "Teleporter" abhaken -> Marke weg, wieder an
	h._on_midmap_command("Rdo_Map2")
	var line1 = h._midmap_sub_item("Sub_Npc_Name", "Txt_Line1_2")
	var type_line = line1.text if line1 is Label else "-"
	var chk1 = h._midmap_sub_item("Sub_Npc_Name", "Chk_1")
	var type_on = chk1 is BaseButton and chk1.button_pressed
	h._on_midmap_check(false, "npc", 0)
	h._update_midmap()
	var shown_off = marks_now.call()
	h._on_midmap_check(true, "npc", 0)
	h._update_midmap()
	var shown_on = marks_now.call()
	h._on_midmap_command("Rdo_Map1")
	_check("NPC-Liste: Namen %s; Symbolliste nach Funktion: Zeile 1 '%s' angehakt %s, abgehakt Marken %d -> %d -> %d; Auswahl %d Einträge (%s)" % [
		str(listed), type_line, str(type_on), shown_before, shown_off, shown_on, combo.item_count if combo is OptionButton else -1,
		combo.get_item_text(1) if combo is OptionButton and combo.item_count > 1 else "-"], not tele.is_empty() and str(tele[0]["desc"]) in listed
		and listed == rows and type_line == str(h._npc_mark_types[0][1]) and type_on and shown_before == 1 and shown_off == 0 and shown_on == 1
		and combo is OptionButton and combo.item_count == 2 and names.visible and not combo.visible)
	var mons: Array = h.map_monsters
	var lv1 = h._midmap_sub_item("Sub_Monster", "Txt_Line1_1")
	var nm1 = h._midmap_sub_item("Sub_Monster", "Txt_Line1_2")
	var count_marks = func(): return view.marks.filter(func(m): return m[1] == h._mark_tex.get("monster")).size()
	var before = count_marks.call()
	h._on_midmap_check(true, "monster", 0)
	var shown = count_marks.call()
	h._on_midmap_check(false, "monster", 0)
	_check("Monster-Liste: %d Monster aus den Spawns, Zeile 1 '%s %s', Häkchen: %d -> %d Spawn-Marken" % [mons.size(),
		lv1.text if lv1 is Label else "-", nm1.text if nm1 is Label else "-", before, shown], mons.size() > 3 and nm1 is Label
		and nm1.text == str(mons[0]["name"]) and lv1.text == h.texts()["skill_level"] % int(mons[0]["level"]) and shown > before)
	# Klick 12 m neben der Figur -> Autoroute dorthin
	var px: Vector2 = h.world_to_midmap(Vector2(p.x + 12.0, p.z))
	var want: Vector2 = h.midmap_to_world(px)
	h._midmap_click(px)
	await _frames(2)
	var r: Dictionary = w._route_next if not w._route_next.is_empty() else w.route
	var goal = r.get("goal")
	_check("Klick auf die Karte bei %s -> Autoroute '%s' zu %s (Kartenpunkt %s)" % [str(px.round()), str(r.get("label", "")),
		str(goal), str(want)], goal != null and Vector2(goal.x, goal.z).distance_to(want) < 0.5 and r.get("label", "") == h.texts()["map_point"])
	w.cancel_route()
	await _frames(2)
	h.midmap_route_line("npc", 0)
	await _frames(2)
	r = w._route_next if not w._route_next.is_empty() else w.route
	_check("Doppelklick auf die NPC-Zeile -> Autoroute '%s' zu %s" % [str(r.get("label", "")), str(r.get("goal"))],
		r.get("label", "") == rows[0] if not rows.is_empty() else false)
	w.cancel_route()
	_midmap_follow(h, p)
	await _shot("21_midmap")
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	await _frames(2)
	var esc_closed = not h.midmap_open()
	_key(KEY_M, true)
	_key(KEY_M, false)
	await _frames(2)
	var reopened = h.midmap_open()
	_key(KEY_M, true)
	_key(KEY_M, false)
	await _frames(2)
	_check("Esc schließt die Gebietskarte %s, M öffnet %s und schließt %s" % [str(esc_closed), str(reopened), str(not h.midmap_open())],
		esc_closed and reopened and not h.midmap_open())

# Das oberste Meldungsfenster des HUD (aui_manager.gd message_box) oder null
func _message_box(h):
	for i in range(h.aui._top.get_child_count() - 1, -1, -1):
		var c = h.aui._top.get_child(i)
		if c.get("message_box") == true:
			return c
	return null

func _gfx_refresh(w) -> void:
	var R = w._gfx_refresh
	if R == null:
		_check("gfx_refresh.gd fehlt", false)
		return
	var model_ok = false
	var info = "kein Modell mit CoGfx"
	var have_orig = DirAccess.dir_exists_absolute(w.attack_fx.importer.data_root) # ohne Original-Daten (P2f6) gibt es keine .ecm
	for path in (w._scenes if have_orig else {}):
		var sc: PackedScene = w._scenes[path]
		if sc == null or w._stale.has(path):
			continue
		var ecm: Dictionary = w.attack_fx.importer.read_ecm(str(R._root_meta(sc, "ecm_path", "")))
		if ecm.get("cogfx", []).filter(func(e): return int(e.get("type", 0)) == 100).is_empty():
			continue
		var inst = sc.instantiate()
		inst.remove_meta(R.STAMP_META)
		var stale = PackedScene.new()
		stale.pack(inst)
		inst.free()
		var r: Dictionary = R.refresh_model(w.attack_fx.importer, stale, w.attack_fx._scene)
		info = "%s: veraltet %s -> %s, GFX %d neu / %d alt" % [str(path).get_file(), R.outdated(stale), R.outdated(r["scene"]), r["gfx"], r["removed"]]
		model_ok = R.outdated(stale) and not R.outdated(r["scene"]) and r["gfx"] > 0 and r["gfx"] == r["removed"]
		break
	var swap_ok = false
	var swap_info = "kein Karten-Effekt"
	for n in w.map_root.find_children("*", "Node3D", true, false):
		var p: String = n.scene_file_path
		if p == "" or not w._map_owned(n) or R.gfx_path(p) == "" or not n.has_meta("valid_time"):
			continue
		var parent = n.get_parent()
		var nm = n.name
		var xf: Transform3D = n.transform
		var vt = n.get_meta("valid_time")
		var old_id = n.get_instance_id()
		w._map_gfx[p] = [n]
		w._refresh_map_gfx(p)
		var neu = parent.get_node_or_null(NodePath(nm))
		swap_info = "%s: getauscht %s, Lage gleich %s, Tageszeit %s" % [nm, neu != null and neu.get_instance_id() != old_id,
			neu != null and neu.transform.is_equal_approx(xf), str(neu.get_meta("valid_time", "-")) if neu != null else "-"]
		swap_ok = neu != null and neu.get_instance_id() != old_id and neu.transform.is_equal_approx(xf) and neu.get_meta("valid_time", -1) == vt \
			and not R.outdated(w.attack_fx._scene(R.gfx_path(p)))
		break
	if swap_info == "kein Karten-Effekt" and w.refreshed_gfx > 0:
		# alter Import: der Client hat schon alle Karten-Effekte getauscht -> einer davon trägt den aktuellen Stand und die Tageszeit
		for n in w.map_root.find_children("*", "Node3D", true, false):
			if n.has_meta("valid_time") and R.is_gfx(n) and n.scene_file_path == "" and str(n.get_meta(R.STAMP_META, "")) == R.stamp():
				swap_info = "%s schon beim Laden getauscht (aktueller Stand, Tageszeit %s)" % [n.name, str(n.get_meta("valid_time"))]
				swap_ok = true
				break
	if swap_info == "kein Karten-Effekt":
		# G8a / G7: alle Karten-Effekte laufen nativ (Platzhalter fw_gfx_slot.gd) - kein alter Knoten-Import mehr zu tauschen
		var slots = _native_slots(w.map_root, true)
		if slots > 0:
			swap_info = "alle Karten-Effekte nativ (%d Platzhalter)" % slots
			swap_ok = true
	if not model_ok and info == "kein Modell mit CoGfx" and not have_orig:
		# ohne Original-Daten (P2f6) gibt es keine .ecm, aus der ein veraltetes Modell neu gebaut würde - und keine alten Importe
		info = "ohne Original-Daten nicht prüfbar"
		model_ok = true
	_check("Alte Importe: beim Laden neu gebaut %d Modelle / %d Karten-Effekte, Warteschlange leer (%d); %s; %s" % [w.refreshed_models,
		w.refreshed_gfx, w._gfx_queue.size(), info, swap_info], w._gfx_queue.is_empty() and model_ok and swap_ok)

# Performance-Fahrplan P1: GFX-Materialien der Map verweisen auf gemeinsame Shader-Dateien (ECM_Import/shaders), gleicher
# Text = dasselbe Shader-Objekt über alle Szenen; Vorwärmen hinter dem Ladebildschirm nur mit GL
func _shader_pool(w) -> void:
	var by_code = {}
	var files = 0
	var total = 0
	var split = 0
	for gi in w.map_root.find_children("*", "GeometryInstance3D", true, false):
		var m = gi.material_override as ShaderMaterial
		if m == null or m.shader == null or not R_is_gfx_material(gi):
			continue
		total += 1
		if m.shader.resource_path.begins_with("res://ECM_Import/shaders/"):
			files += 1
		var c: String = m.shader.code
		if by_code.has(c) and by_code[c] != m.shader:
			split += 1
		by_code[c] = m.shader
	var gl = RenderingServer.get_current_rendering_method() == "gl_compatibility"
	# G8a / G7: laufen alle Karten-Effekte nativ, gibt es keine Knoten-Materialien der Map mehr
	var slots = _native_slots(w.map_root, false)
	_check("Shader-Vorrat (P1): %d GFX-Materialien der Map, %d mit Shader-Datei, %d Texte, doppelte Objekte %d, Vorrat %d; vorgewärmt %d (GL %s); native Platzhalter %d" % [
		total, files, by_code.size(), split, w._gfx_parser.shader_pool_size(), w.prewarmed, gl, slots],
		(total > 0 or slots > 0) and split == 0 and (files == total or w.refreshed_gfx > 0) and (total == 0 or (w.prewarmed > 0) == gl))

# Platzhalter nativer GFX (fw_gfx_slot.gd) unter root; timed: nur Karten-Effekte mit Tageszeit (valid_time)
static func _native_slots(root: Node, timed: bool) -> int:
	var n = 0
	for c in root.find_children("*", "Node3D", true, false):
		var sc = c.get_script()
		if sc != null and str(sc.resource_path).ends_with("fw_gfx_slot.gd") and (not timed or c.has_meta("valid_time")):
			n += 1
	return n

static func R_is_gfx_material(gi: Node) -> bool:
	var el = gi.get_parent()
	return el != null and typeof(el.get("parsed_data")) == TYPE_DICTIONARY

func _gfx_order(w) -> void:
	var sc: PackedScene = w.attack_fx._scene("人物/飞行/飞火球.gfx")
	var n = sc.instantiate() if sc != null else null
	var prio = {}
	var warp_code = ""
	var core = -999
	var warp_prio = 999
	var scaled = false
	if n != null:
		for mi in n.find_children("*", "GeometryInstance3D", true, false):
			var m = mi.material_override as ShaderMaterial
			var el = mi.get_parent()
			if m == null or m.shader == null or el == null:
				continue
			var d = el.get("parsed_data")
			var warp = typeof(d) == TYPE_DICTIONARY and str(d.get("Warp", "0")).strip_edges() == "1"
			prio[str(el.name)] = m.render_priority
			if warp:
				warp_prio = m.render_priority
				warp_code = m.shader.code
			if str(el.name).ends_with("_ID_101"):
				core = m.render_priority
			if "g_scale" in m.shader.code:
				scaled = true
		n.free()
	var others = prio.values().filter(func(v): return v != warp_prio)
	# Lage-Geschichte (B10): das Überfall-GFX 加速 am Rücken bekommt sie für seine ungebundenen Partikel
	var wind = w.attack_fx.attach(w.player, w.player.model, "策划联入/加速.gfx", "HH_Spine")
	var wind_ok = false
	var wind_txt = "nicht angehängt"
	if typeof(wind) == TYPE_INT: # nativ (Bänder 110 / Partikel mit IsBind 0): der Manager führt die Lage-Geschichte
		w.attack_fx.fx.advance(0.0)
		var samples = int(w.attack_fx.fx.trail_samples(wind))
		wind_txt = "nativ, %d Proben der Lage-Geschichte" % samples
		wind_ok = samples >= 1
	elif wind != null:
		var drivers = wind.find_children("Lage_Geschichte", "", true, false).size()
		wind_txt = "Knoten, %d ungebundene Partikel-Netze mit Lage-Geschichte" % drivers
		wind_ok = drivers >= 3
	w.attack_fx.detach(wind)
	_check("Überfall-GFX 加速 an der Figur: %s" % wind_txt, wind_ok)
	_check("Feuerball: Warp zeichnet zuerst (%d), Kern 101 zuletzt (%d von %s), Warp zeigt nur das verschobene Bild, Partikel mit GFX-Maßstab (%s)" % [
		warp_prio, core, str(prio.values()), scaled], sc != null and warp_prio == Material.RENDER_PRIORITY_MIN and not others.is_empty()
		and core == others.max() and "textureLod(screen_texture" in warp_code and not "normal_map" in warp_code and scaled)
	# Blitzschläger-Klinge 闪电剑刀效果 (Decal 100, 闪电.dds 1 x 4 mit UVExchg): Tausch erst nach dem Bild der Folge, sonst vier
	# Blitze nebeneinander ("Dreizack"); Drachen-Blitz 黑龙王BOOS闪电连接 (gerade, Endpunkte an Haken): Ausschlag in Weltmaßen
	var uv_ok = false
	var blade: PackedScene = w.attack_fx._scene("人物/技能/战士/闪电剑刀效果.gfx")
	if blade != null:
		var bn = blade.instantiate()
		for mi in bn.find_children("*", "GeometryInstance3D", true, false):
			var m = mi.material_override as ShaderMaterial
			if m != null and m.shader != null and str(mi.get_parent().name).begins_with("Element_1_0_ID_100"):
				var c: String = m.shader.code
				uv_ok = c.find("frame_y / f_rows") > 0 and c.find("final_uv = final_uv.yx") > c.find("frame_y / f_rows")
		bn.free()
	var amp_ok = false
	var ltn: PackedScene = w.attack_fx._scene("怪物/怪物身上效果/黑龙王BOOS闪电连接.gfx")
	if ltn != null:
		var ln = ltn.instantiate()
		for mi in ln.find_children("Lightning_GFX", "GeometryInstance3D", true, false):
			var m = mi.material_override as ShaderMaterial
			amp_ok = m != null and m.shader != null and "amp /= w_scale;" in m.shader.code
		ln.free()
	elif not DirAccess.dir_exists_absolute(w.attack_fx.importer.data_root):
		amp_ok = true # ohne Original-Daten (P2f6) nur, wenn die Map des Drachen mit umgewandelt ist
	_check("Blitzschläger-Klinge: UV-Tausch nach dem Bild der Folge (%s); Drachen-Blitz mit Ausschlag in Weltmaßen (%s)" % [uv_ok, amp_ok],
		uv_ok and amp_ok)

# Fertigkeit einsetzen (Fertigkeiten-Fahrplan F2): Taste 2 (Hieb, Leiste unten Platz 2) ohne Ziel -> Meldung;
# auf ein Wildschwein: hinlaufen, zaubern (Aktion 战士_斩击, Zauberbalken mit dem Namen), Treffer mit Zahl,
# Mana weniger, Abklingzeit-Uhr auf dem Platz; gleich noch einmal -> "noch nicht bereit"
func _skill_cast(w) -> void:
	var h = w.hud
	var me = w.my_id
	var skill_name = Hud_plain(w.skill_data.skill_name(122))
	w.select_target(0)
	await _until(func(): return w.target_id == 0, 3.0)
	var lines = h.chat_lines.size()
	_key(KEY_2, true)
	_key(KEY_2, false)
	await _until(func(): return h.chat_lines.size() > lines, 3.0)
	_check("Taste 2 ohne Ziel: %s" % (h.chat_lines[-1] if h.chat_lines.size() > lines else "-"), h.chat_lines.size() > lines
		and h.chat_lines[-1].contains(Proto.text(Proto.Code.NO_TARGET, ls.language)))
	if h.chat_lines.size() > lines:
		h.chat_lines.pop_back() # erwartete Meldung (die Quests prüfen später: keine Fehlermeldung im Chat)
	var boar = _nearest(w, BOAR)
	if boar == null:
		_check("Wildschwein für Hieb", false)
		return
	var bid: int = boar.id
	w.select_target(bid)
	await _until(func(): return w.target_id == bid, 3.0)
	var mp0 = int(h.stats.get("mp", 0))
	_sk_mp = [mp0, -1]
	var shots0 = [w.attack_fx.launched, w.attack_fx.resolved_shots]
	ls.session.net.pushed.connect(_skill_push)
	var hit = {}
	ls.session.net.pushed.connect(func(what, d): if what == "hit" and int(d["src"]) == me and int(d.get("skill", 0)) == 122 and hit.is_empty(): hit.merge(d))
	_key(KEY_2, true)
	_key(KEY_2, false)
	await _until(func(): return w.casting.has("end"), 60.0) # das nächste Wildschwein steht gut 80 m weit
	await _frames(3)
	var act = str(w.player.anim.current_animation)
	var bar_text = str(h.dlg(h.PROGRESS).get_text("Txt_info")) if h.progress_shown() else ""
	_check("Taste 2: hinlaufen und Hieb zaubern (Aktion %s, Zauberbalken '%s'%s)" % [act, bar_text,
		"" if w.casting.has("end") else ", Chat: " + (h.chat_lines[-1] if not h.chat_lines.is_empty() else "-")],
		w.casting.has("end") and act == "战士_斩击" and bar_text.contains(skill_name))
	# Zaubern sperrt die Bewegung (CanDo CANDO_MOVETO, bSkillInterruptByMove aus wie im Original): W bewegt nicht, es läuft weiter
	var cast_at = w.player.global_position
	_key(KEY_W, true)
	await create_timer(0.4).timeout
	var cast_moved = Vector2(w.player.global_position.x - cast_at.x, w.player.global_position.z - cast_at.z).length()
	var still_casting = w.casting.has("end")
	_key(KEY_W, false)
	_check("W während des Zauberns: die Figur steht (%.2f m), das Zaubern läuft weiter %s" % [cast_moved, str(still_casting)],
		cast_moved < 0.05 and still_casting and w.player.move_locked)
	await _shot("18_skill")
	await _until(func(): return not hit.is_empty() and w.casting.is_empty(), 5.0)
	await _until(func(): return _sk_mp[1] >= 0, 2.0)
	ls.session.net.pushed.disconnect(_skill_push)
	var slot = h.skill_control("bar0", 1)
	var cool = slot.get_node_or_null("Cool") if slot != null else null
	await _frames(2)
	_check("Hieb trifft (%s Schaden%s), Mana %d -> %d, Balken weg, Abklingzeit-Uhr auf Platz 2 (%.2f)" % [str(hit.get("dmg")),
		", verfehlt" if hit.get("miss", false) else "", _sk_mp[0], _sk_mp[1], cool._left if cool != null else -1.0],
		not hit.is_empty() and _sk_mp[1] == _sk_mp[0] - 18 and not h.progress_shown() and cool != null and cool._left > 0.0
		and h.cool_fraction(122) > 0.0)
	await _shot("19_cooldown")
	lines = h.chat_lines.size()
	_key(KEY_2, true)
	_key(KEY_2, false)
	await _until(func(): return h.chat_lines.size() > lines, 3.0)
	_check("gleich noch einmal: %s" % (h.chat_lines[-1] if h.chat_lines.size() > lines else "-"), h.chat_lines.size() > lines
		and h.chat_lines[-1].contains(Proto.text(Proto.Code.SKILL_COOLDOWN, ls.language)))
	if h.chat_lines.size() > lines:
		h.chat_lines.pop_back()
	await _until(func(): return h.cool_fraction(122) == 0.0, 5.0)
	await _until(func(): return cool == null or cool._left <= 0.0, 0.5) # die Uhr prüft 30-mal je Sekunde (hud.gd CoolOverlay)
	_check("nach 3 s ist Hieb wieder bereit (Uhr weg)", h.cool_fraction(122) == 0.0 and cool != null and cool._left <= 0.0)
	# Abschuss mit der Bewegung (attack_fx.gd launch beim Zaubern, das Stocken beim Eispfeil): der Treffer des Servers wird
	# an den schon laufenden Angriff gebunden, nicht neu gestartet
	var hieb_pts = w.attack_fx.points_of(w.player.model, "战士_斩击")
	_check("Hieb: Angriff startet mit der Aktion (Angriffspunkte %s, gestartet %d, Treffer gebunden %d)" % [str(hieb_pts),
		w.attack_fx.launched - shots0[0], w.attack_fx.resolved_shots - shots0[1]], not hieb_pts.is_empty()
		and w.attack_fx.launched - shots0[0] == 1 and w.attack_fx.resolved_shots - shots0[1] == 1)
	# B26: die Aktion einer Fertigkeit läuft einmal (nachgeladene Aktionen der umgewandelten Figur liefen als Schleife weiter)
	var slash = w.player.anim.get_animation("战士_斩击") if w.player.anim.has_animation("战士_斩击") else null
	_check("Hieb-Aktion lief einmal (Schleife %s, jetzt '%s')" % [str(slash.loop_mode) if slash != null else "-",
		w.player.anim.current_animation], slash != null and slash.loop_mode == Animation.LOOP_NONE
		and w.player.anim.current_animation != "战士_斩击")
	# P3: GFX und Klänge der Fertigkeit lagen schon beim Betreten im Speicher (sonst ruckelt das erste Zaubern)
	var hieb_files = _action_files(w, "战士_斩击")
	var hieb_late = _late_loads(w, hieb_files)
	_check("Hieb ohne Nachladen: %d GFX / Klänge der Aktion vorab geladen, beim Zaubern nachgeladen %s" % [hieb_files.size(),
		str(hieb_late)], not hieb_files.is_empty() and hieb_late.is_empty())
	await _skill_chain(w)
	w.stop_attack()
	w.select_target(0)
	# Statuseffekte (F3) im Client: Meldungen buffs, hit mit buff (nur Zahl, sofort), heal (grüne Zahl)
	var mob = _nearest(w, BOAR)
	if mob != null:
		var mid: int = mob.id
		var labels = func(): return w.bubbles.made
		var l0 = labels.call()
		w._on_pushed("buffs", {"id": mid, "list": [[583, 1, 5000, 5000]]})
		w._on_pushed("hit", {"src": me, "dst": mid, "dmg": 30, "miss": false, "crit": false, "buff": 583, "hp": 100, "max_hp": 426})
		w._on_pushed("heal", {"src": me, "dst": me, "amount": 50, "buff": 120, "hp": int(h.stats.get("hp", 1)), "max_hp": int(h.stats.get("max_hp", 1))})
		var l1 = labels.call()
		var b: Array = w.buffs.get(mid, [])
		var left = int(b[0][2]) - Time.get_ticks_msec() if not b.is_empty() else -1
		_check("Client merkt sich Brennen am Monster (Rest %d ms), Brand-Schaden und Heilung als Zahlen sofort (%d neu)" % [left, l1 - l0],
			not b.is_empty() and int(b[0][0]) == 583 and left > 4500 and left <= 5000 and l1 - l0 == 2)
		w._on_pushed("buffs", {"id": mid, "list": []})
		_check("leere Liste: Effekte weg", not w.buffs.has(mid))
		await _head_info(w, mob)
		await _buff_display(w, mob)
		await _seal_display(w, mob)
		await _start_skills(w)
		await _passive_switch(w)
		await _skill_window(w)

# Fertigkeiten schnell nacheinander (Vermerk des Spielers 07.12.: dazwischen kam ein Normalangriff). Wie im Original holt der
# Normalangriff erst aus (attack_point 0,7 s), eine Fertigkeit beendet ihn (melee_end), eine während des Zauberns gedrückte
# beginnt direkt nach dessen Ende ohne Schlag dazwischen; danach greift die Figur wieder an (autoattack 0), erst nach dem Ausholen.
# Zweite Fertigkeit 破魔斩 (126, 1 s; Blitzhieb 124 muss für das K-Fenster ungelernt bleiben); das Wildschwein ist dabei
# unverwundbar (Testbefehl, Effekt 269), sonst tötet es schon Hieb (gut 480 Schaden)
# GUI-Fahrplan G1 / G3: obere Leiste und EXP-Balken über die ganze Breite, Chat / Schnellleiste / Minikarte darüber,
# Tooltip mit EXP / EXP der Stufe
func _exp_bar(h) -> void:
	var room: Vector2 = h.aui.size
	var top = h.dlg("WinMain1")
	var bar = h.dlg("ExpBar")
	var grid = h.dlg("ExpGrid")
	_check("obere Leiste über die ganze Breite (%.0f von %.0f)" % [top.size.x, room.x], top != null and top.visible
		and is_equal_approx(top.size.x, room.x) and top.position.x == 0.0)
	_check("EXP-Balken unten über die ganze Breite (%s, %s)" % [bar.position, bar.size], bar.visible and grid.visible
		and is_equal_approx(bar.size.x, room.x) and is_equal_approx(bar.position.y + bar.size.y, room.y)
		and is_equal_approx(grid.size.x, room.x) and is_equal_approx(bar.item("Pro_Exp").size.x, room.x))
	var chat = h.dlg("Chat")
	var mini = h.dlg("MiniMap")
	var q = h.dlg("QuickBar0")
	_check("Chat, Schnellleiste und Minikarte über dem Balken (%.0f / %.0f / %.0f <= %.0f)" % [chat.position.y + chat.size.y,
		q.position.y + q.size.y, mini.position.y + mini.size.y, bar.position.y], chat.position.y + chat.size.y <= bar.position.y
		and is_equal_approx(q.position.y + q.size.y, bar.position.y) and mini.position.y + mini.size.y <= bar.position.y
		and not q.item("Pro_Exp").visible)
	# Marke an der nächsten Abschnittsgrenze (Stufe 2: ein Abschnitt = 140 EXP -> am Ende), Tooltip mit den Zahlen
	var mark = grid.item("Pro_ExpGird")
	mark.mouse_entered.emit()
	var tip = h.tooltip_text()
	mark.mouse_exited.emit()
	_check("EXP-Marke %.0f %%, Tooltip '%s'" % [mark.value, tip.replace("\n", " | ")], is_equal_approx(mark.value, 100.0)
		and tip.contains("50") and tip.contains("140") and not h.tooltip_text().contains("140"))

# GUI-Fahrplan G12 / G2: Treffer wie AUIManager (leere Fläche von Win_Main3 fängt keine Klicks auf die rechte Leiste), Kreuz
# verschiebt die rechte Leiste, Pfeile öffnen die Zusatzleisten (zu -> eine -> beide -> zu), Schloss sperrt das Herausziehen;
# Hand-Zeiger über einem Link der Verfolgung
func _bars_and_links(w) -> void:
	var h = w.hud
	var q1 = h.dlg("QuickBar1")
	var slot: Control = q1.item("Sc_11")
	var at: Vector2 = slot.get_global_transform_with_canvas() * (slot.size / 2.0)
	_check("rechte Leiste F2 frei: Win_Main3 fängt dort nichts, die Leiste schon", not h.dlg("WinMain3").hit(at) and q1.hit(at))
	var mv: Control = q1.item("Img_Move")
	var from = q1.position
	var grab: Vector2 = mv.get_global_transform_with_canvas() * (mv.size / 2.0)
	_check("Kreuz der rechten Leiste trifft die Leiste", mv.visible and q1.hit(grab))
	var press = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.global_position = grab
	q1._gui_input(press)
	var move = InputEventMouseMotion.new()
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.global_position = grab + Vector2(-60, 40)
	q1._gui_input(move)
	var release = InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.global_position = move.global_position
	q1._gui_input(release)
	_check("am Kreuz verschoben (%s -> %s)" % [from, q1.position], q1.position.x < from.x and q1.position.y > from.y)
	var states = []
	for i in 3:
		h.dlg("QuickBar1").send("Btn_QBVExtra")
		await _frames(1)
		states.append(h.extra_bars_shown("QuickBar1"))
	h.dlg("QuickBar1").send("Btn_QBVExtra")
	await _frames(2)
	var q4 = h.dlg("QuickBar4")
	_check("Pfeil der rechten Leiste: %s (Leiste 4 links daneben: %s)" % [states, q4.position], states == [1, 2, 0]
		and h.extra_bars_shown("QuickBar1") == 1 and is_equal_approx(q4.position.x + q4.size.x, q1.position.x))
	h.dlg("QuickBar1").send("Btn_QBVExtra")
	h.dlg("QuickBar1").send("Btn_QBVExtra")
	q1.position = from
	h.dlg("QuickBar0").send("Btn_QBVExtra")
	await _frames(2)
	var q0 = h.dlg("QuickBar0")
	var q2 = h.dlg("QuickBar2")
	_check("Pfeil der unteren Leiste: Leiste 2 mittig darüber (%s)" % q2.position, q2.visible
		and is_equal_approx(q2.position.y + q2.size.y, q0.position.y) and h.dlg("QuickBar2").item("Lab_20").text == "")
	h.dlg("QuickBar0").send("Btn_QBVExtra")
	h.dlg("QuickBar0").send("Btn_QBVExtra")
	# Schloss: ein belegter Platz lässt sich nicht herausziehen und nimmt nichts auf, ein leerer schon
	var full = -1
	var empty = -1
	for i in 10:
		if h.skill_at("bar0", i) != 0 and full < 0:
			full = i
		elif h.skill_at("bar0", i) == 0 and empty < 0:
			empty = i
	var sid = int(h.skill_list()[0]) if not h.skill_list().is_empty() else 0
	var data = {"skill": sid, "from": "skill", "idx": 0}
	h.dlg("QuickBar0").item("Chk_Lock").button_pressed = true
	var locked = h.bars_locked()
	var drag_locked = h._skill_drag(Vector2.ZERO, "bar0", full) if full >= 0 else null
	var drop_full = h._skill_can_drop(Vector2.ZERO, data, "bar0", full) if full >= 0 else false
	var drop_empty = h._skill_can_drop(Vector2.ZERO, data, "bar0", empty) if empty >= 0 else true
	h.dlg("QuickBar0").item("Chk_Lock").button_pressed = false
	var drag_free = h._skill_drag(Vector2.ZERO, "bar0", full) if full >= 0 else {}
	h._drag_shortcut = Vector2i(-1, -1)
	_check("Schloss: gesperrt %s, Ziehen %s / frei %s, auf belegt %s, auf leer %s (Platz %d / %d)" % [locked,
		drag_locked != null, drag_free != null, drop_full, drop_empty, full, empty], locked and full >= 0
		and drag_locked == null and drag_free != null and not drop_full and drop_empty and not h.bars_locked())
	# Hand über einem Link der Verfolgung
	h._trace_label.meta_hover_started.emit("npc:1")
	w._update_cursor()
	var cur = w.login.get("cursor")
	var hand = cur.kind if cur != null else -1
	h._trace_label.meta_hover_ended.emit("npc:1")
	w._update_cursor()
	_check("Hand über einem Link (%d), danach wieder normal (%d)" % [hand, cur.kind if cur != null else -1],
		cur != null and hand == LoginScreen.GameCursor.HAND and cur.kind == LoginScreen.GameCursor.NORMAL)

# GUI-Fahrplan G11: die offene Karte des eigenen Gebiets wechselt mit der Figur in ein anderes Gebiet (CDlgMidMap bHost);
# hat der Spieler selbst geblättert ("Heraus"), bleibt sie stehen. Ohne await: world_screen.gd setzt im nächsten Bild die echte
# Position zurück
func _midmap_follow(h, p: Vector3) -> void:
	var home = h.midmap_zone
	var other = Vector2.INF
	var other_top = -1
	for z in h._zones:
		var c: Vector2 = (h._zones[z]["rect"] as Rect2).get_center()
		var zs = h.zones_at(c.x, c.y)
		if not zs.is_empty() and int(zs[0]) != home:
			other = c
			other_top = int(zs[0])
			break
	if other_top < 0:
		_check("Gebietskarte folgt: kein zweites Gebiet auf der Map", false)
		return
	h.update_minimap(Vector3(other.x, p.y, other.y), 0.0, [])
	var moved = h.midmap_zone
	var follow = h.midmap_follow
	h.update_minimap(p, 0.0, [])
	var back = h.midmap_zone
	h._on_midmap_command("Btn_ReturnUp")
	var away = h.midmap_zone if not h.midmap_world else -2
	h.update_minimap(Vector3(other.x, p.y, other.y), 0.0, [])
	var stays = (h.midmap_zone if not h.midmap_world else -2) == away and not h.midmap_follow
	h.update_minimap(p, 0.0, [])
	h._on_midmap_command("Btn_Return")
	_check("Gebietskarte folgt der Figur: %d -> %d (erwartet %d, folgt %s) -> zurück %d; nach Heraus (%d) bleibt sie %s; Zurück %d" % [
		home, moved, other_top, follow, back, away, stays, h.midmap_zone], moved == other_top and follow and back == home and stays
		and h.midmap_zone == home and h.midmap_follow)

# GUI-Fahrplan G5 / G10: Reiter "UI" (Win_SettingVideo) an der Stelle von "Grafik und Audio", Oberflächengröße wirkt sofort
# (Maßstab = min(Breite / 1024, Höhe / 768) * Größe), Verwerfen stellt sie zurück; Ausrüstungsvergleich als Häkchen
func _ui_settings(w) -> void:
	var h = w.hud
	var room: Vector2 = h.get_viewport().get_visible_rect().size
	var base = minf(room.x / 1024.0, room.y / 768.0)
	var scale0 = h.aui.ui_scale()
	h.open_settings()
	var sys = h.dlg(h.SETTINGS)
	var vid = h.dlg(h.SETTINGS_VIDEO)
	if sys == null or vid == null:
		_check("Reiter UI: Win_SettingVideo geladen", false)
		return
	var at = sys.position
	_press(sys, "Btn_Video")
	await _frames(1)
	var switched = vid.visible and not sys.visible and vid.position == at and h.settings_open()
	var greyed = not vid.item("Slider_Camera").editable and (vid.item("Chk_Hide") as BaseButton).disabled
	var slider: Range = vid.item("Slider_UiScale")
	slider.value = (120 - h.UI_SCALE_MIN) / h.UI_SCALE_STEP
	await _frames(1)
	var scale120 = h.aui.ui_scale()
	var label = vid.get_text("Lab_UiScaleValue")
	(vid.item("Chk_EquipCompare") as BaseButton).button_pressed = false
	var cmp_off = not h.equip_compare
	_press(vid, "Btn_Exit")
	await _frames(1)
	_check("Reiter UI: an derselben Stelle %s, übrige Felder grau %s; Oberflächengröße 120 %% -> Maßstab %.3f -> %.3f ('%s'), Vergleich aus %s; Verwerfen -> %.3f, Vergleich an %s" % [
		switched, greyed, scale0, scale120, label, cmp_off, h.aui.ui_scale(), h.equip_compare], switched and greyed
		and is_equal_approx(scale0, base * h.ui_scale_percent() / 100.0) and is_equal_approx(scale120, base * 1.2) and label.contains("120")
		and cmp_off and is_equal_approx(h.aui.ui_scale(), scale0) and h.equip_compare and not h.settings_open())

# GUI-Fahrplan G6: Quest-Gegenstände (TASKMATTER_ESSENCE) in der Quest-Tasche, Reiter "Quest" zeigt sie (nur ansehen),
# "Normal" die Tasche; die Verfolgung zählt sie weiter
func _quest_bag(h) -> void:
	var task: Dictionary = h.inventory.get("task", {})
	var in_bag = h.inventory["bag"].values().filter(func(e): return str(h.items.info(int(e[0])).get("type", "")) == "TASKMATTER_ESSENCE")
	var in_task = task.values().all(func(e): return str(h.items.info(int(e[0])).get("type", "")) == "TASKMATTER_ESSENCE")
	h.open_window(h.INVENTORY)
	await _frames(1)
	var inv = h.dlg(h.INVENTORY)
	(inv.item("Rdo_TaskItem") as BaseButton).button_pressed = true # Radio: Befehl beim Umschalten (toggled)
	await _frames(1)
	var first = task.keys().min() if not task.is_empty() else -1
	var shown = int(inv.item("Item_%02d" % first).get_meta("item", 0)) if first >= 0 else 0
	var bag_num = inv.is_shown("Txt_BagNum")
	var drag = h._slot_drag(Vector2.ZERO, "bag", first) if first >= 0 else null
	(inv.item("Rdo_NormalItem") as BaseButton).button_pressed = true
	await _frames(1)
	var back = h.inv_tab == "bag" and inv.is_shown("Txt_BagNum")
	h.close_window(h.INVENTORY)
	_check("Quest-Tasche: %d Quest-Gegenstände dort (alle Quest-Art %s), in der Tasche %d; Reiter Quest zeigt %d an Platz %d, Belegung aus %s, nicht ziehbar %s; zurück zu Normal %s" % [
		task.size(), in_task, in_bag.size(), shown, first, not bag_num, drag == null, back], not task.is_empty() and in_task
		and in_bag.is_empty() and shown == int(task[first][0]) and not bag_num and drag == null and back)

# GUI-Fahrplan G8: Reiter filtern nach Kanal (Normal: Sagen und Quests, System: Quests und Meldungen), Win_ChatInfo2 oben zeigt
# Welt-Chat und Meldungen; PN mit /Name, Welt über Txt_Speakway; Größe am Griff Img_ZoomIn (unten bleibt bündig)
func _chat_channels(w, other) -> void:
	var h = w.hud
	var gast = str(w.remotes.values()[0].label.text).get_slice("\n", 0) if not w.remotes.is_empty() else ""
	h.add_system("Systemmeldung-Probe")
	h.add_info("Quest-Probe", h.CH_TASK)
	h.select_chat_tab(0)
	var normal = h.chat_view("ChatInfo")
	h.select_chat_tab(5)
	var system = h.chat_view("ChatInfo")
	var top = h.chat_view("ChatInfo2")
	var has = func(view: Array, t: String): return view.any(func(l): return l.contains(t))
	_check("Chat-Reiter: Normal mit Sagen %s / Quest %s / ohne Meldung %s; System mit Meldung %s / Quest %s / ohne Sagen %s; oben Meldung %s; ChatInfo2 sichtbar %s" % [
		has.call(normal, "Hallo zurück"), has.call(normal, "Quest-Probe"), not has.call(normal, "Systemmeldung-Probe"),
		has.call(system, "Systemmeldung-Probe"), has.call(system, "Quest-Probe"), not has.call(system, "Hallo zurück"),
		has.call(top, "Systemmeldung-Probe"), h.dlg("ChatInfo2") != null and h.dlg("ChatInfo2").visible],
		has.call(normal, "Hallo zurück") and has.call(normal, "Quest-Probe") and not has.call(normal, "Systemmeldung-Probe")
		and has.call(system, "Systemmeldung-Probe") and has.call(system, "Quest-Probe") and not has.call(system, "Hallo zurück")
		and has.call(top, "Systemmeldung-Probe") and h.dlg("ChatInfo2").visible)
	h.chat_lines = h.chat_lines.filter(func(l): return not l.contains("Systemmeldung-Probe")) # keine Fehlermeldung für spätere Prüfungen
	h.select_chat_tab(0)
	# PN an den Gast mit /Name, Welt-Chat über die Auswahl der Eingabe
	h._chat_edit.text = "/%s Flüster-Probe" % gast
	h._send_chat()
	var whisper = func(): return other_pushes.any(func(e): return e[0] == "chat" and e[1]["text"] == "Flüster-Probe" and int(e[1]["channel"]) == 4)
	var got_pn = await _until_ok(whisper, 3.0)
	await _until(func(): return h.chat_log.any(func(e): return int(e[0]) == h.CH_WHISPER and str(e[1]).contains("Flüster-Probe")), 3.0)
	var echo = h.chat_log.any(func(e): return int(e[0]) == h.CH_WHISPER and str(e[1]).contains(gast))
	var way: OptionButton = h.dlg("Chat").item("Txt_Speakway")
	way.select(5)
	h._chat_edit.text = "Welt-Probe"
	h._send_chat()
	way.select(0)
	var world = func(): return other_pushes.any(func(e): return e[0] == "chat" and e[1]["text"] == "Welt-Probe" and int(e[1]["channel"]) == 1)
	var got_world = await _until_ok(world, 3.0)
	await _until(func(): return has.call(h.chat_view("ChatInfo2"), "Welt-Probe"), 3.0)
	_check("PN an '%s': angekommen %s, eigene Zeile 'An ...' %s; Welt: angekommen %s, oben %s, nicht im Reiter Normal %s; Auswahl %s" % [gast,
		got_pn, echo, got_world, has.call(h.chat_view("ChatInfo2"), "Welt-Probe"), not has.call(h.chat_view("ChatInfo"), "Welt-Probe"),
		way.get_item_text(5)], gast != "" and got_pn and echo and got_world and has.call(h.chat_view("ChatInfo2"), "Welt-Probe")
		and not has.call(h.chat_view("ChatInfo"), "Welt-Probe") and way.item_count == 6)
	# Größe ziehen: unten bündig, ChatInfo2 darüber
	var info = h.dlg("ChatInfo")
	var top_dlg = h.dlg("ChatInfo2")
	var size0: Vector2 = info.size
	var bottom0 = info.position.y + info.size.y
	h._chat_set_size("ChatInfo", Vector2(500, 260))
	var grown = info.size
	var bottom1 = info.position.y + info.size.y
	var above = is_equal_approx(top_dlg.position.y + top_dlg.size.y, info.position.y)
	var txt_w = info.item("Txt_Content").size.x
	h._chat_set_size("ChatInfo", Vector2(2000, 10))
	var clamped = info.size
	h._chat_set_size("ChatInfo", size0)
	_check("Chat-Größe: %s -> %s (unten %.0f -> %.0f, Text %.0f breit, ChatInfo2 darüber %s), Grenzen %s, zurück %s" % [size0, grown,
		bottom0, bottom1, txt_w, above, clamped, info.size], grown == Vector2(500, 260) and is_equal_approx(bottom0, bottom1) and above
		and txt_w == 500.0 and clamped == Vector2(h.CHAT_MAX_W, h.CHAT_MIN.y) and info.size == size0.max(h.CHAT_MIN)) # XML 325 < 326

# GUI-Fahrplan G9: Klassenleisten nach den Effekten (eingespielt): Haltung Stufe 3, Qual 3 / Explosion 2, 12 Kugeln, Melodie,
# Noten; ohne Effekte wieder aus (der Schütze bliebe als Zwerg ab Stufe 5 an - die Testfigur ist ein Mensch)
func _class_bars(h) -> void:
	var keep: Array = h.my_buffs.duplicate()
	var learned: Dictionary = h.skill_state["skills"].duplicate()
	var now = Time.get_ticks_msec()
	h.skill_state["skills"][1777] = 1
	h.set_buffs([[197, 3, 0, 0, -1], [133, 3, now + 20000, 30000, -1], [134, 2, now + 20000, 30000, -1], [86, 12, 0, 0, -1],
		[803, 1, now + 6000, 10000, -1], [1131, 1, now + 15000, 30000, -1]])
	var war = h.dlg("Warrior")
	var ass = h.dlg("Assassin")
	var bul = h.dlg("Bullet")
	var mel = h.dlg("MusicBox2")
	var notes = h.dlg("MusicBox1")
	var shown = [war, ass, bul, mel, notes].map(func(d): return d != null and d.visible)
	var stance = war != null and war.is_shown("Buff_197_3") and not war.is_shown("Buff_197_1")
	var orbs = ass != null and ass.is_shown("Buff_133_3") and not ass.is_shown("Buff_133_4") and ass.is_shown("Buff_134_2")
	var bullets = bul != null and bul.is_shown("Bullet_12") and not bul.is_shown("Bullet_13") and h.class_bars.bullet_count() == 12
	var melody = mel != null and mel.is_shown("Img_1777") and mel.is_shown("Prgs_1131") and not mel.is_shown("Img_1779")
	var lock = h.dlg("CharHead").item("Chk_AutoLock")
	var under = war != null and war.position.y > h.dlg("CharHead").position.y + lock.position.y
	h.skill_state["skills"] = learned # ohne gelernte Melodie
	h.set_buffs([])
	var hidden = [war, ass, bul, mel, notes].map(func(d): return d != null and d.visible)
	h.set_buffs(keep)
	_check("Klassenleisten: sichtbar %s (Krieger, Assassine, Schütze, Melodie, Noten), Haltung Stufe 3 %s, Kugeln 3/2 %s, 12 Kugeln %s, Melodie %s, Krieger unter dem Kopf %s; ohne Effekte %s" % [
		shown, stance, orbs, bullets, melody, under, hidden], shown == [true, true, true, true, true] and stance and orbs and bullets
		and melody and under and hidden == [false, false, false, false, false])

# GUI-Fahrplan G4: eigenes Gesicht im Kopf (3D wie RenderHostDemo, Kamera aus PlayerDemoCamera.lua), Kopfbild eines Monsters / NPCs
# (file_icon) und Gesicht der eigenen Figur als Ziel (F1)
func _faces(w) -> void:
	var h = w.hud
	var prev = w.target_id # Lady Vestry (der Test danach wählt sie ein zweites Mal: erst das öffnet das Gespräch)
	var p = h.portrait
	var face = h.dlg("CharHead").item("Pic_HeadFrame").get_node_or_null("Gesicht")
	var own = (p != null and p.model != null and p.model.root != null and face != null and face.visible and face.texture != null
		and p.demo_pos(int(h.me["race"]), int(h.me["gender"])) != p.FALLBACK_POS)
	var pick = 0
	for want_npc in [false, true]: # erst ein Monster (ein NPC in Reichweite öffnet sein Fenster)
		for id in w.npcs:
			var i = w.npc_data.info(w.npcs[id].tid)
			if pick == 0 and str(i.get("icon", "")) != "" and str(i.get("name", "")) != "" and i.get("npc", false) == want_npc \
					and (want_npc or i.get("tab", false)) and w.npcs[id].global_position.distance_to(w.player.global_position) < 80.0:
				pick = id
	var icon_ok = false
	if pick != 0:
		w.select_target(pick)
		await _until(func(): return h.target_id == pick, 3.0)
		icon_ok = h.target_head_texture() != null
	w.select_target(w.my_id)
	await _until(func(): return h.target_id == w.my_id, 3.0)
	var tp = h.target_portrait
	var self_face = tp != null and tp.model != null and tp.kind == 2
	w.select_target(prev)
	await _until(func(): return h.target_id == prev, 2.0)
	if h.npc_open():
		h.close_npc()
	await _frames(2)
	_check("Gesichter: eigenes im Kopf %s, Kopfbild des Ziels %d %s, eigene Figur als Ziel %s" % [own, pick, icon_ok, self_face],
		own and pick != 0 and icon_ok and self_face)

func _skill_chain(w) -> void:
	var h = w.hud
	var me = w.my_id
	w.stop_attack()
	var r = await w.session.debug_skill(SECOND, 1)
	await _until(func(): return w.skill_info.has(str(SECOND)) and h.skill_state["skills"].has(SECOND), 3.0)
	_seen(h, [SECOND])
	var boar = _nearest(w, BOAR)
	if r["code"] != Proto.Code.OK or boar == null:
		_check("破魔斩 gelernt (%s), Wildschwein für die Kette" % str(r["code"]), false)
		return
	await _until(func(): return h.cool_fraction(122) == 0.0 and h.mana_ok(122) and h.mana_ok(SECOND), 20.0)
	var bid: int = boar.id
	w.select_target(bid)
	await _until(func(): return w.target_id == bid, 3.0)
	await w.session.debug_state(269, bid, 15000) # unverwundbar: Treffer ohne Schaden (hit immune)
	var log = [] # [ms, Art, Fertigkeit]: Normalangriff-Treffer und Ende eigener Fertigkeiten
	var watch = func(what, d):
		if what == "hit" and int(d.get("src", 0)) == me and not d.has("buff"):
			log.append([Time.get_ticks_msec(), "hit", int(d.get("skill", 0))])
		elif what == "skill_end" and int(d.get("src", 0)) == me:
			log.append([Time.get_ticks_msec(), "end", int(d.get("id", 0))])
	ls.session.net.pushed.connect(watch)
	var hits = func(from: int, to: int): return log.filter(func(e): return e[1] == "hit" and e[2] == 0 and e[0] >= from and e[0] <= to)
	# 1. Normalangriff: der erste Schlag kommt erst nach dem Ausholen
	w.attack_target(bid)
	await _until(func(): return w.attacking == bid, 60.0)
	var t0 = Time.get_ticks_msec()
	await _until(func(): return not hits.call(t0, 1 << 62).is_empty(), 6.0)
	var first = hits.call(t0, 1 << 62)
	var wind = (int(first[0][0]) - t0) / 1000.0 if not first.is_empty() else -1.0
	_check("Normalangriff holt aus: erster Schlag %.2f s nach dem Beginn (Original 0,7 s)" % wind, wind >= 0.6 and wind < 3.0)
	# 2. Hieb im Angriff beendet ihn; 破魔斩 während Hieb gedrückt -> vorgemerkt
	await _until(func(): return h.mana_ok(122) and h.mana_ok(SECOND), 10.0)
	w.use_skill(122)
	await _until(func(): return int(w.casting.get("id", 0)) == 122 and w.casting.has("end"), 5.0)
	var ended = w.attacking == 0
	w.use_skill(SECOND)
	var queued = w.next_skill
	await _until(func(): return log.any(func(e): return e[1] == "end" and e[2] == 122), 5.0)
	var t_end = Time.get_ticks_msec()
	for e in log:
		if e[1] == "end" and e[2] == 122:
			t_end = int(e[0])
	await _until(func(): return int(w.casting.get("id", 0)) == SECOND and w.casting.has("end"), 5.0)
	var t_seen = Time.get_ticks_msec()
	# Beginn = Antwort des Servers auf das Zaubern (world_screen.gd _casts start), nicht wann der Test es im Bild bemerkt: unter
	# GL hält das erste Zeichnen der GFX einer neu gelernten Fertigkeit ein Bild lang an (Shader, siehe _warm_late) - das ist
	# kein Fehler der Verkettung und steht als "Test sah es" daneben
	var t_next = int(w._casts.get(me, {}).get("start", t_seen)) if int(w._casts.get(me, {}).get("skill", 0)) == SECOND else t_seen
	var between = hits.call(t_end, t_next)
	_check("Hieb im Angriff beendet ihn (%s), 破魔斩 vorgemerkt (%d), beginnt %.2f s nach Hiebs Ende (Test sah es nach %.2f s), Normalangriff dazwischen %d; GL: %d GFX nach dem Laden vorgezeichnet" % [
		str(ended), queued, (t_next - t_end) / 1000.0, (t_seen - t_end) / 1000.0, between.size(), w.late_warmed], ended and queued == SECOND and int(w.casting.get("id", 0)) == SECOND
		and t_next - t_end < 500 and between.is_empty())
	await _shot("19b_skill_chain")
	# 3. danach Normalangriff (autoattack 0), wieder erst nach dem Ausholen - lebt das Wildschwein noch
	await _until(func(): return log.any(func(e): return e[1] == "end" and e[2] == SECOND), 5.0)
	var t_end2 = Time.get_ticks_msec()
	for e in log:
		if e[1] == "end" and e[2] == SECOND:
			t_end2 = int(e[0])
	var alive = is_instance_valid(boar) and not boar.dead
	if alive:
		await _until(func(): return not hits.call(t_end2, 1 << 62).is_empty() or not is_instance_valid(boar) or boar.dead, 4.0)
	var after = hits.call(t_end2, 1 << 62)
	var wind2 = (int(after[0][0]) - t_end2) / 1000.0 if not after.is_empty() else -1.0
	_check("nach 破魔斩 greift die Figur wieder an (%s), erster Schlag %.2f s nach dem Ende%s" % [str(w.attacking == bid), wind2,
		"" if alive else " (Wildschwein tot)"], alive and w.attacking == bid and wind2 >= 0.6 and wind2 < 3.0)
	ls.session.net.pushed.disconnect(watch)
	w.stop_attack()
	await _until(func(): return not w.buffs.has(bid), 16.0) # Unverwundbar vorbei (die Meldung buffs käme sonst später dazwischen)

# Anzeige der Statuseffekte (F4) mit Meldungen wie vom Server: Mentaler Fokus (64, Stärkung, 2 min) und 3 x
# Verteidigung reduziert (646, Schwächung, 15 s) an der eigenen Figur, Brennen (583, Sichtbar-Index 8) am gewählten
# Wildschwein
func _buff_display(w, mob) -> void:
	var h = w.hud
	var me = w.my_id
	var d = h.dlg(h.BUFF)
	var bd = w.buff_data
	if d == null or bd == null or not is_instance_valid(mob):
		_check("Win_Buff und Effekt-Daten da", false)
		return
	var mid: int = mob.id
	w.select_target(mid)
	await _until(func(): return w.target_id == mid and h.target_shown(), 3.0)
	w._on_pushed("buffs", {"id": me, "list": [[64, 1, 120000, 120000, -1], [646, 3, 15000, 15000, -1]]})
	w._on_pushed("buffs", {"id": mid, "list": [[583, 1, 5000, 5000, 8]]})
	await _frames(3)
	var b1: TextureRect = d.item("Img_Buff1")
	var b10: TextureRect = d.item("Img_Buff10")
	var stack = (b10.get_node("Stack") as Label).text
	_check("Win_Buff: Mentaler Fokus auf Platz 1 (%s), 3 x Verteidigung reduziert in der Schwächungs-Reihe auf Platz 10 (%s, Stapel %s), lang: %s" % [
		d.get_text("Txt_Time1"), d.get_text("Txt_Time10"), stack, d.get_text("Txt_Buff_Long")], b1.visible and b1.texture != null
		and b1.texture == bd.icon(64) and d.get_text("Txt_Time1") == "2 m" and b10.visible and b10.texture == bd.icon(646)
		and d.get_text("Txt_Time10") == "15 s" and stack == "3" and d.get_text("Txt_Buff_Long") == "0"
		and d.is_shown("Img_Debuff_Back_Sign_2") and not d.item("Img_Buff2").visible and d.is_shown("Img_Buff0"))
	var red = (d.item("Txt_Time10") as Label).get_theme_color("font_color")
	var normal = (d.item("Txt_Time1") as Label).get_theme_color("font_color")
	_check("Restzeit unter 30 s rot (%s), sonst in der Farbe des Dialogs (%s)" % [red, normal], red == Color(1, 0, 0) and normal != red)
	var td = h.dlg(h.TARGETS["monster"])
	var deb: TextureRect = td.item("debuff_1") if td != null else null
	var st: TextureRect = td.item("st_1") if td != null else null
	_check("Ziel-Fenster: Brennen in debuff_1 (%s), st_1 leer" % (str(deb.size) if deb != null else "-"), deb != null and st != null
		and deb.texture != null and deb.texture == bd.icon(583) and deb.size == Vector2(22, 22) and st.texture == null)
	b10.mouse_entered.emit()
	var tip = h.tooltip_text()
	b10.mouse_exited.emit()
	deb.mouse_entered.emit()
	var tip2 = h.tooltip_text()
	deb.mouse_exited.emit()
	var left = h.texts()["buff_left"].replace("%s", "")
	_check("Tooltips mit Text und Restzeit: '%s' / '%s'" % [tip.replace("\n", " | "), tip2.replace("\n", " | ")], tip.contains(bd.title(646))
		and tip.contains(left) and tip2.contains(bd.title(583)) and tip2.contains(left) and bd.title(583) != "")
	var nodes: Dictionary = w._buff_gfx.get(mid, {}).get("nodes", {})
	var fire = nodes.get(8)
	_check("Flammen-GFX (Sichtbar-Index 8, %s) am Wildschwein (%s)" % [str(bd.gfx(0, 0, 8)), ("Griff" if typeof(fire) == TYPE_INT else fire.get_class()) if fire != null else "-"],
		w.attack_fx.attached(fire) and (typeof(fire) == TYPE_INT or (mob.is_ancestor_of(fire) and fire.get_child_count() > 0)))
	await _shot("21_buffs")
	w._on_pushed("buffs", {"id": me, "list": []})
	w._on_pushed("buffs", {"id": mid, "list": []})
	await _frames(2)
	_check("leere Listen: Win_Buff und Ziel-Fenster ohne Effekte, GFX weg", not b1.visible and not b10.visible and deb.texture == null
		and not w._buff_gfx.has(mid) and not w.attack_fx.attached(fire))
	w.select_target(0)

# Kontrolle (F5) im Client mit einer Meldung seal wie vom Server: betäubt (root, silent, melee, idle)
func _seal_display(w, mob) -> void:
	var h = w.hud
	var p = w.player
	var all = {"root": true, "silent": true, "melee": true, "idle": true, "diet": false, "disarm": false, "invincible": false}
	w._on_pushed("seal", all)
	await _physics(3)
	var from = p.global_position
	_key(KEY_W, true)
	await create_timer(0.5).timeout
	_key(KEY_W, false)
	await _physics(3)
	var moved = Vector2(p.global_position.x - from.x, p.global_position.z - from.z).length()
	var lines = h.chat_lines.size()
	_key(KEY_2, true)
	_key(KEY_2, false)
	await _until(func(): return h.chat_lines.size() > lines, 2.0)
	var skill_msg = h.chat_lines[-1] if h.chat_lines.size() > lines else "-"
	var cool = h.skill_control("bar0", 1).get_node_or_null("Cool")
	await _frames(2)
	var dim = cool != null and cool._dim
	lines = h.chat_lines.size()
	if is_instance_valid(mob):
		w.attack_target(mob.id)
	await _until(func(): return h.chat_lines.size() > lines, 2.0)
	var attack_msg = h.chat_lines[-1] if h.chat_lines.size() > lines else "-"
	_check("betäubt: W bewegt nicht (%.2f m), Taste 2 -> '%s', Hieb-Symbol dunkel (%s), Angriff -> '%s'" % [moved, skill_msg, str(dim), attack_msg],
		p.rooted and moved < 0.05 and skill_msg.contains(Proto.text(Proto.Code.SKILL_SEALED, ls.language)) and dim
		and attack_msg.contains(Proto.text(Proto.Code.ATTACK_SEALED, ls.language)) and w.attacking == 0)
	for i in 2:
		if not h.chat_lines.is_empty() and (h.chat_lines[-1].contains(Proto.text(Proto.Code.SKILL_SEALED, ls.language))
				or h.chat_lines[-1].contains(Proto.text(Proto.Code.ATTACK_SEALED, ls.language))):
			h.chat_lines.pop_back() # erwartete Meldungen (die Quests prüfen später: keine Fehlermeldung im Chat)
	var none = {}
	for k in all:
		none[k] = false
	w._on_pushed("seal", none)
	await _physics(2)
	from = p.global_position
	_key(KEY_W, true)
	await create_timer(0.4).timeout
	_key(KEY_W, false)
	await _physics(3)
	await _frames(2)
	moved = Vector2(p.global_position.x - from.x, p.global_position.z - from.z).length()
	_check("wieder frei: W läuft (%.2f m), Hieb-Symbol hell" % moved, not p.rooted and moved > 0.5 and cool != null and not cool._dim)

# Startfertigkeiten (F6) im Client: Ansturm-Bewegung (Meldung skill_move wie vom Server) und das echte Stadtportal
func _start_skills(w) -> void:
	var h = w.hud
	var p = w.player
	var me = w.my_id
	var from = p.global_position
	var to = from + Vector3(4.0, 0.0, 0.0)
	w._on_pushed("skill_move", {"id": me, "pos": [to.x, to.y, to.z], "time": 400})
	await create_timer(0.2).timeout
	var mid_way = Vector2(p.global_position.x - from.x, p.global_position.z - from.z).length()
	await create_timer(0.5).timeout
	var left = Vector2(p.global_position.x - to.x, p.global_position.z - to.z).length()
	_check("Ansturm (skill_move): die Figur gleitet in 0,4 s 4 m weit (nach 0,2 s %.1f m, am Ende %.2f m daneben)" % [mid_way, left],
		mid_way > 0.5 and mid_way < 3.9 and left < 0.3)
	await _physics(5)
	# kombinierte Aktionen (.ecm CombineActName -> BaseActName): jede eigene Fertigkeit hat ihre Aktion am Modell
	var acts = []
	var missing = []
	for k in w.skill_info:
		var a = str(w.skill_info[k].get("act", ""))
		if a != "":
			acts.append(w._weapon_act(a))
			if not p.anim.has_animation(acts[-1]):
				missing.append(acts[-1])
	_check("Aktionen aller eigenen Fertigkeiten gebaut (%s)" % ", ".join(acts), not acts.is_empty() and missing.is_empty())
	# Stadtpunkte auf ganze Meter gerundet (Werwolf s31 0,5 m unter dem Gelände): place setzt auf den Boden
	var ground = p.global_position
	var snapped = p.on_floor(ground - Vector3(0, 0.5, 0))
	_check("Aufsetzen: Punkt 0,5 m unter dem Boden -> %.2f m (Boden %.2f m)" % [snapped.y, ground.y], absf(snapped.y - ground.y) < 0.1)
	# Rückkehrstadt im Stadtportal-Text (GameApi.GetHostTownName, Gebiet am Stadtpunkt aus precinct.clt)
	var desc = Hud_plain(w.skill_data.bbcode(w.skill_data.desc(120, 1)))
	var town_name = str(w.skill_data.host_town)
	_check("Stadtportal-Text nennt die Rückkehrstadt '%s' (Stadtpunkte %s)" % [town_name, str(w.towns)],
		town_name != "" and desc.contains(town_name) and not desc.contains("nil") and w.towns.has(Vector3(-151.0, 102.0, 42.0)))
	var name = Hud_plain(w.skill_data.skill_name(120))
	var n0 = h.chat_lines.size()
	var corrections = _corrections
	w.use_skill(120)
	await _until(func(): return w.casting.has("end"), 3.0)
	await _frames(3)
	var bar = str(h.dlg(h.PROGRESS).get_text("Txt_info")) if h.progress_shown() else ""
	var act = str(p.anim.current_animation)
	var loop = p.anim.has_animation(act) and p.anim.get_animation(act).loop_mode != Animation.LOOP_NONE
	var events = p.model.get_meta("action_events", {}).get(act, []).map(func(e): return str(e["files"][0]).get_file())
	await create_timer(5.0).timeout
	# Knoten oder Griffe des Effekt-Managers (回城循环.gfx läuft seit S3c nativ: Blitze)
	var fx_mid = w.attack_fx._event_nodes.get(p.get_instance_id(), []).filter(func(n): return _event_live(w, n, false)).size()
	await _until(func(): return w.casting.is_empty(), 13.0)
	await _physics(5)
	var fx_after = w.attack_fx._event_nodes.get(p.get_instance_id(), []).filter(func(n): return _event_live(w, n, true)).size()
	var town = Vector3(-151.0, 102.0, 42.0)
	var dist = Vector2(p.global_position.x - town.x, p.global_position.z - town.z).length()
	_corrections = corrections # das Portal versetzt per pos_correct (erwartet)
	_check("Stadtportal: Balken '%s', Aktion %s (Schleife %s), danach am Stadtpunkt (%.1f m)" % [bar, act, str(loop), dist],
		bar.contains(name) and act.begins_with("回城") and loop and dist < 1.5 and h.chat_lines.size() == n0)
	_check("Stadtportal-GFX: %s, nach 5 s noch %d laufend, am Ende %d" % [str(events), fx_mid, fx_after],
		events.has("回城循环.gfx") and fx_mid > 0 and fx_after == 0)
	await _shot("22_portal")

# Aktions-Ereignis läuft noch: Knoten (gültig, ohne ending: nicht zum Löschen vorgemerkt) oder Griff des Effekt-Managers
# (ohne ending: blendet nicht aus)
func _event_live(w, n, ending: bool) -> bool:
	if typeof(n) == TYPE_INT:
		var fx = w.attack_fx.fx
		return fx != null and fx.alive(n) and not (ending and fx.is_fading(n))
	return is_instance_valid(n) and not (ending and n.is_queued_for_deletion())

# Treffer sichtbar: Leben im Ziel-Fenster gesunken (bzw. verfehlt); zählt nebenbei die meisten schwebenden Zahlen
func _hit_shown(w, seen: Array, bar, first_hit: Dictionary) -> bool:
	seen[0] = maxi(int(seen[0]), w.bubbles.active())
	return bar == null or bar.value < 100.0 or first_hit.get("miss", false) or _one_shot(first_hit)

# Video-Fahrplan V6: schwebende Zahlen als Bilder der Spieldaten (Farbe nach Quelle, KritTreffer davor, an der eigenen Figur rot
# mit Minus, fremder Schaden ohne Zahl, EXP über dem Kopf), Ablauf (Sprung / Ausblenden); Monster-Name nur ausgewählt oder unter
# dem Mauszeiger, roter Lebensbalken nur ausgewählt
func _head_info(w, mob) -> void:
	var B = load("res://game/client/bubble_text.gd")
	w.select_target(0)
	await _frames(3)
	var hidden = not mob.label.visible
	var me = w.my_id
	var res = []
	for d in [{"src": me, "dst": mob.id, "dmg": 123}, {"src": me, "dst": mob.id, "dmg": 4567, "crit": true, "skill": 177},
			{"src": mob.id, "dst": me, "dmg": 55, "crit": true}, {"src": me, "dst": mob.id, "dmg": 0, "miss": true}]:
		w._damage_bubble(d, w._node_of(int(d["dst"])))
		res.append(w.bubbles.last.duplicate(true))
	var n0 = w.bubbles.made
	w._damage_bubble({"src": 999999, "dst": mob.id, "dmg": 77}, mob) # fremder Schaden
	var foreign = w.bubbles.made - n0
	w._on_pushed("kill", {"id": 0, "tid": 0, "exp": 6, "bind": 0})
	var xp = w.bubbles.last.duplicate(true)
	var files = res.map(func(r): return r.get("parts", []).map(func(p): return "%s:%d" % [p[0], p[1]]))
	_check("V6 Zahlen: Normalangriff %s, Fertigkeit-Krit %s, an mir %s, verfehlt %s, fremd %d, EXP %s" % [str(files[0]), str(files[1]),
		str(files[2]), str(files[3]), foreign, str(xp.get("parts", []))],
		str(files[0]) == str(["damage_white.tga:1", "damage_white.tga:2", "damage_white.tga:3"])
		and str(files[1]) == str(["expose_yellow.tga:-1", "exposepoint_yellow.tga:4", "exposepoint_yellow.tga:5", "exposepoint_yellow.tga:6", "exposepoint_yellow.tga:7"])
		and str(files[2]) == str(["expose_red.tga:-1", "exposepoint_red.tga:10", "exposepoint_red.tga:5", "exposepoint_red.tga:5"])
		and str(files[3]) == str(["miss_white.tga:-1"]) and foreign == 0
		and str(xp.get("parts", [])) == str([["exp_skyblue.tga", -1], ["exppoint_skyblue.tga", 6]]))
	var peak = B.state(B.KINDS[B.CRIT], 0.224)
	var rest = B.state(B.KINDS[B.CRIT], 0.5)
	var fade = B.state(B.KINDS[B.DAMAGE], 1.28)
	_check("V6 Ablauf: Krit-Spitze Größe %.2f, danach %.2f, Ausblenden bei 1,28 s Alpha %.2f" % [peak[0], rest[0], fade[1]],
		absf(peak[0] - 3.0) < 0.01 and absf(rest[0] - 0.8) < 0.01 and absf(fade[1] - 0.5) < 0.01)
	# Mauszeiger über dem Monster: Name als Hinweis, kein Balken (Kamera hinter der Figur auf das Monster, schräg vorbei an ihr)
	var p = w.player
	var keep = [p.cam_yaw.rotation.y, p.cam_pitch.rotation.x, p.arm.spring_length]
	var hovered = 0
	var hover_ok = false
	var hover_info = ""
	# schräg vorbei an der Figur; steht ein anderes Monster davor (sie laufen umher), aus einem anderen Winkel
	for off in [-0.6, 0.6, -1.0]:
		var dd = mob.global_position - p.global_position
		p.cam_yaw.rotation.y = atan2(dd.x, dd.z) + PI + off
		p.cam_pitch.rotation.x = -0.4
		p.arm.spring_length = 5.0
		await _frames(3)
		var cam: Camera3D = w.player.camera
		var mid_pt = mob.global_position + Vector3(0, mob.height * 0.5, 0)
		var sp = cam.unproject_position(mid_pt)
		w.player.hover_screen = Vector2(root.get_visible_rect().size.x - sp.x, sp.y) # gespiegeltes Bild
		await _frames(3)
		hovered = w.hover_id
		hover_ok = hovered == mob.id and mob.label.visible and w.bubbles.bar.is_empty()
		hover_info = "Monster %d, getroffen %d, Name %s, Balken %s" % [mob.id, hovered, str(mob.label.visible), str(not w.bubbles.bar.is_empty())]
		if hovered == mob.id:
			break
		w.player.hover_screen = Vector2(-1, -1)
		await _frames(2)
	w.player.hover_screen = Vector2(-1, -1)
	await _frames(2)
	var hover_gone = not mob.label.visible
	p.cam_yaw.rotation.y = keep[0]
	p.cam_pitch.rotation.x = keep[1]
	p.arm.spring_length = keep[2]
	w.select_target(mob.id)
	await _until(func(): return w.target_id == mob.id, 3.0)
	await _frames(3)
	var shown = mob.label.visible
	var bar = w.bubbles.bar.duplicate()
	var bar_ok = not bar.is_empty() and (bar["pos"] as Vector3).distance_to(mob.global_position) < mob.height + 1.0 \
		and float(bar["frac"]) > 0.0 and float(bar["frac"]) <= 1.0
	w.select_target(0)
	await _frames(3)
	_check("V6 Monster-Name: ohne Auswahl verborgen %s, unter dem Mauszeiger %s (%s), danach weg %s, ausgewählt %s mit Balken %s (%s), abgewählt verborgen %s" % [
		str(hidden), str(hover_ok), hover_info, str(hover_gone), str(shown), str(bar_ok), str(bar.get("frac", "-")),
		str(not mob.label.visible)], hidden and hover_ok and hover_gone and shown and bar_ok and not mob.label.visible
		and w.bubbles.bar.is_empty())

# Der erste Schlag hat das Wildschwein gleich getötet (Krit: 426 Leben): kein sinkender Balken, das Modell kann schon weg sein
static func _one_shot(first_hit: Dictionary) -> bool:
	return first_hit.has("hp") and int(first_hit["hp"]) <= 0

# K-Fenster mit Reitern (F8) und C-Abschnitt Meisterschaft / Widerstand
const TAB_X_EXPECTED = [19.0, 92.0, 165.0, 238.0, 311.0, 384.0]

func _skill_window(w) -> void:
	var h = w.hud
	var t = h.texts()
	h.close_window(h.SKILLS)
	h.skill_tab = "class"
	h.open_window(h.SKILLS)
	await _frames(3)
	var d = h.dlg(h.SKILLS)
	var radios = ["Rdo_Produce", "Rdo_MainInitiative", "Rdo_Race", "Rdo_SkillScience", "Rdo_Tree", "Rdo_Belief"]
	var labels = radios.map(func(n): return str(d.get_text(n)))
	var want = ["basic", "class", "race", "jobs", "talent", "soul"].map(func(k): return str(t["tab_" + k]))
	var xs = radios.map(func(n): return d.item(n).position.x if d.item(n) != null else -1.0)
	var ordered = xs == TAB_X_EXPECTED
	var lists = h.tab_skills("class")
	var all_class = lists[0] + lists[1]
	var shown = []
	var unknown_lv = ""
	for i in h._view_slots:
		if d.item("Name_%d" % (i + 1)).visible:
			shown.append(h.skill_at("skill", i))
			if not h.skill_state["skills"].has(h.skill_at("skill", i)) and unknown_lv == "":
				unknown_lv = d.get_text("Lv_%d" % (i + 1))
	_check("K: Reiter %s an %s, Klasse: %d Fertigkeiten (%d gezeigt), noch nicht gelernt: '%s'" % [str(labels), str(xs),
		all_class.size(), shown.size(), unknown_lv], labels == want and ordered and d.visible and all_class.size() >= 13
		and shown.size() == all_class.size() and shown.has(122) and unknown_lv == t["skill_from"] % 10
		and d.item("Lv_%d" % (shown.find(124) + 1)).get_theme_color("font_color") == h.SKILL_NEED_COLOR) # noch nicht gelernt: rot
	# Fertigkeiten nur aus Büchern der EXP-Schriftrollen (catalog Buch): grau mit "Buch", Tooltip mit dem Hinweis
	var books = all_class.filter(func(x): return int(h.catalog.get(x, {}).get("tome", 0)) > 0 and not h.skill_state["skills"].has(x))
	var bi = h._view_ids.find(books[0]) if not books.is_empty() else -1
	var book_lv = d.get_text("Lv_%d" % (bi + 1)) if bi >= 0 else "-"
	var sym = h.skill_control("skill", bi).get_node_or_null("Symbol") if bi >= 0 else null
	var book_tip = ""
	if bi >= 0:
		h._on_skill_hover("skill", bi)
		book_tip = h.tooltip_text()
		h.hide_tooltip()
	var book_hint = Hud_plain(t["skill_tome_hint"] % int(h.catalog.get(books[0] if bi >= 0 else 0, {}).get("tome", 0)))
	_check("K: Buch-Fertigkeiten %s, erste '%s' grau (%s), kein Plus, Tooltip-Hinweis '%s' (%s)" % [str(books), book_lv,
		str(sym.modulate if sym != null else "-"), book_hint, str(book_tip.contains(book_hint))], books.size() >= 2 and book_lv == t["skill_tome"]
		and sym != null and sym.modulate.r < 0.5 and not d.is_shown("Btn_%d" % (bi + 1)) and book_tip.contains(book_hint))
	if shots != "": # Bild: ans Ende der Liste (die Buch-Fertigkeiten), dann zurück
		h._scroll_view(10000.0)
		await _shot("24c_book_skills")
		h._scroll_view(-10000.0)
	(d.item("Rdo_Race") as BaseButton).button_pressed = true # der kopierte Reiter schaltet selbst um
	await _frames(2)
	var race_ids = h._view_ids.filter(func(x): return int(x) != 0)
	var lv_bless = d.get_text("Lv_%d" % (h._view_ids.find(2497) + 1)) if h._view_ids.has(2497) else "-"
	var lv_prayer = d.get_text("Lv_%d" % (h._view_ids.find(1958) + 1)) if h._view_ids.has(1958) else "-"
	var prayer_known = h.skill_state["skills"].has(1958)
	_check("Reiter Rasse: %s - Segen der Menschen zuerst ('%s', erst ab Stufe 10), Gebet ('%s'), dann Stadtportal (Z1)" % [str(race_ids), lv_bless, lv_prayer],
		h.skill_tab == "race" and race_ids.slice(0, 2) == [2497, 1958] and race_ids.has(120) and not race_ids.has(122)
		and lv_bless == t["skill_quest"] and lv_prayer == (t["skill_lv"] % 1 if prayer_known else t["skill_quest"]))
	# B7: Plus-Knöpfe rund (20 x 20 wie das Bild, nicht vom Leerzeichen-Text in die Höhe gezogen)
	h.select_tab("class")
	await _frames(2)
	var sub = d.item("Sub_Skill")
	var plus = sub.find_child("Btn_1", true, false) if sub != null else null
	var plus_size = plus.size if plus != null else Vector2.ZERO
	d.position = Vector2(37, 41) # verschoben: Grundlagen muss dort erscheinen, nicht in der Mitte (B7)
	var moved_to = d.position
	h.select_tab("basic")
	await _frames(2)
	var b = h.dlg(h.BASE_SKILLS)
	var icon = b.item("Cmd_01").get_node_or_null("Symbol") if b != null and b.item("Cmd_01") != null else null
	_check("Reiter Grundlagen: '%s' mit Symbol %s, Win_Skill aus, an der Stelle des Klassen-Reiters %s (%s), Plus-Knopf %s" % [
		b.get_text("Txt_01") if b != null else "-", str(icon != null and icon.texture != null), str(b.position if b != null else "-"),
		str(moved_to), str(plus_size)], b != null and b.visible and not d.visible and b.get_text("Txt_01") == t["basic_attack"]
		and icon != null and icon.texture != null and b.position.is_equal_approx(moved_to) and plus_size.is_equal_approx(Vector2(20, 20)))
	# B5: Normalangriff (Befehl CMD_NORMALATTACK, ID -3) aus den Grundlagen auf die Leiste ziehen, Symbol dort, Taste 0 löst ihn aus
	var drag = h._basic_drag(Vector2.ZERO, 0)
	var can = drag != null and h._skill_can_drop(Vector2.ZERO, drag, "bar0", 9)
	if can:
		h._skill_drop(Vector2.ZERO, drag, "bar0", 9)
	await _until(func(): return h.skill_at("bar0", 9) == -3, 3.0)
	var bar_icon = h.skill_control("bar0", 9).get_node_or_null("Symbol") if h.skill_control("bar0", 9) != null else null
	var no_target_before = h.chat_lines.size()
	_key(KEY_0, true)
	_key(KEY_0, false)
	await _frames(2)
	var said = h.chat_lines.slice(no_target_before)
	var started = w.attacking != 0 # mit gewähltem Monster greift die Taste an, sonst "kein Ziel"
	_check("Normalangriff auf der Leiste: ziehbar %s, Platz 10 = %d, Symbol %s, Taste 0 -> Angriff %s / %s" % [str(can), h.skill_at("bar0", 9),
		str(bar_icon != null and bar_icon.texture != null), str(started), str(said)], can and h.skill_at("bar0", 9) == -3 and bar_icon != null
		and bar_icon.texture != null and (started or said.any(func(l): return str(l).contains(Proto.text(Proto.Code.NO_TARGET, ls.language)))))
	if started:
		w.stop_attack()
	while h.chat_lines.size() > no_target_before: # erwartete Meldung "kein Ziel", keine Fehlermeldung der Quests
		h.chat_lines.pop_back()
	h.shortcut_requested.emit(0, 9, 0)
	await _until(func(): return h.skill_at("bar0", 9) == 0, 3.0)
	# B5: ohne Waffe nur Fertigkeiten mit handfree_usable (Hieb 122: nein) - Symbol abgedunkelt, Meldung des Originals
	var unarmed = not h.armed()
	var hieb_blocked = h.needs_weapon(122)
	_check("ohne Waffe %s: Hieb gesperrt %s, Stadtportal frei %s" % [str(unarmed), str(hieb_blocked), str(not h.needs_weapon(120))],
		hieb_blocked == unarmed and not h.needs_weapon(120))
	h.select_tab("talent")
	await _frames(2)
	var hint = h.dlg(h.TALENT_HINT)
	var talent_text = hint.get_text("Lab_Explain") if hint != null else "-"
	var talent_ok = hint != null and hint.visible and talent_text.contains("20") and h.skill_tab == "basic"
	hint.send("Btn_Close")
	h.select_tab("soul")
	await _frames(2)
	var soul_text = hint.get_text("Lab_Explain")
	_check("Talent / Seele unter der Stufe: '%s' / '%s', Reiter bleibt %s" % [talent_text, soul_text, h.skill_tab],
		talent_ok and hint.visible and soul_text.contains("60") and h.skill_tab == "basic")
	await _shot("24_skills")
	h.close_window(h.SKILLS)
	await _frames(1)
	var closed = not h.window_open(h.SKILLS) and not hint.visible
	h.open_window(h.CHARACTER)
	await _frames(2)
	var c = h.dlg(h.CHARACTER)
	var cd = h.dlg(h.CHARACTER_DETAIL)
	var at = c.position
	(c.item("Rdo_Reputation") as BaseButton).button_pressed = true
	await _frames(2)
	var page = cd != null and cd.visible and not c.visible and cd.position == at and h.window_open(h.CHARACTER) \
		and (cd.item("Rdo_Reputation") as BaseButton).button_pressed
	# Grundwerte wie der Server (stats.gd: Klasse, Stufe, mas_res_modify) - Krieger: physisch und Wind > 0, Feuer 0, PvE 0
	var a: Dictionary = h.stats.get("attr", {})
	var mas = range(8).map(func(i): return cd.get_text("Txt_Mas%02d" % i) if cd != null else "-")
	var res = range(8).map(func(i): return cd.get_text("Txt_Res%02d" % i) if cd != null else "-")
	var want_mas = (a.get("mas", []) as Array).map(func(x): return str(int(x)))
	var want_res = (a.get("res", []) as Array).map(func(x): return str(int(x)))
	await _shot("25_character_detail")
	(cd.item("Rdo_Title") as BaseButton).button_pressed = true
	await _frames(2)
	var back = c.visible and not cd.visible and c.position == at
	_check("C: Rdo_Reputation -> Win_CharacterDetail an derselben Stelle %s, Meisterschaft %s, Widerstand %s (Server %s / %s), zurück %s; K geschlossen %s" % [
		str(page), str(mas), str(res), str(want_mas), str(want_res), str(back), str(closed)], page and back and closed and mas == want_mas
		and res == want_res and int(mas[0]) > 0 and int(mas[4]) > 0 and mas[3] == "0" and mas[7] == "0" and res[7] == "0")
	h.close_window(h.CHARACTER)

# Neu gelernte (Testbefehl) gleich weglegen, wie Ziehen aus "Neue Fertigkeiten": sonst öffnet sich das Fenster
func _seen(h, ids: Array) -> void:
	h.skills_seen(ids)
	h.skills_seen_requested.emit(ids)

# Passive Fertigkeiten und Schalter (F7) im Client; Lernen per Testbefehl (der Testserver erlaubt debug_commands)
func _passive_switch(w) -> void:
	var h = w.hud
	var r = await w.session.debug_skill(131, 2) # Krieger: Stärken (passiv, Leben +2 %)
	await _until(func(): return w.skill_info.has("131") and h.skill_state["skills"].has(131), 3.0)
	_seen(h, [131])
	var listed = h.skill_list().has(131)
	var drop = h._skill_can_drop(Vector2.ZERO, {"skill": 131, "from": "skill", "idx": 0}, "bar0", 9)
	var lines = h.chat_lines.size()
	w.use_skill(131)
	await _frames(2)
	var said = h.chat_lines[-1] if h.chat_lines.size() > lines else "-"
	if h.chat_lines.size() > lines:
		h.chat_lines.remove_at(h.chat_lines.size() - 1) # gewollte Meldung: zählt nicht für "keine Fehlermeldung im Chat"
	_check("Passiv 131: im K-Fenster %s, auf eine Leiste %s, einsetzen: %s" % [str(listed), str(drop), said],
		r["code"] == Proto.Code.OK and w.skill_info["131"].get("passive", false) and listed and not drop
		and said.contains(Proto.text(Proto.Code.SKILL_PASSIVE, ls.language)))
	r = await w.session.debug_skill(2093, 1) # Schalter Wirkungstreffer-Zeit (Schütze; Effekte ohne Klassen-Grenze)
	await _until(func(): return w.skill_info.has("2093") and h.skill_state["skills"].has(2093), 3.0)
	_seen(h, [2093])
	h.shortcut_requested.emit(0, 9, 2093)
	await _until(func(): return h.skill_at("bar0", 9) == 2093, 3.0)
	var cool = h.skill_control("bar0", 9).get_node_or_null("Cool")
	w.use_skill(2093)
	await _until(func(): return h.switched.has(2093), 3.0)
	await _frames(3)
	var framed = cool != null and cool._on
	var buffs_on = w.buffs.get(w.my_id, []).map(func(x): return int(x[0]))
	await _until(func(): return w.casting.is_empty(), 3.0)
	w.use_skill(2093) # erneut: aus (auch in der Abklingzeit)
	await _until(func(): return not h.switched.has(2093), 3.0)
	await _frames(3)
	_check("Schalter 2093: an mit Rahmen %s (Effekte %s), erneut eingesetzt aus (Rahmen %s, Abklingzeit %.0f %%)" % [str(framed),
		str(buffs_on), str(cool._on if cool != null else null), h.cool_fraction(2093) * 100.0],
		r["code"] == Proto.Code.OK and framed and buffs_on.has(88) and not h.switched.has(2093) and cool != null and not cool._on)
	h.shortcut_requested.emit(0, 9, 0)
	await _shot("23_switch")
	await _sneak(w)
	await _shape(w)

# Verwandlung (Video-Fahrplan V9): Werwolf-Verwandlung (4215, Effekt 2881 changeShape 44132) -> look shape; die Figur bekommt
# das Modell der Gestalt (CHANGE_SHAPE_ESSENCE: 狼人男变身.ecm) mit ihren kombinierten Aktionen (add_actions) und spielt sie,
# die eigene Gestalt bleibt versteckt; nach 15 s wieder die eigene mit demselben Modell
func _shape(w) -> void:
	var r = await w.session.debug_skill(4215, 1)
	await _until(func(): return w.skill_info.has("4215"), 3.0)
	_seen(w.hud, [4215])
	await _until(func(): return w.casting.is_empty(), 5.0)
	var human = w.player.model
	w.use_skill(4215)
	await _until(func(): return int(w.player.shape_id) != 0, 8.0)
	await create_timer(2.5).timeout # länger als ein Durchlauf: die Bewegungen der Gestalt wiederholen sich
	var shape = int(w.player.shape_id)
	var wolf = w.player.model
	var ecm = str(wolf.get_meta("ecm_path", "")) if wolf != null else ""
	var act = str(w.player.anim.current_animation) if w.player.anim != null else ""
	var hidden = is_instance_valid(human) and not human.visible
	await _until(func(): return int(w.player.shape_id) == 0, 20.0)
	await _frames(3)
	var back = w.player.model == human and human.visible and not is_instance_valid(wolf)
	_check("V9 Werwolf-Verwandlung (4215): Gestalt %d, Modell %s, Aktion %s, eigene versteckt %s; nach 15 s zurück mit demselben Modell %s" % [
		shape, ecm.get_file(), act, str(hidden), str(back)],
		r["code"] == Proto.Code.OK and shape == 44132 and ecm.ends_with("狼人男变身.ecm") and act != "" and hidden and back)

# Tarnung (Video-Fahrplan V9): Pirschender Schatten (182) setzt look sneak; die eigene Figur blendet in 2 s auf halb
# durchsichtig (Tarn-Varianten der Figur-Shader, sneak_alpha 0,5 - auch unter GL; je Netz zuerst ein Tiefen-Durchgang
# SNEAK_DEPTH mit kleinerer render_priority, die Farbe als next_pass), dazu der Schleier 2551 (genState 4006, GFX light 1
# 减速.gfx an der Figur); der Assassine hält die Waffen in der Hand, auch außerhalb des Kampfes; erneut eingesetzt wieder
# deckend mit den alten Materialien, Schleier weg, Waffen am Ruheplatz
func _sneak(w) -> void:
	var r = await w.session.debug_skill(182, 1)
	await _until(func(): return w.skill_info.has("182"), 3.0)
	_seen(w.hud, [182]) # nicht unter "Neue Fertigkeiten" (Prüfung nach dem Wiedereintritt)
	await _until(func(): return not w.player.fighting and w.casting.is_empty(), 10.0)
	var was_thief = w.player.thief
	w.player.thief = true # die Testfigur ist Krieger: wie ein Assassine (Waffen bleiben getarnt in der Hand)
	w.use_skill(182)
	await _until(func(): return w.player.sneak.on, 6.0)
	await create_timer(2.4).timeout
	var model = w.player.model
	var mats: Array = model.get_meta(SneakFade.META, []) if model != null else []
	var alphas = {}
	var depth_ok = 0
	for e in mats:
		alphas[snappedf(float((e[3] as ShaderMaterial).get_shader_parameter("sneak_alpha")), 0.01)] = true
		var dep = e[4] as ShaderMaterial if e.size() > 4 else null
		if dep != null and dep.next_pass == e[3] and "SNEAK_DEPTH" in dep.shader.code and dep.render_priority < (e[3] as Material).render_priority:
			depth_ok += 1
	var ids = func(): return w.buffs.get(w.my_id, []).map(func(b): return int(b[0]))
	var veil = ids.call().has(2551)
	var veil_gfx = w._buff_gfx.get(w.my_id, {}).get("nodes", {}).has(1)
	var hands = func() -> Array: # [in der Hand, Waffen]
		var n = [0, 0]
		var sk = model.get_node_or_null("Skeleton3D") if model != null else null
		for a in sk.get_children() if sk != null else []:
			if a is BoneAttachment3D and a.has_meta("hand_bone") and str(a.get_meta("rest_bone", "")) != "":
				n[1] += 1
				if a.bone_name == str(a.get_meta("hand_bone")):
					n[0] += 1
		return n
	await _until(func(): return not w.player.fighting, 8.0) # nach dem Zaubern 6 s "im Kampf": danach steckten die Waffen weg
	var held = hands.call()
	var fighting = w.player.fighting
	var cur = w.player.sneak.cur
	await _until(func(): return w.casting.is_empty(), 3.0)
	w.use_skill(182) # Schalter aus
	await _until(func(): return not w.player.sneak.on, 6.0)
	await create_timer(2.4).timeout
	var back = model != null and not model.has_meta(SneakFade.META) and w.player.sneak.cur == 0.0
	var veil_gone = not ids.call().has(2551)
	var held_after = hands.call()
	w.player.thief = was_thief
	_check("V9 Tarnung (182): an %s, Durchsichtigkeit %.2f, %d Figur-Materialien getauscht (sneak_alpha %s, mit Tiefen-Durchgang %d), Schleier 2551 %s mit GFX %s, Waffen in der Hand %d / %d (im Kampf %s); aus: deckend mit alten Materialien %s (an %s, Rest %s), Schleier weg %s, Waffen in der Hand %d / %d" % [
		str(r["code"] == Proto.Code.OK), cur, mats.size(), str(alphas.keys()), depth_ok, str(veil), str(veil_gfx), held[0], held[1], str(fighting),
		str(back), str(w.player.sneak.on), str(w.player.sneak.cur), str(veil_gone), held_after[0], held_after[1]],
		r["code"] == Proto.Code.OK and absf(cur - 0.5) < 0.01 and mats.size() >= 3 and alphas.keys() == [0.5] and depth_ok == mats.size()
		and veil and veil_gfx and back and veil_gone and held[1] > 0 and held[0] == held[1] and not fighting
		and (held_after[0] == 0 or w.player.fighting))

# Gebet (Z2) im Laufen: kein Zauberbalken, keine Aktion, die Figur läuft weiter; Mana +25 %, Effekt 1113 mit dem GFX
# light 16 (免疫控制技.gfx: der blaue Kreis an den Füßen)
func _gone_or_dead(ref: WeakRef) -> bool:
	var n = ref.get_ref()
	return n == null or n.dead

func _prayer(w) -> void:
	await _stale_cast_hit(w)
	var h = w.hud
	var r = await w.session.debug_skill(1958, 1)
	await _until(func(): return w.skill_info.has("1958") and h.skill_state["skills"].has(1958), 3.0)
	_seen(h, [1958])
	await w.session.debug_state(1102, 0, 1000, [100000]) # Mana leeren
	await _until(func(): return int(h.stats.get("mp", -1)) == 0, 3.0)
	await _until(func(): return w.casting.is_empty(), 3.0)
	var p = w.player
	# auf einer Autoroute (Wegfindung, ohne Hindernis-Stau) zu einem bekannten NPC laufen, der entfernteste zuerst; kommt
	# die Figur von hier aus nicht los (Route ohne Fortschritt), das nächste Ziel
	var goals = []
	for tid in [VESTRY, ADAM, JOHNNY]:
		var wh: Array = w.quest_data.npc_pos.get(tid, [])
		if wh.size() == 2 and int(wh[0]) == int(w.info.get("world", 0)):
			goals.append([(wh[1] as Vector3).distance_to(p.global_position), wh[1], tid])
	goals.sort_custom(func(a, b): return a[0] > b[0])
	var far = 0.0
	var tries = []
	for g in goals:
		w.route_to(g[1], "Gebet-Test")
		var chat_n = w.hud.chat_lines.size()
		var follows = await _until_ok(func(): return p.following(), 5.0)
		var start = p.global_position
		var moves = await _until_ok(func(): return start.distance_to(p.global_position) > 1.0, 3.0)
		var keys = [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT].filter(func(k): return Input.is_physical_key_pressed(k))
		var said = w.hud.chat_lines.slice(chat_n).map(func(l): return Hud_plain(l))
		tries.append("%d: %.0f m, Weg %s, läuft %s%s" % [g[2], g[0], str(follows), str(moves), "" if moves else
			" [gewurzelt %s, Tasten %s, tot %s, Zauber %s, Boden %s, bei %s, Chat %s]" % [str(p.rooted), str(keys), str(p.dead),
			str(w.casting), str(p.is_on_floor()), str(p.global_position.snapped(Vector3.ONE * 0.1)), str(said)]])
		if moves:
			far = g[0]
			break
		w.cancel_route()
		await _frames(2)
	# erst zaubern, wenn die Figur sicher unterwegs ist (3 m oder hinter dem 2. Wegpunkt) - früher blieb sie am Wiederbelebungspunkt
	# von s9 unter dem Balken einer Bude hängen (Kollision höher als im Original, B2; behoben 22.11.)
	# und nur, wenn sie gerade wirklich läuft: an der Seitenwand derselben Bude stand sie schon bei Wegpunkt 2 still (23.11., die
	# Wegekarte kennt die dünne Wand nicht) - der Ausweichschritt kommt erst nach ROUTE_STUCK_TIME (1,2 s), darum bis 6 s warten
	var go_from = p.global_position
	var t_go = Time.get_ticks_msec() + 6000
	var recent: Array = []
	while Time.get_ticks_msec() < t_go:
		await process_frame
		recent.append(p.global_position)
		if recent.size() > 10:
			recent.pop_front()
		if not p.following():
			break
		var moving = recent.size() >= 10 and Vector2(recent[-1].x - recent[0].x, recent[-1].z - recent[0].z).length() > 0.3
		if moving and (p.path_index >= 2 or Vector2(p.global_position.x - go_from.x, p.global_position.z - go_from.z).length() >= 3.0):
			break
	var from = p.global_position
	w.use_skill(1958)
	await _frames(3)
	var bar = h.progress_shown()
	var act = str(p.anim.current_animation) if p.anim != null else "-"
	# 0,6 s beobachten: Sprünge (pos_correct des Servers), Stillstand (Diagnose für den alten Wackler)
	var t_end = Time.get_ticks_msec() + 600
	var last_pos = p.global_position
	var jump = 0.0
	var still_frames = 0
	var frames_n = 0
	while Time.get_ticks_msec() < t_end:
		await process_frame
		var step = Vector2(p.global_position.x - last_pos.x, p.global_position.z - last_pos.z).length()
		jump = maxf(jump, step)
		if step < 0.001:
			still_frames += 1
		frames_n += 1
		last_pos = p.global_position
	var hits = []
	for k in p.get_slide_collision_count():
		var col = p.get_slide_collision(k).get_collider()
		var nm = (str(col.name) + " (" + col.get_class() + ")") if col != null else "-"
		if not nm in hits:
			hits.append(nm)
	var diag = "Zustand %s, Tempo %.2f, verwurzelt %s, Weg %s (Punkt %d / %d), Ziel %s, Zaubern %s, Einmal '%s', größter Schritt %.2f m, still %d von %d Bildern, stößt an %s, bei %s" % [
		str(p.state), Vector2(p.velocity.x, p.velocity.z).length(), str(p.rooted), str(p.following()), int(p.path_index), p.path.size(),
		str(p.target != null), str(w.casting.keys()), str(p._once), jump, still_frames, frames_n, str(hits), str(p.global_position.snapped(Vector3.ONE * 0.1))]
	var moved = Vector2(p.global_position.x - from.x, p.global_position.z - from.z).length()
	var still_target = w.routing()
	var mine = w.buffs.get(w.my_id, []).filter(func(x): return int(x[0]) == 1113)
	var gfx = w._buff_gfx.get(w.my_id, {}).get("nodes", {}).has(16)
	var mp = int(h.stats.get("mp", 0))
	var max_mp = int(h.stats.get("max_mp", 1))
	w.cancel_route()
	_check("Gebet im Laufen (Autoroute, %.0f m; %s): %s, Zauberbalken %s, Aktion '%s', weitergelaufen %.1f m (Route bleibt %s), Effekt 1113 %s, GFX 16 %s, Mana 0 -> %d / %d%s" % [
		far, " / ".join(tries), Proto.text(r["code"]), str(bar), act, moved, str(still_target), str(not mine.is_empty()), str(gfx), mp, max_mp,
		(" (Ausweichschritte %d)" % w.escapes) if moved > 1.0 else " [" + diag + ", Ausweichschritte %d, Wandsperren %d]" % [w.escapes, w.blocked_contacts]],
		r["code"] == Proto.Code.OK and not bar and not act.begins_with("祈祷") and moved > 1.0 and still_target and not mine.is_empty() and gfx
		and mp >= int(max_mp * 0.25))
	# P3: das GFX des Statuseffekts (16) lag schon beim Betreten im Speicher
	var c: Dictionary = w.info["char"]
	var g16: Array = w.buff_data.gfx(int(c["race"]), int(c["class"]), 16) if w.buff_data != null else []
	var g16_late = _late_loads(w, [str(g16[0])] if not g16.is_empty() else [])
	# (Knoten-Szene geladen oder nativ vorbereitet - 免疫控制技.gfx läuft seit G7 nativ)
	_check("Gebet ohne Nachladen: GFX des Statuseffekts %s vorab geladen (nachgeladen %s)" % [str(g16[0]).get_file() if not g16.is_empty() else "-",
		str(g16_late)], not g16.is_empty() and (w.attack_fx._gfx.has(str(g16[0])) or w.attack_fx._native.get(str(g16[0]), false))
		and g16_late.is_empty())
	await _shot("24_prayer")

# Z5: Geschenk-Knopf öffnet Shylias Markt auf "Erhalten"; Reiter mit den Texten des Spiels; "Gratis EXP": Orangener Cocktail
# (12784) annehmbar, Gelber (12785, Stufe 20) gesperrt, Essenz-Anzahl; Knopf tauscht (Cocktail in der Tasche, eine Essenz
# weniger); Rechtsklick auf den Cocktail: Leiste "Trinken", danach EXP im Chat
func _market(w) -> void:
	var h = w.hud
	var count = func(id: int) -> int:
		var n = 0
		for pos in h.inventory["bag"]:
			if int(h.inventory["bag"][pos][0]) == id:
				n += int(h.inventory["bag"][pos][1])
		return n
	var ess0 = count.call(h.ESSENCE)
	h.dlg("WinMain3").send("Btn_Gift_Lua")
	await _frames(3)
	var d = h.dlg(h.LVUP)
	var tabs = h.LVUP_TABS.map(func(n): return d.get_text("Rdo_1_%d" % n) if d != null else "")
	_check("Geschenk-Knopf öffnet Shylias Markt auf 'Erhalten' (Reiter %s, %d Einträge, Essenzen %d)" % [str(tabs),
		h._lvup_entries.size(), ess0], h.lvup_open() and h.lvup_tab == h.LVUP_OPEN_TAB and tabs.all(func(x): return str(x) != "")
		and not h._lvup_entries.is_empty() and ess0 >= 1 and h.dlg("WinMain3").is_shown("Btn_Gift_Lua"))
	d.send("Rdo_1_3")
	await _frames(2)
	var ids = h._lvup_entries.map(func(e): return int(e.get("taskid", 0)))
	var orange = ids.find(12784) + 1
	var yellow = ids.find(12785) + 1
	var warn = d.get_text("Warning")
	_check("Reiter 3 ('%s'): Quests %s, Orangener Cocktail '%s' annehmbar, Gelber gesperrt (Stufe 20), Anzeige '%s'" % [
		d.get_text("Rdo_1_3"), str(ids), d.get_text("Name_%d" % orange) if orange > 0 else "-", warn], orange > 0 and yellow > 0
		and d.is_shown("Name_%d" % orange) and (d.item("Btn_%d" % orange) as BaseButton).disabled == false
		and (d.item("Btn_%d" % yellow) as BaseButton).disabled and warn.ends_with(str(ess0)))
	await _shot("25_market")
	d.send("Btn_%d" % orange)
	await _until(func(): return count.call(9056) == 1, 5.0)
	_check("Tausch: Cocktail in der Tasche (%d), Essenzen %d -> %d, Anzeige '%s'" % [count.call(9056), ess0, count.call(h.ESSENCE),
		d.get_text("Warning")], count.call(9056) == 1 and count.call(h.ESSENCE) == ess0 - 1 and d.get_text("Warning").ends_with(str(ess0 - 1)))
	d.send("Btn_Close")
	var pos = -1
	for p in h.inventory["bag"]:
		if int(h.inventory["bag"][p][0]) == 9056:
			pos = p
	var exp_lines = h.chat_lines.size()
	_right_click(h._slot_control("bag", pos)) # Rechtsklick in der Tasche (echter Weg über hud._on_slot_input)
	await _until(func(): return h.progress_shown(), 3.0)
	var desc = str(w.using.get("desc", ""))
	var bar = h.progress_shown()
	await _until(func(): return count.call(9056) == 0 and not h.progress_shown(), 6.0)
	var gained = h.chat_lines.slice(exp_lines).filter(func(l): return l.contains("EXP"))
	_check("Rechtsklick: Leiste '%s' (%s), danach Cocktail weg, Chat %s" % [desc, str(bar), str(gained.map(func(l): return Hud_plain(l)))],
		bar and desc != "" and not h.progress_shown() and count.call(9056) == 0 and not gained.is_empty() and not h.lvup_open())
	await _items(w)

# Effekt-Vorrat (fx_store.gd, 07.12.): seit dem Programmstart im Hintergrund geladen, beim ersten Betreten fertig (der
# Ladebildschirm wartet darauf); er hält Texturen, Modelle und Klänge, keine Knoten-Szenen (R1, 22.12.); GFX fremder Klassen
# sind beim ersten Abspielen in wenigen ms bereit - alle Dateien kommen aus dem Vorrat
func _fx_store(ls_node) -> void:
	var store = ls_node.fx_store
	var w = ls_node.world
	if store == null or w == null or w.attack_fx == null:
		_check("Effekt-Vorrat vorhanden", false)
		return
	var c: Dictionary = store.counts
	if store.mode == "aus": # ohne Fenster / OpenGL: kein Vorrat (Platzhalter-Renderer nicht thread-sicher), alles wie bisher
		_check("Effekt-Vorrat ohne Fenster bzw. mit OpenGL aus (%s), fertig, leer, an den Angriffs-Effekten" % DisplayServer.get_name(),
			store.done and store.scenes.is_empty() and store.assets.is_empty() and w.attack_fx.store == store and not store.threads_ok())
		return
	var list: Array = JSON.parse_string(FileAccess.get_file_as_string(store.LIST))["gfx"]
	var fresh = list.filter(func(g): return not w.attack_fx._native.has(g) and not w.attack_fx.fx.is_prepared(g) and not FwGfxRef.has_ecm(w.attack_fx.fx, g))
	fresh = fresh.slice(-40) # seltene: von Klassen, die hier niemand spielt
	var built0 = w.attack_fx.built
	var worst = 0.0
	var sum = 0.0
	var ok = 0
	for g in fresh:
		var t0 = Time.get_ticks_usec()
		ok += int(w.attack_fx.native(g))
		var took = (Time.get_ticks_usec() - t0) / 1000.0
		worst = maxf(worst, took)
		sum += took
	_check("Effekt-Vorrat beim Betreten fertig: %d GFX, %d Texturen, %d Modelle, %d Klänge in %d ms, %d Knoten-Szenen (VRAM %d MB, Grenze %d; nicht umgewandelt %d, Fehler %d); %d GFX fremder Klassen: nativ bereit %d, im Mittel %.1f ms, höchstens %.1f ms" % [
		int(c["gfx"]), int(c["textures"]), int(c["models"]), int(c["sounds"]), store.ms, store.scenes.size(), store.vram_mb, store.BUDGET_MB,
		int(c["missing"]), int(c["failed"]), fresh.size(), ok, sum / maxi(1, fresh.size()), worst],
		store.done and int(c["gfx"]) == list.size() and int(c["textures"]) > 500 and int(c["models"]) > 0 and int(c["failed"]) == 0
		and store.scenes.is_empty() and fresh.size() == 40 and ok == 40 and sum / 40.0 < 10.0 and w.attack_fx.built == built0
		and w.attack_fx.store == store)

# Gratis-Tränke (custom_items.gd FREE_POTIONS, 07.12.): im Reiter "Erhalten" ein Lebens- und ein Manatrank nach der Stufe der
# Figur ("Gratis", Knopf frei); Knopf -> 100 Stück in der Tasche; Rechtsklick trinkt (ein Stück weg, keine Meldung), sofort
# nochmal -> "noch nicht wieder bereit" (Abklingzeit 10 s)
func _free_potions(w) -> void:
	var h = w.hud
	var count_of = func(id: int) -> int:
		var n = 0
		for p in h.inventory["bag"]:
			if int(h.inventory["bag"][p][0]) == id:
				n += int(h.inventory["bag"][p][1])
		return n
	var pos_of = func(id: int) -> int:
		for p in h.inventory["bag"]:
			if int(h.inventory["bag"][p][0]) == id:
				return p
		return -1
	h.open_lvup(CustomItems.FREE_POTION_TAB)
	await _frames(2)
	var d = h.dlg(h.LVUP)
	var level = int(h.stats.get("level", 1))
	var want = [CustomItems.potion_for("hp", level), CustomItems.potion_for("mp", level)]
	var got = h._lvup_entries.filter(func(e): return e.has("potion")).map(func(e): return int(e.get("custom", 0)))
	var idx = h._lvup_entries.map(func(e): return int(e.get("custom", 0))).find(want[0]) + 1
	var names = got.map(func(id): return d.get_text("Name_%d" % (h._lvup_entries.map(func(e): return int(e.get("custom", 0))).find(id) + 1)))
	await _shot("28_free_potions")
	_check("Erhalten: Gratis-Tränke %s %s für Stufe %d (erwartet %s), Knopf frei" % [str(got), str(names), level, str(want)],
		got == want and idx > 0 and names == want.map(func(id): return str(w.item_data.info(id)["name"]))
		and (d.item("Btn_%d" % idx) as BaseButton).disabled == false)
	if idx <= 0:
		return
	var n0 = count_of.call(want[0])
	d.send("Btn_%d" % idx)
	await _until(func(): return count_of.call(want[0]) == n0 + CustomItems.FREE_POTION_COUNT, 5.0)
	h.close_lvup()
	var n1 = count_of.call(want[0])
	_check("Knopf: %d Lebenstränke in der Tasche (vorher %d)" % [n1, n0], n1 == n0 + CustomItems.FREE_POTION_COUNT)
	if not h.window_open(h.INVENTORY):
		h.open_window(h.INVENTORY)
	var lines = h.chat_lines.size()
	_right_click(h._slot_control("bag", pos_of.call(want[0])))
	await _until(func(): return count_of.call(want[0]) == n1 - 1, 3.0)
	var n2 = count_of.call(want[0])
	_right_click(h._slot_control("bag", pos_of.call(want[0])))
	await _frames(20)
	var said = h.chat_lines.slice(lines).map(func(l): return Hud_plain(l))
	var cooling = Proto.text(Proto.Code.ITEM_COOLDOWN, w.login.language)
	_check("Rechtsklick trinkt (noch %d), gleich nochmal: %s" % [n2, str(said)], n2 == n1 - 1 and count_of.call(want[0]) == n2
		and said.any(func(l): return l.contains(cooling)))
	if h.window_open(h.INVENTORY):
		h.close_window(h.INVENTORY)

# Trank der Vollendung (eigener Gegenstand, game/common/custom_items.gd): im Reiter "Gratis EXP" von Shylias Markt als letzter
# Eintrag ("Gratis", Knopf frei); Knopf -> Trank in der Tasche (free_item), Tooltip mit Namen; Rechtsklick -> Leiste
# "Trinken", danach Stufe 80 im HUD und Aufstiegs-Meldung; danach die alte Stufe zurück (debug_char)
func _potion(w) -> void:
	var h = w.hud
	var potion = CustomItems.MAX_LEVEL_POTION
	var pos_of = func(id: int) -> int:
		for p in h.inventory["bag"]:
			if int(h.inventory["bag"][p][0]) == id:
				return p
		return -1
	var level0 = int(h.stats.get("level", 1))
	var money0 = int(h.stats.get("money", 0))
	var bind0 = int(h.stats.get("bind_money", 0))
	h.open_lvup(3)
	await _frames(2)
	var d = h.dlg(h.LVUP)
	var n = h._lvup_entries.map(func(e): return int(e.get("custom", 0))).find(potion) + 1
	var pname = CustomItems.text(potion, "name", w.login.language)
	_check("Gratis EXP: Trank der Vollendung als Eintrag %d ('%s', Preis '%s', Knopf frei)" % [n, d.get_text("Name_%d" % n) if n > 0 else "-",
		d.get_text("Price_%d" % n) if n > 0 else "-"], n > 0 and d.get_text("Name_%d" % n) == pname and d.is_shown("Name_%d" % n)
		and (d.item("Btn_%d" % n) as BaseButton).disabled == false and d.get_text("Price_%d" % n) == CustomItems.text(potion, "price", w.login.language))
	var customs = h._lvup_entries.map(func(e): return int(e.get("custom", 0))).filter(func(x): return x != 0)
	var names = customs.map(func(id): return d.get_text("Name_%d" % (h._lvup_entries.map(func(e): return int(e.get("custom", 0))).find(id) + 1)))
	_check("Gratis EXP: eigene Tränke %s %s (Vollendung, Überlieferung, Wissen)" % [str(customs), str(names)],
		customs == [potion, CustomItems.QUEST_SKILLS_POTION, CustomItems.TOME_SKILLS_POTION]
		and names == customs.map(func(id): return CustomItems.text(id, "name", w.login.language)))
	if n <= 0:
		return
	d.send("Btn_%d" % n)
	await _until(func(): return pos_of.call(potion) >= 0, 5.0)
	h.close_lvup()
	var pos = pos_of.call(potion)
	if not h.window_open(h.INVENTORY):
		h.open_window(h.INVENTORY)
	h._on_slot_hover("bag", pos)
	var tip: String = h.tooltip_text()
	h.hide_tooltip()
	_check("Trank in der Tasche (Platz %d), Tooltip '%s'" % [pos, tip.replace("\n", " | ")], pos >= 0 and tip.contains(pname))
	var lines = h.chat_lines.size()
	_right_click(h._slot_control("bag", pos))
	await _until(func(): return h.progress_shown(), 3.0)
	var bar = h.progress_shown()
	await _until(func(): return int(h.stats.get("level", 0)) == 80 and pos_of.call(potion) < 0 and not h.progress_shown(), 8.0)
	var said = h.chat_lines.slice(lines).map(func(l): return Hud_plain(l))
	_check("Rechtsklick: Leiste %s, danach Stufe %d, Trank weg, Chat %s" % [str(bar), int(h.stats.get("level", 0)), str(said)],
		bar and int(h.stats.get("level", 0)) == 80 and pos_of.call(potion) < 0 and said.any(func(l): return l.contains("80")))
	await _shot("27_potion")
	await w.session.debug_char(level0, money0, bind0)
	await _until(func(): return int(h.stats.get("level", 0)) == level0, 5.0)
	if h.window_open(h.INVENTORY):
		h.close_window(h.INVENTORY)

# Gegenstände (B1): Essenz-Tooltip, nicht zerstörbar, Rechtsklick ohne Wirkung; zweiter Cocktail aus dem Markt wird über
# Btn_Destroy + Klick zerstört (Meldungsfenster mit dem Namen, OK)
func _items(w) -> void:
	var h = w.hud
	var pos_of = func(id: int) -> int:
		for p in h.inventory["bag"]:
			if int(h.inventory["bag"][p][0]) == id:
				return p
		return -1
	var epos = pos_of.call(h.ESSENCE)
	if not h.window_open(h.INVENTORY):
		h.open_window(h.INVENTORY)
	h._on_slot_hover("bag", epos)
	var tip: String = h.tooltip_text()
	var ess_name = Hud_plain(w.item_data.info(h.ESSENCE)["name"])
	var ext = Hud_plain(w.item_data.desc.ext_desc(h.ESSENCE)) if w.item_data.desc != null else ""
	_check("Essenz-Tooltip: Name, Preis mit Münz-Symbol, Zusatztext (%s)" % tip.replace("\n", " | "), epos >= 0 and tip.contains(ess_name)
		and h._tooltip_text.text.count("[img") >= 2 and ext != "" and tip.contains(ext.replace("\\r", "\r").get_slice("\r", 0).strip_edges())) # Zeilen als "\\r" (item_ext_desc.txt)
	h.hide_tooltip()
	var n_ess = int(h.inventory["bag"].get(epos, [0, 0])[1])
	var lines = h.chat_lines.size()
	h.ask_destroy(epos) # wie Ziehen in die Welt / auf Btn_Destroy
	_right_click(h._slot_control("bag", epos))
	await _frames(10)
	var said = h.chat_lines.slice(lines).map(func(l): return Hud_plain(l))
	_check("Essenz nicht zerstörbar: Hinweis %s, kein Fenster, Rechtsklick ohne Wirkung (Anzahl %d)" % [str(said), n_ess],
		not h.aui.has_message_box() and not h.destroy_open() and said.any(func(l): return l.contains(h.texts()["cant_destroy"]))
		and int(h.inventory["bag"].get(epos, [0, 0])[1]) == n_ess and h.inventory["bag"].get(epos, [0])[0] == h.ESSENCE)
	# zweiter Cocktail aus dem Markt, dann zerstören
	h.open_lvup(3)
	await _frames(2)
	var ids = h._lvup_entries.map(func(e): return int(e.get("taskid", 0)))
	var orange = ids.find(12784) + 1
	if orange > 0:
		h.dlg(h.LVUP).send("Btn_%d" % orange)
	await _until(func(): return pos_of.call(9056) >= 0, 5.0)
	h.close_lvup()
	var cpos = pos_of.call(9056)
	var inv = h.dlg(h.INVENTORY)
	inv.send("Btn_Destroy")
	var mode = h.destroy_mode
	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	h._slot_control("bag", cpos).gui_input.emit(click)
	await _until(func(): return h.aui.has_message_box(), 3.0)
	var box = h.aui._top.get_child(h.aui._top.get_child_count() - 1) if h.aui.has_message_box() else null
	var text = Hud_plain(box.get_text("Txt_Message")) if box != null else ""
	var cname = Hud_plain(w.item_data.info(9056)["name"])
	await _shot("26_destroy")
	lines = h.chat_lines.size()
	if box != null:
		box.send("IDOK")
	await _until(func(): return pos_of.call(9056) < 0, 5.0)
	await _frames(5)
	said = h.chat_lines.slice(lines).map(func(l): return Hud_plain(l))
	_check("Btn_Destroy (Modus %s) + Klick: Frage '%s', OK -> Cocktail weg, Chat %s, Modus aus" % [mode, text, str(said)], cpos >= 0
		and mode and text.contains(cname) and not h.destroy_mode and pos_of.call(9056) < 0
		and said.any(func(l): return l.contains(cname)))
	# Fertigkeits-Gegenstand (B17): Blut des Werwolfgottes per Rechtsklick wirkt 4572 (Zauberbalken mit dem Namen), dann
	# Effekt 2886 an der eigenen Figur, das Blut bleibt (permenent)
	var grey_icon = _tomb_icon(w)
	var gave = await ls.session.debug_item(BLOOD, 1)
	await _until(func(): return pos_of.call(BLOOD) >= 0, 5.0)
	var bpos = pos_of.call(BLOOD)
	var bname = Hud_plain(w.item_data.info(BLOOD)["name"])
	_right_click(h._slot_control("bag", bpos))
	await _until(func(): return w.casting.has("end"), 3.0)
	var bar = str(w.casting.get("name", ""))
	var has_state = func(): return w.buffs.get(w.my_id, []).any(func(b): return int(b[0]) == BLOOD_STATE)
	await _until(func(): return w.casting.is_empty() and has_state.call(), 5.0)
	_check("Blut des Werwolfgottes (%s, Platz %d): Rechtsklick zaubert '%s', danach Effekt %d, Blut bleibt" % [
		Proto.text(gave["code"]), bpos, bar, BLOOD_STATE], gave["code"] == Proto.Code.OK and w.item_data.info(BLOOD).get("use", false)
		and bar == bname and has_state.call() and pos_of.call(BLOOD) == bpos)
	# B20: das Grab zeigt "Lauscht dem Ruf" grau, bis der Blut-Effekt da ist (need_buffs), dann gelb (wie CECNPCServer)
	var qd = w.quest_data
	var topic = qd.topic(qd.task(WOLF_CALL))
	var yellow_icon = _tomb_icon(w)
	_check("Grab des Werwolf-Gottes (Werwolf, 15358 läuft): ohne Blut-Effekt '%s' (graues !), mit '%s' (gelbes !)" % [grey_icon,
		yellow_icon], grey_icon != "" and grey_icon == str(qd.icons.get([qd.QBT_CAN_NOT_GET, topic], "-"))
		and yellow_icon == str(qd.icons.get([qd.QBT_CAN_GET, topic], "-")))
	await _dice_place(w, ls, pos_of)
	# Verfolgung einer "Quest erfüllen"-Quest (Methode 11): 15358 "Segen des Wolfs" verlinkt das Grab des Werwolf-Gottes
	# (vergibt 15396 "Lauscht dem Ruf"), solange 15396 nicht läuft
	var parts = w.quest_data.goal_parts(w.quest_data.task(WOLF_BLESSING))
	_check("15358 'Segen des Wolfs': Ziel %s führt zum Grab des Werwolf-Gottes (npc:%d)" % [str(parts), WOLF_TOMB],
		parts.size() == 1 and parts[0]["link"] == "npc:%d" % WOLF_TOMB and str(parts[0]["text"]).ends_with("0/1"))

# Quest-Würfel mit Ort (B22): die Giftige Bombe 14548 gilt nur in s9 in der Box um (80 | 83 | 103), halbe Kanten 10. Außerhalb
# nennt der Client per Rechtsklick die Richtung (DEST_* der Spieldaten, dazu der Abstand) und schickt nichts; die Richtung an
# einigen Stellen (Figur dafür kurz versetzt, ohne Bild dazwischen); in 50 m Nähe das Hinweis-Modell an der Mitte; der Samen
# 43953 (s31) meldet auf s9 "nicht auf dieser Karte"
func _dice_place(w, ls, pos_of: Callable) -> void:
	var h = w.hud
	var gave = await ls.session.debug_item(BOMB, 1)
	await _until(func(): return pos_of.call(BOMB) >= 0, 5.0)
	var bpos = pos_of.call(BOMB)
	var before = h.chat_lines.size()
	_right_click(h._slot_control("bag", bpos))
	await _frames(10)
	var said = h.chat_lines.slice(before).map(func(l): return Hud_plain(l))
	var dest = func(key): return str(h.game_text(key))
	var real_text = w.dice_place_text(w.item_data.info(BOMB))
	_check("Giftige Bombe (%s) per Rechtsklick außerhalb ihres Orts: Chat %s, kein Benutzen (%s), Bombe bleibt" % [
		Proto.text(gave["code"]), str(said), w.using.is_empty()], gave["code"] == Proto.Code.OK and real_text != ""
		and said.any(func(l): return l.contains(real_text.left(12))) and w.using.is_empty() and pos_of.call(BOMB) == bpos
		and not real_text.unicode_at(0) >= 0x3000)
	var info = w.item_data.info(BOMB)
	var keep: Vector3 = w.player.global_position
	var at = func(v: Vector3) -> String:
		w.player.global_position = v
		var t = w.dice_place_text(info)
		w.player.global_position = keep
		return t
	var north = at.call(Vector3(80, 83, 60))
	var ne = at.call(Vector3(30, 83, 50))
	var sw = at.call(Vector3(130, 83, 150))
	var down = at.call(Vector3(80, 120, 103))
	var inside = at.call(Vector3(80, 83, 103))
	var hint = w._dice_hint.get("node")
	w._update_dice_hint()
	var d = Vector2(keep.x - 80.0, keep.z - 103.0).length()
	var other = w.dice_place_text(w.item_data.info(SEED))
	_check("Richtungen: Norden '%s', Nordosten '%s', Südwesten '%s', darunter '%s', in der Box '%s'; Samen auf s9 '%s'" % [north, ne,
		sw, down, inside, other], dest.call("DEST_NORTH") != "" and north == dest.call("DEST_NORTH") + h.texts()["dest_dist"] % 43
		and ne.begins_with(dest.call("DEST_NORTHEAST")) and sw.begins_with(dest.call("DEST_SOUTHWEST"))
		and down == dest.call("DEST_DOWNSIDE") and inside == "" and other == dest.call("DEST_ERRINSTANCE"))
	_check("Hinweis-Modell %s an der Mitte (80 | 83 | 103): %s, sichtbar %s, Maßstab %.2f (2 + %.0f / 120 * 4)" % [
		str(hint.name) if is_instance_valid(hint) else "-", str(hint.global_position) if is_instance_valid(hint) else "-",
		hint.visible if is_instance_valid(hint) else false, hint.scale.x if is_instance_valid(hint) else 0.0, d],
		is_instance_valid(hint) and hint.global_position.distance_to(Vector3(80, 83, 103)) < 0.01 and hint.visible == (d < 120.0)
		and absf(hint.scale.x - (2.0 + d / 120.0 * 4.0)) < 0.01)

# Symbol über dem Grab des Werwolf-Gottes, als wäre die Figur ein Werwolf mit laufendem 15358 (Zustand nur für diese
# Probe, ohne await dazwischen wieder hergestellt); Effekte sind die echten der eigenen Figur
func _tomb_icon(w) -> String:
	var qd = w.quest_data
	var keep = [qd.player, qd.active, qd.done]
	qd.player = keep[0].duplicate()
	qd.player["race"] = 6
	qd.active = {WOLF_BLESSING: {}}
	qd.done = {15355: true, 15357: true}
	var icon = qd.head_icon(WOLF_TOMB)
	qd.player = keep[0]
	qd.active = keep[1]
	qd.done = keep[2]
	return icon

# Treffer einer Sofort-Fertigkeit (B10): der Treffer von Gebet 1958 kommt vor der Antwort aufs Zaubern; die gemerkte Aktion
# einer anderen Fertigkeit (hier eine mit Angriffspunkten) darf dann nicht abgespielt werden - vorher bekam der Magier nach
# dem Feuerball beim Gebet einen Feuerball-Treffer ab
func _stale_cast_hit(w) -> void:
	var pts: Dictionary = w.player.model.get_meta("attack_points", {}) if w.player.model != null else {}
	var stale = ""
	for a in pts:
		if not (pts[a] as Array).is_empty():
			stale = str(a)
			break
	var spawned = []
	var watch = func(n): spawned.append(n)
	w.attack_fx.child_entered_tree.connect(watch)
	var keep = w._casts.get(w.my_id, {})
	w._casts[w.my_id] = {"act": stale, "start": Time.get_ticks_msec(), "skill": 122}
	w._on_hit({"src": w.my_id, "dst": w.my_id, "skill": 1958, "bless": true, "dmg": 0, "hp": int(w.hud.stats.get("hp", 1)),
		"max_hp": int(w.hud.stats.get("max_hp", 1))})
	await _physics(90)
	w.attack_fx.child_entered_tree.disconnect(watch)
	w._casts[w.my_id] = keep
	_check("Sofort-Treffer (Gebet) mit gemerkter Aktion '%s' einer anderen Fertigkeit: keine Angriffs-GFX (%d)" % [stale, spawned.size()],
		stale != "" and spawned.is_empty())

# Mana vor der Wirkung (letztes stats davor, auch Regeneration) und direkt danach (stats nach cooldown)
func _skill_push(what: String, d: Dictionary) -> void:
	if what == "cooldown" and int(d.get("id", 0)) == 122:
		_sk_cool = true
	elif what == "stats" and d.has("mp"):
		if not _sk_cool:
			_sk_mp[0] = int(d["mp"])
		elif _sk_mp[1] < 0:
			_sk_mp[1] = int(d["mp"])

# Magier-Fertigkeit Feuerball an einer gebauten Figur: angelica_player.gd add_actions baut die Aktion 法师_火球术
# nach, ihre Ereignisse (Feuer in der Hand am Haken HH_shouR, Klänge) und der Angriffspunkt (675 ms) kommen
# mit; play_events hängt das Hand-GFX an den Haken, play mit elapsed 750 ms schießt den Feuerball sofort ab
func _mage_fireball(w) -> void:
	var eq = w.equip_models({0: STAFF}, 1, 5, 0)
	var err = w.factory.build(1, 0, 5, LOOK, w._actions({0: STAFF}), eq)
	var mage: Node3D = w.factory.detach() if err == "" else null
	var target = _nearest(w, BOAR)
	if target == null:
		target = _nearest(w, 14578)
	if mage == null or target == null:
		_check("Magier gebaut, Ziel da (%s)" % err, false)
		return
	var act = "法师_火球术"
	var anim: AnimationPlayer = mage.get_node("AnimationPlayer")
	var before = anim.has_animation(act)
	var n = w.factory.add_actions(mage, [act])
	var pts = w.attack_fx.points_of(mage, act)
	var evs: Array = mage.get_meta("action_events", {}).get(act, [])
	var hand = evs.filter(func(e): return int(e["type"]) == 100 and str(e["hook"]) == "HH_shouR")
	_check("Feuerball nachgebaut (vorher %s, %d neu): Angriffspunkt %s, %d Ereignisse, Hand-GFX %s" % [str(before), n, str(pts), evs.size(),
		str(hand.map(func(e): return str(e["files"][0]).get_file()))], not before and n == 1 and anim.has_animation(act)
		and pts.size() == 1 and int(pts[0][0]) == 675 and str(pts[0][1]).ends_with("火球术.att") and hand.size() == 1
		and evs.any(func(e): return int(e["type"]) == 101))
	var holder = Node3D.new()
	w.add_child(holder)
	holder.add_child(mage)
	var to = target.global_position
	var away = Vector3(to.x - w.player.global_position.x, 0, to.z - w.player.global_position.z).normalized()
	holder.global_position = to - (away if away.length() > 0.1 else Vector3.FORWARD) * 12.0
	anim.play(act)
	w.attack_fx.play_events(holder, mage, act, anim.get_animation(act).length)
	await _frames(3)
	var sk: Skeleton3D = mage.get_node("Skeleton3D")
	var bound = sk.get_children().filter(func(c): return c is BoneAttachment3D and c.bone_name.to_lower() == "hh_shour" and c.get_child_count() > 0)
	# nativ (Performance-Fahrplan 4 S3a: das Hand-Feuer hat einen Klang): ein Griff des Effekt-Managers am Haken
	var hook_pos: Vector3 = w.attack_fx._pos_of(holder, mage, {"hook": "HH_shouR", "bottom": true})
	var natives = []
	for x in w.attack_fx._event_nodes.get(holder.get_instance_id(), []):
		if typeof(x) == TYPE_INT and w.attack_fx.fx.alive(x) and (w.attack_fx.fx.placement(x) as Transform3D).origin.distance_to(hook_pos) < 0.3:
			natives.append(x)
	var hit_at = [0]
	var t0 = Time.get_ticks_msec()
	w.attack_fx.play(holder, mage, act, target, func(): hit_at[0] = Time.get_ticks_msec(), 750)
	var flew = await _until_ok(func(): return not w.attack_fx._flying.is_empty(), 1.0)
	var fly_ms = Time.get_ticks_msec() - t0
	await _until(func(): return hit_at[0] > 0, 3.0)
	_check("Feuer in der Hand (%d Knoten / %d nativ am Haken), Feuerball fliegt nach %d ms ab (Treffer 750 ms nach Beginn), Einschlag nach %d ms" % [
		bound.size(), natives.size(), fly_ms, hit_at[0] - t0], bound.size() + natives.size() == 1 and flew and fly_ms < 300 and hit_at[0] > t0)
	await _shot("20_fireball")
	# Ausblenden am Ende wie QueueFadeOutGfx (Video 7, Stich der Qual): das Hand-GFX läuft nach der Aktion weiter und wird über
	# FadeOut ms (Ereignis der .ecm) linear durchsichtig, dann ist es weg
	if natives.size() == 1 and bound.is_empty():
		await _native_hand_fade(w, natives[0], hand[0], anim.get_animation(act).length)
	else:
		await _node_hand_fade(w, bound, anim.get_animation(act).length)
	await _play_once(w)
	await _gfx_colors(w)
	await _gfx_hide(w)
	await _fade_unbind(w)
	await _gfx_dissolve(w)
	await _gfx_pixel_shaders(w)
	await _native_fx(w)
	# Abschuss mit der Bewegung (launch beim Zaubern wie das Original, CECHostPlayer::OnMsgHstCastSkill -> PlayAttackEffect):
	# ohne Meldung des Servers fliegt der Feuerball zum Angriffspunkt (675 ms) los; die Wirkung kommt erst mit der Meldung
	await _until(func(): return w.attack_fx._flying.is_empty(), 3.0)
	anim.play(act)
	var impact_at = [0]
	var t1 = Time.get_ticks_msec()
	var started = w.attack_fx.launch(holder, mage, act, target, 154)
	var flew2 = await _until_ok(func(): return not w.attack_fx._flying.is_empty(), 1.5)
	var fly2 = Time.get_ticks_msec() - t1
	await _until(func(): return w.attack_fx._flying.is_empty(), 3.0)
	await _frames(5)
	var waiting = impact_at[0] == 0 and w.attack_fx.pending(target) > 0
	var bound2 = w.attack_fx.resolve(holder, 154, target, func(): impact_at[0] = Time.get_ticks_msec())
	_check("Feuerball mit der Bewegung: gestartet %s, fliegt nach %d ms ab (Angriffspunkt 675 ms), eingeschlagen und wartet auf die Meldung %s, Wirkung mit ihr %s" % [
		str(started), fly2, str(waiting), str(bound2 and impact_at[0] > 0)], started and flew2 and fly2 >= 600 and fly2 < 1000
		and waiting and bound2 and impact_at[0] > 0)
	holder.queue_free()

# Dasselbe für ein natives Hand-GFX (Griff h): set_life läuft nach der Aktion ab, dann blendet der Manager über FadeOut ms
# aus (löst die Bindung) und beendet es; einmal abgespielt darf es mitten im Ausblenden enden wie im Original
func _native_hand_fade(w, h: int, ev: Dictionary, act_len: float) -> void:
	var fxm = w.attack_fx.fx
	var fms = w.attack_fx.fade_ms(ev)
	var a0 = float(fxm.gfx_alpha(h))
	var faded = await _until_ok(func(): return not fxm.alive(h) or fxm.is_fading(h), act_len + 1.0)
	var fading = fxm.alive(h) and fxm.is_fading(h)
	await create_timer(fms / 2000.0).timeout
	var mid = float(fxm.gfx_alpha(h)) if fxm.alive(h) else -1.0
	await _until(func(): return not fxm.alive(h), 2.0)
	_check("Hand-GFX (nativ) blendet nach der Aktion aus: FadeOut %d ms, blendet %s, Alpha %.2f -> zur Hälfte %.2f, danach weg %s" % [
		fms, str(fading), a0, mid, str(not fxm.alive(h))], faded and fms >= 500 and a0 > 0.0
		and ((fading and mid > a0 * 0.2 and mid < a0 * 0.8) or not fading) and not fxm.alive(h))

func _node_hand_fade(w, bound: Array, act_len: float) -> void:
	var ba = bound[0] if bound.size() == 1 else null
	var gfx = ba.get_meta("fade_gfx", null) if ba != null else null
	var a0 = float(gfx.Alpha) if gfx != null else 0.0
	var fms = int(ba.get_meta("fade_ms", 0)) if ba != null else 0
	var ba_ref = weakref(ba) # ein Lambda darf das freigegebene GFX nicht festhalten
	var gfx_ref = weakref(gfx)
	var done = [false] # einmal abgespielt (play_once): darf mitten im Ausblenden enden wie im Original
	if gfx != null and gfx.has_signal("gfx_finished"):
		gfx.gfx_finished.connect(func(): done[0] = true)
	# beim Ausblenden löst fade_out die GFX vom Haken (bleibt in der Welt, unter attack_fx), der Halter am Haken ist dann weg
	var faded = await _until_ok(func(): return gfx_ref.get_ref() != null and gfx_ref.get_ref().has_meta("fading"),
		act_len + 1.0)
	var in_world = gfx_ref.get_ref() != null and gfx_ref.get_ref().get_parent() == w.attack_fx
	await create_timer(fms / 2000.0).timeout
	var mid = float(gfx_ref.get_ref().Alpha) if gfx_ref.get_ref() != null else -1.0
	await _until(func(): return ba_ref.get_ref() == null and gfx_ref.get_ref() == null, 2.0)
	_check("Hand-GFX blendet nach der Aktion aus: FadeOut %d ms, in der Welt stehen gelassen %s, Alpha %.2f -> zur Hälfte %.2f (vorher fertig %s), danach weg %s" % [
		fms, str(in_world), a0, mid, str(done[0]), str(ba_ref.get_ref() == null and gfx_ref.get_ref() == null)], faded and in_world
		and fms >= 500 and a0 > 0.0 and ((mid > a0 * 0.2 and mid < a0 * 0.8) or done[0]) and ba_ref.get_ref() == null
		and gfx_ref.get_ref() == null)

# B30: Frost des Eispfeils (寒冰.gfx: Dummy-Container, je Partikel eine Kopie des Unter-GFX mit Modellen) an der Figur wie ein
# Statuseffekt (attack_fx.attach): die Kopien entstehen erst mit ihren Partikeln, nach dem Ende kommen sie in den Vorrat und das
# zweite Mal von dort (keine neuen); am Szenenbaum hängt für alle GFX-Köpfe nur ein Empfänger von node_added
func _frost_pool(w) -> void:
	var D = load("res://addons/PWE-Manager/GFX/gfx_dummy_particles.gd")
	var target = w.player # immer im Bild (außerhalb rechnen die Dummy-Partikel nicht)
	var fxm = w.attack_fx.fx
	var counts = []
	for rep in 2:
		var made0 = D.copies_made
		var reused0 = D.copies_reused
		var models0 = fxm.models_made() if fxm != null else 0
		var n = w.attack_fx.attach(target, target.get("model"), "策划联入/寒冰.gfx", "")
		await _frames(60)
		counts.append([D.copies_made - made0, D.copies_reused - reused0, (fxm.models_made() - models0) if fxm != null else 0,
			typeof(n) == TYPE_INT])
		w.attack_fx.detach(n)
		await _frames(3)
	var watchers = get_root().get_tree().node_added.get_connections().size()
	if counts[0][3]:
		# seit S3d nativ (Kopien = Kind-Instanzen des Managers), ihre Modelle seit G5 auf der Grafikkarte ohne jeden Halter
		_check("Frost als Statuseffekt (nativ): erstes Mal %d Modell-Halter neu, zweites Mal %d neu; Knoten-Kopien %d / %d; Empfänger von node_added %d" % [
			counts[0][2], counts[1][2], counts[0][0], counts[1][0], watchers], counts[1][2] == 0
			and (counts[0][2] == 0 if fxm.gpu_models else counts[0][2] > 0)
			and counts[0][0] == 0 and counts[1][0] == 0 and watchers <= 4)
	else:
		_check("Frost als Statuseffekt: erstes Mal %d Kopien neu, zweites Mal %d neu / %d aus dem Vorrat; Empfänger von node_added %d" % [
			counts[0][0], counts[1][0], counts[1][1], watchers], counts[0][0] > 0 and counts[1][0] == 0 and counts[1][1] > 0 and watchers <= 4)

# Assassine (Mensch, Klasse 3) mit der Novizen-Assassinenklinge: zwei Dolche (models[] file_model_male_l),
# in Ruhe am Gürtel, im Kampf in beiden Händen; der linke wirbelt im ersten Normalangriff (Knochen 左武器)
func _dual_daggers(w) -> void:
	var eq = w.equip_models({0: DAGGER}, 1, 3, 0)
	var err = w.factory.build(1, 0, 3, LOOK, w._actions({0: DAGGER}), eq)
	var fig: Node3D = w.factory.detach() if err == "" else null
	if fig == null:
		_check("Assassine gebaut (%s)" % err, false)
		return
	var r = fig.get_node_or_null("Skeleton3D/Waffe")
	var l = fig.get_node_or_null("Skeleton3D/Waffe links")
	_check("Assassine: zwei Dolche am Gürtel (%s / %s)" % [r.bone_name if r != null else "-", l.bone_name if l != null else "-"], r != null and l != null
		and r.bone_name == "HH_腰_右匕首" and l.bone_name == "HH_腰_左匕首")
	w._player_script.place_weapons(fig, true)
	var sk: Skeleton3D = fig.get_node("Skeleton3D")
	var anim: AnimationPlayer = fig.get_node("AnimationPlayer")
	var hand = w._player_script._bone(sk, "Bip01 L Hand")
	var hook = w._player_script._bone(sk, "HH_lefthandweapon")
	var a: Animation = anim.get_animation("普通攻击1_匕首") if anim.has_animation("普通攻击1_匕首") else null
	var spin = 0.0
	if a != null and hand >= 0 and hook >= 0:
		w.add_child(fig)
		anim.play("普通攻击1_匕首")
		var prev = null
		var t = 0.0
		while t <= a.length:
			anim.seek(t, true)
			sk.force_update_all_bone_transforms()
			var rel: Basis = (sk.get_bone_global_pose(hand).basis.inverse() * sk.get_bone_global_pose(hook).basis).orthonormalized()
			if prev != null:
				spin += rad_to_deg((prev.inverse() * rel).get_rotation_quaternion().get_angle())
			prev = rel
			t += 1.0 / 30.0
	_check("im Kampf beide in der Hand, der linke wirbelt im Angriff 1 (%.0f Grad)" % spin, r != null and l != null
		and r.bone_name == "HH_righthandweapon" and l.bone_name == "HH_lefthandweapon" and spin > 360.0)
	fig.queue_free()

static func _poly_max(poly: PackedVector2Array) -> Vector2:
	var m = Vector2(-INF, -INF)
	for p in poly:
		m = m.max(p)
	return m

static func _poly_min(poly: PackedVector2Array) -> Vector2:
	var m = Vector2(INF, INF)
	for p in poly:
		m = m.min(p)
	return m

func _key(code: Key, pressed: bool) -> void:
	var ev = InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)

# Aktions- und Treffer-GFX laufen einmal (gfx_data_node.gd play_once, wie A3DGFXEx im Spiel): Stich der Qual (刺客_闷棍刀光1,
# alle Elemente RepeatCount 1) startete nach seiner Länge neu - im Ausblenden 3 - 6 Mal derselbe Bogen. Jetzt: kein Neustart
# (GlobalLoopTime der eigenen Material-Kopien aus), nach dem spätesten Element-Ende fertig (Signal, unsichtbar); das geteilte
# Material der Szene bleibt unverändert (Dauer-GFX wiederholen sich weiter); Ende mit RepeatCount / RepeatDelay
func _play_once(w) -> void:
	var path = "人物/技能/刺客/刺客_闷棍刀光1.gfx"
	var scene: PackedScene = w.attack_fx._scene(path)
	if scene == null:
		_check("V7 GFX %s geladen" % path, false)
		return
	var shared = scene.instantiate()
	var once = scene.instantiate()
	once.play_once = true
	var fin = [0]
	once.gfx_finished.connect(func(): fin[0] += 1)
	w.add_child(shared)
	w.add_child(once)
	shared.set_process(false)
	once.set_process(false)
	shared.tick(0.0)
	once.tick(0.0)
	var end = float(once.end_ms())
	var loops = []
	var shared_loops = []
	for g in once.find_children("*", "GeometryInstance3D", true, false):
		var m = (g as GeometryInstance3D).material_override
		if m is ShaderMaterial and m.get_shader_parameter("Time_Manual") != null:
			loops.append(float(m.get_shader_parameter("GlobalLoopTime")))
	for g in shared.find_children("*", "GeometryInstance3D", true, false):
		var m = (g as GeometryInstance3D).material_override
		# Unter-GFX eines Containers laufen schon immer ohne eigenen Neustart (gfx_container_200.gd NO_LOOP_MS)
		if m is ShaderMaterial and m.get_shader_parameter("Time_Manual") != null and not str(shared.get_path_to(g)).contains("Sub_GFX"):
			shared_loops.append(float(m.get_shader_parameter("GlobalLoopTime")))
	var no_loop = not loops.is_empty() and loops.all(func(x): return x >= 1.0e8)
	var shared_ok = not shared_loops.is_empty() and shared_loops.all(func(x): return x < 1.0e8)
	var speed = maxf(0.01, float(once.actual_speed()))
	once.tick(end / speed * 0.5)
	var mid_vis = once.visible and not once.finished
	once.tick(end / speed * 0.6)
	var gone = once.finished and not once.visible and fin[0] == 1
	once.tick(100.0)
	shared.tick(end / speed * 1.1) # ohne play_once läuft es weiter (Editor, Map-Effekte)
	var ends = [Gfx.element_end_ms({"StartTime": "100", "RepeatCount": "2", "RepeatDelay": "50", "_keypoints": [{"TimeSpan": "200"}, {"TimeSpan": "100"}]}),
		Gfx.element_end_ms({"StartTime": "0", "RepeatCount": "-1", "_keypoints": [{"TimeSpan": "200"}]}),
		Gfx.element_end_ms({"StartTime": "0", "RepeatCount": "1", "_keypoints": [{"TimeSpan": "200"}, {"TimeSpan": "-1"}]})]
	_check("V7 einmal abspielen: Ende %.0f ms, eigene Materialien ohne Neustart %s (%d), geteilte unverändert %s, zur Hälfte sichtbar %s, danach fertig %s (Signal %d), ohne play_once weiter %s; Element-Enden %s" % [
		end, str(no_loop), loops.size(), str(shared_ok), str(mid_vis), str(gone), fin[0], str(not shared.finished and shared.visible), str(ends)],
		end > 1000.0 and end < INF and no_loop and shared_ok and mid_vis and gone and fin[0] == 1 and not shared.finished and shared.visible
		and ends[0] == 100.0 + 2 * 300.0 + 50.0 and ends[1] == INF and ends[2] == INF)
	shared.queue_free()
	once.queue_free()
	await _frames(2)

# Farben wie das Original (Video-Fahrplan V7, Bogen von Stich der Qual): Modell-Elemente (160) zeichnen in der Reihenfolge
# der übrigen Elemente (RenderLayer, vorher alle auf 0 - die weißen FRONT4-Schichten lagen unter den türkisen), durchsichtige
# mit eigenem Shader (Alpha-Test AlphaCmp 84 auch beim Mischen, GFX-Licht des Originals); SrcBlend ONE addiert die Farbe ohne
# Alpha (Src_One); Alpha-gemischte Elemente ohne den früheren Faktor 0,7
func _gfx_colors(w) -> void:
	var GP = load("res://addons/PWE-Manager/GFX/gfx_parser.gd")
	var scene: PackedScene = w.attack_fx._scene("人物/技能/刺客/刺客_闷棍刀光1.gfx")
	if scene == null:
		_check("V7 Farben: GFX geladen", false)
		return
	var g = scene.instantiate()
	w.add_child(g)
	await _frames(2)
	var models = 0
	var bad = []
	for drv in g.find_children("Model_GFX", "", true, false):
		var el = drv.get_parent()
		var d: Dictionary = el.get("parsed_data")
		var want_prio = GP.element_priority(el, d)
		var alpha_cmp = str(d.get("AlphaCmp", "0")) == "1"
		for m in drv.get("_materials"):
			var mat = m["mat"]
			models += 1
			if not (mat is ShaderMaterial and mat.has_meta(&"gfx_model_shader")):
				bad.append("%s kein eigener Shader" % el.name)
				continue
			if mat.render_priority != want_prio:
				bad.append("%s Reihenfolge %d statt %d" % [el.name, mat.render_priority, want_prio])
			var ref = float(mat.get_shader_parameter("alpha_ref"))
			if alpha_cmp != (ref > 0.3):
				bad.append("%s Alpha-Test %.2f" % [el.name, ref])
			if GP.src_one(d) != (mat.get_shader_parameter("Src_One") == true):
				bad.append("%s Src_One" % el.name)
	var mix_damp = 0
	var src_one_els = 0
	for gi in g.find_children("*", "GeometryInstance3D", true, false):
		var mat = (gi as GeometryInstance3D).material_override
		if mat is ShaderMaterial and mat.shader != null:
			if "tex_color.a *= 0.70" in mat.shader.code:
				mix_damp += 1
			if mat.get_shader_parameter("Src_One") == true:
				src_one_els += 1
	_check("V7 Farben: %d Modell-Materialien mit eigenem Shader, Reihenfolge, Alpha-Test und Src_One wie die Daten%s; Element-Shader mit Faktor 0,7: %d; SrcBlend ONE: %d" % [
		models, (" - " + ", ".join(bad)) if not bad.is_empty() else "", mix_damp, src_one_els], models >= 6 and bad.is_empty() and mix_damp == 0 and src_one_els > 0)
	g.queue_free()
	await _frames(2)

# Ende wie das Original (Video-Fahrplan V7, Ermorden / Kehlenschnitt): A3DGFXEx::Render zeichnet eine (Unter-)GFX mit Alpha
# <= 0,05 gar nicht - der Ring (SrcBlend ONE, sieht sein Alpha nicht) verschwindet mit dem Container-Keypoint nach 175 ms statt
# bis zum Ende der GFX zu stehen; das Ausblenden des Kopfs erreicht die Container (Alpha = Keypoint * Alpha darüber). Bildfolgen
# zählen ab StartTime (sonst sprang der Tintenbogen von Kehlenschnitt vor seinem Ende auf das erste Bild zurück).
# Ausblenden einer an die Figur gebundenen GFX (QueueFadeOutGfx / UpdateFadeOutGfxLst): sie bleibt in der Welt stehen und dreht
# nicht mehr mit der Figur (Nachhall von Kehlenschnitt, Vermerk des Spielers 06.12.)
# C1b (Performance-Fahrplan 3): steht eine GFX in den Paketen der Leiste EXPORT (X2), spielt attack_fx.gd sie über den
# Effekt-Manager - Aktions-Ereignis am Haken ohne neuen Knoten, Ende der Aktion blendet aus und gibt frei, Treffer-GFX einmal
# abgespielt. C1c: Dauer-GFX (attach) als Griff am Haken, mit dem Modell unsichtbar, detach; attach_for endet nach einem
# Durchlauf. C1d: native Karten-GFX der Map als Platzhalter, spielen an ihrer Lage. Ohne Pakete (noch kein Export) übersprungen
const NATIVE_GFX = "人物/技能/战士/冲击_曝光.gfx"
const FwGfxRef = preload("res://addons/PWE-Manager/Runtime/fw_gfx.gd")
const NATIVE_HOOK = "HH_spine"
func _native_fx(w) -> void:
	var fx = w.attack_fx
	if fx.fx == null or not fx.native(NATIVE_GFX):
		_check("Native GFX: kein Effekt-Manager bzw. %s nicht im Paket (Leiste EXPORT, Schritt GFX-Pakete) - übersprungen" % NATIVE_GFX.get_file(), true)
		return
	var mgr = fx.fx
	var p = w.player
	var sk: Skeleton3D = p.model.get_node_or_null("Skeleton3D")
	var bone = fx._bone(sk, NATIVE_HOOK) if sk != null else -1
	var e = {"type": 100, "files": [NATIVE_GFX], "start": 0, "hook": NATIVE_HOOK, "BindParent": "1", "TimeSpan": "-1", "FadeOut": "400"}
	var played0 = fx.native_played
	var nodes0 = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	fx._event(e, p, p.model, 5.0)
	var nodes1 = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var handles = fx._event_nodes.get(p.get_instance_id(), []).filter(func(x): return typeof(x) == TYPE_INT)
	var h: int = handles[-1] if not handles.is_empty() else -1
	await _frames(2)
	var dist = mgr.placement(h).origin.distance_to((sk.global_transform * sk.get_bone_global_pose(bone)).origin) if bone >= 0 else INF
	_check("Natives Aktions-Ereignis %s: Griff %d läuft %s, am Haken %s (%.3f m), neue Knoten %d" % [NATIVE_GFX.get_file(), h,
		str(mgr.alive(h)), NATIVE_HOOK, dist, nodes1 - nodes0], fx.native_played == played0 + 1 and mgr.alive(h) and dist < 0.05
		and nodes1 == nodes0)
	fx.stop_events(p)
	var fading = mgr.is_fading(h)
	await create_timer(0.6).timeout
	_check("... Ende der Aktion blendet aus (%s) und gibt frei (%s)" % [str(fading), str(not mgr.alive(h))], fading and not mgr.alive(h))
	# am eigenen Griff geprüft: mit G7 laufen viele NPC-GFX nativ, die Gesamtzahl ändert sich nebenher
	var hit0 = fx.native_played
	fx._hit({"hit": {"gfx": NATIVE_GFX, "pos": {}, "scale": 1.0}}, null, p, -1, Callable())
	var hh: int = fx.last_hit_native
	var hit_alive = mgr.alive(hh)
	await create_timer(float(mgr.end_ms(NATIVE_GFX)) / 1000.0 + 0.3).timeout
	_check("Natives Treffer-GFX: Griff %d läuft %s und ist nach einmal Abspielen weg %s" % [hh, str(hit_alive), str(not mgr.alive(hh))],
		fx.native_played == hit0 + 1 and hh >= 0 and hit_alive and not mgr.alive(hh))
	# C1c: Dauer-GFX (Statuseffekt) nativ am Haken: Griff, keine Knoten, folgt dem Knochen, mit dem Modell unsichtbar, detach
	nodes0 = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var a = fx.attach(p, p.model, NATIVE_GFX, NATIVE_HOOK)
	nodes1 = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	await _frames(2)
	var a_dist = mgr.placement(a).origin.distance_to((sk.global_transform * sk.get_bone_global_pose(bone)).origin) if typeof(a) == TYPE_INT and bone >= 0 else INF
	var shown = typeof(a) == TYPE_INT and mgr.is_shown(a)
	p.model.visible = false
	await _frames(2)
	var hidden = typeof(a) == TYPE_INT and mgr.alive(a) and not mgr.is_shown(a)
	p.model.visible = true
	await _frames(2)
	var back = typeof(a) == TYPE_INT and mgr.is_shown(a)
	fx.detach(a)
	_check("Natives attach (Statuseffekt) %s: Griff %s, Knochen %s (%.3f m), neue Knoten %d, Modell unsichtbar -> nicht gezeichnet %s, wieder %s, detach %s" % [
		NATIVE_GFX.get_file(), str(a), fx.attached_bone, a_dist, nodes1 - nodes0, str(hidden), str(back), str(not fx.attached(a))],
		typeof(a) == TYPE_INT and nodes1 == nodes0 and a_dist < 0.05 and shown and hidden and back and not fx.attached(a)
		and fx.attached_bone.to_lower() == NATIVE_HOOK.to_lower())
	# Einmal-GFX (Stufenaufstieg, Verwandlung, Seelen-Wirbel): für einen Durchlauf, danach weg
	var o = fx.attach_for(p, p.model, NATIVE_GFX, "", 0.1, 0.4)
	var life = clampf(float(mgr.loop_length_ms(NATIVE_GFX)) / 1000.0, 0.1, 0.4)
	await create_timer(life * 0.5).timeout
	var o_mid = fx.attached(o)
	await create_timer(life * 0.5 + 0.2).timeout
	_check("Natives attach_for: läuft nach %.2f s %s, nach %.2f s weg %s" % [life * 0.5, str(o_mid), life, str(not fx.attached(o))],
		typeof(o) == TYPE_INT and o_mid and not fx.attached(o))
	# C1d: native Karten-GFX als Platzhalter (fw_gfx_slot.gd) - jede spielt bzw. ist zur Tageszeit / im Abstand versteckt, keine
	# Knoten-GFX mit nativem Pfad mehr in der Karte; native CoGfx der NPC-Modelle in neu gepackten Szenen
	# C3: feste Shader-Menge im Ladebildschirm vorgewärmt (G8a: additiv / Alpha / Warp 3D / Warp Bildschirm, je mit und ohne
	# Tiefentest; G3: additiv / Alpha / Warp für den GPU-Partikel-Shader, je mit und ohne Tiefentest; G5: 11 Modell-Shader, unter
	# Forward+ dazu 2 zum Ausblenden der spiegelnden), alles Laufende in wenigen
	# gebündelten Zeichenaufrufen
	_check("Native GFX gebündelt (C3): %d Shader-Varianten vorgewärmt, %d Bündel, %d Instanzen in %d Zeichenaufrufen" % [fx.warmed,
		mgr.batch_count(), mgr.live_count(), mgr.last_draw_count()], fx.warmed == FwGfxRef.warm_materials().size() + FwGfxRef.warm_particle_materials().size()
		+ FwGfxRef.ModelMesh.warm_models().size() and fx.warmed == (27 if FwGfxRef.Parser.forward_plus() else 25)
		and mgr.batch_count() > 0
		and mgr.last_draw_count() <= mgr.batch_count())
	var Slot = load("res://addons/PWE-Manager/Runtime/fw_gfx_slot.gd")
	var slots = 0
	var running = 0
	var placed = 0
	var seen = 0
	var left = []
	for n in w.map_root.find_children("*", "Node3D", true, false):
		if n.get_script() == Slot:
			slots += 1
			if n.is_visible_in_tree():
				seen += 1
			if n.playing():
				running += 1
				if mgr.placement(n.handle).is_equal_approx(n.global_transform):
					placed += 1
		elif n.scene_file_path.begins_with("res://ECM_Import/gfx/") and fx.native(FwGfxRef.gfx_path_of(n)):
			left.append(n.name)
	await _frames(2)
	_check("Native Karten-GFX als Platzhalter: %d (getauscht %d, Modell-Szenen %d), spielen %d, an ihrer Lage %d, sichtbar %d (Tageszeit, Abstand) in %d Zeichenaufrufen, native Knoten-GFX übrig %s" % [
		slots, fx.nativized, fx.nativized_scenes, running, placed, seen, mgr.last_draw_count(), str(left.slice(0, 3))], slots > 0
		and slots <= fx.nativized and running == slots and placed == running and left.is_empty() and (seen == 0 or mgr.last_draw_count() > 0))

func _fade_unbind(w) -> void:
	var fx = w.attack_fx
	var scene: PackedScene = fx._scene(w.MOVE_TARGET_GFX)
	if scene == null:
		_check("Ausblenden gebundener GFX: GFX geladen", false)
		return
	var model = Node3D.new()
	w.add_child(model)
	model.global_position = w.player.global_position + Vector3(2, 0, 0)
	var node: Node3D = scene.instantiate()
	model.add_child(node)
	node.position = Vector3(1.0, 1.0, 0.0)
	node.set_meta("bound", true)
	node.set_meta("fade_gfx", node)
	node.set_meta("fade_ms", 400)
	await _frames(2)
	var before = node.global_transform
	fx.fade_out(node)
	model.rotate_y(PI * 0.5)
	model.position += Vector3(0, 0, 3)
	await _frames(2)
	var kept = is_instance_valid(node) and node.global_transform.is_equal_approx(before)
	var parent_ok = is_instance_valid(node) and node.get_parent() == fx
	_check("Ausblendende gebundene GFX bleibt in der Welt stehen (Lage gleich %s, unter attack_fx %s), dreht nicht mit der Figur" % [
		str(kept), str(parent_ok)], kept and parent_ok)
	await create_timer(0.6).timeout
	_check("... und ist nach dem Ausblenden weg (%s)" % str(not is_instance_valid(node)), not is_instance_valid(node))
	# einmal abgespielte GFX an einem eigenen Halter (wie das BoneAttachment3D am Haken): nach dem Lösen ist der Halter weg, ihr
	# Ende (gfx_finished) gibt die GFX selbst frei - vorher kam es beim freigegebenen Halter an (ERROR "from Object to Object")
	var holder = Node3D.new()
	model.add_child(holder)
	var once: Node3D = scene.instantiate()
	holder.add_child(once)
	holder.set_meta("bound", true)
	holder.set_meta("fade_gfx", once)
	holder.set_meta("fade_ms", 2000)
	fx._play_once(once, holder, fx._gfx_done)
	await _frames(2)
	fx.fade_out(holder)
	await _frames(2)
	var holder_gone = not is_instance_valid(holder)
	var under_fx = is_instance_valid(once) and once.get_parent() == fx
	if is_instance_valid(once):
		once.gfx_finished.emit()
	await _frames(2)
	_check("einmal abgespielte GFX am Halter: gelöst unter attack_fx (%s), Halter weg (%s), ihr Ende gibt sie frei (%s)" % [
		str(under_fx), str(holder_gone), str(not is_instance_valid(once))], under_fx and holder_gone and not is_instance_valid(once))
	model.queue_free()

func _gfx_hide(w) -> void:
	var scene: PackedScene = w.attack_fx._scene("人物/技能/刺客/刺击修改_闪光子效果缩放.gfx")
	var kehle: PackedScene = w.attack_fx._scene("人物/技能/刺客/刺客技能缴喉.gfx")
	if scene == null or kehle == null:
		_check("V7 Ende: GFX geladen", false)
		return
	var g = scene.instantiate()
	g.play_once = true
	w.add_child(g)
	g.set_process(false)
	g.tick(0.0)
	var conts = g.find_children("*", "Node3D", true, false).filter(func(n): return n.has_method("prepare_sub_gfx"))
	for c in conts:
		c.set_process(false)
	var vis = func(ms: float) -> Array:
		g.tick(ms - float(g.gfx_time()))
		var r = []
		for c in conts:
			c.apply_time(c._clock_ms())
			r.append(c.visible)
		return r
	var v100 = vis.call(100.0)
	var v180 = vis.call(180.0)
	var v400 = vis.call(400.0)
	# Ring Lyd01: SrcBlend ONE, verschwindet trotzdem mit GFX_Alpha 0
	var ring_ok = false
	for gi in g.find_children("*", "GeometryInstance3D", true, false):
		var mat = (gi as GeometryInstance3D).material_override
		if mat is ShaderMaterial and mat.shader != null and mat.get_shader_parameter("Src_One") == true:
			ring_ok = "GFX_Alpha > 0.0 ? 1.0 : 0.0" in mat.shader.code
	g.queue_free()
	# Ausblenden des Kopfs: der Container gibt Keypoint-Alpha * Kopf-Alpha weiter, unter 0,05 nichts
	var h = scene.instantiate()
	h.play_once = true
	w.add_child(h)
	h.set_process(false)
	h.tick(0.0)
	var c0 = h.find_children("*", "Node3D", true, false).filter(func(n): return n.has_method("prepare_sub_gfx"))[0]
	c0.set_process(false)
	h.tick(100.0)
	h.Alpha = 0.5
	h.tick(0.0)
	c0.apply_time(c0._clock_ms())
	var half = float(c0.get("_applied_alpha"))
	h.Alpha = 0.04
	h.tick(0.0)
	c0.apply_time(c0._clock_ms())
	var hidden = not c0.visible
	h.queue_free()
	# Bildfolgen spät startender Elemente ab StartTime
	var k = kehle.instantiate()
	w.add_child(k)
	var late = 0
	var late_ok = 0
	for el in k.get_children():
		var d = el.get("parsed_data")
		if typeof(d) != TYPE_DICTIONARY or float(d.get("StartTime", "0")) <= 0.0 or int(d.get("TexRow", "1")) * int(d.get("TexCol", "1")) <= 1:
			continue
		late += 1
		for gi in el.find_children("*", "GeometryInstance3D", true, false):
			var mat = (gi as GeometryInstance3D).material_override
			if mat is ShaderMaterial and mat.shader != null and "max(0.0, v_current_time - LocalStartTime) / f_interval" in mat.shader.code:
				late_ok += 1
				break
	k.queue_free()
	_check("V7 Ende: Container sichtbar bei 100 ms %s, 180 ms %s, 400 ms %s; ONE-Ring mit Alpha 0 weg %s; Kopf-Alpha 0,5 im Container %.2f, 0,04 versteckt %s; Bildfolgen ab StartTime %d / %d" % [
		str(v100), str(v180), str(v400), str(ring_ok), half, str(hidden), late_ok, late],
		conts.size() == 2 and v100 == [true, true] and v180 == [false, true] and v400 == [false, false] and ring_ok
		and absf(half - 0.5) < 0.02 and hidden and late >= 4 and late_ok == late)
	await _frames(2)

# Auflöse-Shader der Elemente (Video-Fahrplan V7, Nachhall von Kehlenschnitt): 狼人_技能缴喉1.gfx (Lykan) - jedes Element mit
# ShaderFile 溶解*.sdr und Muster hat Dis_Mode / Muster / Kurve im Material, die anderen Dis_Mode 0; Kurve von "hou"
# (Start 0, 4 Ziele 10 / 200 / 200 / 500 ms, 1 Durchlauf, Gesamtzeit 910 ms); der Code steht in jedem GFX-Shader
func _gfx_dissolve(w) -> void:
	var scene: PackedScene = w.attack_fx._scene("人物/技能/狼人/狼人_技能缴喉1.gfx")
	if scene == null:
		_check("V7 Auflösen: GFX geladen", false)
		return
	var g = scene.instantiate()
	w.add_child(g)
	var want = 0
	var ok = 0
	var off_ok = 0
	var off = 0
	var hou = Vector4(-1, -1, -1, -1)
	var code_ok = true
	for el in g.get_children():
		var d = el.get("parsed_data")
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var mode = GfxParserScript.dissolve_mode(d)
		for gi in el.find_children("*", "GeometryInstance3D", true, false):
			var mat = (gi as GeometryInstance3D).material_override
			if not (mat is ShaderMaterial) or mat.shader == null:
				continue
			code_ok = code_ok and "dis_pixel(" in mat.shader.code
			var m = mat.get_shader_parameter("Dis_Mode")
			if mode > 0:
				want += 1
				if m == mode and mat.get_shader_parameter("Dis_Tex") != null:
					ok += 1
				if str(d.get("Name", "")).strip_edges() == "hou":
					hou = mat.get_shader_parameter("Dis_Keys")[0]
			else:
				off += 1
				if m == null or int(m) == 0:
					off_ok += 1
			break
	g.queue_free()
	_check("V7 Auflösen (狼人_技能缴喉1): %d / %d Elemente mit 溶解-Shader eingestellt, %d / %d ohne aus, Kurve hou %s, Code in allen %s" % [
		ok, want, off_ok, off, str(hou), str(code_ok)],
		want == 10 and ok == want and off >= 2 and off_ok == off and hou.is_equal_approx(Vector4(0, 4, 1, 910)) and code_ok)
	await _frames(2)

# Weitere Pixel-Shader der Elemente (gfx_parser.gd PIXEL-SHADER DER ELEMENTE):
#  - Fließen (流动.sdr) am Treffer von Stich-Überfall 刺击奇袭_击中效果.gfx: 4 Elemente mit Dis_Mode 5 und Muster, Spur c0.g
#    (Dis_Keys ab 8) mit derselben Kopfzeile wie c0.r
#  - Modell-Arten am Lykan-Schatten 暗伤模型4.gfx: 高光 = feste Stufen (Dis_Mode 7, Ops SELECTARG1 / ADDSIGNED), streamlight
#    (Dis_Mode 9) mit c0..c4 aus dem Skript (c2 = 1 nach 0 Durchläufen, c1 läuft 0 -> 1 in 4 s: bei 2 s 0,5)
func _gfx_pixel_shaders(w) -> void:
	var scene: PackedScene = w.attack_fx._scene("人物/击中/刺击奇袭_击中效果.gfx")
	var fluid = 0
	var fluid_ok = 0
	if scene != null:
		var g = scene.instantiate()
		w.add_child(g)
		for el in g.get_children():
			var d = el.get("parsed_data")
			if typeof(d) != TYPE_DICTIONARY or GfxParserScript.dissolve_mode(d) != 5:
				continue
			fluid += 1
			for mat in _element_materials(el):
				var keys = mat.get_shader_parameter("Dis_Keys")
				if mat.get_shader_parameter("Dis_Mode") == 5 and mat.get_shader_parameter("Dis_Tex") != null and keys != null \
						and keys[8].y == keys[0].y and keys[8].w == keys[0].w and keys[0].y >= 1.0:
					fluid_ok += 1
				break
		g.queue_free()
	var hl = 0
	var hl_ok = 0
	var sl_c = PackedVector4Array()
	var sl_mid = -1.0
	var model = w.attack_fx._scene("人物/技能/狼人/暗伤模型4.gfx")
	if model != null:
		var g = model.instantiate()
		w.add_child(g)
		await _frames(3)
		for el in g.get_children():
			var d = el.get("parsed_data")
			if typeof(d) != TYPE_DICTIONARY:
				continue
			var mode = GfxParserScript.dissolve_mode(d)
			if mode != 7 and mode != 9:
				continue
			var mats = _element_materials(el)
			if mode == 7:
				hl += 1
				if not mats.is_empty() and mats[0].get_shader_parameter("Dis_Mode") == 7 and mats[0].get_shader_parameter("Ff_Ops") == Vector4i(0x18, 0x18, 0x58, 0x58) \
						and mats[0].get_shader_parameter("Dis_Tex") != null and "ff_op(" in mats[0].shader.code:
					hl_ok += 1
			elif not mats.is_empty() and mats[0].get_shader_parameter("Dis_Mode") == 9:
				sl_c = mats[0].get_shader_parameter("Eps_C")
				sl_mid = GfxParserScript.ps_consts_at(GfxParserScript.ps_const_blocks(d), 2000.0)[1].x
		g.queue_free()
	_check("Pixel-Shader: Fließen (刺击奇袭) %d / %d eingestellt, 高光 am Lykan-Schatten %d / %d, streamlight c2 %s, c1 bei 2 s %.2f" % [
		fluid_ok, fluid, hl_ok, hl, str(sl_c[2] if sl_c.size() > 2 else null), sl_mid],
		fluid == 4 and fluid_ok == fluid and hl == 2 and hl_ok == hl and sl_c.size() == 5 and is_equal_approx(sl_c[2].x, 1.0)
		and absf(sl_mid - 0.5) < 0.01)
	await _frames(2)

# Gebietsname beim Betreten (Video-Fahrplan V10): nach dem Eintritt zeigt Win_Zone den Namen des obersten Gebiets am Ort
# (precinct top_at; am Start in s9 das Ritterlager), fängt keine Maus und ist nach 5 s wieder weg - im selben Gebiet kommt
# es nicht wieder
func _zone(w) -> void:
	var t0 = Time.get_ticks_msec()
	await _until(func(): return w.hud.zone_text() != "", 3.0)
	var shown_ms = Time.get_ticks_msec() - t0
	var pos = w.player.global_position
	var want = str(w.precinct.top_at(pos.x, pos.z).get("name", ""))
	var text = w.hud.zone_text()
	var d = w.hud.dlg(w.hud.ZONE)
	var no_mouse = d != null and d.mouse_filter == Control.MOUSE_FILTER_IGNORE
	await _until(func(): return w.hud.zone_text() == "", 7.0)
	var gone_ms = Time.get_ticks_msec() - t0
	await create_timer(1.0).timeout
	_check("Gebietsname beim Betreten: '%s' nach %d ms (Gebiet am Ort '%s'), fängt keine Maus %s, weg nach %d ms, bleibt weg %s" % [
		text, shown_ms, want, str(no_mouse), gone_ms, str(w.hud.zone_text() == "")],
		want != "" and text == want and no_mouse and gone_ms >= 4500 and gone_ms <= 6500 and w.hud.zone_text() == "")
	# Gebietsnamen in der Sprache des Spiels (angelica_precinct_names.gd): keiner chinesisch (s9 hat 9 in den Daten), in s9
	# Ritterlager (in den Daten chinesisch) und Winterhöhen (deutsch) übersetzt
	var cjk = RegEx.create_from_string("[\\x{4e00}-\\x{9fff}]")
	var left = w.precinct.precincts.filter(func(p): return cjk.search(str(p["name"])) != null).map(func(p): return p["name"])
	var lang = str(w.login.language) if w.login != null else "Deu"
	var want_names = {905: {"Deu": "Ritterlager", "Eng": "Knight Encampment", "Franz": "Camp des Chevaliers"},
		901: {"Deu": "Winterhöhen", "Eng": "Winter Heights", "Franz": "Pic Polaire"}}
	var got = {}
	for p in w.precinct.precincts:
		if want_names.has(int(p["id"])):
			got[int(p["id"])] = str(p["name"])
	_check("Gebietsnamen der Map %s in %s: chinesisch geblieben %s, Ritterlager / Winterhöhen heißen %s" % [w.map_name, lang,
		str(left), str(got.values())],
		left.is_empty() and (w.map_name != "s9" or want_names.keys().all(func(id): return got.get(id, "") == want_names[id].get(lang, ""))))

# Materialien eines Elements: material_override, sonst die Oberflächen (Modelle, gfx_model_160.gd)
func _element_materials(el: Node) -> Array:
	var out = []
	for gi in el.find_children("*", "GeometryInstance3D", true, false):
		if gi.material_override is ShaderMaterial:
			out.append(gi.material_override)
		elif gi is MeshInstance3D and gi.mesh != null:
			for s in gi.mesh.get_surface_count():
				var m = gi.get_surface_override_material(s)
				if m is ShaderMaterial:
					out.append(m)
	return out

# Linsenreflex der Sonne (Video-Fahrplan V8, CECSunMoon::RenderSolarFlare): Bilder der Spieldaten geladen; mittags mit einer
# Prüfkamera 150 m über der Spielerkamera: Blick in die Sonne -> Sicht voll und Flecken im Bild, eine Wand (Ebene 1) davor -> keine
# Sicht, abgewandt -> nichts; Einstellung aus -> unsichtbar; Kästchen Chk_Sunflare im Einstellungsfenster frei
func _lens_flare(w) -> void:
	var lf = w.lens_flare
	var st: Dictionary = w.sky.flare_state if w.sky != null else {}
	if lf == null or st.is_empty():
		_check("V8 Linsenreflex angelegt (%s, Himmel %s)" % [str(lf != null), str(not st.is_empty())], false)
		return
	var cam = Camera3D.new()
	w.add_child(cam)
	var from: Vector3 = w.player.camera.global_position + Vector3.UP * 150.0 # über den Dächern am Start (sonst verdeckt)
	cam.global_position = from
	var old_cam = lf.camera
	lf.camera = cam
	var sun_c: Vector3 = LensFlare._sprite(st["sun_dir"], LensFlare.SUN_UNIT * float(st.get("sun_scale", 1.0)))["center"]
	var up = Vector3.UP if absf(sun_c.normalized().y) < 0.99 else Vector3.FORWARD
	cam.look_at(from + sun_c, up)
	await create_timer(0.5).timeout
	var seen = [lf.sight, lf.target, lf.drawn]
	var wall = StaticBody3D.new()
	wall.collision_layer = 1
	var cs = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(40.0, 40.0, 1.0)
	cs.shape = box
	wall.add_child(cs)
	w.add_child(wall)
	wall.global_position = from + sun_c.normalized() * 8.0
	wall.look_at(from, up)
	await _physics(2)
	await create_timer(1.5).timeout
	var hidden = [lf.sight, lf.target, lf.drawn]
	wall.queue_free()
	cam.look_at(from - sun_c, up)
	await create_timer(1.5).timeout
	var away = [lf.sight, lf.drawn]
	LensFlare.enabled = false
	await _frames(2)
	var off = not lf.visible
	LensFlare.enabled = true
	lf.camera = old_cam
	cam.queue_free()
	var d = w.hud.dlg(w.hud.SETTINGS)
	var chk = d.item("Chk_Sunflare") if d != null else null
	var chk_ok = chk is BaseButton and not chk.disabled
	_check("V8 Linsenreflex: Bilder %s / %s; Blick in die Sonne Sicht %.2f (Probe %.2f), %d Flecken; Wand davor %.2f (%.2f), %d; abgewandt %.2f, %d; Einstellung aus unsichtbar %s, Kästchen frei %s" % [
		str(lf.flares_tex != null), str(lf.moon_tex != null), seen[0], seen[1], seen[2], hidden[0], hidden[1], hidden[2], away[0],
		away[1], str(off), str(chk_ok)],
		lf.flares_tex != null and lf.moon_tex != null and seen[1] == 1.0 and seen[0] > 0.9 and seen[2] >= 10
		and hidden[1] == 0.0 and hidden[0] < 0.05 and away[0] < 0.05 and away[1] == 0 and off and chk_ok)
	await _frames(2)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _physics(n: int) -> void:
	for i in n:
		await physics_frame

func _until(cond: Callable, seconds: float = 10.0) -> void:
	var end = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end:
		await process_frame
	await _frames(2)

func _until_ok(cond: Callable, seconds: float) -> bool:
	await _until(cond, seconds)
	return cond.call()

# GFX / Klänge einer Aktion der eigenen Figur (Ereignisse und .att der Angriffspunkte)
func _action_files(w, act: String) -> Array:
	var out = []
	var m = w.player.model
	for e in m.get_meta("action_events", {}).get(act, []):
		if not e["files"].is_empty():
			out.append(str(e["files"][0]))
	for p in m.get_meta("attack_points", {}).get(act, []):
		for g in w.attack_fx.importer.att_gfx(w.attack_fx._att_of(str(p[1]))):
			out.append(g)
	return out

# Von diesen Dateien die, die erst beim Abspielen geladen wurden: [[Datei, ms], ...]
func _late_loads(w, files: Array) -> Array:
	return w.attack_fx.late_loads.filter(func(l): return str(l[0]) in files)

# B11: ein freier NPC-Name (6 - 22 m, kein Gebäude dazwischen; Namen bis 25 m) ist im Bild zu sehen; ein undurchsichtiges Brett auf halbem
# Weg zur Kamera verdeckt ihn ganz -> [Text, ok]
func _name_cover(w) -> Array:
	var cam: Camera3D = w.player.camera
	var size = Vector2(root.get_visible_rect().size)
	var space = w.player.get_world_3d().direct_space_state
	var best = null
	var best_d = INF
	for n in w.npcs.values():
		if n.dead or n.label == null or not n.label.is_visible_in_tree():
			continue
		var p: Vector3 = n.label.global_position
		var d = p.distance_to(cam.global_position)
		if d < 6.0 or d > 22.0 or cam.is_position_behind(p):
			continue
		var s = cam.unproject_position(p)
		if s.x < 100.0 or s.y < 100.0 or s.x > size.x - 100.0 or s.y > size.y - 100.0:
			continue
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, p, 1)).is_empty():
			continue
		if d < best_d:
			best = n
			best_d = d
	if best == null:
		return ["kein freier Name 6 - 22 m im Bild", false]
	var r = _label_rect(cam, best.label, size)
	var on = await _capture()
	best.label.visible = false
	var off = await _capture()
	best.label.visible = true
	var seen = _px_diff(on, off, r)
	# Brett: undurchsichtig, ohne Licht, auf halbem Weg zur Kamera, quer zum Blick
	var board = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = Vector3(4.0, 3.0, 0.05)
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.2, 0.6, 0.9)
	bm.material = mat
	board.mesh = bm
	w.add_child(board)
	var mid = cam.global_position.lerp(best.label.global_position, 0.5)
	board.global_position = mid
	board.look_at(cam.global_position, Vector3.UP)
	var on2 = await _capture()
	best.label.visible = false
	var off2 = await _capture()
	best.label.visible = true
	board.queue_free()
	var hidden = _px_diff(on2, off2, r)
	return ["%s in %.0f m: frei %d Bildpunkte des Namens, hinter einem Brett %d (Bereich %s)" % [best.label.text.replace("\n", " "),
		best_d, seen, hidden, str(r)], seen > 30 and hidden <= 2]

func _capture() -> Image:
	await _frames(2)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

# Bildschirm-Rechteck eines Billboard-Labels (zur Kamera gedreht: Breite / Höhe entlang der Kamera-Achsen)
func _label_rect(cam: Camera3D, l: Label3D, size: Vector2) -> Rect2i:
	var ab = l.get_aabb()
	# feste Bildschirmgröße (fixed_size, pate.gd): der Shader vergrößert die Fläche um die Tiefe vor der Kamera
	var k = -(cam.global_transform.affine_inverse() * l.global_position).z if l.fixed_size else 1.0
	var c = l.global_position + l.global_basis * (ab.get_center() * k)
	var right = cam.global_basis.x.normalized() * ab.size.x * 0.5 * k
	var up = cam.global_basis.y.normalized() * ab.size.y * 0.5 * k
	var lo = Vector2(INF, INF)
	var hi = Vector2(-INF, -INF)
	for corner in [c - right - up, c + right - up, c - right + up, c + right + up]:
		var s = cam.unproject_position(corner)
		lo = lo.min(s)
		hi = hi.max(s)
	lo = lo.clamp(Vector2.ZERO, size - Vector2.ONE)
	hi = hi.clamp(Vector2.ZERO, size - Vector2.ONE)
	return Rect2i(Vector2i(lo), Vector2i(hi - lo) + Vector2i.ONE)

# Bildpunkte, die sich im Rechteck unterscheiden
func _px_diff(a: Image, b: Image, r: Rect2i) -> int:
	var n = 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var ca = a.get_pixel(x, y)
			var cb = b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.1:
				n += 1
	return n

func _shot(shot_name: String) -> void:
	await _frames(3)
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(shots)
	root.get_texture().get_image().save_png(shots.path_join(shot_name + ".png"))

func _check_ok(what: String, ok: bool) -> void:
	_check(what, ok)

func _check(what: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("WELT-TEST: ", "ok      " if ok else "FEHLER  ", what)

func _end(code: int) -> void:
	if ls != null and ls.session != null:
		ls.session.close()
	if ls != null and ls.world != null:
		ls.world.stop_sounds()
		await _frames(3)
	if code == 2:
		print("WELT-TEST FEHLER: Zeitlimit (%d Prüfungen bis dahin)" % checks)
	elif failures == 0:
		print("WELT-TEST OK (%d Prüfungen)" % checks)
	else:
		print("WELT-TEST FEHLER: %d von %d Prüfungen" % [failures, checks])
	quit(code)


# Teleportstein (B31b): Teleporter Gordon (15958, Dienst 41153 "Morgenrotland") ansprechen -> NPC-Fenster mit dem Teleport-
# Dienst (Symbol chuansong.tga, Name; Dienst und Ziele kommen vom Server) vor den Quests; Eintrag -> Teleportfenster
# (Win_Map_Transfer) mit der Weltkarte ohne Zerstörung (Kartenpunkte der Server-Daten), Marke Glutminen (41154, Welt 9);
# Maus darüber -> Ort (Client-Name), Stufe 1, Kosten 10 Kupfer; ohne Geld -> Marke grau, Meldung, Fenster bleibt offen;
# debug_char -> Marke hell; Hinein- / Herauszoomen (Glutminen im eigenen Gebiet); Server: Ziel in anderer Welt ->
# TRANSMIT_WORLD, Ziel nicht in der Liste -> TRANSMIT_INVALID; Klick auf Glutminen -> Figur dort, 10 Kupfer (zuerst Seelenmünzen);
# jetzt zu weit von Gordon -> TRANSMIT_TOO_FAR; mit Teleporterin Helga (20475, Dienst 41154) zurück
var _transfer_done = false
const GORDON = 15958
const HELGA = 20475
# Schwimmen: See östlich vom Start in s9 (Wasserspiegel 79,7 m, Grund ~68,5 m - Server-Geländehöhen)
const SWIM_AT = Vector2(-35.0, 18.0)
var _swim_done = false

# Schwimmen (CECHostPlayer::EstimateMoveEnv / CheckWaterMoveEnv, CECHPWorkMove::Tick_FlySwim): die Figur in den See versetzen
# (Testbefehl debug_pos -> pos_correct: bleibt im Wasser, nicht auf dem Grund), treiben, schwimmen (3 m/s, 游泳前进),
# der Kamera nach abtauchen, X / Leertaste, an der Oberfläche aus dem Wasser springen; Wellen an der Oberfläche, Nebel unter
# Wasser, der zweite Spieler sieht MOVE_SWIM / MOVE_FLOAT, eine schwimmende andere Figur; zurück an Land
func _swim(w, other) -> void:
	var p = w.player
	var back = p.global_position
	var wh: float = w.water.height_at(Vector3(SWIM_AT.x, 0.0, SWIM_AT.y))
	_check("Wasser der Map: %d Bereiche, Spiegel am See %.2f m" % [w.water.areas.size(), wh], w.water.areas.size() == 1
		and absf(wh - 79.70) < 0.05 and w.water.height_at(back) == w.Water.NONE)
	if wh == w.Water.NONE:
		_swim_done = true
		return
	var top = wh - p._surf # Lage der Füße an der Oberfläche (Mensch: 1,3 m eingetaucht)
	var at = Vector3(SWIM_AT.x, top - 2.0, SWIM_AT.y)
	var states = []
	var me = w.my_id
	var watch = func(entries): states.append_array(entries.filter(func(e): return int(e[0]) == me))
	other.net.state_received.connect(watch) # am Ende wieder ab (das Weltbild wird beim Weltwechsel frei)
	var r = await ls.session.debug_pos(at)
	await _until(func(): return p.global_position.distance_to(at) < 0.5, 5.0)
	await _physics(10)
	var ground = p._ground_below()
	var still_anim = p.anim.current_animation if p.anim != null else ""
	_check("im See (debug_pos %s): schwimmt %s, treibt (Zustand %d, %s) 2 m unter der Oberfläche statt auf dem Grund (%.2f, Grund %.2f)" % [
		Proto.text(int(r["code"])), str(p.swimming), p.state, still_anim, p.global_position.y, ground], r["code"] == Proto.Code.OK
		and p.swimming and p.state == Proto.MOVE_FLOAT and still_anim.begins_with("游泳站立_") and absf(p.global_position.y - at.y) < 0.3
		and ground < at.y - 1.0)
	_check("Welle an der Oberfläche um die treibende Figur (人物游动水圈)", w.waves.waves_of(p).has("still"))
	# geradeaus mit der Kamera wie von sich aus (17° hinab, unter SWIM_DIVE_FROM): 3 m/s, Tiefe bleibt
	p.cam_pitch.rotation.x = -0.3
	await _physics(3)
	var a = p.global_position
	var t0 = Time.get_ticks_msec()
	_key(KEY_W, true)
	await create_timer(1.0).timeout
	var swim_state = p.state
	var swim_anim = p.anim.current_animation if p.anim != null else ""
	var wave_move = w.waves.waves_of(p).has("move")
	_key(KEY_W, false)
	var secs = (Time.get_ticks_msec() - t0) / 1000.0
	await _physics(3)
	var b = p.global_position
	var flat = Vector2(b.x - a.x, b.z - a.z).length()
	_check("W schwimmt (Zustand %d, %s): %.2f m in %.2f s (höchstens 3 m/s), Tiefe %.2f -> %.2f, Welle 人物游动水波 %s" % [swim_state,
		swim_anim, flat, secs, a.y, b.y, str(wave_move)], swim_state == Proto.MOVE_SWIM and swim_anim.begins_with("游泳前进_")
		and flat > 1.5 and flat <= Proto.SWIM_SPEED * secs + 0.2 and absf(b.y - a.y) < 0.2 and wave_move)
	_check("losgelassen: treibt wieder (Zustand %d)" % p.state, p.state == Proto.MOVE_FLOAT)
	# Blick steil nach unten (57°): taucht ab (DEST_PUSH: der Neigung der Kamera nach, ab 25°), die Figur neigt sich
	p.cam_pitch.rotation.x = -1.0
	await _physics(2)
	_key(KEY_W, true)
	await create_timer(0.8).timeout
	var pitch = p.model.rotation.x
	_key(KEY_W, false)
	await _physics(3)
	var c = p.global_position
	_check("Blick steil nach unten + W taucht ab (%.2f -> %.2f), Figur geneigt %.2f rad" % [b.y, c.y, pitch], c.y < b.y - 0.5 and pitch > 0.2)
	# Kamera unter Wasser: Nebel unter Wasser der Gegend
	p.cam_pitch.rotation.x = 0.5
	await _frames(4)
	var cam_under = w.water.under(p.camera.global_position)
	_check("Kamera unter dem Spiegel (%.2f): Nebel unter Wasser %s" % [p.camera.global_position.y, str(w.fog._under if w.fog != null else "-")],
		cam_under and w.fog != null and w.fog._under)
	p.cam_pitch.rotation.x = -0.3
	# X hinab, Leertaste hinauf - bis knapp unter die Oberfläche (CanTakeOffWater: dort springt die Leertaste)
	var d0 = p.global_position.y
	_key(KEY_X, true)
	await create_timer(0.5).timeout
	_key(KEY_X, false)
	await _physics(3)
	var d1 = p.global_position.y
	_key(KEY_SPACE, true)
	await create_timer(4.0).timeout
	_key(KEY_SPACE, false)
	await _physics(3)
	var d2 = p.global_position.y
	_check("X taucht ab (%.2f -> %.2f), Leertaste steigt bis knapp unter die Oberfläche (%.2f, Oberfläche %.2f)" % [d0, d1, d2, top],
		d1 < d0 - 0.5 and d2 <= top + 0.01 and d2 >= top - p.SWIM_ENTER - 0.4 and p.swimming)
	# an der Oberfläche: Leertaste springt aus dem Wasser, danach schwimmt sie wieder
	_key(KEY_SPACE, true)
	await _physics(3)
	var jumped = p.state == Proto.MOVE_JUMP and not p.swimming
	_key(KEY_SPACE, false)
	await _until(func(): return p.swimming, 4.0)
	await create_timer(0.8).timeout
	_check("Leertaste an der Oberfläche springt aus dem Wasser (%s), zurück im Wasser %s (%.2f, höchstens %.2f)" % [str(jumped),
		str(p.swimming), p.global_position.y, top], jumped and p.swimming and p.global_position.y <= top + 0.01)
	await _until(func(): return states.any(func(e): return int(e[5]) == Proto.MOVE_SWIM) and states.any(func(e): return int(e[5]) == Proto.MOVE_FLOAT), 3.0)
	_check("der zweite Spieler sieht Schwimmen und Treiben (STATE %s)" % str(states.map(func(e): return int(e[5])).slice(-6)),
		states.any(func(e): return int(e[5]) == Proto.MOVE_SWIM) and states.any(func(e): return int(e[5]) == Proto.MOVE_FLOAT))
	# eine andere Figur schwimmt (Zustand vom Server): 游泳前进, dann wieder Stehen
	var rp = w.remotes.values()[0] if not w.remotes.is_empty() else null
	var opos: Vector3 = other.get_meta("pos")
	other.send_move(opos, 0.0, Proto.MOVE_SWIM)
	await _until(func(): return rp != null and rp.state == Proto.MOVE_SWIM, 3.0)
	await _frames(3)
	var r_anim = rp.anim.current_animation if rp != null and rp.anim != null else ""
	other.send_move(opos, 0.0, Proto.MOVE_STAND)
	await _until(func(): return rp != null and rp.state == Proto.MOVE_STAND, 3.0)
	_check("andere Figur schwimmt: %s" % r_anim, r_anim.begins_with("游泳前进_"))
	# zurück an Land: läuft wieder, aufrecht, keine Wellen
	await ls.session.debug_pos(back)
	await _until(func(): return p.global_position.distance_to(back) < 1.0, 5.0)
	await _physics(10)
	await _frames(2)
	_check("zurück an Land: läuft (schwimmt %s, Zustand %d), aufrecht (%.2f), keine Wellen %s" % [str(p.swimming), p.state,
		p.model.rotation.x, str(w.waves.waves_of(p).keys())], not p.swimming and p.state == Proto.MOVE_STAND
		and absf(p.model.rotation.x) < 0.01 and w.waves.waves_of(p).is_empty() and w.fog != null and not w.fog._under)
	other.net.state_received.disconnect(watch)
	_swim_done = true

const SVC_MORGENROT = 41153
const SVC_GLUT = 41154
const SVC_OSLOK = 41155 # Welt 10
func _transfer(w) -> void:
	var h = w.hud
	var s = w.session
	var corrections = _corrections
	var gid = _npc_of(w, GORDON)
	if gid == 0:
		_check("Teleporter Gordon (%d) in Sicht" % GORDON, false)
		return
	w.talk_to(gid)
	await _until(func(): return h.npc_open(), 40.0)
	# der Dienst kommt mit der Antwort des Servers (npc_services): in den Client-Daten hat Gordon keinen Teleport-Dienst
	await _until(func(): return not h.npc_entries.is_empty() and str(h.npc_entries[0].get("kind")) == "transmit", 3.0)
	var entries: Array = h.npc_entries
	var e0: Dictionary = entries[0] if not entries.is_empty() else {}
	var list = h.dlg(h.NPC).item("Lst_Main") as ItemList
	_check("Teleporter Gordon: NPC-Fenster, erster Eintrag Teleport-Dienst '%s' (%s, vom Server) mit Symbol %s, Zeile 1 '%s', danach %d Quest-Einträge" % [
		str(e0.get("title", "")), str(e0.get("id", "-")), str(e0.get("icon") != null), list.get_item_text(0) if list != null and list.item_count > 0 else "-",
		entries.size() - 1], h.npc_open() and str(e0.get("kind")) == "transmit" and int(e0.get("id", 0)) == SVC_MORGENROT and e0.get("icon") != null
		and str(e0.get("title", "")) != "" and list != null and list.get_item_text(0) == str(e0["title"]) and list.get_item_icon(0) != null)
	h._on_npc_list(0)
	await _frames(2)
	var v = h._transfer_view
	var d = h.dlg(h.TRANSFER)
	if not h.transfer_open() or v == null or d == null:
		_check("Teleportfenster offen", false)
		return
	var level = int(h.stats.get("level", 1))
	var glut = func(): return v.marks.filter(func(m): return int(m["id"]) == SVC_GLUT)
	var g: Array = glut.call()
	var img = d.item("Img_Map")
	var world_tex: Texture2D = img.texture if img is TextureRect else null
	var restored = h.TRANSFER_WORLD_RESTORED % h.language
	# Gordons Dienst hat in den Server-Daten einen Punkt auf der Weltkarte (665 | 622): Fenster öffnet wie im Original mit der
	# Weltkarte - der wiederhergestellten ohne die rote Zerstörung, wenn es sie gibt
	_check("Teleportfenster offen, NPC-Fenster zu: Weltkarte %s (%s), eigener Teleporter bei %s, %d Ziele; Glutminen %s (Kartenpunkt der Server-Daten)" % [
		str(world_tex.get_size()) if world_tex != null else "-", world_tex.resource_path if world_tex != null else "-", str(v.host_at.round()),
		v.marks.size(), str(g[0]["at"].round()) if not g.is_empty() else "fehlt"], not h.npc_open() and w.transfer_npc == gid
		and h.transfer_zone == -1 and world_tex != null and world_tex.get_size() == Vector2(960, 960)
		and (world_tex.resource_path == restored or not ResourceLoader.exists(restored)) and v.host_at.x >= 0.0 and v.marks.size() > 10
		and g.size() == 1 and g[0]["at"].distance_to(Vector2(721, 667) * v.size / world_tex.get_size()) < 1.0)
	if g.is_empty():
		h.close_transfer()
		return
	var gi = v.marks.find(g[0])
	h._transfer_hover(gi)
	_check("Maus über Glutminen: '%s' / '%s' / '%s' (Name aus den Client-Daten, Stufe und Kosten vom Server)" % [d.get_text("Txt_Place"),
		d.get_text("Txt_Lv"), d.get_text("Txt_Money")], d.is_shown("Txt_Place") and d.is_shown("Img_Map_Back")
		and d.get_text("Txt_Place") == str(g[0]["t"]["name"]) and str(g[0]["t"]["name"]) != "Hearth Village (Dwarf)"
		and d.get_text("Txt_Lv").ends_with(" 1") and d.get_text("Txt_Money") != "" and not "%" in d.get_text("Txt_Money"))
	# Punktlinie (B31e, CDlgMapTransfer::RenderHintEffect): von der Marke unter der Maus zum eigenen Teleporter alle 6 Pixel
	var dots: PackedVector2Array = v.dot_points(g[0]["at"], v.host_at)
	var span = maxf(absf(v.host_at.x - g[0]["at"].x), absf(v.host_at.y - g[0]["at"].y))
	var with_hints = v.marks.filter(func(m): return not m.get("hints", []).is_empty()).size()
	_check("Punktlinie Glutminen -> eigener Teleporter: Marke %d unter der Maus, %d Punkte über %d Pixel (dotline.tga %s), Ziele mit Weiterverbindungen %d" % [
		v.hover, dots.size(), roundi(span), str(v.dot_self != null), with_hints], v.hover == gi and v.dot_self != null and v.dot != null
		and dots.size() == int(floor((span - 1.0) / 6.0)) + 1 and dots[0] == g[0]["at"])
	# ohne Geld: Marke grau, Vorprüfung meldet es, Fenster bleibt offen
	var r = await s.debug_char(level, 0, 0)
	await _until(func(): return int(h.stats.get("money", -1)) == 0 and int(h.stats.get("bind_money", -1)) == 0, 5.0)
	g = glut.call()
	var before = h.chat_lines.size()
	h._transfer_click(v.marks.find(g[0]))
	await _frames(2)
	var said = h.chat_lines.slice(before)
	_check("ohne Geld (debug_char %s): Glutminen grau %s, Klick -> Vorprüfung meldet %s, Fenster bleibt offen" % [str(r.get("code")),
		str(g[0]["grey"]), str(said)], g[0]["grey"] and h.transfer_open() and said.size() == 1)
	r = await s.debug_char(20, 1000, 4)
	await _until(func(): return int(h.stats.get("level", 0)) == 20 and int(h.stats.get("bind_money", -1)) == 4, 5.0)
	g = glut.call()
	_check("Geld und Stufe 20 (debug_char %s): Glutminen-Marke hell" % str(r.get("code")), not g.is_empty() and not g[0]["grey"])
	# Mindeststufe der Gebiete (B31e, aus den Monstern der Server-Spawns): Kalaires 10, Meer der Vergänglichkeit 20, Schlafender
	# Dschungel 60 - mit Stufe 20 die ersten hell, Dschungel grau und rot
	var lv_seen = []
	var lv_ok = true
	for want in [[7622, 10, false], [17707, 20, false], [27608, 60, true]]:
		var mk: Array = v.marks.filter(func(m): return int(m["id"]) == want[0])
		if mk.is_empty():
			lv_ok = false
			continue
		h._transfer_hover(v.marks.find(mk[0]))
		lv_seen.append("%s: '%s' grau %s" % [mk[0]["t"]["name"], d.get_text("Txt_Lv"), str(mk[0]["grey"])])
		lv_ok = lv_ok and d.get_text("Txt_Lv").ends_with(" %d" % want[1]) and mk[0]["grey"] == want[2]
	_check("Mindeststufen der Ziele (Stufe 20): %s" % ", ".join(lv_seen), lv_ok and lv_seen.size() == 3)
	var chain: Array = h._transfer_chain()
	h._on_transfer_command("Btn_Return")
	var z1 = h.transfer_zone
	var here = glut.call()
	var zone_host: Vector2 = v.host_at
	h._on_transfer_command("Btn_ReturnUp")
	var z2 = h.transfer_zone
	_check("Kristalltransport '%s'; Hineinzoomen -> Gebiet %d (Glutminen dort %s, eigener Teleporter %s), Herauszoomen -> %d (Zoomstufen %s)" % [
		d.get_text("Btn_1"), z1, str(here[0]["at"].round()) if not here.is_empty() else "fehlt", str(zone_host.round()), z2, str(chain)],
		chain.size() >= 2 and z1 == chain[1] and here.size() == 1 and zone_host.x >= 0.0 and z2 == -1
		and d.get_text("Btn_1") != "MAP_TRANSFER_CRYSTAL")
	# Ziel in einer Welt, deren Map dieser Client nicht umgewandelt hat (Dorf Oslok, s10; der Server hätte sie): Meldung, keine
	# Anfrage, die Figur bleibt
	var before_pos: Vector3 = w.player.global_position
	var lines0 = h.chat_lines.size()
	var bind_before = int(h.stats.get("bind_money", -1))
	var oslok: Array = v.marks.filter(func(m): return int(m["id"]) == SVC_OSLOK)
	if not oslok.is_empty():
		h._transfer_click(v.marks.find(oslok[0]))
	await _frames(5)
	var said_map = h.chat_lines.slice(lines0)
	var stayed = w.player.global_position.distance_to(before_pos) < 0.5 and w.ready_in_world and int(h.stats.get("bind_money", -1)) == bind_before \
		and h.transfer_open() and w.transfer_npc == gid and not oslok.is_empty()
	r = await s.transmit(gid, SVC_MORGENROT)
	var code_invalid = int(r.get("code", -1))
	_check("Dorf Oslok (s10, hier nicht umgewandelt): Meldung %s, keine Anfrage (Figur und Geld bleiben: %s); Server: eigener Dienst nicht in der Liste -> %d" % [
		str(said_map), str(stayed), code_invalid], said_map.size() == 1 and "s10" not in str(said_map) and stayed
		and code_invalid == Proto.Code.TRANSMIT_INVALID)
	h._transfer_hover(v.marks.find(glut.call()[0]))
	await _shot("22_transfer")
	var gold0 = int(h.stats.get("money", 0))
	var bind0 = int(h.stats.get("bind_money", 0))
	h._transfer_click(v.marks.find(glut.call()[0]))
	var dest = Vector2(210.37, -197.41) # Ort von 41154 in den Server-Daten
	var flat = func(): return Vector2(w.player.global_position.x, w.player.global_position.z)
	await _until(func(): return flat.call().distance_to(dest) < 2.0, 5.0)
	await _until(func(): return int(h.stats.get("bind_money", -1)) != bind0, 3.0)
	await _physics(10)
	_check("Klick auf Glutminen: Fenster zu %s, Figur bei %s (Ziel %s), Seelenmünzen %d -> %d, Goldmünzen %d -> %d" % [
		str(not h.transfer_open()), str(flat.call().round()), str(dest.round()), bind0, int(h.stats.get("bind_money", 0)), gold0,
		int(h.stats.get("money", 0))], not h.transfer_open() and flat.call().distance_to(dest) < 2.0
		and int(h.stats.get("bind_money", -1)) == 0 and int(h.stats.get("money", -1)) == gold0 - 6)
	r = await s.transmit(gid, SVC_GLUT)
	var code_far = int(r.get("code", -1))
	await _until(func(): return _npc_of(w, HELGA) != 0, 5.0)
	var hid = _npc_of(w, HELGA)
	r = await s.transmit(hid, SVC_MORGENROT) if hid != 0 else {"code": -1}
	var home = Vector2(-188.68, 64.7)
	await _until(func(): return flat.call().distance_to(home) < 2.0, 5.0)
	_check("jetzt zu weit von Gordon -> %d; mit Teleporterin Helga zurück nach Morgenrotland -> %s, Figur bei %s" % [code_far,
		str(r.get("code")), str(flat.call().round())], code_far == Proto.Code.TRANSMIT_TOO_FAR and int(r.get("code", -1)) == Proto.Code.OK
		and flat.call().distance_to(home) < 2.0)
	_corrections = corrections # der Teleport versetzt per pos_correct (erwartet)
	_transfer_done = true

# Objekt-ID des ersten sichtbaren NPCs der Vorlage tid, 0 ohne
func _npc_of(w, tid: int) -> int:
	for id in w.npcs:
		if int(w.npcs[id].tid) == tid:
			return id
	return 0

# Weltwechsel (B31c): von Teleporter Gordon (s9) nach "Tal des Mondes" (44894, Server-Welt 31 = s31) über den Ablauf des
# Clients (world_screen _on_transmit -> login_screen change_world): neue Map ohne neue Anmeldung, Figur am Ziel; mit dem
# Werwolf-Teleporter (44893, Dienst 44894) zurück nach Morgenrotland (41153, s9)
var _world_done = false
const SVC_ECLIPSE = 44894
const LYCAN = 44893
func _world_change(ls) -> void:
	var corrections = _corrections
	var w = ls.world
	await _until(func(): return _npc_of(w, GORDON) != 0, 10.0)
	var gid = _npc_of(w, GORDON)
	if gid == 0:
		_check("Weltwechsel: Teleporter Gordon in Sicht", false)
		return
	var hops = [[w, gid, SVC_ECLIPSE, "s31", Vector2(-294.486, 244.987), "Tal des Mondes"],
		[null, 0, SVC_MORGENROT, "s9", Vector2(-188.68, 64.7), "Morgenrotland"]]
	for hop in hops:
		var old = ls.world
		var old_id = old.get_instance_id() # die alte Welt wird beim Wechsel freigegeben: nur ihre ID merken
		var npc: int = hop[1]
		if npc == 0:
			await _until(func(): return _npc_of(ls.world, LYCAN) != 0, 10.0)
			npc = _npc_of(ls.world, LYCAN)
		var t0 = Time.get_ticks_msec()
		old.transfer_npc = npc
		old._transfer_shown = {}
		await old._on_transmit(int(hop[2]))
		old = null
		await _until(func(): return ls.world != null and ls.world.get_instance_id() != old_id and ls.world.ready_in_world, 90.0)
		await _physics(10)
		var nw = ls.world
		var changed = nw != null and nw.get_instance_id() != old_id
		var at = Vector2(nw.player.global_position.x, nw.player.global_position.z) if nw != null and nw.player != null else Vector2(INF, INF)
		_check("Weltwechsel nach %s: neue Welt %s, Map %s, angemeldet %s, Figur bei %s (Ziel %s), %d ms" % [hop[5],
			str(changed), nw.map_name if nw != null else "-", str(ls.state == LoginScreen.State.IN_WORLD),
			str(at.round()), str(hop[4].round()), Time.get_ticks_msec() - t0], changed and nw.ready_in_world
			and nw.map_name == hop[3] and ls.state == LoginScreen.State.IN_WORLD and at.distance_to(hop[4]) < 3.0
			and nw.hud != null and int(nw.hud.stats.get("level", 0)) == 20)
		if not changed:
			return
		# V12: Weltwechsel mit Skin 1 / 2 -> Win_LoadingGame1 (Kompass), Bild des Zielgebiets, rote Marken (PosImage) mittig
		# am Ende der Füllung beider Balken (Prgs_loading2 füllt von rechts); Abweichung in Pixeln
		var ld = nw._loading
		var marks = []
		for bar in ["Prgs_Loading1", "Prgs_loading2"]:
			var b = ld.item(bar) if ld != null else null
			var m = b.get_node_or_null("PosImage") if b != null else null
			var fill = floorf(b.size.x * b.value / b.max_value) if b != null else 0.0
			var end = (fill if bar == "Prgs_Loading1" else b.size.x - fill) if b != null else 0.0
			marks.append(m.position.x + m.size.x / 2.0 - end if m != null else INF)
		var want_img = LoadingScreen.image_for(load(FILES).new(str(ls.settings.value("data_root"))), LoadingScreen._script_dir(
			load(FILES).new(str(ls.settings.value("data_root"))), ls.language), int(nw.info.get("world", -1)), hop[3], hop[4])
		_check("Ladebildschirm beim Wechsel nach %s: %s, Bild %s (erwartet %s), Marken am Balkenende %s" % [hop[3],
			str(ld.name) if ld != null else "-", nw._load_screen.image, want_img, str(marks)], ld != null
			and str(ld.name) == "Win_LoadingGame1" and nw._load_screen.image == want_img and want_img.to_lower().begins_with("maploading")
			and ld.item("Img_Center") != null and marks.all(func(d): return absf(d) <= 1.0)
			and ld.item("Prgs_Loading1").value > 50.0)
		if hop[3] == "s31":
			# B11: das Wasser spiegelt Himmel / Nebel der Gegend (Tag / Nacht), statt fest türkis zu leuchten
			await _frames(2)
			var wm: Array = nw.water_materials()
			var fc: Array = nw.fog.current() if nw.fog != null else []
			var sky = wm[0].get_shader_parameter("sky_color") if not wm.is_empty() else null
			var want = Vector3(fc[2].r, fc[2].g, fc[2].b) if not fc.is_empty() else Vector3(-1, -1, -1)
			_check("Wasser in s31: %d Material(ien), Spiegelung %s = Nebel der Gegend %s" % [wm.size(), str(sky), str(want)],
				not wm.is_empty() and sky is Vector3 and (sky as Vector3).is_equal_approx(want))
			await _shot("23_world_change")
	_corrections = corrections # der Weltwechsel setzt die Figur absichtlich um
	_world_done = true

# Autoroute über Teleporter (B31d, Weltkarte B31e): Gebietskarte "Heraus" vom obersten Gebiet -> Weltkarte ohne Teleportsteine
# (die zeigt nur das Fenster am Teleport-NPC) mit den Gebieten aus data\domain.dat; Maus über "Tal des Mondes" -> weißer Umriss
# und Name, Klick -> Karte von s31; Klick dort an den Stein -> Reise mit einem Sprung (Gordon -> s31); dann travel_to von s31 zu
# einem Punkt beim Menschen-Start in s9 (Werwolf-Teleporter -> Gordon, dann zu Fuß); zuletzt Klick auf die eigene Karte bei
# Glutminen (470 m) -> zu Gordon und Teleport in derselben Welt statt des langen Fußwegs, ein naher Punkt -> zu Fuß
var _travel_done = false
func _travel(ls) -> void:
	var corrections = _corrections
	var w = ls.world
	var h = w.hud
	await _until(func(): return not h.transmit_services.is_empty(), 10.0)
	await _until(func(): return _npc_of(w, GORDON) != 0, 10.0)
	h.open_midmap()
	await _frames(2)
	for _i in 4:
		if h.midmap_world:
			break
		h._on_midmap_command("Btn_ReturnUp")
	await _frames(2)
	var d = h.dlg(h.MIDMAP)
	var img = d.item("Img_MidMap") as TextureRect
	var tex: Texture2D = img.texture if img != null else null
	var moon: Array = h.world_regions.filter(func(r): return str(r["map"]) == "s31")
	var none_s0 = h.world_regions.all(func(r): return not str(r["map"]) in ["s0", "s30"])
	var lists_empty = h._midmap_npc_rows.is_empty() and h._midmap_monsters().is_empty()
	_check("Gebietskarte -> Heraus -> Weltkarte %s (%s) ohne Teleportsteine (%d Marken), %d Gebiete %s (ohne Niemandsland / Frostwindtal: %s), Listen leer %s, Tal des Mondes %s" % [
		str(h.midmap_world), tex.resource_path if tex != null else "-", h._midmap_view.marks.size(), h.world_regions.size(),
		str(h.world_regions.map(func(r): return str(r["label"]))), str(none_s0), str(lists_empty),
		str(moon[0]["label"]) if not moon.is_empty() else "fehlt"], h.midmap_world and tex != null and tex.get_size() == Vector2(1024, 1024)
		and (tex.resource_path == h.MIDMAP_WORLD_RESTORED % h.language or not ResourceLoader.exists(h.MIDMAP_WORLD_RESTORED % h.language))
		and h._midmap_view.marks.is_empty() and h.world_regions.size() == 17 and none_s0 and lists_empty and not moon.is_empty())
	# Umrisse (domain.dat) im Rahmen der Weltkarte worldmap.dds: Polar-Grenzland und Sanktuarium ragen nicht mehr hinaus
	var outside = h.world_regions.filter(func(r): return not Rect2(Vector2(-2, -2), tex.get_size() + Vector2(4, 4)).encloses(
		Rect2((r["poly"] as PackedVector2Array)[0], Vector2.ZERO).expand(_poly_max(r["poly"])).expand(_poly_min(r["poly"]))))
	_check("Umrisse aller Gebiete im Bild der Weltkarte %s (draußen: %s)" % [str(tex.get_size()), str(outside.map(func(r): return r["label"]))],
		outside.is_empty())
	if moon.is_empty():
		return
	var k: Vector2 = h._midmap_view.size / tex.get_size()
	var mid = Vector2.ZERO
	for p in moon[0]["poly"]:
		mid += p
	mid = mid / (moon[0]["poly"] as PackedVector2Array).size() * k
	h._midmap_hover(mid)
	var hover = d.get_text("Lab_Coordinate")
	var outline = h._midmap_view.region.size()
	h._midmap_hover(Vector2(2, 2)) # Meer oben links: kein Gebiet
	var off_text = d.get_text("Lab_Coordinate")
	var off_line = h._midmap_view.region.size()
	h._midmap_hover(mid)
	await _shot("24_world_regions")
	# Gebiet zu hoher Stufe (Schlafender Dschungel, s4): Klick in seine Karte -> "Erreiche Level %d, um diese Karte zu
	# betreten." statt "anderes Gebiet" (Wunsch des Spielers; die Stufe zuerst, auch wenn der Client die Map nicht hat); Stufe =
	# die kleinste der Teleportziele in s4
	var jungle = h.world_regions.filter(func(r): return str(r["map"]) == "s4")
	var need = 1 << 30
	for s in h.transmit_services.values():
		if str(s.get("map", "")) == "s4" and int(s.get("uc", 0)) == 0 and int(s.get("trade", 0)) != h.TRADE_ONLY:
			need = mini(need, int(s.get("level", 0)))
	var lines_jungle = h.chat_lines.size()
	if not jungle.is_empty():
		h.show_midmap_region(h.world_regions.find(jungle[0]))
		await _frames(2)
		h._midmap_click(h._midmap_view.size / 2.0)
		await _until(func(): return h.chat_lines.size() > lines_jungle, 5.0)
	var said = h.chat_lines.slice(lines_jungle).map(func(l): return Hud_plain(l))
	var want = h.texts()["level_low"] % need
	_check("Klick in die Karte von %s (Stufe %d, Figur %d): Meldung '%s' (%s), keine Reise" % [str(jungle[0]["label"]) if not jungle.is_empty()
		else "s4 fehlt", need, int(h.stats.get("level", 1)), want, str(said)], not jungle.is_empty() and need > int(h.stats.get("level", 1))
		and need < (1 << 30) and said.any(func(l): return l.contains(want)) and ls.travel.is_empty() and not w.routing())
	h.open_midmap()
	await _frames(2)
	for _i in 4:
		if h.midmap_world:
			break
		h._on_midmap_command("Btn_ReturnUp")
	await _frames(2)
	h._midmap_click(mid)
	await _frames(2)
	var shown_img = (d.item("Img_MidMap") as TextureRect).texture
	_check("Maus über Tal des Mondes: Name '%s', Umriss %d Punkte (daneben '%s' / %d); Klick -> Karte der Welt %d Gebiet %d, Titel '%s', 'Heraus' %s" % [
		hover, outline, off_text, off_line, h.midmap_world_id, h.midmap_zone, d.get_text("Title"), str(not (d.item("Btn_ReturnUp") as BaseButton).disabled)],
		hover == str(moon[0]["label"]) and hover != "" and outline >= 3 and off_text == "" and off_line == 0 and not h.midmap_world
		and h.midmap_world_id == int(moon[0]["world"]) and h.midmap_world_id != h.map_world_id and h.midmap_zone == int(moon[0]["zone"])
		and shown_img != null and shown_img != tex and not (d.item("Btn_ReturnUp") as BaseButton).disabled)
	# Klick auf die Karte von s31 beim Stein Tal des Mondes (Ort aus den Server-Daten)
	var stone: Dictionary = h.transmit_services.get(SVC_ECLIPSE, {})
	var spos: Array = stone.get("pos", [0, 0, 0])
	var px: Vector2 = h.world_to_midmap(Vector2(float(spos[0]), float(spos[2])))
	var goal = h.midmap_to_world(px)
	var old_id = w.get_instance_id()
	var t0 = Time.get_ticks_msec()
	h._midmap_click(px)
	# Plan sofort ablesen (das Netz ist schon geholt): der kurze Weg zu Gordon verbraucht den Sprung gleich
	var planned: Array = ls.travel.get("hops", []).duplicate()
	var started = not ls.travel.is_empty() and not h.midmap_open()
	w = null
	h = null
	await _until(func(): return ls.world != null and ls.world.get_instance_id() != old_id and ls.world.ready_in_world, 90.0)
	await _until(func(): return ls.world != null and ls.world.ready_in_world and ls.travel.is_empty() and not ls.world.routing(), 20.0)
	await _physics(10)
	var nw = ls.world
	var at = Vector2(nw.player.global_position.x, nw.player.global_position.z) if nw != null and nw.player != null else Vector2(INF, INF)
	_check("Klick auf die Karte von s31 beim Stein (%s): Reise geplant %s (%d Sprung über %s), jetzt Map %s, Figur bei %s, %d ms" % [
		str(goal.round()), str(started), planned.size(), str(planned.map(func(hp): return "%s %d -> %s" % [hp["map"], hp["tid"], hp["to"]])),
		nw.map_name if nw != null else "-", str(at.round()), Time.get_ticks_msec() - t0], started and planned.size() == 1
		and int(planned[0]["tid"]) == GORDON and nw != null and nw.map_name == "s31" and at.distance_to(goal) < 4.0)
	if nw == null or nw.map_name != "s31":
		return
	# zurück: travel_to zu einem Punkt 40 m vom Teleporter Gordon (s9) - Werwolf-Teleporter, Weltwechsel, zu Fuß weiter
	await _until(func(): return _npc_of(nw, LYCAN) != 0, 10.0)
	var target = Vector3(-150.0, 102.0, 40.0)
	old_id = nw.get_instance_id()
	t0 = Time.get_ticks_msec()
	nw.travel_to("s9", target, "Menschen-Start")
	planned = ls.travel.get("hops", []).duplicate()
	nw = null
	await _until(func(): return ls.world != null and ls.world.get_instance_id() != old_id and ls.world.ready_in_world, 90.0)
	await _until(func(): return ls.world != null and ls.world.ready_in_world and ls.travel.is_empty() and not ls.world.routing(), 40.0)
	await _physics(10)
	nw = ls.world
	at = Vector2(nw.player.global_position.x, nw.player.global_position.z) if nw != null and nw.player != null else Vector2(INF, INF)
	_check("travel_to s9 (%d Sprung über %s): jetzt Map %s, Figur bei %s (Ziel %s), %d ms" % [planned.size(),
		str(planned.map(func(hp): return "%s %d -> %s" % [hp["map"], hp["tid"], hp["to"]])), nw.map_name if nw != null else "-",
		str(at.round()), str(Vector2(target.x, target.z).round()), Time.get_ticks_msec() - t0], planned.size() == 1
		and int(planned[0]["tid"]) == LYCAN and nw != null and nw.map_name == "s9" and at.distance_to(Vector2(target.x, target.z)) < 3.0)
	if nw == null or nw.map_name != "s9":
		return
	# Klick auf die eigene Karte (B31e): bei Glutminen -> zu Gordon (40 m) und Teleport in derselben Welt statt 470 m zu Fuß
	var h9 = nw.hud
	await _until(func(): return _npc_of(nw, GORDON) != 0, 10.0)
	h9.open_midmap()
	await _frames(2)
	var glut = Vector2(215.0, -190.0)
	var gpx = h9.world_to_midmap(glut)
	var map_goal = h9.midmap_to_world(gpx)
	old_id = nw.get_instance_id()
	t0 = Time.get_ticks_msec()
	var lines_glut = h9.chat_lines.size()
	h9._midmap_click(gpx)
	await _frames(1)
	planned = ls.travel.get("hops", []).duplicate()
	await _until(func(): return ls.travel.is_empty() and not nw.routing(), 40.0)
	await _physics(10)
	at = Vector2(nw.player.global_position.x, nw.player.global_position.z)
	_check("Klick auf die eigene Karte bei Glutminen %s: %d Sprung über %s (gleiche Welt), Figur bei %s, noch dieselbe Welt %s, %d ms; Chat %s" % [
		str(map_goal.round()), planned.size(), str(planned.map(func(hp): return "%s %d -> %s %d" % [hp["map"], hp["tid"], hp["to"], hp["target"]])),
		str(at.round()), str(ls.world != null and ls.world.get_instance_id() == old_id), Time.get_ticks_msec() - t0,
		str(h9.chat_lines.slice(lines_glut).map(func(l): return Hud_plain(l)))], planned.size() == 1
		and int(planned[0]["tid"]) == GORDON and int(planned[0]["target"]) == SVC_GLUT and str(planned[0]["to"]) == "s9"
		and ls.world != null and ls.world.get_instance_id() == old_id and at.distance_to(map_goal) < 3.0)
	# ein naher Punkt (Ankunft von Glutminen, rund 9 m): zu Fuß, ohne Reise
	h9.close_midmap()
	var near = Vector2(210.37, -197.41)
	nw.travel_to("s9", Vector3(near.x, NAN, near.y), "nah")
	var walking = nw.routing() and ls.travel.is_empty()
	await _until(func(): return not nw.routing(), 20.0)
	at = Vector2(nw.player.global_position.x, nw.player.global_position.z)
	_check("naher Punkt: zu Fuß ohne Teleporter (Route %s, Reise leer), angekommen %s" % [str(walking), str(at.round())],
		walking and at.distance_to(near) < 2.0)
	_corrections = corrections
	_travel_done = true
