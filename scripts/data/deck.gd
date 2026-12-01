class_name Deck
extends RefCounted
## Fixed deck: draw pile, hand, discard. Discard reshuffles into the draw pile when it runs out.

var draw_pile: Array[Card] = []
var discard_pile: Array[Card] = []
var hand: Array[Card] = []


func _init() -> void:
	for t in Balance.LAND_CARDS:
		for i in Balance.LAND_CARDS[t]:
			draw_pile.append(Card.land(t))
	for entry in Balance.CHARACTERS:
		draw_pile.append(Card.character(entry[0], entry[1]))
	draw_pile.shuffle()


func draw(count: int) -> void:
	for i in count:
		if hand.size() >= Balance.HAND_LIMIT:
			return
		if draw_pile.is_empty():
			if discard_pile.is_empty():
				return
			draw_pile.append_array(discard_pile)
			discard_pile.clear()
			draw_pile.shuffle()
		hand.append(draw_pile.pop_back())


## Removes the card from the hand and discards it.
func play(index: int) -> Card:
	var card := hand[index]
	hand.remove_at(index)
	discard_pile.append(card)
	return card
