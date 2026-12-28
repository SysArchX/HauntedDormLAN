extends Node

var _players: Array[AudioStreamPlayer] = []
var _cache: Dictionary = {}
var _music: AudioStreamPlayer
var _heartbeat: AudioStreamPlayer
var _danger = false

func _ready():
	_music = AudioStreamPlayer.new()
	_music.volume_db = -12
	add_child(_music)
	_heartbeat = AudioStreamPlayer.new()
	_heartbeat.volume_db = -6
	add_child(_heartbeat)
	_generate_music()
	_generate_heartbeat()

func _generate_music():
	# Harmonic minor music box + sub-bass drone loop (~4s)
	var sr = 22050
	var dur = 4.0
	var n = int(sr * dur)
	var data = PackedByteArray()
	data.resize(n * 2)
	var notes = [220.0, 261.63, 329.63, 392.0, 440.0, 329.63, 261.63, 196.0]
	var note_dur = dur / 8.0
	for i in range(n):
		var t = float(i) / sr
		var ni = int(t / note_dur) % notes.size()
		var nt = t - ni * note_dur
		var env = exp(-nt * 3.0)
		var f = notes[ni]
		var s = sin(TAU * f * t) * env * 0.18
		# sub drone
		s += sin(TAU * 55.0 * t) * 0.12
		s += sin(TAU * 110.0 * t) * 0.06
		var v = int(clamp(s, -1.0, 1.0) * 32767.0)
		data[i*2] = v & 0xFF
		data[i*2+1] = (v >> 8) & 0xFF
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	wav.data = data
	_music.stream = wav
	_music.play()

func _generate_heartbeat():
	var sr = 22050
	var dur = 1.0
	var n = int(sr * dur)
	var data = PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t = float(i) / sr
		var pulse = 0.0
		if t < 0.12:
			pulse = sin(TAU * 60.0 * t) * exp(-t * 12.0)
		elif t < 0.28 and t >= 0.16:
			var t2 = t - 0.16
			pulse = sin(TAU * 60.0 * t2) * exp(-t2 * 12.0) * 0.7
		var s = pulse * 0.6
		var v = int(clamp(s, -1.0, 1.0) * 32767.0)
		data[i*2] = v & 0xFF
		data[i*2+1] = (v >> 8) & 0xFF
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = n
	wav.data = data
	_heartbeat.stream = wav

func set_danger(on: bool):
	if on == _danger: return
	_danger = on
	if on:
		_heartbeat.play()
		_music.volume_db = -18
	else:
		_heartbeat.stop()
		_music.volume_db = -12

func play_sfx(kind: String):
	var wav = _get_sfx(kind)
	if wav == null: return
	var p = AudioStreamPlayer.new()
	p.stream = wav
	p.volume_db = -8
	add_child(p)
	p.play()
	p.finished.connect(func(): p.queue_free())

func _get_sfx(kind: String) -> AudioStreamWAV:
	if _cache.has(kind): return _cache[kind]
	var sr = 22050
	var data: PackedByteArray
	var dur = 0.2
	match kind:
		"coin":
			dur = 0.15
			data = _tone(sr, dur, 880.0, 1320.0, 0.4)
		"energy":
			dur = 0.12
			data = _tone(sr, dur, 440.0, 880.0, 0.3)
		"shot":
			dur = 0.08
			data = _noise(sr, dur, 0.3)
		"hit":
			dur = 0.15
			data = _tone(sr, dur, 120.0, 60.0, 0.5)
		"door":
			dur = 0.2
			data = _noise(sr, dur, 0.5)
		"roulette":
			dur = 0.1
			data = _tone(sr, dur, 660.0, 990.0, 0.3)
		"levelup":
			dur = 0.4
			data = _fanfare(sr, dur)
		"repair":
			dur = 0.15
			data = _tone(sr, dur, 330.0, 440.0, 0.3)
		"build":
			dur = 0.1
			data = _tone(sr, dur, 523.0, 659.0, 0.25)
		_:
			return null
	var wav = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sr
	wav.stereo = false
	wav.data = data
	_cache[kind] = wav
	return wav

func _tone(sr, dur, f0, f1, amp) -> PackedByteArray:
	var n = int(sr * dur)
	var data = PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var t = float(i) / sr
		var frac = t / dur
		var f = lerpf(f0, f1, frac)
		var env = exp(-frac * 4.0)
		var s = sin(TAU * f * t) * env * amp
		var v = int(clamp(s, -1.0, 1.0) * 32767.0)
		data[i*2] = v & 0xFF
		data[i*2+1] = (v >> 8) & 0xFF
	return data

func _noise(sr, dur, amp) -> PackedByteArray:
	var n = int(sr * dur)
	var data = PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		var frac = float(i) / n
		var env = exp(-frac * 6.0)
		var s = (randf() * 2.0 - 1.0) * env * amp
		var v = int(clamp(s, -1.0, 1.0) * 32767.0)
		data[i*2] = v & 0xFF
		data[i*2+1] = (v >> 8) & 0xFF
	return data

func _fanfare(sr, dur) -> PackedByteArray:
	var n = int(sr * dur)
	var data = PackedByteArray()
	data.resize(n * 2)
	var notes = [523.25, 659.25, 783.99, 1046.5]
	for i in range(n):
		var t = float(i) / sr
		var ni = int(t / (dur/4.0))
		if ni >= notes.size(): ni = notes.size()-1
		var nt = t - ni*(dur/4.0)
		var env = exp(-nt * 2.5)
		var f = notes[ni]
		var s = sin(TAU * f * t) * env * 0.35
		var v = int(clamp(s, -1.0, 1.0) * 32767.0)
		data[i*2] = v & 0xFF
		data[i*2+1] = (v >> 8) & 0xFF
	return data

func vibrate(ms: int = 50):
	if OS.has_feature("android") or OS.has_feature("ios"):
		Input.vibrate_handheld(ms)
