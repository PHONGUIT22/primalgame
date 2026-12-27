extends Node

# ==============================================================================
# PRIMAL PS1 — TIER 1B: OUTPOST CONTROLLER STATE MACHINE
# Per-outpost FSM:
#   HOSTILE -> ALERTED -> CLEARED_UNLIT -> CAPTURED
#   (and stealth clear: HOSTILE -> CLEARED_UNLIT -> CAPTURED!)
# Manages Udam squad, patrol routes, unlit/lit campfire state, capture rewards
# & checkpoint unlock. Scalable to additional valley camps in future phases.
# ==============================================================================

const UdamEnemyAIScript := preload("res://scripts/ai/udam_enemy_ai.gd")

signal outpost_state_changed(outpost: Node, old_state: int, new_state: int)
signal outpost_captured(outpost: Node)

enum State { HOSTILE, ALERTED, CLEARED_UNLIT, CAPTURED }

var outpost_id: String = ""
var zone_id: String = ""
var display_name: String = "Enemy Outpost"
var is_warlord_stronghold: bool = false
var warlord_spec: Dictionary = {}
var center_pos: Vector3 = Vector3.ZERO
var detect_radius: float = 115.0
var campfire_pos: Vector3 = Vector3.ZERO
var checkpoint_pos: Vector3 = Vector3.ZERO
var rewards: Dictionary = {"stone": 2, "branch": 2, "meat": 1}

var state: int = State.HOSTILE
var enemies: Array[Node] = []
var summoned_reinforcements: Array[Node] = []
var total_enemies: int = 0
var alive_enemies: int = 0
var alert_calm_timer: float = 0.0
var was_alerted_before_clear: bool = false
var war_horn_used: bool = false

var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null
var campfire_entry: Dictionary = {}
var outpost_corridor_waypoints: Array = []
var outpost_corridor_mouth: Vector3 = Vector3.ZERO
var outpost_corridor_exit_dir: Vector2 = Vector2(0.593, 0.805)


func setup(cfg: Dictionary) -> void:
	main = cfg.get("main", null)
	player = cfg.get("player", null)
	game_flow = cfg.get("game_flow", null)

	outpost_id = String(cfg.get("outpost_id", "outpost_0"))
	zone_id = String(cfg.get("zone_id", ""))
	display_name = String(cfg.get("display_name", "Glacier Outpost"))
	if game_flow != null and game_flow.has_method("is_warlord_stronghold") and bool(game_flow.call("is_warlord_stronghold", outpost_id)):
		is_warlord_stronghold = true
		warlord_spec = game_flow.call("get_warlord_spec", outpost_id)
	center_pos = cfg.get("center_pos", Vector3.ZERO)
	detect_radius = float(cfg.get("detect_radius", 115.0))
	campfire_pos = cfg.get("campfire_pos", center_pos)
	checkpoint_pos = cfg.get("checkpoint_pos", campfire_pos + Vector3(2.4, 0.2, 2.0))
	outpost_corridor_waypoints = cfg.get("corridor_waypoints", [])
	outpost_corridor_mouth = cfg.get("corridor_mouth", Vector3.ZERO)
	outpost_corridor_exit_dir = cfg.get("corridor_exit_dir", Vector2(0.593, 0.805))
	if cfg.has("rewards"):
		rewards = cfg["rewards"]

	name = "Outpost_%s" % outpost_id

	# Bind the physical campfire inside this outpost and dim it until captured!
	if game_flow != null and game_flow.has_method("find_campfire_near"):
		campfire_entry = game_flow.call("find_campfire_near", campfire_pos, 7.0)
		if not campfire_entry.is_empty():
			campfire_pos = campfire_entry["pos"]
			campfire_entry["outpost"] = self
			campfire_entry["is_friendly"] = false
			campfire_entry["display_name"] = String(cfg.get("campfire_name", "%s Bonfire" % display_name))
			game_flow.call("set_campfire_lit", campfire_entry, false)

	# Spawn squad of Udam enemies from spec list
	var squad_specs: Array = cfg.get("squad", [])
	_spawn_squad(squad_specs)

	if game_flow != null and game_flow.has_method("register_outpost"):
		game_flow.call("register_outpost", self)

	print("OUTPOST READY [", display_name, "]: enemies=", total_enemies, " campfire_bound=", (not campfire_entry.is_empty()))


func _spawn_squad(squad_specs: Array) -> void:
	enemies.clear()
	total_enemies = 0
	alive_enemies = 0

	var enemy_anim_list: Variant = main.get("enemy_anim_players") if main != null else null
	var ray_excl: Variant = main.get("ground_ray_exclude") if main != null else null

	var assigned_horn_scout: bool = false
	var has_captain_horn: bool = false
	for sp_chk in squad_specs:
		if String((sp_chk as Dictionary).get("captain_archetype", "")) == "horn_chieftain":
			has_captain_horn = true
			break
	var allow_horn_scout: bool = (not has_captain_horn and outpost_id != "glacier_canyon" and outpost_id != "ice_cave_citadel" and squad_specs.size() >= 4)

	for idx in range(squad_specs.size()):
		var spec: Dictionary = squad_specs[idx]
		var pos2: Vector2 = spec["pos"]
		var ref_y: float = float(spec.get("ref_y", 32.0))
		var skip_push: bool = bool(spec.get("skip_obstacle_push", false))
		var home_v: Vector3
		if (not skip_push) and main != null and main.has_method("_find_clear_ground_point"):
			home_v = main.call("_find_clear_ground_point", pos2, ref_y, 1.25) + Vector3(0.0, 0.06, 0.0)
		else:
			var gy_fb: float = float(main.call("_mob_ground_height_at", pos2.x, pos2.y, ref_y)) if main != null else ref_y
			home_v = Vector3(pos2.x, gy_fb + 0.06, pos2.y)
		var gy: float = home_v.y - 0.06

		var p_pts: Array[Vector3] = []
		var raw_patrol: Array = spec.get("patrol", [])
		for pp in raw_patrol:
			if pp is Vector2:
				if (not skip_push) and main != null and main.has_method("_find_clear_ground_point"):
					p_pts.append(main.call("_find_clear_ground_point", pp as Vector2, gy, 1.25) + Vector3(0.0, 0.06, 0.0))
				else:
					var pgy: float = float(main.call("_mob_ground_height_at", (pp as Vector2).x, (pp as Vector2).y, gy)) if main != null else gy
					p_pts.append(Vector3((pp as Vector2).x, pgy + 0.06, (pp as Vector2).y))

		var enemy := CharacterBody3D.new()
		enemy.set_script(UdamEnemyAIScript)
		var eclass: String = String(spec.get("enemy_class", "warrior"))
		var is_cpt: bool = bool(spec.get("is_outpost_boss", false))
		var cpt_arch: String = String(spec.get("captain_archetype", ""))
		var is_horn_scout: bool = (cpt_arch == "horn_chieftain")
		if allow_horn_scout and not assigned_horn_scout and eclass == "warrior" and not bool(spec.get("is_boss", false)) and not is_cpt:
			is_horn_scout = true
			assigned_horn_scout = true
		enemy.name = "Udam_%s_%s_%d" % [outpost_id, eclass.capitalize(), idx]
		main.add_child(enemy)

		var cfg_dict := {
			"main": main,
			"player": player,
			"game_flow": game_flow,
			"outpost": self,
			"enemy_class": eclass,
			"weapon_kind": int(spec.get("weapon_kind", 0)),
			"display_name": String(spec.get("display_name", "Krok Warlord Captain")) if is_cpt else ("Krok Horn Scout" if is_horn_scout else String(spec.get("display_name", "Krok Tanker" if eclass == "tanker" else "Krok Raider"))),
			"model_path": String(spec.get("model_path", "res://assets/characters/enemy_tanker_animated.glb" if eclass == "tanker" else "res://assets/characters/enemy_warrior_animated.glb")),
			"weapon_path": String(spec.get("weapon_path", "res://assets/weapons/weapon_heavy_club.glb" if eclass == "tanker" else "res://assets/weapons/weapon_stone_spear.glb")),
			"visual_scale": float(spec.get("visual_scale", 1.16 if eclass == "tanker" else 1.0)),
			"max_hp": float(spec.get("max_hp", 185.0 if eclass == "tanker" else 85.0)),
			"is_elite_tanker": bool(spec.get("is_elite_tanker", false)),
			"is_boss": bool(spec.get("is_boss", false)),
			"is_outpost_boss": is_cpt,
			"captain_archetype": cpt_arch,
			"captain_region": String(spec.get("captain_region", "")),
			"is_war_horn_scout": is_horn_scout,
			"boss_title": String(spec.get("boss_title", "KRAVN — ICE CAVE WARLORD")),
			"can_carry_torch": bool(spec.get("can_carry_torch", (idx % 2 == 0))) and (eclass == "warrior") and (not is_cpt),
			"home_pos": home_v,
			"home_yaw": deg_to_rad(float(spec.get("yaw_deg", 0.0))),
			"patrol_points": p_pts,
		}
		if spec.has("boss_cave_origin"):
			cfg_dict["boss_cave_origin"] = spec["boss_cave_origin"]
		if spec.has("boss_cave_mouth"):
			cfg_dict["boss_cave_mouth"] = spec["boss_cave_mouth"]
		elif outpost_corridor_mouth != Vector3.ZERO:
			cfg_dict["boss_cave_mouth"] = outpost_corridor_mouth
		if spec.has("boss_cave_exit_dir"):
			cfg_dict["boss_cave_exit_dir"] = spec["boss_cave_exit_dir"]
		elif not outpost_corridor_waypoints.is_empty():
			cfg_dict["boss_cave_exit_dir"] = outpost_corridor_exit_dir
		var raw_cw_src: Array = spec["boss_corridor_waypoints"] if spec.has("boss_corridor_waypoints") else outpost_corridor_waypoints
		if not raw_cw_src.is_empty():
			var cw3: Array[Vector3] = []
			var prev_y: float = gy
			for cw in raw_cw_src:
				if cw is Vector2:
					var c2: Vector2 = cw
					var cgy: float = float(main.call("_mob_ground_height_at", c2.x, c2.y, prev_y)) if main != null else prev_y
					prev_y = cgy
					cw3.append(Vector3(c2.x, cgy + 0.06, c2.y))
				elif cw is Vector3:
					cw3.append(cw as Vector3)
			cfg_dict["boss_corridor_waypoints"] = cw3
		enemy.call("configure", cfg_dict)

		if ray_excl is Array:
			(ray_excl as Array).append(enemy.get_rid())
		if enemy_anim_list is Array and enemy.has_method("get_anim_player"):
			var ap: AnimationPlayer = enemy.call("get_anim_player")
			if ap != null:
				(enemy_anim_list as Array).append({"ap": ap, "kind": eclass})

		enemy.connect("enemy_died", _on_enemy_died)
		enemy.connect("enemy_alerted", _on_enemy_alerted)
		enemies.append(enemy)
		total_enemies += 1
		alive_enemies += 1

	# Prevent Boss Kravn & Heavy Juggernauts from physically jamming each other inside narrow Ice Cave corridors
	# (soft steering separation still keeps them cleanly spaced apart visually!).
	if not outpost_corridor_waypoints.is_empty():
		for i in range(enemies.size()):
			var ea := enemies[i] as PhysicsBody3D
			if ea == null:
				continue
			for j in range(i + 1, enemies.size()):
				var eb := enemies[j] as PhysicsBody3D
				if eb != null:
					ea.add_collision_exception_with(eb)


func _set_state(new_state: int) -> void:
	if state == new_state:
		return
	var prev: int = state
	state = new_state
	outpost_state_changed.emit(self, prev, new_state)


func _on_enemy_alerted(_enemy: Node, _target: Node3D) -> void:
	if state == State.HOSTILE:
		was_alerted_before_clear = true
		alert_calm_timer = 12.0
		_set_state(State.ALERTED)
	elif state == State.ALERTED:
		was_alerted_before_clear = true
		alert_calm_timer = 12.0


func _on_enemy_died(_enemy: Node) -> void:
	var alive: int = 0
	for e in enemies:
		if is_instance_valid(e) and not bool(e.get_meta("is_dead", false)):
			alive += 1
	alive_enemies = alive
	if alive_enemies <= 0 and state in [State.HOSTILE, State.ALERTED]:
		_set_state(State.CLEARED_UNLIT)
		if game_flow != null and game_flow.has_method("clear_ghost_combat_if_safe"):
			game_flow.call("clear_ghost_combat_if_safe")
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "%s CLEARED — PRESS E AT BONFIRE" % display_name.to_upper(), Color(1.0, 0.88, 0.42))


func _process(delta: float) -> void:
	if state != State.ALERTED:
		return
	var any_fighting: bool = false
	for e in enemies:
		if is_instance_valid(e) and not bool(e.get_meta("is_dead", false)):
			if e.has_method("get_threat_level") and int(e.call("get_threat_level")) >= 2:
				any_fighting = true
				break
	if any_fighting:
		alert_calm_timer = 12.0
	else:
		alert_calm_timer -= delta
		if alert_calm_timer <= 0.0:
			_set_state(State.HOSTILE)


func is_captured() -> bool:
	return state == State.CAPTURED


func is_player_inside(ppos: Vector3) -> bool:
	return Vector2(ppos.x - center_pos.x, ppos.z - center_pos.z).length() <= detect_radius


func get_checkpoint_position() -> Vector3:
	return checkpoint_pos


func get_campfire_interact_info(ppos: Vector3) -> Dictionary:
	if absf(ppos.y - campfire_pos.y) > 3.4:
		return {}
	var max_r: float = 5.8 if bool(campfire_entry.get("is_pyre", false)) else 4.8
	var dx: float = ppos.x - campfire_pos.x
	var dz: float = ppos.z - campfire_pos.z
	if (dx * dx + dz * dz) > (max_r * max_r):
		return {}
	if state == State.CLEARED_UNLIT:
		return {
			"kind": "campfire_capture",
			"outpost": self,
			"label": "E  Light Bonfire to Claim %s" % display_name,
		}
	elif state in [State.HOSTILE, State.ALERTED]:
		return {
			"kind": "campfire_locked",
			"outpost": self,
			"label": "%d Krok Remaining — Clear Outpost First" % alive_enemies,
		}
	return {}


func try_light_and_capture(p_player: CharacterBody3D) -> bool:
	if state != State.CLEARED_UNLIT:
		return false
	_set_state(State.CAPTURED)

	if not campfire_entry.is_empty() and game_flow != null:
		campfire_entry["is_friendly"] = true
		game_flow.call("set_campfire_lit", campfire_entry, true)
	AudioManager.play_sfx_2d("ui/ui_campfire_light", 0.0, 0.05, 0.5)
	AudioManager.play_music_stinger("music/mus_outpost_captured", -1.0)

	var is_ghost: bool = not was_alerted_before_clear
	if p_player != null:
		for item_id in rewards.keys():
			p_player.call("add_item", String(item_id), int(rewards[item_id]))
		if is_ghost:
			p_player.call("add_item", "meat", 1)
			p_player.call("add_item", "stone", 2)
			p_player.call("add_item", "branch", 2)

	if game_flow != null and game_flow.has_method("notify_outpost_captured"):
		game_flow.call("notify_outpost_captured", self, false)
	if game_flow != null and game_flow.has_method("clear_ghost_combat_if_safe"):
		game_flow.call("clear_ghost_combat_if_safe")

	if main != null and main.has_method("show_toast"):
		if is_ghost:
			main.call("show_toast", "GHOST LIBERATION · %s (+2 TOTEM PTS · FAST TRAVEL UNLOCKED)" % display_name.to_upper(), Color(1.0, 0.90, 0.42))
		else:
			main.call("show_toast", "%s CLAIMED (+1 TOTEM PT · FAST TRAVEL UNLOCKED)" % display_name.to_upper(), Color(0.58, 0.98, 0.56))

	outpost_captured.emit(self)
	return true


func restore_captured_state() -> void:
	# Silently restore CAPTURED state when loading a saved game (no duplicate rewards/toasts)
	_set_state(State.CAPTURED)
	alive_enemies = 0
	for e in enemies:
		if not is_instance_valid(e):
			continue
		e.set_meta("is_dead", true)
		e.set("hp", 0.0)
		e.set("state", 9) # State.DEAD
		e.visible = false
		e.set_physics_process(false)
		if game_flow != null and game_flow.has_method("unregister_enemy"):
			game_flow.call("unregister_enemy", e)
	if not campfire_entry.is_empty() and game_flow != null:
		campfire_entry["is_friendly"] = true
		game_flow.call("set_campfire_lit", campfire_entry, true)
	if game_flow != null and game_flow.has_method("notify_outpost_captured"):
		game_flow.call("notify_outpost_captured", self, true)


func respawn_at_dawn_if_uncaptured(player_pos: Vector3) -> int:
	# CAPTURED outposts stay permanently friendly! Uncaptured camps receive dawn reinforcements
	# (unless player is sleeping literally inside the uncaptured camp center <26m).
	if state == State.CAPTURED:
		return 0
	if Vector2(player_pos.x - center_pos.x, player_pos.z - center_pos.z).length() < 26.0:
		return 0
	var revived_n: int = 0
	var count_alive: int = 0
	for e in enemies:
		if not is_instance_valid(e):
			continue
		var was_dead: bool = bool(e.get_meta("is_dead", false))
		if was_dead:
			if e.has_method("revive_at_safe_spot"):
				e.call("revive_at_safe_spot", player_pos, 34.0)
			elif e.has_method("revive_at_home"):
				e.call("revive_at_home")
			revived_n += 1
		if not bool(e.get_meta("is_dead", false)):
			count_alive += 1
	alive_enemies = count_alive
	if alive_enemies > 0:
		alert_calm_timer = 0.0
		was_alerted_before_clear = false
		war_horn_used = false
		_set_state(State.HOSTILE)
	return revived_n


func spawn_scout_reinforcements(scout_node: Node3D, target_node: Node3D) -> Array[Node]:
	var spawned: Array[Node] = []
	if war_horn_used or state == State.CAPTURED or main == null or not is_instance_valid(main):
		return spawned
	war_horn_used = true
	var anchor: Vector3 = campfire_pos if campfire_pos != Vector3.ZERO else center_pos
	var is_bork_call: bool = (scout_node != null and String(scout_node.get("captain_archetype")) == "horn_chieftain")
	var offsets: Array = [Vector2(-7.5, -5.0), Vector2(7.5, 5.0), Vector2(0.0, -8.5)] if is_bork_call else [Vector2(-7.5, -5.0), Vector2(7.5, 5.0)]
	var ray_excl: Variant = main.get("ground_ray_exclude")
	for i in range(offsets.size()):
		var off: Vector2 = offsets[i]
		var sx: float = anchor.x + off.x
		var sz: float = anchor.z + off.y
		var home_v: Vector3
		if main.has_method("_find_clear_ground_point"):
			home_v = main.call("_find_clear_ground_point", Vector2(sx, sz), anchor.y, 1.25) + Vector3(0.0, 0.06, 0.0)
		else:
			var sgy: float = float(main.call("_mob_ground_height_at", sx, sz, anchor.y))
			home_v = Vector3(sx, sgy + 0.06, sz)
		var raider := CharacterBody3D.new()
		raider.set_script(UdamEnemyAIScript)
		raider.name = "Udam_%s_Reinforce_%d_%d" % [outpost_id, i, Time.get_ticks_msec() % 10000]
		main.add_child(raider)
		var w_kind: int = 0 if (i == 0) else 1
		var cfg_d := {
			"main": main,
			"player": player,
			"game_flow": game_flow,
			"outpost": self,
			"enemy_class": "warrior",
			"weapon_kind": w_kind,
			"display_name": "Krok Reinforcement",
			"model_path": "res://assets/characters/enemy_warrior_animated.glb",
			"weapon_path": "res://assets/weapons/weapon_stone_spear.glb" if w_kind == 0 else "res://assets/weapons/weapon_stone_knife.glb",
			"visual_scale": 1.0,
			"max_hp": 90.0,
			"can_carry_torch": false,
			"home_pos": home_v,
			"home_yaw": scout_node.rotation.y if scout_node != null else 0.0,
			"patrol_points": [home_v, anchor],
		}
		raider.call("configure", cfg_d)
		raider.set_meta("is_boss_summon", true)
		if ray_excl is Array:
			(ray_excl as Array).append(raider.get_rid())
		raider.connect("enemy_died", _on_enemy_died)
		raider.connect("enemy_alerted", _on_enemy_alerted)
		enemies.append(raider)
		summoned_reinforcements.append(raider)
		total_enemies += 1
		alive_enemies += 1
		if target_node != null and is_instance_valid(target_node) and raider.has_method("force_alert_on"):
			raider.call("force_alert_on", target_node)
		spawned.append(raider)
	if main.has_method("show_toast"):
		main.call("show_toast", "WAR-HORN SOUNDED — +2 KROK REINFORCEMENTS!", Color(1.0, 0.36, 0.22))
	return spawned


func spawn_boss_reinforcements(boss_node: Node3D, target_node: Node3D) -> Array[Node]:
	var spawned: Array[Node] = []
	if main == null or not is_instance_valid(main) or boss_node == null:
		return spawned
	var anchor: Vector3 = boss_node.get("boss_cave_origin") if boss_node.get("boss_cave_origin") is Vector3 else campfire_pos
	var specs := [
		{
			"weapon_kind": 0,
			"display_name": "Krok Frost Spear Raider",
			"weapon_path": "res://assets/weapons/weapon_stone_spear.glb",
			"max_hp": 115.0,
			"offset": Vector2(-2.2, -1.6),
		},
		{
			"weapon_kind": 1,
			"display_name": "Krok Frost Knife Raider",
			"weapon_path": "res://assets/weapons/weapon_stone_knife.glb",
			"max_hp": 105.0,
			"offset": Vector2(2.2, -1.4),
		},
	]
	var ray_excl: Variant = main.get("ground_ray_exclude")
	var cw3: Array[Vector3] = []
	var boss_cw: Variant = boss_node.get("boss_corridor_waypoints")
	if boss_cw is Array:
		for wp in boss_cw:
			if wp is Vector3:
				cw3.append(wp as Vector3)

	for i in range(specs.size()):
		var sp: Dictionary = specs[i]
		var off: Vector2 = sp["offset"]
		var sx: float = anchor.x + off.x
		var sz: float = anchor.z + off.y
		var sgy: float = float(main.call("_mob_ground_height_at", sx, sz, anchor.y))
		var home_v := Vector3(sx, sgy + 0.08, sz)
		var raider := CharacterBody3D.new()
		raider.set_script(UdamEnemyAIScript)
		raider.name = "Udam_%s_WarHorn_%d_%d" % [outpost_id, i, Time.get_ticks_msec() % 10000]
		main.add_child(raider)
		var cfg_d := {
			"main": main,
			"player": player,
			"game_flow": game_flow,
			"outpost": self,
			"enemy_class": "warrior",
			"weapon_kind": int(sp["weapon_kind"]),
			"display_name": String(sp["display_name"]),
			"model_path": "res://assets/characters/enemy_warrior_animated.glb",
			"weapon_path": String(sp["weapon_path"]),
			"visual_scale": 1.04,
			"max_hp": float(sp["max_hp"]),
			"is_cave_guard": true,
			"can_carry_torch": false,
			"home_pos": home_v,
			"home_yaw": boss_node.rotation.y,
			"patrol_points": [home_v, boss_node.global_position],
			"boss_cave_mouth": outpost_corridor_mouth,
			"boss_cave_exit_dir": outpost_corridor_exit_dir,
			"boss_corridor_waypoints": cw3,
		}
		raider.call("configure", cfg_d)
		raider.set_meta("is_boss_summon", true)
		if ray_excl is Array:
			(ray_excl as Array).append(raider.get_rid())
		# Collision exceptions with all outpost enemies so narrow Ice Cave never jams!
		for existing in enemies:
			if is_instance_valid(existing) and existing is PhysicsBody3D:
				raider.add_collision_exception_with(existing as PhysicsBody3D)
		for prev_s in spawned:
			if is_instance_valid(prev_s) and prev_s is PhysicsBody3D:
				raider.add_collision_exception_with(prev_s as PhysicsBody3D)
		raider.connect("enemy_died", _on_enemy_died)
		raider.connect("enemy_alerted", _on_enemy_alerted)
		enemies.append(raider)
		summoned_reinforcements.append(raider)
		total_enemies += 1
		alive_enemies += 1
		if target_node != null and is_instance_valid(target_node) and raider.has_method("force_alert_on"):
			raider.call("force_alert_on", target_node)
		spawned.append(raider)
	return spawned


func clear_boss_reinforcements() -> void:
	if summoned_reinforcements.is_empty():
		return
	for r in summoned_reinforcements:
		if is_instance_valid(r):
			enemies.erase(r)
			total_enemies = maxi(0, total_enemies - 1)
			if game_flow != null and game_flow.has_method("unregister_enemy"):
				game_flow.call("unregister_enemy", r)
			r.queue_free()
	summoned_reinforcements.clear()
	var alive: int = 0
	for e in enemies:
		if is_instance_valid(e) and not bool(e.get_meta("is_dead", false)):
			alive += 1
	alive_enemies = alive


func reset_if_uncaptured() -> void:
	if state == State.CAPTURED or state == State.CLEARED_UNLIT:
		return
	clear_boss_reinforcements()
	var count_alive: int = 0
	for e in enemies:
		if not is_instance_valid(e):
			continue
		if e.has_method("revive_at_home"):
			e.call("revive_at_home")
		elif e.has_method("reset_to_home"):
			e.call("reset_to_home")
		if not bool(e.get_meta("is_dead", false)):
			count_alive += 1
	alive_enemies = count_alive
	alert_calm_timer = 0.0
	was_alerted_before_clear = false
	war_horn_used = false
	_set_state(State.HOSTILE)


func force_reset_for_replay(hp_mult: float = 1.2) -> void:
	clear_boss_reinforcements()
	if not campfire_entry.is_empty() and game_flow != null:
		campfire_entry["is_friendly"] = false
		game_flow.call("set_campfire_lit", campfire_entry, false)
	var count_alive: int = 0
	for e in enemies:
		if not is_instance_valid(e):
			continue
		var base_h: float = float(e.get_meta("base_max_hp", float(e.get("max_hp"))))
		e.set_meta("base_max_hp", base_h)
		var scaled_h: float = roundf(base_h * hp_mult)
		e.set("max_hp", scaled_h)
		e.set_meta("max_hp", scaled_h)
		e.set("hp", scaled_h)
		e.set_meta("hp", scaled_h)
		e.set_meta("is_dead", false)
		e.visible = true
		e.set_physics_process(true)
		if game_flow != null and game_flow.has_method("register_enemy"):
			game_flow.call("register_enemy", e)
		if e.has_method("revive_at_home"):
			e.call("revive_at_home")
		elif e.has_method("reset_to_home"):
			e.call("reset_to_home")
		count_alive += 1
	alive_enemies = count_alive
	alert_calm_timer = 0.0
	was_alerted_before_clear = false
	war_horn_used = false
	_set_state(State.HOSTILE)


func get_hud_status() -> Dictionary:
	var killed: int = total_enemies - alive_enemies
	match state:
		State.HOSTILE:
			return {
				"title": "%s  %d/%d" % [display_name.to_upper(), killed, total_enemies],
				"sub": "",
				"color": Color(1.0, 0.86, 0.52),
			}
		State.ALERTED:
			return {
				"title": "%s  ALERTED · %d/%d" % [display_name.to_upper(), killed, total_enemies],
				"sub": "",
				"color": Color(1.0, 0.40, 0.28),
			}
		State.CLEARED_UNLIT:
			return {
				"title": "%s  CLEARED — LIGHT BONFIRE" % display_name.to_upper(),
				"sub": "",
				"color": Color(1.0, 0.94, 0.46),
			}
		State.CAPTURED:
			return {
				"title": "%s  CLAIMED" % display_name.to_upper(),
				"sub": "",
				"color": Color(0.60, 0.96, 0.56),
			}
	return {}
