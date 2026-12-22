class_name MinimiseButton
extends Button
## The round "reduce" button of the notes (a circle with an arrow pointing into the corner), as a
## button of its own, so the dice window can use the same one. The colours come from the theme the
## button is in (the same way the notes take them from main_menu.tres).

const SIZE := 32.0


func _init() -> void:
	custom_minimum_size = Vector2(SIZE, SIZE)
	focus_mode = Control.FOCUS_NONE
	flat = true
	tooltip_text = "Minimise"


func _draw() -> void:
	var ink := Color.BLACK
	if has_theme_color("font_color", "Label"):
		ink = get_theme_color("font_color", "Label")
	var paper := Color.WHITE
	var line_width := 2.0
	if has_theme_stylebox("panel", "Panel"):
		var box := get_theme_stylebox("panel", "Panel")
		if box is StyleBoxFlat:
			paper = (box as StyleBoxFlat).bg_color
			line_width = float(maxi((box as StyleBoxFlat).border_width_top, 1))

	var centre := size * 0.5
	var radius := minf(size.x, size.y) * 0.5 - 1.0
	draw_circle(centre, radius, paper)
	draw_arc(centre, radius, 0.0, TAU, 40, ink, line_width + 1.0, true)

	# The arrow: it points into the lower left corner, wings going right and up.
	var reach := SIZE * 0.17
	var head := SIZE * 0.16
	var arrow_width := line_width + 1.0
	var lower_left := centre + Vector2(-reach, reach)
	var upper_right := centre + Vector2(reach, -reach)
	draw_line(lower_left, upper_right, ink, arrow_width, true)
	draw_line(lower_left, lower_left + Vector2(head, 0.0), ink, arrow_width, true)
	draw_line(lower_left, lower_left + Vector2(0.0, -head), ink, arrow_width, true)
