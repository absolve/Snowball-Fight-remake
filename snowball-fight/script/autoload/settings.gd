extends Node
## 界面与玩法设置（语言 / 音效 / 震动 / 速度 / 无敌），持久化到 settings.cfg。
##
## 文件位置由 [GamePaths] 决定：导出后放 exe 旁边，编辑器 / Web 用 `user://`。
##
## 后四项是原版 screen 4「Configuration」里的四个选项（`GameScreen.java:1091-1144`）：
## Sound / Vibration / Speed [1..5] / Invincible。

const LOCALES: Array[String] = ["en", "zh_CN"]
## 原版 Speed 1..5 对应的帧时长（ms）。默认 4，见 `GameScreen.java:383-392`。
const SPEED_MS: Array[int] = [38, 31, 24, 17, 8]
## 默认档位对应的基准 tick（本项目逻辑）
const BASE_TICK: float = 0.1

var soundOn: bool = true
var vibrationOn: bool = true
## 1（最慢）.. 5（最快），默认 4
var speedLevel: int = 4
## 原版 god_mode：true = 英雄不掉血
var invincible: bool = false


func _ready() -> void:
	loadSettings()


# ---- 语言

## 切到下一个语言，返回新的 locale 代码
func cycleLocale() -> String:
	var current: String = TranslationServer.get_locale()
	var index: int = LOCALES.find(current)
	var next: String = LOCALES[(index + 1) % LOCALES.size()] if index >= 0 else LOCALES[0]
	setLocale(next)
	return next


func setLocale(code: String) -> void:
	TranslationServer.set_locale(code)
	saveSettings()


## 界面语言的中文/英文名，用于 UI 显示（如 "ENG" / "中文"）
func localeLabel(code: String = "") -> String:
	var current: String = code if not code.is_empty() else TranslationServer.get_locale()
	if current == "zh_CN":
		return "中文"
	return "ENG"


# ---- 音效 / 震动 / 速度 / 无敌

func setSound(enabled: bool) -> void:
	soundOn = enabled
	saveSettings()


func setVibration(enabled: bool) -> void:
	vibrationOn = enabled
	saveSettings()


func setSpeedLevel(level: int) -> void:
	speedLevel = clampi(level, 1, SPEED_MS.size())
	saveSettings()


func setInvincible(enabled: bool) -> void:
	invincible = enabled
	saveSettings()


## 当前档位下一个逻辑 tick 的秒数。
## 原版是整局按 game_speed(ms) 推进；这里**以档位 4 为 0.1 秒基准**，只按比例缩放，
## 保持蓄力/AI 的可玩性（原版默认档约 17ms/tick，直接照搬会快 6 倍）。
func tickSeconds() -> float:
	var ms: int = SPEED_MS[clampi(speedLevel, 1, SPEED_MS.size()) - 1]
	return BASE_TICK * float(ms) / float(SPEED_MS[3])


# ---- 持久化

func loadSettings() -> void:
	var config: ConfigFile = ConfigFile.new()
	if config.load(settingsPath()) != OK:
		return
	var locale: String = str(config.get_value("ui", "locale", ""))
	if not locale.is_empty():
		TranslationServer.set_locale(locale)
	soundOn = bool(config.get_value("audio", "soundOn", true))
	vibrationOn = bool(config.get_value("audio", "vibrationOn", true))
	speedLevel = clampi(int(config.get_value("game", "speedLevel", 4)), 1, SPEED_MS.size())
	invincible = bool(config.get_value("game", "invincible", false))


func saveSettings() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.load(settingsPath())      # 保留其它字段
	config.set_value("ui", "locale", TranslationServer.get_locale())
	config.set_value("audio", "soundOn", soundOn)
	config.set_value("audio", "vibrationOn", vibrationOn)
	config.set_value("game", "speedLevel", speedLevel)
	config.set_value("game", "invincible", invincible)
	config.save(settingsPath())


func settingsPath() -> String:
	return GamePaths.file(GamePaths.SETTINGS_FILE)
