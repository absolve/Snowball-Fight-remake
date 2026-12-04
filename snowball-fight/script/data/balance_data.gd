class_name BalanceData
extends Resource
## 全局数值与时间常数。
##
## 数值来源：doc/02-numbers.md。**这是唯一的数值出处**——代码里不写魔法数字，
## 一律从这里取。字段名后缀约定见 code_design.md §8.3：
## `...Seconds` 是秒、`...Ticks` 是原版 tick、`...Col` / `...Row` 是战斗格坐标。
##
## 注意：本项目逻辑跑在 10 Hz（1 tick = 0.1 秒），所以 `doc/02` 的 tick 数可以
## 直接当秒用；需要秒值的字段在这里显式命名成 `...Seconds`。

@export_group("Hero 英雄")
@export var heroHp: int = 106
## 普通雪球伤害（原版 dem）
@export var heroDamage: int = 12
## 特殊攻击第 3 档期间的 dem
@export var specialDamage: int = 24

@export_group("Mana 魔力")
@export var manaMax: int = 36
## mana <= 该值时每次命中 +manaGainFast，否则 +manaGainSlow
@export var manaFastThreshold: int = 10
@export var manaGainFast: int = 2
@export var manaGainSlow: int = 1
@export var specialTier1Mana: int = 12
@export var specialTier2Mana: int = 24
@export var specialTier3Mana: int = 36

@export_group("Charge 蓄力")
## 原版 snow_pw 上限
@export var chargeMax: int = 22
## real = charge / chargePerLevel
@export var chargePerLevel: int = 3
@export var chargeLevels: int = 8
## 蓄满所需秒数（原版 22 tick @10Hz）
@export var chargeFullSeconds: float = 2.2

@export_group("Field 场地")
## 1 列 = 多少像素（256×320 虚拟坐标）
@export var columnWidth: int = 10
## 敌人行 y = row * columnWidth + enemyRowOffset
@export var enemyRowOffset: int = 10
@export var heroY: int = 166
@export var heroColumnMin: int = 2
@export var heroColumnMax: int = 23
@export var enemyColumnMin: int = 2
@export var enemyColumnMax: int = 22
@export var enemyRowMin: int = 1
@export var enemyRowMax: int = 7
## Boss 固定行（原版 e_boss_y 恒为 6）
@export var bossRow: int = 6
@export var maxEnemies: int = 4

@export_group("Hit 判定")
## 英雄雪球的列容差（原版 ±1 列）
@export var hitColumnTolerance: int = 1
## 打中 Boss 弱点时的额外伤害（原版 al == 1）
@export var bossCritBonus: int = 5

@export_group("Weapon 武器倍率")
## 石头类武器的固定伤害（原版道具 2）
@export var rockDamage: int = 19
## 冰球伤害除数：damage = heroDamage / 该值
@export var freezeDamageDivisor: int = 2
## 重球倍率：damage = heroDamage * 该值
@export var heavyDamageMultiplier: float = 2.0

@export_group("Items 道具")
## 一次回血比例（原版 max_hp / 3）
@export var healFraction: float = 0.333333
## 魔力药剂实际增加量（原版文案写 8，代码是 10）
@export var manaItemGain: int = 10
@export var bagSlots: int = 5

@export_group("Timing 时间（秒）")
## 原版 1 tick 对应的秒数
@export var tickSeconds: float = 0.1
## 英雄被冰/懵的持续（原版 20 tick）
@export var heroStatusSeconds: float = 2.0
## 敌人被"懵"（原版道具 1，70 tick）
@export var groggySeconds: float = 7.0
## 敌人被"冻"（原版道具 3，65 tick）
@export var frozenSeconds: float = 6.5
## 敌人被重球"懵"（原版道具 4，75 tick）
@export var heavyGroggySeconds: float = 7.5
## 特殊攻击档 2 的全员冻结（原版 65 tick）
@export var specialFreezeSeconds: float = 6.5
## 特殊攻击档 3 的全员懵（原版 80 tick）
@export var specialGroggySeconds: float = 8.0
## 敌人开火周期：2 怪 / 3-4 怪
@export var fireCycleSmall: float = 1.8
@export var fireCycleLarge: float = 2.1
## 开火概率（原版 rand(3) != 1）
@export var fireChance: float = 0.666667
## 敌人 / Boss 移动后的冷却
@export var moveCooldownEnemy: float = 2.0
@export var moveCooldownBoss: float = 1.5
@export var throwAnimSeconds: float = 0.3
@export var hitFlashSeconds: float = 0.4
@export var deathAnimSeconds: float = 1.0
@export var stageIntroSeconds: float = 2.0
@export var victoryAnimSeconds: float = 5.1
@export var defeatAnimSeconds: float = 10.1
## 必杀过场（原版 screen 8 + screen 9 共 96 帧）的总时长。固定值，不随 Speed 缩放。
@export var specialCutsceneSeconds: float = 9.6

@export_group("Gold 金币")
@export var goldWinBase: int = 5
@export var goldWinPerSchool: int = 6
## 胜利奖励的随机上限：rand(goldWinRandom)
@export var goldWinRandom: int = 7
@export var goldLose: int = 3

@export_group("Progress 进度")
@export var firstStage: int = 11
@export var finalStage: int = 44


## 把某个"原版 tick 数"换算成秒
func ticks(count: int) -> float:
	return count * tickSeconds


## 蓄力档 0..chargeLevels-1 对应的"可命中行"。
## 原版 check_ppang：行 <= 4 时要求 row+real ∈ {7,8}；行 >= 5 时要求 row+real ∈ {8,9}。
func rowsHitBy(real: int) -> Array[int]:
	var rows: Array[int] = []
	for row in range(enemyRowMin, enemyRowMax + 1):
		var ok: bool = false
		if row <= 4:
			ok = row + real == 7 or row + real == 8
		else:
			ok = row + real == 8 or row + real == 9
		if ok:
			rows.append(row)
	return rows
