class_name KeybindsPanel
extends Control
## The "Keybinds" window of the settings menu. It covers the whole screen and builds itself, so
## nothing has to be set up in a scene:
##
##     add_child(KeybindsPanel.new())
##
## Click a key box, then press the key you want. Right-click a box to clear it. Esc cancels (and
## closes the window when no key is being picked). The keys themselves live in Keybinds.

signal closed

const LABEL_WIDTH := 270.0
const SLOT_WIDTH := 140.0

var _boxes := {}      # action id -> [Button, Button]
var _resets := {}     # action id -> Button
var _status: Label = null

## The key box that is waiting for a key press ("" = none).
var _picking_id := ""
var _picking_slot := -1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build()
	_refresh()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP  # clicks must not reach the menu underneath
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.border_color = Color.BLACK
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)

	# Title and the two buttons on top.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)

	var title := Label.new()
	title.text = "Keybinds"
	title.add_theme_font_size_override("font_size", 32)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var reset_all := Button.new()
	reset_all.text = "Reset all"
	reset_all.focus_mode = Control.FOCUS_NONE
	reset_all.pressed.connect(_on_reset_all_pressed)
	header.add_child(reset_all)

	var done := Button.new()
	done.text = "Done"
	done.focus_mode = Control.FOCUS_NONE
	done.pressed.connect(_close)
	header.add_child(done)

	var hint := Label.new()
	hint.text = "Click a box, then press the key you want. Right-click a box to clear it. Esc cancels."
	hint.add_theme_font_size_override("font_size", 16)
	hint.add_theme_color_override("font_color", Color(0.35, 0.35, 0.35))
	column.add_child(hint)

	# The list of actions, scrolling if the screen is small.
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(LABEL_WIDTH + SLOT_WIDTH * 2 + 130.0 + 60.0, 470.0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)

	var grid: GridContainer = null
	var group := ""
	for d in Keybinds.definitions():
		if d["group"] != group:
			group = d["group"]
			var heading := Label.new()
			heading.text = group
			heading.add_theme_font_size_override("font_size", 22)
			rows.add_child(heading)
			grid = GridContainer.new()
			grid.columns = 4
			grid.add_theme_constant_override("h_separation", 12)
			grid.add_theme_constant_override("v_separation", 6)
			rows.add_child(grid)
		_add_row(grid, d["id"], d["label"])

	_status = Label.new()
	_status.custom_minimum_size.y = 28.0
	_status.add_theme_font_size_override("font_size", 16)
	column.add_child(_status)


func _add_row(grid: GridContainer, id: String, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = LABEL_WIDTH
	grid.add_child(label)

	var boxes := []
	for slot in Keybinds.SLOTS:
		var box := Button.new()
		box.custom_minimum_size.x = SLOT_WIDTH
		box.focus_mode = Control.FOCUS_NONE
		box.pressed.connect(_start_picking.bind(id, slot))
		box.gui_input.connect(_on_box_gui_input.bind(id, slot))
		grid.add_child(box)
		boxes.append(box)
	_boxes[id] = boxes

	var reset := Button.new()
	reset.text = "Reset"
	reset.focus_mode = Control.FOCUS_NONE
	reset.pressed.connect(_on_reset_pressed.bind(id))
	grid.add_child(reset)
	_resets[id] = reset


## Shows the current keys on the boxes.
func _refresh() -> void:
	for id in _boxes:
		for slot in Keybinds.SLOTS:
			var box: Button = _boxes[id][slot]
			if id == _picking_id and slot == _picking_slot:
				box.text = "Press a key..."
			else:
				box.text = Keybinds.slot_text(id, slot)
		(_resets[id] as Button).disabled = Keybinds.is_default(id)


func _set_status(text: String) -> void:
	if _status != null:
		_status.text = text


# ------------------------------------------------------------------ picking a key

func _start_picking(id: String, slot: int) -> void:
	_picking_id = id
	_picking_slot = slot
	_set_status("Press the new key for \"%s\". Esc cancels." % Keybinds.label_of(id))
	_refresh()


func _stop_picking() -> void:
	_picking_id = ""
	_picking_slot = -1
	_refresh()


## Right-click clears a box.
func _on_box_gui_input(event: InputEvent, id: String, slot: int) -> void:
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
		Keybinds.set_slot(id, slot, null)
		_picking_id = ""
		_set_status("Cleared \"%s\"." % Keybinds.label_of(id))
		_refresh()
		accept_event()


## _input (not _unhandled_input) so the key never reaches the rest of the game: a key picked
## here must not also move the camera or close the menu.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null:
		return

	if _picking_id != "":
		get_viewport().set_input_as_handled()
		if not key.pressed or key.echo:
			return
		if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
			_stop_picking()
			_set_status("Cancelled.")
			return
		var id := _picking_id
		var taken_from := Keybinds.set_slot(id, _picking_slot, key)
		_stop_picking()
		var message := "\"%s\" is now %s." % [Keybinds.label_of(id), Keybinds.key_text(key)]
		if taken_from != "":
			message += " (It was taken off \"%s\".)" % taken_from
		_set_status(message)
	elif key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()  # so Esc closes this window, not the whole menu
		_close()


# ------------------------------------------------------------------ buttons

func _on_reset_pressed(id: String) -> void:
	Keybinds.reset_action(id)
	_picking_id = ""
	_set_status("\"%s\" is back to its normal keys." % Keybinds.label_of(id))
	_refresh()


func _on_reset_all_pressed() -> void:
	Keybinds.reset_all()
	_picking_id = ""
	_set_status("All keys are back to normal.")
	_refresh()


func _close() -> void:
	closed.emit()
	queue_free()
