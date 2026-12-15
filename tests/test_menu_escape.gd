extends SceneTree
## 第三步补丁自测：主菜单退出确认、ESC 分级关闭、开场不闪地图

func _init() -> void:
	await process_frame
	var main_scene: PackedScene = load("res://scenes/Main.tscn") if ResourceLoader.exists("res://scenes/Main.tscn") else null
	var root_node: Node = null
	if main_scene != null:
		root_node = main_scene.instantiate()
	else:
		# 没有 tscn 时直接建 Main
		var main_script: Script = load("res://scripts/Main.gd")
		root_node = main_script.new()
	get_root().add_child(root_node)
	await process_frame
	await process_frame
	var ui = root_node.ui
	if ui == null:
		print("拿不到 UIRoot")
		quit()
		return

	var ok := 0
	var fail := 0

	# --- 1. 主菜单点「退出」→ 取消 → 必须回主菜单，不能露出暂停/设置页 ---
	ui.menu_root.visible = true
	await process_frame
	ui.open_quit_confirm(true)
	print("打开退出确认：confirm_layer=%s pause_panel=%s" % [
		str(ui.confirm_layer.visible), str(ui.pause_panel.visible)])
	ui.close_quit_confirm()
	await process_frame
	var back_ok: bool = ui.menu_root.visible and not ui.pause_root.visible and not ui.pause_panel.visible
	print("[%s] 主菜单退出→取消：回主菜单、没跳设置页（menu=%s pause_root=%s pause_panel=%s）" % [
		"PASS" if back_ok else "FAIL",
		str(ui.menu_root.visible), str(ui.pause_root.visible), str(ui.pause_panel.visible)])
	if back_ok: ok += 1
	else: fail += 1

	# --- 2. 主菜单 → 设置 → ESC → 回主菜单 ---
	ui.open_menu_settings()
	await process_frame
	var in_settings: bool = ui.pause_root.visible
	var eaten1: bool = ui.handle_escape()
	await process_frame
	var settings_ok: bool = in_settings and eaten1 and ui.menu_root.visible and not ui.pause_root.visible
	print("[%s] 主菜单设置页按 ESC → 回主菜单（进设置=%s 吃掉ESC=%s 回菜单=%s）" % [
		"PASS" if settings_ok else "FAIL",
		str(in_settings), str(eaten1), str(ui.menu_root.visible)])
	if settings_ok: ok += 1
	else: fail += 1

	# --- 3. 图鉴 ESC → 回主菜单 ---
	ui.open_guide()
	await process_frame
	var eaten2: bool = ui.handle_escape()
	await process_frame
	var guide_ok: bool = eaten2 and not ui.guide_layer.visible and ui.menu_title.visible
	print("[%s] 图鉴按 ESC → 回主菜单" % ("PASS" if guide_ok else "FAIL"))
	if guide_ok: ok += 1
	else: fail += 1

	# --- 4. 操作说明 ESC → 回主菜单 ---
	ui.open_controls()
	await process_frame
	var eaten3: bool = ui.handle_escape()
	await process_frame
	var ctrl_ok: bool = eaten3 and not ui.controls_layer.visible
	print("[%s] 操作说明按 ESC → 回主菜单" % ("PASS" if ctrl_ok else "FAIL"))
	if ctrl_ok: ok += 1
	else: fail += 1

	# --- 5. 开场层显示时立即全不透明（不留半透明空档） ---
	ui.hide_menu()
	ui.show_opening()
	await process_frame
	var op_ok: bool = ui.opening_layer.visible and is_equal_approx(ui.opening_layer.modulate.a, 1.0)
	print("[%s] 开场立刻满不透明（alpha=%.2f）" % ["PASS" if op_ok else "FAIL", ui.opening_layer.modulate.a])
	if op_ok: ok += 1
	else: fail += 1

	# --- 6. 确认框优先于暂停页：ESC 只关确认框 ---
	ui.hide_opening()
	root_node._on_pause_requested()
	await process_frame
	ui.open_quit_confirm(false)
	await process_frame
	ui.handle_escape()
	await process_frame
	var order_ok: bool = not ui.confirm_layer.visible and ui.pause_root.visible
	print("[%s] 暂停页里弹确认框→ESC：只关确认框、暂停页还在" % ("PASS" if order_ok else "FAIL"))
	if order_ok: ok += 1
	else: fail += 1

	print("\n菜单/ESC 自测 %d 项通过，%d 项失败 → %s" % [
		ok, fail, "全部通过 ✓" if fail == 0 else "有问题 ✗"])
	quit()
