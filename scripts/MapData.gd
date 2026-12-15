class_name MapData
extends RefCounted
## 地图：格子类型 + AStarGrid2D 寻路 + 防守覆盖分析
##
## 格子类型
##   '#' 古厝（不可走 不可建）
##   '-' 街巷通道（可走 可建，建塔后变成障碍）
##   '.' 石板广场（可走 可建）
##   'S' 出生口（可走 不可建）
##   'G' 主灯（终点，不可走 不可建）
##   'T' 装饰（花灯柱/榕树，不可走 不可建）

const WALL := "#"
const ROAD := "-"
const PLAZA := "."
const GATE := "S"
const GOAL := "G"
const DECOR := "T"

## 地图上所有石砖都可走、可建，不再有隐藏禁行。
## 需要挡住怪物的地方一律用看得见的院落（WALL）：最上/最下两行是一条院落带，
## 逼左右两条坊巷的怪就近折进中央主街，而不是沿着外沿横穿整张图。
## 上沿 y=0/1/2、下沿 y=14/15 整排都是院落：既收口，也不留走不到的死格子
const OUTER_YARD_ROWS := [0, 1, 2, 14, 15]

var cols: int = Balance.COLS
var rows: int = Balance.ROWS
var cells: Array = []          # Array[String]，每格字符
var astar: AStarGrid2D
## 被塔占住的格子（与寻路封锁无关：禁行行不在这里）
var tower_cells: Dictionary = {}

func _init() -> void:
	build_layout()
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, cols, rows)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_MANHATTAN
	astar.update()
	for y in rows:
		for x in cols:
			var c: String = cells[y][x]
			# 主灯格保持可通行（终点必须是可达的寻路目标），但它不可建造
			if c == WALL or c == DECOR:
				astar.set_point_solid(Vector2i(x, y), true)

# ---------------- 地图布局 ----------------
func build_layout() -> void:
	cells.clear()
	for y in rows:
		var line: Array = []
		for x in cols:
			line.append(ROAD)
		cells.append(line)

	# 障碍块（按新地图：四角房群 + 中间散布的院落）
	for r in [
		Rect2i(0, 0, 4, 2), Rect2i(26, 0, 4, 2),
		Rect2i(21, 2, 3, 1),
		Rect2i(6, 3, 3, 2),
		Rect2i(14, 4, 2, 3),
		Rect2i(4, 10, 2, 2),
		Rect2i(19, 9, 3, 2),
		Rect2i(21, 11, 1, 1),
		Rect2i(10, 12, 3, 1),
		Rect2i(0, 14, 4, 2), Rect2i(26, 14, 4, 2),
	]:
		_fill_rect(r, WALL)

	# 左侧三个出怪口：以 Balance.GATES 为唯一来源，避免地图标记和实际出生点错位
	for g in Balance.GATES:
		var gp: Vector2i = Balance.GATES[g]
		cells[gp.y][gp.x] = GATE

	# 右侧终点（鱼丸摊）：(29,7) 是判定点，(29,8) 是摊位美术占地，两格都不可通行
	cells[7][29] = GOAL
	cells[8][29] = GOAL

	# 第三步：可见的院落带收口。原来用 NO_WALK_ROWS 隐藏禁行，玩家看得到石砖
	# 却走不过去；改为把最上/最下一整排变成看得见的院落（草地 + 院墙）。
	for yy in OUTER_YARD_ROWS:
		for x in range(4, 26):
			cells[yy][x] = WALL
	# 上下两条坊巷只保留入口那一段（x=0..5），其余全是院落：
	# 怪物必须从短巷折进中央主街，但主街内部（y=4..12）仍然可以自由改道。
	for x in range(6, 26):
		cells[3][x] = WALL
		cells[13][x] = WALL

func _fill_rect(r: Rect2i, c: String) -> void:
	for y in range(r.position.y, r.position.y + r.size.y):
		for x in range(r.position.x, r.position.x + r.size.x):
			if y >= 0 and y < rows and x >= 0 and x < cols:
				cells[y][x] = c

# ---------------- 查询 ----------------
func cell_at(p: Vector2i) -> String:
	if p.x < 0 or p.x >= cols or p.y < 0 or p.y >= rows:
		return WALL
	return cells[p.y][p.x]

func in_bounds(p: Vector2i) -> bool:
	return p.x >= 0 and p.x < cols and p.y >= 0 and p.y < rows

func is_walkable(p: Vector2i) -> bool:
	var c := cell_at(p)
	return c == ROAD or c == PLAZA or c == GATE

func is_buildable(p: Vector2i) -> bool:
	var c := cell_at(p)
	return c == ROAD or c == PLAZA

# ---------------- 坐标换算 ----------------
func cell_to_world(p: Vector2i) -> Vector2:
	return Balance.MAP_ORIGIN + Vector2(p.x + 0.5, p.y + 0.5) * Balance.CELL

func world_to_cell(w: Vector2) -> Vector2i:
	var local := (w - Balance.MAP_ORIGIN) / Balance.CELL
	return Vector2i(floori(local.x), floori(local.y))

func cell_rect(p: Vector2i) -> Rect2:
	return Rect2(Balance.MAP_ORIGIN + Vector2(p.x, p.y) * Balance.CELL,
		Vector2(Balance.CELL, Balance.CELL))

# ---------------- 障碍与寻路 ----------------
func set_blocked(p: Vector2i, blocked: bool) -> void:
	if blocked:
		tower_cells[p] = true
		astar.set_point_solid(p, true)
	else:
		tower_cells.erase(p)
		# 撤掉塔之后恢复这一格的路网状态：古厝/院落仍然不许寻路通过
		var keep_solid: bool = cell_at(p) == WALL or cell_at(p) == DECOR
		astar.set_point_solid(p, keep_solid)

## 这一格是否被塔占着。注意与寻路封锁区分：
## y=2/3/12/13 这些行对寻路封闭，但仍然可以建塔。
func is_blocked(p: Vector2i) -> bool:
	return tower_cells.has(p)

## 从 from 到目标格的一次寻路；返回格子数组（含起点与终点）
func find_path(from: Vector2i, to: Vector2i = Balance.GOAL_CELL) -> Array:
	if not astar.is_in_boundsv(from) or not astar.is_in_boundsv(to):
		return []
	if astar.is_point_solid(from) or astar.is_point_solid(to):
		# 起终点被占时退化为原地
		if astar.is_point_solid(to):
			return []
	return astar.get_id_path(from, to)

## 出生口或场上位置是否还能抵达主灯
func can_reach(from: Vector2i, to: Vector2i = Balance.GOAL_CELL) -> bool:
	return find_path(from, to).size() > 0

## 某条路径上被给定塔（位置+射程）覆盖的格数
func count_covered(path: Array, towers: Array) -> int:
	var covered := 0
	for cell in path:
		var w := cell_to_world(cell)
		for t in towers:
			if w.distance_squared_to(t.pos) <= t.range * t.range:
				covered += 1
				break
	return covered
