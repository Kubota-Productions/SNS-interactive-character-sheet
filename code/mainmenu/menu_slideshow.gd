
class_name MenuSlideshow
extends Control
## A stream of pictures that comes in at the top of this control and moves down until it leaves at
## the bottom, one picture after the other, all the pictures of a folder, over and over.

const EXTENSIONS := ["png", "jpg", "jpeg", "webp", "svg", "bmp", "tga"]

@export_group("Pictures")
@export_dir var folder := "res://assets/imagefiles/menu_slideshow":
	set(value):
		folder = value
		_settings_changed()

@export var shuffle := false:
	set(value):
		shuffle = value
		_settings_changed()


@export_group("Look")
## Horizontal offset from the center. Negative = left, positive = right, 0 = middle.
@export var align := 0.0:
	set(value):
		align = value
		_settings_changed()

## Space between the pictures and the edge of this control.
@export var side_margin := 0.0:
	set(value):
		side_margin = value
		_settings_changed()

## How fast the pictures move down, in pixels per second.
@export var speed := 60.0

## How wide a picture is. 0 = as wide as this control allows.
@export var image_width := 0.0:
	set(value):
		image_width = value
		_settings_changed()

## Maximum picture height. 0 = as tall as this control.
@export var max_image_height := 0.0:
	set(value):
		max_image_height = value
		_settings_changed()

## Space between one picture and the next.
@export var gap := 40.0:
	set(value):
		gap = value
		_settings_changed()

## Space between a picture and the edge of its box.
@export var frame_padding := 6.0:
	set(value):
		frame_padding = value
		_settings_changed()


@export_group("With the menu")
@export var hide_node: NodePath = NodePath("")

@export var fade_with_submenu := true:
	set(value):
		fade_with_submenu = value
		if is_inside_tree():
			if value:
				add_to_group(&"menu_fades_with_submenu")
			else:
				remove_from_group(&"menu_fades_with_submenu")


var _paths: Array[String] = []
var _next := 0
var _tiles: Array[Control] = []
var _ready_done := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	if fade_with_submenu:
		add_to_group(&"menu_fades_with_submenu")
	resized.connect(restart)
	_ready_done = true
	restart()


## Reads the folder again and starts over.
func restart() -> void:
	if not _ready_done:
		return
	for tile in _tiles:
		tile.queue_free()
	_tiles.clear()
	_paths = _list_pictures(folder)
	if shuffle:
		_paths.shuffle()
	_next = 0
	set_process(not _paths.is_empty())
	_update_hidden_node()
	if not _paths.is_empty():
		_fill()


func has_pictures() -> bool:
	return not _paths.is_empty()


func _settings_changed() -> void:
	if _ready_done:
		restart()


func _update_hidden_node() -> void:
	if hide_node.is_empty():
		return
	var other := get_node_or_null(hide_node) as CanvasItem
	if other != null:
		other.visible = _paths.is_empty()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or _tiles.is_empty():
		return
	var move := speed * delta
	for i in range(_tiles.size() - 1, -1, -1):
		var tile := _tiles[i]
		tile.position.y += move
		if tile.position.y > size.y:
			_tiles.remove_at(i)
			tile.queue_free()
	_fill()


## Adds pictures above the top one until this control is full.
func _fill() -> void:
	if _paths.is_empty():
		return
	var guard := 0
	while guard < 200:
		guard += 1
		var top := size.y if _tiles.is_empty() else _tiles[0].position.y
		if top < -gap:
			break
		var tile := _make_tile()
		if tile == null:
			break
		tile.position.y = top - gap - _tile_height(tile)
		_tiles.push_front(tile)


## One picture in its box, or null if none can be loaded.
func _make_tile() -> Control:
	for attempt in _paths.size():
		var path := _paths[_next]
		_next = (_next + 1) % _paths.size()
		if _next == 0 and shuffle:
			_paths.shuffle()

		var texture := load(path) as Texture2D
		if texture == null:
			continue

		ResourceLoader.load_threaded_request(_paths[_next])

		var pad := frame_padding
		var aspect := float(texture.get_height()) / maxf(1.0, float(texture.get_width()))

		var room := maxf(8.0, size.x - 2.0 * pad - side_margin * 2.0)
		var width := image_width if image_width > 0.0 else room
		width = clampf(width, 8.0, room)

		var height := width * aspect

		var tallest := max_image_height if max_image_height > 0.0 else maxf(16.0, size.y - 2.0 * pad)
		if height > tallest:
			height = tallest
			width = height / maxf(0.001, aspect)

		var box_size := Vector2(width + 2.0 * pad, height + 2.0 * pad)

		var box := Panel.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.clip_contents = true
		box.custom_minimum_size = box_size
		box.set_meta("box_height", box_size.y)
		box.size = box_size

		# Center the picture, then apply the horizontal offset.
		box.position.x = (size.x - box_size.x) * 0.5 + align

		var picture := TextureRect.new()
		picture.texture = texture
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.position = Vector2(pad, pad)
		picture.custom_minimum_size = Vector2(width, height)
		picture.size = Vector2(width, height)

		box.add_child(picture)
		add_child(box)
		box.size = box_size

		return box

	return null


func _tile_height(tile: Control) -> float:
	return float(tile.get_meta("box_height", tile.size.y))


## The pictures of a folder, sorted by name.
static func _list_pictures(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	if dir_path.is_empty():
		return found

	var dir := DirAccess.open(dir_path)
	if dir == null:
		push_warning("Menu slideshow: the folder %s could not be opened." % dir_path)
		return found

	for file in dir.get_files():
		var imagename := file
		if imagename.ends_with(".import"):
			imagename = imagename.trim_suffix(".import")
		elif imagename.ends_with(".remap"):
			imagename = imagename.trim_suffix(".remap")

		if imagename.get_extension().to_lower() in EXTENSIONS:
			var path := dir_path.path_join(imagename)
			if not found.has(path):
				found.append(path)

	found.sort()

	if found.is_empty():
		push_warning("Menu slideshow: no pictures in %s." % dir_path)

	return found
