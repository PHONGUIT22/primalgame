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

var boss_node: Node3D = null
var player_node: CharacterBody3D = null
var ui_font: Font = null

var cur_hp: float = 1200.0
var max_hp: float = 1200.0
var display_hp: float = 1200.0
var lag_hp: float = 1200.0
var hurt_flash: float = 0.0
var fade_alpha: float = 0.0
var pulse_time: float = 0.0
var boss_title: String = "KRAVN — ICE CAVE WARLORD"
var stance_text: String = "HEAVY CLUB"
var is_enraged: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(540.0, 96.0)
	size = Vector2(540.0, 96.0)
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


func _process(delta: float) -> void:
	pulse_time += delta
	var should_show: bool = false
	if boss_node != null and is_instance_valid(boss_node) and player_node != null and is_instance_valid(player_node):
		var b_dead: bool = bool(boss_node.get_meta("is_dead", false))
		var p_dead: bool = bool(player_node.get("is_dead"))
		if not b_dead and not p_dead:
			var dist: float = Vector2(
				boss_node.global_position.x - player_node.global_position.x,
				boss_node.global_position.z - player_node.global_position.z
			).length()
			var engaged: bool = boss_node.has_method("get_threat_level") and int(boss_node.call("get_threat_level")) >= 2
			should_show = (dist <= SHOW_RANGE) or engaged

			max_hp = maxf(1.0, float(boss_node.get_meta("max_hp", 1200.0)))
			var new_hp: float = clampf(float(boss_node.get_meta("hp", max_hp)), 0.0, max_hp)
			if new_hp < cur_hp - 0.5:
				hurt_flash = 1.0
			cur_hp = new_hp
			is_enraged = bool(boss_node.get("boss_enraged"))
			var bmode: int = int(boss_node.get("boss_mode"))
			var phase_prefix: String = "ENRAGED" if is_enraged else "WARLORD"
			stance_text = "%s  ·  %s" % [phase_prefix, "INFINITE SPEARS" if bmode == 1 else "HEAVY CLUB"]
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

	# 1. Floating Special Elite Boss Title & Live Weapon Mode (zero boxes!)
	var title_col := Color(1.0, 0.34, 0.24) if is_enraged else Color(0.98, 0.90, 0.74)
	_draw_outlined_centered(22.0, boss_title, 21, title_col)
	var sub_col := Color(1.0, 0.62, 0.24) if is_enraged else Color(0.94, 0.78, 0.46)
	_draw_outlined_centered(39.0, stance_text, 13, sub_col)

	# 2. Weathered tapered dark bar slot
	draw_colored_polygon(_make_tapered(bx - 3.0, by - 3.0, BAR_W + 6.0, BAR_H + 6.0, 4.5), Color(0.02, 0.01, 0.01, 0.86 * a))
	draw_colored_polygon(_make_tapered(bx, by, BAR_W, BAR_H, 3.6), Color(0.14, 0.08, 0.07, 0.80 * a))

	var disp_frac: float = clampf(display_hp / max_hp, 0.0, 1.0)
	var lag_frac: float = clampf(lag_hp / max_hp, 0.0, 1.0)

	# 3. Delayed amber-white hit drain trail
	if lag_frac > disp_frac + 0.002:
		draw_colored_polygon(_make_tapered(bx, by, BAR_W * lag_frac, BAR_H, 3.6), Color(1.0, 0.84, 0.52, 0.82 * a))

	# 4. Crimson Warlord HP fill (pulses fiery orange-red when Enraged!)
	if disp_frac > 0.002:
		var fill_col := Color(0.84, 0.14, 0.10, 0.96 * a)
		if is_enraged:
			var pw: float = 0.5 + 0.5 * sin(pulse_time * 8.0)
			fill_col = fill_col.lerp(Color(1.0, 0.40, 0.12, 0.98 * a), pw * 0.55)
		if hurt_flash > 0.01:
			fill_col = fill_col.lerp(Color(1.0, 0.76, 0.56, 1.0 * a), hurt_flash * 0.55)
		draw_colored_polygon(_make_tapered(bx, by, BAR_W * disp_frac, BAR_H, 3.6), fill_col)
		# Crisp upper highlight glint
		draw_colored_polygon(_make_tapered(bx + 2.0, by + 1.0, maxf(0.0, BAR_W * disp_frac - 4.0), 3.0, 1.2), Color(1.0, 0.72, 0.62, 0.36 * a))

	# 5. 50% Enrage Phase Divider Notch
	var mid_x: float = bx + BAR_W * 0.5
	draw_line(Vector2(mid_x + 1.5, by - 2.0), Vector2(mid_x - 1.5, by + BAR_H + 2.0), Color(0.98, 0.86, 0.58, 0.80 * a), 2.0)

	# 6. Clean floating numeric HP counter right under the bar
	_draw_outlined_centered(by + BAR_H + 17.0, "%d / %d" % [int(ceil(cur_hp)), int(round(max_hp))], 13, Color(0.96, 0.92, 0.84, 0.92))
