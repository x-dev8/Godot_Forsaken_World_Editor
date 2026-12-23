extends Node

# ====================================================
# Spiel-Oberfläche in der Welt (Fahrplan Schritt 8) nach CECGameUIMan, DlgHost, DlgTarget, DlgChat,
# DlgMiniMap und DlgWinTop: die Dialoge der Liste <Skin>gameui (.dcf / .stf der Spieldaten; Skin 2 =
# neuere Oberfläche, 1 = ältere, Einstellung ui_skin; fehlt die Liste, gilt die andere) auf einer
# eigenen AUI-Ebene (ui/aui_manager.gd):
#   Win_CharHead     eigener Kopf: Name, Stufe, Klasse (Pic_Prof0 Bild Klasse - 1), HP / MP mit Zahlen,
#                    XP 0/100 (DlgHost::RefreshHostStats)
#   Win_Target*      Ziel (Monster / NPC / Spieler): Name in der Namensfarbe, Stufe, HP / MP, Statuseffekte
#                    (st_1..8 Stärkungen, debuff_1..8 Schwächungen: Symbol, Stapel; CDlgTarget)
#   Win_Buff         eigene Statuseffekte oben rechts (CDlgBuff::UpdateBuff): Img_Buff0 = lange Stärkungen
#                    (Gesamtdauer ab 30 min; Anzahl, Liste im Tooltip), ab Img_Buff1 die übrigen Stärkungen,
#                    Schwächungen ab der nächsten vollen Reihe (je 10, rechts beginnend); Restzeit Txt_Time
#                    (h / m / s, unter 30 s rot), Stapel auf dem Symbol, Sammelplätze bei zu vielen. Art / Symbol /
#                    Text aus Plugin Data/angelica_buffs.gd (setzt die Welt); Tooltip: Text des Effekts und Restzeit
#   Win_QuickBar0/1  Schnellleisten (0 unten, 1 rechts, je 10 Plätze Sc_1..10 mit Fertigkeiten); die EXP-Teile von
#                    2quickbar0.xml sind aus, die Leiste sitzt auf dem EXP-Balken
#   Win_ExpBar       EXP-Balken über die ganze Unterkante (exp bzw. Skin 1, CDlgExpBar: Pro_Exp EXP / EXP der Stufe, mit
#   Win_ExpGird      der Breite gestreckt), darüber Win_ExpGird: Marke an der nächsten Abschnittsgrenze (split_exp), Tooltip
#                    "Aktuelle EXP / EXP bis zum nächsten Level" (EXP_BAR_NORMAL_HINT, folgt der Maus)
#   Win_Main1        obere Leiste über die ganze Breite (CDlgWinTop::Resize)
#   Win_BaseSkill    Fertigkeiten (K / Knopf): 15 je Seite (Cmd_01.. Symbol, Txt_01.. Name und Stufe), Tooltip mit
#                    der Beschreibung (SkillDesc, Kontext Fenster), Ziehen in eine Schnellleiste
#   Win_NewSKill     neu gelernte Fertigkeiten (Img_Skill1..16, wie CDlgSkill_learnNew): zum Ziehen in die
#                    Leisten; gezogene und beim Schließen alle gelten als weggelegt (skill_seen)
#   Schnellleisten: Ziehen zwischen Plätzen tauscht, aus der Leiste heraus leert; Tooltip (Kontext Leiste);
#                    Tasten 1 - 0 bzw. Linksklick setzen die Fertigkeit ein (Signal skill_use_requested);
#                    Abklingzeit-Uhr (CoolOverlay, Meldung cooldown) auf Leisten und K-Fenster, Symbol
#                    dunkler ohne genug Mana; Zauberbalken: Win_Prgs mit dem Namen der Fertigkeit
#   Win_Chat         Eingabe "Sagen": Enter öffnet und sendet, Esc schließt
#   Win_ChatInfo     Verlauf (Name: Text; Meldungen des Systems rot), höchstens CHAT_LINES Zeilen
#   Win_MiniMap      Kartenbild um die eigene Figur (Lua InstanceWorld.lua: Instance[Welt][0] MiniMap /
#                    rectMap; 512 m * MapZoom 0,5 Durchmesser wie DEFAULT_RADAR_DIAMETER), rund maskiert
#                    (InGame\MiniMapMask.tga), Cursor der Figur (InGame\MiniMapMark\Host.tga), NPCs, Monster
#                    und Spieler als Marken (InGame\MiniMapMark\*.tga), Ziel der Autoroute (AutoMove.tga);
#                    Linksklick auf die Karte = Autoroute dorthin (Signal map_route_requested; world_screen nimmt
#                    einen Teleporter, wenn er den Weg abkürzt, B31e); Name der
#                    Map aus InstanceStr.lua.
#                    Bild und Marken wie im Original (+X rechts, +Z oben): die Kamera ist gespiegelt
#                    (local_player.gd MIRROR_VIEW), die Welt erscheint seitenrichtig; ohne die Spiegelung
#                    wäre die Welt seitenverkehrt und die Minimap müsste es auch sein
#   Win_Inventory    Inventar (B oder Knopf "Inventar", CDlgInventory): Plätze Item_00 - 47 (ab der Größe
#                    der Tasche gesperrt), Symbole mit Anzahl, Goldmünzen und Seelenmünzen (Z4; Diamant / Gold / Silber / Kupfer wie
#                    SetMoneyTextCtrl), Belegung; Rechtsklick benutzt (Quest-Würfel wie der EXP-Cocktail) bzw. legt
#                    Ausrüstung an (Signal use_requested), Ziehen verschiebt bzw. legt an (auf einen Platz im
#                    Charakter-Fenster); Tooltip wie das Original (item_data.gd, LuaItemDesc). Zerstören wie
#                    CDlgInventory / CDlgDragDrop: Btn_Destroy schaltet den Zerstören-Modus (Linksklick auf einen Platz),
#                    Ziehen auf Btn_Destroy oder aus dem Fenster in die Welt; nicht zerstörbar (proc 0x400) -> Hinweis;
#                    Qualität 4 - 7 und 9 fragt Win_Destroy (Schlüsselwort DESTORY_ITEM_KEY eintippen, sonst
#                    INPUT_CONFIRM_ERR), die übrigen ein Meldungsfenster (gameui.stf 987, übersetzt; fehlt er, die
#                    erste Zeile von DESTORY_ITEM_CONFIRM); dann Signal destroy_requested
#   Win_Character    Charakter (C oder Knopf "Figur", CDlgCharacter): Ausrüstungsplätze Equip_NN (NN =
#                    EQUIP_INDEX_*), Rechtsklick / Ziehen in die Tasche legt ab; Name, Klasse und Stufe,
#                    Leben / Mana, Angriff, Verteidigung, Treffer, Ausweichen, Krit-Werte (stats.attr des
#                    Servers, mit den Effekten); Figur als Bild Img_Male / Img_Female wie im Original (Z6: kein 3D-Bild)
#   Win_CharacterDetail  zweite Seite des Charakters (Z6, CDlgCharacter::OnCommand_Page): eigenes Fenster an derselben
#                    Stelle, Reiter Rdo_Title (Grundwerte) / Rdo_Reputation (Meisterschaft / Widerstand) schalten um;
#                    Txt_Mas00..06 / Txt_Res00..06 je Element, Platz 07 PvE-Intensität / -Zähigkeit (UpdateInfoEx,
#                    negative Widerstände rot), Ausrüstungsplätze wie Win_Character
#   Win_Prgs         Fortschritt beim Sammeln (Text des Sammelpunkts) und beim Zaubern (Name der Fertigkeit)
#   Win_Message4     "Ihr seid gestorben!" (CDlgRevive): Wiederbeleben (Btn_Decide, am nächsten Punkt) -
#                    Signal revive_requested; die übrigen Arten (durch andere, mit Gegenstand, perfekt)
#                    gibt es noch nicht
#   Win_QuestMinion  Quest-Verfolgung (CDlgTask "Win_QuestMinion"): je Quest Titel, laufender Teil,
#                    Ziel; NPC-Namen grün unterstrichen als Link (Klick = Autoroute, Signal
#                    route_npc_requested), Klick auf den Titel öffnet links daneben Win_QuestMinionDes
#                    (Ziel, Beschreibung, Belohnung), "-" / "+" klappt die Quest ein / aus. Statt der
#                    AUI-Baumansicht ein RichTextLabel an ihrer Stelle (die Godot-Baumansicht kennt keine
#                    Links im Text). Rechtsklick auf eine Zeile -> Popup Win_QuestMinionOption ("Ansehen" öffnet
#                    das Quest-Fenster mit der Quest, "Aufgeben" fragt nach)
#   Win_Quest        Quest-Fenster (Q oder Knopf "Quest"): Tv_Quest mit den laufenden Quests, rechts
#                    (Win_QuestContent) Ziel (NPC als Link), Beschreibung und Belohnung, "Aufgeben"
#                    (nur mit giveup); Rechtsklick auf eine Quest -> Popup Win_QuestOption ("Aufgeben").
#                    Aufgeben fragt immer erst (gameui.stf 236, Signal quest_abandon_requested erst nach OK)
#   Win_NPC          NPC-Fenster (CDlgNPC): Gruß des NPCs, Quest-Einträge (quest_data.gd npc_entries)
#                    mit Symbol (nicht annehmbare grau, NPC_GREY), "Gespräch beenden"; ein Eintrag zeigt sein Gespräch (talk_proc: Fenster
#                    mit Text und Optionen; Option = nächstes Fenster bzw. Sonderbefehl: Quest geben /
#                    abschließen / aufgeben -> Signal npc_option, zurück, beenden), "Zurück" zur Übersicht
#   Win_Main1 - 4    Leisten oben; Knopf "System" öffnet das Systemmenü, die übrigen melden im Chat,
#                    dass es sie noch nicht gibt
#   Win_Quit         Systemmenü (Esc): Wechseln = zurück zur Figurenauswahl, Verlassen = Spiel beenden,
#                    Zurück / Schließen, Fenster wechseln = anderer Skin, Einstellung = Win_SettingSystem
#   Win_SettingSystem Einstellungen (CDlgSettingSystem, Bug-Fahrplan B28), Reiter "Grafik und Audio": "Spielsounds" (Musik) /
#                    "Effekte" an / aus, Regler Musik- / Effekt- / Umgebungslautstärke (0 - 99, wirken sofort wie
#                    MakeChangeNow; ein Häkchen gibt seine Regler frei wie OnTick), dazu Grafik-Schnittstelle Vulkan / OpenGL
#                    (eigenes Auswahlfeld, gilt ab dem nächsten Start; nach dem Übernehmen Frage "Jetzt neu starten?" ->
#                    Signal restart_requested). Übernehmen / Bestätigen speichern (user://settings.cfg, settings),
#                    Verwerfen / Schließen / Esc stellen die gespeicherten Werte wieder her, Standard setzt die Vorgaben.
#                    Die übrigen Grafik-Einstellungen gibt es noch nicht (ausgegraut); die anderen Reiter melden das.
# Lage: wie in der Liste, dazu CECGameUIMan::RearrangeWindows: Ziel-Fenster rechts neben dem Kopf,
# Chatverlauf über der Eingabe; die Schnellleiste mit dem EXP-Balken unten in der Mitte (die
# v260-Quellen ordnen nur Skin 1, in Skin 2 steht sie in der Liste mittig).
# Ausgeblendet wird, was das Spiel ohne die zugehörigen Systeme verbirgt (Hilfe-Pfeile, Effekte, Glaube
# Shen / Mo, VIP, Werbung, Belohnungen ...): HIDE_RE für alle Dialoge, HIDE je Dialog.
# Tasten (world_screen.gd fragt handle_key): Enter Chat, Esc schließt Chat / Ziel / Systemmenü bzw.
# öffnet es, Tab nächstes Monster, F1 eigene Figur, 1 - 0 untere Schnellleiste. Signale an world_screen.gd: target_requested,
# say_requested, leave_requested, quit_requested, skin_requested.
# ====================================================

const AuiManager = preload("ui/aui_manager.gd")
const Settings = preload("../common/settings.gd")
const Audio = preload("audio.gd")
const Renderer = preload("renderer.gd")
const ResourceMonitor = preload("resource_monitor.gd")
const LensFlare = preload("lens_flare.gd")
const Proto = preload("../common/protocol.gd")
const LocalPlayer = preload("local_player.gd")
const LUA = "res://addons/PWE-Manager/Data/angelica_lua.gd"
const FILES = "res://addons/PWE-Manager/Data/angelica_files.gd"
const DOMAIN = "res://addons/PWE-Manager/Data/angelica_domain.gd" # Gebiete der Weltkarte (data\domain.dat)
const EXP_BAR = "ExpBar" # Win_ExpBar (GUI-Fahrplan G1): EXP-Balken über die ganze Unterkante (CDlgExpBar)
const EXP_GRID = "ExpGrid" # Win_ExpGird: Marke am nächsten EXP-Abschnitt und Tooltip (CDlgExpGrid, CECGameUIMan Tick)
const SHOWN = ["CharHead", "Chat", "ChatInfo", "ChatInfo2", "MiniMap", "QuickBar0", "QuickBar1", "WinMain1", "WinMain3",
	"WinMain4", "QuestMinion", "Buff", EXP_BAR, EXP_GRID]
# Dateien, die Skin 2 nicht hat (das Original lädt sie aus gameui.dcf bzw. Skin 1): Kurzname -> Name ohne Skin-Ziffer;
# gesucht wird im eigenen Skin, dann im anderen, dann ohne Ziffer (Skin 1 vor "exp.xml": Raster und Marke wie im Video)
const SKINLESS = {EXP_BAR: "exp", EXP_GRID: "expgrid", "Warrior": "warrior", "MusicBox1": "musicbox1"}
const ClassBars = preload("class_bars.gd") # Klassenleisten (GUI-Fahrplan G9)
const Portrait = preload("portrait.gd") # Gesicht im Kopf-Fenster (GUI-Fahrplan G4)
const HEAD_MASK = "InGame\\Charhead_Frame.tga" # CHAR_HEAD_FRAME (DlgHost.cpp): Alpha = Maske des Gesichts
# Diese Client-Version hat Charhead_Frame.tga nicht: dann ein Kreis wie der dunkle Kreis des Kopfrahmens (Mitte und Radius in
# Pixeln von Pic_HeadFrame, am Bild von 2charhead.xml ausgemessen) mit weichem Rand
const HEAD_CIRCLE = Vector3(34.0, 58.0, 26.0)
const MASK_SHADER = """
shader_type canvas_item;
uniform sampler2D mask : filter_linear;
uniform bool use_mask = true;
uniform vec2 rect_size = vec2(68.0, 80.0);
uniform vec3 circle = vec3(34.0, 58.0, 26.0);
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float a = use_mask ? texture(mask, UV).a : 1.0 - smoothstep(circle.z - 1.5, circle.z, length(UV * rect_size - circle.xy));
	COLOR = vec4(c.rgb, c.a * a);
}
"""
const NOTES_POS = Vector2i(10, -260) # 1gameui.dcf "1MusicBox1.xml 10 -260" (Skin 2 hat die Noten nicht in der Liste)
const STRETCHED = ["WinMain1", EXP_BAR, EXP_GRID] # volle Breite (CDlgWinTop::Resize, CDlgExpBar / CDlgExpGrid::Resize)
const EXP_BAR_POS = Vector2i(0, -2) # gameui.dcf "exp.xml 0 -2": unten bündig; Win_ExpGird ebenso (RearrangeWindows)
# EXP-Teile der Schnellleiste (2quickbar0.xml, 535 px): mit Win_ExpBar aus, die Leiste sitzt auf dem Balken (Original-Video)
const QUICKBAR_EXP = ["Pro_Exp", "Pro_Exp2", "Pro_Exp3", "Img_Exp", "Img_Exppass", "Pro_ExpGird", "Img_Pos"]
const TARGETS = {"monster": "TargetMonster", "npc": "TargetNPC", "player": "TargetPlayer"}
const MENU = "Quit"
const NPC = "NPC"
const QUEST = "Quest"
const QUEST_DES = "QuestMinionDes"
const SETTINGS = "setting_system" # Win_SettingSystem (Datei <Skin>setting_system.xml): Einstellungen Grafik und Audio (B28)
# Win_SettingVideo (Reiter "UI", <Skin>setting_video.xml; GUI-Fahrplan G5 / G10): Ausrüstungsvergleich (Chk_EquipCompare) und
# ein eigener Regler "Oberflächengröße" (die Original-XML hat keinen; rechts in der Zeile "Top-Nachrichten anzeigen"), die
# übrigen Felder grau. Die Reiter Btn_System / Btn_Video wechseln zwischen beiden Fenstern an derselben Stelle; Übernehmen /
# Bestätigen / Verwerfen gelten für beide.
const SETTINGS_VIDEO = "setting_video"
const VIDEO_ON = ["Chk_EquipCompare"]
const UI_SCALE_MIN = 50 # Prozent; Regler in Schritten von UI_SCALE_STEP
const UI_SCALE_MAX = 150
const UI_SCALE_STEP = 5
const SETTINGS_KEYS = ["music", "sound", "music_vol", "sound_vol", "env_vol", "renderer", "sight", "shadow", "resmon", "vsync",
	"sunflare", "ui_scale", "equip_compare", "fps_limit"]
# noch nicht umgesetzte Grafik-Einstellungen im Fenster (ausgegraut)
const SETTINGS_OFF = ["Slider_Total", "Slider_Bright", "Slider_Texture", "Slider_Tree", "Slider_Grass", "Slider_Cloud",
	"Slider_Terrain", "Slider_RenderFocus", "Slider_Water", "Slider_Sample", "Combo_Res", "Combo_Full", "Lst_Res",
	"Chk_FullGlow", "Chk_Mipmap", "Chk_Shake", "Rdo_AdvancedWaterOpen", "Rdo_AdvancedWaterClose",
	"Rdo_1", "Rdo_2"]
const SETTINGS_SLIDERS = {"Slider_Music": "music_vol", "Slider_Ambience": "sound_vol", "Slider_Environment": "env_vol",
	"Slider_Range": "sight", "Slider_Shadow": "shadow"} # Sichtweite 0 - 4 (TotalLevels 4; P5-B), Schatten 0 - 4 (Licht-Fahrplan L4)
const RENDERERS = ["vulkan", "opengl"] # Einträge im Auswahlfeld der Grafik-Schnittstelle
const MIDMAP = "midmap" # Win_MidMap (M, Datei <Skin>midmap.xml): Gebietskarte (Bug-Fahrplan B31a)
# noch nicht umgesetzt: eigene Markierungen (ausgegraut; DEFAULT_Txt_Name nähme sonst beim Öffnen den Tastaturfokus)
const MIDMAP_OFF = ["Btn_Edit", "Btn_Delete", "Btn_DeleteAll", "Btn_AutoMove", "List_Choose", "Lab_Mark"]
const MIDMAP_HIDE = ["Btn_KingdomBattle", "Edt_HelpButton", "Txt_HelpButton", "Img_ArrowButton", "Img_Help_1", "Img_Help_2", "Gfx_A",
	"Lab_Help", "Chk_FindMapMark", "Btn_Mark", "DEFAULT_Txt_Name", "Lab_Explain"]
const MIDMAP_NPC_LINES = 10 # Zeilen in Win_MidMap_Npc_Content
const MIDMAP_REGION_SKIP = ["s0", "s30"] # Weltkarten-Gebiete ohne Klick: Niemandsland (PvP, Realm 2; Wunsch des Spielers: erst
# später) und Frostwindtal (Schlachtfeld, kein Teleporter dorthin)
const MIDMAP_REGION_LINE = Color(1, 1, 1, 1) # Umriss des Gebiets unter der Maus (weiß, wie RenderArea im Original)
const MIDMAP_REGION_GLOW = Color(1, 1, 1, 0.3)
const MIDMAP_HOST = "InGame\\MiniMapMark\\Host.tga" # eigene Figur auf der Gebietskarte (MAPMARK_HOST, gedreht nach dem Blick)
const TRANSFER = "map_transfer" # Win_Map_Transfer (<Skin>map_transfer.xml): Teleportstein (Bug-Fahrplan B31b)
# Win_Zone (<Skin>Zone.xml, Liste: mittig, y 110): Name des Gebiets beim Betreten (CDlgZone::ShowDialog, Video-Fahrplan V10),
# 5 s lang, dann weg (im Original-Video ohne Ausblenden). Txt_Faction (Königreich der Domäne) und Img_Back / Txt_Kingdom
# (Stern-Gebiete der Königreichskriege) bleiben leer: beides gibt es hier nicht. Fängt keine Maus.
const ZONE = "Zone"
const ZONE_TIME = 5.0 # s (m_dwLeftTime 5000)
const TRANSFER_WORLD = "worldmaps\\worldmap_t.dds" # Weltkarte; screen_x / screen_y der Ziele sind Pixel dieses Bildes
# dieselbe Weltkarte ohne die rote Zerstörung der Sturmlegion (PWE-Manager Export/client_worldmap.gd, je Sprache); fehlt sie,
# gilt die Weltkarte der Spieldaten
const TRANSFER_WORLD_RESTORED = "res://ECM_Import/ui/worldmap/worldmap_%s.res"
# Weltkarte der Gebietskarte wie CDlgMidMap: worldmaps\worldmap.dds (1024, 32 Pixel Rand mehr als worldmap_t; dazu gehören
# die Umrisse aus data\domain.dat), ohne Zerstörung aus client_worldmap.gd (fehlt sie, gilt worldmap.dds)
const MIDMAP_WORLD = "worldmaps\\worldmap.dds"
const MIDMAP_WORLD_RESTORED = "res://ECM_Import/ui/worldmap/worldmap_%s_1024.res"
# Marken nach npc_transmit_location 0 / 1 / 2 wie im Original (grün / blau / rot; die Legende des Fensters nennt Grün "Lager",
# Blau "Dorf", Rot "Stadt"); dazu der eigene Teleporter
const TRANSFER_MARKS = ["InGame\\MiniMapMark\\transfer_normal.tga", "InGame\\MiniMapMark\\transfer_camp.tga",
	"InGame\\MiniMapMark\\transfer_city.tga"]
const TRANSFER_HOST = "InGame\\MiniMapMark\\transfer_host.tga"
const TRANSFER_HIT = 7.0 # Pixel um die Marke, die Maus und Klick treffen
const TRANSFER_GREY = Color8(128, 128, 128) # Ziel, das die Figur (noch) nicht nehmen kann
const TRANSFER_RED = Color8(255, 0, 0) # Stufe / Geld reichen nicht (Ortsinfo unten)
const TRANSFER_BUTTONS = 19 # Btn_1 .. Btn_19: Kristalltransport, dann die Unterstadt-Ziele (gibt es noch nicht)
const TRANSFER_DOT_SELF = "dotline.tga" # Punktlinie Ziel unter der Maus -> eigener Teleporter (SELF_DOT_SPRITE_PATH)
const TRANSFER_DOT = "InGame\\MiniMapMark\\AutoMove.tga" # Punktlinie zu den Zielen des Ziels (DOT_SPRITE_PATH)
const TRANSFER_DOT_STEP = 6.0 # Abstand der Punkte (DOT_INTERVAL, entlang der längeren Achse)
const TRANSFER_HINT = Color(1, 1, 1, 0.5) # Ziele des Ziels (CDlgMapTransfer::RenderHintEffect: Alpha 128)
const TRADE_ONLY = 1 # trade_type: nur während des Karawanenhandels (den gibt es noch nicht)
const MIDMAP_MONSTER_LINES = 7 # Zeilen in Win_MidMap_Monster_Content
const QUEST_OPTION = "QuestOption" # Win_QuestOption: Rechtsklick auf eine Quest im Quest-Fenster (CDlgQuestOption)
const QUEST_MINION_OPTION = "QuestMinionOption" # Win_QuestMinionOption: Rechtsklick in der Verfolgung (CDlgQuestMinionOption)
const STF_ABANDON_ASK = 236 # gameui.stf "Wollt Ihr den ausgewählten Quest wirklich aufgeben?" (Game_AbortTask)
const INVENTORY = "Inventory"
const DESTROY = "Destroy" # Win_Destroy: Zerstören mit Schlüsselwort (CDlgDestroyItemConfirm)
const DESTROY_ASK_QUALITY = [4, 5, 6, 7, 9] # diese Qualitäten fragen mit Schlüsselwort (CDlgDragDrop)
const STF_DESTROY_ASK = 987 # gameui.stf "Wirklich %s zerstören?"
const STF_CANT_DESTROY = 988
const CHARACTER = "Character"
const CHARACTER_DETAIL = "CharacterDetail" # Win_CharacterDetail: zweite Seite (Meisterschaft / Widerstand)
const CHAR_DETAIL_HIDE = ["Btn_Holy_Stone", "Btn_Magic_Stone", "Txt_Help_1", "Btn_Increase", "Txt_Help_JingTong"] # Steigern (fehlt)
const RES_RED = Color(1, 0, 0) # negative Widerstände (UpdateInfoEx)
const PROGRESS = "Progress"
const REVIVE = "Message4"
const SKILLS = "Skill" # Win_Skill (K): Reiter Klasse / Rasse / Beruf, Liste Sub_Skill (Win_Skill_View)
const BASE_SKILLS = "BaseSkill" # Win_BaseSkill: Reiter Grundlagen (Grundaktionen)
const TALENT_HINT = "Talent00" # Win_Talent00: "Talente verfügbar ab Lv20" (auch für die Seele)
const TALENT_LEVEL = 20 # Talentbaum ab dieser Stufe
const SOUL_LEVEL = 60 # Seelenkraft ab dieser Stufe
const VIEW_ROW = 80.0 # px je Reihe der Liste (3 Plätze)
const TAB_ORDER = ["basic", "class", "race", "jobs", "talent", "soul"]
const TAB_RADIOS = {"basic": "Rdo_Produce", "race": "Rdo_Race", "jobs": "Rdo_SkillScience", "talent": "Rdo_Tree",
	"soul": "Rdo_Belief"} # Klasse: Rdo_MainInitiative (Win_Skill, Talentbaum) bzw. Rdo_Initiative (Win_BaseSkill)
const TAB_X = [19, 92, 165, 238, 311, 384]
const TAB_W = 72 # breiter als im Original (62): "Grundlagen" passt sonst nicht
const SKILL_LV_COLOR = Color(0.33, 0.62, 1.0) # Stufe einer gelernten Fertigkeit (wie im Spiel blau)
const SKILL_NEED_COLOR = Color(1.0, 0.3, 0.3) # benötigte Stufe einer noch nicht gelernten
# Talentbaum je Rasse_Klasse (Win_TalentNN_New: Titel "Human Warrior" ...)
const TALENT_TREES = {"1_1": 1, "2_1": 2, "4_2": 3, "1_3": 4, "5_3": 5, "3_4": 6, "5_7": 7, "2_8": 8, "1_5": 9,
	"5_5": 10, "1_6": 11, "2_6": 12, "6_6": 13, "6_3": 14, "5_9": 15, "6_9": 16}
# Grundaktionen (Win_BaseSkill Cmd_NN): Name, Symbole in iconlist_action (Normalangriff je Klasse)
const BASIC_ACTIONS = [["attack", ["普通攻击_%d", "普通攻击_1"]], ["walk", ["走跑转换"]], ["assist", ["协助攻击"]],
	["pickup", ["拾取"]], ["invite", ["邀请加入"]], ["leave", ["脱离队伍"]], ["trade", ["交易命令"]], ["stall", ["摆摊卖"]],
	["interrupt", ["中断施法"]]]
# Befehl der Grundaktion (CECShortcut CMD_*): auf den Schnellleisten als ID -(Befehl + 1) (server/skills.gd COMMANDS)
const ACTION_CMD = {"walk": 0, "assist": 1, "attack": 2, "pickup": 3, "interrupt": 4, "invite": 5, "leave": 6, "trade": 7,
	"stall": 8}
const NEW_SKILLS = "Skill_LearnNew" # Win_NewSKill
const SKILL_SLOTS = 15
const NEW_SLOTS = 16
# Leiste 0 unten, 1 rechts; 2 / 3 über Leiste 0 und 4 / 5 links von Leiste 1 öffnet der Pfeil Btn_QBVExtra der Leiste
# (CDlgQuickBar0 / 1::OnCommand_extra: zu -> eine -> beide -> zu), sie folgen ihr (OnTick / OnEventMouseMove_XpImg)
const BAR_DIALOGS = ["QuickBar0", "QuickBar1", "QuickBar2", "QuickBar3", "QuickBar4", "QuickBar5"]
const BAR_SLOTS = 10
const BAR_EXTRA = {"QuickBar0": ["QuickBar2", "QuickBar3"], "QuickBar1": ["QuickBar4", "QuickBar5"]}
const BUFF = "Buff" # Win_Buff
const BUFF_SLOTS = 40 # Img_Buff0 - 39 (CDlgBuff BUFF_COUNT)
const BUFF_PER_LINE = 10
const TARGET_BUFF_SLOTS = 8 # st_1..8 / debuff_1..8 (CDLGTARGET_ST_MAX)
const LONG_BUFF_MINUTES = 30 # Stärkungen ab dieser Gesamtdauer zählen in Img_Buff0
const BUFF_RED_SECONDS = 30 # Restzeit darunter rot
const BUFF_REFRESH = 0.25 # s
const BUFF_TYPE_BUFF = 0 # SKILL_BUFF_TYPE_* (angelica_buffs.gd)
const BUFF_TYPE_DEBUFF = 1
const BUFF_TYPE_BUFF_NO_TIME = 3
const BUFF_TYPE_DEBUFF_NO_TIME = 4
# Shylias Markt (Win_LvupAward, Geschenk-Knopf Btn_Gift_Lua in WinMain3, Z5): Einträge aus GameUI.Var.LvupItemAward
# (script\interfaces\gameui.lua, Texte aus designer_string.lua); jeder Eintrag ist eine Fenster-Quest (taskid: Tausch
# gegen Prüfungs-Essenzen bzw. Geschenk), der Knopf nimmt sie an (GameApi.AcceptTask); Knopf-Text nach Quest-Zustand
# (2 annehmbar, 4 erledigt, sonst gesperrt) wie lvup_award.lua Tick
const LVUP = "lvup_award"
const LVUP_SLOTS = 12
const LVUP_TABS = [2, 3, 4, 5, 8] # Unterreiter Rdo_1_N = Rdo_1.Table_N (1, 6, 7 blendet das Original aus)
const LVUP_OPEN_TAB = 8 # der Geschenk-Knopf öffnet "Erhalten" (winmain3.lua OnBtnGift)
const LVUP_FREE_TAB = 3 # "Gratis EXP": dazu die eigenen Gratis-Gegenstände (custom_items.gd free)
const CustomItems = preload("../common/custom_items.gd")
const LVUP_ITEMS = ["Name_", "Img_icon_", "Price_", "Level_", "Other_", "Btn_", "Warning_", "Img_Iconback_", "Edt_Back_",
	"Edt_Name_", "Lab_", "Txt_", "Edt_Title_", "Edt_Level_", "Edt_Other_", "Edt_Warning_", "Edt_Price_"] # ohne Img_ (aus)
const ESSENCE = 36667 # Prüfungs-Essenz (Txt_Order des Originals fehlt in dieser XML: Anzahl in "Warning")
const BAG_SLOTS = 48 # Item_00 - 47
const EQUIP_SLOTS = 29 # Equip_00 - 28
const STF_CLASS = 101 # + Klasse, Texttabelle loginui (gameui hat dort nur Chinesisch)
const SLOT_LOCKED = Color(0, 0, 0, 0.55)
const LINK_COLOR = "#00ff00" # Koordinaten-Links (enumEICoord) grün unterstrichen
const TRACE_TITLE_HEX = "#ffdb59" # Quest-Titel in der Verfolgung
const NPC_GIVE_TASK = 0x80000006
const NPC_COMPLETE_TASK = 0x80000007
const TALK_RETURN = 0x80000011
const TALK_EXIT = 0x80000012
const TALK_GIVEUP_TASK = 0x80000015
const STF_END_TALK = 503 # "Gespräch beenden" (CDlgNPC::PopupNPCDialog)
const NPC_GREY = Color8(128, 128, 128) # Quest-Eintrag im NPC-Fenster: sichtbar, aber nicht annehmbar (CDlgNPC)
const INFO_COLOR = "ffff00"
const BOOK_TITLE = Color(0.45, 0.2, 0.0) # Quest-Buch: dunkle Schrift auf Pergament
const BOOK_COLORS = {"title": "6e2f00", "part": "2a1a0a", "goal": "1d5c1d", "award": "6e2f00", "link": "#0a8f0a"} # Pergament
const TRACE_MAX = 25
const HIDE_RE = "(?i)(help|arrow|^gfx|^img_gfx|_gfx|(_shen|_mo)$|^skillnew_|promotion|^img_pk_|^txt_pk_|^img_icon_\\d|facebook|weibo|rune|pvpsoul|^txt_lowhp|^edt_expredeem|^txt_gua$|^pic_prof\\w*_(dark|light)$)"
const HIDE = {
	"CharHead": ["Btn_Add", "Img_TalentAdd", "Img_Combat_Fight", "Img_Combat_Rest", "Btn_Exp", "Img_Monster",
		"Chk_Optimize", "Img_Server", "Img_Server_1", "Btn_VIP", "Pic_Prof0_Dark", "Pic_Prof0_Light", "Pro_Soul_1",
		"Pro_Soul_2", "Pro_Soul_3", "Pro_Soul_4", "Pro_Soul_5", "Pro_Soul_6", "Txt_LowHP2", "Btn_HuoDong"],
	"TargetMonster": ["Img_MonsterLevel4", "Img_MonsterPetType1", "Img_MonsterPetType2", "Img_MonsterPetType3",
		"Edt_EggHelp", "Txt_EggHelp", "Txt_EggHelp2", "Txt_EggHelp3", "Edt_EggArrow", "Img_MonsterTrueLevel"],
	"TargetNPC": ["Img_MonsterLevel4"],
	"TargetPlayer": ["Prg_Stun", "Img_Belief", "Img_VIP", "Btn_GuildBattle"],
	"QuickBar0": ["Img_Godback", "Img_God", "Pro_Exp2", "Pro_Exp3", "Img_Exppass"],
	"MiniMap": ["Dlg_Back_TaiWan", "Edt_HideModelBack", "Btn_Radio", "Btn_Lua", "Btn_New", "Btn_Back", "Img_Mail",
		"Btn_Ranking", "Btn_Daily"],
	"WinMain3": ["Edt_GainPoint", "Img_GainPointMouse", "Txt_TimeTable", "Txt_GuildContent", "Edt_GuildFrame",
		"Txt_GainEquip2", "Edt_GainEquip", "Txt_GainEquip1", "Txt_GainPoint1", "Txt_GainPoint2",
		"Img_GainEquipMouse", "Txt_Team", "Txt_Skill", "Btn_Team_2", "Btn_Pet_Work"],
	"Buff": ["Img_Korea_Logo_1", "Img_Korea_Logo_2", "Img_Captivation"], # Korea-Hinweis, Jugendschutz (TickWallow aus)
	"QuestMinion": ["Img_Alpha", "Img_Alpha1"], # Hintergrund mit einstellbarer Deckkraft (iTaskAlphaOption 0)
	"WinMain4": ["Img_AstrologyReverse", "Img_Combat_as01", "Img_Combat_as02", "Img_Combat_as03", "Img_Combat_as04"],
	"Quest": ["Btn_SearchQuest", "Btn_Focus", "Txt_AutoHelp3", "Txt_AutoHelp2", "Btn_Delete", "Chk_Tree",
		"Chk_FocusAll", "Btn_FindTask", "Btn_FindTask_1", "Lab_Guid", "Img_Guid"],
	"Inventory": ["Rdo_BusinessItem", "Btn_Booth", "Btn_Arrange", "Btn_Seperate",
		"Lab_Expand", "Scl_Item", "Img_FrameRealMoney", "Txt_RealMoney",
		"Img_FrameBindMoney_Back", "Edt_Back", "Txt_GainSth", "Img_Packfull", "Edt_PackFull", "Txt_PackFull", "Btn_Setting",
		"Btn_Lock", "Btn_Lua", "Btn_Storage", "Btn_QShopPack", "Img_FrameRealMoney_Bound", "Txt_RealMoney_Bound",
		"Rdo_Type1", "Rdo_Type2", "Rdo_Type3", "Rdo_Type4", "Rdo_Type5", "Rdo_Type6", "Rdo_Type7", "Rdo_Type8", "Line"],
	"Character": ["Img_Plate_Back", "Img_Soul_Back", "Equip_Plate_Back", "Equip_XP_Back", "Equip_Soul_Back_1",
		"Equip_Soul_Back_2", "Img_WereWolf_female", "Img_WereWolf_male", "Img_Titan", "Img_atomy_male",
		"Img_atomy_female", "Btn_LeftTurn", "Btn_RightTurn", "Rdo_03", "Rdo_04", "Rdo_05", "Rdo_Detail", "Rdo_FashDress",
		"Rdo_Equip", "Rdo_Achieve", "Chk_HideHead", "Chk_HideHand", "Rdo_Equip_Fashion_1",
		"Rdo_Equip_Fashion_2", "Img_Star", "Txt_constellation", "Img_PK", "Txt_PK", "Btn_Ranklist", "Prgs_Vitality",
		"Prgs_Vigour", "Txt_Vigour", "Txt_Vitality", "Lab_Vigour", "Lab_Vitality", "Edt_VitalityBack", "Txt_Title",
		"Btn_Exp", "Btn_Achievement", "Btn_Credit", "Btn_PVP", "Btn_Marry", "Btn_Stone", "Btn_GOD", "Btn_Belial",
		"Lab_Belief_God", "Lab_Belief_Mo", "Lab_Belief_Value", "Txt_Belief_God", "Txt_Belief_Mo", "Txt_Belief_Value",
		"Edt_Belief_God", "Edt_Belief_Mo", "Edt_Belief_Value", "Prs_Belief_Value", "Lab_Energy", "Edt_EnergyBack",
		"Prgs_Energy", "Lab_FlyTime", "Txt_Energy", "Prgs_FlyTimeBack", "Edt_FlyTimeBack", "Txt_FlyTimeBack", "Img_Fly",
		"Txt_Fly", "Edt_VigourBack", "Lab_Hint_1", "Lab_Hint_2", "Btn_Vitality", "Btn_Vigour", "Btn_Equip_Soul_1",
		"Btn_Equip_Soul_2", "Btn_XP_Equip", "Rdo_Equip_Fashion_3", "Btn_ChangeEquip", "Rdo_Pet", "Rdo_Other", "Rdo_Kingdom",
		"Img_Prof_Dark", "Img_Prof_Light", "Equip_28"],
	"BaseSkill": ["Rdo_Transfer"],
	"Skill": ["Rdo_Transfer", "Rdo_SkillEdit"],
	LVUP: ["Rdo_2", "Rdo_3", "Rdo_4", "Rdo_5", "Rdo_6", "Rdo_7", "Rdo_8", "Rdo_1_1", "Rdo_1_7", "Btn_LvupAward_TaskCount",
		"Txt_MainTaskNum"],
	"Message4": ["Btn_Accept", "Btn_Revive", "Btn_ReLive", "Txt_Time", "Prgs_Time", "Txt_Time_Storm", "Btn_Back"],
	"Quit": ["Lab_Dai_Exp", "Txt_Dai_Exp", "Img_1", "Img_2", "Img_3", "Lab_ShengYu_Exp", "Txt_ShengYu_Exp",
		"Lab_Total_Exp", "Txt_Total_Exp", "Lab_Info_1", "Lab_Info_2", "Edt_Back", "Prgs_Total", "Prgs_Dai",
		"Prgs_ShengYu", "Lab_Info", "Btn_BBS", "Title2", "Txt_Exp_Max", "DEFAULT_Exp", "Lab_1", "Slider_Exp",
		"Lab_Zero", "Txt_Number", "Txt_BindMoney0", "Txt_BindMoney1", "Txt_BindMoney2", "Txt_BindMoney3",
		"Img_FrameMoney_Back", "Img_FrameBindMoney", "Lab_Hotkey", "Lab_ExpRedeem", "Btn_Redeem", "Chk_Exchange",
		"Sub_Content", "Btn_Confirm", "Sub_Content2", "Img_Line", "Lab_BindMoney", "Title_Login"],
}
# Menü-Knöpfe der Leisten ohne Funktion (Win_Main3: DlgWinTop)
const MENU_BUTTONS = ["Btn_Team", "Btn_Friend", "Btn_Qshop", "Btn_SubProf", "Btn_Pet", "Btn_Guild",
	"Btn_Daily"]
const RADAR_DIAMETER = 512.0 # m bei MapZoom 1 (DlgMiniMap DEFAULT_RADAR_DIAMETER)
const MAP_ZOOM = 0.5 # Voreinstellung uils.fMapZoom
const MARKS = {"npc": "InGame\\MiniMapMark\\NPC.tga", "monster": "InGame\\MiniMapMark\\Monster.tga",
	"player": "InGame\\MiniMapMark\\TeamMate.tga", "target": "InGame\\MiniMapMark\\Target.tga",
	"route": "InGame\\MiniMapMark\\AutoMove.tga"}
const CHAT_LINES = 200
# Chat-Kanäle wie GP_CHAT_* (CChatChannelColor in DlgChat.cpp; GUI-Fahrplan G8)
enum {CH_LOCAL, CH_FARCRY, CH_TEAM, CH_FACTION, CH_WHISPER, CH_DAMAGE, CH_UNDERCITY, CH_TASK, CH_SYSTEM, CH_BROADCAST, CH_MISC,
	CH_FAMILY, CH_BATTLE, CH_RAID}
# Reiter Btn_Set1 - 6 von Win_ChatInfo = USERCHANNEL_NORMAL .. _WORLD (EC_Configs DefaultUserSettings bChannel mit den Nachträgen:
# Normal auch TASK, Kampf ohne SYSTEM), Win_ChatInfo2 oben = USERCHANNEL_CUSTOMIZE (Rufen, Systemmeldungen, Ankündigungen)
const CHAT_TABS = [[CH_LOCAL, CH_TEAM, CH_FACTION, CH_WHISPER, CH_UNDERCITY, CH_TASK, CH_FAMILY, CH_BATTLE, CH_RAID],
	[CH_TEAM, CH_UNDERCITY, CH_RAID], [CH_FACTION, CH_FAMILY], [CH_WHISPER], [CH_LOCAL, CH_TEAM, CH_DAMAGE, CH_BATTLE, CH_RAID],
	[CH_TASK, CH_MISC]]
const CHAT_TOP = [CH_FARCRY, CH_UNDERCITY, CH_SYSTEM, CH_BROADCAST, CH_MISC]
# Farben der Kanäle (CChatChannelColor::s_strColor) für Rufen und PN; Sagen bleibt Name gelb / Text weiß wie bisher
const CHANNEL_COLOR = {CH_FARCRY: "00ffff", CH_WHISPER: "ff7fff", CH_TEAM: "ffaf14", CH_FACTION: "64ff82"}
# Auswahl der Eingabe (Txt_Speakway, CDlgChat: gameui.stf 441 - 446 Normal, Gruppe, PN, Gilde, Legion, Welt) -> Kanal
const SPEAK_WAYS = [CH_LOCAL, CH_TEAM, CH_WHISPER, CH_FACTION, -1, CH_FARCRY]
# Größe ziehen (Img_ZoomIn, CDlgChat::OnEventMouseMove_Img_ZoomIn): Breite 326 - 800, Höhe ab 100, bis Fenster - anderes - 50
const CHAT_MIN = Vector2(326, 100)
const CHAT_MAX_W = 800.0
const CHAT_GAP = 50.0
const CHAT_NAME_COLOR = "ffde5a"
const CHAT_TEXT_COLOR = "ffffff"
const SYSTEM_COLOR = "ff6a6a"
const NAME_COLOR = Color(1, 1, 1)
const TEXTS = {
	"Deu": {"skill_learned": "Gelernt: %s Stufe %d", "skills_title": "Fertigkeiten", "tab_basic": "Grundlagen", "tab_class": "Klasse", "tab_race": "Rasse",
		"tab_jobs": "Beruf", "tab_talent": "Talent", "tab_soul": "Seele", "skill_lv": "Lv%d", "skill_from": "Lv%d", "skill_quest": "Quest", "skill_tome": "Buch",
		"skill_tome_hint": "^ffcb4aNur aus dem Fertigkeitsbuch (EXP-Schriftrolle) ab Stufe %d.",
		"kind_1": "Angriff", "kind_2": "Stärkung", "kind_3": "Fluch", "kind_passive": "Passiv", "kind_switch": "Schalter",
		"learn_next": "^ffcb4aStufe %d lernen", "learn_need": "Benötigt Stufe %d", "learn_cost": "Seelenmünzen: %s", "learn_gold": "^ffcb4a(Nicht genug Seelenmünzen, Goldmünzen können den Rest decken.)",
		"learn_poor": "^ff6a6a(Nicht genug Seelen- und Goldmünzen.)", "learn_ask": "Nicht genug Seelenmünzen. Die fehlenden %s mit Goldmünzen ausgleichen?",
		"money_gsc": "%d Gold %d Silber %d Kupfer", "money_sc": "%d Silber %d Kupfer", "money_c": "%d Kupfer",
		"talent_hint": "Talente verfügbar ab Lv%d", "soul_hint": "Seelenkraft verfügbar ab Lv%d",
		"basic_attack": "Normaler Angriff", "basic_walk": "Gehen / Laufen", "basic_assist": "Unterstützen",
		"basic_pickup": "Aufheben", "basic_invite": "Einladen", "basic_leave": "Gruppe verlassen", "basic_trade": "Handeln",
		"basic_stall": "Verkaufsstand", "basic_interrupt": "Zaubern abbrechen",
		"skill_level": "Stufe %d", "not_yet": "Noch nicht verfügbar.", "map_not_here": "Das Gebiet %s ist in diesem Client noch nicht umgewandelt (Leiste ECM-GFX-MAP bzw. EXPORT).", "renderer": "Grafik:", "resmon": "Ressourcenmonitor", "fps_limit": "FPS-Limit", "off": "Aus", "ui_scale": "Oberflächengröße", "equipped": "Aktuell angelegt:", "whisper_to": "An %s", "whisper_from": "%s flüstert", "no_team": "Ihr seid in keiner Gruppe.", "no_guild": "Ihr seid in keiner Gilde.", "whisper_who": "An wen? PN mit /Name Text.", "restart_ask": "Die Grafik-Schnittstelle wechselt beim nächsten Start. Jetzt neu starten?", "self": "Ihr", "end_talk": "Gespräch beenden", "talk_to": "Sprecht mit %s", "return_to": "Zurück zu %s",
		"quest_new": "Neue Quest: %s", "quest_done": "Quest erfüllt: %s", "quest_failed": "Quest gescheitert: %s", "abandon_ask": "Wollt Ihr den ausgewählten Quest wirklich aufgeben?",
		"gain_exp": "Ihr erhaltet %d EXP.", "gain_item": "Ihr erhaltet: %s x%d", "gain_gold": "Goldmünzen erhalten: %s.", "gain_bind": "Seelenmünzen erhalten: %s.",
		"level_up": "Ihr habt Stufe %d erreicht!", "done_mark": "(erfüllt)", "quests_title": "Quests",
		"desc": "Beschreibung:", "goal": "Ziel: %s", "award": "Belohnung: %s", "money": "Goldmünzen: %s", "bind": "Seelenmünzen: %s",
		"route_start": "Autoroute zu %s (%d m).", "route_failed": "Kein Weg gefunden (%s).",
		"route_stuck": "Autoroute abgebrochen: hier geht es nicht weiter.", "route_far": "%s ist in einem anderen Gebiet.", "level_low": "Erreiche Level %d, um diese Karte zu betreten.", "travel_start": "Autoroute nach %s über %d Teleport(e).",
		"route_unknown": "Der Ort von %s ist unbekannt.", "map_point": "Kartenpunkt",
		"slots": ["Waffe", "Handgelenk", "Schultern", "Körper", "Taille", "Beine", "Kopf", "Füße", "Hals", "Hilfswaffe",
			"Ring", "Ring"], "item_dmg": "Angriff: %d - %d", "item_def": "Verteidigung: %d", "item_hp": "Leben: +%d",
		"item_mp": "Mana: +%d", "item_hit": "Treffer: +%d", "item_range": "Reichweite: %.1f m", "item_lv": "Benötigt Stufe %d",
		"item_prof": "Klasse: %s", "item_gender": "Geschlecht: %s", "genders": ["männlich", "weiblich"],
		"item_race": "Eure Rasse kann das nicht tragen", "item_pile": "Anzahl: %d / %d", "item_price": "Verkaufswert: %d",
		"gather": "Sammeln", "use": "Benutzen", "dest_dist": " (ca. %d m)", "gather_none": "Nichts gefunden.", "prof_level": "%s  Stufe %d", "bag_full_quest": "Euer Inventar ist voll.",
		"races": ["", "Mensch", "Elf", "Zwerg", "Steinmensch", "Kindred", "Werwolf"], "miss": "Verfehlt",
		"skill_stopped": "Fertigkeit unterbrochen.", "immune": "Immun", "absorb": "Absorbiert", "buff_time": ["%d h", "%d m", "%d s"], "buff_left": "Restzeit: %s",
		"cant_destroy": "Dieser Gegenstand kann nicht zerstört werden."},
	"Eng": {"skill_learned": "Learned: %s level %d", "skills_title": "Skills", "tab_basic": "Basic", "tab_class": "Class", "tab_race": "Race",
		"tab_jobs": "Jobs", "tab_talent": "Talent", "tab_soul": "Soul", "skill_lv": "Lv%d", "skill_from": "Lv%d", "skill_quest": "Quest", "skill_tome": "Book",
		"skill_tome_hint": "^ffcb4aOnly from the skill book (EXP scroll), level %d and up.",
		"kind_1": "Attack", "kind_2": "Blessing", "kind_3": "Curse", "kind_passive": "Passive", "kind_switch": "Toggle",
		"learn_next": "^ffcb4aLearn level %d", "learn_need": "Requires level %d", "learn_cost": "Soul Coins: %s", "learn_gold": "^ffcb4a(Not enough Soul Coins, Gold Coins can cover the rest.)",
		"learn_poor": "^ff6a6a(Not enough Soul Coins and Gold Coins.)", "learn_ask": "Not enough Soul Coins. Pay the missing %s with Gold Coins?",
		"money_gsc": "%d gold %d silver %d copper", "money_sc": "%d silver %d copper", "money_c": "%d copper",
		"talent_hint": "Talents available from Lv%d", "soul_hint": "Soul Power available from Lv%d",
		"basic_attack": "Normal attack", "basic_walk": "Walk / Run", "basic_assist": "Assist",
		"basic_pickup": "Pick up", "basic_invite": "Invite", "basic_leave": "Leave group", "basic_trade": "Trade",
		"basic_stall": "Stall", "basic_interrupt": "Interrupt casting",
		"skill_level": "Level %d", "not_yet": "Not available yet.", "map_not_here": "Region %s has not been converted for this client yet (ECM-GFX-MAP or EXPORT dock).", "renderer": "Graphics:", "resmon": "Resource monitor", "fps_limit": "FPS limit", "off": "Off", "ui_scale": "Interface size", "equipped": "Currently equipped:", "whisper_to": "To %s", "whisper_from": "%s whispers", "no_team": "You are not in a party.", "no_guild": "You are not in a guild.", "whisper_who": "To whom? Whisper with /Name text.", "restart_ask": "The graphics API changes on the next start. Restart now?", "self": "You", "end_talk": "End conversation", "talk_to": "Talk to %s", "return_to": "Return to %s",
		"quest_new": "New quest: %s", "quest_done": "Quest completed: %s", "quest_failed": "Quest failed: %s", "abandon_ask": "Do you really want to abandon the selected quest?",
		"gain_exp": "You receive %d EXP.", "gain_item": "You receive: %s x%d", "gain_gold": "Gold Coins received: %s.", "gain_bind": "Soul Coins received: %s.",
		"level_up": "You have reached level %d!", "done_mark": "(done)", "quests_title": "Quests",
		"desc": "Description:", "goal": "Goal: %s", "award": "Reward: %s", "money": "Gold Coins: %s", "bind": "Soul Coins: %s",
		"route_start": "Auto route to %s (%d m).", "route_failed": "No path found (%s).",
		"route_stuck": "Auto route stopped: cannot get through here.", "route_far": "%s is in another area.", "level_low": "Reach level %d to enter this map.", "travel_start": "Auto route to %s via %d teleport(s).",
		"route_unknown": "The location of %s is unknown.", "map_point": "map point",
		"slots": ["Weapon", "Wrist", "Shoulders", "Body", "Waist", "Legs", "Head", "Feet", "Neck", "Off-hand", "Ring",
			"Ring"], "item_dmg": "Attack: %d - %d", "item_def": "Defense: %d", "item_hp": "Health: +%d", "item_mp": "Mana: +%d",
		"item_hit": "Accuracy: +%d", "item_range": "Range: %.1f m", "item_lv": "Requires level %d", "item_prof": "Class: %s",
		"item_gender": "Gender: %s", "genders": ["male", "female"], "item_race": "Your race cannot wear this",
		"item_pile": "Count: %d / %d", "item_price": "Sell value: %d", "gather": "Gathering", "use": "Using", "dest_dist": " (approx. %d m)", "gather_none": "Nothing found.",
		"prof_level": "%s  Level %d", "bag_full_quest": "Your inventory is full.",
		"races": ["", "Human", "Elf", "Dwarf", "Stoneman", "Kindred", "Lycan"], "miss": "Miss",
		"skill_stopped": "Skill interrupted.", "immune": "Immune", "absorb": "Absorbed", "buff_time": ["%d h", "%d m", "%d s"], "buff_left": "Time left: %s",
		"cant_destroy": "This item cannot be destroyed."},
	"Franz": {"skill_learned": "Appris : %s niveau %d", "skills_title": "Compétences", "tab_basic": "Base", "tab_class": "Classe", "tab_race": "Race",
		"tab_jobs": "Métier", "tab_talent": "Talent", "tab_soul": "Âme", "skill_lv": "Niv%d", "skill_from": "Niv%d", "skill_quest": "Quête", "skill_tome": "Livre",
		"skill_tome_hint": "^ffcb4aUniquement par le livre de compétence (parchemin d'EXP), à partir du niveau %d.",
		"kind_1": "Attaque", "kind_2": "Bénédiction", "kind_3": "Malédiction", "kind_passive": "Passive", "kind_switch": "Bascule",
		"learn_next": "^ffcb4aApprendre le niveau %d", "learn_need": "Niveau requis : %d", "learn_cost": "Écus psy : %s", "learn_gold": "^ffcb4a(Écus psy insuffisants, les écus d'or peuvent payer le reste.)",
		"learn_poor": "^ff6a6a(Pas assez d'écus psy ni d'écus d'or.)", "learn_ask": "Écus psy insuffisants. Payer les %s manquants avec des écus d'or ?",
		"money_gsc": "%d or %d argent %d cuivre", "money_sc": "%d argent %d cuivre", "money_c": "%d cuivre",
		"talent_hint": "Talents disponibles dès le niv %d", "soul_hint": "Puissance de l'âme disponible dès le niv %d",
		"basic_attack": "Attaque normale", "basic_walk": "Marcher / Courir", "basic_assist": "Assister",
		"basic_pickup": "Ramasser", "basic_invite": "Inviter", "basic_leave": "Quitter le groupe", "basic_trade": "Échanger",
		"basic_stall": "Échoppe", "basic_interrupt": "Interrompre le sort",
		"skill_level": "Niveau %d", "not_yet": "Pas encore disponible.", "map_not_here": "La région %s n'est pas encore convertie pour ce client (panneau ECM-GFX-MAP ou EXPORT).", "renderer": "Graphisme :", "resmon": "Moniteur de ressources", "fps_limit": "Limite FPS", "off": "Non", "ui_scale": "Taille de l'interface", "equipped": "Équipement actuel :", "whisper_to": "À %s", "whisper_from": "%s chuchote", "no_team": "Vous n'êtes pas dans un groupe.", "no_guild": "Vous n'êtes pas dans une guilde.", "whisper_who": "À qui ? Chuchotez avec /Nom texte.", "restart_ask": "L'API graphique change au prochain démarrage. Redémarrer maintenant ?", "self": "Vous", "end_talk": "Terminer la conversation",
		"talk_to": "Parlez à %s", "return_to": "Retournez voir %s", "quest_new": "Nouvelle quête : %s", "quest_done": "Quête accomplie : %s",
		"quest_failed": "Quête échouée : %s", "abandon_ask": "Voulez-vous vraiment abandonner la quête sélectionnée ?", "gain_exp": "Vous recevez %d EXP.", "gain_item": "Vous recevez : %s x%d",
		"gain_gold": "Écus d'or reçus : %s.", "gain_bind": "Écus psy reçus : %s.", "level_up": "Vous avez atteint le niveau %d !", "done_mark": "(accomplie)",
		"quests_title": "Quêtes", "desc": "Description :", "goal": "Objectif : %s", "award": "Récompense : %s",
		"money": "Écus d'or : %s", "bind": "Écus psy : %s", "route_start": "Itinéraire automatique vers %s (%d m).",
		"route_failed": "Aucun chemin trouvé (%s).", "route_stuck": "Itinéraire interrompu : passage impossible.",
		"route_far": "%s se trouve dans une autre zone.", "level_low": "Atteignez le niveau %d pour entrer sur cette carte.", "travel_start": "Itinéraire automatique vers %s via %d téléportation(s).", "route_unknown": "La position de %s est inconnue.",
		"map_point": "point de la carte",
		"slots": ["Arme", "Poignets", "Épaules", "Torse", "Taille", "Jambes", "Tête", "Pieds", "Cou", "Main gauche",
			"Bague", "Bague"], "item_dmg": "Attaque : %d - %d", "item_def": "Défense : %d", "item_hp": "PV : +%d",
		"item_mp": "PM : +%d", "item_hit": "Précision : +%d", "item_range": "Portée : %.1f m", "item_lv": "Niveau requis %d",
		"item_prof": "Classe : %s", "item_gender": "Sexe : %s", "genders": ["masculin", "féminin"],
		"item_race": "Votre race ne peut pas porter cet objet", "item_pile": "Nombre : %d / %d",
		"item_price": "Valeur de vente : %d", "gather": "Récolte", "use": "Utilisation", "dest_dist": " (env. %d m)", "gather_none": "Rien trouvé.", "prof_level": "%s  Niveau %d",
		"bag_full_quest": "Votre inventaire est plein.",
		"races": ["", "Humain", "Elfe", "Nain", "Homme de pierre", "Kindred", "Lycan"], "miss": "Raté",
		"skill_stopped": "Compétence interrompue.", "immune": "Immunisé", "absorb": "Absorbé", "buff_time": ["%d h", "%d m", "%d s"], "buff_left": "Temps restant : %s",
		"cant_destroy": "Cet objet ne peut pas être détruit."},
}
const RADAR_SHADER = """
shader_type canvas_item;
uniform sampler2D map_tex : filter_linear, repeat_disable;
uniform sampler2D mask_tex : filter_linear;
uniform vec2 center = vec2(0.5);
uniform vec2 half_size = vec2(0.25);
uniform bool has_map = true;
void fragment() {
	vec2 uv = center + (UV - vec2(0.5)) * 2.0 * half_size;
	vec4 c = vec4(0.05, 0.08, 0.1, 1.0);
	if (has_map && uv.x >= 0.0 && uv.y >= 0.0 && uv.x <= 1.0 && uv.y <= 1.0) {
		c = texture(map_tex, uv);
	}
	COLOR = vec4(c.rgb, texture(mask_tex, UV).a);
}
"""

signal target_requested(id: int)
signal say_requested(text: String, channel: int, to: String)
signal leave_requested
signal quit_requested
signal skin_requested(skin: int)
signal restart_requested(renderer: String) # Einstellungen: andere Grafik-Schnittstelle, jetzt neu starten (B28)
signal sight_changed(level: int) # Einstellungen: Regler Sichtweite bewegt bzw. verworfen (wirkt sofort, P5-B)
signal shadow_changed(level: int) # Einstellungen: Regler Schatten bewegt bzw. verworfen (wirkt sofort, Licht-Fahrplan L4)
signal npc_option(command: int, task: int) # NPC_GIVE_TASK / NPC_COMPLETE_TASK / TALK_GIVEUP_TASK
signal npc_closed
signal npc_service_requested(kind: String, id: int) # Dienst im NPC-Fenster ("transmit" = Teleport-Dienst, B31b)
signal transmit_requested(target: int) # Teleportfenster: Ziel (ID des Ziel-Dienstes) angeklickt und Vorprüfung bestanden
signal travel_requested(map: String, pos: Vector3, label: String) # Weltkarte der Gebietskarte: Teleportstein angeklickt (B31d)
signal quest_abandon_requested(id: int)
signal award_task_requested(id: int) # Shylias Markt: Fenster-Quest annehmen (Z5)
signal free_item_requested(id: int) # Shylias Markt: eigener Gegenstand gratis (custom_items.gd, Trank der Vollendung)
signal route_npc_requested(tid: int) # NPC-Link angeklickt
signal map_route_requested(world: Vector2) # Klick auf die Minimap (x, z)
signal pos_route_requested(goal: Vector3, world_id: int, label: String) # Koordinaten-Link (&pos:...&)
signal target_route_requested(kind: String, id: int, quest: int) # Ziel-Link einer Quest (Z3): "mon" Monster / "item" Gegenstand
signal equip_requested(pos: int) # Taschenplatz anlegen (Ziehen auf einen Ausrüstungsplatz)
signal use_requested(pos: int) # Rechtsklick auf einen Taschenplatz: benutzen bzw. anlegen
signal destroy_requested(pos: int, id: int) # Zerstören bestätigt
signal unequip_requested(slot: int, pos: int) # Ausrüstungsplatz ablegen (pos -1 = erster freier)
signal move_item_requested(from: int, to: int)
signal revive_requested
signal shortcut_requested(bar: int, slot: int, id: int) # Platz einer Schnellleiste belegen (id 0 = leeren)
signal skills_seen_requested(ids: Array) # aus "Neue Fertigkeiten" weggelegt
signal skill_use_requested(id: int) # Taste 1 - 0 oder Klick auf einen Platz einer Schnellleiste
signal skill_learn_requested(id: int) # Plus-Knopf im K-Fenster: nächste Stufe lernen (F8)
signal basic_action_requested(action: String) # Grundaktion (Win_BaseSkill): attack, interrupt ...

# Abklingzeit-Uhr über einem Fertigkeiten-Platz (wie EC_ClockIcon): dunkles Tortenstück für die
# restliche Zeit, im Uhrzeigersinn ablaufend; ohne genug Mana oder gesperrt (Siegel) ist das Symbol dunkler
# Prüft 30-mal je Sekunde und nur sichtbar (95 Plätze je Bild kosteten bis 0,7 ms)
class CoolOverlay extends Control:
	const REFRESH = 1.0 / 30.0
	var hud
	var _left = -1.0
	var _dim = false
	var _on = false # Schalter eingeschaltet: heller Rahmen (SNOTIFY_SWITCHON)
	var _t = REFRESH
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true
		set_process(is_visible_in_tree())
	# in einem geschlossenen Fenster steht die Uhr (135 Plätze, die meisten im K-Fenster)
	func _notification(what: int) -> void:
		if what == NOTIFICATION_VISIBILITY_CHANGED and is_inside_tree():
			_t = REFRESH
			set_process(is_visible_in_tree())
	func _process(delta: float) -> void:
		_t += delta
		if _t < REFRESH:
			return
		_t = 0.0
		var id = int(get_parent().get_meta("skill", 0))
		var f = hud.cool_fraction(id) if id != 0 else 0.0
		if absf(f - _left) > 0.002 or (f == 0.0 and _left != 0.0):
			_left = f
			queue_redraw()
		var on = id != 0 and hud.switched.has(id)
		if on != _on:
			_on = on
			queue_redraw()
		var dim = id != 0 and (not hud.mana_ok(id) or hud.skill_sealed(id) or hud.needs_weapon(id)) # Bedingung nicht erfüllt: phase4-Abdeckung
		if dim != _dim:
			_dim = dim
			var sym = get_parent().get_node_or_null("Symbol")
			if sym != null:
				sym.modulate = Color(0.45, 0.45, 0.55) if dim else Color.WHITE
	func _draw() -> void:
		if _on:
			draw_rect(Rect2(Vector2.ONE, size - Vector2(2, 2)), Color(1.0, 0.86, 0.35), false, 2.0)
		if _left <= 0.0:
			return
		var c = size / 2.0
		var r = size.length()
		var pts = PackedVector2Array([c])
		var a0 = -PI / 2.0 + (1.0 - _left) * TAU
		var n = maxi(2, int(_left * 32))
		for i in n + 1:
			var a = a0 + (TAU - (a0 + PI / 2.0)) * i / n
			pts.append(c + Vector2(cos(a), sin(a)) * r)
		var box = PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)])
		for poly in Geometry2D.intersect_polygons(pts, box):
			draw_colored_polygon(poly, Color(0, 0, 0, 0.6))

# Marken auf der Minimap (Position im Radar, Art)
class RadarMarks extends Control:
	var marks: Array = [] # [Vector2, Texture2D]
	func _draw() -> void:
		for m in marks:
			var tex: Texture2D = m[1]
			if tex != null:
				draw_texture(tex, m[0] - tex.get_size() / 2.0)

# Über dem Bild der Gebietskarte: Marken, Pfeil der eigenen Figur; Maus -> Koordinaten, Klick (nicht Ziehen, < 3 Pixel wie
# CDlgMidMap::OnEventLButtonUp_MidMap) -> Autoroute
class MidMapView extends Control:
	var hud
	var marks: Array = [] # [Vector2 (Pixel), Texture2D]
	var arrow: Texture2D
	var arrow_at = Vector2(-1, -1)
	var arrow_rot = 0.0
	var region = PackedVector2Array() # Weltkarte: Umriss des Gebiets unter der Maus (Pixel)
	var _down = Vector2(-1, -1)
	func _draw() -> void:
		if region.size() >= 3:
			var ring = region.duplicate()
			ring.append(region[0])
			draw_polyline(ring, MIDMAP_REGION_GLOW, 5.0, true)
			draw_polyline(ring, MIDMAP_REGION_LINE, 2.0, true)
		for m in marks:
			var tex: Texture2D = m[1]
			if tex != null:
				draw_texture(tex, m[0] - tex.get_size() / 2.0)
		if arrow != null and arrow_at.x >= 0.0:
			draw_set_transform(arrow_at, arrow_rot, Vector2.ONE)
			draw_texture(arrow, -arrow.get_size() / 2.0)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion:
			hud._midmap_hover(e.position)
		var mb = e as InputEventMouseButton
		if mb == null or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_down = mb.position
		elif _down.x >= 0.0 and mb.position.distance_to(_down) < 3.0:
			hud._midmap_click(mb.position)
			_down = Vector2(-1, -1)
		accept_event()
	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT and hud != null:
			hud._midmap_hover(Vector2(-1, -1))

# Über dem Kartenbild des Teleportfensters: eigener Teleporter und die Ziele (grau, wenn die Figur sie nicht nehmen kann);
# Maus über einer Marke -> Ortsinfo, Klick -> teleportieren
class TransferView extends Control:
	var hud
	var marks: Array = [] # {at: Vector2 (Pixel), tex, grey, id, hints: [{at, tex}] (Ziele des Ziels, nur Weltkarte)}
	var host_at = Vector2(-1, -1)
	var host_tex: Texture2D
	var hover = -1 # Marke unter der Maus
	var dot_self: Texture2D
	var dot: Texture2D
	func _draw() -> void:
		if host_tex != null and host_at.x >= 0.0:
			draw_texture(host_tex, host_at - host_tex.get_size() / 2.0)
		for m in marks:
			var tex: Texture2D = m["tex"]
			if tex != null:
				draw_texture(tex, m["at"] - tex.get_size() / 2.0, TRANSFER_GREY if m["grey"] else Color.WHITE)
		if hover < 0 or hover >= marks.size():
			return
		# wie CDlgMapTransfer::RenderHintEffect: Punktlinie zum eigenen Teleporter, dann zu den Zielen des Ziels und diese halb durchsichtig
		var from: Vector2 = marks[hover]["at"]
		if host_at.x >= 0.0:
			_dots(from, host_at, dot_self)
		for h in marks[hover].get("hints", []):
			_dots(from, h["at"], dot)
		for h in marks[hover].get("hints", []):
			var tex: Texture2D = h["tex"]
			if tex != null:
				draw_texture(tex, h["at"] - tex.get_size() / 2.0, TRANSFER_HINT)
	# Punkte von a nach b (CDlgMapTransfer::GenMidPoints: Schritt TRANSFER_DOT_STEP entlang der längeren Achse, ohne Endpunkt)
	func dot_points(a: Vector2, b: Vector2) -> PackedVector2Array:
		var out = PackedVector2Array()
		var d = b - a
		var n = maxf(absf(d.x), absf(d.y))
		if n < 0.001:
			return out
		var step = d / n * TRANSFER_DOT_STEP
		var p = a
		var j = 1.0
		while j <= n:
			out.append(p)
			p += step
			j += TRANSFER_DOT_STEP
		return out
	func _dots(a: Vector2, b: Vector2, tex: Texture2D) -> void:
		var area = Rect2(Vector2.ZERO, size)
		for p in dot_points(a, b):
			if not area.has_point(p):
				continue
			if tex != null:
				draw_texture(tex, p - tex.get_size() / 2.0)
			else:
				draw_circle(p, 1.5, Color.WHITE)
	# Marke unter dem Punkt (Quadrat +- TRANSFER_HIT), -1 ohne
	func mark_at(px: Vector2) -> int:
		for i in marks.size():
			var d: Vector2 = (px - marks[i]["at"]).abs()
			if d.x <= TRANSFER_HIT and d.y <= TRANSFER_HIT:
				return i
		return -1
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion:
			hud._transfer_hover(mark_at(e.position))
		var mb = e as InputEventMouseButton
		if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
			var i = mark_at(mb.position)
			if i >= 0:
				hud._transfer_click(i)
			accept_event()
	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT and hud != null:
			hud._transfer_hover(-1)

var aui: AuiManager
var skin = 2
var language = "Deu"
var dialogs = {} # Kurzname ("CharHead") -> aui_dialog.gd
var settings: Settings = null # user://settings.cfg [client] (setzt world_screen.gd: die des Logins, sonst eigene)
var _settings_saved = {} # Werte beim Öffnen bzw. zuletzt gespeichert (Verwerfen)
var map_name = ""
var map_title = ""
var target_id = 0
var target_kind = ""
var stats = {} # name, level, class, hp, max_hp, mp, max_mp, exp, exp_next
var chat_lines: Array = [] # alle Zeilen (Text mit ^-Farben), auch für Tests
var chat_log: Array = [] # [Kanal, Zeile, Nummer] je Zeile (Filter der Reiter)
var chat_tab = 0 # gewählter Reiter von Win_ChatInfo (Btn_Set1 = 0)
var _chat_serial = 0
var _chat_cleared = {} # Fenster / Reiter -> Nummer: davor geleert (Btn_Clear)
var _chat_resize = {} # Größe ziehen: {short, from: Maus, size}
var whisper_to = "" # letzter Partner im Kanal PN
var warnings: Array = []
var _hide_re = RegEx.new()
var _chat_edit: LineEdit
var _radar: ColorRect
var _radar_marks: RadarMarks
var _arrow: TextureRect
var _map_rect = Rect2() # Welt: x links, z oben, Breite, Höhe (nach unten = -z)
var _mark_tex = {}
var quest_text: Callable = func(t): return t # Platzhalter (quest_data.gd format_text), setzt die Welt
var npc_entries: Array = []
var npc_task = 0 # Quest des laufenden Gesprächs
var _npc_hello = ""
var _npc_talk = {} # talk_proc des laufenden Gesprächs, {} = Übersicht
var _npc_options: Array = [] # zur Liste: ["entry", Eintrag] / ["option", Option] / ["exit"]
var quest_entries: Callable = func(): return [] # quest_data.gd log_entries, setzt die Welt
var quest_list: Array = [] # Einträge des offenen Quest-Fensters
var quest_selected = 0
var trace_entries: Array = [] # Einträge der Verfolgung (quest_data.gd trace)
var trace_folded = {} # Quest -> true (eingeklappt)
var des_quest = 0 # Quest in Win_QuestMinionDes
var option_quest = 0 # Quest des offenen Popups Win_QuestOption / Win_QuestMinionOption
var _trace_line_quest: Array = [] # je Zeile (Absatz) der Verfolgung ihre Quest
var route_target = null # Vector3: Ziel der Autoroute (Minimap)
var precinct = null # angelica_precinct.gd der Map (setzt world_screen.gd): Gebiete am Ort für die Gebietskarte
var server_info = {} # Realm / Region / Server (world_screen.gd aus world_ready; Tooltip der Minikarte, Licht-Fahrplan L3)
var clock = null # day_night.gd: Server-Ortszeit für den Tooltip
var ping_source: Callable # -> Ping in ms (net.gd ping_ms)
var _bar_hover = false
var map_monsters: Array = [] # Gebietskarte: [{tid, name, level, positions: [Vector3]}] aus den Spawns der Map (world_screen.gd)
var _zones = {} # Gebiets-ID -> {rect: Rect2, image, cloud, marks: [{pos: Vector2, desc, image, type}]} (Instance[Welt], B31a)
var _npc_mark_types: Array = [] # [[markType, Name]] (Instance.NpcMark)
var midmap_zone = -1 # gezeigtes Gebiet der Gebietskarte
var _midmap_host = -1 # Gebiet der eigenen Figur beim Öffnen
var midmap_follow = false # wie bHost: die Karte zeigt das Gebiet der Figur und wechselt mit ihr (GUI-Fahrplan G11)
var _midmap_parent = -1 # übergeordnetes Gebiet einer Detailkarte (Btn_ReturnUp)
var _midmap_view: MidMapView
var world_regions: Array = [] # Gebiete der Weltkarte (B31e): {id, label, poly (Pixel von worldmap.dds), world, zone, map}
var map_world_id = 0 # Welt-Nummer dieser Map in den Client-Daten (Instance[n])
var midmap_world_id = 0 # Welt des gezeigten Gebiets (andere Welt: Gebiet über die Weltkarte geöffnet)
var midmap_region = -1 # Weltkarte: Gebiet unter der Maus (Index in world_regions)
var _other_zones = {} # Welt-Nummer -> Gebiete wie _zones (andere Welten der Weltkarte)
var transmit_services = {} # Teleport-Netz des Servers (transmit_graph services, int-Schlüssel): Punktlinien im Teleportfenster
var midmap_world = false # Gebietskarte zeigt die Weltkarte ("Heraus" vom obersten Gebiet)
var instance_paths = {} # Welt-Nummer der Client-Daten (InstanceWorld.lua Instance[n]) -> Map-Ordner klein ("s9")
var instance_names = {} # Map-Ordner klein -> Name der Welt (InstanceStr.lua name_<n>)
var _transfer = {} # offenes Teleportfenster: self {id, name, pos, screen, loc, trade}, targets [{id, name, here, pos, screen, loc, level, fee, uc}]
var _transfer_view: TransferView
var transfer_zone = -1 # gezeigtes Gebiet der eigenen Map, -1 = Weltkarte
var _transfer_top = -1 # Gebiete am eigenen Teleporter: genauestes ...
var _transfer_bottom = -1 # ... und größtes (wie ResetMapInfo im Original)
var transfer_hover = -1 # Index in _transfer_view.marks
var _transfer_colors = {} # Txt_Lv / Txt_Money: Farbe aus dem Dialog
var _midmap_icon_npc = false # Rdo_Map2 "NPC-Symbolliste" (Zeilen mit Häkchen) statt Rdo_Map1 "NPC-Liste" (List_Region)
var _midmap_npc_mode = 1 # Combo_Npc: 0 nach Name (Markierungen), 1 nach Funktion (Arten; ICONNPC_LIST_DEFAULT)
var _midmap_types_on = 461 # angehakte Arten (Bits markType; Voreinstellung Instance.NpcMarkTypeDef.Default)
var _midmap_npc_rows: Array = [] # Markierungen des Gebiets mit einer Art (NPC-Liste / nach Name)
var _midmap_hidden = {} # Beschreibung einer Markierung -> true: Häkchen aus (nach Name)
var _midmap_monster_first = 0 # erste Zeile der Monster-Liste (Scrollen)
var _midmap_monster_shown = {} # Vorlage -> true: Spawns auf der Karte
var midmap_hover = Vector2(INF, INF) # Welt (x, z) unter der Maus
var _radar_dir = 0.0
var _trace_label: RichTextLabel
var _radar_pos = Vector3.ZERO
var _radar_scale = 1.0
var items = null # item_data.gd (setzt die Welt)
var award_state: Callable = func(_id): return 1 # Quest-Zustand für Shylias Markt (quest_data.gd award_state, setzt die Welt)
var item_count: Callable = func(_id): return 0 # Anzahl in der Tasche (setzt die Welt)
var lvup_tab = LVUP_OPEN_TAB
var _lvup = null # {tables: {N: [Einträge]}, tabs: {N: Text}, btn: {2: annehmen, 4: erledigt, 1: gesperrt}}
var _lvup_entries: Array = []
var skills = null # Plugin Data/angelica_skills.gd: Namen, Beschreibungen, Symbole (setzt die Welt)
var skill_state = {"skills": {}, "new": [], "shortcuts": {}} # ID -> Stufe, [IDs], Vector2i(Leiste, Platz) -> ID
var skill_info = {} # "ID" -> Werte vom Server (mp, time, cool, ...; setzt die Welt)
var cooldowns = {} # ID -> [Ende ms, Dauer ms]
var buffs = null # Plugin Data/angelica_buffs.gd: Art, Symbol, Text der Statuseffekte (setzt die Welt)
var seals = {} # eigene Siegel (Meldung seal, setzt die Welt): silent / disarm sperren Fertigkeiten
var switched = {} # eingeschaltete Schalter-Fertigkeiten (F7, Meldung skill_switch): ID -> true, Symbol mit Rahmen
var my_buffs: Array = [] # eigene Effekte [[ID, Stapel, Ende ms (0 = ohne Ende), Dauer ms, light]]
var target_buffs: Array = [] # Effekte des Ziels, gleiche Form
var _buff_lists = {} # Sammelplätze in Win_Buff: "long" / "more" / "more_debuff" -> Effekte
var _buff_hover = [] # [Art, Platz] unter der Maus (Tooltip mit laufender Restzeit)
var _buff_t = 0.0
var _zone_left = 0.0 # s, bis Win_Zone verschwindet
var _skill_page = 0
var skill_tab = "class" # Reiter des K-Fensters (TAB_ORDER)
var catalog = {} # Klassen-Fertigkeiten (skills.catalog / skill_catalog): ID -> {next, req, cost, max, type, use, first}
var race_list: Array = [] # Rassen-Fertigkeiten der Figur (skills.race_skills), auch noch nicht erhaltene: IDs
var race_info = {} # ID -> {type, use} der Rassen-Fertigkeiten (Art in der Liste, passiv)
var _view_ids: Array = [] # Fertigkeit je Platz der Liste (0 = leer)
var _view_slots = 0 # Plätze in Win_Skill_View
var _view_scroll = 0.0
var _view_max = 0.0
var _talent_dlg = null # Talentbaum der Klasse (ab Stufe 20)
var _talent_hint_text = ""
var _action_atlas = {} # iconlist_action: tex, w, h, cols, index
var _action_icons = {}
var _new_page = 0
var _drag_shortcut = Vector2i(-1, -1) # aus einer Leiste gezogen: ohne Ziel leeren
var _drag_item = -1 # aus der Tasche gezogen: in die Welt fallen gelassen -> zerstören
var destroy_mode = false # Btn_Destroy: der nächste Linksklick auf einen Taschenplatz zerstört
var _destroy_pending = {} # Win_Destroy offen: {pos, id, key}
var me = {} # eigene Figur für Tooltips / Fenster: {name, level, race, class, gender, appearance}
var inventory = {"size": 24, "bag": {}, "equip": {}, "task": {}, "task_size": 20} # Platz -> [ID, Anzahl] / Platz -> ID
var inv_tab = "bag" # Reiter des Inventars: "bag" Normal (Rdo_NormalItem), "task" Quest (Rdo_TaskItem, GUI-Fahrplan G6)
var equip_models: Callable = func(_e): return {} # {Platz: ID} -> {Platz: Modellpfad} (setzt die Welt)
var _data_root = ""
var _login_strings = {}
var _tooltip: PanelContainer
var _tooltip_text: RichTextLabel
var _tooltip2: PanelContainer # zweiter Kasten rechts daneben (Ausrüstungsvergleich: "\t" im Hint des Originals)
var _tooltip2_text: RichTextLabel
var equip_compare = true # Einstellung equip_compare (Reiter UI), wirkt sofort, Verwerfen stellt sie zurück


# -> "" oder Fehlertext
func setup(data_root: String, p_language: String, p_skin: int, p_map: String, world_id: int) -> String:
	name = "HUD"
	language = p_language
	_data_root = data_root
	map_name = p_map
	_hide_re.compile(HIDE_RE)
	aui = AuiManager.new()
	aui.name = "HUD-Oberfläche"
	aui.keys_enabled = false
	add_child(aui)
	var err = aui.setup(data_root, language)
	if err != "":
		return err
	skin = p_skin
	if aui.load_layout("%dgameui" % skin) == 0:
		skin = 3 - skin
		if aui.load_layout("%dgameui" % skin) == 0:
			return "Dialog-Liste gameui fehlt"
	for short in _dialog_shorts():
		var d = aui.dialog(_dialog_file(short))
		if d == null:
			warnings.append("Dialog %s fehlt" % _dialog_file(short))
			continue
		dialogs[short] = d
		_hide_items(short, d)
		# Knöpfe nehmen keinen Tastaturfokus (wie AUI): Tab / Enter / Esc bleiben beim Spiel
		for item in d._items.values():
			if item is BaseButton:
				item.focus_mode = Control.FOCUS_NONE
		d.command.connect(_on_command.bind(short))
	_arrange()
	for short in SHOWN:
		if dialogs.has(short):
			aui.show_dialog(dialogs[short])
	_setup_chat()
	close_chat.call_deferred() # DEFAULT_Txt_Speech bekäme sonst beim Zeigen den Fokus
	_setup_menu()
	_setup_settings()
	_setup_settings_video()
	aui.set_size_factor(ui_scale_percent() / 100.0) # Einstellung ui_scale (world_screen.gd setzt settings erst danach: neu
	_apply_ui_scale.call_deferred()                 # mit dessen Werten)
	_setup_npc()
	_setup_quest()
	_setup_trace()
	set_trace([])
	_login_strings = aui.ui.read_string_table("loginui")
	_setup_tooltip()
	_setup_inventory()
	_setup_character()
	_setup_skills()
	_setup_buffs()
	_read_map_data(data_root, world_id)
	_setup_minimap()
	_setup_midmap()
	_setup_transfer()
	_setup_exp_bar()
	class_bars = ClassBars.new(self)
	_setup_portrait(data_root)
	_apply_bar_lock.call_deferred() # Schloss aus den Einstellungen (world_screen.gd setzt settings nach setup)
	for w in aui.warnings:
		warnings.append(w)
	return ""

func dlg(short: String):
	return dialogs.get(short)

# Datei eines Dialogs: <Skin><Name>.xml; fehlt sie (SKINLESS), die des anderen Skins bzw. die ohne Ziffer
static func _dialog_shorts() -> Array:
	return SHOWN + TARGETS.values() + [MENU, NPC, QUEST, QUEST_DES, INVENTORY, CHARACTER, PROGRESS, REVIVE, SKILLS, NEW_SKILLS,
		BASE_SKILLS, TALENT_HINT, LVUP, DESTROY, CHARACTER_DETAIL, QUEST_OPTION, QUEST_MINION_OPTION, SETTINGS, SETTINGS_VIDEO,
		MIDMAP, TRANSFER, ZONE] + BAR_DIALOGS.slice(2) + ClassBars.DIALOGS

# Die Dialoge des HUD auf Vorrat bauen, je Bild einen (login_screen.gd in der Figurenauswahl): so ist auch das erste Betreten
# schneller. go_on: () -> bool, false bricht ab (der Rest entsteht dann wie bisher beim Betreten)
static func warm_dialogs(tree: SceneTree, data_root: String, p_language: String, p_skin: int, go_on: Callable) -> void:
	var h = new()
	h.aui = AuiManager.new()
	if h.aui.setup(data_root, p_language) == "":
		h.skin = p_skin if h.aui.load_layout("%dgameui" % p_skin) != 0 else 3 - p_skin
		for short in _dialog_shorts():
			if not go_on.call():
				break
			if h.aui.prepare(h._dialog_file(short)):
				await tree.process_frame
	h.aui.free()
	h.free()

func _dialog_file(short: String) -> String:
	var base: String = SKINLESS.get(short, short)
	if SKINLESS.has(short):
		for f in ["%d%s.xml" % [skin, base], "%d%s.xml" % [3 - skin, base], base + ".xml"]:
			if aui.ui.interface_file(f) != "":
				return f
	return "%d%s.xml" % [skin, base]

func texts() -> Dictionary:
	return TEXTS.get(language, TEXTS["Deu"])

# Lage wie RearrangeWindows als Listen-Position (bleibt beim Ändern der Fenstergröße erhalten):
# unten bündig heißt y < -1, darüber liegende Fenster haben y = y des unteren - dessen Höhe
func _arrange() -> void:
	for short in STRETCHED:
		if dialogs.has(short):
			dialogs[short].fill_width = true
	# Win_ExpBar / Win_ExpGird unten über die ganze Breite; Chat und Minikarte stehen in der .dcf schon 13 px darüber
	var bar_h = 0
	for short in [EXP_BAR, EXP_GRID]:
		var d = dlg(short)
		if d != null:
			d.layout_pos = EXP_BAR_POS
			bar_h = maxi(bar_h, int(d.size.y))
	if dialogs.has("MusicBox1") and dialogs["MusicBox1"].layout_pos == Vector2i(-1, -1):
		dialogs["MusicBox1"].layout_pos = NOTES_POS
	var q = dlg("QuickBar0")
	if q != null:
		q.layout_pos = Vector2i(-1, -2 - bar_h) # mittig, unten auf dem EXP-Balken
		if dialogs.has(EXP_BAR):
			for item_name in QUICKBAR_EXP:
				q.show_item(item_name, false)
	var head = dlg("CharHead")
	if head != null:
		for short in TARGETS.values():
			if dialogs.has(short):
				dialogs[short].layout_pos = Vector2i(head.layout_pos.x + int(head.size.x), head.layout_pos.y)
	var below = dlg("Chat")
	for short in ["ChatInfo", "ChatInfo2"]:
		var d = dlg(short)
		if d != null and below != null and below.layout_pos.y < -1:
			d.layout_pos = Vector2i(below.layout_pos.x, below.layout_pos.y - int(below.size.y))
			below = d

func _hide_items(short: String, d) -> void:
	var hide: Array = HIDE.get(short, []) if short != CHARACTER_DETAIL else HIDE[CHARACTER] + CHAR_DETAIL_HIDE
	for item_name in d._items:
		if item_name in hide or _hide_re.search(item_name) != null:
			d.show_item(item_name, false)


# ====================================================
# EIGENE WERTE (Win_CharHead, Win_QuickBar0)
# ====================================================
func set_stats(s: Dictionary) -> void:
	stats.merge(s, true)
	if transfer_open():
		update_transfer() # Stufe / Geld: graue Marken
	if window_open(CHARACTER):
		refresh_character()
	if window_open(SKILLS) and (s.has("level") or s.has("money") or s.has("bind_money")):
		refresh_skills() # Plus-Knöpfe: Stufe / Geld
	if window_open(INVENTORY):
		refresh_inventory()
	if s.has("level"):
		refresh_lvup()
	var d = dlg("CharHead")
	if d != null:
		d.set_text("Txt_Name", str(stats.get("name", "")))
		d.set_color("Txt_Name", NAME_COLOR)
		d.set_text("Txt_Lv0", str(stats.get("level", 1)))
		var hp = int(stats.get("hp", 0))
		var max_hp = maxi(1, int(stats.get("max_hp", 1)))
		var mp = int(stats.get("mp", 0))
		var max_mp = maxi(1, int(stats.get("max_mp", 1)))
		d.set_progress("Prgs_HP", 100.0 * hp / max_hp)
		d.set_text("Txt_HP", "%d/%d" % [hp, max_hp])
		d.set_progress("Prgs_MP", 100.0 * mp / max_mp)
		d.set_text("Txt_MP", "%d/%d" % [mp, max_mp])
		d.set_frame("Pic_Prof0", int(stats.get("class", 1)) - 1)
		d.set_progress("Prgs_Xp", 0.0)
		d.set_text("Txt_XP", "0/100")
		d.set_frame("Img_Doubleexp", 0)
	_update_exp_bar()


# ====================================================
# EXP-BALKEN (Win_ExpBar / Win_ExpGird, GUI-Fahrplan G1 / G3)
# ====================================================
# Wie CECGameUIMan Tick: Pro_Exp = EXP / EXP der Stufe, Pro_Exp2 = (EXP + Rückhol-EXP * 3) / Stufe (Rückhol-EXP gibt es hier
# nicht: wie Pro_Exp), Pro_Exp3 nur beim EXP-Aufsaugen, Img_Exppass nur mit Straf-EXP (beides gibt es nicht);
# Pro_ExpGird = nächste Abschnittsgrenze (PlayerUtil::GetNextSecExp, split_exp der Stufe) mit der Marke, Tooltip
# EXP_BAR_NORMAL_HINT (folgt der Maus wie SetHintFollow)
var _exp_hover = false
var class_bars = null # class_bars.gd
var portrait = null # portrait.gd: eigenes Gesicht
var target_portrait = null # portrait.gd: Gesicht einer gewählten Figur (Win_TargetPlayer, Kamera-Art 2)
const TARGET_HEAD_CIRCLE = Vector3(32.0, 44.0, 28.0) # Kreis in Pic_HeadFrame von Win_TargetPlayer (64 x 80)
var _portrait_table = {} # PlayerDemoCamera.lua

func _setup_exp_bar() -> void:
	var d = dlg(EXP_BAR)
	if d != null:
		for item_name in ["Pro_Exp3", "Img_Exppass"]:
			d.show_item(item_name, false)
	var g = dlg(EXP_GRID)
	var grid = g.item("Pro_ExpGird") if g != null else null
	if grid is Control:
		grid.tooltip_text = ""
		grid.mouse_filter = Control.MOUSE_FILTER_STOP
		grid.mouse_entered.connect(func():
			_exp_hover = true
			show_tooltip(Hud_bbcode(exp_hint_text())))
		grid.mouse_exited.connect(func():
			_exp_hover = false
			hide_tooltip())
		grid.gui_input.connect(func(e):
			if e is InputEventMouseMotion and _exp_hover:
				show_tooltip(Hud_bbcode(exp_hint_text())))
	_update_exp_bar()

func _update_exp_bar() -> void:
	var cur = float(stats.get("exp", 0))
	var nxt = float(stats.get("exp_next", 0))
	var f = 100.0 * cur / nxt if nxt > 0.0 else 100.0
	var d = dlg(EXP_BAR)
	if d != null:
		d.set_progress("Pro_Exp", f)
		d.set_progress("Pro_Exp2", f)
	var q = dlg("QuickBar0")
	if q != null and d == null:
		q.set_progress("Pro_Exp", f)
	var g = dlg(EXP_GRID)
	if g != null:
		var split = float(stats.get("exp_split", 0))
		var sec = nxt
		if split > 0.0 and nxt > 0.0:
			sec = clampf((floorf(cur / split) + 1.0) * split, 0.0, nxt)
		g.set_progress("Pro_ExpGird", 100.0 * sec / nxt if nxt > 0.0 else 100.0)
	if _exp_hover:
		show_tooltip(Hud_bbcode(exp_hint_text()))

# EXP_BAR_NORMAL_HINT: aktuelle EXP, EXP der Stufe, EXP-Hilfe (Rückhol-EXP, hier 0)
func exp_hint_text() -> String:
	var fmt = game_text("EXP_BAR_NORMAL_HINT")
	if fmt == "":
		fmt = "Aktuelle EXP: %s\rEXP bis zum nächsten Level: %s\rEXP-Hilfe: %s"
	return _c_format(fmt, [str(int(stats.get("exp", 0))), str(int(stats.get("exp_next", 0))), "0"])


# ====================================================
# ZIEL (Win_TargetMonster / Win_TargetNPC / Win_TargetPlayer)
# ====================================================
# t: Antwort von "target" (kind, level, hp, max_hp, mp, max_mp); display_name / color vom Aufrufer
func show_target(t: Dictionary, display_name: String, color: Color) -> void:
	clear_target()
	target_id = int(t.get("id", 0))
	target_kind = str(t.get("kind", ""))
	var d = dlg(TARGETS.get(target_kind, ""))
	if d == null:
		return
	d.set_text("Txt_Name", display_name)
	d.set_color("Txt_Name", color)
	d.set_text("Txt_LV", str(t.get("level", "")))
	d.set_text("Lab_Level", str(t.get("level", ""))) # Win_TargetPlayer
	if t.has("class"):
		d.set_frame("Pic_Prof", int(t["class"]) - 1)
	_target_head(d, str(t.get("icon", "")))
	d.set_progress("Prg_HP", 100.0 * int(t.get("hp", 0)) / maxi(1, int(t.get("max_hp", 1))))
	d.set_progress("Prg_MP", 100.0 * int(t.get("mp", 0)) / maxi(1, int(t.get("max_mp", 1))) if int(t.get("max_mp", 0)) > 0 else 0.0)
	aui.show_dialog(d)

# Gesicht der eigenen Figur (GUI-Fahrplan G4): Modell in portrait.gd, in Pic_HeadFrame des Kopfes mit der Maske
# Charhead_Frame.tga über dem Rahmenbild (RenderHostDemo: erst das Bild, dann das Gesicht)
func _setup_portrait(data_root: String) -> void:
	var files = load(FILES).new(data_root)
	for base in [language + "/script", "resources/" + language + "/script"]:
		var dir = files.resolve(base)
		var path = files.resolve("playerdemocamera.lua", dir) if dir != "" else ""
		if path == "":
			continue
		var lua = load(LUA).new(files)
		if lua.run_file(path) == "":
			_portrait_table = Portrait.parse_table(lua.value("PlayerDemoCamera"))
		lua.close() # Kreisverweise der Lua-Maschine lösen (sonst "resources still in use" beim Beenden)
		break
	portrait = Portrait.new()
	portrait.name = "Gesicht"
	add_child(portrait)
	portrait.setup(data_root, _portrait_table, 0)
	var head = dlg("CharHead")
	_add_face(head.item("Pic_HeadFrame") if head != null else null, portrait, HEAD_CIRCLE)

func _add_face(frame, p, circle: Vector3) -> void:
	if frame is Control:
		var face = TextureRect.new()
		face.name = "Gesicht"
		face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		face.stretch_mode = TextureRect.STRETCH_SCALE
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.size = frame.size
		face.texture = p.texture()
		var mat = ShaderMaterial.new()
		var sh = Shader.new()
		sh.code = MASK_SHADER
		mat.shader = sh
		var mask = aui.texture(HEAD_MASK) if aui.ui.surface(HEAD_MASK) != "" else null
		mat.set_shader_parameter("use_mask", mask != null)
		mat.set_shader_parameter("mask", mask)
		mat.set_shader_parameter("rect_size", frame.size)
		mat.set_shader_parameter("circle", circle)
		face.material = mat
		if mask == null:
			# Gesicht in die Mitte des Kreises (das Original rendert es mittig ins Feld der Maske)
			p.center_y = circle.y / frame.size.y
		frame.add_child(face)

# Figur fürs Gesicht (world_screen.gd nach me / Ausrüstung): Rasse, Geschlecht, Klasse, Aussehen, angelegte Teile
func update_portrait() -> void:
	if portrait == null or me.is_empty():
		return
	var err = portrait.show_char(int(me.get("race", 1)), int(me.get("gender", 0)), int(me.get("class", 1)),
		me.get("appearance", {}), equip_models.call(inventory["equip"]))
	if err != "" and not err in warnings:
		warnings.append("Gesicht: " + err)

# Gesicht einer gewählten Figur (Win_TargetPlayer, PlayerRenderDemonstration RENDER_TYPE_OTHER_HEAD): look = {race, gender,
# class, appearance, equip {Platz: Modellpfad}}; {} = keins
func show_target_face(look: Dictionary) -> void:
	var d = dlg(TARGETS["player"])
	var frame = d.item("Pic_HeadFrame") if d != null else null
	if not frame is Control:
		return
	if target_portrait == null:
		target_portrait = Portrait.new()
		target_portrait.name = "Gesicht des Ziels"
		add_child(target_portrait)
		target_portrait.setup(_data_root, _portrait_table, 2)
		_add_face(frame, target_portrait, TARGET_HEAD_CIRCLE)
	var face = frame.get_node_or_null("Gesicht")
	if look.is_empty():
		target_portrait.set_active(false)
		if face != null:
			face.visible = false
		return
	var err = target_portrait.show_char(int(look.get("race", 1)), int(look.get("gender", 0)), int(look.get("class", 1)),
		look.get("appearance", {}), look.get("equip", {}))
	target_portrait.set_active(err == "")
	if face != null:
		face.visible = err == ""

# Kopfbild des Ziels (GUI-Fahrplan G4): Bild file_icon der Monster- / NPC-Vorlage als Cover über Pic_HeadFrame (CDlgTarget
# SetCover(m_pIconFile)); ohne Bild bleibt nur der Rahmen
var _head_icons = {} # Pfad -> Texture2D (oder null)

func _target_head(d, icon_path: String) -> void:
	var frame = d.item("Pic_HeadFrame")
	if not frame is Control:
		return
	var cover = frame.get_node_or_null("Kopf") as TextureRect
	if cover == null:
		cover = TextureRect.new()
		cover.name = "Kopf"
		cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cover.size = frame.size
		frame.add_child(cover)
	cover.texture = head_icon(icon_path)
	cover.visible = cover.texture != null

func head_icon(icon_path: String) -> Texture2D:
	if icon_path == "":
		return null
	if not _head_icons.has(icon_path):
		var rel = icon_path.replace("/", "\\")
		if rel.to_lower().begins_with("surfaces\\"):
			rel = rel.substr(9)
		_head_icons[icon_path] = aui.texture(rel) if aui.ui.surface(rel) != "" else null
	return _head_icons[icon_path]

func target_head_texture() -> Texture2D:
	var d = dlg(TARGETS.get(target_kind, ""))
	var frame = d.item("Pic_HeadFrame") if d != null else null
	var cover = frame.get_node_or_null("Kopf") if frame is Control else null
	return cover.texture if cover is TextureRect and cover.visible else null

# Leben / Mana des Ziels nach einem Treffer
func update_target(hp: int, max_hp: int) -> void:
	var d = dlg(TARGETS.get(target_kind, ""))
	if d != null and d.visible:
		d.set_progress("Prg_HP", 100.0 * hp / maxi(1, max_hp))

# "Ihr seid gestorben!" zeigen / schließen
func show_revive(on: bool) -> void:
	var d = dlg(REVIVE)
	if d == null:
		return
	if on:
		d_revive_enable(true)
		aui.show_dialog(d)
	else:
		aui.hide_dialog(d)

func revive_shown() -> bool:
	return window_open(REVIVE)

func d_revive_enable(on: bool) -> void:
	var d = dlg(REVIVE)
	if d != null:
		d.enable_item("Btn_Decide", on)

func clear_target() -> void:
	target_id = 0
	target_kind = ""
	if target_portrait != null:
		target_portrait.set_active(false)
	for short in TARGETS.values():
		if dialogs.has(short):
			aui.hide_dialog(dialogs[short])
	target_buffs = []
	refresh_target_buffs()

func target_shown() -> bool:
	return target_id != 0


# ====================================================
# STATUSEFFEKTE (Win_Buff, st_ / debuff_ im Ziel-Fenster)
# ====================================================
func _setup_buffs() -> void:
	var d = dlg(BUFF)
	if d != null:
		for i in BUFF_SLOTS:
			_prep_buff(d.item("Img_Buff%d" % i), "own", i)
			var label = d.item("Txt_Time%d" % i)
			if label is Label:
				label.set_meta("color", label.get_theme_color("font_color"))
	for short in TARGETS.values():
		var td = dlg(short)
		if td == null:
			continue
		for i in TARGET_BUFF_SLOTS:
			_prep_buff(td.item("st_%d" % (i + 1)), "st", i)
			_prep_buff(td.item("debuff_%d" % (i + 1)), "debuff", i)
	refresh_buffs()
	refresh_target_buffs()

# Effekt-Platz: Bild des Dialogs merken (Sammelplätze zeigen es wieder), Stapelzahl unten rechts, Tooltip
func _prep_buff(c, kind: String, idx: int) -> void:
	if not c is TextureRect:
		return
	c.set_meta("default_tex", c.texture)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	c.tooltip_text = "" # Hint ^Dialog:Win_Buff_Hint (Img_Buff0) zeigt hier der eigene Tooltip
	var stack = Label.new()
	stack.name = "Stack"
	stack.set_anchors_preset(Control.PRESET_FULL_RECT)
	stack.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stack.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	stack.add_theme_font_size_override("font_size", 10)
	stack.add_theme_constant_override("outline_size", 3)
	stack.add_theme_color_override("font_outline_color", Color.BLACK)
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(stack)
	c.mouse_entered.connect(_on_buff_hover.bind(kind, idx))
	c.mouse_exited.connect(_on_buff_exit)

func set_buffs(list: Array) -> void:
	my_buffs = list
	refresh_buffs()
	if class_bars != null:
		class_bars.refresh() # Klassenleisten wie CECHostPlayer nach jedem Effekt-Update

func set_target_buffs(list: Array) -> void:
	target_buffs = list
	refresh_target_buffs()

func _buff_type(e: Array) -> int:
	return buffs.type(int(e[0])) if buffs != null else -1

# Wie CDlgBuff::UpdateBuff: Stärkungen ab Platz 1 (Platz 0 = lange), bei mehr als 28 ist Platz 1 der Sammelplatz;
# Schwächungen ab der nächsten vollen Reihe, passen sie nicht, ist deren erster Platz der Sammelplatz
func refresh_buffs() -> void:
	var d = dlg(BUFF)
	if d == null:
		return
	for i in BUFF_SLOTS:
		_buff_slot(d, i, null)
		d.show_item("Img_Buff%d" % i, false)
		d.show_item("Txt_Time%d" % i, false)
	for n in ["Txt_Buff", "Txt_Debuff_1", "Txt_Debuff_2", "Txt_Debuff_3", "Img_Buff_Back_Sign_2", "Img_Buff_Back_Sign_3",
			"Img_Debuff_Back_Sign_2", "Img_Debuff_Back_Sign_3", "Img_Debuff_Back_Sign_4"]:
		d.show_item(n, false)
	for n in ["Img_Buff0", "Txt_Buff_Long", "Img_Buff_Back_Sign_1"]:
		d.show_item(n, true)
	_buff_lists = {"long": [], "more": [], "more_debuff": []}
	var short = []
	var debuffs = []
	for e in my_buffs:
		var t = _buff_type(e)
		if t == BUFF_TYPE_BUFF and (int(e[3]) / 1000 - 1) / 60 + 1 >= LONG_BUFF_MINUTES:
			_buff_lists["long"].append(e)
		elif t == BUFF_TYPE_BUFF or t == BUFF_TYPE_BUFF_NO_TIME:
			short.append(e)
		elif t == BUFF_TYPE_DEBUFF or t == BUFF_TYPE_DEBUFF_NO_TIME:
			debuffs.append(e)
	_set_collector(d, 0, "long")
	var more = maxi(0, short.size() - (3 * BUFF_PER_LINE - 2))
	var slot = 1
	if more > 0:
		_buff_lists["more"] = short.slice(0, more)
		_set_collector(d, 1, "more")
		d.set_text("Txt_Buff", str(more))
		d.show_item("Txt_Buff", true)
		slot = 2
	for e in short.slice(more):
		_buff_slot(d, slot, e)
		slot += 1
	var first = 3 * BUFF_PER_LINE if more > 0 else (short.size() + BUFF_PER_LINE) / BUFF_PER_LINE * BUFF_PER_LINE
	var more_d = maxi(0, debuffs.size() - (BUFF_SLOTS - first - 1))
	slot = first
	if more_d > 0:
		_buff_lists["more_debuff"] = debuffs.slice(0, more_d)
		_set_collector(d, first, "more_debuff")
		d.set_text("Txt_Debuff_%d" % (first / BUFF_PER_LINE), str(more_d))
		d.show_item("Txt_Debuff_%d" % (first / BUFF_PER_LINE), true)
		slot = first + 1
	for e in debuffs.slice(more_d):
		_buff_slot(d, slot, e)
		slot += 1
	# Zeichen Stärkung / Schwächung rechts neben den Reihen
	var nd = debuffs.size()
	match first:
		10:
			d.show_item("Img_Debuff_Back_Sign_2", nd > 0)
			d.show_item("Img_Debuff_Back_Sign_3", nd > 10)
			d.show_item("Img_Debuff_Back_Sign_4", nd > 20)
		20:
			d.show_item("Img_Buff_Back_Sign_2", true)
			d.show_item("Img_Debuff_Back_Sign_3", nd > 0)
			d.show_item("Img_Debuff_Back_Sign_4", nd > 10)
		30:
			d.show_item("Img_Buff_Back_Sign_2", true)
			d.show_item("Img_Buff_Back_Sign_3", true)
			d.show_item("Img_Debuff_Back_Sign_4", nd > 0)
	d.set_text("Txt_Buff_Long", str(_buff_lists["long"].size()))
	_update_buff_times()

# Sammelplatz: Bild des Dialogs (Buff_Long / Buff_More / Debuff_More), Liste im Tooltip
func _set_collector(d, i: int, list: String) -> void:
	_buff_slot(d, i, null)
	var c = d.item("Img_Buff%d" % i)
	if c != null:
		c.set_meta("list", list)
		c.visible = true

# Platz i mit Effekt e (null = leeren); ohne Symbol bleibt er leer (CDlgBuff::SetBuff)
func _buff_slot(d, i: int, e) -> void:
	var c = d.item("Img_Buff%d" % i) as TextureRect
	var label = d.item("Txt_Time%d" % i)
	if c == null:
		return
	if label != null:
		label.set_meta("buff", null)
	c.remove_meta("list")
	if not _fill_buff(c, e):
		return
	c.visible = true
	var t = _buff_type(e)
	if label != null and (t == BUFF_TYPE_BUFF or t == BUFF_TYPE_DEBUFF):
		label.set_meta("buff", e)
		label.visible = true

# Symbol und Stapel eines Effekt-Platzes; false = leer (kein Effekt oder kein Symbol)
func _fill_buff(c: TextureRect, e) -> bool:
	var tex = buffs.icon(int(e[0])) if e != null and buffs != null else null
	var stack = c.get_node_or_null("Stack") as Label
	c.texture = tex if tex != null else c.get_meta("default_tex", null)
	c.set_meta("buff", e if tex != null else null)
	if stack != null:
		stack.text = str(int(e[1])) if tex != null and int(e[1]) > 1 else ""
	return tex != null

# Wie CDlgTarget: Stärkungen in st_1..8, Schwächungen in debuff_1..8 des sichtbaren Ziel-Fensters
func refresh_target_buffs() -> void:
	for short in TARGETS.values():
		var d = dlg(short)
		if d == null:
			continue
		var list = target_buffs if TARGETS.get(target_kind, "") == short else []
		for kind in ["st", "debuff"]:
			var j = 0
			for e in list:
				if j >= TARGET_BUFF_SLOTS:
					break
				var t = _buff_type(e)
				if (t == BUFF_TYPE_BUFF or t == BUFF_TYPE_BUFF_NO_TIME) if kind == "st" else (t == BUFF_TYPE_DEBUFF or t == BUFF_TYPE_DEBUFF_NO_TIME):
					var c = d.item("%s_%d" % [kind, j + 1])
					if c is TextureRect:
						_fill_buff(c, e)
					j += 1
			while j < TARGET_BUFF_SLOTS:
				var c = d.item("%s_%d" % [kind, j + 1])
				if c is TextureRect:
					_fill_buff(c, null)
				j += 1
	if not _buff_hover.is_empty() and _buff_hover[0] != "own":
		_on_buff_hover(_buff_hover[0], _buff_hover[1])

# Restzeit wie CDlgBuff::GetBuffTime -> [Text, rot]; ohne Ende / abgelaufen ""
func buff_time_text(end_ms: int) -> Array:
	if end_ms <= 0:
		return ["", false]
	var s = ceili((end_ms - Time.get_ticks_msec()) / 1000.0)
	if s <= 0:
		return ["", false]
	var f: Array = texts()["buff_time"]
	var text = f[0] % ((s - 1) / 3600 + 1) if s >= 3600 else (f[1] % ((s - 1) / 60 + 1) if s >= 60 else f[2] % s)
	return [text, s < BUFF_RED_SECONDS]

func _update_buff_times() -> void:
	var d = dlg(BUFF)
	if d == null:
		return
	for i in BUFF_SLOTS:
		var label = d.item("Txt_Time%d" % i) as Label
		if label == null or not label.visible or label.get_meta("buff", null) == null:
			continue
		var r = buff_time_text(int(label.get_meta("buff")[2]))
		d.set_text("Txt_Time%d" % i, r[0])
		label.add_theme_color_override("font_color", Color(1, 0, 0) if r[1] else label.get_meta("color", Color.WHITE))
	if not _buff_hover.is_empty():
		_on_buff_hover(_buff_hover[0], _buff_hover[1])

func _process(delta: float) -> void:
	_place_extra_bars()
	if class_bars != null:
		class_bars.tick(delta)
	if _zone_left > 0.0:
		_zone_left -= delta
		if _zone_left <= 0.0:
			hide_zone()
	_buff_t += delta
	if _buff_t >= BUFF_REFRESH:
		_buff_t = 0.0
		_update_buff_times()

# Gebietsname beim Betreten (world_screen.gd _update_zone, CECWorld::_UpdatePrecinctTopMost -> CDlgZone::ShowDialog)
func show_zone(text: String) -> void:
	var d = dlg(ZONE)
	if d == null:
		return
	d.set_text("Txt_Hint", text)
	d.set_text("Txt_Faction", "")
	for item_name in ["Img_Back", "Txt_Kingdom"]:
		d.show_item(item_name, false)
	_no_mouse(d)
	aui.show_dialog(d)
	_zone_left = ZONE_TIME

func hide_zone() -> void:
	_zone_left = 0.0
	if dlg(ZONE) != null:
		aui.hide_dialog(dlg(ZONE))

func zone_text() -> String:
	var d = dlg(ZONE)
	return str(d.item("Txt_Hint").get("text")) if d != null and d.visible and d.item("Txt_Hint") != null else ""

static func _no_mouse(c: Control) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in c.get_children():
		if k is Control:
			_no_mouse(k)

# Platz-Control: own = Win_Buff Img_Buff<i>, st / debuff = Ziel-Fenster st_<i + 1> / debuff_<i + 1>
func buff_control(kind: String, idx: int) -> Control:
	if kind == "own":
		return dlg(BUFF).item("Img_Buff%d" % idx) if dlg(BUFF) != null else null
	var d = dlg(TARGETS.get(target_kind, ""))
	return d.item("%s_%d" % [kind, idx + 1]) if d != null else null

# Tooltip: Text des Effekts (buff_str) und Restzeit; Sammelplätze listen ihre Effekte mit Restzeit
func _on_buff_hover(kind: String, idx: int) -> void:
	_buff_hover = [kind, idx]
	var c = buff_control(kind, idx)
	if c == null or not c.is_visible_in_tree() or buffs == null:
		hide_tooltip()
		return
	var lines = []
	if c.has_meta("list"):
		for e in _buff_lists.get(str(c.get_meta("list")), []):
			lines.append("%s  %s" % [buffs.title(int(e[0])).replace("[", "[lb]"), buff_time_text(int(e[2]))[0]])
	elif c.has_meta("buff") and c.get_meta("buff") != null: # get_meta mit null als Vorgabe meldet einen Fehler, wenn sie fehlt
		var e: Array = c.get_meta("buff")
		var text = buffs.desc(int(e[0]))
		lines.append(buffs.bbcode(text) if text != "" else str(int(e[0])))
		var left = buff_time_text(int(e[2]))[0]
		if left != "":
			lines.append(texts()["buff_left"] % left)
	if lines.is_empty():
		hide_tooltip()
		return
	show_tooltip("\n".join(lines))

func _on_buff_exit() -> void:
	_buff_hover = []
	hide_tooltip()


# ====================================================
# CHAT (Win_Chat, Win_ChatInfo)
# ====================================================
func _setup_chat() -> void:
	var d = dlg("Chat")
	if d == null:
		return
	_chat_edit = d.item("DEFAULT_Txt_Speech") as LineEdit
	if _chat_edit != null:
		_chat_edit.max_length = Proto.CHAT_MAX
		_chat_edit.gui_input.connect(_on_chat_input)
	var info = dlg("ChatInfo")
	if info != null:
		info.check_item("Btn_Set1", true)
	for short in ["ChatInfo", "ChatInfo2"]:
		var ci = dlg(short)
		var content = ci.item("Txt_Content") if ci != null else null
		if content is RichTextLabel:
			content.scroll_following = true
		var zoom = ci.item("Img_ZoomIn") if ci != null else null
		if zoom is Control:
			zoom.mouse_filter = Control.MOUSE_FILTER_STOP
			zoom.tooltip_text = ""
			zoom.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
			zoom.gui_input.connect(_on_chat_zoom.bind(short))
	# Kanal der Eingabe wie Txt_Speakway des Originals (gameui.stf 441 - 446); Gruppe / Gilde / Legion gibt es noch nicht
	var way = d.item("Txt_Speakway")
	if way is OptionButton:
		way.clear()
		for i in SPEAK_WAYS.size():
			var label = aui.text(441 + i)
			way.add_item(label if label != "" else str(i))
		way.select(0)
	var s = _settings()
	for pair in [["ChatInfo", "chat_size"], ["ChatInfo2", "chat2_size"]]:
		var v = s.value(pair[1])
		if v is Vector2 and v != Vector2.ZERO:
			_chat_set_size(pair[0], v)

func chat_focused() -> bool:
	return _chat_edit != null and _chat_edit.has_focus()

# Tippt der Spieler gerade in ein Textfeld (Chat, Schlüsselwort in Win_Destroy)? Dann keine Tasten fürs Spiel
func text_focused() -> bool:
	if chat_focused():
		return true
	var f = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	return f is LineEdit or f is TextEdit

func open_chat() -> void:
	if _chat_edit != null:
		_chat_edit.grab_focus()

func close_chat() -> void:
	if _chat_edit != null:
		_chat_edit.release_focus()

func _on_chat_input(event: InputEvent) -> void:
	var k = event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
		_chat_edit.accept_event()
		close_chat()

# Senden im gewählten Kanal (Txt_Speakway); "/Name Text" ist eine PN an Name (CDlgChat::DetermineChannelByText), PN ohne Namen geht
# an den letzten Partner; Gruppe / Gilde / Legion gibt es noch nicht
func _send_chat() -> void:
	if _chat_edit == null:
		return
	var text = _chat_edit.text.strip_edges()
	_chat_edit.text = ""
	close_chat()
	if text == "":
		return
	var channel = CH_LOCAL
	var way = dlg("Chat").item("Txt_Speakway") if dlg("Chat") != null else null
	if way is OptionButton and way.selected >= 0 and way.selected < SPEAK_WAYS.size():
		channel = SPEAK_WAYS[way.selected]
	var to = ""
	if text.begins_with("/") and text.find(" ") > 1:
		to = text.substr(1, text.find(" ") - 1)
		text = text.substr(text.find(" ") + 1).strip_edges()
		channel = CH_WHISPER
	elif channel == CH_WHISPER:
		to = whisper_to
	if channel in [CH_TEAM, CH_FACTION, -1]:
		add_system(texts()["no_team"] if channel == CH_TEAM else texts()["no_guild"])
		return
	if channel == CH_WHISPER and to == "":
		add_system(texts()["whisper_who"])
		return
	if text != "":
		say_requested.emit(text, channel, to)

# Nachricht eines Spielers im Verlauf (Kanal CH_LOCAL Sagen, CH_FARCRY Welt, CH_WHISPER PN; to = Empfänger der eigenen PN)
func add_chat(from_name: String, text: String, channel: int = CH_LOCAL, to: String = "") -> void:
	if channel == CH_WHISPER:
		var who = texts()["whisper_to"] % _escape(to) if to != "" else texts()["whisper_from"] % _escape(from_name)
		_add_line("^%s%s: %s" % [CHANNEL_COLOR[CH_WHISPER], who, _escape(text)], channel)
		if to == "":
			whisper_to = from_name
		return
	if CHANNEL_COLOR.has(channel):
		_add_line("^%s[%s] %s: %s" % [CHANNEL_COLOR[channel], _speak_way_name(channel), _escape(from_name), _escape(text)], channel)
		return
	_add_line("^%s%s^%s: %s" % [CHAT_NAME_COLOR, _escape(from_name), CHAT_TEXT_COLOR, _escape(text)], channel)

# Meldung des Spiels (Fehler, Hinweise) rot: Kanal MISC (Reiter System und oben)
func add_system(text: String) -> void:
	_add_line("^%s%s" % [SYSTEM_COLOR, _escape(text)], CH_MISC)

# Hinweis des Spiels in Gelb: Belohnungen, EXP ... MISC; Quests CH_TASK (Reiter Normal und System)
func add_info(text: String, channel: int = CH_MISC) -> void:
	_add_line("^%s%s" % [INFO_COLOR, _escape(text)], channel)

func _speak_way_name(channel: int) -> String:
	var i = SPEAK_WAYS.find(channel)
	return aui.text(441 + i) if i >= 0 else ""

# Verlauf übernehmen (Skin-Wechsel)
func set_chat_lines(lines: Array, log: Array = []) -> void:
	chat_lines = lines.duplicate()
	chat_log = log.duplicate() if not log.is_empty() else lines.map(func(l): return [CH_LOCAL, l, 0])
	_chat_serial = chat_log.size()
	_refresh_chat()

func _add_line(line: String, channel: int = CH_LOCAL) -> void:
	chat_lines.append(line)
	if chat_lines.size() > CHAT_LINES:
		chat_lines = chat_lines.slice(chat_lines.size() - CHAT_LINES)
	_chat_serial += 1
	chat_log.append([channel, line, _chat_serial])
	if chat_log.size() > CHAT_LINES * 3:
		chat_log = chat_log.slice(chat_log.size() - CHAT_LINES * 3)
	if channel in CHAT_TABS[chat_tab] or channel in CHAT_TOP:
		_refresh_chat()

# Zeilen eines Fensters: Reiter (ChatInfo) bzw. oben (ChatInfo2), ohne die geleerten
func chat_view(short: String) -> Array:
	var chans: Array = CHAT_TOP if short == "ChatInfo2" else CHAT_TABS[chat_tab]
	var key = short if short == "ChatInfo2" else "tab%d" % chat_tab
	var from = int(_chat_cleared.get(key, 0))
	var out = chat_log.filter(func(e): return int(e[0]) in chans and int(e[2]) > from).map(func(e): return e[1])
	return out.slice(maxi(0, out.size() - CHAT_LINES))

func _refresh_chat() -> void:
	for short in ["ChatInfo", "ChatInfo2"]:
		var d = dlg(short)
		if d != null:
			d.set_text("Txt_Content", "\n".join(chat_view(short)))

func select_chat_tab(i: int) -> void:
	chat_tab = clampi(i, 0, CHAT_TABS.size() - 1)
	var info = dlg("ChatInfo")
	if info != null:
		info.check_item("Btn_Set%d" % (chat_tab + 1), true)
	_refresh_chat()

# Btn_Clear: das Fenster bzw. den Reiter leeren (CDlgChat::OnCommand_clear)
func clear_chat(short: String) -> void:
	_chat_cleared[short if short == "ChatInfo2" else "tab%d" % chat_tab] = _chat_serial
	_refresh_chat()

# Griff Img_ZoomIn ziehen: Breite nach rechts, Höhe nach oben (unten bleibt bündig); beim Loslassen gespeichert
func _on_chat_zoom(event: InputEvent, short: String) -> void:
	var d = dlg(short)
	if d == null:
		return
	var at = (d.get_parent() as CanvasItem).make_canvas_position_local((event as InputEventMouse).global_position) \
		if event is InputEventMouse else Vector2.ZERO
	var mb = event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			_chat_resize = {"short": short, "from": at, "size": d.size}
		elif not _chat_resize.is_empty():
			_chat_resize = {}
			var s = _settings()
			s.set_value("chat_size" if short == "ChatInfo" else "chat2_size", d.size)
			s.save()
		d.accept_event()
		return
	if event is InputEventMouseMotion and _chat_resize.get("short", "") == short:
		var size: Vector2 = _chat_resize["size"] + Vector2(at.x - _chat_resize["from"].x, _chat_resize["from"].y - at.y)
		_chat_set_size(short, size)
		d.accept_event()

func _chat_set_size(short: String, want: Vector2) -> void:
	var d = dlg(short)
	if d == null:
		return
	var other = dlg("ChatInfo2" if short == "ChatInfo" else "ChatInfo")
	var limit_h = aui.size.y - (other.size.y if other != null else 0.0) - CHAT_GAP - 21.0 - 11.0 # Eingabe, EXP-Balken
	var size = Vector2(clampf(want.x, CHAT_MIN.x, CHAT_MAX_W), clampf(want.y, CHAT_MIN.y, maxf(CHAT_MIN.y, limit_h))).round()
	d.size = size
	d.content.size = size
	var title = d.item("Img_Title")
	var top = 0.0
	if title is Control:
		title.size.x = size.x - 31.0
		top = title.size.y
	var back = d.item("Img_Back")
	if back is Control:
		back.size = Vector2(size.x, size.y - back.position.y)
	var txt = d.item("Txt_Content")
	if txt is Control:
		txt.size = Vector2(size.x - (31.0 if short == "ChatInfo2" else 0.0), size.y - txt.position.y - (3.0 if short == "ChatInfo2" else 0.0))
	var comp = d.item("Img_Compart")
	if comp is Control:
		comp.size.x = size.x - comp.position.x * 2.0
		if short == "ChatInfo2":
			comp.position.y = size.y - comp.size.y
	var zoom = d.item("Img_ZoomIn")
	if zoom is Control:
		zoom.position.x = size.x - zoom.size.x
	_arrange()
	for s in ["ChatInfo", "ChatInfo2"]:
		if dlg(s) != null:
			aui._place(dlg(s))

static func _escape(s: String) -> String:
	return s.replace("^", "^^")


# ====================================================
# SYSTEMMENÜ (Win_Quit)
# ====================================================
func _setup_menu() -> void:
	var d = dlg(MENU)
	if d != null:
		d.show_item("Title_Logout", true)

func menu_open() -> bool:
	return dialogs.has(MENU) and dialogs[MENU].visible


# ====================================================
# EINSTELLUNGEN (Win_SettingSystem, B28)
# ====================================================
func _setup_settings() -> void:
	var d = dlg(SETTINGS)
	if d == null:
		return
	for n in SETTINGS_OFF:
		d.enable_item(n, false)
		var off = d.item(n)
		if off is CanvasItem:
			off.modulate.a = 0.5
	for n in SETTINGS_SLIDERS:
		# Lautstärken 0 - 99, Sichtweite und Schatten je Stufe
		d.set_total(n, Settings.SIGHT_LEVELS if n == "Slider_Range" else (Settings.SHADOW_LEVELS if n == "Slider_Shadow" else 100))
	var flare = d.item("Chk_Sunflare") # Linsenreflex (Einstellung sunflare, lens_flare.gd)
	if flare is BaseButton:
		flare.toggled.connect(func(_on): _on_settings_command("Chk_Sunflare"))
	# Grafik-Schnittstelle: das Original kennt nur DirectX - Beschriftung und Auswahlfeld wie "Auflösung:" / Combo_Full
	var lab = d.item("Control_412802433")
	var combo = d.item("Combo_Full")
	if lab != null and combo is OptionButton:
		var l2: Control = lab.duplicate()
		l2.name = "Lab_Renderer"
		lab.get_parent().add_child(l2)
		l2.position = Vector2(lab.position.x, 448) # in der Zeile "Auto-Routing-Einstellungen", rechts (beide Skins)
		d._items["Lab_Renderer"] = l2
		d.set_text("Lab_Renderer", texts()["renderer"])
		var c2: OptionButton = combo.duplicate()
		c2.name = "Combo_Renderer"
		c2.disabled = false
		c2.modulate = Color.WHITE
		c2.focus_mode = Control.FOCUS_NONE
		combo.get_parent().add_child(c2)
		# Skin 2: Combo_Full ist nur 90 breit ("Vulkan" passt mit dem Pfeil nicht) - breiter, nach links, im Rahmen
		c2.size.x = maxf(combo.size.x, 112.0)
		c2.position = Vector2(minf(combo.position.x, combo.get_parent().size.x - 16.0 - c2.size.x), 445)
		c2.clear()
		c2.add_item("Vulkan")
		c2.add_item("OpenGL")
		d._items["Combo_Renderer"] = c2
		# darunter: Ressourcenmonitor an / aus - Kästchen wie die des Fensters (Vorlage Chk_VerticalSync: nur das Quadrat, der
		# Text steht wie bei "V-Sync" als eigene Beschriftung daneben; ein Klick darauf schaltet auch)
		var chk = d.item("Chk_VerticalSync")
		if chk is BaseButton:
			chk.toggled.connect(func(_on): _on_settings_command("Chk_VerticalSync")) # V-Sync (Einstellung vsync)
			var c3: BaseButton = chk.duplicate(0) # ohne die Verbindungen der Vorlage
			c3.name = "Chk_ResMon"
			c3.disabled = false
			c3.modulate = Color.WHITE
			c3.focus_mode = Control.FOCUS_NONE
			c3.set_pressed_no_signal(false)
			combo.get_parent().add_child(c3)
			# unter "Grafik:", etwas eingerückt (links davon endet "Auto-Routing aus")
			c3.position = Vector2(lab.position.x + 22.0, c2.position.y + c2.size.y + 4.0)
			c3.toggled.connect(func(_on): _on_settings_command("Chk_ResMon"))
			d._items["Chk_ResMon"] = c3
			var l3: Control = lab.duplicate()
			l3.name = "Lab_ResMon"
			lab.get_parent().add_child(l3)
			l3.position = Vector2(c3.position.x + c3.size.x + 4.0, c3.position.y + (c3.size.y - l3.size.y) * 0.5)
			d._items["Lab_ResMon"] = l3
			d.set_text("Lab_ResMon", texts()["resmon"])
			l3.mouse_filter = Control.MOUSE_FILTER_STOP
			l3.gui_input.connect(func(ev):
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					c3.button_pressed = not c3.button_pressed)

	_setup_fps_limit(d)

# Regler "FPS-Limit" (Einstellung fps_limit, Stufen Settings.FPS_LIMITS) in der freien Zeile unter V-Sync / Schockeffekt: das
# Original hat keinen - Beschriftung und Regler wie die Zeile "Wasser" darunter, rechts der Wert
func _setup_fps_limit(d) -> void:
	var lab = d.item("Shadow")
	var sl = d.item("Slider_Shadow")
	var chk = d.item("Chk_Shake")
	if not (lab is Control and sl is Range and chk is Control):
		return
	var y = chk.position.y + 27.0 # Zeilenabstand des Fensters
	var l2: Control = lab.duplicate()
	l2.name = "Lab_FpsLimit"
	lab.get_parent().add_child(l2)
	l2.position = Vector2(lab.position.x, y)
	d._items["Lab_FpsLimit"] = l2
	d.set_text("Lab_FpsLimit", texts()["fps_limit"])
	var s2: Range = sl.duplicate(0) # ohne die Verbindungen der Vorlage
	s2.name = "Slider_FpsLimit"
	s2.min_value = 0
	s2.max_value = Settings.FPS_LIMITS.size() - 1
	s2.step = 1
	s2.focus_mode = Control.FOCUS_NONE
	sl.get_parent().add_child(s2)
	s2.position = Vector2(sl.position.x, y + 4.0)
	s2.size.x = sl.size.x - 6.0 # Platz für "144" am rechten Rand
	s2.value_changed.connect(func(_v): _on_settings_command("Slider_FpsLimit"))
	d._items["Slider_FpsLimit"] = s2
	var dot = d.item("Shadow_0") # Rasterpunkte wie unter den anderen Reglern
	if dot is Control:
		for i in Settings.FPS_LIMITS.size():
			var p: Control = dot.duplicate()
			p.name = "FpsLimit_%d" % i
			dot.get_parent().add_child(p)
			p.position = Vector2(s2.position.x + 5.0 + (s2.size.x - 13.0) * i / (Settings.FPS_LIMITS.size() - 1), s2.position.y + 9.0)
	var l3: Control = lab.duplicate()
	l3.name = "Lab_FpsLimitValue"
	lab.get_parent().add_child(l3)
	l3.position = Vector2(s2.position.x + s2.size.x + 4.0, y)
	d._items["Lab_FpsLimitValue"] = l3
	_fps_limit_label(0)

func _fps_limit_label(fps: int) -> void:
	dlg(SETTINGS).set_text("Lab_FpsLimitValue", str(fps) if fps > 0 else texts()["off"])

func settings_open() -> bool:
	return (dialogs.has(SETTINGS) and dialogs[SETTINGS].visible) or video_settings_open()

func video_settings_open() -> bool:
	return dialogs.has(SETTINGS_VIDEO) and dialogs[SETTINGS_VIDEO].visible

func ui_scale_percent() -> int:
	return clampi(int(_settings().value("ui_scale")), UI_SCALE_MIN, UI_SCALE_MAX)

func _apply_ui_scale() -> void:
	if aui != null:
		aui.set_size_factor(ui_scale_percent() / 100.0)
	equip_compare = bool(_settings().value("equip_compare"))

# Reiter "UI": nur Ausrüstungsvergleich und Oberflächengröße (eigene Zeile aus Kopien von Lab_Show / Slider_Camera)
func _setup_settings_video() -> void:
	var d = dlg(SETTINGS_VIDEO)
	if d == null:
		return
	var lab = d.item("Lab_Show")
	var sl = d.item("Slider_Camera")
	if lab is Control and sl is Range:
		# Zeile: Beschriftung bei x 303 (Spalte "NPC-Name"), Regler, Prozentwert am rechten Rand
		var l2: Control = lab.duplicate()
		l2.name = "Lab_UiScale"
		lab.get_parent().add_child(l2)
		l2.position = Vector2(303, lab.position.y)
		d._items["Lab_UiScale"] = l2
		d.set_text("Lab_UiScale", texts()["ui_scale"])
		var l3: Control = lab.duplicate()
		l3.name = "Lab_UiScaleValue"
		lab.get_parent().add_child(l3)
		d._items["Lab_UiScaleValue"] = l3
		d.set_text("Lab_UiScaleValue", "150 %")
		l3.position = Vector2(d.size.x - 20.0 - l3.size.x, lab.position.y)
		var s2: Range = sl.duplicate(0)
		s2.name = "Slider_UiScale"
		s2.min_value = 0
		s2.max_value = (UI_SCALE_MAX - UI_SCALE_MIN) / UI_SCALE_STEP
		s2.step = 1
		s2.editable = true
		s2.focus_mode = Control.FOCUS_NONE
		sl.get_parent().add_child(s2)
		var x0 = l2.position.x + l2.size.x + 8.0
		s2.position = Vector2(x0, lab.position.y + 4.0)
		s2.size.x = maxf(40.0, l3.position.x - 8.0 - x0)
		s2.value_changed.connect(func(_v): _on_settings_command("Slider_UiScale"))
		d._items["Slider_UiScale"] = s2
	# Ausrüstungsvergleich (Align 2: endet bei x 217): passt die Ersatzschrift nicht zwischen Häkchen und Ende, kleiner
	var lab_cmp = d.item("Lab_EquipCompare") as Label
	var chk_cmp = d.item("Chk_EquipCompare") as Control
	if lab_cmp != null and chk_cmp != null:
		var right = lab_cmp.position.x + lab_cmp.size.x
		var room = right - (chk_cmp.position.x + chk_cmp.size.x + 3.0)
		var fs = lab_cmp.get_theme_font_size("font_size")
		var f = lab_cmp.get_theme_font("font")
		var fs0 = fs
		while fs > 8 and f != null and f.get_string_size(lab_cmp.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
			fs -= 1
		if fs != fs0:
			lab_cmp.add_theme_font_size_override("font_size", fs)
			lab_cmp.reset_size()
			lab_cmp.position.x = right - lab_cmp.size.x
	for n in d._items.keys():
		if (n.begins_with("Chk_") or n.begins_with("Slider_") or n.begins_with("Combo_")) and not n in VIDEO_ON and n != "Slider_UiScale":
			d.enable_item(n, false)
			var off = d.item(n)
			if off is CanvasItem:
				off.modulate.a = 0.5
	var chk = d.item("Chk_EquipCompare")
	if chk is BaseButton:
		chk.toggled.connect(func(_on): _on_settings_command("Chk_EquipCompare"))

func _ui_scale_label(percent: int) -> void:
	var d = dlg(SETTINGS_VIDEO)
	if d != null and d.item("Lab_UiScaleValue") != null:
		d.set_text("Lab_UiScaleValue", "%d %%" % percent)

# Reiter wechseln: das andere Fenster an dieselbe Stelle (wie die Reiter des Originals: CDlgSetting::OnCommand_*)
func _settings_tab(video: bool) -> void:
	var from = dlg(SETTINGS_VIDEO if not video else SETTINGS)
	var to = dlg(SETTINGS_VIDEO if video else SETTINGS)
	if from == null or to == null:
		return
	var at = from.position
	aui.hide_dialog(from)
	aui.show_dialog(to)
	to.move_to(at)
	var b = to.item("Btn_Video" if video else "Btn_System")
	if b is BaseButton:
		b.set_pressed_no_signal(true)

func _settings() -> Settings:
	if settings == null:
		settings = Settings.new("client")
	return settings

func open_settings() -> void:
	var d = dlg(SETTINGS)
	if d == null:
		add_system(texts()["not_yet"])
		return
	var s = _settings()
	_settings_saved = {}
	for k in SETTINGS_KEYS:
		_settings_saved[k] = s.value(k)
	_settings_show(_settings_saved)
	var b = d.item("Btn_System")
	if b is BaseButton:
		b.set_pressed_no_signal(true)
	aui.show_dialog(d)

# revert: gespeicherte Lautstärken wiederherstellen (Verwerfen, Schließen, Esc)
func close_settings(revert: bool) -> void:
	if revert and not _settings_saved.is_empty():
		_apply_audio(_settings_saved)
		sight_changed.emit(int(_settings_saved.get("sight", Settings.DEFAULTS["client"]["sight"])))
		shadow_changed.emit(int(_settings_saved.get("shadow", Settings.DEFAULTS["client"]["shadow"])))
		ResourceMonitor.show_monitor(bool(_settings_saved.get("resmon", false)))
		Renderer.apply_vsync(bool(_settings_saved.get("vsync", true)))
		Renderer.apply_fps_limit(int(_settings_saved.get("fps_limit", 0)))
		LensFlare.enabled = bool(_settings_saved.get("sunflare", true))
		aui.set_size_factor(int(_settings_saved.get("ui_scale", 100)) / 100.0)
		equip_compare = bool(_settings_saved.get("equip_compare", true))
	for short in [SETTINGS, SETTINGS_VIDEO]:
		if dialogs.has(short):
			aui.hide_dialog(dialogs[short])

func _settings_show(v: Dictionary) -> void:
	var d = dlg(SETTINGS)
	d.check_item("Chk_Music", bool(v["music"]))
	d.check_item("Chk_Ambience", bool(v["sound"]))
	for n in SETTINGS_SLIDERS:
		d.set_level(n, int(v[SETTINGS_SLIDERS[n]]))
	var c = d.item("Combo_Renderer")
	if c is OptionButton:
		c.select(maxi(0, RENDERERS.find(str(v["renderer"]))))
	d.check_item("Chk_ResMon", bool(v.get("resmon", false)))
	d.check_item("Chk_VerticalSync", bool(v.get("vsync", true)))
	var limit = int(v.get("fps_limit", 0))
	if not limit in Settings.FPS_LIMITS:
		limit = 0
	d.set_level("Slider_FpsLimit", Settings.FPS_LIMITS.find(limit))
	_fps_limit_label(limit)
	d.check_item("Chk_Sunflare", bool(v.get("sunflare", true)))
	var dv = dlg(SETTINGS_VIDEO)
	if dv != null:
		dv.check_item("Chk_EquipCompare", bool(v.get("equip_compare", true)))
		var pc = clampi(int(v.get("ui_scale", 100)), UI_SCALE_MIN, UI_SCALE_MAX)
		dv.set_level("Slider_UiScale", (pc - UI_SCALE_MIN) / UI_SCALE_STEP)
		_ui_scale_label(pc)
	_settings_enable()

# Häkchen geben ihre Regler frei (CDlgSettingSystem::OnTick)
func _settings_enable() -> void:
	var d = dlg(SETTINGS)
	d.enable_item("Slider_Music", d.is_checked("Chk_Music"))
	d.enable_item("Slider_Ambience", d.is_checked("Chk_Ambience"))
	d.enable_item("Slider_Environment", d.is_checked("Chk_Ambience"))

func settings_values() -> Dictionary:
	var d = dlg(SETTINGS)
	var v = {"music": d.is_checked("Chk_Music"), "sound": d.is_checked("Chk_Ambience")}
	for n in SETTINGS_SLIDERS:
		v[SETTINGS_SLIDERS[n]] = d.get_level(n)
	var c = d.item("Combo_Renderer")
	v["renderer"] = RENDERERS[clampi(c.selected, 0, RENDERERS.size() - 1)] if c is OptionButton else str(_settings_saved.get("renderer", "vulkan"))
	v["resmon"] = d.is_checked("Chk_ResMon") if d.item("Chk_ResMon") != null else bool(_settings_saved.get("resmon", false))
	v["vsync"] = d.is_checked("Chk_VerticalSync") if d.item("Chk_VerticalSync") != null else bool(_settings_saved.get("vsync", true))
	v["fps_limit"] = Settings.FPS_LIMITS[clampi(d.get_level("Slider_FpsLimit"), 0, Settings.FPS_LIMITS.size() - 1)] \
		if d.item("Slider_FpsLimit") != null else int(_settings_saved.get("fps_limit", 0))
	v["sunflare"] = d.is_checked("Chk_Sunflare") if d.item("Chk_Sunflare") != null else bool(_settings_saved.get("sunflare", true))
	var dv = dlg(SETTINGS_VIDEO)
	v["equip_compare"] = dv.is_checked("Chk_EquipCompare") if dv != null and dv.item("Chk_EquipCompare") != null \
		else bool(_settings_saved.get("equip_compare", true))
	v["ui_scale"] = UI_SCALE_MIN + UI_SCALE_STEP * dv.get_level("Slider_UiScale") if dv != null and dv.item("Slider_UiScale") != null \
		else int(_settings_saved.get("ui_scale", 100))
	return v

static func _apply_audio(v: Dictionary) -> void:
	Audio.apply(bool(v["music"]), bool(v["sound"]), int(v["music_vol"]), int(v["sound_vol"]), int(v["env_vol"]))

func _on_settings_command(cmd: String) -> void:
	match cmd:
		"Chk_Music", "Chk_Ambience", "music", "ambience", "environment":
			_settings_enable()
			_apply_audio(settings_values()) # wirkt sofort (MakeChangeNow), gespeichert erst mit Übernehmen
		"range", "Slider_Range":
			sight_changed.emit(settings_values()["sight"]) # wirkt sofort, gespeichert erst mit Übernehmen
		"shadow", "Slider_Shadow":
			shadow_changed.emit(settings_values()["shadow"]) # wirkt sofort, gespeichert erst mit Übernehmen
		"Chk_ResMon":
			ResourceMonitor.show_monitor(settings_values()["resmon"]) # wirkt sofort, gespeichert erst mit Übernehmen
		"Chk_VerticalSync":
			Renderer.apply_vsync(settings_values()["vsync"]) # wirkt sofort, gespeichert erst mit Übernehmen
		"Slider_FpsLimit":
			var limit = int(settings_values()["fps_limit"])
			_fps_limit_label(limit)
			Renderer.apply_fps_limit(limit) # wirkt sofort, gespeichert erst mit Übernehmen
		"Chk_Sunflare":
			LensFlare.enabled = settings_values()["sunflare"] # wirkt sofort, gespeichert erst mit Übernehmen
		"Slider_UiScale":
			var pc = int(settings_values()["ui_scale"])
			_ui_scale_label(pc)
			aui.set_size_factor(pc / 100.0) # wirkt sofort, gespeichert erst mit Übernehmen
		"Chk_EquipCompare":
			equip_compare = settings_values()["equip_compare"] # wirkt sofort, gespeichert erst mit Übernehmen
		"default", "Btn_Default":
			var v = {}
			for k in _settings_saved:
				v[k] = Settings.DEFAULTS["client"][k]
			_settings_show(v)
			_apply_audio(v)
			if v.has("shadow"):
				shadow_changed.emit(int(v["shadow"]))
			ResourceMonitor.show_monitor(bool(v.get("resmon", false)))
			Renderer.apply_vsync(bool(v.get("vsync", true)))
			Renderer.apply_fps_limit(int(v.get("fps_limit", 0)))
			LensFlare.enabled = bool(v.get("sunflare", true))
			aui.set_size_factor(int(v.get("ui_scale", 100)) / 100.0)
			equip_compare = bool(v.get("equip_compare", true))
		"apply", "Btn_Apply":
			save_settings(false)
		"confirm", "Btn_Decide":
			save_settings(true)
		"IDCANCEL", "Btn_Exit", "Btn_Close":
			close_settings(true)
		"systemsetting", "Btn_System":
			_settings_tab(false)
		"videosetting", "Btn_Video":
			_settings_tab(true)
		"gamesetting", "hotkeyssetting", "Btn_Game", "Btn_HotKeys":
			add_system(texts()["not_yet"])
			var shown = dlg(SETTINGS_VIDEO) if video_settings_open() else dlg(SETTINGS)
			var b = shown.item("Btn_Video" if video_settings_open() else "Btn_System")
			if b is BaseButton:
				b.set_pressed_no_signal(true)

# Speichern (Übernehmen / Bestätigen); Grafik-Schnittstelle geändert und nicht die laufende -> fragen, ob jetzt neu starten
# (nur bei einer Änderung: mit --rendering-method gestartet weicht die gespeicherte sonst bei jedem Speichern ab)
func save_settings(close: bool) -> void:
	var v = settings_values()
	var before = str(_settings_saved.get("renderer", v["renderer"]))
	var s = _settings()
	for k in v:
		s.set_value(k, v[k])
	s.save()
	if str(v["renderer"]) != before:
		Renderer.remember(str(v["renderer"]), Renderer.thread_wanted(str(v["renderer"]), bool(s.value("render_thread")))) # nächster Start gleich mit dieser Schnittstelle (renderer.gd)
	_apply_audio(v)
	ResourceMonitor.show_monitor(bool(v["resmon"]))
	Renderer.apply_vsync(bool(v["vsync"]))
	Renderer.apply_fps_limit(int(v["fps_limit"]))
	LensFlare.enabled = bool(v["sunflare"])
	aui.set_size_factor(int(v["ui_scale"]) / 100.0)
	equip_compare = bool(v["equip_compare"])
	_settings_saved = v
	if close:
		close_settings(false)
	if str(v["renderer"]) != before and str(v["renderer"]) != Renderer.current() and aui != null:
		if await aui.message_box(texts()["restart_ask"], AuiManager.MB_YESNO) == "IDYES":
			restart_requested.emit(str(v["renderer"]))

func open_menu() -> void:
	if dialogs.has(MENU):
		aui.show_dialog(dialogs[MENU])

func close_menu() -> void:
	if dialogs.has(MENU):
		aui.hide_dialog(dialogs[MENU])

func _on_command(cmd: String, short: String) -> void:
	if cmd == "Btn_QBVExtra" and BAR_EXTRA.has(short):
		toggle_extra_bars(short)
		return
	if cmd == "Chk_Lock" and short == "QuickBar0":
		set_bars_locked(dlg(short).is_checked("Chk_Lock"))
		return
	match short:
		"Chat":
			if cmd == "speak":
				_send_chat()
		"ChatInfo":
			if cmd.begins_with("Btn_Set") and cmd.substr(7).is_valid_int():
				select_chat_tab(int(cmd.substr(7)) - 1)
			elif cmd == "Btn_Clear":
				clear_chat("ChatInfo")
		QUEST_DES:
			if cmd in ["Btn_Close", "IDCANCEL"]:
				close_des()
		LVUP:
			if cmd in ["Btn_Close", "IDCANCEL"]:
				close_lvup()
			elif cmd.begins_with("Rdo_1_") and cmd.substr(6).is_valid_int():
				lvup_tab = int(cmd.substr(6))
				refresh_lvup()
			elif cmd.begins_with("Btn_") and cmd.substr(4).is_valid_int():
				var i = int(cmd.substr(4)) - 1
				if i >= 0 and i < _lvup_entries.size():
					if _lvup_entries[i].has("custom"):
						free_item_requested.emit(int(_lvup_entries[i]["custom"]))
					else:
						award_task_requested.emit(int(_lvup_entries[i].get("taskid", 0)))
		SKILLS, BASE_SKILLS, "Talent":
			if cmd in ["Btn_Close", "IDCANCEL"]:
				close_window(SKILLS)
			elif _tab_of(cmd) != "":
				select_tab(_tab_of(cmd))
			elif short == SKILLS and cmd.begins_with("Btn_") and cmd.substr(4).is_valid_int():
				_learn_slot(int(cmd.substr(4)) - 1)
		TALENT_HINT:
			if cmd in ["Btn_Close", "IDCANCEL", "IDOK"]:
				aui.hide_dialog(dialogs[TALENT_HINT])
		NEW_SKILLS:
			match cmd:
				"Btn_Close", "IDCANCEL":
					var ids: Array = skill_state["new"].duplicate()
					skills_seen(ids)
					if not ids.is_empty():
						skills_seen_requested.emit(ids)
				"Btn_PageDown":
					_new_page += 1
					refresh_new_skills()
				"Btn_PageUp":
					_new_page = maxi(0, _new_page - 1)
					refresh_new_skills()
		REVIVE:
			if cmd == "Btn_Decide":
				d_revive_enable(false)
				revive_requested.emit()
		INVENTORY:
			if cmd in ["Btn_Close", "IDCANCEL"]:
				close_window(INVENTORY)
			elif cmd in ["Rdo_NormalItem", "Rdo_TaskItem"]:
				inv_tab = "task" if cmd == "Rdo_TaskItem" else "bag"
				set_destroy_mode(false)
				hide_tooltip()
				refresh_inventory()
			elif cmd == "Btn_Destroy":
				set_destroy_mode(not destroy_mode)
		DESTROY:
			if cmd == "Btn_Confirm":
				_confirm_destroy()
			elif cmd in ["Btn_Close", "IDCANCEL"]:
				close_destroy()
		CHARACTER, CHARACTER_DETAIL:
			if cmd in ["Btn_Close", "IDCANCEL"]:
				close_window(CHARACTER)
			elif cmd == "Rdo_Title":
				char_page(CHARACTER)
			elif cmd == "Rdo_Reputation":
				char_page(CHARACTER_DETAIL)
		QUEST:
			if cmd == "abandon" and quest_selected != 0:
				ask_abandon(quest_selected)
			elif cmd in ["IDCANCEL", "Btn_Close"]:
				close_quests()
		QUEST_OPTION, QUEST_MINION_OPTION:
			var id = option_quest
			close_quest_option()
			if cmd == "Btn_Abandon" and id != 0:
				ask_abandon(id)
			elif cmd == "Btn_Info" and id != 0:
				open_quests()
				select_quest(id)
		NPC:
			if cmd == "back":
				_npc_main()
			elif cmd in ["IDCANCEL", "Btn_Close", "Btn_Close2"]:
				close_npc()
		SETTINGS, SETTINGS_VIDEO:
			_on_settings_command(cmd)
		MIDMAP:
			_on_midmap_command(cmd)
		TRANSFER:
			_on_transfer_command(cmd)
		MENU:
			match cmd:
				"Btn_Return":
					close_menu()
					leave_requested.emit()
				"Btn_Quit":
					close_menu()
					quit_requested.emit()
				"Btn_Back", "Btn_Close", "IDCANCEL":
					close_menu()
				"Btn_ChangeUI":
					close_menu()
					skin_requested.emit(3 - skin)
				"Btn_Setting":
					close_menu()
					open_settings()
		"WinMain3":
			if cmd == "Btn_System":
				if menu_open():
					close_menu()
				else:
					open_menu()
			elif cmd == "Btn_Quest":
				toggle_quests()
			elif cmd == "Btn_Inventory":
				toggle_window(INVENTORY)
			elif cmd == "Btn_Character":
				toggle_window(CHARACTER)
			elif cmd == "Btn_Skill":
				toggle_window(SKILLS)
			elif cmd == "Btn_Gift_Lua":
				toggle_lvup()
			elif cmd in MENU_BUTTONS:
				add_system(texts()["not_yet"])


# ====================================================
# NPC-FENSTER (Win_NPC mit Unterdialog Win_NPCContent: Txt_Content, Lst_Main)
# ====================================================
func _setup_npc() -> void:
	var d = dlg(NPC)
	if d == null:
		return
	d.show_item("Btn_Confirm", false)
	var list = d.item("Lst_Main") as ItemList
	if list != null:
		list.item_clicked.connect(_on_npc_click)
		list.item_activated.connect(_on_npc_list)
		list.focus_mode = Control.FOCUS_NONE

func npc_open() -> bool:
	return dialogs.has(NPC) and dialogs[NPC].visible

# NPC-Fenster: Name, Gruß, Einträge [{id, kind, talk, title, icon}]
func open_npc(npc_name: String, hello: String, entries: Array) -> void:
	var d = dlg(NPC)
	if d == null:
		return
	d.set_text("Txt_npc", npc_name)
	_npc_hello = hello
	npc_entries = entries
	_npc_main()
	aui.show_dialog(d)

# Eintrag vorn anfügen (Dienst, den der Server meldet) und die Übersicht neu zeigen, falls sie gerade offen ist
func add_npc_entry(e: Dictionary) -> void:
	npc_entries.push_front(e)
	if npc_open() and _npc_talk.is_empty():
		_npc_main()

func close_npc() -> void:
	if npc_open():
		aui.hide_dialog(dialogs[NPC])
		npc_closed.emit()

# Übersicht: Gruß, Quest-Einträge, "Gespräch beenden"
func _npc_main() -> void:
	var d = dlg(NPC)
	_npc_talk = {}
	npc_task = 0
	d.set_text("Txt_Content", _npc_hello)
	var list = d.item("Lst_Main") as ItemList
	list.clear()
	_npc_options = []
	for e in npc_entries:
		var at = list.add_item(e["title"], e.get("icon"))
		if e.get("grey", false): # sichtbar, aber nicht annehmbar: grau wie CDlgNPC (A3DCOLORRGB(128, 128, 128))
			list.set_item_custom_fg_color(at, NPC_GREY)
		_npc_options.append(["entry", e])
	list.add_item(_end_talk())
	_npc_options.append(["exit"])
	d.show_item("Btn_Back", false)

# Fenster win_id des laufenden Gesprächs (-1 = erstes)
func _npc_window(win_id: int) -> void:
	var wins: Array = _npc_talk.get("windows", [])
	var win = wins[0] if not wins.is_empty() else {}
	for w in wins:
		if int(w["id"]) == win_id:
			win = w
	var d = dlg(NPC)
	d.set_text("Txt_Content", quest_text.call(str(win.get("text", ""))))
	var list = d.item("Lst_Main") as ItemList
	list.clear()
	_npc_options = []
	for o in win.get("options", []):
		list.add_item(_plain(quest_text.call(str(o["text"]))))
		_npc_options.append(["option", o])
	if _npc_options.is_empty():
		list.add_item(_end_talk())
		_npc_options.append(["exit"])
	d.show_item("Btn_Back", true)

# "Gespräch beenden" aus der Texttabelle (503, übersetzt aus gameui.stf: "Bis dann." / "See you." / "Au revoir."; die
# Skin-Tabelle allein hätte "再见。")
func _end_talk() -> String:
	var end = aui.text(STF_END_TALK)
	var re = RegEx.new()
	re.compile("[\\x{3000}-\\x{9fff}]")
	return end if end != "" and re.search(end) == null else texts()["end_talk"]

func _on_npc_click(index: int, _at: Vector2, button: int) -> void:
	if button == MOUSE_BUTTON_LEFT:
		_on_npc_list(index)

func _on_npc_list(index: int) -> void:
	if index < 0 or index >= _npc_options.size():
		return
	var o: Array = _npc_options[index]
	match o[0]:
		"exit":
			close_npc()
		"entry":
			if o[1].get("kind") is String: # Dienst des NPCs (B31b: Teleport)
				npc_service_requested.emit(o[1]["kind"], int(o[1]["id"]))
				return
			_npc_talk = o[1]["talk"]
			npc_task = int(o[1]["id"])
			_npc_window(-1)
		"option":
			var id = int(o[1]["id"])
			var param = int(o[1].get("param", 0))
			if id < 0x80000000:
				_npc_window(id)
			elif id == NPC_GIVE_TASK or id == NPC_COMPLETE_TASK or id == TALK_GIVEUP_TASK:
				npc_option.emit(id, param if param != 0 else npc_task) # die Welt merkt sich dabei den NPC
				close_npc() # wie CDlgNPC: nach dem Befehl zu (kein zweites Mal)
			elif id == TALK_RETURN:
				_npc_main()
			elif id == TALK_EXIT:
				close_npc()
			else:
				add_system(texts()["not_yet"])

# Farbcodes für die Liste entfernen (ItemList kennt keine)
static func _plain(s: String) -> String:
	var re = RegEx.new()
	re.compile("\\^([0-9a-fA-F]{6}|O\\d{3}|[a-zA-Z])")
	return re.sub(s, "", true)


# ====================================================
# QUEST-FENSTER (Win_Quest mit Unterdialog Win_QuestContent)
# ====================================================
func _setup_quest() -> void:
	var d = dlg(QUEST)
	if d == null:
		return
	d.set_text("Title", texts()["quests_title"])
	d.set_text("Lab_Desc", texts()["desc"])
	d.set_text("Title2", map_title)
	var tree = d.item("Tv_Quest") as Tree
	if tree != null:
		tree.item_selected.connect(func(): _show_quest(int(tree.get_selected().get_metadata(0))))
		tree.focus_mode = Control.FOCUS_NONE
		tree.gui_input.connect(_on_quest_tree_input.bind(tree))
	_setup_quest_options()
	var head = d.item("Txt_QuestItem") as RichTextLabel
	if head != null:
		head.meta_clicked.connect(_on_link)
		_watch_links(head)
		head.meta_underlined = false
	for i in 4:
		d.show_item("Img_Item%d" % i, false)
	# Belohnungs-Bilder gibt es noch nicht: die Beschreibung bekommt ihren Platz bis zum Ende des Unterdialogs
	# Sub_QuestContent (abgeschnitten) und rollt mit Mausrad / Leiste
	var content = d.item("Txt_Content")
	var sub = d.item("Sub_QuestContent")
	var bottom = d.item("Img_Item0")
	if content != null and (sub != null or bottom != null):
		content.size.y = (sub.size.y if sub != null else bottom.position.y + bottom.size.y) - content.position.y
	if content is RichTextLabel:
		content.scroll_active = true
		content.mouse_filter = Control.MOUSE_FILTER_STOP # das Mausrad erreicht die Beschreibung

func quest_open() -> bool:
	return dialogs.has(QUEST) and dialogs[QUEST].visible

func toggle_quests() -> void:
	if quest_open():
		close_quests()
	else:
		open_quests()

func close_quests() -> void:
	if quest_open():
		aui.hide_dialog(dialogs[QUEST])

func open_quests() -> void:
	var d = dlg(QUEST)
	if d == null:
		return
	aui.show_dialog(d)
	refresh_quests()

# Liste neu (nach jeder Änderung, solange das Fenster offen ist)
func refresh_quests() -> void:
	var d = dlg(QUEST)
	if d == null or not d.visible:
		return
	quest_list = quest_entries.call()
	d.set_text("Txt_ShuLiang", "%d/%d" % [quest_list.size(), TRACE_MAX])
	var tree = d.item("Tv_Quest") as Tree
	tree.clear()
	var root = tree.create_item()
	var keep = null
	for e in quest_list:
		var it = tree.create_item(root)
		it.set_text(0, _plain(str(e["name"])))
		it.set_custom_color(0, BOOK_TITLE)
		it.set_metadata(0, e["id"])
		if str(e.get("part", "")) != "":
			var sub = tree.create_item(it)
			sub.set_text(0, _plain(str(e["part"])))
			sub.set_metadata(0, e["id"])
		if int(e["id"]) == quest_selected:
			keep = it
	if keep == null and root.get_child_count() > 0:
		keep = root.get_child(0)
	if keep != null:
		keep.select(0)
		_show_quest(int(keep.get_metadata(0)))
	else:
		_show_quest(0)

func _show_quest(id: int) -> void:
	var d = dlg(QUEST)
	quest_selected = id
	var e = {}
	for x in quest_list:
		if int(x["id"]) == id:
			e = x
	_set_rich(d.item("Txt_QuestItem"), _quest_head(e, BOOK_COLORS, true))
	var body = str(e.get("description", ""))
	if str(e.get("award", "")) != "":
		body += "\n\n^%s" % BOOK_COLORS["award"] + _escape(texts()["award"] % e["award"])
	d.set_text("Txt_Content", body)
	_link_markers(d.item("Txt_Content"), BOOK_COLORS["link"])
	d.enable_item("Btn_Abandon", e.get("giveup", false))

# Quest im offenen Quest-Fenster auswählen (CDlgTask::SelectTaskItem, z.B. "Ansehen" im Popup der Verfolgung)
func select_quest(id: int) -> void:
	var tree = dlg(QUEST).item("Tv_Quest") as Tree if dlg(QUEST) != null else null
	if tree == null or tree.get_root() == null:
		return
	for it in tree.get_root().get_children():
		if int(it.get_metadata(0)) == id:
			it.select(0)
			_show_quest(id)
			return

# Aufgeben erst nach Rückfrage (MessageBox "Game_AbortTask", gameui.stf 236), dann an den Server
func ask_abandon(id: int) -> void:
	if aui.has_message_box():
		return
	var ask = aui.text(STF_ABANDON_ASK)
	if await aui.message_box(_plain(ask if ask != "" else texts()["abandon_ask"]), AuiManager.MB_OKCANCEL) == "IDOK":
		quest_abandon_requested.emit(id)


# ====================================================
# POPUPS: Win_QuestOption (Rechtsklick im Quest-Fenster: Verfolgen, Aufgeben, Schließen) und Win_QuestMinionOption
# (Rechtsklick in der Verfolgung: Verfolgung abbrechen, Aufgeben, Ansehen, Schließen) - PopupDialog an der Maus, ein Klick
# daneben schließt. Verfolgen / Verfolgung abbrechen gibt es nur bei manueller Verfolgung (TRACE_MANUAL); wir verfolgen
# alle Quests (wie TRACE_AUTO), daher sind sie wie im Original dann gesperrt.
# ====================================================
func _setup_quest_options() -> void:
	for short in [QUEST_OPTION, QUEST_MINION_OPTION]:
		var d = dlg(short)
		if d == null:
			continue
		d.enable_item("Btn_Focus", false)
		d.enable_item("Btn_Delete", false)

func quest_option_open() -> String:
	for short in [QUEST_OPTION, QUEST_MINION_OPTION]:
		if dialogs.has(short) and dialogs[short].visible:
			return short
	return ""

func open_quest_option(short: String, id: int, at: Vector2) -> void:
	close_quest_option()
	var d = dlg(short)
	if d == null or id == 0:
		return
	option_quest = id
	aui.show_dialog(d)
	# an der Maus (SetPosEx(x, y)), ganz im Bild
	var local = (d.get_parent() as Control).get_global_transform().affine_inverse() * at
	var room = (d.get_parent() as Control).size - d.size
	d.position = Vector2(clampf(local.x, 0.0, maxf(0.0, room.x)), clampf(local.y, 0.0, maxf(0.0, room.y)))

func close_quest_option() -> void:
	for short in [QUEST_OPTION, QUEST_MINION_OPTION]:
		if dialogs.has(short) and dialogs[short].visible:
			aui.hide_dialog(dialogs[short])
	option_quest = 0

func _on_quest_tree_input(event: InputEvent, tree: Tree) -> void:
	var mb = event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	var it = tree.get_item_at_position(mb.position)
	if it != null:
		open_quest_option(QUEST_OPTION, int(it.get_metadata(0)), mb.global_position)
		tree.accept_event()

# Rechtsklick auf eine Zeile der Verfolgung -> ihre Quest
func _on_trace_input(event: InputEvent) -> void:
	var mb = event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	var id = trace_quest_at(mb.position.y)
	if id != 0:
		open_quest_option(QUEST_MINION_OPTION, id, mb.global_position)
		_trace_label.accept_event()

# Quest der Verfolgungszeile auf Höhe y (Pixel im Textfeld, mit Bildlauf) oder 0
func trace_quest_at(y: float) -> int:
	if _trace_label == null or _trace_line_quest.is_empty():
		return 0
	var at = y + _trace_label.get_v_scroll_bar().value
	var found = -1
	for i in mini(_trace_label.get_paragraph_count(), _trace_line_quest.size()):
		if _trace_label.get_paragraph_offset(i) <= at:
			found = i
		else:
			break
	return int(_trace_line_quest[found]) if found >= 0 else 0

# Klick neben ein offenes Popup schließt es (AUI PopupDialog)
func _close_popup_outside(mb: InputEventMouseButton) -> void:
	var short = quest_option_open()
	if short != "" and not dialogs[short].get_global_rect().has_point(mb.position):
		close_quest_option()


# ====================================================
# QUEST-VERFOLGUNG (Win_QuestMinion: Tv_TraceContent, Txt_ShuLiang) UND Win_QuestMinionDes
# ====================================================
# Text mit Links an der Stelle der Baumansicht (gleiche Schrift)
func _setup_trace() -> void:
	var d = dlg("QuestMinion")
	var tree = d.item("Tv_TraceContent") as Control if d != null else null
	if tree == null:
		return
	_trace_label = RichTextLabel.new()
	_trace_label.name = "Verfolgung"
	_trace_label.bbcode_enabled = true
	_trace_label.meta_underlined = false # nur NPC-Links sind unterstrichen ([u])
	_trace_label.position = tree.position
	_trace_label.size = tree.size
	_trace_label.scroll_active = true
	_trace_label.focus_mode = Control.FOCUS_NONE
	_trace_label.mouse_filter = Control.MOUSE_FILTER_PASS
	if tree.has_theme_font_override("font"):
		_trace_label.add_theme_font_override("normal_font", tree.get_theme_font("font"))
	if tree.has_theme_font_size_override("font_size"):
		_trace_label.add_theme_font_size_override("normal_font_size", tree.get_theme_font_size("font_size"))
	_trace_label.add_theme_color_override("default_color", Color(0.92, 0.92, 0.88))
	_trace_label.add_theme_constant_override("outline_size", 3)
	_trace_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_trace_label.meta_clicked.connect(_on_link)
	_watch_links(_trace_label)
	_trace_label.gui_input.connect(_on_trace_input)
	tree.get_parent().add_child(_trace_label)
	tree.visible = false
	var des = dlg(QUEST_DES)
	if des != null:
		for i in 4:
			des.show_item("Img_Item%d" % i, false)
		# Unterdialog (233 x 319) ist auf 215 Pixel Höhe abgeschnitten: Beschreibung bis dahin, rollbar
		var content = des.item("Txt_Content")
		var sub = des.item("Sub_Content")
		if content is RichTextLabel:
			content.size.y = (sub.size.y if sub != null else 215.0) - content.position.y
			content.scroll_active = true
			content.mouse_filter = Control.MOUSE_FILTER_STOP # Mausrad
		var head = des.item("Txt_QuestItem") as RichTextLabel
		if head != null:
			head.meta_clicked.connect(_on_link)
			_watch_links(head)
			head.meta_underlined = false

# entries: quest_data.gd trace() (id, name, part, goal, talk, npc, done)
func set_trace(entries: Array) -> void:
	trace_entries = entries
	var d = dlg("QuestMinion")
	if d == null:
		return
	d.set_text("Txt_ShuLiang", "%d/%d" % [entries.size(), TRACE_MAX])
	if _trace_label == null:
		return
	var lines = PackedStringArray()
	_trace_line_quest = []
	for e in entries:
		var id = int(e["id"])
		var folded = trace_folded.get(id, false)
		lines.append("[url=fold:%d]%s[/url] [url=quest:%d][color=%s]%s[/color][/url]" % [id, "+" if folded else "-", id,
			TRACE_TITLE_HEX, _bb(_plain(str(e["name"])))])
		if not folded:
			if str(e.get("part", "")) != "":
				lines.append("   " + _bb(_plain(str(e["part"]))) + ((" " + texts()["done_mark"]) if e.get("done", false) else ""))
			if str(e.get("goal", "")) != "":
				var where: Array = e.get("where", [])
				lines.append("   " + _goal_bb(e) + ((" (%s)" % _pos_link(where, LINK_COLOR)) if not where.is_empty() else ""))
			if int(e.get("back", 0)) != 0:
				lines.append("   " + _back_bb(e, LINK_COLOR))
		while _trace_line_quest.size() < lines.size():
			_trace_line_quest.append(id)
	_trace_label.text = "\n".join(lines)
	if des_open():
		_show_des(des_quest)

# Für Tests und Anzeige: je Quest [Titel, Teil, Ziel] als Text
func trace_items() -> Array:
	var out = []
	for e in trace_entries:
		var lines = [_plain(str(e["name"]))]
		if str(e.get("part", "")) != "":
			lines.append(_plain(str(e["part"])) + ((" " + texts()["done_mark"]) if e.get("done", false) else ""))
		if str(e.get("goal", "")) != "":
			lines.append(texts()["talk_to"] % e["goal"] if e.get("talk", false) else str(e["goal"]))
		if int(e.get("back", 0)) != 0:
			lines.append(texts()["return_to"] % str(e.get("back_name", "")))
		out.append(lines)
	return out

# Ziel erreicht: "Zurück zu <NPC>" mit grünem NPC-Link (Abgabe-NPC)
func _back_bb(e: Dictionary, link_color: String) -> String:
	var link = "[url=npc:%d][color=%s][u]%s[/u][/color][/url]" % [int(e["back"]), link_color, _bb(_plain(str(e.get("back_name", ""))))]
	return texts()["return_to"].replace("%s", link)

# Ziel als BBCode, NPC als grüner Link
func _goal_bb(e: Dictionary, prefix: bool = false, link_color: String = LINK_COLOR) -> String:
	var goal = str(e.get("goal", ""))
	if goal == "":
		return ""
	var g = _bb(goal)
	if e.get("talk", false):
		var link = "[url=npc:%d][color=%s][u]%s[/u][/color][/url]" % [int(e.get("npc", 0)), link_color, g] if int(e.get("npc", 0)) != 0 else g
		g = texts()["talk_to"].replace("%s", link)
	elif not e.get("goals", []).is_empty(): # Monster / Gegenstände als grüne Links (Autoroute, Z3)
		g = ", ".join(e["goals"].map(func(x): return "[url=%s][color=%s][u]%s[/u][/color][/url]" % [x["link"], link_color, _bb(str(x["text"]))]))
	return texts()["goal"].replace("%s", g) if prefix else g

# Kopf (Titel, Teil, Ziel mit Link) als BBCode für Win_Quest / Win_QuestMinionDes
func _quest_head(e: Dictionary, colors: Dictionary, prefix: bool) -> String:
	if e.is_empty():
		return ""
	var head = "[color=#%s]%s[/color]" % [colors["title"], _bb(_plain(str(e["name"])))]
	if str(e.get("part", "")) != "":
		head += "\n[color=#%s]%s[/color]" % [colors["part"], _bb(_plain(str(e["part"])))]
	if str(e.get("goal", "")) != "":
		head += "\n[color=#%s]%s[/color]" % [colors["goal"], _goal_bb(e, prefix, colors.get("link", LINK_COLOR))]
	if int(e.get("back", 0)) != 0:
		head += "\n[color=#%s]%s[/color]" % [colors["goal"], _back_bb(e, colors.get("link", LINK_COLOR))]
	return head

func _set_rich(c, bbcode: String) -> void:
	if c is RichTextLabel:
		c.text = bbcode

static func _bb(s: String) -> String:
	return s.replace("[", "[lb]")

# Koordinaten-Link [x, y, z, Welt, Name] als BBCode
static func _pos_link(p: Array, color: String) -> String:
	return "[url=pos:%s,%s,%s,%d:%s][color=%s][u]%s[/u][/color][/url]" % [p[0], p[1], p[2], int(p[3]), str(p[4]).uri_encode(), color,
		_bb(str(p[4]))]

# Marken von quest_data.gd format_text (Koordinaten-Links) im fertigen BBCode eines Textfelds ersetzen
func _link_markers(c, color: String) -> void:
	if not c is RichTextLabel or not c.text.contains("\uE000"):
		return
	var re = RegEx.new()
	re.compile("\uE000([^\uE001]*)\uE001([^\uE002]*)\uE002")
	var out = c.text
	for m in re.search_all(c.text):
		var n = m.get_string(1).split(",")
		if n.size() < 4:
			continue
		out = out.replace(m.get_string(0), _pos_link([n[0].to_float(), n[1].to_float(), n[2].to_float(), n[3].to_int(),
			m.get_string(2)], color))
	c.text = out
	if not c.meta_clicked.is_connected(_on_link):
		c.meta_clicked.connect(_on_link)
		c.meta_underlined = false
		_watch_links(c)

# Zeiger über einem Link (NPC / Monster / Gegenstand / Koordinate): Hand wie CDlgBase::OnEventMap (GetLinkItem ->
# RES_CUR_HAND); world_screen.gd fragt link_hovered beim Setzen des Zeigers (GUI-Fahrplan G2)
var link_hovered = false

func _watch_links(c: RichTextLabel) -> void:
	if c.has_meta("link_watch"):
		return
	c.set_meta("link_watch", true)
	c.meta_hover_started.connect(_on_link_hover.bind(true).unbind(1))
	c.meta_hover_ended.connect(_on_link_hover.bind(false).unbind(1))
	c.mouse_exited.connect(_on_link_hover.bind(false))
	c.visibility_changed.connect(_on_link_hover.bind(false))

func _on_link_hover(on: bool) -> void:
	link_hovered = on

func _on_link(meta) -> void:
	var m = str(meta)
	var id = m.get_slice(":", 1).to_int()
	if m.begins_with("npc:"):
		route_npc_requested.emit(id)
	elif m.begins_with("mon:") or m.begins_with("item:"):
		target_route_requested.emit(m.get_slice(":", 0), id, m.get_slice(":", 2).to_int())
	elif m.begins_with("pos:"):
		var parts = m.substr(4).split(":", true, 1)
		var n = parts[0].split(",")
		if n.size() >= 4:
			pos_route_requested.emit(Vector3(n[0].to_float(), n[1].to_float(), n[2].to_float()), n[3].to_int(),
				parts[1].uri_decode() if parts.size() > 1 else "")
	elif m.begins_with("fold:"):
		trace_folded[id] = not trace_folded.get(id, false)
		set_trace(trace_entries)
	elif m.begins_with("quest:"):
		if des_open() and des_quest == id:
			close_des()
		else:
			open_des(id)

func des_open() -> bool:
	return dialogs.has(QUEST_DES) and dialogs[QUEST_DES].visible

func close_des() -> void:
	if des_open():
		aui.hide_dialog(dialogs[QUEST_DES])

# Beschreibung einer Quest links neben der Verfolgung (CDlgTask::OnEventLButtonDown_Trace)
func open_des(id: int) -> void:
	var d = dlg(QUEST_DES)
	var minion = dlg("QuestMinion")
	if d == null or minion == null:
		return
	# rechts bündig wie die Verfolgung: linke Kante der Verfolgung = rechte Kante der Beschreibung
	var x = minion.layout_pos.x - int(minion.size.x) if minion.layout_pos.x < -1 else maxi(0, int(minion.position.x - d.size.x))
	d.layout_pos = Vector2i(x, maxi(0, int(minion.position.y)))
	_show_des(id)
	aui.show_dialog(d)

func _show_des(id: int) -> void:
	var d = dlg(QUEST_DES)
	des_quest = id
	var e = {}
	for x in quest_entries.call():
		if int(x["id"]) == id:
			e = x
	if e.is_empty():
		close_des()
		return
	_set_rich(d.item("Txt_QuestItem"), _quest_head(e, BOOK_COLORS, true)) # auch Pergament
	var body = str(e.get("description", ""))
	if str(e.get("award", "")) != "":
		body += "\n\n^%s" % BOOK_COLORS["award"] + _escape(texts()["award"] % e["award"])
	d.set_text("Txt_Content", body)
	_link_markers(d.item("Txt_Content"), BOOK_COLORS["link"])


# ====================================================
# TASTEN -> true, wenn verbraucht
# ====================================================
# Mausrad über der Liste des K-Fensters: scrollen (statt die Kamera zu zoomen)
func _input(event: InputEvent) -> void:
	var mb = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		_close_popup_outside(mb)
	if mb == null or not mb.pressed or not mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		return
	var d = dlg(SKILLS)
	var sub = d.item("Sub_Skill") if d != null and d.visible else null
	if sub != null and sub.get_global_rect().has_point(mb.position):
		_scroll_view(-VIEW_ROW * 0.5 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else VIEW_ROW * 0.5)
		get_viewport().set_input_as_handled()

func handle_key(k: InputEventKey) -> bool:
	if aui.has_message_box():
		return false
	match k.keycode:
		KEY_Q:
			if not text_focused():
				toggle_quests()
				return true
		KEY_B:
			if not text_focused():
				toggle_window(INVENTORY)
				return true
		KEY_C:
			if not text_focused():
				toggle_window(CHARACTER)
				return true
		KEY_K:
			if not text_focused():
				toggle_window(SKILLS)
				return true
		KEY_M:
			if not text_focused():
				toggle_midmap()
				return true
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0:
			if not text_focused() and not k.ctrl_pressed and not k.alt_pressed:
				var id = skill_at("bar0", 9 if k.keycode == KEY_0 else k.keycode - KEY_1)
				if id != 0:
					skill_use_requested.emit(id)
				return true
		KEY_ENTER, KEY_KP_ENTER:
			if not text_focused():
				open_chat()
				return true
		KEY_ESCAPE:
			if quest_option_open() != "":
				close_quest_option()
			elif destroy_open():
				close_destroy()
			elif destroy_mode:
				set_destroy_mode(false)
			elif chat_focused():
				close_chat()
			elif npc_open():
				close_npc()
			elif transfer_open():
				close_transfer()
			elif quest_open():
				close_quests()
			elif window_open(INVENTORY) or window_open(CHARACTER) or window_open(SKILLS):
				close_window(INVENTORY)
				close_window(CHARACTER)
				close_window(SKILLS)
			elif des_open():
				close_des()
			elif midmap_open():
				close_midmap()
			elif settings_open():
				close_settings(true)
			elif menu_open():
				close_menu()
			elif target_shown():
				target_requested.emit(0)
			else:
				open_menu()
			return true
	return false


# ====================================================
# SHYLIAS MARKT (Win_LvupAward, Z5)
# ====================================================
func lvup_open() -> bool:
	return dialogs.has(LVUP) and dialogs[LVUP].visible

func toggle_lvup() -> void:
	if lvup_open():
		close_lvup()
	else:
		open_lvup(LVUP_OPEN_TAB)

func open_lvup(tab: int) -> void:
	var d = dlg(LVUP)
	if d == null:
		return
	if _lvup == null:
		_load_lvup()
	lvup_tab = tab
	aui.show_dialog(d)
	refresh_lvup()

func close_lvup() -> void:
	if lvup_open():
		aui.hide_dialog(dialogs[LVUP])
		hide_tooltip()

# Einträge und Texte aus den Lua-Skripten der Sprache (einmal, ~0,15 s)
func _load_lvup() -> void:
	_lvup = {"tables": {}, "tabs": {}, "btn": {}}
	var files = load(FILES).new(_data_root)
	var dir = ""
	for base in [language + "/script", "resources/" + language + "/script"]:
		if files.resolve(base) != "":
			dir = files.resolve(base)
			break
	var lua = load(LUA).new(files)
	var p = files.resolve("designer_string.lua", dir) if dir != "" else ""
	var err = lua.run_file(p) if p != "" else "designer_string.lua fehlt"
	# gameui.lua: GameUI = UIManTemplate:new({...}) - ohne Oberflächen-Laufzeit genügt die übergebene Tabelle
	lua.globals["UIManTemplate"] = {"new": func(a): return [a[1] if a.size() > 1 else {}]}
	var g = files.resolve("interfaces/gameui.lua", dir) if dir != "" else ""
	if err == "":
		err = lua.run_file(g) if g != "" else "interfaces/gameui.lua fehlt"
	if err != "":
		warnings.append("Shylias Markt: " + err)
	for n in LVUP_TABS:
		var t = lua.value("GameUI.Var.LvupItemAward.Rdo_1.Table_%d" % n)
		var list = []
		if t is Dictionary:
			var keys = t.keys().filter(func(k): return k is int)
			keys.sort()
			for k in keys:
				if t[k] is Dictionary:
					list.append((t[k] as Dictionary).duplicate())
		if n == LVUP_FREE_TAB: # eigene Gratis-Gegenstände (Trank der Vollendung) ans Ende
			for id in CustomItems.free_ids():
				list.append({"Name": CustomItems.text(id, "name", language), "itemid": id, "Num": 1,
					"Price": CustomItems.text(id, "price", language), "level": 1, "other": CustomItems.text(id, "count", language),
					"warning": CustomItems.text(id, "limit", language), "custom": id})
		if n == CustomItems.FREE_POTION_TAB: # Gratis-Lebens- und -Manatrank, Stufe nach der Figur (refresh_lvup)
			for kind in ["hp", "mp"]:
				list.append({"potion": kind})
		_lvup["tables"][n] = list
		var label = lua.value("DESIGNER_STRING_TABLE.Gift_Rdo1_Table_String_%d" % n)
		if label != null:
			_lvup["tabs"][n] = str(label)
	for e in [[2, "TASK_AWARD_BTN_1_2"], [4, "MYKINGDOM_BTN1_OTHER"], [1, "MYKINGDOM_BTN2_0"]]:
		var v = lua.value("DESIGNER_STRING_TABLE." + e[1])
		_lvup["btn"][e[0]] = str(v) if v != null else ""
	lua.close()

func refresh_lvup() -> void:
	var d = dlg(LVUP)
	if d == null or not d.visible or _lvup == null:
		return
	for n in LVUP_TABS:
		var r = "Rdo_1_%d" % n
		if _lvup["tabs"].has(n):
			d.set_text(r, _lvup["tabs"][n])
		var rb = d.item(r)
		if rb is BaseButton:
			(rb as BaseButton).set_pressed_no_signal(n == lvup_tab)
	var r1 = d.item("Rdo_1")
	if r1 is BaseButton:
		(r1 as BaseButton).set_pressed_no_signal(true)
	_lvup_entries = _lvup["tables"].get(lvup_tab, [])
	for e in _lvup_entries:
		if e.has("potion"):
			_fill_potion_entry(e)
	for i in LVUP_SLOTS:
		var n = i + 1
		var e: Dictionary = _lvup_entries[i] if i < _lvup_entries.size() else {}
		for k in LVUP_ITEMS:
			d.show_item(k + str(n), not e.is_empty())
		d.show_item("Img_%d" % n, false)
		if e.is_empty():
			continue
		var id = int(e.get("itemid", 0))
		d.set_text("Name_%d" % n, _plain(str(e.get("Name", ""))))
		d.set_text("Price_%d" % n, _plain(str(e.get("Price", ""))))
		d.set_text("Level_%d" % n, str(e.get("level", "")))
		d.set_text("Other_%d" % n, _plain(str(e.get("other", ""))))
		d.set_text("Warning_%d" % n, _plain(str(e.get("warning", ""))))
		d.set_image("Img_icon_%d" % n, items.icon(id) if items != null and id != 0 else null)
		var icon = d.item("Img_icon_%d" % n)
		if icon != null and items != null and id != 0:
			icon.tooltip_text = "%s x%d" % [_plain(str(items.info(id)["name"])), maxi(1, int(e.get("Num", 1)))]
		var state = 2 if e.has("custom") else int(award_state.call(int(e.get("taskid", 0)))) # gratis: immer zu haben
		d.enable_item("Btn_%d" % n, state == 2)
		d.set_text("Btn_%d" % n, str(_lvup["btn"].get(state if state in [2, 4] else 1, "")))
	var essence = items.info(ESSENCE)["name"] if items != null else "Essenz"
	d.set_text("Warning", "%s: %d" % [_plain(str(essence)), int(item_count.call(ESSENCE))])


# Gratis-Trank im Markt (custom_items.gd FREE_POTIONS): der stärkste, den die Figur schon trinken darf
func _fill_potion_entry(e: Dictionary) -> void:
	var level = int(stats.get("level", me.get("level", 1)))
	var id = CustomItems.potion_for(str(e["potion"]), level)
	var lv = 1
	for t in CustomItems.FREE_POTIONS.get(str(e["potion"]), []):
		if int(t[1]) == id:
			lv = int(t[0])
	e["itemid"] = id
	e["custom"] = id
	e["Num"] = CustomItems.FREE_POTION_COUNT
	e["Name"] = str(items.info(id)["name"]) if items != null else str(id)
	e["level"] = lv
	e["Price"] = CustomItems.potion_text("price", language)
	e["other"] = CustomItems.potion_text("count", language) % CustomItems.FREE_POTION_COUNT
	e["warning"] = CustomItems.potion_text("limit", language)


# ====================================================
# INVENTAR (Win_Inventory) UND CHARAKTER (Win_Character)
# ====================================================
func window_open(short: String) -> bool:
	if short == SKILLS:
		return skill_page() != null # K: eines seiner Fenster (Reiter)
	if short == CHARACTER:
		return char_shown() != null # C: eine seiner Seiten
	return dialogs.has(short) and dialogs[short].visible

func toggle_window(short: String) -> void:
	if window_open(short):
		close_window(short)
	else:
		open_window(short)

func open_window(short: String) -> void:
	var d = dlg(short)
	if d == null:
		return
	if short == SKILLS:
		if skill_tab in ["talent", "soul"] and (int(stats.get("level", 1)) < TALENT_LEVEL or _talent_dialog() == null):
			skill_tab = "class"
		var page = _page_for(skill_tab)
		aui.show_dialog(page if page != null else d)
		_check_tab(skill_tab)
		_refresh_basic_icons()
		refresh_skills()
		return
	aui.show_dialog(d)
	if short == CHARACTER:
		_check_char_tabs(d, CHARACTER)
		refresh_character()
	elif short == SKILLS:
		refresh_skills()
	else:
		refresh_inventory()

func close_window(short: String) -> void:
	if short == SKILLS:
		for page in [dlg(SKILLS), dlg(BASE_SKILLS), _talent_dlg, dlg(TALENT_HINT)]:
			if page != null and page.visible:
				aui.hide_dialog(page)
		hide_tooltip()
		return
	if short == INVENTORY and destroy_mode:
		set_destroy_mode(false) # Zerstören-Modus endet mit dem Inventar (Zeiger zurück)
	if short == CHARACTER:
		for page in [dlg(CHARACTER), dlg(CHARACTER_DETAIL)]:
			if page != null and page.visible:
				aui.hide_dialog(page)
		hide_tooltip()
		return
	if window_open(short):
		aui.hide_dialog(dialogs[short])
		hide_tooltip()

func class_name_of(c: int) -> String:
	return str(_login_strings.get(STF_CLASS + c, c))

func _setup_inventory() -> void:
	var d = dlg(INVENTORY)
	if d == null:
		return
	for item_name in d._items:
		var n = String(item_name)
		if n.begins_with("ItemNewGfx_") or n.begins_with("Img_Enhance") or n.to_lower().contains("fashdress"):
			d.show_item(n, false)
	for i in BAG_SLOTS:
		var c = d.item("Item_%02d" % i)
		if c != null:
			_prep_slot(c, "bag", i)
	var rdo = d.item("Rdo_NormalItem")
	if rdo is BaseButton:
		rdo.button_pressed = true
	var destroy = d.item("Btn_Destroy")
	if destroy != null:
		destroy.set_drag_forwarding(Callable(), func(_at, data): return data is Dictionary and data.get("kind", "") == "bag",
			func(_at, data): _drag_item = -1; ask_destroy(int(data["idx"])))
	var dd = dlg(DESTROY)
	var edit = dd.item("Edt_Input") if dd != null else null
	if edit is LineEdit:
		edit.text_submitted.connect(func(_t): _confirm_destroy())
		edit.gui_input.connect(_on_destroy_input)

func _setup_character() -> void:
	for short in [CHARACTER, CHARACTER_DETAIL]:
		var d = dlg(short)
		if d == null:
			continue
		for item_name in d._items:
			var n = String(item_name)
			if n.to_lower().contains("fashdress") or n.begins_with("Edt_Stone_") or n.begins_with("Prgs_Stone_") or n.begins_with("Txt_Grade") \
					or n.begins_with("Img_Enhance"):
				d.show_item(n, false)
		for i in EQUIP_SLOTS:
			var c = d.item("Equip_%02d" % i)
			if c != null and c.size.x > 4.0 and c.position.x >= 0.0 and c.position.x < d.size.x:
				_prep_slot(c, "equip", i)
		_check_char_tabs(d, short)

# Reiter der beiden Seiten: auf Win_Character ist Rdo_Title gedrückt, auf Win_CharacterDetail Rdo_Reputation
func _check_char_tabs(d, short: String) -> void:
	for r in [["Rdo_Title", CHARACTER], ["Rdo_Reputation", CHARACTER_DETAIL]]:
		if d.item(r[0]) is BaseButton:
			(d.item(r[0]) as BaseButton).set_pressed_no_signal(r[1] == short)

# Offene Seite des Charakters (Win_Character / Win_CharacterDetail) oder null
func char_shown():
	for short in [CHARACTER, CHARACTER_DETAIL]:
		if dialogs.has(short) and dialogs[short].visible:
			return dialogs[short]
	return null

# Seite wechseln wie CDlgCharacter::OnCommand_Page: die andere Seite an derselben Stelle zeigen, diese ausblenden
func char_page(short: String) -> void:
	var from = char_shown()
	var to = dlg(short)
	if to == null or from == to:
		if to != null:
			_check_char_tabs(to, short)
		return
	if from != null:
		to.layout_pos = from.layout_pos
		aui.hide_dialog(from)
	aui.show_dialog(to)
	if from != null:
		to.position = from.position
	_check_char_tabs(to, short)
	hide_tooltip()
	refresh_character()

# Platz vorbereiten: Symbol, Anzahl, Sperre; Maus (Rechtsklick, Tooltip, Ziehen)
func _prep_slot(c: Control, kind: String, idx: int) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	var icon = TextureRect.new()
	icon.name = "Symbol"
	icon.size = c.size
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_SCALE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(icon)
	var count = Label.new()
	count.name = "Anzahl"
	count.size = c.size - Vector2(3, 1)
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	count.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	count.add_theme_font_size_override("font_size", 11)
	count.add_theme_constant_override("outline_size", 3)
	count.add_theme_color_override("font_outline_color", Color.BLACK)
	count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(count)
	var lock = ColorRect.new()
	lock.name = "Sperre"
	lock.size = c.size
	lock.color = SLOT_LOCKED
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.visible = false
	c.add_child(lock)
	c.gui_input.connect(_on_slot_input.bind(kind, idx))
	c.mouse_entered.connect(_on_slot_hover.bind(kind, idx))
	c.mouse_exited.connect(hide_tooltip)
	c.set_drag_forwarding(_slot_drag.bind(kind, idx), _slot_can_drop.bind(kind, idx), _slot_drop.bind(kind, idx))

func _slot_control(kind: String, idx: int) -> Control:
	var d = dlg(INVENTORY) if kind == "bag" else (char_shown() if char_shown() != null else dlg(CHARACTER))
	return d.item(("Item_%02d" if kind == "bag" else "Equip_%02d") % idx) if d != null else null

func _set_slot(c: Control, id: int, count: int, locked: bool) -> void:
	if c == null or c.get_node_or_null("Symbol") == null:
		return
	(c.get_node("Symbol") as TextureRect).texture = items.icon(id) if id != 0 and items != null else null
	(c.get_node("Anzahl") as Label).text = str(count) if count > 1 else ""
	c.get_node("Sperre").visible = locked
	c.set_meta("item", id)

# Inventar vom Server ({size, bag: [[Platz, ID, Anzahl]], equip: [[Platz, ID]]})
func set_inventory(state: Dictionary) -> void:
	var bag = {}
	for e in state.get("bag", []):
		bag[int(e[0])] = [int(e[1]), int(e[2])]
	var equip = {}
	for e in state.get("equip", []):
		equip[int(e[0])] = int(e[1])
	var task = {}
	for e in state.get("task", []):
		task[int(e[0])] = [int(e[1]), int(e[2])]
	var equip_changed = equip != inventory.get("equip", {})
	inventory = {"size": int(state.get("size", 24)), "bag": bag, "equip": equip, "task": task,
		"task_size": int(state.get("task_size", 20))}
	if equip_changed and portrait != null and portrait.model != null:
		portrait.set_equipment(equip_models.call(equip))
	refresh_inventory()
	refresh_lvup()
	refresh_character()

func bag_items() -> Array:
	var out = []
	var keys = inventory["bag"].keys()
	keys.sort()
	for pos in keys:
		out.append([pos, inventory["bag"][pos][0], inventory["bag"][pos][1]])
	return out

# Plätze des gezeigten Reiters: Tasche oder Quest-Tasche (CDlgInventory m_nShowIvtrItem)
func shown_pack() -> Dictionary:
	return inventory["task"] if inv_tab == "task" else inventory["bag"]

func refresh_inventory() -> void:
	var d = dlg(INVENTORY)
	if d == null:
		return
	var pack = shown_pack()
	var size = int(inventory["task_size"]) if inv_tab == "task" else int(inventory["size"])
	for i in BAG_SLOTS:
		var e = pack.get(i, [0, 0])
		_set_slot(d.item("Item_%02d" % i), e[0], e[1], i >= size)
	d.set_text("Txt_BagNum", "%d/%d" % [inventory["bag"].size(), inventory["size"]])
	d.show_item("Txt_BagNum", inv_tab == "bag") # nur beim Reiter Normal (UpdateItems: m_pTxt_BagNum->Show)
	for row in [["Txt_Money%d", "money"], ["Txt_BindMoney%d", "bind_money"]]: # Gold- und Seelenmünzen (Z4)
		var m = int(stats.get(row[1], 0))
		d.set_text(row[0] % 3, str(m % 100))
		d.set_text(row[0] % 2, str((m / 100) % 100))
		d.set_text(row[0] % 1, str((m / 10000) % 100))
		d.set_text(row[0] % 0, str(m / 1000000))

func refresh_character() -> void:
	var races: Array = texts()["races"]
	var female = int(me.get("gender", 0)) == 1
	var a: Dictionary = stats.get("attr", {})
	for short in [CHARACTER, CHARACTER_DETAIL]:
		var d = dlg(short)
		if d == null:
			continue
		for i in EQUIP_SLOTS:
			var c = d.item("Equip_%02d" % i)
			if c != null and c.has_node("Symbol"):
				_set_slot(c, int(inventory["equip"].get(i, 0)), 1, false)
		d.show_item("Img_Male", not female)
		d.show_item("Img_Female", female)
		d.set_text("Txt_Name", str(me.get("name", stats.get("name", ""))))
		d.set_text("Txt_Race", races[clampi(int(me.get("race", 1)), 0, races.size() - 1)])
		d.set_text("Txt_Prof1", texts()["prof_level"] % [class_name_of(int(stats.get("class", me.get("class", 0)))), int(stats.get("level", 1))])
		d.set_frame("Img_Prof", int(stats.get("class", 1)) - 1)
	var d = dlg(CHARACTER)
	if d != null:
		d.set_text("Txt_Hp", "%d/%d" % [int(stats.get("hp", 0)), int(stats.get("max_hp", 0))])
		d.set_text("Txt_Mp", "%d/%d" % [int(stats.get("mp", 0)), int(stats.get("max_mp", 0))])
		var dmg: Array = a.get("dmg", [0, 0])
		d.set_text("Txt_Damage", "%d-%d" % [int(dmg[0]), int(dmg[1])])
		d.set_text("Txt_Defense", str(int(a.get("def", 0))))
		d.set_text("Txt_Definition", str(int(a.get("hit", 0))))
		d.set_text("Txt_Evade", str(int(a.get("eva", 0))))
		d.set_text("Txt_Block", "0")
		d.set_text("Txt_BlockDef", "0")
		d.set_text("Txt_Critical", "%.1f%%" % float(a.get("crit", 0.0)))
		d.set_text("Txt_CriticalDamage", "%d%%" % int(a.get("crit_dmg", 0)))
		d.set_text("Txt_DesCritical", "%.1f%%" % float(a.get("anti_crit", 0.0)))
		d.set_text("Txt_DesCriticalDamage", "%.1f%%" % float(a.get("anti_crit_dmg", 0.0)))
	var dd = dlg(CHARACTER_DETAIL)
	if dd != null:
		var mas: Array = a.get("mas", [])
		var res: Array = a.get("res", [])
		for i in 8:
			dd.set_text("Txt_Mas%02d" % i, str(int(mas[i])) if i < mas.size() else "0")
			var r = int(res[i]) if i < res.size() else 0
			dd.set_text("Txt_Res%02d" % i, str(r))
			dd.set_color("Txt_Res%02d" % i, RES_RED if r < 0 else Color.WHITE) # self_modulate: weiß = Farbe des XML

func _on_slot_input(event: InputEvent, kind: String, idx: int) -> void:
	var mb = event as InputEventMouseButton
	if mb == null or not mb.pressed or (kind == "bag" and inv_tab == "task"): # Quest-Tasche: nur ansehen
		return
	if destroy_mode:
		if mb.button_index == MOUSE_BUTTON_LEFT and kind == "bag" and inventory["bag"].has(idx):
			set_destroy_mode(false)
			ask_destroy(idx)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			set_destroy_mode(false)
		return
	if mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	if kind == "bag" and inventory["bag"].has(idx):
		use_requested.emit(idx)
	elif kind == "equip" and inventory["equip"].has(idx):
		unequip_requested.emit(idx, -1)
	hide_tooltip()

func _slot_drag(_at: Vector2, kind: String, idx: int):
	var id = int(inventory["bag"].get(idx, [0, 0])[0]) if kind == "bag" else int(inventory["equip"].get(idx, 0))
	if id == 0 or (kind == "bag" and inv_tab == "task"):
		return null
	var pv = TextureRect.new()
	pv.texture = items.icon(id) if items != null else null
	pv.size = Vector2(36, 36)
	pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pv.stretch_mode = TextureRect.STRETCH_SCALE
	pv.modulate.a = 0.8
	_drag_preview(_slot_control(kind, idx), pv)
	hide_tooltip()
	_drag_item = idx if kind == "bag" else -1
	return {"kind": kind, "idx": idx, "id": id}

func _slot_can_drop(_at: Vector2, data, kind: String, idx: int) -> bool:
	if not data is Dictionary or not data.has("kind"):
		return false
	if kind == "bag":
		return inv_tab == "bag" and idx < inventory["size"] and not (data["kind"] == "bag" and data["idx"] == idx)
	return data["kind"] == "bag" and items != null and items.info(int(data["id"]))["equip"] \
		and (int(items.info(int(data["id"])).get("mask", 0)) & (1 << idx)) != 0

func _slot_drop(_at: Vector2, data, kind: String, idx: int) -> void:
	if kind == "bag":
		if data["kind"] == "bag":
			move_item_requested.emit(int(data["idx"]), idx)
		else:
			unequip_requested.emit(int(data["idx"]), idx)
	else:
		equip_requested.emit(int(data["idx"]))

# ====================================================
# FERTIGKEITEN (K: Win_Skill mit Reitern und der Liste Sub_Skill, Win_BaseSkill Grundlagen, Talentbaum der Klasse,
# Win_Talent00 Hinweis; Win_NewSKill; Schnellleisten Win_QuickBar0 / 1)
# ====================================================
func _setup_skills() -> void:
	var d = dlg(SKILLS)
	if d != null:
		while d.item("Skill_%d" % (_view_slots + 1)) != null:
			_view_slots += 1
		for i in _view_slots:
			var btn = d.item("Btn_%d" % (i + 1))
			if btn != null:
				btn.mouse_entered.connect(_on_learn_hover.bind(i))
				btn.mouse_exited.connect(hide_tooltip)
			for k in ["Name_%d", "Lv_%d", "Txt_%d", "Back_%d"]:
				var l = d.item(k % (i + 1))
				if l != null:
					l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var nm = d.item("Name_%d" % (i + 1)) as Label
			if nm != null: # lange Namen enden mit "…" vor der nächsten Spalte (eine Zeile)
				nm.autowrap_mode = TextServer.AUTOWRAP_OFF
				nm.clip_text = true
				nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				nm.size.x = 96
	for kind in ["skill", "new"] + range(BAR_DIALOGS.size()).map(func(b): return "bar%d" % b):
		for i in {"skill": _view_slots, "new": NEW_SLOTS}.get(kind, BAR_SLOTS):
			_prep_skill(skill_control(kind, i), kind, i)
	# Zusatzleisten 2 - 5 haben keine Tasten (LKEY_HP_SHORTCUT_20 - 59 ohne Belegung): Beschriftung leer
	for b in range(2, BAR_DIALOGS.size()):
		var bar_dlg = dlg(BAR_DIALOGS[b])
		for i in BAR_SLOTS:
			if bar_dlg != null and bar_dlg.item("Lab_%02d" % (b * BAR_SLOTS + i)) != null:
				bar_dlg.set_text("Lab_%02d" % (b * BAR_SLOTS + i), "")
	for short in [SKILLS, BASE_SKILLS]:
		_setup_tabs(dlg(short))
	_setup_basic()
	var h = dlg(TALENT_HINT)
	if h != null:
		_talent_hint_text = h.get_text("Lab_Explain")

func _prep_skill(c: Control, kind: String, idx: int) -> void:
	if c == null:
		return
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	var icon = TextureRect.new()
	icon.name = "Symbol"
	icon.size = c.size
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_SCALE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(icon)
	c.mouse_entered.connect(_on_skill_hover.bind(kind, idx))
	c.mouse_exited.connect(hide_tooltip)
	c.set_drag_forwarding(_skill_drag.bind(kind, idx), _skill_can_drop.bind(kind, idx), _skill_drop.bind(kind, idx))
	if kind != "new":
		var cool = CoolOverlay.new()
		cool.name = "Cool"
		cool.hud = self
		cool.size = c.size
		c.add_child(cool)
	if kind.begins_with("bar"):
		c.gui_input.connect(_on_skill_input.bind(kind, idx))

# Platz-Control wie in den Dialogen: Skill_1.. (K, Liste Win_Skill_View), Img_Skill1..16 (neu), Leiste 0 Sc_00..09,
# Leiste 1 Sc_10..19
func skill_control(kind: String, idx: int) -> Control:
	if kind == "skill":
		return dlg(SKILLS).item("Skill_%d" % (idx + 1)) if dlg(SKILLS) != null else null
	if kind == "new":
		return dlg(NEW_SKILLS).item("Img_Skill%d" % (idx + 1)) if dlg(NEW_SKILLS) != null else null
	var bar = int(kind.substr(3))
	var d = dlg(BAR_DIALOGS[bar])
	return d.item("Sc_%02d" % (bar * BAR_SLOTS + idx)) if d != null else null

# Bekannte Fertigkeiten (nach ID)
func skill_list() -> Array:
	var ids = skill_state["skills"].keys()
	ids.sort()
	return ids

# Fertigkeit an einem Platz, 0 = leer
func skill_at(kind: String, idx: int) -> int:
	match kind:
		"skill":
			return int(_view_ids[idx]) if idx < _view_ids.size() else 0
		"new":
			var i = _new_page * NEW_SLOTS + idx
			return skill_state["new"][i] if i < skill_state["new"].size() else 0
	return int(skill_state["shortcuts"].get(Vector2i(int(kind.substr(3)), idx), 0))

# Zustand vom Server (world_ready skills: {skills: [[ID, Stufe]], new: [IDs], shortcuts: [[Leiste, Platz, ID]],
# switched, catalog})
func set_skills(state: Dictionary) -> void:
	var known = {}
	for e in state.get("skills", []):
		known[int(e[0])] = int(e[1])
	var sc = {}
	for e in state.get("shortcuts", []):
		sc[Vector2i(int(e[0]), int(e[1]))] = int(e[2])
	skill_state = {"skills": known, "new": state.get("new", []).map(func(x): return int(x)), "shortcuts": sc}
	switched = {}
	for x in state.get("switched", []):
		switched[int(x)] = true
	if state.has("catalog"):
		set_catalog(state["catalog"])
	if state.has("race"):
		race_list = []
		race_info = {}
		for e in state["race"]:
			race_list.append(int(e[0]))
			race_info[int(e[0])] = {"type": int(e[1]), "use": int(e[2])}
	refresh_skills()
	refresh_bars()
	refresh_new_skills()

# Klassen-Fertigkeiten der Figur (catalog [[ID, nächste Stufe, benötigte Stufe, Kosten, max_learn, type, use, ab Stufe, Buch]];
# Buch: Figurenstufe des ersten Fertigkeitsbuchs, wenn es die Fertigkeit nur aus Büchern / EXP-Schriftrollen gibt)
func set_catalog(list: Array) -> void:
	catalog = {}
	for e in list:
		if e is Array and e.size() >= 8:
			catalog[int(e[0])] = {"next": int(e[1]), "req": int(e[2]), "cost": int(e[3]), "max": int(e[4]),
				"type": int(e[5]), "use": int(e[6]), "first": int(e[7]), "tome": int(e[8]) if e.size() >= 9 else 0}
	refresh_skills()

func add_skill(id: int, level: int, is_new: bool) -> void:
	skill_state["skills"][id] = level
	if is_new and not id in skill_state["new"]:
		skill_state["new"].append(id)
	refresh_skills()
	refresh_bars()
	refresh_new_skills()

# Vergessen (Quest-Belohnung del_skill): weg aus Fenster, Leisten und "Neue Fertigkeiten"
func remove_skill(id: int) -> void:
	skill_state["skills"].erase(id)
	skill_state["new"].erase(id)
	for k in skill_state["shortcuts"].keys():
		if int(skill_state["shortcuts"][k]) == id:
			skill_state["shortcuts"].erase(k)
	refresh_skills()
	refresh_bars()
	refresh_new_skills()

func set_shortcut(bar: int, slot: int, id: int) -> void:
	if id == 0:
		skill_state["shortcuts"].erase(Vector2i(bar, slot))
	else:
		skill_state["shortcuts"][Vector2i(bar, slot)] = id
	refresh_bars()

func skills_seen(ids: Array) -> void:
	for id in ids:
		skill_state["new"].erase(int(id))
	refresh_new_skills()

# Fertigkeiten eines Reiters: [aktive, passive] (Klasse: alle Klassen-Fertigkeiten, auch noch nicht gelernte, nach der
# Stufe der ersten Lernstufe; Rasse: die übrigen gelernten - Rassen-Segen, Stadtportal ...; Beruf: noch keine)
func tab_skills(tab: String) -> Array:
	var active = []
	var passive = []
	match tab:
		"class":
			var ids = catalog.keys()
			ids.sort_custom(func(a, b): return [int(catalog[a]["first"]), a] < [int(catalog[b]["first"]), b])
			for id in ids:
				(passive if int(catalog[id]["use"]) == 6 else active).append(id)
		"race": # Rassen-Fertigkeiten (auch noch nicht erhaltene, grau), dann die übrigen bekannten außerhalb der Klasse
			var ids = race_list.duplicate()
			for id in skill_list():
				if not catalog.has(id) and not id in ids:
					ids.append(id)
			for id in ids:
				var pas = skill_info.get(str(id), {}).get("passive", false) or int(race_info.get(id, {}).get("use", 0)) == 6
				(passive if pas else active).append(id)
	return [active, passive]

func refresh_skills() -> void:
	var d = dlg(SKILLS)
	if d == null:
		return
	_view_ids = []
	for part in tab_skills(skill_tab):
		if part.is_empty():
			continue
		while _view_ids.size() % 3 != 0:
			_view_ids.append(0) # neuer Abschnitt (passive) in einer neuen Reihe
		_view_ids.append_array(part)
	var level = int(stats.get("level", 1))
	var money = int(stats.get("money", 0)) + int(stats.get("bind_money", 0)) # Gold deckt fehlende Seelenmünzen (nach Rückfrage)
	for i in _view_slots:
		var n = i + 1
		var id = int(_view_ids[i]) if i < _view_ids.size() else 0
		var known = skill_state["skills"].has(id)
		var c: Dictionary = catalog.get(id, {})
		for k in ["Back_%d", "Skill_%d", "Name_%d", "Lv_%d", "Txt_%d"]:
			d.show_item(k % n, id != 0)
		var slot = skill_control("skill", i)
		_set_skill_icon(slot, id)
		if slot != null and slot.get_node_or_null("Symbol") != null:
			slot.get_node("Symbol").modulate = Color.WHITE if known or id == 0 else Color(0.4, 0.4, 0.45)
		if id != 0 and skills != null:
			var nm = d.item("Name_%d" % n) as Label
			if nm != null: # direkt: set_text gäbe der gekürzten Beschriftung ihre Mindestbreite (0)
				nm.text = _plain(skills.skill_name(id))
				nm.size.x = 96
			var lv = d.item("Lv_%d" % n)
			if known:
				d.set_text("Lv_%d" % n, texts()["skill_lv"] % int(skill_state["skills"][id]))
			elif c.is_empty(): # Rassen-Fertigkeit, kommt aus einer Quest
				d.set_text("Lv_%d" % n, texts()["skill_quest"])
			elif int(c.get("tome", 0)) > 0: # nur aus dem Fertigkeitsbuch (EXP-Schriftrolle)
				d.set_text("Lv_%d" % n, texts()["skill_tome"])
			else: # benötigte Stufe, rot
				d.set_text("Lv_%d" % n, texts()["skill_from"] % int(c.get("first", 1)))
			if lv != null:
				lv.add_theme_color_override("font_color", SKILL_LV_COLOR if known else SKILL_NEED_COLOR)
			d.set_text("Txt_%d" % n, kind_text(id))
		var learnable = id != 0 and not c.is_empty() and int(c["next"]) > 0 and known
		d.show_item("Btn_%d" % n, learnable)
		if learnable:
			d.enable_item("Btn_%d" % n, level >= int(c["req"]) and money >= int(c["cost"]))
	var sub = d.item("Sub_Skill")
	if sub != null and sub.get_child_count() > 0:
		var rows = ceili(_view_ids.size() / 3.0)
		_view_max = maxf(0.0, rows * VIEW_ROW + 30.0 - sub.size.y)
		_scroll_view(0.0)

# Art einer Fertigkeit für die Liste (Angriff, Stärkung, Fluch, Passiv, Schalter)
func kind_text(id: int) -> String:
	var c: Dictionary = catalog.get(id, race_info.get(id, {}))
	var i: Dictionary = skill_info.get(str(id), {})
	var use = int(c.get("use", 7 if i.get("switch", false) else (6 if i.get("passive", false) else 2)))
	var type = int(c.get("type", i.get("type", 1)))
	if use == 6:
		return texts()["kind_passive"]
	if use == 7:
		return texts()["kind_switch"]
	return texts()["kind_%d" % type] if texts().has("kind_%d" % type) else ""

func _scroll_view(delta: float) -> void:
	var d = dlg(SKILLS)
	var sub = d.item("Sub_Skill") if d != null else null
	if sub == null or sub.get_child_count() == 0:
		return
	_view_scroll = clampf(_view_scroll + delta, 0.0, _view_max)
	(sub.get_child(0) as Control).position.y = -_view_scroll

# Plus-Knopf eines Platzes: nächste Stufe lernen (über Stufe 20; bis dahin lernt die Figur von selbst)
func _learn_slot(idx: int) -> void:
	var id = skill_at("skill", idx)
	if id != 0:
		hide_tooltip()
		skill_learn_requested.emit(id)

func _on_learn_hover(idx: int) -> void:
	var id = skill_at("skill", idx)
	var c: Dictionary = catalog.get(id, {})
	if c.is_empty() or int(c["next"]) == 0:
		return
	var t = texts()
	var cost = int(c["cost"])
	var bind = int(stats.get("bind_money", 0))
	var lines = [t["learn_next"] % int(c["next"]), t["learn_need"] % int(c["req"]), t["learn_cost"] % money_text(cost)]
	if int(stats.get("level", 1)) < int(c["req"]):
		lines[1] = "^ff6a6a" + lines[1]
	if bind < cost:
		lines.append(t["learn_gold"] if bind + int(stats.get("money", 0)) >= cost else t["learn_poor"])
	show_tooltip(Hud_bbcode("\r".join(lines)))

# Kupfer als Gold / Silber / Kupfer
func money_text(copper: int) -> String:
	var g = copper / 10000
	var sv = (copper / 100) % 100
	var c = copper % 100
	var t = texts()
	if g > 0:
		return t["money_gsc"] % [g, sv, c]
	if sv > 0:
		return t["money_sc"] % [sv, c]
	return t["money_c"] % c

static func Hud_bbcode(s: String) -> String:
	var out = s.replace("[", "[lb]").replace("\r", "\n")
	var re = RegEx.create_from_string("\\^([0-9a-fA-F]{6})")
	out = re.sub(out, "[color=#$1]", true)
	return RegEx.create_from_string("\\^O\\d{3}").sub(out, "", true) # ^O### (Schrift / Rahmen des Originals): weg


# ====================================================
# REITER DES K-FENSTERS
# ====================================================
# Reiterleiste eines K-Fensters (Win_Skill, Win_BaseSkill, Talentbaum): deutsche Beschriftung, ein Reiter "Rasse" als
# Kopie des Klassen-Reiters, Reihenfolge TAB_ORDER; Erwachen (Rdo_Transfer) kommt später
func _setup_tabs(d) -> void:
	if d == null or d.item("Rdo_Race") != null:
		return
	var cls = d.item("Rdo_MainInitiative") if d.item("Rdo_MainInitiative") != null else d.item("Rdo_Initiative")
	if cls == null:
		return
	var race: BaseButton = cls.duplicate(Node.DUPLICATE_GROUPS | Node.DUPLICATE_SCRIPTS)
	race.name = "Rdo_Race"
	race.set_meta("command", "Rdo_Race")
	race.button_pressed = false
	cls.get_parent().add_child(race)
	d._items["Rdo_Race"] = race
	race.toggled.connect(d._on_radio.bind("Rdo_Race"))
	race.focus_mode = Control.FOCUS_NONE
	for i in TAB_ORDER.size():
		var name = _tab_radio(d, TAB_ORDER[i])
		var r = d.item(name)
		if r != null:
			r.position.x = TAB_X[i]
			r.size.x = TAB_W
			d.set_text(name, texts()["tab_" + TAB_ORDER[i]])
	for n in ["Rdo_Transfer", "Rdo_SkillEdit"]:
		d.show_item(n, false)
	d.set_text("Title", texts()["skills_title"])

func _tab_radio(d, tab: String) -> String:
	if tab == "class":
		return "Rdo_MainInitiative" if d.item("Rdo_MainInitiative") != null else "Rdo_Initiative"
	return TAB_RADIOS[tab]

func _tab_of(cmd: String) -> String:
	if cmd in ["Rdo_MainInitiative", "Rdo_Initiative"]:
		return "class"
	for t in TAB_RADIOS:
		if TAB_RADIOS[t] == cmd:
			return t
	return ""

# Das sichtbare K-Fenster (Win_Skill, Win_BaseSkill oder der Talentbaum), sonst null
func skill_page():
	for d in [dlg(SKILLS), dlg(BASE_SKILLS), _talent_dlg]:
		if d != null and d.visible:
			return d
	return null

func _page_for(tab: String):
	if tab == "basic":
		return dlg(BASE_SKILLS)
	if tab == "talent":
		return _talent_dlg
	return dlg(SKILLS)

# Reiter wählen: Grundlagen / Talentbaum sind eigene Fenster an derselben Stelle; Talent unter Stufe 20 und Seele
# unter Stufe 60 zeigen nur den Hinweis (Win_Talent00), der Reiter bleibt
func select_tab(tab: String) -> void:
	var level = int(stats.get("level", 1))
	if tab == "talent" and (level < TALENT_LEVEL or _talent_dialog() == null):
		_level_hint(_talent_hint_text if _talent_hint_text != "" else texts()["talent_hint"] % TALENT_LEVEL)
		_check_tab(skill_tab)
		return
	if tab == "soul":
		_level_hint(texts()["soul_hint"] % SOUL_LEVEL)
		_check_tab(skill_tab)
		return
	var from = skill_page()
	var page = _page_for(tab)
	if page == null:
		return
	skill_tab = tab
	if from != null and from != page:
		# an der Stelle des alten Reiters (wie SetPosEx(GetPos())); show_dialog setzte sonst die Lage der Liste (mittig)
		page.layout_pos = Vector2i(from.position.round())
		page.position = from.position
		aui.hide_dialog(from)
	if not page.visible:
		aui.show_dialog(page)
	_check_tab(tab)
	hide_tooltip()
	refresh_skills()

func _check_tab(tab: String) -> void:
	for d in [dlg(SKILLS), dlg(BASE_SKILLS), _talent_dlg]:
		if d == null:
			continue
		var r = d.item(_tab_radio(d, tab))
		if r is BaseButton:
			(r as BaseButton).set_pressed_no_signal(true)
			for other in TAB_ORDER:
				var o = d.item(_tab_radio(d, other))
				if other != tab and o is BaseButton:
					(o as BaseButton).set_pressed_no_signal(false)

func _level_hint(text: String) -> void:
	var h = dlg(TALENT_HINT)
	if h == null:
		add_system(text)
		return
	h.set_text("Lab_Explain", text)
	var lab = h.item("Lab_Explain")
	if lab != null:
		lab.move_to_front() # in der Datei steht der Rahmen (Img_Back) danach und läge sonst darüber
	aui.show_dialog(h)

# Talentbaum der Rasse / Klasse (Win_TalentNN_New, ab Stufe 20; noch ohne Funktion)
func _talent_dialog():
	if _talent_dlg != null:
		return _talent_dlg
	var n = int(TALENT_TREES.get("%d_%d" % [int(me.get("race", 0)), int(stats.get("class", 0))], 0))
	if n == 0:
		return null
	_talent_dlg = aui.dialog("%dTalent%02d_New.xml" % [skin, n])
	if _talent_dlg != null:
		_setup_tabs(_talent_dlg)
		_talent_dlg.command.connect(_on_talent_command)
	return _talent_dlg

func _on_talent_command(cmd: String) -> void:
	_on_command(cmd, "Talent")

# Grundlagen (Win_BaseSkill): Grundaktionen mit Symbol (iconlist_action) und Namen; Normalangriff und Zaubern
# abbrechen gehen, die übrigen kommen mit Gruppe / Handel
func _setup_basic() -> void:
	var d = dlg(BASE_SKILLS)
	if d == null:
		return
	for i in range(1, 16):
		var on = i <= BASIC_ACTIONS.size()
		for k in ["Back_%02d", "Cmd_%02d", "Txt_%02d", "Gfx_New_%02d", "Gfx_Cold_%02d"]:
			d.show_item(k % i, on and not k.begins_with("Gfx"))
		if not on:
			continue
		var a: Array = BASIC_ACTIONS[i - 1]
		d.set_text("Txt_%02d" % i, texts()["basic_" + a[0]])
		var c = d.item("Cmd_%02d" % i)
		if c == null:
			continue
		c.mouse_filter = Control.MOUSE_FILTER_STOP
		var icon = TextureRect.new()
		icon.name = "Symbol"
		icon.size = c.size
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_SCALE
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(icon)
		c.set_meta("action", a[0])
		c.mouse_entered.connect(_on_basic_hover.bind(i - 1))
		c.mouse_exited.connect(hide_tooltip)
		c.gui_input.connect(_on_basic_input.bind(i - 1))
		c.set_drag_forwarding(_basic_drag.bind(i - 1), Callable(), Callable()) # auf eine Schnellleiste ziehen (SCT_COMMAND)
	for n in ["Btn_Back", "Btn_Next", "Lab_Back", "Lab_Next", "Txt_Page", "Img_Help_1", "Img_Help_2", "Txt_Help",
			"Image_Buttoncompart", "Txt_09"]:
		d.show_item(n, false)
	_refresh_basic_icons()

func _refresh_basic_icons() -> void:
	var d = dlg(BASE_SKILLS)
	if d == null:
		return
	for i in BASIC_ACTIONS.size():
		var c = d.item("Cmd_%02d" % (i + 1))
		if c != null and c.get_node_or_null("Symbol") != null:
			var names: Array = BASIC_ACTIONS[i][1]
			var tex = null
			for nm in names:
				tex = action_icon(nm % clampi(int(stats.get("class", 1)), 1, 10) if nm.contains("%d") else nm)
				if tex != null:
					break
			c.get_node("Symbol").texture = tex

func _on_basic_hover(i: int) -> void:
	show_tooltip(Hud_bbcode(texts()["basic_" + BASIC_ACTIONS[i][0]]))

# Vorschau beim Ziehen: nur während eines echten Ziehens (Viewport-Gui; direkt aufgerufen, z.B. im Test, bliebe die
# Vorschau sonst als verwaistes Control liegen und Godot meldet gui_is_dragging)
func _drag_preview(c: Control, pv: Control) -> void:
	if c != null and c.is_inside_tree() and c.get_viewport().gui_is_dragging():
		c.set_drag_preview(pv)
	else:
		pv.free()

# Grundaktion als Befehl auf eine Schnellleiste ziehen (wie eine Fertigkeit, ID -(Befehl + 1))
func _basic_drag(_at: Vector2, i: int):
	var action = str(BASIC_ACTIONS[i][0])
	if not ACTION_CMD.has(action):
		return null
	var pv = TextureRect.new()
	pv.texture = basic_icon(action)
	pv.size = Vector2(36, 36)
	pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pv.stretch_mode = TextureRect.STRETCH_SCALE
	pv.modulate.a = 0.8
	_drag_preview(dlg(BASE_SKILLS).item("Cmd_%02d" % (i + 1)) if dlg(BASE_SKILLS) != null else null, pv)
	hide_tooltip()
	return {"skill": -(int(ACTION_CMD[action]) + 1), "from": "basic", "idx": i}

# Grundaktion eines Befehls-Kurzbefehls (ID < 0), "" = keine
static func command_action(id: int) -> String:
	for a in ACTION_CMD:
		if -(int(ACTION_CMD[a]) + 1) == id:
			return a
	return ""

# Symbol einer Grundaktion (Normalangriff je Klasse)
func basic_icon(action: String) -> Texture2D:
	for a in BASIC_ACTIONS:
		if a[0] == action:
			for nm in a[1]:
				var tex = action_icon(nm % clampi(int(stats.get("class", 1)), 1, 10) if nm.contains("%d") else nm)
				if tex != null:
					return tex
	return null

func _on_basic_input(event: InputEvent, i: int) -> void:
	var mb = event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
		basic_action_requested.emit(str(BASIC_ACTIONS[i][0]))

# Symbol einer Grundaktion aus surfaces/iconset/iconlist_action (Dateiname ohne Endung)
func action_icon(name: String) -> Texture2D:
	if _action_atlas.is_empty() and skills != null and skills.files != null:
		_action_atlas["loaded"] = true
		var files = skills.files
		var txt = ""
		for base in [language + "/surfaces/iconset", "resources/" + language + "/surfaces/iconset", "resources/surfaces/iconset"]:
			txt = files.resolve("%s/iconlist_action.txt" % base)
			if txt != "":
				break
		if txt != "":
			var lines: PackedStringArray = files.read_lines(txt)
			var img = files.load_image(txt.get_basename() + ".dds") if lines.size() > 4 else null
			if img != null:
				_action_atlas["tex"] = ImageTexture.create_from_image(img)
				_action_atlas["w"] = lines[0].to_int()
				_action_atlas["h"] = lines[1].to_int()
				_action_atlas["cols"] = maxi(1, lines[3].to_int())
				var index = {}
				for i in range(4, lines.size()):
					var k = lines[i].strip_edges().get_basename().to_lower()
					if k != "" and not index.has(k):
						index[k] = i - 4
				_action_atlas["index"] = index
	if not _action_atlas.has("index"):
		return null
	var key = name.to_lower()
	if _action_icons.has(key):
		return _action_icons[key]
	var tex: AtlasTexture = null
	var at = _action_atlas["index"].get(key, -1)
	if at >= 0:
		tex = AtlasTexture.new()
		tex.atlas = _action_atlas["tex"]
		var w = int(_action_atlas["w"])
		var h = int(_action_atlas["h"])
		tex.region = Rect2((at % int(_action_atlas["cols"])) * w, (at / int(_action_atlas["cols"])) * h, w, h)
	_action_icons[key] = tex
	return tex

func refresh_bars() -> void:
	for b in BAR_DIALOGS.size():
		for i in BAR_SLOTS:
			_set_skill_icon(skill_control("bar%d" % b, i), skill_at("bar%d" % b, i))

func refresh_new_skills() -> void:
	var d = dlg(NEW_SKILLS)
	if d == null:
		return
	var n = skill_state["new"].size()
	if n == 0:
		if d.visible:
			aui.hide_dialog(d)
			hide_tooltip()
		return
	_new_page = clampi(_new_page, 0, (n - 1) / NEW_SLOTS)
	for i in NEW_SLOTS:
		var id = skill_at("new", i)
		_set_skill_icon(skill_control("new", i), id)
		d.show_item("Img_Skill%d" % (i + 1), id != 0)
		d.show_item("Img_IconBack%d" % (i + 1), id != 0)
	d.show_item("Btn_PageDown", n > (_new_page + 1) * NEW_SLOTS)
	d.show_item("Btn_PageUp", _new_page > 0)
	if not d.visible:
		aui.show_dialog(d)

func new_skills_shown() -> bool:
	return window_open(NEW_SKILLS)

func _set_skill_icon(c: Control, id: int) -> void:
	if c == null or c.get_node_or_null("Symbol") == null:
		return
	if id < 0: # Befehl (Grundaktion)
		(c.get_node("Symbol") as TextureRect).texture = basic_icon(command_action(id))
		c.set_meta("skill", id)
		return
	(c.get_node("Symbol") as TextureRect).texture = skills.icon(id) if id != 0 and skills != null else null
	c.set_meta("skill", id)

# Linksklick (ohne Ziehen) auf einen Platz einer Schnellleiste: einsetzen
func _on_skill_input(event: InputEvent, kind: String, idx: int) -> void:
	var mb = event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and not get_viewport().gui_is_dragging():
		var id = skill_at(kind, idx)
		if id != 0:
			skill_use_requested.emit(id)

# Abklingzeit beginnt (Meldung cooldown)
func set_cooldown(id: int, ms: int) -> void:
	if ms > 0:
		cooldowns[id] = [Time.get_ticks_msec() + ms, ms]
	else:
		cooldowns.erase(id)

# Restliche Abklingzeit 0 - 1
func cool_fraction(id: int) -> float:
	var c = cooldowns.get(id)
	if c == null:
		return 0.0
	var left = int(c[0]) - Time.get_ticks_msec()
	if left <= 0:
		cooldowns.erase(id)
		return 0.0
	return clampf(float(left) / maxf(1.0, float(c[1])), 0.0, 1.0)

# Gesperrt durch ein Siegel (CECHostPlayer::IsSkillDisabled): schweigend / betäubt außer dizzy-fähigen,
# entwaffnet außer handfree-fähigen Fertigkeiten
func skill_sealed(id: int) -> bool:
	var i: Dictionary = skill_info.get(str(id), {})
	return (seals.get("silent", false) and not i.get("dizzy", false)) or (seals.get("disarm", false) and not i.get("handfree", true))

# Waffe angelegt (Ausrüstungsplatz 0, EQUIP_INDEX_WEAPON)?
func armed() -> bool:
	return int(inventory["equip"].get(0, 0)) != 0

# Ohne Waffe gesperrt (CECHostPlayer::CheckSkillCastCondition -> 11): Fertigkeit ohne handfree_usable und keine Waffe
func needs_weapon(id: int) -> bool:
	return not skill_info.get(str(id), {}).get("handfree", true) and not armed()

# Schalter an / aus (Meldung skill_switch, world_ready skills.switched)
func set_switched(id: int, on: bool) -> void:
	if on:
		switched[id] = true
	else:
		switched.erase(id)

func mana_ok(id: int) -> bool:
	return int(stats.get("mp", 0)) >= int(skill_info.get(str(id), {}).get("mp", 0))

func _on_skill_hover(kind: String, idx: int) -> void:
	var id = skill_at(kind, idx)
	if id < 0: # Befehl
		show_tooltip(Hud_bbcode(texts().get("basic_" + command_action(id), "")))
		return
	if id == 0 or skills == null:
		hide_tooltip()
		return
	var context = 1 if kind.begins_with("bar") else 0 # SkillDesc.CONTEXT: QUICK_BAR / SKILL_INTERFACE
	var c: Dictionary = catalog.get(id, {})
	var next_req = int(c["req"]) if not c.is_empty() and int(c["next"]) > 0 else 9999
	var text = skills.bbcode(skills.desc(id, int(skill_state["skills"].get(id, 1)), context, next_req))
	if int(c.get("tome", 0)) > 0 and not skill_state["skills"].has(id): # noch nicht gelernt, gibt es nur aus Büchern
		text += "\n" + Hud_bbcode(texts()["skill_tome_hint"] % int(c["tome"]))
	show_tooltip(text)

func _skill_drag(_at: Vector2, kind: String, idx: int):
	var id = skill_at(kind, idx)
	if id == 0 or (kind.begins_with("bar") and bars_locked()):
		return null
	var pv = TextureRect.new()
	pv.texture = basic_icon(command_action(id)) if id < 0 else (skills.icon(id) if skills != null else null)
	pv.size = Vector2(36, 36)
	pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pv.stretch_mode = TextureRect.STRETCH_SCALE
	pv.modulate.a = 0.8
	_drag_preview(skill_control(kind, idx), pv)
	hide_tooltip()
	_drag_shortcut = Vector2i(int(kind.substr(3)), idx) if kind.begins_with("bar") else Vector2i(-1, -1)
	return {"skill": id, "from": kind, "idx": idx}

# Passive Fertigkeiten wirken von selbst und kommen auf keine Leiste
func _skill_can_drop(_at: Vector2, data, kind: String, idx: int) -> bool:
	if kind.begins_with("bar") and bars_locked() and skill_at(kind, idx) != 0:
		return false # gesperrt: nur leere Plätze nehmen etwas auf (DlgDragDrop: !GetShortcut(iSlot) || !bLockQuickBar)
	return kind.begins_with("bar") and data is Dictionary and data.has("skill") \
		and (command_action(int(data["skill"])) != "" or skill_state["skills"].has(int(data["skill"]))) \
		and not skill_info.get(str(int(data["skill"])), {}).get("passive", false)

func _skill_drop(_at: Vector2, data, kind: String, idx: int) -> void:
	var bar = int(kind.substr(3))
	var id = int(data["skill"])
	var from = str(data["from"])
	_drag_shortcut = Vector2i(-1, -1)
	if from.begins_with("bar"):
		var src = Vector2i(int(from.substr(3)), int(data["idx"]))
		if src == Vector2i(bar, idx):
			return
		var other = int(skill_state["shortcuts"].get(Vector2i(bar, idx), 0))
		shortcut_requested.emit(bar, idx, id)
		shortcut_requested.emit(src.x, src.y, other) # tauschen bzw. leeren
		return
	shortcut_requested.emit(bar, idx, id)
	if from == "new":
		skills_seen([id])
		skills_seen_requested.emit([id])

# ====================================================
# WEITERE SCHNELLLEISTEN, SCHLOSS (GUI-Fahrplan G12)
# ====================================================
# Pfeil Btn_QBVExtra: zu -> erste Zusatzleiste -> beide -> zu (bShowTab des Originals)
func toggle_extra_bars(short: String) -> void:
	var extra: Array = BAR_EXTRA.get(short, [])
	var a = dlg(extra[0]) if extra.size() > 0 else null
	var b = dlg(extra[1]) if extra.size() > 1 else null
	if a == null or b == null:
		return
	var idx = (2 if a.visible else 0) | (1 if b.visible else 0)
	var show = [[true, false], [false, false], [true, true], [false, false]][idx]
	for i in 2:
		var d = [a, b][i]
		if show[i]:
			aui.show_dialog(d)
		else:
			aui.hide_dialog(d)
	_place_extra_bars()
	refresh_bars()

func extra_bars_shown(short: String) -> int:
	var n = 0
	for e in BAR_EXTRA.get(short, []):
		if dlg(e) != null and dlg(e).visible:
			n += 1
	return n

# Zusatzleisten an ihrer Leiste: 2 / 3 mittig darüber, 4 / 5 links daneben, senkrecht mittig (wie OnTick des Originals)
func _place_extra_bars() -> void:
	var q0 = dlg("QuickBar0")
	var q2 = dlg("QuickBar2")
	var q3 = dlg("QuickBar3")
	if q0 != null and q2 != null and q2.visible:
		q2.position = Vector2(q0.position.x + floorf((q0.size.x - q2.size.x + 2.0) / 2.0), q0.position.y - q2.size.y)
		if q3 != null and q3.visible:
			q3.position = Vector2(q0.position.x + floorf((q0.size.x - q3.size.x + 2.0) / 2.0), q2.position.y - q3.size.y)
	var q1 = dlg("QuickBar1")
	var q4 = dlg("QuickBar4")
	var q5 = dlg("QuickBar5")
	if q1 != null and q4 != null and q4.visible:
		q4.position = Vector2(q1.position.x - q4.size.x, q1.position.y + floorf((q1.size.y - q4.size.y + 2.0) / 2.0))
		if q5 != null and q5.visible:
			q5.position = Vector2(q4.position.x - q5.size.x, q1.position.y + floorf((q1.size.y - q5.size.y + 2.0) / 2.0))

func _apply_bar_lock() -> void:
	var q = dlg("QuickBar0")
	if q != null:
		q.check_item("Chk_Lock", bars_locked())

func bars_locked() -> bool:
	return bool(_settings().value("quickbar_lock"))

# Chk_Lock (CDlgQuickBar0::OnCommand_Lock): gilt für alle Leisten und bleibt gespeichert
func set_bars_locked(on: bool) -> void:
	var s = _settings()
	if bool(s.value("quickbar_lock")) != on:
		s.set_value("quickbar_lock", on)
		s.save()
	var q = dlg("QuickBar0")
	if q != null:
		q.check_item("Chk_Lock", on)

# Aus einer Schnellleiste gezogen und nirgends abgelegt: Platz leeren
func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END and _drag_shortcut.x >= 0:
		var src = _drag_shortcut
		_drag_shortcut = Vector2i(-1, -1)
		if is_inside_tree() and not get_viewport().gui_is_drag_successful():
			shortcut_requested.emit(src.x, src.y, 0)
	if what == NOTIFICATION_DRAG_END and _drag_item >= 0:
		var from = _drag_item
		_drag_item = -1
		# in die Welt fallen gelassen (über keinem Fenster, wie CDlgDragDrop ohne pDlgOver): zerstören
		if is_inside_tree() and not get_viewport().gui_is_drag_successful() and not over_window(get_viewport().get_mouse_position()):
			ask_destroy(from)

# Liegt der Punkt (Bildschirm) über einem offenen Fenster der Oberfläche?
func over_window(at: Vector2) -> bool:
	for d in dialogs.values():
		if d.hit(at):
			return true
	return _talent_dlg != null and _talent_dlg.visible and _talent_dlg.get_global_rect().has_point(at)


# ====================================================
# ZERSTÖREN (Btn_Destroy, Win_Destroy, CDlgDestroyItemConfirm)
# ====================================================
func set_destroy_mode(on: bool) -> void:
	destroy_mode = on
	Input.set_default_cursor_shape(Input.CURSOR_FORBIDDEN if on else Input.CURSOR_ARROW)

func destroy_open() -> bool:
	return dialogs.has(DESTROY) and dialogs[DESTROY].visible

# Text aus STRING_TABLE der Spieldaten (item_data.gd desc), "" ohne
func game_text(key: String) -> String:
	return str(items.desc.text(key)) if items != null and items.desc != null else ""

static func _has_cjk(s: String) -> bool:
	for c in s:
		if c.unicode_at(0) >= 0x3000:
			return true
	return false

func ask_destroy(pos: int) -> void:
	var e = inventory["bag"].get(pos)
	if e == null or items == null or destroy_open() or aui.has_message_box():
		return
	var id = int(e[0])
	if not items.destroyable(id):
		var no = aui.text(STF_CANT_DESTROY)
		add_system((no if no != "" and not _has_cjk(no) else texts()["cant_destroy"]).trim_prefix("#C"))
		return
	var i: Dictionary = items.info(id)
	var color = game_text("ITEMQUALITY_COL_%d" % int(i["quality"]))
	var shown = color + str(i["name"]) + ("^ffffff" if color != "" else "")
	var confirm = game_text("DESTORY_ITEM_CONFIRM")
	if int(i["quality"]) in DESTROY_ASK_QUALITY and confirm != "" and dialogs.has(DESTROY):
		var key = game_text("DESTORY_ITEM_KEY")
		_destroy_pending = {"pos": pos, "id": id, "key": key}
		var d = dialogs[DESTROY]
		d.set_text("Txt_Warning", confirm % [shown, key] if confirm.count("%s") >= 2 else confirm)
		var edit = d.item("Edt_Input")
		if edit is LineEdit:
			edit.text = ""
		aui.show_dialog(d)
		if edit is LineEdit:
			edit.grab_focus.call_deferred()
		return
	var ask = aui.text(STF_DESTROY_ASK)
	if ask == "" or _has_cjk(ask) or not ask.contains("%s"):
		ask = confirm.split("\r")[0] if confirm.contains("%s") else "%s ?"
	if await aui.message_box(_plain(ask % shown), AuiManager.MB_OKCANCEL) == "IDOK":
		var now = inventory["bag"].get(pos)
		if now != null and int(now[0]) == id:
			destroy_requested.emit(pos, id)

func _confirm_destroy() -> void:
	if _destroy_pending.is_empty() or not destroy_open():
		return
	var d = dialogs[DESTROY]
	var edit = d.item("Edt_Input")
	var typed = str(edit.text).strip_edges() if edit is LineEdit else ""
	if typed != str(_destroy_pending["key"]):
		add_system(game_text("INPUT_CONFIRM_ERR").trim_prefix("#C"))
		if edit is LineEdit:
			edit.text = ""
			edit.grab_focus()
		return
	var p = _destroy_pending
	close_destroy()
	var now = inventory["bag"].get(int(p["pos"]))
	if now != null and int(now[0]) == int(p["id"]):
		destroy_requested.emit(int(p["pos"]), int(p["id"]))

func close_destroy() -> void:
	_destroy_pending = {}
	if destroy_open():
		var edit = dialogs[DESTROY].item("Edt_Input")
		if edit is Control:
			edit.release_focus()
		aui.hide_dialog(dialogs[DESTROY])

func _on_destroy_input(event: InputEvent) -> void:
	var k = event as InputEventKey
	if k != null and k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_destroy()

# Tooltip: Fenster am Mauszeiger mit der Beschreibung (item_data.gd tooltip)
func _setup_tooltip() -> void:
	_tooltip = _tooltip_panel("Tooltip")
	_tooltip_text = _tooltip.get_child(0)
	_tooltip2 = _tooltip_panel("Tooltip2")
	_tooltip2_text = _tooltip2.get_child(0)

func _tooltip_panel(panel_name: String) -> PanelContainer:
	var panel = PanelContainer.new()
	panel.name = panel_name
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.05, 0.9)
	sb.border_color = Color(0.55, 0.47, 0.3)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(6)
	panel.add_theme_stylebox_override("panel", sb)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label = RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.custom_minimum_size = Vector2(230, 0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("normal_font_size", 12)
	panel.add_child(label)
	panel.visible = false
	panel.z_index = 100
	aui.add_child(panel)
	return panel

func _on_slot_hover(kind: String, idx: int) -> void:
	var id = int(shown_pack().get(idx, [0, 0])[0]) if kind == "bag" else int(inventory["equip"].get(idx, 0))
	if id == 0 or items == null:
		hide_tooltip()
		return
	var count = int(shown_pack().get(idx, [0, 1])[1]) if kind == "bag" else 1
	show_tooltip(items.tooltip(id, count, me, texts(), class_name_of), compare_text(id) if kind == "bag" else "")

# Ausrüstungsvergleich (CECGameUIMan::GetCompareEquipDesc, GUI-Fahrplan G10): jedes angelegte Teil, dessen equip_mask sich mit der
# des Gegenstands überschneidet, mit der Überschrift gameui.stf 856 ("Aktuell angelegt:"); aus mit equip_compare = false
func compare_text(id: int) -> String:
	if items == null or not equip_compare:
		return ""
	var mask = int(items.info(id).get("mask", 0))
	if mask == 0:
		return ""
	var head = aui.text(856).replace("\t", "")
	if head.strip_edges() == "":
		head = "^ffff00" + texts()["equipped"] + "\r"
	var parts = []
	var slots: Array = inventory["equip"].keys()
	slots.sort()
	for slot in slots:
		var eid = int(inventory["equip"][slot])
		if eid != 0 and (int(items.info(eid).get("mask", 0)) & mask) != 0:
			parts.append(Hud_bbcode(head) + items.tooltip(eid, 1, me, texts(), class_name_of))
	return "\n\n".join(parts)

# Tooltip an der Maus; compare: zweiter Kasten rechts daneben (passt er nicht, links davon)
func show_tooltip(bbcode: String, compare: String = "") -> void:
	_tooltip_text.text = bbcode
	_tooltip.reset_size()
	var at = aui.get_local_mouse_position() + Vector2(16, 16)
	var limit = aui.size - _tooltip.size
	_tooltip.position = Vector2(minf(at.x, limit.x), minf(at.y, limit.y)).max(Vector2.ZERO)
	_tooltip.visible = true
	_tooltip2.visible = compare != ""
	if compare != "":
		_tooltip2_text.text = compare
		_tooltip2.reset_size()
		var x = _tooltip.position.x + _tooltip.size.x + 4.0
		if x + _tooltip2.size.x > aui.size.x:
			x = _tooltip.position.x - 4.0 - _tooltip2.size.x
		_tooltip2.position = Vector2(maxf(0.0, x), clampf(_tooltip.position.y, 0.0, maxf(0.0, aui.size.y - _tooltip2.size.y)))

func hide_tooltip() -> void:
	if _tooltip != null:
		_tooltip.visible = false
		_tooltip2.visible = false

func compare_tooltip_text() -> String:
	return _tooltip2_text.get_parsed_text() if _tooltip2 != null and _tooltip2.visible else ""

func tooltip_text() -> String:
	return _tooltip_text.get_parsed_text() if _tooltip != null and _tooltip.visible else ""

# Fortschritt beim Sammeln (Win_Prgs): text, Anteil 0 - 1; text "" schließt
func set_progress(text: String, f: float) -> void:
	var d = dlg(PROGRESS)
	if d == null:
		return
	if text == "":
		aui.hide_dialog(d)
		return
	d.set_progress("Prgs", 100.0 * clampf(f, 0.0, 1.0))
	d.set_text("Txt_info", "%s  %d%%" % [text, roundi(100.0 * clampf(f, 0.0, 1.0))])
	if not d.visible:
		aui.show_dialog(d)

func progress_shown() -> bool:
	return window_open(PROGRESS)


# ====================================================
# MINIMAP (Win_MiniMap)
# ====================================================
# Regel der Tab-Auswahl (SelectTargetRule.lua, Zone 0): R = höchstens so weit, bis r in jede Richtung,
# darüber nur innerhalb angle Grad um die Blickrichtung der Kamera (CECHostPlayer::CanSelectByTab)
var tab_rule = {"r": 5.0, "R": 20.0, "angle": 120.0}

# Kartenbild und Name aus den Lua-Skripten der Sprache (InstanceWorld.lua / InstanceStr.lua)
func _read_map_data(data_root: String, world_id: int) -> void:
	var files = load(FILES).new(data_root)
	var script_dir = ""
	for base in [language + "/script", "resources/" + language + "/script"]:
		var p = files.resolve(base)
		if p != "":
			script_dir = p
			break
	if script_dir == "":
		warnings.append("Lua-Skripte (%s/script) fehlen" % language)
		return
	var lua = load(LUA).new(files)
	var path = files.resolve("instanceworld.lua", script_dir)
	var err = lua.run_file(path) if path != "" else "InstanceWorld.lua fehlt"
	if err != "":
		warnings.append(err)
	var inst = lua.value("Instance")
	instance_paths.clear()
	instance_names.clear()
	if inst is Dictionary:
		for k in inst:
			if k is int and inst[k] is Dictionary and str(inst[k].get("path", "")) != "":
				instance_paths[k] = str(inst[k]["path"]).to_lower()
				var nm = lua.value("Instance.Str.name_%d" % k)
				if nm != null and str(nm) != "" and not instance_names.has(instance_paths[k]):
					instance_names[instance_paths[k]] = _plain(str(nm))
	var w = inst.get(world_id) if inst is Dictionary else null
	if not w is Dictionary or str(w.get("path", "")).to_lower() != map_name.to_lower():
		# Welt-ID passt nicht: nach dem Map-Ordner suchen
		w = null
		if inst is Dictionary:
			for k in inst:
				if k is int and inst[k] is Dictionary and str(inst[k].get("path", "")).to_lower() == map_name.to_lower():
					w = inst[k]
					world_id = k
					break
	map_title = str(lua.value("Instance.Str.name_%d" % world_id)) if lua.value("Instance.Str.name_%d" % world_id) != null else map_name
	map_world_id = world_id
	if w is Dictionary:
		var zone = w.get(0)
		if not zone is Dictionary:
			for k in w:
				if k is int and w[k] is Dictionary and w[k].has("MiniMap"):
					zone = w[k]
					break
		if zone is Dictionary:
			var r = zone.get("rectMap", {})
			if r is Dictionary and r.size() >= 4:
				_map_rect = Rect2(float(r[1]), float(r[2]), float(r[3]) - float(r[1]), float(r[4]) - float(r[2]))
			_mark_tex["map"] = aui.texture(str(zone.get("MiniMap", "")))
		_read_zones(w)
	if inst is Dictionary:
		_read_regions(files, inst, lua)
	var def = lua.value("Instance.NpcMarkTypeDef.Default")
	if def != null:
		_midmap_types_on = int(def)
	var types = lua.value("Instance.NpcMark")
	if types is Dictionary:
		var keys = types.keys().filter(func(k): return k is int)
		keys.sort()
		for k in keys:
			var t = types[k]
			if t is Dictionary:
				_npc_mark_types.append([int(t.get("markType", 0)), str(t.get("name", ""))])
	lua.close()
	var rule_lua = load(LUA).new(files)
	var rule_path = files.resolve("selecttargetrule.lua", script_dir)
	if rule_path != "" and rule_lua.run_file(rule_path) == "":
		var rule = rule_lua.value("SelectTargetRule.0")
		if rule is Dictionary:
			for k in tab_rule:
				if rule.has(k):
					tab_rule[k] = float(rule[k])
	rule_lua.close()

# Gebiete der Welt mit Kartendaten (CECInstance::_GetPrecinctInfo): rectMap (links, oben, rechts, unten), MidMap, marks
func _read_zones(w: Dictionary) -> void:
	_zones = _zones_from(w)

# Weltkarte der Gebietskarte (B31e, wie CDlgMidMap im Weltmodus): Gebiete aus data\domain.dat (Umriss in Pixeln von
# worldmaps\worldmap.dds = Bild der Weltkarte MIDMAP_WORLD), das n-te gehört zu Instance.mapIndexToPrecinct[n]
# (Welt und Gebiete; gezeigt wird das erste mit Kartendaten, CECInstance::GetPrecinctExtraInfoByWorldIndex). Ohne Klick:
# Welten ohne Kartendaten und MIDMAP_REGION_SKIP. Name: die Hinweise der alten Gebiete sagen nur "Von
# Sturmlegion besetzt" - daher Name der Welt (nur ein Gebiet und ein Hinweis mit Namen), sonst der Name aus domain.dat
# (abgekürzte mit "." nicht; nur mit eigener Datei der Sprache), sonst die erste Zeile des Hinweises, sonst der Name der Welt
func _read_regions(files, inst: Dictionary, lua) -> void:
	world_regions.clear()
	_other_zones.clear()
	var dom = load(DOMAIN)
	var doms: Array = dom.load_for(files, language)
	var own_names = files.resolve(language + "/data/domain.dat") != ""
	var m2p = inst.get("mapIndexToPrecinct")
	if doms.is_empty() or not m2p is Dictionary:
		return
	var count = {}
	for k in m2p:
		if m2p[k] is Dictionary:
			var wid = int(m2p[k].get("instance", -1))
			count[wid] = int(count.get(wid, 0)) + 1
	for d in doms:
		var e = m2p.get(int(d["id"]))
		if not e is Dictionary:
			continue
		var wid = int(e.get("instance", -1))
		var w = inst.get(wid)
		var path = str(w.get("path", "")).to_lower() if w is Dictionary else ""
		if path == "" or path in MIDMAP_REGION_SKIP:
			continue
		if wid != map_world_id and not _other_zones.has(wid):
			_other_zones[wid] = _zones_from(w)
		var zones: Dictionary = _zones if wid == map_world_id else _other_zones[wid]
		var zone = -1
		var precs = e.get("precinct", {})
		if precs is Dictionary:
			var keys = precs.keys()
			keys.sort()
			for k in keys:
				if zones.has(int(precs[k])):
					zone = int(precs[k])
					break
		if zone < 0:
			continue
		var hint_name = ""
		var first = str(zones[zone].get("hint", "")).replace("\r", "\n").get_slice("\n", 0).strip_edges()
		if first.to_lower().begins_with("^f2ebcf"):
			hint_name = _plain(first).strip_edges()
		var inst_name = lua.value("Instance.Str.name_%d" % wid)
		inst_name = str(inst_name) if inst_name != null else ""
		var single = int(count.get(wid, 0)) == 1
		var dname = str(d["name"])
		var label = dname
		if single and hint_name != "" and inst_name != "":
			label = inst_name
		elif own_names and dname != "" and not "." in dname:
			label = dname
		elif hint_name != "":
			label = hint_name
		elif single and inst_name != "":
			label = inst_name
		elif not own_names and inst_name != "": # z.B. Eng: kein eigenes domain.dat (das allgemeine ist deutsch)
			label = inst_name
		world_regions.append({"id": int(d["id"]), "label": label, "poly": d["poly"], "world": wid, "zone": zone, "map": path})

func _zones_from(w: Dictionary) -> Dictionary:
	var out = {}
	for k in w:
		var z = w[k]
		if not (k is int) or not z is Dictionary or str(z.get("MidMap", "")) == "":
			continue
		var r = z.get("rectMap", {})
		if not r is Dictionary or r.size() < 4:
			continue
		var marks = []
		var ms = z.get("marks", {})
		if ms is Dictionary:
			for mk in ms:
				var m = ms[mk]
				var pos = m.get("pos", {}) if m is Dictionary else {}
				if pos is Dictionary and pos.size() >= 2:
					marks.append({"pos": Vector2(float(pos[1]), float(pos[2])), "desc": _plain(str(m.get("desc", ""))),
						"image": str(m.get("image", "")), "type": int(m.get("markType", 0))})
		out[int(k)] = {"rect": Rect2(float(r[1]), float(r[2]), float(r[3]) - float(r[1]), float(r[4]) - float(r[2])),
			"image": str(z["MidMap"]), "cloud": bool(z.get("bHasMapCloud", false)), "marks": marks, "hint": str(z.get("hintText", ""))}
	return out

func _setup_minimap() -> void:
	var d = dlg("MiniMap")
	if d == null:
		return
	d.set_text("Btn_Bar", map_title)
	var bar = d.item("Btn_Bar")
	if bar is Button:
		bar.clip_text = false
	if bar is Control:
		bar.tooltip_text = ""
		bar.mouse_entered.connect(_on_bar_entered)
		bar.mouse_exited.connect(_on_bar_exited)
	var area = d.item("Hide_2")
	if area == null:
		return
	_radar = ColorRect.new()
	_radar.name = "Radar"
	_radar.size = area.size
	_radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat = ShaderMaterial.new()
	var sh = Shader.new()
	sh.code = RADAR_SHADER
	mat.shader = sh
	var map_tex = _mark_tex.get("map")
	mat.set_shader_parameter("map_tex", map_tex)
	mat.set_shader_parameter("has_map", map_tex != null and _map_rect.size.x != 0.0)
	mat.set_shader_parameter("mask_tex", aui.texture("InGame\\MiniMapMask.tga"))
	var half = RADAR_DIAMETER * MAP_ZOOM * 0.5
	if _map_rect.size.x != 0.0:
		mat.set_shader_parameter("half_size", Vector2(_radar_mx() * half / absf(_map_rect.size.x), half / absf(_map_rect.size.y)))
	_radar.material = mat
	area.add_child(_radar)
	_radar_marks = RadarMarks.new()
	_radar_marks.size = area.size
	_radar_marks.mouse_filter = Control.MOUSE_FILTER_STOP
	_radar_marks.gui_input.connect(_on_radar_input)
	area.add_child(_radar_marks)
	for k in MARKS:
		_mark_tex[k] = aui.texture(MARKS[k])
	# eigene Figur als einfacher Cursor wie auf der Gebietskarte (Wunsch des Spielers; vorher die Kompassrose MiniMapDir.tga)
	_arrow = TextureRect.new()
	_arrow.texture = aui.texture(MIDMAP_HOST)
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _arrow.texture != null:
		_arrow.size = _arrow.texture.get_size()
		_arrow.pivot_offset = _arrow.size / 2.0
		_arrow.position = (area.size - _arrow.size) / 2.0
	area.add_child(_arrow)

# Ziel der Autoroute (Vector3) oder null
func set_route_target(pos) -> void:
	route_target = pos

# Linksklick auf die Minimap -> Weltpunkt
func _on_radar_input(event: InputEvent) -> void:
	var mb = event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var off = mb.position - _radar_marks.size / 2.0
	if off.length() <= _radar_marks.size.x / 2.0:
		map_route_requested.emit(radar_to_world(off))

# Abstand zur Mitte der Minimap (Pixel) -> Weltpunkt (x, z)
func radar_to_world(off: Vector2) -> Vector2:
	return Vector2(_radar_pos.x + _radar_mx() * off.x / _radar_scale, _radar_pos.z - off.y / _radar_scale)

# +X der Welt auf der Minimap: rechts wie im Original (1), bei ungespiegelter Kamera links (-1) wie die sichtbare Welt
static func _radar_mx() -> float:
	return 1.0 if LocalPlayer.MIRROR_VIEW else -1.0

# Jedes Bild: eigene Position / Richtung und die Figuren in der Nähe ([Vector3, Art], Art wie MARKS)
# ====================================================
# TOOLTIP DES GEBIETSNAMENS (Licht-Fahrplan L3)
# ====================================================
# Wie DlgMiniMap (Btn_Bar, MINIMAP_DETAILHINT der Sprache): Gebiet, Koordinaten, Realm, Region - Server, Ping, Server-Zeit
func set_server_info(info: Dictionary, p_clock) -> void:
	server_info = info
	clock = p_clock

func _on_bar_entered() -> void:
	_bar_hover = true
	show_tooltip(Hud_bbcode(bar_hint_text()))

func _on_bar_exited() -> void:
	_bar_hover = false
	hide_tooltip()

# Text des Tooltips (ohne den Hinweis zum Realm-Wechsel: den gibt es hier nicht)
func bar_hint_text() -> String:
	var fmt = game_text("MINIMAP_DETAILHINT")
	if fmt == "":
		fmt = "%s %s\rRealm: %s\rRegion - Server: %s - %s\rPing: %d ms\rZeit: %s"
	var cut = fmt.find("\r\r")
	if cut >= 0:
		fmt = fmt.substr(0, cut)
	var pos = _radar_pos if _radar_pos != null else Vector3.ZERO
	var place = precinct.name_at(pos.x, pos.z) if precinct != null else ""
	if place == "":
		place = map_title
	var ping = int(ping_source.call()) if ping_source.is_valid() else -1
	var t: Dictionary = clock.server_local() if clock != null else Time.get_datetime_dict_from_system()
	return _c_format(fmt, [place, "%d, %d" % [roundi(pos.x), roundi(pos.z)], str(server_info.get("realm", "")),
		str(server_info.get("region", "")), str(server_info.get("server", "")), maxi(ping, 0),
		"%02d:%02d" % [int(t.get("hour", 0)), int(t.get("minute", 0))]])

# printf-Platzhalter %s / %d der Reihe nach füllen (Texte der Spieldaten: fehlende Werte bleiben leer, ohne Fehler)
static func _c_format(fmt: String, args: Array) -> String:
	var out = ""
	var i = 0
	var at = 0
	var re = RegEx.create_from_string("%[sd]")
	for m in re.search_all(fmt):
		out += fmt.substr(at, m.get_start() - at) + (str(args[i]) if i < args.size() else "")
		i += 1
		at = m.get_end()
	return out + fmt.substr(at)

func update_minimap(pos: Vector3, dir: float, others: Array) -> void:
	if _radar == null:
		return
	if _bar_hover and _tooltip != null and _tooltip.visible:
		_tooltip_text.text = Hud_bbcode(bar_hint_text()) # Ping und Zeit laufen mit
	if route_target != null:
		others = others + [[route_target, "route"]]
	if _map_rect.size.x != 0.0:
		var uv = Vector2((pos.x - _map_rect.position.x) / _map_rect.size.x, (pos.z - _map_rect.position.y) / _map_rect.size.y)
		_radar.material.set_shader_parameter("center", uv)
	_arrow.rotation = dir * _radar_mx() # Blick +Z = nach oben, +X nach rechts (wie die Gebietskarte)
	var radius = _radar.size.x / 2.0
	var scale_px = radius / (RADAR_DIAMETER * MAP_ZOOM * 0.5)
	_radar_pos = pos
	_radar_scale = scale_px
	_radar_dir = dir
	_midmap_follow_host()
	_update_midmap()
	var marks = []
	for o in others:
		var p: Vector3 = o[0]
		var off = Vector2(_radar_mx() * (p.x - pos.x), -(p.z - pos.z)) * scale_px
		if o[1] == "route" and off.length() >= radius - 8.0:
			off = off.limit_length(radius - 8.0) # Ziel außerhalb: am Rand in seiner Richtung
		if off.length() < radius - 3.0:
			marks.append([_radar.size / 2.0 + off, _mark_tex.get(o[1])])
	_radar_marks.marks = marks
	_radar_marks.queue_redraw()


# ====================================================
# GEBIETSKARTE (Win_MidMap, M, Bug-Fahrplan B31a)
# ====================================================
# Wie CDlgMidMap: Bild des Gebiets (Lua Instance[Welt][Gebiet] MidMap, 1024 x 1024 auf Img_MidMap) mit seinem Weltbereich
# rectMap; Gebiet am Ort der Figur wie CECInstance::GetPrecinctExtraInfo (Gebiete aus precinct.clt am Punkt, höchste Priorität =
# kleinster Wert zuerst, das erste mit Kartendaten; sonst Eintrag 0), eine Detailkarte (ohne Kartennebel, anderer Bereich als
# das unterste Gebiet) hat dieses als übergeordnetes (Btn_ReturnUp), Btn_Return zurück zum Gebiet der Figur. Das Bild bleibt wie
# im Original (Entscheidung des Spielers: Schrift lesbar) - Marken und Pfeil nach den Angelica-Koordinaten (+X rechts); die
# 3D-Welt passt dazu, seit die Kamera gespiegelt ist (local_player.gd MIRROR_VIEW). Marken: feste Markierungen des Gebiets (marks, z.B. Teleportstein mit
# transfernpc_far.tga), Ziel der Autoroute, Spawns der angehakten Monster; Maus -> Lab_Coordinate (x, z), Klick -> Autoroute
# (Signal map_route_requested). NPC-Teil (Sub_Npc_Name) wie CDlgMidMap::UpdateNpcList: Rdo_Map1 "NPC-Liste" = Namen der
# Markierungen (List_Region, Doppelklick -> hinlaufen), Rdo_Map2 "NPC-Symbolliste" = Zeilen mit Häkchen, Combo_Npc (GameUI.stf
# 9210 / 9211) nach Name (je Markierung) oder nach Funktion (je Art aus Instance.NpcMark, Voreinstellung NpcMarkTypeDef.Default):
# die Häkchen bestimmen die Marken auf der Karte. Monster-Liste (Sub_Monster): Monster aus den Spawns der Map mit Stufe, Häkchen =
# ihre Spawn-Orte auf der Karte, Doppelklick -> zum nächsten. "Heraus" (Btn_ReturnUp) von der Detailkarte zum übergeordneten
# Gebiet, vom obersten zur Weltkarte (B31e: Gebiete aus data\domain.dat mit weißem Umriss unter der Maus, Klick -> Karte des
# Gebiets, auch einer anderen Welt; Klick dort -> Reise über Teleporter, travel_requested), "Aktuell" (Btn_Return) zurück; ein
# Klick auf die eigene Karte nimmt einen Teleporter, wenn er den Weg abkürzt (world_screen.travel_to). Eigene Markierungen noch nicht.
func _setup_midmap() -> void:
	var d = dlg(MIDMAP)
	if d == null:
		return
	for n in MIDMAP_HIDE:
		d.show_item(n, false)
	for n in MIDMAP_OFF:
		d.enable_item(n, false)
		var c = d.item(n)
		if c is CanvasItem:
			c.modulate.a = 0.5
	d.set_text("Title", map_title)
	var img = d.item("Img_MidMap")
	if img is TextureRect:
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_SCALE
		_midmap_view = MidMapView.new()
		_midmap_view.name = "Karte"
		_midmap_view.hud = self
		_midmap_view.size = img.size
		_midmap_view.clip_contents = true # Umrisse am Rand der Weltkarte (Sanktuarium) bleiben auf dem Bild
		_midmap_view.mouse_filter = Control.MOUSE_FILTER_STOP
		_midmap_view.arrow = aui.texture(MIDMAP_HOST)
		img.mouse_filter = Control.MOUSE_FILTER_PASS
		img.add_child(_midmap_view)
	var combo = _midmap_sub_item("Sub_Npc_Name", "Combo_Npc")
	if combo is OptionButton:
		combo.clear()
		for i in 2: # GameUI.stf 9210 nach Name, 9211 nach Funktion (9212 Suchergebnis: Suche gibt es noch nicht)
			combo.add_item(aui.text(9210 + i))
		combo.focus_mode = Control.FOCUS_NONE
		combo.item_selected.connect(_on_midmap_npc_mode)
	for n in ["Lab_Npc_List_1", "Lab_Npc_List_2"]: # CDlgMidMap::OnShowDialog blendet beide aus
		var lab = _midmap_sub_item("Sub_Npc_Name", n)
		if lab != null:
			lab.visible = false
	var names = _midmap_sub_item("Sub_Npc_Name", "List_Region")
	if names is ItemList:
		names.focus_mode = Control.FOCUS_NONE
		names.item_activated.connect(func(i): midmap_route_line("npc", i))
	for kind in ["npc", "monster"]:
		var sub = "Sub_Npc_Name" if kind == "npc" else "Sub_Monster"
		for i in (MIDMAP_NPC_LINES if kind == "npc" else MIDMAP_MONSTER_LINES):
			var chk = _midmap_sub_item(sub, "Chk_%d" % (i + 1))
			if chk is BaseButton:
				chk.toggled.connect(_on_midmap_check.bind(kind, i))
			for col in [1, 2]:
				var line = _midmap_sub_item(sub, "Txt_Line%d_%d" % [i + 1, col])
				if line != null:
					line.mouse_filter = Control.MOUSE_FILTER_STOP
					line.gui_input.connect(_on_midmap_line.bind(kind, i))
					if line is Label: # eine Zeile, abgeschnitten (sonst lief ein langer Name in die nächste)
						line.autowrap_mode = TextServer.AUTOWRAP_OFF
						line.clip_text = true
						line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var mon = d.item("Sub_Monster")
	if mon != null:
		mon.gui_input.connect(_on_midmap_monster_wheel)
	var scr = _midmap_sub_item("Sub_Monster", "Scr_Dutch")
	if scr is Range:
		scr.value_changed.connect(func(v): _scroll_midmap_monsters(int(v)))

# Element eines Unterdialogs der Gebietskarte (die Namen Chk_1 ... gibt es in beiden)
func _midmap_sub_item(sub: String, item_name: String) -> Control:
	var d = dlg(MIDMAP)
	var box = d.item(sub) if d != null else null
	return box.find_child(item_name, true, false) as Control if box != null else null

func midmap_open() -> bool:
	return dialogs.has(MIDMAP) and dialogs[MIDMAP].visible

func toggle_midmap() -> void:
	if midmap_open():
		close_midmap()
	else:
		open_midmap()

func open_midmap() -> void:
	var d = dlg(MIDMAP)
	if d == null or _zones.is_empty():
		add_system(texts()["not_yet"])
		return
	_midmap_home()
	d.check_item("Rdo_Map2" if _midmap_icon_npc else "Rdo_Map1", true)
	aui.show_dialog(d)
	_update_midmap()

# Beim Laden: Marken und Kartenbild des Gebiets lesen (das erste Öffnen kostete im Spiel sonst gut 40 ms)
func warm_midmap(at: Vector3) -> void:
	if _zones.is_empty():
		return
	var zs = zones_at(at.x, at.z)
	aui.texture(str(_zones[int(zs[0]) if not zs.is_empty() else _zones.keys()[0]]["image"]))
	_midmap_tex(MIDMAP_HOST)
	for z in _zones.values():
		for m in z.get("marks", []):
			_midmap_tex(m["image"])

func close_midmap() -> void:
	if dialogs.has(MIDMAP):
		aui.hide_dialog(dialogs[MIDMAP])
	midmap_hover = Vector2(INF, INF)

# Gebiete mit Kartendaten am Ort (x, z), höchste Priorität (kleinster Wert) zuerst; sonst [0] bzw. das größte mit dem Ort
func zones_at(x: float, z: float) -> Array:
	var out = []
	if precinct != null:
		var at = Vector2(x, z)
		var ps = precinct.precincts.filter(func(p): return _zones.has(int(p["id"])) and p["poly"].size() >= 3 and Geometry2D.is_point_in_polygon(at, p["poly"]))
		ps.sort_custom(func(a, b): return int(a["priority"]) < int(b["priority"]))
		out = ps.map(func(p): return int(p["id"]))
	if out.is_empty() and _zones.has(0):
		out = [0]
	if out.is_empty():
		var best = -1
		for k in _zones:
			var r: Rect2 = _zones[k]["rect"].abs()
			if r.has_point(Vector2(x, z)) and (best < 0 or r.get_area() > _zones[best]["rect"].abs().get_area()):
				best = k
		if best >= 0:
			out = [best]
	return out

# Gebiet der eigenen Figur zeigen (CDlgMidMap::ResetHostMapInfo)
func _midmap_home() -> void:
	var zs = zones_at(_radar_pos.x, _radar_pos.z)
	if zs.is_empty():
		zs = [_zones.keys()[0]]
	var top = int(zs[0])
	var bottom = int(zs[-1])
	_midmap_host = top
	var parent = -1
	if not _zones[top]["cloud"] and _zones[top]["rect"] != _zones[bottom]["rect"]:
		parent = bottom
	show_midmap_zone(top, parent)
	midmap_follow = true

# Offene Karte des eigenen Gebiets folgt der Figur (CDlgMidMap::RenderMarks: solange bHost, ResetHostMapInfo und bei einem
# anderen Gebiet UpdateMap), z.B. aus der Stadt / Halle ins Umland; hat der Spieler selbst geblättert, bleibt sie stehen
func _midmap_follow_host() -> void:
	if not midmap_follow or _zones.is_empty() or not midmap_open():
		return
	var zs = zones_at(_radar_pos.x, _radar_pos.z)
	var top = int(zs[0]) if not zs.is_empty() else int(_zones.keys()[0])
	if top != _midmap_host:
		_midmap_home()

func show_midmap_zone(zone: int, parent: int = -1, world: int = -1, title: String = "") -> void:
	var d = dlg(MIDMAP)
	if world < 0:
		world = map_world_id
	var zones: Dictionary = _zones if world == map_world_id else _other_zones.get(world, {})
	if d == null or not zones.has(zone):
		return
	midmap_follow = false # anderes Gebiet gewählt; _midmap_home schaltet es wieder ein
	midmap_world = false
	midmap_world_id = world
	midmap_zone = zone
	midmap_region = -1
	_midmap_parent = parent
	d.set_image("Img_MidMap", aui.texture(str(zones[zone]["image"])))
	d.set_text("Title", title if title != "" else map_title)
	d.enable_item("Btn_ReturnUp", true) # vom obersten Gebiet zur Weltkarte (B31d)
	d.enable_item("Btn_Return", world != map_world_id or zone != _midmap_host)
	if _midmap_view != null:
		_midmap_view.region = PackedVector2Array()
	_midmap_monster_first = 0
	_midmap_lists()
	_update_midmap()

func _on_midmap_command(cmd: String) -> void:
	match cmd:
		"Btn_Close", "IDCANCEL":
			close_midmap()
		"Btn_Return":
			_midmap_home()
		"Btn_ReturnUp":
			if midmap_world:
				pass
			elif _midmap_parent >= 0:
				show_midmap_zone(_midmap_parent, -1, midmap_world_id)
			else:
				show_midmap_world()
		"Rdo_Map1", "Rdo_Map2": # NPC-Liste / NPC-Symbolliste (CDlgMidMap::OnCommand_Rdo_Map1 / 2)
			_midmap_icon_npc = cmd == "Rdo_Map2"
			_midmap_lists()

# Gebiete der gezeigten Welt (eigene oder über die Weltkarte geöffnete)
func _shown_zones() -> Dictionary:
	return _zones if midmap_world_id == map_world_id else _other_zones.get(midmap_world_id, {})

func midmap_own_world() -> bool:
	return midmap_world_id == map_world_id

# Welt (x, z) -> Pixel auf dem Kartenbild (rectMap des gezeigten Gebiets über das ganze Bild) und zurück
func world_to_midmap(xz: Vector2) -> Vector2:
	var r: Rect2 = _shown_zones().get(midmap_zone, {}).get("rect", Rect2())
	if r.size.x == 0.0 or r.size.y == 0.0 or _midmap_view == null:
		return Vector2(-1, -1)
	return Vector2((xz.x - r.position.x) / r.size.x * _midmap_view.size.x, (xz.y - r.position.y) / r.size.y * _midmap_view.size.y)

func midmap_to_world(px: Vector2) -> Vector2:
	var r: Rect2 = _shown_zones().get(midmap_zone, {}).get("rect", Rect2())
	if _midmap_view == null or _midmap_view.size.x <= 0.0:
		return Vector2.ZERO
	return Vector2(r.position.x + px.x / _midmap_view.size.x * r.size.x, r.position.y + px.y / _midmap_view.size.y * r.size.y)

func _midmap_hover(px: Vector2) -> void:
	if midmap_world:
		var i = midmap_region_at(px) if px.x >= 0.0 else -1
		if i != midmap_region:
			midmap_region = i
			var d = dlg(MIDMAP)
			if d != null:
				d.set_text("Lab_Coordinate", str(world_regions[i]["label"]) if i >= 0 else "")
			_midmap_view.region = midmap_region_poly(i)
			_midmap_view.queue_redraw()
		return
	midmap_hover = midmap_to_world(px) if px.x >= 0.0 else Vector2(INF, INF)
	_update_midmap_coord()

# Klick: Weltkarte -> Karte des Gebiets; eigene Welt -> Autoroute (world_screen plant über Teleporter, B31e); andere Welt ->
# Reise dorthin (Höhe unbekannt: NAN, die Route nimmt dort den untersten begehbaren Boden)
func _midmap_click(px: Vector2) -> void:
	if midmap_world:
		var i = midmap_region_at(px)
		if i >= 0:
			show_midmap_region(i)
		return
	var at = midmap_to_world(px)
	if midmap_own_world():
		map_route_requested.emit(at)
	else:
		close_midmap()
		travel_requested.emit(str(instance_paths.get(midmap_world_id, "")), Vector3(at.x, NAN, at.y), texts()["map_point"])

# Weltkarte in der Gebietskarte (B31e, wie CDlgMidMap im Weltmodus): die Weltkarte ohne Zerstörung (die Teleportsteine
# zeigt nur noch das Fenster am Teleport-NPC); Maus über einem Gebiet -> weißer Umriss und Name, Klick -> Karte des Gebiets;
# "Aktuell" zurück zum eigenen Gebiet
func show_midmap_world() -> void:
	var d = dlg(MIDMAP)
	if d == null or _midmap_view == null:
		return
	midmap_follow = false
	midmap_world = true
	midmap_region = -1
	d.set_image("Img_MidMap", _midmap_world_tex())
	d.set_text("Title", map_title)
	d.enable_item("Btn_ReturnUp", false)
	d.enable_item("Btn_Return", true)
	d.set_text("Lab_Coordinate", "")
	_midmap_view.region = PackedVector2Array()
	_midmap_monster_first = 0
	_midmap_lists()
	_update_midmap()

# Gebiet i der Weltkarte zeigen (CDlgMidMap::OnEventLButtonUp_MidMap im Weltmodus)
func show_midmap_region(i: int) -> void:
	if i < 0 or i >= world_regions.size():
		return
	var r: Dictionary = world_regions[i]
	show_midmap_zone(int(r["zone"]), -1, int(r["world"]), str(r["label"]) if int(r["world"]) != map_world_id else "")

# Faktor Pixel der Weltkarte (worldmap.dds) -> Pixel der Ansicht
func _midmap_world_scale() -> Vector2:
	var img = dlg(MIDMAP).item("Img_MidMap") as TextureRect if dlg(MIDMAP) != null else null
	var tex: Texture2D = img.texture if img != null else null
	if tex == null or _midmap_view == null or tex.get_width() <= 0:
		return Vector2.ZERO
	return _midmap_view.size / tex.get_size()

# Gebiet der Weltkarte unter dem Punkt der Ansicht, -1 ohne
func midmap_region_at(px: Vector2) -> int:
	var k = _midmap_world_scale()
	if k.x <= 0.0:
		return -1
	var at = px / k
	for i in world_regions.size():
		if Geometry2D.is_point_in_polygon(at, world_regions[i]["poly"]):
			return i
	return -1

# Umriss des Gebiets i in Pixeln der Ansicht ([] ohne)
func midmap_region_poly(i: int) -> PackedVector2Array:
	var out = PackedVector2Array()
	var k = _midmap_world_scale()
	if i < 0 or i >= world_regions.size() or k.x <= 0.0:
		return out
	for v in world_regions[i]["poly"]:
		out.append(v * k)
	return out

func _update_midmap_coord() -> void:
	var d = dlg(MIDMAP)
	if d == null:
		return
	if midmap_hover.x == INF and not midmap_own_world():
		d.set_text("Lab_Coordinate", "")
		return
	var c = midmap_hover if midmap_hover.x != INF else Vector2(_radar_pos.x, _radar_pos.z)
	d.set_text("Lab_Coordinate", "%d, %d" % [roundi(c.x), roundi(c.y)])

func _midmap_tex(file: String) -> Texture2D:
	if file == "":
		return null
	if not _mark_tex.has(file):
		_mark_tex[file] = aui.texture(file)
	return _mark_tex[file]

# Jedes Bild bei offener Karte (update_minimap): Marken und Pfeil
func _update_midmap() -> void:
	if _midmap_view == null or not midmap_open():
		return
	if midmap_world:
		_midmap_view.marks = []
		_midmap_view.arrow_at = Vector2(-1, -1)
		_midmap_view.queue_redraw()
		return
	var own = midmap_own_world()
	var z: Dictionary = _shown_zones().get(midmap_zone, {})
	var marks = []
	for m in z.get("marks", []):
		if midmap_mark_shown(m):
			marks.append([world_to_midmap(m["pos"]), _midmap_tex(m["image"])])
	for mon in _midmap_monsters():
		if _midmap_monster_shown.has(int(mon["tid"])):
			for p in mon["positions"]:
				marks.append([world_to_midmap(Vector2(p.x, p.z)), _mark_tex.get("monster")])
	if route_target != null and own:
		marks.append([world_to_midmap(Vector2(route_target.x, route_target.z)), _mark_tex.get("route")])
	var area = Rect2(Vector2.ZERO, _midmap_view.size)
	_midmap_view.marks = marks.filter(func(m): return area.has_point(m[0]))
	var at = world_to_midmap(Vector2(_radar_pos.x, _radar_pos.z)) if own else Vector2(-1, -1)
	_midmap_view.arrow_at = at if area.has_point(at) else Vector2(-1, -1)
	_midmap_view.arrow_rot = _radar_dir # Bild wie im Original: Blick +Z nach oben, +X nach rechts
	_midmap_view.queue_redraw()
	_update_midmap_coord()

# Markierung auf der Karte? Ihre Art angehakt (nach Funktion) und sie selbst nicht abgehakt (nach Name)
func midmap_mark_shown(m: Dictionary) -> bool:
	return (int(m["type"]) & _midmap_types_on) != 0 and not _midmap_hidden.has(m["desc"])

# NPC- und Monster-Liste des gezeigten Gebiets (CDlgMidMap::UpdateNpcList, vereinfacht: ohne Seiten und Suche)
# Monster-Liste der Gebietskarte: nur die Spawns der eigenen Map (andere Welten kennt der Client nicht)
func _midmap_monsters() -> Array:
	return map_monsters if midmap_own_world() and not midmap_world else []

func _midmap_lists() -> void:
	var z: Dictionary = {} if midmap_world else _shown_zones().get(midmap_zone, {}) # Weltkarte: leere Listen
	_midmap_npc_rows = z.get("marks", []).filter(func(m): return int(m["type"]) != 0)
	var names = _midmap_sub_item("Sub_Npc_Name", "List_Region")
	if names is ItemList:
		names.visible = not _midmap_icon_npc
		names.clear()
		for m in _midmap_npc_rows:
			names.add_item(str(m["desc"]))
	var combo = _midmap_sub_item("Sub_Npc_Name", "Combo_Npc")
	if combo is OptionButton:
		combo.visible = _midmap_icon_npc
		combo.select(_midmap_npc_mode)
	var by_type = _midmap_icon_npc and _midmap_npc_mode == 1
	for i in MIDMAP_NPC_LINES:
		var text = ""
		var on = false
		var has = false
		if by_type and i < _npc_mark_types.size():
			has = true
			text = str(_npc_mark_types[i][1])
			on = (int(_npc_mark_types[i][0]) & _midmap_types_on) != 0
		elif not by_type and i < _midmap_npc_rows.size():
			has = true
			text = str(_midmap_npc_rows[i]["desc"])
			on = not _midmap_hidden.has(_midmap_npc_rows[i]["desc"])
		var line = _midmap_sub_item("Sub_Npc_Name", "Txt_Line%d_2" % (i + 1))
		if line is Label:
			line.text = text
			line.visible = _midmap_icon_npc
		var chk = _midmap_sub_item("Sub_Npc_Name", "Chk_%d" % (i + 1))
		if chk is BaseButton:
			chk.visible = _midmap_icon_npc and has
			chk.set_pressed_no_signal(on)
	var mons = _midmap_monsters()
	var scr = _midmap_sub_item("Sub_Monster", "Scr_Dutch")
	if scr is Range:
		scr.max_value = maxi(0, mons.size() - MIDMAP_MONSTER_LINES)
		scr.set_value_no_signal(_midmap_monster_first)
	for i in MIDMAP_MONSTER_LINES:
		var k = _midmap_monster_first + i
		var mon = mons[k] if k < mons.size() else null
		var lv = _midmap_sub_item("Sub_Monster", "Txt_Line%d_1" % (i + 1))
		var nm = _midmap_sub_item("Sub_Monster", "Txt_Line%d_2" % (i + 1))
		if lv is Label:
			lv.text = (texts()["skill_level"] % int(mon["level"])) if mon != null else ""
		if nm is Label:
			nm.text = str(mon["name"]) if mon != null else ""
		var chk = _midmap_sub_item("Sub_Monster", "Chk_%d" % (i + 1))
		if chk is BaseButton:
			chk.visible = mon != null
			chk.set_pressed_no_signal(mon != null and _midmap_monster_shown.has(int(mon["tid"])))

func _on_midmap_npc_mode(index: int) -> void:
	_midmap_npc_mode = index
	_midmap_lists()

func _on_midmap_check(on: bool, kind: String, i: int) -> void:
	if kind == "npc" and _midmap_npc_mode == 1:
		if i < _npc_mark_types.size():
			var bit = int(_npc_mark_types[i][0])
			_midmap_types_on = (_midmap_types_on | bit) if on else (_midmap_types_on & ~bit)
	elif kind == "npc" and i < _midmap_npc_rows.size():
		if on:
			_midmap_hidden.erase(_midmap_npc_rows[i]["desc"])
		else:
			_midmap_hidden[_midmap_npc_rows[i]["desc"]] = true
	elif kind == "monster" and _midmap_monster_first + i < _midmap_monsters().size():
		var tid = int(map_monsters[_midmap_monster_first + i]["tid"])
		if on:
			_midmap_monster_shown[tid] = true
		else:
			_midmap_monster_shown.erase(tid)
	_update_midmap()

# Doppelklick auf eine Zeile: hinlaufen (NPC-Markierung bzw. nächster Spawn-Ort des Monsters)
func _on_midmap_line(event: InputEvent, kind: String, i: int) -> void:
	var mb = event as InputEventMouseButton
	if mb == null or not mb.pressed or not mb.double_click or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	midmap_route_line(kind, i)

func midmap_route_line(kind: String, i: int) -> void:
	if kind == "npc" and _midmap_icon_npc and _midmap_npc_mode == 1:
		return # Zeilen sind Arten
	if kind == "npc" and i < _midmap_npc_rows.size():
		var m: Dictionary = _midmap_npc_rows[i]
		if midmap_own_world():
			pos_route_requested.emit(Vector3(m["pos"].x, _radar_pos.y, m["pos"].y), 0, str(m["desc"]))
		else:
			close_midmap()
			travel_requested.emit(str(instance_paths.get(midmap_world_id, "")), Vector3(m["pos"].x, NAN, m["pos"].y), str(m["desc"]))
	elif kind == "monster" and _midmap_monster_first + i < _midmap_monsters().size():
		var mon: Dictionary = map_monsters[_midmap_monster_first + i]
		var best = null
		for p in mon["positions"]:
			if best == null or (p as Vector3).distance_squared_to(_radar_pos) < (best as Vector3).distance_squared_to(_radar_pos):
				best = p
		if best != null:
			pos_route_requested.emit(best, 0, str(mon["name"]))

func _on_midmap_monster_wheel(event: InputEvent) -> void:
	var mb = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_scroll_midmap_monsters(_midmap_monster_first + (-1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1))

func _scroll_midmap_monsters(first: int) -> void:
	_midmap_monster_first = clampi(first, 0, maxi(0, _midmap_monsters().size() - MIDMAP_MONSTER_LINES))
	_midmap_lists()


# ====================================================
# TELEPORTSTEIN (Win_Map_Transfer, <Skin>map_transfer.xml; Bug-Fahrplan B31b)
# ====================================================
# Nach CDlgMapTransfer: Kartenbild mit dem eigenen Teleporter und seinen Zielen (Marke nach Ortsart, grau = Stufe oder Geld
# reichen nicht). Btn_1 "Kristalltransport" = Weltkarte (worldmap_t.dds, Ziele an screen_x / screen_y = Pixel des Bildes);
# "Hineinzoomen" / "Herauszoomen" wechseln Weltkarte -> größtes -> genauestes Gebiet am eigenen Teleporter (Ziele dieser Map
# an ihrem Ort). Maus über einer Marke -> Ort, benötigte Stufe, Kosten (rot, wenn es nicht reicht); Klick -> Vorprüfung wie
# im Original (Stufe, Geld, Karawanenhandel), dann transmit_requested und zu. Abweichung: liegt der eigene Teleporter nicht
# auf der Weltkarte (screen 0 / 0, z.B. die Startgebiete in s9), öffnet das Fenster mit dem eigenen Gebiet.
# Maus über einer Marke (B31e, CDlgMapTransfer::RenderHintEffect): Punktlinie (dotline.tga, alle 6 Pixel) zum eigenen
# Teleporter; auf der Weltkarte dazu Punktlinien (AutoMove.tga) zu den Zielen dieses Ziels, die der eigene Teleporter nicht hat,
# und deren Marken halb durchsichtig (Teleport-Netz des Servers, transmit_services). Die benötigte Stufe kommt vom Server
# (npc_templates.json: je Gebiet nach den Monstern, Startgebiete 1).
# Noch nicht: Unterstadt-Ziele (is_undercity, eigene Knöpfe Btn_2 ...; die Daten haben keine), Kreis-Effekt der Marken,
# Kartennebel.
func _setup_transfer() -> void:
	var d = dlg(TRANSFER)
	if d == null:
		return
	var img = d.item("Img_Map")
	if img is TextureRect:
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_SCALE
		img.mouse_filter = Control.MOUSE_FILTER_PASS
		_transfer_view = TransferView.new()
		_transfer_view.name = "Ziele"
		_transfer_view.hud = self
		_transfer_view.size = img.size
		_transfer_view.mouse_filter = Control.MOUSE_FILTER_STOP
		_transfer_view.host_tex = aui.texture(TRANSFER_HOST)
		_transfer_view.dot_self = aui.texture(TRANSFER_DOT_SELF)
		_transfer_view.dot = aui.texture(TRANSFER_DOT)
		img.add_child(_transfer_view)
	for k in ["Txt_Place", "Txt_Lv", "Txt_Money"]:
		var c = d.item(k)
		if c is Label:
			c.autowrap_mode = TextServer.AUTOWRAP_OFF
		_transfer_colors[k] = c.self_modulate if c != null else Color.WHITE
	for i in range(2, TRANSFER_BUTTONS + 1):
		d.show_item("Btn_%d" % i, false)
	_transfer_info(-1)

func transfer_open() -> bool:
	return dialogs.has(TRANSFER) and dialogs[TRANSFER].visible

# Teleportfenster für den Dienst data (world_screen.gd _transfer_data); das NPC-Fenster geht zu
func open_transfer(data: Dictionary) -> void:
	var d = dlg(TRANSFER)
	if d == null or _transfer_view == null or data.is_empty():
		add_system(texts()["not_yet"])
		return
	close_npc()
	_transfer = data
	var me: Dictionary = data["self"]
	var zs = zones_at(me["pos"].x, me["pos"].z) if not _zones.is_empty() else []
	_transfer_top = int(zs[0]) if not zs.is_empty() else -1
	_transfer_bottom = int(zs[-1]) if not zs.is_empty() else -1
	d.set_text("Btn_1", _transfer_text("MAP_TRANSFER_CRYSTAL")) # erst hier: die Texte (item_data desc) laden im Hintergrund
	d.show_item("Btn_1", data["targets"].any(func(t): return not t["uc"]))
	aui.show_dialog(d)
	var chain = _transfer_chain()
	show_transfer_zone(chain[1] if me["screen"] == Vector2.ZERO and chain.size() > 1 else -1)

func close_transfer() -> void:
	if dialogs.has(TRANSFER):
		aui.hide_dialog(dialogs[TRANSFER])
	_transfer = {}
	transfer_hover = -1

# Zoomstufen am eigenen Teleporter: Weltkarte (-1), größtes Gebiet, genauestes (gleich große nur einmal)
func _transfer_chain() -> Array:
	var out = [-1]
	for z in [_transfer_bottom, _transfer_top]:
		if _zones.has(z) and not z in out and (out.size() == 1 or _zones[z]["rect"] != _zones[out[-1]]["rect"]):
			out.append(z)
	return out

# Bild zeigen: -1 Weltkarte, sonst Gebiet der eigenen Map
func show_transfer_zone(zone: int) -> void:
	var d = dlg(TRANSFER)
	if d == null:
		return
	transfer_zone = zone if _zones.has(zone) else -1
	d.set_image("Img_Map", _transfer_world_tex() if transfer_zone < 0 else aui.texture(str(_zones[transfer_zone]["image"])))
	var chain = _transfer_chain()
	var at = chain.find(transfer_zone)
	d.enable_item("Btn_Return", at >= 0 and at < chain.size() - 1)
	d.enable_item("Btn_ReturnUp", at > 0)
	transfer_hover = -1
	update_transfer()
	_transfer_info(-1)

# Name einer Map (Ordner, z.B. "s4") für Meldungen, sonst der Ordner
func map_display_name(m: String) -> String:
	return str(instance_names.get(m.to_lower(), m))

func _transfer_world_tex() -> Texture2D:
	return _world_tex(TRANSFER_WORLD_RESTORED % language, TRANSFER_WORLD)

func _midmap_world_tex() -> Texture2D:
	return _world_tex(MIDMAP_WORLD_RESTORED % language, MIDMAP_WORLD)

func _world_tex(restored: String, original: String) -> Texture2D:
	if ResourceLoader.exists(restored):
		var tex = load(restored) as Texture2D
		if tex != null:
			return tex
	return aui.texture(original)

func _on_transfer_command(cmd: String) -> void:
	var chain = _transfer_chain()
	var at = chain.find(transfer_zone)
	match cmd:
		"Btn_Close", "IDCANCEL":
			close_transfer()
		"Btn_1":
			show_transfer_zone(-1)
		"Btn_Return": # Hineinzoomen
			if at >= 0 and at < chain.size() - 1:
				show_transfer_zone(chain[at + 1])
		"Btn_ReturnUp": # Herauszoomen
			if at > 0:
				show_transfer_zone(chain[at - 1])

# Marken des gezeigten Bildes (beim Umschalten und wenn sich Stufe oder Geld ändern)
func update_transfer() -> void:
	if _transfer_view == null or _transfer.is_empty():
		return
	var v = _transfer_view
	var me: Dictionary = _transfer["self"]
	var marks = []
	var host = Vector2(-1, -1)
	if transfer_zone < 0:
		var tex = (dlg(TRANSFER).item("Img_Map") as TextureRect).texture
		var k = v.size / tex.get_size() if tex != null else Vector2.ZERO
		if me["screen"] != Vector2.ZERO:
			host = me["screen"] * k
		var own = {int(me["id"]): true}
		for t in _transfer["targets"]:
			own[int(t["id"])] = true
		for t in _transfer["targets"]:
			if not t["uc"] and t["screen"] != Vector2.ZERO:
				var m = _transfer_mark(t, t["screen"] * k)
				m["hints"] = _transfer_hints(int(t["id"]), own, k)
				marks.append(m)
	else:
		var r: Rect2 = _zones[transfer_zone]["rect"]
		host = _transfer_px(me["pos"], r)
		for t in _transfer["targets"]:
			if t["here"] and not t["uc"]:
				marks.append(_transfer_mark(t, _transfer_px(t["pos"], r)))
	var area = Rect2(Vector2.ZERO, v.size)
	v.host_at = host if area.has_point(host) else Vector2(-1, -1)
	v.marks = marks.filter(func(m): return area.has_point(m["at"]))
	v.hover = transfer_hover if transfer_hover < v.marks.size() else -1
	v.queue_redraw()

# Ziele des Ziels id, die der eigene Teleporter nicht selbst hat (CDlgMapTransfer::BuildHintTarget, nur auf der Weltkarte):
# [{at, tex}] aus dem Teleport-Netz des Servers (transmit_services, setzt world_screen.gd)
func _transfer_hints(id: int, own: Dictionary, k: Vector2) -> Array:
	var out = []
	var d: Dictionary = transmit_services.get(id, {})
	for t in d.get("targets", []):
		var e: Dictionary = transmit_services.get(int(t), {})
		var sc: Array = e.get("screen", [0, 0])
		if own.has(int(t)) or e.is_empty() or int(e.get("uc", 0)) != 0 or (int(sc[0]) == 0 and int(sc[1]) == 0):
			continue
		out.append({"at": Vector2(float(sc[0]), float(sc[1])) * k,
			"tex": _midmap_tex(TRANSFER_MARKS[clampi(int(e.get("loc", 0)), 0, TRANSFER_MARKS.size() - 1)])})
	return out

# Weltort -> Pixel auf dem Gebietsbild (rectMap über das ganze Bild, wie world_to_midmap)
func _transfer_px(p: Vector3, r: Rect2) -> Vector2:
	if r.size.x == 0.0 or r.size.y == 0.0:
		return Vector2(-1, -1)
	return Vector2((p.x - r.position.x) / r.size.x * _transfer_view.size.x, (p.z - r.position.y) / r.size.y * _transfer_view.size.y)

func _transfer_mark(t: Dictionary, at: Vector2) -> Dictionary:
	return {"at": at, "tex": _midmap_tex(TRANSFER_MARKS[clampi(int(t["loc"]), 0, TRANSFER_MARKS.size() - 1)]),
		"grey": not transfer_can(t), "id": int(t["id"]), "t": t}

# Kann die Figur dorthin (Stufe und Geld; CDlgMapTransfer::IsCanTransferTo)
func transfer_can(t: Dictionary) -> bool:
	return int(stats.get("level", 1)) >= int(t["level"]) and _money_total() >= int(t["fee"])

func _money_total() -> int:
	return int(stats.get("money", 0)) + int(stats.get("bind_money", 0))

# Text aus STRING_TABLE (MAP_TRANSFER_* / NPC_TRANSMIT_ERR_*), "#C" (Mitte des Bildschirms) entfernt
func _transfer_text(key: String) -> String:
	var t = game_text(key).trim_prefix("#C").strip_edges()
	return t if t != "" else key

func _transfer_hover(i: int) -> void:
	if i != transfer_hover:
		transfer_hover = i
		_transfer_info(i)
		if _transfer_view != null:
			_transfer_view.hover = i
			_transfer_view.queue_redraw()

# Ortsinfo unten (UpdateNotifyInfo): Name, benötigte Stufe, Kosten; ohne Marke unter der Maus ausgeblendet
func _transfer_info(i: int) -> void:
	var d = dlg(TRANSFER)
	if d == null:
		return
	var on = _transfer_view != null and i >= 0 and i < _transfer_view.marks.size()
	for k in ["Img_Map_Back", "Txt_Place", "Txt_Lv", "Txt_Money"]:
		d.show_item(k, on)
	if not on:
		return
	var t: Dictionary = _transfer_view.marks[i]["t"]
	d.set_text("Txt_Place", str(t["name"]))
	d.set_text("Txt_Lv", _transfer_text("MAP_TRANSFER_REQ_LEVEL").replace("%d", str(int(t["level"]))))
	d.set_color("Txt_Lv", TRANSFER_RED if int(stats.get("level", 1)) < int(t["level"]) else _transfer_colors.get("Txt_Lv", Color.WHITE))
	d.set_text("Txt_Money", _transfer_text("MAP_TRANSFER_REQ_MONEY").replace("%s", money_text(int(t["fee"]))))
	d.set_color("Txt_Money", TRANSFER_RED if _money_total() < int(t["fee"]) else _transfer_colors.get("Txt_Money", Color.WHITE))

# Klick auf eine Marke: Vorprüfung wie CDlgMapTransfer::OnEventLButtonUp, dann anfragen und schließen
func _transfer_click(i: int) -> void:
	if _transfer_view == null or i < 0 or i >= _transfer_view.marks.size():
		return
	var t: Dictionary = _transfer_view.marks[i]["t"]
	var err = ""
	if int(stats.get("level", 1)) < int(t["level"]):
		err = "NPC_TRANSMIT_ERR_LEVEL"
	elif _money_total() < int(t["fee"]):
		err = "NPC_TRANSMIT_ERR_MONEY"
	elif int(_transfer["self"].get("trade", 0)) == TRADE_ONLY:
		err = "NPC_TRANSMIT_ERR_NOTINTRADE"
	if err != "":
		add_system(_transfer_text(err))
		return
	if t.get("missing", false): # Ziel-Map in diesem Client nicht umgewandelt (B31c): Fenster bleibt offen
		add_system(texts()["map_not_here"] % str(t["name"]))
		return
	close_transfer()
	transmit_requested.emit(int(t["id"]))
