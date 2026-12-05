extends SceneTree

func _init() -> void:
	var m := MapData.new()
	var s := Sim.new(m, 1)
	print("初始: state=", s.state, " prep_left=", s.prep_left, "（应为 -1 不限时）")
	s.start_wave()
	print("开第一波后: state=", s.state, " prep_left=", s.prep_left)
	var guard := 0
	while s.state == Sim.State.PLAYING and guard < 40000:
		s.step(0.05)
		guard += 1
	print("第一波结束: wave_index=", s.wave_index, " state=", s.state, " prep_left=", s.prep_left)
	for i in 20:
		s.step(0.05)
	print("推进 1 秒后 prep_left=", snappedf(s.prep_left, 0.01))
	for i in 20:
		s.step(0.05)
	print("再 1 秒后 prep_left=", snappedf(s.prep_left, 0.01))
	var g2 := 0
	while s.state == Sim.State.PREP and g2 < 2000:
		s.step(0.05)
		g2 += 1
	print("倒计时归零后: state=", s.state, " wave_index=", s.wave_index, "（应自动进入第 2 波 PLAYING）")
	quit()
