class_name EnemyRouter
extends RefCounted
## 敌人寻路策略层
##
## 分工：
##   - 四方向 BFS（从主灯反向）给出每格的真实最短步数，作为「近路」基准；
##   - Dijkstra 用「火力 / 出生侧」软代价生成少量候选路线；
##   - 所有候选最后用同一套评分比较，按怪种取最优。
##
## 约束：
##   - 只做软代价，不写死路线或必经坐标；广场、侧巷永远可自由寻路；
##   - 结果按 (怪种, 起点格, 出生侧) 缓存，建塔/卖塔/升级才失效，避免每帧全图搜索；
##   - 方向序固定为 右 → 上 → 下 → 左，保证同队遇到等价岔路时一致（不使用随机）。

## 确定性方向序：右、上、下、左
const DIRS := [Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0)]

## 评分里的火力权重：普通怪优先近路，快怪明显避火力，胖怪只看步数
const FIRE_WEIGHT := {"mist": 0.0, "fast_mist": 0.40, "thick_mist": 0.0}
## 允许比真实最短路多走的格数上限
const SLACK := {"mist": 2, "fast_mist": 2, "thick_mist": 0}
## 普通怪出生侧偏好的权重（只作用于平均 side_badness，0~1）
const SIDE_TERM := 2.5
## 远离中央走廊的代价：对所有怪生效。网格越往上下两边走越贵，
## 让怪不会为了躲火力贴着 y=3 / y=13 横穿整张图；但只是加权，不是禁止，
## 玩家把主街堵死之后它们仍然能改走侧路。
const OUTER_TERM := 1.15
## 中央走廊的行（地图高 16）
const HUB_TOP := 6
const HUB_BOTTOM := 9
## 路径缓存上限，防止长局无限增长
const MAX_CACHE := 8192

var map: MapData
var towers: Array = []           # Sim.towers 的引用（只 append / erase，不整体替换）

var topo_version: int = 0        # 通行网格版本（建塔/卖塔递增）
var fire_version: int = 0        # 火力图版本（建塔/卖塔/升级递增）

var stats := {
	"bfs": 0, "dijkstra": 0, "cache_hit": 0, "cache_miss": 0,
	"tick_calls": 0, "peak_tick": 0, "reroute": 0, "recheck": 0, "enter": 0,
}

var _fire: Dictionary = {}       # Vector2i -> 覆盖该格的塔数量
var _fire_dirty: bool = true
var _dist: Dictionary = {}       # Vector2i -> 到主灯的真实最短步数
var _dist_ready: bool = false
var _cache: Dictionary = {}      # "kind|x,y|side" -> 路线结果
var _tick_calls: int = 0

func _init(m: MapData) -> void:
	map = m

# =========================================================
# 版本失效
# =========================================================
## 通行网格变了（建塔 / 卖塔）
func invalidate_all() -> void:
	topo_version += 1
	fire_version += 1
	_cache.clear()
	_fire.clear()
	_fire_dirty = true
	_dist.clear()
	_dist_ready = false

## 只有火力变了（升级 / 新建塔）
func invalidate_fire() -> void:
	fire_version += 1
	_cache.clear()
	_fire.clear()
	_fire_dirty = true

# =========================================================
# 网格与火力
# =========================================================
func _walkable(p: Vector2i) -> bool:
	if not map.in_bounds(p):
		return false
	# 走的是路网状态（含 NO_WALK_ROWS 禁行带），不是"是否被塔占着"
	return not map.astar.is_point_solid(p)

## 一格被几座塔覆盖（格中心到塔心的距离 <= 塔射程）
func fire_at(cell: Vector2i) -> int:
	if _fire_dirty:
		_rebuild_fire()
	return int(_fire.get(cell, 0))

func _rebuild_fire() -> void:
	_fire.clear()
	var sources: Array = []
	for t in towers:
		sources.append([t.pos, Balance.tower_stat(t.kind, t.level, "range")])
	if sources.is_empty():
		_fire_dirty = false
		return
	for y in map.rows:
		for x in map.cols:
			var p := Vector2i(x, y)
			if map.astar.is_point_solid(p):
				continue
			var w: Vector2 = map.cell_to_world(p)
			var n := 0
			for s in sources:
				if w.distance_squared_to(s[0]) <= s[1] * s[1]:
					n += 1
			if n > 0:
				_fire[p] = n
	_fire_dirty = false

# =========================================================
# 真实最短距离：从主灯反向 BFS
# =========================================================
func ensure_dist() -> void:
	if _dist_ready:
		return
	_dist.clear()
	var goal: Vector2i = Balance.GOAL_CELL
	_dist[goal] = 0
	var queue: Array = [goal]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var d: int = int(_dist[cur])
		for dir in DIRS:
			var n: Vector2i = cur + dir
			if _dist.has(n) or not _walkable(n):
				continue
			_dist[n] = d + 1
			queue.append(n)
	_dist_ready = true
	stats["bfs"] += 1

## 用距离场贪心下降得到真实最短路（确定性：按 DIRS 顺序取第一个更近的邻居）
func shortest_path(from: Vector2i) -> Array:
	ensure_dist()
	if not _dist.has(from):
		return []
	var path: Array = [from]
	var cur := from
	var guard := 0
	while cur != Balance.GOAL_CELL and guard < 4096:
		guard += 1
		var d: int = int(_dist[cur])
		var nxt := Vector2i(-1, -1)
		for dir in DIRS:
			var n: Vector2i = cur + dir
			if _dist.has(n) and int(_dist[n]) == d - 1:
				nxt = n
				break
		if nxt.x < 0:
			return []
		cur = nxt
		path.append(cur)
	return path

# =========================================================
# 候选生成：带软代价的 Dijkstra
# =========================================================
## fire_weight 可由调用方覆盖（快怪会额外用更强的避火力权重再生成一条）
func weighted_path(from: Vector2i, kind: String, side: String, fire_weight: float) -> Array:
	stats["dijkstra"] += 1
	_tick_calls += 1
	if not _walkable(from):
		return []
	var goal: Vector2i = Balance.GOAL_CELL
	var side_weight: float = SIDE_TERM if kind == "mist" else 0.0
	var inf := 1.0e9
	var dist: Dictionary = {from: 0.0}
	var prev: Dictionary = {}
	var heap := MinHeap.new()
	heap.push(0.0, from)
	while heap.size() > 0:
		var top: Array = heap.pop()
		var u: Vector2i = top[1]
		var c: float = top[0]
		if c > float(dist.get(u, inf)) + 0.0001:
			continue
		if u == goal:
			break
		for dir in DIRS:
			var n: Vector2i = u + dir
			if not _walkable(n):
				continue
			var step := 1.0 + fire_weight * float(fire_at(n)) + OUTER_TERM * _outer_badness(n)
			if side_weight > 0.0:
				step += side_weight * side_badness(n, side)
			var nc: float = c + step
			if nc < float(dist.get(n, inf)) - 0.0001:
				dist[n] = nc
				prev[n] = u
				heap.push(nc, n)
	if not prev.has(goal) and from != goal:
		return []
	var path: Array = [goal]
	var cur: Vector2i = goal
	var guard := 0
	while cur != from and guard < 4096:
		guard += 1
		if not prev.has(cur):
			return []
		cur = prev[cur]
		path.append(cur)
	path.reverse()
	return path

## 出生侧「走偏」程度：只在前半段生效，x 越大逐渐失效
## 离中央走廊的行数（0 = 在走廊内，1 = 最边上）
func _outer_badness(cell: Vector2i) -> float:
	if cell.y >= HUB_TOP and cell.y <= HUB_BOTTOM:
		return 0.0
	var d: int = HUB_TOP - cell.y if cell.y < HUB_TOP else cell.y - HUB_BOTTOM
	return clampf(float(d) / 4.0, 0.0, 1.0)

func side_badness(cell: Vector2i, side: String) -> float:
	var fade: float = clampf(1.0 - float(cell.x) / (float(map.cols) * 0.55), 0.0, 1.0)
	if fade <= 0.0:
		return 0.0
	var b := 0.0
	match side:
		"left":
			b = clampf(float(cell.y - 6) / 4.0, 0.0, 1.0)
		"right":
			b = clampf(float(9 - cell.y) / 4.0, 0.0, 1.0)
		_:
			b = 0.0
	return b * fade

# =========================================================
# 统一评分与选路
# =========================================================
## 一条路线的评分：步数 + 火力权重 × 火力总和 +（普通怪）出生侧对齐
func score_path(path: Array, kind: String, side: String) -> Dictionary:
	var steps: int = path.size() - 1
	var fire := 0
	var bad := 0.0
	var outer := 0.0
	for cell in path:
		fire += fire_at(cell)
		outer += _outer_badness(cell)
		if kind == "mist":
			bad += side_badness(cell, side)
	var w: float = float(FIRE_WEIGHT.get(kind, 0.0))
	var score: float = float(steps) + w * float(fire)
	if kind == "mist" and path.size() > 0:
		score += SIDE_TERM * (bad / float(path.size()))
	# 贴边横穿要算总代价而不是平均值：短路径贴边只是绕一下，
	# 横穿整张地图的贴边路线必须被明显压下去。
	score += OUTER_TERM * outer * 0.35
	return {"steps": steps, "fire": fire, "score": score}

## 旧路径「剩余段」的评分，用于判断快怪是否值得换路
func score_remaining(path: Array, idx: int, kind: String) -> float:
	if path.is_empty():
		return 1.0e9
	var from: int = maxi(idx, 0)
	var steps: int = path.size() - 1 - from
	var fire := 0
	for i in range(from, path.size()):
		fire += fire_at(path[i])
	return float(steps) + float(FIRE_WEIGHT.get(kind, 0.0)) * float(fire)

## 取某怪种从某格出发的路线（带缓存）
func path_for(kind: String, from: Vector2i, side: String) -> Dictionary:
	var key := "%s|%d,%d|%s" % [kind, from.x, from.y, side]
	if _cache.has(key):
		stats["cache_hit"] += 1
		return _cache[key]
	stats["cache_miss"] += 1

	var short_p: Array = shortest_path(from)
	if short_p.is_empty():
		return {"path": [], "steps": 0, "fire": 0, "score": 0.0, "cand": "none", "shortest_steps": 0}
	var short_steps: int = short_p.size() - 1

	# 候选：最短路必在；其余按怪种补充
	var cands: Array = [["short", short_p]]
	match kind:
		"mist":
			cands.append(["side", weighted_path(from, kind, side, float(FIRE_WEIGHT["mist"]))])
		"fast_mist":
			# 候选生成和评分必须用同一个避火权重，否则会选出「生成时躲火力、
			# 评分时又嫌它绕」的路线
			var fw: float = float(FIRE_WEIGHT["fast_mist"])
			cands.append(["fire", weighted_path(from, kind, side, fw)])
			cands.append(["fire_strong", weighted_path(from, kind, side, fw * 2.0)])
		"thick_mist":
			# 野猪原本只有「最短路」一个候选，两条等长路线打平时会贴着地图外沿横穿；
			# 补一个带走廊代价的候选，让它回到中央街道
			cands.append(["outer", weighted_path(from, kind, side, 0.0)])

	var slack: int = int(SLACK.get(kind, 0))
	var best: Dictionary = {}
	for c in cands:
		var p: Array = c[1]
		if p.size() < 2 and short_p.size() >= 2:
			continue
		var sc := score_path(p, kind, side)
		if int(sc["steps"]) > short_steps + slack:
			continue
		if best.is_empty() or float(sc["score"]) < float(best["score"]) - 0.0001 \
				or (absf(float(sc["score"]) - float(best["score"])) <= 0.0001 and int(sc["steps"]) < int(best["steps"])):
			best = {
				"path": p, "steps": int(sc["steps"]), "fire": int(sc["fire"]),
				"score": float(sc["score"]), "cand": c[0], "shortest_steps": short_steps,
			}
	if best.is_empty():
		var sc0 := score_path(short_p, kind, side)
		best = {
			"path": short_p, "steps": int(sc0["steps"]), "fire": int(sc0["fire"]),
			"score": float(sc0["score"]), "cand": "short", "shortest_steps": short_steps,
		}
	if _cache.size() < MAX_CACHE:
		_cache[key] = best
	return best

# =========================================================
# 建塔连通性：临时封格后从主灯反向连通性探测
# =========================================================
## 调用方需先 map.set_blocked(cell, true)；本函数不动缓存与版本号
func probe_connectivity() -> Dictionary:
	stats["bfs"] += 1
	var reached: Dictionary = {}
	var goal: Vector2i = Balance.GOAL_CELL
	reached[goal] = true
	var queue: Array = [goal]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for dir in DIRS:
			var n: Vector2i = cur + dir
			if reached.has(n) or not _walkable(n):
				continue
			reached[n] = true
			queue.append(n)
	return reached

# =========================================================
# 统计
# =========================================================
func begin_tick() -> void:
	_tick_calls = 0

func end_tick() -> void:
	stats["peak_tick"] = maxi(int(stats["peak_tick"]), _tick_calls)

func metrics() -> Dictionary:
	var m: Dictionary = stats.duplicate()
	m["cache_size"] = _cache.size()
	m["topo_version"] = topo_version
	m["fire_version"] = fire_version
	return m

# =========================================================
# 极简二叉堆（GDScript 没有内置优先队列）
# =========================================================
class MinHeap:
	var _cost: Array = []
	var _item: Array = []

	func size() -> int:
		return _item.size()

	func push(cost: float, item) -> void:
		_cost.append(cost)
		_item.append(item)
		var i: int = _item.size() - 1
		while i > 0:
			var p: int = (i - 1) >> 1
			if _cost[p] <= _cost[i]:
				break
			_swap(p, i)
			i = p

	func pop() -> Array:
		var top: Array = [_cost[0], _item[0]]
		var last_c: float = _cost[_cost.size() - 1]
		var last_i = _item[_item.size() - 1]
		_cost.remove_at(_cost.size() - 1)
		_item.remove_at(_item.size() - 1)
		var n: int = _item.size()
		if n > 0:
			_cost[0] = last_c
			_item[0] = last_i
			var i := 0
			while true:
				var l: int = i * 2 + 1
				var r: int = l + 1
				var m := i
				if l < n and _cost[l] < _cost[m]:
					m = l
				if r < n and _cost[r] < _cost[m]:
					m = r
				if m == i:
					break
				_swap(i, m)
				i = m
		return top

	func _swap(a: int, b: int) -> void:
		var c: float = _cost[a]
		_cost[a] = _cost[b]
		_cost[b] = c
		var t = _item[a]
		_item[a] = _item[b]
		_item[b] = t
