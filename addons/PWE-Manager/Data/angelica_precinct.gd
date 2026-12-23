@tool
extends RefCounted

# ====================================================
# Gebiete einer Map: maps/<Map>/precinct.clt (Textform, UTF-16 mit BOM, "Element pricinct file (client
# version)"). Je Gebiet:
#   "Name"
#   ID  Eckpunkte  Markierungen  Priorität  Ziel-Instanz  Musik-Anzahl  Musik-Pause  Musik-Schleife ...   (ganze Zahlen)
#   vier Wiederbelebungspunkte   Maske, Instanz, x, y, z
#   Eckpunkte                    x  y  z   (Umriss in x / z)
#   Markierungen                 je Zeile "Name" Art x y z (hier nicht gebraucht)
#   dann je Zeile (CELPrecinct::Load): Umgebungsklang am Tag (relativ zu sfx\), die Musikstücke (Music\...ogg),
#   Umgebungsklang in der Nacht (ab Version 3), Höhen-Musik mit unterer / oberer Höhe (ab 11), deren Art (ab 12)
# Ein Punkt gehört zu dem Gebiet mit dem kleinsten Prioritätswert, das ihn enthält (bei Gleichstand zum
# späteren in der Datei): die ganze Map hat einen großen Wert, Städte und Lager kleine.
# Musik / Umgebungsklang (CECWorld::_UpdatePrecinctMusic / _UpdatePrecinctBackGroundSound): von den Gebieten am Punkt,
# die Musik bzw. einen Klang haben, das mit dem kleinsten Prioritätswert (bei Gleichstand das erste) - music_at / sound_at.
# Musik-Schleife (CELBackMusic): 0 einmal, 1 die ganze Liste immer wieder, 2 das erste Stück einmal, dann die übrigen.
# Nutzung: Client (Name der Rückkehrstadt im Stadtportal-Text, GameApi.GetHostTownName der Fertigkeiten-Skripte;
# Gebietsmusik und Umgebungsklang, Bug-Fahrplan B28; Gebietsname beim Betreten, Minikarte, Gebietskarte).
# Namen: es gibt nur eine precinct.clt je Map (die Spieldaten: deutsch), sie gilt für jede Sprache. read(.., language) gibt
# die Namen in der Sprache: Englisch / Französisch und die 9 in s9 chinesisch gebliebenen aus angelica_precinct_names.gd
# (erzeugt von tools/area_names/area_names.py aus area_names.tsv; Herkunft der Namen dort).
# ====================================================

const Names = preload("angelica_precinct_names.gd")

# [{id, name, priority, poly: PackedVector2Array (x, z), reborn: [Vector3], music: [Datei], music_loop, music_pause (s),
#   sound: Tag-Klang, sound_n: Nacht-Klang}]
var precincts: Array = []
var version = 0
var language = "Deu" # Deu / Eng / Franz: Sprache der Namen (angelica_precinct_names.gd)
var map = "" # Map der Datei (Schlüssel "Map/ID/Name" der Namen)

static var _num_line = RegEx.create_from_string("^-?\\d+(\\s+-?\\d+)+$")
static var _reborn_line = RegEx.create_from_string("^-?\\d+\\s*,\\s*-?\\d+\\s*,\\s*(-?[\\d.]+)\\s*,\\s*(-?[\\d.]+)\\s*,\\s*(-?[\\d.]+)$")


# files: angelica_files.gd, p_language: Sprache der Namen -> "" oder Fehler
func read(files, map_name: String, p_language: String = "Deu") -> String:
	precincts = []
	language = p_language
	map = map_name
	var path: String = files.resolve("maps/%s/precinct.clt" % map_name)
	if path == "" or not files.file_exists(path):
		return "precinct.clt fehlt (%s)" % map_name
	var b: PackedByteArray = files.get_bytes(path)
	var text = b.slice(2).get_string_from_utf16() if b.size() > 1 and b[0] == 0xFF and b[1] == 0xFE else files.decode(b)
	parse(text)
	return "" if not precincts.is_empty() else "precinct.clt ohne Gebiete (%s)" % map_name

func parse(text: String) -> void:
	var lines = text.replace("\r", "").split("\n")
	version = 0
	for l in lines.slice(0, 8):
		if l.strip_edges().begins_with("version"):
			version = int(l.strip_edges().split(" ", false)[-1])
	var i = 0
	while i + 5 < lines.size():
		var name_line = lines[i].strip_edges()
		var head = lines[i + 1].strip_edges()
		# Gebietsanfang: "Name", dann eine Zeile ganzer Zahlen, dann vier Wiederbelebungspunkte
		if not (name_line.length() >= 2 and name_line.begins_with("\"") and name_line.ends_with("\"")) \
				or _num_line.search(head) == null or _reborn_line.search(lines[i + 2].strip_edges()) == null:
			i += 1
			continue
		var nums = head.split(" ", false)
		var n_points = int(nums[1]) if nums.size() > 1 else 0
		var reborn = []
		for k in 4:
			var m = _reborn_line.search(lines[i + 2 + k].strip_edges())
			if m != null:
				reborn.append(Vector3(float(m.get_string(1)), float(m.get_string(2)), float(m.get_string(3))))
		var poly = PackedVector2Array()
		var j = i + 6
		while j < lines.size() and poly.size() < n_points:
			var v = lines[j].strip_edges().split(" ", false)
			if v.size() == 3:
				poly.append(Vector2(float(v[0]), float(v[2])))
			j += 1
		var raw = name_line.substr(1, name_line.length() - 2)
		var p = {"id": int(nums[0]), "name": local_name(raw, language, "%s/%s/%s" % [map, nums[0], raw]),
			"priority": int(nums[3]) if nums.size() > 3 else 0, "poly": poly, "reborn": reborn,
			"music": [], "music_pause": int(nums[6]) if nums.size() > 6 else 0, "music_loop": int(nums[7]) if nums.size() > 7 else 0,
			"sound": "", "sound_n": ""}
		# Markierungen überspringen, dann Klänge und Musik (je ein Wert pro Zeile)
		var n_marks = int(nums[2]) if nums.size() > 2 else 0
		var tail = []
		var need = n_marks + 1 + (int(nums[5]) if nums.size() > 5 else 0) + (1 if version >= 3 or version == 0 else 0)
		while j < lines.size() and tail.size() < need:
			var l = lines[j].strip_edges()
			j += 1
			if l != "":
				tail.append(l)
		if tail.size() == need:
			var vals = tail.slice(n_marks)
			p["sound"] = _unquote(vals[0])
			for k in range(1, vals.size() - (1 if version >= 3 or version == 0 else 0)):
				p["music"].append(_unquote(vals[k]))
			if version >= 3 or version == 0:
				p["sound_n"] = _unquote(vals[-1])
		precincts.append(p)
		i = j

# Name aus precinct.clt (deutsch) in der Sprache: erst der Eintrag "Map/ID/Name" (Namen, die je Ort anders heißen), dann der
# Name; ohne Eintrag bleibt er wie in der Datei
static func local_name(name: String, lang: String, key: String = "") -> String:
	var t: Dictionary = Names.BY_ID.get(key, {})
	if not t.has(lang):
		t = Names.NAMES.get(name, {})
	return str(t[lang]) if t.has(lang) else name

static func _unquote(s: String) -> String:
	return s.substr(1, s.length() - 2) if s.length() >= 2 and s.begins_with("\"") and s.ends_with("\"") else s

# Gebiet eines Punkts (kleinster Prioritätswert) oder {}
func at(x: float, z: float) -> Dictionary:
	var best = {}
	for p in precincts:
		if p["poly"].size() >= 3 and Geometry2D.is_point_in_polygon(Vector2(x, z), p["poly"]) \
				and (best.is_empty() or int(p["priority"]) <= int(best["priority"])):
			best = p
	return best

func name_at(x: float, z: float) -> String:
	return str(at(x, z).get("name", ""))

# Oberstes Gebiet am Punkt wie CECInstance::GetPrecinct(.., true, true) für den Gebietsnamen beim Betreten (Win_Zone): alle
# Gebiete, auch Priorität 0, kleinster Prioritätswert, bei Gleichstand das erste der Datei; {} = keins
func top_at(x: float, z: float) -> Dictionary:
	return _first_with(x, z, func(_p): return true)

# Gebiet mit Musik am Punkt (kleinster Prioritätswert, bei Gleichstand das erste) oder {}
func music_at(x: float, z: float) -> Dictionary:
	return _first_with(x, z, func(p): return not p["music"].is_empty())

# Gebiet mit Umgebungsklang (Tag bzw. Nacht) am Punkt oder {}
func sound_at(x: float, z: float, night: bool = false) -> Dictionary:
	var key = "sound_n" if night else "sound"
	return _first_with(x, z, func(p): return str(p[key]) != "")

func _first_with(x: float, z: float, has: Callable) -> Dictionary:
	var best = {}
	for p in precincts:
		if p["poly"].size() >= 3 and has.call(p) and Geometry2D.is_point_in_polygon(Vector2(x, z), p["poly"]) \
				and (best.is_empty() or int(p["priority"]) < int(best["priority"])):
			best = p
	return best
