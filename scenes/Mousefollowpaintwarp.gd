extends CanvasItem
## Put this on the node that has the fractal-warp material (a ColorRect, TextureRect, Sprite2D...).
## It gives the shader the mouse position, but late: the effect catches up with the mouse slowly
## and fades in and out when the mouse enters or leaves the window.

## Seconds the effect takes to (mostly) catch up with the mouse. Bigger = more delayed.
@export var lag := 0.6
## Seconds the effect takes to fade in or out when the mouse enters or leaves the window.
@export var fade_time := 1.0

var _pos := Vector2(0.5, 0.5)
var _influence := 0.0
var _mouse_in_window := false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_mouse_in_window = false
	elif what == NOTIFICATION_WM_MOUSE_ENTER:
		_mouse_in_window = true


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse_in_window = true


func _process(delta: float) -> void:
	var mat := material as ShaderMaterial
	if mat == null:
		return

	var view := get_viewport()
	var size := view.get_visible_rect().size
	var mouse := view.get_mouse_position()
	var inside := _mouse_in_window and Rect2(Vector2.ZERO, size).has_point(mouse)

	# Exponential smoothing: the same delay at any frame rate.
	if inside:
		var target := mouse / size
		if _influence < 0.01:
			_pos = target  # coming in from outside: start at the mouse, don't sweep across the screen
		else:
			_pos = _pos.lerp(target, 1.0 - exp(-delta / maxf(lag, 0.001)))
	_influence = move_toward(_influence, 1.0 if inside else 0.0, delta / maxf(fade_time, 0.001))

	mat.set_shader_parameter("mouse_pos", _pos)
	mat.set_shader_parameter("mouse_influence", smoothstep(0.0, 1.0, _influence))
