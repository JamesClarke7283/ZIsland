# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Parts
## Everything that can be crafted and built.
## slot: edge (stands on a grid line), flat (floor of a 3 x 3 m square), slope (fills a square), spot (small, 1.5 m grid)
## frame parts hold each other up; the rest only stands on something.

const TIERS := ["wood", "stone", "metal"]
const TIER_NAMES := ["Wood", "Stone", "Metal"]
const TIER_COLOURS := [Color("#c98d52"), Color("#b9b3cc"), Color("#7f93b5")]
const WOOD := 0
const STONE := 1
const METAL := 2

## mats: how much of its material a part takes. cost: for parts that only come in one kind.
const DATA := {
	"wall": {title = "Wall", slot = "edge", tiers = true, frame = true, tall = 3.0, mats = 10, hp = [900.0, 4500.0, 20000.0]},
	"stairs": {title = "Ramp", slot = "slope", tiers = true, frame = true, tall = 3.0, mats = 10, hp = [800.0, 4000.0, 20000.0]},
	"floor": {title = "Ceiling", slot = "flat", tiers = true, frame = true, tall = 0.2, mats = 10, hp = [700.0, 3500.0, 20000.0]},
	"roof": {title = "Roof", slot = "slope", tiers = true, frame = true, tall = 1.5, mats = 10, hp = [700.0, 3500.0, 20000.0]},
	"window": {title = "Window", slot = "edge", tiers = true, frame = true, tall = 3.0, mats = 12, hp = [800.0, 4000.0, 20000.0]},
	"door": {title = "Door", slot = "edge", tiers = true, frame = true, tall = 3.0, mats = 15, hp = [2600.0, 10000.0, 26000.0]},
	"fence": {title = "Fence", slot = "edge", tiers = true, frame = false, tall = 1.0, mats = 5, hp = [450.0, 2200.0, 20000.0]},
	"spikes": {title = "Spikes", slot = "spot", tiers = false, frame = false, tall = 0.6, cost = {wood = 10, stone = 4}, mend = {wood = 2}, hp = [500.0]},
	"wire": {title = "Barbed Wire", slot = "edge", tiers = false, frame = false, tall = 0.7, cost = {metal = 4}, mend = {metal = 1}, hp = [600.0]},
	"mine": {title = "Boom Pad", slot = "spot", tiers = false, frame = false, tall = 0.2, cost = {metal = 6, points = 50}, mend = {metal = 1}, hp = [40.0]},
	"turret": {title = "Turret", slot = "spot", tiers = false, frame = false, tall = 1.4, cost = {metal = 30, points = 900}, mend = {metal = 4}, hp = [900.0]},
	"torch": {title = "Torch", slot = "spot", tiers = false, frame = false, tall = 1.9, cost = {wood = 4}, mend = {wood = 1}, hp = [150.0]},
	"vendor": {title = "Brain-O-Matic", slot = "spot", tiers = false, frame = false, tall = 2.4, cost = {wood = 40, stone = 40, metal = 40}, mend = {metal = 3}, hp = [4000.0]},
}

## The three ways to hold a plank, a slab or a plate.
const ANGLES := ["wall", "stairs", "floor"]

## What goes into the backpack. An item with several parts can be tilted while building.
const ITEMS := {
	"plank_wood": {title = "Wood Plank", tier = 0, parts = ANGLES, blurb = "Upright a wall, slanted a ramp, flat a ceiling"},
	"plank_stone": {title = "Stone Slab", tier = 1, parts = ANGLES, blurb = "Same tricks as a plank, five times as tough"},
	"plank_metal": {title = "Metal Plate", tier = 2, parts = ANGLES, blurb = "No zombie gets through. They walk around it"},
	"window_wood": {title = "Wood Window", tier = 0, parts = ["window"], blurb = "Shoot out of it, then board it up"},
	"window_stone": {title = "Stone Window", tier = 1, parts = ["window"], blurb = "Shoot out of it for longer"},
	"window_metal": {title = "Metal Window", tier = 2, parts = ["window"], blurb = "The frame never breaks. Board up the hole"},
	"door_wood": {title = "Wood Door", tier = 0, parts = ["door"], blurb = "Opens for you, not for them"},
	"door_stone": {title = "Stone Door", tier = 1, parts = ["door"], blurb = "The bouncer of doors"},
	"door_metal": {title = "Metal Door", tier = 2, parts = ["door"], blurb = "Knocking takes them all night"},
	"roof_wood": {title = "Wood Roof", tier = 0, parts = ["roof"], blurb = "A pointy hat for your house"},
	"roof_stone": {title = "Stone Roof", tier = 1, parts = ["roof"], blurb = "A pointy helmet for your house"},
	"roof_metal": {title = "Metal Roof", tier = 2, parts = ["roof"], blurb = "Shiny side up"},
	"fence_wood": {title = "Wood Fence", tier = 0, parts = ["fence"], blurb = "Waist high. Slows them down"},
	"fence_stone": {title = "Stone Fence", tier = 1, parts = ["fence"], blurb = "Waist high and stubborn"},
	"fence_metal": {title = "Metal Fence", tier = 2, parts = ["fence"], blurb = "Waist high. They have to go around"},
	"spikes": {title = "Spikes", tier = 0, parts = ["spikes"], blurb = "Hurts everyone who shuffles over"},
	"wire": {title = "Barbed Wire", tier = 0, parts = ["wire"], blurb = "Sticky, prickly, slow going"},
	"mine": {title = "Boom Pad", tier = 0, parts = ["mine"], blurb = "One step, one boom"},
	"turret": {title = "Turret", tier = 0, parts = ["turret"], blurb = "Shoots so you can snack"},
	"torch": {title = "Torch", tier = 0, parts = ["torch"], blurb = "Light for the long nights"},
	"vendor": {title = "Brain-O-Matic", tier = 2, parts = ["vendor"], blurb = "Your own shop. The pickaxe knocks it loose to move it"},
	"clock": {title = "Snooze Button", tier = 0, parts = [], blurb = "Five more minutes before the zombies come"},
	"grenade": {title = "Boom Fruit", tier = 0, parts = [], icon = "w_grenade", blurb = "Hold it, click, and look away"},
}

## Everything that can be crafted, row by row.
const RECIPES := [
	["axe_wood", "pickaxe_wood", "plank_wood", "door_wood", "window_wood", "roof_wood", "fence_wood", "torch", "spikes"],
	["axe_stone", "pickaxe_stone", "plank_stone", "door_stone", "window_stone", "roof_stone", "fence_stone", "wire", "mine"],
	["axe_metal", "pickaxe_metal", "plank_metal", "door_metal", "window_metal", "roof_metal", "fence_metal", "turret", "vendor"],
]
const HOTBAR := 9
const SLOTS := 36              ## the hotbar plus three rows of nine
const STARTER := {"axe_wood": 1, "pickaxe_wood": 1, "plank_wood": 6, "door_wood": 1, "grenade": 2}
const STACK := 99

const PLANKS := 5              ## boards over a window or a door
const PLANK_HP := 200.0
const PLANK_WOOD := 2
const PLANK_POINTS := 10


static func model(id: String, tier: int) -> String:
	return "res://assets/models/kit/%s.glb" % (("%s_%s" % [id, TIERS[tier]]) if DATA[id].tiers else id)


## Metal plates shrug off everything the horde does. Doors and windows have weak spots, so those can be worn down.
static func proof(id: String, tier: int) -> bool:
	return tier == METAL and id in ["wall", "stairs", "floor", "roof", "fence"]


## The backpack item a part is built from.
static func item_of(id: String, tier: int) -> String:
	if not DATA[id].tiers:
		return id
	return "%s_%s" % ["plank" if id in ANGLES else id, TIERS[tier]]


## What crafting an item takes: material -> amount.
static func cost(item: String) -> Dictionary:
	if Weapons.TOOLS.has(item):
		return Weapons.TOOLS[item].cost
	var it: Dictionary = ITEMS[item]
	if it.parts.is_empty():
		return {}
	var d: Dictionary = DATA[it.parts[0]]
	return {TIERS[it.tier]: int(d.mats)} if d.tiers else d.cost


## As many of one thing as anybody can carry.
static func most(item: String) -> int:
	return int(Weapons.GRENADE.max) if item == "grenade" else 1 if Weapons.is_gun(item) else STACK


## One blow of the hammer.
static func mend_cost(id: String, tier: int) -> Dictionary:
	var d: Dictionary = DATA[id]
	return {TIERS[tier]: maxi(1, ceili(int(d.mats) * 0.2))} if d.tiers else d.mend


static func hp(id: String, tier: int) -> float:
	return DATA[id].hp[tier if DATA[id].tiers else 0]


static func title(id: String, tier: int) -> String:
	return ("%s %s" % [TIER_NAMES[tier], DATA[id].title]) if DATA[id].tiers else DATA[id].title


## Blows of a pickaxe that knock a part loose, so it can go somewhere else.
static func blows(id: String, tier: int) -> int:
	if not DATA[id].frame:
		return 4 if id == "vendor" else 2
	return 3 + tier


## The picture of an item. Planks, slabs and plates show how they are held.
static func icon(item: String, part := "") -> String:
	var it: Dictionary = ITEMS.get(item, {})
	if it.is_empty():
		return ""
	if it.parts.is_empty():
		return it.get("icon", item)
	var id: String = part if part in it.parts else it.parts[0]
	return "p_" + (("%s_%s" % [id, TIERS[it.tier]]) if DATA[id].tiers else id)


## "10 wood", "30 metal and 900 points"
static func cost_text(c: Dictionary) -> String:
	var bits := PackedStringArray()
	for k: String in c:
		bits.append("%d %s" % [c[k], k])
	return ", ".join(bits.slice(0, -1)) + " and " + bits[-1] if bits.size() > 1 else "".join(bits)
