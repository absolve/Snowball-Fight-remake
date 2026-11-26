class_name ItemData
extends Resource
## 一件道具。数值来源：doc/04-items-economy.md。
##
## 原版的两个"隐藏规则"在这里显式建模：
##   1. 攻击道具一次购买给 2 发（uses = 2），防御道具只有 1 个（uses = 1）
##   2. 攻击道具是"给下一颗雪球附魔"，不是立刻生效（kind == Kind.Snowball）

enum Kind {
	Snowball,   ## 附魔下一颗雪球（攻击道具 1..4）
	Heal,       ## 立即回复 HP（道具 5、7）
	Mana,       ## 立即增加魔力（道具 6）
	Cure,       ## 回复 HP + 清除自身负面状态（道具 8）
}

## 道具 id 1..8，与原版 item{id}.png 对应
@export var id: int = 1
## 英文标签（给策划看的；界面文案一律走 i18n 的 ITEM_{id}）
@export var displayName: String = ""
## 实现说明（给策划看的；界面文案走 i18n 的 ITEM_{id}_DESC）
@export var description: String = ""

@export var price: int = 5
## 一次购买得到的数量（攻击 2 / 防御 1）
@export var uses: int = 1
@export var kind: Kind = Kind.Snowball
## 归属商店："item" = 道具店（1..4），"drug" = 药妆店（5..8）
@export var shop: String = "item"

@export_group("Snowball 攻击件")
## 固定伤害。>0 时忽略 damageMultiplier 与英雄基础伤害（原版石头 = 19）
@export var damage: int = 0
## 伤害倍率，作用于英雄基础伤害（12 / 特殊攻击期间 24）
@export var damageMultiplier: float = 1.0
## 附带的负面状态："groggy"（懵）或 "frozen"（冻）
@export var status: String = ""
## 状态持续秒数
@export var statusDuration: float = 0.0
## 命中时的特效键："" 或 "explode"（原版 s_item = -10 的爆炸图）
@export var hitEffect: String = ""

@export_group("Heal / Mana / Cure")
## 回复比例，1.0 = 回满
@export var healFraction: float = 0.0
@export var manaGain: int = 0
## true = 同时清除自身负面状态（原版道具 8）
@export var curesStatus: bool = false
