class_name Terrain
extends RefCounted
## Terrain types. Yields live in Balance.

enum Type { PLAINS, HILLS, WOODS, MOUNTAINS }

const NAMES := {
	Type.PLAINS: "Plains",
	Type.HILLS: "Hills",
	Type.WOODS: "Woods",
	Type.MOUNTAINS: "Mountains",
}

const COLORS := {
	Type.PLAINS: Color("9bb85a"),
	Type.HILLS: Color("b59a5c"),
	Type.WOODS: Color("4f7a3a"),
	Type.MOUNTAINS: Color("8a8a8a"),
}


static func is_passable(type: int) -> bool:
	return type != Type.MOUNTAINS
