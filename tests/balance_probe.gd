extends SceneTree
## 平衡探针：用"普通玩家"水平的自动打法跑多局，输出每波数据

func _init() -> void:
	print("=== 平衡探针 ===")
	var seeds := [11, 22, 33, 44, 55]
	var wins := 0
	for sd in seeds:
		var r := run_one(sd)
		if r["win"]:
			wins += 1
	print("\n%d/%d 局通关" % [wins, seeds.size()])
	quit(0)

func run_one(seed_value: int) -> Dictionary:
	var sim := Sim.new(MapData.new(), seed_value)
	var dt := 1.0 / 60.0
	var spots := [
		Vector2i(13, 14), Vector2i(15, 14), Vector2i(13, 11), Vector2i(15, 11),
		Vector2i(12, 14), Vector2i(16, 14), Vector2i(13, 8), Vector2i(15, 8),
		Vector2i(13, 5), Vector2i(15, 5), Vector2i(13, 2), Vector2i(15, 2),
		Vector2i(7, 2), Vector2i(10, 4), Vector2i(19, 2), Vector2i(22, 4),
		Vector2i(4, 5), Vector2i(5, 5), Vector2i(24, 5), Vector2i(25, 5),
	]
	var cycle := ["lantern", "lantern", "tea", "lantern", "lacquer", "lantern"]
	var built := 0
	var guard := 0
	var wave_timer := 0.0
	var log: Array = []
	var last_wave := -1
	print("\n--- seed %d ---" % seed_value)
	while sim.state != Sim.State.VICTORY and sim.state != Sim.State.DEFEAT and guard < 60 * 900:
		guard += 1
		if sim.state == Sim.State.PREP:
			wave_timer += dt
			# 每波前：先尽量补塔，再升级
			for spot in spots:
				var k: String = cycle[built % cycle.size()]
				var c: int = Balance.TOWERS[k]["costs"][0]
				if sim.tower_at(spot) == null and sim.gold >= c:
					if sim.build_tower(spot, k)["ok"]:
						built += 1
			for t in sim.towers:
				var uc: int = sim.upgrade_cost(t)
				if uc > 0 and sim.gold >= uc + 60:
					sim.upgrade_tower(t)
			if wave_timer > 0.8:
				sim.start_wave()
				wave_timer = 0.0
				last_wave = sim.wave_index
		else:
			sim.step(dt)
			if sim.wave_index != last_wave and not sim.wave_running:
				last_wave = sim.wave_index
		# 记录每波结束
		if sim.state == Sim.State.PREP and sim.wave_index != last_wave:
			last_wave = sim.wave_index
	var win: bool = sim.state == Sim.State.VICTORY
	print("  结果：%s  波次 %d/%d  生命 %d  击杀 %d  金币 %d  峰值敌人 %d  用时 %.0fs" % [
		"胜利" if win else "失败", sim.wave_index, Balance.WAVES.size(),
		sim.lives, sim.kills, sim.gold, sim.peak_enemies, sim.time_elapsed])
	for d in sim.decision_log:
		print("  波%d → %s (%s)" % [d["wave"], d["plan"], d.get("reason", "")])
	return {"win": win}
