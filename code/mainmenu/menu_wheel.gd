class_name MenuWheel
extends Control
## A column of buttons that scrolls round and round (the end joins up with the start). The button
## in the middle is the biggest and the ones further away get smaller and darker. The column can
## bend like the edge of a dial (curve_radius).
##
## If there are fewer items than fit in view, the list is repeated to fill the column, so it always
## looks like it goes on and on.
##
##   * set_items([...]) fills it. Each item is a Dictionary:
##       "text"         what the button says
##       "kind"         "button" (the default), "label" (shown, but does nothing) or "input"
##                      (a box to type in; also "value", "placeholder", "on_change", "on_submit")
##   * `selected` is the item in the middle. selection_changed says when it changes.
##   * Clicking a button brings it to the middle and emits item_activated for it.
##   * The mouse wheel over the column scrolls it. The owner can also call scroll_by() / activate_selected().
##
## It only draws and scrolls. What an item does is up to whoever listens (see mainmenu.gd).

## The item in the middle changed.
signal selection_changed(index: int)
## An item was used (clicked, or activate_selected()).
signal item_activated(index: int)
## The player did something with this column (clicked it, scrolled it): the owner can make it the
## "active" one, the one the arrow buttons and the keyboard drive.
signal interacted
## The column was scrolled: -1 = up, +1 = down (or more, for a longer jump).
signal scrolled(steps: int)

## How the column looks. These are set by whoever makes the column (mainmenu.gd, which has the
## settings to edit), and used for the main column and the second one alike.
## Size of the button in the middle.
var row_size := Vector2(280.0, 30.0)
## Distance between the middle of two neighbouring buttons (the one in the middle).
var spacing := 100.0
var font_size := 20
## How much smaller each step away from the middle is (0.14 = 14 % per step).
var falloff := 0.14
## The smallest a button gets (1 = as big as the one in the middle).
var min_scale := 0.2
## How far from the middle (in items) buttons are still drawn, and from where they start to fade.
var visible_range := 20.5
var fade_start := 5.4
## What buttons fade to as they get further away (black: they darken, they don't turn see-through).
var fade_color := Color.BLACK
## The column bends like the edge of a circle with this radius, in pixels: the middle button sticks
## out the most, and the ones above and below curve back, and keep going round if there are enough
## buttons (the far side of the circle is drawn behind). 0 = a straight column. A smaller number
## bends more. Negative bends the other way.
var curve_radius := 900.0
## How much the buttons tip to follow the curve (0 = they stay level, 1 = they point at the middle
## of the circle).
var curve_tilt := 0.0
## How much bigger a button gets while the mouse is over it (1.06 = 6 % bigger).
var hover_scale := 1.06

var items: Array = []  # the real items
var selected: int = 0  # which of them is in the middle

var _rows: Array[Control] = []  # one button per item, repeated to fill the column
var _building := false  # true while _build_rows is working
## Pushes all the buttons to the side (pixels); used by bounce().
var shift_x := 0.0:
	set(value):
		shift_x = value
		_layout()

var _dim_tween: Tween = null
var _shift_tween: Tween = null
var _hovered_row: int = -1  # the row the mouse is over (it is drawn a little bigger)
var _scroll: float = 0.0  # where the column is now (smooth, in rows; can be any number)
var _target: float = 0.0  # where it is going


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(false)
	resized.connect(_layout)


## Replaces the items. With keep_selection the middle item stays where it was (if it still exists).
func set_items(new_items: Array, keep_selection: bool = false) -> void:
	items = new_items
	if not keep_selection or selected >= items.size():
		selected = 0
	_build_rows()


## Darkens (or brightens again) the whole column, for a column that is not the one in use. Only the
## colour changes; the column's see-through fade (alpha) is left alone.
func set_dimmed(dimmed: bool, dim_color: Color, time: float) -> void:
	var target := dim_color if dimmed else Color.WHITE
	if _dim_tween != null:
		_dim_tween.kill()
	_dim_tween = create_tween().set_parallel(true)
	for channel in ["r", "g", "b"]:
		_dim_tween.tween_property(self, "modulate:" + channel, target[channel], maxf(time, 0.001))


## The column bounces: the buttons are pushed `distance` pixels to the right and spring back to
## where they were (used to show which column is being controlled).
func bounce(distance: float, out_time: float, back_time: float) -> void:
	if _shift_tween != null:
		_shift_tween.kill()
	if distance == 0.0:
		shift_x = 0.0
		return
	_shift_tween = create_tween()
	_shift_tween.tween_property(self, "shift_x", distance, maxf(out_time, 0.001)).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_shift_tween.tween_property(self, "shift_x", 0.0, maxf(back_time, 0.001)).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Applies new look settings (row_size, spacing, visible_range, ...) to the column.
func refresh_style() -> void:
	_build_rows()


func get_selected_item() -> Dictionary:
	if items.is_empty():
		return {}
	return items[selected]


## Scrolls by whole rows (+1 = the next one, -1 = the one before). Goes round at the ends.
func scroll_by(steps: int) -> void:
	if items.size() <= 1 or steps == 0:
		return
	_target += steps
	_set_selected(posmod(int(roundf(_target)), items.size()))
	_refresh_styles()
	set_process(true)
	scrolled.emit(steps)


## Brings item `index` to the middle by the shortest way round.
func select_index(index: int) -> void:
	var count := items.size()
	if count == 0 or index < 0 or index >= count:
		return
	var diff := posmod(index - selected, count)
	if float(diff) > float(count) * 0.5:
		diff -= count
	scroll_by(diff)


## Uses the item in the middle (the Enter key).
func activate_selected() -> void:
	_use(selected)


# ------------------------------------------------------------------ rows

## Makes the buttons: one for each item, and the whole list again and again until the column is full.
func _build_rows() -> void:
	_building = true
	for row in _rows:
		row.queue_free()
	_rows.clear()
	_hovered_row = -1

	var count := items.size()
	if count > 0:
		# The column shows rows from -visible_range to +visible_range, plus one so the seam where
		# the list joins up with itself is always out of sight.
		var needed := int(ceilf(visible_range * 2.0)) + 1
		var copies := maxi(1, int(ceilf(float(needed) / float(count))))
		for i in count * copies:
			var row := _make_row(items[i % count], i)
			add_child(row)
			# At least row_size; a control can't be smaller than its text needs, so it grows to fit.
			# (Done once the row is in the scene, where it has the theme's margins.)
			row.size = row_size
			_rows.append(row)

	_building = false
	_target = float(selected)
	_scroll = _target
	_refresh_styles()
	_layout()
	_refresh_hover()


func _make_row(item: Dictionary, row_index: int) -> Control:
	var item_index := row_index % items.size()
	var kind: String = item.get("kind", "button")
	var row: Control
	if kind == "input":
		var edit := LineEdit.new()
		edit.text = str(item.get("value", ""))
		edit.placeholder_text = str(item.get("placeholder", ""))
		edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		edit.select_all_on_focus = false
		edit.expand_to_text_length = true  # the box grows with what is typed
		edit.focus_entered.connect(func(): _on_row_clicked(row_index, false))
		edit.text_changed.connect(func(new_text: String): _sync_inputs(item_index, new_text, edit))
		if item.has("on_change"):
			edit.text_changed.connect(item["on_change"])
		if item.has("on_submit"):
			edit.text_submitted.connect(item["on_submit"])
		row = edit
	else:
		var button := Button.new()
		button.text = str(item.get("text", ""))
		button.alignment = HORIZONTAL_ALIGNMENT_CENTER
		# The text is never cut off: a button with a long text becomes wider than row_size.
		button.focus_mode = Control.FOCUS_NONE  # the keyboard is handled by the owner
		button.pressed.connect(func(): _on_row_clicked(row_index, kind == "button"))
		row = button
	row.add_theme_font_size_override("font_size", font_size)
	row.custom_minimum_size = Vector2.ZERO
	# The UISounds autoload makes every button bigger when the mouse is over it, which fights with
	# the sizes the column sets itself (the button then stayed big until the column moved). So the
	# column does the "bigger on hover" itself (see _layout); the sounds are kept.
	row.add_to_group(&"ui_no_anim")
	row.mouse_entered.connect(_on_row_hover.bind(row_index, true))
	row.mouse_exited.connect(_on_row_hover.bind(row_index, false))
	return row


func _on_row_hover(row_index: int, hovered: bool) -> void:
	if hovered:
		_hovered_row = row_index
	elif _hovered_row == row_index:
		_hovered_row = -1
	else:
		return
	_layout()


## A text box that is repeated shows what was typed in any of its copies.
func _sync_inputs(item_index: int, new_text: String, source: LineEdit) -> void:
	var count := items.size()
	for i in _rows.size():
		if i >= _rows.size():
			return  # the rows were rebuilt while this was running
		var row := _rows[i]
		if i % count == item_index and row != source and row is LineEdit and (row as LineEdit).text != new_text:
			(row as LineEdit).text = new_text


func _on_row_clicked(row_index: int, use_it: bool) -> void:
	interacted.emit()
	# Go to the copy that was clicked (not just the nearest copy of that item).
	var new_target := roundf(_scroll + _offset(row_index, _scroll))
	scroll_by(int(new_target - _target))
	if use_it:
		_use(row_index % items.size())


func _use(index: int) -> void:
	if index < 0 or index >= items.size():
		return
	if items[index].get("kind", "button") != "button":
		return
	item_activated.emit(index)


func _set_selected(index: int) -> void:
	if index == selected:
		return
	selected = index
	selection_changed.emit(index)


## The button in the middle looks pressed (thick border), the others normal.
func _refresh_styles() -> void:
	var count := items.size()
	if _building or count == 0:
		return
	for i in _rows.size():
		if i >= _rows.size():
			return  # the rows were rebuilt while this was running
		var row := _rows[i]
		if not row is Button:
			continue
		var in_middle := i % count == selected and absf(_offset(i, _target)) < 0.5
		if in_middle and has_theme_stylebox("pressed", "Button"):
			row.add_theme_stylebox_override("normal", get_theme_stylebox("pressed", "Button"))
		else:
			row.remove_theme_stylebox_override("normal")


# ------------------------------------------------------------------ scrolling and drawing

func _process(delta: float) -> void:
	_scroll = lerpf(_scroll, _target, 1.0 - exp(-delta * 14.0))
	if absf(_scroll - _target) < 0.002:
		_scroll = _target
		set_process(false)
	_layout()
	_refresh_hover()


## The buttons slide under a mouse that stands still, and Godot only notices what the mouse is over
## when it moves. So after the buttons moved, the mouse is checked again; otherwise a button would
## stay "moused over" (bigger border) after it has slid away.
func _refresh_hover() -> void:
	var viewport := get_viewport()
	if viewport == null or not is_visible_in_tree():
		return
	if viewport.has_method("update_mouse_cursor_state"):
		viewport.call("update_mouse_cursor_state")
	else:
		var motion := InputEventMouseMotion.new()
		motion.position = viewport.get_mouse_position()
		motion.global_position = motion.position
		Input.parse_input_event(motion)


## How far row i is from the middle when the column is at `at`, going round the short way:
## between -rows/2 and +rows/2.
func _offset(i: int, at: float) -> float:
	var count := float(_rows.size())
	return fposmod(float(i) - at + count * 0.5, count) - count * 0.5


## How far down (or up) from the middle a button that is `ad` rows away sits. Each step away makes
## the buttons a little smaller, so the distances add up to a bit less than `ad * spacing`.
func _distance_to_y(ad: float) -> float:
	if falloff <= 0.0:
		return spacing * ad
	var smallest_at := (1.0 - min_scale) / falloff  # from here on the buttons stop shrinking
	if ad <= smallest_at:
		return spacing * (ad - falloff * 0.5 * ad * ad)
	var at_smallest := smallest_at - falloff * 0.5 * smallest_at * smallest_at
	return spacing * (at_smallest + min_scale * (ad - smallest_at))


func _layout() -> void:
	var centre := size * 0.5 + Vector2(shift_x, 0.0)
	var radius := absf(curve_radius)
	var bend := signf(curve_radius)
	if _building:
		return
	for i in _rows.size():
		if i >= _rows.size():
			return  # the rows were rebuilt while this was running
		var row := _rows[i]
		var d := _offset(i, _scroll)
		var ad := absf(d)
		if ad > visible_range:
			row.visible = false
			continue
		row.visible = true
		var s := maxf(min_scale, 1.0 - falloff * ad)
		var y := signf(d) * _distance_to_y(ad)

		# The curve: y is the distance along the edge of a circle, so the column can go all the way
		# round. angle 0 = the middle button, a quarter turn = level with the circle's centre,
		# a half turn = the far side.
		var x := 0.0
		var tilt := 0.0
		var behind := false
		if radius > 0.0:
			var angle := y / radius
			x = -bend * radius * (1.0 - cos(angle))
			y = radius * sin(angle)
			tilt = angle * curve_tilt * bend
			behind = cos(angle) < 0.0

		row.pivot_offset = row.size * 0.5
		if i == _hovered_row:
			s *= hover_scale
		row.scale = Vector2(s, s)
		row.rotation = tilt
		row.z_index = 0 if behind else 1  # the far side of the circle is drawn behind the near side
		row.position = centre + Vector2(x, y) - row.size * 0.5
		# Further away = darker (never see-through).
		var fade := smoothstep(fade_start, maxf(fade_start + 0.01, visible_range), ad)
		row.modulate = Color.WHITE.lerp(fade_color, fade)


## The mouse wheel over this column scrolls it. (Buttons use up the wheel before it could reach
## this control, so it is caught here.)
func _input(event: InputEvent) -> void:
	var button := event as InputEventMouseButton
	if button == null or not button.pressed or not is_visible_in_tree():
		return
	if button.button_index != MOUSE_BUTTON_WHEEL_UP and button.button_index != MOUSE_BUTTON_WHEEL_DOWN:
		return
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered == null or not (hovered == self or is_ancestor_of(hovered)):
		return  # the mouse is over something else (the settings menu, another column)
	interacted.emit()
	scroll_by(1 if button.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
	get_viewport().set_input_as_handled()
