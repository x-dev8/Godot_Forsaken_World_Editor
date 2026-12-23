extends TextureRect

# ====================================================
# Marke am Ende der Füllung eines Fortschrittsbalkens (AUIProgress PosImage, RenderPosImage ohne PosBgImage; angelica_ui_builder.gd
# hängt sie an den Balken): die Mitte des Bilds (SetLocalCenterPos) sitzt waagrecht auf dem Ende der Füllung in halber Höhe,
# senkrecht in halber Breite; ReverseDirection von der anderen Seite. Füllbereich = Balken ohne FillMargin*. Das Bild behält
# seine Größe, auch wenn der Balken gestreckt wird.
# ====================================================

# gespeichert, damit sie in einem gepackten Dialog erhalten bleiben (aui_manager.gd _packs)
@export_storage var margin = Rect2() # FillMarginLeft / Top als position, FillMarginRight / Bottom als size
@export_storage var vertical = false
@export_storage var reverse = false


func _ready() -> void:
	var bar = get_parent() as Range
	if bar != null:
		bar.value_changed.connect(_place.unbind(1))
		bar.resized.connect(_place)
	_place()

func _place() -> void:
	var bar = get_parent() as Range
	if bar == null:
		return
	var span = bar.max_value - bar.min_value
	var f = clampf((bar.value - bar.min_value) / span, 0.0, 1.0) if span > 0.0 else 0.0
	var w = bar.size.x - margin.position.x - margin.size.x
	var h = bar.size.y - margin.position.y - margin.size.y
	var at: Vector2
	if vertical:
		var fill = floorf(h * f)
		at = Vector2(margin.position.x + w / 2.0, margin.position.y + (fill if reverse else h - fill))
	else:
		var fill = floorf(w * f)
		at = Vector2(margin.position.x + (w - fill if reverse else fill), margin.position.y + h / 2.0)
	position = (at - size / 2.0).floor()
