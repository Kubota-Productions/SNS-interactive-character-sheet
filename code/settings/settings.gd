class_name SettingsMenu
extends Control
## The one settings screen for the whole game.
## Open or close it from anywhere with: SettingsMenu.toggle(get_tree())
##
## What the controls do is kept in UserSettings (saved to user://settings.cfg and applied when
## the game starts). The keybind window and the save location part are built in code, so
## settings.tscn didn't have to change: see keybinds_panel.gd and save_location_section.gd.

const SCENE_PATH := "res://scenes/settings.tscn"  # loaded at runtime: preloading it here would be a cyclic reference

static var _instance: SettingsMenu = null

## Set by toggle() before the menu enters the tree. The main menu hides the button.
var show_back_to_menu := true

@onready var ui_volume_slider: HSlider = %UIVolume
@onready var back_to_menu_button: Button = get_node_or_null("%BackToMenuButton")

# Found by name, so the scene layout can be rearranged without breaking anything here.
@onready var master_slider: HSlider = find_child("volume", true, false) as HSlider
@onready var mute_check: CheckBox = find_child("Mute", true, false) as CheckBox
@onready var fullscreen_check: CheckBox = find_child("Fullscreen", true, false) as CheckBox
@onready var resolution_option: OptionButton = find_child("Resolutions", true, false) as OptionButton
@onready var graphics_option: OptionButton = find_child("Graphics", true, false) as OptionButton

var _save_timer: Timer = null
var _graphics_hint: Label = null
var _keybinds_panel: KeybindsPanel = null


## Opens the settings menu, or closes it if it's already open.
static func toggle(tree: SceneTree, with_back_button: bool = true) -> void:
	if is_instance_valid(_instance):
		_instance.queue_free()
		return

	var menu := (load(SCENE_PATH) as PackedScene).instantiate() as SettingsMenu
	menu.show_back_to_menu = with_back_button

	# Own CanvasLayer so the sheet's Camera2D pan/zoom can't move or scale the menu.
	var layer := CanvasLayer.new()
	layer.layer = 100
	layer.add_child(menu)
	menu.tree_exited.connect(func():
		if is_instance_valid(layer):
			layer.queue_free()
	)
	tree.root.add_child(layer)
	_instance = menu


func _ready() -> void:
	if back_to_menu_button:
		back_to_menu_button.visible = show_back_to_menu

	# Changes are written a moment after the last one (a slider sends many), and when the menu closes.
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.5
	_save_timer.timeout.connect(_write_settings)
	add_child(_save_timer)

	_setup_sound()
	_setup_display()
	_setup_graphics()
	_add_extra_rows()


func _exit_tree() -> void:
	if _instance == self:
		_instance = null
	_write_settings()


func _save_soon() -> void:
	_save_timer.start()


func _write_settings() -> void:
	UserSettings.save()


#region sound
func _setup_sound() -> void:
	# This scene is re-created every time the menu opens, so start from the real volumes.
	if master_slider:
		master_slider.min_value = 0.0
		master_slider.max_value = 1.0
		master_slider.step = 0.01
		master_slider.set_value_no_signal(UserSettings.bus_volume(UserSettings.MASTER_BUS))
	if mute_check:
		mute_check.set_pressed_no_signal(AudioServer.is_bus_mute(AudioServer.get_bus_index(UserSettings.MASTER_BUS)))

	ui_volume_slider.min_value = 0.0
	ui_volume_slider.max_value = 1.0
	ui_volume_slider.step = 0.01
	if AudioServer.get_bus_index(UserSettings.UI_BUS) != -1:
		ui_volume_slider.set_value_no_signal(UserSettings.bus_volume(UserSettings.UI_BUS))
	else:
		push_warning("No '%s' audio bus found. Add it in the Audio tab." % UserSettings.UI_BUS)

	ui_volume_slider.value_changed.connect(_on_ui_volume_changed)
	ui_volume_slider.drag_ended.connect(_on_ui_volume_drag_ended)


func _on_ui_volume_changed(value: float) -> void:
	UserSettings.set_ui_volume(value)
	_save_soon()


func _on_ui_volume_drag_ended(_value_changed: bool) -> void:
	UISounds.play_click()  # lets the player hear the new level when they let go
#endregion


#region window
func _setup_display() -> void:
	var fullscreen := UserSettings.is_fullscreen_now()
	if fullscreen_check:
		fullscreen_check.set_pressed_no_signal(fullscreen)
	if resolution_option:
		_disable_resolutions_bigger_than_the_screen()
		# In fullscreen the list shows the window size that comes back when fullscreen is left.
		if fullscreen:
			_show_resolution(UserSettings.windowed_size() if UserSettings.has_windowed_size() else Vector2i.ZERO)
		else:
			_show_resolution(DisplayServer.window_get_size())


## "2560x1440" -> Vector2i(2560, 1440). (Vector2i.ZERO if the text isn't a size.)
func _parse_resolution(text: String) -> Vector2i:
	var parts := text.to_lower().split("x")
	if parts.size() != 2 or not parts[0].strip_edges().is_valid_int() or not parts[1].strip_edges().is_valid_int():
		return Vector2i.ZERO
	return Vector2i(parts[0].strip_edges().to_int(), parts[1].strip_edges().to_int())


func _disable_resolutions_bigger_than_the_screen() -> void:
	var screen := DisplayServer.screen_get_size(DisplayServer.window_get_current_screen())
	for i in resolution_option.item_count:
		var dims := _parse_resolution(resolution_option.get_item_text(i))
		resolution_option.set_item_disabled(i, dims.x > screen.x or dims.y > screen.y)


## Selects the matching entry of the list (adding one if the window has an unusual size).
func _show_resolution(dims: Vector2i) -> void:
	if dims == Vector2i.ZERO:
		resolution_option.select(-1)
		return
	for i in resolution_option.item_count:
		if _parse_resolution(resolution_option.get_item_text(i)) == dims:
			resolution_option.select(i)
			return
	resolution_option.add_item("%dx%d" % [dims.x, dims.y])
	resolution_option.select(resolution_option.item_count - 1)


#region signals connected in settings.tscn
func _on_volume_value_changed(value: float) -> void:
	UserSettings.set_master_volume(value)
	_save_soon()


func _on_mute_toggled(toggled_on: bool) -> void:
	UserSettings.set_muted(toggled_on)
	_save_soon()


func _on_resolutions_item_selected(index: int) -> void:
	var dims := _parse_resolution(resolution_option.get_item_text(index))
	if dims == Vector2i.ZERO:
		return
	if fullscreen_check:
		fullscreen_check.set_pressed_no_signal(false)  # picking a size means a window
	UserSettings.set_windowed_size(dims)
	_save_soon()


func _on_fullscreen_toggled(toggled_on: bool) -> void:
	UserSettings.set_fullscreen(toggled_on)
	if resolution_option:
		_show_resolution(UserSettings.windowed_size() if (not toggled_on or UserSettings.has_windowed_size()) else Vector2i.ZERO)
	_save_soon()


func _on_graphics_item_selected(index: int) -> void:
	var level := graphics_option.get_item_id(index)
	UserSettings.set_quality(level, get_tree())
	_show_graphics_hint(level)
	_save_soon()


func _on_exit_button_pressed() -> void:
	queue_free()


func _on_back_to_menu_button_pressed() -> void:
	queue_free()  # this menu
	GlobalFunctions.return_to_menu()  # saves first, then swaps the sheet for the menu
#endregion
#endregion


#region graphics
func _setup_graphics() -> void:
	if graphics_option == null:
		return
	var level := UserSettings.quality()
	var index := graphics_option.get_item_index(level)
	graphics_option.select(index if index >= 0 else level)


func _show_graphics_hint(level: int) -> void:
	if _graphics_hint != null:
		_graphics_hint.text = UserSettings.quality_hint(level)
#endregion


#region rows added in code
## The graphics hint, the save location and the keybinds button go in the menu's column, just
## above the empty line in front of "Back to menu".
func _add_extra_rows() -> void:
	var column: Control = null
	if graphics_option != null:
		column = graphics_option.get_parent() as Control
	if column == null:
		push_warning("Settings: could not find the column of the menu, so the extra settings are not shown.")
		return

	_graphics_hint = Label.new()
	_graphics_hint.custom_minimum_size.x = 330.0
	_graphics_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_graphics_hint.add_theme_font_size_override("font_size", 14)
	_graphics_hint.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	_show_graphics_hint(UserSettings.quality())
	column.add_child(_graphics_hint)
	column.move_child(_graphics_hint, graphics_option.get_index() + 1)  # right below the drop-down

	# The rest goes in front of the empty line (or the "Back to menu" button).
	var spot := column.get_child_count()
	var filler := find_child("Empty_Label", true, false)
	if filler != null and filler.get_parent() == column:
		spot = filler.get_index()
	elif back_to_menu_button != null and back_to_menu_button.get_parent() == column:
		spot = back_to_menu_button.get_index()

	var keybinds_button := Button.new()
	keybinds_button.text = "Keybinds..."
	keybinds_button.pressed.connect(_open_keybinds)

	var gap := Control.new()
	gap.custom_minimum_size.y = 8.0
	for node in [gap, SaveLocationSection.new(), MapSetting.Row.new(), keybinds_button]:
		column.add_child(node)
		column.move_child(node, spot)
		spot += 1


func _open_keybinds() -> void:
	if is_instance_valid(_keybinds_panel):
		return
	_keybinds_panel = KeybindsPanel.new()
	add_child(_keybinds_panel)  # last child: drawn on top of the rest of the menu
#endregion
