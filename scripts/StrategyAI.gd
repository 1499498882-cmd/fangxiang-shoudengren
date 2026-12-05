class_name StrategyAI
extends RefCounted
## 赛事指定 AI（Agentia）的进攻决策逻辑
##
## 每波开波前，把「玩家的塔位 / 三条路线的防守覆盖 / 本波合法进攻方案」
## 交给决策器，由它挑一个方案；方案会真实改变出生口权重、兵种构成与出场顺序。
##
## 决策来源优先级：
##   1. 外部 AI 决策文件（由 Agentia 在赛前/演示时写入 user://ai_plan.json）
##   2. 内置评分器（同一套评估逻辑的自动实现，保证无人值守也能玩）

const AI_FILE := "user://ai_plan.json"

## 评估当前布防：三条路线的防守强度
static func route_coverage(sim: Sim) -> Dictionary:
	var out: Dictionary = {}
	for g in ["main", "left", "right"]:
		var gate: Vector2i = Balance.GATES[g]
		var path: Array = sim.map.find_path(gate, Balance.GOAL_CELL)
		var dps := 0.0
		var slow_hits := 0
		var covered_cells := 0
		for cell in path:
			var w: Vector2 = sim.map.cell_to_world(cell)
			var cell_covered := false
			for t in sim.towers:
				var rng := Balance.tower_stat(t.kind, t.level, "range")
				if w.distance_to(t.pos) <= rng:
					dps += Balance.tower_stat(t.kind, t.level, "damage") * Balance.tower_stat(t.kind, t.level, "fire_rate")
					if t.kind == "tea":
						slow_hits += 1
					cell_covered = true
			if cell_covered:
				covered_cells += 1
		out[g] = {
			"len": path.size(),
			"dps": dps,
			"slow": slow_hits,
			"covered": covered_cells,
			"ratio": float(covered_cells) / maxf(1.0, float(path.size())),
		}
	return out

## 玩家塔构成
static func tower_mix(sim: Sim) -> Dictionary:
	var mix := {"lantern": 0, "tea": 0, "lacquer": 0}
	for t in sim.towers:
		mix[t.kind] = int(mix.get(t.kind, 0)) + 1
	mix["total"] = sim.towers.size()
	return mix

## 为每个候选方案打分并说明理由
static func evaluate(sim: Sim, wave_index: int) -> Array:
	var wave: Dictionary = Balance.WAVES[mini(wave_index, Balance.WAVES.size() - 1)]
	var cov := route_coverage(sim)
	var mix := tower_mix(sim)
	var results: Array = []
	var total_towers: int = maxi(1, int(mix["total"]))
	var single_ratio := float(mix["lantern"]) / float(total_towers)
	var splash_ratio := float(mix["lacquer"]) / float(total_towers)
	var slow_ratio := float(mix["tea"]) / float(total_towers)

	for plan_id in wave["plans"]:
		var plan: Dictionary = Balance.PLANS[plan_id]
		var gates: Dictionary = plan["gates"]
		var weak := 0.0
		var weighted_dps := 0.0
		for g in ["main", "left", "right"]:
			var w := float(gates[g])
			var c: Dictionary = cov[g]
			# 防守越弱、权重越高的路线，越有进攻价值；覆盖比例的平方放大薄弱处的差异
			var undefended := 1.0 - minf(1.0, float(c["ratio"]))
			weak += w * (undefended * undefended) / (1.0 + float(c["dps"]) / 320.0)
			weighted_dps += w * float(c["dps"])
		var score := weak * 14.0
		var note := ""

		# 兵种克制（权重压低，避免盖过路线判断）
		if plan_id == "thick_front":
			score += single_ratio * 1.6 + (1.0 - splash_ratio) * 0.8
			note = "单体塔多，用厚雾吃伤害、快雾跟进"
		elif plan_id == "side_split":
			score += splash_ratio * 2.2 + slow_ratio * 0.6 + 1.5
			note = "主街防守厚，分两翼绕行更划算"
		elif plan_id == "main_charge":
			score += slow_ratio * 1.4 + single_ratio * 0.5 + 1.0
			note = "主街防守偏薄，集中快雾抢时间"
		else:
			note = "主街试探，保留后手"

		# 三路覆盖都很厚时，优先分散
		var min_ratio := 1.0
		for g in ["main", "left", "right"]:
			min_ratio = minf(min_ratio, float(cov[g]["ratio"]))
		if plan_id == "side_split" and min_ratio > 0.55:
			score += 1.2

		# 避免连续多波用同一套路
		if plan_id == sim.last_plan_id:
			score -= 1.0

		results.append({"plan": plan_id, "score": score, "note": note, "weak": weak, "dps": weighted_dps})
	results.sort_custom(func(a, b): return a["score"] > b["score"])
	return results

## 外部 AI 决策文件读取
static func read_external_plan(wave_index: int) -> String:
	if not FileAccess.file_exists(AI_FILE):
		return ""
	var f := FileAccess.open(AI_FILE, FileAccess.READ)
	if f == null:
		return ""
	var text := f.get_as_text()
	f.close()
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		return ""
	var waves = data.get("waves", {})
	if typeof(waves) != TYPE_DICTIONARY:
		return ""
	var item = waves.get(str(wave_index), "")
	if typeof(item) == TYPE_DICTIONARY:
		return str(item.get("plan", ""))
	return str(item)

## 主入口：为本波挑一个合法方案
static func pick_plan(sim: Sim, wave_index: int) -> String:
	var wave: Dictionary = Balance.WAVES[mini(wave_index, Balance.WAVES.size() - 1)]
	var plans: Array = wave["plans"]
	var external := read_external_plan(wave_index)
	if external != "" and external in plans:
		sim.decision_log.append({
			"wave": wave_index + 1, "plan": external,
			"source": "Agentia 平台决策文件", "reason": "平台按布防给出",
		})
		return external
	var results := evaluate(sim, wave_index)
	var best: Dictionary = results[0]
	sim.decision_log.append({
		"wave": wave_index + 1, "plan": best["plan"],
		"source": "内置评估器", "reason": best["note"], "score": best["score"],
		"coverage": route_coverage(sim),
	})
	return best["plan"]

## 写出一份"AI 请求"快照，便于赛后核对平台使用
static func export_request(sim: Sim, path: String = "user://ai_request.json") -> void:
	var req := {
		"wave": sim.wave_index,
		"towers": sim.snapshot()["towers"],
		"coverage": route_coverage(sim),
		"legal_plans": Balance.WAVES[mini(sim.wave_index, Balance.WAVES.size() - 1)]["plans"],
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(req, "  "))
		f.close()
