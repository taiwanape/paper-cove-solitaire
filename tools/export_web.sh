#!/usr/bin/env bash
# 匯出網頁試玩版到 web/（單執行緒版本，不需要 SharedArrayBuffer／COOP-COEP，可放 GitHub Pages）
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . -s res://tools/gen_notices.gd
mkdir -p web
"$GODOT" --headless --path . --export-release "Web" web/index.html
cp THIRD_PARTY_NOTICES.txt web/
touch web/.nojekyll web/.gdignore
ls -la web
