## 紙灣接龍：無頭測試（不依賴第三方套件）
## 執行：godot --headless --path . -s res://tests/run_tests.gd
extends SceneTree

const Cards := preload("res://scripts/rules/cards.gd")
const BoardState := preload("res://scripts/rules/board_state.gd")
const Rules := preload("res://scripts/rules/rules.gd")
const Deal := preload("res://scripts/rules/deal.gd")
const Solver := preload("res://scripts/rules/solver.gd")
const Puzzles := preload("res://scripts/rules/puzzles.gd")
const GameSession := preload("res://scripts/rules/game_session.gd")
const P := Rules.Pile

var passed := 0
var failed := 0
var _current := ""

func _initialize() -> void:
	var tests := [
		"test_card_encoding",
		"test_deal_52_unique_and_layout",
		"test_deal_is_deterministic",
		"test_legal_column_to_column",
		"test_illegal_same_color_and_wrong_rank",
		"test_cell_moves",
		"test_foundation_order",
		"test_foundation_cannot_take_back",
		"test_supermove_capacity_formula",
		"test_supermove_limit_enforced",
		"test_supermove_to_empty_column_not_counted",
		"test_non_sequence_cannot_move_as_group",
		"test_undo_and_restart",
		"test_classic_win_detection",
		"test_stuck_detection",
		"test_endgame_01_minimum_is_4",
		"test_endgame_01_bruteforce_no_3_move_solution",
		"test_endgame_success_within_limit",
		"test_endgame_failure_when_limit_used",
		"test_endgame_undo_and_retry",
		"test_endgame_does_not_change_classic",
		"test_random_play_preserves_52_cards",
		"test_save_and_restore",
	]
	for t in tests:
		_current = t
		var before := failed
		call(t)
		if failed == before:
			print("  ✓ ", t)
		else:
			print("  ✗ ", t)
	print("")
	print("結果：%d 個檢查通過，%d 個失敗（共 %d 個測試函式）" % [passed, failed, tests.size()])
	quit(0 if failed == 0 else 1)

func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("    失敗 [", _current, "] ", msg)

func eq(a, b, msg: String) -> void:
	check(a == b, "%s（預期 %s，實際 %s）" % [msg, str(b), str(a)])

func board(cols: Array, cells: Array = ["", "", "", ""], found: Array = [0, 0, 0, 0]):
	var c := cols.duplicate()
	while c.size() < 8:
		c.append([])
	return BoardState.from_codes(c, cells, found)

# ---------------------------------------------------------------- 牌與發牌
func test_card_encoding() -> void:
	eq(Cards.code_of(Cards.parse("QS")), "QS", "QS 來回轉換")
	eq(Cards.parse("10H"), Cards.parse("TH"), "10H 與 TH 相同")
	check(Cards.is_red(Cards.parse("5D")), "方塊是紅色")
	check(not Cards.is_red(Cards.parse("5C")), "梅花是黑色")
	check(Cards.can_stack(Cards.parse("8S"), Cards.parse("7H")), "紅 7 可接黑 8")
	check(not Cards.can_stack(Cards.parse("8S"), Cards.parse("7C")), "黑 7 不可接黑 8")
	check(not Cards.can_stack(Cards.parse("8S"), Cards.parse("6H")), "紅 6 不可接黑 8")

func test_deal_52_unique_and_layout() -> void:
	for seed_value in [1, 2, 12345, 20261129, 987654321]:
		var s = Deal.deal(seed_value)
		var all: Array = s.all_cards()
		eq(all.size(), 52, "種子 %d 共 52 張" % seed_value)
		var uniq := {}
		for c in all:
			uniq[c] = true
			check(c >= 0 and c < 52, "牌編號範圍")
		eq(uniq.size(), 52, "種子 %d 52 張不重複" % seed_value)
		var sizes: Array = []
		for col in s.columns:
			sizes.append(col.size())
		eq(sizes, [7, 7, 7, 7, 6, 6, 6, 6], "8 欄 7/7/7/7/6/6/6/6 張")
		eq(s.empty_cell_count(), 4, "暫存格全空")
		eq(s.foundations, [0, 0, 0, 0], "收牌區全空")

func test_deal_is_deterministic() -> void:
	eq(Deal.deal(42).key(), Deal.deal(42).key(), "同種子同牌局")
	check(Deal.deal(42).key() != Deal.deal(43).key(), "不同種子不同牌局")

# ---------------------------------------------------------------- 合法／非法
func test_legal_column_to_column() -> void:
	var s = board([["9H", "8S"], ["2C", "9C"], ["5D"], ["TD"]])
	var m := Rules.move(P.COLUMN, 0, P.COLUMN, 3, 2)  # 9♥8♠ → 10♦? 9H 與 TD 同為紅色 → 非法
	check(not Rules.is_legal(s, m), "紅 9 不能接紅 10")
	var m2 := Rules.move(P.COLUMN, 1, P.COLUMN, 3, 1)  # 9♣ → 10♦ 合法
	eq(Rules.validate(s, m2), "", "黑 9 接紅 10")
	var ns = Rules.apply(s, m2)
	eq(ns.columns[3].size(), 2, "目的欄多一張")
	eq(ns.columns[1].size(), 1, "來源欄少一張")
	eq(s.columns[3].size(), 1, "原盤面不被修改")

func test_illegal_same_color_and_wrong_rank() -> void:
	var s = board([["5H"], ["6D"], ["7C"], ["6S"]])
	check(not Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.COLUMN, 1)), "同色不可接")
	check(not Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.COLUMN, 2)), "差兩點不可接")
	check(Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.COLUMN, 3)), "紅 5 接黑 6")
	check(not Rules.is_legal(s, Rules.move(P.COLUMN, 4, P.COLUMN, 3)), "空欄不能當來源")
	check(not Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.COLUMN, 0)), "來源與目的地相同")

func test_cell_moves() -> void:
	var s = board([["KS", "4H"], ["5C"]], ["3D", "", "", ""])
	check(Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.CELL, 1)), "欄頂可放空暫存格")
	check(not Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.CELL, 0)), "已有牌的暫存格不能放")
	check(not Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.CELL, 1, 2)), "暫存格一次一張")
	check(Rules.is_legal(s, Rules.move(P.CELL, 0, P.COLUMN, 2)), "暫存格可放空欄")
	check(not Rules.is_legal(s, Rules.move(P.CELL, 0, P.COLUMN, 1)), "紅 3 不能接黑 5")
	check(not Rules.is_legal(s, Rules.move(P.CELL, 1, P.COLUMN, 2)), "空暫存格不能當來源")

func test_foundation_order() -> void:
	var s = board([["2S", "AS"], ["3S"]])
	check(not Rules.is_legal(s, Rules.move(P.COLUMN, 1, P.FOUNDATION, 0)), "3 不能先收")
	var s1 = Rules.apply(s, Rules.move(P.COLUMN, 0, P.FOUNDATION, 0))
	eq(s1.foundations[0], 1, "收 A")
	check(Rules.is_legal(s1, Rules.move(P.COLUMN, 0, P.FOUNDATION, 0)), "再收 2")
	check(not Rules.is_legal(s1, Rules.move(P.COLUMN, 0, P.FOUNDATION, 1)), "黑桃不能收到紅心格")
	check(not Rules.is_legal(s1, Rules.move(P.COLUMN, 1, P.FOUNDATION, 0)), "跳過 2 不能收 3")

func test_foundation_cannot_take_back() -> void:
	var s = board([["5D"]], ["", "", "", ""], [1, 0, 0, 0])
	check(not Rules.is_legal(s, Rules.move(P.FOUNDATION, 0, P.CELL, 0)), "收牌區不能拿回")

# ---------------------------------------------------------------- 成串搬牌容量
func test_supermove_capacity_formula() -> void:
	var s = board([["KS"], ["KH"], ["KC"], ["KD"], ["QS"], ["QH"], ["QC"], ["QD"]])
	eq(Rules.capacity(s, false), 5, "4 空格 0 空欄 = 5")
	s = board([["KS"], ["KH"], ["KC"], ["KD"], ["QS"], ["QH"], [], []], ["2C", "2D", "", ""])
	eq(Rules.capacity(s, false), 12, "2 空格 2 空欄 = 3×4 = 12")
	eq(Rules.capacity(s, true), 6, "目的地是空欄時只算 1 個空欄 = 3×2 = 6")
	s = board([["KS"], ["KH"], ["KC"], ["KD"], ["QS"], ["QH"], ["QC"], ["QD"]], ["2C", "2D", "2S", "2H"])
	eq(Rules.capacity(s, false), 1, "沒有空位只能搬 1 張")

func test_supermove_limit_enforced() -> void:
	# 欄 0 有 5 張紅黑相連牌串：9♠ 8♥ 7♣ 6♦ 5♠；欄 1 頂端 10♥
	var cols := [["9S", "8H", "7C", "6D", "5S"], ["TH"], ["KS"], ["KH"], ["KC"], ["KD"], ["QS"], ["QH"]]
	var s = board(cols, ["", "", "", ""])
	eq(Rules.run_length(s.columns[0]), 5, "牌串長度 5")
	eq(Rules.capacity(s, false), 5, "4 空格可搬 5")
	check(Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.COLUMN, 1, 5)), "可搬 5 張")
	s = board(cols, ["2C", "", "", ""])
	eq(Rules.capacity(s, false), 4, "3 空格可搬 4")
	check(not Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.COLUMN, 1, 5)), "3 空格時不能搬 5 張")
	check(Rules.validate(s, Rules.move(P.COLUMN, 0, P.COLUMN, 1, 5)).contains("最多只能搬 4 張"), "錯誤訊息說明容量")
	eq(Rules.find_column_count(s, 0, 1), 0, "自動找張數：沒有合法張數")

func test_supermove_to_empty_column_not_counted() -> void:
	# 1 空欄 + 1 空格：搬到非空欄可 2×2=4 張，搬到空欄只能 2 張
	var s = board([["9S", "8H", "7C", "6D"], ["TH"], ["KS"], ["KH"], ["KC"], ["KD"], ["QS"], []], ["2C", "2D", "2S", ""])
	check(Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.COLUMN, 1, 4)), "搬 4 張到 10♥ 合法")
	check(Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.COLUMN, 7, 2)), "搬 2 張到空欄合法")
	check(not Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.COLUMN, 7, 3)), "搬 3 張到空欄超過容量")
	eq(Rules.find_column_count(s, 0, 7), 2, "點空欄時自動取最大可搬 2 張")

func test_non_sequence_cannot_move_as_group() -> void:
	var s = board([["9S", "8S"], ["TH"]])
	eq(Rules.run_length(s.columns[0]), 1, "同色不算牌串")
	check(not Rules.is_legal(s, Rules.move(P.COLUMN, 0, P.COLUMN, 1, 2)), "非牌串不可整組搬")

# ---------------------------------------------------------------- 復原、通關、卡死
func test_undo_and_restart() -> void:
	var g = GameSession.new()
	g.start_classic(7)
	var k0: String = g.state.key()
	var moves: Array = Rules.legal_moves(g.state, true)
	check(moves.size() > 0, "開局有合法步")
	var r: Dictionary = g.try_move(moves[0])
	check(r.ok, "合法步成功")
	eq(g.moves_used(), 1, "步數 1")
	check(g.state.key() != k0, "盤面改變")
	var r2: Dictionary = g.try_move(Rules.move(P.FOUNDATION, 0, P.CELL, 0))
	check(not r2.ok and r2.error != "", "非法步被拒並附原因")
	eq(g.moves_used(), 1, "非法步不算步數")
	check(g.undo(), "可復原")
	eq(g.state.key(), k0, "復原回開局")
	eq(g.moves_used(), 0, "步數歸 0")
	check(not g.undo(), "沒有可復原的步")
	g.try_move(moves[0])
	g.restart()
	eq(g.state.key(), k0, "重開回同一局")
	eq(g.moves_used(), 0, "重開步數歸 0")

func test_classic_win_detection() -> void:
	var g = GameSession.new()
	g.start_classic(1)
	g.initial_state = board([["KD"]], ["", "", "", ""], [13, 13, 13, 12])
	g.restart()
	eq(g.status, GameSession.Status.PLAYING, "尚未通關")
	var r: Dictionary = g.try_move(Rules.move(P.COLUMN, 0, P.FOUNDATION, 3))
	check(r.ok, "收最後一張")
	eq(g.status, GameSession.Status.WON, "判定通關")
	check(not g.try_move(Rules.move(P.COLUMN, 0, P.FOUNDATION, 3)).ok, "通關後不能再移動")

func test_stuck_detection() -> void:
	# 暫存格全滿、沒有空欄、欄頂互相接不上、也收不了
	var g = GameSession.new()
	g.start_classic(1)
	g.initial_state = board([["AS", "KH"], ["AH", "KD"], ["AC", "QH"], ["AD", "QD"], ["2S", "9H"], ["2H", "9D"], ["2C", "7H"], ["2D", "7D"]], ["5S", "5C", "5H", "5D"])
	g.restart()
	eq(Rules.legal_moves(g.state, false).size(), 0, "沒有任何合法步")
	eq(g.status, GameSession.Status.STUCK, "判定無步可走")
	g.initial_state = Deal.deal(99)
	g.restart()
	eq(g.status, GameSession.Status.PLAYING, "一般開局不是卡死")

# ---------------------------------------------------------------- 限步殘局
func test_endgame_01_minimum_is_4() -> void:
	var s = Puzzles.build(0)
	eq(s.cards_left(), 3, "第 1 題剩 3 張")
	eq(s.all_cards().size(), 52, "第 1 題牌數完整")
	eq(Puzzles.info(0).move_limit, 4, "第 1 題限 4 步")
	var r3: Dictionary = Solver.shortest_solution(s, 3)
	check(r3.complete and not r3.solvable, "3 步內完整搜尋無解")
	var r: Dictionary = Solver.shortest_solution(s, 8)
	check(r.solvable, "可解")
	eq(r.moves, 4, "最少 4 步")
	# 把解答實際走一遍
	var g = GameSession.new()
	g.start_endgame(0)
	for m in r.path:
		check(g.try_move(m).ok, "解答每一步合法")
	eq(g.status, GameSession.Status.WON, "照解答走完通關")

## 不靠正規化與去重，直接列舉所有合法步（含每個暫存格／空欄）到 3 步，確認沒有解
func test_endgame_01_bruteforce_no_3_move_solution() -> void:
	var s = Puzzles.build(0)
	var count := [0]
	var found := _dfs_any_win(s, 3, count)
	check(not found, "暴力列舉 ≤3 步沒有通關")
	check(count[0] > 0, "確實有列舉狀態（%d）" % count[0])
	check(_dfs_any_win(s, 4, [0]), "暴力列舉 4 步可以通關")

func _dfs_any_win(s, depth: int, count: Array) -> bool:
	if s.is_won():
		return true
	if depth == 0:
		return false
	for m in Rules.legal_moves(s, false):
		count[0] += 1
		if _dfs_any_win(Rules.apply(s, m), depth - 1, count):
			return true
	return false

func test_endgame_success_within_limit() -> void:
	var g = GameSession.new()
	g.start_endgame(0)
	# 欄 2 由底到頂：Q♠ K♥ K♠
	check(g.try_move(Rules.move(P.COLUMN, 2, P.CELL, 0)).ok, "K♠ 進暫存格")
	check(g.try_move(Rules.move(P.COLUMN, 2, P.FOUNDATION, 1)).ok, "K♥ 收牌")
	check(g.try_move(Rules.move(P.COLUMN, 2, P.FOUNDATION, 0)).ok, "Q♠ 收牌")
	eq(g.status, GameSession.Status.PLAYING, "第 3 步後仍在進行")
	eq(g.moves_remaining(), 1, "剩 1 步")
	check(g.try_move(Rules.move(P.CELL, 0, P.FOUNDATION, 0)).ok, "K♠ 收牌")
	eq(g.status, GameSession.Status.WON, "4 步內成功")
	eq(g.moves_used(), 4, "共 4 步")

func test_endgame_failure_when_limit_used() -> void:
	var g = GameSession.new()
	g.start_endgame(0)
	check(g.try_move(Rules.move(P.COLUMN, 2, P.COLUMN, 0)).ok, "K♠ 移到空欄")
	check(g.try_move(Rules.move(P.COLUMN, 0, P.CELL, 0)).ok, "又移到暫存格（浪費一步）")
	check(g.try_move(Rules.move(P.COLUMN, 2, P.FOUNDATION, 1)).ok, "K♥ 收牌")
	check(g.try_move(Rules.move(P.COLUMN, 2, P.FOUNDATION, 0)).ok, "Q♠ 收牌")
	eq(g.status, GameSession.Status.FAILED, "4 步用完未收完 → 失敗")
	var r: Dictionary = g.try_move(Rules.move(P.CELL, 0, P.FOUNDATION, 0))
	check(not r.ok, "失敗後不能再走")
	eq(g.state.cards_left(), 1, "還剩 1 張")

func test_endgame_undo_and_retry() -> void:
	var g = GameSession.new()
	g.start_endgame(0)
	var k0: String = g.state.key()
	g.try_move(Rules.move(P.COLUMN, 2, P.COLUMN, 0))
	g.try_move(Rules.move(P.COLUMN, 0, P.CELL, 0))
	g.try_move(Rules.move(P.COLUMN, 2, P.FOUNDATION, 1))
	g.try_move(Rules.move(P.COLUMN, 2, P.FOUNDATION, 0))
	eq(g.status, GameSession.Status.FAILED, "先失敗")
	check(g.undo(), "失敗後可復原")
	eq(g.status, GameSession.Status.PLAYING, "復原後回到進行中")
	eq(g.moves_remaining(), 1, "復原後剩 1 步")
	g.restart()
	eq(g.state.key(), k0, "重試回到題目初始盤面")
	eq(g.moves_remaining(), 4, "重試後剩 4 步")
	eq(g.status, GameSession.Status.PLAYING, "重試後進行中")

func test_endgame_does_not_change_classic() -> void:
	var g = GameSession.new()
	g.start_endgame(0)
	g.start_classic(5)
	eq(g.move_limit, 0, "經典模式不限步")
	eq(g.mode, GameSession.Mode.CLASSIC, "回到經典模式")
	eq(g.state.cards_left(), 52, "經典模式 52 張重新發牌")

func test_random_play_preserves_52_cards() -> void:
	var g = GameSession.new()
	g.start_classic(2026)
	var rng = Deal.new(77)
	var steps := 0
	for i in 300:
		var ms: Array = Rules.legal_moves(g.state, false)
		if ms.is_empty() or g.status != GameSession.Status.PLAYING:
			break
		var m: Dictionary = ms[rng.next_below(ms.size())]
		check(g.try_move(m).ok, "列出的合法步都能執行")
		steps += 1
		if steps % 50 == 0:
			eq(g.state.all_cards().size(), 52, "隨機 %d 步後仍是 52 張" % steps)
	var uniq := {}
	for c in g.state.all_cards():
		uniq[c] = true
	eq(uniq.size(), 52, "隨機遊玩後 52 張不重複")
	while g.undo():
		pass
	eq(g.state.key(), Deal.deal(2026).key(), "全部復原回開局")

func test_save_and_restore() -> void:
	var g = GameSession.new()
	g.start_classic(31337)
	var ms: Array = Rules.legal_moves(g.state, true)
	g.try_move(ms[0])
	ms = Rules.legal_moves(g.state, true)
	g.try_move(ms[ms.size() - 1])
	var d: Dictionary = JSON.parse_string(JSON.stringify(g.to_dict()))
	var h = GameSession.new()
	check(h.from_dict(d), "經典存檔可讀回")
	eq(h.state.key(), g.state.key(), "讀檔後盤面相同")
	eq(h.moves_used(), 2, "讀檔後步數相同")
	check(h.undo() and h.undo(), "讀檔後可以一路復原")
	eq(h.state.key(), Deal.deal(31337).key(), "復原回開局")
	var e = GameSession.new()
	e.start_endgame(0)
	e.try_move(Rules.move(P.COLUMN, 2, P.CELL, 0))
	var e2 = GameSession.new()
	check(e2.from_dict(JSON.parse_string(JSON.stringify(e.to_dict()))), "殘局存檔可讀回")
	eq(e2.mode, GameSession.Mode.ENDGAME, "仍是殘局模式")
	eq(e2.moves_remaining(), 3, "剩 3 步")
	var bad := {"version": 1, "mode": 0, "seed": 5, "puzzle": 0, "moves": [[2, 0, 1, 0, 1]]}
	var b = GameSession.new()
	check(not b.from_dict(bad), "不合法的存檔被拒")
	eq(b.moves_used(), 0, "被拒後回到乾淨開局")
	check(not b.from_dict({"version": 99}), "版本不符被拒")
