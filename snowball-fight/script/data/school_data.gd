class_name SchoolData
extends Resource
## 一所学校（一个关卡组）的敌方基础值。
##
## 数值来源：doc/02-numbers.md §3。

## 学校编号 1..4（也就是关卡号除以 10 的商）
@export var id: int = 1
## 游戏内显示的挑战方名字对应的 key（实际文案见 i18n/strings.csv 的 SCHOOL_{id}）
@export var displayName: String = ""
@export var enemyHp: int = 30
## 敌人雪球的基础伤害（原版 e_dem）
@export var enemyDamage: int = 8
## 解锁条件：stage > 该值。0 = 开局即可进入。
@export var unlockAfterStage: int = 0
## 战斗背景资源键（back1..back4），美术接入后可以改成 Texture2D
@export var background: String = "back1"


## 被冰球/石头类武器打中时的减伤（原版 e_dem * 2 / 3 的整数除法）
@warning_ignore("integer_division")
func chipDamage() -> int:
	return enemyDamage * 2 / 3
