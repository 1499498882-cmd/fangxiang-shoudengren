extends SceneTree
## 寻路策略验收：入口路线 / 火力规避 / 堵路重算 / 长期压力
##
## 用法：
##   godot --headless --path . --script "res://tests/test_routing.gd"

var failures: Array = []

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  ✓ ", msg)
	else:
		print("  ✗ ", msg)
		failures.append(msg)

func _init() -> void:
	print("=== 坊巷守灯人 · 寻路策略验收 ===")
	test_gates()
	test_fire_avoid()
	test_recheck_on_fire()
	test_block_and_reroute()
	test_stress()
	print("")
	if failures.is_empty():
		print("全部通过 ✓")
		quit(0)
	else:
		print("失败 %d 项：" % failures.size())
		for f in failures:
			print(" - ", f)
		quit(1)

# ---------------------------------------------------------
# ① 空场三入口：各自从实际出生格寻路，上下两队不被拉到中路
# ---------------------------------------------------------
func test_gates() -> void:
	print("\n[① 三入口空场路线]")
	var sim := Sim.new(MapData.new(), 11)
	sim.state = Sim.State.PREP
	var avg := {}
	for gate in ["main", "left", "right"]:
		sim._spawn_enemy("mist", gate)
		var e = sim.enemies[sim.enemies.size() - 1]
		var gate_cell: Vector2i = Balance.GATES[gate]
		var rows: Array = []
		var ys := 0.0
		for c in e.path:
			if c.x < 15:
				rows.append(c.y)
				ys += float(c.y)
		var m := ys / maxf(1.0, float(rows.size()))
		avg[gate] = m
		print("  %-5s 起点=%s 实际格=%s 步数=%d 经过格数=%d" % [
			gate, str(gate_cell), str(e.path[0]), e.path.size() - 1, e.path.size()])
		print("        前半段(x<15)行号=%s 平均y=%.2f" % [str(rows), m])
		print("        路线=%s" % str(e.path))
		check(e.path.size() > 0, "%s 有可行路线" % gate)
		check(e.path[0] == gate_cell, "%s 从自己的出生格 %s 出发" % [gate, str(gate_cell)])
	check(float(avg["left"]) < 6.5, "left 前半段贴出生侧（平均 y=%.2f < 6.5）" % avg["left"])
	check(float(avg["right"]) > 9.5, "right 前半段贴出生侧（平均 y=%.2f > 9.5）" % avg["right"])
	check(float(avg["main"]) >= 7.0 and float(avg["main"]) <= 9.0, "main 走中路（平均 y=%.2f）" % avg["main"])

	# 同一小队同一入口：等价岔路必须一致（确定性方向序，无随机）
	var n0: int = sim.enemies.size()
	sim._spawn_enemy("mist", "left")
	sim._spawn_enemy("mist", "left")
	var a = sim.enemies[n0]
	var b = sim.enemies[n0 + 1]
	check(a.path == b.path, "同队同入口的两只怪路线完全一致（确定性）")

	# 「可建塔」不能被误判成「不可走」
	var bad := 0
	for y in sim.map.rows:
		for x in sim.map.cols:
			var c := Vector2i(x, y)
			if sim.map.is_buildable(c) and sim.map.is_blocked(c):
				bad += 1
	check(bad == 0, "所有可建格都可通行（误判 %d 格）" % bad)

# ---------------------------------------------------------
# ② 中路火力区：快怪绕低火力，胖怪吃正面
# ---------------------------------------------------------
func test_fire_avoid() -> void:
	print("\n[② 中路火力区：fast vs thick]")
	var sim := Sim.new(MapData.new(), 22)
	sim.state = Sim.State.PREP
	sim.gold = 9999
	var towers := [Vector2i(8, 5), Vector2i(10, 5), Vector2i(12, 5), Vector2i(13, 5)]
	for c in towers:
		var r: Dictionary = sim.build_tower(c, "lantern")
		check(r["ok"], "火力区建塔 %s" % str(c))
	var short_steps: int = sim.router.shortest_path(Balance.GATES["main"]).size() - 1
	print("  真实最短路（main）= %d 步" % short_steps)

	sim._spawn_enemy("fast_mist", "main")
	var fast = sim.enemies[sim.enemies.size() - 1]
	sim._spawn_enemy("thick_mist", "main")
	var thick = sim.enemies[sim.enemies.size() - 1]

	var f_fire := 0
	for c in fast.path:
		f_fire += sim.router.fire_at(c)
	var t_fire := 0
	for c in thick.path:
		t_fire += sim.router.fire_at(c)
	var f_steps: int = fast.path.size() - 1
	var t_steps: int = thick.path.size() - 1
	var f_extra := f_steps - short_steps
	var t_extra := t_steps - short_steps
	print("  fast_mist : 步数=%d 火力=%d 比最短路多=%d 是否≤4=%s" % [f_steps, f_fire, f_extra, str(f_extra <= 4)])
	print("              路线=%s" % str(fast.path))
	print("  thick_mist: 步数=%d 火力=%d 比最短路多=%d" % [t_steps, t_fire, t_extra])
	print("              路线=%s" % str(thick.path))

	check(f_steps != t_steps or fast.path != thick.path, "两种怪路线不同")
	check(f_fire < t_fire, "快怪火力 %d < 胖怪火力 %d" % [f_fire, t_fire])
	check(f_extra <= 4, "快怪绕行 %d 格 ≤ 4" % f_extra)
	check(t_steps == short_steps and t_extra == 0, "胖怪走真实最短路（%d 步）" % t_steps)
	print("  单次选路寻路计数：%s" % str(sim.router.metrics()))

# ---------------------------------------------------------
# ②b 只改火力（升级）时：快怪进入下一格才重评估，收益不足不掉头
# ---------------------------------------------------------
func test_recheck_on_fire() -> void:
	print("\n[②b 火力变化触发的重评估]")
	var sim := Sim.new(MapData.new(), 66)
	sim.gold = 9999
	sim.state = Sim.State.PLAYING
	sim._spawn_enemy("fast_mist", "main")
	var e = sim.enemies[0]
	e.hp = 100000.0          # 测试期间不被打死，只看寻路行为
	e.max_hp = 100000.0
	for i in 90:
		sim.step(1.0 / 60.0)
	check(sim.build_tower(Vector2i(13, 7), "lantern")["ok"], "路边建塔（通行变化，强制重算一次）")
	var ver_before: int = int(sim.router.stats["recheck"])
	check(sim.upgrade_tower(sim.towers[0])["ok"], "升级塔（只改火力）")
	for i in 120:
		sim.step(1.0 / 60.0)
	var ver_after: int = int(sim.router.stats["recheck"])
	print("  升级后 2 秒内快怪重评估 %d 次，换路 %d 次" % [
		ver_after - ver_before, int(sim.router.stats["reroute"])])
	check(ver_after > ver_before, "快怪进入下一格时重新评估了路线")
	check(int(sim.router.stats["reroute"]) == 0, "收益不足 15% 时没有换路（不来回掉头）")

# ---------------------------------------------------------
# ③ 堵路重算 / 封死出生口 / 困死场上怪物
# ---------------------------------------------------------
func test_block_and_reroute() -> void:
	print("\n[③ 堵路与封死校验]")
	var sim := Sim.new(MapData.new(), 33)
	sim.gold = 9999
	sim.state = Sim.State.PLAYING
	sim.wave_running = true
	sim._spawn_enemy("thick_mist", "main")
	var e = sim.enemies[0]
	var dt := 1.0 / 60.0
	var steps := 0
	while e.alive and e.cell.x < 6 and steps < 1200:
		sim.step(dt)
		steps += 1
	print("  雾团走到 %s（用了 %d 帧，路径序号 %d）" % [str(e.cell), steps, e.path_idx])
	var target: Vector2i = Vector2i(-1, -1)
	for i in range(e.path_idx + 2, mini(e.path.size(), e.path_idx + 6)):
		var c: Vector2i = e.path[i]
		if c == e.cell:
			continue
		if sim.map.is_buildable(c):
			target = c
			break
	check(target.x >= 0, "找到前方可建的路径格 %s" % str(target))
	var before_cell: Vector2i = e.cell
	var r: Dictionary = sim.build_tower(target, "lantern")
	check(r["ok"], "在雾团前方建塔成功（%s）" % str(target))
	check(e.path.size() > 1 and e.path[0] == before_cell, "怪物从当前位置 %s 重新寻路" % str(before_cell))
	check(not (target in e.path), "新路线绕开新塔 %s" % str(target))
	var moved := false
	for i in 180:
		sim.step(dt)
		if e.path_idx > 0 or e.cell != before_cell:
			moved = true
			break
	check(moved, "绕行后继续前进（未原地卡住）")
	print("  绕行后位置=%s 步数=%d" % [str(e.cell), e.path.size() - 1])

	# 封死 left 出生口
	var sim2 := Sim.new(MapData.new(), 44)
	sim2.gold = 9999
	var b1: Dictionary = sim2.build_tower(Vector2i(1, 3), "lantern")
	var b2: Dictionary = sim2.build_tower(Vector2i(0, 2), "lantern")
	var gold_before: int = sim2.gold
	var b3: Dictionary = sim2.build_tower(Vector2i(0, 4), "lantern")
	print("  封 left 口：%s / %s / %s（最后应失败：%s）" % [
		str(b1["ok"]), str(b2["ok"]), str(b3["ok"]), str(b3["reason"])])
	check(b1["ok"] and b2["ok"], "前两座塔挡住 left 部分出口")
	check(not b3["ok"], "封死 left 出生口被拒绝")
	check(sim2.gold == gold_before, "被拒绝不扣金币（%d）" % sim2.gold)

	# 困死场上怪物
	var sim3 := Sim.new(MapData.new(), 55)
	sim3.gold = 9999
	sim3.state = Sim.State.PREP
	sim3._spawn_enemy("mist", "main")
	var e3 = sim3.enemies[0]
	e3.cell = Vector2i(5, 8)
	e3.pos = sim3.map.cell_to_world(e3.cell)
	var ring := [Vector2i(4, 8), Vector2i(6, 8), Vector2i(5, 7), Vector2i(5, 9)]
	var results: Array = []
	for c in ring:
		# 清掉旧路线，避免「下一格」判定抢先拦下，专注验证连通性拦截
		e3.path = []
		e3.path_idx = 0
		results.append(sim3.build_tower(c, "lantern"))
	var gold3: int = sim3.gold
	var sealed: bool = false
	for res in results:
		print("  围困建塔 → ok=%s reason=%s" % [str(res["ok"]), str(res["reason"])])
		if not res["ok"]:
			sealed = true
	check(sealed, "把场上雾团围死被拒绝")
	check(gold3 == 9999 - Balance.TOWERS["lantern"]["costs"][0] * 3, "被拒绝那次不扣金币（剩 %d）" % gold3)

# ---------------------------------------------------------
# ④ 建造 / 售卖 / 后期波次压力
# ---------------------------------------------------------
func test_stress() -> void:
	print("\n[④ 建造售卖 + 后期波次压力]")
	var sim := Sim.new(MapData.new(), 777)
	sim.gold = 99999
	sim.lives = 9999
	var dt := 1.0 / 60.0
	var spots := [
		Vector2i(13, 3), Vector2i(15, 3), Vector2i(13, 6), Vector2i(15, 6),
		Vector2i(13, 9), Vector2i(15, 9), Vector2i(13, 12), Vector2i(15, 12),
		Vector2i(7, 2), Vector2i(10, 2), Vector2i(19, 2), Vector2i(22, 2),
		Vector2i(7, 8), Vector2i(10, 8), Vector2i(19, 8), Vector2i(22, 8),
		Vector2i(4, 5), Vector2i(24, 5),
	]
	var kinds := ["lantern", "tea", "lacquer"]
	var built := 0
	var wave_timer := 0.0
	var sell_timer := 0.0
	var up_timer := 0.0
	var up_idx := 0
	var play_ups := 0
	var last_up_wave := -1
	var t := 0.0
	var guard := 0
	var track: Dictionary = {}
	var stalls := 0
	var max_enemies := 0
	while sim.wave_index < 9 and sim.state != Sim.State.DEFEAT and guard < 60 * 480:
		guard += 1
		t += dt
		if sim.state == Sim.State.PREP:
			wave_timer += dt
			for spot in spots:
				if sim.tower_at(spot) == null:
					var kind: String = kinds[built % kinds.size()]
					if sim.gold >= Balance.TOWERS[kind]["costs"][0]:
						if sim.build_tower(spot, kind)["ok"]:
							built += 1
			if sim.towers.size() > 0 and last_up_wave != sim.wave_index:
				last_up_wave = sim.wave_index
				var tw = _first_upgradable(sim)
				if tw != null:
					sim.upgrade_tower(tw)
			if wave_timer > 0.4:
				sim.start_wave()
				wave_timer = 0.0
		else:
			sim.step(dt)
			sell_timer += dt
			up_timer += dt
			if up_timer > 15.0 and sim.towers.size() > 0:
				# 战斗中升级（只改火力，不改通行），快怪会在进入下一格时重新评估
				up_timer = 0.0
				up_idx += 1
				var tw = _first_upgradable(sim)
				if tw != null and sim.upgrade_tower(tw)["ok"]:
					play_ups += 1
			if sell_timer > 30.0 and sim.towers.size() > 0:
				sell_timer = 0.0
				sim.sell_tower(sim.towers[sim.towers.size() - 1])
		max_enemies = maxi(max_enemies, sim.enemies.size())
		for e in sim.enemies:
			if not e.alive:
				continue
			var rec = track.get(e.id, null)
			if rec == null or int(rec["idx"]) != e.path_idx:
				track[e.id] = {"idx": e.path_idx, "t": t}
			elif t - float(rec["t"]) > 8.0:
				stalls += 1
				track[e.id] = {"idx": e.path_idx, "t": t}

	var m: Dictionary = sim.router.metrics()
	var total: int = int(m["dijkstra"])
	var hits: int = int(m["cache_hit"])
	var miss: int = int(m["cache_miss"])
	var rate := float(hits) / maxf(1.0, float(hits + miss))
	print("  结果：波次 %d/10 生命 %d 击杀 %d 建塔 %d 战斗中升级 %d 同屏峰值 %d 用时 %.0fs" % [
		sim.wave_index, sim.lives, sim.kills, built, play_ups, max_enemies, sim.time_elapsed])
	print("  寻路统计：BFS=%d Dijkstra=%d 缓存命中=%d 未命中=%d 命中率=%.1f%% 单帧峰值=%d 进格=%d 快怪重评估=%d 换路=%d 火力版本=%d" % [
		int(m["bfs"]), total, hits, miss, rate * 100.0, int(m["peak_tick"]), int(m["enter"]), int(m["recheck"]), int(m["reroute"]), int(m["fire_version"])])
	check(sim.wave_index >= 8, "跑到第 %d 波（≥8，后期波次）" % sim.wave_index)
	check(int(m["peak_tick"]) <= 64, "单帧 Dijkstra 峰值 %d ≤ 64" % int(m["peak_tick"]))
	check(hits > miss, "缓存命中 %d > 未命中 %d" % [hits, miss])
	check(stalls == 0, "没有雾团长时间原地（stalls=%d）" % stalls)
	check(int(m["reroute"]) <= sim.kills + sim.enemies.size() + 200, "换路次数 %d 未失控" % int(m["reroute"]))

## 找一座还能升级的塔（优先低等级），模拟玩家持续升级
func _first_upgradable(sim: Sim):
	var best = null
	for tw in sim.towers:
		if sim.upgrade_cost(tw) > 0:
			best = tw
			break
	return best
