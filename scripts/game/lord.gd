class_name Lord
extends RefCounted
## A vassal lord: owns land, a castle, gold, troops, and retainers.

var id := 0
var lord_name := ""
var trait_id := ""
var color := Color.WHITE
var castle: Castle
var gold := 0
var retainers: Array[Card] = []
## The troop mix this lord drifts toward: unit type -> weight.
var troop_ratio: Dictionary = Balance.LORD_TROOP_RATIO.duplicate()
var command_time_left := 0.0


## The lord's own trait plus every retainer's trait.
func count_trait(t: String) -> int:
	var n := 1 if trait_id == t else 0
	for r in retainers:
		if r.trait_id == t:
			n += 1
	return n


func support_bonus() -> int:
	return Balance.TRAIT_SUPPORT_BONUS * count_trait("marshal")


func attack_mult() -> float:
	return 1.0 + Balance.TRAIT_ATTACK_BONUS * count_trait("champion")


func command_duration() -> float:
	return Balance.VASSAL_COMMAND_SECONDS + Balance.TRAIT_COMMAND_BONUS * count_trait("herald")


func income_bonus() -> int:
	return Balance.TRAIT_INCOME_BONUS * count_trait("steward")


func castle_hp_bonus() -> float:
	return Balance.TRAIT_CASTLE_HP * count_trait("castellan")
