extends Node
## The dice roller's panel: the dice buttons and the dice formulas in one box, in the same black and
## white style as the rest of the game (main_menu.tres). It is a part of the screen (not a separate
## window): drag it by its top bar, and minimise it with the round button at the top left, the
## same one the notes have. Minimised, it is a "Roll some dice" button next to "+ Add note" (the
## panel starts out minimised).
## dice_roller.gd adds one of these to itself and sets `roller` first.
##
## A formula is dice and numbers joined with + and -, like 4d6 or 2d12+2d2+3 (see dice_formula.gd).
## The panel keeps a list of them, saved in the sheet (players) or the GM screen (storyteller), so
## they are back the next time that sheet or screen is opened. Click a formula to roll it: every
## die is thrown onto the table (dice_roller.gd) and the total shows at the top of the screen when
## the last one stops. The roll goes in the roll history as one line (dice_sync.gd).
##
## The old window with the dice buttons (the "Window" node of 3D_DiceRoller.tscn) is not needed
## any more: this script removes it when the game starts. It can be deleted from the scene.

const THEME_PATH := "res://assets/imagefiles/UI/main_menu.tres"
const MinimiseButtonScript := preload("res://code/diceroller/minimise_button.gd")
## Which save holds the formulas depends on the scene the dice roller is in.
const GM_SCENE_PATH := "res://scenes/GameMaster_scene.tscn"
const SHEET_SCENE_PATH := "res://scenes/player_character_creator_scene.tscn"

## Layout. The dice buttons are a column on the left, the formulas fill the rest.
const DICE_WIDTH := 100.0
const FORMULAS_WIDTH := 420.0
const LIST_HEIGHT := 120.0
## Where the panel first appears (below the buttons at the top left).
const START_POSITION := Vector2(12.0, 60.0)
## How long the total stays at the top of the screen (seconds).
const BANNER_SECONDS := 10.0

## The DiceRoller node (dice_roller.gd). Set before this node enters the tree.
var roller = null

## The saved formulas shown in the list: {"name", "formula"}.
var _formulas: Array = []
## Which formula is being changed (-1 = a new one is being typed).
var _editing := -1
var _warned_no_save := false

var _theme: Theme = null
var _root: Control = null
var _panel: PanelContainer = null
var _header: Control = null
var _minimise: Button = null
var _minimised_button: Button = null  # "Roll some dice", at the top left next to "+ Add note"
var _dragging := false
var _drag_offset := Vector2.ZERO

var _list: VBoxContainer = null
var _name_edit: LineEdit = null
var _formula_edit: LineEdit = null
var _add_button: Button = null
var _cancel_button: Button = null
var _status: Label = null

var _banner: PanelContainer = null
var _banner_total: Label = null
var _banner_detail: Label = null
var _banner_timer: Timer = null


func _ready() -> void:
	if ResourceLoader.exists(THEME_PATH):
		_theme = load(THEME_PATH) as Theme
	_formulas = _load_formulas()
	_remove_old_window()
	_build()
	_build_banner()
	_build_minimised_button()
	_refresh_list()
	_set_minimised(true)  # the panel starts out minimised
	if roller != null and roller.has_signal("formula_finished"):
		roller.formula_finished.connect(_on_formula_finished)


# ------------------------------------------------------------------ the saved formulas

## The sheet or GM screen that keeps the formulas for the scene we are in (null if none is open).
func _data() -> Resource:
	var node: Node = self
	while node != null:
		if node.scene_file_path == GM_SCENE_PATH:
			return GlobalFunctions.gamemaster
		if node.scene_file_path == SHEET_SCENE_PATH:
			return GlobalFunctions.character
		node = node.get_parent()
	# (The dice roller is being run on its own.)
	return GlobalFunctions.character if GlobalFunctions.character != null else GlobalFunctions.gamemaster


func _load_formulas() -> Array:
	var data := _data()
	if data == null or not ("dice_formulas" in data):
		return []
	return DiceFormula.clean_saved(data.get("dice_formulas"))


func _save_formulas() -> void:
	var data := _data()
	if data != null and data.has_method("set_dice_formulas"):
		data.call("set_dice_formulas", _formulas)
	elif not _warned_no_save:
		_warned_no_save = true
		push_warning("Dice formulas: no sheet or GM screen is open (or its save data has no set_dice_formulas), so the formulas are not saved.")


# ------------------------------------------------------------------ building the panel

## The dice buttons used to be in a window of their own (a Window node in the dice roller's scene).
## They are part of this panel now, so that window is taken away.
func _remove_old_window() -> void:
	if roller == null:
		return
	for child in roller.get_children():
		if child is Window:
			child.hide()
			child.queue_free()


func _build() -> void:
	var layer := CanvasLayer.new()
	layer.name = "DiceRollerLayer"
	layer.layer = 12
	add_child(layer)

	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE  # only the panel and the buttons take clicks
	_root.theme = _theme
	layer.add_child(_root)

	_panel = PanelContainer.new()
	_panel.name = "DiceRoller"
	_panel.position = START_POSITION
	_panel.add_theme_stylebox_override("panel", _panel_style())
	_root.add_child(_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	_panel.add_child(outer)

	# The top bar: the round minimise button (like the notes') and the title. Drag it to move the panel.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	outer.add_child(header)
	_header = header

	_minimise = MinimiseButtonScript.new()
	_minimise.pressed.connect(_set_minimised.bind(true))
	header.add_child(_minimise)

	var heading := Label.new()
	heading.text = "Roll A Dice"
	heading.add_theme_font_size_override("font_size", 22)
	header.add_child(heading)

	outer.add_child(_black_line(false))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	outer.add_child(body)

	# The column of dice buttons.
	var dice_column := VBoxContainer.new()
	dice_column.custom_minimum_size.x = DICE_WIDTH
	dice_column.add_theme_constant_override("separation", 6)
	body.add_child(dice_column)
	for sides in DiceFormula.SIDES:
		var die_button := Button.new()
		die_button.text = "D%d" % sides
		die_button.focus_mode = Control.FOCUS_NONE
		die_button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		die_button.pressed.connect(_on_die_pressed.bind(int(sides)))
		dice_column.add_child(die_button)

	body.add_child(_black_line(true))

	# The formulas.
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = FORMULAS_WIDTH
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	body.add_child(column)

	var title := Label.new()
	title.text = "Dice formulas"
	title.add_theme_font_size_override("font_size", 22)
	column.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, LIST_HEIGHT)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)

	column.add_child(_black_line(false))

	var edits := HBoxContainer.new()
	edits.add_theme_constant_override("separation", 6)
	column.add_child(edits)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name (optional)"
	_name_edit.max_length = DiceFormula.MAX_NAME
	_name_edit.custom_minimum_size.x = 130.0
	_style_line_edit(_name_edit)
	edits.add_child(_name_edit)

	_formula_edit = LineEdit.new()
	_formula_edit.placeholder_text = "Formula, like 2d12+2d2+3"
	_formula_edit.max_length = DiceFormula.MAX_TEXT
	_formula_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_formula_edit.text_changed.connect(_on_formula_text_changed)
	_formula_edit.text_submitted.connect(_on_formula_submitted)
	_style_line_edit(_formula_edit)
	edits.add_child(_formula_edit)

	var buttons := HBoxContainer.new()
	column.add_child(buttons)

	var roll_button := Button.new()
	roll_button.text = "Roll"
	roll_button.focus_mode = Control.FOCUS_NONE
	roll_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roll_button.pressed.connect(_on_roll_typed_pressed)
	buttons.add_child(roll_button)

	_add_button = Button.new()
	_add_button.text = "Add to list"
	_add_button.focus_mode = Control.FOCUS_NONE
	_add_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add_button.pressed.connect(_on_add_pressed)
	buttons.add_child(_add_button)

	_cancel_button = Button.new()
	_cancel_button.text = "Cancel"
	_cancel_button.focus_mode = Control.FOCUS_NONE
	_cancel_button.visible = false
	_cancel_button.pressed.connect(_stop_editing)
	buttons.add_child(_cancel_button)

	# One line, cut off with ... if it is too long: a label that wraps would change how tall the
	# panel is.
	_status = Label.new()
	_status.custom_minimum_size.y = 22.0
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.add_theme_font_size_override("font_size", 15)
	column.add_child(_status)
	_set_status("", false)


## The panel's box: the same white box with a black outline the notes use (the theme's Panel style).
func _panel_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = null
	if _theme != null and _theme.has_stylebox("panel", "Panel"):
		var themed := _theme.get_stylebox("panel", "Panel")
		if themed is StyleBoxFlat:
			style = (themed as StyleBoxFlat).duplicate() as StyleBoxFlat
	if style == null:
		style = _box_style()
	style.set_content_margin_all(10)
	return style


## A black line (a separator that is not grey).
func _black_line(vertical: bool) -> Control:
	var line := StyleBoxLine.new()
	line.color = Color.BLACK
	line.thickness = 2
	line.vertical = vertical
	var separator: Control = VSeparator.new() if vertical else HSeparator.new()
	separator.add_theme_stylebox_override("separator", line)
	return separator


## Text boxes: white with a black outline and black writing (the theme's own are grey).
func _style_line_edit(edit: LineEdit) -> void:
	for box_name in ["normal", "focus", "read_only"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color.WHITE
		box.border_color = Color.BLACK
		box.set_border_width_all(3 if box_name == "focus" else 2)
		box.set_corner_radius_all(5)
		box.set_content_margin_all(6)
		edit.add_theme_stylebox_override(box_name, box)
	for color_name in ["font_color", "font_selected_color", "caret_color", "font_uneditable_color"]:
		edit.add_theme_color_override(color_name, Color.BLACK)
	edit.add_theme_color_override("font_placeholder_color", Color(0.0, 0.0, 0.0, 0.45))
	edit.add_theme_color_override("selection_color", Color(0.0, 0.0, 0.0, 0.25))


# ------------------------------------------------------------------ the dice buttons

## One die, thrown by the dice roller.
func _on_die_pressed(sides: int) -> void:
	if roller == null or not roller.has_method("_scene_of"):
		return
	var scene: PackedScene = roller.call("_scene_of", sides)
	if scene != null:
		roller.roll_dice(scene)


# ------------------------------------------------------------------ minimising and moving

## "Roll some dice": the minimised panel, as a button in the row at the top left of the screen,
## next to "+ Add note" (made by gm_notes.gd; if there is no notes script on this screen, the row is
## made here). It looks like the "+ Add note" button: the same theme, nothing added.
func _build_minimised_button() -> void:
	var layer := get_tree().get_first_node_in_group(&"top_left_buttons") as CanvasLayer
	if layer == null:
		layer = CanvasLayer.new()
		layer.name = "TopLeftButtons"
		layer.layer = 20
		layer.add_to_group(&"top_left_buttons")
		add_child(layer)
		var made := HBoxContainer.new()
		made.name = "Row"
		made.mouse_filter = Control.MOUSE_FILTER_IGNORE
		made.add_theme_constant_override("separation", 8)
		made.position = Vector2(12.0, 8.0)
		layer.add_child(made)
	var row := layer.get_node("Row") as HBoxContainer

	_minimised_button = Button.new()
	_minimised_button.text = "Roll some dice"
	_minimised_button.focus_mode = Control.FOCUS_NONE
	if _theme != null:
		_minimised_button.theme = _theme
	_minimised_button.visible = false
	_minimised_button.pressed.connect(_set_minimised.bind(false))
	row.add_child(_minimised_button)  # (after "+ Add note", which puts itself first)


## Hides the panel and shows "Roll some dice", or the other way round.
func _set_minimised(minimised: bool) -> void:
	if _panel == null:
		return
	if minimised:
		_release_text_focus()
		_dragging = false
	_panel.visible = not minimised
	if _minimised_button != null:
		_minimised_button.visible = minimised


## Moving the panel by its top bar. (Done here, before the camera and the rest see the mouse, so
## the camera doesn't move along with the panel.)
func _input(event: InputEvent) -> void:
	if _panel == null or not _panel.visible:
		return
	if _dragging:
		if event is InputEventMouseMotion:
			var limit := get_viewport().get_visible_rect().size - Vector2(80.0, 40.0)
			_panel.position = (event.position - _drag_offset).clamp(Vector2.ZERO, limit)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_dragging = false
			get_viewport().set_input_as_handled()
		return

	var button := event as InputEventMouseButton
	if button == null or not button.pressed or button.button_index != MOUSE_BUTTON_LEFT or button.alt_pressed:
		return
	if _header.get_global_rect().has_point(button.position) \
			and not _minimise.get_global_rect().has_point(button.position):
		_dragging = true
		_drag_offset = button.position - _panel.position
		get_viewport().set_input_as_handled()


## Lets go of the text boxes (so the camera keys work again, see Keybinds.is_typing).
func _release_text_focus() -> void:
	for edit: LineEdit in [_name_edit, _formula_edit]:
		if edit != null and edit.has_focus():
			edit.release_focus()


## The total of a roll, shown at the top of the screen once the last die has stopped. (On the
## screen and not in the window, so it is seen wherever the view is.)
func _build_banner() -> void:
	var layer := CanvasLayer.new()
	layer.name = "DiceResultLayer"
	layer.layer = 15
	add_child(layer)

	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(THEME_PATH):
		root.theme = load(THEME_PATH) as Theme
	layer.add_child(root)

	_banner = PanelContainer.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.offset_top = 24.0
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	_banner.add_theme_stylebox_override("panel", _box_style())
	root.add_child(_banner)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_child(box)

	_banner_total = Label.new()
	_banner_total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_total.add_theme_font_size_override("font_size", 60)
	box.add_child(_banner_total)

	_banner_detail = Label.new()
	_banner_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_detail.custom_minimum_size.x = 380.0
	_banner_detail.add_theme_font_size_override("font_size", 20)
	box.add_child(_banner_detail)

	_banner_timer = Timer.new()
	_banner_timer.one_shot = true
	_banner_timer.wait_time = BANNER_SECONDS
	_banner_timer.timeout.connect(_banner.hide)
	add_child(_banner_timer)


func _box_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.border_color = Color.BLACK
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(10)
	return style


func _small_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = 100.0
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color.BLACK)
	return label


func _dice_names() -> String:
	var names := PackedStringArray()
	for sides in DiceFormula.SIDES:
		names.append("D%d" % sides)
	return " ".join(names)


# ------------------------------------------------------------------ the list

func _refresh_list() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	if _formulas.is_empty():
		_list.add_child(_small_label("No formulas yet. Dice: %s. Type a formula below, like 4d6 or 2d12+2d2+3, and press Add to list." % _dice_names()))
		return

	for i in _formulas.size():
		var item: Dictionary = _formulas[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		_list.add_child(row)

		var roll := Button.new()
		roll.text = _title_of(item)
		roll.alignment = HORIZONTAL_ALIGNMENT_LEFT
		roll.clip_text = true
		roll.focus_mode = Control.FOCUS_NONE
		roll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		roll.pressed.connect(_on_roll_saved_pressed.bind(i))
		row.add_child(roll)

		var edit := Button.new()
		edit.text = "Edit"
		edit.focus_mode = Control.FOCUS_NONE
		edit.pressed.connect(_on_edit_pressed.bind(i))
		row.add_child(edit)

		var remove := Button.new()
		remove.text = "X"
		remove.focus_mode = Control.FOCUS_NONE
		remove.pressed.connect(_on_remove_pressed.bind(i))
		row.add_child(remove)


## "Sword attack  (2d6+3)", or just "2d6+3" if the formula has no name.
func _title_of(item: Dictionary) -> String:
	if str(item["name"]).is_empty():
		return str(item["formula"])
	return "%s  (%s)" % [item["name"], item["formula"]]


func _on_roll_saved_pressed(index: int) -> void:
	if index < _formulas.size():
		_roll(str(_formulas[index]["formula"]), str(_formulas[index]["name"]))


func _on_edit_pressed(index: int) -> void:
	if index >= _formulas.size():
		return
	_editing = index
	_name_edit.text = str(_formulas[index]["name"])
	_formula_edit.text = str(_formulas[index]["formula"])
	_add_button.text = "Save changes"
	_cancel_button.visible = true
	_on_formula_text_changed(_formula_edit.text)


func _on_remove_pressed(index: int) -> void:
	if index >= _formulas.size():
		return
	_formulas.remove_at(index)
	if _editing == index:
		_stop_editing()
	elif _editing > index:
		_editing -= 1
	_save_formulas()
	_refresh_list()
	_set_status("Removed.", false)


# ------------------------------------------------------------------ typing a formula

func _on_formula_text_changed(text: String) -> void:
	if text.strip_edges().is_empty():
		_set_status("", false)
		return
	var parsed := DiceFormula.parse(text)
	if parsed["ok"]:
		_set_status("%s  (%d dice)" % [parsed["text"], parsed["dice"]], false)
	else:
		_set_status(str(parsed["error"]), true)


## Enter rolls what is typed.
func _on_formula_submitted(_text: String) -> void:
	_on_roll_typed_pressed()


func _on_roll_typed_pressed() -> void:
	_roll(_formula_edit.text, _name_edit.text.strip_edges())


func _on_add_pressed() -> void:
	var parsed := DiceFormula.parse(_formula_edit.text)
	if not parsed["ok"]:
		_set_status(str(parsed["error"]), true)
		return

	var item := {
		"name": _name_edit.text.strip_edges().left(DiceFormula.MAX_NAME),
		"formula": parsed["text"],
	}
	if _editing >= 0 and _editing < _formulas.size():
		_formulas[_editing] = item
	elif _formulas.size() >= DiceFormula.MAX_SAVED:
		_set_status("You can keep up to %d formulas. Remove one first." % DiceFormula.MAX_SAVED, true)
		return
	else:
		_formulas.append(item)

	_save_formulas()
	_stop_editing()
	_refresh_list()
	_set_status("Saved.", false)


## Leaves "change this formula" mode and empties the text boxes.
func _stop_editing() -> void:
	_editing = -1
	_name_edit.text = ""
	_formula_edit.text = ""
	_add_button.text = "Add to list"
	_cancel_button.visible = false
	_set_status("", false)


func _set_status(text: String, is_error: bool) -> void:
	_status.text = ("! " + text) if (is_error and not text.is_empty()) else text  # (an error starts with "!")
	_status.add_theme_color_override("font_color", Color.BLACK)


# ------------------------------------------------------------------ rolling

func _roll(text: String, formula_name: String) -> void:
	var parsed := DiceFormula.parse(text)
	if not parsed["ok"]:
		_set_status(str(parsed["error"]), true)
		return
	if roller == null or not roller.has_method("roll_formula"):
		_set_status("The dice roller isn't available.", true)
		return
	if roller.roll_formula(parsed["terms"], formula_name):
		_banner.hide()
		_set_status("Rolling %s..." % parsed["text"], false)
	else:
		_set_status("These dice can't be rolled here.", true)


func _on_formula_finished(formula_text: String, formula_name: String, rolled: Array, total: int) -> void:
	_banner_total.text = str(total)
	var title := formula_text if formula_name.is_empty() else "%s  (%s)" % [formula_name, formula_text]
	_banner_detail.text = "%s\n%s" % [title, DiceFormula.describe(rolled)]
	_banner.visible = true
	_banner_timer.start()
	_set_status("%s = %d" % [formula_text, total], false)
