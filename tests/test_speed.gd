extends SceneTree
## 帧率无关性：不同帧率下推进同样的游戏时间，结果应当一致
## 关注点：冷却、减速计时、漆纹计数都按 dt 累减，若 dt 精度不足，
## 同一场战斗在 30/60/120/144 FPS 下会出现不同的击杀数与漏怪数。

const GAME_SECONDS := 40.0

func _init() -> void:
	print("\n========== 帧率无关性 ==========")
	var base: Dictionary = {}
	for fps in [60, 120, 144, 30]:
		var r := _run(fps)
		print("  %3d FPS (dt=%.4f, %d 步) → 击杀 %d 命 %d 金币 %d 塔伤害 %.0f 漆纹 %d" % [
			fps, r["dt"], r["steps"], r["kills"], r["lives"], r["gold"], r["dmg"], r["marks"]])
		if base.is_empty():
			base = r
		else:
			var dr: int = int(r["kills"]) - int(base["kills"])
			var ok: bool = absi(dr) <= 1 and int(r["lives"]) == int(base["lives"])
			print("      与 60 FPS 差异：击杀 %+d，命 %+d → %s" % [
				dr, int(r["lives"]) - int(base["lives"]),
				"可接受 ✓" if ok else "偏大 ✗"])

func _run(fps: int) -> Dictionary:
	var dt := 1.0 / float(fps)
	var map := MapData.new()
	var sim := Sim.new(map, 20261207)
	sim.gold = 3000
	for c in [Vector2i(9, 6), Vector2i(12, 6), Vector2i(16, 8)]:
		sim.build_tower(c, "lantern")
	sim.build_tower(Vector2i(13, 6), "lacquer")
	sim.build_tower(Vector2i(15, 8), "tea")
	for t in sim.towers:
		sim.upgrade_tower(t)
	sim.start_wave()
	# Main 里 step_dt 会被 clamp 到 <= 0.05，这里按真实帧间隔推进
	var steps := int(GAME_SECONDS * float(fps))
	for i in steps:
		if sim.state != Sim.State.PLAYING:
			break
		sim.step(minf(dt, 0.05))
	var dmg := 0.0
	var marks := 0
	for t in sim.towers:
		dmg += t.total_damage
		marks += t.lacquer_hits
	return {
		"dt": dt,
		"steps": steps,
		"kills": sim.kills,
		"lives": sim.lives,
		"gold": sim.gold,
		"dmg": dmg,
		"marks": marks,
	}
