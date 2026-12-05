class_name UpgradeSellComponent extends Node
## Sells a single upgrade from UpgradeInventory: removes it, resolves its shop price,
## and emits SignalBus.upgrade_sold so CurrencyComponent can pay the refund.

## Inventory the upgrade is removed from.
@export var inventory: UpgradeInventory
## Shop used as the price authority (ShopUI.get_price_for).
@export var shop: ShopUI
## Paid when the upgrade has no matching shop entry (e.g. seeded debug upgrades).
@export var fallback_price: float = 0.0


## Caller: UpgradeInventorySidebar._refresh_sell() (scenes/ui/upgrade/upgrade_inventory_sidebar.gd).
## Mutates: nothing. Returns the shop price, else the fallback.
func get_sell_price(upgrade: Resource) -> float:
	if upgrade == null:
		return 0.0
	if shop != null:
		var price := shop.get_price_for(upgrade)
		if price > 0.0:
			return price
	return maxf(fallback_price, 0.0)


## Caller: UpgradeInventorySidebar._refresh_sell().
## Mutates: nothing. True when the upgrade is actually stored in the inventory.
func can_sell(upgrade: Resource) -> bool:
	return upgrade != null and inventory != null and inventory.available_upgrades.has(upgrade)


## Caller: UpgradeInventorySidebar._on_sell_pressed().
## Mutates: inventory.available_upgrades (removes the upgrade); emits SignalBus.upgrade_sold.
## Returns true when the sale went through.
func sell(upgrade: Resource) -> bool:
	if not can_sell(upgrade):
		return false
	var price := get_sell_price(upgrade)
	if not inventory.remove_upgrade(upgrade):
		return false
	SignalBus.upgrade_sold.emit(upgrade, price)
	return true
