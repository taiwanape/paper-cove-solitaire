## 紙灣接龍：花色圖形（全部以程式即時繪製的原創幾何形狀，不使用任何外部圖檔或字型符號）
extends RefCounted

static var _cache := {}

## 回傳以 (0,0) 為中心、約 1×1 大小的多邊形列表
static func shapes(suit: int) -> Array:
	if _cache.has(suit):
		return _cache[suit]
	var out: Array = []
	match suit:
		0: # 黑桃：倒過來的心形＋底座
			var h := _heart(36)
			var p := PackedVector2Array()
			for v in h:
				p.append(Vector2(v.x, -v.y - 0.08))
			out.append(p)
			out.append(PackedVector2Array([Vector2(0, 0.05), Vector2(0.2, 0.48), Vector2(-0.2, 0.48)]))
		1: # 紅心
			out.append(_heart(36))
		2: # 梅花：三個圓＋底座
			out.append(_circle(Vector2(0, -0.22), 0.22, 20))
			out.append(_circle(Vector2(-0.24, 0.1), 0.22, 20))
			out.append(_circle(Vector2(0.24, 0.1), 0.22, 20))
			out.append(PackedVector2Array([Vector2(0, -0.05), Vector2(0.18, 0.48), Vector2(-0.18, 0.48)]))
		3: # 方塊：略帶弧度的菱形
			var d := PackedVector2Array()
			var n := 10
			var corners := [Vector2(0, -0.5), Vector2(0.38, 0), Vector2(0, 0.5), Vector2(-0.38, 0)]
			for i in 4:
				var a: Vector2 = corners[i]
				var b: Vector2 = corners[(i + 1) % 4]
				for k in n:
					var t := float(k) / n
					var mid := a.lerp(b, t)
					var bow := sin(t * PI) * 0.035
					d.append(mid - mid.normalized() * bow)
			out.append(d)
	_cache[suit] = out
	return out

static func _heart(steps: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in steps:
		var t := TAU * float(i) / steps
		var x := 16.0 * pow(sin(t), 3)
		var y := 13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)
		p.append(Vector2(x / 34.0, -y / 34.0 + 0.05))
	return p

static func _circle(c: Vector2, r: float, steps: int) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in steps:
		var a := TAU * float(i) / steps
		p.append(c + Vector2(cos(a), sin(a)) * r)
	return p

static func draw(ci: CanvasItem, suit: int, center: Vector2, size: float, color: Color) -> void:
	for poly in shapes(suit):
		var pts := PackedVector2Array()
		for v in poly:
			pts.append(center + v * size)
		ci.draw_colored_polygon(pts, color)
