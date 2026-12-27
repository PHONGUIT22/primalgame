extends CharacterBody3D

# ==============================================================================
# PRIMAL PS1 — FIRST-PERSON SURVIVAL CONTROLLER (GODOT 4.7.2)
# Far Cry Primal-inspired FPS feel:
#   - WASD / Arrows    : Move (stance-aware speed)
#   - Shift            : Sprint (auto-stands from crouch/prone)
#   - C                : Toggle Crouch (ngồi)
#   - Ctrl             : Toggle Prone (nằm)
#   - Space            : Jump (or stand up from crouch/prone)
#   - 1 / 2 / 3 / 0    : Stone Knife / Stone Spear / Pebble / Empty
#   - Mouse Wheel      : Cycle weapons
#   - Right-Click Hold : Aim Throw (Knife / Spear / Pebble) with FOV zoom & arc!
#   - Left-Click       : Throw while aiming | Slash / Thrust / Hip-toss otherwise
#   - V                : Optional peek toggle First-Person <-> Third-Person
#   - F                : Fast explore mode (x4 speed across 3.8 km map)
#   - M / Esc          : Toggle mouse capture / Release mouse / Quit
# ==============================================================================

const CHAR_PATH := "res://assets/characters/player_caveman_animated.glb"
const KNIFE_PATH := "res://assets/weapons/weapon_stone_knife.glb"
const SPEAR_PATH := "res://assets/weapons/weapon_stone_spear.glb"
const PEBBLE_PATH := "res://assets/weapons/weapon_pebble.glb"
const CLUB_PATH := "res://assets/weapons/weapon_heavy_club.glb"

# Movement speeds (m/s)
const PRONE_SPEED := 1.45
const CROUCH_SPEED := 2.65
const WALK_SPEED := 4.8
const SPRINT_SPEED := 9.6
const AIM_SPEED_MULT := 0.62
const EXPLORE_SPEED := 36.0
const JUMP_VELOCITY := 7.6
const GRAVITY := 18.0

# Camera & Collider heights per stance
const STAND_EYE_Y := 1.66
const CROUCH_EYE_Y := 1.04
const PRONE_EYE_Y := 0.42

const STAND_COL_H := 1.85
const CROUCH_COL_H := 1.18
const PRONE_COL_H := 0.60
const STAND_COL_R := 0.35
const PRONE_COL_R := 0.28

const BASE_FOV := 72.0
const AIM_FOV := 52.0
const SPRINT_FOV := 80.0
const UNDERWATER_FOV := 65.0

# Swimming speeds & buoyancy (Far Cry Primal-inspired)
const SWIM_SPEED := 4.6
const SWIM_SPRINT_SPEED := 6.6
const SWIM_VERT_SPEED := 3.8
const SWIM_ENTER_DEPTH := 1.18
const SWIM_EXIT_DEPTH := 0.98
const SWIM_SURFACE_OFFSET := 1.28  # Eye (1.66) rides ~0.38m above waterline; easy shore step-out!

# Throwable physics speeds & gravity multipliers
const SPEAR_SPEED := 34.0
const SPEAR_GRAV_MULT := 0.58
const KNIFE_SPEED := 31.0
const KNIFE_GRAV_MULT := 0.48
const PEBBLE_SPEED := 24.0
const PEBBLE_GRAV_MULT := 0.85

enum WeaponMode { NONE, KNIFE, SPEAR, PEBBLE, TORCH, CLUB, BAIT }
enum Stance { STAND, CROUCH, PRONE }

var spawn_point: Vector3 = Vector3(160.0, 28.0, 122.0)
var current_anim_name: String = "Spear_Idle"
var current_weapon_label: String = "Stone Spear"
var current_stance_label: String = "Standing"
var fast_explore_mode: bool = false
var is_aiming: bool = false
var rmb_down: bool = false
var aim_release_grace: float = 0.0
const AIM_RELEASE_DEBOUNCE := 0.12
var is_first_person: bool = true

var stance: int = Stance.STAND
var cur_eye_y: float = STAND_EYE_Y

# Collision & Body
var col_shape_node: CollisionShape3D
var capsule_shape: CapsuleShape3D
var model_root: Node3D
var anim_player: AnimationPlayer
var skeleton: Skeleton3D
var hand_attach: BoneAttachment3D
var tp_knife_node: Node3D
var tp_spear_node: Node3D
var tp_torch_node: Node3D
var tp_club_node: Node3D

# Camera & FP Viewmodel
var cam_pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D
var fp_rig: Node3D
var fp_weapon_holder: Node3D
var fp_arm_mesh: Node3D
var fp_left_arm_mesh: Node3D
var fp_left_arm_pivot: Node3D
var fp_left_fist_node: Node3D
var fp_left_open_hand_node: Node3D
var fp_right_swim_arm: Node3D
var fp_right_swim_pivot: Node3D
var fp_right_open_hand_node: Node3D
var surface_splash_particles: CPUParticles3D
var fp_knife_node: Node3D
var fp_spear_node: Node3D
var fp_spear_flame: Node3D
var fp_club_node: Node3D
var fp_bait_node: Node3D
var fp_pebble_node: Node3D
var fp_torch_node: Node3D
var fp_torch_flame_outer: MeshInstance3D
var fp_torch_flame_inner: MeshInstance3D
var fp_torch_embers: CPUParticles3D
var torch_light: OmniLight3D
var torch_flicker_t: float = 0.0
var fp_slash_arc: MeshInstance3D
var fp_slash_mat: StandardMaterial3D
var knife_slash_flip: bool = false
var fp_spear_front_grip: Vector3 = Vector3(0.0, 0.03, -0.46)
var arc_dots: Array[MeshInstance3D] = []

# Look & Feel
var cam_yaw: float = 0.0
var cam_pitch: float = -0.04
var tp_cam_dist: float = 4.6
var mouse_locked: bool = false
var dragging_cam: bool = false
var fov_kick: float = 0.0
var cur_fov: float = BASE_FOV
var bob_phase: float = 0.0
var sway_offset: Vector2 = Vector2.ZERO
var vm_attack_timer: float = 0.0
var vm_attack_dur: float = 0.25
var vm_attack_kind: String = ""   # "slash", "thrust", "throw"
var vm_equip_drop: float = 0.0
var land_dip: float = 0.0
var was_on_floor: bool = true
var hit_recoil: float = 0.0
var cam_punch_pitch: float = 0.0
var cam_punch_roll: float = 0.0
var jump_buffered: bool = false
var vm_wall_pull: float = 0.0
var vm_bounce_pos: Vector3 = Vector3.ZERO
var vm_bounce_rot: Vector3 = Vector3.ZERO
var last_melee_hit_info: Dictionary = {}  # Exposed for diagnostics/verification
var blood_pool: Array[CPUParticles3D] = []
var blood_pool_idx: int = 0
var blood_decals: Array[MeshInstance3D] = []
var blood_decal_mat: StandardMaterial3D
var env_fx_pool: Array[CPUParticles3D] = []
var env_fx_idx: int = 0
var env_spark_grad: Gradient
var env_wood_grad: Gradient
var env_dirt_grad: Gradient

# Combat & Equipment state (prologue starts with Stone Knife only!)
var weapon_mode: int = WeaponMode.KNIFE
var action_locked: bool = false
var is_dead: bool = false
var ammo_in_hand: bool = true
var respawn_weapon_timer: float = 0.0

var throw_pending: bool = false
var throw_timer: float = 0.0
var pending_throw_weapon: int = WeaponMode.SPEAR

var melee_hit_pending: bool = false
var melee_hit_timer: float = 0.0
var melee_hit_range: float = 3.2
var hitstop_timer: float = 0.0

# Swimming & Water State
var water_surface_y: float = -9999.0
var water_type: String = ""
var water_depth: float = 0.0
var is_swimming: bool = false
var is_underwater: bool = false
var swim_phase: float = 0.0
var swim_bob_y: float = 0.0
var swim_roll: float = 0.0
var swim_blend: float = 0.0
var swim_exit_cooldown: float = 0.0

# Inventory, Capacity, Pouch Upgrades, Armor, Health & Skinning state (Far Cry Primal loop!)
var inv: Dictionary = {
	"meat": 0,
	"stone": 0,
	"branch": 0,
	"knife": 1,
	"spear": 0,
	"torch": 0,
	"mat": 1,
	"goat_hide": 0,
	"mammoth_hide": 0,
	"elder_mammoth_hide": 0,
	"mammoth_tusk": 0,
	"rhino_horn": 0,
	"predator_fang": 0,
	"bear_pelt": 0,
}
const POUCH_MAX_LEVEL := 3
const POUCH_UPGRADE_COSTS := [2, 3, 4] # Goat Hide needed for Lv.1, Lv.2, Lv.3
const ITEM_CAPS_BY_LEVEL := {
	"spear":  [3, 5, 7, 9],
	"stone":  [7, 11, 15, 20],
	"knife":  [5, 8, 11, 14],
	"meat":   [7, 11, 15, 20],
	"branch": [10, 14, 18, 24],
	"torch":  [3, 4, 5, 6],
	"mat":    [1, 1, 1, 1],
}
const ARMOR_RECIPES := {
	"armor_mammoth": {"name": "Mammoth Hide Armor", "armor": 30.0, "tier": 1, "recipe": {"mammoth_hide": 2}},
	"armor_elder":   {"name": "Elder Tusk Armor",   "armor": 60.0, "tier": 2, "recipe": {"elder_mammoth_hide": 1, "mammoth_tusk": 2}},
}
const WEAPON_UPGRADE_RECIPES := {
	"fang_knife":   {"name": "Fang Knife",   "desc": "+25% Dmg & Speed · Takedown +20 HP",    "recipe": {"predator_fang": 2, "stone": 2}},
	"horned_spear": {"name": "Horned Spear", "desc": "+35% Dmg · Pierces 50% Boss Armor",     "recipe": {"rhino_horn": 2, "branch": 2}},
	"heavy_club":   {"name": "Heavy Club",   "desc": "Key 5 · Heavy Stagger & Armor Breaker", "recipe": {"bear_pelt": 2, "branch": 2}},
}
const CRAFT_RECIPES := {
	"knife": {"stone": 1},
	"spear": {"branch": 1, "knife": 1},
	"torch": {"branch": 1},
}
var pouch_level: int = 0
var knife_tier: int = 0
var spear_tier: int = 0
var has_heavy_club: bool = false
var fire_spear_timer: float = 0.0
var well_rested_timer: float = 0.0
var is_napping: bool = false
var nap_timer: float = 0.0
var nap_prev_pitch: float = -0.04
const NAP_DURATION := 2.8
var player_armor: float = 0.0
var player_max_armor: float = 0.0
var armor_tier: int = 0
var player_hp: float = 100.0
var player_max_hp: float = 100.0
var meat_heal_cd: float = 0.0
const BOSS_MEAT_HEAL_CD := 3.5
var player_burn_timer: float = 0.0
var player_burn_tick_cd: float = 0.0
var player_burn_dps: float = 4.0
var player_burn_source: String = "Fire"
var is_wheel_open: bool = false
var is_resting: bool = false
var hit_marker_timer: float = 0.0
var hit_marker_kill: bool = false
var hit_marker_headshot: bool = false
var footstep_noise_timer: float = 0.0
var swim_sfx_timer: float = 0.0
var was_underwater_audio: bool = false

var is_skinning: bool = false
var skin_target: Node3D = null
var skin_timer: float = 0.0
const SKIN_DURATION := 1.65
var skin_slice_count: int = 0
var skin_prev_pitch: float = -0.04
var skin_prev_weapon: int = WeaponMode.SPEAR
var carve_fx_particles: CPUParticles3D

# Far Cry Primal [F] Rush-Stab Assassination Takedown
var is_takedown: bool = false
var takedown_candidate: CharacterBody3D = null
var takedown_victim: CharacterBody3D = null
var takedown_timer: float = 0.0
const TAKEDOWN_DURATION := 0.64
var takedown_did_kill: bool = false
var takedown_start_pos: Vector3 = Vector3.ZERO
var takedown_stop_pos: Vector3 = Vector3.ZERO
var takedown_prev_weapon: int = WeaponMode.SPEAR
var takedown_scan_timer: float = 0.0

# Optional Autonomous Gameplay Bot input overrides (inactive during normal play)
var bot_active: bool = false
var bot_move: Vector2 = Vector2.ZERO
var bot_sprint: bool = false

var projectiles: Array[Node3D] = []
var proj_scene_cache: Dictionary = {}


func _clear_aim() -> void:
	rmb_down = false
	aim_release_grace = 0.0
	is_aiming = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_clear_aim()


func _ready() -> void:
	_setup_collision()
	_setup_camera()
	_setup_character_model()
	_setup_fp_viewmodel()
	_setup_aim_arc()
	_apply_perspective()
	_equip_weapon(WeaponMode.KNIFE)
	# Default spawn camera faces outward along set cam_yaw (prologue sets Mountain Cave view!)
	cam_pitch = -0.04
	model_root.rotation.y = cam_yaw + PI
	_apply_cam_rotation()
	# Auto-capture mouse so user immediately plays in authentic FPS!
	mouse_locked = true
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _setup_collision() -> void:
	col_shape_node = CollisionShape3D.new()
	capsule_shape = CapsuleShape3D.new()
	capsule_shape.radius = STAND_COL_R
	capsule_shape.height = STAND_COL_H
	col_shape_node.shape = capsule_shape
	col_shape_node.position = Vector3(0.0, STAND_COL_H * 0.5, 0.0)
	add_child(col_shape_node)
	# Collide solidly with Layer 1 (terrain, walls, huts, enemies) AND Layer 2 (decorative props)
	collision_mask = 3
	floor_max_angle = deg_to_rad(58.0)
	floor_snap_length = 0.45
	wall_min_slide_angle = 0.0


func _setup_camera() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.name = "CamPivot"
	cam_pivot.position = Vector3(0.0, STAND_EYE_Y, 0.0)
	add_child(cam_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = 0.0
	spring_arm.margin = 0.15
	cam_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.fov = BASE_FOV
	camera.near = 0.05
	camera.far = 220.0 if OS.has_feature("web") else 5500.0
	camera.current = true
	spring_arm.add_child(camera)


func _apply_cam_rotation() -> void:
	var punch_p: float = cam_punch_pitch if is_first_person else 0.0
	var punch_r: float = (cam_punch_roll + swim_roll) if is_first_person else 0.0
	cam_pivot.rotation = Vector3(cam_pitch + punch_p, cam_yaw, punch_r)
	if is_first_person:
		spring_arm.spring_length = 0.0
		model_root.rotation.y = cam_yaw + PI
	else:
		spring_arm.spring_length = tp_cam_dist


func _apply_perspective() -> void:
	if fp_rig != null:
		fp_rig.visible = is_first_person and not is_dead
	if model_root != null and OS.has_feature("web"):
		# Shadows are disabled on Web, so hide the 3rd-person body mesh in 1st-person
		# (otherwise camera sits inside the player's own head/torso mesh!).
		model_root.visible = (not is_first_person) or is_dead
	_set_body_shadow_mode(model_root, is_first_person)
	_apply_cam_rotation()


func _set_body_shadow_mode(node: Node, shadows_only: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if OS.has_feature("web"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif shadows_only:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		else:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for child in node.get_children():
		_set_body_shadow_mode(child, shadows_only)


func _disable_shadows_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows_recursive(child)


func _find_first(node: Node, target_type: String) -> Node:
	if node.get_class() == target_type:
		return node
	for child in node.get_children():
		var found := _find_first(child, target_type)
		if found != null:
			return found
	return null


func _apply_ps1_nearest(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(i)
				if mat is StandardMaterial3D:
					var sm := mat.duplicate() as StandardMaterial3D
					sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if OS.has_feature("web") else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
					sm.roughness = 0.94
					mi.set_surface_override_material(i, sm)
	for child in node.get_children():
		_apply_ps1_nearest(child)


func _setup_character_model() -> void:
	model_root = Node3D.new()
	model_root.name = "ModelRoot"
	add_child(model_root)

	var ps := load(CHAR_PATH) as PackedScene
	var inst := ps.instantiate() as Node3D
	inst.name = "CavemanMesh"
	model_root.add_child(inst)
	_apply_ps1_nearest(inst)

	anim_player = _find_first(inst, "AnimationPlayer") as AnimationPlayer
	skeleton = _find_first(inst, "Skeleton3D") as Skeleton3D

	if anim_player != null:
		for loop_name in ["Idle", "Walk", "Run", "Spear_Idle", "Spear_Walk", "Spear_Run", "Swim_Idle", "Swim_Forward", "Skinning"]:
			if anim_player.has_animation(loop_name):
				anim_player.get_animation(loop_name).loop_mode = Animation.LOOP_LINEAR
		for oneshot_name in ["Jump", "Knife_Slash", "Spear_Thrust", "Spear_Throw", "Hit_React", "Death"]:
			if anim_player.has_animation(oneshot_name):
				anim_player.get_animation(oneshot_name).loop_mode = Animation.LOOP_NONE
		anim_player.animation_finished.connect(_on_animation_finished)

	if skeleton != null:
		var bone_name := "mixamorig:RightHand"
		if skeleton.find_bone(bone_name) == -1:
			bone_name = "mixamorig_RightHand"
		hand_attach = BoneAttachment3D.new()
		hand_attach.name = "RightHandSocket"
		hand_attach.bone_name = bone_name
		hand_attach.override_pose = false
		skeleton.add_child(hand_attach)

		tp_knife_node = _load_weapon_into(hand_attach, KNIFE_PATH, "TP_StoneKnife", Vector3(0.0, 0.05, 0.0), Vector3.ZERO, Vector3.ONE)
		tp_spear_node = _load_weapon_into(hand_attach, SPEAR_PATH, "TP_StoneSpear", Vector3(0.0, 0.05, 0.0), Vector3.ZERO, Vector3.ONE)
		tp_torch_node = _build_torch_node("TP_TribalTorch", false)
		tp_torch_node.position = Vector3(0.0, 0.14, 0.0)
		tp_torch_node.visible = false
		hand_attach.add_child(tp_torch_node)
		tp_club_node = _load_weapon_into(hand_attach, CLUB_PATH, "TP_HeavyClub", Vector3(0.0, 0.04, 0.0), Vector3.ZERO, Vector3.ONE * 0.92)
		if tp_club_node != null:
			tp_club_node.visible = false


func _make_faceted_mesh(src: Mesh) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.create_from(src, 0)
	st.deindex()
	st.generate_normals()
	return st.commit()


func _make_ps1_pixel_mat(base_col: Color, jitter: float, seed_val: int) -> StandardMaterial3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for py in range(16):
		for px in range(16):
			var n: float = rng.randf_range(-jitter, jitter)
			var c := Color(
				clampf(base_col.r + n, 0.0, 1.0),
				clampf(base_col.g + n * 0.88, 0.0, 1.0),
				clampf(base_col.b + n * 0.72, 0.0, 1.0),
				1.0
			)
			img.set_pixel(px, py, c)
	var tex := ImageTexture.create_from_image(img)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if OS.has_feature("web") else BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = 0.94
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	return mat


func _setup_fp_viewmodel() -> void:
	fp_rig = Node3D.new()
	fp_rig.name = "FP_ViewModel"
	camera.add_child(fp_rig)

	fp_weapon_holder = Node3D.new()
	fp_weapon_holder.name = "WeaponHolder"
	fp_rig.add_child(fp_weapon_holder)

	# Stylized PS1 faceted caveman right forearm + round fingerless fist + leather wrist cuff!
	fp_arm_mesh = Node3D.new()
	fp_arm_mesh.name = "FP_CavemanArm"

	var skin_mat := _make_ps1_pixel_mat(Color(0.72, 0.45, 0.27), 0.065, 101)
	var leather_mat := _make_ps1_pixel_mat(Color(0.24, 0.13, 0.06), 0.055, 202)

	# Shared forearm pivot starting right at the fist center so cuff & forearm NEVER detach!
	var arm_pivot := Node3D.new()
	arm_pivot.name = "ArmPivot"
	arm_pivot.position = Vector3(0.0, 0.0, 0.0)
	arm_pivot.rotation_degrees = Vector3(108.0, 20.0, 0.0)
	fp_arm_mesh.add_child(arm_pivot)

	var arm_mi := MeshInstance3D.new()
	var arm_cyl := CylinderMesh.new()
	arm_cyl.top_radius = 0.050
	arm_cyl.bottom_radius = 0.033
	arm_cyl.height = 0.58
	arm_cyl.radial_segments = 6
	arm_mi.mesh = _make_faceted_mesh(arm_cyl)
	arm_mi.material_override = skin_mat
	arm_mi.position = Vector3(0.0, 0.29, 0.0)
	arm_pivot.add_child(arm_mi)

	var cuff_mi := MeshInstance3D.new()
	var cuff_cyl := CylinderMesh.new()
	cuff_cyl.top_radius = 0.042
	cuff_cyl.bottom_radius = 0.038
	cuff_cyl.height = 0.058
	cuff_cyl.radial_segments = 6
	cuff_mi.mesh = _make_faceted_mesh(cuff_cyl)
	cuff_mi.material_override = leather_mat
	cuff_mi.position = Vector3(0.0, 0.055, 0.0)
	arm_pivot.add_child(cuff_mi)

	# Simple faceted rounded caveman fist (no fingers — matches user design!)
	var fist_mi := MeshInstance3D.new()
	var fist_sph := SphereMesh.new()
	fist_sph.radius = 0.042
	fist_sph.height = 0.082
	fist_sph.radial_segments = 6
	fist_sph.rings = 3
	fist_mi.mesh = _make_faceted_mesh(fist_sph)
	fist_mi.material_override = skin_mat
	fist_mi.position = Vector3(0.0, 0.0, 0.0)
	fp_arm_mesh.add_child(fist_mi)
	fp_weapon_holder.add_child(fp_arm_mesh)

	# Load the 3 real PS1 weapons right into the right-hand grip socket!
	# Rotate blade ~64 deg around Y so the sharp 3/4 flint edge faces forward (not flat like a paddle!)
	fp_knife_node = _load_weapon_into(
		fp_weapon_holder, KNIFE_PATH, "FP_StoneKnife",
		Vector3(-0.005, 0.022, -0.018), Vector3(-34.0, 64.0, 22.0), Vector3.ONE * 0.74
	)
	fp_spear_node = _load_weapon_into(
		fp_weapon_holder, SPEAR_PATH, "FP_StoneSpear",
		Vector3(0.0, -0.015, -0.05), Vector3(-84.0, 2.0, 0.0), Vector3.ONE * 0.88
	)
	# Exact local point further up the wooden shaft (just below lashing) where the left hand grips!
	if fp_spear_node != null:
		fp_spear_front_grip = fp_spear_node.transform * Vector3(0.0, 0.48, 0.0)
		fp_spear_flame = Node3D.new()
		fp_spear_flame.name = "FP_SpearFlame"
		fp_spear_flame.position = Vector3(0.0, 1.04, 0.0)
		fp_spear_flame.visible = false
		var fcone := MeshInstance3D.new()
		var fc_m := CylinderMesh.new()
		fc_m.top_radius = 0.005
		fc_m.bottom_radius = 0.085
		fc_m.height = 0.28
		fc_m.radial_segments = 6
		fcone.mesh = fc_m
		var fc_mat := StandardMaterial3D.new()
		fc_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fc_mat.albedo_color = Color(1.0, 0.56, 0.14, 0.92)
		fc_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fcone.material_override = fc_mat
		fcone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fp_spear_flame.add_child(fcone)
		fp_spear_node.add_child(fp_spear_flame)

	fp_club_node = _load_weapon_into(
		fp_weapon_holder, CLUB_PATH, "FP_HeavyClub",
		Vector3(0.02, -0.02, -0.04), Vector3(-22.0, 12.0, 8.0), Vector3.ONE * 0.72
	)
	if fp_club_node != null:
		fp_club_node.visible = false

	fp_bait_node = _build_meat_bait_mesh("FP_MeatBait", 0.11)
	fp_bait_node.position = Vector3(0.0, 0.04, -0.04)
	fp_bait_node.visible = false
	fp_weapon_holder.add_child(fp_bait_node)

	# Stylized PS1 faceted caveman LEFT forearm + cuff + (gripping fist OR open aiming hand)!
	# Parented to fp_rig so it can lock onto the spear shaft in 2-hand hold OR reach forward to aim throw!
	fp_left_arm_mesh = Node3D.new()
	fp_left_arm_mesh.name = "FP_CavemanLeftArm"
	fp_left_arm_mesh.position = Vector3(-0.20, -0.25, -0.50)
	fp_left_arm_mesh.visible = false

	fp_left_arm_pivot = Node3D.new()
	fp_left_arm_pivot.name = "LeftArmPivot"
	fp_left_arm_pivot.position = Vector3(0.0, 0.0, 0.0)
	fp_left_arm_mesh.add_child(fp_left_arm_pivot)

	var l_arm_skin_mat := skin_mat.duplicate() as StandardMaterial3D
	l_arm_skin_mat.uv1_scale = Vector3(1.0, 2.2, 1.0)
	var l_arm_mi := MeshInstance3D.new()
	var l_arm_cyl := CylinderMesh.new()
	l_arm_cyl.top_radius = 0.054
	l_arm_cyl.bottom_radius = 0.034
	l_arm_cyl.height = 0.78
	l_arm_cyl.radial_segments = 6
	l_arm_mi.mesh = _make_faceted_mesh(l_arm_cyl)
	l_arm_mi.material_override = l_arm_skin_mat
	l_arm_mi.position = Vector3(0.0, 0.39, 0.0)
	fp_left_arm_pivot.add_child(l_arm_mi)

	var l_cuff_mi := MeshInstance3D.new()
	var l_cuff_cyl := CylinderMesh.new()
	l_cuff_cyl.top_radius = 0.044
	l_cuff_cyl.bottom_radius = 0.039
	l_cuff_cyl.height = 0.068
	l_cuff_cyl.radial_segments = 6
	l_cuff_mi.mesh = _make_faceted_mesh(l_cuff_cyl)
	l_cuff_mi.material_override = leather_mat
	l_cuff_mi.position = Vector3(0.0, 0.060, 0.0)
	fp_left_arm_pivot.add_child(l_cuff_mi)

	# Mode 1: Gripping fist (for two-handed Far Cry Primal spear hold & thrust)
	fp_left_fist_node = Node3D.new()
	fp_left_fist_node.name = "LeftFist"
	var l_fist_mi := MeshInstance3D.new()
	var l_fist_sph := SphereMesh.new()
	l_fist_sph.radius = 0.045
	l_fist_sph.height = 0.088
	l_fist_sph.radial_segments = 6
	l_fist_sph.rings = 3
	l_fist_mi.mesh = _make_faceted_mesh(l_fist_sph)
	l_fist_mi.material_override = skin_mat
	fp_left_fist_node.add_child(l_fist_mi)
	fp_left_arm_mesh.add_child(fp_left_fist_node)

	# Mode 2: Outstretched open sighting/swimming hand (4 splayed fingers + thumb!)
	fp_left_open_hand_node = _build_open_hand_node("LeftOpenHand", skin_mat, false)
	fp_left_open_hand_node.rotation_degrees = Vector3(6.0, -24.0, -34.0)
	fp_left_open_hand_node.visible = false
	fp_left_arm_mesh.add_child(fp_left_open_hand_node)
	fp_rig.add_child(fp_left_arm_mesh)

	# Dedicated RIGHT bare swimming arm (mirrors left forearm + leather wrist cuff + splayed open hand!)
	# Keeps combat fp_weapon_holder / fp_arm_mesh untouched when on land.
	fp_right_swim_arm = Node3D.new()
	fp_right_swim_arm.name = "FP_CavemanRightSwimArm"
	fp_right_swim_arm.position = Vector3(0.28, -0.28, -0.44)
	fp_right_swim_arm.visible = false

	fp_right_swim_pivot = Node3D.new()
	fp_right_swim_pivot.name = "RightSwimArmPivot"
	fp_right_swim_arm.add_child(fp_right_swim_pivot)

	var r_swim_mi := MeshInstance3D.new()
	var r_swim_cyl := CylinderMesh.new()
	r_swim_cyl.top_radius = 0.054
	r_swim_cyl.bottom_radius = 0.034
	r_swim_cyl.height = 0.78
	r_swim_cyl.radial_segments = 6
	r_swim_mi.mesh = _make_faceted_mesh(r_swim_cyl)
	r_swim_mi.material_override = l_arm_skin_mat
	r_swim_mi.position = Vector3(0.0, 0.39, 0.0)
	fp_right_swim_pivot.add_child(r_swim_mi)

	var r_cuff_mi := MeshInstance3D.new()
	var r_cuff_cyl := CylinderMesh.new()
	r_cuff_cyl.top_radius = 0.044
	r_cuff_cyl.bottom_radius = 0.039
	r_cuff_cyl.height = 0.068
	r_cuff_cyl.radial_segments = 6
	r_cuff_mi.mesh = _make_faceted_mesh(r_cuff_cyl)
	r_cuff_mi.material_override = leather_mat
	r_cuff_mi.position = Vector3(0.0, 0.060, 0.0)
	fp_right_swim_pivot.add_child(r_cuff_mi)

	fp_right_open_hand_node = _build_open_hand_node("RightOpenHand", skin_mat, true)
	fp_right_open_hand_node.rotation_degrees = Vector3(-14.0, 10.0, 22.0)
	fp_right_swim_arm.add_child(fp_right_open_hand_node)
	fp_rig.add_child(fp_right_swim_arm)

	_setup_surface_splash_particles()
	_setup_carve_fx_particles()
	_setup_combat_vfx_pools()

	# Fist-sized cobblestone pebble sits solidly inside the cupped round fist!
	fp_pebble_node = _load_weapon_into(
		fp_weapon_holder, PEBBLE_PATH, "FP_Pebble",
		Vector3(-0.006, 0.024, -0.010), Vector3(16.0, 28.0, 10.0), Vector3.ONE * 0.155
	)

	# Burning Tribal Torch for navigating dark prehistoric nights & warding off predators!
	fp_torch_node = _build_torch_node("FP_TribalTorch", true)
	fp_torch_node.position = Vector3(-0.01, 0.02, -0.02)
	fp_torch_node.rotation_degrees = Vector3(-8.0, 6.0, -4.0)
	fp_torch_node.visible = false
	fp_weapon_holder.add_child(fp_torch_node)

	# Warm dynamic point light projecting from held Torch into the dark valley/caves
	torch_light = OmniLight3D.new()
	torch_light.name = "PlayerTorchLight"
	torch_light.position = Vector3(0.28, 0.14, -0.62)
	torch_light.light_color = Color(1.0, 0.56, 0.18)
	torch_light.light_energy = 4.6
	torch_light.omni_range = 24.0
	torch_light.omni_attenuation = 1.25
	torch_light.shadow_enabled = false
	torch_light.visible = false
	fp_rig.add_child(torch_light)

	# Crisp PS1 crescent slash streak in front of camera so knife slashes read unmistakably!
	fp_slash_arc = _build_fp_slash_arc()
	fp_slash_arc.position = Vector3(0.0, -0.06, -0.62)
	fp_slash_arc.visible = false
	fp_rig.add_child(fp_slash_arc)

	_disable_shadows_recursive(fp_rig)


func _build_torch_node(tname: String, is_fp: bool) -> Node3D:
	var root := Node3D.new()
	root.name = tname

	# 1. Charred gnarled hardwood handle
	var wood_mat := _make_ps1_pixel_mat(Color(0.24, 0.14, 0.08), 0.14, 711)
	var shaft_mi := MeshInstance3D.new()
	var shaft_cyl := CylinderMesh.new()
	shaft_cyl.top_radius = 0.030
	shaft_cyl.bottom_radius = 0.019
	shaft_cyl.height = 0.62
	shaft_cyl.radial_segments = 6
	shaft_mi.mesh = _make_faceted_mesh(shaft_cyl)
	shaft_mi.material_override = wood_mat
	shaft_mi.position = Vector3(0.0, 0.24, 0.0)
	root.add_child(shaft_mi)

	# 2. Rawhide leather wrap around grip & pitch collar
	var wrap_mat := _make_ps1_pixel_mat(Color(0.38, 0.22, 0.12), 0.12, 712)
	var wrap_mi := MeshInstance3D.new()
	var wrap_cyl := CylinderMesh.new()
	wrap_cyl.top_radius = 0.044
	wrap_cyl.bottom_radius = 0.033
	wrap_cyl.height = 0.12
	wrap_cyl.radial_segments = 6
	wrap_mi.mesh = _make_faceted_mesh(wrap_cyl)
	wrap_mi.material_override = wrap_mat
	wrap_mi.position = Vector3(0.0, 0.50, 0.0)
	root.add_child(wrap_mi)

	# 3. Glowing charred resin & ember bulb
	var coal_mat := StandardMaterial3D.new()
	coal_mat.albedo_color = Color(0.18, 0.08, 0.04)
	coal_mat.emission_enabled = true
	coal_mat.emission = Color(1.0, 0.36, 0.06)
	coal_mat.emission_energy_multiplier = 2.4
	coal_mat.roughness = 0.92
	var coal_mi := MeshInstance3D.new()
	var coal_sph := SphereMesh.new()
	coal_sph.radius = 0.052
	coal_sph.height = 0.115
	coal_sph.radial_segments = 7
	coal_sph.rings = 4
	coal_mi.mesh = coal_sph
	coal_mi.material_override = coal_mat
	coal_mi.position = Vector3(0.0, 0.57, 0.0)
	root.add_child(coal_mi)

	# 4. Soft volumetric crossed animated flame shader (zero angular solid yellow/orange cones!)
	var flame_mesh := _build_torch_flame_cards(0.145, 0.255)
	var outer_mi := MeshInstance3D.new()
	outer_mi.mesh = flame_mesh
	outer_mi.material_override = _make_torch_flame_shader_mat(0.0, 3.1, 1.55)
	outer_mi.position = Vector3(0.0, 0.57, 0.0)
	outer_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(outer_mi)

	var inner_mi := MeshInstance3D.new()
	inner_mi.mesh = _build_torch_flame_cards(0.085, 0.165)
	inner_mi.material_override = _make_torch_flame_shader_mat(2.1, 3.6, 1.35)
	inner_mi.position = Vector3(0.0, 0.58, 0.0)
	inner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(inner_mi)

	if is_fp:
		fp_torch_flame_outer = outer_mi
		fp_torch_flame_inner = inner_mi
		var sp := CPUParticles3D.new()
		sp.name = "TorchEmbers"
		sp.position = Vector3(0.0, 0.66, 0.0)
		sp.amount = 14
		sp.lifetime = 0.72
		sp.emitting = false
		var qm := QuadMesh.new()
		qm.size = Vector2(0.022, 0.022)
		var em_mat := StandardMaterial3D.new()
		em_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		em_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		em_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		em_mat.albedo_color = Color(1.0, 0.76, 0.24, 0.95)
		qm.material = em_mat
		sp.mesh = qm
		sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		sp.emission_sphere_radius = 0.045
		sp.direction = Vector3(0.0, 1.0, 0.0)
		sp.spread = 32.0
		sp.gravity = Vector3(0.0, 0.9, 0.0)
		sp.initial_velocity_min = 0.35
		sp.initial_velocity_max = 0.95
		root.add_child(sp)
		fp_torch_embers = sp

	return root


func is_torch_lit() -> bool:
	return (weapon_mode == WeaponMode.TORCH and ammo_in_hand and not is_swimming and not is_dead and not is_skinning and not is_takedown)


func _build_torch_flame_cards(width: float, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = width * 0.5
	for k in range(3):
		var ang: float = float(k) * (PI / 3.0)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var bl := -dir * hw
		var br :=  dir * hw
		var tl := -dir * (hw * 0.85) + Vector3(0.0, height, 0.0)
		var tr :=  dir * (hw * 0.85) + Vector3(0.0, height, 0.0)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)
		st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)
		st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)
		st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)
		st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	return st.commit()


func _make_torch_flame_shader_mat(seed_phase: float = 0.0, speed: float = 3.0, intensity: float = 1.5) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;
uniform float phase = 0.0;
uniform float speed = 3.0;
uniform float intensity = 1.5;
float h21(vec2 p) { p = fract(p * vec2(127.1, 311.7)); p += dot(p, p + 34.53); return fract(p.x * p.y); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y); }
void vertex() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float t = TIME * speed + phase;
	VERTEX.x += sin(t * 3.1 + h * 4.2) * 0.022 * h * h;
	VERTEX.z += cos(t * 2.6 + h * 3.4) * 0.018 * h * h;
}
void fragment() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float cx = abs(UV.x - 0.5) * 2.0;
	float t = TIME * speed + phase;
	float turb = vn(vec2(UV.x * 3.6, UV.y * 3.0 + t * 1.15)) * 0.65 + vn(vec2(UV.x * 6.5 - t * 0.3, UV.y * 5.2 + t * 1.85)) * 0.35;
	float w_env = mix(0.88, 0.10, pow(h, 0.78));
	float lat = 1.0 - smoothstep(w_env * 0.22, w_env, cx + (turb - 0.5) * 0.44 * (0.28 + h));
	float vfade = smoothstep(0.0, 0.14, h) * (1.0 - smoothstep(0.40, 0.96, h + (0.48 - turb) * 0.56));
	float fl = clamp(lat * vfade * (0.78 + turb * 0.80), 0.0, 1.0);
	if (fl < 0.04) discard;
	vec3 col = mix(vec3(0.76, 0.15, 0.03), vec3(0.94, 0.40, 0.08), smoothstep(0.14, 0.58, fl));
	col = mix(col, vec3(1.0, 0.88, 0.54), smoothstep(0.50, 0.92, fl * (1.0 - h * 0.55)));
	ALBEDO = col * intensity;
	ALPHA = smoothstep(0.04, 0.44, fl) * 0.88;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("phase", seed_phase)
	sm.set_shader_parameter("speed", speed)
	sm.set_shader_parameter("intensity", intensity)
	return sm


func _build_open_hand_node(hname: String, skin_mat: StandardMaterial3D, is_right: bool) -> Node3D:
	var sx: float = -1.0 if is_right else 1.0
	var hand := Node3D.new()
	hand.name = hname

	var palm_mi := MeshInstance3D.new()
	var palm_box := BoxMesh.new()
	palm_box.size = Vector3(0.072, 0.024, 0.082)
	palm_mi.mesh = _make_faceted_mesh(palm_box)
	palm_mi.material_override = skin_mat
	palm_mi.position = Vector3(0.0, 0.0, -0.042)
	hand.add_child(palm_mi)

	# 4 splayed bare fingers (thumb inward toward screen center!)
	var finger_specs := [
		[Vector3( 0.026 * sx,  0.002, -0.106), Vector3(0.014, 0.014, 0.068), Vector3( 2.0, -5.0 * sx, 0.0)],
		[Vector3( 0.008 * sx,  0.004, -0.114), Vector3(0.015, 0.015, 0.076), Vector3( 1.0,  0.0, 0.0)],
		[Vector3(-0.010 * sx,  0.002, -0.108), Vector3(0.014, 0.014, 0.070), Vector3( 0.0,  4.0 * sx, 0.0)],
		[Vector3(-0.027 * sx, -0.002, -0.096), Vector3(0.012, 0.013, 0.056), Vector3(-2.0,  9.0 * sx, 0.0)],
	]
	for fs in finger_specs:
		var f_mi := MeshInstance3D.new()
		var f_box := BoxMesh.new()
		f_box.size = fs[1]
		f_mi.mesh = _make_faceted_mesh(f_box)
		f_mi.material_override = skin_mat
		f_mi.position = fs[0]
		f_mi.rotation_degrees = fs[2]
		hand.add_child(f_mi)

	var thumb_mi := MeshInstance3D.new()
	var thumb_box := BoxMesh.new()
	thumb_box.size = Vector3(0.016, 0.016, 0.056)
	thumb_mi.mesh = _make_faceted_mesh(thumb_box)
	thumb_mi.material_override = skin_mat
	thumb_mi.position = Vector3(0.046 * sx, -0.012, -0.052)
	thumb_mi.rotation_degrees = Vector3(-14.0, -34.0 * sx, 12.0 * sx)
	hand.add_child(thumb_mi)
	return hand


func _setup_surface_splash_particles() -> void:
	# White frothy splash mist around the sweeping hands when swimming across water surface
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for py in range(16):
		for px in range(16):
			var nx: float = (float(px) - 7.5) / 7.5
			var ny: float = (float(py) - 7.5) / 7.5
			var d: float = sqrt(nx * nx + ny * ny)
			var a: float = pow(clampf(1.0 - d, 0.0, 1.0), 1.45)
			img.set_pixel(px, py, Color(0.92, 0.97, 0.96, a))
	mat.albedo_texture = ImageTexture.create_from_image(img)

	var quad := QuadMesh.new()
	quad.size = Vector2(0.28, 0.28)
	quad.material = mat

	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.90, 0.96, 0.95, 0.0),
		Color(0.92, 0.97, 0.96, 0.58),
		Color(0.76, 0.88, 0.86, 0.28),
		Color(0.70, 0.84, 0.82, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.16, 0.62, 1.0])

	surface_splash_particles = CPUParticles3D.new()
	surface_splash_particles.name = "SwimSplashFX"
	surface_splash_particles.top_level = true
	surface_splash_particles.mesh = quad
	surface_splash_particles.amount = 28
	surface_splash_particles.lifetime = 0.62
	surface_splash_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	surface_splash_particles.emission_box_extents = Vector3(0.55, 0.04, 0.35)
	surface_splash_particles.direction = Vector3(0.0, 1.0, 0.0)
	surface_splash_particles.spread = 55.0
	surface_splash_particles.gravity = Vector3(0.0, -5.2, 0.0)
	surface_splash_particles.initial_velocity_min = 0.65
	surface_splash_particles.initial_velocity_max = 1.65
	surface_splash_particles.scale_amount_min = 0.55
	surface_splash_particles.scale_amount_max = 1.45
	surface_splash_particles.color_ramp = grad
	surface_splash_particles.emitting = false
	add_child(surface_splash_particles)


func _setup_carve_fx_particles() -> void:
	# Crimson & fur puff burst spawned over carcass on each knife slice while skinning!
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	for py in range(12):
		for px in range(12):
			var nx: float = (float(px) - 5.5) / 5.5
			var ny: float = (float(py) - 5.5) / 5.5
			var d: float = sqrt(nx * nx + ny * ny)
			var a: float = pow(clampf(1.0 - d, 0.0, 1.0), 1.4)
			img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	mat.albedo_texture = ImageTexture.create_from_image(img)

	var quad := QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	quad.material = mat

	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.72, 0.08, 0.06, 0.92),
		Color(0.54, 0.09, 0.07, 0.72),
		Color(0.32, 0.18, 0.12, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])

	carve_fx_particles = CPUParticles3D.new()
	carve_fx_particles.name = "CarveFX"
	carve_fx_particles.top_level = true
	carve_fx_particles.mesh = quad
	carve_fx_particles.amount = 18
	carve_fx_particles.lifetime = 0.48
	carve_fx_particles.one_shot = true
	carve_fx_particles.explosiveness = 0.85
	carve_fx_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	carve_fx_particles.emission_sphere_radius = 0.16
	carve_fx_particles.direction = Vector3(0.0, 1.0, 0.0)
	carve_fx_particles.spread = 65.0
	carve_fx_particles.gravity = Vector3(0.0, -7.8, 0.0)
	carve_fx_particles.initial_velocity_min = 0.9
	carve_fx_particles.initial_velocity_max = 2.4
	carve_fx_particles.scale_amount_min = 0.65
	carve_fx_particles.scale_amount_max = 1.45
	carve_fx_particles.color_ramp = grad
	carve_fx_particles.emitting = false
	add_child(carve_fx_particles)


func _setup_combat_vfx_pools() -> void:
	# 1. Blood splatter burst pool (4 reusable CPUParticles3D nodes so rapid hits never clip each other!)
	var b_mat := StandardMaterial3D.new()
	b_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	b_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	b_mat.billboard_keep_scale = true
	b_mat.vertex_color_use_as_albedo = true
	b_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var b_img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for py in range(16):
		for px in range(16):
			var nx: float = (float(px) - 7.5) / 7.5
			var ny: float = (float(py) - 7.5) / 7.5
			var d: float = sqrt(nx * nx + ny * ny)
			var a: float = pow(clampf(1.0 - d, 0.0, 1.0), 1.25)
			b_img.set_pixel(px, py, Color(1.0, 1.0, 1.0, a))
	b_mat.albedo_texture = ImageTexture.create_from_image(b_img)

	var b_quad := QuadMesh.new()
	b_quad.size = Vector2(0.18, 0.18)
	b_quad.material = b_mat

	var b_grad := Gradient.new()
	b_grad.colors = PackedColorArray([
		Color(0.86, 0.06, 0.05, 0.98),
		Color(0.62, 0.04, 0.04, 0.90),
		Color(0.32, 0.02, 0.02, 0.0),
	])
	b_grad.offsets = PackedFloat32Array([0.0, 0.50, 1.0])

	var is_web_fx: bool = OS.has_feature("web")
	for i in range(2 if is_web_fx else 4):
		var bp := CPUParticles3D.new()
		bp.name = "BloodBurst_%d" % i
		bp.top_level = true
		bp.mesh = b_quad
		bp.amount = 12 if is_web_fx else 24
		bp.lifetime = 0.48 if is_web_fx else 0.52
		bp.one_shot = true
		bp.explosiveness = 0.92
		bp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		bp.emission_sphere_radius = 0.08
		bp.spread = 52.0
		bp.gravity = Vector3(0.0, -11.5, 0.0)
		bp.initial_velocity_min = 1.6
		bp.initial_velocity_max = 4.6
		bp.scale_amount_min = 0.55
		bp.scale_amount_max = 1.55
		bp.color_ramp = b_grad
		bp.emitting = false
		add_child(bp)
		blood_pool.append(bp)

	# Ground blood splatter decal material (irregular dark crimson blotch!)
	var d_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 6661
	var blobs: Array[Vector3] = [Vector3(16, 16, 9.0)]
	for _k in range(7):
		var ang: float = rng.randf_range(0.0, TAU)
		var dist: float = rng.randf_range(5.0, 12.5)
		blobs.append(Vector3(16.0 + cos(ang) * dist, 16.0 + sin(ang) * dist, rng.randf_range(2.2, 5.2)))
	for py in range(32):
		for px in range(32):
			var inside: float = 0.0
			for bl in blobs:
				var dd: float = Vector2(float(px) - bl.x, float(py) - bl.y).length() / bl.z
				inside = maxf(inside, clampf(1.0 - dd, 0.0, 1.0))
			if inside > 0.08:
				var shade: float = lerpf(0.32, 0.72, inside)
				d_img.set_pixel(px, py, Color(shade, 0.03, 0.02, clampf(inside * 2.2, 0.0, 0.88)))
			else:
				d_img.set_pixel(px, py, Color(0.0, 0.0, 0.0, 0.0))
	blood_decal_mat = StandardMaterial3D.new()
	blood_decal_mat.albedo_texture = ImageTexture.create_from_image(d_img)
	blood_decal_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blood_decal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if is_web_fx else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	blood_decal_mat.roughness = 0.38
	blood_decal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	blood_decal_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	# 2. Environment impact FX pool (sparks on rock/ice, bark chips on wood/trees, dust on dirt!)
	var e_mat := StandardMaterial3D.new()
	e_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	e_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	e_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	e_mat.billboard_keep_scale = true
	e_mat.vertex_color_use_as_albedo = true
	e_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	e_mat.albedo_texture = b_mat.albedo_texture

	var e_quad := QuadMesh.new()
	e_quad.size = Vector2(0.11, 0.11)
	e_quad.material = e_mat

	env_spark_grad = Gradient.new()
	env_spark_grad.colors = PackedColorArray([Color(1.0, 0.96, 0.72, 1.0), Color(1.0, 0.62, 0.16, 0.92), Color(0.75, 0.68, 0.60, 0.0)])
	env_spark_grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])

	env_wood_grad = Gradient.new()
	env_wood_grad.colors = PackedColorArray([Color(0.54, 0.36, 0.18, 1.0), Color(0.36, 0.22, 0.10, 0.88), Color(0.24, 0.16, 0.09, 0.0)])
	env_wood_grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])

	env_dirt_grad = Gradient.new()
	env_dirt_grad.colors = PackedColorArray([Color(0.68, 0.58, 0.44, 0.88), Color(0.52, 0.44, 0.34, 0.58), Color(0.42, 0.36, 0.28, 0.0)])
	env_dirt_grad.offsets = PackedFloat32Array([0.0, 0.50, 1.0])

	for i in range(2 if is_web_fx else 3):
		var ep := CPUParticles3D.new()
		ep.name = "EnvImpactFX_%d" % i
		ep.top_level = true
		ep.mesh = e_quad
		ep.amount = 10 if is_web_fx else 16
		ep.lifetime = 0.42
		ep.one_shot = true
		ep.explosiveness = 0.94
		ep.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		ep.emission_sphere_radius = 0.06
		ep.spread = 62.0
		ep.gravity = Vector3(0.0, -9.8, 0.0)
		ep.initial_velocity_min = 1.4
		ep.initial_velocity_max = 4.2
		ep.scale_amount_min = 0.55
		ep.scale_amount_max = 1.45
		ep.color_ramp = env_dirt_grad
		ep.emitting = false
		add_child(ep)
		env_fx_pool.append(ep)


func _spawn_blood_burst(hit_pos: Vector3, hit_norm: Vector3, heavy: bool = false) -> void:
	if not blood_pool.is_empty():
		var bp: CPUParticles3D = blood_pool[blood_pool_idx]
		blood_pool_idx = (blood_pool_idx + 1) % blood_pool.size()
		bp.global_position = hit_pos
		var d: Vector3 = hit_norm.normalized() if hit_norm.length_squared() > 0.01 else Vector3.UP
		bp.direction = (d + Vector3(0.0, 0.35, 0.0)).normalized()
		# Never mutate bp.amount on WebGL2 (avoids mid-combat CPUParticles3D buffer reallocation hitch!)
		if not OS.has_feature("web"):
			bp.amount = 30 if heavy else 20
		bp.restart()
		bp.emitting = true

	# Paint a lingering irregular blood blotch on the ground below the wounded/killed mob!
	# Only exclude nearby mobs within 5m of hit_pos (avoids scanning 270+ mobs across the 1km map on every hit!)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(hit_pos + Vector3(0.0, 0.35, 0.0), hit_pos - Vector3(0.0, 5.5, 0.0))
	var excl_rids: Array[RID] = [get_rid()]
	for mn in get_tree().get_nodes_in_group("demo_mobs"):
		if not (mn is Node3D) or (mn as Node3D).global_position.distance_squared_to(hit_pos) > 25.0:
			continue
		if mn is CollisionObject3D:
			excl_rids.append((mn as CollisionObject3D).get_rid())
		var mb := (mn as Node).get_node_or_null("MobBody")
		if mb == null:
			mb = (mn as Node).get_node_or_null("EnemyBody")
		if mb is CollisionObject3D:
			excl_rids.append((mb as CollisionObject3D).get_rid())
	q.exclude = excl_rids
	var ghit := space.intersect_ray(q)
	if not ghit.is_empty() and blood_decal_mat != null:
		var dec := MeshInstance3D.new()
		dec.name = "BloodDecal"
		var pm := PlaneMesh.new()
		var sz: float = randf_range(0.58, 0.96) if heavy else randf_range(0.36, 0.62)
		pm.size = Vector2(sz, sz)
		dec.mesh = pm
		dec.material_override = blood_decal_mat
		dec.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dec.top_level = true
		var gpos: Vector3 = ghit["position"]
		var gn: Vector3 = (ghit["normal"] as Vector3).normalized()
		var ref: Vector3 = Vector3.FORWARD if absf(gn.dot(Vector3.FORWARD)) < 0.92 else Vector3.RIGHT
		var x_ax: Vector3 = ref.cross(gn).normalized()
		var z_ax: Vector3 = x_ax.cross(gn).normalized()
		get_parent().add_child(dec)
		dec.global_position = gpos + gn * 0.03
		dec.global_basis = Basis(x_ax, gn, z_ax).rotated(gn, randf_range(0.0, TAU))
		blood_decals.append(dec)
		var max_decals: int = 8 if OS.has_feature("web") else 26
		if blood_decals.size() > max_decals:
			var old_d: MeshInstance3D = blood_decals.pop_front()
			if is_instance_valid(old_d):
				old_d.queue_free()


func _spawn_env_impact_fx(hit_pos: Vector3, hit_norm: Vector3, col_obj: Object) -> String:
	var surface_kind: String = "dirt"
	if col_obj is Node:
		var cur: Node = col_obj as Node
		var check_names: String = ""
		for _step in range(3):
			if cur == null:
				break
			check_names += " " + String(cur.name)
			cur = cur.get_parent()
		if "Rock" in check_names or "Boulder" in check_names or "Ice" in check_names or "Glacier" in check_names or "Cave" in check_names or "Cliff" in check_names or "Obsidian" in check_names:
			surface_kind = "stone"
		elif "Tree" in check_names or "Hut" in check_names or "Tent" in check_names or "Stake" in check_names or "Totem" in check_names or "Pyre" in check_names or "Pine" in check_names:
			surface_kind = "wood"

	if not env_fx_pool.is_empty():
		var ep: CPUParticles3D = env_fx_pool[env_fx_idx]
		env_fx_idx = (env_fx_idx + 1) % env_fx_pool.size()
		ep.global_position = hit_pos + hit_norm * 0.04
		var d: Vector3 = hit_norm.normalized() if hit_norm.length_squared() > 0.01 else Vector3.UP
		ep.direction = (d + Vector3(0.0, 0.28, 0.0)).normalized()
		if surface_kind == "stone":
			ep.color_ramp = env_spark_grad
			ep.initial_velocity_min = 2.6
			ep.initial_velocity_max = 5.4
		elif surface_kind == "wood":
			ep.color_ramp = env_wood_grad
			ep.initial_velocity_min = 1.6
			ep.initial_velocity_max = 3.8
		else:
			ep.color_ramp = env_dirt_grad
			ep.initial_velocity_min = 1.1
			ep.initial_velocity_max = 2.6
		ep.restart()
		ep.emitting = true

	var sfx_id: String = "combat/hit_wood" if surface_kind == "wood" else "combat/hit_stone"
	var sfx_db: float = -2.0 if surface_kind != "dirt" else -6.5
	AudioManager.play_sfx_3d(sfx_id, hit_pos, sfx_db, 0.12, 36.0, 0.06)
	return surface_kind


func _update_mob_hp_bar(mob: Node3D) -> void:
	# Overhead red HP bars are removed for all wildlife & regular/elite enemies.
	# Only the Final Human Boss retains the dedicated top-center FarCryBossBar HUD!
	if mob == null or not is_instance_valid(mob):
		return
	var bar_root := mob.get_node_or_null("MobHPBar") as Node3D
	if bar_root != null:
		bar_root.visible = false
		bar_root.queue_free()


func _build_fp_slash_arc() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 8
	var inner_r: float = 0.22
	var outer_r: float = 0.34
	var pts_in: Array[Vector3] = []
	var pts_out: Array[Vector3] = []
	for i in range(segs + 1):
		var t: float = float(i) / float(segs)
		var ang: float = lerpf(-0.95, 0.95, t)
		var taper: float = sin(t * PI)
		var r_o: float = lerpf(inner_r + 0.01, outer_r, taper)
		var z_curve: float = -0.10 * taper
		pts_in.append(Vector3(sin(ang) * inner_r, cos(ang) * inner_r * 0.28 - 0.04, z_curve))
		pts_out.append(Vector3(sin(ang) * r_o, cos(ang) * r_o * 0.28 - 0.04, z_curve - 0.03))
	for i in range(segs):
		st.add_vertex(pts_in[i])
		st.add_vertex(pts_out[i])
		st.add_vertex(pts_out[i + 1])
		st.add_vertex(pts_in[i])
		st.add_vertex(pts_out[i + 1])
		st.add_vertex(pts_in[i + 1])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "FP_SlashArc"
	mi.mesh = st.commit()
	fp_slash_mat = StandardMaterial3D.new()
	fp_slash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fp_slash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fp_slash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fp_slash_mat.albedo_color = Color(0.96, 0.92, 0.82, 0.0)
	mi.material_override = fp_slash_mat
	return mi


func _load_weapon_into(parent: Node, path: String, wname: String, offset: Vector3, rot_deg: Vector3, scl: Vector3) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var w := ps.instantiate() as Node3D
	w.name = wname
	w.position = offset
	w.rotation_degrees = rot_deg
	w.scale = scl
	_apply_ps1_nearest(w)
	parent.add_child(w)
	return w


func _setup_aim_arc() -> void:
	# Pool of crisp glowing dots showing live ballistic trajectory while holding Right-Click Aim!
	var dot_mat := StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.albedo_color = Color(1.0, 0.88, 0.56, 0.85)
	dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dot_mat.no_depth_test = false

	var dot_mesh := SphereMesh.new()
	dot_mesh.radius = 0.024
	dot_mesh.height = 0.048
	dot_mesh.radial_segments = 5
	dot_mesh.rings = 3

	for i in range(18):
		var mi := MeshInstance3D.new()
		mi.mesh = dot_mesh
		mi.material_override = dot_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		arc_dots.append(mi)


func _throw_params(mode: int) -> Dictionary:
	match mode:
		WeaponMode.KNIFE:
			return {"speed": KNIFE_SPEED * (1.12 if knife_tier >= 1 else 1.0), "grav_mult": KNIFE_GRAV_MULT}
		WeaponMode.PEBBLE:
			return {"speed": PEBBLE_SPEED, "grav_mult": PEBBLE_GRAV_MULT}
		WeaponMode.BAIT:
			return {"speed": 21.0, "grav_mult": 0.92}
		_:
			return {"speed": SPEAR_SPEED * (1.15 if spear_tier >= 1 else 1.0), "grav_mult": SPEAR_GRAV_MULT * (0.85 if spear_tier >= 1 else 1.0)}


func _build_meat_bait_mesh(mname: String, rad: float = 0.14) -> Node3D:
	var root_b := Node3D.new()
	root_b.name = mname
	var chunk := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = rad
	sph.height = rad * 1.45
	sph.radial_segments = 6
	sph.rings = 3
	chunk.mesh = _make_faceted_mesh(sph)
	chunk.scale = Vector3(1.15, 0.75, 1.35)
	var m_mat := StandardMaterial3D.new()
	m_mat.albedo_color = Color(0.68, 0.14, 0.11)
	m_mat.roughness = 0.85
	chunk.material_override = m_mat
	chunk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_b.add_child(chunk)
	var bone := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = rad * 0.24
	bc.bottom_radius = rad * 0.24
	bc.height = rad * 2.2
	bc.radial_segments = 5
	bone.mesh = bc
	bone.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	var b_mat := StandardMaterial3D.new()
	b_mat.albedo_color = Color(0.92, 0.88, 0.76)
	b_mat.roughness = 0.9
	bone.material_override = b_mat
	bone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root_b.add_child(bone)
	return root_b


func _has_perk(perk_id: String) -> bool:
	var p := get_parent()
	if p != null:
		var gf: Variant = p.get("game_flow")
		if gf != null and gf.has_method("has_perk"):
			return bool(gf.call("has_perk", perk_id))
	return false


func _is_night_now() -> bool:
	var p := get_parent()
	if p != null:
		var nf: float = float(p.get("cur_night_factor"))
		return nf >= 0.45
	return false


func _compute_damage_mult(target_mob: Node3D, is_hs: bool) -> float:
	var mult: float = 1.0
	if is_hs and well_rested_timer > 0.0:
		mult *= 1.20
	if _has_perk("shadow_1") and _is_night_now():
		mult *= 1.25
	if _has_perk("hunter_2") and target_mob != null:
		var sp_t: String = String(target_mob.get_meta("species", ""))
		var is_b: bool = bool(target_mob.get_meta("is_boss", false))
		if is_b or sp_t in ["mammoth", "rhino", "bear", "sabertooth", "lion"]:
			mult *= 1.25
	return mult


func _find_hit_mob(col_obj: Object) -> Node3D:
	if not (col_obj is Node):
		return null
	var cur: Node = col_obj as Node
	while cur != null:
		if cur is Node3D and cur.is_in_group("demo_mobs"):
			return cur as Node3D
		cur = cur.get_parent()
	return null


func _detect_hit_zone(hit: Dictionary) -> String:
	var col: Object = hit.get("collider", null)
	if not (col is CollisionObject3D):
		return "torso"
	var shape_idx: int = int(hit.get("shape", -1))
	if shape_idx < 0:
		return "torso"
	var co := col as CollisionObject3D
	var owner_id: int = co.shape_find_owner(shape_idx)
	if owner_id < 0:
		return "torso"
	var shape_owner: Object = co.shape_owner_get_owner(owner_id)
	if shape_owner is Node:
		var sname: String = String((shape_owner as Node).name)
		if "Head" in sname:
			return "head"
		if "Leg" in sname:
			return "legs"
	return "torso"


func _emit_noise(pos: Vector3, radius: float, kind: String) -> void:
	var p := get_parent()
	if p != null and p.has_method("emit_game_noise"):
		p.call("emit_game_noise", pos, radius, self, kind)


func _compute_throw_solution(kind: int) -> Dictionary:
	# Unified FPS convergence solver shared by BOTH the aim trajectory dots and projectile launch!
	# Guarantees thrown spears/knives/pebbles converge dead-center onto the exact crosshair target.
	var params: Dictionary = _throw_params(kind)
	var speed: float = float(params["speed"])
	var g: float = GRAVITY * float(params["grav_mult"])

	var cam_pos: Vector3 = camera.global_position
	var right: Vector3 = camera.global_transform.basis.x.normalized()
	var up: Vector3 = camera.global_transform.basis.y.normalized()
	var fwd: Vector3 = -camera.global_transform.basis.z.normalized()

	var space := get_world_3d().direct_space_state
	var excl: Array[RID] = [get_rid()]

	# 1. Exact center-crosshair target point
	var q_aim := PhysicsRayQueryParameters3D.create(cam_pos, cam_pos + fwd * 80.0)
	q_aim.exclude = excl
	var aim_hit := space.intersect_ray(q_aim)
	var aim_dist: float = 45.0
	var aim_pt: Vector3 = cam_pos + fwd * aim_dist
	if not aim_hit.is_empty():
		var hp: Vector3 = aim_hit["position"]
		var d_hit: float = cam_pos.distance_to(hp)
		if d_hit >= 0.20:
			aim_pt = hp
			aim_dist = d_hit

	# 2. Hand launch origin (pulled smoothly toward center at point-blank range so close shots never miss right!)
	var close_blend: float = clampf((aim_dist - 0.8) / 2.2, 0.0, 1.0)
	var side_off: float = (0.18 if kind == WeaponMode.SPEAR else 0.16) * close_blend
	var y_off: float = (0.04 if kind == WeaponMode.SPEAR else -0.06) * close_blend
	var f_off: float = minf(0.32, aim_dist * 0.35)
	var raw_origin: Vector3 = cam_pos + right * side_off + up * y_off + fwd * f_off

	# 3. Guard against spawning inside or past a close obstacle/mob/tree
	var immediate_hit: Dictionary = {}
	var origin: Vector3 = raw_origin
	var q_clear := PhysicsRayQueryParameters3D.create(cam_pos, raw_origin)
	q_clear.exclude = excl
	var clear_hit := space.intersect_ray(q_clear)
	if not clear_hit.is_empty():
		origin = cam_pos + fwd * 0.08
		immediate_hit = clear_hit
	elif not aim_hit.is_empty() and aim_dist < 0.72:
		origin = cam_pos + fwd * 0.08
		immediate_hit = aim_hit

	# 4. Gravity-compensated ballistic velocity converging directly onto aim_pt (2 iterations)
	var to_target: Vector3 = aim_pt - origin
	var t_flight: float = clampf(to_target.length() / speed, 0.01, 0.90)
	var aim_vec: Vector3 = to_target + Vector3(0.0, 0.5 * g * t_flight * t_flight, 0.0)
	if aim_dist <= 35.0:
		t_flight = clampf(aim_vec.length() / speed, 0.01, 1.65)
		aim_vec = to_target + Vector3(0.0, 0.5 * g * t_flight * t_flight, 0.0)

	var dir: Vector3 = aim_vec.normalized() if aim_vec.length_squared() > 0.0001 else fwd
	return {
		"origin": origin,
		"dir": dir,
		"vel": dir * speed,
		"grav": g,
		"grav_mult": float(params["grav_mult"]),
		"aim_pt": aim_pt,
		"immediate_hit": immediate_hit,
	}


func _update_aim_arc() -> void:
	var wkey_arc: String = _weapon_inv_key(weapon_mode)
	var has_throw_ammo: bool = ammo_in_hand or (respawn_weapon_timer > 0.0 and wkey_arc != "" and int(inv.get(wkey_arc, 0)) > 0)
	var show_arc: bool = is_aiming and has_throw_ammo and not is_dead and not is_swimming and weapon_mode in [WeaponMode.KNIFE, WeaponMode.SPEAR, WeaponMode.PEBBLE, WeaponMode.BAIT]
	if not show_arc:
		for d in arc_dots:
			d.visible = false
		return

	var sol: Dictionary = _compute_throw_solution(weapon_mode)
	var p0: Vector3 = sol["origin"]
	var v0: Vector3 = sol["vel"]
	var g: float = float(sol["grav"])

	var space := get_world_3d().direct_space_state
	var hit_t: float = 999.0
	var prev_p: Vector3 = p0
	var excl: Array[RID] = [get_rid()]
	for i in range(arc_dots.size()):
		var t: float = 0.05 + 0.065 * float(i)
		var pos: Vector3 = p0 + v0 * t + Vector3(0.0, -0.5 * g * t * t, 0.0)
		var q := PhysicsRayQueryParameters3D.create(prev_p, pos)
		q.exclude = excl
		var hit := space.intersect_ray(q)
		var dot_mi: MeshInstance3D = arc_dots[i]
		if t > hit_t:
			dot_mi.visible = false
		elif not hit.is_empty():
			dot_mi.global_position = hit["position"]
			dot_mi.scale = Vector3.ONE * 1.9
			dot_mi.visible = true
			hit_t = t
		elif p0.distance_to(pos) < 0.45:
			dot_mi.visible = false
		else:
			dot_mi.global_position = pos
			var s_dist: float = clampf(0.42 + float(i) * 0.08, 0.42, 1.45)
			dot_mi.scale = Vector3.ONE * s_dist
			dot_mi.visible = true
		prev_p = pos


func _idle_anim() -> String:
	if weapon_mode == WeaponMode.SPEAR and ammo_in_hand and anim_player != null and anim_player.has_animation("Spear_Idle"):
		return "Spear_Idle"
	return "Idle"


func _walk_anim() -> String:
	if weapon_mode == WeaponMode.SPEAR and ammo_in_hand and anim_player != null and anim_player.has_animation("Spear_Walk"):
		return "Spear_Walk"
	return "Walk"


func _run_anim() -> String:
	if weapon_mode == WeaponMode.SPEAR and ammo_in_hand and anim_player != null and anim_player.has_animation("Spear_Run"):
		return "Spear_Run"
	return "Run"


func _weapon_inv_key(mode: int) -> String:
	match mode:
		WeaponMode.KNIFE:
			return "knife"
		WeaponMode.SPEAR:
			return "spear"
		WeaponMode.PEBBLE:
			return "stone"
		WeaponMode.TORCH:
			return "torch"
		WeaponMode.CLUB:
			return "__club__"
		WeaponMode.BAIT:
			return "meat"
		_:
			return ""


func get_item_count(item_id: String) -> int:
	return int(inv.get(item_id, 0))


func get_item_max(item_id: String) -> int:
	if ITEM_CAPS_BY_LEVEL.has(item_id):
		var caps: Array = ITEM_CAPS_BY_LEVEL[item_id]
		return int(caps[clampi(pouch_level, 0, POUCH_MAX_LEVEL)])
	return 99


func is_item_full(item_id: String) -> bool:
	return get_item_count(item_id) >= get_item_max(item_id)


func _notify_toast(msg: String, col: Color = Color(1.0, 0.92, 0.72)) -> void:
	var p := get_parent()
	if p != null and p.has_method("show_toast"):
		p.call("show_toast", msg, col)


func add_item(item_id: String, amt: int = 1) -> int:
	var cur: int = int(inv.get(item_id, 0))
	var cap: int = get_item_max(item_id)
	var new_val: int = clampi(cur + amt, 0, cap)
	var added: int = maxi(0, new_val - cur)
	inv[item_id] = new_val
	# Auto-draw weapon if player is currently holding that empty slot!
	if added > 0 and ((item_id == "knife" and weapon_mode == WeaponMode.KNIFE) or (item_id == "spear" and weapon_mode == WeaponMode.SPEAR) or (item_id == "stone" and weapon_mode == WeaponMode.PEBBLE) or (item_id == "meat" and weapon_mode == WeaponMode.BAIT)):
		if not ammo_in_hand and int(inv[item_id]) > 0:
			ammo_in_hand = true
			respawn_weapon_timer = 0.0
			vm_equip_drop = 0.22
			_refresh_weapon_label()
			_sync_weapon_visibility()
	return added


func get_next_pouch_cost() -> int:
	if pouch_level >= POUCH_MAX_LEVEL:
		return 0
	return int(POUCH_UPGRADE_COSTS[pouch_level])


func can_upgrade_pouch() -> bool:
	if pouch_level >= POUCH_MAX_LEVEL:
		return false
	return get_item_count("goat_hide") >= get_next_pouch_cost()


func upgrade_pouch() -> bool:
	if pouch_level >= POUCH_MAX_LEVEL:
		_notify_toast("POUCH ALREADY MAX LEVEL", Color(0.95, 0.88, 0.60))
		return false
	var cost: int = get_next_pouch_cost()
	if get_item_count("goat_hide") < cost:
		_notify_toast("NEED %d GOAT HIDE TO UPGRADE POUCH" % cost, Color(1.0, 0.45, 0.36))
		return false
	inv["goat_hide"] = maxi(0, int(inv.get("goat_hide", 0)) - cost)
	pouch_level += 1
	AudioManager.play_sfx_2d("ui/ui_craft", -1.5, 0.05, 0.12)
	_notify_toast(
		"POUCH LV.%d — SPEAR %d | STONE %d | KNIFE %d | MEAT %d" % [
			pouch_level,
			get_item_max("spear"),
			get_item_max("stone"),
			get_item_max("knife"),
			get_item_max("meat"),
		],
		Color(0.76, 0.96, 0.64)
	)
	return true


func can_craft_armor(armor_id: String) -> bool:
	if not ARMOR_RECIPES.has(armor_id):
		return false
	var spec: Dictionary = ARMOR_RECIPES[armor_id]
	var target_armor: float = float(spec["armor"])
	if player_armor >= target_armor - 0.1:
		return false
	var rec: Dictionary = spec["recipe"]
	for req_id in rec.keys():
		if get_item_count(String(req_id)) < int(rec[req_id]):
			return false
	return true


func craft_armor(armor_id: String) -> bool:
	if not ARMOR_RECIPES.has(armor_id):
		return false
	var spec: Dictionary = ARMOR_RECIPES[armor_id]
	var target_armor: float = float(spec["armor"])
	if player_armor >= target_armor - 0.1:
		_notify_toast("ARMOR ALREADY ACTIVE · %.0f" % player_armor, Color(0.95, 0.88, 0.60))
		return false
	var rec: Dictionary = spec["recipe"]
	for req_id in rec.keys():
		if get_item_count(String(req_id)) < int(rec[req_id]):
			_notify_toast("NOT ENOUGH MATERIALS", Color(1.0, 0.45, 0.36))
			return false
	for req_id in rec.keys():
		inv[req_id] = maxi(0, int(inv.get(req_id, 0)) - int(rec[req_id]))
	armor_tier = int(spec["tier"])
	player_max_armor = target_armor
	player_armor = target_armor
	AudioManager.play_sfx_2d("ui/ui_craft", -1.0, 0.05, 0.12)
	_notify_toast("EQUIPPED %s · +%.0f ARMOR" % [String(spec["name"]).to_upper(), target_armor], Color(0.84, 0.96, 1.0) if armor_tier >= 2 else Color(1.0, 0.84, 0.48))
	return true


func can_craft(item_id: String) -> bool:
	if not CRAFT_RECIPES.has(item_id):
		return false
	if is_item_full(item_id):
		return false
	var rec: Dictionary = CRAFT_RECIPES[item_id]
	for req_id in rec.keys():
		if int(inv.get(req_id, 0)) < int(rec[req_id]):
			return false
	return true


func craft_item(item_id: String) -> bool:
	if is_item_full(item_id):
		_notify_toast("%s FULL %d/%d — UPGRADE POUCH" % [item_id.to_upper(), get_item_count(item_id), get_item_max(item_id)], Color(1.0, 0.68, 0.34))
		return false
	if not can_craft(item_id):
		_notify_toast("NOT ENOUGH MATERIALS", Color(1.0, 0.45, 0.36))
		return false
	var rec: Dictionary = CRAFT_RECIPES[item_id]
	for req_id in rec.keys():
		inv[req_id] = maxi(0, int(inv.get(req_id, 0)) - int(rec[req_id]))
	add_item(item_id, 1)
	AudioManager.play_sfx_2d("ui/ui_craft", -2.0, 0.06, 0.10)
	if item_id == "knife":
		_notify_toast("CRAFTED +1 STONE KNIFE", Color(0.72, 0.96, 0.62))
		if weapon_mode == WeaponMode.KNIFE or weapon_mode == WeaponMode.NONE or not ammo_in_hand:
			_equip_weapon(WeaponMode.KNIFE)
	elif item_id == "spear":
		_notify_toast("CRAFTED +1 STONE SPEAR", Color(0.72, 0.96, 0.62))
		if weapon_mode == WeaponMode.SPEAR or weapon_mode == WeaponMode.NONE or not ammo_in_hand:
			_equip_weapon(WeaponMode.SPEAR)
	elif item_id == "torch":
		_notify_toast("CRAFTED +1 FIRE TORCH", Color(1.0, 0.76, 0.36))
		if weapon_mode == WeaponMode.TORCH or weapon_mode == WeaponMode.NONE or not ammo_in_hand:
			_equip_weapon(WeaponMode.TORCH)
	_refresh_weapon_label()
	_sync_weapon_visibility()
	return true


func _is_in_active_boss_fight() -> bool:
	var tree := get_tree()
	if tree == null:
		return false
	for b in tree.get_nodes_in_group("demo_bosses"):
		if not (b is Node3D) or not is_instance_valid(b):
			continue
		if bool((b as Node3D).get_meta("is_dead", false)):
			continue
		var tgt: Variant = b.get("target_node")
		var engaged: bool = (tgt == self) or (b.has_method("get_threat_level") and int(b.call("get_threat_level")) >= 2)
		if engaged:
			return true
	return false


func can_craft_weapon_upgrade(upg_id: String) -> bool:
	if not WEAPON_UPGRADE_RECIPES.has(upg_id):
		return false
	if upg_id == "fang_knife" and knife_tier >= 1:
		return false
	if upg_id == "horned_spear" and spear_tier >= 1:
		return false
	if upg_id == "heavy_club" and has_heavy_club:
		return false
	var rec: Dictionary = WEAPON_UPGRADE_RECIPES[upg_id]["recipe"]
	for req_id in rec.keys():
		if get_item_count(String(req_id)) < int(rec[req_id]):
			return false
	return true


func craft_weapon_upgrade(upg_id: String) -> bool:
	if not WEAPON_UPGRADE_RECIPES.has(upg_id):
		return false
	if not can_craft_weapon_upgrade(upg_id):
		_notify_toast("NOT ENOUGH MATERIALS OR ALREADY CRAFTED", Color(1.0, 0.45, 0.36))
		return false
	var spec: Dictionary = WEAPON_UPGRADE_RECIPES[upg_id]
	var rec: Dictionary = spec["recipe"]
	for req_id in rec.keys():
		inv[req_id] = maxi(0, int(inv.get(req_id, 0)) - int(rec[req_id]))
	if upg_id == "fang_knife":
		knife_tier = 1
		if int(inv.get("knife", 0)) < 2:
			add_item("knife", 2)
		_notify_toast("FORGED FANG KNIFE · +25% DMG & TAKEDOWN HEALS!", Color(1.0, 0.86, 0.42))
	elif upg_id == "horned_spear":
		spear_tier = 1
		if int(inv.get("spear", 0)) < 2:
			add_item("spear", 2)
		_notify_toast("FORGED HORNED SPEAR · +35% DMG & PIERCES BOSS ARMOR!", Color(0.76, 0.96, 1.0))
	elif upg_id == "heavy_club":
		has_heavy_club = true
		_equip_weapon(WeaponMode.CLUB)
		_notify_toast("CRAFTED HEAVY CLUB · PRESS 5 TO SMASH & STAGGER!", Color(1.0, 0.78, 0.40))
	AudioManager.play_sfx_2d("ui/ui_craft", -0.5, 0.05, 0.12)
	_refresh_weapon_label()
	_sync_weapon_visibility()
	return true


func try_ignite_spear() -> bool:
	if is_dead or is_swimming or is_skinning or is_takedown or is_napping:
		return false
	if int(inv.get("spear", 0)) <= 0:
		_notify_toast("NEED A SPEAR TO IGNITE", Color(1.0, 0.56, 0.34))
		return false
	var has_fire_src: bool = int(inv.get("torch", 0)) > 0
	if not has_fire_src:
		var p := get_parent()
		if p != null:
			var gf: Variant = p.get("game_flow")
			if gf != null and gf.has_method("find_campfire_near"):
				var cf: Dictionary = gf.call("find_campfire_near", global_position, 6.2)
				if not cf.is_empty() and bool(cf.get("is_lit", false)):
					has_fire_src = true
	if not has_fire_src:
		_notify_toast("STAND BY A LIT FIRE OR CARRY A TORCH TO IGNITE SPEAR", Color(1.0, 0.62, 0.34))
		return false
	var fs_dur: float = 90.0 if _has_warlord_buff("warlord_grug") else 45.0
	fire_spear_timer = fs_dur
	if weapon_mode != WeaponMode.SPEAR:
		_equip_weapon(WeaponMode.SPEAR)
	else:
		_sync_weapon_visibility()
		_refresh_weapon_label()
	AudioManager.play_sfx_2d("ui/ui_campfire_light", -2.0, 0.08, 0.25)
	_notify_toast("FIRE SPEAR IGNITED · %dS BURN DAMAGE!" % int(fs_dur), Color(1.0, 0.66, 0.24))
	return true


func try_power_nap() -> bool:
	if is_dead or is_swimming or is_skinning or is_takedown or is_napping or is_resting or is_wheel_open:
		return false
	var p := get_parent()
	if p != null:
		var gf: Variant = p.get("game_flow")
		if gf != null and int(gf.get("threat_state")) == 2:
			_notify_toast("CANNOT NAP DURING COMBAT!", Color(1.0, 0.38, 0.28))
			return false
	if not is_on_floor():
		_notify_toast("FIND SOLID GROUND TO UNROLL SLEEPING MAT", Color(1.0, 0.68, 0.34))
		return false
	is_napping = true
	nap_timer = 0.0
	nap_prev_pitch = cam_pitch
	action_locked = true
	_clear_aim()
	_set_stance(Stance.PRONE)
	_notify_toast("UNROLLING SLEEPING MAT · POWER NAP...", Color(1.0, 0.88, 0.52))
	if p != null:
		var sf: Variant = p.get("sleep_fade_rect")
		if sf is ColorRect:
			(sf as ColorRect).visible = true
			(sf as ColorRect).color = Color(0.02, 0.02, 0.03, 0.68)
			p.set("sleep_fade_timer", 2.6)
	return true


func _update_power_nap(delta: float) -> void:
	nap_timer += delta
	velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()
	cam_pitch = lerpf(cam_pitch, -0.35, clampf(4.0 * delta, 0.0, 1.0))
	_apply_cam_rotation()
	if nap_timer < NAP_DURATION:
		return
	is_napping = false
	action_locked = false
	cam_pitch = clampf(nap_prev_pitch, -0.45, 0.35)
	_set_stance(Stance.STAND)
	well_rested_timer = 240.0
	player_hp = minf(player_max_hp, player_hp + 30.0)
	var p := get_parent()
	var gf: Variant = p.get("game_flow") if p != null else null
	if gf != null:
		gf.set("power_naps_count", int(gf.get("power_naps_count")) + 1)
	# Comedic "Primal Slacker" risk: napping out in the open near Krok or predators may wake them up!
	var in_haven: bool = (gf != null and gf.has_method("is_in_safe_haven") and bool(gf.call("is_in_safe_haven", global_position)))
	var in_grass: bool = (p != null and p.has_method("is_pos_in_stealth_grass") and bool(p.call("is_pos_in_stealth_grass", global_position)))
	var caught: bool = false
	if not in_haven and not in_grass:
		var chance: float = 0.55 if _is_night_now() else 0.35
		if randf() < chance:
			for node in get_tree().get_nodes_in_group("demo_enemies"):
				if node is Node3D and is_instance_valid(node) and not bool(node.get_meta("is_dead", false)):
					if (node as Node3D).global_position.distance_to(global_position) <= 48.0:
						if node.has_method("force_alert_on"):
							node.call("force_alert_on", self)
						caught = true
						break
	if caught:
		AudioManager.play_sfx_2d("ui/ui_tribe_hostile", -1.5, 0.06, 0.4)
		_notify_toast("CAUGHT NAPPING! · WELL-RESTED BUFF ACTIVE (+15% SPD · +20% HS)", Color(1.0, 0.48, 0.24))
	else:
		AudioManager.play_sfx_2d("ui/ui_eat_meat", -2.0, 0.05, 0.2)
		_notify_toast("WELL-RESTED (4:00) · +15% SPEED · +20% HEADSHOT · +30 HP", Color(0.68, 0.98, 0.58))


func _has_warlord_buff(buff_id: String) -> bool:
	var p := get_parent()
	if p == null:
		return false
	var gf: Variant = p.get("game_flow")
	return gf != null and gf.has_method("has_warlord_buff") and bool(gf.call("has_warlord_buff", buff_id))


func apply_player_burn(duration: float = 3.0, dps: float = 4.0, src_name: String = "Grug's Fire Spear") -> void:
	if is_dead or is_swimming:
		return
	player_burn_timer = maxf(player_burn_timer, duration)
	player_burn_dps = dps
	player_burn_source = src_name
	if player_burn_tick_cd <= 0.0:
		player_burn_tick_cd = 0.75
	_notify_toast("BURNING! (%s)" % src_name.to_upper(), Color(1.0, 0.46, 0.16))


func eat_meat() -> bool:
	if int(inv.get("meat", 0)) <= 0:
		_notify_toast("NO MEAT — HUNT & SKIN WILDLIFE", Color(1.0, 0.56, 0.38))
		return false
	inv["meat"] = int(inv["meat"]) - 1
	var heal_amt: float = (50.0 if _has_perk("brute_1") else 40.0) + (25.0 if _has_warlord_buff("warlord_zug") else 0.0)
	var healed: float = minf(player_max_hp - player_hp, heal_amt)
	player_hp = minf(player_max_hp, player_hp + heal_amt)
	AudioManager.play_sfx_2d("ui/ui_eat_meat", -1.5, 0.07, 0.18)
	if healed > 0.5:
		_notify_toast("ATE MEAT · +%.0f HP" % healed, Color(0.72, 0.96, 0.62))
	else:
		_notify_toast("ATE MEAT · FULL HP", Color(0.95, 0.88, 0.64))
	return true


func _refresh_weapon_label() -> void:
	match weapon_mode:
		WeaponMode.NONE:
			current_weapon_label = "Unarmed · Tab Weapon Wheel"
		WeaponMode.KNIFE:
			var k_nm: String = "Fang Knife" if knife_tier >= 1 else "Stone Knife"
			if int(inv.get("knife", 0)) > 0:
				current_weapon_label = "%s x%d" % [k_nm, int(inv["knife"])]
			else:
				current_weapon_label = "Out of Knives — Craft via Tab"
		WeaponMode.SPEAR:
			var s_nm: String = "Horned Spear" if spear_tier >= 1 else "Stone Spear"
			if fire_spear_timer > 0.0:
				s_nm = "Fire " + s_nm
			if int(inv.get("spear", 0)) > 0:
				current_weapon_label = "%s x%d" % [s_nm, int(inv["spear"])]
			else:
				current_weapon_label = "Out of Spears — Craft via Tab"
		WeaponMode.PEBBLE:
			if int(inv.get("stone", 0)) > 0:
				current_weapon_label = "Stone x%d" % int(inv["stone"])
			else:
				current_weapon_label = "Out of Stones"
		WeaponMode.TORCH:
			if int(inv.get("torch", 0)) > 0:
				current_weapon_label = "Fire Torch x%d" % int(inv["torch"])
			else:
				current_weapon_label = "Out of Torches"
		WeaponMode.CLUB:
			current_weapon_label = "Heavy Club" if has_heavy_club else "Craft Heavy Club (2 Bear Pelt)"
		WeaponMode.BAIT:
			if int(inv.get("meat", 0)) > 0:
				current_weapon_label = "Meat Bait x%d" % int(inv["meat"])
			else:
				current_weapon_label = "Out of Meat for Bait"


func _equip_weapon(mode: int) -> void:
	if mode == WeaponMode.CLUB and not has_heavy_club:
		_notify_toast("CRAFT HEAVY CLUB FIRST (TAB · 2 BEAR PELT + 2 WOOD)", Color(1.0, 0.68, 0.36))
		return
	if not is_dead and not is_skinning and not is_takedown and not is_napping:
		throw_pending = false
		melee_hit_pending = false
		action_locked = false
	weapon_mode = mode
	var key: String = _weapon_inv_key(mode)
	ammo_in_hand = (mode == WeaponMode.NONE) or (mode == WeaponMode.CLUB and has_heavy_club) or (key != "" and int(inv.get(key, 0)) > 0)
	respawn_weapon_timer = 0.0
	var can_keep_aim: bool = (not bot_active) and rmb_down and not is_dead and not is_swimming and not is_wheel_open and not is_resting and not is_skinning and not is_takedown and not is_napping
	is_aiming = can_keep_aim and (mode in [WeaponMode.KNIFE, WeaponMode.SPEAR, WeaponMode.PEBBLE, WeaponMode.BAIT, WeaponMode.TORCH])
	if not is_swimming and not is_skinning:
		vm_equip_drop = 0.24
	_sync_weapon_visibility()
	_refresh_weapon_label()
	if not action_locked and not is_dead and not is_swimming and not is_skinning:
		_play_anim(_idle_anim(), true, 0.14)


func _sync_weapon_visibility() -> void:
	var stowed: bool = is_swimming or is_napping
	if is_skinning or is_takedown:
		# Skinning & Takedown both draw Stone Knife cleanly in right hand!
		if tp_knife_node != null:
			tp_knife_node.visible = true
		if tp_spear_node != null:
			tp_spear_node.visible = false
		if tp_torch_node != null:
			tp_torch_node.visible = false
		if tp_club_node != null:
			tp_club_node.visible = false
		if fp_weapon_holder != null:
			fp_weapon_holder.visible = true
		if fp_knife_node != null:
			fp_knife_node.visible = true
		if fp_spear_node != null:
			fp_spear_node.visible = false
		if fp_spear_flame != null:
			fp_spear_flame.visible = false
		if fp_club_node != null:
			fp_club_node.visible = false
		if fp_bait_node != null:
			fp_bait_node.visible = false
		if fp_pebble_node != null:
			fp_pebble_node.visible = false
		if fp_torch_node != null:
			fp_torch_node.visible = false
		if torch_light != null:
			torch_light.visible = false
		if fp_torch_embers != null:
			fp_torch_embers.emitting = false
		if fp_arm_mesh != null:
			fp_arm_mesh.visible = true
		if fp_left_arm_mesh != null:
			fp_left_arm_mesh.visible = is_skinning
		if fp_right_swim_arm != null:
			fp_right_swim_arm.visible = false
		return
	var torch_on: bool = (not stowed and weapon_mode == WeaponMode.TORCH and ammo_in_hand)
	var spear_on: bool = (not stowed and weapon_mode == WeaponMode.SPEAR and ammo_in_hand)
	var club_on: bool = (not stowed and weapon_mode == WeaponMode.CLUB and has_heavy_club)
	var bait_on: bool = (not stowed and weapon_mode == WeaponMode.BAIT and ammo_in_hand)
	if tp_knife_node != null:
		tp_knife_node.visible = (not stowed and weapon_mode == WeaponMode.KNIFE and ammo_in_hand)
	if tp_spear_node != null:
		tp_spear_node.visible = spear_on
	if tp_torch_node != null:
		tp_torch_node.visible = torch_on
	if tp_club_node != null:
		tp_club_node.visible = club_on
	if fp_weapon_holder != null:
		fp_weapon_holder.visible = not stowed
	if fp_knife_node != null:
		fp_knife_node.visible = (not stowed and weapon_mode == WeaponMode.KNIFE and ammo_in_hand)
	if fp_spear_node != null:
		fp_spear_node.visible = spear_on
	if fp_spear_flame != null:
		fp_spear_flame.visible = spear_on and (fire_spear_timer > 0.0)
	if fp_club_node != null:
		fp_club_node.visible = club_on
	if fp_bait_node != null:
		fp_bait_node.visible = bait_on
	if fp_pebble_node != null:
		fp_pebble_node.visible = (not stowed and weapon_mode == WeaponMode.PEBBLE and ammo_in_hand)
	if fp_torch_node != null:
		fp_torch_node.visible = torch_on
	if torch_light != null:
		torch_light.visible = torch_on or (spear_on and fire_spear_timer > 0.0)
	if fp_torch_embers != null:
		fp_torch_embers.emitting = torch_on
	if fp_arm_mesh != null:
		fp_arm_mesh.visible = (not stowed and weapon_mode != WeaponMode.NONE and ammo_in_hand)
	if fp_left_arm_mesh != null:
		fp_left_arm_mesh.visible = (is_swimming or spear_on)
	if fp_right_swim_arm != null:
		fp_right_swim_arm.visible = is_swimming


func _set_stance(new_stance: int) -> void:
	if stance == new_stance:
		return
	stance = new_stance
	match stance:
		Stance.STAND:
			current_stance_label = "Standing"
		Stance.CROUCH:
			current_stance_label = "Crouch"
		Stance.PRONE:
			current_stance_label = "Prone"


func _cycle_weapon(dir: int) -> void:
	var order: Array[int] = [WeaponMode.KNIFE, WeaponMode.SPEAR, WeaponMode.PEBBLE, WeaponMode.TORCH]
	if has_heavy_club:
		order.append(WeaponMode.CLUB)
	order.append(WeaponMode.BAIT)
	var idx: int = order.find(weapon_mode)
	if idx == -1:
		idx = 0
	var next_idx: int = (idx + dir + order.size()) % order.size()
	_equip_weapon(order[next_idx])


func _play_anim(anim_name: String, force: bool = false, blend: float = 0.14) -> void:
	if anim_player == null or not anim_player.has_animation(anim_name):
		return
	if not force and current_anim_name == anim_name:
		return
	current_anim_name = anim_name
	anim_player.play(anim_name, blend)


func _on_animation_finished(anim_name: StringName) -> void:
	if anim_name == &"Death":
		return
	if anim_name in [&"Knife_Slash", &"Spear_Thrust", &"Spear_Throw", &"Hit_React", &"Jump"]:
		action_locked = false
		if not is_dead:
			_play_anim(_idle_anim(), false, 0.16)


func _unhandled_input(event: InputEvent) -> void:
	if is_wheel_open or is_resting or is_skinning or is_takedown:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and is_skinning:
			_cancel_skinning()
		return
	if event is InputEventMouseMotion:
		var has_look_lock: bool = (Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED) if OS.has_feature("web") else mouse_locked
		if has_look_lock or dragging_cam:
			var sens: float = 0.0026 if is_aiming else 0.0038
			cam_yaw -= event.relative.x * sens
			var min_pitch: float = -0.82 if stance == Stance.PRONE else -1.35
			var max_pitch: float = 0.78 if stance == Stance.PRONE else 1.32
			cam_pitch = clampf(cam_pitch - event.relative.y * sens, min_pitch, max_pitch)
			sway_offset.x = clampf(sway_offset.x - event.relative.x * 0.0012, -0.045, 0.045)
			sway_offset.y = clampf(sway_offset.y + event.relative.y * 0.0010, -0.035, 0.035)
			_apply_cam_rotation()

	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			if is_first_person:
				# Prevent accidental scroll-wheel weapon swap from breaking aim while holding Right-Click in combat!
				if not is_aiming:
					_cycle_weapon(-1)
			else:
				tp_cam_dist = clampf(tp_cam_dist - 0.55, 2.0, 11.0)
				_apply_cam_rotation()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			if is_first_person:
				if not is_aiming:
					_cycle_weapon(1)
			else:
				tp_cam_dist = clampf(tp_cam_dist + 0.55, 2.0, 11.0)
				_apply_cam_rotation()
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			dragging_cam = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			# Clicking window when mouse is unlocked (or browser ESC released Pointer Lock on Web) recaptures first
			var web_unlocked: bool = OS.has_feature("web") and Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED
			if (not mouse_locked or web_unlocked) and is_first_person:
				mouse_locked = true
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
				return
			if not is_dead and not is_swimming:
				if is_aiming:
					_trigger_throw()
				else:
					_trigger_primary_action()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if not is_dead and not is_swimming:
				if event.pressed:
					# Auto-capture mouse cleanly on RMB press too (prevents focus mismatch!)
					if is_first_person and not mouse_locked and not OS.has_feature("web"):
						mouse_locked = true
						Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
					# Right-Click hold aims current throwable (if empty-handed, auto-pick Pebble!)
					if weapon_mode == WeaponMode.NONE:
						_equip_weapon(WeaponMode.PEBBLE)
					rmb_down = true
					aim_release_grace = 0.0
					is_aiming = true
				else:
					# Short 120ms debounce absorbs hardware RMB micro-bounces during combat without delaying release!
					rmb_down = false
					if is_aiming:
						aim_release_grace = AIM_RELEASE_DEBOUNCE
			else:
				_clear_aim()
			dragging_cam = false

	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_F2:
				mouse_locked = not mouse_locked
				_clear_aim()
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if mouse_locked else Input.MOUSE_MODE_VISIBLE)
			KEY_C:
				if not is_dead and not is_swimming:
					if stance == Stance.CROUCH:
						_set_stance(Stance.STAND)
					else:
						_set_stance(Stance.CROUCH)
			KEY_CTRL:
				if not is_dead and not is_swimming:
					if stance == Stance.PRONE:
						_set_stance(Stance.STAND)
					else:
						_set_stance(Stance.PRONE)
			KEY_SPACE:
				if not is_dead and not action_locked and not is_swimming:
					if stance != Stance.STAND:
						_set_stance(Stance.STAND)
					elif is_on_floor():
						jump_buffered = true
			KEY_E:
				if not is_dead and not is_skinning:
					var p := get_parent()
					if p != null and p.has_method("try_interact") and bool(p.call("try_interact")):
						get_viewport().set_input_as_handled()
			KEY_0:
				_equip_weapon(WeaponMode.NONE)
			KEY_1:
				_equip_weapon(WeaponMode.KNIFE)
			KEY_2:
				_equip_weapon(WeaponMode.SPEAR)
			KEY_3:
				_equip_weapon(WeaponMode.PEBBLE)
			KEY_4:
				_equip_weapon(WeaponMode.TORCH)
			KEY_5:
				_equip_weapon(WeaponMode.CLUB)
			KEY_6:
				_equip_weapon(WeaponMode.BAIT)
			KEY_G:
				try_ignite_spear()
			KEY_N:
				try_power_nap()
			KEY_F:
				if not is_dead and not is_swimming:
					try_start_takedown()
			KEY_J:
				if not is_dead:
					_trigger_primary_action()
			KEY_K:
				if not is_dead:
					_trigger_throw()


func _trigger_primary_action() -> void:
	if action_locked or is_swimming or is_skinning or is_wheel_open or is_resting or is_napping:
		return
	if weapon_mode == WeaponMode.PEBBLE or weapon_mode == WeaponMode.BAIT:
		_trigger_throw()
		return
	if not ammo_in_hand:
		_notify_toast("OUT OF AMMO — TAB CRAFT OR E RECOVER", Color(1.0, 0.56, 0.36))
		return
	if weapon_mode == WeaponMode.CLUB:
		action_locked = true
		melee_hit_pending = true
		melee_hit_timer = 0.20
		melee_hit_range = 3.05
		vm_attack_kind = "torch_swing"
		vm_attack_dur = 0.54
		vm_attack_timer = vm_attack_dur
		fov_kick = 6.2
		cam_punch_pitch = 0.036
		cam_punch_roll = -0.040
		AudioManager.play_sfx_2d("combat/swing_spear", -0.5, 0.14, 0.12)
		_play_anim("Knife_Slash", true, 0.05)
		return
	if weapon_mode == WeaponMode.TORCH:
		action_locked = true
		melee_hit_pending = true
		melee_hit_timer = 0.13
		melee_hit_range = 2.55
		vm_attack_kind = "torch_swing"
		vm_attack_dur = 0.42
		vm_attack_timer = vm_attack_dur
		fov_kick = 3.2
		cam_punch_pitch = 0.016
		cam_punch_roll = -0.022
		AudioManager.play_sfx_2d("combat/swing_knife", -3.0, 0.10, 0.10)
		_play_anim("Knife_Slash", true, 0.05)
		return
	if weapon_mode == WeaponMode.KNIFE:
		action_locked = true
		melee_hit_pending = true
		melee_hit_timer = 0.09 if knife_tier >= 1 else 0.11
		melee_hit_range = 2.40 if knife_tier >= 1 else 2.25
		knife_slash_flip = not knife_slash_flip
		vm_attack_kind = "slash"
		vm_attack_dur = 0.27 if knife_tier >= 1 else 0.36
		vm_attack_timer = vm_attack_dur
		fov_kick = 3.4
		cam_punch_pitch = 0.014
		cam_punch_roll = -0.024 if not knife_slash_flip else 0.024
		AudioManager.play_sfx_2d("combat/swing_knife", -2.5, 0.10, 0.08)
		_play_anim("Knife_Slash", true, 0.04)
	else:
		if weapon_mode == WeaponMode.NONE:
			_equip_weapon(WeaponMode.SPEAR)
		action_locked = true
		melee_hit_pending = true
		melee_hit_timer = 0.10
		melee_hit_range = 3.55 if spear_tier >= 1 else 3.35
		vm_attack_kind = "thrust"
		vm_attack_dur = 0.35
		vm_attack_timer = vm_attack_dur
		fov_kick = 4.6
		cam_punch_pitch = 0.020
		cam_punch_roll = -0.018
		AudioManager.play_sfx_2d("combat/swing_spear", -2.0, 0.08, 0.10)
		_play_anim("Spear_Thrust", true, 0.04)


func _trigger_throw() -> void:
	if action_locked or not ammo_in_hand or is_swimming or is_skinning or is_wheel_open or is_resting or is_takedown or is_napping:
		return
	if weapon_mode == WeaponMode.TORCH or weapon_mode == WeaponMode.CLUB:
		_trigger_primary_action()
		return
	if weapon_mode == WeaponMode.NONE:
		_equip_weapon(WeaponMode.PEBBLE)
	pending_throw_weapon = weapon_mode
	action_locked = true
	throw_pending = true
	if weapon_mode == WeaponMode.KNIFE:
		throw_timer = 0.06 if is_first_person else 0.24
		vm_attack_kind = "throw_knife"
		vm_attack_dur = 0.24
		fov_kick = 3.6
		cam_punch_pitch = -0.020
		cam_punch_roll = 0.026
	elif weapon_mode == WeaponMode.PEBBLE or weapon_mode == WeaponMode.BAIT:
		throw_timer = 0.07 if is_first_person else 0.26
		vm_attack_kind = "throw_pebble"
		vm_attack_dur = 0.26
		fov_kick = 2.6
		cam_punch_pitch = -0.016
		cam_punch_roll = 0.016
	else:
		throw_timer = 0.08 if is_first_person else 0.32
		vm_attack_kind = "throw"
		vm_attack_dur = 0.30
		fov_kick = 4.2
		cam_punch_pitch = -0.024
		cam_punch_roll = 0.022
	vm_attack_timer = vm_attack_dur
	_play_anim("Spear_Throw", true, 0.05)


func _check_melee_hit(range_m: float) -> void:
	# TRUE PHYSICS MELEE HITBOX (no fake origin cone, no stabbing through walls/rocks/trees!):
	# - Stone Spear Thrust: tight forward crosshair ray + 0.06m guard rays matching exact jab tip!
	# - Stone Knife Slash : 5-ray horizontal/diagonal blade-arc fan matching the visual slash sweep!
	var space := get_world_3d().direct_space_state
	var cam_pos: Vector3 = camera.global_position
	var fwd: Vector3 = -camera.global_transform.basis.z.normalized()
	var right: Vector3 = camera.global_transform.basis.x.normalized()
	var up: Vector3 = camera.global_transform.basis.y.normalized()
	var excl: Array[RID] = [get_rid()]
	var is_knife: bool = (weapon_mode == WeaponMode.KNIFE)
	var is_torch: bool = (weapon_mode == WeaponMode.TORCH)
	var is_club: bool = (weapon_mode == WeaponMode.CLUB)
	var dmg: float = 68.0 if is_club else (22.0 if is_torch else ((36.0 if knife_tier >= 1 else 28.0) if is_knife else (56.0 if spear_tier >= 1 else 42.0)))
	if _has_warlord_buff("warlord_krag"):
		dmg *= 1.25

	var ray_dirs: Array[Vector3] = []
	if is_knife or is_torch or is_club:
		var flip_s: float = -1.0 if knife_slash_flip else 1.0
		for ang_deg in [-18.0, -9.0, 0.0, 9.0, 18.0]:
			var rad: float = deg_to_rad(float(ang_deg))
			var v_tilt: float = (float(ang_deg) / 18.0) * 0.06 * flip_s
			ray_dirs.append((fwd * cos(rad) + right * sin(rad) + up * v_tilt).normalized())
	else:
		# Tight straight-line spear thrust (center ray first, tiny 0.06m tip tolerance)
		ray_dirs.append(fwd)
		ray_dirs.append((fwd + right * 0.032).normalized())
		ray_dirs.append((fwd - right * 0.032).normalized())
		ray_dirs.append((fwd + up * 0.032).normalized())
		ray_dirs.append((fwd - up * 0.032).normalized())

	var best_mob_hit: Dictionary = {}
	var best_mob_d2: float = INF
	var best_mob_node: Node3D = null
	var best_env_hit: Dictionary = {}
	var best_env_d2: float = INF

	for rd in ray_dirs:
		var q := PhysicsRayQueryParameters3D.create(cam_pos, cam_pos + rd * range_m)
		q.exclude = excl
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var hpos: Vector3 = hit["position"]
		var d2: float = cam_pos.distance_squared_to(hpos)
		var mob := _find_hit_mob(hit.get("collider", null))
		if mob != null and not bool(mob.get_meta("is_dead", false)):
			if d2 < best_mob_d2:
				best_mob_d2 = d2
				best_mob_hit = hit
				best_mob_node = mob
		else:
			if d2 < best_env_d2:
				best_env_d2 = d2
				best_env_hit = hit

	last_melee_hit_info = {}
	# Prioritize closer solid environment if it blocks the ray straight to the mob!
	if best_mob_node != null and best_mob_d2 <= best_env_d2 + 0.04:
		var mh_pos: Vector3 = best_mob_hit["position"]
		var mh_norm: Vector3 = (best_mob_hit["normal"] as Vector3).normalized()
		var hzone: String = _detect_hit_zone(best_mob_hit)
		var is_hs: bool = (hzone == "head")
		var final_dmg: float = dmg * (2.0 if (is_hs and not is_torch) else 1.0) * _compute_damage_mult(best_mob_node, is_hs)
		var wkind: String = "heavy_club" if is_club else ("torch" if is_torch else ("melee_knife" if is_knife else "melee_spear"))
		var has_bc: bool = _has_perk("brute_2")
		var stag_p: float = (4.0 if has_bc else 2.2) if is_club else ((2.0 if has_bc else 1.0) if wkind == "melee_spear" else 1.0)
		var a_pierce: float = 0.50 if (wkind == "melee_spear" and spear_tier >= 1) else (0.35 if is_club else 0.0)
		var is_fire_m: bool = is_torch or (wkind == "melee_spear" and fire_spear_timer > 0.0)
		hitstop_timer = 0.082 if is_club else (0.068 if is_hs else 0.052)
		fov_kick = 6.2 if is_club else (5.4 if is_hs else 4.6)
		var hinfo := {
			"damage": final_dmg,
			"hit_zone": hzone,
			"is_headshot": is_hs,
			"weapon_kind": wkind,
			"armor_pierce": a_pierce,
			"stagger_power": stag_p,
			"is_fire": is_fire_m,
			"attacker": self,
			"push_dir": Vector3(fwd.x, 0.0, fwd.z).normalized(),
			"hit_pos": mh_pos,
			"hit_norm": mh_norm,
		}
		_react_mob_hit(best_mob_node, Vector3(fwd.x, 0.0, fwd.z).normalized(), final_dmg, mh_pos, mh_norm, self, hinfo)
		# Bone Crusher AoE stagger shock on nearby Krok warriors when smashing with Heavy Club!
		if is_club and has_bc:
			for other_en in get_tree().get_nodes_in_group("demo_enemies"):
				if other_en == best_mob_node or not (other_en is Node3D) or bool(other_en.get_meta("is_dead", false)):
					continue
				if (other_en as Node3D).global_position.distance_to(mh_pos) <= 3.6:
					var sp_dir: Vector3 = ((other_en as Node3D).global_position - mh_pos).normalized()
					_react_mob_hit(other_en as Node3D, sp_dir, 26.0, (other_en as Node3D).global_position + Vector3(0.0, 1.0, 0.0), -sp_dir, self, {"damage": 26.0, "weapon_kind": "heavy_club", "stagger_power": 2.5, "attacker": self, "push_dir": sp_dir})
		_emit_noise(mh_pos, 14.0, "combat_impact")
		last_melee_hit_info = {"kind": "mob", "target": String(best_mob_node.get_meta("display_name", "")), "hit_zone": hzone, "damage": final_dmg, "pos": mh_pos, "dist": sqrt(best_mob_d2)}
	elif not best_env_hit.is_empty():
		var eh_pos: Vector3 = best_env_hit["position"]
		var eh_norm: Vector3 = (best_env_hit["normal"] as Vector3).normalized()
		var surf_k: String = _spawn_env_impact_fx(eh_pos, eh_norm, best_env_hit.get("collider", null))
		_emit_noise(eh_pos, 8.5, "combat_impact")
		# Physical weapon collision bounce-back against rock, tree, ice, hut, or ground!
		hitstop_timer = 0.028
		cam_punch_pitch = -0.022
		vm_bounce_pos = Vector3(0.06, -0.05, 0.24) if not is_knife else Vector3(0.10, 0.06, 0.16)
		vm_bounce_rot = Vector3(16.0, 12.0, -14.0) if not is_knife else Vector3(-18.0, -24.0, 22.0)
		last_melee_hit_info = {"kind": "env", "surface": surf_k, "pos": eh_pos, "dist": sqrt(best_env_d2)}


func take_damage(amount: float, from_pos: Vector3 = Vector3.ZERO, attacker_name: String = "Beast") -> void:
	if is_dead or amount <= 0.0:
		return
	var hp_dmg: float = amount
	var absorbed: float = 0.0
	if player_armor > 0.0:
		absorbed = minf(player_armor, amount)
		player_armor = maxf(0.0, player_armor - absorbed)
		hp_dmg = maxf(0.0, amount - absorbed)
		if player_armor <= 0.01:
			player_armor = 0.0
			player_max_armor = 0.0
			armor_tier = 0
			AudioManager.play_sfx_2d("combat/armor_shatter", 0.0, 0.06, 0.15)
			_notify_toast("ARMOR SHATTERED!", Color(1.0, 0.56, 0.28))
		else:
			AudioManager.play_sfx_2d("combat/armor_block", -2.0, 0.08, 0.12)
	player_hp = maxf(0.0, player_hp - hp_dmg)
	if hp_dmg <= 0.01:
		hit_recoil = maxf(hit_recoil, 0.05)
		fov_kick = -2.5
		cam_punch_pitch = 0.022
		cam_punch_roll = 0.020 if randf() > 0.5 else -0.020
	else:
		hit_recoil = maxf(hit_recoil, 0.10)
		fov_kick = -5.5
		cam_punch_pitch = 0.045
		cam_punch_roll = 0.042 if randf() > 0.5 else -0.042
	if from_pos != Vector3.ZERO:
		var push: Vector3 = (global_position - from_pos)
		push.y = 0.0
		if push.length_squared() > 0.01:
			velocity += push.normalized() * (4.0 if hp_dmg <= 0.01 else 6.5)
	var p := get_parent()
	if p != null and hp_dmg > 0.01 and p.has_method("on_player_hurt"):
		p.call("on_player_hurt", hp_dmg, attacker_name)
	if player_hp <= 0.0:
		AudioManager.play_sfx_2d("player/player_death", 0.0, 0.04, 0.50)
		is_dead = true
		_clear_aim()
		is_resting = false
		action_locked = true
		throw_pending = false
		melee_hit_pending = false
		_apply_perspective()
		_play_anim("Death", true, 0.12)
		if p != null and p.has_method("on_player_died"):
			p.call("on_player_died", attacker_name)
		else:
			_notify_toast("KILLED BY %s" % attacker_name.to_upper(), Color(1.0, 0.30, 0.24))
	elif hp_dmg > 0.01:
		AudioManager.play_sfx_2d("player/player_hurt", -1.0, 0.08, 0.18)


func _damage_mob(mob: Node3D, damage: float, attacker: Node3D = null, hit_info: Dictionary = {}) -> bool:
	if damage <= 0.0 or bool(mob.get_meta("is_dead", false)):
		return false
	var by_player: bool = (attacker == null or attacker == self)
	var real_attacker: Node3D = self if by_player else attacker
	var is_hs: bool = bool(hit_info.get("is_headshot", false))
	var cur_hp: float = float(mob.get_meta("hp", 100.0)) - damage
	mob.set_meta("hp", maxf(0.0, cur_hp))
	var died: bool = (cur_hp <= 0.0)
	if died:
		mob.set_meta("is_dead", true)
	var parent_n := get_parent()
	if parent_n != null and parent_n.has_method("on_mob_attacked"):
		parent_n.call("on_mob_attacked", mob, real_attacker, died)
	if by_player:
		hit_marker_timer = 0.28 if (died or is_hs) else 0.14
		hit_marker_kill = died
		hit_marker_headshot = is_hs
	_update_mob_hp_bar(mob)
	if died and by_player:
		var p_stat := get_parent()
		if p_stat != null:
			var gf_stat: Variant = p_stat.get("game_flow")
			if gf_stat != null and gf_stat.has_method("record_kill_stat"):
				gf_stat.call("record_kill_stat", is_hs, false)
	if died:
		# WildlifeDirector.on_mob_attacked() already starts Death without resetting to rest pose;
		# only fallback-play here if no director handled it (and NEVER call ap.stop()!).
		var director_handled: bool = (parent_n != null and parent_n.has_method("on_mob_attacked"))
		if not director_handled:
			var ap := _find_first(mob, "AnimationPlayer") as AnimationPlayer
			if ap != null and ap.has_animation("Death"):
				ap.active = true
				ap.speed_scale = 1.0
				ap.get_animation("Death").loop_mode = Animation.LOOP_NONE
				if ap.current_animation != "Death":
					ap.play("Death", 0.09)
		# Shrink legs/head colliders so player walks comfortably beside the fallen carcass
		var body_node := mob.get_node_or_null("MobBody")
		if body_node == null:
			body_node = mob.get_node_or_null("EnemyBody")
		if body_node == null and mob is CollisionObject3D:
			body_node = mob
		if body_node != null:
			for ch in body_node.get_children():
				if ch is CollisionShape3D and String(ch.name) in ["HeadCollider", "HeadNeckCollider", "LegsCollider"]:
					(ch as CollisionShape3D).set_deferred("disabled", true)
		var m_name: String = String(mob.get_meta("display_name", "Wildlife"))
		var meat_y: int = int(mob.get_meta("meat_yield", 0))
		if by_player:
			var hs_tag: String = " · HEADSHOT" if is_hs else ""
			if meat_y > 0:
				_notify_toast("KILLED %s%s — E SKIN · +%d MEAT" % [m_name.to_upper(), hs_tag, meat_y], Color(1.0, 0.84, 0.42))
			else:
				_notify_toast("KILLED %s%s" % [m_name.to_upper(), hs_tag], Color(1.0, 0.78, 0.48))
		elif meat_y > 0 and global_position.distance_to(mob.global_position) <= 45.0:
			_notify_toast("PREDATOR KILLED %s — E SKIN · +%d MEAT" % [m_name.to_upper(), meat_y], Color(0.95, 0.72, 0.46))
	elif by_player and is_hs:
		_notify_toast("HEADSHOT · -%.0f HP" % damage, Color(1.0, 0.62, 0.24))
	return died


func _react_mob_hit(mob: Node3D, push_dir: Vector3, damage: float = 0.0, hit_pos: Vector3 = Vector3.ZERO, hit_norm: Vector3 = Vector3.UP, attacker: Node3D = null, hit_info: Dictionary = {}) -> void:
	if bool(mob.get_meta("is_dead", false)):
		return
	var by_player: bool = (attacker == null or attacker == self)
	var real_attacker: Node3D = self if by_player else attacker

	# Humanoid AI (udam_enemy_ai.gd) owns its own state machine, super-armor, stagger & death!
	if mob.has_method("take_hit"):
		var info: Dictionary = hit_info.duplicate()
		if not info.has("damage"):
			info["damage"] = damage
		if not info.has("hit_zone"):
			info["hit_zone"] = "torso"
		if not info.has("is_headshot"):
			info["is_headshot"] = (String(info.get("hit_zone", "")) == "head")
		if not info.has("weapon_kind"):
			info["weapon_kind"] = "generic"
		info["attacker"] = real_attacker
		info["push_dir"] = push_dir
		info["hit_pos"] = hit_pos
		info["hit_norm"] = hit_norm

		var res: Dictionary = mob.call("take_hit", info)
		var dealt: float = float(res.get("damage", damage))
		var died: bool = bool(res.get("died", false))
		var is_hs: bool = bool(res.get("is_headshot", info.get("is_headshot", false)))
		var super_armored: bool = bool(res.get("super_armored", false))
		var is_stealth: bool = bool(res.get("stealth_strike", false))
		if dealt > 0.0:
			var b_pos: Vector3 = hit_pos if hit_pos != Vector3.ZERO else (mob.global_position + Vector3(0.0, 1.15, 0.0))
			var b_norm: Vector3 = hit_norm if hit_norm.length_squared() > 0.01 else (-push_dir.normalized() if push_dir.length_squared() > 0.01 else Vector3.UP)
			_spawn_blood_burst(b_pos, b_norm, died or is_hs)
			if String(info.get("weapon_kind", "")) != "takedown":
				if is_hs:
					AudioManager.play_sfx_3d("combat/hit_headshot", b_pos, 0.5, 0.06, 44.0, 0.06)
					if by_player:
						AudioManager.play_sfx_2d("combat/hit_headshot", -3.0, 0.05, 0.06)
				else:
					AudioManager.play_sfx_3d("combat/hit_flesh", b_pos, -1.5, 0.10, 42.0, 0.06)
		if by_player and dealt > 0.0:
			hit_marker_timer = 0.28 if (died or is_hs) else 0.14
			hit_marker_kill = died
			hit_marker_headshot = is_hs
		_update_mob_hp_bar(mob)
		if by_player:
			var ename: String = String(mob.get_meta("display_name", "Krok"))
			if died:
				var p_ks := get_parent()
				if p_ks != null:
					var gf_ks: Variant = p_ks.get("game_flow")
					if gf_ks != null and gf_ks.has_method("record_kill_stat"):
						var is_td_k: bool = (String(info.get("weapon_kind", "")) == "takedown" or bool(info.get("stealth_takedown", false)))
						gf_ks.call("record_kill_stat", is_hs and not is_td_k, is_td_k)
				if String(info.get("weapon_kind", "")) == "takedown":
					_notify_toast("TAKEDOWN", Color(1.0, 0.38, 0.24))
				elif is_hs:
					_notify_toast("HEADSHOT", Color(1.0, 0.62, 0.24))
			elif is_hs:
				_notify_toast("HEADSHOT", Color(1.0, 0.54, 0.22))
			elif super_armored:
				_notify_toast("HEAVY ARMOR", Color(0.95, 0.76, 0.44))
		return

	var died: bool = _damage_mob(mob, damage, attacker, hit_info)
	if damage > 0.0:
		var b_pos: Vector3 = hit_pos if hit_pos != Vector3.ZERO else (mob.global_position + Vector3(0.0, 0.95, 0.0))
		var b_norm: Vector3 = hit_norm if hit_norm.length_squared() > 0.01 else (-push_dir.normalized() if push_dir.length_squared() > 0.01 else Vector3.UP)
		_spawn_blood_burst(b_pos, b_norm, died)
		var beast_hs: bool = bool(hit_info.get("is_headshot", false))
		if beast_hs:
			AudioManager.play_sfx_3d("combat/hit_headshot", b_pos, 0.5, 0.06, 44.0, 0.06)
			if by_player:
				AudioManager.play_sfx_2d("combat/hit_headshot", -3.0, 0.05, 0.06)
		else:
			AudioManager.play_sfx_3d("combat/hit_flesh", b_pos, -1.5, 0.10, 42.0, 0.06)
	if died:
		return
	var tw := create_tween()
	var start: Vector3 = mob.position
	var flat_push: Vector3 = Vector3(push_dir.x, 0.0, push_dir.z)
	if flat_push.length() > 0.01:
		flat_push = flat_push.normalized()
	var base_y: float = float(mob.get_meta("base_y", start.y))
	tw.tween_property(mob, "position", start + flat_push * 0.28 + Vector3(0.0, 0.18, 0.0), 0.06)
	tw.tween_property(mob, "position", Vector3(start.x + flat_push.x * 0.12, base_y, start.z + flat_push.z * 0.12), 0.14)
	var ap := _find_first(mob, "AnimationPlayer") as AnimationPlayer
	if ap != null and ap.has_animation("Hit_React"):
		ap.play("Hit_React", 0.08)


func _free_projectile(proj: Node3D) -> void:
	if not is_instance_valid(proj):
		return
	if proj.has_meta("cleanup_node"):
		var cleanup: Variant = proj.get_meta("cleanup_node")
		if cleanup is Node and is_instance_valid(cleanup):
			(cleanup as Node).queue_free()
			return
	proj.queue_free()


func _launch_projectile(kind: int) -> void:
	var proj: Node3D = null
	var scl: Vector3 = Vector3.ONE
	if kind == WeaponMode.BAIT:
		proj = _build_meat_bait_mesh("ThrownMeatBait", 0.15)
		scl = Vector3.ONE
		proj.set_meta("base_scale", scl)
		get_parent().add_child(proj)
	else:
		var path: String = SPEAR_PATH
		var proj_name: String = "ThrownSpear"
		if kind == WeaponMode.KNIFE:
			path = KNIFE_PATH
			scl = Vector3.ONE * 1.15
			proj_name = "ThrownKnife"
		elif kind == WeaponMode.PEBBLE:
			path = PEBBLE_PATH
			scl = Vector3.ONE * 0.26
			proj_name = "ThrownPebble"
		var ps: PackedScene = proj_scene_cache.get(path, null) as PackedScene
		if ps == null:
			if not ResourceLoader.exists(path):
				return
			ps = load(path) as PackedScene
			if ps == null:
				return
			proj_scene_cache[path] = ps
		proj = ps.instantiate() as Node3D
		proj.name = proj_name
		proj.scale = scl
		proj.set_meta("base_scale", scl)
		_apply_ps1_nearest(proj)
		get_parent().add_child(proj)

	var sol: Dictionary = _compute_throw_solution(kind)
	var dir: Vector3 = sol["dir"]
	var vel: Vector3 = sol["vel"]
	var g_mult: float = float(sol["grav_mult"])
	var launch_pos: Vector3 = sol["origin"]
	proj.global_position = launch_pos
	_orient_projectile_to_dir(proj, dir)

	proj.set_meta("vel", vel)
	proj.set_meta("launch_pos", launch_pos)
	proj.set_meta("grav_mult", g_mult)
	proj.set_meta("kind", kind)
	proj.set_meta("bounces", 0)
	proj.set_meta("spin", 0.0)
	proj.set_meta("life", 20.0 if kind == WeaponMode.BAIT else 60.0)
	proj.set_meta("stuck", false)
	proj.set_meta("is_fire", (kind == WeaponMode.SPEAR and fire_spear_timer > 0.0))
	proj.set_meta("bait_pulse_cd", 0.0)
	proj.set_meta("pickup_id", "" if kind == WeaponMode.BAIT else _weapon_inv_key(kind))
	projectiles.append(proj)
	AudioManager.play_sfx_2d("combat/throw_whoosh", -2.0, 0.10, 0.08)

	# Consume 1 ammo from inventory (Spear/Knife can be picked back up where stuck!)
	var wkey: String = _weapon_inv_key(kind)
	if wkey != "":
		inv[wkey] = maxi(0, int(inv.get(wkey, 0)) - 1)

	# Point-blank immediate impact (prevents spawning past a close animal, tree, or wall!)
	var imm: Dictionary = sol["immediate_hit"]
	if not imm.is_empty():
		_handle_projectile_impact(proj, kind, vel, imm)

	# Hide in-hand weapon briefly; auto-draw next ONLY if player still has ammo in inventory!
	ammo_in_hand = false
	if wkey != "" and int(inv.get(wkey, 0)) > 0:
		respawn_weapon_timer = 0.36 if kind == WeaponMode.KNIFE else (0.42 if (kind == WeaponMode.PEBBLE or kind == WeaponMode.BAIT) else 0.48)
	else:
		respawn_weapon_timer = 0.0
	_refresh_weapon_label()
	_sync_weapon_visibility()
	action_locked = false

	if projectiles.size() > 16:
		var old: Node3D = projectiles.pop_front()
		_free_projectile(old)


func _orient_projectile_to_dir(proj: Node3D, dir: Vector3) -> void:
	if dir.length_squared() < 0.0001:
		return
	var y_axis: Vector3 = dir.normalized()
	var ref: Vector3 = Vector3.UP if absf(y_axis.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	# Right-handed basis (X = ref × Y, Z = X × Y) => det > 0!
	# Guarantees weapon tip (+Y) points along flight/embed dir with ZERO mirroring or inverted normals!
	var x_axis: Vector3 = ref.cross(y_axis).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	var scl: Vector3 = proj.get_meta("base_scale", proj.scale.abs())
	proj.global_basis = Basis(x_axis * scl.x, y_axis * scl.y, z_axis * scl.z)


func _attach_weapon_to_mob(proj: Node3D, mob: Node3D, hit_pos: Vector3) -> void:
	# Attach embedded knife/spear to the closest animated skeleton bone so it stays pinned
	# cleanly to the animal's head, neck, or flank even while grazing/flinching/attacking!
	var skel := _find_first(mob, "Skeleton3D") as Skeleton3D
	if skel == null:
		proj.reparent(mob, true)
		return
	var best_idx: int = -1
	var best_d2: float = INF
	var candidate_bones := [
		"Head", "Neck", "Spine_B", "Root",
		"mixamorig:Head", "mixamorig:Spine2", "mixamorig:Spine1", "mixamorig:Hips",
		"mixamorig:LeftArm", "mixamorig:RightArm", "mixamorig:LeftUpLeg", "mixamorig:RightUpLeg",
		"mixamorig_Head", "mixamorig_Spine2", "mixamorig_Spine1", "mixamorig_Hips",
	]
	for bname in candidate_bones:
		var bi: int = skel.find_bone(bname)
		if bi == -1:
			continue
		var bw: Vector3 = skel.global_transform * skel.get_bone_global_pose(bi).origin
		var d2: float = bw.distance_squared_to(hit_pos)
		if d2 < best_d2:
			best_d2 = d2
			best_idx = bi
	if best_idx == -1:
		proj.reparent(mob, true)
		return
	var ba := BoneAttachment3D.new()
	ba.name = "StuckWeaponSocket"
	ba.bone_name = skel.get_bone_name(best_idx)
	ba.override_pose = false
	skel.add_child(ba)
	# Sync socket transform immediately so reparent(true) never jumps on the impact frame!
	ba.global_transform = skel.global_transform * skel.get_bone_global_pose(best_idx)
	proj.reparent(ba, true)
	proj.set_meta("cleanup_node", ba)


func _handle_projectile_impact(p: Node3D, kind: int, vel: Vector3, hit: Dictionary) -> void:
	var hpos: Vector3 = hit["position"]
	var hnorm: Vector3 = (hit["normal"] as Vector3).normalized()
	var hit_mob: Node3D = _find_hit_mob(hit.get("collider", null))

	if kind == WeaponMode.BAIT:
		var bait_bounces: int = int(p.get_meta("bounces", 0))
		# If Meat Bait hits a vertical tree, rock, wall, or enemy, bounce lightly so it drops cleanly onto the ground!
		if hnorm.y < 0.55 and bait_bounces < 3:
			p.global_position = hpos + hnorm * 0.12
			var b_vel: Vector3 = vel.bounce(hnorm) * 0.32
			b_vel.y = minf(b_vel.y, 1.2)
			p.set_meta("vel", b_vel)
			p.set_meta("bounces", bait_bounces + 1)
			return
		p.global_position = hpos + Vector3(0.0, 0.08, 0.0)
		p.global_rotation = Vector3(0.0, randf_range(0.0, TAU), 0.0)
		p.set_meta("stuck", true)
		p.set_meta("life", 18.0)
		p.set_meta("bait_pulse_cd", 4.0)
		var bait_rad: float = 96.0 if _has_perk("hunter_2") else 52.0
		_emit_noise(hpos, bait_rad, "meat_bait")
		AudioManager.play_sfx_3d("combat/hit_flesh", hpos, -1.5, 0.12, 36.0, 0.08)
		_notify_toast("MEAT BAIT DEPLOYED — LURING NEARBY PREDATORS!", Color(1.0, 0.62, 0.42))
		return

	if kind == WeaponMode.PEBBLE:
		var bounces: int = int(p.get_meta("bounces"))
		if bounces < 2 and vel.length() > 3.5:
			p.global_position = hpos + hnorm * 0.08
			p.set_meta("vel", vel.bounce(hnorm) * 0.42)
			p.set_meta("bounces", bounces + 1)
		else:
			p.global_position = hpos + hnorm * 0.05
			p.set_meta("stuck", true)
		if hit_mob != null:
			var pz: String = _detect_hit_zone(hit)
			var pdmg: float = 12.0 if pz == "head" else 8.0
			var pinfo := {
				"damage": pdmg,
				"hit_zone": pz,
				"is_headshot": (pz == "head"),
				"weapon_kind": "pebble",
				"attacker": self,
				"push_dir": vel,
				"hit_pos": hpos,
				"hit_norm": hnorm,
			}
			_react_mob_hit(hit_mob, vel, pdmg, hpos, hnorm, self, pinfo)
		else:
			_spawn_env_impact_fx(hpos, hnorm, hit.get("collider", null))
			_notify_nearby_mob_hit(hpos, vel, kind)
		# Pebble distraction noise reaches ~18m (36m with Beast Caller!) to pull Udam & predators to INVESTIGATE!
		if bounces == 0:
			var peb_r: float = 36.0 if _has_perk("hunter_2") else 18.0
			_emit_noise(hpos, peb_r, "pebble")
		return

	# Stone Knife & Stone Spear: point straight along impact vector (tilt slightly inward on grazing shots
	# against ground/trees/rocks so blades bury firmly instead of lying flat or floating!).
	var hit_dir: Vector3 = vel.normalized() if vel.length_squared() > 0.0025 else -hnorm
	var embed_dir: Vector3 = hit_dir
	if hit_mob == null and embed_dir.dot(-hnorm) < 0.30:
		embed_dir = embed_dir.lerp(-hnorm, 0.44).normalized()
	_orient_projectile_to_dir(p, embed_dir)

	# Exact tip-anchored embedding offsets from verified GLB AABBs:
	# - Spear (scale 1.0): tip at +1.240m, stone head +0.84..+1.24m (0.40m), grass lashing +0.74..+0.92m
	#   -> mob: 0.34m buried (0.900); solid ground/tree/rock: 0.24m buried (1.000, never pokes through thin trunks!)
	# - Knife (scale 1.15): tip at +0.368m, blade +0.063..+0.368m (0.305m), handle -0.148..+0.063m
	#   -> mob: 0.18m buried (0.188); solid ground/tree/rock: 0.17m buried (0.198, hilt & handle jut cleanly!)
	var back_offset: float = 0.0
	if kind == WeaponMode.SPEAR:
		back_offset = 0.900 if hit_mob != null else 1.000
	else:
		back_offset = 0.188 if hit_mob != null else 0.198
	p.global_position = hpos - embed_dir * back_offset
	p.set_meta("stuck", true)
	p.set_meta("life", 120.0)

	if hit_mob != null:
		var may_pierce: bool = (kind == WeaponMode.SPEAR and _has_perk("brute_2") and not bool(hit_mob.get_meta("is_boss", false)) and not bool(p.get_meta("pierced_once", false)))
		if not may_pierce:
			_attach_weapon_to_mob(p, hit_mob, hpos)
		var hzone: String = _detect_hit_zone(hit)
		var is_hs: bool = (hzone == "head")
		hitstop_timer = 0.058 if is_hs else 0.04
		var base_dmg: float = (115.0 if spear_tier >= 1 else 85.0) if kind == WeaponMode.SPEAR else (82.0 if knife_tier >= 1 else 65.0)
		var p_dmg: float = base_dmg * (2.0 if is_hs else 1.0) * _compute_damage_mult(hit_mob, is_hs)
		var wkind: String = "thrown_spear" if kind == WeaponMode.SPEAR else "thrown_knife"
		var is_fire_p: bool = bool(p.get_meta("is_fire", false))
		var tinfo := {
			"damage": p_dmg,
			"hit_zone": hzone,
			"is_headshot": is_hs,
			"weapon_kind": wkind,
			"armor_pierce": 0.50 if (kind == WeaponMode.SPEAR and spear_tier >= 1) else 0.0,
			"stagger_power": 2.2 if (kind == WeaponMode.SPEAR and _has_perk("brute_2")) else 1.2,
			"is_fire": is_fire_p,
			"attacker": self,
			"push_dir": vel,
			"hit_pos": hpos,
			"hit_norm": hnorm,
		}
		_react_mob_hit(hit_mob, vel, p_dmg, hpos, hnorm, self, tinfo)
		# Bone Crusher perk: thrown spears pierce straight through slain normal Krok warriors!
		if may_pierce:
			if bool(hit_mob.get_meta("is_dead", false)):
				p.set_meta("pierced_once", true)
				p.set_meta("stuck", false)
				p.global_position = hpos + hit_dir * 0.85
				p.set_meta("vel", vel * 0.85)
			else:
				_attach_weapon_to_mob(p, hit_mob, hpos)
		_emit_noise(hpos, 12.0, "combat_impact")
	else:
		_spawn_env_impact_fx(hpos, hnorm, hit.get("collider", null))
		_emit_noise(hpos, 10.0, "combat_impact")


func _update_projectiles(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var alive: Array[Node3D] = []
	for p in projectiles:
		if not is_instance_valid(p):
			continue
		var life: float = float(p.get_meta("life", 0.0)) - delta
		p.set_meta("life", life)
		if life <= 0.0:
			_free_projectile(p)
			continue
		var p_kind: int = int(p.get_meta("kind", -1))
		if not bool(p.get_meta("stuck", true)):
			var g_mult: float = float(p.get_meta("grav_mult", 0.58))
			var vel: Vector3 = p.get_meta("vel", Vector3.ZERO)
			vel.y -= GRAVITY * g_mult * delta
			var cur: Vector3 = p.global_position
			var nxt: Vector3 = cur + vel * delta
			var q := PhysicsRayQueryParameters3D.create(cur, nxt)
			q.exclude = [get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				_handle_projectile_impact(p, p_kind, vel, hit)
			else:
				p.global_position = nxt
				p.set_meta("vel", vel)
				if p_kind == WeaponMode.PEBBLE or p_kind == WeaponMode.BAIT:
					p.rotate_object_local(Vector3(1.0, 0.4, 0.2).normalized(), 12.0 * delta)
				elif p_kind == WeaponMode.KNIFE:
					var spin: float = float(p.get_meta("spin", 0.0)) + 16.0 * delta
					p.set_meta("spin", spin)
					_orient_projectile_to_dir(p, vel)
					p.rotate_object_local(Vector3.RIGHT, spin)
				else:
					_orient_projectile_to_dir(p, vel)
		elif p_kind == WeaponMode.BAIT:
			var bp: float = float(p.get_meta("bait_pulse_cd", 4.0)) - delta
			if bp <= 0.0:
				bp = 4.5
				var b_rad: float = 96.0 if _has_perk("hunter_2") else 52.0
				_emit_noise(p.global_position, b_rad, "meat_bait")
			p.set_meta("bait_pulse_cd", bp)
		alive.append(p)
	projectiles = alive


func _notify_nearby_mob_hit(hit_pos: Vector3, vel: Vector3, kind: int) -> void:
	if kind != WeaponMode.PEBBLE:
		return
	var hit_rad: float = 1.6
	for node in get_tree().get_nodes_in_group("demo_mobs"):
		if not (node is Node3D):
			continue
		var mob := node as Node3D
		if mob.global_position.distance_to(hit_pos) <= hit_rad:
			_react_mob_hit(mob, vel)


func _update_stance_geometry(delta: float) -> void:
	var target_h: float = STAND_COL_H
	var target_r: float = STAND_COL_R
	var target_eye: float = STAND_EYE_Y
	if stance == Stance.CROUCH:
		target_h = CROUCH_COL_H
		target_r = STAND_COL_R
		target_eye = CROUCH_EYE_Y
	elif stance == Stance.PRONE:
		target_h = PRONE_COL_H
		target_r = PRONE_COL_R
		target_eye = PRONE_EYE_Y

	var t: float = clampf(10.0 * delta, 0.0, 1.0)
	capsule_shape.height = lerpf(capsule_shape.height, target_h, t)
	capsule_shape.radius = lerpf(capsule_shape.radius, target_r, t)
	col_shape_node.position.y = capsule_shape.height * 0.5
	cur_eye_y = lerpf(cur_eye_y, target_eye, t)
	land_dip = lerpf(land_dip, 0.0, clampf(11.0 * delta, 0.0, 1.0))
	hit_recoil = lerpf(hit_recoil, 0.0, clampf(12.0 * delta, 0.0, 1.0))
	cam_punch_pitch = lerpf(cam_punch_pitch, 0.0, clampf(15.0 * delta, 0.0, 1.0))
	cam_punch_roll = lerpf(cam_punch_roll, 0.0, clampf(15.0 * delta, 0.0, 1.0))

	if is_first_person:
		cam_pivot.position.y = cur_eye_y - land_dip - hit_recoil + swim_bob_y
		_apply_cam_rotation()
	else:
		cam_pivot.position.y = lerpf(cam_pivot.position.y, target_eye - 0.12 + swim_bob_y * 0.5, t)
	if model_root != null:
		var target_model_y: float = 0.18 if (is_swimming and current_anim_name == "Swim_Forward") else 0.0
		model_root.position.y = lerpf(model_root.position.y, target_model_y, clampf(7.0 * delta, 0.0, 1.0))


func _update_fp_swim_arms(delta: float, move_speed_flat: float, is_sprinting: bool) -> void:
	# Far Cry Primal-inspired bare open-handed sweeping strokes across lower foreground!
	var active_swim: bool = move_speed_flat > 0.35
	var stroke_hz: float = (6.0 if is_sprinting else 4.4) if active_swim else 2.2
	swim_phase += delta * stroke_hz
	swim_blend = lerpf(swim_blend, 1.0 if active_swim else 0.0, clampf(7.5 * delta, 0.0, 1.0))

	# Gentle stroke-synced vertical bob & subtle body roll on surface (steadier when diving)
	var bob_amp: float = (0.048 if active_swim else 0.032) * (0.45 if is_underwater else 1.0)
	var target_bob: float = sin(swim_phase * (2.0 if active_swim else 1.0)) * bob_amp
	var target_roll: float = cos(swim_phase) * (0.022 if active_swim else 0.010) * (0.65 if is_underwater else 1.0)
	swim_bob_y = lerpf(swim_bob_y, target_bob, clampf(8.0 * delta, 0.0, 1.0))
	swim_roll = lerpf(swim_roll, target_roll, clampf(8.0 * delta, 0.0, 1.0))

	if not is_first_person or fp_left_arm_mesh == null or fp_right_swim_arm == null:
		return

	fp_left_arm_mesh.visible = true
	fp_right_swim_arm.visible = true
	if fp_left_fist_node != null:
		fp_left_fist_node.visible = false
	if fp_left_open_hand_node != null:
		fp_left_open_hand_node.visible = true
	if fp_slash_arc != null:
		fp_slash_arc.visible = false

	# Helper curve: forward reach -> wide outward scoop -> dip below frame corner -> recover
	var l_pos := Vector3.ZERO
	var r_pos := Vector3.ZERO
	var l_rot := Vector3(-14.0, -10.0, -22.0)
	var r_rot := Vector3(-14.0,  10.0,  22.0)

	for side_idx in range(2):
		var sx: float = -1.0 if side_idx == 0 else 1.0
		var ph: float = fposmod(swim_phase + (0.0 if side_idx == 0 else 0.42), TAU)
		var u: float = ph / TAU

		# Idle treading-water scull
		var idle_p := Vector3(
			sx * (0.29 + sin(ph) * 0.085),
			-0.29 + cos(ph) * 0.048,
			-0.43 + sin(ph * 0.5) * 0.045
		)
		# Active breaststroke / alternating wide scoop (Far Cry Primal style!)
		var stroke_p := Vector3.ZERO
		var scoop_twist: float = 0.0
		if u < 0.25:
			var t0: float = u / 0.25
			stroke_p = Vector3(sx * lerpf(0.16, 0.14, t0), lerpf(-0.40, -0.18, t0), lerpf(-0.34, -0.58, t0))
			scoop_twist = lerpf(-8.0, 12.0, t0)
		elif u < 0.58:
			var t1: float = (u - 0.25) / 0.33
			var e1: float = t1 * t1 * (3.0 - 2.0 * t1)
			stroke_p = Vector3(sx * lerpf(0.14, 0.44, e1), lerpf(-0.18, -0.26, e1), lerpf(-0.58, -0.44, e1))
			scoop_twist = lerpf(12.0, -24.0, e1)
		elif u < 0.82:
			var t2: float = (u - 0.58) / 0.24
			var e2: float = t2 * t2 * (3.0 - 2.0 * t2)
			stroke_p = Vector3(sx * lerpf(0.44, 0.34, e2), lerpf(-0.26, -0.54, e2), lerpf(-0.44, -0.22, e2))
			scoop_twist = lerpf(-24.0, -18.0, e2)
		else:
			var t3: float = (u - 0.82) / 0.18
			stroke_p = Vector3(sx * lerpf(0.34, 0.16, t3), lerpf(-0.54, -0.40, t3), lerpf(-0.22, -0.34, t3))
			scoop_twist = lerpf(-18.0, -8.0, t3)

		var final_p: Vector3 = idle_p.lerp(stroke_p, swim_blend)
		var final_r := Vector3(-16.0 + scoop_twist * 0.45 * swim_blend, -sx * (10.0 + 14.0 * swim_blend), -sx * (20.0 + scoop_twist * 0.35 * swim_blend))
		if side_idx == 0:
			l_pos = final_p
			l_rot = final_r
		else:
			r_pos = final_p
			r_rot = final_r

	var arm_rate: float = clampf(16.0 * delta, 0.0, 1.0)
	fp_left_arm_mesh.position = fp_left_arm_mesh.position.lerp(l_pos, arm_rate)
	fp_left_arm_mesh.rotation_degrees = fp_left_arm_mesh.rotation_degrees.lerp(Vector3.ZERO, arm_rate)
	if fp_left_open_hand_node != null:
		fp_left_open_hand_node.rotation_degrees = fp_left_open_hand_node.rotation_degrees.lerp(l_rot, arm_rate)

	fp_right_swim_arm.position = fp_right_swim_arm.position.lerp(r_pos, arm_rate)
	fp_right_swim_arm.rotation_degrees = fp_right_swim_arm.rotation_degrees.lerp(Vector3.ZERO, arm_rate)
	if fp_right_open_hand_node != null:
		fp_right_open_hand_node.rotation_degrees = fp_right_open_hand_node.rotation_degrees.lerp(r_rot, arm_rate)

	# Keep both forearms anchored cleanly back to left/right shoulders!
	if fp_left_arm_pivot != null:
		var l_sh := Vector3(-0.38, -0.48, 0.24)
		var l_dir: Vector3 = (l_sh - fp_left_arm_mesh.position).normalized()
		var l_ref: Vector3 = Vector3.UP if absf(l_dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var lx: Vector3 = l_ref.cross(l_dir).normalized()
		var lz: Vector3 = lx.cross(l_dir).normalized()
		fp_left_arm_pivot.basis = Basis(lx, l_dir, lz)

	if fp_right_swim_pivot != null:
		var r_sh := Vector3(0.38, -0.48, 0.24)
		var r_dir: Vector3 = (r_sh - fp_right_swim_arm.position).normalized()
		var r_ref: Vector3 = Vector3.UP if absf(r_dir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var rx: Vector3 = r_ref.cross(r_dir).normalized()
		var rz: Vector3 = rx.cross(r_dir).normalized()
		fp_right_swim_pivot.basis = Basis(rx, r_dir, rz)


func start_skinning(carcass: Node3D) -> void:
	if is_skinning or is_dead or is_swimming or carcass == null:
		return
	if not bool(carcass.get_meta("is_dead", false)) or bool(carcass.get_meta("skinned", false)):
		return
	if int(carcass.get_meta("meat_yield", 0)) <= 0:
		return
	is_skinning = true
	skin_target = carcass
	skin_timer = 0.0
	skin_slice_count = 0
	skin_prev_pitch = cam_pitch
	skin_prev_weapon = weapon_mode
	_clear_aim()
	action_locked = true
	throw_pending = false
	melee_hit_pending = false
	_set_stance(Stance.CROUCH)
	# Face the animal carcass neatly so camera looks straight down at carving hands
	var to_c: Vector3 = carcass.global_position - global_position
	if Vector2(to_c.x, to_c.z).length() > 0.08:
		cam_yaw = atan2(-to_c.x, -to_c.z)
	_sync_weapon_visibility()
	_play_anim("Skinning", true, 0.14)


func _cancel_skinning() -> void:
	if not is_skinning:
		return
	is_skinning = false
	skin_target = null
	action_locked = false
	cam_pitch = skin_prev_pitch
	_set_stance(Stance.STAND)
	# Re-equip previous weapon cleanly after skinning (including Heavy Club!)
	_equip_weapon(skin_prev_weapon)


func _finish_skinning() -> void:
	var target: Node3D = skin_target
	is_skinning = false
	skin_target = null
	action_locked = false
	cam_pitch = clampf(skin_prev_pitch, -0.45, 0.35)
	_set_stance(Stance.STAND)
	if is_instance_valid(target):
		target.set_meta("skinned", true)
		var meat_amt: int = int(target.get_meta("meat_yield", 2))
		var m_name: String = String(target.get_meta("display_name", "Wildlife"))
		var species: String = String(target.get_meta("species", ""))
		var is_elder: bool = bool(target.get_meta("is_elder", false))
		var meat_added: int = add_item("meat", meat_amt)
		var parts: Array[String] = []
		if meat_added > 0:
			parts.append("+%d MEAT" % meat_added)
		else:
			parts.append("MEAT FULL")
		var hide_mult: int = 2 if _has_perk("hunter_1") else 1
		if species == "goat":
			add_item("goat_hide", 1 * hide_mult)
			parts.append("+%d GOAT HIDE" % hide_mult)
		elif species == "mammoth":
			if is_elder:
				add_item("elder_mammoth_hide", 1 * hide_mult)
				add_item("mammoth_tusk", 2 * hide_mult)
				parts.append("+%d ELDER HIDE" % hide_mult)
				parts.append("+%d TUSK" % (2 * hide_mult))
			else:
				add_item("mammoth_hide", 1 * hide_mult)
				add_item("mammoth_tusk", 1 * hide_mult)
				parts.append("+%d MAMMOTH HIDE" % hide_mult)
				parts.append("+%d TUSK" % hide_mult)
		elif species == "rhino":
			var h_amt: int = (2 if is_elder else 1) * hide_mult
			add_item("rhino_horn", h_amt)
			parts.append("+%d RHINO HORN" % h_amt)
		elif species == "sabertooth" or species == "lion":
			add_item("predator_fang", 1 * hide_mult)
			parts.append("+%d PREDATOR FANG" % hide_mult)
		elif species == "bear":
			add_item("bear_pelt", 1 * hide_mult)
			parts.append("+%d BEAR PELT" % hide_mult)
		_notify_toast("SKINNED %s: %s" % [m_name.to_upper(), ", ".join(parts)], Color(1.0, 0.72, 0.44))
		if carve_fx_particles != null:
			carve_fx_particles.global_position = target.global_position + Vector3(0.0, 0.52, 0.0)
			carve_fx_particles.restart()
			carve_fx_particles.emitting = true
	# Re-equip previous weapon cleanly after skinning (including Heavy Club!)
	_equip_weapon(skin_prev_weapon)


func _update_fp_skinning_arms(delta: float) -> void:
	var u: float = clampf(skin_timer / SKIN_DURATION, 0.0, 1.0)
	# Pitch camera down cleanly toward the carcass with visceral nod on each slice!
	var slice_nod: float = sin(u * PI * 3.0) * 0.035
	cam_pitch = lerpf(cam_pitch, -0.62 + slice_nod, clampf(8.0 * delta, 0.0, 1.0))
	cam_punch_roll = lerpf(cam_punch_roll, cos(u * PI * 3.0) * 0.028, clampf(10.0 * delta, 0.0, 1.0))

	if not is_first_person or fp_weapon_holder == null or fp_left_arm_mesh == null:
		return

	# Trigger fur/blood puff burst at the 3 exact slice peaks!
	var cur_slice: int = int(floor(u * 3.0))
	if cur_slice > skin_slice_count and cur_slice <= 2:
		skin_slice_count = cur_slice
		AudioManager.play_sfx_2d("combat/skinning_carve", -2.5, 0.10, 0.16)
		if carve_fx_particles != null and is_instance_valid(skin_target):
			carve_fx_particles.global_position = skin_target.global_position + Vector3(0.0, 0.48, 0.0)
			carve_fx_particles.restart()
			carve_fx_particles.emitting = true

	# Left bare open hand presses & holds down the pelt in the lower-left foreground
	fp_left_arm_mesh.visible = true
	if fp_left_fist_node != null:
		fp_left_fist_node.visible = false
	if fp_left_open_hand_node != null:
		fp_left_open_hand_node.visible = true
	var brace_pos := Vector3(-0.22, -0.26 + sin(u * PI * 3.0) * 0.015, -0.44)
	fp_left_arm_mesh.position = fp_left_arm_mesh.position.lerp(brace_pos, clampf(18.0 * delta, 0.0, 1.0))
	fp_left_arm_mesh.rotation_degrees = fp_left_arm_mesh.rotation_degrees.lerp(Vector3.ZERO, clampf(16.0 * delta, 0.0, 1.0))
	if fp_left_open_hand_node != null:
		fp_left_open_hand_node.rotation_degrees = fp_left_open_hand_node.rotation_degrees.lerp(Vector3(-28.0, -10.0, -18.0), clampf(16.0 * delta, 0.0, 1.0))
	if fp_left_arm_pivot != null:
		var sh := Vector3(-0.38, -0.48, 0.24)
		var ldir: Vector3 = (sh - fp_left_arm_mesh.position).normalized()
		var lref: Vector3 = Vector3.UP if absf(ldir.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var lx: Vector3 = lref.cross(ldir).normalized()
		var lz: Vector3 = lx.cross(ldir).normalized()
		fp_left_arm_pivot.basis = Basis(lx, ldir, lz)

	# Right forearm sweeps the Stone Knife across the carcass in 3 crisp carving strokes!
	var s_phase: float = fmod(u * 3.0, 1.0)
	var cut_pos := Vector3.ZERO
	var cut_rot := Vector3.ZERO
	if s_phase < 0.28:
		var t0: float = s_phase / 0.28
		cut_pos = Vector3(lerpf(0.24, 0.30, t0), lerpf(-0.22, -0.14, t0), lerpf(-0.38, -0.34, t0))
		cut_rot = Vector3(lerpf(8.0, 22.0, t0), lerpf(16.0, -12.0, t0), lerpf(14.0, -18.0, t0))
	elif s_phase < 0.72:
		var t1: float = (s_phase - 0.28) / 0.44
		var e1: float = t1 * t1 * (3.0 - 2.0 * t1)
		cut_pos = Vector3(lerpf(0.30, -0.06, e1), lerpf(-0.14, -0.30, e1), lerpf(-0.34, -0.52, e1))
		cut_rot = Vector3(lerpf(22.0, -28.0, e1), lerpf(-12.0, 42.0, e1), lerpf(-18.0, 44.0, e1))
	else:
		var t2: float = (s_phase - 0.72) / 0.28
		cut_pos = Vector3(lerpf(-0.06, 0.24, t2), lerpf(-0.30, -0.22, t2), lerpf(-0.52, -0.38, t2))
		cut_rot = Vector3(lerpf(-28.0, 8.0, t2), lerpf(42.0, 16.0, t2), lerpf(44.0, 14.0, t2))

	var rate: float = clampf(26.0 * delta, 0.0, 1.0)
	fp_weapon_holder.position = fp_weapon_holder.position.lerp(cut_pos, rate)
	fp_weapon_holder.rotation_degrees = fp_weapon_holder.rotation_degrees.lerp(cut_rot, rate)


func _update_fp_viewmodel(delta: float, move_speed_flat: float, is_sprinting: bool) -> void:
	if is_skinning:
		_update_fp_skinning_arms(delta)
		return
	if is_swimming:
		_update_fp_swim_arms(delta, move_speed_flat, is_sprinting)
		return
	if not is_first_person or fp_weapon_holder == null:
		return
	if fp_right_swim_arm != null:
		fp_right_swim_arm.visible = false
	swim_bob_y = lerpf(swim_bob_y, 0.0, clampf(10.0 * delta, 0.0, 1.0))
	swim_roll = lerpf(swim_roll, 0.0, clampf(10.0 * delta, 0.0, 1.0))
	if fp_left_open_hand_node != null:
		fp_left_open_hand_node.rotation_degrees = fp_left_open_hand_node.rotation_degrees.lerp(Vector3(6.0, -24.0, -34.0), clampf(16.0 * delta, 0.0, 1.0))

	# Base idle resting offset & angle per weapon (Far Cry Primal framing!)
	# Knife: angled forward-inward showing sharp 3/4 flint edge, tucked low-right
	var base_pos := Vector3(0.29, -0.28, -0.46)
	var base_rot := Vector3(4.0, 18.0, 16.0)
	if weapon_mode == WeaponMode.SPEAR:
		base_pos = Vector3(0.28, -0.29, -0.28)
		base_rot = Vector3(11.0, 32.0, 10.0)
		if is_sprinting and not is_aiming:
			base_pos = Vector3(0.24, -0.33, -0.24)
			base_rot = Vector3(6.0, 40.0, 16.0)
	elif weapon_mode == WeaponMode.PEBBLE:
		base_pos = Vector3(0.27, -0.28, -0.44)
		base_rot = Vector3(14.0, 12.0, 12.0)
	elif weapon_mode == WeaponMode.BAIT:
		base_pos = Vector3(0.28, -0.31, -0.48)
		base_rot = Vector3(16.0, 16.0, 10.0)
	elif weapon_mode == WeaponMode.TORCH:
		base_pos = Vector3(0.30, -0.24, -0.48)
		base_rot = Vector3(-10.0, 10.0, 8.0)
		if is_aiming:
			base_pos = Vector3(0.24, -0.08, -0.58)
			base_rot = Vector3(-16.0, 14.0, 4.0)
		elif is_sprinting:
			base_pos = Vector3(0.26, -0.28, -0.44)
			base_rot = Vector3(-18.0, 16.0, 14.0)
	elif weapon_mode == WeaponMode.KNIFE and is_sprinting and not is_aiming:
		base_pos = Vector3(0.26, -0.32, -0.40)
		base_rot = Vector3(-6.0, 28.0, 26.0)

	# Aim stance (Right-Click hold):
	# All 3 throwables raise high-right beside the head/cheek while the left open hand sights the target!
	var aim_pos := base_pos
	var aim_rot := base_rot
	var aiming_throwable: bool = (is_aiming and ammo_in_hand and weapon_mode in [WeaponMode.SPEAR, WeaponMode.KNIFE, WeaponMode.PEBBLE, WeaponMode.BAIT])
	if aiming_throwable:
		if weapon_mode == WeaponMode.SPEAR:
			aim_pos = Vector3(0.35, 0.16, -0.12)
			aim_rot = Vector3(-3.0, 10.0, -14.0)
		elif weapon_mode == WeaponMode.KNIFE:
			# Far Cry 4 / Primal Throwing Shard cocked high-right, canted inward ready to whip!
			aim_pos = Vector3(0.31, 0.08, -0.36)
			aim_rot = Vector3(24.0, 26.0, 26.0)
		elif weapon_mode == WeaponMode.PEBBLE or weapon_mode == WeaponMode.BAIT:
			# Pulled back & raised over right shoulder ready to hurl!
			aim_pos = Vector3(0.33, 0.10, -0.30)
			aim_rot = Vector3(26.0, -10.0, -16.0)

	# Lower weapon subtly when prone
	if stance == Stance.PRONE:
		aim_pos.y -= 0.06
		aim_pos.z += 0.04

	# Smooth breathing + movement bob
	var bob_freq: float = 1.6
	var bob_amp_x: float = 0.005
	var bob_amp_y: float = 0.006
	if move_speed_flat > 0.4 and is_on_floor():
		bob_freq = 12.5 if is_sprinting else (5.0 if stance == Stance.PRONE else 8.2)
		var stance_mult: float = 0.45 if stance == Stance.PRONE else (0.72 if stance == Stance.CROUCH else 1.0)
		var aim_mult: float = 0.30 if is_aiming else 1.0
		bob_amp_x = (0.022 if is_sprinting else 0.013) * stance_mult * aim_mult
		bob_amp_y = (0.026 if is_sprinting else 0.015) * stance_mult * aim_mult
	bob_phase += delta * bob_freq

	var bob_vec := Vector3(
		cos(bob_phase * 0.5) * bob_amp_x + sway_offset.x,
		abs(sin(bob_phase)) * -bob_amp_y + sway_offset.y - vm_equip_drop,
		0.0
	)
	sway_offset = sway_offset.lerp(Vector2.ZERO, clampf(10.0 * delta, 0.0, 1.0))
	vm_equip_drop = lerpf(vm_equip_drop, 0.0, clampf(10.0 * delta, 0.0, 1.0))

	# Attack procedural animation offset (Slash / Two-Handed Thrust / Spear, Knife & Pebble Throws!)
	var atk_pos := Vector3.ZERO
	var atk_rot := Vector3.ZERO
	var attacking_now: bool = vm_attack_timer > 0.0
	var is_throw_anim: bool = attacking_now and vm_attack_kind in ["throw", "throw_knife", "throw_pebble"]
	var throw_follow_p: float = 0.0
	if fp_slash_arc != null:
		fp_slash_arc.visible = false
	if attacking_now:
		vm_attack_timer = maxf(0.0, vm_attack_timer - delta)
		var p: float = 1.0 - (vm_attack_timer / maxf(vm_attack_dur, 0.01))
		if vm_attack_kind == "slash":
			# High, unmistakable 4-beat Far Cry slash RIGHT ACROSS THE CENTER OF THE SCREEN!
			# Alternates Right->Left forehand and Left->Right backhand on consecutive clicks.
			var start_pos := Vector3(0.10, 0.22, 0.04) if not knife_slash_flip else Vector3(-0.44, 0.18, -0.06)
			var end_pos := Vector3(-0.46, 0.06, -0.22) if not knife_slash_flip else Vector3(0.16, 0.08, -0.20)
			var start_rot := Vector3(14.0, -18.0, -32.0) if not knife_slash_flip else Vector3(-18.0, 54.0, 62.0)
			var end_rot := Vector3(-26.0, 54.0, 62.0) if not knife_slash_flip else Vector3(-22.0, -34.0, -48.0)
			if p < 0.20:
				var t1: float = p / 0.20
				var e1: float = t1 * t1
				atk_pos = start_pos * e1
				atk_rot = start_rot * e1
			elif p < 0.48:
				var t2: float = (p - 0.20) / 0.28
				var e2: float = 1.0 - pow(1.0 - t2, 3.0)
				var arc_bulge: float = sin(t2 * PI)
				atk_pos = start_pos.lerp(end_pos, e2) + Vector3(0.0, 0.08 * arc_bulge, -0.14 * arc_bulge)
				atk_rot = start_rot.lerp(end_rot, e2)
			elif p < 0.62:
				# Brief readable follow-through hold at the end of the cut!
				var t3: float = (p - 0.48) / 0.14
				atk_pos = end_pos + Vector3(0.0, -0.02 * t3, 0.02 * t3)
				atk_rot = end_rot
			else:
				var t4: float = (p - 0.62) / 0.38
				var s4: float = t4 * t4 * (3.0 - 2.0 * t4)
				atk_pos = end_pos.lerp(Vector3.ZERO, s4)
				atk_rot = end_rot.lerp(Vector3.ZERO, s4)

			# Flash translucent crescent slash trail right across crosshair during the active cut!
			if fp_slash_arc != null and fp_slash_mat != null and p >= 0.20 and p <= 0.54:
				var sp: float = (p - 0.20) / 0.34
				var alpha: float = sin(sp * PI) * 0.62
				fp_slash_arc.visible = true
				fp_slash_arc.rotation_degrees = Vector3(0.0, 0.0, -24.0 if not knife_slash_flip else 24.0)
				fp_slash_arc.scale = Vector3(-1.0 if knife_slash_flip else 1.0, 1.0, 1.0) * lerpf(0.82, 1.15, sp)
				fp_slash_mat.albedo_color = Color(0.96, 0.92, 0.82, alpha)
		elif vm_attack_kind == "torch_swing":
			var sp_t := Vector3(0.16, 0.14, 0.04)
			var ep_t := Vector3(-0.34, 0.04, -0.24)
			var sr_t := Vector3(12.0, -16.0, -24.0)
			var er_t := Vector3(-34.0, 38.0, 42.0)
			if p < 0.25:
				var e1: float = (p / 0.25) * (p / 0.25)
				atk_pos = sp_t * e1
				atk_rot = sr_t * e1
			elif p < 0.56:
				var e2: float = 1.0 - pow(1.0 - (p - 0.25) / 0.31, 3.0)
				atk_pos = sp_t.lerp(ep_t, e2)
				atk_rot = sr_t.lerp(er_t, e2)
			else:
				var e3: float = (p - 0.56) / 0.44
				atk_pos = ep_t.lerp(Vector3.ZERO, e3)
				atk_rot = er_t.lerp(Vector3.ZERO, e3)
		elif vm_attack_kind == "takedown":
			# Brutal Far Cry Primal overhead/chest knife plunge!
			var raise_p := Vector3(0.08, 0.28, -0.02)
			var plunge_p := Vector3(-0.22, -0.06, -0.36)
			var raise_r := Vector3(32.0, -12.0, -34.0)
			var plunge_r := Vector3(-56.0, 34.0, 38.0)
			if p < 0.28:
				var e1: float = 1.0 - pow(1.0 - p / 0.28, 2.0)
				atk_pos = raise_p * e1
				atk_rot = raise_r * e1
			elif p < 0.52:
				var e2: float = 1.0 - pow(1.0 - (p - 0.28) / 0.24, 3.0)
				atk_pos = raise_p.lerp(plunge_p, e2)
				atk_rot = raise_r.lerp(plunge_r, e2)
			else:
				var e3: float = (p - 0.52) / 0.48
				atk_pos = plunge_p.lerp(Vector3.ZERO, e3)
				atk_rot = plunge_r.lerp(Vector3.ZERO, e3)
		elif vm_attack_kind == "thrust":
			# Snappy 4-beat Far Cry Primal two-handed thrust:
			# 1) Fast coil-back -> 2) Explosive straight snap-lunge -> 3) Crisp impact hold -> 4) Weighty recover!
			var stab_z: float = 0.0
			var align: float = 0.0
			if p < 0.15:
				var t1: float = p / 0.15
				stab_z = 0.15 * (t1 * t1)
				align = t1
			elif p < 0.32:
				var t2: float = (p - 0.15) / 0.17
				var ease_out: float = 1.0 - pow(1.0 - t2, 3.0)
				stab_z = lerpf(0.15, -0.46, ease_out)
				align = 1.0
			elif p < 0.46:
				stab_z = -0.46 + sin((p - 0.32) * 95.0) * 0.007
				align = 1.0
			else:
				var t4: float = (p - 0.46) / 0.54
				var smooth: float = t4 * t4 * (3.0 - 2.0 * t4)
				stab_z = lerpf(-0.46, 0.0, smooth)
				align = 1.0 - smooth
			atk_pos = Vector3(-0.14 * align, 0.11 * align, stab_z)
			atk_rot = Vector3(-9.0 * align, -27.0 * align, -12.0 * align)
		elif vm_attack_kind == "throw_knife":
			# Signature Far Cry Primal wrist-whip throwing shard flick across center-left!
			throw_follow_p = sin(p * PI)
			var whip: float = 1.0 - pow(1.0 - clampf(p / 0.28, 0.0, 1.0), 3.0)
			var settle: float = 1.0 - clampf((p - 0.28) / 0.72, 0.0, 1.0)
			var heave: float = whip * (0.25 + 0.75 * settle)
			atk_pos = Vector3(-0.30 * heave, -0.22 * heave, -0.34 * heave)
			atk_rot = Vector3(-72.0 * heave, 28.0 * heave, 36.0 * heave)
		elif vm_attack_kind == "throw_pebble":
			# Crisp overhand / hip-toss stone throw with clean follow-through!
			throw_follow_p = sin(p * PI)
			if p < 0.18:
				var t1: float = p / 0.18
				atk_pos = Vector3(0.06 * t1, 0.12 * t1, 0.10 * t1)
				atk_rot = Vector3(24.0 * t1, -8.0 * t1, -12.0 * t1)
			else:
				var t2: float = (p - 0.18) / 0.82
				var whip: float = 1.0 - pow(1.0 - clampf(t2 / 0.30, 0.0, 1.0), 3.0)
				var settle: float = 1.0 - clampf((t2 - 0.30) / 0.70, 0.0, 1.0)
				var heave: float = whip * (0.30 + 0.70 * settle)
				atk_pos = Vector3(-0.24 * heave, -0.18 * heave, -0.32 * heave)
				atk_rot = Vector3(-56.0 * heave, 18.0 * heave, 20.0 * heave)
		elif vm_attack_kind == "throw":
			throw_follow_p = sin(p * PI)
			var whip: float = 1.0 - pow(1.0 - clampf(p / 0.30, 0.0, 1.0), 3.0)
			var settle: float = 1.0 - clampf((p - 0.30) / 0.70, 0.0, 1.0)
			var heave: float = whip * (0.35 + 0.65 * settle)
			atk_pos = Vector3(-0.22 * heave, -0.18 * heave, -0.40 * heave)
			atk_rot = Vector3(-42.0 * heave, 16.0 * heave, 18.0 * heave)

	# First-person weapon-vs-environment collision pullback!
	# Keeps the 2.15m Stone Spear & Knife from clipping inside walls, boulders, trees, or huts.
	var target_pull: float = 0.0
	if ammo_in_hand and weapon_mode != WeaponMode.NONE:
		var probe_len: float = 1.65 if weapon_mode == WeaponMode.SPEAR else (0.72 if weapon_mode == WeaponMode.KNIFE else 0.55)
		var q_wall := PhysicsRayQueryParameters3D.create(camera.global_position, camera.global_position + (-camera.global_transform.basis.z.normalized()) * probe_len)
		q_wall.exclude = [get_rid()]
		var wall_hit := get_world_3d().direct_space_state.intersect_ray(q_wall)
		if not wall_hit.is_empty():
			var wd: float = camera.global_position.distance_to(wall_hit["position"] as Vector3)
			target_pull = clampf(1.0 - (wd - 0.25) / maxf(probe_len - 0.25, 0.1), 0.0, 1.0)
	vm_wall_pull = lerpf(vm_wall_pull, target_pull, clampf(14.0 * delta, 0.0, 1.0))
	vm_bounce_pos = vm_bounce_pos.lerp(Vector3.ZERO, clampf(14.0 * delta, 0.0, 1.0))
	vm_bounce_rot = vm_bounce_rot.lerp(Vector3.ZERO, clampf(14.0 * delta, 0.0, 1.0))

	if vm_wall_pull > 0.01:
		aim_pos.z += vm_wall_pull * (0.28 if weapon_mode == WeaponMode.SPEAR else 0.14)
		aim_pos.y -= vm_wall_pull * 0.07
		aim_rot.x += vm_wall_pull * (26.0 if weapon_mode == WeaponMode.SPEAR else 16.0)
		aim_rot.y += vm_wall_pull * 10.0

	var target_pos: Vector3 = aim_pos + bob_vec + atk_pos + vm_bounce_pos
	var target_rot: Vector3 = aim_rot + atk_rot + vm_bounce_rot
	var lerp_speed: float = 44.0 if attacking_now else (20.0 if aiming_throwable else 15.0)
	var lerp_rate: float = clampf(lerp_speed * delta, 0.0, 1.0)
	fp_weapon_holder.position = fp_weapon_holder.position.lerp(target_pos, lerp_rate)
	fp_weapon_holder.rotation_degrees = fp_weapon_holder.rotation_degrees.lerp(target_rot, lerp_rate)

	# Drive LEFT arm:
	# - Spear idle/walk/run/thrust: left fist locked two-handed onto the spear shaft
	# - Aiming/throwing Spear, Knife, OR Pebble: outstretched open-palm sighting hand on lower-left!
	if fp_left_arm_mesh != null:
		var show_open_hand: bool = aiming_throwable or is_throw_anim
		var show_spear_grip: bool = (weapon_mode == WeaponMode.SPEAR and ammo_in_hand and not show_open_hand)
		fp_left_arm_mesh.visible = (show_open_hand or show_spear_grip)

		if fp_left_arm_mesh.visible:
			if fp_left_fist_node != null:
				fp_left_fist_node.visible = show_spear_grip
			if fp_left_open_hand_node != null:
				fp_left_open_hand_node.visible = show_open_hand

			if show_open_hand:
				var sight_pos := Vector3(-0.22, -0.14, -0.44) + bob_vec * 0.75
				if weapon_mode != WeaponMode.SPEAR:
					sight_pos = Vector3(-0.24, -0.18, -0.46) + bob_vec * 0.75
				if is_throw_anim:
					sight_pos += Vector3(-0.14 * throw_follow_p, -0.10 * throw_follow_p, 0.18 * throw_follow_p)
				fp_left_arm_mesh.position = fp_left_arm_mesh.position.lerp(sight_pos, clampf(22.0 * delta, 0.0, 1.0))
				fp_left_arm_mesh.rotation_degrees = fp_left_arm_mesh.rotation_degrees.lerp(Vector3.ZERO, clampf(20.0 * delta, 0.0, 1.0))
			else:
				var grip_in_rig: Vector3 = fp_weapon_holder.transform * fp_spear_front_grip
				var grip_lerp: float = 1.0 if attacking_now else clampf(32.0 * delta, 0.0, 1.0)
				fp_left_arm_mesh.position = fp_left_arm_mesh.position.lerp(grip_in_rig, grip_lerp)
				fp_left_arm_mesh.rotation_degrees = fp_left_arm_mesh.rotation_degrees.lerp(Vector3.ZERO, clampf(24.0 * delta, 0.0, 1.0))

			# Orient left forearm smoothly back toward the player's left shoulder so it NEVER detaches!
			if fp_left_arm_pivot != null:
				var shoulder_anchor := Vector3(-0.38, -0.48, 0.24)
				var to_shoulder: Vector3 = (shoulder_anchor - fp_left_arm_mesh.position).normalized()
				var side_ref: Vector3 = Vector3.UP if abs(to_shoulder.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
				var x_ax: Vector3 = side_ref.cross(to_shoulder).normalized()
				var z_ax: Vector3 = x_ax.cross(to_shoulder).normalized()
				fp_left_arm_pivot.basis = Basis(x_ax, to_shoulder, z_ax)


func _respawn() -> void:
	is_dead = false
	_clear_aim()
	player_burn_timer = 0.0
	player_burn_tick_cd = 0.0
	action_locked = false
	throw_pending = false
	melee_hit_pending = false
	hitstop_timer = 0.0
	ammo_in_hand = true
	respawn_weapon_timer = 0.0
	stance = Stance.STAND
	current_stance_label = "Standing"
	is_swimming = false
	is_underwater = false
	is_skinning = false
	skin_target = null
	is_takedown = false
	takedown_victim = null
	takedown_candidate = null
	is_wheel_open = false
	is_resting = false
	player_hp = player_max_hp
	swim_bob_y = 0.0
	swim_roll = 0.0
	swim_blend = 0.0
	if surface_splash_particles != null:
		surface_splash_particles.emitting = false
	_sync_weapon_visibility()
	_apply_perspective()
	velocity = Vector3.ZERO
	global_position = spawn_point
	reset_physics_interpolation()
	_play_anim(_idle_anim(), true, 0.08)


func ensure_armed_after_respawn() -> void:
	var wkey: String = _weapon_inv_key(weapon_mode)
	if weapon_mode == WeaponMode.NONE or (wkey != "" and int(inv.get(wkey, 0)) <= 0):
		if int(inv.get("spear", 0)) > 0:
			weapon_mode = WeaponMode.SPEAR
		elif int(inv.get("knife", 0)) > 0:
			weapon_mode = WeaponMode.KNIFE
		elif int(inv.get("stone", 0)) > 0:
			weapon_mode = WeaponMode.PEBBLE
	ammo_in_hand = true
	respawn_weapon_timer = 0.0
	_refresh_weapon_label()
	_sync_weapon_visibility()
	_play_anim(_idle_anim(), true, 0.08)


func _update_torch_fx(delta: float) -> void:
	var lit: bool = is_torch_lit()
	if torch_light != null:
		torch_light.visible = lit
	if fp_torch_embers != null:
		fp_torch_embers.emitting = lit
	if not lit:
		return
	torch_flicker_t += delta
	var wave: float = 0.88 + 0.08 * sin(torch_flicker_t * 14.2) + 0.05 * cos(torch_flicker_t * 23.7)
	var parent_n := get_parent()
	var nf: float = float(parent_n.get("cur_night_factor")) if parent_n != null else 0.0
	if torch_light != null:
		var base_e: float = lerpf(3.4, 5.8, nf) * (1.22 if is_aiming else 1.0)
		torch_light.light_energy = base_e * wave
		torch_light.omni_range = lerpf(18.0, 26.0, nf) * (1.25 if is_aiming else 1.0)
	if fp_torch_flame_outer != null:
		fp_torch_flame_outer.scale = Vector3(0.92 + 0.14 * sin(torch_flicker_t * 18.0), 0.90 + 0.22 * wave, 0.92 + 0.14 * cos(torch_flicker_t * 16.0))
	if fp_torch_flame_inner != null:
		fp_torch_flame_inner.scale = Vector3(0.94 + 0.10 * cos(torch_flicker_t * 21.0), 0.92 + 0.18 * wave, 0.94 + 0.10 * sin(torch_flicker_t * 19.0))
	if fp_spear_flame != null and fp_spear_flame.visible:
		fp_spear_flame.scale = Vector3(0.92 + 0.12 * sin(torch_flicker_t * 19.0), 0.90 + 0.24 * wave, 0.92 + 0.12 * cos(torch_flicker_t * 17.0))


func find_takedown_target() -> CharacterBody3D:
	if is_dead or is_swimming or is_skinning or is_wheel_open or is_resting or is_takedown or camera == null:
		return null
	var space := get_world_3d().direct_space_state
	var cam_pos: Vector3 = camera.global_position
	var cam_fwd: Vector3 = -camera.global_transform.basis.z.normalized()
	var ppos: Vector3 = global_position
	var best: CharacterBody3D = null
	var best_score: float = 999.0

	for node in get_tree().get_nodes_in_group("demo_enemies"):
		if not (node is CharacterBody3D) or not is_instance_valid(node):
			continue
		var en := node as CharacterBody3D
		if bool(en.get_meta("is_dead", false)) or bool(en.get_meta("is_boss", false)) or bool(en.get_meta("is_outpost_boss", false)) or bool(en.get_meta("is_elite_tanker", false)) or String(en.get_meta("enemy_class", "")) == "tanker":
			continue
		var epos: Vector3 = en.global_position
		var diff: Vector3 = epos - ppos
		var flat_d: float = Vector2(diff.x, diff.z).length()
		var max_td_r: float = 9.0 if knife_tier >= 1 else 7.4
		if flat_d > max_td_r or flat_d < 0.7 or absf(diff.y) > 2.6:
			continue
		var dir_cam: Vector3 = ((epos + Vector3(0.0, 1.15, 0.0)) - cam_pos).normalized()
		if cam_fwd.dot(dir_cam) < 0.60:
			continue
		# Valid if unaware (GUARD/PATROL/SUSPICIOUS/INVESTIGATE) OR player approaches from behind!
		var threat_lvl: int = int(en.call("get_threat_level")) if en.has_method("get_threat_level") else 0
		var efwd: Vector3 = en.global_transform.basis.z.normalized()
		var to_player_n: Vector3 = Vector3(-diff.x, 0.0, -diff.z).normalized()
		var from_behind: bool = (efwd.dot(to_player_n) < -0.12)
		if threat_lvl >= 2 and not from_behind:
			continue
		# Physics LOS check so you never dash through walls/huts!
		var q := PhysicsRayQueryParameters3D.create(cam_pos, epos + Vector3(0.0, 1.15, 0.0))
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and hit.get("collider") != en:
			continue
		var score: float = flat_d + (1.0 - cam_fwd.dot(dir_cam)) * 4.0
		if score < best_score:
			best_score = score
			best = en
	return best


func try_start_takedown() -> bool:
	var victim := find_takedown_target()
	if victim == null:
		return false
	is_takedown = true
	takedown_victim = victim
	takedown_candidate = null
	takedown_timer = 0.0
	takedown_did_kill = false
	takedown_prev_weapon = weapon_mode
	_clear_aim()
	action_locked = true
	throw_pending = false
	melee_hit_pending = false
	if stance != Stance.STAND:
		_set_stance(Stance.STAND)
	takedown_start_pos = global_position
	var to_v: Vector3 = victim.global_position - global_position
	var flat_dir: Vector3 = Vector3(to_v.x, 0.0, to_v.z).normalized() if Vector2(to_v.x, to_v.z).length() > 0.05 else Vector3.FORWARD
	takedown_stop_pos = victim.global_position - flat_dir * 1.18
	takedown_stop_pos.y = victim.global_position.y + 0.05
	if victim.has_method("enter_takedown_victim"):
		victim.call("enter_takedown_victim", self)
	_sync_weapon_visibility()
	fov_kick = 9.5
	return true


func _update_takedown(delta: float) -> void:
	takedown_timer += delta
	if takedown_victim == null or not is_instance_valid(takedown_victim):
		_finish_takedown()
		return
	var vpos: Vector3 = takedown_victim.global_position
	# Smooth camera lock onto victim's shoulders/neck during the rush-stab!
	var look_v: Vector3 = (vpos + Vector3(0.0, 1.28, 0.0)) - camera.global_position
	if look_v.length_squared() > 0.01:
		var target_yaw: float = atan2(-look_v.x, -look_v.z)
		var flat_l: float = maxf(0.1, Vector2(look_v.x, look_v.z).length())
		var target_pitch: float = clampf(atan2(look_v.y, flat_l), -0.75, 0.65)
		cam_yaw = lerp_angle(cam_yaw, target_yaw, clampf(16.0 * delta, 0.0, 1.0))
		cam_pitch = lerpf(cam_pitch, target_pitch, clampf(16.0 * delta, 0.0, 1.0))
		_apply_cam_rotation()

	# Beat 1 (0.00..0.27s): Explosive rush dash straight into blade range!
	if takedown_timer < 0.27:
		var t: float = clampf(takedown_timer / 0.27, 0.0, 1.0)
		var ease_t: float = 1.0 - pow(1.0 - t, 3.0)
		var next_p: Vector3 = takedown_start_pos.lerp(takedown_stop_pos, ease_t)
		velocity = (next_p - global_position) / maxf(delta, 0.008)
		velocity.y = clampf(velocity.y, -8.0, 8.0)
		move_and_slide()
	else:
		velocity = Vector3.ZERO

	# Beat 2 (t >= 0.27s): Brutal Stone Knife plunge + silent lethal kill!
	if not takedown_did_kill and takedown_timer >= 0.27:
		takedown_did_kill = true
		AudioManager.play_sfx_2d("combat/takedown_stab", 0.0, 0.06, 0.25)
		vm_attack_kind = "takedown"
		vm_attack_dur = 0.34
		vm_attack_timer = vm_attack_dur
		hitstop_timer = 0.072
		fov_kick = -5.0
		cam_punch_pitch = 0.062
		cam_punch_roll = -0.052
		var push_d: Vector3 = (vpos - global_position).normalized()
		var hit_p: Vector3 = vpos + Vector3(0.0, 1.24, 0.0)
		var tinfo := {
			"damage": 999.0,
			"hit_zone": "head",
			"is_headshot": true,
			"weapon_kind": "takedown",
			"stealth_takedown": true,
			"attacker": self,
			"push_dir": push_d,
			"hit_pos": hit_p,
			"hit_norm": -push_d,
		}
		_react_mob_hit(takedown_victim, push_d, 999.0, hit_p, -push_d, self, tinfo)
		_emit_noise(vpos, 4.0, "combat_impact")
		# Fang Knife heals +20 HP on every Takedown!
		if knife_tier >= 1:
			player_hp = minf(player_max_hp, player_hp + 20.0)
			_notify_toast("FANG TAKEDOWN · +20 HP", Color(0.68, 0.98, 0.58))
		# Shadow Slacker Tier 2 (Chain Takedown): auto-hurl a lethal bonus knife at a nearby enemy (<=10m)!
		if _has_perk("shadow_2"):
			var chain_best: Node3D = null
			var chain_d2: float = 10.0 * 10.0
			for node_c in get_tree().get_nodes_in_group("demo_enemies"):
				if node_c == takedown_victim or not (node_c is Node3D) or not is_instance_valid(node_c):
					continue
				if bool(node_c.get_meta("is_dead", false)) or bool(node_c.get_meta("is_boss", false)) or bool(node_c.get_meta("is_elite_tanker", false)) or String(node_c.get_meta("enemy_class", "")) == "tanker":
					continue
				var cd2: float = (node_c as Node3D).global_position.distance_squared_to(vpos)
				if cd2 < chain_d2:
					chain_d2 = cd2
					chain_best = node_c as Node3D
			if chain_best != null:
				var cpos: Vector3 = chain_best.global_position + Vector3(0.0, 1.25, 0.0)
				var cdir: Vector3 = (cpos - global_position).normalized()
				var cinfo := {
					"damage": 999.0,
					"hit_zone": "head",
					"is_headshot": true,
					"weapon_kind": "thrown_knife",
					"stealth_takedown": true,
					"attacker": self,
					"push_dir": cdir,
					"hit_pos": cpos,
					"hit_norm": -cdir,
				}
				_react_mob_hit(chain_best, cdir, 999.0, cpos, -cdir, self, cinfo)
				AudioManager.play_sfx_2d("combat/throw_whoosh", -1.0, 0.08, 0.06)
				_notify_toast("CHAIN TAKEDOWN!", Color(1.0, 0.42, 0.24))

	fov_kick = lerpf(fov_kick, 0.0, clampf(8.0 * delta, 0.0, 1.0))
	camera.fov = BASE_FOV + fov_kick
	_update_fp_viewmodel(delta, 0.0, false)

	if takedown_timer >= TAKEDOWN_DURATION:
		_finish_takedown()


func _finish_takedown() -> void:
	is_takedown = false
	takedown_victim = null
	action_locked = false
	melee_hit_pending = false
	throw_pending = false
	weapon_mode = takedown_prev_weapon
	var wkey: String = _weapon_inv_key(weapon_mode)
	ammo_in_hand = (weapon_mode == WeaponMode.NONE) or (weapon_mode == WeaponMode.CLUB and has_heavy_club) or (wkey != "" and int(inv.get(wkey, 0)) > 0)
	_sync_weapon_visibility()
	_refresh_weapon_label()
	if not is_dead and not is_swimming:
		_play_anim(_idle_anim(), true, 0.12)


func _physics_process(delta: float) -> void:
	if meat_heal_cd > 0.0:
		meat_heal_cd = maxf(0.0, meat_heal_cd - delta)
	if player_burn_timer > 0.0:
		if is_dead or is_swimming:
			player_burn_timer = 0.0
			player_burn_tick_cd = 0.0
		else:
			player_burn_timer = maxf(0.0, player_burn_timer - delta)
			player_burn_tick_cd -= delta
			if player_burn_tick_cd <= 0.0:
				player_burn_tick_cd = 1.0
				take_damage(player_burn_dps, Vector3.ZERO, player_burn_source)
	if fire_spear_timer > 0.0:
		fire_spear_timer = maxf(0.0, fire_spear_timer - delta)
		if fire_spear_timer <= 0.0:
			_sync_weapon_visibility()
			_refresh_weapon_label()
	if well_rested_timer > 0.0:
		well_rested_timer = maxf(0.0, well_rested_timer - delta)
		if not is_dead and player_hp < player_max_hp:
			var p_wr := get_parent()
			var gf_wr: Variant = p_wr.get("game_flow") if p_wr != null else null
			if gf_wr == null or int(gf_wr.get("threat_state")) < 2:
				player_hp = minf(player_max_hp, player_hp + 1.5 * delta)
	if is_napping:
		_update_power_nap(delta)
		return
	# Single-source debounced RMB aim state (zero polling/event fights, absorbs 15-100ms mouse switch micro-bounces!)
	if not bot_active:
		var blocked_aim: bool = is_dead or is_swimming or is_wheel_open or is_resting or is_skinning or is_takedown or is_napping
		if blocked_aim:
			_clear_aim()
		elif rmb_down and not is_aiming:
			# Sync if an external menu/overlay cleared is_aiming while tree was paused
			_clear_aim()
		elif not rmb_down and is_aiming:
			if aim_release_grace > 0.0:
				aim_release_grace -= delta
				if aim_release_grace <= 0.0:
					is_aiming = false
			else:
				is_aiming = false
	# Hitstop pulse (classic Far Cry Primal impact weight!)
	if hitstop_timer > 0.0:
		hitstop_timer -= delta
		if anim_player != null:
			anim_player.speed_scale = 0.06
		if hitstop_timer <= 0.0 and anim_player != null:
			anim_player.speed_scale = 1.0
	elif anim_player != null and anim_player.speed_scale != 1.0:
		anim_player.speed_scale = 1.0

	_update_projectiles(delta)
	_update_stance_geometry(delta)
	_update_torch_fx(delta)

	if is_takedown:
		_update_takedown(delta)
		return

	takedown_scan_timer -= delta
	if takedown_scan_timer <= 0.0:
		takedown_scan_timer = 0.08
		takedown_candidate = find_takedown_target()

	if melee_hit_pending:
		melee_hit_timer -= delta
		if melee_hit_timer <= 0.0:
			melee_hit_pending = false
			_check_melee_hit(melee_hit_range)

	if throw_pending:
		throw_timer -= delta
		if throw_timer <= 0.0:
			throw_pending = false
			_launch_projectile(pending_throw_weapon)

	if not ammo_in_hand and respawn_weapon_timer > 0.0:
		respawn_weapon_timer -= delta
		if respawn_weapon_timer <= 0.0:
			var wkey: String = _weapon_inv_key(weapon_mode)
			if wkey == "" or int(inv.get(wkey, 0)) > 0:
				ammo_in_hand = true
				vm_equip_drop = 0.22
				_sync_weapon_visibility()

	if hit_marker_timer > 0.0:
		hit_marker_timer = maxf(0.0, hit_marker_timer - delta)

	# Handle active Far Cry Primal carcass skinning sequence!
	if is_skinning:
		skin_timer += delta * (1.65 if _has_perk("hunter_1") else 1.0)
		velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		move_and_slide()
		_update_fp_skinning_arms(delta)
		_update_aim_arc()
		if skin_timer >= SKIN_DURATION:
			_finish_skinning()
		return

	if is_wheel_open or is_resting:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		move_and_slide()
		_update_aim_arc()
		return

	# Query exact water surface height & type from demo_main.gd
	var prev_swimming: bool = is_swimming
	var parent_node := get_parent()
	if parent_node != null and parent_node.has_method("get_water_info"):
		var winfo: Dictionary = parent_node.call("get_water_info", global_position)
		water_surface_y = float(winfo["y"])
		water_type = String(winfo["type"])
	else:
		water_surface_y = -9999.0
		water_type = ""
	water_depth = (water_surface_y - global_position.y) if water_surface_y > -900.0 else 0.0

	if swim_exit_cooldown > 0.0:
		swim_exit_cooldown = maxf(0.0, swim_exit_cooldown - delta)

	if not is_dead and water_surface_y > -900.0:
		var enter_d: float = 1.48 if swim_exit_cooldown > 0.0 else SWIM_ENTER_DEPTH
		if not is_swimming and water_depth >= enter_d:
			is_swimming = true
		elif is_swimming and (water_depth <= SWIM_EXIT_DEPTH or (is_on_floor() and water_depth <= 1.22)):
			is_swimming = false
			swim_exit_cooldown = 0.42
	else:
		is_swimming = false

	if is_swimming != prev_swimming:
		if is_swimming:
			AudioManager.play_sfx_2d("player/water_dive", -2.5, 0.08, 0.30)
			_clear_aim()
			throw_pending = false
			melee_hit_pending = false
			action_locked = false
			_set_stance(Stance.STAND)
			_play_anim("Swim_Idle", true, 0.18)
		else:
			vm_equip_drop = 0.22
			_play_anim(_idle_anim(), true, 0.16)
		_sync_weapon_visibility()

	if is_dead:
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)
		move_and_slide()
		is_underwater = false
		if surface_splash_particles != null:
			surface_splash_particles.emitting = false
		_update_aim_arc()
		return

	var ix: float = 0.0
	var iz: float = 0.0
	if bot_active:
		ix = clampf(bot_move.x, -1.0, 1.0)
		iz = clampf(bot_move.y, -1.0, 1.0)
	else:
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			ix -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			ix += 1.0
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			iz -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			iz += 1.0

	var input_vec := Vector2(ix, iz)
	if input_vec.length() > 1.0:
		input_vec = input_vec.normalized()

	var want_sprint: bool = ((bot_sprint if bot_active else Input.is_key_pressed(KEY_SHIFT)) or fast_explore_mode) and input_vec.length() > 0.05 and not is_aiming
	if want_sprint and stance != Stance.STAND:
		_set_stance(Stance.STAND)

	var cam_basis := Basis(Vector3.UP, cam_yaw)
	if is_swimming:
		# Far Cry Primal swimming + effortless Shoreline Climb-Out & Bank Mantle!
		var swim_spd: float = EXPLORE_SPEED * 0.5 if fast_explore_mode else (SWIM_SPRINT_SPEED if want_sprint else SWIM_SPEED)
		var fwd_3d: Vector3 = -camera.global_transform.basis.z.normalized()
		var right_3d: Vector3 = camera.global_transform.basis.x.normalized()
		var flat_move: Vector3 = cam_basis * Vector3(input_vec.x, 0.0, input_vec.y)
		flat_move.y = 0.0

		var horiz_dir: Vector3 = flat_move
		var vert_vel: float = 0.0
		var ascend_key: bool = Input.is_key_pressed(KEY_SPACE)
		var dive_key: bool = Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C)
		var target_surf_y: float = water_surface_y - SWIM_SURFACE_OFFSET

		if input_vec.length() > 0.05:
			var steer_3d: Vector3 = (fwd_3d * (-input_vec.y) + right_3d * input_vec.x)
			if steer_3d.length_squared() > 0.001:
				steer_3d = steer_3d.normalized()
			var diving_by_look: bool = (input_vec.y < -0.15 and cam_pitch < -0.26) or (global_position.y < target_surf_y - 0.14 and input_vec.y < -0.15 and cam_pitch < 0.04)
			if diving_by_look or (global_position.y < target_surf_y - 0.22 and input_vec.y < -0.15):
				horiz_dir = Vector3(steer_3d.x, 0.0, steer_3d.z)
				vert_vel = steer_3d.y * swim_spd
			else:
				horiz_dir = flat_move.normalized()
			if not is_first_person and horiz_dir.length() > 0.05:
				var swim_yaw: float = atan2(horiz_dir.x, horiz_dir.z)
				model_root.rotation.y = lerp_angle(model_root.rotation.y, swim_yaw, 9.0 * delta)

		# Smart Shoreline Probe: detect approaching riverbank, lake slope, marsh bank, or hot-spring ledge!
		var probe_dir: Vector3 = horiz_dir.normalized() if horiz_dir.length() > 0.05 else Vector3(fwd_3d.x, 0.0, fwd_3d.z).normalized()
		var near_shore: bool = is_on_floor() or is_on_wall()
		var shore_ground_y: float = -9999.0
		if not dive_key and water_depth <= 1.85 and probe_dir.length_squared() > 0.01:
			var space := get_world_3d().direct_space_state
			var p_ahead := Vector3(global_position.x + probe_dir.x * 1.45, water_surface_y + 1.85, global_position.z + probe_dir.z * 1.45)
			var q_sh := PhysicsRayQueryParameters3D.create(p_ahead, Vector3(p_ahead.x, water_surface_y - 1.18, p_ahead.z))
			q_sh.exclude = [get_rid()]
			var h_sh := space.intersect_ray(q_sh)
			if not h_sh.is_empty():
				shore_ground_y = (h_sh["position"] as Vector3).y
				if shore_ground_y >= water_surface_y - 1.15:
					near_shore = true

		# Pressing [Space] near shore/wall vaults straight out onto the bank / hot spring rim!
		if ascend_key and near_shore and water_depth <= 1.55:
			is_swimming = false
			swim_exit_cooldown = 0.55
			velocity.y = 6.6
			if probe_dir.length_squared() > 0.01:
				velocity.x = probe_dir.x * maxf(swim_spd, WALK_SPEED)
				velocity.z = probe_dir.z * maxf(swim_spd, WALK_SPEED)
			vm_equip_drop = 0.18
			_sync_weapon_visibility()
			_play_anim("Jump", true, 0.08)
			move_and_slide()
			return

		var climbing_shore: bool = false
		if ascend_key:
			vert_vel = SWIM_VERT_SPEED
		elif dive_key:
			vert_vel = -SWIM_VERT_SPEED
		elif near_shore and input_vec.length() > 0.05 and cam_pitch > -0.35:
			# Smooth auto-climb up rising shorelines & rocky banks without downward buoyancy drag!
			var climb_target_y: float = maxf(shore_ground_y + 0.12, water_surface_y - 0.45)
			if shore_ground_y > -900.0 and shore_ground_y <= water_surface_y + 1.45 and (is_on_wall() or climb_target_y > global_position.y + 0.08):
				climbing_shore = true
				vert_vel = 5.4 if is_on_wall() else 4.2
			else:
				vert_vel = clampf((target_surf_y - global_position.y) * 4.8, -1.6, 3.4)
		elif absf(vert_vel) < 0.05:
			# Gentle surface buoyancy keeps head/shoulders neatly floating right at waterline
			var diff_y: float = target_surf_y - global_position.y
			if diff_y > -0.12:
				vert_vel = clampf(diff_y * 4.8, -1.8, 3.2)
			else:
				# Underwater slight positive buoyancy (rises gently unless holding Ctrl/C or pitching down)
				vert_vel = 0.25 if global_position.y < target_surf_y - 0.20 else clampf(diff_y * 4.0, -1.5, 2.0)

		# Only clamp surface overshoot in OPEN water (NEVER pull player back down while climbing onto shore!)
		if not climbing_shore and not near_shore and global_position.y > target_surf_y + 0.05 and vert_vel > 0.0:
			vert_vel = (target_surf_y - global_position.y) * 6.0

		if horiz_dir.length() > 0.02:
			velocity.x = lerpf(velocity.x, horiz_dir.x * swim_spd, clampf(8.5 * delta, 0.0, 1.0))
			velocity.z = lerpf(velocity.z, horiz_dir.z * swim_spd, clampf(8.5 * delta, 0.0, 1.0))
		else:
			velocity.x = move_toward(velocity.x, 0.0, 8.5 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 8.5 * delta)
		velocity.y = lerpf(velocity.y, vert_vel, clampf((12.0 if climbing_shore else 8.0) * delta, 0.0, 1.0))

		move_and_slide()
		# If climbing lifted us onto the bank during this step, exit swim cleanly right away!
		var post_depth: float = (water_surface_y - global_position.y) if water_surface_y > -900.0 else 0.0
		if climbing_shore and (post_depth <= 1.08 or (is_on_floor() and post_depth <= 1.24)):
			is_swimming = false
			swim_exit_cooldown = 0.45
			vm_equip_drop = 0.18
			_sync_weapon_visibility()
			_play_anim(_walk_anim(), true, 0.14)
		was_on_floor = false
		jump_buffered = false

		is_underwater = (water_surface_y > -900.0 and camera.global_position.y < water_surface_y - 0.04)
		if is_underwater != was_underwater_audio:
			was_underwater_audio = is_underwater
			if is_underwater:
				AudioManager.play_sfx_2d("player/water_dive", -3.0, 0.08, 0.35)
		var swim_flat_spd: float = Vector2(velocity.x, velocity.z).length()
		if swim_flat_spd > 0.45:
			swim_sfx_timer -= delta
			if swim_sfx_timer <= 0.0:
				swim_sfx_timer = 0.48 if want_sprint else 0.64
				AudioManager.play_sfx_2d("player/swim_stroke", -5.0 if is_underwater else -3.5, 0.10, 0.30)
		else:
			swim_sfx_timer = minf(swim_sfx_timer, 0.15)
		_play_anim("Swim_Forward" if swim_flat_spd > 0.45 else "Swim_Idle", false, 0.22)

		if surface_splash_particles != null:
			var emit_splash: bool = (not is_underwater and swim_flat_spd > 0.45)
			if emit_splash:
				var f_flat: Vector3 = (cam_basis * Vector3.FORWARD).normalized()
				surface_splash_particles.global_position = Vector3(global_position.x, water_surface_y + 0.04, global_position.z) + f_flat * 0.72
			surface_splash_particles.emitting = emit_splash

		fov_kick = lerpf(fov_kick, 0.0, clampf(9.0 * delta, 0.0, 1.0))
		var uw_fov: float = UNDERWATER_FOV if is_underwater else (BASE_FOV + (3.5 if want_sprint else 0.0))
		cur_fov = lerpf(cur_fov, uw_fov, clampf(8.0 * delta, 0.0, 1.0))
		camera.fov = cur_fov + fov_kick

		_update_fp_viewmodel(delta, swim_flat_spd, want_sprint)
		_update_aim_arc()
		return

	if surface_splash_particles != null and surface_splash_particles.emitting:
		surface_splash_particles.emitting = false
	is_underwater = (water_surface_y > -900.0 and camera.global_position.y < water_surface_y - 0.04)
	was_underwater_audio = is_underwater

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var move_speed: float = WALK_SPEED
	if fast_explore_mode:
		move_speed = EXPLORE_SPEED
	elif want_sprint:
		move_speed = SPRINT_SPEED
	elif stance == Stance.CROUCH:
		move_speed = CROUCH_SPEED * (1.30 if _has_perk("shadow_1") else 1.0)
	elif stance == Stance.PRONE:
		move_speed = PRONE_SPEED
	if well_rested_timer > 0.0 and not fast_explore_mode:
		move_speed *= 1.15
	if water_depth > 0.15 and not fast_explore_mode:
		move_speed *= 0.84  # Shallow wading drag before chest-deep swim!
	if is_aiming:
		move_speed *= AIM_SPEED_MULT

	var move_dir: Vector3 = cam_basis * Vector3(input_vec.x, 0.0, input_vec.y)
	move_dir.y = 0.0

	if move_dir.length() > 0.05:
		move_dir = move_dir.normalized()
		velocity.x = move_dir.x * move_speed
		velocity.z = move_dir.z * move_speed
		if not is_first_person:
			var target_yaw: float = atan2(move_dir.x, move_dir.z)
			model_root.rotation.y = lerp_angle(model_root.rotation.y, target_yaw, 12.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 22.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 22.0 * delta)

	if jump_buffered and is_on_floor() and not action_locked and stance == Stance.STAND:
		velocity.y = JUMP_VELOCITY
		_play_anim("Jump", true, 0.06)
	jump_buffered = false

	move_and_slide()

	# Crisp landing dip feedback in FPS camera + landing thud noise
	var now_on_floor: bool = is_on_floor()
	if now_on_floor and not was_on_floor:
		land_dip = 0.14
		AudioManager.play_sfx_2d("player/jump_land", -3.0 if stance == Stance.STAND else -7.5, 0.08, 0.15)
		if stance == Stance.STAND:
			_emit_noise(global_position, 7.5, "footstep_land")
	was_on_floor = now_on_floor

	# Smooth FPS FOV zoom (Aiming / Sprinting / Hit punch)
	fov_kick = lerpf(fov_kick, 0.0, clampf(9.0 * delta, 0.0, 1.0))
	var target_fov: float = AIM_FOV if is_aiming else (SPRINT_FOV if want_sprint else BASE_FOV)
	cur_fov = lerpf(cur_fov, target_fov, clampf(11.0 * delta, 0.0, 1.0))
	camera.fov = cur_fov + fov_kick

	var flat_spd: float = Vector2(velocity.x, velocity.z).length()
	var noise_mult: float = 0.45 if _has_perk("shadow_1") else 1.0
	if now_on_floor and flat_spd > 0.65:
		footstep_noise_timer -= delta
		if footstep_noise_timer <= 0.0:
			if want_sprint:
				footstep_noise_timer = 0.34
				_emit_noise(global_position, 11.5 * noise_mult, "footstep_sprint")
				_play_footstep_sfx(-4.5)
			elif stance == Stance.STAND:
				footstep_noise_timer = 0.46
				_emit_noise(global_position, 4.5 * noise_mult, "footstep_walk")
				_play_footstep_sfx(-7.5)
			elif stance == Stance.CROUCH:
				footstep_noise_timer = 0.60
				_emit_noise(global_position, 1.2 * noise_mult, "footstep_crouch")
				_play_footstep_sfx(-12.5)
			else:
				footstep_noise_timer = 0.70
				_play_footstep_sfx(-15.5)
	else:
		footstep_noise_timer = minf(footstep_noise_timer, 0.12)

	_update_fp_viewmodel(delta, flat_spd, want_sprint)
	_update_aim_arc()

	if not action_locked:
		if not is_on_floor():
			if current_anim_name != "Jump":
				_play_anim("Jump", false, 0.12)
		elif move_dir.length() > 0.05:
			_play_anim(_run_anim() if want_sprint else _walk_anim(), false, 0.14)
		else:
			_play_anim(_idle_anim(), false, 0.16)


func _detect_footstep_surface() -> String:
	if water_depth > 0.08:
		return "water"

	# Raycast directly under feet (only runs on footstep cadence ~2-3Hz -> zero FPS impact!)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3(0.0, 0.35, 0.0), global_position - Vector3(0.0, 0.55, 0.0))
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	var floor_n: Vector3 = get_floor_normal() if is_on_floor() else Vector3.UP
	var col_names: String = ""
	if not hit.is_empty():
		floor_n = (hit.get("normal", floor_n) as Vector3).normalized()
		var col_obj: Object = hit.get("collider", null)
		if col_obj is Node:
			var cur: Node = col_obj as Node
			for _i in range(4):
				if cur == null:
					break
				col_names += " " + String(cur.name)
				cur = cur.get_parent()

	# 1. Explicit prop/collider material match (boulders, cave floor, cliffs, ice, ruins, huts)
	if "Snow" in col_names or "Ice" in col_names or "Glacier" in col_names:
		return "snow"
	if "Rock" in col_names or "Boulder" in col_names or "Stone" in col_names or "Cave" in col_names or "Cliff" in col_names or "Obsidian" in col_names or "Basalt" in col_names or "Redrock" in col_names or "Arch" in col_names or "Pillar" in col_names or "Crag" in col_names or "Slab" in col_names or "Mountain" in col_names or "Hut" in col_names or "Wood" in col_names or "Totem" in col_names or "Pyre" in col_names:
		return "stone"

	# 2. Terrain surface fallback by biome, elevation & rock-slope angle
	if (global_position.z < -225.0 and global_position.x > -175.0 and global_position.x < 75.0) or Vector2(global_position.x, -global_position.z).length() > 365.0:
		return "snow"
	if floor_n.y < 0.89 or global_position.y > 44.0 or global_position.distance_squared_to(Vector3(-278.8, 55.6, 59.3)) < 22.0 * 22.0 or (global_position.x > 105.0 and absf(global_position.z) > 55.0):
		return "stone"
	return "grass"


func _play_footstep_sfx(vol_db: float) -> void:
	var surf: String = _detect_footstep_surface()
	var step_id: String = "player/step_" + surf
	AudioManager.play_sfx_2d(step_id, vol_db, 0.11, 0.16)
