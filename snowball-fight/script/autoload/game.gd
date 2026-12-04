extends Node
## 进度状态 + 存档（autoload 名：Game）。
##
## 存档路径由 [GamePaths] 决定：导出后放 exe 旁边，编辑器 / Web 用 `user://`。
## 比原版多存两样：
##   - `cleared`：显式通关标记（原版靠 state == 10，进战斗就被冲掉）
##   - `bag`：背包（原版不入档，重启回到初始背包）
##
## 原版存档格式见 doc/00-overview §4（一个 int 打包 gold/stage/mana）。

signal changed

var gold: int = 0
## 下一个要打的关卡（原版 last_stage）
var stage: int = 11
var mana: int = 0
var cleared: bool = false
## 这一战刚刚打通最后一关（只在本次结算为 true，用来只播一次通关图）
var justCleared: bool = false
## 5 格，{} = 空，{id, uses}
var bag: Array = []
## 当前这一战（enterSchool 写入，Battle 读取）
var pendingStage: int = 0
var pendingAdvances: bool = false
## 上一战的结果，供结算画面用
var lastResult: Dictionary = {}
## true = 从村庄/暂停菜单回主菜单，标题要跳过 logo 与闪屏（原版 goto_menu 直接进 screen 2）
var skipBootIntro: bool = false


func _ready() -> void:
	resetMemory()


# ---- 新档 / 读档

func savePath() -> String:
	return GamePaths.file(GamePaths.SAVE_FILE)


func hasSave() -> bool:
	return FileAccess.file_exists(savePath())


func newGame() -> void:
	resetMemory()
	save()
	changed.emit()


func continueGame() -> bool:
	if not hasSave():
		return false
	var config: ConfigFile = ConfigFile.new()
	if config.load(savePath()) != OK:
		return false
	gold = int(config.get_value("save", "gold", 0))
	stage = int(config.get_value("save", "stage", Db.balance.firstStage))
	mana = int(config.get_value("save", "mana", 0))
	cleared = bool(config.get_value("save", "cleared", false))
	justCleared = false
	var savedBag: Variant = config.get_value("save", "bag", [])
	bag = savedBag if savedBag is Array and savedBag.size() > 0 else defaultBag()
	pendingStage = 0
	pendingAdvances = false
	changed.emit()
	return true


func save() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("save", "gold", gold)
	config.set_value("save", "stage", stage)
	config.set_value("save", "mana", mana)
	config.set_value("save", "cleared", cleared)
	config.set_value("save", "bag", bag)
	config.save(savePath())


func resetMemory() -> void:
	gold = 0
	stage = Db.balance.firstStage
	mana = 0
	cleared = false
	justCleared = false
	bag = defaultBag()
	pendingStage = 0
	pendingAdvances = false
	lastResult = {}


func defaultBag() -> Array:
	var slots: Array = []
	for index in Db.balance.bagSlots:
		slots.append({})
	# 原版初始背包：道具 3 ×2、道具 5 ×1（GameScreen.java:314-315）
	if slots.size() > 0:
		slots[0] = {"id": 3, "uses": 2}
	if slots.size() > 1:
		slots[1] = {"id": 5, "uses": 1}
	return slots


# ---- 学校 / 关卡

func canEnterSchool(schoolId: int) -> bool:
	var schoolData: SchoolData = Db.school(schoolId)
	return schoolData != null and stage > schoolData.unlockAfterStage


## 进入学校：返回 {stage, advances}；不能进则返回 {}
## 规则同原版：只有"当前主线的学校"才推进关卡，其它学校随机打第 2/3 关刷金币
## （doc/05-progression.md §5）
@warning_ignore("integer_division")
func enterSchool(schoolId: int) -> Dictionary:
	if not canEnterSchool(schoolId):
		return {}
	var advances: bool = (stage / 10) == schoolId
	var stageId: int = stage
	if not advances:
		var candidates: Array[int] = []
		for candidate in Db.stageOrder:
			if candidate / 10 == schoolId and (candidate % 10 == 2 or candidate % 10 == 3):
				candidates.append(candidate)
		if candidates.is_empty():
			candidates = Db.stageOrder.duplicate()
		stageId = candidates.pick_random()
	pendingStage = stageId
	pendingAdvances = advances
	return {"stage": stageId, "advances": advances}


## 战斗结束：结算金币与进度，返回本场获得的金币
@warning_ignore("integer_division")
func finishBattle(won: bool, stageId: int, advances: bool) -> int:
	var earned: int = 0
	if won:
		earned = Combat.goldReward(stageId / 10)
	else:
		earned = Db.balance.goldLose
	gold += earned
	justCleared = false

	if won and advances and not cleared and stageId == stage:
		var nextId: int = Db.nextStage(stageId)
		if nextId == 0:
			cleared = true
			justCleared = true
		else:
			stage = nextId

	lastResult = {
		"won": won,
		"gold": earned,
		"stage": stageId,
		"cleared": cleared,
		"justCleared": justCleared,
	}
	pendingStage = 0
	save()
	changed.emit()
	return earned


func schoolName(schoolId: int) -> String:
	return tr("SCHOOL_%d" % schoolId)
