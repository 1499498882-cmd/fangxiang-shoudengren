extends SceneTree
## 第四步验收 · 评估器（04-AI进攻决策.md 的三条修正）
##   1) 只建漆器铺时，有效覆盖路线的估计承伤 > 0
##   2) 短暂进圈不会计满三笔
##   3) 只建茶摊时无直接伤害；茶圈与攻击塔重合时承伤变高
##   4) 承伤不按塔的数量算：1 座三级 vs 3 座一级，覆盖同一段结果不同

var ok := 0
var fail := 0

func _check(n: String, c: bool, extra: String = "") -> void:
	if c:
		ok += 1
		print("[PASS] %s %s" % [n, extra])
	else:
		fail += 1
		print("[FAIL] %s %s" % [n, extra])

func _init() -> void:
	# ---- 1. 只有漆器铺 ----
	var sim := Sim.new()
	sim.gold = 99999
	# 摆在主街目标路线附近
	var placed := false
	for c in [Vector2i(13, 6), Vector2i(13, 8), Vector2i(12, 6)]:
		if bool(sim.build_tower(c, "lacquer").get("ok", false)):
			placed = true
			break
	var est := StrategyAI.estimate_damage(sim)
	print("只建漆器铺：估计承伤 %s" % str(est))
	var best := 0.0
	for g in est:
		best = maxf(best, float(est[g]))
	_check("只建漆器铺时估计承伤 > 0", placed and best > 0.0, "（最高 %.0f）" % best)

	# ---- 2. 短暂进圈不计满三笔 ----
	# 一级漆铺：第 1 笔立即 + 之后每 1 秒一笔，角怪 52px/s，一格 56px ≈ 1.08 秒
	# 只覆盖 1 格 → 大约只能打 1～2 笔，绝不该是 180
	var sim2 := Sim.new()
	sim2.gold = 99999
	sim2.build_tower(Vector2i(13, 7), "lacquer")
	# 角怪 52px/s 走得慢，能打完一轮；黄鼬 96px/s 快速穿过，应该打不满三笔
	var est_slow := StrategyAI.estimate_damage(sim2, "mist")
	var est_fast := StrategyAI.estimate_damage(sim2, "fast_mist")
	var slow_max := 0.0
	var fast_max := 0.0
	for g in est_slow:
		slow_max = maxf(slow_max, float(est_slow[g]))
	for g in est_fast:
		fast_max = maxf(fast_max, float(est_fast[g]))
	print("同一座漆铺：角怪承伤 %.0f / 黄鼬承伤 %.0f" % [slow_max, fast_max])
	_check("快速离圈打不满三笔", fast_max < slow_max and fast_max < 360.0,
		"（黄鼬 %.0f < 角怪 %.0f）" % [fast_max, slow_max])

	# ---- 3. 只有茶摊 → 无直接伤害 ----
	var sim3 := Sim.new()
	sim3.gold = 99999
	sim3.build_tower(Vector2i(13, 7), "tea")
	var est3 := StrategyAI.estimate_damage(sim3)
	var sum3 := 0.0
	for g in est3:
		sum3 += float(est3[g])
	_check("只建茶摊时无直接伤害", is_zero_approx(sum3), "（合计 %.0f）" % sum3)

	# ---- 4. 茶摊让花灯多打 ----
	var sim4 := Sim.new()
	sim4.gold = 99999
	sim4.build_tower(Vector2i(13, 6), "lantern")
	var no_tea := 0.0
	for g in StrategyAI.estimate_damage(sim4):
		no_tea = maxf(no_tea, float(StrategyAI.estimate_damage(sim4)[g]))
	var est4a := StrategyAI.estimate_damage(sim4)
	var with_no_tea := 0.0
	for g in est4a:
		with_no_tea = maxf(with_no_tea, float(est4a[g]))
	sim4.build_tower(Vector2i(13, 7), "tea")
	var est4b := StrategyAI.estimate_damage(sim4)
	var with_tea := 0.0
	for g in est4b:
		with_tea = maxf(with_tea, float(est4b[g]))
	print("花灯单座 %.0f → 加茶摊 %.0f" % [with_no_tea, with_tea])
	_check("茶圈与攻击塔重合时承伤变高", with_tea > with_no_tea,
		"（%.0f → %.0f）" % [with_no_tea, with_tea])

	# ---- 5. 承伤不按塔数量 ----
	# A：3 座一级花灯排开；B：1 座三级花灯
	var sa := Sim.new()
	sa.gold = 99999
	for c in [Vector2i(11, 6), Vector2i(13, 6), Vector2i(17, 6)]:
		sa.build_tower(c, "lantern")
	var sb := Sim.new()
	sb.gold = 99999
	sb.build_tower(Vector2i(13, 6), "lantern")
	var tb = sb.tower_at(Vector2i(13, 6))
	if tb != null:
		sb.gold += 9999
		sb.upgrade_tower(tb)
		sb.gold += 9999
		sb.upgrade_tower(tb)
	var ea := StrategyAI.estimate_damage(sa)
	var eb := StrategyAI.estimate_damage(sb)
	var a_max := 0.0
	var b_max := 0.0
	for g in ea:
		a_max = maxf(a_max, float(ea[g]))
		b_max = maxf(b_max, float(eb[g]))
	print("3 座一级 %.0f / 1 座三级 %.0f" % [a_max, b_max])
	_check("承伤不是只看塔数量（两组数值不同）", not is_equal_approx(a_max, b_max),
		"（%.0f vs %.0f）" % [a_max, b_max])

	# ---- 6. 评分不再是「覆盖比例」驱动 ----
	var sim6 := Sim.new()
	sim6.gold = 99999
	sim6.build_tower(Vector2i(13, 7), "lacquer")
	var rows: Array = StrategyAI.evaluate(sim6, 5)
	var has_est: bool = rows.size() > 0 and rows[0].has("est") and rows[0].has("coverage")
	_check("候选评分里带上了估计承伤与覆盖率", has_est,
		"（%d 个候选，首个 est=%s）" % [rows.size(), str(rows[0].get("est", {})) if rows.size() > 0 else "-"])

	print("\n第四步评估器验收 %d 项通过，%d 项失败 → %s" % [
		ok, fail, "全部通过 ✓" if fail == 0 else "有问题 ✗"])
	quit()
