extends Node3D
## Tracks camera transform notifications only, no frame callback or timer.
signal changed
func _ready() -> void: set_notify_transform(true)
func _notification(what: int) -> void:
	if what==NOTIFICATION_TRANSFORM_CHANGED and is_inside_tree(): changed.emit()
