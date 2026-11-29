class_name ChargeBar
extends Node2D
## 蓄力条：底部黄条上**逐个累积**的雪球标记。
##
## 标记图是原版的 `snow_gauge.png`（8×8），每个档位一个，位置照抄原版
## `GameScreen.java:803` 的 `(real*5+16)*2, 250`：
## 档 1 在 x=42，之后每档右移 10px，档 7 到 x=102 —— 正好铺满 ui.png 里那条黄条。
##
## 原版每次只画当前档位那一个标记；实机上看起来是"雪球一格一格填满黄条"，
## 这里按档位把 1..real 全部画出来，读起来就是逐渐变多。

const MARKER: Texture2D = preload("res://assets/sprites/snow_gauge.png")
## 原版坐标：x = (level * 5 + 16) * 2，y = 250
const BASE_X: float = 32.0
const STEP_X: float = 10.0
const BAR_Y: float = 250.0
const MAX_LEVEL: int = 7

var level: int = 0


func setLevel(newLevel: int) -> void:
	var clamped: int = clampi(newLevel, 0, MAX_LEVEL)
	if level == clamped:
		return
	level = clamped
	queue_redraw()


func _draw() -> void:
	for step in range(1, level + 1):
		draw_texture(MARKER, Vector2(BASE_X + STEP_X * step, BAR_Y))
