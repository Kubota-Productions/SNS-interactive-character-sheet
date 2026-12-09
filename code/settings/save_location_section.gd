class_name SaveLocationSection
extends VBoxContainer
## The "Save location" part of the settings menu: shows the folder the sheets are saved in and
## lets the player pick another one. It builds itself:
##
##     add_child(SaveLocationSection.new())
##
## The real work (making the folders, moving the files) is GlobalFunctions.change_save_root().

const TEXT_WIDTH := 330.0

var _path_label: Label = null
var _note_label: Label = null
var _message_label: Label = null
var _default_button: Button = null


func _ready() -> void:
	add_theme_constant_override("separation", 4)

	var heading := Label.new()
	heading.text = "Save location"
	add_child(heading)

	_path_label = _small_label(Color(0.2, 0.2, 0.2))
	add_child(_path_label)

	_note_label = _small_label(Color(0.75, 0.1, 0.1))
	add_child(_note_label)

	var buttons := HBoxContainer.new()
	add_child(buttons)
	buttons.add_child(_button("Change...", _pick_folder))
	_default_button = _button("Default", _pick_default)
	buttons.add_child(_default_button)
	buttons.add_child(_button("Open", _open_folder))

	_message_label = _small_label(Color(0.2, 0.2, 0.2))
	add_child(_message_label)

	GlobalFunctions.save_location_changed.connect(_refresh)
	_refresh()


func _small_label(color: Color) -> Label:
	var label := Label.new()
	label.custom_minimum_size.x = TEXT_WIDTH
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	label.add_theme_font_size_override("font_size", 14)
	label.add_theme_color_override("font_color", color)
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	return button


func _refresh() -> void:
	_path_label.text = ProjectSettings.globalize_path(GlobalFunctions.save_root)
	_path_label.tooltip_text = _path_label.text

	var problem: String = GlobalFunctions.save_location_problem
	_note_label.visible = not problem.is_empty()
	_note_label.text = "Your chosen folder can't be used right now (%s). The normal folder is used until it works again." % problem

	_default_button.disabled = GlobalFunctions.is_default_save_root() and problem.is_empty()


func _show_message(text: String, is_error := false) -> void:
	_message_label.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1) if is_error else Color(0.1, 0.45, 0.1))
	_message_label.text = text


# ------------------------------------------------------------------ choosing a folder

func _pick_folder() -> void:
	var dialog := FileDialog.new()
	dialog.title = "Choose where to save your sheets"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.use_native_dialog = true  # the computer's own folder picker, where there is one
	dialog.current_dir = ProjectSettings.globalize_path(GlobalFunctions.save_root)
	dialog.dir_selected.connect(func(path: String):
		dialog.queue_free()
		_ask_what_to_do(path)
	)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.7)


func _pick_default() -> void:
	_ask_what_to_do(UserSettings.DEFAULT_SAVE_ROOT)


## Asks whether the existing sheets should come along, then makes the change.
func _ask_what_to_do(path: String) -> void:
	var folder := UserSettings.clean_path(path)
	if folder == GlobalFunctions.save_root and GlobalFunctions.save_location_problem.is_empty():
		_show_message("That is already the save folder.")
		return

	var problem := UserSettings.check_folder_usable(folder)
	if not problem.is_empty():
		_show_message(problem, true)
		return

	var count := GlobalFunctions.list_characters().size() + GlobalFunctions.list_gamemasters().size()
	if count == 0:
		_apply(folder, true)  # nothing to ask about
		return

	var dialog := ConfirmationDialog.new()
	dialog.title = "Change save location"
	dialog.dialog_text = "Save your sheets in:\n%s\n\nYou have %d saved sheet(s) and GM screen(s) in the current folder. Move them to the new folder too?" % [
		ProjectSettings.globalize_path(folder), count]
	dialog.ok_button_text = "Move them"
	dialog.cancel_button_text = "Cancel"
	dialog.add_button("Leave them here", false, "keep")
	dialog.confirmed.connect(func():
		dialog.queue_free()
		_apply(folder, true)
	)
	dialog.custom_action.connect(func(action: StringName):
		if action == &"keep":
			dialog.queue_free()
			_apply(folder, false)
	)
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered()


func _apply(folder: String, move_existing: bool) -> void:
	var result: Dictionary = GlobalFunctions.change_save_root(folder, move_existing)
	if not result["ok"]:
		_show_message(str(result["error"]), true)
		return

	var text := "Sheets are now saved in the new folder."
	if int(result["moved"]) > 0:
		text = "Moved %d file(s) to the new folder." % int(result["moved"])
	if int(result["failed"]) > 0:
		text += " %d file(s) could not be moved and are still in the old folder." % int(result["failed"])
	_show_message(text, int(result["failed"]) > 0)


func _open_folder() -> void:
	OS.shell_open(ProjectSettings.globalize_path(GlobalFunctions.save_root))
