class_name Sfx
extends Node
## 音效：界面音来自 Kenney（CC0），射击/命中/爆炸/主灯受损为代码合成

const UI := {
	"click": "res://assets/audio/ui/click_002.ogg",
	"confirm": "res://assets/audio/ui/confirmation_001.ogg",
	"error": "res://assets/audio/ui/error_002.ogg",
	"wave": "res://assets/audio/ui/bong_001.ogg",
	"select": "res://assets/audio/ui/select_001.ogg",
	"close": "res://assets/audio/ui/close_002.ogg",
	"sell": "res://assets/audio/ui/drop_003.ogg",
	"pluck": "res://assets/audio/ui/pluck_001.ogg",
}

var streams: Dictionary = {}
var players: Array = []
var _idx := 0
var _last: Dictionary = {}
var _music: AudioStreamPlayer
var _music_mul := 1.0
var _sfx_mul := 1.0

func _ready() -> void:
	for k in UI:
		streams[k] = load(UI[k])
	streams["shot"] = _make_tone(1180.0, 0.07, 26.0, 0.0, 0.55)
	streams["hit"] = _make_tone(760.0, 0.08, 30.0, 0.25, 0.45)
	streams["boom"] = _make_boom()
	streams["leak"] = _make_tone(180.0, 0.45, 6.0, 0.1, 0.7)
	streams["pop"] = _make_tone(520.0, 0.10, 22.0, 0.35, 0.4)
	for i in 14:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		players.append(p)
	_music = AudioStreamPlayer.new()
	var bgm: AudioStream = load("res://assets/audio/bgm/hanabatake.ogg")
	if bgm is AudioStreamOggVorbis:
		bgm.loop = true
	_music.stream = bgm
	_music.volume_db = -9.0
	add_child(_music)
	_music.play()

func play(name: String, db: float = -6.0, min_gap: float = 0.0) -> void:
	if not streams.has(name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if min_gap > 0.0 and now - float(_last.get(name, -99.0)) < min_gap:
		return
	_last[name] = now
	var p: AudioStreamPlayer = players[_idx % players.size()]
	_idx += 1
	p.stream = streams[name]
	p.volume_db = db + linear_to_db(maxf(_sfx_mul, 0.001))
	p.play()

# ---------------- 暂停面板音量（0..1，实时生效） ----------------
func set_music_volume(v: float) -> void:
	_music_mul = clampf(v, 0.0, 1.0)
	if _music != null:
		_music.volume_db = linear_to_db(maxf(_music_mul, 0.001)) - 9.0

func set_sfx_volume(v: float) -> void:
	_sfx_mul = clampf(v, 0.0, 1.0)

# ---------------- 合成 ----------------
func _make_tone(freq: float, dur: float, decay: float, noise: float, amp: float) -> AudioStreamWAV:
	var rate := 22050
	var n := int(dur * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(freq)
	for i in n:
		var t := float(i) / float(rate)
		var env: float = exp(-t * decay)
		var s: float = sin(TAU * freq * t) * env
		if noise > 0.0:
			s = lerpf(s, rng.randf_range(-1.0, 1.0) * env, noise)
		var v := int(clampf(s * amp, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w

func _make_boom() -> AudioStreamWAV:
	var rate := 22050
	var dur := 0.35
	var n := int(dur * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var phase := 0.0
	for i in n:
		var t := float(i) / float(rate)
		var env: float = exp(-t * 9.0)
		var f: float = 150.0 * exp(-t * 6.0) + 40.0
		phase += TAU * f / float(rate)
		var s: float = sin(phase) * 0.7 + rng.randf_range(-1.0, 1.0) * 0.45
		var v := int(clampf(s * env * 0.75, -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w

## 灯市氛围底噪：低频持续音 + 五声音阶拨弦（自生成，无版权问题）
func _make_ambient() -> AudioStreamWAV:
	var rate := 11025
	var dur := 16.0
	var n := int(dur * rate)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# 低频铺底
	for i in n:
		var t := float(i) / float(rate)
		var swell: float = 0.5 + 0.5 * sin(TAU * t / 16.0)
		buf[i] = (sin(TAU * 110.0 * t) * 0.5 + sin(TAU * 165.0 * t) * 0.3) * 0.05 * swell
	# 五声音阶拨弦（宫商角徵羽）
	var scale := [261.63, 293.66, 329.63, 392.00, 440.00, 523.25]
	var tpos := 0.6
	while tpos < dur - 2.0:
		var f: float = scale[rng.randi_range(0, scale.size() - 1)]
		var start := int(tpos * rate)
		var length := int(1.6 * rate)
		for k in length:
			var idx := start + k
			if idx >= n:
				break
			var tt := float(k) / float(rate)
			var env: float = exp(-tt * 4.5)
			buf[idx] += sin(TAU * f * tt) * env * 0.055
		tpos += rng.randf_range(1.1, 2.4)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := int(clampf(buf[i], -1.0, 1.0) * 32767.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	w.data = data
	return w
