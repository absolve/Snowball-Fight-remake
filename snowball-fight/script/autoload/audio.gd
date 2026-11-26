extends Node
## 音效播放（autoload 名：Audio，宿主场景是 scene/autoload/audio.tscn）。
##
## 原版只有一个 Player，播新声音前先停掉旧的（GameScreen.java:2643-2651），
## 而且编号不连续：MPlay() 的 switch 只映射 0/1/3/4/5/6/8/9 这 8 个文件。
## 这里用"事件编号 → 文件"的查表，调用方只关心事件。
##
## 编号沿用原版，方便和 doc/00-overview §5 对照：
##   0 logo / 1 使用道具 / 2 投掷 / 3 命中敌人 / 4 英雄受伤 / 5 特殊攻击 / 6 失败 / 7 胜利

enum Sfx {
	Logo,
	Item,
	Throw,
	Hit,
	Hurt,
	Special,
	Lose,
	Win,
}

const SOUNDS: Array[AudioStream] = [
	preload("res://assets/audio/9.wav"),
	preload("res://assets/audio/1.wav"),
	preload("res://assets/audio/6.wav"),
	preload("res://assets/audio/5.wav"),
	preload("res://assets/audio/4.wav"),
	preload("res://assets/audio/8.wav"),
	preload("res://assets/audio/3.wav"),
	preload("res://assets/audio/0.wav"),
]

@onready var player: AudioStreamPlayer = $sfx


## 播放一个事件音；音效关闭时直接返回（对应原版 s_play == 2）
func play(sfx: int) -> void:
	if not Settings.soundOn:
		return
	if sfx < 0 or sfx >= SOUNDS.size():
		return
	player.stream = SOUNDS[sfx]
	player.play()


func stop() -> void:
	player.stop()


## 退出时放开 stream，否则 Godot 会在退出时报 "resources still in use"
func _exit_tree() -> void:
	if player != null:
		player.stop()
		player.stream = null
