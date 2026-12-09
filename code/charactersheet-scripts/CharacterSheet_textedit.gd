extends TextEdit
## A text box of the character sheet. What is typed is saved in the character data under a key that
## is worked out from the node by itself (see sheet_key.gd). There is nothing to number or connect:
## put this script on a TextEdit and it works.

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
	# Connected here (after the saved text is in), so the scene doesn't need the connection. If the
	# scene has it already, it is left alone.
	if not text_changed.is_connected(_on_text_changed):
		text_changed.connect(_on_text_changed)


func _on_text_changed() -> void:
	if _key != "" and GlobalFunctions.character != null:
		GlobalFunctions.character.set_text(_key, text)
