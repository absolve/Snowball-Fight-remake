# SnowBall-Fight-remake

用 Godot 重制以前的 J2ME/诺基亚 S40 功能机游戏《SnowBall Fight》（雪球大战）。

原作是一款竖向单屏的雪球对战小游戏：站在雪地底部，靠**蓄力控制雪球飞行距离**去打
分层站位的敌人，攒魔力放全屏必杀，打完四所学校的 13 场战斗通关。
目标平台是 240×320 / 128×160 时代的功能机，内部渲染 256×320。

## 结构

```
├── doc/              玩法与数值文档、重制记录、原版对照审核
├── code_design.md    ★ 编码规范（重构与审查都以它为准）
└── snowball-fight/   ★ Godot 4.7 工程（用 Godot 打开这个目录）
    ├── script/       脚本：data / autoload / boot / village / player / battle
    ├── scene/        场景，与 script/ 一一对应
    ├── data/         数值表（.tres）
    ├── i18n/         文案表（strings.csv）
    └── assets/       素材与动画资源（sprites/ audio/ frames/）
```

## 怎么跑

1. 用 **Godot 4.7+** 打开 `snowball-fight/project.godot`
2. 直接 F5（主场景是 `scene/boot/title.tscn`，会先播开场）

会依次看到：厂商 logo → 发行商闪屏 → 标题 → 主菜单 → `Play` → New Game / Saved Game
（开场两屏 1.4 s / 1.8 s 自动过，任意键也能跳过）。

| 场景 | 操作 |
|---|---|
| 开场/标题 | `Enter` 进主菜单；主菜单 `1.Play / 2.Instructions / 3.Configuration / 4.Quit`；`F2` 切语言 |
| 村庄 | 方向键走动（只能在十字街道上）；`Enter` 进商店 / 进学校；`Esc` 回主菜单 |
| 商店 | `←→` 选商品；`↑↓` 切 BUY/EXIT；`Enter` 确认；`Esc` 离开。也可**直接点**货架格子 / BUY / EXIT |
| 战斗 | `A`/`D` 移动；`Space` **按两次**（第一下开始蓄力、第二下投出）；`↓` 必杀；`3` 道具（或**点背包格子**直接用）；`Esc` 暂停菜单；`R` 重开；`[` `]` 切关卡（开发用） |

设置里有**音效 / 震动 / 速度（1–5）/ 无敌**四项，和原版 Configuration 一致；`F2` 也能随时切中/英。
按键全部是可改的动作（`project.godot` 的 Input Map），菜单和商店都能用鼠标点。

![标题画面](doc/images/m2-title.png)

## 当前状态

**阶段：M4 审核完成（2026-12-04）** —— 从开场到通关是一条有音效、有演出、有存档的完整线，
并且已经和原版 jar 逐项对照过一轮，见 [doc/08](doc/08-audit-2026-12-04.md)。

| 已完成 | 内容 |
|---|---|
| 开场 | logo → 发行商闪屏 → 标题 → 主菜单 → New Game / Saved Game |
| 村庄 | 十字街道走动、6 个交互点、四校解锁、未解锁显示“禁止入内” |
| 商店 | 道具店 / 药妆店，货架选择、价格与金币、重复/满格/钱不够的提示 |
| 战斗 | 蓄力投掷、4 种武器附魔、5 格背包、三档必杀（含 9.6 秒过场）、两种小怪外观、敌人 AI、Boss |
| 进度 | 胜利推进关卡（`Db.nextStage`），重玩旧校只刷金币；13 关打完进通关图 |
| 通关 | 原版 `allClear.png` 通关图 → 领奖页（Good Job / Gold / press any key） |
| 存档 | `save.cfg`：金币 / 关卡 / 魔力 / 通关 / 背包。**导出的 exe 存在 exe 旁边**，编辑器/Web 存在 `user://` |
| i18n | `i18n/strings.csv` 79 条文案，中英双语，`F2` 或设置页切换并记住 |
| 音效 | 8 个事件沿用原版编号，单播放器；设置页可关 |
| 演出 | 命中/爆炸/未命中/受伤特效，开局 STAGE N 拼字，胜负过场后接领奖画面 |
| 设置 | Configuration：音效 / 震动 / 速度 1–5 / 无敌（照原版 screen 4） |
| 暂停 | 战斗中 Esc：Resume / 回主菜单 / 音效 / 操作说明 / 退出 |
| 说明 | 主菜单 Instructions：按键、攻击道具、防御道具三页（道具页画图标） |

![村庄](doc/images/m2-village.png)

![结算](doc/images/m3-victory.png)

还差的：**触屏虚拟按键**（现在菜单/背包/标题能点，走动和蓄力仍要键盘）、
以及试玩后的平衡微调。震动已经在移动端生效（Android/iOS，80 ms）。

## 和原版的差异

完整清单和验证记录在 [doc/08-audit-2026-12-04.md](doc/08-audit-2026-12-04.md)，这里只列结论：

- **已修**：开火周期随速度档漂移、小怪纵向只走 1 行、被懵的敌人仍掉武器、
  Boss 吃冰球被冻/半伤、结算过场还能扔雪球、无敌时缺受伤音效、通关图缺失、
  必杀过场缺失（现已按 50+46 帧还原）、雪球影子距离/抛物线、敌人开火与决策时序、
  上状态不打断移动。
- **保留（有意取舍）**：英雄起始列 12（原版 5）、标题多一层主菜单、开场自动过场、
  Speed 以 0.1 s 为基准、必杀过场固定 9.6 s（原版默认档约 1.6 s）、
  受击血条延迟与敌人血条时长做了简化。
- **原版 bug 不复刻**：推关 `+11/+12/+10` 会跳过 21/31/41，实际只有 13 关；
  通关存档写成 46 会让下次进第 4 校读到空关卡；小怪左移因 `%3` 在 `dir=30` 也成立会多走
  1 格（左 4 右 3），重制统一为 3 格。

## 从这里开始

- 想懂这游戏怎么玩 → [`doc/01-gameplay.md`](doc/01-gameplay.md)
- 想要数值 → [`doc/02-numbers.md`](doc/02-numbers.md)
- 想改敌人 AI → [`doc/03-enemies-bosses.md`](doc/03-enemies-bosses.md)
- 想动手做 → [`doc/07-godot-port-plan.md`](doc/07-godot-port-plan.md)
- 想知道哪里还没对齐 → [`doc/08-audit-2026-12-04.md`](doc/08-audit-2026-12-04.md)
- 全部文档索引 → [`doc/README.md`](doc/README.md)

## 对照原版

原版 jar **没有入库**（体积 + 版权）。本机放在：

```
C:\Users\xunteng\Downloads\Snowball-Fight_J2ME_EN_SnowBallFight-HD-Nokia-S40-240x320\
  SnowBallFight_NokiaS40_240x320_HD\SnowBallFight_NokiaS40_240x320_HD.jar
```

想亲手跑一遍对照，用 J2ME 模拟器打开这个 `.jar` 即可：

| 模拟器 | 平台 | 地址 |
|---|---|---|
| **KEmulator nnmod** | Windows（XP–11） | [shinovon/KEmulator](https://github.com/shinovon/KEmulator) · 也可以 `winget install -e --id shinovon.KEmnn` |
| **J2ME Loader** | Android | [nikita36078/J2ME-Loader](https://github.com/nikita36078/J2ME-Loader)（应用商店搜 "J2ME Loader"） |
| **freej2me-plus** | 桌面 / libretro 前端 | [TASEmulators/freej2me-plus](https://github.com/TASEmulators/freej2me-plus) |

KEmulator 可以直接把 jar 拖进窗口。屏幕尺寸**随便选**：原版画进一块 256×320 的虚拟缓冲，
最后按实际分辨率缩放，所以 240×320 或其它 S40 机型都能跑。
按键是方向键 + 中间确认键（对应重制版的「方向键移动 / 回车确认」）。

想读源码：jar 里只有 `SnowBallFight.class` + `GameScreen.class`（单类 2,693 行），
用 CFR 反编译 `GameScreen.class` 即可，命令在 doc/08 §1。

## 声明

游戏与原素材版权属于其原作者与移植者（`wait4u/neomnt`）。本仓库只做技术分析与重写；
`snowball-fight/assets/` 里的美术与音频是原版资源，仅供本地开发，公开发布前请替换成自己重绘/重录的素材。