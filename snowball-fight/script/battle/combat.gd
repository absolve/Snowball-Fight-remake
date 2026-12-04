class_name Combat
extends RefCounted
## 纯函数式的战斗判定，不依赖场景。
##
## 规则来源：doc/01-gameplay.md §5、doc/02-numbers.md §2.1、doc/03-enemies-bosses.md §4。
## 逻辑与表现分离，这里的函数都可以直接单测。

## 原版 get_random1(6)：nextInt()%6，为 0 时改写成 −5
## ⇒ 返回 −5…+5 的非零整数，−5 权重 1/4，其余各 1/12
const WILD_DRIFT: Array[int] = [-5, -5, -5, -4, -3, -2, -1, 1, 2, 3, 4, 5]


## 蓄力档 0..7 → 可命中行。直接转调数据层，保证只有一处真值。
static func rowsHitBy(real: int) -> Array[int]:
	return Db.balance.rowsHitBy(real)


## 一颗雪球能否打中位于 (targetCol, targetRow) 的目标。
## 原版：列容差 ±1；行判定分两段（row<=4 → 7/8，row>=5 → 8/9），见 check_ppang。
static func hits(real: int, shotCol: int, targetCol: int, targetRow: int) -> bool:
	var data: BalanceData = Db.balance
	if absi(targetCol - shotCol) > data.hitColumnTolerance:
		return false
	return rowsHitBy(real).has(targetRow)


## Boss 判定（Boss 恒在 bossRow）：只有 real = 2/3/4 可中，real = 2 为暴击窗口。
static func hitsBoss(real: int, shotCol: int, bossCol: int) -> Dictionary:
	var data: BalanceData = Db.balance
	if absi(bossCol - shotCol) > data.hitColumnTolerance:
		return {"hit": false, "crit": false}
	var reach: int = data.bossRow + real - 1
	var hit: bool = reach == 7 or reach == 8 or reach == 9
	return {"hit": hit, "crit": hit and reach == 7}


## 蓄力秒数 → 档位 0..chargeLevels-1。
## 等价原版 setPower() 的 snow_pw/3：2.2 秒蓄满 → snow_pw 22 → real 7。
static func chargeToReal(seconds: float) -> int:
	var data: BalanceData = Db.balance
	var snowPower: float = clampf(seconds / data.chargeFullSeconds * data.chargeMax,
		0.0, float(data.chargeMax))
	@warning_ignore("integer_division")
	var real: int = int(snowPower) / data.chargePerLevel
	return clampi(real, 0, data.chargeLevels - 1)


## 敌人开火时的水平漂移（像素/原版 tick，设计坐标 1 列 = 5）。
## columnGap = 英雄列 - 敌人列。这张表是从字节码逐分支还原的，见 doc/03 §4。
static func aimDrift(columnGap: int, isAccurate: bool) -> int:
	if not isAccurate:
		return wildDrift()
	if columnGap <= -10:
		return [-4, -5].pick_random()
	if columnGap <= -6:
		return [-2, -3, -4].pick_random()
	if columnGap <= -2:
		return [-1, -2, -3].pick_random()
	if columnGap <= 1:
		return [-1, 0, 1].pick_random()
	if columnGap <= 5:
		return [1, 2, 3].pick_random()
	if columnGap <= 9:
		return [2, 3, 4].pick_random()
	return 4 if randi() % 3 == 0 else 5


static func wildDrift() -> int:
	return WILD_DRIFT[randi() % WILD_DRIFT.size()]


## 敌人雪球落到英雄行时的判定。
## 原版 check_hero 的窗口：drift <= 0 → 左 5 右 9，否则左 9 右 5。
## snowX 用设计坐标（1 列 = 5），与 aimDrift 同一单位。
static func hitsHero(snowX: float, heroCol: int, drift: int) -> bool:
	var offset: float = snowX - heroCol * 5.0
	var left: float = 5.0 if drift <= 0 else 9.0
	var right: float = 9.0 if drift <= 0 else 5.0
	return offset <= right and offset >= -left


## 英雄这一击的实际伤害。weapon = 0 普通 / 1..4 道具 id，base = 当前 dem。
static func shotDamage(weapon: int, base: int) -> int:
	var data: BalanceData = Db.balance
	match weapon:
		2:
			return data.rockDamage
		3:
			return base / data.freezeDamageDivisor
		4:
			return int(base * data.heavyDamageMultiplier)
		_:
			return base


## Boss 的伤害分支和杂兵不同（原版 decs_e_hp 的 n == 10 分支）：
## 只有石头（19）和重球（×2）特殊；冰球/懵球都按普通伤害算，且**不给 Boss 上状态**。
static func bossShotDamage(weapon: int, base: int) -> int:
	var data: BalanceData = Db.balance
	match weapon:
		2:
			return data.rockDamage
		4:
			return int(base * data.heavyDamageMultiplier)
		_:
			return base


## 这一击附带的状态：返回 {status: String, ticks: int}
static func shotStatus(weapon: int) -> Dictionary:
	match weapon:
		1:
			return {"status": "groggy", "ticks": 70}
		3:
			return {"status": "frozen", "ticks": 65}
		4:
			return {"status": "groggy", "ticks": 75}
		_:
			return {"status": "", "ticks": 0}


## 敌人打中英雄时的伤害与状态（原版 check_hero 的 e_wp 分支）
static func enemyHit(weapon: int, enemyDamage: int) -> Dictionary:
	@warning_ignore("integer_division")
	var chip: int = enemyDamage * 2 / 3
	match weapon:
		1:
			return {"damage": chip, "status": "groggy"}
		2:
			return {"damage": enemyDamage, "status": "groggy"}
		3:
			return {"damage": chip, "status": "frozen"}
		_:
			return {"damage": enemyDamage, "status": ""}


## 魔力增长：mana <= 阈值时 +2，否则 +1，封顶
static func manaGain(mana: int) -> int:
	var data: BalanceData = Db.balance
	if mana >= data.manaMax:
		return mana
	var step: int = data.manaGainFast if mana <= data.manaFastThreshold else data.manaGainSlow
	return mini(mana + step, data.manaMax)


## 特殊攻击档位：0 = 不够，1/2/3 = 三档
static func specialTier(mana: int) -> int:
	var data: BalanceData = Db.balance
	if mana >= data.specialTier3Mana:
		return 3
	if mana >= data.specialTier2Mana:
		return 2
	if mana >= data.specialTier1Mana:
		return 1
	return 0


## 特殊攻击期间的 dem：只有第 3 档是 specialDamage
static func specialDamage(tier: int) -> int:
	return Db.balance.specialDamage if tier >= 3 else Db.balance.heroDamage


## 本场金币奖励
static func goldReward(schoolId: int) -> int:
	var data: BalanceData = Db.balance
	return schoolId * data.goldWinPerSchool + randi() % data.goldWinRandom + data.goldWinBase
