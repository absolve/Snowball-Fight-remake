class_name SlotFrames
extends Node2D
## 道具槽的框：5 个灰框 + 选中的红框。
##
## 照抄原版 `GameScreen.java:786-793`：`drawRect((i*12+19)*2, 222, 22, 18)`，
## i = 1..5，选中那格改画红色。只在道具菜单打开（`itemMode > 0`）时出现。

var itemMode: int = 0


func setMode(mode: int) -> void:
	if itemMode == mode:
		return
	itemMode = mode
	queue_redraw()


func _draw() -> void:
	if itemMode <= 0:
		return
	var gray: Color = Color(0.756863, 0.756863, 0.756863)
	for slot in range(1, 6):
		draw_rect(Rect2(slot * 24 + 38, 222, 22, 18), gray, false, 1.0)
	draw_rect(Rect2(itemMode * 24 + 38, 222, 22, 18), Color.RED, false, 1.0)
