class_name Keybinds
extends RefCounted
## The keys the player can change. Every key is an InputMap action, so scripts ask for the ACTION
## and don't care which key is bound to it:
##
##     if Input.is_action_pressed(&"cam_left"): ...
##     if event.is_action_pressed(&"board_circle"): ...
##
## GlobalFunctions calls Keybinds.setup() when the game starts. That creates the actions below
## with their default keys and then puts the player's own choices (from settings.cfg) on top.
## The settings menu edits them through set_slot() / reset_action() / reset_all().
##
## Each action has two key slots. Keys are stored by their PHYSICAL position (like the WASD keys
## always are), so the controls keep their shape on AZERTY, QWERTZ and other keyboards.
##
## To make a new key changeable: add a line to definitions() and use the action where the key
## used to be hard-coded.

const SECTION := "keybinds"
const SLOTS := 2

const GROUP_SHEET := "Character sheet and GM screen"
const GROUP_CAMERA := "Combat camera (3D)"
const GROUP_BOARD := "Combat board (GM)"

static var _defs: Array = []
## action id -> Array with SLOTS entries, each an InputEventKey or null. This is the truth; the
## InputMap is filled from it by _push().
static var _slots := {}


## True while the player is typing in a text box (or using a slider or drop-down). The keys that
## move the camera must be ignored then, or typing a "d" would pan the view to the right.
## The dice roller's window has its own text boxes, which the main window can't see, so every
## floating window is looked at too.
static func is_typing(tree: SceneTree) -> bool:
	var viewports: Array = [tree.root]
	if tree.root.has_method("get_embedded_subwindows"):
		viewports.append_array(tree.root.call("get_embedded_subwindows"))
	for viewport in viewports:
		var focus: Control = (viewport as Viewport).gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit or focus is OptionButton or focus is HSlider:
			return true
	return false


## One entry per changeable action, in the order the settings menu shows them.
## Within a group a key can only be on one action. (Two groups can share a key, because they
## belong to different parts of the game.)
static func definitions() -> Array:
	if _defs.is_empty():
		_defs = [
			_def("move_left", "Move left", GROUP_SHEET, [KEY_A, KEY_LEFT]),
			_def("move_right", "Move right", GROUP_SHEET, [KEY_D, KEY_RIGHT]),
			_def("move_up", "Move up", GROUP_SHEET, [KEY_UP]),
			_def("move_down", "Move down", GROUP_SHEET, [KEY_DOWN]),

			_def("cam_left", "Pan left", GROUP_CAMERA, [KEY_A, KEY_LEFT]),
			_def("cam_right", "Pan right", GROUP_CAMERA, [KEY_D, KEY_RIGHT]),
			_def("cam_forward", "Pan forward", GROUP_CAMERA, [KEY_W, KEY_UP]),
			_def("cam_back", "Pan back", GROUP_CAMERA, [KEY_S, KEY_DOWN]),
			_def("cam_rotate_left", "Rotate left", GROUP_CAMERA, [KEY_Q]),
			_def("cam_rotate_right", "Rotate right", GROUP_CAMERA, [KEY_E]),
			_def("cam_fast", "Move faster (hold)", GROUP_CAMERA, [KEY_SHIFT]),

			_def("board_circle", "Place circles", GROUP_BOARD, [KEY_1]),
			_def("board_square", "Place squares", GROUP_BOARD, [KEY_2]),
			_def("board_triangle", "Place triangles", GROUP_BOARD, [KEY_3]),
			_def("board_raise", "Raise selection", GROUP_BOARD, [KEY_PAGEUP]),
			_def("board_lower", "Lower selection", GROUP_BOARD, [KEY_PAGEDOWN]),
			_def("board_clear_selection", "Clear selection", GROUP_BOARD, [KEY_ESCAPE]),
			_def("board_grab", "Grab selection (hold + drag)", GROUP_BOARD, [KEY_CTRL]),
			_def("board_hollow", "Hollow a level (hold + click)", GROUP_BOARD, [KEY_SHIFT]),
		]
	return _defs


static func _def(id: String, label: String, group: String, keys: Array) -> Dictionary:
	return {"id": id, "label": label, "group": group, "keys": keys}


static func _find(id: String) -> Dictionary:
	for d in definitions():
		if d["id"] == id:
			return d
	return {}


static func label_of(id: String) -> String:
	return str(_find(id).get("label", id))


static func group_of(id: String) -> String:
	return str(_find(id).get("group", ""))


# ------------------------------------------------------------------ start-up

## Creates every action with its default keys, then applies what the player saved.
static func setup() -> void:
	for d in definitions():
		var id: String = d["id"]
		var slots := _default_slots(d)
		var saved: Variant = UserSettings.get_value(SECTION, id, null)
		if saved is Array:
			slots = []
			for i in SLOTS:
				slots.append(_from_data(saved[i]) if i < saved.size() else null)
		_slots[id] = slots
		if not InputMap.has_action(id):
			InputMap.add_action(id)
		_push(id)


static func _default_slots(d: Dictionary) -> Array:
	var slots := []
	var keys: Array = d["keys"]
	for i in SLOTS:
		slots.append(_make_key(int(keys[i]), true) if i < keys.size() else null)
	return slots


## Copies the slots of an action into the InputMap.
static func _push(id: String) -> void:
	InputMap.action_erase_events(id)
	for ev in _slots[id]:
		if ev != null:
			InputMap.action_add_event(id, ev)


# ------------------------------------------------------------------ reading

## The key in a slot as text for a button: "A", "Left", "Shift"... or "None".
static func slot_text(id: String, slot: int) -> String:
	var ev: Variant = _slots[id][slot]
	return "None" if ev == null else key_text(ev)


static func is_default(id: String) -> bool:
	return _signature(_slots[id]) == _signature(_default_slots(_find(id)))


## The name of a key as it is printed on THIS keyboard (a physical key is turned into the letter
## the player's layout has there).
static func key_text(ev: InputEventKey) -> String:
	if ev.physical_keycode != KEY_NONE:
		var logical := DisplayServer.keyboard_get_keycode_from_physical(ev.physical_keycode)
		return OS.get_keycode_string(logical if logical != KEY_NONE else ev.physical_keycode)
	return OS.get_keycode_string(ev.keycode)


# ------------------------------------------------------------------ changing

## Puts a key on a slot of an action (`ev` null = clear the slot) and saves it.
## If another action of the same group had that key, it is taken off that action: the label of
## that action is returned so the menu can say so. Returns "" if nothing was taken from anyone.
static func set_slot(id: String, slot: int, ev: Variant) -> String:
	var slots: Array = _slots[id]
	var taken_from := ""

	if ev == null:
		slots[slot] = null
	else:
		var key := _make_key(code_of(ev), ev.physical_keycode != KEY_NONE)

		var group := group_of(id)
		for d in definitions():
			if d["id"] == id or d["group"] != group:
				continue
			var other: Array = _slots[d["id"]]
			var changed := false
			for i in SLOTS:
				if other[i] != null and same_key(other[i], key):
					other[i] = null
					changed = true
			if changed:
				_push(d["id"])
				_save(d["id"])
				taken_from = d["label"]

		for i in SLOTS:  # not twice on the same action either
			if i != slot and slots[i] != null and same_key(slots[i], key):
				slots[i] = null
		slots[slot] = key

	_push(id)
	_save(id)
	return taken_from


static func reset_action(id: String) -> void:
	var defaults := _default_slots(_find(id))
	for i in SLOTS:
		set_slot(id, i, defaults[i])


static func reset_all() -> void:
	for d in definitions():
		reset_action(d["id"])


# ------------------------------------------------------------------ keys and saving

static func _make_key(code: int, physical: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	if physical:
		ev.physical_keycode = code as Key
	else:
		ev.keycode = code as Key
	return ev


## The number that identifies a key: its physical position if it has one, else its keycode.
static func code_of(ev: InputEventKey) -> int:
	return int(ev.physical_keycode) if ev.physical_keycode != KEY_NONE else int(ev.keycode)


static func same_key(a: InputEventKey, b: InputEventKey) -> bool:
	return code_of(a) == code_of(b)


static func _signature(slots: Array) -> String:
	var parts := PackedStringArray()
	for ev in slots:
		parts.append("-" if ev == null else str(code_of(ev)))
	return ",".join(parts)


static func _to_data(ev: Variant) -> Dictionary:
	if ev == null:
		return {}
	if ev.physical_keycode != KEY_NONE:
		return {"phys": int(ev.physical_keycode)}
	return {"key": int(ev.keycode)}


static func _from_data(data: Variant) -> Variant:
	if data is Dictionary:
		var phys: Variant = data.get("phys", 0)
		if phys is int and phys > 0:
			return _make_key(phys, true)
		var key: Variant = data.get("key", 0)
		if key is int and key > 0:
			return _make_key(key, false)
	return null


## Saves one action. Actions that are back at their default aren't stored at all.
static func _save(id: String) -> void:
	if is_default(id):
		UserSettings.erase_value(SECTION, id)
	else:
		var data := []
		for ev in _slots[id]:
			data.append(_to_data(ev))
		UserSettings.set_value(SECTION, id, data)
	UserSettings.save()
