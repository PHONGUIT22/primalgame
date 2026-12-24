extends Node3D

# ==============================================================================
# PRIMAL PS1 — ENEMY THROWN SPEAR PROJECTILE
# Launched by Udam Spear Raiders during Spear_Throw.
# Dodgeable ballistic arc; embeds into world geometry as a lootable Stone Spear!
# ==============================================================================

const SPEAR_GLB_PATH := "res://assets/weapons/weapon_stone_spear.glb"
const GRAVITY := 18.0
const GRAV_MULT := 0.52

var vel: Vector3 = Vector3.ZERO
var damage: float = 18.0
var shooter: Node3D = null
var shooter_pos: Vector3 = Vector3.ZERO
var attacker_label: String = "Udam Raider (Spear)"
var player_ref: CharacterBody3D = null
var exclude_rids: Array[RID] = []
var flight_life: float = 8.0
var is_stuck: bool = false


func launch(origin: Vector3, target_pos: Vector3, speed: float, dmg: float, p_shooter: Node3D, p_player: CharacterBody3D, p_label: String = "Udam Raider (Spear)") -> void:
	damage = dmg
	shooter = p_shooter
	shooter_pos = p_shooter.global_position if p_shooter != null else origin
	player_ref = p_player
	attacker_label = p_label
	name = "EnemyThrownSpear"

	if ResourceLoader.exists(SPEAR_GLB_PATH):
		var ps := load(SPEAR_GLB_PATH) as PackedScene
		if ps != null:
			var mesh_inst := ps.instantiate() as Node3D
			add_child(mesh_inst)
			_apply_nearest_filter(mesh_inst)

	global_position = origin
	exclude_rids.clear()
	if shooter is CollisionObject3D:
		exclude_rids.append((shooter as CollisionObject3D).get_rid())

	# Ballistic aim solution with slight natural tribal inaccuracy so strafing dodges fairly
	var g: float = GRAVITY * GRAV_MULT
	var to_tgt: Vector3 = target_pos - origin
	var t_flight: float = clampf(to_tgt.length() / maxf(speed, 1.0), 0.05, 1.45)
	var aim_vec: Vector3 = to_tgt + Vector3(0.0, 0.5 * g * t_flight * t_flight, 0.0)
	var dir: Vector3 = aim_vec.normalized() if aim_vec.length_squared() > 0.001 else Vector3.FORWARD
	# Small random spread (~1.6 deg)
	dir = (dir + Vector3(randf_range(-0.026, 0.026), randf_range(-0.014, 0.020), randf_range(-0.026, 0.026))).normalized()

	vel = dir * speed
	set_meta("base_scale", Vector3.ONE)
	set_meta("stuck", false)
	set_meta("pickup_id", "spear")
	set_meta("life", 45.0)
	_orient_to_dir(dir)


func _apply_nearest_filter(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var sc: int = mi.get_surface_override_material_count()
		for i in range(sc):
			var mat := mi.get_active_material(i)
			if mat is BaseMaterial3D:
				(mat as BaseMaterial3D).texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	for ch in node.get_children():
		_apply_nearest_filter(ch)


func _orient_to_dir(dir: Vector3) -> void:
	if dir.length_squared() < 0.0001:
		return
	var y_axis: Vector3 = dir.normalized()
	var ref: Vector3 = Vector3.UP if absf(y_axis.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x_axis: Vector3 = ref.cross(y_axis).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	global_basis = Basis(x_axis, y_axis, z_axis)


func _physics_process(delta: float) -> void:
	if is_stuck:
		set_physics_process(false)
		return
	flight_life -= delta
	if flight_life <= 0.0:
		queue_free()
		return

	var space := get_world_3d().direct_space_state
	vel.y -= GRAVITY * GRAV_MULT * delta
	var cur: Vector3 = global_position
	var nxt: Vector3 = cur + vel * delta

	var q := PhysicsRayQueryParameters3D.create(cur, nxt)
	q.exclude = exclude_rids
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		global_position = nxt
		_orient_to_dir(vel)
		return

	var hpos: Vector3 = hit["position"]
	var hnorm: Vector3 = (hit["normal"] as Vector3).normalized()
	var col: Object = hit.get("collider", null)

	# 1. Hit Player
	if player_ref != null and col == player_ref:
		if not bool(player_ref.get("is_dead")):
			player_ref.call("take_damage", damage, shooter_pos, attacker_label)
		queue_free()
		return

	# 2. Hit another mob / animal (future-proof for Predator vs Udam!)
	var hit_mob := _find_mob_root(col)
	if hit_mob != null and hit_mob != shooter and not bool(hit_mob.get_meta("is_dead", false)):
		if player_ref != null and is_instance_valid(player_ref):
			var hinfo := {
				"damage": damage,
				"hit_zone": "torso",
				"is_headshot": false,
				"weapon_kind": "enemy_spear",
				"attacker": shooter,
				"push_dir": vel,
				"hit_pos": hpos,
				"hit_norm": hnorm,
			}
			player_ref.call("_react_mob_hit", hit_mob, vel, damage, hpos, hnorm, shooter, hinfo)
		queue_free()
		return

	# 3. Embed cleanly into terrain/rock/ice/wood as a lootable Stone Spear!
	var hit_dir: Vector3 = vel.normalized() if vel.length_squared() > 0.0025 else -hnorm
	var embed_dir: Vector3 = hit_dir
	if embed_dir.dot(-hnorm) < 0.30:
		embed_dir = embed_dir.lerp(-hnorm, 0.44).normalized()
	_orient_to_dir(embed_dir)
	global_position = hpos - embed_dir * 1.000
	is_stuck = true
	set_meta("stuck", true)
	set_meta("pickup_id", "spear")
	set_meta("life", 45.0)
	set_physics_process(false)

	if player_ref != null and is_instance_valid(player_ref):
		if player_ref.has_method("_spawn_env_impact_fx"):
			player_ref.call("_spawn_env_impact_fx", hpos, hnorm, col)
		var projs: Variant = player_ref.get("projectiles")
		if projs is Array:
			(projs as Array).append(self)
			if (projs as Array).size() > 18:
				var oldest: Node3D = (projs as Array).pop_front()
				if is_instance_valid(oldest) and oldest != self:
					player_ref.call("_free_projectile", oldest)


func _find_mob_root(col_obj: Object) -> Node3D:
	if not (col_obj is Node):
		return null
	var cur: Node = col_obj as Node
	while cur != null:
		if cur is Node3D and cur.is_in_group("demo_mobs"):
			return cur as Node3D
		cur = cur.get_parent()
	return null
