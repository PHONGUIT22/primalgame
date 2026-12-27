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
var main_box: VBoxContainer = null
var options_box: VBoxContainer = null
var mode_box: VBoxContainer = null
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

	# --- NEW GAME DIFFICULTY MODE SUBMENU ---
	mode_box = VBoxContainer.new()
	mode_box.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_box.add_theme_constant_override("separation", 10)
	mode_box.visible = false
	center_vb.add_child(mode_box)

	var m_hdr := Label.new()
	m_hdr.text = "CHOOSE GAME MODE"
	m_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_label(m_hdr, 24, Color(1.0, 0.88, 0.48), 5)
	mode_box.add_child(m_hdr)

	var make_mode_entry := func(label_txt: String, desc_txt: String, col: Color, mode_id: String) -> void:
		var b := _make_menu_button(label_txt, _start_new_game_with_mode.bind(mode_id), 23)
		b.add_theme_color_override("font_color", col)
		mode_box.add_child(b)
		var d := Label.new()
		d.text = desc_txt
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_style_label(d, 13, Color(0.84, 0.80, 0.72), 3)
		mode_box.add_child(d)

	make_mode_entry.call("SURVIVOR  (STANDARD)", "Balanced prehistoric survival · Full minimap radar", Color(0.96, 0.92, 0.82), "survivor")
	make_mode_entry.call("PRIMAL HARDCORE", "+35% enemy damage · Sharper vision · No red enemy radar", Color(1.0, 0.66, 0.34), "hardcore")
	make_mode_entry.call("IRONMAN SLACKER  (1 LIFE)", "Hardcore rules + PERMADEATH · Death erases your save!", Color(1.0, 0.38, 0.30), "ironman")

	var btn_mode_back := _make_menu_button("BACK", _on_mode_back_pressed, 22)
	mode_box.add_child(btn_mode_back)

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
	status_lbl.text = ""
	if main_box != null:
		main_box.visible = false
	if mode_box != null:
		mode_box.visible = true


func _on_mode_back_pressed() -> void:
	in_mode_select = false
	if mode_box != null:
		mode_box.visible = false
	if main_box != null:
		main_box.visible = true


func _start_new_game_with_mode(mode_id: String) -> void:
	in_mode_select = false
	if mode_box != null:
		mode_box.visible = false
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
