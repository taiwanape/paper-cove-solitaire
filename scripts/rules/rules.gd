## 紙灣接龍：新接龍（FreeCell）規則。純函式、不改動傳入的盤面。
extends RefCounted

const Cards := preload("res://scripts/rules/cards.gd")
const BoardState := preload("res://scripts/rules/board_state.gd")

enum Pile { COLUMN = 0, CELL = 1, FOUNDATION = 2 }

## 一步移動：{src_type, src, dst_type, dst, n}
static func move(src_type: int, src: int, dst_type: int, dst: int, n: int = 1) -> Dictionary:
	return {"src_type": src_type, "src": src, "dst_type": dst_type, "dst": dst, "n": n}

## 欄頂端連續「紅黑交錯、由大到小」的牌串長度
static func run_length(col: Array) -> int:
	if col.is_empty():
		return 0
	var n := 1
	var i := col.size() - 1
	while i > 0 and Cards.can_stack(col[i - 1], col[i]):
		n += 1
		i -= 1
	return n

## 一次可搬的最大張數：(空暫存格 + 1) × 2^(空欄數)，目的地若是空欄則該欄不算
static func capacity(state, to_empty_column: bool) -> int:
	var empty_cols: int = state.empty_column_count()
	if to_empty_column:
		empty_cols -= 1
	empty_cols = max(empty_cols, 0)
	return (state.empty_cell_count() + 1) * (1 << empty_cols)

## 驗證；合法回傳 ""，否則回傳繁中原因
static func validate(state, m: Dictionary) -> String:
	var st: int = m.src_type
	var src: int = m.src
	var dt: int = m.dst_type
	var dst: int = m.dst
	var n: int = m.n
	if n < 1:
		return "張數不正確"
	if st == Pile.FOUNDATION:
		return "收牌區的牌不能再拿回來"
	# 取出要搬的牌
	var moving: Array = []
	if st == Pile.COLUMN:
		if src < 0 or src >= BoardState.COLUMN_COUNT:
			return "來源欄不存在"
		var col: Array = state.columns[src]
		if col.is_empty():
			return "這一欄是空的"
		if n > col.size():
			return "這一欄沒有那麼多張牌"
		if n > run_length(col):
			return "只能搬紅黑交錯、由大到小相連的牌串"
		moving = col.slice(col.size() - n)
	elif st == Pile.CELL:
		if src < 0 or src >= BoardState.CELL_COUNT:
			return "暫存格不存在"
		if state.cells[src] == Cards.NONE:
			return "這個暫存格是空的"
		if n != 1:
			return "暫存格一次只有一張牌"
		moving = [state.cells[src]]
	else:
		return "來源不正確"
	if st == dt and src == dst:
		return "來源和目的地相同"
	var first: int = moving[0]
	match dt:
		Pile.FOUNDATION:
			if n != 1:
				return "收牌區一次只能放一張"
			var suit := Cards.suit_of(first)
			if dst != suit and dst >= 0:
				# dst 指定位置時，每格固定一個花色
				return "這格只收%s" % Cards.SUIT_NAMES_ZH[dst]
			if Cards.rank_of(first) != state.foundations[suit] + 1:
				if state.foundations[suit] == 0:
					return "%s要先從 A 開始收" % Cards.SUIT_NAMES_ZH[suit]
				return "%s下一張要收 %s" % [Cards.SUIT_NAMES_ZH[suit], Cards.RANK_LABELS[state.foundations[suit]]]
			return ""
		Pile.CELL:
			if dst < 0 or dst >= BoardState.CELL_COUNT:
				return "暫存格不存在"
			if n != 1:
				return "暫存格一次只能放一張"
			if state.cells[dst] != Cards.NONE:
				return "這個暫存格已經有牌"
			return ""
		Pile.COLUMN:
			if dst < 0 or dst >= BoardState.COLUMN_COUNT:
				return "目的欄不存在"
			var dcol: Array = state.columns[dst]
			if dcol.is_empty():
				var cap := capacity(state, true)
				if n > cap:
					return "目前最多只能搬 %d 張到空欄（空暫存格與空欄不夠）" % cap
				return ""
			var top: int = dcol[dcol.size() - 1]
			if not Cards.can_stack(top, first):
				return "要接在顏色相反、大一點的牌下面"
			var cap2 := capacity(state, false)
			if n > cap2:
				return "目前最多只能搬 %d 張（空暫存格與空欄不夠）" % cap2
			return ""
	return "目的地不正確"

static func is_legal(state, m: Dictionary) -> bool:
	return validate(state, m) == ""

## 套用一步（假設已驗證）；回傳新盤面
static func apply(state, m: Dictionary):
	var s = state.clone()
	var moving: Array = []
	if m.src_type == Pile.COLUMN:
		var col: Array = s.columns[m.src]
		moving = col.slice(col.size() - m.n)
		s.columns[m.src] = col.slice(0, col.size() - m.n)
	else:
		moving = [s.cells[m.src]]
		s.cells[m.src] = Cards.NONE
	match m.dst_type:
		Pile.FOUNDATION:
			s.foundations[Cards.suit_of(moving[0])] += 1
		Pile.CELL:
			s.cells[m.dst] = moving[0]
		Pile.COLUMN:
			s.columns[m.dst].append_array(moving)
	return s

## 從 src 欄搬到 dst 欄時，自動找出合法張數（非空目的欄只會有一種；空欄取可搬的最大值，且不超過 max_n）
static func find_column_count(state, src: int, dst: int, max_n: int = 99) -> int:
	var col: Array = state.columns[src]
	var run: int = min(run_length(col), max_n)
	if state.columns[dst].is_empty():
		var n: int = min(run, capacity(state, true))
		return n if n >= 1 else 0
	for n in range(run, 0, -1):
		if is_legal(state, move(Pile.COLUMN, src, Pile.COLUMN, dst, n)):
			return n
	return 0

## 所有合法移動。dedupe=true 時同類空格只列一個（求解器用）
static func legal_moves(state, dedupe: bool = true) -> Array:
	var out: Array = []
	var first_empty_cell := -1
	for i in BoardState.CELL_COUNT:
		if state.cells[i] == Cards.NONE:
			first_empty_cell = i
			break
	# 來源：暫存格
	for ci in BoardState.CELL_COUNT:
		var card: int = state.cells[ci]
		if card == Cards.NONE:
			continue
		var fm := move(Pile.CELL, ci, Pile.FOUNDATION, Cards.suit_of(card))
		if is_legal(state, fm):
			out.append(fm)
		var used_empty := false
		for d in BoardState.COLUMN_COUNT:
			if state.columns[d].is_empty():
				if dedupe and used_empty:
					continue
				used_empty = true
			var mm := move(Pile.CELL, ci, Pile.COLUMN, d)
			if is_legal(state, mm):
				out.append(mm)
	# 來源：欄
	for s in BoardState.COLUMN_COUNT:
		var col: Array = state.columns[s]
		if col.is_empty():
			continue
		var top: int = col[col.size() - 1]
		var fm2 := move(Pile.COLUMN, s, Pile.FOUNDATION, Cards.suit_of(top))
		if is_legal(state, fm2):
			out.append(fm2)
		if dedupe:
			if first_empty_cell >= 0:
				out.append(move(Pile.COLUMN, s, Pile.CELL, first_empty_cell))
		else:
			for ci2 in BoardState.CELL_COUNT:
				if state.cells[ci2] == Cards.NONE:
					out.append(move(Pile.COLUMN, s, Pile.CELL, ci2))
		var run := run_length(col)
		var used_empty2 := false
		for d in BoardState.COLUMN_COUNT:
			if d == s:
				continue
			if state.columns[d].is_empty():
				if dedupe and used_empty2:
					continue
				used_empty2 = true
				# 整欄搬到另一個空欄沒有意義，但仍屬合法；dedupe 時略過
				for n in range(1, run + 1):
					if dedupe and n == col.size():
						continue
					var em := move(Pile.COLUMN, s, Pile.COLUMN, d, n)
					if is_legal(state, em):
						out.append(em)
			else:
				var n2 := find_column_count(state, s, d)
				if n2 > 0:
					out.append(move(Pile.COLUMN, s, Pile.COLUMN, d, n2))
	return out

static func has_any_move(state) -> bool:
	return not legal_moves(state, false).is_empty()
