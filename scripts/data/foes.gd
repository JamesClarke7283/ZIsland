# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright(C) 2026 James David Clarke <james@jamesdavidclarke.com>
class_name Foes
## Zombie families. Health is for wave 1 and grows with [method health_scale].

const WALKER := 0
const RUNNER := 1
const BRUTE := 2
const BLOATER := 3
const SPITTER := 4
const BOSS := 5

const DATA: Array[Dictionary] = [
	{
		name = "Shambler", model = "z_walker", hp = 78.0, speed = 1.55, speed_max = 3.3, damage = 13.0, rate = 1.1, reach = 1.15,
		smash = 16.0, points = 50, scale = 1.0, radius = 0.34, height = 1.75, walk = "shamble",
	},
	{
		name = "Sprinter", model = "z_runner", hp = 60.0, speed = 4.3, speed_max = 5.7, damage = 10.0, rate = 0.8, reach = 1.1,
		smash = 11.0, points = 65, scale = 1.0, radius = 0.30, height = 1.7, walk = "sprint",
	},
	{
		name = "Bulldozer", model = "z_brute", hp = 520.0, speed = 1.5, speed_max = 2.5, damage = 34.0, rate = 1.7, reach = 1.7,
		smash = 85.0, points = 220, scale = 1.18, radius = 0.62, height = 2.2, walk = "stomp",
	},
	{
		name = "Gasbag", model = "z_bloater", hp = 170.0, speed = 1.35, speed_max = 2.2, damage = 14.0, rate = 1.3, reach = 1.2,
		smash = 14.0, points = 90, scale = 1.05, radius = 0.5, height = 1.75, walk = "waddle",
	},
	{
		name = "Loogie", model = "z_spitter", hp = 85.0, speed = 1.7, speed_max = 2.6, damage = 9.0, rate = 1.2, reach = 1.1,
		smash = 11.0, points = 80, scale = 1.0, radius = 0.34, height = 1.7, walk = "shamble",
	},
	{
		name = "Captain Rotbeard", model = "z_boss", hp = 3400.0, speed = 1.9, speed_max = 2.8, damage = 42.0, rate = 1.6, reach = 2.3,
		smash = 160.0, points = 1500, scale = 1.75, radius = 0.85, height = 3.1, walk = "stomp",
	},
]

## Where a bullet landed.
const HEAD := 0
const BODY := 1
const ARM_L := 2
const ARM_R := 3
const LEG_L := 4
const LEG_R := 5

const PART_DAMAGE := [3.0, 1.0, 0.65, 0.65, 0.6, 0.6]
## Share of full health a limb takes before it comes off.
const PART_HEALTH := [0.0, 0.0, 0.34, 0.34, 0.36, 0.36]

const SHIRTS := ["#4f8fdc", "#e2574c", "#f2b33d", "#6bbf59", "#9b6bd3", "#ef7fa8", "#48b8b0", "#f0f0ea", "#ff8a3c", "#7b8794"]
const PANTS := ["#3d4f7c", "#5b4636", "#4a4a5a", "#6b7f4f", "#7a4b5f", "#2f5d62", "#8a7350"]
const HAIRS := ["#3b2a20", "#8a5a2b", "#d9b36a", "#c4552d", "#5a5a66", "#2b2b38", "#a3a3a8", "#7a4fa0"]
const SKINS := ["#8fcf6a", "#7cc47e", "#a5cf62", "#79bfa0", "#9fc98a", "#86b85f"]


static func health_scale(wave: int) -> float:
	if wave <= 10:
		return 1.0 + 0.14 * (wave - 1)
	return 2.26 * pow(1.085, wave - 10)


static func health(kind: int, wave: int, players: int) -> float:
	var h: float = DATA[kind].hp * health_scale(wave)
	if kind == BOSS:
		h *= 0.75 + 0.25 * (wave / 5)
		h *= 1.0 + 0.6 * (players - 1)
	return h


static func speed(kind: int, wave: int, roll: float) -> float:
	var d := DATA[kind]
	var t := clampf((wave - 1) / 16.0, 0.0, 1.0)
	return lerpf(d.speed, d.speed_max, t * 0.75 + roll * 0.25) * lerpf(0.88, 1.12, roll)


## How many zombies a wave brings.
static func wave_size(wave: int, players: int) -> int:
	var n := 7.0 + 3.4 * wave + 0.16 * wave * wave
	return mini(int(n * (1.0 + 0.65 * (players - 1))), 600)


static func is_boss_wave(wave: int) -> bool:
	return wave % 5 == 0


## Picks who climbs out of the ground next.
static func pick(wave: int, rng: RandomNumberGenerator) -> int:
	var w := [
		10.0,
		0.0 if wave < 3 else minf(1.2 + wave * 0.35, 9.0),
		0.0 if wave < 6 else minf(0.25 + (wave - 6) * 0.12, 2.4),
		0.0 if wave < 4 else minf(0.6 + (wave - 4) * 0.12, 2.6),
		0.0 if wave < 5 else minf(0.7 + (wave - 5) * 0.14, 2.8),
	]
	var sum := 0.0
	for x: float in w:
		sum += x
	var r := rng.randf() * sum
	for i in w.size():
		r -= w[i]
		if r <= 0.0:
			return i
	return WALKER
