extends Control

# ==============================================================================
# PRIMAL PS1 — BORDERLESS FAR CRY PRIMAL BOSS HEALTH BAR (TOP-CENTER HUD)
# Pure floating Special Elite typography (ZERO rectangular boxes around text!):
#   - Boss Title ("ULL — ICE CAVE WARLORD")
#   - Live Stance / Phase Subtitle (HEAVY CLUB <-> INFINITE SPEARS / ENRAGED)
#   - Organic hand-tapered crimson warlord HP bar with delayed drain trail & 50% notch
# ==============================================================================

const BAR_W := 460.0
const BAR_H := 14.0
const SHOW_RANGE := 62.0
const LIEUTENANT_SHOW_RANGE := 46.0

var boss_node: Node3D = null          # Final Boss Kravn (always priority #1 when active)
var active_target: Node3D = null      # Dynamic active boss (Kravn OR nearest engaged Warlord Lieutenant!)
var is_active_lieutenant: bool = false
var scan_timer: float = 0.0
var player_node: CharacterBody3D = null
var ui_font: Font = null

var cur_hp: float = 1900.0
var max_hp: float = 1900.0
var display_hp: float = 1900.0
var lag_hp: float = 1900.0
var hurt_flash: float = 0.0
var fade_alpha: float = 0.0
var pulse_time: float = 0.0
var boss_title: String = "KRAVN — ICE CAVE WARLORD"
var stance_text: String = "PHASE I · ICE WARLORD  ·  HEAVY CLUB"
var alert_banner: String = ""
var boss_phase: int = 1
var is_enraged: bool = false
var is_rage_guard: bool = false
var is_vulnerable: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(560.0, 118.0)
	size = Vector2(560.0, 118.0)
	visible = false

	if ResourceLoader.exists("res://assets/ui/fonts/SpecialElite-Regular.ttf"):
		ui_font = load("res://assets/ui/fonts/SpecialElite-Regular.ttf") as Font
	if ui_font == null:
		ui_font = ThemeDB.fallback_font


func bind_boss(p_boss: Node3D, p_player: CharacterBody3D) -> void:
	boss_node = p_boss
	player_node = p_player
	if boss_node != null and is_instance_valid(boss_node):
		boss_title = String(boss_node.get_meta("boss_title", "KRAVN — ICE CAVE WARLORD"))
		max_hp = maxf(1.0, float(boss_node.get_meta("max_hp", 1200.0)))
		cur_hp = float(boss_node.get_meta("hp", max_hp))
		display_hp = cur_hp
		lag_hp = cur_hp


func is_boss_bar_active() -> bool:
	return visible and fade_alpha > 0.15


func _pick_dynamic_boss() -> Node3D:
	if player_node == null or not is_instance_valid(player_node) or bool(player_node.get("is_dead")):
		return null
	var ppos: Vector3 = player_node.global_position
	# 1. Priority #1: Final Boss Kravn whenever inside SHOW_RANGE or actively engaged!
	if boss_node != null and is_instance_valid(boss_node) and not bool(boss_node.get_meta("is_dead", false)):
		var dk: float = Vector2(boss_node.global_position.x - ppos.x, boss_node.global_position.z - ppos.z).length()
		var eng_k: bool = boss_node.has_method("get_threat_level") and int(boss_node.call("get_threat_level")) >= 2
		if dk <= SHOW_RANGE or eng_k:
			return boss_node
	# 2. Priority #2: Nearest alive Warlord Lieutenant within LIEUTENANT_SHOW_RANGE or actively engaged!
	var best_lt: Node3D = null
	var best_d: float = INF
	for node in get_tree().get_nodes_in_group("demo_bosses"):
		if not (node is Node3D) or not is_instance_valid(node) or node == boss_node:
			continue
		if bool(node.get_meta("is_dead", false)):
			continue
		var bn := node as Node3D
		var dl: float = Vector2(bn.global_position.x - ppos.x, bn.global_position.z - ppos.z).length()
		var eng_l: bool = bn.has_method("get_threat_level") and int(bn.call("get_threat_level")) >= 2
		if (dl <= LIEUTENANT_SHOW_RANGE or eng_l) and dl < best_d:
			best_d = dl
			best_lt = bn
	return best_lt


func _process(delta: float) -> void:
	pulse_time += delta
	scan_timer -= delta
	if scan_timer <= 0.0 or active_target == null or not is_instance_valid(active_target) or bool(active_target.get_meta("is_dead", false)):
		scan_timer = 0.14
		var picked := _pick_dynamic_boss()
		if picked != active_target:
			active_target = picked
			if active_target != null:
				boss_title = String(active_target.get_meta("boss_title", "KRAVN — ICE CAVE WARLORD"))
				max_hp = maxf(1.0, float(active_target.get_meta("max_hp", 420.0)))
				cur_hp = clampf(float(active_target.get_meta("hp", max_hp)), 0.0, max_hp)
				display_hp = cur_hp
				lag_hp = cur_hp
				if bool(active_target.get_meta("is_outpost_boss", false)):
					var gf_d: Variant = active_target.get("game_flow")
					var op_d: Variant = active_target.get("outpost")
					if gf_d != null and op_d != null and is_instance_valid(op_d) and gf_d.has_method("discover_warlord"):
						gf_d.call("discover_warlord", String(op_d.get("outpost_id")), false)

	var should_show: bool = false
	if active_target != null and is_instance_valid(active_target) and player_node != null and is_instance_valid(player_node):
		var b_dead: bool = bool(active_target.get_meta("is_dead", false))
		var p_dead: bool = bool(player_node.get("is_dead"))
		if not b_dead and not p_dead:
			should_show = true
			is_active_lieutenant = bool(active_target.get_meta("is_outpost_boss", false))
			boss_title = String(active_target.get_meta("boss_title", "KRAVN — ICE CAVE WARLORD"))
			max_hp = maxf(1.0, float(active_target.get_meta("max_hp", 1900.0)))
			var new_hp: float = clampf(float(active_target.get_meta("hp", max_hp)), 0.0, max_hp)
			if new_hp < cur_hp - 0.5:
				hurt_flash = 1.0
			cur_hp = new_hp
			is_vulnerable = float(active_target.get("boss_vulnerable_timer")) > 0.01
			alert_banner = String(active_target.get("boss_alert_banner")) if float(active_target.get("boss_alert_banner_timer")) > 0.01 else ""
			if is_active_lieutenant:
				boss_phase = 1
				is_enraged = false
				is_rage_guard = false
				var reg: String = String(active_target.get_meta("captain_region", "STRONGHOLD"))
				var arch: String = String(active_target.get_meta("captain_archetype", "")).replace("_", " ").to_upper()
				stance_text = "ICE WARD CAPTAIN  ·  %s  ·  %s" % [reg, arch]
			else:
				boss_phase = maxi(1, int(active_target.get("boss_phase")))
				is_enraged = bool(active_target.get("boss_enraged")) or boss_phase >= 2
				is_rage_guard = float(active_target.get("boss_rage_guard_timer")) > 0.01
				var bmode: int = int(active_target.get("boss_mode"))
				var w_lbl: String = "WAR SPEAR VOLLEY" if (bmode == 1 and boss_phase >= 2) else ("WAR SPEARS" if bmode == 1 else "HEAVY CLUB")
				var phase_prefix: String = "PHASE III · BERSERKER" if boss_phase >= 3 else ("PHASE II · BLOODIED WARLORD" if boss_phase >= 2 else "PHASE I · ICE WARLORD")
				var gf: Variant = active_target.get("game_flow")
				var wards_left: int = int(gf.call("get_kravn_wards_remaining")) if (gf != null and gf.has_method("get_kravn_wards_remaining")) else 0
				var ward_tag: String = ("  ·  %d ICE WARDS" % wards_left) if wards_left > 0 else ""
				stance_text = "%s  ·  %s%s" % [phase_prefix, w_lbl, ward_tag]
		else:
			cur_hp = 0.0

	var fade_spd: float = 6.0 if should_show else 8.0
	fade_alpha = lerpf(fade_alpha, 1.0 if should_show else 0.0, clampf(fade_spd * delta, 0.0, 1.0))
	if not should_show and fade_alpha < 0.03:
		fade_alpha = 0.0
	visible = (fade_alpha > 0.02)
	if not visible:
		return

	display_hp = lerpf(display_hp, cur_hp, clampf(12.0 * delta, 0.0, 1.0))
	if lag_hp > cur_hp:
		lag_hp = move_toward(lag_hp, cur_hp, max_hp * 0.18 * delta)
	else:
		lag_hp = cur_hp
	if hurt_flash > 0.0:
		hurt_flash = maxf(0.0, hurt_flash - 3.5 * delta)
	queue_redraw()


func _draw_outlined_centered(y: float, txt: String, fsize: int, col: Color) -> void:
	if ui_font == null:
		return
	var tsz: Vector2 = ui_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
	var x: float = (size.x - tsz.x) * 0.5
	var pos := Vector2(x, y)
	var out_col := Color(0.03, 0.02, 0.01, 0.96 * fade_alpha)
	for off in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2), Vector2(2, 2)]:
		draw_string(ui_font, pos + off, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, out_col)
	var fg := Color(col.r, col.g, col.b, col.a * fade_alpha)
	draw_string(ui_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, fg)


func _make_tapered(x0: float, y0: float, w: float, h: float, skew: float = 4.0) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(x0 + skew, y0),
		Vector2(x0 + w, y0),
		Vector2(x0 + w - skew, y0 + h),
		Vector2(x0, y0 + h),
	])


func _draw() -> void:
	if fade_alpha <= 0.02:
		return
	var a: float = fade_alpha
	var bx: float = (size.x - BAR_W) * 0.5
	var by: float = 44.0

	# 1. Floating Special Elite Boss Title & Live Phase / Weapon Mode (zero boxes!)
	var title_col := Color(1.0, 0.84, 0.36) if is_active_lieutenant else (Color(1.0, 0.24, 0.18) if boss_phase >= 3 else (Color(1.0, 0.44, 0.24) if boss_phase >= 2 else Color(0.98, 0.90, 0.74)))
	_draw_outlined_centered(22.0, boss_title, 21, title_col)
	var sub_col := Color(0.64, 0.92, 1.0) if is_active_lieutenant else (Color(0.56, 0.94, 1.0) if is_rage_guard else (Color(1.0, 0.54, 0.22) if is_enraged else Color(0.94, 0.78, 0.46)))
	_draw_outlined_centered(39.0, stance_text, 13, sub_col)

	# 2. Weathered tapered dark bar slot (+ frost-cyan rim when Phase III Rage Guard is active!)
	var rim_col := Color(0.28, 0.82, 1.0, 0.92 * a) if is_rage_guard else Color(0.02, 0.01, 0.01, 0.86 * a)
	draw_colored_polygon(_make_tapered(bx - 3.0, by - 3.0, BAR_W + 6.0, BAR_H + 6.0, 4.5), rim_col)
	draw_colored_polygon(_make_tapered(bx, by, BAR_W, BAR_H, 3.6), Color(0.14, 0.08, 0.07, 0.80 * a))

	var disp_frac: float = clampf(display_hp / max_hp, 0.0, 1.0)
	var lag_frac: float = clampf(lag_hp / max_hp, 0.0, 1.0)

	# 3. Delayed amber-white hit drain trail
	if lag_frac > disp_frac + 0.002:
		draw_colored_polygon(_make_tapered(bx, by, BAR_W * lag_frac, BAR_H, 3.6), Color(1.0, 0.84, 0.52, 0.82 * a))

	# 4. Crimson Warlord HP fill (amber-crimson for Ice Ward Lieutenants; fiery/frost for Kravn!)
	if disp_frac > 0.002:
		var fill_col := Color(0.90, 0.34, 0.12, 0.96 * a) if is_active_lieutenant else Color(0.84, 0.14, 0.10, 0.96 * a)
		if is_rage_guard:
			var pw_g: float = 0.5 + 0.5 * sin(pulse_time * 9.0)
			fill_col = fill_col.lerp(Color(0.32, 0.78, 0.98, 0.98 * a), 0.35 + pw_g * 0.25)
		elif boss_phase >= 3:
			var pw3: float = 0.5 + 0.5 * sin(pulse_time * 10.0)
			fill_col = fill_col.lerp(Color(1.0, 0.34, 0.08, 0.98 * a), pw3 * 0.65)
		elif boss_phase >= 2:
			var pw2: float = 0.5 + 0.5 * sin(pulse_time * 7.0)
			fill_col = fill_col.lerp(Color(1.0, 0.44, 0.14, 0.98 * a), pw2 * 0.42)
		if hurt_flash > 0.01:
			fill_col = fill_col.lerp(Color(1.0, 0.76, 0.56, 1.0 * a), hurt_flash * 0.55)
		draw_colored_polygon(_make_tapered(bx, by, BAR_W * disp_frac, BAR_H, 3.6), fill_col)
		# Crisp upper highlight glint
		draw_colored_polygon(_make_tapered(bx + 2.0, by + 1.0, maxf(0.0, BAR_W * disp_frac - 4.0), 3.0, 1.2), Color(1.0, 0.72, 0.62, 0.36 * a))

	# 5. Dual Phase Divider Notches at 35% (Phase III) and 70% (Phase II) for Final Boss Kravn
	if not is_active_lieutenant:
		for frac in [0.35, 0.70]:
			var nx: float = bx + BAR_W * float(frac)
			draw_line(Vector2(nx + 1.5, by - 2.0), Vector2(nx - 1.5, by + BAR_H + 2.0), Color(0.98, 0.86, 0.58, 0.86 * a), 2.0)

	# 6. Clean floating numeric HP counter right under the bar
	_draw_outlined_centered(by + BAR_H + 17.0, "%d / %d" % [int(ceil(cur_hp)), int(round(max_hp))], 13, Color(0.96, 0.92, 0.84, 0.92))

	# 7. Live Boss Telegraph / Status Alert Cue (Shockwave, Charge Slam, Rage Guard, Armor Break)
	if alert_banner != "":
		var pw_b: float = 0.65 + 0.35 * sin(pulse_time * 12.0)
		var bcol := Color(0.54, 0.96, 1.0, pw_b) if (is_rage_guard or is_vulnerable) else Color(1.0, 0.42, 0.18, pw_b)
		_draw_outlined_centered(by + BAR_H + 37.0, alert_banner, 14, bcol)
