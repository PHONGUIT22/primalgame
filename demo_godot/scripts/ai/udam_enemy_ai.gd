extends CharacterBody3D

# ==============================================================================
# PRIMAL PS1 — TIER 2: HUMANOID UDAM ENEMY AI STATE MACHINE
# Supports Udam Raider (Spear / Knife) and Udam Tanker (Heavy Club + Super-Armor)
# States:
#   GUARD, PATROL, SUSPICIOUS, INVESTIGATE, ALERT_CALL,
#   CHASE, FLANK_CIRCLE, ATTACK, STAGGER, DEAD
# Features:
#   - True 3-zone anatomical colliders (HeadCollider / TorsoCollider / LegsCollider)
#   - Vision Cone + Physics LOS Raycast + Tall-Grass Stealth attenuation
#   - Global NoiseBus hearing (PEBBLE distraction, footsteps, combat, alarm horn)
#   - Context Steering 5-ray obstacle avoidance + water & separation checks
#   - Attack Token spacing (max 2 concurrent melee attackers; others flank/throw)
#   - Exact animation hit-frame sync (Club_Smash 0.72s telegraph, Spear_Throw, etc.)
#   - Polymorphic target (Player or Predator!) & Overhead Billboard ? / ! Indicator
# ==============================================================================

const EnemyProjectileScript := preload("res://scripts/ai/enemy_projectile.gd")

signal enemy_died(enemy: Node)
signal enemy_alerted(enemy: Node, target: Node3D)
signal state_changed(enemy: Node, old_state: int, new_state: int)

enum State {
	GUARD,
	PATROL,
	SUSPICIOUS,
	INVESTIGATE,
	ALERT_CALL,
	CHASE,
	FLANK_CIRCLE,
	ATTACK,
	STAGGER,
	DEAD,
}

enum WeaponKind { SPEAR, KNIFE, CLUB }

const GRAVITY := 18.0
const VISION_RANGE_DAY := 28.0
const VISION_RANGE_NIGHT := 20.0
const VISION_FOV_DOT := 0.42          # ~130 deg horizontal cone
const CLOSE_PROXIMITY_R := 3.4
const ALARM_RADIUS := 24.0
const LEASH_DISTANCE := 54.0
const AI_ACTIVE_DIST := 96.0
const AI_VIS_SLEEP_DIST := 124.0
const AI_VIS_WAKE_DIST := 116.0

# Configuration
var enemy_class: String = "warrior"   # "warrior" | "tanker"
var weapon_kind: int = WeaponKind.SPEAR
var display_name: String = "Udam Raider"
var visual_scale: float = 1.0
var max_hp: float = 85.0
var hp: float = 85.0

var home_pos: Vector3 = Vector3.ZERO
var home_yaw: float = 0.0
var patrol_points: Array[Vector3] = []
var patrol_idx: int = 0
var leash_radius: float = LEASH_DISTANCE
var is_takedown_locked: bool = false

# External References
var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null
var outpost: Node = null

# Rig & UI Nodes
var model_holder: Node3D = null
var anim_player: AnimationPlayer = null
var alert_label: Label3D = null
var cur_anim_name: String = ""

# FSM & Timers
var state: int = State.GUARD
var state_timer: float = 0.0
var guard_wait_timer: float = 2.0
var suspicion: float = 0.0             # 0..100
var target_node: Node3D = null
var last_known_pos: Vector3 = Vector3.ZERO
var investigate_pos: Vector3 = Vector3.ZERO
var time_since_seen: float = 99.0
var los_check_timer: float = 0.0
var can_see_target: bool = false

# Combat & Attack Runtime
var attack_kind: String = ""
var attack_timer: float = 0.0
var attack_hit_time: float = 0.35
var attack_duration: float = 0.90
var attack_did_hit: bool = false
var attack_cooldown: float = 0.0
var throw_cooldown: float = 1.2
var attack_counter: int = 0
var flank_dir: float = 1.0
var has_melee_token: bool = false
var alarm_emitted_in_call: bool = false

# Locomotion / Anti-Stuck
var stuck_check_timer: float = 0.0
var stuck_anchor_pos: Vector3 = Vector3.ZERO
var wall_slide_timer: float = 0.0
var wall_slide_sign: float = 1.0
var chase_stuck_timer: float = 0.0
var chase_stuck_anchor: Vector3 = Vector3.ZERO
var knockback_vel: Vector3 = Vector3.ZERO
var loot_dropped: bool = false
var lod_sleep_timer: float = 0.0
var is_lod_culled: bool = false


func configure(cfg: Dictionary) -> void:
	main = cfg.get("main", null)
	player = cfg.get("player", null)
	game_flow = cfg.get("game_flow", null)
	outpost = cfg.get("outpost", null)

	enemy_class = String(cfg.get("enemy_class", "warrior"))
	weapon_kind = int(cfg.get("weapon_kind", WeaponKind.SPEAR))
	visual_scale = float(cfg.get("visual_scale", 1.16 if enemy_class == "tanker" else 1.0))
	max_hp = float(cfg.get("max_hp", 185.0 if enemy_class == "tanker" else 85.0))
	hp = max_hp
	if cfg.has("display_name"):
		display_name = String(cfg["display_name"])
	else:
		if enemy_class == "tanker":
			display_name = "Udam Tanker"
		elif weapon_kind == WeaponKind.KNIFE:
			display_name = "Udam Raider (Dao)"
		else:
			display_name = "Udam Raider (Lao)"

	home_pos = cfg.get("home_pos", global_position)
	home_yaw = float(cfg.get("home_yaw", rotation.y))
	patrol_points.clear()
	var max_span: float = 0.0
	var raw_pts: Variant = cfg.get("patrol_points", [])
	if raw_pts is Array:
		for pt in raw_pts:
			if pt is Vector3:
				patrol_points.append(pt)
				max_span = maxf(max_span, home_pos.distance_to(pt))
	leash_radius = maxf(LEASH_DISTANCE, max_span + 40.0)

	flank_dir = 1.0 if randf() > 0.5 else -1.0
	los_check_timer = randf_range(0.0, 0.12)

	# Core metadata (compatible with caveman_player.gd HP bar, blood decals & group queries!)
	add_to_group("demo_mobs")
	add_to_group("demo_enemies")
	set_meta("enemy_class", enemy_class)
	set_meta("weapon_kind", weapon_kind)
	set_meta("display_name", display_name)
	set_meta("max_hp", max_hp)
	set_meta("hp", hp)
	set_meta("meat_yield", 0)
	set_meta("is_dead", false)
	set_meta("skinned", true)
	set_meta("base_y", home_pos.y)

	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.35

	_build_colliders()
	_build_model(String(cfg.get("model_path", "")), String(cfg.get("weapon_path", "")))
	_build_alert_indicator()

	global_position = home_pos
	rotation = Vector3(0.0, home_yaw, 0.0)
	stuck_anchor_pos = home_pos

	if game_flow != null:
		if game_flow.has_method("register_enemy"):
			game_flow.call("register_enemy", self)
		if game_flow.has_signal("noise_emitted") and not game_flow.noise_emitted.is_connected(_on_noise_emitted):
			game_flow.noise_emitted.connect(_on_noise_emitted)

	if not patrol_points.is_empty():
		_enter_state(State.PATROL)
	else:
		_enter_state(State.GUARD)


func _build_colliders() -> void:
	var s: float = visual_scale
	var is_t: bool = (enemy_class == "tanker")

	# 1. Legs capsule (sits flush at y = 0.0 for smooth CharacterBody3D terrain sliding!)
	var cs_legs := CollisionShape3D.new()
	cs_legs.name = "LegsCollider"
	var cap_l := CapsuleShape3D.new()
	cap_l.radius = (0.28 if is_t else 0.23) * s
	cap_l.height = 0.88 * s
	cs_legs.shape = cap_l
	cs_legs.position = Vector3(0.0, 0.44 * s, 0.0)
	add_child(cs_legs)

	# 2. Torso capsule
	var cs_torso := CollisionShape3D.new()
	cs_torso.name = "TorsoCollider"
	var cap_t := CapsuleShape3D.new()
	cap_t.radius = (0.34 if is_t else 0.26) * s
	cap_t.height = 0.92 * s
	cs_torso.shape = cap_t
	cs_torso.position = Vector3(0.0, 1.12 * s, 0.0)
	add_child(cs_torso)

	# 3. Head sphere (explicitly named HeadCollider for 2.0x Headshot & Tanker stagger!)
	var cs_head := CollisionShape3D.new()
	cs_head.name = "HeadCollider"
	var sph_h := SphereShape3D.new()
	sph_h.radius = (0.25 if is_t else 0.22) * s
	cs_head.shape = sph_h
	cs_head.position = Vector3(0.0, 1.68 * s, 0.0)
	add_child(cs_head)


func _build_model(model_path: String, weapon_path: String) -> void:
	model_holder = Node3D.new()
	model_holder.name = "EnemyModel"
	model_holder.scale = Vector3.ONE * visual_scale
	add_child(model_holder)

	if model_path == "" or not ResourceLoader.exists(model_path):
		return
	var ps := load(model_path) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	model_holder.add_child(inst)
	if main != null and main.has_method("_apply_ps1_materials_recursive"):
		main.call("_apply_ps1_materials_recursive", inst)

	# Attach weapon into Mixamo RightHand socket
	var skel := _find_first_type(inst, "Skeleton3D") as Skeleton3D
	if skel != null and weapon_path != "" and ResourceLoader.exists(weapon_path):
		var bname := "mixamorig:RightHand"
		if skel.find_bone(bname) == -1:
			bname = "mixamorig_RightHand"
		if skel.find_bone(bname) != -1:
			var ba := BoneAttachment3D.new()
			ba.name = "EnemyWeaponSocket"
			ba.bone_name = bname
			ba.override_pose = false
			skel.add_child(ba)
			var wps := load(weapon_path) as PackedScene
			if wps != null:
				var w_inst := wps.instantiate() as Node3D
				w_inst.position = Vector3(0.0, 0.05, 0.0)
				w_inst.rotation_degrees = Vector3.ZERO
				ba.add_child(w_inst)
				if main != null and main.has_method("_apply_ps1_materials_recursive"):
					main.call("_apply_ps1_materials_recursive", w_inst)

	anim_player = _find_first_type(inst, "AnimationPlayer") as AnimationPlayer
	if anim_player != null:
		for ln in ["Idle", "Walk", "Run", "Spear_Idle", "Spear_Walk", "Spear_Run", "Club_Idle", "Club_Walk", "Club_Run"]:
			if anim_player.has_animation(ln):
				anim_player.get_animation(ln).loop_mode = Animation.LOOP_LINEAR
		for on in ["Attack", "Knife_Slash", "Spear_Thrust", "Spear_Throw", "Club_Smash", "Club_Swing", "Hit_React", "Death"]:
			if anim_player.has_animation(on):
				anim_player.get_animation(on).loop_mode = Animation.LOOP_NONE


func _build_alert_indicator() -> void:
	alert_label = Label3D.new()
	alert_label.name = "AlertIndicator"
	if ResourceLoader.exists("res://assets/ui/fonts/primal_serif_bold.ttf"):
		alert_label.font = load("res://assets/ui/fonts/primal_serif_bold.ttf") as Font
	alert_label.position = Vector3(0.0, (2.42 if enemy_class == "tanker" else 2.24) * visual_scale + 0.18, 0.0)
	alert_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	alert_label.no_depth_test = true
	alert_label.fixed_size = false
	alert_label.pixel_size = 0.011
	alert_label.font_size = 54
	alert_label.outline_size = 12
	alert_label.outline_modulate = Color(0.04, 0.02, 0.01, 0.96)
	alert_label.text = ""
	alert_label.visible = false
	add_child(alert_label)


func _find_first_type(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for ch in node.get_children():
		var f := _find_first_type(ch, type_name)
		if f != null:
			return f
	return null


# ==============================================================================
# PUBLIC API (Used by GameFlow, OutpostController & caveman_player.gd)
# ==============================================================================

func get_threat_level() -> int:
	if state == State.DEAD:
		return 0
	if state in [State.ALERT_CALL, State.CHASE, State.FLANK_CIRCLE, State.ATTACK]:
		return 2
	if state in [State.SUSPICIOUS, State.INVESTIGATE, State.STAGGER]:
		return 1
	return 0


func is_actively_engaging() -> bool:
	return state in [State.CHASE, State.FLANK_CIRCLE, State.ATTACK]


func get_anim_player() -> AnimationPlayer:
	return anim_player


func _set_lod_culled(culled: bool) -> void:
	if is_lod_culled == culled:
		return
	is_lod_culled = culled
	visible = not culled
	if anim_player != null and is_instance_valid(anim_player):
		anim_player.active = not culled
	if culled and alert_label != null:
		alert_label.visible = false


func force_alert_on(target: Node3D) -> void:
	if state == State.DEAD or target == null or not is_instance_valid(target):
		return
	_set_lod_culled(false)
	target_node = target
	last_known_pos = target.global_position
	suspicion = 100.0
	time_since_seen = 0.0
	if state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]:
		_enter_state(State.CHASE)


func reset_to_home() -> void:
	if state == State.DEAD:
		return
	_release_token()
	hp = max_hp
	set_meta("hp", hp)
	var hp_bar := get_node_or_null("MobHPBar")
	if hp_bar is Node3D:
		(hp_bar as Node3D).visible = false
	target_node = null
	suspicion = 0.0
	time_since_seen = 99.0
	can_see_target = false
	knockback_vel = Vector3.ZERO
	velocity = Vector3.ZERO
	global_position = home_pos
	rotation = Vector3(0.0, home_yaw, 0.0)
	patrol_idx = 0
	_enter_state(State.PATROL if not patrol_points.is_empty() else State.GUARD)


func revive_at_home() -> void:
	_release_token()
	hp = max_hp
	set_meta("hp", hp)
	set_meta("is_dead", false)
	loot_dropped = false
	collision_layer = 1
	collision_mask = 1
	for ch in get_children():
		if ch is CollisionShape3D:
			(ch as CollisionShape3D).disabled = false
	var hp_bar := get_node_or_null("MobHPBar")
	if hp_bar is Node3D:
		(hp_bar as Node3D).visible = false
	if game_flow != null and game_flow.has_method("register_enemy"):
		game_flow.call("register_enemy", self)
	target_node = null
	suspicion = 0.0
	time_since_seen = 99.0
	can_see_target = false
	knockback_vel = Vector3.ZERO
	velocity = Vector3.ZERO
	global_position = home_pos
	rotation = Vector3(0.0, home_yaw, 0.0)
	patrol_idx = 0
	state = State.GUARD
	_enter_state(State.PATROL if not patrol_points.is_empty() else State.GUARD)


func revive_at_safe_spot(avoid_pos: Vector3, min_dist: float = 44.0) -> void:
	revive_at_home()
	var d: float = Vector2(global_position.x - avoid_pos.x, global_position.z - avoid_pos.z).length()
	if d < min_dist and main != null:
		var away := Vector2(global_position.x - avoid_pos.x, global_position.z - avoid_pos.z)
		if away.length_squared() < 0.01:
			var ra: float = randf_range(0.0, TAU)
			away = Vector2(cos(ra), sin(ra))
		else:
			away = away.normalized()
		var nx: float = clampf(avoid_pos.x + away.x * (min_dist + randf_range(3.0, 9.0)), -390.0, 390.0)
		var nz: float = clampf(avoid_pos.z + away.y * (min_dist + randf_range(3.0, 9.0)), -375.0, 375.0)
		if main.has_method("_find_clear_ground_point"):
			var cp: Vector3 = main.call("_find_clear_ground_point", Vector2(nx, nz), home_pos.y, 1.5)
			global_position = cp + Vector3(0.0, 0.08, 0.0)
		else:
			var gy: float = float(main.call("_mob_ground_height_at", nx, nz, home_pos.y))
			global_position = Vector3(nx, gy + 0.08, nz)


func relocate_patrol(new_home: Vector3, new_patrol: Array[Vector3]) -> void:
	if state == State.DEAD or target_node != null:
		return
	home_pos = new_home
	patrol_points = new_patrol
	patrol_idx = 0
	var max_span: float = 0.0
	for pt in patrol_points:
		max_span = maxf(max_span, home_pos.distance_to(pt))
	leash_radius = maxf(LEASH_DISTANCE, max_span + 40.0)
	global_position = new_home
	stuck_anchor_pos = new_home
	chase_stuck_anchor = new_home
	velocity = Vector3.ZERO
	suspicion = 0.0
	wall_slide_timer = 0.0
	_set_lod_culled(false)
	_enter_state(State.PATROL if not patrol_points.is_empty() else State.GUARD)


func enter_takedown_victim(attacker: Node3D) -> void:
	if state == State.DEAD:
		return
	_set_lod_culled(false)
	is_takedown_locked = true
	velocity = Vector3.ZERO
	if attacker != null and is_instance_valid(attacker):
		_face_direction(attacker.global_position - global_position, 20.0, 0.2)
	_play_anim("Hit_React", true, 0.06)


func take_hit(hit_info: Dictionary) -> Dictionary:
	if state == State.DEAD:
		return {"damage": 0.0, "died": false, "is_headshot": false, "super_armored": false, "stealth_strike": false}
	_set_lod_culled(false)
	is_takedown_locked = false

	var base_dmg: float = float(hit_info.get("damage", 0.0))
	var is_hs: bool = bool(hit_info.get("is_headshot", String(hit_info.get("hit_zone", "")) == "head"))
	var weapon_k: String = String(hit_info.get("weapon_kind", "generic"))
	var attacker: Node3D = hit_info.get("attacker", player)
	var push_dir: Vector3 = hit_info.get("push_dir", Vector3.ZERO)

	# Stealth bonus (1.35x) if Udam hasn't entered active combat yet!
	var stealth_strike: bool = (state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]) and (weapon_k != "pebble")
	var final_dmg: float = base_dmg * (1.35 if stealth_strike else 1.0)

	hp = maxf(0.0, hp - final_dmg)
	set_meta("hp", hp)

	var flat_push := Vector3(push_dir.x, 0.0, push_dir.z)
	if flat_push.length_squared() > 0.001:
		flat_push = flat_push.normalized()

	# 1. Lethal hit -> DEAD
	if hp <= 0.0:
		set_meta("is_dead", true)
		_enter_state(State.DEAD)
		return {
			"damage": final_dmg,
			"died": true,
			"is_headshot": is_hs,
			"super_armored": false,
			"stealth_strike": stealth_strike,
		}

	# 2. Alive -> Lock onto attacker immediately!
	if attacker != null and is_instance_valid(attacker):
		target_node = attacker
		last_known_pos = attacker.global_position
		time_since_seen = 0.0
		suspicion = 100.0
		if attacker == player and game_flow != null and game_flow.has_method("notify_combat_activity"):
			game_flow.call("notify_combat_activity", 6.0)

	# 3. Tanker Super-Armor: only Headshot or Thrown Spear breaks stagger!
	var can_stagger: bool = true
	var super_armored: bool = false
	if enemy_class == "tanker":
		if is_hs or weapon_k == "thrown_spear":
			can_stagger = true
		else:
			can_stagger = false
			super_armored = true

	if can_stagger:
		knockback_vel = flat_push * (5.2 if weapon_k == "thrown_spear" else 3.4)
		_enter_state(State.STAGGER)
	else:
		# Tanker absorbs blow with slight knockback, keeps swinging or switches to CHASE if was idle!
		knockback_vel = flat_push * 1.4
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]:
			_enter_state(State.ALERT_CALL)

	return {
		"damage": final_dmg,
		"died": false,
		"is_headshot": is_hs,
		"super_armored": super_armored,
		"stealth_strike": stealth_strike,
	}


# ==============================================================================
# ANIMATION HELPERS
# ==============================================================================

func _idle_anim() -> String:
	if enemy_class == "tanker":
		return "Club_Idle"
	if weapon_kind == WeaponKind.SPEAR:
		return "Spear_Idle"
	return "Idle"


func _walk_anim() -> String:
	if enemy_class == "tanker":
		return "Club_Walk"
	if weapon_kind == WeaponKind.SPEAR:
		return "Spear_Walk"
	return "Walk"


func _run_anim() -> String:
	if enemy_class == "tanker":
		return "Club_Run"
	if weapon_kind == WeaponKind.SPEAR:
		return "Spear_Run"
	return "Run"


func _walk_speed() -> float:
	return 1.85 if enemy_class == "tanker" else 2.35


func _run_speed() -> float:
	if enemy_class == "tanker":
		return 4.15
	return 5.80 if weapon_kind == WeaponKind.KNIFE else 5.45


func _play_anim(anim_name: String, force: bool = false, blend: float = 0.14) -> void:
	if anim_player == null or not is_instance_valid(anim_player):
		return
	var target: String = anim_name
	if not anim_player.has_animation(target):
		if anim_player.has_animation("Idle"):
			target = "Idle"
		else:
			return
	if not force and cur_anim_name == target and anim_player.is_playing():
		return
	cur_anim_name = target
	anim_player.play(target, blend)


# ==============================================================================
# STATE TRANSITIONS
# ==============================================================================

func _enter_state(new_state: int) -> void:
	var prev: int = state
	if prev == State.DEAD:
		return
	state = new_state
	state_timer = 0.0

	if new_state != State.ATTACK and new_state != State.CHASE:
		_release_token()

	match new_state:
		State.GUARD:
			guard_wait_timer = randf_range(2.2, 4.2)
			_play_anim(_idle_anim(), false, 0.20)
		State.PATROL:
			stuck_check_timer = 0.0
			stuck_anchor_pos = global_position
			_play_anim(_walk_anim(), false, 0.18)
		State.SUSPICIOUS:
			_play_anim(_idle_anim(), false, 0.16)
		State.INVESTIGATE:
			stuck_check_timer = 0.0
			stuck_anchor_pos = global_position
			_play_anim(_walk_anim(), false, 0.16)
		State.ALERT_CALL:
			alarm_emitted_in_call = false
			_play_anim("Hit_React" if anim_player != null and anim_player.has_animation("Hit_React") else _idle_anim(), true, 0.08)
			enemy_alerted.emit(self, target_node)
		State.CHASE:
			_play_anim(_run_anim(), false, 0.12)
		State.FLANK_CIRCLE:
			flank_dir = 1.0 if randf() > 0.5 else -1.0
			_play_anim(_walk_anim(), false, 0.14)
		State.ATTACK:
			_start_attack_sequence()
		State.STAGGER:
			attack_did_hit = true
			_play_anim("Hit_React", true, 0.06)
		State.DEAD:
			_handle_death()

	if prev != new_state:
		state_changed.emit(self, prev, new_state)


func _handle_death() -> void:
	_release_token()
	velocity = Vector3.ZERO
	knockback_vel = Vector3.ZERO
	if alert_label != null:
		alert_label.visible = false
	_play_anim("Death", true, 0.10)
	# Disable body collision so dead bodies never block Glacier Cave doorways;
	# stuck spears/knives are picked up via proximity check so they remain lootable!
	collision_layer = 0
	collision_mask = 1
	for ch in get_children():
		if ch is CollisionShape3D:
			(ch as CollisionShape3D).set_deferred("disabled", true)
	if game_flow != null and game_flow.has_method("unregister_enemy"):
		game_flow.call("unregister_enemy", self)
	if not loot_dropped:
		loot_dropped = true
		_drop_death_loot()
	enemy_died.emit(self)


func _drop_death_loot() -> void:
	if main == null or not main.has_method("spawn_dropped_loot"):
		return
	var drop_pos: Vector3 = global_position + Vector3(randf_range(-0.6, 0.6), 0.0, randf_range(-0.6, 0.6))
	if enemy_class == "tanker":
		main.call("spawn_dropped_loot", drop_pos, "stone")
		main.call("spawn_dropped_loot", drop_pos + Vector3(0.55, 0.0, -0.35), "branch")
	elif weapon_kind == WeaponKind.SPEAR:
		main.call("spawn_dropped_loot", drop_pos, "branch")
		main.call("spawn_dropped_loot", drop_pos + Vector3(0.45, 0.0, 0.25), "stone")
	else:
		main.call("spawn_dropped_loot", drop_pos, "stone")


func _release_token() -> void:
	if has_melee_token and game_flow != null and game_flow.has_method("release_melee_token"):
		game_flow.call("release_melee_token", self)
	has_melee_token = false


# ==============================================================================
# SENSORY INPUT: VISION (CONE + LOS) & HEARING (NOISE BUS)
# ==============================================================================

func _on_noise_emitted(pos: Vector3, radius: float, source: Node3D, kind: String) -> void:
	if state == State.DEAD or source == self:
		return
	var d: float = global_position.distance_to(pos)
	if d > radius:
		return

	if kind == "alarm_call":
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]:
			var alert_tgt: Node3D = null
			if source != null and is_instance_valid(source) and source.get("target_node") is Node3D:
				var stgt: Node3D = source.get("target_node")
				if is_instance_valid(stgt):
					alert_tgt = stgt
			if alert_tgt != null:
				force_alert_on(alert_tgt)
		return

	if kind == "pebble":
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]:
			investigate_pos = pos
			suspicion = maxf(suspicion, 58.0)
			_enter_state(State.INVESTIGATE)
		return

	if kind == "combat_impact":
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]:
			investigate_pos = pos
			suspicion = minf(100.0, suspicion + 46.0)
			if suspicion >= 100.0:
				target_node = source if (source != null and is_instance_valid(source)) else player
				last_known_pos = pos
				_enter_state(State.ALERT_CALL)
			else:
				_enter_state(State.INVESTIGATE)
		return

	if kind.begins_with("footstep"):
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS]:
			var gain: float = 38.0 if ("sprint" in kind or "land" in kind) else 18.0
			suspicion = minf(100.0, suspicion + gain)
			investigate_pos = pos
			if suspicion >= 52.0:
				_enter_state(State.INVESTIGATE)
			elif state in [State.GUARD, State.PATROL]:
				_enter_state(State.SUSPICIOUS)


func _has_line_of_sight(tgt: Node3D) -> bool:
	if tgt == null or not is_instance_valid(tgt):
		return false
	var space := get_world_3d().direct_space_state
	var eye_pos: Vector3 = global_position + Vector3(0.0, 1.56 * visual_scale, 0.0)
	var tgt_y: float = 1.05
	if tgt == player:
		var st: int = int(player.get("stance"))
		tgt_y = 0.36 if st == 2 else (0.78 if st == 1 else 1.25)
	var tgt_pos: Vector3 = tgt.global_position + Vector3(0.0, tgt_y, 0.0)
	var q := PhysicsRayQueryParameters3D.create(eye_pos, tgt_pos)
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var col: Object = hit.get("collider", null)
	if col == tgt:
		return true
	# Handle child collider on non-player target (e.g. MobBody on predator)
	if col is Node:
		var cur: Node = col as Node
		while cur != null:
			if cur == tgt:
				return true
			cur = cur.get_parent()
	return false


func _update_perception(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var p_dead: bool = bool(player.get("is_dead"))
	if p_dead and target_node == player:
		target_node = null
		can_see_target = false
		suspicion = 0.0
		if state in [State.ALERT_CALL, State.CHASE, State.FLANK_CIRCLE, State.ATTACK]:
			_enter_state(State.PATROL if not patrol_points.is_empty() else State.GUARD)
		return

	var eval_tgt: Node3D = target_node if (target_node != null and is_instance_valid(target_node)) else (null if p_dead else player)
	if eval_tgt == null:
		can_see_target = false
		return
	if eval_tgt != player and bool(eval_tgt.get_meta("is_dead", false)):
		target_node = null
		can_see_target = false
		_enter_state(State.PATROL if not patrol_points.is_empty() else State.GUARD)
		return

	var to_t: Vector3 = eval_tgt.global_position - global_position
	var flat_to := Vector3(to_t.x, 0.0, to_t.z)
	var dist: float = flat_to.length()

	var night_f: float = float(main.get("cur_night_factor")) if main != null else 0.0
	var torch_lit: bool = (eval_tgt == player and player.has_method("is_torch_lit") and bool(player.call("is_torch_lit")))
	var vis_range: float = lerpf(VISION_RANGE_DAY, VISION_RANGE_NIGHT, night_f)
	if torch_lit:
		vis_range = maxf(vis_range, 32.0)

	var in_stealth_grass: bool = (eval_tgt == player and bool(player.get_meta("in_stealth_cover", false)))
	var stance_id: int = int(player.get("stance")) if eval_tgt == player else 0

	var forward: Vector3 = global_transform.basis.z.normalized()
	var dir_n: Vector3 = flat_to.normalized() if dist > 0.01 else forward
	var in_cone: bool = (forward.dot(dir_n) >= VISION_FOV_DOT)
	var close_sense: bool = (dist <= CLOSE_PROXIMITY_R and not in_stealth_grass)

	los_check_timer -= delta
	if los_check_timer <= 0.0:
		los_check_timer = 0.12
		# Also spot nearby hostile wild predators approaching the camp!
		if target_node == null and state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]:
			var close_pred := _find_threatening_predator(12.5)
			if close_pred != null and _has_line_of_sight(close_pred):
				target_node = close_pred
				last_known_pos = close_pred.global_position
				suspicion = 100.0
				time_since_seen = 0.0
				can_see_target = true
				_enter_state(State.CHASE)
				return
		if dist <= vis_range and (in_cone or close_sense or is_actively_engaging()):
			can_see_target = _has_line_of_sight(eval_tgt)
		else:
			can_see_target = false

	if can_see_target:
		time_since_seen = 0.0
		last_known_pos = eval_tgt.global_position
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]:
			var dist_factor: float = clampf(1.0 - (dist / vis_range), 0.12, 1.0)
			var base_rate: float = lerpf(32.0, 165.0, dist_factor)
			var stealth_mult: float = 1.0
			if torch_lit:
				stealth_mult = 1.55
			elif in_stealth_grass:
				stealth_mult = 0.22 if dist <= 10.5 else 0.06
			elif stance_id == 2:
				stealth_mult = 0.42
			elif stance_id == 1:
				stealth_mult = 0.65
			suspicion = minf(100.0, suspicion + base_rate * stealth_mult * delta)
			investigate_pos = eval_tgt.global_position

			if suspicion >= 100.0:
				target_node = eval_tgt
				_enter_state(State.ALERT_CALL)
			elif suspicion >= 50.0 and state != State.INVESTIGATE:
				_enter_state(State.INVESTIGATE)
			elif suspicion >= 14.0 and state in [State.GUARD, State.PATROL]:
				_enter_state(State.SUSPICIOUS)
	if not can_see_target:
		time_since_seen += delta
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS]:
			suspicion = maxf(0.0, suspicion - 18.0 * delta)
		elif state == State.INVESTIGATE and state_timer > 2.0:
			suspicion = maxf(0.0, suspicion - 10.0 * delta)


func _find_threatening_predator(max_dist: float) -> Node3D:
	if main == null:
		return null
	var entries: Variant = main.get("wildlife_entries")
	if not (entries is Array):
		return null
	var best: Node3D = null
	var best_d2: float = max_dist * max_dist
	for e in entries:
		if String(e.get("role", "")) != "predator":
			continue
		var pn: Variant = e.get("node", null)
		if not (pn is Node3D) or not is_instance_valid(pn) or bool((pn as Node3D).get_meta("is_dead", false)):
			continue
		var d2: float = global_position.distance_squared_to((pn as Node3D).global_position)
		if d2 < best_d2:
			best_d2 = d2
			best = pn as Node3D
	return best


func _update_alert_indicator() -> void:
	if alert_label == null:
		return
	if state == State.DEAD:
		alert_label.visible = false
		return
	if state in [State.ALERT_CALL, State.CHASE, State.FLANK_CIRCLE, State.ATTACK]:
		alert_label.visible = true
		alert_label.text = "!"
		var pulse: float = 1.0 + 0.14 * sin(Time.get_ticks_msec() * 0.015)
		alert_label.scale = Vector3.ONE * pulse
		alert_label.modulate = Color(1.0, 0.22, 0.16, 1.0)
	elif suspicion >= 12.0 or state in [State.SUSPICIOUS, State.INVESTIGATE]:
		alert_label.visible = true
		alert_label.text = "??" if suspicion >= 55.0 else "?"
		var sc: float = lerpf(0.72, 1.15, clampf(suspicion / 100.0, 0.0, 1.0))
		alert_label.scale = Vector3.ONE * sc
		alert_label.modulate = Color(1.0, lerpf(0.92, 0.52, clampf(suspicion / 100.0, 0.0, 1.0)), 0.18, 1.0)
	else:
		alert_label.visible = false


# ==============================================================================
# CONTEXT STEERING LOCOMOTION (OBSTACLE, WATER & SEPARATION AWARE)
# ==============================================================================

func _face_direction(dir: Vector3, turn_rate: float, delta: float) -> void:
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0004:
		return
	var target_yaw: float = atan2(flat.x, flat.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(turn_rate * delta, 0.0, 1.0))


func _compute_hut_avoidance_bias(desired_dir: Vector3) -> Vector3:
	if main == null:
		return Vector3.ZERO
	var obs_list: Variant = main.get("camp_obstacles")
	if not (obs_list is Array):
		return Vector3.ZERO
	var bias := Vector3.ZERO
	var px: float = global_position.x
	var pz: float = global_position.z
	for item in obs_list:
		var o: Vector3 = item
		var ox: float = o.x
		var oz: float = o.y
		var rad: float = o.z
		var dx: float = px - ox
		var dz: float = pz - oz
		var d2: float = dx * dx + dz * dz
		var outer: float = rad + 2.4
		if d2 > 0.0001 and d2 < outer * outer:
			var d: float = sqrt(d2)
			var out_v := Vector3(dx / d, 0.0, dz / d)
			var strength: float = clampf((outer - d) / 2.4, 0.0, 1.5)
			# Smooth tangent slide around the hut/pyre toward our goal!
			var tang_a := Vector3(-out_v.z, 0.0, out_v.x)
			var tang_b := -tang_a
			var tang: Vector3 = tang_a if tang_a.dot(desired_dir) >= tang_b.dot(desired_dir) else tang_b
			bias += out_v * (strength * 1.45) + tang * (strength * 1.25)
	return bias


func _compute_steered_dir(desired_flat: Vector3) -> Vector3:
	if desired_flat.length_squared() < 0.0004:
		return Vector3.ZERO
	var base_dir: Vector3 = desired_flat.normalized()
	# Apply smooth hut/tent/pyre circle avoidance before feeler scoring!
	var hut_bias: Vector3 = _compute_hut_avoidance_bias(base_dir)
	if hut_bias.length_squared() > 0.001:
		base_dir = (base_dir + hut_bias).normalized()
	# If recovering from wall-stuck, commit smoothly to one side to clear concave walls/huts!
	if wall_slide_timer > 0.0:
		base_dir = base_dir.rotated(Vector3.UP, deg_to_rad(68.0 * wall_slide_sign))

	var space := get_world_3d().direct_space_state
	var origin: Vector3 = global_position + Vector3(0.0, 0.92 * visual_scale, 0.0)
	var excl: Array[RID] = [get_rid()]
	if player != null and is_instance_valid(player):
		excl.append(player.get_rid())

	var angles_deg := [0.0, 28.0, -28.0, 56.0, -56.0, 88.0, -88.0, 118.0, -118.0]
	var best_dir: Vector3 = base_dir
	var best_score: float = -999.0

	for deg in angles_deg:
		var cand: Vector3 = base_dir.rotated(Vector3.UP, deg_to_rad(float(deg)))
		var score: float = cand.dot(base_dir) * 2.0
		var q := PhysicsRayQueryParameters3D.create(origin, origin + cand * 2.60)
		q.exclude = excl
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var d_obs: float = origin.distance_to(hit["position"])
			score -= (2.8 - d_obs) * 2.5
		# Avoid deep rivers/lakes
		if main != null and main.has_method("get_water_info"):
			var probe := global_position + cand * 2.5
			var wi: Dictionary = main.call("get_water_info", probe)
			if float(wi["y"]) > -900.0:
				score -= 4.0
		if score > best_score:
			best_score = score
			best_dir = cand

	# Soft separation from sibling Udam so squads spread out naturally
	var sep := Vector3.ZERO
	for other in get_tree().get_nodes_in_group("demo_enemies"):
		if other == self or not (other is Node3D) or bool(other.get_meta("is_dead", false)):
			continue
		var diff: Vector3 = global_position - (other as Node3D).global_position
		diff.y = 0.0
		var d2: float = diff.length_squared()
		if d2 > 0.001 and d2 < 2.75:
			sep += diff.normalized() * (1.65 - sqrt(d2))
	if sep.length_squared() > 0.001:
		best_dir = (best_dir + sep * 0.85).normalized()

	return best_dir


func _move_toward_point(goal_pos: Vector3, speed: float, delta: float, turn_rate: float = 8.5) -> float:
	var to_g: Vector3 = goal_pos - global_position
	var flat := Vector3(to_g.x, 0.0, to_g.z)
	var dist: float = flat.length()
	if dist < 0.15:
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
		return dist

	if wall_slide_timer > 0.0:
		wall_slide_timer = maxf(0.0, wall_slide_timer - delta)
	chase_stuck_timer += delta
	if chase_stuck_timer >= 0.58:
		chase_stuck_timer = 0.0
		var moved_flat: float = Vector2(global_position.x - chase_stuck_anchor.x, global_position.z - chase_stuck_anchor.z).length()
		if moved_flat < 0.28 and speed > 1.0:
			wall_slide_timer = 1.15
			wall_slide_sign = -wall_slide_sign
		chase_stuck_anchor = global_position

	var steered: Vector3 = _compute_steered_dir(flat)
	_face_direction(steered, turn_rate, delta)
	velocity.x = lerpf(velocity.x, steered.x * speed, clampf(10.0 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, steered.z * speed, clampf(10.0 * delta, 0.0, 1.0))
	return dist


# ==============================================================================
# ATTACK EXECUTION (EXACT ANIMATION FRAME TIMINGS)
# ==============================================================================

func _start_attack_sequence() -> void:
	attack_timer = 0.0
	attack_did_hit = false
	attack_counter += 1

	var dist: float = 999.0
	if target_node != null and is_instance_valid(target_node):
		dist = Vector2(target_node.global_position.x - global_position.x, target_node.global_position.z - global_position.z).length()

	if enemy_class == "tanker":
		# Every 2nd Tanker strike is the heavy telegraphed overhead Club_Smash!
		if attack_counter % 2 == 0:
			attack_kind = "Club_Smash"
			attack_hit_time = 0.72    # Frame 22/42 @ 30fps (clear wind-up!)
			attack_duration = 1.40
		else:
			attack_kind = "Club_Swing"
			attack_hit_time = 0.48    # Frame 15/34 @ 30fps
			attack_duration = 1.13
	elif weapon_kind == WeaponKind.SPEAR:
		if dist >= 6.8 and throw_cooldown <= 0.0:
			attack_kind = "Spear_Throw"
			attack_hit_time = 0.45    # Frame 14/30 @ 30fps
			attack_duration = 1.00
		else:
			attack_kind = "Spear_Thrust"
			attack_hit_time = 0.38    # Frame 12/24 @ 30fps
			attack_duration = 0.85
	else:
		attack_kind = "Knife_Slash"
		attack_hit_time = 0.25        # Frame 8/22 @ 30fps
		attack_duration = 0.76

	_play_anim(attack_kind, true, 0.06)


func _execute_attack_hit() -> void:
	if target_node == null or not is_instance_valid(target_node):
		return

	# Ranged Spear Throw
	if attack_kind == "Spear_Throw":
		throw_cooldown = 4.2
		var proj := Node3D.new()
		proj.set_script(EnemyProjectileScript)
		get_parent().add_child(proj)
		var hand_origin: Vector3 = global_position + Vector3(0.0, 1.52 * visual_scale, 0.0) + global_transform.basis.z * 0.48
		var aim_tgt: Vector3 = target_node.global_position + Vector3(0.0, 1.12, 0.0)
		if target_node == player:
			var st: int = int(player.get("stance"))
			aim_tgt.y = target_node.global_position.y + (0.38 if st == 2 else (0.82 if st == 1 else 1.24))
		proj.call("launch", hand_origin, aim_tgt, 22.5, 18.0, self, player, display_name)
		if game_flow != null and game_flow.has_method("emit_noise"):
			game_flow.call("emit_noise", global_position, 10.0, self, "combat_impact")
		return

	# Melee Hit Checks (distance + forward arc so player can side-step or back-step to dodge!)
	var reach: float = 2.55
	var dmg: float = 14.0
	var min_dot: float = 0.35
	if attack_kind == "Spear_Thrust":
		reach = 3.05
		dmg = 16.0
		min_dot = 0.50
	elif attack_kind == "Club_Swing":
		reach = 3.35
		dmg = 24.0
		min_dot = 0.15
	elif attack_kind == "Club_Smash":
		reach = 3.60
		dmg = 36.0
		min_dot = 0.20
		# Ground slam dust burst + impact tremor!
		var slam_pos: Vector3 = global_position + global_transform.basis.z * 1.45
		if player != null and is_instance_valid(player) and player.has_method("_spawn_env_impact_fx"):
			player.call("_spawn_env_impact_fx", slam_pos, Vector3.UP, null)
		if game_flow != null and game_flow.has_method("emit_noise"):
			game_flow.call("emit_noise", slam_pos, 16.0, self, "combat_impact")

	var to_t: Vector3 = target_node.global_position - global_position
	var flat_dist: float = Vector2(to_t.x, to_t.z).length()
	var height_diff: float = absf(to_t.y)
	var fwd: Vector3 = global_transform.basis.z.normalized()
	var dir_n: Vector3 = Vector3(to_t.x, 0.0, to_t.z).normalized() if flat_dist > 0.01 else fwd

	if flat_dist <= reach and height_diff <= 2.4 and (flat_dist <= 1.35 or fwd.dot(dir_n) >= min_dot):
		if target_node == player:
			if not bool(player.get("is_dead")):
				player.call("take_damage", dmg, global_position, display_name)
				if attack_kind == "Club_Smash":
					# Extra camera jolt for heavy Tanker slam!
					player.set("cam_punch_pitch", 0.075)
		else:
			if not bool(target_node.get_meta("is_dead", false)) and player != null:
				# Balanced tribal damage vs wild beasts (Sabertooth/Bear duels feel intense & fair!)
				var beast_dmg: float = dmg * 1.45
				player.call("_react_mob_hit", target_node, dir_n, beast_dmg, target_node.global_position + Vector3(0.0, 0.8, 0.0), -dir_n, self)


# ==============================================================================
# MAIN PHYSICS LOOP
# ==============================================================================

func _physics_process(delta: float) -> void:
	if state == State.DEAD or is_takedown_locked:
		return

	# Respect manual [Y] animation preview pause!
	if game_flow != null and game_flow.has_method("is_ai_paused") and bool(game_flow.call("is_ai_paused")):
		return

	# True Distance LOD + Animation/Visibility Sleep Culling:
	# Stops Skeleton3D skinning, AnimationPlayer & shadow draw calls for distant camps!
	if state in [State.GUARD, State.PATROL] and target_node == null and player != null and is_instance_valid(player):
		var dx: float = global_position.x - player.global_position.x
		var dz: float = global_position.z - player.global_position.z
		var d2: float = dx * dx + dz * dz
		if is_lod_culled:
			if d2 <= AI_VIS_WAKE_DIST * AI_VIS_WAKE_DIST:
				_set_lod_culled(false)
			else:
				lod_sleep_timer -= delta
				if lod_sleep_timer > 0.0:
					return
				lod_sleep_timer = 0.45
				return
		elif d2 > AI_VIS_SLEEP_DIST * AI_VIS_SLEEP_DIST:
			_set_lod_culled(true)
			lod_sleep_timer = 0.45
			return
		if d2 > AI_ACTIVE_DIST * AI_ACTIVE_DIST:
			lod_sleep_timer -= delta
			if lod_sleep_timer > 0.0:
				return
			lod_sleep_timer = 0.35
			if alert_label != null and alert_label.visible:
				alert_label.visible = false
			return
		lod_sleep_timer = 0.0
	elif is_lod_culled:
		_set_lod_culled(false)

	state_timer += delta
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	throw_cooldown = maxf(0.0, throw_cooldown - delta)

	_update_perception(delta)
	_update_alert_indicator()

	# Gravity
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = minf(velocity.y, 0.0)

	# Decay external knockback
	if knockback_vel.length_squared() > 0.01:
		knockback_vel = knockback_vel.move_toward(Vector3.ZERO, 16.0 * delta)
	else:
		knockback_vel = Vector3.ZERO

	match state:
		State.GUARD:
			velocity.x = move_toward(velocity.x, 0.0, 14.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 14.0 * delta)
			rotation.y = lerp_angle(rotation.y, home_yaw, clampf(3.0 * delta, 0.0, 1.0))
			_play_anim(_idle_anim(), false, 0.20)
			if not patrol_points.is_empty():
				guard_wait_timer -= delta
				if guard_wait_timer <= 0.0:
					_enter_state(State.PATROL)

		State.PATROL:
			if patrol_points.is_empty():
				_enter_state(State.GUARD)
			else:
				var wp: Vector3 = patrol_points[patrol_idx]
				var d: float = _move_toward_point(wp, _walk_speed(), delta, 5.5)
				_play_anim(_walk_anim(), false, 0.18)
				stuck_check_timer += delta
				if d <= 1.25:
					patrol_idx = (patrol_idx + 1) % patrol_points.size()
					_enter_state(State.GUARD)
				elif stuck_check_timer >= 1.8:
					stuck_check_timer = 0.0
					if global_position.distance_to(stuck_anchor_pos) < 0.25:
						patrol_idx = (patrol_idx + 1) % patrol_points.size()
					stuck_anchor_pos = global_position

		State.SUSPICIOUS:
			velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
			_face_direction(investigate_pos - global_position, 5.5, delta)
			_play_anim(_idle_anim(), false, 0.18)
			if suspicion <= 1.0 and state_timer >= 1.2:
				_enter_state(State.PATROL if not patrol_points.is_empty() else State.GUARD)

		State.INVESTIGATE:
			var dist_inv: float = Vector2(investigate_pos.x - global_position.x, investigate_pos.z - global_position.z).length()
			if dist_inv > 1.75 and state_timer < 7.0:
				_move_toward_point(investigate_pos, _walk_speed() * 1.15, delta, 6.5)
				_play_anim(_walk_anim(), false, 0.16)
				stuck_check_timer += delta
				if stuck_check_timer >= 1.5:
					stuck_check_timer = 0.0
					if global_position.distance_to(stuck_anchor_pos) < 0.20:
						investigate_pos = global_position
					stuck_anchor_pos = global_position
			else:
				# Reached sound/last-seen spot: pause and look around for ~3.5s
				velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
				var look_sweep: float = sin(state_timer * 2.1) * 0.9
				rotation.y = lerp_angle(rotation.y, rotation.y + look_sweep * delta * 2.2, 0.35)
				_play_anim(_idle_anim(), false, 0.18)
				if state_timer >= 4.2 and not can_see_target:
					suspicion = 0.0
					_enter_state(State.PATROL if not patrol_points.is_empty() else State.GUARD)

		State.ALERT_CALL:
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
			if target_node != null and is_instance_valid(target_node):
				_face_direction(target_node.global_position - global_position, 10.0, delta)
			if not alarm_emitted_in_call and state_timer >= 0.25:
				alarm_emitted_in_call = true
				if game_flow != null and game_flow.has_method("emit_noise"):
					game_flow.call("emit_noise", global_position, ALARM_RADIUS, self, "alarm_call")
				if main != null and main.has_method("show_toast") and target_node == player:
					main.call("show_toast", "%s đã phát hiện bạn và hú báo động!" % display_name, Color(1.0, 0.40, 0.26))
			if state_timer >= 0.72:
				_enter_state(State.CHASE)

		State.CHASE:
			if target_node == null or not is_instance_valid(target_node):
				_enter_state(State.PATROL if not patrol_points.is_empty() else State.GUARD)
			else:
				var home_d: float = global_position.distance_to(home_pos)
				if time_since_seen > 6.5 or home_d > leash_radius:
					investigate_pos = last_known_pos if home_d <= leash_radius else home_pos
					target_node = null
					suspicion = 45.0
					_enter_state(State.INVESTIGATE)
				else:
					var goal: Vector3 = target_node.global_position if can_see_target else last_known_pos
					var dist_t: float = Vector2(goal.x - global_position.x, goal.z - global_position.z).length()
					var melee_r: float = 3.05 if enemy_class == "tanker" else (2.75 if weapon_kind == WeaponKind.SPEAR else 2.25)

					# Spear Raider mid-range javelin throw!
					if weapon_kind == WeaponKind.SPEAR and can_see_target and dist_t >= 7.2 and dist_t <= 16.5 and throw_cooldown <= 0.0 and attack_cooldown <= 0.0:
						_enter_state(State.ATTACK)
					elif dist_t <= melee_r and attack_cooldown <= 0.0 and can_see_target:
						var got_tok: bool = true
						if game_flow != null and game_flow.has_method("request_melee_token"):
							got_tok = bool(game_flow.call("request_melee_token", self))
						if got_tok:
							has_melee_token = true
							_enter_state(State.ATTACK)
						else:
							_enter_state(State.FLANK_CIRCLE)
					else:
						_move_toward_point(goal, _run_speed(), delta, 9.5)
						_play_anim(_run_anim(), false, 0.14)

		State.FLANK_CIRCLE:
			if target_node == null or not is_instance_valid(target_node):
				_enter_state(State.GUARD)
			else:
				var to_t: Vector3 = target_node.global_position - global_position
				var flat_t := Vector3(to_t.x, 0.0, to_t.z)
				var d: float = flat_t.length()
				_face_direction(flat_t, 9.0, delta)
				var radial: Vector3 = flat_t.normalized() if d > 0.01 else Vector3.FORWARD
				var tangent: Vector3 = Vector3(-radial.z, 0.0, radial.x) * flank_dir
				var ring_adj: Vector3 = radial * clampf((d - 4.2) * 0.55, -0.6, 0.6)
				var desired: Vector3 = (tangent + ring_adj).normalized()
				var steered: Vector3 = _compute_steered_dir(desired)
				velocity.x = lerpf(velocity.x, steered.x * (_walk_speed() * 1.15), clampf(8.0 * delta, 0.0, 1.0))
				velocity.z = lerpf(velocity.z, steered.z * (_walk_speed() * 1.15), clampf(8.0 * delta, 0.0, 1.0))
				_play_anim(_walk_anim(), false, 0.16)

				if d > 6.5 or state_timer >= 2.2:
					_enter_state(State.CHASE)
				elif state_timer >= 0.75 and attack_cooldown <= 0.0:
					if game_flow != null and game_flow.has_method("request_melee_token") and bool(game_flow.call("request_melee_token", self)):
						has_melee_token = true
						_enter_state(State.CHASE)

		State.ATTACK:
			attack_timer += delta
			velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
			# Track target during early wind-up, then lock strike direction so player can dodge!
			if attack_timer < attack_hit_time * 0.65 and target_node != null and is_instance_valid(target_node):
				_face_direction(target_node.global_position - global_position, 10.5, delta)
			# Small forward lunge right before melee impact
			if attack_kind != "Spear_Throw" and attack_timer >= attack_hit_time - 0.16 and attack_timer <= attack_hit_time + 0.04:
				var fwd_lunge: Vector3 = global_transform.basis.z.normalized()
				velocity.x = fwd_lunge.x * (2.6 if enemy_class == "tanker" else 3.2)
				velocity.z = fwd_lunge.z * (2.6 if enemy_class == "tanker" else 3.2)
			if not attack_did_hit and attack_timer >= attack_hit_time:
				attack_did_hit = true
				_execute_attack_hit()
			if attack_timer >= attack_duration:
				attack_cooldown = 1.15 if enemy_class == "tanker" else (0.95 if weapon_kind == WeaponKind.SPEAR else 0.75)
				_release_token()
				_enter_state(State.CHASE)

		State.STAGGER:
			velocity.x = knockback_vel.x
			velocity.z = knockback_vel.z
			if state_timer >= 0.56:
				_enter_state(State.CHASE)

	# Blend residual knockback smoothly on non-stagger states
	if state != State.STAGGER and knockback_vel.length_squared() > 0.01:
		velocity.x += knockback_vel.x * 0.35
		velocity.z += knockback_vel.z * 0.35

	move_and_slide()
	set_meta("base_y", global_position.y)
