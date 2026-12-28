extends CanvasLayer

# ==============================================================================
# PRIMAL PS1 — TITLE / PAUSE GAME MENU + SAVE/LOAD + AUDIO OPTIONS
# Borderless Special Elite typography over dark smoky atmospheric backdrop.
#   - Title Mode (on boot) : CONTINUE GAME, NEW GAME, SAVE GAME, OPTIONS, QUIT
#   - Pause Mode ([ESC])   : CONTINUE GAME, SAVE GAME, NEW GAME, OPTIONS, QUIT
#   - Options Submenu      : Music / Master / Ambience / SFX sliders (live + persisted)
#   - Save / Load          : Full persistent JSON save to user://primal_save.json
# ==============================================================================

const SAVE_PATH := "user://primal_save.json"

var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null
var hud_canvas: CanvasLayer = null

var is_open: bool = false
var is_title_mode: bool = true
var has_started_once: bool = false
var in_options: bool = false

var root_ctrl: Control = null
var dim_rect: ColorRect = null
var dim_mat: ShaderMaterial = null
var title_fade_rect: ColorRect = null
var center_vb_ref: VBoxContainer = null
var main_box: VBoxContainer = null
var options_box: VBoxContainer = null
var mode_box: Control = null
var mode_canvas: Control = null
var mode_back_btn: Button = null
var mode_hover_idx: int = -1
var mode_hover_blends: Array[float] = [0.0, 0.0, 0.0]
var mode_col_rects: Array[Rect2] = []
var mode_anim_t: float = 0.0
var mode_font: Font = null
var mode_glow_tex: ImageTexture = null
var mode_wash_tex: ImageTexture = null
var mode_brush_h_tex: ImageTexture = null
var mode_brush_v_tex: ImageTexture = null
var mode_emblem_texs: Array[Texture2D] = []
var mode_emblem_nodes: Array[TextureRect] = []
var mode_embers: Array[Dictionary] = []
var web_demo_box: VBoxContainer = null
var in_mode_select: bool = false
var in_web_demo_notice: bool = false
var web_demo_notice_seen: bool = false
var force_web_demo_notice: bool = false
var title_lbl: Label = null
var subtitle_lbl: Label = null
var records_lbl: Label = null
var status_lbl: Label = null

# Dynamic Title Screen Scenic Map Flythrough Camera
const TITLE_SHOT_DURATION := 9.5
const TITLE_FADE_TIME := 0.72
var title_cam: Camera3D = null
var title_fly_active: bool = false
var title_fly_time: float = 0.0
var title_vfx_lod_cd: float = 0.0
var title_saved_tod: float = 8.5
var title_has_saved_tod: bool = false
var title_shots: Array[Dictionary] = []

var btn_continue: Button = null
var btn_new_game: Button = null
var btn_save_game: Button = null
var btn_reset_outposts: Button = null
var btn_watch_trailer: Button = null
var btn_options: Button = null
var btn_quit: Button = null

var slider_music: HSlider = null
var lbl_music_val: Label = null
var slider_master: HSlider = null
var lbl_master_val: Label = null
var slider_amb: HSlider = null
var lbl_amb_val: Label = null
var slider_sfx: HSlider = null
var lbl_sfx_val: Label = null


func setup(demo_main: Node3D, player_node: CharacterBody3D, flow_node: Node, hud: CanvasLayer) -> void:
	main = demo_main
	player = player_node
	game_flow = flow_node
	hud_canvas = hud
	name = "GameMenuLayer"
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()


func _style_label(lbl: Label, sz: int, col: Color, outline: int = 5) -> void:
	lbl.add_theme_font_size_override("font_size", sz)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.98))
	lbl.add_theme_constant_override("outline_size", outline)
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.90))
	lbl.add_theme_constant_override("shadow_offset_x", 2)
	lbl.add_theme_constant_override("shadow_offset_y", 2)


func _make_menu_button(text_str: String, cb: Callable, sz: int = 26) -> Button:
	var btn := Button.new()
	btn.text = text_str
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.add_theme_font_size_override("font_size", sz)
	btn.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.84, 0.36))
	btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.94, 0.60))
	btn.add_theme_color_override("font_disabled_color", Color(0.54, 0.50, 0.46, 0.72))
	btn.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.98))
	btn.add_theme_constant_override("outline_size", 5)
	btn.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.90))
	btn.add_theme_constant_override("shadow_offset_x", 2)
	btn.add_theme_constant_override("shadow_offset_y", 2)
	var empty_sb := StyleBoxEmpty.new()
	empty_sb.content_margin_top = 6
	empty_sb.content_margin_bottom = 6
	btn.add_theme_stylebox_override("normal", empty_sb)
	btn.add_theme_stylebox_override("hover", empty_sb)
	btn.add_theme_stylebox_override("pressed", empty_sb)
	btn.add_theme_stylebox_override("disabled", empty_sb)
	btn.add_theme_stylebox_override("focus", empty_sb)
	btn.pressed.connect(cb)
	return btn


func _make_slider_row(parent: VBoxContainer, label_txt: String, bus_key: String) -> Dictionary:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 18)
	parent.add_child(row)

	var lbl := Label.new()
	lbl.text = label_txt
	lbl.custom_minimum_size = Vector2(185, 0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_style_label(lbl, 20, Color(0.95, 0.90, 0.80), 4)
	row.add_child(lbl)

	var sl := HSlider.new()
	sl.min_value = 0.0
	sl.max_value = 100.0
	sl.step = 1.0
	sl.custom_minimum_size = Vector2(240, 26)
	sl.focus_mode = Control.FOCUS_NONE
	sl.value = roundf(AudioManager.get_bus_volume_linear(bus_key) * 100.0)
	row.add_child(sl)

	var val_lbl := Label.new()
	val_lbl.text = "%d%%" % int(sl.value)
	val_lbl.custom_minimum_size = Vector2(64, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_label(val_lbl, 20, Color(1.0, 0.86, 0.44), 4)
	row.add_child(val_lbl)

	sl.value_changed.connect(func(v: float) -> void:
		AudioManager.set_bus_volume_linear(bus_key, v / 100.0)
		val_lbl.text = "%d%%" % int(round(v))
		AudioManager.save_settings()
	)
	return {"slider": sl, "val_lbl": val_lbl}


func _build_ui() -> void:
	root_ctrl = Control.new()
	root_ctrl.name = "GameMenuRoot"
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	root_ctrl.visible = false
	add_child(root_ctrl)

	# Shot transition fade layer (sits BEHIND menu UI, dims only the 3D scene between scenic cuts!)
	title_fade_rect = ColorRect.new()
	title_fade_rect.name = "TitleShotFade"
	title_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	title_fade_rect.color = Color(0.01, 0.01, 0.01, 0.0)
	title_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(title_fade_rect)

	dim_rect = ColorRect.new()
	dim_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	var dim_sh := Shader.new()
	dim_sh.code = """shader_type canvas_item;
uniform float overlay_strength = 1.0;
float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}
void fragment() {
	vec2 p = UV - vec2(0.5);
	float vig = smoothstep(0.14, 0.88, length(p * vec2(1.15, 1.25)));
	float center_read = exp(-dot(p * vec2(2.1, 1.7), p * vec2(2.1, 1.7))) * 0.28;
	vec3 col = mix(vec3(0.06, 0.048, 0.034), vec3(0.012, 0.010, 0.008), vig);
	float bot_glow = pow(clamp(UV.y, 0.0, 1.0), 3.2) * 0.14 * overlay_strength;
	col += vec3(0.30, 0.15, 0.05) * bot_glow;
	col += (hash21(floor(FRAGCOORD.xy * 0.5)) - 0.5) * 0.014;
	float pause_a = mix(0.56, 0.90, vig);
	float title_a = clamp(mix(0.08, 0.56, vig) + center_read, 0.0, 0.64);
	COLOR = vec4(col, mix(title_a, pause_a, overlay_strength));
}
"""
	dim_mat = ShaderMaterial.new()
	dim_mat.shader = dim_sh
	dim_mat.set_shader_parameter("overlay_strength", 1.0)
	dim_rect.color = Color.WHITE
	dim_rect.material = dim_mat
	dim_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(dim_rect)

	var center_vb := VBoxContainer.new()
	center_vb_ref = center_vb
	center_vb.set_anchors_preset(Control.PRESET_CENTER)
	center_vb.position = Vector2(-280, -230)
	center_vb.custom_minimum_size = Vector2(560, 460)
	center_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	center_vb.add_theme_constant_override("separation", 10)
	root_ctrl.add_child(center_vb)

	title_lbl = Label.new()
	title_lbl.text = "PRIMAL SLACKER"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(title_lbl, 52, Color(1.0, 0.86, 0.44), 8)
	center_vb.add_child(title_lbl)

	subtitle_lbl = Label.new()
	subtitle_lbl.text = "EXILED FOR NAPPING"
	subtitle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(subtitle_lbl, 16, Color(0.88, 0.84, 0.74), 4)
	center_vb.add_child(subtitle_lbl)

	records_lbl = Label.new()
	records_lbl.text = ""
	records_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(records_lbl, 14, Color(1.0, 0.86, 0.42), 4)
	records_lbl.visible = false
	center_vb.add_child(records_lbl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 14)
	center_vb.add_child(spacer)

	# --- MAIN / PAUSE MENU BUTTONS ---
	main_box = VBoxContainer.new()
	main_box.alignment = BoxContainer.ALIGNMENT_CENTER
	main_box.add_theme_constant_override("separation", 8)
	center_vb.add_child(main_box)

	btn_continue = _make_menu_button("CONTINUE GAME", _on_continue_pressed, 26)
	main_box.add_child(btn_continue)

	btn_new_game = _make_menu_button("NEW GAME", _on_new_game_pressed, 26)
	main_box.add_child(btn_new_game)

	btn_save_game = _make_menu_button("SAVE GAME", _on_save_game_pressed, 26)
	main_box.add_child(btn_save_game)

	btn_reset_outposts = _make_menu_button("RESET ALL OUTPOSTS", _on_reset_outposts_pressed, 24)
	btn_reset_outposts.add_theme_color_override("font_color", Color(1.0, 0.84, 0.36))
	btn_reset_outposts.visible = false
	main_box.add_child(btn_reset_outposts)

	btn_watch_trailer = _make_menu_button("WATCH TRAILER", _on_watch_trailer_pressed, 24)
	main_box.add_child(btn_watch_trailer)

	btn_options = _make_menu_button("OPTIONS", _on_options_pressed, 26)
	main_box.add_child(btn_options)

	btn_quit = _make_menu_button("QUIT", _on_quit_pressed, 24)
	btn_quit.visible = not OS.has_feature("web")
	main_box.add_child(btn_quit)

	# --- NEW GAME DIFFICULTY MODE SUBMENU (FRAMELESS 3-COLUMN FAR CRY PRIMAL STYLE) ---
	if ResourceLoader.exists("res://assets/ui/fonts/SpecialElite-Regular.ttf"):
		mode_font = load("res://assets/ui/fonts/SpecialElite-Regular.ttf") as Font
	if mode_font == null:
		mode_font = ThemeDB.fallback_font

	mode_box = Control.new()
	mode_box.name = "ModeSelectOverlay"
	mode_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	mode_box.mouse_filter = Control.MOUSE_FILTER_STOP
	mode_box.visible = false
	root_ctrl.add_child(mode_box)

	mode_canvas = Control.new()
	mode_canvas.name = "ModeSelectCanvas"
	mode_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	mode_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mode_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	mode_canvas.draw.connect(_draw_mode_select)
	mode_canvas.gui_input.connect(_on_mode_canvas_input)
	mode_box.add_child(mode_canvas)
	_ensure_mode_textures()

	# Crisp nearest-neighbor PS1 stone-ring medallion sprites (syncs 1:1 with boot_splash & app_icon!)
	mode_emblem_nodes.clear()
	for ei in range(3):
		var tr := TextureRect.new()
		tr.name = "ModeEmblem_%d" % ei
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if ei < mode_emblem_texs.size() and mode_emblem_texs[ei] != null:
			tr.texture = mode_emblem_texs[ei]
		mode_box.add_child(tr)
		mode_emblem_nodes.append(tr)

	mode_back_btn = _make_menu_button("BACK", _on_mode_back_pressed, 20)
	mode_back_btn.add_theme_color_override("font_color", Color(0.86, 0.80, 0.70, 0.84))
	mode_back_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.90, 0.62, 0.98))
	mode_back_btn.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.015, 0.45))
	mode_back_btn.add_theme_constant_override("outline_size", 2)
	mode_back_btn.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.48))
	mode_back_btn.add_theme_constant_override("shadow_offset_x", 0)
	mode_back_btn.add_theme_constant_override("shadow_offset_y", 2)
	mode_back_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	mode_back_btn.offset_left = -90.0
	mode_back_btn.offset_right = 90.0
	mode_back_btn.offset_top = -76.0
	mode_back_btn.offset_bottom = -34.0
	mode_box.add_child(mode_back_btn)

	# --- OPTIONS SUBMENU (MUSIC + AUDIO MIXER) ---
	options_box = VBoxContainer.new()
	options_box.alignment = BoxContainer.ALIGNMENT_CENTER
	options_box.add_theme_constant_override("separation", 14)
	options_box.visible = false
	center_vb.add_child(options_box)

	var opt_hdr := Label.new()
	opt_hdr.text = "AUDIO OPTIONS"
	opt_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(opt_hdr, 24, Color(1.0, 0.88, 0.48), 5)
	options_box.add_child(opt_hdr)

	var r_mus := _make_slider_row(options_box, "MUSIC", "music")
	slider_music = r_mus["slider"]
	lbl_music_val = r_mus["val_lbl"]

	var r_mst := _make_slider_row(options_box, "MASTER", "master")
	slider_master = r_mst["slider"]
	lbl_master_val = r_mst["val_lbl"]

	var r_amb := _make_slider_row(options_box, "AMBIENCE", "ambience")
	slider_amb = r_amb["slider"]
	lbl_amb_val = r_amb["val_lbl"]

	var r_sfx := _make_slider_row(options_box, "SFX", "sfx")
	slider_sfx = r_sfx["slider"]
	lbl_sfx_val = r_sfx["val_lbl"]

	var opt_sp := Control.new()
	opt_sp.custom_minimum_size = Vector2(0, 8)
	options_box.add_child(opt_sp)

	var btn_back := _make_menu_button("BACK", _on_options_back_pressed, 24)
	options_box.add_child(btn_back)

	# --- WEBGL-ONLY PRE-MENU DEMO NOTICE ---
	web_demo_box = VBoxContainer.new()
	web_demo_box.alignment = BoxContainer.ALIGNMENT_CENTER
	web_demo_box.add_theme_constant_override("separation", 16)
	web_demo_box.visible = false
	center_vb.add_child(web_demo_box)

	var wd_hdr := Label.new()
	wd_hdr.text = "WEB DEMO VERSION"
	wd_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(wd_hdr, 26, Color(1.0, 0.86, 0.36), 5)
	web_demo_box.add_child(wd_hdr)

	var wd_body := Label.new()
	wd_body.text = "This Web version is a demo.\nPlease download the PC version for the best experience."
	wd_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(wd_body, 20, Color(0.96, 0.92, 0.84), 4)
	web_demo_box.add_child(wd_body)

	var wd_sub := Label.new()
	wd_sub.text = "(Full Graphics · Higher FPS · Instant Loading on Desktop)"
	wd_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(wd_sub, 14, Color(0.76, 0.72, 0.64), 3)
	web_demo_box.add_child(wd_sub)

	var wd_sp := Control.new()
	wd_sp.custom_minimum_size = Vector2(0, 10)
	web_demo_box.add_child(wd_sp)

	var btn_wd_ok := _make_menu_button("CONTINUE TO MENU", _on_web_demo_continue_pressed, 24)
	web_demo_box.add_child(btn_wd_ok)

	# Status feedback line (e.g. "GAME SAVED")
	status_lbl = Label.new()
	status_lbl.text = ""
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(status_lbl, 16, Color(0.64, 0.98, 0.56), 4)
	center_vb.add_child(status_lbl)


func has_save_file() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func is_menu_open() -> bool:
	return is_open


func open_menu(title_mode: bool = false) -> void:
	is_open = true
	is_title_mode = title_mode
	in_options = false
	in_mode_select = false
	status_lbl.text = ""

	var show_web_notice: bool = title_mode and (OS.has_feature("web") or force_web_demo_notice) and (not web_demo_notice_seen)
	in_web_demo_notice = show_web_notice

	if root_ctrl != null:
		root_ctrl.visible = true
	if center_vb_ref != null:
		center_vb_ref.visible = true
	if main_box != null:
		main_box.visible = not show_web_notice
	if options_box != null:
		options_box.visible = false
	if mode_box != null:
		mode_box.visible = false
	if web_demo_box != null:
		web_demo_box.visible = show_web_notice
	if hud_canvas != null:
		hud_canvas.visible = false

	title_lbl.text = "PRIMAL SLACKER" if title_mode else "PAUSED"
	var mode_tag: String = String(game_flow.call("get_mode_label")) if (game_flow != null and game_flow.has_method("get_mode_label")) else "SURVIVOR"
	subtitle_lbl.text = "EXILED FOR NAPPING" if title_mode else ("%s  ·  ESC RESUME" % mode_tag)

	if records_lbl != null:
		if title_mode and game_flow != null and game_flow.has_method("load_records"):
			var rec: Dictionary = game_flow.call("load_records")
			if int(rec.get("total_clears", 0)) > 0:
				var bt: float = float(rec.get("best_time_sec", 0.0))
				var bm: int = int(bt) / 60
				var bs: int = int(bt) % 60
				var im_tag: String = "  ·  IRONMAN CLEARED" if int(rec.get("ironman_clears", 0)) > 0 else ""
				records_lbl.text = "BEST RUN: RANK %s  ·  %02d:%02d  ·  %s%s" % [String(rec.get("best_grade", "C")), bm, bs, String(rec.get("best_title", "")), im_tag]
				records_lbl.visible = true
			else:
				records_lbl.visible = false
		else:
			records_lbl.visible = false

	var can_save: bool = (not title_mode) and has_started_once and player != null and not bool(player.get("is_dead"))
	btn_save_game.disabled = not can_save
	btn_save_game.text = "SAVE GAME" if can_save else "SAVE GAME"
	if btn_reset_outposts != null:
		btn_reset_outposts.visible = (not title_mode) and game_flow != null and bool(game_flow.get("boss_defeated"))
	if btn_watch_trailer != null:
		btn_watch_trailer.visible = title_mode

	if title_mode:
		var has_s: bool = has_save_file()
		btn_continue.disabled = not has_s
		btn_continue.text = "CONTINUE GAME"
	else:
		btn_continue.disabled = false
		btn_continue.text = "CONTINUE GAME"

	_sync_option_sliders()

	if dim_mat != null:
		dim_mat.set_shader_parameter("overlay_strength", 0.84 if in_web_demo_notice else (0.0 if title_mode else 1.0))
	if title_mode:
		_start_title_flythrough()
	else:
		_stop_title_flythrough()

	if player != null:
		player.set("is_aiming", false)
		player.set("mouse_locked", false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = true
	AudioManager.set_music_state("explore")


func close_menu(lock_mouse: bool = true) -> void:
	_stop_title_flythrough()
	is_open = false
	in_options = false
	has_started_once = true
	if root_ctrl != null:
		root_ctrl.visible = false
	if hud_canvas != null:
		hud_canvas.visible = true
	get_tree().paused = false
	if player != null and lock_mouse and bool(player.get("is_first_person")):
		player.set("mouse_locked", true)
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


# ==============================================================================
# DYNAMIC SCENIC MAP FLYTHROUGH (TITLE SCREEN BACKGROUND)
# ==============================================================================

func _ground_y_safe(x: float, z: float, fallback: float = 25.0) -> float:
	if main != null and main.has_method("_ground_height_at"):
		return float(main.call("_ground_height_at", x, z, fallback))
	return fallback


func _init_title_shots() -> void:
	if not title_shots.is_empty():
		return
	# 5 sweeping aerial vistas across Oros Valley's iconic biomes (always clear above terrain!)
	title_shots = [
		{
			# 1. Central Oros Valley, Kargor Lake & Island Panorama
			"from": Vector3(-76.0, 46.0, 56.0),
			"to": Vector3(36.0, 41.0, 38.0),
			"look_from": Vector3(-10.0, 17.0, -24.0),
			"look_to": Vector3(6.0, 21.0, -52.0),
			"fov_from": 56.0, "fov_to": 52.0,
			"min_clear": 12.0,
		},
		{
			# 2. Kargor Central Village, Mammoth Bone Huts & Bonfire Hearth
			"from": Vector3(72.0, 40.0, 102.0),
			"to": Vector3(144.0, 37.0, 96.0),
			"look_from": Vector3(110.0, 28.0, 68.0),
			"look_to": Vector3(106.0, 27.0, 64.0),
			"fov_from": 52.0, "fov_to": 48.0,
			"min_clear": 8.0,
		},
		{
			# 3. North Glacier Canyon — Towering Ice Arch Chokepoint & Cathedral Cliffs
			"from": Vector3(34.0, 41.0, -224.0),
			"to": Vector3(16.0, 37.0, -254.0),
			"look_from": Vector3(-4.0, 40.0, -298.0),
			"look_to": Vector3(-18.0, 42.0, -316.0),
			"fov_from": 54.0, "fov_to": 50.0,
			"min_clear": 7.5,
		},
		{
			# 4. East Geothermal Hot Springs & Volcanic Ridge
			"from": Vector3(216.0, 52.0, -56.0),
			"to": Vector3(294.0, 49.0, -64.0),
			"look_from": Vector3(265.0, 31.0, -102.0),
			"look_to": Vector3(268.0, 32.0, -110.0),
			"fov_from": 54.0, "fov_to": 51.0,
			"min_clear": 10.0,
		},
		{
			# 5. Frozen Basin Amphitheater & Glowing Ice Cave Citadel
			"from": Vector3(-66.0, 58.0, -356.0),
			"to": Vector3(-86.0, 53.5, -372.0),
			"look_from": Vector3(-112.0, 50.5, -396.0),
			"look_to": Vector3(-113.5, 49.5, -397.0),
			"fov_from": 52.0, "fov_to": 48.0,
			"min_clear": 6.5,
		},
	]


func _start_title_flythrough() -> void:
	if main == null:
		return
	_init_title_shots()
	if not title_has_saved_tod:
		title_saved_tod = float(main.get("time_of_day"))
		title_has_saved_tod = true
	# Crisp golden morning sunlight so all 5 valley biomes pop with dramatic depth!
	main.set("time_of_day", 9.2)

	if title_cam == null or not is_instance_valid(title_cam):
		title_cam = Camera3D.new()
		title_cam.name = "TitleFlythroughCamera"
		title_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		title_cam.fov = 54.0
		title_cam.near = 0.15
		title_cam.far = 220.0 if OS.has_feature("web") else 5500.0
		main.add_child(title_cam)

	title_fly_active = true
	title_fly_time = 0.0
	title_vfx_lod_cd = 0.0
	title_cam.current = true
	_update_title_flythrough(0.016, true)


func _stop_title_flythrough() -> void:
	if not title_fly_active and title_cam == null:
		return
	title_fly_active = false
	if title_fade_rect != null:
		title_fade_rect.color.a = 0.0
	if player != null and is_instance_valid(player):
		var pcam: Variant = player.get("camera")
		if pcam is Camera3D and is_instance_valid(pcam):
			(pcam as Camera3D).current = true
	if title_cam != null and is_instance_valid(title_cam):
		title_cam.current = false
		title_cam.queue_free()
	title_cam = null
	if title_has_saved_tod and main != null:
		main.set("time_of_day", title_saved_tod)
		title_has_saved_tod = false
	if main != null and player != null and is_instance_valid(player):
		if main.has_method("_update_biome_atmosphere"):
			main.call("_update_biome_atmosphere", player.global_position, 1.0)
		if main.has_method("_update_world_vfx_lod"):
			main.call("_update_world_vfx_lod", player.global_position)


func _update_title_flythrough(delta: float, snap_atmo: bool = false) -> void:
	if not title_fly_active or title_cam == null or not is_instance_valid(title_cam) or title_shots.is_empty():
		return
	title_fly_time += delta
	var total_cycle: float = TITLE_SHOT_DURATION * float(title_shots.size())
	var cycle_t: float = fposmod(title_fly_time, total_cycle)
	var shot_idx: int = clampi(int(cycle_t / TITLE_SHOT_DURATION), 0, title_shots.size() - 1)
	var local_t: float = cycle_t - float(shot_idx) * TITLE_SHOT_DURATION
	var u_raw: float = clampf(local_t / TITLE_SHOT_DURATION, 0.0, 1.0)
	# Smooth cinematic S-curve glide (zero linear robotic motion!)
	var u: float = u_raw * u_raw * (3.0 - 2.0 * u_raw)

	var s: Dictionary = title_shots[shot_idx]
	var cam_p: Vector3 = (s["from"] as Vector3).lerp(s["to"] as Vector3, u)
	var look_p: Vector3 = (s["look_from"] as Vector3).lerp(s["look_to"] as Vector3, u)
	# Subtle organic drone/crane breathing sway
	cam_p.y += sin(title_fly_time * 0.52) * 0.55
	var min_gy: float = _ground_y_safe(cam_p.x, cam_p.z, cam_p.y - 10.0) + float(s.get("min_clear", 7.0))
	if cam_p.y < min_gy:
		cam_p.y = min_gy

	title_cam.global_position = cam_p
	if cam_p.distance_squared_to(look_p) > 0.25:
		title_cam.look_at(look_p, Vector3.UP)
	title_cam.fov = lerpf(float(s["fov_from"]), float(s["fov_to"]), u)

	# Smooth dip-to-black crossfade ONLY on the 3D background between scenic shots
	if title_fade_rect != null:
		var fade_a: float = 0.0
		if local_t < TITLE_FADE_TIME:
			fade_a = 1.0 - smoothstep(0.0, TITLE_FADE_TIME, local_t)
		elif local_t > TITLE_SHOT_DURATION - TITLE_FADE_TIME:
			fade_a = smoothstep(TITLE_SHOT_DURATION - TITLE_FADE_TIME, TITLE_SHOT_DURATION, local_t)
		title_fade_rect.color.a = fade_a

	# Live biome fog/sky/sunlight & campfire light updates as the camera flies across the map!
	if main != null:
		if main.has_method("_update_biome_atmosphere"):
			main.call("_update_biome_atmosphere", cam_p, 1.0 if snap_atmo else delta * 2.2)
		title_vfx_lod_cd -= delta
		if snap_atmo or title_vfx_lod_cd <= 0.0:
			title_vfx_lod_cd = 0.25
			if main.has_method("_update_world_vfx_lod"):
				main.call("_update_world_vfx_lod", cam_p)
		# Gently flicker visible campfire OmniLight3Ds even while gameplay tree is paused
		var fls: Variant = main.get("flicker_lights")
		if fls is Array:
			for fl in (fls as Array):
				var ol: OmniLight3D = fl["light"]
				if is_instance_valid(ol) and ol.visible:
					var ph: float = float(fl["phase"])
					var wave: float = 0.88 + 0.09 * sin(title_fly_time * 7.4 + ph) + 0.05 * sin(title_fly_time * 16.8 + ph * 2.1)
					ol.light_energy = float(fl["base_energy"]) * wave


func _process(delta: float) -> void:
	if is_open and is_title_mode and title_fly_active:
		_update_title_flythrough(delta, false)
	if is_open and in_mode_select and mode_canvas != null:
		mode_anim_t += delta
		var blend_spd: float = clampf(delta * 9.5, 0.0, 1.0)
		for i in range(mode_hover_blends.size()):
			var target_b: float = 1.0 if i == mode_hover_idx else 0.0
			mode_hover_blends[i] = lerpf(mode_hover_blends[i], target_b, blend_spd)
		mode_canvas.queue_redraw()


func _sync_option_sliders() -> void:
	if slider_music != null:
		slider_music.set_value_no_signal(roundf(AudioManager.get_bus_volume_linear("music") * 100.0))
		lbl_music_val.text = "%d%%" % int(slider_music.value)
	if slider_master != null:
		slider_master.set_value_no_signal(roundf(AudioManager.get_bus_volume_linear("master") * 100.0))
		lbl_master_val.text = "%d%%" % int(slider_master.value)
	if slider_amb != null:
		slider_amb.set_value_no_signal(roundf(AudioManager.get_bus_volume_linear("ambience") * 100.0))
		lbl_amb_val.text = "%d%%" % int(slider_amb.value)
	if slider_sfx != null:
		slider_sfx.set_value_no_signal(roundf(AudioManager.get_bus_volume_linear("sfx") * 100.0))
		lbl_sfx_val.text = "%d%%" % int(slider_sfx.value)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if main != null:
		var td: Variant = main.get("trailer_director")
		if td is Node and bool(td.call("is_playing")):
			return
		var ed: Variant = main.get("ending_director")
		if ed is Node and bool(ed.call("is_playing")):
			return
	if is_open and in_web_demo_notice and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_ESCAPE]:
		_on_web_demo_continue_pressed()
		get_viewport().set_input_as_handled()
		return
	if event.keycode != KEY_ESCAPE:
		return

	# If Radial Wheel, World Map, Controls Guide, or Campfire Rest is currently open, let them close first!
	if not is_open:
		if main != null and bool(main.get("wheel_open")):
			return
		if main != null:
			var wm: Variant = main.get("world_map")
			if wm is Node and wm.has_method("is_map_open") and bool(wm.call("is_map_open")):
				return
			var cg: Variant = main.get("controls_guide")
			if cg is Node and cg.has_method("is_guide_open") and bool(cg.call("is_guide_open")):
				return
			var cm: Variant = main.get("crafting_menu")
			if cm is Node and cm.has_method("is_crafting_open") and bool(cm.call("is_crafting_open")):
				return
		if game_flow != null and game_flow.has_method("is_run_summary_open") and bool(game_flow.call("is_run_summary_open")):
			game_flow.call("close_run_summary")
			get_viewport().set_input_as_handled()
			return
		if game_flow != null and game_flow.has_method("is_resting") and bool(game_flow.call("is_resting")):
			return
		open_menu(false)
		get_viewport().set_input_as_handled()
		return

	# Menu is open: Options/Mode -> Back; Pause Menu -> Resume; Title Menu -> stay on Title
	if in_options:
		_on_options_back_pressed()
		get_viewport().set_input_as_handled()
	elif in_mode_select:
		_on_mode_back_pressed()
		get_viewport().set_input_as_handled()
	elif not is_title_mode:
		close_menu(true)
		get_viewport().set_input_as_handled()


# ==============================================================================
# BUTTON HANDLERS
# ==============================================================================

func _on_web_demo_continue_pressed() -> void:
	web_demo_notice_seen = true
	in_web_demo_notice = false
	if web_demo_box != null:
		web_demo_box.visible = false
	if main_box != null:
		main_box.visible = true
	if dim_mat != null:
		dim_mat.set_shader_parameter("overlay_strength", 0.0 if is_title_mode else 1.0)


func _on_continue_pressed() -> void:
	if is_title_mode:
		if has_save_file():
			var ok: bool = load_game()
			close_menu(true)
			if ok and main != null and main.has_method("show_toast"):
				main.call("show_toast", "SAVE LOADED", Color(0.68, 0.96, 0.62))
	else:
		close_menu(true)


func _on_new_game_pressed() -> void:
	in_mode_select = true
	mode_hover_idx = -1
	mode_hover_blends = [0.0, 0.0, 0.0]
	status_lbl.text = ""
	if center_vb_ref != null:
		center_vb_ref.visible = false
	if main_box != null:
		main_box.visible = false
	if mode_box != null:
		mode_box.visible = true
	if dim_mat != null:
		dim_mat.set_shader_parameter("overlay_strength", 0.78)
	if mode_canvas != null:
		mode_canvas.queue_redraw()


func _on_mode_back_pressed() -> void:
	in_mode_select = false
	mode_hover_idx = -1
	if mode_box != null:
		mode_box.visible = false
	if center_vb_ref != null:
		center_vb_ref.visible = true
	if main_box != null:
		main_box.visible = true
	if dim_mat != null:
		dim_mat.set_shader_parameter("overlay_strength", 0.0 if is_title_mode else 1.0)


const MODE_CARDS := [
	{
		"id": "survivor",
		"title": "SURVIVOR",
		"tag": "STANDARD",
		"pips": 1,
		"accent": Color(0.96, 0.90, 0.68),
		"cta": "PLAY SURVIVOR",
		"bullets": [
			"Balanced combat & survival",
			"Full minimap enemy radar",
			"Respawn at claimed fires",
		],
	},
	{
		"id": "hardcore",
		"title": "PRIMAL HARDCORE",
		"tag": "HARD",
		"pips": 2,
		"accent": Color(1.0, 0.62, 0.24),
		"cta": "PLAY HARDCORE",
		"bullets": [
			"+35% enemy & beast damage",
			"+22% sharper enemy sight",
			"No red enemy radar arrows",
		],
	},
	{
		"id": "ironman",
		"title": "IRONMAN SLACKER",
		"tag": "1 LIFE",
		"pips": 3,
		"accent": Color(0.98, 0.30, 0.24),
		"cta": "PLAY IRONMAN",
		"bullets": [
			"All Hardcore rules active",
			"ONE LIFE · PERMADEATH",
			"Death erases your save!",
		],
	},
]


func _on_mode_canvas_input(event: InputEvent) -> void:
	if not in_mode_select or mode_canvas == null:
		return
	if event is InputEventMouseMotion:
		var mp: Vector2 = (event as InputEventMouseMotion).position
		var hit_i: int = -1
		for i in range(mode_col_rects.size()):
			if mode_col_rects[i].has_point(mp):
				hit_i = i
				break
		if hit_i != mode_hover_idx:
			mode_hover_idx = hit_i
			mode_canvas.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit_i >= 0 else Control.CURSOR_ARROW
			mode_canvas.queue_redraw()
			if hit_i >= 0:
				AudioManager.play_sfx_2d("ui/ui_wheel_tick", -6.0, 0.05, 0.04)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp_c: Vector2 = (event as InputEventMouseButton).position
		for i in range(mode_col_rects.size()):
			if mode_col_rects[i].has_point(mp_c):
				_start_new_game_with_mode(String(MODE_CARDS[i]["id"]))
				return


func _ensure_mode_textures() -> void:
	if mode_glow_tex != null:
		return

	# 1. Ultra-smooth radial glow (zero banding) tinted per column accent
	const GS := 128
	var g_img := Image.create(GS, GS, false, Image.FORMAT_RGBA8)
	for y in range(GS):
		for x in range(GS):
			var dx: float = (float(x) / float(GS - 1) - 0.5) * 2.0
			var dy: float = (float(y) / float(GS - 1) - 0.5) * 2.0
			var d: float = sqrt(dx * dx + dy * dy)
			var t: float = clampf(1.0 - d, 0.0, 1.0)
			# Smooth Gaussian-like bell falloff with zero harsh perimeter
			var a: float = t * t * (3.0 - 2.0 * t) * pow(t, 0.85)
			g_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	mode_glow_tex = ImageTexture.create_from_image(g_img)

	# 2. Load authentic PS1 low-poly stone-ring medallion PNGs
	mode_emblem_texs.clear()
	for p in [
		"res://assets/ui/mode_survivor.png",
		"res://assets/ui/mode_hardcore.png",
		"res://assets/ui/mode_ironman.png",
	]:
		var tex: Texture2D = null
		if ResourceLoader.exists(p):
			tex = load(p) as Texture2D
		elif FileAccess.file_exists(p):
			var raw_img := Image.load_from_file(ProjectSettings.globalize_path(p))
			if raw_img != null and not raw_img.is_empty():
				tex = ImageTexture.create_from_image(raw_img)
		mode_emblem_texs.append(tex)

	# 3. Soft warm atmospheric cave-hearth backdrop wash (no stark flat black void!)
	const BW := 192
	const BH := 108
	var b_img := Image.create(BW, BH, false, Image.FORMAT_RGBA8)
	for y in range(BH):
		var vy: float = float(y) / float(BH - 1)
		for x in range(BW):
			var vx: float = float(x) / float(BW - 1)
			var dx: float = (vx - 0.5) * 1.65
			var dy: float = (vy - 0.46) * 1.55
			var rad: float = sqrt(dx * dx + dy * dy)
			var center_warmth: float = exp(-rad * rad * 1.45)
			var hearth_bot: float = exp(-pow((vx - 0.5) * 1.8, 2.0)) * smoothstep(0.45, 1.08, vy)
			var grain: float = sin(vx * 36.0 + sin(vy * 9.0) * 1.8) * 0.5 + 0.5
			var r: float = 0.048 + center_warmth * 0.088 + hearth_bot * 0.115 + grain * 0.012
			var g: float = 0.036 + center_warmth * 0.056 + hearth_bot * 0.058 + grain * 0.009
			var b: float = 0.028 + center_warmth * 0.036 + hearth_bot * 0.024 + grain * 0.007
			var vig_a: float = clampf(0.48 + smoothstep(0.18, 1.15, rad) * 0.42, 0.42, 0.88)
			b_img.set_pixel(x, y, Color(r, g, b, vig_a))
	mode_wash_tex = ImageTexture.create_from_image(b_img)

	# 4. Soft tapered brush strokes (horizontal & vertical) with gentle feathered tips
	const BL := 128
	const BT := 12
	var bh_img := Image.create(BL, BT, false, Image.FORMAT_RGBA8)
	var bv_img := Image.create(BT, BL, false, Image.FORMAT_RGBA8)
	for i in range(BL):
		var u: float = float(i) / float(BL - 1)
		var end_fade: float = pow(sin(u * PI), 1.35)
		var texture_wave: float = 0.88 + 0.12 * sin(u * 19.0 + 0.6)
		for j in range(BT):
			var v: float = (float(j) / float(BT - 1) - 0.5) * 2.0
			var half_w: float = maxf(0.18, end_fade * 0.92)
			var core: float = smoothstep(half_w, 0.0, absf(v))
			var a: float = core * end_fade * texture_wave
			bh_img.set_pixel(i, j, Color(1.0, 1.0, 1.0, a))
			bv_img.set_pixel(j, i, Color(1.0, 1.0, 1.0, a))
	mode_brush_h_tex = ImageTexture.create_from_image(bh_img)
	mode_brush_v_tex = ImageTexture.create_from_image(bv_img)

	# 5. Gentle floating warm ash/ember motes
	mode_embers.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 420817
	for _i in range(18):
		mode_embers.append({
			"x": rng.randf_range(0.06, 0.94),
			"y": rng.randf_range(0.05, 0.98),
			"spd": rng.randf_range(0.010, 0.028),
			"sway": rng.randf_range(0.008, 0.022),
			"ph": rng.randf_range(0.0, TAU),
			"sz": rng.randf_range(8.0, 22.0),
			"a": rng.randf_range(0.06, 0.17),
		})


func _draw_brush_line_h(cx: float, y: float, half_w: float, thickness: float, col: Color) -> void:
	if mode_brush_h_tex != null:
		mode_canvas.draw_texture_rect(mode_brush_h_tex, Rect2(cx - half_w, y - thickness * 0.5, half_w * 2.0, thickness), false, col)


func _draw_brush_line_v(x: float, y0: float, y1: float, thickness: float, col: Color) -> void:
	if mode_brush_v_tex != null:
		mode_canvas.draw_texture_rect(mode_brush_v_tex, Rect2(x - thickness * 0.5, y0, thickness, y1 - y0), false, col)


func _draw_mode_text_centered(cx: float, y: float, txt: String, fsize: int, col: Color, halo_strength: float = 0.55) -> void:
	if mode_font == null:
		return
	var tw: float = mode_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	var pos := Vector2(cx - tw * 0.5, y)
	# Soft diffused drop shadow & light warm charcoal halo (NO harsh rigid black stamp!)
	var soft_sh := Color(0.02, 0.014, 0.01, 0.36 * halo_strength)
	var deep_sh := Color(0.015, 0.01, 0.008, 0.52 * halo_strength)
	mode_canvas.draw_string(mode_font, pos + Vector2(0.0, 2.4), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, deep_sh)
	mode_canvas.draw_string(mode_font, pos + Vector2(-1.1, 0.8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, soft_sh)
	mode_canvas.draw_string(mode_font, pos + Vector2(1.1, 0.8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, soft_sh)
	mode_canvas.draw_string(mode_font, pos + Vector2(0.0, -1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, soft_sh * 0.7)
	mode_canvas.draw_string(mode_font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


func _update_mode_emblem_sprite(ctr: Vector2, sz: float, idx: int, accent: Color, hover_b: float, dim_other: float) -> void:
	# Silky radial backlight bloom directly behind the PS1 stone medallion
	if mode_glow_tex != null:
		var glow_r: float = sz * lerpf(0.95, 1.32, hover_b)
		var glow_a: float = lerpf(0.14, 0.42, hover_b)
		mode_canvas.draw_texture_rect(mode_glow_tex, Rect2(ctr - Vector2(glow_r, glow_r), Vector2(glow_r * 2.0, glow_r * 2.0)), false, Color(accent.r, accent.g, accent.b, glow_a))

	# Position crisp nearest-neighbor PS1 medallion TextureRect directly over the glow
	if idx < mode_emblem_nodes.size() and is_instance_valid(mode_emblem_nodes[idx]):
		var tr: TextureRect = mode_emblem_nodes[idx]
		if tr.texture == null and idx < mode_emblem_texs.size() and mode_emblem_texs[idx] != null:
			tr.texture = mode_emblem_texs[idx]
		tr.position = ctr - Vector2(sz * 0.5, sz * 0.5)
		tr.size = Vector2(sz, sz)
		var bright: float = lerpf(0.94, 1.12, hover_b) - dim_other * 0.28
		tr.modulate = Color(bright, bright, bright, lerpf(0.94, 1.0, hover_b) - dim_other * 0.14)


func _draw_mode_select() -> void:
	_ensure_mode_textures()
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var cx_all: float = vp.x * 0.5

	# Warm smoky atmospheric cave-hearth wash (replaces stark dead black void!)
	if mode_wash_tex != null:
		mode_canvas.draw_texture_rect(mode_wash_tex, Rect2(Vector2.ZERO, vp), false, Color(1.0, 1.0, 1.0, 0.90))

	# Gentle slow-drifting ambient ember/ash motes
	if mode_glow_tex != null:
		for e in mode_embers:
			var ey: float = fposmod(float(e["y"]) - mode_anim_t * float(e["spd"]), 1.06) - 0.03
			var ex: float = float(e["x"]) + sin(mode_anim_t * 0.55 + float(e["ph"])) * float(e["sway"])
			var edge_fade: float = smoothstep(0.0, 0.14, ey) * smoothstep(1.02, 0.76, ey)
			var esz: float = float(e["sz"])
			var ea: float = float(e["a"]) * edge_fade * (0.72 + 0.28 * sin(mode_anim_t * 1.9 + float(e["ph"])))
			mode_canvas.draw_texture_rect(mode_glow_tex, Rect2(ex * vp.x - esz * 0.5, ey * vp.y - esz * 0.5, esz, esz), false, Color(1.0, 0.76, 0.42, ea))

	# Frameless Header with soft tapered brush-stroke flourishes
	var hdr_y: float = clampf(vp.y * 0.15, 86.0, 122.0)
	_draw_mode_text_centered(cx_all, hdr_y, "CHOOSE GAME MODE", 34, Color(0.98, 0.87, 0.56, 0.96), 0.72)
	_draw_mode_text_centered(cx_all, hdr_y + 29.0, "SELECT YOUR SURVIVAL CHALLENGE", 13, Color(0.84, 0.79, 0.70, 0.78), 0.48)
	_draw_brush_line_h(cx_all - 274.0, hdr_y - 10.0, 88.0, 4.2, Color(0.92, 0.76, 0.44, 0.44))
	_draw_brush_line_h(cx_all + 274.0, hdr_y - 10.0, 88.0, 4.2, Color(0.92, 0.76, 0.44, 0.44))

	# 3 open frameless columns separated by feather-faded vertical brush dividers
	var span_w: float = clampf(vp.x * 0.80, 760.0, 1060.0)
	var col_w: float = span_w / 3.0
	var x0: float = cx_all - span_w * 0.5
	var top_y: float = hdr_y + 72.0
	var bot_y: float = vp.y - 110.0
	mode_col_rects.clear()

	for i in range(MODE_CARDS.size()):
		var card: Dictionary = MODE_CARDS[i]
		var rx: float = x0 + float(i) * col_w
		var col_rect := Rect2(Vector2(rx + 12.0, top_y), Vector2(col_w - 24.0, bot_y - top_y))
		mode_col_rects.append(col_rect)
		var ccx: float = rx + col_w * 0.5
		var accent: Color = card["accent"] as Color
		var hover_b: float = mode_hover_blends[i] if i < mode_hover_blends.size() else (1.0 if i == mode_hover_idx else 0.0)
		var dim_other: float = 0.0
		if mode_hover_idx >= 0 and i != mode_hover_idx:
			dim_other = 0.22

		# Feathered vertical brush divider (softly fades into nothing at top & bottom!)
		if i > 0:
			_draw_brush_line_v(rx, top_y + 18.0, bot_y - 18.0, 4.4, Color(0.90, 0.76, 0.48, 0.36))

		# Wide silky radial column wash behind hovered column (zero banding!)
		if mode_glow_tex != null and hover_b > 0.01:
			var wash_rx: float = minf(col_w * 0.56, 178.0)
			var wash_ry: float = (bot_y - top_y) * 0.56
			var wctr := Vector2(ccx, (top_y + bot_y) * 0.46)
			mode_canvas.draw_texture_rect(mode_glow_tex, Rect2(wctr - Vector2(wash_rx, wash_ry), Vector2(wash_rx * 2.0, wash_ry * 2.0)), false, Color(accent.r, accent.g, accent.b, 0.11 * hover_b))

		# 1. Authentic PS1 stone-ring medallion sprite (nearest-neighbor pixel crispness + subtle hover lift)
		var lift_y: float = -5.0 * hover_b
		var emb_sz: float = lerpf(118.0, 132.0, hover_b)
		var emb_accent: Color = accent.lerp(Color(0.68, 0.62, 0.56), dim_other)
		_update_mode_emblem_sprite(Vector2(ccx, top_y + 82.0 + lift_y), emb_sz, i, emb_accent, hover_b, dim_other)

		# 2. Mode title & soft glowing difficulty pips
		var t_y: float = top_y + 180.0 + lift_y * 0.40
		var title_col: Color = emb_accent.lerp(Color(1.0, 0.96, 0.90), hover_b * 0.28)
		title_col.a = lerpf(0.90, 1.0, hover_b) - dim_other * 0.35
		_draw_mode_text_centered(ccx, t_y, String(card["title"]), 21, title_col, 0.58)

		var pips_n: int = int(card["pips"])
		var pip_y: float = t_y + 24.0
		for p_i in range(3):
			var px: float = ccx - 17.0 + float(p_i) * 17.0
			if p_i < pips_n:
				if mode_glow_tex != null:
					var pr: float = lerpf(9.5, 13.0, hover_b)
					mode_canvas.draw_texture_rect(mode_glow_tex, Rect2(px - pr, pip_y - pr, pr * 2.0, pr * 2.0), false, Color(emb_accent.r, emb_accent.g, emb_accent.b, lerpf(0.32, 0.58, hover_b)))
				mode_canvas.draw_circle(Vector2(px, pip_y), 4.0, Color(emb_accent.r, emb_accent.g, emb_accent.b, 0.92))
			else:
				mode_canvas.draw_circle(Vector2(px, pip_y), 3.6, Color(0.62, 0.56, 0.50, 0.22))
				mode_canvas.draw_arc(Vector2(px, pip_y), 3.8, 0.0, TAU, 24, Color(0.76, 0.70, 0.62, 0.36), 1.0, true)
		_draw_mode_text_centered(ccx, pip_y + 23.0, String(card["tag"]), 12, Color(emb_accent.r, emb_accent.g, emb_accent.b, lerpf(0.74, 0.94, hover_b)), 0.45)

		# 3. 3 airy concise bullets with soft glowing dot markers
		var by: float = pip_y + 58.0
		var bullets: Array = card["bullets"]
		for bi in range(bullets.size()):
			var btxt: String = String(bullets[bi])
			var bcol := Color(0.90, 0.85, 0.78, lerpf(0.78, 0.95, hover_b) - dim_other * 0.28)
			_draw_mode_text_centered(ccx, by + float(bi) * 28.0, btxt, 14, bcol, 0.42)

		# 4. Frameless soft-underlined action text
		var cta_y: float = bot_y - 34.0
		var cta_col: Color = emb_accent.lerp(Color(1.0, 0.97, 0.92), hover_b * 0.32)
		cta_col.a = lerpf(0.76, 0.98, hover_b) - dim_other * 0.30
		_draw_mode_text_centered(ccx, cta_y, String(card["cta"]), 16, cta_col, 0.52)
		var u_hw: float = lerpf(58.0, 96.0, hover_b)
		_draw_brush_line_h(ccx, cta_y + 10.0, u_hw, lerpf(3.2, 5.2, hover_b), Color(emb_accent.r, emb_accent.g, emb_accent.b, lerpf(0.36, 0.90, hover_b)))


func _start_new_game_with_mode(mode_id: String) -> void:
	in_mode_select = false
	mode_hover_idx = -1
	if mode_box != null:
		mode_box.visible = false
	if center_vb_ref != null:
		center_vb_ref.visible = true
	if main_box != null:
		main_box.visible = true
	_stop_title_flythrough()
	if is_title_mode and not has_started_once:
		has_started_once = true
		if game_flow != null:
			game_flow.set("game_mode", mode_id)
		if main != null and main.has_method("start_intro_trailer"):
			main.call("start_intro_trailer", "new_game")
		else:
			close_menu(true)
		return
	# Clean full world reset -> carries selected mode across reload -> plays intro -> drops into Mountain Cave!
	AudioManager.set_meta("pending_game_mode", mode_id)
	AudioManager.set_meta("play_intro_trailer_once", true)
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_reset_outposts_pressed() -> void:
	if game_flow != null and game_flow.has_method("reset_all_outposts"):
		close_menu(true)
		game_flow.call("reset_all_outposts")


func _on_watch_trailer_pressed() -> void:
	_stop_title_flythrough()
	if main != null and main.has_method("start_intro_trailer"):
		main.call("start_intro_trailer", "menu")


func _on_save_game_pressed() -> void:
	if save_game():
		status_lbl.text = "GAME SAVED"
		status_lbl.add_theme_color_override("font_color", Color(0.64, 0.98, 0.56))
	else:
		status_lbl.text = "SAVE FAILED"
		status_lbl.add_theme_color_override("font_color", Color(1.0, 0.42, 0.32))


func _on_options_pressed() -> void:
	in_options = true
	status_lbl.text = ""
	_sync_option_sliders()
	main_box.visible = false
	options_box.visible = true


func _on_options_back_pressed() -> void:
	in_options = false
	AudioManager.save_settings()
	options_box.visible = false
	main_box.visible = true


func _on_quit_pressed() -> void:
	AudioManager.save_settings()
	get_tree().quit()


# ==============================================================================
# FULL PERSISTENT SAVE / LOAD (user://primal_save.json)
# ==============================================================================

func save_game() -> bool:
	if player == null or main == null or game_flow == null:
		return false

	var captured_ids: Array[String] = []
	var outposts: Variant = game_flow.get("outposts")
	if outposts is Array:
		for op in outposts:
			if is_instance_valid(op) and op.has_method("is_captured") and bool(op.call("is_captured")):
				captured_ids.append(String(op.get("outpost_id")))

	var ppos: Vector3 = player.global_position
	var cp_pos: Vector3 = game_flow.get("active_checkpoint_pos")
	var inv_dict: Dictionary = (player.get("inv") as Dictionary).duplicate()

	var fog_arr: Array = []
	var fg_raw: Variant = game_flow.get("fog_stamps")
	if fg_raw is Array:
		for sv in fg_raw:
			var v3: Vector3 = sv as Vector3
			fog_arr.append([v3.x, v3.y, v3.z])

	var payload := {
		"version": 1,
		"player": {
			"pos": [ppos.x, ppos.y, ppos.z],
			"cam_yaw": float(player.get("cam_yaw")),
			"cam_pitch": float(player.get("cam_pitch")),
			"is_first_person": bool(player.get("is_first_person")),
			"hp": float(player.get("player_hp")),
			"max_hp": float(player.get("player_max_hp")),
			"armor": float(player.get("player_armor")),
			"max_armor": float(player.get("player_max_armor")),
			"armor_tier": int(player.get("armor_tier")),
			"pouch_level": int(player.get("pouch_level")),
			"knife_tier": int(player.get("knife_tier")),
			"spear_tier": int(player.get("spear_tier")),
			"has_heavy_club": bool(player.get("has_heavy_club")),
			"well_rested_timer": float(player.get("well_rested_timer")),
			"fire_spear_timer": float(player.get("fire_spear_timer")),
			"weapon_mode": int(player.get("weapon_mode")),
			"inv": inv_dict,
		},
		"world": {
			"time_of_day": float(main.get("time_of_day")),
			"cur_night_factor": float(main.get("cur_night_factor")),
			"tribe_hostile": bool(game_flow.get("tribe_hostile")),
			"cave_guards_killed": int(game_flow.get("cave_guards_killed")),
			"captured_outpost_ids": captured_ids,
			"totem_points": int(game_flow.get("totem_points")),
			"unlocked_perks": (game_flow.get("unlocked_perks") as Dictionary).duplicate(),
			"defeated_warlords": (game_flow.get("defeated_warlords") as Dictionary).duplicate(),
			"unlocked_warlord_buffs": (game_flow.get("unlocked_warlord_buffs") as Dictionary).duplicate(),
			"discovered_outposts": (game_flow.get("discovered_outposts") as Dictionary).duplicate(),
			"discovered_warlords": (game_flow.get("discovered_warlords") as Dictionary).duplicate(),
			"fog_stamps": fog_arr,
			"ghost_clears_count": int(game_flow.get("ghost_clears_count")),
			"power_naps_count": int(game_flow.get("power_naps_count")),
			"elder_kills_count": int(game_flow.get("elder_kills_count")),
			"game_mode": String(game_flow.get("game_mode")),
			"run_elapsed_seconds": float(game_flow.get("run_elapsed_seconds")),
			"headshot_kills": int(game_flow.get("headshot_kills")),
			"takedown_kills": int(game_flow.get("takedown_kills")),
			"deaths_count": int(game_flow.get("deaths_count")),
			"boss_defeated": bool(game_flow.get("boss_defeated")),
			"boss_wards_at_kill": int(game_flow.get("boss_wards_at_kill")),
			"outpost_reset_count": int(game_flow.get("outpost_reset_count")),
			"active_checkpoint_pos": [cp_pos.x, cp_pos.y, cp_pos.z],
			"active_checkpoint_name": String(game_flow.get("active_checkpoint_name")),
		},
	}

	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	return true


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH) or player == null or main == null or game_flow == null:
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var raw: String = f.get_as_text()
	f.close()

	var parsed: Variant = JSON.parse_string(raw)
	if not (parsed is Dictionary):
		return false
	var data: Dictionary = parsed

	# 1. Restore World & Time of Day
	var w: Dictionary = data.get("world", {})
	main.set("time_of_day", float(w.get("time_of_day", 8.5)))
	main.set("cur_night_factor", float(w.get("cur_night_factor", 0.0)))
	game_flow.set("prev_time_of_day", float(w.get("time_of_day", 8.5)))

	# 2. Restore Captured Outposts & Checkpoints
	var cap_list: Array = w.get("captured_outpost_ids", [])
	var outposts: Variant = game_flow.get("outposts")
	if outposts is Array:
		for op in outposts:
			if not is_instance_valid(op):
				continue
			var oid: String = String(op.get("outpost_id"))
			if cap_list.has(oid) and op.has_method("restore_captured_state"):
				op.call("restore_captured_state")

	# 3. Restore Tribe Hostile, Cave Guards & Tribal Totems
	var is_hostile: bool = bool(w.get("tribe_hostile", false))
	game_flow.set("tribe_hostile", is_hostile)
	game_flow.set("cave_guards_killed", int(w.get("cave_guards_killed", 2 if is_hostile else 0)))
	game_flow.set("totem_points", int(w.get("totem_points", 0)))
	game_flow.set("ghost_clears_count", int(w.get("ghost_clears_count", 0)))
	game_flow.set("power_naps_count", int(w.get("power_naps_count", 0)))
	game_flow.set("elder_kills_count", int(w.get("elder_kills_count", 0)))
	game_flow.set("game_mode", String(w.get("game_mode", "survivor")))
	game_flow.set("run_elapsed_seconds", float(w.get("run_elapsed_seconds", 0.0)))
	game_flow.set("headshot_kills", int(w.get("headshot_kills", 0)))
	game_flow.set("takedown_kills", int(w.get("takedown_kills", 0)))
	game_flow.set("deaths_count", int(w.get("deaths_count", 0)))
	game_flow.set("boss_defeated", bool(w.get("boss_defeated", false)))
	game_flow.set("boss_wards_at_kill", int(w.get("boss_wards_at_kill", 0)))
	game_flow.set("outpost_reset_count", int(w.get("outpost_reset_count", 0)))
	var saved_perks: Variant = w.get("unlocked_perks", {})
	if saved_perks is Dictionary:
		game_flow.set("unlocked_perks", (saved_perks as Dictionary).duplicate())
	else:
		game_flow.set("unlocked_perks", {})
	var saved_dw: Variant = w.get("defeated_warlords", {})
	game_flow.set("defeated_warlords", (saved_dw as Dictionary).duplicate() if saved_dw is Dictionary else {})
	var saved_wb: Variant = w.get("unlocked_warlord_buffs", {})
	game_flow.set("unlocked_warlord_buffs", (saved_wb as Dictionary).duplicate() if saved_wb is Dictionary else {})
	if game_flow.has_method("init_default_discovery"):
		game_flow.call("init_default_discovery")
	var saved_do: Variant = w.get("discovered_outposts", {})
	if saved_do is Dictionary:
		game_flow.set("discovered_outposts", (saved_do as Dictionary).duplicate())
	var saved_dwl: Variant = w.get("discovered_warlords", {})
	if saved_dwl is Dictionary:
		game_flow.set("discovered_warlords", (saved_dwl as Dictionary).duplicate())
	var saved_fog: Variant = w.get("fog_stamps", [])
	if saved_fog is Array and not (saved_fog as Array).is_empty():
		var restored_fog: Array[Vector3] = []
		for item in (saved_fog as Array):
			if item is Array and (item as Array).size() == 3:
				restored_fog.append(Vector3(float(item[0]), float(item[1]), float(item[2])))
		game_flow.set("fog_stamps", restored_fog)
	# Ensure captured outposts from older saves also reveal their camp & surrounding region!
	if outposts is Array:
		for op_r in outposts:
			if is_instance_valid(op_r) and op_r.has_method("is_captured") and bool(op_r.call("is_captured")):
				var oid_r: String = String(op_r.get("outpost_id"))
				if game_flow.has_method("discover_outpost"):
					game_flow.call("discover_outpost", oid_r, false)
				if game_flow.has_method("reveal_region_around"):
					var rpos: Vector3 = op_r.get("campfire_pos")
					if rpos == Vector3.ZERO:
						rpos = op_r.get("center_pos")
					game_flow.call("reveal_region_around", rpos, 265.0, false)
	if game_flow.has_method("_notify_world_map_fog_dirty"):
		game_flow.call("_notify_world_map_fog_dirty")
	if game_flow.has_method("sync_player_max_hp"):
		game_flow.call("sync_player_max_hp", false)
	if is_hostile:
		var cguards: Variant = game_flow.get("cave_guards")
		if cguards is Array:
			for g in cguards:
				if is_instance_valid(g):
					g.set_meta("is_dead", true)
					g.set("hp", 0.0)
					g.set("state", 9)
					(g as Node3D).visible = false
					g.set_physics_process(false)
					game_flow.call("unregister_enemy", g)

	var cp_arr: Array = w.get("active_checkpoint_pos", [])
	if cp_arr.size() == 3:
		var cp_v := Vector3(float(cp_arr[0]), float(cp_arr[1]), float(cp_arr[2]))
		game_flow.set("active_checkpoint_pos", cp_v)
		game_flow.set("active_checkpoint_name", String(w.get("active_checkpoint_name", "Mountain Cave")))
		player.set("spawn_point", cp_v)

	# 4. Restore Player Position, Stats, Armor, Pouch & Full Inventory
	var p: Dictionary = data.get("player", {})
	var pos_arr: Array = p.get("pos", [])
	if pos_arr.size() == 3:
		player.global_position = Vector3(float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2]))
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()

	player.set("cam_yaw", float(p.get("cam_yaw", float(player.get("cam_yaw")))))
	player.set("cam_pitch", float(p.get("cam_pitch", 0.0)))
	player.set("is_first_person", bool(p.get("is_first_person", true)))
	player.set("is_dead", false)
	player.set("player_max_hp", float(p.get("max_hp", 100.0)))
	player.set("player_hp", clampf(float(p.get("hp", 100.0)), 1.0, float(p.get("max_hp", 100.0))))
	player.set("player_max_armor", float(p.get("max_armor", 0.0)))
	player.set("player_armor", float(p.get("armor", 0.0)))
	player.set("armor_tier", int(p.get("armor_tier", 0)))
	player.set("pouch_level", clampi(int(p.get("pouch_level", 0)), 0, 3))
	player.set("knife_tier", clampi(int(p.get("knife_tier", 0)), 0, 1))
	player.set("spear_tier", clampi(int(p.get("spear_tier", 0)), 0, 1))
	player.set("has_heavy_club", bool(p.get("has_heavy_club", false)))
	player.set("well_rested_timer", maxf(0.0, float(p.get("well_rested_timer", 0.0))))
	player.set("fire_spear_timer", maxf(0.0, float(p.get("fire_spear_timer", 0.0))))

	var saved_inv: Variant = p.get("inv", {})
	if saved_inv is Dictionary:
		var cur_inv: Dictionary = player.get("inv")
		for k in saved_inv.keys():
			cur_inv[String(k)] = int(saved_inv[k])

	player.set("weapon_mode", int(p.get("weapon_mode", 1)))
	player.call("_apply_cam_rotation")
	player.call("_apply_perspective")
	player.call("ensure_armed_after_respawn")

	# Clear wildlife hostility so loading never spawns instant cheap aggro
	var wd: Node = main.get("wildlife_director")
	if wd != null and wd.has_method("reset_player_hostility"):
		wd.call("reset_player_hostility")
	game_flow.set("combat_linger_timer", 0.0)
	if game_flow.has_method("_update_objective_hud"):
		game_flow.call("_update_objective_hud")
	return true
