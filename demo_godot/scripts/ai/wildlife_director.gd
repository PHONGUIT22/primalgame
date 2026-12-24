extends Node

# ==============================================================================
# PRIMAL PS1 — TIER 3: LIVING WILDLIFE ECOSYSTEM DIRECTOR
# Day/Night Ecological Rhythm & Emergent Far Cry Primal Sandbox:
#   - DAYTIME  (06:00 - 19:00): Predators (Lion, Sabertooth, Bear) calmly ROAM
#     their territory (defensive only if provoked, intruded <6m, or PEBBLE-lured).
#   - NIGHTTIME (19:00 - 06:00): Predators enter ACTIVE HUNTING MODE — stalking
#     Goats, Udam patrols, and the Player (still countered by tall stealth grass
#     and Safe Haven campfires!).
#   - HERDS: Mammoths & Woolly Rhinos graze together in dense grassy meadows;
#     Mountain Goats roam everywhere across the 1 km² valley.
#   - 60 FPS LOD: Calm animals >125m from player throttle cleanly.
# ==============================================================================

const PEBBLE_LURE_RADIUS := 24.0
const PREDATOR_UDAM_DETECT_DAY_PROWL := 18.0
const PREDATOR_UDAM_DETECT_NIGHT := 28.0
const PREDATOR_UDAM_DETECT_NIGHT_PROWL := 34.0
const WILDLIFE_LOD_DIST := 112.0
const WILDLIFE_VIS_SLEEP_DIST := 138.0
const WILDLIFE_VIS_WAKE_DIST := 128.0

var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null
var beast_vs_udam_toast_cd: float = 0.0
var is_night_hunting: bool = false
var night_state_initialized: bool = false


func setup(demo_main: Node3D, player_node: CharacterBody3D, flow_node: Node) -> void:
	main = demo_main
	player = player_node
	game_flow = flow_node
	if game_flow != null and game_flow.has_signal("noise_emitted"):
		if not game_flow.noise_emitted.is_connected(_on_noise_emitted):
			game_flow.noise_emitted.connect(_on_noise_emitted)


func _compute_is_night() -> bool:
	if main == null:
		return false
	var tod: float = float(main.get("time_of_day"))
	var nf: float = float(main.get("cur_night_factor"))
	return (tod >= 19.0 or tod < 6.0) or (nf >= 0.48)


func reset_player_hostility() -> void:
	if main == null:
		return
	var entries: Array = main.get("wildlife_entries")
	for e in entries:
		_release_mount_if_active(e, true)
		e["hostile_to_player"] = false
		e["provoked_by_player"] = false
		e["player_alert"] = 0.0
		if e.get("target", null) == player:
			e["target"] = null
			var role: String = String(e.get("role", ""))
			if String(e.get("state", "")) != "dead":
				e["state"] = "idle" if role == "predator" else "graze"


func revive_dead_mobs_in_area(center_pos: Vector3, radius: float, min_player_dist: float = 36.0) -> int:
	if main == null:
		return 0
	var entries: Array = main.get("wildlife_entries")
	var revived: int = 0
	var ppos: Vector3 = player.global_position if player != null else center_pos

	for e in entries:
		var node: Node3D = e["node"]
		if not is_instance_valid(node) or not bool(node.get_meta("is_dead", false)):
			continue
		var home: Vector3 = e["home"]
		var cur_p: Vector3 = node.global_position
		var d_home: float = Vector2(home.x - center_pos.x, home.z - center_pos.z).length()
		var d_cur: float = Vector2(cur_p.x - center_pos.x, cur_p.z - center_pos.z).length()
		if d_home > radius and d_cur > radius:
			continue

		# Pick a safe dry spawn spot near home, pushed at least min_player_dist away from sleeping player!
		var spawn_xz := Vector2(home.x, home.z)
		var d_pl: float = Vector2(spawn_xz.x - ppos.x, spawn_xz.y - ppos.z).length()
		if d_pl < min_player_dist:
			var push_v := Vector2(spawn_xz.x - ppos.x, spawn_xz.y - ppos.z)
			if push_v.length_squared() < 0.01:
				var ra: float = randf_range(0.0, TAU)
				push_v = Vector2(cos(ra), sin(ra))
			else:
				push_v = push_v.normalized()
			spawn_xz = Vector2(
				clampf(ppos.x + push_v.x * (min_player_dist + randf_range(4.0, 14.0)), -395.0, 395.0),
				clampf(ppos.z + push_v.y * (min_player_dist + randf_range(4.0, 14.0)), -375.0, 375.0)
			)
		var gy: float = float(main.call("_mob_ground_height_at", spawn_xz.x, spawn_xz.y, home.y))
		var wi: Dictionary = main.call("get_water_info", Vector3(spawn_xz.x, 0.0, spawn_xz.y))
		if float(wi["y"]) > -900.0:
			spawn_xz = Vector2(home.x, home.z)
			gy = home.y

		var max_hp_v: float = float(node.get_meta("max_hp", 80.0))
		_release_mount_if_active(e, false)
		node.set_meta("hp", max_hp_v)
		node.set_meta("is_dead", false)
		node.set_meta("skinned", false)
		node.set_meta("being_mounted", false)
		node.set_meta("base_y", gy)
		node.global_position = Vector3(spawn_xz.x, gy, spawn_xz.y)
		node.rotation = Vector3(0.0, randf_range(0.0, TAU), 0.0)
		node.reset_physics_interpolation()

		# Re-enable all anatomical colliders inside MobBody
		var mb := node.get_node_or_null("MobBody")
		if mb != null:
			for ch in mb.get_children():
				if ch is CollisionShape3D:
					(ch as CollisionShape3D).disabled = false
		var hp_bar := node.get_node_or_null("MobHPBar")
		if hp_bar is Node3D:
			(hp_bar as Node3D).visible = false

		var role: String = String(e["role"])
		e["state"] = "graze" if role != "predator" else "wander"
		e["target"] = null
		e["hostile_to_player"] = false
		e["provoked_by_player"] = false
		e["player_alert"] = 0.0
		e["atk_cd"] = randf_range(0.6, 1.5)
		e["timer"] = randf_range(2.0, 4.5)

		var wake_now: bool = node.global_position.distance_squared_to(ppos) <= (WILDLIFE_VIS_WAKE_DIST * WILDLIFE_VIS_WAKE_DIST)
		node.visible = wake_now
		var ap_r: AnimationPlayer = e["ap"]
		if ap_r != null and is_instance_valid(ap_r):
			ap_r.active = wake_now
			_play_mob_anim(e, "Graze" if role != "predator" else "Idle", true, 0.12)
		revived += 1
	return revived


func _on_noise_emitted(pos: Vector3, radius: float, _source: Node3D, kind: String) -> void:
	if main == null:
		return
	var entries: Array = main.get("wildlife_entries")
	for e in entries:
		var node: Node3D = e["node"]
		if not is_instance_valid(node) or bool(node.get_meta("is_dead", false)):
			continue
		var role: String = String(e["role"])
		var state: String = String(e["state"])
		var d: float = node.global_position.distance_to(pos)

		# 1. PEBBLE LURE -> Predators prowl toward the stone landing spot!
		if kind == "pebble" and role == "predator":
			var eff_r: float = maxf(radius, PEBBLE_LURE_RADIUS)
			if d <= eff_r and not (state in ["pounce", "pounce_neck", "mount_bite", "retaliate"]):
				var cur_tgt: Variant = e.get("target", null)
				if cur_tgt == null or not is_instance_valid(cur_tgt):
					e["state"] = "prowl_noise"
					e["noise_pos"] = pos
					e["noise_timer"] = 7.5
					e["player_alert"] = 0.0

		# 2. Loud combat or alarm scares nearby Mountain Goats!
		elif kind in ["combat_impact", "alarm_call"] and role == "prey":
			if d <= maxf(radius, 18.0) and state != "flee":
				e["state"] = "flee"
				e["flee_from"] = pos
				e["timer"] = 4.2


func on_mob_attacked(mob: Node3D, attacker: Node3D, died: bool) -> void:
	if main == null:
		return
	var entries: Array = main.get("wildlife_entries")
	for e in entries:
		if e["node"] == mob:
			if died:
				_release_mount_if_active(e, true)
				mob.set_meta("being_mounted", false)
				e["pinned_timer"] = 0.0
				e["mounted_panic_timer"] = 0.0
				e["state"] = "dead"
				e["target"] = null
				return
			if String(e.get("state", "")) in ["pounce_neck", "mount_bite"]:
				# Keep committed neck-bite / back-mount bite active unless killed!
				if attacker == player:
					e["hostile_to_player"] = true
					e["provoked_by_player"] = true
					if game_flow != null and game_flow.has_method("notify_combat_activity"):
						game_flow.call("notify_combat_activity", 6.0)
				return
			if attacker == player:
				e["hostile_to_player"] = true
				e["provoked_by_player"] = true
				if game_flow != null and game_flow.has_method("notify_combat_activity"):
					if String(e["role"]) != "prey":
						game_flow.call("notify_combat_activity", 6.0)
			e["target"] = attacker
			var role: String = String(e["role"])
			if role == "neutral" or role == "predator":
				e["state"] = "retaliate"
				e["atk_cd"] = minf(float(e["atk_cd"]), 0.35)
				if role == "neutral" and attacker == player:
					main.call("show_toast", "%s ENRAGED AND CHARGING!" % String(e["display_name"]).to_upper(), Color(1.0, 0.62, 0.26))
			elif role == "prey":
				e["state"] = "flee"
				e["flee_from"] = attacker.global_position if attacker != null else mob.global_position
				e["timer"] = 4.0
			return


func _play_mob_anim(e: Dictionary, anim_name: String, force: bool = false, blend: float = 0.16, spd_scale: float = 1.0) -> void:
	var ap: AnimationPlayer = e["ap"]
	if ap == null or not is_instance_valid(ap):
		return
	var target: String = anim_name
	if not ap.has_animation(target):
		if target == "Graze" and ap.has_animation("Idle"):
			target = "Idle"
		elif target == "Charge" and ap.has_animation("Run"):
			target = "Run"
		else:
			target = "Idle"
	ap.speed_scale = spd_scale
	if not force and String(e["cur_anim"]) == target and ap.is_playing():
		return
	e["cur_anim"] = target
	ap.play(target, blend)


func _move_mob_ground(e: Dictionary, dir: Vector3, speed: float, delta: float, turn_rate: float = 7.0, dist2_p: float = 0.0) -> void:
	var node: Node3D = e["node"]
	var flat := Vector3(dir.x, 0.0, dir.z)
	if flat.length_squared() < 0.0001:
		return
	flat = flat.normalized()
	var target_yaw: float = atan2(flat.x, flat.z)
	node.rotation.y = lerp_angle(node.rotation.y, target_yaw, clampf(turn_rate * delta, 0.0, 1.0))

	var nx: float = clampf(node.position.x + flat.x * speed * delta, -425.0, 425.0)
	var nz: float = clampf(node.position.z + flat.z * speed * delta, -425.0, 425.0)
	var wi: Dictionary = main.call("get_water_info", Vector3(nx, 0.0, nz))
	if float(wi["y"]) > -900.0:
		e["wander_dir"] = Vector3(-flat.z, 0.0, flat.x)
		return
	node.position.x = nx
	node.position.z = nz
	# Nearby mobs (<55m) raycast terrain smoothly every physics tick (zero 7Hz height-step bobbing!);
	# mid-distance mobs (55..112m) update at 16Hz for 60 FPS efficiency.
	var ground_interval: float = 0.0 if dist2_p <= (55.0 * 55.0) else 0.06
	e["step_acc"] = float(e["step_acc"]) + delta
	if ground_interval <= 0.0 or float(e["step_acc"]) >= ground_interval:
		e["step_acc"] = 0.0
		var gy: float = float(main.call("_mob_ground_height_at", nx, nz, float(node.get_meta("base_y", node.position.y))))
		node.set_meta("base_y", gy)
	var base_y: float = float(node.get_meta("base_y", node.position.y))
	node.position.y = lerpf(node.position.y, base_y, clampf(16.0 * delta, 0.0, 1.0))


func _find_nearest_goat(entries: Array, from_pos: Vector3, max_dist: float) -> Dictionary:
	var best_e: Dictionary = {}
	var best_d2: float = max_dist * max_dist
	for e in entries:
		if String(e["species"]) != "goat":
			continue
		var gn: Node3D = e["node"]
		if not is_instance_valid(gn) or bool(gn.get_meta("is_dead", false)):
			continue
		var d2: float = from_pos.distance_squared_to(gn.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best_e = e
	return best_e


func _find_nearest_udam(from_pos: Vector3, max_dist: float) -> Node3D:
	var best_n: Node3D = null
	var best_d2: float = max_dist * max_dist
	for node in get_tree().get_nodes_in_group("demo_enemies"):
		if not (node is Node3D) or not is_instance_valid(node):
			continue
		var en := node as Node3D
		if bool(en.get_meta("is_dead", false)):
			continue
		var d2: float = from_pos.distance_squared_to(en.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best_n = en
	return best_n


func _find_nearest_predator(entries: Array, from_pos: Vector3, max_dist: float) -> Node3D:
	var best_n: Node3D = null
	var best_d2: float = max_dist * max_dist
	for e in entries:
		if String(e["role"]) != "predator":
			continue
		var pn: Node3D = e["node"]
		if not is_instance_valid(pn) or bool(pn.get_meta("is_dead", false)):
			continue
		var d2: float = from_pos.distance_squared_to(pn.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best_n = pn
	return best_n


func _can_mount_target(attacker_e: Dictionary, target_node: Node3D) -> bool:
	# Strictly allow ONLY Sabertooth & Mountain Lion to leap onto & bite the back of
	# Grizzly Bears and Small/Regular Woolly Rhinos (NEVER Elder Rhinos, Mammoths,
	# Elder Mammoths, Goats, Udam, or Player!).
	if not (String(attacker_e.get("species", "")) in ["sabertooth", "lion"]):
		return false
	if target_node == null or not is_instance_valid(target_node) or target_node == player or target_node.is_in_group("demo_enemies"):
		return false
	if bool(target_node.get_meta("is_dead", false)):
		return false
	if bool(target_node.get_meta("being_mounted", false)):
		return false
	var tsp: String = String(target_node.get_meta("species", ""))
	return (tsp == "bear") or (tsp == "rhino" and not bool(target_node.get_meta("is_elder", false)))


func _find_entry_by_node(entries: Array, target_node: Node3D) -> Dictionary:
	for e in entries:
		if e["node"] == target_node:
			return e
	return {}


func _find_nearest_mountable_beast(entries: Array, from_pos: Vector3, max_dist: float, self_node: Node3D) -> Node3D:
	var best_n: Node3D = null
	var best_d2: float = max_dist * max_dist
	for e in entries:
		var cand: Node3D = e["node"]
		if cand == self_node or not is_instance_valid(cand) or bool(cand.get_meta("is_dead", false)):
			continue
		if bool(cand.get_meta("being_mounted", false)):
			continue
		var tsp: String = String(e.get("species", ""))
		if not ((tsp == "bear") or (tsp == "rhino" and not bool(e.get("is_elder", false)))):
			continue
		var d2: float = from_pos.distance_squared_to(cand.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best_n = cand
	return best_n


func _release_mount_if_active(e: Dictionary, snap_to_ground: bool = false) -> void:
	var mhost: Variant = e.get("mount_host", null)
	if mhost is Node3D and is_instance_valid(mhost):
		(mhost as Node3D).set_meta("being_mounted", false)
	e["mount_host"] = null
	e["mount_dismounting"] = false
	e["mount_dismount_t"] = 0.0
	if snap_to_ground and main != null:
		var node: Variant = e.get("node", null)
		if node is Node3D and is_instance_valid(node):
			var n3 := node as Node3D
			var ref_y: float = float(n3.get_meta("base_y", n3.position.y))
			var gy: float = float(main.call("_mob_ground_height_at", n3.position.x, n3.position.z, ref_y))
			n3.position.y = gy
			n3.set_meta("base_y", gy)
			n3.reset_physics_interpolation()


func _is_player_hidden_in_grass() -> bool:
	if player == null:
		return false
	if bool(player.get_meta("in_stealth_cover", false)):
		return true
	var st: int = int(player.get("stance"))
	if st >= 1 and main != null and main.has_method("_is_pos_in_stealth_grass"):
		var pp: Vector3 = player.global_position
		return bool(main.call("_is_pos_in_stealth_grass", pp.x, pp.z))
	return false


func _is_in_safe_haven(pos: Vector3) -> bool:
	if game_flow != null and game_flow.has_method("is_in_safe_haven"):
		return bool(game_flow.call("is_in_safe_haven", pos))
	return false


func _apply_mob_strike(attacker_e: Dictionary, target_node: Node3D, damage: float) -> void:
	if not is_instance_valid(target_node) or player == null:
		return
	var an: Node3D = attacker_e["node"]
	if target_node == player:
		if game_flow != null and game_flow.has_method("notify_combat_activity"):
			game_flow.call("notify_combat_activity", 6.0)
		player.call("take_damage", damage, an.global_position, String(attacker_e["display_name"]))
		return
	if bool(target_node.get_meta("is_dead", false)):
		return
	var push_dir: Vector3 = (target_node.global_position - an.global_position).normalized()
	var is_udam: bool = target_node.is_in_group("demo_enemies")
	var final_dmg: float = damage
	if is_udam:
		var sp: String = String(attacker_e.get("species", ""))
		final_dmg = 34.0 if sp == "bear" else 26.0
		if beast_vs_udam_toast_cd <= 0.0 and player.global_position.distance_to(an.global_position) <= 60.0:
			beast_vs_udam_toast_cd = 6.5
			main.call("show_toast", "%s ATTACKING %s!" % [String(attacker_e["display_name"]).to_upper(), String(target_node.get_meta("display_name", "UDAM")).to_upper()], Color(1.0, 0.72, 0.34))
	elif String(attacker_e.get("species", "")) in ["sabertooth", "lion"] and String(target_node.get_meta("species", "")) in ["bear", "rhino"]:
		if beast_vs_udam_toast_cd <= 0.0 and player.global_position.distance_to(an.global_position) <= 60.0:
			beast_vs_udam_toast_cd = 6.5
			main.call("show_toast", "%s MAULING %s!" % [String(attacker_e["display_name"]).to_upper(), String(target_node.get_meta("display_name", "BEAST")).to_upper()], Color(1.0, 0.62, 0.28))
	var hinfo := {
		"damage": final_dmg,
		"hit_zone": "torso",
		"is_headshot": false,
		"weapon_kind": "beast",
		"attacker": an,
		"push_dir": push_dir,
		"hit_pos": target_node.global_position + Vector3(0.0, 0.85, 0.0),
		"hit_norm": -push_dir,
	}
	player.call("_react_mob_hit", target_node, push_dir, final_dmg, target_node.global_position + Vector3(0.0, 0.65, 0.0), -push_dir, an, hinfo)


func update_wildlife(delta: float) -> void:
	if main == null or player == null:
		return
	if beast_vs_udam_toast_cd > 0.0:
		beast_vs_udam_toast_cd = maxf(0.0, beast_vs_udam_toast_cd - delta)

	var now_night: bool = _compute_is_night()
	if not night_state_initialized:
		night_state_initialized = true
		is_night_hunting = now_night
	elif now_night != is_night_hunting:
		is_night_hunting = now_night
		if is_night_hunting:
			main.call("show_toast", "NIGHTFALL — PREDATORS ARE HUNTING", Color(1.0, 0.54, 0.30))
		else:
			main.call("show_toast", "DAWN BREAKS — PREDATORS RETURN TO ROAMING", Color(0.96, 0.88, 0.56))

	var entries: Array = main.get("wildlife_entries")
	var player_dead: bool = bool(player.get("is_dead"))
	var player_pos: Vector3 = player.global_position
	var player_hidden_grass: bool = _is_player_hidden_in_grass()
	var player_stance: int = int(player.get("stance"))
	var player_in_haven: bool = _is_in_safe_haven(player_pos)
	var player_has_torch: bool = (player.has_method("is_torch_lit") and bool(player.call("is_torch_lit")))
	var lod_d2: float = WILDLIFE_LOD_DIST * WILDLIFE_LOD_DIST
	var sleep_d2: float = WILDLIFE_VIS_SLEEP_DIST * WILDLIFE_VIS_SLEEP_DIST
	var wake_d2: float = WILDLIFE_VIS_WAKE_DIST * WILDLIFE_VIS_WAKE_DIST

	for e in entries:
		var node: Node3D = e["node"]
		if not is_instance_valid(node):
			continue
		var pos: Vector3 = node.global_position
		var dxp: float = pos.x - player_pos.x
		var dzp: float = pos.z - player_pos.z
		var dist2_p: float = dxp * dxp + dzp * dzp

		# True Visibility + AnimationPlayer Sleep Culling for distant mobs (>138m)
		# Eliminates GPU draw calls, shadows & Skeleton3D bone updates on 180+ mobs!
		if bool(node.get_meta("is_dead", false)):
			if e.get("mount_host", null) != null:
				_release_mount_if_active(e, true)
			e["state"] = "dead"
			var dead_vis: bool = (dist2_p <= sleep_d2)
			if node.visible != dead_vis:
				node.visible = dead_vis
			continue

		var role: String = String(e["role"])
		var sp: String = String(e["species"])
		var state: String = String(e["state"])
		var ap_ref: AnimationPlayer = e["ap"]

		if not node.visible:
			if dist2_p <= wake_d2:
				node.visible = true
				if ap_ref != null and is_instance_valid(ap_ref):
					ap_ref.active = true
			else:
				continue
		elif dist2_p > sleep_d2 and e.get("target", null) == null and state in ["idle", "graze", "wander"]:
			node.visible = false
			if ap_ref != null and is_instance_valid(ap_ref):
				ap_ref.active = false
			continue

		e["atk_cd"] = maxf(0.0, float(e["atk_cd"]) - delta)
		if float(e.get("mount_cd", 0.0)) > 0.0:
			e["mount_cd"] = maxf(0.0, float(e["mount_cd"]) - delta)

		# Pinned prey (held by big cat Pounce_Neck bite) & panicked mount host (Bear / Small Rhino)
		var pinned_t: float = float(e.get("pinned_timer", 0.0))
		if pinned_t > 0.0:
			e["pinned_timer"] = maxf(0.0, pinned_t - delta)
			_play_mob_anim(e, "Idle", false, 0.14, 1.0)
			continue
		var panic_t: float = float(e.get("mounted_panic_timer", 0.0))
		if panic_t > 0.0:
			e["mounted_panic_timer"] = maxf(0.0, panic_t - delta)
			var buck_yaw: float = node.rotation.y + sin(Time.get_ticks_msec() * 0.008) * 1.15 * delta
			var buck_dir := Vector3(sin(buck_yaw), 0.0, cos(buck_yaw))
			_move_mob_ground(e, buck_dir, 3.4, delta, 6.0, dist2_p)
			_play_mob_anim(e, "Run" if sp == "bear" else "Charge", false, 0.14, 1.15)
			continue

		# Mid-distance AI tick throttling (112m..138m): switch to calm Idle/Graze so mobs never moonwalk in place!
		if dist2_p > lod_d2 and state in ["idle", "graze", "wander"] and e.get("target", null) == null:
			var lod_t: float = float(e.get("lod_cd", 0.0)) - delta
			if lod_t > 0.0:
				e["lod_cd"] = lod_t
				continue
			e["lod_cd"] = 0.40
			_play_mob_anim(e, "Graze" if role != "predator" else "Idle", false, 0.25, 1.0)
			continue

		# 1. ACTIVE POUNCE / ATTACK LUNGE
		if state == "pounce":
			e["pounce_timer"] = float(e["pounce_timer"]) + delta
			var pt: float = float(e["pounce_timer"])
			var tgt: Variant = e["target"]
			var is_big: bool = (sp == "mammoth" or sp == "rhino")
			if pt < (0.26 if is_big else 0.22) and tgt is Node3D and is_instance_valid(tgt):
				var t_live := (tgt as Node3D).global_position - pos
				var t_flat := Vector3(t_live.x, 0.0, t_live.z)
				if t_flat.length_squared() > 0.04:
					e["pounce_dir"] = t_flat.normalized()
			var pdir: Vector3 = e["pounce_dir"]
			var gap_to_tgt: float = 999.0
			if tgt is Node3D and is_instance_valid(tgt):
				gap_to_tgt = Vector2(pos.x - (tgt as Node3D).global_position.x, pos.z - (tgt as Node3D).global_position.z).length()
			var lunge_spd: float = (8.5 if is_big else 13.4) if (pt >= (0.22 if is_big else 0.14) and pt <= (0.68 if is_big else 0.64) and gap_to_tgt > 1.25) else 0.0
			if lunge_spd > 0.0:
				_move_mob_ground(e, pdir, lunge_spd, delta, 12.0, dist2_p)
				pos = node.global_position
			if not bool(e["pounce_did_hit"]) and pt >= (0.42 if is_big else 0.48):
				e["pounce_did_hit"] = true
				var is_eld: bool = bool(e.get("is_elder", false))
				var reach: float = (7.6 if is_eld else 5.8) if sp == "mammoth" else ((6.4 if is_eld else 4.8) if sp == "rhino" else (5.2 if sp in ["sabertooth", "lion"] else 4.4))
				if tgt is Node3D and is_instance_valid(tgt):
					var tn := tgt as Node3D
					var hdist: float = Vector2(pos.x - tn.global_position.x, pos.z - tn.global_position.z).length()
					if hdist <= reach and absf(pos.y - tn.global_position.y) <= (4.8 if is_eld else 3.6):
						var dmg: float = (46.0 if is_eld else 32.0) if sp == "mammoth" else ((34.0 if is_eld else 24.0) if sp == "rhino" else (55.0 if tn != player else (26.0 if sp == "bear" else 20.0)))
						_apply_mob_strike(e, tn, dmg)
			var dur: float = 1.48 if is_big else 1.34
			if pt >= dur:
				e["atk_cd"] = (1.8 if is_big else (1.15 if is_night_hunting else 1.45))
				var keep_tgt: Variant = e.get("target", null)
				var keep_fighting: bool = bool(e["hostile_to_player"]) or (keep_tgt is Node3D and is_instance_valid(keep_tgt) and keep_tgt != player and not bool((keep_tgt as Node3D).get_meta("is_dead", false)))
				e["state"] = "retaliate" if keep_fighting else ("wander" if role == "predator" else "graze")
				e["timer"] = randf_range(1.6, 3.4)
			continue

		# 1b. BIG CAT SIGNATURE: POUNCE & NECK BITE (vồ mồi & cắn cổ — Goats & Udam!)
		if state == "pounce_neck":
			e["pounce_timer"] = float(e["pounce_timer"]) + delta
			var pn_t: float = float(e["pounce_timer"])
			var pn_tgt: Variant = e.get("target", null)
			var pn_valid: bool = (pn_tgt is Node3D and is_instance_valid(pn_tgt))
			var pn_dir: Vector3 = e.get("pounce_dir", Vector3.FORWARD)
			var pn_start: Vector3 = e.get("pn_start_pos", pos)

			if pn_t < 0.30:
				# Beat 1: Coil & track target
				if pn_valid:
					var dv := (pn_tgt as Node3D).global_position - pos
					var df := Vector3(dv.x, 0.0, dv.z)
					if df.length_squared() > 0.02:
						pn_dir = df.normalized()
						e["pounce_dir"] = pn_dir
						node.rotation.y = lerp_angle(node.rotation.y, atan2(pn_dir.x, pn_dir.z), clampf(12.0 * delta, 0.0, 1.0))
			elif pn_t < 0.55:
				# Beat 2: Smooth parabolic spring leap onto prey's neck!
				var u: float = clampf((pn_t - 0.30) / 0.25, 0.0, 1.0)
				var goal_xz: Vector3 = ((pn_tgt as Node3D).global_position - pn_dir * 0.65) if pn_valid else (pn_start + pn_dir * 3.2)
				var lp: Vector3 = pn_start.lerp(goal_xz, u)
				var gy_l: float = float(main.call("_mob_ground_height_at", lp.x, lp.z, float(node.get_meta("base_y", lp.y))))
				node.position = Vector3(lp.x, gy_l + 0.78 * sin(PI * u), lp.z)
				node.set_meta("base_y", gy_l)
				node.rotation.y = lerp_angle(node.rotation.y, atan2(pn_dir.x, pn_dir.z), clampf(14.0 * delta, 0.0, 1.0))
			elif pn_t < 1.45:
				# Beat 3: Clamp fangs onto throat & violently tear!
				if pn_valid:
					var tn3 := pn_tgt as Node3D
					var hold_p: Vector3 = tn3.global_position - pn_dir * 0.60
					var nx3: float = lerpf(node.position.x, hold_p.x, clampf(14.0 * delta, 0.0, 1.0))
					var nz3: float = lerpf(node.position.z, hold_p.z, clampf(14.0 * delta, 0.0, 1.0))
					var gy3: float = float(main.call("_mob_ground_height_at", nx3, nz3, float(node.get_meta("base_y", node.position.y))))
					node.position = Vector3(nx3, lerpf(node.position.y, gy3, clampf(18.0 * delta, 0.0, 1.0)), nz3)
					node.set_meta("base_y", gy3)
					if not bool(tn3.get_meta("is_dead", false)) and String(tn3.get_meta("species", "")) == "goat":
						var tgt_e: Dictionary = _find_entry_by_node(entries, tn3)
						if not tgt_e.is_empty():
							tgt_e["pinned_timer"] = 0.22
					var pn_bites: int = int(e.get("pn_bites", 0))
					if pn_bites == 0 and pn_t >= 0.72:
						e["pn_bites"] = 1
						_apply_mob_strike(e, tn3, 35.0)
					elif pn_bites == 1 and pn_t >= 1.15:
						e["pn_bites"] = 2
						_apply_mob_strike(e, tn3, 45.0)
			else:
				# Beat 4: Settle cleanly onto ground
				var gy4: float = float(main.call("_mob_ground_height_at", node.position.x, node.position.z, float(node.get_meta("base_y", node.position.y))))
				node.position.y = lerpf(node.position.y, gy4, clampf(16.0 * delta, 0.0, 1.0))
				node.set_meta("base_y", gy4)

			if pn_t >= 1.80:
				var gy_end: float = float(main.call("_mob_ground_height_at", node.position.x, node.position.z, float(node.get_meta("base_y", node.position.y))))
				node.position.y = gy_end
				node.set_meta("base_y", gy_end)
				e["atk_cd"] = 1.45
				var alive_after: bool = (pn_valid and not bool((pn_tgt as Node3D).get_meta("is_dead", false)))
				if not alive_after:
					e["target"] = null
				e["state"] = "retaliate" if alive_after else "wander"
				e["timer"] = randf_range(1.6, 3.2)
			continue

		# 1c. BIG CAT SIGNATURE: MOUNT_BITE (lao lên lưng cắn cổ — ONLY Grizzly Bear & Small Rhino!)
		if state == "mount_bite":
			e["pounce_timer"] = float(e["pounce_timer"]) + delta
			var mb_t: float = float(e["pounce_timer"])
			var host_v: Variant = e.get("mount_host", null)
			var host_alive: bool = (host_v is Node3D and is_instance_valid(host_v) and not bool((host_v as Node3D).get_meta("is_dead", false)))
			var dismounting: bool = bool(e.get("mount_dismounting", false))

			if not dismounting and not host_alive:
				# Host died mid-mount -> immediately begin clean dismount vault!
				dismounting = true
				e["mount_dismounting"] = true
				e["mount_dismount_t"] = 0.0
				e["mount_dismount_from"] = node.position
				var land_base: Vector3 = (host_v as Node3D).global_position if (host_v is Node3D and is_instance_valid(host_v)) else node.global_position
				var side_off := Vector3(cos(node.rotation.y), 0.0, -sin(node.rotation.y)) * 3.2
				var lx: float = clampf(land_base.x + side_off.x, -425.0, 425.0)
				var lz: float = clampf(land_base.z + side_off.z, -425.0, 425.0)
				var ly: float = float(main.call("_mob_ground_height_at", lx, lz, float(node.get_meta("base_y", land_base.y))))
				e["mount_dismount_to"] = Vector3(lx, ly, lz)
				if host_v is Node3D and is_instance_valid(host_v):
					(host_v as Node3D).set_meta("being_mounted", false)

			if dismounting:
				var dt_m: float = float(e.get("mount_dismount_t", 0.0)) + delta
				e["mount_dismount_t"] = dt_m
				var u_d: float = clampf(dt_m / 0.48, 0.0, 1.0)
				var d_from: Vector3 = e.get("mount_dismount_from", node.position)
				var d_to: Vector3 = e.get("mount_dismount_to", node.position)
				var dp: Vector3 = d_from.lerp(d_to, u_d)
				dp.y += 0.85 * sin(PI * u_d)
				node.position = dp
				if u_d >= 1.0:
					var gy_d: float = float(main.call("_mob_ground_height_at", d_to.x, d_to.z, d_to.y))
					node.position = Vector3(d_to.x, gy_d, d_to.z)
					node.set_meta("base_y", gy_d)
					node.reset_physics_interpolation()
					if host_v is Node3D and is_instance_valid(host_v):
						(host_v as Node3D).set_meta("being_mounted", false)
					e["mount_host"] = null
					e["mount_dismounting"] = false
					e["mount_dismount_t"] = 0.0
					e["atk_cd"] = 2.4
					e["mount_cd"] = 4.0
					if not host_alive:
						e["target"] = null
					e["state"] = "retaliate" if host_alive else "wander"
					e["timer"] = randf_range(1.6, 3.2)
				continue

			var host := host_v as Node3D
			var host_sp: String = String(host.get_meta("species", ""))
			var back_h: float = 1.38 if host_sp == "bear" else 1.56
			var host_fwd: Vector3 = host.global_transform.basis.z.normalized()
			var host_saddle: Vector3 = host.global_position + host_fwd * 0.14 + Vector3(0.0, back_h, 0.0)

			if mb_t < 0.38:
				# Phase 1: Parabolic upward leap straight onto the giant's back!
				var u_m: float = clampf(mb_t / 0.38, 0.0, 1.0)
				var m_start: Vector3 = e.get("mount_start_pos", pos)
				var mp: Vector3 = m_start.lerp(host_saddle, u_m)
				mp.y += 1.10 * sin(PI * u_m)
				node.position = mp
				node.rotation.y = lerp_angle(node.rotation.y, host.rotation.y, clampf(14.0 * delta, 0.0, 1.0))
			elif mb_t < 1.68:
				# Phase 2: Straddle back, trigger host panic, deliver 3 savage neck-maul bites!
				node.position = host_saddle + Vector3(0.0, sin(mb_t * 22.0) * 0.06, 0.0)
				node.rotation.y = lerp_angle(node.rotation.y, host.rotation.y, clampf(14.0 * delta, 0.0, 1.0))
				var host_e: Dictionary = _find_entry_by_node(entries, host)
				if not host_e.is_empty():
					host_e["mounted_panic_timer"] = 0.25
				var m_bites: int = int(e.get("mb_bites", 0))
				if m_bites == 0 and mb_t >= 0.72:
					e["mb_bites"] = 1
					_apply_mob_strike(e, host, 58.0)
				elif m_bites == 1 and mb_t >= 1.14:
					e["mb_bites"] = 2
					_apply_mob_strike(e, host, 58.0)
				elif m_bites == 2 and mb_t >= 1.54:
					e["mb_bites"] = 3
					_apply_mob_strike(e, host, 64.0)
				# If bite just killed host, kick off cleanly on this frame!
				if bool(host.get_meta("is_dead", false)):
					e["mount_dismounting"] = true
					e["mount_dismount_t"] = 0.0
					e["mount_dismount_from"] = node.position
					var side_k := Vector3(cos(host.rotation.y), 0.0, -sin(host.rotation.y)) * 3.2
					var lxk: float = clampf(host.global_position.x + side_k.x, -425.0, 425.0)
					var lzk: float = clampf(host.global_position.z + side_k.z, -425.0, 425.0)
					var lyk: float = float(main.call("_mob_ground_height_at", lxk, lzk, float(host.get_meta("base_y", host.global_position.y))))
					e["mount_dismount_to"] = Vector3(lxk, lyk, lzk)
					host.set_meta("being_mounted", false)
			else:
				# Phase 3 trigger: Kick-off dismount vault onto dry ground!
				e["mount_dismounting"] = true
				e["mount_dismount_t"] = 0.0
				e["mount_dismount_from"] = node.position
				var side_f := Vector3(cos(host.rotation.y), 0.0, -sin(host.rotation.y)) * 3.2
				var lxf: float = clampf(host.global_position.x + side_f.x, -425.0, 425.0)
				var lzf: float = clampf(host.global_position.z + side_f.z, -425.0, 425.0)
				var lyf: float = float(main.call("_mob_ground_height_at", lxf, lzf, float(host.get_meta("base_y", host.global_position.y))))
				e["mount_dismount_to"] = Vector3(lxf, lyf, lzf)
				host.set_meta("being_mounted", false)
			continue

		# 2. PREDATOR: Sư tử núi, Hổ răng kiếm, Gấu xám
		#    DAY  = calmly roam territory (unless provoked, personal-space <6m, or PEBBLE-lured)
		#    NIGHT = active nocturnal hunter (stalks Goats, Udam & Player!)
		if role == "predator":
			var tgt_node: Node3D = null
			var is_prowling: bool = (state == "prowl_noise")

			# 2a. Keep active non-player target (e.g. Udam it's fighting or Goat it's hunting at night)
			var prev_t: Variant = e.get("target", null)
			if prev_t is Node3D and is_instance_valid(prev_t) and prev_t != player:
				var pn := prev_t as Node3D
				if not bool(pn.get_meta("is_dead", false)) and pos.distance_to(pn.global_position) <= 40.0:
					tgt_node = pn
				else:
					e["target"] = null

			# 2b. Check hostile player lock (Torch scares unprovoked nocturnal predators; grass >15m breaks chase!)
			if tgt_node == null and bool(e["hostile_to_player"]) and not player_dead:
				var pdist: float = pos.distance_to(player_pos)
				if pdist > 42.0 or (player_hidden_grass and pdist > 15.0) or (player_in_haven and pdist > 10.0):
					e["hostile_to_player"] = false
					e["player_alert"] = 0.0
				elif player_has_torch and pdist <= 9.5 and not bool(e.get("provoked_by_player", false)):
					# Far Cry Primal Fire Fear: waving a burning torch keeps unprovoked night predators at bay!
					var away_f: Vector3 = pos - player_pos
					_move_mob_ground(e, away_f, 4.4, delta, 8.0, dist2_p)
					_play_mob_anim(e, "Walk", false, 0.16, 1.25)
					continue
				else:
					tgt_node = player
					if game_flow != null and game_flow.has_method("notify_combat_activity"):
						game_flow.call("notify_combat_activity", 1.5)

			# 2c. Throttled Day/Night perception
			e["sense_cd"] = float(e.get("sense_cd", 0.0)) - delta
			if tgt_node == null and float(e["sense_cd"]) <= 0.0:
				e["sense_cd"] = 0.18

				if is_night_hunting:
					# === NIGHTTIME HUNTING MODE ===
					# Priority 1: Nearby Udam enemy
					var udam_r: float = PREDATOR_UDAM_DETECT_NIGHT_PROWL if is_prowling else PREDATOR_UDAM_DETECT_NIGHT
					var near_udam := _find_nearest_udam(pos, udam_r)
					if near_udam != null:
						tgt_node = near_udam
						e["target"] = near_udam

					# Priority 2: Actively stalk Player outside safe havens (respects tall stealth grass!)
					if tgt_node == null and not player_dead and not player_in_haven and not _is_in_safe_haven(pos):
						var pdist2: float = pos.distance_to(player_pos)
						var base_pr: float = 23.0 if sp == "sabertooth" else (21.0 if sp == "lion" else 19.0)
						var eff_pr: float = base_pr
						if player_hidden_grass:
							eff_pr = 5.2
						elif player_stance == 2:
							eff_pr = base_pr * 0.55
						elif player_stance == 1:
							eff_pr = base_pr * 0.75
						if pdist2 <= eff_pr:
							var inc: float = 1.0 if pdist2 <= 7.0 else 0.42
							e["player_alert"] = minf(1.0, float(e.get("player_alert", 0.0)) + inc)
							if float(e["player_alert"]) >= 1.0:
								e["hostile_to_player"] = true
								tgt_node = player
								if game_flow != null and game_flow.has_method("notify_combat_activity"):
									game_flow.call("notify_combat_activity", 5.5)
								main.call("show_toast", "NIGHT %s SPOTTED YOU!" % String(e["display_name"]).to_upper(), Color(1.0, 0.38, 0.24))
						else:
							e["player_alert"] = maxf(0.0, float(e.get("player_alert", 0.0)) - 0.22)

					# Priority 3: Actively hunt Mountain Goats at night (or Bear / Small Rhino for big cats!)
					if tgt_node == null and not is_prowling:
						var detect_r: float = 42.0 if sp == "sabertooth" else (38.0 if sp == "lion" else 32.0)
						var goat_e: Dictionary = _find_nearest_goat(entries, pos, detect_r)
						if not goat_e.is_empty():
							tgt_node = goat_e["node"]
					if tgt_node == null and sp in ["sabertooth", "lion"]:
						var mb_n := _find_nearest_mountable_beast(entries, pos, 28.0, node)
						if mb_n != null:
							tgt_node = mb_n
				else:
					# === DAYTIME ROAMING MODE ===
					# Only clash with Udam if PEBBLE-lured right onto them, and only defend personal space (<6.2m) vs Player!
					if is_prowling:
						var near_udam_d := _find_nearest_udam(pos, PREDATOR_UDAM_DETECT_DAY_PROWL)
						if near_udam_d != null:
							tgt_node = near_udam_d
							e["target"] = near_udam_d
						elif sp in ["sabertooth", "lion"]:
							var mb_p := _find_nearest_mountable_beast(entries, pos, 22.0, node)
							if mb_p != null:
								tgt_node = mb_p
					if tgt_node == null and not is_prowling and sp in ["sabertooth", "lion"]:
						var mb_d := _find_nearest_mountable_beast(entries, pos, 14.0, node)
						if mb_d != null:
							tgt_node = mb_d
					if tgt_node == null and not player_dead and not player_in_haven and not _is_in_safe_haven(pos):
						var pdist_d: float = pos.distance_to(player_pos)
						var personal_r: float = 2.8 if player_hidden_grass else 6.2
						if pdist_d <= personal_r:
							e["player_alert"] = minf(1.0, float(e.get("player_alert", 0.0)) + 0.55)
							if float(e["player_alert"]) >= 1.0:
								e["hostile_to_player"] = true
								tgt_node = player
								if game_flow != null and game_flow.has_method("notify_combat_activity"):
									game_flow.call("notify_combat_activity", 5.0)
								main.call("show_toast", "TOO CLOSE TO %s — IT ATTACKS!" % String(e["display_name"]).to_upper(), Color(1.0, 0.52, 0.28))
						else:
							e["player_alert"] = maxf(0.0, float(e.get("player_alert", 0.0)) - 0.30)

			# Engage locked target
			if tgt_node != null and is_instance_valid(tgt_node):
				e["target"] = tgt_node
				var to_t: Vector3 = tgt_node.global_position - pos
				var dist: float = Vector2(to_t.x, to_t.z).length()
				var is_big_cat: bool = (sp in ["sabertooth", "lion"])
				if float(e["atk_cd"]) <= 0.0:
					# Case 1: MOUNT & BITE BACK (ONLY Sabertooth/Lion vs Grizzly Bear or Small Woolly Rhino!)
					if float(e.get("mount_cd", 0.0)) <= 0.0 and _can_mount_target(e, tgt_node) and dist <= 8.2 and ap_ref != null and ap_ref.has_animation("Mount_Bite"):
						e["state"] = "mount_bite"
						e["pounce_timer"] = 0.0
						e["mount_host"] = tgt_node
						e["mount_start_pos"] = node.position
						e["mount_dismounting"] = false
						e["mount_dismount_t"] = 0.0
						e["mb_bites"] = 0
						tgt_node.set_meta("being_mounted", true)
						if player.global_position.distance_to(pos) <= 68.0:
							main.call("show_toast", "%s LEAPT ONTO %s'S BACK!" % [String(e["display_name"]).to_upper(), String(tgt_node.get_meta("display_name", "BEAST")).to_upper()], Color(1.0, 0.52, 0.22))
						_play_mob_anim(e, "Mount_Bite", true, 0.08, 1.0)
						continue
					# Case 2: POUNCE & NECK BITE (Big cats vs Goats & Udam!)
					elif is_big_cat and tgt_node != player and (String(tgt_node.get_meta("species", "")) == "goat" or tgt_node.is_in_group("demo_enemies")) and dist <= 6.2 and ap_ref != null and ap_ref.has_animation("Pounce_Neck"):
						e["state"] = "pounce_neck"
						e["pounce_timer"] = 0.0
						e["pn_bites"] = 0
						e["pn_start_pos"] = node.position
						e["pounce_dir"] = Vector3(to_t.x, 0.0, to_t.z).normalized() if dist > 0.05 else Vector3.FORWARD
						node.rotation.y = atan2((e["pounce_dir"] as Vector3).x, (e["pounce_dir"] as Vector3).z)
						_play_mob_anim(e, "Pounce_Neck", true, 0.08, 1.0)
						continue
					# Case 3: Standard Pounce/Lunge vs Player or Bear/Non-mountable target
					elif dist <= (5.4 if is_big_cat else 4.6):
						e["state"] = "pounce"
						e["pounce_timer"] = 0.0
						e["pounce_did_hit"] = false
						e["pounce_dir"] = Vector3(to_t.x, 0.0, to_t.z).normalized() if dist > 0.05 else Vector3.FORWARD
						node.rotation.y = atan2((e["pounce_dir"] as Vector3).x, (e["pounce_dir"] as Vector3).z)
						_play_mob_anim(e, "Attack", true, 0.08)
						continue
				var night_boost: float = 1.12 if is_night_hunting else 1.0
				var chase_spd: float = (7.2 if sp == "sabertooth" else (6.8 if sp == "lion" else 5.8)) * night_boost
				_move_mob_ground(e, to_t, chase_spd, delta, 8.5, dist2_p)
				_play_mob_anim(e, "Run", false, 0.14, 1.05 if sp != "bear" else 0.94)
				continue

			# 2d. PROWL_TO_NOISE (Lured by thrown PEBBLE!)
			if is_prowling:
				e["noise_timer"] = float(e.get("noise_timer", 0.0)) - delta
				var npos: Vector3 = e.get("noise_pos", pos)
				var to_n: Vector3 = npos - pos
				var ndist: float = Vector2(to_n.x, to_n.z).length()
				if ndist > 2.2:
					_move_mob_ground(e, to_n, 3.8 if sp != "bear" else 3.1, delta, 6.5, dist2_p)
					_play_mob_anim(e, "Walk", false, 0.18, 1.15)
				else:
					_play_mob_anim(e, "Idle", false, 0.22)
				if float(e["noise_timer"]) <= 0.0:
					e["state"] = "wander"
					e["timer"] = randf_range(2.0, 4.0)
				continue

		# 3. NEUTRAL GIANT HERDS (Voi ma mút / Tê giác): graze in grassy meadows; charge when attacked!
		elif role == "neutral":
			var enemy_t: Variant = e["target"]
			var retaliating: bool = (state == "retaliate") or bool(e["hostile_to_player"])
			if retaliating:
				var r_tgt: Node3D = player if (bool(e["hostile_to_player"]) and not player_dead) else (enemy_t as Node3D if enemy_t is Node3D and is_instance_valid(enemy_t) else null)
				if r_tgt == null or (r_tgt != player and bool(r_tgt.get_meta("is_dead", false))) or pos.distance_to(r_tgt.global_position) > 48.0:
					e["hostile_to_player"] = false
					e["target"] = null
					e["state"] = "graze"
					e["timer"] = 3.0
				else:
					if r_tgt == player and game_flow != null and game_flow.has_method("notify_combat_activity"):
						game_flow.call("notify_combat_activity", 1.5)
					var to_r: Vector3 = r_tgt.global_position - pos
					var rd: float = Vector2(to_r.x, to_r.z).length()
					var is_eld_n: bool = bool(e.get("is_elder", false))
					var strike_r: float = (7.2 if is_eld_n else 5.4) if sp == "mammoth" else (6.0 if is_eld_n else 4.4)
					if rd <= strike_r and float(e["atk_cd"]) <= 0.0:
						e["state"] = "pounce"
						e["pounce_timer"] = 0.0
						e["pounce_did_hit"] = false
						e["pounce_dir"] = Vector3(to_r.x, 0.0, to_r.z).normalized() if rd > 0.05 else Vector3.FORWARD
						node.rotation.y = atan2((e["pounce_dir"] as Vector3).x, (e["pounce_dir"] as Vector3).z)
						_play_mob_anim(e, "Attack", true, 0.10)
					else:
						var ch_spd: float = 7.2 if sp == "mammoth" else 7.6
						_move_mob_ground(e, to_r, ch_spd, delta, 6.0, dist2_p)
						_play_mob_anim(e, "Charge" if rd > 5.5 else "Run", false, 0.16, 0.92 if sp == "mammoth" else 1.0)
					continue

		# 4. PREY (Dê núi — everywhere across the map!)
		elif role == "prey":
			# At night predators are actively hunting so goats sense danger further away!
			var flee_r: float = 20.0 if is_night_hunting else 12.5
			var pred := _find_nearest_predator(entries, pos, flee_r)
			if pred != null:
				var away: Vector3 = pos - pred.global_position
				_move_mob_ground(e, away, 5.4, delta, 9.0, dist2_p)
				_play_mob_anim(e, "Run", false, 0.14, 1.05)
				e["state"] = "flee"
				continue
			elif state == "flee":
				e["timer"] = float(e["timer"]) - delta
				var ff: Vector3 = e.get("flee_from", pos)
				if float(e["timer"]) > 0.0 and pos.distance_to(ff) < 28.0:
					_move_mob_ground(e, pos - ff, 5.2, delta, 8.5, dist2_p)
					_play_mob_anim(e, "Run", false, 0.14, 1.05)
					continue
				e["state"] = "graze"
				e["timer"] = 2.5

		# 5. CALM DEFAULT BEHAVIOR
		#    - Predators roam actively by day (~75% wander) and patrol widely at night (~82% wander)
		#    - Mammoth/Rhino herds graze densely together (~72% graze, staying near grassy herd center)
		#    - Mountain Goats graze & wander freely everywhere
		e["timer"] = float(e["timer"]) - delta
		if float(e["timer"]) <= 0.0:
			var roll: float = randf()
			var home: Vector3 = e["home"]
			var to_h: Vector3 = home - pos
			if role == "predator":
				var wander_prob: float = 0.82 if is_night_hunting else 0.74
				if roll < wander_prob:
					e["state"] = "wander"
					e["timer"] = randf_range(3.8, 7.2)
					var roam_lim: float = 64.0 if is_night_hunting else 52.0
					if Vector2(to_h.x, to_h.z).length() > roam_lim:
						e["wander_dir"] = Vector3(to_h.x, 0.0, to_h.z).normalized()
					else:
						var wa: float = randf_range(0.0, TAU)
						e["wander_dir"] = Vector3(cos(wa), 0.0, sin(wa))
				else:
					e["state"] = "idle"
					e["timer"] = randf_range(1.8, 3.6)
			elif role == "neutral":
				if roll < 0.72:
					e["state"] = "graze"
					e["timer"] = randf_range(4.2, 8.5)
				elif roll < 0.90:
					e["state"] = "wander"
					e["timer"] = randf_range(2.6, 5.0)
					# Keep Mammoth & Rhino herds tightly grouped inside their lush grassy meadow!
					if Vector2(to_h.x, to_h.z).length() > 22.0:
						e["wander_dir"] = Vector3(to_h.x, 0.0, to_h.z).normalized()
					else:
						var wa2: float = randf_range(0.0, TAU)
						e["wander_dir"] = Vector3(cos(wa2), 0.0, sin(wa2))
				else:
					e["state"] = "idle"
					e["timer"] = randf_range(2.0, 4.0)
			else:
				if roll < 0.56:
					e["state"] = "graze"
					e["timer"] = randf_range(3.2, 6.8)
				elif roll < 0.88:
					e["state"] = "wander"
					e["timer"] = randf_range(2.5, 5.2)
					if Vector2(to_h.x, to_h.z).length() > 38.0:
						e["wander_dir"] = Vector3(to_h.x, 0.0, to_h.z).normalized()
					else:
						var wa3: float = randf_range(0.0, TAU)
						e["wander_dir"] = Vector3(cos(wa3), 0.0, sin(wa3))
				else:
					e["state"] = "idle"
					e["timer"] = randf_range(1.8, 3.8)

		if String(e["state"]) == "wander":
			var is_eld_w: bool = bool(e.get("is_elder", false))
			var w_spd: float = (2.05 if is_eld_w else 1.75) if sp == "mammoth" else ((2.25 if is_eld_w else 2.0) if sp == "rhino" else (2.75 if (role == "predator" and is_night_hunting) else (2.35 if role == "predator" else 2.15)))
			var w_anim_spd: float = (0.68 if is_eld_w else 0.78) if sp == "mammoth" else ((0.76 if is_eld_w else 0.86) if sp == "rhino" else (0.94 if sp == "bear" else 1.0))
			_move_mob_ground(e, e["wander_dir"], w_spd, delta, 4.8, dist2_p)
			_play_mob_anim(e, "Walk", false, 0.22, w_anim_spd)
		elif String(e["state"]) == "graze":
			_play_mob_anim(e, "Graze", false, 0.26, 1.0)
		else:
			_play_mob_anim(e, "Idle", false, 0.24, 1.0)
