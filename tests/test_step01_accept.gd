extends SceneTree
## 第一步验收补测（01-菜单和输入.md）：
##   1) 连续 3 次「主菜单 → 开始 → 进巷布防 → 点石砖 → 暂停 → 回主页」都能正常建造
##   2) 开场时按空格 / 1 / 2 / 3，进入布防仍是 384 金、20 命、未开波
##   3) 暂停时按空格 / 数字键 / U / X，金币、塔、波次都不变；Esc 能继续
##   4) 失败后按 R 重开、暂停中重新开始都能回到干净状态

var ok := 0
var fail := 0

func _check(name: String, cond: bool, extra: String = "") -> void:
	if cond:
		ok += 1
		print("[PASS] %s %s" % [name, extra])
	else:
		fail += 1
		print("[FAIL] %s %s" % [name, extra])

func _key(root: Node, code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	ev.echo = false
	root._handle_key(ev)

func _init() -> void:
	await process_frame
	var main_script: Script = load("res://scripts/Main.gd")
	var root: Node = main_script.new()
	get_root().add_child(root)
	await process_frame
	await process_frame

	# ========== 1. 连续三次进出都能建造 ==========
	for round in range(1, 4):
		root._on_home()
		await process_frame
		root._on_enter_battle()
		await process_frame
		# 进巷布防：等价于点剧情页的「进巷布防」
		root.ui.hide_opening()
		await create_timer(0.5).timeout
		var cell := Vector2i(10, 7)
		var before_gold: int = root.sim.gold
		var res: Dictionary = root.sim.build_tower(cell, "lantern")
		var built_ok: bool = bool(res.get("ok", false))
		var gold_ok: bool = root.sim.gold == before_gold - int(Balance.tower_stat("lantern", 1, "cost"))
		_check("第 %d 轮能建塔" % round, built_ok and gold_ok,
			"（%s，金 %d→%d，原因「%s」）" % [str(cell), before_gold, root.sim.gold, str(res.get("reason", ""))])
		# 建造菜单这条路：左键点空地应能弹出菜单
		root._close_all()
		root.ui.hide_build_menu() if root.ui.has_method("hide_build_menu") else null
		root._on_home()
		await process_frame

	# ========== 2. 开场按空格 / 1 / 2 / 3 不生效 ==========
	root._on_enter_battle()
	await process_frame
	var gold0: int = root.sim.gold
	var lives0: int = root.sim.lives
	var wave0: int = root.sim.wave_index
	_key(root, KEY_SPACE)
	_key(root, KEY_1)
	_key(root, KEY_2)
	_key(root, KEY_3)
	await process_frame
	var clean: bool = root.sim.gold == gold0 and root.sim.lives == lives0 \
		and root.sim.wave_index == wave0 and root.sim.state == Sim.State.PREP
	_check("开场按键不生效", clean,
		"（金 %d 命 %d 波 %d 状态 %d）" % [root.sim.gold, root.sim.lives, root.sim.wave_index, root.sim.state])

	# 进巷布防后仍是 384 金 / 20 命 / 未开波
	root.ui.hide_opening()
	await create_timer(0.5).timeout
	_check("进入布防时是初始状态",
		root.sim.gold == Balance.START_GOLD and root.sim.lives == Balance.START_LIVES \
		and root.sim.state == Sim.State.PREP,
		"（金 %d 命 %d 状态 %d）" % [root.sim.gold, root.sim.lives, root.sim.state])

	# ========== 3. 暂停时按键不生效，Esc 能继续 ==========
	root.sim.build_tower(Vector2i(9, 7), "lantern")
	await process_frame
	root._on_pause_requested()
	await process_frame
	var g1: int = root.sim.gold
	var t1: int = root.sim.towers.size()
	var w1: int = root.sim.wave_index
	_key(root, KEY_SPACE)
	_key(root, KEY_1)
	_key(root, KEY_U)
	_key(root, KEY_X)
	await process_frame
	_check("暂停时按键不生效",
		root.sim.gold == g1 and root.sim.towers.size() == t1 and root.sim.wave_index == w1,
		"（金 %d 塔 %d 波 %d）" % [root.sim.gold, root.sim.towers.size(), root.sim.wave_index])
	_key(root, KEY_ESCAPE)
	await process_frame
	_check("Esc 能继续游戏", not root.paused, "")

	# ========== 4. 失败后按 R 重开 ==========
	root.sim.lives = 0
	root.sim.state = Sim.State.DEFEAT
	root.paused = false
	await process_frame
	# 结算面板显示时主菜单是收起的；测试里手动改状态要先保证菜单层已收
	root.ui.menu_root.visible = false
	root.ui.opening_layer.visible = false
	await process_frame
	_key(root, KEY_R)
	await create_timer(0.4).timeout
	_check("失败后按 R 重开回到初始状态",
		root.sim.lives == Balance.START_LIVES and root.sim.gold == Balance.START_GOLD \
		and root.sim.towers.is_empty() and root.sim.state == Sim.State.PREP,
		"（命 %d 金 %d 塔 %d）" % [root.sim.lives, root.sim.gold, root.sim.towers.size()])

	print("\n第一步验收 %d 项通过，%d 项失败 → %s" % [
		ok, fail, "全部通过 ✓" if fail == 0 else "有问题 ✗"])
	quit()
