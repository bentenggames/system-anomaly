class_name MysteryEventData
extends Resource
## A mystery event: a short scene with two or three options.

@export var id: StringName
@export var title: String = ""
@export_multiline var text: String = ""
@export var options: Array[EventOptionData] = []
