extends Node3D

@export var max_yaw := 35.0     # degrees to turn left/right at the edge
@export var max_pitch := 20.0   # degrees to tilt up/down at the edge
@export var smoothing := 8.0    # higher = snappier
## Optional: drag your SubViewportContainer here to measure the mouse against it, not the whole window.
@export var container: Control

func _process(delta: float) -> void:
	var window := get_tree().root  # the main window, not the SubViewport
	var mouse := window.get_mouse_position()

	var area := Rect2(Vector2.ZERO, window.get_visible_rect().size)
	if container != null:
		area = container.get_global_rect()

	var offset := ((mouse - area.position) / area.size - Vector2(0.5, 0.5)) * 2.0
	offset = offset.clamp(Vector2(-1, -1), Vector2(1, 1))  # -1 left/top, +1 right/bottom

	var t := 1.0 - exp(-smoothing * delta)
	rotation.y = lerp_angle(rotation.y, deg_to_rad(-offset.x * max_yaw), t)
	rotation.x = lerp_angle(rotation.x, deg_to_rad(-offset.y * max_pitch), t)
