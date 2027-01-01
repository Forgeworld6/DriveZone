extends Node

var _engine_player: AudioStreamPlayer
var _engine_playback: AudioStreamGeneratorPlayback
var _sfx_player: AudioStreamPlayer
var _sfx_playback: AudioStreamGeneratorPlayback

var _phase := 0.0
var _sample_rate := 22050.0
var _rpm_ratio := 0.15
var _enabled := true
var _volume := 0.7

var _chime_timer := 0.0
var _chime_phase := 0.0
var _chime_freq := 660.0

func _ready() -> void:
	_engine_player = AudioStreamPlayer.new()
	var eng_gen := AudioStreamGenerator.new()
	eng_gen.mix_rate = _sample_rate
	eng_gen.buffer_length = 0.08
	_engine_player.stream = eng_gen
	_engine_player.volume_db = -14.0
	add_child(_engine_player)
	_engine_player.play()
	_engine_playback = _engine_player.get_stream_playback()

	_sfx_player = AudioStreamPlayer.new()
	var sfx_gen := AudioStreamGenerator.new()
	sfx_gen.mix_rate = _sample_rate
	sfx_gen.buffer_length = 0.1
	_sfx_player.stream = sfx_gen
	_sfx_player.volume_db = -8.0
	add_child(_sfx_player)
	_sfx_player.play()
	_sfx_playback = _sfx_player.get_stream_playback()

func set_audio_settings(enabled: bool, volume: float) -> void:
	_enabled = enabled
	_volume = clampf(volume, 0.0, 1.0)
	var db := linear_to_db(maxf(_volume, 0.001)) if (_enabled and _volume > 0.01) else -80.0
	if _engine_player:
		_engine_player.volume_db = db - 12.0
	if _sfx_player:
		_sfx_player.volume_db = db - 6.0

func set_rpm_ratio(rpm: float) -> void:
	_rpm_ratio = lerpf(_rpm_ratio, clampf(rpm, 0.1, 1.0), 0.25)

func play_checkpoint_chime() -> void:
	_chime_timer = 0.24
	_chime_freq = 784.0

func _process(delta: float) -> void:
	if not _enabled or _volume <= 0.01:
		return

	if _engine_playback:
		var frames := _engine_playback.get_frames_available()
		var base_freq := 46.0 + _rpm_ratio * 108.0
		var inc := base_freq / _sample_rate
		for i in range(frames):
			_phase = fmod(_phase + inc, 1.0)
			var s := (sin(_phase * TAU) * 0.55 + sin(_phase * TAU * 2.0) * 0.30 + sin(_phase * TAU * 3.0) * 0.15) * 0.22
			_engine_playback.push_frame(Vector2(s, s))

	if _sfx_playback and _chime_timer > 0.0:
		_chime_timer = maxf(0.0, _chime_timer - delta)
		var frames_sfx := _sfx_playback.get_frames_available()
		var inc_sfx := _chime_freq / _sample_rate
		for i in range(frames_sfx):
			_chime_phase = fmod(_chime_phase + inc_sfx, 1.0)
			var env := clampf(_chime_timer / 0.24, 0.0, 1.0)
			var val := sin(_chime_phase * TAU) * 0.35 * env
			_sfx_playback.push_frame(Vector2(val, val))
