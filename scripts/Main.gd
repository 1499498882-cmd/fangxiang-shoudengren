extends Node2D
## 主控：组装模拟层与视图、处理键鼠输入、刷新界面

var map: MapData
var sim: Sim
var map_view: MapView
var entity_view: EntityView
var ui: UIRoot

var speed: int = 1
var paused: bool = false
var real_time: float = 0.0
var fps_smooth: float = 60.0
var hover_cell: Vector2i = Vector2i(-99, -99)
## 上次路线预览选中的入口，自测时用来对齐比较
var route_preview_gate := ""
## 上次预览的落点和塔种，点提示条切换入口时用它们重算
var route_last_cell := Vector2i(-99, -99)
var route_last_kind := ""
## 预览缓存键：目标格 + 塔种 + 指定入口 + 当前布防都不会变时不再重算
var _preview_key := ""
var hover_active: bool = false
var selected_cell: Vector2i = Vector2i(-99, -99)
var selected_tower = null
var result_shown: bool = false
var font: Font
var sfx: Sfx

const SFX_DB := {"shot": -15.0, "hit": -17.0, "boom": -11.0, "pop": -15.0, "leak": -7.0}
const SFX_GAP := {"shot": 0.10, "hit": 0.08, "boom": 0.12, "pop": 0.09, "leak": 0.18}

func _ready() -> void:
	DisplayServer.window_set_title("坊巷守灯人 · 阿婆鱼丸摊")
	font = load("res://assets/fonts/LXGWWenKai-Regular.ttf")

	map_view = MapView.new()
	add_child(map_view)
	entity_view = EntityView.new()
	add_child(entity_view)
	sfx = Sfx.new()
	add_child(sfx)
	ui = UIRoot.new()
	add_child(ui)
	ui.setup(self)
	ui.build_requested.connect(_on_build_requested)
	ui.upgrade_requested.connect(_on_upgrade)
	ui.sell_requested.connect(_on_sell)
	ui.next_wave_requested.connect(_on_next_wave)
	ui.restart_requested.connect(_new_game)
	ui.speed_toggle_requested.connect(_toggle_speed)
	ui.pause_requested.connect(_on_pause_requested)
	ui.resume_requested.connect(_on_resume_requested)
	ui.route_tip_clicked.connect(_cycle_route_gate)
	ui.music_volume_changed.connect(_on_music_volume)
	ui.sfx_volume_changed.connect(_on_sfx_volume)
	ui.speed_selected.connect(_on_speed_selected)
	ui.quit_requested.connect(_on_quit_requested)
	ui.enter_battle_requested.connect(_on_enter_battle)
	ui.home_requested.connect(_on_home)
	ui.replay_requested.connect(_on_replay)
	ui.retry_requested.connect(_on_replay)
	ui.back_home_requested.connect(_on_back_home)
	ui.resolution_selected.connect(_on_resolution_selected)
	ui.window_mode_selected.connect(_on_window_mode_selected)

	_new_game()
	if not ("--shot" in OS.get_cmdline_user_args()):
		_load_settings()
		_apply_window_mode()
	print("[DISPLAY] screen=", DisplayServer.screen_get_size(), " window=", DisplayServer.window_get_size())
	sfx.set_music_volume(ui._music_value)
	sfx.set_sfx_volume(ui._sfx_value)

	if "--shot" in OS.get_cmdline_user_args():
		_shot_mode()
	if "--stress" in OS.get_cmdline_user_args():
		_stress_mode()
	if "--perf" in OS.get_cmdline_user_args():
		_perf_mode()
	if "--uicheck" in OS.get_cmdline_user_args():
		_uicheck_mode()
	if "--bgmcheck" in OS.get_cmdline_user_args():
		_bgmcheck_mode()
	if "--routecheck" in OS.get_cmdline_user_args():
		_routecheck_mode()
	if "--step01shot" in OS.get_cmdline_user_args():
		_step01shot_mode()
	if "--step04shot" in OS.get_cmdline_user_args():
		_step04shot_mode()
	if "--demo-a" in OS.get_cmdline_user_args():
		_setup_demo(0)
	elif "--demo-b" in OS.get_cmdline_user_args():
		_setup_demo(1)

## 演示：同一波（第 6 波）两套布防，展示 AI 因布防改变进攻方案
func _setup_demo(which: int) -> void:
	var spots: Array
	if which == 0:
		spots = [
			Vector2i(13, 2), Vector2i(15, 2), Vector2i(13, 5), Vector2i(15, 5),
			Vector2i(13, 8), Vector2i(15, 8), Vector2i(13, 11), Vector2i(15, 11),
		]
	else:
		spots = [
			Vector2i(4, 4), Vector2i(5, 4), Vector2i(24, 4), Vector2i(25, 4),
			Vector2i(7, 2), Vector2i(22, 2), Vector2i(12, 14), Vector2i(16, 14),
		]
	sim.gold = 99999
	var kinds := ["lantern", "tea", "lacquer"]
	var i := 0
	for s in spots:
		var r: Dictionary = sim.build_tower(s, kinds[i % 3])
		if r["ok"]:
			sim.upgrade_tower(r["tower"])
		i += 1
	sim.gold = 400
	sim.wave_index = 5
	sim.start_wave()
	ui.show_toast("演示 %s · 同一波第 6 波 · AI 选择：%s" % ["A" if which == 0 else "B", sim.last_plan_text])

# 压测：满屏塔 + 大量馋鬼，统计真实渲染 FPS
func _stress_mode() -> void:
	var spots := [
		Vector2i(13, 2), Vector2i(15, 2), Vector2i(13, 5), Vector2i(15, 5),
		Vector2i(13, 8), Vector2i(15, 8), Vector2i(13, 12), Vector2i(15, 12),
		Vector2i(4, 3), Vector2i(5, 3), Vector2i(24, 3), Vector2i(25, 3),
		Vector2i(4, 9), Vector2i(5, 9), Vector2i(24, 9), Vector2i(25, 9),
		Vector2i(7, 2), Vector2i(10, 2), Vector2i(19, 2), Vector2i(22, 2),
		Vector2i(7, 8), Vector2i(10, 8), Vector2i(19, 8), Vector2i(22, 8),
	]
	sim.gold = 999999
	var kinds := ["lantern", "tea", "lacquer"]
	var bi := 0
	for s in spots:
		var r: Dictionary = sim.build_tower(s, kinds[bi % 3])
		bi += 1
		if r["ok"]:
			var t = r["tower"]
			sim.upgrade_tower(t)
			sim.upgrade_tower(t)
	sim.lives = 9999999
	sim.state = Sim.State.PLAYING
	sim.wave_running = true
	var paths: Array = []
	for g in ["main", "left", "right"]:
		paths.append(sim.map.find_path(Balance.GATES[g], Balance.GOAL_CELL))
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var target := 600
	# 分批注入，避免单帧一次性生成造成尖峰（更贴近真实波次的渐进出怪）
	while sim.enemies.size() < target:
		_spawn_stress_batch(sim, paths, rng, 30)
		await get_tree().process_frame

	var t0 := Time.get_ticks_msec()
	var frames := 0
	var min_fps := 9999.0
	var fps_sum := 0.0
	var samples := 0
	var last_sample := t0
	while Time.get_ticks_msec() - t0 < 25000:
		await get_tree().process_frame
		frames += 1
		var now := Time.get_ticks_msec()
		if now - last_sample >= 500:
			last_sample = now
			var f := Engine.get_frames_per_second()
			min_fps = minf(min_fps, f)
			fps_sum += f
			samples += 1
		# 补充被清掉的敌人，维持压力（同样限速，避免单帧尖峰）
		if sim.enemies.size() < target:
			_spawn_stress_batch(sim, paths, rng, 20)
	var elapsed := float(Time.get_ticks_msec() - t0) / 1000.0
	var avg_fps := float(frames) / elapsed
	var dir := ProjectSettings.globalize_path("res://tests")
	DirAccess.make_dir_recursive_absolute(dir)
	var txt := "压测条件：1920×1080 全屏画布，%d 座满级塔，维持 %d 个同屏馋鬼，持续 %.0f 秒\n" % [spots.size(), target, elapsed]
	txt += "平均 FPS：%.1f\n最低采样 FPS：%.1f\n" % [avg_fps, min_fps]
	txt += "峰值：同屏 %d 个敌人 + %d 发子弹\n" % [sim.peak_enemies, sim.peak_bullets]
	txt += "帧数：%d，用时 %.2f 秒\n" % [frames, elapsed]
	var f2 := FileAccess.open("res://tests/stress_log.txt", FileAccess.WRITE)
	if f2:
		f2.store_string(txt)
		f2.close()
	print("[STRESS]\n" + txt)
	ui.show_toast("压测完成，见 tests/stress_log.txt")
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()

func _spawn_stress_batch(sim_ref: Sim, paths: Array, rng: RandomNumberGenerator, count: int) -> void:
	for i in count:
		if sim_ref.enemies.size() >= 600:
			return
		var gi: int = sim_ref.enemies.size() % 3
		sim_ref._spawn_enemy(["mist", "fast_mist", "thick_mist"][gi], ["main", "left", "right"][gi])
		var e = sim_ref.enemies[sim_ref.enemies.size() - 1]
		var path: Array = paths[gi]
		var idx: int = rng.randi_range(0, maxi(1, path.size() - 4))
		e.pos = sim_ref.map.cell_to_world(path[idx])
		e.cell = path[idx]
		e.path = sim_ref.map.find_path(path[idx], Balance.GOAL_CELL)
		e.path_idx = 0

# 调试用：自动布防、开波、截图，便于检查画面
func _uicheck_mode() -> void:
	## 自动跑 3 次「主菜单 → 开始 → 剧情 → 进巷布防 → 建塔」，验证第二步之后仍然能建造
	await get_tree().create_timer(0.4).timeout
	var all_ok := true
	for round in 3:
		ui.show_menu()
		await get_tree().create_timer(0.15).timeout
		ui._on_menu_start()
		await get_tree().create_timer(0.85).timeout
		var opening_shown: bool = ui.opening_layer.visible and ui.opening_layer.modulate.a > 0.9
		# 开场期间按键必须被吃掉：金币、波次都不能变
		var gold_before: int = sim.gold
		var wave_before: int = sim.wave_index
		_handle_key(_fake_key(KEY_SPACE))
		_handle_key(_fake_key(KEY_1))
		_handle_key(_fake_key(KEY_U))
		var keys_ignored: bool = sim.gold == gold_before and sim.wave_index == wave_before \
			and sim.state == Sim.State.PREP and sim.spawn_queue.is_empty()
		_on_enter_battle()
		await get_tree().create_timer(0.6).timeout
		var opening_gone: bool = (not ui.opening_layer.visible) and ui.opening_layer.modulate.a < 0.1
		# 进布防后必须能正常建塔（这就是"点不动"的直接回归断言）
		var built: bool = sim.build_tower(Vector2i(10, 7), "lantern")["ok"]
		# 弹建造菜单并截图，记录第一次 / 第三次进入时点石砖的真实画面
		if round == 0 or round == 2:
			ui.show_build_menu(Vector2i(11, 7), map.cell_to_world(Vector2i(11, 7)), sim.gold)
			await RenderingServer.frame_post_draw
			var shot_dir := ProjectSettings.globalize_path("res://shots")
			DirAccess.make_dir_recursive_absolute(shot_dir)
			var shot := get_viewport().get_texture().get_image()
			shot.save_png(shot_dir + "/uicheck_round%d_build.png" % (round + 1))
			print("[UICHECK] 截图 shots/uicheck_round%d_build.png" % (round + 1))
			ui.hide_build_menu()
		var gold_ok: bool = sim.gold == Balance.START_GOLD - 55
		# 暂停期间按键同样必须无效
		_on_pause_requested()
		await get_tree().create_timer(0.12).timeout
		var g_pause: int = sim.gold
		var w_pause: int = sim.wave_index
		var t_pause: int = sim.towers.size()
		_handle_key(_fake_key(KEY_SPACE))
		_handle_key(_fake_key(KEY_2))
		_handle_key(_fake_key(KEY_U))
		_handle_key(_fake_key(KEY_X))
		var pause_ok: bool = paused and sim.gold == g_pause and sim.wave_index == w_pause 			and sim.towers.size() == t_pause
		_on_resume_requested()
		await get_tree().create_timer(0.1).timeout
		var ok: bool = opening_shown and opening_gone and built and keys_ignored and gold_ok and pause_ok
		if not ok:
			all_ok = false
		print("[UICHECK] 第%d次 开场可见=%s 收起干净=%s 开场按键无效=%s 暂停按键无效=%s 可建造=%s 金币=%d" % [
			round + 1, str(opening_shown), str(opening_gone), str(keys_ignored),
			str(pause_ok), str(built), sim.gold])
		_new_game()
		await get_tree().create_timer(0.25).timeout
	# 结局场景：胜利回主页 / 失败重玩 / 暂停中重新开始
	var stats := {"time": 12.0, "lives": 5, "kills": 9, "built": 3}
	var scene_ok := true
	# 1) 胜利 → 回主页
	sim.state = Sim.State.VICTORY
	ui.show_victory(stats)
	await get_tree().create_timer(0.35).timeout
	_on_home()
	await get_tree().create_timer(0.35).timeout
	var s1: bool = ui.menu_root.visible and sim.lives == Balance.START_LIVES 		and not ui.victory_layer.visible and not ui.opening_layer.visible
	# 2) 失败 → 直接重玩
	sim.state = Sim.State.DEFEAT
	ui.show_defeat(stats)
	await get_tree().create_timer(0.35).timeout
	_on_replay()
	await get_tree().create_timer(0.35).timeout
	var s2: bool = sim.lives == Balance.START_LIVES and not ui.menu_root.visible 		and not ui.defeat_layer.visible
	# 3) 暂停中重新开始
	_on_pause_requested()
	await get_tree().create_timer(0.2).timeout
	_new_game()
	await get_tree().create_timer(0.2).timeout
	var s3: bool = (not paused) and sim.lives == Balance.START_LIVES 		and not ui.pause_root.visible
	scene_ok = s1 and s2 and s3
	print("[UICHECK] 胜利回主页=%s 失败重玩=%s 暂停重开=%s" % [str(s1), str(s2), str(s3)])
	if not scene_ok:
		all_ok = false
	print("[UICHECK] 三次循环 %s" % ("全部通过 ✓" if all_ok else "存在失败 ✗"))
	get_tree().quit()

func _fake_key(code: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	e.echo = false
	return e

func _routecheck_mode() -> void:
	## 第三步交付：同一格「建造前 / 预览中 / 建造后」三张图 + 路径长度记录
	ui.hide_menu()
	await get_tree().create_timer(0.4).timeout
	sim.gold = 2000
	# 先摆两座陪衬塔，让预览有实际改道效果
	sim.build_tower(Vector2i(9, 7), "lantern")
	sim.build_tower(Vector2i(9, 8), "lantern")
	var cell := Vector2i(16, 7)
	var shot_dir := ProjectSettings.globalize_path("res://shots")
	DirAccess.make_dir_recursive_absolute(shot_dir)

	# 1) 建造前：选中空格，显示建造菜单
	selected_cell = cell
	ui.show_build_menu(cell, map.cell_to_world(cell), sim.gold)
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shot_dir + "/step03_before.png")
	print("[ROUTE] 建造前 %s" % str(cell))

	# 2) 预览中：指向花灯摊，显示路线变化
	preview_range_for("lantern")
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	img = get_viewport().get_texture().get_image()
	img.save_png(shot_dir + "/step03_preview.png")
	var old_len: int = map_view.route_old.size()
	var new_len: int = map_view.route_new.size()
	print("[ROUTE] 预览：当前 %d 格 → 建造后 %d 格，封路=%s" % [
		old_len, new_len, str(map_view.route_blocked)])

	# 3) 建造后
	clear_preview_range()
	ui.hide_build_menu()
	sim.build_tower(cell, "lantern")
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	img = get_viewport().get_texture().get_image()
	img.save_png(shot_dir + "/step03_after.png")
	sim.router.invalidate_all()
	var cmp_gate: String = route_preview_gate if route_preview_gate != "" else "main"
	var after_path: Array = sim.router.path_for("mist", Balance.GATES[cmp_gate], cmp_gate).get("path", [])
	var after_len: int = after_path.size()
	print("[ROUTE] 建造后 %s 实走 %d 格（预览预测 %d 格）→ %s" % [
		cmp_gate, after_len, new_len, "一致" if after_len == new_len else "不一致"])
	print("[ROUTE] 三张图已保存 step03_before / preview / after")
	get_tree().quit()

func _step04shot_mode() -> void:
	## 第四步交付截图：备战总览 / 悬停入口 / 本路为零 / 战斗 / 答辩得分条
	var shot_dir := ProjectSettings.globalize_path("res://shots")
	DirAccess.make_dir_recursive_absolute(shot_dir)
	ui.hide_menu()
	await get_tree().create_timer(0.6).timeout
	ui.hide_opening()
	await get_tree().create_timer(0.6).timeout
	# 摆 9 座一级摊，和 step04_ab 的 B 组同位置（下巷 0 只，用来截「本路为零」）
	var layout := [
		Vector2i(5, 5), Vector2i(7, 5), Vector2i(9, 5),
		Vector2i(6, 11), Vector2i(7, 11), Vector2i(9, 11),
		Vector2i(11, 5), Vector2i(13, 12), Vector2i(21, 7),
	]
	var kinds := ["lantern", "tea", "lacquer"]
	sim.gold = 1000
	for i in layout.size():
		sim.build_tower(layout[i], kinds[i % 3])
	# 跳到第 6 波并重新决策
	sim.wave_index = 5
	sim.last_plan_id = "thick_front"
	sim.next_plan_id = StrategyAI.pick_plan(sim, 5)
	sim._prepare_next_wave()
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_dir + "/step04_prep.png")
	print("[STEP04] 备战总览（第 6 波，%d 只）" % sim.pending_queue.size())

	# 悬停入口：把鼠标位置伪装成停在上巷传送门上
	map_view.preview_pos = map.cell_to_world(Balance.GATES["left"]) + Vector2(0, 14)
	if ui.intel != null:
		ui.intel.present("left", false, false)
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_dir + "/step04_hover.png")
	print("[STEP04] 悬停上巷")
	if ui.intel != null:
		ui.intel.present("", false, false)

	# 答辩得分条
	if ui.intel != null:
		ui.intel.show_scores = true
	ui.lbl_fps.visible = false
	if ui.lbl_enemies != null:
		ui.lbl_enemies.visible = false
	if ui.lbl_bullets != null:
		ui.lbl_bullets.visible = false
	await get_tree().create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_dir + "/step04_scores.png")
	print("[STEP04] 答辩得分条（候选 %d 个）" % (ui.intel.score_rows.size() if ui.intel != null else 0))
	if ui.intel != null:
		ui.intel.show_scores = false
	ui.lbl_fps.visible = true
	if ui.lbl_enemies != null:
		ui.lbl_enemies.visible = true
	if ui.lbl_bullets != null:
		ui.lbl_bullets.visible = true

	# 战斗中：左侧标牌应收起
	sim.start_wave()
	await get_tree().create_timer(2.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_dir + "/step04_live.png")
	print("[STEP04] 战斗中（标牌应已收起）")
	print("[STEP04] 四张图已保存 step04_prep / hover / scores / live")
	get_tree().quit()

func _step01shot_mode() -> void:
	## 第一步交付：同一块石砖在第 1 次和第 3 次进入时的建造菜单
	var shot_dir := ProjectSettings.globalize_path("res://shots")
	DirAccess.make_dir_recursive_absolute(shot_dir)
	var cell := Vector2i(10, 7)
	# 第 1 次：当前就在战斗里
	ui.hide_menu()
	await get_tree().create_timer(0.7).timeout
	ui.hide_opening()
	await get_tree().create_timer(0.6).timeout
	await _step01_take(cell, shot_dir, 1)
	# 第 2、3 次：回主页再开始
	for round in [2, 3]:
		_on_home()
		await get_tree().create_timer(1.0).timeout
		ui._on_menu_start()   # 点「开始游戏」：隐藏菜单 + 显示开场
		await get_tree().create_timer(0.8).timeout
		_on_enter_battle()    # 点「进巷布防」
		await get_tree().create_timer(0.8).timeout
		ui.hide_opening()
		await get_tree().create_timer(0.6).timeout
		if round == 3:
			await _step01_take(cell, shot_dir, 3)
	print("[STEP01] 已保存 step01_enter1.png / step01_enter3.png")
	get_tree().quit()

func _step01_take(cell: Vector2i, shot_dir: String, round: int) -> void:
	selected_cell = cell
	ui.show_build_menu(cell, map.cell_to_world(cell), sim.gold)
	await get_tree().create_timer(0.45).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shot_dir + "/step01_enter%d.png" % round)
	print("[STEP01] 第 %d 次进入：菜单可见=%s 金=%d 命=%d 波=%d 主菜单=%s 开场=%s" % [
		round, str(ui.build_menu != null and ui.build_menu.visible),
		sim.gold, sim.lives, sim.wave_index,
		str(ui.menu_root.visible), str(ui.opening_layer.visible)])
	ui.hide_build_menu()

func _bgmcheck_mode() -> void:
	## 验证双曲播放器：时长、交叉淡化方向、结算回前曲
	await get_tree().create_timer(0.6).timeout
	var wm = sfx._music
	var e_len: float = wm.early.stream.get_length()
	var l_len: float = wm.late.stream.get_length()
	print("[BGM] 前段《巷口晚风》%.2f 秒（期望 100）" % e_len)
	print("[BGM] 后段《追着香气跑》%.2f 秒（期望 96）" % l_len)
	print("[BGM] 初始状态：early.playing=%s late.playing=%s mix=%.2f" % [
		str(wm.early.playing), str(wm.late.playing), wm.mix])
	var ok_len: bool = absf(e_len - 100.0) < 0.6 and absf(l_len - 96.0) < 0.6
	# 切到后段
	sfx.set_late_music(true)
	await get_tree().create_timer(1.7).timeout
	var to_late: bool = wm.mix > 0.99 and wm.late.playing and not wm.early.playing
	print("[BGM] 切后段后：mix=%.2f early.playing=%s late.playing=%s → %s" % [
		wm.mix, str(wm.early.playing), str(wm.late.playing), "PASS" if to_late else "FAIL"])
	# 切回前段
	sfx.set_late_music(false)
	await get_tree().create_timer(1.7).timeout
	var to_early: bool = wm.mix < 0.01 and wm.early.playing and not wm.late.playing
	print("[BGM] 切回前段：mix=%.2f early.playing=%s late.playing=%s → %s" % [
		wm.mix, str(wm.early.playing), str(wm.late.playing), "PASS" if to_early else "FAIL"])
	# 音量不影响切换
	sfx.set_music_volume(0.3)
	await get_tree().create_timer(0.1).timeout
	var vol_ok: bool = absf(wm._gain - 0.3) < 0.01
	print("[BGM] 音量传入增益 %.2f → %s" % [wm._gain, "PASS" if vol_ok else "FAIL"])
	sfx.set_music_volume(0.8)
	print("[BGM] 时长=%s 换后=%s 换回=%s 音量=%s" % [
		str(ok_len), str(to_late), str(to_early), str(vol_ok)])

	# 关键：换曲过程中两首同时播放多久？必须只覆盖 1.5 秒淡化
	sfx.set_late_music(true)
	var both := 0.0
	var samples := 0
	var t := 0.0
	while t < 4.0:
		await get_tree().create_timer(0.1).timeout
		t += 0.1
		samples += 1
		if wm.early.playing and wm.late.playing:
			both += 0.1
	print("[BGM] 切换过程中两首同时播放 %.1f 秒（期望 ≤ 1.6，淡化时长 1.5）" % both)
	print("[BGM] 4 秒后状态：early.playing=%s late.playing=%s mix=%.2f" % [
		str(wm.early.playing), str(wm.late.playing), wm.mix])
	print("[BGM] 重叠检查 → %s" % ("PASS" if both <= 1.6 else "FAIL 两首同时响太久"))
	# 还原到前段
	sfx.set_late_music(false)
	await get_tree().create_timer(1.7).timeout
	print("[BGM] 还原后：early.playing=%s late.playing=%s mix=%.2f" % [
		str(wm.early.playing), str(wm.late.playing), wm.mix])

	# 模拟「每帧调用」：2 秒内 120 次 set_late(true)，只应起播 1 次
	var pc0: int = wm.play_count
	for i in 120:
		sfx.set_late_music(true)
	await get_tree().create_timer(0.2).timeout
	var started: int = wm.play_count - pc0
	print("[BGM] 连续 120 次 set_late(true) → 新起播 %d 次（期望 1）" % started)
	await get_tree().create_timer(1.7).timeout
	print("[BGM] 之后：early.playing=%s late.playing=%s → %s" % [
		str(wm.early.playing), str(wm.late.playing),
		"PASS" if (wm.late.playing and not wm.early.playing) else "FAIL"])
	get_tree().quit()

func _perf_mode() -> void:
	## 离屏压测：建满塔 + 多座茶摊，跑第 8 波（70 只），每 3 秒采一次 FPS
	ui.hide_menu()
	await get_tree().create_timer(0.4).timeout
	var specs := [
		[Vector2i(6, 6), "lantern"], [Vector2i(8, 8), "lantern"], [Vector2i(10, 6), "lantern"],
		[Vector2i(12, 8), "lantern"], [Vector2i(14, 7), "lantern"], [Vector2i(16, 6), "lantern"],
		[Vector2i(18, 8), "lantern"], [Vector2i(20, 6), "lantern"], [Vector2i(22, 8), "lantern"],
		[Vector2i(24, 6), "lantern"], [Vector2i(26, 8), "lantern"],
		[Vector2i(9, 7), "tea"], [Vector2i(13, 7), "tea"], [Vector2i(17, 7), "tea"],
		[Vector2i(21, 7), "tea"],
	]
	sim.gold = 99999
	for spec in specs:
		sim.build_tower(spec[0], spec[1])
	for t in sim.towers:
		sim.upgrade_tower(t)
		sim.upgrade_tower(t)
	sim.gold = 500
	print("[PERF] 塔 %d 座（含 %d 座茶摊）" % [
		sim.towers.size(), sim.towers.filter(func(t): return t.kind == "tea").size()])
	sim.wave_index = 7
	sim.state = Sim.State.PREP
	sim.spawn_queue.clear()
	sim.pending_queue.clear()
	sim.start_wave()
	paused = false
	var slowest := 999.0
	for round in 14:
		await get_tree().create_timer(3.0).timeout
		slowest = minf(slowest, fps_smooth)
		var slowed := 0
		for e in sim.enemies:
			if e.alive and e.slow_factor < 0.999:
				slowed += 1
		print("[PERF] t=%.0fs 敌人=%d(减速 %d) 子弹=%d FX=%d FPS=%.1f" % [
			sim.wave_clock, sim.enemies.size(), slowed, sim.bullets.size(),
			sim.effects.size(), fps_smooth])
	print("[PERF] 最低 FPS = %.1f" % slowest)
	get_tree().quit()

func _shot_mode() -> void:
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var dir0 := ProjectSettings.globalize_path("res://shots")
	DirAccess.make_dir_recursive_absolute(dir0)
	# 主菜单
	var img0 := get_viewport().get_texture().get_image()
	img0.save_png(dir0 + "/shot_mainmenu.png")
	print("[SHOT] saved ", dir0 + "/shot_mainmenu.png")
	# 图鉴页（游戏玩法）
	ui.open_guide()
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	img0 = get_viewport().get_texture().get_image()
	img0.save_png(dir0 + "/shot_guide.png")
	print("[SHOT] saved ", dir0 + "/shot_guide.png")
	# 另外两页标签的真实运行截图
	for ti in [1, 2]:
		ui._set_guide_tab(ti)
		await get_tree().create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		var timg := get_viewport().get_texture().get_image()
		timg.save_png(dir0 + "/shot_guide_tab%d.png" % ti)
		print("[SHOT] saved ", dir0 + "/shot_guide_tab%d.png" % ti)
	ui.close_guide()
	ui.open_controls()
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	img0 = get_viewport().get_texture().get_image()
	img0.save_png(dir0 + "/shot_controls.png")
	print("[SHOT] saved ", dir0 + "/shot_controls.png")
	ui.close_controls()
	# 开场画面（等淡入完成再截）
	ui.show_opening()
	await get_tree().create_timer(0.95).timeout
	await RenderingServer.frame_post_draw
	img0 = get_viewport().get_texture().get_image()
	img0.save_png(dir0 + "/shot_opening.png")
	print("[SHOT] saved ", dir0 + "/shot_opening.png")
	ui.hide_opening()
	# 胜利画面
	ui.show_victory({"time": 186.0, "lives": 12, "kills": 210, "built": 9})
	await get_tree().create_timer(1.15).timeout
	await RenderingServer.frame_post_draw
	img0 = get_viewport().get_texture().get_image()
	img0.save_png(dir0 + "/shot_victory.png")
	print("[SHOT] saved ", dir0 + "/shot_victory.png")
	ui.hide_victory()
	# 失败画面
	ui.show_defeat({"time": 95.0, "lives": 0, "kills": 63, "built": 4})
	await get_tree().create_timer(1.15).timeout
	await RenderingServer.frame_post_draw
	img0 = get_viewport().get_texture().get_image()
	img0.save_png(dir0 + "/shot_defeat.png")
	print("[SHOT] saved ", dir0 + "/shot_defeat.png")
	ui.hide_defeat()
	ui.hide_menu()
	await get_tree().create_timer(0.2).timeout

	var specs := [
		[Vector2i(9, 6), "lantern"], [Vector2i(12, 6), "tea"],
		[Vector2i(13, 6), "lacquer"], [Vector2i(16, 6), "lantern"],
		[Vector2i(20, 6), "lacquer"],
	]
	sim.gold = 2000
	for spec in specs:
		sim.build_tower(spec[0], spec[1])
	sim.gold = 420
	# 准备期截图：三路出怪数量牌
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	img0 = get_viewport().get_texture().get_image()
	img0.save_png(dir0 + "/shot_prep.png")
	print("[SHOT] saved ", dir0 + "/shot_prep.png")
	# 悬停出怪门的跟随光标提示
	var gate_keys := Balance.GATES.keys()
	var gp_main: Vector2 = map.cell_to_world(Balance.GATES[gate_keys[0]]) + Vector2(0, 14)
	map_view.force_tip_gate = gate_keys[0]
	map_view.force_tip_pos = gp_main + Vector2(60.0, 30.0)
	map_view.queue_redraw()
	await get_tree().create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	img0 = get_viewport().get_texture().get_image()
	img0.save_png(dir0 + "/shot_gate_tip.png")
	print("[SHOT] saved ", dir0 + "/shot_gate_tip.png")
	map_view.force_tip_gate = ""
	sim.start_wave()
	# 等到真的有怪踩进茶圈被减速的那一刻，才能截到浅蓝标记和减速效果
	var waited := 0.0
	while waited < 30.0:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
		var slowed := false
		for e in sim.enemies:
			if e.alive and e.slow_factor < 0.999:
				slowed = true
				break
		if slowed:
			paused = true      # 冻住这一帧，避免截图前那只怪刚好被打死
			break
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var img := get_viewport().get_texture().get_image()
	img.save_png(dir + "/shot_wave.png")
	print("[SHOT] saved ", dir + "/shot_wave.png", " size=", img.get_size())
	paused = false     # 战斗截图拍完，恢复推进

	# 建造菜单
	selected_cell = Vector2i(13, 7)
	ui.show_build_menu(Vector2i(13, 7), map.cell_to_world(Vector2i(13, 7)), sim.gold)
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	img = get_viewport().get_texture().get_image()
	img.save_png(dir + "/shot_menu.png")
	print("[SHOT] saved ", dir + "/shot_menu.png")
	ui.hide_build_menu()

	# 塔面板
	var towers := sim.towers
	if towers.size() > 0:
		selected_tower = towers[0]
		map_view.selected_tower = selected_tower
		entity_view.selected_tower = selected_tower
		map_view.queue_redraw()
		ui.show_tower_panel(selected_tower, selected_tower.pos)
		await get_tree().create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		img = get_viewport().get_texture().get_image()
		img.save_png(dir + "/shot_tower.png")
		print("[SHOT] saved ", dir + "/shot_tower.png")

	# 茶圈特写：选中茶摊，显示实际范围圈
	for t in sim.towers:
		if t.kind == "tea":
			selected_tower = t
			map_view.selected_tower = t
			entity_view.selected_tower = t
			map_view.queue_redraw()
			entity_view.queue_redraw()
			ui.show_tower_panel(t, t.pos)
			await get_tree().create_timer(0.4).timeout
			await RenderingServer.frame_post_draw
			img = get_viewport().get_texture().get_image()
			img.save_png(dir + "/shot_tea_ring.png")
			print("[SHOT] saved ", dir + "/shot_tea_ring.png")
			break

	# 结算面板
	ui.hide_tower_panel()

	# 暂停 / 设置面板
	_on_pause_requested()
	await get_tree().create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	img = get_viewport().get_texture().get_image()
	img.save_png(dir + "/shot_pause.png")
	print("[SHOT] saved ", dir + "/shot_pause.png")

	# 退出确认面板
	ui.open_quit_confirm()
	await get_tree().create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	img = get_viewport().get_texture().get_image()
	img.save_png(dir + "/shot_pause_confirm.png")
	print("[SHOT] saved ", dir + "/shot_pause_confirm.png")
	ui.close_quit_confirm()
	_on_resume_requested()

	sim.state = Sim.State.DEFEAT
	sim.lives = 0
	ui.show_result(false, {"time": 96.5, "lives": 0, "kills": 37, "built": 6})
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	img = get_viewport().get_texture().get_image()
	img.save_png(dir + "/shot_result.png")
	print("[SHOT] saved ", dir + "/shot_result.png")

	get_tree().quit()

func _new_game() -> void:
	sfx.set_late_music(false)   # 重开一律回到前段曲
	map = MapData.new()
	sim = Sim.new(map)
	speed = 1
	paused = false
	real_time = 0.0
	result_shown = false
	selected_tower = null
	if map_view != null:
		map_view.selected_tower = null
	if entity_view != null:
		entity_view.selected_tower = null
	selected_cell = Vector2i(-99, -99)
	map_view.set_process(true)
	entity_view.set_process(true)
	ui.hide_pause()
	ui.hide_victory()
	ui.hide_defeat()
	ui.set_pause_available(true)
	# 收掉可能还挂着的过场层，保证新一局从干净的界面状态开始。
	# 结算页平时是淡出收尾，但"重开"是瞬间动作，不能留下半透明残层。
	ui._force_hide(ui.opening_layer)
	ui._force_hide(ui.victory_layer)
	ui._force_hide(ui.defeat_layer)
	ui.hide_result()
	ui.hide_build_menu()
	ui.hide_tower_panel()
	ui.set_speed_text(speed)
	ui.set_selection_text("")
	map_view.setup(map, sim)
	entity_view.setup(sim, font)
	ui.show_toast("守住阿婆的鱼丸摊 · 点击空地摆摊")

# =========================================================
# 主循环
# =========================================================
func _process(delta: float) -> void:
	fps_smooth = lerpf(fps_smooth, Engine.get_frames_per_second(), 0.12)
	# 暂停：不推进模拟、不累加真实时间，地图/实体视图也停帧（动画全部冻结）
	if paused:
		ui.refresh(sim, fps_smooth)
		return
	# 开场剧情期间也不推进：备战倒计时被跑完的话会自动开波，
	# 玩家还在看剧情，第一波就已经杀过来了。
	if ui.opening_layer != null and ui.opening_layer.visible:
		ui.refresh(sim, fps_smooth)
		return
	if sim.state == Sim.State.PLAYING or sim.state == Sim.State.PREP:
		var step_dt: float = clampf(delta, 0.0005, 0.05)
		for i in speed:
			sim.step(step_dt)
		if sim.state == Sim.State.PLAYING:
			# 第 7 波（索引 6）正式开战后切到后段曲；备战期保持当前曲目
			sfx.set_late_music(sim.wave_index >= 6)
			real_time += delta
		_update_hover()
	elif (sim.state == Sim.State.VICTORY or sim.state == Sim.State.DEFEAT) and not result_shown:
		sfx.set_late_music(false)   # 结算时把鼓声退下，给结尾留空间
		result_shown = true
		_update_hover()
		var stats := {
			"time": real_time,
			"lives": sim.lives,
			"kills": sim.kills,
			"built": sim.built_count,
		}
		if sim.state == Sim.State.VICTORY:
			ui.show_victory(stats)
		else:
			ui.show_defeat(stats)

	ui.refresh(sim, fps_smooth)
	_refresh_selection_text()
	_consume_sfx()

func _consume_sfx() -> void:
	if sim.sfx.is_empty():
		return
	var n: int = mini(sim.sfx.size(), 4)
	for i in n:
		var name: String = sim.sfx[i]
		sfx.play(name, float(SFX_DB.get(name, -12.0)), float(SFX_GAP.get(name, 0.06)))
	sim.sfx.clear()

func _refresh_selection_text() -> void:
	if selected_tower != null and selected_tower in sim.towers:
		var def: Dictionary = Balance.TOWERS[selected_tower.kind]
		ui.set_selection_text("%s Lv.%d · 伤害 %.0f · 射程 %.0f" % [
			def["name"], selected_tower.level,
			Balance.tower_stat(selected_tower.kind, selected_tower.level, "damage"),
			Balance.tower_stat(selected_tower.kind, selected_tower.level, "range")])
	elif ui.build_menu.visible and map.in_bounds(selected_cell):
		ui.set_selection_text("空地 (%d, %d) · 选择要建的塔" % [selected_cell.x, selected_cell.y])
	else:
		ui.set_selection_text("")

# =========================================================
# 输入
# =========================================================
func _unhandled_input(event: InputEvent) -> void:
	if paused:
		# 暂停时只允许 ESC（开关暂停 / 关闭确认框）
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_handle_key(event)
		return
	if event is InputEventMouseMotion:
		_update_hover()
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if ui.is_point_on_ui(get_viewport().get_mouse_position()):
				return
			_handle_left_click(get_global_mouse_position())
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_close_all()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event)

func _handle_key(event: InputEventKey) -> void:
	# ESC 走「最上层优先」的逐级关闭：确认框 → 暂停/设置 → 图鉴/操作 → 主菜单
	if event.keycode == KEY_ESCAPE and ui.handle_escape():
		return
	# 主菜单显示时不吃游戏快捷键（显示模式切换除外）
	if ui.menu_root != null and ui.menu_root.visible and event.keycode != KEY_F11:
		return
	# 开场剧情显示时同样不吃：否则玩家在剧情页按空格/123 会提前开波或摆摊
	if ui.opening_layer != null and ui.opening_layer.visible and event.keycode != KEY_F11:
		return
	# 暂停时只响 ESC / F11
	if paused and event.keycode != KEY_ESCAPE and event.keycode != KEY_F11:
		return
	match event.keycode:
		KEY_ESCAPE:
			if ui.confirm_layer != null and ui.confirm_layer.visible:
				ui.close_quit_confirm()
			elif paused:
				_on_resume_requested()
			else:
				_on_pause_requested()
		KEY_F11:
			_cycle_window_mode()
		KEY_1:
			_quick_build(0)
		KEY_2:
			_quick_build(1)
		KEY_3:
			_quick_build(2)
		KEY_U:
			_on_upgrade()
		KEY_X:
			_on_sell()
		KEY_SPACE:
			_on_next_wave()
		KEY_TAB:
			_toggle_speed()
		KEY_R:
			if sim.state == Sim.State.VICTORY or sim.state == Sim.State.DEFEAT:
				_new_game()

func _toggle_speed() -> void:
	speed = speed % 3 + 1
	ui.set_speed_text(speed)

# =========================================================
# 暂停 / 设置
# =========================================================
func _on_pause_requested() -> void:
	if paused or result_shown:
		return
	if sim.state == Sim.State.VICTORY or sim.state == Sim.State.DEFEAT:
		return
	paused = true
	_close_all()
	ui.show_pause(speed)
	# 停掉视图重绘，地图光晕、传送门、角色动画全部定格
	map_view.set_process(false)
	entity_view.set_process(false)

func _on_resume_requested() -> void:
	paused = false
	ui.hide_pause()
	map_view.set_process(true)
	entity_view.set_process(true)

func _on_music_volume(v: float) -> void:
	sfx.set_music_volume(v)

func _on_sfx_volume(v: float) -> void:
	sfx.set_sfx_volume(v)

func _on_speed_selected(x: int) -> void:
	speed = clampi(x, 1, 3)
	ui.set_speed_text(speed)

func _on_quit_requested() -> void:
	get_tree().quit()

# ---------------- 显示模式：窗口 / 无边框 / 独占全屏 ----------------
const RES_OPTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i.ZERO]

func _target_size() -> Vector2i:
	var opt: Vector2i = RES_OPTIONS[ui.res_index]
	return DisplayServer.screen_get_size() if opt == Vector2i.ZERO else opt

func _apply_window_mode() -> void:
	var sz := _target_size()
	match ui.window_mode_index:
		0:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(sz)
			var sc := DisplayServer.screen_get_size()
			DisplayServer.window_set_position(Vector2i(maxi(0, (sc.x - sz.x) / 2), maxi(0, (sc.y - sz.y) / 2)))
		1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			# 先去掉边框再设尺寸，否则窗口会多出边框宽高导致非整数缩放（文字发糊）
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_position(Vector2i.ZERO)
			DisplayServer.window_set_size(sz)
		2:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
	_save_settings()

func _cycle_window_mode() -> void:
	ui._cycle_window_mode()

func _on_window_mode_selected(_idx: int) -> void:
	_apply_window_mode()

func _on_resolution_selected(_idx: int) -> void:
	# 独占全屏下改分辨率不生效，先退回无边框再应用
	if ui.window_mode_index == 2:
		ui.window_mode_index = 1
		ui._refresh_mode_label()
	_apply_window_mode()
	ui.show_toast("分辨率已切换")

func _load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") == OK:
		ui.window_mode_index = clampi(int(cf.get_value("display", "mode", 1)), 0, 2)
		ui.res_index = clampi(int(cf.get_value("display", "res", 2)), 0, 3)
		ui._refresh_res_label()
		ui._refresh_mode_label()

func _save_settings() -> void:
	var cf := ConfigFile.new()
	cf.set_value("display", "mode", ui.window_mode_index)
	cf.set_value("display", "res", ui.res_index)
	cf.save("user://settings.cfg")

func _on_enter_battle() -> void:
	# 开场结束，进入备战（游戏本来就停在第一波前的准备阶段）
	ui.hide_opening()

func _on_home() -> void:
	ui.hide_victory()
	ui.hide_defeat()
	ui.hide_result()
	_new_game()
	ui.show_menu()

func _on_back_home() -> void:
	# 暂停面板的「返回主界面」：结束本局，回主菜单
	paused = false
	ui.hide_pause()
	_new_game()
	ui.show_menu()

func _on_replay() -> void:
	ui.hide_victory()
	ui.hide_defeat()
	ui.hide_result()
	ui.hide_menu()   # 兜底：万一这局是从主菜单侧回来的，别把菜单留在画面上
	_new_game()

func _update_hover() -> void:
	var vp_mouse := get_viewport().get_mouse_position()
	if ui.is_point_on_ui(vp_mouse):
		ui.set_gate_hint("")
		if map_view.hover_active:
			map_view.hover_active = false
			map_view.queue_redraw()
		return
	var mw := get_global_mouse_position()
	# 传送门 / 建造预览都靠这个位置判定，必须每帧同步
	map_view.preview_pos = mw
	var gkey := map_view.gate_at(mw)
	if gkey != "":
		ui.set_gate_hint(sim.gate_preview_text(gkey))
	else:
		ui.set_gate_hint("")
	var cell := map.world_to_cell(mw)
	hover_active = map.in_bounds(cell)
	hover_cell = cell if hover_active else Vector2i(-99, -99)
	var ok: bool = hover_active and map.is_buildable(cell) and sim.tower_at(cell) == null
	if map_view.hover_active != hover_active or map_view.hover_cell != hover_cell or map_view.hover_ok != ok:
		map_view.hover_active = hover_active
		map_view.hover_cell = hover_cell
		map_view.hover_ok = ok
		map_view.queue_redraw()

func _handle_left_click(wp: Vector2) -> void:
	# 点传送门 = 立即开下一波
	var gkey := map_view.gate_at(wp)
	if gkey != "" and sim.state == Sim.State.PREP:
		ui.set_gate_hint("")
		_on_next_wave()
		return
	var cell := map.world_to_cell(wp)
	if not map.in_bounds(cell):
		_close_all()
		return
	var t = sim.tower_at(cell)
	if t != null:
		sfx.play("select", -12.0)
		ui.hide_build_menu()
		selected_tower = t
		selected_cell = cell
		map_view.selected_tower = t
		entity_view.selected_tower = t
		map_view.queue_redraw()
		ui.show_tower_panel(t, map.cell_to_world(cell))
		return
	if map.is_buildable(cell):
		ui.hide_tower_panel()
		selected_tower = null
		selected_cell = cell
		map_view.selected_tower = null
		entity_view.selected_tower = null
		map_view.queue_redraw()
		ui.show_build_menu(cell, map.cell_to_world(cell), sim.gold)
		return
	_close_all()

func _close_all() -> void:
	ui.hide_build_menu()
	ui.hide_tower_panel()
	selected_tower = null
	selected_cell = Vector2i(-99, -99)
	map_view.selected_tower = null
	entity_view.selected_tower = null
	map_view.preview_range = 0.0
	map_view.queue_redraw()

# =========================================================
# 建造 / 升级 / 卖出
# =========================================================
func _quick_build(index: int) -> void:
	if index < 0 or index >= Balance.TOWER_ORDER.size():
		return
	var kind: String = Balance.TOWER_ORDER[index]
	var cell: Vector2i = selected_cell if map.in_bounds(selected_cell) else hover_cell
	if not map.in_bounds(cell):
		ui.show_toast("先把鼠标移到可建造的石板地上")
		return
	_try_build(cell, kind)

func _on_build_requested(kind: String) -> void:
	if not map.in_bounds(selected_cell):
		return
	_try_build(selected_cell, kind)

func _try_build(cell: Vector2i, kind: String) -> void:
	var res: Dictionary = sim.build_tower(cell, kind)
	if not res["ok"]:
		sfx.play("error", -8.0)
		ui.show_toast("无法建造：" + str(res["reason"]))
		return
	sfx.play("click", -8.0)
	var t = res.get("tower", null)
	ui.hide_build_menu()
	map_view.queue_redraw()
	if t != null:
		selected_tower = t
		selected_cell = cell
		map_view.selected_tower = t
		entity_view.selected_tower = t
		map_view.queue_redraw()
		ui.show_tower_panel(t, map.cell_to_world(cell))
	ui.set_selection_text("")

func _on_upgrade() -> void:
	if selected_tower == null:
		ui.show_toast("先点选一座塔")
		return
	var res := sim.upgrade_tower(selected_tower)
	if not res["ok"]:
		sfx.play("error", -8.0)
		ui.show_toast("无法升级：" + str(res["reason"]))
		return
	sfx.play("confirm", -9.0)
	map_view.queue_redraw()
	ui.show_tower_panel(selected_tower, map.cell_to_world(selected_tower.cell))

func _on_sell() -> void:
	if selected_tower == null:
		ui.show_toast("先点选一座塔")
		return
	sim.sell_tower(selected_tower)
	sfx.play("sell", -8.0)
	selected_tower = null
	selected_cell = Vector2i(-99, -99)
	map_view.selected_tower = null
	entity_view.selected_tower = null
	map_view.queue_redraw()
	ui.hide_tower_panel()
	ui.show_toast("已卖出，格子已释放，馋鬼重新寻路")

func _on_next_wave() -> void:
	if not sim.can_start_wave():
		return
	var ok := sim.start_wave()
	if ok:
		sfx.play("wave", -6.0)
		ui.hide_build_menu()
		ui.show_toast("第 %d 波来袭 · AI 策略：%s" % [sim.wave_index + 1, sim.last_plan_text])
		map_view.queue_redraw()

# =========================================================
# 建造菜单里的射程预览
# =========================================================
func preview_range_for(kind: String) -> void:
	var cell: Vector2i = selected_cell if map.in_bounds(selected_cell) else hover_cell
	if not map.in_bounds(cell):
		return
	map_view.preview_pos = map.cell_to_world(cell)
	# 配置里是 range_cells 数组（按等级），这里取 1 级的实际像素射程
	map_view.preview_range = Balance.tower_stat(kind, 1, "range")
	map_view.queue_redraw()
	route_last_cell = cell
	route_last_kind = kind
	_update_route_preview(cell, kind)

func clear_preview_range() -> void:
	map_view.preview_range = 0.0
	map_view.clear_route_preview()
	ui.hide_route_tip()
	route_last_cell = Vector2i(-99, -99)
	route_last_kind = ""
	map_view.queue_redraw()

func _gate_cn(g: String) -> String:
	match g:
		"main": return "主街"
		"left": return "上巷"
		"right": return "右巷"
	return g

## 某个入口本波会出多少只怪（备战期看预生成队列，开波后看剩余队列）
func _gate_queue_count(gate: String) -> int:
	var q: Array = sim.pending_queue if sim.state == Sim.State.PREP else sim.spawn_queue
	var n := 0
	for item in q:
		if str(item.get("gate", "")) == gate:
			n += 1
	return n

## 路线预览：算出「在这一格建这种塔」之后各入口的长度变化。
## gate_pick 为空时自动选变化最大的一条；玩家点提示条切换入口时传具体的门。
func _update_route_preview(cell: Vector2i, kind: String, gate_pick: String = "") -> void:
	if sim.state != Sim.State.PREP or not map.is_buildable(cell) or sim.tower_at(cell) != null:
		map_view.clear_route_preview()
		ui.hide_route_tip()
		_preview_key = ""
		return
	# 只在「目标格 / 塔种 / 指定入口 / 当前布防」变化时才重算：
	# 悬停到同一个塔按钮上反复触发时直接复用上一次的结果
	var key := "%d,%d|%s|%s|" % [cell.x, cell.y, kind, gate_pick]
	for t in sim.towers:
		key += "%d@%d,%d;" % [t.level, t.cell.x, t.cell.y]
	if key == _preview_key:
		return
	_preview_key = key
	var before: Dictionary = {}
	for g in Balance.GATES:
		before[g] = sim.router.path_for("mist", Balance.GATES[g], g).get("path", [])

	# 真的建一座、算完立刻拆掉：这样寻路状态、火力图、towers 数组
	# 和玩家实际点下去之后完全一致，不会出现「预览说多走 4 格、实际走了 1 格」。
	var gold0: int = sim.gold
	sim.gold += 9999
	var built_t: Dictionary = sim.build_tower(cell, kind)
	var built: bool = bool(built_t.get("ok", false))
	var blocked_gate := ""
	var best_gate := ""
	var deltas: Dictionary = {}
	var after_paths: Dictionary = {}
	if built:
		for g in Balance.GATES:
			var after: Array = sim.router.path_for("mist", Balance.GATES[g], g).get("path", [])
			if after.is_empty():
				if blocked_gate == "":
					blocked_gate = g
				continue
			after_paths[g] = after
			deltas[g] = after.size() - int(before[g].size())
		var tower_obj = sim.tower_at(cell)
		if tower_obj != null:
			sim.sell_tower(tower_obj)
	sim.gold = gold0
	sim.router.invalidate_all()

	if blocked_gate != "":
		map_view.route_blocked = true
		map_view.route_cell = cell
		map_view.route_old = []
		map_view.route_new = []
		ui.show_route_tip("%s会被堵住，需要留一格通道" % _gate_cn(blocked_gate), false)
		map_view.queue_redraw()
		return

	# 默认只看本波真的会出怪的入口；一个都没有时退回全部入口
	var cands: Array = []
	for g in Balance.GATES:
		if deltas.has(g) and _gate_queue_count(g) > 0:
			cands.append(g)
	if cands.is_empty():
		for g in Balance.GATES:
			if deltas.has(g):
				cands.append(g)
	if cands.is_empty():
		map_view.clear_route_preview()
		ui.hide_route_tip()
		return

	# 玩家指定的入口优先；否则取变化最大的
	var pick := ""
	if gate_pick != "" and deltas.has(gate_pick):
		pick = gate_pick
	else:
		var best := -99999
		for g in cands:
			if int(deltas[g]) > best:
				best = int(deltas[g])
				pick = g

	map_view.route_blocked = false
	map_view.route_cell = cell
	map_view.route_old = before[pick]
	map_view.route_new = after_paths[pick]
	route_preview_gate = pick
	var cn := _gate_cn(pick)
	var tip := ""
	if int(deltas[pick]) <= 0:
		tip = "%s · 路线长度不变（%d 格）" % [cn, int(before[pick].size())]
	else:
		tip = "%s · 馋鬼预计多走 %d 格（%d → %d）" % [
			cn, int(deltas[pick]), int(before[pick].size()), int(after_paths[pick].size())]
	var hint := "   ·   本波有怪：%d 条巷" % cands.size()
	if cands.size() <= 1:
		hint = "   ·   本波只有这条巷出怪"
	ui.show_route_tip(tip + hint, true)
	map_view.queue_redraw()

## 玩家点击路线提示条：在这几条有怪的巷子之间轮换
func _cycle_route_gate() -> void:
	if route_last_cell == Vector2i(-99, -99) or route_last_kind == "":
		return
	var order: Array = []
	for g in Balance.GATES:
		if _gate_queue_count(g) > 0:
			order.append(g)
	if order.size() <= 1:
		for g in Balance.GATES:
			if not g in order:
				order.append(g)
	var idx: int = order.find(route_preview_gate)
	var nxt: String = order[(idx + 1) % order.size()]
	_update_route_preview(route_last_cell, route_last_kind, nxt)
