# 00 · 总览：Snowball Fight (J2ME) 逆向架构说明

> 逆向对象：`SnowBallFight_NokiaS40_240x320_HD.jar`（277,029 B）与其解压后的
> `GameScreen.class` / 反编译的 `GameScreen.java`（2,693 行）。
> 所有结论都标注了来源行号，可直接回查。少数反编译歧义处已用字节码
> （`doc/tools/java_class_probe.py`）核对，见 [README](README.md) 的“可信度分级”。

## 1. 作品元信息

| 项 | 值 | 来源 |
|---|---|---|
| MIDlet 类 | `SnowBallFight`（648 B，仅做 `Display.setCurrent(new GameScreen(this))`） | `SnowBallFight.class` |
| 主类 | `GameScreen`（47,409 B，`extends Canvas implements Runnable`） | `GameScreen.class` |
| MIDlet-Name | `SnowBallFight HD (Nokia S40 240x320)` | `.jad:3` |
| MIDlet-Vendor | `wait4u/neomnt (S40 HD port)` | `.jad:4` |
| MIDlet-Version | `1.0` | `.jad:5` |
| 配置 / 描述档 | CLDC-1.1 / MIDP-2.0 | `.jad:6-7` |
| class 文件版本 | major 46（Java 1.2 目标，J2ME 常规） | 字节码头 |
| 内部渲染分辨率 | **256 × 320**（虚拟缓冲，非设备分辨率） | `GameScreen.java:17-19` |
| 设备适配 | 全屏 + 逐行 `drawRGB` 最近邻缩放到真实屏 | `GameScreen.java:725-762` |
| 资源 | 109 张 PNG + 8 个 WAV（详见 [06-assets](06-assets.md)） | jar 目录 |
| 存档 | `RecordStore`：`hero`（1 个 int）、`config`（1 个 int） | `GameScreen.java:319-402` |

### 版本谱系（很重要）

这份源码**不是原始商业版**，而是“原始 J2ME 游戏 → 乌克兰语移植说明的 S40 HD 移植版”。
移植者在原版基础上做了下列改动，逆向时不能当成原版设计：

| 移植改动 | 证据 | 对重制的影响 |
|---|---|---|
| 内部分辨率 128×160 → **256×320**（纹理 2 倍放大） | `README.txt:4-5`；代码里几乎每个绘制坐标都带 `*2`，而字面常量（如 `166`）已经是 2 倍后的值 | 本项目按 256×320 复刻最省事，见 [07-port-plan](07-godot-port-plan.md) |
| 新增“Invincible”作弊开关（`god_mode`） | `GameScreen.java:69`、`1122-1134`、`1864` | 原版没有，重制可保留为调试项 |
| 音效改为“整段读入内存再建 Player”，并显式 `realize/prefetch` | `GameScreen.java:2652-2667` | 纯移植修补，无设计含义 |
| 后台线程 `gameOn` 归属 bug 的修补（多处在 `keyPressed` 里补 `startThread()`） | `GameScreen.java:2300-2301`、`2353` | 说明原版线程模型脆弱，重制不要照搬 |
| 字节码层把 `StringBuilder` 换成 `StringBuffer`（CLDC 没有前者） | `README.txt:170-183` | 源码里看不出来，无设计含义 |

> ⚠️ 因此代码里的 **tick 速率（`game_speed` 8…38 ms）是移植者重调过的**，而道具描述
> 文字（“7 sec”）是按**原版 10 Hz**写的。两者不一致，见 [02-numbers](02-numbers.md) §7。

## 2. 技术架构

整款游戏是**一个类 + 一个 switch**：没有实体类、没有场景图、没有 ECS。所有状态是
`GameScreen` 的 100 多个 `int` / `int[]` 字段，所有画面是 `paintGame()` 里对
`this.screen` 的一长串 `if/else`（`GameScreen.java:764-1275`，约 500 行）。

```
SnowBallFight (MIDlet)
└── GameScreen : Canvas, Runnable
    ├── 状态字段：screen(当前画面) / state(战斗阶段) / game_state(胜负) / m_mode(光标)…
    ├── paint(Graphics)         → paintGame(vg) 画进 256×320 虚拟缓冲 → 逐行缩放 blit
    ├── run()                   → 后台线程主循环：sleep(game_speed) → 更新 → repaint()
    ├── loadImage(int) / destroyImage(int)  → 按“画面组”批量载入 / 置 null + System.gc()
    ├── keyPressed(int)         → 所有画面的输入（约 350 行）
    └── RecordStore              → 存档
```

### 2.1 绘制管线

1. `paint(Graphics g)`：首次调用时创建 `vbuf = Image.createImage(256, 320)` 与
   `vsrc = new int[256*320]`（`GameScreen.java:730-737`）。
2. `paintGame(vg)` 把整个画面画进 `vbuf`。
3. `vbuf.getRGB(vsrc, 0, 256, 0, 0, 256, 320)` 取出全部像素；
   再按 `mapX[x] = x*256/width`、`mapY[y] = y*320/height` 做**最近邻逐行**放大/裁剪，
   `g.drawRGB(行, …, 1)` 逐行贴到屏幕（`GameScreen.java:743-761`）。
4. 因此整个游戏只认 256×320 一个坐标系，实机分辨率完全由这张缩放表适配。

> 重制启示：Godot 里用 `SubViewport(256×320)` + `stretch mode = canvas_items/keep` 即可
> 等价复现，不需要写缩放代码。

#### 2.1.1 持久画布 + 脏标记式重绘（读代码必知）

`vbuf` 在两次 `paint()` 之间**不会清空**，`paintGame` 只重画“会变的部分”。
这解释了一堆莫名其妙的标志位：

| 每帧必画 | 只在“脏”时画 |
|---|---|
| 背景条、雪地白底、英雄、敌人、Boss、雪球、命中特效 | `ui.png / under.png / options.png`（由 `p_mode` 控制，画完置 2 就再不画，`:855-864`） |
| 横幅文本（画完即清空 `message`） | 道具槽图标（只在首帧与删除道具时重画，`del != -1`，`:879-880`） |
| 关卡入场字 | 英雄 HP 条（只在**受击**时重画，`h_timer_p` 的 −1…−5 周期，`:881-897`） |
| | 魔力条 / 武器框（由 `d_gauge` 驱动，`draw_gauge` `:1429-1456`） |

⇒ 所以 **`p_mode`、`d_gauge`、`h_timer_p` 本质上就是脏标记**，不是游戏状态。
如果按“每帧重画”的思路去读代码，会找不到画 HUD 的地方。

重制时不必复刻这套优化（Godot 全量重画 256×320 毫无压力），
但**知道它存在**能省掉很多“这个 UI 到底在哪画的”困惑。
另外这也解释了为什么改分辨率/窗口尺寸后画面可能残留鬼影——缓冲尺寸变了而脏标记没重置。

### 2.2 主循环与 tick

```java
while (true) {
  while (gameOn) {
    if (screen == 6) {                 // 战斗中
      if (state == 1) {                // 1 = 正式开打
        Thread.sleep(game_speed);      // ← 帧间隔，唯一的时间源
        …更新蓄力、敌人 AI、雪球、AI 计时…
        repaint(); serviceRepaints();  // ← 阻塞到画完
      } else if (state == 2) { …STAGE 入场动画… }
      else if (state == 3) { …结算转场… }
    } else { …各画面动画步进… }
  }
  Thread.sleep(100); break;
}
this.thread = null;
```

关键点：

- **只有 `state == 1` 才 `sleep(game_speed)`**。其它状态每帧只 `repaint()`，
  速度取决于绘制耗时。
- 逻辑与绘制耦合：`draw_enemy()` / `draw_text()` / `draw_item()` 这类“绘制函数”里
  夹着状态推进（例如 `draw_enemy` 里推进死亡倒计时并判胜负，`GameScreen.java:1379-1400`）。
  这是原版的实现风格，重制时**必须把这些副作用挪到 update**。
- 实际帧率 = `1 / (game_speed + 绘制耗时)`。真机上绘制远慢于 8…38 ms，
  所以“Speed”档位主要影响蓄力速度与 AI 节奏，并非线性的帧率倍率。

### 2.3 资源管理

`loadImage(int)` 按“画面组”批量解图，`destroyImage(int)` 置 null 并 `System.gc()`
（`GameScreen.java:404-558`）。分组编号：

| 组 | 内容 | 载入时机 |
|---|---|---|
| `1` | 数字 0-9、`logo.png` | 启动 logo 画面（且在同一帧内立刻释放，见 §3 的 `-1`） |
| `2` | `mm/bk/sl/play/check` 菜单框架 | 主菜单、标题、结算 |
| `3` | `village/school/hero_icon` | 村庄地图 |
| `6` | 角色、敌人、道具、特效、HUD 小图（最大一组） | 进入战斗 |
| `7` | `boss{XY}.png` ×4 | 进入有 Boss 的战斗 |
| `8` / `9` | 特殊攻击过场图 | 特殊攻击 |
| `31` | `shop0/shop1` | 商店 |
| `100` | `back{school}.png` | 战斗背景（按学校） |
| `200` / `-200` | 胜利 / 失败演出 | 结算 |
| `-6` | `word-0..4`（S T A G E）+ `stage{n}.png` | 关卡入场 |
| `-2` | 发行商/网址闪屏 | 启动 |

> 这套“手动生命周期”是 2003 年 J2ME 堆只有几百 KB 的产物。Godot 不需要，但
> **分组本身是有价值的画面/资源清单**，可直接当 Godot 的场景资源清单用。

## 3. 画面状态机

`screen` 字段是唯一的画面路由（`GameScreen.java:764-1275` 的判分支，转移写在 `keyPressed`）。
`-1` 是字段初值，所以“logo”是启动后的第一屏。

| screen | 画面 | 进入方式 | 关键出口 |
|---|---|---|---|
| `-1` | 厂商 logo（`logo.png`） | 程序启动（字段初值） | 任意键 → `-2` |
| `-2` | 发行商闪屏（`present/sam_logo/http1/http2`） | `-1` | 任意键 → `1` |
| `1` | 标题（`mm.png` + `title.png`） | `-2` | PLAY（`#`/右软键）→ `-88`；返回（`*`/左软键）→ `2` |
| `2` | 主菜单（1.Play 2.Instructions 3.Configuration 4.Quit） | 标题/返回 | 1→`-88`，2→`5`，3→`4`，4→退出 |
| `-88` | New Game / Saved Game | 主菜单 1 | 开火→`3`（并按选项重置存档）；返回→`2` |
| `3` | **村庄地图**（`village.png`，十字形街道） | `-88` / 结算 / 商店返回 | 开火：商店→`31`，学校→`6`；返回→`2` |
| `31` | 商店（买/退 + 4 个货位） | 村庄站在商店门口按开火 | 返回→`3` |
| `4` | 设置（Sound / Vibration / Speed / Invincible） | 主菜单 3 | 返回→`2`（写存档） |
| `5` | 帮助菜单（1.Control Keys 2.Offense items 3.Defense items） | 主菜单 2 | 1/2/3→`-33`；返回→`2` |
| `-33` | 帮助正文（`txt4/txt1/txt2.png` 叠图） | `5` | 返回→`5` |
| `100` | 暂停菜单（1.Resume 2.MainMenu 3.Sound 4.Instructions 5.Quit） | 战斗中按 `#`/右软键 | 1→`6`；2→`2`；4→`-5`；5→退出 |
| `-5` | 暂停内帮助（`txt4b.png`） | `100` 的 4 | 任意键→`100` |
| `77` | “Loading” 文本（只画一帧） | `init_game()` 开头 | 立即转 `6` |
| `6` | **战斗** | 村庄进入学校 | 胜→`201`，负→`-200` |
| `8` → `9` | 特殊攻击过场（约 50 + 46 帧） | 战斗中按下键且 mana≥12 | 回到 `6`（并结算全屏伤害） |
| `200` | 胜利演出（51 帧） | `201` | `300`（或通关时 `1000`） |
| `201` | 结算转场（推进关卡、换资源） | 胜利时由 `run()` 置 | `200` |
| `-200` → `-201` | 失败/倒地演出（101 帧） | 失败时由 `run()` 置 | `300` |
| `300` | 金币结算（“Good Job! / Acquired Gold: N”） | `200` 或 `-201` 结束 | 任意键→`3`（金币入库） |
| `1000` | 通关图（`allClear.png`） | 打完第 13 场（关卡 44，`state == 10`） | 任意键→`300` |

### 3.1 三个战斗阶段的 `state`

| state | 含义 | 行为 |
|---|---|---|
| `0` | 未开始（`init_game` 之前） | — |
| `2` | 关卡入场 | 20 帧内逐字弹出 “S T A G E n”，然后 `state = 1` |
| `1` | 战斗中 | 主循环跑 AI / 雪球 / 蓄力 |
| `3` | 战斗结束判定 | 依据 `game_state` 转 `201` 或 `-200` |
| `10` | 已通关 | `screen 201` 时改走 `1000` |

`game_state`：`0` 进行中、`1` 失败、`2` 胜利。

### 3.2 其它 UI 状态字段

| 字段 | 作用 |
|---|---|
| `m_mode` | 当前画面的光标项（菜单项 / 商店货位 / 选中建筑类型）。**一个字段被所有画面复用**，是本作最容易踩坑的地方 |
| `s_item` | 商店里 Buy / Exit 的选择（0 = Buy，1 = Exit） |
| `b_item` | 商店货位 0…3 |
| `s_play` | 音效开关 1 = ON、2 = OFF |
| `v_mode` | 振动 1 = ON、2 = OFF |
| `god_mode` | 无敌 1 = OFF、2 = ON（移植新增） |
| `p_mode` | HUD 静态图层是否已吸附（1 → 画一次后置 2） |
| `message` | 底部横幅文本，画完即清空（`draw_text`，`GameScreen.java:1287-1296`） |

## 4. 存档格式

`RecordStore` 两个仓库（`GameScreen.java:319-402`）：

| RecordStore | 内容 | 编码 |
|---|---|---|
| `hero` | 1 条 int | `saved_gold * 10000 + last_stage * 100 + mana` |
| `config` | 1 条 int | `speed`（1…5） |

解码（`printScore`，`GameScreen.java:367-371`）：

```java
last_stage = i % 10000 / 100;   // 十位与百位 = 关卡号，如 21
saved_gold = i / 10000;         // 金币
mana       = i % 100;           // 魔力 0…36
```

- 因此 `last_stage` 上限 99、`mana` 上限 99（实际封顶 36），金币受 int 上限保护（>21 万才会溢出）。
- 没存档时：`last_stage = 11`、`saved_gold = 0`、`mana = 0`、`speed = 4`。
- “New Game” 会把 `last_stage = 11`、`saved_gold = 0`、`mana = 0` 立刻写回；
  “Saved Game” 直接读。**HP 不入档**（每场战斗开始回满）。
- 只在三个时点写档：标题/新游戏、每次 `screen == 300` 结算、离开设置画面。
  ⇒ 中途退出战斗不会丢金币，但也不会保存本场进度。

## 5. 音效与振动

`MPlay(int)`（`GameScreen.java:2601-2669`）只保留**一个** `Player`，播新声音前
先 `stop/close` 旧的。`s_play == 1` 才出声；任何失败都退回 `Manager.playTone()`。

| id | 文件 | 触发点 |
|---|---|---|
| 0 | `9.wav` | logo 画面 |
| 1 | `1.wav` | 使用道具 |
| 2 | `6.wav` | 投出雪球（`make_attack`） |
| 3 | `5.wav` | 命中敌人 / 结算画面按键 |
| 4 | `4.wav` | 英雄被打中 |
| 5 | `8.wav` | 发动特殊攻击 |
| 6 | `3.wav` | 失败演出 |
| 7 | `0.wav` | 胜利结算 |
| 其它 | — | `playTone(52 + id*5, 120ms, vol 90)` |

振动 `call_vib(int)`（`GameScreen.java:2682-2687`）：`v_mode == 1` 时
`vibrate(n * 70 + 50)` 毫秒 ⇒ 挨打 120 ms（`n=1`）、特殊攻击 260 ms（`n=3`）。

## 6. 反编译注意事项

逆向这份源码时踩到的坑，重制/再分析时会再遇到：

1. **`boolean` 与 `int` 在字节码里共用栈槽**，反编译器会把“0/1/−1 的 int”渲染成
   `true/false`。最典型的是 `e_attack_ai` 里的射击漂移值，源码里显示成
   `bool = ((m=get_random(3))==0) ? true : ((m==1) ? true : true)` 这种死代码，
   真实值是 **−4…+4 的整数**（见 [03-enemies-bosses](03-enemies-bosses.md) §4）。
   → 凡是看到 `? true : true`，都必须回字节码核对。
2. **移植者把字面常量预先乘 2**，但表达式里的 `*2` 还留着。于是同一个画面里
   `h_x * 5 * 2`（表达式）和 `166`（字面量，= 83×2）混用。还原设计坐标时
   要把字面量除以 2。
3. `getGameAction()` 的分支值与 MIDP 标准常量（UP=1/DOWN=2/LEFT=3/RIGHT=4/FIRE=5）
   **对不上**，见 [01-gameplay](01-gameplay.md) §2。物理键码（50/52/54/56/51/42/35）是可靠的。
4. 大量“绘制函数里改状态”的副作用，不能当纯函数读。
5. 若干真 bug（`e_move_ai` 的 `i==1` 分支重复、`check_ppang` 的 `ppang=-1` 写在循环内、
   `make_enemy` 忽略入参用 `last_stage`）——记录在
   [03-enemies-bosses](03-enemies-bosses.md) §7「原版 bug 清单」，重制时自行决定修不修。

## 7. 文档地图

| 文件 | 内容 |
|---|---|
| [01-gameplay.md](01-gameplay.md) | 战斗规则：列/行模型、蓄力、命中判定、伤害、特殊攻击、HUD |
| [02-numbers.md](02-numbers.md) | 全部数值表（唯一权威） |
| [03-enemies-bosses.md](03-enemies-bosses.md) | 关卡编成、敌人/Boss AI、瞄准漂移表 |
| [04-items-economy.md](04-items-economy.md) | 8 种道具、价格、商店、金币 |
| [05-progression.md](05-progression.md) | 村庄地图、四校解锁、关卡推进、通关 |
| [06-assets.md](06-assets.md) | 资源清单与音效映射 |
| [07-godot-port-plan.md](07-godot-port-plan.md) | Godot 重制方案 |
