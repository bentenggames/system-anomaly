class_name TownShop
extends RefCounted
## Buying and equipping permanent items in town. Pure functions over CharacterState.
## The caller (GameFlow) saves after every change.


static func can_buy(character: CharacterState, item: ShopItemData) -> bool:
	return item != null and not character.owns(item.id) and character.gold >= item.price


## Spends gold on `item`. A bought weapon is equipped straight away. False if not possible.
static func buy(character: CharacterState, item: ShopItemData) -> bool:
	if not can_buy(character, item):
		return false
	character.gold -= item.price
	character.items.append(item.id)
	if item.kind == ShopItemData.Kind.WEAPON:
		character.weapon = item.id
	return true


## Puts an owned weapon in the weapon slot. False if not owned or not a weapon.
static func equip(character: CharacterState, item: ShopItemData) -> bool:
	if item == null or item.kind != ShopItemData.Kind.WEAPON or not character.owns(item.id):
		return false
	character.weapon = item.id
	return true
