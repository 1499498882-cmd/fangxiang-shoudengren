extends SceneTree
func _init() -> void:
	for n in ["tea_source", "tea_ring", "tea_slow", "lantern_bolt", "lantern_hit",
			"lacquer_one", "lacquer_two", "lacquer_bloom", "lacquer_stroke",
			"tower_lantern", "tower_jasmine", "tower_lacquer"]:
		var t = load("res://tower_fx/%s.png" % n)
		if t == null:
			print("  NULL  ", n)
		else:
			print("  OK    %-14s %s" % [n, str(t.get_size())])
	quit()
