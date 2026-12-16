extends SceneTree
## 峰值压测：真实渲染 1920×1080，一次性铺大量敌人并持续补充，
## 统计平均帧率、最低采样帧率与峰值同屏敌人数 + 子弹数。
## 用途：交付说明里「峰值：同屏 __ 个敌人 + __ 发子弹，当时 __ FPS」这一行必须实测。

const TARGET_ENEMIES := 600
const SECONDS := 25.0
const MAX_TOWERS := 24

func _init() -> void:
	await process_frame
	var main_script: Script = load("res://scripts/Main.gd")
	var root: Node = main_script.new()
	get_root().add_child(root)
	await process_frame
	await create_timer(0.8).timeout
	root.ui.hide_menu()
	root.ui.hide_opening()
	await create_timer(0.8).timeout

	# 24 座满级塔（够密，才能同时打出足够的子弹）
	root.sim.gold = 999999
	var kinds := ["lantern", "tea", "lacquer"]
	var built := 0
	var idx := 0
	for y in [5, 6, 7, 8, 9, 10]:
		for x in [5, 8, 11, 14, 17]:
			if built >= MAX_TOWERS:
				break
			var c := Vector2i(x, y)
			if not root.map.is_buildable(c):
				continue
			var k: String = kinds[idx % 3]
			idx += 1
			if not bool(root.sim.build_tower(c, k).get("ok", false)):
				continue
			var t = root.sim.tower_at(c)
			if t != null:
				root.sim.gold += 99999
				root.sim.upgrade_tower(t)
				root.sim.gold += 99999
				root.sim.upgrade_tower(t)
			built += 1
	print("[压测] 满级塔 %d 座" % built)

	# 一次性铺满敌人
	root.sim.start_wave()
	var enemy_kinds := ["mist", "fast_mist", "thick_mist"]
	var peak_enemies := 0
	var peak_bullets := 0
	var peak_combo := 0
	var frames := 0
	var fps_sum := 0.0
	var fps_min := 9999.0
	var fps_all: Array = []
	var elapsed := 0.0
	var t_fps := 0.0
	var t_last := Time.get_ticks_msec() / 1000.0
	while elapsed < SECONDS:
		# 维持接近目标数量
		while root.sim.enemies.size() < TARGET_ENEMIES:
			var k: String = enemy_kinds[randi() % 3]
			var gs: Array = ["left", "main", "right"]
			var g: String = gs[randi() % 3]
			root.sim._spawn_enemy(k, g)
			# 把刚生成的敌人挪到塔区附近，否则它们还在门口排队，
			# 塔打不到，子弹数会低得没有参考价值
			if not root.sim.enemies.is_empty():
				var e = root.sim.enemies.back()
				var px: int = 6 + (randi() % 17)
				var py: int = 4 + (randi() % 9)
				e.pos = root.map.cell_to_world(Vector2i(px, py))
		root.sim.step(1.0 / 60.0)
		await process_frame
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_msec() / 1000.0
		var dt := now - t_last
		t_last = now
		elapsed += dt
		if dt > 0.0001:
			var fps := 1.0 / dt
			frames += 1
			fps_sum += fps
			fps_min = minf(fps_min, fps)
			fps_all.append(fps)
		var ne: int = root.sim.enemies.size()
		var nb: int = root.sim.bullets.size()
		peak_enemies = maxi(peak_enemies, ne)
		peak_bullets = maxi(peak_bullets, nb)
		peak_combo = maxi(peak_combo, ne + nb)

	var avg := fps_sum / maxf(1.0, float(frames))
	print("[压测] 时长 %.1f 秒 / 采样 %d 帧" % [elapsed, frames])
	print("[压测] 平均 %.1f FPS / 最低采样 %.1f FPS" % [avg, fps_min])
	# P1 = 最慢的 1% 帧，比单次最低值更能代表「持续卡不卡」
	fps_all.sort()
	var p1_idx: int = int(float(fps_all.size()) * 0.01)
	var p1: float = float(fps_all[clampi(p1_idx, 0, fps_all.size() - 1)])
	print("[压测] 峰值同屏：敌人 %d + 子弹 %d" % [peak_enemies, peak_bullets])
	print("[压测] P1（最慢 1%% 帧）%.1f FPS" % p1)
	print("峰值：同屏 %d 个敌人 + %d 发子弹，当时 %.1f FPS（平均 %.1f，P1 %.1f）" % [
		peak_enemies, peak_bullets, fps_min, avg, p1])
	print("怎么压测的：%d 座满级塔 + 持续维持 %d 敌同屏 %.0f 秒，1920×1080 真实渲染，程序逐帧统计" % [
		built, TARGET_ENEMIES, SECONDS])
	quit()
