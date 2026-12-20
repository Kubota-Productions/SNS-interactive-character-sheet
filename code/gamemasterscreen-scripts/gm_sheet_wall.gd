extends Node2D
## Shows every connected player's character sheet on the GM screen, live and VIEW ONLY.
##
## Add it to the GM scene with one line (see GameMaster_scene.gd):
##     add_child(load("res://code/gm_sheet_wall.gd").new())
##
## The sheets are stacked one under the other, below the 3D combat view and the 3D map view, one
## per player, in the order the players' sheets arrived. Where "below" is gets measured from the
## 3D views themselves, so a sheet can never land on top of them. A small bar at the top of the
## screen jumps the camera to a sheet.
## Where the data comes from: SheetSync (/root/Lobby/SheetSync) keeps a view-only copy of every
## connected player's sheet, and each gm_sheet_view.gd draws one of those copies.

const ViewScript := preload("res://code/gamemasterscreen-scripts/gm_sheet_view.gd")

## The sheets go below the 3D views (every SubViewportContainer in this scene: the combat grid, the
## map). This is the empty gap left between the lowest view and the first sheet.
const GAP_BELOW_VIEWS := 160.0
## Used only if no 3D view is found at all: where the first sheet goes.
const FALLBACK_ORIGIN := Vector2(0.0, 1240.0)
## Height of one sheet (its two pages are about 2045 x 715) plus the empty space between two sheets.
const SHEET_HEIGHT := 720.0
## Empty space between two sheets.
const SHEET_GAP := 100.0
## How often (seconds) the position of the stack is re-measured, since the map loads a moment late.
const RELAYOUT_INTERVAL := 1.0

var _sync = null
var _lobby = null
var _camera = null

var _views: Dictionary = {}  # peer id -> sheet view
var _slots: Dictionary = {}  # peer id -> position in the stack (0 = top)
var _origin := Vector2.INF  # where slot 0 currently is
var _relayout_timer := 0.0

var _bar: PanelContainer = null
var _bar_row: HBoxContainer = null


func _ready() -> void:
	name = "SheetWall"

	_sync = get_node_or_null("/root/Lobby/SheetSync")
	_lobby = get_node_or_null("/root/Lobby")
	if _sync == null or _lobby == null:
		push_warning("GM sheet wall: /root/Lobby/SheetSync is missing, so no player sheets can be shown.")
		return

	_sync.sheet_added.connect(_add_view)
	_sync.sheet_removed.connect(_remove_view)
	_lobby.players_changed.connect(_on_players_changed)

	_build_bar()
	_find_camera()

	# Players whose sheets arrived before this screen was opened.
	for id in _sync.models:
		_add_view(id)


# ------------------------------------------------------------------ the sheets

func _add_view(id: int) -> void:
	if _views.has(id) or not _sync.models.has(id):
		return

	var slot := _free_slot()
	var view = ViewScript.new()
	view.name = "Sheet_%d" % id
	view.position = _slot_position(slot)
	add_child(view)

	if not view.setup(id, _sync.name_of(id), _sync.models[id]):
		view.queue_free()
		return

	_views[id] = view
	_slots[id] = slot
	_refresh_camera_bounds()
	_rebuild_bar()


func _remove_view(id: int) -> void:
	if _views.has(id):
		_views[id].queue_free()
		_views.erase(id)
	_slots.erase(id)
	_refresh_camera_bounds()
	_rebuild_bar()


## The first free place in the stack. A player who leaves frees their place; the other sheets stay
## where they are, so nothing jumps around while the GM is looking at it.
func _free_slot() -> int:
	var used := _slots.values()
	var slot := 0
	while slot in used:
		slot += 1
	return slot


## Where a slot is: slot 0 at the origin, every next one a sheet-height further down.
func _slot_position(slot: int) -> Vector2:
	if _origin == Vector2.INF:
		_origin = _measure_origin()
	return _origin + Vector2(0.0, slot * (SHEET_HEIGHT + SHEET_GAP))


## Looks at every 3D view on the screen (the combat grid, the map) and returns the spot just below
## the lowest one, lined up with the left-most one.
func _measure_origin() -> Vector2:
	var left := INF
	var bottom := -INF
	var root: Node = get_tree().current_scene
	if root == null:
		root = get_parent()
	for node in _find_views(root):
		var rect: Rect2 = node.get_global_rect()
		if rect.size.x <= 1.0 or rect.size.y <= 1.0:
			continue
		left = minf(left, rect.position.x)
		bottom = maxf(bottom, rect.end.y)
	if bottom == -INF:
		return FALLBACK_ORIGIN
	return Vector2(left, bottom + GAP_BELOW_VIEWS)


func _find_views(node: Node) -> Array:
	var found: Array = []
	# Not 3D views: this wall's own sheets, anything drawn on screen, 3D, and (below) the insides of
	# a 3D view. Skipping them keeps this from walking thousands of nodes.
	if node == self or node is CanvasLayer or node is Node3D or node is Window:
		return found
	if node is SubViewportContainer:
		if node.is_visible_in_tree():
			found.append(node)
		return found  # what is inside it is another viewport
	for child in node.get_children():
		found.append_array(_find_views(child))
	return found


func _process(delta: float) -> void:
	if _views.is_empty():
		return
	_relayout_timer -= delta
	if _relayout_timer > 0.0:
		return
	_relayout_timer = RELAYOUT_INTERVAL
	var origin := _measure_origin()
	if _origin != Vector2.INF and origin.distance_to(_origin) < 1.0:
		return
	_origin = origin
	for id in _views:
		_views[id].position = _slot_position(_slots[id])
	_refresh_camera_bounds()


func _on_players_changed() -> void:
	for id in _views:
		_views[id].set_player_name(_sync.name_of(id))
	_rebuild_bar()


# ------------------------------------------------------------------ the camera

func _find_camera() -> void:
	_camera = get_viewport().get_camera_2d()


## The camera measures the content by itself a few times a second, so the sheets are picked up
## without this. This just makes it happen right away.
func _refresh_camera_bounds() -> void:
	if _camera != null and _camera.has_method("update_bounds"):
		_camera.update_bounds()


func _jump_to(id: int) -> void:
	if _camera == null or not _views.has(id):
		return
	if not ("camera_pos_x" in _camera):
		return
	var view: Node2D = _views[id]
	var half_screen: Vector2 = get_viewport_rect().size / _camera.zoom / 2.0
	# The sheet's top-left corner ends up in the top-left corner of the screen.
	_camera.camera_pos_x = view.position.x + half_screen.x
	_camera.camera_pos_y = view.position.y + half_screen.y


# ------------------------------------------------------------------ the jump bar

func _build_bar() -> void:
	var layer := CanvasLayer.new()
	layer.name = "SheetBarLayer"
	layer.layer = 20
	add_child(layer)

	_bar = PanelContainer.new()
	_bar.name = "SheetBar"
	_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_bar.offset_top = 6.0
	_bar.visible = false
	layer.add_child(_bar)

	_bar_row = HBoxContainer.new()
	_bar.add_child(_bar_row)


func _rebuild_bar() -> void:
	if _bar_row == null:
		return
	for child in _bar_row.get_children():
		_bar_row.remove_child(child)
		child.queue_free()

	var heading := Label.new()
	heading.text = "Player sheets (view only):"
	_bar_row.add_child(heading)

	var ids := _views.keys()
	ids.sort_custom(func(a, b): return _slots[a] < _slots[b])
	for id in ids:
		var button := Button.new()
		button.text = _sync.name_of(id)
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(_jump_to.bind(id))
		_bar_row.add_child(button)

	_bar.visible = not _views.is_empty()
	_bar.reset_size.call_deferred()
