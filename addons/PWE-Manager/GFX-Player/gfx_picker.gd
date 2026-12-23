@tool
extends ConfirmationDialog

# ====================================================
# Datei der Spieldaten auswählen (GFX-Player, K3): Textur, Unter-GFX, Modell, Klang oder ECModel. Suche nach Teilen von Name oder
# Ordner, Texturen mit Bild, Klänge zum Anhören. Was gewählt wurde, kommt in der Schreibweise der .gfx (Pfad mit \ ab dem Ordner
# der Art).
#   pick(Art, jetziger Wert, danach)   danach(Pfad) bei OK
# ====================================================

const KINDS = { # Art: [Ordner, Endungen, Titel, davor in der .gfx]
	"tex": ["gfx/textures", ["dds", "tga", "bmp", "png", "jpg"], "Textur wählen", ""],
	"gfx": ["gfx", ["gfx"], "Unter-GFX wählen", ""],
	"model": ["gfx/models", ["smd"], "Modell wählen", ""],
	"sound": ["sfx", ["wav", "mp3", "ogg"], "Klang wählen", ""],
	"ecm": ["models", ["ecm"], "ECModel wählen", "Models\\"],
}
const MAX_HITS = 400

var source = Callable() # -> Importer der Vorschau
var texture = Callable() # TexFile -> Texture2D
var play_sound = Callable() # Klang -> spielt
var extra = Callable() # -> weitere GfxPath (neue GFX in GFX_Edit)

static var _lists = {} # Ordner -> [Pfad ...]
var _kind = ""
var _after = Callable()
var _search: LineEdit
var _hits: ItemList
var _count: Label
var _image: TextureRect
var _listen: Button


func _init() -> void:
	ok_button_text = "Nehmen"
	cancel_button_text = "Abbrechen"
	var box = VBoxContainer.new()
	add_child(box)
	_search = LineEdit.new()
	_search.placeholder_text = "Suche: Teile von Name oder Ordner"
	_search.clear_button_enabled = true
	_search.text_changed.connect(func(_t): _fill())
	_search.text_submitted.connect(func(_t): _confirm())
	box.add_child(_search)
	var split = HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(split)
	_hits = ItemList.new()
	_hits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hits.custom_minimum_size = Vector2(320, 320)
	_hits.item_selected.connect(_on_selected)
	_hits.item_activated.connect(func(_i): _confirm())
	split.add_child(_hits)
	_image = TextureRect.new()
	_image.custom_minimum_size = Vector2(220, 220)
	_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	split.add_child(_image)
	var row = HBoxContainer.new()
	box.add_child(row)
	_count = Label.new()
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_count)
	_listen = Button.new()
	_listen.text = "Anhören"
	_listen.pressed.connect(func(): if chosen() != "": play_sound.call(chosen()))
	row.add_child(_listen)
	confirmed.connect(func(): if chosen() != "": _after.call(chosen()))

func pick(kind: String, now: String, after: Callable) -> void:
	_kind = kind
	_after = after
	title = KINDS[kind][2]
	_image.visible = kind == "tex"
	_image.texture = null
	_listen.visible = kind == "sound"
	_search.text = ""
	_fill(now)
	popup_centered(Vector2i(Vector2(640 if kind == "tex" else 520, 480) * EditorInterface.get_editor_scale()))
	_search.grab_focus()

func chosen() -> String:
	return str(_hits.get_item_metadata(_hits.get_selected_items()[0])) if _hits.is_anything_selected() else ""

func _confirm() -> void:
	if not _hits.is_anything_selected() and _hits.item_count > 0 and _hits.is_item_selectable(0):
		_hits.select(0)
	if chosen() != "":
		hide()
		_after.call(chosen())

func _fill(now: String = "") -> void:
	_hits.clear()
	var words = _search.text.to_lower().replace("\\", "/").split(" ", false)
	var all = files_of(_kind, source.call())
	if _kind == "gfx" and extra.is_valid():
		all = all + Array(extra.call())
	var want = _norm(now)
	var n = 0
	if want != "" and words.is_empty(): # beim Öffnen: der jetzige Wert, dann was im selben Ordner liegt
		var dir = want.get_base_dir()
		var here = all.filter(func(p): return _norm(KINDS[_kind][3] + p).get_base_dir() == dir)
		all = here.filter(func(p): return _norm(KINDS[_kind][3] + p) == want) + here.filter(func(p): return _norm(KINDS[_kind][3] + p) != want) \
			+ all.filter(func(p): return _norm(KINDS[_kind][3] + p).get_base_dir() != dir)
	for p in all:
		var low = p.to_lower()
		if not Array(words).all(func(w): return low.contains(w)):
			continue
		n += 1
		if n > MAX_HITS:
			continue
		var i = _hits.add_item(p)
		var raw = KINDS[_kind][3] + p.replace("/", "\\")
		_hits.set_item_metadata(i, raw)
		if want != "" and _norm(raw) == want:
			_hits.select(i)
	_count.text = "%d Treffer%s" % [n, ", die ersten %d" % MAX_HITS if n > MAX_HITS else ""]
	if _hits.is_anything_selected():
		_hits.ensure_current_is_visible()
		_on_selected(_hits.get_selected_items()[0])

func _on_selected(_i: int) -> void:
	if _kind == "tex" and texture.is_valid():
		_image.texture = texture.call(chosen())

static func _norm(p: String) -> String:
	return p.strip_edges().replace("\\", "/").to_lower()

# Dateien einer Art, Pfade ab ihrem Ordner; einmal gelesen
static func files_of(kind: String, importer) -> Array:
	var dir: String = KINDS[kind][0]
	var at = importer.data_root + "|" + dir
	if not _lists.has(at):
		var out = []
		var root: String = importer.find_game_dir(dir)
		if root != "":
			_walk(importer, root, "", KINDS[kind][1], out)
		out.sort()
		_lists[at] = out
	return _lists[at]

static func _walk(importer, dir: String, rel: String, ends: Array, out: Array) -> void:
	var l: Dictionary = importer.files.list_dir(dir)
	for f in l["files"]:
		if str(f).get_extension().to_lower() in ends:
			out.append(rel + str(f))
	for s in l["dirs"]:
		_walk(importer, dir.path_join(str(s)), rel + str(s) + "/", ends, out)
