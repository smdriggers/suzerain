class_name Card
extends RefCounted
## A card in the deck: either a land tile or a character.

enum Kind { LAND, CHARACTER }

var kind: int = Kind.LAND
var terrain: int = Terrain.Type.PLAINS
var character_name := ""
var trait_id := ""


static func land(t: int) -> Card:
	var c := Card.new()
	c.kind = Kind.LAND
	c.terrain = t
	return c


static func character(n: String, t: String) -> Card:
	var c := Card.new()
	c.kind = Kind.CHARACTER
	c.character_name = n
	c.trait_id = t
	return c


func title() -> String:
	if kind == Kind.LAND:
		return Terrain.NAMES[terrain]
	return character_name


func description() -> String:
	if kind == Kind.LAND:
		return "+%d troops, +%dg" % [Balance.TERRAIN_SUPPORT[terrain], Balance.TERRAIN_MONEY[terrain]]
	return "%s: %s" % [trait_id.capitalize(), Balance.TRAITS[trait_id]]
