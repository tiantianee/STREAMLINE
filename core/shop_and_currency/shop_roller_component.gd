class_name ShopRoller extends RefCounted
## Weighted-rarity picker for the SPECIAL shop row. Stateless, so call it statically.


# Caller: ShopUI.roll_offer (scenes/ui/shop/shop_ui.gd).
# Mutates: nothing passed in (works on a local copy of pool); returns the picked items.
static func pick(
		pool: Array[PurchasableResource],
		rarities: Array[RarityResource],
		count: int) -> Array[PurchasableResource]:
	var result: Array[PurchasableResource] = []
	var remaining: Array[PurchasableResource] = []

	for item in pool:
		if item == null or item.availability <= 0:
			continue
		if item.category == PurchasableResource.Shopping_Category.BASIC:
			continue
		remaining.append(item)

	while result.size() < count and not remaining.is_empty():
		var rarity := _roll_rarity(remaining, rarities)
		if rarity == null:
			break
		var candidates := _items_of(remaining, rarity.category)
		var chosen := candidates.pick_random() as PurchasableResource
		result.append(chosen)
		remaining.erase(chosen)  # no duplicates in one offer

	return result


# Caller: ShopRoller.pick.
# Mutates: nothing. Returns a rarity chosen by weight, or null if none is rollable.
static func _roll_rarity(
		remaining: Array[PurchasableResource],
		rarities: Array[RarityResource]) -> RarityResource:
	var rollable: Array[RarityResource] = []
	var total := 0.0

	# Only rarities that still have items left can be rolled.
	for rarity in rarities:
		if rarity == null or rarity.weight <= 0.0:
			continue
		if _items_of(remaining, rarity.category).is_empty():
			continue
		rollable.append(rarity)
		total += rarity.weight

	if rollable.is_empty():
		return null

	var roll := randf() * total
	for rarity in rollable:
		roll -= rarity.weight
		if roll <= 0.0:
			return rarity
	return rollable.back()  # float rounding safety net


# Caller: ShopRoller.pick, ShopRoller._roll_rarity.
# Mutates: nothing. Returns the items in pool that match category.
static func _items_of(
		pool: Array[PurchasableResource],
		category: PurchasableResource.Shopping_Category) -> Array[PurchasableResource]:
	var matches: Array[PurchasableResource] = []
	for item in pool:
		if item.category == category:
			matches.append(item)
	return matches
