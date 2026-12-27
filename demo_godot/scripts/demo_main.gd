extends Node3D

# ==============================================================================
# PRIMAL PS1 — PLAYABLE OROS VALLEY CHARACTER DEMO (GODOT 4.7.2)
# Loads real exported map_valley.glb, player_caveman_animated.glb,
# stone weapons, and all 6 prehistoric mobs with crisp PS1 Nearest filtering.
# ==============================================================================

const CavemanPlayerScript := preload("res://scripts/caveman_player.gd")
const GameFlowScript := preload("res://scripts/systems/game_flow.gd")
const OutpostControllerScript := preload("res://scripts/systems/outpost_controller.gd")
const WildlifeDirectorScript := preload("res://scripts/ai/wildlife_director.gd")
const UdamEnemyAIScript := preload("res://scripts/ai/udam_enemy_ai.gd")
const PopulationDirectorScript := preload("res://scripts/systems/population_director.gd")
const FarCryHealthBarScript := preload("res://scripts/ui/far_cry_health_bar.gd")
const FarCryMinimapScript := preload("res://scripts/ui/far_cry_minimap.gd")
const FarCryBossBarScript := preload("res://scripts/ui/far_cry_boss_bar.gd")
const WorldMapOverlayScript := preload("res://scripts/ui/world_map_overlay.gd")
const ControlsGuideScript := preload("res://scripts/ui/controls_guide.gd")
const GameMenuScript := preload("res://scripts/ui/game_menu.gd")
const TrailerDirectorScript := preload("res://scripts/systems/trailer_director.gd")
const MarketingTrailerScript := preload("res://scripts/systems/marketing_trailer_director.gd")
const EndingCutsceneScript := preload("res://scripts/systems/ending_cutscene_director.gd")
const BotGameplayRecorderScript := preload("res://scripts/systems/bot_gameplay_recorder.gd")
const AnimSmoother := preload("res://scripts/systems/anim_smoother.gd")

const MAP_PATH := "res://assets/map_valley.glb"
const BASE_TERRAIN_PATH := "res://assets/base_terrain.glb"
const BACKDROP_PATH := "res://assets/backdrop_mountains.glb"
const LEGACY_PROPS_PATH := "res://assets/map_legacy_props.glb"
const ZONE_SCENES := [
	"res://scenes/zones/zone_glacier_canyon.tscn",
]
const SPAWN_X := -278.8
const SPAWN_Z := 59.3
const SPAWN_FWD_XZ := Vector2(0.9778, -0.2095) # Facing E-NE down over Central Oros Valley!
const FOOTHILL_GOAT_CENTER := Vector2(-218.0, 46.0)
const ZONE1_TELEPORT_X := 26.0
const ZONE1_TELEPORT_Z := -236.0  # Quick test vantage right before Zone 1 Glacier Canyon Gate!

var player: CharacterBody3D
var status_label: Label
var anim_label: Label
var weapon_label: Label
var time_label: Label
var help_panel: PanelContainer
var crosshair_root: Control
var crosshair_dot: ColorRect
var crosshair_ticks: Array[ColorRect] = []
var mob_anim_players: Array[AnimationPlayer] = []
var wildlife_entries: Array[Dictionary] = []
var ground_ray_exclude: Array[RID] = []
var wildlife_manual_timer: float = 0.0
var hurt_flash_panel: Panel
var hurt_flash_timer: float = 0.0
var enemy_anim_players: Array[Dictionary] = []  # {ap: AnimationPlayer, kind: "warrior"|"tanker"}
var mob_anim_modes := ["Idle", "Walk", "Run", "Attack", "Graze", "Charge", "Death"]
var mob_mode_idx: int = 0
var enemy_anim_modes := ["Idle", "Walk", "Run", "Club_Smash", "Club_Swing", "Hit_React", "Death"]
var enemy_mode_idx: int = 0
var stealth_grass_grid: Dictionary = {}
var zone_grass_exclusions: Array[Vector3] = []  # (godot_x, godot_z, radius) collected from mounted Zones
var active_zone_areas: Array[Area3D] = []
var flicker_lights: Array[Dictionary] = []  # {light: OmniLight3D, base_energy: float, phase: float}
var campfire_entries: Array[Dictionary] = []
var zone_particles: Array[CPUParticles3D] = []
var hud_canvas: CanvasLayer = null
var game_flow: Node = null
var wildlife_director: Node = null
var population_director: Node = null
var camp_obstacles: Array[Vector3] = []        # (world_x, world_z, clearance_radius) for huts, tents, pyres & fires
var world_obstacle_grid: Dictionary = {}       # Vector2i(16m cell) -> Array[Vector3(cx, cz, radius)] for rocks/boulders/trees/huts
const TERRAIN_GROUND_LAYER_BIT := 128          # Collision Layer 8 reserved for pure walkable Terrain mesh!
var base_terrain_mi: MeshInstance3D = null
var terrain_height_grid: PackedFloat32Array = PackedFloat32Array()
var terrain_height_baked: bool = false
const TERRAIN_HGRID_N := 256
var shared_ps1_mats: Dictionary = {}
var legacy_prop_meshes: Dictionary = {}
var extra_foothill_sites: Dictionary = {}
var spawned_giant_herds: Array[Dictionary] = [] # [{species: "mammoth"|"rhino", entries: Array[Dictionary]}]
var pickup_root_node: Node3D = null
var pickup_rock_ps: PackedScene = null
var pickup_branch_ps: PackedScene = null
var pickup_glint_mesh: QuadMesh = null
var pickup_glint_mat_stone: ShaderMaterial = null
var pickup_glint_mat_branch: ShaderMaterial = null
var fire_time: float = 0.0
var vfx_lod_timer: float = 0.0
var interact_prompt_timer: float = 0.0
var web_biome_timer: float = 0.0
var web_audio_timer: float = 0.0
var stealth_label: Label
var stealth_vignette: Panel
var underwater_overlay: Panel
var underwater_silt: CPUParticles3D
var is_hidden_in_grass: bool = false
var cur_water_type: String = ""

# Pickups, Hunting/Skinning & Far Cry Primal Radial Wheel UI
var world_pickups: Array[Dictionary] = []  # {node: Node3D, item_id: "stone"|"branch", label: String, pos: Vector3}
var active_interact: Dictionary = {}       # {kind: "skin"|"projectile"|"pickup", target: Variant, label: String}
var interact_label: Label
var takedown_label: Label = null
var sleep_fade_rect: ColorRect = null
var sleep_fade_timer: float = 0.0
var roaming_enemies: Array[Node] = []
var spawn_cave_node: Node3D = null
var spawn_cave_y: float = 55.6
var cave_guards: Array[Node] = []
var skin_bar_root: Control
var skin_bar_fill: ColorRect
var toast_label: Label
var toast_timer: float = 0.0
var hp_label: Label
var fc_health_bar: Control = null
var fc_minimap: Control = null
var fc_boss_bar: Control = null
var world_map: CanvasLayer = null
var controls_guide: CanvasLayer = null
var game_menu: CanvasLayer = null
var trailer_director: Node = null
var ending_director: Node = null
var ending_pending_timer: float = -1.0
var ending_pending_boss_pos: Vector3 = Vector3.ZERO
var marketing_director: Node = null
var final_boss_node: Node3D = null

var wheel_root: Control
var wheel_open: bool = false
var wheel_selected_idx: int = 0
var wheel_slot_nodes: Array[Dictionary] = []
var wheel_banner_label: Label
var wheel_craft_panel: Control
var wheel_craft_btn: Button
var wheel_req_box: VBoxContainer
var wheel_hint_label: Label
var wheel_icon_textures: Dictionary = {}
var gear_mat_labels: Dictionary = {}
var gear_pouch_btn: Button = null
var gear_pouch_desc: Label = null
var gear_armor1_btn: Button = null
var gear_armor1_desc: Label = null
var gear_armor2_btn: Button = null
var gear_armor2_desc: Label = null
var gear_armor_status: Label = null
var gear_wupg_rows: Dictionary = {}
var wheel_slot_bg_tex: Texture2D
var wheel_select_bg_tex: Texture2D
var wheel_banner_bg_tex: Texture2D
const WHEEL_ITEMS := [
	{"id": "spear",  "name": "STONE SPEAR",  "angle_deg": -90.0,  "weapon_mode": 2, "recipe": {"branch": 1, "knife": 1}},
	{"id": "knife",  "name": "STONE KNIFE",  "angle_deg": -50.0,  "weapon_mode": 1, "recipe": {"stone": 1}},
	{"id": "club",   "name": "HEAVY CLUB",   "angle_deg": -10.0,  "weapon_mode": 5, "recipe": {}},
	{"id": "torch",  "name": "FIRE TORCH",   "angle_deg":  30.0,  "weapon_mode": 4, "recipe": {"branch": 1}},
	{"id": "stone",  "name": "STONE",        "angle_deg":  70.0,  "weapon_mode": 3, "recipe": {}},
	{"id": "bait",   "name": "MEAT BAIT",    "angle_deg": 110.0,  "weapon_mode": 6, "recipe": {}},
	{"id": "branch", "name": "WOOD",         "angle_deg": 150.0,  "weapon_mode": -1, "recipe": {}},
	{"id": "meat",   "name": "MEAT",         "angle_deg": 190.0,  "weapon_mode": -1, "recipe": {}},
	{"id": "mat",    "name": "SLEEPING MAT", "angle_deg": 230.0,  "weapon_mode": -1, "recipe": {}},
]
const ITEM_NAMES := {
	"spear": "Stone Spear",
	"knife": "Stone Knife",
	"club": "Heavy Club",
	"torch": "Fire Torch",
	"stone": "Stone",
	"bait": "Meat Bait",
	"branch": "Wood",
	"meat": "Meat",
	"mat": "Sleeping Mat",
	"goat_hide": "Goat Hide",
	"mammoth_hide": "Mammoth Hide",
	"elder_mammoth_hide": "Elder Hide",
	"mammoth_tusk": "Mammoth Tusk",
	"rhino_horn": "Rhino Horn",
	"predator_fang": "Predator Fang",
	"bear_pelt": "Bear Pelt",
}
var world_env: Environment
var sky_mat: ProceduralSkyMaterial
var sun_light: DirectionalLight3D
var celestial_root: Node3D
var moon_disc: MeshInstance3D
var moon_mat: StandardMaterial3D
var star_field: MultiMeshInstance3D
var star_mat: StandardMaterial3D
var time_of_day: float = 8.5      # Hours [0..24), starts at fresh slightly brighter morning 08:30!
var time_paused: bool = false
var cur_night_factor: float = 0.0
const DAY_LENGTH_SECONDS := 480.0 # 1 full 24h day = 8 real minutes (~20s per game hour)
const TIME_PRESETS := [7.5, 12.5, 17.5, 22.5]
const WATER_LEVEL := 10.0
const MARSH_WATER_LEVEL := 9.85
const CENTRAL_LAKE_SPEC := Vector4(-8.0, 14.0, 64.0 * 1.15, 76.0 * 1.15)  # bx, by, rx, ry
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
var shared_rock_tex: ImageTexture
var shared_rock_mats: Dictionary = {}
var pickup_shared_mat_stone: StandardMaterial3D = null
var pickup_shared_mat_branch: StandardMaterial3D = null


func _set_web_loader_status(lbl: Label, pct: int, msg: String) -> void:
	if lbl != null and is_instance_valid(lbl):
		lbl.text = "LOADING OROS VALLEY  ·  %d%%\n%s" % [pct, msg]


func _ready() -> void:
	var is_web: bool = OS.has_feature("web")
	var web_loader_layer: CanvasLayer = null
	var web_loader_lbl: Label = null
	if is_web:
		# Ultra-light Chrome iGPU PS1 Web mode (~576x324 3D scale, 30 Hz physics lock -> zero WASM death spiral!)
		get_viewport().scaling_3d_scale = 0.45
		get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		Engine.physics_ticks_per_second = 30
		Engine.max_physics_steps_per_frame = 2
		Engine.max_fps = 30
		web_loader_layer = CanvasLayer.new()
		web_loader_layer.layer = 60
		var wbg := ColorRect.new()
		wbg.set_anchors_preset(Control.PRESET_FULL_RECT)
		wbg.color = Color(0.06, 0.05, 0.04, 1.0)
		web_loader_layer.add_child(wbg)
		web_loader_lbl = Label.new()
		web_loader_lbl.set_anchors_preset(Control.PRESET_CENTER)
		web_loader_lbl.offset_left = -320.0
		web_loader_lbl.offset_right = 320.0
		web_loader_lbl.offset_top = -50.0
		web_loader_lbl.offset_bottom = 50.0
		web_loader_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		web_loader_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		web_loader_lbl.add_theme_font_size_override("font_size", 22)
		web_loader_lbl.add_theme_color_override("font_color", Color(0.96, 0.88, 0.64))
		web_loader_layer.add_child(web_loader_lbl)
		add_child(web_loader_layer)
		_set_web_loader_status(web_loader_lbl, 10, "SHAPING TERRAIN & VALLEY...")
		await get_tree().process_frame
	var boot_black: CanvasLayer = null
	var all_args: PackedStringArray = OS.get_cmdline_args()
	var usr_args: PackedStringArray = OS.get_cmdline_user_args()
	if all_args.has("--export-trailer") or usr_args.has("--export-trailer") or all_args.has("--export-marketing-trailer") or usr_args.has("--export-marketing-trailer"):
		boot_black = CanvasLayer.new()
		boot_black.layer = 50
		var br := ColorRect.new()
		br.set_anchors_preset(Control.PRESET_FULL_RECT)
		br.color = Color(0.0, 0.0, 0.0, 1.0)
		boot_black.add_child(br)
		add_child(boot_black)
	_setup_environment()
	_load_oros_map()
	if is_web:
		_set_web_loader_status(web_loader_lbl, 38, "BUILDING OUTPOSTS & CAVES...")
		await get_tree().process_frame
	_build_hud()
	# Wait for StaticBody3D trimesh collider to register in physics space before raycasting spawn heights!
	await get_tree().physics_frame
	await get_tree().physics_frame
	_spawn_extra_foothill_outposts()
	await get_tree().physics_frame
	_spawn_mountain_cave()
	await get_tree().physics_frame
	if is_web:
		_set_web_loader_status(web_loader_lbl, 62, "SPAWNING WILDLIFE & TRIBES...")
		await get_tree().process_frame
	_spawn_player()
	_spawn_demo_mobs()
	if is_web:
		await get_tree().process_frame
	_spawn_world_pickups()
	if is_web:
		_set_web_loader_status(web_loader_lbl, 82, "PREPARING WARLORDS & AUDIO...")
		await get_tree().process_frame
	_init_gameplay_systems()
	if is_web:
		_set_web_loader_status(web_loader_lbl, 94, "PRE-WARMING COMBAT SHADERS...")
		await get_tree().process_frame
		await _prewarm_web_shaders_and_audio()
	_init_game_menu()
	if web_loader_layer != null:
		web_loader_layer.queue_free()
	if boot_black != null:
		boot_black.queue_free()


func _prewarm_web_shaders_and_audio() -> void:
	# Preload combat SFX/music + render 2 hidden frames of combat materials/particles behind loading screen
	# so Chrome WebGL2 / ANGLE compiles all GLSL shaders BEFORE gameplay starts (zero first-hit freeze!).
	if AudioManager != null and AudioManager.has_method("prewarm_combat_audio"):
		AudioManager.call("prewarm_combat_audio")
	var cam: Camera3D = player.get("camera") as Camera3D if player != null else null
	var warm_root := Node3D.new()
	warm_root.name = "WebShaderWarmup"
	add_child(warm_root)
	if cam != null:
		var fwd: Vector3 = -cam.global_transform.basis.z.normalized()
		var wpos: Vector3 = cam.global_position + fwd * 3.5
		warm_root.global_position = wpos
		# Trigger blood & impact particle pools once behind the opaque loading screen!
		if player != null and player.has_method("_spawn_blood_burst"):
			player.call("_spawn_blood_burst", wpos, Vector3.UP, false)
		if player != null and player.has_method("_spawn_env_impact_fx"):
			player.call("_spawn_env_impact_fx", wpos, Vector3.UP, null)
		# Render 1 tiny quad/sphere for unshaded flame, frost shockwave, and per-vertex boss tint
		for wcol in [Color(1.0, 0.52, 0.12), Color(0.76, 0.94, 1.0, 0.85)]:
			var mi := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = 0.08
			sm.height = 0.16
			sm.radial_segments = 6
			sm.rings = 4
			mi.mesh = sm
			var mat := StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if (wcol as Color).a < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.albedo_color = wcol
			mi.material_override = mat
			warm_root.add_child(mi)
	await get_tree().process_frame
	await get_tree().process_frame
	warm_root.queue_free()


func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()

	if OS.has_feature("web"):
		# Flat sky color + constant ambient on WebGL2 -> ZERO per-frame sky cubemap re-baking!
		sky_mat = null
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.56, 0.63, 0.66)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.84, 0.88, 0.92)
	else:
		# Bright, clear prehistoric morning sky (crisp readability day through moonlit night)
		var sky := Sky.new()
		sky_mat = ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color(0.32, 0.44, 0.58)
		sky_mat.sky_horizon_color = Color(0.68, 0.74, 0.74)
		sky_mat.ground_horizon_color = Color(0.46, 0.48, 0.42)
		sky_mat.ground_bottom_color = Color(0.18, 0.20, 0.17)
		sky_mat.sky_curve = 0.20
		sky_mat.sun_angle_max = 14.0
		sky.sky_material = sky_mat

		env.background_mode = Environment.BG_SKY
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_color = Color(0.84, 0.88, 0.92)
		env.ambient_light_sky_contribution = 0.62
	env.ambient_light_energy = 0.70 if OS.has_feature("web") else 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR if OS.has_feature("web") else Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.08
	env.tonemap_white = 3.2

	# Clean readable exposure & natural contrast (disabled on WebGL2 to skip extra fullscreen pass!)
	env.adjustment_enabled = not OS.has_feature("web")
	env.adjustment_brightness = 1.04
	env.adjustment_contrast = 1.03
	env.adjustment_saturation = 0.95

	# Fullscreen bloom disabled on gl_compatibility for +25% GPU fill-rate (campfires/torches use dedicated flames + OmniLights!)
	env.glow_enabled = false

	# Light atmospheric valley mist (dynamically shifts per biome & time-of-day in _process)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.66, 0.72, 0.70)
	env.fog_light_energy = 0.92
	env.fog_sun_scatter = 0.16
	env.fog_density = 0.0028 if OS.has_feature("web") else 0.0018
	env.fog_sky_affect = 0.44

	world_env = env
	we.environment = env
	add_child(we)

	# Crisp natural sunlight (PC: 2-split 78m shadows; Web: shadowless authentic PS1 for 2x+ FPS!)
	sun_light = DirectionalLight3D.new()
	sun_light.name = "Sun_Demo"
	sun_light.light_color = Color(1.0, 0.96, 0.88)
	sun_light.light_energy = 1.32
	if OS.has_feature("web"):
		sun_light.shadow_enabled = false
	else:
		sun_light.shadow_enabled = true
		sun_light.shadow_opacity = 0.62
		sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun_light.directional_shadow_max_distance = 78.0
		sun_light.directional_shadow_fade_start = 0.80
	sun_light.rotation_degrees = Vector3(-24.0, -38.0, 0.0)
	add_child(sun_light)

	_setup_celestial_dome()
	_setup_underwater_silt()


func _setup_celestial_dome() -> void:
	if OS.has_feature("web"):
		return
	celestial_root = Node3D.new()
	celestial_root.name = "CelestialDome"
	add_child(celestial_root)

	# Glowing pale silver-blue Moon disc orbiting opposite the Sun (behind backdrop mountains!)
	moon_mat = StandardMaterial3D.new()
	moon_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	moon_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	moon_mat.disable_fog = true
	moon_mat.albedo_color = Color(0.86, 0.91, 1.0, 0.0)

	var moon_mesh := SphereMesh.new()
	moon_mesh.radius = 72.0
	moon_mesh.height = 144.0
	moon_mesh.radial_segments = 16
	moon_mesh.rings = 10

	moon_disc = MeshInstance3D.new()
	moon_disc.name = "MoonDisc"
	moon_disc.mesh = moon_mesh
	moon_disc.material_override = moon_mat
	moon_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	moon_disc.extra_cull_margin = 3000.0
	moon_disc.visible = false
	celestial_root.add_child(moon_disc)

	# Subtle crisp starfield (260 tiny unshaded billboard quads, zero CPU cost per frame!)
	star_mat = StandardMaterial3D.new()
	star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	star_mat.vertex_color_use_as_albedo = true
	star_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	star_mat.billboard_keep_scale = true
	star_mat.disable_fog = true
	star_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.0)

	var star_quad := QuadMesh.new()
	star_quad.size = Vector2(1.0, 1.0)
	star_quad.material = star_mat

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = star_quad
	mm.instance_count = 260

	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	const SKY_R := 2450.0
	for i in range(mm.instance_count):
		var az: float = rng.randf_range(0.0, TAU)
		var el: float = asin(rng.randf_range(0.10, 0.99))
		var pos := Vector3(
			cos(el) * cos(az) * SKY_R,
			sin(el) * SKY_R,
			cos(el) * sin(az) * SKY_R
		)
		var sz: float = rng.randf_range(4.5, 11.5)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * sz), pos))
		var warm: float = rng.randf()
		var sc: Color = Color(0.76, 0.85, 1.0, 1.0) if warm < 0.45 else (Color(1.0, 0.96, 0.88, 1.0) if warm > 0.80 else Color(0.92, 0.95, 1.0, 1.0))
		sc.a = rng.randf_range(0.55, 1.0)
		mm.set_instance_color(i, sc)

	star_field = MultiMeshInstance3D.new()
	star_field.name = "StarField"
	star_field.multimesh = mm
	star_field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	star_field.extra_cull_margin = 3000.0
	star_field.visible = false
	celestial_root.add_child(star_field)


const _BAYER4 := [
	0, 8, 2, 10,
	12, 4, 14, 6,
	3, 11, 1, 9,
	15, 7, 13, 5,
]


func _quantize_ps1_byte(val: float, _x: int, _y: int, _levels: int = 16) -> int:
	# Smooth continuous 8-bit color (no Bayer checkerboard dithering)
	return int(clampf(val * 255.0, 0.0, 255.0))


func _sample_periodic_grid(grid: PackedFloat32Array, gsize: int, u: float, v: float) -> float:
	var fx: float = fposmod(u, 1.0) * float(gsize)
	var fy: float = fposmod(v, 1.0) * float(gsize)
	var x0: int = int(floor(fx)) % gsize
	var y0: int = int(floor(fy)) % gsize
	var x1: int = (x0 + 1) % gsize
	var y1: int = (y0 + 1) % gsize
	var tx: float = fx - floor(fx)
	var ty: float = fy - floor(fy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var a: float = grid[y0 * gsize + x0]
	var b: float = grid[y0 * gsize + x1]
	var c: float = grid[y1 * gsize + x0]
	var d: float = grid[y1 * gsize + x1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


func _generate_ps1_terrain_texture(kind: String, size: int = 128, seed_val: int = 101) -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var g16 := PackedFloat32Array()
	g16.resize(16 * 16)
	for i in range(g16.size()):
		g16[i] = rng.randf()

	var g32 := PackedFloat32Array()
	g32.resize(32 * 32)
	for i in range(g32.size()):
		g32[i] = rng.randf()

	# Pre-generate pebble / tuft centers for seamless organic detail
	var specks: Array[Vector4] = []
	var speck_count: int = 42 if kind == "dirt" else (28 if kind == "rock" else 24)
	for _i in range(speck_count):
		specks.append(Vector4(rng.randf(), rng.randf(), rng.randf_range(0.014, 0.036), rng.randf()))

	var buf := PackedByteArray()
	buf.resize(size * size * 3)
	var inv_sz: float = 1.0 / float(size)

	for y in range(size):
		var v: float = float(y) * inv_sz
		for x in range(size):
			var u: float = float(x) * inv_sz
			var n1: float = _sample_periodic_grid(g16, 16, u, v)
			var n2: float = _sample_periodic_grid(g32, 32, u, v)
			var grain: float = rng.randf_range(-0.07, 0.07)

			var r: float = 0.5
			var g: float = 0.5
			var b: float = 0.5

			if kind == "grass":
				# Layered prehistoric olive-moss grass blades & dark forest loam (Far Cry Primal earthy tones!)
				var blade_u: float = _sample_periodic_grid(g32, 32, u * 2.0, v * 0.5)
				var blade_v: float = _sample_periodic_grid(g32, 32, u * 0.5 + 0.37, v * 2.0)
				var blades: float = maxf(blade_u, blade_v)
				var base_t: float = clampf(n1 * 0.45 + blades * 0.55 + grain, 0.0, 1.0)
				# Natural grounded forest-olive & muted moss (never neon cartoon green!)
				r = lerpf(0.24, 0.50, base_t)
				g = lerpf(0.32, 0.58, base_t)
				b = lerpf(0.16, 0.28, base_t)
				if n2 > 0.74 and blade_u > 0.60:
					# Weathered dry steppe straw wisps
					r = lerpf(r, 0.62, 0.45)
					g = lerpf(g, 0.55, 0.38)
					b = lerpf(b, 0.28, 0.45)
				elif n1 < 0.26 and n2 < 0.42:
					# Dark earthy forest soil peeking beneath moss
					r *= 0.66
					g *= 0.60
					b *= 0.52

			elif kind == "dirt":
				# Packed tribal soil with loam variations & crisp scattered stone pebbles
				var soil: float = clampf(n1 * 0.55 + n2 * 0.45 + grain * 1.15, 0.0, 1.0)
				r = lerpf(0.46, 0.82, soil)
				g = lerpf(0.38, 0.70, soil)
				b = lerpf(0.28, 0.54, soil)
				# Subtle organic cracks / dark loam
				if n2 < 0.22:
					r *= 0.74
					g *= 0.70
					b *= 0.66
				# Seamless wrapped pebbles
				for sp in specks:
					var du: float = absf(u - sp.x)
					if du > 0.5:
						du = 1.0 - du
					var dv: float = absf(v - sp.y)
					if dv > 0.5:
						dv = 1.0 - dv
					var d2: float = du * du + dv * dv
					var rad2: float = sp.z * sp.z
					if d2 < rad2:
						var shade: float = lerpf(0.58, 0.92, sp.w) * (1.0 - (d2 / rad2) * 0.28)
						r = shade * 1.02
						g = shade * 0.98
						b = shade * 0.92
						break

			elif kind == "rock":
				# Natural gritty dark granite (ZERO sinusoidal checkerboard/caro grid!)
				var g8 := PackedFloat32Array()
				g8.resize(8 * 8)
				for k in range(g8.size()):
					g8[k] = rng.randf()
				var n0: float = _sample_periodic_grid(g8, 8, u, v)
				var wu: float = u + (n0 - 0.5) * 0.22 + (n1 - 0.5) * 0.12
				var wv: float = v + (n1 - 0.5) * 0.22 - (n0 - 0.5) * 0.12
				var nw: float = _sample_periodic_grid(g16, 16, wu, wv)
				var nv: float = _sample_periodic_grid(g32, 32, wu * 1.7 + 0.31, wv * 1.7 - 0.19)
				var fbm: float = n0 * 0.30 + n1 * 0.28 + n2 * 0.24 + nw * 0.18
				var rock_t: float = clampf(fbm + grain * 1.15, 0.0, 1.0)
				r = lerpf(0.24, 0.78, rock_t)
				g = lerpf(0.21, 0.71, rock_t)
				b = lerpf(0.19, 0.64, rock_t)
				# Organic hairline mineral fractures (domain-warped, never horizontal/vertical grid!)
				var ra: float = absf(nw - 0.5) * 2.0
				var rb: float = absf(nv - 0.5) * 2.0
				if ra < 0.06:
					var cf: float = lerpf(0.58, 1.0, ra / 0.06)
					r *= cf
					g *= cf
					b *= cf
				elif rb < 0.045:
					var cf2: float = lerpf(0.70, 1.0, rb / 0.045)
					r *= cf2
					g *= cf2
					b *= cf2
				# Fine dusty quartz & dark mica speckles for gritty realism
				var spk: float = rng.randf()
				if spk > 0.985 and n2 > 0.42:
					r = lerpf(r, 0.88, 0.62)
					g = lerpf(g, 0.82, 0.62)
					b = lerpf(b, 0.74, 0.62)
				elif spk < 0.025:
					r *= 0.58
					g *= 0.56
					b *= 0.55

			else:
				# Windswept alpine snow / frosted gravel crust
				var drift: float = sin((u * 3.0 + v * 5.0 + n1 * 0.9) * TAU) * 0.5 + 0.5
				var snow_t: float = clampf(0.58 + drift * 0.22 + n2 * 0.20 + grain * 0.6, 0.0, 1.0)
				r = lerpf(0.74, 0.98, snow_t)
				g = lerpf(0.80, 0.99, snow_t)
				b = lerpf(0.88, 1.00, snow_t)

			var idx: int = (y * size + x) * 3
			buf[idx] = _quantize_ps1_byte(r, x, y, 16)
			buf[idx + 1] = _quantize_ps1_byte(g, x, y, 16)
			buf[idx + 2] = _quantize_ps1_byte(b, x, y, 16)

	var img := Image.create_from_data(size, size, false, Image.FORMAT_RGB8, buf)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_ps1_terrain_shader_mat(_albedo_tex: Texture2D) -> ShaderMaterial:
	var sh := Shader.new()
	if OS.has_feature("web"):
		# Ultra-light WebGL2 PS1 terrain shader: 1 texture tap, 0 triplanar, 0 vnoise (~6x faster!)
		sh.code = """shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D tex_dirt : source_color, filter_linear_mipmap, repeat_enable;
uniform float tile_scale = 0.42;

varying vec3 v_world_pos;

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 vcol = pow(max(COLOR.rgb, vec3(0.0)), vec3(1.0 / 2.2));
	float grain = texture(tex_dirt, v_world_pos.xz * tile_scale).r;
	vec3 col = vcol * mix(0.76, 1.22, grain);
	float fire_glow = max(vcol.r - 0.78, 0.0);
	col += vec3(0.42, 0.18, 0.04) * fire_glow;
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.96;
	SPECULAR = 0.0;
}
"""
		var sm_w := ShaderMaterial.new()
		sm_w.shader = sh
		sm_w.set_shader_parameter("tex_dirt", _generate_ps1_terrain_texture("dirt", 128, 202))
		return sm_w
	var tex_filter: String = "filter_linear_mipmap_anisotropic"
	sh.code = """shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D tex_grass : source_color, %s, repeat_enable;
uniform sampler2D tex_dirt  : source_color, %s, repeat_enable;
uniform sampler2D tex_rock  : source_color, %s, repeat_enable;
uniform sampler2D tex_snow  : source_color, %s, repeat_enable;

uniform float tile_scale = 0.45;
uniform float rock_tile_scale = 0.2;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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

vec3 triplanar_rock(vec3 wpos, vec3 wnorm, float scale) {
	vec3 blend = pow(abs(wnorm), vec3(4.0));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);
	vec3 cx = texture(tex_rock, wpos.zy * scale).rgb;
	vec3 cy = texture(tex_rock, wpos.xz * scale).rgb;
	vec3 cz = texture(tex_rock, wpos.xy * scale).rgb;
	return cx * blend.x + cy * blend.y + cz * blend.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Restore sRGB gamma on glTF 2.0 linear vertex colors to preserve Blender biome palette
	vec3 vcol = pow(max(COLOR.rgb, vec3(0.0)), vec3(1.0 / 2.2));
	vec3 wn = normalize(v_world_normal);
	float slope = 1.0 - clamp(wn.y, 0.0, 1.0);

	// Multi-scale world-space noise to break up tiling & flat single-color zones
	float n_fine = vnoise(v_world_pos.xz * 0.45);
	float n_mid  = vnoise(v_world_pos.xz * 0.13);
	float n_big  = vnoise(v_world_pos.xz * 0.032);
	float patch_n = n_mid * 0.65 + n_fine * 0.35;

	// 4-texture PS1 splatmap sampling (world-space UVs = crisp 2.3cm PS1 texels, zero stretching!)
	vec3 c_grass = texture(tex_grass, v_world_pos.xz * tile_scale).rgb;
	vec3 c_dirt  = texture(tex_dirt,  v_world_pos.xz * tile_scale * 0.92).rgb;
	vec3 c_snow  = texture(tex_snow,  v_world_pos.xz * tile_scale * 0.72).rgb;
	vec3 c_rock  = triplanar_rock(v_world_pos, wn, rock_tile_scale);

	// 1. Slope-driven cliff rock weight (exposes stratified stone on hillsides, cliffs & riverbanks)
	float w_rock = smoothstep(0.10, 0.27, slope + (patch_n - 0.5) * 0.09);
	// Occasional exposed rock outcrops in dry canyon/volcanic zones
	float rocky_outcrop = smoothstep(0.72, 0.88, patch_n) * smoothstep(0.10, 0.25, vcol.r - vcol.g);
	w_rock = clamp(max(w_rock, rocky_outcrop * 0.65), 0.0, 1.0);

	// 2. Alpine snow weight (bright neutral vertex color, kept off sheer vertical rock faces)
	float min_c = min(vcol.r, min(vcol.g, vcol.b));
	float snow_slope_keep = 1.0 - smoothstep(0.30, 0.50, slope);
	float w_snow = smoothstep(0.54, 0.78, min_c + (patch_n - 0.5) * 0.14) * snow_slope_keep;

	// 3. Grass vs. Dirt weight: honors green biomes AND weaves wild grass patches into flat dirt pads!
	float greenness = clamp((vcol.g - vcol.r * 0.78) * 3.4 + 0.52, 0.0, 1.0);
	float w_grass = smoothstep(0.30, 0.66, greenness + (patch_n - 0.40) * 0.78);

	// Earthy muted Far Cry Primal meadow, warm packed loam, weathered rock & matte snow
	vec3 grass_tint = mix(vec3(0.28, 0.34, 0.17), vcol * 0.88, 0.44);
	vec3 dirt_tint  = mix(vec3(0.42, 0.33, 0.23), vcol * 0.96, 0.52);
	vec3 rock_tint  = mix(vec3(0.44, 0.43, 0.41), vcol * 0.96, 0.38);
	vec3 snow_tint  = mix(vec3(0.76, 0.81, 0.86), vcol * 0.90, 0.48);

	vec3 ground_col = mix(c_dirt * dirt_tint, c_grass * grass_tint, w_grass);
	vec3 final_col  = mix(ground_col, c_rock * rock_tint, w_rock);
	final_col = mix(final_col, c_snow * snow_tint, w_snow);

	// Macro light/shadow organic earth variation (prevents repetition across wide plains)
	final_col *= (0.86 + n_big * 0.26);

	// Preserve warm campfire vertex glow around tribal bonfires
	float fire_glow = max(vcol.r - 0.78, 0.0) * max(1.0 - w_snow, 0.0);
	final_col += vec3(0.45, 0.20, 0.04) * fire_glow;

	ALBEDO = clamp(final_col, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.96;
	SPECULAR = 0.0;
}
""" % [tex_filter, tex_filter, tex_filter, tex_filter]
	var sm := ShaderMaterial.new()
	sm.shader = sh
	if shared_rock_tex == null:
		shared_rock_tex = _generate_ps1_terrain_texture("rock", 256, 303)
	sm.set_shader_parameter("tex_grass", _generate_ps1_terrain_texture("grass", 256, 101))
	sm.set_shader_parameter("tex_dirt",  _generate_ps1_terrain_texture("dirt",  256, 202))
	sm.set_shader_parameter("tex_rock",  shared_rock_tex)
	sm.set_shader_parameter("tex_snow",  _generate_ps1_terrain_texture("snow",  256, 404))
	return sm


func _get_triplanar_rock_mat(variant: String) -> Material:
	if shared_rock_mats.has(variant):
		return shared_rock_mats[variant]
	if OS.has_feature("web"):
		# Ultra-light WebGL2 matte per-vertex StandardMaterial3D (0 triplanar, 0 vnoise!)
		var wm := StandardMaterial3D.new()
		wm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
		wm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		wm.roughness = 0.98
		if variant == "obsidian":
			wm.albedo_color = Color(0.18, 0.17, 0.20)
		elif variant == "glacier_ice":
			wm.albedo_color = Color(0.50, 0.60, 0.70)
		elif variant == "glacier_snow":
			wm.albedo_color = Color(0.78, 0.83, 0.88)
		elif variant == "glacier_rock":
			wm.albedo_color = Color(0.40, 0.45, 0.51)
		else:
			wm.albedo_color = Color(0.42, 0.36, 0.30)
		shared_rock_mats[variant] = wm
		return wm
	if shared_rock_tex == null:
		shared_rock_tex = _generate_ps1_terrain_texture("rock", 256, 303)

	var sh := Shader.new()
	var is_web_sh: bool = OS.has_feature("web")
	var rock_filter: String = "filter_linear_mipmap" if is_web_sh else "filter_linear_mipmap_anisotropic"
	var rock_sample_expr: String = "vec3 c_mix = sample_triplanar(v_wpos, wn, tex_scale);" if is_web_sh else "vec3 c_near = sample_triplanar(v_wpos, wn, tex_scale);\n\tvec3 c_far  = sample_triplanar(v_wpos + vec3(13.7, 5.3, 9.1), wn, tex_scale * 0.28);\n\tvec3 c_mix  = mix(c_near, c_far, 0.36);"
	sh.code = """shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

uniform sampler2D rock_tex : source_color, %s, repeat_enable;
uniform vec3 dark_tint  = vec3(0.26, 0.22, 0.19);
uniform vec3 mid_tint   = vec3(0.56, 0.48, 0.41);
uniform vec3 top_dust   = vec3(0.46, 0.44, 0.33);
uniform float dust_amt  = 0.22;
uniform float tex_scale = 0.34;
uniform float rough_val = 0.96;
uniform float spec_val  = 0.0;

varying vec3 v_wpos;
varying vec3 v_wnorm;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 sample_triplanar(vec3 p, vec3 n, float s) {
	vec3 b = pow(abs(n), vec3(5.0));
	b /= max(b.x + b.y + b.z, 0.0001);
	return texture(rock_tex, p.zy * s).rgb * b.x
	     + texture(rock_tex, p.xz * s).rgb * b.y
	     + texture(rock_tex, p.xy * s).rgb * b.z;
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(v_wnorm);
	// World-space triplanar (Web: single-scale 3 taps for smooth FPS; PC: dual-scale 6 taps!)
	%s
	float lum = dot(c_mix, vec3(0.30, 0.59, 0.11));
	float macro_var = 0.86 + 0.28 * vnoise(v_wpos.xz * 0.18 + v_wpos.y * 0.12);

	vec3 col = mix(dark_tint, mid_tint, smoothstep(0.18, 0.82, lum)) * (0.68 + lum * 0.82) * macro_var;
	float up_mask = smoothstep(0.56, 0.90, wn.y + (vnoise(v_wpos.xz * 0.48) - 0.5) * 0.28);
	col = mix(col, top_dust * (0.76 + lum * 0.52), up_mask * dust_amt);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = rough_val;
	SPECULAR = 0.0;
}
""" % [rock_filter, rock_sample_expr]
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("rock_tex", shared_rock_tex)
	if variant == "obsidian":
		sm.set_shader_parameter("dark_tint", Vector3(0.09, 0.09, 0.11))
		sm.set_shader_parameter("mid_tint",  Vector3(0.24, 0.23, 0.26))
		sm.set_shader_parameter("top_dust",  Vector3(0.34, 0.33, 0.35))
		sm.set_shader_parameter("dust_amt",  0.16)
		sm.set_shader_parameter("tex_scale", 0.36)
		sm.set_shader_parameter("rough_val", 0.94)
		sm.set_shader_parameter("spec_val",  0.0)
	elif variant == "glacier_ice":
		# Matte weathered glacial frost-slate (ZERO glossy shine, ZERO radial pie-slice UV stripes!)
		sm.set_shader_parameter("dark_tint", Vector3(0.26, 0.34, 0.42))
		sm.set_shader_parameter("mid_tint",  Vector3(0.48, 0.58, 0.68))
		sm.set_shader_parameter("top_dust",  Vector3(0.76, 0.82, 0.88))
		sm.set_shader_parameter("dust_amt",  0.46)
		sm.set_shader_parameter("tex_scale", 0.24)
		sm.set_shader_parameter("rough_val", 0.97)
		sm.set_shader_parameter("spec_val",  0.0)
	elif variant == "glacier_snow":
		# Matte packed arctic snowdrift across arches & cave ceilings (ZERO UV stretching!)
		sm.set_shader_parameter("dark_tint", Vector3(0.56, 0.62, 0.68))
		sm.set_shader_parameter("mid_tint",  Vector3(0.76, 0.81, 0.86))
		sm.set_shader_parameter("top_dust",  Vector3(0.84, 0.88, 0.92))
		sm.set_shader_parameter("dust_amt",  0.55)
		sm.set_shader_parameter("tex_scale", 0.28)
		sm.set_shader_parameter("rough_val", 0.98)
		sm.set_shader_parameter("spec_val",  0.0)
	elif variant == "glacier_rock":
		sm.set_shader_parameter("dark_tint", Vector3(0.20, 0.24, 0.29))
		sm.set_shader_parameter("mid_tint",  Vector3(0.42, 0.47, 0.53))
		sm.set_shader_parameter("top_dust",  Vector3(0.78, 0.83, 0.88))
		sm.set_shader_parameter("dust_amt",  0.50)
		sm.set_shader_parameter("tex_scale", 0.30)
		sm.set_shader_parameter("rough_val", 0.96)
		sm.set_shader_parameter("spec_val",  0.0)
	else:  # Matte earthy brown-charcoal granite boulder
		sm.set_shader_parameter("dark_tint", Vector3(0.19, 0.16, 0.14))
		sm.set_shader_parameter("mid_tint",  Vector3(0.47, 0.40, 0.33))
		sm.set_shader_parameter("top_dust",  Vector3(0.40, 0.40, 0.30))
		sm.set_shader_parameter("dust_amt",  0.18 if variant == "granite" else 0.34)
		sm.set_shader_parameter("tex_scale", 0.34)
		sm.set_shader_parameter("rough_val", 0.96)
		sm.set_shader_parameter("spec_val",  0.0)
	shared_rock_mats[variant] = sm
	return sm


func _apply_ps1_materials_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh is ArrayMesh:
			for i in range(mi.mesh.get_surface_count()):
				var mat := mi.get_active_material(i)
				if mat is StandardMaterial3D:
					var orig := mat as StandardMaterial3D
					var fmt: int = (mi.mesh as ArrayMesh).surface_get_format(i)
					if "Terrain" in node.name and (fmt & Mesh.ARRAY_FORMAT_COLOR) != 0:
						mi.set_surface_override_material(i, _make_ps1_terrain_shader_mat(orig.albedo_texture))
						continue
					# World-space triplanar granite for ALL boulders, cave rocks & obsidian (ZERO caro/stretching!)
					if orig.resource_name == "PS1_Rock_Oros":
						mi.set_surface_override_material(i, _get_triplanar_rock_mat("granite"))
						continue
					elif orig.resource_name == "PS1_Rock_Mossy":
						mi.set_surface_override_material(i, _get_triplanar_rock_mat("mossy"))
						continue
					elif orig.resource_name == "PS1_Obsidian_Dark":
						mi.set_surface_override_material(i, _get_triplanar_rock_mat("obsidian"))
						continue
					elif orig.resource_name == "Mat_Glacier_Rock":
						mi.set_surface_override_material(i, _get_triplanar_rock_mat("glacier_rock"))
						continue
					elif orig.resource_name == "Mat_Glacier_Ice":
						mi.set_surface_override_material(i, _get_triplanar_rock_mat("glacier_ice"))
						continue
					elif orig.resource_name == "Mat_Glacier_Snow":
						mi.set_surface_override_material(i, _get_triplanar_rock_mat("glacier_snow"))
						continue
					elif orig.resource_name == "PS1_Fern_Oros" or orig.resource_name == "PS1_Wildflower":
						# Hide crude legacy giant 3m jagged triangle spike props (replaced by smooth 128px MultiMesh flora!)
						mi.visible = false
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						continue
					var has_vcol: bool = (fmt & Mesh.ARRAY_FORMAT_COLOR) != 0
					var is_leaf: bool = ("Leaf" in orig.resource_name) or ("Tree" in node.name and orig.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED) or ("Pine" in node.name and orig.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED)
					var is_ice: bool = ("Glacier_Ice" in orig.resource_name)
					var is_ember: bool = ("Ember_Coals" in orig.resource_name)
					var is_water: bool = ("Water" in node.name)
					var is_hotspring: bool = is_water and ("HotSpring" in node.name)
					var is_hut_wall: bool = (("_Hut_" in node.name or "_Tent_" in node.name) and not ("Mat" in node.name))
					var tex_id: int = orig.albedo_texture.get_rid().get_id() if orig.albedo_texture != null else 0
					var mat_key: String = "%s|%d|%s|%d|%d|%d|%d|%d|%d" % [
						orig.resource_name, tex_id, orig.albedo_color.to_html(false),
						int(has_vcol), int(is_leaf), int(is_ice), int(is_ember), int(is_water) + int(is_hotspring), int(is_hut_wall)
					]
					if shared_ps1_mats.has(mat_key):
						mi.set_surface_override_material(i, shared_ps1_mats[mat_key])
						if is_leaf:
							mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						continue
					var sm := orig.duplicate() as StandardMaterial3D
					if has_vcol:
						sm.vertex_color_use_as_albedo = true
						sm.vertex_color_is_srgb = false
					if OS.has_feature("web"):
						# Crisp PS1 nearest mipmaps (saves 3-4x iGPU bandwidth vs 16x anisotropic!)
						sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
						if (not is_water) and (not is_ember) and (not is_leaf):
							sm.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
					else:
						sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
					sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
					sm.metallic = 0.0
					if is_leaf:
						# Crisp double-sided alpha-scissor foliage (shadow OFF -> huge gl_compatibility GPU speedup!)
						sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
						sm.alpha_scissor_threshold = 0.42
						sm.cull_mode = BaseMaterial3D.CULL_DISABLED
						sm.roughness = 0.96
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					elif is_ice:
						sm.roughness = 0.96
					elif is_ember:
						# Glowing hot cracked charcoal bed beneath living animated flames!
						sm.emission_enabled = true
						sm.emission = Color(0.88, 0.28, 0.04)
						sm.emission_energy_multiplier = 1.8
						sm.roughness = 0.96
					elif is_water:
						sm.roughness = 0.72
						sm.cull_mode = BaseMaterial3D.CULL_DISABLED
						sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						sm.albedo_color = Color(sm.albedo_color.r, sm.albedo_color.g, sm.albedo_color.b, 0.80 if is_hotspring else 0.86)
					else:
						sm.roughness = 0.96
					# Double-sided interiors so huts & tents render solid walls when player walks inside!
					if is_hut_wall:
						sm.cull_mode = BaseMaterial3D.CULL_DISABLED
					shared_ps1_mats[mat_key] = sm
					mi.set_surface_override_material(i, sm)
	for child in node.get_children():
		_apply_ps1_materials_recursive(child)


func _find_terrain_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D and "Terrain" in node.name and not ("Backdrop" in node.name):
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_terrain_mesh(child)
		if found != null:
			return found
	return null


func _strip_imported_lights(node: Node) -> void:
	if node is Light3D:
		# Keep warm campfire/pyre point lights, tone down imported Blender sun so lighting isn't blown out
		if node is DirectionalLight3D:
			node.queue_free()
			return
		elif node is OmniLight3D:
			var ol := node as OmniLight3D
			ol.light_energy = clamp(ol.light_energy * 0.04, 2.2, 8.5)
			ol.omni_range = 26.0
			ol.light_color = Color(1.0, 0.48, 0.14)
			flicker_lights.append({"light": ol, "base_energy": ol.light_energy, "base_range": ol.omni_range, "phase": randf() * TAU})
	for child in node.get_children():
		_strip_imported_lights(child)


func _register_zone_node(zone_root: Node) -> void:
	# Collect grass exclusions (Vector3(godot_x, godot_z, radius)) from zone root metadata
	if zone_root.has_meta("grass_exclusions"):
		var raw_excl = zone_root.get_meta("grass_exclusions")
		if raw_excl is Array:
			for item in raw_excl:
				if item is Vector3:
					zone_grass_exclusions.append(item)

	# Wire all Zone Atmosphere Area3D volumes & tune Ice Cave collisions so Boss & Juggernauts never snag!
	var is_glacier_zone: bool = ("Glacier" in String(zone_root.name))
	var zone_col_bodies: int = 0
	var zone_clutter_layer2: int = 0
	var stack: Array[Node] = [zone_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is StaticBody3D:
			zone_col_bodies += 1
			if is_glacier_zone:
				var sb := n as StaticBody3D
				var par_n: String = String(sb.get_parent().name) if sb.get_parent() != null else ""
				var gp_n: String = String(sb.get_parent().get_parent().name) if (sb.get_parent() != null and sb.get_parent().get_parent() != null) else ""
				var tag_s: String = par_n + "/" + gp_n
				# Replace ALL jagged concave trimesh wall & tucked-clutter colliders inside Glacier Canyon
				# with the unified, ground-anchored smooth Layer-1 BossCaveCollisionSeal envelope!
				# This guarantees IDENTICAL smooth collision for Player, Boss Kravn, Juggernauts & projectiles
				# (zero Layer-1 vs Layer-2 wall-phasing, zero V-pocket traps, zero snagging!).
				# Only Glacier_Ice_Cave_Main (smooth floor/roof), Glacier_Arch_Gate_Main (archway),
				# and outer approach boulders/spires outside the gate keep their native Layer-1 colliders.
				var disable_jagged_col: bool = (
					("CanyonWall" in tag_s)
					or ("Gate_Flank" in tag_s)
					or ("Basin_Wall" in tag_s)
					or ("Basin_SeamPlug" in tag_s)
					or ("Corridor_Boulder" in tag_s)
					or ("Corridor_Spire" in tag_s)
					or ("Cave_Guard_Spire" in tag_s)
					or ("Transition_IceBoulder_05" in tag_s)
					or ("Transition_IceBoulder_06" in tag_s)
					or ("Transition_IceBoulder_07" in tag_s)
					or ("Hero_Stag_Remains_Vista" in tag_s)
					or ("SnowPine" in tag_s)
					or ("IceCave_Campfire" in tag_s)
				)
				if disable_jagged_col:
					sb.collision_layer = 0
					sb.collision_mask = 0
					for csh in sb.get_children():
						if csh is CollisionShape3D:
							(csh as CollisionShape3D).disabled = true
					zone_clutter_layer2 += 1
				else:
					sb.collision_layer = 1
					sb.collision_mask = 1
		elif n is OmniLight3D and ("Hearth" in String(n.name) or "Fire" in String(n.name)):
			var ol := n as OmniLight3D
			ol.shadow_enabled = false
			flicker_lights.append({"light": ol, "base_energy": ol.light_energy, "base_range": ol.omni_range, "phase": randf() * TAU})
		elif n is CPUParticles3D:
			zone_particles.append(n as CPUParticles3D)
		elif n is Area3D and n.is_in_group("zone_atmosphere"):
			var area := n as Area3D
			area.body_entered.connect(_on_zone_area_entered.bind(area))
			area.body_exited.connect(_on_zone_area_exited.bind(area))
		elif n is MeshInstance3D:
			var zmi := n as MeshInstance3D
			var zmname: String = String(zmi.name)
			if zmi.mesh != null and ("Hut" in zmname or "Tent" in zmname or "Pyre" in zmname or ("Campfire" in zmname and not is_glacier_zone)):
				var za: AABB = zmi.mesh.get_aabb()
				var zx: Transform3D = zmi.global_transform
				var zs: Vector3 = zx.basis.get_scale()
				var zws := Vector3(za.size.x * absf(zs.x), za.size.y * absf(zs.y), za.size.z * absf(zs.z))
				var zc: Vector3 = zx * za.get_center()
				var zrad: float = maxf(zws.x, zws.z) * 0.52 + (1.25 if ("Hut" in zmname or "Tent" in zmname) else 0.90)
				camp_obstacles.append(Vector3(zc.x, zc.z, zrad))
	if is_glacier_zone:
		_build_boss_cave_collision_seal(zone_root)
	print("ZONE READY [", zone_root.name, "]: static_colliders=", zone_col_bodies, " clutter_layer2=", zone_clutter_layer2, " grass_exclusions=", zone_grass_exclusions.size())


func _add_ice_barrier_segment(parent: Node3D, bname: String, a_xz: Vector2, b_xz: Vector2, thickness: float = 3.0) -> void:
	var flat: Vector2 = b_xz - a_xz
	var seg_len: float = flat.length()
	if seg_len < 0.35:
		return
	# Sample BaseTerrain-only heightmap along 5 points (NEVER raycast Layer-1 arch/cave roofs!)
	# so every barrier ALWAYS sinks 8m below the lowest ground point and rises 26m above the highest.
	var min_gy: float = INF
	var max_gy: float = -INF
	for k in range(5):
		var u: float = float(k) * 0.25
		var sx: float = lerpf(a_xz.x, b_xz.x, u)
		var sz: float = lerpf(a_xz.y, b_xz.y, u)
		var gy: float = sample_terrain_height_fast(sx, sz, 40.0)
		min_gy = minf(min_gy, gy)
		max_gy = maxf(max_gy, gy)
	if min_gy >= 9999.0 or max_gy <= -9999.0:
		min_gy = 28.0
		max_gy = 50.0
	var y_bot: float = min_gy - 8.0
	var y_top: float = max_gy + 26.0
	var box_h: float = maxf(y_top - y_bot, 34.0)
	var mid_x: float = (a_xz.x + b_xz.x) * 0.5
	var mid_z: float = (a_xz.y + b_xz.y) * 0.5

	var sb := StaticBody3D.new()
	sb.name = bname
	sb.collision_layer = 1
	sb.collision_mask = 1
	sb.position = Vector3(mid_x, (y_bot + y_top) * 0.5, mid_z)
	sb.rotation.y = atan2(flat.x, flat.y)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	# Generous +1.6m end overlap seals every corner joint watertight!
	box.size = Vector3(thickness, box_h, seg_len + 1.6)
	cs.shape = box
	sb.add_child(cs)
	parent.add_child(sb)


func _add_ice_floor_safety_slab(parent: Node3D, sname: String, a_xz: Vector2, b_xz: Vector2, width: float = 12.5) -> void:
	# Smooth inclined Layer-1 safety floor slab seated 0.55m below the BaseTerrain snow centerline
	# (uses sample_terrain_height_fast so Arch Gate & Ice Cave roofs can NEVER tilt a slab upward!).
	var flat: Vector2 = b_xz - a_xz
	var seg_len: float = flat.length()
	if seg_len < 0.5:
		return
	var ya: float = sample_terrain_height_fast(a_xz.x, a_xz.y, 40.0) - 0.55
	var yb: float = sample_terrain_height_fast(b_xz.x, b_xz.y, 40.0) - 0.55
	var p_a := Vector3(a_xz.x, ya, a_xz.y)
	var p_b := Vector3(b_xz.x, yb, b_xz.y)
	var span: Vector3 = p_b - p_a
	var full_len: float = span.length()
	var fwd: Vector3 = span / maxf(full_len, 0.001)
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	var up: Vector3 = fwd.cross(right).normalized()

	var sb := StaticBody3D.new()
	sb.name = sname
	sb.collision_layer = 1
	sb.collision_mask = 1
	var mid: Vector3 = (p_a + p_b) * 0.5 - up * 0.60
	sb.transform = Transform3D(Basis(right, up, fwd), mid)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, 1.2, full_len + 1.4)
	cs.shape = box
	sb.add_child(cs)
	parent.add_child(sb)


func _build_boss_cave_collision_seal(zone_root: Node) -> void:
	# Unified, watertight, ground-anchored Layer-1 smooth BoxShape3D containment envelope
	# hugging the EXACT flat-ground snow edge of Boss Kravn's Ice Cave, Frozen Basin,
	# Glacier Canyon corridor, and Glacier_Arch_Gate_Main + Gate_Flank wings.
	# Completely seals off the steep -6m..-9m outer terrain drop-off trenches!
	var seal_root := Node3D.new()
	seal_root.name = "BossCaveCollisionSeal"
	zone_root.add_child(seal_root)

	# 1. Ice Cave rear wall (45-deg chamfered corners behind Boss Kravn -> zero rear pinch traps!)
	_add_ice_barrier_segment(seal_root, "Seal_Cave_Back", Vector2(-124.02, -401.90), Vector2(-120.58, -406.28), 3.0)

	# 2. Continuous SW flat-ground containment wall: Cave -> Basin -> Corridor -> Arch Gate SW leg
	_add_ice_barrier_segment(seal_root, "Seal_SW_0", Vector2(-124.32, -400.74), Vector2(-123.63, -396.37), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_SW_1", Vector2(-123.15, -395.49), Vector2(-110.37, -383.97), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_SW_2", Vector2(-110.31, -383.92), Vector2(-97.75, -373.69), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_SW_3", Vector2(-97.68, -373.64), Vector2(-78.96, -360.12), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_SW_4", Vector2(-79.07, -360.20), Vector2(-54.72, -338.97), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_SW_5", Vector2(-54.80, -339.04), Vector2(-28.97, -313.21), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_SW_6", Vector2(-29.01, -313.26), Vector2(-9.20, -291.79), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_SW_7", Vector2(-9.33, -291.94), Vector2(-4.40, -284.94), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_SW_8", Vector2(-4.49, -285.08), Vector2(2.21, -272.96), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_SW_9", Vector2(2.31, -272.79), Vector2(8.42, -264.51), 3.0)

	# 3. Continuous NE flat-ground containment wall: Cave -> Basin -> Corridor -> Arch Gate NE leg
	_add_ice_barrier_segment(seal_root, "Seal_NE_0", Vector2(-119.52, -406.85), Vector2(-115.11, -407.22), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_NE_1", Vector2(-114.14, -406.96), Vector2(-99.92, -397.27), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_NE_2", Vector2(-99.95, -397.28), Vector2(-86.38, -388.40), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_NE_3", Vector2(-86.16, -388.22), Vector2(-69.01, -371.59), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_NE_4", Vector2(-69.02, -371.60), Vector2(-45.23, -348.99), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_NE_5", Vector2(-45.20, -348.96), Vector2(-19.03, -322.79), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_NE_6", Vector2(-18.97, -322.72), Vector2(0.99, -300.00), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_NE_7", Vector2(1.14, -299.81), Vector2(6.30, -291.59), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_NE_8", Vector2(6.22, -291.70), Vector2(14.09, -281.51), 3.0)
	_add_ice_barrier_segment(seal_root, "Seal_NE_9", Vector2(14.11, -281.49), Vector2(20.22, -273.20), 3.0)

	# 4. Outer Gate Flank wing barriers sealing both sides of Glacier_Arch_Gate_Main
	_add_ice_barrier_segment(seal_root, "Seal_Flank_SW_0", Vector2(9.62, -265.40), Vector2(-2.50, -261.00), 3.6)
	_add_ice_barrier_segment(seal_root, "Seal_Flank_SW_1", Vector2(-2.50, -261.00), Vector2(-15.00, -249.00), 3.6)
	_add_ice_barrier_segment(seal_root, "Seal_Flank_NE_0", Vector2(19.01, -272.31), Vector2(27.00, -282.50), 3.6)
	_add_ice_barrier_segment(seal_root, "Seal_Flank_NE_1", Vector2(27.00, -282.50), Vector2(42.00, -288.00), 3.6)

	# 5. Smooth floor safety deck bridging any minor snow-edge dips along the corridor
	_add_ice_floor_safety_slab(seal_root, "FloorDeck_0", Vector2(-105.0, -390.5), Vector2(-92.0, -381.0), 17.0)
	_add_ice_floor_safety_slab(seal_root, "FloorDeck_1", Vector2(-92.0, -381.0), Vector2(-74.0, -366.0), 16.0)
	_add_ice_floor_safety_slab(seal_root, "FloorDeck_2", Vector2(-74.0, -366.0), Vector2(-50.0, -344.0), 13.0)
	_add_ice_floor_safety_slab(seal_root, "FloorDeck_3", Vector2(-50.0, -344.0), Vector2(-24.0, -318.0), 12.5)
	_add_ice_floor_safety_slab(seal_root, "FloorDeck_4", Vector2(-24.0, -318.0), Vector2(-4.0, -296.0), 12.0)
	_add_ice_floor_safety_slab(seal_root, "FloorDeck_5", Vector2(-4.0, -296.0), Vector2(11.2, -273.1), 11.5)


func _on_zone_area_entered(body: Node3D, area: Area3D) -> void:
	if body == player and not active_zone_areas.has(area):
		active_zone_areas.append(area)


func _on_zone_area_exited(body: Node3D, area: Area3D) -> void:
	if body == player:
		active_zone_areas.erase(area)


func _load_oros_map() -> void:
	zone_grass_exclusions.clear()
	active_zone_areas.clear()
	camp_obstacles.clear()

	# Prefer separated modular architecture (base_terrain + backdrop + legacy_props + handcrafted zones)!
	if ResourceLoader.exists(BASE_TERRAIN_PATH):
		var world_root := Node3D.new()
		world_root.name = "OrosValley"
		add_child(world_root)

		var base_ps := load(BASE_TERRAIN_PATH) as PackedScene
		var terrain_mi: MeshInstance3D = null
		if base_ps != null:
			var base_inst := base_ps.instantiate()
			base_inst.name = "BaseTerrain"
			world_root.add_child(base_inst)
			_apply_ps1_materials_recursive(base_inst)
			terrain_mi = _find_terrain_mesh(base_inst)
			base_terrain_mi = terrain_mi
			if terrain_mi != null:
				_sculpt_sw_stronghold_approach(terrain_mi)
				terrain_mi.create_trimesh_collision()
				_tag_terrain_ground_layer(terrain_mi)
				_bake_terrain_height_grid(terrain_mi)

		# Separate 360-degree Asymmetric Alpine Backdrop (zero physics collision!)
		if ResourceLoader.exists(BACKDROP_PATH):
			var bd_ps := load(BACKDROP_PATH) as PackedScene
			if bd_ps != null:
				var bd_inst := bd_ps.instantiate()
				bd_inst.name = "BackdropMountains"
				world_root.add_child(bd_inst)
				_apply_ps1_materials_recursive(bd_inst)

		# Mount handcrafted modular Zone scenes (each comes with native `-colonly` colliders, particles & Area3D!)
		var zones_root := Node3D.new()
		zones_root.name = "HandcraftedZones"
		world_root.add_child(zones_root)
		for zpath in ZONE_SCENES:
			if not ResourceLoader.exists(zpath):
				continue
			var zps := load(zpath) as PackedScene
			if zps == null:
				continue
			var zinst := zps.instantiate()
			zones_root.add_child(zinst)
			_apply_ps1_materials_recursive(zinst)
			_register_zone_node(zinst)
			print("MOUNTED HANDCRAFTED ZONE: ", zinst.name)

		# Legacy valley props outside manual zone exclusions (camps, trees, rocks)
		if ResourceLoader.exists(LEGACY_PROPS_PATH):
			var lp_ps := load(LEGACY_PROPS_PATH) as PackedScene
			if lp_ps != null:
				var lp_inst := lp_ps.instantiate()
				lp_inst.name = "LegacyValleyProps"
				world_root.add_child(lp_inst)
				_collect_legacy_prop_templates(lp_inst)
				_apply_ps1_materials_recursive(lp_inst)
				_optimize_static_props_lod(lp_inst)
				_strip_imported_lights(lp_inst)
				_build_map_prop_collisions(lp_inst)

		# Spawn living animated shader flames, ember sparks & smoke across ALL campfires/pyres (legacy + zones)!
		_spawn_camp_fire_and_smoke(world_root)

		if terrain_mi != null:
			_scatter_ps1_grass_multimeshes(terrain_mi)
		else:
			_create_fallback_ground()
		return

	# Fallback to monolithic legacy map_valley.glb
	if not ResourceLoader.exists(MAP_PATH):
		push_warning("Neither base_terrain.glb nor map_valley.glb found, creating flat fallback ground.")
		_create_fallback_ground()
		return

	var map_scene := load(MAP_PATH) as PackedScene
	if map_scene == null:
		_create_fallback_ground()
		return

	var map_inst := map_scene.instantiate()
	map_inst.name = "OrosValley"
	add_child(map_inst)

	_apply_ps1_materials_recursive(map_inst)
	_strip_imported_lights(map_inst)

	var terrain_mi := _find_terrain_mesh(map_inst)
	base_terrain_mi = terrain_mi
	if terrain_mi != null:
		terrain_mi.create_trimesh_collision()
		_tag_terrain_ground_layer(terrain_mi)
		_bake_terrain_height_grid(terrain_mi)
		_scatter_ps1_grass_multimeshes(terrain_mi)
	else:
		_create_fallback_ground()
	_optimize_static_props_lod(map_inst)
	_collect_legacy_prop_templates(map_inst)
	_build_map_prop_collisions(map_inst)
	_spawn_camp_fire_and_smoke(map_inst)


func _collect_legacy_prop_templates(root: Node) -> void:
	legacy_prop_meshes.clear()
	var wanted := ["POI_Mammoth_Bone_Hut", "POI_Prehistoric_Hut", "POI_Tent_Hide", "POI_Stake_Wood", "POI_Bone_Totem"]
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var rname: String = String(mi.mesh.resource_name)
			for tag in wanted:
				if (tag in rname) and not legacy_prop_meshes.has(tag):
					legacy_prop_meshes[tag] = mi.mesh


const EXTRA_FOOTHILL_OUTPOST_SPECS := [
	# [id, display_name, campfire_name, target_x, target_z, n_spear, n_knife, n_tanker, is_pyre, detect_r, rewards]
	["foothill_nnw_pass",     "NW Frost Pass Camp",       "NW Frost Pass Bonfire",     -215.0, -325.0, 3, 1, 2, true,  52.0, {"stone": 3, "branch": 3, "meat": 2}],
	["foothill_nne_ridge",    "NE Snow Ridge Camp",       "NE Snow Ridge Bonfire",      165.0, -340.0, 3, 1, 2, true,  52.0, {"stone": 3, "branch": 3, "meat": 2}],
	["foothill_east_volcano", "East Obsidian Foothill",   "East Obsidian Campfire",     340.0, -105.0, 2, 2, 1, false, 48.0, {"stone": 3, "branch": 2, "meat": 2}],
	["foothill_east_basalt",  "East Basalt Foothill",     "East Basalt Campfire",       345.0,   75.0, 2, 2, 1, false, 48.0, {"stone": 3, "branch": 2, "meat": 2}],
	["foothill_se_canyon",    "SE Redrock Fortress",      "SE Redrock Bonfire",         280.0,  255.0, 2, 2, 2, true,  54.0, {"stone": 3, "branch": 3, "meat": 2}],
	["foothill_south_pass",   "South Foothill Pass",      "South Foothill Campfire",    115.0,  345.0, 2, 2, 1, false, 48.0, {"stone": 2, "branch": 2, "meat": 2}],
	["foothill_ssw_marsh",    "SW Marsh Foothill",        "SW Marsh Campfire",         -145.0,  345.0, 2, 2, 1, false, 48.0, {"stone": 2, "branch": 2, "meat": 2}],
	["foothill_west_taiga",   "West Taiga Foothill",      "West Taiga Campfire",       -340.0, -110.0, 2, 2, 1, false, 48.0, {"stone": 2, "branch": 3, "meat": 2}],
	["foothill_wsw_cliff",    "West Cliff Foothill",      "West Cliff Campfire",       -345.0,   95.0, 2, 2, 1, false, 48.0, {"stone": 3, "branch": 2, "meat": 2}],
	["canyon_redrock_watch",  "Redrock Canyon Watch",     "Redrock Watch Campfire",     175.0,  225.0, 2, 1, 1, false, 44.0, {"stone": 2, "branch": 2, "meat": 1}],
]


func _is_camp_footprint_dry(cx: float, cz: float, check_r: float = 14.0) -> bool:
	if float(get_water_info(Vector3(cx, 0.0, cz))["y"]) > -900.0:
		return false
	for k in range(8):
		var ang: float = float(k) * (TAU / 8.0)
		var px: float = cx + cos(ang) * check_r
		var pz: float = cz + sin(ang) * check_r
		if float(get_water_info(Vector3(px, 0.0, pz))["y"]) > -900.0:
			return false
	return true


func _find_flattest_dry_camp_site(target_xz: Vector2, search_r: float = 20.0) -> Vector3:
	var best_pos := Vector3(target_xz.x, _ground_height_at(target_xz.x, target_xz.y, 35.0), target_xz.y)
	var best_score: float = INF
	var found_any: bool = false

	# Search concentric grid within ±search_r for dryest & flattest foothill shelf!
	var step: float = 4.0
	var steps_n: int = int(search_r / step)
	for iz in range(-steps_n, steps_n + 1):
		for ix in range(-steps_n, steps_n + 1):
			var off := Vector2(float(ix) * step, float(iz) * step)
			var dist_t: float = off.length()
			if dist_t > search_r + 0.1:
				continue
			var cx: float = clampf(target_xz.x + off.x, -455.0, 455.0)
			var cz: float = clampf(target_xz.y + off.y, -455.0, 455.0)
			if not _is_camp_footprint_dry(cx, cz, 14.0):
				continue
			if not _is_spot_clear_of_camps(cx, cz, 38.0):
				continue
			var cy: float = _ground_height_at(cx, cz, -100.0)
			if cy < 11.2 or cy > 140.0:
				continue
			var max_d6: float = 0.0
			var sum_d11: float = 0.0
			for k in range(8):
				var a: float = float(k) * (TAU / 8.0)
				var h6: float = _ground_height_at(cx + cos(a) * 6.0, cz + sin(a) * 6.0, cy)
				var h11: float = _ground_height_at(cx + cos(a) * 11.0, cz + sin(a) * 11.0, cy)
				max_d6 = maxf(max_d6, absf(h6 - cy))
				sum_d11 += absf(h11 - cy)
			var avg_d11: float = sum_d11 / 8.0
			var score: float = max_d6 * 2.2 + avg_d11 * 1.4 + dist_t * 0.025
			if score < best_score:
				best_score = score
				best_pos = Vector3(cx, cy, cz)
				found_any = true

	if not found_any:
		# Fallback: strictly guarantee dry center even on steep ridge
		for r_try in [0.0, 6.0, 12.0, 18.0]:
			for k in range(12):
				var a: float = float(k) * (TAU / 12.0)
				var cx: float = clampf(target_xz.x + cos(a) * r_try, -455.0, 455.0)
				var cz: float = clampf(target_xz.y + sin(a) * r_try, -455.0, 455.0)
				if float(get_water_info(Vector3(cx, 0.0, cz))["y"]) < -900.0:
					var cy: float = _ground_height_at(cx, cz, 35.0)
					if cy >= 11.0:
						return Vector3(cx, cy, cz)
	return best_pos


func _seat_hut_ground_y(hx: float, hz: float, ref_y: float, half_span: float = 2.4) -> float:
	var hc: float = _ground_height_at(hx, hz, ref_y)
	var min_c: float = hc
	for off in [Vector2(half_span, 0.0), Vector2(-half_span, 0.0), Vector2(0.0, half_span), Vector2(0.0, -half_span)]:
		min_c = minf(min_c, _ground_height_at(hx + off.x, hz + off.y, hc))
	# Sink rim subtly into slope so huts/tents hug foothill hillsides without ever hovering!
	return minf(hc, min_c + 0.25) - 0.14


func _spawn_extra_foothill_outposts() -> void:
	extra_foothill_sites.clear()
	var campfire_ps := load("res://assets/props/poi_campfire.glb") as PackedScene if ResourceLoader.exists("res://assets/props/poi_campfire.glb") else null
	var pyre_ps := load("res://assets/props/poi_bonfire_pyre.glb") as PackedScene if ResourceLoader.exists("res://assets/props/poi_bonfire_pyre.glb") else null
	var mat_ps := load("res://assets/props/prop_sleeping_mat.glb") as PackedScene if ResourceLoader.exists("res://assets/props/prop_sleeping_mat.glb") else null

	var extra_root := Node3D.new()
	extra_root.name = "ExtraFoothillOutposts"
	add_child(extra_root)

	var rng := RandomNumberGenerator.new()
	rng.seed = 20261224

	for spec in EXTRA_FOOTHILL_OUTPOST_SPECS:
		var cid: String = String(spec[0])
		var tx: float = float(spec[3])
		var tz: float = float(spec[4])
		var is_pyre: bool = bool(spec[8])

		var site: Vector3 = _find_flattest_dry_camp_site(Vector2(tx, tz), 20.0)
		extra_foothill_sites[cid] = site

		var camp_node := Node3D.new()
		camp_node.name = "Camp_%s" % cid
		extra_root.add_child(camp_node)

		# 1. Central Pyre or Campfire + matching warm flickering OmniLight3D
		var fire_ps: PackedScene = pyre_ps if (is_pyre and pyre_ps != null) else campfire_ps
		if fire_ps != null:
			var f_inst := fire_ps.instantiate() as Node3D
			f_inst.name = "%s_%s" % [cid, "Pyre" if is_pyre else "Campfire"]
			f_inst.position = Vector3(site.x, site.y - (0.12 if is_pyre else 0.04), site.z)
			f_inst.rotation = Vector3(0.0, rng.randf_range(0.0, TAU), 0.0)
			f_inst.scale = Vector3.ONE * (1.32 if is_pyre else 1.30)
			camp_node.add_child(f_inst)

		var ol := OmniLight3D.new()
		ol.name = "%s_Light" % cid
		ol.position = Vector3(site.x, site.y + (4.2 if is_pyre else 2.2), site.z)
		ol.light_color = Color(1.0, 0.48, 0.14)
		ol.light_energy = 4.6 if is_pyre else 3.2
		ol.omni_range = 26.0 if is_pyre else 19.0
		ol.shadow_enabled = false
		camp_node.add_child(ol)
		flicker_lights.append({"light": ol, "base_energy": ol.light_energy, "base_range": ol.omni_range, "phase": rng.randf_range(0.0, TAU)})

		# 2. Architectural ring of Mammoth Bone Huts, Prehistoric Huts & Hide Tents (14..15.2m ring)
		var hut_keys: Array[String]
		if cid in ["foothill_nnw_pass", "foothill_nne_ridge"]:
			hut_keys = ["POI_Mammoth_Bone_Hut", "POI_Mammoth_Bone_Hut", "POI_Tent_Hide"]
		elif cid == "foothill_se_canyon":
			hut_keys = ["POI_Mammoth_Bone_Hut", "POI_Prehistoric_Hut", "POI_Tent_Hide"]
		elif cid == "canyon_redrock_watch":
			hut_keys = ["POI_Prehistoric_Hut", "POI_Tent_Hide"]
		else:
			hut_keys = ["POI_Mammoth_Bone_Hut", "POI_Prehistoric_Hut", "POI_Tent_Hide"]

		var gate_ang: float = atan2(-site.z, -site.x) # Entrance faces inward toward Oros Valley center!
		var hut_r: float = 15.2 if is_pyre else 14.0
		for h_i in range(hut_keys.size()):
			var hkey: String = hut_keys[h_i]
			var hmesh: Variant = legacy_prop_meshes.get(hkey, null)
			if hmesh == null:
				continue
			# Place huts on the mountain-facing arc opposite the valley gate
			var arc_off: float = gate_ang + PI + (float(h_i) - float(hut_keys.size() - 1) * 0.5) * 1.38 + rng.randf_range(-0.14, 0.14)
			var hx: float = clampf(site.x + cos(arc_off) * hut_r, -470.0, 470.0)
			var hz: float = clampf(site.z + sin(arc_off) * hut_r, -470.0, 470.0)
			if float(get_water_info(Vector3(hx, 0.0, hz))["y"]) > -900.0:
				arc_off += 0.65
				hx = clampf(site.x + cos(arc_off) * hut_r, -470.0, 470.0)
				hz = clampf(site.z + sin(arc_off) * hut_r, -470.0, 470.0)
			var hy: float = _seat_hut_ground_y(hx, hz, site.y, 2.4)
			var h_yaw: float = atan2(site.x - hx, site.z - hz)
			var hscl: float = rng.randf_range(1.26, 1.44) if ("Hut" in hkey) else rng.randf_range(1.18, 1.34)

			var hmi := MeshInstance3D.new()
			var is_tent: bool = ("Tent" in hkey)
			hmi.name = "%s_%s_%d" % [cid, "Tent" if is_tent else "Hut", h_i + 1]
			hmi.mesh = hmesh
			hmi.position = Vector3(hx, hy, hz)
			hmi.rotation = Vector3(0.0, h_yaw, 0.0)
			hmi.scale = Vector3.ONE * hscl
			camp_node.add_child(hmi)

			# Sleeping mat tucked neatly beside/inside each hut
			if mat_ps != null:
				var mi_mat := mat_ps.instantiate() as Node3D
				mi_mat.name = "%s_HutMat_%d" % [cid, h_i + 1]
				var mx: float = hx + sin(h_yaw) * (0.45 * hscl)
				var mz: float = hz + cos(h_yaw) * (0.45 * hscl)
				var my: float = _ground_height_at(mx, mz, hy) + 0.03
				mi_mat.position = Vector3(mx, my, mz)
				mi_mat.rotation = Vector3(0.0, h_yaw, 0.0)
				mi_mat.scale = Vector3.ONE * 1.05
				camp_node.add_child(mi_mat)

		# 3. Outdoor Sleeping Mats near the hearth
		if mat_ps != null:
			var n_mats: int = 3 if is_pyre else 2
			var mat_r: float = 5.2 if is_pyre else 3.8
			for m_i in range(n_mats):
				var mang: float = gate_ang + 1.15 + float(m_i) * (TAU / float(n_mats + 1))
				var mx: float = site.x + cos(mang) * mat_r
				var mz: float = site.z + sin(mang) * mat_r
				var my: float = _ground_height_at(mx, mz, site.y) + 0.02
				var m_inst := mat_ps.instantiate() as Node3D
				m_inst.name = "%s_OutpostMat_%d" % [cid, m_i + 1]
				m_inst.position = Vector3(mx, my, mz)
				m_inst.rotation = Vector3(0.0, atan2(site.x - mx, site.z - mz) + rng.randf_range(-0.2, 0.2), 0.0)
				m_inst.scale = Vector3.ONE * rng.randf_range(1.02, 1.12)
				camp_node.add_child(m_inst)

		# 4. Sharpened Wood Stake Palisade & Bone Totem Gateposts facing the valley!
		var stake_mesh: Variant = legacy_prop_meshes.get("POI_Stake_Wood", null)
		var totem_mesh: Variant = legacy_prop_meshes.get("POI_Bone_Totem", null)
		var palisade_r: float = hut_r + 6.4
		if stake_mesh != null:
			var stake_n: int = 14 if is_pyre else 10
			for k in range(stake_n):
				var ang: float = gate_ang + 0.56 + (TAU - 1.12) * (float(k) / float(maxi(stake_n - 1, 1)))
				var sx: float = clampf(site.x + cos(ang) * palisade_r, -475.0, 475.0)
				var sz: float = clampf(site.z + sin(ang) * palisade_r, -475.0, 475.0)
				if float(get_water_info(Vector3(sx, 0.0, sz))["y"]) > -900.0:
					continue
				var sy: float = _ground_height_at(sx, sz, site.y) - 0.24
				var smi := MeshInstance3D.new()
				smi.name = "%s_Stake_%02d" % [cid, k + 1]
				smi.mesh = stake_mesh
				smi.position = Vector3(sx, sy, sz)
				smi.rotation = Vector3(rng.randf_range(-0.08, 0.08), atan2(sx - site.x, sz - site.z), rng.randf_range(-0.08, 0.08))
				smi.scale = Vector3.ONE * rng.randf_range(1.38, 1.72)
				camp_node.add_child(smi)

		if totem_mesh != null:
			for s_idx in range(2):
				var side_off: float = -0.30 if s_idx == 0 else 0.30
				var tang: float = gate_ang + side_off
				var gx: float = clampf(site.x + cos(tang) * (palisade_r + 1.2), -475.0, 475.0)
				var gz: float = clampf(site.z + sin(tang) * (palisade_r + 1.2), -475.0, 475.0)
				if float(get_water_info(Vector3(gx, 0.0, gz))["y"]) > -900.0:
					continue
				var gy: float = _ground_height_at(gx, gz, site.y) - 0.14
				var tmi := MeshInstance3D.new()
				tmi.name = "%s_GateTotem_%d" % [cid, s_idx + 1]
				tmi.mesh = totem_mesh
				tmi.position = Vector3(gx, gy, gz)
				tmi.rotation = Vector3(0.0, atan2(gx - site.x, gz - site.z), 0.0)
				tmi.scale = Vector3.ONE * (rng.randf_range(1.48, 1.75) if is_pyre else rng.randf_range(1.28, 1.48))
				camp_node.add_child(tmi)

	_apply_ps1_materials_recursive(extra_root)
	_build_map_prop_collisions(extra_root)
	_spawn_camp_fire_and_smoke(extra_root)
	_optimize_static_props_lod(extra_root)
	print("EXTRA FOOTHILL OUTPOSTS BUILT: count=", extra_foothill_sites.size(), " total_campfires=", campfire_entries.size(), " camp_obstacles=", camp_obstacles.size())


func _build_map_prop_collisions(map_root: Node3D) -> void:
	# Pack all fast primitive colliders (trees, huts, pyres, campfires, stakes, totems, rocks)
	# into ONE StaticBody3D so physics stays rock-solid & 60+ FPS across the entire 3.8km valley!
	var sb := StaticBody3D.new()
	sb.name = "PropColliders" if get_node_or_null("PropColliders") == null else "PropColliders_Extra"
	add_child(sb)

	var shape_count: int = 0
	var trimesh_count: int = 0
	var stack: Array[Node] = [map_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var mname: String = String(mi.name)

		# Skip terrain (already collided), walk-through bushes/grass, sleeping mats, small loot, and water!
		if "Terrain" in mname or "Flora" in mname or "Loot" in mname or "Water" in mname or "Mat" in mname:
			if "Loot_" in mname:
				_register_existing_loot_node(mi)
			continue

		# Clear trees/rocks/boulders buried or obstructing the sculpted SW Foothill Stronghold approach trails!
		if not ("Cave_" in mname or "_Hut_" in mname or "_Tent_" in mname or "Campfire" in mname or "Pyre" in mname):
			var sw_chk_pos: Vector3 = mi.global_transform * mi.mesh.get_aabb().get_center()
			if _is_in_sw_stronghold_ramp(sw_chk_pos):
				mi.visible = false
				continue

		# Exact trimesh collision for hollow walkable structures AND all boulders/rocks
		# (eliminates BoxShape3D sinking knee-deep into rocks & floating box corners on tilted stones!).
		if "Cave_" in mname or "Mammoth_Skeleton_" in mname or "_Hut_" in mname or "_Tent_" in mname or "Rock" in mname or "Boulder" in mname:
			var h_aabb: AABB = mi.mesh.get_aabb()
			var h_xform: Transform3D = mi.global_transform
			var h_scale: Vector3 = h_xform.basis.get_scale()
			var h_wsz := Vector3(h_aabb.size.x * absf(h_scale.x), h_aabb.size.y * absf(h_scale.y), h_aabb.size.z * absf(h_scale.z))
			var h_center: Vector3 = h_xform * h_aabb.get_center()
			if "_Hut_" in mname or "_Tent_" in mname:
				var hr_camp: float = maxf(h_wsz.x, h_wsz.z) * 0.54 + 1.35
				camp_obstacles.append(Vector3(h_center.x, h_center.z, hr_camp))
				_register_world_obstacle(h_center.x, h_center.z, maxf(h_wsz.x, h_wsz.z) * 0.52 + 0.55)
			elif ("Rock" in mname or "Boulder" in mname or "Mammoth_Skeleton_" in mname) and not ("Cave_" in mname):
				# Register every boulder/rock in O(1) spatial obstacle grid so wildlife NEVER clips into slope boulders!
				var rr_obs: float = clampf(maxf(h_wsz.x, h_wsz.z) * 0.46, 0.55, 14.0)
				if h_wsz.y >= 0.45:
					_register_world_obstacle(h_center.x, h_center.z, rr_obs)
			# On WebGL/WASM, pack fast primitive shapes for ~550 static rocks/huts (only keep trimesh for hollow Caves!)
			# Cuts startup physics build time by ~85% AND speeds up combat raycasts on Chrome iGPU!
			if OS.has_feature("web") and not ("Cave_" in mname):
				var cs_w := CollisionShape3D.new()
				if "_Hut_" in mname or "_Tent_" in mname:
					var cyl_h := CylinderShape3D.new()
					cyl_h.radius = maxf(minf(h_wsz.x, h_wsz.z) * 0.44, 1.1)
					cyl_h.height = maxf(h_wsz.y * 0.85, 2.6)
					cs_w.shape = cyl_h
					cs_w.transform = Transform3D(Basis.IDENTITY, Vector3(h_center.x, h_center.y, h_center.z))
				else:
					var box_r := BoxShape3D.new()
					box_r.size = Vector3(maxf(h_wsz.x * 0.78, 0.5), maxf(h_wsz.y * 0.78, 0.5), maxf(h_wsz.z * 0.78, 0.5))
					cs_w.shape = box_r
					cs_w.transform = Transform3D(Basis(Vector3.UP, h_xform.basis.get_euler().y), h_center)
				sb.add_child(cs_w)
				shape_count += 1
				continue
			mi.create_trimesh_collision()
			trimesh_count += 1
			continue

		var local_aabb: AABB = mi.mesh.get_aabb()
		var gxform: Transform3D = mi.global_transform
		var gscale: Vector3 = gxform.basis.get_scale()
		var abs_sx: float = absf(gscale.x)
		var abs_sy: float = absf(gscale.y)
		var abs_sz: float = absf(gscale.z)
		var w_sz := Vector3(local_aabb.size.x * abs_sx, local_aabb.size.y * abs_sy, local_aabb.size.z * abs_sz)
		var g_center: Vector3 = gxform * local_aabb.get_center()
		var g_bottom_y: float = (gxform * Vector3(local_aabb.get_center().x, local_aabb.position.y, local_aabb.get_center().z)).y
		var yaw_basis: Basis = Basis(Vector3.UP, gxform.basis.get_euler().y)

		var cs := CollisionShape3D.new()
		if "Tree" in mname:
			# Measure actual bark trunk radius directly from base ring vertices & anchor at gxform.origin
			# (avoids asymmetric canopy AABB shift and undersized 0.52m caps that swallowed knives!).
			var trunk_r: float = 0.0
			var avg_sx: float = (abs_sx + abs_sz) * 0.5
			var trunk_arr: Array = mi.mesh.surface_get_arrays(0)
			if not trunk_arr.is_empty():
				var t_verts: PackedVector3Array = trunk_arr[Mesh.ARRAY_VERTEX]
				var base_max: float = 0.0
				for tv in t_verts:
					if tv.y < 0.05:
						var vr: float = Vector2(tv.x, tv.z).length() * avg_sx
						if vr > base_max:
							base_max = vr
				if base_max > 0.05:
					# Slight taper from flared root base to chest height (deadwood has flared snag roots)
					trunk_r = clampf(base_max * 0.78, 0.24, 1.15)
			if trunk_r <= 0.0:
				trunk_r = clampf(minf(w_sz.x, w_sz.z) * 0.075, 0.28, 0.95)
			var cyl := CylinderShape3D.new()
			cyl.radius = trunk_r
			cyl.height = maxf(w_sz.y * 0.65, 3.2)
			cs.shape = cyl
			var trunk_basis: Basis = gxform.basis.orthonormalized()
			var trunk_pos: Vector3 = gxform.origin + trunk_basis.y * (cyl.height * 0.5)
			cs.transform = Transform3D(trunk_basis, trunk_pos)
			_register_world_obstacle(gxform.origin.x, gxform.origin.z, trunk_r + 0.25)
		elif "Pyre" in mname:
			var cyl_p := CylinderShape3D.new()
			cyl_p.radius = maxf(minf(w_sz.x, w_sz.z) * 0.45, 1.8)
			cyl_p.height = maxf(w_sz.y * 0.62, 3.2)
			cs.shape = cyl_p
			cs.transform = Transform3D(Basis.IDENTITY, Vector3(g_center.x, g_bottom_y + cyl_p.height * 0.5, g_center.z))
			camp_obstacles.append(Vector3(g_center.x, g_center.z, cyl_p.radius + 1.05))
			_register_world_obstacle(g_center.x, g_center.z, cyl_p.radius + 0.50)
		elif "Campfire" in mname or "SideFire" in mname or "_Fire" in mname:
			var cyl_f := CylinderShape3D.new()
			cyl_f.radius = maxf(minf(w_sz.x, w_sz.z) * 0.40, 0.75)
			cyl_f.height = 1.0
			cs.shape = cyl_f
			cs.transform = Transform3D(Basis.IDENTITY, Vector3(g_center.x, g_bottom_y + cyl_f.height * 0.5, g_center.z))
			camp_obstacles.append(Vector3(g_center.x, g_center.z, cyl_f.radius + 0.90))
			_register_world_obstacle(g_center.x, g_center.z, cyl_f.radius + 0.45)
		elif "Totem" in mname:
			var cyl_t := CylinderShape3D.new()
			cyl_t.radius = 0.42
			cyl_t.height = maxf(w_sz.y * 0.90, 3.0)
			cs.shape = cyl_t
			cs.transform = Transform3D(Basis.IDENTITY, Vector3(g_center.x, g_bottom_y + cyl_t.height * 0.5, g_center.z))
		elif "Stake" in mname:
			var box_s := BoxShape3D.new()
			box_s.size = Vector3(maxf(w_sz.x * 0.94, 0.42), maxf(w_sz.y * 0.95, 2.2), maxf(w_sz.z * 0.94, 0.42))
			cs.shape = box_s
			cs.transform = Transform3D(yaw_basis, g_center)
		else:
			cs.free()
			continue

		sb.add_child(cs)
		shape_count += 1
	print("COLLIDERS READY: primitive_shapes=", shape_count, " trimesh_hollow=", trimesh_count, " camp_obstacles=", camp_obstacles.size())


func _find_clear_ground_point(target_xz: Vector2, ref_y: float, extra_pad: float = 1.2) -> Vector3:
	# Iteratively pushes target_xz outside every registered hut/tent/pyre/campfire circle so
	# neither Udam spawns nor patrol waypoints ever land inside concave hut walls!
	var pt := target_xz
	for _iter in range(8):
		var moved: bool = false
		for obs in camp_obstacles:
			var ox: float = obs.x
			var oz: float = obs.y
			var min_r: float = obs.z + extra_pad
			var diff := Vector2(pt.x - ox, pt.y - oz)
			var d: float = diff.length()
			if d < min_r:
				var push_dir: Vector2 = diff / maxf(d, 0.001)
				if d < 0.05:
					push_dir = Vector2(1.0, 0.0)
				var cand := Vector2(ox, oz) + push_dir * (min_r + 0.35)
				# Keep clear of deep water if radial push crosses a shoreline (e.g., Central Island!)
				if float(get_water_info(Vector3(cand.x, ref_y, cand.y))["y"]) > -900.0:
					for k in range(1, 8):
						var alt_a: float = atan2(push_dir.y, push_dir.x) + float(k) * (PI * 0.25)
						var alt_c := Vector2(ox, oz) + Vector2(cos(alt_a), sin(alt_a)) * (min_r + 0.35)
						if float(get_water_info(Vector3(alt_c.x, ref_y, alt_c.y))["y"]) < -900.0:
							cand = alt_c
							break
				pt = cand
				moved = true
		if not moved:
			break
	var gy: float = _mob_ground_height_at(pt.x, pt.y, ref_y)
	return Vector3(pt.x, gy, pt.y)


func _build_flame_cluster_mesh(width: float, height: float) -> ArrayMesh:
	# 3-plane crossed volumetric star (0, 60, 120 deg) with slight inward tip taper for 360-deg organic fire!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = width * 0.5
	for k in range(3):
		var ang: float = float(k) * (PI / 3.0)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var bl := -dir * hw
		var br :=  dir * hw
		var tl := -dir * (hw * 0.86) + Vector3(0.0, height, 0.0)
		var tr :=  dir * (hw * 0.86) + Vector3(0.0, height, 0.0)
		# UV.y = 1.0 at bottom base, 0.0 at flickering flame tip
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(bl)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(br)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(tr)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(bl)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(tr)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(tl)
	return st.commit()


func _make_animated_fire_shader_mat(seed_phase: float = 0.0, speed: float = 2.4, intensity: float = 1.85) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never;

uniform float phase = 0.0;
uniform float speed = 2.4;
uniform float intensity = 1.85;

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
	v += vnoise(p) * 0.55;
	v += vnoise(p * 2.13 + vec2(1.7, 3.1)) * 0.30;
	v += vnoise(p * 4.35 + vec2(-2.4, 5.2)) * 0.15;
	return v;
}

void vertex() {
	// Gentle organic wind sway & heat flicker rising toward the flame tips (UV.y = 0 at top)
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float t = TIME * speed + phase;
	VERTEX.x += sin(t * 2.7 + h * 3.8) * 0.14 * h * h;
	VERTEX.z += cos(t * 2.2 + h * 3.1) * 0.12 * h * h;
	VERTEX.y += sin(t * 4.1) * 0.06 * h;
}

void fragment() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0);  // 0 at coal base -> 1 at top tip
	float cx = abs(UV.x - 0.5) * 2.0;       // 0 at center -> 1 at outer card edge
	float t = TIME * speed + phase;

	// Rising dual-octave turbulent fire distortion
	float n1 = fbm(vec2(UV.x * 3.4, UV.y * 2.8 + t * 0.95));
	float n2 = fbm(vec2(UV.x * 6.2 - t * 0.25, UV.y * 4.8 + t * 1.65));
	float turb = n1 * 0.65 + n2 * 0.35;

	// Sculpted teardrop flame envelope that narrows into licking tongues at the top!
	float width_env = mix(0.92, 0.14, pow(h, 0.78));
	float lateral = 1.0 - smoothstep(width_env * 0.25, width_env, cx + (turb - 0.48) * 0.42 * (0.3 + h));
	float vert_fade = smoothstep(0.0, 0.12, h) * (1.0 - smoothstep(0.42, 0.98, h + (0.48 - turb) * 0.58));
	float flame = clamp(lateral * vert_fade * (0.75 + turb * 0.85), 0.0, 1.0);

	if (flame < 0.03) {
		discard;
	}

	// Natural woodfire blackbody ramp: warm gold core -> restrained fire body -> deep crimson ember tips
	float core_mask = smoothstep(0.48, 0.94, flame * (1.0 - h * 0.58));
	vec3 col_tip  = vec3(0.74, 0.14, 0.03);
	vec3 col_mid  = vec3(0.92, 0.38, 0.08);
	vec3 col_core = vec3(1.00, 0.88, 0.54);
	vec3 col = mix(col_tip, col_mid, smoothstep(0.14, 0.60, flame));
	col = mix(col, col_core, core_mask);

	ALBEDO = col * (intensity * 0.88);
	ALPHA = smoothstep(0.05, 0.46, flame) * 0.88;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("phase", seed_phase)
	sm.set_shader_parameter("speed", speed)
	sm.set_shader_parameter("intensity", intensity)
	return sm


func _make_smoke_puff_texture() -> ImageTexture:
	var sz: int = 64
	var buf := PackedByteArray()
	buf.resize(sz * sz * 4)
	var half: float = (float(sz) - 1.0) * 0.5
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) - half) / half
			var ny: float = (float(y) - half) / half
			var d: float = sqrt(nx * nx + ny * ny)
			var a: float = pow(clampf(1.0 - d, 0.0, 1.0), 1.65)
			var shade: float = clampf(0.18 + (1.0 - d) * 0.14 - ny * 0.06, 0.08, 0.36)
			var idx: int = (y * sz + x) * 4
			buf[idx] = int(shade * 255.0)
			buf[idx + 1] = int(shade * 0.96 * 255.0)
			buf[idx + 2] = int(shade * 0.94 * 255.0)
			buf[idx + 3] = int(a * 255.0)
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, buf)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_spark_texture() -> ImageTexture:
	var sz: int = 16
	var buf := PackedByteArray()
	buf.resize(sz * sz * 4)
	var half: float = (float(sz) - 1.0) * 0.5
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) - half) / half
			var ny: float = (float(y) - half) / half
			var d: float = sqrt(nx * nx + ny * ny)
			var glow: float = pow(clampf(1.0 - d, 0.0, 1.0), 1.8)
			var idx: int = (y * sz + x) * 4
			buf[idx] = 255
			buf[idx + 1] = int(lerpf(120.0, 245.0, glow))
			buf[idx + 2] = int(lerpf(20.0, 140.0, glow))
			buf[idx + 3] = int(glow * 255.0)
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, buf)
	return ImageTexture.create_from_image(img)


func _spawn_camp_fire_and_smoke(map_root: Node3D) -> void:
	var fx_root := get_node_or_null("Tribal_Fire_And_Smoke") as Node3D
	if fx_root == null:
		fx_root = Node3D.new()
		fx_root.name = "Tribal_Fire_And_Smoke"
		add_child(fx_root)

	# 1. Soft rising smoke material & mesh
	var puff_tex: ImageTexture = _make_smoke_puff_texture()
	var mat_smoke := StandardMaterial3D.new()
	mat_smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_smoke.albedo_texture = puff_tex
	mat_smoke.vertex_color_use_as_albedo = true
	mat_smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_smoke.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat_smoke.billboard_keep_scale = true
	mat_smoke.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat_smoke.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	var quad_smoke := QuadMesh.new()
	quad_smoke.size = Vector2(1.0, 1.0)
	quad_smoke.material = mat_smoke

	var grad_smoke := Gradient.new()
	grad_smoke.colors = PackedColorArray([
		Color(0.14, 0.12, 0.11, 0.0),
		Color(0.15, 0.13, 0.12, 0.68),
		Color(0.19, 0.18, 0.18, 0.48),
		Color(0.24, 0.23, 0.23, 0.0),
	])
	grad_smoke.offsets = PackedFloat32Array([0.0, 0.12, 0.62, 1.0])

	# 2. Glowing ember spark particle material & mesh
	var spark_mat := StandardMaterial3D.new()
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark_mat.albedo_texture = _make_spark_texture()
	spark_mat.vertex_color_use_as_albedo = true
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	spark_mat.billboard_keep_scale = true
	spark_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED

	var quad_spark := QuadMesh.new()
	quad_spark.size = Vector2(0.14, 0.14)
	quad_spark.material = spark_mat

	var grad_spark := Gradient.new()
	grad_spark.colors = PackedColorArray([
		Color(1.0, 0.94, 0.55, 0.0),
		Color(1.0, 0.72, 0.18, 1.0),
		Color(1.0, 0.34, 0.05, 0.85),
		Color(0.7, 0.10, 0.02, 0.0),
	])
	grad_spark.offsets = PackedFloat32Array([0.0, 0.15, 0.65, 1.0])

	# Shared crossed volumetric flame meshes
	var flame_mesh_camp := _build_flame_cluster_mesh(1.32, 1.72)
	var flame_mesh_pyre := _build_flame_cluster_mesh(2.55, 3.65)
	var flame_mesh_side := _build_flame_cluster_mesh(1.15, 1.55)

	var fire_count: int = campfire_entries.size()
	var added_fires: int = 0
	var stack: Array[Node] = [map_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var mname: String = String(mi.name)
		var pname: String = String(mi.get_parent().name) if mi.get_parent() != null else ""
		var is_pyre: bool = ("Pyre" in mname) or ("Pyre" in pname)
		var is_side: bool = ("SideFire" in mname)
		var is_fire: bool = ("Campfire" in mname) or ("Campfire" in pname) or ("_Fire" in mname) or is_side
		if not (is_pyre or is_fire):
			continue

		var aabb: AABB = mi.mesh.get_aabb()
		var gxform: Transform3D = mi.global_transform
		var base_center: Vector3 = gxform * Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)
		var top_pos: Vector3 = gxform * Vector3(aabb.get_center().x, aabb.end.y, aabb.get_center().z)
		var flame_origin: Vector3 = (gxform * Vector3(aabb.get_center().x, aabb.position.y + aabb.size.y * 0.62, aabb.get_center().z)) if is_pyre else (base_center + Vector3(0.0, 0.16, 0.0))

		# A. Multi-layered Animated Shader Flame Cluster!
		var cf_flames: Array[Node3D] = []
		var fmi := MeshInstance3D.new()
		fmi.name = "AnimatedFlame_%d" % fire_count
		fmi.position = flame_origin
		fmi.mesh = flame_mesh_pyre if is_pyre else flame_mesh_camp
		fmi.material_override = _make_animated_fire_shader_mat(float(fire_count) * 1.73, 2.55 if is_pyre else 2.25, 1.95 if is_pyre else 1.75)
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fx_root.add_child(fmi)
		cf_flames.append(fmi)

		# Extra secondary licking flames around giant Bonfire Pyres
		if is_pyre:
			for s_i in range(2):
				var side_ang: float = float(s_i) * PI + 0.6
				var smi := MeshInstance3D.new()
				smi.position = flame_origin + Vector3(cos(side_ang) * 0.85, -1.15, sin(side_ang) * 0.85)
				smi.mesh = flame_mesh_side
				smi.material_override = _make_animated_fire_shader_mat(float(fire_count) * 2.1 + float(s_i) * 1.9, 2.8, 1.65)
				smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				fx_root.add_child(smi)
				cf_flames.append(smi)

		# B. Rising Glowing Ember Sparks!
		var is_web_fx: bool = OS.has_feature("web")
		var sp := CPUParticles3D.new()
		sp.name = "Embers_%d" % fire_count
		sp.position = flame_origin + Vector3(0.0, 0.35, 0.0)
		sp.mesh = quad_spark
		sp.amount = (6 if is_pyre else 4) if is_web_fx else (28 if is_pyre else 16)
		sp.lifetime = 2.6 if is_pyre else 2.0
		sp.preprocess = 0.0 if is_web_fx else 2.0
		sp.extra_cull_margin = 24.0 if is_web_fx else 60.0
		sp.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		sp.emission_sphere_radius = 0.85 if is_pyre else 0.42
		sp.direction = Vector3(0.05, 1.0, -0.04).normalized()
		sp.spread = 28.0
		sp.gravity = Vector3(0.18, 0.45, -0.15)
		sp.initial_velocity_min = 1.6 if is_pyre else 1.1
		sp.initial_velocity_max = 3.4 if is_pyre else 2.2
		sp.scale_amount_min = 0.65
		sp.scale_amount_max = 1.45 if is_pyre else 1.15
		sp.color_ramp = grad_spark
		fx_root.add_child(sp)

		# C. Add warm local flickering OmniLight on side campfires without a dedicated light
		if is_side:
			var ol := OmniLight3D.new()
			ol.position = flame_origin + Vector3(0.0, 1.1, 0.0)
			ol.light_color = Color(1.0, 0.48, 0.14)
			ol.light_energy = 3.2
			ol.omni_range = 16.0
			fx_root.add_child(ol)
			flicker_lights.append({"light": ol, "base_energy": ol.light_energy, "base_range": ol.omni_range, "phase": float(fire_count) * 1.3})

		# D. Rising Smoke Plume (disabled on Web for instant boot & smooth WebGL2 fill-rate!)
		var smoke_node: CPUParticles3D = null
		if (not is_side) and (not is_web_fx):
			var p := CPUParticles3D.new()
			p.name = "Smoke_%d" % fire_count
			p.position = (top_pos + Vector3(0.0, 1.1, 0.0)) if is_pyre else (flame_origin + Vector3(0.0, 1.25, 0.0))
			p.mesh = quad_smoke
			p.amount = 24 if is_pyre else 12
			p.lifetime = 13.5 if is_pyre else 8.5
			p.preprocess = 10.0
			p.extra_cull_margin = 120.0
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 1.1 if is_pyre else 0.45
			p.direction = Vector3(0.08, 1.0, -0.05).normalized()
			p.spread = 9.0
			p.gravity = Vector3(0.35, 0.25, -0.22)
			p.initial_velocity_min = 4.2 if is_pyre else 2.6
			p.initial_velocity_max = 5.8 if is_pyre else 3.8
			p.scale_amount_min = 2.8 if is_pyre else 1.4
			p.scale_amount_max = 8.0 if is_pyre else 4.0
			p.color_ramp = grad_smoke
			fx_root.add_child(p)
			smoke_node = p

		var matched_lights: Array = []
		for fl in flicker_lights:
			var fl_light: OmniLight3D = fl["light"]
			if is_instance_valid(fl_light) and fl_light.global_position.distance_to(base_center) <= 7.5:
				matched_lights.append(fl)
		campfire_entries.append({
			"id": "campfire_%d" % fire_count,
			"name": mname,
			"parent_name": pname,
			"pos": base_center,
			"flames": cf_flames,
			"embers": sp,
			"smoke": smoke_node,
			"lights": matched_lights,
			"is_pyre": is_pyre,
			"is_lit": true,
			"is_friendly": ("Village_Central_Heart" in mname) or ("Village_Central_Heart" in pname),
			"outpost": null,
		})
		fire_count += 1
		added_fires += 1
	print("LIVING CAMPFIRE VFX SPAWNED: added=", added_fires, " total_fires=", campfire_entries.size(), " flicker_lights=", flicker_lights.size())


func _create_fallback_ground() -> void:
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	cs.shape = box
	cs.position = Vector3(0, -0.5, 0)
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.42, 0.28, 0.16)
	m.roughness = 0.96
	mi.material_override = m
	sb.add_child(mi)
	add_child(sb)


func _ground_height_at(x: float, z: float, fallback_y: float = 28.0) -> float:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 900.0, z), Vector3(x, -100.0, z))
	if not ground_ray_exclude.is_empty():
		q.exclude = ground_ray_exclude
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		return (hit["position"] as Vector3).y
	return fallback_y


func _eval_sw_ramp_blend(wx: float, wz: float) -> Vector2:
	# Returns Vector2(blend_weight_0_to_1, target_y) for the sculpted walkable approach to SW Foothill Stronghold!
	if wx < -338.0 or wx > -182.0 or wz < 172.0 or wz > 318.0:
		return Vector2.ZERO
	const SW_C := Vector2(-305.02, 285.07)
	var p2 := Vector2(wx, wz)
	if p2.distance_squared_to(SW_C) <= (13.5 * 13.5):
		return Vector2.ZERO

	# 3 wide overlapping mountain trails merged smoothly by weighted average (zero seams/creases!)
	# Max slope ~28-33 deg across the entire N -> NE -> E valley approach!
	var trails := [
		[Vector2(-296.0, 273.0), Vector2(-258.0, 200.0), 61.7, 15.2, 12.0, 20.0],
		[Vector2(-294.5, 274.5), Vector2(-240.0, 218.0), 61.7, 11.5, 11.0, 18.0],
		[Vector2(-290.5, 283.0), Vector2(-216.0, 270.0), 61.7, 19.0, 12.0, 20.0],
	]
	var max_w: float = 0.0
	var sum_w: float = 0.0
	var sum_wy: float = 0.0
	for tr in trails:
		var a: Vector2 = tr[0]
		var b: Vector2 = tr[1]
		var ya: float = float(tr[2])
		var yb: float = float(tr[3])
		var core_w: float = float(tr[4])
		var feath_w: float = float(tr[5])
		var ab: Vector2 = b - a
		var ab_len2: float = ab.length_squared()
		if ab_len2 < 0.001:
			continue
		var t_raw: float = (p2 - a).dot(ab) / ab_len2
		if t_raw < -0.18 or t_raw > 1.15:
			continue
		var t: float = clampf(t_raw, 0.0, 1.0)
		var closest: Vector2 = a + ab * t
		var dist: float = p2.distance_to(closest)
		if dist >= core_w + feath_w:
			continue
		var w_lat: float = 1.0
		if dist > core_w:
			var u: float = clampf((dist - core_w) / feath_w, 0.0, 1.0)
			w_lat = 0.5 * (1.0 + cos(u * PI))
		var w_end: float = 1.0
		if t_raw < 0.0:
			w_end = clampf(1.0 + t_raw / 0.18, 0.0, 1.0)
		elif t_raw > 1.0:
			w_end = clampf(1.0 - (t_raw - 1.0) / 0.15, 0.0, 1.0)
		elif t > 0.88:
			w_end = clampf(1.0 - (t - 0.88) / 0.12 * 0.45, 0.55, 1.0)
		var w: float = w_lat * w_end
		if w > 0.001:
			max_w = maxf(max_w, w)
			sum_w += w
			sum_wy += w * lerpf(ya, yb, t)
	if sum_w <= 0.001:
		return Vector2.ZERO
	return Vector2(max_w, sum_wy / sum_w)


func _is_in_sw_stronghold_ramp(pos: Vector3) -> bool:
	var res: Vector2 = _eval_sw_ramp_blend(pos.x, pos.z)
	return res.x >= 0.42


func _sculpt_sw_stronghold_approach(terrain_mi: MeshInstance3D) -> void:
	if terrain_mi == null or terrain_mi.mesh == null:
		return
	var orig_mesh: Mesh = terrain_mi.mesh
	var scount: int = orig_mesh.get_surface_count()
	if scount <= 0:
		return
	var gxform: Transform3D = terrain_mi.global_transform
	var inv_gxform: Transform3D = gxform.affine_inverse()
	var new_mesh := ArrayMesh.new()
	var total_mod: int = 0

	for si in range(scount):
		var arrays: Array = orig_mesh.surface_get_arrays(si)
		if arrays.is_empty():
			continue
		var verts: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		var norms: PackedVector3Array = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate() if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var mod_flags := PackedByteArray()
		mod_flags.resize(verts.size())
		mod_flags.fill(0)

		for i in range(verts.size()):
			var wp: Vector3 = gxform * verts[i]
			var blend: Vector2 = _eval_sw_ramp_blend(wp.x, wp.z)
			if blend.x > 0.001:
				wp.y = lerpf(wp.y, blend.y, blend.x)
				verts[i] = inv_gxform * wp
				mod_flags[i] = 1
				total_mod += 1

		# Recompute smooth vertex normals only for vertices touched by the sculpted ramp!
		if norms.size() == verts.size() and indices.size() >= 3:
			var acc_n: Dictionary = {}
			var ti: int = 0
			while ti + 2 < indices.size():
				var ia: int = indices[ti]
				var ib: int = indices[ti + 1]
				var ic: int = indices[ti + 2]
				ti += 3
				if mod_flags[ia] == 1 or mod_flags[ib] == 1 or mod_flags[ic] == 1:
					var fn: Vector3 = (verts[ic] - verts[ia]).cross(verts[ib] - verts[ia])
					if fn.length_squared() > 0.0000001:
						fn = fn.normalized()
						if fn.y < 0.0:
							fn = -fn
						if mod_flags[ia] == 1:
							acc_n[ia] = (acc_n.get(ia, Vector3.ZERO) as Vector3) + fn
						if mod_flags[ib] == 1:
							acc_n[ib] = (acc_n.get(ib, Vector3.ZERO) as Vector3) + fn
						if mod_flags[ic] == 1:
							acc_n[ic] = (acc_n.get(ic, Vector3.ZERO) as Vector3) + fn
			for k in acc_n.keys():
				var nv: Vector3 = acc_n[k]
				if nv.length_squared() > 0.0001:
					norms[int(k)] = nv.normalized()

		arrays[Mesh.ARRAY_VERTEX] = verts
		if norms.size() == verts.size():
			arrays[Mesh.ARRAY_NORMAL] = norms
		var prim: Mesh.PrimitiveType = (orig_mesh as ArrayMesh).surface_get_primitive_type(si) if (orig_mesh is ArrayMesh) else Mesh.PRIMITIVE_TRIANGLES
		new_mesh.add_surface_from_arrays(prim, arrays)
		var smat: Material = orig_mesh.surface_get_material(si)
		if smat != null:
			new_mesh.surface_set_material(si, smat)
		var ov_mat: Material = terrain_mi.get_surface_override_material(si)
		if ov_mat != null:
			new_mesh.surface_set_material(si, ov_mat)

	terrain_mi.mesh = new_mesh
	for si in range(scount):
		var ov_m: Material = terrain_mi.get_surface_override_material(si)
		if ov_m != null:
			terrain_mi.set_surface_override_material(si, ov_m)
	print("SCULPTED SW FOOTHILL STRONGHOLD APPROACH: modified_verts=", total_mod)


func _bake_terrain_height_grid(terrain_mi: MeshInstance3D) -> void:
	if terrain_mi == null or terrain_mi.mesh == null:
		return
	var arrays: Array = terrain_mi.mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return
	const G := TERRAIN_HGRID_N
	const TOTAL := G * G
	const WORLD_HALF := 512.0
	const WORLD_SIZE := 1024.0
	var h_sum := PackedFloat32Array()
	var h_cnt := PackedInt32Array()
	h_sum.resize(TOTAL)
	h_cnt.resize(TOTAL)
	h_sum.fill(0.0)
	h_cnt.fill(0)

	var gxform: Transform3D = terrain_mi.global_transform
	var sc: float = float(G - 1) / WORLD_SIZE
	for i in range(verts.size()):
		var wp: Vector3 = gxform * verts[i]
		var gx: int = clampi(int((wp.x + WORLD_HALF) * sc + 0.5), 0, G - 1)
		var gz: int = clampi(int((wp.z + WORLD_HALF) * sc + 0.5), 0, G - 1)
		var idx: int = gz * G + gx
		h_sum[idx] += wp.y
		h_cnt[idx] += 1

	terrain_height_grid.resize(TOTAL)
	for i in range(TOTAL):
		terrain_height_grid[i] = (h_sum[i] / float(h_cnt[i])) if h_cnt[i] > 0 else -9999.0

	# 3-pass hole fill so every cell has a valid smooth height
	for _p in range(3):
		var next_h := terrain_height_grid.duplicate()
		for gz in range(G):
			var row: int = gz * G
			for gx in range(G):
				var idx: int = row + gx
				if terrain_height_grid[idx] > -9000.0:
					continue
				var s: float = 0.0
				var c: int = 0
				if gx > 0 and terrain_height_grid[idx - 1] > -9000.0:
					s += terrain_height_grid[idx - 1]; c += 1
				if gx < G - 1 and terrain_height_grid[idx + 1] > -9000.0:
					s += terrain_height_grid[idx + 1]; c += 1
				if gz > 0 and terrain_height_grid[idx - G] > -9000.0:
					s += terrain_height_grid[idx - G]; c += 1
				if gz < G - 1 and terrain_height_grid[idx + G] > -9000.0:
					s += terrain_height_grid[idx + G]; c += 1
				if c > 0:
					next_h[idx] = s / float(c)
		terrain_height_grid = next_h

	terrain_height_baked = true
	print("BAKED TERRAIN HEIGHTMAP: %dx%d (%d verts, zero-raycast O(1) lookup ready!)" % [G, G, verts.size()])


func sample_terrain_height_fast(x: float, z: float, fallback_y: float = 25.0) -> float:
	if not terrain_height_baked or terrain_height_grid.is_empty():
		return fallback_y
	const G := TERRAIN_HGRID_N
	var fx: float = clampf((x + 512.0) * (float(G - 1) / 1024.0), 0.0, float(G - 1) - 0.001)
	var fz: float = clampf((z + 512.0) * (float(G - 1) / 1024.0), 0.0, float(G - 1) - 0.001)
	var x0: int = int(fx)
	var z0: int = int(fz)
	var tx: float = fx - float(x0)
	var tz: float = fz - float(z0)
	var r0: int = z0 * G + x0
	var r1: int = (z0 + 1) * G + x0
	var h00: float = terrain_height_grid[r0]
	var h10: float = terrain_height_grid[r0 + 1]
	var h01: float = terrain_height_grid[r1]
	var h11: float = terrain_height_grid[r1 + 1]
	if h00 < -9000.0 or h10 < -9000.0 or h01 < -9000.0 or h11 < -9000.0:
		return fallback_y
	var a: float = lerpf(h00, h10, tx)
	var b: float = lerpf(h01, h11, tx)
	return lerpf(a, b, tz)


func _optimize_static_props_lod(root_node: Node) -> void:
	# Far Cry Primal-style static prop distance & shadow culling:
	# Slashes shadow casters & distant draw calls on OpenGL Compatibility without popping landmarks!
	var culled_shadows: int = 0
	var set_ranges: int = 0
	var stack: Array[Node] = [root_node]
	var is_web_lod: bool = OS.has_feature("web")
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var mname: String = String(mi.name)
		if "Terrain" in mname or "Backdrop" in mname or "Water" in mname or "Cave" in mname or "Glacier_Arch" in mname:
			continue
		var sz: float = mi.mesh.get_aabb().size.length() * mi.scale.length() * 0.577
		var is_major_structure: bool = ("Hut" in mname or "Tent" in mname or "Pyre" in mname or "Cliff" in mname)
		var is_tree_prop: bool = ("Tree" in mname or "Pine" in mname or "Redwood" in mname)
		var is_clutter: bool = ("Rock" in mname or "Boulder" in mname or "Stone" in mname or "Bush" in mname or "Stake" in mname or "Mat" in mname or "Log" in mname or "Bone" in mname or "Totem" in mname or "Flint" in mname or "Branch" in mname or "Shrub" in mname or "Reed" in mname or "Grass" in mname)

		if is_web_lod:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			culled_shadows += 1
			if sz < 2.2:
				mi.visibility_range_end = 30.0
				mi.visibility_range_end_margin = 5.0
			elif sz < 6.0:
				mi.visibility_range_end = 50.0 if not is_major_structure else 68.0
				mi.visibility_range_end_margin = 8.0
			else:
				mi.visibility_range_end = 85.0 if not is_major_structure else 105.0
				mi.visibility_range_end_margin = 12.0
			set_ranges += 1
		elif sz < 2.2:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 82.0
			mi.visibility_range_end_margin = 10.0
			culled_shadows += 1
			set_ranges += 1
		elif sz < 6.0:
			if is_clutter or not (is_major_structure or is_tree_prop):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				culled_shadows += 1
			mi.visibility_range_end = 148.0 if not is_major_structure else 190.0
			mi.visibility_range_end_margin = 16.0
			set_ranges += 1
		else:
			if is_clutter and not is_major_structure:
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				culled_shadows += 1
			mi.visibility_range_end = 265.0 if not is_major_structure else 320.0
			mi.visibility_range_end_margin = 22.0
			set_ranges += 1
	print("STATIC PROP LOD OPTIMIZED [%s]: shadows_off=%d vis_ranges=%d shared_mats=%d" % [root_node.name, culled_shadows, set_ranges, shared_ps1_mats.size()])


func _tag_terrain_ground_layer(terrain_mi: MeshInstance3D) -> void:
	for ch in terrain_mi.get_children():
		if ch is StaticBody3D:
			(ch as StaticBody3D).collision_layer |= TERRAIN_GROUND_LAYER_BIT


func _register_world_obstacle(cx: float, cz: float, radius: float) -> void:
	var r: float = maxf(radius, 0.35)
	var min_gx: int = int(floor((cx - r) / 16.0))
	var max_gx: int = int(floor((cx + r) / 16.0))
	var min_gz: int = int(floor((cz - r) / 16.0))
	var max_gz: int = int(floor((cz + r) / 16.0))
	var obs := Vector3(cx, cz, r)
	for gz in range(min_gz, max_gz + 1):
		for gx in range(min_gx, max_gx + 1):
			var key := Vector2i(gx, gz)
			if not world_obstacle_grid.has(key):
				world_obstacle_grid[key] = []
			(world_obstacle_grid[key] as Array).append(obs)


func is_clear_of_world_obstacles(x: float, z: float, pad: float = 1.6) -> bool:
	var gx: int = int(floor(x / 16.0))
	var gz: int = int(floor(z / 16.0))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var cell: Variant = world_obstacle_grid.get(Vector2i(gx + dx, gz + dz), null)
			if cell == null:
				continue
			for obs in (cell as Array):
				var o := obs as Vector3
				var mr: float = o.z + pad
				var ox: float = x - o.x
				var oz: float = z - o.y
				if ox * ox + oz * oz < mr * mr:
					return false
	return true


func resolve_world_obstacle_xz(pos_xz: Vector2, body_r: float) -> Dictionary:
	var pt := pos_xz
	var any_hit: bool = false
	var last_norm := Vector2.ZERO
	for _pass in range(2):
		var gx: int = int(floor(pt.x / 16.0))
		var gz: int = int(floor(pt.y / 16.0))
		var moved: bool = false
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var cell: Variant = world_obstacle_grid.get(Vector2i(gx + dx, gz + dz), null)
				if cell == null:
					continue
				for obs in (cell as Array):
					var o := obs as Vector3
					var min_d: float = o.z + body_r
					var vx: float = pt.x - o.x
					var vz: float = pt.y - o.y
					var d2: float = vx * vx + vz * vz
					if d2 < min_d * min_d:
						var d: float = sqrt(d2)
						var n2: Vector2 = Vector2(vx / d, vz / d) if d > 0.001 else Vector2(1.0, 0.0)
						pt = Vector2(o.x, o.y) + n2 * (min_d + 0.06)
						last_norm = n2
						any_hit = true
						moved = true
		if not moved:
			break
	return {"pos": pt, "hit": any_hit, "normal": last_norm}


func sample_mob_ground(x: float, z: float, ref_y: float, exact_ray: bool = true) -> Dictionary:
	# Dedicated Layer-8 raycast hits ONLY the exact triangulated Terrain mesh
	# (ignores boulders, trees, huts, mobs & player -> zero boulder-top popping & millimeter slope accuracy!)
	if exact_ray:
		var space := get_world_3d().direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, ref_y + 24.0, z), Vector3(x, ref_y - 30.0, z), TERRAIN_GROUND_LAYER_BIT)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				var q2 := PhysicsRayQueryParameters3D.create(Vector3(x, 900.0, z), Vector3(x, -100.0, z), TERRAIN_GROUND_LAYER_BIT)
				hit = space.intersect_ray(q2)
			if not hit.is_empty():
				var hn: Vector3 = (hit["normal"] as Vector3).normalized()
				if hn.y < 0.0:
					hn = -hn
				return {"y": (hit["position"] as Vector3).y, "normal": hn, "valid": true}
	var hy: float = sample_terrain_height_fast(x, z, ref_y)
	var hx: float = sample_terrain_height_fast(x + 1.5, z, hy)
	var hz: float = sample_terrain_height_fast(x, z + 1.5, hy)
	var fn := Vector3(hy - hx, 1.5, hy - hz).normalized()
	return {"y": hy, "normal": fn, "valid": hy > -9000.0}


func _mob_ground_height_at(x: float, z: float, ref_y: float) -> float:
	# Use exact Layer-8 terrain raycast when outside handcrafted Zone 1 Glacier Canyon!
	if not (z < -235.0 and x > -155.0 and x < 55.0):
		var sg: Dictionary = sample_mob_ground(x, z, ref_y, true)
		if bool(sg["valid"]):
			return float(sg["y"])
	var space := get_world_3d().direct_space_state
	# Cast locally around the animal's feet so it never snaps onto tree canopies, hut roofs, or itself!
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, ref_y + 2.4, z), Vector3(x, ref_y - 10.0, z))
	if not ground_ray_exclude.is_empty():
		q.exclude = ground_ray_exclude
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var hy: float = (hit["position"] as Vector3).y
		if hy - ref_y <= 2.2:
			return hy
	# Fallback to full-column excluded ray if local ray missed (e.g. ref_y was underneath sloped canyon terrain!)
	var q_fb := PhysicsRayQueryParameters3D.create(Vector3(x, 900.0, z), Vector3(x, -100.0, z))
	if not ground_ray_exclude.is_empty():
		q_fb.exclude = ground_ray_exclude
	var h_fb := space.intersect_ray(q_fb)
	if not h_fb.is_empty():
		var fhy: float = (h_fb["position"] as Vector3).y
		var col_obj: Object = h_fb.get("collider", null)
		var is_terrain: bool = false
		if col_obj is Node:
			var cname: String = String((col_obj as Node).name)
			var pname: String = String((col_obj as Node).get_parent().name) if (col_obj as Node).get_parent() != null else ""
			is_terrain = ("Terrain" in cname) or ("Terrain" in pname) or ("Ground" in cname) or ("Floor" in cname)
		if is_terrain or absf(fhy - ref_y) <= 14.0:
			return fhy
	return ref_y


func _spawn_single_mob(path: String, pos2: Vector2, yaw_deg: float, display_name: String,
		max_hp: float, meat_yield: int, species: String, role: String, seed_rng: RandomNumberGenerator,
		is_elder: bool = false) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var ps := load(path) as PackedScene
	if ps == null:
		return null
	var inst := ps.instantiate() as Node3D
	var body_pad: float = 2.6 if (species == "mammoth" and is_elder) else (2.0 if species == "mammoth" else (1.7 if species == "rhino" else (1.2 if species in ["lion", "sabertooth", "bear"] else 0.85)))
	var obs_res: Dictionary = resolve_world_obstacle_xz(pos2, body_pad)
	var clear_xz: Vector2 = obs_res["pos"]
	var sg: Dictionary = sample_mob_ground(clear_xz.x, clear_xz.y, 27.5, true)
	# If obstacle push or hardcoded showcase coordinate landed on a steep cliff, step gently downhill onto walkable ground!
	for _sl in range(8):
		if not bool(sg["valid"]) or (sg["normal"] as Vector3).y >= 0.84:
			break
		var gn_s: Vector3 = sg["normal"]
		var dn2 := Vector2(gn_s.x, gn_s.z)
		if dn2.length_squared() < 0.001:
			break
		var cand2: Vector2 = clear_xz + dn2.normalized() * 2.2
		if float(get_water_info(Vector3(cand2.x, 0.0, cand2.y))["y"]) > -900.0:
			break
		clear_xz = (resolve_world_obstacle_xz(cand2, body_pad)["pos"] as Vector2)
		sg = sample_mob_ground(clear_xz.x, clear_xz.y, float(sg["y"]), true)
	var gy: float = float(sg["y"]) if bool(sg["valid"]) else _ground_height_at(clear_xz.x, clear_xz.y, 27.5)
	var gn: Vector3 = sg["normal"] if bool(sg["valid"]) else Vector3.UP
	inst.position = Vector3(clear_xz.x, gy, clear_xz.y)
	# Align initial quadruped orientation cleanly to terrain slope normal (zero half-buried spawns!)
	var yaw_rad: float = deg_to_rad(yaw_deg)
	var up_clamped: Vector3 = gn.normalized()
	if up_clamped.y < 0.85:
		up_clamped = Vector3(up_clamped.x, 0.85, up_clamped.z).normalized()
	var fwd_h := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
	var right_s := up_clamped.cross(fwd_h)
	if right_s.length_squared() > 0.0001:
		right_s = right_s.normalized()
		var fwd_s := right_s.cross(up_clamped).normalized()
		inst.basis = Basis(right_s, up_clamped, fwd_s)
	else:
		inst.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	inst.add_to_group("demo_mobs")
	inst.set_meta("base_y", gy)
	inst.set_meta("display_name", display_name)
	inst.set_meta("max_hp", max_hp)
	inst.set_meta("hp", max_hp)
	inst.set_meta("meat_yield", meat_yield)
	inst.set_meta("species", species)
	inst.set_meta("role", role)
	inst.set_meta("is_elder", is_elder)
	inst.set_meta("is_dead", false)
	inst.set_meta("skinned", false)
	add_child(inst)
	_apply_ps1_materials_recursive(inst)
	_attach_mob_collider(inst)

	var ap := _find_anim_player(inst)
	var default_anim: String = "Idle"
	if ap != null:
		var mob_loops: Array[String] = ["Idle", "Walk", "Run", "Graze"]
		AnimSmoother.smooth_looping_animations(ap, mob_loops, 2)
		AnimSmoother.prepare_death_animation(ap, 0.38 if species == "goat" else 0.28)
		for on in ["Attack", "Charge", "Death", "Pounce_Neck", "Mount_Bite"]:
			if ap.has_animation(on):
				ap.get_animation(on).loop_mode = Animation.LOOP_NONE
		# Mammoth, Rhino & Goat graze peacefully by default!
		if role != "predator" and ap.has_animation("Graze"):
			default_anim = "Graze"
		if ap.has_animation(default_anim):
			ap.play(default_anim)
		mob_anim_players.append(ap)

	var init_state: String = "graze" if role != "predator" else "idle"
	# Immediately distance-sleep distant mobs (>138m from spawn) so frame 0 starts at 60+ FPS!
	var far_from_spawn: bool = Vector2(pos2.x - SPAWN_X, pos2.y - SPAWN_Z).length_squared() > (138.0 * 138.0)
	if far_from_spawn:
		inst.visible = false
		if ap != null:
			ap.active = false
	wildlife_entries.append({
		"node": inst,
		"ap": ap,
		"species": species,
		"role": role,
		"is_elder": is_elder,
		"display_name": display_name,
		"state": init_state,
		"cur_anim": default_anim,
		"timer": seed_rng.randf_range(1.6, 4.5),
		"atk_cd": seed_rng.randf_range(0.8, 2.2),
		"pounce_timer": 0.0,
		"pounce_did_hit": false,
		"pounce_dir": Vector3.FORWARD,
		"home": Vector3(clear_xz.x, gy, clear_xz.y),
		"wander_dir": Vector3(cos(deg_to_rad(yaw_deg)), 0.0, sin(deg_to_rad(yaw_deg))),
		"target": null,
		"hostile_to_player": false,
		"step_acc": 0.0,
		"sense_cd": seed_rng.randf_range(0.0, 0.18),
		"player_alert": 0.0,
		"noise_pos": Vector3.ZERO,
		"noise_timer": 0.0,
	})
	return inst


func _is_spot_clear_of_camps(rx: float, rz: float, min_dist: float = 34.0) -> bool:
	if Vector2(rx - SPAWN_X, rz - SPAWN_Z).length() < min_dist:
		return false
	for cf in campfire_entries:
		var cp: Vector3 = cf["pos"]
		if Vector2(rx - cp.x, rz - cp.z).length() < min_dist:
			return false
	return true


func _is_walkable_dry_spot(rx: float, rz: float, min_y: float = 10.6, max_y: float = 68.0, max_slope: float = 1.25) -> float:
	var wi: Dictionary = get_water_info(Vector3(rx, 0.0, rz))
	if float(wi["y"]) > -900.0:
		return -9999.0
	# Never spawn wildlife inside boulders, rocks, trees, huts, or cliff formations!
	if not is_clear_of_world_obstacles(rx, rz, 2.2):
		return -9999.0
	var sg: Dictionary = sample_mob_ground(rx, rz, 28.0, true)
	if not bool(sg["valid"]):
		return -9999.0
	var gy: float = float(sg["y"])
	var gn: Vector3 = sg["normal"]
	if gy < min_y or gy > max_y:
		return -9999.0
	# Reject steep cliffs (> ~33 deg) even if two axis samples happened to straddle a ridge!
	if gn.y < 0.84:
		return -9999.0
	var cap_slope: float = minf(max_slope, 1.18)
	var gy_dx: float = float(sample_mob_ground(rx + 1.8, rz, gy, true)["y"])
	var gy_dz: float = float(sample_mob_ground(rx, rz + 1.8, gy, true)["y"])
	var gy_nx: float = float(sample_mob_ground(rx - 1.8, rz, gy, true)["y"])
	var gy_nz: float = float(sample_mob_ground(rx, rz - 1.8, gy, true)["y"])
	if absf(gy_dx - gy) > cap_slope or absf(gy_dz - gy) > cap_slope or absf(gy_nx - gy) > cap_slope or absf(gy_nz - gy) > cap_slope:
		return -9999.0
	return gy


func _spawn_grassy_herd(glb_path: String, display_name: String, max_hp: float, meat_yield: int,
		species: String, herd_count: int, members_min: int, members_max: int,
		existing_centers: Array[Vector2], rng: RandomNumberGenerator,
		min_spawn_dist: float = 40.0, max_spawn_dist: float = 360.0,
		elder_glb_path: String = "", elder_name: String = "", elder_hp: float = 0.0, elder_meat: int = 0) -> int:
	var spawned_total: int = 0
	for _h in range(herd_count):
		var found_center: bool = false
		var center2 := Vector2.ZERO
		var center_y: float = 20.0
		# Prefer rich dense-grass meadows (_grass_density_at >= 5, fallback >= 2)!
		for min_grass in [5, 2, 1]:
			var tries: int = 0
			while tries < 240 and not found_center:
				tries += 1
				var rx: float
				var rz: float
				if max_spawn_dist < 200.0:
					var ang_s: float = rng.randf_range(0.0, TAU)
					var dist_s: float = rng.randf_range(min_spawn_dist, max_spawn_dist)
					rx = clampf(SPAWN_X + cos(ang_s) * dist_s, -340.0, 340.0)
					rz = clampf(SPAWN_Z + sin(ang_s) * dist_s, -310.0, 325.0)
				else:
					rx = rng.randf_range(-355.0, 355.0)
					rz = rng.randf_range(-325.0, 335.0)
				if not _is_spot_clear_of_camps(rx, rz, 36.0):
					continue
				var too_close: bool = false
				for ec in existing_centers:
					if ec.distance_to(Vector2(rx, rz)) < 56.0:
						too_close = true
						break
				if too_close:
					continue
				if _grass_density_at(rx, rz) < min_grass:
					continue
				var gy: float = _is_walkable_dry_spot(rx, rz, 10.8, 54.0, 1.45)
				if gy < -900.0:
					continue
				center2 = Vector2(rx, rz)
				center_y = gy
				found_center = true
			if found_center:
				break
		if not found_center:
			continue
		existing_centers.append(center2)
		var herd_home := Vector3(center2.x, center_y, center2.y)
		var target_sz: int = rng.randi_range(members_min, members_max)
		var herd_entries: Array = []
		for m_i in range(target_sz):
			var ang: float = (float(m_i) / float(target_sz)) * TAU + rng.randf_range(-0.35, 0.35)
			var rad: float = rng.randf_range(5.5, 16.5) if m_i > 0 else rng.randf_range(0.0, 2.5)
			var mx: float = clampf(center2.x + cos(ang) * rad, -390.0, 390.0)
			var mz: float = clampf(center2.y + sin(ang) * rad, -360.0, 360.0)
			var mgy: float = _is_walkable_dry_spot(mx, mz, 10.6, 56.0, 1.70)
			if mgy < -900.0:
				continue
			# Spawn 1 towering 1.5x Shaggy Elder Alpha leading each herd (m_i == 0)!
			var spawn_elder: bool = (m_i == 0 and elder_glb_path != "" and ResourceLoader.exists(elder_glb_path))
			var use_path: String = elder_glb_path if spawn_elder else glb_path
			var use_name: String = elder_name if spawn_elder else display_name
			var use_hp: float = elder_hp if spawn_elder else max_hp
			var use_meat: int = elder_meat if spawn_elder else meat_yield
			var inst := _spawn_single_mob(use_path, Vector2(mx, mz), rng.randf_range(0.0, 360.0), use_name, use_hp, use_meat, species, "neutral", rng, spawn_elder)
			if inst != null and not wildlife_entries.is_empty():
				wildlife_entries.back()["home"] = herd_home
				herd_entries.append(wildlife_entries.back())
				spawned_total += 1
		if not herd_entries.is_empty():
			spawned_giant_herds.append({"species": species, "entries": herd_entries})
	return spawned_total


func _spawn_demo_mobs() -> void:
	# 1. Village entrance showcase beasts + Zone 1 flank Sabertooth
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261223
	wildlife_entries.clear()
	spawned_giant_herds.clear()

	# Format: [glb_path, pos_xz, yaw_deg, display_name, max_hp, meat_yield, species, role, is_elder]
	# Exact Thrown Spear Headshot HP (170 HP/headshot):
	#   Mountain Lion  = 300 HP (2 headshots) | Sabertooth           (1.5x) =  340 HP (2 headshots)
	#   Grizzly Bear   = 480 HP (3 headshots)
	#   Woolly Rhino   = 510 HP (3 headshots) | Elder Woolly Rhino   (1.5x) =  850 HP (5 headshots)
	#   Woolly Mammoth = 850 HP (5 headshots) | Elder Shaggy Mammoth (1.5x) = 1360 HP (8 headshots)
	var showcase := [
		["res://assets/mobs/mob_grizzly_bear.glb",  Vector2( 88.0,  86.0),   55.0, "Grizzly Bear",    480.0, 5, "bear",       "predator", false],
		["res://assets/mobs/mob_sabertooth.glb",    Vector2(129.0,  86.0),  -72.0, "Sabertooth",      340.0, 4, "sabertooth", "predator", false],
		["res://assets/mobs/mob_mountain_goat.glb", Vector2(107.0,  82.0),   65.0, "Mountain Goat",    40.0, 2, "goat",       "prey",     false],
		["res://assets/mobs/mob_mountain_lion.glb", Vector2(128.0,  99.0), -110.0, "Mountain Lion",   300.0, 4, "lion",       "predator", false],
		["res://assets/mobs/mob_rhino.glb",         Vector2( 93.0, 102.0),   55.0, "Woolly Rhino",    510.0, 4, "rhino",      "neutral",  false],
		["res://assets/mobs/mob_elder_rhino.glb",   Vector2( 83.0, 108.0),   40.0, "Elder Rhino",     850.0, 7, "rhino",      "neutral",  true],
		["res://assets/mobs/mob_mammoth.glb",       Vector2(100.0, 111.0),   20.0, "Woolly Mammoth",  850.0, 6, "mammoth",    "neutral",  false],
		["res://assets/mobs/mob_elder_mammoth.glb", Vector2( 91.0, 121.0),   28.0, "Elder Mammoth",  1360.0,10, "mammoth",    "neutral",  true],
		# Tactical prowling Sabertooth outside Zone 1 Glacier Gate flank (throw PEBBLE to lure into Udam camp!)
		["res://assets/mobs/mob_sabertooth.glb",    Vector2( 30.0, -228.0), -115.0, "Sabertooth",     340.0, 4, "sabertooth", "predator", false],
	]
	for s in showcase:
		_spawn_single_mob(s[0], s[1], float(s[2]), String(s[3]), float(s[4]), int(s[5]), String(s[6]), String(s[7]), rng, bool(s[8]))

	# 2. DENSE Mammoth & Woolly Rhino HERDS exclusively in lush grassy meadows!
	#    Each herd is led by a towering 1.5x Shaggy Elder Alpha (8 / 5 headshots) + regular herd (5 / 3 headshots)!
	var is_web_mob: bool = OS.has_feature("web")
	var herd_centers: Array[Vector2] = []
	var mammoths_n: int = 0
	var rhinos_n: int = 0
	mammoths_n += _spawn_grassy_herd("res://assets/mobs/mob_mammoth.glb", "Woolly Mammoth", 850.0, 6, "mammoth", 1, 2 if is_web_mob else 3, 3 if is_web_mob else 4, herd_centers, rng, 80.0, 175.0, "res://assets/mobs/mob_elder_mammoth.glb", "Elder Mammoth", 1360.0, 10)
	rhinos_n += _spawn_grassy_herd("res://assets/mobs/mob_rhino.glb", "Woolly Rhino", 510.0, 4, "rhino", 1, 2 if is_web_mob else 3, 2 if is_web_mob else 3, herd_centers, rng, 80.0, 175.0, "res://assets/mobs/mob_elder_rhino.glb", "Elder Rhino", 850.0, 7)
	mammoths_n += _spawn_grassy_herd("res://assets/mobs/mob_mammoth.glb", "Woolly Mammoth", 850.0, 6, "mammoth", 1 if is_web_mob else 4, 2 if is_web_mob else 3, 3 if is_web_mob else 4, herd_centers, rng, 75.0, 360.0, "res://assets/mobs/mob_elder_mammoth.glb", "Elder Mammoth", 1360.0, 10)
	rhinos_n += _spawn_grassy_herd("res://assets/mobs/mob_rhino.glb", "Woolly Rhino", 510.0, 4, "rhino", 1 if is_web_mob else 4, 2 if is_web_mob else 3, 2 if is_web_mob else 3, herd_centers, rng, 75.0, 360.0, "res://assets/mobs/mob_elder_rhino.glb", "Elder Rhino", 850.0, 7)

	# 2.5. Guaranteed starter herd of 6 Mountain Goats at the foot of the spawn mountain!
	var goats_n: int = 0
	var foothill_offsets := [
		Vector2(  0.0,   0.0),
		Vector2( -7.5,   4.8),
		Vector2(  8.2,  -3.6),
		Vector2( -4.2, -10.4),
		Vector2( 11.4,   7.2),
		Vector2(-12.2,  -2.5),
	]
	for foff in foothill_offsets:
		var gx_f: float = FOOTHILL_GOAT_CENTER.x + foff.x
		var gz_f: float = FOOTHILL_GOAT_CENTER.y + foff.y
		var gy_f: float = _is_walkable_dry_spot(gx_f, gz_f, 10.6, 74.0, 2.2)
		if gy_f < -900.0:
			gy_f = _ground_height_at(gx_f, gz_f, 21.0)
		_spawn_single_mob("res://assets/mobs/mob_mountain_goat.glb", Vector2(gx_f, gz_f), rng.randf_range(0.0, 360.0), "Mountain Goat", 40.0, 2, "goat", "prey", rng)
		goats_n += 1

	# 3. Mountain Goats DENSELY EVERYWHERE across all 9 map sectors (lively flocks of 3)!
	var goat_sectors := [
		Vector4(  40.0, 195.0,   10.0, 175.0),  # Near Spawn / Village Surroundings
		Vector4(-160.0,  60.0, -160.0,  60.0),  # Central Oros River & Lake Plains
		Vector4(  20.0, 220.0, -240.0, -20.0),  # North Trail toward Glacier Canyon
		Vector4(-380.0, -40.0, -350.0, -40.0),  # NW Taiga & Snow Foothills
		Vector4(  40.0, 380.0, -350.0, -40.0),  # NE Hot Springs & Glacier Flank
		Vector4(-380.0, -40.0,   40.0, 350.0),  # SW Marsh & Hillslopes
		Vector4(  40.0, 380.0,   40.0, 350.0),  # SE Redrock Canyon & Steppe
		Vector4(-220.0, 220.0,  160.0, 360.0),  # South Plains
		Vector4(-240.0, 200.0, -340.0, -160.0), # Northern Glacier Foothills
	]
	var flocks_per_sec: int = 1 if is_web_mob else 3
	var comps_per_flock: int = 1 if is_web_mob else 2
	for sec in goat_sectors:
		var flock_spawned: int = 0
		var tries_g: int = 0
		while flock_spawned < flocks_per_sec and tries_g < 160:
			tries_g += 1
			var rx: float = rng.randf_range(sec.x, sec.y)
			var rz: float = rng.randf_range(sec.z, sec.w)
			if not _is_spot_clear_of_camps(rx, rz, 24.0):
				continue
			var gy: float = _is_walkable_dry_spot(rx, rz, 10.6, 74.0, 1.90)
			if gy < -900.0:
				continue
			_spawn_single_mob("res://assets/mobs/mob_mountain_goat.glb", Vector2(rx, rz), rng.randf_range(0.0, 360.0), "Mountain Goat", 40.0, 2, "goat", "prey", rng)
			goats_n += 1
			# Spawn companions (~4-8m away) to create vibrant visible goat flocks everywhere!
			for _c in range(comps_per_flock):
				var gx2: float = clampf(rx + rng.randf_range(-8.0, 8.0), -405.0, 405.0)
				var gz2: float = clampf(rz + rng.randf_range(-8.0, 8.0), -385.0, 385.0)
				if _is_walkable_dry_spot(gx2, gz2, 10.6, 74.0, 1.90) > -900.0:
					_spawn_single_mob("res://assets/mobs/mob_mountain_goat.glb", Vector2(gx2, gz2), rng.randf_range(0.0, 360.0), "Mountain Goat", 40.0, 2, "goat", "prey", rng)
					goats_n += 1
			flock_spawned += 1

	# 4. Balanced Tough Predators across static habitat territories (Daytime roamers -> Nighttime hunters!)
	var pred_quotas := [
		["res://assets/mobs/mob_sabertooth.glb",    "Sabertooth",    340.0, 4, "sabertooth", "predator", 4 if is_web_mob else 10],
		["res://assets/mobs/mob_mountain_lion.glb", "Mountain Lion", 300.0, 4, "lion",       "predator", 4 if is_web_mob else 10],
		["res://assets/mobs/mob_grizzly_bear.glb",  "Grizzly Bear",  480.0, 5, "bear",       "predator", 4 if is_web_mob else 9],
	]
	var preds_n: int = 0
	for q in pred_quotas:
		var need: int = int(q[6])
		var spawned: int = 0
		var tries: int = 0
		var species: String = String(q[4])
		while spawned < need and tries < 360:
			tries += 1
			var rx: float = rng.randf_range(-385.0, 385.0)
			var rz: float = rng.randf_range(-355.0, 355.0)
			if not _is_spot_clear_of_camps(rx, rz, 34.0):
				continue
			# Keep starter cave ledge & foothill goat meadow clear of immediate predators!
			if Vector2(rx - SPAWN_X, rz - SPAWN_Z).length() < 62.0:
				continue
			if Vector2(rx - FOOTHILL_GOAT_CENTER.x, rz - FOOTHILL_GOAT_CENTER.y).length() < 50.0:
				continue
			if species == "bear" and rng.randf() < 0.45 and rx > 50.0 and rz > -60.0:
				continue
			if species == "lion" and rng.randf() < 0.45 and rz < -150.0:
				continue
			var gy: float = _is_walkable_dry_spot(rx, rz, 10.6, 70.0, 1.75)
			if gy < -900.0:
				continue
			_spawn_single_mob(q[0], Vector2(rx, rz), rng.randf_range(0.0, 360.0), String(q[1]), float(q[2]), int(q[3]), species, String(q[5]), rng)
			spawned += 1
			preds_n += 1

	print("WILDLIFE SPAWNED: showcase=7 herds(mammoth=", mammoths_n, ",rhino=", rhinos_n, ") goats=", goats_n, " predators=", preds_n, " total=", wildlife_entries.size())


func _attach_mob_collider(mob: Node3D) -> void:
	# Multi-shape anatomical collider built from actual Skeleton3D rest bones + mesh AABB:
	#   1) Torso horizontal capsule (body/shoulders/flanks)
	#   2) Head & neck capsule (face/neck/ears/horns so headshots never pass through!)
	#   3) Lower leg support box (prevents throws passing cleanly between legs/belly)
	var has_aabb: bool = false
	var aabb := AABB()
	var skel: Skeleton3D = null
	var stack: Array[Node] = [mob]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Skeleton3D and skel == null:
			skel = n as Skeleton3D
		elif n is MeshInstance3D:
			var mmi := n as MeshInstance3D
			if mmi.mesh != null:
				var ma: AABB = mmi.mesh.get_aabb()
				if not has_aabb:
					aabb = ma
					has_aabb = true
				else:
					aabb = aabb.merge(ma)
		for ch in n.get_children():
			stack.append(ch)
	if not has_aabb:
		return

	var sb := StaticBody3D.new()
	sb.name = "MobBody"
	mob.add_child(sb)
	ground_ray_exclude.append(sb.get_rid())

	var body_half_w: float = aabb.size.x * 0.5
	var torso_r: float = clampf(body_half_w * 0.96, 0.25, 1.48)
	var torso_z0: float = aabb.position.z + aabb.size.z * 0.16
	var torso_z1: float = aabb.end.z - aabb.size.z * 0.28
	var torso_y: float = aabb.size.y * 0.54
	var neck_pos := Vector3(aabb.get_center().x, aabb.size.y * 0.62, aabb.end.z - aabb.size.z * 0.30)
	var head_pos := Vector3(aabb.get_center().x, aabb.size.y * 0.72, aabb.end.z - aabb.size.z * 0.14)

	if skel != null:
		var bi_root: int = skel.find_bone("Root")
		var bi_neck: int = skel.find_bone("Neck")
		var bi_head: int = skel.find_bone("Head")
		var bi_fl: int = skel.find_bone("Leg_FL_U")
		var bi_bl: int = skel.find_bone("Leg_BL_U")
		if bi_root != -1:
			torso_y = skel.get_bone_global_rest(bi_root).origin.y
		if bi_fl != -1 and bi_bl != -1:
			torso_z0 = skel.get_bone_global_rest(bi_bl).origin.z - torso_r * 0.35
			torso_z1 = skel.get_bone_global_rest(bi_fl).origin.z + torso_r * 0.35
		if bi_neck != -1:
			neck_pos = skel.get_bone_global_rest(bi_neck).origin
		if bi_head != -1:
			head_pos = skel.get_bone_global_rest(bi_head).origin

	# 1. Torso horizontal capsule
	var cs_torso := CollisionShape3D.new()
	cs_torso.name = "TorsoCollider"
	var cap_t := CapsuleShape3D.new()
	cap_t.radius = torso_r
	cap_t.height = maxf(absf(torso_z1 - torso_z0) + torso_r * 0.85, torso_r * 2.1)
	cs_torso.shape = cap_t
	cs_torso.position = Vector3(aabb.get_center().x, torso_y, (torso_z0 + torso_z1) * 0.5)
	cs_torso.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	sb.add_child(cs_torso)

	# 2. Head & neck capsule (angled from neck base slightly past snout tip!)
	var h_dir: Vector3 = head_pos - neck_pos
	var h_fwd: Vector3 = h_dir.normalized() if h_dir.length() > 0.05 else Vector3.BACK
	var head_r: float = clampf(body_half_w * 0.78, 0.21, 1.15)
	var neck_start: Vector3 = neck_pos - Vector3(0.0, head_r * 0.15, 0.0)
	var head_end: Vector3 = head_pos + h_fwd * (head_r * 0.55) + Vector3(0.0, head_r * 0.28, 0.0)
	var seg_vec: Vector3 = head_end - neck_start
	var cs_head := CollisionShape3D.new()
	cs_head.name = "HeadNeckCollider"
	var cap_h := CapsuleShape3D.new()
	cap_h.radius = head_r
	cap_h.height = maxf(seg_vec.length() + head_r * 1.4, head_r * 2.05)
	cs_head.shape = cap_h
	var y_ax: Vector3 = seg_vec.normalized() if seg_vec.length() > 0.05 else Vector3.UP
	var x_ref: Vector3 = Vector3.RIGHT if absf(y_ax.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var z_ax: Vector3 = x_ref.cross(y_ax).normalized()
	var x_ax: Vector3 = y_ax.cross(z_ax).normalized()
	cs_head.transform = Transform3D(Basis(x_ax, y_ax, z_ax), (neck_start + head_end) * 0.5)
	sb.add_child(cs_head)

	# 3. Lower leg / stance box (so ankle/belly throws hit cleanly down to the hooves/paws!)
	var leg_h: float = maxf(torso_y - torso_r * 0.25, 0.25)
	var cs_legs := CollisionShape3D.new()
	cs_legs.name = "LegsCollider"
	var box_l := BoxShape3D.new()
	box_l.size = Vector3(maxf(body_half_w * 1.62, 0.34), leg_h, maxf(absf(torso_z1 - torso_z0) + 0.18, 0.55))
	cs_legs.shape = box_l
	cs_legs.position = Vector3(aabb.get_center().x, leg_h * 0.5, (torso_z0 + torso_z1) * 0.5)
	sb.add_child(cs_legs)


func _make_camp_squad(center: Vector2, ref_y: float, n_spear: int, n_knife: int, n_tanker: int, ring_r: float = 10.5) -> Array:
	var roles: Array[String] = []
	for _a in range(n_spear):
		roles.append("spear")
	for _b in range(n_knife):
		roles.append("knife")
	for _c in range(n_tanker):
		roles.append("tanker")
	var total: int = roles.size()
	var squad: Array = []
	for i in range(total):
		var role: String = roles[i]
		var base_ang: float = (float(i) / float(maxi(total, 1))) * TAU + 0.35
		# Keep spawns & patrol loops in the open courtyard between the central fire and outer hut ring (11..16m)!
		var r: float = clampf(ring_r * 0.56, 4.8, 7.6) if role == "tanker" else clampf(ring_r * (0.68 if (i % 2 == 0) else 0.58), 5.0, 8.6)
		var raw_p0 := center + Vector2(cos(base_ang) * r, sin(base_ang) * r)
		var raw_p1 := center + Vector2(cos(base_ang + 0.90) * (r + 1.1), sin(base_ang + 0.90) * (r + 1.1))
		var raw_p2 := center + Vector2(cos(base_ang - 0.85) * (r + 0.8), sin(base_ang - 0.85) * (r + 0.8))
		var c0: Vector3 = _find_clear_ground_point(raw_p0, ref_y, 1.35)
		var c1: Vector3 = _find_clear_ground_point(raw_p1, ref_y, 1.35)
		var c2: Vector3 = _find_clear_ground_point(raw_p2, ref_y, 1.35)
		var p0 := Vector2(c0.x, c0.z)
		var p1 := Vector2(c1.x, c1.z)
		var p2 := Vector2(c2.x, c2.z)
		var yaw_out: float = rad_to_deg(atan2(p0.x - center.x, p0.y - center.y))
		if role == "tanker":
			squad.append({
				"enemy_class": "tanker",
				"weapon_kind": 2,
				"display_name": "Krok Tanker",
				"model_path": "res://assets/characters/enemy_tanker_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_heavy_club.glb",
				"visual_scale": 1.16,
				"max_hp": 185.0,
				"pos": p0,
				"ref_y": ref_y,
				"yaw_deg": yaw_out,
				"patrol": [p0, p1, p2],
			})
		elif role == "knife":
			squad.append({
				"enemy_class": "warrior",
				"weapon_kind": 1,
				"display_name": "Krok Knife Raider",
				"model_path": "res://assets/characters/enemy_warrior_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_stone_knife.glb",
				"can_carry_torch": (i % 2 == 0),
				"pos": p0,
				"ref_y": ref_y,
				"yaw_deg": yaw_out,
				"patrol": [p0, p1, p2],
			})
		else:
			squad.append({
				"enemy_class": "warrior",
				"weapon_kind": 0,
				"display_name": "Krok Spear Raider",
				"model_path": "res://assets/characters/enemy_warrior_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_stone_spear.glb",
				"can_carry_torch": (i % 2 == 0),
				"pos": p0,
				"ref_y": ref_y,
				"yaw_deg": yaw_out,
				"patrol": [p0, p1, p2],
			})
	return squad


func _init_gameplay_systems() -> void:
	# Tier 1A: Game Flow, NoiseBus, ThreatState & Checkpoints
	game_flow = Node.new()
	game_flow.name = "GameFlow"
	game_flow.set_script(GameFlowScript)
	add_child(game_flow)
	game_flow.call("setup", self, player, hud_canvas)
	for cf in campfire_entries:
		game_flow.call("register_campfire", cf)

	# Tier 3: Modular Wildlife Director (Daytime roam -> Nighttime hunt!)
	wildlife_director = Node.new()
	wildlife_director.name = "WildlifeDirector"
	wildlife_director.set_script(WildlifeDirectorScript)
	add_child(wildlife_director)
	wildlife_director.call("setup", self, player, game_flow)

	# Living Bubble Population Director (keeps 60..135m around player richly alive at 60 FPS!)
	population_director = Node.new()
	population_director.name = "PopulationDirector"
	population_director.set_script(PopulationDirectorScript)
	add_child(population_director)
	population_director.call("setup", self, player, game_flow)
	for hg in spawned_giant_herds:
		population_director.call("register_giant_herd", String(hg["species"]), hg["entries"])

	# Tier 1B + Tier 2: 12 Map-Wide Outposts (Heavily fortified along the Northern Ice Range!)
	# Village_Central_Heart (110, 70) stays safe as the player's starting checkpoint.
	enemy_anim_players.clear()

	# 1. FINAL BOSS CITADEL — Glacier Ice Cave (7 ELITE HEAVY JUGGERNAUTS + FINAL BOSS WARLORD ULL!)
	var z1_outpost := Node.new()
	z1_outpost.set_script(OutpostControllerScript)
	add_child(z1_outpost)
	z1_outpost.call("setup", {
		"main": self,
		"player": player,
		"game_flow": game_flow,
		"outpost_id": "glacier_canyon",
		"zone_id": "zone_glacier_canyon",
		"display_name": "Ice Cave Citadel",
		"campfire_name": "Ice Cave Bonfire",
		"center_pos": Vector3(-56.0, 38.0, -346.0),
		"detect_radius": 118.0,
		"campfire_pos": Vector3(-113.258, 48.453, -396.989),
		"checkpoint_pos": Vector3(-114.6, 48.62, -395.2),
		"rewards": {"spear": 2, "stone": 4, "branch": 4, "meat": 3},
		"corridor_mouth": Vector3(11.203, 29.780, -273.082),
		"corridor_exit_dir": Vector2(0.593, 0.805),
		"corridor_waypoints": [
			Vector2(-118.0, -400.8),
			Vector2(-112.0, -396.0),
			Vector2(-105.0, -390.5),
			Vector2(-92.0, -381.0),
			Vector2(-74.0, -366.0),
			Vector2(-50.0, -344.0),
			Vector2(-24.0, -318.0),
			Vector2(-4.0, -296.0),
			Vector2(11.2, -273.1),
		],
		"squad": [
			{
				"enemy_class": "tanker", "weapon_kind": 2, "is_elite_tanker": true,
				"display_name": "Krok Heavy Juggernaut",
				"model_path": "res://assets/characters/enemy_tanker_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_heavy_club.glb",
				"visual_scale": 1.26, "max_hp": 320.0,
				"pos": Vector2(16.5, -264.0), "ref_y": 29.0, "yaw_deg": 152.0,
				"patrol": [Vector2(16.5, -264.0), Vector2(6.5, -282.0), Vector2(18.5, -269.0)],
			},
			{
				"enemy_class": "tanker", "weapon_kind": 2, "is_elite_tanker": true,
				"display_name": "Krok Heavy Juggernaut",
				"model_path": "res://assets/characters/enemy_tanker_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_heavy_club.glb",
				"visual_scale": 1.26, "max_hp": 320.0,
				"pos": Vector2(2.0, -292.0), "ref_y": 32.8, "yaw_deg": 145.0,
				"patrol": [Vector2(2.0, -292.0), Vector2(-10.0, -304.0), Vector2(5.0, -285.0)],
			},
			{
				"enemy_class": "tanker", "weapon_kind": 2, "is_elite_tanker": true,
				"display_name": "Krok Heavy Juggernaut",
				"model_path": "res://assets/characters/enemy_tanker_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_heavy_club.glb",
				"visual_scale": 1.26, "max_hp": 320.0,
				"pos": Vector2(-24.0, -318.0), "ref_y": 36.6, "yaw_deg": 135.0,
				"patrol": [Vector2(-16.0, -310.0), Vector2(-36.0, -330.0), Vector2(-50.0, -344.0)],
			},
			{
				"enemy_class": "tanker", "weapon_kind": 2, "is_elite_tanker": true,
				"display_name": "Krok Heavy Juggernaut",
				"model_path": "res://assets/characters/enemy_tanker_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_heavy_club.glb",
				"visual_scale": 1.26, "max_hp": 320.0,
				"pos": Vector2(-46.0, -340.0), "ref_y": 39.6, "yaw_deg": 130.0,
				"patrol": [Vector2(-46.0, -340.0), Vector2(-64.0, -356.0), Vector2(-38.0, -332.0)],
			},
			{
				"enemy_class": "tanker", "weapon_kind": 2, "is_elite_tanker": true,
				"display_name": "Krok Heavy Juggernaut",
				"model_path": "res://assets/characters/enemy_tanker_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_heavy_club.glb",
				"visual_scale": 1.26, "max_hp": 320.0,
				"pos": Vector2(-74.0, -366.0), "ref_y": 43.5, "yaw_deg": 132.0,
				"patrol": [Vector2(-74.0, -366.0), Vector2(-84.0, -376.0), Vector2(-68.0, -360.0)],
			},
			{
				"enemy_class": "tanker", "weapon_kind": 2, "is_elite_tanker": true,
				"display_name": "Krok Heavy Juggernaut",
				"model_path": "res://assets/characters/enemy_tanker_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_heavy_club.glb",
				"visual_scale": 1.26, "max_hp": 320.0,
				"pos": Vector2(-86.0, -376.5), "ref_y": 45.5, "yaw_deg": 128.0,
				"patrol": [Vector2(-80.0, -372.0), Vector2(-93.0, -382.0), Vector2(-87.0, -375.5)],
			},
			{
				"enemy_class": "tanker", "weapon_kind": 2, "is_elite_tanker": true,
				"display_name": "Krok Heavy Juggernaut",
				"model_path": "res://assets/characters/enemy_tanker_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_heavy_club.glb",
				"visual_scale": 1.28, "max_hp": 340.0,
				"pos": Vector2(-98.0, -387.0), "ref_y": 48.5, "yaw_deg": 124.0,
				"patrol": [Vector2(-98.0, -387.0), Vector2(-90.0, -382.0), Vector2(-102.0, -390.0)],
			},
			{
				"enemy_class": "tanker", "weapon_kind": 2, "is_boss": true,
				"display_name": "Kravn — Ice Cave Warlord",
				"boss_title": "KRAVN — ICE CAVE WARLORD",
				"model_path": "res://assets/characters/enemy_tanker_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_heavy_club.glb",
				"visual_scale": 1.44, "max_hp": 1900.0,
				"skip_obstacle_push": true,
				"boss_cave_origin": Vector3(-112.0, 48.5, -396.0),
				"boss_cave_mouth": Vector3(11.203, 29.780, -273.082),
				"boss_cave_exit_dir": Vector2(0.593, 0.805),
				"boss_corridor_waypoints": [
					Vector2(-118.0, -400.8),
					Vector2(-112.0, -396.0),
					Vector2(-105.0, -390.5),
					Vector2(-92.0, -381.0),
					Vector2(-74.0, -366.0),
					Vector2(-50.0, -344.0),
					Vector2(-24.0, -318.0),
					Vector2(-4.0, -296.0),
					Vector2(11.2, -273.1),
				],
				"pos": Vector2(-116.5, -400.5), "ref_y": 48.7, "yaw_deg": 135.0,
				"patrol": [Vector2(-116.5, -400.5), Vector2(-108.0, -394.5), Vector2(-114.0, -397.5)],
			},
		],
	})
	# Bind the Ice Cave Final Boss to the top-center Far Cry Boss Health Bar!
	for ze in (z1_outpost.get("enemies") as Array):
		if is_instance_valid(ze) and bool(ze.get_meta("is_boss", false)):
			final_boss_node = ze as Node3D
			if fc_boss_bar != null and fc_boss_bar.has_method("bind_boss"):
				fc_boss_bar.call("bind_boss", final_boss_node, player)
			break

	# 2..12. Scattered Outposts across the entire 1 km² Oros Valley & Northern Ice Range!
	# Format: [id, display_name, campfire_name, campfire_pos, detect_r, n_spear, n_knife, n_tanker, ring_r, rewards]
	var camp_outposts := [
		# Northern Ice Range Fortresses (heavily garrisoned!)
		["foothill_north_chief", "North Ice Fortress",      "North Ice Bonfire",        Vector3(  18.00, 53.56, -384.99), 58.0, 3, 2, 2, 13.0, {"stone": 3, "branch": 3, "meat": 2}],
		["foothill_nw",          "NW Glacier Outpost",      "NW Glacier Campfire",      Vector3(-305.02, 71.64, -284.93), 52.0, 2, 2, 2, 11.5, {"stone": 3, "branch": 2, "meat": 2}],
		["foothill_ne",          "NE Glacier Outpost",      "NE Glacier Bonfire",       Vector3( 297.99, 60.20, -279.99), 52.0, 2, 2, 2, 11.5, {"stone": 3, "branch": 2, "meat": 2}],
		# Central Plains, River, Island & Southern Outposts
		["overlook_east",        "East Overlook Bluff",     "East Overlook Campfire",   Vector3( 167.97, 40.10,   72.07), 34.0, 1, 1, 0,  7.5, {"stone": 2, "branch": 1, "meat": 1}],
		["north_meadow",         "North Meadow Outpost",    "North Meadow Campfire",    Vector3(  35.98, 17.36, -141.93), 42.0, 2, 1, 0,  9.5, {"stone": 2, "branch": 2, "meat": 1}],
		["central_island",       "Kargor Lake Island Camp", "Lake Island Campfire",     Vector3( -12.02, 17.43,  -17.94), 36.0, 2, 1, 0,  8.0, {"stone": 2, "branch": 2, "meat": 1}],
		["river_westbank",       "West Riverbank Outpost",  "West Riverbank Campfire",  Vector3( -88.02, 38.04,   85.07), 44.0, 2, 1, 1, 10.0, {"stone": 2, "branch": 2, "meat": 1}],
		["plains_westgrove",     "West Grove Camp",         "West Grove Campfire",      Vector3(-165.02, 24.18,  -74.93), 44.0, 2, 1, 1, 10.0, {"stone": 2, "branch": 2, "meat": 1}],
		["plains_eaststeppe",    "East Steppe Camp",        "East Steppe Campfire",     Vector3( 214.98, 35.32,   95.07), 42.0, 2, 1, 0,  9.5, {"stone": 2, "branch": 2, "meat": 1}],
		["south_plains",         "South Plains Outpost",    "South Plains Campfire",    Vector3(  25.98, 17.77,  225.07), 44.0, 2, 1, 1, 10.0, {"stone": 2, "branch": 2, "meat": 1}],
		["foothill_sw",          "SW Foothill Stronghold",  "SW Foothill Campfire",     Vector3(-305.02, 61.66,  285.07), 48.0, 2, 1, 1, 11.0, {"stone": 2, "branch": 2, "meat": 2}],
	]
	# 13..22. Append 10 newly built 3D foothill ring outposts -> 22 Outposts total!
	for fspec in EXTRA_FOOTHILL_OUTPOST_SPECS:
		var fid: String = String(fspec[0])
		var fpos: Vector3 = extra_foothill_sites.get(fid, Vector3(float(fspec[3]), _ground_height_at(float(fspec[3]), float(fspec[4]), 45.0), float(fspec[4])))
		var f_ring: float = 11.5 if bool(fspec[8]) else 10.5
		camp_outposts.append([
			fid,
			String(fspec[1]),
			String(fspec[2]),
			fpos,
			float(fspec[9]),
			int(fspec[5]),
			int(fspec[6]),
			int(fspec[7]),
			f_ring,
			fspec[10],
		])
	for co in camp_outposts:
		var cid: String = String(co[0])
		var cpos: Vector3 = co[3]
		var squad_arr: Array = _make_camp_squad(Vector2(cpos.x, cpos.z), cpos.y, int(co[5]), int(co[6]), int(co[7]), float(co[8]))
		# Inject the 4 Ice Ward Warlord Lieutenants at their 4 Regional Strongholds (100% reused Club & Stone Spear!)
		if game_flow != null and game_flow.has_method("is_warlord_stronghold") and bool(game_flow.call("is_warlord_stronghold", cid)):
			var wspec: Dictionary = game_flow.call("get_warlord_spec", cid)
			var w_cls: String = String(wspec.get("enemy_class", "warrior"))
			var w_kind: int = int(wspec.get("weapon_kind", 0))
			var w_arch: String = String(wspec.get("archetype", ""))
			var cpt_pos2 := Vector2(cpos.x + 3.4, cpos.z - 2.6)
			var cpt_patrol: Array = [
				cpt_pos2,
				Vector2(cpos.x - 3.6, cpos.z + 2.8),
			]
			squad_arr.append({
				"enemy_class": w_cls,
				"weapon_kind": w_kind,
				"display_name": String(wspec.get("title", "Krok Warlord Captain")),
				"boss_title": String(wspec.get("title", "KROK WARLORD CAPTAIN")),
				"model_path": "res://assets/characters/enemy_tanker_animated.glb" if w_cls == "tanker" else "res://assets/characters/enemy_warrior_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_heavy_club.glb" if w_kind == 2 else "res://assets/weapons/weapon_stone_spear.glb",
				"visual_scale": float(wspec.get("visual_scale", 1.24)),
				"max_hp": float(wspec.get("max_hp", 420.0)),
				"is_elite_tanker": (w_arch == "shield_breaker"),
				"is_outpost_boss": true,
				"captain_archetype": w_arch,
				"captain_region": String(wspec.get("region", "")),
				"pos": cpt_pos2,
				"ref_y": cpos.y,
				"yaw_deg": 25.0,
				"patrol": cpt_patrol,
			})
			# Zug's Beastmaster Stronghold: 2 Guard War Hounds (allied to Krok, never fight Zug's camp!)
			if w_arch == "beastmaster":
				var hound_rng := RandomNumberGenerator.new()
				hound_rng.seed = 40771
				for h_off in [Vector2(10.5, -7.5), Vector2(-9.5, 8.0)]:
					var hp2 := Vector2(cpos.x + (h_off as Vector2).x, cpos.z + (h_off as Vector2).y)
					var h_inst := _spawn_single_mob("res://assets/mobs/mob_mountain_lion.glb", hp2, hound_rng.randf_range(0.0, 360.0), "Zug's War Hound", 240.0, 2, "lion", "predator", hound_rng, false)
					if h_inst != null:
						h_inst.set_meta("krok_ally", true)
		var op := Node.new()
		op.set_script(OutpostControllerScript)
		add_child(op)
		var cp_clear: Vector3 = _find_clear_ground_point(Vector2(cpos.x + 3.4, cpos.z + 3.4), cpos.y, 0.8)
		op.call("setup", {
			"main": self,
			"player": player,
			"game_flow": game_flow,
			"outpost_id": cid,
			"zone_id": "",
			"display_name": String(co[1]),
			"campfire_name": String(co[2]),
			"center_pos": cpos,
			"detect_radius": float(co[4]),
			"campfire_pos": cpos,
			"checkpoint_pos": Vector3(cp_clear.x, cp_clear.y + 0.12, cp_clear.z),
			"rewards": co[9],
			"squad": squad_arr,
		})
	_spawn_roaming_udam_patrols()
	_spawn_cave_guards()
	if population_director != null and population_director.has_method("force_refresh_now"):
		population_director.call("force_refresh_now")
	if fc_minimap != null and fc_minimap.has_method("setup"):
		fc_minimap.call("setup", self, player, game_flow, base_terrain_mi)
	print("ALL OUTPOSTS READY: total_outposts=", (game_flow.get("outposts") as Array).size(), " roaming_udam=", roaming_enemies.size(), " cave_guards=", cave_guards.size(), " total_udam=", (game_flow.get("enemies") as Array).size())


func _spawn_cave_guards() -> void:
	cave_guards.clear()
	var fwd: Vector2 = SPAWN_FWD_XZ.normalized()
	var right := Vector2(-fwd.y, fwd.x)
	var guard_out_yaw: float = atan2(fwd.x, fwd.y)
	var guard_specs := [
		["CaveGuard_1", 0, Vector2(SPAWN_X, SPAWN_Z) + fwd * 7.8 + right * 1.1,  guard_out_yaw + 0.12],
		["CaveGuard_2", 1, Vector2(SPAWN_X, SPAWN_Z) + fwd * 14.5 - right * 2.1, guard_out_yaw - 0.18],
	]
	for gs in guard_specs:
		var gname: String = String(gs[0])
		var wk: int = int(gs[1])
		var pxz: Vector2 = gs[2]
		var gyaw: float = float(gs[3])
		var gy: float = _ground_height_at(pxz.x, pxz.y, spawn_cave_y)
		var enemy := CharacterBody3D.new()
		enemy.set_script(UdamEnemyAIScript)
		enemy.name = gname
		add_child(enemy)
		var empty_pts: Array[Vector3] = []
		enemy.call("configure", {
			"main": self,
			"player": player,
			"game_flow": game_flow,
			"outpost": null,
			"enemy_class": "warrior",
			"weapon_kind": wk,
			"is_cave_guard": true,
			"display_name": "Krok Cave Guard",
			"model_path": "res://assets/characters/enemy_warrior_animated.glb",
			"weapon_path": "res://assets/weapons/weapon_stone_knife.glb" if wk == 1 else "res://assets/weapons/weapon_stone_spear.glb",
			"can_carry_torch": (wk == 0),
			"visual_scale": 1.0,
			"max_hp": 85.0,
			"home_pos": Vector3(pxz.x, gy + 0.08, pxz.y),
			"home_yaw": gyaw,
			"patrol_points": empty_pts,
		})
		ground_ray_exclude.append(enemy.get_rid())
		if enemy.has_method("get_anim_player"):
			var ap: AnimationPlayer = enemy.call("get_anim_player")
			if ap != null:
				enemy_anim_players.append({"ap": ap, "kind": "warrior"})
		cave_guards.append(enemy)
	if game_flow != null and game_flow.has_method("register_cave_guards"):
		game_flow.call("register_cave_guards", cave_guards)
	print("CAVE GUARDS SPAWNED: count=", cave_guards.size())


func _spawn_roaming_udam_patrols() -> void:
	# 10 Roaming Udam War Parties (32 wandering enemies) patrolling roads & trails across Oros!
	# Dynamically recycled by PopulationDirector outside player sight so roads ALWAYS feel alive & dangerous!
	roaming_enemies.clear()
	var patrol_routes := [
		# [route_name, [waypoints Vector2...], [weapon_kinds: 0=spear, 1=knife, 2=tanker]]
		["VillageNorthRoad", [Vector2(92.0, 8.0),    Vector2(64.0, -48.0),   Vector2(44.0, -102.0)], [0, 1, 0]],
		["NorthGlacierTrail",[Vector2(66.0, -172.0), Vector2(36.0, -214.0),  Vector2(88.0, -196.0)], [0, 1, 2, 0]],
		["WestRiverCrossing",[Vector2(-46.0, 36.0),  Vector2(-78.0, -28.0),  Vector2(-118.0, 22.0)], [0, 1, 0]],
		["EastSteppeHunter", [Vector2(174.0, -22.0), Vector2(238.0, 20.0),   Vector2(198.0, -104.0)],[0, 2, 1, 0]],
		["SouthRoadRaiders", [Vector2(142.0, 158.0), Vector2(192.0, 204.0),  Vector2(92.0, 212.0)],  [0, 1, 0]],
		["SouthWestMarsh",   [Vector2(-130.0, 168.0),Vector2(-204.0, 140.0), Vector2(-180.0, 230.0)],[0, 1, 2]],
		["NorthWestTaiga",   [Vector2(-194.0, -142.0),Vector2(-248.0, -192.0),Vector2(-146.0, -208.0)],[0, 2, 1]],
		["NorthEastFrost",   [Vector2(148.0, -216.0),Vector2(218.0, -248.0), Vector2(114.0, -276.0)],[0, 1, 2]],
		["SouthMeadowPath",  [Vector2(48.0, 118.0),  Vector2(18.0, 156.0),   Vector2(72.0, 168.0)],  [0, 1, 0]],
		["SouthEastCanyon",  [Vector2(246.0, 156.0), Vector2(292.0, 118.0),  Vector2(268.0, 214.0)], [0, 1, 2]],
	]
	var max_routes: int = 4 if OS.has_feature("web") else patrol_routes.size()
	for r_idx in range(mini(max_routes, patrol_routes.size())):
		var route: Array = patrol_routes[r_idx]
		var rname: String = String(route[0])
		var wpts2: Array = route[1]
		var roles: Array = route[2]
		var wpts3: Array[Vector3] = []
		for wp in wpts2:
			var w2: Vector2 = wp
			var gy: float = _ground_height_at(w2.x, w2.y, 26.0)
			var clear_w: Vector3 = _find_clear_ground_point(w2, gy, 1.5)
			wpts3.append(clear_w + Vector3(0.0, 0.08, 0.0))
		if wpts3.is_empty():
			continue

		var squad_members: Array = []
		for m_i in range(roles.size()):
			var wk: int = int(roles[m_i])
			var is_t: bool = (wk == 2)
			var off_ang: float = float(m_i) * 2.1
			var raw_sp := Vector2(wpts3[0].x + cos(off_ang) * (2.6 * float(m_i)), wpts3[0].z + sin(off_ang) * (2.6 * float(m_i)))
			var spawn_p: Vector3 = _find_clear_ground_point(raw_sp, wpts3[0].y, 1.4) + Vector3(0.0, 0.08, 0.0)
			var p_shifted: Array[Vector3] = []
			for w3 in wpts3:
				p_shifted.append(w3 + Vector3(cos(off_ang) * (1.8 * float(m_i)), 0.0, sin(off_ang) * (1.8 * float(m_i))))

			var enemy := CharacterBody3D.new()
			enemy.set_script(UdamEnemyAIScript)
			enemy.name = "Udam_Roam_%s_%d" % [rname, m_i]
			add_child(enemy)
			enemy.call("configure", {
				"main": self,
				"player": player,
				"game_flow": game_flow,
				"outpost": null,
				"enemy_class": "tanker" if is_t else "warrior",
				"weapon_kind": wk,
				"display_name": "Krok Tanker" if is_t else ("Krok Knife Raider" if wk == 1 else "Krok Spear Raider"),
				"model_path": "res://assets/characters/enemy_tanker_animated.glb" if is_t else "res://assets/characters/enemy_warrior_animated.glb",
				"weapon_path": "res://assets/weapons/weapon_heavy_club.glb" if is_t else ("res://assets/weapons/weapon_stone_knife.glb" if wk == 1 else "res://assets/weapons/weapon_stone_spear.glb"),
				"can_carry_torch": (not is_t) and (m_i == 0 or m_i == 2),
				"visual_scale": 1.16 if is_t else 1.0,
				"max_hp": 185.0 if is_t else 85.0,
				"home_pos": spawn_p,
				"home_yaw": randf_range(0.0, TAU),
				"patrol_points": p_shifted,
			})
			ground_ray_exclude.append(enemy.get_rid())
			if enemy.has_method("get_anim_player"):
				var ap: AnimationPlayer = enemy.call("get_anim_player")
				if ap != null:
					enemy_anim_players.append({"ap": ap, "kind": "tanker" if is_t else "warrior"})
			roaming_enemies.append(enemy)
			squad_members.append(enemy)
		if population_director != null and population_director.has_method("register_roaming_squad"):
			population_director.call("register_roaming_squad", squad_members)


func emit_game_noise(pos: Vector3, radius: float, source: Node3D = null, kind: String = "generic") -> void:
	if game_flow != null and game_flow.has_method("emit_noise"):
		game_flow.call("emit_noise", pos, radius, source, kind)


func spawn_dropped_loot(pos: Vector3, item_id: String) -> void:
	if pickup_root_node == null:
		return
	var gy: float = _mob_ground_height_at(pos.x, pos.z, pos.y)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_place_pickup(pickup_root_node, pickup_rock_ps, pickup_branch_ps, item_id, Vector3(pos.x, gy, pos.z), rng)


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var f := _find_anim_player(ch)
		if f != null:
			return f
	return null


func _spawn_mountain_cave() -> void:
	const CAVE_PATH := "res://assets/props/prop_spawn_cave.glb"
	if not ResourceLoader.exists(CAVE_PATH):
		push_warning("Missing spawn cave GLB: " + CAVE_PATH)
		return
	var cave_ps := load(CAVE_PATH) as PackedScene
	if cave_ps == null:
		return
	# Sample underlying terrain BEFORE adding cave trimesh roof collider!
	spawn_cave_y = _ground_height_at(SPAWN_X, SPAWN_Z, 55.6)
	var fwd: Vector2 = SPAWN_FWD_XZ.normalized()
	var cave_yaw: float = atan2(-fwd.x, -fwd.y)

	var cave_inst := cave_ps.instantiate() as Node3D
	cave_inst.name = "SpawnMountainCave"
	cave_inst.position = Vector3(SPAWN_X, spawn_cave_y - 0.12, SPAWN_Z)
	cave_inst.rotation = Vector3(0.0, cave_yaw, 0.0)
	_apply_ps1_materials_recursive(cave_inst)
	add_child(cave_inst)
	spawn_cave_node = cave_inst

	# Attach static trimesh colliders to cave walls/roof & exclude them from ground_ray_exclude!
	var stack: Array[Node] = [cave_inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			mi.create_trimesh_collision()
			for ch2 in mi.get_children():
				if ch2 is StaticBody3D:
					ground_ray_exclude.append((ch2 as StaticBody3D).get_rid())

	# Warm dying campfire embers inside the back-left cave corner (Blender (-1.45,-2.55) -> Godot (-1.45,+2.55))
	var ember_light := OmniLight3D.new()
	ember_light.name = "CaveEmberGlow"
	ember_light.position = Vector3(-1.45, 0.65, 2.55)
	ember_light.light_color = Color(1.0, 0.48, 0.16)
	ember_light.light_energy = 1.4
	ember_light.omni_range = 8.5
	ember_light.shadow_enabled = false
	cave_inst.add_child(ember_light)
	flicker_lights.append({"light": ember_light, "base_energy": 1.4, "phase": 1.7})
	print("MOUNTAIN CAVE MOUNTED: pos=", cave_inst.position, " yaw_deg=", rad_to_deg(cave_yaw))


func _spawn_player() -> void:
	player = CharacterBody3D.new()
	player.name = "CavemanPlayer"
	player.set_script(CavemanPlayerScript)
	var fwd: Vector2 = SPAWN_FWD_XZ.normalized()
	var sp_xz := Vector2(SPAWN_X, SPAWN_Z) - fwd * 0.2
	var sy: float = _ground_height_at(sp_xz.x, sp_xz.y, spawn_cave_y)
	var sp_pos := Vector3(sp_xz.x, sy + 0.10, sp_xz.y)
	var out_yaw: float = atan2(-fwd.x, -fwd.y)
	player.position = sp_pos
	player.set("spawn_point", sp_pos)
	player.set("cam_yaw", out_yaw)
	add_child(player)
	player.set("cam_yaw", out_yaw)
	player.call("_apply_cam_rotation")
	ground_ray_exclude.append(player.get_rid())


func _build_hud() -> void:
	var canvas := CanvasLayer.new()
	canvas.name = "HUD"
	hud_canvas = canvas
	add_child(canvas)

	# Ultra-clean minimal Far Cry Primal HUD (no wall of debug text on screen!)
	anim_label = null
	weapon_label = null
	time_label = null
	hp_label = null
	status_label = null
	help_panel = null
	stealth_label = null

	# Bottom-left Far Cry Primal 4-Segment Organic Health Bar (+ Armor Shield strip directly above!)
	fc_health_bar = Control.new()
	fc_health_bar.name = "FarCryHealthBar"
	fc_health_bar.set_script(FarCryHealthBarScript)
	fc_health_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	fc_health_bar.position = Vector2(22, -59)
	canvas.add_child(fc_health_bar)

	# Bottom-left Far Cry Primal Tactical Minimap directly above FarCryHealthBar (center aligned X=129, D=188px)
	fc_minimap = Control.new()
	fc_minimap.name = "FarCryMinimap"
	fc_minimap.set_script(FarCryMinimapScript)
	fc_minimap.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	fc_minimap.position = Vector2(35, -244)
	canvas.add_child(fc_minimap)

	# Top-center Borderless Special Elite Final Boss Health Bar!
	fc_boss_bar = Control.new()
	fc_boss_bar.name = "FarCryBossBar"
	fc_boss_bar.set_script(FarCryBossBarScript)
	fc_boss_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	fc_boss_bar.position = Vector2(-280, 14)
	canvas.add_child(fc_boss_bar)

	# Dynamic First-Person aiming crosshair (tightens & turns amber-gold while Right-Click aiming!)
	crosshair_root = Control.new()
	crosshair_root.name = "Crosshair"
	crosshair_root.set_anchors_preset(Control.PRESET_CENTER)
	crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(crosshair_root)

	crosshair_dot = ColorRect.new()
	crosshair_dot.color = Color(1.0, 0.94, 0.80, 0.82)
	crosshair_dot.size = Vector2(4, 4)
	crosshair_dot.position = Vector2(-2, -2)
	crosshair_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	crosshair_root.add_child(crosshair_dot)

	for i in range(4):
		var tick := ColorRect.new()
		tick.color = Color(1.0, 0.92, 0.72, 0.65)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crosshair_root.add_child(tick)
		crosshair_ticks.append(tick)
	_update_crosshair(false, 0)

	# Subtle dark-olive stealth vignette when crouching/prone inside tall grass (no bulky text banner!)
	stealth_vignette = Panel.new()
	stealth_vignette.name = "StealthVignette"
	stealth_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	stealth_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_vig := StyleBoxFlat.new()
	sb_vig.bg_color = Color(0.02, 0.04, 0.01, 0.14)
	sb_vig.border_color = Color(0.03, 0.06, 0.02, 0.72)
	sb_vig.set_border_width_all(26)
	sb_vig.border_blend = true
	stealth_vignette.add_theme_stylebox_override("panel", sb_vig)
	stealth_vignette.visible = false
	canvas.add_child(stealth_vignette)

	# Translucent murky teal-olive underwater tint overlay (Far Cry Primal submerged feel)
	underwater_overlay = Panel.new()
	underwater_overlay.name = "UnderwaterOverlay"
	underwater_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	underwater_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_uw := StyleBoxFlat.new()
	sb_uw.bg_color = Color(0.08, 0.22, 0.18, 0.34)
	sb_uw.border_color = Color(0.03, 0.10, 0.08, 0.56)
	sb_uw.set_border_width_all(36)
	sb_uw.border_blend = true
	underwater_overlay.add_theme_stylebox_override("panel", sb_uw)
	underwater_overlay.visible = false
	canvas.add_child(underwater_overlay)

	# Crimson hurt vignette flash when predator/enemy strikes the player!
	hurt_flash_panel = Panel.new()
	hurt_flash_panel.name = "HurtFlash"
	hurt_flash_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	hurt_flash_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb_hurt := StyleBoxFlat.new()
	sb_hurt.bg_color = Color(0.55, 0.03, 0.02, 0.24)
	sb_hurt.border_color = Color(0.85, 0.05, 0.04, 0.85)
	sb_hurt.set_border_width_all(42)
	sb_hurt.border_blend = true
	hurt_flash_panel.add_theme_stylebox_override("panel", sb_hurt)
	hurt_flash_panel.visible = false
	canvas.add_child(hurt_flash_panel)

	# Smooth dark fade overlay for Sleeping Mat night -> dawn transition
	sleep_fade_rect = ColorRect.new()
	sleep_fade_rect.name = "SleepFade"
	sleep_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	sleep_fade_rect.color = Color(0.02, 0.02, 0.03, 0.0)
	sleep_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sleep_fade_rect.visible = false
	canvas.add_child(sleep_fade_rect)

	# Minimal [F] TAKEDOWN prompt (borderless Special Elite text!)
	takedown_label = Label.new()
	takedown_label.name = "TakedownPrompt"
	takedown_label.text = "F  TAKEDOWN"
	takedown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	takedown_label.set_anchors_preset(Control.PRESET_CENTER)
	takedown_label.position = Vector2(-130, 48)
	takedown_label.size = Vector2(260, 34)
	_style_crisp_text(takedown_label, 21, Color(1.0, 0.38, 0.26), 4)
	takedown_label.visible = false
	canvas.add_child(takedown_label)

	# Minimal bottom-center interaction prompt ([E] Pickup / Skin / Campfire)
	interact_label = Label.new()
	interact_label.name = "InteractPrompt"
	interact_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interact_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	interact_label.position = Vector2(-270, -110)
	interact_label.size = Vector2(540, 34)
	_style_crisp_text(interact_label, 19, Color(1.0, 0.96, 0.84), 4)
	interact_label.visible = false
	canvas.add_child(interact_label)

	# Minimalist skinning progress bar (visible ONLY while carving a dead animal!)
	skin_bar_root = Control.new()
	skin_bar_root.name = "SkinProgressBar"
	skin_bar_root.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	skin_bar_root.position = Vector2(-130, -78)
	skin_bar_root.size = Vector2(260, 22)
	skin_bar_root.visible = false
	canvas.add_child(skin_bar_root)

	var sb_bg := ColorRect.new()
	sb_bg.color = Color(0.06, 0.04, 0.03, 0.78)
	sb_bg.position = Vector2(0, 6)
	sb_bg.size = Vector2(260, 10)
	skin_bar_root.add_child(sb_bg)

	skin_bar_fill = ColorRect.new()
	skin_bar_fill.color = Color(0.92, 0.56, 0.18, 0.95)
	skin_bar_fill.position = Vector2(2, 8)
	skin_bar_fill.size = Vector2(0, 6)
	skin_bar_root.add_child(skin_bar_fill)

	# Fleeting short notification toast (top-center)
	toast_label = Label.new()
	toast_label.name = "ToastLabel"
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_label.position = Vector2(-310, 26)
	toast_label.size = Vector2(620, 36)
	_style_crisp_text(toast_label, 20, Color(1.0, 0.94, 0.78), 4)
	toast_label.visible = false
	canvas.add_child(toast_label)

	_build_radial_wheel_ui(canvas)


func _style_crisp_text(ctrl: Control, font_size: int, text_col: Color, outline_px: int = 3) -> void:
	ctrl.add_theme_font_size_override("font_size", font_size)
	ctrl.add_theme_color_override("font_color", text_col)
	ctrl.add_theme_color_override("font_outline_color", Color(0.02, 0.015, 0.01, 0.96))
	ctrl.add_theme_constant_override("outline_size", outline_px)
	ctrl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.90))
	ctrl.add_theme_constant_override("shadow_offset_x", 2)
	ctrl.add_theme_constant_override("shadow_offset_y", 2)
	ctrl.add_theme_constant_override("shadow_outline_size", 2)


func show_toast(msg: String, col: Color = Color(1.0, 0.92, 0.72)) -> void:
	if toast_label == null:
		return
	toast_label.text = msg
	toast_label.add_theme_color_override("font_color", col)
	toast_label.visible = true
	toast_label.modulate.a = 1.0
	toast_timer = 2.6


func _load_ui_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var tex := load(path) as Texture2D
		if tex != null:
			return tex
	var abs_p: String = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_p):
		var img := Image.load_from_file(abs_p)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


func _generate_torch_icon_tex() -> ImageTexture:
	var sz: int = 96
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) / float(sz) - 0.5) * 2.0
			var ny: float = (float(y) / float(sz) - 0.5) * 2.0
			# Angled diagonal wooden torch shaft (bottom-left -> upper-right)
			var u: float = (nx * 0.707 - ny * 0.707)
			var v: float = (nx * 0.707 + ny * 0.707)
			if v > -0.78 and v < 0.22 and absf(u) < 0.11:
				var shade: float = 0.68 + 0.32 * (1.0 - absf(u) / 0.11)
				var col := Color(0.42 * shade, 0.24 * shade, 0.12 * shade, 1.0)
				if v > 0.02 and v < 0.22:
					col = Color(0.28 * shade, 0.14 * shade, 0.08 * shade, 1.0)
				img.set_pixel(x, y, col)
			# Burning flame teardrop at upper-right tip (center ~(0.22, -0.34))
			var fx: float = nx - 0.20
			var fy: float = ny + 0.30
			var flame_w: float = clampf(0.32 - (0.35 - fy) * 0.34, 0.04, 0.34)
			var d_out: float = sqrt((fx / flame_w) * (fx / flame_w) + ((fy + 0.05) / 0.44) * ((fy + 0.05) / 0.44))
			if d_out < 1.0 and fy < 0.24:
				var fcol := Color(0.98, 0.38, 0.06, 0.95)
				if d_out < 0.68:
					fcol = Color(1.0, 0.74, 0.14, 1.0)
				if d_out < 0.38:
					fcol = Color(1.0, 0.96, 0.68, 1.0)
				img.set_pixel(x, y, fcol)
	return ImageTexture.create_from_image(img)


func _generate_mat_icon_tex() -> ImageTexture:
	var sz: int = 96
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(sz):
		for x in range(sz):
			var nx: float = (float(x) / float(sz) - 0.5) * 2.0
			var ny: float = (float(y) / float(sz) - 0.5) * 2.0
			# Rolled woven reed + hide sleeping mat angled neatly
			var u: float = nx * 0.84 + ny * 0.54
			var v: float = -nx * 0.54 + ny * 0.84
			if absf(u) < 0.66 and absf(v) < 0.28:
				var weave: float = 0.86 + 0.14 * sin(u * 28.0) * cos(v * 24.0)
				var shade: float = 0.72 + 0.28 * (1.0 - absf(v) / 0.28)
				var col := Color(0.76 * shade * weave, 0.60 * shade * weave, 0.36 * shade * weave, 1.0)
				# Leather tie straps at u = -0.34 and +0.34
				if absf(absf(u) - 0.34) < 0.065:
					col = Color(0.30 * shade, 0.16 * shade, 0.08 * shade, 1.0)
				# Rolled spiral end on right
				if u > 0.54:
					col = Color(0.46, 0.34, 0.20, 1.0)
				# Crisp dark border
				if absf(u) > 0.62 or absf(v) > 0.24:
					col = Color(0.14, 0.09, 0.05, 1.0)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _generate_primal_badge_icon(kind: String) -> ImageTexture:
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(64):
		for x in range(64):
			var nx: float = (float(x) - 31.5) / 28.0
			var ny: float = (float(y) - 31.5) / 28.0
			if kind == "club":
				var u: float = nx * 0.72 - ny * 0.69
				var v: float = nx * 0.69 + ny * 0.72
				var w_club: float = lerpf(0.11, 0.34, clampf((u + 0.80) / 1.55, 0.0, 1.0))
				if u > -0.78 and u < 0.76 and absf(v) < w_club:
					var sh: float = 0.72 + 0.28 * (1.0 - absf(v) / maxf(w_club, 0.05))
					var c := Color(0.46 * sh, 0.29 * sh, 0.16 * sh, 1.0)
					if u > 0.35 and (absf(v) > w_club * 0.65):
						c = Color(0.86 * sh, 0.82 * sh, 0.72 * sh, 1.0) # bone studs
					if absf(v) > w_club - 0.04 or u < -0.73 or u > 0.72:
						c = Color(0.12, 0.08, 0.05, 1.0)
					img.set_pixel(x, y, c)
			elif kind == "bait":
				var r2: float = (nx * nx) / 0.42 + (ny * ny) / 0.26
				if r2 < 1.0:
					var sh: float = 0.78 + 0.22 * (1.0 - r2)
					var c := Color(0.76 * sh, 0.16 * sh, 0.12 * sh, 1.0)
					if (nx * nx + ny * ny) < 0.045:
						c = Color(0.95, 0.90, 0.78, 1.0)
					elif r2 > 0.80:
						c = Color(0.16, 0.05, 0.04, 1.0)
					img.set_pixel(x, y, c)
			elif kind == "rhino_horn":
				var curve: float = nx + ny * ny * 0.35
				var w_h: float = lerpf(0.32, 0.04, clampf((0.65 - ny) / 1.35, 0.0, 1.0))
				if ny > -0.72 and ny < 0.68 and absf(curve) < w_h:
					var sh: float = 0.72 + 0.28 * (1.0 - absf(curve) / maxf(w_h, 0.04))
					img.set_pixel(x, y, Color(0.86 * sh, 0.82 * sh, 0.70 * sh, 1.0))
			elif kind == "predator_fang":
				var curve2: float = nx - ny * ny * 0.40
				var w_f: float = lerpf(0.24, 0.03, clampf((ny + 0.65) / 1.35, 0.0, 1.0))
				if ny > -0.68 and ny < 0.72 and absf(curve2) < w_f:
					var sh: float = 0.76 + 0.24 * (1.0 - absf(curve2) / maxf(w_f, 0.03))
					var c := Color(0.96 * sh, 0.93 * sh, 0.84 * sh, 1.0)
					if ny > 0.35:
						c = Color(0.84 * sh, 0.24 * sh, 0.18 * sh, 1.0)
					img.set_pixel(x, y, c)
			elif kind == "bear_pelt":
				var r2b: float = nx * nx * 1.15 + ny * ny * 0.95
				if r2b < 0.52:
					var fur: float = 0.85 + 0.15 * sin(nx * 24.0 + ny * 18.0)
					var c := Color(0.36 * fur, 0.22 * fur, 0.13 * fur, 1.0)
					if r2b > 0.42:
						c = Color(0.14, 0.08, 0.05, 1.0)
					img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _build_radial_wheel_ui(canvas: CanvasLayer) -> void:
	wheel_icon_textures = {
		"spear": _load_ui_tex("res://assets/ui/icon_spear.png"),
		"knife": _load_ui_tex("res://assets/ui/icon_knife.png"),
		"club": _generate_primal_badge_icon("club"),
		"torch": _load_ui_tex("res://assets/ui/icon_torch.png") if ResourceLoader.exists("res://assets/ui/icon_torch.png") else _generate_torch_icon_tex(),
		"stone": _load_ui_tex("res://assets/ui/icon_stone.png"),
		"bait": _generate_primal_badge_icon("bait"),
		"branch": _load_ui_tex("res://assets/ui/icon_branch.png"),
		"meat": _load_ui_tex("res://assets/ui/icon_meat.png"),
		"mat": _load_ui_tex("res://assets/ui/icon_mat.png") if ResourceLoader.exists("res://assets/ui/icon_mat.png") else _generate_mat_icon_tex(),
		"goat_hide": _load_ui_tex("res://assets/ui/icon_goat_hide.png"),
		"mammoth_hide": _load_ui_tex("res://assets/ui/icon_mammoth_hide.png"),
		"elder_mammoth_hide": _load_ui_tex("res://assets/ui/icon_elder_mammoth_hide.png"),
		"mammoth_tusk": _load_ui_tex("res://assets/ui/icon_mammoth_tusk.png"),
		"rhino_horn": _generate_primal_badge_icon("rhino_horn"),
		"predator_fang": _generate_primal_badge_icon("predator_fang"),
		"bear_pelt": _generate_primal_badge_icon("bear_pelt"),
		"pouch": _load_ui_tex("res://assets/ui/icon_pouch.png"),
		"armor_mammoth": _load_ui_tex("res://assets/ui/icon_armor_mammoth.png"),
		"armor_elder": _load_ui_tex("res://assets/ui/icon_armor_elder.png"),
	}
	wheel_slot_bg_tex = _load_ui_tex("res://assets/ui/wheel_slot_bg.png")
	wheel_select_bg_tex = _load_ui_tex("res://assets/ui/wheel_select_bg.png")
	wheel_banner_bg_tex = _load_ui_tex("res://assets/ui/wheel_banner_bg.png")

	wheel_root = Control.new()
	wheel_root.name = "RadialInventoryWheel"
	wheel_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	wheel_root.mouse_filter = Control.MOUSE_FILTER_STOP
	wheel_root.visible = false
	wheel_root.gui_input.connect(_on_wheel_gui_input)
	canvas.add_child(wheel_root)

	# Deeper smoky backdrop dim so world grass/bushes never clutter crisp Special Elite text & icons
	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.04, 0.03, 0.02, 0.64)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wheel_root.add_child(dim)

	# Center anchor container so the wheel always sits dead-center at any aspect ratio
	var hub := Control.new()
	hub.name = "WheelHub"
	hub.set_anchors_preset(Control.PRESET_CENTER)
	hub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wheel_root.add_child(hub)

	# Center distressed brush banner with uppercase selected item name
	var banner := TextureRect.new()
	banner.texture = wheel_banner_bg_tex
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.stretch_mode = TextureRect.STRETCH_SCALE
	banner.position = Vector2(-175, -24)
	banner.size = Vector2(350, 48)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hub.add_child(banner)

	wheel_banner_label = Label.new()
	wheel_banner_label.text = "STONE SPEAR"
	wheel_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wheel_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wheel_banner_label.position = Vector2(-170, -22)
	wheel_banner_label.size = Vector2(340, 44)
	_style_crisp_text(wheel_banner_label, 24, Color(1.0, 0.98, 0.94), 4)
	wheel_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hub.add_child(wheel_banner_label)

	# Build 9 radial slots orbiting center (clean spacing!)
	const RADIUS := 192.0
	const SLOT_SZ := 96.0
	wheel_slot_nodes.clear()
	for idx in range(WHEEL_ITEMS.size()):
		var spec: Dictionary = WHEEL_ITEMS[idx]
		var ang: float = deg_to_rad(float(spec["angle_deg"]))
		var slot_center := Vector2(cos(ang) * RADIUS, sin(ang) * RADIUS)

		var slot := Control.new()
		slot.position = slot_center - Vector2(SLOT_SZ * 0.5, SLOT_SZ * 0.5)
		slot.size = Vector2(SLOT_SZ, SLOT_SZ)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hub.add_child(slot)

		# Smoky dark brush circle (unselected) or warm ochre handprint splatter (selected!)
		var bg := TextureRect.new()
		bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		bg.texture = wheel_slot_bg_tex
		bg.position = Vector2(-14, -14)
		bg.size = Vector2(SLOT_SZ + 28, SLOT_SZ + 28)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(bg)

		var icon := TextureRect.new()
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = wheel_icon_textures.get(String(spec["id"]), null)
		icon.position = Vector2(14, 10)
		icon.size = Vector2(SLOT_SZ - 28, SLOT_SZ - 32)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(icon)

		# Pure borderless outlined cur/max counter floating cleanly at bottom of brush slot (no box!)
		var badge := Control.new()
		badge.position = Vector2(SLOT_SZ * 0.5 - 38, SLOT_SZ - 30)
		badge.size = Vector2(76, 30)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(badge)

		var cnt_lbl := Label.new()
		cnt_lbl.text = "0"
		cnt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cnt_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cnt_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
		_style_crisp_text(cnt_lbl, 17, Color(1.0, 0.98, 0.92), 4)
		cnt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(cnt_lbl)

		wheel_slot_nodes.append({
			"id": String(spec["id"]),
			"slot": slot,
			"bg": bg,
			"icon": icon,
			"badge": badge,
			"count_lbl": cnt_lbl,
			"center_rel": slot_center,
		})

	# Floating left-side borderless HUNTER GEAR column (zero rectangular boxes!)
	var gear_panel := VBoxContainer.new()
	gear_panel.name = "HunterGearPanel"
	gear_panel.position = Vector2(-628, -328)
	gear_panel.custom_minimum_size = Vector2(416, 0)
	gear_panel.add_theme_constant_override("separation", 7)
	gear_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	hub.add_child(gear_panel)

	var empty_gear_sb := StyleBoxEmpty.new()

	var gear_hdr := Label.new()
	gear_hdr.text = "HUNTER GEAR & WEAPON FORGE"
	_style_crisp_text(gear_hdr, 20, Color(1.0, 0.92, 0.58), 4)
	gear_hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_panel.add_child(gear_hdr)

	# Compact 2-column grid of all 7 hunting materials with live counts
	var mat_grid := GridContainer.new()
	mat_grid.columns = 2
	mat_grid.add_theme_constant_override("h_separation", 14)
	mat_grid.add_theme_constant_override("v_separation", 4)
	mat_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_panel.add_child(mat_grid)
	gear_mat_labels.clear()
	var mat_defs := [
		["goat_hide", "GOAT HIDE"],
		["mammoth_hide", "MAMMOTH HIDE"],
		["elder_mammoth_hide", "ELDER HIDE"],
		["mammoth_tusk", "TUSK"],
		["rhino_horn", "RHINO HORN"],
		["predator_fang", "FANG"],
		["bear_pelt", "BEAR PELT"],
	]
	for md in mat_defs:
		var mid: String = String(md[0])
		var m_lbl_txt: String = String(md[1])
		var mh := HBoxContainer.new()
		mh.add_theme_constant_override("separation", 6)
		mh.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mic := TextureRect.new()
		mic.texture = wheel_icon_textures.get(mid, null)
		mic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mic.custom_minimum_size = Vector2(30, 30)
		mic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mh.add_child(mic)
		var mlbl := Label.new()
		mlbl.text = "%s: 0" % m_lbl_txt
		_style_crisp_text(mlbl, 13, Color(0.86, 0.82, 0.76), 3)
		mlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mh.add_child(mlbl)
		mat_grid.add_child(mh)
		gear_mat_labels[mid] = mlbl

	# Helper to build borderless icon + flat button + description row
	var make_gear_row := func(icon_key: String, btn_text: String, cb: Callable) -> Dictionary:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		var ic := TextureRect.new()
		ic.texture = wheel_icon_textures.get(icon_key, null)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(46, 46)
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		vb.mouse_filter = Control.MOUSE_FILTER_PASS
		var btn := Button.new()
		btn.text = btn_text
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.mouse_filter = Control.MOUSE_FILTER_STOP
		_style_crisp_text(btn, 18, Color(1.0, 0.90, 0.50), 4)
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.80))
		btn.add_theme_color_override("font_disabled_color", Color(0.90, 0.87, 0.80, 0.94))
		btn.add_theme_stylebox_override("normal", empty_gear_sb)
		btn.add_theme_stylebox_override("hover", empty_gear_sb)
		btn.add_theme_stylebox_override("pressed", empty_gear_sb)
		btn.add_theme_stylebox_override("disabled", empty_gear_sb)
		btn.add_theme_stylebox_override("focus", empty_gear_sb)
		btn.pressed.connect(cb)
		vb.add_child(btn)
		var desc := Label.new()
		_style_crisp_text(desc, 14, Color(0.94, 0.90, 0.82), 3)
		desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(desc)
		row.add_child(vb)
		gear_panel.add_child(row)
		return {"btn": btn, "desc": desc}

	var pouch_row: Dictionary = make_gear_row.call("pouch", "UPGRADE POUCH  LV.0 -> 1", _on_gear_upgrade_pouch_pressed)
	gear_pouch_btn = pouch_row["btn"]
	gear_pouch_desc = pouch_row["desc"]

	var a1_row: Dictionary = make_gear_row.call("armor_mammoth", "MAMMOTH ARMOR  +30", _on_gear_craft_armor_pressed.bind("armor_mammoth"))
	gear_armor1_btn = a1_row["btn"]
	gear_armor1_desc = a1_row["desc"]

	var a2_row: Dictionary = make_gear_row.call("armor_elder", "ELDER TUSK ARMOR  +60", _on_gear_craft_armor_pressed.bind("armor_elder"))
	gear_armor2_btn = a2_row["btn"]
	gear_armor2_desc = a2_row["desc"]

	gear_wupg_rows.clear()
	gear_wupg_rows["fang_knife"] = make_gear_row.call("predator_fang", "FORGE FANG KNIFE", _on_gear_weapon_upgrade_pressed.bind("fang_knife"))
	gear_wupg_rows["horned_spear"] = make_gear_row.call("rhino_horn", "FORGE HORNED SPEAR", _on_gear_weapon_upgrade_pressed.bind("horned_spear"))
	gear_wupg_rows["heavy_club"] = make_gear_row.call("club", "CRAFT HEAVY CLUB", _on_gear_weapon_upgrade_pressed.bind("heavy_club"))

	gear_armor_status = Label.new()
	gear_armor_status.text = "ARMOR SHIELD: 0 / 0"
	_style_crisp_text(gear_armor_status, 16, Color(0.88, 0.85, 0.78), 3)
	gear_armor_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gear_panel.add_child(gear_armor_status)

	# Floating top-right borderless Craft / Action cluster (zero rectangular boxes!)
	wheel_craft_panel = VBoxContainer.new()
	wheel_craft_panel.position = Vector2(268, -226)
	wheel_craft_panel.add_theme_constant_override("separation", 6)
	wheel_craft_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	hub.add_child(wheel_craft_panel)

	wheel_craft_btn = Button.new()
	wheel_craft_btn.text = "E OR RMB  CRAFT"
	wheel_craft_btn.flat = true
	wheel_craft_btn.focus_mode = Control.FOCUS_NONE
	wheel_craft_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_crisp_text(wheel_craft_btn, 19, Color(1.0, 0.90, 0.52), 4)
	wheel_craft_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.98, 0.80))
	wheel_craft_btn.add_theme_color_override("font_disabled_color", Color(0.86, 0.80, 0.74, 0.92))
	var empty_craft_sb := StyleBoxEmpty.new()
	wheel_craft_btn.add_theme_stylebox_override("normal", empty_craft_sb)
	wheel_craft_btn.add_theme_stylebox_override("hover", empty_craft_sb)
	wheel_craft_btn.add_theme_stylebox_override("pressed", empty_craft_sb)
	wheel_craft_btn.add_theme_stylebox_override("disabled", empty_craft_sb)
	wheel_craft_btn.add_theme_stylebox_override("focus", empty_craft_sb)
	wheel_craft_btn.pressed.connect(_on_wheel_craft_button_pressed)
	wheel_craft_panel.add_child(wheel_craft_btn)

	wheel_req_box = VBoxContainer.new()
	wheel_req_box.add_theme_constant_override("separation", 4)
	wheel_req_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wheel_craft_panel.add_child(wheel_req_box)

	wheel_hint_label = Label.new()
	wheel_hint_label.text = "LMB EQUIP   ·   E OR RMB CRAFT   ·   TAB CLOSE"
	wheel_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	wheel_hint_label.position = Vector2(-300, 248)
	wheel_hint_label.size = Vector2(600, 28)
	_style_crisp_text(wheel_hint_label, 16, Color(0.98, 0.95, 0.88, 0.96), 3)
	wheel_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hub.add_child(wheel_hint_label)


func toggle_inventory_wheel(force_state: int = -1) -> void:
	if wheel_root == null or player == null:
		return
	var target_open: bool = (not wheel_open) if force_state == -1 else (force_state == 1)
	if target_open and (bool(player.get("is_skinning")) or bool(player.get("is_dead"))):
		return
	wheel_open = target_open
	wheel_root.visible = wheel_open
	player.set("is_wheel_open", wheel_open)
	AudioManager.play_sfx_2d("ui/ui_wheel_open", -3.0, 0.06, 0.08)
	if wheel_open:
		player.set("is_aiming", false)
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		Engine.time_scale = 0.22
		if crosshair_root != null:
			crosshair_root.visible = false
		_refresh_radial_wheel()
	else:
		Engine.time_scale = 1.0
		if crosshair_root != null:
			crosshair_root.visible = true
		if bool(player.get("mouse_locked")):
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _refresh_radial_wheel() -> void:
	if player == null or wheel_root == null:
		return
	for i in range(wheel_slot_nodes.size()):
		var sn: Dictionary = wheel_slot_nodes[i]
		var id: String = String(sn["id"])
		var cnt: int = 0
		var max_cnt: int = 1
		if id == "club":
			cnt = 1 if bool(player.get("has_heavy_club")) else 0
			max_cnt = 1
		elif id == "bait":
			cnt = int(player.call("get_item_count", "meat"))
			max_cnt = int(player.call("get_item_max", "meat"))
		else:
			cnt = int(player.call("get_item_count", id))
			max_cnt = int(player.call("get_item_max", id))
		var cnt_lbl := sn["count_lbl"] as Label
		if id == "mat" or id == "club":
			cnt_lbl.text = "READY" if cnt > 0 else "LOCKED"
			cnt_lbl.add_theme_color_override("font_color", Color(0.68, 0.98, 0.60) if cnt > 0 else Color(0.76, 0.62, 0.56))
		else:
			cnt_lbl.text = "%d/%d" % [cnt, max_cnt]
			cnt_lbl.add_theme_color_override("font_color", Color(1.0, 0.84, 0.40) if cnt >= max_cnt else Color(1.0, 0.98, 0.90))
		var is_sel: bool = (i == wheel_selected_idx)
		var bg := sn["bg"] as TextureRect
		bg.texture = wheel_select_bg_tex if is_sel else wheel_slot_bg_tex
		var slot := sn["slot"] as Control
		slot.scale = Vector2(1.12, 1.12) if is_sel else Vector2(1.0, 1.0)
		var icon := sn["icon"] as TextureRect
		icon.modulate = Color(1.0, 1.0, 1.0, 1.0) if (cnt > 0 or is_sel) else Color(0.62, 0.60, 0.56, 0.78)

	var sel_spec: Dictionary = WHEEL_ITEMS[wheel_selected_idx]
	var sel_id: String = String(sel_spec["id"])
	wheel_banner_label.text = String(sel_spec["name"])

	# Rebuild crisp ingredient list on top-right beside the wheel!
	for ch in wheel_req_box.get_children():
		ch.queue_free()

	var rec: Dictionary = sel_spec["recipe"]
	if not rec.is_empty():
		var is_full: bool = bool(player.call("is_item_full", sel_id))
		var can_make: bool = bool(player.call("can_craft", sel_id))
		wheel_craft_panel.visible = true
		if is_full:
			wheel_craft_btn.text = "FULL %d/%d — UPGRADE POUCH" % [int(player.call("get_item_count", sel_id)), int(player.call("get_item_max", sel_id))]
			wheel_craft_btn.disabled = true
			wheel_craft_btn.modulate = Color(0.95, 0.74, 0.44, 0.90)
		else:
			wheel_craft_btn.text = "E OR RMB  CRAFT"
			wheel_craft_btn.disabled = not can_make
			wheel_craft_btn.modulate = Color(1.0, 1.0, 1.0, 1.0) if can_make else Color(0.75, 0.62, 0.58, 0.85)
		for req_id in rec.keys():
			var need: int = int(rec[req_id])
			var have: int = int(player.call("get_item_count", String(req_id)))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var r_ic := TextureRect.new()
			r_ic.texture = wheel_icon_textures.get(String(req_id), null)
			r_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			r_ic.custom_minimum_size = Vector2(36, 36)
			row.add_child(r_ic)
			var r_lbl := Label.new()
			r_lbl.text = "%s\n%d / %d" % [String(ITEM_NAMES.get(String(req_id), req_id)).to_upper(), have, need]
			_style_crisp_text(r_lbl, 15, Color(0.56, 1.0, 0.52) if have >= need else Color(1.0, 0.62, 0.48), 3)
			row.add_child(r_lbl)
			wheel_req_box.add_child(row)
	elif sel_id == "meat":
		var meat_c: int = int(player.call("get_item_count", "meat"))
		wheel_craft_panel.visible = true
		wheel_craft_btn.text = "EAT MEAT  +40 HP"
		wheel_craft_btn.disabled = meat_c <= 0
		wheel_craft_btn.modulate = Color(1.0, 1.0, 1.0, 1.0) if meat_c > 0 else Color(0.75, 0.62, 0.58, 0.85)
	elif sel_id == "mat":
		var is_night_now: bool = (time_of_day >= 18.5 or time_of_day < 6.0)
		wheel_craft_panel.visible = true
		wheel_craft_btn.text = "SLEEP UNTIL DAWN (+WELL-RESTED)" if is_night_now else "POWER NAP (+WELL-RESTED)"
		wheel_craft_btn.disabled = false
		wheel_craft_btn.modulate = Color(1.0, 1.0, 1.0, 1.0)
	elif sel_id == "bait":
		var m_c: int = int(player.call("get_item_count", "meat"))
		wheel_craft_panel.visible = true
		wheel_craft_btn.text = "EQUIP MEAT BAIT (USES 1 MEAT)"
		wheel_craft_btn.disabled = m_c <= 0
		wheel_craft_btn.modulate = Color(1.0, 1.0, 1.0, 1.0) if m_c > 0 else Color(0.75, 0.62, 0.58, 0.85)
	elif sel_id == "club":
		var has_c: bool = bool(player.get("has_heavy_club"))
		wheel_craft_panel.visible = true
		wheel_craft_btn.text = "EQUIP HEAVY CLUB (KEY 5)" if has_c else "CRAFT ON LEFT (2 BEAR PELT)"
		wheel_craft_btn.disabled = not has_c
		wheel_craft_btn.modulate = Color(1.0, 1.0, 1.0, 1.0) if has_c else Color(0.75, 0.62, 0.58, 0.85)
	else:
		wheel_craft_panel.visible = false

	# Refresh left-side Hunter Gear panel (materials, Pouch Upgrade, Armor & Weapon Forge)
	var mat_titles := {
		"goat_hide": "GOAT HIDE",
		"mammoth_hide": "MAMMOTH HIDE",
		"elder_mammoth_hide": "ELDER HIDE",
		"mammoth_tusk": "TUSK",
		"rhino_horn": "RHINO HORN",
		"predator_fang": "FANG",
		"bear_pelt": "BEAR PELT",
	}
	for mid in mat_titles.keys():
		if gear_mat_labels.has(mid):
			var mc: int = int(player.call("get_item_count", mid))
			var ml := gear_mat_labels[mid] as Label
			ml.text = "%s: %d" % [String(mat_titles[mid]), mc]
			ml.add_theme_color_override("font_color", Color(0.98, 0.96, 0.90) if mc > 0 else Color(0.82, 0.78, 0.72))

	if gear_pouch_btn != null and gear_pouch_desc != null:
		var plv: int = int(player.get("pouch_level"))
		var pmax: int = 3
		if plv >= pmax:
			gear_pouch_btn.text = "POUCH MAX  LV.%d" % plv
			gear_pouch_btn.disabled = true
			gear_pouch_desc.text = "SPR %d · STN %d · KNF %d · MT %d" % [
				int(player.call("get_item_max", "spear")),
				int(player.call("get_item_max", "stone")),
				int(player.call("get_item_max", "knife")),
				int(player.call("get_item_max", "meat")),
			]
			gear_pouch_desc.add_theme_color_override("font_color", Color(1.0, 0.90, 0.56))
		else:
			var cost: int = int(player.call("get_next_pouch_cost"))
			var have_gh: int = int(player.call("get_item_count", "goat_hide"))
			var ok_p: bool = bool(player.call("can_upgrade_pouch"))
			gear_pouch_btn.text = "UPGRADE POUCH  LV.%d -> %d" % [plv, plv + 1]
			gear_pouch_btn.disabled = not ok_p
			var next_caps := {"spear": [3, 5, 7, 9][plv + 1], "stone": [7, 11, 15, 20][plv + 1], "knife": [5, 8, 11, 14][plv + 1], "meat": [7, 11, 15, 20][plv + 1]}
			gear_pouch_desc.text = "%d/%d GOAT HIDE\nNEXT: SPR %d · STN %d · KNF %d · MT %d" % [
				have_gh, cost, next_caps["spear"], next_caps["stone"], next_caps["knife"], next_caps["meat"]
			]
			gear_pouch_desc.add_theme_color_override("font_color", Color(0.56, 1.0, 0.52) if ok_p else Color(1.0, 0.72, 0.56))

	if gear_armor1_btn != null and gear_armor1_desc != null:
		var have_mh: int = int(player.call("get_item_count", "mammoth_hide"))
		var ok_a1: bool = bool(player.call("can_craft_armor", "armor_mammoth"))
		var cur_a: float = float(player.get("player_armor"))
		gear_armor1_btn.disabled = not ok_a1
		gear_armor1_btn.text = "MAMMOTH ARMOR  +30" if cur_a < 29.9 else "MAMMOTH ARMOR  ACTIVE"
		gear_armor1_desc.text = "%d/2 MAMMOTH HIDE · +30 SHIELD" % have_mh
		gear_armor1_desc.add_theme_color_override("font_color", Color(0.56, 1.0, 0.52) if ok_a1 else (Color(1.0, 0.88, 0.52) if cur_a >= 29.9 else Color(1.0, 0.72, 0.56)))

	if gear_armor2_btn != null and gear_armor2_desc != null:
		var have_eh: int = int(player.call("get_item_count", "elder_mammoth_hide"))
		var have_tk: int = int(player.call("get_item_count", "mammoth_tusk"))
		var ok_a2: bool = bool(player.call("can_craft_armor", "armor_elder"))
		var cur_a2: float = float(player.get("player_armor"))
		gear_armor2_btn.disabled = not ok_a2
		gear_armor2_btn.text = "ELDER TUSK ARMOR  +60" if cur_a2 < 59.9 else "ELDER TUSK ARMOR  ACTIVE"
		gear_armor2_desc.text = "%d/1 ELDER HIDE · %d/2 TUSK · +60 SHIELD" % [have_eh, have_tk]
		gear_armor2_desc.add_theme_color_override("font_color", Color(0.56, 1.0, 0.52) if ok_a2 else (Color(0.86, 0.96, 1.0) if cur_a2 >= 59.9 else Color(1.0, 0.72, 0.56)))

	if gear_wupg_rows.has("fang_knife"):
		var fk_r: Dictionary = gear_wupg_rows["fang_knife"]
		var fk_owned: bool = int(player.get("knife_tier")) >= 1
		var fk_ok: bool = bool(player.call("can_craft_weapon_upgrade", "fang_knife"))
		(fk_r["btn"] as Button).disabled = not fk_ok
		(fk_r["btn"] as Button).text = "FANG KNIFE  FORGED" if fk_owned else "FORGE FANG KNIFE"
		(fk_r["desc"] as Label).text = "+25% DMG · TAKEDOWN +20 HP" if fk_owned else "%d/2 FANG · %d/2 STONE" % [int(player.call("get_item_count", "predator_fang")), int(player.call("get_item_count", "stone"))]
		(fk_r["desc"] as Label).add_theme_color_override("font_color", Color(0.56, 1.0, 0.52) if fk_ok else (Color(1.0, 0.88, 0.52) if fk_owned else Color(1.0, 0.72, 0.56)))
	if gear_wupg_rows.has("horned_spear"):
		var hs_r: Dictionary = gear_wupg_rows["horned_spear"]
		var hs_owned: bool = int(player.get("spear_tier")) >= 1
		var hs_ok: bool = bool(player.call("can_craft_weapon_upgrade", "horned_spear"))
		(hs_r["btn"] as Button).disabled = not hs_ok
		(hs_r["btn"] as Button).text = "HORNED SPEAR  FORGED" if hs_owned else "FORGE HORNED SPEAR"
		(hs_r["desc"] as Label).text = "+35% DMG · PIERCES BOSS ARMOR" if hs_owned else "%d/2 RHINO HORN · %d/2 WOOD" % [int(player.call("get_item_count", "rhino_horn")), int(player.call("get_item_count", "branch"))]
		(hs_r["desc"] as Label).add_theme_color_override("font_color", Color(0.56, 1.0, 0.52) if hs_ok else (Color(0.84, 0.96, 1.0) if hs_owned else Color(1.0, 0.72, 0.56)))
	if gear_wupg_rows.has("heavy_club"):
		var hc_r: Dictionary = gear_wupg_rows["heavy_club"]
		var hc_owned: bool = bool(player.get("has_heavy_club"))
		var hc_ok: bool = bool(player.call("can_craft_weapon_upgrade", "heavy_club"))
		(hc_r["btn"] as Button).disabled = not hc_ok
		(hc_r["btn"] as Button).text = "HEAVY CLUB  READY (KEY 5)" if hc_owned else "CRAFT HEAVY CLUB"
		(hc_r["desc"] as Label).text = "HEAVY STAGGER & ARMOR BREAKER" if hc_owned else "%d/2 BEAR PELT · %d/2 WOOD" % [int(player.call("get_item_count", "bear_pelt")), int(player.call("get_item_count", "branch"))]
		(hc_r["desc"] as Label).add_theme_color_override("font_color", Color(0.56, 1.0, 0.52) if hc_ok else (Color(1.0, 0.84, 0.46) if hc_owned else Color(1.0, 0.72, 0.56)))

	if gear_armor_status != null:
		var ca: float = float(player.get("player_armor"))
		var ma: float = float(player.get("player_max_armor"))
		var atier: int = int(player.get("armor_tier"))
		if ca > 0.1:
			var a_lbl: String = "ELDER TUSK" if atier >= 2 else "MAMMOTH HIDE"
			gear_armor_status.text = "ARMOR SHIELD: %.0f / %.0f · %s" % [ca, ma, a_lbl]
			gear_armor_status.add_theme_color_override("font_color", Color(0.86, 0.96, 1.0) if atier >= 2 else Color(1.0, 0.84, 0.46))
		else:
			gear_armor_status.text = "ARMOR SHIELD: 0 / 0"
			gear_armor_status.add_theme_color_override("font_color", Color(0.88, 0.85, 0.78))


func _on_wheel_craft_button_pressed() -> void:
	_trigger_wheel_secondary_action()


func _on_gear_upgrade_pouch_pressed() -> void:
	if player == null:
		return
	player.call("upgrade_pouch")
	_refresh_radial_wheel()


func _on_gear_craft_armor_pressed(armor_id: String) -> void:
	if player == null:
		return
	player.call("craft_armor", armor_id)
	_refresh_radial_wheel()


func _on_gear_weapon_upgrade_pressed(upg_id: String) -> void:
	if player == null:
		return
	player.call("craft_weapon_upgrade", upg_id)
	_refresh_radial_wheel()


func use_sleeping_mat() -> bool:
	if player == null or bool(player.get("is_dead")):
		return false
	if bool(player.get("is_swimming")):
		show_toast("MOVE TO DRY LAND TO SLEEP", Color(1.0, 0.62, 0.34))
		return false
	if game_flow != null and int(game_flow.get("threat_state")) == 2:
		show_toast("CANNOT SLEEP DURING COMBAT", Color(1.0, 0.38, 0.28))
		return false
	var is_night_now: bool = (time_of_day >= 18.5 or time_of_day < 6.0)
	if not is_night_now:
		# Daytime Power Nap: unroll mat anywhere out of combat for 4-min WELL-RESTED buff!
		toggle_inventory_wheel(0)
		return bool(player.call("try_power_nap"))

	# Sleep through the night -> bright dawn + full HP + WELL-RESTED buff + Regional Dawn Respawn!
	toggle_inventory_wheel(0)
	time_of_day = 7.0
	cur_night_factor = 0.0
	player.set("player_hp", float(player.get("player_max_hp")))
	player.set("well_rested_timer", 240.0)
	if sleep_fade_rect != null:
		sleep_fade_rect.visible = true
		sleep_fade_rect.color = Color(0.02, 0.02, 0.03, 0.96)
		sleep_fade_timer = 1.05
	if wildlife_director != null and wildlife_director.has_method("reset_player_hostility"):
		wildlife_director.call("reset_player_hostility")
	var revived: int = 0
	if game_flow != null:
		game_flow.set("prev_time_of_day", 7.0)
		game_flow.set("power_naps_count", int(game_flow.get("power_naps_count")) + 1)
		if game_flow.has_method("on_dawn_respawn"):
			revived = int(game_flow.call("on_dawn_respawn", player.global_position, 215.0, false))
	if revived > 0:
		show_toast("DAWN — WELL-RESTED (4:00) & VALLEY REPOPULATED", Color(1.0, 0.90, 0.52))
	else:
		show_toast("DAWN — FULL HEALTH & WELL-RESTED (4:00)", Color(1.0, 0.90, 0.52))
	return true


func _trigger_wheel_primary_action() -> void:
	if player == null:
		return
	var spec: Dictionary = WHEEL_ITEMS[wheel_selected_idx]
	var id: String = String(spec["id"])
	if id == "meat":
		player.call("eat_meat")
		_refresh_radial_wheel()
		return
	if id == "mat":
		use_sleeping_mat()
		return
	var wmode: int = int(spec["weapon_mode"])
	if wmode >= 0:
		player.call("_equip_weapon", wmode)
		toggle_inventory_wheel(0)


func _trigger_wheel_secondary_action() -> void:
	if player == null:
		return
	var spec: Dictionary = WHEEL_ITEMS[wheel_selected_idx]
	var id: String = String(spec["id"])
	if id == "meat":
		player.call("eat_meat")
	elif id == "mat":
		use_sleeping_mat()
		return
	elif id == "bait" or id == "club":
		var wm_s: int = int(spec["weapon_mode"])
		if wm_s >= 0:
			player.call("_equip_weapon", wm_s)
			toggle_inventory_wheel(0)
		return
	elif not (spec["recipe"] as Dictionary).is_empty():
		player.call("craft_item", id)
	_refresh_radial_wheel()


func _on_wheel_gui_input(event: InputEvent) -> void:
	if not wheel_open:
		return
	if event is InputEventMouseMotion:
		var vp_center: Vector2 = get_viewport().get_visible_rect().size * 0.5
		var rel: Vector2 = (event as InputEventMouseMotion).position - vp_center
		if rel.length() > 38.0:
			var best_i: int = wheel_selected_idx
			var best_d2: float = INF
			for i in range(wheel_slot_nodes.size()):
				var c: Vector2 = wheel_slot_nodes[i]["center_rel"]
				var d2: float = rel.distance_squared_to(c)
				if d2 < best_d2:
					best_d2 = d2
					best_i = i
			if best_i != wheel_selected_idx:
				wheel_selected_idx = best_i
				AudioManager.play_sfx_2d("ui/ui_wheel_tick", -6.0, 0.05, 0.04)
				_refresh_radial_wheel()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_trigger_wheel_primary_action()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_trigger_wheel_secondary_action()


# ==============================================================================
# COLLECTIBLE STONE & BRANCH PICKUPS ACROSS THE 1 KM MAP
# ==============================================================================

func _ensure_pickup_glint_resources() -> void:
	if pickup_glint_mesh != null:
		return
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	qm.custom_aabb = AABB(Vector3(-0.7, -0.4, -0.7), Vector3(1.4, 1.6, 1.4))
	pickup_glint_mesh = qm

	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled, fog_disabled;

uniform vec3 glint_color : source_color = vec3(1.0, 0.94, 0.72);
uniform float glint_scale = 0.30;
uniform float height_offset = 0.34;
uniform float bob_amp = 0.048;

varying float v_phase;

void vertex() {
	vec3 world_origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	v_phase = fract(sin(dot(world_origin.xz, vec2(12.9898, 78.233))) * 43758.5453) * 6.28318;
	float bob = sin(TIME * 2.6 + v_phase) * bob_amp;
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	vec3 wpos = world_origin + vec3(0.0, height_offset + bob, 0.0) + (cam_right * VERTEX.x + cam_up * VERTEX.y) * glint_scale;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wpos, 1.0);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float core = exp(-r * r * 14.0);
	float ray_h = exp(-abs(p.y) * 15.0) * exp(-abs(p.x) * 3.2);
	float ray_v = exp(-abs(p.x) * 15.0) * exp(-abs(p.y) * 3.2);
	float ring = exp(-pow((r - 0.42) * 9.0, 2.0)) * 0.22;
	float star = clamp(core * 1.18 + (ray_h + ray_v) * 0.80 + ring, 0.0, 1.0);
	float mask = smoothstep(1.0, 0.22, r);
	float pulse = 0.52 + 0.48 * pow(0.5 + 0.5 * sin(TIME * 3.1 + v_phase), 1.5);
	float intensity = star * mask * pulse;
	ALBEDO = glint_color * intensity * 1.50;
	ALPHA = clamp(intensity, 0.0, 1.0);
}
"""
	pickup_glint_mat_stone = ShaderMaterial.new()
	pickup_glint_mat_stone.shader = sh
	pickup_glint_mat_stone.set_shader_parameter("glint_color", Vector3(0.95, 0.98, 1.0))
	pickup_glint_mat_stone.set_shader_parameter("glint_scale", 0.30)
	pickup_glint_mat_stone.set_shader_parameter("height_offset", 0.34)

	pickup_glint_mat_branch = ShaderMaterial.new()
	pickup_glint_mat_branch.shader = sh
	pickup_glint_mat_branch.set_shader_parameter("glint_color", Vector3(1.0, 0.88, 0.54))
	pickup_glint_mat_branch.set_shader_parameter("glint_scale", 0.32)
	pickup_glint_mat_branch.set_shader_parameter("height_offset", 0.36)


func _attach_pickup_signifier(parent_node: Node3D, item_id: String) -> void:
	if OS.has_feature("web"):
		# Skip 252 blend_add exp() glint shaders on Chrome iGPU (pickups stay visible + on minimap!)
		return
	if parent_node == null or not is_instance_valid(parent_node):
		return
	if parent_node.get_node_or_null("PickupGlint") != null:
		return
	_ensure_pickup_glint_resources()
	var glint := MeshInstance3D.new()
	glint.name = "PickupGlint"
	glint.mesh = pickup_glint_mesh
	glint.material_override = pickup_glint_mat_branch if item_id == "branch" else pickup_glint_mat_stone
	glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glint.visibility_range_end = 40.0
	glint.visibility_range_end_margin = 6.0
	parent_node.add_child(glint)


func _register_existing_loot_node(mi: MeshInstance3D) -> void:
	var mname: String = String(mi.name)
	var is_branch: bool = ("Branch" in mname)
	var item_id: String = "branch" if is_branch else "stone"
	_attach_pickup_signifier(mi, item_id)
	world_pickups.append({
		"node": mi,
		"item_id": item_id,
		"label": "Wood" if is_branch else "Stone",
		"pos": mi.global_position,
		"dynamic": false,
	})


func spawn_nearby_pickup(item_id: String, pos: Vector3) -> void:
	if pickup_root_node == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_place_pickup(pickup_root_node, pickup_rock_ps, pickup_branch_ps, item_id, pos, rng)


func _spawn_world_pickups() -> void:
	var rock_ps := load("res://assets/props/loot_rock.glb") as PackedScene if ResourceLoader.exists("res://assets/props/loot_rock.glb") else null
	var branch_ps := load("res://assets/props/loot_branch.glb") as PackedScene if ResourceLoader.exists("res://assets/props/loot_branch.glb") else null
	if rock_ps == null and branch_ps == null:
		return

	var pickup_root := Node3D.new()
	pickup_root.name = "WorldPickups"
	add_child(pickup_root)
	pickup_root_node = pickup_root
	pickup_rock_ps = rock_ps
	pickup_branch_ps = branch_ps

	# 1. Guaranteed visible starter cluster along the Mountain Cave descent trail -> foothill goats!
	var fwd_p: Vector2 = SPAWN_FWD_XZ.normalized()
	var right_p := Vector2(-fwd_p.y, fwd_p.x)
	var starter := []
	for k in range(12):
		var dist_p: float = 18.0 + float(k) * 3.6
		var side_p: float = (1.6 if (k % 2 == 0) else -1.8) * (1.0 + 0.4 * sin(float(k)))
		var p_item: String = "stone" if (k % 2 == 0) else "branch"
		starter.append([p_item, Vector2(SPAWN_X, SPAWN_Z) + fwd_p * dist_p + right_p * side_p])
	# Also keep a small cluster in Oros Village square
	starter.append_array([
		["stone",  Vector2(108.5, 92.5)],
		["branch", Vector2(111.8, 91.2)],
		["stone",  Vector2(106.2, 94.0)],
		["branch", Vector2(114.0, 93.8)],
	])
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242
	for st in starter:
		var item_id: String = st[0]
		var p2: Vector2 = st[1]
		var gy: float = _ground_height_at(p2.x, p2.y, spawn_cave_y if p2.x < 0.0 else 27.5)
		_place_pickup(pickup_root, rock_ps, branch_ps, item_id, Vector3(p2.x, gy, p2.y), rng)

	# 2. Scatter stones & branches organically across the playable 1km valley (lighter count on WebGL!)
	var target_pickups: int = 90 if OS.has_feature("web") else 210
	var placed: int = 0
	var attempts: int = 0
	while placed < target_pickups and attempts < 900:
		attempts += 1
		var rx: float = rng.randf_range(-430.0, 430.0)
		var rz: float = rng.randf_range(-430.0, 430.0)
		var winfo: Dictionary = get_water_info(Vector3(rx, 0.0, rz))
		if float(winfo["y"]) > -900.0:
			continue
		var gy: float = _ground_height_at(rx, rz, -100.0)
		if gy < 10.4 or gy > 72.0:
			continue
		var iid: String = "branch" if (placed % 2 == 0) else "stone"
		_place_pickup(pickup_root, rock_ps, branch_ps, iid, Vector3(rx, gy, rz), rng)
		placed += 1
	print("WORLD PICKUPS READY: total=", world_pickups.size())


func _place_pickup(parent: Node3D, rock_ps: PackedScene, branch_ps: PackedScene, item_id: String, pos: Vector3, rng: RandomNumberGenerator) -> void:
	var ps: PackedScene = branch_ps if item_id == "branch" else rock_ps
	if ps == null:
		return
	var inst := ps.instantiate() as Node3D
	inst.name = "Pickup_%s_%d" % [item_id, world_pickups.size()]
	inst.position = pos + Vector3(0.0, 0.04 if item_id == "stone" else 0.05, 0.0)
	inst.rotation_degrees = Vector3(
		rng.randf_range(-4.0, 4.0),
		rng.randf_range(0.0, 360.0),
		rng.randf_range(-4.0, 4.0)
	)
	var scl: float = rng.randf_range(0.58, 0.76) if item_id == "stone" else rng.randf_range(1.45, 1.80)
	inst.scale = Vector3.ONE * scl
	_apply_ps1_materials_recursive(inst)
	# Subtle warm rim brighten + GPU star-glint beacon so collectible stones & branches stand out day & night!
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 78.0
			for si in range(mi.mesh.get_surface_count() if mi.mesh != null else 0):
				var mat := mi.get_active_material(si)
				if mat is StandardMaterial3D:
					var shared_p: StandardMaterial3D = pickup_shared_mat_branch if item_id == "branch" else pickup_shared_mat_stone
					if shared_p == null:
						shared_p = (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
						shared_p.emission_enabled = true
						shared_p.emission = Color(0.98, 0.88, 0.62) if item_id == "branch" else Color(0.88, 0.90, 0.86)
						shared_p.emission_energy_multiplier = 0.36
						if item_id == "branch":
							pickup_shared_mat_branch = shared_p
						else:
							pickup_shared_mat_stone = shared_p
					mi.set_surface_override_material(si, shared_p)
	_attach_pickup_signifier(inst, item_id)
	parent.add_child(inst)
	world_pickups.append({
		"node": inst,
		"item_id": item_id,
		"label": "Wood" if item_id == "branch" else "Stone",
		"pos": inst.global_position,
		"dynamic": true,
	})


func _update_interact_prompt() -> void:
	active_interact = {}
	if player == null or wheel_open or bool(player.get("is_skinning")) or bool(player.get("is_dead")) or bool(player.get("is_swimming")) or bool(player.get("is_resting")):
		if interact_label != null:
			interact_label.visible = false
		return

	var ppos: Vector3 = player.global_position
	var cam := player.get("camera") as Camera3D
	var eye: Vector3 = cam.global_position if cam != null else (ppos + Vector3(0.0, 1.6, 0.0))
	var fwd: Vector3 = (-cam.global_transform.basis.z).normalized() if cam != null else Vector3.FORWARD

	# Priority 1: Outpost Campfire lighting / Campfire Rest (never blocked by dead beasts lying nearby!)
	if game_flow != null and game_flow.has_method("get_campfire_interact_candidate"):
		var cf_info: Dictionary = game_flow.call("get_campfire_interact_candidate", ppos)
		if not cf_info.is_empty():
			active_interact = cf_info

	# Priority 1.5: Dead unskinned animal carcass (Skin for Meat!)
	if active_interact.is_empty():
		var best_skin_score: float = 999.0
		for node in get_tree().get_nodes_in_group("demo_mobs"):
			if not (node is Node3D):
				continue
			var mob := node as Node3D
			if not bool(mob.get_meta("is_dead", false)) or bool(mob.get_meta("skinned", false)):
				continue
			var meat_y: int = int(mob.get_meta("meat_yield", 0))
			if meat_y <= 0:
				continue
			var d: float = ppos.distance_to(mob.global_position)
			if d <= 3.8 and d < best_skin_score:
				best_skin_score = d
				var m_name: String = String(mob.get_meta("display_name", "Wildlife"))
				var m_sp: String = String(mob.get_meta("species", ""))
				var m_eld: bool = bool(mob.get_meta("is_elder", false))
				var drop_str: String = "+%d Meat" % meat_y
				if m_sp == "goat":
					drop_str += ", +1 Goat Hide"
				elif m_sp == "mammoth":
					drop_str += ", +1 Elder Hide, +2 Tusk" if m_eld else ", +1 Mammoth Hide, +1 Tusk"
				active_interact = {
					"kind": "skin",
					"target": mob,
					"label": "E  Skin %s · %s" % [m_name, drop_str],
				}

	# Priority 2: Stuck thrown Spear / Knife (always prioritized before looting corpse!)
	if active_interact.is_empty():
		var projs: Array = player.get("projectiles")
		var best_pd: float = 3.6
		for pr in projs:
			if not is_instance_valid(pr):
				continue
			var pn := pr as Node3D
			if not bool(pn.get_meta("stuck", false)):
				continue
			var pid: String = String(pn.get_meta("pickup_id", ""))
			if pid != "spear" and pid != "knife":
				continue
			var dp: float = ppos.distance_to(pn.global_position)
			if dp < best_pd:
				best_pd = dp
				var p_full: bool = bool(player.call("is_item_full", pid))
				var p_lbl: String = "FULL · %s %d/%d" % [String(ITEM_NAMES.get(pid, pid)), int(player.call("get_item_count", pid)), int(player.call("get_item_max", pid))] if p_full else "E  Recover %s" % String(ITEM_NAMES.get(pid, pid))
				active_interact = {
					"kind": "projectile",
					"target": pn,
					"pickup_id": pid,
					"label": p_lbl,
				}

	# Priority 2.5: Dead Udam enemy corpse looting (E Loot — Far Cry Primal style!)
	if active_interact.is_empty():
		var best_cd: float = 3.4
		for en_node in get_tree().get_nodes_in_group("demo_enemies"):
			if not (en_node is Node3D) or not is_instance_valid(en_node):
				continue
			var en := en_node as Node3D
			if not bool(en.get_meta("is_dead", false)) or bool(en.get_meta("corpse_looted", false)):
				continue
			var dc: float = ppos.distance_to(en.global_position)
			if dc <= best_cd:
				best_cd = dc
				var e_name: String = String(en.get_meta("display_name", "Krok"))
				active_interact = {
					"kind": "loot_corpse",
					"target": en,
					"label": "E  Loot %s" % e_name,
				}

	# Priority 3: Nearby ground Stone / Branch pickup
	if active_interact.is_empty():
		var best_score: float = 999.0
		var best_idx: int = -1
		for i in range(world_pickups.size()):
			var pk: Dictionary = world_pickups[i]
			var n: Variant = pk["node"]
			if not is_instance_valid(n):
				continue
			var wp: Vector3 = (n as Node3D).global_position
			var d: float = ppos.distance_to(wp)
			if d <= 3.2:
				var dir_to: Vector3 = (wp - eye).normalized()
				var aim_bias: float = (1.0 - maxf(0.0, fwd.dot(dir_to))) * 1.4
				var score: float = d + aim_bias
				if score < best_score:
					best_score = score
					best_idx = i
		if best_idx >= 0:
			var best_pk: Dictionary = world_pickups[best_idx]
			var pk_id: String = String(best_pk["item_id"])
			var pk_full: bool = bool(player.call("is_item_full", pk_id))
			var pk_lbl: String = "FULL · %s %d/%d" % [String(best_pk["label"]), int(player.call("get_item_count", pk_id)), int(player.call("get_item_max", pk_id))] if pk_full else "E  Take %s" % String(best_pk["label"])
			active_interact = {
				"kind": "pickup",
				"idx": best_idx,
				"target": best_pk["node"],
				"pickup_id": pk_id,
				"label": pk_lbl,
			}

	if interact_label != null:
		interact_label.visible = not active_interact.is_empty()
		if interact_label.visible:
			interact_label.text = String(active_interact["label"])


func try_interact() -> bool:
	if player == null or wheel_open or bool(player.get("is_skinning")):
		return false
	_update_interact_prompt()
	if active_interact.is_empty():
		return false
	var kind: String = String(active_interact["kind"])
	if kind == "skin":
		var mob: Node3D = active_interact["target"]
		player.call("start_skinning", mob)
		return true
	elif kind == "campfire_capture" or kind == "campfire_rest" or kind == "campfire_combat_blocked":
		if game_flow != null and game_flow.has_method("handle_campfire_interact"):
			return bool(game_flow.call("handle_campfire_interact", active_interact))
		return false
	elif kind == "campfire_locked":
		show_toast(String(active_interact["label"]), Color(1.0, 0.54, 0.30))
		return true
	elif kind == "projectile":
		var pn: Node3D = active_interact["target"]
		var pid: String = String(active_interact["pickup_id"])
		if is_instance_valid(pn):
			if bool(player.call("is_item_full", pid)):
				show_toast("%s FULL %d/%d — UPGRADE POUCH" % [String(ITEM_NAMES.get(pid, pid)).to_upper(), int(player.call("get_item_count", pid)), int(player.call("get_item_max", pid))], Color(1.0, 0.68, 0.34))
				return false
			var projs: Array = player.get("projectiles")
			projs.erase(pn)
			player.call("_free_projectile", pn)
			player.call("add_item", pid, 1)
			show_toast("+1 %s" % String(ITEM_NAMES.get(pid, pid)), Color(0.84, 0.96, 0.72))
			return true
	elif kind == "loot_corpse":
		var corpse: Node3D = active_interact["target"]
		if is_instance_valid(corpse) and not bool(corpse.get_meta("corpse_looted", false)):
			corpse.set_meta("corpse_looted", true)
			var eclass: String = String(corpse.get_meta("enemy_class", "warrior"))
			var wkind: int = int(corpse.get_meta("weapon_kind", 0))
			if bool(corpse.get_meta("is_boss", false)):
				player.call("add_item", "spear", 2)
				player.call("add_item", "stone", 3)
				player.call("add_item", "branch", 3)
				player.call("add_item", "meat", 2)
				show_toast("WARLORD SPOILS: +2 SPEAR, +3 STONE, +3 WOOD, +2 MEAT", Color(1.0, 0.88, 0.44))
			elif bool(corpse.get_meta("is_elite_tanker", false)):
				player.call("add_item", "stone", 2)
				player.call("add_item", "branch", 2)
				show_toast("LOOTED ELITE: +2 STONE, +2 WOOD", Color(0.96, 0.88, 0.60))
			elif eclass == "tanker" or wkind == 0:
				player.call("add_item", "stone", 1)
				player.call("add_item", "branch", 1)
				show_toast("LOOTED: +1 STONE, +1 WOOD", Color(0.95, 0.90, 0.68))
			else:
				player.call("add_item", "stone", 1)
				show_toast("LOOTED: +1 STONE", Color(0.95, 0.90, 0.68))
			return true
	elif kind == "pickup":
		var idx: int = int(active_interact["idx"])
		var target_n: Node3D = active_interact["target"]
		var pid2: String = String(active_interact["pickup_id"])
		if bool(player.call("is_item_full", pid2)):
			show_toast("%s FULL %d/%d — UPGRADE POUCH" % [String(ITEM_NAMES.get(pid2, pid2)).to_upper(), int(player.call("get_item_count", pid2)), int(player.call("get_item_max", pid2))], Color(1.0, 0.68, 0.34))
			return false
		if is_instance_valid(target_n):
			target_n.queue_free()
		if idx >= 0 and idx < world_pickups.size():
			world_pickups.remove_at(idx)
		player.call("add_item", pid2, 1)
		show_toast("+1 %s" % String(ITEM_NAMES.get(pid2, pid2)), Color(0.95, 0.92, 0.74))
		return true
	return false


func _biome_name_at(pos: Vector3) -> String:
	if not active_zone_areas.is_empty():
		var top_area: Area3D = active_zone_areas.back()
		if is_instance_valid(top_area) and top_area.has_meta("zone_name"):
			return String(top_area.get_meta("zone_name"))
	var bx: float = pos.x
	var by: float = -pos.z
	var r: float = Vector2(bx, by).length()
	if r > 365.0:
		return "Alpine Foothills & Glacial Tundra"
	if r < 215.0:
		return "Central Kargor Valley & River"
	if bx < -95.0 and by > -120.0:
		return "Ancient Taiga Forest"
	if bx < 80.0 and by < -145.0:
		return "Peat Marsh & Reeds"
	if bx > 140.0 and by > -55.0:
		return "Geothermal Hot Springs & Obsidian"
	if bx > 105.0 and by < -105.0:
		return "Redrock Canyon & Caves"
	return "Mammoth Steppe"


func _update_crosshair(aiming: bool, stance_id: int) -> void:
	if crosshair_dot == null or crosshair_ticks.size() < 4:
		return
	var hm_t: float = float(player.get("hit_marker_timer")) if player != null else 0.0
	var hm_kill: bool = bool(player.get("hit_marker_kill")) if player != null else false
	var hm_hs: bool = bool(player.get("hit_marker_headshot")) if player != null else false
	var gap: float = 6.0 if aiming else (9.0 if stance_id == 2 else (11.0 if stance_id == 1 else 14.0))
	var tick_len: float = 9.0 if aiming else 6.0
	var thick: float = 2.0
	var col: Color = Color(1.0, 0.80, 0.30, 1.0) if aiming else Color(1.0, 0.96, 0.84, 0.85)
	if hm_t > 0.0:
		col = Color(1.0, 0.20, 0.16, 1.0) if hm_kill else (Color(1.0, 0.44, 0.16, 1.0) if hm_hs else Color(1.0, 0.76, 0.22, 1.0))
		gap = 3.5 if (hm_kill or hm_hs) else 4.5
		tick_len = 13.0 if (hm_kill or hm_hs) else 11.0
		thick = 2.8 if (hm_kill or hm_hs) else 2.5
	crosshair_dot.color = col
	# Top, Bottom, Left, Right ticks
	crosshair_ticks[0].position = Vector2(-thick * 0.5, -gap - tick_len)
	crosshair_ticks[0].size = Vector2(thick, tick_len)
	crosshair_ticks[1].position = Vector2(-thick * 0.5, gap)
	crosshair_ticks[1].size = Vector2(thick, tick_len)
	crosshair_ticks[2].position = Vector2(-gap - tick_len, -thick * 0.5)
	crosshair_ticks[2].size = Vector2(tick_len, thick)
	crosshair_ticks[3].position = Vector2(gap, -thick * 0.5)
	crosshair_ticks[3].size = Vector2(tick_len, thick)
	for tick in crosshair_ticks:
		tick.color = col


func _get_biome_atmosphere(pos: Vector3) -> Dictionary:
	# Priority 1: Explicit Area3D atmosphere volume from handcrafted Zone scene!
	if not active_zone_areas.is_empty():
		var area: Area3D = active_zone_areas.back()
		if is_instance_valid(area) and area.has_meta("fog_col"):
			return {
				"fog_col": area.get_meta("fog_col"),
				"fog_den": float(area.get_meta("fog_den")),
				"fog_scat": float(area.get_meta("fog_scat")),
				"sun_col": area.get_meta("sun_col"),
				"sun_eng": float(area.get_meta("sun_eng")),
				"amb_eng": float(area.get_meta("amb_eng")),
				"sky_top": area.get_meta("sky_top"),
				"sky_hor": area.get_meta("sky_hor"),
			}

	var bx: float = pos.x
	var by: float = -pos.z
	var r: float = Vector2(bx, by).length()
	if r > 365.0:
		# Freezing alpine snow & glacial tundra — bleak stormy slate-blue fog
		return {
			"fog_col": Color(0.44, 0.52, 0.60), "fog_den": 0.0044, "fog_scat": 0.10,
			"sun_col": Color(0.76, 0.83, 0.92), "sun_eng": 0.58, "amb_eng": 0.34,
			"sky_top": Color(0.16, 0.22, 0.30), "sky_hor": Color(0.44, 0.52, 0.60),
		}
	if r < 215.0:
		# Somber overcast central Oros valley — low cloud cover, rich warm campfire contrast
		return {
			"fog_col": Color(0.44, 0.48, 0.47), "fog_den": 0.0024, "fog_scat": 0.14,
			"sun_col": Color(0.84, 0.82, 0.76), "sun_eng": 0.68, "amb_eng": 0.34,
			"sky_top": Color(0.18, 0.22, 0.27), "sky_hor": Color(0.42, 0.45, 0.44),
		}
	if bx < -95.0 and by > -120.0:
		# Giant ancient Taiga redwood forest — dark emerald-charcoal brooding mist
		return {
			"fog_col": Color(0.26, 0.33, 0.32), "fog_den": 0.0042, "fog_scat": 0.08,
			"sun_col": Color(0.74, 0.80, 0.76), "sun_eng": 0.50, "amb_eng": 0.28,
			"sky_top": Color(0.12, 0.18, 0.24), "sky_hor": Color(0.32, 0.38, 0.37),
		}
	if bx < 80.0 and by < -145.0:
		# Murky damp Peat Marsh — heavy oppressive greenish-ash bog fog
		return {
			"fog_col": Color(0.25, 0.29, 0.23), "fog_den": 0.0056, "fog_scat": 0.06,
			"sun_col": Color(0.70, 0.72, 0.62), "sun_eng": 0.44, "amb_eng": 0.26,
			"sky_top": Color(0.14, 0.17, 0.15), "sky_hor": Color(0.29, 0.33, 0.27),
		}
	if bx > 140.0 and by > -55.0:
		# Geothermal Hot Springs & Obsidian — smoky overcast volcanic ash haze
		return {
			"fog_col": Color(0.36, 0.32, 0.29), "fog_den": 0.0045, "fog_scat": 0.14,
			"sun_col": Color(0.86, 0.74, 0.62), "sun_eng": 0.62, "amb_eng": 0.30,
			"sky_top": Color(0.19, 0.17, 0.20), "sky_hor": Color(0.42, 0.35, 0.31),
		}
	if bx > 105.0 and by < -105.0:
		# Red-Rock Canyon & Limestone Caves — muted dusty overcast ochre
		return {
			"fog_col": Color(0.50, 0.42, 0.35), "fog_den": 0.0031, "fog_scat": 0.16,
			"sun_col": Color(0.88, 0.78, 0.66), "sun_eng": 0.76, "amb_eng": 0.32,
			"sky_top": Color(0.20, 0.24, 0.30), "sky_hor": Color(0.52, 0.44, 0.38),
		}
	# Open Mammoth Steppe — dim windswept overcast grey-amber
	return {
		"fog_col": Color(0.44, 0.46, 0.43), "fog_den": 0.0028, "fog_scat": 0.12,
		"sun_col": Color(0.82, 0.79, 0.72), "sun_eng": 0.64, "amb_eng": 0.32,
		"sky_top": Color(0.18, 0.22, 0.27), "sky_hor": Color(0.44, 0.45, 0.42),
	}


func _time_phase_name(h: float) -> String:
	if h >= 5.2 and h < 7.8:
		return "Dawn"
	if h >= 7.8 and h < 11.0:
		return "Morning"
	if h >= 11.0 and h < 15.2:
		return "Midday"
	if h >= 15.2 and h < 17.6:
		return "Afternoon"
	if h >= 17.6 and h < 19.6:
		return "Dusk"
	return "Night"


func _setup_underwater_silt() -> void:
	# Floating pale olive-teal silt/plankton particles around camera when diving underwater
	var mat_silt := StandardMaterial3D.new()
	mat_silt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_silt.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_silt.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat_silt.billboard_keep_scale = true
	mat_silt.vertex_color_use_as_albedo = true
	mat_silt.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat_silt.albedo_texture = _make_smoke_puff_texture()

	var quad := QuadMesh.new()
	quad.size = Vector2(0.08, 0.08)
	quad.material = mat_silt

	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.62, 0.80, 0.72, 0.0),
		Color(0.62, 0.80, 0.72, 0.48),
		Color(0.55, 0.74, 0.65, 0.38),
		Color(0.50, 0.68, 0.60, 0.0),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])

	underwater_silt = CPUParticles3D.new()
	underwater_silt.name = "UnderwaterSilt"
	underwater_silt.mesh = quad
	underwater_silt.amount = 20 if OS.has_feature("web") else 65
	underwater_silt.lifetime = 3.2
	underwater_silt.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	underwater_silt.emission_box_extents = Vector3(6.5, 4.0, 6.5)
	underwater_silt.gravity = Vector3(0.04, 0.06, -0.03)
	underwater_silt.initial_velocity_min = 0.05
	underwater_silt.initial_velocity_max = 0.20
	underwater_silt.scale_amount_min = 0.55
	underwater_silt.scale_amount_max = 1.45
	underwater_silt.color_ramp = grad
	underwater_silt.emitting = false
	underwater_silt.visible = false
	add_child(underwater_silt)


func _main_river_bx(by: float) -> float:
	return -24.0 + 66.0 * sin(by * 0.0074 + 0.34) + 0.10 * by


func _trib_river_by(bx: float) -> float:
	return 78.0 + 22.0 * sin((bx - 35.0) * 0.022) + 0.05 * (bx - 35.0)


func get_water_info(pos: Vector3) -> Dictionary:
	# Exact match with scripts/generate_map.py build_waters() (bx = x, by = -z)
	var bx: float = pos.x
	var by: float = -pos.z

	for hs in HOT_SPRING_SPECS:
		var dx: float = (bx - float(hs["bx"])) / float(hs["rx"])
		var dy: float = (by - float(hs["by"])) / float(hs["ry"])
		if dx * dx + dy * dy <= 1.0:
			return {"y": float(hs["wy"]), "type": "hotspring"}

	if by >= -475.0 and by <= 475.0:
		if absf(bx - _main_river_bx(by)) <= 38.0:
			return {"y": WATER_LEVEL, "type": "river"}

	var lx: float = (bx - CENTRAL_LAKE_SPEC.x) / CENTRAL_LAKE_SPEC.z
	var ly: float = (by - CENTRAL_LAKE_SPEC.y) / CENTRAL_LAKE_SPEC.w
	if lx * lx + ly * ly <= 1.0:
		return {"y": WATER_LEVEL, "type": "river"}

	if bx >= 25.0 and bx <= 275.0:
		if absf(by - _trib_river_by(bx)) <= 22.0:
			return {"y": WATER_LEVEL, "type": "river"}

	for ml in MARSH_LAGOON_SPECS:
		var mx: float = (bx - ml.x) / ml.z
		var my: float = (by - ml.y) / ml.w
		if mx * mx + my * my <= 1.0:
			return {"y": MARSH_WATER_LEVEL, "type": "marsh"}

	return {"y": -9999.0, "type": ""}


func get_water_surface_y(pos: Vector3) -> float:
	return float(get_water_info(pos)["y"])


func get_water_depth_at(x: float, z: float, ground_y: float) -> float:
	var wi: Dictionary = get_water_info(Vector3(x, ground_y, z))
	var wy: float = float(wi["y"])
	if wy <= -900.0:
		return 0.0
	return maxf(0.0, wy - ground_y)


func _sample_time_of_day_palette(h: float) -> Dictionary:
	# 24h smooth cyclic keyframes: crisp bright Day, warm readable Afternoon/Dusk & moody atmospheric Moonlit Night!
	var keys := [
		{"h": 0.0,  "sky_top": Color(0.032, 0.048, 0.095), "sky_hor": Color(0.095, 0.125, 0.195), "gnd_hor": Color(0.055, 0.072, 0.110), "fog_col": Color(0.090, 0.118, 0.180), "fog_mul": 1.12, "fog_en": 0.56, "sun_col": Color(0.70, 0.80, 1.00), "sun_eng": 0.00, "moon_eng": 0.40, "amb_eng": 0.27, "amb_col": Color(0.32, 0.40, 0.56), "exp": 0.98, "sat": 0.80, "night": 1.00},
		{"h": 5.0,  "sky_top": Color(0.075, 0.105, 0.185), "sky_hor": Color(0.220, 0.225, 0.300), "gnd_hor": Color(0.125, 0.130, 0.170), "fog_col": Color(0.205, 0.220, 0.285), "fog_mul": 1.06, "fog_en": 0.68, "sun_col": Color(0.92, 0.78, 0.68), "sun_eng": 0.14, "moon_eng": 0.28, "amb_eng": 0.31, "amb_col": Color(0.42, 0.48, 0.60), "exp": 1.00, "sat": 0.85, "night": 0.72},
		{"h": 6.8,  "sky_top": Color(0.270, 0.350, 0.460), "sky_hor": Color(0.740, 0.600, 0.500), "gnd_hor": Color(0.44, 0.39, 0.34), "fog_col": Color(0.64, 0.58, 0.53), "fog_mul": 0.90, "fog_en": 0.86, "sun_col": Color(1.00, 0.86, 0.68), "sun_eng": 0.96, "moon_eng": 0.00, "amb_eng": 0.54, "amb_col": Color(0.84, 0.80, 0.76), "exp": 1.06, "sat": 0.92, "night": 0.18},
		{"h": 9.0,  "sky_top": Color(0.320, 0.440, 0.580), "sky_hor": Color(0.680, 0.740, 0.740), "gnd_hor": Color(0.46, 0.48, 0.42), "fog_col": Color(0.66, 0.72, 0.70), "fog_mul": 0.78, "fog_en": 0.92, "sun_col": Color(1.00, 0.96, 0.88), "sun_eng": 1.32, "moon_eng": 0.00, "amb_eng": 0.62, "amb_col": Color(0.84, 0.88, 0.92), "exp": 1.08, "sat": 0.95, "night": 0.00},
		{"h": 12.5, "sky_top": Color(0.300, 0.420, 0.560), "sky_hor": Color(0.660, 0.720, 0.720), "gnd_hor": Color(0.45, 0.48, 0.42), "fog_col": Color(0.64, 0.70, 0.69), "fog_mul": 0.76, "fog_en": 0.90, "sun_col": Color(1.00, 0.97, 0.90), "sun_eng": 1.38, "moon_eng": 0.00, "amb_eng": 0.64, "amb_col": Color(0.86, 0.90, 0.94), "exp": 1.08, "sat": 0.96, "night": 0.00},
		{"h": 16.2, "sky_top": Color(0.280, 0.360, 0.480), "sky_hor": Color(0.740, 0.590, 0.460), "gnd_hor": Color(0.46, 0.39, 0.32), "fog_col": Color(0.66, 0.57, 0.48), "fog_mul": 0.86, "fog_en": 0.88, "sun_col": Color(1.00, 0.84, 0.64), "sun_eng": 1.12, "moon_eng": 0.00, "amb_eng": 0.56, "amb_col": Color(0.88, 0.80, 0.70), "exp": 1.07, "sat": 0.96, "night": 0.04},
		{"h": 18.0, "sky_top": Color(0.200, 0.240, 0.360), "sky_hor": Color(0.740, 0.480, 0.350), "gnd_hor": Color(0.38, 0.28, 0.23), "fog_col": Color(0.54, 0.42, 0.36), "fog_mul": 0.94, "fog_en": 0.84, "sun_col": Color(1.00, 0.70, 0.44), "sun_eng": 0.82, "moon_eng": 0.14, "amb_eng": 0.44, "amb_col": Color(0.78, 0.68, 0.64), "exp": 1.04, "sat": 0.93, "night": 0.36},
		{"h": 19.6, "sky_top": Color(0.060, 0.080, 0.155), "sky_hor": Color(0.185, 0.180, 0.265), "gnd_hor": Color(0.105, 0.105, 0.145), "fog_col": Color(0.165, 0.175, 0.250), "fog_mul": 1.08, "fog_en": 0.64, "sun_col": Color(0.78, 0.74, 0.86), "sun_eng": 0.08, "moon_eng": 0.36, "amb_eng": 0.31, "amb_col": Color(0.38, 0.44, 0.58), "exp": 1.00, "sat": 0.82, "night": 0.78},
		{"h": 21.4, "sky_top": Color(0.032, 0.048, 0.095), "sky_hor": Color(0.095, 0.125, 0.195), "gnd_hor": Color(0.055, 0.072, 0.110), "fog_col": Color(0.090, 0.118, 0.180), "fog_mul": 1.12, "fog_en": 0.56, "sun_col": Color(0.70, 0.80, 1.00), "sun_eng": 0.00, "moon_eng": 0.40, "amb_eng": 0.27, "amb_col": Color(0.32, 0.40, 0.56), "exp": 0.98, "sat": 0.80, "night": 1.00},
		{"h": 24.0, "sky_top": Color(0.032, 0.048, 0.095), "sky_hor": Color(0.095, 0.125, 0.195), "gnd_hor": Color(0.055, 0.072, 0.110), "fog_col": Color(0.090, 0.118, 0.180), "fog_mul": 1.12, "fog_en": 0.56, "sun_col": Color(0.70, 0.80, 1.00), "sun_eng": 0.00, "moon_eng": 0.40, "amb_eng": 0.27, "amb_col": Color(0.32, 0.40, 0.56), "exp": 0.98, "sat": 0.80, "night": 1.00},
	]
	var hh: float = fposmod(h, 24.0)
	var a: Dictionary = keys[0]
	var b: Dictionary = keys[1]
	for i in range(keys.size() - 1):
		if hh >= float(keys[i]["h"]) and hh <= float(keys[i + 1]["h"]):
			a = keys[i]
			b = keys[i + 1]
			break
	var span: float = maxf(float(b["h"]) - float(a["h"]), 0.001)
	var f: float = clampf((hh - float(a["h"])) / span, 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	return {
		"sky_top": (a["sky_top"] as Color).lerp(b["sky_top"], f),
		"sky_hor": (a["sky_hor"] as Color).lerp(b["sky_hor"], f),
		"gnd_hor": (a["gnd_hor"] as Color).lerp(b["gnd_hor"], f),
		"fog_col": (a["fog_col"] as Color).lerp(b["fog_col"], f),
		"fog_mul": lerpf(float(a["fog_mul"]), float(b["fog_mul"]), f),
		"fog_en": lerpf(float(a["fog_en"]), float(b["fog_en"]), f),
		"sun_col": (a["sun_col"] as Color).lerp(b["sun_col"], f),
		"sun_eng": lerpf(float(a["sun_eng"]), float(b["sun_eng"]), f),
		"moon_eng": lerpf(float(a["moon_eng"]), float(b["moon_eng"]), f),
		"amb_eng": lerpf(float(a["amb_eng"]), float(b["amb_eng"]), f),
		"amb_col": (a["amb_col"] as Color).lerp(b["amb_col"], f),
		"exp": lerpf(float(a["exp"]), float(b["exp"]), f),
		"sat": lerpf(float(a["sat"]), float(b["sat"]), f),
		"night": lerpf(float(a["night"]), float(b["night"]), f),
	}


func _update_biome_atmosphere(pos: Vector3, delta: float) -> void:
	if world_env == null or sun_light == null:
		return
	if (not OS.has_feature("web")) and sky_mat == null:
		return
	var biome: Dictionary = _get_biome_atmosphere(pos)
	var tod: Dictionary = _sample_time_of_day_palette(time_of_day)
	var night_f: float = float(tod["night"])
	cur_night_factor = lerpf(cur_night_factor, night_f, clampf(delta * 2.5, 0.0, 1.0))

	# Combine Time-of-Day lighting with Biome color mood & mist density (keeps Zone 1 cold, Marsh hazy, etc. without crushing visibility!)
	var b_fog_col: Color = biome["fog_col"]
	var b_sky_top: Color = biome["sky_top"]
	var b_sky_hor: Color = biome["sky_hor"]
	var b_sun_col: Color = biome["sun_col"]
	var b_fog_den: float = float(biome["fog_den"])
	var b_fog_scat: float = float(biome["fog_scat"])
	var b_sun_ratio: float = clampf(float(biome["sun_eng"]) / 0.68, 0.84, 1.18)
	var b_amb_ratio: float = clampf(float(biome["amb_eng"]) / 0.34, 0.88, 1.15)

	var biome_tint_w: float = lerpf(0.32, 0.16, night_f)
	var b_fog_lit := Color(b_fog_col.r, b_fog_col.g, b_fog_col.b, 1.0) * lerpf(1.12, 0.34, night_f)
	b_fog_lit.a = 1.0
	var b_top_lit := Color(b_sky_top.r, b_sky_top.g, b_sky_top.b, 1.0) * lerpf(1.12, 0.34, night_f)
	b_top_lit.a = 1.0
	var b_hor_lit := Color(b_sky_hor.r, b_sky_hor.g, b_sky_hor.b, 1.0) * lerpf(1.12, 0.34, night_f)
	b_hor_lit.a = 1.0
	var target_fog_col: Color = (tod["fog_col"] as Color).lerp(b_fog_lit, biome_tint_w)
	target_fog_col.a = 1.0
	var target_sky_top: Color = (tod["sky_top"] as Color).lerp(b_top_lit, biome_tint_w * 0.80)
	target_sky_top.a = 1.0
	var target_sky_hor: Color = (tod["sky_hor"] as Color).lerp(b_hor_lit, biome_tint_w)
	target_sky_hor.a = 1.0
	var target_gnd_hor: Color = tod["gnd_hor"]
	var target_fog_den: float = b_fog_den * float(tod["fog_mul"])
	var target_fog_scat: float = b_fog_scat * (1.0 - night_f * 0.65)

	# Orbit Sun & opposite Moon smoothly across the sky (single shadow-casting light -> fast on gl_compatibility!)
	var day_ang: float = ((time_of_day - 6.0) / 24.0) * TAU
	var sun_dir := Vector3(cos(day_ang) * 0.90, sin(day_ang) * 0.84, 0.44).normalized()
	var moon_dir := -sun_dir
	var use_moon: bool = float(tod["moon_eng"]) >= float(tod["sun_eng"])
	var light_dir: Vector3 = moon_dir if use_moon else sun_dir
	var raw_eng: float = float(tod["moon_eng"]) if use_moon else float(tod["sun_eng"])
	# Keep a generous floor so dusk/dawn/moonrise NEVER plunge into unreadable darkness!
	var elev_fade: float = clampf(light_dir.y * 3.0 + 0.62, 0.62, 1.0)
	var target_light_eng: float = raw_eng * b_sun_ratio * elev_fade
	var target_light_col: Color = Color(0.74, 0.84, 1.00) if use_moon else (tod["sun_col"] as Color).lerp(b_sun_col, 0.25)
	var target_amb_eng: float = float(tod["amb_eng"]) * b_amb_ratio
	var target_amb_col: Color = tod["amb_col"]
	var target_fog_en: float = float(tod["fog_en"])
	var t: float = clampf(delta * 2.4, 0.0, 1.0)

	# Far Cry Primal underwater override: dense murky olive-teal fog & muted ambient when camera dives under surface!
	var is_uw: bool = (player != null) and bool(player.get("is_underwater"))
	if underwater_overlay != null:
		underwater_overlay.visible = is_uw
	if underwater_silt != null:
		if is_uw and player != null:
			var cam_node := player.get("camera") as Camera3D
			underwater_silt.global_position = cam_node.global_position if cam_node != null else pos
			if not underwater_silt.visible:
				underwater_silt.visible = true
				underwater_silt.emitting = true
		elif underwater_silt.visible:
			underwater_silt.emitting = false
			underwater_silt.visible = false

	if is_uw:
		var uw_fog := Color(0.11, 0.24, 0.20, 1.0)
		var uw_den: float = 0.068
		if cur_water_type == "marsh":
			uw_fog = Color(0.13, 0.19, 0.12, 1.0)
			uw_den = 0.088
		elif cur_water_type == "hotspring":
			uw_fog = Color(0.09, 0.30, 0.29, 1.0)
			uw_den = 0.058
		if underwater_overlay != null:
			var uw_sb := underwater_overlay.get_theme_stylebox("panel") as StyleBoxFlat
			if uw_sb != null:
				uw_sb.bg_color = Color(uw_fog.r * 0.8, uw_fog.g * 0.9, uw_fog.b * 0.9, 0.34)
				uw_sb.border_color = Color(uw_fog.r * 0.3, uw_fog.g * 0.4, uw_fog.b * 0.4, 0.56)
		var dim_night: float = lerpf(1.0, 0.32, night_f)
		target_fog_col = Color(uw_fog.r * dim_night, uw_fog.g * dim_night, uw_fog.b * dim_night, 1.0)
		target_sky_top = Color(uw_fog.r * 0.55 * dim_night, uw_fog.g * 0.55 * dim_night, uw_fog.b * 0.55 * dim_night, 1.0)
		target_sky_hor = target_fog_col
		target_gnd_hor = Color(uw_fog.r * 0.4 * dim_night, uw_fog.g * 0.4 * dim_night, uw_fog.b * 0.4 * dim_night, 1.0)
		target_fog_den = uw_den
		target_fog_scat = 0.06
		target_fog_en = 0.72 * dim_night + 0.14
		target_light_eng *= 0.42
		target_amb_eng = maxf(target_amb_eng * 0.72, 0.14)
		t = clampf(delta * 10.0, 0.0, 1.0)

	if OS.has_feature("web"):
		target_fog_den = minf(target_fog_den * 1.75, 0.0115)
		target_amb_eng = minf(target_amb_eng + 0.12, 0.96)
	world_env.fog_light_color = world_env.fog_light_color.lerp(target_fog_col, t)
	world_env.fog_light_energy = lerpf(world_env.fog_light_energy, target_fog_en, t)
	world_env.fog_density = lerpf(world_env.fog_density, target_fog_den, t)
	world_env.fog_sun_scatter = lerpf(world_env.fog_sun_scatter, target_fog_scat, t)
	world_env.ambient_light_energy = lerpf(world_env.ambient_light_energy, target_amb_eng, t)
	world_env.ambient_light_color = world_env.ambient_light_color.lerp(target_amb_col, t)
	world_env.tonemap_exposure = lerpf(world_env.tonemap_exposure, float(tod["exp"]), t)
	world_env.adjustment_saturation = lerpf(world_env.adjustment_saturation, float(tod["sat"]), t)

	sun_light.light_color = sun_light.light_color.lerp(target_light_col, t)
	sun_light.light_energy = lerpf(sun_light.light_energy, target_light_eng, t)
	sun_light.shadow_opacity = lerpf(sun_light.shadow_opacity, 0.52 if use_moon else 0.62, t)
	# Orient DirectionalLight3D cleanly down onto terrain (keep min pitch so dusk/moonrise illuminates slopes!)
	var eff_dir := Vector3(light_dir.x, maxf(light_dir.y, 0.24), light_dir.z).normalized()
	sun_light.look_at_from_position(eff_dir * 100.0, Vector3.ZERO, Vector3.UP)

	if sky_mat != null:
		sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(target_sky_top, t)
		sky_mat.sky_horizon_color = sky_mat.sky_horizon_color.lerp(target_sky_hor, t)
		sky_mat.ground_horizon_color = sky_mat.ground_horizon_color.lerp(target_gnd_hor, t)
	else:
		world_env.background_color = world_env.background_color.lerp(target_sky_hor, t)

	# Keep CelestialDome centered on player so Moon & Stars sit seamlessly behind mountains
	if celestial_root != null:
		celestial_root.global_position = pos
	if moon_disc != null and moon_mat != null:
		var moon_vis: float = clampf((moon_dir.y + 0.02) / 0.18, 0.0, 1.0) * clampf((night_f - 0.18) / 0.42, 0.0, 1.0)
		moon_disc.visible = moon_vis > 0.02
		if moon_disc.visible:
			moon_disc.position = moon_dir * 2400.0
			moon_mat.albedo_color = Color(0.86, 0.92, 1.0, moon_vis * 0.95)
	if star_field != null and star_mat != null:
		var star_vis: float = clampf((night_f - 0.40) / 0.45, 0.0, 1.0)
		star_field.visible = star_vis > 0.02
		if star_field.visible:
			star_field.rotation = Vector3(0.0, 0.0, day_ang * 0.25)
			star_mat.albedo_color = Color(1.0, 1.0, 1.0, star_vis * 0.88)


var nearest_lit_fire_pos: Vector3 = Vector3.ZERO
var has_near_lit_fire: bool = false


func _update_world_vfx_lod(ppos: Vector3) -> void:
	# 1. Distance-cull OmniLight3Ds (PC: 54m; Web: cap to closest 1 light within 20m for Chrome iGPU!)
	if OS.has_feature("web"):
		var best_ol: OmniLight3D = null
		var best_d2: float = 20.0 * 20.0
		for fl in flicker_lights:
			var ol: OmniLight3D = fl["light"]
			if not is_instance_valid(ol):
				continue
			ol.visible = false
			var d2: float = ppos.distance_squared_to(ol.global_position)
			if d2 < best_d2:
				best_d2 = d2
				best_ol = ol
		if best_ol != null:
			best_ol.visible = true
	else:
		for fl in flicker_lights:
			var ol: OmniLight3D = fl["light"]
			if is_instance_valid(ol):
				var d2: float = ppos.distance_squared_to(ol.global_position)
				ol.visible = (d2 <= 54.0 * 54.0)

	# 2. Distance-cull campfire embers, smoke & non-pyre flame meshes + track nearest lit fire for 3D audio!
	var best_fire_d2: float = 28.0 * 28.0
	var found_fire: bool = false
	for cf in campfire_entries:
		if not bool(cf.get("is_lit", false)):
			continue
		var cpos: Vector3 = cf["pos"]
		var d2: float = ppos.distance_squared_to(cpos)
		if d2 < best_fire_d2:
			best_fire_d2 = d2
			nearest_lit_fire_pos = cpos
			found_fire = true
		var is_pyre_cf: bool = bool(cf.get("is_pyre", false))
		var flame_vis: bool = (d2 <= (78.0 * 78.0 if is_pyre_cf else 46.0 * 46.0)) if OS.has_feature("web") else (d2 <= (195.0 * 195.0 if is_pyre_cf else 112.0 * 112.0))
		var part_vis: bool = (d2 <= (44.0 * 44.0 if is_pyre_cf else 32.0 * 32.0)) if OS.has_feature("web") else (d2 <= (145.0 * 145.0 if is_pyre_cf else 96.0 * 96.0))
		for f in (cf.get("flames", []) as Array):
			if is_instance_valid(f):
				(f as Node3D).visible = flame_vis
		var emb: Variant = cf.get("embers", null)
		if emb is CPUParticles3D and is_instance_valid(emb):
			(emb as CPUParticles3D).visible = part_vis
			(emb as CPUParticles3D).emitting = part_vis
		var smk: Variant = cf.get("smoke", null)
		if smk is CPUParticles3D and is_instance_valid(smk):
			(smk as CPUParticles3D).visible = part_vis
			(smk as CPUParticles3D).emitting = part_vis

	# 3. Distance-cull Zone Snowfall particles when away from Glacier Canyon
	has_near_lit_fire = found_fire
	for zp in zone_particles:
		if is_instance_valid(zp):
			var zd2: float = ppos.distance_squared_to(zp.global_position)
			var active_z: bool = (zd2 <= 125.0 * 125.0)
			zp.visible = active_z
			zp.emitting = active_z


func _process(delta: float) -> void:
	fire_time += delta
	if not time_paused:
		time_of_day = fposmod(time_of_day + delta * (24.0 / DAY_LENGTH_SECONDS), 24.0)
	var night_fire_boost: float = lerpf(1.0, 2.35, cur_night_factor)
	var night_range_boost: float = lerpf(1.0, 1.42, cur_night_factor)
	for fl in flicker_lights:
		var ol: OmniLight3D = fl["light"]
		if is_instance_valid(ol) and ol.visible:
			var ph: float = float(fl["phase"])
			var wave: float = 0.88 + 0.09 * sin(fire_time * 7.4 + ph) + 0.05 * sin(fire_time * 16.8 + ph * 2.1) + 0.03 * cos(fire_time * 27.3 + ph)
			ol.light_energy = float(fl["base_energy"]) * wave * night_fire_boost
			ol.omni_range = float(fl.get("base_range", 24.0)) * night_range_boost
	if (trailer_director != null and bool(trailer_director.call("is_playing"))) or (marketing_director != null and bool(marketing_director.call("is_playing"))) or (ending_director != null and bool(ending_director.call("is_playing"))):
		return
	if ending_pending_timer > 0.0:
		ending_pending_timer -= delta
		if ending_pending_timer <= 0.0 and player != null and not bool(player.get("is_dead")):
			ending_pending_timer = -1.0
			if ending_director != null and ending_director.has_method("start_cutscene"):
				ending_director.call("start_cutscene", ending_pending_boss_pos)
			return
	if player == null:
		return
	var p: Vector3 = player.global_position
	vfx_lod_timer -= delta
	if vfx_lod_timer <= 0.0:
		vfx_lod_timer = 0.25
		_update_world_vfx_lod(p)
	var aiming: bool = bool(player.get("is_aiming"))
	var stance_id: int = int(player.get("stance"))
	var is_swim: bool = bool(player.get("is_swimming"))
	cur_water_type = String(player.get("water_type"))
	if OS.has_feature("web"):
		web_biome_timer -= delta
		if web_biome_timer <= 0.0:
			web_biome_timer = 0.5
			_update_biome_atmosphere(p, 0.5)
	else:
		_update_biome_atmosphere(p, delta)
	# Sync dynamic layered ambience, 3D nearest campfire, underwater LPF & music crossfade!
	var do_audio_tick: bool = true
	var audio_dt: float = delta
	if OS.has_feature("web"):
		web_audio_timer -= delta
		if web_audio_timer <= 0.0:
			web_audio_timer = 0.20
			audio_dt = 0.20
		else:
			do_audio_tick = false
	if do_audio_tick:
		var in_glacier_audio: bool = (p.z < -225.0 and p.x > -175.0 and p.x < 75.0) or (not active_zone_areas.is_empty())
		var p_hp_now: float = float(player.get("player_hp"))
		var p_hp_max: float = maxf(1.0, float(player.get("player_max_hp")))
		var low_hp_int: float = 0.0
		if not bool(player.get("is_dead")):
			low_hp_int = clampf((0.28 - (p_hp_now / p_hp_max)) / 0.28, 0.0, 1.0)
		AudioManager.update_environment_audio(
			audio_dt,
			cur_night_factor,
			in_glacier_audio,
			bool(player.get("is_underwater")),
			bool(player.call("is_torch_lit")),
			low_hp_int,
			nearest_lit_fire_pos,
			has_near_lit_fire
		)
	var boss_music_on: bool = (fc_boss_bar != null and bool(fc_boss_bar.call("is_boss_bar_active")))
	var target_music: String = "boss" if boss_music_on else ("combat" if (game_flow != null and int(game_flow.get("threat_state")) == 2) else "explore")
	AudioManager.set_music_state(target_music)
	var in_cover: bool = (not is_swim) and (stance_id >= 1) and _is_pos_in_stealth_grass(p.x, p.z)
	if in_cover != is_hidden_in_grass:
		is_hidden_in_grass = in_cover
		player.set_meta("in_stealth_cover", in_cover)
		if stealth_vignette != null:
			stealth_vignette.visible = in_cover
	if fc_health_bar != null:
		fc_health_bar.call("set_health", float(player.get("player_hp")), float(player.get("player_max_hp")))
		fc_health_bar.call("set_armor", float(player.get("player_armor")), float(player.get("player_max_armor")), int(player.get("armor_tier")))
	if takedown_label != null:
		var td_cand: Variant = player.get("takedown_candidate")
		var show_td: bool = (td_cand != null and is_instance_valid(td_cand) and not wheel_open and not bool(player.get("is_takedown")))
		takedown_label.visible = show_td
		if show_td:
			takedown_label.modulate.a = 0.78 + 0.22 * sin(fire_time * 9.0)
	if sleep_fade_timer > 0.0 and sleep_fade_rect != null:
		var raw_dt_s: float = delta / maxf(Engine.time_scale, 0.01)
		sleep_fade_timer = maxf(0.0, sleep_fade_timer - raw_dt_s)
		sleep_fade_rect.color.a = clampf(sleep_fade_timer / 0.85, 0.0, 0.96)
		if sleep_fade_timer <= 0.0:
			sleep_fade_rect.visible = false
	if toast_timer > 0.0 and toast_label != null:
		var boss_vis_now: bool = (fc_boss_bar != null and bool(fc_boss_bar.call("is_boss_bar_active")))
		toast_label.position.y = 114.0 if boss_vis_now else 26.0
		var raw_dt: float = delta / maxf(Engine.time_scale, 0.01)
		toast_timer -= raw_dt
		toast_label.modulate.a = clampf(toast_timer / 0.55, 0.0, 1.0)
		if toast_timer <= 0.0:
			toast_label.visible = false
	if hurt_flash_timer > 0.0 and hurt_flash_panel != null:
		var raw_dt_h: float = delta / maxf(Engine.time_scale, 0.01)
		hurt_flash_timer = maxf(0.0, hurt_flash_timer - raw_dt_h)
		hurt_flash_panel.modulate.a = clampf(hurt_flash_timer / 0.40, 0.0, 1.0)
		if hurt_flash_timer <= 0.0:
			hurt_flash_panel.visible = false
	if skin_bar_root != null and skin_bar_fill != null:
		var carving: bool = bool(player.get("is_skinning"))
		skin_bar_root.visible = carving
		if carving:
			var prog: float = clampf(float(player.get("skin_timer")) / 1.65, 0.0, 1.0)
			skin_bar_fill.size.x = 256.0 * prog
	interact_prompt_timer -= delta
	if interact_prompt_timer <= 0.0:
		interact_prompt_timer = 0.08
		_update_interact_prompt()
	_update_crosshair(aiming, stance_id)


func _physics_process(delta: float) -> void:
	if (trailer_director != null and bool(trailer_director.call("is_playing"))) or (marketing_director != null and bool(marketing_director.call("is_playing"))) or (ending_director != null and bool(ending_director.call("is_playing"))):
		return
	if player == null:
		return
	if wildlife_manual_timer > 0.0:
		wildlife_manual_timer = maxf(0.0, wildlife_manual_timer - delta)
	elif wildlife_director != null:
		wildlife_director.call("update_wildlife", delta)


func _init_game_menu() -> void:
	world_map = CanvasLayer.new()
	world_map.name = "WorldMapOverlay"
	world_map.set_script(WorldMapOverlayScript)
	add_child(world_map)
	world_map.call("setup", self, player, game_flow, hud_canvas, fc_minimap)

	controls_guide = CanvasLayer.new()
	controls_guide.name = "ControlsGuide"
	controls_guide.set_script(ControlsGuideScript)
	add_child(controls_guide)
	controls_guide.call("setup", self, player, hud_canvas)

	game_menu = CanvasLayer.new()
	game_menu.set_script(GameMenuScript)
	add_child(game_menu)
	game_menu.call("setup", self, player, game_flow, hud_canvas)

	trailer_director = Node.new()
	trailer_director.set_script(TrailerDirectorScript)
	add_child(trailer_director)
	trailer_director.call("setup", self, player, game_flow, hud_canvas, game_menu)

	ending_director = Node.new()
	ending_director.set_script(EndingCutsceneScript)
	add_child(ending_director)
	ending_director.call("setup", self, player, game_flow, hud_canvas)
	if ending_director.has_signal("cutscene_finished") and game_flow != null and game_flow.has_method("show_run_summary"):
		ending_director.cutscene_finished.connect(game_flow.show_run_summary)

	var cmd_all: PackedStringArray = OS.get_cmdline_args()
	var cmd_usr: PackedStringArray = OS.get_cmdline_user_args()
	if cmd_all.has("--record-bot-gameplay") or cmd_usr.has("--record-bot-gameplay"):
		game_menu.call("close_menu", true)
		var bot_rec := Node.new()
		bot_rec.name = "BotGameplayRecorder"
		bot_rec.set_script(BotGameplayRecorderScript)
		add_child(bot_rec)
		bot_rec.call("setup", self, player, game_flow, hud_canvas)
		return
	if cmd_all.has("--export-marketing-trailer") or cmd_usr.has("--export-marketing-trailer"):
		marketing_director = Node.new()
		marketing_director.set_script(MarketingTrailerScript)
		add_child(marketing_director)
		marketing_director.call("setup", self, player, game_flow, hud_canvas, game_menu)
		marketing_director.call("start_marketing_trailer")
		return
	if cmd_all.has("--export-trailer") or cmd_usr.has("--export-trailer"):
		trailer_director.call("start_trailer", "export")
		return

	var play_intro: bool = bool(AudioManager.get_meta("play_intro_trailer_once", false))
	if play_intro:
		AudioManager.set_meta("play_intro_trailer_once", false)
		trailer_director.call("start_trailer", "new_game")
		return

	var skip_title: bool = bool(AudioManager.get_meta("skip_title_menu_once", false))
	if skip_title:
		AudioManager.set_meta("skip_title_menu_once", false)
		game_menu.call("close_menu", true)
	else:
		game_menu.call("open_menu", true)


func get_active_waypoint() -> Dictionary:
	if world_map != null and world_map.has_method("get_active_waypoint"):
		return world_map.call("get_active_waypoint")
	return {}


func open_controls_guide(is_new_game: bool = false) -> void:
	if controls_guide != null and controls_guide.has_method("open_guide"):
		controls_guide.call("open_guide", is_new_game)


func start_intro_trailer(mode: String = "new_game") -> void:
	if trailer_director != null:
		trailer_director.call("start_trailer", mode)


func on_boss_defeated(boss_pos: Vector3 = Vector3.ZERO) -> void:
	if game_flow != null and game_flow.has_method("on_boss_slain"):
		game_flow.call("on_boss_slain")
	if ending_director != null and bool(ending_director.call("has_played")):
		return
	ending_pending_boss_pos = boss_pos
	ending_pending_timer = 1.65


func start_ending_cutscene(boss_pos: Vector3 = Vector3.ZERO) -> void:
	if ending_director != null and ending_director.has_method("start_cutscene"):
		ending_director.call("start_cutscene", boss_pos)


func _input(event: InputEvent) -> void:
	# Intercept [Tab] / [Q] BEFORE Godot's GUI focus traversal (ui_focus_next) can swallow Tab
	# after clicking Hunter Gear upgrade/armor buttons!
	if event is InputEventKey and event.pressed and not event.echo:
		if trailer_director != null and bool(trailer_director.call("is_playing")):
			return
		if ending_director != null and bool(ending_director.call("is_playing")):
			return
		if game_menu != null and bool(game_menu.call("is_menu_open")):
			return
		if game_flow != null and game_flow.has_method("is_resting") and bool(game_flow.call("is_resting")):
			return
		if event.keycode == KEY_T:
			if wheel_open:
				toggle_inventory_wheel(0)
			if world_map != null and bool(world_map.call("is_map_open")):
				world_map.call("close_map")
			if controls_guide != null and controls_guide.has_method("toggle_guide"):
				get_viewport().gui_release_focus()
				controls_guide.call("toggle_guide")
				get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_M:
			if controls_guide != null and bool(controls_guide.call("is_guide_open")):
				controls_guide.call("close_guide")
			if wheel_open:
				toggle_inventory_wheel(0)
			if world_map != null and world_map.has_method("toggle_map"):
				get_viewport().gui_release_focus()
				world_map.call("toggle_map")
				get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_TAB or event.keycode == KEY_Q:
			if world_map != null and bool(world_map.call("is_map_open")):
				world_map.call("close_map")
				get_viewport().set_input_as_handled()
				return
			get_viewport().gui_release_focus()
			toggle_inventory_wheel()
			get_viewport().set_input_as_handled()
			return
		elif wheel_open and event.keycode == KEY_ESCAPE:
			get_viewport().gui_release_focus()
			toggle_inventory_wheel(0)
			get_viewport().set_input_as_handled()
			return


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if trailer_director != null and bool(trailer_director.call("is_playing")):
			return
		if ending_director != null and bool(ending_director.call("is_playing")):
			return
		if game_flow != null and game_flow.has_method("is_resting") and bool(game_flow.call("is_resting")):
			game_flow.call("handle_rest_key", event.keycode)
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_TAB or event.keycode == KEY_Q:
			toggle_inventory_wheel()
			get_viewport().set_input_as_handled()
			return
		elif wheel_open:
			if event.keycode == KEY_ESCAPE:
				toggle_inventory_wheel(0)
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_E:
				_trigger_wheel_secondary_action()
				get_viewport().set_input_as_handled()
			elif event.keycode == KEY_ENTER or event.keycode == KEY_SPACE:
				_trigger_wheel_primary_action()
				get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_N:
			# Cycle quickly through Sáng (07:30) -> Trưa âm u (12:30) -> Chiều tà (17:30) -> Ban đêm (22:30)!
			var next_h: float = float(TIME_PRESETS[0])
			for th in TIME_PRESETS:
				if float(th) > time_of_day + 0.25:
					next_h = float(th)
					break
			time_of_day = next_h
		elif event.keycode == KEY_B:
			if fc_minimap != null and fc_minimap.has_method("toggle_zoom"):
				fc_minimap.call("toggle_zoom")
				get_viewport().set_input_as_handled()
		elif event.keycode == KEY_P:
			time_paused = not time_paused


# ==============================================================================
# LIVING WILDLIFE ECOSYSTEM AI:
#   - Predators (Sabertooth, Mountain Lion, Bear): stalk, chase & POUNCE (roaring
#     open jaw!) any nearby Mountain Goat — killing it into a skinnable carcass!
#   - Prey (Mountain Goat): calmly grazes & flees when a predator approaches!
#   - Neutral Giants (Mammoth, Rhino): calmly GRAZE; ONLY retaliate & charge back
#     if attacked by the player (or another beast)!
# ==============================================================================

func on_player_hurt(amount: float, attacker_name: String) -> void:
	if hurt_flash_panel != null:
		hurt_flash_panel.visible = true
		hurt_flash_panel.modulate.a = 1.0
		hurt_flash_timer = 0.40
	show_toast("HIT BY %s · -%.0f HP" % [attacker_name.to_upper(), amount], Color(0.95, 0.34, 0.28))


func on_player_died(attacker_name: String = "Enemy") -> void:
	if game_flow != null and game_flow.has_method("on_player_died"):
		game_flow.call("on_player_died", attacker_name)


func request_player_respawn(from_death: bool = false) -> void:
	if game_flow != null and game_flow.has_method("respawn_player"):
		game_flow.call("respawn_player", from_death)
	elif player != null:
		player.call("_respawn")


func on_mob_attacked(mob: Node3D, attacker: Node3D, died: bool) -> void:
	if wildlife_director != null and wildlife_director.has_method("on_mob_attacked"):
		wildlife_director.call("on_mob_attacked", mob, attacker, died)


# ==============================================================================
# PHASE 3: PS1 PIXEL-ART MULTI-SPECIES GRASS, SHRUBS & STEALTH COVER (MULTIMESH)
# ==============================================================================

func _dilate_alpha_bleed(buf: PackedByteArray, sz: int, passes: int = 3) -> void:
	# Propagates RGB from opaque grass/leaf pixels into transparent alpha=0 neighbor pixels
	# so mipmaps & bilinear filtering NEVER bleed ugly black pixel dots or dark fringes!
	for _p in range(passes):
		var src := buf.duplicate()
		for py in range(sz):
			var row: int = py * sz
			for px in range(sz):
				var idx: int = (row + px) * 4
				if src[idx + 3] > 0:
					continue
				var sr: int = 0
				var sg: int = 0
				var sb: int = 0
				var cnt: int = 0
				for oy in [-1, 0, 1]:
					var ny: int = py + oy
					if ny < 0 or ny >= sz:
						continue
					for ox in [-1, 0, 1]:
						var nx: int = px + ox
						if (ox == 0 and oy == 0) or nx < 0 or nx >= sz:
							continue
						var nidx: int = (ny * sz + nx) * 4
						if src[nidx + 3] > 0 or (src[nidx] | src[nidx + 1] | src[nidx + 2]) > 0:
							sr += src[nidx]
							sg += src[nidx + 1]
							sb += src[nidx + 2]
							cnt += 1
				if cnt > 0:
					buf[idx] = sr / cnt
					buf[idx + 1] = sg / cnt
					buf[idx + 2] = sb / cnt


func _draw_blade_px(buf: PackedByteArray, sz: int, p0: Vector2, p1: Vector2, p2: Vector2,
		thick_base: float, col_root: Color, col_mid: Color, col_tip: Color) -> void:
	# Smooth high-density continuous curved blade with soft anti-aliased alpha edge (zero gaps or pixel dots!)
	var steps: int = 88
	var root_fade_h: float = float(sz) * 0.24
	for s in range(steps + 1):
		var t: float = float(s) / float(steps)
		var it: float = 1.0 - t
		var pt: Vector2 = p0 * (it * it) + p1 * (2.0 * it * t) + p2 * (t * t)
		var rad: float = maxf(0.75, lerpf(thick_base, 0.52, pow(t, 0.85)))
		var c: Color = col_root.lerp(col_mid, clampf(t * 1.75, 0.0, 1.0)) if t < 0.58 else col_mid.lerp(col_tip, (t - 0.58) / 0.42)
		var ix0: int = maxi(0, int(floor(pt.x - rad - 1.0)))
		var ix1: int = mini(sz - 1, int(ceil(pt.x + rad + 1.0)))
		var iy0: int = maxi(0, int(floor(pt.y - rad - 1.0)))
		var iy1: int = mini(sz - 1, int(ceil(pt.y + rad + 1.0)))
		for py in range(iy0, iy1 + 1):
			for px in range(ix0, ix1 + 1):
				var dx: float = float(px) - pt.x
				var dy: float = float(py) - pt.y
				var d: float = sqrt(dx * dx + dy * dy)
				if d <= rad + 0.85:
					var cov: float = clampf((rad + 0.65 - d) / 1.15, 0.0, 1.0)
					var new_a: int = int(clampf(cov * 255.0, 0.0, 255.0))
					if new_a <= 0:
						continue
					var root_ao: float = clampf((float(sz - 1 - py) / root_fade_h) * 0.42 + 0.58, 0.56, 1.0)
					var idx: int = (py * sz + px) * 4
					if new_a >= buf[idx + 3]:
						buf[idx] = int(clampf(c.r * root_ao, 0.0, 1.0) * 255.0)
						buf[idx + 1] = int(clampf(c.g * root_ao, 0.0, 1.0) * 255.0)
						buf[idx + 2] = int(clampf(c.b * root_ao, 0.0, 1.0) * 255.0)
						buf[idx + 3] = new_a


func _generate_ps1_grass_texture(kind: String, seed_val: int) -> ImageTexture:
	var sz: int = 128
	var buf := PackedByteArray()
	buf.resize(sz * sz * 4)
	buf.fill(0)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	# Grounded Far Cry Primal cohesive forest-olive & muted moss palette (harmonizes cleanly with ground!)
	var c_root_dark := Color(0.14, 0.19, 0.09)
	var c_olive_mid := Color(0.24, 0.34, 0.15)
	var c_sage_mid  := Color(0.30, 0.38, 0.18)
	var c_straw_tip := Color(0.42, 0.46, 0.24)
	var c_dry_tip   := Color(0.46, 0.43, 0.24)
	var c_twig_dark := Color(0.16, 0.13, 0.08)
	var c_twig_mid  := Color(0.24, 0.21, 0.13)

	if kind == "tuft_low":
		# Soft full meadow grass clump (128x128 smooth curved tapering blades!)
		for i in range(38):
			var frac: float = (float(i) + rng.randf_range(-0.32, 0.32)) / 37.0
			var bx: float = lerpf(28.0, 100.0, frac)
			var spread: float = (frac - 0.5) * 86.0 + rng.randf_range(-16.0, 16.0)
			var h_px: float = rng.randf_range(46.0, 96.0) * (1.0 - absf(frac - 0.5) * 0.40)
			var p0 := Vector2(bx, 127.0)
			var p2 := Vector2(clampf(bx + spread, 4.0, 123.0), clampf(127.0 - h_px, 8.0, 112.0))
			var p1 := Vector2(lerpf(p0.x, p2.x, 0.34), lerpf(p0.y, p2.y, 0.66))
			var mid_c: Color = c_olive_mid if i % 3 != 0 else c_sage_mid
			var tip_c: Color = c_straw_tip if i % 2 == 0 else c_dry_tip
			_draw_blade_px(buf, sz, p0, p1, p2, rng.randf_range(2.4, 3.8), c_root_dark, mid_c, tip_c)

	elif kind == "tall_stealth":
		# Lush arching wild grass for crouching/prone stealth cover
		for i in range(46):
			var frac: float = (float(i) + rng.randf_range(-0.28, 0.28)) / 45.0
			var bx: float = lerpf(22.0, 106.0, frac)
			var spread: float = (frac - 0.5) * 76.0 + rng.randf_range(-18.0, 18.0)
			var h_px: float = rng.randf_range(76.0, 118.0) * (1.0 - absf(frac - 0.5) * 0.26)
			var p0 := Vector2(bx, 127.0)
			var p2 := Vector2(clampf(bx + spread, 3.0, 124.0), clampf(127.0 - h_px, 4.0, 82.0))
			var p1 := Vector2(lerpf(p0.x, p2.x, 0.28), lerpf(p0.y, p2.y, 0.70))
			var mid_c: Color = c_olive_mid.lerp(c_sage_mid, rng.randf())
			var tip_c: Color = c_straw_tip if rng.randf() < 0.72 else c_dry_tip
			_draw_blade_px(buf, sz, p0, p1, p2, rng.randf_range(2.6, 4.2), c_root_dark, mid_c, tip_c)

	elif kind == "bush_twig":
		# Soft woodland fern & shrub shoots with natural subtle branches
		for i in range(34):
			var frac: float = float(i) / 33.0
			var bx: float = lerpf(24.0, 104.0, frac)
			var spread: float = (frac - 0.5) * 92.0 + rng.randf_range(-16.0, 16.0)
			var h_px: float = rng.randf_range(66.0, 112.0) * (1.0 - absf(frac - 0.5) * 0.34)
			var p0 := Vector2(bx, 127.0)
			var p2 := Vector2(clampf(bx + spread, 3.0, 124.0), clampf(127.0 - h_px, 4.0, 88.0))
			var p1 := Vector2(lerpf(p0.x, p2.x, 0.38), lerpf(p0.y, p2.y, 0.62))
			_draw_blade_px(buf, sz, p0, p1, p2, rng.randf_range(2.2, 3.6), c_root_dark, c_sage_mid, c_straw_tip)
		for b in range(7):
			var bx: float = lerpf(46.0, 82.0, float(b) / 6.0)
			var dir_x: float = (float(b) / 6.0 - 0.5) * 64.0 + rng.randf_range(-10.0, 10.0)
			var top_y: float = rng.randf_range(18.0, 50.0)
			var p0 := Vector2(bx, 127.0)
			var p2 := Vector2(clampf(bx + dir_x, 12.0, 114.0), top_y)
			var p1 := Vector2(lerpf(p0.x, p2.x, 0.35), lerpf(p0.y, p2.y, 0.55))
			_draw_blade_px(buf, sz, p0, p1, p2, 3.0, c_twig_dark, c_twig_mid, c_olive_mid)

	else:
		# Riverbank & marsh sedge / reeds (long graceful arching stalks + muted seed plumes)
		var c_reed_root := Color(0.14, 0.18, 0.09)
		var c_reed_mid  := Color(0.24, 0.34, 0.16)
		var c_reed_plume := Color(0.38, 0.28, 0.16)
		for i in range(28):
			var frac: float = float(i) / 27.0
			var bx: float = lerpf(28.0, 100.0, frac)
			var lean: float = (frac - 0.5) * 66.0 + rng.randf_range(-14.0, 14.0)
			var h_px: float = rng.randf_range(84.0, 120.0)
			var p0 := Vector2(bx, 127.0)
			var p2 := Vector2(clampf(bx + lean, 4.0, 123.0), clampf(127.0 - h_px, 4.0, 52.0))
			var p1 := Vector2(lerpf(p0.x, p2.x, 0.25), lerpf(p0.y, p2.y, 0.72))
			_draw_blade_px(buf, sz, p0, p1, p2, 2.5, c_reed_root, c_reed_mid, c_straw_tip)
			if i % 3 == 0:
				var seed_a: Vector2 = p1.lerp(p2, 0.65)
				var seed_b: Vector2 = p1.lerp(p2, 0.90)
				_draw_blade_px(buf, sz, seed_a, seed_a.lerp(seed_b, 0.5), seed_b, 4.2, c_reed_plume, c_reed_plume, c_twig_mid)

	_dilate_alpha_bleed(buf, sz, 3)
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, buf)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _generate_ps1_leafy_bush_texture(seed_val: int = 505) -> ImageTexture:
	# Smooth 128x128 organic woodland bush with soft shaded leaf clusters & zero black mip fringe!
	var sz: int = 128
	var buf := PackedByteArray()
	buf.resize(sz * sz * 4)
	buf.fill(0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var c_deep := Color(0.12, 0.21, 0.09)
	var c_mid  := Color(0.21, 0.34, 0.14)
	var c_hi   := Color(0.36, 0.48, 0.21)
	for i in range(110):
		var t_h: float = float(i) / 109.0
		var cy: float = lerpf(114.0, 26.0, t_h) + rng.randf_range(-8.0, 8.0)
		var spread: float = lerpf(44.0, 26.0, absf(t_h - 0.35) * 1.35)
		var cx: float = 64.0 + rng.randf_range(-spread, spread)
		var rx: float = rng.randf_range(9.5, 16.5)
		var ry: float = rng.randf_range(7.5, 13.0)
		var sun_lit: float = clampf(t_h * 0.85 + rng.randf_range(-0.12, 0.14), 0.0, 1.0)
		var base_col: Color = c_deep.lerp(c_mid, sun_lit * 1.55) if sun_lit < 0.62 else c_mid.lerp(c_hi, (sun_lit - 0.62) / 0.38)
		var x0: int = maxi(0, int(floor(cx - rx - 1.5)))
		var x1: int = mini(sz - 1, int(ceil(cx + rx + 1.5)))
		var y0: int = maxi(0, int(floor(cy - ry - 1.5)))
		var y1: int = mini(sz - 1, int(ceil(cy + ry + 1.5)))
		for py in range(y0, y1 + 1):
			for px in range(x0, x1 + 1):
				var dx: float = (float(px) - cx) / rx
				var dy: float = (float(py) - cy) / ry
				var d: float = sqrt(dx * dx + dy * dy)
				if d <= 1.08:
					var cov: float = clampf((1.08 - d) / 0.22, 0.0, 1.0)
					var new_a: int = int(cov * 255.0)
					var shade: float = clampf(0.84 + (1.0 - minf(d, 1.0)) * 0.20 - dy * 0.10, 0.68, 1.12)
					var idx: int = (py * sz + px) * 4
					if new_a >= buf[idx + 3]:
						buf[idx] = int(clampf(base_col.r * shade, 0.0, 1.0) * 255.0)
						buf[idx + 1] = int(clampf(base_col.g * shade, 0.0, 1.0) * 255.0)
						buf[idx + 2] = int(clampf(base_col.b * shade, 0.0, 1.0) * 255.0)
						buf[idx + 3] = new_a
	_dilate_alpha_bleed(buf, sz, 3)
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, buf)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _generate_ps1_yellow_flower_texture(seed_val: int = 506) -> ImageTexture:
	# Delicate 128x128 muted woodland wildflowers (soft warm cream/ochre petals, zero harsh neon yellow!)
	var sz: int = 128
	var buf := PackedByteArray()
	buf.resize(sz * sz * 4)
	buf.fill(0)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var c_root := Color(0.14, 0.20, 0.09)
	var c_leaf := Color(0.24, 0.35, 0.15)
	var c_tip  := Color(0.35, 0.44, 0.21)
	var c_petal := Color(0.84, 0.80, 0.62)
	var c_core  := Color(0.62, 0.48, 0.22)
	for i in range(22):
		var bx: float = lerpf(32.0, 96.0, float(i) / 21.0)
		var p0 := Vector2(bx, 127.0)
		var p2 := Vector2(clampf(bx + rng.randf_range(-32.0, 32.0), 8.0, 118.0), rng.randf_range(44.0, 84.0))
		_draw_blade_px(buf, sz, p0, p0.lerp(p2, 0.5), p2, 2.6, c_root, c_leaf, c_tip)
	for f in range(5):
		var fx: float = lerpf(28.0, 100.0, float(f) / 4.0) + rng.randf_range(-6.0, 6.0)
		var fy: float = rng.randf_range(26.0, 58.0)
		_draw_blade_px(buf, sz, Vector2(lerpf(48.0, 80.0, float(f) / 4.0), 127.0), Vector2(fx, lerpf(fy, 127.0, 0.5)), Vector2(fx, fy), 2.2, c_root, c_leaf, c_leaf)
		for dy in range(-8, 9):
			for dx in range(-8, 9):
				var d: float = sqrt(float(dx * dx + dy * dy))
				if d <= 7.2:
					var px: int = clampi(int(fx) + dx, 0, sz - 1)
					var py: int = clampi(int(fy) + dy, 0, sz - 1)
					var col: Color = c_core.lerp(c_petal, clampf((d - 2.0) / 2.2, 0.0, 1.0))
					var cov: float = clampf((7.2 - d) / 1.4, 0.0, 1.0)
					var idx: int = (py * sz + px) * 4
					buf[idx] = int(col.r * 255.0)
					buf[idx + 1] = int(col.g * 255.0)
					buf[idx + 2] = int(col.b * 255.0)
					buf[idx + 3] = int(cov * 255.0)
	_dilate_alpha_bleed(buf, sz, 3)
	var img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, buf)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_grass_clump_mesh(width: float, height: float) -> ArrayMesh:
	# 3-card intersecting star clump (0, 60, 120 deg) with slight outward top flare for 3D volume
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw: float = width * 0.5
	var lean: float = width * 0.12

	for k in range(3):
		var ang: float = float(k) * (PI / 3.0)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var perp := Vector3(-sin(ang), 0.0, cos(ang)) * lean * (1.0 if k % 2 == 0 else -1.0)

		var bl := -dir * hw
		var br :=  dir * hw
		var tl := -dir * (hw * 1.10) + Vector3(0.0, height, 0.0) + perp
		var tr :=  dir * (hw * 1.10) + Vector3(0.0, height, 0.0) + perp

		# Upward normals ensure seamless terrain lighting without harsh dark X-card seams
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(bl)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, 1.0))
		st.add_vertex(br)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(tr)

		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, 1.0))
		st.add_vertex(bl)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(1.0, 0.0))
		st.add_vertex(tr)
		st.set_normal(Vector3.UP)
		st.set_uv(Vector2(0.0, 0.0))
		st.add_vertex(tl)

	return st.commit()


func _make_ps1_grass_shader_mat(tex: Texture2D, sway_amp: float = 0.09) -> ShaderMaterial:
	var sh := Shader.new()
	if OS.has_feature("web"):
		# Static grass on WebGL2 (zero per-vertex wind trig every frame!)
		sh.code = """shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	if (tex.a < 0.38) {
		discard;
	}
	ALBEDO = tex.rgb * COLOR.rgb;
	ROUGHNESS = 0.97;
	SPECULAR = 0.0;
}
"""
		var sm_g := ShaderMaterial.new()
		sm_g.shader = sh
		sm_g.set_shader_parameter("albedo_tex", tex)
		return sm_g
	sh.code = """shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float sway_amp = 0.09;

void vertex() {
	float bend = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.6);
	vec3 wpos = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float phase = TIME * 1.85 + wpos.x * 0.21 + wpos.z * 0.18;
	VERTEX.x += sin(phase) * sway_amp * bend;
	VERTEX.z += cos(phase * 0.82) * sway_amp * 0.65 * bend;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	if (tex.a < 0.38) {
		discard;
	}
	ALBEDO = tex.rgb * COLOR.rgb;
	ROUGHNESS = 0.97;
	SPECULAR = 0.0;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("albedo_tex", tex)
	sm.set_shader_parameter("sway_amp", sway_amp)
	return sm


func _scatter_ps1_grass_multimeshes(terrain_mi: MeshInstance3D) -> void:
	if terrain_mi == null or terrain_mi.mesh == null:
		return
	var arrays: Array = terrain_mi.mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var has_idx: bool = not indices.is_empty()
	var tri_count: int = (indices.size() / 3) if has_idx else (verts.size() / 3)
	if tri_count <= 0:
		return

	var gxform: Transform3D = terrain_mi.global_transform
	var gbasis: Basis = gxform.basis

	# Build 6 distinct PS1 grass, leafy bush & wildflower species!
	var species_names := ["tuft_low", "tall_stealth", "bush_twig", "reeds", "bush_leafy", "yellow_flowers"]
	var meshes: Array[ArrayMesh] = [
		_build_grass_clump_mesh(1.66, 0.86),
		_build_grass_clump_mesh(1.98, 1.62),
		_build_grass_clump_mesh(2.16, 1.78),
		_build_grass_clump_mesh(1.64, 2.00),
		_build_grass_clump_mesh(2.02, 1.44),
		_build_grass_clump_mesh(1.12, 0.82),
	]
	var mats: Array[ShaderMaterial] = [
		_make_ps1_grass_shader_mat(_generate_ps1_grass_texture("tuft_low", 501), 0.06),
		_make_ps1_grass_shader_mat(_generate_ps1_grass_texture("tall_stealth", 502), 0.11),
		_make_ps1_grass_shader_mat(_generate_ps1_grass_texture("bush_twig", 503), 0.07),
		_make_ps1_grass_shader_mat(_generate_ps1_grass_texture("reeds", 504), 0.13),
		_make_ps1_grass_shader_mat(_generate_ps1_leafy_bush_texture(505), 0.05),
		_make_ps1_grass_shader_mat(_generate_ps1_yellow_flower_texture(506), 0.08),
	]
	# Tighter distance cull for smooth 60 FPS on gl_compatibility (stealth-only ultra-light on Chrome iGPU!)
	var is_web_grass: bool = OS.has_feature("web")
	var vis_ranges := [22.0, 30.0, 32.0, 28.0, 30.0, 20.0] if is_web_grass else [56.0, 82.0, 88.0, 80.0, 84.0, 54.0]

	# 8x8 spatial chunk buckets across the 1024m x 1024m playable valley (128m per chunk!)
	const GRID_N := 8
	const HALF_MAP := 512.0
	const CHUNK_SZ := 128.0
	var chunk_xforms: Array = []
	var chunk_colors: Array = []
	for _c in range(GRID_N * GRID_N):
		chunk_xforms.append([[], [], [], [], [], []])
		chunk_colors.append([[], [], [], [], [], []])

	stealth_grass_grid.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261222

	var total_placed: int = 0
	var sample_attempts: int = 2800 if is_web_grass else 58000
	for _i in range(sample_attempts):
		var ti: int = rng.randi() % tri_count
		var i0: int = indices[ti * 3] if has_idx else (ti * 3)
		var i1: int = indices[ti * 3 + 1] if has_idx else (ti * 3 + 1)
		var i2: int = indices[ti * 3 + 2] if has_idx else (ti * 3 + 2)

		var a: Vector3 = verts[i0]
		var b: Vector3 = verts[i1]
		var c: Vector3 = verts[i2]
		# Uniform random barycentric sample on triangle
		var r1: float = rng.randf()
		var r2: float = rng.randf()
		if r1 + r2 > 1.0:
			r1 = 1.0 - r1
			r2 = 1.0 - r2
		var p: Vector3 = gxform * (a + (b - a) * r1 + (c - a) * r2)

		# Keep inside playable 1km valley, above water, below high snowline
		if absf(p.x) > 475.0 or absf(p.z) > 475.0:
			continue
		if p.y < 10.35 or p.y > 76.0:
			continue
		# Godot uses CW front-face winding so (b-a).cross(c-a) points downward; use absf(n.y)!
		var n: Vector3 = (gbasis * (b - a).cross(c - a)).normalized()
		if absf(n.y) < 0.76:
			continue

		# Keep immediate bonfire center, exact spawn spot & handcrafted Zone exclusions clear of meadow grass!
		var d_vill: float = Vector2(p.x - 110.0, p.z - 70.0).length()
		if d_vill < 14.0:
			continue
		if Vector2(p.x - SPAWN_X, p.z - SPAWN_Z).length() < 9.5:
			continue
		var in_zone_excl: bool = false
		for ex in zone_grass_exclusions:
			var dx_e: float = p.x - ex.x
			var dz_e: float = p.z - ex.y
			if dx_e * dx_e + dz_e * dz_e < ex.z * ex.z:
				in_zone_excl = true
				break
		if in_zone_excl:
			continue

		# Natural Far Cry Primal clumping wave (creates dense stealth patches + grassy meadows)
		var clump: float = sin(p.x * 0.068 + 0.4) * cos(p.z * 0.068 - 0.5) + sin((p.x - p.z) * 0.032) * 0.48
		if clump < -0.65 and rng.randf() < 0.65:
			continue

		# Pick species by biome, elevation & clumping (including chunky leafy pixel bushes & yellow flowers!)
		var by_map: float = -p.z
		var is_wet: bool = (p.y < 14.5) or (p.x < 75.0 and by_map < -140.0 and p.y < 18.0)
		var sp_idx: int = 0
		if is_wet and rng.randf() < 0.58:
			sp_idx = 3  # Riverbank / marsh reeds
		elif clump > 0.34:
			var roll: float = rng.randf()
			sp_idx = 4 if roll < 0.28 else (2 if roll < 0.54 else 1)  # Chunky leafy bush + twig bush + tall stealth grass
		elif clump > -0.05 and rng.randf() < 0.36:
			sp_idx = 1  # Mid-density tall grass
		elif rng.randf() < 0.085:
			sp_idx = 5  # Bright golden-yellow wildflower pops!
		else:
			sp_idx = 0  # Low/medium spiky meadow tufts everywhere
		if is_web_grass and (sp_idx == 0 or sp_idx == 5):
			continue

		var cx: int = clampi(int(floor((p.x + HALF_MAP) / CHUNK_SZ)), 0, GRID_N - 1)
		var cz: int = clampi(int(floor((p.z + HALF_MAP) / CHUNK_SZ)), 0, GRID_N - 1)
		var cidx: int = cz * GRID_N + cx
		var chunk_ox: float = -HALF_MAP + (float(cx) + 0.5) * CHUNK_SZ
		var chunk_oz: float = -HALF_MAP + (float(cz) + 0.5) * CHUNK_SZ

		var scl_xz: float = rng.randf_range(0.80, 1.38)
		var scl_y: float = rng.randf_range(0.82, 1.32)
		var yaw: float = rng.randf_range(0.0, TAU)
		var tilt_x: float = rng.randf_range(-0.10, 0.10)
		var tilt_z: float = rng.randf_range(-0.10, 0.10)
		var basis := Basis.from_euler(Vector3(tilt_x, yaw, tilt_z)).scaled(Vector3(scl_xz, scl_y, scl_xz))
		# Store transform local to chunk center so visibility_range_end & frustum culling work accurately!
		var xform := Transform3D(basis, Vector3(p.x - chunk_ox, p.y - 0.12, p.z - chunk_oz))

		# Subtle per-clump earthy tint variation (olive, golden-dry, shaded moss)
		var shade: float = rng.randf_range(0.84, 1.16)
		var warm: float = rng.randf_range(0.92, 1.10)
		var inst_col := Color(shade * warm, shade, shade * (2.0 - warm), 1.0)

		chunk_xforms[cidx][sp_idx].append(xform)
		chunk_colors[cidx][sp_idx].append(inst_col)
		total_placed += 1

		# Register tall stealth grass, twiggy shrubs & chunky leafy bushes into 4m spatial stealth grid
		if sp_idx == 1 or sp_idx == 2 or sp_idx == 4:
			var cell := Vector2i(int(floor(p.x * 0.25)), int(floor(p.z * 0.25)))
			if not stealth_grass_grid.has(cell):
				stealth_grass_grid[cell] = []
			stealth_grass_grid[cell].append(Vector2(p.x, p.z))

	var grass_root := Node3D.new()
	grass_root.name = "PS1_Grass_Field"
	add_child(grass_root)

	var mm_nodes: int = 0
	for cidx in range(GRID_N * GRID_N):
		var cx_i: int = cidx % GRID_N
		var cz_i: int = cidx / GRID_N
		var chunk_ox: float = -HALF_MAP + (float(cx_i) + 0.5) * CHUNK_SZ
		var chunk_oz: float = -HALF_MAP + (float(cz_i) + 0.5) * CHUNK_SZ
		for sp_idx in range(6):
			var xf_list: Array = chunk_xforms[cidx][sp_idx]
			if xf_list.is_empty():
				continue
			var col_list: Array = chunk_colors[cidx][sp_idx]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = meshes[sp_idx]
			mm.instance_count = xf_list.size()
			for j in range(xf_list.size()):
				mm.set_instance_transform(j, xf_list[j])
				mm.set_instance_color(j, col_list[j])

			var mmi := MultiMeshInstance3D.new()
			mmi.name = "Grass_%s_C%02d" % [species_names[sp_idx], cidx]
			mmi.position = Vector3(chunk_ox, 0.0, chunk_oz)
			mmi.multimesh = mm
			mmi.material_override = mats[sp_idx]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.visibility_range_end = vis_ranges[sp_idx]
			mmi.visibility_range_end_margin = 16.0
			grass_root.add_child(mmi)
			mm_nodes += 1

	print("PS1 GRASS READY: total_clumps=", total_placed, " multimesh_chunks=", mm_nodes, " stealth_cells=", stealth_grass_grid.size())


func _is_pos_in_stealth_grass(px: float, pz: float) -> bool:
	var cx: int = int(floor(px * 0.25))
	var cz: int = int(floor(pz * 0.25))
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if stealth_grass_grid.has(key):
				var pts: Array = stealth_grass_grid[key]
				for pt in pts:
					if (pt as Vector2).distance_squared_to(Vector2(px, pz)) <= 3.4:
						return true
	return false


func _grass_density_at(px: float, pz: float) -> int:
	var cx: int = int(floor(px * 0.25))
	var cz: int = int(floor(pz * 0.25))
	var cnt: int = 0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if stealth_grass_grid.has(key):
				cnt += (stealth_grass_grid[key] as Array).size()
	return cnt
