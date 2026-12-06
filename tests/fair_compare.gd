extends SceneTree
## 公平对照：同样金币、同样塔种塔数，只改摆位
##   1) 野猪波：直路 vs U 型弯（看漆铺在同一波打出多少伤害 / 漏多少）
##   2) 馋鬼波：茶圈与花灯射程重叠 vs 不重叠（看花灯攻击次数 / 漏多少）

const DT := 0.05
const GOLD := 3000

func _init() -> void:
	print("\n########## 野猪波：直路 vs U 型 ##########")
	var w := _first_wave_with("thick_mist")
	print("选第 %d 波（含野猪）" % w)
	var a := _run_thick("直路", false, w)
	var b := _run_thick("U 型", true, w)
	print("  直路 : 漆铺总伤害 %.0f，本波击杀 %d，漏 %d 只" % [a[0], a[1], a[2]])
	print("  U 型 : 漆铺总伤害 %.0f，本波击杀 %d，漏 %d 只" % [b[0], b[1], b[2]])
	print("  → 漆铺伤害提升 %.0f%%" % [(_safe_div(b[0], a[0]) - 1.0) * 100.0])

	print("\n########## 馋鬼波：茶圈重叠 vs 不重叠 ##########")
	var w2 := _first_wave_with("fast_mist")
	print("选第 %d 波（含馋鬼）" % w2)
	var c := _run_fast("茶圈压在花灯射程上", true, w2)
	var d := _run_fast("茶圈摆在远处", false, w2)
	print("  重叠 : 花灯总伤害 %.0f，本波击杀 %d，漏 %d 只" % [c[0], c[1], c[2]])
	print("  不重叠: 花灯总伤害 %.0f，本波击杀 %d，漏 %d 只" % [d[0], d[1], d[2]])
	quit()

func _safe_div(a: float, b: float) -> float:
	return a / b if b > 0.001 else 0.0

func _first_wave_with(kind: String) -> int:
	# 波次组成由 StrategyAI 的 plans 决定，按方案名反查第一个必然含该怪的波
	var want := "thick_front" if kind == "thick_mist" else "side_split"
	for i in Balance.WAVES.size():
		var plans: Array = Balance.WAVES[i].get("plans", [])
		if want in plans:
			return i
	return 0

## 只跑到指定波结束，比较该波的表现
func _run_thick(label: String, u_turn: bool, target_wave: int) -> Array:
	var map := MapData.new()
	var sim := Sim.new(map, 424242)
	sim.gold = GOLD
	# 两组完全相同的塔种与数量：3 花灯 + 2 漆铺
	var cells_lantern: Array = [Vector2i(9, 6), Vector2i(17, 8), Vector2i(22, 6)]
	var cells_lacquer: Array = []
	if u_turn:
		# U 型：在 y=7 砌一座堵墙，漆铺贴着弯内侧
		sim.build_tower(Vector2i(14, 7), "lantern")
		cells_lacquer = [Vector2i(13, 6), Vector2i(20, 6)]
	else:
		# 直路：不挡路，漆铺就摆路边
		cells_lacquer = [Vector2i(13, 6), Vector2i(20, 6)]
	for c in cells_lantern:
		sim.build_tower(c, "lantern")
	for c in cells_lacquer:
		sim.build_tower(c, "lacquer")
	# 全部升到 2 级，两组一致
	for t in sim.towers:
		sim.upgrade_tower(t)
	var kinds := []
	for t in sim.towers:
		kinds.append("%s@%d,%d" % [t.kind, t.cell.x, t.cell.y])
	print("  [%s] 建成 %d 座: %s" % [label, sim.towers.size(), ", ".join(kinds)])

	var lacquer_dmg := 0.0
	var kills_before := 0
	var leaks_before := 0
	for i in target_wave + 1:
		kills_before = sim.kills
		leaks_before = sim.leaks.size()
		sim.start_wave()
		var g := 0
		while sim.state == Sim.State.PLAYING and g < 400000:
			sim.step(DT)
			g += 1
		if sim.state != Sim.State.PREP and sim.state != Sim.State.PLAYING:
			break
	for t in sim.towers:
		if t.kind == "lacquer":
			lacquer_dmg += t.total_damage
	return [lacquer_dmg, sim.kills - kills_before, sim.leaks.size() - leaks_before]

func _run_fast(label: String, overlap: bool, target_wave: int) -> Array:
	var map := MapData.new()
	var sim := Sim.new(map, 818181)
	sim.gold = GOLD
	# 同两座花灯 + 一座茶摊
	var lantern_cells: Array = [Vector2i(15, 6), Vector2i(17, 8)]
	for c in lantern_cells:
		sim.build_tower(c, "lantern")
	# 重叠：茶摊放在两座花灯中间；不重叠：茶摊丢到很远的上方巷口
	var tea_cell := Vector2i(16, 8) if overlap else Vector2i(6, 6)
	sim.build_tower(tea_cell, "tea")
	for t in sim.towers:
		sim.upgrade_tower(t)

	var lantern_dmg := 0.0
	var kills_before := 0
	var leaks_before := 0
	for i in target_wave + 1:
		kills_before = sim.kills
		leaks_before = sim.leaks.size()
		sim.start_wave()
		var g := 0
		while sim.state == Sim.State.PLAYING and g < 400000:
			sim.step(DT)
			g += 1
		if sim.state != Sim.State.PREP and sim.state != Sim.State.PLAYING:
			break
	for t in sim.towers:
		if t.kind == "lantern":
			lantern_dmg += t.total_damage
	return [lantern_dmg, sim.kills - kills_before, sim.leaks.size() - leaks_before]
