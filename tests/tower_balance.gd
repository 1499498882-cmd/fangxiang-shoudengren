extends SceneTree
## 三塔平衡测试：用真实 Sim（出怪/移动/攻击/金币/胜负全走正式逻辑）
## 运行：godot --headless --path <项目> --script res://tests/tower_balance.gd

const DT := 0.05
const MAX_STEPS := 400000

## 布局定义：{kind, cell} 或 {upgrade, cell}
## 按顺序消费：金币不够就等下一波继续

func _init() -> void:
	print("========== 三塔平衡测试 ==========")
	var seed_v := 20261206

	var layouts := {
		"A_沿路花灯": _layout_a(),
		"B_U型弯道": _layout_b(),
		"C_分段布防": _layout_c(),
	}
	for name in layouts:
		print("\n--- ", name, " ---")
		var r := _play(layouts[name], seed_v)
		_report(name, r)

	_mechanic_tests()
	quit()

# ---------------- 布局 ----------------
## A：直观打法 —— 沿整条主街与左巷均匀摆花灯，每座只负责一段
func _layout_a() -> Array:
	return [
		{"kind": "lantern", "cell": Vector2i(6, 6)},
		{"kind": "lantern", "cell": Vector2i(8, 8)},
		{"kind": "lantern", "cell": Vector2i(10, 6)},
		{"kind": "lantern", "cell": Vector2i(12, 8)},
		{"upgrade": true, "cell": Vector2i(6, 6)},
		{"kind": "lantern", "cell": Vector2i(15, 8)},
		{"upgrade": true, "cell": Vector2i(8, 8)},
		{"kind": "lantern", "cell": Vector2i(17, 8)},
		{"upgrade": true, "cell": Vector2i(10, 6)},
		{"kind": "lantern", "cell": Vector2i(20, 6)},
		{"upgrade": true, "cell": Vector2i(12, 8)},
		{"kind": "lantern", "cell": Vector2i(23, 8)},
		{"upgrade": true, "cell": Vector2i(15, 8)},
		{"kind": "lantern", "cell": Vector2i(26, 6)},
		{"upgrade": true, "cell": Vector2i(17, 8)},
		{"upgrade": true, "cell": Vector2i(20, 6)},
		{"upgrade": true, "cell": Vector2i(6, 6)},
		{"upgrade": true, "cell": Vector2i(23, 8)},
		{"upgrade": true, "cell": Vector2i(8, 8)},
		{"upgrade": true, "cell": Vector2i(26, 6)},
		{"upgrade": true, "cell": Vector2i(10, 6)},
		{"upgrade": true, "cell": Vector2i(12, 8)},
		{"upgrade": true, "cell": Vector2i(15, 8)},
		{"upgrade": true, "cell": Vector2i(17, 8)},
		{"upgrade": true, "cell": Vector2i(20, 6)},
		{"upgrade": true, "cell": Vector2i(23, 8)},
		{"upgrade": true, "cell": Vector2i(26, 6)},
	]

## B：U 型弯道 —— 在中央主街 y=7 砌一格堵路，怪改走 y=8/9，
## 漆铺压在回弯内侧吃到整轮三笔；茶摊摆在出口延长花灯覆盖
func _layout_b() -> Array:
	return [
		{"kind": "lantern", "cell": Vector2i(9, 6)},
		{"kind": "lantern", "cell": Vector2i(11, 8)},
		{"kind": "lantern", "cell": Vector2i(16, 7)},
		{"kind": "lantern", "cell": Vector2i(13, 6)},
		{"kind": "lacquer", "cell": Vector2i(16, 8)},
		{"upgrade": true, "cell": Vector2i(9, 6)},
		{"kind": "tea", "cell": Vector2i(17, 9)},
		{"kind": "lantern", "cell": Vector2i(19, 6)},
		{"upgrade": true, "cell": Vector2i(11, 8)},
		{"kind": "lacquer", "cell": Vector2i(22, 8)},
		{"upgrade": true, "cell": Vector2i(16, 7)},
		{"kind": "lantern", "cell": Vector2i(22, 9)},
		{"upgrade": true, "cell": Vector2i(13, 6)},
		{"upgrade": true, "cell": Vector2i(16, 8)},
		{"kind": "lantern", "cell": Vector2i(24, 6)},
		{"upgrade": true, "cell": Vector2i(19, 6)},
		{"upgrade": true, "cell": Vector2i(22, 8)},
		{"upgrade": true, "cell": Vector2i(17, 9)},
		{"upgrade": true, "cell": Vector2i(22, 9)},
		{"upgrade": true, "cell": Vector2i(24, 6)},
	]

## C：分段布防 —— 前段茶摊拖住黄鼬，主街密集花灯，后段漆铺收厚血
func _layout_c() -> Array:
	return [
		{"kind": "tea", "cell": Vector2i(6, 7)},
		{"kind": "lantern", "cell": Vector2i(9, 6)},
		{"kind": "lantern", "cell": Vector2i(10, 8)},
		{"kind": "lantern", "cell": Vector2i(13, 6)},
		{"kind": "lantern", "cell": Vector2i(14, 8)},
		{"kind": "lantern", "cell": Vector2i(17, 7)},
		{"kind": "lacquer", "cell": Vector2i(19, 8)},
		{"kind": "lantern", "cell": Vector2i(21, 6)},
		{"kind": "lantern", "cell": Vector2i(22, 8)},
		{"kind": "lacquer", "cell": Vector2i(24, 7)},
		{"kind": "lantern", "cell": Vector2i(25, 9)},
		{"upgrade": true, "cell": Vector2i(9, 6)},
		{"upgrade": true, "cell": Vector2i(10, 8)},
		{"upgrade": true, "cell": Vector2i(13, 6)},
		{"upgrade": true, "cell": Vector2i(14, 8)},
		{"upgrade": true, "cell": Vector2i(17, 7)},
		{"upgrade": true, "cell": Vector2i(19, 8)},
		{"upgrade": true, "cell": Vector2i(21, 6)},
		{"upgrade": true, "cell": Vector2i(22, 8)},
		{"upgrade": true, "cell": Vector2i(24, 7)},
		{"upgrade": true, "cell": Vector2i(25, 9)},
		{"upgrade": true, "cell": Vector2i(6, 7)},
		{"kind": "lantern", "cell": Vector2i(27, 7)},
		{"upgrade": true, "cell": Vector2i(27, 7)},
	]

# ---------------- 跑一局 ----------------
func _play(builds: Array, seed_v: int) -> Dictionary:
	var map := MapData.new()
	var sim := Sim.new(map, seed_v)
	var idx := 0
	var waves := 0
	while waves < Balance.WAVES.size():
		# 准备期：按顺序尽量建塔 / 升级（金币不足就等下一波）
		while idx < builds.size():
			var b: Dictionary = builds[idx]
			var cell: Vector2i = b["cell"]
			if b.get("upgrade", false):
				var t = sim.tower_at(cell)
				if t == null:
					idx += 1
					continue
				var uc := sim.upgrade_cost(t)
				if uc < 0:
					idx += 1
					continue
				if sim.gold < uc:
					break
				sim.upgrade_tower(t)
				idx += 1
			else:
				var kind: String = b["kind"]
				var cost := int(Balance.TOWERS[kind]["costs"][0])
				if sim.gold < cost:
					break
				var res := sim.build_tower(cell, kind)
				if not res["ok"]:
					print("   [建不了] ", cell, " ", res["reason"])
					idx += 1
					continue
				idx += 1
		# 布局消耗完后，把多余的钱都升到现有塔上（真实玩家也会这么做）
		var guard_up := 0
		while idx >= builds.size() and guard_up < 200:
			guard_up += 1
			var upgraded := false
			for t in sim.towers:
				var uc := sim.upgrade_cost(t)
				if uc > 0 and sim.gold >= uc:
					sim.upgrade_tower(t)
					upgraded = true
					break
			if not upgraded:
				break
		# 还有余钱就继续铺塔（优先贴着主路径铺，模拟玩家直觉）
		var guard_build := 0
		while sim.gold >= 60 and guard_build < 80:
			guard_build += 1
			var path_cells: Array = map.find_path(Balance.GATES["main"], Balance.GOAL_CELL)
			var cands: Array = []
			for y in Balance.ROWS:
				for x in Balance.COLS:
					var c := Vector2i(x, y)
					if not map.is_buildable(c) or sim.tower_at(c) != null:
						continue
					var best_d := 99
					for pc in path_cells:
						best_d = mini(best_d, absi(pc.x - c.x) + absi(pc.y - c.y))
					if best_d <= 2:
						cands.append([best_d, c])
			cands.sort_custom(func(a, b): return a[0] < b[0])
			var placed := false
			for item in cands:
				if sim.build_tower(item[1], "lantern")["ok"]:
					placed = true
					break
			if not placed:
				break
		if sim.state != Sim.State.PREP:
			break
		sim.start_wave()
		var guard := 0
		var lives_before := sim.lives
		while sim.state == Sim.State.PLAYING and guard < MAX_STEPS:
			sim.step(DT)
			guard += 1
		waves = sim.wave_index
		print("    第%d波: 剩余命 %d (漏 %d) 击杀累计 %d" % [
			waves, sim.lives, lives_before - sim.lives, sim.kills])
		if sim.state == Sim.State.VICTORY or sim.state == Sim.State.DEFEAT:
			break
	return {
		"state": sim.state,
		"lives": sim.lives,
		"kills": sim.kills,
		"waves": sim.wave_index,
		"gold": sim.gold,
		"time": sim.time_elapsed,
		"towers": sim.towers.size(),
		"detail": _tower_detail(sim),
		"leaks": _leak_summary(sim),
	}

func _leak_summary(sim: Sim) -> String:
	if sim.leaks.is_empty():
		return "无"
	var by_wave: Dictionary = {}
	for l in sim.leaks:
		var key := "第%d波" % (int(l["wave"]) + 1)
		var name: String = Balance.ENEMIES[l["kind"]]["name"]
		var hp: float = float(l.get("hp_left", 0.0))
		by_wave[key] = by_wave.get(key, [])
		by_wave[key].append("%s(剩%.0f)" % [name, hp])
	var parts: Array = []
	for k in by_wave:
		parts.append("%s:%s" % [k, ",".join(by_wave[k])])
	return " | ".join(parts)

func _tower_detail(sim: Sim) -> String:
	var parts: Array = []
	for t in sim.towers:
		parts.append("%s@%d,%d L%d dmg=%.0f" % [t.kind.substr(0, 3), t.cell.x, t.cell.y, t.level, t.total_damage])
	return " | ".join(parts)

func _report(name: String, r: Dictionary) -> void:
	var res := "失败"
	if r["state"] == Sim.State.VICTORY:
		res = "通关"
	elif r["state"] == Sim.State.DEFEAT:
		res = "失败"
	print("  结果=%s 通过波次=%d 剩余命=%d 击杀=%d 塔数=%d 用时=%.0fs 余额=%d" % [
		res, r["waves"], r["lives"], r["kills"], r["towers"], r["time"], r["gold"]])
	if r.has("detail"):
		print("  塔明细: ", r["detail"])
	if r.has("leaks"):
		print("  漏怪明细: ", r["leaks"])

# ---------------- 机制断言 ----------------
func _mechanic_tests() -> void:
	print("\n========== 机制断言 ==========")
	_test_lantern_dps()
	_test_lacquer_thirds()
	_test_tea_strongest()
	_test_lacquer_reset()
	_test_lantern_pick()

## 单塔 10 秒实际输出（验证攻击循环真的在跑）
func _test_lantern_dps() -> void:
	var map := MapData.new()
	var sim := Sim.new(map, 11)
	var cell := Vector2i(10, 6)
	sim.gold = 999
	sim.build_tower(cell, "lantern")
	var e = Sim.Enemy.new()
	e.id = 9400
	e.kind = "mist"
	e.max_hp = 10000.0
	e.hp = 10000.0
	e.speed = 0.0
	e.radius = 15.0
	e.pos = map.cell_to_world(Vector2i(10, 7))
	e.cell = Vector2i(10, 7)
	e.path = [Vector2i(10, 7), Vector2i(11, 7)]
	e.path_idx = 0
	e.alive = true
	sim.enemies.append(e)
	sim.state = Sim.State.PLAYING
	for i in 200:
		sim.step(0.05)
	var dealt: float = 10000.0 - e.hp
	var expect: float = Balance.tower_stat("lantern", 1, "damage") / Balance.tower_stat("lantern", 1, "interval") * 10.0
	print("  [%s] 一级花灯 10 秒输出 %.0f（期望约 %.0f）" % [
		"PASS" if dealt > expect * 0.7 else "FAIL", dealt, expect])

## 漆铺三击 6/6/30 且只打锁定目标
func _test_lacquer_thirds() -> void:
	var map := MapData.new()
	var sim := Sim.new(map, 7)
	var cell := Vector2i(10, 8)
	sim.gold = 999
	sim.build_tower(cell, "lacquer")
	var t = sim.tower_at(cell)
	# 造一只 100 血野猪站在塔旁
	var e = Sim.Enemy.new()
	e.id = 9001
	e.kind = "thick_mist"
	e.max_hp = 500.0
	e.hp = 500.0
	e.speed = 0.0
	e.radius = 17.0
	e.pos = map.cell_to_world(cell) + Vector2(40, 0)
	e.cell = cell
	e.path = [cell, cell]
	e.path_idx = 0
	e.alive = true
	# 再造一只旁边的小怪，验证不会被溅到
	var side = Sim.Enemy.new()
	side.id = 9002
	side.kind = "mist"
	side.max_hp = 50.0
	side.hp = 50.0
	side.speed = 0.0
	side.radius = 15.0
	side.pos = map.cell_to_world(cell) + Vector2(30, 30)
	side.cell = cell
	side.path = [cell, cell]
	side.path_idx = 0
	side.alive = true
	sim.enemies.append(e)
	sim.enemies.append(side)
	# 手动触发 3 次攻击
	for i in 3:
		var target: Sim.Enemy = sim._find_target(t)
		sim._lacquer_hit(t, target)
	var hp_ok := absf(e.hp - 320.0) < 0.01
	print("  [%s] 漆铺三击 500→%.0f（期望 320，即 15+15+150=180 伤害）" % ["PASS" if hp_ok else "FAIL", e.hp])
	var side_ok := absf(side.hp - 50.0) < 0.01
	print("  [%s] 重击不溅射（旁边怪 %.0f 血）" % ["PASS" if side_ok else "FAIL", side.hp])

## 茶圈重叠只取最强减速
func _test_tea_strongest() -> void:
	var map := MapData.new()
	var sim := Sim.new(map, 8)
	sim.gold = 9999
	sim.build_tower(Vector2i(10, 8), "tea")
	sim.build_tower(Vector2i(11, 8), "tea")
	var t2 = sim.tower_at(Vector2i(11, 8))
	t2.level = 3
	var e = Sim.Enemy.new()
	e.id = 9100
	e.kind = "fast_mist"
	e.max_hp = 500.0
	e.hp = 500.0
	e.speed = 108.0
	e.radius = 12.0
	e.pos = map.cell_to_world(Vector2i(10, 8)) + Vector2(14, 0)
	e.cell = Vector2i(10, 8)
	e.path = [Vector2i(10, 8), Vector2i(11, 8)]
	e.path_idx = 0
	e.alive = true
	sim.enemies.append(e)
	sim._refresh_slow()
	var ok1 := absf(e.slow_factor - 0.58) < 0.001
	print("  [%s] 两级茶圈重叠取最强：speed×%.2f（期望 0.58）" % ["PASS" if ok1 else "FAIL", e.slow_factor])
	# 移除三级茶摊，应回到 0.75
	sim.towers.erase(t2)
	sim._refresh_slow()
	var ok2 := absf(e.slow_factor - 0.70) < 0.001
	print("  [%s] 离开强圈回落到弱圈：speed×%.2f（期望 0.70）" % ["PASS" if ok2 else "FAIL", e.slow_factor])
	sim.towers.clear()
	sim._refresh_slow()
	var ok3 := absf(e.slow_factor - 1.0) < 0.001
	print("  [%s] 全部离开恢复：speed×%.2f（期望 1.00）" % ["PASS" if ok3 else "FAIL", e.slow_factor])

## 漆铺出圈清零
func _test_lacquer_reset() -> void:
	var map := MapData.new()
	var sim := Sim.new(map, 9)
	var cell := Vector2i(10, 8)
	sim.gold = 999
	sim.build_tower(cell, "lacquer")
	var t = sim.tower_at(cell)
	var e = Sim.Enemy.new()
	e.id = 9200
	e.kind = "thick_mist"
	e.max_hp = 200.0
	e.hp = 200.0
	e.speed = 0.0
	e.radius = 17.0
	e.pos = map.cell_to_world(cell) + Vector2(30, 0)
	e.cell = cell
	e.path = [cell, cell]
	e.path_idx = 0
	e.alive = true
	sim.enemies.append(e)
	sim._lacquer_hit(t, e)
	sim._lacquer_hit(t, e)
	var two: int = t.lacquer_hits
	# 挪到射程外
	e.pos = map.cell_to_world(cell) + Vector2(600, 0)
	var target: Sim.Enemy = sim._find_target(t)
	var reset_ok: bool = (t.lacquer_hits == 0 and target == null)
	print("  [%s] 出圈清零（2击后出圈，层数=%d 目标=%s）" % [
		"PASS" if reset_ok else "FAIL", t.lacquer_hits, "无" if target == null else "有"])

## 花灯按路径剩余选敌
func _test_lantern_pick() -> void:
	var map := MapData.new()
	var sim := Sim.new(map, 10)
	var cell := Vector2i(14, 8)
	sim.gold = 999
	sim.build_tower(cell, "lantern")
	var t = sim.tower_at(cell)
	# 两只怪都在射程内：A 更近但路程早，B 稍远但更接近终点
	var a = Sim.Enemy.new()
	a.id = 9301
	a.kind = "mist"
	a.max_hp = 100.0
	a.hp = 100.0
	a.speed = 0.0
	a.radius = 15.0
	a.path = [Vector2i(12, 8), Vector2i(13, 8), Vector2i(14, 8), Vector2i(20, 8)]
	a.path_idx = 1
	a.pos = map.cell_to_world(Vector2i(13, 8))
	a.cell = Vector2i(13, 8)
	a.alive = true
	var b = Sim.Enemy.new()
	b.id = 9302
	b.kind = "mist"
	b.max_hp = 100.0
	b.hp = 100.0
	b.speed = 0.0
	b.radius = 15.0
	b.path = [Vector2i(15, 8), Vector2i(16, 8), Vector2i(17, 8)]
	b.path_idx = 2
	b.pos = map.cell_to_world(Vector2i(15, 8))
	b.cell = Vector2i(15, 8)
	b.alive = true
	sim.enemies.append(a)
	sim.enemies.append(b)
	var picked: Sim.Enemy = sim._find_target(t)
	var ok: bool = (picked != null and picked.id == b.id)
	print("  [%s] 花灯选剩余路程最短（选中 %d，期望 %d）" % [
		"PASS" if ok else "FAIL", -1 if picked == null else picked.id, b.id])
