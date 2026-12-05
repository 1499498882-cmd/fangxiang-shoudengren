extends SceneTree

func _init() -> void:
	for n in ["yard_small_a", "yard_small_b", "yard_large_a", "yard_large_b", "yard_short_a", "yard_short_b", "yard_floor", "wall_seg", "wall_corner", "yard_gate"]:
		var p := "res://assets/art2/yards/%s.png" % n
		var t = load(p)
		print(n, " exists=", ResourceLoader.exists(p), " loaded=", t != null, " size=", (t.get_size() if t else Vector2.ZERO))
	quit()
