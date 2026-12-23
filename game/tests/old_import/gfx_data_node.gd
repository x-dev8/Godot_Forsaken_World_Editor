extends Node3D

# Stellvertreter für den Kopf einer Knoten-GFX in Tests alter Importe (Szenen von vor K1 mit eingebetteten Knoten-GFX): der Client
# erkennt sie am Dateinamen des Skripts (gfx_refresh.gd is_gfx) bzw. an Play_Speed und der Meta gfx_path (fw_gfx.gd nativize_tree)
# und stellt sie auf Platzhalter um. Die echte Knoten-Technik (Plugin GFX/) braucht es dafür nicht.
@export var Play_Speed: float = 1.0
@export var Alpha: float = 1.0
