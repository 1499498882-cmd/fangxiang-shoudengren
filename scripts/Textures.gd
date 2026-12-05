class_name Textures
extends RefCounted
## 程序生成的光斑纹理（不依赖外部素材），用于批量绘制馋妖与子弹
## draw_circle 每次都要三角化多边形，数量一多就掉帧；
## 预渲染成纹理后用 draw_texture_rect 绘制，性能高一个量级。

static var _blob: Texture2D
static var _disc: Texture2D
static var _ring: Texture2D

## 柔和光斑：三个高斯核叠加，中心亮、边缘软
static func blob() -> Texture2D:
	if _blob != null:
		return _blob
	var s := 96
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := Vector2(s * 0.5, s * 0.5)
	for y in s:
		for x in s:
			var p := Vector2(x, y) - c
			var a: float = _gauss(p, Vector2(0, 0), 26.0)
			a = maxf(a, _gauss(p, Vector2(-15, 6), 17.0) * 0.92)
			a = maxf(a, _gauss(p, Vector2(16, 4), 16.0) * 0.9)
			a = maxf(a, _gauss(p, Vector2(0, -2), 34.0) * 0.55)
			a = clampf(a, 0.0, 1.0)
			a = pow(a, 0.75)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_blob = ImageTexture.create_from_image(img)
	return _blob

## 实心小圆（子弹）
static func disc() -> Texture2D:
	if _disc != null:
		return _disc
	var s := 32
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := s * 0.5
	for y in s:
		for x in s:
			var d := Vector2(x + 0.5 - c, y + 0.5 - c).length() / c
			var a: float = clampf(1.15 - d, 0.0, 1.0)
			a = pow(a, 0.55)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_disc = ImageTexture.create_from_image(img)
	return _disc

static func _gauss(p: Vector2, center: Vector2, sigma: float) -> float:
	var d := p - center
	return exp(-d.length_squared() / (2.0 * sigma * sigma))
