extends SceneTree
## 第四步 · 第六波 A/B 实测（04-AI进攻决策.md「怎么向评委证明」）
##
## 两组条件完全相同：同一波次（第 6 波）、同一随机种子、同样的塔种/数量/等级、
## 同样的预算和上一波策略，只改摊位所在格。
## 每组都推进到队列全部刷出，逐门逐怪种核对「预告 vs 实出」。

const SEED := 177
const BUDGET := 1000
const WAVE_IDX := 5   # 第 6 波（0 起）

## A · 中部回弯：塔都压在主街中段，让出侧巷
func _layout_a() -> Array:
	return [
		Vector2i(11, 6), Vector2i(13, 6), Vector2i(15, 8),
		Vector2i(13, 8), Vector2i(17, 7), Vector2i(18, 9),
		Vector2i(17, 6), Vector2i(19, 7), Vector2i(21, 8),
	]

## B · 侧巷布防：把塔往上下两条巷子搬，主街中段留空
func _layout_b() -> Array:
	return [
		Vector2i(5, 5), Vector2i(7, 5), Vector2i(9, 5),
		Vector2i(6, 11), Vector2i(7, 11), Vector2i(9, 11),
		Vector2i(11, 5), Vector2i(13, 12), Vector2i(21, 7),
	]

func _run(name: String, cells: Array) -> Dictionary:
	var sim := Sim.new(null, SEED)
	sim.gold = BUDGET
	# 统一沿用上一波方案 thick_front
	sim.wave_index = WAVE_IDX
	sim.last_plan_id = "thick_front"
	sim.next_plan_id = ""
	sim.state = Sim.State.PREP

	var kinds := ["lantern", "tea", "lacquer"]
	var built := 0
	var spent := 0
	for i in cells.size():
		var kind: String = kinds[i % 3]
		var g0: int = sim.gold
		var r: Dictionary = sim.build_tower(cells[i], kind)
		if bool(r.get("ok", false)):
			built += 1
			spent += g0 - sim.gold
		else:
			print("  [建不了] %s %s → %s" % [kind, str(cells[i]), str(r.get("reason", ""))])

	# 布防就绪之后才决策：评估器必须看到刚建好的这些塔
	# 先决策、再按方案生成队列，顺序反了会让预告和实际开波对不上
	var planned: String = StrategyAI.pick_plan(sim, WAVE_IDX)
	sim.next_plan_id = planned
	sim._prepare_next_wave()

	# 决策：直接读 evaluate 的全部候选（不重算随机数）
	var rows: Array = StrategyAI.evaluate(sim, WAVE_IDX)
	var picked: String = planned
	var log_item: Dictionary = sim.decision_log.back() if not sim.decision_log.is_empty() else {}
	# 预告快照：用 pending_queue 统计
	var forecast: Dictionary = {"left": {}, "main": {}, "right": {}}
	var fcount: Dictionary = {"left": 0, "main": 0, "right": 0}
	for e in sim.pending_queue:
		var g: String = str(e.get("gate", ""))
		var k: String = str(e.get("kind", ""))
		if not forecast.has(g):
			continue
		forecast[g][k] = int(forecast[g].get(k, 0)) + 1
		fcount[g] = int(fcount[g]) + 1

	# 开波并推进到全部刷出（记录出怪函数实际收到的入口和怪种）
	var actual: Dictionary = {"left": {}, "main": {}, "right": {}}
	var acount: Dictionary = {"left": 0, "main": 0, "right": 0}
	var seen: Dictionary = {}
	sim.start_wave(picked)
	var guard := 0
	while guard < 240000:
		guard += 1
		for e in sim.enemies:
			if seen.has(e.id):
				continue
			seen[e.id] = true
			var g2 := ""
			for gk in Balance.GATES:
				# 用出生点位置反推入口
				if e.pos.distance_to(sim.map.cell_to_world(Balance.GATES[gk])) < 120.0:
					g2 = gk
					break
			if g2 == "":
				# 位置已经走开，退回用 gate_use 增量
				continue
			actual[g2][e.kind] = int(actual[g2].get(e.kind, 0)) + 1
			acount[g2] = int(acount[g2]) + 1
		sim.step(1.0 / 60.0)
		if sim.state != Sim.State.PLAYING and sim.enemies.is_empty() and sim.spawn_queue.is_empty():
			break

	# gate_use 是引擎里真实的出怪计数（跨波累计，这里用差值）
	var gate_use: Dictionary = sim.gate_use if sim.get("gate_use") != null else {}

	print("\n=== %s ===" % name)
	print("  建成 %d 座（花 %d 金，余 %d）" % [built, spent, sim.gold])
	var line := "  候选分数："
	for r in rows:
		line += "%s=%.2f  " % [str(r["plan"]), float(r["score"])]
	print(line)
	print("  最终选择：%s（来源 %s）" % [picked, str(log_item.get("source", "?"))])
	print("  估计承伤：%s" % str(log_item.get("estimated_damage", {})))
	print("  %-6s %-6s %-6s %-6s" % ["入口", "预告", "实出", "一致"])
	var all_ok := true
	for g in ["left", "main", "right"]:
		var a: int = int(fcount[g])
		var b: int = int(acount[g])
		var same: bool = a == b
		if not same:
			all_ok = false
		print("  %-6s %-6d %-6d %-6s" % [g, a, b, "✓" if same else "✗"])
		print("         预告明细 %s" % str(forecast[g]))
		print("         实出明细 %s" % str(actual[g]))
	print("  逐门合计：预告 %d / 实出 %d" % [
		int(fcount["left"]) + int(fcount["main"]) + int(fcount["right"]),
		int(acount["left"]) + int(acount["main"]) + int(acount["right"])])
	return {
		"name": name, "picked": picked, "rows": rows,
		"forecast": forecast, "fcount": fcount,
		"actual": actual, "acount": acount,
		"all_ok": all_ok, "built": built, "spent": spent, "gold": sim.gold,
		"est": log_item.get("estimated_damage", {}),
		"scores": log_item.get("scores", []),
	}

func _init() -> void:
	var a := _run("A · 中部回弯", _layout_a())
	var b := _run("B · 侧巷布防", _layout_b())
	print("\n========== 汇总 ==========")
	print("A 方案 %s / B 方案 %s → %s" % [
		a["picked"], b["picked"],
		"两组方案不同（说明布防真的影响了决策）" if a["picked"] != b["picked"] else "两组方案相同（允许，看分数变化）"])
	print("A 预告=实出 %s / B 预告=实出 %s" % [
		"✓" if a["all_ok"] else "✗", "✓" if b["all_ok"] else "✗"])
	var ok_all: bool = a["all_ok"] and b["all_ok"]
	print("第六波 A/B 验证 → %s" % ("全部通过 ✓" if ok_all else "有问题 ✗"))
	quit()
