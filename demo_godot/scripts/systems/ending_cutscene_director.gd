extends Node

# ==============================================================================
# PRIMAL SLACKER — POST-BOSS ENDING CUTSCENE ("THE REVELATION")
# After defeating Final Boss Kravn:
#   0.0 - 0.8s : Aftermath pause, letterbox glides in, camera looks up at sky
#   0.8 - 5.3s : Heavenly light beam opens above the Ice Cave basin; a torn
#                sheet of ruled notebook paper flutters gracefully down from
#                the sky with realistic leaf-fall sway & dynamic curl
#   5.3 - 6.0s : Outstretched PS1 caveman hand rises & catches the falling sheet
#   6.0 - 7.5s : Hand brings the caught paper close & faces it to the camera
#   7.5s+      : Crisp close-up reveal of handwritten "e=mc2" + subtle comedic
#                glint + "THE END · PRESS SPACE TO CONTINUE" (zero [] or ()!)
# ==============================================================================

signal cutscene_finished()

const AUTO_END_TIME := 22.0
const CATCH_TIME := 5.35
const HOLD_REVEAL_TIME := 7.45

var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null
var hud_canvas: CanvasLayer = null

var playing: bool = false
var elapsed: float = 0.0
var cues_fired: Dictionary = {}
var boss_defeat_played: bool = false

# Saved pre-cutscene state
var saved_camera: Camera3D = null
var saved_fp_rig_vis: bool = true
var saved_player_vis: bool = true
var saved_player_proc: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var saved_wf_proc: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var saved_gf_proc: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var saved_pd_proc: Node.ProcessMode = Node.PROCESS_MODE_INHERIT
var saved_mouse_locked: bool = true

# Cutscene 3D stage
var stage_root: Node3D = null
var cam: Camera3D = null
var anchor_pos: Vector3 = Vector3(-110.5, 48.6, -393.5)
var look_dir_xz: Vector3 = Vector3(0.45, 0.0, 0.89).normalized()

var beam_mesh: MeshInstance3D = null
var beam_mat: ShaderMaterial = null
var motes: CPUParticles3D = null
var paper_light: OmniLight3D = null
var hand_light: OmniLight3D = null

var paper_vp: SubViewport = null
var paper_front_tex: Texture2D = null
var paper_back_tex: ImageTexture = null
var paper_root: Node3D = null
var paper_front_mi: MeshInstance3D = null
var paper_back_mi: MeshInstance3D = null
var paper_front_arr: ArrayMesh = null
var paper_back_arr: ArrayMesh = null
var paper_glint: MeshInstance3D = null
var paper_caught: bool = false
var paper_hold_origin: Vector3 = Vector3.ZERO
var paper_hold_basis: Basis = Basis.IDENTITY

# PS1 Caveman arm + catching hand (camera-space)
var arm_root: Node3D = null
var hand_pivot: Node3D = null
var finger_pivots: Array[Node3D] = []
var thumb_pivot: Node3D = null

# Cinematic overlay (letterbox + fade + clean Special Elite prompt)
var overlay_layer: CanvasLayer = null
var bar_top: ColorRect = null
var bar_bottom: ColorRect = null
var fade_rect: ColorRect = null
var end_title_lbl: Label = null
var end_prompt_lbl: Label = null
var ui_font: Font = null

# Procedural WAV audio (no missing files!)
var sfx_player: AudioStreamPlayer = null
var wav_chime: AudioStreamWAV = null
var wav_rustle: AudioStreamWAV = null
var wav_ding: AudioStreamWAV = null


func setup(p_main: Node3D, p_player: CharacterBody3D, p_flow: Node, p_hud: CanvasLayer) -> void:
	main = p_main
	player = p_player
	game_flow = p_flow
	hud_canvas = p_hud
	name = "EndingCutsceneDirector"
	process_mode = Node.PROCESS_MODE_ALWAYS
	if ResourceLoader.exists("res://assets/ui/fonts/SpecialElite-Regular.ttf"):
		ui_font = load("res://assets/ui/fonts/SpecialElite-Regular.ttf") as Font
	if ui_font == null:
		ui_font = ThemeDB.fallback_font
	_build_overlay()
	_build_procedural_audio()


func is_playing() -> bool:
	return playing


func has_played() -> bool:
	return boss_defeat_played


# ==============================================================================
# OVERLAY & PROCEDURAL AUDIO
# ==============================================================================

func _build_overlay() -> void:
	overlay_layer = CanvasLayer.new()
	overlay_layer.name = "EndingCutsceneOverlay"
	overlay_layer.layer = 34
	overlay_layer.visible = false
	add_child(overlay_layer)

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_layer.add_child(root)

	bar_top = ColorRect.new()
	bar_top.color = Color(0.0, 0.0, 0.0, 1.0)
	bar_top.anchor_left = 0.0
	bar_top.anchor_right = 1.0
	bar_top.anchor_top = 0.0
	bar_top.anchor_bottom = 0.115
	bar_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_top)

	bar_bottom = ColorRect.new()
	bar_bottom.color = Color(0.0, 0.0, 0.0, 1.0)
	bar_bottom.anchor_left = 0.0
	bar_bottom.anchor_right = 1.0
	bar_bottom.anchor_top = 0.885
	bar_bottom.anchor_bottom = 1.0
	bar_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bar_bottom)

	fade_rect = ColorRect.new()
	fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fade_rect)

	end_title_lbl = Label.new()
	end_title_lbl.text = "PRIMAL SLACKER"
	end_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_title_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	end_title_lbl.offset_left = -260.0
	end_title_lbl.offset_right = 260.0
	end_title_lbl.offset_top = 22.0
	end_title_lbl.offset_bottom = 66.0
	end_title_lbl.add_theme_font_override("font", ui_font)
	end_title_lbl.add_theme_font_size_override("font_size", 28)
	end_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56, 1.0))
	end_title_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
	end_title_lbl.add_theme_constant_override("outline_size", 5)
	end_title_lbl.modulate.a = 0.0
	end_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(end_title_lbl)

	end_prompt_lbl = Label.new()
	end_prompt_lbl.text = "THE END · PRESS SPACE TO CONTINUE"
	end_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_prompt_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	end_prompt_lbl.offset_left = -280.0
	end_prompt_lbl.offset_right = 280.0
	end_prompt_lbl.offset_top = -52.0
	end_prompt_lbl.offset_bottom = -18.0
	end_prompt_lbl.add_theme_font_override("font", ui_font)
	end_prompt_lbl.add_theme_font_size_override("font_size", 16)
	end_prompt_lbl.add_theme_color_override("font_color", Color(0.92, 0.87, 0.72, 1.0))
	end_prompt_lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
	end_prompt_lbl.add_theme_constant_override("outline_size", 4)
	end_prompt_lbl.modulate.a = 0.0
	end_prompt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(end_prompt_lbl)


func _build_procedural_audio() -> void:
	sfx_player = AudioStreamPlayer.new()
	sfx_player.name = "EndingSfx"
	sfx_player.bus = &"SFX_2D" if AudioServer.get_bus_index("SFX_2D") >= 0 else &"Master"
	sfx_player.volume_db = -3.0
	add_child(sfx_player)

	wav_chime = _synth_chord([440.0, 554.37, 659.25, 880.0], 2.8, 0.14, 0.25)
	wav_rustle = _synth_paper_rustle(0.38, 0.26)
	wav_ding = _synth_chord([1046.5, 1318.5, 1567.98], 1.6, 0.16, 0.015)


func _synth_chord(freqs: Array, dur: float, amp: float, attack_s: float) -> AudioStreamWAV:
	var sr: int = 22050
	var count: int = int(dur * float(sr))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in range(count):
		var t: float = float(i) / float(sr)
		var env: float = minf(1.0, t / maxf(attack_s, 0.004)) * exp(-t * (1.8 / maxf(dur * 0.45, 0.2)))
		var s: float = 0.0
		for f_i in range(freqs.size()):
			var freq: float = float(freqs[f_i])
			s += sin(TAU * freq * t) * (1.0 / float(f_i + 1))
			s += sin(TAU * (freq * 2.0) * t) * 0.18 * exp(-t * 3.2)
		var v: int = clampi(int(s * env * amp * 32767.0), -32767, 32767)
		pcm[i * 2] = v & 0xFF
		pcm[i * 2 + 1] = (v >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = sr
	w.stereo = false
	w.data = pcm
	return w


func _synth_paper_rustle(dur: float, amp: float) -> AudioStreamWAV:
	var sr: int = 22050
	var count: int = int(dur * float(sr))
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1905
	var lp: float = 0.0
	var prev: float = 0.0
	for i in range(count):
		var t: float = float(i) / float(sr)
		var u: float = t / dur
		var env: float = sin(u * PI) * (1.0 - 0.35 * u)
		var n: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.34)
		var hp: float = lp - prev * 0.72
		prev = lp
		var v: int = clampi(int(hp * env * amp * 32767.0), -32767, 32767)
		pcm[i * 2] = v & 0xFF
		pcm[i * 2 + 1] = (v >> 8) & 0xFF
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = sr
	w.stereo = false
	w.data = pcm
	return w


func _play_wav(w: AudioStreamWAV, vol_db: float = -3.0) -> void:
	if sfx_player != null and w != null:
		sfx_player.stream = w
		sfx_player.volume_db = vol_db
		sfx_player.play()


# ==============================================================================
# PROCEDURAL TORN NOTEBOOK PAPER ("e=mc2") + SUBDIVIDED CURLING MESH
# ==============================================================================

func _build_paper_textures() -> void:
	const PW := 512
	const PH := 640
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	var front_buf := PackedByteArray()
	front_buf.resize(PW * PH * 4)
	var back_buf := PackedByteArray()
	back_buf.resize(PW * PH * 4)

	for y in range(PH):
		var v: float = float(y) / float(PH - 1)
		for x in range(PW):
			var u: float = float(x) / float(PW - 1)
			# Soft organic torn paper edge silhouette around all 4 sides
			var edge_n_l: float = 0.025 + 0.018 * sin(v * 23.0 + 0.7) + 0.010 * cos(v * 57.0)
			var edge_n_r: float = 0.025 + 0.018 * cos(v * 21.0 + 1.4) + 0.010 * sin(v * 63.0)
			var edge_n_t: float = 0.022 + 0.015 * sin(u * 27.0 + 0.4) + 0.008 * cos(u * 61.0)
			var edge_n_b: float = 0.028 + 0.020 * cos(u * 19.0 + 2.1) + 0.010 * sin(u * 53.0)
			# Missing little corner tear at top-right for character!
			var corner_tear: float = 0.0
			if u > 0.86 and v < 0.12:
				corner_tear = maxf(0.0, (u - 0.86) + (0.12 - v) - 0.14)
			var inside: bool = (u > edge_n_l and u < (1.0 - edge_n_r) and v > edge_n_t and v < (1.0 - edge_n_b) and corner_tear <= 0.0)
			var idx: int = (y * PW + x) * 4
			if not inside:
				front_buf[idx] = 0; front_buf[idx + 1] = 0; front_buf[idx + 2] = 0; front_buf[idx + 3] = 0
				back_buf[idx] = 0; back_buf[idx + 1] = 0; back_buf[idx + 2] = 0; back_buf[idx + 3] = 0
				continue

			# Aged cream notebook stock + grain + subtle darker border aging
			var grain: float = (rng.randf() - 0.5) * 0.045
			var edge_d: float = minf(minf(u - edge_n_l, 1.0 - edge_n_r - u), minf(v - edge_n_t, 1.0 - edge_n_b - v))
			var scorch: float = lerpf(0.86, 1.0, clampf(edge_d / 0.085, 0.0, 1.0))

			# Horizontal & vertical fold creases (looks like folded paper dropped from heaven!)
			var crease_h: float = 1.0 - exp(-pow((v - 0.50) * 58.0, 2.0)) * 0.13
			var crease_v: float = 1.0 - exp(-pow((u - 0.50) * 62.0, 2.0)) * 0.08
			var fold_shade: float = scorch * crease_h * crease_v

			var r_b: float = (0.915 + grain) * fold_shade
			var g_b: float = (0.865 + grain) * fold_shade
			var b_b: float = (0.740 + grain) * fold_shade

			# Back side is clean aged parchment
			back_buf[idx] = int(clampf(r_b * 0.95, 0.0, 1.0) * 255.0)
			back_buf[idx + 1] = int(clampf(g_b * 0.93, 0.0, 1.0) * 255.0)
			back_buf[idx + 2] = int(clampf(b_b * 0.89, 0.0, 1.0) * 255.0)
			back_buf[idx + 3] = 255

			# Front side gets unmistakable blue ruled notebook lines + red left margin line!
			var r_f: float = r_b
			var g_f: float = g_b
			var b_f: float = b_b
			if y > 72 and y < PH - 42:
				var lm: int = (y - 72) % 38
				if lm == 0 or lm == 1 or lm == 2:
					r_f = lerpf(r_f, 0.30, 0.46)
					g_f = lerpf(g_f, 0.48, 0.46)
					b_f = lerpf(b_f, 0.82, 0.46)
			if x >= 66 and x <= 69:
				r_f = lerpf(r_f, 0.80, 0.56)
				g_f = lerpf(g_f, 0.22, 0.56)
				b_f = lerpf(b_f, 0.22, 0.56)

			front_buf[idx] = int(clampf(r_f, 0.0, 1.0) * 255.0)
			front_buf[idx + 1] = int(clampf(g_f, 0.0, 1.0) * 255.0)
			front_buf[idx + 2] = int(clampf(b_f, 0.0, 1.0) * 255.0)
			front_buf[idx + 3] = 255

	var front_img := Image.create_from_data(PW, PH, false, Image.FORMAT_RGBA8, front_buf)
	var back_img := Image.create_from_data(PW, PH, false, Image.FORMAT_RGBA8, back_buf)
	var base_front_tex := ImageTexture.create_from_image(front_img)
	paper_back_tex = ImageTexture.create_from_image(back_img)

	# Composite razor-sharp ink "e=mc2" onto front paper via a dedicated SubViewport!
	paper_vp = SubViewport.new()
	paper_vp.name = "PaperTextViewport"
	paper_vp.size = Vector2i(PW, PH)
	paper_vp.transparent_bg = true
	paper_vp.disable_3d = true
	paper_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	stage_root.add_child(paper_vp)

	var bg_tex := TextureRect.new()
	bg_tex.texture = base_front_tex
	bg_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	paper_vp.add_child(bg_tex)

	var draw_ink := Control.new()
	draw_ink.set_anchors_preset(Control.PRESET_FULL_RECT)
	draw_ink.draw.connect(func() -> void:
		var f_main: Font = ui_font if ui_font != null else ThemeDB.fallback_font
		# Crisp dark fountain-pen ink "e=mc2" (matches user's exact request!)
		var ink := Color(0.05, 0.04, 0.07, 1.0)
		var ink_bleed := Color(0.14, 0.11, 0.12, 0.36)
		var fsize: int = 112
		var txt: String = "e=mc2"
		var sz: Vector2 = f_main.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
		var draw_p := Vector2((float(PW) - sz.x) * 0.5 + 14.0, float(PH) * 0.52)
		draw_ink.draw_set_transform(Vector2(float(PW) * 0.5, float(PH) * 0.5), deg_to_rad(-4.5), Vector2.ONE)
		var rel_p: Vector2 = draw_p - Vector2(float(PW) * 0.5, float(PH) * 0.5)
		draw_ink.draw_string(f_main, rel_p + Vector2(2.2, 2.2), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, ink_bleed)
		draw_ink.draw_string(f_main, rel_p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, ink)
		# Crisp hand-drawn double underline swoosh beneath e=mc2
		var uy: float = rel_p.y + 24.0
		draw_ink.draw_polyline(PackedVector2Array([
			Vector2(rel_p.x + 8.0, uy + 4.0),
			Vector2(rel_p.x + sz.x * 0.45, uy - 2.0),
			Vector2(rel_p.x + sz.x - 4.0, uy + 1.0),
		]), Color(0.06, 0.05, 0.08, 0.96), 6.0, true)
		draw_ink.draw_polyline(PackedVector2Array([
			Vector2(rel_p.x + 36.0, uy + 18.0),
			Vector2(rel_p.x + sz.x * 0.62, uy + 13.0),
			Vector2(rel_p.x + sz.x - 28.0, uy + 15.0),
		]), Color(0.08, 0.07, 0.10, 0.78), 3.6, true)
		draw_ink.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	)
	paper_vp.add_child(draw_ink)
	draw_ink.queue_redraw()
	paper_front_tex = paper_vp.get_texture()


func _rebuild_paper_meshes(curl_amp: float, flutter_ph: float) -> void:
	const COLS := 6
	const ROWS := 8
	const W := 0.215
	const H := 0.268

	var st_f := SurfaceTool.new()
	var st_b := SurfaceTool.new()
	st_f.begin(Mesh.PRIMITIVE_TRIANGLES)
	st_b.begin(Mesh.PRIMITIVE_TRIANGLES)

	var grid_p: Array[Vector3] = []
	var grid_uv: Array[Vector2] = []
	for r in range(ROWS + 1):
		var v: float = float(r) / float(ROWS)
		var y: float = (0.5 - v) * H
		for c in range(COLS + 1):
			var u: float = float(c) / float(COLS)
			var x: float = (u - 0.5) * W
			var z: float = sin(v * PI * 1.15 + flutter_ph) * curl_amp * 0.72 + cos(u * PI - 0.2) * curl_amp * 0.55
			grid_p.append(Vector3(x, y, z))
			grid_uv.append(Vector2(u, v))

	for r in range(ROWS):
		for c in range(COLS):
			var i00: int = r * (COLS + 1) + c
			var i10: int = i00 + 1
			var i01: int = i00 + (COLS + 1)
			var i11: int = i01 + 1
			# Front face (+Z normal)
			st_f.set_uv(grid_uv[i00]); st_f.add_vertex(grid_p[i00])
			st_f.set_uv(grid_uv[i10]); st_f.add_vertex(grid_p[i10])
			st_f.set_uv(grid_uv[i11]); st_f.add_vertex(grid_p[i11])
			st_f.set_uv(grid_uv[i00]); st_f.add_vertex(grid_p[i00])
			st_f.set_uv(grid_uv[i11]); st_f.add_vertex(grid_p[i11])
			st_f.set_uv(grid_uv[i01]); st_f.add_vertex(grid_p[i01])
			# Back face (-Z normal, flipped U so edges align!)
			var offset_b := Vector3(0.0, 0.0, -0.0012)
			st_b.set_uv(Vector2(1.0 - grid_uv[i00].x, grid_uv[i00].y)); st_b.add_vertex(grid_p[i00] + offset_b)
			st_b.set_uv(Vector2(1.0 - grid_uv[i11].x, grid_uv[i11].y)); st_b.add_vertex(grid_p[i11] + offset_b)
			st_b.set_uv(Vector2(1.0 - grid_uv[i10].x, grid_uv[i10].y)); st_b.add_vertex(grid_p[i10] + offset_b)
			st_b.set_uv(Vector2(1.0 - grid_uv[i00].x, grid_uv[i00].y)); st_b.add_vertex(grid_p[i00] + offset_b)
			st_b.set_uv(Vector2(1.0 - grid_uv[i01].x, grid_uv[i01].y)); st_b.add_vertex(grid_p[i01] + offset_b)
			st_b.set_uv(Vector2(1.0 - grid_uv[i11].x, grid_uv[i11].y)); st_b.add_vertex(grid_p[i11] + offset_b)

	st_f.generate_normals()
	st_b.generate_normals()
	paper_front_arr = st_f.commit()
	paper_back_arr = st_b.commit()
	if paper_front_mi != null:
		paper_front_mi.mesh = paper_front_arr
	if paper_back_mi != null:
		paper_back_mi.mesh = paper_back_arr


# ==============================================================================
# PS1 FACETED CAVEMAN HAND & FOREARM (MATCHES caveman_player.gd EXACTLY!)
# ==============================================================================

func _build_caveman_arm(parent: Node3D) -> void:
	arm_root = Node3D.new()
	arm_root.name = "CatchingCavemanArm"
	parent.add_child(arm_root)

	var skin_mat := StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.62, 0.37, 0.22)
	skin_mat.roughness = 0.96
	skin_mat.metallic = 0.0

	var leather_mat := StandardMaterial3D.new()
	leather_mat.albedo_color = Color(0.28, 0.16, 0.09)
	leather_mat.roughness = 0.92

	# Seamless PS1 faceted forearm extending cleanly straight backward from the wrist cuff!
	var arm_mi := MeshInstance3D.new()
	var arm_cyl := CylinderMesh.new()
	arm_cyl.top_radius = 0.036
	arm_cyl.bottom_radius = 0.054
	arm_cyl.height = 0.52
	arm_cyl.radial_segments = 6
	arm_mi.mesh = arm_cyl
	arm_mi.material_override = skin_mat
	arm_mi.position = Vector3(0.0, 0.0, 0.255)
	arm_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	arm_root.add_child(arm_mi)

	var cuff_mi := MeshInstance3D.new()
	var cuff_cyl := CylinderMesh.new()
	cuff_cyl.top_radius = 0.044
	cuff_cyl.bottom_radius = 0.049
	cuff_cyl.height = 0.072
	cuff_cyl.radial_segments = 6
	cuff_mi.mesh = cuff_cyl
	cuff_mi.material_override = leather_mat
	cuff_mi.position = Vector3(0.0, 0.0, 0.042)
	cuff_mi.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	arm_root.add_child(cuff_mi)

	hand_pivot = Node3D.new()
	hand_pivot.name = "PalmPivot"
	arm_root.add_child(hand_pivot)

	var palm_mi := MeshInstance3D.new()
	var palm_box := BoxMesh.new()
	palm_box.size = Vector3(0.086, 0.026, 0.094)
	palm_mi.mesh = palm_box
	palm_mi.material_override = skin_mat
	palm_mi.position = Vector3(0.0, 0.0, -0.042)
	hand_pivot.add_child(palm_mi)

	finger_pivots.clear()
	var f_xs := [-0.030, -0.010, 0.011, 0.030]
	var f_lens := [0.062, 0.074, 0.068, 0.054]
	for i in range(4):
		var fp := Node3D.new()
		fp.position = Vector3(f_xs[i], 0.0, -0.084)
		hand_pivot.add_child(fp)
		var f_mi := MeshInstance3D.new()
		var f_box := BoxMesh.new()
		f_box.size = Vector3(0.016, 0.016, f_lens[i])
		f_mi.mesh = f_box
		f_mi.material_override = skin_mat
		f_mi.position = Vector3(0.0, 0.0, -f_lens[i] * 0.5)
		fp.add_child(f_mi)
		finger_pivots.append(fp)

	# Thumb anchored tightly inside the palm edge (zero gap!)
	thumb_pivot = Node3D.new()
	thumb_pivot.position = Vector3(-0.038, 0.002, -0.032)
	thumb_pivot.rotation_degrees = Vector3(0.0, 32.0, 0.0)
	hand_pivot.add_child(thumb_pivot)
	var t_mi := MeshInstance3D.new()
	var t_box := BoxMesh.new()
	t_box.size = Vector3(0.018, 0.018, 0.058)
	t_mi.mesh = t_box
	t_mi.material_override = skin_mat
	t_mi.position = Vector3(0.0, 0.0, -0.025)
	thumb_pivot.add_child(t_mi)


# ==============================================================================
# STAGE SETUP, START & CLEAN EXIT
# ==============================================================================

func start_cutscene(boss_pos: Vector3 = Vector3.ZERO) -> void:
	if playing or boss_defeat_played:
		return
	boss_defeat_played = true
	playing = true
	elapsed = 0.0
	paper_caught = false
	cues_fired.clear()

	# Always stage outside under the REAL open sky of the snowy Glacier Valley mouth
	# whenever the player is inside the domed Ice Cave (so the paper truly falls from the SKY!)
	var open_sky_anchor := Vector3(19.0, 29.8, -257.0)
	var use_open_sky: bool = true
	if player != null and is_instance_valid(player):
		var ppos: Vector3 = player.global_position
		# Check directly overhead with a physics raycast for any Ice Cave roof/overhang
		var sp := player.get_world_3d().direct_space_state
		var rq := PhysicsRayQueryParameters3D.create(ppos + Vector3(0.0, 1.8, 0.0), ppos + Vector3(0.0, 38.0, 0.0))
		rq.exclude = [player.get_rid()]
		var hit: Dictionary = sp.intersect_ray(rq)
		if hit.is_empty():
			use_open_sky = false
			anchor_pos = ppos
			if boss_pos != Vector3.ZERO:
				var to_b := Vector3(boss_pos.x - anchor_pos.x, 0.0, boss_pos.z - anchor_pos.z)
				if to_b.length_squared() > 0.5:
					look_dir_xz = to_b.normalized()
	if use_open_sky:
		var gy_sky: float = float(main.call("_ground_height_at", open_sky_anchor.x, open_sky_anchor.z, 29.8)) if (main != null and main.has_method("_ground_height_at")) else 29.8
		anchor_pos = Vector3(open_sky_anchor.x, gy_sky, open_sky_anchor.z)
		# Look toward snowy northern alpine sky & Ice Cave archway!
		look_dir_xz = Vector3(-0.34, 0.0, -0.94).normalized()

	# Save & suspend gameplay cleanly
	saved_camera = get_viewport().get_camera_3d()
	if player != null:
		saved_player_vis = player.visible
		saved_player_proc = player.process_mode
		saved_mouse_locked = bool(player.get("mouse_locked"))
		var fp_r: Variant = player.get("fp_rig")
		if fp_r is Node3D:
			saved_fp_rig_vis = (fp_r as Node3D).visible
			(fp_r as Node3D).visible = false
		player.set("is_aiming", false)
		player.set("mouse_locked", false)
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
	if main != null:
		var wd: Node = main.get("wildlife_director")
		if wd != null:
			saved_wf_proc = wd.process_mode
			wd.process_mode = Node.PROCESS_MODE_DISABLED
		var pd: Node = main.get("population_director")
		if pd != null:
			saved_pd_proc = pd.process_mode
			pd.process_mode = Node.PROCESS_MODE_DISABLED
	if game_flow != null:
		saved_gf_proc = game_flow.process_mode
		game_flow.process_mode = Node.PROCESS_MODE_DISABLED
	if hud_canvas != null:
		hud_canvas.visible = false
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	AudioManager.set_music_state("explore")

	_build_stage()
	if overlay_layer != null:
		overlay_layer.visible = true
	if fade_rect != null:
		fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	if end_title_lbl != null:
		end_title_lbl.modulate.a = 0.0
	if end_prompt_lbl != null:
		end_prompt_lbl.modulate.a = 0.0
	_update_frame(0.0)


func _build_stage() -> void:
	if stage_root != null and is_instance_valid(stage_root):
		stage_root.queue_free()
	stage_root = Node3D.new()
	stage_root.name = "EndingCutsceneStage"
	main.add_child(stage_root)

	# Dedicated cinematic camera perched at eye height looking along Ice Cave basin sky
	cam = Camera3D.new()
	cam.name = "EndingCamera"
	cam.fov = 56.0
	cam.near = 0.05
	cam.far = 900.0
	stage_root.add_child(cam)
	cam.global_position = anchor_pos + Vector3(0.0, 1.62, 0.0)
	cam.look_at(cam.global_position + look_dir_xz * 10.0 + Vector3(0.0, 0.4, 0.0), Vector3.UP)
	cam.make_current()

	# Warm heavenly sunbeam shaft descending straight from the open sky onto the player!
	var beam_pos: Vector3 = cam.global_position + look_dir_xz * 1.45 + Vector3(0.0, 8.2, 0.0)
	var b_sh := Shader.new()
	b_sh.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float u_alpha = 0.0;
void fragment() {
	float v_fade = smoothstep(0.0, 0.24, UV.y) * smoothstep(1.0, 0.65, UV.y);
	float rim = pow(abs(dot(NORMAL, VIEW)), 1.65);
	float pulse = 0.90 + 0.10 * sin(TIME * 2.1 + UV.y * 8.0);
	ALBEDO = vec3(1.0, 0.91, 0.68);
	ALPHA = u_alpha * v_fade * rim * pulse * 0.28;
}
"""
	beam_mat = ShaderMaterial.new()
	beam_mat.shader = b_sh
	beam_mat.set_shader_parameter("u_alpha", 0.0)
	var b_cyl := CylinderMesh.new()
	b_cyl.top_radius = 1.95
	b_cyl.bottom_radius = 0.68
	b_cyl.height = 20.0
	b_cyl.radial_segments = 24
	b_cyl.cap_top = false
	b_cyl.cap_bottom = false
	beam_mesh = MeshInstance3D.new()
	beam_mesh.mesh = b_cyl
	beam_mesh.material_override = beam_mat
	beam_mesh.position = beam_pos
	stage_root.add_child(beam_mesh)

	# Luminous soft circular golden-snow dust motes drifting inside the beam (NO squares!)
	var mote_img_buf := PackedByteArray()
	mote_img_buf.resize(32 * 32 * 4)
	for my in range(32):
		var dy: float = (float(my) / 31.0) * 2.0 - 1.0
		for mx in range(32):
			var dx: float = (float(mx) / 31.0) * 2.0 - 1.0
			var r: float = sqrt(dx * dx + dy * dy)
			var ma: float = clampf(exp(-r * r * 5.2) * (1.0 - smoothstep(0.65, 1.0, r)), 0.0, 1.0)
			var mi: int = (my * 32 + mx) * 4
			mote_img_buf[mi] = 255
			mote_img_buf[mi + 1] = 238
			mote_img_buf[mi + 2] = 175
			mote_img_buf[mi + 3] = int(ma * 235.0)
	var mote_tex := ImageTexture.create_from_image(Image.create_from_data(32, 32, false, Image.FORMAT_RGBA8, mote_img_buf))

	motes = CPUParticles3D.new()
	motes.position = cam.global_position + look_dir_xz * 1.45 + Vector3(0.0, 4.0, 0.0)
	motes.amount = 64
	motes.lifetime = 4.2
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	motes.emission_box_extents = Vector3(1.6, 5.0, 1.6)
	motes.direction = Vector3(0.0, -1.0, 0.0)
	motes.spread = 22.0
	motes.initial_velocity_min = 0.45
	motes.initial_velocity_max = 1.05
	motes.gravity = Vector3(0.0, -0.05, 0.0)
	motes.scale_amount_min = 0.05
	motes.scale_amount_max = 0.11
	var mm := QuadMesh.new()
	mm.size = Vector2(0.11, 0.11)
	var m_mat := StandardMaterial3D.new()
	m_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m_mat.albedo_texture = mote_tex
	m_mat.albedo_color = Color(1.0, 0.94, 0.72, 0.88)
	m_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mm.material = m_mat
	motes.mesh = mm
	motes.emitting = false
	stage_root.add_child(motes)

	# Paper textures + double-sided curved sheet node (natural un-blown-out paper shading!)
	_build_paper_textures()
	paper_root = Node3D.new()
	paper_root.name = "FallingPaper_EMC2"
	stage_root.add_child(paper_root)

	var nf_now: float = float(main.get("cur_night_factor")) if main != null else 0.0
	var front_mat := StandardMaterial3D.new()
	front_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	front_mat.albedo_texture = paper_front_tex
	front_mat.albedo_color = Color(0.96, 0.95, 0.92).lerp(Color(0.84, 0.85, 0.90), nf_now * 0.45)
	front_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	front_mat.alpha_scissor_threshold = 0.35

	var back_mat := StandardMaterial3D.new()
	back_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	back_mat.albedo_texture = paper_back_tex
	back_mat.albedo_color = Color(0.88, 0.85, 0.78).lerp(Color(0.72, 0.74, 0.80), nf_now * 0.45)
	back_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	back_mat.alpha_scissor_threshold = 0.35

	paper_front_mi = MeshInstance3D.new()
	paper_front_mi.material_override = front_mat
	paper_root.add_child(paper_front_mi)

	paper_back_mi = MeshInstance3D.new()
	paper_back_mi.material_override = back_mat
	paper_root.add_child(paper_back_mi)
	_rebuild_paper_meshes(0.055, 0.0)
	paper_root.visible = false

	# Soft 4-point star sparkle glint on upper-right corner during reveal (zero hard square!)
	var star_buf := PackedByteArray()
	star_buf.resize(64 * 64 * 4)
	for sy in range(64):
		var dy: float = (float(sy) / 63.0) * 2.0 - 1.0
		for sx in range(64):
			var dx: float = (float(sx) / 63.0) * 2.0 - 1.0
			var core: float = exp(-(dx * dx + dy * dy) * 26.0)
			var spike_x: float = exp(-absf(dy) * 14.0) * exp(-absf(dx) * 2.6)
			var spike_y: float = exp(-absf(dx) * 14.0) * exp(-absf(dy) * 2.6)
			var sa: float = clampf(core + (spike_x + spike_y) * 0.72, 0.0, 1.0)
			var si: int = (sy * 64 + sx) * 4
			star_buf[si] = 255
			star_buf[si + 1] = 246
			star_buf[si + 2] = 175
			star_buf[si + 3] = int(sa * 255.0)
	var star_tex := ImageTexture.create_from_image(Image.create_from_data(64, 64, false, Image.FORMAT_RGBA8, star_buf))

	var g_quad := QuadMesh.new()
	g_quad.size = Vector2(0.085, 0.085)
	var g_mat := StandardMaterial3D.new()
	g_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	g_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	g_mat.albedo_texture = star_tex
	g_mat.albedo_color = Color(1.0, 0.96, 0.70, 0.0)
	g_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	g_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	paper_glint = MeshInstance3D.new()
	paper_glint.mesh = g_quad
	paper_glint.material_override = g_mat
	paper_glint.position = Vector3(0.072, 0.092, 0.022)
	paper_root.add_child(paper_glint)

	# Gentle balanced lights so caveman hand stays rich brown & paper never blows out!
	paper_light = OmniLight3D.new()
	paper_light.light_color = Color(1.0, 0.94, 0.80)
	paper_light.light_energy = lerpf(0.28, 1.15, nf_now)
	paper_light.omni_range = 4.5
	stage_root.add_child(paper_light)

	hand_light = OmniLight3D.new()
	hand_light.light_color = Color(1.0, 0.90, 0.74)
	hand_light.light_energy = lerpf(0.22, 0.85, nf_now)
	hand_light.omni_range = 2.6
	cam.add_child(hand_light)
	hand_light.position = Vector3(-0.24, 0.22, -0.18)

	# PS1 Caveman Arm + Catching Hand attached to camera space
	_build_caveman_arm(cam)
	arm_root.visible = false


func finish_cutscene() -> void:
	if not playing:
		return
	playing = false

	if stage_root != null and is_instance_valid(stage_root):
		stage_root.queue_free()
		stage_root = null
	if overlay_layer != null:
		overlay_layer.visible = false

	if player != null and is_instance_valid(player):
		player.visible = saved_player_vis
		player.process_mode = saved_player_proc
		var fp_r: Variant = player.get("fp_rig")
		if fp_r is Node3D:
			(fp_r as Node3D).visible = saved_fp_rig_vis
		if saved_camera != null and is_instance_valid(saved_camera):
			saved_camera.make_current()
		if bool(player.get("is_first_person")):
			player.set("mouse_locked", saved_mouse_locked)
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if saved_mouse_locked else Input.MOUSE_MODE_VISIBLE)
	if main != null:
		var wd: Node = main.get("wildlife_director")
		if wd != null:
			wd.process_mode = saved_wf_proc
		var pd: Node = main.get("population_director")
		if pd != null:
			pd.process_mode = saved_pd_proc
	if game_flow != null:
		game_flow.process_mode = saved_gf_proc
	if hud_canvas != null:
		hud_canvas.visible = true
	if main != null and main.has_method("show_toast"):
		main.call("show_toast", "KRAVN DEFEATED — PRESS E AT ICE CAVE BONFIRE", Color(1.0, 0.90, 0.42))

	cutscene_finished.emit()


func _input(event: InputEvent) -> void:
	if not playing:
		return
	if elapsed < 1.1:
		return
	var skip_pressed: bool = false
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_ESCAPE]:
			skip_pressed = true
	elif event is InputEventMouseButton and event.pressed and elapsed >= HOLD_REVEAL_TIME:
		skip_pressed = true
	if skip_pressed:
		finish_cutscene()
		get_viewport().set_input_as_handled()


# ==============================================================================
# CINEMATIC ANIMATION TIMELINE
# ==============================================================================

func _ease_out_cubic(x: float) -> float:
	var t: float = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - t, 3.0)


func _ease_in_out_cubic(x: float) -> float:
	var t: float = clampf(x, 0.0, 1.0)
	if t < 0.5:
		return 4.0 * t * t * t
	return 1.0 - pow(-2.0 * t + 2.0, 3.0) * 0.5


func _process(delta: float) -> void:
	if not playing:
		return
	elapsed += minf(delta, 0.05)
	_update_frame(elapsed)
	if elapsed >= AUTO_END_TIME:
		finish_cutscene()


func _update_frame(t: float) -> void:
	if cam == null or stage_root == null:
		return
	var eye_origin: Vector3 = anchor_pos + Vector3(0.0, 1.62, 0.0)
	cam.global_position = eye_origin
	var right_xz: Vector3 = look_dir_xz.cross(Vector3.UP).normalized()

	# Letterbox bars smoothly slide in from 0% -> 11.5%
	var bar_in: float = _ease_out_cubic(t / 0.55)
	var bar_h: float = 0.115 * bar_in
	bar_top.anchor_bottom = bar_h
	bar_bottom.anchor_top = 1.0 - bar_h

	# Sunbeam & motes fade in gracefully above the Ice Cave
	var beam_a: float = _ease_in_out_cubic((t - 0.35) / 1.1) * (1.0 - 0.55 * _ease_in_out_cubic((t - 6.0) / 1.5))
	if beam_mat != null:
		beam_mat.set_shader_parameter("u_alpha", beam_a)
	if motes != null:
		motes.emitting = (t >= 0.45 and t < 16.0)

	# --- Audio cues ---
	if t >= 0.65 and not cues_fired.has("chime"):
		cues_fired["chime"] = true
		_play_wav(wav_chime, -3.5)
	if t >= CATCH_TIME and not cues_fired.has("catch"):
		cues_fired["catch"] = true
		_play_wav(wav_rustle, -1.0)
	if t >= HOLD_REVEAL_TIME and not cues_fired.has("ding"):
		cues_fired["ding"] = true
		_play_wav(wav_ding, -4.0)

	# --- Phase 1: Look Up -> Track Falling Paper -> Straighten for Reveal ---
	var paper_world_pos: Vector3 = eye_origin + look_dir_xz * 0.55
	var paper_vis: bool = (t >= 0.65)
	if paper_root != null:
		paper_root.visible = paper_vis

	if t < CATCH_TIME:
		# Dramatic leaf-fall physics from high in the sky down toward outstretched palm!
		var ft: float = clampf((t - 0.65) / (CATCH_TIME - 0.65), 0.0, 1.0)
		var fall_y: float = lerpf(13.5, -0.14, pow(ft, 0.88))
		var damp: float = (1.0 - ft * ft)
		var sway_x: float = sin(t * 2.55) * 0.92 * damp + sin(t * 5.1) * 0.14 * damp
		var sway_z: float = cos(t * 1.85) * 0.48 * damp
		var dist_fwd: float = lerpf(1.75, 0.56, _ease_in_out_cubic(ft))
		paper_world_pos = eye_origin + look_dir_xz * dist_fwd + right_xz * sway_x + Vector3(0.0, fall_y, 0.0) + look_dir_xz * sway_z

		if paper_root != null:
			paper_root.global_position = paper_world_pos
			var flutter_pitch: float = deg_to_rad(58.0 + sin(t * 3.1) * 28.0 * damp)
			var flutter_roll: float = deg_to_rad(sin(t * 2.55 + 0.6) * 32.0 * damp)
			var flutter_yaw: float = atan2(look_dir_xz.x, look_dir_xz.z) + PI + sin(t * 1.7) * 0.55 * damp
			paper_root.rotation = Vector3(flutter_pitch, flutter_yaw, flutter_roll)
			# Dynamic subtle bending while fluttering through air
			_rebuild_paper_meshes(0.052 * damp + 0.014, t * 4.2)

		# Camera smoothly tilts up into the sky (0..0.9s), then follows paper descending!
		var look_up_p: float = _ease_in_out_cubic(t / 0.95)
		var sky_target: Vector3 = eye_origin + look_dir_xz * 2.0 + Vector3(0.0, 8.8, 0.0)
		var horiz_target: Vector3 = eye_origin + look_dir_xz * 5.0 + Vector3(0.0, 0.35, 0.0)
		var track_target: Vector3 = paper_world_pos.lerp(eye_origin + look_dir_xz * 1.6 + Vector3(0.0, -0.02, 0.0), _ease_in_out_cubic(clampf((ft - 0.72) / 0.28, 0.0, 1.0)))
		var final_look: Vector3 = horiz_target.lerp(sky_target, look_up_p) if t < 0.95 else track_target
		cam.look_at(final_look, Vector3.UP)
		cam.fov = lerpf(56.0, 50.0, ft)

		# Caveman hand enters from lower-right waiting eagerly under the paper from t=4.25s!
		if arm_root != null:
			var rise: float = _ease_out_cubic((t - 4.25) / 0.95)
			arm_root.visible = (t >= 4.25)
			arm_root.position = Vector3(0.24, lerpf(-0.56, -0.18, rise), lerpf(-0.34, -0.54, rise))
			arm_root.rotation_degrees = Vector3(lerpf(-28.0, 6.0, rise), lerpf(16.0, 6.0, rise), lerpf(-18.0, 0.0, rise))
			for fp in finger_pivots:
				fp.rotation_degrees = Vector3(lerpf(-10.0, 8.0, rise), 0.0, 0.0)
			if thumb_pivot != null:
				thumb_pivot.rotation_degrees = Vector3(0.0, 36.0, 0.0)
	else:
		# Phase 2 & 3: CAUGHT! Deterministic palm-catch origin (immune to FPS spikes!)
		var catch_local_pos := Vector3(0.02, -0.145, -0.585)
		var catch_local_basis := Basis.from_euler(Vector3(deg_to_rad(68.0), deg_to_rad(6.0), deg_to_rad(-2.0)))

		var level_t: float = _ease_in_out_cubic((t - CATCH_TIME) / 1.45)
		var lift_t: float = _ease_in_out_cubic((t - (CATCH_TIME + 0.35)) / 1.45)
		var gentle_bob: float = sin((t - CATCH_TIME) * 2.1) * 0.004 * lift_t

		# Ease camera pitch calmly level toward horizon & snowy mountains
		var calm_look: Vector3 = eye_origin + look_dir_xz * 6.0 + Vector3(0.0, 0.45, 0.0)
		cam.look_at(calm_look, Vector3.UP)

		# Subtle comedic zoom into "e=mc2" while keeping ALL torn edges + hand cleanly inside letterbox!
		var zoom_t: float = _ease_in_out_cubic((t - (HOLD_REVEAL_TIME - 0.6)) / 2.8)
		cam.fov = lerpf(52.0, 46.5, zoom_t)

		# Hand brings the caught sheet cleanly toward eye level, thumb + fingers gripping bottom edge!
		if arm_root != null:
			arm_root.visible = true
			var hold_pos := Vector3(
				lerpf(0.03, 0.008, lift_t),
				lerpf(-0.18, -0.168, lift_t) + gentle_bob,
				lerpf(-0.56, -0.602, lift_t)
			)
			var hold_rot := Vector3(
				lerpf(6.0, 72.0, lift_t),
				lerpf(6.0, 2.0, lift_t),
				lerpf(0.0, -2.0, lift_t)
			)
			arm_root.position = hold_pos
			arm_root.rotation_degrees = hold_rot
			var grip: float = _ease_out_cubic((t - CATCH_TIME) / 0.45)
			for fp in finger_pivots:
				fp.rotation_degrees = Vector3(lerpf(8.0, 18.0, grip), 0.0, 0.0)
			if thumb_pivot != null:
				thumb_pivot.rotation_degrees = Vector3(lerpf(0.0, 16.0, grip), lerpf(32.0, 18.0, grip), 0.0)

		# Position paper cleanly in front of the raised palm so FULL torn sheet + e=mc2 + fingers read crisply!
		if paper_root != null:
			var target_local_pos := Vector3(0.0, 0.028 + gentle_bob, -0.618)
			var target_local_basis := Basis.from_euler(Vector3(deg_to_rad(-2.5), 0.0, deg_to_rad(1.4)))
			var local_p: Vector3 = catch_local_pos.lerp(target_local_pos, lift_t)
			var q_from: Quaternion = catch_local_basis.get_rotation_quaternion().normalized()
			var q_to: Quaternion = target_local_basis.get_rotation_quaternion().normalized()
			var q_now: Quaternion = q_from.slerp(q_to, level_t)
			paper_root.global_position = cam.to_global(local_p)
			paper_root.global_transform = Transform3D(cam.global_transform.basis * Basis(q_now), paper_root.global_position)
			_rebuild_paper_meshes(lerpf(0.018, 0.007, lift_t), 0.2)

			# Sparkle twinkle glint right across upper-right corner of "e=mc2"
			if paper_glint != null:
				var g_mat := paper_glint.material_override as StandardMaterial3D
				var gw: float = clampf((t - (HOLD_REVEAL_TIME - 0.1)) / 0.35, 0.0, 1.0) * (1.0 - clampf((t - (HOLD_REVEAL_TIME + 0.55)) / 0.55, 0.0, 1.0))
				if g_mat != null:
					g_mat.albedo_color.a = gw * 0.92
				paper_glint.scale = Vector3.ONE * lerpf(0.4, 1.65, gw)
				paper_glint.rotation.z = t * 1.8

	# Track warm light tightly to paper
	if paper_light != null and paper_root != null:
		paper_light.global_position = paper_root.global_position + cam.global_transform.basis.z * 0.65 + Vector3(0.0, 0.35, 0.0)

	# Title & Continue prompt fade in smoothly inside the 2.35:1 letterbox bars
	var end_fade: float = _ease_out_cubic((t - HOLD_REVEAL_TIME) / 0.85)
	if end_title_lbl != null:
		end_title_lbl.modulate.a = end_fade
	if end_prompt_lbl != null:
		var pulse_p: float = 0.78 + 0.22 * sin(t * 3.4)
		end_prompt_lbl.modulate.a = end_fade * pulse_p

	# Subtle black fade-out right before auto-finish
	if fade_rect != null:
		var fo: float = clampf((t - (AUTO_END_TIME - 0.85)) / 0.85, 0.0, 1.0)
		fade_rect.color.a = fo
