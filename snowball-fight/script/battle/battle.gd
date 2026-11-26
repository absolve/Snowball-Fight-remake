extends Node2D
## 战斗场景主控。
##
## 逻辑按**原版 tick（10 Hz）**推进：所有 AI 时序、状态时长、开火节拍都直接照抄
## doc/02 §7 的 tick 数，不做二次换算。
##
## 分工：玩家状态与动画在 [Player]（`scene/player/player.tscn`），
## 单个敌人/Boss 在 [Enemy]（`scene/battle/enemy.tscn`），
## 本类只做编排：关卡、刷怪、雪球结算、道具、特殊攻击、HUD、胜负。
##
## 数值来自 Db（data/），文字走 tr()（i18n/strings.csv）。
##
## 操作：A/D 移动 · 长按空格蓄力、松开投掷 · ↓ 特殊攻击 · 3 道具 · R 重开 · F2 语言

const TICK: float = 0.1               ## 1 tick = 原版 1 tick（doc/02 §7）
const RESULT_SECONDS: float = 2.8
## V 手势相对玩家左上角的偏移。
## 原版是 drawImage(imgV, (h_x*5+8)*2, 174, 17)：17 = HCENTER|TOP，
## 也就是手中心比英雄中心右移 16px、上边缘在 y=174（英雄顶在 166）。
## 换算成"相对英雄左上角"就是 (+34, +22) —— 落在右手那只手套旁边，不是头顶。
const HAND_OFFSET_X: float = 34.0
const HAND_OFFSET_Y: float = 22.0

## item0..8：0 普通雪球、1..4 攻击道具、5..8 防御道具
const ITEM_TEXTURES: Array[Texture2D] = [
	preload("res://assets/sprites/item0.png"),
	preload("res://assets/sprites/item1.png"),
	preload("res://assets/sprites/item2.png"),
	preload("res://assets/sprites/item3.png"),
	preload("res://assets/sprites/item4.png"),
	preload("res://assets/sprites/item5.png"),
	preload("res://assets/sprites/item6.png"),
	preload("res://assets/sprites/item7.png"),
	preload("res://assets/sprites/item8.png"),
]

## 结算与特效素材（原版 victory/lose + bbang/pok/effect/h_bbang）
const VICTORY_TEX: Texture2D = preload("res://assets/sprites/victory.png")
const LOSE_TEX: Texture2D = preload("res://assets/sprites/lose.png")
const FX_HIT: Texture2D = preload("res://assets/sprites/bbang1.png")
const FX_MISS: Texture2D = preload("res://assets/sprites/pok.png")
const FX_EXPLODE: Texture2D = preload("res://assets/sprites/effect1.png")
const FX_HURT: Texture2D = preload("res://assets/sprites/h_bbang.png")

const ENEMY_SCENE: PackedScene = preload("res://scene/battle/enemy.tscn")
const VILLAGE_SCENE: String = "res://scene/village/village.tscn"

@export var defaultStageId: int = 13

## 开发用：[ / ] 切换关卡时记住选择
static var stageOverride: int = 0

enum Phase { Play, Clear, Defeat }

# ---- 关卡
var stageData: StageData = null
var schoolData: SchoolData = null
var stageId: int = 0
var phase: Phase = Phase.Play

# ---- 背包（5 格，{} = 空；与 Game 共享同一个 Array）
var bag: Array = []
## 0 = 关闭，1..5 = 选中的槽位
var itemMode: int = 0

# ---- 时钟与实体
## 原版 e_time
var tickCount: int = 0
var cycle: int = 21
var enemies: Array[Enemy] = []
var boss: Enemy = null
var shots: Array[Dictionary] = []
var enemyShots: Array[Dictionary] = []

# ---- 内部状态
var tickAcc: float = 0.0
var lastLocale: String = ""
var msgTime: float = 0.0
var msgSticky: bool = false
var gold: int = 0
var exiting: bool = false
var exitTimer: float = 0.0
var sceneChanged: bool = false

@onready var player: Player = $field/player
@onready var enemiesRoot: Node2D = $field/enemies
@onready var projectiles: Node2D = $field/projectiles
@onready var hintLabel: Label = $hud/hintLabel
@onready var heroHpFill: ColorRect = $hud/heroHpFill
@onready var manaBar: ColorRect = $hud/manaBar
@onready var weaponIcon: Sprite2D = $hud/weaponIcon
@onready var slotCursor: ColorRect = $hud/slotCursor
@onready var chargeGauge: Sprite2D = $hud/chargeGauge
@onready var messageBg: ColorRect = $hud/messageBg
@onready var messageLabel: Label = $hud/messageLabel
@onready var flashOverlay: ColorRect = $hud/flash
@onready var resultRoot: Node2D = $hud/result
@onready var resultArt: Sprite2D = $hud/result/art
@onready var resultGold: Label = $hud/result/goldLabel
@onready var resultHint: Label = $hud/result/resultHint
@onready var victoryHand: Sprite2D = $hud/result/victoryHand
@onready var itemIcons: Array[Sprite2D] = [
	$hud/itemIcon0, $hud/itemIcon1, $hud/itemIcon2, $hud/itemIcon3, $hud/itemIcon4,
]
@onready var slotHits: Array[Control] = [
	$hud/slotHit0, $hud/slotHit1, $hud/slotHit2, $hud/slotHit3, $hud/slotHit4,
]
@onready var resultDim: ColorRect = $hud/result/dim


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

	# 魔力与背包跨战斗保留，状态放在 Game 里（原版也是这个行为）
	player.mana = Game.mana
	bag = Game.bag
	player.threw.connect(onPlayerThrew)
	player.died.connect(onPlayerDied)
	# 鼠标点选：点背包格子直接使用，点结算遮罩回村庄
	for index in slotHits.size():
		slotHits[index].gui_input.connect(onSlotClicked.bind(index))
	resultDim.gui_input.connect(onResultClicked)

	spawnEnemies()
	refreshText()
	refreshHud()


# ---- 战斗流程

func tick() -> void:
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
	# data 里存的是秒，这里换算成 tick——两者混用会让敌人永远开不了火。
	var cycleSeconds: float = data.fireCycleSmall if stageData.enemyCount == 2 \
		else data.fireCycleLarge
	cycle = int(round(cycleSeconds / TICK))

	var fireTicks: Array[int] = [8, 17, 20, 4]
	for index in stageData.enemyCount:
		var enemy: Enemy = ENEMY_SCENE.instantiate()
		enemiesRoot.add_child(enemy)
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
	for index in enemies.size():
		var enemy: Enemy = enemies[index]
		if not enemy.alive:
			continue
		enemy.tickStatus()
		if enemy.wantsDecision():
			decideEnemyMove(enemy, index)
		if not enemy.isFrozen():
			enemy.tickMove()
			if tickCount == enemy.fireTick and randi() % 3 != 1:
				fireEnemyShot(enemy)
		enemy.tickIdle()


## 原版 e_move_ai 的决策表（doc/03 §3.2），改写成语义化的命令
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
		# roll == 3：原版这里什么都不做，下个 tick 重新决策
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
	if boss == null or not boss.alive:
		return
	boss.tickStatus()
	if boss.wantsDecision():
		decideBossMove()
	if not boss.isFrozen():
		boss.tickMove()
		if tickCount == boss.fireTick and randi() % 3 != 1:
			fireEnemyShot(boss)
	boss.tickIdle()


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
		# Boss 1/2 一半概率带武器；Boss 3/4 必带（doc/03 §7）
		if shooter.bossId >= 3:
			weaponId = 1 + randi() % 3
		elif randi() % 2 == 0:
			weaponId = 1 + randi() % 3
	elif randi() % 4 == 1:
		weaponId = 1 + randi() % 3

	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = ITEM_TEXTURES[weaponId]
	sprite.centered = false
	projectiles.add_child(sprite)
	enemyShots.append({
		"sprite": sprite,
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
		ball.position = Vector2(float(shot.x) * 2.0,
			(float(shot.row) * 6.0 + 13.0 - float(shot.gap)) * 2.0)

		var resolved: bool = false
		if float(shot.row) == 13.0:
			resolved = checkPlayerHit(shot)
		if resolved or float(shot.row) >= 16.0:
			ball.queue_free()
			enemyShots.remove_at(index)


## 返回 true 表示雪球已判定命中、应当移除
func checkPlayerHit(shot: Dictionary) -> bool:
	if player.hp <= 0:
		return false
	if not Combat.hitsHero(float(shot.x), player.col, int(shot.drift)):
		return false
	var info: Dictionary = Combat.enemyHit(int(shot.weapon), schoolData.enemyDamage)
	player.takeHit(int(info.damage), str(info.status))
	spawnFx(FX_HURT, Vector2(player.col * Db.balance.columnWidth, 156), 0.3)
	Audio.play(Audio.Sfx.Hurt)
	return true


# ---- 英雄雪球

## 玩家投掷（来自 Player.threw 信号）
func onPlayerThrew(real: int, weaponId: int) -> void:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = ITEM_TEXTURES[weaponId]
	sprite.centered = false
	projectiles.add_child(sprite)
	var shot: Dictionary = {
		"sprite": sprite,
		"col": player.col,
		"row": 12.0,
		"lastRow": float(9 - real),
		"real": real,
		"weapon": weaponId,
	}
	placeBall(shot)
	shots.append(shot)
	Audio.play(Audio.Sfx.Throw)


func tickShots() -> void:
	for index in range(shots.size() - 1, -1, -1):
		var shot: Dictionary = shots[index]
		shot.row = maxf(float(shot.row) - 1.0, float(shot.lastRow))
		placeBall(shot)
		if float(shot.row) <= float(shot.lastRow):
			resolveShot(shot)
			var ball: Sprite2D = shot.sprite
			ball.queue_free()
			shots.remove_at(index)


func placeBall(shot: Dictionary) -> void:
	var ball: Sprite2D = shot.sprite
	ball.position = Vector2(int(shot.col) * Db.balance.columnWidth,
		float(shot.row) * 14.0 + 8.0)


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
				enemy.applyStatus(str(statusInfo.status), int(statusInfo.ticks))
			hitFx(enemy.position, weaponId)
			Audio.play(Audio.Sfx.Hit)
			return

	if boss != null and boss.alive:
		var result: Dictionary = Combat.hitsBoss(real, shotCol, boss.col)
		if bool(result.hit):
			player.mana = Combat.manaGain(player.mana)
			var total: int = damage + (data.bossCritBonus if bool(result.crit) else 0)
			boss.takeDamage(total)
			hitFx(boss.position, weaponId)
			Audio.play(Audio.Sfx.Hit)
			return

	# 未命中（附魔由玩家在投出时已消耗）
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
	var tier: int = Combat.specialTier(player.mana)
	if tier == 0:
		showMessage(tr("MSG_NO_MANA"))
		return
	var damage: int = Combat.shotDamage(player.weapon, Combat.specialDamage(tier))
	for enemy in enemies:
		if not enemy.alive:
			continue
		enemy.takeDamage(damage)
		# 档 2 = 冻结 65 tick，档 3 = 懵 80 tick（doc/01 §7.2）
		if tier == 2:
			enemy.applyStatus("frozen", 65)
		elif tier == 3:
			enemy.applyStatus("groggy", 80)
	if boss != null and boss.alive:
		boss.takeDamage(damage)

	player.spendMana()
	player.charging = false
	player.charge = 0.0
	flashScreen()
	showMessage(tr("MSG_SPECIAL"))
	Audio.play(Audio.Sfx.Special)
	for enemy in enemies:
		if enemy.alive:
			spawnFx(FX_EXPLODE, enemy.position, 0.35)


func flashScreen() -> void:
	flashOverlay.modulate.a = 0.7
	var tween: Tween = create_tween()
	tween.tween_property(flashOverlay, "modulate:a", 0.0, 0.35)


# ---- 结束

func onEnemyDied(_deadEnemy: Enemy) -> void:
	checkBattleEnd()


func onPlayerDied() -> void:
	checkBattleEnd()


func checkBattleEnd() -> void:
	if phase != Phase.Play:
		return
	if player.hp <= 0:
		phase = Phase.Defeat
		scheduleExit(false)
		return
	for enemy in enemies:
		if enemy.alive:
			return
	if boss != null and boss.alive:
		return
	phase = Phase.Clear
	scheduleExit(true)


## 结算金币、推进关卡、存档，然后回村庄
func scheduleExit(didWin: bool) -> void:
	if exiting:
		return
	exiting = true
	Game.mana = player.mana
	var advances: bool = Game.pendingAdvances
	gold = Game.finishBattle(didWin, stageId, advances)

	# 战斗结束，空中还没落地的雪球要清掉，否则会停在结算画面上
	clearProjectiles()

	# 胜负演出：原版是胜利 51 帧 / 倒地 101 帧的动画，这里用同一套素材做定格
	player.setResult(didWin)
	resultRoot.visible = true
	resultArt.texture = VICTORY_TEX if didWin else LOSE_TEX
	resultGold.text = tr("MSG_GOLD_GAIN") % gold
	if didWin and bool(Game.lastResult.get("cleared", false)):
		resultHint.text = tr("MSG_ALL_CLEAR")
	else:
		resultHint.text = tr("HINT_TITLE")
	if didWin:
		showVictoryHand()
	Audio.play(Audio.Sfx.Win if didWin else Audio.Sfx.Lose)
	exitTimer = RESULT_SECONDS


func clearProjectiles() -> void:
	for shot in shots:
		var ball: Sprite2D = shot.sprite
		ball.queue_free()
	shots.clear()
	for shot in enemyShots:
		var ball: Sprite2D = shot.sprite
		ball.queue_free()
	enemyShots.clear()


## 胜利时在英雄右手上举一只比 V 的手（v.png）。
## 位置取 hero-vic.png 里右手手套的中心：sprite 内 (30, 33)，
## 即相对玩家左上角 +30 / +33 —— 不是头顶，原版也是画在手上的。
func showVictoryHand() -> void:
	victoryHand.visible = true
	var handX: float = clampf(player.position.x + HAND_OFFSET_X, 12.0, 250.0)
	victoryHand.position = Vector2(handX, player.position.y + HAND_OFFSET_Y)
	victoryHand.scale = Vector2.ZERO
	var tween: Tween = create_tween()
	tween.tween_interval(0.25)
	var grow: PropertyTweener = tween.tween_property(victoryHand, "scale", Vector2.ONE, 0.25)
	grow.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 回村庄：等按键或计时结束
func goVillage() -> void:
	if sceneChanged:
		return
	sceneChanged = true
	get_tree().change_scene_to_file(VILLAGE_SCENE)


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

	for index in itemIcons.size():
		var icon: Sprite2D = itemIcons[index]
		if index < bag.size() and not bag[index].is_empty():
			icon.texture = ITEM_TEXTURES[int(bag[index].id)]
			icon.visible = true
		else:
			icon.visible = false

	weaponIcon.texture = ITEM_TEXTURES[player.weapon]
	slotCursor.visible = itemMode > 0
	if itemMode > 0:
		slotCursor.offset_left = 62.0 + float(itemMode - 1) * 24.0
		slotCursor.offset_right = slotCursor.offset_left + 22.0

	var real: int = Combat.chargeToReal(player.charge)
	var showGauge: bool = player.charging and real > 0
	chargeGauge.visible = showGauge
	if showGauge:
		chargeGauge.position = Vector2((real * 5 + 16) * 2, 250)


func showMessage(text: String, seconds: float = 1.6, sticky: bool = false) -> void:
	messageLabel.text = text
	messageLabel.visible = true
	messageBg.visible = true
	msgTime = seconds
	msgSticky = sticky


func refreshText() -> void:
	lastLocale = TranslationServer.get_locale()
	var controls: String = tr("HINT_CONTROLS")
	hintLabel.text = "%s · %s" % [tr("HINT_STAGE") % stageId, controls]
	if phase == Phase.Clear:
		showMessage("%s   %s" % [tr("MSG_CLEAR"), tr("MSG_GOLD_GAIN") % gold], 0.0, true)
	elif phase == Phase.Defeat:
		showMessage("%s   %s" % [tr("MSG_DEFEAT"), tr("MSG_GOLD_GAIN") % gold], 0.0, true)


func cycleStage(direction: int) -> void:
	var index: int = Db.stageOrder.find(stageId)
	var total: int = Db.stageOrder.size()
	stageOverride = Db.stageOrder[(index + direction + total) % total]
	get_tree().reload_current_scene()


# ---- 鼠标点选

## 点背包格子 = 直接用那一格（省掉 3 → 左右 → 空格三步）
func onSlotClicked(event: InputEvent, index: int) -> void:
	if phase != Phase.Play or not UiInput.isLeftClick(event):
		return
	useItem(index)
	if itemMode > 0:
		closeItemMenu()


func onResultClicked(event: InputEvent) -> void:
	if not exiting or not UiInput.isLeftClick(event):
		return
	goVillage()


func handleInput() -> void:
	if phase != Phase.Play:
		return

	# 道具菜单打开时：左右选格、投掷键使用、再按道具键关闭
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
	refreshHud()

	if exiting and not sceneChanged:
		exitTimer -= delta
		if exitTimer <= 0.0:
			goVillage()

	tickAcc += delta
	while tickAcc >= TICK:
		tickAcc -= TICK
		if phase == Phase.Play and itemMode == 0:
			tick()

	if TranslationServer.get_locale() != lastLocale:
		refreshText()
	if not msgSticky and msgTime > 0.0:
		msgTime -= delta
		if msgTime <= 0.0:
			messageBg.visible = false
			messageLabel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if exiting:
		if event.is_action("ui_accept") or event.is_action("ui_cancel"):
			goVillage()
			get_viewport().set_input_as_handled()
		return
	if event.is_action("restart"):
		get_tree().reload_current_scene()
	elif event.is_action("cycle_language"):
		Settings.cycleLocale()
		refreshText()
	elif event.is_action("dev_stage_prev"):
		cycleStage(-1)
	elif event.is_action("dev_stage_next"):
		cycleStage(1)
	else:
		return
	get_viewport().set_input_as_handled()
