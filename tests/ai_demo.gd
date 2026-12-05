extends SceneTree
## AI 决策演示：同一波、两种布防，看 Agentia 给出的进攻方案是否不同

func make_sim(build_spots: Array, seed_value: int) -> Sim:
	var sim := Sim.new(MapData.new(), seed_value)
	sim.gold = 99999
	var i := 0
	for s in build_spots:
		var kind: String = ["lantern", "tea", "lacquer"][i % 3]
		var r: Dictionary = sim.build_tower(s, kind)
		if r["ok"]:
			sim.upgrade_tower(r["tower"])
		i += 1
	sim.wave_index = 5   # 第 6 波
	return sim

func report(title: String, sim: Sim) -> void:
	print("\n=== %s ===" % title)
	var cov := StrategyAI.route_coverage(sim)
	for g in ["main", "left", "right"]:
		var c: Dictionary = cov[g]
		print("  %-6s 防守覆盖 %.0f%%  累计 DPS %.0f  路径 %d 格" % [
			g, float(c["ratio"]) * 100.0, float(c["dps"]), int(c["len"])])
	var results := StrategyAI.evaluate(sim, 5)
	for r in results:
		print("  → %-12s 得分 %.2f  %s" % [r["plan"], r["score"], r["note"]])
	var chosen := StrategyAI.pick_plan(sim, 5)
	print("  【AI 选择】%s — %s" % [chosen, Balance.PLANS[chosen]["name"]])
	sim.start_wave(chosen)
	print("  出生口分配：", sim.gate_use)

func _init() -> void:
	print("=== 同一波（第 6 波）· 两种布防 ===")
	# 布防 A：重兵守主街，两翼空虚
	var a := make_sim([
		Vector2i(13, 2), Vector2i(15, 2), Vector2i(13, 5), Vector2i(15, 5),
		Vector2i(13, 8), Vector2i(15, 8), Vector2i(13, 11), Vector2i(15, 11),
	], 101)
	report("布防 A：主街重兵，两翼空虚", a)

	# 布防 B：三路平均布防，主街稍薄
	var b := make_sim([
		Vector2i(4, 4), Vector2i(5, 4), Vector2i(24, 4), Vector2i(25, 4),
		Vector2i(7, 2), Vector2i(22, 2), Vector2i(12, 14), Vector2i(16, 14),
	], 202)
	report("布防 B：三路平均，主街较薄", b)
	quit(0)
