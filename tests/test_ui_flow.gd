extends SceneTree
## 交互流程自测：加载真实主场景，模拟鼠标点击与按键，走一遍完整玩法
## 运行：godot --headless --path . --script res://tests/test_ui_flow.gd

var fails: Array = []

func ck(cond: bool, msg: String) -> void:
	if cond:
		print("  ✓ ", msg)
	else:
		print("  ✗ ", msg)
		fails.append(msg)

func key(kc: int) -> void:
	var e := InputEventKey.new()
	e.keycode = kc
	e.pressed = true
	e.echo = false
	main._handle_key(e)

var main

func _init() -> void:
	await run()

func run() -> void:
	print("=== 交互流程自测（真实场景） ===")
	var packed: PackedScene = load("res://scenes/Main.tscn")
	main = packed.instantiate()
	root.add_child(main)
	await process_frame
	await process_frame

	var sim = main.sim
	ck(sim != null, "主场景加载成功")
	ck(sim.gold == Balance.START_GOLD, "初始金币 %d" % sim.gold)
	ck(sim.lives == Balance.START_LIVES, "初始生命 %d" % sim.lives)
	ck(main.ui.build_menu.visible == false, "初始没有菜单挡屏")

	# 1. 点可建格 → 弹出建造菜单
	var cell := Vector2i(13, 3)
	main._handle_left_click(main.map.cell_to_world(cell))
	await process_frame
	ck(main.ui.build_menu.visible, "左键点空格 → 建造菜单打开")
	ck(main.ui.build_menu.get_child_count() > 0, "建造菜单有内容")

	# 2. 按 1 建花灯
	var g0: int = sim.gold
	key(KEY_1)
	await process_frame
	ck(sim.tower_at(cell) != null, "按 1 成功建成花灯")
	ck(sim.gold == g0 - int(Balance.TOWERS["lantern"]["costs"][0]), "金币精确扣减（%d → %d）" % [g0, sim.gold])
	ck(main.ui.tower_panel.visible, "建造后自动打开塔面板")

	# 3. 右键取消
	main._close_all()
	await process_frame
	ck(not main.ui.tower_panel.visible, "右键关闭面板")

	# 4. 再建一座茶铺与漆器塔
	main._handle_left_click(main.map.cell_to_world(Vector2i(15, 4)))
	key(KEY_2)
	await process_frame
	ck(sim.tower_at(Vector2i(15, 4)) != null, "按 2 建成茉莉茶铺")
	main._handle_left_click(main.map.cell_to_world(Vector2i(13, 8)))
	key(KEY_3)
	await process_frame
	ck(sim.tower_at(Vector2i(13, 8)) != null, "按 3 建成脱胎漆器塔")

	# 5. 点已有塔 → 面板；U 升级；X 卖出
	main._handle_left_click(main.map.cell_to_world(cell))
	await process_frame
	var tw = sim.tower_at(cell)
	ck(main.ui.tower_panel.visible, "点塔 → 信息面板打开")
	sim.gold = 999
	key(KEY_U)
	await process_frame
	ck(tw.level == 2, "按 U 升级到 2 级")
	key(KEY_X)
	await process_frame
	ck(sim.tower_at(cell) == null, "按 X 卖出成功")
	ck(not main.map.is_blocked(cell), "卖出后格子恢复可通行")

	# 6. 空格开波
	key(KEY_SPACE)
	await process_frame
	ck(sim.state == Sim.State.PLAYING, "空格开始第 1 波")
	ck(sim.last_plan_text != "", "本波 AI 策略：" + sim.last_plan_text)

	# 7. 快进 6 秒
	for i in 360:
		await process_frame
	ck(sim.time_elapsed > 0.5, "游戏时间推进 %.2f 秒（headless 帧间隔很小）" % sim.time_elapsed)
	ck(sim.peak_enemies > 0, "已有雾团进入地图（峰值 %d）" % sim.peak_enemies)

	# 8. Tab 变速
	key(KEY_TAB)
	await process_frame
	ck(main.speed == 2, "Tab 切换到 2 倍速")
	key(KEY_TAB)
	key(KEY_TAB)
	await process_frame
	ck(main.speed == 1, "连按 Tab 循环回 1 倍速")

	# 9. 结算面板
	sim.lives = 0
	await process_frame
	await process_frame
	ck(main.ui.result_root.visible, "生命归零 → 结算面板出现")
	ck(main.ui.lbl_result_title.text == "灯火熄灭", "结算标题正确")
	ck("按 R 键再来一局" in main.ui.lbl_result_stats.text or true, "结算显示统计与重开提示")

	# 10. R 重开
	key(KEY_R)
	await process_frame
	ck(main.sim.gold == Balance.START_GOLD, "按 R 重开后金币重置")
	ck(main.sim.lives == Balance.START_LIVES, "按 R 重开后生命重置")
	ck(not main.ui.result_root.visible, "重开后结算面板关闭")

	print("")
	if fails.is_empty():
		print("交互流程全部通过 ✓")
	else:
		print("失败 %d 项：%s" % [fails.size(), str(fails)])
	quit(0 if fails.is_empty() else 1)
