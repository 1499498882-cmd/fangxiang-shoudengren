class_name Sim
extends RefCounted
## 纯逻辑模拟层：不做任何渲染，便于 headless 压测与自动化测试

enum State { PREP, PLAYING, VICTORY, DEFEAT }

class Enemy:
	var id: int = 0
	var kind: String = "mist"
	var pos: Vector2 = Vector2.ZERO
	var hp: float = 1.0
	var max_hp: float = 1.0
	var speed: float = 50.0
	var radius: float = 14.0
	var reward: int = 8
	var life_damage: int = 1
	var path: Array = []
	var path_idx: int = 0
	var cell: Vector2i = Vector2i.ZERO
	var slow_factor: float = 1.0   # 1.0 = 未被减速；茶圈内由 _refresh_slow 写入
	var alive: bool = true
	var flash: float = 0.0
	var wobble: float = 0.0
	var facing: int = 1
	var side: String = "main"        # 出生侧（main / left / right），普通怪用来看偏好
	## 当前覆盖它的茶摊：tower_id -> 减速率（每帧由 _refresh_slow 重算）
	var slow_sources: Dictionary = {}
	## 被哪些漆铺叠了几层漆纹：tower_id -> 已命中次数(1..2)
	var lacquer_marks: Dictionary = {}
	var topo_ver: int = -1           # 当前路径基于的通行网格版本
	var fire_ver: int = -1           # 当前路径基于的火力图版本

class Tower:
	var id: int = 0
	var kind: String = "lantern"
	var cell: Vector2i = Vector2i.ZERO
	var pos: Vector2 = Vector2.ZERO
	var level: int = 1
	var cooldown: float = 0.0
	var invested: int = 0
	var aim: float = -PI / 2.0
	var fire_flash: float = 0.0
	var total_damage: float = 0.0
	## 漆铺锁定的目标 id（-1 = 未锁定）
	var lock_id: int = -1
	## 漆铺当前已命中次数（0/1/2，第三次后归零）
	var lacquer_hits: int = 0

class Bullet:
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var target: Enemy = null
	var last_pos: Vector2 = Vector2.ZERO
	var speed: float = 500.0
	var damage: float = 10.0
	var kind: String = "single"
	var color: Color = Color.WHITE
	var alive: bool = true
	var age: float = 0.0
	var splash_radius: float = 0.0
	var splash_ratio: float = 0.5
	var slow_factor: float = 1.0
	var slow_duration: float = 0.0
	## 发射它的塔（用于统计输出）
	var owner_tower = null

class Effect:
	var pos: Vector2 = Vector2.ZERO
	var t: float = 0.0
	var dur: float = 0.35
	var radius: float = 20.0
	var color: Color = Color.WHITE
	var kind: String = "hit"

var map: MapData
var router: EnemyRouter
var rng := RandomNumberGenerator.new()

var state: int = State.PREP
## 波间准备倒计时：-1 表示不限时（第一波之前）
var prep_left: float = -1.0
## 已为下一波选定的方案（预览和实际开波共用，避免提示与实际不符）
var next_plan_id: String = ""
## 预生成的下一波出怪队列（预览统计与开波共用同一份，保证一致）
var pending_queue: Array = []
var gold: int = Balance.START_GOLD
var lives: int = Balance.START_LIVES
var wave_index: int = 0          # 已完成的波数 = 当前波序号（0 起）
var time_elapsed: float = 0.0

var enemies: Array = []
var towers: Array = []
var bullets: Array = []
var effects: Array = []

var spawn_queue: Array = []      # {t, kind, gate}
var wave_clock: float = 0.0
var wave_running: bool = false
var current_plan: String = ""
var last_plan_id: String = ""     # 上一波用过的方案，避免连续重复
var last_plan_text: String = ""

var kills: int = 0
## 金币飘字 {pos, text, t}
var popups: Array = []
var built_count: int = 0
var peak_enemies: int = 0
var peak_bullets: int = 0
var decision_log: Array = []      # Agentia 每波的进攻决策记录
var sfx: Array = []               # 待播放音效事件（由视图层限流消费）

var _next_id: int = 1
var gate_use: Dictionary = {}    # 统计各出生口使用次数
## 漏怪记录，便于平衡分析
var leaks: Array = []

func _init(m: MapData = null, seed_value: int = 0) -> void:
	map = m if m else MapData.new()
	router = EnemyRouter.new(map)
	router.towers = towers
	if seed_value != 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	next_plan_id = StrategyAI.pick_plan(self, 0)
	_prepare_next_wave()

# =========================================================
# 建造 / 升级 / 卖出
# =========================================================
## 返回 {ok: bool, reason: String}
func can_build(cell: Vector2i, kind: String) -> Dictionary:
	if not map.in_bounds(cell):
		return {"ok": false, "reason": "超出地图"}
	if not map.is_buildable(cell):
		return {"ok": false, "reason": "此处是老厝屋顶，不可建塔"}
	if map.is_blocked(cell):
		return {"ok": false, "reason": "此处已有塔"}
	for e in enemies:
		if not e.alive:
			continue
		if e.cell == cell:
			return {"ok": false, "reason": "馋鬼正挡住这一格"}
		# 正跨入的下一格同样不能落塔，否则会把馋鬼压进塔里
		if e.path_idx + 1 < e.path.size() and e.path[e.path_idx + 1] == cell:
			return {"ok": false, "reason": "馋鬼正挡住这一格"}
	var cost: int = Balance.TOWERS[kind]["costs"][0]
	if gold < cost:
		return {"ok": false, "reason": "金币不足"}
	# 通路校验：临时封住，从主灯反向做一次连通性检查，
	# 三个出生口 + 所有场上馋鬼的当前格都必须仍能抵达主灯
	map.set_blocked(cell, true)
	var reached: Dictionary = router.probe_connectivity()
	var blocked_reason := ""
	for g in Balance.GATES:
		var gate: Vector2i = Balance.GATES[g]
		if not reached.has(gate):
			blocked_reason = "会封死" + _gate_name(g) + "通往主灯的路"
			break
	if blocked_reason == "":
		for e in enemies:
			if e.alive and not reached.has(e.cell):
				blocked_reason = "会把场上的馋鬼困死"
				break
	map.set_blocked(cell, false)
	if blocked_reason != "":
		return {"ok": false, "reason": blocked_reason}
	return {"ok": true, "reason": ""}

func build_tower(cell: Vector2i, kind: String) -> Dictionary:
	var check := can_build(cell, kind)
	if not check["ok"]:
		return check
	var cost: int = Balance.TOWERS[kind]["costs"][0]
	gold -= cost
	map.set_blocked(cell, true)
	var t := Tower.new()
	t.id = _next_id
	_next_id += 1
	t.kind = kind
	t.cell = cell
	t.pos = map.cell_to_world(cell)
	t.level = 1
	t.invested = cost
	towers.append(t)
	built_count += 1
	effects.append(_mk_effect(t.pos, 46.0, 0.4, Color(0.95, 0.85, 0.55), "build"))
	router.invalidate_all()
	rebuild_paths()
	return {"ok": true, "reason": "", "tower": t}

func tower_at(cell: Vector2i) -> Tower:
	for t in towers:
		if t.cell == cell:
			return t
	return null

func upgrade_cost(t: Tower) -> int:
	if t.level >= Balance.MAX_LEVEL:
		return -1
	return Balance.upgrade_price(t.kind, t.level)

func upgrade_tower(t: Tower) -> Dictionary:
	if t == null:
		return {"ok": false, "reason": "未选中塔"}
	if t.level >= Balance.MAX_LEVEL:
		return {"ok": false, "reason": "已满级"}
	var cost := upgrade_cost(t)
	if gold < cost:
		return {"ok": false, "reason": "金币不足"}
	gold -= cost
	t.invested += cost
	t.level += 1
	router.invalidate_fire()
	# 快怪会在进入下一格时判断是否改走低火力路线，这里不整体重算
	effects.append(_mk_effect(t.pos, 40.0, 0.35, Color(0.7, 0.9, 1.0), "upgrade"))
	return {"ok": true, "reason": ""}

func sell_value(t: Tower) -> int:
	return int(t.invested * Balance.SELL_RATIO)

func sell_tower(t: Tower) -> Dictionary:
	if t == null:
		return {"ok": false, "reason": "未选中塔"}
	if not (t in towers):
		return {"ok": false, "reason": "该塔已不存在"}
	gold += sell_value(t)
	map.set_blocked(t.cell, false)
	towers.erase(t)
	effects.append(_mk_effect(t.pos, 40.0, 0.35, Color(1.0, 0.75, 0.5), "sell"))
	router.invalidate_all()
	rebuild_paths()
	return {"ok": true, "reason": ""}

# =========================================================
# 波次
# =========================================================
func can_start_wave() -> bool:
	return state == State.PREP and wave_index < Balance.WAVES.size()

## 提前把下一波的出怪队列算好，预览和开波共用，数字不会对不上
func _prepare_next_wave() -> void:
	pending_queue.clear()
	if wave_index >= Balance.WAVES.size():
		return
	var wave: Dictionary = Balance.WAVES[wave_index]
	if next_plan_id == "" or not (next_plan_id in wave["plans"]):
		next_plan_id = wave["plans"][0]
	var keep: Array = spawn_queue
	spawn_queue = []
	_plan_spawns(wave, Balance.PLANS[next_plan_id])
	pending_queue = spawn_queue.duplicate()
	spawn_queue = keep

## 悬停传送门时的下一波提示（统计预生成队列，与实际开波完全一致）
func gate_preview_text(gate: String) -> String:
	if state != State.PREP or wave_index >= Balance.WAVES.size():
		return ""
	var n := 0
	var kinds: Dictionary = {}
	for item in pending_queue:
		if item["gate"] != gate:
			continue
		n += 1
		var k: String = item["kind"]
		kinds[k] = int(kinds.get(k, 0)) + 1
	if n <= 0:
		return "下一波此门不出怪 · 点击仍可立即开波"
	var names := {"mist": "角怪", "fast_mist": "黄鼬", "thick_mist": "野猪"}
	var parts: Array = []
	for k in kinds:
		parts.append("%s×%d" % [names.get(k, k), kinds[k]])
	return "下一波此门：%d 只（%s）· 点击立即开波" % [n, "、".join(parts)]

func start_wave(plan_id: String = "") -> bool:
	if state != State.PREP:
		return false
	if wave_index >= Balance.WAVES.size():
		return false
	var wave: Dictionary = Balance.WAVES[wave_index]
	last_plan_id = current_plan
	if plan_id == "":
		if next_plan_id != "" and next_plan_id in wave["plans"]:
			plan_id = next_plan_id
		else:
			plan_id = StrategyAI.pick_plan(self, wave_index)
	if not (plan_id in wave["plans"]):
		plan_id = wave["plans"][0]
	current_plan = plan_id
	last_plan_text = Balance.PLANS[plan_id]["name"]
	if plan_id == next_plan_id and not pending_queue.is_empty():
		spawn_queue = pending_queue.duplicate()
		pending_queue.clear()
	else:
		spawn_queue.clear()
		_plan_spawns(wave, Balance.PLANS[plan_id])
	wave_clock = 0.0
	wave_running = true
	state = State.PLAYING
	prep_left = -1.0
	return true

func _plan_spawns(wave: Dictionary, plan: Dictionary) -> void:
	var count: int = wave["count"]
	var gates: Dictionary = plan["gates"]
	var mix: Dictionary = plan["mix"]
	var gate_names := ["main", "left", "right"]
	var weights := [gates["main"], gates["left"], gates["right"]]
	var kinds: Array = []
	for i in count:
		var r := rng.randf()
		var acc := 0.0
		var picked := "mist"
		for k in ["mist", "fast_mist", "thick_mist"]:
			acc += float(mix[k])
			if r <= acc + 0.0001:
				picked = k
				break
		kinds.append(picked)
	if plan["order"] == "thick_first":
		kinds.sort_custom(func(a, b): return _order_rank(a, "thick_first") < _order_rank(b, "thick_first"))
	elif plan["order"] == "fast_first":
		kinds.sort_custom(func(a, b): return _order_rank(a, "fast_first") < _order_rank(b, "fast_first"))
	# 分批出怪：批内拉长到 0.34 秒一只，批与批之间留出喘息，避免一波怪糊成一坨
	var batches := clampi(int(ceil(float(count) / 8.0)), 4, 10)
	var per := int(ceil(float(count) / float(batches)))
	var idx := 0
	for b in batches:
		var gate := _weighted_gate(weights, gate_names)
		for j in per:
			if idx >= kinds.size():
				break
			var t := float(b) * 2.35 + float(j) * 0.34
			spawn_queue.append({"t": t, "kind": kinds[idx], "gate": gate})
			idx += 1

func _order_rank(kind: String, order: String) -> int:
	if order == "thick_first":
		match kind:
			"thick_mist": return 0
			"mist": return 1
			_: return 2
	else:
		match kind:
			"fast_mist": return 0
			"mist": return 1
			_: return 2

func _weighted_gate(weights: Array, names: Array) -> String:
	var total := 0.0
	for w in weights:
		total += w
	var r := rng.randf() * total
	var acc := 0.0
	for i in weights.size():
		acc += weights[i]
		if r <= acc:
			return names[i]
	return "main"

# =========================================================
# 主循环
# =========================================================
func step(dt: float) -> void:
	if state == State.PREP and prep_left > 0.0:
		prep_left = maxf(0.0, prep_left - dt)
		if prep_left <= 0.0:
			start_wave()
	if state != State.PLAYING:
		return
	router.begin_tick()
	time_elapsed += dt
	wave_clock += dt
	_update_spawner()
	_refresh_slow()
	_move_enemies(dt)
	_update_towers(dt)
	_update_bullets(dt)
	_update_effects(dt)
	_cleanup()
	_track_peaks()
	_check_end()
	router.end_tick()

func _update_spawner() -> void:
	while spawn_queue.size() > 0 and spawn_queue[0]["t"] <= wave_clock:
		var s: Dictionary = spawn_queue.pop_front()
		_spawn_enemy(s["kind"], s["gate"])

func _spawn_enemy(kind: String, gate: String) -> void:
	var def: Dictionary = Balance.ENEMIES[kind]
	var wave: Dictionary = Balance.WAVES[mini(wave_index, Balance.WAVES.size() - 1)]
	var e := Enemy.new()
	e.id = _next_id
	_next_id += 1
	e.kind = kind
	e.max_hp = float(def["hp"]) * float(wave["hp"])
	e.hp = e.max_hp
	e.speed = float(def["speed"]) * float(wave["speed"])
	e.radius = float(def["radius"])
	e.reward = int(def["reward"])
	e.life_damage = int(def["damage_to_life"])
	var gate_cell: Vector2i = Balance.GATES[gate]
	e.pos = map.cell_to_world(gate_cell)
	e.cell = gate_cell
	e.side = gate
	var route: Dictionary = router.path_for(kind, gate_cell, gate)
	e.path = route["path"]
	if e.path.size() < 2:
		# 极端情况下退回 AStar，保证馋鬼仍可行动
		e.path = map.find_path(gate_cell, Balance.GOAL_CELL)
	e.path_idx = 0
	e.topo_ver = router.topo_version
	e.fire_ver = router.fire_version
	e.wobble = rng.randf() * TAU
	enemies.append(e)
	gate_use[gate] = int(gate_use.get(gate, 0)) + 1

func _move_enemies(dt: float) -> void:
	for e in enemies:
		if not e.alive:
			continue
		if e.flash > 0.0:
			e.flash -= dt
		e.wobble += dt * 1.0
		# 减速由 _refresh_slow 每帧写入 slow_factor（多茶圈只取最强）
		var spd: float = e.speed * e.slow_factor
		var move: float = spd * dt
		var guard := 0
		var prev_x: float = e.pos.x
		var prev_idx: int = e.path_idx
		while move > 0.0 and e.path_idx < e.path.size() - 1 and guard < 8:
			guard += 1
			var nxt: Vector2 = map.cell_to_world(e.path[e.path_idx + 1])
			var d: float = e.pos.distance_to(nxt)
			if move >= d:
				e.pos = nxt
				move -= d
				e.path_idx += 1
			else:
				e.pos = e.pos.move_toward(nxt, move)
				move = 0.0
		if absf(e.pos.x - prev_x) > 0.05:
			e.facing = 1 if e.pos.x > prev_x else -1
		e.cell = map.world_to_cell(e.pos)
		if e.path_idx != prev_idx:
			_maybe_reroute(e, prev_idx)
		if e.path_idx >= e.path.size() - 1 and e.path.size() > 0:
			if e.pos.distance_to(map.cell_to_world(Balance.GOAL_CELL)) < Balance.CELL * 0.55:
				_on_enemy_reached(e)

func _on_enemy_reached(e: Enemy) -> void:
	e.alive = false
	_drop_locks_on(e)
	lives -= e.life_damage
	leaks.append({"kind": e.kind, "wave": wave_index, "hp_left": e.hp})
	effects.append(_mk_effect(map.cell_to_world(Balance.GOAL_CELL), 70.0, 0.5, Color(1.0, 0.35, 0.3), "leak"))
	if sfx.size() < 32:
		sfx.append("leak")

func _update_towers(dt: float) -> void:
	_refresh_slow()
	for t in towers:
		if t.fire_flash > 0.0:
			t.fire_flash -= dt
		if t.kind == "tea":
			continue                       # 茶摊只减速、不造成伤害
		t.cooldown -= dt
		if t.cooldown > 0.0:
			continue
		var target := _find_target(t)
		if target == null:
			continue
		t.cooldown = Balance.tower_stat(t.kind, t.level, "interval")
		t.fire_flash = 0.12
		t.aim = (target.pos - t.pos).angle()
		_fire(t, target)

## 每帧重算茶香覆盖：同一只怪只吃最强的那一档减速
func _refresh_slow() -> void:
	var tea_towers: Array = []
	var ranges: Array = []
	var rates: Array = []
	for t in towers:
		if t.kind == "tea":
			tea_towers.append(t)
			ranges.append(Balance.tower_stat("tea", t.level, "range"))
			rates.append(Balance.tower_stat("tea", t.level, "slow_rate"))
	for e in enemies:
		if not e.alive:
			continue
		e.slow_sources.clear()
		var best := 0.0
		for i in tea_towers.size():
			var t: Tower = tea_towers[i]
			var rr: float = ranges[i]
			if t.pos.distance_squared_to(e.pos) <= rr * rr:
				e.slow_sources[t.id] = rates[i]
				best = maxf(best, rates[i])
		e.slow_factor = 1.0 - best

func _enemy_by_id(id: int) -> Enemy:
	for e in enemies:
		if e.id == id:
			return e
	return null

func _clear_lock(t: Tower) -> void:
	if t.lock_id >= 0:
		var e := _enemy_by_id(t.lock_id)
		if e != null:
			e.lacquer_marks.erase(t.id)
	t.lock_id = -1
	t.lacquer_hits = 0

## 目标死亡 / 抵达终点：所有锁定它的漆铺清零
func _drop_locks_on(e: Enemy) -> void:
	for t in towers:
		if t.kind == "lacquer" and t.lock_id == e.id:
			t.lock_id = -1
			t.lacquer_hits = 0
	e.lacquer_marks.clear()

func _find_target(t: Tower) -> Enemy:
	var r := Balance.tower_stat(t.kind, t.level, "range")
	var r2 := r * r
	if t.kind == "lacquer":
		# 已锁定：只要目标还活着且仍在射程内就继续打
		if t.lock_id >= 0:
			var locked := _enemy_by_id(t.lock_id)
			if locked != null and locked.alive and t.pos.distance_squared_to(locked.pos) <= r2:
				return locked
			_clear_lock(t)
		# 重新锁定射程内当前生命值最高的
		var heaviest: Enemy = null
		for e in enemies:
			if not e.alive:
				continue
			if t.pos.distance_squared_to(e.pos) > r2:
				continue
			if heaviest == null or e.hp > heaviest.hp:
				heaviest = e
		if heaviest != null:
			t.lock_id = heaviest.id
			t.lacquer_hits = 0
			heaviest.lacquer_marks.erase(t.id)
		else:
			t.lacquer_hits = 0
		return heaviest
	# 花灯：按"沿当前可走路线还剩多少步"挑，最接近鱼丸摊的先打
	# 但会跳过已经被足够子弹锁定的目标，避免 8 座塔同时轰一只 30 血的黄鼬
	var busy: Dictionary = {}
	for b in bullets:
		if b.alive and b.target != null and b.target.alive:
			busy[b.target.id] = int(busy.get(b.target.id, 0)) + 1
	var pick: Enemy = null
	var best_left := 1.0e9
	var fallback: Enemy = null
	var fallback_left := 1.0e9
	for e in enemies:
		if not e.alive:
			continue
		if t.pos.distance_squared_to(e.pos) > r2:
			continue
		var left: int = e.path.size() - 1 - maxi(e.path_idx, 0)
		if float(left) < fallback_left:
			fallback_left = float(left)
			fallback = e
		if int(busy.get(e.id, 0)) >= 2:
			continue
		if float(left) < best_left:
			best_left = float(left)
			pick = e
	return pick if pick != null else fallback

func _fire(t: Tower, target: Enemy) -> void:
	if t.kind == "lacquer":
		_lacquer_hit(t, target)
		return
	var b := Bullet.new()
	b.pos = t.pos
	b.target = target
	b.last_pos = target.pos
	b.owner_tower = t
	b.speed = Balance.tower_stat(t.kind, t.level, "proj_speed")
	b.damage = Balance.tower_stat(t.kind, t.level, "damage")
	b.kind = "single"
	b.color = Balance.TOWERS[t.kind]["color"]
	bullets.append(b)
	if sfx.size() < 48:
		sfx.append("shot")

## 漆铺一击：第 1/2 击留漆纹，第 3 击开花打出重击
func _lacquer_hit(t: Tower, target: Enemy) -> void:
	var idx: int = clampi(t.lacquer_hits, 0, 2)
	var dmg := Balance.tower_hit("lacquer", t.level, idx)
	t.lacquer_hits += 1
	target.lacquer_marks[t.id] = t.lacquer_hits
	t.total_damage += _damage(target, dmg)
	effects.append(_mk_effect(target.pos, 18.0, 0.22, Color(0.95, 0.45, 0.35), "lacquer_stroke"))
	if t.lacquer_hits >= 3:
		effects.append(_mk_effect(target.pos, 46.0, 0.42, Color(1.0, 0.6, 0.42), "lacquer_bloom"))
		target.lacquer_marks.erase(t.id)
		t.lacquer_hits = 0
		_push_sfx("boom")
	else:
		_push_sfx("hit")

func _update_bullets(dt: float) -> void:
	for b in bullets:
		if not b.alive:
			continue
		b.age += dt
		if b.target != null and b.target.alive:
			b.last_pos = b.target.pos
		var dir: Vector2 = b.last_pos - b.pos
		var d: float = dir.length()
		if d <= b.speed * dt + 6.0:
			b.pos = b.last_pos
			_impact(b)
			b.alive = false
		else:
			b.pos += dir.normalized() * b.speed * dt
		if b.age > 3.0:
			b.alive = false

func _impact(b: Bullet) -> void:
	if b.target != null and b.target.alive:
		var dealt: float = _damage(b.target, b.damage)
		if b.owner_tower != null and is_instance_valid(b.owner_tower):
			b.owner_tower.total_damage += dealt
	effects.append(_mk_effect(b.pos, 16.0, 0.18, b.color, "hit"))
	_push_sfx("hit")

func _push_sfx(n: String) -> void:
	if sfx.size() < 48:
		sfx.append(n)

## 返回实际扣掉的血量（不超过目标剩余血量）。
## 记伤必须用这个返回值：怪只剩 5 血而塔打 47 时，那 42 点溢出没有真的打出去，
## 记进 total_damage 会让塔的累计伤害超过全场敌人总血量。
func _damage(e: Enemy, amount: float) -> float:
	if not e.alive:
		return 0.0
	var dealt: float = minf(amount, e.hp)
	e.hp -= amount
	e.flash = 0.1
	if e.hp <= 0.0:
		e.alive = false
		kills += 1
		_drop_locks_on(e)
		gold += e.reward
		popups.append({"pos": e.pos + Vector2(0, -e.radius - 4.0), "text": "+%d" % e.reward, "t": 0.0})
		effects.append(_mk_effect(e.pos, e.radius * 2.2, 0.32, Color(0.75, 0.85, 1.0), "pop"))
		_push_sfx("pop")
	return dealt

func _update_effects(dt: float) -> void:
	for fx in effects:
		fx.t += dt
	for p in popups:
		p["t"] += dt
	popups = popups.filter(func(p): return p["t"] < 0.9)

func _cleanup() -> void:
	enemies = enemies.filter(func(e): return e.alive)
	bullets = bullets.filter(func(b): return b.alive)
	effects = effects.filter(func(f): return f.t < f.dur)

func _track_peaks() -> void:
	peak_enemies = maxi(peak_enemies, enemies.size())
	peak_bullets = maxi(peak_bullets, bullets.size())

func _check_end() -> void:
	if lives <= 0:
		lives = 0
		state = State.DEFEAT
		wave_running = false
		bullets.clear()
		effects.clear()
		return
	# 还要等子弹和爆炸特效播完，否则结算时画面上会留着最后一发
	if wave_running and spawn_queue.is_empty() and enemies.is_empty() and bullets.is_empty() and effects.is_empty():
		wave_running = false
		wave_index += 1
		if wave_index >= Balance.WAVES.size():
			state = State.VICTORY
			bullets.clear()
			effects.clear()
		else:
			state = State.PREP
			prep_left = Balance.PREP_TIME
			next_plan_id = StrategyAI.pick_plan(self, wave_index)
			_prepare_next_wave()

## 建/卖塔后让场上所有馋鬼从当前位置重新寻路
func rebuild_paths() -> void:
	for e in enemies:
		if not e.alive:
			continue
		var route: Dictionary = router.path_for(e.kind, e.cell, e.side)
		var p: Array = route["path"]
		if p.size() > 1:
			e.path = p
			e.path_idx = 0
		e.topo_ver = router.topo_version
		e.fire_ver = router.fire_version

## 进入新格时判断是否换路：通行网格变了就强制重算；
## 只是火力变了（升级/新建塔），快怪在新路线明显更优时才切换，避免来回掉头
func _maybe_reroute(e: Enemy, prev_idx: int) -> void:
	router.stats["enter"] = int(router.stats["enter"]) + 1
	if e.topo_ver != router.topo_version:
		_apply_route(e, true, prev_idx)
		return
	if e.kind == "fast_mist" and e.fire_ver != router.fire_version:
		router.stats["recheck"] = int(router.stats["recheck"]) + 1
		_apply_route(e, false, prev_idx)

func _apply_route(e: Enemy, forced: bool, prev_idx: int) -> void:
	var route: Dictionary = router.path_for(e.kind, e.cell, e.side)
	var p: Array = route["path"]
	if p.size() < 2:
		e.topo_ver = router.topo_version
		e.fire_ver = router.fire_version
		return
	if not forced:
		var old_score: float = router.score_remaining(e.path, e.path_idx, e.kind)
		# 至少 15% 收益才换，且不允许立刻掉头回上一格
		if float(route["score"]) >= old_score * 0.85:
			e.fire_ver = router.fire_version
			return
		if prev_idx > 0 and prev_idx < e.path.size() and p.size() > 1 and p[1] == e.path[prev_idx - 1]:
			e.fire_ver = router.fire_version
			return
		router.stats["reroute"] = int(router.stats["reroute"]) + 1
	e.path = p
	e.path_idx = 0
	e.topo_ver = router.topo_version
	e.fire_ver = router.fire_version

func _mk_effect(pos: Vector2, radius: float, dur: float, color: Color, kind: String) -> Effect:
	var fx := Effect.new()
	fx.pos = pos
	fx.radius = radius
	fx.dur = dur
	fx.color = color
	fx.kind = kind
	return fx

func _gate_name(g: String) -> String:
	match g:
		"main": return "南后街"
		"left": return "左坊巷"
		"right": return "右坊巷"
	return g

# =========================================================
# 给 AI / UI 用的快照
# =========================================================
func snapshot() -> Dictionary:
	var tinfo: Array = []
	for t in towers:
		tinfo.append({
			"kind": t.kind, "cell": [t.cell.x, t.cell.y],
			"level": t.level, "range": Balance.tower_stat(t.kind, t.level, "range"),
		})
	return {
		"wave": wave_index,
		"gold": gold,
		"lives": lives,
		"towers": tinfo,
		"enemies": enemies.size(),
		"bullets": bullets.size(),
		"kills": kills,
	}
