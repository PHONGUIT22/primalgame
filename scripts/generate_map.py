import bpy
import bmesh
import math
import os
import random
import shutil
from mathutils import Vector, Euler

# ==============================================================================
# PRIMAL PS1 — COMPACT HIGH-DETAIL OROS VALLEY (1024m x 1024m + 360° BACKDROP)
# Phase 2 Overhaul:
#   - Playable Valley: 1024m x 1024m @ GRID_RES=280 (~3.66m/quad — 4.3x denser!)
#   - Separate 360° Snow Mountain Backdrop Ring (r=455m..1650m, ~4.6k tris, no collision)
#   - Far Cry Primal verticality: stepped cliff ridges, Hunter's Overlook right near spawn,
#     deep carved Oros River gorge, terraced Red-Rock Canyon mesas & 6 tight biomes
#   - Clustered prehistoric trees, cliff boulders & undergrowth cover
# ==============================================================================

OUTPUT_DIR = r"D:\UIT\NamBonUIT\primalps1"
PROPS_BLEND = os.path.join(OUTPUT_DIR, "blender", "primal_props.blend")
BLEND_PATH = os.path.join(OUTPUT_DIR, "blender", "primal_map.blend")
BASE_TERRAIN_EXPORT = os.path.join(OUTPUT_DIR, "exports", "base_terrain.glb")
BACKDROP_EXPORT = os.path.join(OUTPUT_DIR, "exports", "backdrop_mountains.glb")
LEGACY_PROPS_EXPORT = os.path.join(OUTPUT_DIR, "exports", "map_legacy_props.glb")
GODOT_ASSETS_DIR = os.path.join(OUTPUT_DIR, "demo_godot", "assets")
GODOT_BASE_TERRAIN = os.path.join(GODOT_ASSETS_DIR, "base_terrain.glb")
GODOT_BACKDROP = os.path.join(GODOT_ASSETS_DIR, "backdrop_mountains.glb")
GODOT_LEGACY_PROPS = os.path.join(GODOT_ASSETS_DIR, "map_legacy_props.glb")
RENDER_TOPDOWN = os.path.join(OUTPUT_DIR, "renders", "preview_map_topdown.png")
RENDER_OVERVIEW = os.path.join(OUTPUT_DIR, "renders", "preview_map.png")
RENDER_VISTA = os.path.join(OUTPUT_DIR, "renders", "preview_map_vista.png")

os.makedirs(os.path.dirname(BLEND_PATH), exist_ok=True)
os.makedirs(os.path.dirname(BASE_TERRAIN_EXPORT), exist_ok=True)
os.makedirs(GODOT_ASSETS_DIR, exist_ok=True)
os.makedirs(os.path.dirname(RENDER_OVERVIEW), exist_ok=True)

PLAYABLE_SIZE = 1024.0             # 1.024 km x 1.024 km dense playable valley
HALF_PLAYABLE = PLAYABLE_SIZE * 0.5 # 512.0m
GRID_RES = 280                     # 3.66m/quad crisp PS1 terrain (~156k tris)
BACKDROP_INNER_R = 455.0           # Overlaps playable edge seamlessly
BACKDROP_OUTER_R = 1650.0          # Towering 360-deg snow peaks on horizon
WATER_LEVEL = 10.0

BAYER_4X4 = [
    [0,  8,  2, 10],
    [12, 4, 14,  6],
    [3, 11,  1,  9],
    [15, 7, 13,  5],
]


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def clamp01(v):
    return max(0.0, min(1.0, v))


def smoothstep(e0, e1, x):
    if abs(e1 - e0) < 1e-6:
        return 1.0 if x >= e1 else 0.0
    t = clamp01((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a * (1.0 - t) + b * t


def lerp3(c1, c2, t):
    return (
        c1[0] + (c2[0] - c1[0]) * t,
        c1[1] + (c2[1] - c1[1]) * t,
        c1[2] + (c2[2] - c1[2]) * t,
    )


def quantize_ps1(c, x, y, levels=14):
    # Smooth continuous color (no Bayer checkerboard dithering)
    return clamp01(c)


# ==============================================================================
# DETERMINISTIC MULTI-OCTAVE & RIDGED NOISE (TUNED FOR 1 KM PLAYABLE DENSITY)
# ==============================================================================

def fbm_noise(x, y):
    return (
        math.sin(x * 0.0082 + 0.7) * math.cos(y * 0.0076 - 0.4) * 1.00
        + math.sin(x * 0.0185 - y * 0.0155 + 1.4) * 0.52
        + math.cos(x * 0.0390 + y * 0.0355 - 0.9) * 0.25
        + math.sin(x * 0.0820 - y * 0.0740 + 2.1) * 0.11
    )


def ridged_noise(x, y):
    """Domain-warped ridge noise for crisp hillsides, rocky spurs & canyons."""
    wx = x + math.sin(y * 0.0085 + 0.8) * 72.0 + math.cos((x - y) * 0.0068) * 42.0
    wy = y + math.cos(x * 0.0090 - 1.1) * 72.0 + math.sin((x + y) * 0.0062) * 42.0

    a1 = 1.0 - abs(math.sin(wx * 0.0105 + 0.4) * math.cos(wy * 0.0095 - 0.7))
    a2 = 1.0 - abs(math.sin((wx * 0.80 - wy * 0.60) * 0.0175 + 1.2) * math.cos((wx * 0.60 + wy * 0.80) * 0.0162 - 0.5))
    a3 = 1.0 - abs(math.sin((wx * 0.35 + wy * 0.93) * 0.0340 - 0.9) * math.cos((wx * 0.93 - wy * 0.35) * 0.0320 + 1.6))
    a4 = 1.0 - abs(math.sin(wx * 0.062 + wy * 0.054 + 0.3))
    return clamp01((a1 ** 1.8) * 0.42 + (a2 ** 1.8) * 0.30 + (a3 ** 1.7) * 0.18 + (a4 ** 1.6) * 0.10)


def backdrop_ridged_noise(x, y):
    """Broad alpine ridge noise for the towering 360-degree outer snow mountain backdrop."""
    wx = x + math.sin(y * 0.0032 + 0.8) * 180.0
    wy = y + math.cos(x * 0.0034 - 1.1) * 180.0
    a1 = 1.0 - abs(math.sin(wx * 0.0040 + 0.4) * math.cos(wy * 0.0036 - 0.7))
    a2 = 1.0 - abs(math.sin((wx * 0.80 - wy * 0.60) * 0.0068 + 1.2) * math.cos((wx * 0.60 + wy * 0.80) * 0.0064 - 0.5))
    a3 = 1.0 - abs(math.sin(wx * 0.014 + wy * 0.012 + 0.3))
    return clamp01((a1 ** 1.7) * 0.50 + (a2 ** 1.7) * 0.32 + (a3 ** 1.6) * 0.18)


# ==============================================================================
# RIVER NETWORK, GEOTHERMAL POOLS, PEAT MARSH LAGOONS & BIOME WEIGHTS (1 KM)
# ==============================================================================

def main_river_x(y):
    """Meandering Oros River cutting North -> Central Lake -> SW Marsh."""
    return -24.0 + 66.0 * math.sin(y * 0.0074 + 0.34) + 0.10 * y


def trib_river_y(x):
    """Eastern tributary flowing from Geothermal Hot Springs westward into the Central River."""
    return 78.0 + 22.0 * math.sin((x - 35.0) * 0.022) + 0.05 * (x - 35.0)


CENTRAL_LAKE = (-8.0, 14.0, 64.0, 76.0)      # (cx, cy, rx, ry)
CENTRAL_ISLAND = (-12.0, 18.0, 24.0)         # (cx, cy, r)

# 3 Elevated Geothermal Volcanic Hot Spring Pools (East / NE)
HOT_SPRINGS = [
    ("HotSpring_Turquoise_Main",  265.0,  102.0, 28.0, 22.0, 27.0, 30.8),
    ("HotSpring_Amber_East",      345.0,   42.0, 24.0, 19.0, 31.0, 34.8),
    ("HotSpring_Geyser_North",    238.0,  192.0, 22.0, 18.0, 29.0, 32.8),
]

# 3 Prehistoric Peat Marsh Bog Lagoons (South / SW Wetlands)
MARSH_LAGOONS = [
    (-145.0, -275.0, 56.0, 42.0),
    (-245.0, -205.0, 48.0, 38.0),
    ( -48.0, -332.0, 44.0, 34.0),
]


def dist_to_segment(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    l2 = vx * vx + vy * vy
    if l2 < 1e-6:
        return math.hypot(px - ax, py - ay)
    t = clamp01((wx * vx + wy * vy) / l2)
    return math.hypot(px - (ax + t * vx), py - (ay + t * vy))


def river_distance(x, y):
    d_main = 1e9
    if -490.0 < y < 490.0:
        d_main = abs(x - main_river_x(y))
        if y < -420.0:
            d_main = math.hypot(d_main, -420.0 - y)
        elif y > 430.0:
            d_main = math.hypot(d_main, y - 430.0)

    d_trib = 1e9
    if 15.0 < x < 310.0:
        ty = trib_river_y(x)
        d_trib = abs(y - ty)
        if x < 35.0:
            d_trib = math.hypot(d_trib, 35.0 - x)
        elif x > 265.0:
            d_trib = math.hypot(d_trib, x - 265.0)
    return min(d_main, d_trib)


def get_biome_weights(x, y):
    nw = fbm_noise(x * 0.85, y * 0.85) * 42.0
    wx, wy = x + nw * 0.65, y - nw * 0.55
    r = math.hypot(wx, wy)

    # Outer Glacial Tundra & Snow Foothill Ring
    w_tundra = smoothstep(350.0, 465.0, r)
    inner = 1.0 - w_tundra

    # Central Mammoth Steppe & River Plains (core heart)
    r_center = math.hypot(wx * 0.95, wy * 0.92)
    w_plains_core = 1.0 - smoothstep(175.0, 290.0, r_center)

    # 1. West / NW: Giant Redwood & Pine Taiga
    w_taiga = smoothstep(-55.0, -185.0, wx) * smoothstep(-160.0, -30.0, wy) * (1.0 - w_plains_core * 0.72)
    # 2. South / SW: Prehistoric Peat Marsh
    w_marsh = smoothstep(95.0, -50.0, wx) * smoothstep(-105.0, -215.0, wy) * (1.0 - w_plains_core * 0.55)
    # 3. East / NE: Geothermal Volcanic Hot Springs & Basalt Ridge
    w_volcanic = smoothstep(100.0, 210.0, wx) * smoothstep(-85.0, 40.0, wy) * (1.0 - w_plains_core * 0.72)
    # 4. SE: Red-Rock Canyon & Karst Mesas
    w_canyon = smoothstep(70.0, 185.0, wx) * smoothstep(-35.0, -145.0, wy) * (1.0 - w_plains_core * 0.68)

    w_plains = max(0.08, w_plains_core + max(0.0, 1.0 - (w_taiga + w_marsh + w_volcanic + w_canyon)))

    w_plains *= inner
    w_taiga *= inner
    w_marsh *= inner
    w_volcanic *= inner
    w_canyon *= inner

    tot = w_plains + w_taiga + w_marsh + w_volcanic + w_canyon + w_tundra + 1e-6
    return {
        "plains":   w_plains / tot,
        "taiga":    w_taiga / tot,
        "marsh":    w_marsh / tot,
        "volcanic": w_volcanic / tot,
        "canyon":   w_canyon / tot,
        "tundra":   w_tundra / tot,
    }


def dominant_biome(x, y):
    bw = get_biome_weights(x, y)
    return max(bw, key=bw.get)


# ==============================================================================
# PLAYABLE VERTICALITY: NEAR-SPAWN CLIFFS, OVERLOOKS, DIVIDING RIDGES & BACKDROP
# ==============================================================================

# Zone 1: North Glacier Canyon Spine (Blender X, Y, target_floor_z, floor_half_width)
# Leads smoothly from North Meadow -> Ice Arch Chokepoint -> Overhanging Cathedral -> Glacial Cave Basin!
GLACIER_CANYON_SPINE = [
    (  26.0, 232.0, 25.0, 12.0),  # P0: Approach from North Meadow (frost transition)
    (  12.0, 272.0, 30.5,  8.5),  # P1: Chokepoint Ice Arch Gate (tight sightline blocker)
    ( -16.0, 310.0, 36.0, 10.5),  # P2: S-bend inside towering overhanging glacier walls
    ( -50.0, 344.0, 41.5,  9.5),  # P3: Narrow sky-slit cathedral corridor
    ( -84.0, 374.0, 46.5, 14.0),  # P4: Hero Vista clearing (Stag skull & antler altar)
    (-112.0, 396.0, 49.0, 16.5),  # P5: Frozen Basin & Deep Glacier Ice Cave
]

# Natural dividing ridgelines that block cross-biome sightlines (preventing "flat pizza" map look!)
# Each ridge: (ax, ay, bx, by, height, half_width, sharpness)
DIVIDING_RIDGES = [
    # North Glacier Wall West & East flanks (forces player through Ice Arch P1 or River Gorge)
    (-220.0, 252.0,  -36.0, 268.0, 36.0, 44.0, 1.35),
    (  92.0, 248.0,  250.0, 220.0, 34.0, 46.0, 1.30),
    # SE Red-Rock Canyon sightline barrier separating dry red mesas from green center & volcanic NE
    ( 118.0, -142.0, 265.0, -78.0, 30.0, 38.0, 1.25),
    # East Volcanic Ridge framing the Hot Springs basin
    ( 195.0,   12.0, 255.0, 165.0, 26.0, 36.0, 1.25),
    # West Taiga Fore-Ridge giving Misty Pine Forest a shadowed enclosed hillside feel
    (-148.0,  -68.0,-168.0, 168.0, 28.0, 42.0, 1.22),
]

# Manual Zone Exclusions: skip legacy auto-scattered trees/rocks/caves inside handcrafted Godot zones!
# Each entry: ("zone_id", kind, params...)
MANUAL_ZONE_EXCLUSIONS = [
    ("zone_glacier_canyon", "canyon_spine", 42.0),          # 42m corridor around GLACIER_CANYON_SPINE
    ("zone_glacier_canyon", "circle", -105.0, 392.0, 56.0), # Glacial Cave Basin
    ("zone_glacier_canyon", "circle",   12.0, 272.0, 34.0), # Ice Arch Chokepoint Gate
]


def glacier_canyon_query(x, y):
    """Return (min_dist_to_spine, interp_target_z, interp_half_w, progress_0_to_1)."""
    best_d = 1e9
    best_z = 30.0
    best_w = 10.0
    best_prog = 0.0
    n_seg = len(GLACIER_CANYON_SPINE) - 1
    for i in range(n_seg):
        ax, ay, az, aw = GLACIER_CANYON_SPINE[i]
        bx, by, bz, bw = GLACIER_CANYON_SPINE[i + 1]
        vx, vy = bx - ax, by - ay
        l2 = vx * vx + vy * vy
        t = clamp01(((x - ax) * vx + (y - ay) * vy) / max(l2, 1e-6))
        px, py = ax + t * vx, ay + t * vy
        d = math.hypot(x - px, y - py)
        if d < best_d:
            best_d = d
            best_z = lerp(az, bz, t)
            best_w = lerp(aw, bw, t)
            best_prog = (i + t) / float(n_seg)
    return best_d, best_z, best_w, best_prog


def is_in_manual_zone_exclusion(x, y, extra_margin=0.0):
    for spec in MANUAL_ZONE_EXCLUSIONS:
        kind = spec[1]
        if kind == "canyon_spine":
            d, _, _, _ = glacier_canyon_query(x, y)
            if d < spec[2] + extra_margin:
                return True
        elif kind == "circle":
            cx, cy, rad = spec[2], spec[3], spec[4]
            if math.hypot(x - cx, y - cy) < rad + extra_margin:
                return True
    return False


# Interior dramatic hills, bluffs, overlooks & terraced canyon mesas inside playable 1 km!
# Format: (x, y, height, rx, ry, sharpness, flat_top_ratio)
PLAYABLE_LANDMARKS = [
    # --- HERO NEAR-SPAWN FAR CRY PRIMAL VERTICALITY (within 45m-140m of spawn!) ---
    ( 168.0,  -72.0,  21.0,  42.0,  58.0, 1.25, 0.72),  # East Hunter's Overlook Bluff (right beside spawn!)
    ( 138.0,   42.0,  25.0,  50.0,  42.0, 1.30, 0.68),  # NE River Escarpment overlooking Oros River & Island
    ( -92.0,  -32.0,  27.0,  48.0,  66.0, 1.25, 0.74),  # West River Gorge Cliff (bold silhouette across river)
    (  32.0, -168.0,  19.0,  46.0,  40.0, 1.20, 0.75),  # South Trail Rocky Hill

    # --- MID-VALLEY HUNTING RIDGES & TERRACED MESAS ---
    ( 268.0, -210.0,  52.0,  86.0,  72.0, 1.05, 0.68),  # SE Red-Rock Canyon Mesa 1 (flat-topped sandstone!)
    ( 178.0, -298.0,  44.0,  74.0,  68.0, 1.05, 0.68),  # SE Red-Rock Canyon Mesa 2
    (-275.0,  125.0,  46.0,  96.0,  86.0, 1.18, 0.78),  # West Giant Taiga Ridge
    ( 332.0,  148.0,  60.0,  82.0,  76.0, 1.32, 0.85),  # East Volcanic Basalt Cone
    (-195.0,  305.0,  54.0,  86.0,  74.0, 1.28, 0.82),  # NW Glacier West Shoulder
    ( 185.0,  295.0,  52.0,  84.0,  76.0, 1.25, 0.80),  # NE Foothill Spur
    (-315.0,  -65.0,  38.0,  78.0,  84.0, 1.20, 0.78),  # West Pine Escarpment
    (  78.0,  255.0,  32.0,  58.0,  52.0, 1.24, 0.72),  # North Valley Sentinel Hill (East of Glacier Gate)
]


def _build_backdrop_alpine_peaks():
    """Asymmetric multi-layered mountain massifs & oriented ridgelines (breaks the 18-dumpling ring!).
    Format: (cx, cy, height, rx, ry, rot_rad, sharpness)
    """
    peaks = []
    # (angle_deg, radius, height, rx_along_ridge, ry_cross_ridge, ridge_tilt_deg, sharpness)
    massif_specs = [
        # --- HERO NORTH GLACIER CATHEDRAL (Dominant iconic landmark seen from Spawn!) ---
        (  94, 1260, 680, 390, 195,  14, 1.75),  # Grand North Glacier Horn (Twin-spire massif)
        ( 106, 1080, 520, 290, 155, -22, 1.85),  # NW Razor Spire right above Glacier Canyon!
        (  79, 1140, 495, 310, 160,  28, 1.70),  # NE Glacial Buttress
        (  99,  820, 255, 210, 125, -10, 1.65),  # Mid-ground Glacier Fore-Crag framing canyon exit
        (  84,  860, 225, 190, 120,  18, 1.60),  # Mid-ground East Ice Shoulder
        ( 116, 1390, 560, 360, 185, -30, 1.68),  # Far NW Alpine Cathedral

        # --- EAST / NE VOLCANIC & JAGGED BASALT CRAGS (Asymmetric staggered ridges) ---
        (  54, 1180, 430, 340, 175,  45, 1.62),
        (  32,  960, 285, 250, 145,  65, 1.55),
        (  12, 1340, 460, 380, 200,  82, 1.65),
        ( -14, 1060, 330, 290, 165, 102, 1.50),

        # --- SOUTH / SE SANDSTONE & LOWER HORIZON RIDGES (Lets sunlight flood valley!) ---
        ( -42, 1280, 365, 390, 210, 132, 1.42),
        ( -72, 1120, 295, 350, 195, 162, 1.38),
        (-102, 1320, 340, 410, 220,   8, 1.40),
        (-134, 1160, 310, 360, 190,  38, 1.45),

        # --- WEST / NW BROAD TAIGA MOUNTAINS & DISTANT PEAKS ---
        (-162, 1290, 420, 390, 210,  70, 1.55),
        ( 168, 1020, 290, 280, 155,  96, 1.52),
        ( 148, 1320, 490, 370, 190, 125, 1.68),
        ( 132,  940, 275, 235, 135, 140, 1.62),

        # --- OUTER HORIZON SILHOUETTE RANGE (2nd layer depth behind main passes) ---
        (  68, 1520, 540, 440, 230,  22, 1.55),
        ( 128, 1540, 510, 420, 220, -35, 1.58),
        ( -26, 1500, 390, 450, 240, 115, 1.40),
    ]
    for deg, rad, ph, rx, ry, tilt_deg, sh in massif_specs:
        a = math.radians(deg)
        peaks.append((math.cos(a) * rad, math.sin(a) * rad, ph, rx, ry, math.radians(tilt_deg), sh))
    return peaks


BACKDROP_PEAKS = _build_backdrop_alpine_peaks()


# ==============================================================================
# TRIBAL CAMPS, CAVES & TRAILS (COMPACT 1 KM LAYOUT)
# ==============================================================================
CAMPS = [
    # --- A. CENTRAL PLAINS & RIVER VALLEY (7 tight settlements) ---
    ("Village_Central_Heart",      110.0,  -70.0, 22.0, "central_village"),
    ("Hut_Central_Island",         -12.0,   18.0, 14.0, "island_hut"),
    ("Hut_River_WestBank",         -88.0,  -85.0, 18.0, "plains_hamlet"),
    ("Hut_Central_NorthMeadow",     36.0,  142.0, 18.0, "plains_hamlet"),
    ("Hut_Central_SouthPlains",     26.0, -225.0, 18.0, "plains_small"),
    ("Hut_Plains_WestGrove",      -165.0,   75.0, 18.0, "plains_hamlet"),
    ("Hut_Plains_EastSteppe",      215.0,  -95.0, 18.0, "plains_small"),

    # --- B. SNOW FOOTHILL BONE-HUT CAMPS (4 major camps) ---
    ("Foothill_North_Chief",        18.0,  385.0, 24.0, "foothill_chief"),
    ("Foothill_NorthWest_Camp",   -305.0,  285.0, 20.0, "foothill_huts"),
    ("Foothill_NorthEast_Camp",    298.0,  280.0, 20.0, "foothill_pyre"),
    ("Foothill_SouthWest_Camp",   -305.0, -285.0, 20.0, "foothill_huts"),
]

CAVES = [
    ("Cave_RedRock_Canyon",   235.0, -225.0, 15.0),
    ("Cave_North_Glacier",   -114.0,  398.0, 22.0),
    ("Cave_West_Redwood",    -360.0,  140.0, 15.0),
    ("Cave_East_Obsidian",    365.0,  125.0, 15.0),
]

TRAIL_PATHS = [
    # Main North-South Spine through Central Village -> North Meadow -> Glacier Canyon Gate!
    [(26.0, -225.0), (110.0, -70.0), (36.0, 142.0), (26.0, 232.0), (12.0, 272.0)],
    # Glacier Canyon Interior Frost Path -> Frozen Basin Cave
    [(12.0, 272.0), (-16.0, 310.0), (-50.0, 344.0), (-84.0, 374.0), (-112.0, 396.0)],
    # North River East Branch to Chief Camp
    [(36.0, 142.0), (42.0, 275.0), (18.0, 385.0)],
    # East-West Spine across River
    [(-305.0, 285.0), (-165.0, 75.0), (-88.0, -85.0), (110.0, -70.0), (215.0, -95.0)],
    # NE Hot Springs & SE Canyon Spokes
    [(110.0, -70.0), (265.0, 102.0), (298.0, 280.0)],
    [(110.0, -70.0), (235.0, -225.0)],
    # Short footpath climbing up to the East Hunter's Overlook Bluff!
    [(110.0, -70.0), (138.0, -92.0), (168.0, -72.0)],
]

PLAYER_SPAWN = (110.0, -96.0)


def dist_to_trail(x, y):
    best = 1e9
    for path in TRAIL_PATHS:
        for i in range(len(path) - 1):
            ax, ay = path[i]
            bx, by = path[i + 1]
            d = dist_to_segment(x, y, ax, ay, bx, by)
            if d < best:
                best = d
    return best


def raw_height(x, y):
    n = fbm_noise(x, y)
    rg = ridged_noise(x, y)
    bw = get_biome_weights(x, y)
    r = math.hypot(x, y)

    # 1. Expressive rolling valley floor with real verticality per biome!
    h_plains   = 21.0 + n * 7.5 + rg * 6.5
    h_taiga    = 30.0 + n * 12.0 + rg * 15.0
    h_marsh    = WATER_LEVEL + 2.2 + n * 2.6
    h_volcanic = 29.0 + n * 9.5 + rg * 16.0
    h_canyon   = 28.0 + n * 10.0 + (math.floor((n + 1.5) * 2.6) * 4.5)  # Terraced sandstone steps
    h_tundra   = 44.0 + smoothstep(355.0, 510.0, r) * 58.0 + n * 12.0 + rg * 22.0

    base_h = (
        h_plains * bw["plains"]
        + h_taiga * bw["taiga"]
        + h_marsh * bw["marsh"]
        + h_volcanic * bw["volcanic"]
        + h_canyon * bw["canyon"]
        + h_tundra * bw["tundra"]
    )

    # 2. Near-Spawn Overlooks, River Bluffs & Interior Terraced Mesas
    peak_sum = 0.0
    for px, py, ph, rx, ry, sharp, flat_ratio in PLAYABLE_LANDMARKS:
        dx = (x - px) / rx
        dy = (y - py) / ry
        d2 = dx * dx + dy * dy
        if d2 < 2.25:
            d = math.sqrt(d2)
            falloff = max(0.0, 1.0 - smoothstep(0.0, 1.50, d)) ** sharp
            crag = 0.86 + 0.24 * rg
            contrib = ph * falloff * crag
            # Crisp terraced plateau top (ideal for Far Cry Primal overlooks & mesas!)
            if contrib > ph * flat_ratio:
                contrib = ph * flat_ratio + (contrib - ph * flat_ratio) * 0.22
            peak_sum = max(peak_sum, contrib)

    h = base_h + peak_sum

    # 2b. Inter-Biome Sightline-Blocking Dividing Ridges (with trail passes carved smoothly!)
    d_tr_raw = dist_to_trail(x, y)
    pass_mask = smoothstep(8.0, 24.0, d_tr_raw)  # Keeps every trail pass walkable (<30 deg)!
    ridge_add = 0.0
    for ax, ay, bx, by, rh, rhw, rsharp in DIVIDING_RIDGES:
        dr = dist_to_segment(x, y, ax, ay, bx, by)
        if dr < rhw * 1.45:
            rt = max(0.0, 1.0 - smoothstep(0.0, rhw * 1.45, dr)) ** rsharp
            ridge_add = max(ridge_add, rh * rt * (0.80 + 0.35 * rg))
    h += ridge_add * pass_mask

    # 3. Gentle perimeter rise near playable boundary (meets Alpine Backdrop seamlessly without square seam!)
    rim_t = smoothstep(415.0, 520.0, r)
    if rim_t > 0.0:
        h += (48.0 + 32.0 * rg) * (rim_t ** 1.25)
    # Tuck outer square corners (>512m radius) gently below circular backdrop overlap so no square edge shows!
    corner_tuck = smoothstep(505.0, 620.0, r)
    if corner_tuck > 0.0:
        h -= 34.0 * corner_tuck

    # 4. Carve Deep Meandering Oros River Gorge + Central Lake & Lush Island
    if -495.0 < y < 495.0:
        rx_riv = main_river_x(y)
        d_riv = abs(x - rx_riv)
        len_mask = (1.0 - smoothstep(420.0, 485.0, y)) * smoothstep(-485.0, -410.0, y)
        riv_w = 24.0 + 6.0 * math.sin(y * 0.018)
        if d_riv < riv_w * 2.6 and len_mask > 0.01:
            bank_carve = (1.0 - smoothstep(riv_w * 0.55, riv_w * 2.4, d_riv)) * len_mask
            target_bank = WATER_LEVEL + 4.0 + max(0.0, y - 220.0) * 0.025
            h = lerp(h, min(h, target_bank), bank_carve * 0.80)
            bed_carve = (1.0 - smoothstep(riv_w * 0.30, riv_w * 1.05, d_riv)) * len_mask
            h = lerp(h, WATER_LEVEL - 4.4, bed_carve)

    # Central Oxbow Lake & Island
    lx, ly, lrx, lry = CENTRAL_LAKE
    ld = math.hypot((x - lx) / lrx, (y - ly) / lry) + fbm_noise(x * 1.3, y * 1.3) * 0.14
    if ld < 1.50:
        lake_t = 1.0 - smoothstep(0.62, 1.45, ld)
        h = lerp(h, WATER_LEVEL - 4.2, lake_t * 0.92)
    ix, iy, ir = CENTRAL_ISLAND
    idist = math.hypot(x - ix, y - iy) + fbm_noise(x * 1.8, y * 1.8) * 4.5
    if idist < ir * 1.50:
        isl_t = 1.0 - smoothstep(ir * 0.52, ir * 1.45, idist)
        h = lerp(h, WATER_LEVEL + 6.0 + n * 1.4, isl_t)

    # 5. Eastern Tributary from Hot Springs -> Central River
    if 20.0 < x < 285.0:
        ty = trib_river_y(x)
        d_tr = abs(y - ty)
        t_mask = smoothstep(20.0, 55.0, x) * (1.0 - smoothstep(240.0, 282.0, x))
        tw = 13.5
        if d_tr < tw * 2.6 and t_mask > 0.01:
            bank_t = (1.0 - smoothstep(tw * 0.50, tw * 2.4, d_tr)) * t_mask
            h = lerp(h, min(h, WATER_LEVEL + 4.2), bank_t * 0.80)
            bed_t = (1.0 - smoothstep(tw * 0.30, tw * 1.05, d_tr)) * t_mask
            h = lerp(h, WATER_LEVEL - 3.2, bed_t)

    # 6. SW Prehistoric Peat Marsh Bog Lagoons
    for mx, my, mrx, mry in MARSH_LAGOONS:
        md = math.hypot((x - mx) / mrx, (y - my) / mry) + fbm_noise(x * 1.6, y * 1.6) * 0.24
        if md < 1.48:
            mt = 1.0 - smoothstep(0.55, 1.42, md)
            h = lerp(h, WATER_LEVEL - 2.2, mt * 0.90)

    # 7. East Geothermal Hot Springs Terraces
    for _, hx, hy, hrx, hry, wz, rz in HOT_SPRINGS:
        hd = math.hypot((x - hx) / hrx, (y - hy) / hry) + fbm_noise(x * 2.0, y * 2.0) * 0.20
        if hd < 1.90:
            rim_t = 1.0 - smoothstep(0.95, 1.85, hd)
            h = lerp(h, rz, rim_t * 0.88)
            pool_t = 1.0 - smoothstep(0.55, 1.02, hd)
            h = lerp(h, wz - 3.0, pool_t)

    # 8. Zone 1 North Glacier Canyon Floor + Solid Flanking Shoulders (for overhanging ice kit!)
    dc, cz_target, cw, cprog = glacier_canyon_query(x, y)
    if dc < 56.0:
        # Raised terrain shoulders flanking both sides (14m..46m from spine) so modular ice walls embed deeply!
        shoulder_in = smoothstep(cw * 0.85, cw * 1.75, dc)
        shoulder_out = 1.0 - smoothstep(cw * 2.4, 54.0, dc)
        shoulder_boost = (20.0 + 14.0 * rg) * shoulder_in * shoulder_out * smoothstep(0.05, 0.22, cprog)
        h += shoulder_boost
        # Smooth walkable frozen canyon floor right along the spine!
        floor_blend = 1.0 - smoothstep(cw * 0.55, cw * 1.35, dc)
        # Subtle natural snowdrift undulation on canyon floor (+-0.45m)
        drift = math.sin(x * 0.14 + y * 0.11) * 0.40
        h = lerp(h, cz_target + drift, floor_blend * 0.94)

    # Crisp geological strata steps on cliffs & hillsides (skip inside smooth glacier floor)
    if 28.0 < h < 130.0 and dc > cw * 1.2:
        h += math.sin(h * 0.24) * 1.35

    return h


# Tight POI pads so villages sit on solid ground without flattening surrounding cliffs!
POI_PADS = []
for cname, cx, cy, fr, ckind in CAMPS:
    th = raw_height(cx, cy)
    if ckind == "central_village":
        th = max(th, 23.0)
        POI_PADS.append((PLAYER_SPAWN[0], PLAYER_SPAWN[1], 9.0, th - 0.6))
    elif ckind == "island_hut":
        th = max(th, WATER_LEVEL + 6.0)
    elif "foothill" in ckind:
        th = max(th, 54.0)
    else:
        th = max(th, WATER_LEVEL + 7.5)
    POI_PADS.append((cx, cy, fr, th))

for cname, cx, cy, fr in CAVES:
    POI_PADS.append((cx, cy, fr, max(raw_height(cx, cy), WATER_LEVEL + 12.0)))


def get_height(x, y):
    h = raw_height(x, y)
    for cx, cy, fr, target_h in POI_PADS:
        d = math.hypot(x - cx, y - cy)
        if d < fr * 1.65:
            blend = 1.0 - smoothstep(fr * 0.65, fr * 1.65, d)
            h = lerp(h, target_h, blend)
    return h


def get_backdrop_height(x, y):
    """Asymmetric multi-layered alpine mountain horizon (crisp jagged massifs, zero uniform cones!)."""
    r = math.hypot(x, y)
    rg = backdrop_ridged_noise(x, y)
    # Secondary fine jagged ridge octave for crisp rocky spines
    fine_rg = 1.0 - abs(math.sin((x * 0.0092 + y * 0.0065) + rg * 2.8))
    crag_mix = clamp01(rg * 0.68 + (fine_rg ** 1.5) * 0.32)

    # Match playable edge around r=475..520 seamlessly, then rise asymmetrically (higher in North!)
    base_edge = raw_height(
        x * min(1.0, 495.0 / max(r, 1.0)),
        y * min(1.0, 495.0 / max(r, 1.0)),
    )
    north_bias = lerp(0.62, 1.28, smoothstep(-0.6, 0.85, y / max(r, 1.0)))
    rise_t = smoothstep(495.0, 1520.0, r)
    wall_h = (155.0 + 215.0 * crag_mix) * north_bias * (rise_t ** 1.18)

    peak_sum = 0.0
    for px, py, ph, rx, ry, rot_rad, sharp in BACKDROP_PEAKS:
        ox = x - px
        oy = y - py
        ca, sa = math.cos(rot_rad), math.sin(rot_rad)
        lx = (ox * ca + oy * sa) / rx
        ly = (-ox * sa + oy * ca) / ry
        d2 = lx * lx + ly * ly
        if d2 < 2.40:
            # Anisotropic ridge spine: sharp perpendicular drop, jagged elongated crest!
            d = math.sqrt(d2)
            falloff = max(0.0, 1.0 - smoothstep(0.0, 1.55, d)) ** sharp
            spine = max(0.0, 1.0 - abs(ly) * 0.88) ** 1.35
            crag = 0.62 + 0.58 * crag_mix + 0.22 * spine
            contrib = ph * falloff * crag
            peak_sum = max(peak_sum, contrib)

    # Sink inner overlap rim slightly (-6m) below playable rim so it blends smoothly without Z-fighting
    inner_dip = (1.0 - smoothstep(460.0, 515.0, r)) * -6.0
    return base_edge + wall_h + peak_sum * smoothstep(485.0, 640.0, r) + inner_dip


# ==============================================================================
# PS1 PIXELATED TERRAIN, WATER & HOT SPRING TEXTURES
# ==============================================================================

def make_ps1_detail_image(name, mode="terrain", size=64, seed=42):
    if name in bpy.data.images:
        return bpy.data.images[name]
    rng = random.Random(seed)
    img = bpy.data.images.new(name, width=size, height=size, alpha=False)
    pixels = [0.0] * (size * size * 4)
    coarse = [[rng.random() for _ in range(16)] for _ in range(16)]

    def sample_c(u, v):
        x0, y0 = int(u) % 16, int(v) % 16
        x1, y1 = (x0 + 1) % 16, (y0 + 1) % 16
        fx, fy = u - math.floor(u), v - math.floor(v)
        return ((coarse[y0][x0] * (1 - fx) + coarse[y0][x1] * fx) * (1 - fy)
                + (coarse[y1][x0] * (1 - fx) + coarse[y1][x1] * fx) * fy)

    for y in range(size):
        for x in range(size):
            u, v = x / size, y / size
            cn = sample_c(u * 16.0, v * 16.0)
            hi = rng.uniform(-0.11, 0.11)
            idx = (y * size + x) * 4

            if mode == "terrain":
                strata = math.sin((u * 4.0 + v * 6.0) * math.pi + cn * 4.0) * 0.14
                g = clamp01(0.80 + (cn - 0.5) * 0.42 + strata + hi)
                r = quantize_ps1(g * 1.02, x, y, levels=12)
                gr = quantize_ps1(g * 1.00, x, y, levels=12)
                b = quantize_ps1(g * 0.96, x, y, levels=12)
            elif mode == "water":
                wave = math.sin(v * math.pi * 12.0 + math.sin(u * math.pi * 4.0) * 2.5 + cn * 3.0)
                t = clamp01(0.45 + wave * 0.30 + (cn - 0.5) * 0.35 + hi * 0.5)
                r = quantize_ps1(lerp(0.05, 0.22, t), x, y, levels=10)
                gr = quantize_ps1(lerp(0.14, 0.38, t), x, y, levels=10)
                b = quantize_ps1(lerp(0.22, 0.48, t), x, y, levels=10)
            elif mode == "hotspring":
                wave = math.sin((u * 8.0 + v * 8.0) * math.pi + cn * 4.5)
                t = clamp01(0.48 + wave * 0.26 + (cn - 0.5) * 0.35)
                r = quantize_ps1(lerp(0.06, 0.32, t), x, y, levels=10)
                gr = quantize_ps1(lerp(0.48, 0.84, t), x, y, levels=10)
                b = quantize_ps1(lerp(0.56, 0.88, t), x, y, levels=10)
            elif mode == "marsh_water":
                wave = math.sin((u * 6.0 - v * 9.0) * math.pi + cn * 3.5)
                t = clamp01(0.45 + wave * 0.24 + (cn - 0.5) * 0.32)
                r = quantize_ps1(lerp(0.09, 0.19, t), x, y, levels=10)
                gr = quantize_ps1(lerp(0.13, 0.24, t), x, y, levels=10)
                b = quantize_ps1(lerp(0.08, 0.14, t), x, y, levels=10)
            else:
                g = quantize_ps1(clamp01(0.85 + hi), x, y, levels=10)
                r, gr, b = g, g, g

            pixels[idx] = r
            pixels[idx + 1] = gr
            pixels[idx + 2] = b
            pixels[idx + 3] = 1.0

    img.pixels.foreach_set(pixels)
    img.pack()
    return img


def make_terrain_ps1_mat():
    name = "Mat_Oros_Terrain_PS1"
    if name in bpy.data.materials:
        return bpy.data.materials[name]

    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links
    bsdf = nodes.get("Principled BSDF")

    img = make_ps1_detail_image("Tex_Oros_Terrain_128", mode="terrain", size=128, seed=77)
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = 'Linear'
    tex.location = (-560, 260)

    vcol = nodes.new("ShaderNodeVertexColor")
    vcol.layer_name = "Col"
    vcol.location = (-560, 40)

    mix = nodes.new("ShaderNodeMix")
    mix.data_type = 'RGBA'
    mix.blend_type = 'MULTIPLY'
    mix.inputs["Factor"].default_value = 1.0
    mix.location = (-260, 180)

    links.new(tex.outputs["Color"], mix.inputs["A"])
    links.new(vcol.outputs["Color"], mix.inputs["B"])
    links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])

    bsdf.inputs["Roughness"].default_value = 0.96
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.0
    return mat


def make_water_mat(mat_name, tex_name, mode, seed, emissive=0.0):
    if mat_name in bpy.data.materials:
        return bpy.data.materials[mat_name]
    mat = bpy.data.materials.new(name=mat_name)
    mat.use_nodes = True
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links
    bsdf = nodes.get("Principled BSDF")

    img = make_ps1_detail_image(tex_name, mode=mode, size=128, seed=seed)
    tex = nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = 'Linear'
    tex.location = (-360, 200)
    links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if emissive > 0.0 and "Emission Color" in bsdf.inputs:
        links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
        bsdf.inputs["Emission Strength"].default_value = emissive

    bsdf.inputs["Roughness"].default_value = 0.28
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.42
    return mat


# ==============================================================================
# BUILD PLAYABLE TERRAIN + SEPARATE 360-DEG ALPINE BACKDROP + WATERS
# ==============================================================================

def compute_terrain_vertex_color(co, normal, fire_positions, is_backdrop=False):
    x, y, z = co.x, co.y, co.z
    slope = 1.0 - max(0.0, normal.z)
    n = fbm_noise(x * 1.4, y * 1.4)
    r = math.hypot(x, y)
    bw = get_biome_weights(x, y)

    col_plains_g = (0.20, 0.48, 0.13)
    col_plains_y = (0.46, 0.44, 0.14)
    col_plains   = lerp3(col_plains_g, col_plains_y, clamp01(0.32 + n * 0.30))

    col_taiga    = (0.11, 0.30, 0.10)
    col_marsh    = (0.15, 0.29, 0.15)
    col_volc_g   = (0.35, 0.33, 0.30)
    col_volc_sul = (0.78, 0.66, 0.24)
    col_volcanic = lerp3(col_volc_g, col_volc_sul, smoothstep(-0.30, 0.35, n))

    col_canyon   = (0.62, 0.28, 0.13)
    col_tundra   = (0.56, 0.62, 0.60)

    col_dirt     = (0.50, 0.33, 0.17)
    col_mud      = (0.28, 0.24, 0.15)
    col_cliff    = (0.40, 0.33, 0.28)
    col_cliff_rd = (0.66, 0.27, 0.13)
    col_cliff_vl = (0.24, 0.22, 0.25)
    col_snow     = (0.96, 0.96, 0.98)

    col = (
        col_plains[0] * bw["plains"] + col_taiga[0] * bw["taiga"] + col_marsh[0] * bw["marsh"]
        + col_volcanic[0] * bw["volcanic"] + col_canyon[0] * bw["canyon"] + col_tundra[0] * bw["tundra"],
        col_plains[1] * bw["plains"] + col_taiga[1] * bw["taiga"] + col_marsh[1] * bw["marsh"]
        + col_volcanic[1] * bw["volcanic"] + col_canyon[1] * bw["canyon"] + col_tundra[1] * bw["tundra"],
        col_plains[2] * bw["plains"] + col_taiga[2] * bw["taiga"] + col_marsh[2] * bw["marsh"]
        + col_volcanic[2] * bw["volcanic"] + col_canyon[2] * bw["canyon"] + col_tundra[2] * bw["tundra"],
    )

    if not is_backdrop:
        # Hot spring travertine mineral rims
        for _, hx, hy, hrx, hry, _, _ in HOT_SPRINGS:
            hd = math.hypot((x - hx) / hrx, (y - hy) / hry) + fbm_noise(x * 2.2, y * 2.2) * 0.20
            if hd < 1.95:
                rim_c = 1.0 - smoothstep(0.75, 1.90, hd)
                col = lerp3(col, (0.86, 0.72, 0.34), rim_c * 0.90)

        # Wet riverbanks & marsh edges
        d_riv = river_distance(x, y)
        wet_t = (1.0 - smoothstep(14.0, 40.0, d_riv)) * (1.0 - smoothstep(WATER_LEVEL + 1.5, WATER_LEVEL + 9.0, z))
        if z < WATER_LEVEL + 3.5 and bw["marsh"] > 0.25:
            wet_t = max(wet_t, 0.65)
        col = lerp3(col, col_mud, clamp01(wet_t))

        # Tight narrow trails & village centers (so spawn isn't drowned in flat dirt!)
        d_tr = dist_to_trail(x, y)
        trail_t = 1.0 - smoothstep(3.5, 9.5, d_tr)
        for _, cx, cy, fr, ckind in CAMPS:
            dc = math.hypot(x - cx, y - cy)
            camp_col_t = 1.0 - smoothstep(fr * 0.45, fr * 0.95, dc)
            if "foothill" in ckind:
                col = lerp3(col, (0.50, 0.42, 0.30), clamp01(camp_col_t * 0.70))
            else:
                trail_t = max(trail_t, camp_col_t * 0.75)
        col = lerp3(col, col_dirt, clamp01(trail_t * 0.80))

    # Steep cliff rock faces
    cliff_t = smoothstep(0.16, 0.34, slope)
    if is_backdrop:
        # High-contrast alpine granite/slate dark faces so snow peaks look jagged & heroic!
        rock_col = lerp3((0.23, 0.27, 0.34), (0.34, 0.31, 0.30), smoothstep(0.2, -0.6, y / max(r, 1.0)))
    else:
        rock_col = lerp3(col_cliff, col_cliff_rd, clamp01(bw["canyon"] * 1.3))
        rock_col = lerp3(rock_col, col_cliff_vl, clamp01(bw["volcanic"] * 0.95))
    col = lerp3(col, rock_col, cliff_t)

    # Alpine snow caps & frosted high foothills
    if is_backdrop:
        # Lower snowline on North Glacier peaks, higher on warm South ranges!
        north_snow_shift = lerp(55.0, -35.0, smoothstep(-0.5, 0.75, y / max(r, 1.0)))
        snow_line = 155.0 + north_snow_shift + n * 24.0
        snow_alt_t = smoothstep(snow_line - 22.0, snow_line + 58.0, z)
        # Keep dark jagged rock exposed on sheer alpine faces (slope > 0.30)!
        snow_slope_mask = 1.0 - smoothstep(0.22, 0.40, slope)
        gully_snow = smoothstep(-0.10, 0.55, fbm_noise(x * 0.008, y * 0.008) + backdrop_ridged_noise(x, y) * 0.45)
        snow_t = clamp01(snow_alt_t * (0.14 + 0.72 * snow_slope_mask + 0.22 * gully_snow))
        col = lerp3(col, (0.94, 0.97, 1.00), snow_t)
    else:
        snow_line = 108.0 + n * 16.0
        snow_alt_t = smoothstep(snow_line - 18.0, snow_line + 42.0, z)
        foothill_frost = smoothstep(420.0, 560.0, r) * smoothstep(-0.20, 0.50, n) * 0.65
        snow_slope_mask = 1.0 - smoothstep(0.28, 0.48, slope)
        gully_snow = smoothstep(-0.20, 0.45, fbm_noise(x * 1.6, y * 1.6))
        snow_t = clamp01(max(foothill_frost, snow_alt_t * (0.24 + 0.56 * snow_slope_mask + 0.26 * gully_snow)))
        col = lerp3(col, col_snow, snow_t)

        # Zone 1 Glacier Canyon packed frost & icy blue-white snow floor!
        dc, _, cw, cprog = glacier_canyon_query(x, y)
        if dc < 52.0:
            canyon_frost = (1.0 - smoothstep(cw * 0.8, 48.0, dc)) * smoothstep(0.0, 0.24, cprog)
            # Icy cyan-tinted snow on canyon floor, deeper glacier blue along wall edges
            edge_t = smoothstep(cw * 0.35, cw * 1.35, dc)
            glacier_floor_col = lerp3((0.84, 0.92, 0.99), (0.64, 0.80, 0.94), edge_t)
            col = lerp3(col, glacier_floor_col, clamp01(canyon_frost * 0.95))

    # Subtle AO
    ao = 0.86 + 0.16 * smoothstep(8.0, 95.0, z)
    ao *= (0.90 + 0.14 * max(0.0, normal.z))
    col = (col[0] * ao, col[1] * ao, col[2] * ao)

    # Baked warm campfire glow
    if not is_backdrop:
        for fx, fy, _, frad in fire_positions:
            d = math.hypot(x - fx, y - fy)
            if d < frad:
                gt = (1.0 - d / frad) ** 1.7
                col = (
                    min(1.0, col[0] + 0.48 * gt),
                    min(1.0, col[1] + 0.20 * gt),
                    min(1.0, col[2] + 0.04 * gt),
                )

    return (clamp01(col[0]), clamp01(col[1]), clamp01(col[2]), 1.0)


def build_playable_terrain(col_terrain, fire_positions):
    bm = bmesh.new()
    step = PLAYABLE_SIZE / GRID_RES
    grid_verts = []
    for iy in range(GRID_RES + 1):
        row = []
        y = -HALF_PLAYABLE + iy * step
        for ix in range(GRID_RES + 1):
            x = -HALF_PLAYABLE + ix * step
            z = get_height(x, y)
            row.append(bm.verts.new((x, y, z)))
        grid_verts.append(row)

    for iy in range(GRID_RES):
        for ix in range(GRID_RES):
            v00 = grid_verts[iy][ix]
            v10 = grid_verts[iy][ix + 1]
            v11 = grid_verts[iy + 1][ix + 1]
            v01 = grid_verts[iy + 1][ix]
            if (ix + iy) % 2 == 0:
                bm.faces.new((v00, v10, v11))
                bm.faces.new((v00, v11, v01))
            else:
                bm.faces.new((v00, v10, v01))
                bm.faces.new((v10, v11, v01))

    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bm.verts.index_update()
    for f in bm.faces:
        f.normal_update()
        if f.normal.z < 0.0:
            f.normal_flip()
            f.normal_update()
    for v in bm.verts:
        v.normal_update()

    uv_layer = bm.loops.layers.uv.verify()
    col_layer = bm.loops.layers.color.new("Col")
    uv_scale = 0.25

    vert_colors = {v.index: compute_terrain_vertex_color(v.co, v.normal, fire_positions, is_backdrop=False) for v in bm.verts}
    for f in bm.faces:
        f.normal_update()
        steep = abs(f.normal.z) < 0.72
        for loop in f.loops:
            co = loop.vert.co
            if steep:
                if abs(f.normal.x) > abs(f.normal.y):
                    loop[uv_layer].uv = (co.y * uv_scale, co.z * uv_scale)
                else:
                    loop[uv_layer].uv = (co.x * uv_scale, co.z * uv_scale)
            else:
                loop[uv_layer].uv = (co.x * uv_scale, co.y * uv_scale)
            loop[col_layer] = vert_colors[loop.vert.index]

    mesh = bpy.data.meshes.new("Oros_Playable_Terrain")
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate(verbose=False)
    for p in mesh.polygons:
        p.use_smooth = True  # Smooth sunlit rolling hills contrasting with crisp pixel-art foliage!

    obj = bpy.data.objects.new("Oros_Playable_Terrain", mesh)
    col_terrain.objects.link(obj)
    obj.data.materials.append(make_terrain_ps1_mat())
    return obj


def build_backdrop_mountain_ring(col_backdrop):
    """Separate low-poly 360-degree asymmetric alpine mountain backdrop (no collision needed in Godot)."""
    bm = bmesh.new()
    ang_segs = 192
    rad_rings = 24
    ring_verts = []

    for ir in range(rad_rings + 1):
        t = ir / rad_rings
        # Denser rings near inner edge, wider rings out to horizon
        r = lerp(BACKDROP_INNER_R, BACKDROP_OUTER_R, t ** 1.22)
        ring = []
        for ia in range(ang_segs):
            a = 2.0 * math.pi * ia / ang_segs
            x = math.cos(a) * r
            y = math.sin(a) * r
            z = get_backdrop_height(x, y)
            ring.append(bm.verts.new((x, y, z)))
        ring_verts.append(ring)

    for ir in range(rad_rings):
        for ia in range(ang_segs):
            ia_next = (ia + 1) % ang_segs
            v00 = ring_verts[ir][ia]
            v10 = ring_verts[ir + 1][ia]
            v11 = ring_verts[ir + 1][ia_next]
            v01 = ring_verts[ir][ia_next]
            if (ir + ia) % 2 == 0:
                bm.faces.new((v00, v10, v11))
                bm.faces.new((v00, v11, v01))
            else:
                bm.faces.new((v00, v10, v01))
                bm.faces.new((v10, v11, v01))

    bm.verts.ensure_lookup_table()
    bm.faces.ensure_lookup_table()
    bm.verts.index_update()
    for f in bm.faces:
        f.normal_update()
        if f.normal.z < 0.0:
            f.normal_flip()
            f.normal_update()
    for v in bm.verts:
        v.normal_update()

    uv_layer = bm.loops.layers.uv.verify()
    col_layer = bm.loops.layers.color.new("Col")
    uv_scale = 0.08

    vert_colors = {v.index: compute_terrain_vertex_color(v.co, v.normal, [], is_backdrop=True) for v in bm.verts}
    for f in bm.faces:
        for loop in f.loops:
            co = loop.vert.co
            loop[uv_layer].uv = (co.x * uv_scale, co.y * uv_scale)
            loop[col_layer] = vert_colors[loop.vert.index]

    mesh = bpy.data.meshes.new("Oros_Backdrop_Terrain")
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate(verbose=False)
    # Crisp flat-faceted alpine faces on steep peaks so mountains look chiseled, NOT round balloons!
    for p in mesh.polygons:
        p.use_smooth = abs(p.normal.z) > 0.78

    obj = bpy.data.objects.new("Oros_Backdrop_Terrain", mesh)
    col_backdrop.objects.link(obj)
    obj.data.materials.append(make_terrain_ps1_mat())
    return obj


def build_waters(col_terrain):
    mat_river = make_water_mat("Mat_Oros_River_PS1", "Tex_Oros_Water_64", "water", seed=88)
    mat_marsh = make_water_mat("Mat_Peat_Marsh_Water_PS1", "Tex_Marsh_Water_64", "marsh_water", seed=91)
    mat_spring = make_water_mat("Mat_Geothermal_Spring_PS1", "Tex_HotSpring_64", "hotspring", seed=94, emissive=0.45)

    # 1. Main Oros River + Central Lake + East Tributary
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    steps = 96
    half_w = 38.0
    rings = []
    for i in range(steps + 1):
        y = lerp(-475.0, 475.0, i / steps)
        cx = main_river_x(y)
        rings.append((bm.verts.new((cx - half_w, y, WATER_LEVEL)),
                      bm.verts.new((cx + half_w, y, WATER_LEVEL))))
    for i in range(steps):
        vl0, vr0 = rings[i]
        vl1, vr1 = rings[i + 1]
        f = bm.faces.new((vl0, vr0, vr1, vl1))
        for loop in f.loops:
            loop[uv_layer].uv = (loop.vert.co.x * 0.10, loop.vert.co.y * 0.10)

    lx, ly, lrx, lry = CENTRAL_LAKE
    c_vert = bm.verts.new((lx, ly, WATER_LEVEL))
    lake_ring = []
    segs = 28
    for i in range(segs):
        a = 2.0 * math.pi * i / segs
        lake_ring.append(bm.verts.new((lx + math.cos(a) * (lrx * 1.15), ly + math.sin(a) * (lry * 1.15), WATER_LEVEL)))
    for i in range(segs):
        f = bm.faces.new((c_vert, lake_ring[i], lake_ring[(i + 1) % segs]))
        for loop in f.loops:
            loop[uv_layer].uv = (loop.vert.co.x * 0.10, loop.vert.co.y * 0.10)

    t_steps = 36
    t_hw = 22.0
    t_rings = []
    for i in range(t_steps + 1):
        x = lerp(25.0, 275.0, i / t_steps)
        cy = trib_river_y(x)
        t_rings.append((bm.verts.new((x, cy - t_hw, WATER_LEVEL)),
                        bm.verts.new((x, cy + t_hw, WATER_LEVEL))))
    for i in range(t_steps):
        vb0, vt0 = t_rings[i]
        vb1, vt1 = t_rings[i + 1]
        f = bm.faces.new((vb0, vb1, vt1, vt0))
        for loop in f.loops:
            loop[uv_layer].uv = (loop.vert.co.x * 0.10, loop.vert.co.y * 0.10)

    mesh = bpy.data.meshes.new("Oros_River_Water")
    bm.to_mesh(mesh)
    bm.free()
    obj_riv = bpy.data.objects.new("Oros_River_Water", mesh)
    col_terrain.objects.link(obj_riv)
    obj_riv.data.materials.append(mat_river)

    # 2. SW Peat Marsh Lagoons
    bm_m = bmesh.new()
    uv_m = bm_m.loops.layers.uv.verify()
    for mx, my, mrx, mry in MARSH_LAGOONS:
        mc = bm_m.verts.new((mx, my, WATER_LEVEL - 0.15))
        ring = []
        for i in range(24):
            a = 2.0 * math.pi * i / 24
            ring.append(bm_m.verts.new((mx + math.cos(a) * mrx * 1.40, my + math.sin(a) * mry * 1.40, WATER_LEVEL - 0.15)))
        for i in range(24):
            f = bm_m.faces.new((mc, ring[i], ring[(i + 1) % 24]))
            for loop in f.loops:
                loop[uv_m].uv = (loop.vert.co.x * 0.10, loop.vert.co.y * 0.10)
    mesh_m = bpy.data.meshes.new("Peat_Marsh_Water")
    bm_m.to_mesh(mesh_m)
    bm_m.free()
    obj_m = bpy.data.objects.new("Peat_Marsh_Water", mesh_m)
    col_terrain.objects.link(obj_m)
    obj_m.data.materials.append(mat_marsh)

    # 3. East Geothermal Hot Spring Pools
    bm_h = bmesh.new()
    uv_h = bm_h.loops.layers.uv.verify()
    for _, hx, hy, hrx, hry, wz, _ in HOT_SPRINGS:
        hc = bm_h.verts.new((hx, hy, wz))
        ring = []
        for i in range(24):
            a = 2.0 * math.pi * i / 24
            ring.append(bm_h.verts.new((hx + math.cos(a) * hrx * 1.35, hy + math.sin(a) * hry * 1.35, wz)))
        for i in range(24):
            f = bm_h.faces.new((hc, ring[i], ring[(i + 1) % 24]))
            for loop in f.loops:
                loop[uv_h].uv = (loop.vert.co.x * 0.12, loop.vert.co.y * 0.12)
    mesh_h = bpy.data.meshes.new("Geothermal_HotSpring_Water")
    bm_h.to_mesh(mesh_h)
    bm_h.free()
    obj_h = bpy.data.objects.new("Geothermal_HotSpring_Water", mesh_h)
    col_terrain.objects.link(obj_h)
    obj_h.data.materials.append(mat_spring)


# ==============================================================================
# PROP LOADING & INSTANCING HELPERS
# ==============================================================================

def append_prop_meshes():
    prop_names = [
        "Tree_Primal_Pine_01",
        "Tree_Primal_Pine_02",
        "Tree_Broadleaf_01",
        "Tree_Broadleaf_02",
        "Tree_Pine_Snow_01",
        "Tree_Pine_Snow_02",
        "Grass_Crossed",
        "Foliage_Wildflower",
        "Rock_Cliff_Boulder_01",
        "Rock_Cliff_Boulder_02",
        "Loot_Rock",
        "Loot_Branch",
        "POI_Bonfire_Pyre",
        "POI_Bone_Totem",
        "POI_Tent_Hide",
        "POI_Stake_Wood",
        "POI_Campfire",
        "POI_Rock_Cave",
        "POI_Prehistoric_Hut",
        "POI_Mammoth_Bone_Hut",
        "Prop_Reed_Clump",
        "Prop_Dead_Swamp_Tree",
        "Prop_Obsidian_Rock",
        "Prop_Mammoth_Skeleton",
        "Prop_Sleeping_Mat",
    ]
    meshes = {}
    with bpy.data.libraries.load(PROPS_BLEND, link=False) as (data_from, data_to):
        data_to.meshes = [m for m in prop_names if m in data_from.meshes]
    for m in data_to.meshes:
        if m is not None:
            meshes[m.name] = m
    # Override all 6 tree slots with Modern-Retro Alpha-Card Pixel-Art Trees (Pine, Oak, White Birch, Snow Pine)!
    meshes.update(build_alpha_card_tree_meshes())
    return meshes


def _make_bark_mat(mat_name, style="pine", seed=301):
    if mat_name in bpy.data.materials:
        return bpy.data.materials[mat_name]
    sz = 128
    rng = random.Random(seed)
    img = bpy.data.images.new(f"Tex_{mat_name}", width=sz, height=sz, alpha=False)
    pix = [0.0] * (sz * sz * 4)
    for y in range(sz):
        for x in range(sz):
            u, v = x / sz, y / sz
            idx = (y * sz + x) * 4
            if style == "birch":
                # Smooth white birch bark with organic horizontal lenticel streaks
                base = 0.88 + rng.uniform(-0.02, 0.02) - 0.05 * math.sin(v * math.pi * 6.0)
                r, g, b = base * 1.00, base * 0.99, base * 0.94
                dash_wave = math.sin(v * math.pi * 26.0 + math.sin(u * math.pi * 6.0) * 1.2)
                streak = math.sin(u * math.pi * 10.0 + math.sin(v * math.pi * 18.0) * 2.0)
                if (dash_wave > 0.86 and streak > 0.15) or (v < 0.12 and streak > -0.1):
                    d = 0.20 + rng.uniform(-0.03, 0.04)
                    r, g, b = d, d * 0.96, d * 0.90
            elif style == "oak":
                ridge = math.sin(u * math.pi * 16.0 + math.sin(v * math.pi * 4.0) * 1.6) * 0.5 + 0.5
                sub = math.sin(u * math.pi * 32.0 - v * math.pi * 8.0) * 0.12
                t = clamp01(0.32 + ridge * 0.44 + sub + rng.uniform(-0.025, 0.025))
                r = lerp(0.19, 0.42, t)
                g = lerp(0.14, 0.31, t)
                b = lerp(0.10, 0.21, t)
            else:  # pine
                ridge = math.sin(u * math.pi * 14.0 + v * 4.0) * 0.5 + 0.5
                sub = math.sin(u * math.pi * 28.0 + v * math.pi * 6.0) * 0.10
                t = clamp01(0.26 + ridge * 0.48 + sub + rng.uniform(-0.025, 0.025))
                r = lerp(0.16, 0.36, t)
                g = lerp(0.11, 0.24, t)
                b = lerp(0.08, 0.16, t)
            pix[idx]     = quantize_ps1(r, x, y, 255)
            pix[idx + 1] = quantize_ps1(g, x, y, 255)
            pix[idx + 2] = quantize_ps1(b, x, y, 255)
            pix[idx + 3] = 1.0
    img.pixels.foreach_set(pix)
    img.pack()

    mat = bpy.data.materials.new(name=mat_name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = 'Linear'
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.95
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.0
    return mat


def _make_alpha_leaf_mat(mat_name, style="pine", seed=401):
    """Crisp 64x64 RGBA pixel-art alpha-cutout branch/leaf card for dappled sunlight shadows!"""
    if mat_name in bpy.data.materials:
        return bpy.data.materials[mat_name]
    sz = 64
    rng = random.Random(seed)
    img = bpy.data.images.new(f"Tex_{mat_name}", width=sz, height=sz, alpha=True)
    pix = [0.0] * (sz * sz * 4)

    def set_px(px, py, r, g, b, a=1.0):
        if 0 <= px < sz and 0 <= py < sz:
            i = (py * sz + px) * 4
            pix[i]     = quantize_ps1(r, px, py, 14)
            pix[i + 1] = quantize_ps1(g, px, py, 14)
            pix[i + 2] = quantize_ps1(b, px, py, 14)
            pix[i + 3] = a

    def draw_cluster(cx, cy, rad, c_dark, c_mid, c_hi, density=0.82):
        ir = int(math.ceil(rad))
        for dy in range(-ir, ir + 1):
            for dx in range(-ir, ir + 1):
                d2 = dx * dx + dy * dy
                if d2 <= rad * rad and rng.random() < density:
                    # Top-lit sunlit highlight on upper pixels, deeper shadow toward bottom/center
                    lit = clamp01(0.50 + (dy / max(rad, 1.0)) * 0.42 + rng.uniform(-0.18, 0.18))
                    c = lerp3(c_dark, c_mid, lit * 1.6) if lit < 0.62 else lerp3(c_mid, c_hi, (lit - 0.62) / 0.38)
                    set_px(int(cx + dx), int(cy + dy), c[0], c[1], c[2], 1.0)

    if style in ("pine", "snow_pine"):
        # Dark central branch stem
        for y in range(4, 54):
            set_px(31, y, 0.20, 0.14, 0.09, 1.0)
            set_px(32, y, 0.24, 0.17, 0.11, 1.0)
        c_d = (0.09, 0.20, 0.08)
        c_m = (0.18, 0.36, 0.13)
        c_h = (0.34, 0.52, 0.20) if style == "pine" else (0.86, 0.91, 0.96)
        # Feathery needle fronds fanning outward with real alpha gaps for dappled sunlight!
        for b in range(26):
            by = 8 + int(b * 1.8)
            side = -1 if b % 2 == 0 else 1
            length = lerp(24.0, 9.0, clamp01((by - 8.0) / 48.0)) * rng.uniform(0.78, 1.12)
            for s in range(int(length)):
                t = s / max(length, 1.0)
                fx = 31.5 + side * s * 0.95
                fy = by + s * 0.32 + math.sin(t * 3.14) * 2.0
                draw_cluster(fx, fy, rng.uniform(2.0, 3.2), c_d, c_m, c_h, density=0.76)
    elif style == "birch":
        # Airy sunlit yellow-green birch leaf sprays (high alpha breathing room so sky glows through!)
        c_d = (0.20, 0.36, 0.12)
        c_m = (0.40, 0.58, 0.20)
        c_h = (0.68, 0.80, 0.36)
        for _ in range(38):
            ang = rng.uniform(0, math.tau)
            rad = rng.uniform(4.0, 23.0)
            cx = 32.0 + math.cos(ang) * rad * 1.05
            cy = 32.0 + math.sin(ang) * rad * 0.95
            draw_cluster(cx, cy, rng.uniform(2.6, 4.4), c_d, c_m, c_h, density=0.70)
    else:  # oak
        # Rich chunky pixel-art oak leaf clusters with warm sunlit tips & open light holes
        c_d = (0.11, 0.24, 0.08)
        c_m = (0.24, 0.44, 0.14)
        c_h = (0.48, 0.66, 0.22)
        for _ in range(44):
            ang = rng.uniform(0, math.tau)
            rad = rng.uniform(3.0, 24.0)
            cx = 32.0 + math.cos(ang) * rad * 1.05
            cy = 32.0 + math.sin(ang) * rad * 0.95
            draw_cluster(cx, cy, rng.uniform(3.0, 5.2), c_d, c_m, c_h, density=0.78)

    img.pixels.foreach_set(pix)
    img.pack()

    mat = bpy.data.materials.new(name=mat_name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = 'Linear'
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    bsdf.inputs["Roughness"].default_value = 0.92
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.0
    if hasattr(mat, "blend_method"):
        mat.blend_method = 'CLIP'
    mat.use_backface_culling = False
    return mat


def _add_tapered_limb(bm, uv_layer, p0, p1, r0, r1, segs=6, mat_idx=0):
    axis = p1 - p0
    length = axis.length
    if length < 1e-4:
        return
    z_dir = axis.normalized()
    ref = Vector((1.0, 0.0, 0.0)) if abs(z_dir.z) > 0.9 else Vector((0.0, 0.0, 1.0))
    x_dir = z_dir.cross(ref).normalized()
    y_dir = z_dir.cross(x_dir).normalized()
    ring0, ring1 = [], []
    for i in range(segs):
        a = math.tau * i / segs
        off = x_dir * math.cos(a) + y_dir * math.sin(a)
        ring0.append(bm.verts.new(p0 + off * r0))
        ring1.append(bm.verts.new(p1 + off * r1))
    for i in range(segs):
        inext = (i + 1) % segs
        f = bm.faces.new((ring0[i], ring0[inext], ring1[inext], ring1[i]))
        f.material_index = mat_idx
        f.smooth = True
        u0, u1 = i / segs, (i + 1) / segs
        for loop, uv in zip(f.loops, ((u0, 0.0), (u1, 0.0), (u1, length * 0.45), (u0, length * 0.45))):
            loop[uv_layer].uv = uv


def _add_leaf_card(bm, uv_layer, center, rot_euler, width, height, mat_idx=1):
    rot_m = rot_euler.to_matrix()
    hw, hh = width * 0.5, height * 0.5
    corners = [
        Vector((-hw, 0.0, -hh)),
        Vector(( hw, 0.0, -hh)),
        Vector(( hw, 0.0,  hh)),
        Vector((-hw, 0.0,  hh)),
    ]
    vs = [bm.verts.new(center + rot_m @ c) for c in corners]
    f = bm.faces.new(vs)
    f.material_index = mat_idx
    f.smooth = False
    for loop, uv in zip(f.loops, ((0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0))):
        loop[uv_layer].uv = uv


def _build_single_alpha_tree(mesh_name, kind, seed):
    rng = random.Random(seed)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.verify()

    if kind in ("pine", "snow_pine"):
        bark_mat = _make_bark_mat("Mat_Bark_Pine", "pine", 301)
        leaf_mat = _make_alpha_leaf_mat("Mat_Leaf_SnowPine_PS1" if kind == "snow_pine" else "Mat_Leaf_Pine_PS1", kind, 405 if kind == "snow_pine" else 401)
        h_tot = rng.uniform(5.2, 6.2)
        r_base = 0.24
        # Tall slender trunk with subtle organic curve
        pts = [Vector((0.0, 0.0, 0.0))]
        for s in range(1, 5):
            t = s / 4.0
            pts.append(Vector((math.sin(t * 2.2 + seed) * 0.14, math.cos(t * 1.9 + seed) * 0.14, h_tot * t)))
        for s in range(4):
            _add_tapered_limb(bm, uv_layer, pts[s], pts[s + 1], lerp(r_base, 0.04, s / 4.0), lerp(r_base, 0.04, (s + 1) / 4.0), segs=6, mat_idx=0)
        # 5 tiers of drooping crossed alpha-card pine boughs (open layers let sunlight through!)
        tiers = 5
        for ti in range(tiers):
            ft = ti / float(tiers - 1)
            tz = lerp(h_tot * 0.28, h_tot * 0.94, ft)
            rad = lerp(1.55, 0.45, ft)
            cards_in_tier = 6 if ti < 3 else 4
            for ci in range(cards_in_tier):
                ang = math.tau * ci / cards_in_tier + ti * 0.55 + rng.uniform(-0.2, 0.2)
                cx = math.cos(ang) * rad * 0.58
                cy = math.sin(ang) * rad * 0.58
                cw = rad * rng.uniform(1.05, 1.30)
                ch = cw * 0.85
                # Angled outward drooping card + intersecting vertical card for full 3D silhouette
                _add_leaf_card(bm, uv_layer, Vector((cx, cy, tz)), Euler((math.radians(58.0 + rng.uniform(-10, 10)), 0.0, ang + math.pi * 0.5), 'XYZ'), cw, ch, mat_idx=1)
                _add_leaf_card(bm, uv_layer, Vector((cx * 0.85, cy * 0.85, tz + 0.18)), Euler((math.radians(15.0), 0.0, ang), 'XYZ'), cw * 0.82, ch * 0.82, mat_idx=1)
        # Spire top crossed cards
        _add_leaf_card(bm, uv_layer, Vector((0.0, 0.0, h_tot + 0.25)), Euler((0.0, 0.0, 0.3), 'XYZ'), 1.15, 1.35, mat_idx=1)
        _add_leaf_card(bm, uv_layer, Vector((0.0, 0.0, h_tot + 0.25)), Euler((0.0, 0.0, 1.87), 'XYZ'), 1.15, 1.35, mat_idx=1)

    elif kind == "birch":
        # Tall slender white-bark birch with airy glowing sunlit leaf clusters!
        bark_mat = _make_bark_mat("Mat_Bark_Birch", "birch", 302)
        leaf_mat = _make_alpha_leaf_mat("Mat_Leaf_Birch_PS1", "birch", 402)
        h_tot = rng.uniform(5.4, 6.4)
        pts = [
            Vector((0.0, 0.0, 0.0)),
            Vector((0.08, -0.05, h_tot * 0.35)),
            Vector((-0.06, 0.09, h_tot * 0.72)),
            Vector((0.04, 0.04, h_tot)),
        ]
        for s in range(3):
            _add_tapered_limb(bm, uv_layer, pts[s], pts[s + 1], lerp(0.17, 0.04, s / 3.0), lerp(0.17, 0.04, (s + 1) / 3.0), segs=6, mat_idx=0)
        # Delicate upward-reaching branches + crossed airy leaf clusters
        for bi in range(6):
            ang = math.tau * bi / 6.0 + rng.uniform(-0.25, 0.25)
            bz = lerp(h_tot * 0.44, h_tot * 0.88, bi / 5.0)
            b_start = Vector((0.0, 0.0, bz))
            b_len = lerp(1.35, 0.75, bi / 5.0)
            b_end = b_start + Vector((math.cos(ang) * b_len, math.sin(ang) * b_len, b_len * 0.65))
            _add_tapered_limb(bm, uv_layer, b_start, b_end, 0.055, 0.018, segs=4, mat_idx=0)
            for k in range(3):
                rot = Euler((rng.uniform(-0.45, 0.45), rng.uniform(-0.45, 0.45), ang + k * 1.05), 'XYZ')
                _add_leaf_card(bm, uv_layer, b_end + Vector((rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), rng.uniform(-0.15, 0.25))), rot, 1.55, 1.55, mat_idx=1)
        for k in range(3):
            _add_leaf_card(bm, uv_layer, Vector((0.0, 0.0, h_tot + 0.15)), Euler((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), k * 1.05), 'XYZ'), 1.75, 1.75, mat_idx=1)

    else:  # oak / broadleaf
        bark_mat = _make_bark_mat("Mat_Bark_Oak", "oak", 303)
        leaf_mat = _make_alpha_leaf_mat("Mat_Leaf_Oak_PS1", "oak", 403)
        h_tot = rng.uniform(4.4, 5.2)
        p_mid = Vector((rng.uniform(-0.14, 0.14), rng.uniform(-0.14, 0.14), h_tot * 0.46))
        p_top = Vector((rng.uniform(-0.12, 0.12), rng.uniform(-0.12, 0.12), h_tot * 0.82))
        _add_tapered_limb(bm, uv_layer, Vector((0.0, 0.0, 0.0)), p_mid, 0.28, 0.19, segs=6, mat_idx=0)
        _add_tapered_limb(bm, uv_layer, p_mid, p_top, 0.19, 0.10, segs=6, mat_idx=0)
        for bi in range(6):
            ang = math.tau * bi / 6.0 + rng.uniform(-0.22, 0.22)
            b_start = p_mid.lerp(p_top, rng.uniform(0.30, 0.95))
            b_len = rng.uniform(1.25, 1.85)
            b_end = b_start + Vector((math.cos(ang) * b_len, math.sin(ang) * b_len, rng.uniform(0.55, 1.05)))
            _add_tapered_limb(bm, uv_layer, b_start, b_end, 0.09, 0.03, segs=5, mat_idx=0)
            for k in range(3):
                rot = Euler((rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), ang + k * 1.05), 'XYZ')
                _add_leaf_card(bm, uv_layer, b_end + Vector((rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), rng.uniform(-0.15, 0.3))), rot, 1.85, 1.80, mat_idx=1)
        for k in range(4):
            _add_leaf_card(bm, uv_layer, p_top + Vector((0.0, 0.0, 0.65)), Euler((rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), k * 0.8), 'XYZ'), 2.10, 1.95, mat_idx=1)

    mesh = bpy.data.meshes.new(mesh_name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.validate(verbose=False)
    mesh.materials.append(bark_mat)
    mesh.materials.append(leaf_mat)
    return mesh


def build_alpha_card_tree_meshes():
    return {
        "Tree_Primal_Pine_01": _build_single_alpha_tree("Tree_Primal_Pine_01", "pine", 11),
        "Tree_Primal_Pine_02": _build_single_alpha_tree("Tree_Primal_Pine_02", "pine", 22),
        "Tree_Broadleaf_01":   _build_single_alpha_tree("Tree_Broadleaf_01",   "oak", 33),
        "Tree_Broadleaf_02":   _build_single_alpha_tree("Tree_Broadleaf_02",   "birch", 44),
        "Tree_Pine_Snow_01":   _build_single_alpha_tree("Tree_Pine_Snow_01",   "snow_pine", 55),
        "Tree_Pine_Snow_02":   _build_single_alpha_tree("Tree_Pine_Snow_02",   "snow_pine", 66),
    }


def place_instance(name, mesh_data, col, pos, rot_z=0.0, scale=1.0, tilt=(0.0, 0.0)):
    obj = bpy.data.objects.new(name, mesh_data)
    col.objects.link(obj)
    obj.location = pos
    obj.rotation_euler = Euler((tilt[0], tilt[1], rot_z), 'XYZ')
    if isinstance(scale, (int, float)):
        obj.scale = (scale, scale, scale)
    else:
        obj.scale = scale
    return obj


def add_fire_light(name, pos, col, energy=2600.0, radius=2.5, color=(1.0, 0.46, 0.14)):
    ld = bpy.data.lights.new(name, type='POINT')
    ld.energy = energy
    ld.shadow_soft_size = radius
    ld.color = color
    lo = bpy.data.objects.new(name, ld)
    lo.location = pos
    col.objects.link(lo)
    return lo


def is_near_poi(x, y, buffer=8.0):
    for cx, cy, fr, _ in POI_PADS:
        if math.hypot(x - cx, y - cy) < fr + buffer:
            return True
    return False


def is_in_hotspring(x, y, margin=1.18):
    for _, hx, hy, hrx, hry, _, _ in HOT_SPRINGS:
        if math.hypot((x - hx) / (hrx * margin), (y - hy) / (hry * margin)) < 1.0:
            return True
    return False


def get_slope(x, y):
    eps = 3.5
    hx = (get_height(x + eps, y) - get_height(x - eps, y)) / (2.0 * eps)
    hy = (get_height(x, y + eps) - get_height(x, y - eps)) / (2.0 * eps)
    return math.hypot(hx, hy)


def add_empty_marker(name, pos, col, display_size=10.0, disp_type='SPHERE'):
    emp = bpy.data.objects.new(name, None)
    emp.empty_display_size = display_size
    emp.empty_display_type = disp_type
    emp.location = pos
    col.objects.link(emp)
    return emp


def build_camp(camp_name, cx, cy, ckind, props, col_camps, rng):
    cz = get_height(cx, cy)

    if ckind == "central_village":
        place_instance(f"{camp_name}_Pyre", props["POI_Bonfire_Pyre"], col_camps, (cx, cy, cz - 0.15), 0.25, 1.30)
        add_fire_light(f"{camp_name}_Light", (cx, cy, cz + 6.0), col_camps, energy=4400.0, radius=3.5)

        hut_specs = [
            (-14.0,  -3.5, "POI_Prehistoric_Hut", 1.45),
            (-11.5,  12.0, "POI_Prehistoric_Hut", 1.35),
            ( 15.0,  -2.0, "POI_Prehistoric_Hut", 1.50),
            ( 13.0,  13.5, "POI_Prehistoric_Hut", 1.35),
            (-17.5, -14.5, "POI_Tent_Hide",       1.30),
            ( 19.5,   6.0, "POI_Tent_Hide",       1.25),
        ]
        for idx, (ox, oy, key, scl) in enumerate(hut_specs):
            hx, hy = cx + ox, cy + oy
            hz = get_height(hx, hy) - 0.15
            rot_z = math.atan2(cy - hy, cx - hx) + math.pi * 0.5
            place_instance(f"{camp_name}_Hut_{idx+1}", props[key], col_camps, (hx, hy, hz), rot_z, scl)
            # Place a cozy makeshift sleeping mat inside the rear of each hut/tent!
            if "Prop_Sleeping_Mat" in props:
                # Doorway faces local -Y; rear interior is local +Y rotated by rot_z -> (-sin(rot_z), cos(rot_z))
                mx = hx - math.sin(rot_z) * (0.85 * scl)
                my = hy + math.cos(rot_z) * (0.85 * scl)
                place_instance(f"{camp_name}_HutMat_{idx+1}", props["Prop_Sleeping_Mat"], col_camps,
                               (mx, my, get_height(mx, my) + 0.02), rot_z, 1.05)

        fx, fy = cx - 9.0, cy - 9.5
        place_instance(f"{camp_name}_SideFire", props["POI_Campfire"], col_camps, (fx, fy, get_height(fx, fy)), 0.0, 1.20)
        # Outdoor hunter bedroll beside the side campfire
        if "Prop_Sleeping_Mat" in props:
            bmx, bmy = fx - 2.4, fy + 1.8
            place_instance(f"{camp_name}_CampMat_1", props["Prop_Sleeping_Mat"], col_camps,
                           (bmx, bmy, get_height(bmx, bmy) + 0.02), math.atan2(fy - bmy, fx - bmx) + math.pi * 0.5, 1.08)

        for side in (-1.0, 1.0):
            bx, by = cx + side * 7.5, cy - 14.5
            place_instance(f"{camp_name}_Totem_{int(side+2)}", props["POI_Bone_Totem"], col_camps,
                           (bx, by, get_height(bx, by) - 0.1), side * 0.25, 1.25)

        # Towering Stone-Age ancient trees framing village edge (1.7-1.9x monumental scale!)
        frame_trees = [
            (cx - 25.0, cy + 18.0, "Tree_Broadleaf_01",   3.6, 0.4),
            (cx + 27.0, cy + 20.0, "Tree_Primal_Pine_01", 4.2, 1.8),
            (cx - 29.0, cy -  5.0, "Tree_Primal_Pine_02", 4.3, 2.9),
            (cx + 30.0, cy -  7.0, "Tree_Broadleaf_02",   3.5, 4.1),
            (cx - 23.0, cy - 24.0, "Tree_Primal_Pine_01", 3.9, 1.1),
            (cx + 24.0, cy - 22.0, "Tree_Broadleaf_01",   3.4, 5.2),
        ]
        for idx, (tx, ty, tkey, tscl, trot) in enumerate(frame_trees):
            place_instance(f"{camp_name}_Tree_{idx+1}", props[tkey], col_camps,
                           (tx, ty, get_height(tx, ty) - 0.6), trot, tscl)

        # Protective tribal sharpened-stake palisade along North-West wild perimeter
        for k in range(10):
            ang = lerp(math.pi * 0.55, math.pi * 1.18, k / 9.0)
            sx = cx + math.cos(ang) * 23.5
            sy = cy + math.sin(ang) * 23.5
            place_instance(f"{camp_name}_Stake_{k+1:02d}", props["POI_Stake_Wood"], col_camps,
                           (sx, sy, get_height(sx, sy) - 0.25), ang + math.pi * 0.5, rng.uniform(1.35, 1.65),
                           tilt=(math.cos(ang) * 0.22, math.sin(ang) * 0.22))

        for i in range(65):
            ang = rng.uniform(0, 2.0 * math.pi)
            rr = rng.uniform(9.5, 34.0)
            gx, gy = cx + math.cos(ang) * rr, cy + math.sin(ang) * rr
            if abs(gx - cx) < 4.5 and gy < cy:
                continue
            fkey = "Foliage_Wildflower" if i % 4 == 0 else "Grass_Crossed"
            fscl = rng.uniform(0.95, 1.45) if fkey == "Foliage_Wildflower" else rng.uniform(1.8, 3.0)
            place_instance(f"{camp_name}_Flora_{i:02d}", props[fkey], col_camps,
                           (gx, gy, get_height(gx, gy) - 0.12), rng.uniform(0, 6.28), fscl)
        return

    if ckind == "island_hut":
        place_instance(f"{camp_name}_Fire", props["POI_Campfire"], col_camps, (cx, cy, cz), 0.0, 1.25)
        add_fire_light(f"{camp_name}_Light", (cx, cy, cz + 2.5), col_camps, energy=2000.0)
        place_instance(f"{camp_name}_Hut_1", props["POI_Prehistoric_Hut"], col_camps,
                       (cx - 7.0, cy + 4.5, get_height(cx - 7.0, cy + 4.5) - 0.15), -0.6, 1.40)
        place_instance(f"{camp_name}_Tent_1", props["POI_Tent_Hide"], col_camps,
                       (cx + 7.0, cy + 4.0, get_height(cx + 7.0, cy + 4.0) - 0.15), 0.8, 1.30)
        if "Prop_Sleeping_Mat" in props:
            # Sleeping mats inside island hut & beside fire
            for m_idx, (mx, my, mrot) in enumerate((
                (cx - 6.3, cy + 5.5, -0.6),
                (cx + 2.8, cy - 2.6, 2.3),
            )):
                place_instance(f"{camp_name}_SleepingMat_{m_idx+1}", props["Prop_Sleeping_Mat"], col_camps,
                               (mx, my, get_height(mx, my) + 0.02), mrot, 1.05)
        return

    is_foothill = "foothill" in ckind
    if ckind in ("foothill_chief", "foothill_pyre"):
        pscl = 1.55 if ckind == "foothill_chief" else 1.30
        place_instance(f"{camp_name}_Pyre", props["POI_Bonfire_Pyre"], col_camps, (cx, cy, cz - 0.15), rng.uniform(0, 6.28), pscl)
        add_fire_light(f"{camp_name}_Light", (cx, cy, cz + 6.0), col_camps, energy=4200.0, radius=3.5)
    else:
        place_instance(f"{camp_name}_Campfire", props["POI_Campfire"], col_camps, (cx, cy, cz), 0.0, 1.30)
        add_fire_light(f"{camp_name}_Light", (cx, cy, cz + 2.6), col_camps, energy=2000.0, radius=2.0)

    if ckind == "foothill_chief":
        huts = ["POI_Mammoth_Bone_Hut", "POI_Mammoth_Bone_Hut", "POI_Mammoth_Bone_Hut", "POI_Tent_Hide"]
        hut_r = 16.0
    elif is_foothill:
        huts = ["POI_Mammoth_Bone_Hut", "POI_Mammoth_Bone_Hut", "POI_Tent_Hide"]
        hut_r = 13.5
    elif ckind == "plains_hamlet":
        huts = ["POI_Prehistoric_Hut", "POI_Prehistoric_Hut", "POI_Tent_Hide"]
        hut_r = 13.0
    else:
        huts = ["POI_Prehistoric_Hut", "POI_Tent_Hide"]
        hut_r = 11.0

    for i, hkey in enumerate(huts):
        ang = 2.0 * math.pi * i / len(huts) + rng.uniform(-0.18, 0.18)
        hx, hy = cx + math.cos(ang) * hut_r, cy + math.sin(ang) * hut_r
        hz = get_height(hx, hy) - 0.15
        rot_z = math.atan2(cy - hy, cx - hx) + math.pi * 0.5
        scl = rng.uniform(1.35, 1.60) if "Hut" in hkey else rng.uniform(1.20, 1.40)
        place_instance(f"{camp_name}_Hut_{i+1}", props[hkey], col_camps, (hx, hy, hz), rot_z, scl)
        # Put a makeshift woven sleeping mat inside every outpost hut/tent!
        if "Prop_Sleeping_Mat" in props:
            mx = hx - math.sin(rot_z) * (0.85 * scl)
            my = hy + math.cos(rot_z) * (0.85 * scl)
            place_instance(f"{camp_name}_HutMat_{i+1}", props["Prop_Sleeping_Mat"], col_camps,
                           (mx, my, get_height(mx, my) + 0.02), rot_z, 1.05)

    gate_ang = math.atan2(-cy, -cx)

    # 2-3 makeshift outdoor sleeping mats arranged around every enemy outpost campfire!
    if "Prop_Sleeping_Mat" in props:
        n_mats = 3 if is_foothill else 2
        mat_r = 5.4 if ckind in ("foothill_chief", "foothill_pyre") else 3.8
        for m_i in range(n_mats):
            mang = gate_ang + math.pi * 0.45 + m_i * (math.tau / (n_mats + 0.8)) + rng.uniform(-0.15, 0.15)
            mx = cx + math.cos(mang) * mat_r
            my = cy + math.sin(mang) * mat_r
            mrot = math.atan2(cy - my, cx - mx) + math.pi * 0.5 + rng.uniform(-0.22, 0.22)
            place_instance(f"{camp_name}_OutpostMat_{m_i+1}", props["Prop_Sleeping_Mat"], col_camps,
                           (mx, my, get_height(mx, my) + 0.02), mrot, rng.uniform(1.02, 1.15))

    # Menacing tribal spike palisade & bone-totem gate facing the valley center!
    ring_r = hut_r + (7.5 if is_foothill else 5.5)
    stake_n = 18 if is_foothill else 10
    for k in range(stake_n):
        ang = gate_ang + math.pi * 0.18 + (math.tau - math.pi * 0.36) * (k / max(stake_n - 1, 1))
        sx = cx + math.cos(ang) * ring_r
        sy = cy + math.sin(ang) * ring_r
        st_scl = rng.uniform(1.45, 1.85) if is_foothill else rng.uniform(1.20, 1.50)
        place_instance(f"{camp_name}_Stake_{k+1:02d}", props["POI_Stake_Wood"], col_camps,
                       (sx, sy, get_height(sx, sy) - 0.25), ang + math.pi * 0.5, st_scl,
                       tilt=(math.cos(ang) * 0.28, math.sin(ang) * 0.28))

    for side_idx, side_off in enumerate((-0.24, 0.24)):
        tang = gate_ang + side_off
        tx = cx + math.cos(tang) * (ring_r + 1.5)
        ty = cy + math.sin(tang) * (ring_r + 1.5)
        tot_scl = rng.uniform(1.55, 1.85) if is_foothill else rng.uniform(1.25, 1.45)
        place_instance(f"{camp_name}_GateTotem_{side_idx+1}", props["POI_Bone_Totem"], col_camps,
                       (tx, ty, get_height(tx, ty) - 0.12), tang + math.pi * 0.5, tot_scl)


# ==============================================================================
# MAIN MAP BUILDER
# ==============================================================================

def build_map():
    clear_scene()
    scene = bpy.context.scene
    rng = random.Random(10002)  # Phase 3 Modular Oros Valley + Asymmetric Backdrop

    col_terrain  = bpy.data.collections.new("01_Base_Terrain")
    col_backdrop = bpy.data.collections.new("01b_Backdrop_Mountains")
    col_camps    = bpy.data.collections.new("02_POIs_Huts_Camps")
    col_caves    = bpy.data.collections.new("03_POIs_Caves_Landmarks")
    col_veg_pl   = bpy.data.collections.new("04_Veg_Central_Plains")
    col_veg_bio  = bpy.data.collections.new("05_Veg_Biomes_Taiga_Marsh_Tundra")
    col_rocks    = bpy.data.collections.new("06_Rocks_Obsidian_Loot")
    col_spawns   = bpy.data.collections.new("07_Spawn_Markers")

    for c in (col_terrain, col_backdrop, col_camps, col_caves, col_veg_pl, col_veg_bio, col_rocks, col_spawns):
        scene.collection.children.link(c)

    fire_positions = []
    for _, cx, cy, _, ckind in CAMPS:
        rad = 34.0 if ("village" in ckind or "chief" in ckind or "pyre" in ckind) else 22.0
        fire_positions.append((cx, cy, get_height(cx, cy), rad))

    # 1. Build High-Detail 1024m Playable Base Terrain + Separate Asymmetric Backdrop + Waters
    build_playable_terrain(col_terrain, fire_positions)
    build_backdrop_mountain_ring(col_backdrop)
    build_waters(col_terrain)

    # 2. Load all 24 PS1 textured props (for regions NOT yet converted to handcrafted Godot zones)
    props = append_prop_meshes()

    # 3. Build Camps & Caves (skipping handcrafted manual zones!)
    for cname, cx, cy, _, ckind in CAMPS:
        if is_in_manual_zone_exclusion(cx, cy, extra_margin=4.0):
            continue
        build_camp(cname, cx, cy, ckind, props, col_camps, rng)

    for cave_name, cx, cy, _ in CAVES:
        if is_in_manual_zone_exclusion(cx, cy, extra_margin=6.0):
            continue
        cz = get_height(cx, cy) - 0.8
        inward = math.atan2(-cy, -cx)
        rot_z = inward + math.pi * 0.5
        place_instance(cave_name, props["POI_Rock_Cave"], col_caves, (cx, cy, cz), rot_z, 2.4)
        # Warning bone totems & sharpened stakes flanking every cave mouth
        for s_idx, side in enumerate((-1.0, 1.0)):
            px = cx + math.cos(inward) * 14.0 + math.cos(inward + math.pi * 0.5) * side * 7.5
            py = cy + math.sin(inward) * 14.0 + math.sin(inward + math.pi * 0.5) * side * 7.5
            place_instance(f"{cave_name}_Totem_{s_idx+1}", props["POI_Bone_Totem"], col_caves,
                           (px, py, get_height(px, py) - 0.12), rot_z, 1.60)
            sx = px + math.cos(inward + math.pi * 0.5) * side * 3.2
            sy = py + math.sin(inward + math.pi * 0.5) * side * 3.2
            place_instance(f"{cave_name}_Stake_{s_idx+1}", props["POI_Stake_Wood"], col_caves,
                           (sx, sy, get_height(sx, sy) - 0.25), rot_z, 1.55,
                           tilt=(math.cos(inward) * 0.25, math.sin(inward) * 0.25))

    # 3b. Danger-Zone Choke-Point Barricades & Bone Totem Territory Borders
    choke_points = [
        ("Border_Taiga_Gate",      -120.0,   45.0,  0.35),
        ("Border_Marsh_Gate",       -35.0, -155.0,  1.25),
        ("Border_NorthSnow_Pass",    24.0,  275.0, -1.55),
        ("Border_RedCanyon_Mouth",  175.0, -165.0,  2.35),
        ("Border_Volcanic_Pass",    205.0,   55.0, -2.65),
    ]
    for cp_name, cpx, cpy, cp_ang in choke_points:
        if is_in_manual_zone_exclusion(cpx, cpy, extra_margin=6.0):
            continue
        nx, ny = math.cos(cp_ang), math.sin(cp_ang)
        tx, ty = -ny, nx
        for side_i, side in enumerate((-1.0, 1.0)):
            bx = cpx + tx * side * 7.5
            by = cpy + ty * side * 7.5
            place_instance(f"{cp_name}_Totem_{side_i+1}", props["POI_Bone_Totem"], col_camps,
                           (bx, by, get_height(bx, by) - 0.12), cp_ang, 1.65)
            for st_i in range(3):
                sx = cpx + tx * side * (9.8 + st_i * 2.4) + nx * (st_i * 0.6)
                sy = cpy + ty * side * (9.8 + st_i * 2.4) + ny * (st_i * 0.6)
                place_instance(f"{cp_name}_Stake_{side_i+1}_{st_i+1}", props["POI_Stake_Wood"], col_camps,
                               (sx, sy, get_height(sx, sy) - 0.25), cp_ang + math.pi * 0.5,
                               rng.uniform(1.45, 1.80), tilt=(nx * 0.28, ny * 0.28))

    # 4. Giant Ice Age Mammoth Skeletons + Overlook Bone Totem Beacon
    skeleton_spots = [
        ("Mammoth_Skeleton_NorthTundra",  -115.0,  365.0, 0.8,  2.2),
        ("Mammoth_Skeleton_EastSteppe",    205.0,  165.0, 2.1,  2.0),
        ("Mammoth_Skeleton_CentralPlains", -95.0, -145.0, 3.6,  1.9),
        ("Mammoth_Skeleton_SouthCanyon",   155.0, -335.0, 4.2,  2.2),
    ]
    for sname, sx, sy, srot, sscl in skeleton_spots:
        if is_in_manual_zone_exclusion(sx, sy, extra_margin=6.0):
            continue
        place_instance(sname, props["Prop_Mammoth_Skeleton"], col_caves,
                       (sx, sy, get_height(sx, sy) - 0.25), srot, sscl)

    # Beacon totem + campfire atop the East Hunter's Overlook Bluff so player spots it from spawn!
    ox, oy = 168.0, -72.0
    oz = get_height(ox, oy)
    place_instance("Overlook_Totem_Beacon", props["POI_Bone_Totem"], col_camps, (ox - 4.0, oy + 2.0, oz - 0.1), 0.4, 1.55)
    place_instance("Overlook_Campfire", props["POI_Campfire"], col_camps, (ox, oy, oz), 0.0, 1.35)
    add_fire_light("Overlook_Light", (ox, oy, oz + 3.0), col_camps, energy=2600.0, radius=2.5)

    # 5. Dense Clustered Prehistoric Trees + Undergrowth (outside manual handcrafted zones!)
    tree_count = 0
    flora_count = 0
    for i in range(6200):
        x = rng.uniform(-465.0, 465.0)
        y = rng.uniform(-465.0, 465.0)
        r = math.hypot(x, y)
        if r > 460.0:
            continue
        if is_in_manual_zone_exclusion(x, y, extra_margin=6.0):
            continue
        z = get_height(x, y)
        if z < WATER_LEVEL + 1.4 or z > 108.0:
            continue
        if get_slope(x, y) > 0.56:
            continue
        if is_near_poi(x, y, buffer=8.0) or is_in_hotspring(x, y, margin=1.25):
            continue
        if dist_to_trail(x, y) < 6.5:
            continue
        # Keep a narrow framing corridor directly North of spawn open toward the river & snow peaks
        if 92.0 < x < 128.0 and -65.0 < y < -12.0:
            continue

        bio = dominant_biome(x, y)
        tilt = (rng.uniform(-0.07, 0.07), rng.uniform(-0.07, 0.07))
        rot_z = rng.uniform(0.0, 6.28)

        if bio == "tundra" or z > 76.0:
            if rng.random() > 0.36:
                continue
            tkey = "Tree_Pine_Snow_02" if (z > 88.0 or r > 400.0) else "Tree_Pine_Snow_01"
            scl = rng.uniform(3.2, 5.1)
            col_t = col_veg_bio
        elif bio == "taiga":
            if rng.random() > 0.68:
                continue
            tkey = "Tree_Primal_Pine_01" if rng.random() < 0.55 else "Tree_Primal_Pine_02"
            scl = rng.uniform(3.8, 6.4)
            col_t = col_veg_bio
        elif bio == "marsh":
            if rng.random() > 0.28:
                continue
            tkey = "Prop_Dead_Swamp_Tree" if rng.random() < 0.68 else "Tree_Primal_Pine_02"
            scl = rng.uniform(2.9, 4.6)
            col_t = col_veg_bio
        elif bio == "volcanic":
            if rng.random() > 0.22:
                continue
            tkey = "Prop_Dead_Swamp_Tree" if rng.random() < 0.78 else "Tree_Primal_Pine_02"
            scl = rng.uniform(2.8, 4.2)
            col_t = col_veg_bio
        elif bio == "canyon":
            if rng.random() > 0.22:
                continue
            tkey = "Tree_Broadleaf_02" if rng.random() < 0.65 else "Tree_Primal_Pine_02"
            scl = rng.uniform(2.9, 4.5)
            col_t = col_veg_bio
        else:
            grove_mask = math.sin(x * 0.024 + 0.4) * math.cos(y * 0.024 - 0.6)
            d_riv = river_distance(x, y)
            prob = 0.50 if (grove_mask > 0.05 or d_riv < 75.0) else 0.18
            if rng.random() > prob:
                continue
            if rng.random() < 0.58:
                tkey = "Tree_Broadleaf_01" if rng.random() < 0.55 else "Tree_Broadleaf_02"
                scl = rng.uniform(3.1, 5.2)
            else:
                tkey = "Tree_Primal_Pine_01" if rng.random() < 0.55 else "Tree_Primal_Pine_02"
                scl = rng.uniform(3.4, 5.8)
            col_t = col_veg_pl

        place_instance(f"Tree_{tree_count:04d}", props[tkey], col_t, (x, y, z - 0.65), rot_z, scl, tilt=tilt)
        tree_count += 1

        # Cluster 1-2 tall grass / fern clumps right under tree canopy for natural stealth cover!
        if bio in ("plains", "taiga", "marsh") and flora_count < 2400 and rng.random() < 0.55:
            gx = x + rng.uniform(-4.5, 4.5)
            gy = y + rng.uniform(-4.5, 4.5)
            gz = get_height(gx, gy)
            if gz > WATER_LEVEL + 0.4:
                fkey = "Prop_Reed_Clump" if bio == "marsh" else "Grass_Crossed"
                place_instance(f"Flora_{flora_count:04d}", props[fkey], col_t,
                               (gx, gy, gz - 0.14), rng.uniform(0, 6.28), rng.uniform(2.2, 3.4))
                flora_count += 1

        if tree_count % 28 == 0 and z < 85.0:
            lx, ly = x + rng.uniform(-4.5, 4.5), y + rng.uniform(-4.5, 4.5)
            lz = get_height(lx, ly)
            if lz > WATER_LEVEL + 1.0:
                lkey = "Loot_Branch" if tree_count % 56 == 0 else "Loot_Rock"
                place_instance(f"Loot_{tree_count:04d}", props[lkey], col_rocks,
                               (lx, ly, lz - 0.05), rng.uniform(0, 6.28), rng.uniform(1.3, 1.9))

    # 6. Cliff Boulders, Overlook Rocks & Obsidian Spires (~520 clustered around slopes & river)
    rock_count = 0
    for i in range(1100):
        x = rng.uniform(-455.0, 455.0)
        y = rng.uniform(-455.0, 455.0)
        if math.hypot(x, y) > 450.0:
            continue
        if is_in_manual_zone_exclusion(x, y, extra_margin=4.0):
            continue
        z = get_height(x, y)
        if z < WATER_LEVEL - 0.4 or z > 115.0:
            continue
        if is_near_poi(x, y, buffer=6.0) or dist_to_trail(x, y) < 5.5 or is_in_hotspring(x, y, margin=1.12):
            continue

        bio = dominant_biome(x, y)
        slp = get_slope(x, y)
        d_riv = river_distance(x, y)
        if bio == "volcanic":
            rkey = "Prop_Obsidian_Rock" if rng.random() < 0.72 else "Rock_Cliff_Boulder_02"
            scl = rng.uniform(1.8, 3.8)
        else:
            if not (slp > 0.24 or d_riv < 48.0 or bio in ("canyon", "tundra") or rng.random() < 0.18):
                continue
            rkey = "Rock_Cliff_Boulder_01" if i % 3 != 0 else "Rock_Cliff_Boulder_02"
            scl = rng.uniform(1.5, 3.6)

        place_instance(f"Rock_{rock_count:03d}", props[rkey], col_rocks,
                       (x, y, z - 0.40 * scl), rng.uniform(0, 6.28), scl,
                       tilt=(rng.uniform(-0.18, 0.18), rng.uniform(-0.18, 0.18)))
        rock_count += 1
        if rock_count >= 520:
            break

    # 7. Additional Meadow Tall Grass, Wildflowers & Riverbank Reeds
    for i in range(2000):
        if flora_count >= 2400:
            break
        x = rng.uniform(-420.0, 420.0)
        y = rng.uniform(-420.0, 420.0)
        if is_in_manual_zone_exclusion(x, y, extra_margin=4.0):
            continue
        z = get_height(x, y)
        if z < WATER_LEVEL + 0.2 or z > 72.0 or get_slope(x, y) > 0.44:
            continue
        if is_near_poi(x, y, buffer=5.0) or dist_to_trail(x, y) < 4.5 or is_in_hotspring(x, y, margin=1.15):
            continue

        bio = dominant_biome(x, y)
        d_riv = river_distance(x, y)
        if bio == "marsh" or (d_riv < 42.0 and z < WATER_LEVEL + 5.0):
            fkey = "Prop_Reed_Clump"
            scl = rng.uniform(2.0, 3.4)
            col_f = col_veg_bio
        elif bio in ("plains", "taiga"):
            fkey = "Foliage_Wildflower" if i % 4 == 0 else "Grass_Crossed"
            scl = rng.uniform(1.0, 1.7) if fkey == "Foliage_Wildflower" else rng.uniform(2.2, 3.6)
            col_f = col_veg_pl
        else:
            continue

        place_instance(f"Flora_{flora_count:04d}", props[fkey], col_f,
                       (x, y, z - 0.16), rng.uniform(0, 6.28), scl)
        flora_count += 1

    # 8. Spawn Markers
    ps_z = get_height(*PLAYER_SPAWN) + 1.0
    add_empty_marker("Spawn_Player", (PLAYER_SPAWN[0], PLAYER_SPAWN[1], ps_z), col_spawns, display_size=12.0, disp_type='ARROWS')

    # Save .blend and export SEPARATED modular GLBs for Godot!
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)

    def _export_collections(cols, out_export, out_godot, include_lights=False):
        bpy.ops.object.select_all(action='DESELECT')
        for col in cols:
            for o in col.objects:
                if o.type in ('MESH', 'EMPTY') or (include_lights and o.type == 'LIGHT'):
                    o.select_set(True)
        bpy.ops.export_scene.gltf(
            filepath=out_export,
            use_selection=True,
            export_format='GLB',
            export_yup=True,
            export_lights=include_lights,
        )
        shutil.copy2(out_export, out_godot)

    # A. Base Terrain + Waters + Spawn marker (clean terrain foundation!)
    _export_collections((col_terrain, col_spawns), BASE_TERRAIN_EXPORT, GODOT_BASE_TERRAIN, include_lights=False)
    # B. Separate Asymmetric Alpine Backdrop (zero collision in Godot!)
    _export_collections((col_backdrop,), BACKDROP_EXPORT, GODOT_BACKDROP, include_lights=False)
    # C. Legacy Props outside handcrafted Zone exclusions
    _export_collections((col_camps, col_caves, col_veg_pl, col_veg_bio, col_rocks), LEGACY_PROPS_EXPORT, GODOT_LEGACY_PROPS, include_lights=True)

    # Render updated overview + spawn vista + topdown previews so we can verify backdrop & dividing ridges!
    _render_map_previews(scene)

    print(
        f"MODULAR OROS BASE GENERATED ({PLAYABLE_SIZE:.0f}m @ {PLAYABLE_SIZE/GRID_RES:.2f}m/quad + Asymmetric Backdrop)! "
        f"LegacyProps: Camps={len(CAMPS)}, Trees={tree_count}, Rocks={rock_count}, Flora={flora_count}\n"
        f"  -> {GODOT_BASE_TERRAIN}\n  -> {GODOT_BACKDROP}\n  -> {GODOT_LEGACY_PROPS}"
    )


def _render_map_previews(scene):
    """Render overview, top-down, and spawn vista previews into renders/."""
    sun_d = bpy.data.lights.new("Preview_Sun", type='SUN')
    sun_d.energy = 3.2
    sun_d.color = (1.0, 0.94, 0.84)
    sun_o = bpy.data.objects.new("Preview_Sun", sun_d)
    scene.collection.objects.link(sun_o)
    sun_o.rotation_euler = Euler((math.radians(52.0), math.radians(12.0), math.radians(-36.0)), 'XYZ')

    world = bpy.data.worlds.new("Preview_World")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.58, 0.72, 0.88, 1.0)
        bg.inputs["Strength"].default_value = 0.75

    cam_d = bpy.data.cameras.new("Preview_Cam")
    cam_d.clip_end = 5000.0
    cam_o = bpy.data.objects.new("Preview_Cam", cam_d)
    scene.collection.objects.link(cam_o)
    scene.camera = cam_o

    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720

    def shoot(loc, target, lens, filepath, res_x=1280, res_y=720):
        cam_d.lens = lens
        cam_o.location = Vector(loc)
        cam_o.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
        scene.render.resolution_x = res_x
        scene.render.resolution_y = res_y
        scene.render.filepath = filepath
        bpy.ops.render.render(write_still=True)

    # 1. Overview looking North across the valley toward the new Hero North Glacier Cathedral
    shoot((0.0, -680.0, 420.0), (0.0, 120.0, 40.0), 26.0, RENDER_OVERVIEW, 1280, 720)
    # 2. Spawn 1P Vista facing North toward Village & new Backdrop
    sp_z = get_height(*PLAYER_SPAWN) + 1.8
    shoot((PLAYER_SPAWN[0], PLAYER_SPAWN[1], sp_z), (102.0, 60.0, sp_z + 12.0), 24.0, RENDER_VISTA, 1280, 720)
    # 3. Top-down map layout (verify dividing ridges + Zone 1 glacier canyon corridor)
    shoot((0.0, -5.0, 2150.0), (0.0, 0.0, 0.0), 34.0, RENDER_TOPDOWN, 1024, 1024)


if __name__ == "__main__":
    build_map()
