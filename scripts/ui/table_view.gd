## 紙灣接龍：桌面畫面（介面層）。只負責排版、繪製與輸入，所有規則交給 scripts/rules/。
extends Control

const Cards := preload("res://scripts/rules/cards.gd")
const Rules := preload("res://scripts/rules/rules.gd")
const GameSession := preload("res://scripts/rules/game_session.gd")
const Puzzles := preload("res://scripts/rules/puzzles.gd")
const Suits := preload("res://scripts/ui/suit_shapes.gd")
const P := Rules.Pile

# ---- 配色：「紙」與「海灣」
const C_SEA := Color("1f4a4f")
const C_SEA_DEEP := Color("173a3f")
const C_WAVE := Color(1, 1, 1, 0.045)
const C_PAPER := Color("f7f1e3")
const C_PAPER_EDGE := Color("d9cdb3")
const C_INK := Color("23303a")
const C_CORAL := Color("c8463d")
const C_SAND := Color("e9dcc0")
const C_GOLD := Color("f2b84b")
const C_MINT := Color("8fd3c1")
const C_SLOT := Color(1, 1, 1, 0.10)
const C_SLOT_LINE := Color(1, 1, 1, 0.28)
const C_TEXT_LIGHT := Color("f3ecdc")
const C_TEXT_DIM := Color(0.95, 0.92, 0.85, 0.7)

const DOUBLE_TAP_SEC := 0.35
const DRAG_THRESHOLD := 10.0
const ANIM_SEC := 0.16

var game = GameSession.new()
var font_regular: Font
var font_bold: Font

var L := {}                       # 目前排版
var selection = null              # {"type", "idx", "n"} 或 null
var legal_targets: Array = []     # [{"type", "idx"}]
var toast_text := ""
var toast_time := 0.0
var show_help := false
var overlay_dismissed := false
var help_scroll := 0.0

# 指標
var press_pos := Vector2.ZERO
var press_hit = null
var pressing := false
var dragging := false
var drag_pos := Vector2.ZERO
var last_tap_time := -10.0
var last_tap_key := ""

# 動畫
var anim_from := {}               # card -> Vector2
var anim_t := 1.0

# 截圖模式（--shot=路徑）
var shot_path := ""
var shot_frames := 0

var _style_card: StyleBoxFlat
var _style_card_sel: StyleBoxFlat
var _style_btn: StyleBoxFlat
var _style_btn_primary: StyleBoxFlat
var _style_panel: StyleBoxFlat

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	font_regular = _load_font("res://assets/fonts/PaperCoveUI-Medium.ttf")
	font_bold = _load_font("res://assets/fonts/PaperCoveUI-Bold.ttf")
	_make_styles()
	game.start_classic(_random_seed())
	_parse_cmdline()
	resized.connect(_relayout)
	_relayout()
	grab_focus()

func _load_font(path: String) -> Font:
	if ResourceLoader.exists(path):
		return load(path)
	return ThemeDB.fallback_font

func _random_seed() -> int:
	return randi_range(1, 999999)

func _make_styles() -> void:
	_style_card = StyleBoxFlat.new()
	_style_card.bg_color = C_PAPER
	_style_card.border_color = C_PAPER_EDGE
	_style_card.set_border_width_all(1)
	_style_card.shadow_color = Color(0, 0, 0, 0.22)
	_style_card.shadow_size = 3
	_style_card.shadow_offset = Vector2(0, 1.5)
	_style_card_sel = _style_card.duplicate()
	_style_card_sel.bg_color = Color("fff8e0")
	_style_card_sel.border_color = C_GOLD
	_style_btn = StyleBoxFlat.new()
	_style_btn.bg_color = Color(1, 1, 1, 0.10)
	_style_btn.border_color = Color(1, 1, 1, 0.22)
	_style_btn.set_border_width_all(1)
	_style_btn.set_corner_radius_all(12)
	_style_btn_primary = _style_btn.duplicate()
	_style_btn_primary.bg_color = C_SAND
	_style_btn_primary.border_color = C_SAND
	_style_panel = StyleBoxFlat.new()
	_style_panel.bg_color = C_PAPER
	_style_panel.border_color = C_PAPER_EDGE
	_style_panel.set_border_width_all(2)
	_style_panel.set_corner_radius_all(18)
	_style_panel.shadow_color = Color(0, 0, 0, 0.35)
	_style_panel.shadow_size = 14

## 截圖／展示用參數：--shot=out.png --scenario=classic|endgame|endgame-fail|endgame-win|select|help --seed=N
func _parse_cmdline() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			game.start_classic(int(a.substr(7)))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--scenario="):
			_apply_scenario(a.substr(11))

func _apply_scenario(name: String) -> void:
	match name:
		"endgame":
			game.start_endgame(0)
		"endgame-select":
			game.start_endgame(0)
			_select({"type": P.COLUMN, "idx": 2, "n": 1})
		"endgame-win":
			game.start_endgame(0)
			game.try_move(Rules.move(P.COLUMN, 2, P.CELL, 0))
			game.try_move(Rules.move(P.COLUMN, 2, P.FOUNDATION, 1))
			game.try_move(Rules.move(P.COLUMN, 2, P.FOUNDATION, 0))
			game.try_move(Rules.move(P.CELL, 0, P.FOUNDATION, 0))
		"endgame-fail":
			game.start_endgame(0)
			game.try_move(Rules.move(P.COLUMN, 2, P.COLUMN, 0))
			game.try_move(Rules.move(P.COLUMN, 0, P.CELL, 0))
			game.try_move(Rules.move(P.COLUMN, 2, P.FOUNDATION, 1))
			game.try_move(Rules.move(P.COLUMN, 2, P.FOUNDATION, 0))
		"select":
			# 選取第一個可搬到別欄的牌串，展示可放位置提示
			for m in Rules.legal_moves(game.state, true):
				if m.src_type == P.COLUMN and m.dst_type == P.COLUMN and not game.state.columns[m.dst].is_empty():
					_select({"type": P.COLUMN, "idx": m.src, "n": m.n})
					break
		"help":
			show_help = true

# =====================================================================
# 排版
# =====================================================================
func _safe_insets() -> Dictionary:
	var ins := {"top": 0.0, "bottom": 0.0, "left": 0.0, "right": 0.0}
	if OS.has_feature("mobile") and not OS.has_feature("web"):
		var win := Vector2(DisplayServer.window_get_size())
		var safe := Rect2(DisplayServer.get_display_safe_area())
		if win.x > 0 and win.y > 0 and safe.size.x > 0:
			var k := size.x / win.x
			ins.top = safe.position.y * k
			ins.left = safe.position.x * k
			ins.bottom = (win.y - safe.end.y) * k
			ins.right = (win.x - safe.end.x) * k
	return ins

func _relayout() -> void:
	var w := size.x
	var h := size.y
	if w <= 0 or h <= 0:
		return
	var ins := _safe_insets()
	L = {"portrait": w < h * 1.05}
	L.safe = Rect2(ins.left, ins.top, w - ins.left - ins.right, h - ins.top - ins.bottom)
	if L.portrait:
		_layout_portrait(L.safe)
	else:
		_layout_landscape(L.safe)
	_layout_overlay()
	queue_redraw()

func _layout_portrait(r: Rect2) -> void:
	var m := 8.0
	var gap := 5.0
	var group_gap := 10.0
	var top := r.position.y + 6.0
	L.header = Rect2(r.position.x + m, top, r.size.x - 2 * m, 64)
	var cw := (r.size.x - 2 * m - 6 * gap - group_gap) / 8.0
	cw = min(cw, 92.0)
	var ch := cw * 1.42
	L.cw = cw
	L.ch = ch
	var total_w := cw * 8 + gap * 6 + group_gap
	var x0 := r.position.x + (r.size.x - total_w) / 2.0
	var slot_y := top + 70.0
	L.cells = []
	L.founds = []
	for i in 4:
		L.cells.append(Rect2(x0 + i * (cw + gap), slot_y, cw, ch))
	for i in 4:
		L.founds.append(Rect2(x0 + 4 * (cw + gap) - gap + group_gap + i * (cw + gap), slot_y, cw, ch))
	var col_gap := (r.size.x - 2 * m - 8 * cw) / 7.0
	col_gap = min(col_gap, 14.0)
	var cx0 := r.position.x + (r.size.x - (8 * cw + 7 * col_gap)) / 2.0
	L.col_x = []
	for i in 8:
		L.col_x.append(cx0 + i * (cw + col_gap))
	L.col_gap = col_gap
	L.col_top = slot_y + ch + 16.0
	var bar_h := 58.0
	L.bottom_bar = Rect2(r.position.x, r.end.y - bar_h - 6.0, r.size.x, bar_h)
	L.col_bottom = L.bottom_bar.position.y - 30.0
	L.fan_default = max(ch * 0.36, 22.0)
	L.toast_rect = Rect2(r.position.x + 16, L.bottom_bar.position.y - 50, r.size.x - 32, 40)
	# 底部按鈕列：每顆至少 44pt 高
	var ids := _button_ids()
	L.buttons = []
	var bw := (r.size.x - 2 * m - (ids.size() - 1) * 6.0) / ids.size()
	for i in ids.size():
		L.buttons.append({"id": ids[i], "rect": Rect2(r.position.x + m + i * (bw + 6.0), L.bottom_bar.position.y + 4, bw, 50)})
	_compute_fans()

func _layout_landscape(r: Rect2) -> void:
	var m := 16.0
	var side_w: float = clamp(r.size.x * 0.17, 170.0, 260.0)
	L.sidebar = Rect2(r.position.x + m, r.position.y + m, side_w, r.size.y - 2 * m)
	var main := Rect2(L.sidebar.end.x + m, r.position.y + m, r.end.x - L.sidebar.end.x - 2 * m, r.size.y - 2 * m)
	L.main = main
	var gap := 12.0
	# 左側直排 4 個暫存格、右側直排 4 個收牌區，中間 8 欄
	var ch_by_h := (main.size.y - 3 * gap) / 4.0
	var cw_by_w := (main.size.x - 9 * gap - 2 * 18.0) / 10.0
	var cw: float = min(cw_by_w, ch_by_h / 1.42)
	cw = min(cw, 120.0)
	var ch := cw * 1.42
	L.cw = cw
	L.ch = ch
	var total_w := cw * 10 + gap * 7 + 2 * 28.0
	var x0 := main.position.x + (main.size.x - total_w) / 2.0
	L.cells = []
	L.founds = []
	for i in 4:
		L.cells.append(Rect2(x0, main.position.y + i * (ch + gap), cw, ch))
	var fx := x0 + total_w - cw
	for i in 4:
		L.founds.append(Rect2(fx, main.position.y + i * (ch + gap), cw, ch))
	L.col_x = []
	var cx0 := x0 + cw + 28.0
	for i in 8:
		L.col_x.append(cx0 + i * (cw + gap))
	L.col_gap = gap
	L.col_top = main.position.y
	L.col_bottom = main.end.y - 40.0
	L.fan_default = ch * 0.30
	L.toast_rect = Rect2(cx0, main.end.y - 34, 8 * cw + 7 * gap, 34)
	L.header = Rect2(L.sidebar.position.x, L.sidebar.position.y, side_w, 120)
	var ids := _button_ids()
	L.buttons = []
	var by: float = L.sidebar.position.y + 180.0
	# 依可用高度調整按鈕間距（最小 44pt 高）；放不下鍵盤說明時就不畫說明
	var avail_h: float = L.sidebar.end.y - by
	var step: float = clamp(avail_h / ids.size(), 50.0, 56.0)
	var bh: float = step - 6.0
	for i in ids.size():
		L.buttons.append({"id": ids[i], "rect": Rect2(L.sidebar.position.x, by + i * step, side_w, bh)})
	L.tips_y = by + ids.size() * step + 18.0
	_compute_fans()

func _button_ids() -> Array:
	if game.mode == GameSession.Mode.ENDGAME:
		return ["undo", "restart", "hint", "mode", "help"]
	return ["undo", "restart", "new", "mode", "help"]

func _button_label(id: String) -> String:
	match id:
		"undo": return "復原"
		"restart": return "重試" if game.mode == GameSession.Mode.ENDGAME else "重開"
		"new": return "新局"
		"hint": return "提示"
		"mode": return "經典" if game.mode == GameSession.Mode.ENDGAME else "殘局"
		"help": return "說明"
	return id

func _button_caption(id: String) -> String:
	# 橫向側欄較寬，可以把按鈕說清楚並附上快捷鍵
	match id:
		"undo": return "復原一步　Z"
		"restart": return ("重試本題" if game.mode == GameSession.Mode.ENDGAME else "重開本局") + "　R"
		"new": return "發新牌局　N"
		"hint": return "看提示　H"
		"mode": return ("切到經典模式" if game.mode == GameSession.Mode.ENDGAME else "切到限步殘局") + "　M"
		"help": return "玩法與操作　?"
	return id

func _compute_fans() -> void:
	L.fans = []
	var avail: float = L.col_bottom - L.col_top - L.ch
	for i in 8:
		var n: int = game.state.columns[i].size()
		var f: float = L.fan_default
		if n > 1:
			f = min(f, avail / float(n - 1))
		f = max(f, 12.0)
		L.fans.append(f)

func _layout_overlay() -> void:
	var w: float = min(size.x - 40.0, 360.0)
	var hgt := 250.0
	L.overlay = Rect2((size.x - w) / 2.0, (size.y - hgt) / 2.0, w, hgt)

# 牌的位置
func _col_card_rect(col: int, i: int) -> Rect2:
	return Rect2(L.col_x[col], L.col_top + i * L.fans[col], L.cw, L.ch)

func _card_positions(state) -> Dictionary:
	var pos := {}
	for c in 8:
		var col: Array = state.columns[c]
		for i in col.size():
			pos[col[i]] = _col_card_rect(c, i).position
	for i in 4:
		if state.cells[i] != Cards.NONE:
			pos[state.cells[i]] = L.cells[i].position
	for s in 4:
		for r in range(1, state.foundations[s] + 1):
			pos[Cards.make(s, r)] = L.founds[s].position
	return pos

# =====================================================================
# 狀態變更（含動畫）
# =====================================================================
func _with_anim(fn: Callable) -> void:
	var before := _card_positions(game.state)
	fn.call()
	_compute_fans()
	var after := _card_positions(game.state)
	anim_from.clear()
	for c in after:
		if before.has(c) and before[c].distance_to(after[c]) > 0.5:
			anim_from[c] = before[c]
	anim_t = 0.0 if not anim_from.is_empty() else 1.0
	overlay_dismissed = false
	queue_redraw()

func _do_move(m: Dictionary) -> bool:
	var res: Dictionary = {}
	_with_anim(func(): res = game.try_move(m))
	_clear_selection()
	if not res.ok:
		_toast(res.error)
		return false
	if game.status == GameSession.Status.STUCK:
		_toast("無步可走：可以復原或重開")
	return true

func _undo() -> void:
	if not game.can_undo():
		_toast("已經在最開始了")
		return
	_with_anim(func(): game.undo())
	_clear_selection()

func _restart() -> void:
	_with_anim(func(): game.restart())
	_clear_selection()
	_toast("重試本題" if game.mode == GameSession.Mode.ENDGAME else "重開同一局")

func _new_game() -> void:
	game.start_classic(_random_seed())
	_after_reset()
	_toast("新牌局 #%d" % game.seed_value)

func _toggle_mode() -> void:
	if game.mode == GameSession.Mode.CLASSIC:
		game.start_endgame(0)
		_toast("限步殘局：%d 步內收完所有牌" % game.move_limit)
	else:
		game.start_classic(_random_seed())
		_toast("經典模式")
	_after_reset()

func _after_reset() -> void:
	_clear_selection()
	anim_from.clear()
	anim_t = 1.0
	overlay_dismissed = false
	_relayout()

func _toast(t: String) -> void:
	toast_text = t
	toast_time = 2.6
	queue_redraw()

func _select(sel: Dictionary) -> void:
	selection = sel
	legal_targets = []
	for c in 8:
		if _try_build_move(sel, P.COLUMN, c).size() > 0:
			legal_targets.append({"type": P.COLUMN, "idx": c})
	for i in 4:
		if Rules.is_legal(game.state, Rules.move(sel.type, sel.idx, P.CELL, i, sel.n)):
			legal_targets.append({"type": P.CELL, "idx": i})
	var card := _sel_first_card(sel)
	if Rules.is_legal(game.state, Rules.move(sel.type, sel.idx, P.FOUNDATION, Cards.suit_of(card), sel.n)):
		legal_targets.append({"type": P.FOUNDATION, "idx": Cards.suit_of(card)})
	queue_redraw()

func _clear_selection() -> void:
	selection = null
	legal_targets = []
	dragging = false
	queue_redraw()

func _sel_first_card(sel: Dictionary) -> int:
	if sel.type == P.CELL:
		return game.state.cells[sel.idx]
	var col: Array = game.state.columns[sel.idx]
	return col[col.size() - sel.n]

## 依選取內容與目的地組出一步；不合法回傳 {}
func _try_build_move(sel: Dictionary, dst_type: int, dst: int) -> Dictionary:
	var m := {}
	if dst_type == P.FOUNDATION:
		if sel.n != 1:
			return {}
		m = Rules.move(sel.type, sel.idx, P.FOUNDATION, Cards.suit_of(_sel_first_card(sel)))
	elif dst_type == P.CELL:
		if sel.n != 1:
			return {}
		m = Rules.move(sel.type, sel.idx, P.CELL, dst)
	else:
		var n: int = sel.n
		if sel.type == P.COLUMN and not game.state.columns[dst].is_empty():
			n = Rules.find_column_count(game.state, sel.idx, dst, sel.n)
			if n == 0:
				return {}
		m = Rules.move(sel.type, sel.idx, P.COLUMN, dst, n)
	return m if Rules.is_legal(game.state, m) else {}

## 拿目的地時，回傳最貼切的錯誤訊息
func _explain(sel: Dictionary, dst_type: int, dst: int) -> String:
	var dd := dst
	if dst_type == P.FOUNDATION:
		dd = Cards.suit_of(_sel_first_card(sel))
	var n: int = sel.n if dst_type == P.COLUMN else 1
	if dst_type != P.COLUMN and sel.n > 1:
		return "一次只能放一張到這裡"
	return Rules.validate(game.state, Rules.move(sel.type, sel.idx, dst_type, dd, n))

## 自動移動（雙擊）：先收牌區，再暫存格
func _auto_move(sel: Dictionary) -> void:
	if sel.n == 1:
		var fm := _try_build_move(sel, P.FOUNDATION, 0)
		if not fm.is_empty():
			_do_move(fm)
			return
		if sel.type == P.COLUMN:
			for i in 4:
				if game.state.cells[i] == Cards.NONE:
					_do_move(Rules.move(P.COLUMN, sel.idx, P.CELL, i))
					return
	_toast("這張牌現在沒有自動去處")
	_clear_selection()

# =====================================================================
# 點擊判定
# =====================================================================
## 回傳 {"kind": "button"/"pile"/"overlay_btn", ...} 或 null
func _hit(p: Vector2):
	if _overlay_active():
		for b in L.get("overlay_buttons", []):
			if b.rect.has_point(p):
				return {"kind": "button", "id": b.id}
		return {"kind": "overlay"}
	for b in L.buttons:
		if b.rect.grow(2).has_point(p):
			return {"kind": "button", "id": b.id}
	for i in 4:
		if L.cells[i].grow(3).has_point(p):
			return {"kind": "pile", "type": P.CELL, "idx": i, "card_i": 0}
		if L.founds[i].grow(3).has_point(p):
			return {"kind": "pile", "type": P.FOUNDATION, "idx": i, "card_i": 0}
	var half: float = L.col_gap / 2.0
	for c in 8:
		var x0: float = L.col_x[c] - half
		if p.x < x0 or p.x > L.col_x[c] + L.cw + half:
			continue
		if p.y < L.col_top - 6:
			continue
		var col: Array = game.state.columns[c]
		var ci := col.size() - 1
		for i in range(col.size() - 1, -1, -1):
			var rr := _col_card_rect(c, i)
			if p.y >= rr.position.y:
				ci = i
				break
		return {"kind": "pile", "type": P.COLUMN, "idx": c, "card_i": ci}
	return null

func _source_from_hit(hit) -> Dictionary:
	if hit == null or hit.kind != "pile":
		return {}
	if hit.type == P.CELL:
		if game.state.cells[hit.idx] == Cards.NONE:
			return {}
		return {"type": P.CELL, "idx": hit.idx, "n": 1}
	if hit.type == P.COLUMN:
		var col: Array = game.state.columns[hit.idx]
		if col.is_empty():
			return {}
		var n: int = col.size() - max(hit.card_i, 0)
		if n > Rules.run_length(col):
			return {"error": "這張牌下面不是紅黑交錯、由大到小的牌串，不能一起拿"}
		return {"type": P.COLUMN, "idx": hit.idx, "n": n}
	return {}

func _tap(hit) -> void:
	if hit == null:
		_clear_selection()
		return
	if hit.kind == "button":
		_press_button(hit.id)
		return
	if hit.kind == "overlay":
		if game.status == GameSession.Status.STUCK:
			overlay_dismissed = true
			queue_redraw()
		return
	if game.status == GameSession.Status.WON or game.status == GameSession.Status.FAILED:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var key := "%d:%d" % [hit.type, hit.idx]
	var is_double := key == last_tap_key and now - last_tap_time < DOUBLE_TAP_SEC
	last_tap_key = key
	last_tap_time = now
	if selection == null:
		var src := _source_from_hit(hit)
		if src.has("error"):
			_toast(src.error)
		elif not src.is_empty():
			_select(src)
		return
	# 已選取：同一處再點 → 雙擊自動移動或取消
	if hit.type == selection.type and hit.idx == selection.idx:
		if is_double:
			_auto_move({"type": selection.type, "idx": selection.idx, "n": 1} if selection.type == P.CELL else {"type": P.COLUMN, "idx": selection.idx, "n": 1})
		else:
			var src2 := _source_from_hit(hit)
			if not src2.is_empty() and not src2.has("error") and src2.n != selection.n:
				_select(src2)
			else:
				_clear_selection()
		return
	var m := _try_build_move(selection, hit.type, hit.idx)
	if not m.is_empty():
		_do_move(m)
		last_tap_key = ""
		return
	# 不能放：若點到的是另一個可拿的牌，就改選它
	var src3 := _source_from_hit(hit)
	var err := _explain(selection, hit.type, hit.idx)
	if hit.type != P.FOUNDATION and not src3.is_empty() and not src3.has("error"):
		_select(src3)
		return
	_toast(err if err != "" else "不能放在這裡")
	_clear_selection()

func _press_button(id: String) -> void:
	match id:
		"undo": _undo()
		"restart": _restart()
		"new": _new_game()
		"mode": _toggle_mode()
		"help":
			show_help = not show_help
			help_scroll = 0.0
			queue_redraw()
		"hint":
			_toast(Puzzles.info(game.puzzle_index).hint)
			toast_time = 6.0
		"close_help":
			show_help = false
			queue_redraw()
		"overlay_new": _new_game()
		"overlay_restart": _restart()
		"overlay_undo": _undo()
		"overlay_close":
			overlay_dismissed = true
			queue_redraw()
		"overlay_classic":
			game.start_classic(_random_seed())
			_after_reset()

# =====================================================================
# 輸入
# =====================================================================
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			grab_focus()
			if show_help:
				var hb = _hit_help(event.position)
				if hb != "":
					_press_button(hb)
				else:
					show_help = false
					queue_redraw()
				return
			pressing = true
			press_pos = event.position
			press_hit = _hit(event.position)
			dragging = false
		elif pressing:
			pressing = false
			if dragging:
				dragging = false
				var hit = _hit(event.position)
				if selection != null and hit != null and hit.kind == "pile" and not (hit.type == selection.type and hit.idx == selection.idx):
					var m := _try_build_move(selection, hit.type, hit.idx)
					if not m.is_empty():
						_do_move(m)
					else:
						var err := _explain(selection, hit.type, hit.idx)
						_toast(err if err != "" else "不能放在這裡")
						_clear_selection()
				else:
					_clear_selection()
				queue_redraw()
			else:
				_tap(press_hit)
		accept_event()
	elif event is InputEventMouseMotion and pressing:
		if not dragging and event.position.distance_to(press_pos) > DRAG_THRESHOLD and press_hit != null and press_hit.get("kind") == "pile" and not _overlay_active():
			var src := _source_from_hit(press_hit)
			if not src.is_empty() and not src.has("error") and game.status == GameSession.Status.PLAYING:
				_select(src)
				dragging = true
		if dragging:
			drag_pos = event.position
			queue_redraw()
		accept_event()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: int = event.keycode
	var handled := true
	if show_help and (k == KEY_ESCAPE or k == KEY_SLASH or k == KEY_F1 or k == KEY_QUESTION):
		show_help = false
		queue_redraw()
	elif k >= KEY_1 and k <= KEY_8:
		_key_pile(P.COLUMN, k - KEY_1)
	elif k >= KEY_KP_1 and k <= KEY_KP_8:
		_key_pile(P.COLUMN, k - KEY_KP_1)
	elif k in [KEY_A, KEY_S, KEY_D, KEY_F]:
		_key_pile(P.CELL, [KEY_A, KEY_S, KEY_D, KEY_F].find(k))
	elif k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER:
		if selection != null:
			var m := _try_build_move(selection, P.FOUNDATION, 0)
			if m.is_empty():
				_toast(_explain(selection, P.FOUNDATION, 0))
				_clear_selection()
			else:
				_do_move(m)
	elif k == KEY_ESCAPE:
		_clear_selection()
	elif k == KEY_Z or k == KEY_BACKSPACE:
		_undo()
	elif k == KEY_R:
		_restart()
	elif k == KEY_N:
		if game.mode == GameSession.Mode.CLASSIC:
			_new_game()
	elif k == KEY_M:
		_toggle_mode()
	elif k == KEY_H:
		if game.mode == GameSession.Mode.ENDGAME:
			_press_button("hint")
	elif k == KEY_F1 or k == KEY_SLASH or k == KEY_QUESTION:
		show_help = true
		queue_redraw()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()

## 鍵盤：先按來源（1–8 欄 / A S D F 暫存格），再按目的地；欄會自動選可搬的最長牌串
func _key_pile(t: int, idx: int) -> void:
	if game.status != GameSession.Status.PLAYING and game.status != GameSession.Status.STUCK:
		return
	if selection == null:
		var hit := {"kind": "pile", "type": t, "idx": idx, "card_i": 0}
		if t == P.COLUMN:
			var col: Array = game.state.columns[idx]
			hit.card_i = col.size() - Rules.run_length(col)
		var src := _source_from_hit(hit)
		if src.is_empty():
			_toast("這裡沒有牌可以拿")
		elif not src.has("error"):
			_select(src)
		return
	if selection.type == t and selection.idx == idx:
		# 同一欄再按一次：縮成只拿最上面一張
		if t == P.COLUMN and selection.n > 1:
			_select({"type": t, "idx": idx, "n": 1})
		else:
			_clear_selection()
		return
	var m := _try_build_move(selection, t, idx)
	if m.is_empty():
		_toast(_explain(selection, t, idx))
		_clear_selection()
	else:
		_do_move(m)

# =====================================================================
# 每幀
# =====================================================================
func _process(delta: float) -> void:
	var need := false
	if anim_t < 1.0:
		anim_t = min(1.0, anim_t + delta / ANIM_SEC)
		need = true
	if toast_time > 0.0:
		toast_time -= delta
		need = true
	if need:
		queue_redraw()
	if shot_path != "":
		shot_frames += 1
		if shot_frames == 8:
			var img := get_viewport().get_texture().get_image()
			img.save_png(shot_path)
			print("screenshot saved: ", shot_path, " ", img.get_size())
			get_tree().quit()

func _overlay_active() -> bool:
	if show_help:
		return false
	match game.status:
		GameSession.Status.WON, GameSession.Status.FAILED:
			return true
		GameSession.Status.STUCK:
			return not overlay_dismissed
	return false

# =====================================================================
# 繪製
# =====================================================================
func _draw() -> void:
	if L.is_empty():
		return
	_draw_background()
	if L.portrait:
		_draw_header_portrait()
	else:
		_draw_sidebar()
	_draw_slots()
	_draw_columns()
	_draw_buttons()
	_draw_drag()
	_draw_toast()
	if _overlay_active():
		_draw_overlay()
	if show_help:
		_draw_help()
	_publish_web_debug()

## 網頁版：把盤面摘要與排版座標放到 window.__paperCove，供自動化試玩測試讀取（不影響遊戲）
func _publish_web_debug() -> void:
	if not OS.has_feature("web"):
		return
	var r2a := func(r: Rect2) -> Array: return [r.position.x, r.position.y, r.size.x, r.size.y]
	var cols: Array = []
	for c in 8:
		var rects: Array = []
		for i in game.state.columns[c].size():
			rects.append(r2a.call(_col_card_rect(c, i)))
		cols.append({"x": L.col_x[c], "cards": game.state.columns[c].map(func(x): return Cards.code_of(x)), "rects": rects})
	var d := {
		"viewport": [size.x, size.y],
		"portrait": L.portrait,
		"mode": "endgame" if game.mode == GameSession.Mode.ENDGAME else "classic",
		"status": ["playing", "won", "failed", "stuck"][game.status],
		"moves": game.moves_used(),
		"cardsLeft": game.state.cards_left(),
		"selection": selection,
		"toast": toast_text if toast_time > 0 else "",
		"cells": L.cells.map(r2a),
		"founds": L.founds.map(r2a),
		"columns": cols,
		"buttons": L.buttons.map(func(b): return {"id": b.id, "rect": r2a.call(b.rect)}),
		"overlayButtons": L.get("overlay_buttons", []).map(func(b): return {"id": b.id, "rect": r2a.call(b.rect)}) if _overlay_active() else [],
	}
	JavaScriptBridge.eval("window.__paperCove = " + JSON.stringify(d) + ";", true)

func _draw_background() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_SEA)
	# 海灣波紋：以正弦曲線畫出淡淡的水紋（原創圖樣）
	var rows := int(size.y / 46.0) + 2
	for r in rows:
		var y := r * 46.0 + 20.0
		var pts := PackedVector2Array()
		var x := 0.0
		while x <= size.x + 20:
			pts.append(Vector2(x, y + sin(x / 38.0 + r * 1.7) * 4.0))
			x += 10.0
		draw_polyline(pts, C_WAVE, 1.5, true)
	if L.portrait:
		draw_rect(Rect2(0, L.bottom_bar.position.y - 4, size.x, size.y - L.bottom_bar.position.y + 4), C_SEA_DEEP)
	else:
		draw_rect(Rect2(0, 0, L.sidebar.end.x + 8, size.y), C_SEA_DEEP)

func _text(t: String, pos: Vector2, fs: int, color: Color, bold := false, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string(font_bold if bold else font_regular, pos, t, align, width, fs, color)

func _status_line() -> String:
	if game.mode == GameSession.Mode.ENDGAME:
		return "剩 %d／%d 步" % [max(game.moves_remaining(), 0), game.move_limit]
	return "步數 %d" % game.moves_used()

func _draw_header_portrait() -> void:
	var r: Rect2 = L.header
	_text("紙灣接龍", r.position + Vector2(2, 26), 22, C_TEXT_LIGHT, true)
	var mode_t := "限步殘局" if game.mode == GameSession.Mode.ENDGAME else "經典 #%d" % game.seed_value
	_text(mode_t, r.position + Vector2(2, 52), 14, C_TEXT_DIM)
	# 右側：步數
	var st := _status_line()
	var col := C_GOLD if game.mode == GameSession.Mode.ENDGAME and game.moves_remaining() <= 1 else C_TEXT_LIGHT
	_text(st, Vector2(r.position.x, r.position.y + 28), 20, col, true, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)
	var sub := "剩 %d 張待收" % game.state.cards_left()
	if game.mode == GameSession.Mode.ENDGAME:
		sub = Puzzles.info(game.puzzle_index).title
	_text(sub, Vector2(r.position.x, r.position.y + 52), 13, C_TEXT_DIM, false, HORIZONTAL_ALIGNMENT_RIGHT, r.size.x)

func _draw_sidebar() -> void:
	var r: Rect2 = L.sidebar
	_text("紙灣接龍", r.position + Vector2(0, 30), 28, C_TEXT_LIGHT, true)
	var mode_t := "限步殘局" if game.mode == GameSession.Mode.ENDGAME else "經典模式"
	_text(mode_t, r.position + Vector2(0, 62), 16, C_MINT, true)
	if game.mode == GameSession.Mode.ENDGAME:
		_text(Puzzles.info(game.puzzle_index).title, r.position + Vector2(0, 88), 14, C_TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT, r.size.x)
	else:
		_text("牌局 #%d" % game.seed_value, r.position + Vector2(0, 88), 14, C_TEXT_DIM)
	var col := C_GOLD if game.mode == GameSession.Mode.ENDGAME and game.moves_remaining() <= 1 else C_TEXT_LIGHT
	_text(_status_line(), r.position + Vector2(0, 128), 26, col, true)
	_text("剩 %d 張待收" % game.state.cards_left(), r.position + Vector2(0, 156), 14, C_TEXT_DIM)
	var ky: float = max(r.end.y - 112.0, L.tips_y)
	var tips := ["鍵盤：1–8 選欄、A S D F 暫存格", "空白鍵收牌、Esc 取消", "滑鼠：點選或拖曳；雙擊自動收牌"]
	if ky + 90.0 <= r.end.y:
		for i in tips.size():
			_text(tips[i], Vector2(r.position.x, ky + i * 22.0), 12, C_TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT, r.size.x)
		_text("工作名 · 原型 v0.1", Vector2(r.position.x, r.end.y - 6), 11, Color(1, 1, 1, 0.35))

func _is_target(t: int, idx: int) -> bool:
	for x in legal_targets:
		if x.type == t and x.idx == idx:
			return true
	return false

func _draw_slot(rect: Rect2, label: String, highlight: bool, suit := -1) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_SLOT if not highlight else Color(C_MINT, 0.25)
	sb.border_color = C_SLOT_LINE if not highlight else C_MINT
	sb.set_border_width_all(2 if highlight else 1)
	sb.set_corner_radius_all(int(L.cw * 0.12))
	draw_style_box(sb, rect)
	if suit >= 0:
		Suits.draw(self, suit, rect.get_center() - Vector2(0, rect.size.y * 0.06), rect.size.x * 0.42, Color(1, 1, 1, 0.22))
	if label != "":
		var fs := int(clamp(L.cw * 0.22, 10, 15))
		_text(label, Vector2(rect.position.x, rect.end.y - fs * 0.6), fs, Color(1, 1, 1, 0.45), false, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)

func _draw_slots() -> void:
	var keys := ["A", "S", "D", "F"]
	for i in 4:
		_draw_slot(L.cells[i], "暫存" if L.portrait else "暫存 " + keys[i], _is_target(P.CELL, i))
		var c: int = game.state.cells[i]
		if c != Cards.NONE and not _is_dragged(P.CELL, i, 0):
			var sel: bool = selection != null and selection.type == P.CELL and selection.idx == i
			_draw_card(c, _anim_pos(c, L.cells[i].position), sel)
	for s in 4:
		_draw_slot(L.founds[s], "A", _is_target(P.FOUNDATION, s), s)
		var r: int = game.state.foundations[s]
		if r > 1:
			_draw_card(Cards.make(s, r - 1), L.founds[s].position, false)
		if r > 0:
			var c2 := Cards.make(s, r)
			_draw_card(c2, _anim_pos(c2, L.founds[s].position), false)

func _draw_columns() -> void:
	for c in 8:
		var base := Rect2(L.col_x[c], L.col_top, L.cw, L.ch)
		var col: Array = game.state.columns[c]
		if col.is_empty():
			_draw_slot(base, str(c + 1) if not L.portrait else "", _is_target(P.COLUMN, c))
		elif _is_target(P.COLUMN, c):
			var last := _col_card_rect(c, col.size() - 1)
			draw_rect(Rect2(last.position.x - 3, last.position.y - 3, last.size.x + 6, last.size.y + 6), Color(C_MINT, 0.9), false, 3.0)
		if not L.portrait:
			_text(str(c + 1), Vector2(L.col_x[c], L.col_bottom + 30), 13, Color(1, 1, 1, 0.3), false, HORIZONTAL_ALIGNMENT_CENTER, L.cw)
		for i in col.size():
			if _is_dragged(P.COLUMN, c, i):
				continue
			var rr := _col_card_rect(c, i)
			var sel: bool = selection != null and selection.type == P.COLUMN and selection.idx == c and i >= col.size() - selection.n
			var pos := _anim_pos(col[i], rr.position)
			if sel:
				pos.y -= 3.0
			_draw_card(col[i], pos, sel)

func _is_dragged(t: int, idx: int, i: int) -> bool:
	if not dragging or selection == null:
		return false
	if selection.type != t or selection.idx != idx:
		return false
	if t == P.CELL:
		return true
	return i >= game.state.columns[idx].size() - selection.n

func _draw_drag() -> void:
	if not dragging or selection == null:
		return
	var off := drag_pos - press_pos
	if selection.type == P.CELL:
		_draw_card(game.state.cells[selection.idx], L.cells[selection.idx].position + off, true)
	else:
		var col: Array = game.state.columns[selection.idx]
		for i in range(col.size() - selection.n, col.size()):
			_draw_card(col[i], _col_card_rect(selection.idx, i).position + off, true)

func _anim_pos(card: int, target: Vector2) -> Vector2:
	if anim_t >= 1.0 or not anim_from.has(card):
		return target
	var t := 1.0 - pow(1.0 - anim_t, 3.0)
	return anim_from[card].lerp(target, t)

func _draw_card(card: int, pos: Vector2, selected: bool) -> void:
	var cw: float = L.cw
	var ch: float = L.ch
	var rect := Rect2(pos, Vector2(cw, ch))
	var sb := _style_card_sel if selected else _style_card
	sb.set_corner_radius_all(int(cw * 0.12))
	sb.set_border_width_all(3 if selected else 1)
	draw_style_box(sb, rect)
	var color := C_CORAL if Cards.is_red(card) else C_INK
	var rank: String = Cards.RANK_LABELS[Cards.rank_of(card) - 1]
	var suit := Cards.suit_of(card)
	# 左上角：大字點數（疊牌時露出的那一截就看得清楚）
	var fs := int(clamp(cw * 0.40, 13, 34))
	var tx := pos.x + cw * 0.08
	if rank == "10":
		_text(rank, Vector2(tx - cw * 0.03, pos.y + fs * 0.98), int(fs * 0.86), color, true)
	else:
		_text(rank, Vector2(tx, pos.y + fs * 0.98), fs, color, true)
	# 右上角小花色
	var ss := cw * 0.30
	Suits.draw(self, suit, Vector2(pos.x + cw - ss * 0.62 - cw * 0.04, pos.y + fs * 0.62), ss, color)
	# 中央：大花色＋紙紋飾線
	var mid := pos + Vector2(cw * 0.5, ch * 0.62)
	if Cards.rank_of(card) >= 11:
		# 人頭牌：以同心圓章紋與字母做出本作自己的樣式
		draw_arc(mid, cw * 0.30, 0, TAU, 32, Color(color, 0.5), 1.5, true)
		draw_arc(mid, cw * 0.36, 0, TAU, 32, Color(color, 0.25), 1.0, true)
		Suits.draw(self, suit, mid, cw * 0.34, color)
	else:
		Suits.draw(self, suit, mid, cw * 0.46, color)
	# 底部一條海浪細線，作為本作牌面的識別
	var wy := pos.y + ch - ch * 0.1
	var pts := PackedVector2Array()
	var steps := 12
	for k in steps + 1:
		var x := pos.x + cw * 0.15 + (cw * 0.7) * k / steps
		pts.append(Vector2(x, wy + sin(k * PI / 3.0) * 1.6))
	draw_polyline(pts, Color(color, 0.28), 1.2, true)

func _draw_buttons() -> void:
	for b in L.buttons:
		var r: Rect2 = b.rect
		var disabled: bool = b.id == "undo" and not game.can_undo()
		draw_style_box(_style_btn, r)
		var c := C_TEXT_LIGHT if not disabled else Color(1, 1, 1, 0.3)
		if L.portrait:
			_text(_button_label(b.id), Vector2(r.position.x, r.position.y + r.size.y / 2 + 7), 17, c, true, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
		else:
			_text(_button_caption(b.id), Vector2(r.position.x + 14, r.position.y + r.size.y / 2 + 6), 16, c, true)

func _draw_toast() -> void:
	if toast_time <= 0.0 or toast_text == "":
		return
	var a: float = clamp(toast_time / 0.4, 0.0, 1.0)
	var r: Rect2 = L.toast_rect
	var fs := 14
	var tw := font_regular.get_string_size(toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var w: float = min(r.size.x, tw + 32)
	var box := Rect2(r.position.x + (r.size.x - w) / 2.0, r.position.y, w, r.size.y)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.15, 0.17, 0.92 * a)
	sb.set_corner_radius_all(int(r.size.y / 2))
	draw_style_box(sb, box)
	# 長訊息自動縮字
	var fs2 := fs
	while fs2 > 10 and font_regular.get_string_size(toast_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x > w - 20:
		fs2 -= 1
	_text(toast_text, Vector2(box.position.x, box.position.y + box.size.y / 2 + fs2 * 0.36), fs2, Color(C_TEXT_LIGHT, a), false, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)

func _draw_overlay() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	var r: Rect2 = L.overlay
	draw_style_box(_style_panel, r)
	var title := ""
	var body := ""
	var btns: Array = []
	var endg: bool = game.mode == GameSession.Mode.ENDGAME
	match game.status:
		GameSession.Status.WON:
			title = "成功收完！" if endg else "通關！"
			body = ("用了 %d 步，在 %d 步限制內完成。" % [game.moves_used(), game.move_limit]) if endg else ("共 %d 步完成這一局。" % game.moves_used())
			btns = [["overlay_restart", "再玩一次"], ["overlay_classic" if endg else "overlay_new", "去經典模式" if endg else "發新牌局"]]
		GameSession.Status.FAILED:
			title = "步數用完了"
			body = "還剩 %d 張沒收。可以退一步換個走法，或從頭重試。" % game.state.cards_left()
			btns = [["overlay_undo", "復原一步"], ["overlay_restart", "重試本題"]]
		GameSession.Status.STUCK:
			title = "無步可走"
			body = "暫存格和欄位都卡住了。可以復原幾步再試。"
			btns = [["overlay_undo", "復原一步"], ["overlay_restart", "重開"], ["overlay_close", "看看盤面"]]
	_text(title, Vector2(r.position.x, r.position.y + 56), 28, C_INK, true, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	_draw_wrapped(body, Rect2(r.position.x + 24, r.position.y + 84, r.size.x - 48, 80), 16, C_INK)
	L.overlay_buttons = []
	var bw := (r.size.x - 32 - (btns.size() - 1) * 10.0) / btns.size()
	for i in btns.size():
		var br := Rect2(r.position.x + 16 + i * (bw + 10), r.end.y - 72, bw, 52)
		L.overlay_buttons.append({"id": btns[i][0], "rect": br})
		draw_style_box(_style_btn_primary if i == 0 else _style_btn, br)
		var sb2 := StyleBoxFlat.new()
		if i != 0:
			sb2.bg_color = Color(C_INK, 0.08)
			sb2.set_corner_radius_all(12)
			draw_style_box(sb2, br)
		_text(btns[i][1], Vector2(br.position.x, br.position.y + 33), 17, C_INK, true, HORIZONTAL_ALIGNMENT_CENTER, br.size.x)

const NO_LINE_START := "，。、：；！？」』）》"

func _draw_wrapped(t: String, r: Rect2, fs: int, color: Color, font: Font = null, measure_only := false) -> float:
	var f := font if font != null else font_regular
	var lines: PackedStringArray = []
	for para in t.split("\n"):
		var line := ""
		for ch in para:
			# 簡易避頭點：標點不放行首
			if f.get_string_size(line + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x and not NO_LINE_START.contains(ch):
				lines.append(line)
				line = ch
			else:
				line += ch
		lines.append(line)
	var y := r.position.y + fs
	for ln in lines:
		if not measure_only:
			draw_string(f, Vector2(r.position.x, y), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
		y += (fs * 0.9 if ln == "" else fs * 1.5)
	return y

const HELP_TEXT := "目標：把四種花色各自從 A 依序收到 K，放進收牌區。\n\n桌面：8 欄牌全部翻開。欄上只能接「顏色相反、小一點」的牌，例如黑 8 下面接紅 7。空欄可以放任何牌。\n\n暫存格：4 格，每格暫放 1 張。\n\n成串搬牌：一次可搬的張數 =（空暫存格 + 1）×2 的「空欄數」次方；目的地若是空欄，那一欄不算。\n\n限步殘局：從快收完的固定牌局開始，在限定步數內收完。用完步數就失敗，可以復原或重試。\n\n手機：先點要拿的牌（點中間的牌會連同下面整串一起拿），再點目的地。綠框是能放的位置。同一張牌連點兩下會自動收牌或放進暫存格。\n\n電腦：滑鼠點選或拖曳。鍵盤 1–8 選欄、A S D F 選暫存格、空白鍵收牌、Z 復原、R 重開、N 新局、M 切換模式、Esc 取消、? 說明。\n\n《紙灣接龍》是工作名，牌面、圖案與介面皆為本作原創。使用 Godot Engine（MIT 授權）與 Noto Sans TC 字型子集（SIL OFL 1.1），完整授權見 THIRD_PARTY_NOTICES.txt。"

func _draw_help() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.5))
	var w: float = min(size.x - 24.0, 560.0)
	var hgt: float = min(size.y - 60.0, 700.0)
	var r := Rect2((size.x - w) / 2.0, (size.y - hgt) / 2.0, w, hgt)
	draw_style_box(_style_panel, r)
	_text("玩法與操作", Vector2(r.position.x + 22, r.position.y + 42), 22, C_INK, true)
	var area := Rect2(r.position.x + 22, r.position.y + 58, r.size.x - 44, r.size.y - 130)
	var fs := 16
	while fs > 11 and _draw_wrapped(HELP_TEXT, area, fs, C_INK, null, true) > area.end.y:
		fs -= 1
	_draw_wrapped(HELP_TEXT, area, fs, C_INK)
	var br := Rect2(r.position.x + 22, r.end.y - 64, r.size.x - 44, 48)
	L.help_close = br
	draw_style_box(_style_btn_primary, br)
	_text("知道了", Vector2(br.position.x, br.position.y + 31), 17, C_INK, true, HORIZONTAL_ALIGNMENT_CENTER, br.size.x)

func _hit_help(p: Vector2) -> String:
	if L.has("help_close") and L.help_close.has_point(p):
		return "close_help"
	return ""
