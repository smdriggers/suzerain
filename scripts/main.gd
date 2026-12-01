extends Node2D
## Prototype entry point. For now: click a playable hex to place a random land tile.

@onready var hex_map: HexMap = $HexMap


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var hex := HexCoord.from_pixel(hex_map.get_local_mouse_position(), hex_map.hex_size)
		if hex_map.can_place(hex):
			hex_map.place_tile(hex, Terrain.Type.values().pick_random())
