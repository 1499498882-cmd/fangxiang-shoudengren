extends SceneTree
## 建塔后再打印三路实际路径，确认塔的射程是否覆盖

func _init() -> void:
	var map := MapData.new()
	var sim := Sim.new(map, 1)
	sim.gold = 99999
	for cell in [Vector2i(6, 6), Vector2i(8, 8), Vector2i(10, 6), Vector2i(12, 8),
			Vector2i(15, 6), Vector2i(17, 8), Vector2i(20, 6), Vector2i(23, 8)]:
		var r: Dictionary = sim.build_tower(cell, "lantern")
		if not r["ok"]:
			print("!! 建塔失败 ", cell, " ", r["reason"])
	print("塔:", sim.towers.size())
	var rng_px := Balance.tower_stat("lantern", 1, "range")
	print("射程 %.0f px = %.2f 格" % [rng_px, rng_px / 56.0])
	for g in Balance.GATES:
		var start: Vector2i = Balance.GATES[g]
		var p: Array = map.find_path(start, Balance.GOAL_CELL)
		var covered := 0
		var line := ""
		for c in p:
			var wp: Vector2 = map.cell_to_world(c)
			var hit := false
			for t in sim.towers:
				if t.pos.distance_to(wp) <= rng_px:
					hit = true
					break
			if hit:
				covered += 1
				line += "*"
			else:
				line += "."
		print("== 门 ", g, " 步数 ", p.size(), "  覆盖 ", covered, "/", p.size())
		print("   ", line)
	quit()
