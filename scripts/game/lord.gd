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
var command_time_left := 0.0
## Set by the Defiant Vassal calamity: no command time next wave.
var defiant := false
## Command seconds from Favor cards played in the build phase, added next wave.
var favor_bonus := 0.0


## The lord's own trait plus every retainer's trait.
func count_trait(t: String) -> int:
	var n := 1 if trait_id == t else 0
	for r in retainers:
		if r.trait_id == t:
			n += 1
	return n


## "Lord Aldric", "Lady Brenna", or a titled name as it is ("Bishop Hugh").
func title() -> String:
	if " " in lord_name:
		return lord_name
	return ("Lady " if lord_name in Balance.LADIES else "Lord ") + lord_name


func attack_mult() -> float:
	return 1.0 + Balance.TRAIT_ATTACK_BONUS * count_trait("captain")


func command_duration() -> float:
	return Balance.VASSAL_COMMAND_SECONDS + Balance.TRAIT_COMMAND_BONUS * count_trait("herald")



func castle_hp_bonus() -> float:
	return Balance.TRAIT_CASTLE_HP * count_trait("castellan")
