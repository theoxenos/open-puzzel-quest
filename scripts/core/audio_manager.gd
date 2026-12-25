extends Node
## Autoload "Audio": music cross-fades, pooled sound effects and persistent volume settings.

const MUSIC_DIR := "res://assets/audio/music/"
const SFX_DIR := "res://assets/audio/sfx/"
const SETTINGS_PATH := "user://oathfall_settings.cfg"

const SFX_FILES := {
	"click": "click.wav", "hover": "hover.wav", "drop": "drop.wav",
	"match_player": "match_player.wav", "match_enemy": "match_enemy.wav",
	"hit": "hit.wav", "block": "block.wav", "heal": "heal.wav",
	"spell": "spell.wav", "potion": "potion.wav", "turn": "turn.wav",
	"levelup": "levelup.wav", "coin": "coin.wav", "error": "error.wav",
	"victory": "victory.ogg", "defeat": "defeat.ogg",
}

const TRACKS := {
	"title": "title.ogg", "map": "map.ogg", "battle": "battle.ogg", "boss": "boss.ogg",
}

var muted := false
var music_volume := 0.72
var sfx_volume := 0.8
var _music_players: Array[AudioStreamPlayer] = []
var _music_active := 0
var _current_track := ""
var _music_tween: Tween
var _sfx_cache := {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_next := 0
var _last_hover_ms := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus("Music")
	_ensure_bus("SFX")
	_load_settings()
	_apply_volumes()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -60.0
		add_child(p)
		_music_players.append(p)
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_players.append(p)


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		muted = bool(cfg.get_value("audio", "muted", false))
		music_volume = float(cfg.get_value("audio", "music", music_volume))
		sfx_volume = float(cfg.get_value("audio", "sfx", sfx_volume))


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.save(SETTINGS_PATH)


func _apply_volumes() -> void:
	var mi := AudioServer.get_bus_index("Music")
	var si := AudioServer.get_bus_index("SFX")
	if mi != -1:
		AudioServer.set_bus_mute(mi, muted)
		AudioServer.set_bus_volume_db(mi, linear_to_db(clampf(music_volume, 0.001, 1.0)))
	if si != -1:
		AudioServer.set_bus_mute(si, muted)
		AudioServer.set_bus_volume_db(si, linear_to_db(clampf(sfx_volume, 0.001, 1.0)))
	if muted and _current_track != "":
		# Keep music state; bus mute silences it.
		pass


func set_muted(value: bool) -> void:
	muted = value
	_apply_volumes()
	_save_settings()


func toggle_mute() -> bool:
	set_muted(not muted)
	return muted


func play_music(track: String, fade: float = 1.2) -> void:
	if track == _current_track:
		return
	_current_track = track
	if _music_tween and _music_tween.is_valid():
		_music_tween.kill()
	var old_player := _music_players[_music_active]
	_music_active = 1 - _music_active
	var new_player := _music_players[_music_active]
	var path: String = MUSIC_DIR + String(TRACKS.get(track, ""))
	if not ResourceLoader.exists(path):
		new_player.stop()
		_music_tween = create_tween()
		_music_tween.tween_property(old_player, "volume_db", -60.0, fade)
		return
	var stream = load(path)
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	new_player.stream = stream
	new_player.volume_db = -40.0
	new_player.play()
	_music_tween = create_tween().set_parallel(true)
	_music_tween.tween_property(new_player, "volume_db", -5.0, fade)
	_music_tween.tween_property(old_player, "volume_db", -60.0, fade)
	_music_tween.chain().tween_callback(old_player.stop)


func stop_music(fade: float = 0.6) -> void:
	_current_track = ""
	if _music_tween and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween().set_parallel(true)
	for p in _music_players:
		_music_tween.tween_property(p, "volume_db", -60.0, fade)
	_music_tween.chain().tween_callback(func():
		for p in _music_players:
			p.stop()
	)


func sfx(name: String, volume_db: float = 0.0, pitch_jitter: float = 0.04) -> void:
	if muted:
		return
	var stream = _sfx_cache.get(name)
	if stream == null:
		var fname: String = SFX_FILES.get(name, "")
		var path: String = SFX_DIR + fname
		if fname == "" or not ResourceLoader.exists(path):
			_sfx_cache[name] = "missing"
			return
		stream = load(path)
		_sfx_cache[name] = stream
	if stream == null or stream is String:
		return
	var p := _sfx_players[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx_players.size()
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.play()


func click() -> void:
	sfx("click", -6.0)


func hover() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_hover_ms < 45:
		return
	_last_hover_ms = now
	sfx("hover", -18.0, 0.02)
