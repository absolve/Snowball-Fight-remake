class_name UiInput
extends RefCounted
## 鼠标/输入的小工具。
##
## 点选区域一律用场景里的 `Control`（`mouse_filter = 0`）+ `gui_input`，
## 这里只放三个场景共用的判定，避免每个处理器都重写一遍。

## 是否是一次"左键按下"。`gui_input` 会把移动、滚轮、右键都送进来，必须过滤。
static func isLeftClick(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton):
		return false
	var mouse: InputEventMouseButton = event
	return mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT
