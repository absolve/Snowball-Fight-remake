extends Node
## 数据表入口（autoload 名：Db）。
##
## 所有玩法数值都来自 data/ 下的 Resource，代码里不再出现魔法数字。
## 启动时跑一遍 validate()，表不自洽就 push_error（不要带病运行）。
##
## 用法：
##   Db.balance.heroHp
##   Db.school(2).enemyDamage
##   Db.stage(13).bossHp
##   Db.item(3).status
##   Db.nextStage(14)        # -> 22（原版会跳过 21）

## 固定路径一律 preload：路径写错在解析期就报错，不用等运行
const BALANCE: BalanceData = preload("res://data/balance.tres")
const SCHOOL_TABLE: Array[SchoolData] = [
	preload("res://data/schools/school_1.tres"),
	preload("res://data/schools/school_2.tres"),
	preload("res://data/schools/school_3.tres"),
	preload("res://data/schools/school_4.tres"),
]
const STAGE_TABLE: Array[StageData] = [
	preload("res://data/stages/stage_11.tres"),
	preload("res://data/stages/stage_12.tres"),
	preload("res://data/stages/stage_13.tres"),
	preload("res://data/stages/stage_14.tres"),
	preload("res://data/stages/stage_22.tres"),
	preload("res://data/stages/stage_23.tres"),
	preload("res://data/stages/stage_24.tres"),
	preload("res://data/stages/stage_32.tres"),
	preload("res://data/stages/stage_33.tres"),
	preload("res://data/stages/stage_34.tres"),
	preload("res://data/stages/stage_42.tres"),
	preload("res://data/stages/stage_43.tres"),
	preload("res://data/stages/stage_44.tres"),
]
const ITEM_TABLE: Array[ItemData] = [
	preload("res://data/items/item_1.tres"),
	preload("res://data/items/item_2.tres"),
	preload("res://data/items/item_3.tres"),
	preload("res://data/items/item_4.tres"),
	preload("res://data/items/item_5.tres"),
	preload("res://data/items/item_6.tres"),
	preload("res://data/items/item_7.tres"),
	preload("res://data/items/item_8.tres"),
]

## 道具图标，**下标就是道具 id**（0 = 普通雪球）。战斗 HUD 和说明页共用。
const ITEM_ICONS: Array[Texture2D] = [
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

var balance: BalanceData = BALANCE
var schools: Dictionary = {}
var stages: Dictionary = {}
var items: Dictionary = {}
## 关卡的可玩顺序（升序）。原版里 21/31/41 被 off-by-one 跳过，所以不在表内。
var stageOrder: Array[int] = []


func _ready() -> void:
	for schoolData in SCHOOL_TABLE:
		schools[schoolData.id] = schoolData
	for stageData in STAGE_TABLE:
		stages[stageData.id] = stageData
	for itemData in ITEM_TABLE:
		items[itemData.id] = itemData
	stageOrder.assign(stages.keys())
	stageOrder.sort()

	var problems: Array[String] = validate()
	for problem in problems:
		push_error("[Db] " + problem)
	if OS.is_debug_build():
		var tail: String = "" if problems.is_empty() else "（%d 个校验问题）" % problems.size()
		print("[Db] balance + %d schools + %d stages + %d items%s" % [
			schools.size(), stages.size(), items.size(), tail,
		])


# ---- 查询

func school(id: int) -> SchoolData:
	return schools.get(id)


func stage(id: int) -> StageData:
	return stages.get(id)


func item(id: int) -> ItemData:
	return items.get(id)


## 道具图标；id 越界时回退到普通雪球
func itemIcon(id: int) -> Texture2D:
	if id < 0 or id >= ITEM_ICONS.size():
		return ITEM_ICONS[0]
	return ITEM_ICONS[id]


## 某个商店在售的道具（按 id 升序）。shop = "item" 或 "drug"
func itemsOfShop(shop: String) -> Array[ItemData]:
	var result: Array[ItemData] = []
	for id in items:
		var itemData: ItemData = items[id]
		if itemData.shop == shop:
			result.append(itemData)
	result.sort_custom(func(a: ItemData, b: ItemData) -> bool: return a.id < b.id)
	return result


## 下一关的关卡号；已是最后一关则返回 0
func nextStage(id: int) -> int:
	var index: int = stageOrder.find(id)
	if index < 0 or index + 1 >= stageOrder.size():
		return 0
	return stageOrder[index + 1]


## 当前进度下这所学校是否已解锁（对应原版 stage > 门槛）
func isSchoolUnlocked(schoolId: int, currentStage: int) -> bool:
	var schoolData: SchoolData = school(schoolId)
	return schoolData != null and currentStage > schoolData.unlockAfterStage


# ---- 校验

## 返回问题列表；空数组表示表内自洽。
@warning_ignore("integer_division")
func validate() -> Array[String]:
	var problems: Array[String] = []

	if balance == null:
		problems.append("balance.tres 未能加载")
		return problems
	if schools.size() != 4:
		problems.append("学校数量应为 4，实际 %d" % schools.size())
	if items.size() != 8:
		problems.append("道具数量应为 8，实际 %d" % items.size())
	if stages.size() != 13:
		problems.append("关卡数量应为 13，实际 %d" % stages.size())

	for id in schools:
		var schoolData: SchoolData = schools[id]
		if schoolData.displayName.is_empty():
			problems.append("school %d 缺少 displayName" % id)

	for id in stages:
		var stageData: StageData = stages[id]
		if stageData.school != id / 10:
			problems.append("stage %d 的 school 应为 %d" % [id, id / 10])
		if not schools.has(stageData.school):
			problems.append("stage %d 引用了不存在的 school %d" % [id, stageData.school])
		if stageData.enemyCount < 2 or stageData.enemyCount > balance.maxEnemies:
			problems.append("stage %d 的 enemyCount 越界（%d）" % [id, stageData.enemyCount])
		if stageData.bossId > 0:
			var expected: int = stageData.bossId * 10 + 30 + (stageData.school - 1) * 10
			if stageData.bossHp != expected:
				problems.append("stage %d 的 bossHp 应为 %d" % [id, expected])
		elif stageData.bossHp != 0:
			problems.append("stage %d 没有 Boss 但 bossHp 不为 0" % id)

	for id in items:
		var itemData: ItemData = items[id]
		if itemData.id != id:
			problems.append("item 文件名与 id 不一致（%d vs %d）" % [id, itemData.id])
		if itemData.shop == "item" and (id < 1 or id > 4):
			problems.append("item %d 不应在道具店" % id)
		if itemData.shop == "drug" and (id < 5 or id > 8):
			problems.append("item %d 不应在药妆店" % id)
		if itemData.kind == ItemData.Kind.Snowball and itemData.statusDuration > 0.0:
			if itemData.status.is_empty():
				problems.append("item %d 有时长但没有状态名" % id)

	# 蓄力档位 → 可命中行，这是 doc/02 §2.1 的核心表，必须对得上
	var expectedRows: Dictionary = {
		1: [7],
		2: [6, 7],
		3: [4, 5, 6],
		4: [3, 4, 5],
		5: [2, 3],
		6: [1, 2],
		7: [1],
	}
	for real in expectedRows:
		var got: Array[int] = balance.rowsHitBy(real)
		var want: Array = expectedRows[real]
		if not sameInts(got, want):
			problems.append("蓄力档 %d 的可命中行 %s 与预期 %s 不符"
				% [real, str(got), str(want)])

	if stageOrder.size() > 1:
		if stageOrder[0] != balance.firstStage:
			problems.append("第一关应为 %d，实际 %d" % [balance.firstStage, stageOrder[0]])
		var last: int = stageOrder[stageOrder.size() - 1]
		if last != balance.finalStage:
			problems.append("最后一关应为 %d，实际 %d" % [balance.finalStage, last])

	return problems


## 两个整数数组内容是否完全一致（忽略元素类型标注）
func sameInts(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for index in a.size():
		if int(a[index]) != int(b[index]):
			return false
	return true
