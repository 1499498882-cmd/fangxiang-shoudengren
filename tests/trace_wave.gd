extends SceneTree
## 单波追踪：建 A 布局塔 → 开第 2 波 → 每 0.5 秒打印每只怪位置与被覆盖状态

func _init() -> void:
	var map := MapData.new()
	var sim := Sim.new(map, 20261206)
	sim.gold = 99999
	var cells := [Vector2i(6, 6), Vector2i(8, 8), Vector2i(10, 6), Vector2i(12, 8),
			Vector2i(17, 8), Vector2i(20, 6), Vector2i(23, 8)]
	for c in cells:
		var r: Dictionary = sim.build_tower(c, "lantern")
		if not r["ok"]:
			print("!! 建不了 ", c, " ", r["reason"])
	var rng := Balance.tower_stat("lantern", 1, "range")
	print("塔数 ", sim.towers.size(), " 射程 ", rng, "px")

	# 跳过第 1 波
	sim.start_wave()
	var g := 0
	while sim.state == Sim.State.PLAYING and g < 100000:
		sim.step(0.05)
		g += 1
	print("第1波后 命=", sim.lives, " 杀=", sim.kills)

	# 第 2 波逐段追踪
	sim.start_wave()
	print("第2波开始, 方案=", sim.current_plan)
	var last_report := -1.0
	var leaked := 0
	g = 0
	while sim.state == Sim.State.PLAYING and g < 200000:
		sim.step(0.05)
		g += 1
		var t := sim.wave_clock
		if t - last_report >= 1.0:
			last_report = t
			var line := "t=%.0fs 命=%d 杀=%d | " % [t, sim.lives, sim.kills]
			for e in sim.enemies:
				if not e.alive:
					continue
				var covered := false
				for tw in sim.towers:
					if tw.pos.distance_to(e.pos) <= rng:
						covered = true
						break
				line += "%s(%d,%d,hp%.0f%s) " % [
					e.kind.substr(0, 3), e.cell.x, e.cell.y, e.hp, "*" if covered else ""]
			if sim.enemies.size() > 0:
				print(line)
	print("第2波结束 命=", sim.lives, " 杀=", sim.kills)
	for l in sim.leaks:
		print("  漏: ", l["kind"], " 剩血 ", l["hp_left"])
	quit()
