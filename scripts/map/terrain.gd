class_name Terrain
extends RefCounted
## Terrain types and their properties. Numbers are placeholders — see docs/DESIGN.md.

enum Type { PLAINS, HILLS, WOODS, MOUNTAINS }

const COLORS := {
	Type.PLAINS: Color("9bb85a"),
	Type.HILLS: Color("b59a5c"),
	Type.WOODS: Color("4f7a3a"),
	Type.MOUNTAINS: Color("8a8a8a"),
}


static func is_passable(type: Type) -> bool:
	return type != Type.MOUNTAINS
