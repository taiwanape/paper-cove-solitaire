# 紙灣接龍（工作名）

原創單人撲克牌接龍原型。首版規則為「新接龍（FreeCell）」：52 張牌、8 欄全部翻開、4 個單張暫存格、4 個收牌區，沒有翻牌堆。
「紙灣接龍」只是工作名，不是正式商品名稱（正式命名前請看 `docs/上架檢查表.md` 的商標檢索）。

> ⚠️ `web/` 是**手感驗證用的網頁試玩版**，不是上架版本。iPhone App Store 版與 Steam Windows 版都還沒建置（需要 Mac＋Xcode、開發者帳號等，見下方「環境缺口」）。

## 專案結構

```
project.godot            Godot 4.7 專案（GL Compatibility 渲染）
scenes/main.tscn         主場景（只有一個節點，畫面由程式繪製＋貼圖）
scripts/rules/           規則層：純邏輯、可重現、不碰畫面
  cards.gd               牌的編碼（0–51）、顏色、能否相接
  board_state.gd         盤面：8 欄、4 暫存格、4 收牌區
  rules.gd               合法性檢查、套用移動、成串搬牌容量、列出所有合法步
  deal.gd                自製 xorshift32 亂數＋Fisher–Yates 洗牌（同種子同一局）
  solver.gd              廣度優先求解器（只用於殘局驗證）
  puzzles.gd             「限步殘局」題庫
  game_session.gd        一局的進行：模式、步數、復原、重開、勝負判定
scripts/ui/              介面層：排版、繪製、觸控／滑鼠／鍵盤
  table_view.gd          標題畫面＋牌桌；直向／橫向兩套排版、點選與拖曳、發牌／移動／慶祝動畫、存檔
  art.gd                 美術：貼上布偶風牌圖／背景，並程式繪製點數字、按鈕、面板、圖示、標誌
assets/plush/            布偶風圖檔（由 tools/make_plush_assets.py 從 Codex 原圖縮圖產生）
assets/                  App 圖示、啟動畫面、字型子集與授權全文
tests/run_tests.gd       規則層無頭測試（不需第三方套件）
tests/web_smoke.py       網頁版手機尺寸點擊煙霧測試（Playwright，選用）
tools/                   字型子集、網頁匯出、截圖、授權聲明產生腳本
web/                     網頁試玩版（可直接放 GitHub Pages）
docs/                    設計說明、來源與授權清單、上架檢查表、截圖
```

## 怎麼開、怎麼玩

### 1. 用 Godot 編輯器開（主要方式）
1. 安裝 Godot 4.7（標準版，非 .NET 版）：https://godotengine.org/download
2. 開啟 Godot → Import → 選本資料夾的 `project.godot`。
3. 按 F5 執行。視窗可自由縮放：窄而高時用手機直向排版，寬時改用電腦橫向排版。

### 2. 網頁試玩版（手機預覽用）
`web/` 是單執行緒匯出（不需要 SharedArrayBuffer、不需要 COOP/COEP 標頭），全部用相對路徑，入口 `web/index.html`。

- 本機：`cd web && python3 -m http.server 8000` → 瀏覽器開 http://localhost:8000
  （不能直接雙擊 index.html，瀏覽器會擋 file:// 載入 wasm）
- GitHub Pages：把 `web/` 的內容放到 Pages 發布的資料夾（例如 repo 的 `docs/` 或 gh-pages 分支根目錄）即可。已附 `.nojekyll`。
- 檔案大小：`index.wasm` 約 39.5 MB（未壓縮；GitHub Pages 會以 gzip 傳送，實際下載約 10 MB），第一次開啟需要等一下。
- 重新匯出：`./tools/export_web.sh`（需要 Godot 4.7.2 與 Web 匯出範本）。

### 標題畫面
一開啟是標題畫面：
- **開始遊戲**：經典模式、發一副新牌（鍵盤 `Enter`）
- **限步殘局**：在限定步數內收完（鍵盤 `P`）
- **繼續遊戲**：有進行中的牌局時才出現（鍵盤 `C`）。每走一步都會自動存檔（網頁版存在瀏覽器裡，重新整理後仍可繼續）。
- **玩法說明**：繁中規則與操作說明

遊戲中按左上角（手機）或側欄（電腦）的「首頁」可回到標題畫面（鍵盤 `Q`，或沒有選取牌時按 `Esc`）。

### 操作
| 動作 | 手機（觸控） | 電腦（滑鼠） | 鍵盤 |
|---|---|---|---|
| 拿牌 | 點一下牌（點中間的牌＝連同下面整串一起拿） | 點選或直接拖曳 | `1`–`8` 選欄（自動拿最長可搬牌串，再按一次同欄改為只拿最上面一張）、`A` `S` `D` `F` 選暫存格 |
| 放牌 | 再點目的地；綠框＝可以放的位置 | 點目的地或放開拖曳 | 再按目的地的欄／暫存格鍵，`空白鍵`／`Enter` 收牌 |
| 自動收牌 | 同一張牌連點兩下（能收就收，不能收就放暫存格） | 雙擊 | — |
| 復原 | 「復原」 | 「復原一步」 | `Z` 或 `Backspace` |
| 重開本局／重試本題 | 「重開」／「重試」 | 同左 | `R` |
| 發新牌局（經典） | 「新局」 | 同左 | `N` |
| 回首頁 | 左上角房子按鈕 | 側欄「首頁」 | `Q`（或沒選牌時 `Esc`） |
| 切換模式 | 回首頁選模式 | 同左 | `M` |
| 看提示（殘局） | 「提示」 | 同左 | `H` |
| 取消選取 | 點空白處 | 同左 | `Esc` |
| 說明 | 「說明」 | 同左 | `?` 或 `F1` |

## 測試

```bash
# 規則層（必跑，約 1 秒）
godot --headless --path . -s res://tests/run_tests.gd

# 網頁版手機尺寸點擊測試（選用；需先 pip install playwright 並 playwright install chromium webkit）
# 涵蓋：標題畫面（開始遊戲、限步殘局、玩法說明、首頁返回、繼續遊戲、重新整理後讀檔）、
#       殘局成功／失敗／復原、慶祝畫面、手機轉橫向、電腦滑鼠拖曳與鍵盤
python3 tests/web_smoke.py chromium
python3 tests/web_smoke.py webkit
```

`run_tests.gd` 涵蓋：發牌（52 張不重複、7/7/7/7/6/6/6/6、同種子同局）、合法／非法移動（顏色、點數、暫存格、收牌順序、收牌區不能拿回）、成串搬牌容量公式與上限、目的地為空欄時不計入、非牌串不能整組搬、復原與重開、通關判定、無步可走判定、限步殘局成功／失敗／失敗後復原／重試、殘局不影響經典模式、隨機 300 步後牌數守恆並能全部復原、存檔讀檔（含拒絕不合法存檔），以及**第 1 題最少 4 步的證明**（廣度優先搜尋證明 ≤3 步無解且 4 步有解，另外用不去重的暴力列舉再驗一次）。

## 規則重點
- 桌面：只能把「顏色相反、小一點」的牌接到欄底；空欄可放任何牌。
- 收牌區：每種花色從 A 依序收到 K；收進去的牌不能拿回。
- 成串搬牌上限 =（空暫存格 + 1）× 2^(空欄數)；目的地本身是空欄時，那一欄不算。
- 步數：每次成功移動算 1 步，復原會退回 1 步。
- 無步可走：沒有任何合法移動時提示（可復原或重開）。

## 更新布偶風圖檔
```bash
python3 tools/make_plush_assets.py /workspace/paper-cove-solitaire-art/codex/plush   # 原圖資料夾
python3 tools/make_images.py                                                          # App 圖示與啟動畫面
./tools/export_web.sh                                                                 # 重新匯出網頁版
```

## 技術選擇
採 **Godot 4.7（GDScript，2D，GL Compatibility 渲染）**：
- 一份程式同時匯出 iOS（經 Xcode）、Windows（Steam）與網頁試玩，玩法完全共用。
- 引擎是 MIT 授權、無權利金，適合小團隊商用。
- 規則全寫在 `scripts/rules/`，不依賴任何節點或畫面，可用無頭模式直接測；之後若改做 Klondike，只要新增一組規則檔與題庫，介面層可大量沿用。
- 牌圖與背景用小木以 OpenAI Codex 產生的布偶風圖（縮到約遊戲顯示尺寸的 2 倍，匯入時壓成 WebP，網頁版資料包約 4 MB）；點數字由程式疊上去，縮小也看得清楚。這些圖的來源與商用條件見 `docs/來源與授權清單.md`。
- 使用 GL Compatibility 渲染器：iOS 模擬器只支援這個渲染器，網頁也只能用它，2D 牌類遊戲效能足夠。

## 環境缺口（本次沒有做到的事）
- 沒有 Mac／Xcode，因此**沒有匯出或建置 iOS 版**，也沒有在任何 iPhone 實機或模擬器上跑過。
- 沒有 Windows 機器，**沒有匯出或測試 Windows 版**（需要 Windows 匯出範本與實機測試）。
- 網頁版只在 Linux 上的 Playwright 模擬手機（Chromium 與 WebKit 引擎、390×664、觸控）測過，**不是 iPhone Safari 實機**。
- 沒有 Apple Developer Program、Steamworks 帳號；沒有付費、註冊、公開部署或送審任何東西。

詳見 `docs/上架檢查表.md`、`docs/來源與授權清單.md`、`docs/設計說明.md`。
