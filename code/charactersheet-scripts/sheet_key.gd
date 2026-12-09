extends RefCounted
## Works out the SAVE KEY of a sheet widget, so nothing has to be numbered by hand.
##
## A key is the name under which a text box or a button is stored in the save data. It is worked
## out from the widget itself, in this order:
##   1. `save_key`, if you typed one into the widget's Inspector (leave it empty normally)
##   2. the widget's "pdf_field" metadata, if it has any (the PDF importer adds it), so a sheet that
##      is imported again keeps its keys as long as the PDF's field names stay the same
##   3. the widget's path inside the sheet scene, e.g. "Scroll/Control/LeverageButton57"
##
## The path is the same on every machine that has the same scene (the GM screen builds its copy of a
## player's sheet from the same scene), and no two nodes can share one, so every widget gets its own
## key without any bookkeeping. Renaming or moving a widget changes its key (its old data is then
## not shown any more), unless you put the old key into its `save_key`.
##
## Call SheetKey.of(node) while the node still has its script (the GM view does).

## key -> instance id of the last widget that used it, only to warn about two widgets with one key.
static var _seen: Dictionary = {}


static func of(node: Node) -> String:
	var custom = node.get("save_key")
	if typeof(custom) == TYPE_STRING and custom != "":
		return custom

	if node.has_meta("pdf_field"):
		var field := str(node.get_meta("pdf_field"))
		if field != "":
			return "pdf:" + field  # (node names can't contain ":", so this never equals a path)

	return _path_of(node)


## The path from the outermost scene root that owns the node, e.g. "Scroll/Control/Field37".
static func _path_of(node: Node) -> String:
	var root: Node = node
	while root.owner != null:
		root = root.owner

	if root == node:
		# No owner: the node was added by code. Use the nearest scene it sits in.
		var parent := node.get_parent()
		while parent != null and parent.scene_file_path == "":
			parent = parent.get_parent()
		if parent == null:
			return String(node.name)
		root = parent

	return str(root.get_path_to(node))


## Warns if another widget of the same scene already uses this key (they would show and save one
## shared value). Call it once from the widget's _ready().
static func register(node: Node, key: String) -> void:
	var other = instance_from_id(int(_seen.get(key, 0)))
	if other is Node and other != node and other.owner == node.owner and not other.is_queued_for_deletion():
		push_warning("Two sheet widgets use the save key '%s' (%s and %s): they will share one value." % [key, other.name, node.name])
	_seen[key] = node.get_instance_id()
