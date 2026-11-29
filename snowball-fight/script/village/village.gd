extends Node2D
## 村庄：十字街道上走动，进商店买东西、进学校开打。
##
## 坐标是**原版村庄坐标（128×160 设计单位）**，绘制时统一 ×2，
## 与 doc/05-progression.md §1 完全一致：
##   起点 (57,65)；横向 y==65 且 x∈[22,92]；纵向 x∈{43,71} 且 y∈[34,90]
##   横向步长 7、纵向步长 8
##
## 本类**不负责**进度推进（Game.enterSchool）与商店定价（Db.itemsOfShop）。

const BATTLE_SCENE: String = "res://scene/battle/battle.tscn"
const TITLE_SCENE: String = "res://scene/boot/title.tscn"
const START_COL: int = 57
const START_ROW: int = 65
const STEP_COL: int = 7
const STEP_ROW: int = 8
const H_MIN: int = 22
const H_MAX: int = 92
const V_MIN: int = 34
const V_MAX: int = 90

## 商店美术：shop0 = 道具店（道具 1–4），shop1 = 药妆店（道具 5–8）。
## 这个对应关系容易搞反：GameScreen.java:485-489 里 m_mode 1 → shop0，
## 而 shop0 画的是石头/冰球这些攻击道具，正好对上（用画面内容交叉验证过）。
const SHOP_ITEM_TEX: Texture2D = preload("res://assets/sprites/shop0.png")
const SHOP_DRUG_TEX: Texture2D = preload("res://assets/sprites/shop1.png")

## -1 = 空地；0 = 药妆店；1 = 道具店；2..5 = 学校 1..4；100 = 未解锁
var mode: int = -1
var schoolId: int = 0
var heroCol: int = START_COL
var heroRow: int = START_ROW

var shopOpen: bool = false
## 1 = 道具店(1..4)，0 = 药妆店(5..8)
var shopKind: int = 1
var shelf: int = 0
## 0 = BUY，1 = EXIT
var menuIndex: int = 0
var toastTime: float = 0.0
## 已经请求回主菜单
var leaving: bool = false

@onready var hero: Sprite2D = $hero
@onready var hintLabel: Label = $hud/hintLabel
@onready var goldLabel: Label = $hud/goldLabel
@onready var bannerBg: ColorRect = $hud/bannerBg
@onready var bannerLabel: Label = $hud/bannerLabel
@onready var shopRoot: Node2D = $hud/shop
@onready var shopImage: Sprite2D = $hud/shop/shopImage
@onready var shopCursor: ShopCursor = $hud/shop/cursor
@onready var priceLabel: Label = $hud/shop/priceLabel
@onready var shopGoldLabel: Label = $hud/shop/priceGoldLabel
@onready var nameLabel: Label = $hud/shop/nameLabel
## 未解锁的学校：原版用 school.png 盖成灰色，再盖掉房顶的彩色小旗
@onready var locks: Array[Sprite2D] = [$lockNorthern, $lockWestern, $lockSouthern]
@onready var flagPatches: Array[ColorRect] = [
	$flagNorthern, $flagWestern, $flagSouthern,
]
@onready var shelfHits: Array[Control] = [
	$hud/shop/shelfHit0, $hud/shop/shelfHit1, $hud/shop/shelfHit2, $hud/shop/shelfHit3,
]
@onready var menuBuy: Control = $hud/shop/menuBuy
@onready var menuExit: Control = $hud/shop/menuExit


func _ready() -> void:
	# 鼠标点选：货架 4 格 + BUY / EXIT
	for index in shelfHits.size():
		shelfHits[index].gui_input.connect(onShelfClicked.bind(index))
	menuBuy.gui_input.connect(onMenuClicked.bind(0))
	menuExit.gui_input.connect(onMenuClicked.bind(1))
	placeHero()
	updateBuilding()
	refreshLocks()
	refreshText()


# ---- 走动

func moveHero(deltaCol: int, deltaRow: int) -> void:
	var nextCol: int = heroCol + deltaCol
	var nextRow: int = heroRow + deltaRow
	if deltaRow != 0:
		# 纵向只能在 x=43 / 71 这两条街上走
		if heroCol != 43 and heroCol != 71:
			return
		if nextRow < V_MIN or nextRow > V_MAX:
			return
	else:
		# 横向只能在 y=65 的主街上走
		if heroRow != 65:
			return
		if nextCol < H_MIN or nextCol > H_MAX:
			return
	heroCol = nextCol
	heroRow = nextRow
	placeHero()
	updateBuilding()


func placeHero() -> void:
	hero.position = Vector2(heroCol * 2, heroRow * 2)


## 原版 check_building（GameScreen.java:2111-2135）
func updateBuilding() -> void:
	mode = -1
	schoolId = 0
	if heroCol == 43 and heroRow == 41:
		mode = 0
	elif heroCol == 71 and heroRow == 41:
		mode = 1
	elif heroCol == 92 and heroRow == 65:
		setSchool(1)
	elif heroCol == 71 and heroRow == 89:
		setSchool(2)
	elif heroCol == 43 and heroRow == 89:
		setSchool(3)
	elif heroCol == 22 and heroRow == 65:
		setSchool(4)
	refreshBanner()


func setSchool(id: int) -> void:
	schoolId = id
	mode = (id + 1) if Game.canEnterSchool(id) else 100


func interact() -> void:
	match mode:
		0, 1:
			openShop(mode)
		2, 3, 4, 5:
			var result: Dictionary = Game.enterSchool(mode - 1)
			if not result.is_empty():
				get_tree().change_scene_to_file(BATTLE_SCENE)
		_:
			pass    # 空地 / 未解锁：什么都不做


## 回主菜单（原版村庄的左软键 / OPTIONS）
func goTitle() -> void:
	if leaving:
		return
	leaving = true
	Game.skipBootIntro = true
	get_tree().change_scene_to_file(TITLE_SCENE)


# ---- 表现

func refreshText() -> void:
	goldLabel.text = "%s %d" % [tr("HUD_GOLD"), Game.gold]
	hintLabel.text = tr("HINT_SHOP") if shopOpen else tr("HINT_VILLAGE")
	refreshBanner()
	if shopOpen:
		refreshShop()


func refreshBanner() -> void:
	var text: String = ""
	match mode:
		0:
			text = tr("SHOP_DRUG")
		1:
			text = tr("SHOP_ITEM")
		2, 3, 4, 5:
			text = Game.schoolName(mode - 1)
		100:
			text = tr("VILLAGE_NO_ADMITTANCE")
	var showBanner: bool = not text.is_empty() and not shopOpen
	bannerLabel.text = text
	bannerLabel.visible = showBanner
	bannerBg.visible = showBanner


## 没解锁的学校画成灰色（原版 screen 3 的 imgSchool 叠加，doc/05 §2）
func refreshLocks() -> void:
	var schoolIds: Array[int] = [4, 3, 2]
	for index in locks.size():
		var locked: bool = not Game.canEnterSchool(schoolIds[index])
		locks[index].visible = locked
		flagPatches[index].visible = locked


# ---- 商店

func openShop(kind: int) -> void:
	shopOpen = true
	shopKind = kind
	shelf = 0
	menuIndex = 0
	shopImage.texture = SHOP_DRUG_TEX if kind == 0 else SHOP_ITEM_TEX
	shopRoot.visible = true
	hintLabel.text = tr("HINT_SHOP")
	bannerLabel.visible = false
	bannerBg.visible = false
	refreshShop()


func closeShop() -> void:
	shopOpen = false
	shopRoot.visible = false
	hintLabel.text = tr("HINT_VILLAGE")
	refreshBanner()


func shopItems() -> Array[ItemData]:
	return Db.itemsOfShop("drug" if shopKind == 0 else "item")


func refreshShop() -> void:
	var items: Array[ItemData] = shopItems()
	if items.is_empty():
		return
	shelf = clampi(shelf, 0, items.size() - 1)
	var itemData: ItemData = items[shelf]
	priceLabel.text = str(itemData.price)
	shopGoldLabel.text = str(Game.gold)
	nameLabel.text = tr("ITEM_%d" % itemData.id)

	shopCursor.setSelection(shelf, menuIndex)


## 商店里的提示放在商品名那一行，不用盖住货架
func shopToast(text: String) -> void:
	nameLabel.text = text
	toastTime = 1.4


func buy() -> void:
	var items: Array[ItemData] = shopItems()
	if items.is_empty():
		return
	var itemData: ItemData = items[shelf]
	if Game.gold < itemData.price:
		shopToast(tr("MSG_NOT_ENOUGH_GOLD"))
		return
	for entry in Game.bag:
		if not entry.is_empty() and int(entry.id) == itemData.id:
			shopToast(tr("MSG_DUP_ITEM"))
			return
	var slot: int = -1
	for index in Game.bag.size():
		if Game.bag[index].is_empty():
			slot = index
			break
	if slot < 0:
		shopToast(tr("MSG_BAG_FULL"))
		return

	Game.bag[slot] = {"id": itemData.id, "uses": itemData.uses}
	Game.gold -= itemData.price
	Game.save()
	shopToast("%s  -%d" % [tr("ITEM_%d" % itemData.id), itemData.price])
	goldLabel.text = "%s %d" % [tr("HUD_GOLD"), Game.gold]
	shopGoldLabel.text = str(Game.gold)


func onShelfClicked(event: InputEvent, index: int) -> void:
	if not shopOpen or not UiInput.isLeftClick(event):
		return
	shelf = index
	refreshShop()


func onMenuClicked(event: InputEvent, index: int) -> void:
	if not shopOpen or not UiInput.isLeftClick(event):
		return
	menuIndex = index
	refreshShop()
	if menuIndex == 1:
		closeShop()
	else:
		buy()


func handleShopInput(event: InputEvent) -> void:
	if event.is_action("ui_left"):
		shelf = maxi(0, shelf - 1)
		refreshShop()
	elif event.is_action("ui_right"):
		shelf = mini(shopItems().size() - 1, shelf + 1)
		refreshShop()
	elif event.is_action("ui_up") or event.is_action("ui_down"):
		menuIndex = 1 - menuIndex
		refreshShop()
	elif event.is_action("ui_accept"):
		if menuIndex == 1:
			closeShop()
		else:
			buy()
	elif event.is_action("ui_cancel") or event.is_action("back"):
		closeShop()


# ---- Godot 内置虚函数放最后

func _physics_process(delta: float) -> void:
	if toastTime > 0.0:
		toastTime -= delta
		if toastTime <= 0.0:
			if shopOpen:
				refreshShop()
			else:
				refreshBanner()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.is_action("cycle_language"):
		Settings.cycleLocale()
		refreshText()
		return

	if shopOpen:
		handleShopInput(event)
		return

	# 原版村庄按左软键（OPTIONS）回主菜单，见 GameScreen.java:2419-2423
	if event.is_action("pause"):
		goTitle()
		return

	if event.is_action("ui_left"):
		moveHero(-STEP_COL, 0)
	elif event.is_action("ui_right"):
		moveHero(STEP_COL, 0)
	elif event.is_action("ui_up"):
		moveHero(0, -STEP_ROW)
	elif event.is_action("ui_down"):
		moveHero(0, STEP_ROW)
	elif event.is_action("ui_accept"):
		interact()
