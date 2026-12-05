extends SceneTree

func _init() -> void:
	for p in ["res://assets/art2/fence/fence_h.png", "res://assets/art2/fence/fence_v.png", "res://assets/art2/fence/fence_post.png"]:
		var t = load(p)
		print(p, " exists=", ResourceLoader.exists(p), " loaded=", t != null, " size=", (t.get_size() if t else Vector2.ZERO))
	quit()
