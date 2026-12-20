extends Node3D
## Fog of war for a 3D map, on a grid. The map is cut into squares (16 x 16 by default) and each
## square is either fogged or revealed.
##
## Needs a child MeshInstance3D called "Overlay": a QuadMesh with Size (2, 2), Flip Faces on, a big
## Extra Cull Margin (16384) and a ShaderMaterial that uses fog_of_war.gdshader.
##
## Setup: drag the map model (its top node) into "Map" in the Inspector. By default the grid
## then covers the box around that model.
##
## Lining the grid up with YOUR grid: the model's box is often not the same as the area your grid
## covers (margins, a skirt, props sticking out). Add a MeshInstance3D (a flat PlaneMesh is fine)
## to the scene, move and scale it in the editor until it covers your grid exactly, and drag it
## into "Area Node". Set Debug View to Grid and run to check. Because it is a node in the scene,
## it is saved, and you can see what you are doing in the editor viewport.
##
## Using it (the GM): hold the left mouse button and click or drag over the map to reveal the
## squares under the mouse. Hold the right mouse button to put the fog back. Just moving the mouse
## does nothing. (Alt is left alone, it is the camera override.)
##
## Multiplayer, like the combat board: the GM (the host, or anyone playing without a lobby) is the
## only one who can change the fog. Players see the same map, can turn and zoom their camera as
## much as they like, but cannot reveal or hide anything: what they see of the fog is only ever
## what the GM's machine sends them (fog_sync.gd carries it). A player starts with everything
## fogged until the GM's fog arrives.
##
## Saving: the GM's fog is kept in the GM save file (under "Map Key") every time it changes, and
## loaded again when the GM screen opens.
##
## From other scripts (GM side): reveal_cell(), hide_cell(), reveal_circle(), hide_circle(),
## reveal_all(), hide_all(), is_revealed(), export_mask(), import_mask(), set_gm_opacity().

enum DebugView { OFF, BOUNDS, GRID, MOUSE_MARKER }
## Who is this machine? Auto = the GM if there is no lobby or this machine is the host, a player if
## it has joined someone else's lobby.
enum Role { AUTO, GAMEMASTER, PLAYER }

## The map model. Its size and position decide where the grid goes (unless you use Area Node or
## Custom Area below), and it is what the mouse is picked against.
@export var map: Node3D:
	set(value):
		map = value
		_refresh()
## How many squares the map is cut into: columns (X) and rows (Z).
@export var grid_size := Vector2i(16, 16):
	set(value):
		grid_size = value
		_refresh()

@export_group("Multiplayer")
## The name this map's fog is saved under in the GM save file, and matched with on the players'
## machines. Give every map its own name; the same map must have the same name on the GM screen
## and on the player sheet.
@export var map_key := "map"
## Leave on Auto. Set it to Player on the map in the player sheet scene if a player playing without
## a lobby must never be able to paint the fog.
@export var role: Role = Role.AUTO:
	set(value):
		role = value
		_refresh_role()

@export_group("Area")
## BEST WAY to line the grid up with your own grid: add a MeshInstance3D (a PlaneMesh or a box)
## to the scene, move and scale it in the editor until it covers exactly the area of your grid,
## and put it here. The fog grid then covers that node's box, and it is saved with the scene. The
## node is hidden when the game runs. Do not rotate it. It wins over the options below.
@export var area_node: Node3D:
	set(value):
		area_node = value
		_refresh()
## Or type the area in by hand: turn this on to ignore the map's own size.
## NOTE: changes made in the "Remote" tab while the game runs are NOT saved, they are gone the next
## time you run. Copy the numbers into the normal Inspector (game stopped) to keep them.
@export var custom_area := false:
	set(value):
		custom_area = value
		_refresh()
## World X and Z of the grid's top left corner. Only used with Custom Area.
@export var area_corner := Vector2.ZERO:
	set(value):
		area_corner = value
		_refresh()
## World size of the whole grid. Only used with Custom Area.
@export var area_size := Vector2(128, 128):
	set(value):
		area_size = value
		_refresh()
var _area_timer := 0.0
const AREA_CHECK_INTERVAL := 0.25

@export_group("Revealing")
## Hold this mouse button to reveal the squares under the mouse.
@export var reveal_button: MouseButton = MOUSE_BUTTON_LEFT
## Hold this mouse button to put the fog back on the squares under the mouse.
@export var hide_button: MouseButton = MOUSE_BUTTON_RIGHT
## Seconds between looking at where the mouse points (no square is skipped in between).
@export var update_interval := 0.03

@export_group("Look")
@export var fog_color := Color.BLACK:
	set(value):
		fog_color = value
		_send_look()
## How solid the fog is on the GM's screen. Below 1 the GM can see through the fog.
@export_range(0.0, 1.0, 0.01) var gm_opacity := 0.85:
	set(value):
		gm_opacity = value
		_send_look()
## How solid the fog is on the players' screens. 1 = the fog hides everything.
@export_range(0.0, 1.0, 0.01) var player_opacity := 1.0:
	set(value):
		player_opacity = value
		_send_look()
## Fog everything outside the grid's area too? Off = only the grid squares have fog.
@export var fog_outside_map := false:
	set(value):
		fog_outside_map = value
		_send_look()

@export_group("Picking")
## Builds invisible collision shapes from the map's meshes, used only to find where the mouse
## points. Leave this on: using any other collider (a flat floor, the grid) makes the reveal land
## beside the mouse, because the fog follows what you SEE and those are not where it is.
@export var build_pick_colliders := true
## Only used when the option above is off: which physics layers the mouse ray hits.
@export_flags_3d_physics var pick_mask := 1

@export_group("Debug")
## Only one debug view can be on at a time:
## Bounds = green over the area the grid covers, red outside it, a pink line at its edge.
## Grid = cyan lines between the squares, to compare with your own grid.
## Mouse Marker = a pink ball where the code thinks the mouse points on the map.
@export var debug_view: DebugView = DebugView.OFF:
	set(value):
		debug_view = value
		_send_look()

signal mask_changed

## Physics layer 20. Only the invisible map colliders are on it.
const PICK_LAYER := 1 << 19
## The GM's fog is sent to the players at most this often (seconds) while it is being painted.
const NET_INTERVAL := 0.1
## The biggest fog picture (columns or rows) a player accepts from the network.
const MAX_MASK_SIDE := 256

## One pixel per square: white = revealed, black = fogged.
var fog_image: Image
var fog_texture: ImageTexture
var mat: ShaderMaterial

var _origin := Vector2.ZERO  # world X, Z of the grid's top left corner
var _world_size := Vector2.ONE  # world size of the whole grid
var _grid := Vector2i(16, 16)  # grid_size, kept at 1 or more

var _timer := 0.0
var _dirty := false
var _has_last := false
var _last_point := Vector2.ZERO  # world X, Z of the last mouse hit while painting
var _marker: MeshInstance3D = null
var _colliders_built := false
var _held_button: MouseButton = MOUSE_BUTTON_NONE  # the painting button that is down right now

# --- multiplayer ---
var _sync = null  # the FogSync node under the Lobby autoload (null = no Lobby: single player)
var _online := false  # connected to a lobby
var _authority := true  # the GM, or playing without a lobby: may change the fog
var _role_ready := false
var _net_pending := false  # the fog changed and the players have not been sent it yet
var _net_timer := 0.0
var _warned_gm_save := false


func _ready() -> void:
	mat = $Overlay.get_active_material(0) as ShaderMaterial
	if mat == null:
		push_error("FogOfWar: the Overlay needs a ShaderMaterial that uses fog_of_war.gdshader.")
		set_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)
		return

	_measure_area()
	_make_mask()
	if area_node != null:
		area_node.visible = false  # it only marks the area, it should not be drawn in the game

	_send_area()
	_print_area()
	_setup_net()  # works out GM or player, loads the saved fog, and sends _send_look()

	# The map's own scripts may still move it after this _ready, so measure once more when every
	# node has started. (Nothing happens if the area did not change.)
	_refresh.call_deferred()


func _exit_tree() -> void:
	if is_instance_valid(_sync):
		_sync.unregister_fog(self)


func _process(delta: float) -> void:
	_refresh_role()  # cheap: notices a lobby starting or ending while the map is open

	_timer += delta
	if _timer >= update_interval:
		_timer = 0.0
	_area_timer += delta
	if _area_timer >= AREA_CHECK_INTERVAL:
		_area_timer = 0.0
		if area_node != null:
			_refresh()  # follows the Area Node if it is moved or scaled while the game runs
		if _authority:
			_paint_at_mouse()

	if _dirty:
		_dirty = false
		fog_texture.update(fog_image)
		if _authority:
			_save_to_gm()
			_net_pending = true
		mask_changed.emit()

	# Only the GM sends: the players get the whole fog (it is tiny), a little after each change.
	_net_timer += delta
	if _net_pending and _net_timer >= NET_INTERVAL:
		_net_timer = 0.0
		_net_pending = false
		_broadcast_mask()


# ------------------------------------------------------------------ where the grid is

func _map_meshes() -> Array[MeshInstance3D]:
	var list: Array[MeshInstance3D] = []
	if map == null:
		return list
	var candidates: Array[Node] = map.find_children("*", "MeshInstance3D", true, false)
	if map is MeshInstance3D:
		candidates.append(map)
	for node in candidates:
		if not is_ancestor_of(node) and node != area_node:  # not our own Overlay or the area marker
			list.append(node as MeshInstance3D)
	return list


## The ground footprint (world X, Z) of a node's box, as a Rect2. Null if the node has no box.
func _flat_box(node: Node3D) -> Variant:
	var visual := node as VisualInstance3D
	if visual == null:
		return null
	var box: AABB = visual.global_transform * visual.get_aabb()
	return Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))


## Works out which part of the world the grid covers. In this order: the Area Node's box, the
## Custom Area numbers, the box around the map model.
func _measure_area() -> void:
	_grid = Vector2i(maxi(grid_size.x, 1), maxi(grid_size.y, 1))

	var area: Variant = null
	if area_node != null:
		area = _flat_box(area_node)
		if area == null:
			push_warning("FogOfWar: Area Node must be a MeshInstance3D (or another visual node), it has no box.")

	if area == null and custom_area:
		area = Rect2(area_corner, area_size)

	if area == null:
		var found := false
		var box := AABB()
		for mesh in _map_meshes():
			if mesh.mesh == null:
				continue
			var mesh_box: AABB = mesh.global_transform * mesh.get_aabb()
			box = mesh_box if not found else box.merge(mesh_box)
			found = true
		if found:
			area = Rect2(Vector2(box.position.x, box.position.z), Vector2(box.size.x, box.size.z))

	if area == null:
		push_warning("FogOfWar: no map meshes found (is 'Map' set?). Using Area Size, centred on this node.")
		area = Rect2(Vector2(global_position.x, global_position.z) - area_size * 0.5, area_size)

	var rect: Rect2 = area
	_origin = rect.position
	_world_size = rect.size.max(Vector2(0.01, 0.01))


## Measures the area again and sends it to the shader. Runs by itself when you change an area
## setting, so you can tune the grid while the game runs. Call it yourself if the map moves.
func _refresh() -> void:
	if mat == null:
		return  # not started yet (or no material): _ready does the first measuring
	var old_origin := _origin
	var old_size := _world_size
	var old_grid := _grid
	_measure_area()
	if _origin == old_origin and _world_size == old_size and _grid == old_grid:
		return
	if _grid != old_grid:
		_make_mask()  # keeps what was already revealed
		_dirty = true  # so the GM saves and sends the resized fog
	_send_area()
	_print_area()


func _print_area() -> void:
	var square := _world_size / Vector2(_grid)
	print("FogOfWar: the grid covers x %.3f to %.3f, z %.3f to %.3f. Custom Area values: corner (%.3f, %.3f), size (%.3f, %.3f). %d x %d squares of %.3f x %.3f." % [
		_origin.x, _origin.x + _world_size.x, _origin.y, _origin.y + _world_size.y,
		_origin.x, _origin.y, _world_size.x, _world_size.y,
		_grid.x, _grid.y, square.x, square.y])


func _make_mask() -> void:
	if fog_image == null:
		fog_image = Image.create_empty(_grid.x, _grid.y, false, Image.FORMAT_L8)
		fog_image.fill(Color.BLACK)
	elif fog_image.get_size() != _grid:
		fog_image.resize(_grid.x, _grid.y, Image.INTERPOLATE_NEAREST)  # keep what was revealed
	fog_texture = ImageTexture.create_from_image(fog_image)


## Sends the mask and where it sits in the world to the shader.
func _send_area() -> void:
	if mat == null:
		return
	mat.set_shader_parameter("fog_tex", fog_texture)
	mat.set_shader_parameter("map_origin", _origin)  # a Vector2 (X, Z). (A Vector3 would send X and Y.)
	mat.set_shader_parameter("map_world_size", _world_size)
	mat.set_shader_parameter("grid_size", Vector2(_grid))

	var preview := get_node_or_null("TextureRect") as TextureRect
	if preview != null:
		preview.texture = fog_texture  # the texture is updated in place, so once is enough
		preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Invisible collision shapes for the map, on a physics layer of their own, so the mouse ray hits
## exactly the surface that is drawn (and nothing else).
func _add_pick_colliders() -> void:
	for mesh in _map_meshes():
		if mesh.mesh == null:
			continue
		var before := mesh.get_child_count()
		mesh.create_trimesh_collision()
		for i in range(before, mesh.get_child_count()):
			var body := mesh.get_child(i) as StaticBody3D
			if body != null:
				body.collision_layer = PICK_LAYER
				body.collision_mask = 0


## Only the GM needs these shapes (they are what the mouse picks), so a player's machine does not
## build them.
func _ensure_pick_colliders() -> void:
	if _colliders_built or map == null or not build_pick_colliders:
		return
	_colliders_built = true
	_add_pick_colliders()


func _send_look() -> void:
	if mat == null:
		return
	mat.set_shader_parameter("fog_color", fog_color)
	# The GM sees through the fog a little, the players do not.
	mat.set_shader_parameter("fog_opacity", gm_opacity if _authority else player_opacity)
	mat.set_shader_parameter("fog_outside_map", fog_outside_map)
	# The shader draws the Bounds (1) and Grid (2) views. The Mouse Marker is drawn by this script.
	var shader_view := 0
	if debug_view == DebugView.BOUNDS:
		shader_view = 1
	elif debug_view == DebugView.GRID:
		shader_view = 2
	mat.set_shader_parameter("debug_view", shader_view)


# ------------------------------------------------------------------ the mouse

## Where the mouse points on the map, in the world. Null if it points at nothing.
func _pick() -> Variant:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return null
	var mouse := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(mouse)
	var to := from + camera.project_ray_normal(mouse) * 10000.0
	var mask := PICK_LAYER if (map != null and build_pick_colliders) else pick_mask
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))
	if hit.is_empty():
		return null
	return hit["position"]


## A button is "held" from the moment it is pressed over the map until it is let go. This is read
## from the mouse events, not from the state of the buttons, so a button pressed somewhere else
## (on the sheet, say) and dragged onto the map never paints.
## Releases are read first (_input), before any control can take them, so a drag can't get stuck.
func _input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click != null and not click.pressed and click.button_index == _held_button:
		_held_button = MOUSE_BUTTON_NONE
		_has_last = false


func _unhandled_input(event: InputEvent) -> void:
	if not _authority:
		return  # players cannot touch the fog at all
	var click := event as InputEventMouseButton
	if click == null or not click.pressed or click.alt_pressed:
		return
	if click.button_index == reveal_button or click.button_index == hide_button:
		_held_button = click.button_index
		_has_last = false
		_paint_at_mouse()  # right away, so even a very quick click reveals its square


func _paint_at_mouse() -> void:
	if not _authority:
		return
	# A release that happened outside the viewport can be missed: if the button is not down any
	# more, stop painting.
	if _held_button != MOUSE_BUTTON_NONE and not Input.is_mouse_button_pressed(_held_button):
		_held_button = MOUSE_BUTTON_NONE
	var painting := _held_button != MOUSE_BUTTON_NONE and not Input.is_key_pressed(KEY_ALT)

	# Looking at where the mouse points costs a physics ray, so only do it when it is needed.
	if not painting and debug_view != DebugView.MOUSE_MARKER:
		_has_last = false
		if _marker != null:
			_marker.visible = false
		return

	_ensure_pick_colliders()
	var hit: Variant = _pick()
	_show_marker(hit)
	if hit == null or not painting:
		_has_last = false
		return
	var revealing := _held_button == reveal_button

	var hit_point: Vector3 = hit
	var point := Vector2(hit_point.x, hit_point.z)
	var square := _world_size / Vector2(_grid)

	# Walk from the last spot to this one in steps of half a square, so a fast drag cannot skip
	# any square in between.
	if _has_last and _last_point.distance_to(point) < maxf(square.x, square.y) * 8.0:
		var step := maxf(minf(square.x, square.y) * 0.5, 0.001)
		var count := ceili(_last_point.distance_to(point) / step)
		for i in range(1, count + 1):
			_set_at(_last_point.lerp(point, float(i) / float(count)), revealing)
	else:
		_set_at(point, revealing)
	_last_point = point
	_has_last = true


func _set_at(world_xz: Vector2, revealed: bool) -> void:
	set_cell(world_to_cell(world_xz), revealed)


func _show_marker(hit: Variant) -> void:
	if debug_view != DebugView.MOUSE_MARKER:
		if _marker != null:
			_marker.visible = false
		return
	if _marker == null:
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 1.0
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = Color(1.0, 0.0, 1.0)
		paint.no_depth_test = true
		_marker = MeshInstance3D.new()
		_marker.mesh = ball
		_marker.material_override = paint
		_marker.top_level = true
		add_child(_marker)
	_marker.visible = hit != null
	if hit != null:
		var square := _world_size / Vector2(_grid)
		_marker.global_position = hit
		_marker.scale = Vector3.ONE * maxf(minf(square.x, square.y) * 0.2, 0.05)


# ------------------------------------------------------------------ the squares

## World X, Z -> which square it is in. Check cell_in_grid() if it might be outside the map.
func world_to_cell(world_xz: Vector2) -> Vector2i:
	var local := (world_xz - _origin) / _world_size
	return Vector2i(floori(local.x * _grid.x), floori(local.y * _grid.y))


## The middle of a square, as world X, Z.
func cell_to_world(cell: Vector2i) -> Vector2:
	return _origin + (Vector2(cell) + Vector2(0.5, 0.5)) * (_world_size / Vector2(_grid))


func cell_in_grid(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _grid.x and cell.y < _grid.y


func is_cell_revealed(cell: Vector2i) -> bool:
	if not cell_in_grid(cell):
		return false
	return fog_image.get_pixelv(cell).r > 0.5


## Is this spot of the world revealed?
func is_revealed(world: Vector3) -> bool:
	return is_cell_revealed(world_to_cell(Vector2(world.x, world.z)))


## Reveals or hides one square. Does nothing on a player's machine: only the GM changes the fog.
func set_cell(cell: Vector2i, revealed: bool) -> void:
	if not _authority or not cell_in_grid(cell) or is_cell_revealed(cell) == revealed:
		return
	var shade := 1.0 if revealed else 0.0
	fog_image.set_pixelv(cell, Color(shade, shade, shade))
	_dirty = true


func reveal_cell(cell: Vector2i) -> void:
	set_cell(cell, true)


func hide_cell(cell: Vector2i) -> void:
	set_cell(cell, false)


## Reveals every square that the circle touches (for a character's sight, say).
func reveal_circle(world: Vector3, radius: float) -> void:
	_set_circle(world, radius, true)


func hide_circle(world: Vector3, radius: float) -> void:
	_set_circle(world, radius, false)


func _set_circle(world: Vector3, radius: float, revealed: bool) -> void:
	var centre := Vector2(world.x, world.z)
	var square := _world_size / Vector2(_grid)
	var low := world_to_cell(centre - Vector2(radius, radius))
	var high := world_to_cell(centre + Vector2(radius, radius))
	for y in range(maxi(low.y, 0), mini(high.y, _grid.y - 1) + 1):
		for x in range(maxi(low.x, 0), mini(high.x, _grid.x - 1) + 1):
			var corner := _origin + Vector2(x, y) * square
			var nearest := centre.clamp(corner, corner + square)
			if nearest.distance_to(centre) <= radius:
				set_cell(Vector2i(x, y), revealed)


func reveal_all() -> void:
	if not _authority:
		return
	fog_image.fill(Color.WHITE)
	_dirty = true


func hide_all() -> void:
	if not _authority:
		return
	fog_image.fill(Color.BLACK)
	_dirty = true


## How much the GM sees through the fog. 1 = the fog hides everything, as it does for the players.
func set_gm_opacity(value: float) -> void:
	gm_opacity = clampf(value, 0.0, 1.0)


## The revealed squares as a small PNG (one pixel per square).
func export_mask() -> PackedByteArray:
	return fog_image.save_png_to_buffer()


## Puts a mask made by export_mask() back (GM only). Returns false if the data is not a picture.
func import_mask(png: PackedByteArray) -> bool:
	if not _authority:
		return false
	var loaded := Image.new()
	if png.is_empty() or loaded.load_png_from_buffer(png) != OK:
		return false
	loaded.convert(Image.FORMAT_L8)
	if loaded.get_width() != _grid.x or loaded.get_height() != _grid.y:
		loaded.resize(_grid.x, _grid.y, Image.INTERPOLATE_NEAREST)
	fog_image = loaded
	_dirty = true
	return true


# ------------------------------------------------------------------ multiplayer
# The rules: only the GM changes the fog. The GM's machine saves it in the GM save file and sends it
# to the players; a player's machine only ever shows what it was sent. Everything called net_* is
# called by FogSync (/root/Lobby/FogSync).

func _setup_net() -> void:
	_sync = get_node_or_null("/root/Lobby/FogSync")
	if _sync == null and get_node_or_null("/root/Lobby") != null:
		push_warning("FogOfWar: /root/Lobby/FogSync is missing, so the fog is NOT shared with the players. Add the FogSync lines to lobby.gd.")
	_refresh_role()
	if _sync != null:
		_sync.register_fog(self)


## Works out whether this machine is the GM or a player. Runs every frame (it is cheap), so a
## lobby that starts or ends while the map is open is noticed.
func _refresh_role() -> void:
	if mat == null:
		return  # not started yet: _ready does the first check

	var online := false
	var authority := true
	if is_instance_valid(_sync) and _sync.is_online():
		online = true
		authority = multiplayer.is_server()
	if role == Role.GAMEMASTER:
		authority = true
	elif role == Role.PLAYER:
		authority = false

	if _role_ready and online == _online and authority == _authority:
		return
	var was_authority := _authority
	var first := not _role_ready
	_role_ready = true
	_online = online
	_authority = authority
	_held_button = MOUSE_BUTTON_NONE
	_has_last = false
	_send_look()  # the GM and the players see the fog with a different opacity
	print("FogOfWar '%s': this machine is the %s (%s, FogSync %s, role setting %s)." % [
		map_key,
		"GM" if _authority else "player",
		"in a lobby" if _online else "no lobby",
		"found" if _sync != null else "MISSING",
		Role.keys()[role]])

	if _authority:
		_ensure_pick_colliders()
		if first or not was_authority:
			# This machine is the GM now: show the fog that is saved in the GM save file.
			_clear_mask()
			_load_saved_mask()
		_net_pending = true  # tell whoever is connected
	elif first or was_authority:
		# A player starts with everything fogged, until the GM's fog arrives.
		_clear_mask()
		_request_mask()


func _clear_mask() -> void:
	fog_image.fill(Color.BLACK)
	_dirty = true


func _request_mask() -> void:
	if is_instance_valid(_sync):
		_sync.send_request(map_key)


# ---- the GM save file

func _gm_save():
	var globals := get_node_or_null("/root/GlobalFunctions")
	if globals == null:
		return null
	return globals.get("gamemaster")


## GM side: writes the fog into the GM save (that file saves itself a moment later).
func _save_to_gm() -> void:
	var gm = _gm_save()
	if gm == null:
		return
	if not gm.has_method("set_fog"):
		if not _warned_gm_save:
			_warned_gm_save = true
			push_warning("FogOfWar: the GM save data has no set_fog(), so the fog is not saved. Use the new gamemaster_save_data.gd.")
		return
	gm.set_fog(map_key, _grid.x, _grid.y, fog_image.get_data())


## GM side: puts the saved fog back (nothing happens if this map has no saved fog yet).
func _load_saved_mask() -> void:
	var gm = _gm_save()
	if gm == null or not gm.has_method("get_fog"):
		return
	var saved: Dictionary = gm.get_fog(map_key)
	var data = saved.get("d")
	if saved.is_empty() or typeof(data) != TYPE_PACKED_BYTE_ARRAY:
		return
	_apply_mask_data(int(saved.get("w", 0)), int(saved.get("h", 0)), data)


## Turns raw fog bytes (one per square, row by row) into the fog picture. Anything that does not
## fit is refused, and every byte is made 0 or 255. A fog of another size is stretched to fit.
func _apply_mask_data(columns: int, rows: int, data: PackedByteArray) -> bool:
	if columns < 1 or rows < 1 or columns > MAX_MASK_SIDE or rows > MAX_MASK_SIDE:
		return false
	if data.size() != columns * rows:
		return false
	var clean := data.duplicate()
	for i in clean.size():
		clean[i] = 255 if clean[i] > 127 else 0
	var image := Image.create_from_data(columns, rows, false, Image.FORMAT_L8, clean)
	if image.get_width() != _grid.x or image.get_height() != _grid.y:
		image.resize(_grid.x, _grid.y, Image.INTERPOLATE_NEAREST)
	fog_image = image
	_dirty = true
	return true


# ---- the GM sends

## Sends the whole fog to every player (it is one byte per square, so it is tiny).
func _broadcast_mask() -> void:
	if not (_authority and _online) or not is_instance_valid(_sync) or not multiplayer.is_server():
		return
	_sync.broadcast_mask(map_key, _grid.x, _grid.y, fog_image.get_data())


## A player's map opened (or they just joined): send the fog to that player only.
func net_peer_requested(peer_id: int) -> void:
	if _authority and _online and multiplayer.is_server():
		_sync.send_mask(peer_id, map_key, _grid.x, _grid.y, fog_image.get_data())


## The map just opened on the GM's screen: everybody who is already waiting is sent the fog.
func net_authority_ready() -> void:
	_net_pending = true


# ---- a player receives

## The GM's fog arrived. The GM's own machine never takes this: its saved fog is the truth.
func net_apply_mask(columns: int, rows: int, data: PackedByteArray) -> void:
	if _authority:
		return
	_apply_mask_data(columns, rows, data)


# ---- events from FogSync

## The connection state changed (for example this game just connected to the host).
func net_refresh() -> void:
	_refresh_role()


func net_on_left_lobby(_was_host: bool, _was_client: bool) -> void:
	_refresh_role()  # offline again: a player's map becomes their own, and starts fogged
