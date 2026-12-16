class_name UIRoot
extends CanvasLayer
## 全部界面：顶部 HUD / 底部状态条 / 建造菜单 / 塔面板 / 结算面板 / 提示

signal build_requested(kind: String)
signal upgrade_requested
signal sell_requested
signal next_wave_requested
signal restart_requested
signal speed_toggle_requested
signal pause_requested
signal resume_requested
signal music_volume_changed(v: float)
signal sfx_volume_changed(v: float)
## 路线预览提示条被点击：切换到下一个入口
signal route_tip_clicked
signal speed_selected(x: int)
signal quit_requested
signal start_requested
signal enter_battle_requested
signal home_requested
signal replay_requested
signal retry_requested
signal back_home_requested

var main
var font: Font

var root: Control
# 主菜单
var menu_root: Control
var opening_layer: Control
var victory_layer: Control
var victory_stats: Label
var defeat_layer: Control
var defeat_stats: Label
var menu_title: TextureRect
var menu_buttons: Array = []
var guide_layer: Control
var guide_dim: ColorRect
var guide_panel: TextureRect
var guide_buttons: Array = []
var guide_tab: int = 0
var controls_layer: Control
## 从主菜单打开设置时隐藏「重新开始」和「退出」
var settings_from_menu := false
var btn_restart: Button
var _build_hint_shown := false
## 显示分辨率档位索引（0=720p 1=900p 2=1080p 3=屏幕）
var res_index := 2
var btn_res: Button
var lbl_res: Label
## 窗口模式：0=窗口 1=无边框 2=全屏
var window_mode_index := 1
var btn_mode: Button
var lbl_mode: Label
const WIN_LABELS := ["窗口", "无边框", "全屏"]
signal window_mode_selected(idx: int)
signal resolution_selected(idx: int)
const MENU_DIR := "res://assets/ui/menu/"
const GUIDE_TABS := ["guide_play.png", "guide_stalls.png", "guide_enemies.png"]
# guide 面板内的热区（相对面板左上角）
const GUIDE_HOTSPOTS := [
	Rect2(49, 151, 390, 64),
	Rect2(444, 151, 390, 64),
	Rect2(839, 151, 390, 64),
	Rect2(1000, 659, 228, 56),
]
var lbl_lives: Label
var lbl_gold: Label
var lbl_wave: Label
var lbl_fps: Label
var lbl_enemies: Label
var lbl_bullets: Label
var intel
var lbl_select: Label
var lbl_strategy: Label
var btn_next: Button
var btn_speed: Button
var build_menu: PanelContainer
var build_box: VBoxContainer
var tower_panel: PanelContainer
var tower_box: VBoxContainer
var result_root: Control
var lbl_result_title: Label
var lbl_result_stats: Label
var toast: Label
var toast_tween: Tween
## 路线预览提示条（可点击切换入口）
var route_tip: Button
var _hover_btn_kind := ""

# ---- 暂停 / 设置 ----
var btn_pause: Button
var pause_root: Control
var pause_stage: Control
var pause_panel: Control
var confirm_layer: Control
var _music_slider
var _sfx_slider
var _lbl_music: Label
var _lbl_sfx: Label
var _speed_chips: Array = []
var _speed_icons: Array = []
var btn_resume: Button
var btn_exit_confirm: Button
var btn_back: Button
var btn_quit_yes: Button
var _pause_speed := 1
var _music_value := 0.8
var _sfx_value := 0.65

## 效果图为 1440×768 下 720×528 原尺寸；项目设计分辨率 1920×1080，整体放大 4/3 对齐
const PAUSE_SCALE := 1.3333333
const C_INK := Color(0.133, 0.180, 0.161)

const C_BG := Color(0.06, 0.055, 0.08, 0.86)
const C_LINE := Color(0.55, 0.40, 0.18, 0.9)
const C_GOLD := Color(1.0, 0.84, 0.46)
const C_TEXT := Color(0.93, 0.92, 0.88)
const C_DIM := Color(0.62, 0.62, 0.66)

func setup(m) -> void:
	main = m
	font = load("res://assets/fonts/LXGWWenKai-Regular.ttf")
	layer = 10
	_build()

# =========================================================
# 构建
# =========================================================
func _build() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 20
	root.theme = th
	add_child(root)

	_build_top()
	_build_bottom()
	_install_intel()
	_build_build_menu()
	_build_tower_panel()
	_build_result()
	_build_toast()
	_build_route_tip()
	_build_pause()
	_build_menu()
	_build_story()
	_build_defeat()

# =========================================================
# 主菜单 / 图鉴（按素材包给定坐标，1920×1080 画布）
# =========================================================
func _build_menu() -> void:
	menu_root = Control.new()
	menu_root.name = "MainMenu"
	menu_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(menu_root)

	var bg := TextureRect.new()
	bg.texture = load(MENU_DIR + "background.png")
	bg.position = Vector2.ZERO
	bg.size = Vector2(1920, 1080)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(bg)

	menu_title = TextureRect.new()
	menu_title.texture = load(MENU_DIR + "title.png")
	menu_title.position = Vector2(131, 247)
	menu_title.size = Vector2(458, 226)
	menu_title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	menu_title.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	menu_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_root.add_child(menu_title)

	var defs := [
		["start", Vector2(185, 504)],
		["intro", Vector2(185, 584)],
		["controls", Vector2(185, 664)],
		["settings", Vector2(185, 744)],
		["exit", Vector2(185, 824)],
	]
	for d in defs:
		var b := TextureButton.new()
		b.texture_normal = load(MENU_DIR + d[0] + "_normal.png")
		b.texture_hover = load(MENU_DIR + d[0] + "_hover.png")
		b.texture_pressed = load(MENU_DIR + d[0] + "_pressed.png")
		b.position = d[1]
		b.size = Vector2(350, 72)
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		match d[0]:
			"start":
				b.pressed.connect(_on_menu_start)
			"intro":
				b.pressed.connect(open_guide)
			"controls":
				b.pressed.connect(open_controls)
			"settings":
				b.pressed.connect(open_menu_settings)
			"exit":
				b.pressed.connect(func(): open_quit_confirm(true))
		menu_root.add_child(b)
		menu_buttons.append(b)

	# 图鉴层（默认隐藏）
	guide_layer = Control.new()
	guide_layer.name = "Guide"
	guide_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	guide_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	guide_layer.visible = false
	menu_root.add_child(guide_layer)

	guide_dim = ColorRect.new()
	guide_dim.color = Color(0.06, 0.05, 0.08, 0.63)
	guide_dim.position = Vector2.ZERO
	guide_dim.size = Vector2(1920, 1080)
	guide_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide_layer.add_child(guide_dim)

	guide_panel = TextureRect.new()
	guide_panel.texture = load(MENU_DIR + GUIDE_TABS[0])
	guide_panel.position = Vector2(320, 169)
	guide_panel.size = Vector2(1280, 742)
	guide_panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	guide_panel.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	guide_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	guide_layer.add_child(guide_panel)

	for i in GUIDE_HOTSPOTS.size():
		var hs: Rect2 = GUIDE_HOTSPOTS[i]
		var hb := Button.new()
		hb.flat = true
		hb.focus_mode = Control.FOCUS_NONE
		hb.position = Vector2(320, 169) + hs.position
		hb.size = hs.size
		hb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var idx := i
		if idx < 3:
			hb.pressed.connect(func(): _set_guide_tab(idx))
		else:
			hb.pressed.connect(close_guide)
		guide_layer.add_child(hb)
		guide_buttons.append(hb)

	# 操作介绍层（默认隐藏）
	controls_layer = Control.new()
	controls_layer.name = "Controls"
	controls_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	controls_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	controls_layer.visible = false
	menu_root.add_child(controls_layer)

	var cdim := ColorRect.new()
	cdim.color = Color(0.06, 0.05, 0.08, 0.62)
	cdim.position = Vector2.ZERO
	cdim.size = Vector2(1920, 1080)
	cdim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls_layer.add_child(cdim)

	var cpanel := TextureRect.new()
	cpanel.texture = load(MENU_DIR + "controls_panel.png")
	cpanel.position = Vector2(220, 120)
	cpanel.size = Vector2(1480, 840)
	cpanel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	cpanel.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cpanel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls_layer.add_child(cpanel)

	var cback := TextureButton.new()
	cback.texture_normal = load(MENU_DIR + "back_normal.png")
	cback.texture_hover = load(MENU_DIR + "back_hover.png")
	cback.texture_pressed = load(MENU_DIR + "back_pressed.png")
	cback.position = Vector2(1430, 887)
	cback.size = Vector2(216, 55)
	cback.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cback.pressed.connect(close_controls)
	controls_layer.add_child(cback)

func _on_menu_start() -> void:
	menu_root.visible = false
	guide_layer.visible = false
	controls_layer.visible = false
	# 必须走 show_opening 的淡入，不能只把 visible 设成 true：
	# 上一局的 hide_opening 把 modulate.a 留在了 0，直接显示会得到一个
	# 全透明但 MOUSE_FILTER_STOP 的整层控件，把所有点击都吃掉。
	show_opening()
	start_requested.emit()

func open_menu_settings() -> void:
	settings_from_menu = true
	pause_requested.emit()

func open_guide() -> void:
	menu_title.visible = false
	for b in menu_buttons:
		b.visible = false
	guide_tab = 0
	guide_panel.texture = load(MENU_DIR + GUIDE_TABS[0])
	guide_layer.visible = true

func close_guide() -> void:
	guide_layer.visible = false
	menu_title.visible = true
	for b in menu_buttons:
		b.visible = true

func open_controls() -> void:
	menu_title.visible = false
	guide_layer.visible = false
	for b in menu_buttons:
		b.visible = false
	controls_layer.visible = true

func close_controls() -> void:
	controls_layer.visible = false
	menu_title.visible = true
	for b in menu_buttons:
		b.visible = true

# =========================================================
# 开场 / 胜利画面
# =========================================================
const STORY_DIR := "res://assets/ui/story/"

func _build_story() -> void:
	# 开场
	opening_layer = Control.new()
	opening_layer.name = "Opening"
	opening_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	opening_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	opening_layer.visible = false
	root.add_child(opening_layer)

	var obg := TextureRect.new()
	obg.texture = load(STORY_DIR + "opening_bg.png")
	obg.position = Vector2.ZERO
	obg.size = Vector2(1920, 1080)
	obg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	obg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	obg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	opening_layer.add_child(obg)

	var otext := TextureRect.new()
	otext.texture = load(STORY_DIR + "opening_text.png")
	otext.position = Vector2(42, 502)
	otext.size = Vector2(436, 532)
	otext.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	otext.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	otext.mouse_filter = Control.MOUSE_FILTER_IGNORE
	opening_layer.add_child(otext)

	var enter := TextureButton.new()
	enter.texture_normal = load(STORY_DIR + "enter_normal.png")
	enter.texture_hover = load(STORY_DIR + "enter_hover.png")
	enter.texture_pressed = load(STORY_DIR + "enter_pressed.png")
	enter.position = Vector2(71, 957)
	enter.size = Vector2(178, 49)
	enter.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	enter.pressed.connect(func(): enter_battle_requested.emit())
	opening_layer.add_child(enter)

	# 胜利
	victory_layer = Control.new()
	victory_layer.name = "Victory"
	victory_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	victory_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	victory_layer.visible = false
	root.add_child(victory_layer)

	var vbg := TextureRect.new()
	vbg.texture = load(STORY_DIR + "victory_bg.png")
	vbg.position = Vector2.ZERO
	vbg.size = Vector2(1920, 1080)
	vbg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vbg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	vbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	victory_layer.add_child(vbg)

	var vtext := TextureRect.new()
	vtext.texture = load(STORY_DIR + "victory_text.png")
	vtext.position = Vector2(42, 540)
	vtext.size = Vector2(436, 494)
	vtext.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vtext.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	vtext.mouse_filter = Control.MOUSE_FILTER_IGNORE
	victory_layer.add_child(vtext)

	var home := TextureButton.new()
	home.texture_normal = load(STORY_DIR + "home_normal.png")
	home.texture_hover = load(STORY_DIR + "home_hover.png")
	home.texture_pressed = load(STORY_DIR + "home_pressed.png")
	home.position = Vector2(71, 957)
	home.size = Vector2(178, 49)
	home.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	home.pressed.connect(func(): home_requested.emit())
	victory_layer.add_child(home)

	var replay := TextureButton.new()
	replay.texture_normal = load(STORY_DIR + "replay_normal.png")
	replay.texture_hover = load(STORY_DIR + "replay_hover.png")
	replay.texture_pressed = load(STORY_DIR + "replay_pressed.png")
	replay.position = Vector2(263, 957)
	replay.size = Vector2(178, 49)
	replay.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	replay.pressed.connect(func(): replay_requested.emit())
	victory_layer.add_child(replay)

	victory_stats = Label.new()
	victory_stats.add_theme_font_size_override("font_size", 22)
	victory_stats.add_theme_color_override("font_color", Color(1.0, 0.95, 0.80))
	victory_stats.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.02, 0.90))
	victory_stats.position = Vector2(42, 466)
	victory_stats.size = Vector2(436, 66)
	victory_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	victory_layer.add_child(victory_stats)

func show_opening() -> void:
	# 直接满不透明显示，不做淡入：主菜单淡出的同时开场淡入，
	# 两边都半透明的中间那段会把地图露出来（玩家说的「见到一眼地图」）。
	_cancel_fade(opening_layer)
	opening_layer.modulate.a = 1.0
	opening_layer.visible = true
	opening_layer.move_to_front()

func hide_opening() -> void:
	_fade_node(opening_layer, 0.0, 0.45, true)

func show_victory(stats: Dictionary) -> void:
	victory_stats.text = _stats_text(stats)
	_fade_node(victory_layer, 1.0, 0.9)

func hide_victory() -> void:
	if victory_layer != null:
		_fade_node(victory_layer, 0.0, 0.4, true)

# ---------------- 淡入淡出 ----------------
var _fades: Dictionary = {}

## 杀掉某个节点上还没跑完的淡入淡出
func _cancel_fade(node: Control) -> void:
	if node == null or not _fades.has(node):
		return
	var old: Tween = _fades[node]
	if old != null and old.is_valid():
		old.kill()
	_fades.erase(node)

func _fade_node(node: Control, target: float, dur: float, hide_after: bool = false) -> void:
	if node == null:
		return
	if _fades.has(node):
		var old: Tween = _fades[node]
		if old != null and old.is_valid():
			old.kill()
	if target > 0.0:
		node.visible = true
		node.modulate.a = 0.0
	var tw := create_tween()
	_fades[node] = tw
	tw.tween_property(node, "modulate:a", target, dur).set_trans(Tween.TRANS_SINE)
	if hide_after:
		tw.tween_callback(func(): node.visible = false)

func _build_defeat() -> void:
	defeat_layer = Control.new()
	defeat_layer.name = "Defeat"
	defeat_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	defeat_layer.mouse_filter = Control.MOUSE_FILTER_STOP
	defeat_layer.visible = false
	root.add_child(defeat_layer)

	var dbg := TextureRect.new()
	dbg.texture = load(STORY_DIR + "defeat_bg.png")
	dbg.position = Vector2.ZERO
	dbg.size = Vector2(1920, 1080)
	dbg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dbg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	dbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	defeat_layer.add_child(dbg)

	var dtext := TextureRect.new()
	dtext.texture = load(STORY_DIR + "defeat_text.png")
	dtext.position = Vector2(42, 444)
	dtext.size = Vector2(436, 590)
	dtext.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dtext.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	dtext.mouse_filter = Control.MOUSE_FILTER_IGNORE
	defeat_layer.add_child(dtext)

	var retry := TextureButton.new()
	retry.texture_normal = load(STORY_DIR + "retry_normal.png")
	retry.texture_hover = load(STORY_DIR + "retry_hover.png")
	retry.texture_pressed = load(STORY_DIR + "retry_pressed.png")
	retry.position = Vector2(71, 957)
	retry.size = Vector2(178, 49)
	retry.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	retry.pressed.connect(func(): retry_requested.emit())
	defeat_layer.add_child(retry)

	var dhome := TextureButton.new()
	dhome.texture_normal = load(STORY_DIR + "dhome_normal.png")
	dhome.texture_hover = load(STORY_DIR + "dhome_hover.png")
	dhome.texture_pressed = load(STORY_DIR + "dhome_pressed.png")
	dhome.position = Vector2(263, 957)
	dhome.size = Vector2(178, 49)
	dhome.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dhome.pressed.connect(func(): home_requested.emit())
	defeat_layer.add_child(dhome)

	defeat_stats = Label.new()
	defeat_stats.add_theme_font_size_override("font_size", 22)
	defeat_stats.add_theme_color_override("font_color", Color(0.99, 0.93, 0.80))
	defeat_stats.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	defeat_stats.position = Vector2(42, 368)
	defeat_stats.size = Vector2(436, 66)
	defeat_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	defeat_layer.add_child(defeat_stats)

func show_defeat(stats: Dictionary) -> void:
	defeat_stats.text = _stats_text(stats)
	_fade_node(defeat_layer, 1.0, 0.9)

func hide_defeat() -> void:
	if defeat_layer != null:
		_fade_node(defeat_layer, 0.0, 0.4, true)

func _stats_text(stats: Dictionary) -> String:
	return "用时 %.1f 秒   剩余命数 %d\n总击杀 %d   建塔 %d 座" % [
		stats.get("time", 0.0), stats.get("lives", 0), stats.get("kills", 0), stats.get("built", 0)]

func _set_guide_tab(i: int) -> void:
	guide_tab = i
	guide_panel.texture = load(MENU_DIR + GUIDE_TABS[i])

func show_menu() -> void:
	# 回主菜单时把剧情层彻底收起来：取消未完成的淡入淡出，压掉透明度，
	# 否则残留的可见层会挡住下一次进入时的点击。
	_force_hide(opening_layer)
	menu_root.visible = true
	menu_title.visible = true
	for b in menu_buttons:
		b.visible = true
	guide_layer.visible = false
	controls_layer.visible = false

## 立即隐藏一层并取消它身上的补间，避免淡出回调事后再把 visible 改回来
func _force_hide(node: Control) -> void:
	if node == null:
		return
	if _fades.has(node):
		var tw: Tween = _fades[node]
		if tw != null and tw.is_valid():
			tw.kill()
		_fades.erase(node)
	node.visible = false
	node.modulate.a = 0.0

func hide_menu() -> void:
	menu_root.visible = false
	guide_layer.visible = false
	controls_layer.visible = false

func _panel_style(bg: Color, border: Color, radius: int = 10, border_w: int = 1) -> StyleBox:
	var s := StyleBoxTexture.new()
	s.texture = load("res://assets/art2/ui/panel.png")
	s.texture_margin_left = 14
	s.texture_margin_right = 14
	s.texture_margin_top = 14
	s.texture_margin_bottom = 14
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 12
	s.content_margin_bottom = 12
	# 只取传入颜色的 alpha —— 之前这里写死 0.97，所以无论怎么调透明度都不生效
	s.modulate_color = Color(1.0, 1.0, 1.0, bg.a)
	return s

func _btn_tex(path: String, mod: Color = Color.WHITE) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load(path)
	s.texture_margin_left = 14
	s.texture_margin_right = 14
	s.texture_margin_top = 14
	s.texture_margin_bottom = 14
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	s.modulate_color = mod
	return s

func _mk_label(text: String, size: int, color: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l

func _build_top() -> void:
	var bar := PanelContainer.new()
	bar.position = Vector2(0, 0)
	bar.size = Vector2(1920, 92)
	bar.add_theme_stylebox_override("panel", _panel_style(C_BG, C_LINE))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 34)
	bar.add_child(hb)

	var title := _mk_label("坊巷守灯人", 26, C_GOLD)
	title.add_theme_constant_override("outline_size", 0)
	hb.add_child(title)
	var sep := VSeparator.new()
	sep.custom_minimum_size = Vector2(2, 30)
	hb.add_child(sep)

	lbl_lives = _mk_label("生命 20", 26, Color(1.0, 0.55, 0.50))
	hb.add_child(_icon_box(Color(0.95, 0.35, 0.32), 14))
	hb.add_child(lbl_lives)

	lbl_gold = _mk_label("金币 260", 26, C_GOLD)
	hb.add_child(_icon_box(C_GOLD, 14))
	hb.add_child(lbl_gold)

	lbl_wave = _mk_label("第 0 波 / 10", 26)
	hb.add_child(_icon_box(Color(0.85, 0.70, 0.95), 14))
	hb.add_child(lbl_wave)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 0)
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(spacer)

	lbl_fps = _mk_label("FPS 60", 24, Color(0.72, 0.92, 0.78))
	hb.add_child(lbl_fps)
	lbl_enemies = _mk_label("同屏敌人 0", 24, Color(0.80, 0.86, 1.0))
	hb.add_child(lbl_enemies)
	lbl_bullets = _mk_label("子弹 0", 24, Color(1.0, 0.88, 0.62))
	hb.add_child(lbl_bullets)

	btn_pause = Button.new()
	btn_pause.name = "PauseButton"
	btn_pause.focus_mode = Control.FOCUS_NONE
	btn_pause.custom_minimum_size = Vector2(48, 48)
	btn_pause.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn_pause.tooltip_text = "暂停"
	btn_pause.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tex_button_states(btn_pause, "pause")
	btn_pause.pressed.connect(func(): pause_requested.emit())
	hb.add_child(btn_pause)

func _icon_box(c: Color, size: int) -> Control:
	var box := Control.new()
	box.custom_minimum_size = Vector2(size, size)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var dot := ColorRect.new()
	dot.color = c
	dot.size = Vector2(size, size)
	dot.position = Vector2.ZERO
	box.add_child(dot)
	return box

func _build_bottom() -> void:
	var bar := PanelContainer.new()
	bar.position = Vector2(0, 988)
	bar.size = Vector2(1920, 92)
	bar.add_theme_stylebox_override("panel", _panel_style(C_BG, C_LINE))
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 24)
	bar.add_child(hb)

	lbl_select = _mk_label("选中：无", 21, C_DIM)
	hb.add_child(lbl_select)

	lbl_strategy = _mk_label("", 21, Color(0.80, 0.72, 0.98))
	lbl_strategy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(lbl_strategy)

	btn_next = Button.new()
	btn_next.text = "开始下一波【空格】"
	btn_next.focus_mode = Control.FOCUS_NONE
	btn_next.add_theme_font_size_override("font_size", 22)
	_style_button(btn_next, Color(0.34, 0.22, 0.10), Color(0.95, 0.72, 0.35))
	btn_next.pressed.connect(func(): next_wave_requested.emit())
	hb.add_child(btn_next)

	btn_speed = Button.new()
	btn_speed.text = "速度 1× 【Tab】"
	btn_speed.focus_mode = Control.FOCUS_NONE
	btn_speed.add_theme_font_size_override("font_size", 21)
	_style_button(btn_speed, Color(0.12, 0.18, 0.26), Color(0.55, 0.75, 0.95))
	btn_speed.pressed.connect(func(): speed_toggle_requested.emit())
	hb.add_child(btn_speed)

func _style_button(b: Button, bg: Color, border: Color) -> void:
	b.add_theme_stylebox_override("normal", _btn_tex("res://assets/art2/ui/button.png"))
	b.add_theme_stylebox_override("hover", _btn_tex("res://assets/art2/ui/button_hover.png"))
	b.add_theme_stylebox_override("pressed", _btn_tex("res://assets/art2/ui/button_pressed.png"))
	b.add_theme_stylebox_override("disabled", _btn_tex("res://assets/art2/ui/button.png", Color(0.55, 0.55, 0.55, 0.75)))
	b.add_theme_color_override("font_color", Color(1.0, 0.93, 0.80))
	b.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.90))
	b.add_theme_color_override("font_disabled_color", Color(0.62, 0.60, 0.55))

# ---------------- 建造菜单 ----------------
## 第四步：灯市快报（左侧三块牌 + 底栏预告 + 可选得分条）
func _install_intel() -> void:
	if not ResourceLoader.exists("res://step04_ui/WaveIntel.tscn"):
		return
	intel = preload("res://step04_ui/WaveIntel.tscn").instantiate()
	intel.ui_font = font
	intel.show_scores = false
	root.add_child(intel)

## 只在没有遮挡、鼠标不在 UI 上时，才去问传送门要不要显示巷口来信
func _update_intel(sim: Sim) -> void:
	if intel == null:
		return
	var modal: bool = menu_root.visible or opening_layer.visible or pause_root.visible 		or (victory_layer != null and victory_layer.visible) 		or (defeat_layer != null and defeat_layer.visible) 		or (result_root != null and result_root.visible)
	var busy: bool = (build_menu != null and build_menu.visible) 		or (tower_panel != null and tower_panel.visible) 		or (main != null and main.map_view != null and main.map_view.preview_range > 0.0)
	var gate := ""
	if not modal and not busy and sim.can_start_wave() and main != null and main.map_view != null:
		var world: Vector2 = main.get_global_mouse_position()
		if not is_point_on_ui(root.get_viewport().get_mouse_position()):
			gate = main.map_view.gate_at(world)
	var active: bool = intel.sync_wave(sim, gate, busy, modal)
	# 底栏被新组件占用时，只把两行旧文字调透明，保留布局占位（不要 hide）
	var alpha := 0.0 if active else 1.0
	if lbl_select != null:
		lbl_select.self_modulate.a = alpha
	if lbl_strategy != null:
		lbl_strategy.self_modulate.a = alpha

func _build_build_menu() -> void:
	build_menu = PanelContainer.new()
	build_menu.add_theme_stylebox_override("panel", _panel_style(Color(0.075, 0.07, 0.10, 0.42), C_LINE, 12, 2))
	build_menu.visible = false
	build_menu.size = Vector2(330, 300)
	root.add_child(build_menu)
	build_box = VBoxContainer.new()
	build_box.add_theme_constant_override("separation", 8)
	build_menu.add_child(build_box)

func show_build_menu(cell: Vector2i, cell_pos: Vector2, gold: int) -> void:
	for c in build_box.get_children():
		c.queue_free()
	var title := _mk_label("建造防御设施", 22, C_GOLD)
	build_box.add_child(title)
	var hint := _mk_label("右键 / 点空白处 关闭", 16, Color(0.95, 0.78, 0.45))
	build_box.add_child(hint)
	for i in Balance.TOWER_ORDER.size():
		var kind: String = Balance.TOWER_ORDER[i]
		var def: Dictionary = Balance.TOWERS[kind]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 62)
		b.disabled = gold < int(def["costs"][0])
		_style_button(b, Color(0.16, 0.15, 0.20), Color(0.42, 0.36, 0.28))
		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.set_anchors_preset(Control.PRESET_FULL_RECT)
		hb.add_theme_constant_override("separation", 12)
		hb.offset_left = 10
		hb.alignment = BoxContainer.ALIGNMENT_BEGIN
		b.add_child(hb)
		var icon := TextureRect.new()
		match kind:
			"lantern": icon.texture = load("res://assets/art2/stalls/lantern.png")
			"tea": icon.texture = load("res://assets/art2/stalls/jasmine.png")
			"lacquer": icon.texture = load("res://assets/art2/stalls/lacquer.png")
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.custom_minimum_size = Vector2(46, 46)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(icon)
		var info := VBoxContainer.new()
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_theme_constant_override("separation", 0)
		hb.add_child(info)
		var n := _mk_label("%d  %s" % [i + 1, def["name"]], 20,
			C_TEXT if gold >= int(def["costs"][0]) else Color(0.55, 0.55, 0.58))
		info.add_child(n)
		var desc := _mk_label(_tower_desc(kind), 14, C_DIM)
		info.add_child(desc)
		var price := _mk_label("%d 金" % int(def["costs"][0]), 19,
			C_GOLD if gold >= int(def["costs"][0]) else Color(0.75, 0.40, 0.36))
		price.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(price)
		var k := kind
		b.pressed.connect(func(): build_requested.emit(k))
		b.mouse_entered.connect(func(): _on_build_hover(k))
		b.mouse_exited.connect(func(): _on_build_unhover())
		build_box.add_child(b)
	var sz := Vector2(340, 78 + Balance.TOWER_ORDER.size() * 70 + 20)
	build_menu.custom_minimum_size = sz
	build_menu.size = sz
	build_menu.reset_size()
	build_menu.size = sz
	var vp := Vector2(1920, 1080)
	# 优先放格子右侧（馋鬼从左侧来，右侧遮挡最少），放不下才放左侧
	var pos: Vector2
	if cell_pos.x + 32.0 + sz.x <= vp.x - 16.0:
		pos = Vector2(cell_pos.x + 32.0, cell_pos.y - sz.y * 0.5)
	else:
		pos = Vector2(cell_pos.x - sz.x - 32.0, cell_pos.y - sz.y * 0.5)
	pos.x = clampf(pos.x, 16.0, vp.x - sz.x - 16.0)
	pos.y = clampf(pos.y, 104.0, vp.y - sz.y - 100.0)
	build_menu.position = pos
	build_menu.visible = true
	if not _build_hint_shown:
		_build_hint_shown = true
		show_toast("右键 或 点空白处 可以关掉这个面板")

func _tower_desc(kind: String) -> String:
	match kind:
		"lantern": return "单体 · 射程远 攻速快"
		"tea": return "减速 · 茶香笼罩馋鬼"
		"lacquer": return "范围 · 克制抱团"
	return ""

func _on_build_hover(kind: String) -> void:
	_hover_btn_kind = kind
	if main:
		main.preview_range_for(kind)

func _on_build_unhover() -> void:
	_hover_btn_kind = ""
	if main:
		main.clear_preview_range()

func hide_build_menu() -> void:
	build_menu.visible = false
	_on_build_unhover()

# ---------------- 塔信息面板 ----------------
func _build_tower_panel() -> void:
	tower_panel = PanelContainer.new()
	tower_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.075, 0.07, 0.10, 0.97), Color(0.45, 0.62, 0.85), 12, 2))
	tower_panel.visible = false
	root.add_child(tower_panel)
	tower_box = VBoxContainer.new()
	tower_box.add_theme_constant_override("separation", 6)
	tower_panel.add_child(tower_box)

func show_tower_panel(t, cell_pos: Vector2) -> void:
	for c in tower_box.get_children():
		c.queue_free()
	var def: Dictionary = Balance.TOWERS[t.kind]
	var title := _mk_label("%s  Lv.%d" % [def["name"], t.level], 23, C_GOLD)
	tower_box.add_child(title)
	var dmg := Balance.tower_stat(t.kind, t.level, "damage")
	var rng := Balance.tower_stat(t.kind, t.level, "range")
	var interval := Balance.tower_stat(t.kind, t.level, "interval")
	if t.kind == "tea":
		var rate_pct := int(round(Balance.tower_stat(t.kind, t.level, "slow_rate") * 100.0))
		tower_box.add_child(_mk_label("减速  %d%%   |   射程  %.0f" % [rate_pct, rng], 18, Color(0.72, 0.92, 0.70)))
		tower_box.add_child(_mk_label("范围内全部黄鼬降速，不造成伤害", 16, C_DIM))
	elif t.kind == "lacquer":
		var h1 := Balance.tower_hit(t.kind, t.level, 0)
		var h2 := Balance.tower_hit(t.kind, t.level, 1)
		var h3 := Balance.tower_hit(t.kind, t.level, 2)
		tower_box.add_child(_mk_label("三击  %.0f → %.0f → %.0f" % [h1, h2, h3], 18, Color(1.0, 0.72, 0.55)))
		tower_box.add_child(_mk_label("射程  %.0f   |   间隔  %.2f 秒" % [rng, interval], 18))
		tower_box.add_child(_mk_label("锁定血最厚的一只，出圈即断漆", 16, C_DIM))
	else:
		tower_box.add_child(_mk_label("伤害  %.0f   |   射程  %.0f" % [dmg, rng], 18))
		tower_box.add_child(_mk_label("间隔  %.2f 秒（%.2f 发/秒）" % [interval, 1.0 / maxf(interval, 0.05)], 18))
		tower_box.add_child(_mk_label("优先打最靠近鱼丸摊的黄鼬", 16, C_DIM))
	tower_box.add_child(HSeparator.new())

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	var b_up := Button.new()
	b_up.focus_mode = Control.FOCUS_NONE
	var uc: int = main.sim.upgrade_cost(t)
	if uc < 0:
		b_up.text = "已满级"
		b_up.disabled = true
	else:
		b_up.text = "升级【U】%d 金" % uc
		b_up.disabled = main.sim.gold < uc
	_style_button(b_up, Color(0.14, 0.26, 0.20), Color(0.42, 0.80, 0.55))
	b_up.pressed.connect(func(): upgrade_requested.emit())
	hb.add_child(b_up)

	var b_sell := Button.new()
	b_sell.focus_mode = Control.FOCUS_NONE
	b_sell.text = "卖出【X】+%d" % main.sim.sell_value(t)
	_style_button(b_sell, Color(0.28, 0.14, 0.14), Color(0.85, 0.45, 0.40))
	b_sell.pressed.connect(func(): sell_requested.emit())
	hb.add_child(b_sell)
	tower_box.add_child(hb)

	var sz := Vector2(320, 236)
	tower_panel.size = sz
	var pos := cell_pos + Vector2(44, -sz.y * 0.5)
	if pos.x + sz.x > 1900:
		pos.x = cell_pos.x - sz.x - 44
	pos.y = clampf(pos.y, 100, 1080 - sz.y - 90)
	tower_panel.position = pos
	tower_panel.visible = true

func hide_tower_panel() -> void:
	tower_panel.visible = false

# ---------------- 结算 ----------------
func _build_result() -> void:
	result_root = Control.new()
	result_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_root.mouse_filter = Control.MOUSE_FILTER_STOP
	result_root.visible = false
	root.add_child(result_root)

	var mask := ColorRect.new()
	mask.color = Color(0.02, 0.02, 0.04, 0.62)
	mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_root.add_child(mask)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_root.add_child(center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _panel_style(Color(0.07, 0.065, 0.09, 0.96), C_LINE, 16, 2))
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	vb.custom_minimum_size = Vector2(620, 0)
	panel.add_child(vb)

	lbl_result_title = _mk_label("守灯成功", 60, C_GOLD)
	lbl_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(lbl_result_title)

	lbl_result_stats = _mk_label("", 24)
	lbl_result_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(lbl_result_stats)

	var again := _mk_label("按 R 键再来一局", 26, Color(0.80, 0.90, 1.0))
	again.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(again)

func show_result(victory: bool, stats: Dictionary) -> void:
	btn_pause.visible = false
	lbl_result_title.text = "鱼丸保住了！" if victory else "鱼丸被吃光"
	lbl_result_title.add_theme_color_override("font_color", C_GOLD if victory else Color(1.0, 0.45, 0.40))
	lbl_result_stats.text = "用时 %.1f 秒   剩余命数 %d\n总击杀 %d   建塔 %d 座" % [
		stats.get("time", 0.0), stats.get("lives", 0), stats.get("kills", 0), stats.get("built", 0)]
	result_root.visible = true

func hide_result() -> void:
	result_root.visible = false

# ---------------- 提示 ----------------
## 路线预览提示条：显示「哪条巷 · 预计多走几格」，点一下换下一个入口
func _build_route_tip() -> void:
	route_tip = Button.new()
	# flat 会让 Button 忽略 stylebox，深色底就画不出来
	route_tip.flat = false
	route_tip.focus_mode = Control.FOCUS_NONE
	route_tip.position = Vector2(122, 852)
	route_tip.size = Vector2(1100, 34)
	route_tip.alignment = HORIZONTAL_ALIGNMENT_LEFT
	route_tip.add_theme_font_size_override("font_size", 21)
	route_tip.add_theme_color_override("font_color", Color(0.62, 0.98, 0.70))
	route_tip.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.62))
	route_tip.add_theme_color_override("font_pressed_color", Color(1.0, 0.96, 0.62))
	# 提示条压在草地装饰上，加一层半透明深底才读得清
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.08, 0.78)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	var sb_hover := sb.duplicate() as StyleBoxFlat
	sb_hover.bg_color = Color(0.10, 0.14, 0.12, 0.88)
	route_tip.add_theme_stylebox_override("normal", sb)
	route_tip.add_theme_stylebox_override("hover", sb_hover)
	route_tip.add_theme_stylebox_override("pressed", sb_hover)
	route_tip.visible = false
	route_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	route_tip.pressed.connect(func(): route_tip_clicked.emit())
	root.add_child(route_tip)

func show_route_tip(msg: String, clickable: bool) -> void:
	if route_tip == null:
		return
	route_tip.text = msg + ("       [点这里换一条巷]" if clickable else "")
	route_tip.mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_IGNORE
	route_tip.visible = true

func hide_route_tip() -> void:
	if route_tip != null:
		route_tip.visible = false

func _build_toast() -> void:
	toast = _mk_label("", 22, Color(1.0, 0.55, 0.45))
	toast.position = Vector2(0, 930)
	toast.size = Vector2(1920, 30)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.modulate.a = 0.0
	root.add_child(toast)

func show_toast(msg: String) -> void:
	toast.text = msg
	toast.modulate.a = 1.0
	if toast_tween and toast_tween.is_valid():
		toast_tween.kill()
	toast_tween = create_tween()
	toast_tween.tween_interval(1.6)
	toast_tween.tween_property(toast, "modulate:a", 0.0, 0.6)

var _last := {"lives": -1, "gold": -1, "wave": -1, "fps": -1, "enemies": -1, "bullets": -1, "next": -1}

# ---------------- 每帧刷新（只在数值变化时改文本，避免每帧重排版） ----------------
func refresh(sim: Sim, fps: float) -> void:
	if sim.lives != _last["lives"]:
		_last["lives"] = sim.lives
		lbl_lives.text = "生命 %d" % sim.lives
	if sim.gold != _last["gold"]:
		_last["gold"] = sim.gold
		lbl_gold.text = "金币 %d" % sim.gold
	var wi := mini(sim.wave_index + 1, Balance.WAVES.size())
	if wi != _last["wave"]:
		_last["wave"] = wi
		lbl_wave.text = "第 %d 波 / %d" % [wi, Balance.WAVES.size()]
	var fi := int(fps)
	if fi != _last["fps"]:
		_last["fps"] = fi
		lbl_fps.text = "FPS %d" % fi
	var ec := sim.enemies.size()
	if ec != _last["enemies"]:
		_last["enemies"] = ec
		lbl_enemies.text = "同屏敌人 %d" % ec
	var bc := sim.bullets.size()
	if bc != _last["bullets"]:
		_last["bullets"] = bc
		lbl_bullets.text = "子弹 %d" % bc
	var can_next := 1 if sim.can_start_wave() else 0
	var next_text := ""
	if can_next == 1:
		if sim.prep_left > 0.0:
			next_text = "下一波 %ds【空格】" % int(ceil(sim.prep_left))
		else:
			next_text = "开始下一波【空格】"
	else:
		next_text = "第 %d 波进行中" % (sim.wave_index + 1)
	var next_key := "%d|%s" % [can_next, next_text]
	if next_key != _last.get("next_text", ""):
		_last["next_text"] = next_key
		btn_next.disabled = not can_next
		btn_next.text = next_text
	if gate_hint != "":
		_set_strategy(gate_hint)
	elif sim.wave_running and sim.last_plan_text != "":
		_set_strategy("本波 AI 策略：" + sim.last_plan_text)
	elif sim.state == Sim.State.PREP:
		_set_strategy("备战中 · 点击空地布防")
	# 第四步：灯市快报跟着状态栏一起刷新
	_update_intel(sim)

var _last_strategy := ""
## 悬停传送门时显示的提示（由 Main 设置）
var gate_hint := ""

func set_gate_hint(t: String) -> void:
	if t == gate_hint:
		return
	gate_hint = t
func _set_strategy(t: String) -> void:
	if t == _last_strategy:
		return
	_last_strategy = t
	lbl_strategy.text = t

var _last_select := ""
func set_selection_text(text: String) -> void:
	var full := "选中：" + text if text != "" else "选中：无"
	if full == _last_select:
		return
	_last_select = full
	lbl_select.text = full

func set_speed_text(x: int) -> void:
	btn_speed.text = "速度 %d× 【Tab】" % x

# =========================================================
# 暂停 / 设置面板
# 素材：assets/ui/pause（效果图 1440×768 下 720×528 原尺寸摆放）
# 设计分辨率 1920×1080，整体 ×4/3 居中
# =========================================================
func _tex_button_states(b: Button, prefix: String) -> void:
	b.add_theme_stylebox_override("normal", _pause_style(prefix + "_normal"))
	b.add_theme_stylebox_override("hover", _pause_style(prefix + "_hover"))
	b.add_theme_stylebox_override("pressed", _pause_style(prefix + "_pressed"))
	b.add_theme_stylebox_override("disabled", _pause_style(prefix + "_normal"))

func _pause_style(file: String, mod: Color = Color.WHITE) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load("res://assets/ui/pause/" + file + ".png")
	s.texture_margin_left = 0
	s.texture_margin_right = 0
	s.texture_margin_top = 0
	s.texture_margin_bottom = 0
	s.content_margin_left = 0
	s.content_margin_right = 0
	s.content_margin_top = 0
	s.content_margin_bottom = 0
	s.modulate_color = mod
	return s

func _add_pause_tex(parent: Control, file: String, pos: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = load("res://assets/ui/pause/" + file)
	t.position = pos
	t.size = t.texture.get_size()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t

func _add_pause_button(parent: Control, prefix: String, pos: Vector2, sz: Vector2) -> Button:
	var b := Button.new()
	b.position = pos
	b.size = sz
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tex_button_states(b, prefix)
	parent.add_child(b)
	return b

func _add_value_label(parent: Control, text: String, pos: Vector2) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.size = Vector2(80, 36)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", C_INK)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _build_pause() -> void:
	pause_root = Control.new()
	pause_root.name = "PauseRoot"
	pause_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_root.mouse_filter = Control.MOUSE_FILTER_STOP
	pause_root.visible = false
	root.add_child(pause_root)

	var mask := ColorRect.new()
	mask.name = "Mask"
	mask.color = Color(0.02, 0.02, 0.04, 0.58)
	mask.set_anchors_preset(Control.PRESET_FULL_RECT)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_root.add_child(mask)

	pause_stage = Control.new()
	pause_stage.position = Vector2(600, 276)
	pause_stage.size = Vector2(720, 528)
	# 1:1 绘制：不做非整数缩放，避免文字发糊
	pause_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_root.add_child(pause_stage)

	_build_pause_panel()
	_build_quit_confirm()

func _build_pause_panel() -> void:
	pause_panel = Control.new()
	pause_panel.size = Vector2(720, 528)
	pause_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pause_stage.add_child(pause_panel)

	_add_pause_tex(pause_panel, "panel_noline.png", Vector2.ZERO)
	_add_pause_tex(pause_panel, "brand.png", Vector2(48, 28))
	_add_pause_tex(pause_panel, "title.png", Vector2(46, 61))
	_add_pause_tex(pause_panel, "paper_umbrella.png", Vector2(510, 28))

	# 音乐音量（区间 136~233）
	_add_pause_tex(pause_panel, "icon_music.png", Vector2(45, 168))
	_add_pause_tex(pause_panel, "music.png", Vector2(90, 169))
	_music_slider = _add_pause_slider(pause_panel, Vector2(255, 172), _music_value)
	_music_slider.value_changed.connect(_on_music_slider)
	_lbl_music = _add_value_label(pause_panel, "%d%%" % int(round(_music_value * 100.0)), Vector2(620, 162))

	# 音效音量（区间 234~316）
	_add_pause_tex(pause_panel, "icon_sfx.png", Vector2(45, 259))
	_add_pause_tex(pause_panel, "sfx.png", Vector2(90, 260))
	_sfx_slider = _add_pause_slider(pause_panel, Vector2(255, 263), _sfx_value)
	_sfx_slider.value_changed.connect(_on_sfx_slider)
	_lbl_sfx = _add_value_label(pause_panel, "%d%%" % int(round(_sfx_value * 100.0)), Vector2(620, 253))

	# 游戏倍速（区间 317~426 上半）
	_add_pause_tex(pause_panel, "icon_speed.png", Vector2(45, 322))
	_add_pause_tex(pause_panel, "speed.png", Vector2(90, 323))
	for i in 3:
		var chip := Button.new()
		chip.position = Vector2(303 + i * 117, 317)
		chip.size = Vector2(96, 46)
		chip.custom_minimum_size = chip.size
		chip.focus_mode = Control.FOCUS_NONE
		chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_tex_button_states(chip, "chip")
		pause_panel.add_child(chip)
		var icon := _add_pause_tex(chip, "speed_%d_off.png" % (i + 1), Vector2(27, 12))
		_speed_chips.append(chip)
		_speed_icons.append(icon)
		chip.pressed.connect(_on_speed_chip.bind(i + 1))
	_refresh_speed_chips()

	# 显示：分辨率 + 窗口模式（两个并排按钮）
	var res_lbl := _mk_label("显示", 20, C_TEXT)
	res_lbl.position = Vector2(45, 384)
	res_lbl.size = Vector2(88, 28)
	pause_panel.add_child(res_lbl)
	btn_res = _add_pause_button(pause_panel, "chip", Vector2(138, 374), Vector2(212, 46))
	lbl_res = Label.new()
	lbl_res.add_theme_font_size_override("font_size", 18)
	lbl_res.add_theme_color_override("font_color", Color(0.24, 0.17, 0.11))
	lbl_res.position = Vector2(0, 11)
	lbl_res.size = Vector2(212, 24)
	lbl_res.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_res.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_res.add_child(lbl_res)
	btn_res.pressed.connect(_cycle_resolution)
	_refresh_res_label()

	btn_mode = _add_pause_button(pause_panel, "chip", Vector2(362, 374), Vector2(212, 46))
	lbl_mode = Label.new()
	lbl_mode.add_theme_font_size_override("font_size", 18)
	lbl_mode.add_theme_color_override("font_color", Color(0.24, 0.17, 0.11))
	lbl_mode.position = Vector2(0, 11)
	lbl_mode.size = Vector2(212, 24)
	lbl_mode.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_mode.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_mode.add_child(lbl_mode)
	btn_mode.pressed.connect(_cycle_window_mode)
	_refresh_mode_label()

	# 盖掉贴图自带的 3 条分隔线（已改用 panel_noline.png，无需遮罩）

	# 继续 / 重新开始 / 退出（区间 427~518）
	btn_resume = _add_pause_button(pause_panel, "main", Vector2(45, 440), Vector2(280, 55))
	_add_pause_tex(btn_resume, "resume.png", Vector2(90, 13))
	btn_resume.pressed.connect(func(): resume_requested.emit())

	btn_restart = _add_pause_button(pause_panel, "secondary", Vector2(340, 440), Vector2(180, 55))
	var rl := Label.new()
	rl.text = "重新开始"
	rl.add_theme_font_size_override("font_size", 22)
	rl.add_theme_color_override("font_color", Color(0.26, 0.17, 0.11))
	rl.position = Vector2(0, 14)
	rl.size = Vector2(180, 28)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_restart.add_child(rl)
	btn_restart.pressed.connect(func(): restart_requested.emit())

	btn_exit_confirm = _add_pause_button(pause_panel, "secondary", Vector2(535, 440), Vector2(140, 55))
	var bh := Label.new()
	bh.text = "返回主界面"
	bh.add_theme_font_size_override("font_size", 19)
	bh.add_theme_color_override("font_color", Color(0.26, 0.17, 0.11))
	bh.position = Vector2(0, 14)
	bh.size = Vector2(140, 28)
	bh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn_exit_confirm.add_child(bh)
	btn_exit_confirm.pressed.connect(func(): back_home_requested.emit())

func _build_quit_confirm() -> void:
	confirm_layer = Control.new()
	confirm_layer.position = Vector2(100, 135)
	confirm_layer.size = Vector2(520, 258)
	confirm_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	confirm_layer.visible = false
	pause_stage.add_child(confirm_layer)

	_add_pause_tex(confirm_layer, "confirm_panel.png", Vector2.ZERO)
	_add_pause_tex(confirm_layer, "brand.png", Vector2(47, 28))
	_add_pause_tex(confirm_layer, "quit_title.png", Vector2(44, 69))

	var back_btn := _add_pause_button(confirm_layer, "cancel", Vector2(43, 162), Vector2(208, 52))
	_add_pause_tex(back_btn, "back.png", Vector2(80, 13))
	back_btn.pressed.connect(close_quit_confirm)

	btn_quit_yes = _add_pause_button(confirm_layer, "confirm", Vector2(269, 162), Vector2(208, 52))
	_add_pause_tex(btn_quit_yes, "quit_yes.png", Vector2(58, 13))
	btn_quit_yes.pressed.connect(func(): quit_requested.emit())
	btn_back = back_btn

func _add_pause_slider(parent: Control, pos: Vector2, v: float) -> PauseSlider:
	var s := PauseSlider.new(v)
	s.position = pos
	parent.add_child(s)
	return s

func _on_music_slider(v: float) -> void:
	_music_value = v
	_lbl_music.text = "%d%%" % int(round(v * 100.0))
	music_volume_changed.emit(v)

func _on_sfx_slider(v: float) -> void:
	_sfx_value = v
	_lbl_sfx.text = "%d%%" % int(round(v * 100.0))
	sfx_volume_changed.emit(v)

func _on_speed_chip(x: int) -> void:
	if x == _pause_speed:
		return
	_pause_speed = x
	_refresh_speed_chips()
	speed_selected.emit(x)

func _refresh_speed_chips() -> void:
	for i in _speed_chips.size():
		var b: Button = _speed_chips[i]
		var on := _pause_speed == i + 1
		b.add_theme_stylebox_override("normal", _pause_style("chip_selected" if on else "chip_normal"))
		b.add_theme_stylebox_override("hover", _pause_style("chip_selected" if on else "chip_hover"))
		b.add_theme_stylebox_override("pressed", _pause_style("chip_pressed"))
		_speed_icons[i].texture = load("res://assets/ui/pause/speed_%d_%s.png" % [i + 1, "on" if on else "off"])

func _on_res_chip(idx: int) -> void:
	if idx == res_index:
		return
	res_index = idx
	_refresh_res_label()
	resolution_selected.emit(idx)

const RES_LABELS := ["1280 × 720", "1600 × 900", "1920 × 1080", "跟随屏幕"]

func _cycle_resolution() -> void:
	res_index = (res_index + 1) % RES_LABELS.size()
	_refresh_res_label()
	resolution_selected.emit(res_index)

func _refresh_res_label() -> void:
	if lbl_res != null:
		lbl_res.text = RES_LABELS[res_index] + "  ▸"

func _cycle_window_mode() -> void:
	window_mode_index = (window_mode_index + 1) % WIN_LABELS.size()
	_refresh_mode_label()
	window_mode_selected.emit(window_mode_index)

func _refresh_mode_label() -> void:
	if lbl_mode != null:
		lbl_mode.text = WIN_LABELS[window_mode_index] + "  ▸"

func _refresh_res_chips() -> void:
	_refresh_res_label()

func show_pause(speed_now: int) -> void:
	_pause_speed = clampi(speed_now, 1, 3)
	_refresh_speed_chips()
	close_quit_confirm()
	pause_root.visible = true
	pause_root.move_to_front()
	# 主菜单进来时只保留「继续」，并铺满整行；游戏内是三颗按钮
	btn_restart.visible = not settings_from_menu
	btn_exit_confirm.visible = not settings_from_menu
	btn_resume.position = Vector2(45, 448)
	if settings_from_menu:
		btn_resume.size = Vector2(630, 55)
	else:
		btn_resume.size = Vector2(280, 55)
	# resume 文字图始终居中
	if btn_resume.get_child_count() > 0:
		var icon = btn_resume.get_child(0)
		if icon is TextureRect and icon.texture != null:
			icon.position = Vector2((btn_resume.size.x - icon.texture.get_width()) * 0.5, 13)
	settings_from_menu = false

func hide_pause() -> void:
	pause_root.visible = false

func is_pause_open() -> bool:
	return pause_root.visible

## 退出确认框是从哪儿打开的（主菜单 / 游戏内暂停页）
var quit_from_menu := false

func open_quit_confirm(from_menu: bool = false) -> void:
	quit_from_menu = from_menu
	pause_root.visible = true
	pause_root.move_to_front()
	pause_panel.visible = false
	confirm_layer.visible = true

func close_quit_confirm() -> void:
	confirm_layer.visible = false
	# 从主菜单点「退出」时不能把暂停页露出来（那就是「取消后跳到设置界面」的来源）
	if quit_from_menu:
		quit_from_menu = false
		settings_from_menu = false
		pause_root.visible = false
	else:
		pause_panel.visible = true

## ESC 的统一入口：按「最上层优先」逐级关闭。
## 返回 true 表示这次 ESC 已被界面吃掉，主循环不要再处理。
func handle_escape() -> bool:
	# 1) 退出确认框 → 取消
	if confirm_layer != null and confirm_layer.visible:
		close_quit_confirm()
		return true
	# 2) 暂停 / 设置层
	if pause_root != null and pause_root.visible:
		if settings_from_menu:
			# 从主菜单进来的设置：关掉，回主菜单
			settings_from_menu = false
			pause_root.visible = false
			pause_panel.visible = true
			menu_root.visible = true
			return true
		# 游戏内暂停：ESC = 继续
		resume_requested.emit()
		return true
	# 3) 图鉴 / 操作说明 → 回主菜单
	if guide_layer != null and guide_layer.visible:
		close_guide()
		return true
	if controls_layer != null and controls_layer.visible:
		close_controls()
		return true
	# 4) 主菜单 / 开场 / 结算：ESC 留给主循环决定（主菜单上不做事）
	if menu_root != null and menu_root.visible:
		return true
	if opening_layer != null and opening_layer.visible:
		return true
	return false

func set_pause_available(v: bool) -> void:
	btn_pause.visible = v

# ---------------- 滑杆（track + fill + thumb，拖动实时生效） ----------------
class PauseSlider:
	extends Control
	signal value_changed(v: float)

	const TRACK_W := 332.0
	const THUMB_W := 20.0
	var value := 0.8
	var _fill: TextureRect
	var _thumb: TextureRect
	var _dragging := false

	func _init(v: float) -> void:
		value = clampf(v, 0.0, 1.0)
		size = Vector2(TRACK_W, 24)
		custom_minimum_size = size
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_tex("slider_track.png", Rect2(0, 8, TRACK_W, 8))
		_fill = _tex("slider_fill.png", Rect2(0, 8, 0, 8))
		_thumb = _tex("slider_thumb.png", Rect2(0, 0, THUMB_W, 24))
		_refresh()

	func _tex(file: String, r: Rect2) -> TextureRect:
		var t := TextureRect.new()
		t.texture = load("res://assets/ui/pause/" + file)
		t.position = r.position
		t.size = r.size
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(t)
		return t

	func set_value(v: float) -> void:
		value = clampf(v, 0.0, 1.0)
		_refresh()
		value_changed.emit(value)

	func _refresh() -> void:
		var w := value * (TRACK_W - THUMB_W)
		_fill.size = Vector2(w, 8.0)
		_thumb.position = Vector2(w, 0.0)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_dragging = true
			_set_from_x(event.position.x)
			accept_event()

	func _input(event: InputEvent) -> void:
		if not _dragging:
			return
		if event is InputEventMouseMotion:
			_set_from_x(get_local_mouse_position().x)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_dragging = false
			get_viewport().set_input_as_handled()

	func _set_from_x(x_in: float) -> void:
		var v := clampf((x_in - 10.0) / (TRACK_W - THUMB_W), 0.0, 1.0)
		if is_equal_approx(v, value):
			return
		value = v
		_refresh()
		value_changed.emit(value)

func is_point_on_ui(pos: Vector2) -> bool:
	if pause_root != null and pause_root.visible:
		return true
	if build_menu.visible and build_menu.get_global_rect().has_point(pos):
		return true
	if tower_panel.visible and tower_panel.get_global_rect().has_point(pos):
		return true
	if result_root.visible:
		return true
	if pos.y < 96 or pos.y > 1000:
		return true
	return false
