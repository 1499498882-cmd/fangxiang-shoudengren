extends SceneTree
## 失败重开验证：打到生命耗尽 → 重建 Sim → 能正常布防

func _init() -> void:
	print("\n========== 失败后重新布防 ==========")
	var map := MapData.new()
	var sim := Sim.new(map, 1234)
	sim.lives = 1          # 强制一碰就败
	sim.start_wave()
	var g := 0
	while sim.state == Sim.State.PLAYING and g < 300000:
		sim.step(0.05)
		g += 1
	print("  第一局：state=%d（3=失败）命=%d 击杀=%d" % [sim.state, sim.lives, sim.kills])
	var lost: bool = sim.state == Sim.State.DEFEAT
	print("  [%s] 一局能打到失败结局" % ("PASS" if lost else "FAIL"))

	# 模拟 Main._new_game()：换新 map + 新 sim
	var sim2 := Sim.new(MapData.new(), 5678)
	var fresh: bool = sim2.lives == Balance.START_LIVES and sim2.gold == Balance.START_GOLD \
		and sim2.towers.is_empty() and sim2.state == Sim.State.PREP
	print("  [%s] 重开后回到初始状态（命 %d / 金 %d / 塔 %d / 预备期）" % [
		"PASS" if fresh else "FAIL", sim2.lives, sim2.gold, sim2.towers.size()])

	var r1: Dictionary = sim2.build_tower(Vector2i(9, 6), "lantern")
	var r2: Dictionary = sim2.build_tower(Vector2i(15, 8), "tea")
	var r3: Dictionary = sim2.build_tower(Vector2i(13, 6), "lacquer")
	var ok: bool = r1["ok"] and r2["ok"] and r3["ok"]
	print("  [%s] 重开后三种摊都能建（花灯/茶摊/漆铺）" % ("PASS" if ok else "FAIL"))

	sim2.start_wave()
	var g2 := 0
	while sim2.state == Sim.State.PLAYING and g2 < 300000:
		sim2.step(0.05)
		g2 += 1
	print("  [%s] 重开局的第 1 波能正常打完（击杀 %d 命 %d）" % [
		"PASS" if sim2.kills > 0 else "FAIL", sim2.kills, sim2.lives])
	quit()
