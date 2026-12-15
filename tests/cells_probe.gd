extends SceneTree
func _init() -> void:
	var map := MapData.new()
	for y in [6, 7, 8, 9]:
		var ok: Array = []
		for x in range(0, 30):
			if map.is_buildable(Vector2i(x, y)):
				ok.append(x)
		print("y=%d 可建 x: %s" % [y, str(ok)])
	quit()
