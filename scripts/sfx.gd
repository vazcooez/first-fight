extends Node
## Small pool of 3D and UI sound players.

var _cache := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _next := 0
var _ui: Array[AudioStreamPlayer] = []
var _music := AudioStreamPlayer.new()
var _wind := AudioStreamPlayer.new()
var on := true


func _ready() -> void:
	on = DisplayServer.get_name() != "headless"
	if not on:
		return
	for i in 28:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 7
		p.max_distance = 60
		p.max_db = 3
		add_child(p)
		_pool.append(p)
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_ui.append(p)
	for d in [[_music, "music"], [_wind, "wind"]]:
		var s: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % d[1])
		s.loop = true
		d[0].stream = s
		add_child(d[0])
	_music.play()
	music_volume()


func music_volume() -> void:
	_music.volume_db = linear_to_db(maxf(Cfg.music, 0.0001)) - 10.0


func ambience(playing: bool) -> void:
	if on:
		_wind.volume_db = -20
		_wind.playing = playing


func _stream(n: String) -> AudioStream:
	if not _cache.has(n):
		_cache[n] = load("res://assets/audio/%s.wav" % n)
	return _cache[n]


func at(n: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	if not on:
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _stream(n)
	p.global_position = pos
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	p.play()


func any(n: String, pos: Vector3, db := 0.0) -> void:
	at("%s%d" % [n, randi() % 3 + 1], pos, db)


func ui(n: String, db := 0.0) -> void:
	if not on:
		return
	for p in _ui:
		if not p.playing:
			p.stream = _stream(n)
			p.volume_db = db
			p.play()
			return
