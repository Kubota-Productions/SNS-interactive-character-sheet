class_name MenuArrowButton
extends Button
## A round button with an arrow: scrolls a menu column up or down. Hold it to keep scrolling.
## How it looks is set by whoever makes it (mainmenu.gd has the settings to edit).

## Pressed, and again and again while it is held.
signal step

@export var points_up := true

## Width and height of the button.
var button_size := 76.0:
	set(value):
		button_size = maxf(8.0, value)
		custom_minimum_size = Vector2(button_size, button_size)
		size = custom_minimum_size
		queue_redraw()
## Inside of the circle, and while the mouse is over it / it is held down.
var fill_color := Color.WHITE:
	set(value):
		fill_color = value
		queue_redraw()
var hover_fill_color := Color.WHITE:
	set(value):
		hover_fill_color = value
		queue_redraw()
## Circle outline and arrow. With use_theme_color it is the theme's button text colour instead.
var use_theme_color := true:
	set(value):
		use_theme_color = value
		queue_redraw()
var line_color := Color.BLACK:
	set(value):
		line_color = value
		queue_redraw()
var border_width := 3.0:
	set(value):
		border_width = value
		queue_redraw()
var hover_border_width := 5.0:
	set(value):
		hover_border_width = value
		queue_redraw()
## How big the arrow is, as a part of the circle's radius.
var arrow_size := 0.42:
	set(value):
		arrow_size = value
		queue_redraw()
## How thick the arrow's lines are, on top of the border width (can be negative).
var arrow_thickness := 1.0:
	set(value):
		arrow_thickness = value
		queue_redraw()
## How tall the arrow's point is compared to its width (1 = a right angle, smaller = flatter).
var arrow_height := 0.5:
	set(value):
		arrow_height = value
		queue_redraw()
## Seconds before holding the button starts repeating, and between repeats.
var first_repeat := 0.4
var repeat := 0.12

## How far the button is pulled in its direction when the menu scrolls that way (pixels), how long
## that takes, and how long it takes to spring back.
var strain_distance := 14.0
var strain_out_time := 0.08
var strain_back_time := 0.45
## While it springs back it also wobbles left and right: how far (pixels, 0 = off) and how many swings.
var wobble_distance := 4.0
var wobble_swings := 3.0

var _held := 0.0
var _strain := 0.0:  # how far the button is pulled right now (0 = at rest)
	set(value):
		_strain = value
		queue_redraw()
var _strain_tween: Tween = null
var _wobble := 1.0:  # 0 = the wobble just started, 1 = over
	set(value):
		_wobble = value
		queue_redraw()
var _wobble_tween: Tween = null


func _ready() -> void:
	custom_minimum_size = Vector2(button_size, button_size)
	size = custom_minimum_size
	focus_mode = Control.FOCUS_NONE
	flat = true
	button_down.connect(_on_down)
	mouse_entered.connect(queue_redraw)
	mouse_exited.connect(queue_redraw)
	set_process(false)


## The menu scrolled the way this arrow points: it strains that way, then springs back.
func strain() -> void:
	if strain_distance == 0.0 and wobble_distance == 0.0:
		return
	if _strain_tween != null:
		_strain_tween.kill()
	_strain_tween = create_tween()
	_strain_tween.tween_property(self, "_strain", 1.0, maxf(strain_out_time, 0.001)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_strain_tween.tween_property(self, "_strain", 0.0, maxf(strain_back_time, 0.001)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if _wobble_tween != null:
		_wobble_tween.kill()
	_wobble = 0.0
	_wobble_tween = create_tween()
	_wobble_tween.tween_property(self, "_wobble", 1.0, maxf(strain_out_time + strain_back_time, 0.001))


func _on_down() -> void:
	step.emit()
	_held = first_repeat
	set_process(true)


func _process(delta: float) -> void:
	if not button_pressed:
		set_process(false)
		return
	_held -= delta
	if _held <= 0.0:
		_held = maxf(0.02, repeat)
		step.emit()


func _draw() -> void:
	var ink := line_color
	if use_theme_color and has_theme_color("font_color", "Button"):
		ink = get_theme_color("font_color", "Button")
	var active := is_hovered() or button_pressed
	var paper := hover_fill_color if active else fill_color
	# While straining, everything is drawn pulled up (or down), and swaying left and right.
	var pull := (-1.0 if points_up else 1.0) * strain_distance * _strain
	var sway := sin(_wobble * TAU * wobble_swings) * (1.0 - _wobble) * wobble_distance
	var centre := size * 0.5 + Vector2(sway, pull)
	var width := hover_border_width if active else border_width
	var radius := minf(size.x, size.y) * 0.5 - maxf(width, border_width) * 0.5
	draw_circle(centre, radius, paper)
	if width > 0.0:
		draw_arc(centre, radius, 0.0, TAU, 48, ink, width, true)

	# The arrow: a "v" shape, turned the right way up.
	var line := maxf(0.5, width + arrow_thickness)
	var tip := 1.0 if points_up else -1.0
	var reach := radius * arrow_size
	var a := centre + Vector2(-reach, reach * arrow_height * tip)
	var b := centre + Vector2(0.0, -reach * arrow_height * tip)
	var c := centre + Vector2(reach, reach * arrow_height * tip)
	draw_line(a, b, ink, line, true)
	draw_line(b, c, ink, line, true)
