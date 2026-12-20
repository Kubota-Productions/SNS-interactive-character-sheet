extends Node2D
## One connected player's character sheet, drawn on the GM screen. VIEW ONLY.
##
## It builds a copy of the real player sheet scene and then makes it inert:
##   * everything that does something is removed (the camera, dice roller, 3D combat board, PDF
##     viewer, music player, file dialog)
##   * every script on the copy is removed and every signal connection to those scripts is cut,
##     so nothing can react to a click, a key press or a change
##   * every control ignores the mouse and can't take keyboard focus
## What is left is the sheet's pictures and its text boxes / buttons, which this script fills in
## from the SheetModel (the view-only copy of the player's sheet) and keeps up to date.
## The inventory is the exception: its grid is replaced by a read-only InventoryGrid, which is the
## one thing here that reacts to the mouse (it shows an item's name and note when you hover it).
## Nothing in here is ever saved, and nothing is ever sent back to the player.

const NoteScript := preload("res://code/gamemasterscreen-scripts/gm_note.gd")
const InventoryItems := preload("res://code/charactersheet-scripts/inventory_items.gd")
const InventoryGridScript := preload("res://code/charactersheet-scripts/inventory_grid.gd")
const SheetKey := preload("res://code/charactersheet-scripts/sheet_key.gd")

## The scripts that make a node a saved widget of the sheet. Their save key is worked out by
## SheetKey, the same way on the player's machine and here.
const SHEET_WIDGET_SCRIPTS := ["CharacterSheet_textedit.gd", "CharacterSheet_lineedit.gd", "texture_button_leverage.gd"]


const SHEET_SCENE_PATH := "res://scenes/player_character_creator_scene.tscn"

## The sheet's pages are about this big (two pages, 2045 x 715). The camera uses this to know how
## big the sheet is, instead of measuring every widget on it.
const CONTENT_SIZE := Vector2(2060, 720)

## Parts of the sheet scene that must not exist on the GM screen. A node is removed if its name,
## its script, the scene it came from, or its type is on one of these lists.
## (The 3D map with the fog of war must never be in a copy: its viewport would draw a second map on
## the GM screen. Any SubViewportContainer is removed too, so a 3D view added later is covered.)
const REMOVE_NAMES := ["Camera2D", "backgrounddots", "DiceRoller", "3Dcombatscene", "3D_Map_Scene", "PDF"]
const REMOVE_SCRIPTS := ["camera_2d.gd", "gamepdf.gd", "audioplayerscript.gd", "mousefollowmenuui.gd", "dice_roller.gd", "fog_of_war.gd", "map_slot.gd"]
const REMOVE_SCENES := ["combat_scene_3D.tscn", "3D_Map_Scene.tscn", "3D_DiceRoller.tscn"]
const REMOVE_TYPES := ["Camera2D", "Camera3D", "SubViewportContainer", "AudioStreamPlayer", "AudioStreamPlayer2D", "AudioStreamPlayer3D", "Window"]

var peer_id: int = 0
var player_name: String = ""

var _model = null  # the SheetModel being shown

var _text_widgets: Dictionary = {}  # save key -> [LineEdit or TextEdit]
var _toggle_widgets: Dictionary = {}  # save key -> [button]
var _name_widgets: Array = []  # the LineEdits that show the character's name

# The inventory: where the sheet's own inventory was, so a read-only grid can take its place.
var _notes_layer: Node2D = null  # the player's notes, drawn on top of the sheet copy
var _note_views: Dictionary = {}  # note id -> the read-only note
var _player_expanded: Dictionary = {}  # note id -> whether the player has it expanded
var _inventory_parent: Node = null
var _inventory_area := Rect2()
var _inventory_texture: Texture2D = null
var _inventory_grid = null  # the read-only InventoryGrid
var _appearance_rect: TextureRect = null
var _default_appearance: Texture2D = null


## Builds the view. Returns false if the sheet scene couldn't be loaded.
func setup(p_peer_id: int, p_player_name: String, model) -> bool:
	peer_id = p_peer_id
	player_name = p_player_name
	_model = model

	var scene := load(SHEET_SCENE_PATH) as PackedScene
	if scene == null:
		push_error("GM sheet view: could not load " + SHEET_SCENE_PATH)
		return false

	# The copy is made inert BEFORE it is added to the scene, so none of its code ever runs.
	var sheet := scene.instantiate()
	sheet.name = "Sheet"
	_make_inert(sheet)
	add_child(sheet)

	_notes_layer = Node2D.new()
	_notes_layer.name = "PlayerNotes"
	add_child(_notes_layer)

	_model.updated.connect(_on_model_updated)
	_refresh_all()
	return true


## Asked by the GM camera (camera_2d.gd) while it works out how far it may scroll.
func camera_content_rect() -> Rect2:
	return Rect2(global_position, CONTENT_SIZE)


func set_player_name(new_name: String) -> void:
	player_name = new_name


# ------------------------------------------------------------------ making the copy inert

func _make_inert(sheet: Node) -> void:
	# 1. Remove the parts that must not exist here.
	var all_nodes: Array = []
	_collect(sheet, all_nodes)
	for node in all_nodes:
		if node == sheet or not is_instance_valid(node):
			continue  # (a node inside a part that was already removed is gone with it)
		if _should_remove(node):
			node.get_parent().remove_child(node)
			node.free()

	# 1b. Take the sheet's inventory out (a read-only one is added at the end).
	_take_out_inventory(sheet)

	# 2. Look at what is left: note which widgets show which part of the sheet.
	var nodes: Array = []
	_collect(sheet, nodes)
	for node in nodes:
		_note_widget(node)

	# 3. Cut every connection from a node to a script of the sheet (they are the sheet's own
	#    "when this is clicked / typed in, save it" wiring). Connections inside the engine stay.
	for node in nodes:
		for signal_info in node.get_signal_list():
			for connection in node.get_signal_connection_list(signal_info["name"]):
				var callable: Callable = connection["callable"]
				var target = callable.get_object()
				if callable.is_standard() and target != null and target.get_script() != null:
					node.disconnect(signal_info["name"], callable)

	# 4. Remove every script, and make every control ignore the mouse and the keyboard.
	for node in nodes:
		node.set_script(null)
		if node is Control:
			node.mouse_filter = Control.MOUSE_FILTER_IGNORE
			node.focus_mode = Control.FOCUS_NONE

	# 5. Put the read-only inventory where the sheet's own was. This is added last, so it keeps
	#    its script and its mouse (it can only show things, see inventory_grid.gd).
	_add_inventory_view()


## The sheet's inventory is either one InventoryGrid node, or the 36 old inventory buttons (named
## "InventoryButton...") that make one when the sheet starts. Both are removed from the copy,
## remembering where they were.
func _take_out_inventory(sheet: Node) -> void:
	var all_nodes: Array = []
	_collect(sheet, all_nodes)

	var grid_node: Control = null
	var old_buttons: Array = []
	for node in all_nodes:
		var script: Script = node.get_script()
		if script == null:
			continue
		if script.resource_path.get_file() == "inventory_grid.gd" and node is Control:
			grid_node = node
		elif InventoryItems.is_old_button(node):
			old_buttons.append(node)

	if not old_buttons.is_empty():
		var container: Node = old_buttons[0].get_parent()
		_inventory_texture = old_buttons[0].texture_pressed
		if container is GridContainer:
			# The grid takes the place of the whole GridContainer (the copy is not laid out yet,
			# so the buttons' own positions can't be used, but the container's rectangle is set).
			_inventory_parent = container.get_parent()
			_inventory_area = Rect2(container.position, container.size)
		else:
			var layout := InventoryGridScript.layout_from_old_buttons(old_buttons)
			_inventory_parent = container
			_inventory_area = layout["rect"]
	elif grid_node != null:
		_inventory_parent = grid_node.get_parent()
		_inventory_area = Rect2(grid_node.position, grid_node.size)
		_inventory_texture = grid_node.get("filled_texture")

	for node in old_buttons:
		node.get_parent().remove_child(node)
		node.free()
	if grid_node != null:
		grid_node.get_parent().remove_child(grid_node)
		grid_node.free()


func _add_inventory_view() -> void:
	if _inventory_parent == null:
		return
	var grid = InventoryGridScript.new()
	grid.name = "InventoryView"
	grid.read_only = true
	grid.filled_texture = _inventory_texture
	grid.position = _inventory_area.position
	grid.size = _inventory_area.size
	_inventory_parent.add_child(grid)
	_inventory_grid = grid


func _collect(node: Node, out: Array) -> void:
	out.append(node)
	for child in node.get_children():
		_collect(child, out)


func _should_remove(node: Node) -> bool:
	if String(node.name) in REMOVE_NAMES:
		return true
	var script: Script = node.get_script()
	if script != null and script.resource_path.get_file() in REMOVE_SCRIPTS:
		return true
	if node.scene_file_path != "" and node.scene_file_path.get_file() in REMOVE_SCENES:
		return true
	for type_name in REMOVE_TYPES:
		if node.is_class(type_name):
			return true
	return false


## The TextureRect that shows the character's picture on the appearance button: the first
## TextureRect inside the button, else a new one that fills it. (Kept here, so this file does not
## depend on which version of add_image.gd the project has.)
func _appearance_display(button: Node) -> TextureRect:
	var existing := button.find_children("*", "TextureRect", true, false)
	if not existing.is_empty():
		return existing[0] as TextureRect
	var rect := TextureRect.new()
	rect.name = "TextureRect"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(rect)
	return rect


## Works out what a widget of the sheet shows (this must run while its script is still there:
## a widget's `save_key` is a variable of that script).
func _note_widget(node: Node) -> void:
	var script: Script = node.get_script()
	if script == null:
		return
	var file := script.resource_path.get_file()

	if node is LineEdit and (file == "line_editname.gd" or node.name == "LineEditname"):
		_name_widgets.append(node)
		return

	if file == "add_image.gd" or node.name == "Appearancebutton":
		_appearance_rect = _appearance_display(node)
		_default_appearance = _appearance_rect.texture
		return

	if not (file in SHEET_WIDGET_SCRIPTS):
		return

	var key := SheetKey.of(node)
	if node is LineEdit or node is TextEdit:
		_add_widget(_text_widgets, key, node)
	elif node is BaseButton:
		_add_widget(_toggle_widgets, key, node)


func _add_widget(table: Dictionary, key: String, node: Node) -> void:
	if not table.has(key):
		table[key] = []
	table[key].append(node)


# ------------------------------------------------------------------ showing the data

func _on_model_updated(kind: String, key: String) -> void:
	match kind:
		"all":
			_refresh_all()
		"text":
			_show_text(key)
		"toggle":
			_show_toggle(key)
		"inventory":
			_show_inventory()
		"name":
			_show_name()
		"image":
			_show_image()
		"notes":
			_show_notes()


func _refresh_all() -> void:
	for key in _text_widgets:
		_show_text(key)
	for key in _toggle_widgets:
		_show_toggle(key)
	_show_inventory()
	_show_name()
	_show_image()
	_show_notes()


func _show_text(key: String) -> void:
	var value: String = _model.get_text(key)
	for widget in _text_widgets.get(key, []):
		if widget.text != value:
			widget.text = value


func _show_toggle(key: String) -> void:
	var value: bool = _model.get_toggle(key)
	for button in _toggle_widgets.get(key, []):
		button.set_pressed_no_signal(value)


func _show_inventory() -> void:
	if _inventory_grid != null:
		_inventory_grid.show_items(_model.get_inventory())


func _show_name() -> void:
	for widget in _name_widgets:
		if widget.text != _model.character_name:
			widget.text = _model.character_name


func _show_image() -> void:
	if _appearance_rect == null:
		return
	var texture = _model.get_appearance_texture()
	_appearance_rect.texture = texture if texture != null else _default_appearance




## The player's notes, where the player put them on their sheet (kept inside the sheet's area, so a
## note dragged far away on their screen can't land on another sheet here).
func _show_notes() -> void:
	if _notes_layer == null:
		return
	var present := {}
	for data in _model.get_notes():
		var id := int(data.get("id", 0))
		present[id] = true
		var spot := Vector2(
			clampf(float(data.get("x", 0.0)), 0.0, CONTENT_SIZE.x - 60.0),
			clampf(float(data.get("y", 0.0)), 0.0, CONTENT_SIZE.y - 40.0)
		)
		var expanded := bool(data.get("expanded", true))
		var follow: bool = not _player_expanded.has(id) or _player_expanded[id] != expanded
		_player_expanded[id] = expanded

		var note = _note_views.get(id)
		if note == null:
			note = NoteScript.new()
			note.make_read_only()
			note.note_id = id
			_notes_layer.add_child(note)
			_note_views[id] = note
			follow = true
		note.show_data(data, follow, spot)

	for id in _note_views.keys():
		if not present.has(id):
			_note_views[id].queue_free()
			_note_views.erase(id)
			_player_expanded.erase(id)
