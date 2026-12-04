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

## 两种小怪外观，每场战斗随机挑一种（原版 `GameScreen.java:424-436` 的 get_random(2)）
const ENEMY_FRAMES: Array[SpriteFrames] = [
	preload("res://assets/frames/enemy_frames.tres"),
	preload("res://assets/frames/enemy2_frames.tres"),
]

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
## 死后的"倒地帧"保留多久才真正消失（原版 dis_count 从 -1 数到 -10，`GameScreen.java:1386-1399`）
const DEATH_TICKS: int = 10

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
## > 0 表示已经死了但尸体还在（打完这一场要等它消失）
var deathTicks: int = 0
var moveState: MoveState = MoveState.Idle
var stateTicks: int = 0
var moveDir: int = 0

@onready var sprite: AnimatedSprite2D = $sprite
@onready var statusIcon: AnimatedSprite2D = $statusIcon
@onready var barBg: ColorRect = $barBg
@onready var barFill: ColorRect = $barFill


func _ready() -> void:
	# 换帧/换动作时重算锚点：各帧高度不同（32 / 24 / 30），否则倒地帧会往下坠
	sprite.frame_changed.connect(updateAnchor)
	sprite.animation_changed.connect(updateAnchor)


# ---- 生成

## 换小怪外观（0/1）；Boss 不受影响
func useSkin(skin: int) -> void:
	if isBoss:
		return
	sprite.sprite_frames = ENEMY_FRAMES[clampi(skin, 0, ENEMY_FRAMES.size() - 1)]
	updateAnchor()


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
## 当前帧的高度（换帧/换动作时用来重算 y）
func frameHeight() -> float:
	if sprite.sprite_frames == null:
		return 32.0
	var texture: Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if texture == null:
		return 32.0
	return float(texture.get_height())


## 原版敌人也是 HCENTER|TOP：x 按列居中，y 把"顶点"钉在行首。
## 各帧高度不同（32 / 24 / 30），换帧时必须重算 y，否则倒地帧会往下坠。
func barTopY() -> float:
	# 原版血条顶边 (e_y*5 + 5)*2 和精灵顶边 (e_y*5 + 5)*2 是**同一个 y**，即"精灵顶"
	return -frameHeight() * 0.5


## 血条几何（`GameScreen.java:825/832`）：小怪 x=列中心+16、Boss +24，宽 6 高 30
func updateBarRect() -> void:
	var barX: float = 24.0 if isBoss else 16.0
	var top: float = barTopY()
	barBg.offset_left = barX
	barBg.offset_right = barX + 6.0
	barBg.offset_top = top
	barBg.offset_bottom = top + BAR_HEIGHT
	barFill.offset_left = barX
	barFill.offset_right = barX + 6.0
	barFill.offset_top = top
	refreshBarFill()


## 原版是"红底 + 深灰从上往下盖"，盖掉的部分 = 已损失的血
func refreshBarFill() -> void:
	var ratio: float = float(maxi(hp, 0)) / float(maxi(maxHp, 1))
	barFill.offset_bottom = barTopY() + BAR_HEIGHT * (1.0 - ratio)


func updateAnchor() -> void:
	var data: BalanceData = Db.balance
	var offsetY: int = 0 if isBoss else data.enemyRowOffset
	position = Vector2(float(col) * data.columnWidth,
		row * data.columnWidth + offsetY + frameHeight() * 0.5)
	updateBarRect()
	# 原版状态图标 HCENTER|TOP，贴顶在 `(e_y * 5 + 1) * 2` = 精灵顶端；
	# 精灵居中后要换算成中心：-图形高/2 + 图标高/2
	var iconHeight: float = 16.0
	var iconTexture: Texture2D = statusIcon.sprite_frames.get_frame_texture(
		statusIcon.animation, 0) if statusIcon.sprite_frames != null else null
	if iconTexture != null:
		iconHeight = float(iconTexture.get_height())
	# 原版状态图标贴顶在 (e_y*5 + 1)*2 = 精灵顶 - 8
	statusIcon.position = Vector2(0, -frameHeight() * 0.5 - 8.0 + iconHeight * 0.5)


func reposition() -> void:
	updateAnchor()


# ---- 状态

func isFrozen() -> bool:
	return status == "frozen"


func applyStatus(kind: String, durationTicks: int, interruptMove: bool = false) -> void:
	if not alive or kind.is_empty():
		return
	status = kind
	statusTicks = durationTicks
	accurate = kind != "groggy"
	# 原版：普通冰球（wp 3）和全屏必杀会把 e_move_dir 清 0；普通懵球（wp 1/4）不会
	if interruptMove:
		moveState = MoveState.Idle
		stateTicks = 0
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
			# 原版 Boss 在 dir=22/24/…/30 时走，即第 1、3、5、7、9 个 tick；
			# 小怪在 -24/-27/-30（原版右移）走，即第 3、6、9 个 tick。
			var phase: int = 1 if isBoss else 0
			if stateTicks % step == phase:
				shift(moveDir, 0)
			if stateTicks >= HORIZ_TICKS:
				toCooldown()
		MoveState.Vert:
			# 原版 e_move 的 11..14：第 1、3 个 tick 各走一格（12、14），共 2 行
			if stateTicks == 1 or stateTicks == 3:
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
		deathTicks = DEATH_TICKS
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
	refreshBarFill()


func playAnimation(animName: StringName) -> void:
	if sprite.animation != animName:
		sprite.play(animName)


func setBarVisible(visibleNow: bool) -> void:
	barBg.visible = visibleNow
	barFill.visible = visibleNow and float(maxi(hp, 0)) / float(maxHp) < 1.0


## 死亡倒地帧的倒计时；返回 true 表示这一 tick 刚消失
func tickDeath() -> bool:
	if deathTicks <= 0:
		return false
	deathTicks -= 1
	if deathTicks == 0:
		visible = false
		return true
	return false


func isVanishing() -> bool:
	return deathTicks > 0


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
