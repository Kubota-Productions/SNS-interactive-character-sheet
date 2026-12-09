extends TextureButton
## A checkbox-style button of the character sheet (leverage, torpor, hypo, ...). Whether it is
## pressed is saved in the character data under a key worked out from the node by itself (see
## sheet_key.gd). Nothing to number or connect: put this script on a toggle TextureButton.
##
## The buttons named "InventoryButton..." used to be the cells of the inventory. The inventory is one
## InventoryGrid now (see inventory_grid.gd). If those buttons are still in the scene, the first of
## them adds the grid over them, and the grid removes them. You can delete them from the scene and
## put an InventoryGrid in their place yourself, then this script no longer has anything to do
## with the inventory.

const InventoryGrid := preload("res://code/charactersheet-scripts/inventory_grid.gd")
const Items := preload("res://code/charactersheet-scripts/inventory_items.gd")
const SheetKey := preload("res://code/charactersheet-scripts/sheet_key.gd")
const GRID_ADDED := &"inventory_grid_added"

## Leave empty. Only fill it in to keep this button's saved state after renaming or moving the node.
@export var save_key: String = ""

var _key: String = ""  # stays empty for an old inventory cell, which is never saved


func _ready() -> void:
	if Items.is_old_button(self):
		_add_inventory_grid()
		return

	_key = SheetKey.of(self)
	SheetKey.register(self, _key)
	if GlobalFunctions.character == null:
		return

	# No-signal version so loading doesn't trigger a save.
	set_pressed_no_signal(GlobalFunctions.character.get_toggle(_key))
	if not toggled.is_connected(_on_toggled):
		toggled.connect(_on_toggled)


func _add_inventory_grid() -> void:
	var grid_container := get_parent()
	if grid_container == null:
		return

	var parent := grid_container.get_parent()
	if parent == null or parent.has_meta(GRID_ADDED):
		return

	parent.set_meta(GRID_ADDED, true)

	for sibling in parent.get_children():
		if sibling.get_script() == InventoryGrid:
			return

	var grid := InventoryGrid.new()
	grid.name = "InventoryGrid"
	parent.add_child.call_deferred(grid)


func _on_toggled(toggled_on: bool) -> void:
	if _key == "" or GlobalFunctions.character == null:
		return  # an old inventory cell: the inventory grid looks after those
	GlobalFunctions.character.set_toggle(_key, toggled_on)
