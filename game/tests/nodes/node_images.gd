extends "../native_compare.gd"

# ====================================================
# Vergleichsbilder aus den Knoten-GFX (K4, 2026-12-23) - einmal vor dem Löschen der Knoten-Technik (K5, dann fällt dieser Ordner weg):
#   godot --path <Projekt> --resolution 640x400 [--rendering-method gl_compatibility] \
#         -s res://game/tests/nodes/node_images.gd -- [--ablegen] [--shots=<Ordner>] [--only=<Nr.>] [--ab=<Nr.>] [--bis=<Nr.>]
# Läuft wie native_compare.gd, baut aber je GFX die Knoten-GFX wie der Importer (gfx_parser.gd build_file_node + create_id_200.gd
# build_elements, Kopf mit Time_Manual) und vergleicht sie mit der nativen; --ablegen schreibt ihre Bilder nach reference/. Wo die Knoten mit
# Absicht nicht die Vorlage sind (own_why, Bänder 110 außerhalb der Grenzen), kommt stattdessen das native Bild hinein.
# ====================================================

const Builder = preload("res://addons/PWE-Manager/GFX/create_id_200.gd")
const TMP = "user://native_compare"


func _reference(_ctx: Dictionary) -> Dictionary:
	return {}

func _make_reference(ctx: Dictionary, bg: Image) -> Dictionary:
	var node = _build(ctx)
	if node == null:
		_check("%d %s: Knoten-GFX gebaut" % [ctx["idx"], ctx["path"]], false)
		return {}
	node.Time_Manual = true
	root.add_child(node)
	if ctx.has("place") and not node.transform.is_equal_approx(ctx["place"]):
		_check("%d %s: Knoten-GFX an derselben Stelle (%s / %s)" % [ctx["idx"], ctx["path"], str(node.transform), str(ctx["place"])], false)
	if ctx["what"] == "Modell":
		# Modell-Treiber erst eingehängt neu aufbauen wie eine geladene Knoten-Szene (frisch gebaut legt create_id_160.gd die
		# Materialien an, bevor der Treiber am Element hängt: Zeichenrang 0)
		_rebuild_models(node)
	var images = []
	var noise = []
	for t in ctx["times"]:
		node.Time_Ms = t
		node.tick(0.0)
		var a = await _shot()
		if bg != null:
			a = _changed(a, bg)
		images.append(a)
		if ctx["what"] == "Modell": # Eigenrauschen feiner Texturen ohne Mipmaps
			var aim = cam.transform
			cam.rotate_object_local(Vector3.UP, deg_to_rad(cam.fov) / root.size.y * NOISE_PX)
			var d = _diff(a, await _shot())
			cam.transform = aim
			noise.append([d[0], d[1]])
	node.visible = false
	await _frames(1) # erst danach löschen, sonst meldet der Vulkan-Renderer fehlende Materialien
	node.queue_free()
	await _frames(1)
	return {"from": "gerade", "why": "", "text": str(ctx["text"]).md5_text(), "noise": noise, "times": ctx["times"], "images": images}

func _keep_reference(ctx: Dictionary, ref: Dictionary, shown: Array, why: String) -> bool:
	if keep == "":
		return false
	if ref.is_empty() or why != "":
		_store(ctx, shown, "nativ", why, [])
	else:
		_store(ctx, ref["images"], "knoten", "", ref["noise"])
	return true

func _build(ctx: Dictionary) -> Node3D:
	var file = Sources.gfx_file(ctx["path"])
	if ctx["own_text"]: # geänderter Text (ohne Rauschen, Bahn, Endpunkte)
		DirAccess.make_dir_recursive_absolute(TMP)
		file = TMP.path_join("gfx_%02d.gfx" % ctx["idx"])
		var f = FileAccess.open(file, FileAccess.WRITE)
		f.store_string(ctx["text"])
		f.close()
	var node: Node3D = Parser.new().build_file_node(file, "Sub_GFX")
	if node != null:
		var b = Builder.new()
		b.build_elements(node)
		b.free()
	return node

func _rebuild_models(n: Node) -> void:
	if n.has_method("rebuild_model") and n.get("Model_Resource") != null:
		n.rebuild_model()
	for c in n.get_children():
		_rebuild_models(c)
