class_name Snowball
extends Node2D
## 一颗雪球：球体贴图 + 地面影子 + 逐 tick 的抛物线状态。
##
## 原版把雪球拆成一组并行数组（`snow_*` / `e_snow_*`），这里收成一个场景：
## 谁扔的、武器、行/列、gap、漂移都放在实例上，Battle 只负责生成、推进和结算。
##
## 两种弹道：
## - 玩家：从第 12 行往上，`gap` 以 `topRow` 为顶点先 +3 再 −3，到 `lastRow` 判定；
## - 敌人：从 `e_y` 往下，`x` 每 tick 加漂移，`gap` 先 +2 到 10 再 −1，第 13 行判定、16 行消失。

enum Kind { PLAYER, ENEMY }
enum StepResult { NONE, IMPACT, EXPIRED }

var kind: Kind = Kind.PLAYER
var weapon: int = 0
## 玩家：出手列；敌人：出手列（像素坐标另算）
var col: int = 0
## 玩家：当前行（12 → lastRow）；敌人：当前行（e_y → 16）
var row: float = 0.0
## 敌人：设计坐标 x（1 列 = 5），每 tick 加 drift
var x: float = 0.0
var lastRow: float = 0.0
var topRow: float = 0.0
## 球心比影子中心高 gap*2 像素（玩家）/ (4+gap)*2（敌人）
var gap: int = 0
var drift: int = 0
var ascending: bool = true
## 玩家蓄力档，命中判定用
var real: int = 0

@onready var ball: Sprite2D = $ball
@onready var shadow: Sprite2D = $shadow


## 玩家出手：原版 make_attack
func setup_player(startCol: int, power: int, weaponId: int) -> void:
	kind = Kind.PLAYER
	col = startCol
	real = power
	weapon = weaponId
	row = 12.0
	lastRow = float(9 - power)
	# 原版 snow_top_y：偶数 10 - pw/2，奇数 9 - pw/2
	topRow = float(10 - power / 2) if power % 2 == 0 else float(9 - power / 2)
	gap = 3
	ball.texture = Db.itemIcon(weaponId)
	place()


## 敌人出手：原版 e_attack_ai / make_attack 的敌方分支
func setup_enemy(startCol: int, startRow: int, driftValue: int, weaponId: int) -> void:
	kind = Kind.ENEMY
	col = startCol
	row = float(startRow)
	x = float(startCol) * 5.0
	drift = driftValue
	weapon = weaponId
	gap = 0
	ascending = true
	ball.texture = Db.itemIcon(weaponId)
	place()


## 推进一个基准 tick，返回这一 tick 是否到达判定/消失点
func step() -> StepResult:
	if kind == Kind.PLAYER:
		return _step_player()
	return _step_enemy()


func _step_player() -> StepResult:
	row = maxf(row - 1.0, lastRow)
	# 原版：高于顶点行 +3，低于顶点行 −3（可以变负）
	if row > topRow:
		gap += 3
	elif row < topRow:
		gap -= 3
	place()
	return StepResult.IMPACT if row <= lastRow else StepResult.NONE


func _step_enemy() -> StepResult:
	row += 1.0
	x += float(drift)
	# 原版 e_snow 的抛物线：gap 先 +2 到 10，再每 tick −1
	if gap < 10 and ascending:
		gap += 2
		if gap >= 10:
			ascending = false
	else:
		gap = maxi(0, gap - 1)
	place()
	if row == 13.0:
		return StepResult.IMPACT
	if row >= 16.0:
		return StepResult.EXPIRED
	return StepResult.NONE


## 根节点放在球心；影子作为子节点，按两种弹道的固定差值往下偏
func place() -> void:
	if kind == Kind.PLAYER:
		var baseY: float = row * 14.0 + 8.0
		position = Vector2(col * Db.balance.columnWidth, baseY - float(gap) * 2.0)
		shadow.position = Vector2(0.0, float(gap) * 2.0)
	else:
		position = Vector2(x * 2.0, (row * 6.0 + 13.0 - float(gap)) * 2.0)
		shadow.position = Vector2(0.0, (4.0 + float(gap)) * 2.0)


## 必杀过场截图用：球体贴图与球心位置
func ball_texture() -> Texture2D:
	return ball.texture


func ball_position() -> Vector2:
	return position