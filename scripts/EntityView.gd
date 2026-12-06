class_name EntityView
extends Node2D
## 动态实体层：摊位塔、馋嘴小妖、鱼丸、子弹、特效
## 角色/建筑来自素材包 assets/art2（4 帧走路动画、96px 摊位、128px 鱼丸摊）

var sim: Sim
var font: Font
var _t := 0.0

var tex_enemy: Dictionary = {}
var tex_tower: Dictionary = {}
var tex_goal: Texture2D

const FRAME := 64.0
const ENEMY_DRAW := 90.0
const TOWER_DRAW := 70.0
const GOAL_DRAW := 148.0

func setup(s: Sim, f: Font) -> void:
	sim = s
	font = f
	tex_enemy = {
		"mist": load("res://assets/art2/enemies/imp_walk.png"),
		"fast_mist": load("res://assets/art2/enemies/weasel_walk.png"),
		"thick_mist": load("res://assets/art2/enemies/boar_walk.png"),
	}
	tex_tower = {
		"lantern": load("res://assets/art2/stalls/lantern.png"),
		"tea": load("res://assets/art2/stalls/jasmine.png"),
		"lacquer": load("res://assets/art2/stalls/lacquer.png"),
	}
	tex_goal = load("res://assets/art2/stalls/fishball.png")

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	if sim == null:
		return
	_draw_goal()
	for t in sim.towers:
		_draw_tower(t)
	for e in sim.enemies:
		_draw_enemy(e)
	for b in sim.bullets:
		_draw_bullet(b)
	for fx in sim.effects:
		_draw_effect(fx)
	_draw_popups()

func _draw_popups() -> void:
	if font == null:
		return
	for p in sim.popups:
		var t: float = p["t"]
		var a: float = clampf(1.0 - t / 0.9, 0.0, 1.0)
		var pos: Vector2 = p["pos"] + Vector2(0, -t * 52.0)
		var txt: String = p["text"]
		var fs := 22
		var w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := pos - Vector2(w * 0.5, 0.0)
		draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0.12, 0.07, 0.0, a * 0.85))
		draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.84, 0.32, a))

# ---------------- 依伯鱼丸摊 ----------------
func _draw_goal() -> void:
	# 判定点在格子中心；把整摊下移，让鱼丸锅正好落在判定点上
	var c: Vector2 = sim.map.cell_to_world(Balance.GOAL_CELL) + Vector2(0, 64.0)
	var pulse := 0.5 + 0.5 * sin(_t * 1.8)
	for i in 5:
		draw_circle(c + Vector2(0, -34), 56.0 + i * 14.0 + pulse * 4.0,
			Color(1.0, 0.74, 0.34, 0.020 + 0.008 * (4 - i)))
	if tex_goal != null:
		var r := Rect2(c - Vector2(GOAL_DRAW * 0.5, GOAL_DRAW - 24.0), Vector2(GOAL_DRAW, GOAL_DRAW))
		draw_texture_rect(tex_goal, r, false)
	# 锅里剩余鱼丸（覆盖原图锅内的静态鱼丸，按剩余命数显示）
	var pan_center := c + Vector2(0, -GOAL_DRAW + 24.0 + GOAL_DRAW * 0.40)
	var total: int = Balance.START_LIVES
	var shown: int = clampi(sim.lives, 0, total)
	# 汤面
	draw_set_transform(pan_center, 0.0, Vector2(1.0, 0.40))
	draw_circle(Vector2.ZERO, GOAL_DRAW * 0.335, Color(0.85, 0.74, 0.52))
	draw_circle(Vector2.ZERO, GOAL_DRAW * 0.315, Color(0.93, 0.85, 0.66))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 鱼丸
	for i in shown:
		var p := _ball_pos(i, total) * GOAL_DRAW
		draw_circle(pan_center + p + Vector2(0, 2), 5.2, Color(0.55, 0.48, 0.40, 0.65))
		draw_circle(pan_center + p, 5.0, Color(1.0, 0.99, 0.95))
		draw_circle(pan_center + p + Vector2(-1.3, -1.6), 1.7, Color(1, 1, 1, 0.95))
	if font != null:
		draw_string(font, c + Vector2(-52, -GOAL_DRAW + 30.0), "依伯鱼丸",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(1.0, 0.90, 0.66))

func _ball_pos(i: int, total: int) -> Vector2:
	var inner := 7
	var y_scale := 0.30
	if i < inner:
		var a := TAU * float(i) / float(inner) + 0.3
		return Vector2(cos(a) * 0.085, sin(a) * 0.085 * y_scale)
	var k := i - inner
	var n := maxi(1, total - inner)
	var a2 := TAU * float(k) / float(n) - 0.15
	return Vector2(cos(a2) * 0.155, sin(a2) * 0.155 * y_scale)

# ---------------- 摊位塔 ----------------
func _draw_tower(t) -> void:
	var c: Vector2 = t.pos
	draw_circle(c + Vector2(0, 16), 18.0, Color(0, 0, 0, 0.28))
	var tex: Texture2D = tex_tower.get(t.kind, null)
	if tex != null:
		var r := Rect2(c - Vector2(TOWER_DRAW * 0.5, TOWER_DRAW - 18.0), Vector2(TOWER_DRAW, TOWER_DRAW))
		draw_texture_rect(tex, r, false)
	if t.level > 1 and font != null:
		var s := "★".repeat(t.level - 1)
		draw_string(font, c + Vector2(-18, 26), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14,
			Color(1.0, 0.86, 0.42))
	if t.fire_flash > 0.0:
		draw_circle(c + Vector2(cos(t.aim), sin(t.aim)) * 20.0, 5.0 + t.fire_flash * 22.0,
			Color(1.0, 0.92, 0.70, t.fire_flash * 2.0))

# ---------------- 敌人：4 帧走路 ----------------
func _draw_enemy(e) -> void:
	var sheet: Texture2D = tex_enemy.get(e.kind, null)
	if sheet == null:
		return
	var fps := 7.0
	match e.kind:
		"fast_mist": fps = 11.0
		"thick_mist": fps = 5.0
	var frame := int(floor(e.wobble * fps)) % 4
	var region := Rect2(frame * FRAME, 0, FRAME, FRAME)
	var size: float = ENEMY_DRAW * (e.radius / 15.0)
	var c: Vector2 = e.pos + Vector2(0, sin(e.wobble * 6.0) * 1.5)
	var r := Rect2(c - Vector2(size * 0.5, size * 0.62), Vector2(size, size))
	var mod := Color.WHITE
	if e.flash > 0.0:
		mod = Color(1.0 + e.flash * 4.0, 1.0 + e.flash * 4.0, 1.0 + e.flash * 4.0, 1.0)
	elif e.slow_timer > 0.0:
		mod = Color(0.72, 1.0, 0.96)
	# 按移动方向翻转（素材原朝向为右）
	if e.facing < 0:
		draw_set_transform(c, 0.0, Vector2(-1, 1))
		draw_texture_rect_region(sheet,
			Rect2(Vector2(-size * 0.5, -size * 0.62), Vector2(size, size)), region, mod)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_texture_rect_region(sheet, r, region, mod)
	if e.slow_timer > 0.0:
		draw_arc(e.pos + Vector2(0, e.radius * 0.9), e.radius * 1.05, 0, TAU, 18,
			Color(0.55, 0.95, 0.82, 0.55), 2.4)
	var p := clampf(e.hp / maxf(1.0, e.max_hp), 0.0, 1.0)
	if p < 0.999:
		var w: float = e.radius * 2.0
		var bar := Rect2(c + Vector2(-w * 0.5, -e.radius - 22.0), Vector2(w, 4.5))
		draw_rect(bar, Color(0.06, 0.05, 0.07, 0.9), true)
		var fill := Color(0.36, 0.88, 0.52) if p > 0.55 else (Color(0.98, 0.78, 0.28) if p > 0.25 else Color(0.95, 0.30, 0.26))
		draw_rect(Rect2(bar.position, Vector2(w * p, 4.5)), fill, true)
		draw_rect(bar, Color(0, 0, 0, 0.35), false, 1.0)

# ---------------- 子弹 ----------------
func _draw_bullet(b) -> void:
	var c: Vector2 = b.pos
	var disc := Textures.disc()
	match b.kind:
		"slow":
			draw_texture_rect(disc, Rect2(c - Vector2(10, 10), Vector2(20, 20)), false,
				Color(b.color.r, b.color.g, b.color.b, 0.28))
			draw_texture_rect(disc, Rect2(c - Vector2(4.5, 4.5), Vector2(9, 9)), false, b.color)
		"splash":
			draw_texture_rect(disc, Rect2(c - Vector2(9, 9), Vector2(18, 18)), false,
				Color(0.98, 0.45, 0.30, 0.95))
			draw_texture_rect(disc, Rect2(c - Vector2(4, 4), Vector2(8, 8)), false,
				Color(1.0, 0.82, 0.45))
		_:
			var dir: Vector2 = b.last_pos - b.pos
			if dir.length() > 1.0:
				dir = dir.normalized()
				draw_line(c - dir * 16.0, c, Color(1.0, 0.80, 0.42, 0.35), 3.0)
			draw_texture_rect(disc, Rect2(c - Vector2(9, 9), Vector2(18, 18)), false,
				Color(1.0, 0.82, 0.45, 0.28))
			draw_texture_rect(disc, Rect2(c - Vector2(4, 4), Vector2(8, 8)), false,
				Color(1.0, 0.96, 0.80))

# ---------------- 特效 ----------------
func _draw_effect(fx) -> void:
	var k: float = clampf(fx.t / fx.dur, 0.0, 1.0)
	var a: float = (1.0 - k) * 0.85
	match fx.kind:
		"splash":
			draw_circle(fx.pos, fx.radius * (0.5 + k * 0.7), Color(fx.color.r, fx.color.g, fx.color.b, a * 0.28))
			draw_arc(fx.pos, fx.radius * (0.5 + k * 0.7), 0, TAU, 28,
				Color(fx.color.r, fx.color.g, fx.color.b, a), 3.0)
		"pop":
			draw_circle(fx.pos, fx.radius * k, Color(fx.color.r, fx.color.g, fx.color.b, a * 0.4))
			for i in 6:
				var ang := TAU * i / 6.0 + k
				draw_circle(fx.pos + Vector2(cos(ang), sin(ang)) * fx.radius * k * 0.9,
					3.0 * (1.0 - k) + 1.0, Color(fx.color.r, fx.color.g, fx.color.b, a))
		"leak":
			draw_arc(fx.pos, 20.0 + k * fx.radius, 0, TAU, 28, Color(1.0, 0.30, 0.25, a), 4.0)
			draw_circle(fx.pos, 14.0 * (1.0 - k * 0.5), Color(1.0, 0.25, 0.2, a * 0.25))
		"build", "upgrade", "sell":
			draw_arc(fx.pos, fx.radius * k, 0, TAU, 22, Color(fx.color.r, fx.color.g, fx.color.b, a), 3.0)
		_:
			draw_circle(fx.pos, 5.0 + k * 8.0, Color(fx.color.r, fx.color.g, fx.color.b, a))
			draw_line(fx.pos + Vector2(-6, 0), fx.pos + Vector2(6, 0), Color(1, 1, 0.9, a), 1.6)
			draw_line(fx.pos + Vector2(0, -6), fx.pos + Vector2(0, 6), Color(1, 1, 0.9, a), 1.6)
