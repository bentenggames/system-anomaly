class_name EnemyBehaviorData
extends Resource
## Behaviour settings for an enemy type. Each enemy instance gets its own controller
## (state) from create_controller(); the resource itself is shared read-only data.
## The base class is the plain chaser.


func create_controller() -> EnemyController:
	return EnemyController.new()
