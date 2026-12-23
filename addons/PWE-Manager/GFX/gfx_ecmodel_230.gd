@tool
extends "gfx_model_160.gd"

# ====================================================
# Modell eines Elements 230 (A3DGFXECModel) unter seinem Halter (Runtime/fw_gfx_ecm.gd). Wie gfx_model_160.gd, dazu: findet das
# Modell die kombinierte Aktion nicht unter ihrem Namen, gelten die Basis-Aktionen aus der .ecm, und ein Modell mit nur einer
# Animation spielt diese.
# ====================================================

@export_group("ECModel")
## Basis-Aktionen der kombinierten Aktion (aus der .ecm): Ersatznamen für die Animation
@export var Base_Actions: PackedStringArray = []:
	set(value):
		Base_Actions = value
		_dirty = true


func _match_animation(player: AnimationPlayer, act_name: String) -> StringName:
	var found = super._match_animation(player, act_name)
	if found != &"" or act_name == "":
		return found
	for base_name in Base_Actions:
		found = super._match_animation(player, base_name)
		if found != &"":
			return found
	# Konvertierte Effekt-Modelle haben oft genau eine Animation
	var names = []
	for n in player.get_animation_list():
		if n.get_slice("/", n.get_slice_count("/") - 1) != "RESET":
			names.append(n)
	return StringName(names[0]) if names.size() == 1 else &""
