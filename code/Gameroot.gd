extends Node2D

const MENU_SCENE := "res://scenes/main_menu.tscn"

var current_scene: Node = null
var _switching := false

func _ready() -> void:
	_show(load(MENU_SCENE))
	UserSettings.apply_window()  # fullscreen, unless the player picked a window in the settings
	SceneFader.fade_in()  # the game starts from black


## Swaps the screen: fades to black FIRST, then does the heavy work (loading the save and the
## scene) while the screen is black, then fades in. So call this BEFORE loading anything, and
## pass the work in instead of doing it yourself:
##
##   scene    a PackedScene, or the path of one (a path is loaded after the fade-out)
##   prepare  optional Callable, run while the screen is black. It can return false to cancel
##            the switch (no return value counts as fine). Load the save in here.
##   on_fail  optional Callable, called after the fade-in if prepare said no or the scene
##            could not be loaded (the menu uses it to show its warning)
func _switch_to(scene: Variant, prepare: Callable = Callable(), on_fail: Callable = Callable()) -> void:
	if _switching:
		return
	_switching = true

	await SceneFader.fade_out()
	# One frame, so the black really is on screen before the work below freezes the game.
	await get_tree().process_frame

	var worked := true
	if prepare.is_valid():
		var result: Variant = prepare.call()
		worked = result == null or bool(result)

	var packed: PackedScene = null
	if worked:
		packed = scene as PackedScene if scene is PackedScene else load(str(scene)) as PackedScene

	if packed == null:
		push_error("Could not switch screens (the save or the scene would not load), staying on the current screen.")
		await SceneFader.fade_in()
		_switching = false
		if on_fail.is_valid():
			on_fail.call()
		return

	_show(packed)
	# Setting up the new scene can freeze the game for a moment. Wait it out under the black, so
	# the fade-in is not cut short by it.
	await get_tree().process_frame
	await get_tree().process_frame
	await SceneFader.fade_in()
	_switching = false


func _show(scene: PackedScene) -> void:
	if current_scene:
		current_scene.queue_free()
	current_scene = scene.instantiate()
	add_child(current_scene)
