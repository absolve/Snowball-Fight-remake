extends Node2D
## 开场序列 + 标题 + 新档菜单 + 设置（一个场景 5 个阶段）。
##
## 对应原版四个画面（doc/00-overview §3）：logo（screen -1）、发行商闪屏（-2）、
## 标题（1）、New Game / Saved Game（-88），外加原版设置画面（4）里的音效开关。
##
## 为什么合成一个场景：这些都是"按一下往前走"的小画面，拆成五个几乎空的 .tscn
## 不划算；见 code_design.md §6.3 与 doc/07 §7 的取舍说明。

enum Phase { Logo, Splash, Title, Menu, Settings }

const VILLAGE_SCENE: String = "res://scene/village/village.tscn"
const LOGO_SECONDS: float = 1.4
const SPLASH_SECONDS: float = 1.8
const MENU_STEP: float = 32.0
const MENU_TOP: float = 68.0
const MENU_COUNT: int = 3        ## New Game / Saved Game / Settings
const SETTINGS_STEP: float = 30.0
const SETTINGS_ROW_TOP: float = 98.0

var phase: Phase = Phase.Logo
var timer: float = LOGO_SECONDS
var menuIndex: int = 0
var settingsRow: int = 0

@onready var logo: Sprite2D = $logo
@onready var splash: Node2D = $splash
@onready var bgMm: Sprite2D = $bgMm
@onready var titleArt: Sprite2D = $titleArt
@onready var playButton: Sprite2D = $playButton
@onready var menuRoot: Node2D = $menuRoot
@onready var newLabel: Label = $menuRoot/newLabel
@onready var savedLabel: Label = $menuRoot/savedLabel
@onready var settingsLabel: Label = $menuRoot/settingsLabel
@onready var menuCursor: Sprite2D = $menuRoot/cursor
@onready var settingsRoot: Node2D = $settingsRoot
@onready var settingsTitle: Label = $settingsRoot/titleLabel
@onready var langName: Label = $settingsRoot/langName
@onready var langValue: Label = $settingsRoot/langValue
@onready var soundName: Label = $settingsRoot/soundName
@onready var soundValue: Label = $settingsRoot/soundValue
@onready var settingsCursor: Sprite2D = $settingsRoot/cursor
@onready var hintLabel: Label = $hintLabel
@onready var playHit: Control = $playHit


func _ready() -> void:
	# 鼠标点选：菜单项与设置行直接用 Label 收点击，PLAY 用一块透明 Control
	newLabel.gui_input.connect(onMenuItemClicked.bind(0))
	savedLabel.gui_input.connect(onMenuItemClicked.bind(1))
	settingsLabel.gui_input.connect(onMenuItemClicked.bind(2))
	langName.gui_input.connect(onSettingsRowClicked.bind(0))
	langValue.gui_input.connect(onSettingsRowClicked.bind(0))
	soundName.gui_input.connect(onSettingsRowClicked.bind(1))
	soundValue.gui_input.connect(onSettingsRowClicked.bind(1))
	playHit.gui_input.connect(onPlayClicked)
	applyPhase()
	Audio.play(Audio.Sfx.Logo)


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
	bgMm.visible = phase == Phase.Title or phase == Phase.Menu or phase == Phase.Settings
	titleArt.visible = phase == Phase.Title
	playButton.visible = phase == Phase.Title
	playHit.visible = phase == Phase.Title
	menuRoot.visible = phase == Phase.Menu
	settingsRoot.visible = phase == Phase.Settings
	hintLabel.visible = phase != Phase.Logo and phase != Phase.Splash
	refreshMenu()
	refreshSettings()


func refreshMenu() -> void:
	newLabel.text = tr("MENU_NEW_GAME")
	var hasSave: bool = Game.hasSave()
	savedLabel.text = tr("MENU_CONTINUE") if hasSave else tr("MSG_NO_SAVE")
	savedLabel.modulate = Color.WHITE if hasSave else Color(0.5, 0.5, 0.5)
	settingsLabel.text = tr("MENU_SETTINGS")
	menuCursor.position = Vector2(6.0, MENU_TOP + MENU_STEP * menuIndex - 2.0)
	hintLabel.text = tr("HINT_TITLE")


func refreshSettings() -> void:
	settingsTitle.text = tr("MENU_SETTINGS")
	langName.text = tr("SETTINGS_LANG")
	langValue.text = Settings.localeLabel()
	soundName.text = tr("SETTINGS_SOUND")
	soundValue.text = tr("SETTINGS_ON") if Settings.soundOn else tr("SETTINGS_OFF")
	settingsCursor.position = Vector2(6.0, SETTINGS_ROW_TOP + SETTINGS_STEP * settingsRow)
	hintLabel.text = tr("SETTINGS_HINT")


# ---- 输入处理

func confirm() -> void:
	match menuIndex:
		0:
			Game.newGame()
			get_tree().change_scene_to_file(VILLAGE_SCENE)
		1:
			if Game.continueGame():
				get_tree().change_scene_to_file(VILLAGE_SCENE)
		2:
			phase = Phase.Settings
			settingsRow = 0
			applyPhase()


func handleMenuInput(event: InputEvent) -> void:
	if event.is_action("ui_up"):
		menuIndex = (menuIndex - 1 + MENU_COUNT) % MENU_COUNT
		refreshMenu()
	elif event.is_action("ui_down"):
		menuIndex = (menuIndex + 1) % MENU_COUNT
		refreshMenu()
	elif event.is_action("ui_accept"):
		confirm()
	elif event.is_action("ui_cancel"):
		phase = Phase.Title
		applyPhase()


func handleSettingsInput(event: InputEvent) -> void:
	if event.is_action("ui_up") or event.is_action("ui_down"):
		settingsRow = 1 - settingsRow
		refreshSettings()
	elif event.is_action("ui_left") or event.is_action("ui_right"):
		if settingsRow == 0:
			Settings.cycleLocale()
		else:
			Settings.setSound(not Settings.soundOn)
		refreshMenu()
		refreshSettings()
	elif event.is_action("ui_accept") or event.is_action("ui_cancel"):
		phase = Phase.Menu
		applyPhase()


# ---- 鼠标点选

func onMenuItemClicked(event: InputEvent, index: int) -> void:
	if not UiInput.isLeftClick(event):
		return
	menuIndex = index
	refreshMenu()
	confirm()


## 鼠标没有左右键可分，点一下就切换
func onSettingsRowClicked(event: InputEvent, row: int) -> void:
	if not UiInput.isLeftClick(event):
		return
	settingsRow = row
	if row == 0:
		Settings.cycleLocale()
	else:
		Settings.setSound(not Settings.soundOn)
	refreshMenu()
	refreshSettings()


func onPlayClicked(event: InputEvent) -> void:
	if not UiInput.isLeftClick(event):
		return
	advance()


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
		refreshMenu()
		refreshSettings()
		return

	match phase:
		Phase.Logo, Phase.Splash:
			advance()
		Phase.Title:
			if event.is_action("ui_accept") or event.is_action("ui_cancel"):
				advance()
		Phase.Menu:
			handleMenuInput(event)
		Phase.Settings:
			handleSettingsInput(event)
