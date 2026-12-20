extends Node2D
## Free-floating notes on a screen, each with a title. Used on the GM screen and on the player's
## character sheet.
##
## GM screen: add it to the scene with these lines:
##     var notes = load("res://code/gamemasterscreen-scripts/gm_notes.gd")
##     if notes != null:
##         add_child(notes.new())
## Player sheet: the same, but say whose save file the notes go in, before adding:
##     var board = notes.new()
##     board.source = "character"
##     add_child(board)
##
##   * "+ Add note" (top left of the screen) makes a note in the middle of what the camera shows.
##   * Drag a note by its title or frame to move it. The round button expands / reduces it
##     (reduced, only the title is left).
##   * Double click the title to rename it. Enter (or clicking anywhere else) finishes.
##   * Right click a note for "Delete note".
## The notes are kept in the open save file (GamemasterSaveData.notes or CharacterSaveData.notes), so
## they come back with the story / the character. They are never sent to anyone else: a player's
## notes are not part of what the GM sees of the sheet.

const NoteScript := preload("res://code/gamemasterscreen-scripts/gm_note.gd")
## The game's own theme (the same one the notes use), so the button and the menu match.
const THEME_PATH := "res://assets/imagefiles/UI/main_menu.tres"

## Whose save file the notes go in: "gamemaster" (the GM screen) or "character" (the player sheet).
## Set it before the node is added to the scene.
var source: String = "gamemaster"
## Where the "+ Add note" button sits on the screen.
var button_position := Vector2(12.0, 8.0)

var _next_id: int = 1
var _dragging = null  # the note being dragged
var _drag_offset := Vector2.ZERO
var _loading: bool = false
var _menu: PopupMenu
var _menu_note = null


func _ready() -> void:
	name = "GMNotes"
	set_process(false)  # only needed while a note is being dragged

	var layer := CanvasLayer.new()
	layer.name = "NotesButtonLayer"
	layer.layer = 20
	add_child(layer)
	var add_button := Button.new()
	add_button.text = "+ Add note"
	add_button.focus_mode = Control.FOCUS_NONE
	if ResourceLoader.exists(THEME_PATH):
		add_button.theme = load(THEME_PATH) as Theme
	add_button.position = button_position
	add_button.pressed.connect(_add_note)
	layer.add_child(add_button)

	_menu = PopupMenu.new()
	if ResourceLoader.exists(THEME_PATH):
		_menu.theme = load(THEME_PATH) as Theme
	_menu.add_item("Delete note", 0)
	_menu.id_pressed.connect(_on_menu_pressed)
	add_child(_menu)

	_load_notes()


# ------------------------------------------------------------------ the notes

## The open save data the notes live in (null if there is none).
func _data():
	return GlobalFunctions.get(source)


func _all_notes() -> Array:
	var found: Array = []
	for child in get_children():
		if child is Control and child.has_method("part_at"):
			found.append(child)
	return found


func _load_notes() -> void:
	var gm = _data()
	if gm == null:
		return
	if not ("notes" in gm):
		push_warning("Notes: the %s save data has no 'notes' yet, so notes can't be saved. Add the notes field to its resource script." % source)
		return
	_loading = true
	for data in gm.notes:
		if data is Dictionary:
			_spawn(data)
	_loading = false


func _spawn(data: Dictionary) -> Control:
	var note: Control = NoteScript.new()
	note.setup(data)
	if note.note_id <= 0:
		note.note_id = _next_id
	_next_id = maxi(_next_id, note.note_id + 1)
	note.changed.connect(_save)
	add_child(note)
	return note


func _add_note() -> void:
	# The middle of what the camera is showing now.
	var centre := get_canvas_transform().affine_inverse() * (get_viewport_rect().size * 0.5)
	var spot := (centre - NoteScript.EXPANDED_SIZE * 0.5).round()
	var note := _spawn({"title": "New note", "expanded": true, "x": spot.x, "y": spot.y})
	_save()
	note.begin_title_edit.call_deferred()  # so the title can be typed right away


func _delete_note(note: Control) -> void:
	if note == _dragging:
		_dragging = null
	note.queue_free()
	_save.call_deferred()  # after the note is really gone


func _on_menu_pressed(id: int) -> void:
	if id == 0 and _menu_note != null and is_instance_valid(_menu_note):
		_delete_note(_menu_note)
	_menu_note = null


func _save() -> void:
	if _loading:
		return
	var gm = _data()
	if gm == null or not gm.has_method("set_notes"):
		return
	var list: Array = []
	for note in _all_notes():
		if not note.is_queued_for_deletion():
			list.append(note.to_dict())
	gm.set_notes(list)  # child order = the order they overlap, so that is kept too


# ------------------------------------------------------------------ mouse

## Runs before the camera and the GUI see the mouse. A click on a note's frame, title or round
## button is used up here, so the camera doesn't scroll while a note is being moved. Clicks on the
## text box, or anywhere that isn't a note, are left alone.
func _input(event: InputEvent) -> void:
	if _dragging != null:
		if event is InputEventMouseMotion:
			_dragging.position = (get_global_mouse_position() - _drag_offset).round()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_dragging = null
			_save()
			get_viewport().set_input_as_handled()
		return

	var button := event as InputEventMouseButton
	if button == null or not button.pressed or button.alt_pressed:
		return  # (Alt + drag is the camera's)
	if button.button_index != MOUSE_BUTTON_LEFT and button.button_index != MOUSE_BUTTON_RIGHT:
		return

	var mouse := get_global_mouse_position()
	var note = null  # the topmost note under the mouse
	var notes := _all_notes()
	for i in range(notes.size() - 1, -1, -1):
		if notes[i].visible and notes[i].part_at(mouse) != NoteScript.Part.NONE:
			note = notes[i]
			break
	var part: int = note.part_at(mouse) if note != null else NoteScript.Part.NONE

	# A title being typed in is finished by a click anywhere else.
	for other in notes:
		if other.is_editing_title() and not (other == note and part == NoteScript.Part.FREE):
			other.finish_title_edit()

	if note == null:
		return

	# Something else is on top of the note here (the settings menu, a button): not ours.
	var hovered := get_viewport().gui_get_hovered_control()
	if hovered != null and hovered != note and not note.is_ancestor_of(hovered):
		return

	move_child(note, -1)  # the clicked note goes on top of the others
	if part == NoteScript.Part.FREE:
		return  # the text box handles its own click

	# From here the click is ours. Let go of any text box that has the keyboard.
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null:
		focus.release_focus()
	get_viewport().set_input_as_handled()

	if button.button_index == MOUSE_BUTTON_RIGHT:
		_open_menu(note)
	elif part == NoteScript.Part.CIRCLE:
		note.toggle()
	elif button.double_click and note.is_over_title(mouse):
		note.begin_title_edit()
	else:
		_dragging = note
		_drag_offset = mouse - note.position
		set_process(true)


func _process(_delta: float) -> void:
	# If the mouse button was let go while the game wasn't watching, stop dragging.
	if _dragging != null and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_dragging = null
		_save()
	if _dragging == null:
		set_process(false)


func _open_menu(note: Control) -> void:
	_menu_note = note
	var spot := Vector2i(get_viewport().get_mouse_position())
	if not get_viewport().is_embedding_subwindows():
		spot += get_window().position
	_menu.popup(Rect2i(spot, Vector2i.ZERO))
