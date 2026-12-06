class_name Balance
extends RefCounted
## 全部可调数值集中在这里（需求：塔价、射程、伤害、升级费用应方便调整）

# ---------- 地图与网格 ----------
const CELL := 56
const COLS := 30
const ROWS := 16
const MAP_ORIGIN := Vector2(120, 92)

# ---------- 经济 ----------
const START_GOLD := 384
## 波间准备时间（秒）；第一波之前不限时
const PREP_TIME := 20.0
const START_LIVES := 20
const SELL_RATIO := 0.6          # 卖出返还已投入的比例

# ---------- 敌人 ----------
const ENEMIES := {
	"mist": {
		"name": "饿鬼",
		"hp": 40.0, "speed": 52.0, "radius": 15.0,
		"reward": 6, "color": Color(0.86, 0.90, 0.98),
		"damage_to_life": 1,
	},
	"fast_mist": {
		"name": "馋鬼",
		"hp": 24.0, "speed": 96.0, "radius": 12.0,
		"reward": 5, "color": Color(0.66, 0.96, 1.0),
		"damage_to_life": 1,
	},
	"thick_mist": {
		"name": "大胃王",
		"hp": 150.0, "speed": 33.0, "radius": 17.0,
		"reward": 13, "color": Color(0.64, 0.68, 0.90),
		"damage_to_life": 2,
	},
}

# ---------- 塔 ----------
# kind: single 单体 / slow 群体减速(0伤) / lock 锁定叠漆
# costs: [建造价, 升到2级费, 升到3级费]；其余数组按等级 1/2/3 索引
const TOWERS := {
	"lantern": {
		"name": "南后街花灯摊",
		"kind": "single",
		"costs": [55, 40, 65],
		"range_cells": [3.00, 3.25, 3.50],
		"interval": [0.75, 0.70, 0.65],
		"damage": [26.0, 34.0, 44.0],
		"proj_speed": 620.0,
		"color": Color(1.0, 0.78, 0.36),
		"desc": "单体补漏 · 专打最靠近鱼丸摊的馋鬼",
	},
	"tea": {
		"name": "茉莉茶摊",
		"kind": "slow",
		"costs": [75, 50, 80],
		"range_cells": [2.00, 2.25, 2.50],
		"interval": [1.0, 1.0, 1.0],
		"damage": [0.0, 0.0, 0.0],
		"slow_rate": [0.30, 0.36, 0.42],
		"color": Color(0.72, 0.92, 0.66),
		"desc": "茶香四溢 · 范围内全部馋鬼减速，不造成伤害",
	},
	"lacquer": {
		"name": "脱胎漆器铺",
		"kind": "lock",
		"costs": [85, 70, 100],
		"range_cells": [3.00, 3.00, 3.25],
		"interval": [1.0, 1.0, 1.0],
		"damage": [0.0, 0.0, 0.0],
		"hits": [[15.0, 15.0, 150.0], [22.0, 22.0, 210.0], [30.0, 30.0, 280.0]],
		"color": Color(0.86, 0.42, 0.36),
		"desc": "三笔叠漆 · 锁血最厚的馋鬼 · 摆回弯内侧，野猪过街角时第三笔正好开花",
	},
}

const TOWER_ORDER := ["lantern", "tea", "lacquer"]

# 升级：最多 3 级（初始 1 级）
const MAX_LEVEL := 3

## 按等级查塔的实际数值（表驱动，不再用倍率推算）
static func tower_stat(kind: String, level: int, key: String) -> float:
	var def: Dictionary = TOWERS[kind]
	var i: int = clampi(level - 1, 0, 2)
	match key:
		"range":
			return float(def["range_cells"][i]) * float(CELL)
		"interval":
			return float(def["interval"][i])
		"fire_rate":
			return 1.0 / maxf(float(def["interval"][i]), 0.05)
		"damage":
			return float(def["damage"][i])
		"slow_rate":
			var t: Array = def.get("slow_rate", [0.0, 0.0, 0.0])
			return float(t[i])
		"cost":
			return float(def["costs"][0])
		"proj_speed":
			return float(def.get("proj_speed", 600.0))
	return 0.0

## 漆铺第 index 击（0/1/2）的伤害
static func tower_hit(kind: String, level: int, index: int) -> float:
	var def: Dictionary = TOWERS[kind]
	var arr: Array = def.get("hits", [])
	if arr.is_empty():
		return 0.0
	return float(arr[clampi(level - 1, 0, 2)][clampi(index, 0, 2)])

## from_level(1/2) → 升到下一级的费用
static func upgrade_price(kind: String, from_level: int) -> int:
	var def: Dictionary = TOWERS[kind]
	if from_level >= MAX_LEVEL:
		return 0
	return int(def["costs"][clampi(from_level, 1, 2)])

# ---------- 波次 ----------
# 每波：总数量、血量倍率、速度倍率、可选的 AI 进攻方案
const WAVES := [
	{"count": 10, "hp": 1.25, "speed": 1.0, "plans": ["probe"]},
	{"count": 14, "hp": 1.31, "speed": 1.0, "plans": ["probe", "side_split"]},
	{"count": 19, "hp": 1.40, "speed": 1.02, "plans": ["side_split", "thick_front"]},
	{"count": 25, "hp": 1.50, "speed": 1.03, "plans": ["main_charge", "side_split", "thick_front"]},
	{"count": 32, "hp": 1.63, "speed": 1.05, "plans": ["main_charge", "side_split", "thick_front"]},
	{"count": 42, "hp": 1.78, "speed": 1.06, "plans": ["main_charge", "side_split", "thick_front"]},
	{"count": 54, "hp": 1.94, "speed": 1.08, "plans": ["main_charge", "side_split", "thick_front"]},
	{"count": 70, "hp": 2.13, "speed": 1.1, "plans": ["main_charge", "side_split", "thick_front"]},
	{"count": 95, "hp": 2.31, "speed": 1.12, "plans": ["main_charge", "side_split", "thick_front"]},
	{"count": 130, "hp": 2.50, "speed": 1.15, "plans": ["main_charge", "side_split", "thick_front"]},
]

# ---------- AI 进攻方案 ----------
# gates: 主街 / 左坊巷 / 右坊巷 的出生权重
# mix: 兵种构成
const PLANS := {
	"probe": {
		"name": "主街试探",
		"gates": {"main": 0.75, "left": 0.15, "right": 0.10},
		"mix": {"mist": 0.8, "fast_mist": 0.2, "thick_mist": 0.0},
		"order": "mixed",
	},
	"main_charge": {
		"name": "主街快速突进",
		"gates": {"main": 0.65, "left": 0.18, "right": 0.17},
		"mix": {"mist": 0.35, "fast_mist": 0.55, "thick_mist": 0.10},
		"order": "fast_first",
	},
	"side_split": {
		"name": "两侧坊巷分批进攻",
		"gates": {"main": 0.18, "left": 0.41, "right": 0.41},
		"mix": {"mist": 0.55, "fast_mist": 0.25, "thick_mist": 0.20},
		"order": "mixed",
	},
	"thick_front": {
		"name": "厚雾在前、快雾跟进",
		"gates": {"main": 0.34, "left": 0.33, "right": 0.33},
		"mix": {"mist": 0.30, "fast_mist": 0.30, "thick_mist": 0.40},
		"order": "thick_first",
	},
}

# 出生口（格子坐标）
const GATES := {
	"main": Vector2i(0, 8),
	"left": Vector2i(0, 3),
	"right": Vector2i(0, 13),
}

const GOAL_CELL := Vector2i(29, 7)
