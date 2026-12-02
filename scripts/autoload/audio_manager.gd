extends Node
## AudioManager Autoload — 轻量化策略音效播放器（金币、点击、完工、号角、战斗碰撞、危机警钟）

var _players: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _idx: int = 0


func _ready() -> void:
	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.volume_db = -5.0
		add_child(p)
		_players.append(p)
	for k in ["click", "coin", "build", "horn", "hit", "crisis"]:
		var path := "res://assets/audio/sfx_%s.wav" % k
		if ResourceLoader.exists(path):
			_streams[k] = load(path)


func play(sfx_name: String, pitch_jitter: float = 0.06) -> void:
	var st: AudioStream = _streams.get(sfx_name, null)
	if st == null or _players.is_empty():
		return
	var p: AudioStreamPlayer = _players[_idx]
	_idx = (_idx + 1) % _players.size()
	p.stream = st
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.play()
