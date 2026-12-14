extends SceneTree
## 暂停 / 设置面板自测：真实主场景 + 真实信号链
## 运行：godot --headless --path . --script res://tests/test_pause.gd

var fails: Array = []
var main

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("  ✓ ", msg)
	else:
		print("  ✗ ", msg)
		fails.append(msg)

func _init() -> void:
	await run()

func run() -> void:
	print("=== 暂停 / 设置自测 ===")
	var packed: PackedScene = load("res://scenes/Main.tscn")
	main = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var sim = main.sim
	var ui = main.ui
	ck(main.ui.btn_pause != null and main.ui.btn_pause.visible, "顶栏暂停按钮存在")

	# 开波并推进一段，产生可冻结的状态
	main._on_next_wave()
	await process_frame
	ck(sim.state == Sim.State.PLAYING, "空格开波（PLAYING）")
	for i in 40:
		await process_frame
	ck(sim.wave_clock > 0.0, "暂停前 wave_clock 推进 %.3f" % sim.wave_clock)

	# 通过真实按钮信号进入暂停
	var state0: int = sim.state
	var wc0: float = sim.wave_clock
	var te0: float = sim.time_elapsed
	var rt0: float = main.real_time
	var ec0: int = sim.enemies.size()
	var epos0: Vector2 = sim.enemies[0].pos if ec0 > 0 else Vector2.ZERO
	var hp0: int = sim.lives
	ui.btn_pause.pressed.emit()
	await process_frame
	ck(main.paused, "点击顶栏暂停按钮 → paused = true")
	ck(ui.pause_root.visible, "暂停层显示")
	ck(ui.pause_root.mouse_filter == Control.MOUSE_FILTER_STOP, "暂停层 mouse_filter = STOP（挡住穿透）")
	ck(ui.pause_panel.visible and not ui.confirm_layer.visible, "默认显示暂停面板")
	var pc: Vector2 = ui.pause_stage.get_global_rect().get_center()
	ck(abs(pc.x - 960.0) < 2.0 and abs(pc.y - 540.0) < 2.0, "面板居中于 1920×1080（%.1f, %.1f）" % [pc.x, pc.y])
	ck(not main.map_view.is_processing(), "地图视图停帧")
	ck(not main.entity_view.is_processing(), "实体动画停帧")

	# 三态贴图（不依赖 Godot 默认按钮样式）
	var st_n = ui.btn_resume.get_theme_stylebox("normal")
	var st_h = ui.btn_resume.get_theme_stylebox("hover")
	var st_p = ui.btn_resume.get_theme_stylebox("pressed")
	ck(st_n is StyleBoxTexture and st_n.texture.resource_path.ends_with("main_normal.png"), "继续按钮 normal 用 main_normal")
	ck(st_h is StyleBoxTexture and st_h.texture.resource_path.ends_with("main_hover.png"), "继续按钮 hover 用 main_hover")
	ck(st_p is StyleBoxTexture and st_p.texture.resource_path.ends_with("main_pressed.png"), "继续按钮 pressed 用 main_pressed")
	var ex_h = ui.btn_exit_confirm.get_theme_stylebox("hover")
	ck(ex_h is StyleBoxTexture and ex_h.texture.resource_path.ends_with("secondary_hover.png"), "退出按钮 hover 用 secondary_hover")
	var pb_h = ui.btn_pause.get_theme_stylebox("hover")
	ck(pb_h is StyleBoxTexture and pb_h.texture.resource_path.ends_with("pause_hover.png"), "顶栏暂停按钮 hover 用 pause_hover")

	for i in 60:
		await process_frame
	ck(sim.state == state0, "暂停 60 帧 state 不变")
	ck(is_equal_approx(sim.wave_clock, wc0), "wave_clock 不推进（%.6f）" % sim.wave_clock)
	ck(is_equal_approx(sim.time_elapsed, te0), "time_elapsed 不推进")
	ck(is_equal_approx(main.real_time, rt0), "Main.real_time 不累加")
	ck(sim.lives == hp0, "生命不变")
	ck(sim.enemies.size() == ec0 and (ec0 == 0 or sim.enemies[0].pos == epos0), "敌人数量与位置冻结")

	# 滑杆：走真实 _gui_input 拖拽路径
	var ms = ui._music_slider
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(10.0 + 0.30 * (332.0 - 20.0), 12.0)
	ms._gui_input(ev)
	ck(abs(ui._music_value - 0.30) < 0.01, "音乐滑杆拖到 30%%（实际 %.3f）" % ui._music_value)
	ck(ui._lbl_music.text == "30%", "音乐百分比标签 = " + ui._lbl_music.text)
	var wm = main.sfx._music
	var want_db: float = -9.0 + linear_to_db(0.30)
	var real_db: float = wm.early.volume_db
	ck(abs(wm._gain - 0.30) < 0.01, "音乐滑杆传到播放器增益 %.2f" % wm._gain)
	ck(abs(real_db - want_db) < 0.6,
		"前段曲音量随滑杆更新（%.2f → %.2f）" % [want_db, real_db])

	var sev := InputEventMouseButton.new()
	sev.button_index = MOUSE_BUTTON_LEFT
	sev.pressed = true
	sev.position = Vector2(10.0 + 0.50 * (332.0 - 20.0), 12.0)
	ui._sfx_slider._gui_input(sev)
	ck(abs(ui._sfx_value - 0.50) < 0.01, "音效滑杆拖到 50%")
	ck(ui._lbl_sfx.text == "50%", "音效百分比标签 = " + ui._lbl_sfx.text)
	main.sfx.play("boom", -11.0, 0.0)
	var p = main.sfx.players[(main.sfx._idx - 1) % main.sfx.players.size()]
	var want_sfx_db: float = -11.0 + linear_to_db(maxf(0.50, 0.001))
	ck(abs(p.volume_db - want_sfx_db) < 0.05, "音效播放叠加全局乘数（%.2f）" % p.volume_db)

	# 倍速互斥 + 保持暂停
	ck(ui._speed_chips.size() == 3, "三个倍速 chip")
	ui._on_speed_chip(3)
	ck(main.paused, "切换倍速仍保持暂停")
	ck(main.speed == 3, "选 3× → Main.speed = 3")
	ck(ui._speed_icons[2].texture.resource_path.ends_with("speed_3_on.png"), "3× chip 亮起 on")
	ck(ui._speed_icons[0].texture.resource_path.ends_with("speed_1_off.png"), "1× chip 熄灭 off")
	ck(ui._speed_icons[1].texture.resource_path.ends_with("speed_2_off.png"), "2× chip 熄灭 off")
	ui._on_speed_chip(1)
	ck(main.speed == 1 and main.paused, "改选 1× 后仍暂停")
	ck(ui._speed_icons[0].texture.resource_path.ends_with("speed_1_on.png"), "1× chip 亮起")

	# 继续：按钮真实信号
	ui.btn_resume.pressed.emit()
	await process_frame
	ck(not main.paused, "继续游戏 → paused = false")
	ck(not ui.pause_root.visible, "暂停层收起")
	ck(main.map_view.is_processing() and main.entity_view.is_processing(), "地图/实体恢复更新")
	for i in 20:
		await process_frame
	ck(sim.wave_clock > wc0, "继续后 wave_clock 重新推进")

	# 暂停页的按钮现在是「返回主界面」：直接回主菜单，不再弹退出确认
	ui.btn_pause.pressed.emit()
	await process_frame
	ui.btn_exit_confirm.pressed.emit()
	await process_frame
	await process_frame
	ck(not ui.confirm_layer.visible, "暂停页退出按钮不再弹确认框")
	ck(ui.menu_root.visible, "暂停页退出按钮 → 回到主菜单")
	ck(not main.paused, "返回主界面后暂停状态清除")

	# 主菜单的「退出游戏」仍然走确认框，单独验证
	ui.open_quit_confirm()
	await process_frame
	ck(ui.confirm_layer.visible, "主菜单退出确认框可显示")
	ck(ui.btn_quit_yes != null, "确认退出按钮存在")
	ui.close_quit_confirm()
	await process_frame
	ck(not ui.confirm_layer.visible, "关闭退出确认框")
	main._on_resume_requested()

	print("")
	if fails.is_empty():
		print("暂停 / 设置自测全部通过 ✓")
	else:
		print("失败 %d 项：%s" % [fails.size(), str(fails)])
	quit(0 if fails.is_empty() else 1)
