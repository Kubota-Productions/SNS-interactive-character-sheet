extends LineEdit
## A one-line text box of the character sheet. Saved under a key worked out from the node (see
## sheet_key.gd). Nothing to number or connect.

const SheetKey := preload("res://code/charactersheet-scripts/sheet_key.gd")

## Leave empty. Only fill it in to keep this box's saved text after renaming or moving the node.
@export var save_key: String = ""

var _key: String = ""


func _ready() -> void:
	_key = SheetKey.of(self)
	SheetKey.register(self, _key)
	if GlobalFunctions.character == null:
		return
	text = GlobalFunctions.character.get_text(_key)
	if not text_changed.is_connected(_on_text_changed):
		text_changed.connect(_on_text_changed)


func _on_text_changed(_new_text: String) -> void:
	_save()


## (Kept because older scenes connect to it.)
func _on_editing_toggled(toggled_on: bool) -> void:
	if not toggled_on:
		_save()


func _save() -> void:
	if _key != "" and GlobalFunctions.character != null:
		GlobalFunctions.character.set_text(_key, text)
