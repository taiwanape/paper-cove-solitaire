## 紙灣接龍：牌的編碼與小工具（純規則，無介面依賴）
## 牌以整數 0..51 表示：suit * 13 + (rank - 1)
## 花色順序：0 黑桃♠、1 紅心♥、2 梅花♣、3 方塊♦（奇數為紅色）
extends RefCounted

const SUIT_COUNT := 4
const RANK_COUNT := 13
const DECK_SIZE := 52
const NONE := -1

const SUIT_LETTERS := ["S", "H", "C", "D"]
const RANK_LETTERS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "T", "J", "Q", "K"]
const SUIT_NAMES_ZH := ["黑桃", "紅心", "梅花", "方塊"]
const RANK_LABELS := ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]

static func make(suit: int, rank: int) -> int:
	return suit * RANK_COUNT + (rank - 1)

static func suit_of(card: int) -> int:
	return card / RANK_COUNT

static func rank_of(card: int) -> int:
	return card % RANK_COUNT + 1

static func is_red(card: int) -> bool:
	return suit_of(card) % 2 == 1

## 可否把 moving 接在 target 下面：小一點且顏色相反
static func can_stack(target: int, moving: int) -> bool:
	return rank_of(moving) == rank_of(target) - 1 and is_red(moving) != is_red(target)

## "QS" / "TH" / "10H" → 牌編號；無法解析回傳 NONE
static func parse(code: String) -> int:
	var s := code.strip_edges().to_upper()
	if s.length() < 2:
		return NONE
	var suit_ch := s.substr(s.length() - 1, 1)
	var rank_str := s.substr(0, s.length() - 1)
	if rank_str == "10":
		rank_str = "T"
	var suit := SUIT_LETTERS.find(suit_ch)
	var rank := RANK_LETTERS.find(rank_str) + 1
	if suit < 0 or rank <= 0:
		return NONE
	return make(suit, rank)

static func code_of(card: int) -> String:
	if card == NONE:
		return "--"
	return RANK_LETTERS[rank_of(card) - 1] + SUIT_LETTERS[suit_of(card)]

static func label_zh(card: int) -> String:
	return SUIT_NAMES_ZH[suit_of(card)] + RANK_LABELS[rank_of(card) - 1]
