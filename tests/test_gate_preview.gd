extends SceneTree

func _init() -> void:
	var m := MapData.new()
	var s := Sim.new(m, 42)
	var wave_no := 0
	while wave_no < 4 and s.state == Sim.State.PREP:
		var preview := {}
		for g in ["main", "left", "right"]:
			preview[g] = s.gate_preview_text(g)
		s.start_wave()
		var actual := {"main": 0, "left": 0, "right": 0}
		for item in s.spawn_queue:
			actual[item["gate"]] = int(actual[item["gate"]]) + 1
		print("=== 第 %d 波  方案=%s  总数=%d ===" % [s.wave_index + 1, s.current_plan, s.spawn_queue.size()])
		for g in ["main", "left", "right"]:
			print("  %-5s 预览: %s" % [g, preview[g]])
			print("        实际: %d 只" % actual[g])
		var guard := 0
		while s.state == Sim.State.PLAYING and guard < 40000:
			s.step(0.05)
			guard += 1
		wave_no += 1
		if s.state != Sim.State.PREP:
			print("（战斗结束，state=", s.state, "）")
			break
	quit()
