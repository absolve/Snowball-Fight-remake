# 07 · Godot 重制方案

> 目标：用 Godot 4 复刻《SnowBall Fight》的完整流程与手感。
> 前置阅读：[00-overview](00-overview.md)（架构）、[01-gameplay](01-gameplay.md)（规则）、
> [02-numbers](02-numbers.md)（数值）。

## 1. 原则

1. **先 1:1 复刻，再改良**。原作的数值曲线（HP 106 / 伤害 12 / 敌伤 8–14）
   是围绕“10 秒一局、每关 1–2 分钟”调的，先照抄才能判断哪里该改。
2. **逻辑与表现分离**。原版最大的技术债是“绘制函数里改状态”
   （`draw_enemy` 里推进死亡计时并判胜负）。Godot 版必须 update 归 update、draw 归 draw。
3. **数值全部数据化**。原版把平衡散落在 30 多个方法里，重制要能在一个表里调。
4. **保留原作的“怪”**：蓄力决定射程（`real ≈ 8 − 目标行`）、道具菜单会暂停游戏、
   敌人雪球带漂移。这些是它的辨识度所在。

## 2. 技术选型

| 项 | 选择 | 理由 |
|---|---|---|
| 引擎 | Godot **4.4+**（4.2+ 也可） | 与参考项目 boxHead-remake 一致 |
| 语言 | **GDScript** | 项目规模小（约 3–5k 行），迭代速度优先 |
| 基准分辨率 | **256 × 320** | 直接复用现有 2× 素材，零换算 |
| 缩放 | `stretch/mode = canvas_items`, `aspect = keep`, 整数倍 | 像素完美 |
| 渲染 | Compatibility（GL Compatibility） | 2D 像素游戏，兼容性最好 |
| 逻辑帧率 | **10 Hz = 原版 tick**（见 §6） | 常量可直接照抄 doc/02，不用二次换算 |

## 3. 项目结构

仿照参考项目 boxHead-remake 的布局：**Godot 工程放在独立子目录，文档留在仓库根**。

```
Snowball-Fight-remake/            ← 仓库根
├── README.md
├── doc/                          # ✅ 逆向文档（不在 Godot 工程内，不会被引擎导入）
│   ├── 00-overview.md … 07-godot-port-plan.md
│   ├── images/                   #   示意图 + 各里程碑截图
│   └── tools/java_class_probe.py
└── snowball-fight/               # ★ Godot 工程（用 Godot 打开这个目录）
    ├── project.godot             #   256×320 / 整数缩放 / 输入映射 / 三个 autoload
    ├── assets/                   #   原版素材 + 动画资源（见 assets/README.md）
    │   ├── sprites/  audio/  111 张 PNG + 8 个 WAV
    │   └── frames/       *.tres（SpriteFrames 动画配置）
    ├── data/                     #   数值表（.tres，可在检视器里直接改）
    │   ├── balance.tres
    │   ├── schools/  school_1..4.tres
    │   ├── stages/   stage_11..44.tres（13 个，只收可玩序列）
    │   └── items/    item_1..8.tres
    ├── i18n/                     #   本地化：strings.csv（CSV→Translation 导入）
    ├── code_design.md 在仓库根，不在工程内
    ├── script/
    │   ├── autoload/             #   settings.gd（语言/音效）、game.gd（进度+存档）、audio.gd（音效）
    │   ├── data/                 #   BalanceData / SchoolData / StageData / ItemData / Db
    │   ├── boot/                 #   title.gd（logo → 发行商 → 标题 → 新档菜单）
    │   ├── village/              #   village.gd（走动 + 建筑判定 + 商店）
    │   ├── player/               #   player.gd（移动/蓄力/投掷/血量/魔力/状态/动画）
    │   └── battle/               #   battle.gd（编排）/ enemy.gd / combat.gd（纯判定）
    └── scene/
        ├── autoload/             #   audio.tscn（音效单例的宿主场景）
        ├── boot/                 #   title.tscn
        ├── village/              #   village.tscn
        ├── player/               #   player.tscn（动画见 assets/frames/player_frames.tres）
        └── battle/               #   battle.tscn / enemy.tscn（动画见 assets/frames/）
```

还没建的（按里程碑再加，不提前占位）：
`scene/result/`（胜负演出，目前并在 Battle 里）。

> 数据层已经可用：`Db.balance.heroHp`、`Db.stage(13).bossHp`、`Db.item(3).status`、
> `Db.nextStage(14)`。启动时会自动校验并在有问题时 `push_error`（见 §5.2）。

素材已经就位（命令留作记录，换机器时用）：

```powershell
$src = '<原版解包目录>'          # 放 .png / .wav 的那个文件夹
$proj = '.\snowball-fight'
Copy-Item "$src\*.png" -Destination "$proj\assets\sprites\"
Copy-Item "$src\*.wav" -Destination "$proj\assets\audio\"
```

## 4. 分辨率与缩放

`project.godot` 已经按这张表配好了：

```ini
[display]
window/size/viewport_width = 256
window/size/viewport_height = 320
window/size/window_width_override = 768     # 3×
window/size/window_height_override = 960
window/stretch/mode = "canvas_items"
window/stretch/aspect = "keep"
window/stretch/scale_mode = "integer"       # 只允许整数倍，像素不糊

[rendering]
renderer/rendering_method = "gl_compatibility"
textures/canvas_textures/default_texture_filter = 0   # Nearest
```

- 素材本身是 2× 设计尺寸，所以 256×320 画布 = 原版 128×160 的 2 倍，
  **所有原版坐标可以直接照抄**（`h_x*10`、`166`、`(0,220)` 等）。
- 1080p 下 ×4 会略微超出（1024×1280 在高度上够），全屏时用 `keep` 自动黑边。
- `scale_mode = "integer"` 是为了像素完美；如果想铺满不规则窗口，改成 `"fractional"` 即可。

## 5. 数据驱动层

原版所有数值都散在代码里，重制第一件事是把它们抽成表（数值见 [02](02-numbers.md)）。

**已经建好了**（`data/` + `script/data/`）：四个 `Resource` 类 + 26 个 `.tres` 表，
外加一个 autoload 负责加载与自校验。

| 文件 | 类型 | 内容 |
|---|---|---|
| `script/data/balance_data.gd` | `BalanceData` | 全局数值 + 时间常数 + `rowsHitBy(real)` 蓄力表 |
| `script/data/school_data.gd` | `SchoolData` | 学校 1–4：敌人 HP/伤害/解锁门槛 |
| `script/data/stage_data.gd` | `StageData` | 13 关的编成：小怪数 / Boss id / Boss HP |
| `script/data/item_data.gd` | `ItemData` | 8 件道具：价格 / 使用次数 / 伤害倍率 / 状态 |
| `script/data/db.gd` | autoload `Db` | 加载 + `validate()` + 查询辅助 |
| `data/balance.tres` | — | 唯一一份全局数值 |
| `data/schools/school_1..4.tres` | — | 4 个 |
| `data/stages/stage_11..44.tres` | — | **13 个**（只收可玩序列，不含被跳过的 21/31/41） |
| `data/items/item_1..8.tres` | — | 8 个 |

在检视器里可以直接双击任一 `.tres` 改数值，不用碰代码。

### 5.1 用法

```gdscript
var hp := Db.balance.hero_hp                  # 106
var school := Db.school(4)                    # Northern Boys：hp 66 / dmg 14
var stage := Db.stage(13)                     # 学校 1 第 3 关，Boss 1，Boss HP 40
var item := Db.item(3)                        # Ice Ball：mult 0.5 + frozen 6.5s
var next_id := Db.nextStage(14)               # 22（21 被跳过，这是原版行为）
var unlocked := Db.is_school_unlocked(2, 22)  # true
var rows := Db.balance.rows_hit_by(4)         # [3, 4, 5]
var dmg := Db.balance.hero_damage * item.damage_multiplier
```

### 5.2 自校验

`Db._ready()` 会跑 `validate()`，把表本身的自洽性问题 `push_error` 出来：

- 学校 4 个 / 关卡 13 个 / 道具 8 个
- `stage.school == id / 10`，且引用的学校存在
- `boss_hp == boss_id*10 + 30 + (school-1)*10`（**这条已经抓到过文档里的一处错误**）
- 道具的 `shop` 与 id 区间一致（1–4 道具店 / 5–8 药妆店）
- 蓄力档 → 可命中行 与 [02](02-numbers.md) §2.1 的表逐项比对
- 第一关 / 最后一关与 `balance` 一致

想手动检查时：

```gdscript
print(Db.validate())     # 空数组 = 没问题
```

> ⚠️ 这也说明了一件事：原版把 Boss HP 公式硬写在代码里、表里又抄了一遍数值，
> 一旦抄错就会像上面那样对不上。重制时**公式只留一处**（要么代码算、要么表里存），
> 另一个用校验兜底。

## 6. 逻辑帧率与时间换算

原版所有时长都是 **tick**，而 tick 的真实长度取决于设备（约 10–20 Hz）。
按“道具文案 7 秒 = 70 tick”的设计意图，取：

> **1 tick = 0.1 秒（10 Hz）**

### 实现选择：直接跑 10 Hz（已采用）

M0 时试过 20 Hz + 手动把常量翻倍，结论是**容易出错**：`cycle`（开火周期）一度
把 `1.8`（秒）当成 `18`（tick）用，敌人从此永不开火——这类错误只看代码看不出来。
所以 M1 改成 **`const TICK := 0.1`，逻辑按原版 tick 原样推进**：

```gdscript
const TICK := 0.1

func _physics_process(delta: float) -> void:
    _tick_acc += delta
    while _tick_acc >= TICK:
        _tick_acc -= TICK
        _tick()            # 里面全是原版 tick 数，不需要换算

func _process(delta: float) -> void:      # 蓄力按秒累积，视觉才顺
    if charging:
        charge = minf(charge + delta, Db.balance.charge_full_seconds)
```

好处：

- **AI 时序、状态时长、开火节拍直接照抄 `doc/02 §7`**，不需要 `*2` 之类的换算；
- 蓄力这种连续量仍按秒累积，手感不受帧率影响；
- 目前没有做补间，敌人的格子移动是 10 Hz 跳动——和原版手感一致，
  等 M3 再决定要不要用 `Tween` 插值。

代价：画面是 10 Hz 的离散跳动。如果之后想更顺，**只补间、不改 tick**：
在 `_tick()` 里记录目标格，渲染时 `lerp` 过去即可。

| 原版 tick | 秒 | 用途 |
|---|---|---|
| 3 | 0.3 | 投掷动画 |
| 4 | 0.4 | 受击闪白 |
| 10 | 1.0 | 敌人倒地 |
| 15 | 1.5 | Boss 移动冷却 |
| 18 / 21 | 1.8 / 2.1 | 敌人开火周期 |
| 20 | 2.0 | 负面状态 / 入场动画 / 敌人移动冷却 |
| 50 + 46 | 9.6 | 特殊攻击过场 |
| 65 | 6.5 | 冻结 |
| 70 | 7.0 | 懵 |
| 75 | 7.5 | 重球懵 |
| 80 | 8.0 | 特殊攻击 3 档懵 |
| 101 | 10.1 | 失败演出 |

**蓄力**是唯一按秒走的量：原版 `snow_pw` 每 tick +1、上限 22、`real = snow_pw/3`，
重制版按 `charge_full_seconds`（2.2 秒）线性累积再换算成 `real`，
见 `Combat.charge_to_real()`。

## 7. 场景与状态机

原版用一个 `int screen` 在单文件里 switch。Godot 版**按"一个可游玩场景一个 .tscn"**拆，
而不是"一个 screen 一个场景"——实测下来后者会造出一堆只有一张图 + 一个按键的空场景：

| 原版 screen | 实际实现 | 说明 |
|---|---|---|
| `-1` logo / `-2` 发行商 / `1` 标题 / `-88` 新档 | **`scene/boot/title.tscn`**（4 个 phase） | 全是"按一下往前走"，合成一屏；见 §13 的取舍 |
| `3` 村庄 / `31` 商店 | **`scene/village/village.tscn`** | 商店是村庄上的一个覆盖面板（`hud/shop`），不需要独立场景 |
| `6` 战斗 / `8→9` 特殊攻击 | **`scene/battle/battle.tscn`** | 特殊攻击是战斗内的一个分支，不是独立场景（要访问敌人列表） |
| `200` / `201` / `300` / `-201` / `1000` | 战斗内的结算 + 2.4 秒延时后回村庄 | M3 若要胜负动画，再拆 `result/` |

场景之间用 `get_tree().change_scene_to_file()` 直接切换，**共享状态放在 autoload**：

| autoload | 职责 |
|---|---|
| `Db` | 数值表（§5） |
| `Settings` | 语言与 UI 设置（§17） |
| `Game` | 进度 + 存档：`gold` / `stage` / `mana` / `cleared` / `bag`，以及 `enter_school()` / `finish_battle()` |

> 没有做 `ScreenManager`：这个规模下 `change_scene_to_file` 足够，
> 而且状态都在 autoload 里，不存在"换场景丢数据"的问题。

原版 `screen` 值 → Godot 场景的完整对照仍见 [00-overview](00-overview.md) §3。

## 8. 战斗场景的节点树

```text
Battle (Node2D)  ← script/battle/battle.gd
├── background        Sprite2D   (back1..4.png @ 0,0，图本身是 256×50)
├── field             Node2D     # 虚拟坐标原点
│   ├── snowField     ColorRect  # (0,50) 256×170 白色
│   ├── enemies       Node2D     # 运行时实例化 enemy.tscn（小怪 + Boss 都挂这里）
│   ├── projectiles   Node2D     # 运行时实例化 snowball.tscn + 命中特效
│   └── player        Player     # 实例化 player.tscn（自带 sprite / statusIcon）
└── hud               CanvasLayer
    ├── topBar        Sprite2D   (ui.png @ 0,220)
    ├── heroHpBg / heroHpFill    (10,230) 18×24
    ├── manaBar       ColorRect  (126,252)
    ├── weaponIcon    Sprite2D   (220,234)
    ├── itemIcon0..4  Sprite2D   (66/90/114/138/162 @ 224)
    ├── slotCursor    ColorRect
    ├── chargeGauge   Sprite2D   (snow_gauge.png)
    ├── bottomBar     Sprite2D   (under.png @ 0,266)
    ├── messageBg / messageLabel 横幅
    ├── hintBar / hintLabel      顶部操作提示
    ├── flash         ColorRect  特殊攻击白闪
    └── result        结算覆盖层：dim / victoryHand / art / goldLabel / resultHint
```

> 节点名一律 **camelCase**（见 code_design.md §2.1），脚本里的 `$` 路径与之对应。
> 坐标全部沿用原版公式：`enemy.position = Vector2(col*10, row*10+10)`、
> `hero.position = Vector2(heroCol*10, 166)`。**不要**改成“居中对齐”，
> 原版的像素对齐本身就是风格的一部分。

> 坐标全部沿用原版公式：`enemy.position = Vector2(e_x*10, e_y*10+10)`、
> `hero.position = Vector2(h_x*10, 166)`。**不要**改成“居中对齐”，
> 原版的像素对齐本身就是风格的一部分。

## 9. 核心算法移植

### 9.1 命中判定（英雄 → 敌人）

```gdscript
# 与原版 check_ppang 等价。返回命中的敌索引，-1 = 未命中
func resolve_shot(col: int, real: int, enemies: Array) -> int:
    for i in enemies.size():
        var e = enemies[i]
        if absi(e.col - col) > 1:
            continue
        var k := e.row
        var hit := false
        if k <= 4:
            hit = (k + real == 7 or k + real == 8)
        else:
            hit = (k + real == 8 or k + real == 9)
        if hit:
            return i
    return -1

# Boss 版本：只有 real = 2/3/4 可中，real = 2 为暴击
func resolve_boss_shot(col: int, real: int, boss) -> Dictionary:
    if absi(boss.col - col) > 1:
        return {"hit": false}
    var i := boss.row + real - 1        # boss.row 恒为 6
    if i == 7 or i == 8 or i == 9:
        return {"hit": true, "crit": i == 7}
    return {"hit": false}
```

### 9.2 敌人瞄准（漂移表）

```gdscript
# k = 英雄列 - 敌人列。返回本发雪球的每 tick 水平漂移（像素/原版tick）
func aim_drift(k: int, accurate: bool) -> int:
    if not accurate:                      # 被“懵”：丢掉预判，朝随机方向乱飘
        return _wild_drift()
    if k <= -10: return [-4, -5].pick_random()
    if k <= -6:  return [-2, -3, -4].pick_random()
    if k <= -2:  return [-1, -2, -3].pick_random()
    if k <= 1:   return [-1, 0, 1].pick_random()
    if k <= 5:   return [1, 2, 3].pick_random()
    if k <= 9:   return [2, 3, 4].pick_random()
    return 4 if randi() % 3 == 0 else 5   # k >= 10：只有 4/5 两种

# 原版 get_random1(6)：nextInt()%6，为 0 时改写成 −5
# ⇒ 返回 −5…+5 的非零整数，−5 权重 1/4，其余各 1/12
const _WILD := [-5, -5, -5, -4, -3, -2, -1, 1, 2, 3, 4, 5]   # 12 份

func _wild_drift() -> int:
    return _WILD[randi() % _WILD.size()]
```

命中窗口（敌人雪球落到英雄行时）：

```gdscript
func hits_hero(snow_x: float, hero_col: int, drift: int) -> bool:
    var d := snow_x - hero_col * 5.0
    var left  := 5.0 if drift <= 0 else 9.0
    var right := 9.0 if drift <= 0 else 5.0
    return d <= right and d >= -left
```

> ⚠️ 这套漂移值是**从字节码还原**的（反编译源码在此处不可读），
> 必须在 M0 里程碑用实机手感验证一遍（见 §13）。

### 9.3 敌人移动状态机

建议改成数据表驱动的显式状态，而不是复用原版的“魔数区间”：

```gdscript
enum MoveState { IDLE_DECIDE, PAUSE, MOVE_H, MOVE_V, COOLDOWN }

# 原版 e_move_dir 编码 → 意图
# 1..7   = PAUSE (7 tick)          → COOLDOWN (20 tick)
# 21..30 = MOVE_H(-3 列, 每3tick)  → COOLDOWN
# -21..-30 = MOVE_H(+3 列)
# 11..13 = MOVE_V(-1 行, 每2tick)  → COOLDOWN
# -11..-13 = MOVE_V(+1 行)
```

决策表照 [03-enemies-bosses](03-enemies-bosses.md) §3.2 重写成权重表；
顺便修掉原版的 4 个分支 bug。

### 9.4 特殊攻击

```gdscript
func fire_special() -> void:
    var tier := 1 if mana >= 12 else 0
    ...
    # 三档：12 / 24 / 36 门槛；dem 12 / 12 / 24
    # 结算：对全部存活敌人 + Boss 各一次 deal_damage()，然后施加状态
    for e in enemies:
        if e.alive:
            e.take_damage(base_damage)
            if tier == 2: e.apply_status("frozen", 6.5)
            if tier == 3: e.apply_status("groggy", 8.0)
```

## 10. 输入映射

按 `txt4.png` 的语义（**不要照抄 `getGameAction` 的错位数字**，见 [01](01-gameplay.md) §2）：

| Action | 键盘 | 手柄 | 触屏（手机） |
|---|---|---|---|
| `move_left` | ← / A | D-pad 左 | 左下 ◀ |
| `move_right` | → / D | D-pad 右 | 左下 ▶ |
| `throw`（按下开始蓄力 / 再按投出） | ↑ / W / Space / Z | A | 右下 大按钮 |
| `special` | ↓ / S | B | 右下 小按钮（▼） |
| `item_menu` | 3 / Tab | Y | 道具栏点击 |
| `pause` | Esc / `#` | Start | 右上 ☰ |
| `back` | Backspace | Back | 左上 ↩ |

> 手机是原作的目标平台，**触屏必须和键位同等对待**：
> 触屏的“按下 → 抬起”正好对应原版的“两段式蓄力”——
> 建议触屏用 `button_down` 开始蓄力、`button_up` 投出，
> 手感比键盘的“点两次”更自然（这是少数值得改的地方）。

## 11. 素材整理建议

原版文件名是 `boss{S}{F}.png`、`enemy{N}{F}.png` 这种拼字符串，
重制时先重命名成可读的：

```
assets/sprites/hero/idle_0..4.png          ← hero0..4
assets/sprites/hero/icon.png               ← hero_icon
assets/sprites/hero/win.png, down.png      ← hero-vic, hero-lose
assets/sprites/enemy/boy_{idle,step,down,throw}.png    ← enemy00..03
assets/sprites/enemy/girl_{idle,step,down,throw}.png   ← enemy10..13
assets/sprites/boss/penguin_blue_{...}.png             ← boss10..13
assets/sprites/boss/penguin_red_{...}.png              ← boss20..23
assets/sprites/boss/bear_{...}.png / bear_striped_{...}.png
assets/sprites/item/00_snowball.png … 08_potion.png
assets/sprites/fx/{pok,hit_small,hit_large,hero_hit,explode_s,explode_l,dizzy,ice,crit,shadow,gauge}.png
assets/sprites/ui/{hud_top,hud_bottom,options,check,play,back,select}.png
```

## 12. 存档

不要复刻“一个 int 打包三个值”的做法：

文件格式：`ConfigFile`（`[save]` 段）。位置由 `GamePaths` 决定（见 §23）：

```gdscript
# script/autoload/game.gd
func savePath() -> String:
	return GamePaths.file(GamePaths.SAVE_FILE)

func save() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("save", "gold", gold)
	config.set_value("save", "stage", stage)
	config.set_value("save", "mana", mana)
	config.set_value("save", "cleared", cleared)   # ★ 通关标记
	config.set_value("save", "bag", bag)           # ★ 原版不存背包
	config.save(savePath())
```

相比原版多存两样东西：

- `cleared`（显式通关标记）——原版用 `state == 10`，一 `init_game` 就丢了（见 [05](05-progression.md) §7）。
- `bag`——原版重启后背包被重置成“冰球 ×2 + 糖果 ×1”，多数玩家会以为存档坏了。

## 13. 里程碑

| 里程碑 | 内容 | 验收标准 |
|---|---|---|
| **M-1 骨架** ✅ | `project.godot` + `data/` 数值表 + `Db` 自校验 | **已完成**：Godot 4.7 载入无报错，`Db.validate()` 返回 0 问题 |
| **M0 手感原型** ✅ | 单个战斗场景：英雄左右移动 + 蓄力投掷 + 3 个固定靶子 + HP/伤害 | **已完成**：见下方截图与验收记录 |
| **M1 战斗完整** ✅ | 敌人 AI（移动/瞄准/开火/状态）、道具与背包、特殊攻击三档、Boss、胜负 | **已完成**：52 项自动化检查全过，见下方验收记录 |
| **M2 流程完整** ✅ | 开场序列、村庄地图、商店、学校解锁、13 关推进、存档 | **已完成**：27 项自动化检查全过，见下方验收记录 |
| **M3 打磨** ✅ | 音效、命中特效、胜负演出、设置页 | **已完成**；17 项检查全过，见下方记录 |
| **M4 原版审核** ✅ | 反编译原版 jar，逐项对照功能与数值，修移植错误，补通关图与必杀过场 | **已完成**：13 处 bug/缺失已修，差异清单与验证见 [08-audit-2026-12-04.md](08-audit-2026-12-04.md) |
| **M5（可选）** | 高清重绘、新内容（更多学校/道具）、挑战模式、必杀过场、触屏虚拟按键 | — |

### M3 验收记录

![结算：VICTORY!! + 英雄胜利姿势 + 金币](images/m3-victory.png)

![设置页：语言 / 音效](images/m3-settings.png)

**已实现**

| 模块 | 内容 |
|---|---|
| 音效 | `Audio` autoload：8 个事件沿用原版编号（logo/道具/投掷/命中/受伤/必杀/失败/胜利），**单播放器**（同原版，播新的先停旧的） |
| 音效开关 | `Settings.soundOn` → `settings.cfg`（路径见 §23）；设置页可切，关掉后 `Audio.play()` 直接返回 |
| 命中特效 | 命中 `bbang1`、石头/重球额外 `effect1` 爆炸、未命中 `pok`、英雄挨打 `h_bbang`、必杀对每个敌人爆炸 |
| 结算演出 | 胜利用 `victory.png` + `hero-vic.png`，失败用 `lose.png` + `hero-lose.png`，配金币与提示；按键或 2.8 秒回村庄 |
| 设置页 | 标题菜单第三项进入：语言（←→ 切换）、音效（开关） |
| 音效接线 | 开场 logo、投掷、命中、受伤、必杀、道具、胜利、失败 |

**自动化验证（17 项）**：音效播/关、设置页进入与两个选项的左右切换、
命中产生特效节点、命中播放音效、结算覆盖层与素材选择（victory/lose）、
英雄姿势切换、金币文案、回村延时、失败分支。

**取舍与遗留**

- `Audio` 用单播放器是**照抄原版**（`MPlay` 里先 `stop/close` 再 `play`）。
  好处是行为一致，坏处是密集命中时上一声会被截断。如果之后想要叠音，
  改成 3–4 个 `AudioStreamPlayer` 的轮询池即可，调用方不用动。
- **震动已补回**（`battle.gd` 受击时 `Input.vibrate_handheld(80)`，仅移动端生效，设置项可关）；
  **触屏虚拟按键仍未做**——菜单、商店、背包、标题可点，战斗走动与蓄力仍要键盘。
- headless 退出时如果音效还在播，Godot 会报一条
  `resources still in use at exit`（`AudioStreamWAV` 的播放句柄还没回收）。
  正常关窗口不会看到，属于 headless 退出竞态，不影响运行。
- **没做平衡微调**：没有真实试玩数据之前，改数值只是瞎调。留给试玩之后。

### M2 验收记录

![开场：标题画面（mm.png + title.png + PLAY）](images/m2-title.png)

![村庄：十字街道，起点在中央路口；顶部是操作提示与金币](images/m2-village.png)

![商店：道具店货架（道具 1–4），BUY/EXIT 与商品高亮](images/m2-shop.png)

**已实现**

| 模块 | 内容 |
|---|---|
| 开场序列 | `logo.png` 1.4 秒 → 发行商闪屏（present/sam_logo/网址）1.8 秒 → 标题 → 新档菜单；任意键可跳过 |
| 新档菜单 | New Game / Saved Game；无存档时第二项灰显并写 “NO SAVE DATA” |
| 村庄 | `village.png` 全图 + 十字街道移动（横 `y==65 & x∈[22,92]`，纵 `x∈{43,71} & y∈[34,90]`，步长 7/8） |
| 建筑判定 | 6 个交互点，站位即刷新横幅（店名 / 校名 / “禁止入内”） |
| 商店 | 两店各自 4 件货，货架高亮 + BUY/EXIT 光标 + 价格/金币；重复、满格、钱不够都有提示 |
| 进度 | 胜利 → `Db.nextStage()`；重玩旧校 → 随机第 2/3 关，只给金币不推进 |
| 存档 | `save.cfg`：gold / stage / mana / cleared / bag（比原版多存 cleared 与 bag；位置见 §23） |
| i18n | 新增 20 条文案，商店/村庄/菜单全部 `tr()` |

**自动化验证（27 项）**：新档初值、存档写盘、四校解锁门槛、锁着的学校拒绝进入、
`enter_school` 的推进/重玩分支、战斗读到 pending 关卡、通关后进度 11→12、
金币区间、魔力与背包跨场景、村庄起点与街道约束、商店购买/重复/扣款、存档往返、中英文校名。

**这次修掉的问题**

1. **商店美术与货物搞反**：`shop0.png` 画的是石头/冰球/尖锥（攻击件），
   对应 `m_mode == 1` 的 Item Shop；`shop1.png` 是绷带/药丸，对应药妆店。
   [06-assets](06-assets.md) 里原来写反了，已用画面内容交叉验证后改正。
2. **`tr()` 的 key 拼错**：菜单用了 `MENU_NO_SAVE` 而 CSV 里是 `MSG_NO_SAVE`，
   界面上直接把 key 原样显示了。**这就是 i18n 最典型的翻车方式**——
   漏 key 不会报错，只会显示一串大写英文。后续加了新 key 一律跑一遍“所有 key 都能翻译”的检查。
3. **HUD 与美术打架**：村庄底部本来就有 OPTIONS/SELECT 按钮，提示文字压在它们上面。
   改成顶部黑条 + 左提示右金币（战斗场景也是同款布局）。

### M1 验收记录

![M1：Boss（蓝企鹅）已就位、左侧小怪挨了一发（灰=已失去）、魔力条 26/36、道具槽有冰球和糖果、界面为中文](images/m1-battle.png)

**已实现**

| 模块 | 内容 |
|---|---|
| 关卡实例化 | 按 `StageData` 生成 2–4 个小怪 + Boss，出生位置与开火节拍照 `doc/03 §2/§5` 的随机区间 |
| 敌人移动 | `Moves{IDLE,PAUSE,HORIZ,VERT,COOLDOWN}` 显式状态机；决策表按 `doc/03 §3.2`，含“夹击靠拢”规则 |
| 敌人开火 | 全局 `tick_count` 与每人 `fire_tick`（8/17/20/4、Boss 2）；2/3 概率出手；周期 18/21 tick |
| 瞄准漂移 | `Combat.aim_drift(k, accurate)`，7 段分支，被“懵”后退化成 `WILD_DRIFT` 乱飘 |
| 命中窗口 | `Combat.hits_hero`：`drift<=0` 时左 5 右 9，否则左 9 右 5 |
| 敌人状态 | 懵（准度退化）/ 冻（不能动、不能开火），各自 tick 计时；头顶显示 `hyo0/hyo1` |
| Boss | 只横移、1 列/2 tick、15 tick 冷却；1/2 号 50% 带武器、3/4 号必带；只有 `real=2/3/4` 能打，`real=2` 暴击 +5 |
| 道具 | 5 格背包、不可重复、攻击件 2 发 / 防御件 1 个；`wp` 附魔下一击并在结算时消耗（投空也消耗） |
| 道具菜单 | 暂停整局；左右选格、开火使用、再按道具键关闭 |
| 特殊攻击 | 12/24/36 三档门槛，全屏结算 + 群控（档 2 冻结 65、档 3 懵 80）；`mana` 归零、白闪 |
| 胜负 | 全灭 → CLEAR + 金币；HP ≤ 0 → DEFEAT；两者都停表并显示结果 |
| i18n | 全部 UI 文案走 `tr()`，中/英可一键切换（见 §17） |

**自动化验证（52 项，临时场景脚本跑完即删）**：漂移表取值域、命中窗口两侧差异、
6 种武器的伤害与状态、魔力增长曲线、特殊攻击三档门槛、Boss 暴击、
关卡实例化（HP/背包/初始道具）、投掷结算、附魔消耗、道具使用、全屏伤害、
胜负与金币区间、敌人 60 tick 内确实开过火、`tick_count` 不越界、中英文本切换。

**过程中抓到的三个问题**

1. **开火周期单位混用**：`cycle` 取了 `balance.fire_cycle_small = 1.8`（秒）却当 tick 用，
   结果 `tick_count` 每 tick 就被清零，`tick_count == fire_tick` 永远不成立
   ⇒ **敌人一次都不会开火**。测试里“60 tick 内投过雪球”这条直接失败了。
   改成 `int(round(seconds / TICK))`。
2. **`Enemy.play_throw()` 漏实现**：出手时调用会抛 `Nonexistent function`，
   因为 GDScript 的运行时错误不会中断整个循环，画面看着正常、日志里全是红色。
   这也是为什么每次改动都要跑一遍带 `SCRIPT ERROR` 过滤的验证，而不是只看“没崩”。
3. **测试里伪造输入的方式不对**：用 `Input.action_press()` / `action_release()`
   直接改状态，`is_action_just_released()` 会因为帧边界漏掉（表现为“松手了但没投出”）。
   正确做法是注入事件，走和真实按键同一条路径：

   ```gdscript
   var ev := InputEventAction.new()
   ev.action = "throw"
   ev.pressed = false
   Input.parse_input_event(ev)
   ```

   > 这条同样适用于以后写自动化测试：`parse_input_event` = 真按键，
   > `action_press` 只适合测“持续按住”。

另外顺手修掉一处**我自己引入的偏离**：原本被雪球打中会中断蓄力，原版不会
（只有被冻结才不能行动），已按原版改回。

### M0 验收记录

![M0 战斗原型：左侧靶子被打掉 40% 血（灰=已失去）、雪球在飞行中、英雄在蓄力](images/m0-battle.png)

- 场景：`scene/battle/battle.tscn`（`script/battle/battle.gd`）
- 靶子：固定在 `(6,7) (12,4) (18,1)`，行 7/4/1 正好对应蓄力档 1/4/7，一次覆盖整张表
- 操作：A/D 或 ←/→ 移动；**按住** Space（或 ↑/W/Z）蓄力，**松手**投掷；R 重开
- 自动化验证（用临时场景脚本跑完即删）18 项全过：蓄力秒数→档位、命中/不命中、
  列容差 ±1、Boss 暴击窗口、3 击打死 30 HP 靶子
- 蓄力实测曲线：`0.2s→0`、`0.3s→1`、`0.9s→3`、`1.3s→4`、`2.0s→6`、`2.2s→7`

**与文档不一致、需要拍板的三处（都有意为之）：**

| 项 | 原版 | M0 实现 | 理由 |
|---|---|---|---|
| 投掷输入 | 按两次（第一次起蓄力，第二次投出） | 按住蓄力、松手投出 | 现代手感；手机上 `button_down/up` 本来就该这样 |
| `real == 0` 时松手 | 按不动 | 按最低档（real=1）投出 | 避免快速点击被吞掉 |
| 敌人血条 | 只在命中后闪 ~5 帧，且压在精灵身上 | 命中后显示 0.6 秒，画在精灵**右侧** | 压在身上看不清；0.6 秒比 5 帧更好读 |

## 14. 待实机验证清单

| # | 项 | 现状 | 怎么验 |
|---|---|---|---|
| 1 | 敌人漂移表是否正确还原 | 从字节码逐分支读出（[03](03-enemies-bosses.md) §4） | M0 里跑 100 次开火，统计落点分布 |
| 2 | 原版真实 tick 率 | 已定为 10 Hz（文案与常数一致）；实机可能是 15–25 Hz | 想更贴近实机就整体调 `TICK`，所有 AI 常量不用改 |
| 3 | “离得近要蓄得少”是否反直觉到需要引导 | 原版没有任何提示 | 找 3 个人试玩，看是否需要目标指示器 |
| 4 | 23、31、41 三个被跳过的关卡要修吗 | 修了才有多 3 场 + 3 段挑战书剧情 | 直接修（推荐），并把挑战书横幅加回来 |
| 5 | 道具菜单暂停是否保留 | 原作暂停 | 保留，但要在 UI 上明确“已暂停” |
| 6 | 敌人两套贴图随机二选一 | 原版随机，与内容无关 | 建议按学校固定（如 1/2 校用男孩、3/4 校用女孩），强化“换校”感 |

## 15. 与 boxHead-remake 的结构对照

| boxHead-remake | 本项目建议 | 说明 |
|---|---|---|
| `doc/00-overview.md … xsi-sprite-skins.md` | `doc/00…07` | 同样的“编号分册 + 引用行号”写法 |
| `doc/tools/as2_*.py`（反编译/常量池工具） | `doc/tools/java_class_probe.py` | 用于核对反编译歧义 |
| `doc/README.md`（索引 + 可信度分级） | `doc/README.md` | 同上 |
| `oldGame/Boxhead_2Play.swf` | 原始 jar 不入库（体积 + 版权），只在本地保留 + `doc/08` 记录反编译方法 | 便于复查，但不随仓库分发 |
| `code_design.md`（顶层设计） | 由 `doc/07-godot-port-plan.md` 承担 | 规模小得多，不需要单独的设计书 |
| `_tools_backup/`、`_doc_backup/` | 不需要 | 那是对抗工具链变更的备份，本项目没有类似风险 |

## 16. 风险

| 风险 | 影响 | 缓解 |
|---|---|---|
| 原作手感依赖“慢帧 + 跳帧” | 60 fps 重制后可能“太顺”，失去像素游戏的顿感 | 逻辑固定 10 Hz（原版 tick）；要顺滑时只对渲染补间，不动 tick |
| 数值是 128×160 时代的 | 大屏下节奏偏慢 | 全部数据化后再调，别在代码里散改 |
| 只逆向到“移植版”而非原版 | 部分行为可能已被改过（无敌、音效、线程修补） | 已在 [00](00-overview.md) §1 列出；改过的部分都标注了 |
| 反编译存在类型歧义 | 个别公式可能读错 | 关键分支已用字节码核对；其余在测试里锁定期望值 |
| 单人开发范围蔓延 | 做不完 | 严格按 M0→M3，M4 全部砍掉 |

## 17. 国际化（i18n）

目标：**界面文案与语言解耦**，先出中文与英文，之后加语言只改数据、不动代码。

### 17.1 方案：CSV → Translation（引擎自带导入器）

```
snowball-fight/i18n/strings.csv
    keys,en,zh_CN
    MSG_CLEAR,CLEAR!,通关！
    ...
```

Godot 的 `csv_translation` 导入器会按列生成 `strings.en.translation` /
`strings.zh_CN.translation`（虚拟资源，实际在 `.godot/imported/` 里），
只要在项目设置里注册即可：

```ini
[internationalization]

locale/translations=PackedStringArray("res://i18n/strings.en.translation", "res://i18n/strings.zh_CN.translation")
locale/fallback="en"
```

选 CSV 而不是 PO/JSON 的理由：**翻译者能直接用 Excel/Sheets 打开**，
加语言就是加一列，不需要懂代码。

### 17.2 代码侧

| 位置 | 职责 |
|---|---|
| `script/autoload/settings.gd` | `cycleLocale()` / `setLocale()`，并把选择写进 `settings.cfg` |
| `i18n/strings.csv` | 唯一的文案表（en + zh_CN 两列） |
| 各处 UI | 一律 `tr("KEY")`，禁止硬编码字符串 |

```gdscript
hint.text = "%s · %s" % [tr("HINT_STAGE") % stage_id, tr("HINT_CONTROLS")]
```

游戏内 `F2` 随时切语言；标题菜单第三项「SETTINGS」里也有语言与音效开关（←→ 修改）。
选择写进 `settings.cfg`（位置见 §23），默认跟随系统语言，缺失时回退 `en`。

### 17.3 key 命名约定

| 前缀 | 用途 | 例 |
|---|---|---|
| `MSG_` | 战斗中的横幅提示 | `MSG_CLEAR`、`MSG_NO_MANA` |
| `HUD_` | HUD 上的固定标签 | `HUD_HP`、`HUD_MANA` |
| `HINT_` | 操作/进度提示 | `HINT_CONTROLS`、`HINT_STAGE` |
| `ITEM_{id}` / `ITEM_{id}_DESC` | 道具名与描述 | `ITEM_3` = 冰球 |
| `STATUS_` | 状态名 | `STATUS_GROGGY` |
| `SHOP_` | 商店名 | `SHOP_DRUG` |
| 其它 | 画面标题等 | — |

> 道具名用 `id` 派生，所以 `ItemData.display_name` **只是给策划看的英文标签**，
> 不参与显示。这是一个刻意的取舍：避免“同一句话在两个地方维护”。

### 17.4 加一门语言的步骤

1. `i18n/strings.csv` 加一列（如 `ja`），把每行翻译填上；
2. `settings.gd` 的 `LOCALES` 加一项（决定 `F2` 的循环顺序）；
3. `project.godot` 的 `locale/translations` 加 `res://i18n/strings.ja.translation`；
4. 重新导入（编辑器里会自动，命令行用 `--headless --import`）。

### 17.5 已知限制

- **中文字体**：目前中文能显示，靠的是 Godot 默认字体 + **系统字体回退**。
  打包发布（尤其是 Android/iOS 或干净的 Windows）时可能缺字。
  → M3 要做的是：把一份 CJK 字体（如 Noto Sans SC 子集）放进 `assets/fonts/`，
  设成项目主题的默认字体，并固定 `font_size`（现在是 8）。
- `Label` 的文本**不会**因为切换语言自动重译（`text =` 是字面值）。
  `battle.gd` 用“比较 `TranslationServer.get_locale()` 是否变化”来触发 `_refresh_text()`。
- 位图数字（`0.png`…`9.png`）不参与翻译，金币等数字直接用它们或 Label 画。

## 18. 编码规范与重构记录

规范落在仓库根的 [`code_design.md`](../code_design.md)，是本项目**唯一**的编码依据
（改编自 `E:oxHead-remake\code_design.md`）。2026-11-26 按它做了一次全量重构。

### 18.1 改了什么

| 项 | 之前 | 现在 |
|---|---|---|
| 目录 | `scripts/`、`scenes/` | `script/`、`scene/`（与规范 §6.1 一致） |
| 场景文件名 | `Battle.tscn` | `battle.tscn`（snake_case） |
| 节点名 | `HeroHpBg` | `heroHpBg`（camelCase，与 `$` 路径一致） |
| 成员 / 函数 | `hero_col`、`_spawn_fx()` | `heroCol`、`spawnFx()`（私有不带 `_`） |
| 枚举 | `Phase { PLAY }` | `Phase { Play }` |
| 类型 | 到处 `:=` 推断 | 成员/参数/返回值全部显式类型，局部变量不用 `:=` |
| 函数顺序 | 引擎回调夹在中间 | 常量 → @export → 成员 → @onready → `_ready` → 自定义 → 引擎回调最后 |
| 音效单例 | 脚本里 `new()` 一个播放器 | `scene/autoload/audio.tscn`（节点进场景） |
| 数据表字段 | `.tres` 里是 `hero_hp` | `heroHp`（与脚本一致） |

### 18.2 校验

- `python doc/tools/check_style.py` → **0 问题**（13 个脚本 + 31 个资源）
- `python doc/tools/check_i18n.py` → **无缺失 key**
- `godot --headless --path snowball-fight --import` → 无 `Parse Error`
- 回归测试（临时场景脚本，重构后重跑）：Db 自校验、Combat 纯函数、
  战斗结算与进度推进、村庄走动、商店购买、存档往返、开场设置、音效开关 —— **全过**
- 重构后截图与重构前逐像素一致（HUD/血条/魔力/道具槽/命中特效都在原位）

> 过程中踩到的一个坑：改完 `project.godot` 的 autoload 路径后，旧的 `.godot/` 缓存
> 还在引用 `res://scripts/...`，导致启动时报 `Failed to create an autoload`。
> **移动/改名文件后先删 `.godot/` 再 `--import`**，别以为是路径写错了。

## 19. 角色拆分与动画资源（2026-11-26 第二轮重构）

第一版把玩家状态和敌人贴图都塞在战斗脚本里。这一轮按"功能分离"重做：

### 19.1 玩家独立成场景

```
scene/player/player.tscn   ← script/player/player.gd（class_name Player）
```

| 归 Player | 归 Battle |
|---|---|
| 位置 / 移动 / 蓄力 / 投掷 | 关卡、刷怪、雪球结算 |
| HP / 魔力 / 附魔 / 状态 | 道具背包与菜单、特殊攻击 |
| 动画与状态图标 | HUD、胜负演出、存档交接 |

两者只通过两个信号 + 几个方法通信：

```gdscript
signal threw(real: int, weaponId: int)   # battle 据此生成雪球
signal died                              # battle 据此判负
```

Battle 调 `player.takeHit()` / `heal()` / `addMana()` / `equipWeapon()` / `setResult()`；
Player 不知道敌人、关卡、HUD 的存在。

### 19.2 动画改由 SpriteFrames 配置

| 之前 | 现在 |
|---|---|
| 脚本里 `preload` 20 张图 + `Array[Texture2D]` | `.tres` 里配 `SpriteFrames`，脚本只 `sprite.play(&"idle")` |
| `Sprite2D` + 每 tick 手动换贴图 | `AnimatedSprite2D`（idle 循环、throw/dead 单帧） |
| 待机抖动靠 `animToggle` 脚本翻转 | `idle` 动画 5 fps 自动循环 |
| 蓄力闪烁靠脚本每 tick 切 2/3 帧 | `charge` 动画 10 fps 自动循环 |

资源：

- `assets/frames/enemy_frames.tres` / `boss1..4_frames.tres` —— idle / throw / dead
- `assets/frames/player_frames.tres` —— idle / step / charge / throw / win / lose
- `assets/frames/status_frames.tres` —— groggy / frozen（玩家与敌人共用）

Boss 换贴图只是 `sprite.sprite_frames = BOSS_FRAMES[bossId - 1]`，没有别的分支。

### 19.3 雪球独立成场景

```text
scene/battle/snowball.tscn   ← script/battle/snowball.gd（class_name Snowball）
Snowball (Node2D)
├── shadow   Sprite2D   # 本地 y = 球影距离，贴图 shadow0.png
└── ball     Sprite2D   # 运行时按武器换贴图
```

根节点位置就是球心，影子距离用 `shadow.position.y` 表示：

- 玩家球：`gap * 2`（起手 6px，蓄力越满越大）
- 敌人球：`(4 + gap) * 2`（gap 从 0 涨到 10，距离 8→28px）

| 归 Snowball | 归 Battle |
|---|---|
| 球体 / 影子绘制、弹道推进、gap 与横向漂移 | 关卡、刷怪、输入、HUD |
| 命中/消失判定（`step()` 返回 `NONE/IMPACT/EXPIRED`） | 伤害结算、命中特效、胜负与清场 |
| 玩家到 `lastRow` 命中；敌人 13 行命中、16 行消失 | 生成时决定列、力度、武器与漂移 |

Battle 只持有 `Array[Snowball]`，每 tick 调一次 `step()`，据返回值结算；
不再自己维护 `ball` / `shadow` 两个 Sprite。

### 19.4 更新全部走 `_physics_process`

`battle` / `player` / `enemy`（以及顺带的 `village` / `title`）不再用 `_process`：

- Player：60 Hz 收按键（避免 10 Hz tick 漏掉快速点击）+ 累加器推进 10 Hz tick
- Battle：60 Hz 刷 HUD 与计时 + 累加器推进 10 Hz 战斗 tick
- Enemy：血条淡出计时

> Godot 4 的 `is_action_just_pressed` 在 `_physics_process` 里同样正确
> （内部区分 process / physics 两种帧计数），所以按键不会漏。

### 19.5 胜利手势（v.png）已补上

查原版 `GameScreen.java:1187-1194`（screen 200）：

```java
if (ani_step >= 13 && ani_step < 27)        drawImage(imgHero_v, h_x*5*2, 166, 17);
else if (ani_step >= 28 && ani_step < 50) {
    drawImage(imgV, (h_x*5+8)*2, 174, 17);   // V 手势
    if (ani_step > 41) drawImage(imgVictory, 120, 120, 17);
}
```

anchor `17` = `HCENTER | TOP`（MIDP：HCENTER=1, TOP=16；同一段里 `20` = `LEFT|TOP`）。
所以 V 手势是**手中心比英雄中心右移 16px、上边缘 y=174**，
也就是落在**英雄右手那只手套旁边**（hero-vic.png 里右手套在 sprite (28..33, 30..36)），
不是头顶。换算成"相对英雄左上角"= **(+34, +22)**。

现在结算画面：英雄胜利姿势 + 右手弹出一只 V 手势（0.25 秒后 `TRANS_BACK` 弹放）+ 横幅 + 金币。

> 金币文案原来在 y=176，正好压在英雄身上（英雄占 166..214），已挪到横幅下方的 y=110。

顺手修的两处结算期残留：玩家身上的冰/懵状态在 `setResult()` 里清掉，
空中没落地的雪球在 `clearProjectiles()` 里清掉。

### 19.6 校验

`check_style.py` 0 问题（14 脚本 + 39 资源）、`check_i18n.py` 无缺失、
import 无 Parse Error、回归测试全过（含"Boss 换了自己的 SpriteFrames"、
"玩家胜利/倒地动画"、"V 手势出现/失败时不出现"）。

## 20. 输入：动作映射 + 鼠标点选（第三轮）

### 20.1 按键全部走 InputMap 动作

之前 `battle.gd` 里有 `event.physical_keycode == KEY_R` 这种硬编码，改键要翻代码。
现在 `project.godot` 的 `[input]` 里补了 4 个动作：

| 动作 | 键 | 用途 |
|---|---|---|
| `restart` | R | 重开本场 |
| `cycle_language` | F2 | 中英切换 |
| `dev_stage_prev` / `dev_stage_next` | `[` / `]` | 开发用切关卡 |

菜单导航继续用引擎自带的 `ui_*`（同样是 InputMap 动作）。

`doc/tools/check_style.py` 加了一条规则：脚本里出现 `physical_keycode` 或 `KEY_*` 就报错，
防止以后又写回去。

### 20.2 鼠标点选

原来只能键盘，是因为所有 UI 都是 `Sprite2D` / `Label`，没有可点控件。
现在把可点区域做成场景里的 `Control`（`mouse_filter = 0`）+ `gui_input`，
坐标在检视器里摆，不用代码算矩形：

| 场景 | 可点区域 |
|---|---|
| 标题 | PLAY（透明 `Control`）、New Game / Saved Game / Settings（`Label` 直接可点）、两行设置 |
| 商店 | 货架 4 格、BUY、EXIT |
| 战斗 | 背包 5 格（点一下直接用，省掉 3→左右→空格）、结算遮罩（点一下回村庄） |

共用判定放在 `script/ui/ui_input.gd` 的 `UiInput.isLeftClick(event)`——
`gui_input` 会把鼠标移动、滚轮、右键都送进来，必须过滤。

> 鼠标坐标经 `canvas_items` 拉伸自动映射到 256×320 虚拟像素，不用自己换算。

顺带把商店的 BUY/EXIT 光标对齐了美术：原来按 `90 + 26*i` 摆，实际按钮在 y=95 / 125，
改成 `94 + 30*i`。

### 20.3 校验

`check_style.py` 0 问题（16 脚本含新增的 `ui_input.gd`）、import 无 Parse Error、
27 项测试全过，其中包含一次**真实鼠标路由**（`Viewport.push_input` 点在「设置」上，
确认 `mouse_filter` / 矩形 / 信号三者都接对了，不是只调了回调函数）。

## 21. 未解锁学校画成灰色（第四轮）

上一轮截图里四所学校全是彩色的——漏了原版的一层覆盖图。

### 21.1 原版做法（`GameScreen.java:921-939`）

```java
drawImage(imgVill, 0, 0, 20);              // 村庄底图
setColor(14994350);                        // 米色
if (last_stage / 10 == 1) {                // 还在第 1 章
    drawImage(imgSchool, 156, 212, 3);     // 南方校舍盖灰图（3 = 居中）
    drawImage(imgSchool, 98, 212, 3);      // 西方校舍
    drawImage(imgSchool, 38, 154, 3);      // 北方校舍
    fillRect(152, 184, 12, 10);            // 再盖掉房顶那面彩色小旗
    fillRect(94, 184, 12, 10);
    fillRect(34, 126, 12, 10);
} else if (last_stage / 10 == 2) { /* 只盖西方 + 北方 */ }
else if (last_stage / 10 == 3) { /* 只盖北方 */ }
```

两个细节都是量出来的：

- `school.png`（48×38）画的是**一栋灰色建筑**，叠在彩色校舍上，`anchor 3` = HCENTER|VCENTER
  → 位置就是校舍中心。
- 那三个 `12×10` 色块不是随便盖的：每块下面正好是 **36px 黑 + 16px 彩色 + 4px 白**
  （黄 `#FCE000` / 绿 `#54BF48` / 蓝 `#6DCFF6`）——即**每所学校的彩色小旗**。
  色块颜色取的就是该处的底色（米色 `#E4CBAE`、浅灰 `#E6E6E6`），所以看不见接缝。

### 21.2 重制实现

`village.tscn` 里加 3 张灰图 + 3 块盖旗色块（都用原版坐标），`village.gd`：

```gdscript
func refreshLocks() -> void:
	var schoolIds: Array[int] = [4, 3, 2]          # Northern / Western / Southern
	for index in locks.size():
		var locked: bool = not Game.canEnterSchool(schoolIds[index])
		locks[index].visible = locked
		flagPatches[index].visible = locked
```

Eastern（学校 1）没有灰图——它开局就开，原版也从来没盖过它。

### 21.3 校验

10 个进度点全部对上（`stage > 20/30/40`，与 doc/05 §3 一致）：

| stage | 11 | 14 | 20 | 21 | 24 | 30 | 31 | 40 | 41 | 44 |
|---|---|---|---|---|---|---|---|---|---|---|
| 灰掉的校舍 | 3 | 3 | 3 | 2 | 2 | 2 | 1 | 1 | 0 | 0 |

另外验证"解锁瞬间"：`stage = 21` 后调一次 `refreshLocks()`，南方校舍的灰图和盖旗同时消失。

## 22. 仓库整理：动画资源归位、去掉本地路径、加 .gitignore（第五轮）

### 22.1 动画资源从 `scene/` 挪到 `assets/frames/`

`SpriteFrames` 是"配好的帧序列"，本质属于素材而不是场景，挪到：

```
assets/frames/
├── enemy_frames.tres      idle / throw / dead
├── boss1..4_frames.tres   同上，Boss 各一套
├── player_frames.tres     idle / step / charge / throw / win / lose
└── status_frames.tres     groggy / frozen（玩家与敌人共用）
```

现在 `scene/` 里只剩 `.tscn`，不再混 `.tres`。同步改了：

- `scene/battle/enemy.tscn`、`scene/player/player.tscn` 的 `[ext_resource path]`
- `script/battle/enemy.gd` 的 `BOSS_FRAMES` 四个 `preload`
- `check_style.py` 原来整目录跳过 `assets/`，现在只跳过 `.godot/`
  （图片/音频按扩展名自然跳过），所以 `assets/frames/*.tres` 也会被检查

### 22.2 文档里不再出现本地路径

清掉写死本地绝对路径的说明：参考项目只写项目名，原版资源只写文件名（需自备），
反编译与素材命令只写相对目录。

校验：全仓 `*.md` / `*.py` / `project.godot` 里除引擎虚拟路径（`res://`、`user://`）外，
不再出现任何本地绝对路径。

### 22.3 `.gitignore`

按"能用命令重建 or 只属于本地"的原则重写，逐段写了中文注释：

| 忽略 | 原因 |
|---|---|
| `.godot/`、`.import/`、`export*.cfg` | 导入缓存与编辑器状态，可重建（挪文件后删掉它重导） |
| `*.translation` | 由 `i18n/strings.csv` 每次导入时重新导出 |
| `build/`、`export/`、`*.exe`、`*.pck`、`*.zip` | 导出产物 |
| `snowball-fight/_*.gd`、`_*.tscn` | 调试/截图用的临时脚手架（命名以 `_` 开头） |
| `save.cfg`、`settings.cfg` | 本地存档（正常在 `user://`，防止误拷进来） |
| `__pycache__/`、`.vscode/`、`Thumbs.db` … | 编辑器与系统垃圾 |
| `.mono/`、`data_*/` | .NET 相关 |

**仍然提交**：`.uid` 边车（Godot 4.4+ 用它保持引用稳定）、`*.import`、
`data/*.tres` 数值表、`doc/images/*.png`。

素材那两行（`assets/sprites/`、`assets/audio/`）以**注释形式**留在文件末尾并写清理由：
默认提交（否则 clone 下来跑不起来），要公开发布时取消注释即可不分发原作素材。

## 23. 项目图标 + 存档目录策略（第六轮）

### 23.1 图标

`icon.png`（256×256，`config/icon="res://icon.png"`）直接用原版素材拼：

- 背景：深蓝渐变 + 三片雪花
- 主体：`hero0.png` 放大 **4 倍**（144×192），脚踩在雪地上（黑靴子埋在雪里，否则在深蓝底上看不见）
- 右上：`item0.png` 放大 **3 倍**，带一条白色拖尾，像是刚扔出去的雪球

缩放一律**整数倍 + NEAREST**，保持像素风。同时在 64 / 32 / 16 px 下看过：
32px 仍能认出红帽子、蓝衣服、白球。

> 图标同样是用原作美术拼的，和 `assets/` 一样有版权问题。

### 23.2 存档目录

需求：**导出成 exe 后存档放 exe 旁边**（绿色版习惯），编辑器 / Web 放 `user://`。

落在 `script/util/game_paths.gd`：

```gdscript
static func resolveFor(isExported: bool, isWeb: bool, exeDir: String) -> String:
	if isWeb or not isExported or exeDir.is_empty():
		return USER_DIR
	return exeDir.path_join("")     # 末尾带 "/"，可以直接拼文件名
```

- 判定用 `OS.has_feature("template")`：只有**导出后的构建**为 true；
  编辑器里跑、命令行 `godot --path ...` 跑都是 false（所以测试不会往 Godot 安装目录写东西）。
- macOS 直接走 `user://`：那里的"exe"在 `Foo.app/Contents/MacOS/` 里，写进去等于写进包内。
- exe 目录会先写一个探测文件验证可写性，失败就 `push_warning` 并退回 `user://`
  （装在 `Program Files` 时不会静默丢档）。
- `Game.savePath()` / `Settings.settingsPath()` 都走这里，代码里不再出现 `"user://xxx.cfg"`。

### 23.3 校验

19 项测试全过：`resolveFor` 的 4 种组合 + 末尾补 `/`、当前环境（命令行跑）落在 `user://`、
存档写盘→读回、设置写盘→读回。命令行环境下实际落在 Godot 的 `user://` 对应目录。

## 24. 对照真机（KEmulator）补齐的六处差异

在 KEmulator 里跑原版对照后发现的差异，逐条按源码补上。

### 24.1 两次按键蓄力（不是按住松开）

`GameScreen.java:2288-2297`：

```java
if (pw_up == 0) { snow_pw = 0; real_snow_pw = 0; pw_up = 1; }        // 第一次按：开始蓄力
else if (pw_up == 1 && real_snow_pw > 0) { make_attack(); }          // 再按一次：投出
```

蓄力是**自己涨的**（`setPower()` 每 tick `snow_pw++`，到 22 封顶），不需要按住；
`real == 0` 时再按无效，会继续蓄。之前那版是"按住蓄力、松开投出"，已改。

### 24.2 主菜单 / Configuration / Instructions

原来标题直接给"新档 / 读档 / 设置"，缺了原版的两层菜单：

- **screen 2**：`1.Play 2.Instructions 3.Configuration 4.Quit`（y = 46/76/106/136）
- **screen -88**：`1.New Game 2.Saved Game`（y = 74/108）
- **screen 4**：Sound / Vibration / **Speed [1..5]** / **Invincible**（y = 66/102/174/210）
- **screen 5**：`1.Control Keys 2.Offense items 3.Defense items`

说明页的正文原版是烧进 `txt4/txt2/txt1.png` 的**英文图片**，重制里改成 `tr()` 文本
（`INS_*` 与现成的 `ITEM_{id}` / `ITEM_{id}_DESC`），这样能翻译。

配置项里 **Speed** 的语义：原版 `game_speed` = 38/31/24/17/8 ms 一帧（档 1..5）。
本项目保留 **档 4 = 0.1 秒/tick** 的基准，只按比例缩放（`Settings.tickSeconds()`），
否则照搬 17ms 会让蓄力和 AI 快 6 倍，手感完全变样。这属于**有意偏差**。

### 24.3 暂停菜单（screen 100）

战斗中 Esc 弹出白底黑框菜单：`1.Resume 2.MainMenu 3.Sound On/off 4.Instructions 5.Quit`，
文本 y = 56/84/112/140/168，光标 `(2, (i*14+18)*2)`，Sound 那行的开/关一蓝一灰。

### 24.4 商店选中框

原版是**双层描边矩形**，不是半透明色块（`GameScreen.java:971-977`）：

| 对象 | 坐标 | 颜色 |
|---|---|---|
| BUY/EXIT | `(54, (i*13+45)*2, 58, 20)` + 内框 54×16 | `#FFFFE6` 浅黄 |
| 货架格 | `((i*16+32)*2, 170, 30, 30)` + 内框 26×26 | `#CCFF99` 浅绿 |

现在由 `ShopCursor`（`_draw`）画，位置/颜色照抄。

### 24.5 胜利 / 失败过场动画

原版不是一张定格图，而是逐帧动画（各自 `Thread.sleep(100L)`，即 10 Hz）：

| | 帧数 | 内容 |
|---|---|---|
| 胜利 screen 200 | 51 | 13–26 白底 + 胜利姿势；28–49 举手比 V；>41 叠 VICTORY 横幅 |
| 失败 screen -201 | 101 | 0–29 黑条从左推进；30–64 斜切；65+ 倒地；>90 叠 YOU LOSE |

`BattleCutscene`（`script/battle/cutscene.gd`，纯 `_draw`）按帧号原样实现。
播完之后直接回村庄（原本中间还有一屏 screen 300「Good Job!」，见 §29 已去掉）。

### 24.6 HUD 细节

- 魔力三档标记：`(144/168/192, 250)` 各 6×8 方块，达到 12/24/36 变红，否则浅蓝
- 武器框：原版先 `fillRect(212,230,18,24)` 灰底再画图标
- 道具槽：5 个灰描边 + 选中的红描边（`SlotFrames`），不是黄色半透明块

### 24.7 校验

45 项自动化检查全过：Speed 档位换算、主菜单/配置/说明三页、两次按键蓄力
（含 `real == 0` 时不投）、暂停菜单五项、胜利 51 帧 / 失败 101 帧、
无敌开关、商店选中框跟随。配合 `check_style.py`（19 脚本 + 39 资源）0 问题、
`check_i18n.py` 79 个 key 无缺失。

## 25. 越界崩溃 + 蓄力条改成累积（第七轮）

### 25.1 `tickShots` 数组越界

真机报错：

```
battle.gd:400 @ tickShots(): The calculated index 0 is out of bounds (the array has 0 elements)
```

原因：`resolveShot()` 打死最后一个敌人时会走 `checkBattleEnd → scheduleExit → clearProjectiles`，
把 `shots` 整个清空；循环回到 `shots.remove_at(index)` 时数组已经空了。
`tickEnemyShots()` 有一模一样的隐患（命中打死玩家 → `enemyShots` 被清空）。

两个循环都加了重新校验：

```gdscript
for index in range(shots.size() - 1, -1, -1):
	if index >= shots.size():          # 结算流程可能已经清空
		continue
	...
	if index < shots.size():
		shots.remove_at(index)
```

### 25.2 蓄力条：逐个累积的雪球

原版 `GameScreen.java:803` 每帧只画**当前档位**那一个 `snow_gauge.png`：
`(real*5+16)*2, 250`。实机上看起来是"黄条里的雪球一格一格变多"，
所以改成按 1..real 全部画出来（`ChargeBar`，`script/battle/charge_bar.gd`）：
档 1 在 x=42，每档 +10px，档 7 到 x=102 —— 正好铺满 `ui.png` 里那条黄条。

![蓄力条 real=7](images/m4-charge-bar.png)

### 25.3 校验

15 项检查全过：

- 蓄力条 `real = 0..7` 时标记数严格等于档位，松开清空
- 复现原崩溃场景：留 1 血敌人 + 一颗雪球，推进到结算 —— 不报错、`shots` 清空、进入 `Clear`
- 复现失败场景：玩家 1 血 + 两颗敌方雪球 —— 不报错、`enemyShots` 清空、进入 `Defeat`

## 26. 过场：主角可见性与胜利音效（第八轮）

### 26.1 主角只在 14/51 帧里出现

上一轮为了"忠实还原"，把场景里的 `Player` 藏起来、由过场自己画英雄，
但只照抄了原版 `ani_step 13–26` 那段 —— 结果 51 帧里只有 14 帧有主角，
剩下 3 秒多只有一个悬空的手势和横幅，看起来就像"主角被隐藏了"。

现在从第 13 帧起**每一帧都画主角**，白底只保留 13–26（原来的设计）：

```gdscript
func drawWin() -> void:
	if step < 13:
		return
	if step < 27:
		draw_rect(Rect2(0, 120, 256, 96), Color.WHITE)
	drawCentered(HERO_WIN, heroCenterX(), 166)      # ← 全程都画
	if step >= 28 and step < 50:
		drawCentered(V_HAND, handCenterX(), 174)
		if step > 41:
			drawCentered(VICTORY_ART, 120.0, 120)
```

失败过场同理：黑条退场（65 帧）后就露出倒地英雄，不再等。

![胜利过场第 45 帧](images/m4-cutscene-win.png)

### 26.2 胜利音效只播一次

原版 **只在进入 screen 201 时播一次** `MPlay(7)`（`GameScreen.java:1603`），
`0.wav` 长 4.07 秒，第 41 帧左右播完；第 42 帧 VICTORY 横幅亮起时本来就没有声。

| | 秒 | 画面 |
|---|---|---|
| 0.0 | 0.wav 开始播 | 战场定格 |
| 4.07 | 0.wav 播完 | 刚好是第 41 帧 |
| 4.2 | 静音 | **VICTORY 横幅亮起**（第 42 帧） |

之前的实现在第 42 帧用 `bannerShown` 信号**重播**了一次胜负音，
于是同一段 4 秒音效在结算画面里响了两遍。现在已删掉这个信号和重播逻辑，
保留原版的一次播放；横幅出现时是静音，和原版一致。

过场帧间隔仍是原版的 `Thread.sleep(100L)`，即固定 10 Hz、51 帧 ≈ 5.1 秒，
与 `Settings` 的速度档位无关。

### 26.3 校验

校验项：过场开头 `playing`/`stream` 正确、51 帧里英雄可见性符合当前实现、
第 42 帧不再触发第二次 `Audio.play()`、之后正常进领奖画面。

> 测试里踩了个坑：GDScript 的 lambda 是**按值捕获**局部变量，
> 在 lambda 里改 `var fired = false` 外面看不到，得用成员变量。

## 27. 切场景后 `get_viewport()` 为 null（第九轮）

真机报错：

```
battle.gd:880 @ _unhandled_input(): Cannot call method 'set_input_as_handled' on a null value
```

`_unhandled_input` 里先 `goVillage()`（内部 `change_scene_to_file`），再调
`get_viewport().set_input_as_handled()` —— 此时节点已经离开场景树，`get_viewport()` 返回 null。

同一个坑还有三处：`restart`（`reload_current_scene`）、`dev_stage_prev` / `dev_stage_next`（`cycleStage` 也会重载场景）。

修法是把 viewport 提前取到局部变量，并且**先标记已处理、再执行切场景**：

```gdscript
func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	# 先存下来：下面几个分支会 change_scene / reload，
	# 节点一旦离开场景树 get_viewport() 就是 null 了
	var viewport: Viewport = get_viewport()
	if viewport == null:
		return
	if rewardVisible:
		if event.is_action("ui_accept") or ...:
			viewport.set_input_as_handled()
			goVillage()
	...
```

顺带检查了 `title.gd` / `village.gd`：它们的 `change_scene_to_file` 之后没有再碰 `get_viewport()`，
所以只有 battle 需要改。

### 27.1 校验

用真实 `InputEventKey`（`KEY_ENTER`）在领奖画面触发一次：

| 检查 | 结果 |
|---|---|
| 到达领奖画面 | ✓ |
| 按确认键回村庄 | ✓ |
| `set_input_as_handled` 的 null 报错 | 已消失 |

> 测试本身触发的是真实场景切换，测试节点会被一起换掉，所以不能靠 `get_tree().quit()`
> 收尾 —— 得用 `--quit-after` 让进程自己退出，否则会挂住。
> （第一版测试还踩了另一个坑：`InputEventAction` 不满足 `event is InputEventKey` 的判断，
> 处理函数直接 early return，看起来像"修好了"其实根本没走到。）

## 28. 说明页改成画道具图标（第十轮）

原版 `screen -33` 是**画图标**的，不是列名字（`GameScreen.java:1173-1183`）：

```java
fillRect(12, 58, 20, 20);            // 浅黄色块当底
drawImage(item1.png, 14, 60, 20);    // 图标
drawImage(txt2.png, 46, 62, 20);     // 右边的说明
```

之前我用文字行 `"1.眩晕雪球 使敌人眩晕 7 秒"`，名字占了地方又和原版不一致。
现在改成：**浅黄 20×20 底 + 16×16 图标 + 右侧说明**，不写名字。

![攻击道具页](images/m4-instructions.png)
![防御道具页](images/m4-instructions-def.png)

### 28.1 图标收进 `Db`

战斗 HUD 和说明页都要这套图标，原来 `battle.gd` 里有一份 `ITEM_TEXTURES` 常量。
现在收到 `Db.ITEM_ICONS`（**下标就是道具 id**，0 = 普通雪球）+ `Db.itemIcon(id)`，
越界回退到 0。`battle.gd` 里 6 处 `ITEM_TEXTURES[x]` 一并换成 `Db.itemIcon(x)`。

### 28.2 版面

合并版说明页的 tab 占了 50–134，所以 4 行从 **y=140 起、行距 26**（140/166/192/218），
刚好落在房子背景上方。第 1 页的按键说明也改成一格一行，避免压到房顶。

### 28.3 校验

13 项检查全过：第 1 页只有文字、第 2/3 页只有图标行；
第 2 页四格分别是道具 1–4 的贴图、第 3 页是 5–8；
文案取 `ITEM_{id}_DESC` 且**不含道具名**；`Db.itemIcon` 越界回退正确。

## 29. 结算流程改成「过场 → 村庄 → 金币提示」（第十一轮）

原来的顺序是：过场 → 一屏「Good Job! / 获得金币：N / 按回车键」→ 村庄。
按实机看到的样子改成：**过场 → 直接回村庄 → 村庄顶部提示获得多少金币**。
> 这一改在 §35 又被推翻了：原版确实有 `screen 300` 领奖画面，已按原版恢复。

改动：

| 位置 | 内容 |
|---|---|
| `battle.gd` | 删掉 `rewardVisible` / `exitTimer` / `onResultClicked` 与整个 result 覆盖层，`onCutsceneFinished()` 直接 `goVillage()` |
| `battle.tscn` | 删掉 `hud/result` 节点块（dim / title / gold / hint） |
| `Game.finishBattle` | 金币照旧累加并写进 `lastResult = {won, gold, stage, cleared}` |
| `village.gd` | `_ready()` 里读 `lastResult.gold`，顶部弹 3 秒「获得金币：N」，读一次就清空 `lastResult`（回商店再回村不会重复弹） |
| `village.tscn` | 新增 `goldToastBg` / `goldToastLabel`（y=16..32，黑底 60% + 浅黄字） |

![村庄里的金币提示](images/m4-village-gold.png)

> 说明：反编译源码里这一步是 `screen 300`（`GameScreen.java:1218-1228`，`imgMM` 背景 +
> "Good Job!" + "Acquired" + "Gold: N" + "press any key"），按实机观察改成了村庄提示。

### 29.1 校验

9 项检查全过：村庄弹出提示、文案是刚赚的数额、`lastResult` 只消费一次、
再进村庄不重复弹、过场播完立刻切村庄（没有中间结算页）、金币确实带过去了。

> 这轮测试又踩了一次「切场景会把测试节点一起换掉」的坑：断言必须写在
> `advanceStep()` 之后、场景真正切换之前，收尾用 `--quit-after`。

## 30. 战斗顶栏换成原版的「STAGE N」拼字（第十二轮）

之前战斗画面顶部有一条常驻黑条（`hintBar` + `hintLabel`），显示「第 13 关 · A/D 移动 · 空格蓄力 …」。
**这是我为了好上手自己加的，原版没有**：原版战斗里没有任何常驻提示文字，
只有开局那一屏拼字动画。

原版做法（`GameScreen.java:898-911`，screen 6 且 `state == 2`）：

```java
if (ani_step >= 3)  drawImage(imgStage[0], 40, 120, 20);   // S
if (ani_step >= 6)  drawImage(imgStage[1], 70, 120, 20);   // T
if (ani_step >= 9)  drawImage(imgStage[2], 100, 120, 20);  // A
if (ani_step >= 12) drawImage(imgStage[3], 130, 120, 20);  // G
if (ani_step >= 15) drawImage(imgStage[4], 160, 120, 20);  // E
if (ani_step >= 19) drawImage(imgStage_num, 190, 120, 20); // 关卡序号
```

资源是现成的：`word-0..4.png`（S T A G E 五个彩色字母）+ `stage1..4.png`（数字 1–4）。
`imgStage_num` 取的是 `make_e_num(last_stage % 10, ...)` 的入参，
也就是**关卡在这所学校里的序号**（1..4，对应 `StageData.index`），不是 11/13/44 这种关卡号。

实现：`StageIntro`（`script/battle/stage_intro.gd`，纯 `_draw`），
在 `tick()` 最前面推进 20 帧；这期间战斗逻辑不跑、玩家不能操作（对应原版 `state == 2` 时循环 `continue`），
第 20 帧收起并把操作权交回。

![开局拼字 STAGE 3](images/m4-stage-intro.png)

同时删掉了 `hintBar` / `hintLabel` 两个节点和 `refreshText()` 里那行赋值，
CSV 里只给这条顶栏用的 `HINT_STAGE` / `HINT_CONTROLS` 也一并删掉。

### 30.1 校验

12 项检查全过：开局显示拼字层、玩家不能动、序号取对（关卡 13 → 3）、
字母按帧出现、第 20 帧收起并交回操作、拼字期间 `tickCount` 不动、结束后才推进。

## 31. 存档与设置的完整体检（第十三轮）

用一份覆盖全流程的测试把这两块验了一遍，**34 项全过**。

### 31.1 存档 `save.cfg`

| 检查 | 结果 |
|---|---|
| 新档初值：0 金币 / 关卡 11 / 0 魔力 / 未通关 / 5 格背包（冰球×2 + 糖果） | ✓ |
| 新档立刻落盘（`hasSave()` = true） | ✓ |
| 写盘内容：`gold / stage / mana / bag`（含每格的 `id` 与 `uses`） | ✓ |
| 清空内存后 `continueGame()` 读回全部字段 | ✓ |
| 战斗结算自动存：`finishBattle` 之后文件里 `stage` 已是新值 | ✓ |
| 打完 44 置 `cleared`，重启后仍在 | ✓ |
| 没存档时 `continueGame()` 返回 false，不崩 | ✓ |

落盘时机（和原版一致，只在这些节点写）：
`newGame()`、`finishBattle()`、商店 `buy()`、以及设置项的任何改动。

### 31.2 设置 `settings.cfg`

| 字段 | 检查 |
|---|---|
| `locale` | 改成 zh_CN → 文件里是 zh_CN → 重启读回 |
| `soundOn` | 关掉后 `Audio.play()` 真的不发声，打开能播 |
| `vibrationOn` | 落盘/读回 |
| `speedLevel` | 2 → `tickSeconds() = 0.1824`（0.1 × 31/17） |
| `invincible` | 打开后 `checkPlayerHit` 不掉血 |

### 31.3 已知的"没做"

- **不存战斗中途状态**：打一半退出，这一场等于没打（没有结算，物品也没消耗）—— 和原版一致。
- **单存档**：原版也是一个档，没做多槽位。
- **导出后的存档位置**：`GamePaths` 里"导出 → exe 旁边"的逻辑有单测（`resolveFor` 四种组合），
  但没真正导出过 exe（缺导出模板），所以这条只验证到逻辑层。
- 设置文件是**明文 ConfigFile**，玩家可以改（原版那个打包 int 也一样能改）。

## 32. 雪球阴影 / 尸体消失 / 过场停留（第十四轮）

### 32.1 雪球阴影

原版每颗雪球底下都画一张 `shadow0.png`（14×8 纯黑椭圆，锚点居中）：

```java
drawImage(imgShadow, snow_x * 5 * 2, (snow_y * 7 + 4) * 2, 3);      // 英雄的球
drawImage(imgShadow, e_snow_x[b] * 2, (e_snow_y[b] * 6 + 17) * 2, 3); // 敌方雪球
```

现在英雄球和敌方球都带阴影，跟随球移动，两者 x 对齐；**距离不是固定的**：

- 英雄球：影子中心 `(row*7+4)*2`，球中心再往上 `snow_gap*2`。起手 `gap=3`（差 6 px），
  到抛物线顶点随蓄力档升高（差 12 px 起），落到目标行回到 6 或 12 px。
- 敌方球：影子中心 `(row*6+17)*2`，球中心 `(row*6+13-gap)*2`，两者差 `(4+gap)*2`，
  随 `gap 0→10` 从 8 px 拉到 28 px。

球被移除时阴影一起 `queue_free`。

### 32.2 敌人死亡后消失

原版死亡不是立刻移除（`GameScreen.java:2037-2040` + `1386-1399`）：

```java
e_idx[i] = 2;        // 倒地帧
dis_count[i] = -1;   // 之后每帧 -1，到 -10 才
e_x[b] = -10;        // 真正不再绘制
e_t_num--;           // 存活计数 -1
```

即"倒地帧放 10 帧 → 消失 → 这时才算这一场打完"。
之前我让尸体永远留在场上，而且一死就判赢。现在：

- `Enemy.DEATH_TICKS = 10`，死亡时置倒计时，`tickDeath()` 归零时 `visible = false`
- `checkBattleEnd()` 把 `isVanishing()`（尸体还在）也算作"没打完"，
  所以胜利过场是在**最后一个尸体消失之后**才开始——和原版节奏一致

![尸体（倒地帧）](images/m4-corpse.png)

### 32.3 过场：主角不再"短暂消失"，结尾也不再一闪而过

两个毛病其实是同一段代码造成的：

1. `drawWin()` 原来只在 `step >= 13` 才画主角，前 13 帧（1.3 秒）白底和人都没有 →
   看起来就是"玩家短暂消失再出现"。现在**从第 0 帧就画主角**，白底仍只留在 13–26。
2. 过场播完立刻 `change_scene_to_file` 切村庄，VICTORY 横幅只亮了 0.9 秒。
   现在加了一个 `HOLD_SECONDS = 2.0` 的停留阶段：播完后停在最后一帧 2 秒再回村庄。

![过场停留](images/m4-cutscene-hold.png)

### 32.4 校验

21 项检查全过：英雄球/敌方球都带 `shadow0.png` 且位置在球下方、
死亡后尸体保留 `DEATH_TICKS` 帧再消失、尸体没消失前 `phase` 一直是 `Play`、
消失后立刻 `Clear`、过场从 `step = 0` 就在、播完进入 `holding` 且 2 秒后才结束。

## 33. 村庄回主菜单（第十五轮）

原版村庄按**左软键（屏幕左下那个 OPTIONS）**回主菜单，`GameScreen.java:2419-2423`：

```java
} else if (paramInt == 42 || paramInt == -6) {   // 42 = '*'，-6 = 左软键
    destroyImage(3);
    loadImage(2);
    this.screen = 2;      // screen 2 = 主菜单
    this.m_mode = 1;
}
```

之前重制版的村庄是**死路**：只能进商店/进学校，没有任何回标题的入口。

### 33.1 实现

- 村庄里按 **Esc**（对应 `pause` 动作）→ `goTitle()` 回标题
- 商店开着时第一次 Esc 只关商店，再按一次才回标题（和原版"软键先退当前层"一致）
- `goTitle()` 带 `leaving` 防重入

### 33.2 回主菜单不重放开场

标题场景的 `_ready` 会先播 logo → 发行商闪屏。从村庄/暂停菜单回来不该重放
（原版 `goto_menu()` 是直接进 screen 2）。

加了个 `Game.skipBootIntro` 标记：切场景前置 true，标题 `_ready` 里消费掉并直接把
`phase` 设成 `Menu`。战斗暂停菜单的「Main Menu」也走同一条路。

### 33.3 校验

10 项检查全过：标题带标记时直接进主菜单且标记被消费、商店里第一次 Esc 只关商店、
暂停菜单 Main Menu 会设标记、村庄 Esc 会置 `leaving` 并设标记。

## 34. Speed 档位：确认生效，并补上蓄力速度（第十六轮）

### 34.1 结论：本来就在生效

`Settings.tickSeconds()` 按原版 `game_speed` 的比例换算（以档 4 = 0.1 秒/tick 为基准）：

| 档位 | tick | 相对默认 |
|---|---|---|
| 1 | 0.2235 s | 0.45x |
| 2 | 0.1824 s | 0.55x |
| 3 | 0.1412 s | 0.71x |
| 4 | 0.1000 s | 1.00x（基准） |
| 5 | 0.0471 s | **2.13x** |

实测 1 秒内战斗逻辑 tick 数：档 1 走 **4** tick、档 5 走 **21** tick —— 差 5 倍，肉眼很明显。
`battle.tickSeconds` 和 `player.tickSeconds` 都在场景 `_ready` 里从 Settings 取，所以改完档位
下一场战斗就生效。

### 34.2 顺手修的不一致：蓄力速度没跟着变

原版蓄力是**按 tick 涨的**（`setPower()` 每 tick `snow_pw++`，22 tick 蓄满），
所以调快档位后蓄力也会变快。之前我按**真实时间**累加 `charge`，
结果档 5 下敌人快 2.13 倍、蓄力却还是 2.2 秒——手感完全不是原版。

改成按比例缩放：

```gdscript
var rate: float = Settings.BASE_TICK / maxf(tickSeconds, 0.001)
charge = minf(charge + delta * rate, Db.balance.chargeFullSeconds)
```

实测蓄满时间：档 1 = **4.70 s**、档 4 = **2.12 s**、档 5 = **1.00 s** —— 和 tick 数一致。

### 34.3 没跟着变的东西（有意）

- **胜负过场**仍是 0.1 秒/帧（5.1 秒），不随 Speed 变：过场是演出，不该被玩法速度影响。
- 特效淡出、消息停留、血条显示时长都是真实时间，不随档位变。

## 35. 领奖画面恢复 + 失败过场黑屏修正 + 冰冻文案（第十七轮）

### 35.1 领奖画面按原版恢复（推翻 §29 的改动）

原版 `screen 300`（`GameScreen.java:1218-1228`）画的是：

```java
drawImage(imgMM, 0, 0, 20);                          // 菜单背景
setColor(0xFFFFCC); drawString("Good Job!", 30, 50);
setColor(0xCCFF66); drawString("Acquired", 30, 86);
                    drawString("Gold:", 96, 118);
                    drawString(String.valueOf(gold), 184, 120);
setColor(0xFFFFCC); drawString("press any key", 20, 170);
                    drawString("to continue", 74, 198);
```

现在按这个版面还原：`mm.png` 当底 + `Good Job!` / `Acquired` / `Gold: N` / `press any key to continue`，
**按任意键（或点击）回村庄**，15 秒没人理也会自动回去（防卡死）。

![领奖画面](images/m4-reward.png)

村庄顶部那条「获得金币」提示随之删掉（金币现在只在领奖画面出现一次）。

### 35.2 失败过场：修两个 bug

原版失败动画（`GameScreen.java:1198-1217`）是 11 条横向黑条把画面"拉黑"：

| 帧 | 内容 |
|---|---|
| 0–29 | 偶数行黑条从左侧长满（宽 24 → 256） |
| 30–64 | 奇数行黑条再一条条补满，填掉缝隙 |
| 65–100 | 整屏已黑，画倒地英雄；90+ 叠 YOU LOSE |

之前有两个问题，都源于"原版每帧不擦画布、Godot 每帧重画"：

1. **第 30 帧黑条整片消失**：第二阶段的公式从 0 宽度重新开始，第一阶段的黑条没被补画 → 画面闪回战场。
2. **第 65 帧之后没有黑底**：第三阶段只画英雄，前两阶段的黑条没留下 → 白底上躺个人。

修法是在每个阶段把前面阶段的黑条**显式补画**：

```gdscript
if step < 65:
    var evenWidth: float = 256.0 if step >= 30 else minf(float(step * 4 + 12) * 2.0, 256.0)
    for bar in 11:
        draw_rect(Rect2(0, bar * 20, evenWidth, 10), black)      # 偶数行（前一阶段保持铺满）
    if step >= 30:
        for bar in 11:                                            # 奇数行继续长
            ...
else:
    draw_rect(Rect2(0, 0, 256, 320), black)                       # 整屏黑
    drawCentered(HERO_LOSE, ...)
```

![失败过场（全黑 + 倒地）](images/m4-cutscene-lose.png)

### 35.3 冰冻文案改回原版的"7 秒"

原版说明图（`txt2.png`）写的是 **"Freezing the enemies for 7 sec."**，
而实际代码给的是 65 tick（6.5 秒）——原文自己就不一致。
`ITEM_3_DESC` 改成原版文案（中英都写 7 秒），机制仍是 65 tick。

### 35.4 校验

13 项检查全过：胜/负都进领奖画面、`Good Job` / `Acquired` / `Gold:` / 数值 / 按任意键提示齐全、
按回车切村庄、冰冻文案含 7。

## 36. 过场底部 HUD 固定（第十八轮）

之前过场一开始就 `hud.visible = false`，整块屏幕都被黑条/白框当成"结算画面"处理。
实际原版不是这样：`screen 200 / -201` 只重画战场那截，**画布不擦，底部那条 HUD
（血条 / 道具槽 / 魔力 / 武器框 + SNOWBALL FIGHT 横幅）会原样留在画面上**。

而且黑条本来也够不到那里：11 条横条铺到 `y = 210`，下面是 `210..320` 的 HUD 区。

改动：

| 位置 | 之前 | 现在 |
|---|---|---|
| `battle.scheduleExit()` | `hud.visible = false` | 不动 HUD（保持可见） |
| `cutscene.drawLose()` 第三阶段 | `Rect2(0, 0, 256, 320)` 全屏黑 | `Rect2(0, 0, 256, FIELD_BOTTOM=210)` 只铺战场 |

顺带的层序正好合适：`hud` 是 `CanvasLayer`（layer 1），`cutscene` 是普通 `Node2D`（layer 0），
所以黑条和白框天然画在 HUD **下面**，不用额外裁剪。

![失败过场：只有上面变黑](images/m4-cutscene-lose.png)
![胜利过场](images/m4-cutscene-win.png)

### 36.1 校验

截图逐帧看过：失败过场第 20 / 50 / 75 帧、胜利过场第 45 帧，底部 HUD 与
SNOWBALL FIGHT 横幅都保持原样，黑/白只覆盖 0..210 的战场。

## 37. 补最后一排黑条 + 精灵按列居中（第十九轮）

### 37.1 失败过场少了一排黑

11 条黑条：偶数行 `0..210`、奇数行 `10..220`，两批合起来才铺满 `0..220`。
我在第三阶段（65 帧之后）只补了 `0..210`，于是 `210..220` 那条留白 —— 看起来就是"少了一行黑"。
`FIELD_BOTTOM` 改成 **220**，黑底正好接到 HUD 上沿。

![失败过场](images/m4-cutscene-lose.png)

### 37.2 玩家左右不对称：其实是居中方式错了

原版所有角色都是 `HCENTER | TOP` 绘制的（`drawImage(img, h_x*5*2, ..., 17)`），
列中心就是 `col * 10`。我这边精灵是**左对齐**（`centered = false`）画的，于是：

| 位置 | 之前（左对齐） | 现在（居中） |
|---|---|---|
| 第 2 列（最左） | 像素 20..56 | 2..38 |
| 第 23 列（最右） | 像素 **230..266（右边被切掉 10px）** | 212..248 |

所以"左右不对称"不是列范围（`2..23` 和原版一致，没动），是右边被裁掉了。

改法：

- `player.tscn` / `enemy.tscn` 的 `sprite` 与 `statusIcon` 去掉 `centered = false`（默认就是居中）
- 玩家：`position = (col*10, heroY + 24)`（贴图统一 48 高，中心在 top+24），状态图标跟着下移
- 敌人：新增 `updateAnchor()`，x 按列居中、**y 按当前帧高度把顶点钉在行首**
  （各帧高 32 / 24 / 30，不重算的话倒地帧会往下坠），并接上 `frame_changed` / `animation_changed`
- 血条 `barBg/barFill` 从 `x 28..34` 挪到 `14..20`（现在相对列中心）
- 过场的 `heroCenterX()` 从 `heroX() + 18` 改成 `heroX()`（列中心）

顺带修好一个隐藏问题：雪球的出生点是 `col*10`，之前精灵画在 `col*10+18`，
所以球是从主角**左边**冒出来的；现在两者对齐了。

### 37.3 校验

12 项检查全过：越界被夹到 2 / 23、最左像素 2、最右像素 248（不再 266）、
玩家与敌人第 10 列中心都是 100、y 仍是 top+24、`FIELD_BOTTOM = 220`。

## 38. 小怪其实有两种外观（第二十轮）

原版每场战斗开局随机挑一种小怪外观（`GameScreen.java:424-436`，在 `loadImage(6)` 里）：

```java
if (get_random(2) == 0) {
  for (b = 0; b < 4; b++) imgEnemy[b] = Image.createImage("/enemy0" + b + ".png");
} else {
  for (b = 0; b < 4; b++) imgEnemy[b] = Image.createImage("/enemy1" + b + ".png");
}
```

两种是**同一个敌人、不同长相**：

| 资源 | 长相 |
|---|---|
| `enemy0*.png` | 黑发男孩，橙色耳朵毛，蓝红配 |
| `enemy1*.png` | 棕金发、扎蝴蝶结的女孩，红紫配 |

之前只用到了 `enemy_frames.tres`（enemy0*），第二套四张图一直躺在 `assets/sprites` 里没用上。

![第二套小怪](images/m4-enemy-skin.png)

### 38.1 实现

- 新增 `assets/frames/enemy2_frames.tres`（enemy10–13，动画结构与第一套一致）
- `Enemy.ENEMY_FRAMES` 两套 + `useSkin(skin)`（Boss 不受影响）
- `Battle._ready()` 里 `enemySkin = randi() % 2`，`spawnEnemies()` 对每只小怪调 `useSkin()`

原版是整个 `imgEnemy` 数组一起换，所以**同一场战斗里所有小怪长相一致**，这点也照做了。

### 38.2 顺带修：状态图标没跟着居中

精灵改成 `centered = true` 后 `position` 变成"中心点"，状态图标原来写的 `-42 / -24`
是按"左上角"算的，结果冰块贴到了头上。

原版是 `HCENTER|TOP`，贴顶坐标写死为（`GameScreen.java:773-775`）：

| 图标 | 贴顶 y | 尺寸 |
|---|---|---|
| `hyo0`（懵） | 148 | 28×14 |
| `hyo1`（冰） | 166 | 36×40 |

现在改成 `top - 节点y + 图标高/2` 动态换算，冰块正好罩住主角 166..206（下面 8px 露腿，
和原版一致），懵圈图标浮在头顶 148..162。敌人那边同样处理。

### 38.3 校验

8 项检查全过：两套资源都在、idle 贴图不同、换皮后同场全部一致、Boss 不被换、
两套各截一张图确认长相不同；状态图标位置截图核对过。

## 39. 冰冻图标位置修正（第二十一轮）

§38.2 说"改成 `top - 节点y + 图标高/2` 动态换算" —— 那次只把**敌人**那段换掉了，
**玩家**那段因为原文是 `elif status == "frozen"` 而我的匹配串写成了 `else`，
替换静默失败，代码还是老的 `-42 / -24`。结果：

| | 旧（错） | 现在 |
|---|---|---|
| 冰块 top | 146（比原版高 20px） | **166** ✓ |
| 懵圈 top | 141（高 7px） | **148** ✓ |

`refreshStatusIcon()` 现在真的走换算：

```gdscript
func statusIconY(topY: float, animName: StringName) -> float:
	var height: float = statusIcon.sprite_frames.get_frame_texture(animName, 0).get_height()
	return topY - position.y + height * 0.5   # 贴顶 → 中心
```

实测（主角节点 y=190）：冰块 `statusY = -4` → top = 166，懵圈 `statusY = -35` → top = 148，
和 `GameScreen.java:773-775` 一致。截图确认冰块罩住主角 166..206、只露鞋（原版就是这样）。

> 教训：`str.replace` 不匹配时不会报错。这轮之后凡是替换脚本都会加 `if old not in t: raise`。

## 40. 敌人血条位置修正（第二十二轮）

原版血条（`GameScreen.java:825`，只在被打中后的几帧显示）：

```java
fillRect((e_x*5 + 8)*2, (e_y*5 + 5)*2, 6, 30);   // 红底
fillRect((e_x*5 + 8)*2, (e_y*5 + 5)*2, 6, (15 - 15*hp/max)*2);  // 深灰从上往下盖
```

关键点：**血条顶边和精灵顶边是同一个 y**（都是 `(e_y*5+5)*2`），
Boss 的 x 是 `(e_x*5+12)*2`（+24），小怪是 +16。

之前我把"居中"改完之后血条还是按旧原点（精灵左上角）算的，
结果整体挂在中心点下方 16px，还多加了 8px，一共低 24px。

现在在 `updateAnchor()` 里统一算：

```gdscript
func barTopY() -> float:
	return -frameHeight() * 0.5          # 精灵顶 = 中心 - 半高

func updateBarRect() -> void:
	var barX: float = 24.0 if isBoss else 16.0
	...
```

实测（row=2 的敌人）：精灵顶 = 30，血条绝对 y = 30 ✓，x = 列中心 + 16 ✓，
20/30 血时深灰盖 30..40（10px = 损失的三分之一）✓。

顺带把敌人状态图标也对齐了：原版贴顶在 `(e_y*5+1)*2` = **精灵顶 - 8**，之前算成了精灵顶。

## 41. 重写 README，去掉逆向工具链的介绍（第二十三轮）

`README.md` 原来更像"逆向记录"而不是"游戏工程说明"：讲了 jar 里的类文件、
反编译源码怎么复现、`doc/tools/java_class_probe.py` 怎么用。按要求全部移除。

### 41.1 `README.md`

| 删除 | 原因 |
|---|---|
| 「反编译源码 `GameScreen.java` 的复现方法见 doc/README.md §6」 | 提取/反编译流程，与玩游戏无关 |
| 「逆向工具：`doc/tools/java_class_probe.py`」 | py 工具介绍 |

同时把内容补到最新：

- 结构树不再写 "原版素材"，改成"素材与动画资源"
- 控制表补上「村庄 `Esc` 回主菜单」
- 状态表补「两种小怪外观」「开局 STAGE N 拼字」「胜负过场后接领奖画面」「道具页画图标」
- i18n 条数 52 → **79**
- 「原始物证」改名「对照原版」，只留"原版在哪 + 怎么用模拟器跑一遍"，不再讲 jar 内部结构

### 41.2 `doc/README.md`

- §2 分析方法里去掉 `java_class_probe.py` 的命令，改成"回查指令流"
- 配套文件里的三条 py 工具说明删除（`java_class_probe` / `check_style` / `check_i18n`）
- 删掉整节「§6 复现分析」（原本就是 `java_class_probe.py` 的用法），原 §7 顺延为 §6
- `images/m4-*.png` 的清单改成实际存在的 17 张

> 两个 lint 脚本本身保留：`code_design.md` 里仍然要求"改完代码跑一次
> `python doc/tools/check_style.py` / `check_i18n.py`"，只是不再写进 README。

> ⚠️ 本节结论（27 张全提交）在 §43 被推翻：开发过程截图改为不发布，只留 5 张。

## 42. 图片清单与"必须提交"体检（第二十四轮）

### 42.1 doc/images：27 张，全部要提交

合计 0.5 MB，`.gitignore` 没有排除 `doc/images/`。文档里的相对链接直接指向这些文件，
缺一张就是一处裂图。已在 [doc/README](README.md) §4 加了**逐张标记表**：

| 标记 | 含义 | 数量 |
|---|---|---|
| ✅ 现行 | 当前正文 / README 正在引用 | 21 |
| ⚠️ 历史 | `m0`/`m1` 里程碑截图；`m2-menu` / `m2-shop` / `m3-settings`（已被 m4 版取代）；`m4-village-gold`（功能已删） | 6 |

其中 `m4-village-gold.png` 记录的是 §29 那个"村庄金币提示条"，该功能在 §35 已删掉，
保留只为留档。

`git ls-files` 显示 **11 张已入库，16 张 `m4-*.png` 还是未跟踪**，需要一起提交。

### 42.2 更要紧的：有 8 个源码文件没入库

顺手体检发现，如果现在直接推到 GitHub，**clone 下来是跑不起来的**：
这些新文件都还是未跟踪状态（`??`）。

| 文件 | 为什么必须有 |
|---|---|
| `script/battle/stage_intro.gd`(+`.uid`) | `battle.tscn` 挂着这个脚本，缺了场景加载失败 |
| `script/battle/cutscene.gd`(+`.uid`) | 胜负过场 |
| `script/battle/charge_bar.gd`(+`.uid`) | 蓄力条 |
| `script/battle/slot_frames.gd`(+`.uid`) | 背包格子边框 |
| `script/village/shop_cursor.gd`(+`.uid`) | 商店选中框 |
| `script/util/game_paths.gd`(+`.uid`) | 存档路径（`Settings` / `Game` 都依赖） |
| `assets/frames/enemy2_frames.tres` | `enemy.gd` 里 `preload`，缺了第二套小怪直接报错 |
| `icon.png` + `icon.png.import` | `project.godot` 的 `config/icon` |

一条命令解决：

```powershell
git add doc/images doc/tools \
        snowball-fight/script snowball-fight/assets/frames/enemy2_frames.tres \
        snowball-fight/icon.png snowball-fight/icon.png.import
```

> `.uid` 和 `.import` 必须一起提交（Godot 4 靠它们稳定引用资源）；
> `.gitignore` 只挡 `_*.gd` / `_*.tscn` 那类临时脚手架，不会误伤这些。

## 43. 开发过程截图与 py 工具不入库（第二十五轮）

按"其他人也不关心开发过程"的意见，`.gitignore` 增加两条：

```gitignore
# doc/images 里只发布示意图和 README 首页的图，其余都是开发时逐帧对照的截图
doc/images/*
!doc/images/grid-model.png
!doc/images/village-map.png
!doc/images/m2-title.png
!doc/images/m2-village.png
!doc/images/m3-victory.png

# doc/tools：风格检查 / i18n 检查 / 反编译探针，只在本地开发时用
doc/tools/
```

### 43.1 发布面

| 类别 | 数量 | 说明 |
|---|---|---|
| ✅ 随仓库发布 | **5** | `grid-model` / `village-map`（示意图）+ `m2-title` / `m2-village` / `m3-victory`（README 首页三张） |
| 🚫 仅本地 | **22** | `m0`/`m1` 里程碑、`m2-menu`/`m2-shop`/`m3-settings`、全部 `m4-*` |

后果是有意的：doc/07 正文里那些 m4-\* 截图链接在本地能看、在 GitHub 上失效。
doc/README 的图片清单表跟着加了「发布」一列，逐张标了 ✅/🚫。

### 43.2 已经入库的要先摘掉索引

`.gitignore` 只对**未跟踪**文件生效，之前已提交的 6 张得手动摘掉：

```powershell
git rm --cached doc/images/m0-battle.png doc/images/m1-battle.png `
                 doc/images/m2-menu.png   doc/images/m2-shop.png `
                 doc/images/m3-settings.png doc/images/m4-village-all.png
```

`--cached` 只删索引、保留工作区文件，所以本地照旧能看。
现在 `git ls-files doc/images` 只剩那 5 张。

> `git check-ignore` 对**已跟踪**文件永远返回"未忽略"，要加 `--no-index` 才能看到匹配的规则，
> 判断"哪些已入库的图需要摘掉"时注意这点。

### 43.3 仍然必须提交的

`doc/tools` 排除之后，`code_design.md` 里"改完跑一次 `check_style.py` / `check_i18n.py`"
就变成只有本地有脚本的人能做 —— 这是有意的取舍，两个脚本是给本仓库维护者用的。
§42.2 列的那 8 组源码（`stage_intro.gd` / `cutscene.gd` / `game_paths.gd` 等）一个都不能少，
否则 clone 下来跑不起来。
