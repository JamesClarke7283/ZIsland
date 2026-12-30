# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Pack
extends RefCounted
## Everything a survivor carries. Slots 0 to 8 are the hotbar, 9 to 35 the backpack, 36 and 37 the two hands.
## Guns, tools and building parts all fit anywhere, and any two slots can trade places.
## The host counts the building parts. Where things sit is up to whoever carries them.

signal changed

const HAND := Parts.SLOTS          ## slot of the hand for the left mouse button, the next one is for the right
const SIZE := Parts.SLOTS + 2

var counts := {}                   ## building part -> how many
var slots: Array[String] = []      ## what sits in each slot, "" = empty
var _homeless: Array[String] = []  ## things that wait for a free slot

static var _codes: Array[String] = []


func _init() -> void:
	slots.resize(SIZE)
	slots.fill("")


func count(item: String) -> int:
	return int(counts.get(item, 0))


## Things the host counts, as opposed to guns.
static func counted(item: String) -> bool:
	return Parts.ITEMS.has(item) or Weapons.tooly(item)


## A gun or a tool, as opposed to something to build with.
static func is_gear(item: String) -> bool:
	return Weapons.is_gun(item) or Weapons.tooly(item)


## Something that can be set down in the world.
static func is_part(item: String) -> bool:
	return Parts.ITEMS.has(item) and not Parts.ITEMS[item].parts.is_empty()


static func icon(item: String, part := "") -> String:
	return Weapons.icon(item) if is_gear(item) else Parts.icon(item, part)


static func title(item: String) -> String:
	return Weapons.title(item) if is_gear(item) else String(Parts.ITEMS[item].title) if Parts.ITEMS.has(item) else ""


static func blurb(item: String) -> String:
	if Weapons.is_gun(item):
		return Weapons.DATA[item].blurb
	return Weapons.TOOLS[item].blurb if Weapons.tooly(item) else Parts.ITEMS[item].blurb if Parts.ITEMS.has(item) else ""


## A small number for everything a hand can show, to save friends the letters.
static func code(item: String) -> int:
	return maxi(everything().find(item), 0)


static func decode(n: int) -> String:
	return everything()[n] if n > 0 and n < everything().size() else ""


## Guns, tools, parts: all there is, always in the same order.
static func everything() -> Array[String]:
	if _codes.is_empty():
		_codes.append_array(["", "hammer"] + Weapons.ORDER + Weapons.TOOLS.keys() + Parts.ITEMS.keys())
	return _codes


## Fresh numbers from the host. New things find a seat, used up ones leave the backpack. The hotbar and the hands
## keep building parts, so building goes on as long as there is material for the next one.
func update(now: Dictionary) -> void:
	counts = now
	for item: String in now:
		if count(item) > 0 and counted(item) and not slots.has(item) and not _homeless.has(item):
			stow(item)
	_tidy()


## One less, before the host has said so.
func use(item: String) -> void:
	if count(item) > 0:
		counts[item] -= 1
		_tidy()


## Finds a seat: on the hotbar if possible, even in place of something that is used up.
func stow(item: String) -> int:
	for i in Parts.HOTBAR:
		if slots[i] == "":
			return _seat(i, item)
	for i in range(Parts.HOTBAR - 1, -1, -1):
		if Parts.ITEMS.has(slots[i]) and count(slots[i]) == 0:
			return _seat(i, item)
	for i in range(Parts.HOTBAR, Parts.SLOTS):
		if slots[i] == "":
			return _seat(i, item)
	_homeless.append(item)
	return -1


func _seat(i: int, item: String) -> int:
	slots[i] = item
	changed.emit()
	return i


## Gone for good, wherever it was.
func lose(item: String) -> void:
	_homeless.erase(item)
	for i in SIZE:
		if slots[i] == item:
			slots[i] = ""
	_tidy()


## Two slots trade places.
func swap(from: int, to: int) -> void:
	if from == to or from < 0 or to < 0 or from >= SIZE or to >= SIZE:
		return
	var item := slots[from]
	slots[from] = slots[to]
	slots[to] = item
	_tidy()


## The first empty slot between two numbers, or -1.
func free_slot(from := 0, to := Parts.SLOTS) -> int:
	for i in range(from, to):
		if slots[i] == "":
			return i
	return -1


func _tidy() -> void:
	for i in SIZE:
		var item := slots[i]
		if item == "" or count(item) > 0 or not counted(item):
			continue
		if not is_part(item) or i >= Parts.HOTBAR and i < Parts.SLOTS:
			slots[i] = ""
	if not _homeless.is_empty() and free_slot() >= 0:
		slots[free_slot()] = _homeless.pop_front()
	changed.emit()


func clear() -> void:
	counts = {}
	slots.fill("")
	_homeless.clear()
	changed.emit()


## What everybody starts out with.
func starter() -> void:
	clear()
	counts = Parts.STARTER.duplicate()
	slots[HAND] = "pistol"
	slots[HAND + 1] = "axe_wood"
	for item: String in counts:
		if not slots.has(item):
			stow(item)
