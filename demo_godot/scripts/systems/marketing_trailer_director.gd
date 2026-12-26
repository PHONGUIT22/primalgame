extends Node

# ==============================================================================
# PRIMAL SLACKER — OFFICIAL 46s MARKETING TRAILER DIRECTOR (STEAM / YOUTUBE)
#   Part 1 ( 0.0-18.0s) : Hyper-compressed 2.35:1 Story Hook
#     -  0.0- 3.0s : Straight into lazy cross-legged nap surrounded by meat/bones
#     -  3.0- 6.2s : Tribe vs Sabertooth Tiger clash + 1.2s comedic nap snap-cut
#     -  6.2-11.4s : Furious tribesman scolds (speak) -> Wake & Stab (SILENCE!)
#     - 11.4-14.8s : Warlord Kravn (deep speak_chief) + 2 escort guards decree exile
#     - 14.8-18.0s : Torch-lit Mountain Cave escort -> Hero draws Stone Knife
#   Part 2 (18.0-42.4s) : Full-Screen REAL 1st-Person Gameplay Montage (Drums!)
#     - 18.0-22.4s : Stealth F TAKEDOWN on Cave Guard outside Mountain Cave
#     - 22.4-27.2s : Spear-hunting Elder Mammoth (headshot!) + Sabertooth vs Rhino
#     - 27.2-32.8s : Night Fire Torch stealth -> Outpost Raid & Bonfire Capture
#     - 32.8-39.2s : Ice Cave Final Boss KRAVN (1200 HP Bar, Club -> Infinite Spears)
#     - 39.2-42.4s : Comedy Gag — cocky Knife taunt vs charging Elder Mammoth -> YEET!
#   Part 3 (42.4-46.0s) : Scenic Kargor Valley -> PRIMAL SLACKER / EXILED FOR NAPPING
# ==============================================================================

const TRAILER_DURATION := 46.0
const STORY_ANIMS_PATH := "res://assets/characters/trailer_story_anims.glb"
const PLAYER_GLB := "res://assets/characters/player_caveman_animated.glb"
const WARRIOR_GLB := "res://assets/characters/enemy_warrior_animated.glb"
const TANKER_GLB := "res://assets/characters/enemy_tanker_animated.glb"
const SABER_GLB := "res://assets/mobs/mob_sabertooth.glb"
const ELDER_MAMMOTH_GLB := "res://assets/mobs/mob_elder_mammoth.glb"
const RHINO_GLB := "res://assets/mobs/mob_rhino.glb"
const GOAT_GLB := "res://assets/mobs/mob_mountain_goat.glb"
const MAT_GLB := "res://assets/props/prop_sleeping_mat.glb"
const KNIFE_GLB := "res://assets/weapons/weapon_stone_knife.glb"
const SPEAR_GLB := "res://assets/weapons/weapon_stone_spear.glb"
const CLUB_GLB := "res://assets/weapons/weapon_heavy_club.glb"
const GOAT_HIDE_GLB := "res://assets/props/loot_goat_hide.glb"


class BossBarProxy extends Node3D:
	var boss_mode: int = 0
	var boss_enraged: bool = false
	func get_threat_level() -> int:
		return 2


var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null
var hud_canvas: CanvasLayer = null
var game_menu: CanvasLayer = null

var playing: bool = false
var elapsed: float = 0.0
var cues_fired: Dictionary = {}

# Saved pre-trailer state
var saved_time_of_day: float = 8.5
var saved_time_paused: bool = false
var saved_camera: Camera3D = null
var hidden_gameplay_nodes: Array = []

# Stage, cameras & overlay
var stage_root: Node3D = null
var cinema_cam: Camera3D = null
var overlay_layer: CanvasLayer = null
var bar_top: ColorRect = null
var bar_bottom: ColorRect = null
var fade_rect: ColorRect = null
var title_box: VBoxContainer = null
var title_main: Label = null
var title_sub: Label = null

# Cached animations
var story_anim_cache: Dictionary = {}
var warrior_spear_anims: Dictionary = {}

# World landmarks
var fire_pos: Vector3 = Vector3.ZERO
var mat_pos: Vector3 = Vector3.ZERO
var mat_yaw: float = 0.0
var battle_pos: Vector3 = Vector3.ZERO
var cave_origin: Vector3 = Vector3.ZERO
var cave_fwd: Vector3 = Vector3(0.9778, 0.0, -0.2095)
var cave_right: Vector3 = Vector3(0.2095, 0.0, 0.9778)
var cave_yaw: float = 0.0
var hunt_origin: Vector3 = Vector3.ZERO
var night_camp_pos: Vector3 = Vector3(25.98, 17.77, 225.07)
var ice_boss_origin: Vector3 = Vector3(-114.5, 48.5, -398.5)
var ice_player_origin: Vector3 = Vector3(-103.5, 46.8, -388.0)

# Part 1 Story Actors
var hero_actor: Dictionary = {}
var victim_actor: Dictionary = {}
var boss_actor: Dictionary = {}
var saber_actor: Dictionary = {}
var battle_warriors: Array = []
var escort_guards: Array = []
var cave_guards: Array = []
var hero_hand_knife: Node3D = null
var mat_ground_knife: Node3D = null

# Part 2 Gameplay Montage Actors & Thrown Spears
var gp_cave_guard: Dictionary = {}
var gp_mammoth: Dictionary = {}
var gp_rhino: Dictionary = {}
var gp_saber: Dictionary = {}
var gp_goats: Array = []
var gp_night_raiders: Array = []
var gp_night_bonfire_flare: OmniLight3D = null
var gp_ice_boss: Dictionary = {}
var gp_boss_proxy: BossBarProxy = null
var gp_boss_club_node: Node3D = null
var gp_boss_spear_node: Node3D = null
var gp_gag_mammoth: Dictionary = {}

var flying_spears: Array[Dictionary] = []  # {node, start, end, t0, t1, arc, stuck_parent, stuck_local}

# Cinematography state
var shake_mag: float = 0.0
var shake_decay: float = 4.5
var slowmo_timer: float = 0.0
var cam_base_pos: Vector3 = Vector3.ZERO
var cam_base_look: Vector3 = Vector3.ZERO
var cur_music_target: String = "explore"
var cur_glacier_wind: bool = false
var cur_near_fire: bool = true
var cur_fire_pos: Vector3 = Vector3.ZERO
var cur_fp_active: bool = false
var cur_fp_weapon: int = -1
var cur_hurt_alpha: float = 0.0


func setup(demo_main: Node3D, player_node: CharacterBody3D, flow_node: Node, hud: CanvasLayer, menu: CanvasLayer) -> void:
	main = demo_main
	player = player_node
	game_flow = flow_node
	hud_canvas = hud
	game_menu = menu
	name = "MarketingTrailerDirector"
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_overlay()


func is_playing() -> bool:
	return playing


func _style_label(lbl: Label, sz: int, col: Color, outline: int = 6) -> void:
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.98))
	lbl.add_theme_constant_override("outline_size", outline)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
	lbl.add_theme_constant_override("shadow_offset_x", 3)
	lbl.add_theme_constant_override("shadow_offset_y", 3)


func _build_overlay() -> void:
	overlay_layer = CanvasLayer.new()
	overlay_layer.name = "MarketingOverlay"
	overlay_layer.layer = 34
	overlay_layer.visible = false
	add_child(overlay_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_layer.add_child(root)

	bar_top = ColorRect.new()
	bar_top.color = Color(0.0, 0.0, 0.0, 1.0)
	bar_top.anchor_left = 0.0
	bar_top.anchor_right = 1.0
	bar_top.anchor_top = 0.0
	bar_top.anchor_bottom = 0.11
	bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_top)

	bar_bottom = ColorRect.new()
	bar_bottom.color = Color(0.0, 0.0, 0.0, 1.0)
	bar_bottom.anchor_left = 0.0
	bar_bottom.anchor_right = 1.0
	bar_bottom.anchor_top = 0.89
	bar_bottom.anchor_bottom = 1.0
	bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_bottom)

	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)

	title_box = VBoxContainer.new()
	title_box.set_anchors_preset(Control.PRESET_CENTER)
	title_box.position = Vector2(-460.0, -82.0)
	title_box.custom_minimum_size = Vector2(920.0, 164.0)
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 12)
	title_box.modulate.a = 0.0
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(title_box)

	title_main = Label.new()
	title_main.text = "PRIMAL SLACKER"
	title_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(title_main, 74, Color(1.0, 0.88, 0.48), 10)
	title_box.add_child(title_main)

	title_sub = Label.new()
	title_sub.text = "EXILED FOR NAPPING"
	title_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(title_sub, 22, Color(0.94, 0.89, 0.78), 5)
	title_box.add_child(title_sub)


func start_marketing_trailer() -> void:
	if playing or main == null:
		return
	playing = true
	elapsed = 0.0
	cues_fired.clear()
	shake_mag = 0.0
	slowmo_timer = 0.0
	cur_music_target = "explore"
	cur_glacier_wind = false
	cur_fp_active = false
	cur_fp_weapon = -1
	cur_hurt_alpha = 0.0

	get_tree().paused = false
	if game_menu != null and bool(game_menu.call("is_menu_open")):
		game_menu.set("is_open", false)
		game_menu.set("in_options", false)
		var rc: Variant = game_menu.get("root_ctrl")
		if rc is Control:
			(rc as Control).visible = false
	if hud_canvas != null:
		hud_canvas.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)

	saved_time_of_day = float(main.get("time_of_day"))
	saved_time_paused = bool(main.get("time_paused"))
	main.set("time_of_day", 8.6)
	main.set("time_paused", true)

	_suspend_gameplay_actors()
	_load_cached_anims()
	_build_stage()

	if overlay_layer != null:
		overlay_layer.visible = true
	if bar_top != null:
		bar_top.visible = true
	if bar_bottom != null:
		bar_bottom.visible = true
	if title_box != null:
		title_box.modulate.a = 0.0
	if fade_rect != null:
		fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)

	# Give player plenty of weapons for real 1st-person montage clips
	if player != null:
		var inv: Dictionary = player.get("inv") as Dictionary
		inv["knife"] = 6
		inv["spear"] = 8
		inv["torch"] = 4
		player.set("is_first_person", true)
		player.set("is_dead", false)
		player.set("is_swimming", false)
		player.set("is_skinning", false)
		player.set("is_takedown", false)
		player.call("_apply_perspective")
		var pcam: Variant = player.get("camera")
		if pcam is Camera3D:
			(pcam as Camera3D).physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	AudioManager.set_music_state("explore")
	_apply_timeline(0.0, 0.016)
	print("MARKETING TRAILER STARTED: duration=", TRAILER_DURATION)


func stop_marketing_trailer() -> void:
	if not playing:
		return
	playing = false
	if stage_root != null and is_instance_valid(stage_root):
		stage_root.queue_free()
		stage_root = null
	print("MARKETING TRAILER ENDED")
	get_tree().quit(0)


# ==============================================================================
# SUSPEND LIVE AI (DEDUPLICATED)
# ==============================================================================

func _suspend_gameplay_actors() -> void:
	hidden_gameplay_nodes.clear()
	saved_camera = get_viewport().get_camera_3d()
	if player != null:
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
	if main != null:
		var wd: Variant = main.get("wildlife_director")
		if wd is Node:
			(wd as Node).process_mode = Node.PROCESS_MODE_DISABLED
		var pd: Variant = main.get("population_director")
		if pd is Node:
			(pd as Node).process_mode = Node.PROCESS_MODE_DISABLED
	if game_flow != null:
		game_flow.process_mode = Node.PROCESS_MODE_DISABLED

	var seen: Dictionary = {}
	for grp in ["demo_enemies", "demo_mobs"]:
		for n in get_tree().get_nodes_in_group(grp):
			if n is Node3D and is_instance_valid(n):
				var nid: int = n.get_instance_id()
				if seen.has(nid):
					continue
				seen[nid] = true
				var n3 := n as Node3D
				n3.visible = false
				n3.process_mode = Node.PROCESS_MODE_DISABLED


# ==============================================================================
# HELPERS & ANIMATION RETARGETING
# ==============================================================================

func _find_first_type(root_node: Node, type_str: String) -> Node:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n.is_class(type_str):
			return n
		for ch in n.get_children():
			stack.append(ch)
	return null


func _load_cached_anims() -> void:
	story_anim_cache.clear()
	warrior_spear_anims.clear()
	if ResourceLoader.exists(STORY_ANIMS_PATH):
		var ps := load(STORY_ANIMS_PATH) as PackedScene
		if ps != null:
			var inst := ps.instantiate()
			var ap := _find_first_type(inst, "AnimationPlayer") as AnimationPlayer
			if ap != null:
				for aname in ap.get_animation_list():
					story_anim_cache[String(aname)] = ap.get_animation(aname).duplicate()
			inst.free()
	if ResourceLoader.exists(WARRIOR_GLB):
		var wps := load(WARRIOR_GLB) as PackedScene
		if wps != null:
			var winst := wps.instantiate()
			var wap := _find_first_type(winst, "AnimationPlayer") as AnimationPlayer
			if wap != null:
				for aname in ["Spear_Idle", "Spear_Run", "Spear_Throw", "Spear_Thrust"]:
					if wap.has_animation(aname):
						warrior_spear_anims[aname] = wap.get_animation(aname).duplicate()
			winst.free()


func _inject_anims(actor_root: Node3D, target_ap: AnimationPlayer, anim_dict: Dictionary, loop_list: Array) -> void:
	if target_ap == null or anim_dict.is_empty():
		return
	var skel := _find_first_type(actor_root, "Skeleton3D") as Skeleton3D
	if skel == null:
		return
	var ap_root: Node = target_ap.get_node_or_null(target_ap.root_node)
	if ap_root == null:
		ap_root = target_ap.get_parent()
	var skel_rel: String = String(ap_root.get_path_to(skel))
	var uses_colon: bool = (skel.find_bone("mixamorig:Hips") != -1)

	var lib: AnimationLibrary
	if target_ap.has_animation_library(""):
		lib = target_ap.get_animation_library("").duplicate() as AnimationLibrary
		target_ap.remove_animation_library("")
		target_ap.add_animation_library("", lib)
	else:
		lib = AnimationLibrary.new()
		target_ap.add_animation_library("", lib)

	for aname in anim_dict.keys():
		var dup := (anim_dict[aname] as Animation).duplicate() as Animation
		for ti in range(dup.get_track_count()):
			var raw: String = String(dup.track_get_path(ti))
			var ci: int = raw.find(":")
			if ci == -1:
				continue
			var bone_sub: String = raw.substr(ci + 1)
			if uses_colon:
				bone_sub = bone_sub.replace("mixamorig_", "mixamorig:")
			else:
				bone_sub = bone_sub.replace("mixamorig:", "mixamorig_")
			dup.track_set_path(ti, NodePath(skel_rel + ":" + bone_sub))
		dup.loop_mode = Animation.LOOP_LINEAR if (aname in loop_list) else Animation.LOOP_NONE
		if lib.has_animation(aname):
			lib.remove_animation(aname)
		lib.add_animation(aname, dup)


func _ground_y(x: float, z: float, fallback: float = 27.0) -> float:
	if main != null and main.has_method("_ground_height_at"):
		return float(main.call("_ground_height_at", x, z, fallback))
	return fallback


func _clear_pt(xz: Vector2, ref_y: float, pad: float = 1.6) -> Vector3:
	if main != null and main.has_method("_find_clear_ground_point"):
		return main.call("_find_clear_ground_point", xz, ref_y, pad) as Vector3
	return Vector3(xz.x, _ground_y(xz.x, xz.y, ref_y), xz.y)


func _apply_ps1_mats(n: Node) -> void:
	if main != null and main.has_method("_apply_ps1_materials_recursive"):
		main.call("_apply_ps1_materials_recursive", n)


func _apply_boss_warlord_tint(root_node: Node) -> void:
	var tint := Color(0.74, 0.52, 0.48)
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
					if "Armor" in String(mi.name) or "Gear" in String(mi.name):
						sm.emission_enabled = true
						sm.emission = Color(0.38, 0.08, 0.03)
						sm.emission_energy_multiplier = 0.35
					mi.set_surface_override_material(si, sm)


func _spawn_humanoid(aname: String, glb_path: String, pos: Vector3, yaw: float,
		scale_f: float = 1.0, weapon_glb: String = "", is_boss_tint: bool = false,
		back_spear: bool = false, inject_boss_spears: bool = false) -> Dictionary:
	var holder := Node3D.new()
	holder.name = aname
	holder.position = pos
	holder.rotation.y = yaw
	holder.scale = Vector3.ONE * scale_f
	stage_root.add_child(holder)

	var ps := load(glb_path) as PackedScene
	var inst := ps.instantiate() as Node3D
	holder.add_child(inst)
	_apply_ps1_mats(inst)
	if is_boss_tint:
		_apply_boss_warlord_tint(inst)

	var skel := _find_first_type(inst, "Skeleton3D") as Skeleton3D
	var weapon_node: Node3D = null
	var alt_spear: Node3D = null
	if skel != null and weapon_glb != "" and ResourceLoader.exists(weapon_glb):
		var bname := "mixamorig:RightHand"
		if skel.find_bone(bname) == -1:
			bname = "mixamorig_RightHand"
		if skel.find_bone(bname) != -1:
			var ba := BoneAttachment3D.new()
			ba.bone_name = bname
			ba.override_pose = false
			skel.add_child(ba)
			var wps := load(weapon_glb) as PackedScene
			if wps != null:
				weapon_node = wps.instantiate() as Node3D
				weapon_node.position = Vector3(0.0, 0.05, 0.0)
				if is_boss_tint:
					weapon_node.scale = Vector3.ONE * 1.18
				ba.add_child(weapon_node)
				_apply_ps1_mats(weapon_node)
			if inject_boss_spears and ResourceLoader.exists(SPEAR_GLB):
				var sps_h := load(SPEAR_GLB) as PackedScene
				if sps_h != null:
					alt_spear = sps_h.instantiate() as Node3D
					alt_spear.position = Vector3(0.0, 0.06, 0.0)
					alt_spear.scale = Vector3.ONE * 1.18
					alt_spear.visible = false
					ba.add_child(alt_spear)
					_apply_ps1_mats(alt_spear)

	if skel != null and back_spear and ResourceLoader.exists(SPEAR_GLB):
		var b_back := "mixamorig:Spine2"
		if skel.find_bone(b_back) == -1:
			b_back = "mixamorig_Spine2"
		if skel.find_bone(b_back) != -1:
			var ba_b := BoneAttachment3D.new()
			ba_b.bone_name = b_back
			ba_b.override_pose = false
			skel.add_child(ba_b)
			var sps := load(SPEAR_GLB) as PackedScene
			if sps != null:
				var bs := sps.instantiate() as Node3D
				bs.position = Vector3(-0.04, 0.04, -0.26)
				bs.rotation_degrees = Vector3(10.0, 0.0, -34.0)
				bs.scale = Vector3.ONE * 1.10
				ba_b.add_child(bs)
				_apply_ps1_mats(bs)

	var ap := _find_first_type(inst, "AnimationPlayer") as AnimationPlayer
	if ap != null:
		_inject_anims(inst, ap, story_anim_cache, ["Sleep_CrossLegged", "Scold_Yell", "Trailer_Run", "Trailer_Spear_Walk"])
		if inject_boss_spears:
			_inject_anims(inst, ap, warrior_spear_anims, ["Spear_Idle", "Spear_Run"])
		for ln in ["Idle", "Walk", "Run", "Spear_Idle", "Spear_Walk", "Spear_Run", "Club_Idle", "Club_Walk", "Club_Run"]:
			if ap.has_animation(ln):
				ap.get_animation(ln).loop_mode = Animation.LOOP_LINEAR
		for on in ["Attack", "Knife_Slash", "Spear_Thrust", "Spear_Throw", "Club_Smash", "Club_Swing", "Hit_React", "Death"]:
			if ap.has_animation(on):
				ap.get_animation(on).loop_mode = Animation.LOOP_NONE

	return {"root": holder, "ap": ap, "weapon": weapon_node, "alt_spear": alt_spear, "cur_anim": ""}


func _spawn_mob(mname: String, glb_path: String, pos: Vector3, yaw: float, scale_f: float) -> Dictionary:
	var holder := Node3D.new()
	holder.name = mname
	holder.position = pos
	holder.rotation.y = yaw
	holder.scale = Vector3.ONE * scale_f
	stage_root.add_child(holder)
	var ap: AnimationPlayer = null
	if ResourceLoader.exists(glb_path):
		var ps := load(glb_path) as PackedScene
		if ps != null:
			var inst := ps.instantiate() as Node3D
			holder.add_child(inst)
			_apply_ps1_mats(inst)
			ap = _find_first_type(inst, "AnimationPlayer") as AnimationPlayer
			if ap != null:
				for ln in ["Idle", "Walk", "Run", "Graze", "Charge"]:
					if ap.has_animation(ln):
						ap.get_animation(ln).loop_mode = Animation.LOOP_LINEAR
				for on in ["Attack", "Pounce_Neck", "Mount_Bite", "Death"]:
					if ap.has_animation(on):
						ap.get_animation(on).loop_mode = Animation.LOOP_NONE
	return {"root": holder, "ap": ap, "cur_anim": ""}


func _play_anim(actor: Dictionary, anim_name: String, blend: float = 0.12, speed: float = 1.0, force_restart: bool = false) -> void:
	if actor.is_empty():
		return
	var ap: AnimationPlayer = actor.get("ap", null)
	if ap == null:
		return
	var resolved := anim_name
	if not ap.has_animation(resolved):
		if resolved == "Charge" and ap.has_animation("Run"):
			resolved = "Run"
		elif resolved == "Graze" and ap.has_animation("Idle"):
			resolved = "Idle"
		else:
			return
	if not force_restart and String(actor.get("cur_anim", "")) == resolved and ap.is_playing():
		ap.speed_scale = speed
		return
	actor["cur_anim"] = resolved
	ap.speed_scale = speed
	ap.play(resolved, blend)


func _attach_guard_torch(holder: Node3D) -> void:
	var skel := _find_first_type(holder, "Skeleton3D") as Skeleton3D
	if skel == null:
		return
	var bname := "mixamorig:LeftHand"
	if skel.find_bone(bname) == -1:
		bname = "mixamorig_LeftHand"
	if skel.find_bone(bname) == -1:
		return
	var ba := BoneAttachment3D.new()
	ba.bone_name = bname
	ba.override_pose = false
	skel.add_child(ba)

	var torch_root := Node3D.new()
	torch_root.position = Vector3(0.0, 0.06, 0.02)
	torch_root.rotation_degrees = Vector3(12.0, 0.0, -8.0)
	ba.add_child(torch_root)

	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.036
	cyl.bottom_radius = 0.024
	cyl.height = 0.72
	cyl.radial_segments = 7
	shaft.mesh = cyl
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.28, 0.17, 0.09)
	smat.roughness = 0.96
	smat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	shaft.material_override = smat
	shaft.position = Vector3(0.0, 0.24, 0.0)
	torch_root.add_child(shaft)

	var flame := MeshInstance3D.new()
	if main != null and main.has_method("_build_flame_cluster_mesh") and main.has_method("_make_animated_fire_shader_mat"):
		flame.mesh = main.call("_build_flame_cluster_mesh", 0.30, 0.44) as Mesh
		flame.material_override = main.call("_make_animated_fire_shader_mat", 1.3, 2.8, 2.15) as Material
		flame.position = Vector3(0.0, 0.56, 0.0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torch_root.add_child(flame)

	var tl := OmniLight3D.new()
	tl.position = Vector3(0.0, 0.78, 0.0)
	tl.light_color = Color(1.0, 0.58, 0.20)
	tl.light_energy = 4.6
	tl.omni_range = 15.0
	tl.shadow_enabled = false
	torch_root.add_child(tl)


func _spawn_meat_feast_props(center: Vector3, yaw: float) -> void:
	var meat_mat := StandardMaterial3D.new()
	meat_mat.albedo_color = Color(0.42, 0.17, 0.11)
	meat_mat.roughness = 0.94
	meat_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	var bone_mat := StandardMaterial3D.new()
	bone_mat.albedo_color = Color(0.84, 0.78, 0.66)
	bone_mat.roughness = 0.92
	bone_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	for i in range(3):
		var off: Vector2 = [Vector2(0.88, -0.35), Vector2(-0.92, 0.25), Vector2(0.75, 0.68)][i]
		var wp: Vector3 = center + right * off.x + fwd * off.y
		wp.y = _ground_y(wp.x, wp.z, center.y) + 0.09
		var haunch := Node3D.new()
		haunch.position = wp
		haunch.rotation = Vector3(0.0, yaw + float(i) * 1.15, 0.0)
		stage_root.add_child(haunch)
		var meat_m := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.11
		cap.height = 0.34
		cap.radial_segments = 7
		meat_m.mesh = cap
		meat_m.material_override = meat_mat
		meat_m.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		haunch.add_child(meat_m)
		var bone_m := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.032
		cyl.bottom_radius = 0.038
		cyl.height = 0.56
		cyl.radial_segments = 6
		bone_m.mesh = cyl
		bone_m.material_override = bone_mat
		bone_m.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		haunch.add_child(bone_m)
	if ResourceLoader.exists(GOAT_HIDE_GLB):
		var hps := load(GOAT_HIDE_GLB) as PackedScene
		if hps != null:
			var hide := hps.instantiate() as Node3D
			var hp: Vector3 = center - right * 1.05 - fwd * 0.22
			hp.y = _ground_y(hp.x, hp.z, center.y) + 0.04
			hide.position = hp
			hide.rotation.y = yaw + 0.4
			hide.scale = Vector3.ONE * 1.15
			stage_root.add_child(hide)
			_apply_ps1_mats(hide)


func _spawn_vfx_burst(pos: Vector3, col: Color, amount: int = 28, speed_hi: float = 5.0, sz: float = 0.05) -> void:
	if stage_root == null:
		return
	var cp := CPUParticles3D.new()
	cp.position = pos
	cp.one_shot = true
	cp.explosiveness = 0.92
	cp.amount = amount
	cp.lifetime = 0.65
	cp.direction = Vector3(0.0, 1.0, 0.0)
	cp.spread = 78.0
	cp.initial_velocity_min = speed_hi * 0.35
	cp.initial_velocity_max = speed_hi
	cp.gravity = Vector3(0.0, -11.0, 0.0)
	cp.scale_amount_min = 0.5
	cp.scale_amount_max = 1.25
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * sz
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.95
	mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	mesh.material = mat
	cp.mesh = mesh
	stage_root.add_child(cp)
	cp.emitting = true


func _launch_spear(start_pos: Vector3, end_pos: Vector3, t0: float, t1: float, arc_h: float = 1.1, stick_node: Node3D = null) -> void:
	if not ResourceLoader.exists(SPEAR_GLB) or stage_root == null:
		return
	var sps := load(SPEAR_GLB) as PackedScene
	if sps == null:
		return
	var holder := Node3D.new()
	holder.position = start_pos
	stage_root.add_child(holder)
	var sp := sps.instantiate() as Node3D
	# Spear model points along +Y -> rotate -90 deg around X so tip points along -Z (look_at forward!)
	sp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	sp.scale = Vector3.ONE * 1.18
	holder.add_child(sp)
	_apply_ps1_mats(sp)
	flying_spears.append({
		"node": holder,
		"start": start_pos,
		"end": end_pos,
		"t0": t0,
		"t1": t1,
		"arc": arc_h,
		"stuck": false,
		"stick_node": stick_node,
	})


func _update_flying_spears(t: float) -> void:
	for rec in flying_spears:
		var node: Node3D = rec["node"]
		if not is_instance_valid(node):
			continue
		var t0: float = float(rec["t0"])
		var t1: float = float(rec["t1"])
		if t < t0:
			node.visible = false
			continue
		node.visible = true
		if t <= t1:
			var u: float = clampf((t - t0) / maxf(t1 - t0, 0.01), 0.0, 1.0)
			var p: Vector3 = (rec["start"] as Vector3).lerp(rec["end"] as Vector3, u)
			p.y += sin(u * PI) * float(rec["arc"])
			var u2: float = clampf(u + 0.04, 0.0, 1.0)
			var p2: Vector3 = (rec["start"] as Vector3).lerp(rec["end"] as Vector3, u2)
			p2.y += sin(u2 * PI) * float(rec["arc"])
			node.global_position = p
			if p2.distance_squared_to(p) > 0.0001:
				node.look_at(p2, Vector3.UP)
		elif not bool(rec["stuck"]):
			rec["stuck"] = true
			node.global_position = rec["end"]
			var sn: Variant = rec.get("stick_node", null)
			if sn is Node3D and is_instance_valid(sn):
				var gx: Transform3D = node.global_transform
				node.get_parent().remove_child(node)
				(sn as Node3D).add_child(node)
				node.global_transform = gx


# ==============================================================================
# BUILD ALL STAGES (PART 1 STORY + PART 2 REAL GAMEPLAY MONTAGE)
# ==============================================================================

func _build_stage() -> void:
	stage_root = Node3D.new()
	stage_root.name = "MarketingStage"
	main.add_child(stage_root)
	flying_spears.clear()

	cinema_cam = Camera3D.new()
	cinema_cam.name = "MarketingCinemaCam"
	cinema_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cinema_cam.fov = 50.0
	cinema_cam.near = 0.12
	cinema_cam.far = 2600.0
	stage_root.add_child(cinema_cam)
	cinema_cam.current = true

	# --- World Coordinates ---
	fire_pos = Vector3(110.0, _ground_y(110.0, 70.0, 27.0), 70.0)
	mat_pos = _clear_pt(Vector2(114.6, 76.4), fire_pos.y, 1.8)
	mat_yaw = atan2(-0.34, 0.94)
	battle_pos = _clear_pt(Vector2(110.0, 102.0), fire_pos.y, 3.6)

	var spawn_x: float = -278.8
	var spawn_z: float = 59.3
	var spawn_y: float = float(main.get("spawn_cave_y")) if main.get("spawn_cave_y") != null else _ground_y(spawn_x, spawn_z, 55.6)
	var sfwd2 := Vector2(0.9778, -0.2095).normalized()
	cave_fwd = Vector3(sfwd2.x, 0.0, sfwd2.y)
	cave_right = Vector3(-sfwd2.y, 0.0, sfwd2.x)
	cave_origin = Vector3(spawn_x, spawn_y, spawn_z)
	cave_yaw = atan2(cave_fwd.x, cave_fwd.z)

	hunt_origin = _clear_pt(Vector2(66.0, 146.0), 22.0, 4.0)
	night_camp_pos = Vector3(25.98, _ground_y(25.98, 225.07, 17.77), 225.07)
	# Exact interior Ice Cave Citadel cavern floor coordinates (boots flush ON TOP of snow floor, ~8.5m face-to-face!)
	ice_boss_origin = Vector3(-115.2, 49.55, -399.2)
	ice_player_origin = Vector3(-108.6, 49.25, -393.0)

	# --- PART 1 STAGE (Village + Battle + Mountain Cave) ---
	var v_light := OmniLight3D.new()
	v_light.position = mat_pos + Vector3(0.0, 2.2, 0.0) + Vector3(sin(mat_yaw), 0.0, cos(mat_yaw)) * 2.0
	v_light.light_color = Color(1.0, 0.72, 0.42)
	v_light.light_energy = 1.65
	v_light.omni_range = 12.0
	stage_root.add_child(v_light)

	var cave_rim := OmniLight3D.new()
	cave_rim.position = cave_origin + cave_fwd * 0.6 - cave_right * 0.4 + Vector3(0.0, 2.05, 0.0)
	cave_rim.light_color = Color(1.0, 0.68, 0.34)
	cave_rim.light_energy = 3.8
	cave_rim.omni_range = 14.0
	stage_root.add_child(cave_rim)

	if ResourceLoader.exists(MAT_GLB):
		var mps := load(MAT_GLB) as PackedScene
		if mps != null:
			var mi := mps.instantiate() as Node3D
			mi.position = mat_pos + Vector3(0.0, 0.02, 0.0)
			mi.rotation.y = mat_yaw
			mi.scale = Vector3.ONE * 1.24
			stage_root.add_child(mi)
			_apply_ps1_mats(mi)
	_spawn_meat_feast_props(mat_pos, mat_yaw)

	var mat_right := Vector3(cos(mat_yaw), 0.0, -sin(mat_yaw))
	var mat_fwd := Vector3(sin(mat_yaw), 0.0, cos(mat_yaw))
	if ResourceLoader.exists(KNIFE_GLB):
		var kps := load(KNIFE_GLB) as PackedScene
		if kps != null:
			mat_ground_knife = kps.instantiate() as Node3D
			var kp: Vector3 = mat_pos - mat_right * 0.56 + mat_fwd * 0.12
			kp.y = _ground_y(kp.x, kp.z, mat_pos.y) + 0.09
			mat_ground_knife.position = kp
			mat_ground_knife.rotation = Vector3(0.0, mat_yaw + 0.85, deg_to_rad(86.0))
			mat_ground_knife.scale = Vector3.ONE * 1.22
			stage_root.add_child(mat_ground_knife)
			_apply_ps1_mats(mat_ground_knife)

	hero_actor = _spawn_humanoid("M_Hero", PLAYER_GLB, mat_pos + Vector3(0.0, 0.125, 0.0), mat_yaw, 1.0, KNIFE_GLB)
	hero_hand_knife = hero_actor.get("weapon", null) as Node3D
	if hero_hand_knife != null:
		hero_hand_knife.visible = false
	_play_anim(hero_actor, "Sleep_CrossLegged", 0.0, 0.95, true)

	saber_actor = _spawn_mob("M_BattleSaber", SABER_GLB, battle_pos, atan2(mat_pos.x - battle_pos.x, mat_pos.z - battle_pos.z), 1.45)
	_play_anim(saber_actor, "Idle", 0.0, 1.0, true)
	battle_warriors.clear()
	for i in range(3):
		var ang: float = [-0.55, 0.55, 1.95][i]
		var dist: float = [3.65, 3.85, 4.10][i]
		var wx: float = battle_pos.x + cos(ang) * dist
		var wz: float = battle_pos.z + sin(ang) * dist
		var wp := Vector3(wx, _ground_y(wx, wz, battle_pos.y) + 0.04, wz)
		var wa := _spawn_humanoid("M_BW_%d" % i, WARRIOR_GLB, wp, atan2(battle_pos.x - wx, battle_pos.z - wz), 1.0, SPEAR_GLB)
		_play_anim(wa, "Spear_Idle", 0.0, 1.0, true)
		battle_warriors.append(wa)

	var v_start := _clear_pt(Vector2(mat_pos.x + mat_fwd.x * 8.4, mat_pos.z + mat_fwd.z * 8.4), mat_pos.y, 1.2)
	victim_actor = _spawn_humanoid("M_Victim", WARRIOR_GLB, v_start, atan2(mat_pos.x - v_start.x, mat_pos.z - v_start.z), 1.0, "")
	(victim_actor["root"] as Node3D).visible = false

	var b_start := _clear_pt(Vector2(mat_pos.x + mat_fwd.x * 9.6 - mat_right.x * 1.1, mat_pos.z + mat_fwd.z * 9.6 - mat_right.z * 1.1), mat_pos.y, 1.4)
	boss_actor = _spawn_humanoid("M_StoryBoss", TANKER_GLB, b_start, atan2(mat_pos.x - b_start.x, mat_pos.z - b_start.z), 1.44, CLUB_GLB, true, true)
	(boss_actor["root"] as Node3D).visible = false

	escort_guards.clear()
	for si in [-1.0, 1.0]:
		var ga := _spawn_humanoid("M_Escort_%d" % int(si + 2), WARRIOR_GLB, b_start, 0.0, 1.0, SPEAR_GLB)
		(ga["root"] as Node3D).visible = false
		escort_guards.append(ga)

	cave_guards.clear()
	var cg_specs := [
		[cave_origin + cave_fwd * 8.2 + cave_right * 0.95, cave_origin + cave_fwd * 2.1 + cave_right * 0.85, cave_origin + cave_fwd * 7.8 + cave_right * 1.10],
		[cave_origin + cave_fwd * 9.3 - cave_right * 0.95, cave_origin + cave_fwd * 3.1 - cave_right * 0.95, cave_origin + cave_fwd * 14.5 - cave_right * 2.10],
	]
	for i in range(2):
		var p0: Vector3 = cg_specs[i][0]
		p0.y = _ground_y(p0.x, p0.z, cave_origin.y) + 0.04
		var p1: Vector3 = cg_specs[i][1]
		p1.y = _ground_y(p1.x, p1.z, cave_origin.y) + 0.04
		var p2: Vector3 = cg_specs[i][2]
		p2.y = _ground_y(p2.x, p2.z, cave_origin.y) + 0.04
		var cg := _spawn_humanoid("M_CaveGuard_%d" % i, WARRIOR_GLB, p0, cave_yaw + PI, 1.0, SPEAR_GLB)
		(cg["root"] as Node3D).visible = false
		cg["trail_pos"] = p0
		cg["mouth_pos"] = p1
		cg["watch_pos"] = p2
		if i == 0:
			_attach_guard_torch(cg["root"] as Node3D)
		cave_guards.append(cg)

	# --- PART 2 STAGE: CLIP 1 (Stealth Takedown Guard on flat cave overlook — zero hill obstruction!) ---
	var td_gpos: Vector3 = cave_origin + cave_fwd * 6.5 + cave_right * 0.55
	td_gpos.y = _ground_y(td_gpos.x, td_gpos.z, cave_origin.y) + 0.04
	gp_cave_guard = _spawn_humanoid("GP_CaveGuard", WARRIOR_GLB, td_gpos, cave_yaw + 0.10, 1.0, SPEAR_GLB)
	(gp_cave_guard["root"] as Node3D).visible = false

	# --- PART 2 STAGE: CLIP 2 (Elder Mammoth + Rhino + Sabertooth + Goats on Sunny Meadow) ---
	var mam_p := Vector3(hunt_origin.x + 12.0, _ground_y(hunt_origin.x + 12.0, hunt_origin.z - 8.0, hunt_origin.y), hunt_origin.z - 8.0)
	gp_mammoth = _spawn_mob("GP_ElderMammoth", ELDER_MAMMOTH_GLB, mam_p, atan2(-12.0, 8.0), 1.50)
	(gp_mammoth["root"] as Node3D).visible = false

	var rhi_p := Vector3(hunt_origin.x + 21.0, _ground_y(hunt_origin.x + 21.0, hunt_origin.z + 4.0, hunt_origin.y), hunt_origin.z + 4.0)
	gp_rhino = _spawn_mob("GP_Rhino", RHINO_GLB, rhi_p, atan2(-4.0, -5.0), 1.15)
	(gp_rhino["root"] as Node3D).visible = false

	var sab_p := Vector3(rhi_p.x - 3.6, _ground_y(rhi_p.x - 3.6, rhi_p.z - 2.4, hunt_origin.y), rhi_p.z - 2.4)
	gp_saber = _spawn_mob("GP_SaberPounce", SABER_GLB, sab_p, atan2(rhi_p.x - sab_p.x, rhi_p.z - sab_p.z), 1.45)
	(gp_saber["root"] as Node3D).visible = false

	gp_goats.clear()
	for gi in range(3):
		var gx: float = rhi_p.x + [-5.5, 4.5, 2.0][gi]
		var gz: float = rhi_p.z + [5.0, 4.2, -5.5][gi]
		var gpos := Vector3(gx, _ground_y(gx, gz, hunt_origin.y), gz)
		var g := _spawn_mob("GP_Goat_%d" % gi, GOAT_GLB, gpos, float(gi) * 1.4, 1.0)
		(g["root"] as Node3D).visible = false
		gp_goats.append(g)

	# --- PART 2 STAGE: CLIP 3 (Night Torch Outpost Raid at South Plains Outpost) ---
	gp_night_raiders.clear()
	var nr_offs := [Vector2(-3.6, -2.8), Vector2(3.4, -1.8), Vector2(0.8, 3.6)]
	for i in range(3):
		var nx: float = night_camp_pos.x + nr_offs[i].x
		var nz: float = night_camp_pos.z + nr_offs[i].y
		var np := Vector3(nx, _ground_y(nx, nz, night_camp_pos.y) + 0.04, nz)
		var nr := _spawn_humanoid("GP_NightRaider_%d" % i, WARRIOR_GLB, np, atan2(night_camp_pos.x - nx, night_camp_pos.z - nz) + 1.4, 1.0, SPEAR_GLB)
		if i == 1:
			_attach_guard_torch(nr["root"] as Node3D)
		(nr["root"] as Node3D).visible = false
		gp_night_raiders.append(nr)

	gp_night_bonfire_flare = OmniLight3D.new()
	gp_night_bonfire_flare.position = night_camp_pos + Vector3(0.0, 2.5, 0.0)
	gp_night_bonfire_flare.light_color = Color(1.0, 0.56, 0.16)
	gp_night_bonfire_flare.light_energy = 2.8
	gp_night_bonfire_flare.omni_range = 24.0
	stage_root.add_child(gp_night_bonfire_flare)

	# --- PART 2 STAGE: CLIP 4 (Ice Cave Final Boss Kravn 1200 HP!) ---
	var ib_yaw: float = atan2(ice_player_origin.x - ice_boss_origin.x, ice_player_origin.z - ice_boss_origin.z)
	gp_ice_boss = _spawn_humanoid("GP_IceBossKravn", TANKER_GLB, ice_boss_origin, ib_yaw, 1.44, CLUB_GLB, true, true, true)
	gp_boss_club_node = gp_ice_boss.get("weapon", null) as Node3D
	gp_boss_spear_node = gp_ice_boss.get("alt_spear", null) as Node3D
	(gp_ice_boss["root"] as Node3D).visible = false

	gp_boss_proxy = BossBarProxy.new()
	gp_boss_proxy.position = ice_boss_origin
	gp_boss_proxy.set_meta("boss_title", "KRAVN — ICE CAVE WARLORD")
	gp_boss_proxy.set_meta("max_hp", 1200.0)
	gp_boss_proxy.set_meta("hp", 1200.0)
	gp_boss_proxy.set_meta("is_dead", false)
	stage_root.add_child(gp_boss_proxy)

	# Dramatic cool blue-ice + warm brazier rim lights right inside Ice Cave Boss Chamber
	var ice_rim := OmniLight3D.new()
	ice_rim.position = ice_boss_origin.lerp(ice_player_origin, 0.45) + Vector3(0.0, 3.6, 0.0)
	ice_rim.light_color = Color(0.76, 0.88, 1.0)
	ice_rim.light_energy = 3.8
	ice_rim.omni_range = 28.0
	stage_root.add_child(ice_rim)

	var ice_fire := OmniLight3D.new()
	ice_fire.position = ice_boss_origin + Vector3(2.8, 2.2, 2.2)
	ice_fire.light_color = Color(1.0, 0.54, 0.22)
	ice_fire.light_energy = 4.2
	ice_fire.omni_range = 18.0
	stage_root.add_child(ice_fire)

	# --- PART 2 STAGE: CLIP 5 (Comedy Ending — Charging Elder Mammoth vs Cocky Knife!) ---
	var gag_p := Vector3(hunt_origin.x - 14.0, _ground_y(hunt_origin.x - 14.0, hunt_origin.z + 16.0, hunt_origin.y), hunt_origin.z + 16.0)
	gp_gag_mammoth = _spawn_mob("GP_GagMammoth", ELDER_MAMMOTH_GLB, gag_p, 0.0, 1.55)
	(gp_gag_mammoth["root"] as Node3D).visible = false


# ==============================================================================
# FIRST-PERSON GAMEPLAY CAMERA & HUD HELPER
# ==============================================================================

func _set_fp_mode(enable: bool, weapon_mode_id: int = 1, show_boss_bar: bool = false) -> void:
	if player == null:
		return
	var pcam: Camera3D = player.get("camera") as Camera3D
	if enable:
		if not cur_fp_active:
			cur_fp_active = true
			player.visible = true
			player.set("is_first_person", true)
			player.call("_apply_perspective")
			if pcam != null:
				pcam.current = true
			if bar_top != null:
				bar_top.visible = false
			if bar_bottom != null:
				bar_bottom.visible = false
			if hud_canvas != null:
				hud_canvas.visible = true
		if weapon_mode_id != cur_fp_weapon:
			cur_fp_weapon = weapon_mode_id
			player.call("_equip_weapon", weapon_mode_id)
			player.set("vm_equip_drop", 0.0)
	else:
		if cur_fp_active or (cinema_cam != null and not cinema_cam.current):
			cur_fp_active = false
			player.visible = false
			if cinema_cam != null:
				cinema_cam.current = true
			if bar_top != null:
				bar_top.visible = true
			if bar_bottom != null:
				bar_bottom.visible = true
			if hud_canvas != null:
				hud_canvas.visible = false
	var boss_bar: Control = main.get("fc_boss_bar") as Control
	if boss_bar != null:
		if show_boss_bar:
			if boss_bar.get("boss_node") != gp_boss_proxy:
				boss_bar.call("bind_boss", gp_boss_proxy, player)
		else:
			boss_bar.visible = false
			boss_bar.set("fade_alpha", 0.0)


func _drive_fp_player(pos: Vector3, look_target: Vector3, delta: float, move_spd: float,
		is_sprint: bool = false, aiming: bool = false, roll_deg: float = 0.0, fov_val: float = 72.0) -> void:
	if player == null:
		return
	player.global_position = pos
	var eye_pos := pos + Vector3(0.0, 1.56, 0.0)
	var d := look_target - eye_pos
	var flat := Vector2(d.x, d.z)
	var yaw: float = atan2(-d.x, -d.z)
	var pitch: float = clampf(atan2(d.y, maxf(flat.length(), 0.05)), -1.35, 1.35)
	player.set("cam_yaw", yaw)
	player.set("cam_pitch", pitch)
	player.set("is_aiming", aiming)
	player.call("_apply_cam_rotation")
	var pcam: Camera3D = player.get("camera") as Camera3D
	if pcam != null:
		pcam.fov = fov_val
		var sh := Vector3.ZERO
		if shake_mag > 0.002:
			sh = Vector3(sin(elapsed * 62.0) * shake_mag, cos(elapsed * 74.0) * shake_mag * 0.8, 0.0)
		pcam.position = sh
		pcam.rotation_degrees.z = roll_deg
	player.call("_update_fp_viewmodel", delta, move_spd, is_sprint)
	player.call("_update_torch_fx", delta)


func _trigger_fp_attack(kind: String, dur: float = 0.28) -> void:
	if player == null:
		return
	player.set("vm_attack_kind", kind)
	player.set("vm_attack_dur", dur)
	player.set("vm_attack_timer", dur)


# ==============================================================================
# MASTER 46-SECOND TIMELINE
# ==============================================================================

func _once(cue_id: String) -> bool:
	if cues_fired.has(cue_id):
		return false
	cues_fired[cue_id] = true
	return true


func _smooth(t: float, a: float, b: float) -> float:
	var u: float = clampf((t - a) / maxf(b - a, 0.0001), 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


func _process(delta: float) -> void:
	if not playing:
		return
	elapsed += delta
	if elapsed >= TRAILER_DURATION:
		stop_marketing_trailer()
		return

	if slowmo_timer > 0.0:
		slowmo_timer = maxf(0.0, slowmo_timer - delta)
		if slowmo_timer <= 0.0:
			var hap: AnimationPlayer = hero_actor.get("ap", null)
			if hap != null:
				hap.speed_scale = 1.0

	if shake_mag > 0.002:
		shake_mag = maxf(0.0, shake_mag - shake_decay * delta)

	_apply_timeline(elapsed, delta)
	_update_flying_spears(elapsed)

	# Update HurtFlash & Toast on HUD when active
	var hfp: Panel = main.get("hurt_flash_panel") as Panel
	if hfp != null:
		if cur_hurt_alpha > 0.01:
			cur_hurt_alpha = maxf(0.0, cur_hurt_alpha - delta * 1.45)
			hfp.visible = true
			hfp.modulate.a = cur_hurt_alpha
		else:
			hfp.visible = false
	var toast_lbl: Label = main.get("toast_label") as Label
	if toast_lbl != null and toast_lbl.visible:
		var tt: float = float(main.get("toast_timer")) - delta
		main.set("toast_timer", maxf(0.0, tt))
		toast_lbl.modulate.a = clampf(tt / 0.45, 0.0, 1.0)
		if tt <= 0.0:
			toast_lbl.visible = false

	# Update cinema camera when in 3rd-person story / title mode
	if not cur_fp_active and cinema_cam != null:
		var sh := Vector3.ZERO
		if shake_mag > 0.002:
			sh = Vector3(sin(elapsed * 58.0) * shake_mag, cos(elapsed * 71.0) * shake_mag * 0.85, 0.0)
		cinema_cam.global_position = cam_base_pos + sh
		if cam_base_look.distance_squared_to(cinema_cam.global_position) > 0.01:
			cinema_cam.look_at(cam_base_look, Vector3.UP)

	var active_cam_pos: Vector3 = (player.global_position if (cur_fp_active and player != null) else cam_base_pos)
	if main != null and main.has_method("_update_biome_atmosphere"):
		main.call("_update_biome_atmosphere", active_cam_pos, delta)
	var night_f: float = float(main.get("cur_night_factor")) if main != null else 0.0
	AudioManager.set_music_state(cur_music_target)
	AudioManager.update_environment_audio(
		delta,
		night_f,
		cur_glacier_wind,
		false,
		cur_fp_active and cur_fp_weapon == 4,
		0.0,
		cur_fire_pos,
		cur_near_fire
	)


func _apply_timeline(t: float, delta: float) -> void:
	var mat_fwd := Vector3(sin(mat_yaw), 0.0, cos(mat_yaw))
	var mat_right := Vector3(cos(mat_yaw), 0.0, -sin(mat_yaw))
	var hero_root: Node3D = hero_actor["root"]
	var victim_root: Node3D = victim_actor["root"]
	var boss_root: Node3D = boss_actor["root"]
	var td_lbl: Label = main.get("takedown_label") as Label
	if td_lbl != null:
		td_lbl.visible = false
	if game_flow != null:
		var obj_panel: Variant = game_flow.get("objective_panel")
		if obj_panel is Control:
			(obj_panel as Control).visible = (t >= 18.0 and t < 22.4)

	var fade_a: float = 0.0
	if t < 0.45:
		fade_a = 1.0 - _smooth(t, 0.0, 0.45)

	# ==========================================================================
	# PART 1 (0.0 - 18.0s): HYPER-COMPRESSED STORY HOOK
	# ==========================================================================

	# 1A (0.0 - 3.0s): Straight into lazy cross-legged nap surrounded by meat!
	if t < 3.0:
		_set_fp_mode(false)
		cur_music_target = "explore"
		cur_glacier_wind = false
		cur_near_fire = true
		cur_fire_pos = fire_pos
		_play_anim(hero_actor, "Sleep_CrossLegged", 0.0, 1.05)
		hero_root.position = mat_pos + Vector3(0.0, 0.125, 0.0)
		hero_root.rotation.y = mat_yaw

		var u: float = _smooth(t, 0.0, 3.0)
		var ang: float = lerpf(0.68, -0.45, u)
		var dist: float = lerpf(2.95, 2.35, u)
		var off_dir := (mat_right * cos(ang) + mat_fwd * sin(ang)).normalized()
		cam_base_pos = mat_pos + off_dir * dist + Vector3(0.0, lerpf(1.42, 1.06, u), 0.0)
		cam_base_look = mat_pos + Vector3(0.0, 0.32, 0.0)
		cinema_cam.fov = lerpf(46.0, 41.0, u)

	# 1B (3.0 - 6.2s): Sabertooth Tiger battle + 1.2s comedic cut back to napping!
	elif t < 6.2:
		_set_fp_mode(false)
		cur_music_target = "combat"
		cur_glacier_wind = false
		cur_near_fire = false
		if _once("m_act2_roar"):
			AudioManager.play_sfx_2d("wildlife/saber_roar", 1.2, 0.04, 0.0)
			AudioManager.play_sfx_2d("combat/swing_spear", -1.0, 0.06, 0.0)
			_play_anim(saber_actor, "Pounce_Neck", 0.06, 1.15, true)
			_play_anim(battle_warriors[0], "Spear_Thrust", 0.06, 1.15, true)
			_play_anim(battle_warriors[1], "Spear_Throw", 0.06, 1.10, true)
			_play_anim(battle_warriors[2], "Hit_React", 0.06, 1.0, true)
			_spawn_vfx_burst(battle_pos + Vector3(0.0, 1.1, 0.0), Color(0.54, 0.03, 0.03), 26, 4.8, 0.05)
			shake_mag = 0.16

		if t < 5.0:
			var u: float = _smooth(t, 3.0, 5.0)
			var cam_ang: float = lerpf(0.85, 2.10, u)
			var r: float = lerpf(7.8, 6.2, u)
			var cx: float = battle_pos.x + cos(cam_ang) * r
			var cz: float = battle_pos.z + sin(cam_ang) * r
			cam_base_pos = Vector3(cx, _ground_y(cx, cz, battle_pos.y) + 1.90, cz)
			cam_base_look = battle_pos + Vector3(0.0, 1.08, 0.0)
			cinema_cam.fov = 47.0
		else:
			# 1.2s Comedic snap back to protagonist STILL peacefully napping cross-legged!
			_play_anim(hero_actor, "Sleep_CrossLegged", 0.0, 1.0)
			cam_base_pos = mat_pos - mat_right * 2.15 + mat_fwd * 0.55 + Vector3(0.0, 0.90, 0.0)
			cam_base_look = mat_pos + Vector3(0.0, 0.28, 0.0)
			cinema_cam.fov = 39.0

	# 1C (6.2 - 11.4s): Furious Tribesman Scolds -> Wake -> Stab -> ABRUPT SILENCE!
	elif t < 11.4:
		_set_fp_mode(false)
		cur_glacier_wind = false
		cur_near_fire = true
		cur_fire_pos = fire_pos
		victim_root.visible = true
		var v_start := _clear_pt(Vector2(mat_pos.x + mat_fwd.x * 7.8, mat_pos.z + mat_fwd.z * 7.8), mat_pos.y, 1.2)
		var v_stop := mat_pos + mat_fwd * 1.95
		v_stop.y = _ground_y(v_stop.x, v_stop.z, mat_pos.y) + 0.04
		var v_face_hero: float = atan2(mat_pos.x - v_stop.x, mat_pos.z - v_stop.z)
		var hero_face_v: float = atan2(v_stop.x - mat_pos.x, v_stop.z - mat_pos.z)

		if t < 7.2:
			cur_music_target = "combat"
			var u: float = _smooth(t, 6.2, 7.2)
			var vp := v_start.lerp(v_stop, u)
			vp.y = _ground_y(vp.x, vp.z, mat_pos.y) + 0.04
			victim_root.position = vp
			victim_root.rotation.y = v_face_hero
			_play_anim(victim_actor, "Trailer_Run", 0.06, 1.45)
			cam_base_pos = mat_pos - mat_fwd * 1.65 - mat_right * 1.95 + Vector3(0.0, 1.15, 0.0)
			cam_base_look = vp + Vector3(0.0, 1.15, 0.0)
			cinema_cam.fov = 46.0
		elif t < 8.9:
			cur_music_target = "combat"
			victim_root.position = v_stop
			victim_root.rotation.y = v_face_hero
			_play_anim(victim_actor, "Scold_Yell", 0.08, 1.25)
			if _once("m_scold"):
				AudioManager.play_sfx_2d("enemies/speak", 5.5, 0.03, 0.0)
			var u: float = _smooth(t, 7.2, 8.9)
			cam_base_pos = mat_pos + mat_right * lerpf(2.55, 2.00, u) + mat_fwd * 0.72 + Vector3(0.0, 1.18, 0.0)
			cam_base_look = mat_pos.lerp(v_stop, 0.45) + Vector3(0.0, 0.92, 0.0)
			cinema_cam.fov = lerpf(44.0, 38.0, u)
		elif t < 9.8:
			cur_music_target = "combat"
			victim_root.position = v_stop
			victim_root.rotation.y = v_face_hero
			hero_root.position = mat_pos + Vector3(0.0, 0.125, 0.0)
			hero_root.rotation.y = hero_face_v
			if _once("m_wake"):
				_play_anim(hero_actor, "Wake_Furious", 0.06, 1.35, true)
				AudioManager.play_sfx_2d("combat/swing_knife", -1.0, 0.05, 0.0)
			if t > 9.35 and _once("m_grab"):
				if hero_hand_knife != null: hero_hand_knife.visible = true
				if mat_ground_knife != null: mat_ground_knife.visible = false
			cam_base_pos = mat_pos + mat_right * 1.90 + mat_fwd * 1.10 + Vector3(0.0, 1.24, 0.0)
			cam_base_look = mat_pos + Vector3(0.0, 1.10, 0.0)
			cinema_cam.fov = 38.0
		else:
			var step_in: float = _smooth(t, 9.8, 10.15)
			var stab_end := mat_pos + mat_fwd * 1.48
			var h_pos := mat_pos.lerp(stab_end, step_in)
			var dist_m: float = Vector2(h_pos.x - mat_pos.x, h_pos.z - mat_pos.z).length()
			h_pos.y = _ground_y(h_pos.x, h_pos.z, mat_pos.y) + lerpf(0.14, 0.04, _smooth(dist_m, 1.25, 1.45))
			hero_root.position = h_pos
			hero_root.rotation.y = hero_face_v
			if _once("m_stab"):
				_play_anim(hero_actor, "Knife_Murder_Stab", 0.04, 1.15, true)
				AudioManager.play_sfx_2d("combat/swing_knife", 0.5, 0.04, 0.0)
			if t >= 10.12 and _once("m_stab_hit"):
				cur_music_target = "silent"
				slowmo_timer = 0.30
				var hap: AnimationPlayer = hero_actor.get("ap", null)
				if hap != null: hap.speed_scale = 0.25
				AudioManager.play_sfx_2d("combat/takedown_stab", 2.5, 0.02, 0.0)
				AudioManager.play_sfx_2d("combat/hit_headshot", 1.5, 0.03, 0.0)
				_spawn_vfx_burst(v_stop + Vector3(0.0, 1.14, 0.0), Color(0.52, 0.025, 0.025), 42, 4.8, 0.045)
				_play_anim(victim_actor, "Death", 0.05, 1.15, true)
				shake_mag = 0.24
			var vp_dead := v_stop + (v_stop - mat_pos).normalized() * (0.45 * _smooth(t, 10.2, 11.0))
			vp_dead.y = _ground_y(vp_dead.x, vp_dead.z, mat_pos.y) + 0.04
			victim_root.position = vp_dead
			cam_base_pos = mat_pos + mat_right * 2.55 + mat_fwd * 1.15 + Vector3(0.0, 1.32, 0.0)
			cam_base_look = h_pos.lerp(vp_dead, 0.52) + Vector3(0.0, 0.88, 0.0)
			cinema_cam.fov = 40.0

	# 1D (11.4 - 14.8s): Warlord Kravn (deep speak_chief) + 2 Guards Command Exile!
	elif t < 14.8:
		_set_fp_mode(false)
		cur_glacier_wind = false
		cur_near_fire = true
		cur_fire_pos = fire_pos
		boss_root.visible = true
		victim_root.visible = true
		var b_start := _clear_pt(Vector2(mat_pos.x + mat_fwd.x * 8.4 - mat_right.x * 1.0, mat_pos.z + mat_fwd.z * 8.4 - mat_right.z * 1.0), mat_pos.y, 1.4)
		var b_stop := mat_pos + mat_fwd * 4.25 - mat_right * 0.45
		b_stop.y = _ground_y(b_stop.x, b_stop.z, mat_pos.y) + 0.04
		var b_yaw: float = atan2(mat_pos.x - b_stop.x, mat_pos.z - b_stop.z)
		var h_stand := mat_pos + mat_fwd * 1.52 - mat_right * 0.12
		h_stand.y = _ground_y(h_stand.x, h_stand.z, mat_pos.y) + 0.04
		hero_root.position = h_stand
		hero_root.rotation.y = atan2(b_stop.x - h_stand.x, b_stop.z - h_stand.z)
		_play_anim(hero_actor, "Idle", 0.15, 0.9)

		if t < 12.6:
			cur_music_target = "silent"
			var u: float = _smooth(t, 11.4, 12.6)
			var bp := b_start.lerp(b_stop, u)
			bp.y = _ground_y(bp.x, bp.z, mat_pos.y) + 0.04
			boss_root.position = bp
			boss_root.rotation.y = b_yaw
			_play_anim(boss_actor, "Club_Walk", 0.10, 1.15)
			for i in range(escort_guards.size()):
				var ga: Dictionary = escort_guards[i]
				var gr: Node3D = ga["root"]
				gr.visible = true
				var si: float = -1.0 if i == 0 else 1.0
				var gp := (b_start + mat_fwd * 2.8 + mat_right * (si * 2.3)).lerp(b_stop + mat_fwd * 1.5 + mat_right * (si * 2.0), u)
				gp.y = _ground_y(gp.x, gp.z, mat_pos.y) + 0.04
				gr.position = gp
				gr.rotation.y = atan2(h_stand.x - gp.x, h_stand.z - gp.z)
				_play_anim(ga, "Trailer_Spear_Walk", 0.10, 1.20)
			cam_base_pos = h_stand - mat_right * 2.20 - mat_fwd * 1.35 + Vector3(0.0, 1.18, 0.0)
			cam_base_look = bp + Vector3(0.0, 1.80, 0.0)
			cinema_cam.fov = 45.0
		else:
			cur_music_target = "boss"
			boss_root.position = b_stop
			boss_root.rotation.y = b_yaw
			if _once("m_chief_cmd"):
				_play_anim(boss_actor, "Chief_Command_Exile", 0.10, 1.25, true)
				AudioManager.play_sfx_2d("enemies/speak_chief", 4.5, 0.02, 0.0)
			var gu: float = _smooth(t, 13.0, 14.6)
			for i in range(escort_guards.size()):
				var ga: Dictionary = escort_guards[i]
				var gr: Node3D = ga["root"]
				gr.visible = true
				var si: float = -1.0 if i == 0 else 1.0
				var gp := (b_stop + mat_fwd * 1.5 + mat_right * (si * 2.0)).lerp(h_stand + mat_right * (si * 0.95) + mat_fwd * 0.35, gu)
				gp.y = _ground_y(gp.x, gp.z, mat_pos.y) + 0.04
				gr.position = gp
				gr.rotation.y = atan2(h_stand.x - gp.x, h_stand.z - gp.z)
				_play_anim(ga, "Trailer_Spear_Walk" if gu < 0.95 else "Spear_Idle", 0.10, 1.5)
			var u: float = _smooth(t, 12.6, 14.8)
			cam_base_pos = b_stop - mat_fwd * lerpf(4.35, 5.10, u) - mat_right * lerpf(1.95, 2.45, u) + Vector3(0.0, lerpf(1.38, 1.80, u), 0.0)
			cam_base_look = b_stop.lerp(h_stand, u * 0.4) + Vector3(0.0, 1.80, 0.0)
			cinema_cam.fov = lerpf(46.0, 50.0, u)

	# 1E (14.8 - 18.0s): Torch-lit Escort into Mountain Cave -> Hero Draws Stone Knife!
	elif t < 18.0:
		_set_fp_mode(false)
		cur_music_target = "boss"
		cur_glacier_wind = true
		cur_near_fire = false
		if _once("m_cave_start"):
			main.set("time_of_day", 16.85)
			victim_root.visible = false
			boss_root.visible = false
			for ga in escort_guards:
				(ga["root"] as Node3D).visible = false
			if hero_hand_knife != null:
				hero_hand_knife.visible = false

		var h_trail := cave_origin + cave_fwd * 6.0
		var h_in := cave_origin - cave_fwd * 0.45
		if t < 16.6:
			var wu: float = _smooth(t, 14.8, 16.5)
			var hp := h_trail.lerp(h_in, wu)
			hp.y = _ground_y(hp.x, hp.z, cave_origin.y) + 0.04
			hero_root.position = hp
			hero_root.rotation.y = cave_yaw + PI
			_play_anim(hero_actor, "Walk", 0.10, 1.15)
			for i in range(cave_guards.size()):
				var cg: Dictionary = cave_guards[i]
				var cgr: Node3D = cg["root"]
				cgr.visible = true
				var cgp := (cg["trail_pos"] as Vector3).lerp(cg["mouth_pos"] as Vector3, wu)
				cgp.y = _ground_y(cgp.x, cgp.z, cave_origin.y) + 0.04
				cgr.position = cgp
				cgr.rotation.y = cave_yaw + PI
				_play_anim(cg, "Trailer_Spear_Walk", 0.10, 1.15)
			var cam_p := cave_origin + cave_fwd * lerpf(10.8, 6.2, wu) - cave_right * 1.45
			cam_p.y = _ground_y(cam_p.x, cam_p.z, cave_origin.y) + 2.10
			cam_base_pos = cam_p
			cam_base_look = hp.lerp(cave_origin, 0.35) + Vector3(0.0, 1.10, 0.0)
			cinema_cam.fov = 48.0
		else:
			var u: float = _smooth(t, 16.6, 18.0)
			h_in.y = _ground_y(h_in.x, h_in.z, cave_origin.y) + 0.04
			hero_root.position = h_in
			hero_root.rotation.y = lerp_angle(cave_yaw + PI, cave_yaw, _smooth(t, 16.6, 17.2))
			_play_anim(hero_actor, "Idle", 0.10, 0.95)
			if t >= 17.0 and _once("m_cave_knife"):
				if hero_hand_knife != null: hero_hand_knife.visible = true
				AudioManager.play_sfx_2d("combat/swing_knife", -1.0, 0.04, 0.0)
			for i in range(cave_guards.size()):
				var cg: Dictionary = cave_guards[i]
				var cgr: Node3D = cg["root"]
				cgr.visible = true
				var cgp := (cg["mouth_pos"] as Vector3).lerp(cg["watch_pos"] as Vector3, u * 0.65)
				cgp.y = _ground_y(cgp.x, cgp.z, cave_origin.y) + 0.04
				cgr.position = cgp
				cgr.rotation.y = cave_yaw
				_play_anim(cg, "Trailer_Spear_Walk", 0.10, 1.10)
			# Punchy push-in right toward hero's back -> SMASH CUT into 1st-Person Gameplay!
			cam_base_pos = h_in - cave_fwd * lerpf(2.0, 0.75, u) + cave_right * lerpf(0.95, 0.35, u) + Vector3(0.0, 1.42, 0.0)
			cam_base_look = cave_origin + cave_fwd * 10.0 + Vector3(0.0, 1.15, 0.0)
			cinema_cam.fov = lerpf(46.0, 58.0, u)

	# ==========================================================================
	# PART 2 (18.0 - 42.4s): REAL 1ST-PERSON GAMEPLAY MONTAGE (WAR DRUMS!)
	# ==========================================================================

	# CLIP 1 (18.0 - 22.4s): STEALTH F TAKEDOWN ON CAVE GUARD OUTSIDE MOUNTAIN CAVE!
	elif t < 22.4:
		cur_music_target = "combat"
		cur_glacier_wind = false
		cur_near_fire = false
		if _once("gp1_init"):
			main.set("time_of_day", 9.0)
			hero_root.visible = false
			for cg in cave_guards:
				(cg["root"] as Node3D).visible = false
			(gp_cave_guard["root"] as Node3D).visible = true
			_play_anim(gp_cave_guard, "Spear_Idle", 0.0, 1.0, true)
			var fch: Control = main.get("fc_health_bar") as Control
			if fch != null:
				fch.call("set_health", 100.0, 100.0)
				fch.call("set_armor", 0.0, 0.0, 0)
			AudioManager.play_sfx_2d("ui/ui_campfire_light", -2.0, 0.05, 0.0)

		_set_fp_mode(true, 1, false)  # Real Stone Knife FP Viewmodel!
		var g_root: Node3D = gp_cave_guard["root"]
		var p_start: Vector3 = g_root.position - cave_fwd * 3.8 + cave_right * 0.25
		var p_behind: Vector3 = g_root.position - cave_fwd * 1.40
		if t < 19.95:
			# Silently stalking right up behind Cave Guard #1 on level ridge -> red F TAKEDOWN flashes!
			var u: float = _smooth(t, 18.0, 19.95)
			var pp := p_start.lerp(p_behind, u)
			pp.y = maxf(_ground_y(pp.x, pp.z, cave_origin.y), g_root.position.y - 0.15)
			_drive_fp_player(pp, g_root.position + Vector3(0.0, 1.32, 0.0), delta, 3.2, false, false, 0.0, 72.0)
			if td_lbl != null and t >= 19.05:
				td_lbl.visible = true
				td_lbl.modulate.a = 0.82 + 0.18 * sin(t * 14.0)
		else:
			# Brutal 1st-person F TAKEDOWN lunge & stab!
			var lu: float = _smooth(t, 19.95, 20.30)
			var pp := p_behind.lerp(g_root.position - cave_fwd * 0.85, lu)
			pp.y = _ground_y(pp.x, pp.z, cave_origin.y)
			if _once("gp1_stab"):
				_trigger_fp_attack("slash", 0.34)
				AudioManager.play_sfx_2d("combat/takedown_stab", 2.5, 0.03, 0.0)
				AudioManager.play_sfx_2d("combat/hit_headshot", 1.5, 0.04, 0.0)
				_spawn_vfx_burst(g_root.position + Vector3(0.0, 1.25, 0.0), Color(0.56, 0.025, 0.025), 36, 5.2, 0.048)
				_play_anim(gp_cave_guard, "Death", 0.05, 1.05, true)
				shake_mag = 0.12
				main.call("show_toast", "TAKEDOWN", Color(1.0, 0.86, 0.42))
			var fov_k: float = lerpf(82.0, 72.0, _smooth(t, 20.0, 21.2))
			_drive_fp_player(pp, g_root.position + Vector3(0.0, lerpf(1.30, 0.55, _smooth(t, 20.2, 21.6)), 0.0), delta, 0.0, false, false, lerpf(-6.0, 0.0, _smooth(t, 20.0, 20.7)), fov_k)

	# CLIP 2 (22.4 - 27.2s): SPEAR HUNTING ELDER MAMMOTH + SABERTOOTH POUNCING RHINO!
	elif t < 27.2:
		cur_music_target = "combat"
		cur_glacier_wind = false
		cur_near_fire = false
		if _once("gp2_init"):
			main.set("time_of_day", 10.5)
			(gp_cave_guard["root"] as Node3D).visible = false
			(gp_mammoth["root"] as Node3D).visible = true
			(gp_rhino["root"] as Node3D).visible = true
			(gp_saber["root"] as Node3D).visible = true
			for g in gp_goats:
				(g["root"] as Node3D).visible = true
				_play_anim(g, "Graze", 0.0, 1.0, true)
			_play_anim(gp_mammoth, "Walk", 0.0, 0.9, true)
			_play_anim(gp_rhino, "Idle", 0.0, 1.0, true)
			_play_anim(gp_saber, "Run", 0.0, 1.2, true)
			var fch: Control = main.get("fc_health_bar") as Control
			if fch != null:
				fch.call("set_health", 100.0, 100.0)
				fch.call("set_armor", 30.0, 30.0, 1)

		var mam_r: Node3D = gp_mammoth["root"]
		var rhi_r: Node3D = gp_rhino["root"]
		var sab_r: Node3D = gp_saber["root"]

		if t < 25.0:
			# 1st-Person Stone Spear aim & HEADSHOT throw into giant 1.5x Elder Mammoth!
			_set_fp_mode(true, 2, false)  # Real 2-Handed Stone Spear FP Viewmodel!
			var p_pos := Vector3(hunt_origin.x, _ground_y(hunt_origin.x, hunt_origin.z, hunt_origin.y), hunt_origin.z)
			var aim_now: bool = (t < 23.45)
			if t >= 23.45 and _once("gp2_throw"):
				_trigger_fp_attack("throw", 0.36)
				AudioManager.play_sfx_2d("combat/throw_whoosh", 1.5, 0.04, 0.0)
				var sp_start := p_pos + Vector3(0.32, 1.52, -0.35)
				var sp_end := mam_r.position + Vector3(0.0, 2.35, 0.0)
				_launch_spear(sp_start, sp_end, 23.46, 23.84, 0.65, mam_r)
			if t >= 23.84 and _once("gp2_mam_hit"):
				AudioManager.play_sfx_2d("combat/hit_headshot", 2.2, 0.03, 0.0)
				AudioManager.play_sfx_2d("wildlife/mammoth_trumpet", 2.5, 0.04, 0.0)
				_spawn_vfx_burst(mam_r.position + Vector3(0.0, 2.35, 0.0), Color(0.58, 0.03, 0.03), 38, 5.8, 0.06)
				_play_anim(gp_mammoth, "Charge", 0.08, 1.25, true)
				shake_mag = 0.14
				main.call("show_toast", "HEADSHOT", Color(1.0, 0.84, 0.34))
			if t >= 23.84:
				var cu: float = _smooth(t, 23.84, 25.0)
				var to_p := (p_pos - mam_r.position).normalized()
				mam_r.position += to_p * delta * 4.2
				mam_r.position.y = _ground_y(mam_r.position.x, mam_r.position.z, hunt_origin.y)
				mam_r.rotation.y = atan2(to_p.x, to_p.z)
			_drive_fp_player(p_pos, mam_r.position + Vector3(0.0, 2.25, 0.0), delta, 1.8 if not aim_now else 0.0, false, aim_now, 0.0, 56.0 if aim_now else 72.0)
		else:
			# 2.2s Dynamic Wildlife Showcase: Sabertooth Pouncing onto Woolly Rhino while Goats flee!
			_set_fp_mode(true, 2, false)
			var u: float = _smooth(t, 25.0, 27.2)
			var p_watch := Vector3(rhi_r.position.x - 8.2, _ground_y(rhi_r.position.x - 8.2, rhi_r.position.z + 5.8, hunt_origin.y), rhi_r.position.z + 5.8)
			var sab_start := Vector3(rhi_r.position.x - 4.4, _ground_y(rhi_r.position.x - 4.4, rhi_r.position.z - 2.6, hunt_origin.y), rhi_r.position.z - 2.6)
			var sab_end := rhi_r.position + Vector3(-0.7, 0.95, -0.4)
			var pu: float = _smooth(t, 25.05, 25.75)
			var sp := sab_start.lerp(sab_end, pu)
			sp.y += sin(pu * PI) * 1.45
			sab_r.position = sp
			sab_r.rotation.y = atan2(rhi_r.position.x - sab_start.x, rhi_r.position.z - sab_start.z)
			if _once("gp2_saber_pounce"):
				_play_anim(gp_saber, "Pounce_Neck", 0.06, 1.10, true)
				_play_anim(gp_rhino, "Attack", 0.08, 1.05, true)
				AudioManager.play_sfx_2d("wildlife/saber_roar", 2.0, 0.05, 0.0)
				for g in gp_goats:
					_play_anim(g, "Run", 0.08, 1.35, true)
			if t >= 25.75 and _once("gp2_saber_bite"):
				_play_anim(gp_saber, "Mount_Bite", 0.06, 1.15, true)
				AudioManager.play_sfx_2d("combat/hit_flesh", 1.0, 0.05, 0.0)
				_spawn_vfx_burst(rhi_r.position + Vector3(0.0, 1.45, 0.0), Color(0.56, 0.03, 0.03), 26, 4.8, 0.055)
				shake_mag = 0.12
			for g in gp_goats:
				var gr: Node3D = g["root"]
				gr.position += Vector3(sin(gr.rotation.y), 0.0, cos(gr.rotation.y)) * delta * 5.2
				gr.position.y = _ground_y(gr.position.x, gr.position.z, hunt_origin.y)
			_drive_fp_player(p_watch.lerp(p_watch + Vector3(1.8, 0.0, -1.2), u), rhi_r.position + Vector3(0.0, 1.35, 0.0), delta, 2.2, false, false, 0.0, 68.0)

	# CLIP 3 (27.2 - 32.8s): NIGHT FIRE TORCH STEALTH -> OUTPOST RAID & BONFIRE CAPTURE!
	elif t < 32.8:
		cur_music_target = "combat"
		cur_glacier_wind = false
		cur_near_fire = true
		cur_fire_pos = night_camp_pos
		if _once("gp3_init"):
			main.set("time_of_day", 22.85)  # Deep moonlit night so Fire Torch + Campfire glow brilliantly!
			(gp_mammoth["root"] as Node3D).visible = false
			(gp_rhino["root"] as Node3D).visible = false
			(gp_saber["root"] as Node3D).visible = false
			for g in gp_goats:
				(g["root"] as Node3D).visible = false
			for nr in gp_night_raiders:
				(nr["root"] as Node3D).visible = true
				_play_anim(nr, "Spear_Idle", 0.0, 1.0, true)

		var r0: Node3D = gp_night_raiders[0]["root"]
		var r1: Node3D = gp_night_raiders[1]["root"]
		var p_night_start := night_camp_pos + Vector3(-11.5, 0.0, -9.0)
		var p_night_mid := night_camp_pos + Vector3(-6.2, 0.0, -4.8)
		var p_night_end := night_camp_pos + Vector3(-1.8, 0.0, -1.5)

		if t < 29.4:
			# Real 1st-Person BLAZING FIRE TORCH stalking into enemy Krok night outpost!
			_set_fp_mode(true, 4, false)  # Real Fire Torch FP Viewmodel + volumetric flame + dynamic light!
			var u: float = _smooth(t, 27.2, 29.4)
			var pp := p_night_start.lerp(p_night_mid, u)
			pp.y = _ground_y(pp.x, pp.z, night_camp_pos.y)
			_drive_fp_player(pp, night_camp_pos + Vector3(0.0, 1.35, 0.0), delta, 4.2, false, false, 0.0, 74.0)
		else:
			# Whip out Stone Spear -> Headshot Raider 0 -> Charge & Capture Bonfire!
			_set_fp_mode(true, 2, false)
			var u: float = _smooth(t, 29.4, 32.8)
			var pp := p_night_mid.lerp(p_night_end, u)
			pp.y = _ground_y(pp.x, pp.z, night_camp_pos.y)
			if t >= 29.55 and _once("gp3_throw"):
				_trigger_fp_attack("throw", 0.34)
				AudioManager.play_sfx_2d("combat/throw_whoosh", 1.5, 0.04, 0.0)
				_launch_spear(pp + Vector3(0.28, 1.48, -0.2), r0.position + Vector3(0.0, 1.35, 0.0), 29.56, 29.88, 0.35, r0)
			if t >= 29.88 and _once("gp3_r0_die"):
				AudioManager.play_sfx_2d("combat/hit_headshot", 2.0, 0.04, 0.0)
				_spawn_vfx_burst(r0.position + Vector3(0.0, 1.35, 0.0), Color(0.58, 0.03, 0.03), 30, 4.8, 0.048)
				_play_anim(gp_night_raiders[0], "Death", 0.05, 1.15, true)
				_play_anim(gp_night_raiders[1], "Spear_Run", 0.08, 1.2, true)
				shake_mag = 0.12
			if t >= 30.85 and _once("gp3_thrust"):
				_trigger_fp_attack("thrust", 0.32)
				AudioManager.play_sfx_2d("combat/swing_spear", 1.2, 0.05, 0.0)
				AudioManager.play_sfx_2d("combat/hit_flesh", 1.5, 0.04, 0.0)
				_spawn_vfx_burst(r1.position + Vector3(0.0, 1.25, 0.0), Color(0.58, 0.03, 0.03), 28, 4.6, 0.048)
				_play_anim(gp_night_raiders[1], "Death", 0.05, 1.15, true)
				shake_mag = 0.14
			if t >= 31.65 and _once("gp3_capture"):
				AudioManager.play_sfx_2d("ui/ui_campfire_light", 2.0, 0.02, 0.0)
				_spawn_vfx_burst(night_camp_pos + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.62, 0.16), 44, 6.2, 0.06)
				if gp_night_bonfire_flare != null:
					gp_night_bonfire_flare.light_energy = 7.5
				main.call("show_toast", "OUTPOST CAPTURED", Color(1.0, 0.86, 0.42))
			var tgt := r0.position if t < 30.2 else (r1.position if t < 31.4 else night_camp_pos)
			_drive_fp_player(pp, tgt + Vector3(0.0, 1.25, 0.0), delta, 5.8, true, false, 0.0, 76.0)

	# CLIP 4 (32.8 - 39.2s): ICE CAVE FINAL BOSS KRAVN (1200 HP BAR, CLUB -> INFINITE SPEARS)!
	elif t < 39.2:
		cur_music_target = "boss"
		cur_glacier_wind = true
		cur_near_fire = false
		if _once("gp4_init"):
			main.set("time_of_day", 12.2)
			for nr in gp_night_raiders:
				(nr["root"] as Node3D).visible = false
			(gp_ice_boss["root"] as Node3D).visible = true
			gp_boss_proxy.set_meta("hp", 1200.0)
			gp_boss_proxy.boss_mode = 0
			gp_boss_proxy.boss_enraged = false
			if gp_boss_club_node != null: gp_boss_club_node.visible = true
			if gp_boss_spear_node != null: gp_boss_spear_node.visible = false
			var fch: Control = main.get("fc_health_bar") as Control
			if fch != null:
				fch.call("set_health", 92.0, 100.0)
				fch.call("set_armor", 60.0, 60.0, 2)

		_set_fp_mode(true, 2, true)  # Real Stone Spear + REAL 1200 HP Boss Bar!
		var b_root: Node3D = gp_ice_boss["root"]
		var u_all: float = _smooth(t, 32.8, 39.2)
		var strafe := Vector3(sin(u_all * PI * 1.3) * 1.8, 0.0, cos(u_all * PI * 1.1) * 1.2)
		var pp := ice_player_origin + strafe
		pp.y = ice_player_origin.y  # Stay squarely ON the Ice Cave floor (do NOT sample terrain under cavern!)

		var bp := ice_boss_origin.lerp(ice_boss_origin.lerp(ice_player_origin, 0.34), _smooth(t, 32.8, 36.2))
		bp.y = ice_boss_origin.y
		b_root.position = bp
		b_root.rotation.y = atan2(pp.x - bp.x, pp.z - bp.z)
		gp_boss_proxy.position = bp

		if t < 35.4:
			if _once("gp4_club_smash"):
				_play_anim(gp_ice_boss, "Club_Smash", 0.08, 1.0, true)
			if t >= 33.70 and _once("gp4_smash_fx"):
				AudioManager.play_sfx_2d("enemies/udam_club_smash", 3.0, 0.03, 0.0)
				_spawn_vfx_burst(bp + Vector3(0.0, 0.35, 0.0), Color(0.75, 0.86, 0.96), 34, 6.2, 0.09)
				shake_mag = 0.28
			if t >= 34.35 and _once("gp4_p_throw"):
				_trigger_fp_attack("throw", 0.34)
				AudioManager.play_sfx_2d("combat/throw_whoosh", 1.5, 0.04, 0.0)
				_launch_spear(pp + Vector3(0.28, 1.50, -0.2), bp + Vector3(0.0, 1.85, 0.0), 34.36, 34.72, 0.40, b_root)
			if t >= 34.72 and _once("gp4_boss_hit"):
				AudioManager.play_sfx_2d("combat/hit_headshot", 2.0, 0.03, 0.0)
				_spawn_vfx_burst(bp + Vector3(0.0, 1.85, 0.0), Color(0.58, 0.03, 0.03), 34, 5.2, 0.055)
				gp_boss_proxy.set_meta("hp", 940.0)
				shake_mag = 0.14
		else:
			# Boss Kravn switches to ENRAGED INFINITE WAR SPEARS!
			if _once("gp4_boss_spear_phase"):
				gp_boss_proxy.boss_mode = 1
				gp_boss_proxy.boss_enraged = true
				gp_boss_proxy.set_meta("hp", 580.0)
				if gp_boss_club_node != null: gp_boss_club_node.visible = false
				if gp_boss_spear_node != null: gp_boss_spear_node.visible = true
				_play_anim(gp_ice_boss, "Spear_Throw", 0.08, 1.05, true)
				AudioManager.play_sfx_2d("enemies/speak_chief", 4.5, 0.03, 0.0)
			if t >= 36.25 and _once("gp4_boss_throw"):
				AudioManager.play_sfx_2d("combat/throw_whoosh", 2.5, 0.05, 0.0)
				# Boss hurls war spear zipping right past player's ear!
				_launch_spear(bp + Vector3(0.0, 2.05, 0.0), pp + Vector3(-1.35, 1.55, 2.5), 36.26, 36.78, 0.25, null)
			if t >= 37.25 and _once("gp4_boss_charge"):
				_play_anim(gp_ice_boss, "Spear_Run", 0.10, 1.25, true)
				_trigger_fp_attack("throw", 0.34)
				AudioManager.play_sfx_2d("combat/throw_whoosh", 1.5, 0.04, 0.0)
				_launch_spear(pp + Vector3(0.28, 1.50, -0.2), bp + Vector3(0.0, 1.95, 0.0), 37.26, 37.62, 0.35, b_root)
			if t >= 37.62 and _once("gp4_boss_hit2"):
				AudioManager.play_sfx_2d("combat/hit_flesh", 2.0, 0.04, 0.0)
				_spawn_vfx_burst(bp + Vector3(0.0, 1.95, 0.0), Color(0.58, 0.03, 0.03), 30, 5.0, 0.055)
				gp_boss_proxy.set_meta("hp", 420.0)

		var dodge_roll: float = sin(_smooth(t, 36.4, 37.1) * PI) * 9.0
		_drive_fp_player(pp, bp + Vector3(0.0, 1.85, 0.0), delta, 4.8, true, false, dodge_roll, 76.0)

	# CLIP 5 (39.2 - 42.4s): COMEDY ENDING GAG — COCKY KNIFE vs CHARGING ELDER MAMMOTH -> YEET!
	elif t < 42.4:
		cur_glacier_wind = false
		cur_near_fire = false
		var m_root: Node3D = gp_gag_mammoth["root"]
		var p_gag_base := Vector3(hunt_origin.x - 14.0, _ground_y(hunt_origin.x - 14.0, hunt_origin.z + 2.5, hunt_origin.y), hunt_origin.z + 2.5)
		var m_start := Vector3(hunt_origin.x - 14.0, _ground_y(hunt_origin.x - 14.0, hunt_origin.z + 20.5, hunt_origin.y), hunt_origin.z + 20.5)

		if _once("gp5_init"):
			main.set("time_of_day", 11.0)
			(gp_ice_boss["root"] as Node3D).visible = false
			m_root.visible = true
			m_root.position = m_start
			m_root.rotation.y = atan2(p_gag_base.x - m_start.x, p_gag_base.z - m_start.z)
			_play_anim(gp_gag_mammoth, "Charge", 0.0, 1.45, true)
			AudioManager.play_sfx_2d("wildlife/mammoth_trumpet", 3.5, 0.03, 0.0)
			var fch: Control = main.get("fc_health_bar") as Control
			if fch != null:
				fch.call("set_health", 100.0, 100.0)
				fch.call("set_armor", 0.0, 0.0, 0)

		_set_fp_mode(true, 1, false)  # Puny little Stone Knife!
		if t < 40.55:
			cur_music_target = "combat"
			var cu: float = _smooth(t, 39.2, 40.55)
			var mp := m_start.lerp(p_gag_base + Vector3(0.0, 0.0, 6.2), cu)
			mp.y = _ground_y(mp.x, mp.z, hunt_origin.y)
			m_root.position = mp
			if t >= 39.55 and _once("gp5_cocky_slash"):
				# Player cockily waves his tiny knife right before getting flattened!
				_trigger_fp_attack("slash", 0.30)
				AudioManager.play_sfx_2d("combat/swing_knife", 0.5, 0.04, 0.0)
			shake_mag = maxf(shake_mag, cu * 0.14)
			_drive_fp_player(p_gag_base, mp + Vector3(0.0, 2.35, 0.0), delta, 0.0, false, false, 0.0, lerpf(72.0, 66.0, cu))
		else:
			# WHAM!! LAUNCHED BACKWARD INTO THE SKY -> RED FLASH -> HP=0 -> MUSIC CUTS DEAD!
			cur_music_target = "silent"
			if _once("gp5_yeet"):
				AudioManager.play_sfx_2d("enemies/udam_club_smash", 3.8, 0.02, 0.0)
				AudioManager.play_sfx_2d("player/player_hurt", 3.2, 0.03, 0.0)
				cur_hurt_alpha = 1.0
				shake_mag = 0.35
				var fch: Control = main.get("fc_health_bar") as Control
				if fch != null:
					fch.call("set_health", 0.0, 100.0)
			var yu: float = _smooth(t, 40.55, 42.15)
			var fly_pos := p_gag_base + Vector3(1.8 * yu, 3.6 * sin(yu * PI * 0.85), -8.5 * yu)
			fly_pos.y = maxf(fly_pos.y, _ground_y(fly_pos.x, fly_pos.z, hunt_origin.y) + 0.35)
			var spin_roll: float = lerpf(0.0, 95.0, yu)
			var sky_look := fly_pos + Vector3(0.0, 4.0 + yu * 8.0, 6.0)
			_drive_fp_player(fly_pos, sky_look, delta, 0.0, false, false, spin_roll, lerpf(78.0, 92.0, yu))
			if t >= 41.95:
				fade_a = _smooth(t, 41.95, 42.32)

	# ==========================================================================
	# PART 3 (42.4 - 46.0s): PUNCHY FINALE TITLE CARD — PRIMAL SLACKER!
	# ==========================================================================
	else:
		_set_fp_mode(false)
		cur_music_target = "explore"
		cur_glacier_wind = true
		cur_near_fire = false
		if _once("m_title_init"):
			main.set("time_of_day", 16.9)
			(gp_gag_mammoth["root"] as Node3D).visible = false
			AudioManager.play_sfx_2d("ui/ui_campfire_light", 0.0, 0.03, 0.0)

		if t < 42.95:
			fade_a = 1.0 - _smooth(t, 42.4, 42.95)
		var u: float = _smooth(t, 42.4, 45.4)
		var p_in := cave_origin + cave_fwd * 4.2 + cave_right * 1.1 + Vector3(0.0, 2.20, 0.0)
		var p_out := cave_origin + cave_fwd * 10.5 + cave_right * 2.2 + Vector3(0.0, 2.85, 0.0)
		cam_base_pos = p_in.lerp(p_out, u)
		cam_base_look = cave_origin + cave_fwd * 80.0 + Vector3(0.0, -3.5, 0.0)
		cinema_cam.fov = lerpf(54.0, 60.0, u)

		var t_in: float = _smooth(t, 42.65, 43.35)
		var t_out: float = 1.0 - _smooth(t, 45.0, 45.75)
		if title_box != null:
			title_box.modulate.a = clampf(t_in * t_out, 0.0, 1.0)
		if t > 45.1:
			fade_a = _smooth(t, 45.1, 45.85)

	if fade_rect != null:
		fade_rect.color.a = clampf(fade_a, 0.0, 1.0)
