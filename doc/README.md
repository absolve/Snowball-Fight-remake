# SnowBall Fight · 逆向与重制文档

本目录是从 `SnowBallFight_NokiaS40_240x320_HD.jar` 逆向出的一份**可执行的规格说明**，
目标是把这款 2003 年前后的 J2ME 雪球对战游戏完整复刻到 Godot。

## 1. 分析对象

| 项 | 路径 / 值 |
|---|---|
| 原始 jar | `SnowBallFight_NokiaS40_240x320_HD.jar`（277,029 B，需自备，不随仓库分发） |
| 清单 | 同目录 `…​.jad`（CLDC-1.1 / MIDP-2.0，MIDlet `SnowBallFight`） |
| 类文件 | `SnowBallFight.class`（648 B）+ `GameScreen.class`（47,409 B） |
| 反编译源码 | `GameScreen.java`，**2,693 行**（全部逻辑都在这一个类里） |
| 资源 | 111 张 PNG（全部为设计尺寸的 2 倍）+ 8 个 WAV |
| 移植说明 | 同目录 `README.txt`（乌克兰语，记录了移植者的改动历史） |

> 这套源码是**“原始商业游戏 → S40 HD 移植版”**，不是原版。
> 移植者做的改动（2× 分辨率、无敌开关、音效修补、线程修补）已在
> [00-overview](00-overview.md) §1 逐条列出，逆向前必须先看那张表。

## 2. 分析方法

1. **通读反编译源码**，按“画面 / 战斗 / 敌人 / 道具 / 进度”五块拆解
   （单文件 2693 行，没有类层次，只能顺着 `screen` 与 `paintGame` 读）。
2. **对反编译歧义处回查字节码**。J2ME 反编译器的通病是 `boolean` 与 `int`
   共用栈槽，会把 `-4…+4` 的整数渲染成 `? true : true`。凡遇到这种代码，
   用 `doc/tools/java_class_probe.py` 直接读指令流。
   - 因此发现并还原了**敌人瞄准漂移表**（[03](03-enemies-bosses.md) §4）——
     这是全作最核心、也最容易被逆向错过的机制。
   - 因此确认了**关卡推进的 off-by-one**（[05](05-progression.md) §4）。
3. **按绘制公式重建画面**。逻辑坐标 → 像素坐标全在 `paintGame` 里，
   用原版素材按公式拼了一张示意图（[images/grid-model.png](images/grid-model.png)），
   用来确认“22 列 × 7 行”的网格模型。
4. **素材反查**。用源码全文检索确认哪些图被引用、哪些是死资源；
   `txt*.png` 是白字透明底，必须叠深色底才能读。

## 3. 可信度分级

文档里每个数值都尽量标注了来源行号，可信度分三级：

| 级别 | 标记 | 含义 |
|---|---|---|
| A | ✅ | **源码直读**，数值确定（例：HP=106 见 `GameScreen.java:569`） |
| B | ⚠️ | **反编译 + 字节码核对**，公式确定但语义需注意（例：漂移表、关卡推进） |
| C | ❓ | **推断 / 需实机验证**（例：真实 tick 率、`getGameAction` 的设计意图） |

已知的 **C 级** 项目（重制时必须自己拍板）：

| 项 | 文档位置 | 现状 |
|---|---|---|
| 原版真实帧率 | [02](02-numbers.md) §7 | 代码 sleep 8–38 ms，但被绘制阻塞；按道具文案反推设计值为 **10 Hz** |
| 敌人两套贴图为何随机 | [06](06-assets.md) §4 | 代码就是 `get_random(2)`，找不到设计动机 |
| `getGameAction` 的数字为何错位 | [01](01-gameplay.md) §2 | 与 MIDP 标准不符，但物理键码正确，推测是移植者改动 |
| 128×160 原版的精确坐标 | 全篇 | 现在所有坐标都是“2× 移植版”的值，除以 2 是推测 |

## 4. 文档地图

建议按顺序读：

| # | 文件 | 内容 | 读者 |
|---|---|---|---|
| 00 | [00-overview.md](00-overview.md) | 技术元信息、架构、**画面状态机**、存档、音效、反编译坑 | 所有人，先读这个 |
| 01 | [01-gameplay.md](01-gameplay.md) | 战斗规则：网格模型、两段蓄力、命中判定、伤害、特殊攻击、HUD | 想懂玩法的人 |
| 02 | [02-numbers.md](02-numbers.md) | **全部数值表**（唯一权威） | 调数值/做表的人 |
| 03 | [03-enemies-bosses.md](03-enemies-bosses.md) | 关卡编成、移动 AI、**瞄准漂移表**、Boss、原版 bug 清单 | 写 AI 的人 |
| 04 | [04-items-economy.md](04-items-economy.md) | 8 种道具、武器机制、背包、商店、金币、性价比 | 做经济系统的人 |
| 05 | [05-progression.md](05-progression.md) | 村庄地图、四校解锁、关卡推进（含 off-by-one）、通关 | 做流程的人 |
| 06 | [06-assets.md](06-assets.md) | 111 张图 + 8 个音效的清单与用途 | 做美术/资源的人 |
| 07 | [07-godot-port-plan.md](07-godot-port-plan.md) | **Godot 重制方案**：目录、数据表、节点树、算法、里程碑 | 动手实现的人 |

配套文件：

- [images/grid-model.png](images/grid-model.png) —— 战斗空间示意图
  （用原版素材按绘制公式重建，**不是游戏截图**）
- [images/village-map.png](images/village-map.png) —— 村庄可行走区域与 6 个交互点
  （原版 `village.png` + 按判定条件叠加的标注）
- [images/m0-battle.png](images/m0-battle.png) —— M0 战斗原型的实机截图
- [images/m1-battle.png](images/m1-battle.png) —— M1 完整战斗（中文界面）的实机截图
- [images/m2-title.png](images/m2-title.png)、[m2-village.png](images/m2-village.png)、
  [m2-shop.png](images/m2-shop.png)、[m2-menu.png](images/m2-menu.png)
  —— M2 的开场、村庄、商店、新档菜单
- [images/m3-victory.png](images/m3-victory.png)、[m3-settings.png](images/m3-settings.png)
  —— M3 的胜负演出与设置页
- [tools/java_class_probe.py](tools/java_class_probe.py) —— JVM class 反汇编小工具，
  用于核对反编译歧义
- [tools/check_style.py](tools/check_style.py) —— 按 [`code_design.md`](../code_design.md)
  检查工程代码风格（camelCase / 显式类型 / 无 BOM / 行宽…），改完代码跑一次：
  `python doc/tools/check_style.py`
- [tools/check_i18n.py](tools/check_i18n.py) —— 检查代码里每个 `tr()` key 都在
  `i18n/strings.csv` 里（漏 key 只会静默显示原文）：`python doc/tools/check_i18n.py`

编码规范在仓库根的 [`code_design.md`](../code_design.md)，是重构与代码审查的唯一依据。

Godot 工程在仓库根的 `snowball-fight/`（不在本目录内），
重制进度与验收记录见 [07-godot-port-plan.md](07-godot-port-plan.md) §13。

## 5. 十条关键结论（如果只读一段）

1. **战斗是格子游戏**：22 列 × 7 行，1 列 = 10 像素；敌人按行分层，英雄在底部。
2. **蓄力 = 射程，不是威力**：`目标行 ≈ 8 − 蓄力档`（0…7），离得越近要蓄得**越少**。
3. **命中判定**：列容差 ±1；行容差按 `e_y ≤ 4 / ≥ 5` 分两段（`k+real ∈ {7,8}` / `{8,9}`）。
4. **Boss 弱点**：Boss 恒在第 6 行，只有蓄力 2/3/4 能打到，**蓄力 2 是暴击窗口**（+5 伤）。
5. **敌人会预判**：按英雄列差选一个漂移量（−5…+5 px/tick），命中窗口 ±5/9 像素；
   被“懵”后不再预判，只会直着砸。
6. **魔力靠命中积累**：前 6 次命中 +2，之后 +1，满 36 需 **30 次命中**；
   12/24/36 三个门槛对应三档特殊攻击（全屏伤害 + 群控）。
7. **道具菜单会暂停整局**，这是原作的策略核心。
8. **攻击道具是给下一颗雪球附魔**（一次购买 2 发），防御道具 1 个；背包 **5 格、不可重复**。
9. **实际只有 13 关**（不是 16）：推关是 `last_stage = ++stage`，把 21/31/41 三个“第 1 关”
   跳过了，连带的 3 段“挑战书”剧情成了死代码。
10. **通关后存档会写成 46**，重进第 4 学校会读到无效关卡配置（重启后直接空场卡死）。

## 6. 复现分析

```powershell
# 反汇编某个方法的常量（回答“这个标志位到底是 1 还是 -1”）
python doc/tools/java_class_probe.py `
  "<解包目录>/GameScreen.class" `
  e_attack_ai --consts

# 列出全部方法
python doc/tools/java_class_probe.py <GameScreen.class> --list
```

工具只解析 class 常量池与 `Code` 属性的指令流，不做完整反编译——
够用来核对反编译器读错的那几十个字节。

## 7. 来源与声明

- 游戏与素材版权属于原作者/发行商（`SnowBallFight`，移植者署名 `wait4u/neomnt`）。
  本目录只做**技术分析**，用于个人学习性质的重制。
- 文档中的代码片段是对反编译产物的引用与改写，不构成对原作品的再分发许可。
- 若要把本项目公开，建议只发布**重写的代码与重绘的素材**，不附带原始 jar 内的美术资源。
