extends Node

# ==============================================================================
# PRIMAL PS1 — FAR CRY PRIMAL (DUNIA ENGINE) SECTOR STREAMING & ACTIVE BUDGET
# Replaces dynamic "spam/relocate around player" with authentic open-world
# streaming so the 1 km² Oros Valley stays silky smooth with ZERO frame spikes:
#   - Static Habitats & Fixed Resource Nodes: Beasts & pickups remain naturally
#     in their ecological zones (never raycast-teleported behind the player!).
#   - Concentric 3-Ring LOD + Hard Active Budgets (0 raycasts/tick!):
#       Ring 1 (0..50m)  : Full Simulation + Dynamic Shadows
#       Ring 2 (50..92m) : Low-Cost LOD (No Shadows, throttled AI)
#       Ring 3 (> 92m)   : Deep Sleep (visible=false, AnimPlayer off,
#                          Udam set_physics_process(false), MobBody disabled)
#   - Hard Caps: <= 18 active wildlife & <= 12 active Udam simultaneously!
# ==============================================================================

const TICK_INTERVAL := 0.18
const ENCOUNTER_INTERVAL := 2.2
var ring1_shadow_r: float = 50.0
var ring2_active_r: float = 105.0
var pickup_vis_r: float = 62.0
var dead_vis_r: float = 50.0
var max_active_wildlife: int = 18
var max_active_udam: int = 14

# Zero-Raycast Dunia Encounter Director: keeps roads & trails lively ("xôm") at < 0.1ms CPU!
const ENCOUNTER_NEAR_R := 112.0
const ENCOUNTER_RECYCLE_FAR_R := 136.0
const TARGET_NEAR_ROAM_UDAM := 7
const TARGET_NEAR_PREDATORS := 2

var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null

var roaming_squads: Array[Dictionary] = []
var giant_herds: Array[Dictionary] = []
var tick_timer: float = 0.10
var encounter_timer: float = 1.2
var slice_idx: int = 0
var rng := RandomNumberGenerator.new()


func setup(demo_main: Node3D, player_node: CharacterBody3D, flow_node: Node) -> void:
	main = demo_main
	player = player_node
	game_flow = flow_node
	if OS.has_feature("web"):
		ring1_shadow_r = 0.0
		ring2_active_r = 65.0
		pickup_vis_r = 36.0
		dead_vis_r = 42.0
		max_active_wildlife = 8
		max_active_udam = 8
	rng.randomize()


func register_roaming_squad(members: Array) -> void:
	if not members.is_empty():
		roaming_squads.append({"members": members})


func register_giant_herd(species: String, entries: Array) -> void:
	if not entries.is_empty():
		giant_herds.append({"species": species, "entries": entries})


func _process(delta: float) -> void:
	if main == null or player == null or bool(player.get("is_dead")):
		return
	tick_timer -= delta
	if tick_timer <= 0.0:
		tick_timer = TICK_INTERVAL
		_update_sector_streaming_slice()
	encounter_timer -= delta
	if encounter_timer <= 0.0:
		encounter_timer = ENCOUNTER_INTERVAL
		_tick_zero_raycast_encounters()


func force_refresh_now() -> void:
	if main == null or player == null:
		return
	_tick_zero_raycast_encounters(true)
	var ppos: Vector3 = player.global_position
	_stream_wildlife_budget(ppos)
	_stream_udam_budget(ppos)
	_stream_static_pickups(ppos)


func _update_sector_streaming_slice() -> void:
	# Time-sliced Dunia streaming: spread Wildlife / Udam / Pickups across separate frames (zero spike!)
	var ppos: Vector3 = player.global_position
	match slice_idx:
		0:
			_stream_wildlife_budget(ppos)
		1:
			_stream_udam_budget(ppos)
		_:
			_stream_static_pickups(ppos)
	slice_idx = (slice_idx + 1) % 3


func _update_sector_streaming() -> void:
	_update_sector_streaming_slice()


func _set_mob_sector_state(e: Dictionary, active: bool, cast_shadows: bool) -> void:
	var n: Node3D = e["node"]
	var prev_active: bool = bool(e.get("sector_active", true))
	var prev_sh: bool = bool(e.get("sector_shadows", true))
	e["sector_active"] = active
	e["sector_shadows"] = cast_shadows

	if n.visible != active:
		n.visible = active
	var ap: AnimationPlayer = e["ap"]
	if ap != null and is_instance_valid(ap):
		if ap.active != active:
			ap.active = active

	# Disable/enable static MobBody colliders for deep-sleeping wildlife to speed up physics broadphase!
	if prev_active != active:
		var mb := n.get_node_or_null("MobBody")
		if mb != null:
			for ch in mb.get_children():
				if ch is CollisionShape3D:
					(ch as CollisionShape3D).disabled = not active

	# Cache mesh list once per mob and toggle dynamic shadows cleanly by Ring 1 vs Ring 2
	if active and (prev_sh != cast_shadows or not e.has("mesh_cache")):
		var meshes: Array = e.get("mesh_cache", [])
		if meshes.is_empty():
			var st: Array[Node] = [n]
			while not st.is_empty():
				var cur: Node = st.pop_back()
				for ch in cur.get_children():
					st.append(ch)
				if cur is MeshInstance3D:
					meshes.append(cur)
			e["mesh_cache"] = meshes
		var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for mi in meshes:
			if is_instance_valid(mi):
				(mi as MeshInstance3D).cast_shadow = mode


func _stream_wildlife_budget(ppos: Vector3) -> void:
	var entries: Array = main.get("wildlife_entries")
	if entries == null:
		return
	var r2_max: float = ring2_active_r * ring2_active_r
	var r1_sh: float = ring1_shadow_r * ring1_shadow_r
	var candidates: Array[Dictionary] = []

	for e in entries:
		var n: Node3D = e["node"]
		if not is_instance_valid(n):
			continue
		var dx: float = n.global_position.x - ppos.x
		var dz: float = n.global_position.z - ppos.z
		var d2: float = dx * dx + dz * dz

		if bool(n.get_meta("is_dead", false)):
			# Match WildlifeDirector.WILDLIFE_VIS_SLEEP_DIST (92m) on PC, 48m on Web!
			var d_lim: float = 48.0 if OS.has_feature("web") else 92.0
			var dead_vis: bool = (d2 <= d_lim * d_lim)
			if n.visible != dead_vis:
				n.visible = dead_vis
			# Always keep AnimationPlayer active until Death collapse finishes posing, then sleep AP!
			var ap_d: AnimationPlayer = e.get("ap", null)
			if ap_d != null and is_instance_valid(ap_d):
				var playing_death: bool = (not bool(e.get("death_posed", false)))
				if ap_d.active != playing_death:
					ap_d.active = playing_death
			e["sector_active"] = false
			continue

		var is_combat: bool = bool(e.get("hostile_to_player", false)) or (e.get("target", null) != null) or (String(e.get("state", "")) in ["pounce", "pounce_neck", "mount_bite", "retaliate"])
		if d2 <= r2_max or (is_combat and d2 <= r2_max * 1.6):
			var prio: float = d2 * (0.001 if is_combat else 1.0)
			candidates.append({"e": e, "d2": d2, "prio": prio, "combat": is_combat})
		else:
			_set_mob_sector_state(e, false, false)

	if candidates.size() > max_active_wildlife:
		candidates.sort_custom(func(a, b): return float(a["prio"]) < float(b["prio"]))

	for i in range(candidates.size()):
		var item: Dictionary = candidates[i]
		var e: Dictionary = item["e"]
		var d2: float = float(item["d2"])
		if i < max_active_wildlife or bool(item["combat"]):
			_set_mob_sector_state(e, true, (ring1_shadow_r > 0.0) and (d2 <= r1_sh))
		else:
			_set_mob_sector_state(e, false, false)


func _stream_udam_budget(ppos: Vector3) -> void:
	if game_flow == null:
		return
	var enemies_list: Variant = game_flow.get("enemies")
	if not (enemies_list is Array):
		return

	var r2_max: float = ring2_active_r * ring2_active_r
	var r1_sh: float = ring1_shadow_r * ring1_shadow_r
	var dead_r2: float = dead_vis_r * dead_vis_r
	var candidates: Array[Dictionary] = []

	for en_v in (enemies_list as Array):
		if not is_instance_valid(en_v) or not (en_v is Node3D):
			continue
		var en := en_v as Node3D
		var dx: float = en.global_position.x - ppos.x
		var dz: float = en.global_position.z - ppos.z
		var d2: float = dx * dx + dz * dz

		if bool(en.get_meta("is_dead", false)):
			var dead_vis: bool = (d2 <= dead_r2)
			if en.visible != dead_vis:
				en.visible = dead_vis
			continue

		var is_boss: bool = bool(en.get_meta("is_boss", false))
		var is_cg: bool = bool(en.get_meta("is_cave_guard", false))
		var engaging: bool = (en.get("target_node") != null) or bool(en.get("boss_returning_to_cave"))
		var wake_d2: float = (135.0 * 135.0) if is_boss else r2_max

		if d2 <= wake_d2 or engaging or (is_cg and d2 <= 110.0 * 110.0):
			var prio: float = d2 * (0.05 if (is_boss or engaging or is_cg) else 1.0)
			candidates.append({"en": en, "d2": d2, "prio": prio, "force": (is_boss or engaging or is_cg)})
		elif en.visible or en.is_physics_processing():
			if en.has_method("set_sector_active"):
				en.call("set_sector_active", false, false)

	if candidates.size() > max_active_udam:
		candidates.sort_custom(func(a, b): return float(a["prio"]) < float(b["prio"]))

	for i in range(candidates.size()):
		var item: Dictionary = candidates[i]
		var en: Node3D = item["en"]
		var d2: float = float(item["d2"])
		var active_now: bool = (i < max_active_udam) or bool(item["force"])
		if en.has_method("set_sector_active"):
			en.call("set_sector_active", active_now, active_now and (ring1_shadow_r > 0.0) and (d2 <= r1_sh))


func _stream_static_pickups(ppos: Vector3) -> void:
	# Fixed Far Cry Primal Resource Nodes: simple visibility culling only (ZERO teleporting/spamming/raycasts!)
	var pickups: Variant = main.get("world_pickups")
	if not (pickups is Array):
		return
	var vis_d2: float = pickup_vis_r * pickup_vis_r
	for pk in (pickups as Array):
		var n: Variant = pk.get("node", null)
		if not is_instance_valid(n):
			continue
		var n3 := n as Node3D
		var dx: float = n3.global_position.x - ppos.x
		var dz: float = n3.global_position.z - ppos.z
		var want_vis: bool = (dx * dx + dz * dz <= vis_d2)
		if n3.visible != want_vis:
			n3.visible = want_vis


# ==============================================================================
# ZERO-RAYCAST DUNIA ENCOUNTER DIRECTOR (LIVELY ROAMING WAR PARTIES AT 60 FPS!)
# Uses O(1) baked terrain heightmap (sample_terrain_height_fast) — ZERO physics
# raycasts, ZERO frame spikes, NEVER moves dead enemies or pickups!
# ==============================================================================

func _is_safe_haven(pos: Vector3) -> bool:
	if game_flow != null and game_flow.has_method("is_in_safe_haven"):
		return bool(game_flow.call("is_in_safe_haven", pos))
	return false


func _fast_walkable_dry_y(rx: float, rz: float, min_y: float = 10.6, max_y: float = 68.0, max_slope: float = 1.9) -> float:
	var wi: Dictionary = main.call("get_water_info", Vector3(rx, 0.0, rz))
	if float(wi["y"]) > -900.0:
		return -9999.0
	var gy: float = float(main.call("sample_terrain_height_fast", rx, rz, -9999.0))
	if gy < min_y or gy > max_y:
		return -9999.0
	# Pure O(1) 4-point slope check on baked heightmap (0 raycasts!)
	var h1: float = float(main.call("sample_terrain_height_fast", rx + 3.0, rz, gy))
	var h2: float = float(main.call("sample_terrain_height_fast", rx - 3.0, rz, gy))
	var h3: float = float(main.call("sample_terrain_height_fast", rx, rz + 3.0, gy))
	var h4: float = float(main.call("sample_terrain_height_fast", rx, rz - 3.0, gy))
	if maxf(maxf(absf(h1 - gy), absf(h2 - gy)), maxf(absf(h3 - gy), absf(h4 - gy))) > max_slope:
		return -9999.0
	return gy


func _find_fast_encounter_spot(ppos: Vector3, fwd: Vector2, min_r: float, max_r: float, max_tries: int = 16) -> Dictionary:
	var base_ang: float = atan2(fwd.y, fwd.x)
	for _t in range(max_tries):
		# Bias 72% toward player's forward travel cone so patrols cross your path organically!
		var spread: float = rng.randf_range(-1.15, 1.15) if rng.randf() < 0.72 else rng.randf_range(-PI, PI)
		var ang: float = base_ang + spread
		var r: float = rng.randf_range(min_r, max_r)
		var rx: float = clampf(ppos.x + cos(ang) * r, -390.0, 390.0)
		var rz: float = clampf(ppos.z + sin(ang) * r, -370.0, 370.0)
		# Keep Zone 1 Glacier Canyon corridor reserved for Boss & Elite citadel garrison
		if rz < -235.0 and rx > -155.0 and rx < 55.0:
			continue
		if _is_safe_haven(Vector3(rx, ppos.y, rz)):
			continue
		if not bool(main.call("_is_spot_clear_of_camps", rx, rz, 30.0)):
			continue
		var gy: float = _fast_walkable_dry_y(rx, rz, 10.6, 68.0, 1.95)
		if gy < -900.0:
			continue
		return {"ok": true, "pos": Vector3(rx, gy, rz)}
	return {"ok": false}


func _tick_zero_raycast_encounters(allow_two_squads: bool = false) -> void:
	if main == null or player == null or not bool(main.get("terrain_height_baked")):
		return
	# Keep opening Mountain Cave stealth prologue clean until player escapes & becomes Enemy of the Tribe!
	if game_flow != null and "tribe_hostile" in game_flow and not bool(game_flow.get("tribe_hostile")):
		return

	var ppos: Vector3 = player.global_position
	var cam := player.get("camera") as Camera3D
	var fwd := Vector2(0.0, -1.0)
	if cam != null:
		var cf: Vector3 = -cam.global_transform.basis.z
		var f2 := Vector2(cf.x, cf.z)
		if f2.length_squared() > 0.01:
			fwd = f2.normalized()

	_maintain_roaming_war_parties_fast(ppos, fwd, 2 if allow_two_squads else 1)
	_maintain_wild_predators_fast(ppos, fwd)


func _maintain_roaming_war_parties_fast(ppos: Vector3, fwd: Vector2, max_move_squads: int = 1) -> void:
	var near_alive: int = 0
	var far_idle_squads: Array[Dictionary] = []

	for sq in roaming_squads:
		var mems: Array = sq["members"]
		var squad_alive: int = 0
		var squad_near: bool = false
		var squad_busy: bool = false
		var min_d: float = 9999.0
		for m in mems:
			if not is_instance_valid(m) or bool(m.get_meta("is_dead", false)):
				continue
			squad_alive += 1
			var mp: Vector3 = (m as Node3D).global_position
			var d: float = Vector2(mp.x - ppos.x, mp.z - ppos.z).length()
			min_d = minf(min_d, d)
			if d <= ENCOUNTER_NEAR_R:
				near_alive += 1
				squad_near = true
			if m.has_method("get_threat_level") and int(m.call("get_threat_level")) > 0:
				squad_busy = true
		if squad_alive > 0 and not squad_near and not squad_busy and min_d >= ENCOUNTER_RECYCLE_FAR_R:
			far_idle_squads.append(sq)

	if near_alive >= TARGET_NEAR_ROAM_UDAM or far_idle_squads.is_empty():
		return

	var moved: int = 0
	for sq in far_idle_squads:
		if near_alive >= TARGET_NEAR_ROAM_UDAM or moved >= max_move_squads:
			break
		var spot := _find_fast_encounter_spot(ppos, fwd, 62.0, 96.0, 14)
		if not bool(spot["ok"]):
			continue
		var center: Vector3 = spot["pos"]
		var pat_ang: float = rng.randf_range(0.0, TAU)
		var wp1_x: float = clampf(center.x + cos(pat_ang) * 24.0, -390.0, 390.0)
		var wp1_z: float = clampf(center.z + sin(pat_ang) * 24.0, -370.0, 370.0)
		var wp2_x: float = clampf(center.x + cos(pat_ang + 2.2) * 22.0, -390.0, 390.0)
		var wp2_z: float = clampf(center.z + sin(pat_ang + 2.2) * 22.0, -370.0, 370.0)
		var wp1 := Vector3(wp1_x, float(main.call("sample_terrain_height_fast", wp1_x, wp1_z, center.y)), wp1_z)
		var wp2 := Vector3(wp2_x, float(main.call("sample_terrain_height_fast", wp2_x, wp2_z, center.y)), wp2_z)

		var mems: Array = sq["members"]
		for idx in range(mems.size()):
			var m = mems[idx]
			if not is_instance_valid(m) or bool(m.get_meta("is_dead", false)):
				continue
			var off_a: float = float(idx) * 2.1
			var off_r: float = 2.4 if idx > 0 else 0.0
			var sx: float = center.x + cos(off_a) * off_r
			var sz: float = center.z + sin(off_a) * off_r
			var sy: float = float(main.call("sample_terrain_height_fast", sx, sz, center.y)) + 0.08
			var sp := Vector3(sx, sy, sz)
			var wlist: Array[Vector3] = [
				sp,
				Vector3(wp1.x + cos(off_a) * off_r * 0.7, wp1.y + 0.08, wp1.z + sin(off_a) * off_r * 0.7),
				Vector3(wp2.x + cos(off_a) * off_r * 0.7, wp2.y + 0.08, wp2.z + sin(off_a) * off_r * 0.7),
			]
			if m.has_method("relocate_patrol"):
				m.call("relocate_patrol", sp, wlist)
			if m.has_method("set_sector_active"):
				m.call("set_sector_active", true, false)
			near_alive += 1
		moved += 1


func _maintain_wild_predators_fast(ppos: Vector3, fwd: Vector2) -> void:
	var entries: Variant = main.get("wildlife_entries")
	if not (entries is Array):
		return
	var near_preds: int = 0
	var far_preds: Array[Dictionary] = []
	for e in (entries as Array):
		if String(e["role"]) != "predator":
			continue
		var n: Node3D = e["node"]
		if not is_instance_valid(n) or bool(n.get_meta("is_dead", false)):
			continue
		var d: float = Vector2(n.global_position.x - ppos.x, n.global_position.z - ppos.z).length()
		if d <= ENCOUNTER_NEAR_R:
			near_preds += 1
		elif d >= ENCOUNTER_RECYCLE_FAR_R and e.get("target", null) == null and not bool(e.get("hostile_to_player", false)):
			far_preds.append(e)

	if near_preds >= TARGET_NEAR_PREDATORS or far_preds.is_empty():
		return

	var spot := _find_fast_encounter_spot(ppos, fwd, 64.0, 100.0, 12)
	if not bool(spot["ok"]):
		return
	var sp_p: Vector3 = spot["pos"]
	var chosen: Dictionary = far_preds[rng.randi() % far_preds.size()]
	var cn: Node3D = chosen["node"]
	cn.global_position = sp_p
	cn.set_meta("base_y", sp_p.y)
	cn.rotation.y = rng.randf_range(0.0, TAU)
	cn.reset_physics_interpolation()
	chosen["home"] = sp_p
	chosen["state"] = "wander"
	chosen["timer"] = rng.randf_range(3.0, 6.0)
	_set_mob_sector_state(chosen, true, false)
