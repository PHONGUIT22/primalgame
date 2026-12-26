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
var main_box: VBoxContainer = null
var options_box: VBoxContainer = null
var title_lbl: Label = null
var subtitle_lbl: Label = null
var status_lbl: Label = null

var btn_continue: Button = null
var btn_new_game: Button = null
var btn_save_game: Button = null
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

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.03, 0.025, 0.02, 0.64)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(dim)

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

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 18)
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

	btn_watch_trailer = _make_menu_button("WATCH TRAILER", _on_watch_trailer_pressed, 24)
	main_box.add_child(btn_watch_trailer)

	btn_options = _make_menu_button("OPTIONS", _on_options_pressed, 26)
	main_box.add_child(btn_options)

	btn_quit = _make_menu_button("QUIT", _on_quit_pressed, 24)
	main_box.add_child(btn_quit)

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
	status_lbl.text = ""

	if root_ctrl != null:
		root_ctrl.visible = true
	if main_box != null:
		main_box.visible = true
	if options_box != null:
		options_box.visible = false
	if hud_canvas != null:
		hud_canvas.visible = false

	title_lbl.text = "PRIMAL SLACKER" if title_mode else "PAUSED"
	subtitle_lbl.text = "EXILED FOR NAPPING" if title_mode else "ESC  RESUME"

	var can_save: bool = (not title_mode) and has_started_once and player != null and not bool(player.get("is_dead"))
	btn_save_game.disabled = not can_save
	btn_save_game.text = "SAVE GAME" if can_save else "SAVE GAME"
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

	if player != null:
		player.set("is_aiming", false)
		player.set("mouse_locked", false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = true
	AudioManager.set_music_state("explore")


func close_menu(lock_mouse: bool = true) -> void:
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
		if game_flow != null and game_flow.has_method("is_resting") and bool(game_flow.call("is_resting")):
			return
		open_menu(false)
		get_viewport().set_input_as_handled()
		return

	# Menu is open: Options -> Back; Pause Menu -> Resume; Title Menu -> stay on Title
	if in_options:
		_on_options_back_pressed()
		get_viewport().set_input_as_handled()
	elif not is_title_mode:
		close_menu(true)
		get_viewport().set_input_as_handled()


# ==============================================================================
# BUTTON HANDLERS
# ==============================================================================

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
	if is_title_mode and not has_started_once:
		has_started_once = true
		if main != null and main.has_method("start_intro_trailer"):
			main.call("start_intro_trailer", "new_game")
		else:
			close_menu(true)
		return
	# Clean full world reset -> plays cinematic intro trailer -> drops directly into Mountain Cave!
	AudioManager.set_meta("play_intro_trailer_once", true)
	get_tree().paused = false
	get_tree().reload_current_scene()


func _on_watch_trailer_pressed() -> void:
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
			"weapon_mode": int(player.get("weapon_mode")),
			"inv": inv_dict,
		},
		"world": {
			"time_of_day": float(main.get("time_of_day")),
			"cur_night_factor": float(main.get("cur_night_factor")),
			"tribe_hostile": bool(game_flow.get("tribe_hostile")),
			"cave_guards_killed": int(game_flow.get("cave_guards_killed")),
			"captured_outpost_ids": captured_ids,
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

	# 3. Restore Tribe Hostile & Cave Guards
	var is_hostile: bool = bool(w.get("tribe_hostile", false))
	game_flow.set("tribe_hostile", is_hostile)
	game_flow.set("cave_guards_killed", int(w.get("cave_guards_killed", 2 if is_hostile else 0)))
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
