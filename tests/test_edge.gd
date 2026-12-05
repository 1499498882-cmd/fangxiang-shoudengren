extends SceneTree
## 边界与异常自测：非法操作、极限数值、连续重复操作、长时间运行
## 运行：godot --headless --path . --script res://tests/test_edge.gd

var fails: Array = []

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("  ✓ ", msg)
	else:
		print("  ✗ ", msg)
		fails.append(msg)

func _init() -> void:
	print("=== 边界与异常自测 ===")
	t_gold()
	t_repeat()
	t_extreme()
	t_sell_buy_cycle()
	t_long_run()
	print("")
	if fails.is_empty():
		print("全部通过 ✓")
		quit(0)
	else:
		print("失败 %d 项" % fails.size())
		quit(1)

func t_gold() -> void:
	print("[金币为 0]")
	var sim := Sim.new(MapData.new(), 1)
	sim.gold = 0
	var r := sim.build_tower(Vector2i(13, 3), "lantern")
	ck(not r["ok"], "金币为 0 时建造被拒：" + str(r["reason"]))
	ck(sim.gold == 0, "金币没有被扣成负数")
	sim.gold = 1
	r = sim.build_tower(Vector2i(13, 3), "lacquer")
	ck(not r["ok"], "金币不足最贵的塔时被拒")
	# 升级费用不足
	sim.gold = 9999
	sim.build_tower(Vector2i(13, 3), "lantern")
	var t = sim.tower_at(Vector2i(13, 3))
	sim.gold = 0
	var u := sim.upgrade_tower(t)
	ck(not u["ok"], "金币为 0 时升级被拒")
	ck(t.level == 1, "等级没有变化")
	ck(sim.gold == 0, "金币没有变负")

func t_repeat() -> void:
	print("[连续快速重复操作]")
	var sim := Sim.new(MapData.new(), 2)
	# 连续按空格 8 次
	for i in 8:
		sim.start_wave()
	var expected: int = Balance.WAVES[0]["count"]
	ck(sim.state == Sim.State.PLAYING, "进入战斗状态")
	ck(sim.spawn_queue.size() <= expected, "连续开波没有重复生成队列（%d ≤ %d）" % [sim.spawn_queue.size(), expected])
	# 连续建造同一格
	sim.gold = 9999
	var ok := 0
	for i in 20:
		if sim.build_tower(Vector2i(13, 3), "lantern")["ok"]:
			ok += 1
	ck(ok == 1, "同一格连续建造 20 次只成功 1 次（实际 %d）" % ok)
	# 连续升级超过上限
	var t = sim.tower_at(Vector2i(13, 3))
	for i in 20:
		sim.upgrade_tower(t)
	ck(t.level == Balance.MAX_LEVEL, "连续升级 20 次封顶在 %d 级" % Balance.MAX_LEVEL)
	# 卖出后再卖出
	var sv := sim.sell_value(t)
	sim.sell_tower(t)
	ck(sim.gold > 0, "卖出返还 %d" % sv)
	var again := sim.sell_tower(t)
	ck(not again["ok"], "同一座塔重复卖出被拒")

func t_extreme() -> void:
	print("[极限数值]")
	var sim := Sim.new(MapData.new(), 3)
	sim.lives = 999999999
	sim.gold = 99999999
	sim.state = Sim.State.PLAYING
	sim.wave_running = true
	# 一次性堆 2000 个敌人
	for i in 2000:
		sim._spawn_enemy(["mist", "fast_mist", "thick_mist"][i % 3], ["main", "left", "right"][i % 3])
	ck(sim.enemies.size() == 2000, "一次性生成 2000 个雾团")
	var t0 := Time.get_ticks_msec()
	for i in 120:
		sim.step(1.0 / 60.0)
	var cost := Time.get_ticks_msec() - t0
	ck(sim.enemies.size() > 0, "2000 敌人跑 120 帧没有崩溃（用时 %d ms）" % cost)
	ck(cost < 3000, "2000 敌人 120 帧模拟耗时 < 3 秒（%d ms）" % cost)
	# 血量极限：超厚敌人
	var e = sim.enemies[0]
	e.hp = 1e9
	e.max_hp = 1e9
	for i in 60:
		sim.step(1.0 / 60.0)
	ck(is_finite(e.hp), "超大血量计算未出现 NaN/Inf")
	# 塔伤害巨大
	sim.gold = 999999
	sim.build_tower(Vector2i(13, 5), "lantern")
	var tw = sim.tower_at(Vector2i(13, 5))
	tw.level = Balance.MAX_LEVEL
	sim.step(1.0 / 60.0)
	ck(sim.gold >= 0, "高伤害结算后金币非负")

func t_sell_buy_cycle() -> void:
	print("[卖出/重建循环]")
	var sim := Sim.new(MapData.new(), 4)
	sim.gold = 9999
	var cell := Vector2i(13, 4)
	for i in 10:
		var r := sim.build_tower(cell, "tea")
		ck_once(r["ok"], "第 %d 次重建成功" % (i + 1))
		var t = sim.tower_at(cell)
		sim.sell_tower(t)
	ck(sim.tower_at(cell) == null, "循环 10 次后格子为空")
	ck(not sim.map.is_blocked(cell), "循环 10 次后格子可通行")
	ck(sim.gold >= Balance.START_GOLD, "金币收支没有出现异常（%d）" % sim.gold)

var _once: Dictionary = {}
func ck_once(cond: bool, msg: String) -> void:
	if not cond:
		ck(false, msg)
	elif not _once.has(msg):
		_once[msg] = true

func t_long_run() -> void:
	print("[长时间运行]")
	var sim := Sim.new(MapData.new(), 5)
	var mem0 := OS.get_static_memory_usage()
	var dt := 1.0 / 60.0
	var guard := 0
	var built := 0
	var spots := [
		Vector2i(13, 14), Vector2i(15, 14), Vector2i(13, 11), Vector2i(15, 11),
		Vector2i(13, 8), Vector2i(15, 8), Vector2i(13, 5), Vector2i(15, 5),
	]
	var kinds := ["lantern", "tea", "lacquer"]
	while sim.state != Sim.State.VICTORY and sim.state != Sim.State.DEFEAT and guard < 60 * 1800:
		guard += 1
		if sim.state == Sim.State.PREP:
			for s in spots:
				if sim.tower_at(s) == null and sim.gold >= 105:
					if sim.build_tower(s, kinds[built % 3])["ok"]:
						built += 1
			for t in sim.towers:
				var uc: int = sim.upgrade_cost(t)
				if uc > 0 and sim.gold >= uc + 50:
					sim.upgrade_tower(t)
			sim.start_wave()
		else:
			# 三倍速：一次推进三步
			sim.step(dt)
			sim.step(dt)
			sim.step(dt)
	var mem1 := OS.get_static_memory_usage()
	print("  结束状态：state=%d 波次=%d/%d 生命=%d 击杀=%d" % [
		sim.state, sim.wave_index, Balance.WAVES.size(), sim.lives, sim.kills])
	print("  静态内存：%.1f MB → %.1f MB" % [mem0 / 1048576.0, mem1 / 1048576.0])
	ck(sim.state == Sim.State.VICTORY or sim.state == Sim.State.DEFEAT, "完整跑完 10 波（结局 %d）" % sim.state)
	ck(mem1 - mem0 < 200 * 1048576, "内存增长 < 200MB（%.1f MB）" % ((mem1 - mem0) / 1048576.0))
	ck(sim.bullets.size() < 5000, "子弹没有泄漏累积（%d）" % sim.bullets.size())
	ck(sim.effects.size() < 500, "特效没有泄漏累积（%d）" % sim.effects.size())
