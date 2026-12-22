extends Control
## The main menu: a column of buttons that scrolls round and round (MenuWheel). Some buttons open
## a second column to the right of it, which slides in; it goes away again when the button in the
## middle of the first column is one that has nothing to open.
##
## The whole menu is built here, in code. The old buttons and lists in main_menu.tscn are removed
## when the menu starts (they can be deleted from the scene at any time; the background, the cover
## picture and the credits are kept).
##
## Mouse: scroll the wheel over a column, or use the round arrow buttons; click a button to go to
## it (and use it). Keyboard: Up / Down scroll, Enter uses, Right goes into the second column and
## Left goes back.

# ------------------------------------------------------------------ settings (edit in the Inspector)
# "Buttons" is the first column, "Sub menu buttons" the second one that opens to the right of it,
# and "Third menu buttons" the third one (the multiplayer lobby options).

@export_group("Buttons")
## Size of the button in the middle of a column.
@export var row_size := Vector2(280.0, 30.0):
	set(value):
		row_size = value
		_restyle()
## Distance between the middle of two neighbouring buttons (the one in the middle).
@export var spacing := 100.0:
	set(value):
		spacing = value
		_restyle()
@export var font_size := 20:
	set(value):
		font_size = value
		_restyle()
## How much smaller each step away from the middle is (0.14 = 14 % per step).
@export var falloff := 0.14:
	set(value):
		falloff = value
		_restyle()
## The smallest a button gets (1 = as big as the one in the middle).
@export var min_scale := 0.2:
	set(value):
		min_scale = value
		_restyle()
## How far from the middle (in items) buttons are still drawn, and from where they start to fade.
## So this is also how many buttons are in view: about twice this number.
@export var visible_range := 20.5:
	set(value):
		visible_range = value
		_restyle()
@export var fade_start := 5.4:
	set(value):
		fade_start = value
		_restyle()
## The columns bend like the edge of a dial: the middle button sticks out the most and the ones
## above and below curve back. This is the radius of that circle in pixels (smaller = more bend,
## 0 = straight, negative = bends the other way). The second column bends in proportion to its size.
@export var curve_radius := 900.0:
	set(value):
		curve_radius = value
		_restyle()
## How much the buttons tip to follow the curve (0 = level, 1 = pointing at the middle of the circle).
## Any number: bigger tips them more, negative tips them the other way.
@export var curve_tilt := 0.0:
	set(value):
		curve_tilt = value
		_restyle()
## What the buttons fade to the further they are from the middle.
@export var fade_color := Color.BLACK:
	set(value):
		fade_color = value
		_restyle()

@export_group("Sub menu buttons")
## The same settings as above, for the second column. They start out the same as the first column.
@export var sub_row_size := Vector2(280.0, 30.0):
	set(value):
		sub_row_size = value
		_restyle()
@export var sub_spacing := 100.0:
	set(value):
		sub_spacing = value
		_restyle()
@export var sub_font_size := 20:
	set(value):
		sub_font_size = value
		_restyle()
@export var sub_falloff := 0.14:
	set(value):
		sub_falloff = value
		_restyle()
@export var sub_min_scale := 0.2:
	set(value):
		sub_min_scale = value
		_restyle()
@export var sub_visible_range := 20.5:
	set(value):
		sub_visible_range = value
		_restyle()
@export var sub_fade_start := 5.4:
	set(value):
		sub_fade_start = value
		_restyle()
@export var sub_curve_radius := 900.0:
	set(value):
		sub_curve_radius = value
		_restyle()
@export var sub_curve_tilt := 0.0:
	set(value):
		sub_curve_tilt = value
		_restyle()
@export var sub_fade_color := Color.BLACK:
	set(value):
		sub_fade_color = value
		_restyle()

@export_group("Third menu buttons")
## The same settings again, for the third column (the multiplayer lobby options).
@export var sub2_row_size := Vector2(280.0, 30.0):
	set(value):
		sub2_row_size = value
		_restyle()
@export var sub2_spacing := 100.0:
	set(value):
		sub2_spacing = value
		_restyle()
@export var sub2_font_size := 20:
	set(value):
		sub2_font_size = value
		_restyle()
@export var sub2_falloff := 0.14:
	set(value):
		sub2_falloff = value
		_restyle()
@export var sub2_min_scale := 0.2:
	set(value):
		sub2_min_scale = value
		_restyle()
@export var sub2_visible_range := 20.5:
	set(value):
		sub2_visible_range = value
		_restyle()
@export var sub2_fade_start := 5.4:
	set(value):
		sub2_fade_start = value
		_restyle()
@export var sub2_curve_radius := 900.0:
	set(value):
		sub2_curve_radius = value
		_restyle()
@export var sub2_curve_tilt := 0.0:
	set(value):
		sub2_curve_tilt = value
		_restyle()
@export var sub2_fade_color := Color.BLACK:
	set(value):
		sub2_fade_color = value
		_restyle()

@export_group("Layout (the screen is 1920 x 1080)")
## Where the middle of each column is.
@export var main_centre := Vector2(640.0, 540.0):
	set(value):
		main_centre = value
		_restyle()
@export var sub_centre := Vector2(1210.0, 540.0):
	set(value):
		sub_centre = value
		_restyle()
## Where the middle of the third column is (the multiplayer menu's lobby options).
@export var sub2_centre := Vector2(1580.0, 540.0):
	set(value):
		sub2_centre = value
		_restyle()

@export_group("Arrow buttons")
## The round up / down buttons on the left.
@export var show_arrows := true:
	set(value):
		show_arrows = value
		_restyle()
## Width and height of each button.
@export var arrow_size := 76.0:
	set(value):
		arrow_size = value
		_restyle()
@export var arrow_fill_color := Color.WHITE:
	set(value):
		arrow_fill_color = value
		_restyle()
## The fill while the mouse is over the button or it is held down.
@export var arrow_hover_fill_color := Color.WHITE:
	set(value):
		arrow_hover_fill_color = value
		_restyle()
## Use the colour of the theme's button text for the outline and the arrow.
@export var arrow_use_theme_color := true:
	set(value):
		arrow_use_theme_color = value
		_restyle()
## The outline and arrow colour when the theme colour is not used.
@export var arrow_line_color := Color.BLACK:
	set(value):
		arrow_line_color = value
		_restyle()
@export var arrow_border_width := 3.0:
	set(value):
		arrow_border_width = value
		_restyle()
@export var arrow_hover_border_width := 5.0:
	set(value):
		arrow_hover_border_width = value
		_restyle()
## The size of the arrow itself, as a part of the circle's radius.
@export var arrow_symbol_size := 0.42:
	set(value):
		arrow_symbol_size = value
		_restyle()
## How thick the arrow's lines are on top of the border width.
@export var arrow_thickness := 1.0:
	set(value):
		arrow_thickness = value
		_restyle()
## How tall the arrow's point is (1 = a right angle, smaller = flatter).
@export var arrow_height := 0.5:
	set(value):
		arrow_height = value
		_restyle()
## Holding a button: seconds until it repeats, and the seconds between repeats.
@export var arrow_first_repeat := 0.4:
	set(value):
		arrow_first_repeat = value
		_restyle()
@export var arrow_repeat := 0.12:
	set(value):
		arrow_repeat = value
		_restyle()
## When the menu scrolls up, the up button strains upwards (and the down one downwards when it
## scrolls down): how far it is pulled (pixels, 0 = off), how long that takes, and how long it
## takes to spring back.
@export var arrow_strain_distance := 14.0:
	set(value):
		arrow_strain_distance = value
		_restyle()
@export var arrow_strain_out_time := 0.08:
	set(value):
		arrow_strain_out_time = value
		_restyle()
@export var arrow_strain_back_time := 0.45:
	set(value):
		arrow_strain_back_time = value
		_restyle()
## While it springs back it also wobbles left and right: how far (pixels, 0 = off) and how many swings.
@export var arrow_wobble_distance := 4.0:
	set(value):
		arrow_wobble_distance = value
		_restyle()
@export var arrow_wobble_swings := 3.0:
	set(value):
		arrow_wobble_swings = value
		_restyle()
## The x of the middle of the buttons and how far above / below the middle of the screen they sit.
@export var arrow_x := 170.0:
	set(value):
		arrow_x = value
		_restyle()
@export var arrow_offset_y := 210.0:
	set(value):
		arrow_offset_y = value
		_restyle()

@export_group("Focus")
## The colour columns are tinted with while you are in a menu to their right (white = no change).
@export var unfocused_color := Color(0.3, 0.3, 0.3):
	set(value):
		unfocused_color = value
		_update_focus()
## How long the darkening takes (seconds).
@export var unfocus_time := 0.2
## When you go into a sub menu it bounces to the right by this many pixels (0 = it doesn't) and
## springs back to where it was: how long it takes to go out, and to come back (seconds).
@export var bounce_offset := 30.0
@export var bounce_out_time := 0.1
@export var bounce_back_time := 0.5

const WHEEL_HEIGHT := 1000.0

## How long the second column takes to slide in / out (seconds).
const SLIDE_IN := 0.30
const SLIDE_OUT := 0.16
## Scrolling through the first column waits this long before the second column reacts.
const SETTLE_TIME := 0.12
## How see-through the cover picture gets while the second column is open (1 = not at all).
const COVER_DIMMED_ALPHA := 0.2

const SHEET_SCENE_PATH := "res://scenes/player_character_creator_scene.tscn"
const GM_SCENE_PATH := "res://scenes/GameMaster_scene.tscn"

## The nodes of the old menu that are removed when the new one starts.
const OLD_NODES := ["VBoxContainer", "ScrollContainerplayer", "ScrollContainergamemaster", "MarginContainer"]

var _main: MenuWheel
var _sub: MenuWheel
var _sub2: MenuWheel  # the third column
var _arrow_up: MenuArrowButton
var _arrow_down: MenuArrowButton
var _active: MenuWheel:  # the column the arrow buttons and the keyboard drive
	set(value):
		if _active == value:
			return
		_active = value
		_update_focus()
		# The sub menu that is now being controlled bounces to the right and back.
		if _sub != null and (value == _sub or value == _sub2):
			value.bounce(bounce_offset, bounce_out_time, bounce_back_time)
var _main_entries: Array = []  # what each button of the first column is / does
var _sub_entries: Array = []
var _sub2_entries: Array = []
var _sub2_id: String = ""
var _sub2_open: bool = false
var _slide2: Tween = null
var _sub_id: String = ""  # which list the second column is showing right now
var _sub_open: bool = false
var _slide: Tween = null
var _cover_tween: Tween = null
var _settle := Timer.new()

var _warning := AcceptDialog.new()
var _confirm := ConfirmationDialog.new()
var _confirm_action: Callable = Callable()

var lobby = null
var is_ready: bool = false


func _enter_tree() -> void:
	# The player can pick another save folder in the settings menu.
	if not GlobalFunctions.save_location_changed.is_connected(_on_save_location_changed):
		GlobalFunctions.save_location_changed.connect(_on_save_location_changed)


func _ready() -> void:
	for node_name in OLD_NODES:
		var old := get_node_or_null(node_name)
		if old != null:
			old.hide()
			old.queue_free()

	lobby = get_node_or_null("/root/Lobby")
	if lobby != null:
		lobby.status_changed.connect(_on_lobby_status)
		lobby.players_changed.connect(_lobby_changed)
	else:
		push_error("The Lobby autoload is missing. Add code/singleton/lobby.gd as an autoload named Lobby.")

	_build_main_entries()
	_build_ui()

	_settle.one_shot = true
	_settle.wait_time = SETTLE_TIME
	_settle.timeout.connect(_sync_sub)
	add_child(_settle)

	add_child(_warning)
	_confirm.confirmed.connect(func(): _confirm_action.call())
	add_child(_confirm)

	_sync_sub.call_deferred()


# ------------------------------------------------------------------ building the screen

func _build_ui() -> void:
	# (How the columns are layered on top of each other is set further down.)
	_sub2 = MenuWheel.new()
	_sub2.name = "SubMenu2"
	_style_sub2(_sub2)
	_sub2.position = _sub2_position(false)
	_sub2.visible = false
	add_child(_sub2)
	_sub2.item_activated.connect(_on_sub2_activated)
	_sub2.interacted.connect(func(): _active = _sub2)

	_sub = MenuWheel.new()
	_sub.name = "SubMenu"
	_style_sub(_sub)
	_sub.position = _sub_position(false)
	_sub.visible = false
	add_child(_sub)
	_sub.item_activated.connect(_on_sub_activated)
	_sub.interacted.connect(func(): _active = _sub)

	_main = MenuWheel.new()
	_main.name = "MainMenu"
	_style_main(_main)
	_main.position = main_centre - _main.size * 0.5
	add_child(_main)
	_main.selection_changed.connect(func(_index: int): _settle.start())
	_main.item_activated.connect(_on_main_activated)
	_main.interacted.connect(func(): _active = _main)
	var labels: Array = []
	for entry in _main_entries:
		labels.append({"text": entry["text"]})
	_main.set_items(labels)
	_active = _main

	# Layering: every column is drawn above the one to its left (so a sub menu is on top of the
	# menu it came from). The buttons inside a column use z_index 0 and 1, hence the steps of 2.
	_main.z_index = 0
	_sub.z_index = 2
	_sub2.z_index = 4
	for wheel in [_main, _sub, _sub2]:
		wheel.scrolled.connect(_on_scrolled)

	_arrow_up = MenuArrowButton.new()
	_arrow_up.name = "ScrollUp"
	_arrow_up.points_up = true
	add_child(_arrow_up)
	_arrow_up.step.connect(func(): _active.scroll_by(-1))

	_arrow_down = MenuArrowButton.new()
	_arrow_down.name = "ScrollDown"
	_arrow_down.points_up = false
	add_child(_arrow_down)
	_arrow_down.step.connect(func(): _active.scroll_by(1))

	_place_arrows()


## Gives the first column the look settings of "Buttons".
func _style_main(wheel: MenuWheel) -> void:
	_apply_style(wheel, row_size, spacing, font_size, falloff, min_scale, visible_range,
			fade_start, fade_color, curve_radius, curve_tilt)


## Gives a sub menu column the look settings of "Sub menu buttons".
func _style_sub(wheel: MenuWheel) -> void:
	_apply_style(wheel, sub_row_size, sub_spacing, sub_font_size, sub_falloff, sub_min_scale,
			sub_visible_range, sub_fade_start, sub_fade_color, sub_curve_radius, sub_curve_tilt)


## Gives the third column the look settings of "Third menu buttons".
func _style_sub2(wheel: MenuWheel) -> void:
	_apply_style(wheel, sub2_row_size, sub2_spacing, sub2_font_size, sub2_falloff, sub2_min_scale,
			sub2_visible_range, sub2_fade_start, sub2_fade_color, sub2_curve_radius, sub2_curve_tilt)


## Every column except the one in use is darkened.
func _update_focus() -> void:
	if _main == null or _sub == null or _sub2 == null:
		return
	_main.set_dimmed(_active != _main, unfocused_color, unfocus_time)
	_sub.set_dimmed(_active != _sub, unfocused_color, unfocus_time)
	_sub2.set_dimmed(_active != _sub2, unfocused_color, unfocus_time)


func _apply_style(wheel: MenuWheel, r_size: Vector2, r_spacing: float, r_font: int, r_falloff: float,
		r_min_scale: float, r_range: float, r_fade_start: float, r_fade_color: Color,
		r_radius: float, r_tilt: float) -> void:
	wheel.row_size = r_size
	wheel.spacing = r_spacing
	wheel.font_size = maxi(1, r_font)
	wheel.falloff = r_falloff
	wheel.min_scale = r_min_scale
	wheel.visible_range = r_range
	wheel.fade_start = r_fade_start
	wheel.fade_color = r_fade_color
	wheel.curve_radius = r_radius
	wheel.curve_tilt = r_tilt
	wheel.size = Vector2(r_size.x + 40.0, WHEEL_HEIGHT)


## Puts the arrow buttons where they belong and gives them their look settings.
## Any column scrolled: the arrow for that direction strains.
func _on_scrolled(steps: int) -> void:
	if steps < 0:
		_arrow_up.strain()
	elif steps > 0:
		_arrow_down.strain()


func _place_arrows() -> void:
	for arrow in [_arrow_up, _arrow_down]:
		arrow.visible = show_arrows
		arrow.button_size = arrow_size
		arrow.fill_color = arrow_fill_color
		arrow.hover_fill_color = arrow_hover_fill_color
		arrow.use_theme_color = arrow_use_theme_color
		arrow.line_color = arrow_line_color
		arrow.border_width = arrow_border_width
		arrow.hover_border_width = arrow_hover_border_width
		arrow.arrow_size = arrow_symbol_size
		arrow.arrow_thickness = arrow_thickness
		arrow.arrow_height = arrow_height
		arrow.first_repeat = arrow_first_repeat
		arrow.repeat = arrow_repeat
		arrow.strain_distance = arrow_strain_distance
		arrow.strain_out_time = arrow_strain_out_time
		arrow.strain_back_time = arrow_strain_back_time
		arrow.wobble_distance = arrow_wobble_distance
		arrow.wobble_swings = arrow_wobble_swings
	var half := arrow_size * 0.5
	_arrow_up.position = Vector2(arrow_x - half, main_centre.y - arrow_offset_y - half)
	_arrow_down.position = Vector2(arrow_x - half, main_centre.y + arrow_offset_y - half)


## Applies the settings again (they were changed while the menu is running).
func _restyle() -> void:
	if _main == null or _sub == null or _sub2 == null or _arrow_down == null:
		return
	_style_main(_main)
	_style_sub(_sub)
	_style_sub2(_sub2)
	_main.refresh_style()
	_sub.refresh_style()
	_sub2.refresh_style()
	_main.position = main_centre - _main.size * 0.5
	_sub.position = _sub_position(_sub_open and _sub.visible)
	_sub2.position = _sub2_position(_sub2_open and _sub2.visible)
	_place_arrows()


## Where the second column sits: out of the way behind the first column, or in its place.
func _sub_position(shown: bool) -> Vector2:
	var centre := sub_centre if shown else main_centre
	return centre - _sub.size * 0.5


## Where the third column sits: hidden behind the second column, or in its place.
func _sub2_position(shown: bool) -> Vector2:
	var centre := sub2_centre if shown else sub_centre
	return centre - _sub2.size * 0.5


# ------------------------------------------------------------------ the first column

## What the buttons of the first column are. "sub" names the list the second column shows for it;
## "action" is what a button without a list does when it is used.
func _build_main_entries() -> void:
	_main_entries = [
		{"text": "Character sheets", "sub": "sheets"},
		{"text": "GM screens", "sub": "screens"},
		{"text": "Multiplayer", "sub": "multiplayer"},
		{"text": "Delete a sheet", "sub": "delete_sheet"},
		{"text": "Delete a screen", "sub": "delete_screen"},
		{"text": "Resources", "sub": "resources"},
		{"text": "Open save folder", "action": _on_open_folder_pressed},
		{"text": "Settings", "action": _on_settings_pressed},
		{"text": "Exit", "action": _on_exit_pressed},
	]


func _on_main_activated(index: int) -> void:
	var entry: Dictionary = _main_entries[index]
	if entry.has("action"):
		entry["action"].call()
	elif _sub_open:
		_active = _sub  # a button with a list: go into the list


# ------------------------------------------------------------------ the second column

## Called a moment after the first column stops on a button: shows its list, or hides the column.
func _sync_sub() -> void:
	var id: String = _main_entries[_main.selected].get("sub", "")
	if id == "":
		_hide_sub()
	elif _sub_open and id == _sub_id:
		_refresh_sub()
	else:
		_show_sub(id)


func _show_sub(id: String) -> void:
	if id != "multiplayer":
		_hide_sub2()
	if _slide != null:
		_slide.kill()
	var swapping := _sub_open and _sub.visible
	_sub_open = true
	_slide = create_tween()
	if swapping:
		# The list that is there slides back first, then the new one comes in.
		_slide.tween_property(_sub, "position", _sub_position(false), SLIDE_OUT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_slide.parallel().tween_property(_sub, "modulate:a", 0.0, SLIDE_OUT)
	_slide.tween_callback(func():
		_sub_id = id
		_fill_sub(false)
		_sub.position = _sub_position(false)
		_sub.modulate.a = 0.0
		_sub.visible = true
	)
	_slide.tween_property(_sub, "position", _sub_position(true), SLIDE_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide.parallel().tween_property(_sub, "modulate:a", 1.0, SLIDE_IN)
	_slide.tween_callback(_sync_sub2)
	_dim_cover(true)


func _hide_sub() -> void:
	if not _sub_open:
		return
	_sub_open = false
	_hide_sub2()
	if _active == _sub or _active == _sub2:
		_active = _main
	if _slide != null:
		_slide.kill()
	_slide = create_tween()
	_slide.tween_property(_sub, "position", _sub_position(false), SLIDE_OUT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_slide.parallel().tween_property(_sub, "modulate:a", 0.0, SLIDE_OUT)
	_slide.tween_callback(func(): _sub.visible = false)
	_dim_cover(false)


# ------------------------------------------------------------------ the third column
## Only the multiplayer menu uses it: Invite friends / Ready up / Disconnect, which slide in to the
## right of Host / Join once there is a lobby to do something with.

## Which list the third column should show right now ("" = none).
func _wanted_sub2() -> String:
	if _sub_open and _sub_id == "multiplayer" and lobby != null and _in_lobby():
		return "lobby"
	return ""


func _in_lobby() -> bool:
	return lobby.is_active() or lobby.steam_lobby_id != 0


func _sync_sub2() -> void:
	var id := _wanted_sub2()
	if id == "":
		_hide_sub2()
	elif _sub2_open and id == _sub2_id:
		_fill_sub2(true)
	else:
		_show_sub2(id)


func _show_sub2(id: String) -> void:
	if _slide2 != null:
		_slide2.kill()
	_sub2_open = true
	_sub2_id = id
	_fill_sub2(false)
	_sub2.position = _sub2_position(false)
	_sub2.modulate.a = 0.0
	_sub2.visible = true
	_slide2 = create_tween()
	_slide2.tween_property(_sub2, "position", _sub2_position(true), SLIDE_IN).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_slide2.parallel().tween_property(_sub2, "modulate:a", 1.0, SLIDE_IN)


func _hide_sub2() -> void:
	if _sub2 == null or not _sub2_open:
		return
	_sub2_open = false
	if _active == _sub2:
		_active = _sub
	if _slide2 != null:
		_slide2.kill()
	_slide2 = create_tween()
	_slide2.tween_property(_sub2, "position", _sub2_position(false), SLIDE_OUT).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_slide2.parallel().tween_property(_sub2, "modulate:a", 0.0, SLIDE_OUT)
	_slide2.tween_callback(func(): _sub2.visible = false)


func _fill_sub2(keep_selection: bool) -> void:
	_sub2_entries = _sub2_entries_for(_sub2_id)
	_sub2.set_items(_sub2_entries.duplicate(true), keep_selection)


func _on_sub2_activated(index: int) -> void:
	var entry: Dictionary = _sub2_entries[index]
	if entry.has("action"):
		entry["action"].call()


func _sub2_entries_for(id: String) -> Array:
	match id:
		"lobby":
			return _lobby_entries()
	return []


## The cover picture (on the right) fades back while the second column is open.
func _dim_cover(dimmed: bool) -> void:
	var faded: Array = []
	var cover := get_node_or_null("SnSa4Cover") as CanvasItem
	if cover != null:
		faded.append(cover)
	# Anything else that wants to fade back with the cover (the slideshow does) is in this group.
	for node in get_tree().get_nodes_in_group(&"menu_fades_with_submenu"):
		if node is CanvasItem:
			faded.append(node)
	if _cover_tween != null:
		_cover_tween.kill()
	_cover_tween = create_tween().set_parallel(true)
	for item in faded:
		_cover_tween.tween_property(item, "modulate:a", COVER_DIMMED_ALPHA if dimmed else 1.0, 0.3)


## Fills the second column with the list for _sub_id.
func _fill_sub(keep_selection: bool) -> void:
	_sub_entries = _entries_for(_sub_id)
	_sub.set_items(_sub_entries.duplicate(true), keep_selection)


## Updates the list in place (a save was added, the lobby changed), unless the player is typing in it.
func _refresh_sub() -> void:
	if not _sub_open or not _sub.visible:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit and _sub.is_ancestor_of(focus):
		# Rebuilding now would take the keyboard away in the middle of a word.
		if not focus.focus_exited.is_connected(_refresh_sub):
			focus.focus_exited.connect(_refresh_sub, CONNECT_ONE_SHOT)
		return
	_fill_sub(true)


func _refresh_sub_if(id: String) -> void:
	if _sub_open and _sub_id == id:
		_refresh_sub()


func _on_sub_activated(index: int) -> void:
	var entry: Dictionary = _sub_entries[index]
	if entry.has("action"):
		entry["action"].call()


## The buttons of a list. Each is {"text", "action"} (or "kind": "label" / "input", see MenuWheel).
func _entries_for(id: String) -> Array:
	match id:
		"sheets":
			var list: Array = [{"text": "+ New sheet", "action": _on_add_a_sheet_pressed}]
			for save_name in GlobalFunctions.list_characters():
				list.append({"text": save_name, "action": _load_sheet.bind(save_name)})
			return list
		"screens":
			var list: Array = [{"text": "+ New screen", "action": _on_add_a_gm_screen_pressed}]
			for save_name in GlobalFunctions.list_gamemasters():
				list.append({"text": save_name, "action": _load_screen.bind(save_name)})
			return list
		"delete_sheet":
			var list: Array = []
			for save_name in GlobalFunctions.list_characters():
				list.append({"text": save_name, "action": _ask_delete.bind(true, save_name)})
			if list.is_empty():
				list.append({"text": "No saved sheets", "kind": "label"})
			return list
		"delete_screen":
			var list: Array = []
			for save_name in GlobalFunctions.list_gamemasters():
				list.append({"text": save_name, "action": _ask_delete.bind(false, save_name)})
			if list.is_empty():
				list.append({"text": "No saved screens", "kind": "label"})
			return list
		"resources":
			return [
				{"text": "Join the Discord!", "action": _on_join_the_discord_pressed},
				{"text": "Socials", "action": _on_socials_pressed},
				{"text": "Website", "action": _on_website_pressed},
			]
		"multiplayer":
			return _multiplayer_entries()
	return []


# ------------------------------------------------------------------ character sheets

## The loading is handed to the game root, so the screen fades to black first and the save and
## the scene are loaded while it is black (see Gameroot._switch_to).
func _load_sheet(save_name: String) -> void:
	get_parent()._switch_to(
		SHEET_SCENE_PATH,
		GlobalFunctions.load_character.bind(save_name),
		_show_warning.bind("That sheet could not be loaded.")
	)


func _on_add_a_sheet_pressed() -> void:
	get_parent()._switch_to(SHEET_SCENE_PATH, GlobalFunctions.new_character)


# ------------------------------------------------------------------ GM screens

func _load_screen(save_name: String) -> void:
	if not ResourceLoader.exists(GM_SCENE_PATH):
		_show_warning("The GM screen scene was not found.")
		return
	get_parent()._switch_to(
		GM_SCENE_PATH,
		GlobalFunctions.load_gamemaster.bind(save_name),
		_show_warning.bind("That GM screen could not be loaded.")
	)


func _on_add_a_gm_screen_pressed() -> void:
	if not ResourceLoader.exists(GM_SCENE_PATH):
		_show_warning("The GM screen scene was not found.")
		return
	get_parent()._switch_to(GM_SCENE_PATH, GlobalFunctions.new_gamemaster)


# ------------------------------------------------------------------ deleting

func _ask_delete(is_sheet: bool, save_name: String) -> void:
	_confirm.title = "Delete"
	_confirm.dialog_text = "Delete \"%s\" for good?" % save_name
	_confirm_action = _delete.bind(is_sheet, save_name)
	_confirm.popup_centered()


func _delete(is_sheet: bool, save_name: String) -> void:
	if is_sheet:
		GlobalFunctions.delete_character(save_name)
	else:
		GlobalFunctions.delete_gamemaster(save_name)
	_refresh_sub()


func _show_warning(text: String) -> void:
	_warning.dialog_text = text
	_warning.popup_centered()


# ------------------------------------------------------------------ links, folder, settings, exit

func _on_website_pressed() -> void:
	OS.shell_open("https://synesthesiasynthetica.com/")


func _on_socials_pressed() -> void:
	OS.shell_open("https://bsky.app/profile/kubotaproductions.bsky.social")


func _on_join_the_discord_pressed() -> void:
	OS.shell_open("https://discord.gg/4Mmxzm8sGX")


func _on_itch_io_pressed() -> void:
	OS.shell_open("https://kubota-productions.itch.io/sns")


func _on_drivethrurpg_pressed() -> void:
	OS.shell_open("https://www.drivethrurpg.com/en/product/504031/sns-1-7-synesthesia-synthetica.")


func _on_open_folder_pressed() -> void:
	var folder_path = ProjectSettings.globalize_path(GlobalFunctions.save_root)
	print("Opening save folder:", folder_path)
	OS.shell_open(folder_path)


func _on_settings_pressed() -> void:
	SettingsMenu.toggle(get_tree(), false)


func _on_exit_pressed() -> void:
	get_tree().quit()


func _on_save_location_changed() -> void:
	if _sub_open:
		_refresh_sub()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and _main != null:
		# Reload the lists when the player returns to the game (a save may have been added by hand).
		_refresh_sub()


# ------------------------------------------------------------------ multiplayer
## The lobby itself lives in the Lobby autoload (code/singleton/lobby.gd), so it survives leaving
## this menu. This part only shows it and passes the button presses on.

## The second column of the multiplayer menu: just Host and Join. What you can do once you are in
## a lobby (invite, ready up, disconnect) opens as a third column.
func _multiplayer_entries() -> Array:
	if lobby == null:
		return [{"text": "Lobby autoload missing", "kind": "label"}]
	var list: Array = [
		{"text": "Host", "action": _host_game},
		{"text": "Join", "action": _on_join_pressed},
	]
	# Only in debug builds (running from the editor): test the multiplayer on this PC, no Steam
	# or friend needed. Run two copies of the game, press "host" in one and "join" in the other.
	if OS.is_debug_build():
		list.append({"text": "TEST: host on this PC", "action": Callable(lobby, "debug_host_local")})
		list.append({"text": "TEST: join on this PC", "action": Callable(lobby, "debug_join_local")})
	return list


## The third column: what you can do while you are in a lobby.
func _lobby_entries() -> Array:
	if lobby == null:
		return []
	var list: Array = [
		{"text": str(lobby.status), "kind": "label"},
		{"text": "Invite friends", "action": _on_invite_pressed},
		{"text": "Ready! (press to undo)" if is_ready else "Ready up", "action": _on_ready_button_pressed},
		{"text": "Disconnect", "action": disconnect_from_game},
	]
	for id in lobby.players:
		list.append({"text": "%s (ID: %s)" % [lobby.players[id], id], "kind": "label"})
	return list


## The lobby, its status or its players changed.
func _on_lobby_status(text: String) -> void:
	if text.begins_with("Failed"):
		_show_warning(text)
	_lobby_changed()


func _lobby_changed() -> void:
	if _main != null:
		_sync_sub2()


func _host_game() -> void:
	if lobby == null:
		return
	if not lobby.steam_ready:
		_show_warning("Steam is not available, so a lobby can't be created.")
		return
	lobby.host_game()


## There is no way to join by typing something in: a friend invites you (or you join them from the
## Steam friends list), and the game joins their lobby. So Join opens the Steam friends overlay.
func _on_join_pressed() -> void:
	if lobby == null:
		return
	if not lobby.steam_ready or lobby.steam == null:
		_show_warning("Steam is not available, so a lobby can't be joined.")
		return
	lobby.steam.activateGameOverlay("friends")


func _on_invite_pressed() -> void:
	if lobby != null:
		lobby.invite_friends()


func _on_player_name_submitted(new_text: String) -> void:
	if lobby == null:
		return
	lobby.typed_name = new_text
	lobby.register_player()


func _on_ready_button_pressed() -> void:
	is_ready = not is_ready
	_lobby_changed()


# LEAVE THE LOBBY
func disconnect_from_game() -> void:
	if lobby != null:
		lobby.leave()
	is_ready = false
	_lobby_changed()


# ------------------------------------------------------------------ the keyboard

func _unhandled_key_input(event: InputEvent) -> void:
	if _main == null or not event.is_pressed():
		return
	if SettingsMenu._instance != null and is_instance_valid(SettingsMenu._instance):
		return  # the settings menu is open on top of this one
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return  # typing

	if event.is_action("ui_down"):
		_active.scroll_by(1)
	elif event.is_action("ui_up"):
		_active.scroll_by(-1)
	elif event.is_action("ui_accept"):
		if _active == _main:
			_on_main_activated_by_key()
		else:
			_active.activate_selected()
	elif event.is_action("ui_right"):
		if _sub_open and _sub.visible and _active == _main and not _sub.items.is_empty():
			_active = _sub
		elif _sub2_open and _sub2.visible and _active == _sub and not _sub2.items.is_empty():
			_active = _sub2
	elif event.is_action("ui_left"):
		if _active == _sub2:
			_active = _sub
		elif _active == _sub:
			_active = _main
	else:
		return
	get_viewport().set_input_as_handled()


func _on_main_activated_by_key() -> void:
	var entry: Dictionary = _main_entries[_main.selected]
	if entry.has("action"):
		entry["action"].call()
	elif _sub_open and _sub.visible:
		_active = _sub


# ------------------------------------------------------------------ leftovers of the old menu
## main_menu.tscn still has signal connections from the old buttons to these names. The buttons are
## removed when the menu starts, so these never run; they only keep the names valid. Once the old
## nodes are deleted from the scene (Scene dock), this whole block can be deleted too.

func host_game() -> void:
	_host_game()


func _on_ip_input_text_changed(_new_text: String) -> void:
	pass


func _on_player_name_input_text_submitted(new_text: String) -> void:
	_on_player_name_submitted(new_text)


func _on_load_a_sheet_pressed() -> void:
	pass


func _on_delete_a_sheet_pressed() -> void:
	pass


func _on_load_a_screen_pressed() -> void:
	pass


func _on_add_a_screen_pressed() -> void:
	_on_add_a_gm_screen_pressed()


func _on_delete_a_screen_2_pressed() -> void:
	pass
