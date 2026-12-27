extends Node

# ==============================================================================
# PRIMAL PS1 — TIER 1A: GAME FLOW, THREAT TRACKER, NOISE BUS & CHECKPOINTS
# Orthogonal State Machines:
#   - SessionState : EXPLORE / CAMPFIRE_REST / PLAYER_DEAD
#   - ThreatState  : CALM / SUSPICIOUS / COMBAT
# Handles:
#   - Objective HUD (auto-updating on ZoneAtmosphereArea entry & Udam kills)
#   - Campfire Rest UI (Full Heal, Dawn / Nightfall, blocked in COMBAT)
#   - Death Overlay & Respawn at nearest captured checkpoint + Outpost reset
#     + Anti-Softlock starter weapon guarantee
# ==============================================================================

signal noise_emitted(pos: Vector3, radius: float, source: Node3D, kind: String)
signal threat_state_changed(old_state: int, new_state: int)
signal session_state_changed(old_state: int, new_state: int)
signal outpost_captured(outpost: Node)
signal tribe_became_hostile()

enum SessionState { EXPLORE, CAMPFIRE_REST, PLAYER_DEAD }
enum ThreatState { CALM, SUSPICIOUS, COMBAT }

const MAX_MELEE_ATTACKERS := 2
const VILLAGE_SAFE_CENTER := Vector3(110.0, 27.0, 70.0)
const VILLAGE_SAFE_RADIUS := 28.0
const SPAWN_SAFE_CENTER := Vector3(-278.8, 55.6, 59.3)
const SPAWN_SAFE_RADIUS := 26.0
const CHECKPOINT_SAFE_RADIUS := 16.0

var main: Node3D = null
var player: CharacterBody3D = null

var session_state: int = SessionState.EXPLORE
var threat_state: int = ThreatState.CALM

var active_checkpoint_pos: Vector3 = Vector3(-278.8, 55.7, 59.3)
var active_checkpoint_name: String = "Mountain Cave"
var checkpoints: Array[Dictionary] = []

var campfires: Array[Dictionary] = []
var outposts: Array[Node] = []
var enemies: Array[Node] = []
var melee_tokens: Array[Node] = []
var cave_guards: Array[Node] = []
var cave_guards_total: int = 0
var cave_guards_killed: int = 0
var tribe_hostile: bool = false
var hunt_hint_timer: float = 0.0

# Phase 1+2 Progression: Tribal Totems, Kravn Ice Wards & Run Stats
const KRAVN_TOTAL_WARDS := 4
const WARLORD_STRONGHOLDS := {
	"foothill_sw": {
		"archetype": "beastmaster",
		"title": "ZUG — WILD HOUND KEEPER",
		"short_name": "ZUG",
		"region": "WEST FOREST",
		"weapon_kind": 0,
		"enemy_class": "warrior",
		"visual_scale": 1.18,
		"max_hp": 700.0,
		"buff_id": "warlord_zug",
		"buff_desc": "+25 HP PER MEAT EATEN",
		"kill_toast": "ZUG DEFEATED — NO MORE 5AM HOUND WALKS! · +2 TOTEM PTS · +25 MEAT HEAL",
	},
	"foothill_se_canyon": {
		"archetype": "pyromancer",
		"title": "GRUG — 5AM HUT ARSONIST",
		"short_name": "GRUG",
		"region": "EAST REDROCK",
		"weapon_kind": 0,
		"enemy_class": "warrior",
		"visual_scale": 1.20,
		"max_hp": 800.0,
		"buff_id": "warlord_grug",
		"buff_desc": "FIRE SPEAR DURATION 2X (90S)",
		"kill_toast": "GRUG EXTINGUISHED — SLEEP IN PEACE! · +2 TOTEM PTS · FIRE SPEAR 2X",
	},
	"central_island": {
		"archetype": "horn_chieftain",
		"title": "BORK — TRIBAL TIMEKEEPER",
		"short_name": "BORK",
		"region": "KARGOR LAKE",
		"weapon_kind": 2,
		"enemy_class": "tanker",
		"visual_scale": 1.26,
		"max_hp": 900.0,
		"buff_id": "warlord_bork",
		"buff_desc": "+20 PERMANENT MAX HP",
		"kill_toast": "BORK CLOCKED OUT FOREVER! · +2 TOTEM PTS · +20 MAX HP",
	},
	"foothill_north_chief": {
		"archetype": "shield_breaker",
		"title": "KRAG — ICE CRUSHER CAPTAIN",
		"short_name": "KRAG",
		"region": "NORTH GLACIER",
		"weapon_kind": 2,
		"enemy_class": "tanker",
		"visual_scale": 1.34,
		"max_hp": 1100.0,
		"buff_id": "warlord_krag",
		"buff_desc": "+25% MELEE & ARMOR-BREAK DMG",
		"kill_toast": "KRAG SHATTERED — ICE WARD CRACKED! · +2 TOTEM PTS · +25% MELEE DMG",
	},
}
const TOTEM_PERKS := {
	"shadow_1": {"branch": "SHADOW SLACKER", "name": "SILENT FEET",     "tier": 1, "cost": 1, "req": "",         "desc": "• -55% footstep noise\n• +30% crouch speed\n• +25% night damage"},
	"shadow_2": {"branch": "SHADOW SLACKER", "name": "CHAIN TAKEDOWN",  "tier": 2, "cost": 2, "req": "shadow_1", "desc": "• Takedown auto-throws\n  a lethal knife at a 2nd\n  enemy within 10m"},
	"hunter_1": {"branch": "APEX HUNTER",    "name": "MASTER SKINNER",  "tier": 1, "cost": 1, "req": "",         "desc": "• 2x rare hides, horns,\n  fangs & tusks\n• 40% faster skinning"},
	"hunter_2": {"branch": "APEX HUNTER",    "name": "BEAST CALLER",    "tier": 2, "cost": 2, "req": "hunter_1", "desc": "• 2x Meat Bait & Pebble\n  attract range\n• +25% dmg vs Beasts & Boss"},
	"brute_1":  {"branch": "KROK BREAKER",   "name": "THICK HIDE",      "tier": 1, "cost": 1, "req": "",         "desc": "• +40 Max HP (140 HP)\n• +50 HP per meat eaten\n• Instant +40 HP heal"},
	"brute_2":  {"branch": "KROK BREAKER",   "name": "BONE CRUSHER",    "tier": 2, "cost": 2, "req": "brute_1",  "desc": "• 2x Club/Spear stagger\n• Club AoE knockback\n• Spears pierce warriors"},
}
var totem_points: int = 0
var unlocked_perks: Dictionary = {}
var defeated_warlords: Dictionary = {}
var unlocked_warlord_buffs: Dictionary = {}
var ghost_clears_count: int = 0
var power_naps_count: int = 0
var elder_kills_count: int = 0

# Phase 3 Replayability Engine: Modes, Run Telemetry, Best Records & Outpost Reset
const RECORDS_PATH := "user://primal_records.json"
const SAVE_FILE_PATH := "user://primal_save.json"
var game_mode: String = "survivor" # "survivor", "hardcore", "ironman"
var run_elapsed_seconds: float = 0.0
var headshot_kills: int = 0
var takedown_kills: int = 0
var deaths_count: int = 0
var boss_defeated: bool = false
var boss_wards_at_kill: int = 0
var outpost_reset_count: int = 0
var run_summary_panel: Control = null
var run_summary_grade_lbl: Label = null
var run_summary_title_lbl: Label = null
var run_summary_body_lbl: Label = null
var run_summary_record_lbl: Label = null
var run_summary_open: bool = false

var combat_linger_timer: float = 0.0
var ai_manual_pause_timer: float = 0.0
var squad_search_toast_cd: float = 0.0
var death_respawn_timer: float = 0.0
var last_killer_name: String = "Enemy"
var active_rest_campfire: Dictionary = {}
var was_mouse_locked_before_rest: bool = false
var rest_opened_frame: int = -1
var prev_time_of_day: float = 8.5

# Compact Borderless Top-Right Objective & Threat HUD
var objective_panel: Control = null
var objective_title: Label = null
var objective_sub: Label = null
var threat_label: Label = null
var buff_label: Label = null

# Borderless Campfire Rest Overlay & Tribal Totem Sub-Panel
var rest_panel: Control = null
var rest_dim: ColorRect = null
var rest_subtitle: Label = null
var rest_main_vb: VBoxContainer = null
var totem_vb: VBoxContainer = null
var totem_pts_label: Label = null
var totem_wards_label: Label = null
var totem_btn_map: Dictionary = {}
var in_totem_view: bool = false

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
	active_checkpoint_name = "Mountain Cave"
	checkpoints.append({
		"id": "mountain_cave",
		"name": "Mountain Cave",
		"pos": active_checkpoint_pos,
	})
	var pend_mode: String = String(AudioManager.get_meta("pending_game_mode", ""))
	if pend_mode in ["survivor", "hardcore", "ironman"]:
		game_mode = pend_mode
		AudioManager.set_meta("pending_game_mode", "")
	if hud_canvas != null:
		_build_objective_hud(hud_canvas)
		_build_rest_panel(hud_canvas)
		_build_death_overlay(hud_canvas)
		_build_run_summary_panel(hud_canvas)


func register_cave_guards(guards: Array) -> void:
	cave_guards.clear()
	cave_guards_killed = 0
	tribe_hostile = false
	for g in guards:
		if is_instance_valid(g):
			cave_guards.append(g)
			if g.has_signal("enemy_died") and not g.enemy_died.is_connected(_on_cave_guard_died):
				g.enemy_died.connect(_on_cave_guard_died)
	cave_guards_total = cave_guards.size()
	_update_objective_hud()


func mark_tribe_hostile(announce: bool = true) -> void:
	if tribe_hostile:
		return
	tribe_hostile = true
	hunt_hint_timer = 28.0 if announce else 0.0
	if announce:
		AudioManager.play_sfx_2d("ui/ui_tribe_hostile", 0.5, 0.03, 1.0)
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "ENEMY OF THE KROK TRIBE — ALL OUTPOSTS ARE NOW HOSTILE!", Color(1.0, 0.36, 0.24))
	tribe_became_hostile.emit()
	_update_objective_hud()


func _on_cave_guard_died(_enemy: Node) -> void:
	var dead_n: int = 0
	for g in cave_guards:
		if not is_instance_valid(g) or bool(g.get_meta("is_dead", false)):
			dead_n += 1
	cave_guards_killed = dead_n
	if cave_guards_killed < cave_guards_total:
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "%d/%d CAVE GUARDS DOWN — TAKEDOWN REMAINING GUARD" % [cave_guards_killed, cave_guards_total], Color(1.0, 0.86, 0.44))
	elif not tribe_hostile and cave_guards_total > 0:
		mark_tribe_hostile(true)
	_update_objective_hud()


func _build_objective_hud(canvas: CanvasLayer) -> void:
	# Pure borderless floating Special Elite text in top-right (zero boxes, anchored cleanly with right margin!)
	objective_panel = VBoxContainer.new()
	objective_panel.name = "ObjectivePanel"
	objective_panel.anchor_left = 1.0
	objective_panel.anchor_right = 1.0
	objective_panel.anchor_top = 0.0
	objective_panel.anchor_bottom = 0.0
	objective_panel.offset_left = -540.0
	objective_panel.offset_right = -24.0
	objective_panel.offset_top = 18.0
	objective_panel.offset_bottom = 120.0
	objective_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	(objective_panel as VBoxContainer).add_theme_constant_override("separation", 3)
	objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_panel.visible = false
	canvas.add_child(objective_panel)

	objective_title = Label.new()
	objective_title.text = ""
	objective_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	objective_title.add_theme_font_size_override("font_size", 19)
	objective_title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
	objective_title.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
	objective_title.add_theme_constant_override("outline_size", 4)
	objective_title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.90))
	objective_title.add_theme_constant_override("shadow_offset_x", 2)
	objective_title.add_theme_constant_override("shadow_offset_y", 2)
	objective_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_panel.add_child(objective_title)

	objective_sub = Label.new()
	objective_sub.text = ""
	objective_sub.visible = false
	objective_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_panel.add_child(objective_sub)

	threat_label = Label.new()
	threat_label.text = ""
	threat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	threat_label.add_theme_font_size_override("font_size", 15)
	threat_label.add_theme_color_override("font_color", Color(1.0, 0.36, 0.26))
	threat_label.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
	threat_label.add_theme_constant_override("outline_size", 4)
	threat_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.90))
	threat_label.add_theme_constant_override("shadow_offset_x", 2)
	threat_label.add_theme_constant_override("shadow_offset_y", 2)
	threat_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	objective_panel.add_child(threat_label)

	buff_label = Label.new()
	buff_label.text = ""
	buff_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	buff_label.add_theme_font_size_override("font_size", 14)
	buff_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.44))
	buff_label.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
	buff_label.add_theme_constant_override("outline_size", 4)
	buff_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buff_label.visible = false
	objective_panel.add_child(buff_label)


func _build_rest_panel(canvas: CanvasLayer) -> void:
	# Borderless smoky full-screen dim + pure floating Special Elite menu (zero rectangular boxes!)
	rest_panel = Control.new()
	rest_panel.name = "CampfireRestPanel"
	rest_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	rest_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	rest_panel.visible = false
	canvas.add_child(rest_panel)

	rest_dim = ColorRect.new()
	rest_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	rest_dim.color = Color(0.04, 0.03, 0.02, 0.62)
	rest_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rest_panel.add_child(rest_dim)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_CENTER)
	vb.position = Vector2(-240, -160)
	vb.custom_minimum_size = Vector2(480, 0)
	vb.add_theme_constant_override("separation", 12)
	rest_panel.add_child(vb)
	rest_main_vb = vb

	var ttl := Label.new()
	ttl.text = "REST BY THE FIRE"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.add_theme_font_size_override("font_size", 28)
	ttl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.44))
	ttl.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.96))
	ttl.add_theme_constant_override("outline_size", 6)
	vb.add_child(ttl)

	rest_subtitle = Label.new()
	rest_subtitle.text = "Safe Campfire  |  HP: 100/100"
	rest_subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rest_subtitle.add_theme_font_size_override("font_size", 15)
	rest_subtitle.add_theme_color_override("font_color", Color(0.92, 0.88, 0.78))
	rest_subtitle.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.95))
	rest_subtitle.add_theme_constant_override("outline_size", 4)
	vb.add_child(rest_subtitle)

	var btn_heal := _make_rest_button("1  REST & RESTORE FULL HEALTH")
	btn_heal.pressed.connect(perform_rest_action.bind("heal"))
	vb.add_child(btn_heal)

	var btn_dawn := _make_rest_button("2  SLEEP UNTIL DAWN")
	btn_dawn.pressed.connect(perform_rest_action.bind("dawn"))
	vb.add_child(btn_dawn)

	var btn_night := _make_rest_button("3  WAIT UNTIL NIGHTFALL")
	btn_night.pressed.connect(perform_rest_action.bind("night"))
	vb.add_child(btn_night)

	var btn_totems := _make_rest_button("4  TRIBAL TOTEMS  (PERKS)")
	btn_totems.pressed.connect(open_totem_view)
	vb.add_child(btn_totems)

	var btn_exit := _make_rest_button("ESC  LEAVE CAMPFIRE")
	btn_exit.pressed.connect(close_campfire_rest)
	vb.add_child(btn_exit)

	# Tribal Totem Perks — Clear 3-Column Skill Tree Layout (Shadow / Hunter / Brute)
	totem_vb = VBoxContainer.new()
	totem_vb.set_anchors_preset(Control.PRESET_CENTER)
	totem_vb.position = Vector2(-460, -295)
	totem_vb.custom_minimum_size = Vector2(920, 0)
	totem_vb.add_theme_constant_override("separation", 14)
	totem_vb.visible = false
	rest_panel.add_child(totem_vb)

	var t_hdr := Label.new()
	t_hdr.text = "TRIBAL TOTEMS"
	t_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_hdr.add_theme_font_size_override("font_size", 32)
	t_hdr.add_theme_color_override("font_color", Color(1.0, 0.88, 0.44))
	t_hdr.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.98))
	t_hdr.add_theme_constant_override("outline_size", 6)
	totem_vb.add_child(t_hdr)

	var stats_hb := HBoxContainer.new()
	stats_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	stats_hb.add_theme_constant_override("separation", 34)
	totem_vb.add_child(stats_hb)

	totem_pts_label = Label.new()
	totem_pts_label.text = "TOTEM POINTS: 0"
	totem_pts_label.add_theme_font_size_override("font_size", 18)
	totem_pts_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.40))
	totem_pts_label.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.98))
	totem_pts_label.add_theme_constant_override("outline_size", 5)
	stats_hb.add_child(totem_pts_label)

	totem_wards_label = Label.new()
	totem_wards_label.text = "KRAVN ICE WARDS: 4/4"
	totem_wards_label.add_theme_font_size_override("font_size", 16)
	totem_wards_label.add_theme_color_override("font_color", Color(0.62, 0.92, 1.0))
	totem_wards_label.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.98))
	totem_wards_label.add_theme_constant_override("outline_size", 4)
	stats_hb.add_child(totem_wards_label)

	var cols_hb := HBoxContainer.new()
	cols_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	cols_hb.add_theme_constant_override("separation", 20)
	totem_vb.add_child(cols_hb)

	totem_btn_map.clear()
	var branch_defs := [
		{"title": "SHADOW SLACKER", "sub": "STEALTH & TAKEDOWN", "col": Color(0.64, 0.84, 1.0), "ids": ["shadow_1", "shadow_2"]},
		{"title": "APEX HUNTER",    "sub": "HUNTING & BEASTS",   "col": Color(1.0, 0.76, 0.34), "ids": ["hunter_1", "hunter_2"]},
		{"title": "KROK BREAKER",   "sub": "HP & HEAVY COMBAT",  "col": Color(1.0, 0.46, 0.38), "ids": ["brute_1", "brute_2"]},
	]
	for bdef in branch_defs:
		var col_vb := VBoxContainer.new()
		col_vb.custom_minimum_size = Vector2(288, 0)
		col_vb.add_theme_constant_override("separation", 8)
		cols_hb.add_child(col_vb)

		var bh := Label.new()
		bh.text = String(bdef["title"])
		bh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bh.add_theme_font_size_override("font_size", 20)
		bh.add_theme_color_override("font_color", bdef["col"])
		bh.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.98))
		bh.add_theme_constant_override("outline_size", 5)
		col_vb.add_child(bh)

		var bs := Label.new()
		bs.text = String(bdef["sub"])
		bs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bs.add_theme_font_size_override("font_size", 12)
		bs.add_theme_color_override("font_color", Color(0.76, 0.72, 0.64))
		bs.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
		bs.add_theme_constant_override("outline_size", 3)
		col_vb.add_child(bs)

		var pids: Array = bdef["ids"]
		for idx_p in range(pids.size()):
			var pid: String = String(pids[idx_p])
			var spec: Dictionary = TOTEM_PERKS[pid]
			if idx_p > 0:
				var arr := Label.new()
				arr.text = "▼"
				arr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				arr.add_theme_font_size_override("font_size", 16)
				arr.add_theme_color_override("font_color", Color(0.82, 0.74, 0.54, 0.9))
				col_vb.add_child(arr)

			var card := PanelContainer.new()
			card.custom_minimum_size = Vector2(288, 152)
			var card_sb := StyleBoxFlat.new()
			card_sb.bg_color = Color(0.075, 0.062, 0.050, 0.94)
			card_sb.border_color = Color(0.36, 0.31, 0.25, 0.85)
			card_sb.set_border_width_all(2)
			card_sb.set_corner_radius_all(6)
			card_sb.content_margin_left = 14
			card_sb.content_margin_right = 14
			card_sb.content_margin_top = 10
			card_sb.content_margin_bottom = 10
			card.add_theme_stylebox_override("panel", card_sb)
			card.mouse_filter = Control.MOUSE_FILTER_STOP
			card.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					_on_totem_perk_pressed(pid)
			)
			col_vb.add_child(card)

			var cvb := VBoxContainer.new()
			cvb.add_theme_constant_override("separation", 6)
			card.add_child(cvb)

			var pbtn := _make_rest_button("TIER %d · %s" % [int(spec["tier"]), String(spec["name"])])
			pbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			pbtn.add_theme_font_size_override("font_size", 16)
			pbtn.pressed.connect(_on_totem_perk_pressed.bind(pid))
			cvb.add_child(pbtn)

			var pdesc := Label.new()
			pdesc.text = String(spec["desc"])
			pdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pdesc.add_theme_font_size_override("font_size", 13)
			pdesc.add_theme_color_override("font_color", Color(0.92, 0.89, 0.82))
			pdesc.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
			pdesc.add_theme_constant_override("outline_size", 3)
			cvb.add_child(pdesc)

			var pstat := Label.new()
			pstat.text = "COST: %d PT" % int(spec["cost"])
			pstat.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			pstat.add_theme_font_size_override("font_size", 12)
			pstat.add_theme_color_override("font_color", Color(0.86, 0.80, 0.66))
			pstat.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
			pstat.add_theme_constant_override("outline_size", 3)
			cvb.add_child(pstat)

			totem_btn_map[pid] = {"btn": pbtn, "desc": pdesc, "stat": pstat, "card": card, "sb": card_sb}

	var btn_back := _make_rest_button("ESC   BACK TO CAMPFIRE")
	btn_back.pressed.connect(close_totem_view)
	totem_vb.add_child(btn_back)


func _make_rest_button(label_text: String) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.82, 0.36))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.92, 0.56))
	btn.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.96))
	btn.add_theme_constant_override("outline_size", 5)
	var empty_sb := StyleBoxEmpty.new()
	empty_sb.content_margin_top = 6
	empty_sb.content_margin_bottom = 6
	btn.add_theme_stylebox_override("normal", empty_sb)
	btn.add_theme_stylebox_override("hover", empty_sb)
	btn.add_theme_stylebox_override("pressed", empty_sb)
	btn.add_theme_stylebox_override("focus", empty_sb)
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
	ttl.text = "YOU DIED"
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ttl.add_theme_font_size_override("font_size", 38)
	ttl.add_theme_color_override("font_color", Color(1.0, 0.28, 0.22))
	ttl.add_theme_color_override("font_outline_color", Color(0.05, 0.01, 0.01, 0.95))
	ttl.add_theme_constant_override("outline_size", 8)
	vb.add_child(ttl)

	death_detail_label = Label.new()
	death_detail_label.text = "Killed by enemy"
	death_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_detail_label.add_theme_font_size_override("font_size", 17)
	death_detail_label.add_theme_color_override("font_color", Color(0.98, 0.90, 0.82))
	death_detail_label.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.02, 0.95))
	death_detail_label.add_theme_constant_override("outline_size", 5)
	vb.add_child(death_detail_label)

	death_prompt_label = Label.new()
	death_prompt_label.text = "Respawning at nearest campfire..."
	death_prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_prompt_label.add_theme_font_size_override("font_size", 15)
	death_prompt_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.46))
	death_prompt_label.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.02, 0.95))
	death_prompt_label.add_theme_constant_override("outline_size", 4)
	vb.add_child(death_prompt_label)


func _build_run_summary_panel(canvas: CanvasLayer) -> void:
	run_summary_panel = Control.new()
	run_summary_panel.name = "RunSummaryPanel"
	run_summary_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	run_summary_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	run_summary_panel.visible = false
	canvas.add_child(run_summary_panel)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.024, 0.018, 0.84)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	run_summary_panel.add_child(dim)

	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_CENTER)
	vb.position = Vector2(-340, -255)
	vb.custom_minimum_size = Vector2(680, 0)
	vb.add_theme_constant_override("separation", 10)
	run_summary_panel.add_child(vb)

	var hdr := Label.new()
	hdr.text = "PRIMAL SLACKER · RUN COMPLETE"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 22)
	hdr.add_theme_color_override("font_color", Color(0.94, 0.88, 0.72))
	hdr.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
	hdr.add_theme_constant_override("outline_size", 5)
	vb.add_child(hdr)

	run_summary_grade_lbl = Label.new()
	run_summary_grade_lbl.text = "RANK S"
	run_summary_grade_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	run_summary_grade_lbl.add_theme_font_size_override("font_size", 52)
	run_summary_grade_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30))
	run_summary_grade_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.98))
	run_summary_grade_lbl.add_theme_constant_override("outline_size", 8)
	vb.add_child(run_summary_grade_lbl)

	run_summary_title_lbl = Label.new()
	run_summary_title_lbl.text = "GRANDMASTER OF THE NAP"
	run_summary_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	run_summary_title_lbl.add_theme_font_size_override("font_size", 20)
	run_summary_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.34))
	run_summary_title_lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.96))
	run_summary_title_lbl.add_theme_constant_override("outline_size", 5)
	vb.add_child(run_summary_title_lbl)

	run_summary_body_lbl = Label.new()
	run_summary_body_lbl.text = ""
	run_summary_body_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	run_summary_body_lbl.add_theme_font_size_override("font_size", 16)
	run_summary_body_lbl.add_theme_color_override("font_color", Color(0.95, 0.92, 0.84))
	run_summary_body_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
	run_summary_body_lbl.add_theme_constant_override("outline_size", 4)
	vb.add_child(run_summary_body_lbl)

	run_summary_record_lbl = Label.new()
	run_summary_record_lbl.text = ""
	run_summary_record_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	run_summary_record_lbl.add_theme_font_size_override("font_size", 14)
	run_summary_record_lbl.add_theme_color_override("font_color", Color(0.58, 1.0, 0.62))
	run_summary_record_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
	run_summary_record_lbl.add_theme_constant_override("outline_size", 4)
	vb.add_child(run_summary_record_lbl)

	var btn_cont := _make_rest_button("CONTINUE EXPLORING VALLEY")
	btn_cont.pressed.connect(close_run_summary)
	vb.add_child(btn_cont)

	var btn_reset := _make_rest_button("RESET ALL 22 OUTPOSTS  (KEEP GEAR & PERKS)")
	btn_reset.pressed.connect(reset_all_outposts)
	vb.add_child(btn_reset)

	var btn_menu := _make_rest_button("RETURN TO TITLE MENU")
	btn_menu.pressed.connect(_on_summary_title_menu)
	vb.add_child(btn_menu)


func is_hardcore_rules() -> bool:
	return game_mode == "hardcore" or game_mode == "ironman"


func is_ironman() -> bool:
	return game_mode == "ironman"


func get_mode_label() -> String:
	if game_mode == "ironman":
		return "IRONMAN SLACKER"
	if game_mode == "hardcore":
		return "PRIMAL HARDCORE"
	return "SURVIVOR"


func record_kill_stat(is_hs: bool, is_td: bool) -> void:
	if is_hs:
		headshot_kills += 1
	if is_td:
		takedown_kills += 1


func on_boss_slain() -> void:
	boss_defeated = true
	boss_wards_at_kill = get_kravn_wards_remaining()


func is_run_summary_open() -> bool:
	return run_summary_open


func load_records() -> Dictionary:
	if not FileAccess.file_exists(RECORDS_PATH):
		return {}
	var f := FileAccess.open(RECORDS_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	return parsed if parsed is Dictionary else {}


func _grade_rank_val(g: String) -> int:
	match g:
		"S":
			return 4
		"A":
			return 3
		"B":
			return 2
		_:
			return 1


func compute_run_grade() -> Dictionary:
	var cap_total: int = 0
	for op in outposts:
		if is_instance_valid(op) and op.has_method("is_captured") and bool(op.call("is_captured")):
			cap_total += 1
	var score: int = 40
	score += cap_total * 3
	score += ghost_clears_count * 10
	score += boss_wards_at_kill * 14
	score += elder_kills_count * 6
	score += mini(headshot_kills, 30)
	score += mini(takedown_kills, 20) * 2
	score += mini(power_naps_count, 5) * 3
	if game_mode == "ironman":
		score += 45
	elif game_mode == "hardcore":
		score += 25
	score -= deaths_count * 12
	if run_elapsed_seconds <= 1200.0:
		score += 15
	elif run_elapsed_seconds <= 2400.0:
		score += 8

	var grade: String = "C"
	var gcol := Color(0.86, 0.82, 0.74)
	if score >= 115:
		grade = "S"
		gcol = Color(1.0, 0.86, 0.28)
	elif score >= 85:
		grade = "A"
		gcol = Color(0.58, 1.0, 0.62)
	elif score >= 55:
		grade = "B"
		gcol = Color(0.62, 0.88, 1.0)

	var title: String = "PRIMAL SURVIVOR"
	if game_mode == "ironman":
		title = "IRONMAN SLACKER LEGEND"
	elif boss_wards_at_kill >= 3:
		title = "UNWARDED WARLORD SLAYER"
	elif ghost_clears_count >= 5:
		title = "GHOST OF THE VALLEY"
	elif power_naps_count >= 3:
		title = "GRANDMASTER OF THE NAP"
	elif game_mode == "hardcore":
		title = "APEX HARDCORE HUNTER"

	return {"grade": grade, "color": gcol, "title": title, "score": score, "captured": cap_total}


func _save_run_record(res: Dictionary) -> bool:
	var rec: Dictionary = load_records()
	var grade: String = String(res["grade"])
	var title: String = String(res["title"])
	var is_new_best: bool = false
	var prev_grade: String = String(rec.get("best_grade", ""))
	if prev_grade == "" or _grade_rank_val(grade) > _grade_rank_val(prev_grade):
		rec["best_grade"] = grade
		rec["best_title"] = title
		is_new_best = true
	var prev_time: float = float(rec.get("best_time_sec", 999999.0))
	if run_elapsed_seconds > 1.0 and run_elapsed_seconds < prev_time:
		rec["best_time_sec"] = run_elapsed_seconds
		is_new_best = true
	rec["best_ghosts"] = maxi(int(rec.get("best_ghosts", 0)), ghost_clears_count)
	rec["total_clears"] = int(rec.get("total_clears", 0)) + 1
	if game_mode == "ironman":
		rec["ironman_clears"] = int(rec.get("ironman_clears", 0)) + 1
	rec["last_mode"] = get_mode_label()
	var f := FileAccess.open(RECORDS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(rec, "\t"))
		f.close()
	return is_new_best


func show_run_summary() -> void:
	if run_summary_panel == null:
		return
	var res: Dictionary = compute_run_grade()
	var new_rec: bool = _save_run_record(res)
	var mins: int = int(run_elapsed_seconds) / 60
	var secs: int = int(run_elapsed_seconds) % 60
	var tot_ops: int = outposts.size()
	run_summary_grade_lbl.text = "RANK %s" % String(res["grade"])
	run_summary_grade_lbl.add_theme_color_override("font_color", res["color"])
	run_summary_title_lbl.text = String(res["title"])
	run_summary_body_lbl.text = (
		"MODE: %s   ·   TIME: %02d:%02d\n" % [get_mode_label(), mins, secs]
		+ "OUTPOSTS LIBERATED: %d / %d   ·   GHOST CLEARS: %d\n" % [int(res["captured"]), tot_ops, ghost_clears_count]
		+ "HEADSHOTS: %d   ·   TAKEDOWNS: %d   ·   POWER NAPS: %d\n" % [headshot_kills, takedown_kills, power_naps_count]
		+ "DEATHS: %d   ·   KRAVN WARDS AT KILL: %d / %d   ·   SCORE: %d" % [deaths_count, boss_wards_at_kill, KRAVN_TOTAL_WARDS, int(res["score"])]
	)
	run_summary_record_lbl.text = "NEW PERSONAL RECORD SAVED!" if new_rec else "RECORD LOGGED · TRY HARDCORE OR IRONMAN NEXT!"
	run_summary_open = true
	run_summary_panel.visible = true
	if player != null:
		player.set("is_resting", true)
		player.set("is_aiming", false)
		player.set("mouse_locked", false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func close_run_summary() -> void:
	run_summary_open = false
	if run_summary_panel != null:
		run_summary_panel.visible = false
	if player != null:
		player.set("is_resting", false)
		if bool(player.get("is_first_person")):
			player.set("mouse_locked", true)
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_summary_title_menu() -> void:
	close_run_summary()
	if main != null:
		var gm: Variant = main.get("game_menu")
		if gm != null and gm.has_method("open_menu"):
			gm.call("open_menu", true)


func reset_all_outposts() -> void:
	close_run_summary()
	outpost_reset_count += 1
	defeated_warlords.clear()
	var hp_mult: float = 1.0 + 0.20 * float(outpost_reset_count)
	for op in outposts:
		if is_instance_valid(op) and op.has_method("force_reset_for_replay"):
			op.call("force_reset_for_replay", hp_mult)
	# Reset checkpoints back to Mountain Cave while keeping ALL gear, forged weapons, armor & perks!
	checkpoints.clear()
	var cave_p := Vector3(-278.8, 55.7, 59.3)
	checkpoints.append({"id": "mountain_cave", "name": "Mountain Cave", "pos": cave_p})
	active_checkpoint_pos = cave_p
	active_checkpoint_name = "Mountain Cave"
	if player != null:
		player.set("spawn_point", cave_p)
		player.global_position = cave_p
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.set("player_hp", float(player.get("player_max_hp")))
	if main != null:
		var ed: Variant = main.get("ending_director")
		if ed != null:
			ed.set("boss_defeat_played", false)
		var wd: Variant = main.get("wildlife_director")
		if wd != null and wd.has_method("reset_player_hostility"):
			wd.call("reset_player_hostility")
		if main.has_method("show_toast"):
			main.call("show_toast", "ALL 22 OUTPOSTS RESET — VETERAN WAVE %d (+%d%% ENEMY HP)!" % [outpost_reset_count, int(roundf((hp_mult - 1.0) * 100.0))], Color(1.0, 0.78, 0.30))
	combat_linger_timer = 0.0
	_update_objective_hud()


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
			entry["display_name"] = "Kargor Village Bonfire"
		else:
			entry["display_name"] = "Campfire"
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


func has_perk(perk_id: String) -> bool:
	return bool(unlocked_perks.get(perk_id, false))


func add_totem_points(pts: int, reason: String = "") -> void:
	if pts <= 0:
		return
	totem_points += pts
	if reason != "" and main != null and main.has_method("show_toast"):
		main.call("show_toast", "%s · +%d TOTEM PT (%d)" % [reason, pts, totem_points], Color(1.0, 0.88, 0.42))
	_refresh_totem_ui()


func can_unlock_perk(perk_id: String) -> bool:
	if not TOTEM_PERKS.has(perk_id) or has_perk(perk_id):
		return false
	var spec: Dictionary = TOTEM_PERKS[perk_id]
	var req: String = String(spec.get("req", ""))
	if req != "" and not has_perk(req):
		return false
	return totem_points >= int(spec["cost"])


func unlock_perk(perk_id: String) -> bool:
	if not can_unlock_perk(perk_id):
		return false
	var spec: Dictionary = TOTEM_PERKS[perk_id]
	totem_points = maxi(0, totem_points - int(spec["cost"]))
	unlocked_perks[perk_id] = true
	if perk_id == "brute_1":
		sync_player_max_hp(true, 40.0)
	AudioManager.play_sfx_2d("ui/ui_craft", 0.0, 0.05, 0.12)
	if main != null and main.has_method("show_toast"):
		main.call("show_toast", "TOTEM UNLOCKED · %s" % String(spec["name"]), Color(0.68, 0.98, 0.62))
	_refresh_totem_ui()
	return true


func open_totem_view() -> void:
	in_totem_view = true
	if rest_dim != null:
		rest_dim.color = Color(0.03, 0.024, 0.018, 0.84)
	if rest_main_vb != null:
		rest_main_vb.visible = false
	if totem_vb != null:
		totem_vb.visible = true
	_refresh_totem_ui()


func close_totem_view() -> void:
	in_totem_view = false
	if rest_dim != null:
		rest_dim.color = Color(0.04, 0.03, 0.02, 0.62)
	if totem_vb != null:
		totem_vb.visible = false
	if rest_main_vb != null:
		rest_main_vb.visible = true


func _on_totem_perk_pressed(perk_id: String) -> void:
	if has_perk(perk_id):
		return
	if not unlock_perk(perk_id):
		if main != null and main.has_method("show_toast"):
			var spec: Dictionary = TOTEM_PERKS[perk_id]
			var req: String = String(spec.get("req", ""))
			if req != "" and not has_perk(req):
				main.call("show_toast", "UNLOCK TIER 1 TOTEM FIRST", Color(1.0, 0.56, 0.34))
			else:
				main.call("show_toast", "NEED %d TOTEM POINTS" % int(spec["cost"]), Color(1.0, 0.52, 0.34))


func _refresh_totem_ui() -> void:
	if totem_pts_label != null:
		totem_pts_label.text = "TOTEM POINTS: %d   ·   GHOST CLEARS: %d" % [totem_points, ghost_clears_count]
	if totem_wards_label != null:
		var wards_left: int = get_kravn_wards_remaining()
		totem_wards_label.text = ("KRAVN ICE WARDS: %d/%d · SLAY 4 WARLORD CAPTAINS" % [wards_left, KRAVN_TOTAL_WARDS]) if wards_left > 0 else "KRAVN ICE WARDS: ALL 4 BROKEN"
		totem_wards_label.add_theme_color_override("font_color", Color(0.62, 0.92, 1.0) if wards_left > 0 else Color(0.56, 1.0, 0.64))
	for pid in totem_btn_map.keys():
		var row: Dictionary = totem_btn_map[pid]
		var btn := row["btn"] as Button
		var stat := row["stat"] as Label
		var sb := row["sb"] as StyleBoxFlat
		var spec: Dictionary = TOTEM_PERKS[pid]
		var cost: int = int(spec["cost"])
		var req: String = String(spec.get("req", ""))
		btn.text = "T%d · %s" % [int(spec["tier"]), String(spec["name"])]
		if has_perk(pid):
			btn.add_theme_color_override("font_color", Color(0.56, 1.0, 0.56))
			stat.text = "★ ACTIVE"
			stat.add_theme_color_override("font_color", Color(0.56, 1.0, 0.56))
			sb.bg_color = Color(0.06, 0.14, 0.08, 0.95)
			sb.border_color = Color(0.45, 0.95, 0.48, 0.95)
		elif can_unlock_perk(pid):
			btn.add_theme_color_override("font_color", Color(1.0, 0.90, 0.40))
			stat.text = "CLICK TO UNLOCK  ·  %d PT" % cost
			stat.add_theme_color_override("font_color", Color(1.0, 0.88, 0.36))
			sb.bg_color = Color(0.14, 0.11, 0.05, 0.95)
			sb.border_color = Color(1.0, 0.82, 0.30, 0.95)
		else:
			btn.add_theme_color_override("font_color", Color(0.70, 0.66, 0.60))
			if req != "" and not has_perk(req):
				stat.text = "LOCKED  ·  UNLOCK TIER 1 FIRST"
			else:
				stat.text = "NEED %d PT" % cost
			stat.add_theme_color_override("font_color", Color(0.66, 0.58, 0.52))
			sb.bg_color = Color(0.07, 0.06, 0.05, 0.88)
			sb.border_color = Color(0.30, 0.26, 0.22, 0.72)


func is_warlord_stronghold(outpost_id: String) -> bool:
	return WARLORD_STRONGHOLDS.has(outpost_id)


func get_warlord_spec(outpost_id: String) -> Dictionary:
	return WARLORD_STRONGHOLDS.get(outpost_id, {})


func is_warlord_defeated(outpost_id: String) -> bool:
	return bool(defeated_warlords.get(outpost_id, false))


func has_warlord_buff(buff_id: String) -> bool:
	return bool(unlocked_warlord_buffs.get(buff_id, false))


func sync_player_max_hp(heal_delta: bool = false, bonus_heal: float = 0.0) -> void:
	if player == null:
		return
	var target_max: float = 100.0
	if has_perk("brute_1"):
		target_max += 40.0
	if has_warlord_buff("warlord_bork"):
		target_max += 20.0
	var old_max: float = float(player.get("player_max_hp"))
	player.set("player_max_hp", target_max)
	if heal_delta:
		var cur_hp: float = float(player.get("player_hp"))
		var add_hp: float = bonus_heal if bonus_heal > 0.0 else maxf(0.0, target_max - old_max)
		player.set("player_hp", minf(target_max, cur_hp + add_hp))


func get_warlords_defeated_count() -> int:
	var n: int = 0
	for wid in WARLORD_STRONGHOLDS.keys():
		if bool(defeated_warlords.get(wid, false)):
			n += 1
	return n


func get_captured_non_citadel_count() -> int:
	var n: int = 0
	for op in outposts:
		if not is_instance_valid(op):
			continue
		var oid_c: String = String(op.get("outpost_id"))
		if oid_c == "glacier_canyon" or oid_c == "ice_cave_citadel":
			continue
		if op.has_method("is_captured") and bool(op.call("is_captured")):
			n += 1
	return n


func get_kravn_wards_remaining() -> int:
	return maxi(0, KRAVN_TOTAL_WARDS - get_warlords_defeated_count())


func notify_warlord_defeated(outpost_id: String, silent: bool = false) -> void:
	if not WARLORD_STRONGHOLDS.has(outpost_id):
		return
	var already_this_wave: bool = bool(defeated_warlords.get(outpost_id, false))
	defeated_warlords[outpost_id] = true
	var spec: Dictionary = WARLORD_STRONGHOLDS[outpost_id]
	var bid: String = String(spec.get("buff_id", ""))
	var newly_unlocked_buff: bool = false
	if bid != "" and not bool(unlocked_warlord_buffs.get(bid, false)):
		unlocked_warlord_buffs[bid] = true
		newly_unlocked_buff = true
	if bid == "warlord_bork":
		sync_player_max_hp(not silent and newly_unlocked_buff, 20.0)
	if not silent and not already_this_wave:
		totem_points += 2
		AudioManager.play_music_stinger("music/mus_outpost_captured", -1.5)
		var rem: int = get_kravn_wards_remaining()
		var broken_n: int = KRAVN_TOTAL_WARDS - rem
		if main != null and main.has_method("show_toast"):
			if rem == 0:
				main.call("show_toast", "ALL 4 ICE WARDS BROKEN (%s FALLEN) — KRAVN IS VULNERABLE! · +2 TOTEM PTS" % String(spec.get("short_name", "WARLORD")), Color(0.54, 1.0, 0.72))
			else:
				main.call("show_toast", "%s · WARD %d/%d BROKEN" % [String(spec.get("kill_toast", "WARLORD DEFEATED!")), broken_n, KRAVN_TOTAL_WARDS], Color(0.62, 0.94, 1.0))
	_refresh_totem_ui()
	_update_objective_hud()


func notify_outpost_captured(outpost: Node, silent: bool = false) -> void:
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
	var oid_n: String = String(outpost.get("outpost_id"))
	if is_warlord_stronghold(oid_n):
		notify_warlord_defeated(oid_n, silent)
	if not silent:
		var ghost_clear: bool = not bool(outpost.get("was_alerted_before_clear"))
		var pts: int = 2 if ghost_clear else 1
		if ghost_clear:
			ghost_clears_count += 1
		totem_points += pts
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
		var cf_name: String = String(best_cf.get("display_name", "Campfire"))
		if threat_state == ThreatState.COMBAT:
			return {
				"kind": "campfire_combat_blocked",
				"campfire": best_cf,
				"label": "%s — IN COMBAT" % cf_name,
			}
		return {
			"kind": "campfire_rest",
			"campfire": best_cf,
			"label": "E  Rest at %s" % cf_name,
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
			main.call("show_toast", "CANNOT REST DURING COMBAT", Color(1.0, 0.42, 0.28))
		return true
	return false


func is_resting() -> bool:
	return session_state == SessionState.CAMPFIRE_REST


func open_campfire_rest(cf: Dictionary) -> bool:
	if session_state != SessionState.EXPLORE or player == null:
		return false
	if threat_state == ThreatState.COMBAT:
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "CANNOT REST DURING COMBAT", Color(1.0, 0.42, 0.28))
		return false

	active_rest_campfire = cf
	rest_opened_frame = Engine.get_process_frames()
	was_mouse_locked_before_rest = bool(player.get("mouse_locked"))
	player.set("is_resting", true)
	player.set("is_aiming", false)
	player.set("mouse_locked", false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if rest_subtitle != null:
		var cf_name: String = String(cf.get("display_name", "Campfire"))
		var cur_hp: float = float(player.get("player_hp"))
		var max_hp_v: float = float(player.get("player_max_hp"))
		rest_subtitle.text = "%s  |  HP: %.0f/%.0f  |  TOTEM PTS: %d" % [cf_name, cur_hp, max_hp_v, totem_points]

	in_totem_view = false
	if rest_main_vb != null:
		rest_main_vb.visible = true
	if totem_vb != null:
		totem_vb.visible = false
	if rest_panel != null:
		rest_panel.visible = true
	set_session_state(SessionState.CAMPFIRE_REST)
	return true


func close_campfire_rest(relock_mouse: bool = true) -> void:
	in_totem_view = false
	if totem_vb != null:
		totem_vb.visible = false
	if rest_main_vb != null:
		rest_main_vb.visible = true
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
		var msg: String = "DAWN — HEALTH RESTORED & VALLEY REPOPULATED" if revived > 0 else "DAWN — FULL HEALTH RESTORED"
		main.call("show_toast", msg, Color(1.0, 0.88, 0.48))
	elif action == "night" and main != null:
		main.set("time_of_day", 22.0)
		prev_time_of_day = 22.0
		main.call("show_toast", "NIGHTFALL — STEALTH & PREDATORS AWAKE", Color(0.68, 0.82, 1.0))
	else:
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "FULL HEALTH RESTORED", Color(0.64, 0.96, 0.58))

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
		main.call("show_toast", "DAWN — WILDLIFE & ENEMIES HAVE RETURNED", Color(1.0, 0.88, 0.48))
	return total_revived


func handle_rest_key(keycode: int) -> bool:
	if session_state != SessionState.CAMPFIRE_REST:
		return false
	# Prevent the exact same KEY_E press that opened Rest from ever closing it!
	if Engine.get_process_frames() == rest_opened_frame:
		return true
	if in_totem_view:
		if keycode == KEY_ESCAPE:
			close_totem_view()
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
		KEY_4:
			open_totem_view()
			return true
		KEY_ESCAPE:
			close_campfire_rest(true)
			return true
	return true


func on_player_died(attacker_name: String = "Enemy") -> void:
	if session_state == SessionState.CAMPFIRE_REST:
		close_campfire_rest(false)
	deaths_count += 1
	last_killer_name = attacker_name
	death_respawn_timer = 4.5
	set_session_state(SessionState.PLAYER_DEAD)

	if is_ironman():
		if FileAccess.file_exists(SAVE_FILE_PATH):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_FILE_PATH))
		if death_detail_label != null:
			death_detail_label.text = "IRONMAN RUN ENDED — Killed by: %s (Save Erased)" % last_killer_name
		if death_prompt_label != null:
			death_prompt_label.text = "Returning to Title Menu..."
	else:
		var nearest := find_nearest_checkpoint(player.global_position if player != null else active_checkpoint_pos)
		if death_detail_label != null:
			death_detail_label.text = "Killed by: %s  |  Nearest Campfire: %s" % [last_killer_name, String(nearest["name"])]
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
		var extra: String = " · +KNIFE & STONE" if supplied else ""
		var prefix: String = "RESPAWNED AT " if from_death else "RETURNED TO "
		main.call("show_toast", "%s%s%s" % [prefix, cp_name.to_upper(), extra], Color(0.84, 0.96, 0.72))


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


func notify_squad_search_alert(msg: String = "KROK ALERTED — SEARCHING THE AREA") -> void:
	if squad_search_toast_cd > 0.0:
		return
	squad_search_toast_cd = 6.0
	if main != null and main.has_method("show_toast"):
		main.call("show_toast", msg, Color(1.0, 0.78, 0.30))


func is_ai_paused() -> bool:
	return ai_manual_pause_timer > 0.0


func pause_enemy_ai(seconds: float) -> void:
	ai_manual_pause_timer = maxf(ai_manual_pause_timer, seconds)


func _process(delta: float) -> void:
	if ai_manual_pause_timer > 0.0:
		ai_manual_pause_timer = maxf(0.0, ai_manual_pause_timer - delta)
	if combat_linger_timer > 0.0:
		combat_linger_timer = maxf(0.0, combat_linger_timer - delta)
	if squad_search_toast_cd > 0.0:
		squad_search_toast_cd = maxf(0.0, squad_search_toast_cd - delta)
	if hunt_hint_timer > 0.0:
		hunt_hint_timer = maxf(0.0, hunt_hint_timer - delta)
	# If player sneaks past the 2 Cave Guards & leaves the Mountain Cave hillside (>58m) or enters any Outpost,
	# automatically mark as Enemy of the Tribe so Boss Kravn, Heavy Juggernauts & Outposts NEVER stall on ??!
	if not tribe_hostile and cave_guards_total > 0 and player != null and is_instance_valid(player):
		var d_spawn: float = Vector2(player.global_position.x - (-278.8), player.global_position.z - 59.3).length()
		if d_spawn > 58.0 or get_active_outpost_for_player() != null:
			mark_tribe_hostile(false)

	_prune_melee_tokens()
	_update_threat_state()

	# Auto-exit campfire rest if combat suddenly starts!
	if session_state == SessionState.CAMPFIRE_REST and threat_state == ThreatState.COMBAT:
		close_campfire_rest(true)
		if main != null and main.has_method("show_toast"):
			main.call("show_toast", "DANGER NEARBY — LEFT CAMPFIRE", Color(1.0, 0.42, 0.28))

	if session_state == SessionState.EXPLORE and not run_summary_open:
		run_elapsed_seconds += delta

	# Auto-respawn countdown when PLAYER_DEAD (or return to Title Menu on IRONMAN permadeath!)
	if session_state == SessionState.PLAYER_DEAD:
		death_respawn_timer -= delta
		if death_prompt_label != null:
			if is_ironman():
				death_prompt_label.text = "IRONMAN PERMADEATH · Returning to Title Menu · %.1fs" % maxf(0.0, death_respawn_timer)
			else:
				death_prompt_label.text = "Respawning at nearest campfire · %.1fs" % maxf(0.0, death_respawn_timer)
		if death_respawn_timer <= 0.0:
			if is_ironman():
				AudioManager.set_meta("pending_game_mode", "survivor")
				get_tree().paused = false
				get_tree().reload_current_scene()
			else:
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
	var has_prologue_obj: bool = (cave_guards_total > 0 and not tribe_hostile)
	var has_hunt_hint: bool = (hunt_hint_timer > 0.0)
	var wr_t: float = float(player.get("well_rested_timer")) if player != null else 0.0
	var fs_t: float = float(player.get("fire_spear_timer")) if player != null else 0.0
	var has_buff: bool = (wr_t > 0.5) or (fs_t > 0.5)
	var show_panel: bool = (cur_op != null) or (threat_state != ThreatState.CALM) or has_prologue_obj or has_hunt_hint or has_buff
	objective_panel.visible = show_panel
	if not show_panel:
		return
	if buff_label != null:
		if has_buff:
			var bparts: Array[String] = []
			if fs_t > 0.5:
				bparts.append("FIRE SPEAR · %ds" % int(ceil(fs_t)))
			if wr_t > 0.5:
				var wm: int = int(wr_t) / 60
				var ws: int = int(wr_t) % 60
				bparts.append("WELL-RESTED · %d:%02d" % [wm, ws])
			buff_label.text = "  |  ".join(bparts)
			buff_label.visible = true
		else:
			buff_label.visible = false

	if has_prologue_obj:
		objective_title.visible = true
		objective_title.text = "ESCAPE CAVE — TAKEDOWN GUARDS · %d/%d" % [cave_guards_killed, cave_guards_total]
		objective_title.add_theme_color_override("font_color", Color(1.0, 0.90, 0.48))
	elif cur_op != null and cur_op.has_method("get_hud_status"):
		var st: Dictionary = cur_op.call("get_hud_status")
		objective_title.visible = true
		objective_title.text = String(st.get("title", ""))
		objective_title.add_theme_color_override("font_color", st.get("color", Color(1.0, 0.84, 0.48)))
	elif has_hunt_hint:
		objective_title.visible = true
		objective_title.text = "ENEMY OF THE TRIBE — HUNT GOATS BELOW"
		objective_title.add_theme_color_override("font_color", Color(1.0, 0.54, 0.34))
	else:
		objective_title.visible = false

	match threat_state:
		ThreatState.COMBAT:
			threat_label.visible = true
			threat_label.text = "HUNTED BY KROK" if tribe_hostile else "IN COMBAT"
			threat_label.add_theme_color_override("font_color", Color(1.0, 0.32, 0.24))
		ThreatState.SUSPICIOUS:
			threat_label.visible = true
			threat_label.text = "SEARCHING"
			threat_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.30))
		_:
			threat_label.visible = false
