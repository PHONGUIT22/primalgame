extends CanvasLayer

# ==============================================================================
# PRIMAL SLACKER — FAR CRY PRIMAL-STYLE FRAMELESS CRAFTING MENU (KEY [I])
# Pure dedicated pause-mode crafting & upgrade screen separated from [Tab] Wheel:
#   - ZERO rectangular boxes around text or cards!
#   - Full-bleed textured dark bark/stone backdrop fading into deeper right wash
#   - Left area : Horizontal shelf dividers + circular charcoal item medallions
#                 (ivory ring = selected, gold = ready, green = owned/active)
#   - Right area: Selected item title, status, large floating icon, CURRENT /
#                 UPGRADE bullets, circular green/crimson requirement medallions,
#                 and frameless text action button with tapered underline.
# ==============================================================================

var main: Node3D = null
var player: CharacterBody3D = null
var hud_canvas: CanvasLayer = null

var ui_font: Font = null
var icon_textures: Dictionary = {}
var bg_tex: ImageTexture = null
var halo_tex: ImageTexture = null

var is_open: bool = false
var anim_t: float = 0.0
var selected_id: String = "fang_knife"
var hovered_id: String = ""
var action_hovered: bool = false
var action_hover_blend: float = 0.0

var root_ctrl: Control = null
var sheet_canvas: Control = null
var action_btn: Button = null

# Cached hit-test rects updated every draw so clicks always match visual layout
var item_circles: Array[Dictionary] = [] # [{id, center, radius}]
var flat_item_ids: Array[String] = []

const MAT_STRIP := [
	["goat_hide", "GOAT"],
	["mammoth_hide", "MAMMOTH"],
	["elder_mammoth_hide", "ELDER"],
	["mammoth_tusk", "TUSK"],
	["rhino_horn", "HORN"],
	["predator_fang", "FANG"],
	["bear_pelt", "PELT"],
]

const ITEM_CATEGORIES := [
	{
		"label": "WEAPON\nFORGE",
		"items": ["fang_knife", "horned_spear", "heavy_club"],
	},
	{
		"label": "POUCH &\nARMOR",
		"items": ["pouch", "armor_mammoth", "armor_elder"],
	},
	{
		"label": "FIELD\nGEAR",
		"items": ["spear", "knife", "torch"],
	},
]

const ITEM_META := {
	"fang_knife": {
		"name": "FANG KNIFE",
		"icon": "predator_fang",
		"alt_icon": "knife",
		"action_verb": "FORGE",
		"kind": "weapon_upgrade",
		"current_txt": "Stone Knife: 28 dmg, standard takedown",
		"upgrade_txt": "+25% dmg & takedown heals +20 HP",
		"lore_teaser": "A wicked fang-bound blade whispered to drink vigor from every silent kill.",
		"recipe": {"predator_fang": 2, "stone": 2},
	},
	"horned_spear": {
		"name": "HORNED SPEAR",
		"icon": "rhino_horn",
		"alt_icon": "spear",
		"action_verb": "FORGE",
		"kind": "weapon_upgrade",
		"current_txt": "Stone Spear: 42 dmg, normal armor hit",
		"upgrade_txt": "+35% dmg, pierces 50% boss armor",
		"lore_teaser": "Carved from rhino horn — hunters swear it punches clean through warlord ice.",
		"recipe": {"rhino_horn": 2, "branch": 2},
	},
	"heavy_club": {
		"name": "HEAVY CLUB",
		"icon": "club",
		"alt_icon": "club",
		"action_verb": "CRAFT",
		"kind": "weapon_upgrade",
		"current_txt": "Slot 5 empty: no stagger weapon",
		"upgrade_txt": "68 dmg, cracks Krag & armor (Key 5)",
		"lore_teaser": "Bear-bound oak crusher feared by Krok captains — unlocks Weapon Slot 5.",
		"recipe": {"bear_pelt": 2, "branch": 2},
	},
	"pouch": {
		"name": "HUNTER POUCH",
		"icon": "pouch",
		"alt_icon": "pouch",
		"action_verb": "UPGRADE",
		"kind": "pouch",
		"current_txt": "",
		"upgrade_txt": "",
		"recipe": {},
	},
	"armor_mammoth": {
		"name": "MAMMOTH ARMOR",
		"icon": "armor_mammoth",
		"alt_icon": "armor_mammoth",
		"action_verb": "CRAFT",
		"kind": "armor",
		"current_txt": "No Mammoth hide shield equipped",
		"upgrade_txt": "Adds +30 armor shield absorbing incoming blows",
		"lore_teaser": "Thick shaggy mammoth pelt stitched to shrug off Krok spears and fangs.",
		"recipe": {"mammoth_hide": 2},
	},
	"armor_elder": {
		"name": "ELDER TUSK ARMOR",
		"icon": "armor_elder",
		"alt_icon": "armor_elder",
		"action_verb": "CRAFT",
		"kind": "armor",
		"current_txt": "Standard hide defense against Warlords",
		"upgrade_txt": "Adds +60 elite tusk shield for Kravn & Captains",
		"lore_teaser": "Ancient ivory-tusk warplate forged to endure Kravn's heaviest blows.",
		"recipe": {"elder_mammoth_hide": 1, "mammoth_tusk": 2},
	},
	"spear": {
		"name": "STONE SPEAR",
		"icon": "spear",
		"alt_icon": "spear",
		"action_verb": "CRAFT +1",
		"kind": "consumable",
		"current_txt": "High-range throwable & melee jab weapon",
		"upgrade_txt": "Craft +1 Stone Spear into your pouch",
		"recipe": {"branch": 1, "knife": 1},
	},
	"knife": {
		"name": "STONE KNIFE",
		"icon": "knife",
		"alt_icon": "knife",
		"action_verb": "CRAFT +1",
		"kind": "consumable",
		"current_txt": "Fast silent blade & throwing shard",
		"upgrade_txt": "Craft +1 Stone Knife into your pouch",
		"recipe": {"stone": 1},
	},
	"torch": {
		"name": "FIRE TORCH",
		"icon": "torch",
		"alt_icon": "torch",
		"action_verb": "CRAFT +1",
		"kind": "consumable",
		"current_txt": "Lights dark caves & scares night beasts",
		"upgrade_txt": "Craft +1 Fire Torch (lets you ignite Fire Spear)",
		"recipe": {"branch": 1},
	},
}

const MAT_DISPLAY_NAMES := {
	"goat_hide": "GOAT HIDE",
	"mammoth_hide": "MAMMOTH HIDE",
	"elder_mammoth_hide": "ELDER HIDE",
	"mammoth_tusk": "TUSK",
	"rhino_horn": "RHINO HORN",
	"predator_fang": "FANG",
	"bear_pelt": "BEAR PELT",
	"stone": "STONE",
	"branch": "WOOD",
	"knife": "KNIFE",
}


func setup(demo_main: Node3D, player_node: CharacterBody3D, hud: CanvasLayer, icons: Dictionary) -> void:
	main = demo_main
	player = player_node
	hud_canvas = hud
	icon_textures = icons
	name = "CraftingMenuOverlay"
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS

	if ResourceLoader.exists("res://assets/ui/fonts/SpecialElite-Regular.ttf"):
		ui_font = load("res://assets/ui/fonts/SpecialElite-Regular.ttf") as Font
	elif ResourceLoader.exists("res://assets/ui/fonts/primal_serif_bold.ttf"):
		ui_font = load("res://assets/ui/fonts/primal_serif_bold.ttf") as Font
	if ui_font == null:
		ui_font = ThemeDB.fallback_font

	flat_item_ids.clear()
	for cat in ITEM_CATEGORIES:
		for iid in (cat["items"] as Array):
			flat_item_ids.append(String(iid))

	_generate_backdrop_textures()
	_build_ui()


func _generate_backdrop_textures() -> void:
	# Bake a single lightweight 256x144 Far Cry Primal cave-rock / bark backdrop once at startup
	# (0 per-frame shader cost on Chrome WebGL2 iGPU!)
	const W := 256
	const H := 144
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 100001
	var col_streaks: PackedFloat32Array = PackedFloat32Array()
	col_streaks.resize(W)
	var s_val: float = 0.0
	for x in range(W):
		s_val = lerpf(s_val, rng.randf_range(-1.0, 1.0), 0.30)
		col_streaks[x] = s_val

	for y in range(H):
		var vy: float = float(y) / float(H - 1)
		for x in range(W):
			var vx: float = float(x) / float(W - 1)
			# Organic striated warm umber / ochre rock grain on left fading smoothly to dark charcoal on right
			var grain1: float = sin(vx * 42.0 + sin(vy * 8.5) * 2.2) * 0.5 + 0.5
			var grain2: float = sin(vx * 98.0 + vy * 14.0 + col_streaks[x] * 3.0) * 0.5 + 0.5
			var diag_v: float = clampf(sin((vx * 2.4 + vy * 1.1) * 11.0 + col_streaks[x] * 2.4) * 0.5 + 0.5, 0.0, 1.0)
			var n: float = grain1 * 0.42 + grain2 * 0.28 + diag_v * 0.30 + rng.randf_range(-0.06, 0.06)

			# Warm terracotta-bark cave wall matching Primal palette
			var warm := Color(0.18 + n * 0.22, 0.095 + n * 0.125, 0.055 + n * 0.072, 1.0)
			var dark := Color(0.032 + n * 0.025, 0.022 + n * 0.018, 0.016 + n * 0.012, 1.0)

			# Subtle vignette + natural warm seam fading into the dark right detail pane (zero hard box!)
			var right_fade: float = smoothstep(0.56, 0.72, vx)
			var left_vig: float = smoothstep(0.0, 0.18, vx)
			var bot_vig: float = smoothstep(0.75, 1.0, vy)
			var top_vig: float = smoothstep(0.0, 0.12, vy)
			var c: Color = warm.lerp(dark, clampf(right_fade * 0.92 + bot_vig * 0.38 + (1.0 - top_vig) * 0.25 + (1.0 - left_vig) * 0.18, 0.0, 0.97))
			c.a = 0.96
			img.set_pixel(x, y, c)
	bg_tex = ImageTexture.create_from_image(img)

	# Soft radial spotlight halo behind the selected large icon on the right
	const HS := 128
	var h_img := Image.create(HS, HS, false, Image.FORMAT_RGBA8)
	for y in range(HS):
		for x in range(HS):
			var dx: float = (float(x) / float(HS - 1) - 0.5) * 2.0
			var dy: float = (float(y) / float(HS - 1) - 0.5) * 2.0
			var d: float = sqrt(dx * dx + dy * dy)
			var a: float = pow(clampf(1.0 - d, 0.0, 1.0), 2.2) * 0.26
			h_img.set_pixel(x, y, Color(0.95, 0.68, 0.30, a))
	halo_tex = ImageTexture.create_from_image(h_img)


func _build_ui() -> void:
	root_ctrl = Control.new()
	root_ctrl.name = "CraftingMenuRoot"
	root_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	root_ctrl.visible = false
	add_child(root_ctrl)

	sheet_canvas = Control.new()
	sheet_canvas.name = "CraftingMenuCanvas"
	sheet_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet_canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sheet_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	sheet_canvas.draw.connect(_draw_menu)
	sheet_canvas.gui_input.connect(_on_canvas_gui_input)
	root_ctrl.add_child(sheet_canvas)

	# Pure frameless text button anchored in the right detail panel (NO rectangular box!)
	action_btn = Button.new()
	action_btn.name = "CraftActionButton"
	action_btn.text = "FORGE"
	action_btn.flat = true
	action_btn.focus_mode = Control.FOCUS_NONE
	action_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	action_btn.add_theme_font_override("font", ui_font)
	action_btn.add_theme_font_size_override("font_size", 22)
	action_btn.add_theme_color_override("font_color", Color(1.0, 0.88, 0.38))
	action_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.82))
	action_btn.add_theme_color_override("font_pressed_color", Color(0.96, 0.68, 0.24))
	action_btn.add_theme_color_override("font_disabled_color", Color(0.68, 0.60, 0.54, 0.82))
	action_btn.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.98))
	action_btn.add_theme_constant_override("outline_size", 5)
	var empty_sb := StyleBoxEmpty.new()
	action_btn.add_theme_stylebox_override("normal", empty_sb)
	action_btn.add_theme_stylebox_override("hover", empty_sb)
	action_btn.add_theme_stylebox_override("pressed", empty_sb)
	action_btn.add_theme_stylebox_override("disabled", empty_sb)
	action_btn.add_theme_stylebox_override("focus", empty_sb)
	action_btn.mouse_entered.connect(func() -> void: action_hovered = true)
	action_btn.mouse_exited.connect(func() -> void: action_hovered = false)
	action_btn.pressed.connect(_trigger_craft_selected)
	root_ctrl.add_child(action_btn)


func _process(delta: float) -> void:
	if not is_open:
		return
	anim_t += delta
	action_hover_blend = lerpf(action_hover_blend, 1.0 if action_hovered else 0.0, clampf(delta * 12.0, 0.0, 1.0))
	if sheet_canvas != null:
		sheet_canvas.queue_redraw()


func is_crafting_open() -> bool:
	return is_open


func open_menu(focus_item_id: String = "") -> void:
	if player == null or bool(player.get("is_dead")) or bool(player.get("is_skinning")):
		return
	if focus_item_id != "" and ITEM_META.has(focus_item_id):
		selected_id = focus_item_id
	if not is_open:
		is_open = true
		action_hovered = false
		action_hover_blend = 0.0
		if root_ctrl != null:
			root_ctrl.visible = true
		if hud_canvas != null:
			hud_canvas.visible = false
		player.set("is_aiming", false)
		player.set("mouse_locked", false)
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		Engine.time_scale = 1.0
		get_tree().paused = true
		AudioManager.play_sfx_2d("ui/ui_wheel_open", -3.5, 0.05, 0.08)
	_sync_action_button_state()
	if sheet_canvas != null:
		sheet_canvas.queue_redraw()


func close_menu() -> void:
	if not is_open:
		return
	is_open = false
	hovered_id = ""
	if root_ctrl != null:
		root_ctrl.visible = false
	if hud_canvas != null:
		hud_canvas.visible = true
	get_tree().paused = false
	if player != null and bool(player.get("is_first_person")):
		player.set("mouse_locked", true)
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func toggle_menu(focus_item_id: String = "") -> void:
	if is_open:
		close_menu()
	else:
		open_menu(focus_item_id)


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_I, KEY_ESCAPE:
				close_menu()
				get_viewport().set_input_as_handled()
			KEY_TAB, KEY_Q:
				close_menu()
				if main != null and main.has_method("toggle_inventory_wheel"):
					main.call("toggle_inventory_wheel", 1)
				get_viewport().set_input_as_handled()
			KEY_E, KEY_ENTER, KEY_SPACE:
				_trigger_craft_selected()
				get_viewport().set_input_as_handled()
			KEY_LEFT, KEY_A:
				_move_selection(-1)
				get_viewport().set_input_as_handled()
			KEY_RIGHT, KEY_D:
				_move_selection(1)
				get_viewport().set_input_as_handled()
			KEY_UP, KEY_W:
				_move_selection(-3)
				get_viewport().set_input_as_handled()
			KEY_DOWN, KEY_S:
				_move_selection(3)
				get_viewport().set_input_as_handled()


func _move_selection(delta_idx: int) -> void:
	if flat_item_ids.is_empty():
		return
	var cur_i: int = flat_item_ids.find(selected_id)
	if cur_i < 0:
		cur_i = 0
	var nxt_i: int = posmod(cur_i + delta_idx, flat_item_ids.size())
	selected_id = flat_item_ids[nxt_i]
	AudioManager.play_sfx_2d("ui/ui_wheel_tick", -6.0, 0.05, 0.04)
	_sync_action_button_state()
	if sheet_canvas != null:
		sheet_canvas.queue_redraw()


func _on_canvas_gui_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventMouseMotion:
		var mp: Vector2 = (event as InputEventMouseMotion).position
		var hit_id: String = ""
		for c in item_circles:
			if mp.distance_to(c["center"] as Vector2) <= float(c["radius"]) + 6.0:
				hit_id = String(c["id"])
				break
		if hit_id != hovered_id:
			hovered_id = hit_id
			sheet_canvas.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit_id != "" else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			var mp_c: Vector2 = (event as InputEventMouseButton).position
			for c in item_circles:
				if mp_c.distance_to(c["center"] as Vector2) <= float(c["radius"]) + 6.0:
					var cid: String = String(c["id"])
					if cid != selected_id:
						selected_id = cid
						AudioManager.play_sfx_2d("ui/ui_wheel_tick", -6.0, 0.05, 0.04)
						_sync_action_button_state()
					else:
						_trigger_craft_selected()
					break


func _get_item_state(item_id: String) -> Dictionary:
	# Returns unified status dict for any crafting item in this menu!
	var meta: Dictionary = ITEM_META.get(item_id, {})
	var kind: String = String(meta.get("kind", "consumable"))
	var res := {
		"id": item_id,
		"name": String(meta.get("name", item_id.to_upper())),
		"status_text": "Missing Ingredients",
		"status_col": Color(0.94, 0.34, 0.28),
		"tier_text": "Upgrade 0/1",
		"badge_text": "0/1",
		"state_kind": "missing", # "ready" | "owned" | "missing"
		"can_craft": false,
		"current_txt": String(meta.get("current_txt", "")),
		"upgrade_txt": String(meta.get("upgrade_txt", "")),
		"recipe": (meta.get("recipe", {}) as Dictionary).duplicate(),
		"btn_text": "MISSING INGREDIENTS",
	}
	if player == null:
		return res

	if kind == "weapon_upgrade":
		var owned: bool = false
		if item_id == "fang_knife":
			owned = int(player.get("knife_tier")) >= 1
		elif item_id == "horned_spear":
			owned = int(player.get("spear_tier")) >= 1
		elif item_id == "heavy_club":
			owned = bool(player.get("has_heavy_club"))
		if owned:
			res["state_kind"] = "owned"
			res["badge_text"] = "1/1"
			res["tier_text"] = "Upgrade 1/1"
			res["status_text"] = "Forged & Ready" if item_id != "heavy_club" else "Ready · Key 5"
			res["status_col"] = Color(0.54, 0.96, 0.56)
			res["btn_text"] = "ALREADY FORGED"
		else:
			var ok_w: bool = bool(player.call("can_craft_weapon_upgrade", item_id))
			res["can_craft"] = ok_w
			res["badge_text"] = "0/1"
			res["tier_text"] = "Upgrade 0/1"
			if ok_w:
				res["state_kind"] = "ready"
				res["status_text"] = "Ready to %s" % String(meta.get("action_verb", "CRAFT")).capitalize()
				res["status_col"] = Color(1.0, 0.86, 0.36)
				res["btn_text"] = "%s  ·  E / ENTER" % String(meta.get("action_verb", "CRAFT"))
			else:
				res["btn_text"] = "MISSING INGREDIENTS"
	elif kind == "pouch":
		var plv: int = int(player.get("pouch_level"))
		var pmax: int = 3
		res["badge_text"] = "%d/%d" % [plv, pmax]
		res["tier_text"] = "Level %d/%d" % [plv, pmax]
		var spr_caps := [3, 5, 7, 9]
		var stn_caps := [7, 11, 15, 20]
		var knf_caps := [5, 8, 11, 14]
		var mt_caps := [7, 11, 15, 20]
		res["current_txt"] = "Spear %d · Stone %d · Knife %d · Meat %d" % [spr_caps[plv], stn_caps[plv], knf_caps[plv], mt_caps[plv]]
		if plv >= pmax:
			res["state_kind"] = "owned"
			res["status_text"] = "Max Level"
			res["status_col"] = Color(0.54, 0.96, 0.56)
			res["upgrade_txt"] = "All carry pouches expanded to maximum capacity"
			res["recipe"] = {}
			res["btn_text"] = "MAX LEVEL"
		else:
			var cost: int = int(player.call("get_next_pouch_cost"))
			res["recipe"] = {"goat_hide": cost}
			res["upgrade_txt"] = "Next Lv.%d: Spear %d · Stone %d · Knife %d · Meat %d" % [plv + 1, spr_caps[plv + 1], stn_caps[plv + 1], knf_caps[plv + 1], mt_caps[plv + 1]]
			var ok_p: bool = bool(player.call("can_upgrade_pouch"))
			res["can_craft"] = ok_p
			if ok_p:
				res["state_kind"] = "ready"
				res["status_text"] = "Ready to Upgrade"
				res["status_col"] = Color(1.0, 0.86, 0.36)
				res["btn_text"] = "UPGRADE  ·  E / ENTER"
			else:
				res["btn_text"] = "MISSING INGREDIENTS"
	elif kind == "armor":
		var target_a: float = 60.0 if item_id == "armor_elder" else 30.0
		var cur_a: float = float(player.get("player_armor"))
		var is_active: bool = cur_a >= target_a - 0.1
		res["badge_text"] = "1/1" if is_active else "0/1"
		res["tier_text"] = "Shield %.0f / %.0f" % [cur_a, maxf(float(player.get("player_max_armor")), target_a)]
		if is_active:
			res["state_kind"] = "owned"
			res["status_text"] = "Shield Active"
			res["status_col"] = Color(0.54, 0.96, 0.56)
			res["btn_text"] = "ACTIVE SHIELD"
		else:
			var ok_a: bool = bool(player.call("can_craft_armor", item_id))
			res["can_craft"] = ok_a
			if ok_a:
				res["state_kind"] = "ready"
				res["status_text"] = "Ready to Craft"
				res["status_col"] = Color(1.0, 0.86, 0.36)
				res["btn_text"] = "CRAFT ARMOR  ·  E / ENTER"
			else:
				res["btn_text"] = "MISSING INGREDIENTS"
	else:
		var cnt: int = int(player.call("get_item_count", item_id))
		var cap: int = int(player.call("get_item_max", item_id))
		res["badge_text"] = "%d/%d" % [cnt, cap]
		res["tier_text"] = "Carrying %d / %d" % [cnt, cap]
		var is_full: bool = bool(player.call("is_item_full", item_id))
		var ok_c: bool = bool(player.call("can_craft", item_id))
		if is_full:
			res["state_kind"] = "owned"
			res["status_text"] = "Pouch Full"
			res["status_col"] = Color(0.95, 0.80, 0.44)
			res["btn_text"] = "POUCH FULL"
		elif ok_c:
			res["state_kind"] = "ready"
			res["can_craft"] = true
			res["status_text"] = "Ready to Craft"
			res["status_col"] = Color(1.0, 0.86, 0.36)
			res["btn_text"] = "CRAFT +1  ·  E / ENTER"
		else:
			res["btn_text"] = "MISSING INGREDIENTS"
	return res


func _sync_action_button_state() -> void:
	if action_btn == null:
		return
	var st: Dictionary = _get_item_state(selected_id)
	action_btn.text = String(st["btn_text"])
	action_btn.disabled = not bool(st["can_craft"])


func _trigger_craft_selected() -> void:
	if player == null:
		return
	var meta: Dictionary = ITEM_META.get(selected_id, {})
	var kind: String = String(meta.get("kind", "consumable"))
	var ok: bool = false
	if kind == "weapon_upgrade":
		ok = bool(player.call("craft_weapon_upgrade", selected_id))
	elif kind == "pouch":
		ok = bool(player.call("upgrade_pouch"))
	elif kind == "armor":
		ok = bool(player.call("craft_armor", selected_id))
	else:
		ok = bool(player.call("craft_item", selected_id))
	_sync_action_button_state()
	if main != null and main.has_method("_refresh_radial_wheel"):
		main.call("_refresh_radial_wheel")
	if ok and sheet_canvas != null:
		sheet_canvas.queue_redraw()


func _draw_text_shadow(pos: Vector2, txt: String, fsize: int, col: Color, align_center: bool = false) -> void:
	if ui_font == null:
		return
	var draw_pos := pos
	if align_center:
		var tw: float = ui_font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
		draw_pos.x -= tw * 0.5
	var out_col := Color(0.02, 0.015, 0.01, 0.94)
	for off in [Vector2(-1.5, 0), Vector2(1.5, 0), Vector2(0, -1.5), Vector2(0, 1.5), Vector2(2, 2)]:
		sheet_canvas.draw_string(ui_font, draw_pos + off, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, out_col)
	sheet_canvas.draw_string(ui_font, draw_pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)


func _draw_wrapped_text_shadow(pos: Vector2, txt: String, fsize: int, col: Color, max_w: float, line_h: float = 19.0) -> float:
	if ui_font == null:
		return pos.y
	var words: PackedStringArray = txt.split(" ")
	var cur_line: String = ""
	var y: float = pos.y
	for w in words:
		var cand: String = w if cur_line == "" else (cur_line + " " + w)
		if cur_line != "" and ui_font.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x > max_w:
			_draw_text_shadow(Vector2(pos.x, y), cur_line, fsize, col)
			y += line_h
			cur_line = w
		else:
			cur_line = cand
	if cur_line != "":
		_draw_text_shadow(Vector2(pos.x, y), cur_line, fsize, col)
		y += line_h
	return y


func _draw_icon_fitted(center: Vector2, box_sz: float, tex: Texture2D, mod_col: Color) -> void:
	if tex == null:
		return
	var tsz: Vector2 = tex.get_size()
	if tsz.x <= 0.0 or tsz.y <= 0.0:
		return
	var sc: float = minf(box_sz / tsz.x, box_sz / tsz.y)
	var draw_sz: Vector2 = tsz * sc
	sheet_canvas.draw_texture_rect(tex, Rect2(center - draw_sz * 0.5, draw_sz), false, mod_col)


func _get_item_icon(item_id: String) -> Texture2D:
	var meta: Dictionary = ITEM_META.get(item_id, {})
	var k1: String = String(meta.get("icon", item_id))
	var tex: Texture2D = icon_textures.get(k1, null) as Texture2D
	if tex != null:
		return tex
	var k2: String = String(meta.get("alt_icon", ""))
	return icon_textures.get(k2, null) as Texture2D


func _draw_menu() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if bg_tex != null:
		sheet_canvas.draw_texture_rect(bg_tex, Rect2(Vector2.ZERO, vp), false, Color.WHITE)

	var split_x: float = floorf(vp.x * 0.64)
	var left_pad: float = clampf(vp.x * 0.042, 34.0, 62.0)

	# 1. Top header row (borderless typography + thin amber rule + compact floating material counts!)
	var hdr_y: float = clampf(vp.y * 0.088, 52.0, 74.0)
	_draw_text_shadow(Vector2(left_pad, hdr_y), "CRAFTING & FORGE", 28, Color(1.0, 0.94, 0.78))

	# Compact horizontal strip of 7 rare hunting materials floating along the top of the left shelf
	var mx: float = split_x - 24.0
	for idx in range(MAT_STRIP.size() - 1, -1, -1):
		var md: Array = MAT_STRIP[idx]
		var mid: String = String(md[0])
		var mc: int = int(player.call("get_item_count", mid)) if player != null else 0
		var num_s: String = "%d" % mc
		var nw: float = ui_font.get_string_size(num_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		mx -= nw
		_draw_text_shadow(Vector2(mx, hdr_y - 4.0), num_s, 15, Color(0.98, 0.94, 0.80) if mc > 0 else Color(0.56, 0.50, 0.44))
		mx -= 26.0
		var mtex: Texture2D = icon_textures.get(mid, null) as Texture2D
		_draw_icon_fitted(Vector2(mx + 10.0, hdr_y - 10.0), 22.0, mtex, Color.WHITE if mc > 0 else Color(0.52, 0.48, 0.44, 0.75))
		mx -= 16.0

	# Top amber hairline across left shelves (matching Far Cry Primal top rule!)
	var shelf_top: float = hdr_y + 20.0
	sheet_canvas.draw_line(Vector2(left_pad - 6.0, shelf_top), Vector2(split_x - 16.0, shelf_top), Color(0.90, 0.72, 0.36, 0.56), 1.6, false)

	# 2. Left 3-shelf circular medallion grid (ZERO rectangular boxes!)
	item_circles.clear()
	var shelf_bot: float = vp.y - 68.0
	var row_h: float = (shelf_bot - shelf_top) / float(ITEM_CATEGORIES.size())
	var circle_r: float = clampf(minf(row_h * 0.31, (split_x - left_pad - 140.0) / 7.8), 34.0, 48.0)
	var start_cx: float = left_pad + 148.0
	var step_cx: float = clampf((split_x - start_cx - circle_r - 36.0) / 2.25, circle_r * 2.55, 168.0)

	for r_i in range(ITEM_CATEGORIES.size()):
		var cat: Dictionary = ITEM_CATEGORIES[r_i]
		var ry0: float = shelf_top + float(r_i) * row_h
		var rcy: float = ry0 + row_h * 0.50

		# Category label on left side (no box!)
		var lines: PackedStringArray = String(cat["label"]).split("\n")
		for li in range(lines.size()):
			_draw_text_shadow(Vector2(left_pad + 4.0, rcy - 4.0 + float(li) * 20.0), lines[li], 15, Color(0.92, 0.80, 0.56, 0.92))

		var items: Array = cat["items"]
		for c_i in range(items.size()):
			var iid: String = String(items[c_i])
			var st: Dictionary = _get_item_state(iid)
			var cx: float = start_cx + float(c_i) * step_cx
			var ctr := Vector2(cx, rcy)
			var is_sel: bool = (iid == selected_id)
			var is_hov: bool = (iid == hovered_id)
			var skind: String = String(st["state_kind"])
			var draw_r: float = circle_r * (1.07 if is_sel else (1.03 if is_hov else 1.0))

			# Soft halo glow on selected or ready-to-craft medallions
			if is_sel:
				var pulse: float = 0.5 + 0.5 * sin(anim_t * 4.5)
				sheet_canvas.draw_circle(ctr, draw_r + 9.0 + pulse * 3.0, Color(1.0, 0.88, 0.54, 0.14 + pulse * 0.06))
			elif skind == "ready":
				sheet_canvas.draw_circle(ctr, draw_r + 6.0, Color(1.0, 0.78, 0.28, 0.12))

			# Deep matte charcoal circular disk (identical feel to reference!)
			sheet_canvas.draw_circle(ctr, draw_r, Color(0.045, 0.036, 0.028, 0.90))

			# Item icon floating inside circle
			var icon_mod: Color = Color.WHITE
			if skind == "missing" and not is_sel and not is_hov:
				icon_mod = Color(0.62, 0.56, 0.50, 0.62)
			elif skind == "missing":
				icon_mod = Color(0.84, 0.78, 0.72, 0.88)
			_draw_icon_fitted(ctr, draw_r * 1.42, _get_item_icon(iid), icon_mod)

			# Circular selection / state ring
			var ring_col: Color = Color(0.96, 0.94, 0.88, 0.98) if is_sel else (Color(1.0, 0.80, 0.30, 0.90) if skind == "ready" else (Color(0.42, 0.88, 0.48, 0.86) if skind == "owned" else Color(0.44, 0.36, 0.28, 0.55)))
			var ring_w: float = 2.8 if is_sel else (2.1 if (skind in ["ready", "owned"] or is_hov) else 1.2)
			sheet_canvas.draw_arc(ctr, draw_r, 0.0, TAU, 36, ring_col, ring_w, true)

			# Compact floating fraction badge at bottom-right edge outside ring (e.g. 0/1, 2/3, 3/3)
			var btxt: String = String(st["badge_text"])
			var bcol: Color = Color(0.56, 1.0, 0.58) if skind == "owned" else (Color(1.0, 0.88, 0.38) if skind == "ready" else Color(0.92, 0.88, 0.80))
			_draw_text_shadow(ctr + Vector2(draw_r * 0.78, draw_r * 0.94), btxt, 14, bcol, true)

			item_circles.append({"id": iid, "center": ctr, "radius": draw_r})

		# Subtle dark horizontal divider between shelves
		if r_i < ITEM_CATEGORIES.size() - 1:
			var div_y: float = ry0 + row_h
			sheet_canvas.draw_line(Vector2(left_pad, div_y), Vector2(split_x - 22.0, div_y), Color(0.02, 0.015, 0.01, 0.58), 1.6, false)
			sheet_canvas.draw_line(Vector2(left_pad, div_y + 1.5), Vector2(split_x - 22.0, div_y + 1.5), Color(0.74, 0.56, 0.32, 0.14), 1.0, false)

	# 3. Right detail pane (seamless dark charcoal area — ZERO boxes!)
	var rx: float = split_x + 22.0
	var rw: float = vp.x - rx - 28.0
	var rcx: float = rx + rw * 0.5
	var sel_st: Dictionary = _get_item_state(selected_id)

	var title_y: float = hdr_y + 14.0
	var sel_meta_hdr: Dictionary = ITEM_META.get(selected_id, {})
	var is_teased_hdr: bool = (String(sel_st["state_kind"]) == "missing" and String(sel_meta_hdr.get("lore_teaser", "")) != "")
	var disp_tier_txt: String = "Unforged Relic" if is_teased_hdr else String(sel_st["tier_text"])
	_draw_text_shadow(Vector2(rx, title_y), String(sel_st["name"]), 28, Color(1.0, 0.96, 0.90))
	_draw_text_shadow(Vector2(rx, title_y + 26.0), String(sel_st["status_text"]), 16, sel_st["status_col"] as Color)
	_draw_text_shadow(Vector2(rx, title_y + 49.0), disp_tier_txt, 17, Color(0.92, 0.78, 0.50))

	# Large floating item preview icon with soft amber spotlight halo
	var hero_ctr := Vector2(rcx, title_y + clampf(vp.y * 0.21, 128.0, 168.0))
	if halo_tex != null:
		sheet_canvas.draw_texture_rect(halo_tex, Rect2(hero_ctr - Vector2(124, 124), Vector2(248, 248)), false, Color.WHITE)
	_draw_icon_fitted(hero_ctr, clampf(vp.y * 0.20, 118.0, 154.0), _get_item_icon(selected_id), Color.WHITE)

	# Bullet effects (Information Gap: locked endgame gear teases tribal lore; unlocked/ready reveals exact stats!)
	var desc_y: float = hero_ctr.y + clampf(vp.y * 0.135, 84.0, 108.0)
	var sel_meta: Dictionary = ITEM_META.get(selected_id, {})
	var sel_lore: String = String(sel_meta.get("lore_teaser", ""))
	var is_teased: bool = (String(sel_st["state_kind"]) == "missing" and sel_lore != "")
	var after_desc_y: float = desc_y
	if is_teased:
		after_desc_y = _draw_wrapped_text_shadow(Vector2(rx, desc_y), "• RUMOR: \"" + sel_lore + "\"", 13, Color(0.96, 0.86, 0.62), rw, 19.0)
	else:
		after_desc_y = _draw_wrapped_text_shadow(Vector2(rx, desc_y), "• CURRENT: " + String(sel_st["current_txt"]), 13, Color(0.86, 0.82, 0.74), rw, 18.0)
		after_desc_y = _draw_wrapped_text_shadow(Vector2(rx, after_desc_y + 3.0), "• UPGRADE: " + String(sel_st["upgrade_txt"]), 13, Color(0.98, 0.92, 0.78), rw, 18.0)

	# Requirements section (circular green / crimson medallions centered neatly under hero icon!)
	var rec: Dictionary = sel_st["recipe"]
	var req_hdr_y: float = maxf(desc_y + 58.0, after_desc_y + 22.0)
	if not rec.is_empty():
		_draw_text_shadow(Vector2(rx, req_hdr_y), "Requirements", 17, Color(0.96, 0.92, 0.84))
		var req_keys: Array = rec.keys()
		var req_r: float = clampf(vp.y * 0.048, 30.0, 38.0)
		var req_cy: float = req_hdr_y + req_r + 18.0
		var req_gap: float = clampf(rw * 0.42, req_r * 2.8, 156.0)
		var total_req_w: float = float(maxi(0, req_keys.size() - 1)) * req_gap
		var req_start_x: float = rcx - total_req_w * 0.5
		for ri in range(req_keys.size()):
			var req_id: String = String(req_keys[ri])
			var need: int = int(rec[req_id])
			var have: int = int(player.call("get_item_count", req_id)) if player != null else 0
			var ok_req: bool = have >= need
			var qctr := Vector2(req_start_x + float(ri) * req_gap, req_cy)
			var qcol: Color = Color(0.36, 0.84, 0.36, 0.96) if ok_req else Color(0.76, 0.18, 0.16, 0.96)

			sheet_canvas.draw_circle(qctr, req_r, Color(0.05, 0.035, 0.03, 0.92) if ok_req else Color(0.18, 0.03, 0.025, 0.86))
			_draw_icon_fitted(qctr, req_r * 1.42, icon_textures.get(req_id, null) as Texture2D, Color.WHITE)
			sheet_canvas.draw_arc(qctr, req_r, 0.0, TAU, 32, qcol, 2.6, true)

			var mname: String = String(MAT_DISPLAY_NAMES.get(req_id, req_id.to_upper()))
			_draw_text_shadow(Vector2(qctr.x, qctr.y + req_r + 18.0), mname, 12, Color(0.92, 0.88, 0.80), true)
			_draw_text_shadow(Vector2(qctr.x, qctr.y + req_r + 36.0), "%d / %d" % [have, need], 15, Color(0.56, 1.0, 0.56) if ok_req else Color(1.0, 0.42, 0.34), true)

	# Anchor frameless action button cleanly at bottom of right detail pane
	var btn_y: float = vp.y - 98.0
	if action_btn != null:
		action_btn.position = Vector2(rx, btn_y)
		action_btn.size = Vector2(rw, 40.0)
	if bool(sel_st["can_craft"]):
		var u_len: float = lerpf(rw * 0.32, rw * 0.44, action_hover_blend)
		var u_col := Color(1.0, 0.86, 0.36, lerpf(0.55, 0.98, action_hover_blend))
		var u_y: float = btn_y + 38.0
		sheet_canvas.draw_line(Vector2(rcx - u_len, u_y), Vector2(rcx + u_len, u_y), u_col, lerpf(1.4, 2.2, action_hover_blend), false)

	# 4. Crisp bottom control hint bar (zero boxes!)
	_draw_text_shadow(Vector2(vp.x * 0.5, vp.y - 24.0), "CLICK OR ARROWS SELECT   ·   E / ENTER CRAFT   ·   TAB WEAPON WHEEL   ·   I / ESC CLOSE", 13, Color(0.84, 0.78, 0.66, 0.86), true)
