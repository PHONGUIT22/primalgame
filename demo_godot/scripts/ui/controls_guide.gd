extends CanvasLayer

# ==============================================================================
# PRIMAL SLACKER — SURVIVAL CONTROLS GUIDE SHEET
# Opens automatically when starting NEW GAME (after intro cutscene) and anytime
# the player presses T during gameplay. Clean Special Elite parchment typography,
# ZERO [] or () brackets, ZERO cluttered button boxes!
# ==============================================================================

var main: Node3D = null
var player: CharacterBody3D = null
var hud_canvas: CanvasLayer = null

var ui_font: Font = null
var is_open: bool = false
var new_game_welcome: bool = false

var root_ctrl: Control = null
var sheet_canvas: Control = null
var continue_btn: Button = null

const LEFT_CONTROLS := [
	["W A S D", "Move"],
	["SHIFT", "Sprint"],
	["SPACE", "Jump & Swim Up"],
	["C", "Crouch & Hide in Tall Grass"],
	["CTRL", "Prone & Dive Underwater"],
	["F", "Stealth Assassination Takedown"],
]

const RIGHT_CONTROLS := [
	["LEFT CLICK", "Slash, Thrust or Throw"],
	["HOLD RIGHT CLICK", "Aim Spear, Knife or Pebble"],
	["1 2 3 4 · SCROLL", "Knife, Spear, Pebble & Fire Torch"],
	["E", "Loot, Skin, Light Bonfire & Rest"],
	["TAB · Q", "Craft Weapons, Eat & Hunter Gear"],
	["M", "World Map · Right Click Outpost to Guide"],
	["B", "Toggle Minimap Zoom"],
	["T", "Open or Close Controls Guide"],
	["ESC", "Pause Menu & Options"],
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


func _build_ui() -> void:
	root_ctrl = Control.new()
	root_ctrl.name = "ControlsGuideRoot"
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	root_ctrl.visible = false
	add_child(root_ctrl)

	sheet_canvas = Control.new()
	sheet_canvas.name = "ControlsGuideCanvas"
	sheet_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet_canvas.mouse_filter = Control.MOUSE_FILTER_PASS
	sheet_canvas.draw.connect(_draw_guide)
	root_ctrl.add_child(sheet_canvas)

	# Clean borderless parchment text button at bottom center
	continue_btn = Button.new()
	continue_btn.name = "ContinueButton"
	continue_btn.text = "BEGIN HUNT"
	continue_btn.flat = true
	continue_btn.focus_mode = Control.FOCUS_NONE
	continue_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	continue_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	continue_btn.offset_left = -140.0
	continue_btn.offset_right = 140.0
	continue_btn.offset_top = -92.0
	continue_btn.offset_bottom = -48.0
	continue_btn.add_theme_font_override("font", ui_font)
	continue_btn.add_theme_font_size_override("font_size", 24)
	continue_btn.add_theme_color_override("font_color", Color(1.0, 0.88, 0.42))
	continue_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.78))
	continue_btn.add_theme_color_override("font_pressed_color", Color(0.95, 0.68, 0.24))
	continue_btn.add_theme_color_override("font_outline_color", Color(0.04, 0.02, 0.01, 0.96))
	continue_btn.add_theme_constant_override("outline_size", 5)
	var empty_sb := StyleBoxEmpty.new()
	continue_btn.add_theme_stylebox_override("normal", empty_sb)
	continue_btn.add_theme_stylebox_override("hover", empty_sb)
	continue_btn.add_theme_stylebox_override("pressed", empty_sb)
	continue_btn.add_theme_stylebox_override("focus", empty_sb)
	continue_btn.pressed.connect(close_guide)
	root_ctrl.add_child(continue_btn)


func is_guide_open() -> bool:
	return is_open


func open_guide(is_new_game: bool = false) -> void:
	if is_open:
		return
	is_open = true
	new_game_welcome = is_new_game
	if continue_btn != null:
		continue_btn.text = "BEGIN HUNT" if is_new_game else "CLOSE GUIDE"
	if root_ctrl != null:
		root_ctrl.visible = true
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


func _draw_text_shadow(pos: Vector2, text: String, fsize: int, col: Color) -> void:
	if ui_font == null:
		return
	sheet_canvas.draw_string(ui_font, pos + Vector2(1.8, 1.8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.02, 0.015, 0.01, 0.96 * col.a))
	sheet_canvas.draw_string(ui_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


func _draw_centered_text(cx: float, y: float, text: String, fsize: int, col: Color) -> void:
	if ui_font == null:
		return
	var sz: Vector2 = ui_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	_draw_text_shadow(Vector2(cx - sz.x * 0.5, y), text, fsize, col)


func _draw_guide() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var cx: float = vp.x * 0.5

	# Deep smoky charcoal full-screen scrim
	sheet_canvas.draw_rect(Rect2(Vector2.ZERO, vp), Color(0.028, 0.024, 0.020, 0.88), true)

	# Aged parchment-tinted subtle sheet silhouette (soft hairline rules, no blocky boxes on text)
	var sheet_w: float = clampf(vp.x - 140.0, 760.0, 1020.0)
	var sheet_h: float = clampf(vp.y - 96.0, 500.0, 610.0)
	var sx: float = floorf((vp.x - sheet_w) * 0.5)
	var sy: float = floorf((vp.y - sheet_h) * 0.5)
	var srect := Rect2(Vector2(sx, sy), Vector2(sheet_w, sheet_h))

	sheet_canvas.draw_rect(srect, Color(0.085, 0.072, 0.056, 0.90), true)
	sheet_canvas.draw_rect(srect, Color(0.76, 0.64, 0.42, 0.45), false, 1.8)
	sheet_canvas.draw_rect(srect.grow(-7.0), Color(0.76, 0.64, 0.42, 0.20), false, 1.0)

	# Header
	_draw_centered_text(cx, sy + 52.0, "PRIMAL SLACKER", 32, Color(0.99, 0.90, 0.58, 1.0))
	var sub_txt: String = "SURVIVAL CONTROLS · EXILED TO MOUNTAIN CAVE" if new_game_welcome else "SURVIVAL CONTROLS GUIDE"
	_draw_centered_text(cx, sy + 80.0, sub_txt, 15, Color(0.86, 0.80, 0.66, 0.92))

	# Warm horizontal divider beneath header
	var div_y: float = sy + 98.0
	sheet_canvas.draw_line(Vector2(sx + 46.0, div_y), Vector2(srect.end.x - 46.0, div_y), Color(0.80, 0.68, 0.44, 0.36), 1.2)

	# Two clean balanced columns
	var col_l_x: float = sx + 48.0
	var col_r_x: float = cx + 22.0
	var col_top_y: float = div_y + 34.0

	# Vertical center hairline
	sheet_canvas.draw_line(Vector2(cx - 8.0, div_y + 18.0), Vector2(cx - 8.0, srect.end.y - 102.0), Color(0.80, 0.68, 0.44, 0.22), 1.0)

	# LEFT COLUMN — MOVEMENT & STEALTH
	_draw_text_shadow(Vector2(col_l_x, col_top_y), "MOVEMENT & STEALTH", 17, Color(1.0, 0.82, 0.40, 0.98))
	var y_l: float = col_top_y + 34.0
	for row in LEFT_CONTROLS:
		_draw_text_shadow(Vector2(col_l_x, y_l), String(row[0]), 16, Color(0.98, 0.94, 0.74, 1.0))
		_draw_text_shadow(Vector2(col_l_x + 124.0, y_l), String(row[1]), 15, Color(0.86, 0.83, 0.76, 0.95))
		y_l += 36.0

	# Tip block in lower-left space
	var tip_y: float = y_l + 22.0
	_draw_text_shadow(Vector2(col_l_x, tip_y), "SURVIVAL TIPS", 16, Color(0.68, 0.92, 0.72, 0.96))
	_draw_text_shadow(Vector2(col_l_x, tip_y + 28.0), "Sneak behind Cave Guards and press F for Takedown", 13, Color(0.84, 0.82, 0.74, 0.92))
	_draw_text_shadow(Vector2(col_l_x, tip_y + 50.0), "Skin Goats & Mammoths to upgrade Pouch and Armor", 13, Color(0.84, 0.82, 0.74, 0.92))
	_draw_text_shadow(Vector2(col_l_x, tip_y + 72.0), "Press M and Right Click any Outpost for guidance", 13, Color(0.84, 0.82, 0.74, 0.92))

	# RIGHT COLUMN — COMBAT, GEAR & MAP
	_draw_text_shadow(Vector2(col_r_x, col_top_y), "COMBAT, GEAR & MAP", 17, Color(1.0, 0.82, 0.40, 0.98))
	var y_r: float = col_top_y + 34.0
	for row in RIGHT_CONTROLS:
		_draw_text_shadow(Vector2(col_r_x, y_r), String(row[0]), 15, Color(0.98, 0.94, 0.74, 1.0))
		_draw_text_shadow(Vector2(col_r_x + 178.0, y_r), String(row[1]), 14, Color(0.86, 0.83, 0.76, 0.95))
		y_r += 34.0

	# Footer divider + button positioning + hint
	var foot_div_y: float = srect.end.y - 90.0
	sheet_canvas.draw_line(Vector2(sx + 46.0, foot_div_y), Vector2(srect.end.x - 46.0, foot_div_y), Color(0.80, 0.68, 0.44, 0.30), 1.0)
	if continue_btn != null:
		continue_btn.offset_top = (srect.end.y - vp.y) - 76.0
		continue_btn.offset_bottom = (srect.end.y - vp.y) - 34.0
	_draw_centered_text(cx, srect.end.y - 16.0, "PRESS T ANYTIME TO REOPEN THIS GUIDE · SPACE OR ESC TO CLOSE", 12, Color(0.78, 0.74, 0.64, 0.86))
