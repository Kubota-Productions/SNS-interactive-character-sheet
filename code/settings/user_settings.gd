class_name UserSettings
extends RefCounted
## Everything the player can change in the settings menu, kept in one small file
## (user://settings.cfg) and applied when the game starts.
##
## It is all static, so any script can use it without a node, for example:
##     UserSettings.set_quality(UserSettings.Quality.LOW, get_tree())
##
## The settings file itself always stays in user://, even when the player moves their sheets
## somewhere else: the game has to read it before it can know where the sheets are.

const PATH := "user://settings.cfg"

## Where sheets are saved unless the player picks another folder. The sheets go in the folders
## "characters" and "gamemasters" inside it, so "user://" is exactly where they have always been.
const DEFAULT_SAVE_ROOT := "user://"

## Used when the player leaves fullscreen and has never picked a window size.
const DEFAULT_WINDOW_SIZE := Vector2i(1280, 720)
const MIN_WINDOW_SIZE := Vector2i(640, 480)

const MASTER_BUS := &"Master"
const UI_BUS := &"UI"

## The numbers match the ids of the items in the "Graphics" drop-down of settings.tscn.
enum Quality { HIGH, MEDIUM, LOW }
## What a player gets until they choose something else.
const DEFAULT_QUALITY := Quality.HIGH

static var _cfg := ConfigFile.new()
static var _loaded := false


# ------------------------------------------------------------------ the settings file

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(PATH):
		return
	var err := _cfg.load(PATH)
	if err != OK:
		push_warning("Could not read %s (%s). The default settings are used." % [PATH, error_string(err)])


static func get_value(section: String, key: String, default: Variant = null) -> Variant:
	_ensure_loaded()
	# (Asked this way because ConfigFile logs an error when it is given null as the default.)
	if not _cfg.has_section_key(section, key):
		return default
	return _cfg.get_value(section, key)


static func has_value(section: String, key: String) -> bool:
	_ensure_loaded()
	return _cfg.has_section_key(section, key)


## Changes a setting in memory. Call save() afterwards (the settings menu does that by itself).
static func set_value(section: String, key: String, value: Variant) -> void:
	_ensure_loaded()
	_cfg.set_value(section, key, value)


static func erase_value(section: String, key: String) -> void:
	_ensure_loaded()
	if _cfg.has_section_key(section, key):
		_cfg.erase_section_key(section, key)


static func save() -> void:
	_ensure_loaded()
	var err := _cfg.save(PATH)
	if err != OK:
		push_error("Could not save %s: %s" % [PATH, error_string(err)])


# ------------------------------------------------------------------ sound
# Volumes are kept as 0 - 1 and turned into decibels when they are applied.

static func master_volume() -> float:
	return clampf(float(get_value("audio", "master", 1.0)), 0.0, 1.0)


static func ui_volume() -> float:
	return clampf(float(get_value("audio", "ui", 1.0)), 0.0, 1.0)


static func set_master_volume(volume: float) -> void:
	volume = clampf(volume, 0.0, 1.0)
	set_value("audio", "master", volume)
	_set_bus_volume(MASTER_BUS, volume)


static func set_ui_volume(volume: float) -> void:
	volume = clampf(volume, 0.0, 1.0)
	set_value("audio", "ui", volume)
	_set_bus_volume(UI_BUS, volume)


static func set_muted(muted: bool) -> void:
	set_value("audio", "muted", muted)
	_set_bus_mute(MASTER_BUS, muted)


## The volume a bus has right now, as 0 - 1 (for showing it on a slider).
static func bus_volume(bus_name: StringName) -> float:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus == -1:
		return 1.0
	return clampf(db_to_linear(AudioServer.get_bus_volume_db(bus)), 0.0, 1.0)


## Puts the saved sound settings in place. Anything the player never touched stays as it is.
static func apply_audio() -> void:
	if has_value("audio", "master"):
		_set_bus_volume(MASTER_BUS, master_volume())
	if has_value("audio", "ui"):
		_set_bus_volume(UI_BUS, ui_volume())
	if has_value("audio", "muted"):
		_set_bus_mute(MASTER_BUS, bool(get_value("audio", "muted", false)))


static func _set_bus_volume(bus_name: StringName, volume: float) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus != -1:
		# (a slider at 0 means silent: -80 dB, instead of minus infinity)
		AudioServer.set_bus_volume_db(bus, -80.0 if volume <= 0.001 else linear_to_db(volume))


static func _set_bus_mute(bus_name: StringName, muted: bool) -> void:
	var bus := AudioServer.get_bus_index(bus_name)
	if bus != -1:
		AudioServer.set_bus_mute(bus, muted)


# ------------------------------------------------------------------ the window

static func is_fullscreen_now() -> bool:
	var mode := DisplayServer.window_get_mode()
	return mode == DisplayServer.WINDOW_MODE_FULLSCREEN \
		or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN


## The game starts fullscreen, unless the player chose a window.
static func wants_fullscreen() -> bool:
	return bool(get_value("display", "fullscreen", true))


static func has_windowed_size() -> bool:
	var size := Vector2i(int(get_value("display", "width", 0)), int(get_value("display", "height", 0)))
	return size.x >= MIN_WINDOW_SIZE.x and size.y >= MIN_WINDOW_SIZE.y


## The size the window has (or will have) when it isn't fullscreen.
static func windowed_size() -> Vector2i:
	if not has_windowed_size():
		return DEFAULT_WINDOW_SIZE
	return Vector2i(int(get_value("display", "width", 0)), int(get_value("display", "height", 0)))


## Called when the game starts (game_root.gd): fullscreen, or the window the player last chose.
static func apply_window() -> void:
	if wants_fullscreen():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		_enter_windowed(windowed_size())


static func set_fullscreen(fullscreen: bool) -> void:
	set_value("display", "fullscreen", fullscreen)
	if fullscreen:
		if not is_fullscreen_now():
			_remember_window_size(DisplayServer.window_get_size())  # so leaving fullscreen restores it
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	else:
		_enter_windowed(windowed_size())


## Switches to a window of this size (leaving fullscreen if needed) and remembers it.
static func set_windowed_size(size: Vector2i) -> void:
	set_value("display", "fullscreen", false)
	_remember_window_size(size)
	_enter_windowed(size)


static func _remember_window_size(size: Vector2i) -> void:
	set_value("display", "width", size.x)
	set_value("display", "height", size.y)


static func _enter_windowed(size: Vector2i) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	await tree.process_frame  # the window needs a frame to leave fullscreen

	var screen := DisplayServer.window_get_current_screen()
	var screen_size := DisplayServer.screen_get_size(screen)
	DisplayServer.window_set_size(Vector2i(mini(size.x, screen_size.x), mini(size.y, screen_size.y)))
	await tree.process_frame

	var area := DisplayServer.screen_get_usable_rect(screen)
	var outer := DisplayServer.window_get_size_with_decorations()
	DisplayServer.window_set_position(area.position + (area.size - outer) / 2)


# ------------------------------------------------------------------ graphics

static func quality() -> int:
	return clampi(int(get_value("graphics", "quality", DEFAULT_QUALITY)), 0, Quality.size() - 1)


## Chooses a quality level (a Quality value), remembers it and applies it to everything on screen.
static func set_quality(level: int, tree: SceneTree) -> void:
	set_value("graphics", "quality", clampi(level, 0, Quality.size() - 1))
	apply_graphics(tree)


## What each level does. Everything the game draws in 3D (the combat view, the dice, the model on
## the sheet) follows it; the flat sheet itself only gets smoother edges.
static func preset(level: int) -> Dictionary:
	match level:
		Quality.LOW:
			return {
				"msaa_3d": Viewport.MSAA_DISABLED, "msaa_2d": Viewport.MSAA_DISABLED,
				"fxaa": true, "scale_3d": 0.75, "aniso": Viewport.ANISOTROPY_DISABLED,
				"shadow_atlas": 1024, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
				"hint": "Fastest. 3D is drawn at 75% size and sharpened, with a cheap edge smoother and small, soft shadows.",
			}
		Quality.MEDIUM:
			return {
				"msaa_3d": Viewport.MSAA_2X, "msaa_2d": Viewport.MSAA_DISABLED,
				"fxaa": false, "scale_3d": 1.0, "aniso": Viewport.ANISOTROPY_4X,
				"shadow_atlas": 2048, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
				"hint": "Balanced. 2x edge smoothing in 3D and medium shadows.",
			}
		_:
			return {
				"msaa_3d": Viewport.MSAA_4X, "msaa_2d": Viewport.MSAA_2X,
				"fxaa": false, "scale_3d": 1.0, "aniso": Viewport.ANISOTROPY_16X,
				"shadow_atlas": 4096, "shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_HIGH,
				"hint": "Best looking. 4x edge smoothing in 3D, 2x on the sheet, sharp textures and detailed shadows.",
			}


static func quality_hint(level: int) -> String:
	return str(preset(level)["hint"])


## Applies the saved quality level to the main window and every SubViewport that exists now.
## (SubViewports that appear later are handled by GlobalFunctions, which calls apply_to_viewport.)
static func apply_graphics(tree: SceneTree) -> void:
	var p := preset(quality())
	# These two belong to the whole renderer, not to one viewport.
	RenderingServer.directional_shadow_atlas_set_size(int(p["shadow_atlas"]), true)
	RenderingServer.directional_soft_shadow_filter_set_quality(p["shadow_filter"])
	RenderingServer.positional_soft_shadow_filter_set_quality(p["shadow_filter"])

	apply_to_viewport(tree.root)
	for node in tree.root.find_children("*", "SubViewport", true, false):
		apply_to_viewport(node as Viewport)


## Every viewport has its own copy of these settings (the 3D combat view lives in a SubViewport),
## so each one is set separately.
static func apply_to_viewport(viewport: Viewport) -> void:
	if viewport == null:
		return
	var p := preset(quality())
	viewport.msaa_3d = p["msaa_3d"]
	viewport.msaa_2d = p["msaa_2d"]
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if p["fxaa"] else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	viewport.scaling_3d_scale = p["scale_3d"]
	viewport.anisotropic_filtering_level = p["aniso"]
	viewport.positional_shadow_atlas_size = int(p["shadow_atlas"])


# ------------------------------------------------------------------ where the sheets are saved

static func save_root() -> String:
	var root := str(get_value("paths", "save_root", DEFAULT_SAVE_ROOT)).strip_edges()
	return DEFAULT_SAVE_ROOT if root.is_empty() else clean_path(root)


static func set_save_root(root: String) -> void:
	if clean_path(root) == DEFAULT_SAVE_ROOT:
		erase_value("paths", "save_root")  # the default isn't stored: it can change with the game
	else:
		set_value("paths", "save_root", clean_path(root))


## Forward slashes, no slash at the end (except for a drive or "user://" on its own).
static func clean_path(path: String) -> String:
	var clean := path.strip_edges().replace("\\", "/")
	while clean.length() > 1 and clean.ends_with("/") and not clean.ends_with(":/") and not clean.ends_with("://"):
		clean = clean.left(-1)
	return clean


## Makes the folder if it isn't there and tries to write a file in it. Returns "" if it can be
## used, otherwise a sentence that says what is wrong.
static func check_folder_usable(path: String) -> String:
	if path.is_empty():
		return "No folder was chosen."
	if path.begins_with("res://"):
		return "Sheets can't be saved inside the game's own files. Choose a folder somewhere else."
	var err := DirAccess.make_dir_recursive_absolute(path)
	if err != OK and err != ERR_ALREADY_EXISTS:
		return "That folder can't be created (%s)." % error_string(err)
	var test_path := path.path_join(".sns_write_test")
	var test := FileAccess.open(test_path, FileAccess.WRITE)
	if test == null:
		return "The game isn't allowed to save in that folder (%s)." % error_string(FileAccess.get_open_error())
	test.store_string("ok")
	test.close()
	DirAccess.remove_absolute(test_path)
	return ""
