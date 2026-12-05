extends SceneTree
## 退出确认按钮必须真的结束进程：若 get_tree().quit() 未生效会打印 QUIT_NOT_CALLED 并以 9 退出
## 运行：godot --headless --path . --script res://tests/test_quit_flow.gd

func _init() -> void:
	var packed: PackedScene = load("res://scenes/Main.tscn")
	var main = packed.instantiate()
	root.add_child(main)
	await process_frame
	main._on_pause_requested()
	main.ui.open_quit_confirm()
	await process_frame
	main.ui.btn_quit_yes.pressed.emit()
	await create_timer(0.5).timeout
	print("QUIT_NOT_CALLED")
	quit(9)
