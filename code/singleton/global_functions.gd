extends Node
## Autoload "GlobalFunctions": owns the currently open character sheet / gamemaster screen
## and handles loading, autosaving, renaming, deleting and listing their save files.

## Sent after the player has picked another save folder (the main menu lists the sheets again).
signal save_location_changed

const SAVE_SUFFIX := "_savedata"
const SAVE_EXT := ".res"  # compact binary. Use ".tres" while debugging to get readable saves.
const AUTOSAVE_DELAY := 0.5  # seconds after the last edit
const MENU_SCENE := "res://scenes/main_menu.tscn"

## The folder that holds the "characters" and "gamemasters" folders. The player can change it in
## the settings menu (see change_save_root). "user://" is where saves have always been.
var save_root := UserSettings.DEFAULT_SAVE_ROOT
var character_dir := "user://characters/"
var gamemaster_dir := "user://gamemasters/"
## Not empty if the folder the player chose can't be used (a drive that is unplugged, say). The
## normal folder is used meanwhile, and the settings menu shows this text.
var save_location_problem := ""

## The sheet / screen currently open. The main menu sets these before switching scenes.
var character: CharacterSaveData = null
var gamemaster: GamemasterSaveData = null

var _leaving := false  # return_to_menu() is running

var _character_dirty := false
var _gamemaster_dirty := false
var _autosave_timer := Timer.new()


func _ready() -> void:
	# The player's settings: keys, sound and graphics. (The window is set up by game_root.gd.)
	Keybinds.setup()
	UserSettings.apply_audio()
	UserSettings.apply_graphics(get_tree())
	get_tree().node_added.connect(_on_node_added)  # every viewport that appears later gets them too

	_use_save_root(UserSettings.save_root())

	_autosave_timer.one_shot = true
	_autosave_timer.wait_time = AUTOSAVE_DELAY
	_autosave_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_autosave_timer.timeout.connect(flush)
	add_child(_autosave_timer)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		flush()


## Writes pending changes to disk right now. Call this before leaving a scene.
func flush() -> void:
	_autosave_timer.stop()
	if _character_dirty and character != null:
		_character_dirty = false
		_write(character, _path(character_dir, character.character_name))
	if _gamemaster_dirty and gamemaster != null:
		_gamemaster_dirty = false
		_write(gamemaster, _path(gamemaster_dir, gamemaster.gamemaster_name))


#region leaving a sheet
## Leaves the open sheet / GM screen and shows the main menu again (the settings menu's "Back to
## menu" button). It goes in steps, one frame apart, and prints a line for each step to the
## console and the log (user://logs/godot.log), so if the game ever dies here, the last line
## shows how far it got:
##   1. let go of the keyboard (a text box that still has it is part of what gets deleted),
##   2. save, 3. hide the floating windows (the dice window), 4. wait two frames,
##   5. have the game root swap the sheet for the menu, the same way the menu itself swaps in
##      the sheet. (This used to reload the whole game root, which also set the window mode
##      again and deleted the whole sheet in the middle of that.)
func return_to_menu() -> void:
	if _leaving:
		return
	_leaving = true
	var tree := get_tree()

	print("[back to menu] 1/5 letting go of the keyboard")
	for viewport in _all_viewports(tree):
		var focused: Control = viewport.gui_get_focus_owner()
		if focused != null:
			focused.release_focus()  # (a name that was being typed is applied here)

	print("[back to menu] 2/5 saving")
	flush()

	print("[back to menu] 3/5 hiding the floating windows")
	for viewport in _all_viewports(tree):
		if viewport is Window and viewport != tree.root:
			(viewport as Window).hide()

	print("[back to menu] 4/5 waiting for two frames")
	await tree.process_frame
	await tree.process_frame

	print("[back to menu] 5/5 switching to the menu")
	flush()  # (nothing, unless something was edited while waiting)
	var game_root := tree.current_scene
	if game_root != null and game_root.has_method("_switch_to") and ResourceLoader.exists(MENU_SCENE):
		game_root.call("_switch_to", MENU_SCENE)  # (a path: it is loaded after the fade-out)
	else:
		# (The sheet was started on its own, without the game root, for testing.)
		tree.change_scene_to_file("res://scenes/game_root.tscn")
	print("[back to menu] done")
	_leaving = false


## The main window and every floating (embedded) window in it, like the dice window.
func _all_viewports(tree: SceneTree) -> Array:
	var list: Array = [tree.root]
	if tree.root.has_method("get_embedded_subwindows"):
		list.append_array(tree.root.call("get_embedded_subwindows"))
	return list
#endregion


#region characters
func new_character() -> void:
	var sheet := CharacterSaveData.new()
	sheet.character_name = _unique_name(character_dir, "new_player")
	_set_character(sheet)  # no file is written until the first edit

func load_character(character_name: String) -> bool:
	var loaded := _load(_path(character_dir, character_name)) as CharacterSaveData
	if loaded == null:
		push_error("Could not load character '%s'." % character_name)
		return false
	loaded.character_name = character_name  # the filename wins if someone renamed it by hand
	_set_character(loaded)
	return true

## Renames the open character (and its file). Returns the name actually in effect,
## so a LineEdit can show it (it reverts if the name was empty or already taken).
func rename_character(new_name: String) -> String:
	var final_name := _rename_file(character_dir, character.character_name, new_name)
	if final_name != character.character_name:
		character.character_name = final_name
		character.emit_changed()
		flush()
	return final_name

func delete_character(character_name: String) -> void:
	if character != null and character.character_name == character_name:
		_character_dirty = false  # don't let a pending autosave resurrect it
		character = null
	DirAccess.remove_absolute(_path(character_dir, character_name))

func list_characters() -> PackedStringArray:
	return _list(character_dir)

func _set_character(sheet: CharacterSaveData) -> void:
	flush()  # write the previous sheet's pending edits first
	if character != null:
		character.changed.disconnect(_on_character_changed)
	character = sheet
	character.changed.connect(_on_character_changed)

func _on_character_changed() -> void:
	_character_dirty = true
	_autosave_timer.start()  # restarts the countdown, so typing is debounced
#endregion


#region gamemaster screens
func new_gamemaster() -> void:
	var screen := GamemasterSaveData.new()
	screen.gamemaster_name = _unique_name(gamemaster_dir, "new_story")
	_set_gamemaster(screen)

func load_gamemaster(gamemaster_name: String) -> bool:
	var loaded := _load(_path(gamemaster_dir, gamemaster_name)) as GamemasterSaveData
	if loaded == null:
		push_error("Could not load gamemaster screen '%s'." % gamemaster_name)
		return false
	loaded.gamemaster_name = gamemaster_name
	_set_gamemaster(loaded)
	return true

func rename_gamemaster(new_name: String) -> String:
	var final_name := _rename_file(gamemaster_dir, gamemaster.gamemaster_name, new_name)
	if final_name != gamemaster.gamemaster_name:
		gamemaster.gamemaster_name = final_name
		gamemaster.emit_changed()
		flush()
	return final_name

func delete_gamemaster(gamemaster_name: String) -> void:
	if gamemaster != null and gamemaster.gamemaster_name == gamemaster_name:
		_gamemaster_dirty = false
		gamemaster = null
	DirAccess.remove_absolute(_path(gamemaster_dir, gamemaster_name))

func list_gamemasters() -> PackedStringArray:
	return _list(gamemaster_dir)

func _set_gamemaster(screen: GamemasterSaveData) -> void:
	flush()
	if gamemaster != null:
		gamemaster.changed.disconnect(_on_gamemaster_changed)
	gamemaster = screen
	gamemaster.changed.connect(_on_gamemaster_changed)

func _on_gamemaster_changed() -> void:
	_gamemaster_dirty = true
	_autosave_timer.start()
#endregion


#region save location
func _on_node_added(node: Node) -> void:
	if node is SubViewport:
		UserSettings.apply_to_viewport(node as SubViewport)


func is_default_save_root() -> bool:
	return UserSettings.save_root() == UserSettings.DEFAULT_SAVE_ROOT


## Starts using a save folder (the folders inside it are made if they aren't there). If it can't be
## used, the normal folder is used instead and save_location_problem says why.
func _use_save_root(root: String) -> void:
	save_location_problem = ""
	if root != UserSettings.DEFAULT_SAVE_ROOT:
		save_location_problem = UserSettings.check_folder_usable(root)
		if not save_location_problem.is_empty():
			push_warning("Save folder '%s' can't be used (%s). Using the normal folder instead." % [root, save_location_problem])
			root = UserSettings.DEFAULT_SAVE_ROOT
	_set_dirs(root)


func _set_dirs(root: String) -> void:
	save_root = root
	character_dir = root.path_join("characters") + "/"
	gamemaster_dir = root.path_join("gamemasters") + "/"
	DirAccess.make_dir_recursive_absolute(character_dir)
	DirAccess.make_dir_recursive_absolute(gamemaster_dir)


## Makes `new_root` the folder the sheets are saved in. With move_existing, every sheet and GM
## screen in the old folder is moved there (a file whose name is already taken in the new folder
## comes along under a free name, so nothing is ever overwritten). Without it the old files stay
## where they are and the sheet that is open now is saved in the new folder from here on.
## Returns {"ok": bool, "error": String, "moved": int, "failed": int}.
func change_save_root(new_root: String, move_existing: bool) -> Dictionary:
	var result := {"ok": false, "error": "", "moved": 0, "failed": 0}
	new_root = UserSettings.clean_path(new_root)

	var problem := UserSettings.check_folder_usable(new_root)
	if not problem.is_empty():
		result["error"] = problem
		return result

	flush()  # whatever was typed a moment ago goes into the old folder first

	var old_characters := character_dir
	var old_gamemasters := gamemaster_dir
	var character_was_saved := character != null \
		and FileAccess.file_exists(_path(old_characters, character.character_name))
	var gamemaster_was_saved := gamemaster != null \
		and FileAccess.file_exists(_path(old_gamemasters, gamemaster.gamemaster_name))

	UserSettings.set_save_root(new_root)
	UserSettings.save()
	_set_dirs(new_root)
	save_location_problem = ""

	var same_place := old_characters == character_dir and old_gamemasters == gamemaster_dir
	if not same_place:
		if move_existing:
			var moved_characters := _move_saves(old_characters, character_dir, result)
			var moved_gamemasters := _move_saves(old_gamemasters, gamemaster_dir, result)
			# The sheet that is open keeps working: it follows its file, even if that got a new name.
			if character_was_saved and moved_characters.has(character.character_name):
				character.character_name = moved_characters[character.character_name]
			if gamemaster_was_saved and moved_gamemasters.has(gamemaster.gamemaster_name):
				gamemaster.gamemaster_name = moved_gamemasters[gamemaster.gamemaster_name]
		else:
			# The open sheet is saved in the new folder right away (under a free name, so it
			# can't replace a different sheet that has the same name there).
			if character_was_saved:
				character.character_name = _free_name(character_dir, character.character_name)
				_character_dirty = true
			if gamemaster_was_saved:
				gamemaster.gamemaster_name = _free_name(gamemaster_dir, gamemaster.gamemaster_name)
				_gamemaster_dirty = true
			flush()

	result["ok"] = true
	save_location_changed.emit()
	return result


## Moves every save from one folder to another. Returns {old name: name it has now}.
## A file is only deleted from the old folder after the copy is checked.
func _move_saves(from_dir: String, to_dir: String, result: Dictionary) -> Dictionary:
	var renamed := {}
	for old_name in _list(from_dir):
		var new_name := _free_name(to_dir, old_name)
		var source := _path(from_dir, old_name)
		var target := _path(to_dir, new_name)
		var copied := DirAccess.copy_absolute(source, target) == OK
		var size := _file_size(source)
		if copied and size >= 0 and size == _file_size(target):
			DirAccess.remove_absolute(source)
			renamed[old_name] = new_name
			result["moved"] += 1
		else:
			if copied:
				DirAccess.remove_absolute(target)  # (a copy that didn't come out right)
			result["failed"] += 1
	return renamed


func _file_size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	return -1 if file == null else file.get_length()


## `base`, or "base (2)", "base (3)"... whichever isn't used in the folder yet.
func _free_name(dir: String, base: String) -> String:
	if not _name_taken(dir, base):
		return base
	var n := 2
	while _name_taken(dir, "%s (%d)" % [base, n]):
		n += 1
	return "%s (%d)" % [base, n]
#endregion


#region file helpers
func _path(dir: String, save_name: String) -> String:
	return dir + save_name + SAVE_SUFFIX + SAVE_EXT

func _list(dir: String) -> PackedStringArray:
	var names := PackedStringArray()
	var suffix := SAVE_SUFFIX + SAVE_EXT
	for file_name in DirAccess.get_files_at(dir):
		if file_name.ends_with(suffix):
			names.append(file_name.trim_suffix(suffix))
	names.sort()
	return names

func _load(path: String) -> Resource:
	if not FileAccess.file_exists(path):
		return null
	# CACHE_MODE_IGNORE: always read a fresh copy from disk instead of a cached instance.
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)

func _write(resource: Resource, path: String) -> Error:
	# Save to a temp file, then rename over the real one, so a crash mid-write can't corrupt a save.
	var tmp_path := path.get_basename() + ".tmp." + path.get_extension()
	var err := ResourceSaver.save(resource, tmp_path)
	if err == OK:
		err = DirAccess.rename_absolute(tmp_path, path)
	if err != OK:
		push_error("Failed to save %s: %s" % [path, error_string(err)])
	return err

func _name_taken(dir: String, candidate: String, ignore: String = "") -> bool:
	for existing in _list(dir):
		if existing != ignore and existing.to_lower() == candidate.to_lower():
			return true
	return false

func _unique_name(dir: String, prefix: String) -> String:
	var n := 0
	while _name_taken(dir, "%s%d" % [prefix, n]):
		n += 1
	return "%s%d" % [prefix, n]

## Sanitises the new name and moves the file if it exists. Returns the name in effect afterwards.
func _rename_file(dir: String, old_name: String, new_name: String) -> String:
	var clean := new_name.strip_edges().validate_filename()
	if clean.is_empty() or clean == old_name:
		return old_name
	if _name_taken(dir, clean, old_name):
		push_warning("'%s' already exists." % clean)
		return old_name
	var old_path := _path(dir, old_name)
	if FileAccess.file_exists(old_path):
		if DirAccess.rename_absolute(old_path, _path(dir, clean)) != OK:
			return old_name
	return clean
#endregion
