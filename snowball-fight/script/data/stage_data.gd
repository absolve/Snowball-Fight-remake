class_name StageData
extends Resource
## 一场战斗的编成。
##
## 数值来源：doc/02-numbers.md §4。注意原版只有 13 关 —— 21/31/41 被 off-by-one
## 跳过，所以本表也只收"可玩序列"。关卡号 = 学校 * 10 + 场内序号（13 = 学校 1 第 3 关）。

## 关卡号 11..44
@export var id: int = 11
## 所属学校 1..4（与 id / 10 一致，冗余存放便于在检视器里直接看）
@export var school: int = 1
## 场内序号 1..4
@export var index: int = 1
## 小怪数量 2..4
@export var enemyCount: int = 2
## Boss 编号：0 = 无 Boss，1..4 对应 boss{S}{帧}.png
@export var bossId: int = 0
## Boss 最大 HP。公式 = bossId*10 + 30 + (school-1)*10，Db 启动时会校验。
@export var bossHp: int = 0


func hasBoss() -> bool:
	return bossId > 0
