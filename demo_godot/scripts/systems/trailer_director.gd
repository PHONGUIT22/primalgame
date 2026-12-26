extends Node

# ==============================================================================
# PRIMAL SLACKER — CODE-DRIVEN 3D CINEMATIC INTRO DIRECTOR (6 ACTS, ~39.5s)
# Audio-only storytelling (ZERO dialogue, ZERO subtitles, ZERO brackets in UI):
#   Act 1 ( 0.0- 5.6s) : Lazy glutton Protagonist sleeps cross-legged on mat in
#                        Kargor Village surrounded by roasted meat & bones
#   Act 2 ( 5.6-13.0s) : Krok tribesmen battle a roaring Sabertooth Tiger at
#                        village edge + comedic cut back to Protagonist snoozing
#   Act 3 (13.0-21.4s) : Furious tribesman sprints over & scolds him ->
#                        Protagonist snaps awake & stabs him dead (music cuts!)
#   Act 4 (21.4-27.8s) : Warlord Kravn (1200 HP) arrives with deep warlord voice
#                        commanding guards to escort him away into mountain exile
#   Act 5 (27.8-35.0s) : Torch-lit escort walk into Mountain Cave by 2 armed Krok
#                        guards who then step back outside to stand watch
#   Act 6 (35.0-39.5s) : Glide out cave mouth over Kargor Valley -> PRIMAL SLACKER
#                        title card -> seamless handoff to gameplay / menu / MP4
# ==============================================================================

signal trailer_finished(mode: String, was_skipped: bool)

const TRAILER_DURATION := 39.5
const STORY_ANIMS_PATH := "res://assets/characters/trailer_story_anims.glb"
const PLAYER_GLB := "res://assets/characters/player_caveman_animated.glb"
const WARRIOR_GLB := "res://assets/characters/enemy_warrior_animated.glb"
const TANKER_GLB := "res://assets/characters/enemy_tanker_animated.glb"
const SABER_GLB := "res://assets/mobs/mob_sabertooth.glb"
const MAT_GLB := "res://assets/props/prop_sleeping_mat.glb"
const KNIFE_GLB := "res://assets/weapons/weapon_stone_knife.glb"
const SPEAR_GLB := "res://assets/weapons/weapon_stone_spear.glb"
const CLUB_GLB := "res://assets/weapons/weapon_heavy_club.glb"
const GOAT_HIDE_GLB := "res://assets/props/loot_goat_hide.glb"

var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null
var hud_canvas: CanvasLayer = null
var game_menu: CanvasLayer = null

var playing: bool = false
var play_mode: String = "new_game"   # "new_game" | "menu" | "export"
var elapsed: float = 0.0
var cues_fired: Dictionary = {}

# Saved pre-trailer state for spotless restoration
var saved_time_of_day: float = 8.5
var saved_time_paused: bool = false
var saved_player_visible: bool = true
var saved_player_proc: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var saved_wf_proc: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var saved_gf_proc: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var saved_pd_proc: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var saved_camera: Camera3D = null
var hidden_gameplay_nodes: Array = []

# Dedicated Trailer Stage & Overlay
var stage_root: Node3D = null
var trailer_cam: Camera3D = null
var overlay_layer: CanvasLayer = null
var bar_top: ColorRect = null
var bar_bottom: ColorRect = null
var fade_rect: ColorRect = null
var title_box: VBoxContainer = null
var title_main: Label = null
var title_sub: Label = null
var skip_hint: Label = null

# Cached story animations loaded once per run
var story_anim_cache: Dictionary = {}

# Staged world coordinates
var fire_pos: Vector3 = Vector3.ZERO
var mat_pos: Vector3 = Vector3.ZERO
var mat_yaw: float = 0.0
var battle_pos: Vector3 = Vector3.ZERO
var cave_origin: Vector3 = Vector3.ZERO
var cave_fwd: Vector3 = Vector3(0.9778, 0.0, -0.2095)
var cave_right: Vector3 = Vector3(0.2095, 0.0, 0.9778)
var cave_yaw: float = 0.0

# Actors & Props
var hero_actor: Dictionary = {}
var victim_actor: Dictionary = {}
var boss_actor: Dictionary = {}
var saber_actor: Dictionary = {}
var battle_warriors: Array = []
var escort_guards: Array = []
var cave_guards: Array = []
var hero_hand_knife: Node3D = null
var mat_ground_knife: Node3D = null
var village_fill_light: OmniLight3D = null

# Dynamic cinematography state
var shake_mag: float = 0.0
var shake_decay: float = 4.5
var slowmo_timer: float = 0.0
var cam_base_pos: Vector3 = Vector3.ZERO
var cam_base_look: Vector3 = Vector3.ZERO
var cur_music_target: String = "explore"
var cur_glacier_wind: bool = false


func setup(demo_main: Node3D, player_node: CharacterBody3D, flow_node: Node, hud: CanvasLayer, menu: CanvasLayer) -> void:
	main = demo_main
	player = player_node
	game_flow = flow_node
	hud_canvas = hud
	game_menu = menu
	name = "TrailerDirector"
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
	overlay_layer.name = "TrailerOverlay"
	overlay_layer.layer = 32
	overlay_layer.visible = false
	add_child(overlay_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_layer.add_child(root)

	# 2.35:1 Cinematic Widescreen Letterbox Bars (top 11.5%, bottom 11.5%)
	bar_top = ColorRect.new()
	bar_top.color = Color(0.0, 0.0, 0.0, 1.0)
	bar_top.anchor_left = 0.0
	bar_top.anchor_right = 1.0
	bar_top.anchor_top = 0.0
	bar_top.anchor_bottom = 0.115
	bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_top)

	bar_bottom = ColorRect.new()
	bar_bottom.color = Color(0.0, 0.0, 0.0, 1.0)
	bar_bottom.anchor_left = 0.0
	bar_bottom.anchor_right = 1.0
	bar_bottom.anchor_top = 0.885
	bar_bottom.anchor_bottom = 1.0
	bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_bottom)

	# Fullscreen Fade Overlay (for clean cuts & transitions)
	fade_rect = ColorRect.new()
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)

	# Centered Finale Title Card (Act 6)
	title_box = VBoxContainer.new()
	title_box.set_anchors_preset(Control.PRESET_CENTER)
	title_box.position = Vector2(-420.0, -76.0)
	title_box.custom_minimum_size = Vector2(840.0, 152.0)
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 10)
	title_box.modulate.a = 0.0
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(title_box)

	title_main = Label.new()
	title_main.text = "PRIMAL SLACKER"
	title_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(title_main, 68, Color(1.0, 0.88, 0.50), 9)
	title_box.add_child(title_main)

	title_sub = Label.new()
	title_sub.text = "EXILED FOR NAPPING"
	title_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(title_sub, 20, Color(0.92, 0.87, 0.76), 5)
	title_box.add_child(title_sub)

	# Minimal borderless Skip Hint inside lower letterbox (hidden during MP4 export!)
	skip_hint = Label.new()
	skip_hint.text = "SPACE  SKIP"
	skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	skip_hint.anchor_left = 1.0
	skip_hint.anchor_right = 1.0
	skip_hint.anchor_top = 1.0
	skip_hint.anchor_bottom = 1.0
	skip_hint.offset_left = -260.0
	skip_hint.offset_right = -28.0
	skip_hint.offset_top = -42.0
	skip_hint.offset_bottom = -12.0
	skip_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style_label(skip_hint, 15, Color(0.84, 0.80, 0.72, 0.78), 3)
	root.add_child(skip_hint)


func start_trailer(mode: String = "new_game") -> void:
	if playing or main == null:
		return
	play_mode = mode
	playing = true
	elapsed = 0.0
	cues_fired.clear()
	shake_mag = 0.0
	slowmo_timer = 0.0
	cur_music_target = "explore"
	cur_glacier_wind = false

	# Ensure SceneTree is unpaused so animations, fire flicker & audio run live!
	get_tree().paused = false
	if game_menu != null and bool(game_menu.call("is_menu_open")):
		game_menu.set("is_open", false)
		game_menu.set("in_options", false)
		var rc: Variant = game_menu.get("root_ctrl")
		if rc is Control:
			(rc as Control).visible = false
	if hud_canvas != null:
		hud_canvas.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN if mode == "export" else Input.MOUSE_MODE_VISIBLE)

	# Save world state & freeze live gameplay actors so zero AI interrupts shots
	saved_time_of_day = float(main.get("time_of_day"))
	saved_time_paused = bool(main.get("time_paused"))
	main.set("time_of_day", 8.6)
	main.set("time_paused", true)

	_suspend_gameplay_actors()
	_load_story_animations()
	_build_trailer_stage()

	if overlay_layer != null:
		overlay_layer.visible = true
	if skip_hint != null:
		skip_hint.visible = (mode != "export")
	if title_box != null:
		title_box.modulate.a = 0.0
	if fade_rect != null:
		fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)

	AudioManager.set_music_state("explore")
	_apply_act_state(0.0, 0.016)
	print("TRAILER STARTED: mode=", mode, " mat=", mat_pos, " battle=", battle_pos, " cave=", cave_origin)


func stop_trailer(was_skipped: bool = false) -> void:
	if not playing:
		return
	playing = false

	if stage_root != null and is_instance_valid(stage_root):
		stage_root.queue_free()
		stage_root = null
	trailer_cam = null
	hero_actor.clear()
	victim_actor.clear()
	boss_actor.clear()
	saber_actor.clear()
	battle_warriors.clear()
	escort_guards.clear()
	cave_guards.clear()
	story_anim_cache.clear()

	if overlay_layer != null:
		overlay_layer.visible = false
	if title_box != null:
		title_box.modulate.a = 0.0
	if fade_rect != null:
		fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)

	# Restore time-of-day, camera & gameplay actors cleanly
	if main != null:
		main.set("time_of_day", 8.5 if play_mode == "new_game" else saved_time_of_day)
		main.set("time_paused", saved_time_paused)
	_restore_gameplay_actors()

	if saved_camera != null and is_instance_valid(saved_camera):
		saved_camera.current = true
	elif player != null:
		var pcam: Variant = player.get("camera")
		if pcam is Camera3D:
			(pcam as Camera3D).current = true

	AudioManager.set_music_state("explore")
	print("TRAILER ENDED: mode=", play_mode, " skipped=", was_skipped)
	trailer_finished.emit(play_mode, was_skipped)

	if play_mode == "export":
		get_tree().quit(0)
	elif play_mode == "menu":
		if game_menu != null:
			game_menu.call("open_menu", true)
	else:
		# Seamless handoff straight into gameplay inside Mountain Cave + open Controls Guide on New Game!
		if game_menu != null:
			game_menu.call("close_menu", true)
		elif hud_canvas != null:
			hud_canvas.visible = true
		if play_mode == "new_game" and main != null and main.has_method("open_controls_guide"):
			main.call_deferred("open_controls_guide", true)
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "EXILED TO MOUNTAIN CAVE  ELIMINATE THE GUARDS", Color(1.0, 0.84, 0.42))


func _input(event: InputEvent) -> void:
	if not playing or play_mode == "export":
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.keycode == KEY_ESCAPE or event.keycode == KEY_ENTER:
			get_viewport().set_input_as_handled()
			stop_trailer(true)


# ==============================================================================
# GAMEPLAY SUSPENSION & RESTORATION
# ==============================================================================

func _suspend_gameplay_actors() -> void:
	hidden_gameplay_nodes.clear()
	saved_camera = get_viewport().get_camera_3d()
	if player != null:
		saved_player_visible = player.visible
		saved_player_proc = player.process_mode
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
	if main != null:
		var wd: Variant = main.get("wildlife_director")
		if wd is Node:
			saved_wf_proc = (wd as Node).process_mode
			(wd as Node).process_mode = Node.PROCESS_MODE_DISABLED
		var pd: Variant = main.get("population_director")
		if pd is Node:
			saved_pd_proc = (pd as Node).process_mode
			(pd as Node).process_mode = Node.PROCESS_MODE_DISABLED
	if game_flow != null:
		saved_gf_proc = game_flow.process_mode
		game_flow.process_mode = Node.PROCESS_MODE_DISABLED

	# Deduplicate across overlapping groups (all enemies belong to BOTH "demo_enemies" & "demo_mobs"!)
	var seen_ids: Dictionary = {}
	for grp in ["demo_enemies", "demo_mobs"]:
		for n in get_tree().get_nodes_in_group(grp):
			if n is Node3D and is_instance_valid(n):
				var nid: int = n.get_instance_id()
				if seen_ids.has(nid):
					continue
				seen_ids[nid] = true
				var n3 := n as Node3D
				hidden_gameplay_nodes.append({
					"node": n3,
					"vis": n3.visible,
					"proc": n3.process_mode,
				})
				n3.visible = false
				n3.process_mode = Node.PROCESS_MODE_DISABLED


func _restore_gameplay_actors() -> void:
	for rec in hidden_gameplay_nodes:
		var n3: Variant = rec.get("node", null)
		if n3 is Node3D and is_instance_valid(n3):
			(n3 as Node3D).visible = bool(rec["vis"])
			(n3 as Node3D).process_mode = int(rec["proc"]) as Node.ProcessMode
	hidden_gameplay_nodes.clear()

	if player != null and is_instance_valid(player):
		player.visible = saved_player_visible
		player.process_mode = saved_player_proc
	if main != null:
		var wd: Variant = main.get("wildlife_director")
		if wd is Node and is_instance_valid(wd):
			(wd as Node).process_mode = saved_wf_proc
		var pd: Variant = main.get("population_director")
		if pd is Node and is_instance_valid(pd):
			(pd as Node).process_mode = saved_pd_proc
	if game_flow != null and is_instance_valid(game_flow):
		game_flow.process_mode = saved_gf_proc


# ==============================================================================
# ANIMATION LOADING & DYNAMIC SKELETON RETARGETING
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


func _load_story_animations() -> void:
	story_anim_cache.clear()
	if not ResourceLoader.exists(STORY_ANIMS_PATH):
		push_warning("TrailerDirector: Missing " + STORY_ANIMS_PATH)
		return
	var ps := load(STORY_ANIMS_PATH) as PackedScene
	if ps == null:
		return
	var inst := ps.instantiate()
	var ap := _find_first_type(inst, "AnimationPlayer") as AnimationPlayer
	if ap != null:
		for aname in ap.get_animation_list():
			story_anim_cache[String(aname)] = ap.get_animation(aname).duplicate()
	inst.free()


func _inject_story_animations(actor_root: Node3D, target_ap: AnimationPlayer) -> void:
	if target_ap == null or story_anim_cache.is_empty():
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

	for aname in story_anim_cache.keys():
		var src_anim: Animation = story_anim_cache[aname]
		var dup := src_anim.duplicate() as Animation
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
		if aname in ["Sleep_CrossLegged", "Scold_Yell", "Trailer_Run", "Trailer_Spear_Walk"]:
			dup.loop_mode = Animation.LOOP_LINEAR
		else:
			dup.loop_mode = Animation.LOOP_NONE
		if lib.has_animation(aname):
			lib.remove_animation(aname)
		lib.add_animation(aname, dup)


# ==============================================================================
# TRAILER ACTOR & PROP BUILDERS
# ==============================================================================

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
		back_spear: bool = false) -> Dictionary:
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
		_inject_story_animations(inst, ap)
		for ln in ["Idle", "Walk", "Run", "Spear_Idle", "Spear_Walk", "Spear_Run", "Club_Idle", "Club_Walk", "Club_Run"]:
			if ap.has_animation(ln):
				ap.get_animation(ln).loop_mode = Animation.LOOP_LINEAR
		for on in ["Attack", "Knife_Slash", "Spear_Thrust", "Spear_Throw", "Club_Smash", "Club_Swing", "Hit_React", "Death"]:
			if ap.has_animation(on):
				ap.get_animation(on).loop_mode = Animation.LOOP_NONE

	return {
		"root": holder,
		"ap": ap,
		"weapon": weapon_node,
		"cur_anim": "",
	}


func _play_anim(actor: Dictionary, anim_name: String, blend: float = 0.14, speed: float = 1.0, force_restart: bool = false) -> void:
	if actor.is_empty():
		return
	var ap: AnimationPlayer = actor.get("ap", null)
	if ap == null or not ap.has_animation(anim_name):
		return
	if not force_restart and String(actor.get("cur_anim", "")) == anim_name and ap.is_playing():
		ap.speed_scale = speed
		return
	actor["cur_anim"] = anim_name
	ap.speed_scale = speed
	ap.play(anim_name, blend)


func _spawn_meat_feast_props(center: Vector3, yaw: float) -> void:
	# Matte prehistoric roasted meat haunches & gnawed bones scattered around the lazy sleeper!
	var meat_mat := StandardMaterial3D.new()
	meat_mat.albedo_color = Color(0.42, 0.17, 0.11)
	meat_mat.roughness = 0.94
	meat_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	var char_mat := StandardMaterial3D.new()
	char_mat.albedo_color = Color(0.24, 0.12, 0.08)
	char_mat.roughness = 0.96
	char_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	var bone_mat := StandardMaterial3D.new()
	bone_mat.albedo_color = Color(0.84, 0.78, 0.66)
	bone_mat.roughness = 0.92
	bone_mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

	var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))

	# 3 chunky roasted meat legs on bone + 3 gnawed bare bones
	var meat_offsets := [
		Vector2(0.88, -0.35),
		Vector2(-0.92, 0.25),
		Vector2(0.75, 0.68),
	]
	for i in range(meat_offsets.size()):
		var off: Vector2 = meat_offsets[i]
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
		cap.rings = 3
		meat_m.mesh = cap
		meat_m.material_override = meat_mat if i != 1 else char_mat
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

		for sx in [-0.27, 0.27]:
			var knob := MeshInstance3D.new()
			var sph := SphereMesh.new()
			sph.radius = 0.052
			sph.height = 0.095
			sph.radial_segments = 6
			sph.rings = 4
			knob.mesh = sph
			knob.material_override = bone_mat
			knob.position = Vector3(sx, 0.0, 0.0)
			haunch.add_child(knob)

	var bone_offsets := [
		Vector2(-0.78, -0.58),
		Vector2(1.18, 0.14),
		Vector2(-1.12, 0.72),
	]
	for i in range(bone_offsets.size()):
		var off: Vector2 = bone_offsets[i]
		var wp: Vector3 = center + right * off.x + fwd * off.y
		wp.y = _ground_y(wp.x, wp.z, center.y) + 0.045
		var bnode := Node3D.new()
		bnode.position = wp
		bnode.rotation = Vector3(0.0, yaw + 0.55 + float(i) * 1.4, 0.0)
		stage_root.add_child(bnode)

		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.025
		cyl.bottom_radius = 0.030
		cyl.height = 0.44
		cyl.radial_segments = 6
		var bm := MeshInstance3D.new()
		bm.mesh = cyl
		bm.material_override = bone_mat
		bm.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		bnode.add_child(bm)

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


func _spawn_vfx_burst(pos: Vector3, col: Color, amount: int = 24, speed_hi: float = 5.2, sz: float = 0.11) -> void:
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


func _build_trailer_stage() -> void:
	stage_root = Node3D.new()
	stage_root.name = "TrailerStage"
	main.add_child(stage_root)

	trailer_cam = Camera3D.new()
	trailer_cam.name = "TrailerCamera"
	trailer_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	trailer_cam.fov = 52.0
	trailer_cam.near = 0.12
	trailer_cam.far = 2600.0
	stage_root.add_child(trailer_cam)
	trailer_cam.current = true

	# 1. Stage Coordinates (guaranteed clear of all village huts, bonfire pyre & NW palisade!)
	fire_pos = Vector3(110.0, _ground_y(110.0, 70.0, 27.0), 70.0)
	# Wide-open southern plaza inside Kargor Village (clear of bonfire at 110,70 and huts!)
	mat_pos = _clear_pt(Vector2(114.6, 76.4), fire_pos.y, 1.8)
	# Mat faces S-SW toward open South Village Gate so Victim & Kravn walk in with ZERO bonfire blocking!
	mat_yaw = atan2(-0.34, 0.94)
	# Wide-open sunlit meadow outside the South Village Gate (zero palisade stakes, huts visible behind!)
	battle_pos = _clear_pt(Vector2(110.0, 102.0), fire_pos.y, 3.6)

	var spawn_x: float = float(main.get("SPAWN_X")) if main.get("SPAWN_X") != null else -278.8
	var spawn_z: float = float(main.get("SPAWN_Z")) if main.get("SPAWN_Z") != null else 59.3
	var spawn_y: float = float(main.get("spawn_cave_y")) if main.get("spawn_cave_y") != null else _ground_y(spawn_x, spawn_z, 55.6)
	var sfwd2: Vector2 = main.get("SPAWN_FWD_XZ") if main.get("SPAWN_FWD_XZ") != null else Vector2(0.9778, -0.2095)
	sfwd2 = sfwd2.normalized()
	cave_fwd = Vector3(sfwd2.x, 0.0, sfwd2.y)
	cave_right = Vector3(-sfwd2.y, 0.0, sfwd2.x)
	cave_origin = Vector3(spawn_x, spawn_y, spawn_z)
	cave_yaw = atan2(cave_fwd.x, cave_fwd.z)

	# Soft warm firelight bounce near the sleeping mat so the protagonist reads richly!
	village_fill_light = OmniLight3D.new()
	village_fill_light.position = mat_pos + Vector3(0.0, 2.2, 0.0) + Vector3(sin(mat_yaw), 0.0, cos(mat_yaw)) * 2.0
	village_fill_light.light_color = Color(1.0, 0.72, 0.42)
	village_fill_light.light_energy = 1.65
	village_fill_light.omni_range = 12.0
	village_fill_light.shadow_enabled = false
	stage_root.add_child(village_fill_light)

	# 2. Sleeping Mat + Roasted Meat Feast + Knife beside Mat
	if ResourceLoader.exists(MAT_GLB):
		var mps := load(MAT_GLB) as PackedScene
		if mps != null:
			var mat_inst := mps.instantiate() as Node3D
			mat_inst.position = mat_pos + Vector3(0.0, 0.02, 0.0)
			mat_inst.rotation.y = mat_yaw
			mat_inst.scale = Vector3.ONE * 1.24
			stage_root.add_child(mat_inst)
			_apply_ps1_mats(mat_inst)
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

	# 3. Protagonist Actor (starts lying cleanly ON TOP of the 0.115m thick sleeping mat!)
	hero_actor = _spawn_humanoid(
		"Trailer_Hero", PLAYER_GLB,
		mat_pos + Vector3(0.0, 0.125, 0.0), mat_yaw, 1.0, KNIFE_GLB, false, false
	)
	hero_hand_knife = hero_actor.get("weapon", null) as Node3D
	if hero_hand_knife != null:
		hero_hand_knife.visible = false
	_play_anim(hero_actor, "Sleep_CrossLegged", 0.0, 1.0, true)

	# 4. Act 2 Battle: Sabertooth Tiger (1.45x apex) + 3 Krok Spear Warriors!
	var s_holder := Node3D.new()
	s_holder.name = "Trailer_Sabertooth"
	s_holder.position = battle_pos
	s_holder.rotation.y = atan2(mat_pos.x - battle_pos.x, mat_pos.z - battle_pos.z)
	s_holder.scale = Vector3.ONE * 1.45
	stage_root.add_child(s_holder)
	if ResourceLoader.exists(SABER_GLB):
		var sps := load(SABER_GLB) as PackedScene
		if sps != null:
			var s_inst := sps.instantiate() as Node3D
			s_holder.add_child(s_inst)
			_apply_ps1_mats(s_inst)
			var sap := _find_first_type(s_inst, "AnimationPlayer") as AnimationPlayer
			if sap != null:
				for ln in ["Idle", "Walk", "Run"]:
					if sap.has_animation(ln):
						sap.get_animation(ln).loop_mode = Animation.LOOP_LINEAR
				for on in ["Attack", "Pounce_Neck", "Mount_Bite", "Death"]:
					if sap.has_animation(on):
						sap.get_animation(on).loop_mode = Animation.LOOP_NONE
			saber_actor = {"root": s_holder, "ap": sap, "cur_anim": ""}
			_play_anim(saber_actor, "Idle", 0.0, 1.0, true)

	battle_warriors.clear()
	var w_angles := [-0.55, 0.55, 1.95]
	var w_dists := [3.65, 3.85, 4.10]
	for i in range(3):
		var ang: float = w_angles[i]
		var wx: float = battle_pos.x + cos(ang) * w_dists[i]
		var wz: float = battle_pos.z + sin(ang) * w_dists[i]
		var wp := Vector3(wx, _ground_y(wx, wz, battle_pos.y), wz)
		var wyaw: float = atan2(battle_pos.x - wx, battle_pos.z - wz)
		var wa := _spawn_humanoid("Trailer_BattleWarrior_%d" % i, WARRIOR_GLB, wp, wyaw, 1.0, SPEAR_GLB, false, false)
		_play_anim(wa, "Spear_Idle", 0.0, 1.0, true)
		battle_warriors.append(wa)

	# 5. Act 3 Furious Tribesman (Victim) — sprints straight in from open South Gate meadow!
	var v_start := _clear_pt(Vector2(mat_pos.x + mat_fwd.x * 8.2, mat_pos.z + mat_fwd.z * 8.2), mat_pos.y, 1.2)
	var v_yaw: float = atan2(mat_pos.x - v_start.x, mat_pos.z - v_start.z)
	victim_actor = _spawn_humanoid("Trailer_Victim", WARRIOR_GLB, v_start, v_yaw, 1.0, "", false, false)
	(victim_actor["root"] as Node3D).visible = false

	# 6. Act 4 Warlord Kravn (1200 HP Boss — 1.44x Tanker w/ Crimson Warlord Tint + Heavy Club + Back Spear!)
	var b_start := _clear_pt(Vector2(mat_pos.x + mat_fwd.x * 9.6 - mat_right.x * 1.1, mat_pos.z + mat_fwd.z * 9.6 - mat_right.z * 1.1), mat_pos.y, 1.4)
	var b_yaw: float = atan2(mat_pos.x - b_start.x, mat_pos.z - b_start.z)
	boss_actor = _spawn_humanoid("Trailer_Boss_Kravn", TANKER_GLB, b_start, b_yaw, 1.44, CLUB_GLB, true, true)
	(boss_actor["root"] as Node3D).visible = false

	# Warm cave interior amber bounce light for dramatic Act 5 exile rim-lighting
	var cave_rim := OmniLight3D.new()
	cave_rim.position = cave_origin + cave_fwd * 0.6 - cave_right * 0.4 + Vector3(0.0, 2.05, 0.0)
	cave_rim.light_color = Color(1.0, 0.68, 0.34)
	cave_rim.light_energy = 3.8
	cave_rim.omni_range = 14.0
	cave_rim.shadow_enabled = false
	stage_root.add_child(cave_rim)

	# 2 Escort Krok Guards who rush in at Kravn's exile command
	escort_guards.clear()
	for si in [-1.0, 1.0]:
		var g_pos := _clear_pt(Vector2(mat_pos.x + mat_fwd.x * 6.8 + mat_right.x * (si * 3.6), mat_pos.z + mat_fwd.z * 6.8 + mat_right.z * (si * 3.6)), mat_pos.y, 1.2)
		var g_yaw: float = atan2(mat_pos.x - g_pos.x, mat_pos.z - g_pos.z)
		var ga := _spawn_humanoid("Trailer_Escort_%d" % int(si + 2), WARRIOR_GLB, g_pos, g_yaw, 1.0, SPEAR_GLB, false, false)
		(ga["root"] as Node3D).visible = false
		escort_guards.append(ga)

	# 7. Act 5 Mountain Cave Guards (escort hero IN from trail -> march back OUT to exact gameplay posts!)
	cave_guards.clear()
	var cg_specs := [
		[
			cave_origin + cave_fwd * 8.2 + cave_right * 0.95,
			cave_origin + cave_fwd * 2.1 + cave_right * 0.85,
			cave_origin + cave_fwd * 7.8 + cave_right * 1.10,
		],
		[
			cave_origin + cave_fwd * 9.3 - cave_right * 0.95,
			cave_origin + cave_fwd * 3.1 - cave_right * 0.95,
			cave_origin + cave_fwd * 14.5 - cave_right * 2.10,
		],
	]
	for i in range(cg_specs.size()):
		var p_in0: Vector3 = cg_specs[i][0]
		p_in0.y = _ground_y(p_in0.x, p_in0.z, cave_origin.y) + 0.04
		var p_mid: Vector3 = cg_specs[i][1]
		p_mid.y = _ground_y(p_mid.x, p_mid.z, cave_origin.y) + 0.04
		var p_out: Vector3 = cg_specs[i][2]
		p_out.y = _ground_y(p_out.x, p_out.z, cave_origin.y) + 0.04
		var cg := _spawn_humanoid("Trailer_CaveGuard_%d" % i, WARRIOR_GLB, p_in0, cave_yaw + PI, 1.0, SPEAR_GLB, false, false)
		(cg["root"] as Node3D).visible = false
		cg["trail_pos"] = p_in0
		cg["mouth_pos"] = p_mid
		cg["watch_pos"] = p_out
		if i == 0:
			_attach_guard_torch(cg["root"] as Node3D)
		cave_guards.append(cg)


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
	ba.name = "TrailerGuardTorchSocket"
	ba.bone_name = bname
	ba.override_pose = false
	skel.add_child(ba)

	var torch_root := Node3D.new()
	torch_root.position = Vector3(0.0, 0.06, 0.02)
	torch_root.rotation_degrees = Vector3(12.0, 0.0, -8.0)
	ba.add_child(torch_root)

	# Matte wooden torch shaft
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

	# Glowing volumetric fire cluster (uses demo_main animated fire shader if available!)
	var flame := MeshInstance3D.new()
	if main != null and main.has_method("_build_flame_cluster_mesh") and main.has_method("_make_animated_fire_shader_mat"):
		flame.mesh = main.call("_build_flame_cluster_mesh", 0.30, 0.44) as Mesh
		flame.material_override = main.call("_make_animated_fire_shader_mat", 1.3, 2.8, 2.15) as Material
		flame.position = Vector3(0.0, 0.56, 0.0)
	else:
		var sph := SphereMesh.new()
		sph.radius = 0.12
		sph.height = 0.26
		flame.mesh = sph
		var fmat := StandardMaterial3D.new()
		fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		fmat.albedo_color = Color(1.0, 0.62, 0.16)
		flame.material_override = fmat
		flame.position = Vector3(0.0, 0.64, 0.0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	torch_root.add_child(flame)

	# Warm bright torchlight illuminating protagonist & both escort guards clearly inside the cave!
	var tl := OmniLight3D.new()
	tl.position = Vector3(0.0, 0.78, 0.0)
	tl.light_color = Color(1.0, 0.58, 0.20)
	tl.light_energy = 4.6
	tl.omni_range = 15.0
	tl.shadow_enabled = false
	torch_root.add_child(tl)


# ==============================================================================
# REAL-TIME 6-ACT TIMELINE DRIVER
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
	if not playing or trailer_cam == null:
		return

	elapsed += delta
	if elapsed >= TRAILER_DURATION:
		stop_trailer(false)
		return

	# Update slow-mo timer (affects Hero/Victim impact frame without distorting audio timeline!)
	if slowmo_timer > 0.0:
		slowmo_timer = maxf(0.0, slowmo_timer - delta)
		if slowmo_timer <= 0.0:
			var hap: AnimationPlayer = hero_actor.get("ap", null)
			if hap != null:
				hap.speed_scale = 1.0

	_apply_act_state(elapsed, delta)

	# Apply deterministic camera shake
	var shake_off := Vector3.ZERO
	if shake_mag > 0.002:
		shake_mag = maxf(0.0, shake_mag - shake_decay * delta)
		shake_off = Vector3(
			sin(elapsed * 58.0) * shake_mag,
			cos(elapsed * 71.0) * shake_mag * 0.85,
			sin(elapsed * 43.0 + 1.4) * shake_mag * 0.5
		)
	trailer_cam.global_position = cam_base_pos + shake_off
	if cam_base_look.distance_squared_to(trailer_cam.global_position) > 0.01:
		trailer_cam.look_at(cam_base_look, Vector3.UP)

	# Keep biome atmosphere, sunlight, campfire crackle & layered ambience synced to camera!
	if main != null and main.has_method("_update_biome_atmosphere"):
		main.call("_update_biome_atmosphere", trailer_cam.global_position, delta)
	var night_f: float = float(main.get("cur_night_factor")) if main != null else 0.0
	var near_fire: bool = (elapsed < 27.8)
	AudioManager.set_music_state(cur_music_target)
	AudioManager.update_environment_audio(
		delta,
		night_f,
		cur_glacier_wind,
		false,
		false,
		0.0,
		fire_pos if near_fire else (cave_origin - cave_fwd * 1.8),
		near_fire
	)


func _apply_act_state(t: float, _delta: float) -> void:
	var mat_fwd := Vector3(sin(mat_yaw), 0.0, cos(mat_yaw))
	var mat_right := Vector3(cos(mat_yaw), 0.0, -sin(mat_yaw))
	var hero_root: Node3D = hero_actor["root"]
	var victim_root: Node3D = victim_actor["root"]
	var boss_root: Node3D = boss_actor["root"]

	# Default overlay state
	var fade_a: float = 0.0
	if t < 0.75:
		fade_a = 1.0 - _smooth(t, 0.0, 0.75)

	# ==========================================================================
	# ACT 1 (0.0 - 5.6s): Kargor Village Morning — Lazy Glutton Sleeping Cross-Legged
	# ==========================================================================
	if t < 5.6:
		cur_music_target = "explore"
		cur_glacier_wind = false
		_play_anim(hero_actor, "Sleep_CrossLegged", 0.0, 0.95)
		hero_root.position = mat_pos + Vector3(0.0, 0.125, 0.0)
		hero_root.rotation.y = mat_yaw

		if t < 2.2:
			# Snappy crane establishing shot over Kargor Village bonfire down toward sleeping mat
			var u: float = _smooth(t, 0.0, 2.2)
			var p_start := fire_pos + Vector3(-4.5, 5.4, 8.2)
			var p_end := mat_pos + mat_right * 3.1 + mat_fwd * 2.3 + Vector3(0.0, 2.15, 0.0)
			cam_base_pos = p_start.lerp(p_end, u)
			cam_base_look = fire_pos.lerp(mat_pos + Vector3(0.0, 0.35, 0.0), u)
			trailer_cam.fov = lerpf(56.0, 48.0, u)
		else:
			# Intimate 3/4 orbit showcasing hands behind head, crossed wagging leg & roasted meat!
			var u: float = _smooth(t, 2.2, 5.6)
			var ang: float = lerpf(0.72, -0.52, u)
			var dist: float = lerpf(3.15, 2.50, u)
			var h: float = lerpf(1.55, 1.15, u)
			var off_dir := (mat_right * cos(ang) + mat_fwd * sin(ang)).normalized()
			cam_base_pos = mat_pos + off_dir * dist + Vector3(0.0, h, 0.0)
			cam_base_look = mat_pos + Vector3(0.0, 0.32, 0.0)
			trailer_cam.fov = lerpf(48.0, 42.0, u)

	# ==========================================================================
	# ACT 2 (5.6 - 13.0s): Tribe vs. Sabertooth Tiger + Comedic Contrast Cut
	# ==========================================================================
	elif t < 13.0:
		cur_music_target = "combat"
		cur_glacier_wind = false
		if _once("act2_start"):
			AudioManager.play_sfx_2d("wildlife/saber_roar", 1.0, 0.04, 0.0)
			AudioManager.play_sfx_2d("enemies/udam_alert_call", -2.0, 0.05, 0.0)

		# Animate Sabertooth & 3 Krok warriors dynamically exchanging blows!
		var s_root: Node3D = saber_actor["root"]
		var target_w_idx: int = 0 if t < 7.6 else (1 if t < 9.5 else 2)
		var target_w: Node3D = battle_warriors[target_w_idx]["root"]
		var to_w := target_w.position - battle_pos
		to_w.y = 0.0
		var s_yaw: float = atan2(to_w.x, to_w.z)
		s_root.rotation.y = lerp_angle(s_root.rotation.y, s_yaw, 0.14)

		if t < 7.4:
			if _once("a2_saber_atk1"):
				_play_anim(saber_actor, "Pounce_Neck", 0.08, 1.08, true)
				_play_anim(battle_warriors[0], "Spear_Thrust", 0.08, 1.12, true)
				_play_anim(battle_warriors[1], "Spear_Run", 0.1, 1.05)
				_play_anim(battle_warriors[2], "Spear_Throw", 0.1, 1.05, true)
				AudioManager.play_sfx_2d("combat/swing_spear", -1.5, 0.08, 0.0)
			var lunge: float = sin(_smooth(t, 5.9, 7.2) * PI) * 1.15
			s_root.position = battle_pos + to_w.normalized() * lunge
			s_root.position.y = _ground_y(s_root.position.x, s_root.position.z, battle_pos.y)
		elif t < 9.4:
			if _once("a2_clash2"):
				_play_anim(saber_actor, "Attack", 0.08, 1.18, true)
				_play_anim(battle_warriors[0], "Hit_React", 0.05, 1.0, true)
				_play_anim(battle_warriors[1], "Spear_Thrust", 0.06, 1.15, true)
				_play_anim(battle_warriors[2], "Spear_Thrust", 0.08, 1.08, true)
				AudioManager.play_sfx_2d("combat/hit_flesh", 0.0, 0.06, 0.0)
				AudioManager.play_sfx_2d("wildlife/saber_roar", 0.5, 0.08, 0.0)
				_spawn_vfx_burst(battle_pos + Vector3(0.0, 1.1, 0.0), Color(0.54, 0.03, 0.03), 28, 4.6, 0.055)
				shake_mag = 0.18
			var lunge2: float = sin(_smooth(t, 7.6, 9.1) * PI) * 1.05
			s_root.position = battle_pos + to_w.normalized() * lunge2
			s_root.position.y = _ground_y(s_root.position.x, s_root.position.z, battle_pos.y)
		else:
			if _once("a2_clash3"):
				_play_anim(saber_actor, "Pounce_Neck", 0.08, 1.05, true)
				_play_anim(battle_warriors[0], "Spear_Thrust", 0.08, 1.1, true)
				_play_anim(battle_warriors[1], "Spear_Throw", 0.08, 1.05, true)
				_play_anim(battle_warriors[2], "Hit_React", 0.05, 1.0, true)
				AudioManager.play_sfx_2d("combat/swing_spear", -1.0, 0.08, 0.0)
				AudioManager.play_sfx_2d("combat/hit_flesh", -0.5, 0.08, 0.0)
				_spawn_vfx_burst(target_w.position + Vector3(0.0, 1.15, 0.0), Color(0.54, 0.03, 0.03), 24, 4.4, 0.055)
				shake_mag = 0.14
			s_root.position = battle_pos

		if t < 10.9:
			# Wide-open sunlit meadow orbit facing NORTH so village huts & mountains frame the battle!
			var u: float = _smooth(t, 5.6, 10.9)
			var cam_ang: float = lerpf(0.75, 2.35, u)
			var r: float = lerpf(8.8, 6.8, u)
			var cx: float = battle_pos.x + cos(cam_ang) * r
			var cz: float = battle_pos.z + sin(cam_ang) * r
			cam_base_pos = Vector3(cx, _ground_y(cx, cz, battle_pos.y) + lerpf(2.35, 1.65, u), cz)
			cam_base_look = battle_pos + Vector3(0.0, 1.10, 0.0)
			trailer_cam.fov = lerpf(50.0, 46.0, u)
		else:
			# COMEDIC CONTRAST CUT: Snaps back to Protagonist STILL calmly sleeping cross-legged!
			var u: float = _smooth(t, 10.9, 13.0)
			_play_anim(hero_actor, "Sleep_CrossLegged", 0.0, 0.95)
			cam_base_pos = mat_pos - mat_right * lerpf(2.35, 1.95, u) + mat_fwd * 0.55 + Vector3(0.0, 0.92, 0.0)
			cam_base_look = mat_pos + Vector3(0.0, 0.28, 0.0)
			trailer_cam.fov = 40.0

	# ==========================================================================
	# ACT 3 (13.0 - 21.4s): Angry Scolding -> Furious Wake-Up -> Knife Murder!
	# ==========================================================================
	elif t < 21.4:
		cur_glacier_wind = false
		victim_root.visible = true
		var v_start := _clear_pt(Vector2(mat_pos.x + mat_fwd.x * 8.4, mat_pos.z + mat_fwd.z * 8.4), mat_pos.y, 1.2)
		var v_stop := mat_pos + mat_fwd * 1.95
		v_stop.y = _ground_y(v_stop.x, v_stop.z, mat_pos.y) + 0.04
		var v_face_hero: float = atan2(mat_pos.x - v_stop.x, mat_pos.z - v_stop.z)
		var hero_face_v: float = atan2(v_stop.x - mat_pos.x, v_stop.z - mat_pos.z)

		if t < 14.3:
			# Furious tribesman charges straight in through open South Gate plaza to the sleeping mat!
			cur_music_target = "combat"
			var u: float = _smooth(t, 13.0, 14.3)
			var vp := v_start.lerp(v_stop, u)
			vp.y = _ground_y(vp.x, vp.z, mat_pos.y) + 0.04
			victim_root.position = vp
			victim_root.rotation.y = v_face_hero
			_play_anim(victim_actor, "Trailer_Run", 0.08, 1.38)
			if _once("a3_step1"): AudioManager.play_sfx_2d("player/step_grass", -2.0, 0.08, 0.0)
			if t > 13.45 and _once("a3_step2"): AudioManager.play_sfx_2d("player/step_grass", -1.5, 0.08, 0.0)
			if t > 13.90 and _once("a3_step3"): AudioManager.play_sfx_2d("player/step_grass", -1.0, 0.08, 0.0)

			# Low shot from past the sleeper's side seeing angry tribesman storm straight toward us!
			cam_base_pos = mat_pos - mat_fwd * 1.65 - mat_right * 1.95 + Vector3(0.0, 1.15, 0.0)
			cam_base_look = vp + Vector3(0.0, 1.15, 0.0)
			trailer_cam.fov = 46.0

		elif t < 16.8:
			# Victim leans down pointing & yelling at the lazy sleeper!
			cur_music_target = "combat"
			victim_root.position = v_stop
			victim_root.rotation.y = v_face_hero
			_play_anim(victim_actor, "Scold_Yell", 0.10, 1.18)
			if _once("a3_scold1"):
				AudioManager.play_sfx_2d("enemies/speak", 5.5, 0.03, 0.0)

			var u: float = _smooth(t, 14.3, 16.8)
			cam_base_pos = mat_pos + mat_right * lerpf(2.65, 2.05, u) + mat_fwd * 0.72 + Vector3(0.0, 1.18, 0.0)
			cam_base_look = mat_pos.lerp(v_stop, 0.45) + Vector3(0.0, 0.92, 0.0)
			trailer_cam.fov = lerpf(44.0, 38.0, u)

		elif t < 18.0:
			# Protagonist snaps furious, leaps onto his feet cleanly ON TOP of the mat & grabs his Stone Knife!
			cur_music_target = "combat"
			victim_root.position = v_stop
			victim_root.rotation.y = v_face_hero
			_play_anim(victim_actor, "Scold_Yell", 0.10, 1.05)

			var u: float = _smooth(t, 16.8, 18.0)
			hero_root.position = mat_pos + Vector3(0.0, 0.125, 0.0)
			hero_root.rotation.y = hero_face_v
			if _once("a3_wake"):
				_play_anim(hero_actor, "Wake_Furious", 0.08, 1.12, true)
				AudioManager.play_sfx_2d("combat/swing_knife", -1.5, 0.05, 0.0)
			if t > 17.40 and _once("a3_grab_knife"):
				if hero_hand_knife != null:
					hero_hand_knife.visible = true
				if mat_ground_knife != null:
					mat_ground_knife.visible = false

			cam_base_pos = mat_pos + mat_right * 1.90 + mat_fwd * 1.10 + Vector3(0.0, 1.25, 0.0)
			cam_base_look = mat_pos + Vector3(0.0, 1.12, 0.0)
			trailer_cam.fov = lerpf(42.0, 36.0, u)

		else:
			# MURDER STAB: Steps cleanly ON TOP of the mat edge -> off onto bare dirt (zero sunken feet!)
			var step_in: float = _smooth(t, 18.0, 18.42)
			var stab_end := mat_pos + mat_fwd * 1.48
			var h_pos := mat_pos.lerp(stab_end, step_in)
			var dist_from_mat: float = Vector2(h_pos.x - mat_pos.x, h_pos.z - mat_pos.z).length()
			var mat_lift: float = lerpf(0.14, 0.04, _smooth(dist_from_mat, 1.25, 1.45))
			h_pos.y = _ground_y(h_pos.x, h_pos.z, mat_pos.y) + mat_lift
			hero_root.position = h_pos
			hero_root.rotation.y = hero_face_v
			victim_root.rotation.y = v_face_hero

			if _once("a3_stab_start"):
				_play_anim(hero_actor, "Knife_Murder_Stab", 0.05, 1.05, true)
				AudioManager.play_sfx_2d("combat/swing_knife", 0.5, 0.04, 0.0)

			if t >= 18.38 and _once("a3_stab_impact"):
				# Shocking impact! Slow-mo + fine crimson blood spray + MUSIC CUTS DEAD TO SILENCE!
				cur_music_target = "silent"
				slowmo_timer = 0.42
				var hap: AnimationPlayer = hero_actor.get("ap", null)
				if hap != null:
					hap.speed_scale = 0.22
				AudioManager.play_sfx_2d("combat/takedown_stab", 2.5, 0.02, 0.0)
				AudioManager.play_sfx_2d("combat/hit_headshot", 1.5, 0.03, 0.0)
				_spawn_vfx_burst(v_stop + Vector3(0.0, 1.14, 0.0), Color(0.52, 0.025, 0.025), 42, 4.8, 0.045)
				_play_anim(victim_actor, "Hit_React", 0.03, 0.85, true)
				shake_mag = 0.26

			if t >= 18.95 and _once("a3_victim_death"):
				_play_anim(victim_actor, "Death", 0.08, 0.92, true)
				AudioManager.play_sfx_2d("combat/hit_flesh", -1.5, 0.04, 0.0)
				AudioManager.play_sfx_2d("player/player_hurt", 0.0, 0.05, 0.0)

			if t >= 19.95 and _once("a3_hero_idle_after"):
				_play_anim(hero_actor, "Idle", 0.20, 0.85)

			var recoil_u: float = _smooth(t, 18.6, 19.6)
			var vp_dead := v_stop + (v_stop - mat_pos).normalized() * (0.45 * recoil_u)
			vp_dead.y = _ground_y(vp_dead.x, vp_dead.z, mat_pos.y) + 0.04
			victim_root.position = vp_dead

			# Tight brutal side-angle pulling slowly back into eerie dead silence
			var pull: float = _smooth(t, 18.0, 21.4)
			cam_base_pos = mat_pos + mat_right * lerpf(2.05, 3.25, pull) + mat_fwd * lerpf(0.85, 1.35, pull) + Vector3(0.0, lerpf(1.22, 1.48, pull), 0.0)
			cam_base_look = h_pos.lerp(vp_dead, 0.55) + Vector3(0.0, lerpf(1.12, 0.65, pull), 0.0)
			trailer_cam.fov = lerpf(36.0, 44.0, pull)

	# ==========================================================================
	# ACT 4 (21.4 - 27.8s): Warlord Kravn (1200 HP Boss) — Deep Voice Exile Decree!
	# ==========================================================================
	elif t < 27.8:
		cur_glacier_wind = false
		boss_root.visible = true
		victim_root.visible = true
		var v_stop := mat_pos + mat_fwd * 2.00
		v_stop.y = _ground_y(v_stop.x, v_stop.z, mat_pos.y) + 0.04
		victim_root.position = v_stop

		var b_start := _clear_pt(Vector2(mat_pos.x + mat_fwd.x * 9.6 - mat_right.x * 1.1, mat_pos.z + mat_fwd.z * 9.6 - mat_right.z * 1.1), mat_pos.y, 1.4)
		var b_stop := mat_pos + mat_fwd * 4.25 - mat_right * 0.45
		b_stop.y = _ground_y(b_stop.x, b_stop.z, mat_pos.y) + 0.04
		var b_yaw: float = atan2(mat_pos.x - b_stop.x, mat_pos.z - b_stop.z)

		# Hero stands cleanly on bare village dirt past the mat edge (zero sunken feet!)
		var h_stand := mat_pos + mat_fwd * 1.52 - mat_right * 0.12
		h_stand.y = _ground_y(h_stand.x, h_stand.z, mat_pos.y) + 0.04
		hero_root.position = h_stand
		hero_root.rotation.y = atan2(b_stop.x - h_stand.x, b_stop.z - h_stand.z)
		_play_anim(hero_actor, "Idle", 0.2, 0.9)

		if t < 23.6:
			# Low-angle imposing entrance of Warlord Kravn WITH 2 Spear Guards walking steadily behind him from afar!
			cur_music_target = "silent"
			var u: float = _smooth(t, 21.4, 23.6)
			var bp := b_start.lerp(b_stop, u)
			bp.y = _ground_y(bp.x, bp.z, mat_pos.y) + 0.04
			boss_root.position = bp
			boss_root.rotation.y = b_yaw
			_play_anim(boss_actor, "Club_Walk", 0.12, 0.96)
			if _once("a4_step1"): AudioManager.play_sfx_2d("player/step_grass", 0.0, 0.04, 0.0)
			if t > 22.2 and _once("a4_step2"): AudioManager.play_sfx_2d("player/step_grass", 0.5, 0.04, 0.0)
			if t > 23.0 and _once("a4_step3"): AudioManager.play_sfx_2d("player/step_grass", 1.0, 0.04, 0.0)

			for i in range(escort_guards.size()):
				var ga: Dictionary = escort_guards[i]
				var gr: Node3D = ga["root"]
				gr.visible = true
				var si: float = -1.0 if i == 0 else 1.0
				var p_far := b_start + mat_fwd * 3.0 + mat_right * (si * 2.45)
				var p_hold := b_stop + mat_fwd * 1.55 + mat_right * (si * 2.05)
				var gp := p_far.lerp(p_hold, u)
				gp.y = _ground_y(gp.x, gp.z, mat_pos.y) + 0.04
				gr.position = gp
				gr.rotation.y = atan2(h_stand.x - gp.x, h_stand.z - gp.z)
				_play_anim(ga, "Trailer_Spear_Walk" if u < 0.96 else "Spear_Idle", 0.12, 1.08)

			cam_base_pos = h_stand - mat_right * 2.25 - mat_fwd * 1.35 + Vector3(0.0, 1.18, 0.0)
			cam_base_look = bp + Vector3(0.0, 1.80, 0.0)
			trailer_cam.fov = lerpf(48.0, 44.0, u)

		else:
			# BOSS THEME SLAMS IN — Kravn decrees exile with DEEP WARLORD VOICE (speak_chief.wav)!
			cur_music_target = "boss"
			boss_root.position = b_stop
			boss_root.rotation.y = b_yaw
			if _once("a4_command"):
				_play_anim(boss_actor, "Chief_Command_Exile", 0.14, 1.08, true)
			if t >= 24.25 and _once("a4_roar_cmd"):
				AudioManager.play_sfx_2d("enemies/speak_chief", 4.5, 0.02, 0.0)

			var gu: float = _smooth(t, 24.45, 27.15)
			for i in range(escort_guards.size()):
				var ga: Dictionary = escort_guards[i]
				var gr: Node3D = ga["root"]
				gr.visible = true
				var si: float = -1.0 if i == 0 else 1.0
				var p_hold := b_stop + mat_fwd * 1.55 + mat_right * (si * 2.05)
				var p1 := h_stand + mat_right * (si * 0.95) + mat_fwd * 0.35
				var gp := p_hold.lerp(p1, gu)
				gp.y = _ground_y(gp.x, gp.z, mat_pos.y) + 0.04
				gr.position = gp
				gr.rotation.y = atan2(h_stand.x - gp.x, h_stand.z - gp.z)
				if gu <= 0.02 or gu >= 0.95:
					_play_anim(ga, "Spear_Idle", 0.12, 1.0)
				else:
					_play_anim(ga, "Trailer_Spear_Walk", 0.10, 1.48)

			var u: float = _smooth(t, 23.6, 27.2)
			cam_base_pos = b_stop - mat_fwd * lerpf(4.35, 5.20, u) - mat_right * lerpf(1.95, 2.55, u) + Vector3(0.0, lerpf(1.38, 1.85, u), 0.0)
			cam_base_look = b_stop.lerp(h_stand, u * 0.42) + Vector3(0.0, 1.82, 0.0)
			trailer_cam.fov = lerpf(46.0, 52.0, u)

			if t > 27.15:
				fade_a = _smooth(t, 27.15, 27.75)

	# ==========================================================================
	# ACT 5 (27.8 - 35.0s): Torch-Lit Escort Walk INTO Cave -> 2 Guards Step Out to Watch!
	# ==========================================================================
	elif t < 35.0:
		cur_music_target = "boss"
		cur_glacier_wind = true
		if _once("a5_cave_setup"):
			if main != null:
				main.set("time_of_day", 16.85)  # Clear golden-blue late afternoon so cave escort reads crisply!
			victim_root.visible = false
			boss_root.visible = false
			for ga in escort_guards:
				(ga["root"] as Node3D).visible = false
			if hero_hand_knife != null:
				hero_hand_knife.visible = false

		if t < 28.45:
			fade_a = 1.0 - _smooth(t, 27.8, 28.45)

		var h_trail_start := cave_origin + cave_fwd * 6.4
		var h_cave_inside := cave_origin - cave_fwd * 0.45

		if t < 31.2:
			# PHASE 5A: Torch-lit escort march UP the trail straight into the rocky cave mouth!
			var walk_u: float = _smooth(t, 27.8, 31.0)
			var hp := h_trail_start.lerp(h_cave_inside, walk_u)
			hp.y = _ground_y(hp.x, hp.z, cave_origin.y) + 0.04
			hero_root.position = hp
			hero_root.rotation.y = cave_yaw + PI
			_play_anim(hero_actor, "Walk" if walk_u < 0.96 else "Idle", 0.12, 1.02)

			if t > 28.1 and _once("a5_step1"): AudioManager.play_sfx_2d("player/step_grass", -1.5, 0.06, 0.0)
			if t > 28.9 and _once("a5_step2"): AudioManager.play_sfx_2d("player/step_grass", -1.0, 0.06, 0.0)
			if t > 29.7 and _once("a5_step3"): AudioManager.play_sfx_2d("player/step_grass", -1.0, 0.06, 0.0)
			if t > 30.5 and _once("a5_step4"): AudioManager.play_sfx_2d("player/step_grass", -1.5, 0.06, 0.0)

			for i in range(cave_guards.size()):
				var cg: Dictionary = cave_guards[i]
				var cgr: Node3D = cg["root"]
				cgr.visible = true
				var p_tr: Vector3 = cg["trail_pos"]
				var p_mo: Vector3 = cg["mouth_pos"]
				var cgp := p_tr.lerp(p_mo, walk_u)
				cgp.y = _ground_y(cgp.x, cgp.z, cave_origin.y) + 0.04
				cgr.position = cgp
				cgr.rotation.y = cave_yaw + PI
				_play_anim(cg, "Trailer_Spear_Walk" if walk_u < 0.94 else "Spear_Idle", 0.12, 1.05)

			# Unobstructed behind-the-escort mountain trail shot looking straight UP into the torch-lit cave mouth!
			var cu: float = _smooth(t, 27.8, 31.2)
			var cam_xz_pos := cave_origin + cave_fwd * lerpf(11.4, 6.2, cu) - cave_right * lerpf(1.65, 1.15, cu)
			cam_xz_pos.y = _ground_y(cam_xz_pos.x, cam_xz_pos.z, cave_origin.y) + lerpf(2.25, 1.95, cu)
			cam_base_pos = cam_xz_pos
			cam_base_look = hp.lerp(cave_origin, 0.35) + Vector3(0.0, 1.10, 0.0)
			trailer_cam.fov = lerpf(50.0, 46.0, cu)

		else:
			# PHASE 5B: Hero turns inside cave drawing his Stone Knife; 2 Guards march OUT to stand watch!
			var turn_u: float = _smooth(t, 31.2, 32.2)
			var h_pos := h_cave_inside
			h_pos.y = _ground_y(h_pos.x, h_pos.z, cave_origin.y) + 0.04
			hero_root.position = h_pos
			hero_root.rotation.y = lerp_angle(cave_yaw + PI, cave_yaw, turn_u)
			_play_anim(hero_actor, "Idle", 0.16, 0.90)

			if t >= 32.15 and _once("a5_draw_knife"):
				if hero_hand_knife != null:
					hero_hand_knife.visible = true
				AudioManager.play_sfx_2d("combat/swing_knife", -2.5, 0.05, 0.0)

			var out_u: float = _smooth(t, 31.3, 34.5)
			for i in range(cave_guards.size()):
				var cg: Dictionary = cave_guards[i]
				var cgr: Node3D = cg["root"]
				cgr.visible = true
				var p_mo: Vector3 = cg["mouth_pos"]
				var p_wa: Vector3 = cg["watch_pos"]
				var cgp := p_mo.lerp(p_wa, out_u)
				cgp.y = _ground_y(cgp.x, cgp.z, cave_origin.y) + 0.04
				cgr.position = cgp
				var watch_yaw: float = cave_yaw + (0.12 if i == 0 else -0.18)
				cgr.rotation.y = lerp_angle(cave_yaw + PI, watch_yaw, _smooth(t, 31.2, 31.8))
				_play_anim(cg, "Trailer_Spear_Walk" if out_u < 0.95 else "Spear_Idle", 0.14, 1.05)

			var cu: float = _smooth(t, 31.2, 35.0)
			cam_base_pos = h_pos - cave_fwd * lerpf(2.05, 1.45, cu) + cave_right * lerpf(1.25, 0.85, cu) + Vector3(0.0, lerpf(1.42, 1.32, cu), 0.0)
			cam_base_look = h_pos.lerp(cave_origin + cave_fwd * 9.5, lerpf(0.28, 0.58, cu)) + Vector3(0.0, 1.15, 0.0)
			trailer_cam.fov = lerpf(48.0, 44.0, cu)

	# ==========================================================================
	# ACT 6 (35.0 - 39.5s): Cave Mouth Vista Over Kargor Valley + PRIMAL SLACKER Title!
	# ==========================================================================
	else:
		cur_music_target = "explore"
		cur_glacier_wind = true
		if _once("a6_title_sting"):
			AudioManager.play_sfx_2d("ui/ui_campfire_light", -2.5, 0.04, 0.0)

		var u: float = _smooth(t, 35.0, 38.8)
		var p_in := cave_origin + cave_fwd * 1.4 + cave_right * 0.55 + Vector3(0.0, 1.65, 0.0)
		var p_out := cave_origin + cave_fwd * 8.2 + cave_right * 1.65 + Vector3(0.0, 2.35, 0.0)
		cam_base_pos = p_in.lerp(p_out, u)
		cam_base_look = cave_origin + cave_fwd * 75.0 + Vector3(0.0, -3.5, 0.0)
		trailer_cam.fov = lerpf(52.0, 60.0, u)

		var title_in: float = _smooth(t, 35.8, 36.8)
		var title_out: float = 1.0 - _smooth(t, 38.4, 39.2)
		if title_box != null:
			title_box.modulate.a = clampf(title_in * title_out, 0.0, 1.0)

		if t > 38.5:
			fade_a = _smooth(t, 38.5, 39.3)

	if fade_rect != null:
		fade_rect.color.a = clampf(fade_a, 0.0, 1.0)
