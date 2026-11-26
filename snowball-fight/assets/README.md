# 素材来源

`sprites/` 与 `audio/` 里的文件是从下面这个 jar 解包出来的原始素材，**未经修改**：

```
SnowBallFight_NokiaS40_240x320_HD.jar
```

> jar 需自备（原版商业游戏，不随本仓库分发）。
> `frames/` 不是原版文件，是按 [doc/06-assets.md](../doc/06-assets.md) 的帧序配出来的 Godot `SpriteFrames`。

- 111 张 PNG：**全部是设计尺寸的 2 倍**（原版内部 128×160，移植版抬到 256×320），
  所以把游戏视口设成 256×320 就能 1:1 对上坐标。详见 [doc/06-assets.md](../doc/06-assets.md)。
- 8 个 WAV：`0/1/3/4/5/6/8/9`（编号不连续，原版 `MPlay()` 的 switch 只映射这 8 个）。

## 版权提示

游戏与素材版权属于原作者与移植者（`wait4u/neomnt`），这里只是为了本地开发方便而放进来。
**如果要公开发布这个仓库，建议把这些 PNG/WAV 换成自己重绘/重录的素材**，
只保留重写的代码与文档（`doc/` 里的分析与数值不受影响）。

## 重命名计划

目前沿用原版文件名（`hero0..4`、`enemy0{0..3}`、`boss{S}{F}`、`item0..8` ……）。
等 M3 打磨阶段再按 [doc/07-godot-port-plan.md](../doc/07-godot-port-plan.md) §11
改成可读命名（`hero/idle_0.png` 这种），现在改只会增加对照成本。
