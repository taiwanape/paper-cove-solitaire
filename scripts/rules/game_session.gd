## 紙灣接龍：一局遊戲的進行狀態（模式、步數、復原、勝負）。不含任何畫面程式。
extends RefCounted

const Rules := preload("res://scripts/rules/rules.gd")
const Deal := preload("res://scripts/rules/deal.gd")
const Puzzles := preload("res://scripts/rules/puzzles.gd")

enum Mode { CLASSIC, ENDGAME }
enum Status { PLAYING, WON, FAILED, STUCK }

var mode: int = Mode.CLASSIC
var seed_value: int = 1
var puzzle_index: int = 0
var move_limit: int = 0          # 0 = 不限步
var initial_state
var state
var history: Array = []          # 每一步之前的盤面
var move_log: Array = []
var status: int = Status.PLAYING

func start_classic(new_seed: int) -> void:
	mode = Mode.CLASSIC
	seed_value = new_seed
	move_limit = 0
	initial_state = Deal.deal(new_seed)
	restart()

func start_endgame(index: int) -> void:
	mode = Mode.ENDGAME
	puzzle_index = clampi(index, 0, Puzzles.count() - 1)
	move_limit = Puzzles.info(puzzle_index).move_limit
	initial_state = Puzzles.build(puzzle_index)
	restart()

## 同一局重來（殘局模式即「重試」）
func restart() -> void:
	state = initial_state.clone()
	history.clear()
	move_log.clear()
	_refresh_status()

func moves_used() -> int:
	return history.size()

func moves_remaining() -> int:
	return move_limit - moves_used() if move_limit > 0 else -1

## 嘗試移動；回傳 {"ok": bool, "error": String}
func try_move(m: Dictionary) -> Dictionary:
	if status == Status.WON:
		return {"ok": false, "error": "這局已經完成了"}
	if status == Status.FAILED:
		return {"ok": false, "error": "步數已用完，請復原或重試"}
	var err := Rules.validate(state, m)
	if err != "":
		return {"ok": false, "error": err}
	history.append(state)
	move_log.append(m)
	state = Rules.apply(state, m)
	_refresh_status()
	return {"ok": true, "error": ""}

func can_undo() -> bool:
	return not history.is_empty()

func undo() -> bool:
	if history.is_empty():
		return false
	state = history.pop_back()
	move_log.pop_back()
	_refresh_status()
	return true

func _refresh_status() -> void:
	if state.is_won():
		status = Status.WON
	elif move_limit > 0 and moves_used() >= move_limit:
		status = Status.FAILED
	elif not Rules.has_any_move(state):
		status = Status.STUCK
	else:
		status = Status.PLAYING
