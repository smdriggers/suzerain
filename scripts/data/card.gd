class_name Card
extends RefCounted
## A card in the deck: land, a character, an event, a calamity, or an improvement.
## Events and improvements are held and played; calamities resolve when drawn.

enum Kind { LAND, CHARACTER, EVENT, CALAMITY, IMPROVEMENT }

var kind: int = Kind.LAND
var terrain: int = Terrain.Type.PLAINS
var character_name := ""
var trait_id := ""
## Key into Balance.EVENTS, CALAMITIES or IMPROVEMENTS.
var effect_id := ""
## A one-off (a character's gift): played or discarded, it leaves the deck.
var one_off := false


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


static func of_kind(k: int, id: String) -> Card:
	var c := Card.new()
	c.kind = k
	c.effect_id = id
	return c


## The Balance table entry for an event, calamity or improvement card.
func info() -> Dictionary:
	match kind:
		Kind.EVENT:
			return Balance.EVENTS[effect_id]
		Kind.CALAMITY:
			return Balance.CALAMITIES[effect_id]
		Kind.IMPROVEMENT:
			return Balance.IMPROVEMENTS[effect_id]
	return {}


func title() -> String:
	match kind:
		Kind.LAND:
			return Terrain.NAMES[terrain]
		Kind.CHARACTER:
			return character_name
	return info()["name"]


func description() -> String:
	match kind:
		Kind.LAND:
			return "%s, +%dg" % [Card.quota_text(terrain), Balance.TERRAIN_MONEY[terrain]]
		Kind.CHARACTER:
			return "%s: %s" % [trait_id.capitalize(), Balance.TRAITS[trait_id]]
	return info()["text"]


## Short text for the card face (the full description is in the tooltip).
func face_text() -> String:
	return info().get("short", description())


## Events marked "anytime" can be played during a wave as well as the build phase.
func playable_anytime() -> bool:
	return kind == Kind.EVENT and info().get("anytime", false)


## Gold the player pays to play this card (improvements are paid by the tile's owner).
func play_cost() -> int:
	match kind:
		Kind.CHARACTER:
			return 0 if trait_id in Balance.FREE_TRAITS else Balance.CHARACTER_CARD_COST
		Kind.EVENT:
			return Balance.EVENT_CARD_COST
	return 0


## A terrain's troop quota in short form, e.g. "2L 1H 1K" (or "no troops").
static func quota_text(t: int) -> String:
	var q: Dictionary = Balance.TERRAIN_QUOTA[t]
	var parts: Array[String] = []
	for u in Balance.TROOP_TYPES:
		if q[u] > 0:
			parts.append("%d%s" % [q[u], Balance.UNITS[u]["letter"]])
	return " ".join(parts) if not parts.is_empty() else "none"
