extends Node
## The dice formulas of the dice roller. They live in the same window as the dice buttons (the
## "Roll A Dice" window), to the right of them, so the dice and the formulas are one thing:
## drag the window and both move together.
## dice_roller.gd adds one of these to itself and sets `roller` first.
##
## A formula is dice and numbers joined with + and -, like 4d6 or 2d12+2d2+3 (see dice_formula.gd).
## The panel keeps a list of them, saved in the sheet (players) or the GM screen (storyteller), so
## they are back the next time that sheet or screen is opened. Click a formula to roll it: every
## die is thrown onto the table (dice_roller.gd) and the total shows at the top of the screen when
## the last one stops. The roll goes in the roll history as one line (dice_sync.gd).

const THEME_PATH := "res://assets/imagefiles/UI/main_menu.tres"
## Which save holds the formulas depends on the scene the dice roller is in.
const GM_SCENE_PATH := "res://scenes/GameMaster_scene.tscn"
const SHEET_SCENE_PATH := "res://scenes/player_character_creator_scene.tscn"

## Layout inside the window. The dice buttons are 100 wide and keep the left side.
const PANEL_X := 108.0
const PANEL_WIDTH := 420.0
const PANEL_GAP := 4.0
## The window is never smaller than the column of dice buttons.
const MIN_WINDOW_HEIGHT := 275
const LIST_HEIGHT := 120.0
## How long the total stays at the top of the screen (seconds).
const BANNER_SECONDS := 10.0

## The DiceRoller node (dice_roller.gd). Set before this node enters the tree.
var roller = null

## The saved formulas shown in the list: {"name", "formula"}.
var _formulas: Array = []
## Which formula is being changed (-1 = a new one is being typed).
var _editing := -1
var _warned_no_save := false

var _window: Window = null
var _panel_x := PANEL_X
var _fit_queued := false

var _panel: PanelContainer = null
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
	_formulas = _load_formulas()
	_build()
	_build_banner()
	_refresh_list()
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

## The window with the dice buttons (a Window among the children of the dice roller).
func _find_dice_window() -> Window:
	if roller != null:
		for child in roller.get_children():
			if child is Window:
				return child
	return null


func _build() -> void:
	_window = _find_dice_window()
	if _window != null:
		_pin_dice_buttons_background(_window)
	else:
		push_warning("Dice formulas: the dice roller has no window with the dice buttons, so the formulas get a window of their own.")
		_panel_x = PANEL_GAP
		_window = Window.new()
		_window.title = "Dice formulas"
		_window.unresizable = true
		_window.position = Vector2i(40, 80)
		_window.close_requested.connect(_window.hide)
		if ResourceLoader.exists(THEME_PATH):
			_window.theme = load(THEME_PATH) as Theme
		add_child(_window)

	# A box in a window of its own doesn't hear the camera's "is a text box being used" check,
	# so let go of the text boxes when the window is left (see Keybinds.is_typing).
	_window.focus_exited.connect(_release_text_focus)

	# The panel fills the window to the right of the dice buttons. The window is made as big as
	# the panel needs (see _fit_window).
	_panel = PanelContainer.new()
	_panel.name = "Formulas"
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = _panel_x
	_panel.offset_top = PANEL_GAP
	_panel.offset_right = -PANEL_GAP
	_panel.offset_bottom = -PANEL_GAP
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0.0)
	_panel.add_theme_stylebox_override("panel", _box_style())
	_panel.minimum_size_changed.connect(_fit_window_soon)
	_window.add_child(_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	_panel.add_child(column)

	var title := Label.new()
	title.text = "Dice formulas"
	title.add_theme_font_size_override("font_size", 22)
	column.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0.0, LIST_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 4)
	scroll.add_child(_list)

	column.add_child(HSeparator.new())

	var edits := HBoxContainer.new()
	edits.add_theme_constant_override("separation", 6)
	column.add_child(edits)

	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Name (optional)"
	_name_edit.max_length = DiceFormula.MAX_NAME
	_name_edit.custom_minimum_size.x = 130.0
	edits.add_child(_name_edit)

	_formula_edit = LineEdit.new()
	_formula_edit.placeholder_text = "Formula, like 2d12+2d2+3"
	_formula_edit.max_length = DiceFormula.MAX_TEXT
	_formula_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_formula_edit.text_changed.connect(_on_formula_text_changed)
	_formula_edit.text_submitted.connect(_on_formula_submitted)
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
	# panel (and so the window) is.
	_status = Label.new()
	_status.custom_minimum_size.y = 22.0
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.add_theme_font_size_override("font_size", 15)
	column.add_child(_status)
	_set_status("", false)

	_fit_window_soon()


## The white backing behind the dice buttons is centred in the window by the scene (anchors in the
## middle), which would push it out of place now that the window is wider. This anchors it to the
## top left instead, in the same place it has now, but only as wide as the column of buttons.
func _pin_dice_buttons_background(window: Window) -> void:
	var background := window.get_node_or_null("MarginContainer") as Control
	if background == null:
		return
	# Where the scene puts it, worked out from its anchors and offsets (the window is still its
	# original size here).
	var width := float(window.size.x)
	var height := float(window.size.y)
	var top := background.anchor_top * height + background.offset_top
	var bottom := background.anchor_bottom * height + background.offset_bottom
	# Anchors first, then the offsets (setting an anchor leaves the offsets as they are).
	background.anchor_left = 0.0
	background.anchor_top = 0.0
	background.anchor_right = 0.0
	background.anchor_bottom = 0.0
	background.offset_left = 0.0
	background.offset_right = width + PANEL_GAP
	background.offset_top = top
	background.offset_bottom = bottom


func _fit_window_soon() -> void:
	if _fit_queued:
		return
	_fit_queued = true
	_fit_window.call_deferred()


## Makes the window as big as the dice buttons and the panel need.
func _fit_window() -> void:
	_fit_queued = false
	if _window == null or _panel == null:
		return
	var need := _panel.get_combined_minimum_size()
	_window.size = Vector2i(
		ceili(_panel_x + need.x + PANEL_GAP),
		maxi(MIN_WINDOW_HEIGHT, ceili(need.y + 2.0 * PANEL_GAP))
	)


## Lets go of the text boxes when the window is left, so the camera keys work again.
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
	label.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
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
	_status.text = text
	_status.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1) if is_error else Color(0.3, 0.3, 0.3))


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
