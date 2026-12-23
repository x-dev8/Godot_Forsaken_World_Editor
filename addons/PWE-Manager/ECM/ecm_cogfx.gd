@tool
extends RefCounted

# ====================================================
# CoGfx der .ecm: GFX, die dauerhaft am Modell hängen (CECModel::ShowCoGfx / TickCoGfx), z.B.
# die Blitze am Bastler. Seit K1 (2026-12-23, Docs/GFX-Player-Skizze.txt) schreibt der Import je CoGfx nur einen Platzhalter
# (Runtime/fw_gfx_slot.gd: ein Knoten mit dem Pfad der GFX, spielt sie über die native Laufzeit - im Spiel und im Editor);
# vorher stand hier die ganze GFX als Knoten mit eigenen Materialien in jeder Modell-Szene.
#   Lage   SetParentTM(matTran * Hook.GetAbsoluteTM()):
#          Hook (HookName, ohne Groß/Klein wie A3DSkeleton::GetHook) -> BoneAttachment3D
#          "CoGfx_<Hook>" am Hook-Bone des Skeletts; ohne oder unbekannter Hook -> am Modell.
#          matTran = FX_BASE_INFO::BuildTranMat: Drehung A3DQUATERNION(HookPitch, HookYaw, HookRot)
#          (EulerAngleToQuad = Rot um Z * Yaw um Y * Pitch um X), Position HookOffset
#   Scale  GfxScale * DedaultScale der GFX (ecm_importer.gd gfx_slot), Tempo GfxSpeed (speed), Alpha GfxAlpha (alpha)
#   GfxParam  Blitz-Endpunkte an Hooks (InnerUpdateCoGfxParam, ID_PARAM_LTN_POS1/2): skeleton / links des Platzhalters,
#          er setzt sie jedes Bild
# Noch nicht umgesetzt: GfxDelayTime (verzögertes Folgen), GfxRotWithModel = 0 ohne Hook,
# UseModelAlpha.
# ====================================================

const Parser = preload("../GFX/gfx_parser.gd")
const EVENT_TYPE_GFX = 100
const ATTACH_PREFIX = "CoGfx_"
# GfxParam-ID -> Endpunkt des Blitzes (set_lightning_end): 0 = Anfang (StartPos), 1 = Ende (EndPos)
const LTN_ENDS = {200: 0, 201: 1}
const LTN_ELEMENT_ID = "150" # A3DGFXLightning

var importer # ecm_importer.gd: findet die GFX, sammelt die Hinweise


func _init(p_importer) -> void:
	importer = p_importer

func _warn(msg: String) -> void:
	importer.warn(msg)

# cogfx: Einträge aus read_ecm() ({"type", "files", "params", "HookName", ...}).
# Hängt die Platzhalter unter root (Owner) bzw. die Hooks von sk, liefert die Anzahl.
func build(root: Node3D, sk: Skeleton3D, hook_bones: Dictionary, cogfx: Array) -> int:
	var count = 0
	for info in cogfx:
		if int(info["type"]) != EVENT_TYPE_GFX or info["files"].is_empty():
			continue
		var node: Node3D = importer.gfx_slot(info["files"][0])
		if node == null:
			continue # meldet der Importer
		var label = str(node.gfx_path).get_file()
		node.transform = tran_matrix(info, node.scale.x * _float(info, "GfxScale", 1.0))
		node.speed = _float(info, "GfxSpeed", 1.0)
		node.alpha = _float(info, "GfxAlpha", 1.0)
		var parent = _parent(info, root, sk, hook_bones)
		if parent is BoneAttachment3D:
			# Knochen-Maßstab der .ecm (B9): der Hook folgt dem vergrößerten Knochen, die GFX behält ihre Größe (im Spiel nur
			# der Maßstab des Modells, SetGfxScale). Der Versatz HookOffset gilt im Raum des Hooks und wird mit ihm skaliert
			# (matTran * Hook.GetAbsoluteTM) - nur Drehung / Größe entskalieren (Video-Fahrplan V3: die Augen des Wildschweins,
			# Knochen 0,3, lagen sonst 1 m vor dem Kopf am Boden)
			var k = bone_scale_at(root, sk, sk.find_bone((parent as BoneAttachment3D).bone_name))
			if not is_equal_approx(k, 1.0):
				node.transform = Transform3D(Basis.from_scale(Vector3.ONE / k) * node.transform.basis, node.transform.origin)
		parent.add_child(node, true)
		node.owner = root
		count += 1
		_link_params(info.get("params", []), node, sk, hook_bones, label)
		if int(_float(info, "GfxDelayTime", 0.0)) != 0:
			_warn("CoGfx " + label + ": GfxDelayTime (verzögertes Folgen) noch nicht umgesetzt")
	return count

# matTran mit Scale der GFX (Angelica: v * Scale * matTran * Hook)
static func tran_matrix(info: Dictionary, scale: float) -> Transform3D:
	var q = Quaternion(Vector3.BACK, _float(info, "HookRot", 0.0)) \
		* Quaternion(Vector3.UP, _float(info, "HookYaw", 0.0)) \
		* Quaternion(Vector3.RIGHT, _float(info, "HookPitch", 0.0))
	var o = str(info.get("HookOffset", "")).split(",")
	var offset = Vector3(o[0].to_float(), o[1].to_float(), o[2].to_float()) if o.size() >= 3 else Vector3.ZERO
	return Transform3D(Basis(q).scaled(Vector3.ONE * scale), offset)

# Produkt der Ganz-Faktoren (Meta bone_scale, angelica_model_builder.gd) des Knochens bone und seiner Eltern
static func bone_scale_at(root: Node3D, sk: Skeleton3D, bone: int) -> float:
	var scales: Dictionary = root.get_meta("bone_scale", {})
	var k = 1.0
	while bone >= 0 and not scales.is_empty():
		k *= float(scales.get(bone, 1.0))
		bone = sk.get_bone_parent(bone)
	return k

# GetGfxBindHookTransMat: Hook des Skeletts, sonst das Modell selbst
func _parent(info: Dictionary, root: Node3D, sk: Skeleton3D, hook_bones: Dictionary) -> Node3D:
	var hook = str(info.get("HookName", "")).strip_edges()
	if hook == "":
		if str(info.get("GfxRotWithModel", "1")).strip_edges() == "0":
			_warn("CoGfx ohne Hook mit GfxRotWithModel 0: dreht hier mit dem Modell")
		return root
	if not hook_bones.has(hook.to_lower()):
		_warn("CoGfx-Hook " + hook + " fehlt im Skelett, GFX am Modell")
		return root
	var bone = sk.get_bone_name(hook_bones[hook.to_lower()])
	var att_name = _node_name(ATTACH_PREFIX + bone)
	var att = sk.get_node_or_null(NodePath(att_name))
	if att == null:
		att = BoneAttachment3D.new()
		att.name = att_name
		sk.add_child(att)
		att.owner = root
		att.bone_name = bone # nach add_child: findet den Bone-Index über das Skelett
	return att

# GfxParam -> Blitz-Endpunkte des Platzhalters. Wie InnerUpdateCoGfxParam: Element per Name in
# derselben GFX (erstes mit dem Namen, ohne Unter-GFX), Hook ohne Groß/Klein; fehlt eins, bleibt
# der Endpunkt, wie er ist. Namen liest Angelica mit sscanf("%s"): nur bis zum ersten Leerzeichen.
func _link_params(params: Array, slot: Node3D, sk: Skeleton3D, hook_bones: Dictionary, label: String) -> void:
	if params.is_empty():
		return
	var elements: Array = Parser.new()._parse_full_gfx_file_chunked(importer.gfx_source(slot.gfx_path))["elements"]
	var links = []
	for p in params:
		var id = str(p.get("ParamId", "")).to_int()
		if not LTN_ENDS.has(id):
			_warn("CoGfx " + label + ": GfxParam " + str(id) + " wird nicht unterstützt")
			continue
		var ele_name = _scanf_s(p.get("ele", ""))
		var ele = _find_element(elements, ele_name)
		if ele.is_empty():
			_warn("CoGfx " + label + ": Element " + ele_name + " für Blitz-Endpunkt fehlt in der GFX")
			continue
		if str(ele.get("_system_id", "")) != LTN_ELEMENT_ID:
			_warn("CoGfx " + label + ": Element " + ele_name + " (ID " + str(ele.get("_system_id", "")) + ") ist kein Blitz, Endpunkt nicht gesetzt")
			continue
		if not (_as_bool(ele.get("Pos1Enable", "0")) or _as_bool(ele.get("Pos2Enable", "0"))):
			_warn("CoGfx " + label + ": Blitz " + ele_name + " ohne Pos1Enable / Pos2Enable, Endpunkt nicht gesetzt")
			continue
		# Bei ParamDataIsCmd steht der Befehl im selben Feld (m_strHook) und wird als Hook gesucht
		var hook = _scanf_s(p.get("ParamDataCmd" if _as_bool(p.get("ParamDataIsCmd", "0")) else "ParamDataHook", ""))
		if not hook_bones.has(hook.to_lower()):
			_warn("CoGfx " + label + ": Hook " + hook + " für Blitz-Endpunkt fehlt im Skelett")
			continue
		links.append([str(ele.get("Name", "")).strip_edges().hash(), LTN_ENDS[id], str(sk.get_bone_name(hook_bones[hook.to_lower()]))])
	if not links.is_empty():
		slot.skeleton = slot.get_path_to(sk)
		slot.links = links

static func _find_element(elements: Array, ele_name: String) -> Dictionary:
	if ele_name != "":
		for e in elements:
			if _scanf_s(e.get("Name", "")) == ele_name:
				return e
	return {}

static func _scanf_s(value) -> String:
	var parts = str(value).replace("\t", " ").strip_edges().split(" ", false)
	return parts[0] if parts.size() > 0 else ""

static func _as_bool(value) -> bool:
	return str(value).strip_edges().to_int() != 0

static func _float(info: Dictionary, key: String, def: float) -> float:
	return str(info[key]).to_float() if info.has(key) else def

static func _node_name(n: String) -> String:
	for c in [".", ":", "@", "/", "\"", "%"]:
		n = n.replace(c, "_")
	return n if n != "" else "GFX"
