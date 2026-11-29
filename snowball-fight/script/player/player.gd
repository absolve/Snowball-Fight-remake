class_name Player
extends Node2D
## 玩家角色：移动 / 蓄力 / 投掷 / 血量 / 魔力 / 附魔 / 状态 / 动画。
##
## 自己跑原版 tick（10 Hz），battle 只负责：接 [signal threw] 生成雪球、
## 调 [method takeHit] 扣血、读状态刷 HUD。玩家不知道敌人和关卡的存在。
##
## 动画配在 `assets/frames/player_frames.tres`：
## idle / step / charge / throw / win / lose。

## 投出一颗雪球（battle 据此生成弹体）
signal threw(real: int, weaponId: int)
## 血量归零
signal died

## 状态图标的"贴顶"坐标（原版绝对值）
const STATUS_GROGGY_TOP: float = 148.0
const STATUS_FROZEN_TOP: float = 166.0
const MOVE_COOLDOWN_TICKS: int = 2
const THROW_POSE_TICKS: int = 4
const START_COL: int = 12
## 被冰/懵的持续（原版 20 tick）
const STATUS_TICKS: int = 20

var col: int = START_COL
var hp: int = 0
var mana: int = 0
## 0 = 普通雪球，1..4 = 已附魔
var weapon: int = 0
## "" / "groggy" / "frozen"
var status: String = ""
var statusTicks: int = 0
var charging: bool = false
var charge: float = 0.0
## false = 战斗暂停（道具菜单 / 结算），不接受输入也不再推进
var active: bool = true

var moveCooldown: int = 0
var stepTicks: int = 0
var throwPose: int = 0
var tickAcc: float = 0.0
## 一个逻辑 tick 的秒数，由 Settings 的 Speed 档位决定
var tickSeconds: float = Settings.BASE_TICK
## 结算姿势：&"" / &"win" / &"lose"
var resultPose: StringName = &""

@onready var sprite: AnimatedSprite2D = $sprite
@onready var statusIcon: AnimatedSprite2D = $statusIcon


func _ready() -> void:
	reset()


# ---- 初始化

func reset() -> void:
	hp = Db.balance.heroHp
	mana = 0
	weapon = 0
	status = ""
	statusTicks = 0
	charging = false
	charge = 0.0
	resultPose = &""
	active = true
	tickSeconds = Settings.tickSeconds()
	moveCooldown = 0
	stepTicks = 0
	throwPose = 0
	placeAt(START_COL)
	playAnimation(&"idle")
	refreshStatusIcon()


func placeAt(newCol: int) -> void:
	var data: BalanceData = Db.balance
	col = clampi(newCol, data.heroColumnMin, data.heroColumnMax)
	# 原版是 HCENTER|TOP：列中心对齐 col*10；贴图 48 高，所以中心在 top+24
	position = Vector2(col * data.columnWidth, data.heroY + 24.0)


func isFrozen() -> bool:
	return status == "frozen"


# ---- 投掷

func startCharge() -> void:
	if charging or isFrozen() or not active:
		return
	charging = true
	charge = 0.0


func releaseCharge() -> void:
	if not charging:
		return
	# 原版 real == 0 时按不动（`real_snow_pw > 0` 才 make_attack），继续蓄力
	var real: int = Combat.chargeToReal(charge)
	if real <= 0:
		return
	charging = false
	charge = 0.0
	throwPose = THROW_POSE_TICKS
	threw.emit(real, weapon)


# ---- 受击 / 资源

func takeHit(damage: int, statusName: String) -> void:
	if hp <= 0:
		return
	hp = maxi(0, hp - damage)
	if not statusName.is_empty():
		status = statusName
		statusTicks = STATUS_TICKS
		refreshStatusIcon()
	if hp <= 0:
		died.emit()


func heal(fraction: float) -> void:
	if fraction <= 0.0:
		return
	var maxHealth: int = Db.balance.heroHp
	hp = mini(maxHealth, hp + int(maxHealth * fraction))


func addMana(amount: int) -> void:
	mana = mini(mana + amount, Db.balance.manaMax)


func equipWeapon(itemId: int) -> void:
	weapon = itemId


func consumeWeapon() -> void:
	weapon = 0


func clearStatus() -> void:
	status = ""
	statusTicks = 0
	refreshStatusIcon()


func spendMana() -> void:
	mana = 0


func setResult(didWin: bool) -> void:
	active = false
	charging = false
	charge = 0.0
	# 战斗结束了，身上的冰/懵不该留在结算画面上
	clearStatus()
	resultPose = &"win" if didWin else &"lose"
	updateAnimation()


# ---- 表现

func playAnimation(animName: StringName) -> void:
	if sprite.animation != animName:
		sprite.play(animName)


func updateAnimation() -> void:
	if not resultPose.is_empty():
		playAnimation(resultPose)
	elif throwPose > 0:
		playAnimation(&"throw")
	elif charging:
		playAnimation(&"charge")
	elif stepTicks > 0:
		playAnimation(&"step")
	else:
		playAnimation(&"idle")


## 原版状态图标是 HCENTER|TOP：hyo0（懵）贴顶 y=148、hyo1（冰）y=166
## （`GameScreen.java:773-775`）。精灵已改成居中，所以要把"顶"换算成中心。
func statusIconY(topY: float, animName: StringName) -> float:
	var height: float = 16.0
	var texture: Texture2D = statusIcon.sprite_frames.get_frame_texture(animName, 0)
	if texture != null:
		height = float(texture.get_height())
	return topY - position.y + height * 0.5


func refreshStatusIcon() -> void:
	statusIcon.visible = not status.is_empty()
	if status == "groggy":
		statusIcon.play(&"groggy")
		statusIcon.position = Vector2(0, statusIconY(STATUS_GROGGY_TOP, &"groggy"))
	elif status == "frozen":
		statusIcon.play(&"frozen")
		statusIcon.position = Vector2(0, statusIconY(STATUS_FROZEN_TOP, &"frozen"))


# ---- 每个原版 tick 推进一次

func tick() -> void:
	if not active:
		return
	moveCooldown = maxi(0, moveCooldown - 1)
	stepTicks = maxi(0, stepTicks - 1)
	throwPose = maxi(0, throwPose - 1)
	tickStatus()
	tickMove()
	updateAnimation()


func tickStatus() -> void:
	if statusTicks <= 0:
		return
	statusTicks -= 1
	if statusTicks == 0:
		clearStatus()


func tickMove() -> void:
	if moveCooldown > 0 or isFrozen():
		return
	var direction: int = 0
	if Input.is_action_pressed("move_right"):
		direction += 1
	if Input.is_action_pressed("move_left"):
		direction -= 1
	if direction == 0:
		return
	var data: BalanceData = Db.balance
	var targetCol: int = clampi(col + direction, data.heroColumnMin, data.heroColumnMax)
	if targetCol == col:
		return
	col = targetCol
	moveCooldown = MOVE_COOLDOWN_TICKS
	stepTicks = MOVE_COOLDOWN_TICKS
	placeAt(col)


## 原版是**两次按键**（`GameScreen.java:2288-2297`）：
## 第一次按下开始蓄力（之后自己涨，不用按住），再按一次才投出；
## 还没蓄到第 1 档时按不动，会继续蓄。
func handleThrowInput() -> void:
	if not Input.is_action_just_pressed("throw"):
		return
	if charging:
		releaseCharge()
	else:
		startCharge()


# ---- Godot 内置虚函数放最后

func _physics_process(delta: float) -> void:
	if not active:
		return
	# 按下/松开在 60 Hz 里收，避免 10 Hz tick 漏掉快速点击
	handleThrowInput()
	if charging:
		# 原版蓄力是按 tick 涨的（每 tick snow_pw++，22 tick 蓄满），
		# 所以 Speed 档位一变，蓄力快慢要跟着变，否则快档下敌人变快了、蓄力却没变。
		var rate: float = Settings.BASE_TICK / maxf(tickSeconds, 0.001)
		charge = minf(charge + delta * rate, Db.balance.chargeFullSeconds)
	tickAcc += delta
	while tickAcc >= tickSeconds:
		tickAcc -= tickSeconds
		tick()
