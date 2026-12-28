extends Control

# ==============================================================================
# PRIMAL SLACKER — VISUAL BRANCHING TRIBAL TOTEM SKILL TREE
# Frameless Far Cry Primal / PS1 aesthetic (ZERO rectangular boxes!):
#   - Left 62% : Organic 3-branch prehistoric constellation rising from the
#                Primal Slacker root hub into SHADOW SLACKER / APEX HUNTER /
#                KROK BREAKER with glowing curved paths & PS1 stone medallions.
#   - Right 38%: Selected totem details, large PS1 medallion spotlight,
#                Information-Gap lore teaser (for locked T2) or full stats,
#                clear point/prerequisite requirements, and frameless unlock CTA.
# ==============================================================================

var game_flow: Node = null
var ui_font: Font = null

var tree_canvas: Control = null
var action_btn: Button = null
var back_btn: Button = null
var root_icon_node: TextureRect = null
var hero_icon_node: TextureRect = null
var node_icon_rects: Dictionary = {} # perk_id -> TextureRect

var bg_tex: ImageTexture = null
var glow_tex: ImageTexture = null
var brush_h_tex: ImageTexture = null
var icon_texs: Dictionary = {} # id -> Texture2D

var selected_id: String = "shadow_1"
var hovered_id: String = ""
var anim_t: float = 0.0
var action_hover_blend: float = 0.0
var action_hovered: bool = false
var node_centers: Dictionary = {} # perk_id -> {center: Vector2, radius: float}

const BRANCH_DEFS := [
	{
		"key": "shadow",
		"title": "SHADOW SLACKER",
		"sub": "STEALTH & TAKEDOWN",
		"col": Color(0.56, 0.84, 1.0),
		"ids": ["shadow_1", "shadow_2"],
	},
	{
		"key": "hunter",
		"title": "APEX HUNTER",
		"sub": "HUNTING & BEASTS",
		"col": Color(1.0, 0.78, 0.32),
		"ids": ["hunter_1", "hunter_2"],
	},
	{
		"key": "brute",
		"title": "KROK BREAKER",
		"sub": "HP & HEAVY COMBAT",
		"col": Color(1.0, 0.44, 0.36),
		"ids": ["brute_1", "brute_2"],
	},
]

const ICON_PATHS := {
	"root":     "res://assets/ui/totem_root.png",
	"shadow_1": "res://assets/ui/totem_silent_feet.png",
	"shadow_2": "res://assets/ui/totem_chain_takedown.png",
	"hunter_1": "res://assets/ui/totem_master_skinner.png",
	"hunter_2": "res://assets/ui/totem_beast_caller.png",
	"brute_1":  "res://assets/ui/totem_thick_hide.png",
	"brute_2":  "res://assets/ui/totem_bone_crusher.png",
}

const FALLBACK_ICON_PATHS := {
	"root":     "res://assets/ui/mode_survivor.png",
	"shadow_1": "res://assets/ui/icon_mat.png",
	"shadow_2": "res://assets/ui/icon_knife.png",
	"hunter_1": "res://assets/ui/icon_goat_hide.png",
	"hunter_2": "res://assets/ui/icon_meat.png",
	"brute_1":  "res://assets/ui/icon_armor_mammoth.png",
	"brute_2":  "res://assets/ui/mode_ironman.png",
}


func setup(flow_node: Node) -> void:
	game_flow = flow_node
	name = "TotemTreeOverlay"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	if ResourceLoader.exists("res://assets/ui/fonts/SpecialElite-Regular.ttf"):
		ui_font = load("res://assets/ui/fonts/SpecialElite-Regular.ttf") as Font
	if ui_font == null:
		ui_font = ThemeDB.fallback_font

	_build_textures()
	_build_ui()


func _load_tex_safe(p: String) -> Texture2D:
	if ResourceLoader.exists(p):
		return load(p) as Texture2D
	if FileAccess.file_exists(p):
		var img := Image.load_from_file(ProjectSettings.globalize_path(p))
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func _build_textures() -> void:
	# 1. Warm striated cave-wall & dark charcoal detail split (baked once, 0 WebGL shader cost!)
	const W := 224
	const H := 126
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77341
	var streaks := PackedFloat32Array()
	streaks.resize(W)
	var sv: float = 0.0
	for x in range(W):
		sv = lerpf(sv, rng.randf_range(-1.0, 1.0), 0.28)
		streaks[x] = sv
	for y in range(H):
		var vy: float = float(y) / float(H - 1)
		for x in range(W):
			var vx: float = float(x) / float(W - 1)
			var g1: float = sin(vx * 38.0 + sin(vy * 8.0) * 2.1) * 0.5 + 0.5
			var g2: float = sin(vx * 84.0 + vy * 13.0 + streaks[x] * 2.8) * 0.5 + 0.5
			var n: float = g1 * 0.55 + g2 * 0.45 + rng.randf_range(-0.04, 0.04)
			var hearth: float = exp(-pow((vx - 0.31) * 2.5, 2.0) - pow((vy - 0.86) * 2.4, 2.0))
			var warm := Color(0.11 + n * 0.10 + hearth * 0.14, 0.068 + n * 0.062 + hearth * 0.075, 0.046 + n * 0.040 + hearth * 0.032, 1.0)
			var dark := Color(0.030 + n * 0.018, 0.024 + n * 0.014, 0.020 + n * 0.011, 1.0)
			var right_fade: float = smoothstep(0.54, 0.70, vx)
			var vig: float = smoothstep(0.0, 0.14, vx) * smoothstep(1.0, 0.88, vx) * smoothstep(0.0, 0.10, vy)
			var c: Color = warm.lerp(dark, clampf(right_fade * 0.90 + (1.0 - vig) * 0.38, 0.0, 0.96))
			c.a = 0.94
			img.set_pixel(x, y, c)
	bg_tex = ImageTexture.create_from_image(img)

	# 2. Silky radial glow halo (zero banding)
	const GS := 128
	var g_img := Image.create(GS, GS, false, Image.FORMAT_RGBA8)
	for y in range(GS):
		for x in range(GS):
			var dx: float = (float(x) / float(GS - 1) - 0.5) * 2.0
			var dy: float = (float(y) / float(GS - 1) - 0.5) * 2.0
			var t: float = clampf(1.0 - sqrt(dx * dx + dy * dy), 0.0, 1.0)
			var a: float = t * t * (3.0 - 2.0 * t) * pow(t, 0.85)
			g_img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	glow_tex = ImageTexture.create_from_image(g_img)

	# 3. Soft tapered horizontal brush underline
	const BL := 128
	const BT := 10
	var bh := Image.create(BL, BT, false, Image.FORMAT_RGBA8)
	for i in range(BL):
		var u: float = float(i) / float(BL - 1)
		var ef: float = pow(sin(u * PI), 1.35)
		for j in range(BT):
			var v: float = (float(j) / float(BT - 1) - 0.5) * 2.0
			var core: float = smoothstep(maxf(0.18, ef * 0.92), 0.0, absf(v))
			bh.set_pixel(i, j, Color(1.0, 1.0, 1.0, core * ef))
	brush_h_tex = ImageTexture.create_from_image(bh)

	# 4. Load authentic PS1 totem medallions (with clean fallbacks)
	icon_texs.clear()
	for k in ICON_PATHS.keys():
		var t := _load_tex_safe(String(ICON_PATHS[k]))
		if t == null and FALLBACK_ICON_PATHS.has(k):
			t = _load_tex_safe(String(FALLBACK_ICON_PATHS[k]))
		icon_texs[k] = t


func _make_icon_rect(n_name: String, tex: Texture2D) -> TextureRect:
	var tr := TextureRect.new()
	tr.name = n_name
	tr.texture = tex
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _make_frameless_button(txt: String, fsize: int, col: Color) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", ui_font)
	btn.add_theme_font_size_override("font_size", fsize)
	btn.add_theme_color_override("font_color", col)
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.97, 0.86))
	btn.add_theme_color_override("font_pressed_color", Color(0.96, 0.72, 0.30))
	btn.add_theme_color_override("font_disabled_color", Color(0.62, 0.56, 0.50, 0.78))
	btn.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.85))
	btn.add_theme_constant_override("outline_size", 3)
	var sb := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("disabled", sb)
	btn.add_theme_stylebox_override("focus", sb)
	return btn


func _build_ui() -> void:
	tree_canvas = Control.new()
	tree_canvas.name = "TotemTreeCanvas"
	tree_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tree_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	tree_canvas.draw.connect(_draw_tree)
	tree_canvas.gui_input.connect(_on_canvas_gui_input)
	add_child(tree_canvas)

	# Crisp nearest-neighbor PS1 icon nodes layered cleanly over the glowing tree canvas
	root_icon_node = _make_icon_rect("RootHubIcon", icon_texs.get("root", null) as Texture2D)
	add_child(root_icon_node)

	node_icon_rects.clear()
	for bdef in BRANCH_DEFS:
		for pid in (bdef["ids"] as Array):
			var pid_s: String = String(pid)
			var tr := _make_icon_rect("TotemNode_%s" % pid_s, icon_texs.get(pid_s, null) as Texture2D)
			add_child(tr)
			node_icon_rects[pid_s] = tr

	hero_icon_node = _make_icon_rect("HeroTotemIcon", icon_texs.get(selected_id, null) as Texture2D)
	add_child(hero_icon_node)

	action_btn = _make_frameless_button("UNLOCK TOTEM  ·  E / ENTER", 20, Color(1.0, 0.88, 0.38))
	action_btn.pressed.connect(_trigger_unlock_selected)
	action_btn.mouse_entered.connect(func() -> void: action_hovered = true)
	action_btn.mouse_exited.connect(func() -> void: action_hovered = false)
	add_child(action_btn)

	back_btn = _make_frameless_button("ESC  BACK TO CAMPFIRE", 15, Color(0.86, 0.80, 0.70, 0.86))
	back_btn.pressed.connect(func() -> void:
		if game_flow != null and game_flow.has_method("close_totem_view"):
			game_flow.call("close_totem_view")
	)
	add_child(back_btn)


func refresh() -> void:
	_sync_action_btn()
	if tree_canvas != null:
		tree_canvas.queue_redraw()


func get_displayed_desc(perk_id: String) -> String:
	if game_flow == null:
		return ""
	var perks: Dictionary = game_flow.get("TOTEM_PERKS") if game_flow.get("TOTEM_PERKS") is Dictionary else {}
	if not perks.has(perk_id):
		return ""
	var spec: Dictionary = perks[perk_id]
	var unlocked: bool = bool(game_flow.call("has_perk", perk_id))
	var teaser: String = String(spec.get("teaser", ""))
	if not unlocked and teaser != "":
		return teaser
	return String(spec.get("desc", ""))


func _process(delta: float) -> void:
	if not visible:
		return
	anim_t += delta
	var target_h: float = 1.0 if (action_hovered and action_btn != null and not action_btn.disabled) else 0.0
	action_hover_blend = lerpf(action_hover_blend, target_h, clampf(delta * 10.0, 0.0, 1.0))
	if tree_canvas != null:
		tree_canvas.queue_redraw()


func handle_key(keycode: int) -> bool:
	if not visible:
		return false
	if keycode == KEY_ESCAPE:
		if game_flow != null and game_flow.has_method("close_totem_view"):
			game_flow.call("close_totem_view")
		return true
	if keycode in [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		_trigger_unlock_selected()
		return true
	# Navigate cleanly across the 3 branches (Left/Right) and between Tier 1 / Tier 2 (Up/Down)
	var cur_b: int = 0
	var cur_t: int = 0
	for bi in range(BRANCH_DEFS.size()):
		var ids: Array = BRANCH_DEFS[bi]["ids"]
		for ti in range(ids.size()):
			if String(ids[ti]) == selected_id:
				cur_b = bi
				cur_t = ti
	var moved: bool = false
	if keycode in [KEY_LEFT, KEY_A]:
		cur_b = (cur_b + BRANCH_DEFS.size() - 1) % BRANCH_DEFS.size()
		moved = true
	elif keycode in [KEY_RIGHT, KEY_D]:
		cur_b = (cur_b + 1) % BRANCH_DEFS.size()
		moved = true
	elif keycode in [KEY_UP, KEY_W]:
		cur_t = mini(1, cur_t + 1)
		moved = true
	elif keycode in [KEY_DOWN, KEY_S]:
		cur_t = maxi(0, cur_t - 1)
		moved = true
	if moved:
		selected_id = String((BRANCH_DEFS[cur_b]["ids"] as Array)[cur_t])
		AudioManager.play_sfx_2d("ui/ui_wheel_tick", -6.0, 0.05, 0.04)
		refresh()
		return true
	return true


func _on_canvas_gui_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseMotion:
		var mp: Vector2 = (event as InputEventMouseMotion).position
		var hit: String = _hit_test_node(mp)
		if hit != hovered_id:
			hovered_id = hit
			tree_canvas.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit != "" else Control.CURSOR_ARROW
			if hit != "":
				AudioManager.play_sfx_2d("ui/ui_wheel_tick", -7.0, 0.05, 0.04)
			tree_canvas.queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var mp_c: Vector2 = (event as InputEventMouseButton).position
		var hit_c: String = _hit_test_node(mp_c)
		if hit_c != "":
			if hit_c == selected_id:
				_trigger_unlock_selected()
			else:
				selected_id = hit_c
				AudioManager.play_sfx_2d("ui/ui_wheel_tick", -5.0, 0.05, 0.05)
				refresh()


func _hit_test_node(mp: Vector2) -> String:
	for pid in node_centers.keys():
		var info: Dictionary = node_centers[pid]
		var ctr: Vector2 = info["center"]
		var rad: float = float(info["radius"])
		if mp.distance_to(ctr) <= rad + 10.0:
			return String(pid)
	return ""


func _trigger_unlock_selected() -> void:
	if game_flow == null or selected_id == "":
		return
	if game_flow.has_method("_on_totem_perk_pressed"):
		game_flow.call("_on_totem_perk_pressed", selected_id)
	refresh()


func _get_perk_spec(pid: String) -> Dictionary:
	if game_flow == null:
		return {}
	var all_p: Variant = game_flow.get("TOTEM_PERKS")
	if all_p is Dictionary and (all_p as Dictionary).has(pid):
		return (all_p as Dictionary)[pid]
	return {}


func _get_branch_for_perk(pid: String) -> Dictionary:
	for b in BRANCH_DEFS:
		if (b["ids"] as Array).has(pid):
			return b
	return BRANCH_DEFS[0]


func _sync_action_btn() -> void:
	if action_btn == null or game_flow == null:
		return
	var spec: Dictionary = _get_perk_spec(selected_id)
	var unlocked: bool = bool(game_flow.call("has_perk", selected_id))
	var can_u: bool = bool(game_flow.call("can_unlock_perk", selected_id))
	var cost: int = int(spec.get("cost", 1))
	var req: String = String(spec.get("req", ""))
	if unlocked:
		action_btn.text = "★  TOTEM ACTIVE"
		action_btn.disabled = true
		action_btn.add_theme_color_override("font_disabled_color", Color(0.54, 0.96, 0.56, 0.95))
	elif can_u:
		action_btn.text = "UNLOCK TOTEM (%d PT)  ·  E / ENTER" % cost
		action_btn.disabled = false
	elif req != "" and not bool(game_flow.call("has_perk", req)):
		action_btn.text = "LOCKED  ·  UNLOCK TIER 1 FIRST"
		action_btn.disabled = true
		action_btn.add_theme_color_override("font_disabled_color", Color(0.68, 0.58, 0.50, 0.85))
	else:
		action_btn.text = "NEED %d TOTEM %s" % [cost, "PTS" if cost > 1 else "PT"]
		action_btn.disabled = true
		action_btn.add_theme_color_override("font_disabled_color", Color(0.86, 0.48, 0.40, 0.88))


func _bezier_pt(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var it: float = 1.0 - t
	return (it * it * it) * p0 + (3.0 * it * it * t) * p1 + (3.0 * it * t * t) * p2 + (t * t * t) * p3


func _draw_branch_curve(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, col: Color, state: String, phase: float) -> void:
	# state: "unlocked" | "ready" | "open" | "locked"
	const STEPS := 26
	var pts := PackedVector2Array()
	for i in range(STEPS + 1):
		pts.append(_bezier_pt(p0, p1, p2, p3, float(i) / float(STEPS)))

	if state == "unlocked":
		tree_canvas.draw_polyline(pts, Color(col.r, col.g, col.b, 0.16), 11.0, true)
		tree_canvas.draw_polyline(pts, Color(col.r, col.g, col.b, 0.34), 5.6, true)
		tree_canvas.draw_polyline(pts, col.lerp(Color.WHITE, 0.25), 2.4, true)
		# Gentle traveling energy spark along unlocked branch
		var u_s: float = fposmod(anim_t * 0.36 + phase, 1.0)
		var sp: Vector2 = _bezier_pt(p0, p1, p2, p3, u_s)
		if glow_tex != null:
			tree_canvas.draw_texture_rect(glow_tex, Rect2(sp - Vector2(14, 14), Vector2(28, 28)), false, Color(col.r, col.g, col.b, 0.62))
	elif state == "ready":
		var pulse: float = 0.5 + 0.5 * sin(anim_t * 4.4 + phase * 3.0)
		var gold := Color(1.0, 0.84, 0.34)
		tree_canvas.draw_polyline(pts, Color(gold.r, gold.g, gold.b, 0.12 + 0.10 * pulse), 8.5, true)
		tree_canvas.draw_polyline(pts, Color(gold.r, gold.g, gold.b, 0.62 + 0.28 * pulse), 2.3, true)
	elif state == "open":
		tree_canvas.draw_polyline(pts, Color(col.r, col.g, col.b, 0.28), 4.0, true)
		tree_canvas.draw_polyline(pts, Color(0.84, 0.76, 0.62, 0.44), 1.8, true)
	else:
		# Subtle dotted stone trail for locked path
		for i in range(0, STEPS, 2):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[mini(i + 1, STEPS)]
			tree_canvas.draw_line(a, b, Color(0.56, 0.48, 0.40, 0.26), 1.8, true)


func _draw_text(pos: Vector2, txt: String, fsize: int, col: Color, centered: bool = false) -> void:
	if ui_font == null:
		return
	var dp := pos
	if centered:
		dp.x -= ui_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x * 0.5
	tree_canvas.draw_string(ui_font, dp + Vector2(0.0, 2.2), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.02, 0.014, 0.01, 0.58 * col.a))
	tree_canvas.draw_string(ui_font, dp + Vector2(-1.1, 0.8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.02, 0.014, 0.01, 0.38 * col.a))
	tree_canvas.draw_string(ui_font, dp + Vector2(1.1, 0.8), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.02, 0.014, 0.01, 0.38 * col.a))
	tree_canvas.draw_string(ui_font, dp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


func _draw_wrapped(pos: Vector2, txt: String, fsize: int, col: Color, max_w: float, line_h: float = 20.0) -> float:
	if ui_font == null:
		return pos.y
	var y: float = pos.y
	for para in txt.split("\n"):
		var words: PackedStringArray = para.split(" ")
		var cur: String = ""
		for w in words:
			var cand: String = w if cur == "" else (cur + " " + w)
			if cur != "" and ui_font.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x > max_w:
				_draw_text(Vector2(pos.x, y), cur, fsize, col)
				y += line_h
				cur = w
			else:
				cur = cand
		if cur != "":
			_draw_text(Vector2(pos.x, y), cur, fsize, col)
			y += line_h
	return y


func _draw_tree() -> void:
	if game_flow == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if bg_tex != null:
		tree_canvas.draw_texture_rect(bg_tex, Rect2(Vector2.ZERO, vp), false, Color.WHITE)

	var split_x: float = floorf(vp.x * 0.62)
	var left_pad: float = clampf(vp.x * 0.042, 34.0, 60.0)
	var hdr_y: float = clampf(vp.y * 0.088, 52.0, 74.0)

	# 1. Header & Live Totem / Ward Counters (zero boxes!)
	_draw_text(Vector2(left_pad, hdr_y), "TRIBAL TOTEMS", 30, Color(1.0, 0.90, 0.52))
	var pts_v: int = int(game_flow.get("totem_points"))
	var ghosts_v: int = int(game_flow.get("ghost_clears_count"))
	var wards_v: int = int(game_flow.call("get_kravn_wards_remaining"))
	var stat_str: String = "TOTEM POINTS: %d   ·   GHOST CLEARS: %d   ·   ICE WARDS: %d/4" % [pts_v, ghosts_v, wards_v]
	_draw_text(Vector2(left_pad, hdr_y + 24.0), stat_str, 13, Color(0.86, 0.84, 0.76, 0.90))
	if brush_h_tex != null:
		tree_canvas.draw_texture_rect(brush_h_tex, Rect2(left_pad - 6.0, hdr_y + 34.0, split_x - left_pad - 14.0, 3.6), false, Color(0.92, 0.76, 0.42, 0.48))

	# 2. Organic 3-Branch Constellation Geometry (Root Hub at bottom -> T1 -> T2)
	var tree_cx: float = (left_pad + split_x - 20.0) * 0.5
	var tree_top: float = hdr_y + 72.0
	var tree_bot: float = vp.y - 86.0
	var tree_h: float = maxf(320.0, tree_bot - tree_top)
	var spread_x: float = clampf((split_x - left_pad) * 0.32, 165.0, 238.0)

	var root_pos := Vector2(tree_cx, tree_bot - 22.0)
	var y_t1: float = tree_top + tree_h * 0.53
	var y_t2: float = tree_top + tree_h * 0.16

	# Compute exact positions for all 6 nodes first so branches connect cleanly center-to-center
	var pos_map := {
		"shadow_1": Vector2(tree_cx - spread_x * 0.76, y_t1 + 4.0),
		"shadow_2": Vector2(tree_cx - spread_x * 1.00, y_t2 + 6.0),
		"hunter_1": Vector2(tree_cx,                   y_t1 - 16.0),
		"hunter_2": Vector2(tree_cx,                   y_t2 - 14.0),
		"brute_1":  Vector2(tree_cx + spread_x * 0.76, y_t1 + 4.0),
		"brute_2":  Vector2(tree_cx + spread_x * 1.00, y_t2 + 6.0),
	}

	# 3. Draw curved glowing connecting branches UNDERNEATH medallions
	for bi in range(BRANCH_DEFS.size()):
		var bdef: Dictionary = BRANCH_DEFS[bi]
		var bcol: Color = bdef["col"] as Color
		var ids: Array = bdef["ids"]
		var id1: String = String(ids[0])
		var id2: String = String(ids[1])
		var p1: Vector2 = pos_map[id1]
		var p2: Vector2 = pos_map[id2]

		var u1: bool = bool(game_flow.call("has_perk", id1))
		var u2: bool = bool(game_flow.call("has_perk", id2))
		var c1: bool = bool(game_flow.call("can_unlock_perk", id1))
		var c2: bool = bool(game_flow.call("can_unlock_perk", id2))

		var st1: String = "unlocked" if u1 else ("ready" if c1 else "open")
		var st2: String = "unlocked" if u2 else ("ready" if c2 else ("open" if u1 else "locked"))

		# Organic sweeping S-curve from Root Hub -> Tier 1
		var mid_y01: float = lerpf(root_pos.y, p1.y, 0.52)
		var c0a := Vector2(lerpf(root_pos.x, p1.x, 0.15), mid_y01 + 26.0)
		var c0b := Vector2(lerpf(root_pos.x, p1.x, 0.88), mid_y01 - 14.0)
		_draw_branch_curve(root_pos, c0a, c0b, p1, bcol, st1, float(bi) * 0.31)

		# Sweeping upward curve from Tier 1 -> Tier 2
		var mid_y12: float = lerpf(p1.y, p2.y, 0.50)
		var c1a := Vector2(lerpf(p1.x, p2.x, 0.25), mid_y12 + 12.0)
		var c1b := Vector2(lerpf(p1.x, p2.x, 0.82), mid_y12 - 12.0)
		_draw_branch_curve(p1, c1a, c1b, p2, bcol, st2, float(bi) * 0.31 + 0.5)

	# 4. Root Hub (Primal Slacker unified PS1 stone-ring portrait!)
	if glow_tex != null:
		var rg: float = 68.0 + 6.0 * sin(anim_t * 2.4)
		tree_canvas.draw_texture_rect(glow_tex, Rect2(root_pos - Vector2(rg, rg), Vector2(rg * 2.0, rg * 2.0)), false, Color(1.0, 0.72, 0.28, 0.30))
	if root_icon_node != null:
		var rsz := 78.0
		root_icon_node.position = root_pos - Vector2(rsz * 0.5, rsz * 0.5)
		root_icon_node.size = Vector2(rsz, rsz)
	_draw_text(Vector2(root_pos.x, root_pos.y + 52.0), "PRIMAL SPIRIT", 12, Color(0.94, 0.84, 0.62, 0.86), true)

	# 5. Draw all 6 Perk Medallion Nodes & Branch Headers
	node_centers.clear()
	for bi in range(BRANCH_DEFS.size()):
		var bdef: Dictionary = BRANCH_DEFS[bi]
		var bcol: Color = bdef["col"] as Color
		var ids: Array = bdef["ids"]
		var top_p: Vector2 = pos_map[String(ids[1])]

		# Branch title floating gracefully above each Tier 2 capstone (clean clearance above selection ring!)
		_draw_text(Vector2(top_p.x, top_p.y - 76.0), String(bdef["title"]), 15, bcol, true)
		_draw_text(Vector2(top_p.x, top_p.y - 60.0), String(bdef["sub"]), 10, Color(0.80, 0.75, 0.66, 0.78), true)

		for ti in range(ids.size()):
			var pid: String = String(ids[ti])
			var ctr: Vector2 = pos_map[pid]
			var spec: Dictionary = _get_perk_spec(pid)
			var is_sel: bool = (pid == selected_id)
			var is_hov: bool = (pid == hovered_id)
			var unlocked: bool = bool(game_flow.call("has_perk", pid))
			var can_u: bool = bool(game_flow.call("can_unlock_perk", pid))

			var sz: float = 88.0 if is_sel else (82.0 if is_hov else 76.0)
			if ti == 1:
				sz += 6.0 # Tier 2 capstones feel subtly more monumental!
			var rad: float = sz * 0.5
			node_centers[pid] = {"center": ctr, "radius": rad}

			# Soft radial spotlight behind each PS1 stone medallion
			if glow_tex != null:
				var g_col: Color = Color(0.46, 0.96, 0.54) if unlocked else (Color(1.0, 0.84, 0.34) if can_u else bcol)
				var g_a: float = 0.42 if is_sel else (0.30 if (unlocked or can_u or is_hov) else 0.12)
				var gr: float = rad * (2.35 if is_sel else 1.85)
				tree_canvas.draw_texture_rect(glow_tex, Rect2(ctr - Vector2(gr, gr), Vector2(gr * 2.0, gr * 2.0)), false, Color(g_col.r, g_col.g, g_col.b, g_a))

			# Crisp selection / active ring around the stone medallion
			if is_sel:
				var pw: float = 0.5 + 0.5 * sin(anim_t * 4.8)
				tree_canvas.draw_arc(ctr, rad + 5.0 + pw * 2.0, 0.0, TAU, 40, Color(1.0, 0.95, 0.82, 0.88), 2.2, true)
			elif unlocked:
				tree_canvas.draw_arc(ctr, rad + 3.0, 0.0, TAU, 36, Color(0.48, 0.96, 0.54, 0.78), 1.8, true)
			elif can_u:
				var pw2: float = 0.5 + 0.5 * sin(anim_t * 4.0)
				tree_canvas.draw_arc(ctr, rad + 3.0, 0.0, TAU, 36, Color(1.0, 0.84, 0.32, 0.50 + 0.38 * pw2), 1.8, true)

			# Position crisp nearest-neighbor PS1 medallion sprite
			var tr: TextureRect = node_icon_rects.get(pid, null) as TextureRect
			if tr != null:
				tr.position = ctr - Vector2(rad, rad)
				tr.size = Vector2(sz, sz)
				var br: float = 1.08 if (is_sel or unlocked) else (1.0 if (can_u or is_hov) else 0.66)
				tr.modulate = Color(br, br, br, 1.0 if (is_sel or unlocked or can_u or is_hov) else 0.84)

			# Floating Perk Name & tiny Cost / Active tag below medallion (zero boxes!)
			var name_col: Color = Color(0.62, 1.0, 0.62) if unlocked else (Color(1.0, 0.94, 0.70) if (is_sel or can_u) else Color(0.84, 0.80, 0.72, 0.82))
			_draw_text(Vector2(ctr.x, ctr.y + rad + 19.0), String(spec.get("name", pid.to_upper())), 13, name_col, true)
			var tag_s: String = "★ ACTIVE" if unlocked else ("%d PT" % int(spec.get("cost", 1)))
			var tag_c: Color = Color(0.54, 0.96, 0.56) if unlocked else (Color(1.0, 0.84, 0.34) if can_u else Color(0.70, 0.64, 0.56, 0.76))
			_draw_text(Vector2(ctr.x, ctr.y + rad + 34.0), tag_s, 11, tag_c, true)

	# 6. Right Detail Pane (38% width — seamless dark charcoal area, ZERO boxes!)
	var rx: float = split_x + 26.0
	var rw: float = vp.x - rx - 30.0
	var rcx: float = rx + rw * 0.5
	var sel_spec: Dictionary = _get_perk_spec(selected_id)
	var sel_branch: Dictionary = _get_branch_for_perk(selected_id)
	var sel_col: Color = sel_branch["col"] as Color
	var sel_unlocked: bool = bool(game_flow.call("has_perk", selected_id))
	var sel_can: bool = bool(game_flow.call("can_unlock_perk", selected_id))
	var sel_tier: int = int(sel_spec.get("tier", 1))
	var sel_cost: int = int(sel_spec.get("cost", 1))
	var sel_req: String = String(sel_spec.get("req", ""))

	var dy: float = hdr_y + 6.0
	_draw_text(Vector2(rx, dy), "%s  ·  TIER %s" % [String(sel_branch["title"]), "II" if sel_tier == 2 else "I"], 13, sel_col)
	_draw_text(Vector2(rx, dy + 30.0), String(sel_spec.get("name", "")), 27, Color(1.0, 0.96, 0.88))

	var st_txt: String = "★ Active Totem" if sel_unlocked else ("Ready to Unlock" if sel_can else ("Locked · Requires Tier I" if (sel_req != "" and not bool(game_flow.call("has_perk", sel_req))) else "Not Enough Totem Points"))
	var st_col: Color = Color(0.54, 0.96, 0.56) if sel_unlocked else (Color(1.0, 0.86, 0.36) if sel_can else Color(0.92, 0.42, 0.34))
	_draw_text(Vector2(rx, dy + 56.0), st_txt, 15, st_col)

	# Large floating PS1 Medallion Spotlight
	var hero_ctr := Vector2(rcx, dy + clampf(vp.y * 0.22, 134.0, 174.0))
	if glow_tex != null:
		tree_canvas.draw_texture_rect(glow_tex, Rect2(hero_ctr - Vector2(124, 124), Vector2(248, 248)), false, Color(sel_col.r, sel_col.g, sel_col.b, 0.28))
	if hero_icon_node != null:
		hero_icon_node.texture = icon_texs.get(selected_id, null) as Texture2D
		var hsz: float = clampf(vp.y * 0.185, 114.0, 136.0)
		hero_icon_node.position = hero_ctr - Vector2(hsz * 0.5, hsz * 0.5)
		hero_icon_node.size = Vector2(hsz, hsz)
		hero_icon_node.modulate = Color.WHITE if (sel_unlocked or sel_can) else Color(0.84, 0.80, 0.76, 0.94)

	# Information Gap Lore Teaser vs Mechanical Effects
	var body_y: float = hero_ctr.y + clampf(vp.y * 0.13, 86.0, 108.0)
	var teaser_s: String = String(sel_spec.get("teaser", ""))
	var show_teaser: bool = (not sel_unlocked and teaser_s != "")
	var after_y: float = body_y
	if show_teaser:
		_draw_text(Vector2(rx, body_y), "TRIBAL LEGEND", 12, Color(0.92, 0.78, 0.48, 0.88))
		after_y = _draw_wrapped(Vector2(rx, body_y + 22.0), teaser_s, 14, Color(0.96, 0.88, 0.66), rw, 21.0)
	else:
		_draw_text(Vector2(rx, body_y), "TOTEM EFFECTS", 12, sel_col)
		after_y = _draw_wrapped(Vector2(rx, body_y + 22.0), String(sel_spec.get("desc", "")), 14, Color(0.94, 0.90, 0.82), rw, 21.0)

	# Crystal-clear unlock requirements (even when lore is teased!)
	var req_y: float = maxf(body_y + 114.0, after_y + 24.0)
	_draw_text(Vector2(rx, req_y), "REQUIREMENTS", 12, Color(0.86, 0.82, 0.74, 0.88))
	var enough_pts: bool = pts_v >= sel_cost
	var cost_col: Color = Color(0.56, 1.0, 0.56) if (sel_unlocked or enough_pts) else Color(1.0, 0.44, 0.36)
	_draw_text(Vector2(rx, req_y + 22.0), "• %d Totem %s  (Have: %d)" % [sel_cost, "Points" if sel_cost > 1 else "Point", pts_v], 14, cost_col)
	if sel_req != "":
		var req_spec: Dictionary = _get_perk_spec(sel_req)
		var req_ok: bool = bool(game_flow.call("has_perk", sel_req))
		var req_name: String = String(req_spec.get("name", sel_req.to_upper()))
		var req_col: Color = Color(0.56, 1.0, 0.56) if req_ok else Color(1.0, 0.44, 0.36)
		_draw_text(Vector2(rx, req_y + 44.0), "• Prerequisite: %s  %s" % [req_name, "✓" if req_ok else "✗"], 14, req_col)

	# Position frameless Unlock CTA & Back button
	var btn_y: float = vp.y - 104.0
	if action_btn != null:
		action_btn.position = Vector2(rx, btn_y)
		action_btn.size = Vector2(rw, 38.0)
	if sel_can and brush_h_tex != null:
		var u_hw: float = lerpf(rw * 0.30, rw * 0.44, action_hover_blend)
		tree_canvas.draw_texture_rect(brush_h_tex, Rect2(rcx - u_hw, btn_y + 36.0, u_hw * 2.0, lerpf(3.2, 5.0, action_hover_blend)), false, Color(1.0, 0.86, 0.36, lerpf(0.52, 0.96, action_hover_blend)))

	if back_btn != null:
		back_btn.position = Vector2(tree_cx - 125.0, vp.y - 42.0)
		back_btn.size = Vector2(250.0, 30.0)

	_draw_text(Vector2(rcx, vp.y - 22.0), "CLICK OR WASD SELECT   ·   E / ENTER UNLOCK   ·   ESC BACK", 11, Color(0.82, 0.76, 0.66, 0.78), true)
