class_name GamemasterSaveData
extends Resource

## 2: text boxes are saved under a text key worked out from the node (see sheet_key.gd).
const CURRENT_VERSION := 2

@export var version: int = CURRENT_VERSION
@export var gamemaster_name: String = ""
## TextEdit contents of the GM screen, keyed by each widget's save key.
@export var text_values: Dictionary[String, String] = {}
## Every dice roll of the session, oldest first (filled in by dice_sync.gd).
@export var roll_history: Array = []
## The dice formulas this GM screen keeps for the dice roller: {"name", "formula"}, see
## dice_formula.gd. Change them with set_dice_formulas(), not directly.
@export var dice_formulas: Array[Dictionary] = []
## The fog of war of every 3D map, by map key (the "Map Key" of the FogOfWar node):
## { "w": columns, "h": rows, "d": PackedByteArray with one byte per square, 255 = revealed }.
## Change it with set_fog(), not directly.
@export var fog_masks: Dictionary = {}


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


## Replaces all the dice formulas (checked first: a formula that can't be read is dropped).
## One call is one save, however many formulas changed.
func set_dice_formulas(formulas: Array) -> void:
	var clean := DiceFormula.clean_saved(formulas)
	if clean == dice_formulas:
		return
	dice_formulas = clean
	emit_changed()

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

## The saved fog of a map: {"w", "h", "d"} (see fog_masks), or an empty dictionary if there is none.
func get_fog(key: String) -> Dictionary:
	var saved = fog_masks.get(key)
	if typeof(saved) != TYPE_DICTIONARY:
		return {}
	return saved


## Keeps the fog of a map. `data` is one byte per square, row by row: 255 = revealed, 0 = fogged.
## Nothing is written if it is the same as what is saved already.
func set_fog(key: String, columns: int, rows: int, data: PackedByteArray) -> void:
	if columns < 1 or rows < 1 or data.size() != columns * rows:
		return
	var old := get_fog(key)
	if old.is_empty():
		if not data.has(255):
			return  # nothing revealed and nothing saved: there is nothing to keep
	elif old.get("w") == columns and old.get("h") == rows and old.get("d") == data:
		return
	fog_masks[key] = {"w": columns, "h": rows, "d": data}
	emit_changed()
