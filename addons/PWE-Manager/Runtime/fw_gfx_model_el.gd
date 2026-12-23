@tool
extends Node3D

# Element-Knoten unter dem Halter eines Modells 160 (fw_gfx_model.gd): Eltern-Node des Modell-Treibers gfx_model_160.gd, der
# hier wie am Element-Knoten der Knoten-GFX parsed_data (RenderLayer, SrcBlend) und den Namen "Element_<Nr>_0_ID_160" liest
# (Zeichenrang wie gfx_parser.gd element_priority). Eigener Knoten unter dem Halter, damit der Name eindeutig bleibt.
@export var parsed_data: Dictionary = {}
