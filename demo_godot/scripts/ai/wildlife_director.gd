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
		node.set_meta("hp", max_hp_v)
		node.set_meta("is_dead", false)
		node.set_meta("skinned", false)
		node.set_meta("base_y", gy)
		node.global_position = Vector3(spawn_xz.x, gy, spawn_xz.y)
		node.rotation = Vector3(0.0, randf_range(0.0, TAU), 0.0)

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
			if d <= eff_r and state != "pounce" and state != "retaliate":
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
				e["state"] = "dead"
				e["target"] = null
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
					main.call("show_toast", "%s nổi giận và lao lại tấn công!" % String(e["display_name"]), Color(1.0, 0.62, 0.26))
			elif role == "prey":
				e["state"] = "flee"
				e["flee_from"] = attacker.global_position if attacker != null else mob.global_position
				e["timer"] = 4.0
			return


func _play_mob_anim(e: Dictionary, anim_name: String, force: bool = false, blend: float = 0.16) -> void:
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
	if not force and String(e["cur_anim"]) == target and ap.is_playing():
		return
	e["cur_anim"] = target
	ap.play(target, blend)


func _move_mob_ground(e: Dictionary, dir: Vector3, speed: float, delta: float, turn_rate: float = 7.0) -> void:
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
	e["step_acc"] = float(e["step_acc"]) + delta
	if float(e["step_acc"]) >= 0.14:
		e["step_acc"] = 0.0
		var gy: float = float(main.call("_mob_ground_height_at", nx, nz, float(node.get_meta("base_y", node.position.y))))
		node.set_meta("base_y", gy)
	var base_y: float = float(node.get_meta("base_y", node.position.y))
	node.position.y = lerpf(node.position.y, base_y, clampf(12.0 * delta, 0.0, 1.0))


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
		if beast_vs_udam_toast_cd <= 0.0 and player.global_position.distance_to(an.global_position) <= 58.0:
			beast_vs_udam_toast_cd = 6.5
			main.call("show_toast", "%s đang vồ cắn %s!" % [String(attacker_e["display_name"]), String(target_node.get_meta("display_name", "Udam"))], Color(1.0, 0.72, 0.34))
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
			main.call("show_toast", "Màn đêm buông xuống — Sư tử núi, Hổ răng kiếm và Gấu bắt đầu đi săn mồi!", Color(1.0, 0.54, 0.30))
		else:
			main.call("show_toast", "Bình minh ló rạng — Thú săn mồi quay về lang thang.", Color(0.96, 0.88, 0.56))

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

		# Mid-distance AI tick throttling (112m..138m): visible but skips per-frame raycasts!
		if dist2_p > lod_d2 and state in ["idle", "graze", "wander"] and e.get("target", null) == null:
			var lod_t: float = float(e.get("lod_cd", 0.0)) - delta
			if lod_t > 0.0:
				e["lod_cd"] = lod_t
				continue
			e["lod_cd"] = 0.40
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
				_move_mob_ground(e, pdir, lunge_spd, delta, 12.0)
				pos = node.global_position
			if not bool(e["pounce_did_hit"]) and pt >= (0.42 if is_big else 0.48):
				e["pounce_did_hit"] = true
				var reach: float = 5.8 if sp == "mammoth" else (4.8 if sp == "rhino" else 4.4)
				if tgt is Node3D and is_instance_valid(tgt):
					var tn := tgt as Node3D
					var hdist: float = Vector2(pos.x - tn.global_position.x, pos.z - tn.global_position.z).length()
					if hdist <= reach and absf(pos.y - tn.global_position.y) <= 3.6:
						var dmg: float = 32.0 if sp == "mammoth" else (24.0 if sp == "rhino" else (55.0 if tn != player else (26.0 if sp == "bear" else 20.0)))
						_apply_mob_strike(e, tn, dmg)
			var dur: float = 1.48 if is_big else 1.34
			if pt >= dur:
				e["atk_cd"] = (1.8 if is_big else (1.15 if is_night_hunting else 1.45))
				var keep_tgt: Variant = e.get("target", null)
				var keep_fighting: bool = bool(e["hostile_to_player"]) or (keep_tgt is Node3D and is_instance_valid(keep_tgt) and keep_tgt != player and not bool((keep_tgt as Node3D).get_meta("is_dead", false)))
				e["state"] = "retaliate" if keep_fighting else ("wander" if role == "predator" else "graze")
				e["timer"] = randf_range(1.6, 3.4)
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
					_move_mob_ground(e, away_f, 4.4, delta, 8.0)
					_play_mob_anim(e, "Walk", false, 0.16)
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
								main.call("show_toast", "%s săn đêm đã phát hiện bạn!" % String(e["display_name"]), Color(1.0, 0.38, 0.24))
						else:
							e["player_alert"] = maxf(0.0, float(e.get("player_alert", 0.0)) - 0.22)

					# Priority 3: Actively hunt Mountain Goats at night!
					if tgt_node == null and not is_prowling:
						var detect_r: float = 42.0 if sp == "sabertooth" else (38.0 if sp == "lion" else 32.0)
						var goat_e: Dictionary = _find_nearest_goat(entries, pos, detect_r)
						if not goat_e.is_empty():
							tgt_node = goat_e["node"]
				else:
					# === DAYTIME ROAMING MODE ===
					# Only clash with Udam if PEBBLE-lured right onto them, and only defend personal space (<6.2m) vs Player!
					if is_prowling:
						var near_udam_d := _find_nearest_udam(pos, PREDATOR_UDAM_DETECT_DAY_PROWL)
						if near_udam_d != null:
							tgt_node = near_udam_d
							e["target"] = near_udam_d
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
								main.call("show_toast", "Bạn tiến quá sát %s — nó quay lại tấn công!" % String(e["display_name"]), Color(1.0, 0.52, 0.28))
						else:
							e["player_alert"] = maxf(0.0, float(e.get("player_alert", 0.0)) - 0.30)

			# Engage locked target
			if tgt_node != null and is_instance_valid(tgt_node):
				e["target"] = tgt_node
				var to_t: Vector3 = tgt_node.global_position - pos
				var dist: float = Vector2(to_t.x, to_t.z).length()
				if dist <= 4.6 and float(e["atk_cd"]) <= 0.0:
					e["state"] = "pounce"
					e["pounce_timer"] = 0.0
					e["pounce_did_hit"] = false
					e["pounce_dir"] = Vector3(to_t.x, 0.0, to_t.z).normalized() if dist > 0.05 else Vector3.FORWARD
					node.rotation.y = atan2((e["pounce_dir"] as Vector3).x, (e["pounce_dir"] as Vector3).z)
					_play_mob_anim(e, "Attack", true, 0.08)
					continue
				else:
					var night_boost: float = 1.12 if is_night_hunting else 1.0
					var chase_spd: float = (7.2 if sp == "sabertooth" else (6.8 if sp == "lion" else 5.8)) * night_boost
					_move_mob_ground(e, to_t, chase_spd, delta, 8.5)
					_play_mob_anim(e, "Run", false, 0.14)
					continue

			# 2d. PROWL_TO_NOISE (Lured by thrown PEBBLE!)
			if is_prowling:
				e["noise_timer"] = float(e.get("noise_timer", 0.0)) - delta
				var npos: Vector3 = e.get("noise_pos", pos)
				var to_n: Vector3 = npos - pos
				var ndist: float = Vector2(to_n.x, to_n.z).length()
				if ndist > 2.2:
					_move_mob_ground(e, to_n, 3.8 if sp != "bear" else 3.1, delta, 6.5)
					_play_mob_anim(e, "Walk", false, 0.18)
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
					var strike_r: float = 5.4 if sp == "mammoth" else 4.4
					if rd <= strike_r and float(e["atk_cd"]) <= 0.0:
						e["state"] = "pounce"
						e["pounce_timer"] = 0.0
						e["pounce_did_hit"] = false
						e["pounce_dir"] = Vector3(to_r.x, 0.0, to_r.z).normalized() if rd > 0.05 else Vector3.FORWARD
						node.rotation.y = atan2((e["pounce_dir"] as Vector3).x, (e["pounce_dir"] as Vector3).z)
						_play_mob_anim(e, "Attack", true, 0.10)
					else:
						var ch_spd: float = 7.2 if sp == "mammoth" else 7.6
						_move_mob_ground(e, to_r, ch_spd, delta, 6.0)
						_play_mob_anim(e, "Charge" if rd > 5.5 else "Run", false, 0.16)
					continue

		# 4. PREY (Dê núi — everywhere across the map!)
		elif role == "prey":
			# At night predators are actively hunting so goats sense danger further away!
			var flee_r: float = 20.0 if is_night_hunting else 12.5
			var pred := _find_nearest_predator(entries, pos, flee_r)
			if pred != null:
				var away: Vector3 = pos - pred.global_position
				_move_mob_ground(e, away, 5.4, delta, 9.0)
				_play_mob_anim(e, "Run", false, 0.14)
				e["state"] = "flee"
				continue
			elif state == "flee":
				e["timer"] = float(e["timer"]) - delta
				var ff: Vector3 = e.get("flee_from", pos)
				if float(e["timer"]) > 0.0 and pos.distance_to(ff) < 28.0:
					_move_mob_ground(e, pos - ff, 5.2, delta, 8.5)
					_play_mob_anim(e, "Run", false, 0.14)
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
			var w_spd: float = 1.75 if sp == "mammoth" else (2.0 if sp == "rhino" else (2.75 if (role == "predator" and is_night_hunting) else (2.35 if role == "predator" else 2.15)))
			_move_mob_ground(e, e["wander_dir"], w_spd, delta, 4.8)
			_play_mob_anim(e, "Walk", false, 0.22)
		elif String(e["state"]) == "graze":
			_play_mob_anim(e, "Graze", false, 0.26)
		else:
			_play_mob_anim(e, "Idle", false, 0.24)
