class_name Enemy
extends Node2D
## 小怪 / Boss 的共用实现。
##
## 差别只有四件事：贴图（4 种 Boss 的 SpriteFrames）、站位（Boss 固定在 bossRow）、
## 移动（Boss 只横移、冷却更短）、受击规则（Boss 有弱点窗口，见 Combat.hitsBoss）。
## 其余（血条、状态、死亡、待机抖动）完全一样，所以合成一个类。
##
## 动画全部配在 `assets/frames/*_frames.tres` 里（idle / throw / dead），
## 脚本只调 `sprite.play()`，不再在代码里管理贴图。
##
## 原版对应：GameScreen.java 的 e_* / e_boss_* 两组字段 + e_move_ai / e_move / boss_move。

signal died(enemy: Enemy)

enum MoveState {
	Idle,       ## 等 battle 下发命令
	Pause,      ## 原地停顿
	Horiz,      ## 横移
	Vert,       ## 纵移
	Cooldown,   ## 动作后的冷却
}

const BOSS_FRAMES: Array[SpriteFrames] = [
	preload("res://assets/frames/boss1_frames.tres"),
	preload("res://assets/frames/boss2_frames.tres"),
	preload("res://assets/frames/boss3_frames.tres"),
	preload("res://assets/frames/boss4_frames.tres"),
]

const BAR_HEIGHT: float = 30.0
## 原版 tick 的时值（doc/03 §3.1）
const PAUSE_TICKS: int = 7
const HORIZ_TICKS: int = 10
const VERT_TICKS: int = 3
const COOLDOWN_ENEMY_TICKS: int = 20
const COOLDOWN_BOSS_TICKS: int = 15
## 小怪横移每 3 tick 一格、Boss 每 2 tick 一格
const ENEMY_STEP_TICKS: int = 3
const BOSS_STEP_TICKS: int = 2
## 出手后摆 3 tick 投掷姿势（原版 e_idx = 3 + dis_count 1→4）
const THROW_TICKS: int = 3

var col: int = 0
var row: int = 0
var hp: int = 30
var maxHp: int = 30
var alive: bool = true
var isBoss: bool = false
var bossId: int = 0
var fireTick: int = 0
## 原版 e_lv >= 2 时为 true；被"懵"后变 false（瞄准退化成乱飘）
var accurate: bool = true
## "" / "groggy" / "frozen"
var status: String = ""
var statusTicks: int = 0

var barTime: float = 0.0
var throwTicks: int = 0
var moveState: MoveState = MoveState.Idle
var stateTicks: int = 0
var moveDir: int = 0

@onready var sprite: AnimatedSprite2D = $sprite
@onready var statusIcon: AnimatedSprite2D = $statusIcon
@onready var barBg: ColorRect = $barBg
@onready var barFill: ColorRect = $barFill


# ---- 生成

func setup(startCol: int, startRow: int, startHp: int, startFireTick: int) -> void:
	isBoss = false
	place(startCol, startRow, startHp)
	fireTick = startFireTick


func setupBoss(newBossId: int, startHp: int) -> void:
	isBoss = true
	bossId = newBossId
	sprite.sprite_frames = BOSS_FRAMES[clampi(newBossId - 1, 0, BOSS_FRAMES.size() - 1)]
	place(10, Db.balance.bossRow, startHp)
	fireTick = 2


func place(startCol: int, startRow: int, startHp: int) -> void:
	col = startCol
	row = startRow
	hp = startHp
	maxHp = startHp
	reposition()
	refresh()
	setBarVisible(false)


## Boss 的绘制 y 是 row*10（没有 +enemyRowOffset），原版 :1079
func reposition() -> void:
	var data: BalanceData = Db.balance
	var offsetY: int = 0 if isBoss else data.enemyRowOffset
	position = Vector2(col * data.columnWidth, row * data.columnWidth + offsetY)
	statusIcon.position = Vector2(0, -8)


# ---- 状态

func isFrozen() -> bool:
	return status == "frozen"


func applyStatus(kind: String, durationTicks: int) -> void:
	if not alive or kind.is_empty():
		return
	status = kind
	statusTicks = durationTicks
	accurate = kind != "groggy"
	refreshStatusIcon()


func tickStatus() -> void:
	if statusTicks <= 0:
		return
	statusTicks -= 1
	if statusTicks == 0:
		status = ""
		accurate = true
		refreshStatusIcon()


func refreshStatusIcon() -> void:
	statusIcon.visible = alive and not status.is_empty()
	if status == "groggy":
		statusIcon.play(&"groggy")
	elif status == "frozen":
		statusIcon.play(&"frozen")


# ---- 移动（原版 e_move_*），命令由 battle 下发

func commandPause() -> void:
	if moveState != MoveState.Idle:
		return
	moveState = MoveState.Pause
	stateTicks = 0


func commandMoveH(direction: int) -> void:
	if moveState != MoveState.Idle:
		return
	moveState = MoveState.Horiz
	moveDir = direction
	stateTicks = 0


func commandMoveV(direction: int) -> void:
	if moveState != MoveState.Idle:
		return
	moveState = MoveState.Vert
	moveDir = direction
	stateTicks = 0


## 是否已经走完一个"移动 + 冷却"周期，可以重新决策
func wantsDecision() -> bool:
	return moveState == MoveState.Idle


func tickMove() -> void:
	stateTicks += 1
	match moveState:
		MoveState.Pause:
			if stateTicks >= PAUSE_TICKS:
				toCooldown()
		MoveState.Horiz:
			var step: int = BOSS_STEP_TICKS if isBoss else ENEMY_STEP_TICKS
			if stateTicks % step == 0:
				shift(moveDir, 0)
			if stateTicks >= HORIZ_TICKS:
				toCooldown()
		MoveState.Vert:
			if stateTicks % 2 == 0:
				shift(0, moveDir)
			if stateTicks >= VERT_TICKS:
				toCooldown()
		MoveState.Cooldown:
			var cooldown: int = COOLDOWN_BOSS_TICKS if isBoss else COOLDOWN_ENEMY_TICKS
			if stateTicks >= cooldown:
				moveState = MoveState.Idle
				stateTicks = 0
		_:
			pass


func toCooldown() -> void:
	moveState = MoveState.Cooldown
	stateTicks = 0


func shift(deltaCol: int, deltaRow: int) -> void:
	var data: BalanceData = Db.balance
	col = clampi(col + deltaCol, data.enemyColumnMin, data.enemyColumnMax)
	if not isBoss:
		row = clampi(row + deltaRow, data.enemyRowMin, data.enemyRowMax)
	reposition()


# ---- 受击 / 死亡

func takeDamage(amount: int) -> void:
	if not alive:
		return
	hp -= amount
	if hp <= 0:
		hp = 0
		alive = false
		status = ""
		statusTicks = 0
		refresh()
		refreshStatusIcon()
		setBarVisible(false)
		died.emit(self)
		return
	refresh()
	# 原版血条只在命中后的几帧出现（:822-838），这里放宽到 0.6 秒
	barTime = 0.6
	setBarVisible(true)
	flash()


func refresh() -> void:
	playAnimation(&"idle" if alive else &"dead")
	var ratio: float = float(maxi(hp, 0)) / float(maxHp)
	barFill.offset_bottom = BAR_HEIGHT * (1.0 - ratio)


func playAnimation(animName: StringName) -> void:
	if sprite.animation != animName:
		sprite.play(animName)


func setBarVisible(visibleNow: bool) -> void:
	barBg.visible = visibleNow
	barFill.visible = visibleNow and float(maxi(hp, 0)) / float(maxHp) < 1.0


func playThrow() -> void:
	throwTicks = THROW_TICKS
	playAnimation(&"throw")


## 投掷姿势结束后回到待机；待机抖动由 idle 动画自己循环
func tickIdle() -> void:
	if not alive or throwTicks <= 0:
		return
	throwTicks -= 1
	if throwTicks == 0:
		refresh()


func flash() -> void:
	sprite.modulate = Color(1.0, 0.7, 0.7)
	var tween: Tween = create_tween()
	tween.tween_property(sprite, "modulate", Color.WHITE, Db.balance.hitFlashSeconds)


# ---- Godot 内置虚函数放最后

func _physics_process(delta: float) -> void:
	if barTime > 0.0:
		barTime -= delta
		if barTime <= 0.0:
			setBarVisible(false)
