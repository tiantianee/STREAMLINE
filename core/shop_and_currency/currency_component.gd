class_name CurrencyComponent extends Node

@export var balance: float = 100

func _ready():
	pass
	
# Function to add balance. Triggered commonly by defeating enemies or when the wave ends.
func add_balance(amount):
	balance += amount
	
	return balance

# Function to reduce balance. Triggered commonly at shop. 
func reduce_balance(amount):
	if(amount > balance):
		return "Balance will go beyond 0"
	balance -= amount
	
	return balance
