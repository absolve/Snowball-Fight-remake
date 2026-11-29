class_name StageIntro
extends Node2D
## 开局拼字动画「STAGE N」，照抄原版 `GameScreen.java:898-911`（screen 6、state == 2）。
##
## 5 个字母 `word-0..4.png`（S T A G E）在第 3/6/9/12/15 帧依次出现，
## 第 19 帧出现关卡序号 `stage{1..4}.png`，第 20 帧结束、开始战斗。
## 坐标固定：x = 40/70/100/130/160/190，y = 120（都是 LEFT|TOP）。

const LETTERS: Array[Texture2D] = [
	preload("res://assets/sprites/word-0.png"),
	preload("res://assets/sprites/word-1.png"),
	preload("res://assets/sprites/word-2.png"),
	preload("res://assets/sprites/word-3.png"),
	preload("res://assets/sprites/word-4.png"),
]
## 关卡在一所学校里的序号 1..4（原版 `last_stage % 10`）
const NUMBERS: Array[Texture2D] = [
	preload("res://assets/sprites/stage1.png"),
	preload("res://assets/sprites/stage2.png"),
	preload("res://assets/sprites/stage3.png"),
	preload("res://assets/sprites/stage4.png"),
]

## 每个元素出现的帧号
const APPEAR_AT: Array[int] = [3, 6, 9, 12, 15, 19]
## 各自的 x（y 都是 120）
const X_AT: Array[float] = [40.0, 70.0, 100.0, 130.0, 160.0, 190.0]
const Y: float = 120.0
## 到这一帧就结束（原版 ani_step 到 20）
const TOTAL_STEPS: int = 20

var step: int = 0
var stageIndex: int = 1


## 开始播放；stageIndex = 关卡在该学校的序号（1..4）
func play(index: int) -> void:
	stageIndex = clampi(index, 1, NUMBERS.size())
	step = 0
	visible = true
	queue_redraw()


## 推进一帧，返回是否刚好结束
func advance() -> bool:
	step += 1
	queue_redraw()
	if step >= TOTAL_STEPS:
		visible = false
		return true
	return false


func isDone() -> bool:
	return step >= TOTAL_STEPS


func _draw() -> void:
	for index in LETTERS.size():
		if step >= APPEAR_AT[index]:
			draw_texture(LETTERS[index], Vector2(X_AT[index], Y))
	if step >= APPEAR_AT[5]:
		draw_texture(NUMBERS[stageIndex - 1], Vector2(X_AT[5], Y))
