extends Control

# ==============================================================================
# PRIMAL PS1 — FAR CRY PRIMAL TACTICAL MINIMAP (BOTTOM-LEFT HUD)
# Features:
#   - Organic feathered ink/smoke vignette via CanvasItem shader (188px diameter)
#   - Real 512x512 Oros Valley terrain baked ONCE from BaseTerrain vertex colors
#     + NW hillshading + real water channels/lakes/marshes/hot springs + trails
#   - Smooth camera-yaw rotation (Up = forward look direction; rotating 'N' compass)
#   - Tactical icons: Player bone arrowhead, 22 Outposts (HOSTILE / ALERTED /
#     CLEARED_UNLIT with [ ] target brackets / CAPTURED) + Oros Village, nearest
#     uncaptured camp edge-clamped on rim, Udam directional arrows (~110m),
#     Wildlife (Predators, Mammoth/Rhino teal diamonds, Goats)
#   - [B] key toggles 2 zoom levels: Close Combat (105m) <-> Foothill Scout (210m)
# ==============================================================================

const MAP_DIAMETER := 188.0
const MAP_RADIUS := 94.0
const WORLD_HALF := 512.0
const WORLD_SIZE := 1024.0
var bake_size: int = 256 if OS.has_feature("web") else 512

const ZOOM_CLOSE_M := 105.0
const ZOOM_WIDE_M := 210.0

const UDAM_RADAR_RANGE := 110.0
const WILDLIFE_RADAR_RANGE := 95.0
const GOAT_RADAR_RANGE := 65.0

const VILLAGE_POS := Vector3(110.0, 27.0, 70.0)
const WATER_LEVEL := 10.0
const MARSH_WATER_LEVEL := 9.85
const CENTRAL_LAKE_SPEC := Vector4(-8.0, 14.0, 64.0 * 1.15, 76.0 * 1.15)
const MARSH_LAGOON_SPECS := [
	Vector4(-145.0, -275.0, 56.0 * 1.40, 42.0 * 1.40),
	Vector4(-245.0, -205.0, 48.0 * 1.40, 38.0 * 1.40),
	Vector4( -48.0, -332.0, 44.0 * 1.40, 34.0 * 1.40),
]
const HOT_SPRING_SPECS := [
	{"bx": 265.0, "by": 102.0, "rx": 28.0 * 1.35, "ry": 22.0 * 1.35, "wy": 27.0},
	{"bx": 345.0, "by":  42.0, "rx": 24.0 * 1.35, "ry": 19.0 * 1.35, "wy": 31.0},
	{"bx": 238.0, "by": 192.0, "rx": 22.0 * 1.35, "ry": 18.0 * 1.35, "wy": 29.0},
]

# Real Oros Valley trails in Godot (X, Z) coordinates (converted from Blender bx, by -> x=bx, z=-by)
const TRAIL_PATHS_GODOT := [
	# Main North-South Spine: South Plains -> Central Village -> North Meadow -> Glacier Gate
	[Vector2(26.0, 225.0), Vector2(110.0, 70.0), Vector2(36.0, -142.0), Vector2(26.0, -232.0), Vector2(12.0, -272.0)],
	# Glacier Canyon Interior Frost Path -> Frozen Basin Cave
	[Vector2(12.0, -272.0), Vector2(-16.0, -310.0), Vector2(-50.0, -344.0), Vector2(-84.0, -374.0), Vector2(-112.0, -396.0)],
	# North River East Branch to Chief Camp
	[Vector2(36.0, -142.0), Vector2(42.0, -275.0), Vector2(18.0, -385.0)],
	# East-West Spine across River
	[Vector2(-305.0, -285.0), Vector2(-165.0, -75.0), Vector2(-88.0, 85.0), Vector2(110.0, 70.0), Vector2(215.0, 95.0)],
	# NE Hot Springs & SE Canyon Spokes
	[Vector2(110.0, 70.0), Vector2(265.0, -102.0), Vector2(298.0, -280.0)],
	[Vector2(110.0, 70.0), Vector2(235.0, 225.0)],
	# Overlook Bluff Footpath
	[Vector2(110.0, 70.0), Vector2(138.0, 92.0), Vector2(168.0, 72.0)],
]

var main: Node3D = null
var player: CharacterBody3D = null
var game_flow: Node = null

var map_rect: ColorRect = null
var map_shader_mat: ShaderMaterial = null
var icon_layer: Control = null
var compass_font: Font = null

var baked_map_image: Image = null
var baked_map_texture: ImageTexture = null
var is_baked: bool = false

var zoom_wide: bool = false
var target_range_m: float = ZOOM_CLOSE_M
var current_range_m: float = ZOOM_CLOSE_M
var zoom_badge_timer: float = 0.0

var smooth_yaw: float = 0.0
var yaw_initialized: bool = false
var anim_time: float = 0.0
var icon_redraw_accum: float = 0.0
var last_rendered_camps: int = 0
var last_clamped_outpost_id: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = false
	custom_minimum_size = Vector2(MAP_DIAMETER, MAP_DIAMETER)
	size = Vector2(MAP_DIAMETER, MAP_DIAMETER)

	if ResourceLoader.exists("res://assets/ui/fonts/SpecialElite-Regular.ttf"):
		compass_font = load("res://assets/ui/fonts/SpecialElite-Regular.ttf") as Font
	elif ResourceLoader.exists("res://assets/ui/fonts/primal_serif_bold.ttf"):
		compass_font = load("res://assets/ui/fonts/primal_serif_bold.ttf") as Font
	if compass_font == null:
		compass_font = ThemeDB.fallback_font

	_build_map_layer()
	_build_icon_layer()


func _build_map_layer() -> void:
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;

uniform sampler2D map_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 player_uv = vec2(0.5, 0.5);
uniform float cam_yaw = 0.0;
uniform float uv_radius = 0.102539;
uniform float night_factor = 0.0;
uniform float has_map = 0.0;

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
	v += vnoise(p) * 0.58;
	v += vnoise(p * 2.17 + vec2(4.1, 2.3)) * 0.28;
	v += vnoise(p * 4.41 + vec2(-1.7, 5.8)) * 0.14;
	return v;
}

void fragment() {
	vec2 p = UV * 2.0 - vec2(1.0);
	float r = length(p);

	// Organic feathered charcoal/ink edge modulation (no sterile sci-fi circle!)
	float ink_n = (fbm(p * 4.0 + vec2(2.7, 1.9)) - 0.5) * 0.095;
	float fine_n = (vnoise(p * 11.0 + vec2(7.3, -3.2)) - 0.5) * 0.032;
	float eff_r = r + ink_n + fine_n;

	float outer_alpha = 1.0 - smoothstep(0.82, 1.01, eff_r);
	if (outer_alpha <= 0.004) {
		discard;
	}

	float map_mask = 1.0 - smoothstep(0.68, 0.89, eff_r);

	// Rotate world offset by player's camera yaw so Up (-p.y) is always look-forward!
	float c = cos(cam_yaw);
	float s = sin(cam_yaw);
	vec2 world_off_uv = vec2(c * p.x + s * p.y, -s * p.x + c * p.y) * uv_radius;
	vec2 suv = player_uv + world_off_uv;

	vec3 terrain_col = vec3(0.18, 0.17, 0.14);
	if (has_map > 0.5) {
		vec3 sampled = texture(map_tex, clamp(suv, vec2(0.002), vec2(0.998))).rgb;
		float oob = max(
			max(0.0, -suv.x),
			max(max(0.0, suv.x - 1.0), max(max(0.0, -suv.y), max(0.0, suv.y - 1.0)))
		);
		float oob_fade = smoothstep(0.0, 0.035, oob);
		terrain_col = mix(sampled, vec3(0.16, 0.17, 0.17), oob_fade);
	}

	// Earthy Far Cry Primal muted topo contrast so red/gold/teal icons pop razor-sharp
	float lum = dot(terrain_col, vec3(0.299, 0.587, 0.114));
	terrain_col = mix(terrain_col, vec3(lum), 0.15);
	terrain_col *= mix(vec3(0.88, 0.85, 0.79), vec3(0.70, 0.76, 0.86), night_factor * 0.52);

	// Subtle dark inner charcoal smoke rim blending seamlessly into terrain
	vec3 smoke_col = vec3(0.04, 0.035, 0.03);
	vec3 col = mix(smoke_col, terrain_col, map_mask);

	// Soft aged parchment ring whisper inside the smoky rim
	float ring_glow = exp(-pow((eff_r - 0.855) * 40.0, 2.0)) * 0.16;
	col += vec3(0.58, 0.50, 0.36) * ring_glow;

	float final_alpha = mix(outer_alpha * 0.76, 0.92, map_mask) * outer_alpha;
	COLOR = vec4(col, final_alpha);
}
"""
	map_shader_mat = ShaderMaterial.new()
	map_shader_mat.shader = sh

	map_rect = ColorRect.new()
	map_rect.name = "MapSurface"
	map_rect.position = Vector2.ZERO
	map_rect.size = Vector2(MAP_DIAMETER, MAP_DIAMETER)
	map_rect.color = Color.WHITE
	map_rect.material = map_shader_mat
	map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(map_rect)


func _build_icon_layer() -> void:
	icon_layer = Control.new()
	icon_layer.name = "IconLayer"
	icon_layer.position = Vector2.ZERO
	icon_layer.size = Vector2(MAP_DIAMETER, MAP_DIAMETER)
	icon_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_layer.clip_contents = false
	icon_layer.draw.connect(_draw_icons)
	add_child(icon_layer)


func setup(demo_main: Node3D, player_node: CharacterBody3D, flow_node: Node, terrain_mi: MeshInstance3D = null) -> void:
	main = demo_main
	player = player_node
	game_flow = flow_node
	if terrain_mi != null and not is_baked:
		bake_terrain_map(terrain_mi)
	if player != null:
		smooth_yaw = float(player.get("cam_yaw"))
		yaw_initialized = true
	_sync_shader_params()
	if icon_layer != null:
		icon_layer.queue_redraw()


func toggle_zoom() -> bool:
	zoom_wide = not zoom_wide
	target_range_m = ZOOM_WIDE_M if zoom_wide else ZOOM_CLOSE_M
	zoom_badge_timer = 2.0
	if main != null and main.has_method("show_toast"):
		var label_txt: String = "MAP RANGE: WIDE · 210M" if zoom_wide else "MAP RANGE: CLOSE · 105M"
		main.call("show_toast", label_txt, Color(0.95, 0.90, 0.72))
	_sync_shader_params()
	if icon_layer != null:
		icon_layer.queue_redraw()
	return zoom_wide


func set_zoom_wide(wide: bool) -> void:
	zoom_wide = wide
	target_range_m = ZOOM_WIDE_M if zoom_wide else ZOOM_CLOSE_M
	current_range_m = target_range_m
	_sync_shader_params()
	if icon_layer != null:
		icon_layer.queue_redraw()


func get_tracked_camp_count() -> int:
	var n: int = 1 # Làng Trung Tâm Oros
	if game_flow != null:
		var ops: Variant = game_flow.get("outposts")
		if ops is Array:
			for op in ops:
				if is_instance_valid(op):
					n += 1
	return n


# ==============================================================================
# 1-TIME 512x512 OROS TERRAIN MAP BAKE (REAL VERTICES + HILLSHADE + WATER + TRAILS)
# ==============================================================================

func _main_river_bx(by: float) -> float:
	return -24.0 + 66.0 * sin(by * 0.0074 + 0.34) + 0.10 * by


func _trib_river_by(bx: float) -> float:
	return 78.0 + 22.0 * sin((bx - 35.0) * 0.022) + 0.05 * (bx - 35.0)


func bake_terrain_map(terrain_mi: MeshInstance3D) -> bool:
	if terrain_mi == null or terrain_mi.mesh == null:
		return false
	var arrays: Array = terrain_mi.mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return false
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return false
	var has_cols: bool = (arrays[Mesh.ARRAY_COLOR] != null) and not (arrays[Mesh.ARRAY_COLOR] as PackedColorArray).is_empty()
	var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if has_cols else PackedColorArray()

	var is_web_bake: bool = OS.has_feature("web")
	var G: int = 128 if is_web_bake else 256
	var TOTAL_CELLS: int = G * G
	var h_sum := PackedFloat32Array()
	var r_sum := PackedFloat32Array()
	var g_sum := PackedFloat32Array()
	var b_sum := PackedFloat32Array()
	var cnt := PackedInt32Array()
	h_sum.resize(TOTAL_CELLS)
	r_sum.resize(TOTAL_CELLS)
	g_sum.resize(TOTAL_CELLS)
	b_sum.resize(TOTAL_CELLS)
	cnt.resize(TOTAL_CELLS)
	h_sum.fill(0.0)
	r_sum.fill(0.0)
	g_sum.fill(0.0)
	b_sum.fill(0.0)
	cnt.fill(0)

	var gxform: Transform3D = terrain_mi.global_transform
	var scale_to_grid: float = float(G - 1) / WORLD_SIZE
	var vcount: int = verts.size()
	for i in range(vcount):
		var wp: Vector3 = gxform * verts[i]
		var gx: int = clampi(int((wp.x + WORLD_HALF) * scale_to_grid + 0.5), 0, G - 1)
		var gz: int = clampi(int((wp.z + WORLD_HALF) * scale_to_grid + 0.5), 0, G - 1)
		var idx: int = gz * G + gx
		h_sum[idx] += wp.y
		if has_cols:
			var vc: Color = cols[i]
			r_sum[idx] += vc.r
			g_sum[idx] += vc.g
			b_sum[idx] += vc.b
		else:
			r_sum[idx] += 0.34
			g_sum[idx] += 0.38
			b_sum[idx] += 0.24
		cnt[idx] += 1

	# Average populated cells & restore sRGB gamma on glTF linear vertex colors
	const INV_GAMMA := 1.0 / 2.2
	for idx in range(TOTAL_CELLS):
		var c: int = cnt[idx]
		if c > 0:
			var inv_c: float = 1.0 / float(c)
			h_sum[idx] *= inv_c
			r_sum[idx] = pow(maxf(r_sum[idx] * inv_c, 0.0), INV_GAMMA)
			g_sum[idx] = pow(maxf(g_sum[idx] * inv_c, 0.0), INV_GAMMA)
			b_sum[idx] = pow(maxf(b_sum[idx] * inv_c, 0.0), INV_GAMMA)

	# Fast hole-fill (up to 4 passes) so every grid cell has clean interpolated height & biome color
	for _pass in range(4):
		var filled_any: bool = false
		var new_h := h_sum.duplicate()
		var new_r := r_sum.duplicate()
		var new_g := g_sum.duplicate()
		var new_b := b_sum.duplicate()
		var new_c := cnt.duplicate()
		for gz in range(G):
			var row: int = gz * G
			for gx in range(G):
				var idx: int = row + gx
				if cnt[idx] > 0:
					continue
				var sh: float = 0.0
				var sr: float = 0.0
				var sg: float = 0.0
				var sb: float = 0.0
				var n_ok: int = 0
				if gx > 0 and cnt[idx - 1] > 0:
					sh += h_sum[idx - 1]; sr += r_sum[idx - 1]; sg += g_sum[idx - 1]; sb += b_sum[idx - 1]; n_ok += 1
				if gx < G - 1 and cnt[idx + 1] > 0:
					sh += h_sum[idx + 1]; sr += r_sum[idx + 1]; sg += g_sum[idx + 1]; sb += b_sum[idx + 1]; n_ok += 1
				if gz > 0 and cnt[idx - G] > 0:
					sh += h_sum[idx - G]; sr += r_sum[idx - G]; sg += g_sum[idx - G]; sb += b_sum[idx - G]; n_ok += 1
				if gz < G - 1 and cnt[idx + G] > 0:
					sh += h_sum[idx + G]; sr += r_sum[idx + G]; sg += g_sum[idx + G]; sb += b_sum[idx + G]; n_ok += 1
				if n_ok > 0:
					var inv_n: float = 1.0 / float(n_ok)
					new_h[idx] = sh * inv_n
					new_r[idx] = sr * inv_n
					new_g[idx] = sg * inv_n
					new_b[idx] = sb * inv_n
					new_c[idx] = 1
					filled_any = true
		h_sum = new_h
		r_sum = new_r
		g_sum = new_g
		b_sum = new_b
		cnt = new_c
		if not filled_any:
			break

	# 1. Bake NW-lit hillshaded terrain relief into 256x256 RGB8 Image
	var low_buf := PackedByteArray()
	low_buf.resize(TOTAL_CELLS * 3)
	var sun_l := Vector3(-0.62, 0.56, -0.55).normalized()
	var cell_step: float = WORLD_SIZE / float(G - 1)
	var inv_2step: float = 1.0 / (2.0 * cell_step)

	for gz in range(G):
		var gz_u: int = maxi(gz - 1, 0)
		var gz_d: int = mini(gz + 1, G - 1)
		var row: int = gz * G
		for gx in range(G):
			var gx_l: int = maxi(gx - 1, 0)
			var gx_r: int = mini(gx + 1, G - 1)
			var idx: int = row + gx
			var h_c: float = h_sum[idx]
			var dhdx: float = (h_sum[row + gx_r] - h_sum[row + gx_l]) * inv_2step
			var dhdz: float = (h_sum[gz_d * G + gx] - h_sum[gz_u * G + gx]) * inv_2step
			var inv_nlen: float = 1.0 / sqrt(dhdx * dhdx + 1.0 + dhdz * dhdz)
			var ndotl: float = clampf((-dhdx * sun_l.x + sun_l.y - dhdz * sun_l.z) * inv_nlen, 0.0, 1.0)
			var slope: float = 1.0 - inv_nlen

			# Rich directional NW hillshade + steep cliff/ridge emphasis + faint 16m topo contours
			var shade: float = lerpf(0.50, 1.32, ndotl) * lerpf(1.0, 0.78, clampf(slope * 2.4, 0.0, 1.0))
			var cmod: float = fposmod(h_c, 16.0)
			if cmod < 0.72 or cmod > 15.28:
				shade *= 0.90

			var cr: float = r_sum[idx]
			var cg: float = g_sum[idx]
			var cb: float = b_sum[idx]
			# Subtle elevation tinting: deepen low valleys, crisp alpine snow/ice peaks
			var elev_t: float = clampf((h_c - 10.0) / 110.0, 0.0, 1.0)
			var bi: int = idx * 3
			low_buf[bi]     = int(clampf(cr * shade * lerpf(0.92, 1.08, elev_t), 0.0, 1.0) * 255.0)
			low_buf[bi + 1] = int(clampf(cg * shade * lerpf(0.93, 1.08, elev_t), 0.0, 1.0) * 255.0)
			low_buf[bi + 2] = int(clampf(cb * shade * lerpf(0.90, 1.12, elev_t), 0.0, 1.0) * 255.0)

	var img := Image.create_from_data(G, G, false, Image.FORMAT_RGB8, low_buf)
	img.resize(bake_size, bake_size, Image.INTERPOLATE_BILINEAR)

	# 2. Paint all real water bodies (Oros River, Central Lake around Island, Peat Marsh, Hot Springs)
	var hi_buf: PackedByteArray = img.get_data()
	var is_water_mask := PackedByteArray()
	is_water_mask.resize(bake_size * bake_size)
	is_water_mask.fill(0)

	for py in range(bake_size):
		var wz: float = -WORLD_HALF + (float(py) + 0.5) * (WORLD_SIZE / float(bake_size))
		var by: float = -wz
		var riv_bx: float = _main_river_bx(by)
		var in_main_y: bool = (by >= -475.0 and by <= 475.0)
		var gz_h: int = clampi(py >> 1, 0, G - 1)
		var h_row: int = gz_h * G
		var p_row: int = py * bake_size
		for px in range(bake_size):
			var wx: float = -WORLD_HALF + (float(px) + 0.5) * (WORLD_SIZE / float(bake_size))
			var bx: float = wx

			var wtype: int = 0 # 0=land, 1=river/lake, 2=marsh, 3=hotspring
			var wy: float = -9999.0

			# Geothermal Hot Springs (East)
			if bx > 200.0 and by > 0.0 and by < 235.0:
				for hs in HOT_SPRING_SPECS:
					var dx: float = (bx - float(hs["bx"])) / float(hs["rx"])
					var dy: float = (by - float(hs["by"])) / float(hs["ry"])
					if dx * dx + dy * dy <= 1.0:
						wtype = 3
						wy = float(hs["wy"])
						break

			# Main Oros River, Central Lake & East Tributary
			if wtype == 0:
				if in_main_y and absf(bx - riv_bx) <= 38.0:
					wtype = 1
					wy = WATER_LEVEL
				else:
					var lx: float = (bx - CENTRAL_LAKE_SPEC.x) / CENTRAL_LAKE_SPEC.z
					var ly: float = (by - CENTRAL_LAKE_SPEC.y) / CENTRAL_LAKE_SPEC.w
					if lx * lx + ly * ly <= 1.0:
						wtype = 1
						wy = WATER_LEVEL
					elif bx >= 25.0 and bx <= 275.0 and absf(by - _trib_river_by(bx)) <= 22.0:
						wtype = 1
						wy = WATER_LEVEL

			# SW Peat Marsh Lagoons
			if wtype == 0 and bx < 20.0 and by < -140.0:
				for ml in MARSH_LAGOON_SPECS:
					var mx: float = (bx - ml.x) / ml.z
					var my: float = (by - ml.y) / ml.w
					if mx * mx + my * my <= 1.0:
						wtype = 2
						wy = MARSH_WATER_LEVEL
						break

			if wtype == 0:
				continue

			var h_pix: float = h_sum[h_row + clampi(px >> 1, 0, G - 1)]
			var depth: float = wy - h_pix
			if wtype == 3:
				if depth < -1.15:
					continue
			elif depth < -0.55:
				# Keeps Central Island & elevated riverbanks dry on the minimap!
				continue

			var pidx: int = p_row + px
			var bi: int = pidx * 3
			var blend_w: float = clampf((depth + 0.55) / 1.35, 0.0, 1.0)
			var wc: Color
			if wtype == 1:
				var deep_t: float = clampf(depth / 3.0, 0.0, 1.0)
				wc = Color(0.24, 0.45, 0.52).lerp(Color(0.12, 0.29, 0.40), deep_t)
			elif wtype == 2:
				wc = Color(0.20, 0.30, 0.24)
			else:
				wc = Color(0.24, 0.58, 0.59)

			var or_f: float = float(hi_buf[bi]) / 255.0
			var og_f: float = float(hi_buf[bi + 1]) / 255.0
			var ob_f: float = float(hi_buf[bi + 2]) / 255.0
			hi_buf[bi]     = int(clampf(lerpf(or_f, wc.r, blend_w * 0.88), 0.0, 1.0) * 255.0)
			hi_buf[bi + 1] = int(clampf(lerpf(og_f, wc.g, blend_w * 0.88), 0.0, 1.0) * 255.0)
			hi_buf[bi + 2] = int(clampf(lerpf(ob_f, wc.b, blend_w * 0.88), 0.0, 1.0) * 255.0)
			if blend_w > 0.45:
				is_water_mask[pidx] = 1

	# 3. Paint crisp dirt trails (Làng Oros <-> Outposts <-> Glacier Canyon) in 2 seamless passes!
	var trail_col := Color(0.70, 0.58, 0.40)
	# Pass 3a: subtle dark earth shoulders across all segments (so junctions merge cleanly!)
	for path in TRAIL_PATHS_GODOT:
		for s_i in range(path.size() - 1):
			var a: Vector2 = _world_to_bake_px(path[s_i])
			var b: Vector2 = _world_to_bake_px(path[s_i + 1])
			_paint_trail_segment(hi_buf, is_water_mask, a, b, 2.3, trail_col, true)
	# Pass 3b: warm ochre packed-earth trail centers on top
	for path in TRAIL_PATHS_GODOT:
		for s_i in range(path.size() - 1):
			var a: Vector2 = _world_to_bake_px(path[s_i])
			var b: Vector2 = _world_to_bake_px(path[s_i + 1])
			_paint_trail_segment(hi_buf, is_water_mask, a, b, 2.3, trail_col, false)

	baked_map_image = Image.create_from_data(bake_size, bake_size, false, Image.FORMAT_RGB8, hi_buf)
	baked_map_image.generate_mipmaps()
	baked_map_texture = ImageTexture.create_from_image(baked_map_image)
	is_baked = true

	if map_shader_mat != null:
		map_shader_mat.set_shader_parameter("map_tex", baked_map_texture)
		map_shader_mat.set_shader_parameter("has_map", 1.0)
	print("FAR CRY MINIMAP BAKED: size=", baked_map_image.get_width(), "x", baked_map_image.get_height(), " verts=", vcount)
	return true


func _world_to_bake_px(w_xz: Vector2) -> Vector2:
	var u: float = (w_xz.x + WORLD_HALF) / WORLD_SIZE
	var v: float = (w_xz.y + WORLD_HALF) / WORLD_SIZE
	return Vector2(u * float(bake_size - 1), v * float(bake_size - 1))


func _paint_trail_segment(buf: PackedByteArray, water_mask: PackedByteArray, a: Vector2, b: Vector2, half_w: float, col: Color, edge_pass: bool) -> void:
	var pad: int = int(ceil(half_w + 1.5))
	var x0: int = maxi(0, int(floor(minf(a.x, b.x))) - pad)
	var x1: int = mini(bake_size - 1, int(ceil(maxf(a.x, b.x))) + pad)
	var y0: int = maxi(0, int(floor(minf(a.y, b.y))) - pad)
	var y1: int = mini(bake_size - 1, int(ceil(maxf(a.y, b.y))) + pad)
	var ab: Vector2 = b - a
	var ab_len2: float = maxf(ab.length_squared(), 0.0001)
	var outer_r: float = half_w + 1.1

	for py in range(y0, y1 + 1):
		var row: int = py * bake_size
		for px in range(x0, x1 + 1):
			var pidx: int = row + px
			if water_mask[pidx] != 0:
				continue
			var pt := Vector2(float(px), float(py))
			var t: float = clampf((pt - a).dot(ab) / ab_len2, 0.0, 1.0)
			var d: float = pt.distance_to(a + ab * t)
			if d > outer_r:
				continue
			var bi: int = pidx * 3
			var cr: float = float(buf[bi]) / 255.0
			var cg: float = float(buf[bi + 1]) / 255.0
			var cb: float = float(buf[bi + 2]) / 255.0
			if edge_pass:
				if d > half_w * 0.75:
					var ew: float = (1.0 - clampf((d - half_w * 0.75) / (outer_r - half_w * 0.75), 0.0, 1.0)) * 0.22
					cr *= (1.0 - ew)
					cg *= (1.0 - ew)
					cb *= (1.0 - ew)
			else:
				if d <= half_w:
					var w: float = (1.0 - smoothstep(half_w * 0.45, half_w, d)) * 0.62
					cr = lerpf(cr, col.r, w)
					cg = lerpf(cg, col.g, w)
					cb = lerpf(cb, col.b, w)
			buf[bi]     = int(clampf(cr, 0.0, 1.0) * 255.0)
			buf[bi + 1] = int(clampf(cg, 0.0, 1.0) * 255.0)
			buf[bi + 2] = int(clampf(cb, 0.0, 1.0) * 255.0)


# ==============================================================================
# LIVE UPDATE & TACTICAL VECTOR ICON RENDERING
# ==============================================================================

func _process(delta: float) -> void:
	var raw_dt: float = delta / maxf(Engine.time_scale, 0.05)
	anim_time += raw_dt

	var should_hide: bool = false
	if main != null and bool(main.get("wheel_open")):
		should_hide = true
	if player != null and (bool(player.get("is_dead")) or bool(player.get("is_resting"))):
		should_hide = true
	if game_flow != null and int(game_flow.get("session_state")) != 0:
		should_hide = true
	visible = not should_hide
	if not visible or player == null:
		return

	var target_yaw: float = float(player.get("cam_yaw"))
	if not yaw_initialized:
		smooth_yaw = target_yaw
		yaw_initialized = true
	else:
		smooth_yaw = lerp_angle(smooth_yaw, target_yaw, clampf(raw_dt * 18.0, 0.0, 1.0))

	current_range_m = lerpf(current_range_m, target_range_m, clampf(raw_dt * 10.0, 0.0, 1.0))
	if zoom_badge_timer > 0.0:
		zoom_badge_timer = maxf(0.0, zoom_badge_timer - raw_dt)

	_sync_shader_params()
	# Throttle 2D vector icon redraws (PC: 20Hz; Web: 8Hz to ease Chrome single-thread CPU!)
	icon_redraw_accum += raw_dt
	var icon_interval: float = 0.125 if OS.has_feature("web") else 0.05
	if icon_layer != null and icon_redraw_accum >= icon_interval:
		icon_redraw_accum = 0.0
		icon_layer.queue_redraw()


func _sync_shader_params() -> void:
	if map_shader_mat == null or player == null:
		return
	var ppos: Vector3 = player.global_position
	var pu: float = (ppos.x + WORLD_HALF) / WORLD_SIZE
	var pv: float = (ppos.z + WORLD_HALF) / WORLD_SIZE
	var nf: float = float(main.get("cur_night_factor")) if main != null else 0.0
	map_shader_mat.set_shader_parameter("player_uv", Vector2(pu, pv))
	map_shader_mat.set_shader_parameter("cam_yaw", smooth_yaw)
	map_shader_mat.set_shader_parameter("uv_radius", current_range_m / WORLD_SIZE)
	map_shader_mat.set_shader_parameter("night_factor", nf)


func _world_delta_to_map(dx: float, dz: float, c_yaw: float, s_yaw: float, px_per_m: float) -> Vector2:
	# Right = (cos(yaw), -sin(yaw)), Forward = (-sin(yaw), -cos(yaw)); Screen Up = -Y
	var map_r: float = dx * c_yaw - dz * s_yaw
	var map_f: float = -dx * s_yaw - dz * c_yaw
	return Vector2(map_r * px_per_m, -map_f * px_per_m)


func _draw_icons() -> void:
	if icon_layer == null or player == null:
		return
	var center := Vector2(MAP_RADIUS, MAP_RADIUS)
	var ppos: Vector3 = player.global_position
	var c_yaw: float = cos(smooth_yaw)
	var s_yaw: float = sin(smooth_yaw)
	var px_per_m: float = MAP_RADIUS / maxf(current_range_m, 1.0)
	var clip_r: float = MAP_RADIUS - 12.0
	var clamp_r: float = MAP_RADIUS - 10.0
	var night_f: float = float(main.get("cur_night_factor")) if main != null else 0.0

	# 1. WILDLIFE (Goats <=65m, Giants <=95m, Predators <=95m — earthy restrained tones!)
	if main != null:
		var w_entries: Variant = main.get("wildlife_entries")
		if w_entries is Array:
			var max_w2: float = WILDLIFE_RADAR_RANGE * WILDLIFE_RADAR_RANGE
			var max_g2: float = GOAT_RADAR_RANGE * GOAT_RADAR_RANGE
			for e in w_entries:
				var wn: Variant = e.get("node", null)
				if not (wn is Node3D) or not is_instance_valid(wn):
					continue
				var mob := wn as Node3D
				if bool(mob.get_meta("is_dead", false)):
					continue
				var wp: Vector3 = mob.global_position
				var dx: float = wp.x - ppos.x
				var dz: float = wp.z - ppos.z
				var d2: float = dx * dx + dz * dz
				if d2 > max_w2:
					continue
				var species: String = String(e.get("species", ""))
				if species == "goat" and d2 > max_g2:
					continue
				var rel: Vector2 = _world_delta_to_map(dx, dz, c_yaw, s_yaw, px_per_m)
				if rel.length() > clip_r:
					continue
				var pt: Vector2 = center + rel
				var role: String = String(e.get("role", ""))
				if species == "goat":
					icon_layer.draw_circle(pt, 3.0, Color(0.05, 0.04, 0.03, 0.72))
					icon_layer.draw_circle(pt, 2.0, Color(0.92, 0.87, 0.74, 0.82))
				elif species == "mammoth" or species == "rhino":
					var sz: float = 5.0 if species == "mammoth" else 4.1
					_draw_diamond(pt, sz + 1.2, Color(0.04, 0.06, 0.06, 0.88))
					_draw_diamond(pt, sz, Color(0.34, 0.80, 0.74, 0.92))
				elif role == "predator":
					var hunting_pulse: float = 0.0
					if night_f >= 0.45 or String(e.get("state", "")) in ["pounce", "retaliate", "hunt", "chase"]:
						hunting_pulse = 0.5 + 0.5 * sin(anim_time * 7.5 + wp.x * 0.1)
					# Restrained deep crimson-rust predator diamond (no loud flat orange triangle!)
					var pcol: Color = Color(0.76, 0.22, 0.18, 0.92).lerp(Color(0.94, 0.28, 0.20, 1.0), hunting_pulse * 0.60)
					var psz: float = 4.1 + hunting_pulse * 0.65
					_draw_diamond(pt, psz + 1.0, Color(0.05, 0.02, 0.02, 0.85))
					_draw_diamond(pt, psz, pcol)

	# 2. UDAM ENEMIES (within ~110m — directional facing arrow for stealth & combat!)
	# Hardcore / Ironman mode hides normal Krok enemy arrows from the minimap (only Boss Skull shows!)
	var hide_enemy_radar: bool = (game_flow != null and game_flow.has_method("is_hardcore_rules") and bool(game_flow.call("is_hardcore_rules")))
	var max_u2: float = UDAM_RADAR_RANGE * UDAM_RADAR_RANGE
	for en_node in get_tree().get_nodes_in_group("demo_enemies"):
		if not (en_node is Node3D) or not is_instance_valid(en_node):
			continue
		var en := en_node as Node3D
		if bool(en.get_meta("is_dead", false)):
			continue
		var is_boss_e: bool = bool(en.get_meta("is_boss", false))
		if hide_enemy_radar and not is_boss_e:
			continue
		var ep: Vector3 = en.global_position
		var dx: float = ep.x - ppos.x
		var dz: float = ep.z - ppos.z
		var d2: float = dx * dx + dz * dz
		var radar_lim2: float = (165.0 * 165.0) if is_boss_e else max_u2
		if d2 > radar_lim2:
			continue
		var rel: Vector2 = _world_delta_to_map(dx, dz, c_yaw, s_yaw, px_per_m)
		if rel.length() > clip_r:
			continue
		var pt: Vector2 = center + rel
		# Udam forward direction in world XZ is +basis.z = (sin(rot.y), cos(rot.y))
		var efwd_w: Vector3 = en.global_transform.basis.z
		var efwd_map: Vector2 = _world_delta_to_map(efwd_w.x, efwd_w.z, c_yaw, s_yaw, 1.0)
		var dir2: Vector2 = efwd_map.normalized() if efwd_map.length_squared() > 0.0001 else Vector2(0.0, -1.0)
		var threat: int = int(en.call("get_threat_level")) if en.has_method("get_threat_level") else 0
		var is_tanker: bool = String(en.get_meta("enemy_class", "")) == "tanker"
		var is_elite: bool = bool(en.get_meta("is_elite_tanker", false))
		if is_boss_e:
			# Iconic horned Warlord Skull marker for Final Boss Kravn!
			var bp: float = 0.5 + 0.5 * sin(anim_time * 7.0)
			icon_layer.draw_circle(pt, 10.6 + bp * 1.8, Color(0.96, 0.16, 0.12, 0.32))
			_draw_minimap_skull(pt, 0.92, Color(0.96, 0.22, 0.14, 1.0), Color(0.98, 0.95, 0.86, 1.0), Color(1.0, 0.34, 0.12, 1.0))
			continue
		var arrow_sz: float = 7.0 if is_elite else (6.2 if is_tanker else 4.9)
		var fill_col: Color
		if threat >= 2:
			var pulse_r: float = 0.5 + 0.5 * sin(anim_time * 10.0)
			fill_col = Color(1.0, 0.20, 0.14, 1.0).lerp(Color(1.0, 0.45, 0.25, 1.0), pulse_r * 0.35)
			icon_layer.draw_circle(pt, arrow_sz + 1.4, Color(1.0, 0.18, 0.12, 0.26 * (0.6 + 0.4 * pulse_r)))
		elif threat == 1:
			fill_col = Color(0.88, 0.76, 0.44, 0.96)
		else:
			fill_col = Color(0.84, 0.22, 0.16, 0.94) if is_elite else Color(0.74, 0.17, 0.14, 0.88)
		_draw_directional_arrow(pt, dir2, arrow_sz + 1.5, Color(1.0, 0.78, 0.36, 0.92) if is_elite else Color(0.05, 0.02, 0.02, 0.94))
		_draw_directional_arrow(pt, dir2, arrow_sz, fill_col)

	# 3. OROS VILLAGE & ALL 22 OUTPOSTS + EDGE CLAMP FOR NEAREST UNCAPTURED CAMP
	last_rendered_camps = 0
	last_clamped_outpost_id = ""

	# 3a. Oros Village (Friendly home base campfire!)
	var v_rel: Vector2 = _world_delta_to_map(VILLAGE_POS.x - ppos.x, VILLAGE_POS.z - ppos.z, c_yaw, s_yaw, px_per_m)
	if v_rel.length() <= clip_r:
		_draw_friendly_campfire_icon(center + v_rel, true)
	last_rendered_camps += 1

	# 3b. Outposts from GameFlow
	var nearest_uncap: Node = null
	var nearest_uncap_d2: float = INF
	var nearest_uncap_rel := Vector2.ZERO
	var nearest_uncap_state: int = 0

	if game_flow != null:
		var ops: Variant = game_flow.get("outposts")
		if ops is Array:
			for op in ops:
				if not is_instance_valid(op):
					continue
				last_rendered_camps += 1
				var cpos: Vector3 = op.get("campfire_pos")
				if cpos == Vector3.ZERO:
					cpos = op.get("center_pos")
				var op_state: int = int(op.get("state"))
				var dx: float = cpos.x - ppos.x
				var dz: float = cpos.z - ppos.z
				var d2: float = dx * dx + dz * dz
				var rel: Vector2 = _world_delta_to_map(dx, dz, c_yaw, s_yaw, px_per_m)

				if rel.length() <= clip_r:
					var pt: Vector2 = center + rel
					var is_boss_camp: bool = (String(op.get("outpost_id")) == "glacier_canyon")
					if op_state == 3: # CAPTURED
						_draw_friendly_campfire_icon(pt, false)
					elif op_state == 2: # CLEARED_UNLIT -> Golden flame + 4 target brackets [ 🔥 ]
						_draw_cleared_unlit_icon(pt)
					elif is_boss_camp: # Boss Citadel outpost -> Warlord Skull icon!
						var bp_c: float = 0.5 + 0.5 * sin(anim_time * 6.0)
						icon_layer.draw_circle(pt, 10.2 + bp_c * 1.6, Color(0.94, 0.16, 0.12, 0.28))
						_draw_minimap_skull(pt, 0.88, Color(0.94, 0.18, 0.12, 1.0), Color(0.98, 0.95, 0.86, 1.0), Color(1.0, 0.32, 0.12, 1.0))
					else: # HOSTILE (0) or ALERTED (1)
						_draw_hostile_camp_icon(pt, op_state == 1, 1.0)
				elif op_state != 3:
					# Candidate for edge-clamping nearest uncaptured outpost on perimeter!
					# Prioritize CLEARED_UNLIT within reasonable distance or strictly nearest uncaptured camp
					var eff_d2: float = d2 * (0.25 if op_state == 2 else 1.0)
					if eff_d2 < nearest_uncap_d2:
						nearest_uncap_d2 = eff_d2
						nearest_uncap = op
						nearest_uncap_rel = rel
						nearest_uncap_state = op_state

	# Edge-clamp nearest uncaptured outpost onto outer rim with directional bracket!
	if nearest_uncap != null and nearest_uncap_rel.length_squared() > 0.01:
		var dir_c: Vector2 = nearest_uncap_rel.normalized()
		var edge_pt: Vector2 = center + dir_c * clamp_r
		last_clamped_outpost_id = String(nearest_uncap.get("outpost_id"))
		if nearest_uncap_state == 2:
			_draw_cleared_unlit_icon(edge_pt, 0.85)
		elif last_clamped_outpost_id == "glacier_canyon":
			_draw_minimap_skull(edge_pt, 0.78, Color(0.94, 0.18, 0.12, 1.0), Color(0.98, 0.95, 0.86, 1.0), Color(1.0, 0.32, 0.12, 1.0))
		else:
			_draw_hostile_camp_icon(edge_pt, nearest_uncap_state == 1, 0.82)
		# Outward directional bracket chevron pointing toward the camp!
		var tip: Vector2 = edge_pt + dir_c * 11.5
		var perp := Vector2(-dir_c.y, dir_c.x)
		var b_l: Vector2 = tip - dir_c * 4.5 + perp * 4.8
		var b_r: Vector2 = tip - dir_c * 4.5 - perp * 4.8
		var br_col: Color = Color(1.0, 0.88, 0.24, 0.96) if nearest_uncap_state == 2 else Color(0.98, 0.28, 0.20, 0.95)
		icon_layer.draw_polyline(PackedVector2Array([b_l, tip, b_r]), Color(0.05, 0.02, 0.02, 0.92), 3.6, true)
		icon_layer.draw_polyline(PackedVector2Array([b_l, tip, b_r]), br_col, 1.8, true)

	# 3c. USER RIGHT-CLICK WAYPOINT GUIDANCE (pulsing golden diamond + dashed trail!)
	if main != null and main.has_method("get_active_waypoint"):
		var awp: Dictionary = main.call("get_active_waypoint")
		if not awp.is_empty():
			var wpos_u: Vector3 = awp.get("pos", Vector3.ZERO)
			var w_rel: Vector2 = _world_delta_to_map(wpos_u.x - ppos.x, wpos_u.z - ppos.z, c_yaw, s_yaw, px_per_m)
			var w_len: float = w_rel.length()
			var w_clamped: bool = w_len > clamp_r
			var w_dir: Vector2 = w_rel.normalized() if w_len > 0.01 else Vector2(0.0, -1.0)
			var w_pt: Vector2 = (center + w_dir * clamp_r) if w_clamped else (center + w_rel)
			# Golden dotted guidance line from player arrow toward selected outpost!
			var trail_end: float = minf(w_len - 10.0, clamp_r - 10.0)
			var step_t: float = 12.0
			var d_t: float = 14.0
			while d_t < trail_end:
				var dp: Vector2 = center + w_dir * d_t
				icon_layer.draw_circle(dp, 2.2, Color(0.05, 0.03, 0.01, 0.82))
				icon_layer.draw_circle(dp, 1.4, Color(1.0, 0.88, 0.28, 0.92))
				d_t += step_t
			# Pulsing golden diamond beacon on minimap
			var wp_p: float = 0.5 + 0.5 * sin(anim_time * 6.5)
			icon_layer.draw_circle(w_pt, 9.5 + wp_p * 2.2, Color(1.0, 0.84, 0.22, 0.34))
			_draw_diamond(w_pt, 8.2, Color(0.05, 0.03, 0.01, 0.96))
			_draw_diamond(w_pt, 6.4, Color(1.0, 0.88, 0.26, 1.0))
			icon_layer.draw_circle(w_pt, 2.0, Color(1.0, 0.99, 0.86, 1.0))
			if w_clamped:
				var w_tip: Vector2 = w_pt + w_dir * 12.5
				var w_perp := Vector2(-w_dir.y, w_dir.x)
				var wl: Vector2 = w_tip - w_dir * 4.8 + w_perp * 5.0
				var wr: Vector2 = w_tip - w_dir * 4.8 - w_perp * 5.0
				icon_layer.draw_polyline(PackedVector2Array([wl, w_tip, wr]), Color(0.05, 0.03, 0.01, 0.94), 3.8, true)
				icon_layer.draw_polyline(PackedVector2Array([wl, w_tip, wr]), Color(1.0, 0.90, 0.30, 1.0), 2.0, true)

	# 4. COMPASS 'N' RUNNING AROUND OUTER RIM (World North = (0, -1))
	var north_dir := Vector2(s_yaw, -c_yaw)
	var north_pos: Vector2 = center + north_dir * (MAP_RADIUS - 5.0)
	icon_layer.draw_circle(north_pos, 8.8, Color(0.05, 0.04, 0.03, 0.90))
	icon_layer.draw_arc(north_pos, 8.8, 0.0, TAU, 20, Color(0.72, 0.64, 0.48, 0.58), 1.1, true)
	if compass_font != null:
		var fsize: int = 12
		var tsz: Vector2 = compass_font.get_string_size("N", HORIZONTAL_ALIGNMENT_CENTER, -1, fsize)
		var ascent: float = compass_font.get_ascent(fsize)
		var text_pos := Vector2(north_pos.x - tsz.x * 0.5, north_pos.y + ascent * 0.42)
		icon_layer.draw_string(compass_font, text_pos + Vector2(1.0, 1.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.02, 0.02, 0.02, 0.95))
		icon_layer.draw_string(compass_font, text_pos, "N", HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.98, 0.94, 0.84, 1.0))

	# 5. PLAYER BONE ARROWHEAD (CENTER, POINTING STRAIGHT UP!)
	var p_outer := PackedVector2Array([
		center + Vector2(0.0, -9.8),
		center + Vector2(7.0, 7.2),
		center + Vector2(0.0, 3.6),
		center + Vector2(-7.0, 7.2),
	])
	var p_inner := PackedVector2Array([
		center + Vector2(0.0, -7.6),
		center + Vector2(5.1, 5.4),
		center + Vector2(0.0, 2.2),
		center + Vector2(-5.1, 5.4),
	])
	icon_layer.draw_colored_polygon(p_outer, Color(0.04, 0.03, 0.02, 0.96))
	icon_layer.draw_colored_polygon(p_inner, Color(0.98, 0.96, 0.91, 1.0))

	# 6. BRIEF ZOOM RANGE INDICATOR AFTER PRESSING [B]
	if zoom_badge_timer > 0.0 and compass_font != null:
		var z_alpha: float = clampf(zoom_badge_timer / 0.5, 0.0, 1.0)
		var z_txt: String = "210m" if zoom_wide else "105m"
		var z_pos := Vector2(MAP_DIAMETER - 36.0, MAP_DIAMETER - 6.0)
		icon_layer.draw_string(compass_font, z_pos + Vector2(1, 1), z_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.03, 0.02, 0.02, 0.9 * z_alpha))
		icon_layer.draw_string(compass_font, z_pos, z_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.96, 0.90, 0.72, 0.95 * z_alpha))


# ==============================================================================
# PROCEDURAL VECTOR GLYPH HELPERS (FAR CRY PRIMAL ICONOGRAPHY)
# ==============================================================================

func _draw_diamond(pt: Vector2, r: float, col: Color) -> void:
	icon_layer.draw_colored_polygon(PackedVector2Array([
		pt + Vector2(0.0, -r),
		pt + Vector2(r * 0.82, 0.0),
		pt + Vector2(0.0, r),
		pt + Vector2(-r * 0.82, 0.0),
	]), col)


func _draw_up_triangle(pt: Vector2, r: float, col: Color) -> void:
	icon_layer.draw_colored_polygon(PackedVector2Array([
		pt + Vector2(0.0, -r),
		pt + Vector2(r * 0.92, r * 0.76),
		pt + Vector2(-r * 0.92, r * 0.76),
	]), col)


func _draw_directional_arrow(pt: Vector2, dir: Vector2, sz: float, col: Color) -> void:
	var perp := Vector2(-dir.y, dir.x)
	var poly := PackedVector2Array([
		pt + dir * sz,
		pt - dir * (sz * 0.72) + perp * (sz * 0.68),
		pt - dir * (sz * 0.30),
		pt - dir * (sz * 0.72) - perp * (sz * 0.68),
	])
	icon_layer.draw_colored_polygon(poly, col)


func _draw_flame_glyph(pt: Vector2, sc: float, col: Color) -> void:
	var poly := PackedVector2Array([
		pt + Vector2(0.0, -5.6 * sc),
		pt + Vector2(2.4 * sc, -1.6 * sc),
		pt + Vector2(3.8 * sc, 1.4 * sc),
		pt + Vector2(2.4 * sc, 4.4 * sc),
		pt + Vector2(0.0, 5.2 * sc),
		pt + Vector2(-2.4 * sc, 4.4 * sc),
		pt + Vector2(-3.8 * sc, 1.4 * sc),
		pt + Vector2(-2.2 * sc, -1.8 * sc),
	])
	icon_layer.draw_colored_polygon(poly, col)


func _draw_hostile_camp_icon(pt: Vector2, alerted: bool, sc: float = 1.0) -> void:
	var r: float = 7.6 * sc
	if alerted:
		var pulse: float = 0.5 + 0.5 * sin(anim_time * 9.0)
		icon_layer.draw_circle(pt, r + 2.8 + pulse * 2.2, Color(1.0, 0.22, 0.14, 0.34 * (1.0 - pulse * 0.4)))
	icon_layer.draw_circle(pt, r + 1.4, Color(0.05, 0.02, 0.02, 0.94))
	var bg_col: Color = Color(0.84, 0.16, 0.12, 0.98) if alerted else Color(0.62, 0.12, 0.10, 0.96)
	icon_layer.draw_circle(pt, r, bg_col)
	_draw_flame_glyph(pt, 0.92 * sc, Color(0.99, 0.97, 0.92, 1.0))


func _draw_cleared_unlit_icon(pt: Vector2, sc: float = 1.0) -> void:
	var pulse: float = 0.5 + 0.5 * sin(anim_time * 6.5)
	var br: float = (9.5 + pulse * 1.4) * sc
	var arm: float = 3.8 * sc
	var bcol := Color(1.0, 0.90, 0.28, 0.96)
	var scol := Color(0.05, 0.03, 0.01, 0.90)

	# Soft warm golden halo + dark backing + golden flame
	icon_layer.draw_circle(pt, 8.2 * sc, Color(1.0, 0.78, 0.18, 0.25 + 0.15 * pulse))
	icon_layer.draw_circle(pt, 6.4 * sc, Color(0.07, 0.05, 0.02, 0.90))
	_draw_flame_glyph(pt, 1.02 * sc, Color(1.0, 0.86, 0.20, 1.0))
	_draw_flame_glyph(pt + Vector2(0.0, 1.0 * sc), 0.52 * sc, Color(1.0, 0.98, 0.78, 1.0))

	# 4 corner target brackets [ 🔥 ] matching Far Cry Primal reference!
	var corners := [
		[Vector2(-br, -br + arm), Vector2(-br, -br), Vector2(-br + arm, -br)],
		[Vector2(br - arm, -br),  Vector2(br, -br),  Vector2(br, -br + arm)],
		[Vector2(br, br - arm),   Vector2(br, br),   Vector2(br - arm, br)],
		[Vector2(-br + arm, br),  Vector2(-br, br),  Vector2(-br, br - arm)],
	]
	for cpts in corners:
		var arr := PackedVector2Array([pt + cpts[0], pt + cpts[1], pt + cpts[2]])
		icon_layer.draw_polyline(arr, scol, 3.2, false)
		icon_layer.draw_polyline(arr, bcol, 1.6, false)


func _draw_friendly_campfire_icon(pt: Vector2, is_village: bool) -> void:
	var r: float = 7.4 if is_village else 6.8
	icon_layer.draw_circle(pt, r + 1.4, Color(0.04, 0.05, 0.06, 0.92))
	var ring_col: Color = Color(0.24, 0.42, 0.50, 0.94) if is_village else Color(0.18, 0.38, 0.52, 0.92)
	icon_layer.draw_circle(pt, r, ring_col)
	var flame_col: Color = Color(0.98, 0.96, 0.88, 1.0) if is_village else Color(0.76, 0.94, 1.0, 0.98)
	_draw_flame_glyph(pt, 0.92 if is_village else 0.84, flame_col)


func _draw_minimap_skull(pt: Vector2, sc: float, accent_col: Color, bone_col: Color, eye_col: Color) -> void:
	var dark := Color(0.04, 0.02, 0.015, 0.98)
	icon_layer.draw_polyline(PackedVector2Array([pt + Vector2(-4.2 * sc, -5.0 * sc), pt + Vector2(-8.6 * sc, -8.2 * sc), pt + Vector2(-10.2 * sc, -11.4 * sc)]), dark, 3.4 * sc, true)
	icon_layer.draw_polyline(PackedVector2Array([pt + Vector2(4.2 * sc, -5.0 * sc), pt + Vector2(8.6 * sc, -8.2 * sc), pt + Vector2(10.2 * sc, -11.4 * sc)]), dark, 3.4 * sc, true)
	icon_layer.draw_polyline(PackedVector2Array([pt + Vector2(-4.2 * sc, -5.0 * sc), pt + Vector2(-8.6 * sc, -8.2 * sc), pt + Vector2(-10.2 * sc, -11.4 * sc)]), accent_col, 1.8 * sc, true)
	icon_layer.draw_polyline(PackedVector2Array([pt + Vector2(4.2 * sc, -5.0 * sc), pt + Vector2(8.6 * sc, -8.2 * sc), pt + Vector2(10.2 * sc, -11.4 * sc)]), accent_col, 1.8 * sc, true)
	icon_layer.draw_colored_polygon(PackedVector2Array([
		pt + Vector2(-5.4 * sc, -7.2 * sc), pt + Vector2(0.0, -9.2 * sc), pt + Vector2(5.4 * sc, -7.2 * sc),
		pt + Vector2(8.0 * sc, -1.6 * sc), pt + Vector2(7.0 * sc, 3.2 * sc), pt + Vector2(4.6 * sc, 5.2 * sc),
		pt + Vector2(4.4 * sc, 9.0 * sc), pt + Vector2(-4.4 * sc, 9.0 * sc), pt + Vector2(-4.6 * sc, 5.2 * sc),
		pt + Vector2(-7.0 * sc, 3.2 * sc), pt + Vector2(-8.0 * sc, -1.6 * sc),
	]), dark)
	icon_layer.draw_colored_polygon(PackedVector2Array([
		pt + Vector2(-4.4 * sc, -6.0 * sc), pt + Vector2(0.0, -7.6 * sc), pt + Vector2(4.4 * sc, -6.0 * sc),
		pt + Vector2(6.5 * sc, -1.3 * sc), pt + Vector2(5.7 * sc, 2.2 * sc), pt + Vector2(3.4 * sc, 3.8 * sc),
		pt + Vector2(3.2 * sc, 7.3 * sc), pt + Vector2(-3.2 * sc, 7.3 * sc), pt + Vector2(-3.4 * sc, 3.8 * sc),
		pt + Vector2(-5.7 * sc, 2.2 * sc), pt + Vector2(-6.5 * sc, -1.3 * sc),
	]), bone_col)
	icon_layer.draw_circle(pt + Vector2(-2.9 * sc, 0.2 * sc), 1.9 * sc, dark)
	icon_layer.draw_circle(pt + Vector2(2.9 * sc, 0.2 * sc), 1.9 * sc, dark)
	icon_layer.draw_circle(pt + Vector2(-2.9 * sc, 0.2 * sc), 0.9 * sc, eye_col)
	icon_layer.draw_circle(pt + Vector2(2.9 * sc, 0.2 * sc), 0.9 * sc, eye_col)
	icon_layer.draw_colored_polygon(PackedVector2Array([pt + Vector2(0.0, 1.2 * sc), pt + Vector2(1.1 * sc, 3.4 * sc), pt + Vector2(-1.1 * sc, 3.4 * sc)]), dark)
	for tx in [-1.5, 0.0, 1.5]:
		icon_layer.draw_line(pt + Vector2(tx * sc, 4.9 * sc), pt + Vector2(tx * sc, 7.3 * sc), dark, maxf(1.0, 1.15 * sc), false)
