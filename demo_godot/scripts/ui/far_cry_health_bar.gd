extends Control

# ==============================================================================
# PRIMAL PS1 — FAR CRY PRIMAL SEGMENTED HEALTH BAR (BOTTOM-LEFT HUD)
# 4 hand-tapered organic health segments (25 HP each = 100 Max HP):
#   - Sage/Emerald Green (>50%), Warm Amber (26-50%), Pulsing Crimson (<=25%)
#   - Smooth delayed damage-drain trail (white-red lag bar on hits)
#   - Heal flash pulse when eating Meat or resting at a Campfire
# ==============================================================================

const NUM_SEGMENTS := 4
const SEG_W := 44.0
const SEG_H := 11.0
const SEG_GAP := 6.0
const BAR_PAD_X := 10.0
const BAR_PAD_Y := 8.0
const ARMOR_TOP_SPACE := 15.0
const ARMOR_H := 8.0

var cur_hp: float = 100.0
var max_hp: float = 100.0
var display_hp: float = 100.0
var lag_hp: float = 100.0
var cur_armor: float = 0.0
var max_armor: float = 0.0
var display_armor: float = 0.0
var lag_armor: float = 0.0
var armor_tier: int = 0
var armor_hit_flash: float = 0.0
var hurt_flash: float = 0.0
var heal_flash: float = 0.0
var pulse_time: float = 0.0
var low_hp_label: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var total_w: float = BAR_PAD_X * 2.0 + NUM_SEGMENTS * SEG_W + (NUM_SEGMENTS - 1) * SEG_GAP
	var total_h: float = ARMOR_TOP_SPACE + BAR_PAD_Y * 2.0 + SEG_H + 6.0
	custom_minimum_size = Vector2(total_w, total_h)
	size = Vector2(total_w, total_h)

	low_hp_label = null


func set_health(hp_val: float, max_val: float) -> void:
	max_hp = maxf(1.0, max_val)
	var clamped: float = clampf(hp_val, 0.0, max_hp)
	if clamped < cur_hp - 0.5:
		hurt_flash = 1.0
	elif clamped > cur_hp + 0.5:
		heal_flash = 1.0
		lag_hp = maxf(lag_hp, clamped)
	cur_hp = clamped


func set_armor(armor_val: float, armor_max_val: float, tier: int) -> void:
	var clamped_max: float = maxf(0.0, armor_max_val)
	var clamped_val: float = clampf(armor_val, 0.0, maxf(clamped_max, armor_val))
	if clamped_val < cur_armor - 0.5:
		armor_hit_flash = 1.0
	elif clamped_val > cur_armor + 0.5:
		lag_armor = maxf(lag_armor, clamped_val)
	if clamped_max > 0.5:
		max_armor = clamped_max
	elif clamped_val <= 0.05 and lag_armor <= 0.5:
		max_armor = 0.0
	cur_armor = clamped_val
	armor_tier = tier


func _process(delta: float) -> void:
	pulse_time += delta
	display_hp = lerpf(display_hp, cur_hp, clampf(14.0 * delta, 0.0, 1.0))
	if lag_hp > cur_hp:
		lag_hp = move_toward(lag_hp, cur_hp, 26.0 * delta)
	else:
		lag_hp = cur_hp
	display_armor = lerpf(display_armor, cur_armor, clampf(14.0 * delta, 0.0, 1.0))
	if lag_armor > cur_armor:
		lag_armor = move_toward(lag_armor, cur_armor, 28.0 * delta)
	else:
		lag_armor = cur_armor
	if armor_hit_flash > 0.0:
		armor_hit_flash = maxf(0.0, armor_hit_flash - 3.6 * delta)
	if hurt_flash > 0.0:
		hurt_flash = maxf(0.0, hurt_flash - 3.2 * delta)
	if heal_flash > 0.0:
		heal_flash = maxf(0.0, heal_flash - 2.4 * delta)

	var frac: float = cur_hp / max_hp
	if low_hp_label != null:
		low_hp_label.visible = (cur_hp > 0.0 and frac <= 0.30)
		if low_hp_label.visible:
			low_hp_label.modulate.a = 0.65 + 0.35 * sin(pulse_time * 7.5)
	queue_redraw()


func _make_tapered_bar_poly(x0: float, y0: float, w: float, h: float, skew: float = 2.5) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(x0 + skew, y0),
		Vector2(x0 + w, y0),
		Vector2(x0 + w - skew, y0 + h),
		Vector2(x0, y0 + h),
	])


func _draw() -> void:
	var total_w: float = size.x
	var total_h: float = size.y
	var y_off: float = ARMOR_TOP_SPACE
	var hp_frac: float = clampf(cur_hp / max_hp, 0.0, 1.0)
	var seg_hp: float = max_hp / float(NUM_SEGMENTS)

	# Optional Far Cry Primal Armor Shield Strip directly above the 4 health segments (15 armor per segment!)
	if max_armor > 0.5 or lag_armor > 0.5:
		var a_max: float = maxf(30.0, max_armor)
		var a_segs: int = maxi(2, int(round(a_max / 15.0)))
		var inner_w: float = NUM_SEGMENTS * SEG_W + (NUM_SEGMENTS - 1) * SEG_GAP
		var a_gap: float = 5.0
		var a_seg_w: float = (inner_w - float(a_segs - 1) * a_gap) / float(a_segs)
		var ay: float = 4.0
		var a_bg := PackedVector2Array([
			Vector2(6.0, 1.0),
			Vector2(total_w - 2.0, 0.0),
			Vector2(total_w - 5.0, ay + ARMOR_H + 3.0),
			Vector2(2.0, ay + ARMOR_H + 3.0),
		])
		var a_bg_col := Color(0.04, 0.04, 0.05, 0.66)
		if armor_hit_flash > 0.01:
			a_bg_col = a_bg_col.lerp(Color(0.45, 0.36, 0.16, 0.80), armor_hit_flash * 0.65)
		draw_colored_polygon(a_bg, a_bg_col)

		var a_fill_col: Color = Color(0.82, 0.92, 0.98, 0.96) if armor_tier >= 2 else Color(0.86, 0.62, 0.30, 0.96)
		var a_glint_col: Color = Color(1.0, 0.99, 0.95, 0.62) if armor_tier >= 2 else Color(1.0, 0.86, 0.56, 0.54)
		for i in range(a_segs):
			var ax: float = BAR_PAD_X + float(i) * (a_seg_w + a_gap)
			var seg_min_a: float = float(i) * 15.0
			draw_colored_polygon(_make_tapered_bar_poly(ax - 1.0, ay - 1.0, a_seg_w + 2.0, ARMOR_H + 2.0, 2.2), Color(0.02, 0.02, 0.03, 0.90))
			draw_colored_polygon(_make_tapered_bar_poly(ax, ay, a_seg_w, ARMOR_H, 1.8), Color(0.14, 0.14, 0.16, 0.78))
			var lag_af: float = clampf((lag_armor - seg_min_a) / 15.0, 0.0, 1.0)
			if lag_af > 0.005:
				var alw: float = maxf(2.5, a_seg_w * lag_af)
				draw_colored_polygon(_make_tapered_bar_poly(ax, ay, alw, ARMOR_H, minf(1.8, alw * 0.35)), Color(1.0, 0.96, 0.86, 0.85))
			var live_af: float = clampf((display_armor - seg_min_a) / 15.0, 0.0, 1.0)
			if live_af > 0.005:
				var afw: float = maxf(2.5, a_seg_w * live_af)
				draw_colored_polygon(_make_tapered_bar_poly(ax, ay, afw, ARMOR_H, minf(1.8, afw * 0.35)), a_fill_col)
				draw_colored_polygon(_make_tapered_bar_poly(ax + 1.0, ay + 1.0, maxf(1.2, afw - 2.0), 2.2, minf(1.0, afw * 0.2)), a_glint_col)

	# Soft weathered dark ink brush backdrop (matches Far Cry Primal bottom-left HUD)
	var bg_poly := PackedVector2Array([
		Vector2(4.0, y_off + 3.0),
		Vector2(total_w - 2.0, y_off + 2.0),
		Vector2(total_w - 6.0, total_h - 2.0),
		Vector2(0.0, total_h - 3.0),
	])
	var bg_col := Color(0.05, 0.04, 0.03, 0.68)
	if hurt_flash > 0.01:
		bg_col = bg_col.lerp(Color(0.32, 0.04, 0.03, 0.80), hurt_flash * 0.7)
	draw_colored_polygon(bg_poly, bg_col)

	# Dynamic Far Cry Primal bar color: Emerald/Sage Green -> Warm Amber -> Pulsing Red
	var fill_col := Color(0.38, 0.78, 0.46, 0.96)
	var top_glint := Color(0.70, 0.96, 0.74, 0.48)
	if hp_frac <= 0.26:
		var p_wave: float = 0.5 + 0.5 * sin(pulse_time * 9.0)
		fill_col = Color(0.94, 0.20, 0.14, 0.96).lerp(Color(1.0, 0.42, 0.28, 1.0), p_wave * 0.55)
		top_glint = Color(1.0, 0.70, 0.62, 0.52)
	elif hp_frac <= 0.52:
		fill_col = Color(0.92, 0.66, 0.20, 0.96)
		top_glint = Color(1.0, 0.88, 0.54, 0.48)

	if heal_flash > 0.01:
		fill_col = fill_col.lerp(Color(0.84, 1.0, 0.88, 1.0), heal_flash * 0.65)

	var y0: float = y_off + BAR_PAD_Y + 2.0
	for i in range(NUM_SEGMENTS):
		var x0: float = BAR_PAD_X + float(i) * (SEG_W + SEG_GAP)
		var seg_min: float = float(i) * seg_hp

		# 1. Dark recessed slot + crisp dark border
		var slot_poly := _make_tapered_bar_poly(x0 - 1.0, y0 - 1.0, SEG_W + 2.0, SEG_H + 2.0, 2.6)
		draw_colored_polygon(slot_poly, Color(0.02, 0.02, 0.02, 0.88))
		var inner_bg := _make_tapered_bar_poly(x0, y0, SEG_W, SEG_H, 2.2)
		draw_colored_polygon(inner_bg, Color(0.14, 0.13, 0.11, 0.78))

		# 2. Trailing crimson-white damage drain bar
		var lag_fill: float = clampf((lag_hp - seg_min) / seg_hp, 0.0, 1.0)
		if lag_fill > 0.005:
			var lw: float = maxf(3.0, SEG_W * lag_fill)
			var lag_poly := _make_tapered_bar_poly(x0, y0, lw, SEG_H, minf(2.2, lw * 0.35))
			draw_colored_polygon(lag_poly, Color(0.96, 0.36, 0.24, 0.88))

		# 3. Live health segment fill + soft upper specular sheen
		var live_fill: float = clampf((display_hp - seg_min) / seg_hp, 0.0, 1.0)
		if live_fill > 0.005:
			var fw: float = maxf(3.0, SEG_W * live_fill)
			var f_poly := _make_tapered_bar_poly(x0, y0, fw, SEG_H, minf(2.2, fw * 0.35))
			draw_colored_polygon(f_poly, fill_col)
			var sheen_poly := _make_tapered_bar_poly(x0 + 1.0, y0 + 1.0, maxf(1.5, fw - 2.0), 3.0, minf(1.2, fw * 0.2))
			draw_colored_polygon(sheen_poly, top_glint)
