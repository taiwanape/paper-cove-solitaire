## 產生 THIRD_PARTY_NOTICES.txt（Godot 引擎與其內含第三方元件的授權全文＋本作字型授權）
## 用法：godot --headless --path . -s res://tools/gen_notices.gd
extends SceneTree

func _initialize() -> void:
	var out := PackedStringArray()
	out.append("紙灣接龍（工作名）— 第三方授權聲明 / Third-party notices")
	out.append("=".repeat(60))
	out.append("")
	out.append("This game uses Godot Engine, available under the following license:")
	out.append("")
	out.append(Engine.get_license_text())
	out.append("")
	out.append("=".repeat(60))
	out.append("Godot Engine third-party components (copyright info):")
	for c in Engine.get_copyright_info():
		out.append("")
		out.append("- " + str(c.name))
		for part in c.parts:
			for cr in part.copyright:
				out.append("  Copyright " + str(cr))
			out.append("  License: " + str(part.license))
	out.append("")
	out.append("=".repeat(60))
	out.append("Full license texts referenced above:")
	var li: Dictionary = Engine.get_license_info()
	for k in li.keys():
		out.append("")
		out.append("----- " + str(k) + " -----")
		out.append(str(li[k]))
	out.append("")
	out.append("=".repeat(60))
	out.append("Font: PaperCove UI (subset of Noto Sans TC, renamed). Licensed under the SIL Open Font License 1.1:")
	out.append("")
	var f := FileAccess.open("res://assets/fonts/OFL.txt", FileAccess.READ)
	out.append(f.get_as_text())
	var w := FileAccess.open("res://THIRD_PARTY_NOTICES.txt", FileAccess.WRITE)
	w.store_string("\n".join(out))
	w.close()
	print("wrote THIRD_PARTY_NOTICES.txt")
	quit()
