# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Weapons
## Every gun, blade and boom on the island.
## kind: gun | pellets | rocket | flame | zap. Angles are degrees, times are seconds.

const DATA := {
	"pistol": {
		title = "Pea Shooter", blurb = "Small, loud, never runs dry.", kind = "gun", model = "pistol",
		cost = 0, damage = 30.0, rate = 6.5, auto = false, mag = 12, reserve = -1, reload = 1.05,
		spread = 0.55, kick = 1.1, range = 80.0, pierce = 0, hold = "pistol", shake = 0.10, sound = "pistol",
	},
	"revolver": {
		title = "Big Iron", blurb = "Six reasons to stay polite.", kind = "gun", model = "revolver",
		cost = 600, damage = 95.0, rate = 2.7, auto = false, mag = 6, reserve = 60, reload = 1.8,
		spread = 0.35, kick = 3.4, range = 110.0, pierce = 1, hold = "pistol", shake = 0.30, sound = "revolver",
	},
	"smg": {
		title = "Buzz Bee", blurb = "Stings fourteen times a second.", kind = "gun", model = "smg",
		cost = 900, damage = 22.0, rate = 14.0, auto = true, mag = 32, reserve = 256, reload = 1.6,
		spread = 1.7, kick = 0.65, range = 60.0, pierce = 0, hold = "rifle", shake = 0.10, sound = "smg",
	},
	"shotgun": {
		title = "Boomstick", blurb = "Conversation ender.", kind = "pellets", model = "shotgun",
		cost = 1250, damage = 19.0, pellets = 10, rate = 1.35, auto = false, mag = 6, reserve = 48, reload = 0.42, by_shell = true,
		spread = 4.6, kick = 5.0, range = 32.0, pierce = 1, hold = "rifle", shake = 0.45, sound = "shotgun",
	},
	"rifle": {
		title = "Lawnmower", blurb = "Keeps the garden tidy.", kind = "gun", model = "rifle",
		cost = 1900, damage = 38.0, rate = 9.5, auto = true, mag = 30, reserve = 240, reload = 1.75,
		spread = 0.9, kick = 1.0, range = 120.0, pierce = 1, hold = "rifle", shake = 0.15, sound = "rifle",
	},
	"sniper": {
		title = "Long Goodbye", blurb = "Lines them up, takes them down.", kind = "gun", model = "sniper",
		cost = 2400, damage = 320.0, rate = 0.95, auto = false, mag = 5, reserve = 40, reload = 2.3,
		spread = 0.05, hip_spread = 4.0, kick = 6.0, range = 260.0, pierce = 5, hold = "rifle", shake = 0.5, scope = 14.0, sound = "sniper",
	},
	"flamer": {
		title = "Marshmallow Toaster", blurb = "Crispy outside, still undead inside.", kind = "flame", model = "flamer",
		cost = 3600, damage = 17.0, rate = 12.0, auto = true, mag = 100, reserve = 400, reload = 2.1,
		spread = 9.0, kick = 0.0, range = 9.5, pierce = 8, hold = "hip", shake = 0.05, sound = "flamer",
	},
	"launcher": {
		title = "Party Popper", blurb = "Everyone is invited.", kind = "rocket", model = "launcher",
		cost = 4800, damage = 420.0, radius = 5.0, rate = 1.1, auto = false, mag = 2, reserve = 20, reload = 2.0,
		spread = 0.2, kick = 6.0, range = 160.0, pierce = 0, hold = "shoulder", shake = 0.6, sound = "launcher",
	},
	"minigun": {
		title = "The Negotiator", blurb = "Talks are over.", kind = "gun", model = "minigun",
		cost = 6500, damage = 30.0, rate = 22.0, auto = true, mag = 200, reserve = 800, reload = 3.0, spin_up = 0.55,
		spread = 2.1, kick = 0.35, range = 90.0, pierce = 1, hold = "hip", shake = 0.12, slow = 0.72, sound = "minigun",
	},
	"zapper": {
		title = "Static Cling", blurb = "Hair-raising chain lightning.", kind = "zap", model = "zapper",
		cost = 8000, damage = 190.0, chain = 6, rate = 2.4, auto = true, mag = 14, reserve = 98, reload = 1.9,
		spread = 0.0, kick = 1.6, range = 38.0, pierce = 0, hold = "rifle", shake = 0.25, sound = "zapper",
	},
}

const ORDER := ["pistol", "revolver", "smg", "shotgun", "rifle", "sniper", "flamer", "launcher", "minigun", "zapper"]

## Axes and pickaxes. uses: blows until it breaks, work: how much of a tree or a rock one blow takes off.
const TOOLS := {
	"axe_wood": {title = "Wooden Axe", kind = "axe", tier = 0, uses = 80, work = 2.0, damage = 46.0, rate = 2.1, cost = {wood = 8}, blurb = "Trees become wood. Gets blunt soon"},
	"axe_stone": {title = "Stone Axe", kind = "axe", tier = 1, uses = 180, work = 3.0, damage = 62.0, rate = 2.1, cost = {wood = 5, stone = 10}, blurb = "Chops half as fast again, lasts twice as long"},
	"axe_metal": {title = "Metal Axe", kind = "axe", tier = 2, uses = 500, work = 4.5, damage = 88.0, rate = 2.1, cost = {wood = 5, metal = 10}, blurb = "Trees hate this one"},
	"pickaxe_wood": {title = "Wooden Pickaxe", kind = "pickaxe", tier = 0, uses = 80, work = 2.0, damage = 40.0, rate = 2.1, cost = {wood = 8}, blurb = "Stone, metal ore, and your own walls when you want to move them"},
	"pickaxe_stone": {title = "Stone Pickaxe", kind = "pickaxe", tier = 1, uses = 180, work = 3.0, damage = 54.0, rate = 2.1, cost = {wood = 5, stone = 10}, blurb = "Mines half as fast again, lasts twice as long"},
	"pickaxe_metal": {title = "Metal Pickaxe", kind = "pickaxe", tier = 2, uses = 500, work = 4.5, damage = 76.0, rate = 2.1, cost = {wood = 5, metal = 10}, blurb = "Makes short work of boulders"},
}
## An empty hand can chop too. It takes its time.
const FIST := {title = "Bare hands", kind = "fist", tier = 0, uses = 0, work = 1.0, damage = 24.0, rate = 2.3}

const MELEE := {title = "Slugger", damage = 85.0, reach = 2.3, arc = 0.2, rate = 1.45, shove = 6.0}
const GRENADE := {title = "Boom Fruit", cost = 250, damage = 380.0, radius = 5.5, fuse = 1.7, max = 10}

const MAX_LEVEL := 5
const LEVEL_NAMES := ["", "", " II", " III", " IV", " V"]


static func title(id: String, level := 1) -> String:
	if TOOLS.has(id):
		return TOOLS[id].title
	if not DATA.has(id):
		return ""
	return DATA[id].title + LEVEL_NAMES[clampi(level, 1, MAX_LEVEL)]


static func is_gun(id: String) -> bool:
	return DATA.has(id)


static func tooly(id: String) -> bool:
	return TOOLS.has(id)


## What an axe, a pickaxe or an empty hand can do.
static func tool(id: String) -> Dictionary:
	return TOOLS.get(id, FIST)


## Picture for the inventory and the corner of the screen.
static func icon(id: String) -> String:
	return "t_" + id if TOOLS.has(id) else "w_" + id


## For sentences: "the Boomstick", but never "the The Negotiator".
static func the(id: String) -> String:
	return "the " + String(DATA[id].title).trim_prefix("The ")


static func damage_scale(level: int) -> float:
	return pow(1.55, level - 1)


static func mag_size(id: String, level: int) -> int:
	var m: int = DATA[id].mag
	return m + int(m * 0.25 * (level - 1)) if m > 2 else m + (level - 1) / 2


static func reserve_size(id: String, level: int) -> int:
	var r: int = DATA[id].reserve
	return r if r < 0 else int(r * (1.0 + 0.2 * (level - 1)))


static func ammo_cost(id: String) -> int:
	return maxi(100, roundi(DATA[id].cost * 0.22 / 50.0) * 50)


static func upgrade_cost(id: String, level: int) -> int:
	var base := maxf(DATA[id].cost, 700.0)
	return roundi(base * (0.9 + 0.75 * (level - 1)) / 50.0) * 50
