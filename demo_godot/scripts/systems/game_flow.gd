extends Node

# ==============================================================================
# PRIMAL PS1 — TIER 1A: GAME FLOW, THREAT TRACKER, NOISE BUS & CHECKPOINTS
# Orthogonal State Machines:
#   - SessionState : EXPLORE / CAMPFIRE_REST / PLAYER_DEAD
#   - ThreatState  : CALM / SUSPICIOUS / COMBAT
# Handles:
#   - Objective HUD (auto-updating on ZoneAtmosphereArea entry & Udam kills)
#   - Campfire Rest UI (Full Heal, Dawn 07:30 / Night 22:00, blocked in COMBAT)
#   - Death Overlay & Respawn at nearest captured checkpoint + Outpost reset
#     + Anti-Softlock starter weapon guarantee
# ==============================================================================

signal noise_emitted(pos: Vector3, radius: float, source: Node3D, kind: String)
signal threat_state_changed(old_state: int, new_state: int)
signal session_state_changed(old_state: int, new_state: int)
signal outpost_captured(outpost: Node)

enum SessionState { EXPLORE, CAMPFIRE_REST, PLAYER_DEAD }
enum ThreatState { CALM, SUSPICIOUS, COMBAT }

const MAX_MELEE_ATTACKERS := 2
const VILLAGE_SAFE_CENTER := Vector3(110.0, 27.0, 70.0)
const VILLAGE_SAFE_RADIUS := 28.0
const SPAWN_SAFE_CENTER := Vector3(110.0, 27.0, 96.0)
const SPAWN_SAFE_RADIUS := 24.0
const CHECKPOINT_SAFE_RADIUS := 16.0

var main: Node3D = null
var player: CharacterBody3D = null

var session_state: int = SessionState.EXPLORE
var threat_state: int = ThreatState.CALM

var active_checkpoint_pos: Vector3 = Vector3(110.0, 28.0, 96.0)
var active_checkpoint_name: String = "Làng Trung Tâm Oros"
var checkpoints: Array[Dictionary] = []

var campfires: Array[Dictionary] = []
var outposts: Array[Node] = []
var enemies: Array[Node] = []
var melee_tokens: Array[Node] = []

var combat_linger_timer: float = 0.0
var ai_manual_pause_timer: float = 0.0
var death_respawn_timer: float = 0.0
var last_killer_name: String = "Kẻ địch"
var active_rest_campfire: Dictionary = {}
var was_mouse_locked_before_rest: bool = false
var rest_opened_frame: int = -1
var prev_time_of_day: float = 8.5

# Compact Top-Right Objective & Threat HUD
var objective_panel: PanelContainer = null
var objective_title: Label = null
var objective_sub: Label = null
var threat_label: Label = null

# Campfire Rest UI Panel
var rest_panel: PanelContainer = null
var rest_subtitle: Label = null

# Player Death Overlay
var death_overlay: Panel = null
var death_detail_label: Label = null
var death_prompt_label: Label = null


func setup(demo_main: Node3D, player_node: CharacterBody3D, hud_canvas: CanvasLayer) -> void:
	main = demo_main
	player = player_node
	checkpoints.clear()
	if player != null:
		active_checkpoint_pos = player.global_position
	checkpoints.append({
		"id": "village_central",
		"name": "Làng Trung Tâm Oros",
		"pos": active_checkpoint_pos,
	})
	if hud_canvas != null:
		_build_objective_hud(hud_canvas)
		_build_rest_panel(hud_canvas)
		_build_death_overlay(hud_canvas)


func _build_objective_hud(canvas: CanvasLayer) -> void:
	# Minimal Far Cry Primal top-right indicator: hidden while calmly exploring,
	# ONLY pops in cleanly inside an Outpost or during active Alert/Combat!
	objective_panel = PanelContainer.new()
	objective_panel.name = "ObjectivePanel"
	objective_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	objective_panel.position = Vector2(-264, 16)
	objective_panel.custom_minimum_size = Vector2(246, 0)
	objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_panel.visible = false

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.04, 0.56)
	sb.border_color = Color(0.76, 0.52, 0.28, 0.72)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(8)
	objective_panel.add_theme_stylebox_override("panel", sb)
	canvas.add_child(objective_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_panel.add_child(vb)

	objective_title = Label.new()
	objective_title.text = ""
	objective_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	objective_title.add_theme_font_size_override("font_size", 15)
	objective_title.add_theme_color_override("font_color", Color(1.0, 0.84, 0.48))
	objective_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(objective_title)

	objective_sub = Label.new()
	objective_sub.text = ""
	objective_sub.visible = false
	objective_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(objective_sub)

	threat_label = Label.new()
	threat_label.text = ""
	threat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	threat_label.add_theme_font_size_override("font_size", 12)
	threat_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.26))
	threat_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(threat_label)


func _build_rest_panel(canvas: CanvasLayer) -> void:
	rest_panel = PanelContainer.new()
	rest_panel.name = "CampfireRestPanel"
	rest_panel.set_anchors_preset(Control.PRESET_CENTER)
	rest_panel.position = Vector2(-215, -135)
	rest_panel.custom_minimum_size = Vector2(430, 0)
	rest_panel.visible = false

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.055, 0.04, 0.92)
	sb.border_color = Color(0.94, 0.62, 0.24, 0.95)
	sb.set_border_width_all(2)
	sb.set_content_margin_all(16)
	rest_panel.add_theme_stylebox_override("panel", sb)
	canvas.add_child(rest_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	rest_panel.add_child(vb)

	var ttl := Label.new()
	ttl.text = "NGHỈ NGƠI TẠI LỬA TRẠI"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.add_theme_font_size_override("font_size", 18)
	ttl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.42))
	vb.add_child(ttl)

	rest_subtitle = Label.new()
	rest_subtitle.text = "Lửa trại an toàn | HP: 100/100"
	rest_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rest_subtitle.add_theme_font_size_override("font_size", 13)
	rest_subtitle.add_theme_color_override("font_color", Color(0.90, 0.86, 0.78))
	vb.add_child(rest_subtitle)

	var btn_heal := _make_rest_button("[1] Hồi đầy sức lực (100 HP)")
	btn_heal.pressed.connect(perform_rest_action.bind("heal"))
	vb.add_child(btn_heal)

	var btn_dawn := _make_rest_button("[2] Ngủ tới Bình minh (07:30) + Hồi đầy HP")
	btn_dawn.pressed.connect(perform_rest_action.bind("dawn"))
	vb.add_child(btn_dawn)

	var btn_night := _make_rest_button("[3] Chờ tới Ban đêm (22:00 — Đánh lén) + Hồi đầy HP")
	btn_night.pressed.connect(perform_rest_action.bind("night"))
	vb.add_child(btn_night)

	var btn_exit := _make_rest_button("[Esc] Rời khỏi lửa trại")
	btn_exit.pressed.connect(close_campfire_rest)
	vb.add_child(btn_exit)


func _make_rest_button(label_text: String) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.add_theme_font_size_override("font_size", 14)
	btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.86, 0.46))
	var sb_n := StyleBoxFlat.new()
	sb_n.bg_color = Color(0.16, 0.11, 0.08, 0.92)
	sb_n.border_color = Color(0.62, 0.42, 0.22, 0.85)
	sb_n.set_border_width_all(1)
	sb_n.set_content_margin_all(8)
	var sb_h := StyleBoxFlat.new()
	sb_h.bg_color = Color(0.28, 0.18, 0.10, 0.98)
	sb_h.border_color = Color(1.0, 0.76, 0.34, 1.0)
	sb_h.set_border_width_all(2)
	sb_h.set_content_margin_all(8)
	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	return btn


func _build_death_overlay(canvas: CanvasLayer) -> void:
	death_overlay = Panel.new()
	death_overlay.name = "DeathOverlay"
	death_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	death_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.02, 0.02, 0.62)
	sb.border_color = Color(0.68, 0.06, 0.05, 0.88)
	sb.set_border_width_all(36)
	sb.border_blend = true
	death_overlay.add_theme_stylebox_override("panel", sb)
	death_overlay.visible = false
	canvas.add_child(death_overlay)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_CENTER)
	vb.position = Vector2(-280, -82)
	vb.custom_minimum_size = Vector2(560, 160)
	vb.add_theme_constant_override("separation", 10)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_overlay.add_child(vb)

	var ttl := Label.new()
	ttl.text = "BẠN ĐÃ GỤC NGÃ"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.add_theme_font_size_override("font_size", 36)
	ttl.add_theme_color_override("font_color", Color(1.0, 0.28, 0.22))
	ttl.add_theme_color_override("font_outline_color", Color(0.05, 0.01, 0.01, 0.95))
	ttl.add_theme_constant_override("outline_size", 8)
	vb.add_child(ttl)

	death_detail_label = Label.new()
	death_detail_label.text = "Bị hạ bởi kẻ địch"
	death_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_detail_label.add_theme_font_size_override("font_size", 17)
	death_detail_label.add_theme_color_override("font_color", Color(0.98, 0.90, 0.82))
	death_detail_label.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.02, 0.95))
	death_detail_label.add_theme_constant_override("outline_size", 5)
	vb.add_child(death_detail_label)

	death_prompt_label = Label.new()
	death_prompt_label.text = "Nhấn [R] để hồi sinh ngay tại lửa trại gần nhất"
	death_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_prompt_label.add_theme_font_size_override("font_size", 15)
	death_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.46))
	death_prompt_label.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.02, 0.95))
	death_prompt_label.add_theme_constant_override("outline_size", 4)
	vb.add_child(death_prompt_label)


# ==============================================================================
# NOISE BUS, CAMPFIRES, CHECKPOINTS & SAFE HAVENS
# ==============================================================================

func emit_noise(pos: Vector3, radius: float, source: Node3D = null, kind: String = "generic") -> void:
	if radius <= 0.0:
		return
	noise_emitted.emit(pos, radius, source, kind)


func register_campfire(entry: Dictionary) -> void:
	if not entry.has("display_name"):
		if bool(entry.get("is_friendly", false)):
			entry["display_name"] = "Lửa trại Làng Oros"
		else:
			entry["display_name"] = "Lửa trại"
	campfires.append(entry)


func find_campfire_near(pos: Vector3, max_dist: float = 4.2) -> Dictionary:
	var best: Dictionary = {}
	var best_d2: float = max_dist * max_dist
	for cf in campfires:
		var cpos: Vector3 = cf["pos"]
		var d2: float = pos.distance_squared_to(cpos)
		if d2 < best_d2:
			best_d2 = d2
			best = cf
	return best


func set_campfire_lit(cf: Dictionary, lit: bool) -> void:
	if cf.is_empty():
		return
	cf["is_lit"] = lit
	var flames: Array = cf.get("flames", [])
	for f in flames:
		if is_instance_valid(f):
			(f as Node3D).visible = lit
	var embers: Variant = cf.get("embers", null)
	if embers is CPUParticles3D and is_instance_valid(embers):
		(embers as CPUParticles3D).emitting = lit
		(embers as CPUParticles3D).visible = lit
	var smoke: Variant = cf.get("smoke", null)
	if smoke is CPUParticles3D and is_instance_valid(smoke):
		(smoke as CPUParticles3D).emitting = lit
		(smoke as CPUParticles3D).visible = lit
	var lights: Array = cf.get("lights", [])
	for ldict in lights:
		if ldict is Dictionary:
			var orig_e: float = float(ldict.get("orig_energy", ldict.get("base_energy", 4.0)))
			var orig_r: float = float(ldict.get("orig_range", ldict.get("base_range", 24.0)))
			ldict["orig_energy"] = orig_e
			ldict["orig_range"] = orig_r
			ldict["base_energy"] = orig_e if lit else maxf(0.55, orig_e * 0.16)
			ldict["base_range"] = orig_r if lit else maxf(7.5, orig_r * 0.42)


func register_outpost(outpost: Node) -> void:
	if not outposts.has(outpost):
		outposts.append(outpost)


func register_enemy(enemy: Node) -> void:
	if not enemies.has(enemy):
		enemies.append(enemy)


func unregister_enemy(enemy: Node) -> void:
	enemies.erase(enemy)
	melee_tokens.erase(enemy)


func request_melee_token(enemy: Node) -> bool:
	_prune_melee_tokens()
	if melee_tokens.has(enemy):
		return true
	if melee_tokens.size() < MAX_MELEE_ATTACKERS:
		melee_tokens.append(enemy)
		return true
	return false


func release_melee_token(enemy: Node) -> void:
	melee_tokens.erase(enemy)


func _prune_melee_tokens() -> void:
	var keep: Array[Node] = []
	for e in melee_tokens:
		if is_instance_valid(e) and not bool(e.get_meta("is_dead", false)):
			if e.has_method("is_actively_engaging") and bool(e.call("is_actively_engaging")):
				keep.append(e)
	melee_tokens = keep


func notify_combat_activity(duration: float = 5.0) -> void:
	combat_linger_timer = maxf(combat_linger_timer, duration)
	if duration > 0.0 and threat_state != ThreatState.COMBAT:
		var prev := threat_state
		threat_state = ThreatState.COMBAT
		threat_state_changed.emit(prev, threat_state)


func clear_ghost_combat_if_safe() -> void:
	# Immediately drop lingering combat timer when an outpost is cleared and no other enemy targets player!
	var any_active_hostile: bool = false
	for e in enemies:
		if not is_instance_valid(e) or bool(e.get_meta("is_dead", false)):
			continue
		if e.has_method("get_threat_level") and int(e.call("get_threat_level")) >= 2 and e.get("target_node") == player:
			any_active_hostile = true
			break
	if not any_active_hostile:
		combat_linger_timer = 0.0
		_update_threat_state()


func set_session_state(new_state: int) -> void:
	if session_state == new_state:
		return
	var prev := session_state
	session_state = new_state
	session_state_changed.emit(prev, new_state)


func notify_outpost_captured(outpost: Node) -> void:
	if outpost.has_method("get_checkpoint_position"):
		var cp_pos: Vector3 = outpost.call("get_checkpoint_position")
		var cp_name: String = String(outpost.get("display_name"))
		var cp_id: String = String(outpost.get("outpost_id"))
		var found: bool = false
		for cp in checkpoints:
			if String(cp["id"]) == cp_id:
				cp["pos"] = cp_pos
				cp["name"] = cp_name
				found = true
				break
		if not found:
			checkpoints.append({"id": cp_id, "name": cp_name, "pos": cp_pos})
		active_checkpoint_pos = cp_pos
		active_checkpoint_name = cp_name
		if player != null:
			player.set("spawn_point", active_checkpoint_pos)
	outpost_captured.emit(outpost)


func find_nearest_checkpoint(from_pos: Vector3) -> Dictionary:
	if checkpoints.is_empty():
		return {"id": "default", "name": active_checkpoint_name, "pos": active_checkpoint_pos}
	var best: Dictionary = checkpoints[0]
	var best_d2: float = from_pos.distance_squared_to(best["pos"])
	for i in range(1, checkpoints.size()):
		var cp: Dictionary = checkpoints[i]
		var d2: float = from_pos.distance_squared_to(cp["pos"])
		if d2 < best_d2:
			best_d2 = d2
			best = cp
	return best


func is_in_safe_haven(pos: Vector3) -> bool:
	var dv: float = Vector2(pos.x - VILLAGE_SAFE_CENTER.x, pos.z - VILLAGE_SAFE_CENTER.z).length()
	if dv <= VILLAGE_SAFE_RADIUS:
		return true
	var ds: float = Vector2(pos.x - SPAWN_SAFE_CENTER.x, pos.z - SPAWN_SAFE_CENTER.z).length()
	if ds <= SPAWN_SAFE_RADIUS:
		return true
	for cp in checkpoints:
		var cpos: Vector3 = cp["pos"]
		if Vector2(pos.x - cpos.x, pos.z - cpos.z).length() <= CHECKPOINT_SAFE_RADIUS:
			return true
	return false


# ==============================================================================
# CAMPFIRE REST & DEATH / RESPAWN FLOW
# ==============================================================================

func get_campfire_interact_candidate(ppos: Vector3) -> Dictionary:
	# 1. Uncaptured outpost campfires (CLEARED_UNLIT capture or HOSTILE/ALERTED reminder)
	for op in outposts:
		if not is_instance_valid(op):
			continue
		if op.has_method("get_campfire_interact_info"):
			var info: Dictionary = op.call("get_campfire_interact_info", ppos)
			if not info.is_empty():
				return info

	# 2. Friendly lit campfires (Starting Village + Captured Outposts) -> CAMPFIRE_REST
	# Use horizontal 2D distance (5.8m for big Pyres, 4.8m for Campfires) so slopes & large pyre rings always trigger!
	var best_cf: Dictionary = {}
	var best_d2: float = 9999.0
	for cf in campfires:
		if not bool(cf.get("is_friendly", false)) or not bool(cf.get("is_lit", false)):
			continue
		var cpos: Vector3 = cf["pos"]
		if absf(ppos.y - cpos.y) > 3.4:
			continue
		var max_r: float = 5.8 if bool(cf.get("is_pyre", false)) else 4.8
		var dx: float = ppos.x - cpos.x
		var dz: float = ppos.z - cpos.z
		var d2: float = dx * dx + dz * dz
		if d2 <= max_r * max_r and d2 < best_d2:
			best_d2 = d2
			best_cf = cf

	if not best_cf.is_empty():
		var cf_name: String = String(best_cf.get("display_name", "Lửa trại"))
		if threat_state == ThreatState.COMBAT:
			return {
				"kind": "campfire_combat_blocked",
				"campfire": best_cf,
				"label": "%s — Đang giao chiến!" % cf_name,
			}
		return {
			"kind": "campfire_rest",
			"campfire": best_cf,
			"label": "[E] Nghỉ tại %s" % cf_name,
		}
	return {}


func handle_campfire_interact(info: Dictionary) -> bool:
	var kind: String = String(info.get("kind", ""))
	if kind == "campfire_capture":
		var op: Node = info.get("outpost", null)
		if op != null and is_instance_valid(op) and op.has_method("try_light_and_capture"):
			return bool(op.call("try_light_and_capture", player))
	elif kind == "campfire_rest":
		return open_campfire_rest(info.get("campfire", {}))
	elif kind == "campfire_combat_blocked":
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "Không thể nghỉ lửa trại khi đang giao chiến!", Color(1.0, 0.42, 0.28))
		return true
	return false


func is_resting() -> bool:
	return session_state == SessionState.CAMPFIRE_REST


func open_campfire_rest(cf: Dictionary) -> bool:
	if session_state != SessionState.EXPLORE or player == null:
		return false
	if threat_state == ThreatState.COMBAT:
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "Không thể nghỉ lửa trại khi đang giao chiến!", Color(1.0, 0.42, 0.28))
		return false

	active_rest_campfire = cf
	rest_opened_frame = Engine.get_process_frames()
	was_mouse_locked_before_rest = bool(player.get("mouse_locked"))
	player.set("is_resting", true)
	player.set("is_aiming", false)
	player.set("mouse_locked", false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if rest_subtitle != null:
		var cf_name: String = String(cf.get("display_name", "Lửa trại"))
		var cur_hp: float = float(player.get("player_hp"))
		var max_hp_v: float = float(player.get("player_max_hp"))
		var tod: float = float(main.get("time_of_day")) if main != null else 8.5
		var hh: int = int(floor(tod)) % 24
		var mm: int = int(floor((tod - floor(tod)) * 60.0)) % 60
		rest_subtitle.text = "%s | HP: %.0f/%.0f | Giờ: %02d:%02d" % [cf_name, cur_hp, max_hp_v, hh, mm]

	if rest_panel != null:
		rest_panel.visible = true
	set_session_state(SessionState.CAMPFIRE_REST)
	return true


func close_campfire_rest(relock_mouse: bool = true) -> void:
	if rest_panel != null:
		rest_panel.visible = false
	if player != null:
		player.set("is_resting", false)
		if relock_mouse and was_mouse_locked_before_rest and bool(player.get("is_first_person")):
			player.set("mouse_locked", true)
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	active_rest_campfire = {}
	if session_state == SessionState.CAMPFIRE_REST:
		set_session_state(SessionState.EXPLORE)


func perform_rest_action(action: String) -> void:
	if session_state != SessionState.CAMPFIRE_REST or player == null:
		return
	var max_hp_v: float = float(player.get("player_max_hp"))
	player.set("player_hp", max_hp_v)

	if action == "dawn" and main != null:
		main.set("time_of_day", 7.5)
		main.set("cur_night_factor", 0.0)
		prev_time_of_day = 7.5
		var revived: int = on_dawn_respawn(player.global_position, 215.0, false)
		var msg: String = "BÌNH MINH (07:30) — HỒI ĐẦY HP & HỒI SINH KHU VỰC!" if revived > 0 else "BÌNH MINH (07:30) — HỒI ĐẦY 100 HP!"
		main.call("show_toast", msg, Color(1.0, 0.88, 0.48))
	elif action == "night" and main != null:
		main.set("time_of_day", 22.0)
		prev_time_of_day = 22.0
		main.call("show_toast", "BAN ĐÊM (22:00) — THỜI CƠ ĐÁNH LÉN!", Color(0.68, 0.82, 1.0))
	else:
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "HỒI ĐẦY 100 HP!", Color(0.64, 0.96, 0.58))

	close_campfire_rest(true)


func on_dawn_respawn(center_pos: Vector3, radius: float = 215.0, show_banner: bool = true) -> int:
	# Morning Sunrise Respawn: revives killed wildlife, killed roaming Udam patrols,
	# and uncaptured outpost reinforcements around center_pos (keeping CAPTURED outposts safe!).
	var total_revived: int = 0

	# 1. Revive dead wildlife (Goats, Mammoths, Rhinos, Predators) at safe distance >= 36m
	if main != null:
		var wd: Node = main.get("wildlife_director")
		if wd != null and wd.has_method("revive_dead_mobs_in_area"):
			total_revived += int(wd.call("revive_dead_mobs_in_area", center_pos, radius, 36.0))

	# 2. Revive dead roaming Udam patrols in this region (at safe distance >= 46m from player!)
	if main != null:
		var roam_list: Variant = main.get("roaming_enemies")
		if roam_list is Array:
			for r in roam_list:
				if not is_instance_valid(r) or not bool(r.get_meta("is_dead", false)):
					continue
				var rhome: Vector3 = r.get("home_pos")
				var rpos: Vector3 = (r as Node3D).global_position
				if Vector2(rhome.x - center_pos.x, rhome.z - center_pos.z).length() <= radius or Vector2(rpos.x - center_pos.x, rpos.z - center_pos.z).length() <= radius:
					if r.has_method("revive_at_safe_spot"):
						r.call("revive_at_safe_spot", center_pos, 46.0)
					elif r.has_method("revive_at_home"):
						r.call("revive_at_home")
					total_revived += 1

	# 3. Reinforce UNCAPTURED outposts in this region (CAPTURED outposts remain friendly!)
	for op in outposts:
		if not is_instance_valid(op):
			continue
		var cpos: Vector3 = op.get("center_pos")
		if Vector2(cpos.x - center_pos.x, cpos.z - center_pos.z).length() <= radius + 45.0:
			if op.has_method("respawn_at_dawn_if_uncaptured"):
				total_revived += int(op.call("respawn_at_dawn_if_uncaptured", center_pos))

	if show_banner and total_revived > 0 and main != null and main.has_method("show_toast"):
		main.call("show_toast", "BÌNH MINH — THÚ RỪNG & ĐỊCH ĐÃ HỒI SINH!", Color(1.0, 0.88, 0.48))
	return total_revived


func handle_rest_key(keycode: int) -> bool:
	if session_state != SessionState.CAMPFIRE_REST:
		return false
	# Prevent the exact same KEY_E press that opened Rest from ever closing it!
	if Engine.get_process_frames() == rest_opened_frame:
		return true
	match keycode:
		KEY_1:
			perform_rest_action("heal")
			return true
		KEY_2:
			perform_rest_action("dawn")
			return true
		KEY_3:
			perform_rest_action("night")
			return true
		KEY_ESCAPE:
			close_campfire_rest(true)
			return true
	return true


func on_player_died(attacker_name: String = "Kẻ địch") -> void:
	if session_state == SessionState.CAMPFIRE_REST:
		close_campfire_rest(false)
	last_killer_name = attacker_name
	death_respawn_timer = 4.5
	set_session_state(SessionState.PLAYER_DEAD)

	var nearest := find_nearest_checkpoint(player.global_position if player != null else active_checkpoint_pos)
	if death_detail_label != null:
		death_detail_label.text = "Bị hạ bởi: %s | Checkpoint gần nhất: %s" % [last_killer_name, String(nearest["name"])]
	if death_overlay != null:
		death_overlay.visible = true


func respawn_player(from_death: bool = false) -> void:
	if player == null:
		return
	if session_state == SessionState.CAMPFIRE_REST:
		close_campfire_rest(false)

	var nearest := find_nearest_checkpoint(player.global_position)
	var cp_pos: Vector3 = nearest["pos"]
	var cp_name: String = String(nearest["name"])
	active_checkpoint_pos = cp_pos
	active_checkpoint_name = cp_name
	player.set("spawn_point", cp_pos)
	player.call("_respawn")

	# Anti-Softlock Guarantee: never respawn with 0 weapons & 0 stones!
	var knife_c: int = int(player.call("get_item_count", "knife"))
	var spear_c: int = int(player.call("get_item_count", "spear"))
	var stone_c: int = int(player.call("get_item_count", "stone"))
	var supplied: bool = false
	if knife_c <= 0 and spear_c <= 0:
		player.call("add_item", "knife", 1)
		supplied = true
	if stone_c <= 0:
		player.call("add_item", "stone", 1)
		supplied = true
	if player.has_method("ensure_armed_after_respawn"):
		player.call("ensure_armed_after_respawn")

	# Reset all uncaptured outposts, roaming patrols & wildlife hostility so respawn is clean!
	for op in outposts:
		if is_instance_valid(op) and op.has_method("reset_if_uncaptured"):
			op.call("reset_if_uncaptured")
	for e in enemies:
		if is_instance_valid(e) and not bool(e.get_meta("is_dead", false)) and e.get("outpost") == null:
			if e.has_method("reset_to_home"):
				e.call("reset_to_home")
	if main != null:
		var wd: Node = main.get("wildlife_director")
		if wd != null and wd.has_method("reset_player_hostility"):
			wd.call("reset_player_hostility")

	combat_linger_timer = 0.0
	death_respawn_timer = 0.0
	if death_overlay != null:
		death_overlay.visible = false
	set_session_state(SessionState.EXPLORE)

	if main != null and main.has_method("show_toast"):
		var extra: String = " (+Dao đá & Đá cuội dự phòng)" if supplied else ""
		var prefix: String = "Đã hồi sinh tại " if from_death else "Đã trở về "
		main.call("show_toast", "%s%s%s" % [prefix, cp_name, extra], Color(0.84, 0.96, 0.72))


# ==============================================================================
# OUTPOST QUERIES & LIVE TICK
# ==============================================================================

func get_active_outpost_for_player() -> Node:
	if player == null:
		return null
	if main != null:
		var areas: Array = main.get("active_zone_areas")
		for area in areas:
			if not is_instance_valid(area):
				continue
			var zroot := _find_zone_root(area)
			var zid: String = String(zroot.get_meta("zone_id", "")) if zroot != null else ""
			for op in outposts:
				if is_instance_valid(op) and String(op.get("zone_id")) == zid and zid != "":
					return op
	var ppos: Vector3 = player.global_position
	for op in outposts:
		if is_instance_valid(op) and op.has_method("is_player_inside"):
			if bool(op.call("is_player_inside", ppos)):
				return op
	return null


func _find_zone_root(n: Node) -> Node:
	var cur: Node = n
	while cur != null:
		if cur.has_meta("zone_id"):
			return cur
		cur = cur.get_parent()
	return null


func _find_nearest_uncaptured_outpost() -> Node:
	if player == null:
		return null
	var ppos: Vector3 = player.global_position
	var best: Node = null
	var best_d2: float = INF
	for op in outposts:
		if not is_instance_valid(op):
			continue
		if op.has_method("is_captured") and bool(op.call("is_captured")):
			continue
		var cpos: Vector3 = op.get("center_pos")
		var d2: float = Vector2(ppos.x - cpos.x, ppos.z - cpos.z).length_squared()
		if d2 < best_d2:
			best_d2 = d2
			best = op
	return best


func is_ai_paused() -> bool:
	return ai_manual_pause_timer > 0.0


func pause_enemy_ai(seconds: float) -> void:
	ai_manual_pause_timer = maxf(ai_manual_pause_timer, seconds)


func _process(delta: float) -> void:
	if ai_manual_pause_timer > 0.0:
		ai_manual_pause_timer = maxf(0.0, ai_manual_pause_timer - delta)
	if combat_linger_timer > 0.0:
		combat_linger_timer = maxf(0.0, combat_linger_timer - delta)

	_prune_melee_tokens()
	_update_threat_state()

	# Auto-exit campfire rest if combat suddenly starts!
	if session_state == SessionState.CAMPFIRE_REST and threat_state == ThreatState.COMBAT:
		close_campfire_rest(true)
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "Có nguy hiểm gần lửa trại — Rời nghỉ ngơi!", Color(1.0, 0.42, 0.28))

	# Auto-respawn countdown when PLAYER_DEAD
	if session_state == SessionState.PLAYER_DEAD:
		death_respawn_timer -= delta
		if death_prompt_label != null:
			death_prompt_label.text = "Nhấn [R] để hồi sinh ngay (tự hồi sinh sau %.1fs)" % maxf(0.0, death_respawn_timer)
		if death_respawn_timer <= 0.0:
			respawn_player(true)

	# Natural sunrise crossing 06:00 triggers regional Dawn Respawn!
	if main != null and player != null and session_state == SessionState.EXPLORE:
		var cur_tod: float = float(main.get("time_of_day"))
		if prev_time_of_day < 6.0 and cur_tod >= 6.0 and cur_tod < 7.2:
			on_dawn_respawn(player.global_position, 215.0, true)
		prev_time_of_day = cur_tod

	_update_objective_hud()


func _update_threat_state() -> void:
	var has_combat: bool = (combat_linger_timer > 0.0)
	var has_suspicious: bool = false
	for e in enemies:
		if not is_instance_valid(e) or bool(e.get_meta("is_dead", false)):
			continue
		if e.has_method("get_threat_level"):
			var lvl: int = int(e.call("get_threat_level"))
			if lvl >= 2:
				# Only count enemy combat as player threat if targeting player!
				if e.get("target_node") == player:
					has_combat = true
					break
			elif lvl == 1:
				has_suspicious = true

	var next_threat: int = ThreatState.CALM
	if has_combat:
		next_threat = ThreatState.COMBAT
	elif has_suspicious:
		next_threat = ThreatState.SUSPICIOUS

	if next_threat != threat_state:
		var prev := threat_state
		threat_state = next_threat
		threat_state_changed.emit(prev, next_threat)


func _update_objective_hud() -> void:
	if objective_panel == null or objective_title == null or threat_label == null:
		return

	var cur_op := get_active_outpost_for_player()
	var show_panel: bool = (cur_op != null) or (threat_state != ThreatState.CALM)
	objective_panel.visible = show_panel
	if not show_panel:
		return

	if cur_op != null and cur_op.has_method("get_hud_status"):
		var st: Dictionary = cur_op.call("get_hud_status")
		objective_title.visible = true
		objective_title.text = String(st.get("title", ""))
		objective_title.add_theme_color_override("font_color", st.get("color", Color(1.0, 0.84, 0.48)))
	else:
		objective_title.visible = false

	match threat_state:
		ThreatState.COMBAT:
			threat_label.visible = true
			threat_label.text = "GIAO CHIẾN"
			threat_label.add_theme_color_override("font_color", Color(1.0, 0.32, 0.24))
		ThreatState.SUSPICIOUS:
			threat_label.visible = true
			threat_label.text = "NGHI NGỜ"
			threat_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.30))
		_:
			threat_label.visible = false
