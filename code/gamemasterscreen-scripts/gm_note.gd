extends Control
## One note on the GM screen.
##
## EXPANDED: a round button in the corner (arrow pointing into the corner = "reduce"), the title
##           next to it, a line under the title, and the note's text below. The note grows and
##           shrinks by itself to fit the text.
## REDUCED:  just the round button (arrow pointing both ways = "expand") and the title in a rounded
##           outline.
##
## The look comes from two themes: main_menu.tres (the game's own, the one the settings menu and the
## dice panels use) and then notes_style.tres on top of it, so notes_style.tres only has to hold what
## is different for notes. Things it can set:
##   * font size: "default_font_size", or font_size under TextEdit (the text) / LineEdit (the title)
##   * font and colour: font / font_color under TextEdit, LineEdit or Label
##   * the box: the Panel type's "panel" style
## (Anything it leaves out comes from main_menu.tres.)
##
## This script only draws the note and keeps its title and text. Moving it around, clicking the
## round button and the right-click menu are handled by gm_notes.gd, which owns all the notes
## (it has to, so a click on a note is never also used to scroll the camera behind it).

## Something about the note changed (title, text, open/closed). gm_notes.gd saves when it hears this.
signal changed

## What a point on the note is. (Used by gm_notes.gd.)
enum Part {
	NONE,    # not on the note
	CIRCLE,  # the round expand / reduce button
	RESIZE,  # the right edge: drag it to make the note wider or thinner
	DRAG,    # the frame or the title: grab it to move the note
	FREE,    # the text box, or the title while it is being typed in: it deals with the click itself
}

## The game's own theme, and the notes' own style on top of it. If notes_style.tres isn't at
## NOTES_STYLE_PATH, the project is searched for a file with that name.
const THEME_PATH := "res://assets/imagefiles/UI/main_menu.tres"
const NOTES_STYLE_FILE := "notes_style.tres"
const NOTES_STYLE_PATH := "res://assets/imagefiles/UI/" + NOTES_STYLE_FILE

# ---- sizes (the colours, fonts, font sizes and box come from the themes)
## Used only if no theme says what size the writing is.
const FALLBACK_TITLE_SIZE := 14
const FALLBACK_BODY_SIZE := 12
## An expanded note is this wide until it is resized; how tall it is depends on its text.
const EXPANDED_WIDTH := 380.0
## How thin and how wide a note can be made.
const MIN_WIDTH := 140.0
const MAX_WIDTH := 1400.0
## How wide the grabbable strip on the right edge is.
const RESIZE_GRAB := 10.0
## About the size of a new, empty expanded note (used to centre a new note on the screen).
const EXPANDED_SIZE := Vector2(380, 140)
## The text area is never shorter than this, so an empty note isn't a thin strip.
const MIN_BODY_HEIGHT := 60.0
const COLLAPSED_MIN_WIDTH := 120.0

# ---- layout (everything follows CIRCLE_SIZE)
const CIRCLE_SIZE := 32.0
const CIRCLE_CENTRE := Vector2(CIRCLE_SIZE * 0.5 + 2.0, CIRCLE_SIZE * 0.5 + 2.0)  # top-left corner
const LINE_Y := CIRCLE_SIZE + 2.0  # the line under the title: the bottom of the circle, and where the text starts
const SPINE_X := CIRCLE_CENTRE.x  # the left side of the box (the middle of the circle)
const HEADER_HEIGHT := CIRCLE_SIZE + 4.0

static var _notes_style: Theme = null
static var _searched := false
static var _shared_theme: Theme = null  # make_theme() builds it once, every note shares it

var note_id: int = 0
var title: String = "New note"
var expanded: bool = true
## How wide the expanded note is, set by dragging its right edge. It is kept when the note is
## reduced and expanded again. 0 = not resized yet (EXPANDED_WIDTH). A reduced note is always only
## as wide as its title needs.
var note_width: float = 0.0
## A read-only note is a player's note shown on the GM screen: nothing can be typed or moved, but
## the round button still reduces / expands it (only on this screen, the player's note is not touched).
var read_only: bool = false

var _theme: Theme = null
var _ink := Color.BLACK  # the title's colour
var _body_ink := Color.BLACK  # the text's colour
var _paper := Color.WHITE
var _line_width := 2.0
var _box: StyleBox = null  # the note's box (the Panel style)
var _pill: StyleBox = null  # the same box with fully round ends, for the reduced note
var _title_font: Font = null
var _body_font: Font = null
var _title_size: int = FALLBACK_TITLE_SIZE
var _body_size: int = FALLBACK_BODY_SIZE

var _title_edit: LineEdit
var _body: TextEdit


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_theme = make_theme()
	theme = _theme  # so anything added to the note inherits it too
	_read_theme()

	_title_edit = LineEdit.new()
	_title_edit.name = "Title"
	_title_edit.editable = false  # a double click turns typing on
	_title_edit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_edit.context_menu_enabled = false
	_title_edit.max_length = 60
	_title_edit.placeholder_text = "Title"
	_title_edit.text_changed.connect(_on_title_text_changed)
	_title_edit.text_submitted.connect(_on_title_submitted)
	_title_edit.focus_exited.connect(_finish_title_edit)
	add_child(_title_edit)

	_body = TextEdit.new()
	_body.name = "Text"
	_body.placeholder_text = "Write your note here..."
	_body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_body.scroll_fit_content_height = true  # the text box is as tall as its text, no scrolling
	_body.text_changed.connect(func(): changed.emit())
	# Fires when the text box needs a different height (text typed, or wrapped differently).
	_body.minimum_size_changed.connect(_relayout)
	add_child(_body)

	_apply_style()
	_title_edit.text = title
	_relayout()


func _ready() -> void:
	_relayout()


## Fills the note from a saved dictionary (see to_dict).
func setup(data: Dictionary) -> void:
	note_id = int(data.get("id", 0))
	title = str(data.get("title", "New note"))
	expanded = bool(data.get("expanded", true))
	note_width = _clean_width(data.get("w", 0.0))
	position = Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
	_title_edit.text = title
	_body.text = str(data.get("text", ""))
	_relayout()


## Turns the note into a read-only copy (see read_only).
func make_read_only() -> void:
	read_only = true
	_body.editable = false
	_body.focus_mode = Control.FOCUS_NONE
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.context_menu_enabled = false
	mouse_filter = Control.MOUSE_FILTER_STOP  # so a click on the round button reaches _gui_input


## Shows the player's latest version of the note. `follow_expanded` is false when only the text
## changed, so a note the GM reduced on their own screen stays reduced while the player types.
func show_data(data: Dictionary, follow_expanded: bool, new_position: Vector2) -> void:
	var new_title := str(data.get("title", ""))
	if new_title != title:
		title = new_title
		_title_edit.text = title
	var new_text := str(data.get("text", ""))
	if _body.text != new_text:
		_body.text = new_text
	if follow_expanded:
		expanded = bool(data.get("expanded", true))
	note_width = _clean_width(data.get("w", 0.0))
	position = new_position
	_relayout()


func _gui_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion != null:
		# The arrow turns into a left-right arrow over the edge that can be dragged.
		var on_edge := _part_at_local(motion.position) == Part.RESIZE
		mouse_default_cursor_shape = Control.CURSOR_HSIZE if on_edge else Control.CURSOR_ARROW
		return
	if not read_only:
		return
	var button := event as InputEventMouseButton
	if button != null and button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
		if button.position.distance_to(CIRCLE_CENTRE) <= CIRCLE_SIZE * 0.5 + 3.0:
			toggle()
			accept_event()


## What gets saved in the GM save file.
func to_dict() -> Dictionary:
	return {
		"id": note_id,
		"title": title,
		"text": _body.text,
		"x": position.x,
		"y": position.y,
		"expanded": expanded,
		"w": note_width,
	}


# ------------------------------------------------------------------ the look

## The game's theme with notes_style.tres laid on top. (Also used by gm_notes.gd.)
static func make_theme() -> Theme:
	if _shared_theme != null:
		return _shared_theme
	var merged := Theme.new()
	if ResourceLoader.exists(THEME_PATH):
		var base := load(THEME_PATH) as Theme
		if base != null:
			merged.merge_with(base)
	var notes_style := _find_notes_style()
	if notes_style != null:
		merged.merge_with(notes_style)
		# (Copied by hand too, so a default font or size set in notes_style.tres is surely used.)
		if notes_style.has_default_font():
			merged.default_font = notes_style.default_font
		if notes_style.has_default_font_size():
			merged.default_font_size = notes_style.default_font_size
	_shared_theme = merged
	return merged


static func _find_notes_style() -> Theme:
	if _searched:
		return _notes_style
	_searched = true
	var path := NOTES_STYLE_PATH
	if not ResourceLoader.exists(path):
		path = _search_for(NOTES_STYLE_FILE, "res://", 0)
	if path.is_empty():
		push_warning("GM notes: %s was not found, so the notes use main_menu.tres only." % NOTES_STYLE_FILE)
		return null
	_notes_style = load(path) as Theme
	if _notes_style == null:
		push_warning("GM notes: %s is not a Theme resource, so it was ignored." % path)
	return _notes_style


static func _search_for(file_name: String, dir_path: String, depth: int) -> String:
	if depth > 6:
		return ""
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return ""
	for file in dir.get_files():
		if file.trim_suffix(".remap") == file_name:  # (".remap" in an exported game)
			return dir_path.path_join(file_name)
	for sub in dir.get_directories():
		if sub.begins_with("."):
			continue  # .godot and the like
		var found := _search_for(file_name, dir_path.path_join(sub), depth + 1)
		if not found.is_empty():
			return found
	return ""


## Takes the colours, fonts, sizes and box from the theme (with plain fallbacks).
func _read_theme() -> void:
	_title_font = _find_font(["LineEdit", "Label"])
	_body_font = _find_font(["TextEdit", "Label"])
	_title_size = _find_size(["LineEdit", "Label"], FALLBACK_TITLE_SIZE)
	_body_size = _find_size(["TextEdit", "Label"], FALLBACK_BODY_SIZE)
	_ink = _find_color(["LineEdit", "Label"])
	_body_ink = _find_color(["TextEdit", "Label"])

	_paper = Color.WHITE
	_line_width = 2.0
	_box = null
	if _theme.has_stylebox("panel", "Panel"):
		_box = _theme.get_stylebox("panel", "Panel")

	if _box is StyleBoxFlat:
		var flat := _box as StyleBoxFlat
		_paper = flat.bg_color
		_line_width = float(maxi(flat.border_width_top, 1))
		_pill = flat.duplicate() as StyleBoxFlat
	else:
		var plain := StyleBoxFlat.new()
		plain.bg_color = _paper
		plain.border_color = _ink
		plain.set_border_width_all(int(_line_width))
		plain.set_corner_radius_all(5)
		_box = plain
		_pill = plain.duplicate()
	(_pill as StyleBoxFlat).set_corner_radius_all(int(CIRCLE_SIZE * 0.5))
	(_pill as StyleBoxFlat).anti_aliasing = true


func _find_font(types: Array) -> Font:
	for type in types:
		if _theme.has_font("font", type):
			return _theme.get_font("font", type)
	if _theme.has_default_font():
		return _theme.default_font
	return ThemeDB.fallback_font


func _find_size(types: Array, fallback: int) -> int:
	for type in types:
		if _theme.has_font_size("font_size", type):
			return _theme.get_font_size("font_size", type)
	if _theme.has_default_font_size():
		return _theme.default_font_size
	return fallback


func _find_color(types: Array) -> Color:
	for type in types:
		if _theme.has_color("font_color", type):
			return _theme.get_color("font_color", type)
	return Color.BLACK


func _apply_style() -> void:
	_title_edit.add_theme_font_override("font", _title_font)
	_title_edit.add_theme_font_size_override("font_size", _title_size)
	for color_name in ["font_color", "font_uneditable_color", "font_selected_color", "caret_color"]:
		_title_edit.add_theme_color_override(color_name, _ink)
	_title_edit.add_theme_color_override("font_placeholder_color", Color(_ink, 0.45))
	var no_box := StyleBoxEmpty.new()
	no_box.set_content_margin_all(4.0)
	_title_edit.add_theme_stylebox_override("normal", no_box)
	_title_edit.add_theme_stylebox_override("read_only", no_box)
	var typing_box := StyleBoxFlat.new()  # a faint highlight while the title is being typed in
	typing_box.bg_color = Color(_ink, 0.08)
	typing_box.set_corner_radius_all(6)
	typing_box.set_content_margin_all(4.0)
	_title_edit.add_theme_stylebox_override("focus", typing_box)

	_body.add_theme_font_override("font", _body_font)
	_body.add_theme_font_size_override("font_size", _body_size)
	for color_name in ["font_color", "font_readonly_color", "caret_color"]:
		_body.add_theme_color_override(color_name, _body_ink)
	_body.add_theme_color_override("font_placeholder_color", Color(_body_ink, 0.4))
	_body.add_theme_color_override("current_line_color", Color(0, 0, 0, 0))
	var body_box := StyleBoxEmpty.new()
	body_box.set_content_margin_all(4.0)
	for box_name in ["normal", "focus", "read_only"]:
		_body.add_theme_stylebox_override(box_name, body_box)


# ------------------------------------------------------------------ open / closed

func toggle() -> void:
	set_expanded(not expanded)


func set_expanded(value: bool) -> void:
	if value == expanded:
		return
	expanded = value
	if not expanded:
		_body.release_focus()
	_relayout()
	changed.emit()


# ------------------------------------------------------------------ the title

func begin_title_edit() -> void:
	_title_edit.editable = true
	_title_edit.mouse_filter = Control.MOUSE_FILTER_STOP
	_title_edit.grab_focus()
	_title_edit.select_all()


func finish_title_edit() -> void:
	_finish_title_edit()


func is_editing_title() -> bool:
	return _title_edit.editable


func _finish_title_edit() -> void:
	if not _title_edit.editable:
		return
	_title_edit.editable = false
	_title_edit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_edit.deselect()
	if _title_edit.text.strip_edges().is_empty():
		_title_edit.text = "Untitled"
	_set_title(_title_edit.text)


func _on_title_submitted(_text: String) -> void:
	_title_edit.release_focus()  # which ends the edit (focus_exited)


func _on_title_text_changed(new_text: String) -> void:
	_set_title(new_text)


func _set_title(value: String) -> void:
	title = value
	_relayout()
	changed.emit()


# ------------------------------------------------------------------ where things are

## What is at this point? `global_point` is a point in the world, like get_global_mouse_position().
func part_at(global_point: Vector2) -> int:
	return _part_at_local(get_global_transform().affine_inverse() * global_point)


func _part_at_local(p: Vector2) -> int:
	if not Rect2(Vector2.ZERO, size).has_point(p):
		return Part.NONE
	if p.distance_to(CIRCLE_CENTRE) <= CIRCLE_SIZE * 0.5 + 3.0:
		return Part.CIRCLE
	if expanded and not read_only and p.x >= size.x - RESIZE_GRAB:
		return Part.RESIZE
	if is_editing_title() and _title_edit.get_rect().has_point(p):
		return Part.FREE
	if expanded and _body.get_rect().has_point(p):
		return Part.FREE
	return Part.DRAG


## Sets the width of the expanded note (dragging the right edge). Only saved when `save` is true: while dragging that
## waits until the mouse is let go.
func set_width(value: float, save: bool) -> void:
	note_width = clampf(value, MIN_WIDTH, MAX_WIDTH)
	_relayout()
	if save:
		changed.emit()


## Back to the normal width (a double click on the edge).
func reset_width() -> void:
	note_width = 0.0
	_relayout()
	changed.emit()


static func _clean_width(value) -> float:
	if typeof(value) != TYPE_FLOAT and typeof(value) != TYPE_INT:
		return 0.0
	var width := float(value)
	if not is_finite(width) or width <= 0.0:
		return 0.0
	return clampf(width, MIN_WIDTH, MAX_WIDTH)


## How wide the note is right now.
func _current_width() -> float:
	if not expanded:
		return _collapsed_width()  # a reduced note is only as wide as its title
	return note_width if note_width > 0.0 else EXPANDED_WIDTH


## True if the point is on the title (a double click there starts typing a new title).
func is_over_title(global_point: Vector2) -> bool:
	var p := get_global_transform().affine_inverse() * global_point
	return _title_edit.get_rect().has_point(p)


func _collapsed_width() -> float:
	var text_width := _title_font.get_string_size(
		_title_edit.text, HORIZONTAL_ALIGNMENT_LEFT, -1, _title_size
	).x
	return maxf(COLLAPSED_MIN_WIDTH, CIRCLE_SIZE + 6.0 + text_width + 8.0 + 20.0)


func _relayout() -> void:
	var width := _current_width()
	if expanded:
		_title_edit.position = Vector2(CIRCLE_SIZE + 6.0, 3.0)
		_title_edit.size = Vector2(width - CIRCLE_SIZE - 12.0, LINE_Y - 6.0)

		# The text box: its width is fixed, and its height is whatever its text needs. (Setting
		# the width first lets it work out how the text wraps.)
		_body.visible = true
		var body_width := width - SPINE_X - 16.0
		_body.position = Vector2(SPINE_X + 8.0, LINE_Y + 6.0)
		_body.size = Vector2(body_width, 0.0)
		var body_height := maxf(MIN_BODY_HEIGHT, _body.get_combined_minimum_size().y)
		_body.size = Vector2(body_width, body_height)

		size = Vector2(width, _body.position.y + body_height + 8.0)
	else:
		size = Vector2(width, HEADER_HEIGHT)
		_title_edit.position = Vector2(CIRCLE_SIZE + 6.0, 3.0)
		_title_edit.size = Vector2(width - CIRCLE_SIZE - 6.0 - 12.0, HEADER_HEIGHT - 6.0)
		_body.visible = false
	queue_redraw()


# ------------------------------------------------------------------ drawing

func _draw() -> void:
	if expanded:
		draw_style_box(_box, Rect2(SPINE_X, 2.0, size.x - SPINE_X, size.y - 2.0))
		draw_line(Vector2(SPINE_X, LINE_Y), Vector2(size.x, LINE_Y), _ink, _line_width)
	else:
		draw_style_box(_pill, Rect2(SPINE_X, 2.0, size.x - SPINE_X, CIRCLE_SIZE))

	# A small grip on the right edge: drag it to change the width.
	if expanded and not read_only:
		var grip_y := size.y * 0.5
		draw_line(Vector2(size.x - 5.0, grip_y - 7.0), Vector2(size.x - 5.0, grip_y + 7.0), Color(_ink, 0.35), 2.0, true)

	# The round button, on top of the box.
	var radius := CIRCLE_SIZE * 0.5
	draw_circle(CIRCLE_CENTRE, radius, _paper)
	draw_arc(CIRCLE_CENTRE, radius, 0.0, TAU, 40, _ink, _line_width + 1.0, true)

	var reach := CIRCLE_SIZE * 0.17
	var head := CIRCLE_SIZE * 0.16
	var arrow_width := _line_width + 1.0
	var lower_left := CIRCLE_CENTRE + Vector2(-reach, reach)
	var upper_right := CIRCLE_CENTRE + Vector2(reach, -reach)
	draw_line(lower_left, upper_right, _ink, arrow_width, true)
	# Arrow head at the lower left: wings go right and up.
	draw_line(lower_left, lower_left + Vector2(head, 0.0), _ink, arrow_width, true)
	draw_line(lower_left, lower_left + Vector2(0.0, -head), _ink, arrow_width, true)
	if not expanded:
		# Reduced: the arrow points both ways ("expand"). Wings go left and down at the upper right.
		draw_line(upper_right, upper_right + Vector2(-head, 0.0), _ink, arrow_width, true)
		draw_line(upper_right, upper_right + Vector2(0.0, head), _ink, arrow_width, true)
