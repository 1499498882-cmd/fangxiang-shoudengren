class_name MapView
extends Node2D
## 静态地图层：草地、石板坊巷、泥土广场、临街古厝、三处灯火
## 地面统一用 48×48 新瓦片；草地挨着石板/泥土时改画四向过渡块，接缝自然过渡

var map: MapData
var sim: Sim
var font: Font

var hover_cell := Vector2i(-99, -99)
var hover_active := false
var force_tip_gate := ""
var force_tip_pos := Vector2.ZERO
var hover_ok := false
var preview_range := 0.0
var preview_pos := Vector2.ZERO
# ---- 路线预览（第三步）：备战时选中石砖 + 摊位，显示建造后的路线变化 ----
var route_old: Array = []          # 当前路线（浅色圆点）
var route_new: Array = []          # 建造后的路线（只画变化段）
var route_blocked := false         # 会不会封死
var route_cell := Vector2i(-99, -99)
var selected_tower = null

var tex_g_grass: Texture2D         # 纯草地
var tex_g_dirt: Texture2D          # 纯泥土
var tex_yards: Dictionary = {}     # 院落贴图
var tex_yard_floor: Texture2D      # 天井石板
var tex_bg: Texture2D              # 远景夜色背景
var tex_wall: Texture2D            # 古城墙段（96×192，2格宽×4格高）
var tex_fence_h: Texture2D         # 横向木栅栏
var tex_fence_v: Texture2D         # 纵向木栅栏
var tex_market: Dictionary = {}    # 纸伞巷装饰
var tex_g_stone: Texture2D         # 纯石板
var tex_grass_v: Array = []        # 4 种翻转变体，避免平铺重复
var tex_dirt_v: Array = []
var tex_stone_v: Array = []
var tex_tr_stone: Array = []       # 草↔石过渡：0=石在右 1=石在上 2=石在左 3=石在下
var tex_corner_in: Array = []      # 草→石 内拐角（草地被路包住）
var tex_corner_out: Array = []     # 石→草 外拐角（路被草地包住）
var tex_tr_dirt: Array = []        # 草↔土过渡：索引规律同上
var tex_buildings: Array = []
var tex_decor: Array = []
var tex_lantern: Texture2D
var tex_carp: Texture2D
var tex_flag_red: Texture2D
# ---- 南后街元宵灯市（增量装饰包）：只改显示，不动格子/寻路/平衡 ----
var tex_night_tint: Texture2D      # 统一夜色（盖在地面之上）
var tex_lantern_street: Texture2D  # 灯市装饰（画在栅栏之后、纸伞之前）
var tex_flag_green: Texture2D
var tex_court: Texture2D
var tex_stage: Texture2D
var tex_bamboo: Texture2D
var tex_gate: Texture2D
var tex_carp_bracket: Texture2D
var tex_pave_tea: Texture2D
var tex_pave_stage: Texture2D

const C_BG := Color(0.13, 0.14, 0.13)
const TILE := 56
## 白模阶段：先只画地面与光效，建筑/装饰暂不绘制
const SHOW_DECOR := false
## 城墙 / 栅栏
const SHOW_WALLS := false
const SHOW_FENCES := true
## 灯市装饰与灯光
const SHOW_FESTIVAL := false
## 院落素材画风与地图不统一（写实厚涂 vs 扁平像素），先关掉
const SHOW_YARDS := false

## 障碍块上的院落：[格子矩形, 贴图名]
const YARDS := [
	[Rect2i(0, 0, 4, 2), "yard_small_a_075.png"],
	[Rect2i(26, 0, 4, 2), "yard_small_b_075.png"],
	[Rect2i(21, 2, 3, 1), "yard_short_a_075.png"],
	[Rect2i(6, 3, 3, 2), "yard_large_a_075.png"],
	[Rect2i(14, 4, 2, 3), "yard_small_a_075.png"],
	[Rect2i(4, 10, 2, 2), "yard_small_b_075.png"],
	[Rect2i(19, 9, 3, 2), "yard_large_b_075.png"],
	[Rect2i(21, 11, 1, 1), "yard_short_b_075.png"],
	[Rect2i(10, 12, 3, 1), "yard_short_a_075.png"],
	[Rect2i(0, 14, 4, 2), "yard_small_b_075.png"],
	[Rect2i(26, 14, 4, 2), "yard_small_a_075.png"],
]

## 纸伞巷装饰：[贴图名, 参考像素坐标（1440×768 画布，左上角）]
const MARKET_DECOR := [
	["umbrella_workshop.png", Vector2(7, 7)],
	["bamboo_workshop.png", Vector2(1255, 8)],
	["dye_house.png", Vector2(8, 680)],
	["fishball_parasol.png", Vector2(1265, 676)],
	["drying_rack.png", Vector2(293, 151)],
	["jasmine_planter.png", Vector2(391, 199)],
	["rib_jig.png", Vector2(685, 206)],
	["jasmine_planter.png", Vector2(686, 295)],
	["folded_parasols.png", Vector2(1018, 100)],
	["jasmine_planter.png", Vector2(1107, 102)],
	["pigment_table.png", Vector2(203, 497)],
	["bamboo_stock.png", Vector2(489, 583)],
	["jasmine_planter.png", Vector2(571, 580)],
	["drying_rack.png", Vector2(914, 439)],
	["jasmine_planter.png", Vector2(1017, 487)],
	["jasmine_planter.png", Vector2(1014, 536)],
]
const MARKET_INLAY := ["umbrella_inlay.png", Vector2(672, 384)]

# 过渡瓦片索引：值 = 邻接材质所在的那一边（石/土半边朝向它）
const TR_RIGHT := 0
const TR_UP := 1
const TR_LEFT := 2
const TR_DOWN := 3
# 邻居检查顺序：右 → 下 → 左 → 上（石板优先于泥土）
const TR_DIRS := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const TR_IDS := [TR_RIGHT, TR_DOWN, TR_LEFT, TR_UP]

# 三处光源的位置（世界坐标由格子换算）
const LIGHT_TEA := Vector2i(9, 3)
const LIGHT_STAGE := Vector2i(21, 3)

func setup(m: MapData, s: Sim) -> void:
	map = m
	sim = s
	var tdir := "res://assets/art2/ground56/"
	tex_g_grass = load(tdir + "grass_1.png")
	tex_g_dirt = load(tdir + "stone_1.png")
	tex_g_stone = load(tdir + "stone_1.png")
	for i in 4:
		tex_grass_v.append(load(tdir + "grass_%d.png" % (i + 1)))
		tex_dirt_v.append(load(tdir + "grass_%d.png" % (i + 1)))
		tex_stone_v.append(load(tdir + "stone_%d.png" % (i + 1)))
	var ydir := "res://assets/art2/yards/"
	for n in ["yard_small_a", "yard_small_b", "yard_large_a", "yard_large_b", "yard_short_a", "yard_short_b"]:
		tex_yards[n + "_075.png"] = load(ydir + n + "_075.png")
	tex_yard_floor = load(ydir + "yard_floor.png")
	tex_bg = load("res://assets/art2/scene/bg_night.png")
	tex_wall = load("res://assets/art2/scene/city_wall_seg.png")
	tex_night_tint = load("res://lantern_street/night_tint.png")
	tex_lantern_street = load("res://lantern_street/festival_overlay.png")
	tex_fence_h = load("res://assets/art2/fence/fence_h.png")
	tex_fence_v = load("res://assets/art2/fence/fence_v.png")
	for n in ["umbrella_workshop", "bamboo_workshop", "dye_house", "fishball_parasol", "drying_rack", "jasmine_planter", "rib_jig", "folded_parasols", "pigment_table", "bamboo_stock", "umbrella_inlay"]:
		tex_market[n + ".png"] = load("res://assets/art2/market/decor/" + n + ".png")
	tex_tr_stone = [
		load("res://assets/art2/ground56/trans_grass_stone.png"),        # 石在右
		load("res://assets/art2/ground56/trans_grass_stone_r90.png"),    # 石在上
		load("res://assets/art2/ground56/trans_grass_stone_r180.png"),   # 石在左
		load("res://assets/art2/ground56/trans_grass_stone_r270.png"),   # 石在下
	]
	tex_tr_dirt = [
		load("res://assets/art2/ground56/trans_grass_dirt.png"),
		load("res://assets/art2/ground56/trans_grass_dirt_r90.png"),
		load("res://assets/art2/ground56/trans_grass_dirt_r180.png"),
		load("res://assets/art2/ground56/trans_grass_dirt_r270.png"),
	]
	tex_corner_in = [
		load("res://assets/art2/ground56/trans_grass_stone_corner_inner.png"),
		load("res://assets/art2/ground56/trans_grass_stone_corner_inner_r90.png"),
		load("res://assets/art2/ground56/trans_grass_stone_corner_inner_r180.png"),
		load("res://assets/art2/ground56/trans_grass_stone_corner_inner_r270.png"),
	]
	tex_corner_out = [
		load("res://assets/art2/ground56/trans_grass_stone_corner_outer.png"),
		load("res://assets/art2/ground56/trans_grass_stone_corner_outer_r90.png"),
		load("res://assets/art2/ground56/trans_grass_stone_corner_outer_r180.png"),
		load("res://assets/art2/ground56/trans_grass_stone_corner_outer_r270.png"),
	]
	tex_buildings = [
		load("res://assets/art2/architecture/courtyard.png"),
		load("res://assets/art2/architecture/timber_shop.png"),
		load("res://assets/art2/architecture/saddle_wall.png"),
		load("res://assets/art2/architecture/alley_gate.png"),
	]
	tex_decor = [
		load("res://assets/art2/garden/banyan.png"),
		load("res://assets/art2/garden/water_jar.png"),
		load("res://assets/art2/garden/stone.png"),
		load("res://assets/art2/garden/jasmine_bed.png"),
	]
	tex_lantern = load("res://assets/art2/festival/lantern.png")
	tex_carp = load("res://assets/art2/festival/carp_lantern.png")
	tex_flag_red = load("res://assets/art2/festival/red_flag.png")
	tex_flag_green = load("res://assets/art2/festival/green_flag.png")
	tex_court = load("res://assets/art2/fz_street/jasmine_court.png")
	tex_stage = load("res://assets/art2/fz_street/opera_stage.png")
	tex_bamboo = load("res://assets/art2/fz_street/bamboo_lamp.png")
	tex_gate = load("res://assets/art2/fz_street/lantern_gate.png")
	tex_carp_bracket = load("res://assets/art2/fz_street/carp_bracket.png")
	tex_pave_tea = load("res://assets/art2/fz_street/tea_paving.png")
	tex_pave_stage = load("res://assets/art2/fz_street/stage_paving.png")
	queue_redraw()

## 每帧重绘：传送门光环要转，不能只在事件时刷新
func _process(_delta: float) -> void:
	if map != null:
		queue_redraw()

func _draw() -> void:
	if map == null:
		return
	_draw_backdrop()
	_draw_ground()
	_draw_night_tint()
	if SHOW_FENCES:
		_draw_fences()
	_draw_lantern_street()
	_draw_market()
	if SHOW_WALLS:
		_draw_walls()
	if SHOW_YARDS:
		_draw_yards()
		_draw_yard_floors()
	if SHOW_FESTIVAL:
		_draw_festival()
		_draw_lights()
	if SHOW_DECOR:
		_draw_paving()
		_draw_buildings()
		_draw_decor()
	_draw_gates()
	_draw_route_preview()
	_draw_overlays()

# ---------------- 背景：远景夜色图 ----------------
func _draw_backdrop() -> void:
	if tex_bg != null:
		draw_texture_rect(tex_bg, Rect2(Vector2.ZERO, Vector2(1920, 1080)), false)
		return
	for y in range(-1, 24):
		for x in range(-1, 41):
			var r := Rect2(x * TILE, y * TILE, TILE, TILE)
			draw_texture_rect(tex_g_grass, r, false, Color(1, 1, 1))

## 纸伞巷装饰：按素材包给的像素坐标等比映射到当前地图
## 夜色：整张覆盖在地面上，统一压暗并偏暖
func _draw_night_tint() -> void:
	if tex_night_tint == null:
		return
	draw_texture_rect(tex_night_tint, Rect2(Balance.MAP_ORIGIN, Vector2(map.cols, map.rows) * float(Balance.CELL)), false)

## 灯市装饰：与地图等大、左上角对齐地图原点
func _draw_lantern_street() -> void:
	if tex_lantern_street == null:
		return
	draw_texture_rect(tex_lantern_street, Rect2(Balance.MAP_ORIGIN, Vector2(map.cols, map.rows) * float(Balance.CELL)), false)

func _draw_market() -> void:
	var k := float(TILE) / 48.0
	var t: Texture2D = tex_market.get(MARKET_INLAY[0])
	if t != null:
		var ip: Vector2 = MARKET_INLAY[1]
		draw_texture_rect(t, Rect2(Balance.MAP_ORIGIN + ip * k, Vector2(t.get_width(), t.get_height()) * k), false)
	for item in MARKET_DECOR:
		var tex: Texture2D = tex_market.get(item[0])
		if tex == null:
			continue
		var p: Vector2 = item[1]
		var sz := Vector2(tex.get_width(), tex.get_height()) * k
		draw_texture_rect(tex, Rect2(Balance.MAP_ORIGIN + p * k, sz), false)

## 木栅栏：沿"可建路格 ↔ 不可建草地"的边界立栏，提示哪里能建塔
func _draw_fences() -> void:
	if tex_fence_h == null or tex_fence_v == null:
		return
	var half := 14.0
	for y in map.rows:
		for x in map.cols:
			var cell := Vector2i(x, y)
			if not map.is_buildable(cell):
				continue
			# 鱼丸摊那几格不立栅栏，避免和摊子重叠
			if map.cell_at(cell) == MapData.GOAL:
				continue
			var r := map.cell_rect(cell)
			if _fence_edge(cell + Vector2i(0, -1)):
				draw_texture_rect(tex_fence_h, Rect2(r.position.x, r.position.y - half, TILE, 28), false)
			if _fence_edge(cell + Vector2i(0, 1)):
				draw_texture_rect(tex_fence_h, Rect2(r.position.x, r.position.y + r.size.y - half, TILE, 28), false)
			if _fence_edge(cell + Vector2i(-1, 0)):
				draw_texture_rect(tex_fence_v, Rect2(r.position.x - half, r.position.y, 28, r.size.y), false)
			if _fence_edge(cell + Vector2i(1, 0)):
				draw_texture_rect(tex_fence_v, Rect2(r.position.x + r.size.x - half, r.position.y, 28, r.size.y), false)

## 该方向是否需要立栅栏：图内、不可建、且不是刷怪点/鱼丸摊
func _fence_edge(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= map.cols or cell.y >= map.rows:
		return false
	var c := map.cell_at(cell)
	if c == MapData.GATE or c == MapData.GOAL:
		return false
	return not map.is_buildable(cell)

## 左右古城墙：各占 4 格宽，纵向从屏幕顶铺到底，不留草地
func _draw_walls() -> void:
	if tex_wall == null:
		return
	var origin := Balance.MAP_ORIGIN
	var seg_w := 2 * TILE
	var seg_h := 4 * TILE
	for row in 4:
		var y := origin.y + row * seg_h
		for col in 2:
			draw_texture_rect(tex_wall, Rect2(origin.x + col * seg_w, y, seg_w, seg_h), false)
			draw_texture_rect(tex_wall, Rect2(origin.x + 26 * TILE + col * seg_w, y, seg_w, seg_h), false)

# ---------------- 地面 ----------------
func _draw_ground() -> void:
	for y in map.rows:
		for x in map.cols:
			var cell := Vector2i(x, y)
			var r := map.cell_rect(cell)
			var c := map.cell_at(cell)
			if c == MapData.WALL or c == MapData.DECOR:
				_grass_tile(r, cell, c)
			elif c == MapData.PLAZA:
				draw_texture_rect(tex_dirt_v[_hash(cell) % 4], r, false, Color(1, 1, 1))
			else:
				# ROAD / GATE / GOAL 一律石板
				_stone_tile(r, cell)
			if map.is_buildable(cell):
				draw_rect(r.grow(-1.0), Color(0.55, 0.75, 0.95, 0.13), false, 1.0)

func _is_hard_surface(cell: Vector2i) -> bool:
	var c := map.cell_at(cell)
	return c == MapData.ROAD or c == MapData.GATE or c == MapData.GOAL or c == MapData.PLAZA

## 地面变体索引（素材包给的公式）：1 + ((7x + 3y + (x*y)%5) % 4)，这里返回 0..3
func _tile_idx(cell: Vector2i) -> int:
	return (7 * cell.x + 3 * cell.y + (cell.x * cell.y) % 5) % 4

## 草地：纯草，不用过渡砖
func _grass_tile(r: Rect2, cell: Vector2i, _c: String) -> void:
	draw_texture_rect(tex_grass_v[_tile_idx(cell)], r, false, Color(1, 1, 1))

func _is_stone_cell(cell: Vector2i) -> bool:
	var c := map.cell_at(cell)
	return c == MapData.ROAD or c == MapData.GATE or c == MapData.GOAL

func _is_grass_cell(cell: Vector2i) -> bool:
	var c := map.cell_at(cell)
	return c == MapData.WALL or c == MapData.DECOR

## 红色框：路格一律纯石砖，不再在路角落留草
func _stone_tile(r: Rect2, cell: Vector2i) -> void:
	draw_texture_rect(tex_stone_v[_tile_idx(cell)], r, false, Color(1, 1, 1))

func _is_dirt_cell(cell: Vector2i) -> bool:
	return map.cell_at(cell) == MapData.PLAZA

## 障碍块上的院落：等比缩放居中，四周留草
func _draw_yards() -> void:
	for item in YARDS:
		var rect: Rect2i = item[0]
		var tex: Texture2D = tex_yards.get(item[1])
		if tex == null:
			continue
		var br := map.cell_rect(rect.position)
		var bw := rect.size.x * TILE
		var bh := rect.size.y * TILE
		var tw := float(tex.get_width())
		var th := float(tex.get_height())
		var k := minf(bw / tw, bh / th)
		var dw := tw * k
		var dh := th * k
		var pos := Vector2(br.position.x + (bw - dw) * 0.5, br.position.y + (bh - dh) * 0.5)
		draw_texture_rect(tex, Rect2(pos, Vector2(dw, dh)), false)

## 广场格铺天井石板，并在非广场邻居的方向描一道院墙边，形成"院中小天井"
func _draw_yard_floors() -> void:
	if tex_yard_floor == null:
		return
	var edge := Color(0.24, 0.22, 0.20, 0.9)
	for y in map.rows:
		for x in map.cols:
			var cell := Vector2i(x, y)
			if map.cell_at(cell) != MapData.PLAZA:
				continue
			var r := map.cell_rect(cell)
			draw_texture_rect(tex_yard_floor, r, false)
			var p0 := r.position
			var p1 := r.position + Vector2(TILE, TILE)
			if map.cell_at(cell + Vector2i(0, -1)) != MapData.PLAZA:
				draw_line(p0, Vector2(p1.x, p0.y), edge, 3.0)
			if map.cell_at(cell + Vector2i(0, 1)) != MapData.PLAZA:
				draw_line(Vector2(p0.x, p1.y), p1, edge, 3.0)
			if map.cell_at(cell + Vector2i(-1, 0)) != MapData.PLAZA:
				draw_line(p0, Vector2(p0.x, p1.y), edge, 3.0)
			if map.cell_at(cell + Vector2i(1, 0)) != MapData.PLAZA:
				draw_line(Vector2(p1.x, p0.y), p1, edge, 3.0)

## 按 右→下→左→上 的优先级找邻接的石板(stone=true)/泥土格，
## 返回过渡瓦片索引（材质所在的那一边）；都不挨着返回 -1。
func _neighbor_material_dir(cell: Vector2i, stone: bool) -> int:
	for i in TR_DIRS.size():
		if _is_material(map.cell_at(cell + TR_DIRS[i]), stone):
			return TR_IDS[i]
	return -1

func _is_material(c: String, stone: bool) -> bool:
	if stone:
		return c == MapData.ROAD or c == MapData.GATE or c == MapData.GOAL
	return c == MapData.PLAZA

# ---------------- 建筑前的石坪与踏步 ----------------
func _draw_paving() -> void:
	# 茶院前的踏步石
	if tex_pave_tea != null:
		var c := map.cell_to_world(LIGHT_TEA)
		draw_texture_rect(tex_pave_tea, Rect2(c.x - 89, c.y + 20, 178, 84), false,
			Color(1, 1, 1, 0.96))
		var c2 := map.cell_to_world(Vector2i(21, 9))
		draw_texture_rect(tex_pave_tea, Rect2(c2.x - 89, c2.y + 20, 178, 84), false,
			Color(1, 1, 1, 0.96))
	# 戏台前的石坪
	if tex_pave_stage != null:
		var s1 := map.cell_to_world(LIGHT_STAGE)
		draw_texture_rect(tex_pave_stage, Rect2(s1.x - 89, s1.y + 20, 178, 84), false,
			Color(1, 1, 1, 0.96))
		var s2 := map.cell_to_world(Vector2i(9, 9))
		draw_texture_rect(tex_pave_stage, Rect2(s2.x - 89, s2.y + 20, 178, 84), false,
			Color(1, 1, 1, 0.96))
	# 鱼丸摊脚下的磨旧石地
	var goal := map.cell_to_world(Balance.GOAL_CELL)
	for dy in 2:
		for dx in 3:
			var r := Rect2(goal.x - 72 + dx * TILE, goal.y - 24 + dy * TILE, TILE, TILE)
			draw_texture_rect(tex_g_stone, r, false, Color(0.80, 0.78, 0.74))

# ---------------- 建筑：临街、间距错落、偶尔用矮墙连接 ----------------
func _draw_buildings() -> void:
	for y in map.rows:
		for x in map.cols:
			var cell := Vector2i(x, y)
			if map.cell_at(cell) != MapData.WALL:
				continue
			var h := _hash(cell)
			var margin := x < 4 or x > 25
			if margin:
				# 外围屋群：每 4×3 格一栋，留出草坡
				if x % 4 != 0 or y % 3 != 0:
					continue
			else:
				# 只放在临街底边，每 4 格一栋，少量空出
				if map.cell_at(cell + Vector2i(0, 1)) != MapData.ROAD:
					continue
				if x % 4 != 0:
					continue
				if h % 7 == 0:
					continue
			# 建筑缩到 96px（2 格），保证不压到路面
			var idx := h % tex_buildings.size()
			var tex: Texture2D = tex_buildings[idx]
			var c := map.cell_to_world(cell)
			var size := 96.0
			draw_texture_rect(tex, Rect2(c.x - size * 0.5, c.y + 24 - size, size, size), false)

## 矮墙：灰石墙身 + 瓦顶，用来连接两栋房子
func _draw_low_wall(cell: Vector2i) -> void:
	var c := map.cell_to_world(cell)
	var r := Rect2(c.x - 26, c.y - 8, 52, 32)
	draw_rect(r, Color(0.66, 0.63, 0.58), true)
	draw_rect(Rect2(r.position, Vector2(52, 9)), Color(0.40, 0.39, 0.38), true)
	draw_rect(r, Color(0.34, 0.32, 0.31), false, 1.5)
	draw_line(Vector2(r.position.x, r.position.y + 16), Vector2(r.end.x, r.position.y + 16),
		Color(0.50, 0.48, 0.45), 1.0)

# ---------------- 茶院 / 戏台 / 榕树 ----------------
func _draw_decor() -> void:
	for y in map.rows:
		for x in map.cols:
			var cell := Vector2i(x, y)
			if map.cell_at(cell) != MapData.DECOR:
				continue
			var c := map.cell_to_world(cell)
			if (cell == LIGHT_TEA or cell == Vector2i(21, 9)) and tex_court != null:
				draw_texture_rect(tex_court, Rect2(c - Vector2(74, 100), Vector2(148, 120)), false)
				continue
			if (cell == LIGHT_STAGE or cell == Vector2i(9, 9)) and tex_stage != null:
				draw_texture_rect(tex_stage, Rect2(c - Vector2(80, 100), Vector2(160, 120)), false)
				continue
			var idx := _hash(cell) % tex_decor.size()
			var tex: Texture2D = tex_decor[idx]
			draw_texture_rect(tex, Rect2(c - Vector2(60, 96), Vector2(120, 120)), false)

# ---------------- 灯市装饰 ----------------
func _draw_festival() -> void:
	# 主街中段跨一座木柱灯门
	if tex_gate != null:
		var gc := map.cell_to_world(Vector2i(14, 7))
		draw_texture_rect(tex_gate, Rect2(gc - Vector2(96, 96), Vector2(192, 120)), false)
	for y in map.rows:
		for x in map.cols:
			var cell := Vector2i(x, y)
			if map.cell_at(cell) != MapData.WALL:
				continue
			if map.cell_at(cell + Vector2i(0, 1)) == MapData.WALL:
				continue
			var h := _hash(cell)
			var c := map.cell_to_world(cell) + Vector2(0, 22)
			if h % 4 == 0 and tex_bamboo != null:
				draw_texture_rect(tex_bamboo, Rect2(c - Vector2(28, 68), Vector2(56, 68)), false)
			elif h % 7 == 0 and tex_carp_bracket != null:
				draw_texture_rect(tex_carp_bracket, Rect2(c - Vector2(26, 58), Vector2(52, 44)), false)
			elif h % 11 == 0 and tex_carp != null:
				draw_texture_rect(tex_carp, Rect2(c - Vector2(19, 36), Vector2(38, 38)), false)

# ---------------- 三处灯火：茶院檐下暖黄、戏台门前红灯、鱼丸锅 ----------------
func _draw_lights() -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 900.0)
	# 茶院檐下暖黄
	var tea_c := map.cell_to_world(LIGHT_TEA) + Vector2(0, -34)
	for i in 5:
		draw_circle(tea_c, 26.0 + i * 12.0 + pulse * 2.0,
			Color(1.0, 0.74, 0.34, 0.030 + 0.008 * (4 - i)))
	# 戏台门前一串红灯
	var stage_c := map.cell_to_world(LIGHT_STAGE) + Vector2(0, -26)
	for i in 4:
		draw_circle(stage_c + Vector2(-30 + i * 20, 0), 30.0 + i * 3.0,
			Color(1.0, 0.30, 0.22, 0.030))
	for i in 4:
		draw_circle(stage_c + Vector2(-30 + i * 20, 0), 6.0, Color(1.0, 0.42, 0.30, 0.85))
	# 鱼丸锅的热气与锅沿高光（和鱼丸摊一起下移）
	var goal := map.cell_to_world(Balance.GOAL_CELL) + Vector2(0, 64.0)
	for i in 4:
		var t := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 700.0 + i)
		draw_circle(goal + Vector2(0, -96), 20.0 + i * 8.0 + t * 3.0,
			Color(1.0, 0.86, 0.55, 0.035 + 0.01 * (3 - i)))

## 鼠标是否落在某个传送门上，返回 main/left/right 或 ""
func gate_at(world: Vector2) -> String:
	if map == null:
		return ""
	for key in Balance.GATES:
		var gp: Vector2 = map.cell_to_world(Balance.GATES[key]) + Vector2(0, 14)
		if world.distance_to(gp) <= 46.0:
			return key
	return ""

func _draw_gates() -> void:
	if font == null:
		font = load("res://assets/fonts/LXGWWenKai-Regular.ttf")
	var prep: bool = sim != null and sim.state == Sim.State.PREP
	for key in Balance.GATES:
		var cell: Vector2i = Balance.GATES[key]
		var c := map.cell_to_world(cell)
		var gp := c + Vector2(0, 14)
		var hovered := preview_pos.distance_to(gp) < 46.0
		var pulse_t := Time.get_ticks_msec() / 700.0
		if hovered:
			draw_circle(gp, 44.0, Color(0.95, 0.80, 1.0, 0.16))
			draw_arc(gp, 40.0, 0, TAU, 36, Color(1.0, 0.94, 1.0, 0.95), 2.8)
		draw_circle(gp, 34.0, Color(0.10, 0.06, 0.16, 0.80))
		for i in 5:
			var a := 0.12 + i * 0.05
			draw_circle(gp, 30.0 - i * 4.8, Color(0.48, 0.32, 0.72, a + (0.10 if hovered else 0.0)))
		draw_circle(gp, 16.0, Color(0.62, 0.46, 0.90, 0.65))
		draw_arc(gp, 29.0, 0, TAU, 26, Color(0.78, 0.62, 1.0, 0.6), 2.4)
		for i in 3:
			var ang: float = pulse_t + TAU * i / 3.0
			draw_circle(gp + Vector2(cos(ang) * 27.0, sin(ang) * 27.0), 3.4,
				Color(0.85, 0.75, 1.0, 0.8))
		var tri := PackedVector2Array([
			c + Vector2(-8, -6), c + Vector2(8, -6), c + Vector2(0, 6)
		])
		draw_colored_polygon(tri, Color(0.92, 0.86, 1.0, 0.9))
		# 悬停明细已由第四步的「灯市快报」底栏接管（UIRoot._update_intel），
		# 这里不再画旧悬浮框，避免同一份数据出现两次。
		# 传送门判定、开波点击和 gate_at() 都保留。
	# 截图/演示用：强制在某处显示提示
	if force_tip_gate != "":
		_draw_gate_tip(force_tip_gate, force_tip_pos)

func _gate_queue_count(gate: String) -> int:
	if sim == null:
		return 0
	# 准备期看预生成队列，战斗中看还没刷出来的队列
	var src: Array = sim.pending_queue if sim.state == Sim.State.PREP else sim.spawn_queue
	var n := 0
	for item in src:
		if item["gate"] == gate:
			n += 1
	return n

func _draw_gate_tip(gate: String, mouse: Vector2) -> void:
	var txt := sim.gate_preview_text(gate)
	if txt == "":
		return
	var fs := 18
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pad := 14.0
	var w := tw + pad * 2.0
	var h := 38.0
	# 跟随光标：默认在右下，靠边时翻到另一侧
	var p := mouse + Vector2(24.0, 20.0)
	if p.x + w > 1890.0:
		p.x = mouse.x - w - 24.0
	if p.y + h > 1060.0:
		p.y = mouse.y - h - 20.0
	var r := Rect2(p, Vector2(w, h))
	draw_rect(r, Color(0.08, 0.06, 0.12, 0.94), true)
	draw_rect(r, Color(0.85, 0.72, 1.0, 0.85), false, 1.8)
	draw_string(font, p + Vector2(pad, 25.0), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.94, 0.80))

## 路线预览：浅色圆点画当前路线，绿色圆点只画建造后新增的那一段，
## 封路时在目标格画红叉。全部用圆点是为了不遮挡地图细节。
func _draw_route_preview() -> void:
	if route_old.is_empty() and route_new.is_empty() and not route_blocked:
		return
	var old_set: Dictionary = {}
	for c in route_old:
		old_set[c] = true
		draw_circle(map.cell_to_world(c), 4.0, Color(1, 1, 1, 0.42))
	# 新路线画成带方向的小箭头：一眼能看出怪往哪边走
	var arrow_col := Color(0.48, 0.96, 0.58, 0.85)
	for i in route_new.size():
		var c: Vector2i = route_new[i]
		if old_set.has(c):
			continue
		var nxt: Vector2i = c
		if i + 1 < route_new.size():
			nxt = route_new[i + 1]
		var step := Vector2(nxt - c)
		if step == Vector2.ZERO:
			step = Vector2.RIGHT
		var d := step.normalized()
		var w: Vector2 = map.cell_to_world(c)
		var side := Vector2(-d.y, d.x)
		draw_colored_polygon(PackedVector2Array([
			w + d * 8.0,
			w - d * 5.0 + side * 5.0,
			w - d * 5.0 - side * 5.0,
		]), arrow_col)
	if route_blocked:
		var w: Vector2 = map.cell_to_world(route_cell)
		var col := Color(0.96, 0.32, 0.26, 0.95)
		draw_line(w - Vector2(15, 15), w + Vector2(15, 15), col, 4.0)
		draw_line(w - Vector2(15, -15), w + Vector2(-15, 15), col, 4.0)

func clear_route_preview() -> void:
	route_old = []
	route_new = []
	route_blocked = false
	route_cell = Vector2i(-99, -99)
	queue_redraw()

func _draw_overlays() -> void:
	if selected_tower != null and selected_tower in sim.towers:
		# 茶摊的范围圈由 EntityView 用 tea_ring 素材绘制，这里不再重复画程序圆
		if selected_tower.kind != "tea":
			var r: float = Balance.tower_stat(selected_tower.kind, selected_tower.level, "range")
			draw_circle(selected_tower.pos, r, Color(0.55, 0.80, 1.0, 0.07))
			draw_arc(selected_tower.pos, r, 0, TAU, 64, Color(0.65, 0.88, 1.0, 0.6), 2.0)
		draw_rect(map.cell_rect(selected_tower.cell), Color(0.65, 0.88, 1.0, 0.9), false, 2.0)
	if hover_active and map.in_bounds(hover_cell):
		var r := map.cell_rect(hover_cell)
		if hover_ok:
			draw_rect(r, Color(0.45, 0.95, 0.62, 0.22), true)
			draw_rect(r, Color(0.60, 1.0, 0.72, 0.95), false, 2.5)
		else:
			draw_rect(r, Color(0.95, 0.35, 0.32, 0.20), true)
			draw_rect(r, Color(1.0, 0.45, 0.40, 0.95), false, 2.5)
	if preview_range > 0.0:
		draw_circle(preview_pos, preview_range, Color(1.0, 0.85, 0.45, 0.06))
		draw_arc(preview_pos, preview_range, 0, TAU, 64, Color(1.0, 0.85, 0.45, 0.5), 2.0)

func _hash(cell: Vector2i) -> int:
	return absi((cell.x * 73856093) ^ (cell.y * 19349663))
