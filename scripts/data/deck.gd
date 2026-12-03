class_name Deck
extends RefCounted
## Fixed deck: draw pile, hand, discard. Discard reshuffles into the draw pile when it runs out.
## Calamities never enter the hand: draw() returns them so the game can resolve them.

var draw_pile: Array[Card] = []
var discard_pile: Array[Card] = []
var hand: Array[Card] = []
## Cards the hand can hold (Balance.HAND_LIMIT plus reliquaries); the game keeps it current.
var hand_limit := Balance.HAND_LIMIT


func _init() -> void:
	for t in Balance.LAND_CARDS:
		for i in Balance.LAND_CARDS[t]:
			draw_pile.append(Card.land(t))
	for entry in Balance.CHARACTERS:
		draw_pile.append(Card.character(entry[0], entry[1]))
	for table in [[Card.Kind.EVENT, Balance.EVENTS], [Card.Kind.CALAMITY, Balance.CALAMITIES],
			[Card.Kind.IMPROVEMENT, Balance.IMPROVEMENTS]]:
		for id in table[1]:
			for i in table[1][id]["count"]:
				draw_pile.append(Card.of_kind(table[0], id))
	draw_pile.shuffle()


## Draws `count` cards into the hand; stops early at the hand limit (the rest stay on
## the pile). A calamity doesn't take a slot or count toward `count`: it goes straight
## to the discard pile and is returned for the game to resolve, and drawing carries on.
## With allow_calamities false (the opening hand), any calamity drawn goes back to the
## bottom of the pile instead.
func draw(count: int, allow_calamities := true) -> Array[Card]:
	var calamities: Array[Card] = []
	var guard := 0
	var drawn := 0
	while drawn < count and guard < 200:
		guard += 1
		if hand.size() >= hand_limit:
			break
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				break
			draw_pile.append_array(discard_pile)
			discard_pile.clear()
			draw_pile.shuffle()
		var card: Card = draw_pile.pop_back()
		if card.kind == Card.Kind.CALAMITY:
			if not allow_calamities:
				draw_pile.insert(0, card)
				continue
			discard_pile.append(card)
			calamities.append(card)
		else:
			hand.append(card)
			drawn += 1
	return calamities


## Draws until the hand is at its limit.
func fill(allow_calamities := true) -> Array[Card]:
	return draw(hand_limit - hand.size(), allow_calamities)


## Removes the card from the hand and discards it (one-offs leave the deck).
func play(index: int) -> Card:
	var card := hand[index]
	hand.remove_at(index)
	if not card.one_off:
		discard_pile.append(card)
	return card


## Discards a card from the hand and draws one replacement. Returns any calamity drawn.
func discard_and_draw(index: int) -> Array[Card]:
	play(index)
	return draw(1)
