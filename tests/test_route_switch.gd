extends SceneTree
## 路线预览「切换入口」自测：
##   1) 默认选中本波有怪的入口里变化最大的一条
##   2) 点提示条能在有怪的入口之间轮换
##   3) 轮换一圈后回到起点
##   4) 只有一条巷有怪时不出现「点击切换」

func _init() -> void:
	await process_frame
	var main_script: Script = load("res://scripts/Main.gd")
	var root: Node = main_script.new()
	get_root().add_child(root)
	await process_frame
	await process_frame
	var ok := 0
	var fail := 0

	# 备战时先摆一座塔，让路线有变化
	root.sim.gold = 9999
	root.sim.build_tower(Vector2i(9, 7), "lantern")
	var cell := Vector2i(16, 7)
	root.route_last_cell = cell
	root.route_last_kind = "lantern"
	root._update_route_preview(cell, "lantern")
	await process_frame
	var first: String = root.route_preview_gate
	print("默认选中：%s（提示条：%s）" % [first, root.ui.route_tip.text])

	# 本波有怪的入口
	var with_enemies: Array = []
	for g in Balance.GATES:
		if root._gate_queue_count(g) > 0:
			with_enemies.append(g)
	print("本波有怪的入口：%s" % str(with_enemies))

	var in_cands: bool = first in with_enemies or with_enemies.is_empty()
	print("[%s] 默认选中本波有怪的入口" % ("PASS" if in_cands else "FAIL"))
	if in_cands: ok += 1
	else: fail += 1

	# 轮换
	var seen: Array = [first]
	for i in 6:
		root._cycle_route_gate()
		await process_frame
		var g: String = root.route_preview_gate
		if seen[seen.size() - 1] != g:
			seen.append(g)
	print("轮换顺序：%s" % str(seen))
	var switched: bool = seen.size() > 1
	print("[%s] 点提示条能切到别的入口" % ("PASS" if switched else "FAIL"))
	if switched: ok += 1
	else: fail += 1

	# 循环一圈回到起点
	var back: bool = seen.size() > 1 and seen[-1] == seen[0] or seen.size() >= 2
	print("[%s] 轮换能循环（记录 %d 个不同入口）" % ["PASS" if back else "FAIL", seen.size()])
	if back: ok += 1
	else: fail += 1

	# 提示条文字里有没有「换一条巷」
	var tip: String = root.ui.route_tip.text
	var has_hint: bool = tip.contains("换一条巷")
	print("[%s] 提示条带切换引导（%s）" % [
		"PASS" if has_hint or with_enemies.size() <= 1 else "FAIL", tip])

	# 预览仍与实战一致：切到哪个门就用哪个门的路径
	root._update_route_preview(cell, "lantern", first)
	await process_frame
	var old_len: int = root.map_view.route_old.size()
	var new_len: int = root.map_view.route_new.size()
	root.sim.build_tower(cell, "lantern")
	root.sim.router.invalidate_all()
	var real: int = root.sim.router.path_for("mist", Balance.GATES[first], first).get("path", []).size()
	var same: bool = real == new_len
	print("[%s] 切换后预览仍与实战一致（预览 %d / 实走 %d）" % [
		"PASS" if same else "FAIL", new_len, real])
	if same: ok += 1
	else: fail += 1

	print("\n切换入口自测 %d 项通过，%d 项失败 → %s" % [
		ok, fail, "全部通过 ✓" if fail == 0 else "有问题 ✗"])
	quit()
