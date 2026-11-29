extends Node2D
## 开场序列 + 标题 + 主菜单 + 新档菜单 + 设置 + 说明。
##
## 对应原版画面（doc/00-overview §3）：
##   -1 logo / -2 发行商 / 1 标题 / 2 主菜单 / -88 新档 / 4 Configuration / 5 Instructions
##
## 为什么合成一个场景：这些都是"按一下往前走"的小画面，拆成六个几乎空的 .tscn
## 不划算；见 code_design.md §6.3 与 doc/07 §7 的取舍说明。

enum Phase { Logo, Splash, Title, Menu, NewGame, Config, Instructions }

const VILLAGE_SCENE: String = "res://scene/village/village.tscn"
const LOGO_SECONDS: float = 1.4
const SPLASH_SECONDS: float = 1.8
## 主菜单 4 项（原版 screen 2：y = 46/76/106/136，行距 30，光标 (6, i*30+6)）
const MENU_TOP: float = 46.0
const MENU_STEP: float = 30.0
const MENU_COUNT: int = 4
## 新档菜单 2 项（screen -88：y = 74/108）
const NEW_TOP: float = 74.0
const NEW_STEP: float = 34.0
const NEW_COUNT: int = 2

var phase: Phase = Phase.Logo
var timer: float = LOGO_SECONDS
var menuIndex: int = 0
var newIndex: int = 0
var configIndex: int = 0
var insIndex: int = 0

@onready var logo: Sprite2D = $logo
@onready var splash: Node2D = $splash
@onready var bgMm: Sprite2D = $bgMm
@onready var titleArt: Sprite2D = $titleArt
@onready var playButton: Sprite2D = $playButton
@onready var playHit: Control = $playHit
@onready var menuRoot: Node2D = $menuRoot
@onready var menuLabels: Array[Label] = [
	$menuRoot/m1, $menuRoot/m2, $menuRoot/m3, $menuRoot/m4,
]
@onready var menuCursor: Sprite2D = $menuRoot/cursor
@onready var newRoot: Node2D = $newRoot
@onready var newLabels: Array[Label] = [$newRoot/n1, $newRoot/n2]
@onready var newCursor: Sprite2D = $newRoot/cursor
@onready var configRoot: Node2D = $configRoot
@onready var soundOn: Label = $configRoot/soundOn
@onready var soundOff: Label = $configRoot/soundOff
@onready var vibOn: Label = $configRoot/vibOn
@onready var vibOff: Label = $configRoot/vibOff
@onready var godOn: Label = $configRoot/godOn
@onready var godOff: Label = $configRoot/godOff
@onready var speedValue: Label = $configRoot/speedValue
@onready var configCursor: Sprite2D = $configRoot/cursor
@onready var insRoot: Node2D = $insRoot
@onready var insTabs: Array[Label] = [$insRoot/tab1, $insRoot/tab2, $insRoot/tab3]
@onready var insCursor: Sprite2D = $insRoot/cursor
@onready var insBody: Label = $insRoot/bodyLabel
@onready var insRowBgs: Array[ColorRect] = [
	$insRoot/rowBg0, $insRoot/rowBg1, $insRoot/rowBg2, $insRoot/rowBg3,
]
@onready var insRowIcons: Array[Sprite2D] = [
	$insRoot/rowIcon0, $insRoot/rowIcon1, $insRoot/rowIcon2, $insRoot/rowIcon3,
]
@onready var insRowTexts: Array[Label] = [
	$insRoot/rowText0, $insRoot/rowText1, $insRoot/rowText2, $insRoot/rowText3,
]
@onready var hintLabel: Label = $hintLabel


func _ready() -> void:
	# 鼠标点选：菜单项与设置行直接用 Label 收点击，PLAY 用一块透明 Control
	menuLabels[0].gui_input.connect(onMenuClicked.bind(0))
	menuLabels[1].gui_input.connect(onMenuClicked.bind(1))
	menuLabels[2].gui_input.connect(onMenuClicked.bind(2))
	menuLabels[3].gui_input.connect(onMenuClicked.bind(3))
	newLabels[0].gui_input.connect(onNewClicked.bind(0))
	newLabels[1].gui_input.connect(onNewClicked.bind(1))
	insTabs[0].gui_input.connect(onTabClicked.bind(0))
	insTabs[1].gui_input.connect(onTabClicked.bind(1))
	insTabs[2].gui_input.connect(onTabClicked.bind(2))
	playHit.gui_input.connect(onPlayClicked)
	# 从村庄 / 暂停菜单回主菜单时跳过 logo 与闪屏（原版 goto_menu 直接进 screen 2）
	if Game.skipBootIntro:
		Game.skipBootIntro = false
		phase = Phase.Menu
		menuIndex = 0
	else:
		Audio.play(Audio.Sfx.Logo)
	applyPhase()


# ---- 阶段切换

func advance() -> void:
	match phase:
		Phase.Logo:
			phase = Phase.Splash
			timer = SPLASH_SECONDS
		Phase.Splash:
			phase = Phase.Title
		Phase.Title:
			phase = Phase.Menu
			menuIndex = 0
		_:
			return
	applyPhase()


func applyPhase() -> void:
	logo.visible = phase == Phase.Logo
	splash.visible = phase == Phase.Splash
	var onTitleBg: bool = phase != Phase.Logo and phase != Phase.Splash
	bgMm.visible = onTitleBg
	titleArt.visible = phase == Phase.Title
	playButton.visible = phase == Phase.Title
	playHit.visible = phase == Phase.Title
	menuRoot.visible = phase == Phase.Menu
	newRoot.visible = phase == Phase.NewGame
	configRoot.visible = phase == Phase.Config
	insRoot.visible = phase == Phase.Instructions
	hintLabel.visible = onTitleBg
	refreshMenu()
	refreshNew()
	refreshConfig()
	refreshInstructions()
	refreshHint()


func refreshHint() -> void:
	match phase:
		Phase.Menu, Phase.NewGame:
			hintLabel.text = tr("HINT_TITLE")
		Phase.Config:
			hintLabel.text = tr("CFG_HINT")
		Phase.Instructions:
			hintLabel.text = tr("INS_HINT")
		_:
			hintLabel.text = tr("HINT_TITLE")


func refreshMenu() -> void:
	var names: Array[String] = [
		tr("MENU_PLAY"), tr("MENU_INSTRUCTIONS"), tr("MENU_CONFIG"), tr("MENU_QUIT"),
	]
	for index in menuLabels.size():
		menuLabels[index].text = "%d.%s" % [index + 1, names[index]]
	menuCursor.position = Vector2(6.0, MENU_TOP + MENU_STEP * menuIndex + 6.0)


func refreshNew() -> void:
	newLabels[0].text = "1." + tr("MENU_NEW_GAME")
	var hasSave: bool = Game.hasSave()
	newLabels[1].text = "2." + (tr("MENU_CONTINUE") if hasSave else tr("MSG_NO_SAVE"))
	newLabels[1].modulate = Color.WHITE if hasSave else Color(0.5, 0.5, 0.5)
	newCursor.position = Vector2(4.0, NEW_TOP + NEW_STEP * newIndex + 8.0)


func refreshConfig() -> void:
	$configRoot/soundName.text = tr("CFG_SOUND")
	$configRoot/vibName.text = tr("CFG_VIBRATION")
	$configRoot/speedName.text = tr("CFG_SPEED")
	$configRoot/godName.text = tr("CFG_INVINCIBLE")
	paintToggle(soundOn, soundOff, Settings.soundOn)
	paintToggle(vibOn, vibOff, Settings.vibrationOn)
	paintToggle(godOn, godOff, Settings.invincible)
	speedValue.text = "[ %d ]" % Settings.speedLevel
	configCursor.position = Vector2(8.0, float(configRowY(configIndex)) + 8.0)


## 开启的那半蓝色、关掉的那半灰色（原版 GameScreen.java:1094-1134）
func paintToggle(onLabel: Label, offLabel: Label, enabled: bool) -> void:
	var active: Color = Color.BLUE
	var dim: Color = Color(0.5, 0.5, 0.5)
	onLabel.text = "ON /"
	offLabel.text = "off" if enabled else "OFF"
	onLabel.modulate = active if enabled else dim
	offLabel.modulate = dim if enabled else active


## 原版四行的 y：Sound 66 / Vibration 102 / Speed 174 / Invincible 210
func configRowY(index: int) -> int:
	match index:
		0:
			return 66
		1:
			return 102
		2:
			return 174
		_:
			return 210


func refreshInstructions() -> void:
	insTabs[0].text = "1." + tr("INS_CONTROLS")
	insTabs[1].text = "2." + tr("INS_OFFENSE")
	insTabs[2].text = "3." + tr("INS_DEFENSE")
	insCursor.position = Vector2(4.0, float(insIndex * 34 + 44))

	# 第 1 页是纯文字（按键）；第 2/3 页画**道具图标 + 说明**（原版 screen -33 就是 drawImage(itemN.png)）
	var showIcons: bool = insIndex > 0
	insBody.visible = not showIcons
	insBody.text = buildInstructions(0)
	for index in insRowBgs.size():
		insRowBgs[index].visible = showIcons
		insRowIcons[index].visible = showIcons
		insRowTexts[index].visible = showIcons
	if showIcons:
		refreshItemRows(1 if insIndex == 1 else 5)


## 4 行道具：图标 + 说明文字（不写名字，和原版一致）
func refreshItemRows(startId: int) -> void:
	for offset in insRowIcons.size():
		var itemId: int = startId + offset
		insRowIcons[offset].texture = Db.itemIcon(itemId)
		insRowTexts[offset].text = tr("ITEM_%d_DESC" % itemId)


## 第 1 页的按键说明（第 2/3 页是图标行，见 refreshItemRows）
func buildInstructions(index: int) -> String:
	if index > 0:
		return ""
	return "%s      ←→\n%s      ↓\n%s      按两次\n%s      3" % [
		tr("INS_MOVE"), tr("INS_SPECIAL"), tr("INS_THROW"), tr("INS_ITEMS"),
	]


# ---- 输入

func confirmMenu() -> void:
	match menuIndex:
		0:
			phase = Phase.NewGame
			newIndex = 0
			applyPhase()
		1:
			phase = Phase.Instructions
			insIndex = 0
			applyPhase()
		2:
			phase = Phase.Config
			configIndex = 0
			applyPhase()
		3:
			get_tree().quit()


func confirmNew() -> void:
	if newIndex == 0:
		Game.newGame()
	elif not Game.continueGame():
		return
	get_tree().change_scene_to_file(VILLAGE_SCENE)


func handleMenuInput(event: InputEvent) -> void:
	if event.is_action("ui_up"):
		menuIndex = (menuIndex - 1 + MENU_COUNT) % MENU_COUNT
		refreshMenu()
	elif event.is_action("ui_down"):
		menuIndex = (menuIndex + 1) % MENU_COUNT
		refreshMenu()
	elif event.is_action("ui_accept"):
		confirmMenu()
	elif event.is_action("ui_cancel") or event.is_action("back"):
		phase = Phase.Title
		applyPhase()


func handleNewInput(event: InputEvent) -> void:
	if event.is_action("ui_up") or event.is_action("ui_down"):
		newIndex = (newIndex + 1) % NEW_COUNT
		refreshNew()
	elif event.is_action("ui_accept"):
		confirmNew()
	elif event.is_action("ui_cancel") or event.is_action("back"):
		phase = Phase.Menu
		applyPhase()


func handleConfigInput(event: InputEvent) -> void:
	if event.is_action("ui_up"):
		configIndex = (configIndex - 1 + 4) % 4
		refreshConfig()
	elif event.is_action("ui_down"):
		configIndex = (configIndex + 1) % 4
		refreshConfig()
	elif event.is_action("ui_left") or event.is_action("ui_right"):
		var right: bool = event.is_action("ui_right")
		match configIndex:
			0:
				Settings.setSound(not right)
			1:
				Settings.setVibration(not right)
			2:
				Settings.setSpeedLevel(Settings.speedLevel + (1 if right else -1))
			3:
				Settings.setInvincible(not right)
		refreshConfig()
	elif event.is_action("ui_accept") or event.is_action("ui_cancel") or event.is_action("back"):
		phase = Phase.Menu
		applyPhase()


func handleInstructionsInput(event: InputEvent) -> void:
	if event.is_action("ui_up"):
		insIndex = (insIndex - 1 + 3) % 3
		refreshInstructions()
	elif event.is_action("ui_down"):
		insIndex = (insIndex + 1) % 3
		refreshInstructions()
	elif event.is_action("ui_accept") or event.is_action("ui_cancel") or event.is_action("back"):
		phase = Phase.Menu
		applyPhase()


# ---- 鼠标点选

func onPlayClicked(event: InputEvent) -> void:
	if UiInput.isLeftClick(event):
		advance()


func onMenuClicked(event: InputEvent, index: int) -> void:
	if not UiInput.isLeftClick(event):
		return
	menuIndex = index
	refreshMenu()
	confirmMenu()


func onNewClicked(event: InputEvent, index: int) -> void:
	if not UiInput.isLeftClick(event):
		return
	newIndex = index
	refreshNew()
	confirmNew()


func onTabClicked(event: InputEvent, index: int) -> void:
	if not UiInput.isLeftClick(event):
		return
	insIndex = index
	refreshInstructions()


# ---- Godot 内置虚函数放最后

func _physics_process(delta: float) -> void:
	if phase == Phase.Logo or phase == Phase.Splash:
		timer -= delta
		if timer <= 0.0:
			advance()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.is_action("cycle_language"):
		Settings.cycleLocale()
		applyPhase()
		return

	match phase:
		Phase.Logo, Phase.Splash:
			advance()
		Phase.Title:
			if event.is_action("ui_accept") or event.is_action("ui_cancel"):
				advance()
		Phase.Menu:
			handleMenuInput(event)
		Phase.NewGame:
			handleNewInput(event)
		Phase.Config:
			handleConfigInput(event)
		Phase.Instructions:
			handleInstructionsInput(event)
