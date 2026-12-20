class_name MapSetting
extends RefCounted
## The player's choice to show the 3D map or not (saved in user://settings.cfg with the other
## settings). Off means the map is not loaded at all, see map_slot.gd.
##
## In the settings menu, add the row (one line, in _add_extra_rows of settings.gd):
##     for node in [gap, SaveLocationSection.new(), MapSetting.Row.new(), keybinds_button]:

const SECTION := "display"
const KEY := "map_enabled"


## On unless the player turned it off.
static func enabled() -> bool:
	return bool(UserSettings.get_value(SECTION, KEY, true))


## Remembers the choice and tells every MapSlot, so the map loads or goes away right now.
static func set_enabled(on: bool, tree: SceneTree) -> void:
	UserSettings.set_value(SECTION, KEY, on)
	UserSettings.save()
	if tree != null:
		tree.call_group(MapSlot.GROUP, "refresh")


## The tick box for the settings menu.
class Row extends CheckBox:
	func _init() -> void:
		text = "Show the 3D map (turn off to save resources)"
		custom_minimum_size.x = 330.0
		autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	func _ready() -> void:
		set_pressed_no_signal(MapSetting.enabled())
		toggled.connect(func(on: bool) -> void: MapSetting.set_enabled(on, get_tree()))
