extends Node
## 界面设置与持久化（user://settings.cfg）：语言 + 音效开关。
##
## 翻译本身来自 i18n/strings.csv（Godot 的 CSV→Translation 导入器生成
## strings.en.translation / strings.zh_CN.translation，已在 project.godot 里注册）。
## 这里只负责"选哪个语言 / 开不开音效 + 记住它"。

const PATH: String = "user://settings.cfg"
## 可切换的语言，顺序即切换顺序。加语言时：CSV 加一列 + 这里加一项。
const LOCALES: Array[String] = ["en", "zh_CN"]

var soundOn: bool = true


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


# ---- 音效

func setSound(enabled: bool) -> void:
	soundOn = enabled
	saveSettings()


# ---- 持久化

func loadSettings() -> void:
	var config: ConfigFile = ConfigFile.new()
	if config.load(PATH) != OK:
		return
	var locale: String = str(config.get_value("ui", "locale", ""))
	if not locale.is_empty():
		TranslationServer.set_locale(locale)
	soundOn = bool(config.get_value("audio", "soundOn", true))


func saveSettings() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.load(PATH)      # 保留其它字段
	config.set_value("ui", "locale", TranslationServer.get_locale())
	config.set_value("audio", "soundOn", soundOn)
	config.save(PATH)
