extends CanvasLayer

# ==============================================================================
# PRIMAL SLACKER — FULL-WORLD OVERVIEW MAP [M] & RIGHT-CLICK WAYPOINT GUIDANCE
# Features:
#   - Press M to toggle full 1 km^2 Kargor Valley overview map (ESC also closes)
#   - Reuses real 512x512 baked topographic terrain map from FarCryMinimap
#   - Shows Player facing arrow, all Outposts (Hostile / Cleared / Claimed),
#     Final Boss Ice Cave Citadel crowned skull marker, Kargor Village & Cave
#   - RIGHT-CLICK any Outpost to set/toggle a Golden Waypoint with:
#       1. Dashed golden route line on the Full Map (smart Glacier Gate routing!)
#       2. Golden waypoint icon + dashed route on the HUD Minimap
#       3. 3D Screen-Space Golden Compass Beacon (name + distance in meters,
#          edge-clamped with chevron when off-screen, auto-clears on arrival!)
#   - Special Elite font, borderless text, ZERO [] or () brackets!
# ==============================================================================

const WORLD_HALF := 512.0
const WORLD_SIZE := 1024.0
const VILLAGE_POS := Vector3(110.0, 27.0, 70.0)
const CAVE_SPAWN_POS := Vector3(-278.8, 55.6, 59.3)
const GLACIER_GATE_POS := Vector3(11.2, 29.8, -273.1)
const OUTPOST_SNAP_PX := 34.0
const ARRIVAL_CLEAR_DIST := 18.0

var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null
var hud_canvas: CanvasLayer = null
var minimap: Control = null

var ui_font: Font = null
var is_open: bool = false
var anim_t: float = 0.0

# Overlay map UI nodes (visible only when M map is open)
var map_root: Control = null
var map_canvas: Control = null
var map_rect_px: Rect2 = Rect2()

# Always-on 3D HUD compass beacon layer (visible during gameplay when waypoint active)
var beacon_ctrl: Control = null

# Waypoint & hover state
var active_waypoint: Dictionary = {}   # {pos: Vector3, name: String, outpost_id: String, outpost: Node, is_boss_site: bool}
var hovered_marker: Dictionary = {}
var mouse_pos_vp: Vector2 = Vector2(-9999.0, -9999.0)
var soft_shadow_tex: ImageTexture = null
var fog_img: Image = null
var fog_tex: ImageTexture = null
var fog_dirty: bool = true


func _ready() -> void:
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists("res://assets/ui/fonts/SpecialElite-Regular.ttf"):
		ui_font = load("res://assets/ui/fonts/SpecialElite-Regular.ttf") as Font
	elif ResourceLoader.exists("res://assets/ui/fonts/primal_serif_bold.ttf"):
		ui_font = load("res://assets/ui/fonts/primal_serif_bold.ttf") as Font
	if ui_font == null:
		ui_font = ThemeDB.fallback_font
	_build_ui()


func setup(p_main: Node3D, p_player: CharacterBody3D, p_flow: Node, p_hud: CanvasLayer, p_minimap: Control) -> void:
	main = p_main
	player = p_player
	game_flow = p_flow
	hud_canvas = p_hud
	minimap = p_minimap


func _build_ui() -> void:
	# 1. Always-on HUD 3D Waypoint Compass Beacon (drawn during normal gameplay!)
	beacon_ctrl = Control.new()
	beacon_ctrl.name = "WaypointBeaconHUD"
	beacon_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	beacon_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	beacon_ctrl.draw.connect(_draw_hud_beacon)
	add_child(beacon_ctrl)

	# 2. Full-Screen World Overview Map Container (visible when M pressed)
	map_root = Control.new()
	map_root.name = "WorldMapRoot"
	map_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_root.mouse_filter = Control.MOUSE_FILTER_STOP
	map_root.visible = false
	add_child(map_root)

	map_canvas = Control.new()
	map_canvas.name = "WorldMapCanvas"
	map_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	map_canvas.draw.connect(_draw_full_map)
	map_canvas.gui_input.connect(_on_map_gui_input)
	map_root.add_child(map_canvas)
	_build_soft_shadow_tex()


func _build_soft_shadow_tex() -> void:
	const SZ := 64
	var buf := PackedByteArray()
	buf.resize(SZ * SZ * 4)
	for y in range(SZ):
		var dy: float = (float(y) / float(SZ - 1)) * 2.0 - 1.0
		for x in range(SZ):
			var dx: float = (float(x) / float(SZ - 1)) * 2.0 - 1.0
			var d2: float = dx * dx + dy * dy
			var a: float = clampf(exp(-d2 * 3.8) * (1.0 - smoothstep(0.55, 1.0, sqrt(d2))), 0.0, 1.0)
			var idx: int = (y * SZ + x) * 4
			buf[idx] = 8
			buf[idx + 1] = 6
			buf[idx + 2] = 4
			buf[idx + 3] = int(a * 218.0)
	var img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, buf)
	soft_shadow_tex = ImageTexture.create_from_image(img)


func is_map_open() -> bool:
	return is_open


func get_active_waypoint() -> Dictionary:
	return active_waypoint


func clear_waypoint(silent: bool = false) -> void:
	if active_waypoint.is_empty():
		return
	active_waypoint.clear()
	if not silent and main != null and main.has_method("show_toast"):
		main.call("show_toast", "WAYPOINT CLEARED", Color(0.86, 0.82, 0.70))
	if beacon_ctrl != null:
		beacon_ctrl.queue_redraw()
	if map_canvas != null:
		map_canvas.queue_redraw()


func mark_fog_dirty() -> void:
	fog_dirty = true


func _rebuild_fog_texture() -> void:
	fog_dirty = false
	const FSZ := 128
	if fog_img == null:
		fog_img = Image.create(FSZ, FSZ, false, Image.FORMAT_RGBA8)
	var stamps: Array = []
	if game_flow != null:
		var fs_v: Variant = game_flow.get("fog_stamps")
		if fs_v is Array:
			stamps = fs_v
	for y in range(FSZ):
		var wz: float = (float(y) / float(FSZ - 1)) * WORLD_SIZE - WORLD_HALF
		for x in range(FSZ):
			var wx: float = (float(x) / float(FSZ - 1)) * WORLD_SIZE - WORLD_HALF
			var min_fog: float = 1.0
			for s in stamps:
				var sv: Vector3 = s as Vector3
				var d: float = Vector2(wx - sv.x, wz - sv.y).length()
				var r: float = maxf(24.0, sv.z)
				if d < r:
					var f_val: float = smoothstep(r * 0.56, r, d)
					if f_val < min_fog:
						min_fog = f_val
						if min_fog <= 0.001:
							break
			# Veiled aged charcoal-parchment shroud: faintly hints mountain ridges while hiding details
			var grain: float = sin(float(x) * 0.42 + sin(float(y) * 0.27) * 1.9) * 0.012
			var col := Color(0.052 + grain, 0.044 + grain * 0.8, 0.036 + grain * 0.6, min_fog * 0.78)
			fog_img.set_pixel(x, y, col)
	if fog_tex == null:
		fog_tex = ImageTexture.create_from_image(fog_img)
	else:
		fog_tex.update(fog_img)


func open_map() -> void:
	if is_open:
		return
	is_open = true
	if fog_dirty:
		_rebuild_fog_texture()
	if map_root != null:
		map_root.visible = true
	if player != null:
		player.set("is_aiming", false)
		player.set("mouse_locked", false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = true
	AudioManager.play_sfx_2d("ui/ui_wheel_open", -4.0, 0.05, 0.08)
	if map_canvas != null:
		map_canvas.queue_redraw()


func close_map() -> void:
	if not is_open:
		return
	is_open = false
	hovered_marker.clear()
	if map_root != null:
		map_root.visible = false
	get_tree().paused = false
	if player != null and bool(player.get("is_first_person")):
		player.set("mouse_locked", true)
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	if beacon_ctrl != null:
		beacon_ctrl.queue_redraw()


func toggle_map() -> void:
	if is_open:
		close_map()
	else:
		open_map()


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M or event.keycode == KEY_ESCAPE or event.keycode == KEY_TAB:
			close_map()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	anim_t += delta
	if is_open:
		if map_canvas != null:
			map_canvas.queue_redraw()
		return

	# Auto-clear waypoint when player arrives at destination or captures target outpost!
	if not active_waypoint.is_empty() and player != null and is_instance_valid(player):
		var wpos: Vector3 = active_waypoint.get("pos", Vector3.ZERO)
		var d_flat: float = Vector2(wpos.x - player.global_position.x, wpos.z - player.global_position.z).length()
		var target_op: Variant = active_waypoint.get("outpost", null)
		var captured_now: bool = (target_op != null and is_instance_valid(target_op) and int(target_op.get("state")) == 3 and not bool(active_waypoint.get("was_captured_on_set", false)))
		if captured_now:
			var wname: String = String(active_waypoint.get("name", "OUTPOST"))
			active_waypoint.clear()
			if main != null and main.has_method("show_toast"):
				main.call("show_toast", "%s CLAIMED" % wname.to_upper(), Color(0.62, 0.96, 0.68))
		elif d_flat <= ARRIVAL_CLEAR_DIST:
			var wname2: String = String(active_waypoint.get("name", "DESTINATION"))
			active_waypoint.clear()
			if main != null and main.has_method("show_toast"):
				main.call("show_toast", "ARRIVED AT %s" % wname2.to_upper(), Color(1.0, 0.88, 0.36))

	if beacon_ctrl != null:
		var show_b: bool = (not active_waypoint.is_empty()) and (hud_canvas == null or hud_canvas.visible)
		if main != null:
			var td: Variant = main.get("trailer_director")
			if td is Node and bool(td.call("is_playing")):
				show_b = false
			var ed: Variant = main.get("ending_director")
			if ed is Node and bool(ed.call("is_playing")):
				show_b = false
			if bool(main.get("wheel_open")):
				show_b = false
		beacon_ctrl.visible = show_b
		if show_b:
			beacon_ctrl.queue_redraw()


# ==============================================================================
# WORLD <-> FULL-MAP PROJECTION & MARKER COLLECTION
# ==============================================================================

func _compute_map_rect() -> Rect2:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var side: float = clampf(minf(vp.x - 120.0, vp.y - 138.0), 340.0, 680.0)
	var x0: float = floorf((vp.x - side) * 0.5)
	var y0: float = floorf((vp.y - side) * 0.5 + 8.0)
	return Rect2(Vector2(x0, y0), Vector2(side, side))


func _world_to_map_px(wpos: Vector3, rect: Rect2) -> Vector2:
	var u: float = clampf((wpos.x + WORLD_HALF) / WORLD_SIZE, 0.0, 1.0)
	var v: float = clampf((wpos.z + WORLD_HALF) / WORLD_SIZE, 0.0, 1.0)
	return Vector2(rect.position.x + u * rect.size.x, rect.position.y + v * rect.size.y)


func _map_px_to_world(mpos: Vector2, rect: Rect2) -> Vector3:
	var u: float = clampf((mpos.x - rect.position.x) / maxf(rect.size.x, 1.0), 0.0, 1.0)
	var v: float = clampf((mpos.y - rect.position.y) / maxf(rect.size.y, 1.0), 0.0, 1.0)
	var wx: float = u * WORLD_SIZE - WORLD_HALF
	var wz: float = v * WORLD_SIZE - WORLD_HALF
	var wy: float = 28.0
	if main != null and main.has_method("_ground_height_at"):
		wy = float(main.call("_ground_height_at", wx, wz, 28.0))
	return Vector3(wx, wy, wz)


func _collect_map_markers() -> Array[Dictionary]:
	var markers: Array[Dictionary] = []

	# Safe landmarks
	markers.append({
		"id": "kargor_village",
		"name": "Kargor Village",
		"pos": VILLAGE_POS,
		"kind": "village",
		"state": 3,
		"outpost": null,
		"is_boss_site": false,
	})
	markers.append({
		"id": "mountain_cave",
		"name": "Mountain Cave",
		"pos": CAVE_SPAWN_POS,
		"kind": "cave",
		"state": 3,
		"outpost": null,
		"is_boss_site": false,
	})

	# All Outposts from GameFlow
	if game_flow != null:
		var ops: Variant = game_flow.get("outposts")
		if ops is Array:
			for op in ops:
				if not is_instance_valid(op):
					continue
				var oid: String = String(op.get("outpost_id"))
				var oname: String = String(op.get("display_name"))
				var cpos: Vector3 = op.get("campfire_pos")
				if cpos == Vector3.ZERO:
					cpos = op.get("center_pos")
				var ost: int = int(op.get("state"))
				var is_boss_site: bool = (oid == "glacier_canyon")
				var is_warlord_site: bool = (game_flow != null and game_flow.has_method("is_warlord_stronghold") and bool(game_flow.call("is_warlord_stronghold", oid)))
				var warlord_spec: Dictionary = game_flow.call("get_warlord_spec", oid) if is_warlord_site else {}
				var ward_broken: bool = (game_flow != null and game_flow.has_method("is_warlord_defeated") and bool(game_flow.call("is_warlord_defeated", oid))) if is_warlord_site else false
				var warlord_known: bool = (game_flow != null and game_flow.has_method("is_warlord_discovered") and bool(game_flow.call("is_warlord_discovered", oid))) if is_warlord_site else true
				var is_discovered: bool = is_boss_site or is_warlord_site or (ost == 3) or (game_flow != null and game_flow.has_method("is_outpost_discovered") and bool(game_flow.call("is_outpost_discovered", oid)))
				if not is_discovered:
					continue
				var disp_name: String = oname
				if is_warlord_site and not warlord_known and not ward_broken:
					disp_name = "%s STRONGHOLD" % String(warlord_spec.get("region", "UNKNOWN"))
				markers.append({
					"id": oid,
					"name": disp_name,
					"pos": cpos,
					"kind": "outpost",
					"state": ost,
					"outpost": op,
					"is_boss_site": is_boss_site,
					"is_warlord_site": is_warlord_site,
					"warlord_spec": warlord_spec,
					"ward_broken": ward_broken,
					"warlord_known": warlord_known,
				})
	return markers


func _try_fast_travel(mk: Dictionary) -> void:
	if player == null or main == null:
		return
	if bool(player.get("is_dead")) or bool(player.get("is_skinning")) or bool(player.get("is_takedown")):
		return
	if game_flow != null and int(game_flow.get("threat_state")) == 2:
		if main.has_method("show_toast"):
			main.call("show_toast", "CANNOT FAST TRAVEL DURING COMBAT", Color(1.0, 0.40, 0.28))
		return
	var dest: Vector3 = mk["pos"]
	var op: Variant = mk.get("outpost", null)
	if op != null and is_instance_valid(op) and op.has_method("get_checkpoint_position"):
		dest = op.call("get_checkpoint_position")
	else:
		dest = dest + Vector3(2.2, 0.4, 2.2)
	if main.has_method("_mob_ground_height_at"):
		var gy: float = float(main.call("_mob_ground_height_at", dest.x, dest.z, dest.y))
		dest.y = gy + 0.22
	close_map()
	player.global_position = dest
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	var wd: Variant = main.get("wildlife_director")
	if wd != null and wd.has_method("reset_player_hostility"):
		wd.call("reset_player_hostility")
	var sf: Variant = main.get("sleep_fade_rect")
	if sf is ColorRect:
		(sf as ColorRect).visible = true
		(sf as ColorRect).color = Color(0.02, 0.02, 0.03, 0.86)
		main.set("sleep_fade_timer", 0.55)
	AudioManager.play_sfx_2d("ui/ui_campfire_light", -2.0, 0.08, 0.25)
	if main.has_method("show_toast"):
		main.call("show_toast", "FAST TRAVELED TO %s" % String(mk["name"]).to_upper(), Color(0.62, 0.98, 0.72))


func _find_nearest_marker_px(mpos: Vector2, rect: Rect2, max_px: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d: float = max_px
	for mk in _collect_map_markers():
		var px: Vector2 = _world_to_map_px(mk["pos"], rect)
		var d: float = px.distance_to(mpos)
		if d <= best_d:
			best_d = d
			best = mk
	return best


func _on_map_gui_input(event: InputEvent) -> void:
	if not is_open:
		return
	map_rect_px = _compute_map_rect()

	if event is InputEventMouseMotion:
		mouse_pos_vp = event.position
		hovered_marker = _find_nearest_marker_px(mouse_pos_vp, map_rect_px, OUTPOST_SNAP_PX)
		map_canvas.queue_redraw()
		return

	if event is InputEventMouseButton and event.pressed:
		mouse_pos_vp = event.position
		if event.button_index == MOUSE_BUTTON_LEFT:
			if not map_rect_px.grow(24.0).has_point(mouse_pos_vp):
				return
			var ft_mk: Dictionary = _find_nearest_marker_px(mouse_pos_vp, map_rect_px, OUTPOST_SNAP_PX)
			if not ft_mk.is_empty():
				var st_ft: int = int(ft_mk["state"])
				if st_ft == 3:
					_try_fast_travel(ft_mk)
					get_viewport().set_input_as_handled()
					return
				else:
					if main != null and main.has_method("show_toast"):
						main.call("show_toast", "CAPTURE %s TO UNLOCK FAST TRAVEL" % String(ft_mk["name"]).to_upper(), Color(1.0, 0.68, 0.36))
					get_viewport().set_input_as_handled()
					return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if not map_rect_px.grow(24.0).has_point(mouse_pos_vp):
				return
			var snapped: Dictionary = _find_nearest_marker_px(mouse_pos_vp, map_rect_px, OUTPOST_SNAP_PX)
			if not snapped.is_empty():
				var sid: String = String(snapped["id"])
				# Right-clicking the already active outpost clears the waypoint!
				if not active_waypoint.is_empty() and String(active_waypoint.get("outpost_id", "")) == sid:
					clear_waypoint(false)
					AudioManager.play_sfx_2d("ui/ui_wheel_open", -6.0, 0.04, 0.08)
					return
				var wpos: Vector3 = snapped["pos"]
				var wname: String = String(snapped["name"])
				var dist_m: int = int(roundf(Vector2(wpos.x - player.global_position.x, wpos.z - player.global_position.z).length())) if player != null else 0
				active_waypoint = {
					"pos": wpos,
					"name": wname,
					"outpost_id": sid,
					"outpost": snapped["outpost"],
					"is_boss_site": bool(snapped["is_boss_site"]),
					"was_captured_on_set": int(snapped["state"]) == 3,
				}
				AudioManager.play_sfx_2d("ui/ui_craft", -3.0, 0.05, 0.08)
				if main != null and main.has_method("show_toast"):
					main.call("show_toast", "WAYPOINT SET · %s · %dM" % [wname.to_upper(), dist_m], Color(1.0, 0.88, 0.34))
			else:
				# Right-clicked open wilderness on the map -> set custom map marker (or clear if clicking near existing custom marker)
				var click_w: Vector3 = _map_px_to_world(mouse_pos_vp, map_rect_px)
				if not active_waypoint.is_empty() and String(active_waypoint.get("outpost_id", "")) == "_custom_":
					var prev_px: Vector2 = _world_to_map_px(active_waypoint["pos"], map_rect_px)
					if prev_px.distance_to(mouse_pos_vp) <= 24.0:
						clear_waypoint(false)
						AudioManager.play_sfx_2d("ui/ui_wheel_open", -6.0, 0.04, 0.08)
						return
				var dist_c: int = int(roundf(Vector2(click_w.x - player.global_position.x, click_w.z - player.global_position.z).length())) if player != null else 0
				active_waypoint = {
					"pos": click_w,
					"name": "MAP MARKER",
					"outpost_id": "_custom_",
					"outpost": null,
					"is_boss_site": false,
					"was_captured_on_set": true,
				}
				AudioManager.play_sfx_2d("ui/ui_craft", -4.0, 0.05, 0.08)
				if main != null and main.has_method("show_toast"):
					main.call("show_toast", "WAYPOINT SET · %dM" % dist_c, Color(1.0, 0.88, 0.34))
			map_canvas.queue_redraw()
			get_viewport().set_input_as_handled()


# ==============================================================================
# FULL-SCREEN WORLD MAP RENDERER (BORDERLESS FAR CRY PRIMAL STYLE)
# ==============================================================================

func _draw_text_shadow(ctrl: Control, pos: Vector2, text: String, fsize: int, col: Color, align: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0) -> void:
	if ui_font == null:
		return
	ctrl.draw_string(ui_font, pos + Vector2(1.5, 1.5), text, align, width, fsize, Color(0.02, 0.02, 0.02, 0.94 * col.a))
	ctrl.draw_string(ui_font, pos, text, align, width, fsize, col)


func _draw_dashed_line(ctrl: Control, a: Vector2, b: Vector2, col: Color, width: float, dash_len: float = 10.0, gap_len: float = 7.0) -> void:
	var diff: Vector2 = b - a
	var total: float = diff.length()
	if total < 1.0:
		return
	var dir: Vector2 = diff / total
	var phase: float = fmod(anim_t * 28.0, dash_len + gap_len)
	var d: float = -phase
	while d < total:
		var s0: float = maxf(0.0, d)
		var s1: float = minf(total, d + dash_len)
		if s1 > s0 + 0.5:
			ctrl.draw_line(a + dir * s0, a + dir * s1, Color(0.04, 0.03, 0.01, 0.72), width + 2.2, true)
			ctrl.draw_line(a + dir * s0, a + dir * s1, col, width, true)
		d += dash_len + gap_len


func _get_route_world_points(from_w: Vector3, to_wp: Dictionary) -> Array[Vector3]:
	var pts: Array[Vector3] = [from_w]
	var dst: Vector3 = to_wp.get("pos", Vector3.ZERO)
	# Smart routing into Ice Cave Citadel: guide through Glacier Arch Gate when approaching from outside the canyon!
	if bool(to_wp.get("is_boss_site", false)):
		var player_outside_gate: bool = (from_w.z > GLACIER_GATE_POS.z + 10.0) or (from_w.x > GLACIER_GATE_POS.x + 18.0)
		if player_outside_gate:
			pts.append(GLACIER_GATE_POS)
			pts.append(Vector3(-50.0, 39.0, -344.0))
	pts.append(dst)
	return pts


func _draw_full_map() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	map_rect_px = _compute_map_rect()

	# Rich smoky charcoal backdrop
	map_canvas.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.025, 0.025, 0.02, 0.86), true)

	# Subtle warm shadow glow behind map plate
	map_canvas.draw_rect(map_rect_px.grow(8.0), Color(0.02, 0.018, 0.014, 0.94), true)
	map_canvas.draw_rect(map_rect_px.grow(2.0), Color(0.68, 0.58, 0.40, 0.62), false, 2.0)

	# Real 512x512 baked Kargor Valley terrain map!
	var tex: Texture2D = minimap.get("baked_map_texture") if minimap != null else null
	if tex != null:
		map_canvas.draw_texture_rect(tex, map_rect_px, false, Color(0.95, 0.93, 0.88, 1.0))
	else:
		map_canvas.draw_rect(map_rect_px, Color(0.16, 0.19, 0.14, 1.0), true)

	# Fog of War shroud over unexplored territory (cleared by walking or lighting outpost bonfires!)
	if fog_dirty or fog_tex == null:
		_rebuild_fog_texture()
	if fog_tex != null:
		map_canvas.draw_texture_rect(fog_tex, map_rect_px, false, Color.WHITE)

	# Subtle aged compass grid lines & cardinal N/S/E/W letters
	var mid_x: float = map_rect_px.position.x + map_rect_px.size.x * 0.5
	var mid_y: float = map_rect_px.position.y + map_rect_px.size.y * 0.5
	map_canvas.draw_line(Vector2(mid_x, map_rect_px.position.y), Vector2(mid_x, map_rect_px.end.y), Color(0.92, 0.86, 0.72, 0.09), 1.0)
	map_canvas.draw_line(Vector2(map_rect_px.position.x, mid_y), Vector2(map_rect_px.end.x, mid_y), Color(0.92, 0.86, 0.72, 0.09), 1.0)
	_draw_text_shadow(map_canvas, Vector2(mid_x - 6.0, map_rect_px.position.y + 18.0), "N", 16, Color(0.98, 0.92, 0.76, 0.88))
	_draw_text_shadow(map_canvas, Vector2(mid_x - 5.0, map_rect_px.end.y - 7.0), "S", 14, Color(0.90, 0.84, 0.70, 0.65))
	_draw_text_shadow(map_canvas, Vector2(map_rect_px.position.x + 8.0, mid_y + 5.0), "W", 14, Color(0.90, 0.84, 0.70, 0.65))
	_draw_text_shadow(map_canvas, Vector2(map_rect_px.end.x - 18.0, mid_y + 5.0), "E", 14, Color(0.90, 0.84, 0.70, 0.65))

	# Header & Outpost discovery / capture progress (shows total scale 22 to invite curiosity!)
	var markers: Array[Dictionary] = _collect_map_markers()
	var total_ops: int = 0
	var claimed_ops: int = 0
	var discovered_ops: int = 0
	if game_flow != null:
		var all_ops: Variant = game_flow.get("outposts")
		if all_ops is Array:
			for op_c in all_ops:
				if not is_instance_valid(op_c):
					continue
				total_ops += 1
				var st_c: int = int(op_c.get("state"))
				var oid_c: String = String(op_c.get("outpost_id"))
				if st_c == 3:
					claimed_ops += 1
					discovered_ops += 1
				elif game_flow.has_method("is_outpost_discovered") and bool(game_flow.call("is_outpost_discovered", oid_c)):
					discovered_ops += 1

	var hdr_y: float = maxf(28.0, map_rect_px.position.y - 24.0)
	_draw_text_shadow(map_canvas, Vector2(map_rect_px.position.x, hdr_y), "KARGOR VALLEY — WORLD MAP", 22, Color(0.98, 0.90, 0.64, 1.0))
	var prog_txt: String = "CLAIMED %d/%d  ·  DISCOVERED %d/%d" % [claimed_ops, total_ops, discovered_ops, total_ops]
	var psz: Vector2 = ui_font.get_string_size(prog_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
	_draw_text_shadow(map_canvas, Vector2(map_rect_px.end.x - psz.x, hdr_y - 2.0), prog_txt, 15, Color(0.74, 0.92, 0.78, 0.96))

	# Active Waypoint dashed golden route line (drawn underneath icons so icons stay crisp!)
	var ppos: Vector3 = player.global_position if player != null else Vector3.ZERO
	if not active_waypoint.is_empty() and player != null:
		var rpts: Array[Vector3] = _get_route_world_points(ppos, active_waypoint)
		for i in range(rpts.size() - 1):
			var pa: Vector2 = _world_to_map_px(rpts[i], map_rect_px)
			var pb: Vector2 = _world_to_map_px(rpts[i + 1], map_rect_px)
			_draw_dashed_line(map_canvas, pa, pb, Color(1.0, 0.86, 0.28, 0.96), 2.8, 11.0, 7.0)

	# Draw all Outposts & Landmarks
	var active_id: String = String(active_waypoint.get("outpost_id", ""))
	var hover_id: String = String(hovered_marker.get("id", ""))
	for mk in markers:
		var pt: Vector2 = _world_to_map_px(mk["pos"], map_rect_px)
		var kind: String = String(mk["kind"])
		var ost: int = int(mk["state"])
		var is_boss_site: bool = bool(mk["is_boss_site"])
		var is_warlord_site: bool = bool(mk.get("is_warlord_site", false))
		var ward_broken: bool = bool(mk.get("ward_broken", false))
		var is_sel: bool = (active_id != "" and String(mk["id"]) == active_id)
		var is_hov: bool = (hover_id != "" and String(mk["id"]) == hover_id)

		if is_sel:
			var pulse: float = 0.5 + 0.5 * sin(anim_t * 6.5)
			map_canvas.draw_arc(pt, 15.0 + pulse * 4.5, 0.0, TAU, 28, Color(1.0, 0.86, 0.24, 0.95 - pulse * 0.35), 2.4, true)
			map_canvas.draw_arc(pt, 11.5, 0.0, TAU, 24, Color(1.0, 0.94, 0.58, 0.85), 1.5, true)
		elif is_hov:
			map_canvas.draw_arc(pt, 13.0, 0.0, TAU, 24, Color(0.98, 0.94, 0.80, 0.85), 1.8, true)

		if kind == "village" or kind == "cave":
			map_canvas.draw_circle(pt, 7.5, Color(0.04, 0.04, 0.04, 0.94))
			map_canvas.draw_circle(pt, 5.8, Color(0.30, 0.56, 0.62, 0.96) if kind == "village" else Color(0.54, 0.48, 0.36, 0.96))
			_draw_map_diamond(pt, 3.0, Color(0.98, 0.96, 0.88, 1.0))
		elif is_boss_site:
			# Iconic horned Warlord Skull marker for Final Boss Citadel!
			var bp: float = 0.5 + 0.5 * sin(anim_t * 5.0)
			var bcol: Color = Color(0.20, 0.72, 0.56, 1.0) if ost == 3 else Color(0.92, 0.16, 0.12, 1.0)
			var bone_c: Color = Color(0.76, 0.94, 0.88, 0.96) if ost == 3 else Color(0.98, 0.95, 0.86, 1.0)
			var eye_c: Color = Color(0.06, 0.14, 0.12, 0.98) if ost == 3 else Color(0.98, 0.28, 0.12, 0.95)
			var skull_sc: float = 1.24 if (is_hov or is_sel) else 1.08
			map_canvas.draw_circle(pt, 15.0 + bp * 2.5, Color(bcol.r, bcol.g, bcol.b, 0.22 + 0.10 * bp))
			map_canvas.draw_circle(pt, 11.4 * skull_sc * 0.92, Color(0.05, 0.025, 0.02, 0.92))
			_draw_warlord_skull(pt, skull_sc, bcol, bone_c, eye_c)
			# Hide permanent label while hovering nearby so hover tooltip NEVER overlaps it!
			var hide_perm_lbl: bool = false
			if not hovered_marker.is_empty():
				var hpt_chk: Vector2 = _world_to_map_px(hovered_marker["pos"], map_rect_px)
				if hpt_chk.distance_to(pt) < 165.0:
					hide_perm_lbl = true
			if not hide_perm_lbl:
				_draw_text_shadow(map_canvas, pt + Vector2(-54.0, -16.0), "ICE CAVE CITADEL", 12, Color(1.0, 0.84, 0.46, 0.96))
		elif is_warlord_site:
			# Distinct Crowned Warlord Stronghold marker (anonymous '?' Rumor until actually encountered!)
			var wp: float = 0.5 + 0.5 * sin(anim_t * 4.4)
			var w_sc: float = 1.18 if (is_hov or is_sel) else 1.02
			var warlord_known: bool = bool(mk.get("warlord_known", true))
			var hide_w_lbl: bool = false
			if not hovered_marker.is_empty():
				var hpt_w: Vector2 = _world_to_map_px(hovered_marker["pos"], map_rect_px)
				if hpt_w.distance_to(pt) < 135.0:
					hide_w_lbl = true
			if not warlord_known and not ward_broken:
				# Mysterious frosted Ice Ward rumor crest (Information Gap: know a Ward exists, not who guards it!)
				map_canvas.draw_circle(pt, 12.8 + wp * 2.4, Color(0.40, 0.84, 1.0, 0.14 + 0.08 * wp))
				map_canvas.draw_circle(pt, 9.2 * w_sc, Color(0.05, 0.07, 0.09, 0.94))
				map_canvas.draw_arc(pt, 9.2 * w_sc, 0.0, TAU, 24, Color(0.56, 0.90, 1.0, 0.88), 1.8, true)
				_draw_text_shadow(map_canvas, pt + Vector2(-4.2 * w_sc, 5.2 * w_sc), "?", int(roundf(14.0 * w_sc)), Color(0.84, 0.96, 1.0, 0.96))
				if not hide_w_lbl:
					_draw_text_shadow(map_canvas, pt + Vector2(13.0, 4.0), "ICE WARD ?", 11, Color(0.68, 0.90, 0.98, 0.86))
			else:
				var crown_c: Color = Color(0.28, 0.82, 0.64, 1.0) if (ost == 3 or ward_broken) else Color(1.0, 0.78, 0.24, 1.0)
				var body_c: Color = Color(0.18, 0.58, 0.48, 0.98) if (ost == 3) else (Color(0.94, 0.72, 0.16, 0.98) if ost == 2 else Color(0.84, 0.16, 0.14, 0.98))
				var gem_c: Color = Color(0.54, 1.0, 0.78, 1.0) if ward_broken else Color(0.46, 0.92, 1.0, 1.0)
				if not ward_broken:
					map_canvas.draw_circle(pt, 13.0 + wp * 2.2, Color(0.36, 0.84, 1.0, 0.18 + 0.10 * wp))
				_draw_stronghold_crown(pt, w_sc, body_c, crown_c, gem_c)
				if not hide_w_lbl:
					var wspec_l: Dictionary = mk.get("warlord_spec", {})
					var sname: String = String(wspec_l.get("short_name", "WARLORD"))
					var lbl_c: Color = Color(0.62, 0.94, 0.82, 0.90) if ward_broken else Color(1.0, 0.86, 0.42, 0.96)
					_draw_text_shadow(map_canvas, pt + Vector2(13.0, 4.0), sname, 11, lbl_c)
		else:
			var r_ic: float = 7.4 if (is_hov or is_sel) else 6.4
			map_canvas.draw_circle(pt, r_ic + 1.5, Color(0.04, 0.02, 0.02, 0.94))
			if ost == 3: # Claimed
				map_canvas.draw_circle(pt, r_ic, Color(0.20, 0.58, 0.52, 0.98))
				_draw_map_diamond(pt, 3.2, Color(0.90, 1.0, 0.96, 1.0))
			elif ost == 2: # Cleared unlit
				map_canvas.draw_circle(pt, r_ic, Color(0.94, 0.72, 0.16, 0.98))
				_draw_map_diamond(pt, 3.4, Color(1.0, 0.98, 0.82, 1.0))
			else: # Hostile / Alerted
				map_canvas.draw_circle(pt, r_ic, Color(0.78, 0.16, 0.13, 0.98))
				_draw_map_diamond(pt, 3.0, Color(0.99, 0.94, 0.88, 1.0))

	# Custom wilderness waypoint diamond (if right-clicked away from outposts)
	if not active_waypoint.is_empty() and active_id == "_custom_":
		var cpt: Vector2 = _world_to_map_px(active_waypoint["pos"], map_rect_px)
		var pulse_c: float = 0.5 + 0.5 * sin(anim_t * 6.5)
		map_canvas.draw_arc(cpt, 12.0 + pulse_c * 3.5, 0.0, TAU, 24, Color(1.0, 0.86, 0.24, 0.92), 2.2, true)
		_draw_map_diamond(cpt, 7.2, Color(0.04, 0.03, 0.01, 0.95))
		_draw_map_diamond(cpt, 5.4, Color(1.0, 0.86, 0.24, 1.0))

	# Player directional arrowhead on full map (North = -Z = up; player look = (-sin(yaw), -cos(yaw)))
	if player != null:
		var pp: Vector2 = _world_to_map_px(ppos, map_rect_px)
		var pyaw: float = float(player.get("cam_yaw"))
		var pdir := Vector2(-sin(pyaw), -cos(pyaw)).normalized()
		var perp := Vector2(-pdir.y, pdir.x)
		var p_out := PackedVector2Array([
			pp + pdir * 11.5,
			pp - pdir * 8.0 + perp * 7.8,
			pp - pdir * 3.4,
			pp - pdir * 8.0 - perp * 7.8,
		])
		var p_in := PackedVector2Array([
			pp + pdir * 9.0,
			pp - pdir * 6.0 + perp * 5.8,
			pp - pdir * 2.0,
			pp - pdir * 6.0 - perp * 5.8,
		])
		map_canvas.draw_colored_polygon(p_out, Color(0.03, 0.03, 0.02, 0.96))
		map_canvas.draw_colored_polygon(p_in, Color(1.0, 0.98, 0.92, 1.0))

	# Floating hover tooltip (borderless crisp parchment text with dark drop shadow!)
	if not hovered_marker.is_empty():
		var hpt: Vector2 = _world_to_map_px(hovered_marker["pos"], map_rect_px)
		var hname: String = String(hovered_marker["name"]).to_upper()
		var hdist: int = int(roundf(Vector2((hovered_marker["pos"] as Vector3).x - ppos.x, (hovered_marker["pos"] as Vector3).z - ppos.z).length()))
		var st_i: int = int(hovered_marker["state"])
		var hstatus: String
		var hcol: Color
		if String(hovered_marker["kind"]) != "outpost":
			hstatus = "LANDMARK · %dM" % hdist
			hcol = Color(0.84, 0.94, 0.92, 1.0)
		elif st_i == 3:
			hstatus = "CLAIMED · %dM" % hdist
			hcol = Color(0.56, 0.96, 0.78, 1.0)
		elif bool(hovered_marker["is_boss_site"]):
			hstatus = "FINAL BOSS KRAVN · %dM" % hdist
			hcol = Color(1.0, 0.56, 0.34, 1.0)
		elif bool(hovered_marker.get("is_warlord_site", false)):
			var hw_spec: Dictionary = hovered_marker.get("warlord_spec", {})
			var hw_broken: bool = bool(hovered_marker.get("ward_broken", false))
			var hw_known: bool = bool(hovered_marker.get("warlord_known", true))
			if st_i == 3:
				hstatus = "ICE WARD BROKEN · CLAIMED · %dM" % hdist
				hcol = Color(0.56, 0.96, 0.78, 1.0)
			elif hw_broken:
				hstatus = "WARD BROKEN · LIGHT BONFIRE · %dM" % hdist
				hcol = Color(1.0, 0.88, 0.34, 1.0)
			elif not hw_known:
				hstatus = "RUMORED ICE WARD · UNKNOWN WARLORD · %dM" % hdist
				hcol = Color(0.68, 0.92, 1.0, 1.0)
			else:
				hstatus = "ICE WARD · %s · %dM" % [String(hw_spec.get("title", "WARLORD CAPTAIN")), hdist]
				hcol = Color(0.56, 0.94, 1.0, 1.0)
		elif st_i == 2:
			hstatus = "LIGHT BONFIRE · %dM" % hdist
			hcol = Color(1.0, 0.88, 0.34, 1.0)
		else:
			hstatus = "HOSTILE OUTPOST · %dM" % hdist
			hcol = Color(1.0, 0.44, 0.36, 1.0)

		var tip_w: float = 216.0
		var tip_x: float = hpt.x + 24.0
		if tip_x + tip_w > map_rect_px.end.x - 8.0:
			tip_x = hpt.x - tip_w - 16.0
		tip_x = clampf(tip_x, map_rect_px.position.x + 8.0, map_rect_px.end.x - tip_w)
		var tip_y: float = clampf(hpt.y - 20.0, map_rect_px.position.y + 30.0, map_rect_px.end.y - 44.0)
		# Silky borderless feathered dark smoke halo (zero stepped rings, zero square box!)
		if soft_shadow_tex != null:
			var sc_rect := Rect2(Vector2(tip_x - 36.0, tip_y - 34.0), Vector2(276.0, 102.0))
			map_canvas.draw_texture_rect(soft_shadow_tex, sc_rect, false, Color(1.0, 1.0, 1.0, 0.96))
		_draw_text_shadow(map_canvas, Vector2(tip_x, tip_y), hname, 16, Color(1.0, 0.96, 0.84, 1.0))
		_draw_text_shadow(map_canvas, Vector2(tip_x, tip_y + 17.0), hstatus, 13, hcol)
		var is_ft_ready: bool = (int(hovered_marker["state"]) == 3)
		var wp_hint: String = "RMB CLEAR WAYPOINT" if (hover_id == active_id and active_id != "") else "RMB SET WAYPOINT"
		var act_hint: String = ("LMB FAST TRAVEL · " + wp_hint) if is_ft_ready else wp_hint
		_draw_text_shadow(map_canvas, Vector2(tip_x, tip_y + 32.0), act_hint, 11, Color(0.76, 1.0, 0.72, 0.96) if is_ft_ready else Color(0.96, 0.88, 0.58, 0.92))

	# Footer guidance bar & cleanly spaced icon legend (zero overlap!)
	var foot_y: float = map_rect_px.end.y + 24.0
	var hint_y: float = foot_y
	if not active_waypoint.is_empty():
		var wpos_f: Vector3 = active_waypoint["pos"]
		var wdist_f: int = int(roundf(Vector2(wpos_f.x - ppos.x, wpos_f.z - ppos.z).length()))
		var wp_txt: String = "WAYPOINT · %s · %dM" % [String(active_waypoint["name"]).to_upper(), wdist_f]
		_draw_text_shadow(map_canvas, Vector2(map_rect_px.position.x, foot_y), wp_txt, 14, Color(1.0, 0.88, 0.34, 1.0))
		hint_y += 19.0
	var hint_txt: String = "LMB FAST TRAVEL · RMB WAYPOINT · M / ESC CLOSE"
	_draw_text_shadow(map_canvas, Vector2(map_rect_px.position.x, hint_y), hint_txt, 11, Color(0.84, 0.80, 0.70, 0.90))

	# Tiny right-aligned icon legend (Boss Skull / Hostile / Claimed)
	var leg_y: float = foot_y - 3.0
	var lx_clm: float = map_rect_px.end.x - 68.0
	var lx_host: float = lx_clm - 82.0
	var lx_ward: float = lx_host - 66.0
	var lx_boss: float = lx_ward - 62.0
	_draw_warlord_skull(Vector2(lx_boss, leg_y - 2.0), 0.72, Color(0.92, 0.16, 0.12, 1.0), Color(0.98, 0.95, 0.86, 1.0), Color(0.98, 0.28, 0.12, 0.95))
	_draw_text_shadow(map_canvas, Vector2(lx_boss + 13.0, leg_y + 3.0), "BOSS", 12, Color(1.0, 0.82, 0.46, 0.94))
	_draw_stronghold_crown(Vector2(lx_ward, leg_y - 1.0), 0.72, Color(0.84, 0.16, 0.14, 0.98), Color(1.0, 0.78, 0.24, 1.0), Color(0.46, 0.92, 1.0, 1.0))
	_draw_text_shadow(map_canvas, Vector2(lx_ward + 11.0, leg_y + 3.0), "WARD", 12, Color(0.62, 0.94, 1.0, 0.94))
	map_canvas.draw_circle(Vector2(lx_host, leg_y - 1.0), 5.0, Color(0.78, 0.16, 0.13, 0.98))
	_draw_map_diamond(Vector2(lx_host, leg_y - 1.0), 2.3, Color(0.99, 0.94, 0.88, 1.0))
	_draw_text_shadow(map_canvas, Vector2(lx_host + 11.0, leg_y + 3.0), "HOSTILE", 12, Color(0.94, 0.68, 0.62, 0.92))
	map_canvas.draw_circle(Vector2(lx_clm, leg_y - 1.0), 5.0, Color(0.20, 0.58, 0.52, 0.98))
	_draw_map_diamond(Vector2(lx_clm, leg_y - 1.0), 2.3, Color(0.90, 1.0, 0.96, 1.0))
	_draw_text_shadow(map_canvas, Vector2(lx_clm + 11.0, leg_y + 3.0), "CLAIMED", 12, Color(0.68, 0.94, 0.86, 0.92))


func _draw_soft_oval(center: Vector2, radii: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	var segs: int = 20
	for i in range(segs):
		var a: float = TAU * float(i) / float(segs)
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	map_canvas.draw_colored_polygon(pts, col)


func _draw_warlord_skull(pt: Vector2, sc: float, accent_col: Color, bone_col: Color, eye_col: Color) -> void:
	var dark := Color(0.04, 0.02, 0.015, 0.98)
	# Curved Kravn warlord horns flaring left & right above cranium
	var horn_l := PackedVector2Array([
		pt + Vector2(-4.4 * sc, -4.6 * sc),
		pt + Vector2(-9.8 * sc, -8.2 * sc),
		pt + Vector2(-11.4 * sc, -12.4 * sc),
		pt + Vector2(-7.8 * sc, -9.2 * sc),
		pt + Vector2(-3.2 * sc, -6.2 * sc),
	])
	var horn_r := PackedVector2Array([
		pt + Vector2(4.4 * sc, -4.6 * sc),
		pt + Vector2(9.8 * sc, -8.2 * sc),
		pt + Vector2(11.4 * sc, -12.4 * sc),
		pt + Vector2(7.8 * sc, -9.2 * sc),
		pt + Vector2(3.2 * sc, -6.2 * sc),
	])
	map_canvas.draw_colored_polygon(horn_l, dark)
	map_canvas.draw_colored_polygon(horn_r, dark)
	map_canvas.draw_polyline(PackedVector2Array([pt + Vector2(-4.4 * sc, -5.2 * sc), pt + Vector2(-8.8 * sc, -8.2 * sc), pt + Vector2(-10.4 * sc, -11.4 * sc)]), accent_col, 2.0 * sc, true)
	map_canvas.draw_polyline(PackedVector2Array([pt + Vector2(4.4 * sc, -5.2 * sc), pt + Vector2(8.8 * sc, -8.2 * sc), pt + Vector2(10.4 * sc, -11.4 * sc)]), accent_col, 2.0 * sc, true)

	# Heavy dark skull silhouette backing
	var bg_pts := PackedVector2Array([
		pt + Vector2(-5.4 * sc, -7.2 * sc),
		pt + Vector2(0.0, -9.2 * sc),
		pt + Vector2(5.4 * sc, -7.2 * sc),
		pt + Vector2(8.0 * sc, -1.8 * sc),
		pt + Vector2(7.4 * sc, 3.0 * sc),
		pt + Vector2(4.8 * sc, 5.2 * sc),
		pt + Vector2(4.6 * sc, 9.2 * sc),
		pt + Vector2(-4.6 * sc, 9.2 * sc),
		pt + Vector2(-4.8 * sc, 5.2 * sc),
		pt + Vector2(-7.4 * sc, 3.0 * sc),
		pt + Vector2(-8.0 * sc, -1.8 * sc),
	])
	map_canvas.draw_colored_polygon(bg_pts, dark)

	# Bone-ivory cranium + sharp cheekbones + jaw
	var skull_pts := PackedVector2Array([
		pt + Vector2(-4.4 * sc, -6.0 * sc),
		pt + Vector2(0.0, -7.8 * sc),
		pt + Vector2(4.4 * sc, -6.0 * sc),
		pt + Vector2(6.6 * sc, -1.4 * sc),
		pt + Vector2(5.9 * sc, 2.2 * sc),
		pt + Vector2(3.5 * sc, 3.8 * sc),
		pt + Vector2(3.4 * sc, 7.6 * sc),
		pt + Vector2(-3.4 * sc, 7.6 * sc),
		pt + Vector2(-3.5 * sc, 3.8 * sc),
		pt + Vector2(-5.9 * sc, 2.2 * sc),
		pt + Vector2(-6.6 * sc, -1.4 * sc),
	])
	map_canvas.draw_colored_polygon(skull_pts, bone_col)

	# Fierce eye sockets + optional glowing ember pupil
	map_canvas.draw_colored_polygon(PackedVector2Array([
		pt + Vector2(-4.8 * sc, -1.8 * sc),
		pt + Vector2(-1.4 * sc, -0.8 * sc),
		pt + Vector2(-1.9 * sc, 1.8 * sc),
		pt + Vector2(-4.6 * sc, 1.4 * sc),
	]), dark)
	map_canvas.draw_colored_polygon(PackedVector2Array([
		pt + Vector2(4.8 * sc, -1.8 * sc),
		pt + Vector2(1.4 * sc, -0.8 * sc),
		pt + Vector2(1.9 * sc, 1.8 * sc),
		pt + Vector2(4.6 * sc, 1.4 * sc),
	]), dark)
	map_canvas.draw_circle(pt + Vector2(-3.2 * sc, 0.2 * sc), 1.05 * sc, eye_col)
	map_canvas.draw_circle(pt + Vector2(3.2 * sc, 0.2 * sc), 1.05 * sc, eye_col)

	# Nasal cavity triangle
	map_canvas.draw_colored_polygon(PackedVector2Array([
		pt + Vector2(0.0, 1.0 * sc),
		pt + Vector2(1.25 * sc, 3.5 * sc),
		pt + Vector2(-1.25 * sc, 3.5 * sc),
	]), dark)

	# Teeth divider notches on lower jaw
	for tx in [-1.6, 0.0, 1.6]:
		map_canvas.draw_line(
			pt + Vector2(tx * sc, 4.9 * sc),
			pt + Vector2(tx * sc, 7.6 * sc),
			dark,
			maxf(1.1, 1.25 * sc),
			false
		)


func _draw_stronghold_crown(pt: Vector2, sc: float, body_col: Color, crown_col: Color, gem_col: Color) -> void:
	var dark := Color(0.04, 0.02, 0.015, 0.98)
	# Dark octagonal stronghold shield backing
	map_canvas.draw_circle(pt, 9.6 * sc, dark)
	map_canvas.draw_circle(pt, 8.0 * sc, body_col)
	# Crown silhouette above center
	var crown_bg := PackedVector2Array([
		pt + Vector2(-6.8 * sc, 3.2 * sc),
		pt + Vector2(-7.8 * sc, -4.8 * sc),
		pt + Vector2(-3.4 * sc, -1.0 * sc),
		pt + Vector2(0.0, -7.2 * sc),
		pt + Vector2(3.4 * sc, -1.0 * sc),
		pt + Vector2(7.8 * sc, -4.8 * sc),
		pt + Vector2(6.8 * sc, 3.2 * sc),
	])
	map_canvas.draw_colored_polygon(crown_bg, dark)
	var crown_fg := PackedVector2Array([
		pt + Vector2(-5.4 * sc, 2.0 * sc),
		pt + Vector2(-6.2 * sc, -3.6 * sc),
		pt + Vector2(-2.6 * sc, -0.2 * sc),
		pt + Vector2(0.0, -5.6 * sc),
		pt + Vector2(2.6 * sc, -0.2 * sc),
		pt + Vector2(6.2 * sc, -3.6 * sc),
		pt + Vector2(5.4 * sc, 2.0 * sc),
	])
	map_canvas.draw_colored_polygon(crown_fg, crown_col)
	# Frost Ice Ward gem in center of crown
	_draw_map_diamond(pt + Vector2(0.0, 0.2 * sc), 2.3 * sc, gem_col)


func _draw_map_diamond(pt: Vector2, r: float, col: Color) -> void:
	map_canvas.draw_colored_polygon(PackedVector2Array([
		pt + Vector2(0.0, -r),
		pt + Vector2(r * 0.85, 0.0),
		pt + Vector2(0.0, r),
		pt + Vector2(-r * 0.85, 0.0),
	]), col)


# ==============================================================================
# 3D SCREEN-SPACE GOLDEN COMPASS BEACON (IN-GAME NAVIGATION GUIDANCE!)
# ==============================================================================

func _draw_hud_beacon() -> void:
	if active_waypoint.is_empty() or player == null or not is_instance_valid(player):
		return
	var cam: Camera3D = player.get("camera")
	if cam == null or not is_instance_valid(cam):
		return

	var ppos: Vector3 = player.global_position
	var final_pos: Vector3 = active_waypoint.get("pos", Vector3.ZERO)
	var beacon_target: Vector3 = final_pos
	var wname: String = String(active_waypoint.get("name", "WAYPOINT")).to_upper()

	# Smart intermediate canyon entrance guidance for Ice Cave Citadel!
	if bool(active_waypoint.get("is_boss_site", false)):
		var dist_gate: float = Vector2(ppos.x - GLACIER_GATE_POS.x, ppos.z - GLACIER_GATE_POS.z).length()
		if ppos.z > GLACIER_GATE_POS.z + 8.0 and dist_gate > 22.0:
			beacon_target = GLACIER_GATE_POS
			wname = "ICE CAVE GATE"

	var total_dist: int = int(roundf(Vector2(final_pos.x - ppos.x, final_pos.z - ppos.z).length()))
	var world_pt: Vector3 = beacon_target + Vector3(0.0, 5.0, 0.0)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var center: Vector2 = vp * 0.5
	var margin_x: float = 54.0
	var margin_top: float = 68.0
	var margin_bot: float = 96.0

	var behind: bool = cam.is_position_behind(world_pt)
	var sp: Vector2 = cam.unproject_position(world_pt)
	if behind:
		# Flip screen vector across screen center so arrow points cleanly left/right toward the behind target!
		var from_c: Vector2 = sp - center
		if from_c.length_squared() < 1.0:
			from_c = Vector2(1.0, 0.0)
		sp = center - from_c.normalized() * maxf(vp.x, vp.y)

	var clamped: bool = behind or (sp.x < margin_x or sp.x > vp.x - margin_x or sp.y < margin_top or sp.y > vp.y - margin_bot)
	var draw_pt: Vector2 = sp
	var edge_dir := Vector2.ZERO
	if clamped:
		var dvec: Vector2 = sp - center
		if dvec.length_squared() < 0.01:
			dvec = Vector2(0.0, -1.0)
		edge_dir = dvec.normalized()
		var max_dx: float = (vp.x * 0.5) - margin_x
		var max_dy_top: float = (vp.y * 0.5) - margin_top
		var max_dy_bot: float = (vp.y * 0.5) - margin_bot
		var tx: float = (max_dx / absf(edge_dir.x)) if absf(edge_dir.x) > 0.001 else 1e9
		var ty: float = ((max_dy_top if edge_dir.y < 0.0 else max_dy_bot) / absf(edge_dir.y)) if absf(edge_dir.y) > 0.001 else 1e9
		var t_hit: float = minf(tx, ty)
		draw_pt = center + edge_dir * t_hit

	var pulse: float = 0.5 + 0.5 * sin(anim_t * 5.2)
	var gold := Color(1.0, 0.86, 0.28, 0.98)
	var dark := Color(0.04, 0.03, 0.01, 0.94)

	# Glowing diamond marker
	beacon_ctrl.draw_arc(draw_pt, 12.5 + pulse * 2.5, 0.0, TAU, 24, Color(1.0, 0.84, 0.24, 0.34 * (1.0 - pulse * 0.4)), 2.0, true)
	beacon_ctrl.draw_colored_polygon(PackedVector2Array([
		draw_pt + Vector2(0.0, -10.5),
		draw_pt + Vector2(8.8, 0.0),
		draw_pt + Vector2(0.0, 10.5),
		draw_pt + Vector2(-8.8, 0.0),
	]), dark)
	beacon_ctrl.draw_colored_polygon(PackedVector2Array([
		draw_pt + Vector2(0.0, -8.0),
		draw_pt + Vector2(6.6, 0.0),
		draw_pt + Vector2(0.0, 8.0),
		draw_pt + Vector2(-6.6, 0.0),
	]), gold)
	beacon_ctrl.draw_circle(draw_pt, 2.4, Color(1.0, 0.99, 0.88, 1.0))

	# Outward directional chevron when clamped to screen rim
	if clamped and edge_dir.length_squared() > 0.01:
		var perp := Vector2(-edge_dir.y, edge_dir.x)
		var tip: Vector2 = draw_pt + edge_dir * 18.0
		var c_l: Vector2 = tip - edge_dir * 6.5 + perp * 6.0
		var c_r: Vector2 = tip - edge_dir * 6.5 - perp * 6.0
		beacon_ctrl.draw_polyline(PackedVector2Array([c_l, tip, c_r]), dark, 4.2, true)
		beacon_ctrl.draw_polyline(PackedVector2Array([c_l, tip, c_r]), gold, 2.2, true)

	# Crisp Special Elite label + live distance in meters (ZERO boxes, ZERO brackets!)
	var dist_txt: String = "%dM" % total_dist
	var dsz: Vector2 = ui_font.get_string_size(dist_txt, HORIZONTAL_ALIGNMENT_CENTER, -1, 14)
	_draw_text_shadow(beacon_ctrl, Vector2(draw_pt.x - dsz.x * 0.5, draw_pt.y + 24.0), dist_txt, 14, Color(1.0, 0.94, 0.68, 0.98))
	if not clamped:
		var nsz: Vector2 = ui_font.get_string_size(wname, HORIZONTAL_ALIGNMENT_CENTER, -1, 13)
		_draw_text_shadow(beacon_ctrl, Vector2(draw_pt.x - nsz.x * 0.5, draw_pt.y - 16.0), wname, 13, Color(1.0, 0.90, 0.48, 0.96))
