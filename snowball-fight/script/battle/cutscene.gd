class_name BattleCutscene
extends Node2D
## 战斗结束的过场动画，照抄原版帧序：
##   胜利 = `GameScreen.java:1187-1196`（screen 200，51 帧）
##   失败 = `GameScreen.java:1198-1217`（screen -201，101 帧）
##
## 原版这两段动画在自己的线程里以 100ms/帧推进（`Thread.sleep(100L)`），
## 所以这里也按 10 Hz 走，和 [Settings] 的 Speed 档位无关。

signal finished
## 结算横幅出现的那一刻（胜利第 42 帧 / 失败第 91 帧），用来补一次音效
signal bannerShown

enum Mode { None, Win, Lose }

const WIN_STEPS: int = 51
const LOSE_STEPS: int = 101
## 动画帧间隔，固定 0.1 秒（原版 `Thread.sleep(100L)`）
const FRAME_SECONDS: float = 0.1
## 播完之后停在最后一帧多久再回村庄（否则 VICTORY 一闪就没了）
const HOLD_SECONDS: float = 2.0
## 战场底部：偶数行黑条 0..210 + 奇数行 10..220 铺满 0..220，
## 220 以下是 HUD / SNOWBALL FIGHT 横幅，要保持不动
const FIELD_BOTTOM: float = 220.0

const HERO_WIN: Texture2D = preload("res://assets/sprites/hero-vic.png")
const HERO_LOSE: Texture2D = preload("res://assets/sprites/hero-lose.png")
const V_HAND: Texture2D = preload("res://assets/sprites/v.png")
const VICTORY_ART: Texture2D = preload("res://assets/sprites/victory.png")
const LOSE_ART: Texture2D = preload("res://assets/sprites/lose.png")

var mode: Mode = Mode.None
var step: int = 0
var heroCol: int = 12

var stepAcc: float = 0.0
## 已经播完、正在停留最后画面
var holding: bool = false
var holdAcc: float = 0.0


## 开始播放；调用方负责把 HUD 藏起来
func play(didWin: bool, atCol: int) -> void:
	mode = Mode.Win if didWin else Mode.Lose
	step = 0
	stepAcc = 0.0
	holding = false
	holdAcc = 0.0
	heroCol = atCol
	visible = true
	queue_redraw()


func stop() -> void:
	mode = Mode.None
	visible = false


func isPlaying() -> bool:
	return mode != Mode.None


## 英雄所在列的 x（= 列中心，原版用 HCENTER 绘制）
func heroX() -> float:
	return heroCol * Db.balance.columnWidth


## 英雄的水平中心：就是列中心
func heroCenterX() -> float:
	return heroX()


## V 手势的中心：原版是"英雄中心 + 16"（`(h_x*5+8)*2`）
func handCenterX() -> float:
	return heroCenterX() + 16.0


# ---- 推进

func advanceStep() -> void:
	if mode == Mode.None or holding:
		return
	step += 1
	if (mode == Mode.Win and step == 42) or (mode == Mode.Lose and step == 91):
		bannerShown.emit()
	queue_redraw()
	if mode == Mode.Win and step > WIN_STEPS:
		holding = true
	elif mode == Mode.Lose and step > LOSE_STEPS:
		holding = true


func finish() -> void:
	mode = Mode.None
	visible = false
	finished.emit()


# ---- 绘制

func _draw() -> void:
	match mode:
		Mode.Win:
			drawWin()
		Mode.Lose:
			drawLose()


## 13–26 白框 + 英雄胜利姿势；28–49 举手比 V；42 之后叠 VICTORY 横幅
func drawWin() -> void:
	# 13–26 铺白底；主角从第 0 帧起就一直画着（否则开头 1.2 秒人是"消失"的）
	if step >= 13 and step < 27:
		draw_rect(Rect2(0, 120, 256, 96), Color.WHITE)
	drawCentered(HERO_WIN, heroCenterX(), 166)
	if step >= 28:
		drawCentered(V_HAND, handCenterX(), 174)
		if step > 41:
			drawCentered(VICTORY_ART, 120.0, 120)


## 原版是 11 条横向黑条把画面"拉黑"（`GameScreen.java:1198-1217`）：
##   0–29   偶数行从左侧长满（宽 24 → 256）
##   30–64  奇数行再一条条补满，填掉缝隙
##   65–100 整屏已黑，画倒地英雄；90 之后叠 YOU LOSE
##
## 注意：原版每帧不擦画布，前一阶段的黑条会**留在画面上**；Godot 每帧重画，
## 所以要显式把前一阶段的黑条补画出来 —— 否则第 30 帧黑条会整片消失（闪一下），
## 第 65 帧之后也只剩白底。
func drawLose() -> void:
	var black: Color = Color.BLACK
	if step < 65:
		var evenWidth: float = 256.0 if step >= 30 else minf(float(step * 4 + 12) * 2.0, 256.0)
		for bar in 11:
			draw_rect(Rect2(0, bar * 20, evenWidth, 10), black)
		if step >= 30:
			for bar in 11:
				var width: float = float((step - 30) * 7 - bar * 10) * 2.0
				if width <= 0.0:
					continue
				draw_rect(Rect2(0, bar * 20 + 10, minf(width, 256.0), 10), black)
	else:
		# 只铺战场那截（0..210），底部的 HUD 条要留出来
		draw_rect(Rect2(0, 0, 256, FIELD_BOTTOM), black)
		drawCentered(HERO_LOSE, heroCenterX(), 174)
		if step > 90:
			drawCentered(LOSE_ART, 120.0, 120)


## 原版是 HCENTER|TOP：水平居中、顶边对齐 y
func drawCentered(texture: Texture2D, centerX: float, top: float) -> void:
	var size: Vector2 = texture.get_size()
	draw_texture(texture, Vector2(centerX - size.x * 0.5, top))


# ---- Godot 内置虚函数放最后

func _physics_process(delta: float) -> void:
	if mode == Mode.None:
		return
	if holding:
		holdAcc += delta
		if holdAcc >= HOLD_SECONDS:
			finish()
		return
	stepAcc += delta
	while stepAcc >= FRAME_SECONDS:
		stepAcc -= FRAME_SECONDS
		advanceStep()
		if mode == Mode.None:
			return
