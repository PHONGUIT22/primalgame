extends CanvasLayer

# ==============================================================================
# PRIMAL SLACKER — FRAMELESS FAR CRY PRIMAL CONTROLS GUIDE
# Opens automatically after the NEW GAME intro cutscene and toggles anytime
# with T. ZERO rectangular boxes or card borders — full-bleed smoky charcoal
# shader backdrop, tapered bone-gold tribal accent streaks, Special Elite text
# floating directly over the atmosphere, ZERO [] or () brackets!
# ==============================================================================

var main: Node3D = null
var player: CharacterBody3D = null
var hud_canvas: CanvasLayer = null

var ui_font: Font = null
var is_open: bool = false
var new_game_welcome: bool = false
var anim_t: float = 0.0

var root_ctrl: Control = null
var bg_rect: ColorRect = null
var bg_mat: ShaderMaterial = null
var sheet_canvas: Control = null
var continue_btn: Button = null
var btn_hovered: bool = false
var hover_blend: float = 0.0

const LEFT_CONTROLS := [
	["WASD", "Move"],
	["SHIFT", "Sprint"],
	["SPACE", "Jump & Swim Up"],
	["C", "Crouch & Hide in Tall Grass"],
	["CTRL", "Prone & Dive Underwater"],
	["F", "Stealth Assassination Takedown"],
]

const RIGHT_CONTROLS := [
	["LEFT CLICK", "Slash, Thrust, Smash or Throw"],
	["RIGHT CLICK", "Hold to Aim Spear, Knife, Pebble or Bait"],
	["1..6", "Knife · Spear · Pebble · Torch · Club · Bait"],
	["G · N", "Ignite Fire Spear  ·  Power Nap (Mat)"],
	["E", "Loot, Skin, Light Bonfire & Totems"],
	["TAB · Q", "Weapon Wheel · Quick Ammo Craft & Eat Meat"],
	["I", "Crafting & Gear Menu · Forge, Pouch & Armor"],
	["M", "World Map · LMB Fast Travel · RMB Guide"],
	["B · T", "Minimap Zoom  ·  Controls Guide"],
	["ESC", "Pause Menu & Save / Load"],
]


func _ready() -> void:
	layer = 27
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists("res://assets/ui/fonts/SpecialElite-Regular.ttf"):
		ui_font = load("res://assets/ui/fonts/SpecialElite-Regular.ttf") as Font
	elif ResourceLoader.exists("res://assets/ui/fonts/primal_serif_bold.ttf"):
		ui_font = load("res://assets/ui/fonts/primal_serif_bold.ttf") as Font
	if ui_font == null:
		ui_font = ThemeDB.fallback_font
	_build_ui()


func setup(p_main: Node3D, p_player: CharacterBody3D, p_hud: CanvasLayer) -> void:
	main = p_main
	player = p_player
	hud_canvas = p_hud


func _make_primal_backdrop_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;

uniform float u_time = 0.0;
uniform float u_aspect = 1.7778;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	v += vnoise(p) * 0.54;
	v += vnoise(p * 2.13 + vec2(3.7, 1.9)) * 0.28;
	v += vnoise(p * 4.29 + vec2(-2.1, 4.6)) * 0.18;
	return v;
}

void fragment() {
	vec2 uv = UV;
	vec2 p = uv - vec2(0.5);
	p.x *= u_aspect * 0.65;

	// Drifting organic prehistoric hearth smoke (frameless full-bleed!)
	float smoke1 = fbm(vec2(uv.x * 3.2 + u_time * 0.018, uv.y * 2.4 - u_time * 0.026));
	float smoke2 = fbm(vec2(uv.x * 6.5 - u_time * 0.014, uv.y * 4.8 - u_time * 0.019));
	float smoke = mix(smoke1, smoke2, 0.42);

	// Warm stone-age charcoal-obsidian base — darker at edges, softly breathing in center
	float vig = smoothstep(0.18, 0.92, length(p * vec2(1.02, 1.18)));
	vec3 col_core = vec3(0.095, 0.072, 0.048);
	vec3 col_edge = vec3(0.018, 0.014, 0.012);
	vec3 col = mix(col_core, col_edge, vig);

	// Subtle amber ember warmth near the bottom & gently haloing behind top title
	float bot_glow = pow(clamp(uv.y, 0.0, 1.0), 3.4) * (0.28 + 0.24 * smoke);
	float top_glow = exp(-dot((uv - vec2(0.5, 0.16)) * vec2(1.8, 3.6), (uv - vec2(0.5, 0.16)) * vec2(1.8, 3.6))) * 0.26;
	col += vec3(0.32, 0.16, 0.05) * bot_glow;
	col += vec3(0.24, 0.16, 0.07) * top_glow;

	// Subtle diagonal carved ash/smoke streaks so the screen feels cinematic, never flat
	float grain = (hash21(floor(FRAGCOORD.xy * 0.5) + floor(u_time * 4.0)) - 0.5) * 0.022;
	float diag_mist = sin((uv.x * 1.4 - uv.y * 0.8 + smoke * 0.85) * 7.5) * 0.012;
	col += vec3(smoke * 0.052 + diag_mist + grain);

	// Soft smoky alpha lets the live world faintly breathe behind the center
	float alpha = mix(0.84, 0.96, vig);
	COLOR = vec4(clamp(col, 0.0, 1.0), alpha);
}
"""
	return sh


func _build_ui() -> void:
	root_ctrl = Control.new()
	root_ctrl.name = "ControlsGuideRoot"
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	root_ctrl.visible = false
	add_child(root_ctrl)

	bg_mat = ShaderMaterial.new()
	bg_mat.shader = _make_primal_backdrop_shader()

	bg_rect = ColorRect.new()
	bg_rect.name = "SmokyBackdrop"
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_rect.color = Color.WHITE
	bg_rect.material = bg_mat
	bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(bg_rect)

	sheet_canvas = Control.new()
	sheet_canvas.name = "ControlsGuideCanvas"
	sheet_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	sheet_canvas.draw.connect(_draw_guide)
	root_ctrl.add_child(sheet_canvas)

	# Frameless Far Cry Primal text button anchored cleanly at bottom center
	continue_btn = Button.new()
	continue_btn.name = "ContinueButton"
	continue_btn.text = "BEGIN HUNT"
	continue_btn.flat = true
	continue_btn.focus_mode = Control.FOCUS_NONE
	continue_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	continue_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	continue_btn.offset_left = -180.0
	continue_btn.offset_right = 180.0
	continue_btn.offset_top = -104.0
	continue_btn.offset_bottom = -56.0
	continue_btn.add_theme_font_override("font", ui_font)
	continue_btn.add_theme_font_size_override("font_size", 26)
	continue_btn.add_theme_color_override("font_color", Color(1.0, 0.87, 0.44))
	continue_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.80))
	continue_btn.add_theme_color_override("font_pressed_color", Color(0.95, 0.68, 0.24))
	continue_btn.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.01, 0.96))
	continue_btn.add_theme_constant_override("outline_size", 6)
	var empty_sb := StyleBoxEmpty.new()
	continue_btn.add_theme_stylebox_override("normal", empty_sb)
	continue_btn.add_theme_stylebox_override("hover", empty_sb)
	continue_btn.add_theme_stylebox_override("pressed", empty_sb)
	continue_btn.add_theme_stylebox_override("focus", empty_sb)
	continue_btn.mouse_entered.connect(func() -> void: btn_hovered = true)
	continue_btn.mouse_exited.connect(func() -> void: btn_hovered = false)
	continue_btn.pressed.connect(close_guide)
	root_ctrl.add_child(continue_btn)


func _process(delta: float) -> void:
	if not is_open:
		return
	anim_t += delta
	hover_blend = lerpf(hover_blend, 1.0 if btn_hovered else 0.0, clampf(delta * 12.0, 0.0, 1.0))
	if bg_mat != null:
		var vp: Vector2 = get_viewport().get_visible_rect().size
		bg_mat.set_shader_parameter("u_time", anim_t)
		bg_mat.set_shader_parameter("u_aspect", vp.x / maxf(vp.y, 1.0))
	if sheet_canvas != null:
		sheet_canvas.queue_redraw()


func is_guide_open() -> bool:
	return is_open


func open_guide(is_new_game: bool = false) -> void:
	if is_open:
		return
	is_open = true
	new_game_welcome = is_new_game
	btn_hovered = false
	hover_blend = 0.0
	if continue_btn != null:
		continue_btn.text = "BEGIN HUNT" if is_new_game else "CLOSE GUIDE"
	if root_ctrl != null:
		root_ctrl.visible = true
	if hud_canvas != null:
		hud_canvas.visible = false
	if player != null:
		player.set("is_aiming", false)
		player.set("mouse_locked", false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = true
	AudioManager.play_sfx_2d("ui/ui_wheel_open", -4.5, 0.04, 0.08)
	if sheet_canvas != null:
		sheet_canvas.queue_redraw()


func close_guide() -> void:
	if not is_open:
		return
	is_open = false
	if root_ctrl != null:
		root_ctrl.visible = false
	if hud_canvas != null:
		hud_canvas.visible = true
	get_tree().paused = false
	if player != null and bool(player.get("is_first_person")):
		player.set("mouse_locked", true)
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func toggle_guide() -> void:
	if is_open:
		close_guide()
	else:
		open_guide(false)


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_T or event.keycode == KEY_ESCAPE or event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
			close_guide()
			get_viewport().set_input_as_handled()


# ==============================================================================
# FRAMELESS FAR CRY PRIMAL GRAPHIC PRIMITIVES
# ==============================================================================

func _draw_text_shadow(pos: Vector2, text: String, fsize: int, col: Color) -> void:
	if ui_font == null:
		return
	sheet_canvas.draw_string(ui_font, pos + Vector2(2.2, 2.4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.015, 0.01, 0.008, 0.94 * col.a))
	sheet_canvas.draw_string(ui_font, pos + Vector2(0.8, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.02, 0.014, 0.01, 0.85 * col.a))
	sheet_canvas.draw_string(ui_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


func _draw_centered_text(cx: float, y: float, text: String, fsize: int, col: Color) -> void:
	if ui_font == null:
		return
	var sz: Vector2 = ui_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	_draw_text_shadow(Vector2(cx - sz.x * 0.5, y), text, fsize, col)


func _draw_tapered_streak(a: Vector2, b: Vector2, half_h: float, col: Color) -> void:
	# Organic spearhead/brush streak that fades cleanly to a sharp tip at end `b`!
	var diff: Vector2 = b - a
	var length: float = diff.length()
	if length < 2.0:
		return
	var dir: Vector2 = diff / length
	var perp := Vector2(-dir.y, dir.x)
	var mid1: Vector2 = a.lerp(b, 0.35)
	var mid2: Vector2 = a.lerp(b, 0.72)
	var poly := PackedVector2Array([
		a - perp * half_h,
		mid1 - perp * (half_h * 0.85),
		mid2 - perp * (half_h * 0.38),
		b,
		mid2 + perp * (half_h * 0.38),
		mid1 + perp * (half_h * 0.85),
		a + perp * half_h,
	])
	sheet_canvas.draw_colored_polygon(poly, col)


func _draw_diamond_pip(pt: Vector2, r: float, col: Color) -> void:
	sheet_canvas.draw_colored_polygon(PackedVector2Array([
		pt + Vector2(0.0, -r),
		pt + Vector2(r * 0.88, 0.0),
		pt + Vector2(0.0, r),
		pt + Vector2(-r * 0.88, 0.0),
	]), col)


func _draw_section_header(x: float, y: float, width: float, text: String, col: Color) -> void:
	_draw_diamond_pip(Vector2(x + 4.0, y - 5.5), 4.2, col)
	_draw_text_shadow(Vector2(x + 16.0, y), text, 17, col)
	_draw_tapered_streak(Vector2(x, y + 9.0), Vector2(x + width, y + 9.0), 1.4, Color(col.r, col.g, col.b, 0.62))


func _draw_guide() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var cx: float = vp.x * 0.5

	# Subtle floating prehistoric embers rising softly in the open smoky void
	for i in range(18):
		var seed_f: float = float(i) * 19.37 + 3.1
		var fx: float = fposmod(sin(seed_f) * 437.58 + anim_t * (0.012 + fposmod(seed_f, 0.015)), 1.0) * vp.x
		var fy_norm: float = 1.0 - fposmod(seed_f * 0.17 + anim_t * (0.032 + fposmod(seed_f, 0.025)), 1.0)
		var fy: float = fy_norm * vp.y
		var ea: float = sin(fy_norm * PI) * 0.34
		var er: float = 1.2 + fposmod(seed_f, 1.4)
		sheet_canvas.draw_circle(Vector2(fx + sin(anim_t * 1.4 + seed_f) * 8.0, fy), er, Color(1.0, 0.68, 0.24, ea))

	# Airy unboxed layout dimensions scaling gracefully to any screen size
	var span_w: float = clampf(vp.x * 0.78, 760.0, 1060.0)
	var left_x: float = floorf(cx - span_w * 0.5)
	var right_x: float = floorf(cx + 38.0)
	var col_w: float = span_w * 0.5 - 38.0

	# --- HEADER (ZERO BOX: pure bold typography flanked by tapered tribal streaks!) ---
	var top_y: float = clampf(vp.y * 0.125, 68.0, 108.0)
	var title_txt: String = "PRIMAL SLACKER"
	var title_sz: int = 44 if vp.x >= 1100.0 else 36
	var tw: float = ui_font.get_string_size(title_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, title_sz).x
	_draw_centered_text(cx, top_y, title_txt, title_sz, Color(1.0, 0.90, 0.54, 1.0))

	# Symmetric tapered amber bone streaks extending left & right from the title
	var streak_y: float = top_y - 14.0
	var streak_gap: float = tw * 0.5 + 24.0
	var streak_len: float = clampf((span_w - tw) * 0.44, 60.0, 210.0)
	_draw_diamond_pip(Vector2(cx - streak_gap, streak_y), 4.0, Color(0.95, 0.76, 0.36, 0.85))
	_draw_tapered_streak(Vector2(cx - streak_gap - 6.0, streak_y), Vector2(cx - streak_gap - 6.0 - streak_len, streak_y), 1.6, Color(0.92, 0.72, 0.34, 0.56))
	_draw_diamond_pip(Vector2(cx + streak_gap, streak_y), 4.0, Color(0.95, 0.76, 0.36, 0.85))
	_draw_tapered_streak(Vector2(cx + streak_gap + 6.0, streak_y), Vector2(cx + streak_gap + 6.0 + streak_len, streak_y), 1.6, Color(0.92, 0.72, 0.34, 0.56))

	var sub_txt: String = "SURVIVAL CONTROLS · EXILED TO MOUNTAIN CAVE" if new_game_welcome else "SURVIVAL CONTROLS GUIDE"
	_draw_centered_text(cx, top_y + 30.0, sub_txt, 14, Color(0.88, 0.82, 0.68, 0.90))

	# Subtle tapered center vertical feather divider (open at top and bottom!)
	var cols_top: float = top_y + 82.0
	var cols_bot: float = minf(vp.y - 134.0, cols_top + 382.0)
	var mid_div_y: float = (cols_top + cols_bot) * 0.5
	_draw_tapered_streak(Vector2(cx - 2.0, mid_div_y), Vector2(cx - 2.0, cols_top - 6.0), 1.0, Color(0.84, 0.70, 0.42, 0.28))
	_draw_tapered_streak(Vector2(cx - 2.0, mid_div_y), Vector2(cx - 2.0, cols_bot - 12.0), 1.0, Color(0.84, 0.70, 0.42, 0.28))
	_draw_diamond_pip(Vector2(cx - 2.0, mid_div_y), 3.4, Color(0.95, 0.76, 0.38, 0.48))

	# --- LEFT COLUMN: MOVEMENT & STEALTH + SURVIVAL TIPS ---
	_draw_section_header(left_x, cols_top, col_w, "MOVEMENT & STEALTH", Color(1.0, 0.82, 0.38, 0.98))
	var y_l: float = cols_top + 42.0
	for i in range(LEFT_CONTROLS.size()):
		var row: Array = LEFT_CONTROLS[i]
		_draw_text_shadow(Vector2(left_x + 4.0, y_l), String(row[0]), 16, Color(1.0, 0.93, 0.68, 1.0))
		_draw_text_shadow(Vector2(left_x + 124.0, y_l), String(row[1]), 15, Color(0.90, 0.87, 0.80, 0.94))
		if i < LEFT_CONTROLS.size() - 1:
			_draw_tapered_streak(Vector2(left_x + 4.0, y_l + 11.0), Vector2(left_x + col_w * 0.88, y_l + 11.0), 0.7, Color(0.82, 0.72, 0.50, 0.14))
		y_l += 37.0

	var tip_y: float = y_l + 24.0
	_draw_section_header(left_x, tip_y, col_w * 0.92, "SURVIVAL TIPS", Color(0.68, 0.92, 0.72, 0.96))
	_draw_text_shadow(Vector2(left_x + 6.0, tip_y + 34.0), "Sneak behind Cave Guards and press F for Takedown", 13, Color(0.85, 0.83, 0.75, 0.92))
	_draw_text_shadow(Vector2(left_x + 6.0, tip_y + 57.0), "Skin Goats & Mammoths to upgrade Pouch and Armor", 13, Color(0.85, 0.83, 0.75, 0.92))
	_draw_text_shadow(Vector2(left_x + 6.0, tip_y + 80.0), "Press M and Right Click any Outpost for guidance", 13, Color(0.85, 0.83, 0.75, 0.92))

	# --- RIGHT COLUMN: COMBAT, GEAR & MAP ---
	_draw_section_header(right_x, cols_top, col_w, "COMBAT, GEAR & MAP", Color(1.0, 0.82, 0.38, 0.98))
	var y_r: float = cols_top + 42.0
	for i in range(RIGHT_CONTROLS.size()):
		var row: Array = RIGHT_CONTROLS[i]
		_draw_text_shadow(Vector2(right_x + 4.0, y_r), String(row[0]), 15, Color(1.0, 0.93, 0.68, 1.0))
		_draw_text_shadow(Vector2(right_x + 152.0, y_r), String(row[1]), 14, Color(0.90, 0.87, 0.80, 0.94))
		if i < RIGHT_CONTROLS.size() - 1:
			_draw_tapered_streak(Vector2(right_x + 4.0, y_r + 10.5), Vector2(right_x + col_w * 0.95, y_r + 10.5), 0.7, Color(0.82, 0.72, 0.50, 0.14))
		y_r += 35.0

	# --- FRAMELESS ACTION BUTTON + ANIMATED BRUSH UNDERLINE ---
	var btn_cy_from_bot: float = 82.0
	if continue_btn != null:
		continue_btn.offset_top = -btn_cy_from_bot - 22.0
		continue_btn.offset_bottom = -btn_cy_from_bot + 26.0
	var pulse: float = 0.5 + 0.5 * sin(anim_t * 3.8)
	var line_y: float = vp.y - btn_cy_from_bot + 22.0
	var half_len: float = lerpf(86.0, 148.0, hover_blend) + pulse * 8.0
	var ucol := Color(1.0, 0.84, 0.36, lerpf(0.45, 0.92, hover_blend))
	_draw_tapered_streak(Vector2(cx, line_y), Vector2(cx - half_len, line_y), lerpf(1.2, 2.0, hover_blend), ucol)
	_draw_tapered_streak(Vector2(cx, line_y), Vector2(cx + half_len, line_y), lerpf(1.2, 2.0, hover_blend), ucol)
	_draw_diamond_pip(Vector2(cx, line_y), lerpf(2.8, 4.2, hover_blend), Color(1.0, 0.92, 0.58, lerpf(0.55, 1.0, hover_blend)))

	_draw_centered_text(cx, vp.y - 26.0, "PRESS T ANYTIME TO REOPEN · SPACE OR ESC TO CLOSE", 12, Color(0.82, 0.77, 0.66, 0.80))
