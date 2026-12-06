class_name ShopRoller extends RefCounted
## Wave-scaled weighted-rarity picker for the SPECIAL shop row (HSR-style curve).
## Guarantees 2 Turret slots and rolls remaining slots at 60% Turret / 40% Shield.

const GUARANTEED_TURRET_SLOTS: int = 2
const MIXED_SHIELD_CHANCE: float = 0.40


static func pick(
		pool: Array[PurchasableResource],
		rarities: Array[RarityResource],
		count: int,
		wave: int = 1) -> Array[PurchasableResource]:
	return pick_for_wave(pool, rarities, count, wave)


static func pick_for_wave(
		pool: Array[PurchasableResource],
		_rarities: Array[RarityResource],
		count: int,
		wave: int = 1) -> Array[PurchasableResource]:
	var result: Array[PurchasableResource] = []
	var remaining: Array[PurchasableResource] = []

	for item in pool:
		if item == null or item.availability <= 0:
			continue
		if item.category == PurchasableResource.Shopping_Category.BASIC:
			continue
		remaining.append(item)

	var weights := get_wave_rarity_weights(wave)

	for slot_idx in range(count):
		if remaining.is_empty():
			break

		var want_shield := false
		if slot_idx >= GUARANTEED_TURRET_SLOTS:
			want_shield = randf() < MIXED_SHIELD_CHANCE

		var sub_pool := _filter_by_type(remaining, want_shield)
		if sub_pool.is_empty():
			sub_pool = remaining

		var chosen := _pick_weighted_from_pool(sub_pool, weights)
		if chosen == null:
			break
		result.append(chosen)
		remaining.erase(chosen)

	return result


## Returns wave-scaled weights for the 4 simplified tiers: COMMON, RARE, EPIC, LEGENDARY.
static func get_wave_rarity_weights(wave: int) -> Dictionary:
	var w := maxi(wave, 1)
	if w <= 3:
		return {
			PurchasableResource.Shopping_Category.COMMON: 75.0,
			PurchasableResource.Shopping_Category.RARE: 20.0,
			PurchasableResource.Shopping_Category.EPIC: 4.0,
			PurchasableResource.Shopping_Category.LEGENDARY: 1.0,
		}
	if w <= 5:
		return {
			PurchasableResource.Shopping_Category.COMMON: 45.0,
			PurchasableResource.Shopping_Category.RARE: 42.0,
			PurchasableResource.Shopping_Category.EPIC: 10.0,
			PurchasableResource.Shopping_Category.LEGENDARY: 3.0,
		}
	if w <= 9:
		return {
			PurchasableResource.Shopping_Category.COMMON: 25.0,
			PurchasableResource.Shopping_Category.RARE: 50.0,
			PurchasableResource.Shopping_Category.EPIC: 18.0,
			PurchasableResource.Shopping_Category.LEGENDARY: 7.0,
		}
	return {
		PurchasableResource.Shopping_Category.COMMON: 15.0,
		PurchasableResource.Shopping_Category.RARE: 35.0,
		PurchasableResource.Shopping_Category.EPIC: 30.0,
		PurchasableResource.Shopping_Category.LEGENDARY: 20.0,
	}


static func _normalize_category(cat: PurchasableResource.Shopping_Category) -> PurchasableResource.Shopping_Category:
	if cat == PurchasableResource.Shopping_Category.UNCOMMON:
		return PurchasableResource.Shopping_Category.RARE
	return cat


static func _filter_by_type(pool: Array[PurchasableResource], want_shield: bool) -> Array[PurchasableResource]:
	var matches: Array[PurchasableResource] = []
	for entry in pool:
		var is_shield := entry.item is ShieldUpgradeResource
		var is_turret := entry.item is TurretUpgradeResource
		if want_shield and is_shield:
			matches.append(entry)
		elif not want_shield and is_turret:
			matches.append(entry)
	return matches


static func _pick_weighted_from_pool(
		pool: Array[PurchasableResource],
		weights: Dictionary) -> PurchasableResource:
	var rollable_cats: Array[PurchasableResource.Shopping_Category] = []
	var total := 0.0

	for cat: PurchasableResource.Shopping_Category in weights.keys():
		var w: float = float(weights[cat])
		if w <= 0.0:
			continue
		if _items_of(pool, cat).is_empty():
			continue
		rollable_cats.append(cat)
		total += w

	if rollable_cats.is_empty():
		return pool.pick_random() as PurchasableResource

	var roll := randf() * total
	var picked_cat: PurchasableResource.Shopping_Category = rollable_cats.back()
	for cat in rollable_cats:
		roll -= float(weights[cat])
		if roll <= 0.0:
			picked_cat = cat
			break

	var candidates := _items_of(pool, picked_cat)
	return candidates.pick_random() as PurchasableResource


static func _items_of(
		pool: Array[PurchasableResource],
		category: PurchasableResource.Shopping_Category) -> Array[PurchasableResource]:
	var matches: Array[PurchasableResource] = []
	for item in pool:
		if _normalize_category(item.category) == category:
			matches.append(item)
	return matches
