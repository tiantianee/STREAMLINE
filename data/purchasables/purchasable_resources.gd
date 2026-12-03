class_name PurchasableResource extends Resource

enum Shopping_Category {BASIC, COMMON, UNCOMMON, RARE, EPIC, LEGENDARY}
@export var item: Resource
@export var price: float
@export var category: Shopping_Category
@export var max_availability: int

#BASIC: It will always appear on the shop at the bottom. 

# When run, the item (Resource) gets added into UpgradeInventory. It should run through the Shop UI. 
var availability = max_availability

func buy():
	availability = maxi(availability - 1, 0)
	
func restock():
	availability = max_availability
	
