## 紙灣接龍：小型廣度優先求解器（只用於殘局驗證與測試，不適合整副新局）
extends RefCounted

const Rules := preload("res://scripts/rules/rules.gd")

## 回傳 {"solvable": bool, "moves": int, "path": Array, "explored": int}
## max_depth 內找不到則 solvable=false（代表 ≤ max_depth 步確定無解）
static func shortest_solution(start, max_depth: int, max_states: int = 200000) -> Dictionary:
	if start.is_won():
		return {"solvable": true, "moves": 0, "path": [], "explored": 1, "complete": true}
	var seen := {start.canonical_key(): true}
	var frontier: Array = [[start, []]]
	var explored := 1
	for depth in range(1, max_depth + 1):
		var next: Array = []
		for item in frontier:
			var st = item[0]
			for m in Rules.legal_moves(st, true):
				var ns = Rules.apply(st, m)
				var k: String = ns.canonical_key()
				if seen.has(k):
					continue
				seen[k] = true
				explored += 1
				var path: Array = item[1].duplicate()
				path.append(m)
				if ns.is_won():
					return {"solvable": true, "moves": depth, "path": path, "explored": explored, "complete": true}
				if explored > max_states:
					return {"solvable": false, "moves": -1, "path": [], "explored": explored, "complete": false}
				next.append([ns, path])
		frontier = next
		if frontier.is_empty():
			break
	return {"solvable": false, "moves": -1, "path": [], "explored": explored, "complete": true}
