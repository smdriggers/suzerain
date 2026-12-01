class_name Combat
extends RefCounted
## Damage rules: counter triangle and terrain.


## The terrain a fight is resolved on. Each unit uses its own hex; when the two
## are on different hexes, the defender's (the side holding the land — always the
## friendly side) counts. Returns -1 if that hex is unexplored fog.
static func fight_terrain(a: Unit, b: Unit, map: HexMap) -> int:
	var friendly := a if a.side == Unit.Side.FRIENDLY else b
	return map.terrain_at(map.hex_at(friendly.position))


static func damage(attacker: Unit, defender: Unit, map: HexMap) -> float:
	var dmg := attacker.attack * attacker.attack_mult()
	if Balance.BEATS[attacker.type] == defender.type:
		dmg *= Balance.COUNTER_MULT
	if Balance.UNITS[attacker.type]["terrain"] == fight_terrain(attacker, defender, map):
		dmg *= Balance.TERRAIN_MULT
	return dmg
