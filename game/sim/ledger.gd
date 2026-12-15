class_name Ledger
extends RefCounted
## The school's money, with a log of every change for checks and the finance screens.

signal changed(money: int)

## Instant Action's opening balance, seen in the original. No INI holds it.
# shortcut: a constant; challenges set StartingCash in their INI (M7).
const INSTANT_ACTION_CASH := 8000

## What selling returns, as measured in the original: half the cost (BuildingSalesScalar), times
## the condition left after decaying DecayRate per game second, rounded down to $10.
## Condition at which wear stops: the original's Portable Math settles at $240 of $750 from Day 14,
## the same day its class stops learning.
const WORN_OUT := 0.33  # read from the saves: condition stops at 0.330
var money := INSTANT_ACTION_CASH


var entries: Array[Dictionary] = []  # {"amount": int, "kind": String, "note": String}


func to_dict() -> Dictionary:
	return {"money": money, "entries": entries.duplicate(true)}


func from_dict(d: Dictionary) -> void:
	money = int(d["money"])
	entries.clear()
	for e: Dictionary in d["entries"]:
		entries.append({"amount": int(e["amount"]), "kind": String(e["kind"]), "note": String(e["note"])})


func can_afford(amount: int) -> bool:
	return amount <= money


## Takes `amount`; refuses (returns false, nothing changes) if there isn't enough.
# shortcut: refusing is assumed for purchases; daily charges use charge(), which can go negative.
func spend(amount: int, kind: String, note: String = "") -> bool:
	if not can_afford(amount):
		return false
	_add(-amount, kind, note)
	return true


## Takes `amount` even if the balance goes negative (running costs).
func charge(amount: int, kind: String, note: String = "") -> void:
	_add(-amount, kind, note)


func earn(amount: int, kind: String, note: String = "") -> void:
	_add(amount, kind, note)


static func sale_value(cost: int, decay_rate: float, age_seconds: float, sales_scalar: float = 0.5) -> int:
	var condition := clampf(1.0 - decay_rate * age_seconds, WORN_OUT, 1.0)
	var raw := float(cost) * sales_scalar * condition
	# A hair below a round number must still drop a step: the original shows $390 right after building an $800 item.
	return int(floor((raw - 1e-6) / 10.0)) * 10 if raw > 0.0 else 0


func _add(amount: int, kind: String, note: String) -> void:
	if amount == 0:
		return
	money += amount
	entries.append({"amount": amount, "kind": kind, "note": note})
	changed.emit(money)


## Formats an amount for the HUD and in-game cards.
static func format_money(amount: int) -> String:
	var sign_str := "-" if amount < 0 else ""
	var digits := str(absi(amount))
	var parts := PackedStringArray()
	var i := digits.length()
	while i > 3:
		i -= 3
		parts.append(digits.substr(i, 3))
	parts.append(digits.substr(0, i))
	parts.reverse()
	return "%s$%s" % [sign_str, ",".join(parts)]
