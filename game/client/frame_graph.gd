extends Control

# ====================================================
# Bildzeit-Diagramm des Ressourcenmonitors (F11, resource_monitor.gd): die letzten SPAN_SEC in COLS Spalten. Jede Spalte zeigt
# ihr längstes Bild (blau) und das Mittel (grün) - bei mehreren hundert Bildern je Sekunde liegen viele Bilder in einer
# Spalte, ein einzelnes langes bleibt trotzdem sichtbar. Ein Bild, das länger als eine Spalte dauert, füllt alle Spalten, die es
# überdeckt. Rot = Ausreißer: mehr als SPIKE_FACTOR mal so lang wie zuletzt üblich und mindestens SPIKE_MIN_MS länger.
# Die Achse richtet sich nach den üblichen Bildern (99 %), nicht nach dem Ausreißer: der stößt oben an, seine Dauer steht dabei.
#   push(jetzt µs, ms, Aufteilung)   ein Bild (Aufteilung: frame_split.gd last - Bild, Physik, Takt, Zeichnen in ms)
#   summary(jetzt µs) -> String      Zeile darüber: 1 % langsamste Bilder, Zahl der Ausreißer, der größte und woran er lag
#   clear()
# Kosten: je Bild ein paar Zahlen, neu gezeichnet nur REDRAW_SEC-weise in zwei Aufrufen.
# ====================================================

const SPAN_SEC = 20.0
const COLS = 400
const SLOT_US = int(SPAN_SEC * 1000000.0 / COLS)
const REDRAW_SEC = 0.1
const SPIKE_FACTOR = 2.0
const SPIKE_MIN_MS = 3.0
const AVG_SEC = 1.0 # so weit zurück reicht "zuletzt üblich"
const TOPS = [2.0, 3.0, 5.0, 7.0, 10.0, 15.0, 20.0, 30.0, 40.0, 60.0, 100.0, 200.0, 500.0, 1000.0, 5000.0] # Achse in ms
const MARKS = [30, 60, 120, 144, 240, 500, 1000] # Linien bei so vielen FPS
const HIST = 256 # Häufigkeit der Bildzeiten in Stufen von 3 % ab HIST_MS (99 %-Wert ohne Sortieren)
const HIST_MS = 0.2
const HIST_STEP = 1.03
const COL_MAX = Color(0.45, 0.7, 0.95, 0.8)
const COL_AVG = Color(0.25, 0.55, 0.35, 0.9)
const COL_SPIKE = Color(1.0, 0.3, 0.2, 0.95)
const COL_LINE = Color(1, 1, 1, 0.3)
const COL_TEXT = Color(0.92, 0.95, 1.0, 0.95)
const LABELS = 6 # so viele Ausreißer beschriftet (die größten)

var spikes: Array = [] # [Zeitpunkt µs, ms, Aufteilung] der letzten SPAN_SEC
var _max = PackedFloat32Array()
var _sum = PackedFloat32Array()
var _n = PackedInt32Array()
var _red = PackedByteArray()
var _slot = -1 # laufende Spalte (Zeit / SLOT_US)
var _avg = 0.0
var _hist = [PackedInt32Array(), PackedInt32Array()] # laufende und vorige Hälfte der Spanne
var _hist_n = [0, 0]
var _hist_at = 0
var _drawn = 0
var _now = 0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(560, 90)
	clear()

func clear() -> void:
	for a in [_max, _sum, _n, _red]:
		a.resize(COLS)
	_max.fill(0.0)
	_sum.fill(0.0)
	_n.fill(0)
	_red.fill(0)
	spikes.clear()
	_slot = -1
	_avg = 0.0
	for i in 2:
		_hist[i].resize(HIST)
		_hist[i].fill(0)
		_hist_n[i] = 0
	_hist_at = 0
	_drawn = 0
	queue_redraw()

func push(now: int, ms: float, split: PackedFloat32Array) -> void:
	_now = now
	var slot = now / SLOT_US
	if _slot < 0:
		_slot = slot
	for s in range(maxi(_slot + 1, slot - COLS + 1), slot + 1): # neue Spalten leeren
		var k = s % COLS
		_max[k] = 0.0
		_sum[k] = 0.0
		_n[k] = 0
		_red[k] = 0
	_slot = slot
	var spike = _avg > 0.0 and ms > _avg * SPIKE_FACTOR and ms > _avg + SPIKE_MIN_MS
	for s in range(maxi(slot - COLS + 1, (now - int(ms * 1000.0)) / SLOT_US), slot + 1): # alle Spalten, die das Bild überdeckt
		var k = s % COLS
		_max[k] = maxf(_max[k], ms)
		_sum[k] += ms
		_n[k] += 1
		if spike:
			_red[k] = 1
	if spike:
		spikes.append([now, ms, split])
	while not spikes.is_empty() and now - int(spikes[0][0]) > int(SPAN_SEC * 1000000.0):
		spikes.pop_front()
	# üblich: gleitendes Mittel, ein Ausreißer zählt höchstens als doppelt; bleibt es langsam, ist das bald das Übliche
	_avg = ms if _avg <= 0.0 else lerpf(_avg, minf(ms, _avg * SPIKE_FACTOR), minf(1.0, ms / 1000.0 / AVG_SEC))
	if now - _hist_at > int(SPAN_SEC * 500000.0):
		_hist_at = now
		_hist.reverse()
		_hist_n.reverse()
		_hist[0].fill(0)
		_hist_n[0] = 0
	_hist[0][clampi(int(log(maxf(ms, HIST_MS) / HIST_MS) / log(HIST_STEP)), 0, HIST - 1)] += 1
	_hist_n[0] += 1
	if now - _drawn > int(REDRAW_SEC * 1000000.0):
		_drawn = now
		queue_redraw()

# So lang wie die Bilder, die langsamer als 99 % sind, mindestens dauern (ms)
func slow_ms() -> float:
	var left = (_hist_n[0] + _hist_n[1]) / 100
	for i in range(HIST - 1, -1, -1):
		left -= _hist[0][i] + _hist[1][i]
		if left < 0:
			return HIST_MS * pow(HIST_STEP, i + 0.5)
	return 0.0

func biggest() -> Array:
	var best: Array = []
	for s in spikes:
		if best.is_empty() or s[1] > best[1]:
			best = s
	return best

func summary(now: int) -> String:
	var slow = slow_ms()
	var out = "Bildzeit der letzten %d s  ·  1 %% langsamste ab %s ms (%d FPS)  ·  Ausreißer %d" % [int(SPAN_SEC), _ms(slow),
		roundi(1000.0 / maxf(0.001, slow)), spikes.size()]
	var b = biggest()
	if not b.is_empty():
		out += ", größter %s ms vor %d s" % [_ms(b[1]), (now - int(b[0])) / 1000000]
		var sp: PackedFloat32Array = b[2]
		if sp.size() == 4 and sp[0] > 0.0:
			out += " (Takt %s, Physik %s, Zeichnen %s, Rest %s)" % [_ms(sp[2]), _ms(sp[1]), _ms(sp[3]), _ms(maxf(0.0, sp[0] - sp[1] - sp[2] - sp[3]))]
	return out

# Obergrenze der Achse in ms
func top_ms() -> float:
	var want = maxf(slow_ms(), _avg) * 1.6
	for t in TOPS:
		if t >= want:
			return t
	return TOPS[-1]

func _draw() -> void:
	var w = size.x
	var h = size.y
	draw_rect(Rect2(0, 0, w, h), Color(0, 0, 0, 0.35))
	if _slot < 0:
		return
	var top = top_ms()
	var font = get_theme_default_font()
	var bars = PackedVector2Array()
	var cols = PackedColorArray()
	var avgs = PackedVector2Array()
	var cw = w / COLS
	for i in COLS:
		var k = (_slot + 1 + i) % COLS
		if _n[k] == 0:
			continue
		var x = (i + 0.5) * cw
		bars.append(Vector2(x, h))
		bars.append(Vector2(x, h - minf(1.0, _max[k] / top) * h))
		cols.append(COL_SPIKE if _red[k] == 1 else COL_MAX)
		if _red[k] == 0:
			avgs.append(Vector2(x, h))
			avgs.append(Vector2(x, h - minf(1.0, _sum[k] / _n[k] / top) * h))
	if not bars.is_empty():
		draw_multiline_colors(bars, cols, cw)
	if not avgs.is_empty():
		draw_multiline(avgs, COL_AVG, cw)
	var last_y = -100.0
	for fps in MARKS: # von oben (langsam) nach unten
		var y = h - 1000.0 / fps / top * h
		if y < 1.0 or y - last_y < 13.0 or y > h - 4.0:
			continue
		last_y = y
		draw_line(Vector2(0, y), Vector2(w, y), COL_LINE)
		_text(font, Vector2(3, y - 2 if y > 13.0 else y + 11.0), "%d FPS" % fps, HORIZONTAL_ALIGNMENT_LEFT, 60)
	_text(font, Vector2(w - 94, h - 4), "oben %s ms" % _ms(top), HORIZONTAL_ALIGNMENT_RIGHT, 90)
	# die größten Ausreißer mit ihrer Dauer, ohne Überdeckung
	var order = spikes.duplicate()
	order.sort_custom(func(a, b): return a[1] > b[1])
	var taken: Array = []
	for s in order.slice(0, LABELS):
		var x = (float(int(s[0]) / SLOT_US - _slot - 1 + COLS) + 0.5) * cw
		if x < 0.0 or taken.any(func(t): return absf(t - x) < 56.0):
			continue
		taken.append(x)
		_text(font, Vector2(clampf(x - 27.0, 0.0, w - 56.0), 11), "%s ms" % _ms(s[1]), HORIZONTAL_ALIGNMENT_CENTER, 56)

func _text(font: Font, pos: Vector2, text: String, align: int, width: float) -> void:
	draw_string_outline(font, pos, text, align, width, 11, 3, Color.BLACK)
	draw_string(font, pos, text, align, width, 11, COL_TEXT)

static func _ms(v: float) -> String:
	return (("%.1f" % v) if v < 100.0 else str(roundi(v))).replace(".", ",")
