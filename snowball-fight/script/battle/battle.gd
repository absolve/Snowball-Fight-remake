extends Node2D
## 战斗场景主控。
##
## 逻辑按**原版 tick** 推进（基准 10 Hz，档位由 [Settings] 的 Speed 决定）：
## 所有 AI 时序、状态时长、开火节拍都直接照抄 doc/02 §7 的 tick 数。
##
## 分工：玩家状态与动画在 [Player]，单个敌人/Boss 在 [Enemy]，
## 结束过场在 [BattleCutscene]。本类只做编排：关卡、刷怪、雪球结算、
## 道具、特殊攻击、暂停菜单、HUD、胜负。
##
## 数值来自 Db，文字走 tr()。
##
## 操作：A/D 移动 · 空格蓄力（按两次第一下蓄力、第二下投出）· ↓ 特殊攻击 ·
##       3 道具 · Esc 暂停 · R 重开 · F2 语言

## V 手势相对玩家左上角的偏移（原版 `(h_x*5+8)*2, 174`）
const HAND_OFFSET_X: float = 34.0
const HAND_OFFSET_Y: float = 22.0

const SHADOW: Texture2D = preload("res://assets/sprites/shadow0.png")
const FX_HIT: Texture2D = preload("res://assets/sprites/bbang1.png")
const FX_MISS: Texture2D = preload("res://assets/sprites/pok.png")
const FX_EXPLODE: Texture2D = preload("res://assets/sprites/effect1.png")
const FX_HURT: Texture2D = preload("res://assets/sprites/h_bbang.png")

## 必杀过场（原版 screen 8 → screen 9，doc/08 §4）
const SPECIAL_ART: Array[Texture2D] = [
	preload("res://assets/sprites/special0.png"),
	preload("res://assets/sprites/special1.png"),
	preload("res://assets/sprites/special2.png"),
]
const SPECIAL_SP: Array[Texture2D] = [
	preload("res://assets/sprites/sp1.png"),
	preload("res://assets/sprites/sp2.png"),
	preload("res://assets/sprites/sp3.png"),
]

const ENEMY_SCENE: PackedScene = preload("res://scene/battle/enemy.tscn")
const VILLAGE_SCENE: String = "res://scene/village/village.tscn"
const TITLE_SCENE: String = "res://scene/boot/title.tscn"

@export var defaultStageId: int = 13

## 开发用：[ / ] 切换关卡时记住选择
static var stageOverride: int = 0

enum Phase { Play, Clear, Defeat }

# ---- 关卡
var stageData: StageData = null
var schoolData: SchoolData = null
var stageId: int = 0
var phase: Phase = Phase.Play
## 一个逻辑 tick 的秒数（由 Speed 档位决定）
var tickSeconds: float = Settings.BASE_TICK

# ---- 背包（5 格，{} = 空；与 Game 共享同一个 Array）
var bag: Array = []
## 0 = 关闭，1..5 = 选中的槽位
var itemMode: int = 0

# ---- 时钟与实体
var tickCount: int = 0
var cycle: int = 21
var enemies: Array[Enemy] = []
var boss: Enemy = null
var shots: Array[Dictionary] = []
var enemyShots: Array[Dictionary] = []

# ---- 界面状态
var pauseMode: bool = false
## 1..5 = Resume / MainMenu / Sound / Instructions / Quit
var pauseIndex: int = 1
var helpVisible: bool = false
## 领奖画面（原版 screen 300）：Good Job / Acquired / Gold / press any key
var rewardVisible: bool = false
var rewardTimer: float = 0.0
## 通关图（原版 screen 1000）：打完 44 关先出这张，按键后才进领奖画面
var allClearVisible: bool = false
## 必杀过场：0 = 不在过场，1 = 原版 screen 8（蓝色横幅），2 = screen 9（白底 + sp 滑入）
var specialActive: bool = false
var specialStage: int = 0
var specialStep: int = 0
var specialTier: int = 0
## 过场用独立时钟：总时长 fixed 为 balance.specialCutsceneSeconds（96 帧），
## 不跟 Speed 档位缩放，否则慢档下会拖到 20 秒。
var specialAcc: float = 0.0
var specialStepSeconds: float = 0.1

# ---- 内部状态
var tickAcc: float = 0.0
var lastLocale: String = ""
var msgTime: float = 0.0
var msgSticky: bool = false
var gold: int = 0
var exiting: bool = false
var won: bool = false
## 这一场用哪种小怪外观（原版每场随机 0/1）
var enemySkin: int = 0
var sceneChanged: bool = false

@onready var hud: CanvasLayer = $hud
@onready var player: Player = $field/player
@onready var enemiesRoot: Node2D = $field/enemies
@onready var projectiles: Node2D = $field/projectiles
@onready var cutscene: BattleCutscene = $cutscene
@onready var stageIntro: StageIntro = $stageIntro
@onready var heroHpFill: ColorRect = $hud/heroHpFill
@onready var manaBar: ColorRect = $hud/manaBar
@onready var manaTiers: Array[ColorRect] = [$hud/manaTier0, $hud/manaTier1, $hud/manaTier2]
@onready var weaponIcon: Sprite2D = $hud/weaponIcon
@onready var slotFrames: SlotFrames = $hud/slotFrames
@onready var chargeBar: ChargeBar = $hud/chargeBar
@onready var messageBg: ColorRect = $hud/messageBg
@onready var messageLabel: Label = $hud/messageLabel
@onready var pauseRoot: Node2D = $hud/pause
@onready var pauseRows: Array[Label] = [
	$hud/pause/row1, $hud/pause/row2, $hud/pause/row3, $hud/pause/row4, $hud/pause/row5,
]
@onready var pauseCursor: Sprite2D = $hud/pause/cursor
@onready var soundOnLabel: Label = $hud/pause/soundOn
@onready var soundOffLabel: Label = $hud/pause/soundOff
@onready var helpRoot: Node2D = $hud/help
@onready var helpTitle: Label = $hud/help/titleLabel
@onready var helpBody: Label = $hud/help/bodyLabel
@onready var helpHint: Label = $hud/help/hintLabel
@onready var rewardRoot: Node2D = $hud/reward
@onready var rewardTitle: Label = $hud/reward/titleLabel
@onready var rewardAcquired: Label = $hud/reward/acquiredLabel
@onready var rewardGoldName: Label = $hud/reward/goldNameLabel
@onready var rewardGoldValue: Label = $hud/reward/goldValueLabel
@onready var rewardHint: Label = $hud/reward/hintLabel
@onready var rewardClick: Control = $hud/reward/clickArea
@onready var allClearRoot: Node2D = $hud/allClear
@onready var allClearClick: Control = $hud/allClear/clickArea
@onready var specialRoot: Node2D = $hud/specialCutscene
@onready var specialWhite: ColorRect = $hud/specialCutscene/white
@onready var specialBar: ColorRect = $hud/specialCutscene/bar
@onready var specialSnapshot: Node2D = $hud/specialCutscene/snapshot
@onready var specialArt: Array[Sprite2D] = [
	$hud/specialCutscene/art0, $hud/specialCutscene/art1, $hud/specialCutscene/art2,
]
@onready var specialSp: Sprite2D = $hud/specialCutscene/sp
@onready var specialHero: Sprite2D = $hud/specialCutscene/hero
@onready var itemIcons: Array[Sprite2D] = [
	$hud/itemIcon0, $hud/itemIcon1, $hud/itemIcon2, $hud/itemIcon3, $hud/itemIcon4,
]
@onready var slotHits: Array[Control] = [
	$hud/slotHit0, $hud/slotHit1, $hud/slotHit2, $hud/slotHit3, $hud/slotHit4,
]


func _ready() -> void:
	if stageOverride > 0:
		stageId = stageOverride
	elif Game.pendingStage > 0:
		stageId = Game.pendingStage
	else:
		stageId = defaultStageId
	stageData = Db.stage(stageId)
	if stageData == null:
		push_error("[Battle] 找不到关卡 %d" % stageId)
		stageId = Db.balance.firstStage
		stageData = Db.stage(stageId)
	schoolData = Db.school(stageData.school)

	tickSeconds = Settings.tickSeconds()
	player.tickSeconds = tickSeconds
	# 魔力与背包跨战斗保留，状态放在 Game 里（原版也是这个行为）
	player.mana = Game.mana
	bag = Game.bag
	player.threw.connect(onPlayerThrew)
	player.died.connect(onPlayerDied)
	cutscene.finished.connect(onCutsceneFinished)
	cutscene.bannerShown.connect(onBannerShown)

	for index in slotHits.size():
		slotHits[index].gui_input.connect(onSlotClicked.bind(index))
	rewardClick.gui_input.connect(onRewardClicked)
	allClearClick.gui_input.connect(onAllClearClicked)

	enemySkin = randi() % 2
	spawnEnemies()
	for index in specialArt.size():
		specialArt[index].texture = SPECIAL_ART[index]
	# 原版开局先拼一屏「STAGE N」（state == 2），这期间不能操作
	stageIntro.play(stageData.index)
	player.active = false
	refreshText()
	refreshHud()


# ---- 战斗流程

func tick() -> void:
	# 开局拼字动画期间战斗逻辑不推进（原版 state == 2 时游戏循环直接 continue）
	if not stageIntro.isDone():
		if stageIntro.advance():
			player.active = itemMode == 0
		return

	tickCount += 1
	tickEnemies()
	tickBoss()
	tickShots()
	tickEnemyShots()

	if tickCount >= cycle:
		tickCount = 0

	checkBattleEnd()


# ---- 敌人

func spawnEnemies() -> void:
	var data: BalanceData = Db.balance
	for enemy in enemies:
		enemy.queue_free()
	enemies.clear()
	if boss != null:
		boss.queue_free()
	boss = null

	# 开火周期：2 怪 18 tick、3/4 怪 21 tick（doc/02 §5）。
	# 这里必须用**基准 tick**（0.1s）换算：fireTick 是 tick 数，不能随 Speed 档位漂移，
	# 否则慢档下 18 tick 的周期会缩到 8 tick，fireTick=17/20 的敌人永远轮不到开火。
	var cycleSeconds: float = data.fireCycleSmall if stageData.enemyCount == 2 \
		else data.fireCycleLarge
	cycle = int(round(cycleSeconds / data.tickSeconds))

	var fireTicks: Array[int] = [8, 17, 20, 4]
	for index in stageData.enemyCount:
		var enemy: Enemy = ENEMY_SCENE.instantiate()
		enemiesRoot.add_child(enemy)
		enemy.useSkin(enemySkin)
		match index:
			0:
				enemy.setup(3 + randi() % 3, 1 + randi() % 3, schoolData.enemyHp, fireTicks[0])
			1:
				enemy.setup(18 + randi() % 3, 1 + randi() % 3, schoolData.enemyHp, fireTicks[1])
			2:
				enemy.setup(13 + randi() % 3, 3 + randi() % 2, schoolData.enemyHp, fireTicks[2])
			_:
				enemy.setup(8, 5, schoolData.enemyHp, fireTicks[3])
		enemy.died.connect(onEnemyDied)
		enemies.append(enemy)

	if stageData.hasBoss():
		boss = ENEMY_SCENE.instantiate()
		enemiesRoot.add_child(boss)
		boss.setupBoss(stageData.bossId, stageData.bossHp)
		boss.died.connect(onEnemyDied)


func tickEnemies() -> void:
	var corpseGone: bool = false
	for index in enemies.size():
		var enemy: Enemy = enemies[index]
		if not enemy.alive:
			if enemy.tickDeath():
				corpseGone = true
			continue
		# 原版顺序：先判定开火（用移动前的列算瞄准），再跑移动状态机
		if not enemy.isFrozen() and tickCount == enemy.fireTick and randi() % 3 != 1:
			fireEnemyShot(enemy)
		if enemy.wantsDecision():
			# 原版 dir == 0：只有没被冻住才决策，决策这一 tick 不移动
			if not enemy.isFrozen():
				decideEnemyMove(enemy, index)
		else:
			# 上状态时 e_move_dir 已被清 0，冻结期间只停决策和开火，解冻后重新决策
			enemy.tickMove()
		enemy.tickIdle()
		# 原版状态倒计时在 draw_enemy 里，等于这一 tick 的逻辑全跑完才减
		enemy.tickStatus()
	if corpseGone:
		checkBattleEnd()


## 原版 e_move_ai 的决策表（doc/03 §3.2）
func decideEnemyMove(enemy: Enemy, index: int) -> void:
	var data: BalanceData = Db.balance
	var roll: int = randi() % 4
	var tooLeft: bool = enemy.col <= data.enemyColumnMin or (index == 1 and colOf(1) <= 9)
	var tooRight: bool = enemy.col >= data.enemyColumnMax or (index == 0 and colOf(0) >= 14)

	if tooLeft:
		if roll <= 1:
			enemy.commandMoveH(1)
		elif roll == 2:
			enemy.commandMoveV(1)
		else:
			enemy.commandMoveV(-1)
	elif tooRight:
		if roll <= 1:
			enemy.commandMoveH(-1)
		elif roll == 2:
			enemy.commandMoveV(1)
		else:
			enemy.commandMoveV(-1)
	elif enemy.row >= 6:
		if roll == 1 or roll == 2:
			enemy.commandMoveV(-1)
		elif roll == 0:
			enemy.commandMoveH(-1)
	else:
		match randi() % 8:
			0, 1:
				enemy.commandMoveH(-1)
			2, 3:
				enemy.commandMoveH(1)
			4:
				enemy.commandMoveV(-1)
			5:
				enemy.commandMoveV(1)
			_:
				enemy.commandPause()


func colOf(index: int) -> int:
	return enemies[index].col if index < enemies.size() else -99


func tickBoss() -> void:
	if boss == null:
		return
	if not boss.alive:
		if boss.tickDeath():
			checkBattleEnd()
		return
	# 原版 Boss 也是先开火、再跑移动状态机；决策 tick 只决策不移动
	if tickCount == boss.fireTick and randi() % 3 != 1:
		fireEnemyShot(boss)
	if boss.wantsDecision():
		decideBossMove()
	else:
		boss.tickMove()
	boss.tickIdle()
	boss.tickStatus()


func decideBossMove() -> void:
	var data: BalanceData = Db.balance
	if boss.col <= data.enemyColumnMin:
		boss.commandMoveH(1)
	elif boss.col >= data.enemyColumnMax:
		boss.commandMoveH(-1)
	else:
		var roll: int = randi() % 6
		if roll <= 1:
			boss.commandMoveH(-1)
		elif roll <= 3:
			boss.commandMoveH(1)
		else:
			boss.commandPause()


func fireEnemyShot(shooter: Enemy) -> void:
	var drift: int = Combat.aimDrift(player.col - shooter.col, shooter.accurate)
	var weaponId: int = 0
	if shooter.isBoss:
		if shooter.bossId >= 3:
			weaponId = 1 + randi() % 3
		elif randi() % 2 == 0:
			weaponId = 1 + randi() % 3
	elif shooter.accurate and randi() % 4 == 1:
		weaponId = 1 + randi() % 3

	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = Db.itemIcon(weaponId)
	projectiles.add_child(sprite)
	enemyShots.append({
		"sprite": sprite,
		"shadow": makeShadow(),
		"x": shooter.col * 5.0,      # 设计坐标：1 列 = 5（与原版一致）
		"row": float(shooter.row),
		"drift": drift,
		"gap": 0,
		"top": true,
		"weapon": weaponId,
	})
	shooter.playThrow()


func tickEnemyShots() -> void:
	for index in range(enemyShots.size() - 1, -1, -1):
		# checkPlayerHit 可能打死玩家 → 结算流程会把 enemyShots 整个清空
		if index >= enemyShots.size():
			continue
		var shot: Dictionary = enemyShots[index]
		shot.row = float(shot.row) + 1.0
		shot.x = float(shot.x) + int(shot.drift)
		# 原版 e_snow 的抛物线：gap 先 +2 到 10，再每 tick −1
		if int(shot.gap) < 10 and bool(shot.top):
			shot.gap = int(shot.gap) + 2
			if int(shot.gap) >= 10:
				shot.top = false
		else:
			shot.gap = maxi(0, int(shot.gap) - 1)
		var ball: Sprite2D = shot.sprite
		var ballPos: Vector2 = Vector2(float(shot.x) * 2.0,
			(float(shot.row) * 6.0 + 13.0 - float(shot.gap)) * 2.0)
		ball.position = ballPos
		var shadow: Sprite2D = shot.get("shadow")
		if shadow != null:
			# 原版：影子固定在 (e_snow_y*6+17)*2，和球之间隔 (4+gap)*2 像素
			shadow.position = Vector2(ballPos.x, (float(shot.row) * 6.0 + 17.0) * 2.0)

		var resolved: bool = false
		if float(shot.row) == 13.0:
			resolved = checkPlayerHit(shot)
		if resolved or float(shot.row) >= 16.0:
			if is_instance_valid(ball):
				ball.queue_free()
			freeShadow(shot)
			if index < enemyShots.size():
				enemyShots.remove_at(index)


## 返回 true 表示雪球已判定命中、应当移除
func checkPlayerHit(shot: Dictionary) -> bool:
	if player.hp <= 0:
		return false
	if not Combat.hitsHero(float(shot.x), player.col, int(shot.drift)):
		return false
	# 原版无敌时仍然播受伤音效 + 震动，只是不扣血、不上状态（GameScreen.java:1864）
	if Settings.invincible:
		Audio.play(Audio.Sfx.Hurt)
		if Settings.vibrationOn and OS.has_feature("mobile"):
			Input.vibrate_handheld(80)
		return true
	var info: Dictionary = Combat.enemyHit(int(shot.weapon), schoolData.enemyDamage)
	player.takeHit(int(info.damage), str(info.status))
	spawnFx(FX_HURT, Vector2(player.col * Db.balance.columnWidth, 156), 0.3)
	Audio.play(Audio.Sfx.Hurt)
	if Settings.vibrationOn and OS.has_feature("mobile"):
		Input.vibrate_handheld(80)
	return true


# ---- 英雄雪球

func onPlayerThrew(real: int, weaponId: int) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = Db.itemIcon(weaponId)
	projectiles.add_child(sprite)
	var shadow: Sprite2D = makeShadow()
	var shot: Dictionary = {
		"sprite": sprite,
		"shadow": shadow,
		"col": player.col,
		"row": 12.0,
		"lastRow": float(9 - real),
		# 原版 make_attack：抛物线顶点行；gap 先随上升 +3，越过顶点后再 -3
		"topRow": float(10 - real / 2) if real % 2 == 0 else float(9 - real / 2),
		"real": real,
		"weapon": weaponId,
		"gap": 3,
	}
	placeBall(shot)
	shots.append(shot)
	Audio.play(Audio.Sfx.Throw)


func tickShots() -> void:
	for index in range(shots.size() - 1, -1, -1):
		# resolveShot 可能打死最后一个敌人 → 结算流程会把 shots 整个清空
		if index >= shots.size():
			continue
		var shot: Dictionary = shots[index]
		shot.row = maxf(float(shot.row) - 1.0, float(shot.lastRow))
		# 原版：高于顶点行时 snow_gap += 3，低于顶点行时 -= 3（可以变负）
		if float(shot.row) > float(shot.topRow):
			shot.gap = int(shot.gap) + 3
		elif float(shot.row) < float(shot.topRow):
			shot.gap = int(shot.gap) - 3
		placeBall(shot)
		if float(shot.row) <= float(shot.lastRow):
			resolveShot(shot)
			var ball: Sprite2D = shot.sprite
			if is_instance_valid(ball):
				ball.queue_free()
			freeShadow(shot)
			if index < shots.size():
				shots.remove_at(index)


## 雪球底下的影子（原版 `imgShadow` = shadow0.png 14×8，绘制锚点是**中心**）
func makeShadow() -> Sprite2D:
	var shadow: Sprite2D = Sprite2D.new()
	shadow.texture = SHADOW
	projectiles.add_child(shadow)
	return shadow


func placeBall(shot: Dictionary) -> void:
	var ball: Sprite2D = shot.sprite
	var posX: float = int(shot.col) * Db.balance.columnWidth
	# 原版：影子在 (snow_y*7+4)*2，球在影子中心上方 snow_gap*2 像素
	var baseY: float = float(shot.row) * 14.0 + 8.0
	ball.position = Vector2(posX, baseY - float(shot.gap) * 2.0)
	var shadow: Sprite2D = shot.get("shadow")
	if shadow != null:
		shadow.position = Vector2(posX, baseY)


func resolveShot(shot: Dictionary) -> void:
	var data: BalanceData = Db.balance
	var weaponId: int = int(shot.weapon)
	var damage: int = Combat.shotDamage(weaponId, data.heroDamage)
	var statusInfo: Dictionary = Combat.shotStatus(weaponId)
	var real: int = int(shot.real)
	var shotCol: int = int(shot.col)
	# 附魔随这颗雪球结算掉（原版在 check_ppang 末尾清 wp）
	player.consumeWeapon()

	for enemy in enemies:
		if not enemy.alive:
			continue
		if Combat.hits(real, shotCol, enemy.col, enemy.row):
			player.mana = Combat.manaGain(player.mana)
			enemy.takeDamage(damage)
			if not str(statusInfo.status).is_empty():
				enemy.applyStatus(str(statusInfo.status), int(statusInfo.ticks),
					str(statusInfo.status) == "frozen")
			hitFx(enemy.position, weaponId)
			Audio.play(Audio.Sfx.Hit)
			return

	if boss != null and boss.alive:
		var result: Dictionary = Combat.hitsBoss(real, shotCol, boss.col)
		if bool(result.hit):
			player.mana = Combat.manaGain(player.mana)
			var total: int = Combat.bossShotDamage(weaponId, data.heroDamage)
			if bool(result.crit):
				total += data.bossCritBonus
			boss.takeDamage(total)
			hitFx(boss.position, weaponId)
			Audio.play(Audio.Sfx.Hit)
			return

	spawnFx(FX_MISS, Vector2(shotCol * data.columnWidth, float(shot.row) * 14.0 + 8.0), 0.3)


# ---- 道具

func openItemMenu() -> void:
	if not bagHasAny():
		showMessage(tr("MSG_NO_ITEM"))
		return
	player.charging = false
	player.charge = 0.0
	player.active = false
	itemMode = 1


func closeItemMenu() -> void:
	itemMode = 0
	player.active = true


func bagHasAny() -> bool:
	for entry in bag:
		if not entry.is_empty():
			return true
	return false


func useItem(slot: int) -> void:
	if slot < 0 or slot >= bag.size():
		return
	var entry: Dictionary = bag[slot]
	if entry.is_empty():
		return
	var itemData: ItemData = Db.item(int(entry.id))
	if itemData == null:
		return
	match itemData.kind:
		ItemData.Kind.Snowball:
			player.equipWeapon(itemData.id)
			entry.uses = int(entry.uses) - 1
			if int(entry.uses) <= 0:
				bag[slot] = {}
		ItemData.Kind.Heal:
			player.heal(itemData.healFraction)
			bag[slot] = {}
		ItemData.Kind.Mana:
			player.addMana(itemData.manaGain)
			bag[slot] = {}
		ItemData.Kind.Cure:
			player.heal(itemData.healFraction)
			if itemData.curesStatus:
				player.clearStatus()
			bag[slot] = {}
	Audio.play(Audio.Sfx.Item)
	showMessage(tr("ITEM_%d" % itemData.id))


# ---- 特殊攻击

func useSpecial() -> void:
	if specialActive:
		return
	var tier: int = Combat.specialTier(player.mana)
	if tier == 0:
		showMessage(tr("MSG_NO_MANA"))
		return
	# 原版 use_special：先切 screen 8，伤害要等 screen 9 第 46 tick 才结算
	specialTier = tier
	specialActive = true
	specialStage = 1
	specialStep = 1
	# 96 帧（50 + 46）铺满 specialCutsceneSeconds
	specialStepSeconds = maxf(0.02, Db.balance.specialCutsceneSeconds / 96.0)
	specialAcc = 0.0
	player.active = false
	player.charging = false
	player.charge = 0.0
	itemMode = 0
	messageBg.visible = false
	messageLabel.visible = false
	specialRoot.visible = true
	specialWhite.visible = false
	specialSnapshot.visible = false
	specialSp.visible = false
	specialHero.visible = false
	specialBar.visible = true
	updateSpecialArt()
	Audio.play(Audio.Sfx.Special)
	if Settings.vibrationOn and OS.has_feature("mobile"):
		Input.vibrate_handheld(260)


## 原版 screen 8 的逐帧摆位：只在指定 ani_step 画，中间帧是空屏（闪烁感）
func updateSpecialArt() -> void:
	var show_art: bool = specialStep <= 2 or specialStep == 8 or specialStep == 16 \
		or specialStep == 23 or specialStep == 30
	specialArt[0].visible = show_art
	specialArt[1].visible = show_art
	specialArt[2].visible = specialStep == 37

	var x: float = 88.0
	if specialStep >= 30:
		x = 110.0
	elif specialStep >= 23:
		x = 108.0
	elif specialStep >= 16:
		x = 102.0
	elif specialStep >= 8:
		x = 96.0
	specialArt[0].position = Vector2(88, 140)
	specialArt[1].position = Vector2(x, 178)
	specialArt[2].position = Vector2(116, 176)


func enterSpecialScreen9() -> void:
	specialBar.visible = false
	specialWhite.visible = true
	specialSnapshot.visible = true
	specialSp.visible = true
	specialHero.visible = true
	specialSp.texture = SPECIAL_SP[clampi(specialTier - 1, 0, 2)]
	buildSpecialSnapshot()
	updateSpecialSp()


## 白底上重画一遍敌人 / Boss / 敌球 / 英雄（原版 screen 9 的做法）
func buildSpecialSnapshot() -> void:
	for child in specialSnapshot.get_children():
		child.queue_free()
	for enemy in enemies:
		if not enemy.alive:
			continue
		var copy: Sprite2D = Sprite2D.new()
		copy.texture = enemy.sprite.sprite_frames.get_frame_texture(
			enemy.sprite.animation, enemy.sprite.frame)
		copy.position = enemy.position
		specialSnapshot.add_child(copy)
	if boss != null and boss.alive:
		var boss_copy: Sprite2D = Sprite2D.new()
		boss_copy.texture = boss.sprite.sprite_frames.get_frame_texture(
			boss.sprite.animation, boss.sprite.frame)
		boss_copy.position = boss.position
		specialSnapshot.add_child(boss_copy)
	for shot in enemyShots:
		var ball: Sprite2D = shot.get("sprite")
		if not is_instance_valid(ball):
			continue
		var ball_copy: Sprite2D = Sprite2D.new()
		ball_copy.texture = ball.texture
		ball_copy.position = ball.position
		specialSnapshot.add_child(ball_copy)
	specialHero.texture = player.sprite.sprite_frames.get_frame_texture(&"idle", 0)
	specialHero.position = player.position


func updateSpecialSp() -> void:
	var x: float = (158.0 - specialStep * 3.0) * 2.0
	var y: float = 0.0
	if specialTier >= 3:
		x = (168.0 - specialStep * 3.0) * 2.0
		y = 60.0
	specialSp.position = Vector2(x, y)


## 每个基准 tick 推进一步：screen 8 走 50 帧，screen 9 走 46 帧
func advanceSpecial() -> void:
	if specialStage == 1:
		specialStep += 1
		if specialStep >= 50:
			specialStage = 2
			specialStep = 0
			enterSpecialScreen9()
		else:
			updateSpecialArt()
		return
	if specialStage != 2:
		return
	specialStep += 1
	if specialStep >= 46:
		finishSpecial()
	else:
		updateSpecialSp()


func finishSpecial() -> void:
	specialActive = false
	specialStage = 0
	specialStep = 0
	specialRoot.visible = false
	for child in specialSnapshot.get_children():
		child.queue_free()

	var damage: int = Combat.shotDamage(player.weapon, Combat.specialDamage(specialTier))
	for enemy in enemies:
		if not enemy.alive:
			continue
		enemy.takeDamage(damage)
		if specialTier == 2:
			enemy.applyStatus("frozen", 65, true)
		elif specialTier == 3:
			enemy.applyStatus("groggy", 80, true)
		spawnFx(FX_EXPLODE, enemy.position, 0.35)
	if boss != null and boss.alive:
		boss.takeDamage(Combat.bossShotDamage(player.weapon, Combat.specialDamage(specialTier)))
		spawnFx(FX_EXPLODE, boss.position, 0.35)

	player.spendMana()
	player.active = phase == Phase.Play and itemMode == 0
	specialTier = 0
	refreshHud()


# ---- 暂停菜单（原版 screen 100）

func openPause() -> void:
	if pauseMode or helpVisible or exiting:
		return
	pauseMode = true
	pauseIndex = 1
	pauseRoot.visible = true
	player.active = false
	refreshPause()


func closePause() -> void:
	pauseMode = false
	pauseRoot.visible = false
	player.active = itemMode == 0 and phase == Phase.Play


func refreshPause() -> void:
	var names: Array[String] = [
		tr("PAUSE_RESUME"), tr("PAUSE_MAIN_MENU"), tr("PAUSE_SOUND"),
		tr("PAUSE_INSTRUCTIONS"), tr("PAUSE_QUIT"),
	]
	for index in pauseRows.size():
		pauseRows[index].text = "%d.%s" % [index + 1, names[index]]
	pauseCursor.position = Vector2(2.0, float(pauseIndex * 14 + 18) * 2.0)
	# 原版：开启的那半是蓝色，关掉的那半是灰色（GameScreen.java:996-1006）
	var active: Color = Color.BLUE
	var dim: Color = Color(0.5, 0.5, 0.5)
	soundOnLabel.modulate = active if Settings.soundOn else dim
	soundOffLabel.modulate = dim if Settings.soundOn else active
	soundOnLabel.text = "On/"
	soundOffLabel.text = "off" if Settings.soundOn else "OFF"


func pauseInput() -> void:
	if Input.is_action_just_pressed("ui_up"):
		pauseIndex = 5 if pauseIndex == 1 else pauseIndex - 1
		refreshPause()
	elif Input.is_action_just_pressed("ui_down"):
		pauseIndex = 1 if pauseIndex == 5 else pauseIndex + 1
		refreshPause()
	elif pauseIndex == 3 and Input.is_action_just_pressed("move_left"):
		Settings.setSound(true)
		refreshPause()
	elif pauseIndex == 3 and Input.is_action_just_pressed("move_right"):
		Settings.setSound(false)
		refreshPause()
	elif Input.is_action_just_pressed("ui_accept") or Input.is_action_just_pressed("throw"):
		confirmPause()
	elif Input.is_action_just_pressed("ui_cancel") or Input.is_action_just_pressed("back"):
		closePause()


func confirmPause() -> void:
	match pauseIndex:
		1:
			closePause()
		2:
			Game.skipBootIntro = true
			goScene(TITLE_SCENE)
		3:
			Settings.setSound(not Settings.soundOn)
			refreshPause()
		4:
			openHelp()
		5:
			get_tree().quit()


func openHelp() -> void:
	helpVisible = true
	pauseRoot.visible = false
	helpRoot.visible = true
	helpBody.text = "%s  ←→\n%s  ↓\n%s  SPACE\n%s  3" % [
		tr("INS_MOVE"), tr("INS_SPECIAL"), tr("INS_THROW"), tr("INS_ITEMS"),
	]
	helpTitle.text = tr("INS_CONTROLS")
	helpHint.text = tr("INS_SKIP")


func closeHelp() -> void:
	helpVisible = false
	helpRoot.visible = false
	pauseRoot.visible = pauseMode


# ---- 结束

func onEnemyDied(_deadEnemy: Enemy) -> void:
	checkBattleEnd()


func onPlayerDied() -> void:
	checkBattleEnd()


func checkBattleEnd() -> void:
	if phase != Phase.Play or cutscene.isPlaying():
		return
	if player.hp <= 0:
		phase = Phase.Defeat
		scheduleExit(false)
		return
	# 原版要等尸体帧放完（e_t_num 归零）才算赢，所以这里连"正在消失"也算没打完
	for enemy in enemies:
		if enemy.alive or enemy.isVanishing():
			return
	if boss != null and (boss.alive or boss.isVanishing()):
		return
	phase = Phase.Clear
	scheduleExit(true)


## 结算金币、推进关卡、存档，然后播过场
func scheduleExit(didWin: bool) -> void:
	if exiting:
		return
	exiting = true
	won = didWin
	Game.mana = player.mana
	gold = Game.finishBattle(didWin, stageId, Game.pendingAdvances)

	# 空中还没落地的雪球要清掉，否则会停在地面上
	clearProjectiles()
	player.setResult(didWin)
	# 这里不能调 closeItemMenu()：它会把 player.active 重新设回 true，
	# 过场期间按空格还能把雪球扔出来。直接收起菜单并保持玩家冻结。
	itemMode = 0
	player.active = false
	pauseMode = false
	pauseRoot.visible = false
	helpVisible = false
	helpRoot.visible = false
	# 原版过场不重画 HUD，但画布不擦，底部那条 HUD 会**留在画面上**；
	# 黑条/白框只覆盖上面 0..210 的战场，所以这里 HUD 保持可见。
	# 英雄由过场自己画（原版 screen 200 就是白底上重画一遍），场景里的玩家藏起来。
	player.visible = false
	cutscene.play(didWin, player.col)
	Audio.play(Audio.Sfx.Win if didWin else Audio.Sfx.Lose)


## 横幅出现的那一刻再补一次胜负音：
## 原版在过场开始就播（0.wav 4.07 秒），第 42 帧 VICTORY 横幅亮起时早就播完了，
## 所以结算的高潮是无声的。这里在横幅出现时重播，保证那一下有声音。
func onBannerShown() -> void:
	Audio.play(Audio.Sfx.Win if won else Audio.Sfx.Lose)


## 过场播完 → 原版 screen 300 的领奖画面，按任意键才回村庄；
## 如果是刚打通最后一关，先插一张 screen 1000 的通关图。
func onCutsceneFinished() -> void:
	hud.visible = true
	if bool(Game.lastResult.get("justCleared", false)):
		showAllClear()
	else:
		showReward()


func showAllClear() -> void:
	allClearVisible = true
	allClearRoot.visible = true
	player.visible = false


func showReward() -> void:
	allClearVisible = false
	allClearRoot.visible = false
	player.visible = true
	rewardVisible = true
	rewardTimer = 15.0
	rewardRoot.visible = true
	rewardTitle.text = tr("REWARD_GOOD_JOB") if won else tr("MSG_DEFEAT")
	rewardAcquired.text = tr("REWARD_ACQUIRED")
	rewardGoldName.text = tr("REWARD_GOLD_LABEL")
	rewardGoldValue.text = str(gold)
	rewardHint.text = tr("REWARD_PRESS")


func freeShadow(shot: Dictionary) -> void:
	var shadow: Sprite2D = shot.get("shadow")
	if shadow != null and is_instance_valid(shadow):
		shadow.queue_free()


func clearProjectiles() -> void:
	for shot in shots:
		var ball: Sprite2D = shot.sprite
		ball.queue_free()
		freeShadow(shot)
	shots.clear()
	for shot in enemyShots:
		var ball: Sprite2D = shot.sprite
		ball.queue_free()
		freeShadow(shot)
	enemyShots.clear()


func goVillage() -> void:
	rewardVisible = false
	goScene(VILLAGE_SCENE)


func goScene(path: String) -> void:
	if sceneChanged:
		return
	sceneChanged = true
	get_tree().change_scene_to_file(path)


# ---- 表现

func spawnFx(texture: Texture2D, at: Vector2, lifeSeconds: float = 0.22) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	sprite.centered = false
	sprite.position = at
	projectiles.add_child(sprite)
	var tween: Tween = create_tween()
	tween.tween_property(sprite, "modulate:a", 0.0, lifeSeconds)
	tween.tween_callback(sprite.queue_free)


func hitFx(at: Vector2, usedWeapon: int) -> void:
	spawnFx(FX_HIT, at + Vector2(0, 6))
	if usedWeapon == 2 or usedWeapon == 4:
		spawnFx(FX_EXPLODE, at + Vector2(-6, 2), 0.3)


func refreshHud() -> void:
	var data: BalanceData = Db.balance
	# 英雄 HP：红色铺满，灰色从顶部吃掉已失去的部分
	var ratio: float = float(player.hp) / float(data.heroHp)
	heroHpFill.offset_bottom = 230.0 + 24.0 * (1.0 - ratio)
	heroHpFill.visible = ratio < 1.0

	manaBar.offset_right = 126.0 + float(player.mana) * 2.0
	manaBar.visible = player.mana > 0
	# 三档魔力标记：达到门槛就变红（原版 draw_gauge，GameScreen.java:1435-1454）
	var tier: int = Combat.specialTier(player.mana)
	var unlit: Color = Color(0.294118, 0.698039, 0.85098)
	for index in manaTiers.size():
		manaTiers[index].color = Color.RED if index < tier else unlit

	for index in itemIcons.size():
		var icon: Sprite2D = itemIcons[index]
		if index < bag.size() and not bag[index].is_empty():
			icon.texture = Db.itemIcon(int(bag[index].id))
			icon.visible = true
		else:
			icon.visible = false

	weaponIcon.texture = Db.itemIcon(player.weapon)
	slotFrames.setMode(itemMode)

	# 蓄力条：按档位累积雪球标记，空档时清空
	var real: int = Combat.chargeToReal(player.charge)
	chargeBar.setLevel(real if player.charging else 0)


func showMessage(text: String, seconds: float = 1.6, sticky: bool = false) -> void:
	messageLabel.text = text
	messageLabel.visible = true
	messageBg.visible = true
	msgTime = seconds
	msgSticky = sticky


func refreshText() -> void:
	lastLocale = TranslationServer.get_locale()
	if pauseMode:
		refreshPause()


func cycleStage(direction: int) -> void:
	var index: int = Db.stageOrder.find(stageId)
	var total: int = Db.stageOrder.size()
	stageOverride = Db.stageOrder[(index + direction + total) % total]
	get_tree().reload_current_scene()


# ---- 鼠标点选

## 点背包格子 = 直接用那一格
func onRewardClicked(event: InputEvent) -> void:
	if rewardVisible and UiInput.isLeftClick(event):
		goVillage()


func onAllClearClicked(event: InputEvent) -> void:
	if allClearVisible and UiInput.isLeftClick(event):
		showReward()


func onSlotClicked(event: InputEvent, index: int) -> void:
	if specialActive or phase != Phase.Play or pauseMode or helpVisible \
			or not UiInput.isLeftClick(event):
		return
	useItem(index)
	if itemMode > 0:
		closeItemMenu()


func handleInput() -> void:
	if specialActive:
		return
	if pauseMode:
		pauseInput()
		return
	if helpVisible:
		if (Input.is_action_just_pressed("ui_accept")
				or Input.is_action_just_pressed("ui_cancel")
				or Input.is_action_just_pressed("back")):
			closeHelp()
		return
	if phase != Phase.Play or cutscene.isPlaying() or not stageIntro.isDone():
		return

	if itemMode > 0:
		if Input.is_action_just_pressed("move_left"):
			itemMode = maxi(1, itemMode - 1)
		elif Input.is_action_just_pressed("move_right"):
			itemMode = mini(Db.balance.bagSlots, itemMode + 1)
		elif Input.is_action_just_pressed("throw"):
			useItem(itemMode - 1)
			closeItemMenu()
		elif Input.is_action_just_pressed("item_menu") or Input.is_action_just_pressed("back"):
			closeItemMenu()
		return

	if Input.is_action_just_pressed("item_menu"):
		openItemMenu()
		return
	if Input.is_action_just_pressed("special"):
		useSpecial()


# ---- Godot 内置虚函数放最后

func _physics_process(delta: float) -> void:
	handleInput()
	if hud.visible:
		refreshHud()

	if rewardVisible and not sceneChanged:
		rewardTimer -= delta
		if rewardTimer <= 0.0:
			goVillage()

	if specialActive:
		specialAcc += delta
		while specialAcc >= specialStepSeconds:
			specialAcc -= specialStepSeconds
			advanceSpecial()
			if not specialActive:
				break
		# 过场期间战斗时钟暂停（原版 screen 8/9 的循环只重绘）
		tickAcc = 0.0
	else:
		tickAcc += delta
		while tickAcc >= tickSeconds:
			tickAcc -= tickSeconds
			if phase == Phase.Play and itemMode == 0 and not pauseMode and not helpVisible:
				tick()

	if TranslationServer.get_locale() != lastLocale:
		refreshText()
	if not msgSticky and msgTime > 0.0:
		msgTime -= delta
		if msgTime <= 0.0:
			messageBg.visible = false
			messageLabel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	# 先存下来：下面几个分支会 change_scene / reload，节点一旦离开场景树
	# get_viewport() 就返回 null 了（`Cannot call method 'set_input_as_handled' on a null value`）。
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return

	# 必杀过场期间不接受任何输入（原版 screen 8/9 的循环只重绘）
	if specialActive:
		return

	# 通关图：任意键 / 点击进领奖画面（原版 screen 1000 → screen 300）
	if allClearVisible:
		var isKey: bool = event is InputEventKey and event.pressed and not event.echo
		if isKey or UiInput.isLeftClick(event):
			showReward()
			viewport.set_input_as_handled()
		return

	if not (event is InputEventKey and event.pressed and not event.echo):
		return

	# 领奖画面：按任意键回村庄（原版 screen 300 的 "press any key"）
	if rewardVisible:
		viewport.set_input_as_handled()
		goVillage()
		return

	if event.is_action("pause") and phase == Phase.Play:
		if pauseMode:
			closePause()
		else:
			openPause()
		viewport.set_input_as_handled()
		return

	if pauseMode or helpVisible:
		return

	if event.is_action("restart"):
		viewport.set_input_as_handled()
		get_tree().reload_current_scene()
	elif event.is_action("cycle_language"):
		viewport.set_input_as_handled()
		Settings.cycleLocale()
		refreshText()
	elif event.is_action("dev_stage_prev"):
		viewport.set_input_as_handled()
		cycleStage(-1)
	elif event.is_action("dev_stage_next"):
		viewport.set_input_as_handled()
		cycleStage(1)
