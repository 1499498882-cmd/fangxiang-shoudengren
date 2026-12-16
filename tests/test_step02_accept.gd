extends SceneTree
## 第二步验收补测（Fangxiang-Step02-Pop 任务书第 5 条）：
##   1) 开局单买漆器铺：384 → 299 金
##   2) 三倍速不改变音乐的音高和速度
##   3) 静音只影响音量，不影响播放状态
##   4) 图鉴三页都能切、都能返回
##   5) 四张面板文件都能加载
##   6) 第 7 波开战触发换曲（只验状态机）

var ok := 0
var fail := 0

func _check(n: String, c: bool, extra: String = "") -> void:
	if c:
		ok += 1
		print("[PASS] %s %s" % [n, extra])
	else:
		fail += 1
		print("[FAIL] %s %s" % [n, extra])

func _init() -> void:
	await process_frame
	var main_script: Script = load("res://scripts/Main.gd")
	var root: Node = main_script.new()
	get_root().add_child(root)
	await process_frame
	await create_timer(0.8).timeout

	# ---- 1. 384 → 299 ----
	root._on_enter_battle()
	root.ui.hide_opening()
	await create_timer(0.5).timeout
	var g0: int = root.sim.gold
	var lacq_cost: int = int(Balance.tower_stat("lacquer", 1, "cost"))
	var res: Dictionary = root.sim.build_tower(Vector2i(10, 7), "lacquer")
	var g1: int = root.sim.gold
	_check("开局单买漆器铺 384 → 299",
		bool(res.get("ok", false)) and lacq_cost == 85 and g0 == 384 and g1 == 299,
		"（价 %d，金 %d→%d）" % [lacq_cost, g0, g1])

	# ---- 2. 三倍速不改音高 ----
	var wm = root.sfx._music
	var pitch_ok := true
	for i in 3:
		root._toggle_speed()
		await process_frame
		if not is_equal_approx(wm.early.pitch_scale, 1.0) or not is_equal_approx(wm.late.pitch_scale, 1.0):
			pitch_ok = false
	var playing_ok: bool = wm.early.playing or wm.late.playing
	_check("三倍速时音乐音高不变", pitch_ok,
		"（early=%.2f late=%.2f 速度档=%d）" % [wm.early.pitch_scale, wm.late.pitch_scale, root.speed])
	_check("三倍速时音乐仍在播", playing_ok, "")

	# ---- 3. 静音只改音量 ----
	var was_playing: bool = wm.early.playing or wm.late.playing
	root.sfx.set_music_volume(0.0)
	await process_frame
	var still_playing: bool = wm.early.playing or wm.late.playing
	_check("音量 0 时仍在播放（只是听不见）", was_playing and still_playing, "")
	root.sfx.set_music_volume(0.8)
	await process_frame

	# ---- 4. 图鉴三页 ----
	var tabs_ok := true
	for i in 3:
		root.ui._set_guide_tab(i)
		await process_frame
		if root.ui.guide_panel.texture == null:
			tabs_ok = false
	_check("图鉴三页都能加载", tabs_ok, "（%d 页）" % 3)
	root.ui._set_guide_tab(0)
	root.ui.close_guide()
	await process_frame
	_check("图鉴能返回主菜单", not root.ui.guide_layer.visible, "")

	# ---- 5. 四张面板文件 ----
	var paths := [
		"res://assets/ui/menu/controls_panel.png",
		"res://assets/ui/menu/guide_play.png",
		"res://assets/ui/menu/guide_stalls.png",
		"res://assets/ui/menu/guide_enemies.png",
	]
	var all_ok := true
	var sizes: Array = []
	for p in paths:
		if not ResourceLoader.exists(p):
			all_ok = false
			sizes.append("缺失")
			continue
		var tex: Texture2D = load(p)
		if tex == null:
			all_ok = false
			sizes.append("加载失败")
		else:
			sizes.append("%dx%d" % [tex.get_width(), tex.get_height()])
	_check("四张面板都能加载", all_ok, "（%s）" % str(sizes))

	# ---- 6. 第 7 波换曲（状态机） ----
	root._new_game()
	await process_frame
	root.sfx.set_late_music(false)
	await create_timer(1.7).timeout
	var m0: float = root.sfx._music.mix
	# 模拟进入第 7 波
	root.sim.wave_index = 6
	root.sim.state = Sim.State.PLAYING
	root._process(0.016)
	await create_timer(1.7).timeout
	var m1: float = root.sfx._music.mix
	_check("第 7 波开战切到后段曲", m0 < 0.01 and m1 > 0.99,
		"（切前 mix=%.2f 切后 mix=%.2f）" % [m0, m1])

	print("\n第二步验收 %d 项通过，%d 项失败 → %s" % [
		ok, fail, "全部通过 ✓" if fail == 0 else "有问题 ✗"])
	quit()
