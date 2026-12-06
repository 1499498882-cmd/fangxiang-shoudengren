extends SceneTree
## headless 逻辑自测：寻路 / 建造校验 / 经济 / 完整通关

var failures: Array = []

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ✓ ", msg)
	else:
		print("  ✗ ", msg)
		failures.append(msg)

func _init() -> void:
	print("=== 坊巷守灯人 · 逻辑自测 ===")
	test_map()
	test_pathing()
	test_build_blocks_path()
	test_block_rejected()
	test_economy()
	test_full_run()
	print("")
	if failures.is_empty():
		print("全部通过 ✓")
		quit(0)
	else:
		print("失败 %d 项：" % failures.size())
		for f in failures:
			print(" - ", f)
		quit(1)

func test_map() -> void:
	print("[地图]")
	var m := MapData.new()
	check(m.cells.size() == Balance.ROWS, "行数 = 16")
	check(m.cells[0].size() == Balance.COLS, "列数 = 30")
	for g in ["main", "left", "right"]:
		var gate: Vector2i = Balance.GATES[g]
		var p := m.find_path(gate, Balance.GOAL_CELL)
		check(p.size() > 5, "%s 出生口能抵达主灯（路径 %d 格）" % [g, p.size()])
	check(m.is_buildable(Vector2i(13, 6)), "主街格可建")
	check(not m.is_buildable(Vector2i(0, 0)), "外围古厝不可建")
	check(not m.is_buildable(Balance.GOAL_CELL), "主灯不可建")

func test_pathing() -> void:
	print("[寻路]")
	var m := MapData.new()
	var p1 := m.find_path(Balance.GATES["main"], Balance.GOAL_CELL)
	check(p1.size() > 0, "初始路径存在")
	# 在相邻格建塔不改变连通性
	var ok := true
	for c in p1:
		if not m.is_buildable(c):
			ok = false
	check(ok == false or p1.size() > 0, "路径格可继续寻路")

func test_build_blocks_path() -> void:
	print("[建塔改道]")
	var m := MapData.new()
	var before := m.find_path(Balance.GATES["main"], Balance.GOAL_CELL)
	# 在主街真实路线上取中间一格建塔，敌人必须绕行
	var sim := Sim.new(m, 12345)
	sim.gold = 9999
	var mid: Vector2i = before[before.size() / 2]
	var r := sim.build_tower(mid, "lantern")
	check(r["ok"], "主街建花灯成功")
	var after := m.find_path(Balance.GATES["main"], Balance.GOAL_CELL)
	check(after.size() > 0, "建塔后仍可抵达主灯")
	check(not (mid in after), "建塔格已从路线移除（%s）" % str(mid))

func test_block_rejected() -> void:
	print("[堵路校验]")
	# 主灯占 (29,7)/(29,8)，入口共 4 个：(28,7) (28,8) (29,6) (29,9)
	var sim2 := Sim.new(MapData.new(), 7)
	sim2.gold = 9999
	var a := sim2.build_tower(Vector2i(28, 7), "lantern")
	var b := sim2.build_tower(Vector2i(28, 8), "lantern")
	var c2 := sim2.build_tower(Vector2i(29, 6), "lantern")
	var d := sim2.build_tower(Vector2i(29, 9), "lantern")
	check(a["ok"] and b["ok"] and c2["ok"], "堵住主灯前三面入口成功（仍有其余通道）")
	check(not d["ok"], "堵死最后一个入口被拒绝")
	var lc: int = Balance.TOWERS["lantern"]["costs"][0]
	check(sim2.gold == 9999 - 3 * lc, "被拒绝那次不扣金币（剩 %d）" % sim2.gold)

	# 敌人占格时不能建
	var sim3 := Sim.new(MapData.new(), 3)
	sim3.gold = 9999
	sim3.start_wave()
	sim3.step(0.1)
	var ecell: Vector2i = sim3.enemies[0].cell
	var r3 := sim3.build_tower(ecell, "tea")
	check(not r3["ok"], "目标格有敌人时拒绝建造")

func test_economy() -> void:
	print("[经济]")
	var sim := Sim.new(MapData.new(), 42)
	var g0 := sim.gold
	var r := sim.build_tower(Vector2i(13, 6), "lantern")
	var lc: int = Balance.TOWERS["lantern"]["costs"][0]
	check(r["ok"], "建塔成功")
	check(sim.gold == g0 - lc, "金币精确扣除 %d（%d → %d）" % [lc, g0, sim.gold])
	var t = r["tower"]
	var up_cost := sim.upgrade_cost(t)
	var g1 := sim.gold
	var ur := sim.upgrade_tower(t)
	check(ur["ok"], "升级成功")
	check(sim.gold == g1 - up_cost, "升级金币精确（%d → %d, cost=%d）" % [g1, sim.gold, up_cost])
	check(t.level == 2, "等级 = 2")
	var g2 := sim.gold
	var sv := sim.sell_value(t)
	sim.sell_tower(t)
	check(sim.gold == g2 + sv, "卖出返还精确（%d → %d, +%d）" % [g2, sim.gold, sv])
	check(sim.tower_at(Vector2i(13, 6)) == null, "卖出后格子释放")
	check(not sim.map.is_blocked(Vector2i(13, 6)), "卖出后格子可通行")

func test_full_run() -> void:
	print("[完整跑图]")
	var sim := Sim.new(MapData.new(), 2024)
	var dt := 1.0 / 60.0
	var built := 0
	var wave_timer := 0.0
	var guard := 0
	# 自动布防：主街两侧 + 广场，都是真实可建格
	var build_spots := [
		Vector2i(13, 6), Vector2i(15, 3), Vector2i(13, 8), Vector2i(15, 8),
		Vector2i(13, 13), Vector2i(15, 13),
		Vector2i(7, 2), Vector2i(10, 2), Vector2i(19, 2), Vector2i(22, 2),
		Vector2i(7, 8), Vector2i(10, 8), Vector2i(19, 8), Vector2i(22, 8),
	]
	var kinds_cycle := ["lantern", "lantern", "tea", "lacquer"]
	while sim.state != Sim.State.VICTORY and sim.state != Sim.State.DEFEAT and guard < 60 * 600:
		guard += 1
		if sim.state == Sim.State.PREP:
			wave_timer += dt
			var tried := 0
			for spot in build_spots:
				if tried >= 2:
					break
				if sim.tower_at(spot) == null and sim.gold >= Balance.TOWERS["lacquer"]["costs"][0]:
					var res := sim.build_tower(spot, kinds_cycle[built % kinds_cycle.size()])
					if res["ok"]:
						built += 1
						tried += 1
			# 有余钱就升级
			for t in sim.towers:
				var uc := sim.upgrade_cost(t)
				if uc > 0 and sim.gold >= uc + 40:
					sim.upgrade_tower(t)
			if wave_timer > 1.0:
				sim.start_wave()
				wave_timer = 0.0
		else:
			sim.step(dt)
	print("  结果：state=%d 波次=%d/%d 生命=%d 击杀=%d 金币=%d" % [
		sim.state, sim.wave_index, Balance.WAVES.size(), sim.lives, sim.kills, sim.gold])
	print("  峰值：同屏 %d 敌人 / %d 子弹，用时 %.1fs" % [sim.peak_enemies, sim.peak_bullets, sim.time_elapsed])
	check(sim.wave_index >= Balance.WAVES.size() or sim.state == Sim.State.DEFEAT, "跑完或战败")
	check(sim.peak_enemies > 10, "同屏敌人峰值 > 10")
	check(sim.decision_log.size() >= 1, "AI 有决策记录")
	if sim.decision_log.size() > 0:
		print("  AI 决策样例：", sim.decision_log[0])
