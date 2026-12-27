extends Node3D

# ==============================================================================
# PRIMAL PS1 — ENEMY THROWN SPEAR PROJECTILE
# Launched by Udam Spear Raiders during Spear_Throw.
# Dodgeable ballistic arc; embeds into world geometry as a lootable Stone Spear!
# ==============================================================================

const SPEAR_GLB_PATH := "res://assets/weapons/weapon_stone_spear.glb"
const GRAVITY := 18.0
const GRAV_MULT := 0.52

static var _cached_spear_ps: PackedScene = null
static var _cached_flame_mesh: SphereMesh = null
static var _cached_flame_mat: StandardMaterial3D = null
static var _cached_spark_mesh: SphereMesh = null
static var _cached_spark_mat: StandardMaterial3D = null

var vel: Vector3 = Vector3.ZERO
var damage: float = 18.0
var shooter: Node3D = null
var shooter_pos: Vector3 = Vector3.ZERO
var attacker_label: String = "Krok Spear Raider"
var player_ref: CharacterBody3D = null
var exclude_rids: Array[RID] = []
var flight_life: float = 8.0
var is_stuck: bool = false
var shatter_on_impact: bool = false
var is_fire_spear: bool = false


func launch(origin: Vector3, target_pos: Vector3, speed: float, dmg: float, p_shooter: Node3D, p_player: CharacterBody3D, p_label: String = "Krok Spear Raider", p_shatter: bool = false, p_yaw_offset_deg: float = 0.0, p_boss_style: bool = false, p_fire: bool = false) -> void:
	damage = dmg
	shooter = p_shooter
	shooter_pos = p_shooter.global_position if p_shooter != null else origin
	player_ref = p_player
	attacker_label = p_label
	shatter_on_impact = p_shatter
	is_fire_spear = p_fire
	var is_boss_spear: bool = p_boss_style or shatter_on_impact
	name = "BossWarSpear" if is_boss_spear else "EnemyThrownSpear"

	if _cached_spear_ps == null and ResourceLoader.exists(SPEAR_GLB_PATH):
		_cached_spear_ps = load(SPEAR_GLB_PATH) as PackedScene
	if _cached_spear_ps != null:
		var mesh_inst := _cached_spear_ps.instantiate() as Node3D
		add_child(mesh_inst)
		_apply_nearest_filter(mesh_inst)
		if is_boss_spear or is_fire_spear:
			mesh_inst.scale = Vector3.ONE * (1.14 if is_boss_spear else 1.08)
			_apply_warlord_spear_tint(mesh_inst)
		if is_fire_spear:
			if _cached_flame_mesh == null:
				_cached_flame_mesh = SphereMesh.new()
				_cached_flame_mesh.radius = 0.14
				_cached_flame_mesh.height = 0.34
				_cached_flame_mesh.radial_segments = 6
				_cached_flame_mesh.rings = 4
			if _cached_flame_mat == null:
				_cached_flame_mat = StandardMaterial3D.new()
				_cached_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				_cached_flame_mat.albedo_color = Color(1.0, 0.56, 0.12)
			var f_out := MeshInstance3D.new()
			f_out.mesh = _cached_flame_mesh
			f_out.material_override = _cached_flame_mat
			f_out.position = Vector3(0.0, 1.05, 0.0)
			add_child(f_out)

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
	if absf(p_yaw_offset_deg) > 0.01:
		dir = dir.rotated(Vector3.UP, deg_to_rad(p_yaw_offset_deg)).normalized()
	# Tighter spread for Warlord Spears; natural spread (~1.6 deg) for regular raiders
	var sp: float = 0.012 if is_boss_spear else 0.026
	var sp_y: float = 0.009 if is_boss_spear else 0.018
	dir = (dir + Vector3(randf_range(-sp, sp), randf_range(-sp_y, sp_y), randf_range(-sp, sp))).normalized()

	vel = dir * speed
	set_meta("base_scale", Vector3.ONE)
	set_meta("stuck", false)
	set_meta("kind", 2)
	set_meta("is_boss_spear", is_boss_spear)
	if not shatter_on_impact:
		set_meta("pickup_id", "spear")
	set_meta("life", 45.0)
	_orient_to_dir(dir)


func _apply_warlord_spear_tint(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var sc: int = mi.mesh.get_surface_count() if mi.mesh != null else 0
		for i in range(sc):
			var mat := mi.get_active_material(i)
			if mat is StandardMaterial3D:
				var sm := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				sm.albedo_color = sm.albedo_color * Color(1.15, 0.56, 0.44)
				sm.emission_enabled = true
				sm.emission = Color(0.95, 0.28, 0.12)
				sm.emission_energy_multiplier = 0.72
				sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				mi.set_surface_override_material(i, sm)
	for ch in node.get_children():
		_apply_warlord_spear_tint(ch)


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
			if is_fire_spear and player_ref.has_method("apply_player_burn"):
				player_ref.call("apply_player_burn", 3.0, 4.0, attacker_label)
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

	# 3. Warlord Boss Spears shatter into frost/bone splinters on impact (no infinite free ammo farming!)
	if shatter_on_impact:
		if player_ref != null and is_instance_valid(player_ref) and player_ref.has_method("_spawn_env_impact_fx"):
			player_ref.call("_spawn_env_impact_fx", hpos, hnorm, col)
		AudioManager.play_sfx_3d("combat/armor_shatter", hpos, -4.5, 0.14, 34.0, 0.14)
		queue_free()
		return

	# 4. Regular Raider spears embed cleanly into terrain/rock/ice/wood as a lootable Stone Spear!
	var hit_dir: Vector3 = vel.normalized() if vel.length_squared() > 0.0025 else -hnorm
	var embed_dir: Vector3 = hit_dir
	if embed_dir.dot(-hnorm) < 0.30:
		embed_dir = embed_dir.lerp(-hnorm, 0.44).normalized()
	_orient_to_dir(embed_dir)
	global_position = hpos - embed_dir * 1.000
	is_stuck = true
	set_meta("stuck", true)
	set_meta("kind", 2)
	set_meta("pickup_id", "spear")
	set_meta("life", 45.0)
	set_physics_process(false)

	if player_ref != null and is_instance_valid(player_ref):
		if player_ref.has_method("_spawn_env_impact_fx"):
			player_ref.call("_spawn_env_impact_fx", hpos, hnorm, col)
		if is_fire_spear:
			AudioManager.play_sfx_3d("ui/ui_campfire_light", hpos, -4.0, 0.14, 34.0, 0.14)
			if _cached_spark_mesh == null:
				_cached_spark_mesh = SphereMesh.new()
				_cached_spark_mesh.radius = 0.28
				_cached_spark_mesh.height = 0.36
				_cached_spark_mesh.radial_segments = 6
				_cached_spark_mesh.rings = 4
			if _cached_spark_mat == null:
				_cached_spark_mat = StandardMaterial3D.new()
				_cached_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				_cached_spark_mat.albedo_color = Color(1.0, 0.62, 0.14)
			var spark := MeshInstance3D.new()
			spark.mesh = _cached_spark_mesh
			spark.material_override = _cached_spark_mat
			get_parent().add_child(spark)
			spark.global_position = hpos + hnorm * 0.12
			var tw := spark.create_tween()
			tw.tween_property(spark, "scale", Vector3.ONE * 2.1, 0.14)
			tw.tween_property(spark, "scale", Vector3.ONE * 0.05, 0.14)
			tw.tween_callback(spark.queue_free)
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
