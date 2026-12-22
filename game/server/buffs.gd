extends RefCounted

# ====================================================
# Statuseffekte (Fertigkeiten-Fahrplan F3) nach wskill StateFilter / EffectStub (statefilter.h, stateeffect.h)
# und PlayerWrapper::AddFilter / CheckFilterCondition / CheckSucceed.
# Daten: Plugin Server/state_templates.json (tools/server_data/skill_templates.py): ein Effekt hat bis zu 5
# Wirkungen (Art hs, fester Parameter param); die Werte bringt die Fertigkeit mit (skill states[].data).
# Anlegen (apply):
#   Immunität (bag & immune), Stufenbereich, Klasse (occupation-Bits), Zusatzbedingung add_cond (1 Ziel zaubert,
#   2 im Kampf, 3 nur nach Krit, 4 außerhalb des Kampfes), Rassen-Bit, Erfolgswurf < chance (-1 / -2: wie /
#   gegen den letzten Wurf derselben Figur). Zeit < 500 ms -> nichts, < 1000 -> 1000 ms; time_type 0 = sofort
#   (nur die Sofort-Wirkungen, kein Effekt bleibt), 2 = ohne Ende.
#   Liegt der Effekt schon, entscheidet die Überdeckungsregel cover (PolyPolicy / OnModify): 1 schwach (neuer
#   scheitert), 2 / 11 einzig (neuer ersetzt), 4 erster Wert größer oder gleich, 5 unabhängig (nebeneinander,
#   je Zaubernder einer), 6 stapeln (gleicher Wert: Stapel + 1 bis max_stack, Zeit neu; größerer Wert ersetzt),
#   7 Zeit zurücksetzen (wenn länger), 8 längere Gesamtzeit, 9 irgendein Wert größer, 10 Zeit addieren, sonst
#   (0, 3) längere Restzeit ersetzt.
#   Beginn: begin[0] 1 = sofort, 2 = nach begin_param[0] ms; andere Auslöser (Treffer, Zustand ...) noch nicht.
# Ende: Zeit abgelaufen, Tod (end[6] leer = OVER_DEATH), Kampf (end[4] "true" = OVER_COMBAT), Ereignisse (end[0..2] mit
#   end_param = Anzahl, END_EVENTS: eigener Angriff / Treffer, getroffen werden, Schaden nehmen; end_event), Monster zurück am
#   Geburtsort, Figur verlässt die Welt - Effekte mit offline_save bleiben (store / restore, Tabelle buffs; Restzeit
#   bleibt stehen, mit offline_timing läuft sie weiter).
# Wirkungen (Werte der Arten mit "正负属性" im Editor: Parameter 0 = abziehen, EffectStub FLAG_SIGNED):
#   Werte (MODS, je Stapel): Schaden / Abwehr / Treffer / Ausweichen fest und in Promille (adjust*), Krit /
#     Krit-Schaden / Krit-Abwehr (Bruchteil -> %), Höchst-Leben / -Mana fest und in Promille, Tempo (m/s),
#     Regeneration und Heilung in Promille; mods_of(obj), with_mods(Werte, obj) für den Kampf
#   über Zeit (alle param ms, Takt je Effekt ab dem Anlegen): decHp2Death / decHp (bis 1 HP) Schaden * Stapel,
#     persistHeal, incMp, decMp * Stapel; aura (alle Wert ms, ab dem ersten Herzschlag): die Fertigkeit des Effekts noch
#     einmal auf den Träger (skill_cast.gd aura_tick, z.B. Engelsharmonie 259 -> 445 "天使之歌-光环": Heilung alle 2 s)
#   sofort: heal, subHp, subHpNotDeath, addMp, subMp
#   Kontrolle (F5) wie active_seal: Siegel als Zähler aus den aktiven Effekten (seal: root, silent, melee, idle, diet,
#     disarm, invincible); stun = idle + root + silent + melee, stop = root, silent, melee, diet, disArm, invincible;
#     immune legt seine Klassen-Maske (param) zur Immunität (buff_immune). Wechsel -> Meldung seal an den Spieler,
#     neu schweigend / betäubt bricht das Zaubern ab, neu ohne Normalangriff endet er, Monster bleiben bei root / idle
#     stehen (combat.gd / npcs.gd prüfen die Siegel). Sofort: break (Zaubern unterbrechen mit der Chance break der
#     laufenden Prozedur), repel (Rückstoß um den Wert in m), taunt / assault (Monster greift den Zaubernden an),
#     dispel / dispelOnce (Effekte, deren Klasse bag in der Maske param liegt: alle bzw. den zuletzt angelegten),
#     clearFilter (Effekt mit der ID = Wert), gohome (Stadtportal: combat.gd return_to_town). invincible: kein
#     Schaden, keine schädlichen Effekte.
#   Schild (B24): hpShield (Schutzschild, z.B. Seelenschild, Treuer Wächter) und magicShield (Finsterer Schutz des Magiers)
#     fangen param % jedes Treffers auf, zusammen höchstens den Wert (Vorrat, je Stapel); leer -> der Effekt endet.
#     magicShield wie der Spieltext des neueren Clients: das Mana ist beim Zaubern bezahlt (20 % des max. Manas), der Vorrat
#     ist ein Anteil des max. Manas (skill_templates.py CLIENT_TEXT_DATA) - nicht wie im Dump laufend aus dem Mana.
#     shield(obj, Schaden) -> aufgefangen; combat.gd (Treffer) und _hurt (Schaden über Zeit) ziehen es ab.
#     Noch nicht: Ende nach n Treffern (end 5, z.B. 流音守护) bzw. unter n % Mana (end 12).
#   Aussehen (Video-Fahrplan V9): invisible (潜行, Pirschender Schatten / Mondnebel) und changeShape (变身, Wert = Vorlage
#     CHANGE_SHAPE_ESSENCE, z.B. 44132 Werwolf-Verwandlung) -> look_of {sneak, shape} in jeder Meldung buffs; getarnte
#     Spieler sehen Monster weiter ("Stealth is only effective against players, monsters can still see you" im Spieltext),
#     ein eigener Angriff oder eine Fertigkeit beendet die Tarnung (break_sneak), ebenso getroffen werden (end_event);
#     modifySkillTimeByS (Verhältnis, z.B. 0,15 der Werwolf-Verwandlung): Zauberzeiten um diesen Anteil kürzer
#     (skill_time_factor, skill_cast.gd)
#   genState (Wert = Dauer ms, 0 = die der Fertigkeit; param = Fertigkeit): legt die Effekte dieser Fertigkeit auf den
#     Träger (skill_cast.gd gen_state), z.B. Tarnung 74 -> 4006 -> 2551 "隐身用减速": Tempo -30 % und light 1 = 策划联入\减速.gfx,
#     der blaue Schleier am Boden. Sie gehören zum erzeugenden Effekt (gen_of): endet er, enden sie mit.
#   übrige (clearCoolDown ... -> F10): Effekt liegt und zählt, wirkt aber noch nicht (einmal im Log)
# Passive Fertigkeiten / Schalter (F7): apply(..., extra) markiert Effekte mit passive (Dauer-Effekt einer passiven
#   Fertigkeit: nicht bannbar, bleibt über den Tod) bzw. switch (Schalter: an, solange einer seiner Effekte liegt;
#   Meldung skill_switch {id, on}); switch_off / remove_passive entfernen sie.
# Meldungen: buffs {id, list} an alle in Sicht des Trägers (auch an ihn selbst), list = [[Effekt, Stapel,
#   Rest ms (0 = ohne Ende), Dauer ms, Sichtbar-Index light (GFX am Modell, -1 = keiner)], look {sneak, shape}]; beim Erscheinen in Sicht
#   schickt world.gd die Liste ebenso (Träger mit Effekten); hit {src, dst, dmg, buff, hp, max_hp} für Schaden über Zeit,
#   heal {src, dst, amount, buff, hp, max_hp}; stats an Spieler bei Leben / Mana / Tempo.
# ====================================================

const Proto = preload("../common/protocol.gd")
const PLUGIN_SERVER = "res://addons/PWE-Manager/Server/"
# Wirkungsart -> Wert in mods (Promille-Werte mit "%")
const MODS = {"modifyPhyDamage": "dmg", "adjustPhyDamage": "dmg%", "modifyPhyDefense": "def", "adjustPhyDefense": "def%",
	"modifyAttack": "hit", "adjustAttack": "hit%", "modifyArmor": "eva", "adjustArmor": "eva%", "modifyPhyCrit": "crit",
	"modifyPhyCritDmg": "crit_dmg", "modifyImpairCritRate": "anti_crit", "modifyImpairCritDmg": "anti_crit_dmg",
	"modifyMaxHp": "max_hp", "adjustHp": "max_hp%", "modifyMaxMp": "max_mp", "adjustMp": "max_mp%", "modifySpeed": "speed",
	"adjustHpgen": "hp_gen%", "adjustMpgen": "mp_gen%", "adjustHeal": "heal%",
	# Widerstände und Meisterschaften 0 - 7 (physisch, Erde, Wasser, Feuer, Wind, Licht, Dunkel, ohne Element; "alle" wirkt
	# auf 0 - 7 wie ModifyAllMastery / ModifyAllResistance): Anzeige im C-Fenster, im Kampf noch ohne Wirkung (F10)
	"modifyResistance0": "res0", "modifyResistance7": "res7", "modifyMastery7": "mastery7",
	"modifyResistance1": "res1", "modifyResistance2": "res2", "modifyResistance3": "res3", "modifyResistance4": "res4",
	"modifyResistance5": "res5", "modifyResistance6": "res6", "modifyAllResistance": "res_all",
	"modifyMastery0": "mastery0", "modifyMastery1": "mastery1", "modifyMastery2": "mastery2", "modifyMastery3": "mastery3",
	"modifyMastery4": "mastery4", "modifyMastery5": "mastery5", "modifyMastery6": "mastery6", "modifyAllMastery": "mastery_all",
	# Schaden absorbieren (Bruchteil des erlittenen Schadens, z.B. Segen der Steinmenschen 1 %; combat.gd damage)
	"absorbDamage": "absorb",
	# Zauberzeit kürzer um diesen Anteil (skill_time_factor)
	"modifySkillTimeByS": "skill_time"}
const LOOK_KINDS = ["invisible", "changeShape"] # Aussehen: look_of
# Wirkungen ohne Wirkung hier, aber bekannt (keine Meldung "noch nicht umgesetzt"): Tempo auf dem Reittier / beim Fliegen
# (gibt es noch nicht), empty (nur das GFX light des Effekts, z.B. 1268 Vitalität)
const KNOWN_NOOP = ["modifyMountSpeed", "enhanceFlySpeed", "empty"]
const SHIELDS = ["hpShield", "magicShield"] # Vorrat value, Anteil param % (shield)
const TO_PERCENT = ["crit", "crit_dmg", "anti_crit", "anti_crit_dmg"] # Bruchteil -> % wie die Kampfwerte
const PERMILLE = ["dmg%", "def%", "hit%", "eva%", "max_hp%", "max_mp%", "hp_gen%", "mp_gen%", "heal%"] # Wert * 1000
const PERIODIC = ["decHp2Death", "decHp", "persistHeal", "incMp", "decMp", "aura"]
# Aura (stateeffect.h Aura::Heartbeat): Takt = Wert in ms (nicht param), schon im ersten Herzschlag (_elapse_time beginnt bei
# einem Takt) - dann die Fertigkeit, die den Effekt angelegt hat, noch einmal (skill_cast.gd aura_tick)
const AURA = "aura"
const INSTANT = ["heal", "subHp", "subHpNotDeath", "addMp", "subMp", # dazu die Kontrolle (F5):
	"break", "repel", "taunt", "assault", "dispel", "dispelOnce", "clearFilter", "gohome",
	"genMob"] # Monster erzeugen (B22): Werte von der Fertigkeit (extra mob, skill_templates.json aus der Tabelle skillmob)
const MOB_MAX = 10 # GenMob::TakeEffect: höchstens 10 Monster
const MOB_NEAR = 2.0 # m: pos_type 0 (CreateMinors ohne Ort) zufällig so weit um den Träger
const SEALS = {"stun": ["idle", "root", "silent", "melee"], "stop": ["root"], "silent": ["silent"], "melee": ["melee"],
	"diet": ["diet"], "disArm": ["disarm"], "invincible": ["invincible"]}
const SEAL_KEYS = ["root", "silent", "melee", "idle", "diet", "disarm", "invincible"]
const MIN_TIME = 500 # ms
# Endbedingungen aus Ereignissen (end[0..2], end_param = Anzahl; die Codes des FW-Editors weichen von der älteren statefilter-
# Aufzählung ab, erschlossen aus den Namen der Effekte): 3 = eigener Treffer (684 / 581 "nächster Angriff aus der Tarnung",
# 77 "die nächsten drei Angriffe" mit 3), 5 = getroffen werden (381 "Ausweichen sinkt, endet beim Getroffenwerden", Schlaf),
# 6 = Schaden nehmen, 19 = eigener Angriff / eigene Fertigkeit (74 Tarnung). Spieltext der Tarnung: "Stealth ends when you
# attack or are attacked."
const END_HIT = 3
const END_BE_HIT = 5
const END_HURT = 6
const END_ATTACK = 19
const END_EVENTS = [END_HIT, END_BE_HIT, END_HURT, END_ATTACK]
const FRESH_MS = 50 # so junge Effekte zählen ein Ereignis noch nicht (end_event)
const COMBAT_TIME = 10.0 # s wie combat.gd

var world # world.gd
var net
var log_line: Callable
var combat # combat.gd: Tod, Belohnung
var casting = null # skill_cast.gd: Unterbrechen, Abbruch bei Schweigen / Betäuben
var stats_push: Callable # (peer, p)
var on_gain: Callable # (peer, p) ein Spieler hat einen neuen Effekt (quests.gd auto_deliver)
var states = {} # ID -> Effekt
var kinds = {} # hs -> {name, signed}
var clock: Callable # Tests: eigene Uhr (ms), sonst Time.get_ticks_msec
var _holders = {} # ID des Trägers -> [Träger, Map]
var _unsupported = {}
var _gid = 0 # Nummer erzeugender Effekte (genState: gen_of)


func _init(p_world, p_net, p_log: Callable) -> void:
	world = p_world
	net = p_net
	log_line = p_log

func load_templates() -> String:
	var path = PLUGIN_SERVER + "state_templates.json"
	if not FileAccess.file_exists(path):
		return "%s fehlt" % path
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		return "%s ist kein JSON" % path
	for s in d.get("states", []):
		states[int(s["id"])] = s
	for k in d.get("kinds", {}):
		var e: Dictionary = d["kinds"][k]
		kinds[int(k)] = {"name": str(e.get("name", "")), "signed": str(e.get("param", "")).contains("正负属性")}
	return ""


# ====================================================
# ANLEGEN
# ====================================================
# Effekt state_id auf obj (Spieler oder Monster der Map map_name); values = Werte der Wirkungen, src = Zaubernder
# (Spieler-Dictionary), crit = der Treffer war kritisch -> angelegt?
# extra: Markierungen für den Effekt (passive: Fertigkeit, deren Dauer-Effekt er ist; switch: Schalter-Fertigkeit, F7)
func apply(obj: Dictionary, map_name: String, state_id: int, values: Array, time_ms: int, chance: int, src: Dictionary, crit: bool = false,
		extra: Dictionary = {}) -> bool:
	var st: Dictionary = states.get(state_id, {})
	if st.is_empty() or int(obj.get("hp", 0)) <= 0:
		return false
	var now = _now()
	var player = _is_player(obj)
	if (int(obj.get("immune", 0)) | int(obj.get("buff_immune", 0))) & int(st["bag"]) != 0:
		return false
	var level = int(obj.get("level", 1))
	if (int(st["min_level"]) > 0 and level < int(st["min_level"])) or (int(st["max_level"]) > 0 and level > int(st["max_level"])):
		return false
	if player and int(st["occupation"]) != 0 and (int(st["occupation"]) & (1 << int(obj.get("class", 0)))) == 0:
		return false
	var fighting = _fighting(obj)
	match int(st["add_cond"]):
		1:
			if not obj.has("cast"):
				return false
		2:
			if not fighting:
				return false
		3:
			if not crit:
				return false
		4:
			if fighting:
				return false
	var race_mask = int(st["race_mask"])
	if player and race_mask != 0 and race_mask & ((1 << int(obj.get("race", 0))) | (1 << maxi(0, int(obj.get("race", 0)) - 1))) == 0:
		return false
	var ok: bool
	if chance == -1:
		ok = src.get("last_state_ok", true)
	elif chance == -2:
		ok = not src.get("last_state_ok", true)
	else:
		ok = randi() % 100 < chance
	src["last_state_ok"] = ok
	if not ok:
		return false
	var effects = []
	for j in st["effects"].size():
		var e: Dictionary = st["effects"][j]
		var kind: Dictionary = kinds.get(int(e["hs"]), {"name": "", "signed": false})
		var v = float(values[j]) if j < values.size() else 0.0
		var param = str(e["param"]).to_int()
		if kind["signed"] and param == 0:
			v = -v
		effects.append({"name": kind["name"], "hs": int(e["hs"]), "param": param, "value": v, "times": 0,
			"elapsed": maxi(1, int(absf(v)) / 1000) if kind["name"] == AURA else 0})
	if effects.is_empty():
		return false
	var src_id = int(src.get("id", 0))
	var time_type = int(st["time_type"])
	if time_type != 1 and time_type != 2: # sofort: nur die Sofort-Wirkungen (OnInstant)
		if str(st["begin"][0]) != "1":
			return false
		var b = {"id": state_id, "src": src_id, "effects": effects, "map": map_name}
		b.merge(extra) # z.B. mob (genMob)
		for e in effects:
			if e["name"] in INSTANT:
				_instant(obj, b, e)
			else:
				_note(e)
		return true
	var t = time_ms
	if time_type == 1:
		if t < MIN_TIME:
			return false
		t = maxi(t, 1000)
	var first = absf(effects[0]["value"])
	var list: Array = obj.get("buffs", [])
	var same = list.filter(func(x): return int(x["id"]) == state_id)
	var rule = int(st["cover"])
	if rule == 5: # unabhängig: je Zaubernder einer
		for x in same:
			if int(x["src"]) == src_id:
				_remove(obj, x)
	elif not same.is_empty():
		var old: Dictionary = same[0]
		var left = int(old["end"]) - now if int(old["end"]) > 0 else 1 << 40
		match rule:
			1:
				return false
			2, 11:
				_remove(obj, old)
			4:
				if first + 0.0001 <= float(old["first"]):
					return false
				_remove(obj, old)
			6:
				if first > float(old["first"]) + 0.0001:
					_remove(obj, old)
				elif float(old["first"]) < first + 0.0001: # gleich: stapeln
					if int(st["max_stack"]) > int(old["stack"]):
						old["stack"] = int(old["stack"]) + 1
						if old["active"]:
							for e in old["effects"]:
								_take(obj, old, e)
					elif old["active"]:
						for e in old["effects"]:
							if e["name"] in INSTANT:
								_instant(obj, old, e)
					_restart(old, t, time_type, now)
					old.merge(extra) # z.B. ein Schalter frischt seinen Effekt auf: er hält ihn an
					_changed(obj)
					return true
				else:
					return false
			7:
				if t <= left:
					return false
				_restart(old, t, time_type, now)
				old.merge(extra)
				_changed(obj)
				return true
			8:
				if t <= int(old["time"]):
					return false
				_remove(obj, old)
			9:
				var bigger = false
				for j in mini(effects.size(), old["effects"].size()):
					if float(effects[j]["value"]) - float(old["effects"][j]["value"]) > 0.0001:
						bigger = true
				if not bigger:
					return false
				_remove(obj, old)
			10:
				if int(old["end"]) > 0:
					old["end"] = int(old["end"]) + t
					old["time"] = int(old["end"]) - int(old["start"])
				old.merge(extra)
				_changed(obj)
				return true
			_:
				if t <= left:
					return false
				_remove(obj, old)
	var b = {"id": state_id, "src": src_id, "stack": 1, "start": now, "time": t, "end": now + t if time_type == 1 else 0,
		"next": now + 1000, "active": false, "first": first, "effects": effects, "map": map_name, "values": values.duplicate(),
		"death_end": str(st["end"][6]) == "", "combat_end": str(st["end"][4]) == "true", "ends": _ends_of(st)}
	b.merge(extra)
	match str(st["begin"][0]):
		"1":
			pass
		"2":
			b["delay_until"] = now + str(st["begin_param"][0]).to_int()
		_:
			b["dormant"] = true # andere Auslöser noch nicht umgesetzt
	list.append(b)
	obj["buffs"] = list
	if player and on_gain.is_valid():
		var peer = _peer_of(obj)
		if peer >= 0:
			on_gain.call(peer, obj) # quests.gd auto_deliver: Quests mit Effekt-Bedingung (z.B. 6967, Effekt 914)
	obj["buff_map"] = map_name
	_holders[_key(obj)] = [obj, map_name]
	if not b.has("delay_until") and not b.has("dormant"):
		_activate(obj, b)
	_changed(obj)
	return true

# Ereignis-Endbedingungen einer Vorlage -> {Code: Anzahl}
static func _ends_of(st: Dictionary) -> Dictionary:
	var out = {}
	var params: Array = st.get("end_param", [])
	for i in 3:
		var code = str(st["end"][i]).to_int()
		if code in END_EVENTS:
			out[code] = maxi(1, str(params[i]).to_int() if i < params.size() else 1)
	return out

static func _restart(b: Dictionary, t: int, time_type: int, now: int) -> void:
	b["start"] = now
	b["time"] = t
	b["end"] = now + t if time_type == 1 else 0

func _activate(obj: Dictionary, b: Dictionary) -> void:
	b["active"] = true
	b.erase("delay_until")
	for e in b["effects"]:
		_take(obj, b, e)

# Wirkung einmal anwenden (TakeEffect)
func _take(obj: Dictionary, b: Dictionary, e: Dictionary) -> void:
	var n: String = e["name"]
	if MODS.has(n) or SEALS.has(n) or n == "immune" or n in LOOK_KINDS:
		e["times"] = int(e["times"]) + 1
		_recalc(obj)
	elif n in INSTANT:
		_instant(obj, b, e)
	elif n in SHIELDS:
		e["pool"] = float(e.get("pool", 0.0)) + absf(float(e["value"])) # je Stapel dazu
	elif n == "genState":
		_gen_state(obj, b, e)
	elif not n in PERIODIC and not n in KNOWN_NOOP:
		_note(e)

# genState: Effekte der Fertigkeit param auf den Träger, verbunden mit dem erzeugenden Effekt (gen_of; ein Schalter nimmt sie
# mit aus)
func _gen_state(obj: Dictionary, b: Dictionary, e: Dictionary) -> void:
	if casting == null or not casting.has_method("gen_state") or not _is_player(obj):
		_note(e)
		return
	if not b.has("gid"):
		_gid += 1
		b["gid"] = _gid
	var extra = {"gen_of": int(b["gid"])}
	if b.has("switch"):
		extra["switch"] = b["switch"]
	casting.gen_state(obj, int(e["param"]), int(absf(float(e["value"]))), extra)

# Schilde fangen vom Schaden auf (in der Reihenfolge der Effekte): je Schild param % des noch übrigen Schadens, höchstens
# sein Vorrat; ein leerer Schild endet. -> aufgefangene Menge
func shield(obj: Dictionary, amount: int) -> int:
	if amount <= 0:
		return 0
	var left = amount
	var empty = []
	for b in obj.get("buffs", []):
		if not b.get("active", false):
			continue
		for e in b["effects"]:
			if not e["name"] in SHIELDS or left <= 0:
				continue
			var pool = float(e.get("pool", 0.0))
			var share = clampf(float(e["param"]) / 100.0, 0.0, 1.0) if int(e["param"]) > 0 else 1.0
			var take = mini(roundi(left * share), floori(pool))
			if take > 0:
				left -= take
				e["pool"] = pool - take
			if float(e["pool"]) < 1.0:
				empty.append(b)
	for b in empty:
		if b in obj.get("buffs", []):
			_remove(obj, b)
	if not empty.is_empty():
		_changed(obj)
	return amount - left

func _note(e: Dictionary) -> void:
	var n = str(e["name"]) if str(e["name"]) != "" else "hs %d" % int(e["hs"])
	if not _unsupported.has(n):
		_unsupported[n] = true
		log_line.call("Statuseffekte: Wirkung %s noch nicht umgesetzt (Effekt liegt, wirkt nicht)" % n)


# ====================================================
# ENTFERNEN
# ====================================================
func _remove(obj: Dictionary, b: Dictionary) -> void:
	var list: Array = obj.get("buffs", [])
	if not b in list:
		return
	list.erase(b)
	if b.get("active", false):
		_recalc(obj)
	if b.has("gid"): # von ihm erzeugte Effekte (genState) enden mit
		for x in list.filter(func(x): return int(x.get("gen_of", 0)) == int(b["gid"])):
			_remove(obj, x)
	if list.is_empty():
		_holders.erase(_key(obj))

# Tod: Effekte mit OVER_DEATH enden
func on_death(obj: Dictionary) -> void:
	var list: Array = obj.get("buffs", [])
	var gone = list.filter(func(b): return b.get("death_end", true))
	if gone.is_empty():
		return
	for b in gone:
		_remove(obj, b)
	_changed(obj)

# Alle Effekte weg (Monster zurück am Geburtsort)
func clear(obj: Dictionary) -> void:
	if obj.get("buffs", []).is_empty():
		return
	for b in obj["buffs"].duplicate():
		_remove(obj, b)
	_changed(obj)

# ====================================================
# SPEICHERN (offline_save, Tabelle buffs)
# ====================================================
# Effekte des Spielers mit offline_save speichern (beim Verlassen der Welt und mit jedem Speichern der Figur);
# Dauer-Effekte passiver Fertigkeiten und Schalter-Effekte nicht (kommen beim Betreten neu bzw. enden)
func store(p: Dictionary) -> void:
	var db = world.get("db") if world != null else null
	if db == null or not _is_player(p) or not p.has("id"):
		return
	var now = _now()
	var unix = int(Time.get_unix_time_from_system())
	db.run("DELETE FROM buffs WHERE character_id = ?", [p["id"]])
	var slot = 0
	for b in p.get("buffs", []):
		var st: Dictionary = states.get(int(b["id"]), {})
		if int(st.get("offline_save", 0)) != 1 or b.has("passive") or b.has("switch"):
			continue
		var left = int(b["end"]) - now if int(b["end"]) > 0 else -1
		if left != -1 and left < MIN_TIME:
			continue
		if not db.run("INSERT INTO buffs (character_id, slot, state_id, src, stack, left_ms, time_ms, vals, saved) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)",
				[p["id"], slot, int(b["id"]), int(b["src"]), int(b["stack"]), left, int(b["time"]), JSON.stringify(b.get("values", [])), unix]):
			log_line.call("FEHLER Datenbank: " + db.last_error)
		slot += 1

# Gespeicherte Effekte beim Betreten der Welt wieder anlegen (Restzeit wie beim Abmelden; mit offline_timing abzüglich
# der abgemeldeten Zeit) -> Anzahl
func restore(peer: int, p: Dictionary) -> int:
	var db = world.get("db") if world != null else null
	if db == null:
		return 0
	var rows = db.query("SELECT state_id, src, stack, left_ms, time_ms, vals, saved FROM buffs WHERE character_id = ? ORDER BY slot", [p["id"]])
	var unix = int(Time.get_unix_time_from_system())
	var n = 0
	for r in (rows if rows != null else []):
		var id = int(r["state_id"])
		var st: Dictionary = states.get(id, {})
		if st.is_empty():
			continue
		var left = int(r["left_ms"])
		if left > 0 and int(st.get("offline_timing", 0)) == 1:
			left -= (unix - int(r["saved"])) * 1000
			if left < MIN_TIME:
				continue
		var vals = JSON.parse_string(str(r["vals"]))
		var src = {"id": int(r["src"])}
		var ok = false
		for i in maxi(1, int(r["stack"])): # Stapel: gleich oft anlegen (Regel 6 stapelt gleiche Werte)
			ok = apply(p, str(p.get("map", "")), id, vals if vals is Array else [], left if left > 0 else int(r["time_ms"]), 100, src) or ok
		for b in p.get("buffs", []):
			if int(b["id"]) == id and int(b["src"]) == int(r["src"]):
				b["time"] = maxi(int(r["time_ms"]), int(b["time"])) # Gesamtdauer für die Anzeige
		if ok:
			n += 1
	if n > 0:
		_changed(p)
		log_line.call("Statuseffekte: %s bekommt %d gespeicherte Effekte zurück" % [p.get("name", "?"), n])
	return n

# Träger verlässt die Welt / verschwindet: nur vergessen (keine Meldung)
func forget(obj: Dictionary) -> void:
	obj["buffs"] = []
	obj["switch_on"] = []
	obj["buff_mod"] = {}
	obj["seal"] = {}
	obj["buff_immune"] = 0
	_holders.erase(_key(obj))

func list_of(obj: Dictionary) -> Array:
	var now = _now()
	var out = []
	for b in obj.get("buffs", []):
		out.append([int(b["id"]), int(b["stack"]), maxi(0, int(b["end"]) - now) if int(b["end"]) > 0 else 0, int(b["time"]),
			int(states.get(int(b["id"]), {}).get("light", -1))])
	return out


# ====================================================
# TAKT (world.gd, 10 / s)
# ====================================================
func tick() -> void:
	var now = _now()
	for k in _holders.keys():
		var h = _holders.get(k)
		if h == null:
			continue
		var obj: Dictionary = h[0]
		if int(obj.get("hp", 0)) <= 0:
			continue
		var changed = false
		for b in obj.get("buffs", []).duplicate():
			if not obj["buffs"].has(b):
				continue
			if b.has("delay_until") and now >= int(b["delay_until"]):
				_activate(obj, b)
			while b["active"] and now >= int(b["next"]) and int(obj.get("hp", 0)) > 0:
				b["next"] = int(b["next"]) + 1000
				for e in b["effects"]:
					if e["name"] in PERIODIC:
						e["elapsed"] = int(e["elapsed"]) + 1
						var interval = maxi(1, (int(absf(float(e["value"]))) if e["name"] == AURA else int(e["param"])) / 1000)
						if int(e["elapsed"]) >= interval:
							e["elapsed"] = int(e["elapsed"]) - interval
							_periodic(obj, b, e)
			if int(obj.get("hp", 0)) <= 0:
				break
			if (int(b["end"]) > 0 and now >= int(b["end"])) or (b.get("combat_end", false) and _fighting(obj)):
				_remove(obj, b)
				changed = true
		if changed and int(obj.get("hp", 0)) > 0:
			_changed(obj)

func _periodic(obj: Dictionary, b: Dictionary, e: Dictionary) -> void:
	var v = float(e["value"])
	var stack = int(b.get("stack", 1))
	match str(e["name"]):
		"decHp2Death":
			_hurt(obj, b, int(v) * stack, true)
		"decHp":
			_hurt(obj, b, int(v) * stack, false)
		"persistHeal":
			_heal(obj, b, int(v * (1.0 + float(mods_of(obj).get("heal%", 0)) / 1000.0)))
		"incMp":
			_mana(obj, int(v))
		"decMp":
			_mana(obj, -int(v) * stack)
		"aura":
			if casting != null and casting.has_method("aura_tick") and b.has("skill"):
				casting.aura_tick(obj, int(b["skill"]), int(b.get("skill_level", 1)))

func _instant(obj: Dictionary, b: Dictionary, e: Dictionary) -> void:
	var v = float(e["value"])
	match str(e["name"]):
		"genMob":
			_gen_mob(obj, b)
		"heal":
			_heal(obj, b, int(v * (1.0 + float(mods_of(obj).get("heal%", 0)) / 1000.0)))
		"subHp":
			_hurt(obj, b, int(v), true)
		"subHpNotDeath":
			_hurt(obj, b, int(v), false)
		"addMp":
			_mana(obj, int(v))
		"subMp":
			_mana(obj, -int(v))
		"break":
			if casting != null and _is_player(obj) and obj.has("cast"):
				casting.interrupt(_peer_of(obj), obj)
		"repel":
			_repel(obj, b, v)
		"taunt", "assault":
			_provoke(obj, b)
		"dispel", "dispelOnce":
			_dispel(obj, b, func(x): return int(states.get(int(x["id"]), {}).get("bag", 0)) & int(e["param"]) != 0,
				e["name"] == "dispelOnce")
		"clearFilter":
			_dispel(obj, b, func(x): return int(x["id"]) == int(v), false)
		"gohome": # Stadtportal (ReturnToTown)
			if combat != null and _is_player(obj):
				combat.return_to_town(obj)


# ====================================================
# WIRKEN
# ====================================================
# Schaden aus einem Effekt (BeHurt): Meldung hit mit buff, Aggro, Tod mit Belohnung für den Zaubernden
# genMob (GenMob::TakeEffect): mob {id, num, time s, pos, pos_type} der Fertigkeit; Lage 0 neben dem Träger, 1 an pos,
# 2 Träger - pos (z.B. 4575 "Segen der Erde (Säen)": ein Setzling an der Figur, 600 s); auf der Map des Effekts
func _gen_mob(obj: Dictionary, b: Dictionary) -> void:
	var mob: Dictionary = b.get("mob", {})
	var nm = world.npc_maps.get(str(b.get("map", ""))) if world != null and not mob.is_empty() else null
	if nm == null:
		return
	var at: Vector3 = obj.get("pos", Vector3.ZERO)
	var off = Vector3(float(mob["pos"][0]), float(mob["pos"][1]), float(mob["pos"][2])) if mob.get("pos", []).size() == 3 else Vector3.ZERO
	var made = []
	for i in mini(int(mob.get("num", 0)), MOB_MAX):
		var pos = at
		match int(mob.get("pos_type", 0)):
			0:
				var a = randf() * TAU
				pos += Vector3(cos(a), 0.0, sin(a)) * randf() * MOB_NEAR
			1:
				pos = off
			2:
				pos = at - off
		var id = nm.spawn_minor(int(mob["id"]), pos, float(mob.get("time", 0)), Time.get_ticks_msec() / 1000.0) # Uhr von npcs.tick
		if id != 0:
			made.append(id)
	log_line.call("Statuseffekte: %s erzeugt %d x Monster %d für %d s (%s)" % [str(obj.get("name", obj.get("id", ""))), made.size(),
		int(mob["id"]), int(mob.get("time", 0)), str(b.get("map", ""))])

func _hurt(obj: Dictionary, b: Dictionary, amount: int, can_kill: bool) -> void:
	if sealed(obj, "invincible"):
		return
	var hp = int(obj.get("hp", 0))
	if not can_kill:
		amount = mini(amount, hp - 1)
	if amount < 1 or hp <= 0:
		return
	var absorbed = shield(obj, amount)
	amount -= absorbed
	obj["hp"] = maxi(0, hp - amount)
	var now = _now() / 1000.0
	var player = _is_player(obj)
	if player:
		obj["fight"] = now
	else:
		obj["last_hit"] = now
		if int(obj.get("target", 0)) == 0 and _player_by_id(int(b["src"])) != null:
			obj["target"] = int(b["src"])
			obj["fight"] = true
			obj["to"] = null
	var msg = {"src": b["src"], "dst": obj["id"], "dmg": amount, "miss": false, "crit": false,
		"buff": b["id"], "hp": obj["hp"], "max_hp": obj["max_hp"]}
	if absorbed > 0:
		msg["absorb"] = absorbed
	_to_viewers(obj, b["map"], "hit", msg)
	if player:
		_push_stats(obj)
	if amount > 0 and int(obj["hp"]) > 0:
		end_event(obj, END_HURT)
	if int(obj["hp"]) <= 0 and combat != null:
		if player:
			combat.player_killed(obj)
		else:
			combat.monster_killed(int(b["src"]), b["map"], obj)

func _heal(obj: Dictionary, b: Dictionary, amount: int) -> void:
	var hp = int(obj.get("hp", 0))
	if amount < 1 or hp <= 0:
		return
	obj["hp"] = mini(int(obj["max_hp"]), hp + amount)
	# amount = ganzer Heilbetrag, auch wenn das Leben schon voll ist (wie im Spiel: Wirkung von Ausrüstung und
	# Fertigkeiten bleibt außerhalb des Kampfes sichtbar)
	_to_viewers(obj, b["map"], "heal", {"src": b["src"], "dst": obj["id"], "amount": amount, "buff": b["id"],
		"hp": obj["hp"], "max_hp": obj["max_hp"]})
	if _is_player(obj):
		_push_stats(obj)

func _mana(obj: Dictionary, amount: int) -> void:
	var mp = int(obj.get("mp", 0))
	obj["mp"] = clampi(mp + amount, 0, int(obj.get("max_mp", 0)))
	if obj["mp"] != mp and _is_player(obj):
		_push_stats(obj)


# ====================================================
# WERTE
# ====================================================
# Summe der Werte-Wirkungen (je Stapel), Höchst-Leben / -Mana gleich am Träger, Tempo als speed_add
func _recalc(obj: Dictionary) -> void:
	var m = {}
	for b in obj.get("buffs", []):
		if not b.get("active", false):
			continue
		for e in b["effects"]:
			var key = MODS.get(e["name"], "")
			if key == "":
				continue
			var v = float(e["value"]) * int(e["times"])
			if key in TO_PERCENT:
				v *= 100.0
			elif key in PERMILLE:
				v *= 1000.0
			m[key] = float(m.get(key, 0.0)) + v
	var changed = m != obj.get("buff_mod", {}) # andere Werte (C-Fenster: Meisterschaft, Genauigkeit ...) -> stats
	obj["buff_mod"] = m
	for k in ["hp", "mp"]:
		var base = int(obj.get("max_" + k, 0)) - int(obj.get("buff_" + k, 0))
		var add = int(float(m.get("max_" + k, 0.0)) + base * float(m.get("max_%s%%" % k, 0.0)) / 1000.0)
		if add != int(obj.get("buff_" + k, 0)):
			obj["buff_" + k] = add
			obj["max_" + k] = maxi(1, base + add)
			obj[k] = mini(int(obj.get(k, 0)), int(obj["max_" + k]))
			changed = true
	var speed = float(m.get("speed", 0.0))
	if absf(speed - float(obj.get("speed_add", 0.0))) > 0.0001:
		obj["speed_add"] = speed
		changed = true
	if changed and _is_player(obj):
		_push_stats(obj)
	_recalc_seals(obj)

# Werte neu berechnen (Grundwerte geändert, z.B. Stufenaufstieg: Prozent-Effekte vom neuen Höchst-Leben)
func refresh(obj: Dictionary) -> void:
	_recalc(obj)

static func mods_of(obj: Dictionary) -> Dictionary:
	return obj.get("buff_mod", {})

# Kampfwerte (combat.gd: dmg [min, max], def, hit, eva, crit, crit_dmg, anti_crit, anti_crit_dmg) mit den Effekten
static func with_mods(props: Dictionary, obj: Dictionary) -> Dictionary:
	var m: Dictionary = obj.get("buff_mod", {})
	if m.is_empty():
		return props
	var out = props.duplicate()
	var d: Array = props.get("dmg", [1, 1])
	var scale = 1.0 + float(m.get("dmg%", 0.0)) / 1000.0
	out["dmg"] = [maxf(0.0, (float(d[0]) + float(m.get("dmg", 0.0))) * scale), maxf(0.0, (float(d[1]) + float(m.get("dmg", 0.0))) * scale)]
	for k in ["def", "hit", "eva"]:
		out[k] = maxf(0.0, (float(props.get(k, 0)) + float(m.get(k, 0.0))) * (1.0 + float(m.get(k + "%", 0.0)) / 1000.0))
	for k in TO_PERCENT:
		out[k] = float(props.get(k, 0)) + float(m.get(k, 0.0))
	out["absorb"] = float(props.get("absorb", 0.0)) + float(m.get("absorb", 0.0))
	return out


# ====================================================
# KONTROLLE (F5)
# ====================================================
# Siegel aus den aktiven Effekten (Zähler je Siegel wie active_seal), Immunität als Maske; Wechsel -> _seal_changed
func _recalc_seals(obj: Dictionary) -> void:
	var s = {}
	var immune = 0
	for b in obj.get("buffs", []):
		if not b.get("active", false):
			continue
		for e in b["effects"]:
			for k in SEALS.get(e["name"], []):
				s[k] = int(s.get(k, 0)) + 1
			if e["name"] == "immune":
				immune |= int(e["param"])
	obj["buff_immune"] = immune
	var old: Dictionary = obj.get("seal", {})
	obj["seal"] = s
	var gained = []
	var changed = false
	for k in SEAL_KEYS:
		var on = int(s.get(k, 0)) > 0
		if on != (int(old.get(k, 0)) > 0):
			changed = true
			if on:
				gained.append(k)
	if changed:
		_seal_changed(obj, gained)

# Spieler: Meldung seal; neu schweigend / betäubt -> Zaubern bricht ab (OnSilent / OnIdle), neu ohne Normalangriff ->
# er endet (OnUnarm). Monster bleiben bei root / idle stehen (OnRoot: npc_move zum eigenen Ort)
func _seal_changed(obj: Dictionary, gained: Array) -> void:
	var s = seals_of(obj)
	if _is_player(obj):
		var peer = _peer_of(obj)
		if peer >= 0:
			net.push(peer, "seal", s)
		if "silent" in gained and casting != null and obj.has("cast"):
			casting.cancel(peer, obj, true, "Siegel")
		if "melee" in gained and combat != null:
			combat.stop(obj)
	elif ("root" in gained or "idle" in gained) and obj.get("to") != null:
		obj["to"] = null
		var nm = world.npc_maps.get(str(obj.get("buff_map", ""))) if world != null else null
		if nm != null:
			nm.moves.append(obj["id"])
	var on = SEAL_KEYS.filter(func(k): return s[k])
	log_line.call("Statuseffekte: %s %s" % [obj.get("name", obj["id"]), "Siegel " + ", ".join(on) if not on.is_empty() else "ohne Siegel"])

# {root, silent, melee, idle, diet, disarm, invincible} -> bool (Meldung seal)
static func seals_of(obj: Dictionary) -> Dictionary:
	var out = {}
	for k in SEAL_KEYS:
		out[k] = sealed(obj, k)
	return out

static func sealed(obj: Dictionary, what: String) -> bool:
	return int(obj.get("seal", {}).get(what, 0)) > 0

# Rückstoß um meters vom Zaubernden weg (KnockBack): Spieler -> pos_correct, Monster gleiten in 0,3 s dorthin
func _repel(obj: Dictionary, b: Dictionary, meters: float) -> void:
	var src = _player_by_id(int(b["src"]))
	if src == null or meters <= 0.0 or sealed(obj, "invincible"):
		return
	var away = Vector2(obj["pos"].x - src["pos"].x, obj["pos"].z - src["pos"].z)
	away = (away.normalized() if away.length() > 0.01 else Vector2(0, 1)) * meters
	var to: Vector3 = obj["pos"] + Vector3(away.x, 0.0, away.y)
	if _is_player(obj):
		obj["pos"] = to
		obj["t"] = _now()
		var peer = _peer_of(obj)
		if peer >= 0:
			net.push(peer, "pos_correct", {"pos": [to.x, to.y, to.z], "dir": obj.get("dir", 0.0)})
		return
	var nm = world.npc_maps.get(str(obj.get("buff_map", ""))) if world != null else null
	if nm == null:
		return
	if nm.has_method("knock_back_pos"): # wie die Leiche: auf der Wegekarte bis vor das erste Hindernis, Höhe vom Boden
		to = nm.knock_back_pos(obj["pos"], away, meters)
	elif nm.terrain != null:
		to.y = nm.terrain.height(to.x, to.z) + (obj["pos"].y - nm.terrain.height(obj["pos"].x, obj["pos"].z))
	obj["to"] = to
	obj["speed"] = meters / 0.3
	nm.moves.append(obj["id"])

# Spott (BeTaunted / BeDefied): das Monster greift den Zaubernden an
func _provoke(obj: Dictionary, b: Dictionary) -> void:
	if _is_player(obj) or _player_by_id(int(b["src"])) == null:
		return
	obj["target"] = int(b["src"])
	obj["fight"] = true
	obj["last_hit"] = _now() / 1000.0
	if not sealed(obj, "root"):
		obj["to"] = null

# Effekte entfernen (Bannen): alle, auf die match passt, bzw. nur den zuletzt angelegten; nie den bannenden selbst
func _dispel(obj: Dictionary, b: Dictionary, match_fn: Callable, last_only: bool) -> void:
	var hit = obj.get("buffs", []).filter(func(x): return x != b and not x.has("passive") and match_fn.call(x))
	if hit.is_empty():
		return
	for x in ([hit[-1]] if last_only else hit):
		_remove(obj, x)
	_changed(obj)


# ====================================================
# HILFEN
# ====================================================
func _changed(obj: Dictionary) -> void:
	_to_viewers(obj, str(obj.get("buff_map", obj.get("map", ""))), "buffs", {"id": obj["id"], "list": list_of(obj), "look": look_of(obj)})
	_switch_sync(obj)


# ====================================================
# AUSSEHEN (Video-Fahrplan V9): Tarnung und Verwandlung
# ====================================================
# {sneak: getarnt, shape: Vorlage CHANGE_SHAPE_ESSENCE oder 0} aus den wirkenden Effekten; bei mehreren Verwandlungen
# gilt die mit dem höchsten Vorrang (param, 0 - 100) wie CECPlayer::TransformShape
static func look_of(obj: Dictionary) -> Dictionary:
	var sneak = false
	var shape = 0
	var prio = -1
	for b in obj.get("buffs", []):
		if not b.get("active", false):
			continue
		for e in b["effects"]:
			if int(e.get("times", 0)) <= 0:
				continue
			if e["name"] == "invisible":
				sneak = true
			elif e["name"] == "changeShape" and int(e["param"]) > prio and int(e["value"]) > 0:
				prio = int(e["param"])
				shape = int(e["value"])
	return {"sneak": sneak, "shape": shape}

static func sneaking(obj: Dictionary) -> bool:
	return bool(look_of(obj)["sneak"])

# Eigener Angriff oder eine Fertigkeit: Effekte mit invisible enden (auch ein Schalter wie Pirschender Schatten geht aus)
# -> true, wenn eine Tarnung endete
func break_sneak(obj: Dictionary) -> bool:
	var gone = obj.get("buffs", []).filter(func(b): return b["effects"].any(func(e): return e["name"] == "invisible"))
	for b in gone:
		_remove(obj, b)
	if not gone.is_empty():
		_changed(obj)
	return not gone.is_empty()

# Ereignis an einer Figur / einem Monster (combat.gd, skill_cast.gd, Schaden über Zeit): Effekte mit dieser Endbedingung
# (END_EVENTS) zählen herunter und enden bei 0, z.B. der Angriffs-Bonus der Tarnung (684) nach dem ersten Treffer -> true,
# wenn einer endete
func end_event(obj: Dictionary, code: int) -> bool:
	var gone = []
	var now = _now()
	for b in obj.get("buffs", []):
		var ends: Dictionary = b.get("ends", {})
		# eben erst angelegt (z.B. von der Fertigkeit, deren Schaden gerade trifft): zählt noch nicht
		if not ends.has(code) or not b.get("active", false) or now - int(b.get("start", 0)) < FRESH_MS:
			continue
		ends[code] = int(ends[code]) - 1
		if int(ends[code]) <= 0:
			gone.append(b)
	for b in gone:
		_remove(obj, b)
	if not gone.is_empty():
		_changed(obj)
	return not gone.is_empty()

# Faktor der Zauberzeiten (modifySkillTimeByS): 0,15 -> 0,85
static func skill_time_factor(obj: Dictionary) -> float:
	return clampf(1.0 - float(mods_of(obj).get("skill_time", 0.0)), 0.1, 3.0)


# ====================================================
# PASSIVE FERTIGKEITEN UND SCHALTER (F7, SkillWrapper SwitchOn / SwitchOff / TrySwitchOff)
# ====================================================
# Ein Schalter ist an, solange mindestens ein Effekt mit seiner Markierung switch auf der Figur liegt (der erste
# meldet skill_switch {id, on: true}, das Ende des letzten - abgelaufen, gebannt, Tod - on: false)
func switched(obj: Dictionary) -> Array:
	var out = []
	for b in obj.get("buffs", []):
		if b.has("switch") and not int(b["switch"]) in out:
			out.append(int(b["switch"]))
	return out

func is_switched(obj: Dictionary, skill_id: int) -> bool:
	return obj.get("buffs", []).any(func(b): return int(b.get("switch", 0)) == skill_id)

# Schalter aus: alle seine Effekte entfernen (TrySwitchOff)
func switch_off(obj: Dictionary, skill_id: int) -> void:
	var gone = obj.get("buffs", []).filter(func(b): return int(b.get("switch", 0)) == skill_id)
	for b in gone:
		_remove(obj, b)
	if not gone.is_empty():
		_changed(obj)

# Dauer-Effekte einer passiven Fertigkeit entfernen (neue Stufe: UndoEffect, dann TakeEffect) -> Anzahl
func remove_passive(obj: Dictionary, skill_id: int, notify: bool = true) -> int:
	var gone = obj.get("buffs", []).filter(func(b): return int(b.get("passive", 0)) == skill_id)
	for b in gone:
		_remove(obj, b)
	if notify and not gone.is_empty():
		_changed(obj)
	return gone.size()

func _switch_sync(obj: Dictionary) -> void:
	if not _is_player(obj):
		return
	var now_on = switched(obj)
	var was: Array = obj.get("switch_on", [])
	if now_on == was:
		return
	obj["switch_on"] = now_on
	var peer = _peer_of(obj)
	if peer < 0:
		return
	for id in now_on:
		if not id in was:
			net.push(peer, "skill_switch", {"id": id, "on": true})
	for id in was:
		if not id in now_on:
			net.push(peer, "skill_switch", {"id": id, "on": false})

func _to_viewers(obj: Dictionary, map_name: String, what: String, data: Dictionary) -> void:
	if world == null:
		return
	var pos: Vector3 = obj.get("pos", Vector3.ZERO)
	for peer in world.players:
		var o = world.players[peer]
		if o["map"] == map_name and o["pos"].distance_to(pos) <= Proto.VIEW_RANGE:
			net.push(peer, what, data)

func _push_stats(p: Dictionary) -> void:
	if world == null or not stats_push.is_valid():
		return
	for peer in world.players:
		if world.players[peer] == p:
			stats_push.call(peer, p)
			return

func _peer_of(p: Dictionary) -> int:
	if world == null:
		return -1
	for peer in world.players:
		if world.players[peer] == p:
			return peer
	return -1

func _player_by_id(id: int):
	if world == null:
		return null
	for p in world.players.values():
		if int(p["id"]) == id:
			return p
	return null

func _fighting(obj: Dictionary) -> bool:
	if _is_player(obj):
		return _now() / 1000.0 - float(obj.get("fight", -100.0)) < COMBAT_TIME
	return obj.get("fight", false) == true

func _now() -> int:
	return int(clock.call()) if clock.is_valid() else Time.get_ticks_msec()

static func _is_player(obj: Dictionary) -> bool:
	return int(obj.get("id", 0)) < Proto.NPC_ID_BASE

static func _key(obj: Dictionary) -> int:
	return int(obj.get("id", 0))
