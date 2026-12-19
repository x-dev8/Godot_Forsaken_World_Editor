extends RefCounted

# ====================================================
# Protokoll zwischen Client und Server (beide Seiten nutzen diese Datei).
# Ablauf: Client verbindet (ENet) -> "hello" mit VERSION -> "register" / "login" -> ... -> "logout".
#   Anfrage  (Client -> Server)  Nummer, Name, Argumente (Dictionary)
#   Antwort  (Server -> Client)  Nummer, Code (Code.OK oder Fehler), Daten (Dictionary)
#   Meldung  (Server -> Client)  Name, Daten, ohne Antwort: "kicked" {code}, "server_closing"
# Anfragen:
#   hello     {version, client}        -> {server, version, started}
#   ping      {}                       -> {time}
#   register  {account, password}      -> {account}
#   login     {account, password, force} -> {account, account_id}
#             force (Anmeldung erzwingen): ein schon angemeldetes Konto wird getrennt, sonst
#             antwortet der Server ACCOUNT_ONLINE
#   logout    {}                       -> {}
#   char_list   {}                     -> {chars: [{id, slot, name, race, class, gender, level,
#                                          appearance, map, last_played}], max,
#                                          classes: ["<Rasse>_<Klasse>_<Geschlecht>" mit Vorlage]}
#   char_create {name, race, class, gender, appearance: {face, mask, hair, skin, hair_color}}
#                                      -> {char}
#   char_delete {id}                   -> {}
#   char_enter  {id}                   -> {char, world, map, pos, dir, hp, mp, exp, money, max_hp, max_mp,
#                                          exp_next}  (Höchstwerte nach Klasse und Stufe, EXP bis zur
#                                          nächsten Stufe; 0 = höchste Stufe)
#   (char_* nur angemeldet; Rasse 1 - 6, Klasse wie clsconfig, Geschlecht 0 / 1)
#   world_ready {}                     -> {id, npcs}   Map geladen: die gewählte Figur steht in der
#                                      Welt; npcs = Anzahl NPCs / Monster in Sicht (npc_enter folgt)
#   world_leave {}                     -> {}     zurück zur Figurenauswahl (Position gespeichert)
#   target  {id}                       -> {id, kind, level, hp, max_hp, mp, max_mp, ...}   Ziel wählen:
#                                          kind "monster" / "npc" (dazu tid) oder "player" (dazu name,
#                                          race, class); nur sichtbare und wählbare Figuren, auch die
#                                          eigene, sonst TARGET_INVALID; id 0 = abwählen -> {id: 0}
#   chat    {channel, text, to}        -> {}     channel CHAT_SAY ("Sagen"): geht als Meldung
#                                          chat {channel, id, name, text} an alle Figuren derselben Map
#                                          im Umkreis SAY_RANGE, auch an den Sender; CHAT_WORLD ("Welt"): an alle
#                                          Figuren in der Welt; CHAT_WHISPER ("PN"): an die Figur to (Name, ohne
#                                          Groß- / Kleinschreibung; nicht da -> CHAT_NO_TARGET) und an den Sender
#                                          (mit to); Text 1 - CHAT_MAX Zeichen ohne Steuerzeichen (sonst
#                                          CHAT_INVALID), höchstens CHAT_BURST Nachrichten in CHAT_WINDOW s (sonst
#                                          CHAT_TOO_FAST)
#   quest_accept   {npc, id}           -> {id}   Quest beim NPC (Objekt-ID) annehmen (NPC_GIVE_TASK)
#   quest_complete {npc, id}           -> {id}   laufende Quest beim NPC abschließen (NPC_COMPLETE_TASK)
#   quest_abandon  {id}                -> {id}   Quest der obersten Ebene aufgeben (nur mit giveup)
#   world_ready liefert dazu quests {active: [[ID, Fortschritt]], done: [IDs]} (nach der
#   automatischen Vergabe), stats (wie die Meldung stats) und inventory (wie die Meldung inventory)
#   equip     {pos}                    -> {slot}  Gegenstand vom Taschenplatz anlegen (Platz = Bit der
#                                          equip_mask); was dort lag, kommt an den Taschenplatz
#   unequip   {slot, pos}              -> {pos}   ablegen, an Taschenplatz pos (-1 / belegt: der erste freie)
#   move_item {from, to}               -> {}      Taschenplätze tauschen bzw. Stapel zusammenlegen
#   gather    {id}                     -> {id, time}  an einem Sammelpunkt (Objekt-ID) sammeln, Dauer s;
#                                          das Ergebnis kommt als gather_end
#   gather_cancel {}                   -> {}      Sammeln abbrechen
#   char_enter liefert dazu equip [[Platz, ID]] (Modell der eigenen Figur)
#   attack    {id}                     -> {id, interval, range}  Normalangriff auf ein Monster, wiederholt
#                                          alle interval s, solange es in Reichweite ist und lebt
#   attack_stop {}                     -> {}      Normalangriff beenden
#   revive    {}                       -> {pos}   tot: am Wiederbelebungspunkt mit 10 % HP / MP aufstehen
#   world_ready liefert dazu dead (tot gespeichert: Wiederbeleben nötig)
#   skill_seen {ids}                   -> {new}   Fertigkeiten aus dem Fenster "Neue Fertigkeiten" weggelegt
#   shortcut  {bar, slot, id}          -> {bar, slot, id}  Platz einer Schnellleiste (0 unten, 1 rechts,
#                                          Plätze 0 - 9) mit einer bekannten Fertigkeit belegen, id 0 = leeren
#   world_ready liefert dazu skills {skills: [[ID, Stufe]], new: [IDs], shortcuts: [[Leiste, Platz, ID]],
#   info: {ID: Werte}, cool: {ID: ms}}; Meldungen skill_new {id, level} (gelernt), skill_level {id, level},
#   skill_info {id, info} (Werte geändert)
#   Werte einer Fertigkeit (server/skills.gd info): mp, time (Zauberzeit ms), cool (Abklingzeit ms), cast
#   (Annäherung m), range (größte Weite m), min (kleinste Weite m), type (1 Angriff, 2 Segen, 3 Fluch,
#   4 passiv ...), approach (Zielart), instant, act (Aktion der eigenen Figur), auto (danach Normalangriff),
#   usable (lässt sich schon einsetzen)
#   skill_cast {id, target, pos}        -> {id, time}  Fertigkeit auf ein Ziel (Monster) einsetzen; Zaubern
#                                          time ms, dann Wirkung (hit mit skill), Mana und Abklingzeit; pos
#                                          (optional) = Position jetzt (das letzte MOVE kann 0,1 s alt sein und
#                                          beim Ankommen nach dem Rennen sähe das nächste wie Bewegung aus)
#   skill_cancel {}                     -> {}     Zaubern abbrechen (Bewegung)
#   Meldungen: skill_start {src, id, dst, time, act} (jemand in Sicht zaubert; nicht an den Zaubernden),
#   skill_end {src, id, ok} (fertig bzw. ok = false abgebrochen; auch an den Zaubernden), cooldown {id, ms}
#   (Abklingzeit läuft), hit enthält bei Fertigkeiten skill (ID) und elapsed (ms seit Beginn des Zauberns)
#   Statuseffekte (server/buffs.gd): Meldung buffs {id, list: [[Effekt, Stapel, Rest ms (0 = ohne Ende), Dauer ms,
#   Sichtbar-Index (light der Vorlage, -1 = keiner; GFX am Modell aus buff_gfx.lua)]]} (Effekte einer Figur / eines
#   Monsters in Sicht geändert, auch an die Figur selbst; beim Erscheinen in Sicht mit Effekten ebenso), heal {src,
#   dst, amount, buff, hp, max_hp} (Heilung durch einen Effekt), hit mit buff (Effekt-ID) = Schaden über Zeit; target
#   und world_ready liefern buffs (Liste wie oben); stats enthält speed_add (m/s aus Tempo-Effekten)
#   Kontrolle (F5): Meldung seal {root, silent, melee, idle, diet, disarm, invincible} (bool, nur an die Figur selbst)
#   bei jeder Änderung ihrer Siegel: root = keine Bewegung (MOVE wird zurückgesetzt), silent = keine Fertigkeiten
#   außer dizzy-fähigen (skill_info dizzy), melee = kein Normalangriff, idle = betäubt (alles davon), disarm = nur
#   Fertigkeiten mit skill_info handfree; abgewiesen mit SKILL_SEALED / ATTACK_SEALED; hit mit immune = true:
#   das Ziel ist unverwundbar (kein Schaden)
#   Startfertigkeiten (F6): skill_cast target bei Stärkungen = ein Spieler in Sicht, sonst (0, Monster, eigene ID) die
#   eigene Figur; skill_info enthält bless (Stärkung), self (nur auf sich, Zielart 5), move (1 = Ansturm); Meldung
#   skill_move {id, pos, time} (Ansturm: die Figur läuft in time ms nach pos, an alle in Sicht und den Zaubernden);
#   hit mit nodmg = Fluch ohne Schaden (nur Treffer); das Stadtportal (Wirkung gohome) setzt per pos_correct
#   Version 15: hit mit bless = true = Stärkung trifft (nur Treffer-GFX des Angriffspunkts, keine Zahl; an alle in
#   Sicht); heal amount = ganzer Heilbetrag, auch bei vollem Leben; world_ready towns [[x, y, z], ...] = Stadtpunkte
#   der Welt (Stadtportal und Wiederbeleben führen zum nächsten; Client: Name der Rückkehrstadt im Stadtportal-Text)
#   Version 16 (F7): skill_info passive (wirkt von selbst, skill_cast -> SKILL_PASSIVE) und switch (Schalter);
#   skill_cast auf einen eingeschalteten Schalter schaltet ihn aus -> {id, time: 0, off: true} (ohne Kosten, auch in
#   der Abklingzeit); Meldung skill_switch {id, on} (Schalter an / aus, auch wenn seine Effekte enden); world_ready
#   skills.switched [IDs]; debug_skill {id, level} -> {id, level} (Tests, nur mit debug_commands): Fertigkeit lernen
#   Version 17 (F8): world_ready skills.catalog [[ID, nächste Stufe (0 = ausgelernt), benötigte Stufe, Kosten Kupfer,
#   max_learn, type, use, Stufe der ersten Lernstufe]] = Klassen-Fertigkeiten der Figur (bis Stufe 20 lernt sie sie von selbst: skill_new / skill_level);
#   skill_learn {id} -> {id, level, cost} (darüber gegen Gold; SKILL_NOT_LEARNABLE / SKILL_MAXED / SKILL_LEVEL_LOW
#   {need} / SKILL_PREREQ {skill, level} / NOT_ENOUGH_MONEY {cost}); Meldungen skill_catalog {list} (nach dem Lernen),
#   skill_forget {id} (Quest-Belohnung del_skill); Quest-Belohnungen lehren Fertigkeiten (Rassen-Segen u.a.);
#   debug_char {level, money} -> {level, money} (Tests, nur mit debug_commands: Stufe / Geld setzen, lernt bis Stufe 20);
#   stats attr enthält res [8] (Widerstand physisch, Erde, Wasser, Feuer, Wind, Licht, Dunkel, PvE) und mas [8]
#   (Meisterschaft ebenso)
# Version 18 (Zwischen-Fahrplan Z1): world_ready skills.race [[ID, type, use]] (Rassen-Fertigkeiten der Figur für den
#   K-Reiter Rasse, auch noch nicht erhaltene); Rassen-Segen und Werwolf-Verwandlung kommen aus versteckten Quests
#   (quest_event ohne Anzeige); quests active-Fortschritt n (Methode 11: so oft ist die gesuchte Quest erfüllt);
#   quest_event "new" mit items [[ID, Anzahl, Platz]] (bei der Vergabe ausgehändigte Gegenstände)
# Version 19 (Z3): quest_where {kind ("mon" Monster-Vorlage / "item" Gegenstand einer laufenden Quest), id, quest} -> {map,
#   world (-1 = anderes Gebiet), pos} nächster Ort des Ziels für die Autoroute (Monster: lebende Figur der Vorlage; Gegenstand:
#   Sammelpunkt mit task_in / task_out = quest oder dem Gegenstand im Ertrag), sonst TARGET_INVALID
# Version 20 (Z4): zweite Währung Seelenmünzen (bind_money, Kupfer; gebunden): stats bind_money, quest_event bind
#   (Quest-Belohnung, mit Stufenfaktor), kill bind (Monstergeld); skill_learn {id, gold} zahlt zuerst mit Seelenmünzen;
#   reichen sie nicht -> NOT_ENOUGH_BIND_MONEY {cost, bind}, mit gold = true deckt Gold den Rest (fehlt auch das:
#   NOT_ENOUGH_MONEY {cost}); Antwort {id, level, cost, bind, gold} (bezahlt je Währung); debug_char {level, money,
#   bind_money}
# Version 21 (Z5): item_use {pos} -> {pos, id, time} (Quest-Würfel wie der EXP-Cocktail: nach time s use_end {pos, id, ok},
#   Bewegen bricht ab; ITEM_NOT_USABLE, sonst der Code der Quest-Bedingung); quest_accept mit npc 0 für Fenster-Quests (ui,
#   Essenz-Tausch in Win_LvupAward); Quest-EXP mit Stufenfaktor; Quests mit Mindeststufe (Server-tasks.data);
#   QUEST_LIMIT (max_fin: Quest in diesem Zeitraum schon so oft erfüllt, z.B. Cocktail-Tausch 5 / Tag)
# Version 22 (Gegenstände): item_destroy {pos, id} -> {pos} (ganzer Stapel weg wie c2s_CmdDestroyItem; ITEM_INVALID wenn dort
#   nicht id liegt, ITEM_NOT_DESTROYABLE bei proc 0x400); gather: GATHER_NEED_TOOL, wenn der Sammelpunkt ein Werkzeug
#   verlangt (tools) und keins in der Tasche ist - das Werkzeug wird nach Wahrscheinlichkeit verbraucht (Fackel-Quests)
# Version 23 (Bug-Fahrplan B17): item_use auf einen Fertigkeits-Gegenstand (cast, z.B. 44134 "Blut des Werwolfgottes")
#   -> {id (Gegenstand), pos, skill, time (ms), act}: die Fertigkeit wird gewirkt wie ein Einsetzen (skill_start an die
#   anderen, skill_end an alle; SKILL_BUSY, SKILL_COOLDOWN, SKILL_LEVEL_LOW); Quest-Belohnungen mit buff wirken eine
#   Fertigkeit auf die Figur (Effekte kommen mit buffs); debug_item {id, count} -> {pos} (Tests, nur mit debug_commands:
#   Gegenstand in die Tasche)
# Version 24 (B19 Quest aufgeben): quest_where kind "npc" (NPC-Vorlage: Ort aus den Spawn-Daten des Servers - die
#   task_npc.data des Clients ist neuer, z.B. Werwolf-NPCs in s43 statt s31); quest_abandon zieht wie im Original die
#   Gegenstände der Quest ein (mitgegebene, mit clear gesammelte / erbeutete) und löscht Quests mit giveup_clear ganz
#   (kein quest_event "failed")
# Version 25 (B31b Teleportstein): transmit {npc, target} -> {target, pos, fee, bind, gold} Teleport-Dienst des NPCs
#   (Objekt-ID, Vorlage mit services.transmit) zum Ziel target (ID eines NPC_TRANSMIT_SERVICE aus dessen Zielliste): höchstens
#   10 m entfernt, Stufe >= required_level, Gebühr fee (Kupfer, zuerst Seelenmünzen, Rest Goldmünzen) -> pos_correct an den
#   Zielort; TRANSMIT_INVALID (kein solcher NPC / Dienst / Ziel), TRANSMIT_TOO_FAR, TRANSMIT_LEVEL, NOT_ENOUGH_MONEY {cost},
#   TRANSMIT_WORLD (Ziel in einer Welt, deren Map der Server nicht hat), YOU_ARE_DEAD; Ziel in einer anderen Welt (B31c):
#   Antwort mit change = true, map, world und enter (Figur wie die Antwort von char_enter) - die Figur ist aus der Welt, der
#   Client lädt die Map und meldet world_ready (ohne neue Anmeldung);
#   npc_services {npc} -> {npc, transmit, self, targets} Dienste des NPCs nach den Server-Daten (das NPC-Fenster fragt beim
#   Öffnen; die elements.data des Clients ist neuer und weicht ab, z.B. hat Teleporter Gordon in s9 dort keinen Teleport-
#   Dienst, viele Teleportsteine stehen dort auf 0); self / targets je {id, name (englisch), world, map ("" = Server hat die
#   Map nicht), pos, screen, fee, level, loc, uc, trade}; TARGET_INVALID, wenn es den NPC in der Map nicht gibt;
#   transmit_graph {} -> {services: {ID: Dienst wie oben + targets [IDs]}, stones: [{map, tid, sid, pos}]} Teleport-Netz aller
#   Teleporter der geladenen Maps (Autoroute über Teleporter, B31d)
#   debug_state {state, target, time, values} -> {ok}   Effekt anlegen (Tests; nur mit Server-Einstellung
#                                       debug_commands, sonst NOT_ALLOWED); target 0 = die eigene Figur
#   debug_world {world, pos} (Tests, nur mit debug_commands; Performance-Fahrplan P5-A): Weltwechsel ohne Teleporter wie
#   transmit mit change (Antwort change, map, world, pos, enter)
#   debug_pos {pos} (Tests, nur mit debug_commands; Schwimmen): in derselben Map versetzen -> pos_correct dorthin
#   debug_refresh {} (Tests, nur mit debug_commands; Effekt-Prüfstand P8): Abklingzeiten weg, HP / MP voll -> stats
# Welt (nach world_ready):
#   MOVE   Client -> Server, unzuverlässig, 10 / s: Position x, y, z, Richtung (Bogenmaß), Zustand
#   STATE  Server -> Client, unzuverlässig, bis 10 / s: [[id, x, y, z, Richtung, Zustand], ...] der
#          sichtbaren anderen Figuren, die sich geändert haben (unveränderte spätestens jede Sekunde)
#   Meldungen: player_enter {id, name, race, gender, class, level, appearance, pos, dir} (kommt in Sicht),
#   player_leave {id}, pos_correct {pos, dir} (Bewegung abgelehnt, Figur zurücksetzen)
#   Quests: quests {active, done} (Zustand nach jeder Änderung), quest_event {id, kind ("new" /
#   "done" / "failed" / "bag_full"), exp, gold, bind, items: [[ID, Anzahl, Platz]]}, stats {level, exp,
#   exp_next, hp, max_hp, mp, max_mp, money, bind_money, attr: {dmg: [min, max], def, hit, eva, crit, crit_dmg,
#   anti_crit, anti_crit_dmg}}
#   Inventar: inventory {size, bag: [[Platz, ID, Anzahl]], equip: [[Platz, ID]]} (nach jeder Änderung),
#   gather_end {id, ok, items: [[ID, Anzahl]]} (Sammeln fertig bzw. abgebrochen), player_equip {id,
#   equip} (Ausrüstung einer sichtbaren Figur geändert; player_enter enthält equip ebenso)
#   Kampf: hit {src, dst, dmg, miss, crit, hp, max_hp} (Treffer in Sicht, src / dst Figur oder Monster),
#   die {id} / revive {id, pos} (Spieler in Sicht stirbt / steht wieder auf; player_enter enthält dead),
#   kill {id, tid, exp, bind} (eigener Todesstoß; bind = Seelenmünzen); Monster sterben mit npc_leave {die: true}
# NPCs und Monster (IDs ab NPC_ID_BASE, Vorlage = ID in elements.data), zuverlässige Meldungen:
#   npc_enter {list: [[id, Vorlage, x, y, z, Richtung, Stufe, Gang], ...]}  kommen in Sicht
#             Gang = [] (steht) oder [Ziel x, y, z, Tempo m/s] (läuft gerade dorthin)
#   npc_move  {id, pos, to, speed}  läuft von pos nach to und bleibt dort stehen
#   npc_leave {ids, die, info}      aus der Sicht bzw. gestorben (die = true); info (nur Tode mit Rückstoß / Kugeln): {"ID":
#             {knock: [x, y, z] Ziel des Rückstoßes der Leiche, soul: {to: Spieler-ID, n: [grün, gelb]} Seelen-Kugeln}}
# Zustand: MOVE_STAND, MOVE_WALK, MOVE_RUN, MOVE_JUMP, MOVE_SWIM (schwimmt), MOVE_FLOAT (treibt im Wasser)
# Version 26 (Himmel-Fahrplan, eigene Gegenstände): clock / world_ready moon (feste Mondphase 0 .. 1 von Hand, -1 =
#   Mondkalender); free_item {id} -> {pos} eigener Gegenstand gratis in die Tasche (custom_items.gd free, z.B. Trank der
#   Vollendung aus Shylias Markt; BAD_REQUEST, BAG_FULL); item_use auf einen eigenen Gegenstand mit Wirkung (Trank der
#   Vollendung: nach 2 s Höchststufe wie ein Aufstieg, stats) bzw. LEVEL_MAX, wenn die Figur sie schon hat
# Version 27 (Video-Fahrplan V5): npc_leave mit info (Rückstoß der Leiche, Seelen-Kugeln zum Spieler)
# Version 28 (Schwimmen): Zustände MOVE_SWIM / MOVE_FLOAT (wie GP_MOVE_WATER des Originals) in MOVE und STATE
# Version 29 (GUI-Fahrplan): chat-Kanäle CHAT_WORLD (alle Figuren) und CHAT_WHISPER (to: Name) mit CHAT_NO_TARGET; Schnellleisten
#   0 - 5; inventory mit task / task_size (Quest-Tasche); stats mit exp_split
# Version 30 (Fertigkeits-Tränke): skill_catalog / world_ready catalog je Eintrag mit 9. Wert Buch (Figurenstufe des ersten
#   Fertigkeitsbuchs, wenn es die Fertigkeit nur aus Büchern gibt; grau im K-Fenster); item_use der Tränke
#   quest_skills / tome_skills -> SKILLS_KNOWN, wenn die Figur alle schon kennt
# Version 31 (Tränke): item_use auf einen Lebens- / Manatrank -> {pos, id, time 0, cool ms}, ITEM_COOLDOWN; free_item auch für
#   die Gratis-Tränke (custom_items.gd FREE_POTIONS, FREE_POTION_COUNT Stück) -> {pos, count}
# VERSION bei jeder Änderung erhöhen, die ältere Clients nicht verstehen.
# Die Codes TIMEOUT, DISCONNECTED, NOT_CONNECTED, CONNECT_FAILED setzt der Client selbst.
# ====================================================

const VERSION = 31
const DEFAULT_PORT = 29000
const REQUEST_TIMEOUT = 10.0 # Sekunden bis eine Anfrage ohne Antwort scheitert
# ENet-Zeitlimits je Verbindung (ENetPacketPeer.set_timeout): erst nach NET_TIMEOUT_MS ohne Bestätigung (spätestens nach
# dem Doppelten) gilt die Gegenseite als weg. Die ENet-Vorgabe (5 s) warf Clients hinaus, die beim Laden einer großen Map
# (s31) mehrere Sekunden nicht antworten (Bug-Fahrplan B16); der Server nimmt seine Einstellung net_timeout (s).
const NET_TIMEOUT_LIMIT = 32
const NET_TIMEOUT_MS = 30000
# Im Ladebildschirm (Figur gewählt bzw. Weltwechsel, bis world_loaded; Performance-Fahrplan 4 S2): ein langsamer Rechner
# blockiert beim Einhängen der Karte und beim Vorwärmen unter OpenGL lange (Test-Laptop: Minuten) - dort warten beide Seiten
# länger; der Server nimmt seine Einstellung net_timeout_load (s)
const NET_LOAD_TIMEOUT_MS = 300000
const CONNECT_TIMEOUT = 8.0
const HELLO_TIMEOUT = 15.0 # Server trennt Verbindungen ohne "hello" ...
const LOGIN_TIMEOUT = 300.0 # ... und ohne Anmeldung

const MOVE_STAND = 0
const MOVE_WALK = 1
const MOVE_RUN = 2
const MOVE_JUMP = 3
const MOVE_SWIM = 4 # im Wasser unterwegs (游泳前进)
const MOVE_FLOAT = 5 # im Wasser auf der Stelle (游泳站立)
const SWIM_SPEED = 3.0 # m/s, CECHostPlayer::GetSwimSpeed (fest, ohne Tempo-Effekte)
const WALK_SPEED = 1.35 # m/s, elements.data CHARRACTER_CLASS_CONFIG (alle Klassen gleich)
const RUN_SPEED = 4.0
const MOVE_RATE = 10.0 # Positionen je Sekunde (MOVE und STATE)
const VIEW_RANGE = 120.0 # m: Figuren, NPCs und Monster in diesem Umkreis sieht der Spieler
const NPC_ID_BASE = 1 << 30 # IDs von NPCs und Monstern (Figuren haben kleinere)
const CHAT_SAY = 0 # Kanal "Sagen" (GP_CHAT_LOCAL)
const CHAT_WORLD = 1 # Kanal "Welt" (GP_CHAT_FARCRY): alle Figuren in der Welt
const CHAT_WHISPER = 4 # Kanal "PN" (GP_CHAT_WHISPER): eine Figur nach Namen
const SAY_RANGE = 120.0 # m
const CHAT_MAX = 120 # Zeichen je Nachricht
const CHAT_BURST = 5 # Nachrichten ...
const CHAT_WINDOW = 5.0 # ... in so vielen Sekunden

# Konto-Namen: Buchstabe, dann Buchstaben / Ziffern / _ (Groß- und Kleinschreibung zählt nicht)
const ACCOUNT_MIN = 4
const ACCOUNT_MAX = 20
const PASSWORD_MIN = 6
const PASSWORD_MAX = 64

enum Code {
	OK = 0,
	# vom Client selbst gesetzt
	NOT_CONNECTED = 1,
	CONNECT_FAILED = 2,
	TIMEOUT = 3,
	DISCONNECTED = 4,
	# Anfrage
	BAD_REQUEST = 10,
	UNKNOWN_REQUEST = 11,
	NOT_READY = 12,
	VERSION_MISMATCH = 13,
	TOO_MANY_REQUESTS = 14,
	SERVER_ERROR = 15,
	SERVER_CLOSING = 16,
	# Konto
	NOT_LOGGED_IN = 20,
	ALREADY_LOGGED_IN = 21,
	NAME_INVALID = 22,
	NAME_TAKEN = 23,
	PASSWORD_INVALID = 24,
	WRONG_LOGIN = 25,
	ACCOUNT_BANNED = 26,
	TOO_MANY_ATTEMPTS = 27,
	LOGGED_IN_ELSEWHERE = 28,
	ACCOUNT_ONLINE = 29,
	# Figuren
	CHAR_NAME_INVALID = 30,
	CHAR_NAME_TAKEN = 31,
	CHAR_LIMIT = 32,
	CLASS_CLOSED = 33,
	CHAR_NOT_FOUND = 34,
	NOT_IN_WORLD = 35,
	# Welt
	TARGET_INVALID = 36,
	CHAT_INVALID = 37,
	CHAT_TOO_FAST = 38,
	# Quests
	QUEST_INVALID = 40,
	QUEST_NOT_HERE = 41,
	QUEST_CONDITIONS = 42,
	QUEST_NOT_ACTIVE = 43,
	QUEST_NOT_DONE = 44,
	QUEST_BAG_FULL = 45,
	QUEST_NO_GIVEUP = 46,
	QUEST_LIMIT = 47,
	# Inventar, Sammeln
	ITEM_INVALID = 50,
	ITEM_CANNOT_EQUIP = 51,
	ITEM_REQUIREMENTS = 52,
	BAG_FULL = 53,
	GATHER_INVALID = 54,
	GATHER_TOO_FAR = 55,
	GATHER_NO_TASK = 56,
	GATHER_BUSY = 57,
	GATHER_NEED_TOOL = 58,
	ITEM_NOT_USABLE = 59,
	ITEM_NOT_DESTROYABLE = 49,
	# Kampf
	ATTACK_INVALID = 60,
	YOU_ARE_DEAD = 61,
	NOT_DEAD = 62,
	LEVEL_MAX = 63,
	# Fertigkeiten
	SKILL_UNKNOWN = 70,
	SHORTCUT_INVALID = 71,
	SKILL_COOLDOWN = 72,
	NO_MANA = 73,
	OUT_OF_RANGE = 74,
	TOO_CLOSE = 75,
	SKILL_BUSY = 76,
	SKILL_NOT_YET = 77,
	NO_TARGET = 78,
	SKILL_SEALED = 79,
	ATTACK_SEALED = 80,
	NOT_ALLOWED = 81,
	SKILL_PASSIVE = 82,
	SKILL_NOT_LEARNABLE = 83,
	SKILL_MAXED = 84,
	SKILL_LEVEL_LOW = 85,
	SKILL_PREREQ = 86,
	NOT_ENOUGH_MONEY = 87,
	NOT_ENOUGH_BIND_MONEY = 88,
	NEED_WEAPON = 89, # Fertigkeit ohne angelegte Waffe (CheckCastCondition 11, nur handfree_usable geht)
	# Teleport
	TRANSMIT_INVALID = 90,
	TRANSMIT_TOO_FAR = 91,
	TRANSMIT_LEVEL = 92,
	TRANSMIT_WORLD = 93,
	CHAT_NO_TARGET = 94, # PN an eine Figur, die nicht angemeldet ist
	SKILLS_KNOWN = 95, # Fertigkeits-Trank: die Figur kennt alle seine Fertigkeiten schon
	ITEM_COOLDOWN = 96, # Trank: die Abklingzeit seiner Gruppe läuft noch
}

const TEXTS = {
	Code.OK: "OK",
	Code.NOT_CONNECTED: "Nicht mit dem Server verbunden.",
	Code.CONNECT_FAILED: "Server nicht erreichbar.",
	Code.TIMEOUT: "Der Server antwortet nicht.",
	Code.DISCONNECTED: "Verbindung zum Server getrennt.",
	Code.BAD_REQUEST: "Ungültige Anfrage.",
	Code.UNKNOWN_REQUEST: "Unbekannte Anfrage.",
	Code.NOT_READY: "Verbindung noch nicht bereit.",
	Code.VERSION_MISMATCH: "Client und Server haben verschiedene Versionen.",
	Code.TOO_MANY_REQUESTS: "Zu viele Anfragen.",
	Code.SERVER_ERROR: "Fehler auf dem Server.",
	Code.SERVER_CLOSING: "Der Server wird beendet.",
	Code.NOT_LOGGED_IN: "Nicht angemeldet.",
	Code.ALREADY_LOGGED_IN: "Bereits angemeldet.",
	Code.NAME_INVALID: "Kontoname ungültig (4 - 20 Zeichen: Buchstabe, dann Buchstaben, Ziffern oder _).",
	Code.NAME_TAKEN: "Diesen Kontonamen gibt es schon.",
	Code.PASSWORD_INVALID: "Passwort ungültig (6 - 64 Zeichen).",
	Code.WRONG_LOGIN: "Kontoname oder Passwort falsch.",
	Code.ACCOUNT_BANNED: "Dieses Konto ist gesperrt.",
	Code.TOO_MANY_ATTEMPTS: "Zu viele Fehlversuche, bitte später erneut versuchen.",
	Code.LOGGED_IN_ELSEWHERE: "Mit diesem Konto hat sich jemand anderes angemeldet.",
	Code.ACCOUNT_ONLINE: "Dieses Konto ist schon angemeldet. Mit \"Anmeldung erzwingen\" wird die andere Sitzung getrennt.",
	Code.CHAR_NAME_INVALID: "Ungültiger Name (2 - 12 Buchstaben oder Ziffern, vorn ein Buchstabe, keine unerlaubten Wörter).",
	Code.CHAR_NAME_TAKEN: "Diesen Namen gibt es schon.",
	Code.CHAR_LIMIT: "Es sind schon alle Plätze für Figuren belegt.",
	Code.CLASS_CLOSED: "Diese Klasse ist noch nicht offen. Bitte wähle eine andere Klasse.",
	Code.CHAR_NOT_FOUND: "Diese Figur gibt es nicht.",
	Code.NOT_IN_WORLD: "Keine Figur ausgewählt.",
	Code.TARGET_INVALID: "Dieses Ziel kann nicht gewählt werden.",
	Code.CHAT_INVALID: "Diese Nachricht kann nicht gesendet werden.",
	Code.CHAT_TOO_FAST: "Ihr sprecht zu schnell, bitte wartet kurz.",
	Code.QUEST_INVALID: "Diese Quest gibt es nicht.",
	Code.QUEST_NOT_HERE: "Diese Quest gibt es nicht bei diesem NPC, oder Ihr seid zu weit entfernt.",
	Code.QUEST_CONDITIONS: "Ihr erfüllt die Bedingungen für diese Quest nicht.",
	Code.QUEST_NOT_ACTIVE: "Diese Quest habt Ihr nicht.",
	Code.QUEST_NOT_DONE: "Diese Quest ist noch nicht erfüllt.",
	Code.QUEST_BAG_FULL: "Euer Inventar ist voll.",
	Code.QUEST_NO_GIVEUP: "Diese Quest kann nicht aufgegeben werden.",
	Code.QUEST_LIMIT: "Das habt Ihr in diesem Zeitraum schon zu oft getan.",
	Code.ITEM_INVALID: "Diesen Gegenstand gibt es dort nicht.",
	Code.ITEM_CANNOT_EQUIP: "Diesen Gegenstand kann man nicht anlegen.",
	Code.ITEM_REQUIREMENTS: "Ihr erfüllt die Bedingungen für diesen Gegenstand nicht (Stufe, Klasse, Rasse oder Geschlecht).",
	Code.BAG_FULL: "Euer Inventar ist voll.",
	Code.GATHER_INVALID: "Hier kann nichts gesammelt werden.",
	Code.GATHER_TOO_FAR: "Ihr seid zu weit entfernt.",
	Code.GATHER_NO_TASK: "Dafür fehlt Euch die passende Quest.",
	Code.GATHER_BUSY: "Hier wird schon gesammelt.",
	Code.ITEM_NOT_USABLE: "Dieser Gegenstand lässt sich nicht benutzen.",
	Code.GATHER_NEED_TOOL: "Euch fehlt das passende Werkzeug.",
	Code.ITEM_NOT_DESTROYABLE: "Dieser Gegenstand kann nicht zerstört werden.",
	Code.ATTACK_INVALID: "Dieses Ziel kann nicht angegriffen werden.",
	Code.YOU_ARE_DEAD: "Ihr seid tot.",
	Code.NOT_DEAD: "Ihr seid nicht tot.",
	Code.LEVEL_MAX: "Ihr habt die Höchststufe schon erreicht.",
	Code.SKILL_UNKNOWN: "Diese Fertigkeit kennt Ihr nicht.",
	Code.SHORTCUT_INVALID: "Diesen Platz gibt es nicht.",
	Code.SKILL_COOLDOWN: "Diese Fertigkeit ist noch nicht bereit.",
	Code.NO_MANA: "Nicht genug Mana.",
	Code.OUT_OF_RANGE: "Das Ziel ist zu weit entfernt.",
	Code.TOO_CLOSE: "Das Ziel ist zu nah.",
	Code.SKILL_BUSY: "Ihr wirkt gerade eine andere Fertigkeit.",
	Code.SKILL_NOT_YET: "Diese Fertigkeit lässt sich noch nicht einsetzen.",
	Code.NO_TARGET: "Kein gültiges Ziel ausgewählt.",
	Code.SKILL_SEALED: "Diese Fertigkeit könnt Ihr gerade nicht einsetzen.",
	Code.NEED_WEAPON: "Ihr müsst bewaffnet sein, um diese Fähigkeit zu verwenden.",
	Code.ATTACK_SEALED: "Ihr könnt gerade nicht angreifen.",
	Code.NOT_ALLOWED: "Das ist auf diesem Server nicht erlaubt.",
	Code.SKILL_PASSIVE: "Passive Fertigkeiten wirken von selbst.",
	Code.SKILL_NOT_LEARNABLE: "Diese Fertigkeit könnt Ihr nicht lernen.",
	Code.SKILL_MAXED: "Diese Fertigkeit hat schon ihre höchste lernbare Stufe.",
	Code.SKILL_LEVEL_LOW: "Eure Stufe reicht dafür noch nicht.",
	Code.SKILL_PREREQ: "Dafür fehlt Euch noch eine andere Fertigkeit.",
	Code.NOT_ENOUGH_MONEY: "Ihr habt nicht genug Seelen- und Goldmünzen.",
	Code.NOT_ENOUGH_BIND_MONEY: "Ihr habt nicht genug Seelenmünzen.",
	Code.TRANSMIT_INVALID: "Dorthin kann Euch dieser Teleporter nicht bringen.",
	Code.TRANSMIT_TOO_FAR: "Ihr seid zu weit vom Teleporter entfernt.",
	Code.TRANSMIT_LEVEL: "Euer Level ist zu niedrig, um teleportiert zu werden.",
	Code.TRANSMIT_WORLD: "Dieses Gebiet gibt es auf dem Server noch nicht.",
	Code.CHAT_NO_TARGET: "Diese Figur ist nicht angemeldet.",
	Code.SKILLS_KNOWN: "Ihr kennt diese Fertigkeiten schon alle.",
	Code.ITEM_COOLDOWN: "Dieser Gegenstand ist noch nicht wieder bereit.",
}

# Texte in den anderen Sprachordnern der Spieldaten (fehlt einer, gilt der deutsche)
const TEXTS_BY_LANGUAGE = {
	"Eng": {
		Code.OK: "OK",
		Code.NOT_CONNECTED: "Not connected to the server.",
		Code.CONNECT_FAILED: "The server cannot be reached.",
		Code.TIMEOUT: "The server does not respond.",
		Code.DISCONNECTED: "Connection to the server lost.",
		Code.BAD_REQUEST: "Invalid request.",
		Code.UNKNOWN_REQUEST: "Unknown request.",
		Code.NOT_READY: "Connection not ready yet.",
		Code.VERSION_MISMATCH: "Client and server versions differ.",
		Code.TOO_MANY_REQUESTS: "Too many requests.",
		Code.SERVER_ERROR: "Server error.",
		Code.SERVER_CLOSING: "The server is shutting down.",
		Code.NOT_LOGGED_IN: "Not logged in.",
		Code.ALREADY_LOGGED_IN: "Already logged in.",
		Code.NAME_INVALID: "Invalid account name (4 - 20 characters: a letter, then letters, digits or _).",
		Code.NAME_TAKEN: "This account name already exists.",
		Code.PASSWORD_INVALID: "Invalid password (6 - 64 characters).",
		Code.WRONG_LOGIN: "Wrong account name or password.",
		Code.ACCOUNT_BANNED: "This account is banned.",
		Code.TOO_MANY_ATTEMPTS: "Too many failed attempts, please try again later.",
		Code.LOGGED_IN_ELSEWHERE: "Someone else has logged in with this account.",
		Code.ACCOUNT_ONLINE: "This account is already logged in. Use \"Force login\" to disconnect the other session.",
		Code.CHAR_NAME_INVALID: "Invalid name (2 - 12 letters or digits, starting with a letter, no forbidden words).",
		Code.CHAR_NAME_TAKEN: "This name is already taken.",
		Code.CHAR_LIMIT: "All character slots are in use.",
		Code.CLASS_CLOSED: "This class is not available yet. Please choose another class.",
		Code.CHAR_NOT_FOUND: "This character does not exist.",
		Code.NOT_IN_WORLD: "No character selected.",
		Code.TARGET_INVALID: "This target cannot be selected.",
		Code.CHAT_INVALID: "This message cannot be sent.",
		Code.CHAT_TOO_FAST: "You are talking too fast, please wait a moment.",
		Code.QUEST_INVALID: "This quest does not exist.",
		Code.QUEST_NOT_HERE: "This NPC does not offer this quest, or you are too far away.",
		Code.QUEST_CONDITIONS: "You do not meet the requirements for this quest.",
		Code.QUEST_NOT_ACTIVE: "You do not have this quest.",
		Code.QUEST_NOT_DONE: "This quest is not completed yet.",
		Code.QUEST_BAG_FULL: "Your inventory is full.",
		Code.QUEST_NO_GIVEUP: "This quest cannot be abandoned.",
		Code.QUEST_LIMIT: "You have done this too often for now.",
		Code.ITEM_INVALID: "This item is not there.",
		Code.ITEM_CANNOT_EQUIP: "This item cannot be equipped.",
		Code.ITEM_REQUIREMENTS: "You do not meet the requirements for this item (level, class, race or gender).",
		Code.BAG_FULL: "Your inventory is full.",
		Code.GATHER_INVALID: "There is nothing to gather here.",
		Code.GATHER_TOO_FAR: "You are too far away.",
		Code.GATHER_NO_TASK: "You need the matching quest for this.",
		Code.GATHER_BUSY: "Someone is already gathering here.",
		Code.ITEM_NOT_USABLE: "This item cannot be used.",
		Code.GATHER_NEED_TOOL: "You do not have the required tool.",
		Code.ITEM_NOT_DESTROYABLE: "This item cannot be destroyed.",
		Code.ATTACK_INVALID: "This target cannot be attacked.",
		Code.YOU_ARE_DEAD: "You are dead.",
		Code.NOT_DEAD: "You are not dead.",
		Code.LEVEL_MAX: "You have already reached the maximum level.",
		Code.SKILL_UNKNOWN: "You do not know this skill.",
		Code.SHORTCUT_INVALID: "This slot does not exist.",
		Code.SKILL_COOLDOWN: "This skill is not ready yet.",
		Code.NO_MANA: "Not enough mana.",
		Code.OUT_OF_RANGE: "The target is too far away.",
		Code.TOO_CLOSE: "The target is too close.",
		Code.SKILL_BUSY: "You are already using a skill.",
		Code.SKILL_NOT_YET: "This skill cannot be used yet.",
		Code.NO_TARGET: "No valid target selected.",
		Code.SKILL_SEALED: "You cannot use this skill right now.",
		Code.NEED_WEAPON: "You must be armed to use this skill.",
		Code.ATTACK_SEALED: "You cannot attack right now.",
		Code.NOT_ALLOWED: "This is not allowed on this server.",
		Code.SKILL_PASSIVE: "Passive skills take effect on their own.",
		Code.SKILL_NOT_LEARNABLE: "You cannot learn this skill.",
		Code.SKILL_MAXED: "This skill is already at its highest learnable level.",
		Code.SKILL_LEVEL_LOW: "Your level is too low for that.",
		Code.SKILL_PREREQ: "You still need another skill for that.",
		Code.NOT_ENOUGH_MONEY: "You do not have enough Soul Coins and Gold Coins.",
		Code.NOT_ENOUGH_BIND_MONEY: "You do not have enough Soul Coins.",
		Code.TRANSMIT_INVALID: "This teleporter cannot take you there.",
		Code.TRANSMIT_TOO_FAR: "You are too far away from the teleporter.",
		Code.TRANSMIT_LEVEL: "Your level is too low to be teleported.",
		Code.TRANSMIT_WORLD: "This region does not exist on the server yet.",
		Code.CHAT_NO_TARGET: "This character is not online.",
		Code.SKILLS_KNOWN: "You already know all of these skills.",
		Code.ITEM_COOLDOWN: "This item is not ready yet.",
	},
	"Franz": {
		Code.OK: "OK",
		Code.NOT_CONNECTED: "Pas de connexion au serveur.",
		Code.CONNECT_FAILED: "Le serveur est injoignable.",
		Code.TIMEOUT: "Le serveur ne répond pas.",
		Code.DISCONNECTED: "Connexion au serveur perdue.",
		Code.BAD_REQUEST: "Requête invalide.",
		Code.UNKNOWN_REQUEST: "Requête inconnue.",
		Code.NOT_READY: "Connexion pas encore prête.",
		Code.VERSION_MISMATCH: "Les versions du client et du serveur diffèrent.",
		Code.TOO_MANY_REQUESTS: "Trop de requêtes.",
		Code.SERVER_ERROR: "Erreur du serveur.",
		Code.SERVER_CLOSING: "Le serveur s'arrête.",
		Code.NOT_LOGGED_IN: "Non connecté.",
		Code.ALREADY_LOGGED_IN: "Déjà connecté.",
		Code.NAME_INVALID: "Nom de compte invalide (4 à 20 caractères : une lettre, puis lettres, chiffres ou _).",
		Code.NAME_TAKEN: "Ce nom de compte existe déjà.",
		Code.PASSWORD_INVALID: "Mot de passe invalide (6 à 64 caractères).",
		Code.WRONG_LOGIN: "Nom de compte ou mot de passe incorrect.",
		Code.ACCOUNT_BANNED: "Ce compte est bloqué.",
		Code.TOO_MANY_ATTEMPTS: "Trop d'essais échoués, veuillez réessayer plus tard.",
		Code.LOGGED_IN_ELSEWHERE: "Quelqu'un d'autre s'est connecté avec ce compte.",
		Code.ACCOUNT_ONLINE: "Ce compte est déjà connecté. « Forcer la connexion » déconnecte l'autre session.",
		Code.CHAR_NAME_INVALID: "Nom invalide (2 à 12 lettres ou chiffres, commençant par une lettre, sans mots interdits).",
		Code.CHAR_NAME_TAKEN: "Ce nom est déjà pris.",
		Code.CHAR_LIMIT: "Tous les emplacements de personnage sont occupés.",
		Code.CLASS_CLOSED: "Cette classe n'est pas encore disponible. Veuillez en choisir une autre.",
		Code.CHAR_NOT_FOUND: "Ce personnage n'existe pas.",
		Code.NOT_IN_WORLD: "Aucun personnage sélectionné.",
		Code.TARGET_INVALID: "Cette cible ne peut pas être sélectionnée.",
		Code.CHAT_INVALID: "Ce message ne peut pas être envoyé.",
		Code.CHAT_TOO_FAST: "Vous parlez trop vite, veuillez patienter un instant.",
		Code.QUEST_INVALID: "Cette quête n'existe pas.",
		Code.QUEST_NOT_HERE: "Ce PNJ ne propose pas cette quête, ou vous êtes trop loin.",
		Code.QUEST_CONDITIONS: "Vous ne remplissez pas les conditions de cette quête.",
		Code.QUEST_NOT_ACTIVE: "Vous n'avez pas cette quête.",
		Code.QUEST_NOT_DONE: "Cette quête n'est pas encore terminée.",
		Code.QUEST_BAG_FULL: "Votre inventaire est plein.",
		Code.QUEST_NO_GIVEUP: "Cette quête ne peut pas être abandonnée.",
		Code.QUEST_LIMIT: "Vous l'avez déjà fait trop souvent pour le moment.",
		Code.ITEM_INVALID: "Cet objet n'est pas là.",
		Code.ITEM_CANNOT_EQUIP: "Cet objet ne peut pas être équipé.",
		Code.ITEM_REQUIREMENTS: "Vous ne remplissez pas les conditions de cet objet (niveau, classe, race ou sexe).",
		Code.BAG_FULL: "Votre inventaire est plein.",
		Code.GATHER_INVALID: "Il n'y a rien à récolter ici.",
		Code.GATHER_TOO_FAR: "Vous êtes trop loin.",
		Code.GATHER_NO_TASK: "Il vous faut la quête correspondante.",
		Code.GATHER_BUSY: "Quelqu'un récolte déjà ici.",
		Code.ITEM_NOT_USABLE: "Cet objet ne peut pas être utilisé.",
		Code.GATHER_NEED_TOOL: "Il vous manque l'outil nécessaire.",
		Code.ITEM_NOT_DESTROYABLE: "Cet objet ne peut pas être détruit.",
		Code.ATTACK_INVALID: "Cette cible ne peut pas être attaquée.",
		Code.YOU_ARE_DEAD: "Vous êtes mort.",
		Code.NOT_DEAD: "Vous n'êtes pas mort.",
		Code.LEVEL_MAX: "Vous avez déjà atteint le niveau maximal.",
		Code.SKILL_UNKNOWN: "Vous ne connaissez pas cette compétence.",
		Code.SHORTCUT_INVALID: "Cet emplacement n'existe pas.",
		Code.SKILL_COOLDOWN: "Cette compétence n'est pas encore prête.",
		Code.NO_MANA: "Pas assez de mana.",
		Code.OUT_OF_RANGE: "La cible est trop loin.",
		Code.TOO_CLOSE: "La cible est trop proche.",
		Code.SKILL_BUSY: "Vous utilisez déjà une compétence.",
		Code.SKILL_NOT_YET: "Cette compétence ne peut pas encore être utilisée.",
		Code.NO_TARGET: "Aucune cible valide sélectionnée.",
		Code.SKILL_SEALED: "Vous ne pouvez pas utiliser cette compétence pour le moment.",
		Code.NEED_WEAPON: "Vous devez être armé pour utiliser cette compétence.",
		Code.ATTACK_SEALED: "Vous ne pouvez pas attaquer pour le moment.",
		Code.NOT_ALLOWED: "Ce n'est pas autorisé sur ce serveur.",
		Code.SKILL_PASSIVE: "Les compétences passives agissent d'elles-mêmes.",
		Code.SKILL_NOT_LEARNABLE: "Vous ne pouvez pas apprendre cette compétence.",
		Code.SKILL_MAXED: "Cette compétence est déjà à son niveau maximal.",
		Code.SKILL_LEVEL_LOW: "Votre niveau est trop bas.",
		Code.SKILL_PREREQ: "Il vous manque encore une autre compétence.",
		Code.NOT_ENOUGH_MONEY: "Vous n'avez pas assez d'écus psy et d'écus d'or.",
		Code.NOT_ENOUGH_BIND_MONEY: "Vous n'avez pas assez d'écus psy.",
		Code.TRANSMIT_INVALID: "Ce téléporteur ne peut pas vous y emmener.",
		Code.TRANSMIT_TOO_FAR: "Vous êtes trop loin du téléporteur.",
		Code.TRANSMIT_LEVEL: "Votre niveau est trop bas pour être téléporté.",
		Code.TRANSMIT_WORLD: "Cette région n'existe pas encore sur le serveur.",
		Code.CHAT_NO_TARGET: "Ce personnage n'est pas connecté.",
		Code.SKILLS_KNOWN: "Vous connaissez déjà toutes ces compétences.",
		Code.ITEM_COOLDOWN: "Cet objet n'est pas encore prêt.",
	},
}


static func text(code: int, language: String = "Deu") -> String:
	var table: Dictionary = TEXTS_BY_LANGUAGE.get(language, TEXTS)
	return table.get(code, TEXTS.get(code, "Fehler %d" % code))

static func result(code: int, data: Dictionary = {}) -> Dictionary:
	return {"code": code, "data": data}
