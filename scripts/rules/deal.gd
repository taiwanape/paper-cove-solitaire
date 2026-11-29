## 紙灣接龍：可重現的發牌。使用自製 xorshift32 亂數＋Fisher–Yates 洗牌，
## 與任何既有遊戲的牌局編號無關（同一個種子在本作永遠得到同一局）。
extends RefCounted

const BoardState := preload("res://scripts/rules/board_state.gd")
const Cards := preload("res://scripts/rules/cards.gd")
const MASK32 := 0xFFFFFFFF

var _x: int = 1

func _init(seed_value: int = 1) -> void:
	_x = (seed_value ^ 0x9E3779B9) & MASK32
	if _x == 0:
		_x = 0x6D2B79F5
	for i in 8:
		next_u32()

func next_u32() -> int:
	var x := _x
	x ^= (x << 13) & MASK32
	x ^= x >> 17
	x ^= (x << 5) & MASK32
	_x = x & MASK32
	return _x

## 0..n-1（拒絕取樣避免偏差）
func next_below(n: int) -> int:
	var limit := (MASK32 + 1) - ((MASK32 + 1) % n)
	while true:
		var v := next_u32()
		if v < limit:
			return v % n
	return 0

static func shuffled_deck(seed_value: int) -> Array:
	var rng = load("res://scripts/rules/deal.gd").new(seed_value)
	var deck: Array = []
	for c in Cards.DECK_SIZE:
		deck.append(c)
	for i in range(deck.size() - 1, 0, -1):
		var j: int = rng.next_below(i + 1)
		var t = deck[i]
		deck[i] = deck[j]
		deck[j] = t
	return deck

## 依序輪流發到 8 欄：前 4 欄 7 張、後 4 欄 6 張
static func deal(seed_value: int):
	var deck := shuffled_deck(seed_value)
	var s = BoardState.new()
	for i in deck.size():
		s.columns[i % BoardState.COLUMN_COUNT].append(deck[i])
	return s

## 每日同局用：yyyymmdd → 種子（提案功能，首版僅提供函式）
static func seed_for_date(year: int, month: int, day: int) -> int:
	return year * 10000 + month * 100 + day
