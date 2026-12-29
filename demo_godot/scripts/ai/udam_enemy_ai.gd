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
const AnimSmoother := preload("res://scripts/systems/anim_smoother.gd")
const FlameFX := preload("res://scripts/systems/flame_fx.gd")

static var _res_cache: Dictionary = {}
static var _shock_torus: TorusMesh = null
static var _shock_mat_frost: StandardMaterial3D = null
static var _shock_mat_rage: StandardMaterial3D = null

static func _load_cached(path: String) -> Resource:
	if path == "":
		return null
	if _res_cache.has(path):
		return _res_cache[path] as Resource
	if not ResourceLoader.exists(path):
		return null
	var r := load(path)
	_res_cache[path] = r
	return r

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
const VISION_RANGE_DAY := 20.5
const VISION_RANGE_NIGHT := 13.0
const SEARCH_VISION_RANGE_DAY := 32.0
const SEARCH_VISION_RANGE_NIGHT := 22.0
const COMBAT_VISION_RANGE := 48.0
const BOSS_COMBAT_VISION_RANGE := 62.0
const VISION_FOV_DOT := 0.56          # ~112 deg natural forward vision cone (stealth-friendly flanking!)
const CLOSE_PROXIMITY_R := 1.85       # Only standing brush-past triggers back-sense; crouch/prone can sneak right up!
const ALARM_RADIUS := 18.5
const LEASH_DISTANCE := 54.0
const AI_ACTIVE_DIST := 68.0
const AI_VIS_SLEEP_DIST := 92.0
const AI_VIS_WAKE_DIST := 86.0
const TORCH_LIGHT_LOD_DIST := 52.0

# Configuration
var enemy_class: String = "warrior"   # "warrior" | "tanker"
var weapon_kind: int = WeaponKind.SPEAR
var display_name: String = "Krok Raider"
var visual_scale: float = 1.0
var max_hp: float = 85.0
var hp: float = 85.0
var is_elite_tanker: bool = false
var is_boss: bool = false
var is_outpost_boss: bool = false
var captain_archetype: String = ""    # "beastmaster" | "pyromancer" | "horn_chieftain" | "shield_breaker"
var captain_region: String = ""
var captain_hound_rally_cd: float = 0.0
var is_cave_guard: bool = false
var is_war_horn_scout: bool = false
var war_horn_called: bool = false
var war_horn_windup: float = 0.0
var burn_timer: float = 0.0
var burn_tick_cd: float = 0.0
var water_drown_timer: float = 0.0
var boss_club_stagger: float = 0.0
var boss_title: String = "KRAVN — ICE CAVE WARLORD"
var boss_mode: int = 0                # 0 = HEAVY CLUB, 1 = INFINITE SPEARS
var boss_switch_timer: float = 9.5
var boss_switch_cd: float = 0.0
var boss_dodge_timer: float = 0.0
var boss_dodge_cd: float = 0.0
var boss_dodge_dir: Vector3 = Vector3.ZERO
var boss_dodge_sign: float = 1.0
var boss_range_pressure: float = 0.0
var boss_enraged: bool = false
var boss_phase: int = 1                 # 1: 100-70%, 2: 70-35%, 3: <=35%
var boss_stagger_cd: float = 0.0
var boss_stagger_dur: float = 0.56
var boss_rage_guard_timer: float = 0.0
var boss_vulnerable_timer: float = 0.0
var boss_charge_cd: float = 5.5
var boss_charge_stage: int = 0          # 0=none, 1=telegraph, 2=rush, 3=whiff_recover
var boss_charge_timer: float = 0.0
var boss_charge_dir: Vector3 = Vector3.ZERO
var boss_force_smash: bool = false
var boss_combo_followup: bool = false
var boss_summoned_p2: bool = false
var boss_regen_delay: float = 0.0
var boss_regen_announced: bool = false
var boss_alert_banner: String = ""
var boss_alert_banner_timer: float = 0.0
var boss_shockwaves: Array[Dictionary] = []
var boss_hand_club: Node3D = null
var boss_hand_spear: Node3D = null
var boss_back_club: Node3D = null
var boss_back_spear: Node3D = null
var boss_aura_light: OmniLight3D = null
var boss_has_cave_bounds: bool = false
var boss_cave_origin: Vector3 = Vector3(-112.0, 48.5, -396.0)
var boss_cave_mouth: Vector3 = Vector3(11.203, 29.780, -273.082)
var boss_cave_exit_dir: Vector2 = Vector2(0.593, 0.805)
var boss_corridor_waypoints: Array[Vector3] = []
var boss_outside_cave_timer: float = 0.0
var boss_returning_to_cave: bool = false
var smoothed_steer_dir: Vector3 = Vector3.ZERO
var web_steer_tick: int = 0
var can_carry_torch: bool = false
var is_night_torch_lit: bool = false
var night_torch_root: Node3D = null
var night_torch_flame_outer: MeshInstance3D = null
var night_torch_flame_inner: MeshInstance3D = null
var night_torch_light: OmniLight3D = null
var night_torch_phase: float = 0.0

var home_pos: Vector3 = Vector3.ZERO
var home_yaw: float = 0.0
var patrol_points: Array[Vector3] = []
var patrol_idx: int = 0
var leash_radius: float = LEASH_DISTANCE
var is_leashing_home: bool = false
var leash_reaggro_cd: float = 0.0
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
var search_origin_pos: Vector3 = Vector3.ZERO
var search_duration: float = 4.2
var search_sweeps_left: int = 0
var search_fast: bool = false
var last_hit_weapon_kind: String = ""
var corpse_discovered_by_allies: bool = false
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
var sector_shadows_on: bool = true
static var _animal_head_mesh_cache: Dictionary = {}
var cached_meshes: Array[MeshInstance3D] = []


func configure(cfg: Dictionary) -> void:
	main = cfg.get("main", null)
	player = cfg.get("player", null)
	game_flow = cfg.get("game_flow", null)
	outpost = cfg.get("outpost", null)

	enemy_class = String(cfg.get("enemy_class", "warrior"))
	is_elite_tanker = bool(cfg.get("is_elite_tanker", false))
	is_boss = bool(cfg.get("is_boss", false))
	is_outpost_boss = bool(cfg.get("is_outpost_boss", false)) and (not is_boss)
	captain_archetype = String(cfg.get("captain_archetype", "")) if is_outpost_boss else ""
	captain_region = String(cfg.get("captain_region", "")) if is_outpost_boss else ""
	is_war_horn_scout = (bool(cfg.get("is_war_horn_scout", false)) or captain_archetype == "horn_chieftain") and (not is_boss)
	war_horn_called = false
	war_horn_windup = 0.0
	burn_timer = 0.0
	burn_tick_cd = 0.0
	boss_club_stagger = 0.0
	is_cave_guard = bool(cfg.get("is_cave_guard", false))
	if is_boss:
		enemy_class = "tanker"
		boss_title = String(cfg.get("boss_title", "KRAVN — ICE CAVE WARLORD"))
		boss_has_cave_bounds = true
		if cfg.has("boss_cave_origin"):
			boss_cave_origin = cfg.get("boss_cave_origin", Vector3(-112.0, 48.5, -396.0))
	elif is_outpost_boss:
		boss_title = String(cfg.get("boss_title", String(cfg.get("display_name", "KROK WARLORD CAPTAIN")).to_upper()))
		boss_has_cave_bounds = false
		if captain_archetype == "shield_breaker":
			boss_charge_cd = 6.0
	if cfg.has("boss_cave_mouth"):
		boss_cave_mouth = cfg.get("boss_cave_mouth", Vector3(11.203, 29.780, -273.082))
	if cfg.has("boss_cave_exit_dir"):
		var raw_dir: Vector2 = cfg.get("boss_cave_exit_dir", boss_cave_exit_dir)
		boss_cave_exit_dir = raw_dir.normalized() if raw_dir.length_squared() > 0.001 else Vector2(0.593, 0.805)
	boss_corridor_waypoints.clear()
	var raw_cw: Variant = cfg.get("boss_corridor_waypoints", [])
	if raw_cw is Array:
		for wp in raw_cw:
			if wp is Vector3:
				boss_corridor_waypoints.append(wp)
	weapon_kind = int(cfg.get("weapon_kind", WeaponKind.CLUB if is_boss else WeaponKind.SPEAR))
	var def_scale: float = 1.44 if is_boss else (1.26 if is_elite_tanker else (1.16 if enemy_class == "tanker" else 1.0))
	var def_hp: float = 1900.0 if is_boss else (320.0 if is_elite_tanker else (185.0 if enemy_class == "tanker" else 85.0))
	visual_scale = float(cfg.get("visual_scale", def_scale))
	max_hp = float(cfg.get("max_hp", def_hp))
	hp = max_hp
	if cfg.has("display_name"):
		display_name = String(cfg["display_name"])
	else:
		if is_boss:
			display_name = "Kravn — Ice Cave Warlord"
		elif is_elite_tanker:
			display_name = "Krok Heavy Juggernaut"
		elif enemy_class == "tanker":
			display_name = "Krok Tanker"
		elif weapon_kind == WeaponKind.KNIFE:
			display_name = "Krok Knife Raider"
		else:
			display_name = "Krok Spear Raider"

	if cfg.has("can_carry_torch"):
		can_carry_torch = bool(cfg["can_carry_torch"]) and (enemy_class == "warrior") and (not is_boss)
	else:
		can_carry_torch = (enemy_class == "warrior") and (not is_boss) and (abs(name.hash()) % 100 < 45)
	night_torch_phase = randf_range(0.0, TAU)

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
	leash_radius = _compute_leash_radius(max_span)
	is_leashing_home = false
	leash_reaggro_cd = 0.0

	flank_dir = 1.0 if randf() > 0.5 else -1.0
	los_check_timer = randf_range(0.0, 0.12)

	# Core metadata (compatible with caveman_player.gd HP bar, blood decals & group queries!)
	add_to_group("demo_mobs")
	add_to_group("demo_enemies")
	if is_boss or is_outpost_boss:
		add_to_group("demo_bosses")
	set_meta("enemy_class", enemy_class)
	set_meta("is_elite_tanker", is_elite_tanker)
	set_meta("is_boss", is_boss)
	set_meta("is_outpost_boss", is_outpost_boss)
	set_meta("captain_archetype", captain_archetype)
	set_meta("captain_region", captain_region)
	set_meta("is_cave_guard", is_cave_guard)
	set_meta("boss_title", boss_title)
	set_meta("weapon_kind", weapon_kind)
	set_meta("display_name", display_name)
	set_meta("max_hp", max_hp)
	set_meta("base_max_hp", max_hp)
	set_meta("hp", hp)
	set_meta("meat_yield", 0)
	set_meta("is_dead", false)
	set_meta("skinned", true)
	set_meta("corpse_looted", false)
	set_meta("base_y", home_pos.y)

	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.35
	wall_min_slide_angle = 0.0

	_build_colliders()
	_build_model(String(cfg.get("model_path", "")), String(cfg.get("weapon_path", "")))
	_build_alert_indicator()

	global_position = home_pos
	rotation = Vector3(0.0, home_yaw, 0.0)
	smoothed_steer_dir = Vector3(sin(home_yaw), 0.0, cos(home_yaw))
	stuck_anchor_pos = home_pos
	reset_physics_interpolation()

	if game_flow != null:
		if game_flow.has_method("register_enemy"):
			game_flow.call("register_enemy", self)
		if game_flow.has_signal("noise_emitted") and not game_flow.noise_emitted.is_connected(_on_noise_emitted):
			game_flow.noise_emitted.connect(_on_noise_emitted)

	if not patrol_points.is_empty():
		_enter_state(State.PATROL)
	else:
		_enter_state(State.GUARD)

	# Immediately LOD-sleep distant Udam (>148m from player) on frame 0 to lock 60 FPS!
	if player != null and is_instance_valid(player):
		var dx0: float = home_pos.x - player.global_position.x
		var dz0: float = home_pos.z - player.global_position.z
		if (dx0 * dx0 + dz0 * dz0) > (148.0 * 148.0):
			_set_lod_culled(true)
			lod_sleep_timer = randf_range(0.08, 0.45)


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

	var ps := _load_cached(model_path) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	model_holder.add_child(inst)
	if main != null and main.has_method("_apply_ps1_materials_recursive"):
		main.call("_apply_ps1_materials_recursive", inst)

	# Visual warlord distinction: dark iron-crimson war paint for Elite Heavy Tankers & Final Boss!
	if is_boss or (is_elite_tanker and not is_outpost_boss):
		_apply_warlord_tint(inst, is_boss)

	# Attach weapon(s) into Mixamo RightHand (+ BackHolster for Final Boss Club <-> Infinite Spear swapping!)
	var hand_weapon_inst: Node3D = null
	var skel := _find_first_type(inst, "Skeleton3D") as Skeleton3D
	if skel != null:
		var bname := "mixamorig:RightHand"
		if skel.find_bone(bname) == -1:
			bname = "mixamorig_RightHand"
		if is_boss and skel.find_bone(bname) != -1:
			_setup_boss_weapons(skel, bname)
		elif weapon_path != "" and skel.find_bone(bname) != -1:
			var wps := _load_cached(weapon_path) as PackedScene
			if wps != null:
				var ba := BoneAttachment3D.new()
				ba.name = "EnemyWeaponSocket"
				ba.bone_name = bname
				ba.override_pose = false
				skel.add_child(ba)
				var w_inst := wps.instantiate() as Node3D
				w_inst.position = Vector3(0.0, 0.05, 0.0)
				w_inst.rotation_degrees = Vector3.ZERO
				if is_elite_tanker:
					w_inst.scale = Vector3.ONE * 1.12
				ba.add_child(w_inst)
				hand_weapon_inst = w_inst
				if main != null and main.has_method("_apply_ps1_materials_recursive"):
					main.call("_apply_ps1_materials_recursive", w_inst)

	# Procedural PS1 visual flair for the 4 Warlord Lieutenants (reuses 100% existing Spear & Club!)
	if is_outpost_boss:
		_apply_captain_visuals(inst, skel, hand_weapon_inst)

	# Build off-hand burning tribal torch for designated nighttime torchbearers!
	if can_carry_torch:
		_build_night_torch(skel)

	anim_player = _find_first_type(inst, "AnimationPlayer") as AnimationPlayer
	if anim_player != null:
		# For the Final Boss, copy Spear animations from enemy_warrior_animated.glb onto the Tanker skeleton!
		if is_boss:
			_inject_boss_spear_animations(anim_player)
		var loop_names: Array[String] = ["Idle", "Walk", "Run", "Spear_Idle", "Spear_Walk", "Spear_Run", "Club_Idle", "Club_Walk", "Club_Run"]
		AnimSmoother.smooth_looping_animations(anim_player, loop_names, 2)
		for on in ["Attack", "Knife_Slash", "Spear_Thrust", "Spear_Throw", "Club_Smash", "Club_Swing", "Hit_React", "Death"]:
			if anim_player.has_animation(on):
				anim_player.get_animation(on).loop_mode = Animation.LOOP_NONE
	if is_boss:
		_set_boss_mode(0, false)
	cached_meshes.clear()
	var m_stack: Array[Node] = [inst]
	while not m_stack.is_empty():
		var mn: Node = m_stack.pop_back()
		for ch in mn.get_children():
			m_stack.append(ch)
		if mn is MeshInstance3D:
			cached_meshes.append(mn as MeshInstance3D)


func _apply_warlord_tint(root_node: Node, boss_style: bool) -> void:
	var tint := Color(0.74, 0.52, 0.48) if boss_style else Color(0.78, 0.72, 0.70)
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var sc: int = mi.mesh.get_surface_count() if mi.mesh != null else 0
			for si in range(sc):
				var mat := mi.get_active_material(si)
				if mat is StandardMaterial3D:
					var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					sm.albedo_color = sm.albedo_color * tint
					sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
					sm.roughness = 0.96
					if boss_style and ("Armor" in String(mi.name) or "Gear" in String(mi.name)):
						sm.emission_enabled = true
						sm.emission = Color(0.38, 0.08, 0.03)
						sm.emission_energy_multiplier = 0.35
					mi.set_surface_override_material(si, sm)


func _tint_meshes_custom(root_node: Node, tint: Color, emit_col: Color = Color.BLACK, emit_energy: float = 0.0) -> void:
	if root_node == null:
		return
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var sc: int = mi.mesh.get_surface_count() if mi.mesh != null else 0
			for si in range(sc):
				var mat := mi.get_active_material(si)
				if mat is StandardMaterial3D:
					var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					sm.albedo_color = sm.albedo_color * tint
					sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
					sm.roughness = 0.96
					if emit_energy > 0.01:
						sm.emission_enabled = true
						sm.emission = emit_col
						sm.emission_energy_multiplier = emit_energy
					mi.set_surface_override_material(si, sm)


func _apply_captain_visuals(inst: Node3D, skel: Skeleton3D, weapon_inst: Node3D) -> void:
	var spine_ba: BoneAttachment3D = null
	if skel != null:
		var back_b := "mixamorig_Spine2"
		if skel.find_bone(back_b) == -1:
			back_b = "mixamorig:Spine2"
		if skel.find_bone(back_b) != -1:
			spine_ba = BoneAttachment3D.new()
			spine_ba.name = "CaptainFlairSocket"
			spine_ba.bone_name = back_b
			spine_ba.override_pose = false
			skel.add_child(spine_ba)

	match captain_archetype:
		"beastmaster":
			# Zug: hunter moss-brown warpaint + twin PS1 bone shoulder horns + pale bone-tinted Stone Spear
			_tint_meshes_custom(inst, Color(0.72, 0.84, 0.58))
			_tint_meshes_custom(weapon_inst, Color(1.12, 1.06, 0.88))
			if spine_ba != null:
				var bone_mat := StandardMaterial3D.new()
				bone_mat.albedo_color = Color(0.90, 0.84, 0.70)
				bone_mat.roughness = 0.92
				bone_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				for side in [-1.0, 1.0]:
					var horn := MeshInstance3D.new()
					var cm := CylinderMesh.new()
					cm.top_radius = 0.012
					cm.bottom_radius = 0.065
					cm.height = 0.42
					cm.radial_segments = 6
					horn.mesh = cm
					horn.material_override = bone_mat
					horn.position = Vector3(0.28 * side, 0.24, -0.06)
					horn.rotation_degrees = Vector3(-16.0, 0.0, -34.0 * side)
					spine_ba.add_child(horn)
		"pyromancer":
			# Grug: ember-charcoal warpaint + volumetric animated Fire Spear flame hugging the stone blade (tip y=1.24)
			_tint_meshes_custom(inst, Color(0.96, 0.52, 0.36), Color(0.75, 0.22, 0.06), 0.22)
			_tint_meshes_custom(weapon_inst, Color(1.15, 0.60, 0.36), Color(0.95, 0.32, 0.08), 0.55)
			if weapon_inst != null:
				var fl_fx := FlameFX.build_spear_flame(0.32, 0.58, 1.3, false)
				fl_fx.position = Vector3(0.0, 0.86, 0.0)
				weapon_inst.add_child(fl_fx)
				if not OS.has_feature("web"):
					var gl := OmniLight3D.new()
					gl.position = Vector3(0.0, 1.16, 0.0)
					gl.light_color = Color(1.0, 0.52, 0.16)
					gl.light_energy = 1.6
					gl.omni_range = 5.5
					gl.shadow_enabled = false
					weapon_inst.add_child(gl)
		"horn_chieftain":
			# Bork: gilded bronze-crimson chieftain paint + PS1 tribal back war-banner + bronze Heavy Club
			_tint_meshes_custom(inst, Color(1.02, 0.74, 0.40), Color(0.55, 0.24, 0.05), 0.18)
			_tint_meshes_custom(weapon_inst, Color(1.10, 0.76, 0.34), Color(0.55, 0.28, 0.06), 0.25)
			if spine_ba != null:
				var pole_mat := StandardMaterial3D.new()
				pole_mat.albedo_color = Color(0.36, 0.22, 0.12)
				pole_mat.roughness = 0.96
				pole_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				var pole := MeshInstance3D.new()
				var pm := CylinderMesh.new()
				pm.top_radius = 0.03
				pm.bottom_radius = 0.035
				pm.height = 1.35
				pm.radial_segments = 6
				pole.mesh = pm
				pole.material_override = pole_mat
				pole.position = Vector3(0.0, 0.52, -0.26)
				spine_ba.add_child(pole)
				var flag_mat := StandardMaterial3D.new()
				flag_mat.albedo_color = Color(0.82, 0.14, 0.10)
				flag_mat.roughness = 0.94
				flag_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				var flag := MeshInstance3D.new()
				var bm := BoxMesh.new()
				bm.size = Vector3(0.56, 0.48, 0.04)
				flag.mesh = bm
				flag.material_override = flag_mat
				flag.position = Vector3(0.0, 0.92, -0.29)
				spine_ba.add_child(flag)
				var xbar := MeshInstance3D.new()
				var xbm := BoxMesh.new()
				xbm.size = Vector3(0.70, 0.06, 0.06)
				xbar.mesh = xbm
				xbar.material_override = pole_mat
				xbar.position = Vector3(0.0, 1.16, -0.26)
				spine_ba.add_child(xbar)
		"shield_breaker":
			# Krag: frost-slate ice warpaint + oversized frost-glowing Heavy Club!
			_tint_meshes_custom(inst, Color(0.64, 0.86, 1.08), Color(0.20, 0.58, 0.86), 0.24)
			if weapon_inst != null:
				weapon_inst.scale = Vector3.ONE * 1.20
				_tint_meshes_custom(weapon_inst, Color(0.72, 0.94, 1.15), Color(0.28, 0.78, 1.0), 0.48)

	# Attach authentic PS1 Animal Head onto each of the 4 Warlord Lieutenants (human body + beast head!)
	_attach_captain_animal_head(inst, skel)


func _get_or_extract_animal_head_mesh(mob_path: String) -> ArrayMesh:
	if _animal_head_mesh_cache.has(mob_path):
		return _animal_head_mesh_cache[mob_path] as ArrayMesh
	var ps := _load_cached(mob_path) as PackedScene
	if ps == null:
		return null
	var tmp := ps.instantiate() as Node3D
	var skel := _find_first_type(tmp, "Skeleton3D") as Skeleton3D
	var mi := _find_first_type(tmp, "MeshInstance3D") as MeshInstance3D
	if skel == null or mi == null or mi.mesh == null:
		tmp.free()
		return null

	var head_idx: int = skel.find_bone("Head")
	if head_idx == -1:
		tmp.free()
		return null
	var head_ids: Array[int] = [head_idx]
	var jaw_idx: int = skel.find_bone("Jaw")
	if jaw_idx != -1:
		head_ids.append(jaw_idx)
	var head_orig: Vector3 = skel.get_bone_global_pose(head_idx).origin

	var out_mesh := ArrayMesh.new()
	for si in range(mi.mesh.get_surface_count()):
		var arr: Array = mi.mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if verts.is_empty() or bones.is_empty() or weights.is_empty():
			continue
		var stride: int = bones.size() / maxi(1, verts.size())
		var tri_n: int = (idx.size() if not idx.is_empty() else verts.size()) / 3

		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var added_tris: int = 0
		for t in range(tri_n):
			var i0: int = idx[t * 3] if not idx.is_empty() else t * 3
			var i1: int = idx[t * 3 + 1] if not idx.is_empty() else t * 3 + 1
			var i2: int = idx[t * 3 + 2] if not idx.is_empty() else t * 3 + 2
			var keep: bool = true
			for vi in [i0, i1, i2]:
				var hw: float = 0.0
				for k in range(stride):
					if head_ids.has(bones[vi * stride + k]):
						hw += weights[vi * stride + k]
				if hw < 0.35:
					keep = false
					break
			if not keep:
				continue
			added_tris += 1
			for vi in [i0, i1, i2]:
				if not norms.is_empty():
					st.set_normal(norms[vi])
				if not uvs.is_empty():
					st.set_uv(uvs[vi])
				if not cols.is_empty():
					st.set_color(cols[vi])
				st.add_vertex(verts[vi] - head_orig)
		if added_tris > 0:
			var orig_mat: Material = mi.get_active_material(si)
			if orig_mat is StandardMaterial3D:
				var sm := (orig_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				sm.roughness = 0.94
				st.set_material(sm)
			elif orig_mat != null:
				st.set_material(orig_mat)
			st.commit(out_mesh)

	tmp.free()
	if out_mesh.get_surface_count() > 0:
		_animal_head_mesh_cache[mob_path] = out_mesh
		return out_mesh
	return null


func _hide_human_head_triangles(inst: Node3D, skel: Skeleton3D) -> void:
	if inst == null or skel == null:
		return
	var head_idx: int = skel.find_bone("mixamorig_Head")
	if head_idx == -1:
		head_idx = skel.find_bone("mixamorig:Head")
	if head_idx == -1:
		return
	var top_idx: int = skel.find_bone("mixamorig_HeadTop_End")
	if top_idx == -1:
		top_idx = skel.find_bone("mixamorig:HeadTop_End")
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.mesh == null or mi.name == "CaptainAnimalHead":
			continue
		var src_mesh: Mesh = mi.mesh
		var new_mesh := ArrayMesh.new()
		var any_changed: bool = false
		for si in range(src_mesh.get_surface_count()):
			var arr: Array = src_mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
			var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			if not verts.is_empty() and not bones.is_empty() and not weights.is_empty() and not idx.is_empty():
				var stride: int = bones.size() / maxi(1, verts.size())
				var idx_copy := idx.duplicate()
				var tri_n: int = idx_copy.size() / 3
				for t in range(tri_n):
					var i0: int = idx_copy[t * 3]
					var i1: int = idx_copy[t * 3 + 1]
					var i2: int = idx_copy[t * 3 + 2]
					var is_head_tri: bool = false
					for vi in [i0, i1, i2]:
						var hw: float = 0.0
						for k in range(stride):
							var b_id: int = bones[vi * stride + k]
							if b_id == head_idx or (top_idx != -1 and b_id == top_idx):
								hw += weights[vi * stride + k]
						if hw >= 0.45:
							is_head_tri = true
							break
					if is_head_tri:
						idx_copy[t * 3 + 1] = i0
						idx_copy[t * 3 + 2] = i0
						any_changed = true
				arr[Mesh.ARRAY_INDEX] = idx_copy
			new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var ov_mat: Material = mi.get_surface_override_material(si)
			var base_mat: Material = src_mesh.surface_get_material(si)
			new_mesh.surface_set_material(si, ov_mat if ov_mat != null else base_mat)
		if any_changed:
			mi.mesh = new_mesh
			for si2 in range(new_mesh.get_surface_count()):
				mi.set_surface_override_material(si2, null)


func _attach_captain_animal_head(inst: Node3D, skel: Skeleton3D) -> void:
	if skel == null:
		return
	var head_bone := "mixamorig_Head"
	if skel.find_bone(head_bone) == -1:
		head_bone = "mixamorig:Head"
	if skel.find_bone(head_bone) == -1:
		return

	# Map each of the 4 Warlord Captains to its iconic prehistoric animal head!
	var head_specs := {
		"beastmaster":    {"path": "res://assets/mobs/mob_sabertooth.glb",    "scale": 0.72, "pos": Vector3(0.0, 0.22, 0.04), "rot": Vector3(-6.0, 0.0, 0.0), "neck_col": Color(0.68, 0.44, 0.22)},
		"pyromancer":     {"path": "res://assets/mobs/mob_mountain_goat.glb", "scale": 1.32, "pos": Vector3(0.0, 0.13, 0.03), "rot": Vector3(-4.0, 0.0, 0.0), "neck_col": Color(0.84, 0.82, 0.78)},
		"horn_chieftain": {"path": "res://assets/mobs/mob_grizzly_bear.glb",  "scale": 0.56, "pos": Vector3(0.0, 0.17, 0.04), "rot": Vector3(-5.0, 0.0, 0.0), "neck_col": Color(0.36, 0.24, 0.15)},
		"shield_breaker": {"path": "res://assets/mobs/mob_rhino.glb",         "scale": 0.64, "pos": Vector3(0.0, 0.08, 0.01), "rot": Vector3(-6.0, 0.0, 0.0), "neck_col": Color(0.46, 0.40, 0.36)},
	}
	if not head_specs.has(captain_archetype):
		return
	var spec: Dictionary = head_specs[captain_archetype]
	var head_mesh: ArrayMesh = _get_or_extract_animal_head_mesh(String(spec["path"]))
	if head_mesh == null:
		return

	# Collapse the original human head/hair/helmet triangles cleanly so ZERO clipping occurs!
	_hide_human_head_triangles(inst, skel)

	var head_ba := BoneAttachment3D.new()
	head_ba.name = "CaptainAnimalHeadSocket"
	head_ba.bone_name = head_bone
	head_ba.override_pose = false
	skel.add_child(head_ba)

	# Short matching low-poly neck bridge so the animal head seats seamlessly into human shoulders (zero gap!)
	var neck_mi := MeshInstance3D.new()
	neck_mi.name = "CaptainAnimalNeck"
	var ncm := CylinderMesh.new()
	ncm.top_radius = 0.125
	ncm.bottom_radius = 0.145
	ncm.height = 0.26
	ncm.radial_segments = 7
	neck_mi.mesh = ncm
	var nmat := StandardMaterial3D.new()
	nmat.albedo_color = spec["neck_col"] as Color
	nmat.roughness = 0.95
	nmat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	neck_mi.material_override = nmat
	neck_mi.position = Vector3(0.0, 0.04, -0.01)
	head_ba.add_child(neck_mi)

	var head_mi := MeshInstance3D.new()
	head_mi.name = "CaptainAnimalHead"
	head_mi.mesh = head_mesh
	head_mi.position = spec["pos"] as Vector3
	head_mi.rotation_degrees = spec["rot"] as Vector3
	head_mi.scale = Vector3.ONE * float(spec["scale"])
	head_ba.add_child(head_mi)


func _setup_boss_weapons(skel: Skeleton3D, hand_bone: String) -> void:
	var ba_hand := BoneAttachment3D.new()
	ba_hand.name = "EnemyWeaponSocket"
	ba_hand.bone_name = hand_bone
	ba_hand.override_pose = false
	skel.add_child(ba_hand)

	var club_ps := load("res://assets/weapons/weapon_heavy_club.glb") as PackedScene if ResourceLoader.exists("res://assets/weapons/weapon_heavy_club.glb") else null
	var spear_ps := load("res://assets/weapons/weapon_stone_spear.glb") as PackedScene if ResourceLoader.exists("res://assets/weapons/weapon_stone_spear.glb") else null

	if club_ps != null:
		boss_hand_club = club_ps.instantiate() as Node3D
		boss_hand_club.name = "BossHandClub"
		boss_hand_club.position = Vector3(0.0, 0.06, 0.0)
		boss_hand_club.scale = Vector3.ONE * 1.18
		ba_hand.add_child(boss_hand_club)
		if main != null and main.has_method("_apply_ps1_materials_recursive"):
			main.call("_apply_ps1_materials_recursive", boss_hand_club)
	if spear_ps != null:
		boss_hand_spear = spear_ps.instantiate() as Node3D
		boss_hand_spear.name = "BossHandSpear"
		boss_hand_spear.position = Vector3(0.0, 0.06, 0.0)
		boss_hand_spear.scale = Vector3.ONE * 1.18
		boss_hand_spear.visible = false
		ba_hand.add_child(boss_hand_spear)
		if main != null and main.has_method("_apply_ps1_materials_recursive"):
			main.call("_apply_ps1_materials_recursive", boss_hand_spear)

	var back_bone := "mixamorig_Spine2"
	if skel.find_bone(back_bone) == -1:
		back_bone = "mixamorig:Spine2"
	if skel.find_bone(back_bone) != -1:
		var ba_back := BoneAttachment3D.new()
		ba_back.name = "EnemyBackWeaponSocket"
		ba_back.bone_name = back_bone
		ba_back.override_pose = false
		skel.add_child(ba_back)
		if club_ps != null:
			boss_back_club = club_ps.instantiate() as Node3D
			boss_back_club.name = "BossBackClub"
			boss_back_club.position = Vector3(0.04, 0.05, -0.26)
			boss_back_club.rotation_degrees = Vector3(12.0, 0.0, 38.0)
			boss_back_club.scale = Vector3.ONE * 1.08
			boss_back_club.visible = false
			ba_back.add_child(boss_back_club)
		if spear_ps != null:
			boss_back_spear = spear_ps.instantiate() as Node3D
			boss_back_spear.name = "BossBackSpear"
			boss_back_spear.position = Vector3(-0.04, 0.04, -0.26)
			boss_back_spear.rotation_degrees = Vector3(10.0, 0.0, -34.0)
			boss_back_spear.scale = Vector3.ONE * 1.10
			boss_back_spear.visible = true
			ba_back.add_child(boss_back_spear)

	boss_aura_light = OmniLight3D.new()
	boss_aura_light.name = "BossWarlordGlow"
	boss_aura_light.position = Vector3(0.0, 1.85, 0.2)
	boss_aura_light.light_color = Color(1.0, 0.36, 0.14)
	boss_aura_light.light_energy = 1.6
	boss_aura_light.omni_range = 7.5
	boss_aura_light.shadow_enabled = false
	add_child(boss_aura_light)


func _inject_boss_spear_animations(target_ap: AnimationPlayer) -> void:
	const WARRIOR_PATH := "res://assets/characters/enemy_warrior_animated.glb"
	if not ResourceLoader.exists(WARRIOR_PATH):
		return
	var w_ps := load(WARRIOR_PATH) as PackedScene
	if w_ps == null:
		return
	var w_inst := w_ps.instantiate()
	var w_ap := _find_first_type(w_inst, "AnimationPlayer") as AnimationPlayer
	if w_ap != null and target_ap.has_animation_library(""):
		var cloned_lib := target_ap.get_animation_library("").duplicate() as AnimationLibrary
		target_ap.remove_animation_library("")
		target_ap.add_animation_library("", cloned_lib)
		for aname in ["Spear_Idle", "Spear_Walk", "Spear_Run", "Spear_Thrust", "Spear_Throw"]:
			if w_ap.has_animation(aname) and not cloned_lib.has_animation(aname):
				var dup := w_ap.get_animation(aname).duplicate() as Animation
				for ti in range(dup.get_track_count()):
					var tp: String = String(dup.track_get_path(ti))
					if "Armature_Enemy_Warrior" in tp:
						dup.track_set_path(ti, NodePath(tp.replace("Armature_Enemy_Warrior", "Armature_Enemy_Tanker")))
				cloned_lib.add_animation(aname, dup)
	w_inst.free()


func _set_boss_mode(new_mode: int, announce: bool = true) -> void:
	if not is_boss:
		return
	boss_mode = new_mode
	weapon_kind = WeaponKind.SPEAR if boss_mode == 1 else WeaponKind.CLUB
	set_meta("weapon_kind", weapon_kind)
	boss_switch_cd = 2.1 if boss_enraged else 2.7
	boss_switch_timer = 7.5 if boss_enraged else 10.5
	boss_range_pressure = 0.0
	if boss_hand_club != null:
		boss_hand_club.visible = (boss_mode == 0)
	if boss_hand_spear != null:
		boss_hand_spear.visible = (boss_mode == 1)
	if boss_back_club != null:
		boss_back_club.visible = (boss_mode == 1)
	if boss_back_spear != null:
		boss_back_spear.visible = (boss_mode == 0)
	if boss_mode == 1:
		throw_cooldown = minf(throw_cooldown, 0.55)
	if announce and main != null and main.has_method("show_toast") and player != null and global_position.distance_to(player.global_position) <= 58.0:
		var msg: String = "KRAVN DRAWS HIS WAR SPEARS!" if boss_mode == 1 else "KRAVN RAISES HIS HEAVY CLUB!"
		main.call("show_toast", msg, Color(1.0, 0.56, 0.24))


func _build_night_torch(skel: Skeleton3D) -> void:
	var attach_parent: Node3D = model_holder
	if skel != null:
		var lb_name := "mixamorig_LeftHand"
		if skel.find_bone(lb_name) == -1:
			lb_name = "mixamorig:LeftHand"
		if skel.find_bone(lb_name) != -1:
			var ba := BoneAttachment3D.new()
			ba.name = "EnemyTorchSocket"
			ba.bone_name = lb_name
			ba.override_pose = false
			skel.add_child(ba)
			attach_parent = ba

	night_torch_root = Node3D.new()
	night_torch_root.name = "EnemyNightTorch"
	if attach_parent == model_holder:
		night_torch_root.position = Vector3(-0.34, 1.18, 0.28)
	else:
		night_torch_root.position = Vector3(0.0, 0.06, 0.04)
		night_torch_root.rotation_degrees = Vector3(14.0, 0.0, 12.0)
	night_torch_root.visible = false
	attach_parent.add_child(night_torch_root)

	# Charred wooden torch shaft
	var shaft_mi := MeshInstance3D.new()
	var shaft_cyl := CylinderMesh.new()
	shaft_cyl.top_radius = 0.032
	shaft_cyl.bottom_radius = 0.022
	shaft_cyl.height = 0.66
	shaft_cyl.radial_segments = 6
	shaft_mi.mesh = shaft_cyl
	shaft_mi.position = Vector3(0.0, 0.24, 0.0)
	shaft_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shaft_mat := StandardMaterial3D.new()
	shaft_mat.albedo_color = Color(0.24, 0.14, 0.08)
	shaft_mat.roughness = 0.95
	shaft_mi.material_override = shaft_mat
	night_torch_root.add_child(shaft_mi)

	# Pitch-wrapped glowing coal head
	var head_mi := MeshInstance3D.new()
	var head_sph := SphereMesh.new()
	head_sph.radius = 0.068
	head_sph.height = 0.14
	head_sph.radial_segments = 7
	head_sph.rings = 4
	head_mi.mesh = head_sph
	head_mi.position = Vector3(0.0, 0.58, 0.0)
	head_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var head_mat := StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.18, 0.08, 0.04)
	head_mat.emission_enabled = true
	head_mat.emission = Color(1.0, 0.36, 0.06)
	head_mat.emission_energy_multiplier = 2.4
	head_mi.material_override = head_mat
	night_torch_root.add_child(head_mi)

	# Soft volumetric crossed animated flame shader (zero angular solid cones!)
	night_torch_flame_outer = MeshInstance3D.new()
	night_torch_flame_outer.mesh = player.call("_build_torch_flame_cards", 0.22, 0.38) if (player != null and player.has_method("_build_torch_flame_cards")) else QuadMesh.new()
	night_torch_flame_outer.position = Vector3(0.0, 0.56, 0.0)
	night_torch_flame_outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if player != null and player.has_method("_make_torch_flame_shader_mat"):
		night_torch_flame_outer.material_override = player.call("_make_torch_flame_shader_mat", night_torch_phase, 2.8, 1.55)
	night_torch_root.add_child(night_torch_flame_outer)

	night_torch_flame_inner = MeshInstance3D.new()
	night_torch_flame_inner.mesh = player.call("_build_torch_flame_cards", 0.12, 0.24) if (player != null and player.has_method("_build_torch_flame_cards")) else QuadMesh.new()
	night_torch_flame_inner.position = Vector3(0.0, 0.58, 0.0)
	night_torch_flame_inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if player != null and player.has_method("_make_torch_flame_shader_mat"):
		night_torch_flame_inner.material_override = player.call("_make_torch_flame_shader_mat", night_torch_phase + 1.7, 3.3, 1.35)
	night_torch_root.add_child(night_torch_flame_inner)

	# GPU-LOD warm local torch OmniLight3D (only active within 66m at night -> locked 60 FPS!)
	night_torch_light = OmniLight3D.new()
	night_torch_light.name = "EnemyTorchLight"
	night_torch_light.position = Vector3(0.0, 0.80, 0.0)
	night_torch_light.light_color = Color(1.0, 0.54, 0.16)
	night_torch_light.light_energy = 3.2
	night_torch_light.omni_range = 15.5
	night_torch_light.shadow_enabled = false
	night_torch_light.visible = false
	night_torch_root.add_child(night_torch_light)


func is_carrying_lit_torch() -> bool:
	return is_night_torch_lit and state != State.DEAD


func _update_night_torch(delta: float, dist2_to_player: float) -> void:
	if not can_carry_torch or night_torch_root == null:
		is_night_torch_lit = false
		return
	var should_light: bool = false
	if state != State.DEAD and main != null:
		var nf: float = float(main.get("cur_night_factor"))
		var tod: float = float(main.get("time_of_day"))
		should_light = (nf >= 0.40) or (tod >= 18.8 or tod < 5.6)

	is_night_torch_lit = should_light
	night_torch_root.visible = should_light
	if not should_light:
		if night_torch_light != null:
			night_torch_light.visible = false
		return

	night_torch_phase += delta
	var wave: float = 0.88 + 0.10 * sin(night_torch_phase * 14.5) + 0.06 * cos(night_torch_phase * 23.0)
	if night_torch_flame_outer != null:
		night_torch_flame_outer.scale = Vector3(0.92 + 0.14 * sin(night_torch_phase * 17.0), 0.90 + 0.22 * wave, 0.92 + 0.14 * cos(night_torch_phase * 15.0))
	if night_torch_flame_inner != null:
		night_torch_flame_inner.scale = Vector3(0.94 + 0.10 * cos(night_torch_phase * 20.0), 0.92 + 0.18 * wave, 0.94 + 0.10 * sin(night_torch_phase * 18.0))
	if night_torch_light != null:
		var light_on: bool = (not is_lod_culled) and (dist2_to_player <= TORCH_LIGHT_LOD_DIST * TORCH_LIGHT_LOD_DIST)
		night_torch_light.visible = light_on
		if light_on:
			night_torch_light.light_energy = 3.2 * wave


func _build_alert_indicator() -> void:
	alert_label = Label3D.new()
	alert_label.name = "AlertIndicator"
	if ResourceLoader.exists("res://assets/ui/fonts/SpecialElite-Regular.ttf"):
		alert_label.font = _load_cached("res://assets/ui/fonts/SpecialElite-Regular.ttf") as Font
	elif ResourceLoader.exists("res://assets/ui/fonts/primal_serif_bold.ttf"):
		alert_label.font = _load_cached("res://assets/ui/fonts/primal_serif_bold.ttf") as Font
	alert_label.position = Vector3(0.0, (2.42 if enemy_class == "tanker" else 2.24) * visual_scale + 0.18, 0.0)
	alert_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	alert_label.no_depth_test = true
	alert_label.fixed_size = false
	alert_label.pixel_size = 0.0082
	alert_label.font_size = 44
	alert_label.outline_size = 10
	alert_label.outline_modulate = Color(0.04, 0.02, 0.01, 0.94)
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
	var col_disabled: bool = culled or (state == State.DEAD)
	for ch in get_children():
		if ch is CollisionShape3D:
			(ch as CollisionShape3D).disabled = col_disabled
	if culled:
		if alert_label != null:
			alert_label.visible = false
		if night_torch_light != null:
			night_torch_light.visible = false


func set_sector_active(active: bool, cast_shadows: bool) -> void:
	if state == State.DEAD:
		set_physics_process(false)
		return
	if not active:
		if target_node != null or boss_returning_to_cave or (is_boss and hp < max_hp) or is_takedown_locked:
			return
		_set_lod_culled(true)
		set_physics_process(false)
		return
	if not is_physics_processing():
		set_physics_process(true)
	_set_lod_culled(false)
	if sector_shadows_on != cast_shadows:
		sector_shadows_on = cast_shadows
		var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for mi in cached_meshes:
			if is_instance_valid(mi):
				mi.cast_shadow = mode


func _compute_leash_radius(max_span: float) -> float:
	if is_boss:
		return 240.0
	# Roaming war parties (outpost == null) chase aggressively further before disengaging!
	if outpost == null and not is_cave_guard:
		return maxf(105.0, max_span + 65.0)
	return maxf(LEASH_DISTANCE, max_span + 40.0)


func _begin_leash_return() -> void:
	_release_token()
	target_node = null
	suspicion = 0.0
	can_see_target = false
	time_since_seen = 99.0
	is_leashing_home = true
	leash_reaggro_cd = 4.0
	_enter_state(State.PATROL)


func force_alert_on(target: Node3D) -> void:
	if state == State.DEAD or target == null or not is_instance_valid(target):
		return
	set_physics_process(true)
	_set_lod_culled(false)
	boss_returning_to_cave = false
	boss_outside_cave_timer = 0.0
	is_leashing_home = false
	leash_reaggro_cd = 0.0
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
	boss_returning_to_cave = false
	boss_outside_cave_timer = 0.0
	_reset_boss_combat_state()
	is_leashing_home = false
	leash_reaggro_cd = 0.0
	knockback_vel = Vector3.ZERO
	velocity = Vector3.ZERO
	water_drown_timer = 0.0
	global_position = home_pos
	rotation = Vector3(0.0, home_yaw, 0.0)
	smoothed_steer_dir = Vector3(sin(home_yaw), 0.0, cos(home_yaw))
	patrol_idx = 0
	reset_physics_interpolation()
	_enter_state(State.PATROL if not patrol_points.is_empty() else State.GUARD)


func _clear_stuck_weapons() -> void:
	# Remove any stuck spear/knife BoneAttachment3D sockets (StuckWeaponSocket) or reparented stuck weapons
	var to_free: Array[Node] = []
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			if ch is BoneAttachment3D and String(ch.name).begins_with("StuckWeaponSocket"):
				to_free.append(ch)
			elif ch is Node3D and bool(ch.get_meta("stuck", false)):
				to_free.append(ch)
			else:
				stack.append(ch)
	for node in to_free:
		if is_instance_valid(node):
			node.queue_free()


func revive_at_home() -> void:
	_release_token()
	_clear_stuck_weapons()
	hp = max_hp
	set_meta("hp", hp)
	set_meta("is_dead", false)
	set_meta("corpse_looted", false)
	corpse_discovered_by_allies = false
	last_hit_weapon_kind = ""
	boss_enraged = false
	boss_stagger_cd = 0.0
	boss_returning_to_cave = false
	boss_outside_cave_timer = 0.0
	_reset_boss_combat_state()
	is_leashing_home = false
	leash_reaggro_cd = 0.0
	if is_boss:
		_set_boss_mode(0, false)
		if boss_aura_light != null:
			boss_aura_light.visible = true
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
	water_drown_timer = 0.0
	global_position = home_pos
	rotation = Vector3(0.0, home_yaw, 0.0)
	smoothed_steer_dir = Vector3(sin(home_yaw), 0.0, cos(home_yaw))
	patrol_idx = 0
	reset_physics_interpolation()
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
		reset_physics_interpolation()


func relocate_patrol(new_home: Vector3, new_patrol: Array[Vector3]) -> void:
	if state == State.DEAD or target_node != null:
		return
	home_pos = new_home
	patrol_points = new_patrol
	patrol_idx = 0
	var max_span: float = 0.0
	for pt in patrol_points:
		max_span = maxf(max_span, home_pos.distance_to(pt))
	leash_radius = _compute_leash_radius(max_span)
	is_leashing_home = false
	leash_reaggro_cd = 0.0
	global_position = new_home
	stuck_anchor_pos = new_home
	chase_stuck_anchor = new_home
	velocity = Vector3.ZERO
	suspicion = 0.0
	wall_slide_timer = 0.0
	reset_physics_interpolation()
	_set_lod_culled(false)
	_enter_state(State.PATROL if not patrol_points.is_empty() else State.GUARD)


func enter_takedown_victim(attacker: Node3D) -> void:
	if state == State.DEAD or is_boss or is_outpost_boss or is_elite_tanker or enemy_class == "tanker":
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
	last_hit_weapon_kind = weapon_k
	var attacker: Node3D = hit_info.get("attacker", player)
	var push_dir: Vector3 = hit_info.get("push_dir", Vector3.ZERO)

	# Stealth bonus (1.35x) if Udam hasn't entered active combat yet (Final Boss resists stealth 1-shots)!
	var stealth_strike: bool = (not is_boss) and (state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]) and (weapon_k != "pebble")
	var final_dmg: float = base_dmg * (1.35 if stealth_strike else 1.0)
	var armor_pierce: float = clampf(float(hit_info.get("armor_pierce", 0.0)), 0.0, 0.9)
	var stagger_power: float = float(hit_info.get("stagger_power", 1.0))
	var is_fire_hit: bool = bool(hit_info.get("is_fire", false)) or (weapon_k == "torch")
	var armor_broken_now: bool = false
	if is_boss:
		if boss_rage_guard_timer > 0.0:
			if is_hs or stagger_power >= 2.0:
				# Headshot or Heavy Club shatters Phase III Frost-Rage Guard for a huge punish window!
				boss_rage_guard_timer = 0.0
				boss_vulnerable_timer = 3.5
				final_dmg *= 1.25
				armor_broken_now = true
				_set_boss_banner("ARMOR BROKEN — STRIKE NOW!", 3.5)
				AudioManager.play_sfx_3d("combat/armor_shatter", global_position, 2.5, 0.06, 70.0, 0.25)
				AudioManager.play_sfx_2d("combat/armor_shatter", -1.0, 0.05, 0.25)
				if main != null and main.has_method("show_toast"):
					main.call("show_toast", "ARMOR BREAK! KRAVN IS STAGGERED!", Color(0.56, 0.96, 1.0))
			else:
				# Phase III Rage Guard absorbs 60% of body strikes!
				final_dmg *= lerpf(0.40, 0.72, armor_pierce)
		elif boss_vulnerable_timer > 0.0 or state == State.STAGGER:
			final_dmg *= 1.25
		elif not is_hs:
			# Warlord Bone-Plate Armor reduces body hits by 40% (Horned Spear pierces 50% of this!)
			final_dmg *= lerpf(0.60, 0.92, armor_pierce)
		# Kravn's 4 Ice Wards: each unbroken regional ward adds 11% Frost Armor (0 wards = 1.0x standard!)
		var wards_n: int = int(game_flow.call("get_kravn_wards_remaining")) if (game_flow != null and game_flow.has_method("get_kravn_wards_remaining")) else 0
		if wards_n > 0:
			final_dmg *= maxf(0.56, 1.0 - float(wards_n) * 0.11)
	elif is_elite_tanker and not is_hs and weapon_k != "thrown_spear" and weapon_k != "heavy_club":
		final_dmg *= lerpf(0.78, 0.96, armor_pierce)
	if is_outpost_boss and captain_archetype == "shield_breaker":
		if weapon_k == "heavy_club":
			final_dmg *= 1.45
		elif boss_vulnerable_timer > 0.0:
			final_dmg *= 1.25

	if is_fire_hit:
		burn_timer = maxf(burn_timer, 5.0)
		burn_tick_cd = minf(burn_tick_cd, 0.45)

	if is_boss and stagger_power >= 2.0 and not armor_broken_now:
		boss_club_stagger += stagger_power * 25.0
		if boss_club_stagger >= 95.0 and boss_stagger_cd <= 0.0:
			boss_club_stagger = 0.0
			armor_broken_now = true
			boss_vulnerable_timer = maxf(boss_vulnerable_timer, 2.8)
			_set_boss_banner("STAGGERED BY HEAVY BLOW!", 2.5)
			AudioManager.play_sfx_3d("combat/armor_shatter", global_position, 2.0, 0.06, 65.0, 0.25)

	hp = maxf(0.0, hp - final_dmg)
	set_meta("hp", hp)

	# 3-Phase Boss Escalation: Phase II @ <=70% HP, Phase III @ <=35% HP!
	if is_boss and hp > 0.0:
		if boss_phase < 2 and hp <= max_hp * 0.70:
			boss_phase = 2
			boss_enraged = true
			boss_switch_timer = minf(boss_switch_timer, 2.5)
			boss_charge_cd = minf(boss_charge_cd, 2.2)
			AudioManager.play_sfx_3d("enemies/boss_enrage_roar", global_position, 2.5, 0.05, 85.0, 0.8)
			AudioManager.play_sfx_2d("enemies/boss_enrage_roar", -3.0, 0.04, 0.8)
			_boss_roar_knockback(5.8, 7.5)
			_set_boss_banner("PHASE II · BLOODIED WARLORD!", 3.2)
			if main != null and main.has_method("show_toast"):
				main.call("show_toast", "PHASE II: BLOODIED WARLORD — TRIPLE VOLLEY & CHARGE!", Color(1.0, 0.42, 0.16))
		if boss_phase < 3 and hp <= max_hp * 0.35:
			boss_phase = 3
			boss_enraged = true
			boss_rage_guard_timer = 6.0
			boss_charge_cd = minf(boss_charge_cd, 2.0)
			boss_switch_timer = minf(boss_switch_timer, 2.0)
			AudioManager.play_sfx_3d("enemies/boss_enrage_roar", global_position, 3.0, 0.04, 92.0, 0.8)
			AudioManager.play_sfx_2d("enemies/boss_enrage_roar", -2.0, 0.04, 0.8)
			_boss_roar_knockback(6.8, 9.5)
			_set_boss_banner("RAGE GUARD — HEADSHOT TO BREAK!", 6.0)
			if main != null and main.has_method("show_toast"):
				main.call("show_toast", "PHASE III: BERSERKER — HEADSHOT TO SHATTER RAGE GUARD!", Color(1.0, 0.20, 0.14))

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
	AudioManager.play_sfx_3d("enemies/udam_hurt", global_position, -1.0 if not is_boss else 0.5, 0.12, 44.0, 0.20)
	if attacker != null and is_instance_valid(attacker):
		set_physics_process(true)
		_set_lod_culled(false)
		boss_returning_to_cave = false
		boss_outside_cave_timer = 0.0
		is_leashing_home = false
		leash_reaggro_cd = 0.0
		# If a roaming patrol soldier is attacked while far from its old anchor, recenter home_pos so it fights back immediately!
		if outpost == null and not is_boss and not is_cave_guard and global_position.distance_to(home_pos) > leash_radius * 0.72:
			home_pos = global_position
		target_node = attacker
		last_known_pos = attacker.global_position
		time_since_seen = 0.0
		suspicion = 100.0
		if attacker == player and game_flow != null and game_flow.has_method("notify_combat_activity"):
			game_flow.call("notify_combat_activity", 6.0)

	# 3. Tanker Super-Armor: only Headshot or Thrown Spear breaks stagger; Final Boss has high stagger resistance!
	var can_stagger: bool = true
	var super_armored: bool = false
	if is_boss:
		if armor_broken_now:
			can_stagger = true
			boss_stagger_cd = 6.5
			boss_stagger_dur = 1.35
			boss_charge_stage = 0
			boss_combo_followup = false
		elif is_hs and boss_stagger_cd <= 0.0:
			can_stagger = true
			boss_stagger_cd = 6.5
			boss_stagger_dur = 0.62
			boss_vulnerable_timer = maxf(boss_vulnerable_timer, 1.4)
			boss_charge_stage = 0
			boss_combo_followup = false
		else:
			can_stagger = false
			super_armored = true
	elif is_outpost_boss:
		var is_heavy_hit: bool = (is_hs or weapon_k == "thrown_spear" or weapon_k == "heavy_club" or stagger_power >= 2.0)
		if captain_archetype == "shield_breaker" and weapon_k == "heavy_club" and boss_stagger_cd <= 0.0:
			can_stagger = true
			boss_stagger_cd = 3.2
			boss_stagger_dur = 0.95
			boss_vulnerable_timer = maxf(boss_vulnerable_timer, 2.0)
			boss_charge_stage = 0
			_set_boss_banner("HEAVY CLUB CRACKED KRAG'S GUARD!", 2.0)
			AudioManager.play_sfx_3d("combat/armor_shatter", global_position, 2.0, 0.06, 60.0, 0.20)
		elif is_heavy_hit and boss_stagger_cd <= 0.0:
			can_stagger = true
			boss_stagger_cd = 2.8 if enemy_class == "tanker" else 2.2
			boss_stagger_dur = 0.56
			boss_charge_stage = 0
		else:
			can_stagger = false
			super_armored = true
	elif enemy_class == "tanker":
		if is_hs or weapon_k == "thrown_spear" or weapon_k == "heavy_club" or stagger_power >= 2.0:
			can_stagger = true
		else:
			can_stagger = false
			super_armored = true

	if can_stagger:
		if war_horn_windup > 0.0:
			war_horn_windup = 0.0
			war_horn_called = true
			if main != null and main.has_method("show_toast"):
				main.call("show_toast", "WAR-HORN INTERRUPTED!", Color(0.64, 0.98, 0.56))
		knockback_vel = flat_push * (2.6 if is_boss else (6.5 if weapon_k == "heavy_club" else (5.2 if weapon_k == "thrown_spear" else 3.4)))
		_enter_state(State.STAGGER)
	else:
		# Tanker/Boss absorbs blow with slight knockback, keeps swinging or switches to CHASE if was idle!
		knockback_vel = flat_push * (0.6 if is_boss else 1.4)
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]:
			_enter_state(State.CHASE if is_boss else State.ALERT_CALL)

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
	if is_boss:
		return "Spear_Idle" if boss_mode == 1 else "Club_Idle"
	if enemy_class == "tanker":
		return "Club_Idle"
	if weapon_kind == WeaponKind.SPEAR:
		return "Spear_Idle"
	return "Idle"


func _walk_anim() -> String:
	if is_boss:
		return "Spear_Walk" if boss_mode == 1 else "Club_Walk"
	if enemy_class == "tanker":
		return "Club_Walk"
	if weapon_kind == WeaponKind.SPEAR:
		return "Spear_Walk"
	return "Walk"


func _run_anim() -> String:
	if is_boss:
		return "Spear_Run" if boss_mode == 1 else "Club_Run"
	if enemy_class == "tanker":
		return "Club_Run"
	if weapon_kind == WeaponKind.SPEAR:
		return "Spear_Run"
	return "Run"


func _walk_speed() -> float:
	if is_boss:
		if boss_phase >= 3:
			return 2.75
		return 2.50 if boss_phase >= 2 else 2.25
	return 1.85 if enemy_class == "tanker" else 2.35


func _run_speed() -> float:
	if is_boss:
		if boss_phase >= 3:
			return 6.60 if boss_mode == 0 else 5.65
		if boss_phase >= 2:
			return 6.05 if boss_mode == 0 else 5.15
		return 5.50 if boss_mode == 0 else 4.75
	if is_elite_tanker:
		return 4.45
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


func _sync_locomotion_anim_speed() -> void:
	if anim_player == null or not is_instance_valid(anim_player):
		return
	if state == State.ATTACK:
		anim_player.speed_scale = 1.18 if (is_boss and boss_phase >= 3) else 1.0
		return
	if state in [State.STAGGER, State.DEAD, State.ALERT_CALL]:
		anim_player.speed_scale = 1.0
		return
	var flat_spd: float = Vector2(velocity.x, velocity.z).length()
	if cur_anim_name in ["Walk", "Spear_Walk", "Club_Walk"]:
		# Compensate 24fps export & lock natural stride cadence to ground velocity!
		var base_ref: float = 1.85 if enemy_class == "tanker" else 2.25
		var fps_comp: float = 1.22
		anim_player.speed_scale = clampf((flat_spd / base_ref) * fps_comp, 0.72, 1.55)
	elif cur_anim_name in ["Run", "Spear_Run", "Club_Run"]:
		var base_ref_r: float = 4.25 if enemy_class == "tanker" else 5.20
		var fps_comp_r: float = 1.24
		anim_player.speed_scale = clampf((flat_spd / base_ref_r) * fps_comp_r, 0.85, 1.55)
	else:
		anim_player.speed_scale = 1.0


func _boss_cave_exit_proj(pos: Vector3) -> float:
	# Signed distance along Glacier Canyon exit direction relative to the Outer Glacier Arch Gate:
	#   ~ -178m = deep inside Ice Cave (Boss spawn)
	#   ~ -164m = Ice Cave mouth
	#   ~ -164m .. 0m = Glacier Canyon ice corridor
	#      0.0m = Outer Glacier Arch Gate (Glacier_Arch_Gate_Main)
	#    > 0.0m = Outside the outer Ice Arch Gate onto green valley grass!
	return Vector2(pos.x - boss_cave_mouth.x, pos.z - boss_cave_mouth.z).dot(boss_cave_exit_dir)


func _is_pos_inside_boss_arena(pos: Vector3, exit_margin: float = 6.5) -> bool:
	if not boss_has_cave_bounds:
		return pos.distance_to(home_pos) <= 32.0
	var proj: float = _boss_cave_exit_proj(pos)
	var d_origin: float = Vector2(pos.x - boss_cave_origin.x, pos.z - boss_cave_origin.z).length()
	return (proj <= exit_margin) and (d_origin <= 220.0)


func _corridor_envelope_info(pos: Vector3) -> Dictionary:
	if boss_corridor_waypoints.size() < 2:
		return {"active": false}
	var exit_proj: float = _boss_cave_exit_proj(pos)
	if exit_proj > 1.5:
		return {"active": false, "exit_proj": exit_proj}
	var p2 := Vector2(pos.x, pos.z)
	var best_pt := boss_corridor_waypoints[0]
	var best_d2: float = 1e18
	var best_seg_t: float = 0.0
	var seg_count: int = boss_corridor_waypoints.size() - 1
	for i in range(seg_count):
		var a3: Vector3 = boss_corridor_waypoints[i]
		var b3: Vector3 = boss_corridor_waypoints[i + 1]
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		var ab := b - a
		var t: float = clampf((p2 - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var proj2: Vector2 = a + ab * t
		var d2: float = p2.distance_squared_to(proj2)
		if d2 < best_d2:
			best_d2 = d2
			best_pt = a3.lerp(b3, t)
			best_seg_t = float(i) + t
	# Safe inner half-width strictly inside the flat-ground Layer-1 BossCaveCollisionSeal walls!
	var safe_hw: float = 4.6
	if boss_corridor_waypoints.size() >= 9:
		if best_seg_t < 2.0:
			safe_hw = 4.6
		elif best_seg_t < 3.0:
			safe_hw = lerpf(4.8, 6.8, best_seg_t - 2.0)
		elif best_seg_t < 4.0:
			safe_hw = lerpf(6.8, 5.2, best_seg_t - 3.0)
		elif best_seg_t < 5.0:
			safe_hw = lerpf(5.2, 4.6, best_seg_t - 4.0)
		elif best_seg_t < 7.0:
			safe_hw = 4.6
		else:
			safe_hw = lerpf(4.4, 4.0, clampf(best_seg_t - 7.0, 0.0, 1.0))
	return {
		"active": true,
		"center": best_pt,
		"dist": sqrt(best_d2),
		"safe_hw": safe_hw,
		"exit_proj": exit_proj,
	}


func _enforce_corridor_safe_bounds() -> void:
	if boss_corridor_waypoints.size() < 2:
		return
	var env: Dictionary = _corridor_envelope_info(global_position)
	if not bool(env.get("active", false)):
		return
	var dist: float = float(env["dist"])
	var safe_hw: float = float(env["safe_hw"])
	var center: Vector3 = env["center"]
	if dist > safe_hw + 0.12:
		var off := Vector2(global_position.x - center.x, global_position.z - center.z)
		if off.length_squared() >= 0.0001:
			var out_n := off.normalized()
			var clamped: Vector2 = Vector2(center.x, center.z) + out_n * safe_hw
			global_position.x = clamped.x
			global_position.z = clamped.y
			var v_out: float = velocity.x * out_n.x + velocity.z * out_n.y
			if v_out > 0.0:
				velocity.x -= out_n.x * v_out
				velocity.z -= out_n.y * v_out
	# Anti-trench safety guard: if any physics knockback ever drops Boss/Juggernaut > 1.8m below
	# the snow corridor floor level, smoothly lift back onto the flat snow corridor!
	if global_position.y < center.y - 1.80:
		global_position.y = center.y + 0.12
		velocity.y = maxf(velocity.y, 0.0)


func _nearest_corridor_center_point() -> Vector3:
	if boss_corridor_waypoints.size() < 2:
		return global_position
	var p2 := Vector2(global_position.x, global_position.z)
	var best_pt := boss_corridor_waypoints[0]
	var best_d2: float = 1e18
	for i in range(boss_corridor_waypoints.size() - 1):
		var a3: Vector3 = boss_corridor_waypoints[i]
		var b3: Vector3 = boss_corridor_waypoints[i + 1]
		var a := Vector2(a3.x, a3.z)
		var b := Vector2(b3.x, b3.z)
		var ab := b - a
		var t: float = clampf((p2 - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var proj2: Vector2 = a + ab * t
		var d2: float = p2.distance_squared_to(proj2)
		if d2 < best_d2:
			best_d2 = d2
			best_pt = a3.lerp(b3, t)
	return best_pt


func _boss_guided_goal(target_pos: Vector3) -> Vector3:
	# Steer smoothly along the curved 180m Glacier Canyon corridor centerline waypoints
	# for Boss Kravn AND all Ice Cave Heavy Juggernauts (prevents wall-corner wedging!).
	if boss_corridor_waypoints.is_empty():
		return target_pos
	# If drifted far toward a concave canyon wall (>4.2m off centerline), pull cleanly back toward center!
	var center_pt: Vector3 = _nearest_corridor_center_point()
	var off_center: float = Vector2(global_position.x - center_pt.x, global_position.z - center_pt.z).length()
	var flat_d: float = Vector2(target_pos.x - global_position.x, target_pos.z - global_position.z).length()
	if flat_d <= 12.0 and off_center <= 4.6:
		return target_pos
	var my_proj: float = _boss_cave_exit_proj(global_position)
	var tgt_proj: float = _boss_cave_exit_proj(target_pos)
	var going_out: bool = (tgt_proj > my_proj)
	var best_wp: Vector3 = target_pos
	var best_gap: float = 9999.0
	for wp in boss_corridor_waypoints:
		var wp_proj: float = _boss_cave_exit_proj(wp)
		if going_out:
			if wp_proj > my_proj + 4.5 and wp_proj < tgt_proj - 3.0:
				var gap: float = wp_proj - my_proj
				if gap < best_gap:
					best_gap = gap
					best_wp = wp
		else:
			if wp_proj < my_proj - 4.5 and wp_proj > tgt_proj + 3.0:
				var gap: float = my_proj - wp_proj
				if gap < best_gap:
					best_gap = gap
					best_wp = wp
	if off_center > 4.6 and best_wp == target_pos:
		return center_pt
	return best_wp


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
			if prev in [State.GUARD, State.PATROL]:
				AudioManager.play_sfx_3d("enemies/udam_suspicious", global_position, -2.5, 0.10, 36.0, 1.40)
			_play_anim(_idle_anim(), false, 0.16)
		State.INVESTIGATE:
			stuck_check_timer = 0.0
			stuck_anchor_pos = global_position
			_play_anim(_walk_anim(), false, 0.16)
		State.ALERT_CALL:
			alarm_emitted_in_call = false
			AudioManager.play_sfx_3d("enemies/udam_alert_call", global_position, 1.0 if not is_boss else 2.5, 0.08, 64.0, 0.65)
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
	if night_torch_root != null:
		night_torch_root.visible = false
	if night_torch_light != null:
		night_torch_light.visible = false
	if boss_aura_light != null:
		boss_aura_light.visible = false
	_clear_boss_shockwaves()
	boss_charge_stage = 0
	boss_rage_guard_timer = 0.0
	boss_vulnerable_timer = 0.0
	boss_alert_banner = ""
	boss_alert_banner_timer = 0.0
	is_night_torch_lit = false
	AudioManager.play_sfx_3d("enemies/udam_death", global_position, 0.0 if not is_boss else 2.0, 0.10, 50.0, 0.22)
	_play_anim("Death", true, 0.10)
	if is_boss and main != null:
		if main.has_method("show_toast"):
			main.call("show_toast", "WARLORD KRAVN DEFEATED", Color(1.0, 0.90, 0.42))
		if main.has_method("on_boss_defeated"):
			main.call("on_boss_defeated", global_position)
	# Disable body collision so dead bodies never block Glacier Cave doorways;
	# stuck spears/knives are picked up via proximity check so they remain lootable!
	collision_layer = 0
	collision_mask = 1
	for ch in get_children():
		if ch is CollisionShape3D:
			(ch as CollisionShape3D).set_deferred("disabled", true)
	if game_flow != null and game_flow.has_method("unregister_enemy"):
		game_flow.call("unregister_enemy", self)
	# Far Cry Primal corpse looting: no giant stone popping out on lethal spear impact!
	# Player retrieves stuck spear first, then presses [E] Loot to collect materials.
	set_meta("corpse_looted", false)
	corpse_discovered_by_allies = false
	loot_dropped = true
	enemy_died.emit(self)
	if is_outpost_boss and game_flow != null and outpost != null and is_instance_valid(outpost) and game_flow.has_method("notify_warlord_defeated"):
		game_flow.call("notify_warlord_defeated", String(outpost.get("outpost_id")), false)

	# Squad Alert & Search: when an Udam is killed (especially by thrown knife/spear/melee),
	# nearby allies & camp squadmates become alert and actively SEARCH the area (without psychic lock)!
	if last_hit_weapon_kind != "drown":
		if game_flow != null and game_flow.has_method("emit_noise"):
			var search_r: float = 11.0 if last_hit_weapon_kind == "takedown" else 36.0
			game_flow.call("emit_noise", global_position, search_r, self, "ally_killed")
		if outpost != null and is_instance_valid(outpost) and last_hit_weapon_kind != "takedown":
			var op_enemies: Variant = outpost.get("enemies")
			if op_enemies is Array:
				for mate in op_enemies:
					if mate != self and is_instance_valid(mate) and not bool(mate.get_meta("is_dead", false)):
						if global_position.distance_to((mate as Node3D).global_position) <= 56.0:
							if mate.has_method("trigger_squad_search"):
								mate.call("trigger_squad_search", global_position, "KROK ALERTED — SEARCHING THE AREA")


func trigger_squad_search(death_pos: Vector3, toast_msg: String = "KROK ALERTED — SEARCHING THE AREA") -> void:
	if state == State.DEAD:
		return
	if state in [State.ALERT_CALL, State.CHASE, State.FLANK_CIRCLE, State.ATTACK]:
		return
	_set_lod_culled(false)
	search_origin_pos = death_pos
	var ang: float = randf_range(0.0, TAU)
	var rad: float = randf_range(1.6, 5.8)
	var raw_xz := Vector2(death_pos.x + cos(ang) * rad, death_pos.z + sin(ang) * rad)
	if main != null and main.has_method("_find_clear_ground_point"):
		investigate_pos = main.call("_find_clear_ground_point", raw_xz, death_pos.y, 1.3)
	else:
		investigate_pos = Vector3(raw_xz.x, death_pos.y, raw_xz.y)
	suspicion = maxf(suspicion, 78.0)
	search_duration = 8.5
	search_sweeps_left = 1
	search_fast = true
	_enter_state(State.INVESTIGATE)
	if game_flow != null and game_flow.has_method("notify_squad_search_alert"):
		game_flow.call("notify_squad_search_alert", toast_msg)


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
	# Ignore ambient/alarm calls while cleanly retreating home past leash boundary (prevents ?? / ! loop!)
	if is_leashing_home and global_position.distance_to(home_pos) > leash_radius * 0.75:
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

	if kind == "ally_killed" or kind == "body_found":
		var msg: String = "BODY FOUND — KROK SEARCHING!" if kind == "body_found" else "KROK ALERTED — SEARCHING THE AREA"
		trigger_squad_search(pos, msg)
		return

	if kind == "pebble":
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]:
			investigate_pos = pos
			search_origin_pos = pos
			search_duration = 4.2
			search_sweeps_left = 0
			search_fast = false
			suspicion = maxf(suspicion, 58.0)
			_enter_state(State.INVESTIGATE)
		return

	if kind == "combat_impact":
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]:
			investigate_pos = pos
			search_origin_pos = pos
			search_duration = 6.5
			search_sweeps_left = 1
			search_fast = true
			suspicion = clampf(maxf(suspicion + 46.0, 68.0), 0.0, 88.0)
			_enter_state(State.INVESTIGATE)
		return

	if kind.begins_with("footstep"):
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS]:
			if "crouch" in kind:
				return
			var is_loud: bool = ("sprint" in kind or "land" in kind)
			if is_loud and d > 9.0:
				return
			if (not is_loud) and d > 4.2:
				return
			var gain: float = 15.0 if is_loud else 6.5
			suspicion = minf(100.0, suspicion + gain)
			investigate_pos = pos
			if suspicion >= 64.0:
				_enter_state(State.INVESTIGATE)
			elif suspicion >= 24.0 and state in [State.GUARD, State.PATROL]:
				_enter_state(State.SUSPICIOUS)


func _has_line_of_sight(tgt: Node3D) -> bool:
	if tgt == null or not is_instance_valid(tgt):
		return false
	var space := get_world_3d().direct_space_state
	var eye_pos: Vector3 = global_position + Vector3(0.0, 1.56 * visual_scale, 0.0)
	var tgt_y: float = 1.05
	var st: int = 0
	if tgt == player:
		st = int(player.get("stance"))
		tgt_y = 0.36 if st == 2 else (0.78 if st == 1 else 1.25)

	# Exclude self + fellow squadmates so allies lined up in narrow corridors (e.g. Glacier Canyon) never blind each other!
	var excl: Array[RID] = [get_rid()]
	for ally in get_tree().get_nodes_in_group("demo_enemies"):
		if ally != self and ally != tgt and ally is CollisionObject3D and is_instance_valid(ally):
			excl.append((ally as CollisionObject3D).get_rid())

	var tgt_pos: Vector3 = tgt.global_position + Vector3(0.0, tgt_y, 0.0)
	if _los_ray_clear(space, eye_pos, tgt_pos, tgt, excl):
		return true
	# If standing player's torso is clipped by a waist-high snow crest/boulder/stag skull, check head/shoulders too!
	if tgt == player and st == 0:
		var head_pos: Vector3 = tgt.global_position + Vector3(0.0, 1.66, 0.0)
		if _los_ray_clear(space, eye_pos + Vector3(0.0, 0.14, 0.0), head_pos, tgt, excl):
			return true
	return false


func _los_ray_clear(space: PhysicsDirectSpaceState3D, from_p: Vector3, to_p: Vector3, tgt: Node3D, excl: Array[RID]) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from_p, to_p)
	q.exclude = excl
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

	if leash_reaggro_cd > 0.0:
		leash_reaggro_cd = maxf(0.0, leash_reaggro_cd - delta)
	if is_leashing_home:
		var cur_home_d: float = global_position.distance_to(home_pos)
		if cur_home_d > leash_radius * 0.72 or leash_reaggro_cd > 0.0:
			can_see_target = false
			suspicion = 0.0
			return
		is_leashing_home = false

	# All Krok Outposts, Ice Cave Citadel Juggernauts & Boss Kravn are ALWAYS hostile to the exiled hero!
	# (Never leave guards stuck flashing ?? if player sneaks past the 2 opening Cave Guards.)
	var is_tribe_enemy: bool = true
	if game_flow != null and "tribe_hostile" in game_flow:
		is_tribe_enemy = bool(game_flow.get("tribe_hostile"))
	if not is_tribe_enemy and not is_cave_guard and eval_tgt == player:
		# Entering any Krok Outpost or approaching any Ice Cave enemy/Boss immediately marks hero as Enemy of the Tribe!
		var in_hostile_camp: bool = is_boss or is_elite_tanker or (outpost != null and is_instance_valid(outpost))
		if not in_hostile_camp and target_node == null:
			# Only non-outpost wandering patrols wait briefly during the cave stealth opening
			var d_cave_p: float = Vector2(player.global_position.x - (-278.8), player.global_position.z - 59.3).length()
			if d_cave_p < 55.0:
				can_see_target = false
				suspicion = 0.0
				return
		is_tribe_enemy = true
		if game_flow != null and game_flow.has_method("mark_tribe_hostile"):
			game_flow.call("mark_tribe_hostile", false)

	var to_t: Vector3 = eval_tgt.global_position - global_position
	var flat_to := Vector3(to_t.x, 0.0, to_t.z)
	var dist: float = flat_to.length()

	var night_f: float = float(main.get("cur_night_factor")) if main != null else 0.0
	var torch_lit: bool = (eval_tgt == player and player.has_method("is_torch_lit") and bool(player.call("is_torch_lit")))
	var in_stealth_grass: bool = (eval_tgt == player and bool(player.get_meta("in_stealth_cover", false)))
	var stance_id: int = int(player.get("stance")) if eval_tgt == player else 0
	var in_combat: bool = state in [State.ALERT_CALL, State.CHASE, State.FLANK_CIRCLE, State.ATTACK]
	var in_search: bool = state in [State.SUSPICIOUS, State.INVESTIGATE]

	var vis_range: float
	if in_combat:
		# Once actively fighting, keep tracking target across long open corridors (Glacier Canyon / Ice Cave)!
		# Never randomly lose sight at 21m or when player crouches in the open!
		vis_range = BOSS_COMBAT_VISION_RANGE if is_boss else COMBAT_VISION_RANGE
		if in_stealth_grass and dist > 22.0:
			vis_range = 22.0
	elif in_search:
		# Alerted/searching soldiers actively scan further so backing away slightly never leaves them stuck on '??'!
		vis_range = lerpf(SEARCH_VISION_RANGE_DAY, SEARCH_VISION_RANGE_NIGHT + (3.5 if is_night_torch_lit else 0.0), night_f)
		if torch_lit:
			vis_range = maxf(vis_range, 34.0)
		elif in_stealth_grass:
			vis_range = minf(vis_range, 9.5)
		elif stance_id == 2:
			vis_range *= 0.68
		elif stance_id == 1:
			vis_range *= 0.86
	else:
		vis_range = lerpf(VISION_RANGE_DAY, VISION_RANGE_NIGHT + (3.0 if is_night_torch_lit else 0.0), night_f)
		if torch_lit:
			vis_range = maxf(vis_range, 23.5)
		elif in_stealth_grass:
			vis_range = minf(vis_range, 7.5)
		elif stance_id == 2:
			vis_range *= 0.62
		elif stance_id == 1:
			vis_range *= 0.78

	# Hardcore / Ironman mode: Krok soldiers spot the player 22% further away!
	if game_flow != null and game_flow.has_method("is_hardcore_rules") and bool(game_flow.call("is_hardcore_rules")):
		vis_range *= 1.22

	# Once player becomes Enemy of the Udam Tribe, ALL outposts & war parties hunt more aggressively!
	if eval_tgt == player and is_tribe_enemy and not is_cave_guard and not in_combat:
		vis_range *= 1.15

	var forward: Vector3 = global_transform.basis.z.normalized()
	var dir_n: Vector3 = flat_to.normalized() if dist > 0.01 else forward
	var in_cone: bool = (forward.dot(dir_n) >= (0.30 if in_search else VISION_FOV_DOT))
	# Only standing brush-past triggers close back-sense; crouch/prone can sneak cleanly behind for [F] Takedown!
	var close_sense: bool = (dist <= CLOSE_PROXIMITY_R and stance_id == 0 and not in_stealth_grass)

	# Final Boss cave confrontation: approaching Boss inside his cave triggers immediate aggro (no goofy '?' hesitation)!
	if is_boss and eval_tgt == player and not p_dead and not in_combat and not boss_returning_to_cave:
		if _is_pos_inside_boss_arena(eval_tgt.global_position, 6.5) and dist <= 32.0 and _has_line_of_sight(eval_tgt):
			force_alert_on(eval_tgt)
			return

	los_check_timer -= delta
	if los_check_timer <= 0.0:
		los_check_timer = 0.24 if OS.has_feature("web") else 0.14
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
		# Also spot nearby fallen comrades (Corpse Discovery -> rally squad to search!)
		if target_node == null and state in [State.GUARD, State.PATROL, State.SUSPICIOUS]:
			var dead_ally := _find_unnoticed_dead_ally(15.0, forward)
			if dead_ally != null:
				dead_ally.set("corpse_discovered_by_allies", true)
				if game_flow != null and game_flow.has_method("emit_noise"):
					game_flow.call("emit_noise", dead_ally.global_position, 30.0, self, "body_found")
				trigger_squad_search(dead_ally.global_position, "BODY FOUND — KROK SEARCHING!")
		if dist <= vis_range and (in_cone or close_sense or in_combat):
			can_see_target = _has_line_of_sight(eval_tgt)
		else:
			can_see_target = false

	# Final Boss NEVER loses tracking while player is still inside the Ice Cave OR Glacier Canyon up to Outer Arch Gate!
	if is_boss and in_combat and eval_tgt == player and _is_pos_inside_boss_arena(eval_tgt.global_position, 6.5):
		time_since_seen = 0.0
		last_known_pos = eval_tgt.global_position

	if can_see_target:
		time_since_seen = 0.0
		last_known_pos = eval_tgt.global_position
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS, State.INVESTIGATE]:
			var dist_factor: float = clampf(1.0 - (dist / maxf(vis_range, 1.0)), 0.12, 1.0)
			var base_rate: float = lerpf(12.0, 56.0, dist_factor * dist_factor)
			if in_search or is_elite_tanker or is_boss:
				base_rate *= 1.65
			elif eval_tgt == player and is_tribe_enemy and not is_cave_guard:
				base_rate *= 1.35
			var stealth_mult: float = 1.0
			if torch_lit:
				stealth_mult = 1.35
			elif in_stealth_grass:
				stealth_mult = 0.16
			elif stance_id == 2:
				stealth_mult = 0.34
			elif stance_id == 1:
				stealth_mult = 0.54
			suspicion = minf(100.0, suspicion + base_rate * stealth_mult * delta)
			investigate_pos = eval_tgt.global_position

			if suspicion >= 100.0:
				target_node = eval_tgt
				_enter_state(State.CHASE if is_boss else State.ALERT_CALL)
			elif suspicion >= 64.0 and state != State.INVESTIGATE:
				_enter_state(State.INVESTIGATE)
			elif suspicion >= 24.0 and state in [State.GUARD, State.PATROL]:
				_enter_state(State.SUSPICIOUS)
	if not can_see_target:
		if not (is_boss and in_combat and eval_tgt == player and _is_pos_inside_boss_arena(eval_tgt.global_position, 6.5)):
			time_since_seen += delta
		if state in [State.GUARD, State.PATROL, State.SUSPICIOUS]:
			suspicion = maxf(0.0, suspicion - 28.0 * delta)
		elif state == State.INVESTIGATE and state_timer > 1.8:
			suspicion = maxf(0.0, suspicion - 15.0 * delta)


func _find_unnoticed_dead_ally(max_dist: float, forward: Vector3) -> Node3D:
	var max_d2: float = max_dist * max_dist
	for node in get_tree().get_nodes_in_group("demo_enemies"):
		if node == self or not (node is Node3D) or not is_instance_valid(node):
			continue
		var en := node as Node3D
		if not bool(en.get_meta("is_dead", false)):
			continue
		if bool(en.get("corpse_discovered_by_allies")):
			continue
		var diff: Vector3 = en.global_position - global_position
		var flat := Vector3(diff.x, 0.0, diff.z)
		var d2: float = flat.length_squared()
		if d2 > max_d2 or d2 < 0.01:
			continue
		if forward.dot(flat.normalized()) >= 0.40 and _has_line_of_sight(en):
			return en
	return null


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
		if bool((pn as Node3D).get_meta("krok_ally", false)):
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
	elif is_boss and boss_returning_to_cave:
		alert_label.visible = false
	elif suspicion >= 20.0 or state in [State.SUSPICIOUS, State.INVESTIGATE]:
		alert_label.visible = true
		alert_label.text = "??" if suspicion >= 64.0 else "?"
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
	if flat.length_squared() < 0.01:
		return
	var target_yaw: float = atan2(flat.x, flat.z)
	var diff: float = angle_difference(rotation.y, target_yaw)
	# Cap angular velocity so heavy Tankers & Boss never snap/spin violently when player hugs their face!
	var max_deg_s: float = turn_rate * (26.0 if (enemy_class == "tanker" or is_boss) else 34.0)
	var max_step: float = deg_to_rad(max_deg_s) * delta
	var smooth_step: float = diff * clampf(turn_rate * delta, 0.0, 1.0)
	rotation.y += clampf(smooth_step, -max_step, max_step)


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
	var d_len: float = desired_flat.length()
	if d_len < 0.02:
		return Vector3.ZERO
	var base_dir: Vector3 = desired_flat / d_len
	# Very close to goal/player -> skip ray-feeler thrashing that makes Tankers spin in circles!
	if d_len < 1.85:
		return base_dir
	# Apply smooth hut/tent/pyre circle avoidance before feeler scoring!
	var hut_bias: Vector3 = _compute_hut_avoidance_bias(base_dir)
	if hut_bias.length_squared() > 0.001:
		base_dir = (base_dir + hut_bias).normalized()
	# If recovering from wall-stuck, commit smoothly to one side to clear concave walls/huts!
	if wall_slide_timer > 0.0:
		base_dir = base_dir.rotated(Vector3.UP, deg_to_rad(68.0 * wall_slide_sign))

	# On WebGL, throttle multi-ray steering to every 2nd tick when >10m from player to slash WASM CPU load!
	var is_web_st: bool = OS.has_feature("web")
	if is_web_st and smoothed_steer_dir.length_squared() > 0.25 and wall_slide_timer <= 0.0:
		web_steer_tick += 1
		var p_far: bool = (player == null) or (global_position.distance_squared_to(player.global_position) > 100.0)
		if p_far and (web_steer_tick % 2) != 0:
			return smoothed_steer_dir.lerp(base_dir, 0.35).normalized()

	var space := get_world_3d().direct_space_state
	var origin: Vector3 = global_position + Vector3(0.0, 1.08 * visual_scale, 0.0)
	var excl: Array[RID] = [get_rid()]
	if player != null and is_instance_valid(player):
		excl.append(player.get_rid())
	for sib in get_tree().get_nodes_in_group("demo_enemies"):
		if sib != self and sib is CollisionObject3D:
			# Only exclude nearby enemies within 10m (avoids building 144-RID array every physics tick!)
			if global_position.distance_squared_to((sib as Node3D).global_position) <= 100.0:
				excl.append((sib as CollisionObject3D).get_rid())

	var angles_deg: Array = [0.0, 36.0, -36.0, 82.0, -82.0] if is_web_st else [0.0, 28.0, -28.0, 56.0, -56.0, 88.0, -88.0, 118.0, -118.0]
	var best_dir: Vector3 = base_dir
	var best_score: float = -999.0
	var prev_steer: Vector3 = smoothed_steer_dir if smoothed_steer_dir.length_squared() > 0.01 else base_dir

	for deg in angles_deg:
		var cand: Vector3 = base_dir.rotated(Vector3.UP, deg_to_rad(float(deg)))
		# Hysteresis bonus toward previous steering direction prevents rapid left/right twitching!
		var score: float = cand.dot(base_dir) * 2.0 + cand.dot(prev_steer) * 0.35
		# Slight upward ray tilt (+0.28m over 2.5m) prevents uphill canyon slopes from tripping obstacle avoidance!
		var ray_end: Vector3 = origin + cand * 2.50 + Vector3(0.0, 0.28, 0.0)
		var q := PhysicsRayQueryParameters3D.create(origin, ray_end)
		q.collision_mask = 1  # Match enemy physics layer (ignore Layer 2 overhangs that caused phantom spins!)
		q.exclude = excl
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var d_obs: float = origin.distance_to(hit["position"])
			score -= (2.7 - d_obs) * 2.5
		# Avoid deep rivers/lakes (check real water depth vs standing height so dry riverbanks are walkable!)
		if main != null and main.has_method("get_water_depth_at"):
			var probe := global_position + cand * 2.5
			var wd: float = float(main.call("get_water_depth_at", probe.x, probe.z, global_position.y))
			if wd > 0.75:
				score -= 4.0
		elif main != null and main.has_method("get_water_info"):
			var probe := global_position + cand * 2.5
			var wi: Dictionary = main.call("get_water_info", probe)
			if float(wi["y"]) > -900.0 and (float(wi["y"]) - global_position.y) > 0.75:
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
	if dist < 0.58:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		return dist

	if wall_slide_timer > 0.0:
		wall_slide_timer = maxf(0.0, wall_slide_timer - delta)
		if not boss_corridor_waypoints.is_empty():
			# In Glacier Canyon, pull straight back toward the open snow corridor centerline instead of sliding into wall teeth!
			var center_rec: Vector3 = _nearest_corridor_center_point()
			var to_c := Vector3(center_rec.x - global_position.x, 0.0, center_rec.z - global_position.z)
			if to_c.length_squared() > 0.25:
				flat = (to_c.normalized() * 0.72 + flat.normalized() * 0.28) * dist
	chase_stuck_timer += delta
	if chase_stuck_timer >= 0.55:
		chase_stuck_timer = 0.0
		var moved_flat: float = Vector2(global_position.x - chase_stuck_anchor.x, global_position.z - chase_stuck_anchor.z).length()
		if moved_flat < 0.30 and speed > 1.0:
			wall_slide_timer = 1.15
			wall_slide_sign = -wall_slide_sign
		chase_stuck_anchor = global_position

	var raw_steered: Vector3 = _compute_steered_dir(flat)
	if smoothed_steer_dir.length_squared() < 0.01:
		smoothed_steer_dir = raw_steered
	else:
		smoothed_steer_dir = smoothed_steer_dir.lerp(raw_steered, clampf(9.5 * delta, 0.0, 1.0))
		if smoothed_steer_dir.length_squared() > 0.0004:
			smoothed_steer_dir = smoothed_steer_dir.normalized()
		else:
			smoothed_steer_dir = raw_steered
	var steered: Vector3 = smoothed_steer_dir
	_face_direction(steered, turn_rate, delta)
	velocity.x = lerpf(velocity.x, steered.x * speed, clampf(9.5 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, steered.z * speed, clampf(9.5 * delta, 0.0, 1.0))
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

	if is_boss:
		var spd_mult: float = 1.18 if boss_phase >= 3 else 1.0
		if boss_force_smash:
			boss_force_smash = false
			boss_combo_followup = false
			attack_kind = "Club_Smash"
			attack_hit_time = 0.64 / spd_mult
			attack_duration = 1.24 / spd_mult
			_set_boss_banner("SHOCKWAVE — JUMP!", 1.35)
		elif boss_mode == 1:
			if dist >= 5.5 and throw_cooldown <= 0.0:
				attack_kind = "Spear_Throw"
				attack_hit_time = 0.42 / spd_mult
				attack_duration = 0.92 / spd_mult
			else:
				attack_kind = "Spear_Thrust"
				attack_hit_time = 0.34 / spd_mult
				attack_duration = 0.80 / spd_mult
		else:
			if attack_counter % 2 == 0:
				attack_kind = "Club_Smash"
				attack_hit_time = 0.66 / spd_mult
				attack_duration = 1.28 / spd_mult
				_set_boss_banner("SHOCKWAVE — JUMP!", 1.35)
			else:
				attack_kind = "Club_Swing"
				attack_hit_time = 0.43 / spd_mult
				attack_duration = 1.00 / spd_mult
				boss_combo_followup = (boss_phase >= 3)
	elif enemy_class == "tanker":
		# Every 2nd Tanker strike is the heavy telegraphed overhead Club_Smash!
		if boss_force_smash or attack_counter % 2 == 0:
			boss_force_smash = false
			attack_kind = "Club_Smash"
			attack_hit_time = 0.72    # Frame 22/42 @ 30fps (clear wind-up!)
			attack_duration = 1.40
		else:
			attack_kind = "Club_Swing"
			attack_hit_time = 0.48    # Frame 15/34 @ 30fps
			attack_duration = 1.13
	elif weapon_kind == WeaponKind.SPEAR:
		var min_sp_r: float = 5.2 if (is_outpost_boss and captain_archetype in ["beastmaster", "pyromancer"]) else 6.8
		if dist >= min_sp_r and throw_cooldown <= 0.0:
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

	AudioManager.play_sfx_3d("enemies/udam_attack_shout", global_position, 1.5 if is_boss else -1.0, 0.12, 52.0, 0.55)
	_play_anim(attack_kind, true, 0.06)


func _execute_attack_hit() -> void:
	if target_node == null or not is_instance_valid(target_node):
		return

	# Ranged Spear Throw (Boss fires shattering Warlord Spears; Phase II+ fires a Triple Spear Fan Volley!)
	if attack_kind == "Spear_Throw":
		var is_pyro_cpt: bool = is_outpost_boss and captain_archetype == "pyromancer"
		var is_beast_cpt: bool = is_outpost_boss and captain_archetype == "beastmaster"
		if is_boss:
			throw_cooldown = 1.25 if boss_phase >= 3 else (1.55 if boss_phase >= 2 else 1.85)
		elif is_beast_cpt:
			throw_cooldown = 2.6
		elif is_pyro_cpt:
			throw_cooldown = 3.0
		else:
			throw_cooldown = 4.2
		var hand_origin: Vector3 = global_position + Vector3(0.0, 1.52 * visual_scale, 0.0) + global_transform.basis.z * (0.62 if is_boss else 0.48)
		var aim_tgt: Vector3 = target_node.global_position + Vector3(0.0, 1.12, 0.0)
		var proj_spd: float = (38.0 if boss_phase >= 3 else (35.5 if boss_phase >= 2 else 33.0)) if is_boss else (27.5 if is_beast_cpt else (26.5 if is_pyro_cpt else 22.5))
		if target_node == player:
			var st: int = int(player.get("stance"))
			aim_tgt.y = target_node.global_position.y + (0.38 if st == 2 else (0.82 if st == 1 else 1.24))
			# Smart Boss Kravn leads moving/strafing players accurately so ranged kiting is dangerous!
			if is_boss:
				var pvel_xz := Vector3(player.velocity.x, 0.0, player.velocity.z)
				var d_shot: float = Vector2(aim_tgt.x - hand_origin.x, aim_tgt.z - hand_origin.z).length()
				var t_fl: float = clampf(d_shot / maxf(proj_spd, 1.0), 0.08, 1.15)
				var lead_factor: float = 0.82 if boss_phase >= 3 else (0.74 if boss_phase >= 2 else 0.62)
				var lead_v: Vector3 = pvel_xz * t_fl * lead_factor
				if lead_v.length() > 5.2:
					lead_v = lead_v.normalized() * 5.2
				aim_tgt += lead_v
		var proj_dmg: float = (26.0 if boss_phase >= 3 else (22.0 if boss_phase >= 2 else 18.0)) if is_boss else (20.0 if is_outpost_boss else 18.0)
		if game_flow != null and game_flow.has_method("is_hardcore_rules") and bool(game_flow.call("is_hardcore_rules")):
			proj_dmg *= 1.35
		var volley_angles: Array = [0.0, -7.5, 7.5] if (is_boss and boss_phase >= 2) else [0.0]
		for yaw_off in volley_angles:
			var proj := Node3D.new()
			proj.set_script(EnemyProjectileScript)
			get_parent().add_child(proj)
			proj.call("launch", hand_origin, aim_tgt, proj_spd, proj_dmg, self, player, display_name, false, float(yaw_off), is_boss, is_pyro_cpt)
		AudioManager.play_sfx_3d("combat/throw_whoosh", hand_origin, 0.8 if is_boss else -0.5, 0.10, 48.0, 0.15)
		if game_flow != null and game_flow.has_method("emit_noise"):
			game_flow.call("emit_noise", global_position, 12.0, self, "combat_impact")
		return

	# Melee Hit Checks (distance + forward arc so player can side-step or back-step to dodge!)
	var reach: float = 2.55
	var dmg: float = 14.0
	var min_dot: float = 0.35
	var is_club_smash: bool = false
	var slam_pos := Vector3.ZERO
	if attack_kind == "Spear_Thrust":
		reach = 3.80 if is_boss else 3.05
		dmg = (28.0 if boss_phase >= 3 else (24.0 if boss_phase >= 2 else 20.0)) if is_boss else 16.0
		min_dot = 0.45
	elif attack_kind == "Club_Swing":
		reach = 4.25 if is_boss else (3.60 if is_elite_tanker else 3.35)
		dmg = (32.0 if boss_phase >= 3 else (28.0 if boss_phase >= 2 else 24.0)) if is_boss else (28.0 if is_elite_tanker else 24.0)
		min_dot = 0.10
	elif attack_kind == "Club_Smash":
		is_club_smash = true
		reach = 4.55 if is_boss else (3.90 if is_elite_tanker else 3.60)
		dmg = (44.0 if boss_phase >= 3 else (38.0 if boss_phase >= 2 else 34.0)) if is_boss else (42.0 if is_elite_tanker else 36.0)
		min_dot = 0.14
		# Ground slam dust burst + impact tremor!
		slam_pos = global_position + global_transform.basis.z * 1.45
		AudioManager.play_sfx_3d("enemies/udam_club_smash", slam_pos, 2.5 if is_boss else 0.5, 0.08, 64.0, 0.20)
		if player != null and is_instance_valid(player) and player.has_method("_spawn_env_impact_fx"):
			player.call("_spawn_env_impact_fx", slam_pos, Vector3.UP, null)
		if game_flow != null and game_flow.has_method("emit_noise"):
			game_flow.call("emit_noise", slam_pos, 18.0, self, "combat_impact")

	var to_t: Vector3 = target_node.global_position - global_position
	var flat_dist: float = Vector2(to_t.x, to_t.z).length()
	var height_diff: float = absf(to_t.y)
	var fwd: Vector3 = global_transform.basis.z.normalized()
	var dir_n: Vector3 = Vector3(to_t.x, 0.0, to_t.z).normalized() if flat_dist > 0.01 else fwd
	var melee_hit_player: bool = false

	if is_boss and game_flow != null and game_flow.has_method("get_kravn_wards_remaining"):
		var wards_atk: int = int(game_flow.call("get_kravn_wards_remaining"))
		if wards_atk > 0:
			dmg *= (1.0 + float(wards_atk) * 0.08)
	if game_flow != null and game_flow.has_method("is_hardcore_rules") and bool(game_flow.call("is_hardcore_rules")):
		dmg *= 1.35

	if flat_dist <= reach and height_diff <= 2.4 and (flat_dist <= 1.35 or fwd.dot(dir_n) >= min_dot):
		if target_node == player:
			if not bool(player.get("is_dead")):
				melee_hit_player = true
				player.call("take_damage", dmg, global_position, display_name)
				if is_club_smash:
					# Extra camera jolt for heavy Tanker slam!
					player.set("cam_punch_pitch", 0.075)
		else:
			if not bool(target_node.get_meta("is_dead", false)) and player != null:
				# Balanced tribal damage vs wild beasts (Sabertooth/Bear duels feel intense & fair!)
				var beast_dmg: float = dmg * 1.45
				player.call("_react_mob_hit", target_node, dir_n, beast_dmg, target_node.global_position + Vector3(0.0, 0.8, 0.0), -dir_n, self)

	# Spawn Boss Frost-Quake Shockwave AFTER melee check so the same slam NEVER double-hits the player!
	if is_boss and is_club_smash:
		_spawn_boss_shockwave(slam_pos, melee_hit_player)


# ==============================================================================
# MAIN PHYSICS LOOP
# ==============================================================================

func _check_water_drowning(delta: float) -> bool:
	# Mountain/cliff outpost soldiers who fall into rivers, lakes or hot springs drown automatically
	# so they never get stuck underwater or softlock outpost liberation!
	if state == State.DEAD or is_boss:
		return false
	if global_position.y < -8.0:
		_drown_in_water(global_position.y)
		return true
	if main == null or not main.has_method("get_water_info"):
		return false
	var winfo: Dictionary = main.call("get_water_info", global_position)
	var wy: float = float(winfo.get("y", -9999.0))
	if wy <= -900.0:
		water_drown_timer = 0.0
		return false
	var depth: float = wy - global_position.y
	if depth >= 1.40:
		_drown_in_water(wy)
		return true
	if depth >= 0.85:
		water_drown_timer += delta
		if water_drown_timer >= 0.65:
			_drown_in_water(wy)
			return true
	else:
		water_drown_timer = maxf(0.0, water_drown_timer - delta * 2.0)
	return false


func _drown_in_water(water_y: float) -> void:
	if state == State.DEAD:
		return
	water_drown_timer = 0.0
	hp = 0.0
	set_meta("hp", 0.0)
	set_meta("is_dead", true)
	last_hit_weapon_kind = "drown"
	AudioManager.play_sfx_3d("player/water_dive", Vector3(global_position.x, water_y, global_position.z), 0.5, 0.08, 60.0, 0.25)
	var hp_bar := get_node_or_null("MobHPBar")
	if hp_bar is Node3D:
		(hp_bar as Node3D).visible = false
	if player != null and is_instance_valid(player) and main != null and main.has_method("show_toast"):
		if global_position.distance_to(player.global_position) <= 95.0:
			main.call("show_toast", "%s DROWNED IN WATER" % display_name.to_upper(), Color(0.56, 0.88, 1.0))
	_enter_state(State.DEAD)


func _physics_process(delta: float) -> void:
	if state == State.DEAD or is_takedown_locked:
		return

	# Respect manual [Y] animation preview pause!
	if game_flow != null and game_flow.has_method("is_ai_paused") and bool(game_flow.call("is_ai_paused")):
		return

	# Even if LOD-sleeping, drown immediately if an enemy fell off a cliff into water!
	if global_position.y < 14.0 and _check_water_drowning(delta):
		return

	var d2_player: float = 999999.0
	if player != null and is_instance_valid(player):
		var dx: float = global_position.x - player.global_position.x
		var dz: float = global_position.z - player.global_position.z
		d2_player = dx * dx + dz * dz

	# True Distance LOD + Animation/Visibility Sleep Culling:
	# Stops Skeleton3D skinning, AnimationPlayer & shadow draw calls for distant camps!
	# (Keep injured Boss awake while regenerating back to full HP after player disengages!)
	if state in [State.GUARD, State.PATROL] and target_node == null and (not boss_returning_to_cave) and (not (is_boss and hp < max_hp)) and player != null and is_instance_valid(player):
		if is_lod_culled:
			if d2_player <= AI_VIS_WAKE_DIST * AI_VIS_WAKE_DIST:
				_set_lod_culled(false)
			else:
				lod_sleep_timer -= delta
				if lod_sleep_timer > 0.0:
					return
				lod_sleep_timer = 0.45
				return
		elif d2_player > AI_VIS_SLEEP_DIST * AI_VIS_SLEEP_DIST:
			_set_lod_culled(true)
			lod_sleep_timer = 0.45
			return
		_update_night_torch(delta, d2_player)
		if d2_player > AI_ACTIVE_DIST * AI_ACTIVE_DIST:
			lod_sleep_timer -= delta
			if lod_sleep_timer > 0.0:
				return
			lod_sleep_timer = 0.35
			# Switch distant-but-visible guards to Idle so they never moonwalk in place!
			if cur_anim_name != _idle_anim():
				_play_anim(_idle_anim(), false, 0.25)
			if alert_label != null and alert_label.visible:
				alert_label.visible = false
			return
		lod_sleep_timer = 0.0
	else:
		if is_lod_culled:
			_set_lod_culled(false)
		_update_night_torch(delta, d2_player)

	state_timer += delta
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	throw_cooldown = maxf(0.0, throw_cooldown - delta)
	if boss_stagger_cd > 0.0:
		boss_stagger_cd = maxf(0.0, boss_stagger_cd - delta)
	if boss_switch_cd > 0.0:
		boss_switch_cd = maxf(0.0, boss_switch_cd - delta)
	if boss_dodge_cd > 0.0:
		boss_dodge_cd = maxf(0.0, boss_dodge_cd - delta)
	if is_boss or is_outpost_boss:
		if captain_hound_rally_cd > 0.0:
			captain_hound_rally_cd = maxf(0.0, captain_hound_rally_cd - delta)
		if is_outpost_boss and captain_archetype == "beastmaster" and state in [State.CHASE, State.FLANK_CIRCLE, State.ATTACK] and target_node != null and is_instance_valid(target_node) and captain_hound_rally_cd <= 0.0:
			captain_hound_rally_cd = 12.0
			if main != null:
				var wd_z: Variant = main.get("wildlife_director")
				if wd_z != null and wd_z.has_method("rally_zug_hounds"):
					var r_cnt: int = int(wd_z.call("rally_zug_hounds", target_node, global_position))
					if r_cnt > 0:
						AudioManager.play_sfx_3d("enemies/udam_alert_call", global_position, 2.0, 0.12, 68.0, 0.30)
						_set_boss_banner("ZUG UNLEASHED HIS WAR HOUNDS!", 2.4)
		if boss_rage_guard_timer > 0.0:
			boss_rage_guard_timer = maxf(0.0, boss_rage_guard_timer - delta)
		if boss_vulnerable_timer > 0.0:
			boss_vulnerable_timer = maxf(0.0, boss_vulnerable_timer - delta)
		if boss_charge_cd > 0.0 and boss_charge_stage == 0:
			boss_charge_cd = maxf(0.0, boss_charge_cd - delta)
		if boss_alert_banner_timer > 0.0:
			boss_alert_banner_timer = maxf(0.0, boss_alert_banner_timer - delta)
			if boss_alert_banner_timer <= 0.0:
				boss_alert_banner = ""
		if is_boss:
			_update_boss_shockwaves(delta)
	if boss_aura_light != null:
		boss_aura_light.visible = (not is_lod_culled) and (d2_player <= 54.0 * 54.0)
		if boss_aura_light.visible:
			if boss_charge_stage == 1 or boss_charge_stage == 2:
				boss_aura_light.light_color = Color(1.0, 0.18, 0.08)
				boss_aura_light.light_energy = 4.2
			elif boss_rage_guard_timer > 0.0:
				boss_aura_light.light_color = Color(0.36, 0.85, 1.0)
				boss_aura_light.light_energy = 3.4
			elif boss_phase >= 3:
				boss_aura_light.light_color = Color(1.0, 0.22, 0.10)
				boss_aura_light.light_energy = 2.6 + 0.6 * sin(state_timer * 8.0)
			elif boss_phase >= 2:
				boss_aura_light.light_color = Color(1.0, 0.34, 0.12)
				boss_aura_light.light_energy = 2.1
			else:
				boss_aura_light.light_color = Color(1.0, 0.42, 0.18)
				boss_aura_light.light_energy = 1.5

	# Boss Bull-Rush Charge Slam execution (Final Boss Phase II+ AND Shield-Breaker Captain Krag!)
	if (is_boss or (is_outpost_boss and captain_archetype == "shield_breaker")) and boss_charge_stage > 0:
		if _process_boss_charge_slam(delta):
			return

	# Smart Boss Kravn actively detects & sidestep-dodges incoming player thrown spears/knives!
	if is_boss and boss_dodge_timer <= 0.0:
		_try_trigger_boss_dodge()
	if is_boss and boss_dodge_timer > 0.0:
		boss_dodge_timer = maxf(0.0, boss_dodge_timer - delta)
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		else:
			velocity.y = minf(velocity.y, 0.0)
		var dodge_spd: float = lerpf(4.8, 9.2 if boss_enraged else 8.4, clampf(boss_dodge_timer / 0.36, 0.0, 1.0))
		velocity.x = boss_dodge_dir.x * dodge_spd
		velocity.z = boss_dodge_dir.z * dodge_spd
		if player != null and is_instance_valid(player):
			_face_direction(player.global_position - global_position, 8.0, delta)
		if model_holder != null:
			model_holder.rotation.z = lerpf(model_holder.rotation.z, deg_to_rad(14.0 * boss_dodge_sign), clampf(14.0 * delta, 0.0, 1.0))
		_play_anim(_run_anim(), false, 0.08)
		move_and_slide()
		_enforce_corridor_safe_bounds()
		set_meta("base_y", global_position.y)
		return
	elif is_boss and model_holder != null and absf(model_holder.rotation.z) > 0.002:
		model_holder.rotation.z = lerpf(model_holder.rotation.z, 0.0, clampf(12.0 * delta, 0.0, 1.0))

	_update_perception(delta)
	_update_alert_indicator()

	# Water drowning check (also catches hot springs at higher elevation!)
	if _check_water_drowning(delta):
		return

	# Burn DoT tick (Fire Spear / Fire Torch)
	if burn_timer > 0.0 and state != State.DEAD:
		burn_timer = maxf(0.0, burn_timer - delta)
		burn_tick_cd -= delta
		if burn_tick_cd <= 0.0:
			burn_tick_cd = 1.0
			var b_dmg: float = 8.0 if not is_boss else 10.0
			hp = maxf(0.0, hp - b_dmg)
			set_meta("hp", hp)
			if player != null and player.has_method("_update_mob_hp_bar"):
				player.call("_update_mob_hp_bar", self)
			if hp <= 0.0:
				set_meta("is_dead", true)
				_enter_state(State.DEAD)
				return

	# War-Horn Scout telegraph & reinforcement call (3.2s window to kill or stagger!)
	if is_war_horn_scout and not war_horn_called and state != State.DEAD:
		if war_horn_windup > 0.0:
			war_horn_windup -= delta
			velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
			if target_node != null and is_instance_valid(target_node):
				_face_direction(target_node.global_position - global_position, 6.0, delta)
			_play_anim(_idle_anim(), false, 0.12)
			move_and_slide()
			if war_horn_windup <= 0.0:
				war_horn_called = true
				AudioManager.play_sfx_3d("enemies/udam_alert_call", global_position, 3.0, 0.05, 85.0, 0.4)
				if outpost != null and is_instance_valid(outpost) and outpost.has_method("spawn_scout_reinforcements"):
					outpost.call("spawn_scout_reinforcements", self, target_node if target_node != null else player)
			return
		elif state == State.CHASE and target_node == player and outpost != null and is_instance_valid(outpost) and not bool(outpost.get("war_horn_used")):
			var is_bork: bool = (is_outpost_boss and captain_archetype == "horn_chieftain")
			war_horn_windup = 2.1 if is_bork else 3.2
			AudioManager.play_sfx_3d("enemies/udam_alert_call", global_position, 2.5 if is_bork else 2.0, 0.06, 78.0, 0.4)
			if is_bork:
				_set_boss_banner("CALLING THE NIGHT SHIFT — STAGGER HIM!", 2.2)
			if main != null and main.has_method("show_toast"):
				var hmsg: String = "BORK SOUNDING SHIFT HORN — STOP HIM!" if is_bork else "KROK HORN SCOUT CALLING REINFORCEMENTS — STOP HIM!"
				main.call("show_toast", hmsg, Color(1.0, 0.72, 0.22))
			return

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

	# Anti-cheese Warlord Resolve: if player flees outside the Glacier Arch Gate, Boss recovers HP!
	if is_boss and hp < max_hp and target_node == null and state in [State.GUARD, State.PATROL]:
		var p_outside: bool = (player == null or not is_instance_valid(player)) or (not _is_pos_inside_boss_arena(player.global_position, 6.5))
		if boss_returning_to_cave or p_outside:
			_tick_boss_disengage_regen(delta)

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
			if is_boss and boss_returning_to_cave:
				var ret_goal: Vector3 = _boss_guided_goal(home_pos)
				_move_toward_point(ret_goal, _run_speed() * 0.72, delta, 7.0)
				_play_anim(_walk_anim(), false, 0.18)
				if Vector2(home_pos.x - global_position.x, home_pos.z - global_position.z).length() <= 3.0:
					boss_returning_to_cave = false
					_enter_state(State.GUARD)
			elif is_leashing_home:
				var leash_goal: Vector3 = _boss_guided_goal(home_pos) if not boss_corridor_waypoints.is_empty() else home_pos
				var d_home_ret: float = _move_toward_point(leash_goal, _walk_speed() * 1.35, delta, 6.5)
				_play_anim(_walk_anim(), false, 0.18)
				var stop_r: float = minf(leash_radius * 0.60, 26.0) if not patrol_points.is_empty() else 5.0
				if d_home_ret <= stop_r:
					is_leashing_home = false
					if patrol_points.is_empty():
						_enter_state(State.GUARD)
			elif patrol_points.is_empty():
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
				var inv_spd: float = _walk_speed() * (1.48 if search_fast else 1.15)
				_move_toward_point(investigate_pos, inv_spd, delta, 7.2)
				_play_anim(_run_anim() if search_fast and dist_inv > 5.0 else _walk_anim(), false, 0.16)
				stuck_check_timer += delta
				if stuck_check_timer >= 1.5:
					stuck_check_timer = 0.0
					if global_position.distance_to(stuck_anchor_pos) < 0.20:
						investigate_pos = global_position
					stuck_anchor_pos = global_position
			else:
				# Reached sound/body spot: scan vigilantly; if searching for a killer, sweep 1 extra spot!
				velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
				velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
				var look_sweep: float = sin(state_timer * 2.5) * 1.15
				rotation.y = lerp_angle(rotation.y, rotation.y + look_sweep * delta * 2.6, 0.35)
				_play_anim(_idle_anim(), false, 0.18)
				if search_sweeps_left > 0 and state_timer >= 3.2 and not can_see_target:
					search_sweeps_left -= 1
					var ang_s: float = randf_range(0.0, TAU)
					var rad_s: float = randf_range(4.5, 9.5)
					var sw_xz := Vector2(search_origin_pos.x + cos(ang_s) * rad_s, search_origin_pos.z + sin(ang_s) * rad_s)
					if main != null and main.has_method("_find_clear_ground_point"):
						investigate_pos = main.call("_find_clear_ground_point", sw_xz, search_origin_pos.y, 1.3)
					else:
						investigate_pos = Vector3(sw_xz.x, search_origin_pos.y, sw_xz.y)
					state_timer = 0.0
					search_fast = false
				elif state_timer >= search_duration and not can_see_target:
					suspicion = 0.0
					search_fast = false
					search_sweeps_left = 0
					search_duration = 4.2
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
					main.call("show_toast", "%s SOUNDED THE ALARM!" % display_name.to_upper(), Color(1.0, 0.40, 0.26))
			if state_timer >= 0.72:
				_enter_state(State.CHASE)

		State.CHASE:
			if target_node == null or not is_instance_valid(target_node):
				_enter_state(State.PATROL if not patrol_points.is_empty() else State.GUARD)
			else:
				var home_d: float = global_position.distance_to(home_pos)
				var boss_escaped_cave: bool = false
				var boss_hold_mouth: bool = false
				if is_boss and boss_has_cave_bounds and target_node == player:
					var p_proj: float = _boss_cave_exit_proj(target_node.global_position)
					var b_proj: float = _boss_cave_exit_proj(global_position)
					if _is_pos_inside_boss_arena(target_node.global_position, 6.5):
						# Player is still anywhere inside the Ice Cave, Glacier Canyon corridor, or Outer Arch Gate!
						boss_outside_cave_timer = 0.0
					else:
						# Player crossed outside the Outer Glacier Arch Gate onto green grass!
						boss_outside_cave_timer += delta
						if p_proj > 16.0 or (p_proj > 7.5 and boss_outside_cave_timer >= 2.8):
							boss_escaped_cave = true
						elif b_proj >= 2.5:
							boss_hold_mouth = true

				if boss_escaped_cave:
					target_node = null
					suspicion = 0.0
					time_since_seen = 99.0
					boss_outside_cave_timer = 0.0
					boss_returning_to_cave = true
					boss_regen_delay = 3.5
					boss_regen_announced = false
					boss_charge_stage = 0
					_enter_state(State.PATROL)
				elif (not is_boss) and home_d > leash_radius:
					# Clean leash disengagement: walk smoothly back to patrol route with ZERO ?? / ! stutter!
					_begin_leash_return()
				elif (not is_boss) and time_since_seen > 11.0:
					investigate_pos = last_known_pos
					target_node = null
					suspicion = 45.0
					_enter_state(State.INVESTIGATE)
				else:
					var goal: Vector3 = target_node.global_position if (can_see_target or is_boss) else last_known_pos
					var dist_t: float = Vector2(goal.x - global_position.x, goal.z - global_position.z).length()
					# Smart Boss Kravn weapon choice:
					#   - Far (>= 9.0m) -> pull out Infinite War Spears & throw!
					#   - Close (<= 6.2m) -> switch back to Heavy Club & smash!
					if is_boss:
						boss_switch_timer -= delta
						if boss_mode == 0 and boss_switch_cd <= 0.0 and (dist_t >= 9.0 or boss_hold_mouth):
							_set_boss_mode(1, true)
							throw_cooldown = minf(throw_cooldown, 0.35)
						elif boss_mode == 1 and boss_switch_cd <= 0.0 and dist_t <= 6.2 and not boss_hold_mouth:
							_set_boss_mode(0, true)
						elif boss_switch_timer <= 0.0 and not boss_hold_mouth:
							if dist_t >= 7.5 and boss_mode == 0:
								_set_boss_mode(1, true)
							elif dist_t < 7.5 and boss_mode == 1:
								_set_boss_mode(0, true)
							else:
								boss_switch_timer = 4.0

					var melee_r: float = (3.85 if boss_mode == 0 else 3.35) if is_boss else (3.30 if is_elite_tanker else (3.05 if enemy_class == "tanker" else (2.75 if weapon_kind == WeaponKind.SPEAR else 2.25)))
					var standoff_r: float = melee_r * (0.86 if is_boss else 0.90)

					# Phase II+ Bull-Rush Charge Slam (Kravn & Shield-Breaker Captain Krag!)
					var can_charge_now: bool = (is_boss and boss_phase >= 2 and not boss_hold_mouth) or (is_outpost_boss and captain_archetype == "shield_breaker")
					if can_charge_now and boss_charge_cd <= 0.0 and boss_charge_stage == 0 and can_see_target and dist_t >= 8.5 and dist_t <= 19.5:
						_start_boss_charge_slam(goal)
						return

					# Spear Raider / Boss Spear-Phase infinite javelin throw!
					var can_spear_throw: bool = (is_boss and boss_mode == 1) or (not is_boss and weapon_kind == WeaponKind.SPEAR)
					var is_ranged_cpt: bool = is_outpost_boss and captain_archetype in ["beastmaster", "pyromancer"]
					var throw_min_r: float = 6.2 if is_boss else (5.5 if is_ranged_cpt else 7.2)
					var throw_max_r: float = 36.0 if is_boss else (24.0 if is_ranged_cpt else 16.5)
					if can_spear_throw and can_see_target and dist_t >= throw_min_r and dist_t <= throw_max_r and throw_cooldown <= 0.0 and attack_cooldown <= 0.0:
						_enter_state(State.ATTACK)
					elif dist_t <= melee_r and attack_cooldown <= 0.0 and can_see_target:
						var got_tok: bool = true
						if not is_boss and game_flow != null and game_flow.has_method("request_melee_token"):
							got_tok = bool(game_flow.call("request_melee_token", self))
						if got_tok:
							has_melee_token = (not is_boss)
							_enter_state(State.ATTACK)
						else:
							_enter_state(State.FLANK_CIRCLE)
					elif dist_t <= standoff_r and can_see_target:
						# Hold ground cleanly in front of player during attack_cooldown (ZERO Tanker spinning!)
						if dist_t < 1.48:
							var back_v := Vector3(global_position.x - goal.x, 0.0, global_position.z - goal.z)
							if back_v.length_squared() > 0.01:
								back_v = back_v.normalized()
								velocity.x = lerpf(velocity.x, back_v.x * _walk_speed() * 0.72, clampf(10.0 * delta, 0.0, 1.0))
								velocity.z = lerpf(velocity.z, back_v.z * _walk_speed() * 0.72, clampf(10.0 * delta, 0.0, 1.0))
						else:
							velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
							velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
						if dist_t >= 0.78:
							_face_direction(goal - global_position, 5.2, delta)
						_play_anim(_idle_anim(), false, 0.16)
					elif boss_hold_mouth:
						# Boss reached the Ice Cave entrance threshold; glare menacingly at fleeing player!
						velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
						velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
						_face_direction(goal - global_position, 7.0, delta)
						_play_anim(_idle_anim(), false, 0.16)
					elif is_boss and boss_mode == 1 and can_see_target and dist_t >= 8.5 and dist_t <= 17.5:
						# Boss circles menacingly while lining up his next Infinite War Spear throw!
						_face_direction(goal - global_position, 6.5, delta)
						var rad_v := Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z).normalized()
						var tang_v := Vector3(-rad_v.z, 0.0, rad_v.x) * flank_dir
						var st_v: Vector3 = _compute_steered_dir(tang_v)
						velocity.x = lerpf(velocity.x, st_v.x * _walk_speed() * 1.15, clampf(8.0 * delta, 0.0, 1.0))
						velocity.z = lerpf(velocity.z, st_v.z * _walk_speed() * 1.15, clampf(8.0 * delta, 0.0, 1.0))
						_play_anim(_walk_anim(), false, 0.14)
					else:
						var move_goal: Vector3 = _boss_guided_goal(goal) if (is_boss or not boss_corridor_waypoints.is_empty()) else goal
						_move_toward_point(move_goal, _run_speed(), delta, 6.8 if (enemy_class == "tanker" or is_boss) else 8.8)
						_play_anim(_run_anim(), false, 0.14)

		State.FLANK_CIRCLE:
			if target_node == null or not is_instance_valid(target_node):
				_enter_state(State.GUARD)
			elif (not is_boss) and global_position.distance_to(home_pos) > leash_radius + 4.0:
				_begin_leash_return()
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
			var cur_atk_dist: float = 99.0
			if target_node != null and is_instance_valid(target_node):
				cur_atk_dist = Vector2(target_node.global_position.x - global_position.x, target_node.global_position.z - global_position.z).length()
			# Track target smoothly during early wind-up, then lock strike direction so player can dodge!
			if attack_timer < attack_hit_time * 0.55 and target_node != null and is_instance_valid(target_node) and cur_atk_dist >= 0.78:
				_face_direction(target_node.global_position - global_position, 5.8 if (enemy_class == "tanker" or is_boss) else 7.5, delta)
			# Small forward lunge right before melee impact ONLY if not already hugging player!
			if attack_kind != "Spear_Throw" and attack_timer >= attack_hit_time - 0.16 and attack_timer <= attack_hit_time + 0.04 and cur_atk_dist > (1.95 if is_boss else 1.55):
				var fwd_lunge: Vector3 = global_transform.basis.z.normalized()
				velocity.x = fwd_lunge.x * (2.4 if enemy_class == "tanker" else 3.0)
				velocity.z = fwd_lunge.z * (2.4 if enemy_class == "tanker" else 3.0)
			if not attack_did_hit and attack_timer >= attack_hit_time:
				attack_did_hit = true
				_execute_attack_hit()
			if attack_timer >= attack_duration:
				if is_boss and boss_combo_followup and attack_kind == "Club_Swing" and target_node != null and is_instance_valid(target_node):
					var c_dist: float = Vector2(target_node.global_position.x - global_position.x, target_node.global_position.z - global_position.z).length()
					if c_dist <= 6.2:
						boss_combo_followup = false
						boss_force_smash = true
						_start_attack_sequence()
						return
				boss_combo_followup = false
				if is_boss:
					if boss_phase >= 3:
						attack_cooldown = 0.42 if boss_mode == 1 else 0.52
					elif boss_phase >= 2:
						attack_cooldown = 0.54 if boss_mode == 1 else 0.66
					else:
						attack_cooldown = 0.66 if boss_mode == 1 else 0.78
				else:
					attack_cooldown = 1.15 if enemy_class == "tanker" else (0.95 if weapon_kind == WeaponKind.SPEAR else 0.75)
				_release_token()
				_enter_state(State.CHASE)

		State.STAGGER:
			velocity.x = knockback_vel.x
			velocity.z = knockback_vel.z
			var stag_limit: float = boss_stagger_dur if is_boss else 0.56
			if state_timer >= stag_limit:
				boss_stagger_dur = 0.56
				_enter_state(State.CHASE)

	# Blend residual knockback smoothly on non-stagger states
	if state != State.STAGGER and knockback_vel.length_squared() > 0.01:
		velocity.x += knockback_vel.x * 0.35
		velocity.z += knockback_vel.z * 0.35

	move_and_slide()
	_enforce_corridor_safe_bounds()
	_sync_locomotion_anim_speed()
	# Anti-void safety net: if any enemy ever slips underneath terrain, snap cleanly back to ground!
	if global_position.y < minf(home_pos.y - 16.0, 4.0) and main != null:
		var safe_y: float = float(main.call("_ground_height_at", home_pos.x, home_pos.z, home_pos.y))
		home_pos.y = safe_y + 0.08
		global_position = home_pos
		velocity = Vector3.ZERO
		reset_physics_interpolation()
	set_meta("base_y", global_position.y)


func _try_trigger_boss_dodge() -> bool:
	if not is_boss or player == null or not is_instance_valid(player):
		return false
	# Only dodge in Phase 2-3 (never in Phase 1!)
	if boss_phase < 2:
		return false
	if boss_dodge_cd > 0.0 or boss_dodge_timer > 0.0:
		return false
	# Allow dodging in mobile states or very early attack wind-up (NOT mid-swing or stagger!)
	if state == State.STAGGER or state == State.DEAD or boss_charge_stage > 0:
		return false
	if state == State.ATTACK and attack_timer >= 0.16:
		return false
	var projs: Variant = player.get("projectiles")
	if not (projs is Array):
		return false
	var boss_center: Vector3 = global_position + Vector3(0.0, 1.35 * visual_scale, 0.0)
	var space := get_world_3d().direct_space_state
	for pv in (projs as Array):
		if not (pv is Node3D) or not is_instance_valid(pv):
			continue
		var p := pv as Node3D
		if bool(p.get_meta("stuck", false)):
			continue
		var pkind: int = int(p.get_meta("kind", 0))
		if pkind != 1 and pkind != 2:  # KNIFE=1, SPEAR=2
			continue
		# Close-range throws (<= 12m) cannot be dodged!
		var throw_origin: Vector3 = p.get_meta("launch_pos", player.global_position)
		var throw_dist: float = Vector2(throw_origin.x - global_position.x, throw_origin.z - global_position.z).length()
		if throw_dist <= 12.0:
			continue
		var pvel: Vector3 = p.get_meta("vel", Vector3.ZERO)
		var spd: float = pvel.length()
		if spd < 10.0:
			continue
		var vdir: Vector3 = pvel / spd
		var to_b: Vector3 = boss_center - p.global_position
		var fwd_d: float = to_b.dot(vdir)
		if fwd_d < 1.1 or fwd_d > 20.0:
			continue
		var tti: float = fwd_d / spd
		if tti > 0.65:
			continue
		var perp_v: Vector3 = to_b - vdir * fwd_d
		if perp_v.length() > 1.85:
			continue
		# Incoming spear/knife detected! Pick clearest lateral dodge side (left vs right of flight vector)
		var flat_v := Vector3(vdir.x, 0.0, vdir.z)
		if flat_v.length_squared() < 0.001:
			continue
		flat_v = flat_v.normalized()
		var side_r := Vector3(-flat_v.z, 0.0, flat_v.x)
		var side_l: Vector3 = -side_r
		var excl: Array[RID] = [get_rid()]
		var orig_ray: Vector3 = global_position + Vector3(0.0, 1.1, 0.0)
		var qr := PhysicsRayQueryParameters3D.create(orig_ray, orig_ray + side_r * 3.6)
		qr.collision_mask = 1
		qr.exclude = excl
		var ql := PhysicsRayQueryParameters3D.create(orig_ray, orig_ray + side_l * 3.6)
		ql.collision_mask = 1
		ql.exclude = excl
		var hr := space.intersect_ray(qr)
		var hl := space.intersect_ray(ql)
		var dr: float = 3.6 if hr.is_empty() else orig_ray.distance_to(hr["position"])
		var dl: float = 3.6 if hl.is_empty() else orig_ray.distance_to(hl["position"])
		# Also reject any lateral dodge direction that would push Boss outside the Glacier Corridor safe envelope!
		if not boss_corridor_waypoints.is_empty():
			var env_r: Dictionary = _corridor_envelope_info(global_position + side_r * 2.8)
			if bool(env_r.get("active", false)) and float(env_r["dist"]) > float(env_r["safe_hw"]) - 0.15:
				dr = minf(dr, 0.9)
			var env_l: Dictionary = _corridor_envelope_info(global_position + side_l * 2.8)
			if bool(env_l.get("active", false)) and float(env_l["dist"]) > float(env_l["safe_hw"]) - 0.15:
				dl = minf(dl, 0.9)
		var chosen_dir: Vector3
		if dr >= dl + 0.35:
			chosen_dir = side_r
			boss_dodge_sign = 1.0
		elif dl >= dr + 0.35:
			chosen_dir = side_l
			boss_dodge_sign = -1.0
		else:
			if perp_v.dot(side_r) >= 0.0:
				chosen_dir = side_r
				boss_dodge_sign = 1.0
			else:
				chosen_dir = side_l
				boss_dodge_sign = -1.0
		if maxf(dr, dl) < 1.35:
			return false
		boss_dodge_dir = chosen_dir.normalized()
		boss_dodge_timer = 0.40
		boss_dodge_cd = 5.0
		target_node = player
		can_see_target = true
		time_since_seen = 0.0
		if state != State.CHASE:
			_enter_state(State.CHASE)
		if player.has_method("_spawn_env_impact_fx"):
			player.call("_spawn_env_impact_fx", global_position + Vector3(0.0, 0.15, 0.0), Vector3.UP, null)
		AudioManager.play_sfx_3d("combat/throw_whoosh", global_position, 1.5, 0.10, 46.0, 0.15)
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "KRAVN DODGED!", Color(1.0, 0.72, 0.30))
		return true
	return false


# ==============================================================================
# BOSS KRAVN — ENDGAME WARLORD MECHANICS (SHOCKWAVE, CHARGE SLAM, REGEN)
# ==============================================================================

func _reset_boss_combat_state() -> void:
	boss_phase = 1
	boss_enraged = false
	boss_stagger_dur = 0.56
	boss_club_stagger = 0.0
	burn_timer = 0.0
	war_horn_called = false
	war_horn_windup = 0.0
	boss_rage_guard_timer = 0.0
	boss_vulnerable_timer = 0.0
	boss_charge_cd = 5.5
	boss_charge_stage = 0
	boss_charge_timer = 0.0
	boss_force_smash = false
	boss_combo_followup = false
	boss_summoned_p2 = false
	boss_regen_delay = 0.0
	boss_regen_announced = false
	boss_alert_banner = ""
	boss_alert_banner_timer = 0.0
	_clear_boss_shockwaves()


func _set_boss_banner(msg: String, duration: float = 2.0) -> void:
	boss_alert_banner = msg
	boss_alert_banner_timer = duration


func _boss_roar_knockback(radius: float, impulse: float) -> void:
	if player == null or not is_instance_valid(player) or bool(player.get("is_dead")):
		return
	var diff: Vector3 = player.global_position - global_position
	var flat := Vector3(diff.x, 0.0, diff.z)
	var dist: float = flat.length()
	if dist <= radius and absf(diff.y) <= 3.0:
		var push_n: Vector3 = flat.normalized() if dist > 0.01 else global_transform.basis.z.normalized()
		player.velocity += push_n * impulse + Vector3(0.0, 2.2, 0.0)
		player.set("cam_punch_pitch", 0.065)


func _tick_boss_disengage_regen(delta: float) -> void:
	if not is_boss or hp >= max_hp:
		return
	if boss_regen_delay > 0.0:
		boss_regen_delay = maxf(0.0, boss_regen_delay - delta)
		return
	if not boss_regen_announced:
		boss_regen_announced = true
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "KRAVN RECOVERS HIS STRENGTH IN THE ICE CAVE!", Color(1.0, 0.58, 0.30))
	hp = minf(max_hp, hp + max_hp * 0.05 * delta)
	set_meta("hp", hp)
	# Sync phase state cleanly if Boss recovers above phase thresholds
	if hp > max_hp * 0.70 and boss_phase > 1:
		boss_phase = 1
		boss_enraged = false
		boss_rage_guard_timer = 0.0
	elif hp > max_hp * 0.35 and boss_phase > 2:
		boss_phase = 2
		boss_rage_guard_timer = 0.0


func _start_boss_charge_slam(goal: Vector3) -> void:
	if is_boss and boss_mode != 0:
		_set_boss_mode(0, false)
	boss_charge_stage = 1
	boss_charge_timer = 0.65 if is_outpost_boss else 0.55
	boss_charge_cd = 8.8 if is_outpost_boss else (7.2 if boss_phase >= 3 else 9.5)
	var to_g := Vector3(goal.x - global_position.x, 0.0, goal.z - global_position.z)
	boss_charge_dir = to_g.normalized() if to_g.length_squared() > 0.001 else global_transform.basis.z.normalized()
	_set_boss_banner("CHARGE SLAM INCOMING!", 1.8)
	AudioManager.play_sfx_3d("enemies/boss_enrage_roar", global_position, 2.2, 0.08, 75.0, 0.35)
	_play_anim("Hit_React", true, 0.06)
	if main != null and main.has_method("show_toast"):
		var c_who: String = "KRAG" if is_outpost_boss else "KRAVN"
		main.call("show_toast", "%s CHARGES — DODGE SIDEWAYS!" % c_who, Color(1.0, 0.32, 0.18))


func _process_boss_charge_slam(delta: float) -> bool:
	if target_node == null or not is_instance_valid(target_node) or bool(target_node.get("is_dead")):
		boss_charge_stage = 0
		return false
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = minf(velocity.y, 0.0)

	if boss_charge_stage == 1:
		# Telegraph wind-up: lock eyes on player & crouch/glow before sprinting!
		boss_charge_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, 24.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 24.0 * delta)
		var to_t := Vector3(target_node.global_position.x - global_position.x, 0.0, target_node.global_position.z - global_position.z)
		if to_t.length_squared() > 0.01:
			boss_charge_dir = to_t.normalized()
			_face_direction(boss_charge_dir, 10.0, delta)
		if boss_charge_timer <= 0.0:
			boss_charge_stage = 2
			boss_charge_timer = 1.25 if is_outpost_boss else 1.35
			AudioManager.play_sfx_3d("enemies/udam_attack_shout", global_position, 2.2, 0.08, 65.0, 0.25)
		move_and_slide()
		if boss_has_cave_bounds:
			_enforce_corridor_safe_bounds()
		set_meta("base_y", global_position.y)
		return true

	if boss_charge_stage == 2:
		# Bull-Rush Sprint (guided along Glacier Corridor for Kravn, direct rush for Captain Krag!)
		boss_charge_timer -= delta
		var rush_goal: Vector3 = _boss_guided_goal(target_node.global_position) if boss_has_cave_bounds else target_node.global_position
		var to_g := Vector3(rush_goal.x - global_position.x, 0.0, rush_goal.z - global_position.z)
		if to_g.length_squared() > 0.04:
			boss_charge_dir = boss_charge_dir.lerp(to_g.normalized(), clampf(4.2 * delta, 0.0, 1.0)).normalized()
		var rush_spd: float = 9.4 if is_outpost_boss else (11.4 if boss_phase >= 3 else 10.6)
		velocity.x = boss_charge_dir.x * rush_spd
		velocity.z = boss_charge_dir.z * rush_spd
		_face_direction(boss_charge_dir, 9.0, delta)
		_play_anim("Club_Run", false, 0.06)
		if anim_player != null:
			anim_player.speed_scale = 1.48
		move_and_slide()
		if boss_has_cave_bounds:
			_enforce_corridor_safe_bounds()
		set_meta("base_y", global_position.y)

		var dist_now: float = Vector2(target_node.global_position.x - global_position.x, target_node.global_position.z - global_position.z).length()
		if dist_now <= 4.35:
			boss_charge_stage = 0
			boss_force_smash = true
			_enter_state(State.ATTACK)
			return true
		if boss_charge_timer <= 0.0:
			# Whiff recovery window if player sidestepped the Bull-Rush!
			boss_charge_stage = 3
			boss_charge_timer = 0.95 if is_outpost_boss else 0.78
			boss_vulnerable_timer = maxf(boss_vulnerable_timer, 1.35 if is_outpost_boss else 1.15)
			_set_boss_banner("CHARGE MISSED — COUNTER NOW!", 1.2)
			_play_anim("Club_Idle", false, 0.10)
		return true

	if boss_charge_stage == 3:
		boss_charge_timer -= delta
		velocity.x = move_toward(velocity.x, 0.0, 18.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 18.0 * delta)
		move_and_slide()
		if boss_has_cave_bounds:
			_enforce_corridor_safe_bounds()
		set_meta("base_y", global_position.y)
		if boss_charge_timer <= 0.0:
			boss_charge_stage = 0
			_enter_state(State.CHASE)
		return true

	boss_charge_stage = 0
	return false


func _spawn_boss_shockwave(origin: Vector3, skip_player_hit: bool = false) -> void:
	if _shock_torus == null:
		_shock_torus = TorusMesh.new()
		_shock_torus.inner_radius = 0.84
		_shock_torus.outer_radius = 1.00
		_shock_torus.rings = 18
		_shock_torus.ring_segments = 8
	if _shock_mat_frost == null:
		_shock_mat_frost = StandardMaterial3D.new()
		_shock_mat_frost.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shock_mat_frost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shock_mat_frost.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shock_mat_frost.albedo_color = Color(0.76, 0.94, 1.0, 0.88)
	if _shock_mat_rage == null:
		_shock_mat_rage = StandardMaterial3D.new()
		_shock_mat_rage.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shock_mat_rage.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shock_mat_rage.cull_mode = BaseMaterial3D.CULL_DISABLED
		_shock_mat_rage.albedo_color = Color(1.0, 0.38, 0.20, 0.90)
	var ring := MeshInstance3D.new()
	ring.name = "BossFrostShockwave"
	ring.mesh = _shock_torus
	var mat := (_shock_mat_rage if boss_phase >= 3 else _shock_mat_frost).duplicate() as StandardMaterial3D
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var parent_n: Node = get_parent() if get_parent() != null else self
	parent_n.add_child(ring)
	ring.global_position = Vector3(origin.x, global_position.y + 0.16, origin.z)
	ring.scale = Vector3(1.2, 0.45, 1.2)

	var sw_dmg: float = 24.0 if boss_phase >= 3 else (20.0 if boss_phase >= 2 else 16.0)
	if game_flow != null and game_flow.has_method("is_hardcore_rules") and bool(game_flow.call("is_hardcore_rules")):
		sw_dmg *= 1.35
	boss_shockwaves.append({
		"mesh": ring,
		"mat": mat,
		"origin": Vector3(origin.x, global_position.y, origin.z),
		"radius": 1.2,
		"max_radius": 8.2,
		"elapsed": 0.0,
		"duration": 0.58,
		"damage": sw_dmg,
		"hit_player": skip_player_hit,
	})


func _update_boss_shockwaves(delta: float) -> void:
	if boss_shockwaves.is_empty():
		return
	var i: int = boss_shockwaves.size() - 1
	while i >= 0:
		var sw: Dictionary = boss_shockwaves[i]
		sw["elapsed"] = float(sw["elapsed"]) + delta
		var t: float = clampf(float(sw["elapsed"]) / maxf(float(sw["duration"]), 0.05), 0.0, 1.0)
		var r: float = lerpf(1.2, float(sw["max_radius"]), t)
		sw["radius"] = r
		var ring: MeshInstance3D = sw.get("mesh", null)
		var mat: StandardMaterial3D = sw.get("mat", null)
		if ring != null and is_instance_valid(ring):
			ring.scale = Vector3(r, lerpf(0.50, 0.22, t), r)
		if mat != null:
			mat.albedo_color.a = (1.0 - t) * 0.88

		# Check player ring intersection: jumping cleanly (>0.58m above floor) dodges the shockwave!
		if not bool(sw["hit_player"]) and player != null and is_instance_valid(player) and not bool(player.get("is_dead")):
			var orig: Vector3 = sw["origin"]
			var ppos: Vector3 = player.global_position
			var d_flat: float = Vector2(ppos.x - orig.x, ppos.z - orig.z).length()
			if d_flat >= maxf(0.5, r - 1.25) and d_flat <= r + 0.45:
				var height_over: float = ppos.y - orig.y
				var jumped_over: bool = (not player.is_on_floor()) and (height_over > 0.58)
				if not jumped_over and absf(height_over) <= 2.4:
					sw["hit_player"] = true
					player.call("take_damage", float(sw["damage"]), orig, "%s Shockwave" % display_name)
					player.set("cam_punch_pitch", 0.085)

		if t >= 1.0:
			if ring != null and is_instance_valid(ring):
				ring.queue_free()
			boss_shockwaves.remove_at(i)
		i -= 1


func _clear_boss_shockwaves() -> void:
	for sw in boss_shockwaves:
		var ring: Variant = sw.get("mesh", null)
		if ring is Node and is_instance_valid(ring):
			(ring as Node).queue_free()
	boss_shockwaves.clear()
