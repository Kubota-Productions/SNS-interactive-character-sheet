extends Node3D

const HistoryPanelScript := preload("res://code/diceroller/dice_history_panel.gd")
const FormulaPanelScript := preload("res://code/diceroller/dice_formula_panel.gd")

## Sent when every die of a formula has stopped and the numbers have been added up (only for
## rolls made on this computer). `rolled` is a rolled formula, see dice_formula.gd.
signal formula_finished(formula_text: String, formula_name: String, rolled: Array, total: int)

## A die that still hasn't settled after this many seconds is stopped by hand.
const MAX_ROLL_SECONDS := 12.0
## A formula's dice start in rows of this many, side by side...
const DICE_PER_ROW := 8
## ...this far apart (sideways, and toward the back wall from one row to the next).
const DICE_SPACING := Vector2(2.4, 2.6)

@export var d2_scene: PackedScene
@export var d4_scene: PackedScene
@export var d6_scene: PackedScene
@export var d8_scene: PackedScene
@export var d10_scene: PackedScene
@export var d12_scene: PackedScene
@export var d20_scene: PackedScene

@onready var spawn_point: Node3D = $SubViewportContainer/SpawnPoint
@onready var dice_container: Node3D = $SubViewportContainer/DiceContainer


@export var camera_2d: Camera2D = null

# The die that was just thrown and is still rolling, and how many sides it has.
var _rolling_die: Node = null
var _rolling_sides: int = 0

# The formula roll that is going on, if any: {"terms", "name", "dice" (the dice that were thrown),
# "elapsed" (seconds since the throw)}. Empty when no formula is rolling.
var _formula: Dictionary = {}


func _ready() -> void:
	print("DiceRoller ready. Buttons connected via signals.")

	# The "Roll history" button and panel (the rolls are kept by /root/Lobby/DiceSync).
	add_child(HistoryPanelScript.new())

	# The dice formulas (saved ones like 4d6 or 2d12+2d2), shown in the dice buttons' window.
	var formulas := FormulaPanelScript.new()
	formulas.roller = self
	add_child(formulas)


## When the die that was thrown comes to rest, its number is written to the roll history.
func _process(delta: float) -> void:
	if not _formula.is_empty():
		_watch_formula(delta)

	if _rolling_die == null:
		return
	if not is_instance_valid(_rolling_die):
		_rolling_die = null
		return
	if _rolling_die.get("has_stopped_rolling") != true:
		return

	var label = _rolling_die.get("dice_number_label")
	var sides := _rolling_sides
	_rolling_die = null
	if label != null and String(label.text).is_valid_int():
		var sync := get_node_or_null("/root/Lobby/DiceSync")
		if sync != null:
			sync.report_roll(sides, int(label.text))


func _sides_of(die_packed_scene: PackedScene) -> int:
	if die_packed_scene == d2_scene:
		return 2
	if die_packed_scene == d4_scene:
		return 4
	if die_packed_scene == d6_scene:
		return 6
	if die_packed_scene == d8_scene:
		return 8
	if die_packed_scene == d10_scene:
		return 10
	if die_packed_scene == d12_scene:
		return 12
	if die_packed_scene == d20_scene:
		return 20
	return 0

func roll_dice(die_packed_scene: PackedScene) -> void:
	_formula = {}  # a formula that was still rolling is replaced
	for child in spawn_point.get_children():
		child.queue_free()
	var die_instance: RigidBody3D = die_packed_scene.instantiate()
	spawn_point.add_child(die_instance)
	

	# Apply random impulse and torque
	
	var direction = Vector3(randf_range(-1,1), 0, randf_range(-1,-1)).normalized()
	var magnitude = randf_range(5,15) 
	#var push = Vector3(randf_range(-10,10), randf_range(-0.1,0.1), randf_range(-10,10))
	die_instance.linear_velocity = direction * magnitude
	die_instance.angular_velocity = direction * magnitude

	# Remember this die, so the result can be recorded once it has stopped. (A die that is
	# replaced by a new throw before it stops is not recorded.)
	_rolling_die = die_instance
	_rolling_sides = _sides_of(die_packed_scene)

	print("Rolled dice: %s" % die_instance)

# --- Formulas ---

func _scene_of(sides: int) -> PackedScene:
	match sides:
		2: return d2_scene
		4: return d4_scene
		6: return d6_scene
		8: return d8_scene
		10: return d10_scene
		12: return d12_scene
		20: return d20_scene
	return null


## Throws every die of a formula onto the table at once. `terms` is what DiceFormula.parse gives.
## When the last die has stopped, the numbers are added up, written to the roll history and
## formula_finished is sent. Returns false if the formula can't be thrown.
func roll_formula(terms: Array, formula_name: String = "") -> bool:
	var sides_list := DiceFormula.dice_sides(terms)
	if sides_list.is_empty() or sides_list.size() > DiceFormula.MAX_DICE:
		return false
	var scenes: Array[PackedScene] = []
	for sides in sides_list:
		var scene := _scene_of(int(sides))
		if scene == null:
			push_warning("Dice roller: there is no scene for a d%d." % int(sides))
			return false
		scenes.append(scene)

	for child in spawn_point.get_children():
		child.queue_free()  # the dice of the last roll
	_rolling_die = null  # a single die that was still rolling is replaced

	var dice: Array = []
	for i in scenes.size():
		var die := scenes[i].instantiate() as RigidBody3D
		die.position = _spawn_offset(i, scenes.size())  # (set before it enters the tree)
		spawn_point.add_child(die)
		_throw(die)
		dice.append(die)

	_formula = {"terms": terms, "name": formula_name, "dice": dice, "elapsed": 0.0}
	return true


## Where a die of a formula starts, relative to the spawn point: in rows, side by side, each row
## a little higher than the one before so the dice don't start inside each other.
func _spawn_offset(index: int, count: int) -> Vector3:
	var row := floori(float(index) / DICE_PER_ROW)
	var column := index % DICE_PER_ROW
	var in_row := mini(DICE_PER_ROW, count - row * DICE_PER_ROW)
	var x := (column - (in_row - 1) / 2.0) * DICE_SPACING.x
	return Vector3(
		x + randf_range(-0.2, 0.2),
		row * 2.2 + randf_range(0.0, 0.4),
		-row * DICE_SPACING.y + randf_range(-0.2, 0.2))


## Throws one die the same way the single-die buttons do.
func _throw(die: RigidBody3D) -> void:
	var direction := Vector3(randf_range(-1, 1), 0, -1).normalized()
	var magnitude := randf_range(5, 15)
	die.linear_velocity = direction * magnitude
	die.angular_velocity = direction * magnitude


## Waits for all the dice of the formula to stop, then finishes the roll.
func _watch_formula(delta: float) -> void:
	_formula["elapsed"] += delta
	var all_stopped := true
	for die in _formula["dice"]:
		if not is_instance_valid(die):
			_formula = {}  # the dice were cleared away: another roll replaced this one
			return
		if die.get("has_stopped_rolling") != true:
			all_stopped = false
			if float(_formula["elapsed"]) > MAX_ROLL_SECONDS:
				die.linear_velocity = Vector3.ZERO  # it shows its number on its next frame
	if all_stopped:
		_finish_formula()


## Reads the number off every die, adds them up as the formula says and records the roll.
func _finish_formula() -> void:
	var terms: Array = _formula["terms"]
	var formula_name: String = _formula["name"]
	var results := []
	for die in _formula["dice"]:
		var label = die.get("dice_number_label")
		if label == null or not String(label.text).is_valid_int():
			_formula = {}
			push_warning("Dice roller: a die has no number, so the formula roll is not recorded.")
			return
		results.append(int(label.text))
	_formula = {}

	var rolled := DiceFormula.build_rolled(terms, results)
	if rolled.is_empty():
		push_warning("Dice roller: the numbers on the dice don't fit the formula, so the roll is not recorded.")
		return

	var sync := get_node_or_null("/root/Lobby/DiceSync")
	if sync != null:
		sync.report_formula_roll(rolled, formula_name)
	formula_finished.emit(DiceFormula.text_of_rolled(rolled), formula_name, rolled, DiceFormula.total_of(rolled))


# --- Button signal handlers ---
func _on_d_2_button_pressed() -> void:
	roll_dice(d2_scene)

func _on_d_4_button_pressed() -> void:
	roll_dice(d4_scene)

func _on_d_6_button_pressed() -> void:
	roll_dice(d6_scene)

func _on_d_8_button_pressed() -> void:
	roll_dice(d8_scene)

func _on_d_10_button_pressed() -> void:
	roll_dice(d10_scene)

func _on_d_12_button_pressed() -> void:
	roll_dice(d12_scene)

func _on_d_20_button_pressed() -> void:
	roll_dice(d20_scene)
	


	
		
