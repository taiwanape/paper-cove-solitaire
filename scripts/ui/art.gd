## 紙灣接龍：美術繪製（全部以程式即時繪製的原創圖形：牌面、牌背、背景、按鈕、圖示、標誌）
## 只負責「怎麼畫」，不含任何規則或遊戲狀態。
extends RefCounted

const Cards := preload("res://scripts/rules/cards.gd")
const Suits := preload("res://scripts/ui/suit_shapes.gd")

# ---- 調色盤：「午後的紙灣」——暖色天空、層層紙雕海浪、米白紙牌
const PAPER := Color("fffaf0")
const PAPER_SHADE := Color("f1e6cf")
const PAPER_EDGE := Color("dccbaa")
const INK := Color("24364a")
const CORAL := Color("d9473a")
const GOLD := Color("f6b940")
const GOLD_DEEP := Color("d68f1c")
const MINT := Color("8ef0d4")
const NAVY := Color("1f3b5a")
const SKY_TOP := Color("ffe9c4")
const SKY_LOW := Color("ffc9a0")
const SUN := Color("ffbf5e")
const SEA := [Color("8ad6c9"), Color("5bbdb3"), Color("37999a"), Color("237a82"), Color("1a5f6b")]
const TABLE_TOP := Color("2f8e8b")
const TABLE_BOTTOM := Color("1b5c66")
const BTN_CORAL := Color("f2795a")
const BTN_TEAL := Color("2fa79c")
const BTN_SAND := Color("f4d79c")
const BTN_NAVY := Color("3b5f86")
const BTN_GOLD := Color("f5b63c")

static var font_regular: Font
static var font_bold: Font
static var font_round: Font

# ============================================================== 基本形狀
static func rounded(ci: CanvasItem, r: Rect2, color: Color, radius: float, border := 0.0, border_color := Color.TRANSPARENT) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(int(max(radius, 0.0)))
	sb.corner_detail = 6
	sb.anti_aliasing = true
	if border > 0.0:
		sb.border_color = border_color
		sb.set_border_width_all(int(ceil(border)))
	ci.draw_style_box(sb, r)

static func rounded_outline(ci: CanvasItem, r: Rect2, color: Color, radius: float, width: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.border_color = color
	sb.set_border_width_all(int(ceil(width)))
	sb.set_corner_radius_all(int(radius))
	sb.corner_detail = 6
	ci.draw_style_box(sb, r)

## 柔和陰影：疊幾層半透明圓角矩形
static func soft_shadow(ci: CanvasItem, r: Rect2, radius: float, strength := 0.25, spread := 6.0, offset := Vector2(0, 3)) -> void:
	for i in 3:
		var g := spread * (i + 1) / 3.0
		rounded(ci, r.grow(g * 0.5).grow_individual(0, 0, 0, g * 0.3), Color(0.03, 0.12, 0.16, strength / (i + 2.0)), radius + g * 0.5)
	rounded(ci, Rect2(r.position + offset, r.size), Color(0.03, 0.12, 0.16, strength), radius)

static func vgradient(ci: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))

static func glow(ci: CanvasItem, center: Vector2, radius: float, color: Color, rings := 8) -> void:
	for i in rings:
		var k := 1.0 - float(i) / rings
		ci.draw_circle(center, radius * k, Color(color, color.a * 0.18))

## 虛線圓角框（可放位置提示用）
static func dashed_rect(ci: CanvasItem, r: Rect2, color: Color, width := 2.0, dash := 7.0, phase := 0.0) -> void:
	var pts := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
	for s in 4:
		var a: Vector2 = pts[s]
		var b: Vector2 = pts[s + 1]
		var length := a.distance_to(b)
		var dir: Vector2 = (b - a) / max(length, 0.001)
		var t := fposmod(phase, dash * 2.0) - dash * 2.0
		while t < length:
			var t0: float = max(t, 0.0)
			var t1: float = min(t + dash, length)
			if t1 > t0:
				ci.draw_line(a + dir * t0, a + dir * t1, color, width, true)
			t += dash * 2.0

# ============================================================== 文字
static func text(ci: CanvasItem, t: String, pos: Vector2, fs: int, color: Color, font: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	ci.draw_string(font if font != null else font_regular, pos, t, align, width, fs, color)

static func text_outlined(ci: CanvasItem, t: String, pos: Vector2, fs: int, fill: Color, outline: Color, outline_size: int, font: Font = null, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var f := font if font != null else font_bold
	ci.draw_string_outline(f, pos, t, align, width, fs, outline_size, outline)
	ci.draw_string(f, pos, t, align, width, fs, fill)

static func text_width(t: String, fs: int, font: Font = null) -> float:
	return (font if font != null else font_regular).get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x

# ============================================================== 牌面
## r 為牌的矩形（可在 draw_set_transform 之下以區域座標呼叫）
static func card_face(ci: CanvasItem, r: Rect2, card: int, selected := false, dim := 0.0) -> void:
	var cw := r.size.x
	var ch := r.size.y
	var rad := cw * 0.13
	var red := Cards.is_red(card)
	var col := CORAL if red else INK
	var rank := Cards.rank_of(card)
	var suit := Cards.suit_of(card)
	# 陰影＋紙身
	rounded(ci, Rect2(r.position + Vector2(0, max(cw * 0.035, 1.2)), r.size), Color(0.02, 0.1, 0.14, 0.30), rad)
	rounded(ci, r, PAPER if not selected else Color("fff6d8"), rad, 1.0, PAPER_EDGE if not selected else GOLD_DEEP)
	# 上緣受光、下緣紙色略深（像一張有厚度的厚紙）
	var band := Rect2(r.position.x + rad * 0.6, r.end.y - ch * 0.10, cw - rad * 1.2, ch * 0.065)
	ci.draw_rect(band, Color(PAPER_SHADE, 0.55))
	# 內框細線（大牌時才畫）
	if cw >= 58.0:
		rounded_outline(ci, r.grow(-cw * 0.055), Color(col, 0.16), rad * 0.7, 1.0)
	# 左上：大點數；右上：小花色
	var fs := int(clamp(cw * 0.43, 13.0, 44.0))
	var label: String = Cards.RANK_LABELS[rank - 1]
	var fsx := fs if label != "10" else int(fs * 0.84)
	var tx := r.position.x + cw * (0.075 if label != "10" else 0.04)
	ci.draw_string(font_bold, Vector2(tx, r.position.y + fs * 0.97), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsx, col)
	var ss := cw * 0.29
	Suits.draw(ci, suit, Vector2(r.end.x - ss * 0.62 - cw * 0.05, r.position.y + fs * 0.60), ss, col)
	# 中央
	var mid := r.position + Vector2(cw * 0.5, ch * (0.66 if rank >= 11 or rank == 1 else 0.63))
	if rank >= 11:
		var mr := cw * 0.31
		ci.draw_circle(mid, mr, Color(col, 0.10))
		ci.draw_arc(mid, mr, 0, TAU, 40, Color(col, 0.55), max(1.2, cw * 0.025), true)
		# 外圈小點：像郵戳齒孔
		var dots := 14
		for i in dots:
			var a := TAU * i / dots
			ci.draw_circle(mid + Vector2(cos(a), sin(a)) * mr * 1.22, max(0.8, cw * 0.014), Color(col, 0.35))
		emblem(ci, rank, mid, cw * 0.40, col)
	elif rank == 1:
		ci.draw_arc(mid, cw * 0.33, 0, TAU, 40, Color(col, 0.25), max(1.0, cw * 0.02), true)
		Suits.draw(ci, suit, mid, cw * 0.50, col)
	else:
		Suits.draw(ci, suit, mid, cw * 0.48, col)
	# 右下：紙角摺痕（本作牌面的識別）
	var f := cw * 0.16
	var c := r.end - Vector2(cw * 0.02, cw * 0.02)
	ci.draw_colored_polygon(PackedVector2Array([c - Vector2(f, 0), c - Vector2(0, f), c - Vector2(f, f) * 0.92]), Color(col, 0.13))
	ci.draw_line(c - Vector2(f, 0), c - Vector2(0, f), Color(col, 0.22), 1.0, true)
	if dim > 0.0:
		rounded(ci, r, Color(0.1, 0.2, 0.25, dim), rad)

## 人頭牌徽記：K 皇冠、Q 扇貝、J 船錨（本作自創的海灣主題）
static func emblem(ci: CanvasItem, rank: int, c: Vector2, s: float, col: Color) -> void:
	var w: float = max(1.4, s * 0.075)
	match rank:
		13:
			var pts := PackedVector2Array()
			for p in [Vector2(-0.48, 0.32), Vector2(-0.48, -0.22), Vector2(-0.24, 0.04), Vector2(0, -0.38), Vector2(0.24, 0.04), Vector2(0.48, -0.22), Vector2(0.48, 0.32)]:
				pts.append(c + p * s)
			ci.draw_colored_polygon(pts, col)
			for p in [Vector2(-0.48, -0.26), Vector2(0, -0.43), Vector2(0.48, -0.26)]:
				ci.draw_circle(c + p * s, s * 0.075, col)
			ci.draw_line(c + Vector2(-0.4, 0.2) * s, c + Vector2(0.4, 0.2) * s, PAPER, w * 0.8, true)
		12:
			var center := c + Vector2(0, 0.28) * s
			var pts2 := PackedVector2Array([center])
			for i in 13:
				var a := PI + PI * i / 12.0
				var rr := s * (0.56 + 0.04 * sin(i * PI))
				pts2.append(center + Vector2(cos(a), sin(a)) * rr)
			ci.draw_colored_polygon(pts2, col)
			for i in range(1, 6):
				var a2 := PI + PI * i / 6.0
				ci.draw_line(center, center + Vector2(cos(a2), sin(a2)) * s * 0.5, PAPER, w * 0.7, true)
			ci.draw_colored_polygon(PackedVector2Array([center + Vector2(-0.14, 0) * s, center + Vector2(0.14, 0) * s, center + Vector2(0.09, 0.12) * s, center + Vector2(-0.09, 0.12) * s]), col)
		11:
			ci.draw_arc(c + Vector2(0, -0.36) * s, s * 0.09, 0, TAU, 20, col, w, true)
			ci.draw_line(c + Vector2(0, -0.27) * s, c + Vector2(0, 0.40) * s, col, w * 1.3, true)
			ci.draw_line(c + Vector2(-0.22, -0.14) * s, c + Vector2(0.22, -0.14) * s, col, w * 1.1, true)
			ci.draw_arc(c + Vector2(0, 0.02) * s, s * 0.38, 0.12 * PI, 0.88 * PI, 20, col, w * 1.2, true)
			for sx in [-1.0, 1.0]:
				var tip := c + Vector2(0.38 * cos(0.12 * PI) * sx, 0.02 + 0.38 * sin(0.12 * PI)) * s
				tip = c + Vector2(sx * 0.38 * cos(0.12 * PI), 0.02 + 0.38 * sin(0.12 * PI)) * s
				ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(0, -0.12) * s, tip + Vector2(sx * 0.1, 0.02) * s, tip + Vector2(-sx * 0.06, 0.02) * s]), col)

# ============================================================== 牌背
static func card_back(ci: CanvasItem, r: Rect2) -> void:
	var cw := r.size.x
	var rad := cw * 0.13
	rounded(ci, Rect2(r.position + Vector2(0, max(cw * 0.035, 1.2)), r.size), Color(0.02, 0.1, 0.14, 0.30), rad)
	rounded(ci, r, PAPER, rad, 1.0, PAPER_EDGE)
	var inner := r.grow(-cw * 0.07)
	rounded(ci, inner, Color("2b5d86"), rad * 0.7)
	# 波浪紋：一列列小正弦波
	var rows := 7
	for i in rows:
		var y := inner.position.y + inner.size.y * (i + 0.5) / rows
		var pts := PackedVector2Array()
		var steps := 10
		for k in steps + 1:
			var x := inner.position.x + inner.size.x * 0.08 + inner.size.x * 0.84 * k / steps
			pts.append(Vector2(x, y + sin(k * PI / 2.5 + i) * inner.size.y * 0.018))
		ci.draw_polyline(pts, Color(1, 1, 1, 0.16), max(1.0, cw * 0.02), true)
	# 中央紙船
	var c := inner.get_center()
	ci.draw_circle(c, cw * 0.2, Color("234e73"))
	ci.draw_arc(c, cw * 0.2, 0, TAU, 32, GOLD, max(1.0, cw * 0.025), true)
	boat(ci, c + Vector2(0, cw * 0.03), cw * 0.24, GOLD, Color(GOLD, 0.0))
	rounded_outline(ci, inner.grow(-cw * 0.035), Color(GOLD, 0.7), rad * 0.5, max(1.0, cw * 0.018))

## 紙船（船身＋三角帆）
static func boat(ci: CanvasItem, c: Vector2, s: float, hull: Color, sail: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.6, 0.05) * s, c + Vector2(0.6, 0.05) * s, c + Vector2(0.38, 0.38) * s, c + Vector2(-0.38, 0.38) * s]), hull)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.02, -0.62) * s, c + Vector2(0.02, 0.05) * s, c + Vector2(-0.44, 0.05) * s]), hull.lightened(0.25))
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0.04, -0.5) * s, c + Vector2(0.36, 0.05) * s, c + Vector2(0.04, 0.05) * s]), hull.darkened(0.1))
	if sail.a > 0.0:
		ci.draw_line(c + Vector2(0, -0.62) * s, c + Vector2(0, 0.05) * s, sail, 1.0)

# ============================================================== 背景
## 一層紙雕海浪：填色＋上緣亮邊＋下方陰影
static func paper_wave(ci: CanvasItem, w: float, base_y: float, amp: float, freq: float, phase: float, color: Color, bottom: float) -> void:
	var pts := PackedVector2Array()
	var x := -10.0
	var top := PackedVector2Array()
	while x <= w + 20.0:
		var y := base_y + sin(x * freq + phase) * amp + sin(x * freq * 2.3 + phase * 1.7) * amp * 0.25
		top.append(Vector2(x, y))
		x += 12.0
	# 陰影（往上偏移的深色帶，做出紙張疊層感）
	var shadow := PackedVector2Array()
	for p in top:
		shadow.append(p + Vector2(0, -4))
	shadow.append(Vector2(w + 20, bottom))
	shadow.append(Vector2(-10, bottom))
	ci.draw_colored_polygon(shadow, Color(0.02, 0.12, 0.16, 0.18))
	pts = top.duplicate()
	pts.append(Vector2(w + 20, bottom))
	pts.append(Vector2(-10, bottom))
	ci.draw_colored_polygon(pts, color)
	ci.draw_polyline(top, Color(1, 1, 1, 0.35), 2.0, true)

static func table_background(ci: CanvasItem, size: Vector2) -> void:
	vgradient(ci, Rect2(Vector2.ZERO, size), TABLE_TOP, TABLE_BOTTOM)
	glow(ci, Vector2(size.x * 0.5, -size.y * 0.05), size.x * 0.75, Color(1, 0.95, 0.8, 0.35), 10)
	# 紙紋顆粒（固定亂數，畫面每次都一樣）
	var seed_x := 12345
	for i in 220:
		seed_x = (seed_x * 1103515245 + 12345) & 0x7fffffff
		var px := float(seed_x % 10000) / 10000.0 * size.x
		seed_x = (seed_x * 1103515245 + 12345) & 0x7fffffff
		var py := float(seed_x % 10000) / 10000.0 * size.y
		ci.draw_circle(Vector2(px, py), 1.2, Color(1, 1, 1, 0.05))
	# 底部三層紙雕海浪
	var h := size.y
	paper_wave(ci, size.x, h * 0.86, 7.0, 0.018, 0.4, Color(SEA[2], 0.55), h)
	paper_wave(ci, size.x, h * 0.91, 6.0, 0.022, 2.0, Color(SEA[3], 0.75), h)
	paper_wave(ci, size.x, h * 0.96, 5.0, 0.026, 4.1, Color(SEA[4], 0.9), h)

## 標題畫面的天空與海灣（t 為秒數，用來讓海浪、雲、船動起來）
static func title_background(ci: CanvasItem, size: Vector2, t: float) -> void:
	var horizon := size.y * (0.56 if size.y > size.x else 0.6)
	vgradient(ci, Rect2(0, 0, size.x, horizon), SKY_TOP, SKY_LOW)
	vgradient(ci, Rect2(0, horizon - 1, size.x, size.y - horizon + 1), SEA[1], SEA[4])
	# 太陽
	var sun := Vector2(size.x * 0.78, horizon * 0.30)
	glow(ci, sun, size.x * 0.22, Color(1, 0.85, 0.5, 0.9), 10)
	ci.draw_circle(sun, min(size.x, size.y) * 0.07, SUN)
	# 雲（圓形組合、緩慢飄移）
	for i in 3:
		var cx := fposmod(size.x * (0.15 + i * 0.38) + t * (6 + i * 3), size.x + 160) - 80
		var cy := horizon * (0.18 + 0.16 * i)
		var s: float = min(size.x, size.y) * (0.05 + 0.012 * i)
		for p in [Vector2(-1.2, 0.3), Vector2(0, 0), Vector2(1.1, 0.25), Vector2(0.4, 0.45), Vector2(-0.5, 0.5)]:
			ci.draw_circle(Vector2(cx, cy) + p * s, s * 0.9, Color(1, 0.98, 0.93, 0.85))
	# 遠方小島
	var isl := PackedVector2Array([Vector2(size.x * 0.05, horizon), Vector2(size.x * 0.12, horizon - size.y * 0.035), Vector2(size.x * 0.2, horizon - size.y * 0.05), Vector2(size.x * 0.3, horizon)])
	ci.draw_colored_polygon(isl, Color("e2a982"))
	# 海鷗
	for i in 2:
		var gx := fposmod(size.x * 0.3 + t * (18 + i * 7) + i * 140, size.x + 60) - 30
		var gy := horizon * (0.42 + 0.1 * i) + sin(t * 2 + i) * 4
		var gs := 7.0 + i * 2
		ci.draw_polyline(PackedVector2Array([Vector2(gx - gs, gy - gs * 0.4), Vector2(gx - gs * 0.4, gy - gs * 0.6), Vector2(gx, gy)]), NAVY, 1.6, true)
		ci.draw_polyline(PackedVector2Array([Vector2(gx, gy), Vector2(gx + gs * 0.4, gy - gs * 0.6), Vector2(gx + gs, gy - gs * 0.4)]), NAVY, 1.6, true)
	# 紙雕海浪（四層，前層較快）
	var span := size.y - horizon
	paper_wave(ci, size.x, horizon + span * 0.10, 5.0, 0.020, t * 0.5, SEA[0], size.y)
	var boat_x := size.x * 0.24 + sin(t * 0.3) * size.x * 0.04
	var boat_y := horizon + span * 0.22 + sin(boat_x * 0.022 + t * 0.8) * 6.0
	paper_wave(ci, size.x, horizon + span * 0.24, 6.0, 0.022, t * 0.8 + 1.0, SEA[1], size.y)
	ci.draw_set_transform(Vector2(boat_x, boat_y - 6), sin(t * 1.3) * 0.08, Vector2.ONE)
	boat(ci, Vector2.ZERO, min(size.x, size.y) * 0.075, Color("fff6e6"), Color.TRANSPARENT)
	ci.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	paper_wave(ci, size.x, horizon + span * 0.42, 7.0, 0.018, t * 1.1 + 2.0, SEA[2], size.y)
	paper_wave(ci, size.x, horizon + span * 0.64, 8.0, 0.016, t * 1.4 + 3.0, SEA[3], size.y)
	paper_wave(ci, size.x, horizon + span * 0.85, 8.0, 0.02, t * 1.8 + 4.0, SEA[4], size.y)

# ============================================================== 圖示（以線條繪製）
static func icon(ci: CanvasItem, id: String, c: Vector2, s: float, col: Color) -> void:
	var w: float = max(1.6, s * 0.13)
	match id:
		"home":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-0.42, 0.02) * s, c + Vector2(0, -0.36) * s, c + Vector2(0.42, 0.02) * s]), col, w, true)
			ci.draw_polyline(PackedVector2Array([c + Vector2(-0.3, -0.08) * s, c + Vector2(-0.3, 0.38) * s, c + Vector2(0.3, 0.38) * s, c + Vector2(0.3, -0.08) * s]), col, w, true)
			ci.draw_rect(Rect2(c + Vector2(-0.08, 0.12) * s, Vector2(0.16, 0.26) * s), col)
		"undo":
			ci.draw_arc(c + Vector2(0.05, 0.06) * s, s * 0.3, -PI * 0.9, PI * 0.55, 18, col, w, true)
			var tip := c + Vector2(0.05 + 0.3 * cos(-PI * 0.9), 0.06 + 0.3 * sin(-PI * 0.9)) * s
			ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-0.2, -0.02) * s, tip + Vector2(0.12, -0.16) * s, tip + Vector2(0.08, 0.16) * s]), col)
		"restart":
			ci.draw_arc(c, s * 0.32, -PI * 0.35, PI * 1.45, 22, col, w, true)
			var tip2 := c + Vector2(cos(-PI * 0.35), sin(-PI * 0.35)) * s * 0.32
			ci.draw_colored_polygon(PackedVector2Array([tip2 + Vector2(0.16, -0.12) * s, tip2 + Vector2(0.06, 0.18) * s, tip2 + Vector2(-0.16, -0.06) * s]), col)
		"plus", "new":
			ci.draw_line(c + Vector2(-0.32, 0) * s, c + Vector2(0.32, 0) * s, col, w * 1.2, true)
			ci.draw_line(c + Vector2(0, -0.32) * s, c + Vector2(0, 0.32) * s, col, w * 1.2, true)
		"hint":
			ci.draw_arc(c + Vector2(0, -0.1) * s, s * 0.24, PI * 0.75, PI * 2.25, 20, col, w, true)
			ci.draw_line(c + Vector2(-0.12, 0.18) * s, c + Vector2(0.12, 0.18) * s, col, w, true)
			ci.draw_line(c + Vector2(-0.08, 0.32) * s, c + Vector2(0.08, 0.32) * s, col, w, true)
		"help":
			ci.draw_arc(c + Vector2(0, -0.14) * s, s * 0.18, PI, PI * 2.3, 16, col, w, true)
			ci.draw_line(c + Vector2(0.04, 0.02) * s, c + Vector2(0, 0.14) * s, col, w, true)
			ci.draw_circle(c + Vector2(0, 0.32) * s, w * 0.75, col)
		"play":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.22, -0.32) * s, c + Vector2(0.34, 0) * s, c + Vector2(-0.22, 0.32) * s]), col)
		"flag":
			ci.draw_line(c + Vector2(-0.26, -0.38) * s, c + Vector2(-0.26, 0.38) * s, col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.24, -0.36) * s, c + Vector2(0.34, -0.2) * s, c + Vector2(-0.24, -0.02) * s]), col)
		"book":
			ci.draw_rect(Rect2(c + Vector2(-0.34, -0.3) * s, Vector2(0.3, 0.6) * s), col, false, w)
			ci.draw_rect(Rect2(c + Vector2(0.04, -0.3) * s, Vector2(0.3, 0.6) * s), col, false, w)
		"continue":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-0.34, -0.3) * s, c + Vector2(0.04, 0) * s, c + Vector2(-0.34, 0.3) * s]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0.0, -0.3) * s, c + Vector2(0.38, 0) * s, c + Vector2(0.0, 0.3) * s]), col)

# ============================================================== 按鈕
## 有厚度的紙片按鈕；pressed 時往下壓
static func chunky_button(ci: CanvasItem, r: Rect2, base: Color, label: String, icon_id := "", pressed := false, enabled := true, fs := 18, sub := "", dark_text := false) -> void:
	var depth: float = clamp(r.size.y * 0.09, 3.0, 6.0)
	var face := r
	face.size.y -= depth
	if pressed:
		face.position.y += depth - 1.0
	var b := base if enabled else base.lerp(Color(0.55, 0.6, 0.62), 0.6)
	var rad: float = min(face.size.y * 0.32, 18.0)
	rounded(ci, Rect2(r.position + Vector2(0, 2), r.size), Color(0.02, 0.1, 0.14, 0.25), rad)
	rounded(ci, Rect2(Vector2(r.position.x, r.position.y + depth), Vector2(r.size.x, r.size.y - depth)), b.darkened(0.3), rad)
	rounded(ci, face, b, rad, 2.0, b.lightened(0.22))
	# 上半部亮面
	rounded(ci, Rect2(face.position + Vector2(4, 3), Vector2(face.size.x - 8, face.size.y * 0.42)), Color(1, 1, 1, 0.16), rad * 0.8)
	var tc := INK if dark_text else Color("fffaf0")
	var oc := b.darkened(0.45)
	if not enabled:
		tc = Color(tc, 0.55)
	var font := font_round if font_round != null else font_bold
	var cy := face.position.y + face.size.y * 0.5
	if icon_id != "" and face.size.x > face.size.y * 1.6:
		# 左側圓形圖示徽章
		var bc := Vector2(face.position.x + face.size.y * 0.55, cy)
		var br := face.size.y * 0.32
		ci.draw_circle(bc, br, b.darkened(0.18))
		icon(ci, icon_id, bc, br * 1.25, tc)
		var tx := face.position.x + face.size.y * 1.0
		var tw := face.size.x - face.size.y * 1.15
		if sub != "":
			if not dark_text:
				ci.draw_string_outline(font, Vector2(tx, cy + fs * 0.05), label, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, 4, oc)
			ci.draw_string(font, Vector2(tx, cy + fs * 0.05), label, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, tc)
			ci.draw_string(font_regular, Vector2(tx, cy + fs * 0.05 + fs * 0.95), sub, HORIZONTAL_ALIGNMENT_LEFT, tw, int(fs * 0.62), Color(tc, 0.85))
		else:
			if not dark_text:
				ci.draw_string_outline(font, Vector2(tx, cy + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, 4, oc)
			ci.draw_string(font, Vector2(tx, cy + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, tc)
	elif icon_id != "":
		# 窄按鈕：圖示在上、字在下
		icon(ci, icon_id, Vector2(face.get_center().x, face.position.y + face.size.y * 0.36), face.size.y * 0.34, tc)
		var f2 := int(fs * 0.72)
		if not dark_text:
			ci.draw_string_outline(font, Vector2(face.position.x, face.position.y + face.size.y * 0.86), label, HORIZONTAL_ALIGNMENT_CENTER, face.size.x, f2, 3, oc)
		ci.draw_string(font, Vector2(face.position.x, face.position.y + face.size.y * 0.86), label, HORIZONTAL_ALIGNMENT_CENTER, face.size.x, f2, tc)
	else:
		if not dark_text:
			ci.draw_string_outline(font, Vector2(face.position.x, cy + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, face.size.x, fs, 4, oc)
		ci.draw_string(font, Vector2(face.position.x, cy + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, face.size.x, fs, tc)

## 紙片面板（說明、結算）
static func paper_panel(ci: CanvasItem, r: Rect2) -> void:
	soft_shadow(ci, r, 22.0, 0.35, 14.0, Vector2(0, 6))
	rounded(ci, r, PAPER, 22.0, 2.0, PAPER_EDGE)
	rounded_outline(ci, r.grow(-8), Color(PAPER_EDGE, 0.8), 16.0, 1.5)

## 緞帶標題
static func ribbon(ci: CanvasItem, c: Vector2, w: float, h: float, color: Color, label: String, fs: int) -> void:
	var tail := h * 0.55
	for sx in [-1.0, 1.0]:
		var x0: float = c.x + sx * (w * 0.5 - tail * 0.3)
		var pts := PackedVector2Array([Vector2(x0, c.y - h * 0.32 + h * 0.18), Vector2(x0 + sx * tail * 1.3, c.y - h * 0.32 + h * 0.18), Vector2(x0 + sx * tail * 0.9, c.y + h * 0.35), Vector2(x0 + sx * tail * 1.3, c.y + h * 0.68), Vector2(x0, c.y + h * 0.68)])
		ci.draw_colored_polygon(pts, color.darkened(0.25))
	rounded(ci, Rect2(c.x - w * 0.5, c.y - h * 0.5, w, h), color, 6.0)
	rounded(ci, Rect2(c.x - w * 0.5 + 3, c.y - h * 0.5 + 3, w - 6, h * 0.4), Color(1, 1, 1, 0.15), 4.0)
	var font := font_round if font_round != null else font_bold
	ci.draw_string_outline(font, Vector2(c.x - w * 0.5, c.y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 4, color.darkened(0.45))
	ci.draw_string(font, Vector2(c.x - w * 0.5, c.y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color("fffaf0"))

## 遊戲標誌：「紙灣接龍」粗描邊字＋下方緞帶
static func logo(ci: CanvasItem, c: Vector2, fs: int, t: float) -> void:
	var font := font_round if font_round != null else font_bold
	var title := "紙灣接龍"
	var w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pos := Vector2(c.x - w * 0.5, c.y + fs * 0.35)
	# 逐字輕微上下浮動
	var x := pos.x
	var i := 0
	for ch in title:
		var cw := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var bob := sin(t * 2.2 + i * 0.8) * fs * 0.03
		var p := Vector2(x, pos.y + bob)
		ci.draw_string_outline(font, p + Vector2(0, fs * 0.09), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.22), Color(NAVY, 0.45))
		ci.draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.22), NAVY)
		ci.draw_string(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("fff8e8") if i % 2 == 0 else Color("ffe3a3"))
		x += cw
		i += 1
	ribbon(ci, c + Vector2(0, fs * 0.98), max(w * 0.82, 180.0), fs * 0.48, BTN_CORAL, "新接龍 · 單人紙牌", int(fs * 0.27))
