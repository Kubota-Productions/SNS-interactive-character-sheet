class_name CharacterSaveData
extends Resource

## Bump this if you ever remove/rename a field. Adding new @export fields needs no bump:
## older saves just load with the defaults declared here.
## 2: widgets are saved under a text key worked out from the node (see sheet_key.gd), not an index.
const CURRENT_VERSION := 2

const InventoryItems := preload("res://code/charactersheet-scripts/inventory_items.gd")

@export var version: int = CURRENT_VERSION
@export var character_name: String = ""

## LineEdit / TextEdit contents, keyed by each widget's save key (see sheet_key.gd).
@export var text_values: Dictionary[String, String] = {}
## TextureButton toggle states, keyed by each button's save key.
@export var toggle_values: Dictionary[String, bool] = {}
## The items in the inventory grid. Each is {"symbol", "name", "note", "cells"}, see
## inventory_items.gd. Change it with set_inventory(), not directly.
@export var inventory: Array[Dictionary] = []
## Appearance image stored as PNG bytes (far smaller than a raw Image resource).
@export var appearance_png: PackedByteArray = PackedByteArray()
## The dice formulas this sheet keeps for the dice roller: {"name", "formula"}, see
## dice_formula.gd. Change them with set_dice_formulas(), not directly.
@export var dice_formulas: Array[Dictionary] = []


func get_text(key: String) -> String:
	return text_values[key] if text_values.has(key) else ""

func set_text(key: String, value: String) -> void:
	if get_text(key) == value:
		return
	if value.is_empty():
		text_values.erase(key)
	else:
		text_values[key] = value
	emit_changed()


func get_toggle(key: String) -> bool:
	return toggle_values[key] if toggle_values.has(key) else false

func set_toggle(key: String, value: bool) -> void:
	if get_toggle(key) == value:
		return
	if value:
		toggle_values[key] = true
	else:
		toggle_values.erase(key)  # "off" is the default, so it needs no entry
	emit_changed()


## Replaces the whole inventory with these items (checked and copied first). One call is one save,
## however many items changed.
func set_inventory(items: Array) -> void:
	var clean := InventoryItems.clean_items(items)
	if clean == inventory:
		return
	inventory = clean
	emit_changed()


func set_appearance(image: Image) -> void:
	appearance_png = image.save_png_to_buffer()
	emit_changed()

## Returns null if no appearance has been set.
func get_appearance_texture() -> ImageTexture:
	if appearance_png.is_empty():
		return null
	var image := Image.new()
	if image.load_png_from_buffer(appearance_png) != OK:
		push_error("Saved appearance image for '%s' is corrupt." % character_name)
		return null
	return ImageTexture.create_from_image(image)


## Replaces all the dice formulas (checked first: a formula that can't be read is dropped).
## One call is one save, however many formulas changed.
func set_dice_formulas(formulas: Array) -> void:
	var clean := DiceFormula.clean_saved(formulas)
	if clean == dice_formulas:
		return
	dice_formulas = clean
	emit_changed()

## The player's notes: {"id", "title", "text", "x", "y", "expanded"}. Change them with set_notes().
@export var notes: Array[Dictionary] = []

func set_notes(list: Array) -> void:
	var clean: Array[Dictionary] = []
	for entry in list:
		if entry is Dictionary:
			clean.append(entry)
	if clean == notes:
		return
	notes.assign(clean)
	emit_changed()
