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

var cols: int = Balance.COLS
var rows: int = Balance.ROWS
var cells: Array = []          # Array[String]，每格字符
var astar: AStarGrid2D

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
		# 收窄三条街巷：封掉 y=2 / y=3 / y=12 / y=13 的远段，
		# 让 left、right 门的怪只能就近汇入主街，不再沿着地图外沿整条绕过防线
		Rect2i(4, 2, 17, 1),
		Rect2i(5, 3, 21, 1),
		Rect2i(1, 12, 25, 1),
		Rect2i(4, 13, 22, 1),
	]:
		_fill_rect(r, WALL)

	# 左侧三个出怪口
	cells[5][0] = GATE
	cells[7][0] = GATE
	cells[9][0] = GATE

	# 右侧终点（鱼丸摊）
	cells[7][29] = GOAL
	cells[8][29] = GOAL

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
	astar.set_point_solid(p, blocked)

func is_blocked(p: Vector2i) -> bool:
	return astar.is_point_solid(p)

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
