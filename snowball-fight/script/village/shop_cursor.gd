class_name ShopCursor
extends Node2D
## 商店的两个选中框，照抄原版 `GameScreen.java:971-977`：
##
## - 货架格：`drawRect((b_item*16+32)*2, 170, 30, 30)` + 内框 26×26，浅绿 `#CCFF99`
## - BUY/EXIT：`drawRect(54, (s_item*13+45)*2, 58, 20)` + 内框 54×16，浅黄 `#FFFFE6`
##
## 原版是 drawRect（描边），不是半透明色块。

const SHELF_COLOR: Color = Color(0.8, 1.0, 0.6)
const MENU_COLOR: Color = Color(1.0, 1.0, 0.902)
const SHELF_Y: float = 170.0
const MENU_X: float = 54.0

var shelfIndex: int = 0
var menuIndex: int = 0


func setSelection(newShelf: int, newMenu: int) -> void:
	if shelfIndex == newShelf and menuIndex == newMenu:
		return
	shelfIndex = newShelf
	menuIndex = newMenu
	queue_redraw()


func _draw() -> void:
	var shelfX: float = float(shelfIndex * 32 + 64)
	draw_rect(Rect2(shelfX, SHELF_Y, 30, 30), SHELF_COLOR, false, 1.0)
	draw_rect(Rect2(shelfX + 1, SHELF_Y + 2, 26, 26), SHELF_COLOR, false, 1.0)

	var menuY: float = float(menuIndex * 26 + 90)
	draw_rect(Rect2(MENU_X, menuY, 58, 20), MENU_COLOR, false, 1.0)
	draw_rect(Rect2(MENU_X + 2, menuY + 2, 54, 16), MENU_COLOR, false, 1.0)
