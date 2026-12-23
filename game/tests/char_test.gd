extends SceneTree

# ====================================================
# Test von Figurenauswahl und -erstellung (client/char_select.gd) gegen einen laufenden Server:
#   godot [--headless | --rendering-driver vulkan | --rendering-method gl_compatibility] --path <Projekt>
#         -s res://game/tests/char_test.gd -- --port=29000 [--language=Eng] [--shots=<Ordner>]
# Legt ein Konto an, meldet sich an und prüft: leere Liste, Erstellung Phase 1 (Elf, weiblich,
# Barde; Vorschau gebaut), Phase 2 (Gesicht, Haut, Haarfarbe; Kopf groß), Esc zurück, Phase 3
# (ungültiger Name, gültiger Name), Figur in der Liste mit Vorschau, Welt betreten (Startmap
# s10; ohne Import Meldung und zurück), Löschen mit Rückfrage, "Beenden"; Knochen-Maßstäbe der .ecm, Skins wie body.sdr
# (B9: Augen); Lage und Größe von GFX an Modellen (Video-Fahrplan V1 - V3: CoGfx am skalierten Knochen, Aktions-GFX mit
# Versatz und Drehung, Grundgröße der .gfx); Seelen-Kugel und Zielring (V5: Bahn der Kugel, MatchSurface der Ring-Decals).
# Mit --shots ein Bild je Schritt (nur mit Fenster).
# Ende: "FIGUREN-TEST OK" (Exit 0) oder "FIGUREN-TEST FEHLER" (Exit 1), nach 150 s Abbruch (Exit 2).
# ====================================================

const Settings = preload("../common/settings.gd")
const FwGfx = preload("res://addons/PWE-Manager/Runtime/fw_gfx.gd")
const Proto = preload("../common/protocol.gd")
const LoginScreen = preload("../client/login_screen.gd")
const PASSWORD = "geheim-123"

var shots = ""
var ls
var cs # char_select.gd
var checks = 0
var failures = 0


func _initialize() -> void:
	shots = str(Settings.user_args().get("shots", ""))
	var game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	create_timer(150.0).timeout.connect(func(): _end(2))
	_run.call_deferred(game)

func _run(game: Node) -> void:
	await _frames(5)
	ls = game.get_node_or_null("Login")
	if ls == null or ls.chars == null:
		_check("Login mit Figurenauswahl", false)
		_end(1)
		return
	cs = ls.chars
	var acc = "Ct_%05d" % (randi() % 100000)
	var r = await ls.session.register(acc, PASSWORD)
	_check("Konto %s anlegen" % acc, r["code"] == Proto.Code.OK)
	ls.dlg_login.set_text("DEFAULT_Txt_Account", acc)
	ls.dlg_login.set_text("Txt_PassWord", PASSWORD)
	ls._on_login_command("Btn_Login")
	await _until(func(): return ls.state == LoginScreen.State.SELECT_CHAR and cs.dlg_list.visible)
	_check("Figurenauswahl offen", cs.dlg_list.visible and cs.dlg_line.visible and cs.dlg_enter.visible)
	_check("Liste leer, Erstellen möglich", cs.chars.is_empty() and not cs.dlg_list.is_shown("Rdo_Char1")
		and not cs.dlg_list.item("Btn_Create").disabled)
	_check("Startvorlagen bekannt (%d)" % cs.classes.size(), cs.classes.size() >= 20)
	await _shot("1_list_empty")

	# Phase 1
	cs._on_list_command("Btn_Create")
	await _frames(3)
	_check("Phase 1 offen", cs.phase == 1 and cs.dlg_create1.visible and cs.dlg_control.visible)
	cs._on_create1_command("Rdo_Race2")
	cs._on_create1_command("Rdo_Female")
	cs._on_create1_command("Rdo_2_8")
	await _frames(3)
	_check("Elf, weiblich, Barde", cs.race == 2 and cs.gender == 1 and cs.cls == 8)
	_check("nur Elfen-Klassen sichtbar", cs.dlg_create1.is_shown("Rdo_2_8") and not cs.dlg_create1.is_shown("Rdo_1_1"))
	_check("Beschreibung rechts (Win_CreateProfDesc)", cs.dlg_desc.visible and cs.dlg_desc.get_text("Txt_Desc").contains(cs.class_name_of(8)))
	_check("Vorschau gebaut", cs.preview.model != null and cs.preview.model.root != null and cs.preview.model.race == 2)
	cs._on_create1_command("Rdo_Race4")
	await _frames(2)
	_check("Steinmensch: nur männlich", cs.gender == 0 and not cs.dlg_create1.is_shown("Rdo_Female"))
	cs._on_create1_command("Rdo_Race2")
	cs._on_create1_command("Rdo_Female")
	cs._on_create1_command("Rdo_2_8")
	await _frames(3)
	await _shot("2_phase1")

	# Phase 2
	cs._on_control_command("Btn_Next")
	await _frames(3)
	_check("Phase 2 offen, Kopf groß", cs.phase == 2 and cs.dlg_create2.visible and cs.preview.close_up)
	cs._on_create2_command("Btn_FaceR")
	cs._on_create2_command("Btn_FaceColorR")
	cs._on_create2_command("Btn_FaceColorR")
	cs._on_create2_command("Rdo_C16")
	await _frames(3)
	_check("Gesicht 1, Haut 2, Haarfarbe Vorgabe 16", cs.look["face"] == 1 and cs.look["skin"] == 2
		and cs.look["hair_color"] == 0x43B8FF)
	_check("Skins wie body.sdr (Augen deckend, Hautfarbe als Maske): %s" % _body_skins_text(cs.preview.model), _body_skins_ok(cs.preview.model))
	_check("Skins mit Licht wie Fixed Function und Zusatz-Leuchten 0,22 (Licht-Fahrplan L1): %s" % _ff_skins_text(cs.preview.model), _ff_skins_text(cs.preview.model).begins_with("alle"))
	await _shot("3_phase2")
	await _key(KEY_ESCAPE)
	_check("Esc -> Phase 1", cs.phase == 1)
	cs._on_control_command("Btn_Next")
	cs._on_control_command("Btn_Next")
	cs._on_control_command("Btn_Return")
	cs._on_control_command("Btn_Next")
	await _frames(3)
	_check("Zurück / Weiter -> Phase 3, Aussehen behalten", cs.phase == 3 and cs.dlg_create3.visible and cs.look["face"] == 1)
	_check("Phase 3: Erstellen statt Weiter", cs.dlg_control.is_shown("Btn_Confirm") and not cs.dlg_control.is_shown("Btn_Next"))

	# Phase 3: Name
	cs.dlg_create3.set_text("DEFAULT_CharName", "x")
	cs._on_control_command("Btn_Confirm")
	await _message_shown()
	_check("ungültiger Name gemeldet", _message() == Proto.text(Proto.Code.CHAR_NAME_INVALID, ls.language))
	_close_message()
	var hero = "Liedel%03d" % (randi() % 1000)
	cs.dlg_create3.set_text("DEFAULT_CharName", hero)
	await _shot("4_phase3")
	cs._on_control_command("Btn_Confirm")
	await _until(func(): return cs.phase == 0 and not cs.chars.is_empty())
	_check("Figur %s angelegt und gewählt" % hero, cs.chars.size() == 1 and cs.chars[0]["name"] == hero and cs.selected == 0)
	_check("Liste zeigt Name und Klasse", cs.dlg_list.get_text("Txt_Name1") == hero
		and cs.dlg_list.get_text("Txt_Desc1").begins_with(cs.class_name_of(8)))
	_check("Vorschau der Figur", cs.preview.model.root != null and cs.preview.model.appearance.get("hair_color") == 0x43B8FF)
	# Klassen-Symbol: Bild Klasse - 1 wie FixFrame(Profession - 1) im Original (B8: Assassine zeigte den Schützen)
	var prof = cs.dlg_list.item("Img_Prof1") as TextureRect
	var frame = int(prof.texture.region.position.y / prof.texture.region.size.y) if prof != null and prof.texture is AtlasTexture else -1
	_check("Klassen-Symbol der Figur: Bild %d für Klasse %d" % [frame, int(cs.chars[0]["class"])], frame == int(cs.chars[0]["class"]) - 1)
	await _frames(5)
	await _shot("5_list")

	# Welt betreten, löschen, beenden
	# Startmap des Elfen ist s10; im Testprojekt nicht importiert -> Meldung, zurück zur Auswahl
	cs._on_enter_command("Btn_EnterWorld")
	await _until(func(): return ls.aui.has_message_box(), 30.0)
	_check("Welt betreten: Startmap s10 (nicht importiert gemeldet)", _message().contains("s10"))
	_close_message()
	await _until(func(): return ls.state == LoginScreen.State.SELECT_CHAR and cs.dlg_list.visible and not cs._busy)
	_check("zurück in der Figurenauswahl", cs.dlg_list.visible and cs.chars.size() == 1)
	cs._select(0)
	await _frames(2)
	cs._on_list_command("Btn_Delete")
	await _message_shown()
	_check("Löschen fragt nach (stf 206)", _message() == ls.aui.text(206).replace("\r", "\n"))
	_top_message().send("IDYES")
	await _until(func(): return cs.chars.is_empty() and not cs._busy)
	_check("Figur gelöscht", cs.chars.is_empty() and not cs.dlg_list.is_shown("Rdo_Char1"))
	cs.dlg_line.item("Btn_CharReturn").pressed.emit()
	await _until(func(): return ls.state == LoginScreen.State.LOGIN and not ls._busy)
	_check("Beenden -> Login", ls.state == LoginScreen.State.LOGIN and ls.dlg_login.visible and not cs.dlg_list.visible)
	await _bone_scales()
	await _gfx_placement()
	await _soul_orbs()
	_end(0 if failures == 0 else 1)

# Knochen-Maßstäbe der .ecm (Bug-Fahrplan B9, angelica_model_builder.gd): Faktor in der Ruhelage, bleibt beim Abspielen einer
# Aktion, die Aktionen selbst ohne ihn (der Import teilt sie je .smd zwischen .ecm mit verschiedenen Faktoren: der Wilde Eber
# 0,3 bekam so die Spur 2,0 einer anderen Variante), Füße am Boden
func _bone_scales() -> void:
	var imp = load("res://addons/PWE-Manager/ECM/ecm_importer.gd").new(str(ls.settings.value("data_root")))
	imp.runtime = true
	var cases = [["resources/models/npcs/怪物/boss/库尔坎/库尔坎.ecm", {0: 2.5, 1: 1.3}],
		["resources/models/场景动画模型/黄金白银青铜问号/白银问号.ecm", {0: 0.03}],
		["resources/models/npcs/怪物/动物/石化牛/巨石牛.ecm", {}]] # NewScale 1 mit Zeile im alten Format: ohne Maßstab
	for c in cases: # vor dem Bauen auflösen: build_ecm setzt files.root auf den Spielordner des Modells
		c.append(imp.files.resolve(c[0]))
	for c in cases:
		var path: String = c[2]
		var res = imp.build_ecm(path) if path != "" else {"error": "fehlt"}
		if res.has("error"):
			_check("Knochen-Maßstab %s: %s" % [c[0].get_file(), res["error"]], false)
			continue
		var root: Node3D = res["root"]
		var sk: Skeleton3D = root.get_node("Skeleton3D")
		var want: Dictionary = c[1]
		var got: Dictionary = root.get_meta("bone_scale", {})
		var low = INF
		for i in sk.get_bone_count():
			var bn = sk.get_bone_name(i)
			if not (bn.begins_with("HH_") or bn.begins_with("CC_") or bn == "Skeleton_Root"):
				low = minf(low, sk.get_bone_global_rest(i).origin.y + sk.position.y)
		var w0 = float(want.get(0, 1.0))
		var in_tracks = false # ein Faktor der .ecm in den (geteilten) Aktionen
		var ap: AnimationPlayer = root.get_node("AnimationPlayer")
		for an in ap.get_animation_list():
			var a: Animation = ap.get_animation(an)
			for ti in a.get_track_count():
				if a.track_get_type(ti) == Animation.TYPE_SCALE_3D:
					var v: Vector3 = a.track_get_key_value(ti, 0)
					in_tracks = in_tracks or not (v.abs().is_equal_approx(Vector3.ONE))
		get_root().add_child(root)
		var names = ap.get_animation_list()
		if not names.is_empty():
			ap.play(names[0])
		await _frames(3)
		var played = sk.get_bone_pose_scale(0)
		var same = got.size() == want.size() and want.keys().all(func(k): return is_equal_approx(float(got.get(k, 0.0)), float(want[k])))
		_check("Knochen-Maßstab %s: %s (erwartet %s), Knochen 0 Ruhe %s / beim Abspielen %s, Faktor in den Aktionen %s, tiefster Knochen %.3f, Höhe x%.3f" % [
			c[0].get_file(), str(got), str(want), str(sk.get_bone_rest(0).basis.get_scale().snappedf(0.001)), str(played.snappedf(0.001)),
			str(in_tracks), low, float(root.get_meta("bone_scale_height", 1.0))], same
			and sk.get_bone_rest(0).basis.get_scale().is_equal_approx(Vector3.ONE * w0) and played.abs().is_equal_approx(Vector3.ONE * w0)
			and not in_tracks and low > -0.15 and low < 0.2)
		root.queue_free()


# Lage und Größe von GFX an Modellen (Video-Fahrplan V1 - V3):
#   V3 CoGfx am skalierten Knochen: der Wilde Eber (和谐野猪.ecm, Knochen 0 Maßstab 0,3) trägt 眼光红烟.gfx am HH_Head mit
#      Versatz (0,89; -0,43; ±0,35) - der Versatz wird mit dem Haken skaliert (0,3 x 1,05 m = 0,32 m vom Kopf: die Augen), die
#      GFX behält ihre Größe
#   V1 Aktions-GFX ohne Haken (Ermorden, 刺击修改_闪光子效果缩放.gfx): am Modell mit HookOffset (0; 0,98; 1,14) und der
#      Drehung der .ecm, GfxScale 0,8
#   V2 Grundgröße der .gfx (DedaultScale, 冰球飞行.gfx 0,7) bleibt bei Aktions- und Treffer-GFX erhalten
func _gfx_placement() -> void:
	var data_root = str(ls.settings.value("data_root"))
	var fx = load("res://game/client/attack_fx.gd").new()
	get_root().add_child(fx)
	var err = fx.setup(data_root)
	if err != "":
		_check("GFX-Lage: " + err, false)
		fx.queue_free()
		return
	var imp = fx.importer
	var boar_path = imp.files.resolve("resources/models/npcs/怪物/精英/卡吕冬野猪/和谐野猪.ecm")
	var res = imp.build_ecm(boar_path) if boar_path != "" else {"error": "fehlt"}
	if res.has("error"):
		_check("GFX-Lage: Wilder Eber %s" % res["error"], false)
		fx.queue_free()
		return
	var root: Node3D = res["root"]
	var fig = Node3D.new()
	get_root().add_child(fig)
	fig.add_child(root)
	var ecm = imp.read_ecm(boar_path)
	var n = load("res://addons/PWE-Manager/ECM/gfx_refresh.gd").add_cogfx(imp, root, ecm)
	await _frames(2)
	var sk: Skeleton3D = root.get_node("Skeleton3D")
	var head = sk.global_transform * sk.get_bone_global_pose(sk.find_bone("HH_Head")).origin
	var eyes = []
	for att in root.find_children("CoGfx_*", "BoneAttachment3D", true, false):
		for c in att.get_children():
			if c is Node3D:
				eyes.append([(c as Node3D).global_position.distance_to(head), (c as Node3D).global_basis.get_scale().x])
	_check("V3 Augen des Wilden Ebers: %d CoGfx, Abstand zum Kopf-Haken / Größe %s (erwartet je ~0,32 m / 1,0)" % [n,
		str(eyes.map(func(e): return [snappedf(e[0], 0.01), snappedf(e[1], 0.01)]))], eyes.size() == 2
		and eyes.all(func(e): return e[0] > 0.25 and e[0] < 0.38 and absf(e[1] - 1.0) < 0.02))
	# V1 / V2: Aktions-GFX am Modell (Figur gedreht, um 10 m versetzt)
	fig.position = Vector3(10, 0, 0)
	fig.rotation.y = 0.5
	var ev = {"type": 100, "files": ["人物\\技能\\刺客\\刺击修改_闪光子效果缩放.gfx"], "hook": "", "HookOffset": "0.000000, 0.980000, 1.144272",
		"HookYaw": "0.898845", "HookPitch": "0.000000", "HookRot": "-0.349066", "BindParent": "1", "GfxScale": "0.800000"}
	var last = func() -> Variant: # Lage des zuletzt gespielten Aktions-GFX der Figur (Griff des Effekt-Managers), null = keins
		fx.fx.advance(0.0)
		var l: Array = fx._event_nodes.get(fig.get_instance_id(), [])
		return fx.placement(l.back()) if not l.is_empty() and fx.attached(l.back()) else null
	fx._event(ev, fig, root, 2.0)
	var g = last.call()
	var want = fig.global_transform * Transform3D(Basis(Quaternion(Vector3.BACK, -0.349066) * Quaternion(Vector3.UP, 0.898845)),
		Vector3(0, 0.98, 1.144272))
	var ok1 = g != null and g.origin.distance_to(want.origin) < 0.01 and g.basis.orthonormalized().z.dot(
		want.basis.z.normalized()) > 0.999 and absf(g.basis.get_scale().x - 0.8) < 0.01
	_check("V1 Ermorden-GFX ohne Haken am Modell: Höhe %.2f, vor der Figur %.2f m, Richtung %s, Größe %.2f (erwartet 0,98 / 1,14 / gedreht / 0,8)" % [
		g.origin.y if g != null else -1.0, Vector2(g.origin.x - 10.0, g.origin.z).length() if g != null else -1.0,
		str(g.basis.orthonormalized().z.snappedf(0.01)) if g != null else "-", g.basis.get_scale().x if g != null else -1.0], ok1)
	var ice = "人物\\飞行\\冰球飞行.gfx"
	var ev2 = {"type": 100, "files": [ice], "hook": "HH_Head", "HookOffset": "0.0, 0.0, 0.0", "BindParent": "1", "GfxScale": "1.000000"}
	fx._event(ev2, fig, root, 2.0)
	var on_hook = last.call()
	var at_head = on_hook != null and on_hook.origin.distance_to(sk.global_transform * sk.get_bone_global_pose(sk.find_bone("HH_Head")).origin) < 0.01
	fx._hit({"hit": {"gfx": ice.replace("\\", "/"), "scale": 2.0, "pos": {}}}, fig, fig, fig.get_instance_id(), Callable())
	fx.fx.advance(0.0)
	var hit = fx.placement(fx.last_hit_native) if fx.attached(fx.last_hit_native) else null
	_check("V2 Grundgröße 0,7 (冰球飞行.gfx): am Haken (Knochen 0,3; Ort %s) %.2f, Treffer mit Maßstab 2 %.2f (erwartet 0,70 / 1,40)" % [at_head,
		on_hook.basis.get_scale().x if on_hook != null else -1.0, hit.basis.get_scale().x if hit != null else -1.0],
		at_head and absf(on_hook.basis.get_scale().x - 0.7) < 0.01 and hit != null and absf(hit.basis.get_scale().x - 1.4) < 0.01)
	fig.queue_free()
	fx.queue_free()
	await _frames(2)

# Video-Fahrplan V5: eine grüne Seelen-Kugel (soul_fx.gd, CECPlayer::_TickEnergyGFX) vom Todesort 6 m neben der Figur, Monster
# 1 m groß, soul_delay 2 s - nach knapp 1 s schwebt sie ~1 m über dem Todesort (höchstens size / 8 daneben), nach 2 s ist sie
# an der Figur (1 m über den Füßen) und verschwindet; der Wirbel 魂吸收 kommt an die Figur. Ring-Decals der Zielringe mit
# MatchSurface (liegen auf dem Boden, gfx_universal_decal.gd SURFACE)
func _soul_orbs() -> void:
	var fx = load("res://game/client/attack_fx.gd").new()
	get_root().add_child(fx)
	var err = fx.setup(str(ls.settings.value("data_root")))
	if err != "":
		_check("Seelen-Kugel: " + err, false)
		fx.queue_free()
		return
	var souls = load("res://game/client/soul_fx.gd").new()
	souls.attack_fx = fx
	get_root().add_child(souls)
	souls.set_process(false) # Takt von Hand
	var fig = Node3D.new()
	get_root().add_child(fig)
	var from = Vector3(6, 0, 0)
	var n = souls.add(fig, from, [1, 0], 1.0, 2.0)
	var hover = Vector3.INF
	var arrive = -1.0
	var last = Vector3.INF
	var t = 0.0
	while t < 2.5 and souls.active() > 0:
		souls._process(0.05)
		t += 0.05
		if souls.active() > 0:
			last = souls._orbs[0]["pos"]
		if absf(t - 0.95) < 0.01 and souls.active() > 0:
			hover = last
		if souls.active() == 0 and arrive < 0.0:
			arrive = t
	var near = Vector2(hover.x - from.x, hover.z - from.z).length()
	_check("V5 Seelen-Kugel: %d gestartet, nach 0,95 s %.2f m hoch / %.2f m neben dem Todesort, zuletzt %.2f m von der Figur, weg nach %.2f s, angekommen %d" % [
		n, hover.y, near, last.distance_to(Vector3.UP), arrive, souls.absorbed], n == 1 and absf(hover.y - 1.0) < 0.08 and near <= 0.14
		and last.distance_to(Vector3.UP) < 0.01 and arrive > 1.95 and arrive < 2.2 and souls.absorbed == 1)
	# MatchSurface: die Decals liegen in der Ebene der GFX (alle vier Ecken gleich hoch), auch die zur Kamera gedrehten 101
	var flat = []
	var flat_ok = true
	for i in 6:
		var c = FwGfx.compile_path("程序联入/目标被选中%s.gfx" % ("" if i == 0 else str(i)))
		var pl: Node3D = FwGfx.spawn(c["data"]) if c["ok"] else null
		if pl == null:
			flat.append("fehlt")
			flat_ok = false
			continue
		pl.playing = false
		fx.add_child(pl)
		var on = 0
		var all = 0
		for e in pl.element_count():
			if not int(pl.element_info(e).get("kind", 0)) in [100, 101, 102]:
				continue
			for f in [0.1, 0.5, 0.9]:
				pl.time_ms = pl.length_ms() * f
				pl.update_now()
				var corners: PackedVector3Array = pl.element_corners(e)
				if corners.is_empty():
					continue
				all += 1
				var span = 0.0
				for k in corners:
					span = maxf(span, absf(k.y - corners[0].y))
				on += int(span < 0.0001 and corners[0].distance_to(corners[2]) > 0.01)
		flat.append("%d/%d" % [on, all])
		flat_ok = flat_ok and on > 0 and on == all
		pl.free()
	_check("V5 Zielringe 目标被选中0 - 5: Decals mit MatchSurface flach auf dem Boden (Zeitpunkte) %s" % str(flat), flat_ok)
	fig.queue_free()
	souls.queue_free()
	fx.queue_free()
	await _frames(2)

# Augen (Bug-Liste B9): das Original zeichnet die erste Textur aller Skins einer Spielerfigur außer den Haaren wie body.sdr -
# deckend, das Alpha der Textur ist die Maske der Hautfarbe (angelica_body.gdshaderinc). Als Alpha-Test fehlten die Augäpfel
# (die liegen im Kopfbild in einem Feld mit Alpha 0). Je Platz: Flächen mit body.sdr und Hautfarbe, Flächen mit Alpha-Test
# (am Kopf die Wimpern), an den Haaren kein body.sdr. Erwartet: jede Fläche mit der ersten Textur des Skins (tint_surfaces) hat
# body.sdr - manche Skins führen sie nur, ohne ein Netz damit (Schuhe der Elfin: Fuß-Bild, nur der Schuh wird gezeichnet).
func _body_skins(p) -> Dictionary:
	var want = Color.WHITE
	var sc: Array = p.data.get("skin_colors", {}).get(str(p.race), [])
	var si = int(p.appearance.get("skin", 0))
	if si >= 0 and si < sc.size():
		want = Color8(int(sc[si][0]), int(sc[si][1]), int(sc[si][2]))
	var ok = not p._meshes.is_empty()
	var parts = []
	for slot in p._meshes:
		var mi: MeshInstance3D = p._meshes[slot]
		var body = 0
		var scissor = 0
		var colored = true
		for s in mi.mesh.get_surface_count():
			var m = mi.get_active_material(s)
			if m is ShaderMaterial and m.get_meta("body_shader", false):
				body += 1
				colored = colored and (m.get_shader_parameter("skin_color") as Color).is_equal_approx(want)
			elif m is ShaderMaterial and m.shader != null and m.shader.resource_path.contains("_scissor"):
				scissor += 1 # Skin mit Alpha-Test (angelica_skin_scissor*.gdshader, Licht-Fahrplan L1)
		var first = p.tint_surfaces(mi, p._builder, p._ski_cache.get(p.importer.find_game_file(p._paths[slot]), {})).size()
		parts.append("%s %d body (erste Textur %d) / %d Alpha-Test" % [slot, body, first, scissor])
		if slot == "hair":
			ok = ok and body == 0
		else:
			ok = ok and body == first and colored
		if slot == "head":
			ok = ok and body > 0 and scissor > 0
	return {"ok": ok, "text": ", ".join(parts) + ", Haut " + want.to_html(false)}

# Alle Flächen der Figur mit Figuren-Shader (Meta ff_light) und dem Zusatz-Leuchten der Spieler -> "alle n ..." oder Fehlliste
func _ff_skins_text(p) -> String:
	if p == null or p._meshes.is_empty():
		return "keine Figur"
	var n = 0
	var bad = []
	for slot in p._meshes:
		var mi: MeshInstance3D = p._meshes[slot]
		for s in mi.mesh.get_surface_count():
			var m = mi.get_active_material(s)
			n += 1
			if not (m is ShaderMaterial and m.has_meta("ff_light") and float(m.get_meta("ff_light")) > 0.2199):
				bad.append("%s/%d %s" % [slot, s, m.get_class() if m != null else "ohne"])
	return "alle %d Flächen" % n if bad.is_empty() else ", ".join(bad)

func _body_skins_ok(p) -> bool:
	return p != null and _body_skins(p)["ok"]

func _body_skins_text(p) -> String:
	return "keine Figur" if p == null else str(_body_skins(p)["text"])


# ====================================================
# HILFEN
# ====================================================
func _key(code: Key) -> void:
	for pressed in [true, false]:
		var ev = InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		root.push_input(ev)
	await _frames(3)

func _message_shown() -> void:
	await _until(func(): return ls.aui.has_message_box())

func _top_message():
	return ls.aui._top.get_child(ls.aui._top.get_child_count() - 1)

func _message() -> String:
	return _top_message().get_text("Txt_Message") if ls.aui.has_message_box() else ""

func _close_message() -> void:
	if ls.aui.has_message_box():
		_top_message().send("IDOK")

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _until(cond: Callable, seconds: float = 10.0) -> void:
	var end = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not cond.call() and Time.get_ticks_msec() < end:
		await process_frame
	await _frames(2)

func _shot(shot_name: String) -> void:
	await _frames(2)
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(shots)
	root.get_texture().get_image().save_png(shots.path_join(shot_name + ".png"))

func _check(what: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("FIGUREN-TEST: ", "ok      " if ok else "FEHLER  ", what)

func _end(code: int) -> void:
	if ls != null and ls.session != null:
		ls.session.close()
	if code == 2:
		print("FIGUREN-TEST FEHLER: Zeitlimit (%d Prüfungen bis dahin)" % checks)
	elif failures == 0:
		print("FIGUREN-TEST OK (%d Prüfungen)" % checks)
	else:
		print("FIGUREN-TEST FEHLER: %d von %d Prüfungen" % [failures, checks])
	quit(code)
