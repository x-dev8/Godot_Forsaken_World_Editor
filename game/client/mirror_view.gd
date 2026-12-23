extends RefCounted

# ====================================================
# Seitenrichtige Ansicht (Wunsch des Spielers 01.12., local_player.gd MIRROR_VIEW) ohne gespiegelte Kamera.
# Bis 02.12. war die Kamera auf ihrer X-Achse gespiegelt (Skalierung -1). Damit rechnet Godot die Schatten der Sonne falsch
# (gemessen in einer leeren Szene, Vulkan und GL, alle Schattenmodi: gut 60 % der Schattenflächen fehlten, im Spiel sprangen
# die Schatten je nach Blickrichtung - "Flackern", "mal laden die Schatten, mal nicht"). Jetzt zeichnet eine normale Kamera,
# und ein Bildschirm-Schritt unter der Oberfläche spiegelt das fertige 3D-Bild waagrecht (layer()). Das Bild ist dasselbe;
# anders sind nur Dinge, die nach der Kamera-Achse ausgerichtet sind:
#   - Godots Billboards (Namen Label3D, schwebende Zahlen): ohne Billboard-Modus, gespiegelt, jedes Bild zur Kamera gedreht
#     (setup_label, face_labels); Sprite3D-Billboards (Quest-Symbol): flip_h
#   - Mausstrahl: X des Bildschirmpunkts gespiegelt (render_point)
#   - 3D-Ton: Hörer gespiegelt an der Kamera (listener), sonst wären links und rechts vertauscht
# Effekt-Billboards richten sich nach der Kameraposition, nicht ihrer Achse: unverändert.
# ====================================================

const ON = true # wie local_player.gd MIRROR_VIEW
const GROUP = &"spiegel_schrift"
const LAYER = -2 # unter der Oberfläche (Steuerelemente im Standard-Canvas 0 und darüber)
const OVERLAY_LAYER = -1 # Bildschirm-Anzeigen über dem 3D-Bild, unter der Oberfläche (bubble_text.gd: Zahlen, Kopfbalken)
const SHADER = """shader_type canvas_item;
// Waagrecht gespiegeltes 3D-Bild (mirror_view.gd)
uniform sampler2D screen : hint_screen_texture, filter_nearest;
void fragment() {
	COLOR = vec4(texture(screen, vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y)).rgb, 1.0);
}
"""
const MIRROR = Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))

static var _shader: Shader = null


# Bildschirm-Schritt, der das 3D-Bild spiegelt (in den Baum der Welt hängen; ohne ON null)
static func layer() -> CanvasLayer:
	if not ON:
		return null
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var cl = CanvasLayer.new()
	cl.name = "Spiegelung"
	cl.layer = LAYER
	var rect = ColorRect.new()
	rect.name = "Bild"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat = ShaderMaterial.new()
	mat.shader = _shader
	rect.material = mat
	cl.add_child(rect)
	return cl

# Bildschirmpunkt (Maus) -> Punkt im gezeichneten 3D-Bild (für project_ray_*)
static func render_point(vp: Viewport, p: Vector2) -> Vector2:
	if not ON or vp == null:
		return p
	return Vector2(vp.get_visible_rect().size.x - p.x, p.y)

# 3D-Hörer an der Kamera, gespiegelt (Ton links / rechts wie das Bild)
static func listener(cam: Camera3D) -> AudioListener3D:
	if not ON or cam == null:
		return null
	var l = AudioListener3D.new()
	l.name = "Hoerer"
	l.basis = MIRROR
	cam.add_child(l)
	l.make_current()
	return l

# Schrift über Figuren (Label3D) lesbar trotz gespiegeltem Bild: ohne Billboard, jedes Bild gespiegelt zur Kamera (face_labels)
static func setup_label(l: Label3D) -> void:
	if not ON:
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		return
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.add_to_group(GROUP)

# Sprite3D-Billboard (Quest-Symbol): Bild waagrecht spiegeln
static func setup_sprite(s: Sprite3D) -> void:
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.flip_h = ON

# Jedes Bild: alle Schriften der Gruppe zur Kamera drehen (wie ein Billboard, gespiegelt)
static func face_labels(tree: SceneTree, cam: Camera3D) -> void:
	if not ON or cam == null or tree == null:
		return
	var b = cam.global_basis.orthonormalized() * MIRROR
	for n in tree.get_nodes_in_group(GROUP):
		if n is Node3D and n.is_visible_in_tree():
			n.global_basis = b
