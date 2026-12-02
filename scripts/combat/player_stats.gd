class_name PlayerStats
extends RefCounted
## Builds the player's StatSheet. The one place that combines:
##   base values and caps from data
##   + character level growth (added to base max health and Magic Bolt damage)
##   + flat / percent modifiers from permanent items (equipped weapon, learned skills)
##   + flat / percent modifiers from expedition upgrades.
## StatSheet then computes (base + flat) x (1 + percent) and clamps.
## Player, RunState and the town's character sheet all call this, so the numbers agree.


## `weapon_data` and `ability_data` may be null when only health and movement matter.
## `loadout` may be null (a level-1 character with no items).
static func build(sheet: StatSheet, player_data: PlayerData, weapon_data: WeaponData, ability_data: ActiveAbilityData,
		loadout: Loadout = null, upgrade_pool: Array[UpgradeData] = [], stacks: Dictionary = {}) -> void:
	if loadout == null:
		loadout = Loadout.new()
	sheet.clear_modifiers()
	var min_fraction := player_data.min_cooldown_fraction
	sheet.set_base(StatSheet.MAX_HEALTH, player_data.max_health + loadout.max_health_bonus)
	sheet.set_base(StatSheet.MOVE_SPEED, player_data.move_speed)
	sheet.set_limits(StatSheet.MOVE_SPEED, 0.0, player_data.max_move_speed)
	sheet.set_base(StatSheet.ATTACK_SPEED, 1.0)
	sheet.set_limits(StatSheet.ATTACK_SPEED, 0.1, 3.0)
	sheet.set_base(StatSheet.DASH_COOLDOWN, player_data.dash_cooldown)
	sheet.set_limits(StatSheet.DASH_COOLDOWN, player_data.dash_cooldown * min_fraction, INF)
	sheet.set_base(StatSheet.CHAIN_COUNT, 0.0)
	sheet.set_limits(StatSheet.CHAIN_COUNT, 0.0, 6.0)
	for stat in [StatSheet.BURN_DPS, StatSheet.POISON_DPS, StatSheet.KILL_EXPLOSION_DAMAGE, StatSheet.HEAL_ON_KILL, StatSheet.DASH_SHOCKWAVE_DAMAGE]:
		sheet.set_base(stat, 0.0)
	if weapon_data != null:
		sheet.set_base(StatSheet.AUTO_DAMAGE, weapon_data.damage + loadout.auto_damage_bonus)
		sheet.set_base(StatSheet.PROJECTILE_COUNT, 1.0)
		sheet.set_limits(StatSheet.PROJECTILE_COUNT, 1.0, weapon_data.max_projectiles)
		sheet.set_base(StatSheet.PIERCE, weapon_data.pierce)
		sheet.set_limits(StatSheet.PIERCE, 0.0, 10.0)
		sheet.set_base(StatSheet.KNOCKBACK, weapon_data.knockback)
	if ability_data != null:
		sheet.set_base(StatSheet.ACTIVE_COOLDOWN, ability_data.cooldown)
		sheet.set_limits(StatSheet.ACTIVE_COOLDOWN, ability_data.cooldown * min_fraction, INF)
		sheet.set_base(StatSheet.ACTIVE_DAMAGE, ability_data.damage)
	loadout.apply_items(sheet)
	UpgradeSystem.apply(sheet, upgrade_pool, stacks)
