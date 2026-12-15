extends SceneTree
## 记伤自测：塔的 total_damage 必须是「实际扣掉的血量」，
## 不能把溢出伤害算进去。否则一座塔的累计伤害会超过全场敌人总血量。

func _init() -> void:
	var ok := 0
	var fail := 0

	# --- 1. 单发溢出：怪只剩 5 血，塔打 47 ---
	var sim := Sim.new()
	sim.start_wave()
	# 波浪开始后要推进几步，怪才会真正生成
	var spin := 0
	while sim.enemies.is_empty() and spin < 600:
		spin += 1
		sim.step(1.0 / 60.0)
	# 直接造一个残血怪
	var e: Sim.Enemy = null
	for en in sim.enemies:
		e = en
		break
	if e == null:
		push_error("没有怪")
		quit()
		return
	e.hp = 5.0
	var dealt: float = sim._damage(e, 47.0)
	print("单发溢出：怪剩 5 血、打 47 → 实际扣 %.0f（期望 5）→ %s" % [
		dealt, "PASS" if is_equal_approx(dealt, 5.0) else "FAIL"])
	if is_equal_approx(dealt, 5.0): ok += 1
	else: fail += 1

	# --- 2. 塔累计不能超过全场敌人总血量 ---
	var sim2 := Sim.new()
	sim2.build_tower(Vector2i(9, 7), "lantern")
	sim2.build_tower(Vector2i(12, 7), "lantern")
	var total_hp := 0.0
	var guard := 0
	while sim2.wave_index < 3 and guard < 60000:
		guard += 1
		if sim2.state == Sim.State.PREP:
			sim2.start_wave()
		sim2.step(1.0 / 60.0)
	var tower_sum := 0.0
	for t in sim2.towers:
		tower_sum += t.total_damage
	# 全场出现过的敌人总血量 = 各波数量 × 该波血量
	var spawned_hp := 0.0
	for w in range(mini(sim2.wave_index + 1, Balance.WAVES.size())):
		var cfg: Dictionary = Balance.WAVES[w]
		spawned_hp += float(cfg["count"]) * float(Balance.ENEMIES["mist"]["hp"]) * float(cfg["hp"])
	var over := tower_sum > spawned_hp * 1.02
	print("三波累计：塔总伤害 %.0f / 出场总血量约 %.0f → %s" % [
		tower_sum, spawned_hp, "FAIL（溢出被算进去了）" if over else "PASS"])
	if over: fail += 1
	else: ok += 1

	print("\n记伤自测 %d 项通过，%d 项失败 → %s" % [ok, fail, "全部通过 ✓" if fail == 0 else "有问题"])
	quit()
