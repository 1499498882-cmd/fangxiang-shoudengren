extends SceneTree
## 实测减速是否持续生效：同一只怪在茶圈内 / 圈外各跑一段，
## 比较实际位移与当前移速，并检查离开圈后是否立刻恢复。
## 这是"塔的效果有没有生效"的直接证据，而不是只看配置表。

const DT := 0.05

func _init() -> void:
	print("\n========== 茶摊减速实测 ==========")
	var map := MapData.new()
	var sim := Sim.new(map, 20261208)
	sim.gold = 9999
	# 茶摊放在 (12,6)，L1 射程 2 格 = 112px
	var r: Dictionary = sim.build_tower(Vector2i(12, 6), "tea")
	print("  建茶摊: ok=%s 射程=%.0f px" % [str(r["ok"]), Balance.tower_stat("tea", 1, "range")])
	var tea_cell := Vector2i(12, 6)
	var tea_pos: Vector2 = map.cell_to_world(tea_cell)
	var rng: float = Balance.tower_stat("tea", 1, "range")

	# 圈内：主街上紧挨茶摊的一格
	var inside_cell := Vector2i(12, 7)
	var outside_cell := Vector2i(4, 7)     # 远离茶摊
	print("  圈内格 %s 距茶摊 %.0f px（射程 %.0f）" % [
		str(inside_cell), tea_pos.distance_to(map.cell_to_world(inside_cell)), rng])
	print("  圈外格 %s 距茶摊 %.0f px" % [
		str(outside_cell), tea_pos.distance_to(map.cell_to_world(outside_cell))])

	var inside := _run_segment(sim, map, inside_cell, "圈内")
	var outside := _run_segment(sim, map, outside_cell, "圈外")
	print("  圈内：slow_factor=%.2f 2 秒位移 %.0f px" % [inside[0], inside[1]])
	print("  圈外：slow_factor=%.2f 2 秒位移 %.0f px" % [outside[0], outside[1]])
	var ratio: float = inside[1] / outside[1] if outside[1] > 0.1 else 0.0
	var expect: float = 1.0 - Balance.TOWERS["tea"]["slow_rate"][0]
	print("  [%s] 实测位移比 %.2f（期望 ≈ %.2f = 1 − 减速 %.0f%%）" % [
		"PASS" if absf(ratio - expect) < 0.06 else "FAIL", ratio, expect,
		Balance.TOWERS["tea"]["slow_rate"][0] * 100.0])

	# 离开圈后立刻恢复
	var e = _make_enemy(sim, map, inside_cell)
	for i in 20:
		sim.step(DT)
	var slowed: float = e.slow_factor
	e.pos = map.cell_to_world(outside_cell)
	e.cell = outside_cell
	e.path = [outside_cell, Vector2i(5, 7)]
	e.path_idx = 0
	sim._refresh_slow()
	print("  [%s] 走出茶圈后 slow_factor 从 %.2f 恢复到 %.2f" % [
		"PASS" if absf(e.slow_factor - 1.0) < 0.01 else "FAIL", slowed, e.slow_factor])

	# 升级后减速变强
	var tea = sim.tower_at(tea_cell)
	sim.upgrade_tower(tea)
	sim.upgrade_tower(tea)
	var e2 = _make_enemy(sim, map, inside_cell)
	sim._refresh_slow()
	var expect3: float = 1.0 - Balance.TOWERS["tea"]["slow_rate"][2]
	print("  [%s] 升到 3 级后圈内 slow_factor=%.2f（期望 %.2f）" % [
		"PASS" if absf(e2.slow_factor - expect3) < 0.01 else "FAIL",
		e2.slow_factor, expect3])
	e2.alive = false
	quit()

func _make_enemy(sim: Sim, map: MapData, cell: Vector2i):
	for e in sim.enemies:
		e.alive = false
	var e = Sim.Enemy.new()
	e.id = 9100
	e.kind = "mist"
	e.max_hp = 100000.0
	e.hp = 100000.0
	e.speed = Balance.ENEMIES["mist"]["speed"]
	e.radius = 15.0
	e.pos = map.cell_to_world(cell)
	e.cell = cell
	e.path = [cell, Vector2i(cell.x + 1, cell.y)]
	e.path_idx = 0
	e.alive = true
	sim.enemies.append(e)
	return e

## 在指定格放一只怪，跑 2 秒，返回 [slow_factor, 位移]
func _run_segment(sim: Sim, map: MapData, cell: Vector2i, label: String) -> Array:
	var e = _make_enemy(sim, map, cell)
	sim.state = Sim.State.PLAYING
	var start: Vector2 = e.pos
	for i in 40:
		sim.step(DT)
	var moved: float = e.pos.distance_to(start)
	return [e.slow_factor, moved]
