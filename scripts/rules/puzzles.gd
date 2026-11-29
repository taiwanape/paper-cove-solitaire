## 紙灣接龍：「限步殘局」題庫（原創固定牌局）。
## 欄位由底到頂列出；foundations 依花色順序 [♠, ♥, ♣, ♦] 寫已收到的點數。
extends RefCounted

const BoardState := preload("res://scripts/rules/board_state.gd")

const PUZZLES := [
	{
		"id": "endgame-01",
		"title": "第 1 題：壓在底下的皇后",
		"hint": "黑桃 K 壓住了紅心 K，紅心 K 又壓住黑桃 Q。先替黑桃 K 找個暫時的位置。",
		"move_limit": 4,
		"cards_left": 3,
		"columns": [[], [], ["QS", "KH", "KS"], [], [], [], [], []],
		"cells": ["", "", "", ""],
		"foundations": [11, 12, 13, 13],
	},
]

static func count() -> int:
	return PUZZLES.size()

static func info(index: int) -> Dictionary:
	return PUZZLES[index]

static func build(index: int):
	var p: Dictionary = PUZZLES[index]
	return BoardState.from_codes(p.columns, p.cells, p.foundations)
