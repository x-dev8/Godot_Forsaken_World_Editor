extends Node3D

# ====================================================
# Spielwelt des Clients (Fahrplan Schritt 6): Map laden, eigene Figur, andere Spieler.
# Laden mit dem Ladebildschirm des Spiels (loading_screen.gd, Video-Fahrplan V12: Dialog je Eintritt / Weltwechsel und Skin,
# Bild des Zielgebiets mit farbiger Einblendung, Tipp aus LoadingTips.lua, beide Fortschrittsbalken):
#   1. Map-Szene aus dem Import des Plugins (Leiste ECM-GFX-MAP): <maps_root>/<map>/<map>.tscn;
#      fehlt ihr das Licht (Import vor dem 2.11.), kommt es aus den Spieldaten (angelica_world.gd
#      build_light), sonst ein Standardlicht - ohne Licht wären Figuren und NPCs schwarz;
#      auf dem Haupt-Thread geladen (~1 s für s9; geladen in einem Thread blockierte das Laden der
#      vielen GFX-Skripte der Szene einmal den ganzen Prozess)
#   2. Kollision: Terrain-Flächen der Szene als Dreiecksnetz; Gebäude wie im Original (CECOrnament / CECBrushMan, Bug-Fahrplan
#      B2): die Kollisions-Hüllen aller Gebäude-Dateien, die die Map nennt (auch "nur Kollision", z.B. Höhlenwände und
#      -böden), Plugin angelica_buildings.gd collision_faces - in einem Thread (~1,5 s); fehlt die Gebäude-Liste, die
#      map.bht des Servers (Server/data/<Server-Ordner>/map.bht, brushes.gd; in s9 fehlen ihr ~850 Hüllen der Zwergenstadt)
#   3. eigene Figur (angelica_player.gd mit Lauf-Animationen, local_player.gd) an die Position vom
#      Server, dann world_ready
# In der Welt: eigene Position 10 / s an den Server (nur bei Änderung, sonst jede Sekunde), STATE
# und player_enter / player_leave für die anderen (remote_player.gd), pos_correct setzt zurück.
# NPCs und Monster: npc_enter / npc_move / npc_leave (world_npc.gd); Namen, Farben und Modelle
# aus npc_data.gd (elements.data in der Sprache des Clients, Modelle aus dem Map-Import). Ist ein
# Modell nicht importiert (Map vor Schritt 7 importiert), baut der Client es aus den Spieldaten
# (ecm_importer.gd build_ecm samt angehängten Effekten; je Bild höchstens BUILD_BUDGET_US, jedes
# Modell einmal). Der Ladebildschirm bleibt, bis die NPCs im Umkreis (world_ready: npcs) da sind.
# Alte Importe (B10): Modelle und Karten-Effekte tragen den Stand des GFX-Codes, mit dem ihre GFX gebaut sind
# (gfx_refresh.gd); weicht er ab, baut der Client ihre GFX einmal mit dem aktuellen Code neu (Modelle in derselben
# Warteschlange, Karten-Effekte danach je Datei, die Instanzen werden getauscht) - ohne die Map neu zu importieren.
# Oberfläche (Schritt 8): hud.gd mit den Dialogen von <Skin>gameui; Werte der eigenen Figur aus
# char_enter, Ziel über "target" (Klick auf eine Figur: local_player.gd picked, Tab: nächstes Monster
# nach der Regel aus SelectTargetRule.lua, F1: eigene Figur; Ring unter dem Ziel), Chat "Sagen" (in den
# Verlauf), Minimap 10 / s mit NPCs / Monstern / Spielern. Esc schließt Chat / Ziel bzw. öffnet das
# Systemmenü: Wechseln = zurück zur Figurenauswahl (world_leave, Server speichert die Position),
# Verlassen = abmelden und das Spiel beenden, Fenster wechseln = anderer Skin (Einstellung ui_skin).
# Quests (Schritt 10): quest_data.gd (tasks.data im Index-Modus, im Ladebildschirm in einem Thread);
# Klick auf den schon gewählten NPC = ansprechen: die Figur läuft hin (bis TALK_RANGE m), dann das
# NPC-Fenster (hud.gd) mit seinen Quests; Optionen "Quest geben / abschließen / aufgeben" gehen als
# quest_accept / quest_complete / quest_abandon an den Server. quests-Meldungen aktualisieren
# Verfolgung und die Symbole über den NPCs, quest_event und stats erscheinen im Chat bzw. im Kopf.
# Autoroute (CDlgAutoMove / CECHostPlayer AutoMove): Wegekarte der Map (maps\<map>\movemaps,
# angelica_movemap.gd, beim Laden in einem Thread), Suche in einem Thread (immer nur eine, eine neue
# Anfrage wartet), local_player.gd läuft den Weg ab. Ziele: NPC ansprechen (Klick auf den gewählten
# NPC), grüne NPC-Links in Verfolgung / Quest-Fenster (sichtbarer NPC, sonst sein Ort aus
# task_npc.data), Klick auf die Minimap. Am Ziel eines NPC-Links geht sein Fenster auf; steckt die Figur
# fest, wird bis ROUTE_REPLANS mal neu gesucht. Ohne Wegekarte geht es geradeaus.
# Inventar und Ausrüstung (Schritt 10b): item_data.gd (Namen, Symbole, Modelle der Ausrüstung), Fenster
# B / C in hud.gd, Anfragen equip / unequip / move_item; die eigene Figur (char_enter equip) und
# andere (player_enter / player_equip) tragen ihre Ausrüstung (angelica_player.gd, bei Änderung neu
# gebaut). Sammelpunkte (Objekte mit MINE_ESSENCE): Klick = hinlaufen (Autoroute bis dist) und
# sammeln (gather, Fortschritt in Win_Prgs, Bewegen bricht ab), Ergebnis gather_end; Rechtsklick auf einen Quest-Würfel benutzt ihn (item_use, Leiste wie beim Sammeln, use_end, Z5). Koordinaten-Links
# in Quest-Texten (&pos:...&) starten die Autoroute dorthin.
# Kampf (Schritt 9): zweiter Klick auf das gewählte Monster = hinlaufen (Autoroute bis in Reichweite)
# und Normalangriff (attack; der Server schlägt im Takt zu, solange es in Reichweite ist; läuft es weg,
# folgt die Figur); Bewegungstasten / Klick in die Welt beenden ihn (attack_stop). hit: Angriffs- und
# Treffer-Aktionen, schwebende Zahlen (weiß, Krit groß gelb, eigener Schaden rot, "Verfehlt"),
# Leben im Ziel-Fenster und im Kopf; kill: EXP im Chat; npc_leave die: Monster stirbt sichtbar; die:
# eigene Figur stirbt (Win_Message4, Wiederbeleben -> revive), andere ebenso sichtbar.
# Fertigkeiten (Fertigkeiten-Fahrplan F2): Taste 1 - 0 / Klick auf die Leiste -> use_skill: Prüfung wie
# der Client des Spiels (umgesetzt, Abklingzeit, Mana, Ziel = gewähltes Monster), zu weit -> Autoroute bis
# in die Annäherungsweite (info cast), dann skill_cast; die Figur spielt die Aktion der Fertigkeit mit
# ihren GFX / Klängen (attack_fx.gd play_events; fehlende Aktionen baut angelica_player.gd add_actions an
# das Modell), Zauberbalken (Win_Prgs), Bewegen bricht ab (skill_cancel). hit mit skill: Flug- / Treffer-
# GFX ab dem Beginn der Aktion (elapsed); skill_end beendet den Balken, danach (auto) der Normalangriff;
# cooldown startet die Uhr auf den Symbolen; skill_start zeigt das Zaubern anderer Spieler.
# Statuseffekte (F3 / F4): buffs merkt sich die Effekte je Figur / Monster (Meldung buffs, Ziel-Info, world_ready),
# die eigenen zeigt hud.gd in Win_Buff, die des Ziels im Ziel-Fenster (Art / Symbol / Text: Plugin
# Data/angelica_buffs.gd); GFX am Modell je sichtbarem Zustand (light, buff_gfx.lua) wie SetNewExtendStates;
# hit mit buff = Schaden über Zeit (nur Zahl), heal = grüne Zahl, stats speed_add = Tempo der Figur.
# Kontrolle (F5): seal (Siegel der eigenen Figur wie LIES_*): root -> die Figur bleibt stehen (local_player rooted,
# Autoroute endet), melee -> kein Normalangriff (Meldung ATTACK_SEALED), silent / disarm -> nur Fertigkeiten mit
# skill_info dizzy / handfree (sonst SKILL_SEALED, Symbole dunkel); hit mit immune zeigt "Immun".
# Startfertigkeiten (F6): Stärkungen (skill_info bless) gehen auf den gewählten Spieler, sonst auf die eigene Figur
# (self: immer), ohne Monsterziel; Ansturm (skill_move) lässt die Figur in der Zeit zum Ziel laufen; Aktionen mit
# Waffen-Varianten (z.B. 回城循环_空手 -> _巨剑, sonst _通用) in der passenden Variante, Schleifen-Aktionen (循环) bis zum
# Ende des Zauberns; hit mit nodmg (Fluch ohne Schaden) zeigt keine Zahl.
# Fehlt die Map, meldet der Bildschirm das und kehrt zurück.
# ====================================================

const Proto = preload("../common/protocol.gd")
const LocalPlayer = preload("local_player.gd")
const RemotePlayer = preload("remote_player.gd")
const NpcData = preload("npc_data.gd")
const WorldNpc = preload("world_npc.gd")
const Hud = preload("hud.gd")
const QuestData = preload("quest_data.gd")
const RouteEscape = preload("route_escape.gd") # Ausweichschritt der Autoroute an Gebäudewänden (B2)
const ItemData = preload("item_data.gd")
const AttackFx = preload("attack_fx.gd")
const FX_STORE_WAIT_MS = 90000 # länger wartet der erste Ladebildschirm nicht auf den Effekt-Vorrat (er lädt danach weiter)
const SoulFx = preload("soul_fx.gd") # Seelen-Kugeln nach einem Kill (Video-Fahrplan V5)
const BubbleText = preload("bubble_text.gd") # schwebende Zahlen und Kopfbalken wie das Original (Video-Fahrplan V6)
const PLAYER = "res://addons/PWE-Manager/ECM/angelica_player.gd"
const BRUSHES = "res://addons/PWE-Manager/Server/brushes.gd"
const IMPORTER = "res://addons/PWE-Manager/ECM/ecm_importer.gd"
const BUILDINGS = "res://addons/PWE-Manager/MAP/angelica_buildings.gd"
const SPAWNS = "res://addons/PWE-Manager/Server/spawn_builder.gd"
const WORLD = "res://addons/PWE-Manager/MAP/angelica_world.gd"
const ModelLight = preload("res://addons/PWE-Manager/ECM/angelica_model_light.gd")
const GpuAnim = preload("res://addons/PWE-Manager/ECM/angelica_gpu_anim.gd") # Figuren-Animation auf der GPU (W5)
const FILES = "res://addons/PWE-Manager/Data/angelica_files.gd"
const MOVEMAP = "res://addons/PWE-Manager/MAP/angelica_movemap.gd"
const SKILL_DATA = "res://addons/PWE-Manager/Data/angelica_skills.gd"
const BUFF_DATA = "res://addons/PWE-Manager/Data/angelica_buffs.gd"
const ITEM_DESC = "res://addons/PWE-Manager/Data/angelica_itemdesc.gd" # Tooltips wie das Original (LuaItemDesc)
const PRECINCT = "res://addons/PWE-Manager/Data/angelica_precinct.gd"
const Renderer = preload("renderer.gd")
const FwGfx = preload("res://addons/PWE-Manager/Runtime/fw_gfx.gd")
const NpcModels = preload("npc_models.gd") # Modelle neuer NPCs im Spiel nachreichen (Performance-Fahrplan 4 H5)
const HitchLog = preload("hitch_log.gd") # Hänger-Protokoll (Performance-Fahrplan 4 S13)
const GFX_REFRESH = "res://addons/PWE-Manager/ECM/gfx_refresh.gd" # Stand des GFX-Codes, Neubau veralteter GFX (B10)
const NATIVIZED_META = &"fx_nativ" # Kachel: native Karten-GFX schon gegen Platzhalter getauscht (C1d)
const LATE_WARM_SCALE = 0.001 # nachgewärmte GFX (_warm_late): so klein, dass sie nicht zu sehen sind, aber gezeichnet werden
const LATE_WARM_FRAMES = 2
# Vorwärmen unter OpenGL (_prewarm_shaders, Performance-Fahrplan 4 S1): in Portionen über viele Bilder statt alles in einem
const WARM_FRAME_MS = 150.0 # Ziel je Bild: so lange blockiert der Hauptthread am Stück (Ladebildschirm und Netz laufen
                            # dazwischen weiter; Portion nach den mittleren ms je Szene, höchstens doppelt so groß wie zuvor -
                            # die Szenen teilen sich Shader, die Kosten schwanken stark)
const WARM_MAX_BATCH = 24
const WARM_BUDGET_MS = 2000 # höchstens so lange vor dem Zeigen der Welt (Ziel S1: OpenGL lädt nicht länger als Vulkan +
                            # 1 - 2 s); eine Portion beginnt nur, wenn sie nach dem Mittel noch passt (mindestens eine Szene)
const WARM_LATE_MS = 120.0 # nach dem Zeigen nur nachwärmen, wenn eine Szene im Mittel so wenig kostet - auf langsamen
                           # Rechnern (Test-Laptop ~5 s je Szene) stockte das Spiel sonst länger als beim ersten Zeigen
const WARM_NEAR_M = 80.0 # Karten-GFX bis zu diesem Abstand zur Figur zuerst, die übrigen nach den neuen Angriffs-GFX
const GFX_PARSER = "res://addons/PWE-Manager/GFX/gfx_parser.gd" # gemeinsamer Shader-Vorrat (Performance-Fahrplan P1)
# statische GFX-Vorräte, die beim Weltwechsel frei werden (P5-A)
const Fog = preload("fog.gd")
const DayNight = preload("day_night.gd")
const SkyScript = preload("sky.gd")
const LensFlare = preload("lens_flare.gd") # Linsenreflex der Sonne (Video-Fahrplan V8)
const SneakFade = preload("sneak_fade.gd") # Tarnung (Video-Fahrplan V9)
const MirrorView = preload("mirror_view.gd")
const Pate = preload("pate.gd") # Kopf-Texte (Schrift, feste Bildschirmgröße)
const FIGURE_SHADOW_RANGE = 30.0 # m zur Kamera: nur so nahe NPCs / Figuren werfen Schatten (CECObject::IsNearbyCamera)
const FIGURE_SHADOW_EVERY = 0.2 # s zwischen zwei Prüfungen
const MATERIAL_GUARD = "res://addons/PWE-Manager/MAP/angelica_material_guard.gd"
const TILES_NODE = "Kacheln" # Kachel-Knoten der Map (angelica_tiles.gd, P5-C / D); ältere Importe ohne
const TELEPORT_TILE_RADIUS = 48.0 # m: nach einem Teleport hält die Figur, bis die Kacheln so weit um das Ziel da sind
const TILE_STAGE_US = 4000 # µs je Bild für das Einhängen nachgeladener Kacheln (angelica_tiles.gd Stage_Budget_Us)
# Sichtweite wie CECSceneBlock::SetResLoadDists (Stufe = Einstellung sight + 1, Regler "Sichtweite"; Performance-Fahrplan
# P5-B): [Ladeweite Gebäude, Ladeweite Effekte / Modelle (m), Nebel-Faktor]. Das Spiel lädt ganze 64-m-Szenen-Blöcke bis zu
# dieser Weite (Abstand zum Blockrand), hier zählt der Abstand zum Objekt: + SIGHT_BLOCK, aus erst SIGHT_MARGIN weiter
# Stufen 5 - 10 gehen über das Original hinaus (stärkere Rechner, Wunsch des Spielers 30.11.): Gebäude / Gelände je Stufe mal 1,5
# bis zur letzten mit 1984 + 64 = 2048 m Kachel-Radius - so groß wie Port Kalaires (s1, 2048 x 1024 m): dort alles geladen, in
# späteren zusammengefügten Maps aber nicht die ganze Welt; Effekte / Modelle langsamer (200 - 400 m), der Nebel mit der
# Weite nach hinten (Faktor = Gebäude-Weite / 200, die übliche Nebelweite eines Bereichs bei Faktor 1,0; fog.gd begrenzt
# das Nebelende auf den Kachel-Radius, sonst sähe man dessen Kante)
const SIGHT = [[60.0, 60.0, 0.5], [80.0, 80.0, 0.6], [100.0, 100.0, 0.7], [120.0, 120.0, 0.8], [160.0, 160.0, 1.0],
	[256.0, 200.0, 1.28], [384.0, 240.0, 1.92], [576.0, 280.0, 2.88], [864.0, 320.0, 4.32], [1296.0, 360.0, 6.48], [1984.0, 400.0, 9.92]]
const SIGHT_BLOCK = 64.0
const SIGHT_MARGIN = 16.0
# Schatten der Sonne je Stufe des Reglers (Licht-Fahrplan L4): [Weite m, Teilungen (1 / 2 / 4), Größe der Schattenkarte];
# Stufe 0 aus
const SHADOW = [[0.0, 0, 0], [40.0, 2, 2048], [80.0, 4, 4096], [160.0, 4, 4096], [320.0, 4, 8192]]
# Unter OpenGL (Performance-Fahrplan 4 S14): Schatten-Art fest - immer 2 Zonen, Kanten stärker geglättet (Entscheidung des
# Spielers: glätten statt perfekt zeichnen); "aus" = keine Werfer, sobald die Schatten-Varianten übersetzt sind
const GL_SHADOW_SPLITS = 2
const GL_SHADOW_BLUR = 2.5 # Vulkan 1.5
const GL_SHADOW_OFF_DISTANCE = 1.0 # "aus" ohne Werfer: kaum ein Pixel schaut noch in die (leere) Schattenkarte
const GL_SHADOW_OFF_ATLAS = 1024
# Verdeckung (Occlusion Culling, Verdecker der Kacheln aus angelica_occluders.gd) ab dieser Sichtstufe: bei den Stufen des
# Originals begrenzt der Nebel die Sicht schon, die Prüfung kostete dort mehr (~0,5 ms) als sie sparte; bei Sicht 10 in Port
# Kalaires im dichtesten Blick 12,0 -> 5,7 ms je Bild (Performance-Fahrplan P6 E)
const OCCLUSION_FROM = 5
const CAMERA_FAR = 1000.0 # Kamera-Weite aller Spiel-Sichtstufen (SetProjectionParam)
const DUMMY_PARTICLES = "res://addons/PWE-Manager/GFX/gfx_dummy_particles.gd"
const GFX_CACHES = {"res://addons/PWE-Manager/GFX/gfx_dummy_particles.gd": "release_pool",
	"res://addons/PWE-Manager/GFX/gfx_model_160.gd": "release_kept_materials",
	"res://addons/PWE-Manager/GFX/gfx_data_node.gd": "release_material_owners"}
const LoadingScreen = preload("loading_screen.gd")
const GameCursor = preload("cursor.gd") # Zeigerarten (RES_CUR_*)
const Water = preload("water.gd") # Wasserspiegel der Map (Schwimmen, Nebel unter Wasser)
const WaterWaves = preload("water_waves.gd") # Wellen an der Oberfläche um Figuren im Wasser
const SEND_IDLE = 1.0 # Sekunden: ohne Änderung trotzdem senden
const BUILD_BUDGET_US = 12000 # Mikrosekunden je Bild für Modelle, die zur Laufzeit gebaut werden
const NPC_WAIT_MS = 30000 # Ladebildschirm wartet höchstens so lange auf die NPCs
# Die Zahl npcs aus world_ready ist ein Schnappschuss, die NPCs selbst kommen in den nächsten Sicht-Takten des Servers
# (gestaffelt je Spieler). Wandert ein Monster dazwischen aus dem Umkreis, kommt es nie - dann wartete der Ladebildschirm die
# vollen 30 s (P5-A: jeder vierte bis fünfte Weltwechsel). Kam so lange kein npc_enter mehr, gilt das Gemeldete als vollständig.
const NPC_QUIET_MS = 1500
const RADAR_RANGE = 140.0 # m: Figuren für die Minimap
const RADAR_RATE = 10.0 # Minimap-Bilder je Sekunde
const TALK_RANGE = 4.0 # m: so nah läuft die Figur an einen NPC heran, bevor sein Fenster aufgeht
const TALK_CLOSE = 10.0 # m: weiter weg schließt das NPC-Fenster (MAX_SERVICE_DISTANCE des gs)
const SERVICE_ICONS = "iconlist_npc" # Symbole der NPC-Dienste (surfaces\iconset)
const TRANSMIT_ICON = "chuansong.tga" # Teleport-Dienst (script\NPCServiceIcon.lua, DT_NPC_TRANSMIT_SERVICE)
const ROUTE_REPLANS = 3 # neue Suchen, wenn die Figur auf der Autoroute feststeckt (je mit gesperrten Feldern davor)
const STUCK_BLOCK_NEAR = 0.5 # m: gesperrter Streifen vor der festgesteckten Figur (Bug-Fahrplan B2) ...
const STUCK_BLOCK_FAR = 2.0 # ... bis so weit
const STUCK_BLOCK_HALF = 0.8 # ... halbe Breite
const STUCK_BLOCK_PROGRESS = 1.0 # m: erst sperren, wenn die Figur auf dieser Route so weit gekommen ist
const ROUTE_TARGET_STOP = 3.0 # m: so weit vor einem Monster / Sammelpunkt aus einem Quest-Ziel-Link anhalten (Z3)
const TRAVEL_WALK = 1.25 # Reiseplanung (B31e): Fußweg = Luftlinie mal diesem Umweg-Faktor
const TRAVEL_HOP = 20.0 # m Fußweg, die ein Teleport in derselben Welt kostet (kein Laden; "vorzugsweise Teleporter")
const TRAVEL_WORLD = 60.0 # m Fußweg, die ein Teleport mit Weltwechsel kostet (Laden der Map)
const TRAVEL_PLACED = 15.0 # m: so nah an der Ankunft gilt ein Teleport in derselben Welt als vollzogen (pos_correct)
const TRAVEL_PLACE_FRAMES = 120 # Physikbilder, die die Reise darauf wartet
# nach dem Teleport kann der Server die Ankunft noch einmal melden (er antwortet auf ein MOVE, das der Client kurz vor dem
# Versetzen vom alten Ort schickte): so lange und so nah an der Ankunft bricht das die Route zum Ziel nicht ab
const TRAVEL_SETTLE_MS = 2000
const TRAVEL_SETTLE_DIST = 4.0 # m
const GATHER_MOVE = 0.3 # m: weiter bewegt = Sammeln abgebrochen
# Quest-Würfel mit Ort (B22, CECHostPlayer::UseItemInPack): außerhalb der Box eine Richtung (DEST_* aus global_string.lua),
# in DICE_HINT_NEAR m Nähe das Hinweis-Modell (file_hint_model) an der Mitte, DICE_HINT_TIME s lang, sichtbar bis
# DICE_HINT_FADE m waagrecht (FADE_DIS), Maßstab 2 + Abstand / DICE_HINT_FADE * 4
const DICE_HINT_NEAR = 50.0
const DICE_HINT_FADE = 120.0
const DICE_HINT_TIME = 10.0
# Stufenaufstieg wie CECHostPlayer::LevelUp (B10): GFX am Spielermodell ohne Haken (PlayGfx RES_GFX_LEVELUP), Klang 2D
# (Play2DAutoSound RES_SFX_LEVELUP); Quest-Sammelpunkte glitzern wie CECMatter::TickInView (RES_GFX_TASK_MINE), solange die
# Quest ihres task_in läuft und noch nicht abschließbar ist
const LEVELUP_GFX = "程序联入/角色升级.gfx"
const SHAPE_GFX = "程序联入/通用变身特效.gfx" # Verwandlung (RES_GFX_SHAPE_TRANSFORM) am Rücken, beim Verwandeln und zurück
const SHAPE_HOOK = "HH_Spine"
const SHAPE_GFX_MAX = 3.0 # s höchstens
const LEVELUP_SFX = "程序联入/升级音效.wav"
const LEVELUP_MAX = 8.0 # s, höchstens so lange (das GFX wiederholt sich sonst)
const TASK_MINE_GFX = "程序联入/任务矿光效.gfx"
# Pfeil am Klickziel (RES_GFX_MOVETARGET, CECHPWorkMove::PlayMoveTargetGFX): am Treffpunkt 0,2 m über dem Boden entlang der
# Bodennormale, nach oben die Normale; weg, wenn die Figur ankommt oder das Laufen abbricht (Finish / Cancel)
const MOVE_TARGET_GFX = "程序联入/指向标.gfx"
const MOVE_TARGET_UP = 0.2
# Sammel-Aktion (B10) wie CECHPWorkGather -> CECPlayer::PlayVocationAction: vocation_action_type -> mehrteilige Aktion
# (PlayerUtil player_vocation_act), Name der Schleife aus action der Vorlage, sonst <Art>循环; dazu <Art>开始 / <Art>结束,
# je in der Waffen-Variante (_<Waffenart>, sonst _空手)
const VOCATION_ACTS = {1: "采矿", 2: "采摘", 3: "钓鱼", 4: "祈福", 5: "开锁"}
const VOCATION_SEGMENTED = [1, 11] # ACT_VOCATION_MINING ... ACT_VOCATION_TYPE_11 (PlayerUtil::IsSegmentedAction)
const DEST_KEYS = ["DEST_NORTHEAST", "DEST_SOUTHEAST", "DEST_EAST", "DEST_NORTHWEST", "DEST_SOUTHWEST", "DEST_WEST",
	"DEST_NORTH", "DEST_SOUTH"]
const CAST_MOVE = 0.3 # m: waagrecht weiter bewegt = Zaubern abbrechen (skill_cancel)
const SKILL_CHASE = 5 # so oft läuft die Figur einem weiterziehenden Ziel nach, dann fragt sie den Server
const FLOAT_TIME = 1.0 # s: schwebende Schadenszahl
const COLOR_DAMAGE = Color(1, 1, 1)
const BUFF_GFX_CHECK = 1.0 # s: GFX der Effekte nach neu gebauten Modellen wieder anhängen
const TOWN_CHECK = 2.0 # s: Name der nächsten Rückkehrstadt (Stadtportal-Text) nachführen
const MUSIC_CHECK = 0.5 # s: Gebietsmusik / Umgebungsklang am Ort der Figur nachführen (B28)
const CHASE_FROM = 1.5 # m über der Reichweite: erst dann läuft die Figur nach (der Server schlägt bis
# Reichweite + halbe Größe + 1 m zu, combat.gd RANGE_SLACK)
# s nach einem eigenen Treffer stehen bleiben: mindestens die Erholung des Angriffszyklus (playertemplate.cpp: Zyklus 1,4 s,
# Treffer bei 0,7 s; session_normal_attack: erst danach prüft die Figur die Reichweite), sonst bis die Angriffsaktion zu Ende
# ist - kein Laufen mit laufender Angriffsaktion (Bug-Fahrplan B5)
const ATTACK_HOLD = 0.7
const PLAYER_TARGET_COLOR = Color(1.0, 0.95, 0.7) # Name einer Figur als Ziel
# Zielring wie CECHostPlayer::UpdateGFXs (Video-Fahrplan V5): GFX 程序联入\目标被选中<n>.gfx unter dem Ziel (Boden-Decals, die
# sich drehen / pulsieren); Monster und NPCs n = id_circle + 1 der Vorlage (0 - 5) im Maßstab scale_circle (unter 0,1: 1),
# Figuren n = 0 (das Original färbt ihn mit SetOuterColor: eigene / freundliche 0xfffffae1, feindliche 0xffffc000 -
# fehlt noch, die Farbe ist fast weiß)
# Feste Pfade, keine Muster: der Export (client_assets.gd) sammelt die GFX des Clients als "....gfx" aus den Skripten
const RING_GFX = ["程序联入/目标被选中.gfx", "程序联入/目标被选中1.gfx", "程序联入/目标被选中2.gfx",
	"程序联入/目标被选中3.gfx", "程序联入/目标被选中4.gfx", "程序联入/目标被选中5.gfx"]
const RING_COUNT = 6
const RING_UP = 0.08 # m über dem Boden: die Decals liegen in einer Ebene (MatchSurface, gfx_universal_decal.gd), gekippt zur
# Bodennormale unter dem Ziel (das Original legt sie auf die Dreiecke des Bodens)
const SOUL_GFX = ["程序联入/绿魂.gfx", "程序联入/黄魂.gfx", "程序联入/魂吸收.gfx"]
const TEXTS = {
	"Deu": {"map_missing": "Die Map %s ist nicht importiert.\nIm Editor über die Leiste ECM-GFX-MAP importieren (%s).",
		"model": "Die Figur konnte nicht gebaut werden: %s",
		"map_not_here": "Das Gebiet %s ist in diesem Client noch nicht umgewandelt (Leiste ECM-GFX-MAP bzw. EXPORT)."},
	"Eng": {"map_missing": "Map %s has not been imported.\nImport it in the editor with the ECM-GFX-MAP dock (%s).",
		"model": "The character could not be built: %s",
		"map_not_here": "Region %s has not been converted for this client yet (ECM-GFX-MAP or EXPORT dock)."},
	"Franz": {"map_missing": "La carte %s n'est pas importée.\nL'importer dans l'éditeur avec le panneau ECM-GFX-MAP (%s).",
		"model": "Le personnage n'a pas pu être construit : %s",
		"map_not_here": "La région %s n'est pas encore convertie pour ce client (panneau ECM-GFX-MAP ou EXPORT)."},
}

signal left_world # zurück zur Figurenauswahl (auch nach Fehler)

var login # login_screen.gd
var aui
var session
var info: Dictionary # Antwort von char_enter
var map_name = ""
var map_root: Node3D
var player: LocalPlayer
var fog = null # fog.gd: Nebel nach dem Bereich am Ort der Figur (P5-B), null ohne Nebel-Bereiche
var sky = null # sky.gd: Himmel mit Sonne, Mond und Sternen (Himmel-Fahrplan H1 - H4), null ohne Nebel-Bereiche
var day_night = DayNight.new() # Tag und Nacht nach der Server-Zeit, Mondlicht-Gebiete (Licht-Fahrplan L2)
var dn = 0.0 # Tag-Nacht-Faktor (0 Tag .. 1 Nacht), jedes Bild aus day_night
var server_info = {} # Realm / Region / Server aus world_ready (Tooltip der Minikarte, L3)
var _light_key = [] # zuletzt gesetzte globale Licht-Werte der Shader
var shadow_level = 0 # Stufe der echten Schatten (apply_shadow)
var hitch_log: HitchLog
var _events = {} # S13: was seit dem letzten Bild geschah (note_event / take_events) -> Hänger-Protokoll
var shadow_gl_fixed = true # S14: unter OpenGL feste Schatten-Art (Prüfstand: false = alte Tabelle zum Vergleich)
var gl_shadow_ready = false # unter OpenGL hatten die Materialien in dieser Sitzung schon Schatten (Varianten übersetzt)
var _shadow_hint_pending = -1 # Stufe, die nach dem Hinweis "Schatten werden vorbereitet" gesetzt wird
var _shadow_set = 0 # zuletzt wirklich gesetzte Stufe (Hänger-Protokoll)
var _sun_base = Vector3.ZERO # gebackene Lichtrichtung der Map (Sonne beim Laden), ZERO = noch nicht gelesen
var _sun_key = [] # zuletzt gesetzte Sonnenfarbe der Shader (angelica_sun)
var _water_mats: Array = [] # Materialien des Wassers der Map (angelica_water.gdshader): Spiegelung und Sonne setzt _update_water
var _water_key = [] # zuletzt gesetzt: [Himmel, Sonnenfarbe, Sonnenrichtung, Nebel unter Wasser]
var _water_t = 0.0 # s bis zur nächsten Prüfung (WATER_CHECK)
const WATER_CHECK = 0.2
var tiles = null # angelica_tiles.gd der Map (P5-D): lädt die Kacheln um die Figur nach; null bei älteren Importen
var sight_level = -1 # angewendete Sichtweite (SIGHT)
var hud: Hud
var my_id = 0 # Figuren-ID (world_ready)
var _npc_seen_ms = 0 # letzte npc_enter-Meldung (Ticks), für _wait_npcs
var target_id = 0
var target_kind = ""
var remotes = {} # Figuren-ID -> remote_player.gd
var npcs = {} # NPC-ID -> world_npc.gd
var corpses: Array = [] # gestorbene NPCs (schon aus npcs) bis sie verschwinden (Video-Fahrplan V4; Prüfstand, Welt-Test)
var _ecm_loops = {} # .ecm -> Durchläufe der Aktionen (world_npc.gd loops_of, für Modelle ohne Meta action_loops)
var _shadow_check = 0.0 # s bis zur nächsten Prüfung der Figuren-Schatten
var npc_data: NpcData
var quest_data: QuestData
var item_data: ItemData
var attack_fx: AttackFx # Angriffs-Effekte: Flug- und Treffer-GFX, Wirkung beim Einschlag
var water = Water.new() # Wasserspiegel der Map (water.gd): Schwimmen, Nebel unter Wasser, Wellen
var waves: WaterWaves # Wellen an der Wasseroberfläche (water_waves.gd)
var gathering = {} # laufendes Sammeln: {id, end, time, desc, pos}
var using = {} # laufendes Benutzen eines Gegenstands (Z5): {slot, end, time, desc, pos}
var attacking = 0 # Monster des laufenden Normalangriffs
var attack_range = 4.0
var _attack_hold = 0 # ms: bis dahin nicht nachlaufen
var talk_npc = 0 # NPC des offenen NPC-Fensters
var transfer_npc = 0 # NPC des offenen Teleportfensters (B31b; das NPC-Fenster ist dann zu)
var _service_data = {} # NPC-Objekt -> Antwort von npc_services (Teleport-Dienst mit Zielen nach den Server-Daten)
var _transfer_shown = {} # Daten des offenen Teleportfensters (Ziele mit Map)
var missing_models = {} # Szene -> true (nicht importiert)
var built_models = 0 # zur Laufzeit gebaute Modelle
var refreshed_models = 0 # importierte Modelle, deren CoGfx mit dem aktuellen GFX-Code neu gebaut wurden (alter Import, B10)
var refreshed_gfx = 0 # ebenso Karten-Effekte (je GFX-Datei)
var light_added = "" # "" = Licht aus dem Import, sonst "Spieldaten" bzw. "Standard"
var factory # angelica_player.gd, baut alle Figuren (liest .smd / .ski einmal)
var ready_in_world = false
var warnings: Array = []
var _loading # Dialog des Ladebildschirms (loading_screen.gd)
var move_mark = null # Pfeil am Klickziel (MOVE_TARGET_GFX): Knoten oder Griff des Effekt-Managers
var _load_screen # loading_screen.gd
var _send_t = 0.0
var _last_sent = []
var _thread: Thread
var _leaving = false
var _player_script = load(PLAYER)
var _scenes = {} # Szene -> PackedScene oder null
var _built = {} # .ecm -> zur Laufzeit gebaute PackedScene oder null (fehlgeschlagen)
var _build_queue: Array = [] # .ecm, die noch gebaut werden, bzw. veraltete Modell-Szenen (_stale)
var _stale = {} # importierte Modell-Szene mit GFX von einem älteren GFX-Code -> true, bis neu gebaut
var _gfx_queue: Array = [] # Szenen veralteter Karten-Effekte (ECM_Import/gfx/...), die noch neu gebaut werden
var _map_gfx = {} # Szene eines veralteten Karten-Effekts -> seine Instanzen in der Map
var _gfx_refresh = load(GFX_REFRESH) if ResourceLoader.exists(GFX_REFRESH) else null
var _gfx_parser = load(GFX_PARSER) if ResourceLoader.exists(GFX_PARSER) else null
var shaders_shared = 0 # beim Laden auf den gemeinsamen Vorrat umgestellte Shader (Test)
var blocked_contacts = 0 # Routen-Sperren ohne Fortschritt wegen Kontakt mit der Gebäude-Kollision (Test, B2)
var escapes = 0 # Ausweichschritte der Autoroute an Gebäudewänden (route_escape.gd, Test)
var load_times = {} # Betreten der Welt: Schritt -> ms seit dem vorigen (Performance-Fahrplan, Messung; Ausgabe "Welt: Laden")
var _load_mark = 0
var _load_begin = 0 # Beginn des Betretens (ms)
var prewarmed = 0 # hinter dem Ladebildschirm vorgewärmte GFX-Szenen (nur GL, Test)
var warm_cost_ms = 0.0 # gemessene ms je vorgewärmter Szene (S1; entscheidet über das Nachwärmen nach dem Zeigen)
var _warm_rest: Array = [] # nach dem Ladebildschirm noch nachzuwärmende GFX-Szenen (PackedScene, nur schnelle Rechner)
var late_warmed = 0 # danach nachgewärmte GFX-Szenen (_warm_late, nur GL, Test)
var _late_warm: Array = [] # [Knoten, Bilder übrig] der nachgewärmten GFX
var _dice_hint = {} # Hinweis-Modell eines Quest-Würfels: {node, pos, end ms} (B22)
var _mine_glow = {} # NPC-ID eines Quest-Sammelpunkts -> sein Glitzer-GFX (B10; Knoten oder Griff, attack_fx.spawn_on)
var _waiting = {} # .ecm -> NPC-IDs, die auf das Modell warten
var _maps_here = {} # Map -> hat dieser Client sie? (map_available)
var npc_models = NpcModels.new(self)
var _native_scenes = {} # Modell-Szene -> dieselbe mit Platzhaltern für native CoGfx (_native_scene, C1d)
var _ring = null # GFX des Zielrings (_update_ring): Knoten oder Griff des Effekt-Managers (attack_fx.spawn)
var _ring_idx = -1 # welche der RING_COUNT
var soul_fx # soul_fx.gd: Seelen-Kugeln
var bubbles # bubble_text.gd: schwebende Zahlen, Lebensbalken des Ziels
var lens_flare # lens_flare.gd: Linsenreflex der Sonne (über dem 3D-Bild, unter den Zahlen)
var hover_id = 0 # Figur / Monster unter dem Mauszeiger (0 = keins): Name wie ausgewählt (GetRenderNameFlag)
var _name_hint = {} # IDs, deren Name gerade nur als Hinweis (Auswahl / Maus) steht
var _target_life = [0, 1] # Leben des Ziels [hp, max_hp] (Kopfbalken)
var _target_seq = 0 # nur die Antwort der letzten Auswahl zählt
var _tab_seen: Array = [] # mit Tab schon gewählte (CECHostPlayer::m_vecTabSelTarget)
var _radar_t = 0.0
var _quest_thread: Thread
var _skill_thread: Thread
var _buff_thread: Thread
var _desc_thread: Thread
var _item_desc = null # Plugin Data/angelica_itemdesc.gd (geht nach dem Laden an item_data.desc)
var buff_data = null # Plugin Data/angelica_buffs.gd: Art, Symbol, Text, GFX der Statuseffekte
var skill_data = null # Plugin Data/angelica_skills.gd: Namen, Beschreibungen (Lua), Symbole der Fertigkeiten
var _skills_state = {} # world_ready skills (für einen neu gebauten HUD)
var skill_info = {} # "ID" -> Werte der bekannten Fertigkeiten vom Server (mp, time, cool, cast, act ...)
var cooldowns = {} # ID -> [Ende ms, Dauer ms] (gemeinsam mit hud.gd)
var casting = {} # eigenes Zaubern: {id, time, end, name, target, pos, cancel_sent}; {pending} wartet auf Antwort
var next_skill = 0 # während des Zauberns gedrückte Fertigkeit: beginnt gleich nach dessen Ende (use_skill)
var _casts = {} # Figuren-ID -> {act, start, skill}: Aktion der letzten Fertigkeit (Treffer-Effekte)
var buffs = {} # Figuren- / Monster-ID -> [[Effekt, Stapel, Ende ms (0 = ohne Ende), Dauer ms, light]] (Statuseffekte)
var seals = {} # eigene Siegel (Meldung seal): root, silent, melee, idle, diet, disarm, invincible -> bool
var _buff_gfx = {} # Figuren- / Monster-ID -> {model: Instanz-ID des Modells, nodes: {light: Node3D oder Griff (attack_fx.attach)}}
var _buff_gfx_t = 0.0
var towns: Array = [] # Stadtpunkte der Welt (world_ready towns, Vector3): Stadtportal / Wiederbeleben zum nächsten
var precinct = null # Plugin Data/angelica_precinct.gd: Gebiete der Map (Name der Rückkehrstadt)
var _town_t = 0.0
var _music_t = 0.0
var _restart_to = "" # Grafik-Schnittstelle für den Neustart nach dem Beenden (B28)
var _pending_talk = 0 # NPC, zu dem die Figur zum Ansprechen läuft
var _icons = {} # Name des Quest-Symbols -> AtlasTexture
var movemap # angelica_movemap.gd, null = Map ohne Wegekarte (Autoroute geradeaus)
var route = {} # laufende Autoroute: goal, label, tid, npc, stop, exact, replans
var _travel_settle = {} # Teleport der Reise in derselben Welt vollzogen: {until (ms), at (Ankunft)}
var blocked_cells = 0 # Felder der Wegekarte, die festgesteckte Routen gesperrt haben (_block_ahead)
var _route_next = {} # Anfrage, die auf das Ende der laufenden Suche wartet
var _route_thread: Thread
var _movemap_thread: Thread
var _buildings: StaticBody3D # Gebäude-Kollision (für die Geländehöhe ausgenommen)
var collision_info = {} # Herkunft der Gebäude-Kollision: {source ("Gebäude" / "map.bht"), buildings, hulls, errors}


# changing = Weltwechsel (sonst Eintritt aus der Figurenauswahl)
func start(p_login, p_info: Dictionary, changing: bool = false) -> void:
	login = p_login
	aui = login.aui
	session = login.session
	info = p_info
	map_name = str(info["map"])
	name = "Welt"
	if Pate.font == null and aui.builder != null:
		Pate.font = aui.builder._font({"font": Pate.FACE}) # Schrift der Kopf-Texte (AUIManager::GetPateFont)
	_load_screen = LoadingScreen.new()
	_load_screen.show_for(aui, str(login.settings.value("data_root")), login.language, info, changing,
		int(login.settings.value("ui_skin")), login.get("first_session") == true)
	_loading = _load_screen.dlg
	aui.clear_background()
	_load_mark = Time.get_ticks_msec()
	_load_begin = _load_mark
	load_times = {}
	print("Welt: Laden beginnt (%s)" % ("Weltwechsel" if changing else "Betreten"))
	session.set_loading(true) # S2: im Ladebildschirm wartet auch der Client länger auf den Server
	var err = await _load()
	if err != "":
		_hide_loading()
		session.set_loading(false)
		await login.message(err)
		left_world.emit()
		return
	session.net.pushed.connect(_on_pushed)
	session.net.state_received.connect(_on_state)
	player.input_enabled = false
	var r = await session.world_ready()
	if r["code"] != Proto.Code.OK:
		_hide_loading()
		session.set_loading(false)
		await login.message(Proto.text(r["code"], login.language))
		left_world.emit()
		return
	my_id = int(r["data"].get("id", 0))
	_set_clock(r["data"])
	_set_buffs(my_id, r["data"].get("buffs", []), r["data"].get("look", {}))
	if hud != null:
		hud.set_inventory(r["data"].get("inventory", {}))
		if r["data"].has("stats"):
			_set_stats(r["data"]["stats"])
	if r["data"].get("dead", false):
		_my_death.call_deferred()
	if quest_data != null:
		quest_data.set_state(r["data"].get("quests", {}))
	towns = r["data"].get("towns", []).filter(func(t): return t is Array and t.size() == 3).map(func(t): return Vector3(t[0], t[1], t[2]))
	_skills_state = r["data"].get("skills", {})
	if skill_data != null:
		precinct = load(PRECINCT).new()
		var perr = precinct.read(skill_data.files, map_name, login.language if login != null else "Deu")
		if perr != "":
			warnings.append(perr)
		if hud != null:
			hud.precinct = precinct # Gebiete am Ort für die Gebietskarte (B31a)
		_update_town()
		_preload_music()
		_update_music()
		for e in _skills_state.get("skills", []):
			skill_data.skill_class[int(e[0])] = int(info["char"]["class"]) # Symbol der eigenen Klasse
	skill_info.merge(_skills_state.get("info", {}), true)
	var cool: Dictionary = _skills_state.get("cool", {})
	for k in cool:
		cooldowns[int(k)] = [Time.get_ticks_msec() + int(cool[k]), int(cool[k])]
	_add_skill_actions()
	if hud != null:
		hud.set_skills(_skills_state)
	_lt("Anmelden + Fertigkeiten")
	_preload_fx()
	_lt("Effekte vorladen")
	await _wait_fx_store()
	await _wait_npcs(int(r["data"].get("npcs", 0)))
	_lt("Modelle")
	await _prewarm_shaders()
	_lt("Vorwärmen")
	AttackFx.FwGfx.release_free_memory() # was das Laden kurz brauchte, zurück ans System (Performance-Fahrplan 4 R2)
	_lt("Speicher zurückgeben")
	_refresh_quests()
	_hide_loading()
	session.set_loading(false)
	session.world_loaded() # S2: der Server nimmt wieder sein kurzes Zeitlimit (ohne auf die Antwort zu warten)
	var total = 0
	for k in load_times:
		total += int(load_times[k])
	print("Welt: Laden %d ms - %s" % [total, ", ".join(load_times.keys().map(func(k): return "%s %d" % [k, load_times[k]]))])
	player.input_enabled = true
	ready_in_world = true
	if hud != null:
		hud.aui.visible = true
	_load_transmit()
	if not login.travel.is_empty(): # Autoroute über Teleporter läuft (B31d): nach dem Weltwechsel weiter
		_travel_next.call_deferred()
	if built_models > 0:
		print("Welt: %d NPC-Modelle aus den Spieldaten gebaut (%s); für die importierten Modelle die Map %s im Editor neu importieren (Leiste ECM-GFX-MAP)" % [
			built_models, ", ".join(missing_models.keys().slice(0, 10).map(func(p): return str(p).get_file())), map_name])
	if refreshed_models > 0 or not _gfx_queue.is_empty() or refreshed_gfx > 0:
		print("Welt: GFX aus einem älteren Import mit dem aktuellen Code neu gebaut: %d Modelle, Karten-Effekte %d (+%d folgen)" % [
			refreshed_models, refreshed_gfx, _gfx_queue.size()])

# Vorwärmen (Performance-Fahrplan P1 d), nur mit GL: der Treiber übersetzt einen Shader erst beim ersten Zeichnen (warm
# ~5 ms, mit kaltem Cache nach einer Änderung am GFX-Code ~120 ms je Shader) - sonst hängt das Bild, wenn ein Karten-Effekt
# in Sicht kommt oder beim ersten Zaubern (B12: erster Feuerball ~1,2 s). Hinter dem Ladebildschirm jede GFX-Szene der Map
# und die schon gebauten GFX (eigene Fertigkeiten, attack_fx.gd) einmal vor der Kamera zeichnen, ohne Klang. Vulkan
# übersetzt beim Laden der Szene (Shader-Dateien, gfx_parser.gd Vorrat) - dort brächte es nur Ladezeit.
# Häufige Effekte vorab in den Speicher (Performance-Fahrplan P3; die Fertigkeiten lädt _add_skill_actions samt GFX, Klängen
# und Statuseffekt-GFX): Stufenaufstieg und Quest-Glitzer - sonst ruckelte ihr erstes Erscheinen. Unter GL zeichnet
# _prewarm_shaders alles danach einmal.
func _preload_fx() -> void:
	if attack_fx == null or attack_fx.importer == null:
		return
	attack_fx.prewarm_gfx([LEVELUP_GFX, TASK_MINE_GFX, MOVE_TARGET_GFX, WaterWaves.STILL_GFX, WaterWaves.MOVE_GFX] + RING_GFX
		+ SOUL_GFX)
	attack_fx.prewarm_sounds([LEVELUP_SFX])

# Musik und Umgebungsklänge der Gebiete dieser Map vorab (B28, B12): der Wechsel beim Betreten eines Gebiets lädt sonst mitten
# im Spiel
func _preload_music() -> void:
	if login == null or login.get("music") == null or precinct == null:
		return
	var files = []
	var sounds = []
	for p in precinct.precincts:
		for f in p["music"]:
			if not f in files:
				files.append(f)
		for k in ["sound", "sound_n"]:
			if str(p.get(k, "")) != "" and not p[k] in sounds:
				sounds.append(p[k])
	login.music.preload_music(files)
	login.music.preload_ambience(sounds)

# ====================================================
# TAG UND NACHT (Licht-Fahrplan L2)
# ====================================================
# Uhr und Namen des Servers aus world_ready (server.gd server_clock)
func _set_clock(data: Dictionary) -> void:
	if data.has("time"):
		day_night.set_server_time(float(data["time"]), int(data.get("tz", 0)))
	day_night.fixed_time = float(data.get("fixed", -1.0)) # Server-Einstellung tageszeit (feste Spielzeit)
	day_night.fixed_moon = float(data.get("moon", -1.0)) # Server-Einstellung mondphase (H3)
	server_info = {"realm": str(data.get("realm", "")), "region": str(data.get("region", "")), "server": str(data.get("server", ""))}
	if hud != null and hud.has_method("set_server_info"):
		hud.set_server_info(server_info, day_night)

# Jedes Bild: Tag-Nacht-Faktor (Server-Zeit, Mondlicht-Gebiete), Nebel und Licht der Gegend, Nacht für Effekte / Klänge
func _update_day_night(delta: float) -> void:
	if player == null or map_root == null:
		return
	var in_moon = DayNight.moon_zone(map_name, fog.area_id if fog != null else -1)
	if day_night.moon < 0.0:
		day_night.moon = 1.0 if in_moon else 0.0
	dn = day_night.update(delta, in_moon)
	if fog != null: # Kamera unter dem Wasserspiegel: Nebel unter Wasser (fest wie das Original, A3DTerrainWater::IsUnderWater)
		fog.update(_environment(), delta, player.global_position, dn, water.under(player.camera.global_position))
	var l: Dictionary = fog.light() if fog != null else {}
	if l.is_empty():
		l = _meta_light(dn)
	_update_sun(l)
	_apply_light(day_night.moon_light(l))
	if sky != null and fog != null:
		var sc: Array = fog.sun_colors()
		var f: Array = fog.current()
		sky.update(delta, fog.area, dn, day_night.sky_bodies(_sun_base), sc[0], sc[1], day_night.moon_phase(),
			f[2] if f.size() >= 3 else Color(0.5, 0.5, 0.5))
	if lens_flare != null:
		lens_flare.update(delta, sky.flare_state if sky != null else {})
	var night = dn > 0.5
	var holder = tiles if tiles != null else map_root.get_node_or_null("Objects")
	if holder != null and "Night" in holder and bool(holder.Night) != night:
		holder.Night = night
		_update_music() # Nacht-Umgebungsklang

# Licht der Map ohne Nebel-Bereiche: Tag- / Nachtwerte der "Sun" / "Environment" (angelica_world.gd), nach dn gemischt
func _meta_light(f: float) -> Dictionary:
	var sun = map_root.get_node_or_null("Sun")
	var we = map_root.get_node_or_null("Environment")
	if sun == null or we == null or not sun.has_meta("day_color") or not we.has_meta("day_ambient"):
		return {}
	return {"sun": (sun.get_meta("day_color") as Color).lerp(sun.get_meta("night_color", sun.get_meta("day_color")), f),
		"ambient": (we.get_meta("day_ambient") as Color).lerp(we.get_meta("night_ambient", we.get_meta("day_ambient")), f)}

# Licht {ambient, sun} auf Sonne, Umgebung und die globalen Werte der Shader (Figuren, Gelände, Gebäude), nur bei Änderung
func _apply_light(l: Dictionary) -> void:
	var sun = map_root.get_node_or_null("Sun")
	var env = _environment()
	if not l.is_empty():
		if sun is DirectionalLight3D and not _near(sun.light_color, l["sun"]):
			sun.light_color = l["sun"]
		if env != null and not _near(env.ambient_light_color, l["ambient"]):
			env.ambient_light_color = l["ambient"]
	var amb: Color = env.ambient_light_color if env != null else ModelLight.DEFAULT_AMBIENT
	var bright = day_night.brightness(dn, fog != null and fog.synthetic)
	var key = [amb.r, amb.g, amb.b, snappedf(dn, 0.001), snappedf(bright, 0.001), shadow_level]
	if key != _light_key:
		_light_key = key
		ModelLight.set_ambient(amb)
		ModelLight.set_light(dn, ModelLight.DEFAULT_WRAP, bright, ModelLight.sun_pass(shadow_level > 0))

# Wandernde Sonne (Licht-Fahrplan L5): Richtung nach der Tageszeit (day_night.gd sun_direction), Gelände und Gebäude rechnen
# die gebackene Sonne aus der festen Richtung der Map heraus (ModelLight.set_sun mit der Sonnenfarbe der Gegend wie gebacken)
func _update_sun(l: Dictionary) -> void:
	var sun = map_root.get_node_or_null("Sun")
	if not sun is DirectionalLight3D:
		return
	if _sun_base == Vector3.ZERO:
		_sun_base = (-sun.global_basis.z).normalized()
	var dir = day_night.sun_direction(_sun_base)
	var cur = -sun.global_basis.z
	if cur.angle_to(dir) > 0.0005:
		sun.global_basis = Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
	var c: Color = l.get("sun", Color(1.0, 0.95, 0.85))
	var key = [c.r, c.g, c.b]
	if key != _sun_key:
		_sun_key = key
		ModelLight.set_sun(_sun_base, c)

static func _near(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.002 and absf(a.g - b.g) < 0.002 and absf(a.b - b.b) < 0.002

# Gebietsname beim Betreten (Video-Fahrplan V10, CECWorld::_UpdatePrecinctTopMost): wechselt das oberste Gebiet am Ort der
# Figur (alle Gebiete, auch Priorität 0; kleinster Wert, bei Gleichstand das erste), zeigt Win_Zone seinen Namen 5 s lang;
# außerhalb aller Gebiete verschwindet es. Nach dem Betreten der Welt gilt der erste Ort als neu (das Schild erscheint).
var _zone_id = -1
func _update_zone() -> void:
	if precinct == null or player == null or hud == null or not ready_in_world:
		return
	var pos = player.global_position
	var p: Dictionary = precinct.top_at(pos.x, pos.z)
	var id = int(p.get("id", 0)) if not p.is_empty() else 0
	if id == _zone_id:
		return
	_zone_id = id
	if p.is_empty():
		hud.hide_zone()
	else:
		hud.show_zone(str(p["name"]))

# Gebietsmusik und Umgebungsklang am Ort der Figur (CECWorld::_UpdatePrecinctMusic / _UpdatePrecinctBackGroundSound, B28)
func _update_music() -> void:
	if login == null or login.get("music") == null or precinct == null or player == null:
		return
	var pos = player.global_position
	var m = precinct.music_at(pos.x, pos.z)
	login.music.play_list(m.get("music", []), int(m.get("music_loop", 1)))
	var night = _night()
	var snd = precinct.sound_at(pos.x, pos.z, night)
	login.music.play_ambience(str(snd.get("sound_n" if night else "sound", "")))

# Erster Ladebildschirm des Programms: bis der Vorrat aller Fertigkeits-Effekte (fx_store.gd, seit dem Programmstart im
# Hintergrund) fertig ist - danach ist er da, jeder weitere Ladebildschirm wartet nicht mehr
func _wait_fx_store() -> void:
	var store = attack_fx.store if attack_fx != null else null
	if store == null or store.done:
		return
	var end = Time.get_ticks_msec() + FX_STORE_WAIT_MS
	while not store.done and is_inside_tree() and Time.get_ticks_msec() < end:
		_progress(0.9 + 0.1 * store.progress())
		await get_tree().process_frame
	_lt("Effekt-Vorrat (%d GFX)" % int(store.counts["gfx"]))

# Feste Shader-Menge der nativen GFX (Performance-Fahrplan 3, C3; Vulkan und GL): je Variante ein Viereck vor der Kamera über
# den Bündel-Weg des Effekt-Managers - die Pipelines entstehen hinter dem Ladebildschirm statt beim ersten Zaubern (gemessen
# Vulkan 8 Pipelines, GL ein Bild mit ~80 ms)
func _warm_native() -> void:
	var cam = get_viewport().get_camera_3d()
	if attack_fx == null or cam == null or attack_fx.warm_shaders(cam) == 0:
		return
	await get_tree().process_frame
	await get_tree().process_frame

# OpenGL übersetzt Shader synchron beim ersten Zeichnen (Performance-Fahrplan 4 A5 / S1: Weltwechsel nach s1 21,5 s, der
# Test-Laptop blockierte ~8 min und flog vom Server). Deshalb hinter dem Ladebildschirm vorzeichnen - in Portionen über viele
# Bilder (WARM_FRAME_MS je Bild, Portion nach den gemessenen ms je Szene), das Nötige zuerst: Karten-GFX nahe der Figur,
# dann die neu geladenen Angriffs-GFX (attack_fx.fresh; schon gezeichnete sind übersetzt), dann die übrigen Karten-GFX.
# Nach WARM_BUDGET_MS zeigt sich die Welt; den Rest wärmt _warm_late Bild für Bild nach (nur wenn eine Szene schnell geht),
# sonst übersetzt GL ihn beim ersten Zeigen. Vulkan übersetzt im Hintergrund - dort nur die nativen Shader (_warm_native).
func _prewarm_shaders() -> void:
	var tn = Time.get_ticks_msec()
	await _warm_native()
	var native_ms = Time.get_ticks_msec() - tn
	if RenderingServer.get_current_rendering_method() != "gl_compatibility" or map_root == null:
		return
	if DisplayServer.get_name() == "headless":
		return # ohne Fenster meldet Godot trotzdem gl_compatibility, zeichnet aber nie (frame_post_draw kommt nicht: Tests hingen)
	var cam = get_viewport().get_camera_3d()
	if cam == null:
		return
	var items = _warm_list()
	var total = items.size()
	var n_map = items.filter(func(it): return it[1] == "map").size()
	# nativ vorbereitete GFX (attack_fx.gd native): je eine Instanz vor der Kamera, alle in einem Bild - ohne die mit Licht:
	# unter OpenGL übersetzt ein Punktlicht die Licht-Variante jedes Materials der Welt in seinem Umkreis (s1: 蜡烛火苗.gfx
	# allein 3,7 s) - das sind Kosten der Karte, nicht der GFX; sie fallen beim ersten Licht in der Welt ohnehin an
	var natives = []
	var lit = 0
	var fx = attack_fx.fx if attack_fx != null else null
	if fx != null:
		for k in attack_fx._native:
			if not attack_fx._native[k]:
				continue
			if _has_light(fx, k, 0):
				lit += 1
				continue
			natives.append(fx.play(k, cam.global_transform * Transform3D(Basis(), Vector3(0.0, 0.0, -4.0))))
	var play_ms = 0
	if not natives.is_empty(): # eigenes Bild, damit die Kosten getrennt zu sehen sind
		var p0 = Time.get_ticks_msec()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		for h in natives:
			fx.stop(h)
		play_ms = Time.get_ticks_msec() - p0
	var t0 = Time.get_ticks_msec()
	var done = 0
	var batch = 1
	var spent = 0.0
	var frames = 0
	var worst = [0.0, ""] # teuerstes Bild: ms, erste Szene
	while not items.is_empty() and Time.get_ticks_msec() - t0 < WARM_BUDGET_MS:
		if done > 0:
			var avg = spent / done
			batch = clampi(int(WARM_FRAME_MS / maxf(1.0, avg)), 1, mini(WARM_MAX_BATCH, batch * 2))
			var fit = int((WARM_BUDGET_MS - (Time.get_ticks_msec() - t0)) / maxf(1.0, avg))
			if fit < 1:
				break
			batch = mini(batch, fit)
		var group = Node3D.new()
		group.name = "Vorwaermen"
		group.position = Vector3(0.0, 0.0, -4.0)
		var n = 0
		var first = ""
		while n < batch and not items.is_empty():
			var sc = items.pop_front()[0]
			var inst = _warm_instance(sc)
			if first == "":
				first = (sc as PackedScene).resource_path.get_file()
			if inst != null:
				group.add_child(inst)
				n += 1
		cam.add_child(group)
		var f0 = Time.get_ticks_usec()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var ms = (Time.get_ticks_usec() - f0) / 1000.0
		group.queue_free()
		if ms > worst[0]:
			worst = [ms, "%s%s" % [first, " +%d" % (n - 1) if n > 1 else ""]]
		frames += 1
		if n > 0:
			done += n
			spent += ms
	warm_cost_ms = spent / maxf(1.0, done)
	var rest = items.size()
	_warm_rest.clear()
	if rest > 0 and warm_cost_ms <= WARM_LATE_MS:
		for it in items:
			_warm_rest.append(it[0])
	prewarmed = done + natives.size()
	if attack_fx != null:
		attack_fx.fresh.clear() # vorgezeichnet oder in _warm_rest; danach Geladenes wärmt _warm_late nach
	print("Welt: Vorwärmen (GL): %d von %d GFX-Szenen (%d Karte, %d neue Angriffs-GFX) in %d ms, %d Bilder, je Szene %.0f ms, teuerstes Bild %.0f ms (%s); Rest %d %s; davor native Shader %d ms, %d native GFX %d ms (%d mit Licht ausgelassen)" % [
		done, total, n_map, total - n_map, Time.get_ticks_msec() - t0, frames, warm_cost_ms, worst[0], worst[1], rest,
		"wird nachgewärmt" if not _warm_rest.is_empty() else "beim ersten Zeigen", native_ms, natives.size(), play_ms, lit])

# Native GFX mit eigenem Licht (auch in Unter-GFX von Containern)?
static func _has_light(fx, path: String, depth: int) -> bool:
	if not fx.light_probe(path, 0, 0.0).is_empty():
		return true
	if depth < 4:
		for sub in fx.sub_paths(path):
			if _has_light(fx, sub, depth + 1):
				return true
	return false

# Was vorzuwärmen ist, das Nötige zuerst -> [[PackedScene, "map" / "fx"]]: Karten-GFX bis WARM_NEAR_M um die Figur (nach
# Abstand), die neu geladenen Angriffs-GFX (attack_fx.fresh), dann die übrigen Karten-GFX
func _warm_list() -> Array:
	var near = []
	var far = []
	var seen = {}
	var at = player.global_position if player != null else Vector3.ZERO
	var dist = {}
	for n in map_root.find_children("*", "Node3D", true, false):
		var p: String = n.scene_file_path
		if p == "" or not _map_owned(n) or not p.begins_with("res://ECM_Import/gfx/"):
			continue
		var d = (n as Node3D).global_position.distance_to(at)
		if not dist.has(p) or d < dist[p]:
			dist[p] = d
	var paths = dist.keys()
	paths.sort_custom(func(a, b): return dist[a] < dist[b])
	for p in paths:
		var sc = load(p)
		if sc is PackedScene:
			(near if dist[p] <= WARM_NEAR_M else far).append([sc, "map"])
			seen[p] = true
	var fresh = []
	if attack_fx != null:
		for k in attack_fx.fresh:
			var sc = attack_fx._gfx.get(k)
			if sc is PackedScene and not seen.has(k):
				seen[k] = true
				fresh.append([sc, "fx"])
	return near + fresh + far

# GFX-Szene zum Vorzeichnen: ohne Klänge, ohne eigenen Takt (Time_Manual: kein Kamerawackeln) -> Knoten oder null
static func _warm_instance(scene) -> Node3D:
	var inst = (scene as PackedScene).instantiate() if scene is PackedScene else null
	if not inst is Node3D:
		if inst != null:
			inst.free()
		return null
	for c in inst.find_children("*", "", true, false):
		var sc = c.get_script() as Script
		if sc != null and sc.resource_path.get_file() == "gfx_sound_170.gd":
			c.get_parent().remove_child(c)
			c.free()
	if "Time_Manual" in inst:
		inst.Time_Manual = true
	return inst

# GFX, die nach dem Ladebildschirm neu geladen wurden (Fertigkeit gelernt, Ausrüstung gewechselt, Statuseffekte;
# attack_fx.gd fresh): unter GL je Bild eine winzig (LATE_WARM_SCALE, unsichtbar: höchstens 4 Pixel) und eingefroren vor der
# Kamera LATE_WARM_FRAMES Bilder lang zeichnen. GL übersetzt Shader synchron beim ersten Zeichnen; das erste Zaubern einer
# neu gelernten Fertigkeit hing (破魔斩 im Welt-Test: ein Bild mit ~0,75 s). So liegt ein Teil davon beim Lernen bzw.
# Ausrüsten (danach ~0,55 s). Den Rest übersetzt GL erst beim ersten Zeichnen im Bild an der Figur (gemessen: weder
# laufend in einem Neben-Viewport derselben Welt noch eingefroren vor der Kamera vorab; nur das echte Abspielen an der Figur,
# und das wäre zu sehen - Blitze übernehmen den Maßstab nicht). Native GFX (Performance-Fahrplan 3, C2) haben feste,
# vorgewärmte Shader und entgehen dem ganz. Vulkan übersetzt im Hintergrund (Ubershader): dort nichts zu tun.
func _warm_late() -> void:
	for e in _late_warm.duplicate():
		e[1] -= 1
		if e[1] <= 0:
			_late_warm.erase(e)
			if is_instance_valid(e[0]):
				e[0].queue_free()
	if attack_fx == null or (attack_fx.fresh.is_empty() and _warm_rest.is_empty()):
		return
	# Vulkan übersetzt selbst im Hintergrund; ein langsamer Rechner (S1: Szene teurer als WARM_LATE_MS) stockte beim Nachwärmen
	# länger als beim ersten Zeigen - dort übersetzt GL erst, wenn die GFX wirklich erscheint
	if RenderingServer.get_current_rendering_method() != "gl_compatibility" or warm_cost_ms > WARM_LATE_MS:
		attack_fx.fresh.clear()
		_warm_rest.clear()
		return
	var cam = get_viewport().get_camera_3d()
	if cam == null:
		return
	var scene = attack_fx._gfx.get(attack_fx.fresh.pop_front()) if not attack_fx.fresh.is_empty() else _warm_rest.pop_front()
	var inst = _warm_instance(scene)
	if inst == null:
		return
	inst.name = "Nachwaermen"
	inst.position = Vector3(0.0, 0.0, -2.0)
	inst.scale = Vector3.ONE * LATE_WARM_SCALE
	cam.add_child(inst)
	_late_warm.append([inst, LATE_WARM_FRAMES])
	late_warmed += 1

func _hide_loading() -> void:
	if _load_screen != null:
		_load_screen.hide_from(aui)

# Ladebildschirm bis die gemeldeten NPCs da und ihre Modelle gebaut sind (dazu veraltete Karten-Effekte neu, B10)
func _wait_npcs(expected: int) -> void:
	var t0 = Time.get_ticks_msec()
	var end = t0 + NPC_WAIT_MS
	var got = false
	while Time.get_ticks_msec() < end and (npcs.size() < expected or not _build_queue.is_empty() or not _gfx_queue.is_empty()):
		if npcs.size() < expected and _build_queue.is_empty() and _gfx_queue.is_empty() \
				and Time.get_ticks_msec() - maxi(t0, _npc_seen_ms) > NPC_QUIET_MS:
			_lt("NPC-Daten (%d von %d gemeldeten, Rest nicht mehr in Sicht)" % [npcs.size(), expected])
			break
		if not got and npcs.size() >= expected:
			got = true
			_lt("NPC-Daten (%d, %d Modelle zu bauen)" % [npcs.size(), _build_queue.size()])
		var todo = _build_queue.size()
		_progress(1.0 if todo == 0 else 0.9 + 0.1 * float(built_models) / float(built_models + todo))
		await get_tree().process_frame

func _texts() -> Dictionary:
	return TEXTS.get(login.language, TEXTS["Deu"])

func _progress(f: float) -> void:
	if _load_screen != null:
		_load_screen.progress(f)


# ====================================================
# LADEN
# ====================================================
func _load() -> String:
	var root_dir = str(login.settings.value("maps_root"))
	var path = map_scene_path(root_dir, map_name)
	if not ResourceLoader.exists(path):
		return _texts()["map_missing"] % [map_name, path]
	_progress(0.05)
	await get_tree().process_frame # Ladebildschirm zeigen
	await get_tree().process_frame
	_release_world_caches() # die alte Welt ist jetzt frei (queue_free im Bild des Wechsels)
	# Laden auf dem Hauptthread (s31: mehrere Sekunden ohne Netz; das Zeitlimit von Server und Client ist darum 30 s, B16).
	# ResourceLoader.load_threaded_request blieb in Tests manchmal für immer IN_PROGRESS (erstes bzw. zweites Betreten).
	_lt("Ladebildschirm")
	# Daten im Hintergrund schon vor der Map (Performance-Fahrplan P2e: seit die eigene Figur schnell ist, wartete das Laden
	# sonst bis zu 0,5 s auf die Quests); Quests indizieren (tasks.data, gut 1 s)
	quest_data = QuestData.new()
	_quest_thread = Thread.new()
	_quest_thread.start(quest_data.open.bind(str(login.settings.value("data_root")), login.language))
	# Fertigkeiten: Beschreibungs-Skripte der Spieldaten (Lua, gut 1 s) ebenso
	if ResourceLoader.exists(SKILL_DATA):
		skill_data = load(SKILL_DATA).new(load(FILES).new(str(login.settings.value("data_root"))), login.language)
		skill_data.host_level = int(info["char"].get("level", 1))
		_skill_thread = Thread.new()
		_skill_thread.start(skill_data.open)
	# Statuseffekte: Art, Symbol, Text (configs), GFX (buff_gfx.lua) ebenso (~0,1 s)
	if ResourceLoader.exists(BUFF_DATA):
		buff_data = load(BUFF_DATA).new(load(FILES).new(str(login.settings.value("data_root"))), login.language)
		_buff_thread = Thread.new()
		_buff_thread.start(buff_data.open)
	# Gegenstands-Beschreibungen: Lua-Skripte itemdesc + global_string, item_ext_desc.txt (~0,2 s) ebenso
	if ResourceLoader.exists(ITEM_DESC):
		_item_desc = load(ITEM_DESC).new(load(FILES).new(str(login.settings.value("data_root"))), login.language)
		_desc_thread = Thread.new()
		_desc_thread.start(_item_desc.open)
	# Wegekarte der Autoroute ebenso (~0,2 s)
	movemap = load(MOVEMAP).new()
	_movemap_thread = Thread.new()
	_movemap_thread.start(_load_movemap.bind(load(FILES), str(login.settings.value("data_root"))))
	var scene = load(path) as PackedScene
	if scene == null:
		return _texts()["map_missing"] % [map_name, path]
	_lt("Map laden")
	_share_shaders(scene) # vor dem Instanzieren: gleiche GFX-Shader = ein Objekt (spart das Übersetzen je Kopie)
	_progress(0.55)
	map_root = scene.instantiate()
	add_child(map_root)
	_ensure_light()
	_lt("Map einhängen")
	tiles = map_root.get_node_or_null(TILES_NODE)
	# Sonne / Umgebung blendet ab hier der Client nach dem Tag-Nacht-Faktor über (_update_day_night), nicht mehr die Map
	for n in [tiles, map_root.get_node_or_null("Objects")]:
		if n != null and "Switch_Light" in n:
			n.Switch_Light = false
	day_night.moon = -1.0 # Mondlicht-Gebiet beim Betreten sofort, ohne Übergang
	_light_key = []
	_sun_key = []
	_sun_base = Vector3.ZERO
	if tiles != null:
		# Kacheln um den Startpunkt (Lade-Thread, je Bild eine eingehängt); mit ihnen kommt die Kollision
		tiles.share_hook = _share_shaders
		tiles.tile_hook = _nativize_tile
		tiles.tile_loaded.connect(_on_tile_loaded)
		tiles.Stage_Budget_Us = 0 # hinter dem Ladebildschirm jede Kachel auf einmal
		apply_sight(int(login.settings.value("sight")))
		var at = Vector3(float(info["pos"][0]), float(info["pos"][1]), float(info["pos"][2]))
		tiles.focus_point = at
		tiles.update_at(at)
		while not tiles.ready_at(at):
			await get_tree().process_frame
		_lt("Kacheln (%d von %d)" % [tiles.loaded.size(), tiles.Tiles.size()])
		print("Welt: Kacheln %s" % ", ".join(tiles.loaded.keys().map(func(k): return "%s Laden %d ms, Einhängen %.0f ms %s" % [
			k, int(tiles.load_ms.get(k, 0)), float(tiles.attach_ms.get(k, 0.0)), str(tiles.attach_parts.get(k, []))])))
	_setup_fog()
	_collect_water()
	_lt("Nebel")
	_progress(0.65)
	await get_tree().process_frame
	if tiles != null:
		collision_info = {"source": "Kacheln", "tiles": tiles.loaded.size(), "errors": []} # Kollision liegt in den Kacheln
	else:
		await _build_collision(root_dir)
	_progress(0.8)
	await get_tree().process_frame
	npc_data = NpcData.new()
	npc_data.my_level = int(info["char"].get("level", 1))
	var npc_err = npc_data.open(str(login.settings.value("data_root")), login.language, map_root)
	if npc_err != "":
		warnings.append("NPCs ohne Namen: " + npc_err)
	WorldNpc.loops_of = _loops_of_ecm
	item_data = ItemData.new()
	item_data.elements = npc_data.elements
	item_data.files = load(FILES).new(str(login.settings.value("data_root")))
	item_data.language = login.language
	_lt("Spieldaten")
	_progress(0.85)
	await get_tree().process_frame
	factory = _player_script.new(str(login.settings.value("data_root")))
	var c: Dictionary = info["char"]
	var own_equip = _equip_dict(info.get("equip", []))
	var err = factory.build(int(c["race"]), int(c["gender"]), int(c["class"]), c.get("appearance", {}), _actions(own_equip),
		equip_models(own_equip, int(c["race"]), int(c["class"]), int(c["gender"])))
	if err != "":
		return _texts()["model"] % err
	_lt("eigene Figur")
	var height = maxf(1.0, factory.bounds().size.y)
	player = LocalPlayer.new()
	player.name = "Spieler"
	add_child(player)
	player.setup(factory.detach(), height)
	player.water = water
	player.set_body(int(c["race"]), int(c["gender"]))
	player.suffix = _suffix(own_equip)
	player.thief = int(c["class"]) == SneakFade.THIEF_CLASS
	apply_sight(int(login.settings.value("sight")))
	apply_shadow(int(login.settings.value("shadow")))
	attack_fx = AttackFx.new()
	attack_fx.name = "Angriffe"
	if hitch_log == null:
		hitch_log = HitchLog.new()
		hitch_log.name = "Haenger"
		hitch_log.world = self
		add_child(hitch_log)
	attack_fx.store = login.get("fx_store") if login != null else null # Vorrat aller Fertigkeits-Effekte (fx_store.gd)
	add_child(attack_fx)
	waves = WaterWaves.new()
	waves.name = "Wasserwellen"
	waves.attack_fx = attack_fx
	waves.water = water
	add_child(waves)
	soul_fx = SoulFx.new()
	soul_fx.name = "Seelen-Kugeln"
	soul_fx.attack_fx = attack_fx
	add_child(soul_fx)
	var overlay = CanvasLayer.new()
	overlay.name = "Anzeigen"
	overlay.layer = MirrorView.OVERLAY_LAYER # über dem gespiegelten 3D-Bild, unter der Oberfläche
	add_child(overlay)
	lens_flare = LensFlare.new()
	lens_flare.name = "Linsenreflex"
	lens_flare.camera = player.camera
	lens_flare.building_range = SIGHT[sight_level][0] + SIGHT_BLOCK
	lens_flare.is_building = func(b): return _building_bodies().has(b)
	LensFlare.enabled = bool(login.settings.value("sunflare"))
	if sky != null:
		lens_flare.setup(sky._imp)
	overlay.add_child(lens_flare)
	bubbles = BubbleText.new()
	bubbles.name = "Zahlen"
	bubbles.camera = player.camera
	overlay.add_child(bubbles)
	var aerr = attack_fx.setup(str(login.settings.value("data_root")))
	if aerr != "":
		warnings.append(aerr)
	else:
		attack_fx.prewarm(player.model, _actions(own_equip)) # GFX der eigenen Angriffe (sonst ruckelt der erste)
		# native Karten-GFX und CoGfx (eigene Figur samt Waffen, schon geladene Kacheln) gegen Platzhalter (C1d); danach baut
		# die Fabrik Waffen gleich so
		attack_fx.nativize_tree(map_root)
		attack_fx.nativize_tree(player.model)
		if factory != null:
			factory.nativize = attack_fx.nativize_scene
		_scan_map_gfx()
	if GpuAnim.enabled:
		GpuAnim.warm_variants()
	_lt("Angriffs-GFX")
	player.manual_move.connect(_on_manual_move)
	player.action_cut.connect(_on_action_cut)
	player.move_marked.connect(_on_move_marked)
	var pos: Array = info["pos"]
	player.place(Vector3(pos[0], pos[1] + 0.05, pos[2]), float(info.get("dir", 0.0)))
	if tiles != null:
		tiles.focus = player # ab jetzt Kacheln um die Figur
		tiles.Stage_Budget_Us = TILE_STAGE_US
	player.picked.connect(select_target)
	player.route_finished.connect(_on_route_finished)
	player.route_stuck.connect(_on_route_stuck)
	while _movemap_thread.is_alive():
		await get_tree().process_frame
	_lt("warten Wegekarte")
	var merr = _movemap_thread.wait_to_finish()
	_movemap_thread = null
	if merr != "":
		warnings.append("Autoroute ohne Wegekarte: " + merr)
		movemap = null
	while _quest_thread.is_alive():
		await get_tree().process_frame
	_lt("warten Quests")
	var qerr = _quest_thread.wait_to_finish()
	_quest_thread = null
	if qerr != "":
		warnings.append("Quests: " + qerr)
	if _skill_thread != null:
		while _skill_thread.is_alive():
			await get_tree().process_frame
		_lt("warten Fertigkeiten")
		var serr = _skill_thread.wait_to_finish()
		_skill_thread = null
		if serr != "":
			warnings.append("Fertigkeiten: " + serr)
			skill_data = null
	if _buff_thread != null:
		while _buff_thread.is_alive():
			await get_tree().process_frame
		_lt("warten Statuseffekte")
		var berr = _buff_thread.wait_to_finish()
		_buff_thread = null
		if berr != "":
			warnings.append("Statuseffekte: " + berr)
			buff_data = null
		else:
			for e in buff_data.errors:
				warnings.append("Statuseffekte: " + e)
	if _desc_thread != null:
		while _desc_thread.is_alive():
			await get_tree().process_frame
		_lt("warten Texte")
		var derr = _desc_thread.wait_to_finish()
		_desc_thread = null
		if derr != "":
			warnings.append("Gegenstands-Beschreibungen: " + derr)
			_item_desc.close()
			_item_desc = null
		for e in (_item_desc.errors if _item_desc != null else []):
			warnings.append("Gegenstands-Beschreibungen: " + str(e))
		item_data.desc = _item_desc
	quest_data.elements = npc_data.elements
	quest_data.player = {"name": c["name"], "level": int(c.get("level", 1)), "race": int(c["race"]),
		"class": int(c["class"]), "gender": int(c["gender"])}
	_make_hud()
	if hud != null and player != null:
		hud.warm_midmap(player.global_position)
	_lt("HUD")
	_progress(0.9)
	await get_tree().process_frame
	return ""

# Ladeschritt beendet: Dauer seit dem vorigen merken (load_times) und sofort ausgeben - hängt das Laden (Laptop), zeigt das
# Log den letzten fertigen Schritt (Docs/Laptop-Ladediagnose.sh); dazu der belegte Speicher des Prozesses
func _lt(label: String) -> void:
	var now = Time.get_ticks_msec()
	load_times[label] = now - _load_mark
	_load_mark = now
	print("Welt: Ladeschritt %s - %d ms (seit Beginn %d ms, Speicher %d MB)" % [label, load_times[label], now - _load_begin,
		OS.get_static_memory_usage() / 1048576])

# HUD (bis zum Ende des Ladens unsichtbar: es liegt über dem Ladebildschirm)
func _make_hud() -> void:
	hud = Hud.new()
	add_child(hud)
	var err = hud.setup(str(login.settings.value("data_root")), login.language, int(login.settings.value("ui_skin")),
		map_name, int(info.get("world", 0)))
	if err != "":
		warnings.append("HUD: " + err)
	for w in hud.warnings:
		warnings.append("HUD: " + w)
	if hud.aui != null:
		hud.aui.visible = ready_in_world
	var c: Dictionary = info["char"]
	hud.set_stats({"name": c["name"], "level": c["level"], "class": c["class"], "hp": info.get("hp", 0),
		"max_hp": info.get("max_hp", info.get("hp", 1)), "mp": info.get("mp", 0), "max_mp": info.get("max_mp", info.get("mp", 1)),
		"exp": info.get("exp", 0), "exp_next": info.get("exp_next", 0), "exp_split": info.get("exp_split", 0)})
	hud.target_requested.connect(select_target)
	hud.npc_option.connect(_on_npc_option)
	hud.quest_abandon_requested.connect(_abandon)
	hud.award_task_requested.connect(_award_task)
	hud.free_item_requested.connect(_free_item)
	hud.quest_entries = func(): return quest_data.log_entries(func(tid): return npc_data.info(tid)["name"], hud.texts()) if quest_data != null and quest_data.tasks != null else []
	hud.npc_closed.connect(func(): talk_npc = 0)
	hud.npc_service_requested.connect(_on_npc_service)
	hud.transmit_requested.connect(_on_transmit)
	hud.travel_requested.connect(travel_to)
	hud.items = item_data
	hud.me = {"name": c["name"], "level": int(c.get("level", 1)), "race": int(c["race"]), "class": int(c["class"]),
		"gender": int(c["gender"]), "appearance": c.get("appearance", {})}
	hud.equip_models = func(e: Dictionary): return equip_models(e, int(c["race"]), int(c["class"]), int(c["gender"]))
	hud.update_portrait() # Gesicht im Kopf-Fenster (GUI-Fahrplan G4)
	hud.equip_requested.connect(_equip)
	hud.use_requested.connect(_use_bag)
	hud.destroy_requested.connect(_destroy)
	hud.unequip_requested.connect(_unequip)
	hud.move_item_requested.connect(_move_item)
	hud.pos_route_requested.connect(_route_pos)
	hud.target_route_requested.connect(_route_target)
	hud.revive_requested.connect(_revive)
	hud.skills = skill_data
	hud.buffs = buff_data
	hud.seals = seals
	hud.ping_source = session.net.ping_ms if session != null and session.net != null else Callable()
	hud.set_server_info(server_info, day_night)
	hud.set_buffs(buffs.get(my_id, []))
	hud.shortcut_requested.connect(_set_shortcut)
	hud.skills_seen_requested.connect(_skills_seen)
	hud.skill_info = skill_info
	hud.cooldowns = cooldowns
	hud.skill_use_requested.connect(use_skill)
	hud.skill_learn_requested.connect(_learn_skill)
	hud.basic_action_requested.connect(_basic_action)
	if not _skills_state.is_empty():
		hud.set_skills(_skills_state)
	hud.route_npc_requested.connect(route_npc)
	# Klick auf Gebietskarte / Minimap: über Teleporter, wenn das kürzer ist (B31e), sonst zu Fuß wie bisher
	hud.map_route_requested.connect(func(xz: Vector2): travel_to(map_name, Vector3(xz.x, NAN, xz.y), hud.texts()["map_point"]))
	hud.precinct = precinct
	hud.map_monsters = _map_monsters()
	hud.set_route_target(route.get("goal"))
	if quest_data != null:
		quest_data.set_ui(hud.aui)
		quest_data.item_count = _bag_count
		quest_data.my_buffs = func(): return hud.my_buffs if hud != null else [] # Effekt-Bedingungen (m_PremBuff)
		quest_data.money_text = func(copper): return hud.money_text(copper) if hud != null else str(copper)
		hud.award_state = quest_data.award_state # Shylias Markt (Z5)
		hud.item_count = _bag_count
		hud.quest_text = quest_data.format_text
		for w in quest_data.warnings:
			warnings.append("Quests: " + w)
		_icons = {}
		_refresh_quests()
	hud.say_requested.connect(_say)
	hud.leave_requested.connect(leave)
	hud.quit_requested.connect(quit_game)
	hud.skin_requested.connect(_switch_skin)
	hud.settings = login.settings # dieselbe Datei wie der Login (sonst überschriebe der eine die Werte des anderen)
	hud.restart_requested.connect(_restart_renderer)
	hud.sight_changed.connect(apply_sight)
	hud.shadow_changed.connect(apply_shadow)

# "Fenster wechseln": HUD im anderen Skin neu bauen (Chat und Ziel bleiben)
func _switch_skin(skin: int) -> void:
	login.settings.set_value("ui_skin", skin)
	login.settings.save()
	var lines: Array = hud.chat_lines
	var log: Array = hud.chat_log
	remove_child(hud)
	hud.queue_free()
	_make_hud()
	hud.set_chat_lines(lines, log)
	if target_id != 0:
		select_target(target_id)

# Ältere Map-Importe haben kein Licht ("Sun" / "Environment"): Licht aus den Spieldaten, sonst
# ein einfaches Standardlicht
func _ensure_light() -> void:
	if map_root.get_node_or_null("Sun") != null:
		return
	var imp = load(IMPORTER).new(str(login.settings.value("data_root")))
	var trn2: String = imp.find_game_file("maps/%s/%s.trn2" % [map_name, map_name])
	light_added = "Spieldaten" if trn2 != "" and load(WORLD).new(imp).build_light(trn2, map_root) else "Standard"
	if light_added == "Standard":
		_default_light()
	var objects = map_root.get_node_or_null("Objects")
	if objects != null and objects.has_method("apply_time"):
		objects.set("_light_night", null) # Tag / Nacht auf das neue Licht anwenden
		objects.apply_time()
	print("Welt: Map %s ohne Licht importiert, Licht (%s) ergänzt; für Licht, Spawns und NPC-Modelle die Map im Editor neu importieren (Leiste ECM-GFX-MAP)" % [map_name, light_added])

# Nebel-Bereiche der Map aus den Spieldaten (.ecwld / .ecbsd, im Export umgewandelt; angelica_world.gd fog_areas)
func _setup_fog() -> void:
	fog = null
	sky = null
	var imp = load(IMPORTER).new(str(login.settings.value("data_root")))
	var trn2: String = imp.find_game_file("maps/%s/%s.trn2" % [map_name, map_name])
	if trn2 == "":
		return
	var areas: Array = load(WORLD).new(imp).fog_areas(trn2)
	if areas.is_empty():
		warnings.append("Map %s ohne Nebel-Bereiche" % map_name)
		return
	var synth = not DayNight.MOON.has(map_name) # nachgebildete Nacht, wo die Daten keine haben (L5)
	var env = _environment()
	if env != null: # Himmel (H1): vor dem Nebel, sein Ersatz der Map (Sumpf in s4) ändert die Nebelfarben
		sky = SkyScript.new()
		sky.setup(env, areas, map_name, imp, synth)
	fog = Fog.new()
	fog.setup(areas, synth)
	if sky != null and info.has("pos"): # Bilder des Startbereichs gleich laden (hinter dem Ladebildschirm)
		sky.preload_area(fog.area_at(Vector3(float(info["pos"][0]), float(info["pos"][1]), float(info["pos"][2]))))

# Sichtweite anwenden (Einstellung sight, Regler im Einstellungsfenster wirkt sofort): Kamera-Weite, Nebel-Faktor, Weite
# der Gebäude (visibility_range der Netze) und der Effekte / Modelle (angelica_world_objects.gd Load_Radius)
func apply_sight(level: int) -> void:
	note_event("Sicht", "%d -> %d" % [sight_level, clampi(level, 0, SIGHT.size() - 1)])
	sight_level = clampi(level, 0, SIGHT.size() - 1)
	var s: Array = SIGHT[sight_level]
	if player != null and player.camera != null:
		player.camera.far = maxf(CAMERA_FAR, maxf(s[0], s[1]) + SIGHT_BLOCK + 200.0) # weite Stufen: bis hinter die Ladeweite
	if fog != null:
		fog.fog_times = s[2]
		fog.fog_cap = (maxf(s[0], s[1]) + SIGHT_BLOCK) if tiles != null else 0.0 # Nebelende höchstens bis zum Kachel-Radius
		fog.apply(_environment())
	if lens_flare != null:
		lens_flare.building_range = s[0] + SIGHT_BLOCK # Gebäude verdecken die Sonne nur, so weit sie gezeichnet werden
	if map_root == null:
		return
	if tiles != null: # Kacheln: Weiten an den Kachel-Knoten (gilt auch für nachgeladene), Kacheln bis zur größeren Weite
		get_viewport().use_occlusion_culling = sight_level >= OCCLUSION_FROM
		# den Verdecker-Baum baut Godot bei jeder Kachel ganz neu, auf allen Kernen: in der höchsten Qualität (Vorgabe) 0,7 - 1,2 s
		# Rechenzeit und danach 5 lange Bilder, in der mittleren 0,3 s und keins (H5)
		RenderingServer.viewport_set_occlusion_culling_build_quality(RenderingServer.VIEWPORT_OCCLUSION_BUILD_QUALITY_MEDIUM)
		tiles.Building_Margin = SIGHT_MARGIN
		tiles.Building_Range = s[0] + SIGHT_BLOCK
		tiles.Object_Radius = s[1] + SIGHT_BLOCK
		tiles.Load_Radius = maxf(s[0], s[1]) + SIGHT_BLOCK
		return
	var b = map_root.get_node_or_null("Buildings")
	if b != null:
		for gi in b.find_children("*", "GeometryInstance3D", true, false):
			gi.visibility_range_end = s[0] + SIGHT_BLOCK
			gi.visibility_range_end_margin = SIGHT_MARGIN
			gi.layers |= ModelLight.SHADOW_LAYER # Gebäude werfen Schatten (Licht-Fahrplan L4)
	var tn = map_root.get_node_or_null("Terrain")
	if tn != null: # Gelände wirft Schatten (L5: die gebackenen sind herausgerechnet)
		for gi in tn.find_children("*", "GeometryInstance3D", true, false):
			gi.layers |= ModelLight.SHADOW_LAYER
	var objects = map_root.get_node_or_null("Objects")
	if objects != null and "Load_Radius" in objects:
		objects.Load_Radius = s[1] + SIGHT_BLOCK

# Echte Schatten der Sonne (Einstellung shadow, Regler wirkt sofort; Licht-Fahrplan L4): werfen nur Figuren, Gebäude und
# Map-Modelle (Render-Ebene ModelLight.SHADOW_LAYER), empfangen Figuren (Licht-Teil), Gelände und Gebäude (bis zur Helligkeit
# eines gebackenen Schattens). Richtung = feste Lichtrichtung der Map wie im Original.
# Unter OpenGL (S14) ist die Schatten-Art fest in jedes übersetzte Material-Programm eingebaut (an / aus, Zahl der Zonen):
# ein Wechsel übersetzte alle Materialien der Welt neu, im Hauptthread (Laptop: über eine Minute eingefroren). Darum dort
# immer GL_SHADOW_SPLITS Zonen, die Stufen ändern nur Weite und Größe der Schattenkarte; "aus" lässt die Schatten an, aber
# ohne Werfer (Maske 0: die Karte bleibt leer, alles gilt als beleuchtet) - sofern die Materialien schon Schatten hatten
# (gl_shadow_ready). Wer mit Schatten 0 startet, hat echtes Aus (je Pixel am billigsten); das erste Einschalten übersetzt
# dann einmal, mit Hinweis vorher (_shadow_after_hint). Vulkan übersetzt im Hintergrund: dort die Tabelle SHADOW wie immer.
func apply_shadow(level: int) -> void:
	var lv = clampi(level, 0, SHADOW.size() - 1)
	var gl = shadow_gl_fixed and Renderer.current() == "opengl"
	if gl and lv > 0 and not gl_shadow_ready and ready_in_world and hud != null and DisplayServer.get_name() != "headless":
		if _shadow_hint_pending < 0:
			_shadow_after_hint.call_deferred()
		_shadow_hint_pending = lv
		note_event("Schatten", "%d -> %d angefragt (Hinweis)" % [_shadow_set, lv])
		shadow_level = lv
		hud.add_system("Schatten werden vorbereitet ...")
		return
	_set_shadow(lv, gl)

func _set_shadow(lv: int, gl: bool) -> void:
	note_event("Schatten", "%d -> %d" % [_shadow_set, lv])
	_shadow_set = lv
	shadow_level = lv
	var sun = map_root.get_node_or_null("Sun") if map_root != null else null
	if sun is DirectionalLight3D:
		gl_shadow_ready = configure_sun(sun, shadow_level, gl, gl_shadow_ready)

# Sonne für eine Schatten-Stufe einstellen (auch die Grafik-Vorbereitung shader_prep.gd, damit sie dieselben Shader-Varianten
# übersetzt) -> gl_ready danach (unter OpenGL: Materialien haben Schatten-Varianten)
static func configure_sun(sun: DirectionalLight3D, lv: int, gl: bool, gl_ready: bool) -> bool:
	var s: Array = SHADOW[lv]
	if gl and lv == 0 and gl_ready:
		sun.shadow_enabled = true # Schatten-Art bleibt, nur nichts wirft mehr einen
		sun.shadow_caster_mask = 0
		sun.directional_shadow_max_distance = GL_SHADOW_OFF_DISTANCE
		RenderingServer.directional_shadow_atlas_set_size(GL_SHADOW_OFF_ATLAS, true)
		return gl_ready
	sun.shadow_enabled = lv > 0
	if lv == 0:
		return gl_ready
	var splits = GL_SHADOW_SPLITS if gl else int(s[1])
	sun.shadow_caster_mask = ModelLight.SHADOW_LAYER
	sun.directional_shadow_max_distance = float(s[0])
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if splits <= 1 else (
		DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if splits == 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.8
	sun.shadow_blur = GL_SHADOW_BLUR if gl else 1.5
	RenderingServer.directional_shadow_atlas_set_size(int(s[2]), true)
	return gl_ready or gl

# Erstes Einschalten unter OpenGL nach einem Start ohne Schatten: der Hinweis im Chat soll zu sehen sein, bevor GL alle
# Materialien neu übersetzt - erst zwei Bilder zeichnen, dann die zuletzt gewählte Stufe setzen
func _shadow_after_hint() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var lv = _shadow_hint_pending
	_shadow_hint_pending = -1
	if lv >= 0 and is_inside_tree():
		_set_shadow(lv, shadow_gl_fixed and Renderer.current() == "opengl")

# Hänger-Protokoll (S13): Ereignis zählen (int) oder beschreiben (Text, z.B. "Schatten 2 -> 0")
func note_event(kind: String, v: Variant = 1) -> void:
	if v is int:
		_events[kind] = int(_events.get(kind, 0)) + v
	else:
		_events[kind] = v

func take_events() -> Dictionary:
	var e = _events
	_events = {}
	return e

# Werfen Figuren / Gebäude gerade Schatten? (unter OpenGL ist "aus" Sonne an, aber ohne Werfer)
func shadows_visible() -> bool:
	var sun = map_root.get_node_or_null("Sun") if map_root != null else null
	return sun is DirectionalLight3D and sun.shadow_enabled and sun.shadow_caster_mask != 0

# Wasser (B11): das Original spiegelt die Szene im Wasser - hier die Farbe von Nebel / Himmel der Gegend (Tag / Nacht, sonst
# leuchtete es nachts türkis); den Grund sieht man durch den Nebel unter Wasser (fest wie das Original: 1 - 50 m türkis,
# fog.gd UW_CAMERA), dazu Farbe und Richtung der Sonne für das Glanzlicht; gesetzt nur bei Änderung
func _collect_water() -> void:
	water.setup(map_root) # Wasserspiegel zum Schwimmen (water.gd)
	if player != null:
		player.water = water
	_water_mats.clear()
	_water_key = []
	_water_t = 0.0
	var wn = map_root.get_node_or_null("Water") if map_root != null else null
	if wn == null:
		return
	for mi in wn.get_children():
		if mi is MeshInstance3D and mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var m = mi.get_active_material(s)
				if m is ShaderMaterial and not m in _water_mats:
					_water_mats.append(m)

func _update_water() -> void:
	if _water_mats.is_empty():
		return
	var sky = Color.BLACK
	var f: Array = fog.current() if fog != null else []
	if not f.is_empty():
		sky = f[2]
	elif _environment() != null:
		sky = _environment().background_color
	var sun = map_root.get_node_or_null("Sun")
	var sun_col = Color(1.0, 0.95, 0.85)
	var sun_dir = Vector3(-0.4, -0.8, -0.45)
	if sun is DirectionalLight3D:
		sun_col = sun.light_color
		sun_dir = -sun.global_basis.z.normalized()
	var uw: Array = fog.underwater_at(player.global_position, dn) if fog != null and player != null else []
	var key = [sky, sun_col, sun_dir, uw]
	if key == _water_key:
		return
	_water_key = key
	for m in _water_mats:
		m.set_shader_parameter("sky_color", Vector3(sky.r, sky.g, sky.b))
		m.set_shader_parameter("specular_color", Vector3(sun_col.r, sun_col.g, sun_col.b))
		m.set_shader_parameter("sun_direction", sun_dir)
		if uw.size() >= 3:
			var uc: Color = uw[2]
			m.set_shader_parameter("uw_color", Vector3(uc.r, uc.g, uc.b))
			m.set_shader_parameter("uw_start", float(uw[0]))
			m.set_shader_parameter("uw_end", maxf(float(uw[1]), float(uw[0]) + 0.1))

# Materialien des Wassers (Test)
func water_materials() -> Array:
	return _water_mats

func _environment() -> Environment:
	var we = map_root.get_node_or_null("Environment") if map_root != null else null
	return we.environment if we is WorldEnvironment else null

func _night() -> bool:
	if tiles != null:
		return bool(tiles.Night)
	var objects = map_root.get_node_or_null("Objects") if map_root != null else null
	return objects != null and bool(objects.get("Night"))

# Teil-Knoten der Map (Terrain, Buildings, Objects): bei Kacheln die der eingehängten Kacheln, sonst der eine der Map
func map_nodes(part: String) -> Array:
	if map_root == null:
		return []
	if tiles != null:
		return tiles.loaded.values().map(func(t): return t.get_node_or_null(part)).filter(func(n): return n != null)
	var n = map_root.get_node_or_null(part)
	return [n] if n != null else []

# Körper der Gebäude-Kollision: bei Kacheln je eingehängter Kachel einer (KollisionGebaeude), sonst der eine der Map
func _building_bodies() -> Array:
	if tiles != null:
		return map_nodes("KollisionGebaeude")
	return [_buildings] if _buildings != null else []

# Knoten, die zur Map gehören (Instanzen in der Map-Szene oder in einer Kachel)
func _map_owned(n: Node) -> bool:
	return n.owner == map_root or (tiles != null and n.owner != null and n.owner.get_parent() == tiles)

func _default_light() -> void:
	var sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(30.0), 0.0)
	map_root.add_child(sun)
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.65, 0.8)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.55, 0.55)
	ModelLight.set_ambient(env.ambient_light_color) # Figuren-Shader (Licht-Fahrplan L1)
	var we = WorldEnvironment.new()
	we.name = "Environment"
	we.environment = env
	map_root.add_child(we)

func _add_terrain_collision() -> void:
	var terrain = map_root.get_node_or_null("Terrain")
	if terrain == null:
		warnings.append("Map ohne Terrain")
		return
	for mi in terrain.get_children():
		if mi is MeshInstance3D and mi.mesh != null:
			var shape = mi.mesh.create_trimesh_shape()
			if shape != null:
				_add_static("Boden_" + String(mi.name), shape, mi.global_transform)

func _add_static(node_name: String, shape: Shape3D, xform: Transform3D = Transform3D.IDENTITY) -> StaticBody3D:
	var body = StaticBody3D.new()
	body.name = node_name
	body.transform = xform
	var cs = CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	return body

# Vorab gespeicherte Gebäude-Kollision der Map (Map-Import, angelica_buildings.gd collision_shape), null wenn sie fehlt oder
# von einem anderen Stand des Kollisions-Codes stammt (dann rechnet _load sie wie bisher)
func _stored_collision(path: String) -> ConcavePolygonShape3D:
	if not ResourceLoader.exists(path) or not ResourceLoader.exists(BUILDINGS):
		return null
	var shape = load(path) as ConcavePolygonShape3D
	if shape == null:
		return null
	# im exportierten Spiel gibt es keinen Quelltext für den Stempel - die Kollision kommt dort frisch aus dem Export
	if not OS.has_feature("template") and str(shape.get_meta("collision_code", "")) != load(BUILDINGS).collision_stamp():
		return null
	return shape

# map.bht des Server-Ordners der Map (Hauptwelt in Server/maps.json)
func _bht_path() -> String:
	if not ResourceLoader.exists(SPAWNS):
		return ""
	var spawns = load(SPAWNS)
	var src: Array = spawns.sources(map_name)
	if src.is_empty():
		return ""
	var p = spawns.server_dir().path_join("data").path_join(src[0]["folder"]).path_join("map.bht")
	return p if FileAccess.file_exists(p) else ""

# im Thread: Kollision der Gebäude aus ihren Hüllen (wie das Original); ohne Gebäude-Liste die map.bht des Servers ->
# {faces, buildings, hulls, errors, source}
func _building_faces(data_root: String, bht: String) -> Dictionary:
	var bld = load(BUILDINGS).new(load(IMPORTER).new(data_root))
	var r: Dictionary = bld.collision_faces(map_name)
	r["source"] = "Gebäude"
	if not (r["faces"] as PackedVector3Array).is_empty() or bht == "":
		return r
	var br = load(BRUSHES).new()
	if br.read(bht) != "":
		return r
	var faces = PackedVector3Array()
	for b in br.brushes:
		faces.append_array(br.triangles(b))
	return {"faces": faces, "buildings": 0, "hulls": br.brushes.size(), "errors": r["errors"], "source": "map.bht"}


# ====================================================
# NETZ
# ====================================================
func _physics_process(delta: float) -> void:
	if not ready_in_world or player == null:
		return
	player.input_enabled = not _leaving and not player.dead and (hud == null or not hud.text_focused())
	_check_talk()
	_send_t += delta
	if _send_t < 1.0 / Proto.MOVE_RATE:
		return
	var p = player.global_position
	var now = [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), snappedf(player.direction(), 0.01), player.state]
	if now != _last_sent or _send_t >= SEND_IDLE:
		session.send_move(p, player.direction(), player.state)
		_last_sent = now
		_send_t = 0.0

func _on_pushed(what: String, data: Dictionary) -> void:
	match what:
		"clock": # Tageszeit von Hand am Server geändert (server.gd set_time_of_day)
			_set_clock(data)
		"player_enter":
			_add_remote(data)
		"player_leave":
			var r = remotes.get(int(data.get("id", 0)))
			_forget_buffs(int(data.get("id", 0)))
			if r != null:
				r.queue_free()
				remotes.erase(int(data["id"]))
			if int(data.get("id", 0)) == target_id:
				_clear_target()
		"npc_enter":
			_npc_seen_ms = Time.get_ticks_msec()
			for e in data.get("list", []):
				_add_npc(e)
		"npc_leave":
			for id in data.get("ids", []):
				var n = npcs.get(int(id))
				_forget_buffs(int(id)) # auch beim Tod: die Effekte enden (der Server vergisst sie ohne Meldung)
				if n != null:
					if data.get("die", false):
						corpses.append(n) # Sterbe-Aktion und Ausblenden laufen weiter, auch ohne Eintrag in npcs
						var death = _npc_death.bind(n, data.get("info", {}).get(str(int(id)), {}))
						if attack_fx != null:
							attack_fx.after_impacts(n, death) # stirbt sichtbar erst nach dem Einschlag
						else:
							death.call()
					else:
						n.queue_free()
					npcs.erase(int(id))
				if int(id) == target_id:
					_clear_target()
				if int(id) == attacking:
					attacking = 0
		"chat":
			if hud != null:
				hud.add_chat(str(data.get("name", "?")), str(data.get("text", "")), int(data.get("channel", 0)),
					str(data.get("to", "")))
		"quests":
			if quest_data != null:
				quest_data.set_state(data)
				_refresh_quests()
		"quest_event":
			_quest_event(data)
		"inventory":
			_set_inventory(data)
		"gather_end":
			_gather_end(data)
		"use_end":
			_use_end(data)
		"player_equip":
			var re = remotes.get(int(data.get("id", 0)))
			if re != null:
				re.equip = data.get("equip", [])
				re.replace_model(_remote_model(re))
				re.suffix = _suffix(_equip_dict(re.equip))
		"hit":
			_on_hit(data)
		"heal":
			_on_heal(data)
		"buffs":
			_set_buffs(int(data.get("id", 0)), data.get("list", []), data.get("look", {}))
		"kill":
			if hud != null and int(data.get("exp", 0)) > 0:
				hud.add_info(hud.texts()["gain_exp"] % int(data["exp"]))
				_bubble(BubbleText.EXP, player, int(data["exp"]), 0) # BUBBLE_EXP über dem Kopf (cmd_receive_exp)
			if hud != null and int(data.get("bind", 0)) > 0:
				hud.add_info(hud.texts()["gain_bind"] % hud.money_text(int(data["bind"])))
		"die":
			var who = int(data.get("id", 0))
			if who == my_id:
				if attack_fx != null:
					attack_fx.after_impacts(player, _my_death)
				else:
					_my_death()
			elif remotes.has(who):
				if attack_fx != null:
					attack_fx.after_impacts(remotes[who], remotes[who].die)
				else:
					remotes[who].die()
		"revive":
			var rv = remotes.get(int(data.get("id", 0)))
			var rp: Array = data.get("pos", [])
			if rv != null and rp.size() == 3:
				rv.revive(Vector3(rp[0], rp[1], rp[2]))
		"stats":
			_set_stats(data)
		"seal":
			_set_seals(data)
		"skill_move":
			_skill_move(data)
		"skill_start":
			_other_skill(data)
		"skill_end":
			_skill_end(data)
		"cooldown":
			if hud != null:
				hud.set_cooldown(int(data.get("id", 0)), int(data.get("ms", 0)))
		"skill_switch":
			if hud != null:
				hud.set_switched(int(data.get("id", 0)), data.get("on", false))
		"skill_catalog":
			if hud != null:
				hud.set_catalog(data.get("list", []))
				_skills_state = _skills_export()
		"skill_forget":
			skill_info.erase(str(int(data.get("id", 0))))
			if hud != null:
				hud.remove_skill(int(data.get("id", 0)))
				_skills_state = _skills_export()
		"skill_info":
			skill_info[str(int(data.get("id", 0)))] = data.get("info", {})
			_add_skill_actions()
		"skill_new", "skill_level":
			if skill_data != null:
				skill_data.skill_class[int(data.get("id", 0))] = int(info["char"]["class"])
			if hud != null:
				hud.add_skill(int(data.get("id", 0)), int(data.get("level", 1)), what == "skill_new")
				_skills_state = _skills_export()
		"npc_move":
			var n = npcs.get(int(data.get("id", 0)))
			var from: Array = data.get("pos", [])
			var to: Array = data.get("to", [])
			if n != null and from.size() == 3 and to.size() == 3:
				n.move_to(Vector3(from[0], from[1], from[2]), Vector3(to[0], to[1], to[2]), float(data.get("speed", 1.0)))
		"pos_correct":
			var pos: Array = data.get("pos", [])
			if pos.size() == 3 and player != null:
				var to = Vector3(pos[0], pos[1], pos[2])
				if not _travel_echo(to):
					if tiles != null and not tiles.ready_at(to, TELEPORT_TILE_RADIUS):
						_place_after_tiles(to, float(data.get("dir", 0.0)))
					else:
						player.place(to, float(data.get("dir", 0.0)))

# Sprung an einen Ort ohne eingehängte Kacheln (Teleport in derselben Welt): die Figur steht dort ohne Physik, bis die
# Kacheln um das Ziel da sind (sonst fiele sie durch das fehlende Gelände), dann auf den Boden
func _place_after_tiles(to: Vector3, dir: float) -> void:
	player.global_position = to
	player.velocity = Vector3.ZERO
	player.set_physics_process(false)
	var end = Time.get_ticks_msec() + 15000
	while is_instance_valid(player) and tiles != null and not tiles.ready_at(to, TELEPORT_TILE_RADIUS) and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	if is_instance_valid(player):
		player.place(to, dir)
		player.set_physics_process(true)

func _on_state(entries: Array) -> void:
	for e in entries:
		if not e is Array or e.size() != 6:
			continue
		var r = remotes.get(int(e[0]))
		if r != null:
			r.update_state(Vector3(e[1], e[2], e[3]), float(e[4]), int(e[5]))

func _add_remote(data: Dictionary) -> void:
	var id = int(data.get("id", 0))
	if remotes.has(id) or factory == null:
		return
	var r = RemotePlayer.new()
	r.level = int(data.get("level", 1))
	r.cls = int(data.get("class", 0))
	r.race = int(data.get("race", 0))
	r.gender = int(data.get("gender", 0))
	r.appearance = data.get("appearance", {})
	r.equip = data.get("equip", [])
	r.suffix = _suffix(_equip_dict(r.equip))
	var built = _build_remote(r)
	var model = built[0]
	var height: float = built[1]
	var pos: Array = data.get("pos", [0, 0, 0])
	add_child(r)
	r.setup(id, str(data.get("name", "?")), model, height, Vector3(pos[0], pos[1], pos[2]), float(data.get("dir", 0.0)))
	if data.get("dead", false):
		r.die()
	remotes[id] = r


func _add_npc(e) -> void:
	if not e is Array or e.size() != 8 or npcs.has(int(e[0])):
		return
	var id = int(e[0])
	var i: Dictionary = npc_data.info(int(e[1]))
	var later = NpcModels.enabled and ready_in_world and i["scene"] != "" and not missing_models.has(i["scene"]) # im Spiel: Modell nachreichen (H5)
	var scene = _scene(i["scene"]) if not later else null
	var pending = later
	if later:
		pass
	elif scene != null and _stale.has(i["scene"]):
		scene = null # GFX von einem älteren GFX-Code: erst neu bauen (Warteschlange)
		pending = true
		_queue_build(i["scene"], id)
	elif scene == null:
		var ecm = npc_data.ecm_of(int(e[1]))
		if _built.has(ecm):
			scene = _built[ecm]
		elif ecm != "":
			pending = true
			_queue_build(ecm, id)
	var n = WorldNpc.new()
	n.setup(e, i, _native_scene(scene), npc_data.display_name(i, int(e[6])), npc_data.name_color(i, int(e[6])), pending)
	add_child(n)
	npcs[id] = n
	if later:
		npc_models.want(i["scene"], id)
	if quest_data != null and quest_data.tasks != null and i["npc"]:
		if ready_in_world and NpcModels.enabled:
			npc_models.want_icon(id)
		else:
			update_quest_icon(n)
	if i.get("mine", false) and int(i.get("task", 0)) != 0:
		_refresh_mine_glow.call_deferred() # neuer Quest-Sammelpunkt in Sicht

# Modell eines NPCs ohne umgewandelte Szene (npc_models.gd): aus der .ecm bauen, sonst der Platzhalter
func model_from_ecm(id: int) -> void:
	var n = npcs.get(id)
	if n == null or not is_instance_valid(n) or n.model != null:
		return
	var ecm = npc_data.ecm_of(n.tid)
	if ecm != "" and not _built.has(ecm):
		_queue_build(ecm, id)
	else:
		n.set_model(_native_scene(_built.get(ecm)), float(npc_data.info(n.tid)["scale"]))

# Modelle der Warteschlange bauen (je Bild höchstens BUILD_BUDGET_US, mindestens eins); Ring
# unter dem Ziel und Minimap nachführen
func _process(delta: float) -> void:
	if not corpses.is_empty():
		corpses = corpses.filter(func(c): return is_instance_valid(c))
	_update_ring()
	_update_head_info()
	_update_cursor()
	_update_move_mark()
	if player != null:
		player.move_locked = _move_locked()
	_update_waves()
	_update_figure_shadows(delta)
	_update_day_night(delta)
	if ready_in_world:
		_warm_late()
	MirrorView.face_labels(get_tree(), player.camera if player != null else null) # Namen zur Kamera (mirror_view.gd)
	if player != null:
		Pate.update(get_tree(), player.camera, get_viewport().get_visible_rect().size.y, aui.ui_scale())
	_water_t -= delta
	if _water_t <= 0.0:
		_water_t = WATER_CHECK
		_update_water()
	if _route_thread != null and not _route_thread.is_alive():
		var res: Array = _route_thread.wait_to_finish()
		_route_thread = null
		if res.size() > 2: # Ausweichschritt (Wegsuchen im Thread, _try_escape)
			_on_escape(res[2])
		else:
			_on_path(res[0], res[1])
	_radar_t += delta
	if ready_in_world and hud != null and player != null:
		_update_gather()
		_update_use()
		_update_dice_hint()
		_update_attack()
		_update_cast()
	if ready_in_world and hud != null and player != null and _radar_t >= 1.0 / RADAR_RATE:
		_radar_t = 0.0
		_update_radar()
	_town_t += delta
	if _town_t >= TOWN_CHECK:
		_town_t = 0.0
		_update_town()
	_music_t += delta
	if _music_t >= MUSIC_CHECK:
		_music_t = 0.0
		_update_music()
		_update_zone()
	_buff_gfx_t += delta
	if _buff_gfx_t >= BUFF_GFX_CHECK:
		_buff_gfx_t = 0.0
		for id in buffs.keys() + _buff_gfx.keys().filter(func(k): return not buffs.has(k)):
			_update_buff_gfx(id)
	if ready_in_world:
		npc_models.tick()
	var t0 = Time.get_ticks_usec()
	while not _build_queue.is_empty() and (Time.get_ticks_usec() - t0 < BUILD_BUDGET_US):
		var key: String = _build_queue[0]
		# veraltete Modell-Szene: erst ihre GFX-Dateien einzeln (je Schritt eine, über mehrere Bilder), dann zusammenbauen
		var todo: Array = _stale_files(key) if _stale.has(key) else []
		if not todo.is_empty():
			attack_fx._scene(todo.pop_back())
			continue
		_build_queue.pop_front()
		var scene: PackedScene
		if _stale.has(key):
			scene = _refresh_model(key)
			_scenes[key] = scene
			_stale.erase(key)
		else:
			scene = _build_model(key)
			_built[key] = scene
		for id in _waiting.get(key, []):
			var n = npcs.get(id)
			if n != null and is_instance_valid(n):
				n.set_model(_native_scene(scene), float(npc_data.info(n.tid)["scale"]))
		_waiting.erase(key)
	while _build_queue.is_empty() and not _gfx_queue.is_empty() and (Time.get_ticks_usec() - t0 < BUILD_BUDGET_US):
		_refresh_map_gfx(_gfx_queue.pop_front())

# Modell (.ecm bzw. veraltete Modell-Szene) für eine NPC-ID in die Bau-Warteschlange
func _queue_build(key: String, id: int) -> void:
	if not _waiting.has(key):
		_waiting[key] = []
		_build_queue.append(key)
	_waiting[key].append(id)

# Noch nicht gebaute GFX-Dateien (FxFilePath) der CoGfx einer veralteten Modell-Szene; beim ersten Aufruf aus der .ecm
func _stale_files(path: String) -> Array:
	if attack_fx == null or attack_fx.importer == null:
		return []
	if typeof(_stale[path]) != TYPE_ARRAY:
		var files = {}
		if attack_fx != null and attack_fx.importer != null:
			var ecm: Dictionary = attack_fx.importer.read_ecm(str(_gfx_refresh._root_meta(_scenes.get(path), "ecm_path", "")))
			for e in ecm.get("cogfx", []):
				if int(e.get("type", 0)) == 100 and not e.get("files", []).is_empty():
					files[str(e["files"][0]).replace("\\", "/")] = true
		_stale[path] = files.keys()
	var left: Array = _stale[path]
	while not left.is_empty() and attack_fx._gfx.has(left[-1]):
		left.pop_back()
	return left

# Importierte Modell-Szene mit GFX von einem älteren GFX-Code: CoGfx mit dem aktuellen Code neu (gfx_refresh.gd), die GFX
# aus dem Cache von attack_fx.gd (je Datei einmal gebaut)
func _refresh_model(path: String) -> PackedScene:
	var old: PackedScene = _scenes.get(path)
	if _gfx_refresh == null or attack_fx == null or attack_fx.importer == null:
		return old
	var r: Dictionary = _gfx_refresh.refresh_model(attack_fx.importer, old, attack_fx._scene)
	refreshed_models += 1
	return r["scene"]

# Kollision einer Map ohne Kacheln (ältere Importe): Gelände aus den Netzen, Gebäude vorab gespeichert oder im Thread
func _build_collision(root_dir: String) -> void:
	_add_terrain_collision()
	_lt("Gelände-Kollision")
	_progress(0.7)
	# Gebäude-Kollision: vorab beim Map-Import gespeichert (Performance-Fahrplan P2b), sonst im Thread aus den Hüllen der
	# Gebäude (s9 3,1 s, s31 2,1 s)
	var pre = _stored_collision(root_dir.path_join(map_name).path_join(map_name + "_collision.res"))
	if pre != null:
		collision_info = {"source": str(pre.get_meta("source", "Gebäude")) + " (vorab)", "buildings": pre.get_meta("buildings", 0),
			"hulls": pre.get_meta("hulls", 0), "errors": pre.get_meta("errors", [])}
		_buildings = _add_static("Gebaeude-Kollision", pre)
	else:
		_thread = Thread.new()
		_thread.start(_building_faces.bind(str(login.settings.value("data_root")), _bht_path()))
		while _thread.is_alive():
			await get_tree().process_frame
		var coll: Dictionary = _thread.wait_to_finish()
		_thread = null
		collision_info = coll.duplicate()
		collision_info.erase("faces")
		for e in (coll["errors"] as Array).slice(0, 3):
			warnings.append("Gebäude-Kollision: " + str(e))
		var faces: PackedVector3Array = coll["faces"]
		if not faces.is_empty():
			var shape = ConcavePolygonShape3D.new()
			shape.backface_collision = true
			shape.set_faces(faces)
			_buildings = _add_static("Gebaeude-Kollision", shape)
		else:
			warnings.append("keine Gebäude-Kollision für " + map_name)
	_lt("Gebäude-Kollision")

# Karten-Effekte aus einem älteren Import (Instanzen von ECM_Import/gfx/... ohne den aktuellen Stand): je Datei merken
func _scan_map_gfx(top: Node = null) -> void:
	if _gfx_refresh == null or map_root == null:
		return
	var seen = {}
	for n in (map_root if top == null else top).find_children("*", "Node3D", true, false):
		var p: String = n.scene_file_path
		if p == "" or not _map_owned(n) or _gfx_refresh.gfx_path(p) == "":
			continue
		if not seen.has(p):
			seen[p] = _gfx_refresh.outdated(load(p) as PackedScene)
			if seen[p] and not _map_gfx.has(p):
				_map_gfx[p] = []
				_gfx_queue.append(p)
		if seen[p]:
			_map_gfx[p].append(n)

# Kachel vor dem Einhängen (angelica_tiles.gd tile_hook, Hauptthread): native Karten-GFX gegen Platzhalter (C1d). Kacheln
# von vor dem Effekt-Manager holt _on_tile_loaded nach (einmal je Kachel)
func _nativize_tile(tile: Node3D) -> void:
	if attack_fx != null and attack_fx.fx != null and not tile.has_meta(NATIVIZED_META):
		tile.set_meta(NATIVIZED_META, true)
		attack_fx.nativize_tree(tile)

# Modell-Szene eines NPCs mit nativen CoGfx -> Szene mit Platzhaltern (je Szene einmal, attack_fx.gd nativize_scene, C1d)
func _native_scene(scene: PackedScene) -> PackedScene:
	if scene == null or attack_fx == null or attack_fx.fx == null:
		return scene
	if not _native_scenes.has(scene):
		_native_scenes[scene] = attack_fx.nativize_scene(scene)
	return _native_scenes[scene]

# Dasselbe in Schritten (npc_models.gd): schon umgebaut? / hat die Szene native GFX? / im instanzierten Baum tauschen / packen
func is_prepared(path: String) -> bool:
	return _native_scenes.has(_scenes.get(path))

func has_native_gfx(scene: PackedScene) -> bool:
	return attack_fx != null and attack_fx.fx != null and FwGfx.gfx_paths_of(scene).any(attack_fx.native)

func swap_native_gfx(root: Node) -> int:
	return FwGfx.nativize_tree(root, attack_fx.native)

func pack_native(path: String, root: Node, swapped: int) -> void:
	var scene = _scenes[path]
	var neu = PackedScene.new()
	var ok = swapped > 0 and neu.pack(root) == OK
	_native_scenes[scene] = neu if ok else scene
	if ok:
		attack_fx.nativized_scenes += 1
	root.free()

# Eine GFX vorbereiten, die gleich in einer Modell-Szene getauscht wird (npc_models.gd: jede für sich, nicht alle in einem Bild)
func prepare_gfx(gfx_path: String) -> void:
	if attack_fx != null and attack_fx.fx != null:
		attack_fx.prepare(gfx_path)

# Schatten der NPCs und fremden Figuren nur nah an der Kamera wie im Original (CECObject::IsNearbyCamera: unter 30 m meldet
# CECNPC / CECPlayer den Schattenwerfer an; Performance-Fahrplan 4, W7): Bit ModelLight.SHADOW_LAYER der Netze, nur beim
# Wechsel umgeschaltet. Der Stand steht als Meta am Modell - ein neues Modell (Verwandlung, nachgebautes) beginnt mit
# Schatten und wird beim nächsten Durchlauf angepasst.
func _update_figure_shadows(delta: float) -> void:
	_shadow_check -= delta
	if _shadow_check > 0.0 or player == null or player.camera == null:
		return
	_shadow_check = FIGURE_SHADOW_EVERY
	var cam = player.camera.global_position
	var r2 = FIGURE_SHADOW_RANGE * FIGURE_SHADOW_RANGE
	for group in [npcs, remotes]:
		for f in group.values():
			var m = f.get("model") as Node3D
			if m == null or not is_instance_valid(m):
				continue
			var want = f.global_position.distance_squared_to(cam) < r2
			if bool(m.get_meta(&"wirft_schatten", true)) != want:
				m.set_meta(&"wirft_schatten", want)
				figure_shadow(m, want)

# Schattenwerfen eines Figuren-Modells an / aus (an: wie beim Aufbau, ModelLight.cast_shadow)
static func figure_shadow(node: Node, on: bool) -> void:
	if on:
		ModelLight.cast_shadow(node)
		return
	if ModelLight._is_gfx(node):
		return # Effekte werfen ohnehin keine
	if node is GeometryInstance3D:
		node.layers &= ~ModelLight.SHADOW_LAYER
	for c in node.get_children(true):
		figure_shadow(c, false)

# Durchläufe der Aktionen einer .ecm (ecm_importer.gd action_loops) für NPC-Modelle älterer Importe ohne Meta action_loops,
# je .ecm einmal gelesen; ohne lesbare .ecm (Export ohne Spieldaten) leer = wie früher
func _loops_of_ecm(ecm: String) -> Dictionary:
	if not _ecm_loops.has(ecm):
		var imp = npc_data.importer() if npc_data != null and ecm != "" else null
		_ecm_loops[ecm] = imp.action_loops(imp.read_ecm(ecm)) if imp != null else {}
	return _ecm_loops[ecm]

# Nachgeladene Kachel (P5-D): ihre Karten-Effekte aus einem älteren Import wie beim Laden der Map merken
func _on_tile_loaded(tile: Node3D) -> void:
	note_event("Kacheln")
	if attack_fx != null:
		_nativize_tile(tile)
		_scan_map_gfx(tile)

# Karten-Effekt mit dem aktuellen GFX-Code neu bauen und alle seine Instanzen tauschen (Lage, Tempo, Alpha, Tageszeit,
# Sichtbarkeit und Laufen wie die alte; angelica_world_objects.gd schaltet sie danach wie gewohnt)
func _refresh_map_gfx(p: String) -> void:
	var nodes: Array = _map_gfx.get(p, [])
	_map_gfx.erase(p)
	var packed: PackedScene = attack_fx._scene(_gfx_refresh.gfx_path(p)) if attack_fx != null else null
	if packed == null:
		return
	for old in nodes:
		if not is_instance_valid(old) or old.get_parent() == null:
			continue
		var neu = packed.instantiate()
		var parent = old.get_parent()
		var idx = old.get_index()
		var nm = old.name
		neu.transform = old.transform
		for k in ["Play_Speed", "Alpha"]:
			if k in old and k in neu:
				neu.set(k, old.get(k))
		for m in old.get_meta_list():
			if m != _gfx_refresh.STAMP_META:
				neu.set_meta(m, old.get_meta(m))
		neu.visible = old.visible
		neu.process_mode = old.process_mode
		parent.remove_child(old)
		old.queue_free()
		parent.add_child(neu)
		parent.move_child(neu, idx)
		neu.name = nm
	refreshed_gfx += 1

func _build_model(ecm: String) -> PackedScene:
	note_event("Figuren-Typen")
	# umgewandelt (Map-Import, Leiste EXPORT: Modelle aller NPC- / Monster-Vorlagen und Hinweis-Modelle) mit aktuellem GFX-Stand
	var conv: String = npc_data.importer().scene_of(ecm)
	if conv != "" and ResourceLoader.exists(conv):
		var packed_conv = load(conv) as PackedScene
		if packed_conv != null and (_gfx_refresh == null or not _gfx_refresh.outdated(packed_conv)):
			return packed_conv
	var r: Dictionary = npc_data.importer().build_ecm(ecm)
	if r.has("error"):
		warnings.append(r["error"])
		return null
	# angehängte GFX (CoGfx) wie beim Import, gebaut zur Laufzeit (gfx_refresh.gd, Cache von attack_fx.gd)
	if _gfx_refresh != null and attack_fx != null and attack_fx.importer != null:
		var ecm_data: Dictionary = attack_fx.importer.read_ecm(ecm)
		if not ecm_data.has("error"):
			_gfx_refresh.add_cogfx(attack_fx.importer, r["root"], ecm_data, attack_fx._scene)
	var packed = PackedScene.new()
	var err = packed.pack(r["root"])
	r["root"].free()
	if err != OK:
		warnings.append("%s: %s" % [ecm.get_file(), error_string(err)])
		return null
	built_models += 1
	return packed

# Geladene Szene vor dem ersten Instanzieren auf den gemeinsamen Shader-Vorrat umstellen (gfx_parser.gd share_scene,
# Performance-Fahrplan P1): jedes eigene Shader-Objekt kostet beim Einhängen eigene Arbeit (Vulkan ~12 ms, GL ~7 ms), auch
# wenn derselbe Text schon übersetzt ist
# Statische GFX-Vorräte der vorigen Welt freigeben (Performance-Fahrplan P5-A): Shader nach Text, gemerkte Materialien der
# Modell-GFX, Kopien der Dummy-Partikel. Sie hielten Shader, Materialien, Texturen und übersetzte Grafik-Pipelines jeder
# besuchten Map fest (Vulkan: s9 -> s31 -> s1 -> s9 von 2,4 auf 5,9 GB). Die Shader der vorigen Welt zu behalten (gemeinsame
# GFX) brachte keine Zeit und mehr Speicher (7,8 GB). Beim ersten Betreten ohne Wirkung.
func _release_world_caches() -> void:
	if ResourceLoader.exists(MATERIAL_GUARD):
		load(MATERIAL_GUARD).flush() # frische Materialien nie ungezeichnet freigeben (Hänger in Godot)
	if _gfx_parser != null:
		_gfx_parser.release_shader_pool()
	for path in GFX_CACHES:
		if ResourceLoader.exists(path):
			load(path).call(GFX_CACHES[path])
	# Halter des Kopien-Vorrats der Dummy-Partikel schon jetzt anlegen: er wird verzögert eingehängt, und die Kopien der
	# ersten GFX, die ihre Kopien zurückgibt, gingen sonst verloren statt in den Vorrat (vorher legte ihn meist eine frühere
	# Knoten-GFX an; seit Performance-Fahrplan 4 S3a laufen viele davon nativ). Nicht in gfx_dummy_particles.gd selbst: jede
	# Änderung dort macht über den Stempel (gfx_refresh.gd) alle importierten GFX-Szenen veraltet.
	if ResourceLoader.exists(DUMMY_PARTICLES):
		load(DUMMY_PARTICLES).call("_pool_holder")

func _share_shaders(scene: PackedScene) -> void:
	if _gfx_parser != null and scene != null:
		shaders_shared += _gfx_parser.share_scene(scene)

# Importierte Modell-Szene (einmal geladen), null wenn nicht importiert
func _scene(path: String) -> PackedScene:
	if path == "":
		return null
	if not _scenes.has(path):
		scene_loaded(path, load(path) as PackedScene if ResourceLoader.exists(path) else null)
	return _scenes[path]

# Szene geladen (hier oder in den Lade-Threads, npc_models.gd); null = fehlt
func scene_loaded(path: String, scene: PackedScene) -> void:
	_scenes[path] = scene
	if scene == null:
		missing_models[path] = true
		return
	_share_shaders(scene)
	if _gfx_refresh != null and _gfx_refresh.outdated(scene):
		_stale[path] = true # GFX von einem älteren GFX-Code (alter Import): _add_npc lässt sie neu bauen (dann Liste der Dateien)

# Geladene Szene mit nativen CoGfx zum Einhängen; null = fehlt oder veraltet (_stale)
func prepared_scene(path: String) -> PackedScene:
	return _native_scene(_scenes[path]) if not _stale.has(path) else null


# ====================================================
# ZIEL, CHAT, MINIMAP
# ====================================================
# Ziel wählen (0 = abwählen): Server fragen, dann Ziel-Fenster und Ring; der schon gewählte NPC
# wird angesprochen
func select_target(id: int) -> void:
	if id != 0 and id == target_id and target_kind == "npc":
		talk_to(id)
		return
	if id != 0 and id == target_id and target_kind == "monster":
		attack_target(id)
		return
	var mine = npcs.get(id)
	if mine != null and npc_data.info(mine.tid).get("mine", false):
		gather_at(id)
		return
	_target_seq += 1
	var seq = _target_seq
	if id == 0:
		_clear_target()
		await session.select_target(0)
		return
	var r = await session.select_target(id)
	if seq != _target_seq or not ready_in_world or hud == null:
		return
	if r["code"] != Proto.Code.OK:
		if r["code"] != Proto.Code.TARGET_INVALID:
			hud.add_system(Proto.text(r["code"], login.language))
		return
	var t: Dictionary = r["data"]
	target_id = id
	target_kind = str(t.get("kind", ""))
	_target_life = [int(t.get("hp", 0)), maxi(1, int(t.get("max_hp", 1)))]
	_set_buffs(id, t.get("buffs", []))
	var shown_name = str(t.get("name", ""))
	var color = PLAYER_TARGET_COLOR
	if target_kind == "monster" or target_kind == "npc":
		var i = npc_data.info(int(t.get("tid", 0)))
		shown_name = npc_data.display_name(i, int(t.get("level", 1)))
		color = npc_data.name_color(i, int(t.get("level", 1)))
		t["icon"] = str(i.get("icon", ""))
	hud.show_target(t, shown_name, color)
	if target_kind == "player":
		hud.show_target_face(_face_of(id))
	hud.set_target_buffs(buffs.get(id, []))

func _clear_target() -> void:
	target_id = 0
	target_kind = ""
	if hud != null:
		hud.clear_target()

func _target_node() -> Node3D:
	if target_id == 0:
		return null
	if target_id == my_id:
		return player
	return npcs.get(target_id, remotes.get(target_id))

# Tab wie CECHostPlayer::OnMsgHstAutoSelect: das nächste Monster, das noch nicht mit Tab gewählt
# war (sind alle durch, beginnt die Runde neu); ohne Ziel beginnt sie ebenfalls neu
func tab_target() -> void:
	if target_id == 0 or target_id == my_id:
		_tab_seen.clear()
	var cam_dir = -player.camera.global_basis.z if player.camera != null else Vector3.FORWARD
	var list = tab_candidates(player.global_position, cam_dir)
	list = list.filter(func(id): return id != target_id)
	var fresh = list.filter(func(id): return not id in _tab_seen)
	if fresh.is_empty():
		_tab_seen.clear()
		fresh = list
	if fresh.is_empty():
		return
	_tab_seen.append(fresh[0])
	select_target(fresh[0])

# Monster, die von pos aus mit Tab wählbar sind (nächstes zuerst): can_select_by_tab, höchstens R m,
# ab r m nur im Kegel angle um die Blickrichtung cam_dir (SelectTargetRule.lua)
func tab_candidates(pos: Vector3, cam_dir: Vector3) -> Array:
	var rule: Dictionary = hud.tab_rule if hud != null else {"r": 5.0, "R": 20.0, "angle": 120.0}
	var min_cos = cos(deg_to_rad(float(rule["angle"])))
	var list = []
	for id in npcs:
		var n = npcs[id]
		var i = npc_data.info(n.tid)
		if i["npc"] or not i.get("tab", true):
			continue
		var d: Vector3 = n.global_position - pos
		var dist = d.length()
		if dist > float(rule["R"]):
			continue
		if dist > float(rule["r"]) and d.normalized().dot(cam_dir.normalized()) < min_cos:
			continue
		list.append([dist, id])
	list.sort_custom(func(a, b): return a[0] < b[0])
	return list.map(func(e): return e[1])

func _update_ring() -> void:
	var node = _target_node()
	if node == null or not is_instance_valid(node) or attack_fx == null:
		_drop_ring()
		return
	var idx = 0
	var sc = 1.0
	if (target_kind == "monster" or target_kind == "npc") and npc_data != null and node.get("tid") != null:
		var i: Dictionary = npc_data.info(int(node.tid))
		idx = clampi(int(i.get("circle", 0)) + 1, 0, RING_COUNT - 1)
		sc = float(i.get("circle_scale", 1.0))
		if sc < 0.1:
			sc = 1.0
	if _ring == null or idx != _ring_idx or not attack_fx.attached(_ring):
		_drop_ring()
		_ring = attack_fx.spawn(RING_GFX[idx], Transform3D(Basis.IDENTITY, node.global_position), self)
		if _ring == null:
			return
		if _ring is Node:
			_ring.name = "Zielring"
		_ring_idx = idx
	# MatchSurface (A3DDecalEx: das Decal folgt dem Boden) hier als Ebene: die des Bodens unter dem Ziel (Strahl auf Ebene 1)
	var up = Vector3.UP
	var at: Vector3 = node.global_position
	var q = PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.6, at - Vector3.UP * 2.0, 1)
	var hit = get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.5:
		up = hit["normal"]
		at = hit["position"]
	attack_fx.place(_ring, RING_GFX[idx], Transform3D(Basis(Quaternion(Vector3.UP, up)).scaled(Vector3.ONE * sc), at + up * RING_UP))

# Zielring weg (Knoten oder Griff des Effekt-Managers)
func _drop_ring() -> void:
	if typeof(_ring) == TYPE_INT:
		if attack_fx != null:
			attack_fx.detach(_ring)
	elif is_instance_valid(_ring):
		_ring.queue_free()
	_ring = null
	_ring_idx = -1

# Aussehen einer Figur fürs Gesicht im Ziel-Fenster (GUI-Fahrplan G4): andere aus remote_player.gd, die eigene aus info
func _face_of(id: int) -> Dictionary:
	if id == my_id:
		var c: Dictionary = info["char"]
		return {"race": int(c["race"]), "gender": int(c["gender"]), "class": int(c["class"]), "appearance": c.get("appearance", {}),
			"equip": equip_models(hud.inventory["equip"], int(c["race"]), int(c["class"]), int(c["gender"]))}
	var r = remotes.get(id)
	if r == null or not is_instance_valid(r):
		return {}
	var eq = {}
	for e in r.equip:
		eq[int(e[0])] = int(e[1])
	return {"race": r.race, "gender": r.gender, "class": r.cls, "appearance": r.appearance,
		"equip": equip_models(eq, r.race, r.cls, r.gender)}

# Mauszeiger über der Welt (Bug-Fahrplan B3) wie CECHostPlayer::EstimateCursor: unter dem Zeiger ein Sammelpunkt -> dig0 +
# cursor_type, wenn er sammelbar ist (ohne task_in oder mit dieser Quest, CanGatherMatter), ein Dienst-NPC -> talk, ein
# lebendes Monster -> attack (AttackableJudge; Figuren sind ohne PK nicht angreifbar), sonst normal; über der Oberfläche
# (hover_id 0, player.hover_screen außerhalb) ebenso normal, über einem Link der Oberfläche die Hand (hud.link_hovered,
# GUI-Fahrplan G2). Gedrückte Maustaste über der Welt: Zeiger weg (local_player.gd)
func _update_cursor() -> void:
	var c = login.get("cursor") if login != null else null
	if c == null:
		return
	c.set_kind(GameCursor.HAND if hud != null and hud.link_hovered else cursor_kind(hover_id))

func cursor_kind(id: int) -> int:
	var n = npcs.get(id) if id != 0 else null
	if n == null or not is_instance_valid(n) or npc_data == null:
		return GameCursor.NORMAL
	var i: Dictionary = npc_data.info(n.tid)
	if i.get("mine", false):
		var task = int(i.get("task", 0))
		if task == 0 or (quest_data != null and quest_data.is_active(task)):
			return GameCursor.DIG_0 + clampi(int(i.get("cursor", 0)), 0, 5)
		return GameCursor.NORMAL
	if i.get("npc", false):
		return GameCursor.TALK
	return GameCursor.NORMAL if n.dead else GameCursor.ATTACK

# Kopf-Anzeigen wie ObjectUtil::GetRenderNameFlag mit den Standard-Einstellungen (EC_Configs): Monster-Namen nur am gewählten
# Monster oder dem unter dem Mauszeiger (cMonsterName = HEAD_INFO_SHOW_HINT), ihr Lebensbalken nur am gewählten (cMonsterHP,
# ebenso cElsePlayerHP an Figuren); NPC- und Figuren-Namen bis 25 m (nShowHeadInfoDist, world_npc.gd / remote_player.gd)
func _update_head_info() -> void:
	if player == null:
		return
	hover_id = player.hover_pick() if player.has_method("hover_pick") else 0
	var want = {}
	for id in [target_id, hover_id]:
		if id != 0 and npcs.has(id):
			want[id] = true
	for id in _name_hint.keys():
		if not want.has(id):
			if npcs.has(id) and is_instance_valid(npcs[id]):
				npcs[id].set_name_hint(false)
			_name_hint.erase(id)
	for id in want:
		if not _name_hint.has(id):
			npcs[id].set_name_hint(true)
			_name_hint[id] = true
	if bubbles == null:
		return
	if bubbles.aui == null and hud != null:
		bubbles.aui = hud.aui
	var node = _target_node()
	if node != null and is_instance_valid(node) and node != player and (target_kind == "monster" or target_kind == "player") \
			and not node.get("dead"):
		var h = float(node.get("height")) if node.get("height") != null else 1.8
		var at = node.global_position + Vector3(0, h + WorldNpc.LABEL_GAP * 0.5, 0)
		# verdeckt wie der Name (Tiefentest, B11): Gelände / Gebäude zwischen Kamera und Balken
		var cam: Camera3D = player.camera
		var q = PhysicsRayQueryParameters3D.create(cam.global_position, at, 1)
		if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			bubbles.bar = {"pos": at, "frac": float(_target_life[0]) / maxf(1.0, float(_target_life[1]))}
		else:
			bubbles.bar = {}
	else:
		bubbles.bar = {}

# Ein Monster stirbt sichtbar (nach dem letzten Einschlag): Sterbe-Aktion mit Rückstoß der Leiche, Seelen-Kugeln vom Todesort
# zur Figur, die sie bekommt (npc_leave info, Video-Fahrplan V5)
func _npc_death(n, info: Dictionary) -> void:
	if not is_instance_valid(n):
		return
	var from: Vector3 = n.global_position
	var kp: Array = info.get("knock", [])
	n.die(Vector3(kp[0], kp[1], kp[2]) if kp.size() == 3 else null)
	var soul: Dictionary = info.get("soul", {})
	if soul.is_empty() or soul_fx == null or npc_data == null:
		return
	var to = int(soul.get("to", 0))
	var fig = player if to == my_id else remotes.get(to)
	if fig != null:
		var i: Dictionary = npc_data.info(int(n.tid))
		soul_fx.add(fig, from, soul.get("n", []), float(i.get("size", 1.0)), float(i.get("soul_delay", 0.0)))

# Monster der Map für die Gebietskarte (B31a): Spawn-Orte der importierten Map (Spawns/Monster, wie der Server sie hat), je
# Vorlage Name und erste Stufe in der Sprache des Clients; ohne Namen (Deko-Tiere) nicht. Sortiert nach Stufe und Name
func _map_monsters() -> Array:
	var spawns = map_root.get_node_or_null("Spawns/Monster") if map_root != null else null
	if spawns == null or npc_data == null:
		return []
	var by = {}
	for m in spawns.get_children():
		if not m is Node3D:
			continue
		for g in m.get_meta("spawn", {}).get("gens", []):
			var tid = int(g.get("id", 0))
			var i: Dictionary = npc_data.info(tid)
			if i.get("npc", false) or i.get("mine", false) or str(i.get("name", "")) == "":
				continue
			if not by.has(tid):
				var levels: Array = i.get("levels", [])
				by[tid] = {"tid": tid, "name": str(i["name"]), "level": int(levels[0]) if not levels.is_empty() else 0, "positions": []}
			by[tid]["positions"].append(m.global_position if m.is_inside_tree() else m.position)
	var out = by.values()
	out.sort_custom(func(a, b): return a["level"] < b["level"] or (a["level"] == b["level"] and a["name"] < b["name"]))
	return out

func _update_radar() -> void:
	var p = player.global_position
	var others = []
	var r2 = RADAR_RANGE * RADAR_RANGE
	for id in npcs:
		var n = npcs[id]
		var ni: Dictionary = npc_data.info(n.tid)
		if n.global_position.distance_squared_to(p) <= r2 and ni.get("minimap", true) and not ni.get("mine", false):
			others.append([n.global_position, "npc" if ni["npc"] else "monster"])
	for id in remotes:
		if remotes[id].global_position.distance_squared_to(p) <= r2:
			others.append([remotes[id].global_position, "player"])
	var t = _target_node()
	if t != null and t != player and is_instance_valid(t):
		others.append([t.global_position, "target"])
	hud.update_minimap(p, player.direction(), others)

# ====================================================
# NPC ANSPRECHEN, QUESTS
# ====================================================
func talk_to(id: int) -> void:
	var n = npcs.get(id)
	if n == null or quest_data == null:
		return
	if player.global_position.distance_to(n.global_position) > TALK_RANGE:
		route_to(n.global_position, npc_data.info(n.tid)["name"], n.tid, TALK_RANGE - 0.5, id)
		return
	_open_npc(id)

func _open_npc(id: int) -> void:
	_pending_talk = 0
	var n = npcs.get(id)
	if n == null:
		return
	cancel_route()
	player.target = null
	talk_npc = id
	var entries: Array = quest_data.npc_entries(n.tid)
	for e in entries:
		e["icon"] = _icon(quest_data.icons.get([e["kind"], e["topic"]], ""))
	var r: Dictionary = npc_data.elements.get_record(n.tid) if npc_data.elements != null else {}
	hud.open_npc(npc_data.info(n.tid)["name"], quest_data.format_text(str(r.get("hello_msg", ""))), entries)
	_add_services(id, int(r.get("id_transmit_service", 0)))

# Dienste des NPCs vor den Quests (Reihenfolge wie CDlgNPC::PopupNPCDialog; bisher nur der Teleport-Dienst, B31b). Welcher
# Dienst, sagt der Server (npc_services, seine Daten passen zu seinen Spawns - die elements.data des Clients ist neuer, dort hat
# z.B. Teleporter Gordon in s9 keinen Teleport); ohne Antwort gilt der Client (client_sid). Name, Ziele und Kartenpunkte kommen
# aus den Client-Daten; Symbol aus iconlist_npc (NPCServiceIcon.lua: DT_NPC_TRANSMIT_SERVICE -> chuansong.tga).
func _add_services(id: int, client_sid: int) -> void:
	var r = await session.npc_services(id)
	var ok = r.get("code", -1) == Proto.Code.OK
	var sid = int(r["data"].get("transmit", 0)) if ok else client_sid
	if ok:
		_service_data[id] = r["data"]
	else:
		_service_data.erase(id)
	if hud == null or talk_npc != id or not hud.npc_open() or sid == 0:
		return
	var title = _transfer_name(sid, str(r["data"].get("self", {}).get("name", "")) if ok else "")
	if title != "":
		hud.add_npc_entry({"id": sid, "kind": "transmit", "title": title, "talk": {},
			"icon": item_data.set_icon(SERVICE_ICONS, TRANSMIT_ICON) if item_data != null else null})

# Name eines Teleport-Dienstes in der Sprache des Clients (seine elements.data), sonst fallback (Server-Daten, englisch)
func _transfer_name(sid: int, fallback: String) -> String:
	var rec: Dictionary = npc_data.elements.get_record(sid) if npc_data != null and npc_data.elements != null else {}
	var n = str(rec.get("name", "")) if rec.get("_type", "") == "NPC_TRANSMIT_SERVICE" else ""
	return n if n != "" else fallback

# Dienst im NPC-Fenster angeklickt: Teleport-Dienst -> Teleportfenster
func _on_npc_service(kind: String, id: int) -> void:
	if kind != "transmit" or hud == null:
		return
	var npc = talk_npc
	var data = _transfer_data(id, npc)
	_transfer_shown = data
	hud.open_transfer(data)
	if hud.transfer_open():
		transfer_npc = npc

# Teleport-Dienst sid und seine Ziele aus der elements.data des Clients (Namen in der Sprache, Kartenpunkte, Stufe, Kosten);
# here = Ziel liegt auf dieser Map (Welt-Nummer -> Map-Ordner über InstanceWorld.lua; die Nummern der Client-Daten passen
# nicht immer zu denen des Servers, z.B. "Tal des Mondes" Welt 20 im Client, 31 im Server). Entscheiden tut der Server.
func _transfer_data(sid: int, npc: int = 0) -> Dictionary:
	# vom Server (npc_services): Ort, Kartenpunkt, Stufe, Gebühr der Teleportsteine vor der Sturmlegion; here = gleiche Welt
	# in der Zählung des Servers
	var srv: Dictionary = _service_data.get(npc, {})
	if srv.has("self") and int(srv.get("transmit", 0)) == sid:
		var list = []
		for t in srv.get("targets", []):
			var e = _server_transfer_entry(t)
			e["here"] = int(t.get("world", 0)) == int(info.get("world", 0))
			e["missing"] = e["map"] != "" and e["map"] != map_name and not map_available(e["map"]) # B31c: Map fehlt im Client
			list.append(e)
		return {"self": _server_transfer_entry(srv["self"]), "targets": list}
	var el = npc_data.elements if npc_data != null else null
	var own: Dictionary = el.get_record(sid) if el != null else {}
	if own.get("_type", "") != "NPC_TRANSMIT_SERVICE":
		return {}
	var targets = []
	for t in own.get("targets", []):
		var q: Dictionary = el.get_record(int(t)) if int(t) > 0 else {}
		if q.get("_type", "") != "NPC_TRANSMIT_SERVICE" or int(q.get("id_world", 0)) <= 0:
			continue # wie LoadTransInfo: nur Ziele mit Welt
		var e = _transfer_entry(q)
		e["here"] = str(hud.instance_paths.get(int(q["id_world"]), "")) == map_name.to_lower()
		e["level"] = int(q.get("required_level", 0))
		e["fee"] = int(q.get("fee", 0))
		targets.append(e)
	var me = _transfer_entry(own)
	me["trade"] = int(own.get("trade_type", 0))
	return {"self": me, "targets": targets}

func _server_transfer_entry(t: Dictionary) -> Dictionary:
	var p: Array = t.get("pos", [0, 0, 0])
	var sc: Array = t.get("screen", [0, 0])
	return {"id": int(t["id"]), "name": _transfer_name(int(t["id"]), str(t.get("name", ""))), "pos": Vector3(float(p[0]),
		float(p[1]), float(p[2])), "screen": Vector2(float(sc[0]), float(sc[1])), "loc": int(t.get("loc", 0)),
		"uc": int(t.get("uc", 0)) != 0, "level": int(t.get("level", 0)), "fee": int(t.get("fee", 0)), "trade": int(t.get("trade", 0)),
		"map": str(t.get("map", ""))}

func _transfer_entry(r: Dictionary) -> Dictionary:
	return {"id": int(r["id"]), "name": str(r.get("name", "")), "pos": Vector3(float(r.get("x", 0)), float(r.get("y", 0)),
		float(r.get("z", 0))), "screen": Vector2(float(r.get("screen_x", 0)), float(r.get("screen_y", 0))),
		"loc": int(r.get("npc_transmit_location", 0)), "uc": int(r.get("is_undercity", 0)) != 0}

# Ziel im Teleportfenster angeklickt: der Server prüft und versetzt (pos_correct); Ziel in einer anderen Welt (B31c): nur
# wenn der Client die Map hat (sonst Meldung, keine Anfrage), dann lädt login_screen.change_world die neue Map
func _on_transmit(target: int) -> bool:
	for t in _transfer_shown.get("targets", []):
		var m = str(t.get("map", ""))
		if int(t["id"]) == target and m != "" and m != map_name and not map_available(m):
			hud.add_system(_texts()["map_not_here"] % str(t.get("name", m)))
			return false
	var npc = transfer_npc
	transfer_npc = 0
	var r = await session.transmit(npc, target)
	if r.get("code", Proto.Code.OK) != Proto.Code.OK:
		if hud != null:
			hud.add_system(Proto.text(r["code"], login.language))
		return false
	if r["data"].get("change", false) and r["data"].get("enter") is Dictionary:
		ready_in_world = false
		_warm_rest.clear() # Szenen der alten Karte nicht weiter nachwärmen (S1)
		if player != null:
			player.input_enabled = false
		login.change_world(r["data"]["enter"])
	return true

# Hat dieser Client die Map (umgewandelte Szene unter maps_root)?
func map_available(name_of_map: String) -> bool:
	if not _maps_here.has(name_of_map): # die Reiseplanung fragt je Kartenklick gut 400-mal (13 ms Dateisuche)
		_maps_here[name_of_map] = ResourceLoader.exists(map_scene_path(str(login.settings.value("maps_root")), name_of_map))
	return _maps_here[name_of_map]

# Szene einer Map: <map>.scn (seit P4-C binär), sonst eine ältere <map>.tscn; fehlt beides, der Pfad der .scn
static func map_scene_path(root_dir: String, name_of_map: String) -> String:
	var bin = root_dir.path_join(name_of_map).path_join(name_of_map + ".scn")
	if ResourceLoader.exists(bin):
		return bin
	var text = root_dir.path_join(name_of_map).path_join(name_of_map + ".tscn")
	return text if ResourceLoader.exists(text) else bin

# Jedes Physikbild: angekommen beim NPC? zu weit weg vom offenen Fenster?
func _check_talk() -> void:
	if _pending_talk != 0:
		var n = npcs.get(_pending_talk)
		if n == null or player.target == null:
			_pending_talk = 0 # weg oder die Figur wurde anders gesteuert
		elif player.global_position.distance_to(n.global_position) <= TALK_RANGE:
			_open_npc(_pending_talk)
	if talk_npc != 0 and hud != null:
		var t = npcs.get(talk_npc)
		if t == null or player.global_position.distance_to(t.global_position) > TALK_CLOSE:
			hud.close_npc()
	if transfer_npc != 0 and hud != null:
		var t = npcs.get(transfer_npc)
		if not hud.transfer_open():
			transfer_npc = 0
		elif t == null or player.global_position.distance_to(t.global_position) > TALK_CLOSE:
			hud.close_transfer()
			transfer_npc = 0

# ====================================================
# AUTOROUTE
# ====================================================
# Im Lade-Thread: Wegekarte der Map -> "" oder Fehlertext
func _load_movemap(files_script: Script, data_root: String) -> String:
	var files = files_script.new(data_root)
	var dir: String = files.resolve("maps/%s/movemaps" % map_name)
	return movemap.load(files, dir) if dir != "" else "maps/%s/movemaps fehlt" % map_name

# Autoroute nach goal (y zählt nur mit exact: Ziel auf der Ebene in dieser Höhe, sonst die unterste
# begehbare); label für die Meldung; tid / npc: NPC, dessen Fenster am Ziel aufgeht; stop: so viele m
# vor dem Ziel anhalten
func route_to(goal: Vector3, label: String, tid: int = 0, stop: float = 0.0, npc: int = 0, exact: bool = false) -> void:
	if player == null:
		return
	var req = {"goal": goal, "label": label, "tid": tid, "npc": npc, "stop": stop, "exact": exact or npc != 0, "replans": 0,
		"from": player.global_position}
	if _route_thread != null:
		_route_next = req
		return
	_search(req)

func _search(req: Dictionary) -> void:
	route = req
	_pending_talk = 0
	if hud != null:
		hud.set_route_target(req["goal"])
	var from = player.global_position
	var goal: Vector3 = req["goal"]
	if movemap == null:
		_on_path(PackedVector3Array([from, goal]), "")
		return
	var gy_from = _ground_y(from)
	var gy_to = _ground_y(goal) if req["exact"] else NAN
	var dh_from = maxf(0.0, from.y - gy_from) if not is_nan(gy_from) else 0.0
	var any = is_nan(gy_to)
	var dh_to = 0.0 if any else maxf(0.0, goal.y - gy_to)
	_route_thread = Thread.new()
	_route_thread.start(func(): return [movemap.find_path(from, goal, dh_from, any, dh_to), movemap.state])

# Ergebnis der Suche (Wegpunkte: x, Höhe über Gelände, z)
func _on_path(points: PackedVector3Array, state: String) -> void:
	if not _route_next.is_empty(): # inzwischen ein neues Ziel
		var req = _route_next
		_route_next = {}
		_search(req)
		return
	if route.is_empty() or player == null:
		return
	var tx: Dictionary = hud.texts() if hud != null else {}
	if points.is_empty():
		if hud != null:
			hud.add_system(tx["route_failed"] % state)
		if route.get("travel", false):
			login.travel = {}
		_end_route()
		return
	var length = 0.0
	for i in range(1, points.size()):
		length += Vector2(points[i].x - points[i - 1].x, points[i].z - points[i - 1].z).length()
	if route["replans"] == 0 and hud != null:
		hud.add_info(tx["route_start"] % [Hud._plain(str(route["label"])), roundi(length)])
	player.follow_path(points, float(route["stop"]))

# Geländehöhe unter p (Strahl nach unten durch die Gebäude), NAN = kein Gelände
func _ground_y(p: Vector3) -> float:
	var q = PhysicsRayQueryParameters3D.create(p + Vector3(0, 3, 0), p - Vector3(0, 400, 0), 1)
	q.exclude = [player.get_rid()] + _building_bodies().map(func(b): return b.get_rid())
	var hit = get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"].y if not hit.is_empty() else NAN

func routing() -> bool:
	return not route.is_empty()

# Autoroute abbrechen (ohne Meldung)
func cancel_route() -> void:
	_route_next = {}
	_end_route()
	if player != null:
		player.stop_route(false)

func _end_route() -> void:
	route = {}
	if hud != null:
		hud.set_route_target(null)

# Ende des Weges (arrived) oder abgebrochen (Taste, Klick, Rücksetzung)
func _on_route_finished(arrived: bool) -> void:
	var r = route
	_end_route()
	if r.get("travel", false): # Weg zum Teleporter einer Autoroute über Teleporter (B31d)
		if arrived:
			_travel_arrived()
		else:
			login.travel = {}
		return
	if arrived and int(r.get("gather", 0)) != 0:
		_start_gather(int(r["gather"]))
		return
	if arrived and int(r.get("attack", 0)) != 0:
		_start_attack(int(r["attack"]))
		return
	if arrived and int(r.get("skill", 0)) != 0:
		# das Ziel kann inzwischen weitergelaufen sein: noch einmal prüfen, notfalls nachlaufen
		if npcs.has(int(r["skill_target"])) and target_id == int(r["skill_target"]):
			use_skill(int(r["skill"]), int(r.get("skill_tries", 0)) + 1)
		return
	if not arrived or r.is_empty() or int(r["tid"]) == 0:
		return
	var id = int(r["npc"]) if npcs.has(int(r["npc"])) else _nearest_npc(int(r["tid"]))
	var n = npcs.get(id)
	if n == null:
		return
	var d = player.global_position.distance_to(n.global_position)
	if d <= TALK_RANGE:
		_open_npc(id)
	elif d <= TALK_CLOSE: # letztes Stück geradeaus (Ziel war nur ungefähr bekannt)
		_pending_talk = id
		player.target = n.global_position

func _on_route_stuck() -> void:
	if route.is_empty() or _route_thread != null:
		return
	if int(route["replans"]) < ROUTE_REPLANS and _try_escape():
		return
	_stuck_fallback()

# Kein Ausweichschritt: Felder vor der Figur sperren und neu suchen bzw. nach ROUTE_REPLANS aufgeben
func _stuck_fallback() -> void:
	_block_ahead()
	if int(route["replans"]) >= ROUTE_REPLANS:
		if hud != null:
			hud.add_system(hud.texts()["route_stuck"])
		cancel_route()
		return
	var req = route.duplicate()
	req["replans"] = int(req["replans"]) + 1
	_search(req)

# Steckt die Figur auf der Route fest (ein Hindernis, das die Wegekarte nicht kennt, z.B. eine dünne Wand, die ihre Felder nicht
# abbilden), die Felder kurz vor ihr in Richtung des nächsten Wegpunkts sperren (movemap block_strip), damit die neue Suche außen
# herum führt - wenn sie seit dem Start der Route vorangekommen ist oder nachweislich an der Gebäude-Kollision ansteht (Wand gegen
# die Laufrichtung, Balken über ihr; z.B. die Seitenwand der Bude am Wiederbelebungspunkt von s9). Steht sie ohne beides, liegt
# es nicht an einem Hindernis auf dem Weg, und Sperren rings um sie würden den Start einschließen
func _block_ahead() -> void:
	if movemap == null or player == null or not player.target is Vector3:
		return
	var p = player.global_position
	var from: Vector3 = route.get("from", p)
	var to: Vector3 = player.target
	if Vector2(p.x - from.x, p.z - from.z).length() < STUCK_BLOCK_PROGRESS and not _blocked_by_building(Vector2(to.x - p.x, to.z - p.z)):
		return
	var g = _ground_y(p)
	var c: Vector2i = movemap.cell_of(p.x, p.z)
	var layer: int = movemap.which_layer(c, p.y - g) if not is_nan(g) else movemap.min_passable_layer(c)
	blocked_cells += movemap.block_strip(p, Vector2(to.x - p.x, to.z - p.z), layer, STUCK_BLOCK_NEAR, STUCK_BLOCK_FAR, STUCK_BLOCK_HALF)

# Steht die Figur an der Gebäude-Kollision (Wand gegen die Laufrichtung, Balken über ihr): Ausweichschritt mit der echten
# Kollision und neue Route von dort (route_escape.gd), statt Felder zu sperren - das endete z.B. in der Bude am
# Wiederbelebungspunkt von s9 in "kein Weg". Freie Richtungen hier (Kollision), die Wegsuchen von dort im Routen-Thread (B12: am
# Stück hielten sie das Spiel ~220 ms an), Auswahl in _on_escape. -> true, wenn die Suche läuft
func _try_escape() -> bool:
	if movemap == null or player == null or not player.target is Vector3:
		return false
	var p = player.global_position
	var to: Vector3 = player.target
	if not _blocked_by_building(Vector2(to.x - p.x, to.z - p.z)):
		return false
	var goal: Vector3 = route["goal"]
	var gy_from = _ground_y(p)
	var gy_to = _ground_y(goal) if route["exact"] else NAN
	var cands = RouteEscape.candidates(player)
	if cands.is_empty():
		return false
	var dh_from = maxf(0.0, p.y - gy_from) if not is_nan(gy_from) else 0.0
	var any = is_nan(gy_to)
	var dh_to = 0.0 if any else maxf(0.0, goal.y - gy_to)
	var mm = movemap
	_route_thread = Thread.new()
	_route_thread.start(func(): return [null, "", RouteEscape.paths(mm, cands, goal, dh_from, any, dh_to)])
	return true

# Wegsuchen des Ausweichschritts fertig: erstes Stück frei, kürzeste (route_escape.gd pick); sonst wie ohne Ausweichschritt
func _on_escape(results: Array) -> void:
	if not _route_next.is_empty(): # inzwischen ein neues Ziel
		var req = _route_next
		_route_next = {}
		_search(req)
		return
	if route.is_empty() or player == null:
		return
	var esc = RouteEscape.pick(player, results)
	if esc.is_empty():
		_stuck_fallback()
		return
	route["replans"] = int(route["replans"]) + 1
	escapes += 1
	player.follow_path(esc["path"], float(route["stop"]))

# Stößt die Figur in Laufrichtung dir an die Gebäude-Kollision? (Kontakte des letzten move_and_slide: Wand mit Normale gegen
# die Laufrichtung oder Fläche über ihr mit Normale nach unten; der Boden zählt nicht)
func _blocked_by_building(dir: Vector2) -> bool:
	var bodies = _building_bodies()
	if bodies.is_empty() or player == null or dir.length() < 0.001:
		return false
	var d = dir.normalized()
	for k in player.get_slide_collision_count():
		var c = player.get_slide_collision(k)
		if not c.get_collider() in bodies:
			continue
		var n: Vector3 = c.get_normal()
		if n.y < -0.5:
			blocked_contacts += 1
			return true
		var nh = Vector2(n.x, n.z)
		if absf(n.y) < 0.7 and nh.length() > 0.01 and nh.normalized().dot(d) < -0.3:
			blocked_contacts += 1
			return true
	return false

# NPC-Link (Vorlage tid): sichtbarer NPC -> hin und ansprechen; sonst sein Ort vom Server (quest_where "npc": seine
# Spawn-Daten - die task_npc.data des neueren Clients hat z.B. die Werwolf-NPCs wie Edward Olgen schon in s43 "Land der
# Entstehung", der Server in s31); kennt der Server ihn nicht, gilt task_npc.data
func route_npc(tid: int) -> void:
	if player == null or npc_data == null:
		return
	var label = str(npc_data.info(tid)["name"])
	var id = _nearest_npc(tid)
	if id != 0:
		talk_to(id)
		return
	var r = await session.quest_where("npc", tid, 0)
	if hud == null or player == null:
		return
	if r["code"] == Proto.Code.OK:
		var at: Array = r["data"].get("pos", [])
		if int(r["data"].get("world", 0)) != int(info.get("world", 0)) and at.size() >= 3:
			travel_to(str(r["data"].get("map", "")), Vector3(at[0], at[1], at[2]), label, tid)
		elif at.size() >= 3:
			route_to(Vector3(at[0], at[1], at[2]), label, tid, TALK_RANGE - 0.5, 0, true)
		return
	var where: Array = quest_data.npc_pos.get(tid, []) if quest_data != null else []
	if where.is_empty():
		hud.add_system(hud.texts()["route_unknown"] % Hud._plain(label))
	elif int(where[0]) != int(info.get("world", 0)):
		travel_to(str(hud.instance_paths.get(int(where[0]), "")), where[1], label, tid)
	else:
		route_to(where[1], label, tid, TALK_RANGE - 0.5, 0, true)

func _nearest_npc(tid: int) -> int:
	var best = 0
	var best_d = INF
	for id in npcs:
		var n = npcs[id]
		if n.tid == tid:
			var d = n.global_position.distance_squared_to(player.global_position)
			if d < best_d:
				best = id
				best_d = d
	return best

# Koordinaten-Link (&pos:(x,y,z,Welt)Name&): Autoroute, wenn der Ort in dieser Welt liegt
# Ziel-Link einer Quest (Z3): den Ort kennt nur der Server (Spawn-Daten) -> Anfrage quest_where, dann Autoroute bis
# ROUTE_TARGET_STOP m vor das Monster bzw. den Sammelpunkt
func _route_target(kind: String, id: int, quest: int) -> void:
	var label = ""
	if kind == "mon" and npc_data != null:
		label = npc_data.display_name(npc_data.info(id), 0)
	elif npc_data != null and npc_data.elements != null:
		label = npc_data.elements.name_of(id)
	label = Hud._plain(label if label != "" else str(id))
	var r = await session.quest_where(kind, id, quest)
	if hud == null or player == null:
		return
	if r["code"] != Proto.Code.OK:
		hud.add_system(hud.texts()["route_unknown"] % label)
		return
	var p: Array = r["data"].get("pos", [])
	if p.size() < 3:
		return
	if int(r["data"].get("world", 0)) != int(info.get("world", 0)):
		travel_to(str(r["data"].get("map", "")), Vector3(p[0], p[1], p[2]), label)
		return
	route_to(Vector3(p[0], p[1], p[2]), label, 0, ROUTE_TARGET_STOP, 0, true)

# world_id zählt wie die Client-Daten (Quest-Texte): Map über InstanceWorld.lua
func _route_pos(goal: Vector3, world_id: int, label: String) -> void:
	if world_id != 0 and world_id != int(info.get("world", 0)):
		var m = str(hud.instance_paths.get(world_id, ""))
		if m != map_name:
			travel_to(m, goal, label)
			return
	route_to(goal, label if label != "" else hud.texts()["map_point"], 0, 1.0, 0, true)


# ====================================================
# AUTOROUTE ÜBER TELEPORTER (Bug-Fahrplan B31d, Planung B31e)
# ====================================================
# travel_to(Map, Ziel, Name): kürzester Weg im Teleport-Netz des Servers (transmit_graph) - Dijkstra über die Orte, an denen
# die Figur steht (Start, Ankunft eines Teleports): zu Fuß zu einem Teleporter derselben Map (Luftlinie mal TRAVEL_WALK), von
# dort zu einem seiner Ziele (TRAVEL_HOP in derselben Welt, TRAVEL_WORLD mit Weltwechsel), am Ende zu Fuß zum Ziel. Nur Ziele,
# die die Figur nehmen kann (Stufe, Geld, nicht nur im Karawanenhandel, keine Unterstadt) und deren Map der Client hat.
# Auch in derselben Map (Klick auf die Gebietskarte): ein Teleporter wird genommen, sobald er den Weg abkürzt (Wunsch des
# Spielers: vorzugsweise Teleporter), sonst wie bisher zu Fuß. Dann Autoroute zum Teleporter, teleportieren (pos_correct bzw.
# Weltwechsel), weiter bis zum Ziel. Die Reise merkt sich login_screen (travel), damit sie den Weltwechsel übersteht; Abbruch
# der Autoroute (Taste, Klick) beendet sie. Ziel-Höhe NAN (Kartenpunkt): unterster begehbarer Boden.
func _graph() -> Dictionary:
	if login.transmit_graph.is_empty():
		var r = await session.transmit_graph()
		if r.get("code", -1) == Proto.Code.OK:
			login.transmit_graph = r["data"]
	return login.transmit_graph

static func _svc(services: Dictionary, id) -> Dictionary:
	return services.get(int(id), services.get(str(id), {}))

static func _v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and a.size() >= 3 else Vector3.ZERO

static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func travel_to(goal_map: String, goal: Vector3, label: String, tid: int = 0) -> void:
	if player == null or hud == null:
		return
	if goal_map == "":
		goal_map = map_name
	var g = await _graph()
	if player == null or hud == null:
		return
	var hops = _travel_plan(g, goal_map, goal)
	if hops.is_empty():
		if goal_map == map_name:
			_route_final(goal, label, tid)
		else:
			var why = _travel_refusal(g, goal_map, goal)
			hud.add_system(why if why != "" else hud.texts()["route_far"] % Hud._plain(label))
		return
	cancel_route()
	login.travel = {"map": goal_map, "goal": goal, "label": label, "tid": tid, "hops": hops}
	hud.add_info(hud.texts()["travel_start"] % [Hud._plain(label), hops.size()])
	_travel_next()

# letztes Stück zu Fuß (Höhe NAN: Kartenpunkt ohne Höhe, wie der Klick auf die Gebietskarte bisher)
func _route_final(goal: Vector3, label: String, tid: int) -> void:
	if is_nan(goal.y):
		route_to(Vector3(goal.x, player.global_position.y, goal.z), label, tid, TALK_RANGE - 0.5 if tid != 0 else 0.0)
	else:
		route_to(goal, label, tid, TALK_RANGE - 0.5 if tid != 0 else 1.0, 0, true)

# Kein Weg in eine andere Map - warum (Wunsch des Spielers: die Stufe nennen)? Der Reihe nach wie CECAutoMove: Stufe (kleinste,
# mit der es einen Weg gäbe: "Erreiche Level %d, um diese Karte zu betreten."), Geld (NPC_TRANSMIT_ERR_MONEY), dann eine Map
# auf dem Weg, die dieser Client nicht hat (map_not_here); sonst "" (kein Teleporter dorthin)
func _travel_refusal(g: Dictionary, goal_map: String, goal: Vector3) -> String:
	var level = int(hud.stats.get("level", 1))
	var levels = []
	for s in (g.get("services", {}) as Dictionary).values():
		var l = int(s.get("level", 0))
		if l > level and not l in levels:
			levels.append(l)
	levels.sort()
	for l in levels:
		if not _travel_plan(g, goal_map, goal, l, false, false).is_empty():
			return hud.texts()["level_low"] % l
	if not _travel_plan(g, goal_map, goal, level, false, false).is_empty():
		var hops = _travel_plan(g, goal_map, goal, level, true, false)
		if hops.is_empty():
			return hud._transfer_text("NPC_TRANSMIT_ERR_MONEY")
		for m in hops.map(func(hp): return str(hp["to"])) + [goal_map]:
			if m != map_name and not map_available(m):
				return hud.texts()["map_not_here"] % hud.map_display_name(m)
	return ""

# Sprünge [{map, tid, sid, pos, target, to, arrive}] von hier zum Ziel, [] = zu Fuß bzw. kein Weg; max_level / check_money /
# check_maps: Grenzen statt Stufe, Geld und vorhandener Maps der Figur (für _travel_refusal)
func _travel_plan(g: Dictionary, goal_map: String, goal: Vector3, max_level: int = -1, check_money: bool = true,
		check_maps: bool = true) -> Array:
	var services: Dictionary = g.get("services", {})
	var level = max_level if max_level >= 0 else (int(hud.stats.get("level", 1)) if hud != null else 1)
	var money = (hud._money_total() if hud != null else 0) if check_money else 1 << 62
	var stones = []
	var by_map = {} # Map -> ihre Teleporter
	for st in g.get("stones", []):
		var own = _svc(services, st["sid"])
		if not own.is_empty() and int(own.get("trade", 0)) != Hud.TRADE_ONLY and (str(st["map"]) == map_name or not check_maps
				or map_available(str(st["map"]))):
			stones.append(st)
			if not by_map.has(str(st["map"])):
				by_map[str(st["map"])] = []
			by_map[str(st["map"])].append(st)
	# Orte: 0 = Start, dann je erreichbares Ziel seine Ankunft
	var places = [{"map": map_name, "pos": player.global_position}]
	var arrive_of = {}
	for st in stones:
		for t in _svc(services, st["sid"]).get("targets", []):
			var d = _svc(services, t)
			var tm = str(d.get("map", ""))
			if arrive_of.has(int(t)) or d.is_empty() or tm == "" or int(d.get("uc", 0)) != 0 or int(d.get("trade", 0)) == Hud.TRADE_ONLY:
				continue
			if (tm != map_name and check_maps and not map_available(tm)) or int(d.get("level", 0)) > level or int(d.get("fee", 0)) > money:
				continue
			arrive_of[int(t)] = places.size()
			places.append({"map": tm, "pos": _v3(d.get("pos"))})
	var n = places.size()
	var cost = []
	cost.resize(n)
	cost.fill(INF)
	cost[0] = 0.0
	var prev = []
	prev.resize(n)
	var done = []
	done.resize(n)
	done.fill(false)
	var best = INF
	var last = -1
	while true:
		var u = -1
		for i in n:
			if not done[i] and cost[i] < INF and (u < 0 or cost[i] < cost[u]):
				u = i
		if u < 0 or cost[u] >= best:
			break
		done[u] = true
		var here: Dictionary = places[u]
		if str(here["map"]) == goal_map:
			var c = cost[u] + _flat(here["pos"], goal) * TRAVEL_WALK
			if c < best:
				best = c
				last = u
		for st in by_map.get(str(here["map"]), []):
			var walk = cost[u] + _flat(here["pos"], _v3(st["pos"])) * TRAVEL_WALK
			for t in _svc(services, st["sid"]).get("targets", []):
				var v = int(arrive_of.get(int(t), -1))
				if v < 0 or done[v]:
					continue
				var c = walk + (TRAVEL_HOP if str(places[v]["map"]) == str(st["map"]) else TRAVEL_WORLD)
				if c < cost[v]:
					cost[v] = c
					prev[v] = [u, st, int(t)]
	if last < 0:
		return []
	var hops = []
	var i = last
	while i != 0:
		var pr: Array = prev[i]
		var st: Dictionary = pr[1]
		hops.push_front({"map": str(st["map"]), "tid": int(st["tid"]), "sid": int(st["sid"]), "pos": _v3(st["pos"]),
			"target": int(pr[2]), "to": str(places[i]["map"]), "arrive": places[i]["pos"]})
		i = int(pr[0])
	return hops

# nächster Schritt der Reise: alle Sprünge gemacht -> Autoroute zum Ziel, sonst zum Teleporter des nächsten Sprungs
func _travel_next() -> void:
	var t: Dictionary = login.travel
	if t.is_empty() or player == null or hud == null:
		return
	var hops: Array = t["hops"]
	if hops.is_empty() and str(t["map"]) == map_name:
		login.travel = {}
		_route_final(t["goal"], str(t["label"]), int(t.get("tid", 0)))
		return
	if hops.is_empty() or str(hops[0]["map"]) != map_name:
		login.travel = {}
		hud.add_system(hud.texts()["route_far"] % Hud._plain(str(t["label"])))
		return
	var hop: Dictionary = hops[0]
	route_to(hop["pos"], _transfer_name(int(hop["sid"]), str(t["label"])), int(hop["tid"]), TALK_RANGE - 0.5, 0, true)
	var req = _route_next if not _route_next.is_empty() else route
	req["travel"] = true

# am Teleporter angekommen: teleportieren (wie ein Klick im Teleportfenster); ein Weltwechsel setzt die Reise in der neuen Map
# fort, ein Teleport in derselben Welt (pos_correct) gleich hier
func _travel_arrived() -> void:
	var t: Dictionary = login.travel
	if t.is_empty() or (t["hops"] as Array).is_empty():
		return
	var hop: Dictionary = t["hops"][0]
	var id = _nearest_npc(int(hop["tid"]))
	var n = npcs.get(id)
	if n == null or player.global_position.distance_to(n.global_position) > TALK_CLOSE:
		login.travel = {}
		hud.add_system(hud.texts()["route_stuck"])
		return
	(t["hops"] as Array).pop_front()
	transfer_npc = id
	_transfer_shown = {}
	var ok = await _on_transmit(int(hop["target"]))
	if not ready_in_world: # Weltwechsel: weiter in der neuen Map (start)
		return
	if not ok or not is_same(login.travel, t):
		if is_same(login.travel, t):
			login.travel = {}
		return
	# auf pos_correct warten (setzt die Figur an die Ankunft; eine Route davor würde place() abbrechen)
	var arrive: Vector3 = hop["arrive"]
	for k in TRAVEL_PLACE_FRAMES:
		if player == null or not is_same(login.travel, t) or _flat(player.global_position, arrive) <= TRAVEL_PLACED:
			break
		await get_tree().physics_frame
	if player != null and is_same(login.travel, t):
		_travel_settle = {"until": Time.get_ticks_msec() + TRAVEL_SETTLE_MS, "at": arrive}
		_travel_next()

# pos_correct kurz nach einem Teleport der Reise, wieder auf die Ankunft und die Figur noch in der Nähe: nur die Wiederholung
# (Antwort auf ein MOVE von vor dem Versetzen) - die Route zum Ziel läuft weiter (sonst blieb die Figur an der Ankunft stehen)
func _travel_echo(to: Vector3) -> bool:
	if _travel_settle.is_empty() or Time.get_ticks_msec() > int(_travel_settle["until"]):
		return false
	return _flat(to, _travel_settle["at"]) <= 1.0 and _flat(to, player.global_position) <= TRAVEL_SETTLE_DIST

# Teleport-Netz des Servers für die Punktlinien im Teleportfenster (hud.transmit_services)
func _load_transmit() -> void:
	var g = await _graph()
	if hud == null:
		return
	var services: Dictionary = g.get("services", {})
	hud.transmit_services = {}
	for k in services:
		hud.transmit_services[int(k)] = services[k]


# ====================================================
# INVENTAR, AUSRÜSTUNG, SAMMELN
# ====================================================
static func _equip_dict(list: Array) -> Dictionary:
	var out = {}
	for e in list:
		out[int(e[0])] = int(e[1])
	return out

# {Platz: ID} -> {Platz: Modellpfad} für Rasse / Klasse / Geschlecht
# {Platz: ID} -> {Platz: Modellpfad}, die Waffe (0) als {model, left, type} (angelica_player.gd)
func equip_models(equip: Dictionary, race: int, cls: int, gender: int) -> Dictionary:
	var out = {}
	if item_data == null:
		return out
	for slot in equip:
		var id = int(equip[slot])
		var path = item_data.model(id, race, cls, gender)
		if path == "":
			continue
		if int(slot) == 0:
			out[0] = {"model": path, "left": item_data.model(id, race, cls, gender, true),
				"type": int(item_data.info(id).get("action_type", 0))}
		else:
			out[int(slot)] = path
	return out

func _bag_count(id: int) -> int:
	var n = 0
	if hud != null:
		for key in ["bag", "task"]: # Tasche und Quest-Tasche (GUI-Fahrplan G6)
			var pack: Dictionary = hud.inventory.get(key, {})
			for pos in pack:
				if pack[pos][0] == id:
					n += pack[pos][1]
	return n

func _set_inventory(data: Dictionary) -> void:
	if hud == null:
		return
	var old: Dictionary = hud.inventory["equip"].duplicate()
	hud.set_inventory(data)
	if hud.inventory["equip"] != old:
		_rebuild_own_model()
	_refresh_quests()

# Eigene Figur mit der aktuellen Ausrüstung neu bauen
func _rebuild_own_model() -> void:
	var c: Dictionary = info["char"]
	var err = factory.build(int(c["race"]), int(c["gender"]), int(c["class"]), c.get("appearance", {}), _actions(hud.inventory["equip"]),
		equip_models(hud.inventory["equip"], int(c["race"]), int(c["class"]), int(c["gender"])))
	if err != "":
		warnings.append(err)
		return
	player.replace_model(factory.detach())
	player.suffix = _suffix(hud.inventory["equip"])
	if attack_fx != null:
		attack_fx.prewarm(player.model, _actions(hud.inventory["equip"]))
	_add_skill_actions()

# Aktionen der Figuren (mit Kampf-Aktionen der Waffenart) und Endung des Normalangriffs
func _actions(equip: Dictionary) -> Array:
	return _player_script.combat_actions(_action_type(equip))

func _suffix(equip: Dictionary) -> String:
	return _player_script.suffix_of(_action_type(equip))

func _action_type(equip: Dictionary) -> int:
	var w = int(equip.get(0, 0))
	return int(item_data.info(w).get("action_type", 0)) if w != 0 and item_data != null else 0

func _remote_model(r) -> Node3D:
	return _build_remote(r)[0]

# Modell einer anderen Figur mit Ausrüstung -> [Modell oder null, Höhe]
func _build_remote(r) -> Array:
	var err = factory.build(r.race, r.gender, r.cls, r.appearance, _actions(_equip_dict(r.equip)),
		equip_models(_equip_dict(r.equip), r.race, r.cls, r.gender))
	if err != "":
		warnings.append(err)
		return [null, 1.8]
	var height = maxf(1.0, factory.bounds().size.y)
	return [factory.detach(), height]

# Rechtsklick auf einen Taschenplatz: Quest-Würfel benutzen, Ausrüstung anlegen; anderes (Material, Quest-Gegenstände,
# Sammel-Werkzeuge wie die Fackeln) hat keine Rechtsklick-Wirkung - Werkzeuge nimmt das Sammeln selbst aus der Tasche
func _use_bag(pos: int) -> void:
	var e = hud.inventory["bag"].get(pos) if hud != null else null
	if e == null or item_data == null:
		return
	var i: Dictionary = item_data.info(int(e[0]))
	if i.get("use", false):
		_use_item(pos)
	elif i.get("equip", false) and int(i.get("mask", 0)) != 0:
		_equip(pos)

# Zerstören (hud.gd hat schon gefragt): ganzer Stapel; Meldung DESTROY_ITEM ("%d %s zerstört") der Spieldaten
func _destroy(pos: int, id: int) -> void:
	var e = hud.inventory["bag"].get(pos) if hud != null else null
	var n = int(e[1]) if e != null else 1
	var r = await session.item_destroy(pos, id)
	if hud == null:
		return
	if r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))
		return
	var msg = hud.game_text("DESTROY_ITEM")
	if msg.count("%") >= 2:
		hud.add_info(Hud._plain(msg % [n, Hud._plain(item_data.info(id)["name"])]))

func _equip(pos: int) -> void:
	var r = await session.equip(pos)
	if hud != null and r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))

func _unequip(slot: int, pos: int) -> void:
	var r = await session.unequip(slot, pos)
	if hud != null and r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))

func _move_item(from: int, to: int) -> void:
	var r = await session.move_item(from, to)
	if hud != null and r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))

# Sammelpunkt angeklickt: hinlaufen (bis zu seinem Abstand), dann sammeln
func gather_at(id: int) -> void:
	var n = npcs.get(id)
	if n == null or not gathering.is_empty():
		return
	var i: Dictionary = npc_data.info(n.tid)
	var dist = maxf(1.0, float(i.get("dist", 3.0)))
	if player.global_position.distance_to(n.global_position) <= dist:
		_start_gather(id)
		return
	route_to(n.global_position, str(i["name"]), 0, dist - 0.7, 0, true)
	route["gather"] = id

func _start_gather(id: int) -> void:
	var n = npcs.get(id)
	if n == null:
		return
	var r = await session.gather(id)
	if hud == null:
		return
	if r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))
		return
	var i: Dictionary = npc_data.info(n.tid)
	var secs = maxf(0.1, float(r["data"].get("time", 1)))
	gathering = {"id": id, "time": secs, "end": Time.get_ticks_msec() + int(secs * 1000.0),
		"desc": str(i.get("desc", "")) if str(i.get("desc", "")) != "" else hud.texts()["gather"], "pos": player.global_position}
	player.face(n.global_position)
	hud.set_progress(gathering["desc"], 0.0)
	var acts = gather_acts(i)
	if not acts.is_empty() and player.play_segment(acts[0], acts[1]):
		gathering["acts"] = acts

# Sammel-Aktion eines Sammelpunkts -> [Start, Schleife, Ende] in der Waffen-Variante der eigenen Figur ([] = keine);
# baut fehlende Aktionen am Modell nach (angelica_player.gd add_actions)
# Wie CECPlayer::PlayVocationAction: Arten 1 - 11 sind mehrteilig (IsSegmentedAction, PlaySegmentedAction); sonst
# (Art 0, z.B. Lagerfeuer, Heuhaufen, Kürbis, Ei der Grünen Kröte am Boden) nur die Schleife "<action>_<Waffe>", ohne
# Start und Ende - ohne action nichts (Stehen)
func gather_acts(i: Dictionary) -> Array:
	var loop = str(i.get("action", ""))
	var t = int(i.get("act_type", 0))
	var names: Array
	if t >= VOCATION_SEGMENTED[0] and t <= VOCATION_SEGMENTED[1]:
		var base = str(VOCATION_ACTS.get(t, loop.trim_suffix("循环") if loop.ends_with("循环") else ""))
		if base == "":
			return []
		names = [base + "开始", base + "循环", base + "结束"]
	elif loop != "":
		names = ["", loop, ""]
	else:
		return []
	var suffix = str(player.suffix) if player != null else "空手"
	var want = []
	for nm in names:
		if nm != "":
			for v in [nm + "_" + suffix, nm + "_空手", nm + "_通用", nm]:
				if not v in want:
					want.append(v)
	if factory != null and player != null and player.model != null:
		factory.add_actions(player.model, want) # baut nur die fehlenden
	var out = []
	for nm in names:
		var pick = ""
		if nm != "" and player != null and player.anim != null:
			for v in [nm + "_" + suffix, nm + "_空手", nm + "_通用", nm]:
				if player.anim.has_animation(v):
					pick = v
					break
		out.append(pick)
	return out if out[1] != "" else []

# Jedes Bild: Fortschritt; bewegt sich die Figur, bricht das Sammeln ab
func _update_gather() -> void:
	if gathering.is_empty():
		return
	if player.global_position.distance_to(gathering["pos"]) > GATHER_MOVE:
		if gathering.has("acts"):
			player.stop_once()
		gathering = {}
		hud.set_progress("", 0.0)
		session.gather_cancel()
		return
	var left = float(gathering["end"] - Time.get_ticks_msec()) / 1000.0
	hud.set_progress(gathering["desc"], 1.0 - clampf(left / float(gathering["time"]), 0.0, 1.0))

# Gegenstand benutzen (Quest-Würfel wie der EXP-Cocktail): Leiste wie beim Sammeln, Bewegen bricht ab; die Wirkung
# (EXP) meldet der Server als Quest-Belohnung
func _use_item(pos: int) -> void:
	if not using.is_empty() or not gathering.is_empty() or player.dead:
		return
	if not casting.is_empty():
		hud.add_system(Proto.text(Proto.Code.SKILL_BUSY, login.language))
		return
	var bag_e = hud.inventory["bag"].get(pos)
	if bag_e != null and item_data != null:
		var where = dice_place_text(item_data.info(int(bag_e[0])))
		if where != "": # nicht am Ort: nur die Richtung, nichts an den Server (wie das Original)
			hud.add_system(where)
			return
	var r = await session.item_use(pos)
	if hud == null:
		return
	if r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))
		return
	if r["data"].has("skill"): # Fertigkeits-Gegenstand (B17): wirkt wie ein Einsetzen, Ende mit skill_end
		_item_cast(r["data"])
		return
	var secs = float(r["data"].get("time", 0))
	if secs <= 0.0:
		return
	var desc = str(item_data.info(int(r["data"].get("id", 0))).get("use_desc", ""))
	using = {"slot": pos, "time": secs, "end": Time.get_ticks_msec() + int(secs * 1000.0),
		"desc": desc if desc != "" else hud.texts()["use"], "pos": player.global_position}
	hud.set_progress(using["desc"], 0.0)

# Quest-Würfel mit Ort (item_data at): "" am Ort (oder ohne Ort), sonst die Richtung wie CECHostPlayer::UseItemInPack -
# DEST_ERRINSTANCE auf einer anderen Map; Himmelsrichtung nach der Lage zur Box (schräg: nach dem Winkel zur Mitte), dazu
# (Wunsch des Spielers) der Abstand zur Mitte; in der Box nur zu hoch / zu tief: DEST_DOWNSIDE / DEST_UPSIDE. In
# DICE_HINT_NEAR m Nähe erscheint das Hinweis-Modell an der Mitte
func dice_place_text(i: Dictionary) -> String:
	var at: Array = i.get("at", [])
	if at.is_empty() or player == null:
		return ""
	if world_tag() != int(at[0]):
		return _dest_text("DEST_ERRINSTANCE")
	var pos: Vector3 = player.global_position
	var center: Vector3 = at[1]
	var half: Vector3 = at[2]
	if pos.distance_to(center) <= DICE_HINT_NEAR:
		_show_dice_hint(str(i.get("hint", "")), center)
	var x = 0 if pos.x < center.x - half.x else (1 if pos.x > center.x + half.x else 2)
	var z = 0 if pos.z < center.z - half.z else (1 if pos.z > center.z + half.z else 2)
	if x == 2 and z == 2:
		if pos.y < center.y - half.y:
			return _dest_text("DEST_UPSIDE")
		if pos.y > center.y + half.y:
			return _dest_text("DEST_DOWNSIDE")
		return ""
	var key: String = DEST_KEYS[x * 3 + z]
	var dist = pos.distance_to(center)
	if x < 2 and z < 2 and dist > 0.1:
		var f = asin(clampf((center.z - pos.z) / dist, -1.0, 1.0))
		var east = center.x - pos.x > 0.0
		if f < -PI * 3.0 / 8.0:
			key = "DEST_SOUTH"
		elif f < -PI / 8.0:
			key = "DEST_SOUTHEAST" if east else "DEST_SOUTHWEST"
		elif f < PI / 8.0:
			key = "DEST_EAST" if east else "DEST_WEST"
		elif f < PI * 3.0 / 8.0:
			key = "DEST_NORTHEAST" if east else "DEST_NORTHWEST"
		else:
			key = "DEST_NORTH"
	var flat = Vector2(center.x - pos.x, center.z - pos.z).length()
	return _dest_text(key) + hud.texts()["dest_dist"] % int(round(flat))

func _dest_text(key: String) -> String:
	var t = hud.game_text(key)
	return t if t != "" else key

# Welt-Nummer der Map (Server/maps.json tag der Hauptwelt; sonst "s<Nummer>")
func world_tag() -> int:
	if ResourceLoader.exists(SPAWNS):
		var src: Array = load(SPAWNS).sources(map_name)
		if not src.is_empty():
			return int(src[0]["tag"])
	return map_name.substr(1).to_int() if map_name.begins_with("s") and map_name.substr(1).is_valid_int() else -1

# Hinweis-Modell des Quest-Würfels an der Mitte des Orts (zur Laufzeit gebaut, Aktion "动画" in Schleife)
func _show_dice_hint(ecm: String, center: Vector3) -> void:
	if _dice_hint.has("node") and is_instance_valid(_dice_hint["node"]):
		_dice_hint["node"].queue_free()
	_dice_hint = {}
	if ecm == "" or npc_data == null:
		return
	ecm = npc_data.importer().find_game_file(ecm) # Pfad der Spieldaten (models\...) -> Datei, wie die NPC-Modelle
	if ecm == "":
		return
	if not _built.has(ecm):
		_built[ecm] = _build_model(ecm)
	var scene: PackedScene = _built[ecm]
	if scene == null:
		return
	var node = scene.instantiate() as Node3D
	node.name = "Wuerfel-Hinweis"
	add_child(node)
	node.global_position = center
	var ap = node.get_node_or_null("AnimationPlayer") as AnimationPlayer
	if ap != null and not ap.get_animation_list().is_empty():
		var list = ap.get_animation_list()
		var a = "动画" if list.has("动画") else list[0] # das Original spielt "动画"; ein einzelnes Modell hat oft nur eine
		ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR
		ap.play(a)
	_dice_hint = {"node": node, "pos": center, "end": Time.get_ticks_msec() + int(DICE_HINT_TIME * 1000.0)}
	_update_dice_hint()

func _update_dice_hint() -> void:
	if _dice_hint.is_empty():
		return
	var node = _dice_hint["node"]
	if not is_instance_valid(node) or Time.get_ticks_msec() >= int(_dice_hint["end"]):
		if is_instance_valid(node):
			node.queue_free()
		_dice_hint = {}
		return
	var c: Vector3 = _dice_hint["pos"]
	var d = Vector2(player.global_position.x - c.x, player.global_position.z - c.z).length() if player != null else 0.0
	node.visible = d < DICE_HINT_FADE
	node.scale = Vector3.ONE * (2.0 + d / DICE_HINT_FADE * 4.0)

func _update_use() -> void:
	if using.is_empty():
		return
	if player.global_position.distance_to(using["pos"]) > GATHER_MOVE:
		using = {}
		hud.set_progress("", 0.0) # der Server bricht beim Bewegen selbst ab (use_end)
		return
	var left = float(using["end"] - Time.get_ticks_msec()) / 1000.0
	hud.set_progress(using["desc"], 1.0 - clampf(left / float(using["time"]), 0.0, 1.0))

func _use_end(_d: Dictionary) -> void:
	using = {}
	if hud != null and gathering.is_empty():
		hud.set_progress("", 0.0)

func _gather_end(d: Dictionary) -> void:
	if hud == null:
		return
	var was = not gathering.is_empty()
	var acts: Array = gathering.get("acts", [])
	gathering = {}
	hud.set_progress("", 0.0)
	if not acts.is_empty():
		if d.get("ok", false):
			player.end_segment(str(acts[2])) # Ende der Sammel-Aktion, dann Stehen
		else:
			player.stop_once()
	if not d.get("ok", false):
		return
	var got: Array = d.get("items", [])
	for it in got:
		hud.add_info(hud.texts()["gain_item"] % [Hud._plain(item_data.info(int(it[0]))["name"]), int(it[1])])
	if got.is_empty() and was:
		hud.add_info(hud.texts()["gather_none"])

# ====================================================
# KAMPF
# ====================================================
# Monster angreifen: in Reichweite gleich, sonst hinlaufen
func attack_target(id: int) -> void:
	var n = npcs.get(id)
	if n == null or player.dead:
		return
	if seals.get("melee", false):
		hud.add_system(Proto.text(Proto.Code.ATTACK_SEALED, login.language))
		return
	var reach = _my_range()
	if _flat_dist(n.global_position) <= reach:
		_start_attack(id)
		return
	route_to(n.global_position, npc_data.display_name(npc_data.info(n.tid), n.level), 0, reach - 1.0, 0, true)
	route["attack"] = id

func _start_attack(id: int) -> void:
	var r = await session.attack(id)
	if hud == null:
		return
	if r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))
		return
	attacking = id
	attack_range = float(r["data"].get("range", 4.0))
	player.mark_fight() # Waffe ziehen (CECHPWorkTrace: SetIsFighting(true, 6000))

# Ansturm (Meldung skill_move): die Figur läuft in time ms an pos
func _skill_move(d: Dictionary) -> void:
	var pos: Array = d.get("pos", [])
	var n = _node_of(int(d.get("id", 0)))
	if pos.size() != 3 or n == null:
		return
	var to = Vector3(pos[0], pos[1], pos[2])
	if n == player:
		player.dash(to, int(d.get("time", 0)) / 1000.0)
	elif n.has_method("dash"):
		n.dash(to, int(d.get("time", 0)) / 1000.0)

# Siegel der eigenen Figur (Meldung seal): stehen bleiben, Normalangriff beenden, Symbole (hud.gd)
func _set_seals(d: Dictionary) -> void:
	seals = d.duplicate()
	if player != null:
		player.rooted = seals.get("root", false) # beendet im nächsten Bild Klickziel und Autoroute (route_finished)
	if seals.get("melee", false):
		attacking = 0 # der Server hat den Normalangriff beendet
	if hud != null:
		hud.seals = seals

func stop_attack() -> void:
	if attacking != 0:
		attacking = 0
		session.attack_stop()

func _on_manual_move() -> void:
	stop_attack()

# Laufen schneidet eine noch laufende eigene Aktion ab: ihre Effekte enden wie im Original (eine neue Aktion beendet die
# kombinierte: A3DCombActDynData::RemoveAllActiveFx -> ausblenden, in der Welt stehen gelassen)
func _on_action_cut() -> void:
	if attack_fx != null:
		attack_fx.stop_events(player)

func _on_move_marked(at: Vector3, normal: Vector3) -> void:
	if attack_fx == null:
		return
	attack_fx.detach(move_mark) # Start(true): von vorn
	var up = normal.normalized() if normal.length() > 0.1 else Vector3.UP
	move_mark = attack_fx.spawn(MOVE_TARGET_GFX, Transform3D(Basis(Quaternion(Vector3.UP, up)), at + up * MOVE_TARGET_UP), self)
	if move_mark is Node:
		move_mark.name = "Klickziel"

# Wellen an der Oberfläche um die eigene und die anderen Figuren im Wasser (water_waves.gd)
func _update_waves() -> void:
	if waves == null or player == null or water.areas.is_empty():
		return
	var moving = [Proto.MOVE_WALK, Proto.MOVE_RUN, Proto.MOVE_SWIM]
	var figs = [[player, player.model, player.state in moving]]
	for r in remotes.values():
		figs.append([r, r.model, r.state in moving and not r.dead])
	waves.update(figs, player.camera)

func _update_move_mark() -> void:
	if move_mark != null and (attack_fx == null or not attack_fx.attached(move_mark) or player == null or player.target == null):
		if attack_fx != null:
			attack_fx.detach(move_mark)
		move_mark = null

# Reichweite des Normalangriffs (Waffe, sonst 4 m wie CHARRACTER_CLASS_CONFIG)
func _my_range() -> float:
	var w = int(hud.inventory["equip"].get(0, 0)) if hud != null else 0
	var r = float(item_data.info(w).get("range", 0.0)) if w != 0 else 0.0
	return r if r > 0.0 else 4.0

func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()

# Jedes Bild: läuft das Ziel aus der Reichweite, folgt die Figur
func _update_attack() -> void:
	if attacking == 0 or player.dead:
		return
	var n = npcs.get(attacking)
	if n == null:
		attacking = 0
		return
	if not player.following() and route.is_empty() and Time.get_ticks_msec() >= _attack_hold:
		var d = _flat_dist(n.global_position)
		if d > attack_range + CHASE_FROM:
			player.target = n.global_position
		elif player.target != null and d <= attack_range + 0.5:
			player.target = null
			player.face(n.global_position)

# ====================================================
# FERTIGKEITEN
# ====================================================
# Fertigkeit einsetzen (Taste 1 - 0, Klick auf die Leiste); tries = wie oft schon nachgelaufen
func use_skill(id: int, tries: int = 0) -> void:
	if player == null or player.dead or hud == null:
		return
	if id < 0: # Befehl auf der Leiste (Grundaktion, SCT_COMMAND)
		var action = Hud.command_action(id)
		if action != "":
			_basic_action(action)
		return
	var i: Dictionary = skill_info.get(str(id), {})
	var code = Proto.Code.OK
	if i.get("switch", false) and hud.switched.has(id) and casting.is_empty():
		_switch_off(id) # eingeschalteter Schalter: aus, ohne weitere Prüfungen (TrySwitchOff)
		return
	if i.get("passive", false):
		code = Proto.Code.SKILL_PASSIVE
	elif i.is_empty() or not i.get("usable", false):
		code = Proto.Code.SKILL_NOT_YET
	elif hud.skill_sealed(id):
		code = Proto.Code.SKILL_SEALED
	elif hud.needs_weapon(id):
		code = Proto.Code.NEED_WEAPON
	elif casting.has("item") or not gathering.is_empty():
		code = Proto.Code.SKILL_BUSY
	elif hud.cool_fraction(id) > 0.0:
		code = Proto.Code.SKILL_COOLDOWN
	elif not hud.mana_ok(id):
		code = Proto.Code.NO_MANA
	elif not i.get("bless", false) and (target_kind != "monster" or not npcs.has(target_id) or npcs[target_id].dead):
		code = Proto.Code.NO_TARGET
	if code == Proto.Code.NEED_WEAPON: # Text des Originals (global_string.lua CHECK_SKILL_CAST_CONDITION11, ohne "#C")
		var t = hud.game_text("CHECK_SKILL_CAST_CONDITION11").trim_prefix("#C")
		hud.add_system(t if t != "" else Proto.text(code, login.language))
		return
	if code != Proto.Code.OK:
		hud.add_system(Proto.text(code, login.language))
		return
	# Während des Zauberns vormerken: im Original geht sie gleich an den Server, der sie hinter die laufende stellt (AddSession:
	# session_skill wartet in der Liste) und direkt nach deren Ende beginnt, ohne Normalangriff dazwischen; hier schickt sie
	# _skill_end. Eine spätere ersetzt die vorgemerkte, dieselbe zählt nicht; solange die Antwort aussteht, zählt kein Druck
	# (CastSkill: IsWaitingSkillPrtcl)
	if not casting.is_empty():
		if casting.has("end") and int(casting["id"]) != id:
			next_skill = id
		return
	if i.get("bless", false): # Stärkung: gewählter Spieler, sonst (kein Ziel, Monster, nur-selbst) die eigene Figur
		var friend = target_kind == "player" and remotes.has(target_id) and not i.get("self", false)
		_start_skill(id, target_id if friend else my_id)
		return
	var n = npcs[target_id]
	var reach = maxf(1.0, float(i.get("cast", i.get("range", 4.0))))
	if _flat_dist(n.global_position) > reach and tries < SKILL_CHASE:
		route_to(n.global_position, npc_data.display_name(npc_data.info(n.tid), n.level), 0, maxf(0.5, reach - 0.5), 0, true)
		route["skill"] = id
		route["skill_target"] = target_id
		route["skill_tries"] = tries
		return
	_start_skill(id, target_id)

# Plus-Knopf im K-Fenster: nächste Stufe lernen (der Server meldet skill_level / skill_info / skill_catalog / stats).
# Bezahlt wird mit Seelenmünzen; reichen sie nicht, fragt ein Meldungsfenster, ob Goldmünzen den Rest decken (Z4)
func _learn_skill(id: int) -> void:
	var r = await session.skill_learn(id)
	if hud == null:
		return
	if r["code"] == Proto.Code.NOT_ENOUGH_BIND_MONEY:
		var lack = int(r["data"].get("cost", 0)) - int(r["data"].get("bind", 0))
		if hud.aui.has_message_box() or await hud.aui.message_box(hud.texts()["learn_ask"] % hud.money_text(lack),
				Hud.AuiManager.MB_YESNO) != "IDYES" or hud == null:
			return
		r = await session.skill_learn(id, true)
		if hud == null:
			return
	if r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))
	elif skill_data != null:
		hud.add_info(hud.texts()["skill_learned"] % [Hud._plain(skill_data.skill_name(id)), int(r["data"].get("level", 1))])

# Grundaktion aus dem K-Fenster (Reiter Grundlagen)
func _basic_action(action: String) -> void:
	match action:
		"attack":
			if target_kind == "monster" and npcs.has(target_id) and not npcs[target_id].dead:
				_start_attack(target_id)
			else:
				hud.add_system(Proto.text(Proto.Code.NO_TARGET, login.language))
		"interrupt":
			if not casting.is_empty():
				session.skill_cancel()
		_:
			hud.add_system(hud.texts()["not_yet"])

# Schalter ausschalten: der Server entfernt seine Effekte und meldet skill_switch (aus)
func _switch_off(id: int) -> void:
	casting = {"pending": id}
	var r = await session.skill_cast(id, my_id, player.global_position)
	casting = {}
	if hud != null and r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))

func _start_skill(id: int, tid: int) -> void:
	var n = _node_of(tid)
	if n == null or player.dead or not casting.is_empty():
		return
	var instant = skill_info.get(str(id), {}).get("instant", false)
	if not instant:
		player.target = null # Sofort-Fertigkeiten (z.B. Gebet) unterbrechen das Laufen nicht
	if n != player:
		player.face(n.global_position)
	casting = {"pending": id}
	var r = await session.skill_cast(id, tid, player.global_position)
	if hud == null:
		return
	if r["code"] != Proto.Code.OK:
		casting = {}
		hud.add_system(Proto.text(r["code"], login.language))
		return
	if r["data"].get("off", false): # war schon an (der Server hat ihn ausgeschaltet)
		casting = {}
		return
	if r["data"].get("melee_end", false):
		attacking = 0 # der Server hat den Normalangriff beendet (eine Fertigkeit ersetzt ihn)
	var i: Dictionary = skill_info.get(str(id), {})
	var t = int(r["data"].get("time", i.get("time", 0)))
	var act = _weapon_act(str(i.get("act", "")))
	casting = {"id": id, "time": t, "end": Time.get_ticks_msec() + t, "target": tid, "pos": player.global_position,
		"name": Hud._plain(skill_data.skill_name(id)) if skill_data != null else str(id), "act": act}
	_casts[my_id] = {"act": act, "start": Time.get_ticks_msec(), "skill": id}
	player.mark_fight()
	var length = player.play_skill(act)
	if attack_fx != null and attack_fx.importer != null:
		attack_fx.play_events(player, player.model, act, length, t / 1000.0 if act.contains("循环") else 0.0)
		if t > 0 and is_instance_valid(n): # Geschoss mit der Bewegung, nicht erst mit dem Treffer (attack_fx.gd launch)
			attack_fx.launch(player, player.model, act, n, id, t)
	if t > 0:
		hud.set_progress(casting["name"], 0.0)

# Fertigkeits-Gegenstand (Antwort von item_use mit skill, B17): Zaubern wie _start_skill, Name des Gegenstands im Balken
func _item_cast(d: Dictionary) -> void:
	if d.get("melee_end", false):
		attacking = 0
	var id = int(d.get("skill", 0))
	var t = int(d.get("time", 0))
	var act = _weapon_act(str(d.get("act", "")))
	if t > 0:
		player.target = null
	casting = {"id": id, "time": t, "end": Time.get_ticks_msec() + t, "target": my_id, "pos": player.global_position,
		"name": Hud._plain(item_data.info(int(d.get("id", 0)))["name"]), "act": act, "item": int(d.get("id", 0))}
	_casts[my_id] = {"act": act, "start": Time.get_ticks_msec(), "skill": id}
	if act != "":
		var length = player.play_skill(act)
		if attack_fx != null and attack_fx.importer != null:
			attack_fx.play_events(player, player.model, act, length, 0.0)
	if t > 0:
		hud.set_progress(casting["name"], 0.0)

# Während des Zauberns steht die Figur (CECHostPlayer::CanDo CANDO_MOVETO, IsSpellingMagic mit bSkillInterruptByMove aus wie
# im Original voreingestellt; Gegenstand mit Zauberzeit: IsUsingItem): von der Anfrage bis skill_end, außer bei Sofort-
# Fertigkeiten (time_type 2, CAST_INSTANT_SKILL ohne CECHPWorkSpell)
func _move_locked() -> bool:
	if casting.is_empty():
		return false
	var id = int(casting.get("id", casting.get("pending", 0)))
	return casting.has("item") or not skill_info.get(str(id), {}).get("instant", false)

# Jedes Bild: Zauberbalken; bewegt sich die Figur doch (Rückstoß, Korrektur), bricht das Zaubern ab (der Server entscheidet)
func _update_cast() -> void:
	if not casting.has("end"):
		return
	if int(casting["time"]) > 0 and not casting.get("cancel_sent", false) and _flat_dist(casting["pos"]) > CAST_MOVE:
		casting["cancel_sent"] = true
		session.skill_cancel()
	if int(casting["time"]) > 0:
		var left = int(casting["end"]) - Time.get_ticks_msec()
		hud.set_progress(casting["name"], 1.0 - clampf(float(left) / int(casting["time"]), 0.0, 1.0))

# Zaubern fertig (ok) bzw. abgebrochen
func _skill_end(d: Dictionary) -> void:
	if int(d.get("src", 0)) != my_id:
		var r = remotes.get(int(d.get("src", 0)))
		var looped = str(_casts.get(int(d.get("src", 0)), {}).get("act", "")).contains("循环")
		if r != null and (not d.get("ok", false) or looped):
			r.stop_once() # abgebrochen bzw. Schleifen-Aktion (Stadtportal) zu Ende
			if attack_fx != null:
				attack_fx.stop_events(r)
		return
	var was = casting
	casting = {}
	var next = next_skill
	next_skill = 0
	if hud == null:
		return
	hud.set_progress("", 0.0)
	var ok = d.get("ok", false)
	if not ok:
		player.stop_once()
		if attack_fx != null:
			attack_fx.stop_events(player)
		hud.add_system(hud.texts()["skill_stopped"])
	elif str(was.get("act", "")).contains("循环"):
		player.stop_once() # Schleifen-Aktion (Stadtportal) endet mit dem Zaubern
		if attack_fx != null:
			attack_fx.stop_events(player)
	# AUTOATTACK_ACTIVATE (autoattack 0): danach Normalangriff aufs Ziel, auch nach einem Abbruch (OnMsg_Host_Stop_Skill /
	# OnMsg_Self_Skill_Interrupted: ChangeToMelee -> NormalAttackObject); er holt erst aus (combat.gd PLAYER_ATTACK_POINT)
	var tid = int(was.get("target", 0))
	if skill_info.get(str(was.get("id", 0)), {}).get("auto", false) and attacking == 0 and not player.dead and npcs.has(tid) \
			and not npcs[tid].dead:
		_start_attack(tid)
	if next != 0 and ok: # vorgemerkte Fertigkeit: nach dem Angriff geschickt, beginnt sie vor seinem ersten Schlag
		use_skill(next)

# Eine andere Figur zaubert (skill_start)
func _other_skill(d: Dictionary) -> void:
	var src = int(d.get("src", 0))
	var act = str(d.get("act", ""))
	var r = remotes.get(src)
	if r == null or r.model == null:
		_casts[src] = {"act": act, "start": Time.get_ticks_msec(), "skill": int(d.get("id", 0))}
		return
	if factory != null and r.anim != null:
		factory.add_actions(r.model, _act_variants(act, r.suffix)) # baut nur die fehlenden
	act = _weapon_act(act, r)
	_casts[src] = {"act": act, "start": Time.get_ticks_msec(), "skill": int(d.get("id", 0))}
	var dst = _node_of(int(d.get("dst", 0)))
	if dst != null:
		r.face(dst.global_position)
	r.mark_fight()
	var length = r.play_skill(act)
	if attack_fx != null and attack_fx.importer != null:
		attack_fx.play_events(r, r.model, act, length, int(d.get("time", 0)) / 1000.0 if act.contains("循环") else 0.0)
		if int(d.get("time", 0)) > 0 and dst != null:
			attack_fx.launch(r, r.model, act, dst, int(d.get("id", 0)), int(d.get("time", 0)))

# Name der Rückkehrstadt für die Fertigkeiten-Texte (GameApi.GetHostTownName im Stadtportal): das Gebiet
# (precinct.clt) am nächsten Stadtpunkt der Welt, wie der Server ihn für Stadtportal und Wiederbeleben wählt
func _update_town() -> void:
	if skill_data == null or precinct == null or player == null or towns.is_empty():
		return
	var best: Vector3 = towns[0]
	for t in towns:
		if (t as Vector3).distance_to(player.global_position) < best.distance_to(player.global_position):
			best = t
	skill_data.host_town = precinct.name_at(best.x, best.z)

# Aktionen der bekannten Fertigkeiten an die eigene Figur (fehlen nach jedem Neubau)
func _add_skill_actions() -> void:
	if player == null or player.model == null or factory == null:
		return
	var acts = []
	for k in skill_info:
		var a = str(skill_info[k].get("act", ""))
		if a != "" and not a in acts:
			acts.append(a)
	for a in acts.duplicate():
		for v in _act_variants(a, player.suffix):
			if not v in acts:
				acts.append(v)
	if factory.add_actions(player.model, acts) > 0 and attack_fx != null and attack_fx.importer != null:
		attack_fx.prewarm(player.model, acts)
	# GFX der Statuseffekte, die die Fertigkeiten auslösen (Server: skill_info lights), an der eigenen Figur und am Ziel (P3)
	if attack_fx != null and attack_fx.importer != null and buff_data != null and info.has("char"):
		var lights = []
		for k in skill_info:
			for l in skill_info[k].get("lights", []):
				if not l in lights:
					lights.append(l)
		attack_fx.prewarm_gfx(buff_data.light_gfx(int(info["char"]["race"]), int(info["char"]["class"]), lights))

# Eine Aktion ohne Waffe (_空手) gibt es je Waffenart (kombinierte Aktionen der .ecm, z.B. 回城循环_巨剑 mit eigenem
# GFX und Klang): [Variante der Waffe, die genannte, die allgemeine (_通用)]; sonst nur die genannte
static func _act_variants(act: String, suffix: String) -> Array:
	if not act.ends_with("_空手"):
		return [act]
	var base = act.trim_suffix("_空手")
	var out = []
	for a in [base + "_" + suffix, act, base + "_通用"]:
		if not a in out:
			out.append(a)
	return out

# Aktion in der Variante der Waffe (回城循环_空手 -> 回城循环_巨剑), sonst die genannte, sonst die allgemeine (_通用),
# je nachdem, welche das Modell hat; fig = die eigene Figur (Standard) oder eine andere
func _weapon_act(act: String, fig = null) -> String:
	var f = fig if fig != null else player
	if f == null or f.anim == null:
		return act
	for a in _act_variants(act, str(f.suffix)):
		if f.anim.has_animation(a):
			return a
	return act

func _node_of(id: int) -> Node3D:
	if id == my_id:
		return player
	return npcs.get(id, remotes.get(id))

func _on_hit(d: Dictionary) -> void:
	if hud == null:
		return
	var src = _node_of(int(d.get("src", 0)))
	var dst = _node_of(int(d.get("dst", 0)))
	if d.has("buff"): # Schaden über Zeit (Statuseffekt): nur Zahl und Leben, keine Aktion
		if dst != null:
			_hit_result(d, dst)
		return
	for n in ([src] if d.get("bless", false) else [src, dst]): # Spieler: Waffen in die Hand (Kampfzustand)
		if n != null and n.has_method("mark_fight"):
			n.mark_fight()
	var action = ""
	var skill = int(d.get("skill", 0))
	if src != null and dst != null and skill != 0: # Fertigkeit: Aktion läuft seit dem Zaubern
		# nur die Aktion derselben Fertigkeit (B10): bei Sofort-Fertigkeiten wie Gebet kommt der Treffer vor der Antwort aufs
		# Zaubern - die gemerkte Aktion war noch die vorige (Feuerball) und schoss deren Feuerball auf die eigene Figur
		var c: Dictionary = _casts.get(int(d.get("src", 0)), {})
		if int(c.get("skill", 0)) == skill:
			action = str(c.get("act", ""))
		elif src == player and skill_info.has(str(skill)):
			action = _weapon_act(str(skill_info[str(skill)].get("act", "")))
		if src.has_method("face"):
			src.face(dst.global_position)
	elif src != null and dst != null:
		if src == player:
			player.face(dst.global_position)
			action = player.play_attack()
			if not player.following():
				player.target = null # der Server schlägt zu: in Reichweite, stehen bleiben
				var act_len = player.anim.get_animation(action).length if player.anim != null and player.anim.has_animation(action) else 0.0
				_attack_hold = Time.get_ticks_msec() + int(maxf(ATTACK_HOLD, act_len) * 1000.0)
		elif src.has_method("play_attack"):
			if src.has_method("face"):
				src.face(dst.global_position)
			action = src.play_attack()
	if dst == null:
		return
	if src != null and attack_fx != null and attack_fx.importer != null:
		var perform = int(d.get("perform", 1))
		if skill != 0 and attack_fx.resolve(src, skill, dst, _hit_result.bind(d, dst), perform):
			return # der Effekt läuft schon seit der Bewegung (launch beim Zaubern): Zahl und Leben mit seinem Einschlag
		if skill != 0 and perform > 1:
			# weitere Wirkung derselben Fertigkeit (skill_cast.gd _perform, z.B. 2. Schlag der Naturwut) ohne Abschuss (erst
			# mitten im Zaubern in Sicht): ihre GFX lief schon mit der ersten - nur Zahl und Leben
			_hit_result(d, dst)
			return
		attack_fx.play(src, src.get("model"), action, dst, _hit_result.bind(d, dst), int(d.get("elapsed", 0)) if skill != 0 else 0)
	else:
		_hit_result(d, dst)

# Heilung durch einen Statuseffekt: grüne Zahl, Leben
func _on_heal(d: Dictionary) -> void:
	var dst = _node_of(int(d.get("dst", 0)))
	if hud == null or dst == null:
		return
	if dst == player or int(d.get("src", 0)) == my_id:
		_bubble(BubbleText.HEAL, dst, int(d.get("amount", 0)), 0) # BUBBLE_HEAL: grüne Ziffern (cure_green)
	if dst == player:
		hud.set_stats({"hp": int(d.get("hp", 0)), "max_hp": int(d.get("max_hp", 1))})
		info["hp"] = int(d.get("hp", 0))
	elif int(d.get("dst", 0)) == target_id:
		_update_target_life(d)

# Statuseffekte einer Figur / eines Monsters (Meldung buffs, Ziel-Info): Restzeit -> Ende auf der eigenen Uhr
func _set_buffs(id: int, list: Array, look: Dictionary = {}) -> void:
	if not look.is_empty():
		_apply_look(id, look)
	var now = Time.get_ticks_msec()
	var out = []
	for e in list:
		if e is Array and e.size() >= 4:
			out.append([int(e[0]), int(e[1]), now + int(e[2]) if int(e[2]) > 0 else 0, int(e[3]), int(e[4]) if e.size() > 4 else -1])
	if out.is_empty():
		buffs.erase(id)
	else:
		buffs[id] = out
	if hud != null:
		if id == my_id:
			var before = hud.my_buffs.map(func(b): return int(b[0]))
			hud.set_buffs(out)
			if out.map(func(b): return int(b[0])) != before:
				_refresh_quest_icons(true) # Effekt-Bedingungen (m_PremBuff, need_buffs): z.B. graues "!" am Grab wird gelb
		if id == target_id and hud.target_id == id:
			hud.set_target_buffs(out)
	_update_buff_gfx(id)

# Aussehen einer Figur (Video-Fahrplan V9, Meldung look des Servers): Tarnung (sneak) und Verwandlung (shape)
func _apply_look(id: int, look: Dictionary) -> void:
	var node = _node_of(id)
	var shape = int(look.get("shape", 0))
	if node != null and node.has_method("set_shape") and shape != int(node.get("shape_id")):
		var scene = _shape_scene(shape) if shape != 0 else null
		if shape == 0 or scene != null:
			var sfx = str(node.get("suffix"))
			node.set_shape(shape, scene, func(m): _shape_actions(m, shape, sfx))
			_shape_fx(node)
	if node != null and node.has_method("set_sneak"):
		var on = bool(look.get("sneak", false))
		var thief = node.thief if node == player else int(node.get("cls")) == SneakFade.THIEF_CLASS
		if on and thief and factory != null and node.get("model") != null:
			var sfx = str(node.get("suffix"))
			factory.add_actions(node.model, ["潜行_" + sfx, "潜行_空手", "战斗站立_" + sfx]) # Schleichen: nur die fehlenden
			_loop_moves(node.model)
		node.set_sneak(on)

# Modell einer Gestalt (CHANGE_SHAPE_ESSENCE file_model, z.B. models\npcs\变身\狼人男变身\狼人男变身.ecm), gebaut wie die
# NPC-Modelle und gemerkt; null ohne Modell
func _shape_scene(shape: int) -> PackedScene:
	var key = "shape:%d" % shape
	if _built.has(key):
		return _built[key]
	var scene: PackedScene = null
	var el = npc_data.elements if npc_data != null else null
	var r: Dictionary = el.get_record(shape) if el != null else {}
	if str(r.get("_type", "")) == "CHANGE_SHAPE_ESSENCE":
		var ecm = npc_data.importer().find_game_file(el.path_of(int(r.get("file_model", 0))))
		if ecm != "":
			scene = _build_model(ecm)
	if scene == null:
		warnings.append("Verwandlung %d: kein Modell" % shape)
	_built[key] = scene
	return scene

# Die gebaute Gestalt hat nur die Grund-Spuren ihrer .stck: ihre kombinierten Aktionen (spielerartig, z.B. 站立_匕首) baut
# angelica_player.gd add_actions wie bei den Figuren - Stehen, Laufen, Springen, Kampf, Schleichen; die der Fertigkeiten
# kommen beim Einsetzen dazu (_add_skill_actions / skill_start)
const SHAPE_ACTIONS = ["站立", "行走", "奔跑", "跳跃起", "跳跃循环", "跳跃落地", "战斗站立", "战斗奔跑", "普通攻击1", "普通攻击2",
	"普通攻击3", "潜行", "受伤"]
func _shape_actions(m: Node3D, shape: int, sfx: String) -> void:
	var ecm = ""
	var el = npc_data.elements if npc_data != null else null
	var r: Dictionary = el.get_record(shape) if el != null else {}
	if not r.is_empty():
		ecm = npc_data.importer().find_game_file(el.path_of(int(r.get("file_model", 0))))
	if factory == null or ecm == "" or not factory.adopt(m, ecm):
		return
	var want = []
	for base in SHAPE_ACTIONS:
		for s in [sfx, "空手"]:
			if not (base + "_" + s) in want:
				want.append(base + "_" + s)
	factory.add_actions(m, want)
	_loop_moves(m)

# Nachgeladene Aktionen (add_actions) laufen einmal (für Fertigkeiten gedacht); Bewegungen der Gestalt und das Schleichen
# wiederholen sich wie die der Figur
const LOOP_MOVES = ["站立", "行走", "奔跑", "战斗站立", "战斗奔跑", "潜行", "跳跃循环", "战斗跳跃循环", "游泳站立", "游泳前进"]
static func _loop_moves(m: Node) -> void:
	var ap = m.get_node_or_null("AnimationPlayer") as AnimationPlayer if m != null else null
	if ap == null:
		return
	for a in ap.get_animation_list():
		if str(a).get_slice("_", 0) in LOOP_MOVES:
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR

# Verwandlungs-Effekt am Rücken der (neuen) Gestalt, einmal abgespielt
func _shape_fx(node: Node3D) -> void:
	if attack_fx == null or attack_fx.importer == null or node.get("model") == null:
		return
	attack_fx.attach_for(node, node.model, SHAPE_GFX, SHAPE_HOOK, 0.5, SHAPE_GFX_MAX)

# Figur / Monster aus der Sicht (oder tot): Effekte und ihre GFX weg
func _forget_buffs(id: int) -> void:
	buffs.erase(id)
	for n in _buff_gfx.get(id, {}).get("nodes", {}).values():
		if attack_fx != null:
			attack_fx.detach(n)
	_buff_gfx.erase(id)

# GFX der Effekte am Modell wie CECPlayer / CECNPC::SetNewExtendStates: je sichtbarem Zustand (light der Vorlage) das
# GFX aus buff_gfx.lua (angelica_buffs.gd gfx) am Haken bzw. an der Figur, solange ein Effekt mit ihm liegt; Spieler
# nach Rasse / Klasse, NPCs und Monster mit dem Eintrag 0. Neues Modell (Ausrüstung, nachgebautes NPC) -> neu anhängen
func _update_buff_gfx(id: int) -> void:
	var node = _node_of(id)
	var model = node.get("model") if node != null else null
	var mid = model.get_instance_id() if is_instance_valid(model) else 0
	var g: Dictionary = _buff_gfx.get(id, {"model": mid, "nodes": {}})
	var nodes: Dictionary = g["nodes"]
	var want = {}
	if node != null and buff_data != null and attack_fx != null and attack_fx.importer != null:
		for e in buffs.get(id, []):
			if int(e[4]) >= 0:
				want[int(e[4])] = true
	for light in nodes.keys():
		if not want.has(light) or attack_fx == null or not attack_fx.attached(nodes[light]) or int(g["model"]) != mid:
			if attack_fx != null:
				attack_fx.detach(nodes[light])
			nodes.erase(light)
	g["model"] = mid
	var rp = Vector2i.ZERO
	if node == player:
		rp = Vector2i(int(info["char"]["race"]), int(info["char"]["class"]))
	elif node is RemotePlayer:
		rp = Vector2i(node.race, node.cls)
	for light in want:
		if not nodes.has(light):
			var f: Array = buff_data.gfx(rp.x, rp.y, light)
			var n = attack_fx.attach(node, model, f[0], f[1]) if not f.is_empty() else null
			if n != null:
				nodes[light] = n
	if nodes.is_empty():
		_buff_gfx.erase(id)
	else:
		_buff_gfx[id] = g

# Wirkung eines Treffers beim Einschlag (attack_fx.gd): Zahl, Treffer-Aktion, Leben
func _hit_result(d: Dictionary, dst) -> void:
	if hud == null or not is_instance_valid(dst) or d.get("bless", false):
		return # Stärkung: nur das Treffer-GFX (die Heilung kommt als heal)
	_damage_bubble(d, dst)
	if dst == player:
		hud.set_stats({"hp": int(d.get("hp", 0)), "max_hp": int(d.get("max_hp", 1))})
		info["hp"] = int(d.get("hp", 0))
		player.play_hurt()
	else:
		if dst.has_method("play_hurt") and not d.get("miss", false):
			dst.play_hurt()
		if int(d.get("dst", 0)) == target_id:
			_update_target_life(d)

# Schwebende Zahl wie das Original (bubble_text.gd, CECNPC / CECPlayer::Damaged): nur, woran die eigene Figur beteiligt ist
# (IsBubbleDamageShow), Farbe nach GetBubbleDamagResIdx (an der eigenen Figur rot mit Minus, eigener Normalangriff weiß, eigene
# Fertigkeit gelb); ganz vom Schild aufgefangen (B24, kein Bild im Original) als Schrift
func _damage_bubble(d: Dictionary, dst) -> void:
	var src_id = int(d.get("src", 0))
	var to_me = dst == player
	if not to_me and src_id != my_id:
		return
	if dst is WorldNpc and not npc_data.info(dst.tid).get("show_injured", true):
		return
	var src = _node_of(src_id)
	if to_me and src is WorldNpc and not npc_data.info(src.tid).get("show_damage", true):
		return
	var idx = 0 if to_me else (2 if int(d.get("skill", 0)) != 0 else 1)
	var dmg = int(d.get("dmg", 0))
	var kind = -1
	if d.get("miss", false):
		kind = BubbleText.MISS
	elif d.get("immune", false):
		kind = BubbleText.IMMUNE
	elif int(d.get("absorb", 0)) > 0 and dmg <= 0:
		_float_text(dst, hud.texts()["absorb"], COLOR_DAMAGE, false)
		return
	elif d.get("nodmg", false) or dmg <= 0:
		return # Fluch ohne Schaden: keine Zahl
	else:
		kind = BubbleText.CRIT if d.get("crit", false) else BubbleText.DAMAGE
	_bubble(kind, dst, dmg, idx)

func _bubble(kind: int, node: Node3D, num: int, idx: int) -> void:
	if bubbles == null or not is_instance_valid(node):
		return
	if bubbles.aui == null and hud != null:
		bubbles.aui = hud.aui
	var h = float(node.get("height")) if node.get("height") != null else 1.8
	bubbles.bubble(kind, node.global_position, h * 0.5, num, idx, node == player)

func _update_target_life(d: Dictionary) -> void:
	_target_life = [int(d.get("hp", 0)), maxi(1, int(d.get("max_hp", 1)))]
	hud.update_target(_target_life[0], _target_life[1])

# Schwebende Schrift über einer Figur (nur noch "Absorbiert": dafür hat das Original kein Bild)
func _float_text(node: Node3D, text: String, color: Color, big: bool) -> void:
	var l = Label3D.new()
	l.text = text
	MirrorView.setup_label(l) # lesbar trotz gespiegeltem Bild (mirror_view.gd)
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0009 if big else 0.0007
	l.font_size = 40
	l.outline_size = 10
	l.modulate = color
	l.render_priority = 2
	add_child(l)
	var h = float(node.get("height")) if node.get("height") != null else 1.8
	var from = node.global_position + Vector3(randf_range(-0.3, 0.3), h + 0.3, 0)
	l.global_position = from
	var tw = create_tween()
	tw.tween_property(l, "global_position", from + Vector3(0, 1.2, 0), FLOAT_TIME)
	tw.parallel().tween_property(l, "modulate:a", 0.0, FLOAT_TIME * 0.6).set_delay(FLOAT_TIME * 0.4)
	tw.tween_callback(l.queue_free)

func _my_death() -> void:
	stop_attack()
	cancel_route()
	attacking = 0
	if not gathering.is_empty() or not using.is_empty():
		gathering = {}
		using = {}
		hud.set_progress("", 0.0)
	player.die()
	if hud != null:
		hud.close_npc()
		hud.show_revive(true)

func _revive() -> void:
	var r = await session.revive()
	if hud == null:
		return
	if r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))
		hud.d_revive_enable(true)
		return
	player.revive()
	hud.show_revive(false)

func _on_npc_option(command: int, task: int) -> void:
	var npc = talk_npc
	var r = {}
	match command:
		QuestData.NPC_GIVE_TASK:
			r = await session.quest_accept(npc, task)
		QuestData.NPC_COMPLETE_TASK:
			r = await session.quest_complete(npc, task)
		QuestData.TALK_GIVEUP_TASK:
			r = await session.quest_abandon(int(quest_data.top_of(quest_data.task(task)).get("id", task)))
	if hud == null:
		return
	if r.get("code", Proto.Code.OK) != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))

# "Aufgeben" im Quest-Fenster
# Shylias Markt: Fenster-Quest ohne NPC annehmen (Essenz-Tausch, Geschenke; die Belohnung meldet quest_event)
func _award_task(id: int) -> void:
	if id == 0:
		return
	var r = await session.quest_accept(0, id)
	if hud != null and r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))

# Shylias Markt: eigener Gegenstand gratis (Trank der Vollendung); die Tasche meldet der Server mit inventory
func _free_item(id: int) -> void:
	var r = await session.free_item(id)
	if hud == null:
		return
	if r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))
	elif item_data != null:
		hud.add_info(hud.texts()["gain_item"] % [item_data.info(id)["name"], int(r["data"].get("count", 1))])

func _abandon(id: int) -> void:
	var r = await session.quest_abandon(int(quest_data.top_of(quest_data.task(id)).get("id", id)) if quest_data != null else id)
	if hud != null and r["code"] != Proto.Code.OK:
		hud.add_system(Proto.text(r["code"], login.language))

# Verfolgung und Symbole über den NPCs nach dem Quest-Zustand
func _refresh_quests() -> void:
	if quest_data == null or quest_data.tasks == null or hud == null:
		return
	hud.set_trace(quest_data.trace(func(tid): return npc_data.info(tid)["name"]))
	hud.refresh_quests()
	hud.refresh_lvup() # Shylias Markt: Knöpfe nach Quest-Zustand
	_refresh_quest_icons()

# Symbole über den NPCs (nach Quest-Zustand und eigenen Effekten)
# only_buffs: nur NPCs, deren Quests von Statuseffekten abhängen (sonst rechnete jeder Trank alle NPCs neu)
func _refresh_quest_icons(only_buffs: bool = false) -> void:
	if quest_data == null or quest_data.tasks == null:
		return
	for id in npcs:
		if npc_data.info(npcs[id].tid)["npc"] and (not only_buffs or quest_data.uses_buffs(npcs[id].tid)):
			if ready_in_world and NpcModels.enabled:
				npc_models.want_icon(id) # nach und nach (H5)
			else:
				update_quest_icon(npcs[id])
	_refresh_mine_glow()

func update_quest_icon(n) -> void:
	n.set_quest_icon(_icon(quest_data.head_icon(n.tid)))

func _icon(icon_name: String) -> Texture2D:
	if icon_name == "":
		return null
	if not _icons.has(icon_name):
		_icons[icon_name] = quest_data.icon_atlas(icon_name)
	return _icons[icon_name]

# quest_event: Meldung im Chat (neu, erfüllt mit Belohnung, gescheitert)
func _quest_event(d: Dictionary) -> void:
	if hud == null or quest_data == null:
		return
	var t: Dictionary = quest_data.task(int(d.get("id", 0)))
	var tx: Dictionary = hud.texts()
	var shown = not t.is_empty() and not quest_data.hidden(t) and t["parent"] == 0
	match str(d.get("kind", "")):
		"new":
			if shown:
				hud.add_info(tx["quest_new"] % Hud._plain(str(t["name"])), Hud.CH_TASK)
		"done":
			if shown:
				hud.add_info(tx["quest_done"] % Hud._plain(str(t["name"])), Hud.CH_TASK)
		"failed":
			if shown:
				hud.add_info(tx["quest_failed"] % Hud._plain(str(t["name"])), Hud.CH_TASK)
	if int(d.get("exp", 0)) != 0:
		hud.add_info(tx["gain_exp"] % int(d["exp"]))
		if int(d["exp"]) > 0:
			_bubble(BubbleText.EXP, player, int(d["exp"]), 0)
	if int(d.get("gold", 0)) != 0:
		hud.add_info(tx["gain_gold"] % hud.money_text(int(d["gold"])))
	if int(d.get("bind", 0)) != 0:
		hud.add_info(tx["gain_bind"] % hud.money_text(int(d["bind"])))
	for it in d.get("items", []):
		var item_name = npc_data.elements.name_of(int(it[0])) if npc_data.elements != null else str(it[0])
		hud.add_info(tx["gain_item"] % [Hud._plain(item_name), int(it[1])])
	if str(d.get("kind", "")) == "bag_full":
		hud.add_system(tx["bag_full_quest"])

# stats: Stufe, EXP, Leben, Mana, Geld
# Schnellleiste: Platz belegen / leeren (Server prüft, dann der HUD)
func _set_shortcut(bar: int, slot: int, id: int) -> void:
	var r = await session.shortcut(bar, slot, id)
	if hud == null:
		return
	if r["code"] == Proto.Code.OK:
		hud.set_shortcut(bar, slot, id)
		_skills_state = _skills_export()
	else:
		hud.add_system(Proto.text(r["code"], login.language))

func _skills_seen(ids: Array) -> void:
	await session.skill_seen(ids)
	_skills_state = _skills_export()

# Zustand des HUD im Format von world_ready (Skin-Wechsel baut den HUD neu)
func _skills_export() -> Dictionary:
	if hud == null:
		return _skills_state
	var st: Dictionary = hud.skill_state
	var sc = []
	for k in st["shortcuts"]:
		sc.append([k.x, k.y, st["shortcuts"][k]])
	var sk = []
	for id in st["skills"]:
		sk.append([id, st["skills"][id]])
	var cat = []
	for id in hud.catalog:
		var c: Dictionary = hud.catalog[id]
		cat.append([id, c["next"], c["req"], c["cost"], c["max"], c["type"], c["use"], c["first"], c.get("tome", 0)])
	var race = hud.race_list.map(func(id): return [id, int(hud.race_info.get(id, {}).get("type", 2)), int(hud.race_info.get(id, {}).get("use", 2))])
	return {"skills": sk, "new": st["new"].duplicate(), "shortcuts": sc, "switched": hud.switched.keys(), "catalog": cat, "race": race}

func _set_stats(d: Dictionary) -> void:
	var old_level = int(info["char"].get("level", 1))
	for k in ["exp", "exp_next", "exp_split", "hp", "max_hp", "mp", "max_mp", "money", "bind_money"]:
		if d.has(k):
			info[k] = d[k]
	if d.has("level"):
		info["char"]["level"] = int(d["level"])
		if skill_data != null:
			skill_data.host_level = int(d["level"])
		if quest_data != null:
			quest_data.player["level"] = int(d["level"])
		if hud != null:
			hud.me["level"] = int(d["level"])
	if d.has("speed_add") and player != null:
		player.speed_add = float(d["speed_add"])
	if hud != null:
		hud.set_stats(d)
		if int(d.get("level", old_level)) > old_level:
			hud.add_info(hud.texts()["level_up"] % int(d["level"]))
			_level_up_fx()

# Stufenaufstieg: GFX am Modell (ohne Haken: an den Füßen, folgt der Figur) für seine Länge, Klang ohne Ort -> Knoten oder Griff
func _level_up_fx() -> Variant:
	if attack_fx == null or attack_fx.importer == null or player == null:
		return null
	var n = attack_fx.attach_for(player, player.model, LEVELUP_GFX, "", 0.5, LEVELUP_MAX)
	var stream = attack_fx._sound(LEVELUP_SFX)
	if stream != null:
		var sp = AudioStreamPlayer.new()
		sp.name = "Stufenaufstieg"
		sp.stream = stream
		add_child(sp)
		sp.finished.connect(sp.queue_free)
		sp.play()
	return n

# Glitzer der Quest-Sammelpunkte (task_in läuft, noch nicht abschließbar), nach jedem Quest-Zustand / jeder Tasche
func _refresh_mine_glow() -> void:
	if quest_data == null or quest_data.tasks == null or attack_fx == null or attack_fx.importer == null or npc_data == null:
		return
	for id in _mine_glow.keys():
		if not npcs.has(id) or not attack_fx.attached(_mine_glow[id]):
			attack_fx.detach(_mine_glow[id])
			_mine_glow.erase(id)
	for id in npcs:
		var n = npcs[id]
		var i: Dictionary = npc_data.info(n.tid)
		var task = int(i.get("task", 0))
		var want = i.get("mine", false) and task != 0 and quest_data.is_active(task) and not quest_data.can_finish(task)
		if want and not _mine_glow.has(id):
			var g = attack_fx.spawn_on(TASK_MINE_GFX, n)
			if g is Node:
				g.name = "Quest_Glitzer"
			if g != null:
				_mine_glow[id] = g
		elif not want and _mine_glow.has(id):
			attack_fx.detach(_mine_glow[id])
			_mine_glow.erase(id)

func _say(text: String, channel: int = Proto.CHAT_SAY, to: String = "") -> void:
	var r = await session.say(text, channel, to)
	if r["code"] != Proto.Code.OK and hud != null:
		hud.add_system(Proto.text(r["code"], login.language))


# ====================================================
# TASTEN, VERLASSEN
# ====================================================
# Tab vor der GUI (sonst wandert der Fokus in die Chat-Eingabe)
func _input(event: InputEvent) -> void:
	var k = event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_TAB and ready_in_world and not aui.has_message_box() \
			and (hud == null or not hud.text_focused()):
		get_viewport().set_input_as_handled()
		tab_target()

func _unhandled_key_input(event: InputEvent) -> void:
	var k = event as InputEventKey
	if k == null or not k.pressed or k.echo or not ready_in_world or aui.has_message_box():
		return
	if hud != null and hud.handle_key(k):
		get_viewport().set_input_as_handled()
		return
	match k.keycode:
		KEY_F1:
			select_target(my_id)
			get_viewport().set_input_as_handled()

# "Wechseln" im Systemmenü: zurück zur Figurenauswahl
func leave() -> void:
	if _leaving:
		return
	_leaving = true
	ready_in_world = false
	if player != null:
		player.input_enabled = false
		session.send_move(player.global_position, player.direction(), Proto.MOVE_STAND)
	await session.world_leave()
	left_world.emit()

# "Verlassen" im Systemmenü: Welt verlassen, abmelden, Spiel beenden
func quit_game() -> void:
	if _leaving:
		return
	_leaving = true
	ready_in_world = false
	if player != null:
		player.input_enabled = false
		session.send_move(player.global_position, player.direction(), Proto.MOVE_STAND)
	await session.world_leave()
	await session.logout()
	session.close()
	if _restart_to != "":
		Renderer.relaunch(_restart_to) # neu mit der gewählten Grafik-Schnittstelle (B28)
	await login.tiles_idle() # kein Lade-Thread mehr mitten in einer Kachel
	get_tree().quit()

# Einstellungen: andere Grafik-Schnittstelle, jetzt neu starten (abmelden, neu starten, beenden)
func _restart_renderer(renderer: String) -> void:
	_restart_to = renderer
	quit_game()

# Klänge der Map anhalten (laufen sie beim Beenden noch, hält der Audio-Server sie fest: Lecks)
func stop_sounds() -> void:
	if map_root == null:
		return
	for n in map_root.find_children("*", "AudioStreamPlayer3D", true, false) + map_root.find_children("*", "AudioStreamPlayer", true, false):
		n.stop()

func _exit_tree() -> void:
	stop_sounds()
	npc_models.close()
	if quest_data != null:
		quest_data.close()
	GpuAnim.clear_banks() # Knochen-Texturen der Modell-Typen dieser Welt, laufendes Vorbacken abbrechen (W5)
	var c = login.get("cursor") if login != null else null
	if c != null:
		c.set_kind(GameCursor.NORMAL) # Figurenauswahl / Login: normaler Zeiger
	get_viewport().use_occlusion_culling = false # Figurenauswahl / Login ohne Verdecker
	if _gfx_parser != null:
		_gfx_parser.set_fog(0.0, 0.0, false) # kein Weltnebel mehr für die additiven GFX (Figurenauswahl, Login)
	if _quest_thread != null and _quest_thread.is_started():
		_quest_thread.wait_to_finish()
	if _skill_thread != null and _skill_thread.is_started():
		_skill_thread.wait_to_finish()
	if _buff_thread != null and _buff_thread.is_started():
		_buff_thread.wait_to_finish()
	if _desc_thread != null and _desc_thread.is_started():
		_desc_thread.wait_to_finish()
	if _item_desc != null:
		_item_desc.close()
	if skill_data != null:
		skill_data.close() # Lua-Tabellen und -Funktionen halten sich sonst gegenseitig fest
	for t in [_movemap_thread, _route_thread]:
		if t != null and t.is_started():
			t.wait_to_finish()
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
	if factory != null:
		factory.free_model()
