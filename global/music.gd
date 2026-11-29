extends Node

# Background music with crossfades. Gameplay asks for a mood, not a file:
#   Music.play("explore") / Music.play("boss") / Music.stop()
# Two players alternate so a new track fades in while the old one fades out.
# Runs while the tree is paused so music continues under menus.

const TRACKS: Dictionary = {
	"explore": "res://sound/flutemusic.mp3",
	"boss": "res://sound/epic music bg.mp3",
}
const BUS: String = "Music"
const SILENT_DB: float = -40.0

var current: String = ""
var _players: Array[AudioStreamPlayer] = []
var _active: int = 0
var _streams: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = BUS
		p.volume_db = SILENT_DB
		add_child(p)
		_players.append(p)


func play(mood: String, fade: float = 1.2) -> void:
	if mood == current or not TRACKS.has(mood):
		return
	current = mood
	var old := _players[_active]
	_active = 1 - _active
	var new := _players[_active]
	new.stream = _stream(mood)
	new.volume_db = SILENT_DB
	new.play()
	_fade(new, 0.0, fade)
	_fade(old, SILENT_DB, fade, true)


func stop(fade: float = 1.0) -> void:
	current = ""
	for p in _players:
		_fade(p, SILENT_DB, fade, true)


func _stream(mood: String) -> AudioStream:
	if not _streams.has(mood):
		var s := (load(TRACKS[mood]) as AudioStream).duplicate()
		if s is AudioStreamMP3:
			s.loop = true
		_streams[mood] = s
	return _streams[mood]


func _fade(p: AudioStreamPlayer, to_db: float, seconds: float, stop_after: bool = false) -> void:
	if not p.playing:
		return
	var t := create_tween()
	t.tween_property(p, "volume_db", to_db, seconds)
	if stop_after:
		t.finished.connect(func() -> void:
			if p.volume_db <= SILENT_DB + 0.1:
				p.stop())
