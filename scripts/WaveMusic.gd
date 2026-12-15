extends Node
## 坊巷守灯人 · 双曲循环播放器（Godot 4）
## 加为 Sfx 的子节点。外部只需传入音量和是否进入后段。
const EARLY := "res://assets/audio/bgm/bgm_01_fishlights.ogg"
const LATE := "res://assets/audio/bgm/bgm_02_drums.ogg"
const FADE_SECONDS := 1.5
const TRIM_DB := -9.0
var early: AudioStreamPlayer
var late: AudioStreamPlayer
var mix := 0.0
var target := 0.0
var _gain := 1.0
## 起播计数，仅用于自测：每首曲只应各起播一次
var play_count := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	early = _player(EARLY)
	late = _player(LATE)
	_apply_levels()
	early.play()
	set_process(false)

func _player(path: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	var music := load(path) as AudioStreamOggVorbis
	assert(music != null, "未找到 OGG 音乐，请先导入资源 " + path)
	music.loop = true
	music.loop_offset = 0.0
	player.bus = &"Master"
	player.stream = music
	player.volume_db = -100.0
	add_child(player)
	return player

func set_music_volume(value: float) -> void:
	_gain = clampf(value, 0.0, 1.0)
	if is_node_ready():
		_apply_levels()

func set_late(enabled: bool) -> void:
	var dest := 1.0 if enabled else 0.0
	if dest == target:
		return
	target = dest
	var incoming := late if enabled else early
	if not incoming.playing:
		incoming.play()
		play_count += 1
	set_process(true)

func _process(delta: float) -> void:
	mix = move_toward(mix, target, delta / FADE_SECONDS)
	_apply_levels()
	if absf(mix - target) < 0.001:
		var outgoing := early if target == 1.0 else late
		outgoing.stop()
		set_process(false)

func _apply_levels() -> void:
	var angle := mix * PI * 0.5
	early.volume_db = _level(cos(angle))
	late.volume_db = _level(sin(angle))

func _level(factor: float) -> float:
	return maxf(-100.0, TRIM_DB + linear_to_db(maxf(_gain * factor, 0.000001)))
