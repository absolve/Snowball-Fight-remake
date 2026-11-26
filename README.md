# SnowBall-Fight-remake

用 Godot 重制以前的 J2ME/三星功能机游戏《SnowBall Fight》（雪球大战）。

原作是一款竖向单屏的雪球对战小游戏：站在雪地底部，靠**蓄力控制雪球飞行距离**去打
分层站位的敌人，攒魔力放全屏必杀，打完四所学校的 13 场战斗通关。
目标平台是 240×320 / 128×160 时代的功能机，内部渲染 256×320。

## 结构

```
├── doc/              逆向文档（玩法、数值、AI、素材、重制方案）
├── code_design.md    ★ 编码规范（重构与审查都以它为准）
└── snowball-fight/   ★ Godot 4.7 工程（用 Godot 打开这个目录）
    ├── script/       脚本：data / autoload / boot / village / player / battle
    ├── scene/        场景，与 script/ 一一对应
    ├── data/         数值表（.tres）
    ├── i18n/         文案表（strings.csv）
    └── assets/       原版素材 + 动画资源（sprites/ audio/ frames/）
```

## 怎么跑

1. 用 **Godot 4.7+** 打开 `snowball-fight/project.godot`
2. 直接 F5（主场景是 `scene/boot/title.tscn`，会先播开场）

会依次看到：厂商 logo → 发行商闪屏 → 标题 → 新档菜单（任意键可跳过前两屏）。

| 场景 | 操作 |
|---|---|
| 开场/标题 | `Enter` 或**点 PLAY** 继续；`↑↓` 或**点选** New Game / Saved Game / Settings；`F2` 切语言 |
| 村庄 | 方向键走动（只能在十字街道上）；`Enter` 进商店 / 进学校 |
| 商店 | `←→` 选商品；`↑↓` 切 BUY/EXIT；`Enter` 确认；`Esc` 离开。也可**直接点**货架格子 / BUY / EXIT |
| 战斗 | `A`/`D` 移动；**按住** `Space` 蓄力、松开投掷；`↓` 必杀；`3` 道具（或**点背包格子**直接用）；`R` 重开；`[` `]` 切关卡（开发用） |

标题菜单第三项是设置（语言 / 音效），`F2` 也能随时切中/英，`R` 重开。
按键全部是可改的动作（`project.godot` 的 Input Map），菜单和商店都能用鼠标点。

![标题画面](doc/images/m2-title.png)

## 当前状态

**阶段：M3 打磨（触屏与震动待做）** —— 从开场到通关是一条有音效、有演出、有存档的完整线。

| 已完成 | 内容 |
|---|---|
| 开场 | logo → 发行商闪屏 → 标题 → New Game / Saved Game |
| 村庄 | 十字街道走动、6 个交互点、四校解锁、未解锁显示“禁止入内” |
| 商店 | 道具店 / 药妆店，货架选择、价格与金币、重复/满格/钱不够的提示 |
| 战斗 | 蓄力投掷、4 种武器附魔、5 格背包、三档必杀、敌人 AI、Boss |
| 进度 | 胜利推进关卡（`Db.next_stage`），重玩旧校只刷金币；通关标记 |
| 存档 | `user://save.cfg`：金币 / 关卡 / 魔力 / 通关 / 背包 |
| i18n | `i18n/strings.csv` 52 条文案，中英双语，`F2` 或设置页切换并记住 |
| 音效 | 8 个事件沿用原版编号，单播放器；设置页可关 |
| 演出 | 命中/爆炸/未命中/受伤特效，胜负定格（VICTORY!! / YOU LOSE + 英雄姿势 + 金币） |
| 设置 | 标题菜单第三项：语言、音效 |

![村庄](doc/images/m2-village.png)

![结算](doc/images/m3-victory.png)

剩下的：**触屏适配**、**震动**（按要求后置），以及试玩之后再做的平衡微调。
里程碑与验收标准见 [doc/07](doc/07-godot-port-plan.md) §13。

## 从这里开始

- 想懂这游戏怎么玩 → [`doc/01-gameplay.md`](doc/01-gameplay.md)
- 想要数值 → [`doc/02-numbers.md`](doc/02-numbers.md)
- 想改敌人 AI → [`doc/03-enemies-bosses.md`](doc/03-enemies-bosses.md)
- 想动手做 → [`doc/07-godot-port-plan.md`](doc/07-godot-port-plan.md)（i18n 见 §17）
- 全部文档索引 → [`doc/README.md`](doc/README.md)

## 原始物证

- jar：`SnowBallFight_NokiaS40_240x320_HD.jar`（需自备，不随仓库分发）
- 反编译源码：同目录 `GameScreen.java`（2,693 行，单类实现全部逻辑）
- 逆向工具：[`doc/tools/java_class_probe.py`](doc/tools/java_class_probe.py)

## 声明

游戏与原素材版权属于其原作者与移植者（`wait4u/neomnt`）。本仓库只做技术分析与重写；
`assets/` 里的美术与音频是原版资源，仅供本地开发，公开发布前请替换成自己重绘/重录的素材。
