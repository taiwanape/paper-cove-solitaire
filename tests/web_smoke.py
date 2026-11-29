"""網頁版手感煙霧測試（Playwright，手機尺寸、觸控模擬）。
用法：python3 tests/web_smoke.py [chromium|webkit]
會在 127.0.0.1:8765 起一個靜態伺服器提供 web/，再用模擬 iPhone 直向（390×844、DPR 3、觸控）實際點擊。
注意：這是模擬瀏覽器，不等於真正的 iPhone Safari 實機測試。"""
import sys, json, time, threading, functools, http.server, socketserver, pathlib
from playwright.sync_api import sync_playwright

ROOT = pathlib.Path(__file__).resolve().parent.parent
WEB = ROOT / "web"
SHOTS = ROOT / "docs" / "screenshots"
PORT = 8765
engine = sys.argv[1] if len(sys.argv) > 1 else "chromium"
results = []

def check(cond, msg):
    results.append((bool(cond), msg))
    print(("  ✓ " if cond else "  ✗ ") + msg)

class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass

def serve():
    handler = functools.partial(Quiet, directory=str(WEB))
    socketserver.TCPServer.allow_reuse_address = True
    httpd = socketserver.TCPServer(("127.0.0.1", PORT), handler)
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    return httpd

def state(page):
    return page.evaluate("window.__paperCove || null")

def wait_state(page, pred, timeout=8.0):
    t0 = time.time()
    while time.time() - t0 < timeout:
        s = state(page)
        if s and pred(s):
            return s
        page.wait_for_timeout(100)
    return state(page)

def tap_rect(page, s, rect, dy_frac=0.5):
    box = page.locator("canvas").bounding_box()
    k = box["width"] / s["viewport"][0]
    x = box["x"] + (rect[0] + rect[2] / 2) * k
    y = box["y"] + (rect[1] + rect[3] * dy_frac) * k
    page.touchscreen.tap(x, y)
    page.wait_for_timeout(450)  # 大於雙擊判定時間，避免連點被當成雙擊

def button(s, bid):
    for b in s["buttons"]:
        if b["id"] == bid:
            return b["rect"]
    raise KeyError(bid)

def main():
    httpd = serve()
    with sync_playwright() as p:
        bt = getattr(p, engine)
        browser = bt.launch(args=["--enable-unsafe-swiftshader", "--use-angle=swiftshader"] if engine == "chromium" else [])
        dev = dict(p.devices["iPhone 13"])
        if engine == "chromium":
            dev.pop("default_browser_type", None)
        ctx = browser.new_context(**dev)
        page = ctx.new_page()
        errors = []
        page.on("pageerror", lambda e: errors.append(str(e)))
        page.on("console", lambda m: errors.append(m.text) if m.type == "error" else None)
        page.goto(f"http://127.0.0.1:{PORT}/index.html")
        s = wait_state(page, lambda s: True, timeout=60)
        check(s is not None, f"{engine}：遊戲在模擬 iPhone 直向畫面載入")
        if not s:
            print("\n".join(errors[:10]))
            return 1
        vw = page.viewport_size
        check(s["portrait"], f"直向排版（瀏覽器 {vw['width']}×{vw['height']}，邏輯 {s['viewport'][0]:.0f}×{s['viewport'][1]:.0f}）")
        check(s["mode"] == "classic" and s["cardsLeft"] == 52, "經典模式發 52 張")
        k = page.locator("canvas").bounding_box()["width"] / s["viewport"][0]
        small = [b["id"] for b in s["buttons"] if b["rect"][3] * k < 44]
        check(not small, "底部按鈕高度 ≥ 44pt")
        pitch = (s["columns"][1]["x"] - s["columns"][0]["x"]) * k
        check(pitch >= 44, f"每欄點擊寬度 {pitch:.1f}pt ≥ 44pt（牌寬 {s['cells'][0][2]*k:.0f}pt）")
        page.screenshot(path=str(SHOTS / f"web-{engine}-iphone-classic.png"))

        # 經典：點一張不能動的中間牌應出現說明；再測一步合法移動與復原
        col = s["columns"][0]
        tap_rect(page, s, col["rects"][0], 0.15)
        s2 = state(page)
        check(s2["toast"] != "" or s2["selection"] is not None, "點中間的牌：選取或出現原因提示")
        tap_rect(page, s, button(s, "mode"))
        s = wait_state(page, lambda s: s["mode"] == "endgame")
        check(s["mode"] == "endgame" and s["cardsLeft"] == 3, "切到限步殘局，剩 3 張")

        # 殘局：先做非法動作（K♥ 不能直接收，被 K♠ 壓住）→ 點 K♠ 再點收牌區
        c2 = s["columns"][2]
        check(c2["cards"] == ["QS", "KH", "KS"], "第 1 題盤面正確")
        tap_rect(page, s, c2["rects"][2], 0.5)
        tap_rect(page, s, s["founds"][0])
        s = state(page)
        check(s["moves"] == 0 and "黑桃" in s["toast"], f"非法收牌被拒（提示：{s['toast']}）")
        # 正解：K♠→暫存、K♥→收、Q♠→收、K♠→收
        tap_rect(page, s, c2["rects"][2], 0.5); tap_rect(page, s, s["cells"][0])
        s = state(page); check(s["moves"] == 1, "第 1 步：K♠ 進暫存格")
        c2 = s["columns"][2]
        tap_rect(page, s, c2["rects"][1], 0.5); tap_rect(page, s, s["founds"][1])
        s = state(page); check(s["moves"] == 2, "第 2 步：K♥ 收牌")
        # 復原再重做
        tap_rect(page, s, button(s, "undo"))
        s = state(page); check(s["moves"] == 1 and s["cardsLeft"] == 3, "復原回到第 1 步")
        c2 = s["columns"][2]
        tap_rect(page, s, c2["rects"][1], 0.5); tap_rect(page, s, s["founds"][1])
        s = state(page); c2 = s["columns"][2]
        tap_rect(page, s, c2["rects"][0], 0.5); tap_rect(page, s, s["founds"][0])
        s = state(page)
        tap_rect(page, s, s["cells"][0]); tap_rect(page, s, s["founds"][0])
        s = wait_state(page, lambda s: s["status"] == "won")
        check(s["status"] == "won" and s["moves"] == 4, "4 步內收完 → 成功畫面")
        page.screenshot(path=str(SHOTS / f"web-{engine}-iphone-endgame-win.png"))

        # 失敗路徑：重試後浪費步數
        ob = {b["id"]: b["rect"] for b in s["overlayButtons"]}
        tap_rect(page, s, ob["overlay_restart"])
        s = wait_state(page, lambda s: s["status"] == "playing" and s["moves"] == 0)
        check(s["moves"] == 0 and s["cardsLeft"] == 3, "成功後可再玩一次（重試）")
        c2 = s["columns"][2]
        tap_rect(page, s, c2["rects"][2], 0.5); tap_rect(page, s, s["cells"][0])
        s = state(page); tap_rect(page, s, s["cells"][0]); tap_rect(page, s, s["cells"][1])
        s = state(page); tap_rect(page, s, s["cells"][1]); tap_rect(page, s, s["cells"][2])
        s = state(page); tap_rect(page, s, s["cells"][2]); tap_rect(page, s, s["cells"][3])
        s = wait_state(page, lambda s: s["status"] == "failed")
        check(s["status"] == "failed" and s["moves"] == 4, "4 步用完沒收完 → 失敗畫面")
        page.screenshot(path=str(SHOTS / f"web-{engine}-iphone-endgame-fail.png"))
        ob = {b["id"]: b["rect"] for b in s["overlayButtons"]}
        tap_rect(page, s, ob["overlay_undo"])
        s = state(page); check(s["status"] == "playing" and s["moves"] == 3, "失敗後可復原一步")

        # 橫向（手機轉橫）排版切換
        page.set_viewport_size({"width": 844, "height": 390})
        s = wait_state(page, lambda s: not s["portrait"])
        check(not s["portrait"], "轉橫向後改用側欄排版")
        page.screenshot(path=str(SHOTS / f"web-{engine}-phone-landscape.png"))
        # 電腦版：橫向視窗＋滑鼠拖曳＋鍵盤
        dctx = browser.new_context(viewport={"width": 1280, "height": 800})
        dp = dctx.new_page()
        dp.on("pageerror", lambda e: errors.append(str(e)))
        dp.goto(f"http://127.0.0.1:{PORT}/index.html")
        s = wait_state(dp, lambda s: True, timeout=60)
        check(s and not s["portrait"], "電腦 1280×800：側欄橫向排版")
        dp.locator("canvas").click(position={"x": 5, "y": 5})
        dp.keyboard.press("m")
        s = wait_state(dp, lambda s: s["mode"] == "endgame")
        check(s["mode"] == "endgame", "鍵盤 M 切到限步殘局")
        # 滑鼠拖曳：K♠ 拖到第 1 個暫存格
        box = dp.locator("canvas").bounding_box(); k = box["width"] / s["viewport"][0]
        r = s["columns"][2]["rects"][2]; c = s["cells"][0]
        dp.mouse.move(box["x"] + (r[0] + r[2] / 2) * k, box["y"] + (r[1] + r[3] / 2) * k)
        dp.mouse.down()
        dp.mouse.move(box["x"] + (c[0] + c[2] / 2) * k, box["y"] + (c[1] + c[3] / 2) * k, steps=8)
        dp.mouse.up()
        s = wait_state(dp, lambda s: s["moves"] == 1)
        check(s["moves"] == 1, "滑鼠拖曳 K♠ 到暫存格")
        for keys in (["3", " "], ["3", " "], ["a", " "]):
            for kk in keys:
                dp.keyboard.press("Space" if kk == " " else kk)
                dp.wait_for_timeout(120)
        s = wait_state(dp, lambda s: s["status"] == "won")
        check(s["status"] == "won" and s["moves"] == 4, "鍵盤 3/空白鍵、A/空白鍵 收完 → 成功")
        dp.keyboard.press("r")
        s = wait_state(dp, lambda s: s["moves"] == 0)
        dp.keyboard.press("3"); dp.keyboard.press("Space")
        s = wait_state(dp, lambda s: s["toast"] != "")
        check(s["moves"] == 0 and s["toast"] != "", f"鍵盤非法收牌被拒（{s['toast']}）")
        dp.keyboard.press("z")
        dp.screenshot(path=str(SHOTS / f"web-{engine}-desktop.png"))
        dctx.close()

        real_errors = [e for e in errors if "favicon" not in e]
        check(not real_errors, "沒有 JavaScript 錯誤" + ("" if not real_errors else "：" + real_errors[0][:200]))
        browser.close()
    httpd.shutdown()
    ok = sum(1 for r in results if r[0])
    print(f"\n網頁煙霧測試（{engine}）：{ok}/{len(results)} 通過")
    return 0 if ok == len(results) else 1

if __name__ == "__main__":
    sys.exit(main())
