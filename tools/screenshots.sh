#!/usr/bin/env bash
# 用 Godot 實際渲染截圖（需要 X 顯示或 xvfb-run）。輸出到 docs/screenshots/
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
OUT="$PWD/docs/screenshots"
mkdir -p "$OUT"
shot() { # 名稱 解析度 情境
  timeout 60 xvfb-run -a -s "-screen 0 3000x3000x24" "$GODOT" --path . --rendering-driver opengl3 \
    --resolution "$2" --position 0,0 -- --seed=20261129 --scenario="$3" --shot="$OUT/$1.png" | grep saved || true
}
# iPhone 直向（1206×2622 = App Store「Dynamic Island 中尺寸」可接受尺寸）
for s in classic select endgame-select endgame-fail endgame-win help; do shot "iphone-$s" 1206x2622 "$s"; done
# 電腦橫向（1920×1080 = Steam 截圖最低尺寸）
for s in select endgame-fail help; do shot "desktop-$s" 1920x1080 "$s"; done
