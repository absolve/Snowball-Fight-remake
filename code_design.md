# Snowball Fight remake 代码设计规范（Code Design Guidelines）

> 本文档是本项目的**唯一编码规范**：手写代码、AI 生成代码、代码审查一律以它为准。
> 目的是让不同时间、不同人（或不同 AI）写出来的代码风格保持一致，降低阅读与维护成本。

| 项目 | 内容 |
| --- | --- |
| 适用项目 | Snowball Fight remake（Godot 4.7，GDScript，GL Compatibility，**256×320**） |
| 文档版本 | v1.0 |
| 更新日期 | 2026-11-26 |
| 主要依据 | Godot 官方《GDScript style guide》《Static typing in GDScript》+ 参考项目 `boxHead-remake` 的同名规范 |
| 数值依据 | **反编译文档见 `doc/`**（`doc/02-numbers.md`、`doc/03-enemies-bosses.md`）。数值/规则改动以 `doc/` 为准，不要凭手感改 |

> ⚠️ **务必注意**：文中标注「**本项目约定**」的条目，是对 Godot 官方风格的**有意偏离**。
> 生成或审查代码时**不要**按官方默认风格去"纠正"它（例如把 camelCase 改成 snake_case、
> 把内置虚函数挪到文件开头、把显式类型改成 `:=`），否则会破坏全文一致性。

---

## 目录

- [0. 强制规则速查（写代码前必读）](#0-强制规则速查写代码前必读)
- [1. 格式规范](#1-格式规范)
- [2. 命名规范](#2-命名规范)
- [3. 类型与静态类型](#3-类型与静态类型)
- [4. 文档注释](#4-文档注释)
- [5. 代码顺序](#5-代码顺序)
- [6. 项目架构设计](#6-项目架构设计)
- [7. Godot 最佳实践](#7-godot-最佳实践)
- [8. 本项目专属约定](#8-本项目专属约定)
- [9. 提交前审查清单](#9-提交前审查清单)

---

## 0. 强制规则速查（写代码前必读）

> 完整细节见后续章节；这里是压缩版，写代码前扫一眼。

1. **节点在场景里建，不在代码里搭**（§6.3）：能预置的结构写进 `.tscn`；
   只有运行期才确定数量的（雪球、敌人、特效）才用 `PackedScene` / `Sprite2D.new()` 实例化。
2. **禁止占用 Godot 内置名**（§2.2）：`name`、`position`、`scale`、`text`、`size` 等
   不能当变量名/参数名。
3. **`.tscn` / `.tres` 里不能写 `#` 注释**（§6.3），写了直接 `Parse Error`。
4. **所有声明写显式类型**（§3.1）：成员 / 参数 / 返回值都要，**不用 `:=`**。
5. **脚本顺序**（§5.1）：常量 → `@export` → 成员 → `@onready` → `_ready` → 自定义函数 → 内置虚函数。
6. **不要用正则在 `.tscn` 里改结构**：节点块这类用编辑器或整体重写。

> 下面 13 条是最容易"跑偏"的地方，生成代码前先过一遍。

| # | 规则 | 备注 |
| --- | --- | --- |
| 1 | 函数、变量用 **camelCase** | 官方是 snake_case，**本项目不用** |
| 2 | 常量用 **CONSTANT_CASE**、类名用 **PascalCase** | 见 §2 |
| 3 | 不得占用 Godot 内置名 | 如 `position`/`scale`/`name`/`visible`/`text`/`size` |
| 4 | 顺序：`常量 → @export → 成员变量 → @onready → _ready → 自定义函数 → 其它内置虚函数放最后` | 本项目约定，与官方相反 |
| 5 | 成员 / 参数 / 返回值**显式声明类型**；局部变量可省略类型；**不用 `:=` 推断** | 见 §3.1 |
| 6 | 私有成员 / 私有函数**不加 `_` 前缀**（引擎回调除外） | `var attackDelay`、`func spawnFx()` |
| 7 | 场景能设的属性在**编辑器 Inspector** 里设 | 不要全塞进代码 |
| 8 | 节点名用 **camelCase** | 与脚本里的 `$hud/heroHpBg` 保持一致 |
| 9 | 缩进 **Tab**、行宽 ≤ 100、**UTF-8 无 BOM**、**LF** 换行 | 见 §1.1 |
| 10 | 注释符号后**必须一个空格**：`# 文字`、`## 文字` | 被注释掉的代码除外：`#print(...)` |
| 11 | **`.tscn` / `.tres` 里绝对不能写 `#` 注释** | 会整个资源加载失败，见 §6.3 |
| 12 | 玩家可见文案走 `tr()` + `i18n/strings.csv` | 不硬编码中文/英文 |
| 13 | 成员声明**连续写，中间不空行** | 同一类别内部不空行；类别之间可空一行，见 §1.3 |

---

## 1. 格式规范

### 1.1 文件与编码

- 换行用 **LF**（`\n`），不要 CRLF。
- 文件结尾保留**一个**换行。
- 编码 **UTF-8，无 BOM**。
  > **⚠️ 踩过的坑（本项目真踩过）**：用 PowerShell `Set-Content -Encoding UTF8` 改 `.tscn`
  > 会写入 **UTF-8 BOM**，Godot 直接报 `Parse Error: Expected '['`，场景加载不出来。
  > 脚本化改 `.tscn` 时务必用 `UTF8Encoding($false)` / Python `encoding="utf-8"`（默认无 BOM）。
- 缩进用 **Tab**，不用空格。
- 编辑器内可 `Ctrl + Alt + L` 格式化。

### 1.2 缩进

- 每个代码块比外层多一级缩进。
- 换行的**连续行**用**两级**缩进，以便与普通代码块区分。
- **例外**：数组、字典、枚举的续行只用**一级**缩进。

```gdscript
# 好：普通连续行用 2 级缩进
var speed: float = clampf(ratio * 2.5,
		ratio * 1.2, 999.0)

# 好：数组 / 字典 / 枚举用 1 级缩进
const HERO_FRAMES: Array[Texture2D] = [
	preload("res://assets/sprites/hero0.png"),
	preload("res://assets/sprites/hero1.png"),
]
```

### 1.3 空行

- 函数之间空**两行**；函数内部用**一行**分隔逻辑段落。
- 成员声明块内部（signal/enum/const/export/var/@onready）**不空行**。
- 例外：**不同类别**的成员块之间可以空一行（例如 `@export` 块 → `@onready` 块）。
- `##` 文档注释紧贴它所描述的成员。

### 1.4 行宽

- 单行**不超过 100 字符**，尽量控制在 80 以内。

### 1.5 一行一语句

```gdscript
# 好
if heroHp <= 0:
	die()

# 坏
if heroHp <= 0: die()
```

唯一例外是三元表达式：

```gdscript
nextPhase = Phase.Clear if won else Phase.Defeat
```

### 1.6 多行语句排版

长条件、长表达式用**括号**换行（优于反斜杠），并把 `and` / `or` 放在**续行行首**。

```gdscript
if (
		heroCol >= minCol and heroCol <= maxCol
		and not isHeroFrozen()
):
	pass
```

### 1.7 不要多余的括号

```gdscript
# 好
if isHeroFrozen():
	return

# 坏
if (isHeroFrozen()):
	return
```

### 1.8 布尔运算符

用 `and` / `or` / `not`，不要 `&&` / `||` / `!`。

### 1.9 注释

- 普通注释用 `#`、文档注释用 `##`，符号后**必须跟一个空格**。
- 被注释掉的**代码不加空格**：`#print("disabled")`。
- 优先把注释写在**独立一行**；行尾注释只用于很短的说明。
- 注释用中文，说明**为什么**这么做，而不是复述代码在做什么。
- **数值型常量旁必须注明出处**（原版行号或 `doc/` 章节），便于日后对照校正。
  例：`const PAUSE_TICKS: int = 7  # 原版 e_move_ai 的原地停顿（doc/03 §3.1）`

### 1.10 空白 / 引号 / 数字

- 运算符两侧、逗号后各留一个空格；不要为"对齐"加多余空格。
- 字符串默认用**双引号**；仅当能减少转义时才用单引号。
- 浮点数不省略前后 0：写 `0.234`、`13.0`。
- 十六进制用小写：`0xff0000`。
- 大数字用下划线分隔：`1_234_567`。

### 1.11 尾随逗号

多行数组 / 字典 / 枚举的最后一项**加尾随逗号**；单行列表**不加**。

---

## 2. 命名规范

### 2.1 总表

| 对象 | 本项目约定 | 示例 |
| --- | --- | --- |
| 函数 | **camelCase** | `func resolveShot()` |
| 变量 | **camelCase** | `var attackDelay` |
| 私有函数 / 变量 | **camelCase，不加 `_` 前缀** | `var hasHit`、`func swing()` |
| 常量 | **CONSTANT_CASE** | `const TICK: float = 0.1` |
| 类名 `class_name` | **PascalCase** | `class_name Enemy` |
| 节点名 | **camelCase** | `heroHpBg`、`itemIcon0` |
| 枚举名 | 见 §2.1.1 | `Phase`、`ItemData.Kind` |
| 枚举成员 | **PascalCase** | `Phase.Play`、`Kind.Snowball` |
| 信号 | **camelCase，过去式** | `signal enemyDied` |
| Autoload 单例 | **PascalCase** | `Db`、`Game`、`Settings`、`Audio` |
| 脚本 / 场景文件名 | **snake_case** | `battle.gd`、`enemy.tscn` |

> **例外**：**Godot 引擎回调必须保留 `_` 前缀**（`_ready`、`_process`、`_physics_process`、
> `_unhandled_input`、`_exit_tree`、`_notification`、`_init` 等），它们由引擎按名字调用，改名即失效。

#### 2.1.1 枚举名的风格跟使用方式走

- **作为「类型」使用**（`Phase.Play`、`ItemData.Kind.Snowball`）→ 枚举名 **PascalCase**。
  这是本项目的主要形式，因为它首先是个类型名。
- **挂在单例下使用**（`Game.enemyState.Idle` 这种）→ 枚举名 camelCase，成员仍 PascalCase。

本项目现有枚举全部属于前一种：

```gdscript
enum Phase { Play, Clear, Defeat }

# 用法
if phase == Phase.Play:
	return
```

### 2.2 禁止占用 Godot 内置名（强制）

自定义变量 / 函数**不得**与 Godot 内置属性、方法、常量、信号重名，否则会产生遮蔽（shadowing）警告。

常见必须避开的名称（非完整清单）：

- **节点通用**：`name`、`owner`、`process_mode`、`scene_file_path`
- **`Node2D`**：`position`、`global_position`、`rotation`、`scale`、`skew`、`transform`、`z_index`、`visible`、`modulate`
- **`Control`**：`size`、`pivot_offset`、`focus_mode`、`theme`、`text`
- **`Sprite2D`**：`texture`、`frame`、`hframes`、`vframes`、`offset`、`flip_h`
- **常见方法**：`get`、`set`、`connect`、`call`、`free`、`queue_free`、`duplicate`、`to_string`
- **全局函数**：`abs`、`min`、`max`、`clamp`、`lerp`、`randf`、`randi`、`print`、`range`、`sign`、`snapped`

> 拿不准就去 Godot 类文档里搜同名项；编辑器出现 “shadowed variable” 警告即说明已踩线。
> 本项目里 `var hintLabel`（而不是 `var hint`）、`var gold`（而不是 `var money`）都是安全的；
> `var position`、`var texture` 会遮蔽，必须换名。

### 2.3 函数参数不得与成员变量同名（强制）

```gdscript
# ❌ 错：参数 hp 遮蔽了 Enemy.hp 成员
func setup(col: int, row: int, hp: int) -> void:
	hp = hp                          # 改的是参数，成员永远是 0

# ✅ 对：换个更具体的参数名
func setup(col: int, row: int, startHp: int) -> void:
	hp = startHp
```

| 场景 | 做法 |
|---|---|
| 参数与成员同名 | 给参数换个更具体的名字（`hp` → `startHp`、`ticks` → `durationTicks`） |
| 参数确实用不到 | 加下划线前缀（`_delta`、`_fromExplosion`） |
| 布尔参数 | 用 `is` / `has` / `can` / `from` 开头（`isDead`、`fromExplosion`） |

---

## 3. 类型与静态类型

### 3.1 所有声明都写显式类型（本项目约定）

> 官方风格是「能推断就用 `:=`」，**本项目相反**：为了可读性与统一，
> **成员变量、函数参数、返回值**一律写显式类型。
> **局部变量**可以省略类型（`var count = 0`），但**也不要写 `:=`**。

```gdscript
# 好
@export var stageId: int = 11
var heroCol: int = 12
var target: Enemy = null
var enemies: Array[Enemy] = []

const HERO_FRAMES: Array[Texture2D] = [preload("res://assets/sprites/hero0.png")]

func heal(amount: int) -> void:
	pass

func sum(a: float, b: float) -> float:
	return a + b
```

```gdscript
# 坏：用 := 或干脆不写类型
@export var stageId := 11
func heal(amount):
	pass
```

### 3.2 具体类型标注

- 变量 / 参数 / 返回值：`名字: 类型`；返回类型用 `-> 类型`。
- 数组元素类型：`Array[Vector2]`；字典键值类型：`Dictionary[String, int]`。
  **不支持嵌套**，如 `Array[Array[int]]` 是非法的。
- 成员变量至少写 `Array` / `Dictionary`，不要留裸 `var`（局部变量除外）。
- `$路径` 无法被推断类型，必须显式声明：

```gdscript
@onready var hero: Sprite2D = $field/hero
```

- `Dictionary` 取值是 `Variant`：需要具体类型时显式转换（`int(...)`、`str(...)`、`float(...)`）。

### 3.3 空值安全

- 用 `as` 强转会**静默变 `null`**：拿到结果后必须判空再使用。
- 对象可能已被释放时，先用 `is_instance_valid()` 判断再访问。
- `Resource` 表查不到时返回 `null`：调用方要么判空，要么用 `Db` 的校验兜住。

### 3.4 建议开启的警告

「项目设置 → Debug → GDScript」中启用 `UNTYPED_DECLARATION`、`INFERRED_DECLARATION`
以及 `UNSAFE_*` 系列，让编辑器帮忙盯住类型问题。

---

## 4. 文档注释

### 4.1 写法

- 文档注释用 `##`，写在**被说明成员的正上方**。
- 脚本级：第一段一句话说明职责，第二段写清它**不负责**什么 / 依赖谁。
- 普通块内注释用 `#`；只有会被导出到文档的内容才用 `##`。

```gdscript
extends Node2D
## 战斗场景主控。
##
## 逻辑按原版 tick（10 Hz）推进，所有 AI 时序、状态时长、开火节拍都直接照抄
## doc/02 §7 的 tick 数。数值来自 Db，文字全部走 tr()。
```

### 4.2 特殊标记

| 用途 | 标记 |
| --- | --- |
| 已弃用 | `@deprecated` / `@deprecated: 请改用 [AnotherClass]。` |
| 实验性 | `@experimental` |

### 4.3 交叉引用

文档注释内用 BBCode 引用其它符号：`[method _ready]`、`[member hp]`、`[signal enemyDied]`、`[Enemy]`。

---

## 5. 代码顺序

### 5.1 脚本内顺序（本项目约定）

> **本项目约定**：常量/导出/成员在前，`_ready` 之后先写**自定义函数**，
> 其它 Godot 内置虚函数（`_process` / `_physics_process` / `_unhandled_input` …）**放最后**。
> 这与官方推荐**正好相反**——生成代码时不要"纠正"它。

```text
01. @tool / @icon
02. class_name
03. extends
04. ## 类文档注释
05. signals
06. enums
07. constants
08. @export 变量
09. 普通成员变量（public 在前，private 在后；private 不加 `_` 前缀）
10. @onready 变量
11. _ready()（或初始化函数）
12. 自定义函数（public 在前，private 在后）
13. 其它 Godot 内置虚函数 / 回调（放最后）：
      _init / _enter_tree / _process / _physics_process /
      _input / _unhandled_input / _notification / _exit_tree ……
14. 内部类（inner class）
```

```gdscript
class_name Enemy
extends Node2D
## 小怪 / Boss 的共用实现。

signal died(enemy: Enemy)

enum MoveState { Idle, Pause, Horiz, Vert, Cooldown }

const PAUSE_TICKS: int = 7

var col: int = 0
var hp: int = 30

@onready var sprite: Sprite2D = $sprite

func _ready() -> void:
	pass

# ---- 自定义函数放前面 ----
func takeDamage(amount: int) -> void:
	hp -= amount


# ---- Godot 内置虚函数放最后 ----
func _process(delta: float) -> void:
	pass
```

### 5.2 成员变量与局部变量

- 只在单个方法里用到的值，**不要**提成成员变量，就写成局部变量。
- 局部变量**就近声明**，靠近首次使用处。
- `@onready` 只用于缓存节点引用，不要在 `_init` 里用 `$路径`。

---

## 6. 项目架构设计

### 6.1 目录结构

```text
Snowball-Fight-remake/            # 仓库根（本文档所在位置）
├── doc/                          # 逆向文档（数值与规则的依据）+ 工具
├── snowball-fight/               # Godot 工程根（project.godot 所在）
│   ├── assets/                   # 原版素材 + 动画资源：sprites/ audio/ frames/
│   ├── i18n/                     # strings.csv（CSV→Translation）
│   ├── data/                     # 数值表：balance.tres / schools/ / stages/ / items/
│   ├── script/                   # 脚本，按类别分子目录（与 scene/ 一一对应）
│   │   ├── autoload/             # settings.gd / game.gd / audio.gd
│   │   ├── data/                 # balance_data / school_data / stage_data / item_data / db
│   │   ├── boot/                 # title.gd
│   │   ├── village/              # village.gd
│   │   └── battle/               # battle.gd / enemy.gd / combat.gd
│   └── scene/                    # 场景，按类别分子目录（与 script/ 同名对应）
│       ├── autoload/             # audio.tscn（音效单例的宿主场景）
│       ├── boot/                 # title.tscn
│       ├── village/              # village.tscn
│       └── battle/               # battle.tscn / enemy.tscn
```

规则：

1. **`script/` 与 `scene/` 的目录结构一一对应**，同名子目录。
2. **新文件放对应类别的子目录**；移动/改名后必须同步更新所有引用
   （`preload` / `load` 的 `res://` 路径、`.tscn` 的 `[ext_resource path]`、
   `project.godot` 的 autoload 与 `run/main_scene`、`change_scene_to_file` 的字符串）。
   **`.gd.uid` 边车要一起搬。**
3. 数据表（`data/*.tres`）不是场景，放在工程根的 `data/`；`script/data/` 只放它们的类。
4. 场景名与脚本名尽量对应（`battle.tscn` ↔ `battle.gd`）。

> **移动文件的标准做法**：改完跑 `godot --headless --path snowball-fight --import`，
> 确认没有 `Parse Error` / `Failed to load`，再跑一次 `--quit-after 200` 确认无 `SCRIPT ERROR`。

### 6.2 数据与逻辑分离（本项目重点）

- **所有玩法数值都在 `data/*.tres`**，代码里不出现魔法数字。
  `Db` 负责加载、查表、以及启动时自校验（`validate()`）。
- 新增一条数据**只改表、不改逻辑**。例如加一种道具 = 加一个 `item_N.tres` + CSV 两行。
- 曲线与公式用**纯函数**表达（`Combat.shotDamage()`、`BalanceData.rowsHitBy()`），便于校对 `doc/`。
- `Db.validate()` 的断言写进 `_ready()`，表不自洽时 `push_error`，不要静默带病运行。

### 6.3 节点与属性设置（本项目约定）

> **节点一律在 `.tscn` 里创建，不要在脚本里用 `Node.new()` + `add_child()` 去搭结构。**

| 情况 | 做法 |
|---|---|
| 结构固定、场景里能预置的节点（背景、HUD、面板、英雄） | **`.tscn` 里创建** |
| 数量和内容在运行期才确定（雪球、敌人、命中特效） | 代码实例化 `PackedScene` / `Sprite2D.new()` |

```gdscript
# 好：节点在场景里，脚本只拿引用
@onready var hero: Sprite2D = $field/hero

# 坏：场景里本来就能画出来，却在代码里造
hero = Sprite2D.new()
add_child(hero)
```

- 位置、尺寸、颜色、层级、锚点等**静态属性** → 在 Inspector 里设。
- 只有**运行期才确定**的值（HP 条宽度、选中框位置）才在代码里设置。
- **Autoload 也是节点**：需要子节点时做成 `.tscn`（如 `scene/autoload/audio.tscn`），
  不要用脚本 `new()` 出来。

**动画也进资源**：角色的帧序列配成 `SpriteFrames`（`.tres`），节点用 `AnimatedSprite2D`；
脚本只调 `sprite.play(&"idle")`，**不要**在脚本里 `preload` 一串贴图再手动换帧。

> **⚠️ 场景资源文件里不能写注释。** `.tscn` / `.tres` 不支持 `#` 注释，
> 写了整个资源 `Parse Error`。要留说明就写进脚本的 `##`、本文档或 `doc/`。
> 同理，脚本化改 `.tscn` 时不要引入 **UTF-8 BOM**（见 §1.1）。

### 6.4 单例（Autoload）

| 单例 | 职责 |
|---|---|
| `Db` | 数值表加载 + 查询 + 启动自校验 |
| `Game` | 进度与存档：金币 / 关卡 / 魔力 / 通关 / 背包 |
| `Settings` | 语言与音效开关（路径见 §6.8） |
| `Audio` | 事件音效（单播放器，同原版） |

- 用 **PascalCase** 命名，跨场景直接访问。
- 单例之间不要强耦合；对外用 `signal` 暴露事件。
- **Autoload 的枚举值不是编译期常量**，用它做 key 的表只能写 `var`，不能写 `const`。

### 6.5 信号驱动

- 模块间通信优先用 `signal`，少用直接引用。
- 信号名用**过去式 + camelCase**：`enemyDied`。
- 在 `_ready()` 里连接；回调命名 `onXxxYyy`（camelCase）。
- 连接到节点的信号会在节点释放时自动断开，无需手动 `disconnect`。

### 6.7 输入（本项目约定）

> **所有按键都必须是 `project.godot` 的 `[input]` 里的动作**，
> 脚本里**禁止**出现 `physical_keycode` / `KEY_*` 常量。改键只在 InputMap 里改。

```gdscript
# 好
if event.is_action("restart"):
	get_tree().reload_current_scene()

# 坏：键码写死，改键要翻代码
if event.physical_keycode == KEY_R:
	get_tree().reload_current_scene()
```

| 动作 | 默认键 | 用途 |
|---|---|---|
| `move_left` / `move_right` | ←→ / A D | 移动 |
| `throw` | ↑ / W / 空格 / Z | 蓄力投掷 |
| `special` | ↓ / S | 特殊攻击 |
| `item_menu` | 3 / Tab | 打开道具菜单 |
| `pause` / `back` | Esc / Backspace | 暂停 / 返回 |
| `restart` | R | 重开本场 |
| `cycle_language` | F2 | 中英切换 |
| `dev_stage_prev` / `dev_stage_next` | `[` / `]` | 开发用切关卡 |

菜单导航直接用 Godot 内置的 `ui_up` / `ui_down` / `ui_left` / `ui_right` / `ui_accept` / `ui_cancel`
（它们同样是 InputMap 动作，只是引擎自带）。

**鼠标点选**：

- 可点的区域一律用场景里的 `Control`（`mouse_filter = 0`）+ `gui_input`，位置在检视器里摆，
  不要用代码算坐标、也不要 `Rect2.has_point()` 手搓命中。
- 只关心"左键按下"：统一用 `UiInput.isLeftClick(event)` 过滤（`gui_input` 会把移动、
  滚轮、右键都送进来）。
- `Label` 默认 `mouse_filter = IGNORE`，要让它可点就把这个值改成 `0`。
- 鼠标坐标经 `canvas_items` 拉伸自动映射到 256×320 虚拟像素，不需要自己换算。

### 6.6 国际化

- 所有玩家可见文案用 `tr()`，文案集中在 `i18n/strings.csv`（`keys,en,zh_CN`）。
- key 命名：`MSG_` / `HUD_` / `HINT_` / `ITEM_{id}` / `STATUS_` / `SHOP_` / `SCHOOL_{id}`。
- **不要**把翻译结果缓存到成员变量（切换语言不会重载场景，缓存会变旧）；
  用「比较 `TranslationServer.get_locale()` 是否变化」来触发刷新。
- 加 key 后必须跑一次 `python doc/tools/check_i18n.py`（漏 key 不报错，只会在界面上显示原文 key）。

---

### 6.8 存档路径（本项目约定）

存档位置**不能写死 `user://`**，统一走 [GamePaths]（`script/util/game_paths.gd`）：

| 运行方式 | 位置 |
|---|---|
| 导出的 exe（Windows / Linux） | **exe 所在目录**（绿色版：拷走整个文件夹就带走存档） |
| macOS 导出 | `user://`（写进 `.app` 包内会破坏签名） |
| 编辑器里跑 / 命令行跑工程 | `user://` |
| Web | `user://`（浏览器虚拟文件系统） |

```gdscript
# 好
config.save(GamePaths.file(GamePaths.SAVE_FILE))

# 坏：写死 user://，导出后用户找不到存档
config.save("user://save.cfg")
```

- 判定依据是 `OS.has_feature("template")`——只有**导出后的构建**为 true。
- exe 目录会先探测可写性（装在 `Program Files` 时会失败），不可写就自动退回 `user://`，
  不会静默丢档。
- 新增存档文件时在 `GamePaths` 里加一个常量，不要在各处拼字符串。

## 7. Godot 最佳实践

### 7.1 节点引用

- 用 `@onready` + `$路径` 缓存节点引用，不要在 `_process` 里反复 `get_node()`。
- `$路径` 只在父节点**已就绪**（`_ready` 之后）时才可用，`_init` 里不能用。

### 7.2 生命周期与性能

- 不需要每帧更新的节点，用 `set_process(false)` / `set_physics_process(false)` 关掉回调。
- 移动 / 淡出优先用 `Tween`，少在 `_process` 里手写插值。
- 计时用 `Timer` 或 `await get_tree().create_timer(秒).timeout`；固定步进的逻辑用累加器（§8.1）。
- `_process` / `_physics_process` 里避免分配对象（新建 `Vector2`、数组、拼接字符串）。

### 7.3 资源加载

- 固定路径的资源用 `preload()`（编译期加载，路径写错立即报错）。
- 只有运行期才知道路径的才用 `load()`。
- 频繁复用的场景 / 资源缓存到常量，不要每次使用都 `load`。
- ⚠️ `preload` 的路径是**硬编码**的：移动场景文件后务必同步改。

### 7.4 信号连接

```gdscript
func _ready() -> void:
	enemy.died.connect(onEnemyDied)
```

- 优先在代码里 `.connect()`（便于检索）。
- ⚠️ 在**编辑器**里连的信号，方法名写死在 `.tscn` 的 `[connection ... method=...]` 里，改名时必须一起改。

### 7.5 安全与健壮性

- 对象可能已被释放时，先用 `is_instance_valid(node)` 判断再访问。
- 节点 `free()` 之后读取它的成员**不会报错，但会静默变 `null`**。
- `await` 之后要确认目标仍然有效，再继续操作（本项目的 `scheduleExit()` 就会检查 `sceneChanged`）。
- 释放节点用 `queue_free()`，不要直接 `free()`。
- 需要下一帧再执行用 `call_deferred()`。
- 除法/取模前先确认分母不为 0。

---

## 8. 本项目专属约定

### 8.1 逻辑帧率 = 原版 tick = 10 Hz

- `const TICK: float = 0.1`，用累加器在 `_physics_process` 里推进：

```gdscript
func _physics_process(delta: float) -> void:
	tickAcc += delta
	while tickAcc >= TICK:
		tickAcc -= TICK
		if phase == Phase.Play and itemMode == 0:
			tick()
```

- **所有 AI 时序、状态时长、开火节拍直接用原版 tick 数**（`doc/02 §7`），不要再做二次换算。
- 连续量（蓄力）走 `_process(delta)` 按秒累积，不受 tick 影响。

> 踩过的坑：`cycle`（开火周期）一度把 `1.8`（秒）当 `18`（tick）用，
> 结果敌人永远开不了火。**秒和 tick 不要混用**，`BalanceData` 里存秒的字段名以 `_seconds` 结尾。

### 8.2 坐标

- 视口固定 **256×320**，整数倍缩放、最近邻采样。
- 战斗格：**1 列 = 10 像素**（`column_width`），敌人行 `y = row * 10 + 10`，英雄 `y = 166`。
- 敌人雪球的水平坐标用**设计坐标**（1 列 = 5），与原版 `doc/03 §4` 的漂移表同单位。

### 8.3 命名后缀约定

| 后缀 | 含义 |
|---|---|
| `...Seconds` | 秒 |
| `...Ticks` | 原版 tick 数 |
| `...Col` / `...Row` | 战斗格坐标 |
| `...Label` | `Label` 节点引用（避免与 `text` 之类混淆） |
| `...Fx` | 纯视觉特效 |

---

## 9. 提交前审查清单

- [ ] 命名：函数/变量 camelCase，常量 CONSTANT_CASE，类 PascalCase，信号过去式。
- [ ] 私有成员**没有** `_` 前缀；Godot 引擎回调**保留** `_`。
- [ ] 没有与 Godot 内置名（属性 / 方法 / 全局函数）重名。
- [ ] 成员变量 / 参数 / 返回值类型全部显式声明；**无 `:=` 推断**；局部变量可省略类型。
- [ ] 脚本顺序：`常量 → @export → 成员 → @onready → _ready → 自定义函数 → 其它内置虚函数放最后`。
- [ ] 静态属性都在场景 Inspector 里设置，没有堆在代码里。
- [ ] 数值来自 `data/*.tres`，没有新增魔法数字；改数值已与 `doc/02-numbers.md` 核对。
- [ ] 按键全部走 InputMap 动作，脚本里没有 `physical_keycode` / `KEY_*`。
- [ ] 鼠标可点区域是场景里的 `Control` + `gui_input`，并用 `UiInput.isLeftClick()` 过滤。
- [ ] 玩家可见文案走 `tr()`，并且 `i18n/strings.csv` 里有对应 key（跑过 `check_i18n.py`）。
- [ ] Tab 缩进、行宽 ≤ 100、**UTF-8 无 BOM**、LF 换行。
- [ ] 注释：`#` / `##` 后有空格；`##` 写在成员上方；常量旁注明出处。
- [ ] 无 `get_node()` 出现在 `_process`；无用回调已 `set_process(false)`。
- [ ] 节点释放 / `await` 之后访问做了有效性判断；除法做了除零保护。
- [ ] **移动或改名文件后**，所有引用（`preload` / `[ext_resource]` / autoload / main_scene /
      `change_scene_to_file`）已同步更新，`.gd.uid` 一起搬。
- [ ] `.tscn` / `.tres` 里**没有 `#` 注释**，且文件**没有 BOM**。
- [ ] 跑过 `python doc/tools/check_style.py`，0 问题。
- [ ] 跑过 `godot --headless --path snowball-fight --import`，无 `Parse Error`；
      并跑过 `--quit-after 200`，无 `SCRIPT ERROR`。
