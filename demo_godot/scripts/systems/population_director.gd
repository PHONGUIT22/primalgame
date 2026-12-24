extends Node

# ==============================================================================
# PRIMAL PS1 — LIVING BUBBLE POPULATION DIRECTOR (60 FPS DENSE OPEN WORLD)
# Keeps the player's 58m..130m horizon richly populated everywhere across the
# 1 km² Oros Valley WITHOUT inflating RAM/load-time or dropping FPS:
#   - Roaming Udam War Parties : keeps 9-12 active roaming enemies nearby (3-4 squads)
#   - Mammoth & Rhino Herds    : relocates unseen herds into nearby lush grassy meadows
#   - Mountain Goat Flocks     : keeps 12-16 goats darting across nearby hills & trails
#   - Predators                : keeps 4-6 lions/tigers/bears roaming/hunting nearby
# Rules:
#   - NEVER revives or moves dead creatures (killed areas stay cleared until Dawn!)
#   - NEVER touches alerted/fighting creatures or Outpost garrisons
#   - NEVER spawns hostile Udam or predators inside Village / Captured Safe Havens
# ==============================================================================

const TICK_INTERVAL := 1.15
const BUBBLE_NEAR_R := 135.0
const RECYCLE_FAR_R := 158.0

const TARGET_NEAR_ROAM_UDAM := 9
const TARGET_NEAR_GOATS := 12
const TARGET_NEAR_MAMMOTH_HERDS := 1
const TARGET_NEAR_RHINO_HERDS := 1
const TARGET_NEAR_PREDATORS := 5

# Silent dynamic foraging bubble: keeps plentiful Stones & Branches around the player anywhere on the map!
const PICKUP_NEAR_R := 54.0
const PICKUP_RECYCLE_FAR_R := 76.0
const TARGET_NEAR_STONES := 15
const TARGET_NEAR_BRANCHES := 15
const MAX_WORLD_PICKUPS := 260

var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null

var roaming_squads: Array[Dictionary] = []     # [{members: Array[Node]}]
var giant_herds: Array[Dictionary] = []        # [{species: "mammoth"|"rhino", entries: Array[Dictionary]}]
var tick_timer: float = 0.6
var rng := RandomNumberGenerator.new()


func setup(demo_main: Node3D, player_node: CharacterBody3D, flow_node: Node) -> void:
	main = demo_main
	player = player_node
	game_flow = flow_node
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
	if tick_timer > 0.0:
		return
	tick_timer = TICK_INTERVAL
	_maintain_living_bubble()


func force_refresh_now() -> void:
	if main == null or player == null:
		return
	for _i in range(4):
		_maintain_living_bubble()


func _maintain_living_bubble() -> void:
	var ppos: Vector3 = player.global_position
	var cam := player.get("camera") as Camera3D
	var fwd := Vector2(0.0, -1.0)
	if cam != null:
		var cf: Vector3 = -cam.global_transform.basis.z
		var f2 := Vector2(cf.x, cf.z)
		if f2.length_squared() > 0.01:
			fwd = f2.normalized()

	_maintain_roaming_udam(ppos, fwd)
	_maintain_giant_herds(ppos, fwd, "mammoth", TARGET_NEAR_MAMMOTH_HERDS)
	_maintain_giant_herds(ppos, fwd, "rhino", TARGET_NEAR_RHINO_HERDS)
	_maintain_goats(ppos, fwd)
	_maintain_predators(ppos, fwd)
	_maintain_nearby_pickups(ppos, fwd)


func _is_safe_haven(pos: Vector3) -> bool:
	if game_flow != null and game_flow.has_method("is_in_safe_haven"):
		return bool(game_flow.call("is_in_safe_haven", pos))
	return false


func _find_ring_spot(ppos: Vector3, fwd: Vector2, min_r: float, max_r: float,
		require_grass: int = 0, avoid_havens: bool = true, avoid_camps: bool = true, max_tries: int = 28) -> Dictionary:
	for _t in range(max_tries):
		# Bias 65% toward front hemisphere (natural forward discovery!) and 35% flanks
		var base_ang: float = atan2(fwd.y, fwd.x)
		var spread: float = rng.randf_range(-1.35, 1.35) if rng.randf() < 0.65 else rng.randf_range(-PI, PI)
		var ang: float = base_ang + spread
		var r: float = rng.randf_range(min_r, max_r)
		var rx: float = clampf(ppos.x + cos(ang) * r, -390.0, 390.0)
		var rz: float = clampf(ppos.z + sin(ang) * r, -370.0, 370.0)
		if Vector2(rx - ppos.x, rz - ppos.z).length() < min_r * 0.90:
			continue
		if avoid_havens and _is_safe_haven(Vector3(rx, ppos.y, rz)):
			continue
		if avoid_camps and not bool(main.call("_is_spot_clear_of_camps", rx, rz, 30.0)):
			continue
		if require_grass > 0 and int(main.call("_grass_density_at", rx, rz)) < require_grass:
			continue
		var gy: float = float(main.call("_is_walkable_dry_spot", rx, rz, 10.6, 68.0, 1.65))
		if gy < -900.0:
			continue
		var clear_p: Vector3 = Vector3(rx, gy, rz)
		if main.has_method("_find_clear_ground_point"):
			clear_p = main.call("_find_clear_ground_point", Vector2(rx, rz), gy, 1.8)
		return {"ok": true, "pos": clear_p}
	return {"ok": false}


func _maintain_roaming_udam(ppos: Vector3, fwd: Vector2) -> void:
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
			if d <= BUBBLE_NEAR_R:
				near_alive += 1
				squad_near = true
			if m.has_method("get_threat_level") and int(m.call("get_threat_level")) > 0:
				squad_busy = true
		if squad_alive > 0 and not squad_near and not squad_busy and min_d >= RECYCLE_FAR_R:
			far_idle_squads.append(sq)

	if near_alive >= TARGET_NEAR_ROAM_UDAM or far_idle_squads.is_empty():
		return

	# Relocate up to 2 idle distant roaming squads into the 68m..122m bubble!
	var moved_squads: int = 0
	for sq in far_idle_squads:
		if near_alive >= TARGET_NEAR_ROAM_UDAM or moved_squads >= 2:
			break
		var spot := _find_ring_spot(ppos, fwd, 68.0, 122.0, 0, true, true, 26)
		if not bool(spot["ok"]):
			continue
		var center: Vector3 = spot["pos"]
		var pat_ang: float = rng.randf_range(0.0, TAU)
		var wp0: Vector3 = center
		var wp1_xz := Vector2(clampf(center.x + cos(pat_ang) * 24.0, -390.0, 390.0), clampf(center.z + sin(pat_ang) * 24.0, -370.0, 370.0))
		var wp2_xz := Vector2(clampf(center.x + cos(pat_ang + 2.2) * 22.0, -390.0, 390.0), clampf(center.z + sin(pat_ang + 2.2) * 22.0, -370.0, 370.0))
		var wp1: Vector3 = main.call("_find_clear_ground_point", wp1_xz, center.y, 1.5) if main.has_method("_find_clear_ground_point") else Vector3(wp1_xz.x, float(main.call("_mob_ground_height_at", wp1_xz.x, wp1_xz.y, center.y)), wp1_xz.y)
		var wp2: Vector3 = main.call("_find_clear_ground_point", wp2_xz, center.y, 1.5) if main.has_method("_find_clear_ground_point") else Vector3(wp2_xz.x, float(main.call("_mob_ground_height_at", wp2_xz.x, wp2_xz.y, center.y)), wp2_xz.y)

		var mems: Array = sq["members"]
		for idx in range(mems.size()):
			var m = mems[idx]
			if not is_instance_valid(m) or bool(m.get_meta("is_dead", false)):
				continue
			var off_a: float = float(idx) * 2.1
			var off_v := Vector3(cos(off_a) * 2.4 * float(idx > 0), 0.0, sin(off_a) * 2.4 * float(idx > 0))
			var sp: Vector3 = wp0 + off_v
			sp.y = float(main.call("_mob_ground_height_at", sp.x, sp.z, wp0.y)) + 0.08
			var wlist: Array[Vector3] = [sp, wp1 + off_v * 0.7 + Vector3(0, 0.08, 0), wp2 + off_v * 0.7 + Vector3(0, 0.08, 0)]
			if m.has_method("relocate_patrol"):
				m.call("relocate_patrol", sp, wlist)
			near_alive += 1
		moved_squads += 1


func _maintain_giant_herds(ppos: Vector3, fwd: Vector2, species: String, target_herds: int) -> void:
	var near_herds: int = 0
	var far_herds: Array[Dictionary] = []

	for hg in giant_herds:
		if String(hg["species"]) != species:
			continue
		var list: Array = hg["entries"]
		var alive_n: int = 0
		var is_near: bool = false
		var is_busy: bool = false
		var min_d: float = 9999.0
		for e in list:
			var n: Node3D = e["node"]
			if not is_instance_valid(n) or bool(n.get_meta("is_dead", false)):
				continue
			alive_n += 1
			var d: float = Vector2(n.global_position.x - ppos.x, n.global_position.z - ppos.z).length()
			min_d = minf(min_d, d)
			if d <= BUBBLE_NEAR_R:
				is_near = true
			if bool(e.get("hostile_to_player", false)) or e.get("target", null) != null:
				is_busy = true
		if alive_n > 0:
			if is_near:
				near_herds += 1
			elif not is_busy and min_d >= RECYCLE_FAR_R:
				far_herds.append(hg)

	if near_herds >= target_herds or far_herds.is_empty():
		return

	# Relocate 1 unseen giant herd into a lush grassy meadow 72m..126m around the player!
	var spot := _find_ring_spot(ppos, fwd, 72.0, 126.0, 3, false, true, 30)
	if not bool(spot["ok"]):
		spot = _find_ring_spot(ppos, fwd, 72.0, 126.0, 1, false, true, 24)
	if not bool(spot["ok"]):
		return

	var herd_center: Vector3 = spot["pos"]
	var chosen: Dictionary = far_herds[0]
	var entries: Array = chosen["entries"]
	var total_m: int = entries.size()
	for i in range(total_m):
		var e: Dictionary = entries[i]
		var n: Node3D = e["node"]
		if not is_instance_valid(n) or bool(n.get_meta("is_dead", false)):
			continue
		var ang: float = (float(i) / float(maxi(total_m, 1))) * TAU + rng.randf_range(-0.3, 0.3)
		var rad: float = rng.randf_range(4.2, 12.5) if i > 0 else 1.5
		var mx: float = clampf(herd_center.x + cos(ang) * rad, -390.0, 390.0)
		var mz: float = clampf(herd_center.z + sin(ang) * rad, -370.0, 370.0)
		var mgy: float = float(main.call("_mob_ground_height_at", mx, mz, herd_center.y))
		n.global_position = Vector3(mx, mgy, mz)
		n.set_meta("base_y", mgy)
		n.rotation.y = rng.randf_range(0.0, TAU)
		n.reset_physics_interpolation()
		n.visible = true
		var ap: AnimationPlayer = e["ap"]
		if ap != null and is_instance_valid(ap):
			ap.active = true
		e["home"] = herd_center
		e["state"] = "graze"
		e["timer"] = rng.randf_range(3.0, 7.0)


func _maintain_goats(ppos: Vector3, fwd: Vector2) -> void:
	var entries: Array = main.get("wildlife_entries")
	var near_goats: int = 0
	var far_goats: Array[Dictionary] = []

	for e in entries:
		if String(e["species"]) != "goat":
			continue
		var n: Node3D = e["node"]
		if not is_instance_valid(n) or bool(n.get_meta("is_dead", false)):
			continue
		var d: float = Vector2(n.global_position.x - ppos.x, n.global_position.z - ppos.z).length()
		if d <= BUBBLE_NEAR_R:
			near_goats += 1
		elif d >= RECYCLE_FAR_R and String(e["state"]) != "flee":
			far_goats.append(e)

	if near_goats >= TARGET_NEAR_GOATS or far_goats.size() < 2:
		return

	# Relocate 1 fresh flock of 3-4 Mountain Goats at 60m..118m!
	var spot := _find_ring_spot(ppos, fwd, 60.0, 118.0, 0, false, true, 22)
	if not bool(spot["ok"]):
		return
	var fc: Vector3 = spot["pos"]
	var move_n: int = mini(4, far_goats.size())
	for i in range(move_n):
		var e: Dictionary = far_goats[i]
		var n: Node3D = e["node"]
		var gx: float = clampf(fc.x + rng.randf_range(-7.5, 7.5), -395.0, 395.0)
		var gz: float = clampf(fc.z + rng.randf_range(-7.5, 7.5), -375.0, 375.0)
		var gy: float = float(main.call("_mob_ground_height_at", gx, gz, fc.y))
		n.global_position = Vector3(gx, gy, gz)
		n.set_meta("base_y", gy)
		n.rotation.y = rng.randf_range(0.0, TAU)
		n.reset_physics_interpolation()
		n.visible = true
		var ap: AnimationPlayer = e["ap"]
		if ap != null and is_instance_valid(ap):
			ap.active = true
		e["home"] = fc
		e["state"] = "graze"
		e["timer"] = rng.randf_range(2.5, 6.0)


func _maintain_predators(ppos: Vector3, fwd: Vector2) -> void:
	var entries: Array = main.get("wildlife_entries")
	var near_preds: int = 0
	var far_preds: Array[Dictionary] = []

	for e in entries:
		if String(e["role"]) != "predator":
			continue
		var n: Node3D = e["node"]
		if not is_instance_valid(n) or bool(n.get_meta("is_dead", false)):
			continue
		var d: float = Vector2(n.global_position.x - ppos.x, n.global_position.z - ppos.z).length()
		if d <= BUBBLE_NEAR_R:
			near_preds += 1
		elif d >= RECYCLE_FAR_R and e.get("target", null) == null and not bool(e.get("hostile_to_player", false)):
			far_preds.append(e)

	if near_preds >= TARGET_NEAR_PREDATORS or far_preds.is_empty():
		return

	var move_n: int = mini(2, far_preds.size())
	for i in range(move_n):
		if near_preds >= TARGET_NEAR_PREDATORS:
			break
		var spot := _find_ring_spot(ppos, fwd, 68.0, 124.0, 0, true, true, 20)
		if not bool(spot["ok"]):
			continue
		var sp_p: Vector3 = spot["pos"]
		var e: Dictionary = far_preds[i]
		var n: Node3D = e["node"]
		n.global_position = sp_p
		n.set_meta("base_y", sp_p.y)
		n.rotation.y = rng.randf_range(0.0, TAU)
		n.reset_physics_interpolation()
		n.visible = true
		var ap: AnimationPlayer = e["ap"]
		if ap != null and is_instance_valid(ap):
			ap.active = true
		e["home"] = sp_p
		e["state"] = "wander"
		e["timer"] = rng.randf_range(3.0, 6.0)
		near_preds += 1


func _find_silent_pickup_spot(ppos: Vector3, fwd: Vector2, existing_near: Array[Vector2], max_tries: int = 24) -> Dictionary:
	var base_ang: float = atan2(fwd.y, fwd.x)
	for _t in range(max_tries):
		# Silently bias placement to flanks, rear & mid-range ahead so rocks/branches never pop right under crosshair!
		var ang: float = rng.randf_range(-PI, PI)
		var r: float = rng.randf_range(14.0, 50.0)
		var dir2 := Vector2(cos(ang), sin(ang))
		if dir2.dot(fwd) > 0.78 and r < 24.0:
			# Push narrow front-cone spots out beyond 26m or shift to flank
			if rng.randf() < 0.65:
				ang = base_ang + (rng.randf_range(0.85, 2.75) * (1.0 if rng.randf() < 0.5 else -1.0))
				dir2 = Vector2(cos(ang), sin(ang))
			else:
				r = rng.randf_range(26.0, 50.0)
		var rx: float = clampf(ppos.x + dir2.x * r, -415.0, 415.0)
		var rz: float = clampf(ppos.z + dir2.y * r, -415.0, 415.0)
		if Vector2(rx - ppos.x, rz - ppos.z).length() < 12.5:
			continue
		var gy: float = float(main.call("_is_walkable_dry_spot", rx, rz, 10.4, 72.0, 2.15))
		if gy < -900.0:
			continue
		var too_close: bool = false
		for ep in existing_near:
			if ep.distance_squared_to(Vector2(rx, rz)) < 9.0:  # >= 3.0m apart
				too_close = true
				break
		if too_close:
			continue
		return {"ok": true, "pos": Vector3(rx, gy, rz)}
	return {"ok": false}


func _maintain_nearby_pickups(ppos: Vector3, fwd: Vector2) -> void:
	var pickups: Array = main.get("world_pickups")
	if pickups == null:
		return

	var near_stones: int = 0
	var near_branches: int = 0
	var far_stones: Array[Dictionary] = []
	var far_branches: Array[Dictionary] = []
	var existing_near: Array[Vector2] = []

	for pk in pickups:
		var n: Variant = pk.get("node", null)
		if not is_instance_valid(n):
			continue
		var node3d := n as Node3D
		var np: Vector3 = node3d.global_position
		var d: float = Vector2(np.x - ppos.x, np.z - ppos.z).length()
		var iid: String = String(pk.get("item_id", ""))
		if d <= PICKUP_NEAR_R:
			existing_near.append(Vector2(np.x, np.z))
			if iid == "stone":
				near_stones += 1
			elif iid == "branch":
				near_branches += 1
		elif d >= PICKUP_RECYCLE_FAR_R and bool(pk.get("dynamic", false)):
			if iid == "stone":
				far_stones.append(pk)
			elif iid == "branch":
				far_branches.append(pk)

	var specs := [
		["stone", TARGET_NEAR_STONES - near_stones, far_stones],
		["branch", TARGET_NEAR_BRANCHES - near_branches, far_branches],
	]
	for sp in specs:
		var iid: String = String(sp[0])
		var deficit: int = int(sp[1])
		var far_list: Array = sp[2]
		if deficit <= 0:
			continue
		# Replenish up to 5 per type each tick for smooth zero-spike silent streaming
		var budget: int = mini(deficit, 5)
		var far_idx: int = 0
		for _k in range(budget):
			var spot := _find_silent_pickup_spot(ppos, fwd, existing_near, 20)
			if not bool(spot["ok"]):
				break
			var new_p: Vector3 = spot["pos"]
			existing_near.append(Vector2(new_p.x, new_p.z))
			if far_idx < far_list.size():
				var pk_reuse: Dictionary = far_list[far_idx]
				far_idx += 1
				var rn := pk_reuse["node"] as Node3D
				var y_off: float = 0.04 if iid == "stone" else 0.05
				rn.global_position = new_p + Vector3(0.0, y_off, 0.0)
				rn.rotation_degrees = Vector3(
					rng.randf_range(-4.0, 4.0),
					rng.randf_range(0.0, 360.0),
					rng.randf_range(-4.0, 4.0)
				)
				rn.reset_physics_interpolation()
				pk_reuse["pos"] = rn.global_position
			elif pickups.size() < MAX_WORLD_PICKUPS and main.has_method("spawn_nearby_pickup"):
				main.call("spawn_nearby_pickup", iid, new_p)
			else:
				break
