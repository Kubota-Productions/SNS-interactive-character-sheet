class_name DiceFormula
extends RefCounted
## Dice formulas: "4d6", "2d12+2d2", "1d20+5", "3d8-1d4+2"...
##
## A formula is dice and plain numbers joined with + and -. A die is [how many]d[sides]: "d6" is
## the same as "1d6". Spaces don't matter and neither do capitals.
##
## This script only reads and checks formulas and adds results up; it never rolls anything
## (dice_roller.gd throws the dice, dice_sync.gd keeps the history).
##
## Three shapes of data come up, all made of ordinary arrays and dictionaries:
##
##   parse(text)  ->  {"ok": bool, "error": String, "text": "2d12+2d2+3", "dice": 4,
##                     "terms": [{"sign": 1, "sides": 12, "count": 2},
##                               {"sign": 1, "sides": 2,  "count": 2},
##                               {"sign": 1, "sides": 0,  "count": 3}]}      (sides 0 = a plain number)
##
##   a ROLLED formula (what the history stores, one entry per part of the formula):
##                    [[1, 12, [7, 3]], [1, 2, [1, 2]], [1, 0, [3]]]            = [sign, sides, results]
##
##   a SAVED formula:  {"name": "Fireball", "formula": "8d6"}

## The dice the game has. (dice_sync.gd and dice_roller.gd go by this list too.)
const SIDES := [2, 4, 6, 8, 10, 12, 20]
## At most this many dice are thrown at once (they are real dice on a real table).
const MAX_DICE := 30
const MAX_TERMS := 12
## The biggest plain number in a formula.
const MAX_NUMBER := 999
const MAX_TEXT := 100
const MAX_NAME := 40
## How many formulas one sheet can keep.
const MAX_SAVED := 40


# ------------------------------------------------------------------ reading a formula

static func parse(text: String) -> Dictionary:
	var result := {"ok": false, "error": "", "text": "", "dice": 0, "terms": []}

	var src := text.to_lower()
	for blank in [" ", "\t", "\n", "\r"]:
		src = src.replace(blank, "")
	var length := src.length()
	if length == 0:
		result["error"] = "Type a formula, for example 2d6+3."
		return result
	if length > MAX_TEXT:
		result["error"] = "That formula is too long."
		return result

	var terms: Array = []
	var dice := 0
	var pos := 0
	while pos < length:
		# Every part but the first one starts with a + or a -.
		var mult := 1
		var c := src[pos]
		if c == "+" or c == "-":
			mult = -1 if c == "-" else 1
			pos += 1
		elif not terms.is_empty():
			result["error"] = "Put a + or - between the parts, like 2d6+3."
			return result

		var digits := _read_digits(src, pos)
		pos += digits.length()

		if pos < length and src[pos] == "d":
			pos += 1
			var sides_text := _read_digits(src, pos)
			pos += sides_text.length()
			if sides_text.is_empty():
				result["error"] = "Say which die comes after the d, like d6."
				return result
			if digits.length() > 3 or sides_text.length() > 3:
				result["error"] = "That number is too big."
				return result
			var count := 1 if digits.is_empty() else digits.to_int()
			var sides := sides_text.to_int()
			if count < 1:
				result["error"] = "You can't roll 0 dice."
				return result
			if not (sides in SIDES):
				result["error"] = "There is no d%d. The dice are %s." % [sides, _sides_text()]
				return result
			dice += count
			if dice > MAX_DICE:
				result["error"] = "That is too many dice (the most is %d at once)." % MAX_DICE
				return result
			terms.append({"sign": mult, "sides": sides, "count": count})
		else:
			if digits.is_empty():
				if pos >= length:
					result["error"] = "A formula can't end with + or -."
				else:
					result["error"] = "I don't understand \"%s\"." % src.substr(pos, 5)
				return result
			if digits.length() > 3 or digits.to_int() > MAX_NUMBER:
				result["error"] = "Numbers can't be bigger than %d." % MAX_NUMBER
				return result
			terms.append({"sign": mult, "sides": 0, "count": digits.to_int()})

		if terms.size() > MAX_TERMS:
			result["error"] = "That formula has too many parts (the most is %d)." % MAX_TERMS
			return result

	if dice == 0:
		result["error"] = "A formula needs at least one die, like 2d6."
		return result

	result["ok"] = true
	result["terms"] = terms
	result["dice"] = dice
	result["text"] = text_of_terms(terms)
	return result


static func _read_digits(src: String, from: int) -> String:
	var end := from
	while end < src.length() and src[end] >= "0" and src[end] <= "9":
		end += 1
	return src.substr(from, end - from)


static func _sides_text() -> String:
	var names := PackedStringArray()
	for sides in SIDES:
		names.append("d%d" % sides)
	return ", ".join(names)


## The formula written the standard way: "2d12+2d2+3".
static func text_of_terms(terms: Array) -> String:
	var out := ""
	for i in terms.size():
		var t: Dictionary = terms[i]
		var part := ("%dd%d" % [t["count"], t["sides"]]) if int(t["sides"]) > 0 else str(t["count"])
		if int(t["sign"]) < 0:
			out += "-" + part
		else:
			out += part if i == 0 else "+" + part
	return out


## The sides of every die the formula throws, in the order the parts are written.
static func dice_sides(terms: Array) -> Array:
	var list := []
	for t in terms:
		if int(t["sides"]) > 0:
			for i in int(t["count"]):
				list.append(int(t["sides"]))
	return list


# ------------------------------------------------------------------ adding results up

## Joins the formula and the numbers on the dice (`results`, one per die, in dice_sides order)
## into a rolled formula. Returns an empty array if the numbers don't fit the formula.
static func build_rolled(terms: Array, results: Array) -> Array:
	var rolled := []
	var next := 0
	for t in terms:
		var sides := int(t["sides"])
		if sides == 0:
			rolled.append([int(t["sign"]), 0, [int(t["count"])]])
			continue
		var group := []
		for i in int(t["count"]):
			if next >= results.size():
				return []
			var value: Variant = results[next]
			next += 1
			if typeof(value) != TYPE_INT or value < 1 or value > sides:
				return []
			group.append(int(value))
		rolled.append([int(t["sign"]), sides, group])
	if next != results.size():
		return []
	return rolled


static func total_of(rolled: Array) -> int:
	var total := 0
	for part in rolled:
		var sum := 0
		for value in part[2]:
			sum += int(value)
		total += int(part[0]) * sum
	return total


## "2d12+2d2+3", worked out from a rolled formula.
static func text_of_rolled(rolled: Array) -> String:
	var terms := []
	for part in rolled:
		var sides := int(part[1])
		terms.append({"sign": int(part[0]), "sides": sides, "count": (part[2] as Array).size() if sides > 0 else int(part[2][0])})
	return text_of_terms(terms)


## "(7 + 3) + (1 + 2) + 3": the numbers that were rolled, laid out like the formula.
static func describe(rolled: Array) -> String:
	var out := ""
	for i in rolled.size():
		var part: Array = rolled[i]
		var numbers := PackedStringArray()
		for value in part[2]:
			numbers.append(str(value))
		var text := " + ".join(numbers)
		if int(part[1]) > 0 and numbers.size() > 1:
			text = "(" + text + ")"
		if int(part[0]) < 0:
			out += ("-" if i == 0 else " - ") + text
		else:
			out += text if i == 0 else " + " + text
	return out


## A rolled formula that came from the network or from a save, checked part by part.
## Returns a clean copy, or an empty array if anything about it is wrong.
static func clean_rolled(raw: Variant) -> Array:
	if typeof(raw) != TYPE_ARRAY:
		return []
	var parts: Array = raw
	if parts.is_empty() or parts.size() > MAX_TERMS:
		return []

	var clean := []
	var dice := 0
	for part in parts:
		if typeof(part) != TYPE_ARRAY or (part as Array).size() != 3:
			return []
		var mult: Variant = part[0]
		var sides: Variant = part[1]
		var values: Variant = part[2]
		if typeof(mult) != TYPE_INT or (mult != 1 and mult != -1):
			return []
		if typeof(sides) != TYPE_INT or typeof(values) != TYPE_ARRAY:
			return []
		var numbers: Array = []
		if sides == 0:  # a plain number
			if (values as Array).size() != 1 or typeof(values[0]) != TYPE_INT or values[0] < 0 or values[0] > MAX_NUMBER:
				return []
			numbers.append(values[0])
		else:
			if not (sides in SIDES) or (values as Array).is_empty():
				return []
			dice += (values as Array).size()
			if dice > MAX_DICE:
				return []
			for value in values:
				if typeof(value) != TYPE_INT or value < 1 or value > sides:
					return []
				numbers.append(value)
		clean.append([mult, sides, numbers])

	if dice == 0:
		return []
	return clean


# ------------------------------------------------------------------ the formulas a sheet keeps

## A list of saved formulas ({"name", "formula"}) made safe: every formula is read again and
## written the standard way, and anything that isn't a proper formula is dropped.
static func clean_saved(raw: Variant) -> Array[Dictionary]:
	var clean: Array[Dictionary] = []
	if typeof(raw) != TYPE_ARRAY:
		return clean
	for item in raw:
		if clean.size() >= MAX_SAVED:
			break
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var parsed := parse(str(item.get("formula", "")))
		if not parsed["ok"]:
			continue
		clean.append({
			"name": str(item.get("name", "")).strip_edges().left(MAX_NAME),
			"formula": parsed["text"],
		})
	return clean
