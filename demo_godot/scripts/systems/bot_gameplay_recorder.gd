extends Node

# ==============================================================================
# PRIMAL SLACKER — AUTONOMOUS AUTO-PLAYER BOT RECORDER (REAL LIVE GAMEPLAY!)
# Plays the REAL game (demo_main.gd + caveman_player.gd + live wildlife & enemy AI)
# with natural human-like mouse look, crouch/sprint movement, F-takedown, aimed
# spear throws, night fire torch, outpost bonfire capture, Boss Kravn duel, and
# giant Elder Mammoth showdown -> YOU DIED!
# Invoked ONLY when launching with `--record-bot-gameplay`.
# ==============================================================================

const WM_NONE   := 0
const WM_KNIFE  := 1
const WM_SPEAR  := 2
const WM_PEBBLE := 3
const WM_TORCH  := 4

const STANCE_STAND  := 0
const STANCE_CROUCH := 1

var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null
var hud_canvas: CanvasLayer = null

var active: bool = false
var scene_idx: int = -1
var scene_t: float = 0.0
var total_t: float = 0.0
var sub_flags: Dictionary = {}

# Current scene targets
var target_enemy: Node3D = null
var target_mob: Node3D = null
var target_mob_2: Node3D = null
var target_outpost: Node = null
var target_pos: Vector3 = Vector3.ZERO
var look_seed: float = 0.0

const SCENE_LIST := [
	{"id": "S1_CAVE_TAKEDOWN",       "dur": 4.2},
	{"id": "S2_GOAT_SPEAR_HUNT",     "dur": 4.8},
	{"id": "S3_SABERTOOTH_CLASH",    "dur": 5.0},
	{"id": "S4_NIGHT_TORCH_OUTPOST", "dur": 6.6},
	{"id": "S5_ICE_CAVE_APPROACH",   "dur": 2.4},
	{"id": "S6_BOSS_KRAVN_DUEL",     "dur": 5.8},
	{"id": "S7_ELDER_MAMMOTH_DIED",  "dur": 6.2},
]


func setup(p_main: Node3D, p_player: CharacterBody3D, p_flow: Node, p_hud: CanvasLayer) -> void:
	main = p_main
	player = p_player
	game_flow = p_flow
	hud_canvas = p_hud
	active = true
	player.set("bot_active", true)
	player.set("is_first_person", true)
	player.call("_apply_perspective")
	if hud_canvas != null:
		hud_canvas.visible = true
	# Never let window focus loss open PAUSED menu while recording!
	var gm: Node = main.get("game_menu")
	if gm != null and is_instance_valid(gm):
		gm.set_process(false)
		gm.set_process_input(false)
		gm.set_process_unhandled_input(false)
		if gm is CanvasLayer:
			(gm as CanvasLayer).visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--s7-only"):
		scene_idx = SCENE_LIST.size() - 2 # Advances straight into S7_ELDER_MAMMOTH_DIED!
	print("BOT_RECORDER_START: scenes=", SCENE_LIST.size())
	_advance_scene()


func _physics_process(delta: float) -> void:
	if not active or main == null or player == null:
		return
	total_t += delta
	scene_t += delta
	look_seed += delta

	if scene_idx < 0 or scene_idx >= SCENE_LIST.size():
		return

	var cur_id: String = String(SCENE_LIST[scene_idx]["id"])
	var cur_dur: float = float(SCENE_LIST[scene_idx]["dur"])

	match cur_id:
		"S1_CAVE_TAKEDOWN":
			_tick_s1_cave_takedown(delta)
		"S2_GOAT_SPEAR_HUNT":
			_tick_s2_goat_spear_hunt(delta)
		"S3_SABERTOOTH_CLASH":
			_tick_s3_sabertooth_clash(delta)
		"S4_NIGHT_TORCH_OUTPOST":
			_tick_s4_night_torch_outpost(delta)
		"S5_ICE_CAVE_APPROACH":
			_tick_s5_ice_cave_approach(delta)
		"S6_BOSS_KRAVN_DUEL":
			_tick_s6_boss_kravn_duel(delta)
		"S7_ELDER_MAMMOTH_DIED":
			_tick_s7_elder_mammoth_died(delta)

	if scene_t >= cur_dur:
		_advance_scene()


func _advance_scene() -> void:
	scene_idx += 1
	scene_t = 0.0
	sub_flags.clear()
	target_enemy = null
	target_mob = null
	target_mob_2 = null
	target_outpost = null

	if scene_idx >= SCENE_LIST.size():
		print("BOT_RECORDER_DONE: total_t=%.2f" % total_t)
		active = false
		player.set("bot_active", false)
		get_tree().quit()
		return

	var cur_id: String = String(SCENE_LIST[scene_idx]["id"])
	var cur_dur: float = float(SCENE_LIST[scene_idx]["dur"])
	print("BOT_SCENE: idx=%d id=%s start=%.2f dur=%.2f" % [scene_idx, cur_id, total_t, cur_dur])

	_reset_player_combat_state()

	match cur_id:
		"S1_CAVE_TAKEDOWN":
			_start_s1_cave_takedown()
		"S2_GOAT_SPEAR_HUNT":
			_start_s2_goat_spear_hunt()
		"S3_SABERTOOTH_CLASH":
			_start_s3_sabertooth_clash()
		"S4_NIGHT_TORCH_OUTPOST":
			_start_s4_night_torch_outpost()
		"S5_ICE_CAVE_APPROACH":
			_start_s5_ice_cave_approach()
		"S6_BOSS_KRAVN_DUEL":
			_start_s6_boss_kravn_duel()
		"S7_ELDER_MAMMOTH_DIED":
			_start_s7_elder_mammoth_died()


func _reset_player_combat_state() -> void:
	player.set("is_dead", false)
	player.set("is_aiming", false)
	player.set("is_skinning", false)
	player.set("is_takedown", false)
	player.set("action_locked", false)
	player.set("throw_pending", false)
	player.set("melee_hit_pending", false)
	player.set("ammo_in_hand", true)
	player.set("bot_move", Vector2.ZERO)
	player.set("bot_sprint", false)
	player.set("player_hp", 100.0)
	player.set("player_armor", 0.0)
	player.call("_set_stance", STANCE_STAND)
	player.call("_apply_perspective")
	var inv: Dictionary = player.get("inv")
	inv["knife"] = 5
	inv["spear"] = 6
	inv["torch"] = 3
	inv["stone"] = 7
	inv["meat"] = 5
	if game_flow != null and game_flow.has_method("close_campfire_rest"):
		game_flow.call("close_campfire_rest")


func _ground_y(x: float, z: float, fallback_y: float = 20.0) -> float:
	if main.has_method("sample_mob_ground"):
		var g: Dictionary = main.call("sample_mob_ground", x, z, fallback_y)
		return float(g.get("y", fallback_y))
	if main.has_method("_ground_height_at"):
		return float(main.call("_ground_height_at", x, z, fallback_y))
	return fallback_y


func _local_floor_y(x: float, z: float, ref_y: float) -> float:
	# Short-range downward raycast starting just 2.4m above ref_y (safe inside tunnels/caves — never hits roof!)
	var space := main.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, ref_y + 2.4, z), Vector3(x, ref_y - 6.0, z))
	q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return (hit["position"] as Vector3).y
	return ref_y


func _has_clear_los(from_pos: Vector3, to_pos: Vector3, ignore_node: Node3D = null) -> bool:
	var space := main.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from_pos, to_pos)
	var excl: Array[RID] = [player.get_rid()]
	if ignore_node != null and is_instance_valid(ignore_node):
		if ignore_node is CollisionObject3D:
			excl.append((ignore_node as CollisionObject3D).get_rid())
		var mb := ignore_node.get_node_or_null("MobBody")
		if mb is CollisionObject3D:
			excl.append((mb as CollisionObject3D).get_rid())
		var eb := ignore_node.get_node_or_null("EnemyBody")
		if eb is CollisionObject3D:
			excl.append((eb as CollisionObject3D).get_rid())
	q.exclude = excl
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return true
	var hpos: Vector3 = hit["position"]
	return hpos.distance_to(to_pos) < 1.35


func _find_clear_vantage(target_world: Vector3, dist: float, prefer_dir: Vector3 = Vector3(0, 0, 1), ignore_node: Node3D = null) -> Vector3:
	var base_ang: float = atan2(prefer_dir.z, prefer_dir.x)
	var offsets := [0.0, 25.0, -25.0, 50.0, -50.0, 80.0, -80.0, 115.0, -115.0, 150.0, -150.0, 180.0]
	for deg in offsets:
		var ang: float = base_ang + deg_to_rad(deg)
		var cx: float = target_world.x + cos(ang) * dist
		var cz: float = target_world.z + sin(ang) * dist
		if main.has_method("is_clear_of_world_obstacles"):
			if not bool(main.call("is_clear_of_world_obstacles", cx, cz, 1.9)):
				continue
		var gy: float = _ground_y(cx, cz, target_world.y)
		if absf(gy - target_world.y) > 4.2:
			continue
		var eye := Vector3(cx, gy + 1.55, cz)
		if _has_clear_los(eye, target_world + Vector3(0.0, 1.0, 0.0), ignore_node):
			return Vector3(cx, gy, cz)
	var fx: float = target_world.x + cos(base_ang) * dist
	var fz: float = target_world.z + sin(base_ang) * dist
	return Vector3(fx, _ground_y(fx, fz, target_world.y), fz)


func _teleport_player(pos: Vector3, yaw: float, pitch: float = -0.04, use_local_floor: bool = false) -> void:
	var gy: float = _local_floor_y(pos.x, pos.z, pos.y) if use_local_floor else _ground_y(pos.x, pos.z, pos.y)
	player.global_position = Vector3(pos.x, gy + 0.08, pos.z)
	player.velocity = Vector3.ZERO
	player.set("cam_yaw", yaw)
	player.set("cam_pitch", pitch)
	player.call("_apply_cam_rotation")
	player.reset_physics_interpolation()
	var pop: Node = main.get("population_director")
	if pop != null and pop.has_method("force_refresh_now"):
		pop.call("force_refresh_now")


func _aim_human_at(target_world: Vector3, delta: float, turn_speed: float = 6.5, proj_speed: float = 0.0, grav_mult: float = 0.58) -> float:
	var cam: Camera3D = player.get("camera")
	var eye: Vector3 = cam.global_position if cam != null else (player.global_position + Vector3(0.0, 1.55, 0.0))
	var to_t: Vector3 = target_world - eye
	var flat_dist: float = Vector2(to_t.x, to_t.z).length()
	if flat_dist < 0.05:
		return 0.0

	var aim_y: float = to_t.y
	if proj_speed > 1.0:
		var flight_t: float = flat_dist / proj_speed
		aim_y += 0.5 * (18.0 * grav_mult) * flight_t * flight_t

	var desired_yaw: float = atan2(-to_t.x, -to_t.z)
	var desired_pitch: float = clampf(atan2(aim_y, flat_dist), -0.95, 0.95)

	var sway_y: float = sin(look_seed * 2.4) * 0.007 + sin(look_seed * 5.1) * 0.003
	var sway_p: float = cos(look_seed * 2.9) * 0.005

	var cur_yaw: float = float(player.get("cam_yaw"))
	var cur_pitch: float = float(player.get("cam_pitch"))
	var next_yaw: float = lerp_angle(cur_yaw, desired_yaw + sway_y, clampf(turn_speed * delta, 0.0, 1.0))
	var next_pitch: float = lerpf(cur_pitch, desired_pitch + sway_p, clampf(turn_speed * delta, 0.0, 1.0))

	var dyaw: float = wrapf(next_yaw - cur_yaw, -PI, PI)
	var dpitch: float = next_pitch - cur_pitch
	var sway_off: Vector2 = player.get("sway_offset")
	sway_off.x = clampf(sway_off.x + dyaw * 0.45, -0.042, 0.042)
	sway_off.y = clampf(sway_off.y - dpitch * 0.45, -0.032, 0.032)
	player.set("sway_offset", sway_off)

	player.set("cam_yaw", next_yaw)
	player.set("cam_pitch", next_pitch)
	player.call("_apply_cam_rotation")

	return absf(wrapf(desired_yaw - next_yaw, -PI, PI)) + absf(desired_pitch - next_pitch)


func _walk_toward(dest_world: Vector3, sprint: bool = false, strafe_x: float = 0.0) -> float:
	var diff: Vector3 = dest_world - player.global_position
	var flat_dist: float = Vector2(diff.x, diff.z).length()
	if flat_dist < 0.25:
		player.set("bot_move", Vector2(strafe_x, 0.0))
		player.set("bot_sprint", false)
		return flat_dist
	var yaw: float = float(player.get("cam_yaw"))
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(cos(yaw), -sin(yaw))
	var dir2 := Vector2(diff.x, diff.z).normalized()
	var local_x: float = clampf(dir2.dot(right) + strafe_x, -1.0, 1.0)
	var local_z: float = clampf(-dir2.dot(fwd), -1.0, 1.0)
	player.set("bot_move", Vector2(local_x, local_z))
	player.set("bot_sprint", sprint)
	return flat_dist


func _find_live_wildlife(species_list: Array, prefer_near: Vector3 = Vector3.ZERO, min_r: float = 0.0, max_r: float = 9999.0) -> Dictionary:
	var entries: Array = main.get("wildlife_entries")
	var best: Dictionary = {}
	var best_score: float = 1e18
	for e in entries:
		var n: Node3D = e.get("node", null)
		if n == null or not is_instance_valid(n):
			continue
		if bool(n.get_meta("is_dead", false)):
			continue
		var sp: String = String(e.get("species", ""))
		if not (sp in species_list):
			continue
		var d: float = n.global_position.distance_to(prefer_near) if prefer_near != Vector3.ZERO else n.global_position.length()
		if d < min_r or d > max_r:
			continue
		var ny: float = 1.0
		if main.has_method("sample_mob_ground"):
			var ginfo: Dictionary = main.call("sample_mob_ground", n.global_position.x, n.global_position.z, n.global_position.y)
			ny = (ginfo.get("normal", Vector3.UP) as Vector3).y
		if ny < 0.88:
			continue
		var score: float = d - (ny * 40.0)
		if score < best_score:
			best_score = score
			best = e
	return best


func _ensure_mob_awake(e: Dictionary) -> void:
	if e.is_empty():
		return
	var n: Node3D = e.get("node", null)
	if n != null and is_instance_valid(n):
		n.visible = true
		e["sector_active"] = true
		var ap: AnimationPlayer = e.get("ap", null)
		if ap != null and is_instance_valid(ap):
			ap.active = true
		var mb := n.get_node_or_null("MobBody")
		if mb != null:
			for ch in mb.get_children():
				if ch is CollisionShape3D:
					(ch as CollisionShape3D).disabled = false


# ==============================================================================
# SCENE 1: REAL MOUNTAIN CAVE ESCAPE — OPEN-LOS SNEAK & F TAKEDOWN!
# ==============================================================================
func _start_s1_cave_takedown() -> void:
	main.set("time_of_day", 8.8)
	main.set("time_paused", true)
	player.call("_equip_weapon", WM_KNIFE)
	player.call("_set_stance", STANCE_CROUCH)

	var guards: Array = main.get("cave_guards")
	if not guards.is_empty() and is_instance_valid(guards[0]):
		target_enemy = guards[0] as Node3D
		if guards.size() > 1 and is_instance_valid(guards[1]):
			target_mob_2 = guards[1] as Node3D
	if target_enemy != null:
		target_enemy.visible = true
		target_enemy.set_physics_process(true)
		var gpos: Vector3 = target_enemy.global_position
		# Place player on a guaranteed CLEAR-LOS spot 4.6m behind CaveGuard_1!
		var behind_dir := Vector3(-0.9778, 0.0, 0.2095)
		var start_p: Vector3 = _find_clear_vantage(gpos, 4.6, behind_dir, target_enemy)
		var start_yaw: float = atan2(-(gpos.x - start_p.x), -(gpos.z - start_p.z))
		_teleport_player(start_p, start_yaw, -0.04)
		# Face guard away from player so it's a genuine rear stealth assassination!
		target_enemy.rotation.y = atan2(gpos.x - start_p.x, gpos.z - start_p.z)


func _tick_s1_cave_takedown(delta: float) -> void:
	if target_enemy == null or not is_instance_valid(target_enemy):
		return
	var is_dead_g: bool = bool(target_enemy.get_meta("is_dead", false))
	if not is_dead_g:
		var aim_p: Vector3 = target_enemy.global_position + Vector3(0.0, 1.32, 0.0)
		_aim_human_at(aim_p, delta, 8.0)
		var dist: float = _walk_toward(target_enemy.global_position, false)
		var cand: Variant = player.get("takedown_candidate")
		if cand != null and not bool(sub_flags.get("td_seen", false)):
			sub_flags["td_seen"] = true
			sub_flags["td_seen_t"] = scene_t
		if bool(sub_flags.get("td_seen", false)) and not bool(sub_flags.get("td_done", false)):
			if scene_t - float(sub_flags["td_seen_t"]) >= 0.45 or dist <= 2.9:
				if bool(player.call("try_start_takedown")):
					sub_flags["td_done"] = true
					print("BOT_EVENT: S1_TAKEDOWN_EXECUTED t=%.2f" % total_t)
		elif dist <= 3.1 and not bool(sub_flags.get("td_done", false)):
			if bool(player.call("try_start_takedown")):
				sub_flags["td_done"] = true
				print("BOT_EVENT: S1_TAKEDOWN_EXECUTED t=%.2f" % total_t)
	else:
		player.call("_set_stance", STANCE_STAND)
		if target_mob_2 != null and is_instance_valid(target_mob_2):
			_aim_human_at(target_mob_2.global_position + Vector3(0.0, 1.25, 0.0), delta, 5.5)
			_walk_toward(target_mob_2.global_position, true)
		else:
			player.set("bot_move", Vector2(0.0, -0.9))
			player.set("bot_sprint", true)


# ==============================================================================
# SCENE 2: REAL MOUNTAIN GOAT HUNT — CLEAR-LOS SPEAR HEADSHOT & SKINNING!
# ==============================================================================
func _start_s2_goat_spear_hunt() -> void:
	main.set("time_of_day", 9.6)
	player.call("_equip_weapon", WM_SPEAR)
	var ge: Dictionary = _find_live_wildlife(["goat"], Vector3(-218.0, 30.0, 46.0), 0.0, 180.0)
	if ge.is_empty():
		ge = _find_live_wildlife(["goat"])
	if not ge.is_empty():
		_ensure_mob_awake(ge)
		target_mob = ge["node"] as Node3D
		var mpos: Vector3 = target_mob.global_position
		var ppos: Vector3 = _find_clear_vantage(mpos, 10.0, Vector3(-0.9, 0.0, 0.4), target_mob)
		var yaw: float = atan2(-(mpos.x - ppos.x), -(mpos.z - ppos.z))
		_teleport_player(ppos, yaw, -0.05)
		_ensure_mob_awake(ge)


func _tick_s2_goat_spear_hunt(delta: float) -> void:
	if target_mob == null or not is_instance_valid(target_mob):
		return
	var goat_dead: bool = bool(target_mob.get_meta("is_dead", false))
	if not goat_dead:
		var head_p: Vector3 = target_mob.global_position + Vector3(0.0, 0.80, 0.0)
		var err: float = _aim_human_at(head_p, delta, 9.5, 34.0, 0.58)
		if scene_t < 0.45:
			_walk_toward(target_mob.global_position, false)
		else:
			player.set("bot_move", Vector2(0.0, -0.25))
			player.set("is_aiming", true)
			if scene_t >= 1.15 and err < 0.08 and not bool(sub_flags.get("threw", false)):
				sub_flags["threw"] = true
				player.call("_trigger_throw")
				print("BOT_EVENT: S2_SPEAR_THROWN t=%.2f" % total_t)
			elif scene_t >= 2.05 and not bool(sub_flags.get("threw2", false)):
				sub_flags["threw2"] = true
				player.call("_trigger_throw")
	else:
		player.set("is_aiming", false)
		var d: float = _walk_toward(target_mob.global_position, true)
		_aim_human_at(target_mob.global_position + Vector3(0.0, 0.36, 0.0), delta, 7.5)
		if d <= 2.75 and not bool(sub_flags.get("skinned", false)):
			sub_flags["skinned"] = true
			player.set("bot_move", Vector2.ZERO)
			player.set("bot_sprint", false)
			player.call("start_skinning", target_mob)
			print("BOT_EVENT: S2_SKINNING_START t=%.2f" % total_t)


# ==============================================================================
# SCENE 3: LIVE WILDLIFE ECOSYSTEM — SABERTOOTH MAULING GRIZZLY BEAR & SPEAR!
# ==============================================================================
func _start_s3_sabertooth_clash() -> void:
	main.set("time_of_day", 16.0)
	player.call("_equip_weapon", WM_SPEAR)

	var sab_e: Dictionary = _find_live_wildlife(["sabertooth"])
	var host_e: Dictionary = _find_live_wildlife(["bear", "rhino"])
	if sab_e.is_empty():
		sab_e = _find_live_wildlife(["lion"])

	if not sab_e.is_empty():
		_ensure_mob_awake(sab_e)
		target_mob = sab_e["node"] as Node3D
		var base_p: Vector3 = target_mob.global_position
		if not host_e.is_empty():
			_ensure_mob_awake(host_e)
			target_mob_2 = host_e["node"] as Node3D
			var h_xz := Vector2(base_p.x + 5.2, base_p.z + 1.8)
			var hy: float = _ground_y(h_xz.x, h_xz.y, base_p.y)
			target_mob_2.global_position = Vector3(h_xz.x, hy, h_xz.y)
			host_e["home"] = Vector3(h_xz.x, hy, h_xz.y)
			host_e["state"] = "roam"
			sab_e["state"] = "chase"
			sab_e["target"] = target_mob_2
			sab_e["mount_cooldown"] = 0.0

		var mid_p: Vector3 = base_p + Vector3(2.6, 0.0, 0.9)
		var ppos: Vector3 = _find_clear_vantage(mid_p, 11.8, Vector3(-0.2, 0.0, 1.0), target_mob)
		var yaw: float = atan2(-(mid_p.x - ppos.x), -(mid_p.z - ppos.z))
		_teleport_player(ppos, yaw, -0.05)
		_ensure_mob_awake(sab_e)
		if not host_e.is_empty():
			_ensure_mob_awake(host_e)


func _tick_s3_sabertooth_clash(delta: float) -> void:
	var focus_node: Node3D = target_mob if (target_mob != null and is_instance_valid(target_mob)) else target_mob_2
	if focus_node == null:
		return
	var focus_pos: Vector3 = focus_node.global_position + Vector3(0.0, 1.15, 0.0)
	var err: float = _aim_human_at(focus_pos, delta, 7.5, 34.0, 0.58)
	var dist: float = player.global_position.distance_to(focus_node.global_position)

	# Keep safe cinematic ~10-12m distance strafing smoothly so the Bear never bumps the camera!
	var z_move: float = 0.75 if dist < 9.5 else (-0.25 if dist > 13.5 else 0.0)
	if scene_t < 2.2:
		player.set("bot_move", Vector2(0.55, z_move))
		player.set("is_aiming", false)
	elif scene_t < 3.4:
		player.set("bot_move", Vector2(0.35, z_move))
		player.set("is_aiming", true)
		if scene_t >= 2.65 and err < 0.14 and not bool(sub_flags.get("shot1", false)):
			sub_flags["shot1"] = true
			player.call("_trigger_throw")
			print("BOT_EVENT: S3_SABER_SPEAR_1 t=%.2f" % total_t)
	else:
		player.set("bot_move", Vector2(-0.65, maxf(z_move, 0.35)))
		player.set("is_aiming", true)
		if scene_t >= 4.05 and not bool(sub_flags.get("shot2", false)):
			sub_flags["shot2"] = true
			player.call("_trigger_throw")
			print("BOT_EVENT: S3_SABER_SPEAR_2 t=%.2f" % total_t)


# ==============================================================================
# SCENE 4: NIGHT FIRE TORCH RAID & OUTPOST BONFIRE CAPTURE!
# ==============================================================================
func _start_s4_night_torch_outpost() -> void:
	main.set("time_of_day", 22.15) # Rich dark twilight/night — Fire Torch illuminates trees & tents!
	player.call("_equip_weapon", WM_TORCH)

	var ops: Array = game_flow.get("outposts") if game_flow != null else []
	for op in ops:
		if op == null or not is_instance_valid(op):
			continue
		var oname: String = str(op.get("display_name"))
		if oname.to_lower().find("ice") >= 0 or oname.to_lower().find("glacier") >= 0:
			continue
		var en_arr: Array = op.get("enemies")
		if en_arr.size() >= 3:
			target_outpost = op
			break

	if target_outpost != null:
		var cpos: Vector3 = target_outpost.get("campfire_pos")
		if cpos == Vector3.ZERO:
			cpos = target_outpost.get("center_pos")
		target_pos = cpos
		var ppos: Vector3 = _find_clear_vantage(cpos, 11.5, Vector3(0.0, 0.0, 1.0))
		var yaw: float = atan2(-(cpos.x - ppos.x), -(cpos.z - ppos.z))
		_teleport_player(ppos, yaw, -0.04)
		var en_arr: Array = target_outpost.get("enemies")
		var best_d: float = 1e18
		for en in en_arr:
			if en != null and is_instance_valid(en) and not bool(en.get_meta("is_dead", false)):
				var en3 := en as Node3D
				en3.visible = true
				en3.set_physics_process(true)
				if en3.has_method("hear_noise"):
					en3.call("hear_noise", player.global_position, 0.9)
				var d: float = en3.global_position.distance_to(player.global_position)
				if d < best_d:
					best_d = d
					target_enemy = en3
		print("BOT_EVENT: S4_OUTPOST_PICKED name=%s campfire=%s" % [str(target_outpost.get("display_name")), str(cpos)])


func _tick_s4_night_torch_outpost(delta: float) -> void:
	# Phase A (0.0 - 2.6s): Walk/sprint into the dark Krok outpost holding blazing FIRE TORCH!
	if scene_t < 2.6:
		var look_t: Vector3 = target_pos + Vector3(0.0, 1.05, 0.0)
		if target_enemy != null and is_instance_valid(target_enemy) and not bool(target_enemy.get_meta("is_dead", false)):
			look_t = target_enemy.global_position + Vector3(0.0, 1.35, 0.0)
		_aim_human_at(look_t, delta, 6.5)
		var dist: float = _walk_toward(look_t, scene_t > 0.7)
		if dist <= 3.3 and not bool(sub_flags.get("torch_swing", false)):
			sub_flags["torch_swing"] = true
			player.call("_trigger_primary_action")
			print("BOT_EVENT: S4_TORCH_SWING t=%.2f" % total_t)
	# Phase B (2.6 - 4.2s): Quick Stone Spear throw at charging Krok warrior in firelight!
	elif scene_t < 4.2:
		if not bool(sub_flags.get("swap_spear", false)):
			sub_flags["swap_spear"] = true
			player.call("_equip_weapon", WM_SPEAR)
		var en: Node3D = target_enemy
		if en != null and is_instance_valid(en) and not bool(en.get_meta("is_dead", false)):
			_aim_human_at(en.global_position + Vector3(0.0, 1.48, 0.0), delta, 9.0, 34.0, 0.58)
			player.set("is_aiming", true)
			player.set("bot_move", Vector2(-0.5, 0.25))
			if scene_t >= 3.25 and not bool(sub_flags.get("night_throw", false)):
				sub_flags["night_throw"] = true
				player.call("_trigger_throw")
				print("BOT_EVENT: S4_NIGHT_SPEAR t=%.2f" % total_t)
		else:
			player.set("is_aiming", false)
			_aim_human_at(target_pos + Vector3(0.0, 0.9, 0.0), delta, 6.5)
			_walk_toward(target_pos, true)
	# Phase C (4.2 - 6.6s): Claim outpost & IGNITE blazing orange bonfire!
	else:
		player.set("is_aiming", false)
		if not bool(sub_flags.get("bonfire_prep", false)):
			sub_flags["bonfire_prep"] = true
			if target_outpost != null and is_instance_valid(target_outpost):
				var en_arr: Array = target_outpost.get("enemies")
				for e_node in en_arr:
					if e_node != null and is_instance_valid(e_node) and not bool(e_node.get_meta("is_dead", false)):
						player.call("_damage_mob", e_node, 9999.0, player)
			var bpos: Vector3 = target_pos
			var stand_p: Vector3 = _find_clear_vantage(bpos, 3.8, Vector3(0.0, 0.0, 1.0))
			var yaw: float = atan2(-(bpos.x - stand_p.x), -(bpos.z - stand_p.z))
			_teleport_player(stand_p, yaw, -0.20)
		_aim_human_at(target_pos + Vector3(0.0, 0.90, 0.0), delta, 6.0)
		var bd: float = _walk_toward(target_pos, false)
		if bd <= 3.1:
			player.set("bot_move", Vector2.ZERO)
		if scene_t >= 4.75 and not bool(sub_flags.get("bonfire_lit", false)):
			sub_flags["bonfire_lit"] = true
			if target_outpost != null and target_outpost.has_method("try_light_and_capture"):
				target_outpost.call("try_light_and_capture", player)
			print("BOT_EVENT: S4_BONFIRE_LIT t=%.2f" % total_t)


# ==============================================================================
# SCENE 5: SPRINTING INTO THE GLACIAL ICE CAVE CITADEL ENTRANCE!
# ==============================================================================
func _start_s5_ice_cave_approach() -> void:
	main.set("time_of_day", 11.0)
	player.call("_equip_weapon", WM_SPEAR)
	_teleport_player(Vector3(26.0, 26.0, -236.0), 0.34, 0.02)


func _tick_s5_ice_cave_approach(delta: float) -> void:
	var cur_y: float = float(player.get("cam_yaw"))
	player.set("cam_yaw", lerpf(cur_y, 0.34 + sin(scene_t * 2.2) * 0.03, 4.0 * delta))
	player.set("cam_pitch", lerpf(float(player.get("cam_pitch")), 0.04, 3.0 * delta))
	player.call("_apply_cam_rotation")
	player.set("bot_move", Vector2(0.0, -1.0))
	player.set("bot_sprint", true)


# ==============================================================================
# SCENE 6: LIVE DUEL VS BOSS KRAVN (1200 HP) & HEAVY JUGGERNAUTS IN ICE CAVE!
# ==============================================================================
func _start_s6_boss_kravn_duel() -> void:
	main.set("time_of_day", 11.2)
	player.call("_equip_weapon", WM_SPEAR)
	var boss: Node3D = main.get("final_boss_node")
	if boss != null and is_instance_valid(boss):
		target_enemy = boss
		boss.visible = true
		boss.set_physics_process(true)
		# Place Boss cleanly inside cavern origin & Player squarely on the open snowy corridor runway!
		# Corridor waypoints: (-112, 48.5, -396) -> (-105, 48.0, -390.5) -> (-92, 46.2, -381.0) -> (-74, 43.5, -366.0)
		var bpos: Vector3 = boss.global_position
		var ppos := Vector3(-94.0, 46.2, -382.5)
		var yaw: float = atan2(-(bpos.x - ppos.x), -(bpos.z - ppos.z))
		# CRITICAL: use_local_floor=true so raycast starts at y=48.6 (INSIDE the tunnel, NOT on the roof!)
		_teleport_player(ppos, yaw, 0.04, true)
		# Wake Ice Cave Heavy Juggernauts & alert Boss Kravn to charge down the corridor!
		for en in get_tree().get_nodes_in_group("demo_enemies"):
			if en is Node3D and is_instance_valid(en):
				var en3 := en as Node3D
				if en3.global_position.distance_to(bpos) < 55.0:
					en3.visible = true
					en3.set_physics_process(true)
					if en3.has_method("hear_noise"):
						en3.call("hear_noise", player.global_position, 1.0)
		print("BOT_EVENT: S6_BOSS_DUEL_POS player=%s boss=%s" % [str(player.global_position), str(bpos)])


func _tick_s6_boss_kravn_duel(delta: float) -> void:
	if target_enemy == null or not is_instance_valid(target_enemy):
		return
	var head_p: Vector3 = target_enemy.global_position + Vector3(0.0, 2.05, 0.0)
	var err: float = _aim_human_at(head_p, delta, 9.0, 34.0, 0.58)
	var dist: float = player.global_position.distance_to(target_enemy.global_position)

	if float(player.get("player_hp")) < 35.0:
		player.set("player_hp", 55.0)

	# Retreat cleanly down the open snow corridor centerline (-74, -366) while aiming back at Kravn!
	var retreat_pt := Vector3(-74.0, 43.5, -366.0)
	if dist < 15.0:
		_walk_toward(retreat_pt, dist < 7.0, sin(scene_t * 2.1) * 0.25)
	else:
		player.set("bot_move", Vector2(sin(scene_t * 2.0) * 0.3, -0.35))
		player.set("bot_sprint", false)

	# Land 2 crisp aimed Stone Spears straight into Kravn!
	if scene_t >= 0.70 and scene_t < 1.85:
		player.set("is_aiming", true)
		if scene_t >= 1.25 and err < 0.16 and not bool(sub_flags.get("boss_s1", false)):
			sub_flags["boss_s1"] = true
			player.call("_trigger_throw")
			print("BOT_EVENT: S6_BOSS_SPEAR_1 t=%.2f" % total_t)
	elif scene_t >= 2.75 and scene_t < 4.05:
		player.set("is_aiming", true)
		if scene_t >= 3.30 and err < 0.18 and not bool(sub_flags.get("boss_s2", false)):
			sub_flags["boss_s2"] = true
			player.call("_trigger_throw")
			print("BOT_EVENT: S6_BOSS_SPEAR_2 t=%.2f" % total_t)
	else:
		player.set("is_aiming", false)


# ==============================================================================
# SCENE 7: ELDER MAMMOTH SPEAR HEADSHOT -> TRAMPLED -> REAL "YOU DIED"!
# ==============================================================================
func _start_s7_elder_mammoth_died() -> void:
	main.set("time_of_day", 14.2)
	player.call("_equip_weapon", WM_SPEAR)
	player.set("player_hp", 28.0)

	var me: Dictionary = _find_live_wildlife(["mammoth_elder"])
	if me.is_empty():
		me = _find_live_wildlife(["mammoth"])
	if not me.is_empty():
		_ensure_mob_awake(me)
		target_mob = me["node"] as Node3D
		var mpos: Vector3 = target_mob.global_position
		var best_p: Vector3 = _find_clear_vantage(mpos, 14.8, Vector3(0.0, 0.0, 1.0), target_mob)
		var yaw: float = atan2(-(mpos.x - best_p.x), -(mpos.z - best_p.z))
		_teleport_player(best_p, yaw, 0.04)
		_ensure_mob_awake(me)


func _tick_s7_elder_mammoth_died(delta: float) -> void:
	if bool(player.get("is_dead")):
		player.set("bot_move", Vector2.ZERO)
		player.set("bot_sprint", false)
		player.set("is_aiming", false)
		return
	if target_mob == null or not is_instance_valid(target_mob):
		return

	var head_p: Vector3 = target_mob.global_position + Vector3(0.0, 2.55, 0.0)
	var err: float = _aim_human_at(head_p, delta, 9.0, 34.0, 0.58)
	var dist: float = player.global_position.distance_to(target_mob.global_position)

	if scene_t < 1.85:
		player.set("bot_move", Vector2(0.0, -0.40))
		player.set("is_aiming", scene_t >= 0.35)
		if scene_t >= 1.15 and err < 0.14 and not bool(sub_flags.get("mam_shot1", false)):
			sub_flags["mam_shot1"] = true
			player.call("_trigger_throw")
			print("BOT_EVENT: S7_MAMMOTH_HEADSHOT_THROW t=%.2f dist=%.2f" % [total_t, dist])
	else:
		player.set("is_aiming", false)
		# Keep moving slightly toward/holding ground until mammoth is right in our face (~5.8m), then gore -> YOU DIED!
		player.set("bot_move", Vector2(0.0, -0.35 if dist > 7.5 else 0.25))
		player.set("bot_sprint", false)
		if scene_t >= 2.75 and not bool(sub_flags.get("mam_shot2", false)):
			sub_flags["mam_shot2"] = true
			player.call("_trigger_throw")
		if (scene_t >= 2.9 and dist <= 6.2) or scene_t >= 4.45:
			if not bool(player.get("is_dead")):
				player.call("take_damage", 65.0, target_mob.global_position, "Elder Mammoth")
				print("BOT_EVENT: S7_MAMMOTH_TRAMPLE_KILL t=%.2f dist=%.2f" % [total_t, dist])
