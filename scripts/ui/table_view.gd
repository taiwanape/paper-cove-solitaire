## 紙灣接龍：畫面（介面層）。標題畫面＋牌桌；只負責排版、繪製、動畫與輸入，規則全部交給 scripts/rules/。
extends Control

const Cards := preload("res://scripts/rules/cards.gd")
const Rules := preload("res://scripts/rules/rules.gd")
const GameSession := preload("res://scripts/rules/game_session.gd")
const Puzzles := preload("res://scripts/rules/puzzles.gd")
const Suits := preload("res://scripts/ui/suit_shapes.gd")
const Art := preload("res://scripts/ui/art.gd")
const P := Rules.Pile

enum Screen { TITLE, GAME }
const SAVE_PATH := "user://paper_cove_save.json"
const DOUBLE_TAP_SEC := 0.35
const DRAG_THRESHOLD := 10.0
const MOVE_SEC := 0.24
const DEAL_STAGGER := 0.018
const CELEBRATE_PANEL_DELAY := 1.6
const TEXT_LIGHT := Color("fffaf0")
const TEXT_DIM := Color(1, 0.97, 0.9, 0.75)

var game = GameSession.new()
var screen: int = Screen.TITLE
var L := {}
var clock := 0.0

var selection = null
var legal_targets: Array = []
var toast_text := ""
var toast_time := 0.0
var show_help := false
var overlay_dismissed := false

var press_pos := Vector2.ZERO
var press_hit = null
var pressing := false
var pressed_button := ""
var dragging := false
var drag_pos := Vector2.ZERO
var last_tap_time := -10.0
var last_tap_key := ""

var anims := {}            # card -> {from, t0, dur, flip, arc}
var shake_cards: Array = []
var shake_t0 := -10.0
var celebrate_t0 := -100.0
var confetti: Array = []
var _was_won := false

var shot_path := ""
var shot_frames := 0
var shot_wait := 8

func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	Art.font_regular = _load_font("res://assets/fonts/PaperCoveUI-Medium.ttf")
	Art.font_bold = _load_font("res://assets/fonts/PaperCoveUI-Bold.ttf")
	Art.font_round = _load_font("res://assets/fonts/PaperCoveRound.ttf")
	game.start_classic(_random_seed())
	_load_save()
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

# ---------------------------------------------------------------- 存檔
func _save() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(game.to_dict()))

func _load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var d = JSON.parse_string(f.get_as_text())
	if d is Dictionary:
		var g2 = GameSession.new()
		if g2.from_dict(d):
			game = g2

func _has_continue() -> bool:
	return game.is_in_progress()

# ---------------------------------------------------------------- 截圖／展示參數
## --shot=out.png --scenario=title|classic|select|endgame|endgame-select|endgame-fail|endgame-win|help|title-help --seed=N
func _parse_cmdline() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			game.start_classic(int(a.substr(7)))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--wait="):
			shot_wait = int(a.substr(7))
		elif a.begins_with("--scenario="):
			_apply_scenario(a.substr(11))

func _apply_scenario(name: String) -> void:
	if name.begins_with("title"):
		screen = Screen.TITLE
		show_help = name == "title-help"
		return
	screen = Screen.GAME
	match name:
		"endgame", "endgame-select", "endgame-win", "endgame-fail":
			game.start_endgame(0)
			if name == "endgame-select":
				_select({"type": P.COLUMN, "idx": 2, "n": 1})
			elif name == "endgame-win":
				for m in [Rules.move(P.COLUMN, 2, P.CELL, 0), Rules.move(P.COLUMN, 2, P.FOUNDATION, 1), Rules.move(P.COLUMN, 2, P.FOUNDATION, 0), Rules.move(P.CELL, 0, P.FOUNDATION, 0)]:
					game.try_move(m)
				_start_celebration()
				celebrate_t0 = -0.5
			elif name == "endgame-fail":
				for m in [Rules.move(P.COLUMN, 2, P.COLUMN, 0), Rules.move(P.COLUMN, 0, P.CELL, 0), Rules.move(P.COLUMN, 2, P.FOUNDATION, 1), Rules.move(P.COLUMN, 2, P.FOUNDATION, 0)]:
					game.try_move(m)
		"select", "classic-moved":
			var ms: Array = Rules.legal_moves(game.state, true)
			for m in ms:
				if m.src_type == P.COLUMN and m.dst_type == P.COLUMN and not game.state.columns[m.dst].is_empty():
					if name == "select":
						_select({"type": P.COLUMN, "idx": m.src, "n": m.n})
					else:
						game.try_move(m)
					break
		"deal":
			_relayout()
			_start_deal()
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
	_layout_title(L.safe)
	queue_redraw()

func _layout_portrait(r: Rect2) -> void:
	var m := 8.0
	var gap := 5.0
	var group_gap := 10.0
	var top := r.position.y + 6.0
	L.hud = Rect2(r.position.x + m, top, r.size.x - 2 * m, 54)
	var cw: float = min((r.size.x - 2 * m - 6 * gap - group_gap) / 8.0, 92.0)
	var ch := cw * 1.42
	L.cw = cw
	L.ch = ch
	var total_w := cw * 8 + gap * 6 + group_gap
	var x0 := r.position.x + (r.size.x - total_w) / 2.0
	var slot_y := top + 66.0
	L.cells = []
	L.founds = []
	for i in 4:
		L.cells.append(Rect2(x0 + i * (cw + gap), slot_y, cw, ch))
	for i in 4:
		L.founds.append(Rect2(x0 + 4 * (cw + gap) - gap + group_gap + i * (cw + gap), slot_y, cw, ch))
	var col_gap: float = min((r.size.x - 2 * m - 8 * cw) / 7.0, 14.0)
	var cx0 := r.position.x + (r.size.x - (8 * cw + 7 * col_gap)) / 2.0
	L.col_x = []
	for i in 8:
		L.col_x.append(cx0 + i * (cw + col_gap))
	L.col_gap = col_gap
	L.col_top = slot_y + ch + 14.0
	var bar_h := 64.0
	L.bottom_bar = Rect2(r.position.x, r.end.y - bar_h - 6.0, r.size.x, bar_h + 6.0)
	L.col_bottom = L.bottom_bar.position.y - 28.0
	L.fan_default = max(ch * 0.36, 22.0)
	L.toast_rect = Rect2(r.position.x + 16, L.bottom_bar.position.y - 48, r.size.x - 32, 38)
	L.deck = Vector2(r.position.x + r.size.x * 0.5 - cw * 0.5, r.end.y - ch * 0.3)
	var ids := _button_ids()
	L.buttons = [{"id": "home", "rect": Rect2(L.hud.position.x + 5, L.hud.position.y + 5, 44, 44)}]
	var bw := (r.size.x - 2 * m - (ids.size() - 1) * 8.0) / ids.size()
	for i in ids.size():
		L.buttons.append({"id": ids[i], "rect": Rect2(r.position.x + m + i * (bw + 8.0), L.bottom_bar.position.y + 4, bw, 58)})
	_compute_fans()

func _layout_landscape(r: Rect2) -> void:
	var m := 16.0
	var side_w: float = clamp(r.size.x * 0.18, 190.0, 270.0)
	L.sidebar = Rect2(r.position.x + m, r.position.y + m, side_w, r.size.y - 2 * m)
	var main := Rect2(L.sidebar.end.x + m * 1.5, r.position.y + m, r.end.x - L.sidebar.end.x - 2.5 * m, r.size.y - 2 * m)
	L.main = main
	var gap := 12.0
	var ch_by_h := (main.size.y - 3 * gap) / 4.0
	var cw_by_w := (main.size.x - 9 * gap - 2 * 18.0) / 10.0
	var cw: float = min(min(cw_by_w, ch_by_h / 1.42), 120.0)
	var ch := cw * 1.42
	L.cw = cw
	L.ch = ch
	var total_w := cw * 10 + gap * 7 + 2 * 28.0
	var x0 := main.position.x + (main.size.x - total_w) / 2.0
	L.cells = []
	L.founds = []
	for i in 4:
		L.cells.append(Rect2(x0, main.position.y + i * (ch + gap), cw, ch))
	for i in 4:
		L.founds.append(Rect2(x0 + total_w - cw, main.position.y + i * (ch + gap), cw, ch))
	L.col_x = []
	var cx0 := x0 + cw + 28.0
	for i in 8:
		L.col_x.append(cx0 + i * (cw + gap))
	L.col_gap = gap
	L.col_top = main.position.y
	L.col_bottom = main.end.y - 40.0
	L.fan_default = ch * 0.30
	L.toast_rect = Rect2(cx0, main.end.y - 36, 8 * cw + 7 * gap, 36)
	L.deck = Vector2(cx0 + 3.5 * (cw + gap), main.end.y + ch * 0.2)
	var ids := ["home"] + _button_ids()
	L.buttons = []
	var by: float = L.sidebar.position.y + 196.0
	var avail_h: float = L.sidebar.end.y - by - 12.0
	var step: float = clamp(avail_h / ids.size(), 50.0, 62.0)
	for i in ids.size():
		L.buttons.append({"id": ids[i], "rect": Rect2(L.sidebar.position.x + 12, by + i * step, side_w - 24, step - 8.0)})
	L.tips_y = by + ids.size() * step + 14.0
	_compute_fans()

func _layout_title(r: Rect2) -> void:
	var ids: Array = []
	if _has_continue():
		ids.append("title_continue")
	ids.append_array(["title_classic", "title_endgame", "title_help"])
	L.title_buttons = []
	if L.portrait:
		var bw: float = min(r.size.x - 56.0, 320.0)
		var bh := 62.0
		var gapy := 12.0
		var total := ids.size() * bh + (ids.size() - 1) * gapy
		var y0: float = max(r.position.y + r.size.y * 0.56, r.end.y - total - 50.0)
		y0 = min(y0, r.end.y - total - 40.0)
		for i in ids.size():
			L.title_buttons.append({"id": ids[i], "rect": Rect2(r.position.x + (r.size.x - bw) / 2.0, y0 + i * (bh + gapy), bw, bh)})
		L.logo_c = Vector2(r.position.x + r.size.x / 2.0, r.position.y + r.size.y * 0.15)
		L.logo_fs = int(min(r.size.x * 0.16, 64.0))
		L.fan_c = Vector2(r.position.x + r.size.x / 2.0, (L.logo_c.y + L.logo_fs * 1.4 + y0) / 2.0 + 10.0)
		L.fan_cw = min(r.size.x * 0.21, (y0 - L.logo_c.y - L.logo_fs * 1.6) / 1.42 * 0.62)
	else:
		var bh2: float = clamp(r.size.y * 0.085, 54.0, 74.0)
		var bw2: float = min((r.size.x - 80.0 - (ids.size() - 1) * 16.0) / ids.size(), 250.0)
		var total2 := ids.size() * bw2 + (ids.size() - 1) * 16.0
		var y2 := r.end.y - bh2 - r.size.y * 0.09
		for i in ids.size():
			L.title_buttons.append({"id": ids[i], "rect": Rect2(r.position.x + (r.size.x - total2) / 2.0 + i * (bw2 + 16.0), y2, bw2, bh2)})
		L.logo_fs = int(clamp(r.size.y * 0.12, 40.0, 96.0))
		L.logo_c = Vector2(r.position.x + r.size.x / 2.0, r.position.y + r.size.y * 0.14)
		L.fan_c = Vector2(r.position.x + r.size.x / 2.0, (L.logo_c.y + L.logo_fs * 1.5 + y2) / 2.0 + 6.0)
		L.fan_cw = min(r.size.y * 0.2, (y2 - L.logo_c.y - L.logo_fs * 1.6) / 1.42 * 0.62)

func _button_ids() -> Array:
	if game.mode == GameSession.Mode.ENDGAME:
		return ["undo", "restart", "hint", "help"]
	return ["undo", "restart", "new", "help"]

func _button_style(id: String) -> Dictionary:
	var endg: bool = game.mode == GameSession.Mode.ENDGAME
	match id:
		"home": return {"color": Art.BTN_TEAL, "label": "首頁", "icon": "home", "key": "Q"}
		"undo": return {"color": Art.BTN_NAVY, "label": "復原", "icon": "undo", "key": "Z"}
		"restart": return {"color": Art.BTN_TEAL, "label": "重試" if endg else "重開", "icon": "restart", "key": "R"}
		"new": return {"color": Art.BTN_CORAL, "label": "新局", "icon": "new", "key": "N"}
		"hint": return {"color": Art.BTN_GOLD, "label": "提示", "icon": "hint", "key": "H"}
		"help": return {"color": Art.BTN_SAND, "label": "說明", "icon": "help", "key": "?", "dark": true}
		"title_continue": return {"color": Art.BTN_GOLD, "label": "繼續遊戲", "icon": "continue", "sub": "回到上次的牌局"}
		"title_classic": return {"color": Art.BTN_CORAL, "label": "開始遊戲", "icon": "play", "sub": "經典模式 · 發一副新牌"}
		"title_endgame": return {"color": Art.BTN_TEAL, "label": "限步殘局", "icon": "flag", "sub": "在限定步數內收完"}
		"title_help": return {"color": Art.BTN_SAND, "label": "玩法說明", "icon": "book", "sub": "三十秒看懂規則", "dark": true}
	return {"color": Art.BTN_NAVY, "label": id, "icon": ""}

func _compute_fans() -> void:
	L.fans = []
	var avail: float = L.col_bottom - L.col_top - L.ch
	for i in 8:
		var n: int = game.state.columns[i].size()
		var f: float = L.fan_default
		if n > 1:
			f = min(f, avail / float(n - 1))
		L.fans.append(max(f, 12.0))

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
# 動畫
# =====================================================================
func _with_anim(fn: Callable) -> void:
	var before := _card_positions(game.state)
	fn.call()
	_compute_fans()
	var after := _card_positions(game.state)
	var k := 0
	for c in after:
		if before.has(c) and before[c].distance_to(after[c]) > 0.5:
			var cur := _visual_pos(c, before[c])
			var dist: float = cur.distance_to(after[c])
			anims[c] = {"from": cur, "t0": clock + k * 0.035, "dur": MOVE_SEC + min(dist / 3000.0, 0.12), "flip": false, "arc": min(dist * 0.18, 46.0)}
			k += 1
	overlay_dismissed = false
	_check_win()
	_save()
	queue_redraw()

func _visual_pos(card: int, fallback: Vector2) -> Vector2:
	if not anims.has(card):
		return fallback
	var a: Dictionary = anims[card]
	var p: float = clamp((clock - a.t0) / a.dur, 0.0, 1.0)
	return a.from.lerp(fallback, _ease_out(p))

func _ease_out(p: float) -> float:
	return 1.0 - pow(1.0 - p, 3.0)

func _start_deal() -> void:
	anims.clear()
	var order := 0
	var pos := _card_positions(game.state)
	# 依發牌順序：一列一列輪流
	var maxn := 0
	for c in 8:
		maxn = max(maxn, game.state.columns[c].size())
	for i in maxn:
		for c in 8:
			var col: Array = game.state.columns[c]
			if i < col.size():
				anims[col[i]] = {"from": L.deck, "t0": clock + 0.15 + order * DEAL_STAGGER, "dur": 0.34, "flip": true, "arc": 30.0}
				order += 1
	for i in 4:
		var cc: int = game.state.cells[i]
		if cc != Cards.NONE:
			anims[cc] = {"from": L.deck, "t0": clock + 0.15 + order * DEAL_STAGGER, "dur": 0.34, "flip": true, "arc": 30.0}
			order += 1
	queue_redraw()

func _finish_anims() -> void:
	anims.clear()

func _anims_running() -> bool:
	for c in anims:
		var a: Dictionary = anims[c]
		if clock < a.t0 + a.dur:
			return true
	return false

## 牌目前的畫法：{pos, scale, flipx, face, active, waiting}
func _card_visual(card: int, target: Vector2) -> Dictionary:
	if not anims.has(card):
		return {"pos": target, "scale": 1.0, "flipx": 1.0, "face": true, "active": false}
	var a: Dictionary = anims[card]
	var p: float = (clock - a.t0) / a.dur
	if p >= 1.0:
		return {"pos": target, "scale": 1.0, "flipx": 1.0, "face": true, "active": false}
	if p < 0.0:
		return {"pos": a.from, "scale": 1.0, "flipx": 1.0, "face": not a.flip, "active": true, "waiting": true}
	var e := _ease_out(p)
	var pos: Vector2 = a.from.lerp(target, e) - Vector2(0, a.arc * sin(PI * p))
	var v := {"pos": pos, "scale": 1.0 + 0.07 * sin(PI * p), "flipx": 1.0, "face": true, "active": true}
	if a.flip:
		var fp: float = clamp((p - 0.35) / 0.5, 0.0, 1.0)
		v.face = fp >= 0.5
		v.flipx = max(abs(cos(PI * fp)), 0.06)
	return v

func _shake_offset(card: int) -> float:
	var dt := clock - shake_t0
	if dt > 0.35 or not shake_cards.has(card):
		return 0.0
	return sin(dt * 55.0) * 6.0 * (1.0 - dt / 0.35)

func _check_win() -> void:
	var won: bool = game.status == GameSession.Status.WON
	if won and not _was_won:
		_start_celebration()
	_was_won = won

func _start_celebration() -> void:
	_was_won = true
	celebrate_t0 = clock
	confetti.clear()
	var colors := [Art.BTN_CORAL, Art.BTN_GOLD, Art.BTN_TEAL, Art.MINT, Art.PAPER, Color("ff9fb0")]
	for i in 140:
		confetti.append({
			"pos": Vector2(randf() * size.x, -randf() * size.y * 0.6 - 20.0),
			"vel": Vector2(randf_range(-40, 40), randf_range(80, 220)),
			"rot": randf() * TAU, "vr": randf_range(-6, 6),
			"w": randf_range(6, 12), "h": randf_range(3, 7),
			"color": colors[i % colors.size()], "sway": randf() * TAU,
		})

# =====================================================================
# 狀態變更
# =====================================================================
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

func _reject(err: String) -> void:
	# 被拒：選取的牌左右搖一下
	shake_cards = []
	if selection != null:
		if selection.type == P.CELL:
			shake_cards = [game.state.cells[selection.idx]]
		else:
			var col: Array = game.state.columns[selection.idx]
			shake_cards = col.slice(col.size() - selection.n)
	shake_t0 = clock
	_toast(err if err != "" else "不能放在這裡")
	_clear_selection()

func _undo() -> void:
	if not game.can_undo():
		_toast("已經在最開始了")
		return
	_with_anim(func(): game.undo())
	_clear_selection()

func _restart() -> void:
	game.restart()
	_after_reset()
	_toast("重試本題" if game.mode == GameSession.Mode.ENDGAME else "重開同一局")

func _new_game() -> void:
	game.start_classic(_random_seed())
	_after_reset()
	_toast("新牌局 #%d" % game.seed_value)

func _start_mode(endgame: bool) -> void:
	if endgame:
		game.start_endgame(0)
		_toast("限步殘局：%d 步內收完所有牌" % game.move_limit)
	else:
		game.start_classic(_random_seed())
		_toast("新牌局 #%d" % game.seed_value)
	screen = Screen.GAME
	_after_reset()

func _after_reset() -> void:
	_clear_selection()
	_was_won = false
	confetti.clear()
	celebrate_t0 = -100.0
	overlay_dismissed = false
	_relayout()
	_start_deal()
	_save()

func _go_title() -> void:
	_finish_anims()
	_clear_selection()
	show_help = false
	screen = Screen.TITLE
	_save()
	_relayout()

func _continue() -> void:
	screen = Screen.GAME
	_clear_selection()
	_relayout()
	_start_deal()

func _toast(t: String, secs := 2.6) -> void:
	toast_text = t
	toast_time = secs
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

func _explain(sel: Dictionary, dst_type: int, dst: int) -> String:
	var dd := dst
	if dst_type == P.FOUNDATION:
		dd = Cards.suit_of(_sel_first_card(sel))
	if dst_type != P.COLUMN and sel.n > 1:
		return "一次只能放一張到這裡"
	var n: int = sel.n if dst_type == P.COLUMN else 1
	return Rules.validate(game.state, Rules.move(sel.type, sel.idx, dst_type, dd, n))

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
	_reject("這張牌現在沒有自動去處")

# =====================================================================
# 點擊判定
# =====================================================================
func _overlay_visible() -> bool:
	if show_help or screen != Screen.GAME:
		return false
	match game.status:
		GameSession.Status.WON:
			return clock - celebrate_t0 >= CELEBRATE_PANEL_DELAY
		GameSession.Status.FAILED:
			return true
		GameSession.Status.STUCK:
			return not overlay_dismissed
	return false

func _hit(p: Vector2):
	if show_help:
		if L.has("help_close") and L.help_close.has_point(p):
			return {"kind": "button", "id": "close_help"}
		return {"kind": "help_bg"}
	if screen == Screen.TITLE:
		for b in L.title_buttons:
			if b.rect.has_point(p):
				return {"kind": "button", "id": b.id}
		return null
	if game.status == GameSession.Status.WON and not _overlay_visible():
		return {"kind": "celebrate"}
	if _overlay_visible():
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
		if p.x < L.col_x[c] - half or p.x > L.col_x[c] + L.cw + half:
			continue
		if p.y < L.col_top - 6:
			continue
		var col: Array = game.state.columns[c]
		var ci := col.size() - 1
		for i in range(col.size() - 1, -1, -1):
			if p.y >= _col_card_rect(c, i).position.y:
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
	match hit.kind:
		"button":
			_press_button(hit.id)
			return
		"help_bg":
			return
		"celebrate":
			celebrate_t0 = clock - CELEBRATE_PANEL_DELAY
			queue_redraw()
			return
		"overlay":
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
			shake_cards = game.state.columns[hit.idx].slice(max(hit.card_i, 0)) if hit.type == P.COLUMN else []
			shake_t0 = clock
			_toast(src.error)
		elif not src.is_empty():
			_select(src)
		return
	if hit.type == selection.type and hit.idx == selection.idx:
		if is_double:
			_auto_move({"type": selection.type, "idx": selection.idx, "n": 1})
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
	var src3 := _source_from_hit(hit)
	var err := _explain(selection, hit.type, hit.idx)
	if hit.type != P.FOUNDATION and not src3.is_empty() and not src3.has("error"):
		_select(src3)
		return
	_reject(err)

func _press_button(id: String) -> void:
	match id:
		"undo": _undo()
		"restart": _restart()
		"new": _new_game()
		"home": _go_title()
		"help":
			show_help = true
			queue_redraw()
		"hint":
			_toast(Puzzles.info(game.puzzle_index).hint, 6.0)
		"close_help":
			show_help = false
			queue_redraw()
		"title_classic": _start_mode(false)
		"title_endgame": _start_mode(true)
		"title_continue": _continue()
		"title_help":
			show_help = true
			queue_redraw()
		"overlay_new": _new_game()
		"overlay_restart": _restart()
		"overlay_undo":
			_undo()
		"overlay_close":
			overlay_dismissed = true
			queue_redraw()
		"overlay_home": _go_title()
		"overlay_classic": _start_mode(false)

# =====================================================================
# 輸入
# =====================================================================
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			grab_focus()
			pressing = true
			press_pos = event.position
			press_hit = _hit(event.position)
			pressed_button = press_hit.id if press_hit != null and press_hit.kind == "button" else ""
			dragging = false
			queue_redraw()
		elif pressing:
			pressing = false
			pressed_button = ""
			if dragging:
				dragging = false
				var hit = _hit(event.position)
				if selection != null and hit != null and hit.kind == "pile" and not (hit.type == selection.type and hit.idx == selection.idx):
					var m := _try_build_move(selection, hit.type, hit.idx)
					if not m.is_empty():
						# 拖放：從放開的位置飛回定位
						_do_move(m)
					else:
						_reject(_explain(selection, hit.type, hit.idx))
				else:
					_clear_selection()
			else:
				_tap(press_hit)
			queue_redraw()
		accept_event()
	elif event is InputEventMouseMotion and pressing:
		if screen == Screen.GAME and not dragging and event.position.distance_to(press_pos) > DRAG_THRESHOLD and press_hit != null and press_hit.get("kind") == "pile":
			var src := _source_from_hit(press_hit)
			if not src.is_empty() and not src.has("error") and game.status == GameSession.Status.PLAYING:
				_finish_anims()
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
	if show_help:
		if k in [KEY_ESCAPE, KEY_SLASH, KEY_F1, KEY_QUESTION, KEY_ENTER, KEY_SPACE]:
			show_help = false
			queue_redraw()
	elif screen == Screen.TITLE:
		if k == KEY_ENTER or k == KEY_SPACE or k == KEY_KP_ENTER:
			_start_mode(false)
		elif k == KEY_P or k == KEY_M:
			_start_mode(true)
		elif k == KEY_C and _has_continue():
			_continue()
		elif k == KEY_F1 or k == KEY_SLASH or k == KEY_QUESTION:
			show_help = true
			queue_redraw()
		else:
			handled = false
	elif k >= KEY_1 and k <= KEY_8:
		_key_pile(P.COLUMN, k - KEY_1)
	elif k >= KEY_KP_1 and k <= KEY_KP_8:
		_key_pile(P.COLUMN, k - KEY_KP_1)
	elif k in [KEY_A, KEY_S, KEY_D, KEY_F]:
		_key_pile(P.CELL, [KEY_A, KEY_S, KEY_D, KEY_F].find(k))
	elif k == KEY_SPACE or k == KEY_ENTER or k == KEY_KP_ENTER:
		if game.status == GameSession.Status.WON and not _overlay_visible():
			celebrate_t0 = clock - CELEBRATE_PANEL_DELAY
		elif selection != null:
			var m := _try_build_move(selection, P.FOUNDATION, 0)
			if m.is_empty():
				_reject(_explain(selection, P.FOUNDATION, 0))
			else:
				_do_move(m)
	elif k == KEY_ESCAPE:
		if selection != null:
			_clear_selection()
		else:
			_go_title()
	elif k == KEY_Q:
		_go_title()
	elif k == KEY_Z or k == KEY_BACKSPACE:
		_undo()
	elif k == KEY_R:
		_restart()
	elif k == KEY_N:
		if game.mode == GameSession.Mode.CLASSIC:
			_new_game()
	elif k == KEY_M:
		_start_mode(game.mode == GameSession.Mode.CLASSIC)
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
		if t == P.COLUMN and selection.n > 1:
			_select({"type": t, "idx": idx, "n": 1})
		else:
			_clear_selection()
		return
	var m := _try_build_move(selection, t, idx)
	if m.is_empty():
		_reject(_explain(selection, t, idx))
	else:
		_do_move(m)

# =====================================================================
# 每幀
# =====================================================================
func _process(delta: float) -> void:
	clock += delta
	var need := screen == Screen.TITLE or show_help
	if _anims_running() or selection != null or clock - shake_t0 < 0.4:
		need = true
	if toast_time > 0.0:
		toast_time -= delta
		need = true
	if not confetti.is_empty():
		need = true
		var alive: Array = []
		for c in confetti:
			c.vel.y = min(c.vel.y + 120.0 * delta, 260.0)
			c.pos += Vector2(c.vel.x + sin(clock * 3.0 + c.sway) * 30.0, c.vel.y) * delta
			c.rot += c.vr * delta
			if c.pos.y < size.y + 30 and clock - celebrate_t0 < 7.0:
				alive.append(c)
		confetti = alive
	if game.status == GameSession.Status.WON and clock - celebrate_t0 < CELEBRATE_PANEL_DELAY + 0.6:
		need = true
	if need:
		queue_redraw()
	if shot_path != "":
		shot_frames += 1
		if shot_frames == shot_wait:
			var img := get_viewport().get_texture().get_image()
			img.save_png(shot_path)
			print("screenshot saved: ", shot_path, " ", img.get_size())
			get_tree().quit()

# =====================================================================
# 繪製
# =====================================================================
func _draw() -> void:
	if L.is_empty():
		return
	if screen == Screen.TITLE:
		_draw_title()
	else:
		_draw_game()
	if show_help:
		_draw_help()
	_publish_web_debug()

# ---------------------------------------------------------------- 標題畫面
func _draw_title() -> void:
	Art.title_background(self, size, clock)
	# 扇形展開的幾張牌（緩慢擺動）
	var fan := [Cards.make(0, 1), Cards.make(1, 13), Cards.make(2, 12), Cards.make(3, 11), Cards.make(1, 10)]
	var cw: float = max(L.fan_cw, 30.0)
	var ch := cw * 1.42
	var n := fan.size()
	for i in n:
		var a := (i - (n - 1) / 2.0) * 0.2 + sin(clock * 0.9) * 0.02
		var pivot: Vector2 = L.fan_c + Vector2(0, ch * 0.9)
		var center := pivot + Vector2(sin(a), -cos(a)) * ch * 0.95
		draw_set_transform(center + Vector2(0, sin(clock * 1.6 + i) * 2.0), a, Vector2.ONE)
		if i == n - 1:
			Art.card_back(self, Rect2(-cw / 2, -ch / 2, cw, ch))
		else:
			Art.card_face(self, Rect2(-cw / 2, -ch / 2, cw, ch), fan[i])
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	Art.logo(self, L.logo_c, L.logo_fs, clock)
	for b in L.title_buttons:
		var st := _button_style(b.id)
		var fs := 22 if L.portrait else int(clamp(b.rect.size.y * 0.32, 18, 26))
		Art.chunky_button(self, b.rect, st.color, st.label, st.icon, pressed_button == b.id, true, fs, st.get("sub", ""), st.get("dark", false))
	var foot := "工作名 · 原型 v0.2"
	Art.text(self, foot, Vector2(L.safe.position.x, L.safe.end.y - 12), 11, Color(1, 1, 1, 0.65), null, HORIZONTAL_ALIGNMENT_CENTER, L.safe.size.x)

# ---------------------------------------------------------------- 牌桌
func _draw_game() -> void:
	Art.table_background(self, size)
	if L.portrait:
		_draw_hud_portrait()
	else:
		_draw_sidebar()
	_draw_slots()
	var flying: Array = []
	_draw_columns(flying)
	_draw_flying(flying)
	_draw_drag()
	_draw_buttons()
	_draw_toast()
	_draw_celebration()
	if _overlay_visible():
		_draw_overlay()

func _status_line() -> String:
	if game.mode == GameSession.Mode.ENDGAME:
		return "剩 %d／%d 步" % [max(game.moves_remaining(), 0), game.move_limit]
	return "步數 %d" % game.moves_used()

func _draw_hud_portrait() -> void:
	var r: Rect2 = L.hud
	Art.soft_shadow(self, r, 16, 0.25, 6.0, Vector2(0, 3))
	Art.rounded(self, r, Art.PAPER, 16, 1.5, Art.PAPER_EDGE)
	var endg: bool = game.mode == GameSession.Mode.ENDGAME
	var title := "限步殘局" if endg else "經典模式"
	var sub: String = Puzzles.info(game.puzzle_index).title if endg else "牌局 #%d · 剩 %d 張" % [game.seed_value, game.state.cards_left()]
	var tx := r.position.x + 58
	Art.text(self, title, Vector2(tx, r.position.y + 24), 17, Art.NAVY, Art.font_round)
	Art.text(self, sub, Vector2(tx, r.position.y + 43), 11, Color(Art.INK, 0.7), null, HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 58 - 112)
	# 右側步數膠囊
	var st := _status_line()
	var pw: float = Art.text_width(st, 16, Art.font_round) + 26
	var pill := Rect2(r.end.x - pw - 8, r.position.y + 11, pw, 32)
	var warn := endg and game.moves_remaining() <= 1
	Art.rounded(self, pill, Art.CORAL if warn else Art.NAVY, 16)
	Art.text(self, st, Vector2(pill.position.x, pill.position.y + 22), 16, Art.GOLD if not warn else Art.PAPER, Art.font_round, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x)

func _draw_sidebar() -> void:
	var r: Rect2 = L.sidebar
	Art.soft_shadow(self, r, 22, 0.3, 10.0, Vector2(0, 5))
	Art.rounded(self, r, Art.PAPER, 22, 2, Art.PAPER_EDGE)
	var fs: int = int(clamp(r.size.x / 5.2, 26, 46))
	var font := Art.font_round
	var t := "紙灣接龍"
	var tw := Art.text_width(t, fs, font)
	Art.text_outlined(self, t, Vector2(r.position.x + (r.size.x - tw) / 2, r.position.y + fs + 14), fs, Color("fff8e8"), Art.NAVY, int(fs * 0.2), font)
	var endg: bool = game.mode == GameSession.Mode.ENDGAME
	Art.ribbon(self, Vector2(r.get_center().x, r.position.y + fs + 44), r.size.x * 0.62, 26, Art.BTN_TEAL if endg else Art.BTN_CORAL, "限步殘局" if endg else "經典模式", 14)
	var sub: String = Puzzles.info(game.puzzle_index).title if endg else "牌局 #%d" % game.seed_value
	Art.text(self, sub, Vector2(r.position.x, r.position.y + fs + 88), 13, Color(Art.INK, 0.7), null, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var warn := endg and game.moves_remaining() <= 1
	Art.text(self, _status_line(), Vector2(r.position.x, r.position.y + fs + 122), 26, Art.CORAL if warn else Art.NAVY, font, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	Art.text(self, "剩 %d 張待收" % game.state.cards_left(), Vector2(r.position.x, r.position.y + fs + 144), 12, Color(Art.INK, 0.6), null, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)
	var ky: float = max(r.end.y - 84.0, L.tips_y)
	if ky + 70.0 <= r.end.y:
		var tips := ["1–8 選欄 · A S D F 暫存格", "空白鍵收牌 · Esc 取消", "可點選、拖曳，雙擊自動收牌"]
		for i in tips.size():
			Art.text(self, tips[i], Vector2(r.position.x, ky + i * 20.0), 12, Color(Art.INK, 0.55), null, HORIZONTAL_ALIGNMENT_CENTER, r.size.x)

func _is_target(t: int, idx: int) -> bool:
	for x in legal_targets:
		if x.type == t and x.idx == idx:
			return true
	return false

func _pulse() -> float:
	return 0.55 + 0.45 * sin(clock * 6.0)

func _draw_slot(rect: Rect2, label: String, highlight: bool, suit := -1, foundation := false) -> void:
	var rad: float = L.cw * 0.13
	Art.rounded(self, rect, Color(0.02, 0.15, 0.2, 0.22) if foundation else Color(1, 1, 1, 0.08), rad)
	if highlight:
		Art.rounded(self, rect, Color(Art.MINT, 0.22 * _pulse()), rad)
		Art.dashed_rect(self, rect.grow(-2), Color(Art.MINT, 0.6 + 0.4 * _pulse()), 2.5, 6.0, clock * 18.0)
	else:
		Art.dashed_rect(self, rect.grow(-2), Color(1, 1, 1, 0.38), 1.5, 5.0)
	if suit >= 0:
		Suits.draw(self, suit, rect.get_center() - Vector2(0, rect.size.y * 0.06), rect.size.x * 0.44, Color(1, 1, 1, 0.26))
	if label != "":
		var fs := int(clamp(L.cw * 0.22, 10, 15))
		Art.text(self, label, Vector2(rect.position.x, rect.end.y - fs * 0.6), fs, Color(1, 1, 1, 0.6), null, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)

func _draw_card(card: int, pos: Vector2, selected := false, v: Dictionary = {}) -> void:
	var sc: float = v.get("scale", 1.0)
	var fx: float = v.get("flipx", 1.0)
	var face: bool = v.get("face", true)
	var cs := Vector2(L.cw, L.ch)
	var center := pos + cs / 2.0
	if selected:
		Art.rounded(self, Rect2(pos, cs).grow(4), Color(Art.GOLD, 0.35 + 0.25 * _pulse()), L.cw * 0.16)
	draw_set_transform(center, 0, Vector2(sc * fx, sc))
	var r := Rect2(-cs / 2.0, cs)
	if face:
		Art.card_face(self, r, card, selected)
	else:
		Art.card_back(self, r)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _draw_slots() -> void:
	var keys := ["A", "S", "D", "F"]
	for i in 4:
		_draw_slot(L.cells[i], "暫存" if L.portrait else "暫存 " + keys[i], _is_target(P.CELL, i))
	for s in 4:
		_draw_slot(L.founds[s], "A", _is_target(P.FOUNDATION, s), s, true)
	var flying: Array = []
	for i in 4:
		var c: int = game.state.cells[i]
		if c != Cards.NONE and not _is_dragged(P.CELL, i, 0):
			var v := _card_visual(c, L.cells[i].position)
			if v.active:
				flying.append([c, v, false])
			else:
				var sel: bool = selection != null and selection.type == P.CELL and selection.idx == i
				_draw_card(c, L.cells[i].position + Vector2(_shake_offset(c), -3.0 if sel else 0.0), sel)
	var won: bool = game.status == GameSession.Status.WON
	for s in 4:
		var r: int = game.state.foundations[s]
		if r > 1:
			_draw_card(Cards.make(s, r - 1), L.founds[s].position)
		if r > 0:
			var c2 := Cards.make(s, r)
			var v2 := _card_visual(c2, L.founds[s].position)
			if v2.active:
				flying.append([c2, v2, false])
			else:
				var hop := 0.0
				if won:
					var dt := clock - celebrate_t0 - s * 0.12
					if dt > 0.0 and dt < 1.4:
						hop = -abs(sin(dt * 9.0)) * 14.0 * (1.0 - dt / 1.4)
				_draw_card(c2, L.founds[s].position + Vector2(0, hop))
	L.slot_flying = flying

func _draw_columns(flying: Array) -> void:
	flying.append_array(L.get("slot_flying", []))
	for c in 8:
		var base := Rect2(L.col_x[c], L.col_top, L.cw, L.ch)
		var col: Array = game.state.columns[c]
		if col.is_empty():
			_draw_slot(base, str(c + 1) if not L.portrait else "", _is_target(P.COLUMN, c))
		elif _is_target(P.COLUMN, c):
			var last := _col_card_rect(c, col.size() - 1)
			Art.rounded(self, last.grow(5), Color(Art.MINT, 0.25 + 0.35 * _pulse()), L.cw * 0.18)
		if not L.portrait:
			Art.text(self, str(c + 1), Vector2(L.col_x[c], L.col_bottom + 30), 13, Color(1, 1, 1, 0.35), null, HORIZONTAL_ALIGNMENT_CENTER, L.cw)
		for i in col.size():
			if _is_dragged(P.COLUMN, c, i):
				continue
			var rr := _col_card_rect(c, i)
			var v := _card_visual(col[i], rr.position)
			if v.active:
				flying.append([col[i], v, false])
				continue
			var sel: bool = selection != null and selection.type == P.COLUMN and selection.idx == c and i >= col.size() - selection.n
			var pos := rr.position + Vector2(_shake_offset(col[i]), -4.0 if sel else 0.0)
			_draw_card(col[i], pos, sel)

func _draw_flying(flying: Array) -> void:
	# 等待中的發牌：畫成一疊牌背
	var waiting := 0
	for f in flying:
		if f[1].get("waiting", false):
			waiting += 1
	for i in min(waiting, 6):
		_draw_card(0, L.deck + Vector2(0, -i * 1.5), false, {"face": false})
	flying.sort_custom(func(a, b): return anims[a[0]].t0 < anims[b[0]].t0)
	for f in flying:
		if f[1].get("waiting", false):
			continue
		var v: Dictionary = f[1]
		# 飛行中的牌：陰影拉遠
		var cs := Vector2(L.cw, L.ch)
		Art.rounded(self, Rect2(v.pos + Vector2(4, 10), cs), Color(0.02, 0.1, 0.14, 0.18), L.cw * 0.13)
		_draw_card(f[0], v.pos, false, v)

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
	var v := {"scale": 1.06}
	if selection.type == P.CELL:
		_draw_card(game.state.cells[selection.idx], L.cells[selection.idx].position + off, true, v)
	else:
		var col: Array = game.state.columns[selection.idx]
		for i in range(col.size() - selection.n, col.size()):
			_draw_card(col[i], _col_card_rect(selection.idx, i).position + off, true, v)

func _draw_buttons() -> void:
	if L.portrait:
		Art.rounded(self, L.bottom_bar.grow_individual(0, 0, 0, 40), Color(0.03, 0.15, 0.2, 0.35), 0)
	for b in L.buttons:
		var st := _button_style(b.id)
		var disabled: bool = b.id == "undo" and not game.can_undo()
		var pressed: bool = pressed_button == b.id
		if L.portrait and b.id == "home":
			Art.chunky_button(self, b.rect, st.color, "", "home", pressed, true, 14)
			Art.icon(self, "home", b.rect.get_center() - Vector2(0, 2 if not pressed else 0), 22, Art.PAPER)
		elif L.portrait:
			Art.chunky_button(self, b.rect, st.color, st.label, st.icon, pressed, not disabled, 20, "", st.get("dark", false))
		else:
			Art.chunky_button(self, b.rect, st.color, st.label, st.icon, pressed, not disabled, 18, "鍵盤 " + st.get("key", ""), st.get("dark", false))

func _draw_toast() -> void:
	if toast_time <= 0.0 or toast_text == "":
		return
	var a: float = clamp(toast_time / 0.4, 0.0, 1.0)
	var r: Rect2 = L.toast_rect
	var fs := 15
	var w: float = min(r.size.x, Art.text_width(toast_text, fs) + 40)
	var fs2 := fs
	while fs2 > 10 and Art.text_width(toast_text, fs2) > w - 28:
		fs2 -= 1
	var box := Rect2(r.position.x + (r.size.x - w) / 2.0, r.position.y + (1.0 - a) * 8.0, w, r.size.y)
	Art.rounded(self, Rect2(box.position + Vector2(0, 3), box.size), Color(0, 0, 0, 0.2 * a), r.size.y / 2)
	Art.rounded(self, box, Color(Art.NAVY, 0.95 * a), r.size.y / 2, 2, Color(Art.GOLD, 0.6 * a))
	Art.text(self, toast_text, Vector2(box.position.x, box.position.y + box.size.y / 2 + fs2 * 0.36), fs2, Color(TEXT_LIGHT, a), null, HORIZONTAL_ALIGNMENT_CENTER, box.size.x)

func _draw_celebration() -> void:
	if game.status != GameSession.Status.WON:
		return
	var dt := clock - celebrate_t0
	for c in confetti:
		draw_set_transform(c.pos, c.rot, Vector2(1.0, abs(cos(c.rot * 1.7)) + 0.2))
		draw_rect(Rect2(-c.w / 2, -c.h / 2, c.w, c.h), c.color)
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	if dt < CELEBRATE_PANEL_DELAY + 0.3:
		var p: float = clamp(dt / 0.45, 0.0, 1.0)
		var s := 1.0 + 0.25 * sin(PI * p) if p < 1.0 else 1.0
		s *= _ease_out(p)
		var fade: float = clamp((CELEBRATE_PANEL_DELAY + 0.3 - dt) / 0.3, 0.0, 1.0)
		var c := Vector2(size.x / 2, size.y * 0.42)
		draw_set_transform(c, sin(clock * 3.0) * 0.03, Vector2(s, s))
		var fs := int(min(size.x * 0.16, 90))
		var t := "收完了！" if game.mode == GameSession.Mode.ENDGAME else "通關！"
		Art.glow(self, Vector2.ZERO, fs * 2.2, Color(1, 0.9, 0.5, 0.55 * fade), 18)
		var tw := Art.text_width(t, fs, Art.font_round)
		Art.text_outlined(self, t, Vector2(-tw / 2, fs * 0.35), fs, Color(Art.GOLD, fade), Color(Art.NAVY, fade), int(fs * 0.2), Art.font_round)
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _draw_overlay() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.1, 0.14, 0.45))
	var w: float = min(size.x - 36.0, 380.0)
	var r := Rect2((size.x - w) / 2.0, (size.y - 236.0) / 2.0, w, 236.0)
	Art.paper_panel(self, r)
	var title := ""
	var body := ""
	var btns: Array = []
	var ribbon_color := Art.BTN_GOLD
	var endg: bool = game.mode == GameSession.Mode.ENDGAME
	match game.status:
		GameSession.Status.WON:
			title = "成功收完！" if endg else "通關！"
			body = ("用了 %d 步，在 %d 步限制內完成。" % [game.moves_used(), game.move_limit]) if endg else ("共 %d 步完成這一局，漂亮！" % game.moves_used())
			btns = [["overlay_restart", "再玩一次"], ["overlay_classic" if endg else "overlay_new", "經典新局" if endg else "發新牌局"], ["overlay_home", "首頁"]]
		GameSession.Status.FAILED:
			title = "步數用完了"
			ribbon_color = Art.BTN_CORAL
			body = "還剩 %d 張沒收。退一步換個走法，或從頭再試。" % game.state.cards_left()
			btns = [["overlay_undo", "復原一步"], ["overlay_restart", "重試本題"], ["overlay_home", "首頁"]]
		GameSession.Status.STUCK:
			title = "無步可走"
			ribbon_color = Art.BTN_NAVY
			body = "暫存格和欄位都卡住了，復原幾步再試試看。"
			btns = [["overlay_undo", "復原一步"], ["overlay_restart", "重開"], ["overlay_close", "看看盤面"]]
	Art.ribbon(self, Vector2(r.get_center().x, r.position.y + 4), min(w * 0.7, 240.0), 46, ribbon_color, title, 22)
	_draw_wrapped(body, Rect2(r.position.x + 28, r.position.y + 54, r.size.x - 56, 90), 17, Art.INK)
	L.overlay_buttons = []
	var bw := (r.size.x - 36 - (btns.size() - 1) * 10.0) / btns.size()
	var colors := [Art.BTN_CORAL, Art.BTN_TEAL, Art.BTN_SAND]
	for i in btns.size():
		var br := Rect2(r.position.x + 18 + i * (bw + 10), r.end.y - 84, bw, 60)
		L.overlay_buttons.append({"id": btns[i][0], "rect": br})
		Art.chunky_button(self, br, colors[i], btns[i][1], "", pressed_button == btns[i][0], true, 17, "", i == 2)

const NO_LINE_START := "，。、：；！？」』）》"

func _draw_wrapped(t: String, r: Rect2, fs: int, color: Color, measure_only := false) -> float:
	var f: Font = Art.font_regular
	var lines: PackedStringArray = []
	for para in t.split("\n"):
		var line := ""
		for ch in para:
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

const HELP_TEXT := "目標：把四種花色各自從 A 依序收到 K，放進右上（電腦版為右側）的收牌區。\n\n接牌：欄上只能接「顏色相反、小一點」的牌，例如黑 8 下面接紅 7。空欄可以放任何牌。\n\n暫存格：4 格，每格暫放 1 張。\n\n一次搬一串：可搬張數 =（空暫存格 + 1）× 2 的「空欄數」次方；目的地若是空欄，那一欄不算。\n\n限步殘局：從快收完的牌局開始，在限定步數內收完；步數用完就失敗，可復原或重試。\n\n手機：點要拿的牌（點中間的牌會連同下面整串一起拿），再點目的地。綠色虛線框＝可以放。同一張牌連點兩下會自動收牌。\n\n電腦：滑鼠點選或拖曳；鍵盤 1–8 選欄、A S D F 暫存格、空白鍵收牌、Z 復原、R 重開、N 新局、Q 回首頁、Esc 取消。\n\n《紙灣接龍》是工作名；牌面、圖案與介面皆為本作原創。使用 Godot Engine（MIT）、Noto Sans TC 與 jf open 粉圓字型子集（SIL OFL 1.1），授權全文見 THIRD_PARTY_NOTICES.txt。"

func _draw_help() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.1, 0.14, 0.5))
	var w: float = min(size.x - 24.0, 580.0)
	var hgt: float = min(size.y - 70.0, 720.0)
	var r := Rect2((size.x - w) / 2.0, (size.y - hgt) / 2.0 + 14.0, w, hgt)
	Art.paper_panel(self, r)
	Art.ribbon(self, Vector2(r.get_center().x, r.position.y + 4), min(w * 0.6, 220.0), 44, Art.BTN_TEAL, "玩法說明", 21)
	var area := Rect2(r.position.x + 24, r.position.y + 42, r.size.x - 48, r.size.y - 124)
	var fs := 17
	while fs > 11 and _draw_wrapped(HELP_TEXT, area, fs, Art.INK, true) > area.end.y:
		fs -= 1
	_draw_wrapped(HELP_TEXT, area, fs, Art.INK)
	var br := Rect2(r.position.x + 24, r.end.y - 76, r.size.x - 48, 58)
	L.help_close = br
	Art.chunky_button(self, br, Art.BTN_CORAL, "知道了", "", pressed_button == "close_help", true, 20)

# ---------------------------------------------------------------- 網頁自動測試用資料
## 網頁版：把畫面摘要與排版座標放到 window.__paperCove，供自動化試玩測試讀取（不影響遊戲）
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
		"screen": "title" if screen == Screen.TITLE else "game",
		"help": show_help,
		"portrait": L.portrait,
		"mode": "endgame" if game.mode == GameSession.Mode.ENDGAME else "classic",
		"seed": game.seed_value,
		"status": ["playing", "won", "failed", "stuck"][game.status],
		"moves": game.moves_used(),
		"cardsLeft": game.state.cards_left(),
		"selection": selection,
		"toast": toast_text if toast_time > 0 else "",
		"animating": _anims_running(),
		"cells": L.cells.map(r2a),
		"founds": L.founds.map(r2a),
		"columns": cols,
		"buttons": L.buttons.map(func(b): return {"id": b.id, "rect": r2a.call(b.rect)}) if screen == Screen.GAME else [],
		"titleButtons": L.title_buttons.map(func(b): return {"id": b.id, "rect": r2a.call(b.rect)}) if screen == Screen.TITLE else [],
		"overlayButtons": L.get("overlay_buttons", []).map(func(b): return {"id": b.id, "rect": r2a.call(b.rect)}) if _overlay_visible() else [],
		"helpClose": r2a.call(L.help_close) if show_help and L.has("help_close") else [],
	}
	JavaScriptBridge.eval("window.__paperCove = " + JSON.stringify(d) + ";", true)
