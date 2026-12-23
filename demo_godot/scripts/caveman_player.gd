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
const SWIM_SPEED := 4.3
const SWIM_SPRINT_SPEED := 6.2
const SWIM_VERT_SPEED := 3.4
const SWIM_ENTER_DEPTH := 1.15
const SWIM_EXIT_DEPTH := 0.85
const SWIM_SURFACE_OFFSET := 1.34  # Eye (1.66) rides ~0.32m above waterline!

# Throwable physics speeds & gravity multipliers
const SPEAR_SPEED := 34.0
const SPEAR_GRAV_MULT := 0.58
const KNIFE_SPEED := 31.0
const KNIFE_GRAV_MULT := 0.48
const PEBBLE_SPEED := 24.0
const PEBBLE_GRAV_MULT := 0.85

enum WeaponMode { NONE, KNIFE, SPEAR, PEBBLE }
enum Stance { STAND, CROUCH, PRONE }

var spawn_point: Vector3 = Vector3(160.0, 28.0, 122.0)
var current_anim_name: String = "Spear_Idle"
var current_weapon_label: String = "Lao đá"
var current_stance_label: String = "Đứng"
var fast_explore_mode: bool = false
var is_aiming: bool = false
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
var fp_pebble_node: Node3D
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

# Combat & Equipment state
var weapon_mode: int = WeaponMode.SPEAR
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

var projectiles: Array[Node3D] = []


func _ready() -> void:
	_setup_collision()
	_setup_camera()
	_setup_character_model()
	_setup_fp_viewmodel()
	_setup_aim_arc()
	_apply_perspective()
	_equip_weapon(WeaponMode.SPEAR)
	# Default spawn faces -Z toward central village bonfire & snow mountains
	cam_yaw = 0.0
	cam_pitch = -0.04
	model_root.rotation.y = PI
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
	floor_snap_length = 0.45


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
	camera.far = 5500.0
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
	_set_body_shadow_mode(model_root, is_first_person)
	_apply_cam_rotation()


func _set_body_shadow_mode(node: Node, shadows_only: bool) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if shadows_only:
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
					sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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
		for loop_name in ["Idle", "Walk", "Run", "Spear_Idle", "Spear_Walk", "Spear_Run", "Swim_Idle", "Swim_Forward"]:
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
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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

	# Fist-sized cobblestone pebble sits solidly inside the cupped round fist!
	fp_pebble_node = _load_weapon_into(
		fp_weapon_holder, PEBBLE_PATH, "FP_Pebble",
		Vector3(-0.006, 0.024, -0.010), Vector3(16.0, 28.0, 10.0), Vector3.ONE * 0.155
	)

	# Crisp PS1 crescent slash streak in front of camera so knife slashes read unmistakably!
	fp_slash_arc = _build_fp_slash_arc()
	fp_slash_arc.position = Vector3(0.0, -0.06, -0.62)
	fp_slash_arc.visible = false
	fp_rig.add_child(fp_slash_arc)

	_disable_shadows_recursive(fp_rig)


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
			return {"speed": KNIFE_SPEED, "grav_mult": KNIFE_GRAV_MULT}
		WeaponMode.PEBBLE:
			return {"speed": PEBBLE_SPEED, "grav_mult": PEBBLE_GRAV_MULT}
		_:
			return {"speed": SPEAR_SPEED, "grav_mult": SPEAR_GRAV_MULT}


func _find_hit_mob(col_obj: Object) -> Node3D:
	if not (col_obj is Node):
		return null
	var cur: Node = col_obj as Node
	while cur != null:
		if cur is Node3D and cur.is_in_group("demo_mobs"):
			return cur as Node3D
		cur = cur.get_parent()
	return null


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
	var show_arc: bool = is_aiming and ammo_in_hand and not is_dead and weapon_mode in [WeaponMode.KNIFE, WeaponMode.SPEAR, WeaponMode.PEBBLE]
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


func _equip_weapon(mode: int) -> void:
	weapon_mode = mode
	ammo_in_hand = true
	respawn_weapon_timer = 0.0
	is_aiming = false
	if not is_swimming:
		vm_equip_drop = 0.24
	_sync_weapon_visibility()
	match mode:
		WeaponMode.NONE:
			current_weapon_label = "Tay không"
		WeaponMode.KNIFE:
			current_weapon_label = "Dao đá (Chuột phải ngắm phi dao)"
		WeaponMode.SPEAR:
			current_weapon_label = "Lao đá (Chuột phải ngắm ném lao)"
		WeaponMode.PEBBLE:
			current_weapon_label = "Đá cuội (Chuột phải ngắm ném đá)"
	if not action_locked and not is_dead and not is_swimming:
		_play_anim(_idle_anim(), true, 0.14)


func _sync_weapon_visibility() -> void:
	var stowed: bool = is_swimming
	if tp_knife_node != null:
		tp_knife_node.visible = (not stowed and weapon_mode == WeaponMode.KNIFE and ammo_in_hand)
	if tp_spear_node != null:
		tp_spear_node.visible = (not stowed and weapon_mode == WeaponMode.SPEAR and ammo_in_hand)
	if fp_weapon_holder != null:
		fp_weapon_holder.visible = not stowed
	if fp_knife_node != null:
		fp_knife_node.visible = (not stowed and weapon_mode == WeaponMode.KNIFE and ammo_in_hand)
	if fp_spear_node != null:
		fp_spear_node.visible = (not stowed and weapon_mode == WeaponMode.SPEAR and ammo_in_hand)
	if fp_pebble_node != null:
		fp_pebble_node.visible = (not stowed and weapon_mode == WeaponMode.PEBBLE and ammo_in_hand)
	if fp_arm_mesh != null:
		fp_arm_mesh.visible = (not stowed and weapon_mode != WeaponMode.NONE and ammo_in_hand)
	if fp_left_arm_mesh != null:
		fp_left_arm_mesh.visible = (stowed or (weapon_mode == WeaponMode.SPEAR and ammo_in_hand))
	if fp_right_swim_arm != null:
		fp_right_swim_arm.visible = stowed


func _set_stance(new_stance: int) -> void:
	if stance == new_stance:
		return
	stance = new_stance
	match stance:
		Stance.STAND:
			current_stance_label = "Đứng"
		Stance.CROUCH:
			current_stance_label = "Ngồi [C]"
		Stance.PRONE:
			current_stance_label = "Nằm [Ctrl]"


func _cycle_weapon(dir: int) -> void:
	var order: Array[int] = [WeaponMode.KNIFE, WeaponMode.SPEAR, WeaponMode.PEBBLE]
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
	if event is InputEventMouseMotion:
		if mouse_locked or dragging_cam:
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
				_cycle_weapon(-1)
			else:
				tp_cam_dist = clampf(tp_cam_dist - 0.55, 2.0, 11.0)
				_apply_cam_rotation()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			if is_first_person:
				_cycle_weapon(1)
			else:
				tp_cam_dist = clampf(tp_cam_dist + 0.55, 2.0, 11.0)
				_apply_cam_rotation()
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			dragging_cam = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			# Clicking window when mouse is unlocked captures mouse first instead of firing accidentally
			if not mouse_locked and is_first_person:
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
					# Right-Click hold aims current throwable (if empty-handed, auto-pick Pebble!)
					if weapon_mode == WeaponMode.NONE:
						_equip_weapon(WeaponMode.PEBBLE)
					is_aiming = true
				else:
					is_aiming = false
			else:
				is_aiming = false
			dragging_cam = false

	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if mouse_locked:
					mouse_locked = false
					is_aiming = false
					Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
				else:
					get_tree().quit()
			KEY_M:
				mouse_locked = not mouse_locked
				is_aiming = false
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if mouse_locked else Input.MOUSE_MODE_VISIBLE)
			KEY_V:
				is_first_person = not is_first_person
				_apply_perspective()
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
			KEY_0:
				_equip_weapon(WeaponMode.NONE)
			KEY_1:
				_equip_weapon(WeaponMode.KNIFE)
			KEY_2:
				_equip_weapon(WeaponMode.SPEAR)
			KEY_3:
				_equip_weapon(WeaponMode.PEBBLE)
			KEY_J:
				if not is_dead:
					_trigger_primary_action()
			KEY_K:
				if not is_dead:
					_trigger_throw()
			KEY_H:
				if not is_dead:
					action_locked = true
					throw_pending = false
					melee_hit_pending = false
					fov_kick = -4.5
					hit_recoil = 0.08
					_play_anim("Hit_React", true, 0.06)
			KEY_X:
				if not is_dead:
					is_dead = true
					is_aiming = false
					action_locked = true
					throw_pending = false
					melee_hit_pending = false
					_apply_perspective()
					_play_anim("Death", true, 0.12)
			KEY_R:
				_respawn()
			KEY_F:
				fast_explore_mode = not fast_explore_mode


func _trigger_primary_action() -> void:
	if action_locked or is_swimming:
		return
	if weapon_mode == WeaponMode.PEBBLE:
		_trigger_throw()
		return
	if weapon_mode == WeaponMode.KNIFE:
		action_locked = true
		melee_hit_pending = true
		melee_hit_timer = 0.12
		melee_hit_range = 2.8
		knife_slash_flip = not knife_slash_flip
		vm_attack_kind = "slash"
		vm_attack_dur = 0.36
		vm_attack_timer = vm_attack_dur
		fov_kick = 3.4
		cam_punch_pitch = 0.014
		cam_punch_roll = -0.024 if not knife_slash_flip else 0.024
		_play_anim("Knife_Slash", true, 0.04)
	else:
		if weapon_mode == WeaponMode.NONE:
			_equip_weapon(WeaponMode.SPEAR)
		action_locked = true
		melee_hit_pending = true
		melee_hit_timer = 0.11
		melee_hit_range = 3.9
		vm_attack_kind = "thrust"
		vm_attack_dur = 0.35
		vm_attack_timer = vm_attack_dur
		fov_kick = 4.6
		cam_punch_pitch = 0.020
		cam_punch_roll = -0.018
		_play_anim("Spear_Thrust", true, 0.04)


func _trigger_throw() -> void:
	if action_locked or not ammo_in_hand or is_swimming:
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
	elif weapon_mode == WeaponMode.PEBBLE:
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
	var fwd: Vector3 = -camera.global_transform.basis.z.normalized()
	for node in get_tree().get_nodes_in_group("demo_mobs"):
		if not (node is Node3D):
			continue
		var mob := node as Node3D
		var to_mob: Vector3 = (mob.global_position + Vector3(0.0, 0.85, 0.0)) - camera.global_position
		var dist: float = to_mob.length()
		if dist <= range_m and dist > 0.1:
			var ang_dot: float = fwd.dot(to_mob.normalized())
			if ang_dot > 0.62:
				hitstop_timer = 0.05
				fov_kick = 4.6
				_react_mob_hit(mob, Vector3(fwd.x, 0.0, fwd.z).normalized())


func _react_mob_hit(mob: Node3D, push_dir: Vector3) -> void:
	var tw := create_tween()
	var start: Vector3 = mob.position
	var flat_push: Vector3 = Vector3(push_dir.x, 0.0, push_dir.z)
	if flat_push.length() > 0.01:
		flat_push = flat_push.normalized()
	var base_y: float = float(mob.get_meta("base_y", start.y))
	tw.tween_property(mob, "position", start + flat_push * 0.28 + Vector3(0.0, 0.18, 0.0), 0.06)
	tw.tween_property(mob, "position", Vector3(start.x + flat_push.x * 0.12, base_y, start.z + flat_push.z * 0.12), 0.14)
	var ap := _find_first(mob, "AnimationPlayer") as AnimationPlayer
	if ap != null and ap.has_animation("Attack"):
		ap.play("Attack", 0.10)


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
	var path: String = SPEAR_PATH
	var scl: Vector3 = Vector3.ONE
	var proj_name: String = "ThrownSpear"
	if kind == WeaponMode.KNIFE:
		path = KNIFE_PATH
		scl = Vector3.ONE * 1.15
		proj_name = "ThrownKnife"
	elif kind == WeaponMode.PEBBLE:
		path = PEBBLE_PATH
		scl = Vector3.ONE * 0.26
		proj_name = "ThrownPebble"

	if not ResourceLoader.exists(path):
		return
	var ps := load(path) as PackedScene
	if ps == null:
		return
	var proj := ps.instantiate() as Node3D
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
	proj.set_meta("grav_mult", g_mult)
	proj.set_meta("kind", kind)
	proj.set_meta("bounces", 0)
	proj.set_meta("spin", 0.0)
	proj.set_meta("life", 10.0)
	proj.set_meta("stuck", false)
	projectiles.append(proj)

	# Point-blank immediate impact (prevents spawning past a close animal, tree, or wall!)
	var imm: Dictionary = sol["immediate_hit"]
	if not imm.is_empty():
		_handle_projectile_impact(proj, kind, vel, imm)

	# Hide in-hand weapon briefly then draw next knife/spear/pebble cleanly
	ammo_in_hand = false
	respawn_weapon_timer = 0.58 if kind == WeaponMode.PEBBLE else 0.72
	_sync_weapon_visibility()
	action_locked = false

	if projectiles.size() > 14:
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
	for bname in ["Head", "Neck", "Spine_B", "Root"]:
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
			_react_mob_hit(hit_mob, vel)
		else:
			_notify_nearby_mob_hit(hpos, vel, kind)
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
	p.set_meta("life", 20.0)

	if hit_mob != null:
		_attach_weapon_to_mob(p, hit_mob, hpos)
		hitstop_timer = 0.04
		_react_mob_hit(hit_mob, vel)


func _update_projectiles(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var alive: Array[Node3D] = []
	for p in projectiles:
		if not is_instance_valid(p):
			continue
		var life: float = float(p.get_meta("life")) - delta
		p.set_meta("life", life)
		if life <= 0.0:
			_free_projectile(p)
			continue
		if not bool(p.get_meta("stuck")):
			var kind: int = int(p.get_meta("kind"))
			var g_mult: float = float(p.get_meta("grav_mult"))
			var vel: Vector3 = p.get_meta("vel")
			vel.y -= GRAVITY * g_mult * delta
			var cur: Vector3 = p.global_position
			var nxt: Vector3 = cur + vel * delta
			var q := PhysicsRayQueryParameters3D.create(cur, nxt)
			q.exclude = [get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				_handle_projectile_impact(p, kind, vel, hit)
			else:
				p.global_position = nxt
				p.set_meta("vel", vel)
				if kind == WeaponMode.PEBBLE:
					p.rotate_object_local(Vector3(1.0, 0.4, 0.2).normalized(), 12.0 * delta)
				elif kind == WeaponMode.KNIFE:
					var spin: float = float(p.get_meta("spin", 0.0)) + 16.0 * delta
					p.set_meta("spin", spin)
					_orient_projectile_to_dir(p, vel)
					p.rotate_object_local(Vector3.RIGHT, spin)
				else:
					_orient_projectile_to_dir(p, vel)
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


func _update_fp_viewmodel(delta: float, move_speed_flat: float, is_sprinting: bool) -> void:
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
	elif weapon_mode == WeaponMode.KNIFE and is_sprinting and not is_aiming:
		base_pos = Vector3(0.26, -0.32, -0.40)
		base_rot = Vector3(-6.0, 28.0, 26.0)

	# Aim stance (Right-Click hold):
	# All 3 throwables raise high-right beside the head/cheek while the left open hand sights the target!
	var aim_pos := base_pos
	var aim_rot := base_rot
	var aiming_throwable: bool = (is_aiming and ammo_in_hand and weapon_mode in [WeaponMode.SPEAR, WeaponMode.KNIFE, WeaponMode.PEBBLE])
	if aiming_throwable:
		if weapon_mode == WeaponMode.SPEAR:
			aim_pos = Vector3(0.35, 0.16, -0.12)
			aim_rot = Vector3(-3.0, 10.0, -14.0)
		elif weapon_mode == WeaponMode.KNIFE:
			# Far Cry 4 / Primal Throwing Shard cocked high-right, canted inward ready to whip!
			aim_pos = Vector3(0.31, 0.08, -0.36)
			aim_rot = Vector3(24.0, 26.0, 26.0)
		elif weapon_mode == WeaponMode.PEBBLE:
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

	var target_pos: Vector3 = aim_pos + bob_vec + atk_pos
	var target_rot: Vector3 = aim_rot + atk_rot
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
	is_aiming = false
	action_locked = false
	throw_pending = false
	melee_hit_pending = false
	hitstop_timer = 0.0
	ammo_in_hand = true
	respawn_weapon_timer = 0.0
	stance = Stance.STAND
	current_stance_label = "Đứng"
	is_swimming = false
	is_underwater = false
	swim_bob_y = 0.0
	swim_roll = 0.0
	swim_blend = 0.0
	if surface_splash_particles != null:
		surface_splash_particles.emitting = false
	_sync_weapon_visibility()
	_apply_perspective()
	velocity = Vector3.ZERO
	global_position = spawn_point
	_play_anim(_idle_anim(), true, 0.08)


func _physics_process(delta: float) -> void:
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
			ammo_in_hand = true
			vm_equip_drop = 0.22
			_sync_weapon_visibility()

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

	if not is_dead and water_surface_y > -900.0:
		if not is_swimming and water_depth >= SWIM_ENTER_DEPTH:
			is_swimming = true
		elif is_swimming and (water_depth <= SWIM_EXIT_DEPTH or (is_on_floor() and water_depth <= 1.02)):
			is_swimming = false
	else:
		is_swimming = false

	if is_swimming != prev_swimming:
		if is_swimming:
			is_aiming = false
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

	var want_sprint: bool = (Input.is_key_pressed(KEY_SHIFT) or fast_explore_mode) and input_vec.length() > 0.05 and not is_aiming
	if want_sprint and stance != Stance.STAND:
		_set_stance(Stance.STAND)

	var cam_basis := Basis(Vector3.UP, cam_yaw)
	if is_swimming:
		# Far Cry Primal swimming: buoyant surface ride, pitch downward + W to dive, Space ascends, Ctrl/C dives!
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
			var diving_by_look: bool = (input_vec.y < -0.15 and cam_pitch < -0.22) or (global_position.y < target_surf_y - 0.12 and input_vec.y < -0.15 and cam_pitch < 0.08)
			if diving_by_look or (global_position.y < target_surf_y - 0.18 and input_vec.y < -0.15):
				horiz_dir = Vector3(steer_3d.x, 0.0, steer_3d.z)
				vert_vel = steer_3d.y * swim_spd
			else:
				horiz_dir = flat_move.normalized()
			if not is_first_person and horiz_dir.length() > 0.05:
				var swim_yaw: float = atan2(horiz_dir.x, horiz_dir.z)
				model_root.rotation.y = lerp_angle(model_root.rotation.y, swim_yaw, 9.0 * delta)
		if ascend_key:
			vert_vel = SWIM_VERT_SPEED
		elif dive_key:
			vert_vel = -SWIM_VERT_SPEED
		elif absf(vert_vel) < 0.05:
			# Gentle surface buoyancy keeps head/shoulders neatly floating right at waterline
			var diff_y: float = target_surf_y - global_position.y
			if diff_y > -0.12:
				vert_vel = clampf(diff_y * 4.8, -1.8, 3.2)
			else:
				# Underwater slight positive buoyancy (rises gently unless holding Ctrl/C or pitching down)
				vert_vel = 0.25 if global_position.y < target_surf_y - 0.20 else clampf(diff_y * 4.0, -1.5, 2.0)

		if global_position.y > target_surf_y + 0.05 and vert_vel > 0.0 and not (ascend_key and water_depth < 1.25):
			vert_vel = (target_surf_y - global_position.y) * 6.0

		if horiz_dir.length() > 0.02:
			velocity.x = lerpf(velocity.x, horiz_dir.x * swim_spd, clampf(6.5 * delta, 0.0, 1.0))
			velocity.z = lerpf(velocity.z, horiz_dir.z * swim_spd, clampf(6.5 * delta, 0.0, 1.0))
		else:
			velocity.x = move_toward(velocity.x, 0.0, 8.5 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 8.5 * delta)
		velocity.y = lerpf(velocity.y, vert_vel, clampf(8.0 * delta, 0.0, 1.0))

		move_and_slide()
		was_on_floor = false
		jump_buffered = false

		is_underwater = (water_surface_y > -900.0 and camera.global_position.y < water_surface_y - 0.04)
		var swim_flat_spd: float = Vector2(velocity.x, velocity.z).length()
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

	if not is_on_floor():
		velocity.y -= GRAVITY * delta

	var move_speed: float = WALK_SPEED
	if fast_explore_mode:
		move_speed = EXPLORE_SPEED
	elif want_sprint:
		move_speed = SPRINT_SPEED
	elif stance == Stance.CROUCH:
		move_speed = CROUCH_SPEED
	elif stance == Stance.PRONE:
		move_speed = PRONE_SPEED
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

	# Crisp landing dip feedback in FPS camera
	var now_on_floor: bool = is_on_floor()
	if now_on_floor and not was_on_floor:
		land_dip = 0.14
	was_on_floor = now_on_floor

	# Smooth FPS FOV zoom (Aiming / Sprinting / Hit punch)
	fov_kick = lerpf(fov_kick, 0.0, clampf(9.0 * delta, 0.0, 1.0))
	var target_fov: float = AIM_FOV if is_aiming else (SPRINT_FOV if want_sprint else BASE_FOV)
	cur_fov = lerpf(cur_fov, target_fov, clampf(11.0 * delta, 0.0, 1.0))
	camera.fov = cur_fov + fov_kick

	var flat_spd: float = Vector2(velocity.x, velocity.z).length()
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
