extends SceneTree
func _init() -> void:
	var map := MapData.new()
	for y in [4, 5, 10, 11, 12]:
		var ok: Array = []
		for x in range(0, 30):
			if map.is_buildable(Vector2i(x, y)):
				ok.append(x)
		print("y=%d: %s" % [y, str(ok)])
	quit()
