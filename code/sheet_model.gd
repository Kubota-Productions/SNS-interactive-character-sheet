extends RefCounted
## A VIEW-ONLY copy of one player's character sheet, kept on the GM's machine.
##
## It has the same getters as CharacterSaveData (get_text, get_toggle, ...) so it can be
## read the same way, but it has no setters and it is never saved to disk or sent back to the player.
## Only SheetSync (the network side) calls the apply_* functions, with what the player sent.

## kind is "all" (everything was replaced), "text", "toggle", "name", "inventory", "notes" or "image".
## key is the widget's save key (see sheet_key.gd) for "text" and "toggle", otherwise "".
signal updated(kind: String, key: String)

const MAX_IMAGE_SIDE := 2048

var character_name: String = ""
var texts: Dictionary = {}  # save key -> text
var toggles: Dictionary = {}  # save key -> true (only the pressed ones are kept)
## The inventory items, see inventory_items.gd.
var inventory: Array = []
## The player's notes: {"id", "title", "text", "x", "y", "expanded"} (see SheetSync.clean_notes).
var notes: Array = []
var appearance_texture: ImageTexture = null


func get_text(key: String) -> String:
	return texts.get(key, "")


func get_toggle(key: String) -> bool:
	return toggles.get(key, false)


func get_inventory() -> Array:
	return inventory


func get_notes() -> Array:
	return notes


func get_appearance_texture() -> ImageTexture:
	return appearance_texture


# ------------------------------------------------------------------ called by SheetSync only

## Replaces everything (the player opened a sheet, or switched to another character).
## `state` has already been checked by SheetSync.
func apply_full(state: Dictionary) -> void:
	character_name = state.get("name", "")
	texts = state.get("texts", {})
	toggles = state.get("toggles", {})
	inventory = state.get("inventory", [])
	notes = state.get("notes", [])
	updated.emit("all", "")


## Applies only what changed. A text that is now empty, or a toggle that is now false,
## is simply the player clearing it. `delta` has already been checked by SheetSync.
func apply_delta(delta: Dictionary) -> void:
	if delta.has("name"):
		character_name = delta["name"]
		updated.emit("name", "")

	var changed_texts: Dictionary = delta.get("texts", {})
	for key in changed_texts:
		if changed_texts[key] == "":
			texts.erase(key)
		else:
			texts[key] = changed_texts[key]
		updated.emit("text", key)

	var changed_toggles: Dictionary = delta.get("toggles", {})
	for key in changed_toggles:
		if changed_toggles[key]:
			toggles[key] = true
		else:
			toggles.erase(key)
		updated.emit("toggle", key)

	# The inventory always arrives as a whole (it is small).
	if delta.has("inventory"):
		inventory = delta["inventory"]
		updated.emit("inventory", "")

	# The notes too arrive as a whole list.
	if delta.has("notes"):
		notes = delta["notes"]
		updated.emit("notes", "")


## `bytes` is a PNG or JPG picture (or empty, meaning "no picture").
func apply_image(bytes: PackedByteArray) -> void:
	appearance_texture = null
	if not bytes.is_empty():
		var image := Image.new()
		var err := ERR_FILE_UNRECOGNIZED
		if bytes.size() > 2 and bytes[0] == 0x89 and bytes[1] == 0x50:
			err = image.load_png_from_buffer(bytes)
		elif bytes.size() > 2 and bytes[0] == 0xFF and bytes[1] == 0xD8:
			err = image.load_jpg_from_buffer(bytes)
		if err == OK and image.get_width() <= MAX_IMAGE_SIDE and image.get_height() <= MAX_IMAGE_SIDE:
			appearance_texture = ImageTexture.create_from_image(image)
	updated.emit("image", "")
