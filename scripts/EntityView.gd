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
## 战斗特效素材（来自 tower_fx 包）：名称 → {tex, frames, fps, fw, fh}
var tex_fx: Dictionary = {}
## 当前选中的塔（用来画茶圈范围）
var selected_tower = null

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
		"lantern": load("res://tower_fx/tower_lantern.png"),
		"tea": load("res://tower_fx/tower_jasmine.png"),
		"lacquer": load("res://tower_fx/tower_lacquer.png"),
	}
	tex_goal = load("res://assets/art2/stalls/fishball.png")
	# 单行横排的动画图：记录单帧尺寸、帧数、播放帧率
	tex_fx = {
		"tea_ring": {"tex": load("res://tower_fx/tea_ring.png"), "frames": 12, "fps": 8.0, "fw": 200, "fh": 200},
		"tea_source": {"tex": load("res://tower_fx/tea_source.png"), "frames": 12, "fps": 8.0, "fw": 48, "fh": 48},
		"tea_slow": {"tex": load("res://tower_fx/tea_slow.png"), "frames": 12, "fps": 8.0, "fw": 38, "fh": 22},
		"lacquer_one": {"tex": load("res://tower_fx/lacquer_one.png"), "frames": 1, "fps": 1.0, "fw": 32, "fh": 28},
		"lacquer_two": {"tex": load("res://tower_fx/lacquer_two.png"), "frames": 1, "fps": 1.0, "fw": 32, "fh": 28},
		"lacquer_bloom": {"tex": load("res://tower_fx/lacquer_bloom.png"), "frames": 8, "fps": 16.0, "fw": 48, "fh": 48},
		"lacquer_stroke": {"tex": load("res://tower_fx/lacquer_stroke.png"), "frames": 4, "fps": 20.0, "fw": 36, "fh": 30},
		"lantern_bolt": {"tex": load("res://tower_fx/lantern_bolt.png"), "frames": 4, "fps": 12.0, "fw": 24, "fh": 18},
		"lantern_hit": {"tex": load("res://tower_fx/lantern_hit.png"), "frames": 6, "fps": 18.0, "fw": 32, "fh": 32},
	}

## 画单行动画图的一帧。loop=false 时播完停在最后一帧。
func _fx(name: String, center: Vector2, t: float, loop: bool, scale: float = 1.0,
		modulate: Color = Color.WHITE, rot: float = 0.0, dur: float = -1.0) -> void:
	var d: Dictionary = tex_fx.get(name, {})
	if d.is_empty():
		return
	var tex: Texture2D = d["tex"]
	if tex == null:
		return
	var frames: int = d["frames"]
	var fw: int = d["fw"]
	var fh: int = d["fh"]
	var fps: float = d["fps"]
	# 一次性动画可以用外层给的 dur 反推帧率，保证与效果生命周期对齐
	var rate := fps
	if not loop and dur > 0.0 and frames > 1:
		rate = float(frames) / dur
	var idx := int(t * rate)
	if loop:
		idx = idx % frames
	else:
		idx = mini(idx, frames - 1)
	var src := Rect2(idx * fw, 0, fw, fh)
	var w: float = fw * scale
	var h: float = fh * scale
	var dst := Rect2(-w * 0.5, -h * 0.5, w, h)
	if absf(rot) > 0.0001:
		draw_set_transform(center, rot, Vector2.ONE)
		draw_texture_rect_region(tex, dst, src, modulate)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_texture_rect_region(tex, Rect2(center + dst.position, Vector2(w, h)), src, modulate)

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	if sim == null:
		return
	_draw_goal()
	# 茶圈画在地砖之上、摊位与怪物之下
	_draw_tea_ring()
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
## 茶圈常驻显示：只要茶摊还在，就一直看得到它罩住多大范围；
## 选中的那座加亮。圈内被减速的怪脚底会挂茶叶（见 _draw_enemy）。
## tea_ring 素材外圈设计半径 96px，所以缩放比 = 实际范围像素 ÷ 96。
func _draw_tea_ring() -> void:
	for t in sim.towers:
		if t.kind != "tea":
			continue
		var r: float = Balance.tower_stat("tea", t.level, "range")
		var sc: float = r / 96.0
		var is_sel: bool = (t == selected_tower)
		var alpha: float = 0.78 if is_sel else 0.42
		# 相位按塔 id 错开，几座茶摊同时在场时不会整齐地一起转
		_fx("tea_ring", t.pos, _t + float(t.id) * 0.37, true, sc, Color(1, 1, 1, alpha))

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
	# 茶摊：壶嘴上方循环飘出茶叶（素材本身很小，放大才看得清）
	if t.kind == "tea":
		_fx("tea_source", c + Vector2(4, -36), _t + float(t.id) * 0.7, true, 2.2,
			Color(1, 1, 1, 0.95))
	if t.fire_flash > 0.0:
		draw_circle(c + Vector2(cos(t.aim), sin(t.aim)) * 20.0, 5.0 + t.fire_flash * 22.0,
			Color(1.0, 0.92, 0.70, t.fire_flash * 2.0))

# ---------------- 敌人：4 帧走路 ----------------
func _draw_enemy(e) -> void:
	var sheet: Texture2D = tex_enemy.get(e.kind, null)
	if sheet == null:
		return
	# 被减速：脚底铺一层浅蓝光晕（用预渲染贴图，避免 draw_circle 逐只三角化）
	if e.slow_factor < 0.999 and e.flash <= 0.0:
		var glow: float = e.radius * 1.9
		draw_texture_rect(Textures.blob(),
			Rect2(e.pos + Vector2(0, e.radius * 0.35) - Vector2(glow, glow) * 0.5, Vector2(glow, glow)),
			false, Color(0.40, 0.76, 1.0, 0.52))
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
	elif e.slow_factor < 0.999:
		# 被减速：整体染成浅蓝，和"只是走过去了"明显区分
		mod = Color(0.52, 0.82, 1.0)
	# 按移动方向翻转（素材原朝向为右）
	if e.facing < 0:
		draw_set_transform(c, 0.0, Vector2(-1, 1))
		draw_texture_rect_region(sheet,
			Rect2(Vector2(-size * 0.5, -size * 0.62), Vector2(size, size)), region, mod)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		draw_texture_rect_region(sheet, r, region, mod)
	if e.slow_factor < 0.999:
		pass  # 减速光晕统一在函数开头绘制（sprite 之下），这里不重复画
	# 漆纹：按该怪身上最高层数，在头顶显示一道或两道朱漆
	var marks: int = 0
	for k in e.lacquer_marks:
		marks = maxi(marks, int(e.lacquer_marks[k]))
	if marks >= 2:
		_fx("lacquer_two", c + Vector2(0, -e.radius - 34.0), 0.0, false, 1.0)
	elif marks == 1:
		_fx("lacquer_one", c + Vector2(0, -e.radius - 34.0), 0.0, false, 1.0)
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
		"single":
			# 灯火：原图朝右，按飞行方向旋转，循环播放
			var dir: Vector2 = (b.last_pos - b.pos).normalized()
			_fx("lantern_bolt", c, _t + float(b.damage), true, 1.0, Color.WHITE, dir.angle())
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
		"hit":
			# 灯火命中：播一次闪光
			_fx("lantern_hit", fx.pos, fx.t, false, 1.0, Color(1, 1, 1, 1.0 - k * 0.4), 0.0, fx.dur)
		"lacquer_stroke":
			# 笔锋掠过
			_fx("lacquer_stroke", fx.pos + Vector2(0, -18), fx.t, false, 1.0,
				Color(1, 1, 1, 1.0 - k * 0.3), 0.0, fx.dur)
		"lacquer_bloom":
			# 第三击漆花绽放
			_fx("lacquer_bloom", fx.pos + Vector2(0, -18), fx.t, false, 1.0,
				Color(1, 1, 1, 1.0 - k * 0.25), 0.0, fx.dur)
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
