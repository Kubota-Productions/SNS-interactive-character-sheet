extends TextEdit
## A text box of the GM screen. Saved in the GM save data under a key worked out from the node (see
## sheet_key.gd), so there is nothing to number.

const SheetKey := preload("res://code/charactersheet-scripts/sheet_key.gd")

## Leave empty. Only fill it in to keep this box's saved text after renaming or moving the node.
@export var save_key: String = ""

var _key: String = ""


func _ready() -> void:
	_key = SheetKey.of(self)
	SheetKey.register(self, _key)
	if GlobalFunctions.gamemaster == null:
		return
	text = GlobalFunctions.gamemaster.get_text(_key)
	if not text_changed.is_connected(_on_text_changed):
		text_changed.connect(_on_text_changed)


func _on_text_changed() -> void:
	if _key != "" and GlobalFunctions.gamemaster != null:
		GlobalFunctions.gamemaster.set_text(_key, text)
