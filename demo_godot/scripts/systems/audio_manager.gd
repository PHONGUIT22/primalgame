extends Node

# ==============================================================================
# PRIMAL PS1 — FAR CRY PRIMAL POOLED AUDIO MANAGER (AUTOLOAD SINGLETON)
# Zero-allocation 60 FPS spatial & ambient audio engine:
#   - 5 Audio Buses (Master+Limiter, Music, Ambience+UnderwaterLPF, SFX_2D, SFX_3D+UnderwaterLPF)
#   - 20 Pooled AudioStreamPlayer3D channels + 8 Pooled 2D SFX channels
#   - Smooth Crossfading Music State Machine (explore / combat / boss + stinger)
#   - Layered Dynamic Ambience (Day/Night valley, Glacier blizzard, Underwater,
#     Nearest 3D Campfire crackle, Lit Torch crackle, Low-HP Heartbeat)
#   - Missing-File Safe: auto-resolves .wav / .ogg / .mp3 and caches misses so
#     missing files NEVER error or waste disk I/O!
# ==============================================================================

const AUDIO_ROOT := "res://assets/audio/"
const EXTS := [".wav", ".ogg", ".mp3"]

const POOL_3D_SIZE := 20
const POOL_2D_SIZE := 8
const SILENT_DB := -52.0

var stream_cache: Dictionary = {}        # id_path -> AudioStream or null
var cooldown_map: Dictionary = {}        # id_path -> next_allowed_time_sec

var pool_3d: Array[AudioStreamPlayer3D] = []
var pool_3d_idx: int = 0
var pool_2d: Array[AudioStreamPlayer] = []
var pool_2d_idx: int = 0

# Music crossfade pair + stinger
var music_players: Array[AudioStreamPlayer] = []
var music_active_idx: int = 0
var music_state: String = ""
var music_stinger_player: AudioStreamPlayer = null

# Dynamic layered ambience & status loops
var amb_day: AudioStreamPlayer = null
var amb_night: AudioStreamPlayer = null
var amb_glacier: AudioStreamPlayer = null
var amb_underwater: AudioStreamPlayer = null
var amb_torch: AudioStreamPlayer = null
var amb_heartbeat: AudioStreamPlayer = null
var amb_campfire_3d: AudioStreamPlayer3D = null

var is_underwater_fx: bool = false
var bus_amb_idx: int = -1
var bus_sfx3d_idx: int = -1
var bus_master_idx: int = 0
var bus_music_idx: int = -1
var bus_sfx2d_idx: int = -1
var rng := RandomNumberGenerator.new()

const SETTINGS_PATH := "user://primal_settings.cfg"
var vol_master: float = 1.0
var vol_music: float = 0.85
var vol_ambience: float = 0.85
var vol_sfx: float = 0.90


func _ready() -> void:
	rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	bus_master_idx = AudioServer.get_bus_index("Master")
	bus_music_idx = AudioServer.get_bus_index("Music")
	bus_amb_idx = AudioServer.get_bus_index("Ambience")
	bus_sfx2d_idx = AudioServer.get_bus_index("SFX_2D")
	bus_sfx3d_idx = AudioServer.get_bus_index("SFX_3D")
	load_settings()

	# 1. Fixed 3D SFX Pool (PC: 20 channels; Web: 8 channels for lighter WASM audio mixing!)
	var p3_count: int = 8 if OS.has_feature("web") else POOL_3D_SIZE
	for i in range(p3_count):
		var p3 := AudioStreamPlayer3D.new()
		p3.name = "SFX3D_%d" % i
		p3.bus = &"SFX_3D" if bus_sfx3d_idx >= 0 else &"Master"
		p3.unit_size = 6.5
		p3.max_distance = 58.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		pool_3d.append(p3)

	# 2. Fixed 2D SFX Pool (8 UI/HUD/player feedback channels)
	var sfx2d_bus: StringName = &"SFX_2D" if AudioServer.get_bus_index("SFX_2D") >= 0 else &"Master"
	for i in range(POOL_2D_SIZE):
		var p2 := AudioStreamPlayer.new()
		p2.name = "SFX2D_%d" % i
		p2.bus = sfx2d_bus
		add_child(p2)
		pool_2d.append(p2)

	# 3. Music Crossfade Pair + Victory Stinger
	var mus_bus: StringName = &"Music" if AudioServer.get_bus_index("Music") >= 0 else &"Master"
	for i in range(2):
		var mp := AudioStreamPlayer.new()
		mp.name = "Music_%d" % i
		mp.bus = mus_bus
		mp.volume_db = SILENT_DB
		add_child(mp)
		music_players.append(mp)
	music_stinger_player = AudioStreamPlayer.new()
	music_stinger_player.name = "MusicStinger"
	music_stinger_player.bus = mus_bus
	music_stinger_player.volume_db = -2.0
	add_child(music_stinger_player)

	# 4. Layered Ambience & Status Loops
	var amb_bus: StringName = &"Ambience" if bus_amb_idx >= 0 else &"Master"
	amb_day = _make_loop_2d("AmbDay", amb_bus, "ambience/amb_valley_day")
	amb_night = _make_loop_2d("AmbNight", amb_bus, "ambience/amb_valley_night")
	amb_glacier = _make_loop_2d("AmbGlacier", amb_bus, "ambience/amb_glacier_wind")
	amb_underwater = _make_loop_2d("AmbUnderwater", sfx2d_bus, "ambience/amb_underwater")
	amb_torch = _make_loop_2d("AmbTorch", sfx2d_bus, "ambience/amb_torch_loop")
	amb_heartbeat = _make_loop_2d("AmbHeartbeat", sfx2d_bus, "player/heartbeat_low_hp")

	amb_campfire_3d = AudioStreamPlayer3D.new()
	amb_campfire_3d.name = "AmbCampfire3D"
	amb_campfire_3d.bus = &"SFX_3D" if bus_sfx3d_idx >= 0 else &"Master"
	amb_campfire_3d.unit_size = 5.0
	amb_campfire_3d.max_distance = 28.0
	amb_campfire_3d.volume_db = SILENT_DB
	add_child(amb_campfire_3d)
	var cf_stream := _get_stream("ambience/amb_campfire_loop", true)
	if cf_stream != null:
		amb_campfire_3d.stream = cf_stream


func _apply_bus_linear(bus_idx: int, linear_val: float) -> void:
	if bus_idx < 0:
		return
	var v: float = clampf(linear_val, 0.0, 1.0)
	AudioServer.set_bus_mute(bus_idx, v <= 0.005)
	if v > 0.005:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(v))


func set_bus_volume_linear(key: String, linear_val: float) -> void:
	var v: float = clampf(linear_val, 0.0, 1.0)
	match key:
		"master":
			vol_master = v
			_apply_bus_linear(bus_master_idx, v)
		"music":
			vol_music = v
			_apply_bus_linear(bus_music_idx, v)
		"ambience":
			vol_ambience = v
			_apply_bus_linear(bus_amb_idx, v)
		"sfx":
			vol_sfx = v
			_apply_bus_linear(bus_sfx2d_idx, v)
			_apply_bus_linear(bus_sfx3d_idx, v)


func get_bus_volume_linear(key: String) -> float:
	match key:
		"master":
			return vol_master
		"music":
			return vol_music
		"ambience":
			return vol_ambience
		"sfx":
			return vol_sfx
	return 1.0


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", vol_master)
	cfg.set_value("audio", "music", vol_music)
	cfg.set_value("audio", "ambience", vol_ambience)
	cfg.set_value("audio", "sfx", vol_sfx)
	cfg.save(SETTINGS_PATH)


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		vol_master = clampf(float(cfg.get_value("audio", "master", 1.0)), 0.0, 1.0)
		vol_music = clampf(float(cfg.get_value("audio", "music", 0.85)), 0.0, 1.0)
		vol_ambience = clampf(float(cfg.get_value("audio", "ambience", 0.85)), 0.0, 1.0)
		vol_sfx = clampf(float(cfg.get_value("audio", "sfx", 0.90)), 0.0, 1.0)
	_apply_bus_linear(bus_master_idx, vol_master)
	_apply_bus_linear(bus_music_idx, vol_music)
	_apply_bus_linear(bus_amb_idx, vol_ambience)
	_apply_bus_linear(bus_sfx2d_idx, vol_sfx)
	_apply_bus_linear(bus_sfx3d_idx, vol_sfx)


func _make_loop_2d(node_name: String, bus_name: StringName, rel_id: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.name = node_name
	p.bus = bus_name
	p.volume_db = SILENT_DB
	add_child(p)
	var st := _get_stream(rel_id, true)
	if st != null:
		p.stream = st
	return p


func _enable_loop(st: AudioStream) -> void:
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	elif st is AudioStreamMP3:
		(st as AudioStreamMP3).loop = true
	elif st is AudioStreamWAV:
		(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD


func _get_stream(rel_id: String, force_loop: bool = false) -> AudioStream:
	var cache_key: String = rel_id + ("|L" if force_loop else "")
	if stream_cache.has(cache_key):
		return stream_cache[cache_key] as AudioStream

	var found: AudioStream = null
	for ext in EXTS:
		var path: String = AUDIO_ROOT + rel_id + ext
		if ResourceLoader.exists(path):
			var loaded := ResourceLoader.load(path)
			if loaded is AudioStream:
				found = loaded as AudioStream
				if force_loop:
					_enable_loop(found)
				break
	stream_cache[cache_key] = found
	return found


func has_audio_file(rel_id: String) -> bool:
	return _get_stream(rel_id, false) != null


func prewarm_combat_audio() -> void:
	# Preload core combat SFX & music streams during WebGL loading screen to prevent mid-combat decode hitches!
	var sfx_ids: Array[String] = [
		"combat/hit_flesh",
		"combat/hit_headshot",
		"combat/swing_knife",
		"combat/swing_spear",
		"combat/throw_whoosh",
		"combat/takedown_stab",
		"combat/armor_shatter",
		"combat/armor_block",
		"player/player_hurt",
		"enemies/udam_hurt",
		"enemies/udam_alert_call",
		"enemies/udam_attack_shout",
		"enemies/udam_club_smash",
		"enemies/boss_enrage_roar",
		"ui/ui_eat_meat",
		"ui/ui_campfire_light",
	]
	for sid in sfx_ids:
		_get_stream(sid, false)
	for mid in ["music/mus_combat", "music/mus_boss_ull", "music/mus_outpost_captured"]:
		_get_stream(mid, mid != "music/mus_outpost_captured")


func _check_cooldown(rel_id: String, min_cd: float) -> bool:
	if min_cd <= 0.0:
		return true
	var now: float = float(Time.get_ticks_msec()) * 0.001
	var allow_at: float = float(cooldown_map.get(rel_id, 0.0))
	if now < allow_at:
		return false
	cooldown_map[rel_id] = now + min_cd
	return true


func play_sfx_2d(rel_id: String, volume_db: float = 0.0, pitch_jitter: float = 0.08, cooldown: float = 0.05) -> bool:
	if not _check_cooldown(rel_id, cooldown):
		return false
	var st := _get_stream(rel_id, false)
	if st == null or pool_2d.is_empty():
		return false
	var p: AudioStreamPlayer = pool_2d[pool_2d_idx]
	pool_2d_idx = (pool_2d_idx + 1) % pool_2d.size()
	p.stop()
	p.stream = st
	p.volume_db = volume_db + rng.randf_range(-1.0, 0.8)
	p.pitch_scale = 1.0 + rng.randf_range(-pitch_jitter, pitch_jitter)
	p.play()
	return true


func play_sfx_3d(rel_id: String, world_pos: Vector3, volume_db: float = 0.0, pitch_jitter: float = 0.10, max_dist: float = 55.0, cooldown: float = 0.07) -> bool:
	if not _check_cooldown(rel_id, cooldown):
		return false
	var st := _get_stream(rel_id, false)
	if st == null or pool_3d.is_empty():
		return false
	var p: AudioStreamPlayer3D = pool_3d[pool_3d_idx]
	pool_3d_idx = (pool_3d_idx + 1) % pool_3d.size()
	p.stop()
	p.stream = st
	p.global_position = world_pos
	p.max_distance = max_dist
	p.unit_size = clampf(max_dist * 0.12, 4.0, 12.0)
	p.volume_db = volume_db + rng.randf_range(-1.2, 1.0)
	p.pitch_scale = 1.0 + rng.randf_range(-pitch_jitter, pitch_jitter)
	p.play()
	return true


func play_music_stinger(rel_id: String, volume_db: float = -1.5) -> bool:
	if music_stinger_player == null:
		return false
	var st := _get_stream(rel_id, false)
	if st == null:
		return false
	music_stinger_player.stop()
	music_stinger_player.stream = st
	music_stinger_player.volume_db = volume_db
	music_stinger_player.play()
	return true


func set_music_state(new_state: String) -> void:
	if new_state == music_state:
		return
	music_state = new_state
	if new_state == "silent":
		music_active_idx = -1
		return
	var rel_id := "music/mus_explore"
	match new_state:
		"combat":
			rel_id = "music/mus_combat"
		"boss":
			rel_id = "music/mus_boss_ull"
		_:
			rel_id = "music/mus_explore"

	var st := _get_stream(rel_id, true)
	var next_idx: int = 0 if music_active_idx < 0 else (1 - music_active_idx)
	music_active_idx = next_idx
	var p: AudioStreamPlayer = music_players[next_idx]
	if st != null:
		if p.stream != st:
			p.stream = st
		if not p.playing:
			p.volume_db = SILENT_DB
			p.play()
	else:
		p.stop()


func set_underwater(active: bool) -> void:
	if is_underwater_fx == active:
		return
	is_underwater_fx = active
	if bus_amb_idx >= 0 and AudioServer.get_bus_effect_count(bus_amb_idx) > 0:
		AudioServer.set_bus_effect_enabled(bus_amb_idx, 0, active)
	if bus_sfx3d_idx >= 0 and AudioServer.get_bus_effect_count(bus_sfx3d_idx) > 0:
		AudioServer.set_bus_effect_enabled(bus_sfx3d_idx, 0, active)


func _fade_loop_player(p: AudioStreamPlayer, target_lin: float, base_db: float, delta: float, speed: float = 2.6) -> void:
	if p == null or p.stream == null:
		return
	var target_db: float = (base_db + linear_to_db(maxf(target_lin, 0.001))) if target_lin > 0.015 else SILENT_DB
	if target_lin > 0.015 and not p.playing:
		p.volume_db = SILENT_DB
		p.play()
	p.volume_db = lerpf(p.volume_db, target_db, clampf(delta * speed, 0.0, 1.0))
	if target_lin <= 0.015 and p.playing and p.volume_db <= SILENT_DB + 1.0:
		p.stop()


func _process(delta: float) -> void:
	# Keep Music crossfade alive on Title & Pause menus while SceneTree is paused
	# so the Options -> Music slider gives immediate live audio feedback!
	if not get_tree().paused:
		return
	for i in range(music_players.size()):
		var mp: AudioStreamPlayer = music_players[i]
		if mp.stream == null:
			continue
		var want_on: bool = (i == music_active_idx)
		var tgt_db: float = -4.0 if want_on else SILENT_DB
		if want_on and not mp.playing:
			mp.play()
		mp.volume_db = lerpf(mp.volume_db, tgt_db, clampf(delta * 2.2, 0.0, 1.0))
		if not want_on and mp.playing and mp.volume_db <= SILENT_DB + 1.2:
			mp.stop()


func update_environment_audio(delta: float, night_factor: float, in_glacier: bool,
		is_underwater: bool, torch_lit: bool, low_hp_intensity: float,
		nearest_fire_pos: Vector3, has_near_fire: bool) -> void:
	set_underwater(is_underwater)

	# 1. Crossfade active Music channel vs outgoing Music channel
	var music_fade_spd: float = 5.5 if music_active_idx < 0 else 1.4
	for i in range(music_players.size()):
		var mp: AudioStreamPlayer = music_players[i]
		if mp.stream == null:
			continue
		var want_on: bool = (music_active_idx >= 0) and (i == music_active_idx) and (not is_underwater)
		var tgt_db: float = -4.0 if want_on else SILENT_DB
		if want_on and not mp.playing:
			mp.play()
		mp.volume_db = lerpf(mp.volume_db, tgt_db, clampf(delta * music_fade_spd, 0.0, 1.0))
		if not want_on and mp.playing and mp.volume_db <= SILENT_DB + 1.2:
			mp.stop()

	# 2. Biome + Day/Night + Underwater Ambience layers
	var surface_w: float = 0.0 if is_underwater else 1.0
	var glac_w: float = (1.0 if in_glacier else 0.0) * surface_w
	var valley_w: float = (1.0 - glac_w * 0.75) * surface_w
	_fade_loop_player(amb_day, valley_w * (1.0 - night_factor), -6.0, delta, 1.8)
	_fade_loop_player(amb_night, valley_w * night_factor, -5.0, delta, 1.8)
	_fade_loop_player(amb_glacier, glac_w, -4.5, delta, 2.0)
	_fade_loop_player(amb_underwater, 1.0 if is_underwater else 0.0, -4.0, delta, 6.0)
	_fade_loop_player(amb_torch, (1.0 if (torch_lit and not is_underwater) else 0.0), -8.0, delta, 5.0)
	_fade_loop_player(amb_heartbeat, low_hp_intensity, -3.0, delta, 3.5)

	# 3. Nearest 3D Campfire crackle loop
	if amb_campfire_3d != null and amb_campfire_3d.stream != null:
		if has_near_fire and not is_underwater:
			amb_campfire_3d.global_position = nearest_fire_pos
			if not amb_campfire_3d.playing:
				amb_campfire_3d.volume_db = SILENT_DB
				amb_campfire_3d.play()
			amb_campfire_3d.volume_db = lerpf(amb_campfire_3d.volume_db, -2.0, clampf(delta * 3.0, 0.0, 1.0))
		else:
			amb_campfire_3d.volume_db = lerpf(amb_campfire_3d.volume_db, SILENT_DB, clampf(delta * 3.5, 0.0, 1.0))
			if amb_campfire_3d.playing and amb_campfire_3d.volume_db <= SILENT_DB + 1.0:
				amb_campfire_3d.stop()
