class_name StatModifierData
extends Resource
## One stat change applied per upgrade stack (see StatSheet for the formula).

@export var stat: StringName
@export var flat: float = 0.0
## 0.2 = +20%; negative values reduce (e.g. cooldowns).
@export var percent: float = 0.0
