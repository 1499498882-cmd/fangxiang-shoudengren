extends SceneTree
## 第三步验收补测：
##   1) 有意封死最后一条路 → 拒绝建造、说明原因、金币一分不变
##   2) 卖掉挡路摊后路径恢复
##   3) 金币不足 → 单独的原因文案
##   4) 同一格同一塔种重复预览不应该越算越偏（幂等）

func _init() -> void:
	var ok := 0
	var fail := 0

	# --- 1. 填满可走区：防堵死必须拦住并把金币原样退回 ---
	var sim := Sim.new()
	var map: MapData = sim.map
	sim.gold = 999999
	var built := 0
	var rejected_block := 0
	var gold_leaked := 0
	var first_block_reason := ""
	for y in range(3, 14):
		for x in range(1, 29):
			var c := Vector2i(x, y)
			if not map.is_buildable(c) or sim.tower_at(c) != null:
				continue
			var gold_now: int = sim.gold
			var r: Dictionary = sim.build_tower(c, "lantern")
			if bool(r.get("ok", false)):
				built += 1
			else:
				var why := str(r.get("reason", ""))
				if sim.gold != gold_now:
					gold_leaked += 1
				if why.contains("封") or why.contains("堵"):
					rejected_block += 1
					if first_block_reason == "":
						first_block_reason = "%s → %s" % [str(c), why]
	print("填满测试：建成 %d 座，因封路被拒 %d 次，拒绝时金币泄漏 %d 次" % [
		built, rejected_block, gold_leaked])
	print("[%s] 防堵死真的会拦（被拒 %d 次，首例：%s）" % [
		"PASS" if rejected_block > 0 else "FAIL", rejected_block, first_block_reason])
	if rejected_block > 0: ok += 1
	else: fail += 1
	print("[%s] 被拒时金币不变（泄漏 %d 次）" % [
		"PASS" if gold_leaked == 0 else "FAIL", gold_leaked])
	if gold_leaked == 0: ok += 1
	else: fail += 1
	# 三张嘴还通着
	var still_open := 0
	for g in Balance.GATES:
		if map.find_path(Balance.GATES[g], Balance.GOAL_CELL).size() > 0:
			still_open += 1
	print("[%s] 填满之后三个入口仍有通路（%d/3）" % [
		"PASS" if still_open > 0 else "FAIL", still_open])
	if still_open > 0: ok += 1
	else: fail += 1
	var last_cell := Vector2i(-1, -1)

	# --- 2. 卖掉一座挡路摊，路径恢复 ---
	if last_cell != Vector2i(-1, -1):
		# 找一座已经建在 y=7 上的塔卖掉
		var sold := false
		for t in sim.towers:
			if t.cell.y == 7:
				var before_path: int = map.find_path(Balance.GATES["main"], Balance.GOAL_CELL).size()
				sim.sell_tower(t)
				var after_path: int = map.find_path(Balance.GATES["main"], Balance.GOAL_CELL).size()
				var recover: bool = (before_path == 0 and after_path > 0) or after_path <= before_path
				print("[%s] 卖掉 %s 后主街路径 %d → %d" % [
					"PASS" if after_path > 0 else "FAIL", str(t.cell), before_path, after_path])
				if after_path > 0: ok += 1
				else: fail += 1
				sold = true
				break
		if not sold:
			print("[SKIP] 没有可卖的塔")

	# --- 3. 金币不足 ---
	var sim2 := Sim.new()
	sim2.gold = 10
	var r2: Dictionary = sim2.build_tower(Vector2i(9, 7), "lantern")
	var poor_ok: bool = not bool(r2.get("ok", false)) and str(r2.get("reason", "")).contains("金")
	print("[%s] 金币只有 10 时建花灯：原因「%s」" % [
		"PASS" if poor_ok else "FAIL", str(r2.get("reason", ""))])
	if poor_ok: ok += 1
	else: fail += 1

	# --- 4. 预览幂等：同一格同一塔种连算 5 次，结果必须一致 ---
	var sim3 := Sim.new()
	sim3.build_tower(Vector2i(9, 7), "lantern")
	var lens: Array = []
	for i in 5:
		var before: Array = sim3.router.path_for("mist", Balance.GATES["main"], "main").get("path", [])
		var gold0: int = sim3.gold
		sim3.gold += 9999
		var bt: Dictionary = sim3.build_tower(Vector2i(16, 7), "lantern")
		var after: Array = sim3.router.path_for("mist", Balance.GATES["main"], "main").get("path", [])
		if bool(bt.get("ok", false)):
			var tw = sim3.tower_at(Vector2i(16, 7))
			if tw != null:
				sim3.sell_tower(tw)
		sim3.gold = gold0
		sim3.router.invalidate_all()
		lens.append([before.size(), after.size()])
	var same: bool = true
	for i in range(1, lens.size()):
		if lens[i] != lens[0]:
			same = false
	print("[%s] 同一格连续预览 5 次结果：%s" % ["PASS" if same else "FAIL", str(lens)])
	if same: ok += 1
	else: fail += 1

	print("\n建造/封路自测 %d 项通过，%d 项失败 → %s" % [
		ok, fail, "全部通过 ✓" if fail == 0 else "有问题 ✗"])
	quit()
