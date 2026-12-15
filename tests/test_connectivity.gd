extends SceneTree
## 第三步验收：空场上每块可建石砖都必须
##   1) 可走（不是隐藏禁行）
##   2) 三个入口都能走到它
##   3) 它能走到鱼丸摊
## 并检查相邻格横纵距离之和恒为 1（只走上下左右）

func _init() -> void:
	var map := MapData.new()
	var total_buildable := 0
	var walkable := 0
	var reach_from_gate := 0
	var reach_goal := 0
	var bad_walk: Array = []
	var bad_gate: Array = []
	var bad_goal: Array = []

	# 每个入口到所有格的可达性
	var from_gates: Dictionary = {}
	for g in Balance.GATES:
		var gate: Vector2i = Balance.GATES[g]
		var cache: Dictionary = {}
		for y in map.rows:
			for x in map.cols:
				var c := Vector2i(x, y)
				if c == gate:
					cache[c] = true
					continue
				cache[c] = map.find_path(gate, c).size() > 0
		from_gates[g] = cache

	for y in map.rows:
		for x in map.cols:
			var cell := Vector2i(x, y)
			if not map.is_buildable(cell):
				continue
			total_buildable += 1
			if map.is_walkable(cell):
				walkable += 1
			else:
				bad_walk.append(cell)
			var ok_gate := true
			for g in Balance.GATES:
				if not from_gates[g].get(cell, false):
					ok_gate = false
					break
			if ok_gate:
				reach_from_gate += 1
			else:
				bad_gate.append(cell)
			if map.find_path(cell, Balance.GOAL_CELL).size() > 0:
				reach_goal += 1
			else:
				bad_goal.append(cell)

	print("========== 空场连通性 ==========")
	print("  可建格总数            %d" % total_buildable)
	print("  可走（无隐藏禁行）    %d" % walkable)
	print("  三入口都能走到        %d" % reach_from_gate)
	print("  都能走到鱼丸摊        %d" % reach_goal)
	print("  [%s] 每块可建格都可走" % ("PASS" if bad_walk.is_empty() else "FAIL %d 格" % bad_walk.size()))
	print("  [%s] 每块可建格三入口可达" % ("PASS" if bad_gate.is_empty() else "FAIL %d 格" % bad_gate.size()))
	print("  [%s] 每块可建格可达终点" % ("PASS" if bad_goal.is_empty() else "FAIL %d 格" % bad_goal.size()))
	if not bad_walk.is_empty():
		print("    不可走样例: ", bad_walk.slice(0, 8))
	if not bad_gate.is_empty():
		print("    入口不可达样例: ", bad_gate.slice(0, 8))
	if not bad_goal.is_empty():
		print("    终点不可达样例: ", bad_goal.slice(0, 8))

	# 四种怪、三个入口：每步必须是上下左右
	print("\n========== 四方向检查 ==========")
	var bad_steps := 0
	for g in Balance.GATES:
		for kind in ["mist", "fast_mist", "thick_mist"]:
			var p: Array = map.find_path(Balance.GATES[g], Balance.GOAL_CELL)
			for i in range(1, p.size()):
				var d: int = absi(p[i].x - p[i - 1].x) + absi(p[i].y - p[i - 1].y)
				if d != 1:
					bad_steps += 1
			if kind == "thick_mist":
				print("  门 %-5s 步数 %d" % [g, p.size()])
	print("  [%s] 相邻格横纵距离之和恒为 1（异常 %d 处）" % [
		"PASS" if bad_steps == 0 else "FAIL", bad_steps])

	# 与旧版对照：LEGACY（有隐藏禁行）会是多少
	print("\n========== 结论 ==========")
	var all_ok: bool = bad_walk.is_empty() and bad_gate.is_empty() and bad_goal.is_empty() and bad_steps == 0
	print("  第三步地块规则 %s" % ("全部通过 ✓" if all_ok else "仍有问题 ✗"))
	quit()
