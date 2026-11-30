## 紙灣接龍：美術繪製（布偶風／不織布毛氈主題）
## 牌面、牌背、牌桌與標題插圖使用 assets/plush/ 的點陣圖（由小木以 OpenAI Codex 內建 ImageGen 產生，見來源與授權清單）；
## 點數字、按鈕、面板、圖示、標誌則以程式即時繪製。只負責「怎麼畫」，不含任何規則或遊戲狀態。
extends RefCounted

const Cards := preload("res://scripts/rules/cards.gd")

# ---- 調色盤：「布偶牌桌」——深綠毛氈、酒紅、金線、米白不織布
const CREAM := Color("f6ecd6")
const CREAM_SHADE := Color("e9dcc0")
const CREAM_EDGE := Color("c9b48c")
const INK := Color("2b2027")
const WINE := Color("a3202f")
const WINE_DARK := Color("5c111c")
const SUIT_RED := Color("b2192b")
const SUIT_DARK := Color("1e1a22")
const GOLD := Color("e9b84f")
const GOLD_DEEP := Color("a8761f")
const GLOW := Color("ffe39a")
const FELT_DARK := Color("0e2a16")
const BTN_WINE := Color("a3283a")
const BTN_GOLD := Color("d7a23c")
const BTN_GREEN := Color("2f6e3d")
const BTN_BROWN := Color("6e4a34")
const BTN_CREAM := Color("f1e3c4")

static var font_regular: Font
static var font_bold: Font
static var font_round: Font

const SUIT_FILES := ["spades", "hearts", "clubs", "diamonds"]  # 與 Cards.SUIT_LETTERS（S H C D）同順序
static var tex := {}

## 載入布偶風點陣圖（_ready 時呼叫一次）
static func load_textures() -> void:
	var names := ["back", "face_blank", "title_bg", "title_landscape", "table_portrait", "table_landscape"]
	for r in ["K", "Q", "J"]:
		for s in SUIT_FILES:
			names.append("%s_%s" % [r, s])
	for s in SUIT_FILES:
		names.append("suit_" + s)
	for n in names:
		var ext := "jpg" if n.begins_with("title") or n.begins_with("table") else "png"
		tex[n] = load("res://assets/plush/%s.%s" % [n, ext])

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
		rounded(ci, r.grow(g * 0.5).grow_individual(0, 0, 0, g * 0.3), Color(0.0, 0.06, 0.03, strength / (i + 2.0)), radius + g * 0.5)
	rounded(ci, Rect2(r.position + offset, r.size), Color(0.0, 0.06, 0.03, strength), radius)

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

# ============================================================== 花色（毛氈貼布，已去背）
static func suit(ci: CanvasItem, s: int, c: Vector2, size: float, modulate := Color.WHITE) -> void:
	var t: Texture2D = tex.get("suit_" + SUIT_FILES[s])
	if t == null:
		return
	var k := size / float(max(t.get_width(), t.get_height()))
	var sz := Vector2(t.get_width(), t.get_height()) * k
	ci.draw_texture_rect(t, Rect2(c - sz / 2.0, sz), false, modulate)

# ============================================================== 牌面
## 牌點位置（欄 x：-1 左、0 中、1 右；列 y：0 上 ~ 1 下）
const PIPS := {
	2: [[0, 0], [0, 1]],
	3: [[0, 0], [0, 0.5], [0, 1]],
	4: [[-1, 0], [1, 0], [-1, 1], [1, 1]],
	5: [[-1, 0], [1, 0], [0, 0.5], [-1, 1], [1, 1]],
	6: [[-1, 0], [1, 0], [-1, 0.5], [1, 0.5], [-1, 1], [1, 1]],
	7: [[-1, 0], [1, 0], [0, 0.25], [-1, 0.5], [1, 0.5], [-1, 1], [1, 1]],
	8: [[-1, 0], [1, 0], [0, 0.25], [-1, 0.5], [1, 0.5], [0, 0.75], [-1, 1], [1, 1]],
	9: [[-1, 0], [1, 0], [-1, 1.0 / 3], [1, 1.0 / 3], [0, 0.5], [-1, 2.0 / 3], [1, 2.0 / 3], [-1, 1], [1, 1]],
	10: [[-1, 0], [1, 0], [0, 1.0 / 6], [-1, 1.0 / 3], [1, 1.0 / 3], [-1, 2.0 / 3], [1, 2.0 / 3], [0, 5.0 / 6], [-1, 1], [1, 1]],
}

## r 為牌的矩形（可在 draw_set_transform 之下以區域座標呼叫）
static func card_face(ci: CanvasItem, r: Rect2, card: int, selected := false, dim := 0.0) -> void:
	var cw := r.size.x
	var ch := r.size.y
	var rad := cw * 0.075
	var red := Cards.is_red(card)
	var col := SUIT_RED if red else SUIT_DARK
	var rank := Cards.rank_of(card)
	var s := Cards.suit_of(card)
	rounded(ci, Rect2(r.position + Vector2(0, max(cw * 0.04, 1.2)), r.size), Color(0, 0.05, 0.02, 0.35), rad)
	var tint := Color(1, 0.96, 0.86) if selected else Color.WHITE
	var font := font_round if font_round != null else font_bold
	var fs := int(clamp(cw * 0.42, 13.0, 50.0))
	if rank >= 11:
		var key: String = ["J", "Q", "K"][rank - 11] + "_" + SUIT_FILES[s]
		ci.draw_texture_rect(tex[key], r, false, tint)
		# 圖上左上角已有花色徽記；在它右邊補上點數字母（墊一塊米白小布片，縮小時也認得出來）
		var label: String = ["J", "Q", "K"][rank - 11]
		var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var badge := Rect2(r.position.x + cw * 0.18, r.position.y + cw * 0.035, lw + cw * 0.12, fs * 1.02)
		rounded(ci, Rect2(badge.position + Vector2(0, 1), badge.size), Color(0, 0, 0, 0.18), cw * 0.06)
		rounded(ci, badge, Color(CREAM, 0.96), cw * 0.06)
		if cw >= 40.0:
			dashed_rect(ci, badge.grow(-cw * 0.025), Color(GOLD_DEEP, 0.55), max(0.8, cw * 0.012), max(2.0, cw * 0.035))
		_rank_text(ci, label, Vector2(badge.position.x + (badge.size.x - lw) / 2.0, badge.position.y + fs * 0.86), fs, col, font)
		# 右上角補一個和數字牌相同位置的花色，疊牌時一眼看出花色
		suit(ci, s, Vector2(r.end.x - cw * 0.22, r.position.y + cw * 0.06 + fs * 0.48), cw * 0.30)
	else:
		ci.draw_texture_rect(tex["face_blank"], r, false, tint)
		var label2: String = Cards.RANK_LABELS[rank - 1]
		var fsx := fs if label2 != "10" else int(fs * 0.82)
		var tx := r.position.x + cw * (0.09 if label2 != "10" else 0.06)
		_rank_text(ci, label2, Vector2(tx, r.position.y + cw * 0.06 + fs * 0.84), fsx, col, font)
		suit(ci, s, Vector2(r.end.x - cw * 0.22, r.position.y + cw * 0.06 + fs * 0.48), cw * 0.30)
		var big := cw >= 64.0
		if rank == 1:
			suit(ci, s, r.position + Vector2(cw * 0.5, ch * 0.6), cw * 0.62)
		elif big:
			# 大牌：照傳統排牌點
			var area := Rect2(r.position.x + cw * 0.26, r.position.y + ch * 0.36, cw * 0.48, ch * 0.50)
			var ps := cw * (0.2 if rank <= 8 else 0.18)
			for p in PIPS[rank]:
				var c := Vector2(area.position.x + area.size.x * (0.5 + 0.5 * float(p[0])), area.position.y + area.size.y * float(p[1]))
				suit(ci, s, c, ps)
		else:
			# 小牌（手機直向）：一個大花色，點數看左上角
			suit(ci, s, r.position + Vector2(cw * 0.5, ch * 0.63), cw * 0.52)
	if selected:
		rounded_outline(ci, r, GOLD, rad, max(2.0, cw * 0.04))
	if dim > 0.0:
		rounded(ci, r, Color(0.05, 0.1, 0.06, dim), rad)

## 點數字：粉圓字＋同色細描邊（看起來較粗、縮小也清楚）
static func _rank_text(ci: CanvasItem, t: String, pos: Vector2, fs: int, col: Color, font: Font) -> void:
	ci.draw_string_outline(font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, max(1, int(fs * 0.09)), col)
	ci.draw_string(font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

# ============================================================== 牌背
static func card_back(ci: CanvasItem, r: Rect2) -> void:
	var cw := r.size.x
	rounded(ci, Rect2(r.position + Vector2(0, max(cw * 0.04, 1.2)), r.size), Color(0, 0.05, 0.02, 0.35), cw * 0.075)
	ci.draw_texture_rect(tex["back"], r, false)

# ============================================================== 背景
## 把圖蓋滿 size（等比放大、超出裁掉）；align_y 0=靠上、1=靠下
static func cover(ci: CanvasItem, t: Texture2D, size: Vector2, align_y := 0.5) -> void:
	var ts := Vector2(t.get_width(), t.get_height())
	var k: float = max(size.x / ts.x, size.y / ts.y)
	var ds := ts * k
	ci.draw_texture_rect(t, Rect2(Vector2((size.x - ds.x) * 0.5, (size.y - ds.y) * align_y), ds), false)

## 牌桌：直向／橫向各一張深綠毛氈（四周有縫線，拉伸填滿以保留縫線邊框）
static func table_background(ci: CanvasItem, size: Vector2) -> void:
	var t: Texture2D = tex["table_portrait"] if size.x < size.y * 1.05 else tex["table_landscape"]
	ci.draw_texture_rect(t, Rect2(Vector2.ZERO, size), false)

## 標題畫面：直向用 title_bg（上方留白放標題），橫向用合成的 title_landscape；再加幾點慢慢飄的金色線屑
static func title_background(ci: CanvasItem, size: Vector2, t: float) -> void:
	if size.x < size.y * 1.05:
		cover(ci, tex["title_bg"], size, 0.6)
	else:
		cover(ci, tex["title_landscape"], size, 0.5)
	for i in 14:
		var ph := float(i) * 1.7
		var x := fposmod(size.x * fposmod(i * 0.137, 1.0) + sin(t * 0.4 + ph) * 18.0, size.x)
		var y := fposmod(size.y * fposmod(i * 0.291, 1.0) - t * (6.0 + i % 4), size.y)
		var a := 0.25 + 0.25 * sin(t * 1.3 + ph)
		ci.draw_circle(Vector2(x, y), 1.4 + (i % 3) * 0.6, Color(GOLD, a))

# ============================================================== 圖示（以線條繪製）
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
## 毛氈貼布按鈕：有厚度、四周一圈縫線；pressed 時往下壓
static func chunky_button(ci: CanvasItem, r: Rect2, base: Color, label: String, icon_id := "", pressed := false, enabled := true, fs := 18, sub := "", dark_text := false, stacked := false) -> void:
	var depth: float = clamp(r.size.y * 0.09, 3.0, 6.0)
	var face := r
	face.size.y -= depth
	if pressed:
		face.position.y += depth - 1.0
	var b := base if enabled else base.lerp(Color(0.5, 0.5, 0.45), 0.6)
	var rad: float = min(face.size.y * 0.3, 16.0)
	rounded(ci, Rect2(r.position + Vector2(0, 3), r.size), Color(0, 0.04, 0.02, 0.35), rad)
	rounded(ci, Rect2(Vector2(r.position.x, r.position.y + depth), Vector2(r.size.x, r.size.y - depth)), b.darkened(0.35), rad)
	rounded(ci, face, b, rad)
	# 毛氈質感：上方柔光
	rounded(ci, Rect2(face.position + Vector2(3, 2), Vector2(face.size.x - 6, face.size.y * 0.45)), Color(1, 1, 1, 0.10), rad * 0.8)
	# 縫線
	var stitch := Color(CREAM, 0.85) if not dark_text else Color(GOLD_DEEP, 0.7)
	stitched_outline(ci, face.grow(-4.0), stitch, rad * 0.75)
	var tc := INK if dark_text else Color("fff8ea")
	var oc := b.darkened(0.5)
	if not enabled:
		tc = Color(tc, 0.55)
	var font := font_round if font_round != null else font_bold
	var cy := face.position.y + face.size.y * 0.5
	if icon_id != "" and face.size.x > face.size.y * 1.6 and not stacked:
		var bc := Vector2(face.position.x + face.size.y * 0.55, cy)
		var br := face.size.y * 0.3
		ci.draw_circle(bc, br, b.darkened(0.22))
		ci.draw_arc(bc, br, 0, TAU, 28, Color(GOLD, 0.8), 1.5, true)
		icon(ci, icon_id, bc, br * 1.25, tc if not dark_text else WINE_DARK)
		var tx := face.position.x + face.size.y * 1.0
		var tw := face.size.x - face.size.y * 1.15
		if sub != "":
			if not dark_text:
				ci.draw_string_outline(font, Vector2(tx, cy - fs * 0.05), label, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, 4, oc)
			ci.draw_string(font, Vector2(tx, cy - fs * 0.05), label, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, tc)
			ci.draw_string(font_regular, Vector2(tx, cy + fs * 0.78), sub, HORIZONTAL_ALIGNMENT_LEFT, tw, int(fs * 0.62), Color(tc, 0.85))
		else:
			if not dark_text:
				ci.draw_string_outline(font, Vector2(tx, cy + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, 4, oc)
			ci.draw_string(font, Vector2(tx, cy + fs * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, tw, fs, tc)
	elif icon_id != "":
		icon(ci, icon_id, Vector2(face.get_center().x, face.position.y + face.size.y * 0.37), face.size.y * 0.34, tc if not dark_text else WINE_DARK)
		var f2 := int(fs * 0.72)
		if not dark_text:
			ci.draw_string_outline(font, Vector2(face.position.x, face.position.y + face.size.y * 0.84), label, HORIZONTAL_ALIGNMENT_CENTER, face.size.x, f2, 3, oc)
		ci.draw_string(font, Vector2(face.position.x, face.position.y + face.size.y * 0.84), label, HORIZONTAL_ALIGNMENT_CENTER, face.size.x, f2, tc)
	else:
		if not dark_text:
			ci.draw_string_outline(font, Vector2(face.position.x, cy + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, face.size.x, fs, 4, oc)
		ci.draw_string(font, Vector2(face.position.x, cy + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, face.size.x, fs, tc)

## 圓角縫線（短線段沿圓角矩形排列）
static func stitched_outline(ci: CanvasItem, r: Rect2, color: Color, radius: float, width := 1.6, dash := 5.0) -> void:
	var rr: float = min(radius, min(r.size.x, r.size.y) * 0.5)
	var pts := PackedVector2Array()
	var corners := [
		[Vector2(r.end.x - rr, r.position.y + rr), -PI / 2],
		[Vector2(r.end.x - rr, r.end.y - rr), 0.0],
		[Vector2(r.position.x + rr, r.end.y - rr), PI / 2],
		[Vector2(r.position.x + rr, r.position.y + rr), PI],
	]
	pts.append(Vector2(r.position.x + rr, r.position.y))
	for c in corners:
		for k in 7:
			var a: float = c[1] + (PI / 2) * k / 6.0
			pts.append(c[0] + Vector2(cos(a), sin(a)) * rr)
	pts.append(Vector2(r.position.x + rr, r.position.y))
	var carry := 0.0
	var on := true
	for i in pts.size() - 1:
		var a2: Vector2 = pts[i]
		var b2: Vector2 = pts[i + 1]
		var seg := a2.distance_to(b2)
		var dir: Vector2 = (b2 - a2) / max(seg, 0.001)
		var t := 0.0
		while t < seg:
			var step: float = min(dash - carry, seg - t)
			if on:
				ci.draw_line(a2 + dir * t, a2 + dir * (t + step), color, width, true)
			t += step
			carry += step
			if carry >= dash - 0.001:
				carry = 0.0
				on = not on

## 米白不織布面板（說明、結算），內圈金色縫線
static func felt_panel(ci: CanvasItem, r: Rect2) -> void:
	soft_shadow(ci, r, 22.0, 0.4, 14.0, Vector2(0, 6))
	rounded(ci, r, CREAM, 22.0, 2.0, CREAM_EDGE)
	rounded(ci, Rect2(r.position + Vector2(6, 6), Vector2(r.size.x - 12, r.size.y * 0.3)), Color(1, 1, 1, 0.18), 16.0)
	stitched_outline(ci, r.grow(-9), Color(GOLD_DEEP, 0.75), 15.0, 1.8, 6.0)

## 緞帶標題（酒紅布條＋縫線）
static func ribbon(ci: CanvasItem, c: Vector2, w: float, h: float, color: Color, label: String, fs: int) -> void:
	var tail := h * 0.55
	for sx in [-1.0, 1.0]:
		var x0: float = c.x + sx * (w * 0.5 - tail * 0.3)
		var pts := PackedVector2Array([Vector2(x0, c.y - h * 0.32 + h * 0.18), Vector2(x0 + sx * tail * 1.3, c.y - h * 0.32 + h * 0.18), Vector2(x0 + sx * tail * 0.9, c.y + h * 0.35), Vector2(x0 + sx * tail * 1.3, c.y + h * 0.68), Vector2(x0, c.y + h * 0.68)])
		ci.draw_colored_polygon(pts, color.darkened(0.3))
	var body := Rect2(c.x - w * 0.5, c.y - h * 0.5, w, h)
	rounded(ci, body, color, 6.0)
	rounded(ci, Rect2(body.position + Vector2(3, 3), Vector2(body.size.x - 6, h * 0.4)), Color(1, 1, 1, 0.12), 4.0)
	stitched_outline(ci, body.grow(-3.5), Color(GOLD, 0.85), 4.0, 1.4, 4.0)
	var font := font_round if font_round != null else font_bold
	ci.draw_string_outline(font, Vector2(body.position.x, c.y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, w, fs, 4, color.darkened(0.5))
	ci.draw_string(font, Vector2(body.position.x, c.y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, w, fs, Color("fff8ea"))

## 遊戲標誌：「紙灣接龍」米白粗描邊字（酒紅描邊＋深色陰影）＋下方緞帶
static func logo(ci: CanvasItem, c: Vector2, fs: int, t: float) -> void:
	var font := font_round if font_round != null else font_bold
	var title := "紙灣接龍"
	var w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pos := Vector2(c.x - w * 0.5, c.y + fs * 0.35)
	var x := pos.x
	var i := 0
	for ch in title:
		var cw := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var bob := sin(t * 2.0 + i * 0.8) * fs * 0.025
		var p := Vector2(x, pos.y + bob)
		ci.draw_string_outline(font, p + Vector2(0, fs * 0.08), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.26), Color(0, 0.03, 0.01, 0.55))
		ci.draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.24), GOLD)
		ci.draw_string_outline(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.15), WINE_DARK)
		ci.draw_string(font, p, ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, CREAM if i % 2 == 0 else Color("ffe6b0"))
		x += cw
		i += 1
	ribbon(ci, c + Vector2(0, fs * 1.0), max(w * 0.8, 180.0), fs * 0.46, BTN_WINE, "新接龍 · 單人紙牌", int(fs * 0.26))
