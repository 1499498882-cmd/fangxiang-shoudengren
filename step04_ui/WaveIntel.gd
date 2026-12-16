extends Control
## 1920×1080 逻辑画布。只显示已生成的队列，不接管输入、计时或 AI。
## 先在备战开始调用 prime()，再用 present() 切换显示。用 reset_intel() 清空。
const GATES = ["left", "main", "right"]
const LANES = {"left":"上巷", "main":"主街", "right":"下巷"}
const TYPES = ["mist", "fast_mist", "thick_mist"]
const NAMES = ["角怪", "黄鼬", "野猪"]
const PORTRAITS = ["imp","weasel","boar"]
const TITLES = {"probe":"主街试探", "side_split":"两巷分进", "main_charge":"主街突进", "thick_front":"野猪打头阵"}
const ORDER = ["probe","main_charge","side_split","thick_front"]
const GOLD = Color("#ffda89")
const CREAM = Color("#fff1d7")
const LIGHT = Color("#bcd6d3")
const MINT = Color("#9bedd1")
const ART = {
	"fish":preload("art/fish.png"), "drum":preload("art/drum.png"),
	"letter":preload("art/letter.png"), "scroll":preload("art/scroll.png"),
	"imp":preload("art/imp.png"),"weasel":preload("art/weasel.png"),"boar":preload("art/boar.png"),
	"card_imp":preload("art/card_imp.png"),"card_weasel":preload("art/card_weasel.png"),"card_boar":preload("art/card_boar.png"),
	"gate_busy":preload("art/gate_busy.png"),"gate_normal":preload("art/gate_normal.png"),
	"gate_focus":preload("art/gate_focus.png"),"gate_empty":preload("art/gate_empty.png"),
	"bar":preload("art/intel_bar.png"),"tag":preload("art/source_tag.png"),
	"scores":preload("art/score_board.png"),"pick":preload("art/score_pick.png")
}

## 仅当顶栏右侧调试计数已隐藏，且有真正的候选得分时使用。
@export var show_scores := false:
	set(value):
		show_scores = value
		queue_redraw()
@export var gate_y := Vector3i(302,582,862)
@export var ui_font: Font
var wave := 0
var plan := ""
var total := 0
var counts := {}
var sums := {}
var crowded := ""
var focus_gate := ""
var in_battle := false
var show_banner := true
var record: Dictionary = {}
var score_rows: Array = []
var _run_id := 0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func reset_intel() -> void:
	hide()
	wave = 0
	_run_id = 0
	total = 0
	plan = ""
	focus_gate = ""
	crowded = ""
	in_battle = false
	show_banner = true
	counts.clear()
	sums.clear()
	score_rows.clear()
	record.clear()
	queue_redraw()

## number 从 1 开始。只读一次 pending_queue，清空原队列不影响这份快照。
func prime(number: int, plan_id: String, queue: Array, decision: Dictionary = {}) -> bool:
	reset_intel()
	if number <= 0 or queue.is_empty():
		return false
	for k in GATES:
		counts[k] = [0,0,0]
		sums[k] = 0
	counts[""] = [0,0,0]
	for entry in queue:
		if not (entry is Dictionary) or not entry.get("gate") in GATES or not entry.get("kind") in TYPES:
			reset_intel()
			return false
		var g: String = entry["gate"]
		var i := TYPES.find(entry["kind"])
		counts[g][i] += 1
		counts[""][i] += 1
		sums[g] += 1
	wave = number
	plan = plan_id
	total = queue.size()
	var high = sums.values().max()
	if sums.values().count(high) == 1:
		crowded = sums.find_key(high)
	if int(decision.get("wave",-1)) == wave and decision.get("plan","") == plan:
		record = decision.duplicate(true)
		_load_scores()
	show()
	queue_redraw()
	return true

## v0.2 便捷接口。每一波只收集一次队列，切换存档、新局或波次时失效。
## 返回值表示底栏是否由本控件占用。暂停或上层菜单可传 suppress = true。
func sync_wave(sim, hover_gate := "", build_priority := false, suppress := false) -> bool:
	if sim == null:
		reset_intel()
		return false
	if suppress:
		hide()
		return false
	var run_id: int = sim.get_instance_id()
	var n: int = int(sim.wave_index) + 1
	var fighting: bool = sim.wave_running
	if not fighting and not sim.can_start_wave():
		reset_intel()
		return false
	if run_id != _run_id or wave != n:
		reset_intel()
		if fighting or sim.pending_queue.is_empty():
			return false
		var log_item: Dictionary = {}
		if not sim.decision_log.is_empty() and sim.decision_log.back() is Dictionary:
			log_item = sim.decision_log.back()
		if not prime(n,sim.next_plan_id,sim.pending_queue,log_item):
			return false
		_run_id = run_id
	if (fighting and sim.current_plan != plan) or (not fighting and sim.next_plan_id != plan):
		reset_intel()
		return false
	present(hover_gate,build_priority,fighting)
	return visible and show_banner

func _source() -> String:
	match str(record.get("source","")):
		"内置评分","内置评估器","local","builtin": return "内置评分"
		"外部文件","Agentia 平台决策文件","external","file": return "外部文件"
	return "出怪预告"

func _load_scores() -> void:
	if _source() != "内置评分":
		return
	var rows = record.get("scores",[])
	if not rows is Array or rows.size() < 2 or rows.size() > 3:
		return
	var by_id := {}
	for r in rows:
		if not r is Dictionary or not r.get("plan") in ORDER or by_id.has(r.plan):
			return
		if typeof(r.get("score")) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(float(r.score)):
			return
		by_id[r.plan] = r.score
	if by_id.has(plan):
		for k in ORDER:
			if by_id.has(k):
				score_rows.append([k,by_id[k]])

## build_priority 为真时让出底栏给选格、塔面板或改道提示。
func present(hover_gate: String = "", build_priority: bool = false, fighting: bool = false) -> void:
	if total == 0:
		hide()
		return
	var k := hover_gate if hover_gate in GATES and not fighting and not build_priority else ""
	var want_banner := not build_priority
	visible = want_banner or not fighting
	if focus_gate == k and in_battle == fighting and show_banner == want_banner:
		return
	focus_gate = k
	in_battle = fighting
	show_banner = want_banner
	queue_redraw()

func _weak_lane() -> String:
	# 只有评分器真用过这三路估计承伤，且差距不是并列时，才说明薄弱处。
	if _source() != "内置评分" or record.get("used_damage",false) != true:
		return ""
	var values = record.get("estimated_damage",{})
	if not values is Dictionary:
		return ""
	var ordered: Array = []
	for g in GATES:
		if typeof(values.get(g)) not in [TYPE_FLOAT, TYPE_INT]:
			return ""
		var v := float(values[g])
		if v < 0 or not is_finite(v):
			return ""
		ordered.append(snappedf(v,0.1))
	var lo = ordered.min()
	if ordered.count(lo) != 1:
		return ""
	return GATES[ordered.find(lo)]

func _advice(g: String) -> String:
	var fast: int = counts[g][1]
	var heavy: int = counts[g][2]
	if fast >= heavy and fast > 0:
		return "有 %d 只黄鼬，可在回弯处摆茶摊。" % fast
	if heavy > 0:
		return "有 %d 只野猪，试把漆器铺摆在弯道内侧。" % heavy
	return "有 %d 只角怪，可在交汇处摆花灯摊。" % counts[g][0]

# 仅在旧版记录给出三个覆盖率时描述该项，不把覆盖率说成估计承伤。
func _coverage_fact() -> String:
	if _source() != "内置评分" or record.get("used_damage",false) == true:
		return ""
	var cv = record.get("coverage",{})
	if not (cv is Dictionary):
		return ""
	var ratios := {}
	for g in GATES:
		if not (cv.get(g) is Dictionary) or typeof(cv[g].get("ratio")) not in [TYPE_FLOAT, TYPE_INT]:
			return ""
		var a := float(cv[g]["ratio"])
		if not is_finite(a) or a < 0 or a > 1:
			return ""
		ratios[g] = snappedf(a,0.001)
	if plan == "side_split" and ratios.main > maxf(ratios.left,ratios.right) and sums.left > 0 and sums.right > 0:
		return "决策时主街覆盖率最高，两条侧巷共来 %d 只。" % (sums.left + sums.right)
	if plan == "main_charge" and ratios.main < minf(ratios.left,ratios.right) and sums.main > 0:
		return "决策时主街覆盖率最低，主街将来 %d 只。" % sums.main
	return ""

func summary() -> String:
	if total == 0:
		return ""
	if in_battle:
		return "整波阵容已锁定。守住通往鱼丸摊的路！"
	if focus_gate != "":
		if sums[focus_gate] == 0:
			return "这波没有馋鬼从%s来，看看另外两路吧。" % LANES[focus_gate]
		return LANES[focus_gate] + _advice(focus_gate)
	var weak := _weak_lane()
	if weak != "" and sums[weak] > 0:
		return "决策时%s最薄弱，%s" % [LANES[weak],_advice(weak)]
	var fact := _coverage_fact()
	if fact != "":
		return fact
	if crowded != "":
		return "%s来得最多，共 %d 只。移到入口查看阵容。" % [LANES[crowded],sums[crowded]]
	return "上巷 %d 只，主街 %d 只，下巷 %d 只。" % [sums.left,sums.main,sums.right]

func _art(id: String, x: int, y: int, w := 0, h := 0, alpha := 1.0) -> void:
	var t: Texture2D = ART[id]
	var dims := Vector2(w,h) if w > 0 else t.get_size()
	draw_texture_rect(t,Rect2(Vector2(x,y),dims),false,Color(1,1,1,alpha))

func _text(s: String,x: int,y: int,width: int,px: int,c: Color,center := false) -> void:
	var f: Font = ui_font if ui_font != null else get_theme_default_font()
	var anchor := HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	while px > 18 and f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x > width:
		px -= 1
	var pos := Vector2(x,roundi(y + (f.get_ascent(px)-f.get_descent(px))*0.5))
	draw_string(f,pos+Vector2(0,1),s,anchor,width,px,Color(0.02,0.04,0.06,0.9))
	draw_string(f,pos,s,anchor,width,px,c)

func _draw() -> void:
	if total <= 0:
		return
	if not in_battle:
		for i in GATES.size():
			var g: String = GATES[i]
			var y: int = gate_y[i]
			var mode := "normal"
			if sums[g] == 0: mode = "empty"
			elif crowded == g: mode = "busy"
			if focus_gate == g: mode = "focus"
			_art("gate_"+mode,6,y-41)
			var ink := LIGHT if mode == "empty" else (MINT if mode == "focus" else GOLD)
			_text(LANES[g],8,y-20,90,22,ink,true)
			_text("%d 只" % sums[g],8,y+14,90,25,CREAM if sums[g] > 0 else LIGHT,true)
	if not show_banner:
		return
	_art("bar",13,996)
	var icon := "drum" if in_battle else ("letter" if focus_gate != "" else "fish")
	_art(icon,33,1001,66,66)
	var title := "馋鬼来袭" if in_battle else ("巷口来信" if focus_gate != "" else "灯市快报")
	_text(title,103,1019,108,25,GOLD,true)
	_text("第 %d 波" % wave,103,1050,108,21,CREAM,true)
	var headline: String = TITLES.get(plan,"本波阵容")
	if plan == "thick_front" and counts[""][2] == 0:
		headline = "前排掩护"
	var tag := _source()
	var number := total
	if focus_gate != "":
		headline = LANES[focus_gate] + "来客"
		tag = "入口明细"
		number = sums[focus_gate]
	_text(headline,257,1018,172,26,GOLD)
	_art("tag",435,1004)
	_text(tag,456,1018,89,20,MINT,true)
	_text("共 %d 只"%number,697,1018,132,23,CREAM,true)
	_text(summary(),257,1050,582,22,CREAM)
	for i in 3:
		var x := 868+i*181
		var n: int = counts[focus_gate][i]
		var a := 1.0 if n > 0 else 0.52
		_art("card_"+PORTRAITS[i],x,1003,0,0,a)
		_art(PORTRAITS[i],x+4,1002,61,61,a)
		_text(NAMES[i],x+74,1021,82,20,LIGHT,true)
		_text("× %d" % n,x+74,1047,82,23,GOLD if n > 0 else LIGHT,true)
	if not in_battle and show_scores and not score_rows.is_empty():
		_art("scores",963,14)
		_art("scroll",974,21,50,50)
		_text("方案得分",1029,46,93,21,GOLD)
		for i in score_rows.size():
			var k: String = score_rows[i][0]
			var xx := 1138+i*226
			if k == plan:
				_art("pick",xx,23)
			_text(TITLES[k],xx+22,46,115,20,GOLD if k == plan else LIGHT)
			_text("%.2f"%score_rows[i][1],xx+137,46,76,21,CREAM,true)
