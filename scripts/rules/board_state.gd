## 紙灣接龍：盤面狀態（8 欄、4 暫存格、4 收牌區）
extends RefCounted

const Cards := preload("res://scripts/rules/cards.gd")
const COLUMN_COUNT := 8
const CELL_COUNT := 4

## columns[i] 是 Array[int]，索引 0 為最底層，最後一張為最上面（可操作的那張）
var columns: Array = []
## cells[i] 為牌編號或 Cards.NONE
var cells: Array = []
## foundations[suit] 為該花色已收到的點數（0 = 空，13 = 收完）
var foundations: Array = []

func _init() -> void:
	for i in COLUMN_COUNT:
		columns.append([])
	for i in CELL_COUNT:
		cells.append(Cards.NONE)
	for i in Cards.SUIT_COUNT:
		foundations.append(0)

func clone():
	var s = get_script().new()
	for i in COLUMN_COUNT:
		s.columns[i] = columns[i].duplicate()
	s.cells = cells.duplicate()
	s.foundations = foundations.duplicate()
	return s

func empty_cell_count() -> int:
	var n := 0
	for c in cells:
		if c == Cards.NONE:
			n += 1
	return n

func empty_column_count() -> int:
	var n := 0
	for col in columns:
		if col.is_empty():
			n += 1
	return n

func cards_left() -> int:
	var n := 0
	for f in foundations:
		n += 13 - f
	return n

func is_won() -> bool:
	for f in foundations:
		if f != 13:
			return false
	return true

## 盤面所有牌（含已收）合計應為 52 張且不重複
func all_cards() -> Array:
	var out: Array = []
	for col in columns:
		out.append_array(col)
	for c in cells:
		if c != Cards.NONE:
			out.append(c)
	for suit in Cards.SUIT_COUNT:
		for r in range(1, foundations[suit] + 1):
			out.append(Cards.make(suit, r))
	return out

## 精確鍵（欄位順序有意義）
func key() -> String:
	var parts: PackedStringArray = []
	for col in columns:
		parts.append(_col_str(col))
	return "|".join(parts) + "#" + _col_str(cells) + "#" + _col_str(foundations)

## 正規化鍵：欄位與暫存格位置互換視為同一局面（求解器用）
func canonical_key() -> String:
	var cols: Array = []
	for col in columns:
		cols.append(_col_str(col))
	cols.sort()
	var cs: Array = cells.duplicate()
	cs.sort()
	return "|".join(PackedStringArray(cols)) + "#" + _col_str(cs) + "#" + _col_str(foundations)

static func _col_str(a: Array) -> String:
	var p: PackedStringArray = []
	for v in a:
		p.append(str(v))
	return ",".join(p)

## 以易讀牌碼建立盤面。columns_codes: Array[Array[String]]（由底到頂）
static func from_codes(columns_codes: Array, cell_codes: Array, foundation_ranks: Array):
	var s = load("res://scripts/rules/board_state.gd").new()
	for i in columns_codes.size():
		var col: Array = []
		for code in columns_codes[i]:
			col.append(Cards.parse(code))
		s.columns[i] = col
	for i in cell_codes.size():
		s.cells[i] = Cards.parse(cell_codes[i]) if cell_codes[i] != "" else Cards.NONE
	for i in foundation_ranks.size():
		s.foundations[i] = foundation_ranks[i]
	return s
