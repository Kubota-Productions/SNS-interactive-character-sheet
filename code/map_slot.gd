class_name MapSlot
extends Control
## An empty place in a scene where the 3D map goes. The map is only loaded while the player has
## "Show the 3D map" ticked in the settings, so with it off the map costs nothing: its model and
## textures are not in memory and it is not drawn.
##
## A map that is instanced straight into a scene (the normal way) is loaded together with that scene
## and cannot be skipped. A MapSlot loads it by itself when it is wanted, and frees it again when
## it is not, even while the sheet is open (the settings menu tells every MapSlot).
##
## Use it in the PLAYER sheet scene. The GM scene keeps the map instanced as it is.
##
## Set up: put a Control in the scene where the map should be (the same position and size the
## map scene had), give it this script, and pick the map scene in "Scene Path". The map fills the
## slot.

const GROUP := &"map_slot"

## The map scene, for example res://scenes/3D_Map_Scene.tscn. (A path, not a scene reference: a
## reference would load the map together with this scene, which is exactly what this avoids.)
@export_file("*.tscn") var scene_path := ""
## On = the map is only loaded while the player has it turned on in the settings.
@export var respect_setting := true
## On = the map is a player's: the fog starts fully fogged and nothing can be revealed, even
## without a lobby. (Leave it on in the player sheet scene.)
@export var as_player := true
## Shown in the empty slot while the map is turned off. Leave empty for nothing.
@export var off_text := "The 3D map is turned off in the settings."

var _map: Control = null
var _notice: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # an empty slot must not block the mouse
	add_to_group(GROUP)
	refresh()


## Loads or frees the map to match the setting. Called by the settings menu when it changes.
func refresh() -> void:
	if not respect_setting or MapSetting.enabled():
		_load_map()
	else:
		_unload_map()


## The map's SubViewportContainer, or null while the map is not loaded.
func get_container() -> Control:
	if not is_instance_valid(_map):
		return null
	return _map.get_node_or_null("SubViewportContainer") as Control


func _load_map() -> void:
	if is_instance_valid(_map):
		return
	_clear_notice()
	if scene_path == "" or not ResourceLoader.exists(scene_path):
		push_error("MapSlot: Scene Path is empty or the scene is missing: '%s'." % scene_path)
		return
	var packed := load(scene_path) as PackedScene
	var map := packed.instantiate() as Control if packed != null else null
	if map == null:
		push_error("MapSlot: '%s' could not be loaded, or its root node is not a Control." % scene_path)
		return

	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if as_player:
		_make_players(map)
	add_child(map)
	_map = map

	# Tell the 2D camera about the new view (it keeps the keys and the wheel for the map over it).
	var container := get_container()
	if container != null:
		get_tree().call_group(&"main_camera_2d", "watch_container", container)


func _unload_map() -> void:
	if is_instance_valid(_map):
		_map.queue_free()  # its model and textures are freed with it
	_map = null
	_show_notice()


## Sets the Role of the fog of war to Player before the map starts.
func _make_players(map: Node) -> void:
	for node in map.find_children("*", "Node3D", true, false):
		var script: Script = node.get_script()
		if script != null and script.resource_path.get_file() == "fog_of_war.gd":
			node.set("role", 2)  # FogOfWar.Role.PLAYER


func _show_notice() -> void:
	if off_text == "" or _notice != null:
		return
	_notice = Label.new()
	_notice.text = off_text
	_notice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notice)


func _clear_notice() -> void:
	if _notice != null:
		_notice.queue_free()
		_notice = null
