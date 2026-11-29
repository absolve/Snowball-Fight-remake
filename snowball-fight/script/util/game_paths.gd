class_name GamePaths
extends RefCounted
## 存档目录的解析：导出后放 **exe 所在目录**，编辑器 / Web / 直接跑工程时用 `user://`。
##
## 为什么这么分：
## - 导出的 exe 常被当"绿色版"拷来拷去，用户希望存档跟着程序走（拷走整个文件夹就带走存档）。
## - 编辑器里写 exe 目录会把工程目录弄脏；Web 根本没有"程序所在目录"这个概念。
##
## 判定依据是 [method OS.has_feature]`("template")`：只有**导出后的构建**才为 true。
## 编辑器里运行、命令行 `godot --path ...` 运行都是 false，因此都会落在 `user://`。
##
## 用 [method file] 拿完整路径，不要自己拼字符串：
## [codeblock]
## var path: String = GamePaths.file(GamePaths.SAVE_FILE)
## [/codeblock]

const SAVE_FILE: String = "save.cfg"
const SETTINGS_FILE: String = "settings.cfg"
const USER_DIR: String = "user://"
## 用来探测目录是否可写的临时文件名
const PROBE_FILE: String = ".snowball_write_test"

static var cachedDir: String = ""


## 存档目录，**保证以 "/" 结尾**（可以直接拼文件名）
static func dataDir() -> String:
	if cachedDir.is_empty():
		cachedDir = resolve()
	return cachedDir


## 拼出某个存档文件的完整路径
static func file(fileName: String) -> String:
	return dataDir() + fileName


## 纯逻辑版，方便单测：给定"是否导出 / 是否 Web / exe 目录"，返回该用哪个目录。
static func resolveFor(isExported: bool, isWeb: bool, exeDir: String) -> String:
	if isWeb or not isExported or exeDir.is_empty():
		return USER_DIR
	return exeDir.path_join("")


## 真实环境版：拿到 exe 目录后还要探测可写性（装在 Program Files 时会失败）
static func resolve() -> String:
	# macOS 的"exe"在 Foo.app/Contents/MacOS/ 里，写进去等于写进 app 包内（还会破坏签名），
	# 所以 mac 版统一用 user://。Windows / Linux 的 exe 旁边就是用户能拷走的目录。
	if OS.has_feature("macos"):
		return USER_DIR

	var dir: String = resolveFor(OS.has_feature("template"), OS.has_feature("web"),
		OS.get_executable_path().get_base_dir())
	if dir == USER_DIR:
		return dir

	var handle: FileAccess = FileAccess.open(dir + PROBE_FILE, FileAccess.WRITE)
	if handle == null:
		push_warning("[GamePaths] %s 不可写，存档改用 user://" % dir)
		return USER_DIR
	handle.close()
	DirAccess.remove_absolute(dir + PROBE_FILE)
	return dir


## 清掉缓存（改过目录设置或跑测试时用）
static func resetCache() -> void:
	cachedDir = ""
