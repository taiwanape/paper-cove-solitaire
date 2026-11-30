#!/usr/bin/env bash
# 用 Godot 實際渲染截圖（需要 X 顯示或 xvfb-run）。輸出到 docs/screenshots/
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
OUT="$PWD/docs/screenshots"
mkdir -p "$OUT"
shot() { # 名稱 解析度 情境 [等待幀數]
  timeout 60 xvfb-run -a -s "-screen 0 3000x3000x24" "$GODOT" --path . --rendering-driver opengl3 \
    --resolution "$2" --position 0,0 -- --seed=20261129 --scenario="$3" --wait="${4:-8}" --shot="$OUT/$1.png" 2>&1 | grep -E "saved|SCRIPT ERROR|ERROR:" || true
}
# iPhone 直向（1206×2622 = App Store「Dynamic Island 中尺寸」可接受尺寸）
for s in title title-help classic select endgame-select endgame-fail endgame-win; do shot "iphone-$s" 1206x2622 "$s" 20; done
shot "iphone-deal" 1206x2622 deal 30
# 電腦橫向（1920×1080 = Steam 截圖最低尺寸）
for s in title select endgame-win help; do shot "desktop-$s" 1920x1080 "$s" 20; done
