extends RefCounted

# ====================================================
# Patch Notes für die Mitte des Patchers (dort zeigte das Original eine Webseite): Abschnitt "## Patch Notes" der README.md
# des Projekts (englisch, je Datum ein <details>-Block mit <summary>) -> BBCode für RichTextLabel. Überschriften der Daten in
# Gold, Zwischenüberschriften (**...**) hell, Aufzählungen mit Fortsetzungszeilen zusammengefügt, `Code` bläulich.
# ====================================================

const DATE_COLOR = "#fdeb85"
const TITLE_COLOR = "#d9c9a2"
const HEAD_COLOR = "#f2ff91"
const CODE_COLOR = "#9fd3ff"


static func from_file(path: String) -> String:
	var f = FileAccess.open(path, FileAccess.READ)
	return to_bbcode(f.get_as_text()) if f != null else ""

static func to_bbcode(md: String) -> String:
	var lines = md.replace("\r", "").split("\n")
	var start = -1
	for i in lines.size():
		if lines[i].strip_edges().to_lower() == "## patch notes":
			start = i + 1
			break
	if start < 0:
		return ""
	var out = PackedStringArray()
	var item = "" # laufender Aufzählungspunkt (Fortsetzungszeilen kommen dazu)
	for i in range(start, lines.size()):
		var raw: String = lines[i]
		var s = raw.strip_edges()
		if s.begins_with("## "):
			break
		if raw.begins_with("  ") and item != "" and s != "" and not s.begins_with("- "):
			item += " " + s
			continue
		if item != "":
			out.append("  • " + _inline(item))
			item = ""
		if s.begins_with("<summary>"):
			var t = s.trim_prefix("<summary>").trim_suffix("</summary>")
			var date = ""
			var b0 = t.find("<b>")
			var b1 = t.find("</b>")
			if b0 >= 0 and b1 > b0:
				date = t.substr(b0 + 3, b1 - b0 - 3)
				t = t.substr(b1 + 4).strip_edges().trim_prefix("–").trim_prefix("-").strip_edges()
			if not out.is_empty():
				out.append("")
			out.append("[font_size=15][b][color=%s]%s[/color][/b][/font_size]" % [DATE_COLOR, _esc(date)])
			if t != "":
				out.append("[color=%s]%s[/color]" % [TITLE_COLOR, _esc(t)])
			continue
		if s == "" or s.begins_with("<") or (s.begins_with("*") and s.ends_with("*") and not s.begins_with("**")):
			continue
		if s.begins_with("**") and s.ends_with("**") and s.length() > 4:
			out.append("[b][color=%s]%s[/color][/b]" % [HEAD_COLOR, _esc(s.substr(2, s.length() - 4))])
			continue
		if s.begins_with("- "):
			item = s.substr(2)
			continue
		out.append(_inline(s))
	if item != "":
		out.append("  • " + _inline(item))
	return "\n".join(out)

# Markdown in einer Zeile: **fett**, `Code`, [Text](Link) -> Text
static func _inline(s: String) -> String:
	var t = _esc(s)
	var re_link = RegEx.create_from_string("\\[lb\\]([^\\]]*)\\]\\([^)]*\\)")
	t = re_link.sub(t, "$1", true)
	var re_bold = RegEx.create_from_string("\\*\\*([^*]+)\\*\\*")
	t = re_bold.sub(t, "[b]$1[/b]", true)
	var re_code = RegEx.create_from_string("`([^`]+)`")
	t = re_code.sub(t, "[color=%s]$1[/color]" % CODE_COLOR, true)
	return t

static func _esc(s: String) -> String:
	return s.replace("[", "[lb]")
